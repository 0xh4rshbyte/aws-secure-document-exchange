import argparse
import re
import sys
from datetime import UTC, datetime
from uuid import UUID, uuid4

import boto3
from boto3.dynamodb.types import TypeDeserializer, TypeSerializer
from botocore.exceptions import ClientError

from app.core.config import get_settings

TENANT_ID_PATTERN = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$")


def get_timestamp() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds").replace("+00:00", "Z")


def validate_tenant_id(tenant_id: str) -> str:
    if not isinstance(tenant_id, str) or not TENANT_ID_PATTERN.fullmatch(tenant_id):
        raise ValueError("Invalid tenant ID format")

    return tenant_id


def validate_cognito_user(cognito, user_pool_id: str, username: str) -> dict:
    """Resolve and validate a Cognito user using its actual account record."""

    if not username or len(username) > 128:
        raise ValueError("Invalid Cognito username")

    response = cognito.admin_get_user(
        UserPoolId=user_pool_id,
        Username=username,
    )

    if response.get("Enabled") is not True:
        raise ValueError("Cognito account is disabled")

    if response.get("UserStatus") != "CONFIRMED":
        raise ValueError(
            "Cognito account must be CONFIRMED before administrator provisioning"
        )

    attributes = response.get("UserAttributes", [])

    sub_values = [
        attribute["Value"] for attribute in attributes if attribute.get("Name") == "sub"
    ]

    if len(sub_values) != 1:
        raise ValueError("Cognito account has an invalid sub attribute")

    user_id = sub_values[0]

    try:
        UUID(user_id)
    except (ValueError, TypeError, AttributeError) as exc:
        raise ValueError("Cognito sub is not a valid UUID") from exc

    return {
        "user_id": user_id,
        "username": username,
        "status": response["UserStatus"],
    }


def serialize_item(item: dict) -> dict:
    serializer = TypeSerializer()
    return {key: serializer.serialize(value) for key, value in item.items()}


def ensure_no_active_tenant_admin(
    dynamodb,
    memberships_table: str,
    tenant_id: str,
) -> None:
    """Reject bootstrap if an active tenant administrator already exists.

    TenantMembersIndex is eventually consistent, so this is a preflight
    safeguard rather than an authoritative uniqueness guarantee.
    """

    deserializer = TypeDeserializer()
    exclusive_start_key = None

    while True:
        query_args = {
            "TableName": memberships_table,
            "IndexName": "TenantMembersIndex",
            "KeyConditionExpression": "#gsi1pk = :tenant_pk",
            "ExpressionAttributeNames": {
                "#gsi1pk": "GSI1PK",
                "#role": "role",
                "#status": "status",
                "#tenant_id": "tenant_id",
            },
            "ExpressionAttributeValues": {
                ":tenant_pk": {"S": f"TENANT#{tenant_id}"},
            },
            "ProjectionExpression": "#role, #status, #tenant_id",
        }

        if exclusive_start_key is not None:
            query_args["ExclusiveStartKey"] = exclusive_start_key

        response = dynamodb.query(**query_args)

        for raw_item in response.get("Items", []):
            item = {
                key: deserializer.deserialize(value) for key, value in raw_item.items()
            }

            if (
                item.get("tenant_id") == tenant_id
                and item.get("role") == "TENANT_ADMIN"
                and item.get("status") == "ACTIVE"
            ):
                raise ValueError(
                    "An active TENANT_ADMIN already exists for this tenant. "
                    "Refusing first-admin bootstrap."
                )

        exclusive_start_key = response.get("LastEvaluatedKey")

        if not exclusive_start_key:
            break


def build_membership_item(
    tenant_id: str,
    user_id: str,
    timestamp: str,
) -> dict:
    return {
        "PK": f"USER#{user_id}",
        "SK": f"TENANT#{tenant_id}",
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": f"USER#{user_id}",
        "user_id": user_id,
        "tenant_id": tenant_id,
        "role": "TENANT_ADMIN",
        "status": "ACTIVE",
        "created_at": timestamp,
        "updated_at": timestamp,
    }


