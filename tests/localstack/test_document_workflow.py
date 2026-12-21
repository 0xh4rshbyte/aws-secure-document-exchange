import os
from urllib.parse import parse_qs, urlparse

import boto3
import httpx
import pytest
from botocore.config import Config

from app.core.authorization import get_membership_repository
from app.core.config import Settings
from app.core.security import AuthenticatedUser, get_current_user
from app.main import app
from app.repositories.audit import DynamoDBAuditRepository
from app.repositories.document import DynamoDBDocumentRepository
from app.repositories.membership import DynamoDBMembershipRepository
from app.repositories.submission import DynamoDBSubmissionRepository
from app.services.audit import get_audit_repository
from app.services.documents import get_document_repository, get_storage_service
from app.services.storage import S3StorageService
from app.services.submissions import get_submission_repository

ENDPOINT = os.getenv("LOCALSTACK_ENDPOINT_URL", "http://localhost:4566")
BUCKET = os.getenv("LOCALSTACK_S3_BUCKET")
KMS_KEY_ARN = os.getenv("LOCALSTACK_KMS_KEY_ARN")

SUBMISSIONS_TABLE = "cloudsec-localstack-submissions"
MEMBERSHIPS_TABLE = "cloudsec-localstack-memberships"
AUDIT_TABLE = "cloudsec-localstack-audit-events"

TENANT_ID = "tenant-a"
SUBMISSION_ID = "submission-123"
USER_ID = "user-a"

PDF_CONTENT = b"%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n"


def _aws_client(service):
    return boto3.client(
        service,
        region_name="ap-south-1",
        endpoint_url=ENDPOINT,
        aws_access_key_id="test",
        aws_secret_access_key="test",
        config=Config(
            signature_version="s3v4",
            s3={"addressing_style": "path"},
        ),
    )


def _create_table(dynamodb, name, created_tables, indexes=()):
    attribute_definitions = [
        {"AttributeName": "PK", "AttributeType": "S"},
        {"AttributeName": "SK", "AttributeType": "S"},
    ]

    global_indexes = []

    for index_name, partition_key, sort_key, projection in indexes:
        attribute_definitions.extend(
            [
                {"AttributeName": partition_key, "AttributeType": "S"},
                {"AttributeName": sort_key, "AttributeType": "S"},
            ]
        )

        global_indexes.append(
            {
                "IndexName": index_name,
                "KeySchema": [
                    {"AttributeName": partition_key, "KeyType": "HASH"},
                    {"AttributeName": sort_key, "KeyType": "RANGE"},
                ],
                "Projection": projection,
            }
        )

    params = {
        "TableName": name,
        "KeySchema": [
            {"AttributeName": "PK", "KeyType": "HASH"},
            {"AttributeName": "SK", "KeyType": "RANGE"},
        ],
        "AttributeDefinitions": attribute_definitions,
        "BillingMode": "PAY_PER_REQUEST",
    }

    if global_indexes:
        params["GlobalSecondaryIndexes"] = global_indexes

    if name not in created_tables:
        created_tables.append(name)
    dynamodb.create_table(**params)
    dynamodb.Table(name).wait_until_exists()


def _cleanup_workflow_fixture(dynamodb, s3, created_tables, original_overrides):
    cleanup_errors = []

    # Restore process-global application state independently of AWS cleanup.
    try:
        app.dependency_overrides.clear()
        app.dependency_overrides.update(original_overrides)
    except Exception as exc:
        cleanup_errors.append(f"Dependency override restoration: {exc!r}")

    # Clean S3 independently so failures cannot bypass table cleanup.
    try:
        if s3 is None:
            raise RuntimeError("S3 client was not initialized")

        test_prefix = f"tenants/{TENANT_ID}/submissions/{SUBMISSION_ID}/"
        paginator = s3.get_paginator("list_object_versions")

        for page in paginator.paginate(
            Bucket=BUCKET,
            Prefix=test_prefix,
        ):
            objects = [
                {"Key": item["Key"], "VersionId": item["VersionId"]}
                for item in (page.get("Versions", []) + page.get("DeleteMarkers", []))
            ]

            for offset in range(0, len(objects), 1000):
                result = s3.delete_objects(
                    Bucket=BUCKET,
                    Delete={
                        "Objects": objects[offset : offset + 1000],
                        "Quiet": True,
                    },
                )

                errors = result.get("Errors", [])
                if errors:
                    raise RuntimeError(
                        f"Failed to clean up workflow S3 objects: {errors}"
                    )
    except Exception as exc:
        cleanup_errors.append(f"S3 cleanup: {exc!r}")

    # Attempt every table cleanup even if another table fails.
    for name in reversed(created_tables):
        try:
            table = dynamodb.Table(name)
            table.delete()
            table.wait_until_not_exists()
        except dynamodb.meta.client.exceptions.ResourceNotFoundException:
            pass
        except Exception as exc:
            cleanup_errors.append(f"DynamoDB table {name} cleanup: {exc!r}")

    if cleanup_errors:
        raise RuntimeError(
            "LocalStack workflow fixture cleanup failed: " + "; ".join(cleanup_errors)
        )


