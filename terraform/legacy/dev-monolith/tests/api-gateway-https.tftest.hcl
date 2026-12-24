mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_acm_certificate" {
    defaults = {
      arn    = "arn:aws:acm:ap-south-1:117088935455:certificate/12345678-1234-1234-1234-123456789012"
      domain = "alb.cloudsec.internal"
    }
  }

  mock_data "aws_s3_object" {
    defaults = {
      version_id = "test-signed-version-001"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Effect    = "Allow"
            Principal = { AWS = "*" }
            Action    = "*"
            Resource  = "*"
          }
        ]
      })
    }
  }

  mock_data "aws_iam_policy" {
    defaults = {
      arn = "arn:aws:iam::123456789012:policy/mock-boundary"
    }
  }
}

override_data {
  target = data.aws_caller_identity.current

  values = {
    account_id = "117088935455"
  }
}

override_data {
  target = data.aws_region.current

  values = {
    region = "ap-south-1"
  }
}

override_resource {
  target = aws_s3_bucket.lambda_signing_artifacts

  values = {
    id = "cloudsec-lambda-signing-test"
  }

  override_during = plan
}

override_resource {
  target = aws_signer_signing_profile.lambda

  values = {
    version_arn = "arn:aws:signer:ap-south-1:117088935455:/signing-profiles/cloudsec_lambda_test/TESTVERSION"
  }

  override_during = plan
}

override_resource {
  target          = aws_security_group.alb
  override_during = plan

  values = {
    id = "sg-0a111111111111111"
  }
}

override_resource {
  target          = aws_security_group.api_gateway_vpc_link
  override_during = plan

  values = {
    id = "sg-0b222222222222222"
  }
}

override_resource {
  target          = aws_lb.application
  override_during = plan

  values = {
    arn = "arn:aws:elasticloadbalancing:ap-south-1:117088935455:loadbalancer/app/cloudsec-application-alb/1234567890123456"
  }
}


override_resource {
  target          = aws_api_gateway_rest_api.application
  override_during = plan

  values = {
    id = "a1b2c3d4e5"
  }
}

override_resource {
  target          = aws_cloudwatch_log_group.api_gateway_access
  override_during = plan

  values = {
    id   = "/aws/apigateway/cloudsec-document-api"
    name = "/aws/apigateway/cloudsec-document-api"
    arn  = "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
  }
}

override_data {
  target          = data.aws_iam_policy.boundary_api_gateway_cloudwatch
  override_during = plan

  values = {
    arn = "arn:aws:iam::117088935455:policy/CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"

    policy = jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid    = "AllowApiGatewayCloudWatchLogging"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
          "logs:PutLogEvents",
          "logs:GetLogEvents",
          "logs:FilterLogEvents"
        ]
        Resource = "*"
      }]
    })
  }
}
run "internal_alb_https_configuration" {
  command = plan

  variables {
    enable_frontend_hosting         = false
    enable_backend_image_publishing = false
    lambda_release_manifest_path    = "tests/fixtures/lambda-release-manifest.json"
  }

  assert {
    condition = (
      aws_lb_listener.https.port == 443 &&
      aws_lb_listener.https.protocol == "HTTPS" &&
      aws_lb_listener.https.certificate_arn == data.aws_acm_certificate.internal_alb.arn &&
      aws_lb_listener.https.ssl_policy == "ELBSecurityPolicy-TLS13-1-2-2021-06"
    )

    error_message = "The internal ALB must use HTTPS on port 443 with the imported ACM certificate and the selected TLS policy."
  }

  assert {
    condition = (
      aws_vpc_security_group_egress_rule.vpc_link_to_alb.from_port == 443 &&
      aws_vpc_security_group_egress_rule.vpc_link_to_alb.to_port == 443 &&
      aws_vpc_security_group_egress_rule.vpc_link_to_alb.referenced_security_group_id == aws_security_group.alb.id
    )

    error_message = "VPC Link egress must allow TCP 443 only to the ALB security group."
  }

  assert {
    condition = (
      aws_vpc_security_group_ingress_rule.alb_from_vpc_link.from_port == 443 &&
      aws_vpc_security_group_ingress_rule.alb_from_vpc_link.to_port == 443 &&
      aws_vpc_security_group_ingress_rule.alb_from_vpc_link.referenced_security_group_id == aws_security_group.api_gateway_vpc_link.id
    )

    error_message = "ALB ingress must allow TCP 443 only from the API Gateway VPC Link security group."
  }

  assert {
    condition = (
      aws_api_gateway_integration.proxy.uri == "https://alb.cloudsec.internal:443/{proxy}" &&
      aws_api_gateway_integration.proxy.type == "HTTP_PROXY" &&
      aws_api_gateway_integration.proxy.connection_type == "VPC_LINK" &&
      aws_api_gateway_integration.proxy.integration_target == aws_lb.application.arn &&
      aws_api_gateway_integration.proxy.tls_config[0].insecure_skip_verification == true
    )

    error_message = "The proxy integration must use the HTTPS internal hostname, VPC Link, ALB integration target, and explicit TLS configuration."
  }

  assert {
    condition = (
      aws_api_gateway_integration.root.uri == "https://alb.cloudsec.internal:443" &&
      aws_api_gateway_integration.root.type == "HTTP_PROXY" &&
      aws_api_gateway_integration.root.connection_type == "VPC_LINK" &&
      aws_api_gateway_integration.root.integration_target == aws_lb.application.arn &&
      aws_api_gateway_integration.root.tls_config[0].insecure_skip_verification == true
    )

    error_message = "The root integration must use HTTPS, VPC Link, the ALB integration target, and explicit TLS configuration."
  }

  assert {
    condition = (
      aws_lb_target_group.application.port == 8080 &&
      aws_lb_target_group.application.protocol == "HTTPS" &&
      aws_lb_target_group.application.health_check[0].protocol == "HTTPS"
    )

    error_message = "The ALB-to-ECS target-group leg must use HTTPS on TCP 8080."
  }
}

run "api_gateway_cloudwatch_permissions_boundary" {
  command = plan

  variables {
    enable_frontend_hosting         = false
    enable_backend_image_publishing = false
    lambda_release_manifest_path    = "tests/fixtures/lambda-release-manifest.json"
  }

  assert {
    condition = (
      jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Version == "2012-10-17" &&
      length(jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement) == 1 &&
      jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement[0].Sid == "AllowApiGatewayCloudWatchLogging" &&
      jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement[0].Effect == "Allow" &&
      jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement[0].Action == [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams",
        "logs:PutLogEvents",
        "logs:GetLogEvents",
        "logs:FilterLogEvents"
      ] &&
      jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement[0].Resource == "*"
    )

    error_message = "The API Gateway CloudWatch boundary must match the seven actions and wildcard resource scope of the AWS-managed logging policy."
  }
}
