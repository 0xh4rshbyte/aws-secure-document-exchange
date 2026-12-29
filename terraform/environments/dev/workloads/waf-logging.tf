# Resource blocks assigned to workloads.
# Extracted from original waf-logging.tf; original retained unchanged.

resource "aws_wafv2_web_acl_logging_configuration" "application" {
  resource_arn = aws_wafv2_web_acl.application.arn

  log_destination_configs = [
    var.waf_log_group_arn
  ]

  redacted_fields {
    single_header {
      name = "authorization"
    }
  }

  redacted_fields {
    single_header {
      name = "x-cognito-id-token"
    }
  }
}
