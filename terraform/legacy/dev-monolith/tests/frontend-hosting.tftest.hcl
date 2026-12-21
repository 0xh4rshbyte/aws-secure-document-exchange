mock_provider "aws" {
  mock_data "aws_iam_openid_connect_provider" {
    defaults = {
      arn            = "arn:aws:iam::117088935455:oidc-provider/token.actions.githubusercontent.com"
      url            = "https://token.actions.githubusercontent.com"
      client_id_list = ["sts.amazonaws.com"]
      tags = {
        Project     = "AWS-Secure-Infrastructure"
        Environment = "bootstrap"
        Name        = "CloudSec-GitHubActions-OIDC"
        ManagedBy   = "Terraform"
      }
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

  mock_data "aws_acm_certificate" {
    defaults = {
      arn    = "arn:aws:acm:ap-south-1:117088935455:certificate/12345678-1234-1234-1234-123456789012"
      domain = "alb.cloudsec.internal"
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
  target = aws_s3_bucket.frontend

  values = {
    arn                         = "arn:aws:s3:::cloudsec-frontend-test"
    bucket_regional_domain_name = "cloudsec-frontend-test.s3.ap-south-1.amazonaws.com"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_origin_access_control.frontend

  values = {
    id = "E123456789TEST"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_distribution.frontend

  values = {
    arn         = "arn:aws:cloudfront::117088935455:distribution/E123456789TEST"
    domain_name = "d123456789test.cloudfront.net"
  }

  override_during = plan
}

override_resource {
  target = aws_s3_bucket.application

  values = {
    bucket_regional_domain_name = "cloudsec-application-test.s3.ap-south-1.amazonaws.com"
  }

  override_during = plan
}

override_resource {
  target = aws_api_gateway_rest_api.application

  values = {
    id = "a1b2c3d4e5"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_cache_policy.frontend_html

  values = {
    id = "658327ea-f89d-43fb-a6e8-49da12345678"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_cache_policy.frontend_assets

  values = {
    id = "658327ea-f89d-43fb-a6e8-49da12345679"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_response_headers_policy.frontend

  values = {
    id = "12345678-1234-1234-1234-123456789012"
  }

  override_during = plan
}

override_resource {
  target = aws_cloudfront_function.frontend_spa

  values = {
    arn = "arn:aws:cloudfront::117088935455:function/cloudsec-frontend-spa-routing"
  }

  override_during = plan
}

override_resource {
  target          = aws_iam_policy.github_frontend_deploy_boundary
  override_during = plan

  values = {
    arn = "arn:aws:iam::117088935455:policy/CloudSec-GitHubFrontendDeployBoundary"
  }
}

override_resource {
  target          = aws_iam_role.github_frontend_deploy
  override_during = plan

  values = {
    arn                  = "arn:aws:iam::117088935455:role/CloudSec-GitHubFrontendDeployRole"
    permissions_boundary = "arn:aws:iam::117088935455:policy/CloudSec-GitHubFrontendDeployBoundary"

    assume_role_policy = jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid    = "AllowTrustedGitHubMainBranch"
          Effect = "Allow"

          Principal = {
            Federated = "arn:aws:iam::117088935455:oidc-provider/token.actions.githubusercontent.com"
          }

          Action = "sts:AssumeRoleWithWebIdentity"

          Condition = {
            StringEquals = {
              "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
              "token.actions.githubusercontent.com:sub" = "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:ref:refs/heads/main"
            }
          }
        }
      ]
    })
  }
}

override_resource {
  target          = aws_iam_role_policy.github_frontend_deploy
  override_during = plan

  values = {}
}

run "frontend_hosting_disabled" {
  command = plan

  assert {
    condition = (
      length(aws_iam_role.github_frontend_deploy) == 0 &&
      length(aws_iam_policy.github_frontend_deploy_boundary) == 0 &&
      length(aws_iam_role_policy.github_frontend_deploy) == 0
    )

    error_message = "Disabling frontend hosting must also disable its GitHub deployment role, permissions boundary, and inline policy."
  }

  variables {
    enable_frontend_hosting      = false
    lambda_release_manifest_path = "tests/fixtures/lambda-release-manifest.json"
  }

  assert {
    condition = (
      length(aws_iam_role.github_lambda_signing) == 1 &&
      length(aws_iam_policy.github_lambda_signing_boundary) == 1 &&
      length(aws_iam_role_policy.github_lambda_signing) == 1 &&
      local.github_lambda_signing_oidc_subject ==
      "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:lambda-signing"
    )
    error_message = "The dedicated Lambda signing role, boundary, or environment trust is missing."
  }

  assert {
    condition = (
      anytrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        statement.Sid == "UploadUnsignedReleasePackages" &&
        contains(statement.Action, "s3:PutObject") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/unsigned/*"
      ]) &&
      anytrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        statement.Sid == "ReadVerifiedSignedArtifacts" &&
        contains(statement.Action, "s3:GetObject") &&
        contains(statement.Action, "s3:GetObjectVersion") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/signed/*"
      ]) &&
      alltrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        !(contains(statement.Action, "s3:PutObject") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/signed/*")
      ])
    )
    error_message = "The signing role must upload only unsigned packages and must not directly write signed artifacts."
  }

  assert {
    condition = alltrue([
      length(aws_s3_bucket.frontend) == 0,
      length(aws_s3_bucket_versioning.frontend) == 0,
      length(aws_s3_bucket_lifecycle_configuration.frontend) == 0,
      length(aws_cloudfront_distribution.frontend) == 0,
      length(aws_s3_bucket_policy.frontend) == 0,
      length(aws_s3_bucket_logging.frontend) == 0,
      length(aws_s3_bucket_cors_configuration.application_documents) == 0
    ])

    error_message = "Frontend hosting is disabled, but one or more conditional frontend resources are still planned."
  }
}

run "frontend_hosting_enabled" {
  command = plan

  variables {
    enable_frontend_hosting      = true
    lambda_release_manifest_path = "tests/fixtures/lambda-release-manifest.json"
  }

  # ----------------------------------------------------------
  # GITHUB FRONTEND DEPLOYMENT IAM
  # ----------------------------------------------------------

  assert {
    condition = (
      length(aws_iam_role.github_frontend_deploy) == 1 &&
      length(aws_iam_policy.github_frontend_deploy_boundary) == 1 &&
      length(aws_iam_role_policy.github_frontend_deploy) == 1 &&
      local.github_frontend_oidc_subject ==
      "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:ref:refs/heads/main"
    )

    error_message = "Frontend deployment must create its dedicated role, boundary, inline policy, and exact main-branch trust subject."
  }


  assert {
    condition = (
      length(data.aws_iam_openid_connect_provider.github_actions) == 1 &&
      data.aws_iam_openid_connect_provider.github_actions[0].url ==
      "https://token.actions.githubusercontent.com" &&
      toset(data.aws_iam_openid_connect_provider.github_actions[0].client_id_list) ==
      toset(["sts.amazonaws.com"])
    )

    error_message = "The frontend deployment root must look up the bootstrap-owned GitHub OIDC provider with the approved issuer and STS audience."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_role.github_frontend_deploy[0].assume_role_policy).Statement) == 1 &&
      jsondecode(aws_iam_role.github_frontend_deploy[0].assume_role_policy).Statement[0].Principal.Federated ==
      data.aws_iam_openid_connect_provider.github_actions[0].arn &&
      jsondecode(aws_iam_role.github_frontend_deploy[0].assume_role_policy).Statement[0].Action ==
      "sts:AssumeRoleWithWebIdentity" &&
      jsondecode(aws_iam_role.github_frontend_deploy[0].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] ==
      "sts.amazonaws.com" &&
      jsondecode(aws_iam_role.github_frontend_deploy[0].assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"] ==
      local.github_frontend_oidc_subject
    )

    error_message = "Frontend deployment trust must be restricted to the exact GitHub OIDC provider, STS audience, repository, and main branch."
  }

  assert {
    condition = (
      aws_iam_role.github_frontend_deploy[0].permissions_boundary ==
      aws_iam_policy.github_frontend_deploy_boundary[0].arn
    )

    error_message = "Frontend deployment role must use its dedicated permissions boundary."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement) == 2 &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[0].Sid == "FrontendObjectDeployment" &&
      toset(jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[0].Action) ==
      toset(["s3:PutObject", "s3:AbortMultipartUpload"]) &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[0].Resource ==
      "${aws_s3_bucket.frontend[0].arn}/*" &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[1].Sid == "FrontendCloudFrontInvalidation" &&
      toset(jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[1].Action) ==
      toset(["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]) &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[1].Resource ==
      "arn:${data.aws_partition.current.partition}:cloudfront::117088935455:distribution/*" &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[1].Condition.StringEquals["aws:ResourceTag/Project"] ==
      "AWS-Secure-Infrastructure" &&
      jsondecode(aws_iam_policy.github_frontend_deploy_boundary[0].policy).Statement[1].Condition.StringEquals["aws:ResourceTag/Environment"] ==
      "dev"
    )

    error_message = "Frontend deployment boundary must limit S3 uploads to the frontend bucket and CloudFront invalidations to project-tagged distributions."
  }

  assert {
    condition = (
      length(jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement) == 2 &&
      jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[0].Sid == "FrontendObjectDeployment" &&
      toset(jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[0].Action) ==
      toset(["s3:PutObject", "s3:AbortMultipartUpload"]) &&
      jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[0].Resource ==
      "${aws_s3_bucket.frontend[0].arn}/*" &&
      jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[1].Sid == "FrontendCloudFrontInvalidation" &&
      toset(jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[1].Action) ==
      toset(["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]) &&
      jsondecode(aws_iam_role_policy.github_frontend_deploy[0].policy).Statement[1].Resource ==
      aws_cloudfront_distribution.frontend[0].arn
    )

    error_message = "Frontend deployment permissions must be limited to object upload on the frontend bucket and invalidation of its own CloudFront distribution."
  }

  assert {
    condition = (
      output.github_frontend_deploy_role_arn ==
      aws_iam_role.github_frontend_deploy[0].arn &&
      output.github_frontend_deploy_boundary_arn ==
      aws_iam_policy.github_frontend_deploy_boundary[0].arn
    )

    error_message = "Frontend deployment role and boundary outputs must expose the correct ARNs."
  }

  assert {
    condition = (
      length(aws_iam_role.github_lambda_signing) == 1 &&
      length(aws_iam_policy.github_lambda_signing_boundary) == 1 &&
      length(aws_iam_role_policy.github_lambda_signing) == 1 &&
      local.github_lambda_signing_oidc_subject ==
      "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:lambda-signing"
    )
    error_message = "The dedicated Lambda signing role, boundary, or environment trust is missing."
  }

  assert {
    condition = (
      anytrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        statement.Sid == "UploadUnsignedReleasePackages" &&
        contains(statement.Action, "s3:PutObject") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/unsigned/*"
      ]) &&
      anytrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        statement.Sid == "ReadVerifiedSignedArtifacts" &&
        contains(statement.Action, "s3:GetObject") &&
        contains(statement.Action, "s3:GetObjectVersion") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/signed/*"
      ]) &&
      alltrue([
        for statement in local.github_lambda_signing_permissions.Statement :
        !(contains(statement.Action, "s3:PutObject") &&
        statement.Resource == "${aws_s3_bucket.lambda_signing_artifacts.arn}/signed/*")
      ])
    )
    error_message = "The signing role must upload only unsigned packages and must not directly write signed artifacts."
  }

  assert {
    condition = alltrue([
      length(aws_s3_bucket.frontend) == 1,
      length(aws_s3_bucket_ownership_controls.frontend) == 1,
      length(aws_s3_bucket_public_access_block.frontend) == 1,
      length(aws_s3_bucket_server_side_encryption_configuration.frontend) == 1,
      length(aws_s3_bucket_versioning.frontend) == 1,
      length(aws_s3_bucket_lifecycle_configuration.frontend) == 1,
      length(aws_cloudfront_origin_access_control.frontend) == 1,
      length(aws_cloudfront_function.frontend_spa) == 1,
      length(aws_cloudfront_cache_policy.frontend_html) == 1,
      length(aws_cloudfront_cache_policy.frontend_assets) == 1,
      length(aws_cloudfront_response_headers_policy.frontend) == 1,
      length(aws_cloudfront_distribution.frontend) == 1,
      length(aws_s3_bucket_policy.frontend) == 1,
      length(aws_s3_bucket_logging.frontend) == 1,
      length(aws_s3_bucket_cors_configuration.application_documents) == 1
    ])

    error_message = "Frontend hosting is enabled, but one or more required frontend resources are missing from the plan."
  }

  # ----------------------------------------------------------
  # S3 SECURITY CONFIGURATION
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_s3_bucket_ownership_controls.frontend[0].rule[0].object_ownership == "BucketOwnerEnforced",

      aws_s3_bucket_public_access_block.frontend[0].block_public_acls == true,
      aws_s3_bucket_public_access_block.frontend[0].block_public_policy == true,
      aws_s3_bucket_public_access_block.frontend[0].ignore_public_acls == true,
      aws_s3_bucket_public_access_block.frontend[0].restrict_public_buckets == true,

      anytrue(flatten([
        for rule in aws_s3_bucket_server_side_encryption_configuration.frontend[0].rule : [
          for encryption in rule.apply_server_side_encryption_by_default :
          encryption.sse_algorithm == "AES256"
        ]
      ])),

      aws_s3_bucket_versioning.frontend[0].versioning_configuration[0].status == "Enabled"
    ])

    error_message = "Frontend S3 security configuration does not meet the expected ownership, public-access, encryption, or versioning requirements."
  }

  # ----------------------------------------------------------
  # CLOUDFRONT ORIGIN ACCESS CONTROL
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_origin_access_control.frontend[0].origin_access_control_origin_type == "s3",
      aws_cloudfront_origin_access_control.frontend[0].signing_behavior == "always",
      aws_cloudfront_origin_access_control.frontend[0].signing_protocol == "sigv4"
    ])

    error_message = "CloudFront OAC must use an S3 origin and always sign requests using SigV4."
  }

  # ----------------------------------------------------------
  # CLOUDFRONT DISTRIBUTION SECURITY
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_distribution.frontend[0].enabled == true,
      aws_cloudfront_distribution.frontend[0].default_root_object == "index.html",
      aws_cloudfront_distribution.frontend[0].price_class == "PriceClass_200",

      aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https",

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].viewer_protocol_policy == "redirect-to-https",

      aws_cloudfront_distribution.frontend[0].viewer_certificate[0].cloudfront_default_certificate == true,
      aws_cloudfront_distribution.frontend[0].viewer_certificate[0].minimum_protocol_version == "TLSv1",

      anytrue([
        for association in aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].function_association :
        association.event_type == "viewer-request"
      ])
    ])

    error_message = "CloudFront distribution must enforce HTTPS, use the default certificate's supported TLS policy, and attach the SPA routing function."
  }

  # ----------------------------------------------------------
  # CACHE POLICY CONFIGURATION
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_cache_policy.frontend_html[0].min_ttl == 0,
      aws_cloudfront_cache_policy.frontend_html[0].default_ttl == 0,
      aws_cloudfront_cache_policy.frontend_html[0].max_ttl == 300,

      aws_cloudfront_cache_policy.frontend_assets[0].min_ttl == 0,
      aws_cloudfront_cache_policy.frontend_assets[0].default_ttl == 86400,
      aws_cloudfront_cache_policy.frontend_assets[0].max_ttl == 31536000
    ])

    error_message = "Frontend HTML and static asset cache TTL settings do not match the expected caching policy."
  }

  # ----------------------------------------------------------
  # RESPONSE SECURITY HEADERS
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].content_type_options[0].override == true,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].frame_options[0].frame_option == "DENY",

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].strict_transport_security[0].access_control_max_age_sec == 31536000,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].referrer_policy[0].referrer_policy == "strict-origin-when-cross-origin",

      anytrue([
        for item in aws_cloudfront_response_headers_policy.frontend[0].custom_headers_config[0].items :
        item.header == "Permissions-Policy"
      ])
    ])

    error_message = "Frontend response security headers do not meet the expected configuration."
  }

  # ----------------------------------------------------------
  # FRONTEND ACCESS LOGGING
  # ----------------------------------------------------------

  assert {
    condition = (
      alltrue([
        for field in [
          "cs-uri-stem",
          "cs(User-Agent)",
          "x-edge-detailed-result-type",
          "sc-content-type"
        ] : contains(aws_cloudwatch_log_delivery.frontend[0].record_fields, field)
      ]) &&
      !contains(aws_cloudwatch_log_delivery.frontend[0].record_fields, "cs(Cookie)") &&
      !contains(aws_cloudwatch_log_delivery.frontend[0].record_fields, "cs-uri-query")
    )

    error_message = "CloudFront logs must include diagnostic fields without recording cookies or query strings."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_logging.frontend[0].target_prefix == "s3-access/frontend/"
    ])

    error_message = "Frontend S3 access logging must use the dedicated access-logs bucket and expected prefix."
  }

  # ----------------------------------------------------------
  # FRONTEND S3 BUCKET POLICY
  # ----------------------------------------------------------

  assert {
    condition = (
      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Version == "2012-10-17" &&
      length(jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement) == 1 &&

      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Sid == "AllowCloudFrontReadOnly" &&
      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Effect == "Allow" &&

      toset(keys(jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Principal)) == toset(["Service"]) &&
      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Principal.Service == "cloudfront.amazonaws.com" &&

      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Action == ["s3:GetObject"] &&

      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Resource == "${aws_s3_bucket.frontend[0].arn}/*" &&

      toset(keys(jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Condition)) == toset(["StringEquals"]) &&
      toset(keys(jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Condition.StringEquals)) == toset(["AWS:SourceArn"]) &&

      jsondecode(aws_s3_bucket_policy.frontend[0].policy).Statement[0].Condition.StringEquals["AWS:SourceArn"] == aws_cloudfront_distribution.frontend[0].arn
    )

    error_message = "Frontend S3 bucket policy must contain exactly one CloudFront-only GetObject statement scoped to the intended distribution and frontend bucket."
  }

  # ----------------------------------------------------------
  # CONTENT SECURITY POLICY
  # ----------------------------------------------------------

  assert {
    condition = (
      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].content_security_policy[0].override == true &&

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].content_security_policy[0].content_security_policy == join(" ", [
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
    )

    error_message = "Frontend CSP must exactly match the approved directives and trusted origins, with the CloudFront response-header override enabled."
  }

  # ----------------------------------------------------------
  # CLOUDFRONT OAC ASSOCIATION
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      anytrue([
        for origin in aws_cloudfront_distribution.frontend[0].origin :
        origin.origin_access_control_id == aws_cloudfront_origin_access_control.frontend[0].id &&
        origin.domain_name == aws_s3_bucket.frontend[0].bucket_regional_domain_name
      ])
    ])

    error_message = "CloudFront must use the intended frontend S3 origin and its Origin Access Control."
  }

  # ----------------------------------------------------------
  # CLOUDFRONT ORIGIN AND CACHE BEHAVIOR
  # ----------------------------------------------------------

  assert {
    condition = (
      length(aws_cloudfront_distribution.frontend[0].origin) == 1 &&

      alltrue([
        for origin in aws_cloudfront_distribution.frontend[0].origin :
        origin.origin_id == "cloudsec-frontend-s3" &&
        origin.domain_name == aws_s3_bucket.frontend[0].bucket_regional_domain_name &&
        origin.origin_access_control_id == aws_cloudfront_origin_access_control.frontend[0].id
      ]) &&

      aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].target_origin_id == "cloudsec-frontend-s3" &&

      toset(aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].allowed_methods) == toset(["GET", "HEAD"]) &&

      toset(aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].cached_methods) == toset(["GET", "HEAD"]) &&

      aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].compress == true &&

      aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].cache_policy_id == aws_cloudfront_cache_policy.frontend_html[0].id &&

      aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].response_headers_policy_id == aws_cloudfront_response_headers_policy.frontend[0].id &&

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].path_pattern == "/assets/*" &&

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].target_origin_id == "cloudsec-frontend-s3" &&

      toset(aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].allowed_methods) == toset(["GET", "HEAD"]) &&

      toset(aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].cached_methods) == toset(["GET", "HEAD"]) &&

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].compress == true &&

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].cache_policy_id == aws_cloudfront_cache_policy.frontend_assets[0].id &&

      aws_cloudfront_distribution.frontend[0].ordered_cache_behavior[0].response_headers_policy_id == aws_cloudfront_response_headers_policy.frontend[0].id
    )

    error_message = "CloudFront must use exactly the intended private S3 origin, restrict viewer methods to GET and HEAD, and associate the correct cache and response-header policies with both behaviors."
  }

  # ----------------------------------------------------------
  # SPA FUNCTION ASSOCIATION
  # ----------------------------------------------------------

  assert {
    condition = (
      aws_cloudfront_function.frontend_spa[0].runtime == "cloudfront-js-2.0" &&
      aws_cloudfront_function.frontend_spa[0].publish == true &&

      length(aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].function_association) == 1 &&

      alltrue([
        for association in aws_cloudfront_distribution.frontend[0].default_cache_behavior[0].function_association :
        association.event_type == "viewer-request" &&
        association.function_arn == aws_cloudfront_function.frontend_spa[0].arn
      ])
    )

    error_message = "The published CloudFront SPA function must be associated with the default behavior at viewer-request."
  }

  # ----------------------------------------------------------
  # CACHE KEY RESTRICTIONS
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_cache_policy.frontend_html[0].parameters_in_cache_key_and_forwarded_to_origin[0].cookies_config[0].cookie_behavior == "none",
      aws_cloudfront_cache_policy.frontend_html[0].parameters_in_cache_key_and_forwarded_to_origin[0].headers_config[0].header_behavior == "none",
      aws_cloudfront_cache_policy.frontend_html[0].parameters_in_cache_key_and_forwarded_to_origin[0].query_strings_config[0].query_string_behavior == "none",

      aws_cloudfront_cache_policy.frontend_assets[0].parameters_in_cache_key_and_forwarded_to_origin[0].cookies_config[0].cookie_behavior == "none",
      aws_cloudfront_cache_policy.frontend_assets[0].parameters_in_cache_key_and_forwarded_to_origin[0].headers_config[0].header_behavior == "none",
      aws_cloudfront_cache_policy.frontend_assets[0].parameters_in_cache_key_and_forwarded_to_origin[0].query_strings_config[0].query_string_behavior == "none",

      aws_cloudfront_cache_policy.frontend_html[0].parameters_in_cache_key_and_forwarded_to_origin[0].enable_accept_encoding_gzip == true,
      aws_cloudfront_cache_policy.frontend_html[0].parameters_in_cache_key_and_forwarded_to_origin[0].enable_accept_encoding_brotli == true,

      aws_cloudfront_cache_policy.frontend_assets[0].parameters_in_cache_key_and_forwarded_to_origin[0].enable_accept_encoding_gzip == true,
      aws_cloudfront_cache_policy.frontend_assets[0].parameters_in_cache_key_and_forwarded_to_origin[0].enable_accept_encoding_brotli == true
    ])

    error_message = "Frontend cache policies must exclude cookies, headers and query strings from cache keys while supporting compressed representations."
  }

  # ----------------------------------------------------------
  # RESPONSE HEADER OVERRIDES
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].content_type_options[0].override == true,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].frame_options[0].override == true,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].referrer_policy[0].override == true,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].strict_transport_security[0].override == true,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].strict_transport_security[0].include_subdomains == false,

      aws_cloudfront_response_headers_policy.frontend[0].security_headers_config[0].strict_transport_security[0].preload == false
    ])

    error_message = "Frontend security headers must override origin values and retain the explicitly selected HSTS settings."
  }

  # ----------------------------------------------------------
  # DOCUMENT BUCKET CORS ORIGIN RESTRICTIONS
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      length(aws_s3_bucket_cors_configuration.application_documents[0].cors_rule) == 1,

      alltrue([
        for rule in aws_s3_bucket_cors_configuration.application_documents[0].cors_rule :
        toset(rule.allowed_origins) == toset(distinct([
          local.frontend_origin,
          var.api_gateway_cors_origin
        ])) &&
        toset(rule.allowed_methods) == toset(["POST"]) &&
        rule.max_age_seconds == 300
      ])
    ])

    error_message = "Document bucket CORS must permit only the explicitly configured frontend/API origins and POST uploads."
  }

  # ----------------------------------------------------------
  # FRONTEND LIFECYCLE
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      anytrue([
        for rule in aws_s3_bucket_lifecycle_configuration.frontend[0].rule :
        rule.id == "frontend-object-retention" &&
        rule.status == "Enabled" &&
        anytrue([
          for expiration in rule.noncurrent_version_expiration :
          expiration.noncurrent_days == 30
        ]) &&
        anytrue([
          for multipart in rule.abort_incomplete_multipart_upload :
          multipart.days_after_initiation == 7
        ])
      ]),

      anytrue([
        for rule in aws_s3_bucket_lifecycle_configuration.frontend[0].rule :
        rule.id == "frontend-expired-delete-markers" &&
        rule.status == "Enabled"
      ])
    ])

    error_message = "Frontend lifecycle must retain noncurrent versions for 30 days, abort incomplete multipart uploads after 7 days, and clean up expired delete markers."
  }

  # ----------------------------------------------------------
  # PERMISSIONS POLICY VALUE
  # ----------------------------------------------------------

  assert {
    condition = anytrue([
      for item in aws_cloudfront_response_headers_policy.frontend[0].custom_headers_config[0].items :
      item.header == "Permissions-Policy" &&
      item.value == "camera=(), microphone=(), geolocation=()" &&
      item.override == true
    ])

    error_message = "Permissions-Policy must disable camera, microphone, and geolocation."
  }

  # ----------------------------------------------------------
  # DOCUMENT BUCKET CORS
  # ----------------------------------------------------------

  assert {
    condition = alltrue([
      anytrue([
        for rule in aws_s3_bucket_cors_configuration.application_documents[0].cors_rule :
        contains(rule.allowed_methods, "POST") && rule.max_age_seconds == 300
      ])
    ])

    error_message = "Frontend document-upload CORS must allow POST and use the expected preflight cache duration."
  }
}
