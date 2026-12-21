locals {
  frontend_origin = (
    var.enable_frontend_hosting
    ? "https://${aws_cloudfront_distribution.frontend[0].domain_name}"
    : var.api_gateway_cors_origin
  )

  frontend_cognito_domain = "https://${var.cognito_domain_prefix}.auth.ap-south-1.amazoncognito.com"

  frontend_api_origin = "https://${aws_api_gateway_rest_api.application.id}.execute-api.ap-south-1.amazonaws.com"
}

# ============================================================
# PRIVATE FRONTEND ASSET BUCKET
# ============================================================

resource "aws_s3_bucket" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  #checkov:skip=CKV_AWS_144:Single-region development architecture; cross-region replication is deferred until disaster-recovery requirements are defined.
  #checkov:skip=CKV_AWS_145:SSE-S3 is sufficient for publicly served static frontend assets; customer-managed KMS encryption is not required.
  #checkov:skip=CKV2_AWS_62:No event-driven consumer currently requires frontend bucket notifications.

  bucket_prefix = "cloudsec-frontend-${data.aws_caller_identity.current.account_id}-"
  force_destroy = false

  tags = {
    Name        = "cloudsec-frontend-hosting"
    Environment = "dev"
    Purpose     = "Frontend static assets"
  }
}

resource "aws_s3_bucket_ownership_controls" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}


# ============================================================
# FRONTEND BUCKET VERSIONING
# ============================================================

resource "aws_s3_bucket_versioning" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

# ============================================================
# FRONTEND BUCKET LIFECYCLE
# ============================================================

resource "aws_s3_bucket_lifecycle_configuration" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  depends_on = [
    aws_s3_bucket_versioning.frontend
  ]

  rule {
    id     = "frontend-object-retention"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "frontend-expired-delete-markers"
    status = "Enabled"

    filter {}

    expiration {
      expired_object_delete_marker = true
    }
  }
}

# ============================================================
# CLOUDFRONT ORIGIN ACCESS CONTROL
# ============================================================

resource "aws_cloudfront_origin_access_control" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  name                              = "cloudsec-frontend-oac"
  description                       = "Private S3 access for the frontend distribution"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ============================================================
# CLOUDFRONT SPA ROUTING FUNCTION
# ============================================================

resource "aws_cloudfront_function" "frontend_spa" {
  count = var.enable_frontend_hosting ? 1 : 0

  name    = "cloudsec-frontend-spa-routing"
  runtime = "cloudfront-js-2.0"
  publish = true
  comment = "Rewrite extensionless frontend routes to index.html"

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "cloudsec-frontend-spa-routing"
  }

  code = file("${path.module}/frontend-spa-rewrite.js")
}

# ============================================================
# FRONTEND CACHE POLICIES
# ============================================================

resource "aws_cloudfront_cache_policy" "frontend_html" {
  count = var.enable_frontend_hosting ? 1 : 0

  name        = "cloudsec-frontend-html"
  comment     = "Short-lived HTML caching; deployment controls revalidation"
  min_ttl     = 0
  default_ttl = 0
  max_ttl     = 300

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }

    headers_config {
      header_behavior = "none"
    }

    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

resource "aws_cloudfront_cache_policy" "frontend_assets" {
  count = var.enable_frontend_hosting ? 1 : 0

  name        = "cloudsec-frontend-assets"
  comment     = "Long-lived caching for versioned frontend assets"
  min_ttl     = 0
  default_ttl = 86400
  max_ttl     = 31536000

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }

    headers_config {
      header_behavior = "none"
    }

    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

# ============================================================
# SECURITY RESPONSE HEADERS
# ============================================================

