# Resource blocks assigned to foundation.
# Extracted from original api-gateway.tf; original retained unchanged.

resource "aws_cloudwatch_log_group" "api_gateway_access" {
  name              = "/aws/apigateway/cloudsec-document-api"
  retention_in_days = 365
  kms_key_id        = aws_kms_key.application_logs.arn

  tags = {
    Name        = "cloudsec-api-gateway-access"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
