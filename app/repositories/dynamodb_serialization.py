"""Serialization helpers for low-level DynamoDB client requests."""

from typing import Any

from boto3.dynamodb.types import TypeSerializer

_serializer = TypeSerializer()


def serialize_transaction_items(
    transaction_items: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    """Serialize native Python values in a TransactWriteItems request."""
    serialized_items: list[dict[str, Any]] = []

    for transaction_item in transaction_items:
        if len(transaction_item) != 1:
            raise ValueError(
                "Each transaction item must contain exactly one operation."
            )

        operation, details = next(iter(transaction_item.items()))

        if operation not in {"ConditionCheck", "Delete", "Put", "Update"}:
            raise ValueError(f"Unsupported DynamoDB transaction operation: {operation}")

        serialized_details = dict(details)

        for field in ("Key", "Item", "ExpressionAttributeValues"):
            if field in serialized_details:
                serialized_details[field] = {
                    name: _serializer.serialize(value)
                    for name, value in serialized_details[field].items()
                }

        serialized_items.append({operation: serialized_details})

    return serialized_items