@pytest.fixture
def localstack_workflow(monkeypatch):
    if os.getenv("RUN_LOCALSTACK_TESTS") != "1":
        pytest.skip("Set RUN_LOCALSTACK_TESTS=1 to run LocalStack tests")

    # Ensure every boto3 client/resource created by the application uses
    # dummy LocalStack credentials, never the user's real AWS profile.
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "test")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "test")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "ap-south-1")
    monkeypatch.setenv("AWS_EC2_METADATA_DISABLED", "true")
    monkeypatch.delenv("AWS_PROFILE", raising=False)
    monkeypatch.delenv("AWS_DEFAULT_PROFILE", raising=False)

    if not BUCKET or not KMS_KEY_ARN:
        pytest.fail(
            "LocalStack S3 configuration is missing. "
            "Run scripts/localstack/setup.sh and source its environment file."
        )

    if not ENDPOINT.startswith(("http://localhost:", "http://127.0.0.1:")):
        pytest.fail("LocalStack endpoint must use localhost HTTP")

    health = httpx.get(f"{ENDPOINT}/_localstack/health", timeout=5)
    health.raise_for_status()
    health_data = health.json()

    if health_data.get("features", {}).get("persistence") != "disabled":
        pytest.fail("LocalStack persistence must be disabled")

    services = health_data.get("services", {})
    accepted_states = {"running", "available"}
    if (
        services.get("dynamodb") not in accepted_states
        or services.get("s3") not in accepted_states
    ):
        pytest.fail("LocalStack DynamoDB and S3 are not available")

    dynamodb = boto3.resource(
        "dynamodb",
        region_name="ap-south-1",
        endpoint_url=ENDPOINT,
        aws_access_key_id="test",
        aws_secret_access_key="test",
    )

    created_tables = []
    original_overrides = app.dependency_overrides.copy()
    s3 = None

    try:
        # Remove tables left by an interrupted test run. Register them first
        # so the finalizer retries deletion if this cleanup is interrupted.
        existing = {table.name for table in dynamodb.tables.all()}
        for name in (SUBMISSIONS_TABLE, MEMBERSHIPS_TABLE, AUDIT_TABLE):
            if name in existing:
                if name not in created_tables:
                    created_tables.append(name)
                dynamodb.Table(name).delete()
                dynamodb.Table(name).wait_until_not_exists()

        s3 = _aws_client("s3")

        include_submission = {
            "ProjectionType": "INCLUDE",
            "NonKeyAttributes": [
                "tenant_id",
                "submission_id",
                "owner_id",
                "status",
                "created_at",
                "updated_at",
                "version",
                "title",
            ],
        }

        _create_table(
            dynamodb,
            SUBMISSIONS_TABLE,
            created_tables,
            indexes=(
                ("OwnerIndex", "GSI1PK", "GSI1SK", include_submission),
                ("TenantStatusIndex", "GSI2PK", "GSI2SK", include_submission),
                (
                    "PendingDocumentExpiryIndex",
                    "GSI3PK",
                    "GSI3SK",
                    {
                        "ProjectionType": "INCLUDE",
                        "NonKeyAttributes": [
                            "tenant_id",
                            "entity_type",
                            "submission_id",
                            "document_id",
                            "object_key",
                            "size_bytes",
                            "expires_at",
                            "status",
                        ],
                    },
                ),
                (
                    "PendingDocumentCleanupIndex",
                    "GSI4PK",
                    "GSI4SK",
                    {
                        "ProjectionType": "INCLUDE",
                        "NonKeyAttributes": [
                            "tenant_id",
                            "submission_id",
                            "document_id",
                            "object_key",
                            "expires_at",
                            "cleanup_after",
                            "cleanup_attempts",
                            "status",
                        ],
                    },
                ),
            ),
        )

        _create_table(
            dynamodb,
            MEMBERSHIPS_TABLE,
            created_tables,
            indexes=(
                (
                    "TenantMembersIndex",
                    "GSI1PK",
                    "GSI1SK",
                    {
                        "ProjectionType": "INCLUDE",
                        "NonKeyAttributes": [
                            "user_id",
                            "tenant_id",
                            "role",
                            "status",
                            "created_at",
                        ],
                    },
                ),
            ),
        )

        _create_table(
            dynamodb,
            AUDIT_TABLE,
            created_tables,
            indexes=(
                (
                    "TenantAuditIndex",
                    "GSI1PK",
                    "GSI1SK",
                    {"ProjectionType": "ALL"},
                ),
            ),
        )

        settings = Settings(
            aws_region="ap-south-1",
            dynamodb_endpoint_url=ENDPOINT,
            submissions_table_name=SUBMISSIONS_TABLE,
            memberships_table_name=MEMBERSHIPS_TABLE,
            audit_events_table_name=AUDIT_TABLE,
            documents_bucket_name=BUCKET,
            documents_kms_key_arn=KMS_KEY_ARN,
        )

        repositories = {
            "submissions": DynamoDBSubmissionRepository(settings),
            "documents": DynamoDBDocumentRepository(settings),
            "memberships": DynamoDBMembershipRepository(settings),
            "audit": DynamoDBAuditRepository(settings),
        }

        storage = S3StorageService(settings, s3_client=s3)

        # Seed an active submitter membership.
        dynamodb.Table(MEMBERSHIPS_TABLE).put_item(
            Item={
                "PK": f"USER#{USER_ID}",
                "SK": f"TENANT#{TENANT_ID}",
                "user_id": USER_ID,
                "tenant_id": TENANT_ID,
                "role": "SUBMITTER",
                "status": "ACTIVE",
                "GSI1PK": f"TENANT#{TENANT_ID}",
                "GSI1SK": USER_ID,
                "created_at": "2026-11-22T10:00:00Z",
            }
        )

        # Seed a draft submission with the same index structure as the
        # existing integration-test submission_factory fixture.
        created_at = "2026-11-22T10:00:00Z"

        dynamodb.Table(SUBMISSIONS_TABLE).put_item(
            Item={
                "PK": f"TENANT#{TENANT_ID}",
                "SK": f"SUBMISSION#{SUBMISSION_ID}",
                "entity_type": "SUBMISSION",
                "tenant_id": TENANT_ID,
                "submission_id": SUBMISSION_ID,
                "owner_id": USER_ID,
                "title": f"Assessment {SUBMISSION_ID}",
                "status": "DRAFT",
                "created_at": created_at,
                "updated_at": created_at,
                "version": 1,
                "total_document_count": 0,
                "total_document_bytes": 0,
                "pending_document_count": 0,
                "pending_document_bytes": 0,
                "uploaded_document_count": 0,
                "uploaded_document_bytes": 0,
                "GSI1PK": f"TENANT#{TENANT_ID}#USER#{USER_ID}",
                "GSI1SK": (
                    f"CREATED#{created_at}#TENANT#{TENANT_ID}#SUBMISSION#{SUBMISSION_ID}"
                ),
                "GSI2PK": f"TENANT#{TENANT_ID}#STATUS#DRAFT",
                "GSI2SK": f"CREATED#{created_at}#SUBMISSION#{SUBMISSION_ID}",
            }
        )

        async def test_identity():
            return AuthenticatedUser(
                sub=USER_ID,
                client_id="localstack-test-client",
                token_use="access",
                scope="openid email cloudsec-api/access",
            )

        app.dependency_overrides[get_current_user] = test_identity
        app.dependency_overrides[get_membership_repository] = lambda: repositories[
            "memberships"
        ]
        app.dependency_overrides[get_submission_repository] = lambda: repositories[
            "submissions"
        ]
        app.dependency_overrides[get_document_repository] = lambda: repositories[
            "documents"
        ]
        app.dependency_overrides[get_audit_repository] = lambda: repositories["audit"]
        app.dependency_overrides[get_storage_service] = lambda: storage

        yield {
            "dynamodb": dynamodb,
            "s3": s3,
            "repositories": repositories,
            "settings": settings,
        }

    finally:
        _cleanup_workflow_fixture(
            dynamodb,
            s3,
            created_tables,
            original_overrides,
        )


