# Resource blocks assigned to workloads.
# Extracted from original api-gateway.tf; original retained unchanged.

resource "aws_api_gateway_account" "application" {
  cloudwatch_role_arn = var.api_gateway_cloudwatch_role_arn


}

resource "aws_api_gateway_authorizer" "cognito" {
  name          = "cloudsec-cognito-authorizer"
  rest_api_id   = aws_api_gateway_rest_api.application.id
  type          = "COGNITO_USER_POOLS"
  provider_arns = [var.cognito_user_pool_arn]

  identity_source = "method.request.header.Authorization"
}

resource "aws_api_gateway_deployment" "application" {
  rest_api_id = aws_api_gateway_rest_api.application.id

  # Hash only explicitly selected API configuration attributes.
  # Avoid hashing complete Terraform resource objects because they
  # contain provider-computed attributes that can change during apply.
  triggers = {
    redeployment = sha1(jsonencode({

      authorizer = {
        name            = aws_api_gateway_authorizer.cognito.name
        type            = aws_api_gateway_authorizer.cognito.type
        provider_arns   = aws_api_gateway_authorizer.cognito.provider_arns
        identity_source = aws_api_gateway_authorizer.cognito.identity_source
      }

      proxy_method = {
        http_method          = aws_api_gateway_method.proxy.http_method
        authorization        = aws_api_gateway_method.proxy.authorization
        authorization_scopes = aws_api_gateway_method.proxy.authorization_scopes
        request_parameters   = aws_api_gateway_method.proxy.request_parameters
        request_validator_id = aws_api_gateway_method.proxy.request_validator_id
      }

      proxy_integration = {
        type                    = aws_api_gateway_integration.proxy.type
        integration_http_method = aws_api_gateway_integration.proxy.integration_http_method
        connection_type         = aws_api_gateway_integration.proxy.connection_type
        connection_id           = aws_api_gateway_integration.proxy.connection_id
        integration_target      = aws_api_gateway_integration.proxy.integration_target
        uri                     = aws_api_gateway_integration.proxy.uri
        request_parameters      = aws_api_gateway_integration.proxy.request_parameters
        passthrough_behavior    = aws_api_gateway_integration.proxy.passthrough_behavior
        tls_config              = aws_api_gateway_integration.proxy.tls_config
      }

      root_method = {
        http_method          = aws_api_gateway_method.root.http_method
        authorization        = aws_api_gateway_method.root.authorization
        authorization_scopes = aws_api_gateway_method.root.authorization_scopes
      }

      root_integration = {
        type                    = aws_api_gateway_integration.root.type
        integration_http_method = aws_api_gateway_integration.root.integration_http_method
        connection_type         = aws_api_gateway_integration.root.connection_type
        connection_id           = aws_api_gateway_integration.root.connection_id
        integration_target      = aws_api_gateway_integration.root.integration_target
        uri                     = aws_api_gateway_integration.root.uri
        passthrough_behavior    = aws_api_gateway_integration.root.passthrough_behavior
        tls_config              = aws_api_gateway_integration.root.tls_config
      }

      default_4xx_gateway_response = {
        response_type       = aws_api_gateway_gateway_response.default_4xx.response_type
        response_parameters = aws_api_gateway_gateway_response.default_4xx.response_parameters
        response_templates  = aws_api_gateway_gateway_response.default_4xx.response_templates
      }

      default_5xx_gateway_response = {
        response_type       = aws_api_gateway_gateway_response.default_5xx.response_type
        response_parameters = aws_api_gateway_gateway_response.default_5xx.response_parameters
        response_templates  = aws_api_gateway_gateway_response.default_5xx.response_templates
      }

      proxy_options_method = {
        http_method   = aws_api_gateway_method.proxy_options.http_method
        authorization = aws_api_gateway_method.proxy_options.authorization
      }

      proxy_options_integration = {
        type              = aws_api_gateway_integration.proxy_options.type
        request_templates = aws_api_gateway_integration.proxy_options.request_templates
      }

      proxy_options_method_response = {
        status_code         = aws_api_gateway_method_response.proxy_options_200.status_code
        response_parameters = aws_api_gateway_method_response.proxy_options_200.response_parameters
      }

      proxy_options_integration_response = {
        status_code         = aws_api_gateway_integration_response.proxy_options_200.status_code
        response_parameters = aws_api_gateway_integration_response.proxy_options_200.response_parameters
        response_templates  = aws_api_gateway_integration_response.proxy_options_200.response_templates
      }

      root_options_method = {
        http_method   = aws_api_gateway_method.root_options.http_method
        authorization = aws_api_gateway_method.root_options.authorization
      }

      root_options_integration = {
        type              = aws_api_gateway_integration.root_options.type
        request_templates = aws_api_gateway_integration.root_options.request_templates
      }

      root_options_method_response = {
        status_code         = aws_api_gateway_method_response.root_options_200.status_code
        response_parameters = aws_api_gateway_method_response.root_options_200.response_parameters
      }

      root_options_integration_response = {
        status_code         = aws_api_gateway_integration_response.root_options_200.status_code
        response_parameters = aws_api_gateway_integration_response.root_options_200.response_parameters
        response_templates  = aws_api_gateway_integration_response.root_options_200.response_templates
      }
    }))
  }

  depends_on = [
    aws_api_gateway_request_validator.proxy,
    aws_api_gateway_integration.proxy,
    aws_api_gateway_integration.root,
    aws_api_gateway_integration_response.proxy_options_200,
    aws_api_gateway_integration_response.root_options_200,
    aws_api_gateway_gateway_response.default_4xx,
    aws_api_gateway_gateway_response.default_5xx
  ]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_gateway_response" "default_4xx" {
  rest_api_id   = aws_api_gateway_rest_api.application.id
  response_type = "DEFAULT_4XX"

  response_parameters = {
    "gatewayresponse.header.Access-Control-Allow-Origin"  = "'${local.frontend_origin}'"
    "gatewayresponse.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,PATCH,DELETE,OPTIONS'"
    "gatewayresponse.header.Access-Control-Allow-Headers" = "'Authorization,Content-Type,Accept,X-Cognito-ID-Token'"
  }

  response_templates = {
    "application/json" = "{\"message\":$context.error.messageString}"
  }
}

