# Resource blocks assigned to foundation.
# Extracted from original frontend-hosting.tf; original retained unchanged.

resource "aws_s3_bucket" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  #checkov:skip=CKV_AWS_144:Single-region development architecture; cross-region replication is deferred until disaster-recovery requirements are defined.
  #checkov:skip=CKV_AWS_145:SSE-S3 is sufficient for publicly served static frontend assets; customer-managed KMS encryption is not required.
  #checkov:skip=CKV2_AWS_62:No event-driven consumer currently requires frontend bucket notifications.

  bucket_prefix = "cloudsec-frontend-${data.aws_caller_identity.current.account_id}-"
  force_destroy = false

  tags = {
    Name        = "cloudsec-frontend-hosting"
    Environment = "dev"
    Purpose     = "Frontend static assets"
  }
}

resource "aws_s3_bucket_cors_configuration" "application_documents" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.application.id

  cors_rule {
    allowed_methods = ["POST"]
    allowed_origins = compact(distinct([
      var.frontend_origin,
      var.api_gateway_cors_origin
    ]))
    max_age_seconds = 300
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  depends_on = [
    aws_s3_bucket_versioning.frontend
  ]

  rule {
    id     = "frontend-object-retention"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "frontend-expired-delete-markers"
    status = "Enabled"

    filter {}

    expiration {
      expired_object_delete_marker = true
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  versioning_configuration {
    status = "Enabled"
  }
}
