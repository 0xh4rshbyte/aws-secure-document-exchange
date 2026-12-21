# Resource blocks assigned to foundation.
# Extracted from original storage.tf; original retained unchanged.

resource "aws_s3_bucket" "application" {

  #checkov:skip=CKV_AWS_144:Single-region development architecture; application document replication requires defined RPO, RTO and recovery architecture.

  #checkov:skip=CKV2_AWS_62:Current document workflow uses API-driven processing; no S3 event notification consumer is implemented.

  bucket_prefix = "cloudsec-application-117088935455-"

  # Prevent accidental deletion of the bucket and its contents.
  force_destroy = false

  tags = {
    Name        = "cloudsec-application-storage"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "application" {
  bucket = aws_s3_bucket.application.id

  rule {
    id     = "application-storage-lifecycle"
    status = "Enabled"

    # Remove incomplete multipart uploads after 7 days.
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "application" {
  bucket = aws_s3_bucket.application.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "application" {
  bucket = aws_s3_bucket.application.id
  policy = data.aws_iam_policy_document.application_bucket.json
}

resource "aws_s3_bucket_public_access_block" "application" {
  bucket = aws_s3_bucket.application.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "application" {
  bucket = aws_s3_bucket.application.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.application.arn
    }

    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_versioning" "application" {
  bucket = aws_s3_bucket.application.id

  versioning_configuration {
    status = "Enabled"
  }
}
