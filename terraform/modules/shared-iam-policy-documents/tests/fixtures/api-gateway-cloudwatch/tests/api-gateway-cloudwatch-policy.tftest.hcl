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
      length(jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement) == 1
    )
    error_message = "The API Gateway CloudWatch boundary must use the expected IAM version and contain exactly one statement."
  }

  assert {
    condition = (
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Sid == "AllowApiGatewayCloudWatchLogging" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Effect == "Allow" &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Action == [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:DescribeLogGroups",
        "logs:DescribeLogStreams",
        "logs:PutLogEvents",
        "logs:GetLogEvents",
        "logs:FilterLogEvents"
      ] &&
      jsondecode(output.api_gateway_cloudwatch_permissions_json).Statement[0].Resource == "*"
    )
    error_message = "The API Gateway CloudWatch boundary must match the seven actions and wildcard resource scope of the AWS-managed logging policy."
  }
}
