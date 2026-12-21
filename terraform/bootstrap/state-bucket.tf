resource "aws_s3_bucket" "terraform_state" {
  #checkov:skip=CKV_AWS_145:SSE-S3 provides default at-rest encryption; a dedicated KMS key is not provisioned for bootstrap state.
  #checkov:skip=CKV2_AWS_62:State bucket event notifications are not required for Terraform state operations.
  #checkov:skip=CKV_AWS_144:Cross-region replication is a separate disaster-recovery enhancement, not enabled for this deployment.
  #checkov:skip=CKV_AWS_18:Access logging requires a separate log destination; deferred to avoid introducing another bootstrap dependency.
  #checkov:skip=CKV2_AWS_61:Lifecycle expiration could remove recoverable Terraform state versions; version retention is intentional.
  bucket_prefix = var.state_bucket_prefix
  force_destroy = false

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "bootstrap"
    Purpose     = "Terraform remote state"
    ManagedBy   = "Terraform"
  }
}

resource "aws_s3_bucket_ownership_controls" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

#trivy:ignore:AVD-AWS-0132: Bootstrap state uses SSE-S3 to avoid a customer-managed KMS dependency in the root that creates remote-state infrastructure.
resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }

    bucket_key_enabled = false
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

data "aws_iam_policy_document" "terraform_state" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.terraform_state.json
}
