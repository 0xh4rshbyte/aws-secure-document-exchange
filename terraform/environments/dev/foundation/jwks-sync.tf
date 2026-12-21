# Resource blocks assigned to foundation.
# Extracted from original jwks-sync.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "jwks_sync" {
  name              = "/aws/lambda/cloudsec-jwks-sync"
  kms_key_id        = aws_kms_key.application_logs.arn
  retention_in_days = 365

  tags = {
    Name        = "cloudsec-jwks-sync"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_s3_bucket" "identity_metadata" {

  #checkov:skip=CKV_AWS_145:JWKS contains public signing keys; SSE-S3 provides encryption at rest without an unnecessary customer-managed KMS dependency.

  #checkov:skip=CKV_AWS_144:JWKS can be regenerated from Cognito; cross-region replication is not required by the current development DR objectives.

  #checkov:skip=CKV2_AWS_62:JWKS synchronization is initiated by EventBridge Scheduler and does not consume S3 event notifications.
  bucket_prefix = "cloudsec-identity-metadata-"

  force_destroy = false

  tags = {
    Name        = "cloudsec-identity-metadata"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Cognito public JWKS metadata"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id

  rule {
    id     = "identity-metadata-version-retention"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id
  policy = data.aws_iam_policy_document.identity_metadata.json

  depends_on = [
    aws_s3_bucket_public_access_block.identity_metadata
  ]
}

resource "aws_s3_bucket_public_access_block" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#trivy:ignore:AVD-AWS-0132: This bucket stores public JWKS metadata; SSE-S3 provides at-rest encryption without adding KMS permissions and dependencies to JWKS synchronization.
resource "aws_s3_bucket_server_side_encryption_configuration" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "identity_metadata" {
  bucket = aws_s3_bucket.identity_metadata.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_sqs_queue" "jwks_scheduler_failures" {
  name = "cloudsec-jwks-scheduler-failures"

  message_retention_seconds = 1209600

  sqs_managed_sse_enabled = true

  tags = {
    Name        = "cloudsec-jwks-scheduler-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Capture undelivered JWKS scheduled invocations"
  }
}

resource "aws_sqs_queue" "jwks_sync_failures" {
  name = "cloudsec-jwks-sync-failures"

  message_retention_seconds = 1209600

  sqs_managed_sse_enabled = true

  tags = {
    Name        = "cloudsec-jwks-sync-failures"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Capture failed JWKS Lambda executions"
  }
}