def build_audit_event(
    tenant_id: str,
    user_id: str,
    actor_arn: str,
    timestamp: str,
    request_id: str,
) -> dict:
    event_id = str(uuid4())
    event_sort_key = f"EVENT#{timestamp}#{event_id}"

    return {
        "PK": f"TENANT#{tenant_id}#MEMBERSHIP#{user_id}",
        "SK": event_sort_key,
        "GSI1PK": f"TENANT#{tenant_id}",
        "GSI1SK": event_sort_key,
        "entity_type": "AUDIT_EVENT",
        "event_id": event_id,
        "event_type": "TENANT_ADMIN_PROVISIONED",
        "tenant_id": tenant_id,
        "target_user_id": user_id,
        "actor_id": actor_arn,
        "actor_role": "PROVISIONING_OPERATOR",
        "new_role": "TENANT_ADMIN",
        "new_status": "ACTIVE",
        "timestamp": timestamp,
        "request_id": request_id,
    }


def build_bootstrap_control_item(
    tenant_id: str,
    user_id: str,
    actor_arn: str,
    timestamp: str,
) -> dict:
    return {
        "PK": f"TENANT#{tenant_id}#CONTROL",
        "SK": "ADMIN#CONTROL",
        "entity_type": "TENANT_BOOTSTRAP_CONTROL",
        "control_type": "FIRST_ADMIN_BOOTSTRAP",
        "tenant_id": tenant_id,
        "admin_user_id": user_id,
        "actor_arn": actor_arn,
        "created_at": timestamp,
    }


def build_transaction(
    memberships_table: str,
    audit_table: str,
    tenant_id: str,
    user_id: str,
    actor_arn: str,
    timestamp: str,
    request_id: str,
) -> list[dict]:
    membership = build_membership_item(
        tenant_id,
        user_id,
        timestamp,
    )

    audit_event = build_audit_event(
        tenant_id,
        user_id,
        actor_arn,
        timestamp,
        request_id,
    )

    control = build_bootstrap_control_item(
        tenant_id,
        user_id,
        actor_arn,
        timestamp,
    )

    absent_condition = "attribute_not_exists(PK) AND attribute_not_exists(SK)"

    return [
        {
            "Put": {
                "TableName": memberships_table,
                "Item": serialize_item(membership),
                "ConditionExpression": absent_condition,
            }
        },
        {
            "Put": {
                "TableName": audit_table,
                "Item": serialize_item(audit_event),
                "ConditionExpression": absent_condition,
            }
        },
        {
            "Put": {
                "TableName": memberships_table,
                "Item": serialize_item(control),
                "ConditionExpression": absent_condition,
            }
        },
    ]


def provision_tenant_admin(
    dynamodb,
    memberships_table: str,
    audit_table: str,
    tenant_id: str,
    user_id: str,
    actor_arn: str,
) -> str:
    """Atomically create the first administrator and its audit records."""

    timestamp = get_timestamp()
    request_id = str(uuid4())

    transactions = build_transaction(
        memberships_table=memberships_table,
        audit_table=audit_table,
        tenant_id=tenant_id,
        user_id=user_id,
        actor_arn=actor_arn,
        timestamp=timestamp,
        request_id=request_id,
    )

    dynamodb.transact_write_items(
        TransactItems=transactions,
        ClientRequestToken=request_id,
    )

    return request_id


def assume_tenant_admin_provisioner_role(sts, caller: dict, region: str):
    """Assume the dedicated tenant administrator provisioning role."""

    actor_arn = caller.get("Arn")
    account_id = caller.get("Account")

    if (
        not isinstance(actor_arn, str)
        or not isinstance(account_id, str)
        or not re.fullmatch(r"\d{12}", account_id)
    ):
        raise ValueError("Unable to establish AWS operator identity")

    arn_parts = actor_arn.split(":", 5)
    if (
        len(arn_parts) != 6
        or arn_parts[0] != "arn"
        or arn_parts[4] != account_id
        or arn_parts[2] not in {"sts", "iam"}
    ):
        raise ValueError("AWS operator ARN is invalid or does not match its account")

    role_arn = (
        f"arn:{arn_parts[1]}:iam::{account_id}:role/cloudsec-tenant-admin-provisioner"
    )

    response = sts.assume_role(
        RoleArn=role_arn,
        RoleSessionName=f"tenant-admin-bootstrap-{uuid4().hex[:16]}",
        DurationSeconds=900,
    )

    credentials = response.get("Credentials")
    if not isinstance(credentials, dict):
        raise ValueError("STS AssumeRole returned no credentials")

    access_key = credentials.get("AccessKeyId")
    secret_key = credentials.get("SecretAccessKey")
    session_token = credentials.get("SessionToken")

    if not all(
        isinstance(value, str) and value
        for value in (access_key, secret_key, session_token)
    ):
        raise ValueError("STS AssumeRole returned incomplete credentials")

    session = boto3.Session(
        aws_access_key_id=access_key,
        aws_secret_access_key=secret_key,
        aws_session_token=session_token,
        region_name=region,
    )

    return session, role_arn


