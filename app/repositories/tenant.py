from typing import Any, Protocol

import boto3
from botocore.exceptions import ClientError

from app.core.config import Settings
from app.repositories.dynamodb_serialization import serialize_transaction_items


class TenantCreationConflictError(Exception):
    """Raised when tenant creation conflicts with existing records."""


class TenantRepository(Protocol):
    def create_tenant(
        self,
        tenant: dict[str, Any],
        membership: dict[str, Any],
        audit_event: dict[str, Any],
    ) -> None: ...


class DynamoDBTenantRepository:
    def __init__(self, settings: Settings):
        dynamodb = boto3.resource(
            "dynamodb",
            region_name=settings.aws_region,
            endpoint_url=settings.dynamodb_endpoint_url,
        )

        self.tenants_table = dynamodb.Table(settings.tenants_table_name)
        self.memberships_table = dynamodb.Table(settings.memberships_table_name)
        self.audit_table = dynamodb.Table(settings.audit_events_table_name)

        self.transaction_client = boto3.client(
            "dynamodb",
            region_name=settings.aws_region,
            endpoint_url=settings.dynamodb_endpoint_url,
        )

    def create_tenant(
        self,
        tenant: dict[str, Any],
        membership: dict[str, Any],
        audit_event: dict[str, Any],
    ) -> None:
        tenant_id = tenant.get("tenant_id")
        user_id = membership.get("user_id")

        if not isinstance(tenant_id, str) or not tenant_id:
            raise ValueError("Invalid tenant identifier")

        if not isinstance(user_id, str) or not user_id:
            raise ValueError("Invalid tenant administrator identifier")

        if tenant.get("PK") != f"TENANT#{tenant_id}":
            raise ValueError("Invalid tenant partition key")

        if tenant.get("SK") != "METADATA":
            raise ValueError("Invalid tenant sort key")

        if membership.get("PK") != f"USER#{user_id}":
            raise ValueError("Invalid membership partition key")

        if membership.get("SK") != f"TENANT#{tenant_id}":
            raise ValueError("Invalid membership sort key")

        if (
            membership.get("role") != "TENANT_ADMIN"
            or membership.get("status") != "ACTIVE"
            or membership.get("tenant_id") != tenant_id
        ):
            raise ValueError("Invalid initial administrator membership")

        if (
            audit_event.get("PK") != f"TENANT#{tenant_id}#TENANT"
            or audit_event.get("tenant_id") != tenant_id
            or audit_event.get("event_type") != "TENANT_CREATED"
            or audit_event.get("actor_id") != user_id
        ):
            raise ValueError("Invalid tenant creation audit event")

        try:
            self.transaction_client.transact_write_items(
                TransactItems=serialize_transaction_items(
                    [
                        {
                            "Put": {
                                "TableName": self.tenants_table.name,
                                "Item": tenant,
                                "ConditionExpression": (
                                    "attribute_not_exists(PK) "
                                    "AND attribute_not_exists(SK)"
                                ),
                            }
                        },
                        {
                            "Put": {
                                "TableName": self.memberships_table.name,
                                "Item": membership,
                                "ConditionExpression": (
                                    "attribute_not_exists(PK) "
                                    "AND attribute_not_exists(SK)"
                                ),
                            }
                        },
                        {
                            "Put": {
                                "TableName": self.audit_table.name,
                                "Item": audit_event,
                                "ConditionExpression": (
                                    "attribute_not_exists(PK) "
                                    "AND attribute_not_exists(SK)"
                                ),
                            }
                        },
                    ]
                )
            )

        except ClientError as exc:
            error_code = exc.response.get("Error", {}).get("Code")

            if error_code == "TransactionCanceledException":
                reasons = exc.response.get("CancellationReasons")

                if (
                    isinstance(reasons, list)
                    and len(reasons) >= 3
                    and all(isinstance(reason, dict) for reason in reasons[:3])
                    and any(
                        reason.get("Code") == "ConditionalCheckFailed"
                        for reason in reasons[:3]
                    )
                ):
                    raise TenantCreationConflictError from exc

            raise
