# Resource blocks assigned to iam-governance.
# Extracted from original api-gateway.tf; original retained unchanged.

resource "aws_iam_role" "api_gateway_cloudwatch" {
  permissions_boundary = var.boundary_api_gateway_cloudwatch_arn
  name                 = "cloudsec-api-gateway-cloudwatch"
  description          = "Allows API Gateway to publish execution and access logs to CloudWatch."

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowAccountApiGatewayCloudWatchLogging"
        Effect = "Allow"
        Principal = {
          Service = "apigateway.amazonaws.com"
        }
        Action = "sts:AssumeRole"

        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }

          ArnLike = {
            "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:execute-api:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*/*"
          }
        }
      }
    ]
  })

  tags = {
    Name        = "cloudsec-api-gateway-cloudwatch"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_iam_role_policy_attachment" "api_gateway_cloudwatch" {
  role = aws_iam_role.api_gateway_cloudwatch.name

  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}
