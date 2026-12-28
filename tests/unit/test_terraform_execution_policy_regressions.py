from pathlib import Path

import hcl2


POLICY_FILE = (
    Path(__file__).resolve().parents[2]
    / "terraform"
    / "bootstrap"
    / "terraform-execution-policies.tf"
)

APPROVED_SUBNET_NAMES = {
    "cloudsec-public-a",
    "cloudsec-public-b",
    "cloudsec-private-a",
    "cloudsec-private-b",
}


def _flatten(value):
    if isinstance(value, list):
        return [item for child in value for item in _flatten(child)]
    return [value]


MANAGED_POLICY_FILE = (
    POLICY_FILE.parent / "terraform-execution-apply-managed-policies.tf"
)

MANAGED_POLICY_FRAGMENTS = {
    "terraform_apply_state": ["terraform_apply_managed_state"],
    "terraform_apply_pass_role": ["terraform_apply_managed_pass_role"],
    "terraform_apply_ecs": ["terraform_apply_managed_ecs"],
    "terraform_apply_apigateway": [
        "terraform_apply_managed_apigateway_part_1",
        "terraform_apply_managed_apigateway_part_2",
    ],
    "terraform_apply_elbv2": ["terraform_apply_managed_elbv2"],
    "terraform_apply_autoscaling": ["terraform_apply_managed_autoscaling"],
    "terraform_apply_ssm": ["terraform_apply_managed_ssm"],
    "terraform_apply_ec2": [
        "terraform_apply_managed_ec2_part_1",
        "terraform_apply_managed_ec2_part_2",
        "terraform_apply_managed_ec2_part_3",
        "terraform_apply_managed_ec2_part_4",
    ],
    "terraform_apply_flow_logs_delivery": [
        "terraform_apply_managed_flow_logs_delivery",
    ],
    "terraform_apply_cloudwatch_delivery": [
        "terraform_apply_managed_cloudwatch_delivery_part_1",
        "terraform_apply_managed_cloudwatch_delivery_part_2",
    ],
    "terraform_apply_cloudtrail": ["terraform_apply_managed_cloudtrail"],
    "terraform_apply_cloudwatch": [
        "terraform_apply_managed_cloudwatch_part_1",
        "terraform_apply_managed_cloudwatch_part_2",
    ],
    "terraform_apply_sns": ["terraform_apply_managed_sns"],
    "terraform_apply_iam_governance": ["terraform_apply_managed_iam_governance"],
}


def _load_policy(name):
    fragments = MANAGED_POLICY_FRAGMENTS.get(name)
    if fragments is None:
        with POLICY_FILE.open() as stream:
            config = hcl2.load(stream)

        for block in config.get("data", []):
            documents = block.get("aws_iam_policy_document", {})
            if name in documents:
                return documents[name]

        raise AssertionError(f"IAM policy document not found: {name}")

    with MANAGED_POLICY_FILE.open() as stream:
        config = hcl2.load(stream)

    documents = {}
    for block in config.get("data", []):
        documents.update(block.get("aws_iam_policy_document", {}))

    missing = [fragment for fragment in fragments if fragment not in documents]
    assert not missing, f"Managed policy fragments missing for {name}: {missing}"

    return {
        "statement": [
            statement
            for fragment in fragments
            for statement in documents[fragment].get("statement", [])
        ]
    }


def _statement(policy, sid):
    for statement in policy.get("statement", []):
        if _flatten(statement.get("sid", [])) == [sid]:
            return statement

    raise AssertionError(f"IAM statement not found: {sid}")


def _condition(statement, variable):
    matches = [
        condition
        for condition in statement.get("condition", [])
        if _flatten(condition.get("variable", [])) == [variable]
    ]

    assert len(matches) == 1, (
        f"Expected exactly one condition for {variable}; found {len(matches)}"
    )
    condition = matches[0]

    return (
        _flatten(condition.get("test", [])),
        set(_flatten(condition.get("values", []))),
    )


def test_project_vpc_creation_requires_exact_ownership_tags():
    policy = _load_policy("terraform_apply_ec2")
    statement = _statement(policy, "CreateProjectVPC")

    assert _flatten(statement["effect"]) == ["Allow"]
    assert _flatten(statement["actions"]) == ["ec2:CreateVpc"]

    assert _condition(statement, "aws:RequestTag/Name") == (
        ["StringEquals"],
        {"cloudsec-vpc"},
    )
    assert _condition(statement, "aws:RequestTag/Project") == (
        ["StringEquals"],
        {"AWS-Secure-Infrastructure"},
    )
    assert _condition(statement, "aws:RequestTag/Environment") == (
        ["StringEquals"],
        {"dev"},
    )
    assert _condition(statement, "aws:TagKeys") == (
        ["ForAllValues:StringEquals"],
        {"Name", "Project", "Environment"},
    )


def test_prefix_list_permissions_are_limited_to_required_aws_managed_lists():
    policy = _load_policy("terraform_apply_ec2")
    statement = _statement(policy, "ManageRulesUsingRegionalPrefixLists")

    assert _flatten(statement["effect"]) == ["Allow"]
    assert _flatten(statement["actions"]) == ["ec2:ModifySecurityGroupRules"]
    assert set(_flatten(statement["resources"])) == {
        "arn:aws:ec2:ap-south-1:aws:prefix-list/pl-78a54011",
        "arn:aws:ec2:ap-south-1:aws:prefix-list/pl-66a7420f",
    }


def test_cloudfront_log_delivery_bucket_policy_is_tag_scoped():
    policy = _load_policy("terraform_apply_cloudwatch_delivery")
    statement = _statement(
        policy,
        "ManageCloudFrontLogDeliveryDestinationBucketPolicy",
    )

    assert _flatten(statement["effect"]) == ["Allow"]
    assert set(_flatten(statement["actions"])) == {
        "s3:GetBucketPolicy",
        "s3:PutBucketPolicy",
    }
    assert _flatten(statement["resources"]) == [
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*"
    ]
    assert _condition(statement, "aws:ResourceTag/Project") == (
        ["StringEquals"],
        {"AWS-Secure-Infrastructure"},
    )
    assert _condition(statement, "aws:ResourceTag/Environment") == (
        ["StringEquals"],
        {"dev"},
    )


def test_autoscaling_create_and_update_are_bounded():
    policy = _load_policy("terraform_apply_autoscaling")

    create = _statement(policy, "CreateApplicationAutoScalingGroup")
    update = _statement(
        policy,
        "UpdateApplicationAutoScalingGroupWithNumberedLaunchTemplateVersion",
    )

    for statement in (create, update):
        assert _condition(statement, "autoscaling:MinSize") == (
            ["NumericEquals"],
            {"0"},
        )
        assert _condition(statement, "autoscaling:MaxSize") == (
            ["NumericEquals"],
            {"3"},
        )
        assert _condition(statement, "autoscaling:LaunchTemplateVersionSpecified") == (
            ["Bool"],
            {"true"},
        )

    assert _flatten(create["actions"]) == ["autoscaling:CreateAutoScalingGroup"]
    assert _flatten(update["actions"]) == ["autoscaling:UpdateAutoScalingGroup"]


def test_autoscaling_force_delete_is_explicitly_denied():
    policy = _load_policy("terraform_apply_autoscaling")
    statement = _statement(policy, "DenyForceDeleteApplicationAutoScalingGroup")

    assert _flatten(statement["effect"]) == ["Deny"]
    assert _flatten(statement["actions"]) == ["autoscaling:DeleteAutoScalingGroup"]
    assert _condition(statement, "autoscaling:ForceDelete") == (
        ["Bool"],
        {"true"},
    )
    assert any(
        "cloudsec-application-asg" in resource
        for resource in _flatten(statement["resources"])
    )


