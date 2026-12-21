# Resource blocks assigned to foundation.
# Extracted from original logging.tf; original retained unchanged.

resource "aws_s3_bucket" "vpc_flow_logs" {


  #checkov:skip=CKV_AWS_144:Single-region development architecture; cross-region flow-log replication is not currently required.

  #checkov:skip=CKV2_AWS_62:No event-driven consumer currently requires VPC Flow Logs bucket notifications.
  bucket_prefix = "cloudsec-vpc-flowlogs-117088935455-"

  force_destroy = false

  tags = {
    Name        = "cloudsec-vpc-flowlogs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "VPC Flow Logs"
  }
}


resource "aws_s3_bucket_lifecycle_configuration" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id

  rule {
    id     = "expire-old-flow-logs"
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

resource "aws_s3_bucket_ownership_controls" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id
  policy = data.aws_iam_policy_document.vpc_flow_logs_bucket.json

  depends_on = [
    aws_s3_bucket_public_access_block.vpc_flow_logs
  ]
}

resource "aws_s3_bucket_public_access_block" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.vpc_flow_logs.arn
    }
  }
}

resource "aws_s3_bucket_versioning" "vpc_flow_logs" {
  bucket = aws_s3_bucket.vpc_flow_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}
