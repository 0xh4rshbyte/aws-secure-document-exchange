from unittest.mock import MagicMock
from types import SimpleNamespace
from uuid import UUID

import pytest
from boto3.dynamodb.types import TypeDeserializer
from botocore.exceptions import ClientError

from scripts.provision_tenant_admin import (
    build_audit_event,
    build_bootstrap_control_item,
    build_membership_item,
    build_transaction,
    provision_tenant_admin,
    serialize_item,
    validate_cognito_user,
    validate_tenant_id,
)

deserializer = TypeDeserializer()

TENANT_ID = "tenant-a"
USER_ID = "123e4567-e89b-12d3-a456-426614174000"
ACTOR_ARN = "arn:aws:sts::117088935455:assumed-role/CloudSecurityProjectAdmin/operator"
TIMESTAMP = "2026-12-01T10:00:00Z"


def deserialize_item(item):
    return {key: deserializer.deserialize(value) for key, value in item.items()}


def make_client_error(code):
    return ClientError(
        {
            "Error": {
                "Code": code,
                "Message": "Test error",
            }
        },
        "TransactWriteItems",
    )


def test_validate_tenant_id_accepts_valid_identifier():
    assert validate_tenant_id("tenant-a") == "tenant-a"


@pytest.mark.parametrize(
    "tenant_id",
    [
        "",
        "tenant with spaces",
        "tenant/a",
        "tenant#admin",
        "-tenant",
        "a" * 65,
    ],
)
def test_validate_tenant_id_rejects_invalid_identifier(tenant_id):
    with pytest.raises(ValueError):
        validate_tenant_id(tenant_id)


def test_validate_cognito_user_returns_verified_sub():
    cognito = MagicMock()
    cognito.admin_get_user.return_value = {
        "Enabled": True,
        "UserStatus": "CONFIRMED",
        "UserAttributes": [
            {"Name": "email", "Value": "admin@example.com"},
            {"Name": "sub", "Value": USER_ID},
        ],
    }

    result = validate_cognito_user(
        cognito,
        "ap-south-1_testpool",
        "admin@example.com",
    )

    assert result == {
        "user_id": USER_ID,
        "username": "admin@example.com",
        "status": "CONFIRMED",
    }

    cognito.admin_get_user.assert_called_once_with(
        UserPoolId="ap-south-1_testpool",
        Username="admin@example.com",
    )


def test_validate_cognito_user_rejects_disabled_account():
    cognito = MagicMock()
    cognito.admin_get_user.return_value = {
        "Enabled": False,
        "UserStatus": "CONFIRMED",
        "UserAttributes": [{"Name": "sub", "Value": USER_ID}],
    }

    with pytest.raises(ValueError, match="disabled"):
        validate_cognito_user(
            cognito,
            "ap-south-1_testpool",
            "admin@example.com",
        )


def test_validate_cognito_user_rejects_unconfirmed_account():
    cognito = MagicMock()
    cognito.admin_get_user.return_value = {
        "Enabled": True,
        "UserStatus": "FORCE_CHANGE_PASSWORD",
        "UserAttributes": [{"Name": "sub", "Value": USER_ID}],
    }

    with pytest.raises(ValueError, match="CONFIRMED"):
        validate_cognito_user(
            cognito,
            "ap-south-1_testpool",
            "admin@example.com",
        )


@pytest.mark.parametrize(
    "attributes",
    [
        [],
        [{"Name": "email", "Value": "admin@example.com"}],
        [
            {"Name": "sub", "Value": USER_ID},
            {"Name": "sub", "Value": USER_ID},
        ],
        [{"Name": "sub", "Value": "not-a-uuid"}],
    ],
)
def test_validate_cognito_user_rejects_invalid_sub(attributes):
    cognito = MagicMock()
    cognito.admin_get_user.return_value = {
        "Enabled": True,
        "UserStatus": "CONFIRMED",
        "UserAttributes": attributes,
    }

    with pytest.raises(ValueError):
        validate_cognito_user(
            cognito,
            "ap-south-1_testpool",
            "admin@example.com",
        )


def test_build_membership_item():
    item = build_membership_item(
        TENANT_ID,
        USER_ID,
        TIMESTAMP,
    )

    assert item == {
        "PK": f"USER#{USER_ID}",
        "SK": f"TENANT#{TENANT_ID}",
        "GSI1PK": f"TENANT#{TENANT_ID}",
        "GSI1SK": f"USER#{USER_ID}",
        "user_id": USER_ID,
        "tenant_id": TENANT_ID,
        "role": "TENANT_ADMIN",
        "status": "ACTIVE",
        "created_at": TIMESTAMP,
        "updated_at": TIMESTAMP,
    }