def test_subnet_creation_and_tagging_use_only_approved_names_and_tiers():
    policy = _load_policy("terraform_apply_ec2")

    for sid in ("CreateProjectSubnets", "TagProjectSubnetsOnCreation"):
        statement = _statement(policy, sid)

        assert _condition(statement, "aws:RequestTag/Name") == (
            ["StringEquals"],
            APPROVED_SUBNET_NAMES,
        )
        assert _condition(statement, "aws:RequestTag/Tier") == (
            ["StringEquals"],
            {"public", "private"},
        )
        assert _condition(statement, "aws:TagKeys") == (
            ["ForAllValues:StringEquals"],
            {"Name", "Tier", "Project", "Environment"},
        )


def test_application_instances_can_launch_only_in_private_subnets():
    policy = _load_policy("terraform_apply_ec2")
    statement = _statement(policy, "RunInstancesForProjectApplicationSubnet")

    assert _condition(statement, "aws:ResourceTag/Tier") == (
        ["StringEquals"],
        {"private"},
    )
    assert _condition(statement, "aws:ResourceTag/Project") == (
        ["StringEquals"],
        {"AWS-Secure-Infrastructure"},
    )
    assert _condition(statement, "aws:ResourceTag/Environment") == (
        ["StringEquals"],
        {"dev"},
    )


def test_application_launch_template_identity_is_restricted():
    policy = _load_policy("terraform_apply_ec2")

    create = _statement(policy, "CreateTaggedApplicationLaunchTemplate")
    manage = _statement(policy, "ManageTaggedApplicationLaunchTemplate")

    expected_name = {"cloudsec-application-launch-template"}

    assert _condition(create, "aws:RequestTag/Name") == (
        ["StringEquals"],
        expected_name,
    )
    assert _condition(manage, "aws:ResourceTag/Name") == (
        ["StringEquals"],
        expected_name,
    )


def test_application_instance_launch_requires_hardened_metadata_and_networking():
    policy = _load_policy("terraform_apply_ec2")
    statement = _statement(policy, "RunInstancesForProjectApplicationInstance")

    assert _condition(statement, "ec2:MetadataHttpTokens") == (
        ["StringEquals"],
        {"required"},
    )
    assert _condition(statement, "ec2:MetadataHttpPutResponseHopLimit") == (
        ["NumericEquals"],
        {"1"},
    )
    assert _condition(statement, "ec2:AssociatePublicIpAddress") == (
        ["Bool"],
        {"false"},
    )
    assert _condition(statement, "ec2:InstanceType") == (
        ["StringEquals"],
        {"t3.small"},
    )


def test_frontend_cloudwatch_delivery_source_delete_uses_source_arn():
    policy = _load_policy("terraform_apply_cloudwatch_delivery")
    statement = _statement(
        policy,
        "DeleteTaggedFrontendCloudWatchDeliverySource",
    )

    assert _flatten(statement["effect"]) == ["Allow"]
    assert _flatten(statement["actions"]) == ["logs:DeleteDeliverySource"]
    assert _flatten(statement["resources"]) == [
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs"
    ]
    assert _condition(statement, "aws:ResourceTag/Project") == (
        ["StringEquals"],
        {"AWS-Secure-Infrastructure"},
    )
    assert _condition(statement, "aws:ResourceTag/Environment") == (
        ["StringEquals"],
        {"dev"},
    )
    assert _condition(statement, "aws:ResourceTag/ManagedBy") == (
        ["StringEquals"],
        {"Terraform"},
    )

    source = _statement(
        policy,
        "ManageTaggedFrontendCloudWatchDeliverySource",
    )
    assert _flatten(source["actions"]) == ["logs:PutDeliverySource"]


def test_tagging_frontend_cloudwatch_delivery_resources_requires_existing_ownership():
    policy = _load_policy("terraform_apply_cloudwatch_delivery")
    statement = _statement(policy, "TagFrontendCloudWatchDeliveryResources")

    for key, expected in (
        ("aws:ResourceTag/Project", {"AWS-Secure-Infrastructure"}),
        ("aws:ResourceTag/Environment", {"dev"}),
        ("aws:ResourceTag/ManagedBy", {"Terraform"}),
    ):
        assert _condition(statement, key) == (["StringEquals"], expected)

    assert _condition(statement, "aws:TagKeys") == (
        ["ForAllValues:StringEquals"],
        {"Name", "Project", "Environment", "ManagedBy"},
    )


def test_frontend_cloudwatch_delivery_resources_have_explicit_ownership_tags():
    source = Path(
        "terraform/environments/dev/workloads/frontend-hosting.tf"
    ).read_text()

    expected = {
        'resource "aws_cloudwatch_log_delivery_source" "frontend"': (
            'Name        = "cloudsec-frontend-access-logs"',
        ),
        'resource "aws_cloudwatch_log_delivery_destination" "frontend"': (
            'Name        = "cloudsec-frontend-access-logs-s3"',
        ),
        'resource "aws_cloudwatch_log_delivery" "frontend"': (
            'Name        = "cloudsec-frontend-access-delivery"',
        ),
    }

    for resource, name_line in expected.items():
        start = source.find(resource)
        assert start >= 0, f"Missing resource: {resource}"
        next_resource = source.find("\nresource ", start + len(resource))
        block = source[start:] if next_resource < 0 else source[start:next_resource]
        assert name_line[0] in block
        assert 'Project     = "AWS-Secure-Infrastructure"' in block
        assert 'Environment = "dev"' in block
        assert 'ManagedBy   = "Terraform"' in block


def test_terraform_plan_boundary_denies_state_object_writes_only():
    policy = _load_policy("terraform_plan_boundary")
    statement = _statement(policy, "DenyTerraformStateObjectWrites")

    assert _flatten(statement["effect"]) == ["Deny"]
    assert set(_flatten(statement["actions"])) == {
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:DeleteObjectVersion",
    }
    assert _flatten(statement["resources"]) == ["${local.terraform_state_object_arns}"]

    lock_policy = _load_policy("terraform_plan_state")
    lock_statement = _statement(lock_policy, "AllowLockfileOperations")

    assert _flatten(lock_statement["effect"]) == ["Allow"]
    assert set(_flatten(lock_statement["actions"])) == {
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
    }
    assert _flatten(lock_statement["resources"]) == [
        "${local.terraform_state_lockfile_arns}"
    ]


def _condition_map(statement):
    result = {}
    for condition in statement.get("condition", []):
        variable = _flatten(condition.get("variable", []))[0]
        operator = _flatten(condition.get("test", []))[0]
        values = set(_flatten(condition.get("values", [])))
        result[variable] = (operator, values)
    return result