resource "aws_api_gateway_gateway_response" "default_5xx" {
  rest_api_id   = aws_api_gateway_rest_api.application.id
  response_type = "DEFAULT_5XX"

  response_parameters = {
    "gatewayresponse.header.Access-Control-Allow-Origin"  = "'${local.frontend_origin}'"
    "gatewayresponse.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,PATCH,DELETE,OPTIONS'"
    "gatewayresponse.header.Access-Control-Allow-Headers" = "'Authorization,Content-Type,Accept,X-Cognito-ID-Token'"
  }

  response_templates = {
    "application/json" = "{\"message\":$context.error.messageString}"
  }
}

resource "aws_api_gateway_integration" "proxy" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_resource.proxy.id
  http_method = aws_api_gateway_method.proxy.http_method

  integration_http_method = "ANY"
  type                    = "HTTP_PROXY"
  connection_type         = "VPC_LINK"
  connection_id           = aws_apigatewayv2_vpc_link.application.id
  integration_target      = aws_lb.application.arn

  # The URI hostname supplies the Host header and certificate hostname.
  # The integration target continues to route through the internal ALB.
  uri = "https://${aws_lb.application.dns_name}:443/{proxy}"

  tls_config {
    # Private CA trust is not configured in API Gateway for this integration.
    # This relaxes CA verification and is an explicit security trade-off.
    insecure_skip_verification = true
  }

  request_parameters = {
    "integration.request.path.proxy" = "method.request.path.proxy"
  }

  passthrough_behavior = "WHEN_NO_MATCH"
}

resource "aws_api_gateway_integration" "proxy_options" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_resource.proxy.id
  http_method = aws_api_gateway_method.proxy_options.http_method

  type = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }
}

