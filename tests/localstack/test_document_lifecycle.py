import importlib.util
import os
import uuid
from datetime import UTC, datetime, timedelta
from pathlib import Path
from urllib.parse import urlparse

import boto3
import pytest
from boto3.dynamodb.types import TypeDeserializer, TypeSerializer
from botocore.config import Config

PROJECT_ROOT = Path(__file__).resolve().parents[2]
ENDPOINT = os.getenv("LOCALSTACK_ENDPOINT_URL", "http://localhost:4566")
BUCKET = os.getenv("LOCALSTACK_S3_BUCKET", "").strip()
REGION = "ap-south-1"
SHARD_COUNT = 4

serializer = TypeSerializer()
deserializer = TypeDeserializer()


def load_handler(name):
    path = PROJECT_ROOT / "lambda" / name / "handler.py"
    spec = importlib.util.spec_from_file_location(
        f"localstack_{name}_handler",
        path,
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


expiry = load_handler("document_expiry")
cleanup = load_handler("document_cleanup")
finalization = load_handler("document_finalization")
hygiene = load_handler("document_version_hygiene")


def utc_timestamp(value):
    return value.astimezone(UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def to_av(item):
    return {key: serializer.serialize(value) for key, value in item.items()}


def from_av(item):
    return {key: deserializer.deserialize(value) for key, value in item.items()}


def make_document_identity():
    suffix = uuid.uuid4().hex
    tenant = f"tenant-{suffix}"
    submission = f"submission-{suffix}"
    document = f"document-{suffix}"

    return {
        "tenant_id": tenant,
        "submission_id": submission,
        "document_id": document,
        "PK": f"TENANT#{tenant}#SUBMISSION#{submission}",
        "SK": f"DOCUMENT#{document}",
        "object_key": f"tenants/{tenant}/submissions/{submission}/{document}",
    }


def make_submission(identity, size_bytes):
    return {
        "PK": f"TENANT#{identity['tenant_id']}",
        "SK": f"SUBMISSION#{identity['submission_id']}",
        "pending_document_count": 1,
        "pending_document_bytes": size_bytes,
        "total_document_count": 1,
        "total_document_bytes": size_bytes,
    }


@pytest.fixture
def localstack_lifecycle(monkeypatch):
    if os.getenv("RUN_LOCALSTACK_TESTS") != "1":
        pytest.skip("Set RUN_LOCALSTACK_TESTS=1 to run LocalStack tests")

    parsed = urlparse(ENDPOINT)

    if parsed.scheme != "http" or parsed.hostname not in {
        "localhost",
        "127.0.0.1",
        "::1",
    }:
        pytest.fail("Lifecycle tests require a localhost HTTP endpoint")

    if not BUCKET:
        pytest.fail("LOCALSTACK_S3_BUCKET is not configured")

    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)
    monkeypatch.setenv("AWS_EC2_METADATA_DISABLED", "true")
    monkeypatch.delenv("AWS_PROFILE", raising=False)
    monkeypatch.delenv("AWS_DEFAULT_PROFILE", raising=False)

    health = boto3.client(
        "s3",
        region_name=REGION,
        endpoint_url=ENDPOINT,
        aws_access_key_id="test",
        aws_secret_access_key="test",
    )

    import httpx

    response = httpx.get(f"{ENDPOINT}/_localstack/health", timeout=5)
    response.raise_for_status()
    health_data = response.json()

    if health_data.get("features", {}).get("persistence") != "disabled":
        pytest.fail("LocalStack persistence must be disabled")

    services = health_data.get("services", {})
    if services.get("dynamodb") not in {"running", "available"} or services.get(
        "s3"
    ) not in {"running", "available"}:
        pytest.fail("LocalStack DynamoDB and S3 must be available")

    health.head_bucket(Bucket=BUCKET)

    dynamodb = boto3.client(
        "dynamodb",
        region_name=REGION,
        endpoint_url=ENDPOINT,
        aws_access_key_id="test",
        aws_secret_access_key="test",
    )

    s3 = boto3.client(
        "s3",
        region_name=REGION,
        endpoint_url=ENDPOINT,
        aws_access_key_id="test",
        aws_secret_access_key="test",
        config=Config(
            signature_version="s3v4",
            s3={"addressing_style": "path"},
        ),
    )

    table_name = f"cloudsec-lifecycle-{uuid.uuid4().hex[:12]}"
    created = False
    object_keys = []

    try:
        # Register the table before the request: a response failure can occur
        # after LocalStack has accepted the CreateTable operation.
        created = True
        dynamodb.create_table(
            TableName=table_name,
            KeySchema=[
                {"AttributeName": "PK", "KeyType": "HASH"},
                {"AttributeName": "SK", "KeyType": "RANGE"},
            ],
            AttributeDefinitions=[
                {"AttributeName": "PK", "AttributeType": "S"},
                {"AttributeName": "SK", "AttributeType": "S"},
                {"AttributeName": "GSI3PK", "AttributeType": "S"},
                {"AttributeName": "GSI3SK", "AttributeType": "S"},
                {"AttributeName": "GSI4PK", "AttributeType": "S"},
                {"AttributeName": "GSI4SK", "AttributeType": "S"},
            ],
            BillingMode="PAY_PER_REQUEST",
            GlobalSecondaryIndexes=[
                {
                    "IndexName": "PendingDocumentExpiryIndex",
                    "KeySchema": [
                        {"AttributeName": "GSI3PK", "KeyType": "HASH"},
                        {"AttributeName": "GSI3SK", "KeyType": "RANGE"},
                    ],
                    "Projection": {"ProjectionType": "ALL"},
                },
                {
                    "IndexName": "PendingDocumentCleanupIndex",
                    "KeySchema": [
                        {"AttributeName": "GSI4PK", "KeyType": "HASH"},
                        {"AttributeName": "GSI4SK", "KeyType": "RANGE"},
                    ],
                    "Projection": {"ProjectionType": "ALL"},
                },
            ],
        )

        waiter = dynamodb.get_waiter("table_exists")
        waiter.wait(
            TableName=table_name,
            WaiterConfig={"Delay": 1, "MaxAttempts": 30},
        )

        yield {
            "dynamodb": dynamodb,
            "s3": s3,
            "table_name": table_name,
            "object_keys": object_keys,
        }

    finally:
        cleanup_errors = []

        try:
            for key in object_keys:
                paginator = s3.get_paginator("list_object_versions")

                for page in paginator.paginate(
                    Bucket=BUCKET,
                    Prefix=key,
                ):
                    objects = [
                        {
                            "Key": item["Key"],
                            "VersionId": item["VersionId"],
                        }
                        for item in (
                            page.get("Versions", []) + page.get("DeleteMarkers", [])
                        )
                        if item["Key"] == key
                    ]

                    for offset in range(0, len(objects), 1000):
                        result = s3.delete_objects(
                            Bucket=BUCKET,
                            Delete={
                                "Objects": objects[offset : offset + 1000],
                                "Quiet": True,
                            },
                        )

                        if result.get("Errors"):
                            raise RuntimeError(
                                f"LocalStack S3 cleanup failed: {result['Errors']}"
                            )
        except Exception as exc:
            cleanup_errors.append(f"S3 cleanup: {exc!r}")

        # DynamoDB cleanup must run even when S3 cleanup fails.
        if created:
            try:
                dynamodb.delete_table(TableName=table_name)
                dynamodb.get_waiter("table_not_exists").wait(
                    TableName=table_name,
                    WaiterConfig={"Delay": 1, "MaxAttempts": 30},
                )
            except dynamodb.exceptions.ResourceNotFoundException:
                pass
            except Exception as exc:
                cleanup_errors.append(f"DynamoDB cleanup: {exc!r}")

        if cleanup_errors:
            raise RuntimeError(
                "LocalStack lifecycle fixture cleanup failed: "
                + "; ".join(cleanup_errors)
            )


def put_item(client, table_name, item):
    client.put_item(
        TableName=table_name,
        Item=to_av(item),
    )


def get_item(client, table_name, pk, sk):
    response = client.get_item(
        TableName=table_name,
        Key={
            "PK": {"S": pk},
            "SK": {"S": sk},
        },
        ConsistentRead=True,
    )

    item = response.get("Item")
    return from_av(item) if item else None


def register_key(fixture, key):
    fixture["object_keys"].append(key)
    return key


def put_version(s3, key, content):
    return s3.put_object(
        Bucket=BUCKET,
        Key=key,
        Body=content,
        ContentType="application/pdf",
        ServerSideEncryption="aws:kms",
    )


def make_cleanup_document(identity, now):
    expires = utc_timestamp(now - timedelta(hours=48))
    cleanup_after = utc_timestamp(now - timedelta(hours=24))
    shard = cleanup.get_document_cleanup_shard(
        identity["document_id"],
        SHARD_COUNT,
    )

    return {
        **identity,
        "entity_type": "DOCUMENT",
        "status": "CLEANUP_PENDING",
        "expires_at": expires,
        "cleanup_after": cleanup_after,
        "cleanup_attempts": 0,
        "GSI4PK": f"CLEANUP_PENDING#{shard:02d}",
        "GSI4SK": f"{cleanup_after}#{identity['document_id']}",
    }


def make_finalization_document(identity, now):
    expires = utc_timestamp(now - timedelta(hours=72))
    cleanup_after_dt = now - timedelta(hours=48)
    completed_dt = now - timedelta(hours=48)
    finalize_dt = now - timedelta(hours=24)

    cleanup_after = utc_timestamp(cleanup_after_dt)
    completed_at = utc_timestamp(completed_dt)
    finalize_after = utc_timestamp(finalize_dt)

    shard = finalization.get_document_cleanup_shard(
        identity["document_id"],
        SHARD_COUNT,
    )

    return {
        **identity,
        "entity_type": "DOCUMENT",
        "status": "CLEANUP_COMPLETE",
        "expires_at": expires,
        "cleanup_after": cleanup_after,
        "cleanup_completed_at": completed_at,
        "finalize_after": finalize_after,
        "cleanup_attempts": 1,
        "GSI4PK": f"CLEANUP_COMPLETE#{shard:02d}",
        "GSI4SK": f"{finalize_after}#{identity['document_id']}",
    }


def make_hygiene_document(identity, now, accepted_version):
    expires = utc_timestamp(now - timedelta(hours=48))
    upload_expiry = utc_timestamp(now - timedelta(hours=72))
    hygiene_after = utc_timestamp(now - timedelta(hours=48))

    shard = hygiene.get_document_hygiene_shard(
        identity["document_id"],
        SHARD_COUNT,
    )

    return {
        **identity,
        "entity_type": "DOCUMENT",
        "status": "UPLOADED",
        "size_bytes": 1024,
        "expires_at": expires,
        "upload_url_expires_at": upload_expiry,
        "upload_hygiene_after": hygiene_after,
        "version_id": accepted_version,
        "GSI3PK": f"UPLOADED#{shard:02d}",
        "GSI3SK": f"{hygiene_after}#{identity['document_id']}",
    }


def test_expiry_transitions_document_and_reconciles_submission_counters(
    localstack_lifecycle,
):
    fixture = localstack_lifecycle
    dynamodb = fixture["dynamodb"]
    table_name = fixture["table_name"]

    identity = make_document_identity()
    size_bytes = 1024
    now = datetime.now(UTC).replace(microsecond=0)
    expires = utc_timestamp(now - timedelta(hours=48))

    shard = expiry.get_document_expiry_shard(
        identity["document_id"],
        SHARD_COUNT,
    )

    document = {
        **identity,
        "entity_type": "DOCUMENT",
        "owner_id": "user-lifecycle",
        "size_bytes": size_bytes,
        "status": "PENDING_UPLOAD",
        "expires_at": expires,
        "GSI3PK": f"PENDING_UPLOAD#{shard:02d}",
        "GSI3SK": f"{expires}#{identity['document_id']}",
    }

    put_item(
        dynamodb,
        table_name,
        make_submission(identity, size_bytes),
    )
    put_item(dynamodb, table_name, document)

    result = expiry.cleanup_expired_documents(
        dynamodb=dynamodb,
        config={
            "table_name": table_name,
            "index_name": "PendingDocumentExpiryIndex",
            "shard_count": SHARD_COUNT,
            "max_items": 100,
        },
        now=now,
    )

    assert result["processed"] == 1
    assert result["transitioned"] == 1
    assert result["invalid"] == 0

    stored_document = get_item(
        dynamodb,
        table_name,
        identity["PK"],
        identity["SK"],
    )

    assert stored_document["status"] == "CLEANUP_PENDING"
    assert stored_document["cleanup_attempts"] == 0
    assert stored_document["cleanup_after"] == utc_timestamp(now - timedelta(hours=24))
    assert "GSI3PK" not in stored_document
    assert stored_document["GSI4PK"].startswith("CLEANUP_PENDING#")

    submission = get_item(
        dynamodb,
        table_name,
        f"TENANT#{identity['tenant_id']}",
        f"SUBMISSION#{identity['submission_id']}",
    )

    assert submission["pending_document_count"] == 0
    assert submission["pending_document_bytes"] == 0
    assert submission["total_document_count"] == 0
    assert submission["total_document_bytes"] == 0


def test_cleanup_deletes_all_versions_and_delete_markers(
    localstack_lifecycle,
):
    fixture = localstack_lifecycle
    dynamodb = fixture["dynamodb"]
    s3 = fixture["s3"]
    table_name = fixture["table_name"]

    identity = make_document_identity()
    key = register_key(fixture, identity["object_key"])
    now = datetime.now(UTC).replace(microsecond=0)

    put_item(
        dynamodb,
        table_name,
        make_cleanup_document(identity, now),
    )

    first = put_version(s3, key, b"%PDF-1.4\nfirst version")
    second = put_version(s3, key, b"%PDF-1.7\nsecond version")
    marker = s3.delete_object(Bucket=BUCKET, Key=key)

    assert first.get("VersionId")
    assert second.get("VersionId")
    assert marker.get("VersionId")

    result = cleanup.cleanup_pending_documents(
        dynamodb=dynamodb,
        s3=s3,
        config={
            "table_name": table_name,
            "index_name": "PendingDocumentCleanupIndex",
            "bucket_name": BUCKET,
            "shard_count": SHARD_COUNT,
            "max_items": 100,
        },
        now=now,
    )

    assert result["processed"] == 1
    assert result["completed"] == 1
    assert result["failed"] == 0

    stored_document = get_item(
        dynamodb,
        table_name,
        identity["PK"],
        identity["SK"],
    )

    assert stored_document["status"] == "CLEANUP_COMPLETE"
    assert stored_document["cleanup_attempts"] >= 1
    assert stored_document["GSI4PK"].startswith("CLEANUP_COMPLETE#")

    versions = s3.list_object_versions(
        Bucket=BUCKET,
        Prefix=key,
    )

    remaining = [
        item
        for item in (versions.get("Versions", []) + versions.get("DeleteMarkers", []))
        if item["Key"] == key
    ]

    assert remaining == []


def test_finalization_deletes_eligible_record_when_s3_key_is_empty(
    localstack_lifecycle,
):
    fixture = localstack_lifecycle
    dynamodb = fixture["dynamodb"]
    s3 = fixture["s3"]
    table_name = fixture["table_name"]

    identity = make_document_identity()
    key = register_key(fixture, identity["object_key"])
    now = datetime.now(UTC).replace(microsecond=0)

    put_item(
        dynamodb,
        table_name,
        make_finalization_document(identity, now),
    )

    result = finalization.finalize_completed_documents(
        dynamodb=dynamodb,
        s3=s3,
        config={
            "table_name": table_name,
            "index_name": "PendingDocumentCleanupIndex",
            "bucket_name": BUCKET,
            "shard_count": SHARD_COUNT,
            "max_items": 100,
        },
        now=now,
    )

    assert result["processed"] == 1
    assert result["deleted"] == 1
    assert result["failed"] == 0

    assert (
        get_item(
            dynamodb,
            table_name,
            identity["PK"],
            identity["SK"],
        )
        is None
    )

    versions = s3.list_object_versions(
        Bucket=BUCKET,
        Prefix=key,
    )

    assert not [
        item
        for item in (versions.get("Versions", []) + versions.get("DeleteMarkers", []))
        if item["Key"] == key
    ]


def test_version_hygiene_preserves_accepted_version_and_removes_others(
    localstack_lifecycle,
):
    fixture = localstack_lifecycle
    dynamodb = fixture["dynamodb"]
    s3 = fixture["s3"]
    table_name = fixture["table_name"]

    identity = make_document_identity()
    key = register_key(fixture, identity["object_key"])
    now = datetime.now(UTC).replace(microsecond=0)

    accepted = put_version(s3, key, b"%PDF-1.4\naccepted document")
    accepted_version = accepted["VersionId"]

    extra = put_version(s3, key, b"%PDF-1.7\nunaccepted document")
    extra_version = extra["VersionId"]

    marker = s3.delete_object(Bucket=BUCKET, Key=key)
    marker_version = marker["VersionId"]

    assert accepted_version
    assert extra_version
    assert marker_version

    put_item(
        dynamodb,
        table_name,
        make_hygiene_document(identity, now, accepted_version),
    )

    result = hygiene.run_document_version_hygiene(
        dynamodb=dynamodb,
        s3=s3,
        config={
            "table_name": table_name,
            "index_name": "PendingDocumentExpiryIndex",
            "bucket_name": BUCKET,
            "shard_count": SHARD_COUNT,
            "max_items": 100,
        },
        now=now,
    )

    assert result["processed"] == 1
    assert result["cleaned"] == 1
    assert result["failed"] == 0

    versions = s3.list_object_versions(
        Bucket=BUCKET,
        Prefix=key,
    )

    remaining_versions = [
        item for item in versions.get("Versions", []) if item["Key"] == key
    ]

    remaining_markers = [
        item for item in versions.get("DeleteMarkers", []) if item["Key"] == key
    ]

    assert len(remaining_versions) == 1
    assert remaining_versions[0]["VersionId"] == accepted_version
    assert remaining_markers == []

    stored_document = get_item(
        dynamodb,
        table_name,
        identity["PK"],
        identity["SK"],
    )

    assert stored_document["status"] == "UPLOADED"
    assert stored_document["version_id"] == accepted_version
    assert "GSI3PK" not in stored_document
    assert "GSI3SK" not in stored_document


def test_version_hygiene_fails_closed_when_accepted_version_is_missing(
    localstack_lifecycle,
):
    fixture = localstack_lifecycle
    dynamodb = fixture["dynamodb"]
    s3 = fixture["s3"]
    table_name = fixture["table_name"]

    identity = make_document_identity()
    key = register_key(fixture, identity["object_key"])
    now = datetime.now(UTC).replace(microsecond=0)

    accepted = put_version(s3, key, b"%PDF-1.4\naccepted document")
    accepted_version = accepted["VersionId"]

    extra = put_version(s3, key, b"%PDF-1.7\nunaccepted document")
    extra_version = extra["VersionId"]

    s3.delete_object(
        Bucket=BUCKET,
        Key=key,
        VersionId=accepted_version,
    )

    put_item(
        dynamodb,
        table_name,
        make_hygiene_document(identity, now, accepted_version),
    )

    result = hygiene.run_document_version_hygiene(
        dynamodb=dynamodb,
        s3=s3,
        config={
            "table_name": table_name,
            "index_name": "PendingDocumentExpiryIndex",
            "bucket_name": BUCKET,
            "shard_count": SHARD_COUNT,
            "max_items": 100,
        },
        now=now,
    )

    assert result["processed"] == 1
    assert result["failed"] == 1
    assert result["cleaned"] == 0

    stored_document = get_item(
        dynamodb,
        table_name,
        identity["PK"],
        identity["SK"],
    )

    assert stored_document is not None
    assert stored_document["status"] == "UPLOADED"
    assert stored_document["version_id"] == accepted_version
    assert stored_document["GSI3PK"].startswith("UPLOADED#")

    versions = s3.list_object_versions(
        Bucket=BUCKET,
        Prefix=key,
    )

    remaining_versions = [
        item for item in versions.get("Versions", []) if item["Key"] == key
    ]

    assert any(item["VersionId"] == extra_version for item in remaining_versions)