def test_project_security_group_creation_allows_only_declared_groups():
    statement = _statement(
        _load_policy("terraform_apply_ec2"),
        "CreateTaggedProjectSecurityGroups",
    )
    conditions = _condition_map(statement)

    assert _flatten(statement.get("actions", [])) == ["ec2:CreateSecurityGroup"]
    assert _flatten(statement.get("resources", [])) == [
        "arn:aws:ec2:ap-south-1:117088935455:security-group/*"
    ]
    assert conditions["aws:RequestTag/Project"] == (
        "StringEquals",
        {"AWS-Secure-Infrastructure"},
    )
    assert conditions["aws:RequestTag/Environment"] == ("StringEquals", {"dev"})
    assert conditions["aws:RequestTag/Name"] == (
        "StringEquals",
        {
            "cloudsec-alb-sg",
            "cloudsec-app-sg",
            "cloudsec-api-vpc-link-sg",
            "cloudsec-ecs-tasks-sg",
            "cloudsec-ssm-endpoints-sg",
            "cloudsec-ecr-endpoints-sg",
            "cloudsec-ecs-endpoints-sg",
        },
    )
    assert conditions["aws:TagKeys"] == (
        "ForAllValues:StringEquals",
        {"Name", "Environment", "Project"},
    )


def test_vpc_endpoint_creation_allows_only_declared_project_endpoints():
    statement = _statement(
        _load_policy("terraform_apply_ec2"),
        "CreateTaggedProjectVpcEndpoints",
    )
    conditions = _condition_map(statement)

    assert _flatten(statement.get("actions", [])) == ["ec2:CreateVpcEndpoint"]
    assert _flatten(statement.get("resources", [])) == [
        "arn:aws:ec2:ap-south-1:117088935455:vpc-endpoint/*"
    ]
    assert conditions["aws:RequestTag/Project"] == (
        "StringEquals",
        {"AWS-Secure-Infrastructure"},
    )
    assert conditions["aws:RequestTag/Environment"] == ("StringEquals", {"dev"})
    assert conditions["aws:RequestTag/Name"] == (
        "StringEquals",
        {
            "cloudsec-ssm-endpoint",
            "cloudsec-ssmmessages-endpoint",
            "cloudsec-s3-endpoint",
            "cloudsec-dynamodb-endpoint",
            "cloudsec-ecr-api-endpoint",
            "cloudsec-ecr-dkr-endpoint",
            "cloudsec-ecs-endpoint",
            "cloudsec-ecs-agent-endpoint",
            "cloudsec-ecs-telemetry-endpoint",
            "cloudsec-cloudwatch-logs-endpoint",
            "cloudsec-secretsmanager-endpoint",
        },
    )
    assert conditions["aws:TagKeys"] == (
        "ForAllValues:StringEquals",
        {"Name", "Environment", "Project"},
    )
    assert conditions["ec2:VpceServiceName"] == (
        "StringEquals",
        {
            "com.amazonaws.ap-south-1.ssm",
            "com.amazonaws.ap-south-1.ssmmessages",
            "com.amazonaws.ap-south-1.s3",
            "com.amazonaws.ap-south-1.dynamodb",
            "com.amazonaws.ap-south-1.ecr.api",
            "com.amazonaws.ap-south-1.ecr.dkr",
            "com.amazonaws.ap-south-1.ecs",
            "com.amazonaws.ap-south-1.ecs-agent",
            "com.amazonaws.ap-south-1.ecs-telemetry",
            "com.amazonaws.ap-south-1.logs",
            "com.amazonaws.ap-south-1.secretsmanager",
        },
    )


def test_ecs_security_group_rules_require_project_ownership_tags():
    import hcl2

    foundation = (
        Path(__file__).resolve().parents[2]
        / "terraform"
        / "environments"
        / "dev"
        / "foundation"
    )

    def load(path):
        with path.open() as stream:
            return hcl2.load(stream)

    def find_resource(config, resource_type, resource_name):
        matches = [
            body
            for block in config.get("resource", [])
            for name, instances in block.items()
            if name == resource_type
            for label, body in instances.items()
            if label == resource_name
        ]
        assert len(matches) == 1, (
            f"Expected exactly one {resource_type}.{resource_name}"
        )
        return matches[0]

    endpoint_config = load(foundation / "ecs-vpc-endpoints.tf")
    security_group_config = load(foundation / "security-groups.tf")

    expected_tags = {
        "Project": "AWS-Secure-Infrastructure",
        "Environment": "dev",
    }

    endpoint_sg = find_resource(endpoint_config, "aws_security_group", "ecs_endpoints")
    app_sg = find_resource(security_group_config, "aws_security_group", "app")

    for name, group in (("ecs_endpoints", endpoint_sg), ("app", app_sg)):
        tags = group.get("tags", [])
        expected_group_tags = {
            **expected_tags,
            "Name": group["tags"][0]["Name"],
        }
        assert tags == [expected_group_tags], (
            f"aws_security_group.{name} must have exact ownership tags"
        )

    assert endpoint_sg.get("egress") == [[]]

    ingress = find_resource(
        endpoint_config,
        "aws_vpc_security_group_ingress_rule",
        "ecs_endpoints_from_hosts",
    )
    egress = find_resource(
        endpoint_config,
        "aws_vpc_security_group_egress_rule",
        "app_to_ecs_endpoints",
    )

    assert ingress["security_group_id"] == ["${aws_security_group.ecs_endpoints.id}"]
    assert ingress["referenced_security_group_id"] == ["${aws_security_group.app.id}"]
    assert ingress["from_port"] == [443]
    assert ingress["to_port"] == [443]
    assert ingress["ip_protocol"] == ["tcp"]

    assert egress["security_group_id"] == ["${aws_security_group.app.id}"]
    assert egress["referenced_security_group_id"] == [
        "${aws_security_group.ecs_endpoints.id}"
    ]
    assert egress["from_port"] == [443]
    assert egress["to_port"] == [443]
    assert egress["ip_protocol"] == ["tcp"]


def test_frontend_cloudwatch_delivery_creation_is_scoped_and_tagged():
    policy = _load_policy("terraform_apply_cloudwatch_delivery")

    delivery = _statement(policy, "CreateTaggedFrontendCloudWatchDelivery")
    assert _flatten(delivery["actions"]) == ["logs:CreateDelivery"]
    assert _flatten(delivery["resources"]) == [
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:*"
    ]

    for key, expected in (
        ("aws:RequestTag/Project", {"AWS-Secure-Infrastructure"}),
        ("aws:RequestTag/Environment", {"dev"}),
        ("aws:RequestTag/ManagedBy", {"Terraform"}),
        ("aws:TagKeys", {"Name", "Project", "Environment", "ManagedBy"}),
    ):
        operator = (
            ["ForAllValues:StringEquals"] if key == "aws:TagKeys" else ["StringEquals"]
        )
        assert _condition(delivery, key) == (operator, expected)

    source = _statement(policy, "CreateOrUpdateTaggedFrontendCloudWatchDeliverySource")
    assert _flatten(source["actions"]) == ["logs:PutDeliverySource"]
    assert _flatten(source["resources"]) == [
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs"
    ]

    for key, expected in (
        ("aws:RequestTag/Project", {"AWS-Secure-Infrastructure"}),
        ("aws:RequestTag/Environment", {"dev"}),
        ("aws:RequestTag/ManagedBy", {"Terraform"}),
        ("aws:TagKeys", {"Name", "Project", "Environment", "ManagedBy"}),
    ):
        operator = (
            ["ForAllValues:StringEquals"] if key == "aws:TagKeys" else ["StringEquals"]
        )
        assert _condition(source, key) == (operator, expected)

    assert _condition(source, "logs:LogGeneratingResourceArns") == (
        ["ForAllValues:ArnLike"],
        {
            "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/*"
        },
    )

    destination = _statement(
        policy, "CreateOrUpdateTaggedFrontendCloudWatchDeliveryDestination"
    )
    assert _flatten(destination["actions"]) == ["logs:PutDeliveryDestination"]
    assert _flatten(destination["resources"]) == [
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3"
    ]

    for key, expected in (
        ("aws:RequestTag/Project", {"AWS-Secure-Infrastructure"}),
        ("aws:RequestTag/Environment", {"dev"}),
        ("aws:RequestTag/ManagedBy", {"Terraform"}),
        ("aws:TagKeys", {"Name", "Project", "Environment", "ManagedBy"}),
    ):
        operator = (
            ["ForAllValues:StringEquals"] if key == "aws:TagKeys" else ["StringEquals"]
        )
        assert _condition(destination, key) == (operator, expected)

    assert _condition(destination, "logs:DeliveryDestinationResourceArn") == (
        ["ArnLike"],
        {
            "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*"
        },
    )

    endpoints = _statement(policy, "UseTaggedFrontendCloudWatchDeliveryEndpoints")
    assert _flatten(endpoints["actions"]) == ["logs:CreateDelivery"]
    assert set(_flatten(endpoints["resources"])) == {
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
    }

    for key, expected in (
        ("aws:ResourceTag/Project", {"AWS-Secure-Infrastructure"}),
        ("aws:ResourceTag/Environment", {"dev"}),
        ("aws:ResourceTag/ManagedBy", {"Terraform"}),
    ):
        assert _condition(endpoints, key) == (["StringEquals"], expected)