resource "aws_cloudfront_response_headers_policy" "frontend" {

  #checkov:skip=CKV_AWS_259:HSTS enforces a one-year max-age with override enabled. includeSubDomains and preload are intentionally disabled because the distribution uses the default CloudFront hostname rather than a project-owned custom domain.

  count = var.enable_frontend_hosting ? 1 : 0

  name    = "cloudsec-frontend-security-headers"
  comment = "Security headers and restrictive CSP for the frontend"

  security_headers_config {
    content_security_policy {
      content_security_policy = join(" ", [
        "default-src 'self';",
        "base-uri 'self';",
        "object-src 'none';",
        "frame-ancestors 'none';",
        "frame-src 'none';",
        "script-src 'self';",
        "style-src 'self';",
        "img-src 'self' data: blob:;",
        "font-src 'self' data:;",
        "connect-src 'self' ${local.frontend_api_origin} ${local.frontend_cognito_domain} https://cognito-idp.ap-south-1.amazonaws.com https://${aws_s3_bucket.application.bucket_regional_domain_name};",
        "form-action 'self' ${local.frontend_cognito_domain};",
        "upgrade-insecure-requests"
      ])

      override = true
    }

    content_type_options {
      override = true
    }

    frame_options {
      frame_option = "DENY"
      override     = true
    }

    referrer_policy {
      referrer_policy = "strict-origin-when-cross-origin"
      override        = true
    }

    strict_transport_security {
      access_control_max_age_sec = 31536000
      include_subdomains         = false
      preload                    = false
      override                   = true
    }
  }

  custom_headers_config {
    items {
      header   = "Permissions-Policy"
      value    = "camera=(), microphone=(), geolocation=()"
      override = true
    }
  }
}

# ============================================================
# CLOUDFRONT DISTRIBUTION
# ============================================================

resource "aws_cloudfront_distribution" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  #checkov:skip=CKV2_AWS_42:Using the default CloudFront certificate until a custom domain and ACM certificate are configured.
  #checkov:skip=CKV2_AWS_47:CloudFront WAF is deferred to avoid a second recurring WAF deployment; the API remains protected by the existing regional WAF.
  #checkov:skip=CKV_AWS_174:CloudFront's default cloudfront.net certificate requires the TLSv1 viewer security policy; TLSv1.2_2021 cannot be selected with the default certificate. Reassess when a project-owned alternate domain and ACM certificate in us-east-1 are configured.
  #checkov:skip=CKV_AWS_68:CloudFront WAF is deferred to avoid a second recurring WAF deployment. The API remains protected by the existing regional WAF; reassess before production.
  #checkov:skip=CKV_AWS_310:Only one private S3 origin exists. Origin failover requires an independently operated secondary origin and a defined disaster-recovery strategy; neither is currently in scope.
  #checkov:skip=CKV_AWS_86:CloudFront Standard Logging v2 is configured through CloudWatch Logs delivery resources. Checkov 3.4.3 checks only the legacy distribution logging_config.bucket field and does not recognize Standard Logging v2.
  #checkov:skip=CKV_AWS_374:Global viewer access is intentional. Geographic restrictions would unnecessarily block legitimate users outside selected countries.

  enabled             = true
  is_ipv6_enabled     = true
  comment             = "CloudSec frontend distribution"
  default_root_object = "index.html"

  price_class = "PriceClass_200"

  origin {
    domain_name                 = aws_s3_bucket.frontend[0].bucket_regional_domain_name
    origin_id                   = "cloudsec-frontend-s3"
    origin_access_control_id    = aws_cloudfront_origin_access_control.frontend[0].id
    response_completion_timeout = 0
  }

  default_cache_behavior {
    target_origin_id       = "cloudsec-frontend-s3"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD"]
    cached_methods  = ["GET", "HEAD"]

    compress        = true
    cache_policy_id = aws_cloudfront_cache_policy.frontend_html[0].id

    response_headers_policy_id = aws_cloudfront_response_headers_policy.frontend[0].id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.frontend_spa[0].arn
    }
  }

  ordered_cache_behavior {
    path_pattern           = "/assets/*"
    target_origin_id       = "cloudsec-frontend-s3"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD"]
    cached_methods  = ["GET", "HEAD"]

    compress        = true
    cache_policy_id = aws_cloudfront_cache_policy.frontend_assets[0].id

    response_headers_policy_id = aws_cloudfront_response_headers_policy.frontend[0].id
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
    minimum_protocol_version       = "TLSv1"
  }

  tags = {
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    Name        = "cloudsec-frontend-distribution"
  }
}

