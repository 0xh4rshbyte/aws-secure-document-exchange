# ============================================================
# TENANT INVITATIONS
# ============================================================

resource "aws_dynamodb_table" "invitations" {
  name         = "cloudsec-invitations-dev"
  billing_mode = "PAY_PER_REQUEST"

  # Table-level key arguments must remain in this form
  # with the current AWS provider schema.
  hash_key  = "PK"
  range_key = "SK"

  attribute {
    name = "PK"
    type = "S"
  }

  attribute {
    name = "SK"
    type = "S"
  }

  attribute {
    name = "GSI1PK"
    type = "S"
  }

  attribute {
    name = "GSI1SK"
    type = "S"
  }

  global_secondary_index {
    name            = "TenantInvitationsIndex"
    projection_type = "ALL"

    key_schema {
      attribute_name = "GSI1PK"
      key_type       = "HASH"
    }

    key_schema {
      attribute_name = "GSI1SK"
      key_type       = "RANGE"
    }
  }

  ttl {
    attribute_name = "ttl"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.application.arn
  }

  deletion_protection_enabled = true

  tags = {
    Name        = "cloudsec-invitations-dev"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    DataClass   = "Identity"
  }
}
