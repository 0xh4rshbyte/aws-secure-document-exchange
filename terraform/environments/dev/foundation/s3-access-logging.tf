# Resource blocks assigned to foundation.
# Extracted from original s3-access-logging.tf; original retained unchanged.

resource "aws_s3_bucket" "s3_access_logs" {

  #checkov:skip=CKV_AWS_145:SSE-S3 is required for the S3 server access logging destination bucket.

  #checkov:skip=CKV_AWS_144:Single-region development architecture; cross-region access-log replication is deferred until audit DR requirements are defined.

  #checkov:skip=CKV2_AWS_62:No event-driven consumer currently requires access-log bucket notifications.

  bucket_prefix = "cloudsec-s3-access-logs-117088935455-"

  force_destroy = false

  tags = {
    Name        = "cloudsec-s3-access-logs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "S3 Server Access Logs"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id

  rule {
    id     = "s3-access-logs-retention"
    status = "Enabled"

    filter {}

    expiration {
      days = 90
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "application" {
  bucket        = aws_s3_bucket.application.id
  target_bucket = aws_s3_bucket.s3_access_logs.id
  target_prefix = "s3-access/application/"

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

resource "aws_s3_bucket_logging" "frontend" {
  count         = var.enable_frontend_hosting ? 1 : 0
  bucket        = aws_s3_bucket.frontend[0].id
  target_bucket = aws_s3_bucket.s3_access_logs.id
  target_prefix = "s3-access/frontend/"

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

resource "aws_s3_bucket_logging" "identity_metadata" {
  bucket        = aws_s3_bucket.identity_metadata.id
  target_bucket = aws_s3_bucket.s3_access_logs.id
  target_prefix = "s3-access/identity-metadata/"

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

resource "aws_s3_bucket_logging" "lambda_signing_artifacts" {
  bucket        = aws_s3_bucket.lambda_signing_artifacts.id
  target_bucket = aws_s3_bucket.s3_access_logs.id
  target_prefix = "s3-access/lambda-signing-artifacts/"

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

resource "aws_s3_bucket_logging" "vpc_flow_logs" {
  bucket        = aws_s3_bucket.vpc_flow_logs.id
  target_bucket = aws_s3_bucket.s3_access_logs.id
  target_prefix = "s3-access/vpc-flow-logs/"

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

resource "aws_s3_bucket_ownership_controls" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id
  policy = data.aws_iam_policy_document.s3_access_logs.json

  depends_on = [
    aws_s3_bucket_public_access_block.s3_access_logs
  ]
}

resource "aws_s3_bucket_public_access_block" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "s3_access_logs" {
  bucket = aws_s3_bucket.s3_access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}