def test_build_audit_event_matches_project_conventions():
    event = build_audit_event(
        TENANT_ID,
        USER_ID,
        ACTOR_ARN,
        TIMESTAMP,
        "request-123",
    )

    assert event["PK"] == (f"TENANT#{TENANT_ID}#MEMBERSHIP#{USER_ID}")
    assert event["SK"].startswith(f"EVENT#{TIMESTAMP}#")
    assert event["GSI1PK"] == f"TENANT#{TENANT_ID}"
    assert event["GSI1SK"] == event["SK"]
    assert event["entity_type"] == "AUDIT_EVENT"
    assert event["event_type"] == "TENANT_ADMIN_PROVISIONED"
    assert event["target_user_id"] == USER_ID
    assert event["actor_id"] == ACTOR_ARN
    assert event["actor_role"] == "PROVISIONING_OPERATOR"
    assert event["new_role"] == "TENANT_ADMIN"
    assert event["new_status"] == "ACTIVE"
    assert event["timestamp"] == TIMESTAMP
    assert event["request_id"] == "request-123"

    UUID(event["event_id"])


def test_build_bootstrap_control_item_is_not_in_membership_index():
    item = build_bootstrap_control_item(
        TENANT_ID,
        USER_ID,
        ACTOR_ARN,
        TIMESTAMP,
    )

    assert item["PK"] == f"TENANT#{TENANT_ID}#CONTROL"
    assert item["SK"] == "ADMIN#CONTROL"
    assert item["tenant_id"] == TENANT_ID
    assert item["admin_user_id"] == USER_ID
    assert item["actor_arn"] == ACTOR_ARN
    assert item["control_type"] == "FIRST_ADMIN_BOOTSTRAP"
    assert "GSI1PK" not in item
    assert "GSI1SK" not in item


def test_serialize_item_produces_dynamodb_attribute_values():
    item = {
        "PK": "USER#user-a",
        "role": "TENANT_ADMIN",
        "status": "ACTIVE",
    }

    serialized = serialize_item(item)

    assert serialized == {
        "PK": {"S": "USER#user-a"},
        "role": {"S": "TENANT_ADMIN"},
        "status": {"S": "ACTIVE"},
    }


def test_build_transaction_contains_three_conditional_puts():
    transactions = build_transaction(
        memberships_table="test-memberships",
        audit_table="test-audit",
        tenant_id=TENANT_ID,
        user_id=USER_ID,
        actor_arn=ACTOR_ARN,
        timestamp=TIMESTAMP,
        request_id="request-123",
    )

    assert len(transactions) == 3

    membership_put = transactions[0]["Put"]
    audit_put = transactions[1]["Put"]
    control_put = transactions[2]["Put"]

    assert membership_put["TableName"] == "test-memberships"
    assert audit_put["TableName"] == "test-audit"
    assert control_put["TableName"] == "test-memberships"

    for transaction in transactions:
        assert set(transaction) == {"Put"}
        put = transaction["Put"]
        assert put["ConditionExpression"] == (
            "attribute_not_exists(PK) AND attribute_not_exists(SK)"
        )

    membership = deserialize_item(membership_put["Item"])
    audit = deserialize_item(audit_put["Item"])
    control = deserialize_item(control_put["Item"])

    assert membership["role"] == "TENANT_ADMIN"
    assert membership["status"] == "ACTIVE"

    assert audit["event_type"] == "TENANT_ADMIN_PROVISIONED"
    assert audit["target_user_id"] == USER_ID

    assert control["control_type"] == "FIRST_ADMIN_BOOTSTRAP"
    assert "GSI1PK" not in control
    assert "GSI1SK" not in control


def test_provision_tenant_admin_executes_atomic_transaction(monkeypatch):
    dynamodb = MagicMock()

    monkeypatch.setattr(
        "scripts.provision_tenant_admin.get_timestamp",
        lambda: TIMESTAMP,
    )

    request_id = provision_tenant_admin(
        dynamodb=dynamodb,
        memberships_table="test-memberships",
        audit_table="test-audit",
        tenant_id=TENANT_ID,
        user_id=USER_ID,
        actor_arn=ACTOR_ARN,
    )

    UUID(request_id)

    dynamodb.transact_write_items.assert_called_once()

    call = dynamodb.transact_write_items.call_args.kwargs

    assert call["ClientRequestToken"] == request_id
    assert len(call["TransactItems"]) == 3


