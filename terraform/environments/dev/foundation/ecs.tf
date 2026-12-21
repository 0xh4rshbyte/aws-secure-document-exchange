# Resource blocks assigned to foundation.
# Extracted from original ecs.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "ecs_application" {
  name              = "/aws/ecs/cloudsec-document-api"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.application_logs.arn

  tags = {
    Name        = "cloudsec-ecs-application-logs"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_ecs_cluster" "application" {

  #checkov:skip=CKV_AWS_65:Container Insights is deliberately disabled to control CloudWatch metrics and log ingestion costs in the credit-limited development environment; application logs and existing monitoring remain enabled.

  name = "cloudsec-application-cluster"

  setting {
    name  = "containerInsights"
    value = "disabled"
  }

  tags = {
    Name        = "cloudsec-application-cluster"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
