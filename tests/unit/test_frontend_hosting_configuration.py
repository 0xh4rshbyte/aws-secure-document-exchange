from pathlib import Path

import hcl2


ROOT = Path(__file__).resolve().parents[2]
TERRAFORM = ROOT / "terraform" / "environments" / "dev"

FOUNDATION = TERRAFORM / "foundation"
WORKLOADS = TERRAFORM / "workloads"
IAM = TERRAFORM / "iam-governance"
BOUNDARY = TERRAFORM / "boundary-administration"


def _load_resource(root, filename, resource_type, resource_name):
    path = root / filename

    with path.open(encoding="utf-8") as stream:
        config = hcl2.load(stream)

    matches = [
        block[resource_type][resource_name]
        for block in config.get("resource", [])
        if resource_name in block.get(resource_type, {})
    ]

    assert len(matches) == 1, (
        f"Expected exactly one {resource_type}.{resource_name} "
        f"in {path}; found {len(matches)}"
    )
    return matches[0]


def _value(block, attribute):
    values = block[attribute]
    assert len(values) == 1, f"Expected one value for {attribute}"
    return values[0]


def _source(root, filename):
    return (root / filename).read_text(encoding="utf-8")


def _assert_frontend_feature_gate(resource):
    assert _value(resource, "count") == ("${var.enable_frontend_hosting ? 1 : 0}")


def test_frontend_bucket_is_conditionally_created():
    bucket = _load_resource(
        FOUNDATION, "frontend-hosting.tf", "aws_s3_bucket", "frontend"
    )

    _assert_frontend_feature_gate(bucket)
    assert _value(bucket, "force_destroy") is False
    assert _value(bucket, "bucket_prefix") == (
        "cloudsec-frontend-${data.aws_caller_identity.current.account_id}-"
    )


def test_frontend_bucket_enforces_bucket_owner_ownership():
    controls = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_ownership_controls",
        "frontend",
    )

    _assert_frontend_feature_gate(controls)
    rule = _value(controls, "rule")
    assert _value(rule, "object_ownership") == "BucketOwnerEnforced"


def test_frontend_bucket_blocks_all_public_access():
    block = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_public_access_block",
        "frontend",
    )

    _assert_frontend_feature_gate(block)

    for attribute in (
        "block_public_acls",
        "block_public_policy",
        "ignore_public_acls",
        "restrict_public_buckets",
    ):
        assert _value(block, attribute) is True


def test_frontend_bucket_uses_sse_s3_encryption():
    encryption = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_server_side_encryption_configuration",
        "frontend",
    )

    _assert_frontend_feature_gate(encryption)
    rule = _value(encryption, "rule")
    default_encryption = _value(rule, "apply_server_side_encryption_by_default")
    assert _value(default_encryption, "sse_algorithm") == "AES256"


def test_frontend_bucket_versioning_is_enabled():
    versioning = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_versioning",
        "frontend",
    )

    _assert_frontend_feature_gate(versioning)
    configuration = _value(versioning, "versioning_configuration")
    assert _value(configuration, "status") == "Enabled"


def test_frontend_bucket_lifecycle_retains_and_cleans_versions():
    lifecycle = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_lifecycle_configuration",
        "frontend",
    )

    _assert_frontend_feature_gate(lifecycle)
    rules = lifecycle["rule"]
    assert len(rules) == 2

    retention = next(
        rule for rule in rules if rule["id"] == ["frontend-object-retention"]
    )
    assert retention["status"] == ["Enabled"]
    assert retention["noncurrent_version_expiration"][0]["noncurrent_days"] == [30]
    assert retention["abort_incomplete_multipart_upload"][0][
        "days_after_initiation"
    ] == [7]

    delete_markers = next(
        rule for rule in rules if rule["id"] == ["frontend-expired-delete-markers"]
    )
    assert delete_markers["status"] == ["Enabled"]
    assert delete_markers["expiration"][0]["expired_object_delete_marker"] == [True]


def test_application_document_cors_is_post_only_and_origin_scoped():
    cors = _load_resource(
        FOUNDATION,
        "frontend-hosting.tf",
        "aws_s3_bucket_cors_configuration",
        "application_documents",
    )

    _assert_frontend_feature_gate(cors)
    assert _value(cors, "bucket") == "${aws_s3_bucket.application.id}"

    source = _source(FOUNDATION, "frontend-hosting.tf")
    assert 'allowed_methods = ["POST"]' in source
    assert "allowed_origins = compact(distinct([" in source
    assert "var.frontend_origin" in source
    assert "var.api_gateway_cors_origin" in source
    assert "max_age_seconds = 300" in source