# ==========================================
# CLOUDFRONT STANDARD LOGGING V2
# ==========================================

resource "aws_cloudwatch_log_delivery_source" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  name         = "cloudsec-frontend-access-logs"
  log_type     = "ACCESS_LOGS"
  resource_arn = aws_cloudfront_distribution.frontend[0].arn

  # CloudFront standard logging delivery APIs use us-east-1.
  region = "us-east-1"

  tags = {
    Name        = "cloudsec-frontend-access-logs"
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}


resource "aws_cloudwatch_log_delivery_destination" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  name          = "cloudsec-frontend-access-logs-s3"
  output_format = "json"

  delivery_destination_configuration {
    destination_resource_arn = aws_s3_bucket.s3_access_logs.arn
  }

  region = "us-east-1"

  tags = {
    Name        = "cloudsec-frontend-access-logs-s3"
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}


resource "aws_cloudwatch_log_delivery" "frontend" {
  count = var.enable_frontend_hosting ? 1 : 0

  delivery_source_name     = aws_cloudwatch_log_delivery_source.frontend[0].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.frontend[0].arn

  record_fields = [
    "date",
    "time",
    "x-edge-location",
    "c-ip",
    "cs-method",
    "cs(Host)",
    "sc-status",
    "x-edge-result-type",
    "x-edge-detailed-result-type",
    "x-edge-request-id",
    "cs-uri-stem",
    "cs(User-Agent)",
    "sc-content-type",
    "time-taken",
    "ssl-protocol",
    "ssl-cipher",
    "cs-protocol-version",
    "c-country"
  ]

  region = "us-east-1"

  tags = {
    Name        = "cloudsec-frontend-access-delivery"
    Project     = "AWS-Secure-Infrastructure"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }

  depends_on = [
    aws_s3_bucket_policy.s3_access_logs
  ]
}

# ============================================================
# CLOUDFRONT-ONLY S3 READ ACCESS
# ============================================================

resource "aws_s3_bucket_policy" "frontend" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.frontend[0].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowCloudFrontReadOnly"
        Effect = "Allow"

        Principal = {
          Service = "cloudfront.amazonaws.com"
        }

        Action = [
          "s3:GetObject"
        ]

        Resource = "${aws_s3_bucket.frontend[0].arn}/*"

        Condition = {
          StringEquals = {
            "AWS:SourceArn" = aws_cloudfront_distribution.frontend[0].arn
          }
        }
      }
    ]
  })
}

# ============================================================
# DOCUMENT BUCKET CORS FOR DIRECT PRESIGNED POST UPLOADS
# ============================================================

resource "aws_s3_bucket_cors_configuration" "application_documents" {
  count  = var.enable_frontend_hosting ? 1 : 0
  bucket = aws_s3_bucket.application.id

  cors_rule {
    allowed_methods = ["POST"]
    allowed_origins = distinct([
      local.frontend_origin,
      var.api_gateway_cors_origin
    ])
    max_age_seconds = 300
  }
}

# ============================================================
# FRONTEND HOSTING OUTPUTS
# ============================================================

output "frontend_cloudfront_url" {
  description = "HTTPS URL of the frontend CloudFront distribution."
  value = (
    var.enable_frontend_hosting
    ? "https://${aws_cloudfront_distribution.frontend[0].domain_name}"
    : null
  )
}

output "frontend_bucket_name" {
  description = "Private S3 bucket containing frontend assets."
  value = (
    var.enable_frontend_hosting
    ? aws_s3_bucket.frontend[0].id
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