def test_frontend_cloudwatch_delivery_plan_permissions_are_resource_scoped():
    policy = _load_policy("terraform_plan_cloudwatch_delivery")

    expected = {
        "ReadFrontendCloudWatchLogDelivery": (
            "logs:GetDelivery",
            "delivery:*",
        ),
        "ReadFrontendCloudWatchLogDeliverySource": (
            "logs:GetDeliverySource",
            "delivery-source:cloudsec-frontend-access-logs",
        ),
        "ReadFrontendCloudWatchLogDeliveryDestination": (
            "logs:GetDeliveryDestination",
            "delivery-destination:cloudsec-frontend-access-logs-s3",
        ),
    }

    for sid, (action, resource_suffix) in expected.items():
        statement = _statement(policy, sid)
        assert _flatten(statement["effect"]) == ["Allow"]
        assert _flatten(statement["actions"]) == [action]
        resources = _flatten(statement["resources"])
        assert len(resources) == 1
        assert resources[0].endswith(resource_suffix)
        assert ":logs:us-east-1:" in resources[0]
        assert "${data.aws_caller_identity.current.account_id}" in resources[0]


def test_apply_managed_policy_split_preserves_all_original_statements():
    with MANAGED_POLICY_FILE.open() as stream:
        config = hcl2.load(stream)

    generated = {}
    for block in config.get("data", []):
        generated.update(block.get("aws_iam_policy_document", {}))

    generated_apply = {
        name: doc
        for name, doc in generated.items()
        if name.startswith("terraform_apply_managed_")
    }

    assert len(generated_apply) == 21

    statements = [
        statement
        for document in generated_apply.values()
        for statement in document.get("statement", [])
    ]
    assert len(statements) == 174

    sids = [
        sid for statement in statements for sid in _flatten(statement.get("sid", []))
    ]
    assert len(sids) == 174
    assert len(set(sids)) == 174


def test_general_apply_boundary_policy_version_permissions_are_scoped():
    with MANAGED_POLICY_FILE.open() as stream:
        config = hcl2.load(stream)

    documents = {}
    for block in config.get("data", []):
        documents.update(block.get("aws_iam_policy_document", {}))

    policy = documents["terraform_apply_managed_boundary_policy_versions"]
    statement = _statement(
        policy,
        "ManageApprovedBoundaryPolicyVersionsForGeneralApply",
    )

    assert _flatten(statement["effect"]) == ["Allow"]
    assert set(_flatten(statement["actions"])) == {
        "iam:CreatePolicyVersion",
        "iam:DeletePolicyVersion",
        "iam:GetPolicy",
        "iam:GetPolicyVersion",
        "iam:ListPolicyVersions",
        "iam:SetDefaultPolicyVersion",
    }
    assert _flatten(statement["resources"]) == [
        "${local.terraform_apply_iam_boundary_policy_arns}"
    ]
    assert "iam:DeletePolicy" not in _flatten(statement["actions"])


def test_apply_managed_policy_resources_reference_matching_documents():
    import hcl2

    generated_file = (
        POLICY_FILE.parent / "terraform-execution-apply-managed-policies.tf"
    )

    with generated_file.open() as stream:
        config = hcl2.load(stream)

    documents = {}
    for block in config.get("data", []):
        documents.update(block.get("aws_iam_policy_document", {}))

    policies = {}
    for block in config.get("resource", []):
        policies.update(block.get("aws_iam_policy", {}))

    expected_documents = {
        name for name in documents if name.startswith("terraform_apply_managed_")
    }
    assert len(expected_documents) == 21

    expected_static_policies = expected_documents - {
        "terraform_apply_managed_iam_governance"
    }
    actual_static_policies = {
        name for name in policies if name.startswith("terraform_apply_managed_")
    }

    assert actual_static_policies == expected_static_policies

    for name in sorted(expected_static_policies):
        assert policies[name].get("policy") == [
            f"${{data.aws_iam_policy_document.{name}.json}}"
        ], f"Managed policy {name} references the wrong policy document."

    shard = policies["terraform_apply_iam_governance_shard"]
    assert shard.get("for_each") == ["${local.terraform_apply_iam_governance_shards}"]
    assert shard.get("policy") == ["${each.value}"]
    assert shard.get("name") == ["CloudSec-TF-Apply-IAMGov-${each.key}"]


def test_apply_managed_policy_attachments_target_correct_role_and_policy():
    import hcl2

    generated_file = (
        POLICY_FILE.parent / "terraform-execution-apply-managed-policies.tf"
    )

    with generated_file.open() as stream:
        config = hcl2.load(stream)

    policies = {}
    attachments = {}

    for block in config.get("resource", []):
        policies.update(block.get("aws_iam_policy", {}))
        attachments.update(block.get("aws_iam_role_policy_attachment", {}))

    expected_names = {
        name for name in policies if name.startswith("terraform_apply_managed_")
    }

    assert len(expected_names) == 20
    assert set(attachments) == expected_names

    for name in sorted(expected_names):
        attachment = attachments[name]

        assert attachment.get("role") == ["${aws_iam_role.terraform_apply.name}"], (
            f"Attachment {name} targets the wrong IAM role."
        )

        assert attachment.get("policy_arn") == [f"${{aws_iam_policy.{name}.arn}}"], (
            f"Attachment {name} references the wrong managed policy."
        )

    role_file = POLICY_FILE.parent / "terraform-execution-iam.tf"
    with role_file.open() as stream:
        role_config = hcl2.load(stream)

    role_attachments = {}
    for block in role_config.get("resource", []):
        role_attachments.update(block.get("aws_iam_role_policy_attachment", {}))

    governance_attachment = role_attachments["terraform_iam_governance_apply_shards"]

    assert governance_attachment.get("for_each") == [
        "${aws_iam_policy.terraform_apply_iam_governance_shard}"
    ]
    assert governance_attachment.get("role") == [
        "${aws_iam_role.terraform_iam_governance_apply.name}"
    ]
    assert governance_attachment.get("policy_arn") == ["${each.value.arn}"]


