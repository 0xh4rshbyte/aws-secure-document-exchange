variable "partition" {
  type = string
}

variable "region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "api_gateway_access_log_group_arn" {
  type = string
}

locals {
  api_gateway_cloudwatch_permissions_json = templatefile(
    "${path.module}/../../../templates/CloudSec-Boundary-cloudsec-api-gateway-cloudwatch.json.tftpl",
    {
      execution_log_group_arn = "arn:${var.partition}:logs:${var.region}:${var.account_id}:log-group:API-Gateway-Execution-Logs_*"
      access_log_group_arn    = var.api_gateway_access_log_group_arn
    }
  )
}

output "api_gateway_cloudwatch_permissions_json" {
  value = local.api_gateway_cloudwatch_permissions_json
}
