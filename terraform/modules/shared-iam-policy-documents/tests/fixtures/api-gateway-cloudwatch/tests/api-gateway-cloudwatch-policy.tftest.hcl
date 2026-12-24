run "api_gateway_cloudwatch_policy" {
  command = plan

  variables {
    partition                        = "aws"
    region                           = "ap-south-1"
    account_id                       = "117088935455"
    api_gateway_access_log_group_arn = "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Version == "2012-10-17" &&
      length(jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement) == 4
    )
    error_message = "The API Gateway CloudWatch boundary must use the expected IAM version and contain four scoped statements."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Sid == "AllowApiGatewayCreateLogGroups" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Action == [
        "logs:CreateLogGroup"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Resource == [
        "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*",
        "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
      ]
    )
    error_message = "CreateLogGroup must be restricted to the execution and access log groups."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Sid == "AllowApiGatewayLogStreamOperations" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Action == [
        "logs:CreateLogStream",
        "logs:PutLogEvents",
        "logs:GetLogEvents"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Resource == [
        "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*:log-stream:*",
        "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api:log-stream:*"
      ]
    )
    error_message = "Log stream operations must be restricted to the execution and access log streams."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Sid == "AllowApiGatewayLogGroupReadOperations" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Action == [
        "logs:DescribeLogStreams",
        "logs:FilterLogEvents"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Resource == [
        "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*",
        "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
      ]
    )
    error_message = "Log group read operations must be restricted to the execution and access log groups."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Sid == "AllowApiGatewayLogGroupDiscovery" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Action == [
        "logs:DescribeLogGroups"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Resource == "*"
    )
    error_message = "DescribeLogGroups must retain its required wildcard resource scope."
  }
}
