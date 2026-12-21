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
    error_message = "The API Gateway CloudWatch policy must use the expected IAM version and contain exactly four statements."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Sid == "DescribeLogGroups" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Effect == "Allow" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Action == ["logs:DescribeLogGroups"] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Resource == "*"
    )
    error_message = "DescribeLogGroups must be the only action granted wildcard resource scope."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Sid == "CreateExecutionLogGroup" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Action == ["logs:CreateLogGroup"] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[1].Resource ==
      "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*"
    )
    error_message = "CreateLogGroup must be scoped to API Gateway execution log groups."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Sid == "DescribeExecutionAndAccessLogStreams" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Action == ["logs:DescribeLogStreams"] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[2].Resource == [
        "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*",
        "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api"
      ]
    )
    error_message = "DescribeLogStreams must be scoped to the execution and access log groups."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Sid == "WriteExecutionAndAccessLogStreams" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Action == [
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[3].Resource == [
        "arn:aws:logs:ap-south-1:117088935455:log-group:API-Gateway-Execution-Logs_*:log-stream:*",
        "arn:aws:logs:ap-south-1:117088935455:log-group:/aws/apigateway/cloudsec-document-api:log-stream:*"
      ]
    )
    error_message = "Log-stream write permissions must be scoped to execution and access log streams."
  }

  assert {
    condition = !contains(
      flatten([
        for statement in jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement :
        statement.Action
      ]),
      "logs:GetLogEvents"
      ) && !contains(
      flatten([
        for statement in jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement :
        statement.Action
      ]),
      "logs:FilterLogEvents"
    )
    error_message = "The API Gateway CloudWatch boundary must not grant log-reading permissions."
  }
}