def test_cognito_default_redirect_requires_a_resolved_frontend_origin():
    source = _source(FOUNDATION, "cognito.tf")

    assert "var.enable_frontend_hosting && var.frontend_origin != null" in source
    assert '"${var.frontend_origin}/auth/callback"' in source
    assert '"http://localhost:5173/auth/callback"' in source


def test_frontend_bucket_access_logs_use_dedicated_prefix():
    logging = _load_resource(
        FOUNDATION,
        "s3-access-logging.tf",
        "aws_s3_bucket_logging",
        "frontend",
    )

    _assert_frontend_feature_gate(logging)
    assert _value(logging, "bucket") == "${aws_s3_bucket.frontend[0].id}"
    assert _value(logging, "target_bucket") == ("${aws_s3_bucket.s3_access_logs.id}")
    assert _value(logging, "target_prefix") == "s3-access/frontend/"


def test_cloudfront_distribution_is_feature_gated_and_uses_private_s3_origin():
    distribution = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_distribution",
        "frontend",
    )

    _assert_frontend_feature_gate(distribution)
    assert _value(distribution, "enabled") is True
    assert _value(distribution, "default_root_object") == "index.html"
    assert _value(distribution, "price_class") == "PriceClass_200"

    origin = _value(distribution, "origin")
    assert _value(origin, "domain_name") == (
        "${var.frontend_bucket_regional_domain_name}"
    )
    assert _value(origin, "origin_id") == "cloudsec-frontend-s3"
    assert _value(origin, "origin_access_control_id") == (
        "${aws_cloudfront_origin_access_control.frontend[0].id}"
    )


def test_cloudfront_viewer_access_redirects_to_https():
    distribution = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_distribution",
        "frontend",
    )

    default_behavior = _value(distribution, "default_cache_behavior")
    ordered_behavior = _value(distribution, "ordered_cache_behavior")

    assert _value(default_behavior, "viewer_protocol_policy") == ("redirect-to-https")
    assert _value(ordered_behavior, "viewer_protocol_policy") == ("redirect-to-https")


def test_cloudfront_default_certificate_tls_exception_is_explicit():
    distribution = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_distribution",
        "frontend",
    )

    certificate = _value(distribution, "viewer_certificate")
    assert _value(certificate, "cloudfront_default_certificate") is True
    assert _value(certificate, "minimum_protocol_version") == "TLSv1"

    source = _source(WORKLOADS, "frontend-hosting.tf")
    assert "CKV_AWS_174" in source
    assert (
        "default cloudfront.net certificate requires the TLSv1 viewer security policy"
        in source
    )


def test_cloudfront_behaviors_allow_only_read_methods():
    distribution = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_distribution",
        "frontend",
    )

    default_behavior = _value(distribution, "default_cache_behavior")
    ordered_behavior = _value(distribution, "ordered_cache_behavior")

    for behavior in (default_behavior, ordered_behavior):
        assert _value(behavior, "allowed_methods") == ["GET", "HEAD"]
        assert _value(behavior, "cached_methods") == ["GET", "HEAD"]
        assert _value(behavior, "compress") is True

    assert _value(ordered_behavior, "path_pattern") == "/assets/*"


def test_cloudfront_cache_policies_use_expected_ttls():
    html = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_cache_policy",
        "frontend_html",
    )
    assets = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_cache_policy",
        "frontend_assets",
    )

    for policy in (html, assets):
        _assert_frontend_feature_gate(policy)
        parameters = _value(policy, "parameters_in_cache_key_and_forwarded_to_origin")
        assert _value(parameters, "enable_accept_encoding_gzip") is True
        assert _value(parameters, "enable_accept_encoding_brotli") is True

        assert _value(_value(parameters, "cookies_config"), "cookie_behavior") == "none"
        assert _value(_value(parameters, "headers_config"), "header_behavior") == "none"
        assert (
            _value(
                _value(parameters, "query_strings_config"),
                "query_string_behavior",
            )
            == "none"
        )

    assert _value(html, "min_ttl") == 0
    assert _value(html, "default_ttl") == 0
    assert _value(html, "max_ttl") == 300

    assert _value(assets, "min_ttl") == 0
    assert _value(assets, "default_ttl") == 86400
    assert _value(assets, "max_ttl") == 31536000