def test_apply_iam_governance_policy_scopes_role_boundaries_and_resources():
    source = MANAGED_POLICY_FILE.read_text()

    assert "terraform_apply_managed_iam_governance" in source
    assert "for_each = local.terraform_apply_iam_role_boundaries" in source
    assert 'variable = "iam:PermissionsBoundary"' in source
    assert 'variable = "aws:RequestTag/Project"' in source
    assert 'variable = "aws:RequestTag/Environment"' in source
    assert "iam:DeleteRolePermissionsBoundary" not in source

    # Executor identities and their boundaries must never enter the
    # governance role/boundary allowlists.
    allowlist_start = source.index("locals {\n  terraform_apply_iam_role_boundaries")
    allowlist_end = source.index(
        'data "aws_iam_policy_document" "terraform_apply_managed_iam_governance"'
    )
    allowlist_source = source[allowlist_start:allowlist_end]

    for protected in (
        "CloudSec-Terraform-Plan",
        "CloudSec-Terraform-Apply",
        "CloudSec-Terraform-Plan-Boundary",
        "CloudSec-Terraform-Apply-Boundary",
    ):
        assert protected not in allowlist_source

    # CloudTrail role lifecycle is protected by the existing explicit Deny.
    assert (
        '"CloudTrailCloudWatchLogsRole"'
        not in source[
            source.index("terraform_apply_iam_role_boundaries") : source.index(
                'data "aws_iam_policy_document" "terraform_apply_managed_iam_governance"'
            )
        ]
    )


def test_apply_iam_governance_policy_restricts_mutation_surface():
    from pathlib import Path

    policy_path = (
        Path(__file__).resolve().parents[2]
        / "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
    )
    source = policy_path.read_text(encoding="utf-8")
    declaration = (
        'data "aws_iam_policy_document" "terraform_apply_managed_iam_governance"'
    )
    start = source.find(declaration)
    assert start >= 0
    opening = source.find("{", start)
    depth = 0
    in_string = False
    escaped = False
    end = None

    for index in range(opening, len(source)):
        char = source[index]
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            continue
        if char == '"':
            in_string = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                end = index + 1
                break

    assert end is not None
    block = source[start:end]

    for forbidden_action in (
        "iam:UpdateAssumeRolePolicy",
        "iam:UntagRole",
        "iam:UntagPolicy",
        "iam:UntagInstanceProfile",
        "iam:DeleteRolePermissionsBoundary",
    ):
        assert forbidden_action not in block

    assert 'actions   = ["iam:CreatePolicy"]' in block
    assert 'actions   = ["iam:TagPolicy"]' in block
    assert 'actions   = ["iam:TagRole"]' in block
    assert 'actions   = ["iam:CreateInstanceProfile"]' in block
    assert 'variable = "iam:Role"' not in block
    assert 'variable = "aws:ResourceTag/Name"' in block
    assert 'actions   = ["iam:AddRoleToInstanceProfile"]' in block
    assert 'actions   = ["iam:RemoveRoleFromInstanceProfile"]' in block
    assert "instance-profile/cloudsec-ec2-ssm-profile" in block

    pass_role_start = source.index(
        'data "aws_iam_policy_document" "terraform_apply_managed_pass_role"'
    )
    pass_role_end = source.index(
        'data "aws_iam_policy_document" "terraform_apply_managed_apigateway_part_1"',
        pass_role_start,
    )
    pass_role_block = source[pass_role_start:pass_role_end]
    assert "role/cloudsec-ec2-ssm-role" in pass_role_block
    assert 'variable = "iam:PassedToService"' in pass_role_block
    assert '"ec2.amazonaws.com"' in pass_role_block

    assert "local.terraform_apply_iam_boundary_policy_arns" in block
    assert "local.terraform_apply_iam_role_arns" in block
    assert "local.terraform_apply_iam_role_boundaries" in block
    assert 'statement.key == "cloudsec-tenant-admin-provisioner"' in block
    assert '["Name", "Environment", "Project"]' in block
    assert '["Name", "Environment", "Project", "Purpose"]' in block
    assert 'variable = "aws:RequestTag/Purpose"' in block
    assert 'values   = ["TenantAdminBootstrap"]' in block
    assert 'test     = "StringEqualsIfExists"' in block


def test_iam_governance_plan_role_is_read_only_and_separate():
    source = Path("terraform/bootstrap/terraform-execution-iam.tf").read_text()

    assert (
        'resource "aws_iam_role_policy" "terraform_iam_governance_plan_iam_read"'
        in source
    )

    start = source.index(
        'resource "aws_iam_role_policy" "terraform_iam_governance_plan_iam_read"'
    )
    end = source.index(
        "\nresource ",
        start + 1,
    )
    policy = source[start:end]

    expected_actions = {
        "iam:GetRole",
        "iam:ListRolePolicies",
        "iam:GetRolePolicy",
        "iam:ListAttachedRolePolicies",
        "iam:ListRoleTags",
        "iam:ListInstanceProfilesForRole",
        "iam:GetInstanceProfile",
    }
    for action in expected_actions:
        assert f'"{action}"' in policy

    for forbidden in (
        "iam:Create",
        "iam:Put",
        "iam:Delete",
        "iam:Attach",
        "iam:Detach",
        "iam:Update",
        "iam:Tag",
        "iam:Untag",
    ):
        assert forbidden not in policy

    assert "role = aws_iam_role.terraform_iam_governance_plan.id" in policy

    assert "local.terraform_apply_iam_role_arns" in policy
    assert ":role/CloudTrailCloudWatchLogsRole" in policy
    assert ":instance-profile/cloudsec-ec2-ssm-profile" in policy

    for forbidden_scope in (
        ":role/CloudSec-*",
        ":role/cloudsec-*",
        ":instance-profile/CloudSec-*",
        ":instance-profile/cloudsec-*",
    ):
        assert forbidden_scope not in policy

    assert (
        'resource "aws_iam_role_policy_attachment" "terraform_iam_governance_apply_shards"'
        in source
    )
    assert "role       = aws_iam_role.terraform_iam_governance_apply.name" in source


def test_iam_governance_sharding_respects_policy_and_attachment_limits():
    source = Path(
        "terraform/bootstrap/terraform-execution-apply-managed-policies.tf"
    ).read_text()

    assert (
        "chunklist(local.terraform_apply_iam_governance_fixed_statements, 2)" in source
    )
    assert (
        "chunklist(local.terraform_apply_iam_governance_role_statement_bundles, 3)"
        in source
    )

    assert "for prefix in [" in source
    assert '"CreateApprovedRole"' in source
    assert '"SetMatchingBoundary"' in source
    assert '"TagApprovedRole"' in source

    assert "length(each.value) <= 6144" in source
    assert "length(local.terraform_apply_iam_governance_shards) + 1 <= 20" in source

    assert "terraform_apply_iam_governance_statements = jsondecode(" in source
    assert "Statement = flatten([for bundle in bundles : jsondecode(bundle)])" in source