resource "aws_api_gateway_integration" "root" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_rest_api.application.root_resource_id
  http_method = aws_api_gateway_method.root.http_method

  integration_http_method = "ANY"
  type                    = "HTTP_PROXY"
  connection_type         = "VPC_LINK"
  connection_id           = aws_apigatewayv2_vpc_link.application.id
  integration_target      = aws_lb.application.arn

  uri = "https://${aws_lb.application.dns_name}:443"

  tls_config {
    insecure_skip_verification = true
  }

  passthrough_behavior = "WHEN_NO_MATCH"
}

resource "aws_api_gateway_integration" "root_options" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_rest_api.application.root_resource_id
  http_method = aws_api_gateway_method.root_options.http_method

  type = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }
}

resource "aws_api_gateway_integration_response" "proxy_options_200" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_resource.proxy.id
  http_method = aws_api_gateway_method.proxy_options.http_method
  status_code = aws_api_gateway_method_response.proxy_options_200.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Authorization,Content-Type,Accept,X-Cognito-ID-Token'"
    "method.response.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,PATCH,DELETE,OPTIONS'"
    "method.response.header.Access-Control-Allow-Origin"  = "'${local.frontend_origin}'"
  }
}

resource "aws_api_gateway_integration_response" "root_options_200" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_rest_api.application.root_resource_id
  http_method = aws_api_gateway_method.root_options.http_method
  status_code = aws_api_gateway_method_response.root_options_200.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Authorization,Content-Type,Accept,X-Cognito-ID-Token'"
    "method.response.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,PATCH,DELETE,OPTIONS'"
    "method.response.header.Access-Control-Allow-Origin"  = "'${local.frontend_origin}'"
  }
}

resource "aws_api_gateway_method" "proxy" {
  rest_api_id          = aws_api_gateway_rest_api.application.id
  resource_id          = aws_api_gateway_resource.proxy.id
  http_method          = "ANY"
  authorization        = "COGNITO_USER_POOLS"
  authorizer_id        = aws_api_gateway_authorizer.cognito.id
  authorization_scopes = ["cloudsec-api/access"]
  request_validator_id = aws_api_gateway_request_validator.proxy.id

  request_parameters = {
    "method.request.path.proxy" = true
  }
}

resource "aws_api_gateway_method" "proxy_options" {

  #checkov:skip=CKV2_AWS_53:CORS preflight uses a MOCK integration and has no backend request parameters requiring validation.

  rest_api_id   = aws_api_gateway_rest_api.application.id
  resource_id   = aws_api_gateway_resource.proxy.id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_method" "root" {

  #checkov:skip=CKV2_AWS_53:Root method has no path parameters; application-level FastAPI validation handles request inputs.

  rest_api_id          = aws_api_gateway_rest_api.application.id
  resource_id          = aws_api_gateway_rest_api.application.root_resource_id
  http_method          = "ANY"
  authorization        = "COGNITO_USER_POOLS"
  authorizer_id        = aws_api_gateway_authorizer.cognito.id
  authorization_scopes = ["cloudsec-api/access"]
}

resource "aws_api_gateway_method" "root_options" {

  #checkov:skip=CKV2_AWS_53:CORS preflight uses a MOCK integration and has no backend request parameters requiring validation.

  rest_api_id   = aws_api_gateway_rest_api.application.id
  resource_id   = aws_api_gateway_rest_api.application.root_resource_id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_method_response" "proxy_options_200" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_resource.proxy.id
  http_method = aws_api_gateway_method.proxy_options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_method_response" "root_options_200" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  resource_id = aws_api_gateway_rest_api.application.root_resource_id
  http_method = aws_api_gateway_method.root_options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_method_settings" "application" {

  #checkov:skip=CKV_AWS_225:Method-level caching is intentionally disabled to prevent stale or incorrectly scoped responses in the authenticated multi-tenant API. Authorization and document access decisions must be evaluated against current application state.

  rest_api_id = aws_api_gateway_rest_api.application.id
  stage_name  = aws_api_gateway_stage.application.stage_name
  method_path = "*/*"

  settings {
    logging_level          = "ERROR"
    data_trace_enabled     = false
    metrics_enabled        = true
    throttling_rate_limit  = 5
    throttling_burst_limit = 10
  }
}

