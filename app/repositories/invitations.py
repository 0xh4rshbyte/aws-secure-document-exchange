from __future__ import annotations

import re
from typing import Any

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

from app.core.config import Settings
from app.repositories.dynamodb_serialization import (
    serialize_transaction_items,
)

_TOKEN_HASH_PATTERN = re.compile(r"^[0-9a-f]{64}$")
_INVITATION_ROLES = {"SUBMITTER", "REVIEWER"}


class InvitationRepositoryError(Exception):
    """Base exception for invitation repository failures."""


class InvitationActorAuthorizationError(InvitationRepositoryError):
    """Raised when the acting user is not an active tenant administrator."""


class InvitationStateConflictError(InvitationRepositoryError):
    """Raised when an invitation or membership cannot be mutated safely."""


class DynamoDBInvitationRepository:
    def __init__(self, settings: Settings) -> None:
        self._dynamodb = boto3.resource(
            "dynamodb",
            region_name=settings.aws_region,
            endpoint_url=settings.dynamodb_endpoint_url,
        )
        self._invitations_table = self._dynamodb.Table(settings.invitations_table_name)
        self._audit_events_table_name = settings.audit_events_table_name
        self._memberships_table_name = settings.memberships_table_name
        self._client = boto3.client(
            "dynamodb",
            region_name=settings.aws_region,
            endpoint_url=settings.dynamodb_endpoint_url,
        )

    @staticmethod
    def _validate_token_hash(token_hash: str) -> None:
        if not isinstance(token_hash, str) or not _TOKEN_HASH_PATTERN.fullmatch(
            token_hash
        ):
            raise ValueError("token_hash must be a 64-character lowercase SHA-256 hash")

    @staticmethod
    def _validate_invitation(
        invitation: dict[str, Any],
        *,
        require_token_hash: bool = True,
    ) -> None:
        if not isinstance(invitation, dict):
            raise TypeError("invitation must be a dictionary")

        required_fields = {
            "invitation_id",
            "tenant_id",
            "email",
            "role",
            "status",
            "created_at",
            "expires_at",
            "created_by",
        }

        missing = required_fields.difference(invitation)
        if missing:
            raise ValueError(
                f"invitation is missing required fields: {', '.join(sorted(missing))}"
            )

        for field in (
            "invitation_id",
            "tenant_id",
            "email",
            "created_by",
            "created_at",
        ):
            value = invitation[field]

            if not isinstance(value, str) or not value.strip():
                raise ValueError(f"{field} must be a non-empty string")

        if (
            not isinstance(invitation["role"], str)
            or invitation["role"] not in _INVITATION_ROLES
        ):
            raise ValueError("invitation role is invalid")

        if invitation["status"] != "PENDING":
            raise ValueError("new invitation must have PENDING status")

        expires_at = invitation["expires_at"]

        if isinstance(expires_at, bool) or not isinstance(expires_at, int):
            raise TypeError("expires_at must be an integer Unix timestamp")

        if expires_at <= 0:
            raise ValueError("expires_at must be a positive Unix timestamp")

        if require_token_hash:
            DynamoDBInvitationRepository._validate_token_hash(
                invitation.get("token_hash")
            )

    @staticmethod
    def _validate_audit_event(audit_event: dict[str, Any]) -> None:
        if not isinstance(audit_event, dict):
            raise TypeError("audit_event must be a dictionary")

        required = {
            "PK",
            "SK",
            "GSI1PK",
            "GSI1SK",
            "entity_type",
            "event_id",
            "timestamp",
            "event_type",
            "tenant_id",
            "actor_id",
            "actor_role",
            "invitation_id",
        }

        missing = required.difference(audit_event)
        if missing:
            raise ValueError(
                f"audit_event is missing required fields: {', '.join(sorted(missing))}"
            )

        for field in (
            "event_id",
            "timestamp",
            "tenant_id",
            "actor_id",
            "invitation_id",
        ):
            value = audit_event[field]

            if not isinstance(value, str) or not value.strip():
                raise ValueError(f"audit event {field} must be a non-empty string")

        if audit_event["entity_type"] != "AUDIT_EVENT":
            raise ValueError("audit event entity_type must be AUDIT_EVENT")

        event_type = audit_event["event_type"]

        allowed_actor_roles = {
            "INVITATION_CREATED": {"TENANT_ADMIN"},
            "INVITATION_REVOKED": {"TENANT_ADMIN"},
            "INVITATION_ACCEPTED": {"SUBMITTER", "REVIEWER"},
        }

        if event_type not in allowed_actor_roles:
            raise ValueError("unsupported invitation audit event type")

        if audit_event["actor_role"] not in allowed_actor_roles[event_type]:
            raise ValueError("invalid invitation audit actor role")

        tenant_id = audit_event["tenant_id"]
        invitation_id = audit_event["invitation_id"]
        timestamp = audit_event["timestamp"]
        event_id = audit_event["event_id"]

        expected_sk = f"EVENT#{timestamp}#{event_id}"

        if audit_event["PK"] != (f"TENANT#{tenant_id}#INVITATION#{invitation_id}"):
            raise ValueError("invalid invitation audit partition key")

        if audit_event["SK"] != expected_sk:
            raise ValueError("invalid invitation audit sort key")

        if audit_event["GSI1PK"] != f"TENANT#{tenant_id}":
            raise ValueError("invalid invitation audit tenant index")

        if audit_event["GSI1SK"] != expected_sk:
            raise ValueError("invalid invitation audit index sort key")

        forbidden_fields = {"token", "raw_token", "token_hash"}

        if forbidden_fields.intersection(audit_event):
            raise ValueError("invitation audit events must not contain token material")

    @staticmethod
    def _validate_actor(actor_id: str, tenant_id: str) -> None:
        if not isinstance(actor_id, str) or not actor_id.strip():
            raise ValueError("actor_id is required")

        if not isinstance(tenant_id, str) or not tenant_id.strip():
            raise ValueError("tenant_id is required")

    @staticmethod
    def _token_key(token_hash: str) -> dict[str, str]:
        return {
            "PK": f"TOKEN#{token_hash}",
            "SK": "INVITATION",
        }

    @staticmethod
    def _invitation_key(
        invitation_id: str,
        tenant_id: str,
    ) -> dict[str, str]:
        return {
            "PK": f"INVITATION#{invitation_id}",
            "SK": f"TENANT#{tenant_id}",
        }

    def _actor_admin_condition(self, actor_id: str, tenant_id: str) -> dict:
        return {
            "ConditionCheck": {
                "TableName": self._memberships_table_name,
                "Key": {
                    "PK": f"USER#{actor_id}",
                    "SK": f"TENANT#{tenant_id}",
                },
                "ConditionExpression": (
                    "#role = :tenant_admin "
                    "AND #status = :active "
                    "AND user_id = :actor_id "
                    "AND tenant_id = :tenant_id"
                ),
                "ExpressionAttributeNames": {
                    "#role": "role",
                    "#status": "status",
                },
                "ExpressionAttributeValues": {
                    ":tenant_admin": "TENANT_ADMIN",
                    ":active": "ACTIVE",
                    ":actor_id": actor_id,
                    ":tenant_id": tenant_id,
                },
            }
        }

    def _serialize_and_transact(
        self,
        transaction_items: list[dict],
        *,
        actor_check_index: int | None = None,
    ) -> None:
        try:
            self._client.transact_write_items(
                TransactItems=serialize_transaction_items(transaction_items)
            )
        except ClientError as exc:
            self._raise_transaction_error(
                exc,
                actor_check_index=actor_check_index,
            )
            raise

    @staticmethod
    def _raise_transaction_error(
        exc: ClientError,
        *,
        actor_check_index: int | None = None,
    ) -> None:
        error_code = exc.response.get("Error", {}).get("Code")

        if error_code != "TransactionCanceledException":
            raise exc

        reasons = exc.response.get("CancellationReasons")

        if (
            not isinstance(reasons, list)
            or not reasons
            or not all(isinstance(reason, dict) for reason in reasons)
        ):
            raise exc

        if (
            actor_check_index is not None
            and 0 <= actor_check_index < len(reasons)
            and reasons[actor_check_index].get("Code") == "ConditionalCheckFailed"
        ):
            raise InvitationActorAuthorizationError(
                "The acting user is not an active tenant administrator."
            ) from exc

        if any(
            reason.get("Code")
            in {
                "ConditionalCheckFailed",
                "TransactionConflict",
                "ItemCollectionSizeLimitExceeded",
            }
            for reason in reasons
        ):
            raise InvitationStateConflictError(
                "The invitation or membership changed and the operation could not be completed."
            ) from exc

        raise exc

    def get_invitation(self, token_hash: str) -> dict[str, Any] | None:
        self._validate_token_hash(token_hash)

        response = self._invitations_table.get_item(
            Key=self._token_key(token_hash),
            ConsistentRead=True,
        )
        return response.get("Item")

    def get_invitation_by_id(
        self,
        invitation_id: str,
        tenant_id: str,
    ) -> dict[str, Any] | None:
        if not invitation_id or not tenant_id:
            raise ValueError("invitation_id and tenant_id are required")

        response = self._invitations_table.get_item(
            Key=self._invitation_key(invitation_id, tenant_id),
            ConsistentRead=True,
        )
        return response.get("Item")

    def create_invitation(
        self,
        token_item: dict[str, Any],
        index_item: dict[str, Any],
        actor_id: str,
        audit_event: dict[str, Any],
    ) -> None:
        self._validate_invitation(token_item)
        self._validate_invitation(index_item)
        self._validate_actor(actor_id, token_item["tenant_id"])
        self._validate_audit_event(audit_event)

        invitation_id = token_item["invitation_id"]
        tenant_id = token_item["tenant_id"]
        token_hash = token_item["token_hash"]

        expected_token_key = self._token_key(token_hash)
        expected_index_key = self._invitation_key(invitation_id, tenant_id)

        if any(
            token_item.get(key) != value for key, value in expected_token_key.items()
        ):
            raise ValueError("token_item has an invalid DynamoDB key")

        if any(
            index_item.get(key) != value for key, value in expected_index_key.items()
        ):
            raise ValueError("index_item has an invalid DynamoDB key")

        shared_fields = {
            "invitation_id",
            "tenant_id",
            "email",
            "role",
            "status",
            "created_at",
            "expires_at",
            "created_by",
            "token_hash",
        }

        for field in shared_fields:
            if token_item.get(field) != index_item.get(field):
                raise ValueError(f"token_item and index_item disagree on {field!r}")

        expected_gsi1pk = f"TENANT#{tenant_id}"
        expected_gsi1sk = (
            f"CREATED#{token_item['created_at']}#INVITATION#{invitation_id}"
        )

        if index_item.get("GSI1PK") != expected_gsi1pk:
            raise ValueError("index_item has an invalid GSI1PK")

        if index_item.get("GSI1SK") != expected_gsi1sk:
            raise ValueError("index_item has an invalid GSI1SK")

        if (
            audit_event["tenant_id"] != tenant_id
            or audit_event["invitation_id"] != invitation_id
            or audit_event["actor_id"] != actor_id
            or audit_event["actor_role"] != "TENANT_ADMIN"
            or audit_event.get("email") != token_item["email"]
            or audit_event.get("role") != token_item["role"]
        ):
            raise ValueError("audit event does not match the invitation creator")

        audit_put = {
            "Put": {
                "TableName": self._audit_events_table_name,
                "Item": audit_event,
                "ConditionExpression": (
                    "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                ),
            }
        }

        transaction_items = [
            self._actor_admin_condition(actor_id, tenant_id),
            {
                "Put": {
                    "TableName": self._invitations_table.name,
                    "Item": token_item,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            },
            {
                "Put": {
                    "TableName": self._invitations_table.name,
                    "Item": index_item,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            },
            audit_put,
        ]

        self._serialize_and_transact(transaction_items, actor_check_index=0)

    def list_tenant_invitations(
        self,
        tenant_id: str,
        limit: int = 50,
        exclusive_start_key: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        if not isinstance(tenant_id, str) or not tenant_id.strip():
            raise ValueError("tenant_id is required")

        if (
            isinstance(limit, bool)
            or not isinstance(limit, int)
            or not 1 <= limit <= 100
        ):
            raise ValueError("limit must be an integer between 1 and 100")

        query_args: dict[str, Any] = {
            "IndexName": "TenantInvitationsIndex",
            "KeyConditionExpression": Key("GSI1PK").eq(f"TENANT#{tenant_id}"),
            "Limit": limit,
            "ScanIndexForward": False,
        }

        if exclusive_start_key is not None:
            query_args["ExclusiveStartKey"] = exclusive_start_key

        response = self._invitations_table.query(**query_args)

        return {
            "items": response.get("Items", []),
            "last_evaluated_key": response.get("LastEvaluatedKey"),
        }

    def revoke_invitation(
        self,
        invitation_id: str,
        tenant_id: str,
        actor_id: str,
        now_epoch: int,
        updated_at: str,
        audit_event: dict[str, Any],
    ) -> None:
        self._validate_actor(actor_id, tenant_id)
        self._validate_audit_event(audit_event)

        if isinstance(now_epoch, bool) or not isinstance(now_epoch, int):
            raise TypeError("now_epoch must be an integer Unix timestamp")

        if now_epoch <= 0:
            raise ValueError("now_epoch must be positive")

        if not isinstance(invitation_id, str) or not invitation_id.strip():
            raise ValueError("invitation_id is required")

        if not isinstance(updated_at, str) or not updated_at.strip():
            raise ValueError("updated_at is required")

        index_item = self.get_invitation_by_id(invitation_id, tenant_id)
        if index_item is None:
            raise InvitationStateConflictError("Invitation was not found.")

        self._validate_invitation(index_item)

        token_hash = index_item["token_hash"]

        if index_item["invitation_id"] != invitation_id:
            raise InvitationStateConflictError("Invitation identity does not match.")

        if index_item["tenant_id"] != tenant_id:
            raise InvitationStateConflictError("Invitation tenant does not match.")

        if (
            audit_event["tenant_id"] != tenant_id
            or audit_event["invitation_id"] != invitation_id
            or audit_event["actor_id"] != actor_id
            or audit_event["actor_role"] != "TENANT_ADMIN"
            or audit_event.get("email") != index_item["email"]
            or audit_event.get("role") != index_item["role"]
        ):
            raise ValueError("audit event does not match the revoking actor")

        token_key = self._token_key(token_hash)
        index_key = self._invitation_key(invitation_id, tenant_id)

        update_expression = (
            "SET #status = :revoked, updated_at = :updated_at, "
            "revoked_at = :updated_at, revoked_by = :actor_id"
        )
        condition_expression = (
            "#status = :pending AND expires_at > :now_epoch "
            "AND expires_at = :expires_at "
            "AND invitation_id = :invitation_id "
            "AND tenant_id = :tenant_id "
            "AND email = :email AND #role = :role "
            "AND created_at = :created_at "
            "AND created_by = :created_by "
            "AND token_hash = :token_hash"
        )
        expression_names = {
            "#status": "status",
            "#role": "role",
        }
        expression_values = {
            ":revoked": "REVOKED",
            ":pending": "PENDING",
            ":updated_at": updated_at,
            ":actor_id": actor_id,
            ":now_epoch": now_epoch,
            ":expires_at": index_item["expires_at"],
            ":invitation_id": invitation_id,
            ":tenant_id": tenant_id,
            ":email": index_item["email"],
            ":role": index_item["role"],
            ":created_at": index_item["created_at"],
            ":created_by": index_item["created_by"],
            ":token_hash": token_hash,
        }

        transaction_items = [
            self._actor_admin_condition(actor_id, tenant_id),
            {
                "Update": {
                    "TableName": self._invitations_table.name,
                    "Key": token_key,
                    "UpdateExpression": update_expression,
                    "ConditionExpression": condition_expression,
                    "ExpressionAttributeNames": expression_names,
                    "ExpressionAttributeValues": expression_values,
                }
            },
            {
                "Update": {
                    "TableName": self._invitations_table.name,
                    "Key": index_key,
                    "UpdateExpression": update_expression,
                    "ConditionExpression": condition_expression,
                    "ExpressionAttributeNames": expression_names,
                    "ExpressionAttributeValues": expression_values,
                }
            },
            {
                "Put": {
                    "TableName": self._audit_events_table_name,
                    "Item": audit_event,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            },
        ]

        self._serialize_and_transact(transaction_items, actor_check_index=0)

    def accept_invitation(
        self,
        invitation: dict[str, Any],
        membership: dict[str, Any],
        now_epoch: int,
        accepted_at: str,
        audit_event: dict[str, Any],
    ) -> None:
        self._validate_audit_event(audit_event)
        self._validate_invitation(invitation)

        token_hash = invitation["token_hash"]
        invitation_id = invitation["invitation_id"]
        tenant_id = invitation["tenant_id"]
        email = invitation["email"]
        role = invitation["role"]

        if isinstance(now_epoch, bool) or not isinstance(now_epoch, int):
            raise TypeError("now_epoch must be an integer Unix timestamp")

        if now_epoch <= 0:
            raise ValueError("now_epoch must be positive")

        if not isinstance(accepted_at, str) or not accepted_at.strip():
            raise ValueError("accepted_at is required")

        if invitation["expires_at"] <= now_epoch:
            raise InvitationStateConflictError("Invitation has expired.")

        if not isinstance(membership, dict):
            raise TypeError("membership must be a dictionary")

        user_id = membership.get("user_id")
        if not isinstance(user_id, str) or not user_id.strip():
            raise ValueError("membership user_id is required")

        expected_membership = {
            "PK": f"USER#{user_id}",
            "SK": f"TENANT#{tenant_id}",
            "GSI1PK": f"TENANT#{tenant_id}",
            "GSI1SK": f"USER#{user_id}",
            "user_id": user_id,
            "tenant_id": tenant_id,
            "role": role,
            "status": "ACTIVE",
        }

        for key, expected_value in expected_membership.items():
            if membership.get(key) != expected_value:
                raise ValueError(
                    f"membership field {key!r} does not match the invitation"
                )

        if (
            audit_event["tenant_id"] != tenant_id
            or audit_event["invitation_id"] != invitation_id
            or audit_event["actor_id"] != user_id
            or audit_event["actor_role"] != role
            or audit_event.get("email") != email
            or audit_event.get("role") != role
        ):
            raise ValueError("audit event does not match the accepting user")

        token_key = self._token_key(token_hash)
        index_key = self._invitation_key(invitation_id, tenant_id)

        update_expression = (
            "SET #status = :accepted, updated_at = :accepted_at, "
            "accepted_at = :accepted_at, accepted_by = :user_id"
        )
        condition_expression = (
            "#status = :pending AND expires_at > :now_epoch "
            "AND expires_at = :expires_at "
            "AND invitation_id = :invitation_id "
            "AND tenant_id = :tenant_id "
            "AND email = :email AND #role = :role "
            "AND created_at = :created_at "
            "AND created_by = :created_by "
            "AND token_hash = :token_hash"
        )
        expression_names = {
            "#status": "status",
            "#role": "role",
        }
        expression_values = {
            ":accepted": "ACCEPTED",
            ":pending": "PENDING",
            ":accepted_at": accepted_at,
            ":now_epoch": now_epoch,
            ":expires_at": invitation["expires_at"],
            ":invitation_id": invitation_id,
            ":tenant_id": tenant_id,
            ":email": email,
            ":role": role,
            ":created_at": invitation["created_at"],
            ":created_by": invitation["created_by"],
            ":token_hash": token_hash,
            ":user_id": user_id,
        }

        transaction_items = [
            {
                "Update": {
                    "TableName": self._invitations_table.name,
                    "Key": token_key,
                    "UpdateExpression": update_expression,
                    "ConditionExpression": condition_expression,
                    "ExpressionAttributeNames": expression_names,
                    "ExpressionAttributeValues": expression_values,
                }
            },
            {
                "Update": {
                    "TableName": self._invitations_table.name,
                    "Key": index_key,
                    "UpdateExpression": update_expression,
                    "ConditionExpression": condition_expression,
                    "ExpressionAttributeNames": expression_names,
                    "ExpressionAttributeValues": expression_values,
                }
            },
            {
                "Put": {
                    "TableName": self._memberships_table_name,
                    "Item": membership,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            },
            {
                "Put": {
                    "TableName": self._audit_events_table_name,
                    "Item": audit_event,
                    "ConditionExpression": (
                        "attribute_not_exists(PK) AND attribute_not_exists(SK)"
                    ),
                }
            },
        ]

        self._serialize_and_transact(transaction_items)