def test_executor_boundaries_protect_cloudtrail_boundary_and_governance_controls():
    with POLICY_FILE.open() as stream:
        config = hcl2.load(stream)

    matching_statements = []

    for block in config.get("data", []):
        for document in block.get("aws_iam_policy_document", {}).values():
            for statement in document.get("statement", []):
                if _flatten(statement.get("sid", [])) == [
                    "DenyChangesToExecutorControls"
                ]:
                    matching_statements.append(statement)

    assert len(matching_statements) == 2

    required_resources = {
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-CloudTrailCloudWatchLogsRole",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Plan",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-Apply",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Plan",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-Terraform-IAMGov-Apply",
    }

    required_actions = {
        "iam:Create*",
        "iam:Update*",
        "iam:Delete*",
        "iam:Put*",
        "iam:Attach*",
        "iam:Detach*",
        "iam:Set*",
        "iam:Tag*",
        "iam:Untag*",
    }

    for statement in matching_statements:
        assert _flatten(statement.get("effect", [])) == ["Deny"]
        assert required_actions.issubset(set(_flatten(statement.get("actions", []))))

        resources = set(_flatten(statement.get("resources", [])))
        assert required_resources.issubset(resources)
        assert any(
            "policy/CloudSec-TF-Apply-IAMGov-*" in resource for resource in resources
        )


IAM_EXECUTION_FILE = POLICY_FILE.parent / "terraform-execution-iam.tf"


def _load_iam_execution_documents():
    with IAM_EXECUTION_FILE.open() as stream:
        config = hcl2.load(stream)

    documents = {}
    for block in config.get("data", []):
        documents.update(block.get("aws_iam_policy_document", {}))

    return documents


def _governance_state_policy_statement(documents, policy_name, sid):
    assert policy_name in documents, (
        f"Production IAM policy document missing: {policy_name}"
    )

    return _statement(documents[policy_name], sid)


def test_iam_governance_state_policies_are_least_privilege():
    documents = _load_iam_execution_documents()

    plan_name = "terraform_iam_governance_plan_state"
    apply_name = "terraform_iam_governance_apply_state"

    assert plan_name in documents
    assert apply_name in documents

    plan = documents[plan_name]
    apply = documents[apply_name]

    plan_statements = plan.get("statement", [])
    apply_statements = apply.get("statement", [])

    assert len(plan_statements) == 6
    assert len(apply_statements) == 9

    expected_upstream_roots = {
        "foundation",
        "boundary_administration",
        "oidc_administration",
    }

    iam_source = IAM_EXECUTION_FILE.read_text()

    assert "terraform_iam_governance_upstream_roots = [" in iam_source
    for root in expected_upstream_roots:
        assert f'"{root}"' in iam_source

    assert "terraform_iam_governance_upstream_attestation_roots = [" in iam_source
    for root in (
        "foundation",
        "boundary-administration",
        "oidc-administration",
    ):
        assert f'"{root}"' in iam_source

    assert (
        "terraform_iam_governance_upstream_attestation_listing_prefixes = ["
        in iam_source
    )
    assert "terraform_iam_governance_own_attestation_listing_prefixes = [" in iam_source

    assert '["iam_governance"]' in iam_source
    assert "local.terraform_iam_governance_upstream_roots" in iam_source
    assert "local.terraform_iam_governance_state_keys" in iam_source
    assert "local.terraform_iam_governance_state_lockfile_arns" in iam_source
    assert (
        "local.terraform_iam_governance_upstream_attestation_object_arns" in iam_source
    )
    assert "local.terraform_iam_governance_own_attestation_object_arns" in iam_source

    for policy in (plan, apply):
        for statement in policy.get("statement", []):
            assert _flatten(statement.get("effect", [])) == ["Allow"]

            resources = _flatten(statement.get("resources", []))
            assert resources
            assert "*" not in resources

        location = _statement(policy, "AllowStateBucketLocation")

        assert _flatten(location["actions"]) == ["s3:GetBucketLocation"]
        assert _flatten(location["resources"]) == [
            "${aws_s3_bucket.terraform_state.arn}"
        ]
        assert not location.get("condition")

        listing = _statement(policy, "AllowScopedStateBucketListing")

        assert _flatten(listing["actions"]) == ["s3:ListBucket"]
        assert _flatten(listing["resources"]) == [
            "${aws_s3_bucket.terraform_state.arn}"
        ]
        assert _condition(listing, "s3:prefix") == (
            ["StringLike"],
            {"${local.terraform_iam_governance_state_listing_prefixes}"},
        )

        state_read = _statement(
            policy,
            "AllowUpstreamAndGovernanceStateRead",
        )

        assert _flatten(state_read["actions"]) == ["s3:GetObject"]
        assert _flatten(state_read["resources"]) == [
            "${local.terraform_iam_governance_state_object_arns}"
        ]

        lockfile = _statement(
            policy,
            "AllowGovernanceLockfileOperations",
        )

        assert set(_flatten(lockfile["actions"])) == {
            "s3:GetObject",
            "s3:PutObject",
            "s3:DeleteObject",
        }
        assert _flatten(lockfile["resources"]) == [
            "${local.terraform_iam_governance_state_lockfile_arns}"
        ]

        upstream_attestations = _statement(
            policy,
            "AllowUpstreamDeploymentAttestationRead",
        )

        assert _flatten(upstream_attestations["actions"]) == ["s3:GetObject"]
        assert _flatten(upstream_attestations["resources"]) == [
            "${local.terraform_iam_governance_upstream_attestation_object_arns}"
        ]

        attestation_listing = _statement(
            policy,
            "AllowUpstreamAttestationPrefixListing",
        )

        assert _flatten(attestation_listing["actions"]) == ["s3:ListBucket"]
        assert _flatten(attestation_listing["resources"]) == [
            "${aws_s3_bucket.terraform_state.arn}"
        ]

        expected_attestation_prefixes = (
            {
                "${concat(local.terraform_iam_governance_upstream_attestation_listing_prefixes,local.terraform_iam_governance_own_attestation_listing_prefixes)}"
            }
            if policy is apply
            else {
                "${local.terraform_iam_governance_upstream_attestation_listing_prefixes}"
            }
        )

        assert _condition(attestation_listing, "s3:prefix") == (
            ["StringLike"],
            expected_attestation_prefixes,
        )

        assert "s3:GetObjectVersion" not in _flatten(
            [statement.get("actions", []) for statement in policy.get("statement", [])]
        )

    plan_sids = {
        sid
        for statement in plan_statements
        for sid in _flatten(statement.get("sid", []))
    }

    assert "AllowGovernanceStateWrite" not in plan_sids
    assert "AllowGovernanceDeploymentAttestationRead" not in plan_sids
    assert "AllowCreateGovernanceDeploymentAttestation" not in plan_sids

    plan_lockfile = _governance_state_policy_statement(
        documents,
        plan_name,
        "AllowGovernanceLockfileOperations",
    )
    assert set(_flatten(plan_lockfile["actions"])) == {
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
    }

    apply_state_write = _governance_state_policy_statement(
        documents,
        apply_name,
        "AllowGovernanceStateWrite",
    )

    assert _flatten(apply_state_write["effect"]) == ["Allow"]
    assert _flatten(apply_state_write["actions"]) == ["s3:PutObject"]
    assert _flatten(apply_state_write["resources"]) == [
        "${aws_s3_bucket.terraform_state.arn}/${local.terraform_state_keys.iam_governance}"
    ]

    own_attestation_read = _governance_state_policy_statement(
        documents,
        apply_name,
        "AllowGovernanceDeploymentAttestationRead",
    )

    assert _flatten(own_attestation_read["actions"]) == ["s3:GetObject"]
    assert _flatten(own_attestation_read["resources"]) == [
        "${local.terraform_iam_governance_own_attestation_object_arns}"
    ]

    own_attestation_create = _governance_state_policy_statement(
        documents,
        apply_name,
        "AllowCreateGovernanceDeploymentAttestation",
    )

    assert _flatten(own_attestation_create["effect"]) == ["Allow"]
    assert _flatten(own_attestation_create["actions"]) == ["s3:PutObject"]
    assert _flatten(own_attestation_create["resources"]) == [
        "${local.terraform_iam_governance_own_attestation_object_arns}"
    ]
    assert _condition(own_attestation_create, "s3:if-none-match") == (
        ["StringEquals"],
        {"*"},
    )

    apply_actions = {
        action
        for statement in apply_statements
        for action in _flatten(statement.get("actions", []))
    }

    assert "s3:DeleteObject" in apply_actions
    assert "s3:PutObject" in apply_actions

    assert IAM_EXECUTION_FILE.exists()


