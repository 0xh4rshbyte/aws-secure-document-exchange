# Resource blocks assigned to foundation.
# Extracted from original ecs-tls.tf; original retained unchanged.

resource "aws_secretsmanager_secret" "ecs_tls" {
  #checkov:skip=CKV2_AWS_57:Automatic rotation requires coordinated certificate issuance, secret replacement, and ECS task refresh; an automated rotation workflow is intentionally deferred until that lifecycle is implemented and tested.
  name                    = "cloudsec/ecs/backend-tls"
  description             = "Private TLS certificate and key for the ECS application container"
  recovery_window_in_days = 7
  kms_key_id              = aws_kms_key.ecs_tls.arn

  tags = {
    Name        = "cloudsec-ecs-backend-tls"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}
