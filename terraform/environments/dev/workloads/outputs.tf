output "application_alb_dns_name" {
  description = "Private DNS name of the internal application load balancer."
  value       = aws_lb.application.dns_name
}

output "application_alb_arn" {
  description = "ARN of the internal application load balancer."
  value       = aws_lb.application.arn
}

output "application_api_gateway_id" {
  description = "ID of the public API Gateway REST API."
  value       = aws_api_gateway_rest_api.application.id
}

output "application_api_gateway_invoke_url" {
  description = "HTTPS invoke URL of the public API Gateway stage."
  value       = aws_api_gateway_stage.application.invoke_url
}

output "application_vpc_link_id" {
  description = "ID of the API Gateway VPC Link V2."
  value       = aws_apigatewayv2_vpc_link.application.id
}

output "cloudtrail_trail_arn" {
  description = "ARN of the multi-region CloudTrail audit trail."
  value       = aws_cloudtrail.account.arn
}

output "document_cleanup_lambda_arn" {
  description = "ARN of the S3 document version cleanup Lambda."
  value       = aws_lambda_function.document_cleanup.arn
}

output "document_expiry_lambda_arn" {
  description = "ARN of the pending document expiry cleanup Lambda."
  value       = aws_lambda_function.document_expiry.arn
}

output "document_finalization_lambda_arn" {
  description = "ARN of the document finalization Lambda."
  value       = aws_lambda_function.document_finalization.arn
}

output "document_version_hygiene_lambda_arn" {
  description = "ARN of the uploaded document version hygiene Lambda."
  value       = aws_lambda_function.document_version_hygiene.arn
}

output "frontend_cloudfront_url" {
  description = "HTTPS URL of the frontend CloudFront distribution."
  value = (
    var.enable_frontend_hosting
    ? "https://${aws_cloudfront_distribution.frontend[0].domain_name}"
    : null
  )
}

output "frontend_cloudfront_distribution_id" {
  description = "CloudFront distribution ID for frontend deployments."
  value = (
    var.enable_frontend_hosting
    ? aws_cloudfront_distribution.frontend[0].id
    : null
  )
}

output "frontend_production_api_base_url" {
  description = "Production API URL including API Gateway stage and FastAPI prefix."
  value       = "${aws_api_gateway_stage.application.invoke_url}/api/v1"
}

output "jwks_sync_lambda_arn" {
  description = "ARN of the scheduled Cognito JWKS synchronization Lambda."
  value       = aws_lambda_function.jwks_sync.arn
}

output "lambda_code_signing_config_arn" {
  description = "Enforced Lambda code-signing configuration ARN."
  value       = aws_lambda_code_signing_config.application.arn
}