def test_cloudfront_oac_requires_sigv4_and_always_signs():
    oac = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_origin_access_control",
        "frontend",
    )

    _assert_frontend_feature_gate(oac)
    assert _value(oac, "origin_access_control_origin_type") == "s3"
    assert _value(oac, "signing_behavior") == "always"
    assert _value(oac, "signing_protocol") == "sigv4"


def test_frontend_spa_function_is_published_and_associated():
    function = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_function",
        "frontend_spa",
    )

    _assert_frontend_feature_gate(function)
    assert _value(function, "runtime") == "cloudfront-js-2.0"
    assert _value(function, "publish") is True
    assert _value(function, "code") == (
        '${file("${path.module}/frontend-spa-rewrite.js")}'
    )

    distribution = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_distribution",
        "frontend",
    )
    behavior = _value(distribution, "default_cache_behavior")
    association = _value(behavior, "function_association")

    assert _value(association, "event_type") == "viewer-request"
    assert _value(association, "function_arn") == (
        "${aws_cloudfront_function.frontend_spa[0].arn}"
    )


def test_frontend_response_headers_enforce_security_policy():
    policy = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_response_headers_policy",
        "frontend",
    )

    _assert_frontend_feature_gate(policy)

    source = _source(WORKLOADS, "frontend-hosting.tf")

    for expected in (
        "default-src 'self';",
        "base-uri 'self';",
        "object-src 'none';",
        "frame-ancestors 'none';",
        "frame-src 'none';",
        "script-src 'self';",
        "style-src 'self';",
        "img-src 'self' data: blob:;",
        "font-src 'self' data:;",
        "upgrade-insecure-requests",
        "strict-origin-when-cross-origin",
        "camera=(), microphone=(), geolocation=()",
    ):
        assert expected in source

    assert 'frame_option = "DENY"' in source
    assert "access_control_max_age_sec = 31536000" in source
    assert "include_subdomains         = false" in source
    assert "preload                    = false" in source


def test_frontend_response_headers_override_security_values():
    policy = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudfront_response_headers_policy",
        "frontend",
    )

    security = _value(policy, "security_headers_config")

    assert _value(_value(security, "content_security_policy"), "override") is True
    assert _value(_value(security, "content_type_options"), "override") is True
    assert _value(_value(security, "frame_options"), "override") is True
    assert _value(_value(security, "referrer_policy"), "override") is True
    assert _value(_value(security, "strict_transport_security"), "override") is True


def test_cloudfront_access_logging_excludes_cookie_and_query_data():
    delivery = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_cloudwatch_log_delivery",
        "frontend",
    )

    _assert_frontend_feature_gate(delivery)
    fields = _value(delivery, "record_fields")

    assert "cs-uri-stem" in fields
    assert "cs(User-Agent)" in fields
    assert "x-edge-detailed-result-type" in fields
    assert "sc-content-type" in fields
    assert "cs(Cookie)" not in fields
    assert "cs-uri-query" not in fields
    assert _value(delivery, "region") == "us-east-1"


def test_frontend_bucket_policy_allows_only_cloudfront_read_access():
    policy = _load_resource(
        WORKLOADS,
        "frontend-hosting.tf",
        "aws_s3_bucket_policy",
        "frontend",
    )

    _assert_frontend_feature_gate(policy)
    assert _value(policy, "bucket") == "${var.frontend_bucket_name}"

    source = _source(WORKLOADS, "frontend-hosting.tf")
    assert 'Sid    = "AllowCloudFrontReadOnly"' in source
    assert 'Service = "cloudfront.amazonaws.com"' in source
    assert '"s3:GetObject"' in source
    assert '"AWS:SourceArn" = aws_cloudfront_distribution.frontend[0].arn' in source
    assert 'Resource = "${var.frontend_bucket_arn}/*"' in source