def test_iam_governance_state_locals_exclude_unrelated_roots_and_lockfiles():
    iam_source = IAM_EXECUTION_FILE.read_text()

    assert (
        "for root in concat(\n"
        "      local.terraform_iam_governance_upstream_roots,\n"
        '      ["iam_governance"]\n'
        "    ) : local.terraform_state_keys[root]"
    ) in iam_source

    assert ('["${local.terraform_state_keys.iam_governance}.tflock"]') in iam_source

    assert (
        '"${aws_s3_bucket.terraform_state.arn}/${local.terraform_state_keys.iam_governance}.tflock"'
    ) in iam_source

    assert (
        '"${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/${root}/*"'
    ) in iam_source

    assert (
        '"${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/iam-governance/*"'
    ) in iam_source

    assert (
        "terraform_state_lockfile_arns"
        not in iam_source[
            iam_source.index(
                'data "aws_iam_policy_document" "terraform_iam_governance_plan_state"'
            ) : iam_source.index(
                'resource "aws_iam_role_policy" "terraform_iam_governance_plan_state"'
            )
        ]
    )


def test_pass_approved_ec2_ssm_role_to_ec2_is_strictly_scoped():
    policy = _load_policy("terraform_apply_iam_governance")
    statement = _statement(policy, "PassApprovedEC2SSMRoleToEC2")

    assert _flatten(statement["effect"]) == ["Allow"]
    assert _flatten(statement["actions"]) == ["iam:PassRole"]

    assert _flatten(statement["resources"]) == [
        "arn:${data.aws_partition.current.partition}:iam::"
        "${data.aws_caller_identity.current.account_id}:"
        "role/cloudsec-ec2-ssm-role"
    ]

    assert _condition(statement, "iam:PassedToService") == (
        ["StringEquals"],
        {"ec2.amazonaws.com"},
    )

    assert _condition(statement, "iam:AssociatedResourceArn") == (
        ["ArnLike"],
        {
            "arn:${data.aws_partition.current.partition}:ec2:*:"
            "${data.aws_caller_identity.current.account_id}:instance/*"
        },
    )


def test_executor_boundaries_protect_plan_iam_governance_assumption_policy():
    expected_resource = (
        "arn:${data.aws_partition.current.partition}:iam::"
        "${data.aws_caller_identity.current.account_id}:policy/"
        "CloudSec-Terraform-Plan-Assume-IAMGov"
    )

    for policy_name in (
        "terraform_plan_boundary",
        "terraform_apply_boundary",
    ):
        policy = _load_policy(policy_name)
        statement = _statement(
            policy,
            "DenyChangesToExecutorControls",
        )

        assert _flatten(statement["effect"]) == ["Deny"]
        assert expected_resource in _flatten(statement["resources"]), (
            f"{policy_name} does not protect the Plan IAM governance assumption policy."
        )


def test_apply_role_attestation_listing_is_prefix_scoped():
    policy = _load_policy("terraform_apply_state")
    statement = _statement(
        policy,
        "AllowDeploymentAttestationPrefixListing",
    )

    assert _flatten(statement["effect"]) == ["Allow"]
    assert _flatten(statement["actions"]) == ["s3:ListBucket"]
    assert _flatten(statement["resources"]) == ["${aws_s3_bucket.terraform_state.arn}"]
    assert _condition(statement, "s3:prefix") == (
        ["StringLike"],
        {"${local.terraform_deployment_attestation_listing_prefixes}"},
    )


def test_terraform_plan_iam_read_covers_workload_discovery():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadWorkloadPlanResources")

    expected_actions = {
        "ecs:DescribeCapacityProviders",
        "ecs:DescribeServices",
        "cloudfront:GetCachePolicy",
        "cloudfront:DescribeFunction",
        "cloudfront:GetFunction",
        "cloudfront:GetOriginAccessControl",
        "cloudfront:GetResponseHeadersPolicy",
        "logs:ListTagsForResource",
        "lambda:GetCodeSigningConfig",
        "lambda:ListTags",
        "wafv2:GetWebACL",
        "wafv2:GetLoggingConfiguration",
        "wafv2:ListTagsForResource",
        "cloudfront:ListTagsForResource",
        "cloudfront:GetDistribution",
    }

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert set(_flatten(statement.get("actions", []))) == expected_actions

    expected_resources = {
        "arn:${data.aws_partition.current.partition}:ecs:ap-south-1:${data.aws_caller_identity.current.account_id}:capacity-provider/cloudsec-application-capacity-provider",
        "arn:${data.aws_partition.current.partition}:ecs:ap-south-1:${data.aws_caller_identity.current.account_id}:service/cloudsec-application-cluster/cloudsec-document-api",
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-source:cloudsec-frontend-access-logs",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:cache-policy/b6ae973f-bd06-4750-a451-55ece662f93c",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:cache-policy/699e5bad-5456-477f-87ff-1f421b781ac9",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:function/cloudsec-frontend-spa-routing",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:origin-access-control/E2VPFHV42Q30F1",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:response-headers-policy/bff1d444-e2cf-48f5-8dbf-48b9b0b014a4",
        "arn:${data.aws_partition.current.partition}:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/E3EWYZ1JT8GJ6E",
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery-destination:cloudsec-frontend-access-logs-s3",
        "arn:${data.aws_partition.current.partition}:logs:us-east-1:${data.aws_caller_identity.current.account_id}:delivery:g9AputmmFuAgB0vM",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:code-signing-config:csc-04e8011d01e3390ea",
        "arn:${data.aws_partition.current.partition}:wafv2:ap-south-1:${data.aws_caller_identity.current.account_id}:regional/webacl/cloudsec-application-waf/c5d47bb6-7edc-420a-8482-1dced4123d44",
    }

    assert set(_flatten(statement.get("resources", []))) == expected_resources

    forbidden_prefixes = (
        "ecs:Create",
        "ecs:Update",
        "ecs:Delete",
        "cloudfront:Create",
        "cloudfront:Update",
        "cloudfront:Delete",
        "logs:Create",
        "logs:Put",
        "logs:Delete",
        "lambda:Create",
        "lambda:Update",
        "lambda:Delete",
        "wafv2:Create",
        "wafv2:Update",
        "wafv2:Delete",
    )
    for action in _flatten(statement.get("actions", [])):
        assert not action.startswith(forbidden_prefixes)


def test_terraform_plan_iam_read_can_resolve_api_gateway_waf_association():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadApiGatewayWafAssociation")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert set(_flatten(statement.get("actions", []))) == {
        "wafv2:GetWebACLForResource",
        "wafv2:GetWebACL",
    }
    assert set(_flatten(statement.get("resources", []))) == {
        "arn:${data.aws_partition.current.partition}:wafv2:ap-south-1:${data.aws_caller_identity.current.account_id}:regional/webacl/*/*",
    }


