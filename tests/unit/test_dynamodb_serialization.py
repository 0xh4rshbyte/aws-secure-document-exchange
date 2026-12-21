from decimal import Decimal

import pytest

from app.repositories.dynamodb_serialization import serialize_transaction_items


@pytest.mark.parametrize(
    ("operation", "details", "expected"),
    [
        (
            "ConditionCheck",
            {
                "TableName": "memberships",
                "Key": {"PK": "USER#123", "SK": "TENANT#abc"},
                "ExpressionAttributeValues": {
                    ":active": "ACTIVE",
                    ":version": 2,
                },
                "ConditionExpression": "#status = :active",
            },
            {
                "TableName": "memberships",
                "Key": {
                    "PK": {"S": "USER#123"},
                    "SK": {"S": "TENANT#abc"},
                },
                "ExpressionAttributeValues": {
                    ":active": {"S": "ACTIVE"},
                    ":version": {"N": "2"},
                },
                "ConditionExpression": "#status = :active",
            },
        ),
        (
            "Delete",
            {
                "TableName": "documents",
                "Key": {"PK": "TENANT#abc", "SK": "DOCUMENT#123"},
            },
            {
                "TableName": "documents",
                "Key": {
                    "PK": {"S": "TENANT#abc"},
                    "SK": {"S": "DOCUMENT#123"},
                },
            },
        ),
        (
            "Put",
            {
                "TableName": "audit",
                "Item": {
                    "PK": "TENANT#abc",
                    "SK": "EVENT#123",
                    "version": 2,
                    "amount": Decimal("12.50"),
                    "description": None,
                },
                "ConditionExpression": "attribute_not_exists(PK)",
            },
            {
                "TableName": "audit",
                "Item": {
                    "PK": {"S": "TENANT#abc"},
                    "SK": {"S": "EVENT#123"},
                    "version": {"N": "2"},
                    "amount": {"N": "12.50"},
                    "description": {"NULL": True},
                },
                "ConditionExpression": "attribute_not_exists(PK)",
            },
        ),
        (
            "Update",
            {
                "TableName": "submissions",
                "Key": {"PK": "TENANT#abc", "SK": "SUBMISSION#123"},
                "UpdateExpression": "SET #status = :status",
                "ExpressionAttributeValues": {
                    ":status": "APPROVED",
                    ":version": 3,
                },
            },
            {
                "TableName": "submissions",
                "Key": {
                    "PK": {"S": "TENANT#abc"},
                    "SK": {"S": "SUBMISSION#123"},
                },
                "UpdateExpression": "SET #status = :status",
                "ExpressionAttributeValues": {
                    ":status": {"S": "APPROVED"},
                    ":version": {"N": "3"},
                },
            },
        ),
    ],
)
def test_serializes_supported_transaction_operations(operation, details, expected):
    result = serialize_transaction_items([{operation: details}])

    assert result == [{operation: expected}]


def test_serializes_nested_values():
    result = serialize_transaction_items(
        [
            {
                "Put": {
                    "TableName": "example",
                    "Item": {
                        "metadata": {
                            "owner": "user-123",
                            "enabled": True,
                        },
                        "tags": ["security", "cloud"],
                    },
                }
            }
        ]
    )

    assert result == [
        {
            "Put": {
                "TableName": "example",
                "Item": {
                    "metadata": {
                        "M": {
                            "owner": {"S": "user-123"},
                            "enabled": {"BOOL": True},
                        }
                    },
                    "tags": {
                        "L": [
                            {"S": "security"},
                            {"S": "cloud"},
                        ]
                    },
                },
            }
        }
    ]


def test_does_not_mutate_original_transaction():
    transaction = [
        {
            "Put": {
                "TableName": "audit",
                "Item": {"PK": "TENANT#abc", "version": 1},
            }
        }
    ]

    original = [
        {
            "Put": {
                "TableName": "audit",
                "Item": {"PK": "TENANT#abc", "version": 1},
            }
        }
    ]

    serialize_transaction_items(transaction)

    assert transaction == original


def test_rejects_transaction_item_with_multiple_operations():
    with pytest.raises(
        ValueError,
        match="exactly one operation",
    ):
        serialize_transaction_items(
            [
                {
                    "Put": {"TableName": "example", "Item": {"PK": "1"}},
                    "Delete": {"TableName": "example", "Key": {"PK": "1"}},
                }
            ]
        )


def test_rejects_unsupported_transaction_operation():
    with pytest.raises(
        ValueError,
        match="Unsupported DynamoDB transaction operation",
    ):
        serialize_transaction_items([{"Query": {"TableName": "example"}}])