def test_frontend_deployment_role_is_oidc_scoped_and_uses_boundary():
    role = _load_resource(
        IAM,
        "github-frontend-deployment-iam.tf",
        "aws_iam_role",
        "github_frontend_deploy",
    )

    _assert_frontend_feature_gate(role)
    assert _value(role, "permissions_boundary") == (
        "${var.github_frontend_deploy_boundary_arn}"
    )

    source = _source(IAM, "github-frontend-deployment-iam.tf")
    assert 'Action = "sts:AssumeRoleWithWebIdentity"' in source
    assert '"token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"' in source
    assert (
        '"token.actions.githubusercontent.com:sub" = local.github_frontend_oidc_subject'
        in source
    )

    locals_source = _source(IAM, "locals.tf")
    assert (
        "repo:0xh4rshbyte@181367948/aws-secure-document-exchange"
        "@1465807272:environment:frontend-production"
    ) in locals_source

    workflow = (ROOT / ".github/workflows/frontend-deploy.yml").read_text()
    assert "environment: frontend-production" in workflow
    assert "if: github.ref == 'refs/heads/main'" in workflow


def test_frontend_deployment_boundary_limits_s3_and_cloudfront_actions():
    boundary = _load_resource(
        BOUNDARY,
        "github-frontend-deployment-iam.tf",
        "aws_iam_policy",
        "github_frontend_deploy_boundary",
    )

    _assert_frontend_feature_gate(boundary)
    source = _source(BOUNDARY, "github-frontend-deployment-iam.tf")

    assert '"s3:PutObject"' in source
    assert '"s3:AbortMultipartUpload"' in source
    assert '"cloudfront:CreateInvalidation"' in source
    assert '"cloudfront:GetInvalidation"' in source
    assert '"aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"' in source
    assert '"aws:ResourceTag/Environment" = "dev"' in source
    assert '"cloudfront:TagResource"' not in source
    assert '"cloudfront:UntagResource"' not in source


def test_lambda_signing_role_remains_independently_feature_gated():
    role = _load_resource(
        IAM,
        "github-lambda-signing-iam.tf",
        "aws_iam_role",
        "github_lambda_signing",
    )

    assert _value(role, "count") == "${var.enable_lambda_signing ? 1 : 0}"
    assert _value(role, "permissions_boundary") == (
        "${var.github_lambda_signing_boundary_arn}"
    )

    source = _source(IAM, "github-lambda-signing-iam.tf")
    assert 'Action = "sts:AssumeRoleWithWebIdentity"' in source
    assert '"token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"' in source
    assert (
        '"token.actions.githubusercontent.com:sub" = local.github_lambda_signing_oidc_subject'
        in source
    )

    locals_source = _source(IAM, "locals.tf")
    assert (
        "repo:0xh4rshbyte@181367948/aws-secure-document-exchange"
        "@1465807272:environment:lambda-signing"
    ) in locals_source


def test_lambda_signing_inline_policy_uses_shared_least_privilege_policy():
    policy = _load_resource(
        IAM,
        "github-lambda-signing-iam.tf",
        "aws_iam_role_policy",
        "github_lambda_signing",
    )

    assert _value(policy, "count") == "${var.enable_lambda_signing ? 1 : 0}"
    assert _value(policy, "policy") == (
        "${jsonencode(module.shared_iam_policy_documents.github_lambda_signing_permissions)}"
    )

    module_source = _source(
        ROOT / "terraform" / "modules" / "shared-iam-policy-documents",
        "main.tf",
    )

    for expected in (
        'Sid      = "UploadUnsignedReleasePackages"',
        'Action   = ["s3:PutObject"]',
        'Sid      = "ReadUnsignedReleasePackageVersions"',
        'Action   = ["s3:GetObjectVersion"]',
        'Sid      = "WriteSignedArtifacts"',
        'Action   = ["s3:PutObject"]',
        'Sid      = "ReadVerifiedSignedArtifacts"',
        'Action   = ["s3:GetObject", "s3:GetObjectVersion"]',
        'Sid      = "StartSigningWithApprovedProfileVersion"',
        '"signer:ProfileVersion"',
        'Sid      = "ReadApprovedSigningProfile"',
        'Sid      = "InspectSigningJobs"',
        '"signer:DescribeSigningJob"',
        'Sid      = "ReadSigningArtifactsBucketLocation"',
        'Action   = ["s3:GetBucketLocation"]',
        "Resource = var.inputs.lambda_signing_artifacts_bucket_arn",
        'Sid      = "CheckSigningArtifactsBucket"',
        'Action   = ["s3:ListBucket"]',
    ):
        assert expected in module_source

    assert (
        'Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/unsigned/*"'
        in module_source
    )
    assert (
        'Resource = "${var.inputs.lambda_signing_artifacts_bucket_arn}/signed/*"'
        in module_source
    )
