from pathlib import Path

import hcl2


ROOT = Path(__file__).resolve().parents[2]
WORKLOADS = ROOT / "terraform" / "environments" / "dev" / "workloads"


def _load_resource(filename, resource_type, resource_name):
    path = WORKLOADS / filename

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


def test_internal_alb_listener_requires_https_and_approved_tls_policy():
    listener = _load_resource("alb.tf", "aws_lb_listener", "https")

    assert _value(listener, "port") == 443
    assert _value(listener, "protocol") == "HTTPS"
    assert _value(listener, "ssl_policy") == "ELBSecurityPolicy-TLS13-1-2-2021-06"
    assert _value(listener, "certificate_arn") == ("${var.alb_certificate_arn}")


def test_alb_target_group_uses_https_on_application_port():
    target_group = _load_resource("alb.tf", "aws_lb_target_group", "application")

    assert _value(target_group, "port") == 8080
    assert _value(target_group, "protocol") == "HTTPS"

    health_check = _value(target_group, "health_check")
    assert _value(health_check, "protocol") == "HTTPS"


def test_api_gateway_proxy_integration_uses_https_vpc_link_and_alb():
    integration = _load_resource(
        "api-gateway.tf", "aws_api_gateway_integration", "proxy"
    )

    assert _value(integration, "uri") == (
        "https://${aws_lb.application.dns_name}:443/{proxy}"
    )
    assert _value(integration, "type") == "HTTP_PROXY"
    assert _value(integration, "connection_type") == "VPC_LINK"
    assert _value(integration, "connection_id") == (
        "${aws_apigatewayv2_vpc_link.application.id}"
    )
    assert _value(integration, "integration_target") == ("${aws_lb.application.arn}")

    tls_config = _value(integration, "tls_config")
    assert _value(tls_config, "insecure_skip_verification") is True


def test_api_gateway_root_integration_uses_https_vpc_link_and_alb():
    integration = _load_resource(
        "api-gateway.tf", "aws_api_gateway_integration", "root"
    )

    assert _value(integration, "uri") == "https://${aws_lb.application.dns_name}:443"
    assert _value(integration, "type") == "HTTP_PROXY"
    assert _value(integration, "connection_type") == "VPC_LINK"
    assert _value(integration, "connection_id") == (
        "${aws_apigatewayv2_vpc_link.application.id}"
    )
    assert _value(integration, "integration_target") == ("${aws_lb.application.arn}")

    tls_config = _value(integration, "tls_config")
    assert _value(tls_config, "insecure_skip_verification") is True


def _load_foundation_resource(resource_type, resource_name):
    path = (
        ROOT
        / "terraform"
        / "environments"
        / "dev"
        / "foundation"
        / "security-groups.tf"
    )

    with path.open(encoding="utf-8") as stream:
        config = hcl2.load(stream)

    matches = [
        block[resource_type][resource_name]
        for block in config.get("resource", [])
        if resource_name in block.get(resource_type, {})
    ]

    assert len(matches) == 1, (
        f"Expected exactly one {resource_type}.{resource_name}; found {len(matches)}"
    )
    return matches[0]


def test_vpc_link_egress_is_restricted_to_alb_https():
    rule = _load_foundation_resource(
        "aws_vpc_security_group_egress_rule", "vpc_link_to_alb"
    )

    assert _value(rule, "from_port") == 443
    assert _value(rule, "to_port") == 443
    assert _value(rule, "ip_protocol") == "tcp"
    assert _value(rule, "security_group_id") == (
        "${aws_security_group.api_gateway_vpc_link.id}"
    )
    assert _value(rule, "referenced_security_group_id") == (
        "${aws_security_group.alb.id}"
    )


def test_alb_ingress_is_restricted_to_vpc_link_https():
    rule = _load_foundation_resource(
        "aws_vpc_security_group_ingress_rule", "alb_from_vpc_link"
    )

    assert _value(rule, "from_port") == 443
    assert _value(rule, "to_port") == 443
    assert _value(rule, "ip_protocol") == "tcp"
    assert _value(rule, "security_group_id") == ("${aws_security_group.alb.id}")
    assert _value(rule, "referenced_security_group_id") == (
        "${aws_security_group.api_gateway_vpc_link.id}"
    )


def _load_iam_governance_resource(resource_type, resource_name):
    path = (
        ROOT
        / "terraform"
        / "environments"
        / "dev"
        / "iam-governance"
        / "api-gateway.tf"
    )

    with path.open(encoding="utf-8") as stream:
        config = hcl2.load(stream)

    matches = [
        block[resource_type][resource_name]
        for block in config.get("resource", [])
        if resource_name in block.get(resource_type, {})
    ]

    assert len(matches) == 1, (
        f"Expected exactly one {resource_type}.{resource_name}; found {len(matches)}"
    )
    return matches[0]


def test_api_gateway_cloudwatch_role_uses_dedicated_boundary():
    role = _load_iam_governance_resource("aws_iam_role", "api_gateway_cloudwatch")

    assert _value(role, "permissions_boundary") == (
        "${var.boundary_api_gateway_cloudwatch_arn}"
    )


def test_api_gateway_cloudwatch_role_has_expected_managed_policy():
    attachment = _load_iam_governance_resource(
        "aws_iam_role_policy_attachment", "api_gateway_cloudwatch"
    )

    assert _value(attachment, "role") == ("${aws_iam_role.api_gateway_cloudwatch.name}")
    assert _value(attachment, "policy_arn") == (
        "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
    )


def test_api_gateway_cloudwatch_boundary_uses_shared_policy_output():
    boundary_file = (
        ROOT
        / "terraform"
        / "environments"
        / "dev"
        / "boundary-administration"
        / "iam-permissions-boundaries.tf"
    )

    with boundary_file.open(encoding="utf-8") as stream:
        config = hcl2.load(stream)

    matches = [
        block["aws_iam_policy"]["boundary_api_gateway_cloudwatch"]
        for block in config.get("resource", [])
        if "boundary_api_gateway_cloudwatch" in block.get("aws_iam_policy", {})
    ]

    assert len(matches) == 1, (
        "Expected exactly one API Gateway CloudWatch boundary policy"
    )

    policy = matches[0]
    assert _value(policy, "name") == (
        "CloudSec-Boundary-cloudsec-api-gateway-cloudwatch"
    )
    assert _value(policy, "policy") == (
        "${module.shared_iam_policy_documents.api_gateway_cloudwatch_permissions_json}"
    )