def test_provision_tenant_admin_propagates_transaction_failure(monkeypatch):
    dynamodb = MagicMock()
    dynamodb.transact_write_items.side_effect = make_client_error(
        "TransactionCanceledException"
    )

    monkeypatch.setattr(
        "scripts.provision_tenant_admin.get_timestamp",
        lambda: TIMESTAMP,
    )

    with pytest.raises(ClientError):
        provision_tenant_admin(
            dynamodb=dynamodb,
            memberships_table="test-memberships",
            audit_table="test-audit",
            tenant_id=TENANT_ID,
            user_id=USER_ID,
            actor_arn=ACTOR_ARN,
        )

    dynamodb.transact_write_items.assert_called_once()


def test_existing_active_tenant_admin_blocks_bootstrap():
    dynamodb = MagicMock()
    dynamodb.query.return_value = {
        "Items": [
            serialize_item(
                {
                    "tenant_id": TENANT_ID,
                    "role": "TENANT_ADMIN",
                    "status": "ACTIVE",
                }
            )
        ]
    }

    from scripts.provision_tenant_admin import ensure_no_active_tenant_admin

    with pytest.raises(ValueError, match="already exists"):
        ensure_no_active_tenant_admin(
            dynamodb,
            "test-memberships",
            TENANT_ID,
        )

    dynamodb.query.assert_called_once()


def test_inactive_tenant_admin_does_not_block_bootstrap():
    dynamodb = MagicMock()
    dynamodb.query.return_value = {
        "Items": [
            serialize_item(
                {
                    "tenant_id": TENANT_ID,
                    "role": "TENANT_ADMIN",
                    "status": "INACTIVE",
                }
            )
        ]
    }

    from scripts.provision_tenant_admin import ensure_no_active_tenant_admin

    ensure_no_active_tenant_admin(
        dynamodb,
        "test-memberships",
        TENANT_ID,
    )


def test_preflight_check_handles_pagination():
    dynamodb = MagicMock()
    last_key = {
        "PK": {"S": "USER#existing-user"},
        "SK": {"S": f"TENANT#{TENANT_ID}"},
    }
    dynamodb.query.side_effect = [
        {"Items": [], "LastEvaluatedKey": last_key},
        {
            "Items": [
                serialize_item(
                    {
                        "tenant_id": TENANT_ID,
                        "role": "SUBMITTER",
                        "status": "ACTIVE",
                    }
                )
            ]
        },
    ]

    from scripts.provision_tenant_admin import ensure_no_active_tenant_admin

    ensure_no_active_tenant_admin(
        dynamodb,
        "test-memberships",
        TENANT_ID,
    )

    assert dynamodb.query.call_count == 2
    second_call = dynamodb.query.call_args_list[1].kwargs
    assert second_call["ExclusiveStartKey"] == last_key


def test_preflight_check_uses_tenant_members_index():
    dynamodb = MagicMock()
    dynamodb.query.return_value = {"Items": []}

    from scripts.provision_tenant_admin import ensure_no_active_tenant_admin

    ensure_no_active_tenant_admin(
        dynamodb,
        "test-memberships",
        TENANT_ID,
    )

    call = dynamodb.query.call_args.kwargs
    assert call["TableName"] == "test-memberships"
    assert call["IndexName"] == "TenantMembersIndex"
    assert call["ExpressionAttributeValues"] == {
        ":tenant_pk": {"S": f"TENANT#{TENANT_ID}"}
    }


def test_assume_provisioner_role(monkeypatch):
    from scripts.provision_tenant_admin import (
        assume_tenant_admin_provisioner_role,
    )

    sts = MagicMock()
    sts.assume_role.return_value = {
        "Credentials": {
            "AccessKeyId": "temporary-access-key",
            "SecretAccessKey": "temporary-secret-key",
            "SessionToken": "temporary-session-token",
        }
    }

    session = MagicMock()
    factory = MagicMock(return_value=session)
    monkeypatch.setattr(
        "scripts.provision_tenant_admin.boto3.Session",
        factory,
    )

    result, role_arn = assume_tenant_admin_provisioner_role(
        sts,
        {"Account": "117088935455", "Arn": ACTOR_ARN},
        "ap-south-1",
    )

    assert result is session
    assert role_arn == (
        "arn:aws:iam::117088935455:role/cloudsec-tenant-admin-provisioner"
    )

    call = sts.assume_role.call_args.kwargs
    assert call["RoleArn"] == role_arn
    assert call["DurationSeconds"] == 900

    factory.assert_called_once_with(
        aws_access_key_id="temporary-access-key",
        aws_secret_access_key="temporary-secret-key",
        aws_session_token="temporary-session-token",
        region_name="ap-south-1",
    )


