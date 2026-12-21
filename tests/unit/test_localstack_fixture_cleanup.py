from unittest.mock import MagicMock

import pytest

from tests.localstack import test_document_workflow as workflow


class TableNotFound(Exception):
    pass


def make_dynamodb():
    dynamodb = MagicMock()
    dynamodb.meta.client.exceptions.ResourceNotFoundException = TableNotFound
    return dynamodb


@pytest.mark.parametrize("failure_stage", ["create", "waiter"])
def test_create_table_registers_name_before_aws_operation(failure_stage):
    dynamodb = MagicMock()
    created_tables = ["existing-table"]

    if failure_stage == "create":
        dynamodb.create_table.side_effect = RuntimeError("create failed")
    else:
        dynamodb.Table.return_value.wait_until_exists.side_effect = RuntimeError(
            "waiter failed"
        )

    with pytest.raises(RuntimeError):
        workflow._create_table(
            dynamodb,
            "new-table",
            created_tables,
        )

    assert created_tables == ["existing-table", "new-table"]

    if failure_stage == "create":
        dynamodb.create_table.assert_called_once()
    else:
        dynamodb.create_table.assert_called_once()
        dynamodb.Table.return_value.wait_until_exists.assert_called_once()


def test_s3_cleanup_failure_does_not_prevent_table_cleanup(monkeypatch):
    dynamodb = make_dynamodb()
    s3 = MagicMock()
    s3.get_paginator.side_effect = RuntimeError("S3 unavailable")
    original_overrides = workflow.app.dependency_overrides.copy()

    monkeypatch.setitem(
        workflow.app.dependency_overrides,
        workflow.get_current_user,
        lambda: "temporary-override",
    )
    expected_overrides = original_overrides

    with pytest.raises(RuntimeError, match="S3 cleanup"):
        workflow._cleanup_workflow_fixture(
            dynamodb,
            s3,
            ["table-a"],
            expected_overrides,
        )

    dynamodb.Table.assert_called_once_with("table-a")
    dynamodb.Table.return_value.delete.assert_called_once()
    dynamodb.Table.return_value.wait_until_not_exists.assert_called_once()
    assert workflow.app.dependency_overrides == expected_overrides


def test_table_cleanup_continues_after_individual_failure(monkeypatch):
    dynamodb = make_dynamodb()
    s3 = MagicMock()
    s3.get_paginator.return_value.paginate.return_value = []
    original_overrides = workflow.app.dependency_overrides.copy()

    first_table = MagicMock()
    second_table = MagicMock()
    dynamodb.Table.side_effect = [second_table, first_table]
    first_table.delete.side_effect = RuntimeError("first deletion failed")

    with pytest.raises(RuntimeError, match="table-a cleanup"):
        workflow._cleanup_workflow_fixture(
            dynamodb,
            s3,
            ["table-a", "table-b"],
            original_overrides,
        )

    assert [call.args[0] for call in dynamodb.Table.call_args_list] == [
        "table-b",
        "table-a",
    ]
    first_table.delete.assert_called_once()
    second_table.delete.assert_called_once()
    second_table.wait_until_not_exists.assert_called_once()
    assert workflow.app.dependency_overrides == original_overrides


def test_missing_table_during_cleanup_is_ignored():
    dynamodb = make_dynamodb()
    s3 = MagicMock()
    s3.get_paginator.return_value.paginate.return_value = []
    dynamodb.Table.return_value.delete.side_effect = TableNotFound()
    original_overrides = workflow.app.dependency_overrides.copy()

    workflow._cleanup_workflow_fixture(
        dynamodb,
        s3,
        ["already-absent"],
        original_overrides,
    )

    dynamodb.Table.assert_called_once_with("already-absent")
    assert workflow.app.dependency_overrides == original_overrides
