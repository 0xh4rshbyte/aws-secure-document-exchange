# Resource blocks assigned to foundation.
# Extracted from original lambda-code-signing.tf; original retained unchanged.

resource "aws_s3_bucket" "lambda_signing_artifacts" {

  #checkov:skip=CKV_AWS_144:Single-region development architecture; cross-region replication is deferred until DR requirements are defined.

  #checkov:skip=CKV2_AWS_62:No event-driven consumer currently requires S3 event notifications.

  #checkov:skip=CKV_AWS_145:SSE-S3 is sufficient for temporary Lambda deployment artifacts; a dedicated KMS key is not justified.
  bucket_prefix = "cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-"

  force_destroy = false

  tags = {
    Name        = "cloudsec-lambda-signing-artifacts"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Lambda-Code-Signing"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "lambda_signing_artifacts" {

  #checkov:skip=CKV_AWS_300:Both unsigned and signed artifact lifecycle rules explicitly abort incomplete multipart uploads after seven days; this is already configured.

  bucket = aws_s3_bucket.lambda_signing_artifacts.id

  rule {
    id     = "expire-unsigned-artifacts"
    status = "Enabled"

    filter {
      prefix = "unsigned/"
    }

    expiration {
      days = 30
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "expire-signed-artifacts"
    status = "Enabled"

    filter {
      prefix = "signed/"
    }

    expiration {
      days = 180
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "lambda_signing_artifacts" {
  bucket = aws_s3_bucket.lambda_signing_artifacts.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_policy" "lambda_signing_artifacts" {
  bucket = aws_s3_bucket.lambda_signing_artifacts.id
  policy = data.aws_iam_policy_document.lambda_signing_artifacts.json
}

resource "aws_s3_bucket_public_access_block" "lambda_signing_artifacts" {
  bucket = aws_s3_bucket.lambda_signing_artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#trivy:ignore:AVD-AWS-0132: Temporary deployment artifacts use SSE-S3; artifact integrity is enforced separately through AWS Signer.
resource "aws_s3_bucket_server_side_encryption_configuration" "lambda_signing_artifacts" {
  bucket = aws_s3_bucket.lambda_signing_artifacts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "lambda_signing_artifacts" {
  bucket = aws_s3_bucket.lambda_signing_artifacts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_signer_signing_profile" "lambda" {
  name_prefix = "cloudsec_lambda_"

  platform_id = "AWSLambda-SHA384-ECDSA"

  signature_validity_period {
    value = 2
    type  = "YEARS"
  }

  tags = {
    Name        = "cloudsec-lambda-signing"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