resource "aws_api_gateway_request_validator" "proxy" {
  name                        = "cloudsec-proxy-request-validator"
  rest_api_id                 = aws_api_gateway_rest_api.application.id
  validate_request_body       = false
  validate_request_parameters = true
}

resource "aws_api_gateway_resource" "proxy" {
  rest_api_id = aws_api_gateway_rest_api.application.id
  parent_id   = aws_api_gateway_rest_api.application.root_resource_id
  path_part   = "{proxy+}"
}

resource "aws_api_gateway_rest_api" "application" {

  #checkov:skip=CKV_AWS_237:REST API replacement changes its execute-api endpoint because no custom domain or API mapping is configured. create_before_destroy alone cannot guarantee endpoint continuity; revisit with a stable custom-domain deployment strategy.

  name        = "cloudsec-document-api"
  description = "Public HTTPS entry point for the Secure Document Exchange API"

  endpoint_configuration {
    types = ["REGIONAL"]
  }

  tags = {
    Name        = "cloudsec-document-api"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_api_gateway_stage" "application" {

  #checkov:skip=CKV_AWS_73:X-Ray tracing is deferred because the FastAPI application has no distributed tracing instrumentation. API Gateway access logs, integration latency metrics, CloudWatch alarms, CloudTrail, and WAF logs provide current observability.

  #checkov:skip=CKV2_AWS_51:API Gateway client-certificate authentication (mTLS) to the backend is intentionally not implemented. Cognito authorizes API callers, and ALB ingress is restricted to the VPC Link security group. Backend traffic is encrypted with HTTPS, but insecure_skip_verification=true disables certificate-chain verification; this residual backend-identity risk is explicitly accepted.

  #checkov:skip=CKV_AWS_120:API Gateway caching is intentionally disabled for this authenticated multi-tenant document API. Tenant-scoped authorization, document permissions, and frequently changing membership and document states make shared response caching an unnecessary data-isolation and staleness risk. Avoids additional API Gateway cache charges.

  rest_api_id   = aws_api_gateway_rest_api.application.id
  deployment_id = aws_api_gateway_deployment.application.id
  stage_name    = "api"

  xray_tracing_enabled = false

  access_log_settings {
    destination_arn = var.api_gateway_access_log_group_arn

    format = jsonencode({
      requestId          = "$context.requestId"
      extendedRequestId  = "$context.extendedRequestId"
      sourceIp           = "$context.identity.sourceIp"
      requestTime        = "$context.requestTime"
      httpMethod         = "$context.httpMethod"
      resourcePath       = "$context.resourcePath"
      path               = "$context.path"
      status             = "$context.status"
      protocol           = "$context.protocol"
      responseLength     = "$context.responseLength"
      responseLatency    = "$context.responseLatency"
      integrationStatus  = "$context.integration.status"
      integrationLatency = "$context.integration.latency"
    })
  }

  depends_on = [
    aws_api_gateway_account.application
  ]

  tags = {
    Name        = "cloudsec-api-stage"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_apigatewayv2_vpc_link" "application" {
  name = "cloudsec-api-vpc-link"

  security_group_ids = [
    var.api_gateway_vpc_link_security_group_id
  ]

  subnet_ids = [
    var.private_subnet_a_id,
    var.private_subnet_b_id
  ]

  tags = {
    Name        = "cloudsec-api-vpc-link"
    Environment = "dev"
    Project     = "AWS-Secure-Infrastructure"
  }
}

resource "aws_wafv2_web_acl_association" "api_gateway" {
  resource_arn = "arn:aws:apigateway:${data.aws_region.current.region}::/restapis/${aws_api_gateway_rest_api.application.id}/stages/${aws_api_gateway_stage.application.stage_name}"

  web_acl_arn = aws_wafv2_web_acl.application.arn
}