def parse_args():
    parser = argparse.ArgumentParser(
        description="Provision the first administrator of a tenant."
    )

    parser.add_argument(
        "--tenant-id",
        required=True,
        help="Existing tenant identifier.",
    )

    parser.add_argument(
        "--cognito-username",
        required=True,
        help="Username of the confirmed Cognito account.",
    )

    parser.add_argument(
        "--execute",
        action="store_true",
        help="Execute the provisioning transaction. Default is dry run.",
    )

    parser.add_argument(
        "--confirm-tenant-id",
        help="Must exactly match --tenant-id when using --execute.",
    )

    return parser.parse_args()


def main() -> int:
    args = parse_args()

    try:
        tenant_id = validate_tenant_id(args.tenant_id)

        if args.execute and args.confirm_tenant_id != tenant_id:
            raise ValueError(
                "--execute requires --confirm-tenant-id matching --tenant-id exactly"
            )

        settings = get_settings()
        settings.validate_cognito_configuration()

        sts = boto3.client("sts", region_name=settings.aws_region)

        caller = sts.get_caller_identity()
        actor_arn = caller.get("Arn")

        if not isinstance(actor_arn, str) or not actor_arn.startswith("arn:"):
            raise ValueError("Unable to establish AWS operator identity")

        assumed_session, role_arn = assume_tenant_admin_provisioner_role(
            sts=sts,
            caller=caller,
            region=settings.aws_region,
        )

        cognito = assumed_session.client(
            "cognito-idp",
            region_name=settings.cognito_region,
        )

        dynamodb = assumed_session.client(
            "dynamodb",
            region_name=settings.aws_region,
            endpoint_url=settings.dynamodb_endpoint_url,
        )

        user = validate_cognito_user(
            cognito,
            settings.cognito_user_pool_id,
            args.cognito_username,
        )

        ensure_no_active_tenant_admin(
            dynamodb=dynamodb,
            memberships_table=settings.memberships_table_name,
            tenant_id=tenant_id,
        )

        print("\n===== TENANT ADMIN PROVISIONING =====")
        print(f"Tenant ID:       {tenant_id}")
        print(f"Cognito user:    {user['username']}")
        print(f"Cognito sub:     {user['user_id']}")
        print(f"Account status:  {user['status']}")
        print(f"Operator ARN:    {actor_arn}")
        print(f"Provisioner role: {role_arn}")
        print(f"Membership table: {settings.memberships_table_name}")
        print(f"Audit table:      {settings.audit_events_table_name}")

        if not args.execute:
            print("\nDRY RUN: No AWS resources were modified.")
            print("Review the details before executing.")
            return 0

        request_id = provision_tenant_admin(
            dynamodb=dynamodb,
            memberships_table=settings.memberships_table_name,
            audit_table=settings.audit_events_table_name,
            tenant_id=tenant_id,
            user_id=user["user_id"],
            actor_arn=actor_arn,
        )

        print("\nSUCCESS: Initial tenant administrator provisioned.")
        print(f"Request ID: {request_id}")
        return 0

    except (ValueError, ClientError) as exc:
        if isinstance(exc, ClientError):
            error = exc.response.get("Error", {})
            message = error.get("Message", "AWS operation failed")
            code = error.get("Code", "Unknown")
            print(f"\nAWS ERROR [{code}]: {message}", file=sys.stderr)
        else:
            print(f"\nERROR: {exc}", file=sys.stderr)

        return 1


if __name__ == "__main__":
    sys.exit(main())