def test_terraform_plan_iam_read_can_inspect_workload_lambda_functions():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadWorkloadLambdaFunctions")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert set(_flatten(statement.get("actions", []))) == {
        "lambda:GetFunction",
        "lambda:GetFunctionCodeSigningConfig",
        "lambda:ListVersionsByFunction",
    }
    assert set(_flatten(statement.get("resources", []))) == {
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync",
    }


def test_terraform_plan_iam_read_can_inspect_workload_lambda_event_invoke_configs():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadWorkloadLambdaEventInvokeConfigs")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert _flatten(statement.get("actions", [])) == [
        "lambda:GetFunctionEventInvokeConfig"
    ]
    assert set(_flatten(statement.get("resources", []))) == {
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-cleanup",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-expiry",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-finalization",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-document-version-hygiene",
        "arn:${data.aws_partition.current.partition}:lambda:ap-south-1:${data.aws_caller_identity.current.account_id}:function:cloudsec-jwks-sync",
    }


def test_terraform_plan_iam_read_can_inspect_workload_eventbridge_schedules():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadWorkloadEventBridgeSchedules")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert _flatten(statement.get("actions", [])) == ["scheduler:GetSchedule"]
    assert set(_flatten(statement.get("resources", []))) == {
        "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-cleanup",
        "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-expiry",
        "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-finalization",
        "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-document-version-hygiene",
        "arn:${data.aws_partition.current.partition}:scheduler:ap-south-1:${data.aws_caller_identity.current.account_id}:schedule/default/cloudsec-jwks-sync",
    }


def test_terraform_plan_s3_can_read_signed_lambda_release_artifacts():
    policy = _load_policy("terraform_plan_s3")
    statement = _statement(policy, "ReadSignedLambdaReleaseArtifacts")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert set(_flatten(statement.get("actions", []))) == {
        "s3:GetObject",
        "s3:GetObjectVersion",
        "s3:GetObjectTagging",
        "s3:GetObjectVersionTagging",
    }
    assert _flatten(statement.get("resources", [])) == [
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*/signed/*"
    ]
    assert _condition(statement, "s3:ResourceAccount") == (
        ["StringEquals"],
        {"${data.aws_caller_identity.current.account_id}"},
    )


def test_terraform_plan_iam_read_can_inspect_frontend_deployment_role_policy():
    policy = _load_policy("terraform_plan_iam_read")
    statement = _statement(policy, "ReadFrontendDeploymentRolePolicy")

    assert _flatten(statement.get("effect", [])) == ["Allow"]
    assert _flatten(statement.get("actions", [])) == ["iam:GetRolePolicy"]
    assert _flatten(statement.get("resources", [])) == [
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/CloudSec-GitHubFrontendDeployRole"
    ]


def test_apply_ecs_policy_is_scoped_to_the_document_exchange_workload():
    policy = _load_policy("terraform_apply_ecs")

    register = _statement(policy, "RegisterCloudSecDocumentTaskDefinition")
    assert _flatten(register.get("actions", [])) == ["ecs:RegisterTaskDefinition"]
    assert any(
        resource.endswith(":task-definition/cloudsec-document-api:*")
        for resource in _flatten(register.get("resources", []))
    )

    tag = _statement(policy, "TagCloudSecDocumentTaskDefinitionOnRegistration")
    assert _flatten(tag.get("actions", [])) == ["ecs:TagResource"]
    assert any(
        resource.endswith(":task-definition/cloudsec-document-api:*")
        for resource in _flatten(tag.get("resources", []))
    )

    conditions = tag.get("condition", [])
    assert len(conditions) == 1
    assert _flatten(conditions[0].get("test", [])) == ["StringEquals"]
    assert _flatten(conditions[0].get("variable", [])) == ["ecs:CreateAction"]
    assert _flatten(conditions[0].get("values", [])) == ["RegisterTaskDefinition"]

    describe = _statement(policy, "DescribeTaskDefinitions")
    assert _flatten(describe.get("actions", [])) == ["ecs:DescribeTaskDefinition"]
    assert _flatten(describe.get("resources", [])) == ["*"]

    service = _statement(policy, "ManageCloudSecDocumentService")
    assert set(_flatten(service.get("actions", []))) == {
        "ecs:DescribeServices",
        "ecs:UpdateService",
    }
    assert all(
        "service/cloudsec-application-cluster/cloudsec-document-api" in resource
        for resource in _flatten(service.get("resources", []))
    )

    service_tags = _statement(policy, "TagCloudSecDocumentService")
    assert set(_flatten(service_tags.get("actions", []))) == {
        "ecs:TagResource",
        "ecs:UntagResource",
    }
    assert all(
        resource.endswith(":service/cloudsec-application-cluster/cloudsec-document-api")
        for resource in _flatten(service_tags.get("resources", []))
    )

    lambda_update = _statement(policy, "UpdateCloudSecWorkloadLambdaCode")
    assert _flatten(lambda_update.get("actions", [])) == [
        "lambda:GetFunction",
        "lambda:GetFunctionCodeSigningConfig",
        "lambda:ListVersionsByFunction",
        "lambda:UpdateFunctionCode",
    ]
    expected_lambda_resources = {
        f"arn:${{data.aws_partition.current.partition}}:lambda:${{var.aws_region}}:${{data.aws_caller_identity.current.account_id}}:function:{name}"
        for name in (
            "cloudsec-document-cleanup",
            "cloudsec-document-expiry",
            "cloudsec-document-finalization",
            "cloudsec-document-version-hygiene",
            "cloudsec-jwks-sync",
        )
    }
    actual_lambda_resources = set(_flatten(lambda_update.get("resources", [])))
    assert actual_lambda_resources == expected_lambda_resources
    assert "*" not in actual_lambda_resources

    all_actions = {
        action
        for statement in policy.get("statement", [])
        for action in _flatten(statement.get("actions", []))
    }
    assert "ecs:*" not in all_actions


def test_terraform_apply_cloudfront_can_only_update_approved_response_headers_policy():
    policy = _load_policy("terraform_apply_ecs")
    statement = _statement(policy, "UpdateFrontendResponseHeadersPolicy")

    assert _flatten(statement.get("actions", [])) == [
        "cloudfront:GetResponseHeadersPolicy",
        "cloudfront:UpdateResponseHeadersPolicy",
    ]

    expected_resource = (
        "arn:${data.aws_partition.current.partition}:cloudfront::"
        "${data.aws_caller_identity.current.account_id}:"
        "response-headers-policy/bff1d444-e2cf-48f5-8dbf-48b9b0b014a4"
    )
    assert _flatten(statement.get("resources", [])) == [expected_resource]


def test_terraform_apply_ecs_can_read_signed_lambda_artifact_versions():
    policy = _load_policy("terraform_apply_ecs")
    statement = _statement(
        policy,
        "ReadSignedLambdaReleaseArtifactsForApply",
    )

    assert _flatten(statement.get("actions", [])) == ["s3:GetObjectVersion"]
    resources = _flatten(statement.get("resources", []))
    assert len(resources) == 1
    assert resources[0] == (
        "arn:${data.aws_partition.current.partition}:s3:::"
        "cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*/signed/*"
    )

    conditions = statement.get("condition", [])
    assert len(conditions) == 1
    assert _flatten(conditions[0].get("test", [])) == ["StringEquals"]
    assert _flatten(conditions[0].get("variable", [])) == ["s3:ResourceAccount"]
    assert _flatten(conditions[0].get("values", [])) == [
        "${data.aws_caller_identity.current.account_id}"
    ]