def test_assume_provisioner_role_rejects_invalid_identity():
    from scripts.provision_tenant_admin import (
        assume_tenant_admin_provisioner_role,
    )

    sts = MagicMock()

    with pytest.raises(ValueError):
        assume_tenant_admin_provisioner_role(
            sts,
            {"Account": "117088935455", "Arn": "invalid"},
            "ap-south-1",
        )

    sts.assume_role.assert_not_called()


def test_assume_provisioner_role_rejects_missing_credentials(monkeypatch):
    from scripts.provision_tenant_admin import (
        assume_tenant_admin_provisioner_role,
    )

    sts = MagicMock()
    sts.assume_role.return_value = {"Credentials": {}}

    factory = MagicMock()
    monkeypatch.setattr(
        "scripts.provision_tenant_admin.boto3.Session",
        factory,
    )

    with pytest.raises(ValueError, match="credentials"):
        assume_tenant_admin_provisioner_role(
            sts,
            {"Account": "117088935455", "Arn": ACTOR_ARN},
            "ap-south-1",
        )

    factory.assert_not_called()


@pytest.mark.parametrize("execute", [False, True])
def test_main_uses_assumed_role_session_and_preserves_operator_arn(
    monkeypatch,
    capsys,
    execute,
):
    from scripts import provision_tenant_admin as provisioner

    settings = SimpleNamespace(
        aws_region="ap-south-1",
        cognito_region="ap-south-1",
        cognito_user_pool_id="ap-south-1_testpool",
        memberships_table_name="test-memberships",
        audit_events_table_name="test-audit",
        dynamodb_endpoint_url=None,
        validate_cognito_configuration=MagicMock(),
    )
    args = SimpleNamespace(
        tenant_id=TENANT_ID,
        cognito_username="admin@example.com",
        execute=execute,
        confirm_tenant_id=TENANT_ID if execute else None,
    )

    sts = MagicMock()
    sts.get_caller_identity.return_value = {
        "Account": "117088935455",
        "Arn": ACTOR_ARN,
    }

    cognito = MagicMock()
    dynamodb = MagicMock()
    assumed_session = MagicMock()
    assumed_session.client.side_effect = [cognito, dynamodb]

    user = {
        "user_id": USER_ID,
        "username": "admin@example.com",
        "status": "CONFIRMED",
    }

    monkeypatch.setattr(provisioner, "get_settings", lambda: settings)
    monkeypatch.setattr(provisioner, "parse_args", lambda: args)

    sts_client_factory = MagicMock(return_value=sts)
    monkeypatch.setattr(
        provisioner.boto3,
        "client",
        sts_client_factory,
    )

    assume_role = MagicMock(
        return_value=(
            assumed_session,
            "arn:aws:iam::117088935455:role/cloudsec-tenant-admin-provisioner",
        )
    )
    monkeypatch.setattr(
        provisioner,
        "assume_tenant_admin_provisioner_role",
        assume_role,
    )

    validate_user = MagicMock(return_value=user)
    monkeypatch.setattr(provisioner, "validate_cognito_user", validate_user)

    preflight = MagicMock()
    monkeypatch.setattr(
        provisioner,
        "ensure_no_active_tenant_admin",
        preflight,
    )

    provision = MagicMock(return_value="request-123")
    monkeypatch.setattr(provisioner, "provision_tenant_admin", provision)

    assert provisioner.main() == 0

    sts_client_factory.assert_called_once_with(
        "sts",
        region_name="ap-south-1",
    )
    sts.get_caller_identity.assert_called_once_with()

    assume_role.assert_called_once_with(
        sts=sts,
        caller={
            "Account": "117088935455",
            "Arn": ACTOR_ARN,
        },
        region="ap-south-1",
    )

    assumed_session.client.assert_any_call(
        "cognito-idp",
        region_name="ap-south-1",
    )
    assumed_session.client.assert_any_call(
        "dynamodb",
        region_name="ap-south-1",
        endpoint_url=None,
    )

    validate_user.assert_called_once_with(
        cognito,
        "ap-south-1_testpool",
        "admin@example.com",
    )
    preflight.assert_called_once_with(
        dynamodb=dynamodb,
        memberships_table="test-memberships",
        tenant_id=TENANT_ID,
    )

    if execute:
        provision.assert_called_once_with(
            dynamodb=dynamodb,
            memberships_table="test-memberships",
            audit_table="test-audit",
            tenant_id=TENANT_ID,
            user_id=USER_ID,
            actor_arn=ACTOR_ARN,
        )
    else:
        provision.assert_not_called()
        assert "DRY RUN: No AWS resources were modified." in capsys.readouterr().out