@pytest.mark.anyio
async def test_document_upload_completion_download_and_tenant_isolation(
    localstack_workflow,
):
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app),
        base_url="http://test",
    ) as client:
        base = f"/api/v1/tenants/{TENANT_ID}/submissions/{SUBMISSION_ID}/documents"

        # 1. Request a real upload reservation through the API.
        upload_response = await client.post(
            base,
            json={
                "filename": "invoice.pdf",
                "content_type": "application/pdf",
                "size_bytes": len(PDF_CONTENT),
            },
        )

        assert upload_response.status_code == 201, upload_response.text
        upload_data = upload_response.json()

        document_id = upload_data["document_id"]
        assert document_id
        assert upload_data["expires_in"] == 300

        # 2. Upload the actual PDF to LocalStack S3 using the generated
        # presigned POST policy.
        with httpx.Client(trust_env=False, timeout=30) as s3_client:
            s3_upload = s3_client.post(
                upload_data["upload_url"],
                data=upload_data["upload_fields"],
                files={
                    "file": (
                        "invoice.pdf",
                        PDF_CONTENT,
                        "application/pdf",
                    )
                },
            )

        assert s3_upload.status_code in (200, 201, 204), s3_upload.text

        # 3. Complete the upload through the API. This performs real
        # S3 metadata/content validation and a DynamoDB transaction.
        complete_response = await client.post(f"{base}/{document_id}/complete")

        assert complete_response.status_code == 200, complete_response.text
        completed = complete_response.json()

        assert completed["document_id"] == document_id
        assert completed["status"] == "UPLOADED"
        assert completed["filename"] == "invoice.pdf"
        assert completed["size_bytes"] == len(PDF_CONTENT)

        # 4. Verify persisted document state and submission counters.
        document = localstack_workflow["repositories"]["documents"].get_document(
            TENANT_ID,
            SUBMISSION_ID,
            document_id,
        )

        assert document is not None
        assert document["status"] == "UPLOADED"
        assert document["version_id"]
        assert document["object_key"].startswith(
            f"tenants/{TENANT_ID}/submissions/{SUBMISSION_ID}/"
        )

        submission = localstack_workflow["repositories"]["submissions"].get_submission(
            TENANT_ID,
            SUBMISSION_ID,
        )

        assert submission["pending_document_count"] == 0
        assert submission["pending_document_bytes"] == 0
        assert submission["uploaded_document_count"] == 1
        assert submission["uploaded_document_bytes"] == len(PDF_CONTENT)
        assert submission["total_document_count"] == 1
        assert submission["total_document_bytes"] == len(PDF_CONTENT)

        # 5. Request a download URL through the API.
        download_response = await client.get(f"{base}/{document_id}/download")

        assert download_response.status_code == 200, download_response.text
        download_data = download_response.json()

        download_url = download_data["download_url"]
        assert download_url

        # The URL must target the exact uploaded S3 object version.
        query = parse_qs(urlparse(download_url).query)
        version_values = query.get("versionId") or query.get("VersionId")

        assert version_values
        assert version_values[0] == document["version_id"]

        # 6. Retrieve the file using the generated signed download URL.
        with httpx.Client(trust_env=False, timeout=30) as s3_client:
            downloaded = s3_client.get(download_url)

        assert downloaded.status_code == 200, downloaded.text
        assert downloaded.content == PDF_CONTENT

        # 7. A user without membership in another tenant must be denied.
        denied_response = await client.get(
            f"/api/v1/tenants/tenant-b/submissions/{SUBMISSION_ID}/documents"
        )

        assert denied_response.status_code == 403, denied_response.text
