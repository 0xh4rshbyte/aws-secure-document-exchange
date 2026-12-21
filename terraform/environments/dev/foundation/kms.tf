# Resource blocks assigned to foundation.
# Extracted from original kms.tf; original retained unchanged.

resource "aws_kms_alias" "application" {
  name          = "alias/cloudsec-application"
  target_key_id = aws_kms_key.application.key_id
}

resource "aws_kms_alias" "application_logs" {
  name          = "alias/cloudsec-application-logs"
  target_key_id = aws_kms_key.application_logs.key_id
}

resource "aws_kms_alias" "ecs_tls" {
  name          = "alias/cloudsec-ecs-tls"
  target_key_id = aws_kms_key.ecs_tls.key_id
}

resource "aws_kms_key" "application" {
  description             = "KMS key for encrypting application data in S3 and DynamoDB"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.application_kms.json

  tags = {
    Name        = "cloudsec-application-kms-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_kms_key" "application_logs" {
  description             = "KMS key for application Lambda CloudWatch logs"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  policy = data.aws_iam_policy_document.application_logs_kms.json

  tags = {
    Name        = "cloudsec-application-logs-kms-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "Application log encryption"
  }
}

resource "aws_kms_key" "ecs_tls" {
  description             = "Dedicated KMS key for ECS backend TLS certificate and private key"
  enable_key_rotation     = true
  deletion_window_in_days = 7
  policy                  = data.aws_iam_policy_document.ecs_tls_kms.json

  tags = {
    Name        = "cloudsec-ecs-tls-kms-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "ECS backend TLS secret encryption"
  }
}

resource "aws_kms_key" "vpc_flow_logs" {
  description             = "Dedicated KMS key for VPC Flow Logs S3 encryption"
  enable_key_rotation     = true
  deletion_window_in_days = 7

  policy = data.aws_iam_policy_document.vpc_flow_logs_kms.json

  tags = {
    Name        = "cloudsec-vpc-flow-logs-kms-key"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
    Purpose     = "VPC Flow Logs encryption"
  }
}

resource "aws_kms_alias" "vpc_flow_logs" {
  name          = "alias/cloudsec-vpc-flow-logs"
  target_key_id = aws_kms_key.vpc_flow_logs.key_id
}
