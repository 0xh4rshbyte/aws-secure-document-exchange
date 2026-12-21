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
      Statement = [
        {
          Sid      = "DescribeLogGroups"
          Effect   = "Allow"
          Action   = ["logs:DescribeLogGroups"]
          Resource = "*"
        },
        {
          Sid      = "CreateExecutionLogGroup"
          Effect   = "Allow"
          Action   = ["logs:CreateLogGroup"]
          Resource = "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*"
        },
        {
          Sid    = "DescribeExecutionAndAccessLogStreams"
          Effect = "Allow"
          Action = ["logs:DescribeLogStreams"]
          Resource = [
            "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*",
            "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
          ]
        },
        {
          Sid    = "WriteExecutionAndAccessLogStreams"
          Effect = "Allow"
          Action = [
            "logs:CreateLogStream",
            "logs:PutLogEvents"
          ]
          Resource = [
            "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*:log-stream:*",
            "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api:log-stream:*"
          ]
        }
      ]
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
      aws_iam_role.api_gateway_cloudwatch.permissions_boundary ==
      data.aws_iam_policy.boundary_api_gateway_cloudwatch.arn &&
      aws_iam_role_policy_attachment.api_gateway_cloudwatch.role ==
      aws_iam_role.api_gateway_cloudwatch.name &&
      aws_iam_role_policy_attachment.api_gateway_cloudwatch.policy_arn ==
      "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
    )

    error_message = "API Gateway must use its dedicated permissions boundary and the expected AWS-managed logging policy."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "DescribeLogGroups"
      ]).Action == ["logs:DescribeLogGroups"] &&
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "DescribeLogGroups"
      ]).Resource == "*"
    )

    error_message = "Only DescribeLogGroups may retain wildcard resource access."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "CreateExecutionLogGroup"
      ]).Action == ["logs:CreateLogGroup"] &&
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "CreateExecutionLogGroup"
      ]).Resource == "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:API-Gateway-Execution-Logs_*"
    )

    error_message = "API Gateway execution log group creation must remain within the API Gateway execution-log namespace."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "DescribeExecutionAndAccessLogStreams"
      ]).Action == ["logs:DescribeLogStreams"] &&
      toset(one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "DescribeExecutionAndAccessLogStreams"
        ]).Resource) == toset([
        "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:API-Gateway-Execution-Logs_*",
        aws_cloudwatch_log_group.api_gateway_access.arn
      ])
    )

    error_message = "API Gateway stream discovery must be restricted to its execution and configured access log groups."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "WriteExecutionAndAccessLogStreams"
        ]).Action == [
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ] &&
      toset(one([
        for statement in jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement :
        statement if statement.Sid == "WriteExecutionAndAccessLogStreams"
        ]).Resource) == toset([
        "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:API-Gateway-Execution-Logs_*:log-stream:*",
        "${aws_cloudwatch_log_group.api_gateway_access.arn}:log-stream:*"
      ]) &&
      length(jsondecode(data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy).Statement) == 4
    )

    error_message = "API Gateway log writing must be restricted to streams in the two approved log groups, with no additional boundary statements."
  }

  assert {
    condition = (
      !strcontains(
        data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy,
        "logs:GetLogEvents"
      ) &&
      !strcontains(
        data.aws_iam_policy.boundary_api_gateway_cloudwatch.policy,
        "logs:FilterLogEvents"
      )
    )

    error_message = "The API Gateway logging boundary must not grant log-reading permissions."
  }
}
