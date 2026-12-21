import os
import uuid
from urllib.parse import urlparse

import boto3
import httpx
import pytest
from botocore.config import Config

from app.core.config import Settings
from app.services.storage import (
    S3StorageService,
    StorageObjectValidationError,
)

ENDPOINT_URL = os.getenv(
    "LOCALSTACK_ENDPOINT_URL",
    "http://localhost:4566",
)

BUCKET_NAME = os.getenv("LOCALSTACK_S3_BUCKET", "").strip()
KMS_KEY_ARN = os.getenv("LOCALSTACK_KMS_KEY_ARN", "").strip()

PDF_CONTENT = b"%PDF-1.7\nCloudSec application integration test\n"


@pytest.fixture(scope="module")
def localstack_s3():
    if os.getenv("RUN_LOCALSTACK_TESTS") != "1":
        pytest.skip("Set RUN_LOCALSTACK_TESTS=1 to run LocalStack tests")

    if not BUCKET_NAME:
        pytest.fail(
            "LOCALSTACK_S3_BUCKET is not set. "
            "Run scripts/localstack/setup.sh and source .localstack/localstack.env."
        )

    if not KMS_KEY_ARN:
        pytest.fail(
            "LOCALSTACK_KMS_KEY_ARN is not set. "
            "Run scripts/localstack/setup.sh and source .localstack/localstack.env."
        )

    parsed = urlparse(ENDPOINT_URL)

    if parsed.scheme != "http" or parsed.hostname not in {
        "localhost",
        "127.0.0.1",
        "::1",
    }:
        pytest.fail("LocalStack tests are restricted to localhost HTTP endpoints")

    client = boto3.client(
        "s3",
        region_name="ap-south-1",
        endpoint_url=ENDPOINT_URL,
        aws_access_key_id="test",
        aws_secret_access_key="test",
        config=Config(
            signature_version="s3v4",
            s3={"addressing_style": "path"},
        ),
    )

    kms = boto3.client(
        "kms",
        region_name="ap-south-1",
        endpoint_url=ENDPOINT_URL,
        aws_access_key_id="test",
        aws_secret_access_key="test",
    )

    # Verify the configured resources before running tests.
    client.head_bucket(Bucket=BUCKET_NAME)

    key_metadata = kms.describe_key(
        KeyId=KMS_KEY_ARN,
    )["KeyMetadata"]

    if key_metadata["KeyState"] != "Enabled":
        pytest.fail("Configured LocalStack KMS key is not enabled")

    settings = Settings(
        aws_region="ap-south-1",
        documents_bucket_name=BUCKET_NAME,
        documents_kms_key_arn=KMS_KEY_ARN,
    )

    yield S3StorageService(
        settings=settings,
        s3_client=client,
    )


@pytest.fixture
def object_key():
    return f"tenants/localstack-integration/submissions/{uuid.uuid4().hex}/document.pdf"


@pytest.fixture
def cleanup_object(localstack_s3):
    created_keys = []

    def register(key):
        created_keys.append(key)

    yield register

    client = localstack_s3.client
    paginator = client.get_paginator("list_object_versions")

    for key in created_keys:
        objects = []

        for page in paginator.paginate(
            Bucket=BUCKET_NAME,
            Prefix=key,
        ):
            objects.extend(
                {
                    "Key": item["Key"],
                    "VersionId": item["VersionId"],
                }
                for item in (page.get("Versions", []) + page.get("DeleteMarkers", []))
            )

        for offset in range(0, len(objects), 1000):
            result = client.delete_objects(
                Bucket=BUCKET_NAME,
                Delete={
                    "Objects": objects[offset : offset + 1000],
                    "Quiet": True,
                },
            )

            errors = result.get("Errors", [])
            if errors:
                raise RuntimeError(f"Failed to clean up S3 objects: {errors}")


def test_presigned_upload_metadata_content_and_download(
    localstack_s3,
    object_key,
    cleanup_object,
):
    storage = localstack_s3
    cleanup_object(object_key)

    upload = storage.generate_upload_request(
        object_key=object_key,
        content_type="application/pdf",
        size_bytes=len(PDF_CONTENT),
    )

    with httpx.Client(trust_env=False, timeout=30) as client:
        response = client.post(
            upload["url"],
            data=upload["fields"],
            files={
                "file": (
                    "document.pdf",
                    PDF_CONTENT,
                    "application/pdf",
                )
            },
        )

    assert response.status_code in (200, 201, 204), (
        f"Presigned upload failed: {response.status_code} {response.text[:500]}"
    )

    metadata = storage.get_object_metadata(object_key)

    storage.validate_object_metadata(
        metadata,
        expected_size=len(PDF_CONTENT),
        expected_content_type="application/pdf",
    )

    version_id = metadata.get("VersionId")

    assert version_id
    assert version_id != "null"

    storage.validate_object_content(
        object_key=object_key,
        version_id=version_id,
        expected_content_type="application/pdf",
    )

    download_url = storage.generate_download_url(
        object_key=object_key,
        content_type="application/pdf",
        filename="integration-test.pdf",
        version_id=version_id,
    )

    with httpx.Client(trust_env=False, timeout=30) as client:
        download = client.get(download_url)

    assert download.status_code == 200
    assert download.content == PDF_CONTENT


def test_rejects_invalid_pdf_content(
    localstack_s3,
    object_key,
    cleanup_object,
):
    storage = localstack_s3
    cleanup_object(object_key)

    response = storage.client.put_object(
        Bucket=BUCKET_NAME,
        Key=object_key,
        Body=b"This is not a PDF document",
        ContentType="application/pdf",
        ServerSideEncryption="aws:kms",
        SSEKMSKeyId=KMS_KEY_ARN,
    )

    version_id = response["VersionId"]

    with pytest.raises(StorageObjectValidationError):
        storage.validate_object_content(
            object_key=object_key,
            version_id=version_id,
            expected_content_type="application/pdf",
        )
