from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[2]
TERRAFORM = ROOT / "terraform/environments/dev"
IAM = TERRAFORM / "iam-governance"
BOUNDARIES = TERRAFORM / "boundary-administration"
SHARED_MODULE = ROOT / "terraform/modules/shared-iam-policy-documents"


def resource_block(source, resource_type, label):
    pattern = re.compile(
        r'(?m)^\s*resource\s+"'
        + re.escape(resource_type)
        + r'"\s+"'
        + re.escape(label)
        + r'"\s*\{'
    )
    match = pattern.search(source)
    assert match is not None, f"Missing {resource_type}.{label}"

    opening = source.find("{", match.start())
    depth = 0
    in_string = False
    escaped = False

    for index in range(opening, len(source)):
        char = source[index]

        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
        elif char == '"':
            in_string = True
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[match.start() : index + 1]

    raise AssertionError(f"Unterminated resource block: {resource_type}.{label}")


def read(path):
    return path.read_text()


def test_ecs_task_and_execution_roles_have_separate_trust_and_boundaries():
    source = read(IAM / "ecs-iam.tf")
    task = resource_block(source, "aws_iam_role", "ecs_task")
    execution = resource_block(source, "aws_iam_role", "ecs_task_execution")

    for block in (task, execution):
        assert '"ecs-tasks.amazonaws.com"' in block
        assert '"sts:AssumeRole"' in block
        assert 'Effect = "Allow"' in block

    assert "permissions_boundary = var.boundary_ecs_task_arn" in task
    assert "permissions_boundary = var.boundary_ecs_execution_arn" in execution
    assert "cloudsec-ecs-application-task-role" in task
    assert "cloudsec-ecs-task-execution-role" in execution


def test_ecs_inline_policies_use_their_separate_shared_documents():
    source = read(IAM / "ecs-iam.tf")
    application = resource_block(
        source, "aws_iam_role_policy", "ecs_application_permissions"
    )
    execution = resource_block(
        source, "aws_iam_role_policy", "ecs_task_execution_permissions"
    )

    assert "aws_iam_role.ecs_task.id" in application
    assert (
        "module.shared_iam_policy_documents.ecs_application_permissions_json"
        in application
    )
    assert "aws_iam_role.ecs_task_execution.id" in execution
    assert (
        "module.shared_iam_policy_documents.ecs_execution_permissions_json" in execution
    )


def test_ecs_permissions_boundaries_use_the_same_shared_documents():
    source = read(BOUNDARIES / "ecs-iam.tf")
    execution = resource_block(source, "aws_iam_policy", "boundary_ecs_execution")
    application = resource_block(source, "aws_iam_policy", "boundary_ecs_task")

    assert (
        "module.shared_iam_policy_documents.ecs_execution_permissions_json" in execution
    )
    assert (
        "module.shared_iam_policy_documents.ecs_application_permissions_json"
        in application
    )


def test_shared_execution_policy_preserves_scoped_runtime_permissions():
    source = read(SHARED_MODULE / "main.tf")

    expected_sids = (
        "ECRAuthentication",
        "ECRImagePull",
        "ECSApplicationLogDelivery",
        "ECSBackendTLSSecretRead",
        "ECSBackendTLSSecretKMSDecrypt",
    )
    for sid in expected_sids:
        assert re.search(r'\bSid\s*=\s*"' + re.escape(sid) + r'"', source)

    expected_fragments = (
        "ecs_execution_permissions_json =",
        '"ecr:GetAuthorizationToken"',
        '"ecr:BatchCheckLayerAvailability"',
        '"ecr:GetDownloadUrlForLayer"',
        '"ecr:BatchGetImage"',
        "var.inputs.ecr_repository_arn",
        '"logs:CreateLogStream"',
        '"logs:PutLogEvents"',
        "var.inputs.ecs_application_log_group_arn",
        '"secretsmanager:GetSecretValue"',
        "var.inputs.ecs_tls_secret_arn",
        '"kms:Decrypt"',
        '"kms:ViaService"',
        '"kms:EncryptionContext:SecretARN"',
        "var.inputs.ecs_tls_kms_key_arn",
    )
    for fragment in expected_fragments:
        assert fragment in source, f"Missing execution-policy control: {fragment}"


def test_shared_application_policy_preserves_data_plane_boundaries():
    source = read(SHARED_MODULE / "main.tf")

    expected_sids = (
        "SubmissionItemAccess",
        "SubmissionIndexQueries",
        "TenantMembershipAccess",
        "TenantMembershipIndexQueries",
        "TenantRegistryCreation",
        "ApplicationAuditAccess",
        "TenantAuditIndexQuery",
        "TenantInvitationItemAccess",
        "TenantInvitationIndexQuery",
        "ApplicationDocumentObjectAccess",
        "ApplicationJWKSRead",
        "ApplicationS3KMSAccess",
        "ApplicationDynamoDBKMSAccess",
        "ApplicationDynamoDBKMSDescribeKey",
    )
    for sid in expected_sids:
        assert re.search(r'\bSid\s*=\s*"' + re.escape(sid) + r'"', source)

    expected_fragments = (
        "ecs_application_permissions_json =",
        "var.inputs.submissions_table_arn",
        "var.inputs.tenant_memberships_table_arn",
        "var.inputs.audit_events_table_arn",
        "var.inputs.invitations_table_arn",
        "var.inputs.tenants_table_arn",
        "var.inputs.application_bucket_arn",
        "var.inputs.identity_metadata_bucket_arn",
        "var.inputs.application_kms_key_arn",
        '"kms:ViaService"',
        '"kms:EncryptionContext:aws:s3:arn"',
        '"kms:EncryptionContext:aws:dynamodb:subscriberId"',
    )
    for fragment in expected_fragments:
        assert fragment in source, f"Missing application-policy control: {fragment}"

    application_policy = source.split("ecs_application_permissions_json =", 1)[1].split(
        "github_backend_image_permissions =", 1
    )[0]
    assert '"dynamodb:TransactWriteItems"' not in application_policy


def test_ecs_agent_policy_has_scoped_actions_and_registration_condition():
    source = read(IAM / "ecs-iam.tf")
    block = resource_block(source, "aws_iam_role_policy", "ec2_ecs_agent")

    expected_sids = (
        "ECSAgentEndpointDiscovery",
        "ECSClusterRegistrationAndReporting",
        "ECSContainerInstanceCommunication",
        "ECSTagResourceDuringRegistration",
        "ECSListTaskAndContainerInstanceTags",
        "EC2ECRAuthorizationToken",
        "EC2ECRImagePull",
    )
    for sid in expected_sids:
        assert f'Sid    = "{sid}"' in block or f'Sid      = "{sid}"' in block

    for action in (
        "ecs:DiscoverPollEndpoint",
        "ecs:RegisterContainerInstance",
        "ecs:SubmitTaskStateChange",
        "ecs:Poll",
        "ecs:StartTelemetrySession",
        "ecs:UpdateContainerInstancesState",
        "ecs:TagResource",
        "ecs:ListTagsForResource",
        "ecr:GetAuthorizationToken",
    ):
        assert f'"{action}"' in block

    assert '"ecs:CreateAction"' in block
    assert '"RegisterContainerInstance"' in block
    assert "var.foundation_ecr_repository_arn" in block
    assert "var.foundation_ecs_cluster_name" in block
    assert "data.aws_caller_identity.current.account_id" in block
    assert "data.aws_region.current.region" in block
    assert "data.aws_partition.current.partition" in block


def test_ec2_ssm_role_profile_and_attachment_are_restricted():
    source = read(IAM / "iam-ec2.tf")
    role = resource_block(source, "aws_iam_role", "ec2_ssm")
    profile = resource_block(source, "aws_iam_instance_profile", "ec2_ssm")
    attachment = resource_block(
        source, "aws_iam_role_policy_attachment", "ec2_ssm_core"
    )

    assert 'Service = "ec2.amazonaws.com"' in role
    assert '"sts:AssumeRole"' in role
    assert "var.boundary_ec2_ssm_arn" in role
    assert "aws_iam_role.ec2_ssm.name" in profile
    assert "aws_iam_role.ec2_ssm.name" in attachment
    assert "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore" in attachment


def test_iam_governance_supplies_ecs_policy_inputs_from_foundation():
    source = read(IAM / "shared-iam-policy-documents.tf")

    expected_mappings = {
        "ecr_repository_arn": "foundation_ecr_repository_arn",
        "ecs_application_log_group_arn": "foundation_ecs_application_log_group_arn",
        "ecs_tls_kms_key_arn": "foundation_ecs_tls_kms_key_arn",
        "ecs_tls_secret_arn": "foundation_ecs_tls_secret_arn",
        "submissions_table_arn": "foundation_submissions_table_arn",
        "submissions_table_name": "foundation_submissions_table_name",
        "tenant_memberships_table_arn": "foundation_tenant_memberships_table_arn",
        "audit_events_table_arn": "foundation_audit_events_table_arn",
        "invitations_table_arn": "foundation_invitations_table_arn",
        "tenants_table_arn": "foundation_tenants_table_arn",
        "application_bucket_arn": "foundation_application_bucket_arn",
        "identity_metadata_bucket_arn": "foundation_identity_metadata_bucket_arn",
        "application_kms_key_arn": "foundation_application_kms_key_arn",
    }

    for input_name, foundation_variable in expected_mappings.items():
        pattern = (
            r"(?m)^\s*"
            + re.escape(input_name)
            + r"\s*=\s*var\."
            + re.escape(foundation_variable)
            + r"\s*$"
        )
        assert re.search(pattern, source), (
            f"Missing shared policy input mapping: "
            f"{input_name} = var.{foundation_variable}"
        )


def _load_hcl(relative_path):
    import hcl2

    with (TERRAFORM / relative_path).open() as stream:
        return hcl2.load(stream)


def _find_hcl_resource(config, resource_type, name):
    matches = [
        body
        for block in config.get("resource", [])
        for kind, instances in block.items()
        if kind == resource_type
        for label, body in instances.items()
        if label == name
    ]
    assert len(matches) == 1, (
        f"Expected exactly one {resource_type}.{name}; found {len(matches)}"
    )
    return matches[0]


def _one(value):
    assert isinstance(value, list) and len(value) == 1, (
        f"Expected a single HCL value, got {value!r}"
    )
    return value[0]


def test_ecs_task_definition_uses_separate_iam_roles():
    config = _load_hcl("workloads/ecs.tf")
    task = _find_hcl_resource(config, "aws_ecs_task_definition", "application")

    assert _one(task["network_mode"]) == "awsvpc"
    assert _one(task["execution_role_arn"]) == ("${var.ecs_task_execution_role_arn}")
    assert _one(task["task_role_arn"]) == "${var.ecs_task_role_arn}"


def test_ecs_container_enforces_runtime_hardening():
    config = _load_hcl("workloads/locals.tf")

    matches = [
        block["ecs_application_container_definition"]
        for block in config.get("locals", [])
        if isinstance(block, dict) and "ecs_application_container_definition" in block
    ]
    assert len(matches) == 1

    container = _one(matches[0])

    assert container["user"] == "10001:10001"
    assert container["readonlyRootFilesystem"] is True

    linux = container["linuxParameters"]
    assert linux["capabilities"]["drop"] == ["ALL"]

    tmpfs = linux["tmpfs"]
    assert len(tmpfs) == 1
    assert tmpfs[0]["containerPath"] == "/tmp"
    assert tmpfs[0]["size"] == 64
    assert set(tmpfs[0]["mountOptions"]) == {"noexec", "nosuid", "nodev"}

    assert container["dockerSecurityOptions"] == ["no-new-privileges"]

    assert container["secrets"] == [
        {
            "name": "ECS_TLS_BUNDLE",
            "valueFrom": "${var.ecs_tls_secret_arn}",
        }
    ]

    health = container["healthCheck"]
    assert health["command"] == ["CMD", "python", "-m", "app.tls_healthcheck"]
    assert health["interval"] == 30
    assert health["timeout"] == 5
    assert health["retries"] == 3
    assert health["startPeriod"] == 60


def test_ecs_interface_endpoints_are_private_and_use_correct_security_groups():
    endpoint_files = (
        "foundation/ecs-vpc-endpoints.tf",
        "foundation/vpc-endpoints.tf",
    )

    configs = [_load_hcl(relative) for relative in endpoint_files]

    expected = {
        "ecs": "ecs_endpoints",
        "ecs_agent": "ecs_endpoints",
        "ecs_telemetry": "ecs_endpoints",
        "logs": "ecs_endpoints",
        "secretsmanager": "ecs_endpoints",
        "ecr_api": "ecr_endpoints",
        "ecr_dkr": "ecr_endpoints",
        "ssm": "ssm_endpoints",
        "ssmmessages": "ssm_endpoints",
    }

    for name, security_group in expected.items():
        matches = [
            _find_hcl_resource(config, "aws_vpc_endpoint", name)
            for config in configs
            if any(
                name in instances
                for block in config.get("resource", [])
                for kind, instances in block.items()
                if kind == "aws_vpc_endpoint"
            )
        ]
        assert len(matches) == 1, f"Expected exactly one interface endpoint: {name}"

        endpoint = matches[0]
        assert _one(endpoint["vpc_endpoint_type"]) == "Interface"
        assert _one(endpoint["private_dns_enabled"]) is True
        assert _one(endpoint["subnet_ids"]) == [
            "${aws_subnet.private_a.id}",
            "${aws_subnet.private_b.id}",
        ]
        assert _one(endpoint["security_group_ids"]) == [
            f"${{aws_security_group.{security_group}.id}}"
        ]


def test_ecs_task_security_group_egress_is_limited_to_gateway_endpoints():
    config = _load_hcl("foundation/ecs-security-groups.tf")

    task_group = _find_hcl_resource(config, "aws_security_group", "ecs_tasks")
    assert task_group["egress"] == [[]]

    expected_rules = {
        "ecs_tasks_to_dynamodb": ("${aws_vpc_endpoint.dynamodb.prefix_list_id}"),
        "ecs_tasks_to_s3": ("${aws_vpc_endpoint.s3.prefix_list_id}"),
    }

    for name, prefix_list in expected_rules.items():
        rule = _find_hcl_resource(config, "aws_vpc_security_group_egress_rule", name)
        assert _one(rule["security_group_id"]) == ("${aws_security_group.ecs_tasks.id}")
        assert _one(rule["prefix_list_id"]) == prefix_list
        assert _one(rule["from_port"]) == 443
        assert _one(rule["to_port"]) == 443
        assert _one(rule["ip_protocol"]) == "tcp"

    ingress = _find_hcl_resource(
        config,
        "aws_vpc_security_group_ingress_rule",
        "ecs_tasks_from_alb",
    )
    assert _one(ingress["security_group_id"]) == ("${aws_security_group.ecs_tasks.id}")
    assert _one(ingress["referenced_security_group_id"]) == (
        "${aws_security_group.alb.id}"
    )
    assert _one(ingress["from_port"]) == 8080
    assert _one(ingress["to_port"]) == 8080
    assert _one(ingress["ip_protocol"]) == "tcp"


def test_ecs_gateway_endpoint_policies_restrict_data_plane_access():
    source = read(TERRAFORM / "foundation" / "vpc-endpoints.tf")

    expected_sids = (
        "ECSSubmissionsTable",
        "ECSSubmissionsIndexes",
        "ECSTenantMembershipsTable",
        "ECSTenantMembershipsIndex",
        "ECSTenantsTable",
        "ECSAuditEventsTable",
        "ECSAuditEventsIndex",
        "ECSInvitationsTable",
        "ECSInvitationsIndex",
        "ECSApplicationDocuments",
        "ECSApplicationJWKS",
        "ECRImageLayerDownloads",
    )

    for sid in expected_sids:
        assert re.search(
            r'\bSid\s*=\s*"' + re.escape(sid) + r'"',
            source,
        ), f"Missing gateway endpoint policy statement: {sid}"

    for fragment in (
        '"aws:PrincipalArn"',
        "role/cloudsec-ecs-application-task-role",
        "prod-ap-south-1-starport-layer-bucket",
    ):
        assert fragment in source, f"Missing gateway endpoint restriction: {fragment}"


def test_ecs_compute_capacity_and_instance_metadata_controls():
    autoscaling = _load_hcl("workloads/autoscaling.tf")
    compute = _load_hcl("workloads/compute.tf")
    ecs = _load_hcl("workloads/ecs.tf")

    asg = _find_hcl_resource(autoscaling, "aws_autoscaling_group", "application")
    assert _one(asg["min_size"]) == 0
    assert _one(asg["max_size"]) == 3
    assert _one(asg["protect_from_scale_in"]) is True

    refresh = _one(asg["instance_refresh"])
    preferences = _one(refresh["preferences"])
    assert _one(preferences["scale_in_protected_instances"]) == "Refresh"

    launch_template = _find_hcl_resource(compute, "aws_launch_template", "application")
    metadata = _one(launch_template["metadata_options"])
    assert _one(metadata["http_tokens"]) == "required"
    assert _one(metadata["http_put_response_hop_limit"]) == 1

    network = _one(launch_template["network_interfaces"])
    assert _one(network["associate_public_ip_address"]) is False

    monitoring = _one(launch_template["monitoring"])
    assert _one(monitoring["enabled"]) is False

    capacity = _find_hcl_resource(ecs, "aws_ecs_capacity_provider", "application")
    provider = _one(capacity["auto_scaling_group_provider"])

    assert _one(provider["managed_termination_protection"]) == "ENABLED"
    assert _one(provider["managed_draining"]) == "ENABLED"

    scaling = _one(provider["managed_scaling"])
    assert _one(scaling["target_capacity"]) == 90


def test_tenant_admin_provisioner_uses_scoped_shared_policy():
    module_source = read(SHARED_MODULE / "main.tf")
    iam_source = read(IAM / "tenant-admin-provisioning-iam.tf")
    trust_source = read(IAM / "data-sources.tf")
    boundary_source = read(BOUNDARIES / "iam-permissions-boundaries.tf")

    policy_start = module_source.index(
        "tenant_admin_provisioner_policy_json = jsonencode({"
    )
    policy_end = module_source.index("\n  })", policy_start)
    policy = module_source[policy_start:policy_end]

    expected_statements = (
        "VerifyCognitoUser",
        "CheckExistingTenantAdministrator",
        "ProvisionTenantAdministratorTransaction",
        "DynamoDBKMSAccess",
        "DynamoDBKMSDescribeKey",
    )

    for sid in expected_statements:
        assert len(re.findall(r'Sid\s*=\s*"' + sid + r'"', policy)) == 1

    expected_fragments = (
        '"cognito-idp:AdminGetUser"',
        "var.inputs.application_user_pool_arn",
        '"dynamodb:Query"',
        "var.inputs.tenant_memberships_table_arn}/index/TenantMembersIndex",
        '"dynamodb:PutItem"',
        "var.inputs.audit_events_table_arn",
        '"kms:Encrypt"',
        '"kms:Decrypt"',
        '"kms:ReEncrypt*"',
        '"kms:GenerateDataKey*"',
        '"kms:DescribeKey"',
        '"kms:ViaService"',
        '"kms:EncryptionContext:aws:dynamodb:tableName"',
        '"kms:EncryptionContext:aws:dynamodb:subscriberId"',
        "var.inputs.application_kms_key_arn",
    )

    for fragment in expected_fragments:
        assert fragment in policy, f"Missing Tenant Admin scope: {fragment}"

    assert "kms:CreateGrant" not in policy
    assert "dynamodb:Scan" not in policy
    assert "dynamodb:DeleteItem" not in policy

    assert "aws_iam_role.tenant_admin_provisioner.id" in iam_source
    assert (
        "module.shared_iam_policy_documents.tenant_admin_provisioner_policy_json"
        in iam_source
    )
    assert (
        "permissions_boundary = var.boundary_tenant_admin_provisioner_arn" in iam_source
    )
    assert (
        "module.shared_iam_policy_documents.tenant_admin_provisioner_policy_json"
        in boundary_source
    )

    role = resource_block(iam_source, "aws_iam_role", "tenant_admin_provisioner")
    assert "max_session_duration = 3600" in role
    assert 'Purpose     = "TenantAdminBootstrap"' in role

    trust_match = re.search(
        r'data\s+"aws_iam_policy_document"\s+'
        r'"tenant_admin_provisioner_trust"\s*\{',
        trust_source,
    )
    assert trust_match is not None

    trust = trust_source[trust_match.start() :]
    assert '"AllowProjectAdminRoleAssumption"' in trust
    assert '"sts:AssumeRole"' in trust
    assert 'type = "AWS"' in trust
    assert "CloudSecurityProjectAdmin" in trust
    assert "data.aws_caller_identity.current.account_id" in trust


def test_ecs_agent_policy_matches_reviewed_boundary_statements():
    import json

    inline_source = read(IAM / "ecs-iam.tf")
    inline = resource_block(inline_source, "aws_iam_role_policy", "ec2_ecs_agent")

    template_path = (
        SHARED_MODULE
        / "templates"
        / "CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl"
    )
    boundary = json.loads(read(template_path))

    boundary_statements = {
        statement["Sid"]: statement
        for statement in boundary["Statement"]
        if "Sid" in statement
    }

    expected = {
        "ECSAgentEndpointDiscovery": (
            ["ecs:DiscoverPollEndpoint"],
            ["*"],
        ),
        "ECSClusterRegistrationAndReporting": (
            [
                "ecs:DeregisterContainerInstance",
                "ecs:RegisterContainerInstance",
                "ecs:SubmitAttachmentStateChanges",
                "ecs:SubmitContainerStateChange",
                "ecs:SubmitTaskStateChange",
            ],
            ["arn:${partition}:ecs:${region}:${account_id}:cluster/${cluster_name}"],
        ),
        "ECSContainerInstanceCommunication": (
            [
                "ecs:Poll",
                "ecs:StartTelemetrySession",
                "ecs:UpdateContainerInstancesState",
            ],
            [
                "arn:${partition}:ecs:${region}:${account_id}:"
                "container-instance/${cluster_name}/*"
            ],
        ),
        "ECSTagResourceDuringRegistration": (
            ["ecs:TagResource"],
            [
                "arn:${partition}:ecs:${region}:${account_id}:cluster/${cluster_name}",
                "arn:${partition}:ecs:${region}:${account_id}:"
                "container-instance/${cluster_name}/*",
            ],
        ),
        "ECSListTaskAndContainerInstanceTags": (
            ["ecs:ListTagsForResource"],
            [
                "arn:${partition}:ecs:${region}:${account_id}:task/${cluster_name}/*",
                "arn:${partition}:ecs:${region}:${account_id}:"
                "container-instance/${cluster_name}/*",
            ],
        ),
        "EC2ECRAuthorizationToken": (
            ["ecr:GetAuthorizationToken"],
            ["*"],
        ),
        "EC2ECRImagePull": (
            [
                "ecr:BatchCheckLayerAvailability",
                "ecr:BatchGetImage",
                "ecr:GetDownloadUrlForLayer",
            ],
            [
                "arn:${partition}:ecr:${region}:${account_id}:"
                "repository/${ecr_repository_name}"
            ],
        ),
    }

    assert set(boundary_statements) == set(expected)

    for sid, (expected_actions, expected_resources) in expected.items():
        statement = boundary_statements[sid]

        actions = statement["Action"]
        if isinstance(actions, str):
            actions = [actions]

        resources = statement["Resource"]
        if isinstance(resources, str):
            resources = [resources]

        assert actions == expected_actions, sid
        assert resources == expected_resources, sid
        assert f'"{sid}"' in inline

    inline_actions = set(re.findall(r'"((?:ecs|ecr):[^"]+)"', inline)) - {
        "ecs:CreateAction"
    }
    expected_actions = {
        action for actions, _ in expected.values() for action in actions
    }
    assert inline_actions == expected_actions

    assert len(re.findall(r"Sid\s*=", inline)) == 7

    registration = boundary_statements["ECSTagResourceDuringRegistration"]
    assert registration["Condition"]["StringEquals"]["ecs:CreateAction"] == [
        "RegisterContainerInstance"
    ]

    assert "var.foundation_ecr_repository_arn" in inline
    assert "var.foundation_ecs_cluster_name" in inline
    assert "data.aws_caller_identity.current.account_id" in inline
    assert "data.aws_region.current.region" in inline
    assert "data.aws_partition.current.partition" in inline


def test_ecs_bootstrap_enforces_task_metadata_and_iam_controls():
    template = read(ROOT / "scripts" / "ecs-bootstrap.sh.tftpl")
    compute = read(TERRAFORM / "workloads" / "compute.tf")

    expected_config = (
        "ECS_CLUSTER=${ecs_cluster_name}",
        "ECS_AWSVPC_BLOCK_IMDS=true",
        "ECS_ENABLE_TASK_IAM_ROLE=true",
        "ECS_ENABLE_TASK_IAM_ROLE_NETWORK_HOST=false",
        "ECS_ENABLE_AWSLOGS_EXECUTIONROLE_OVERRIDE=true",
    )

    for setting in expected_config:
        assert setting in template, f"Missing ECS bootstrap security setting: {setting}"

    assert "set -Eeuo pipefail" in template
    assert "trap " in template
    assert "chmod 0644 /etc/ecs/ecs.config" in template
    assert "systemctl enable ecs" in template
    assert "systemctl enable --now ecs" not in template
    assert "base64encode(templatefile(" in compute
    assert "scripts/ecs-bootstrap.sh.tftpl" in compute
    assert "ecs_cluster_name" in compute


def test_alb_and_ecs_security_groups_use_reciprocal_tcp_8080_rules():
    foundation = _load_hcl("foundation/security-groups.tf")
    workloads = _load_hcl("foundation/ecs-security-groups.tf")

    alb_egress = _find_hcl_resource(
        foundation,
        "aws_vpc_security_group_egress_rule",
        "alb_to_ecs_tasks",
    )
    task_ingress = _find_hcl_resource(
        workloads,
        "aws_vpc_security_group_ingress_rule",
        "ecs_tasks_from_alb",
    )

    assert _one(alb_egress["security_group_id"]) == ("${aws_security_group.alb.id}")
    assert _one(alb_egress["referenced_security_group_id"]) == (
        "${aws_security_group.ecs_tasks.id}"
    )

    assert _one(task_ingress["security_group_id"]) == (
        "${aws_security_group.ecs_tasks.id}"
    )
    assert _one(task_ingress["referenced_security_group_id"]) == (
        "${aws_security_group.alb.id}"
    )

    for rule in (alb_egress, task_ingress):
        assert _one(rule["from_port"]) == 8080
        assert _one(rule["to_port"]) == 8080
        assert _one(rule["ip_protocol"]) == "tcp"


def _extract_policy_statements(source):
    statements = {}

    for match in re.finditer(r'\bSid\s*=\s*"([^"]+)"', source):
        sid = match.group(1)
        opening = source.rfind("{", 0, match.start())

        if opening < 0:
            raise AssertionError(f"Missing opening block for {sid}")

        depth = 0
        in_string = False
        escaped = False
        closing = None

        for index in range(opening, len(source)):
            char = source[index]

            if in_string:
                if escaped:
                    escaped = False
                elif char == "\\":
                    escaped = True
                elif char == '"':
                    in_string = False
            elif char == '"':
                in_string = True
            elif char == "{":
                depth += 1
            elif char == "}":
                depth -= 1
                if depth == 0:
                    closing = index + 1
                    break

        if closing is None:
            raise AssertionError(f"Unterminated policy statement: {sid}")

        if sid in statements:
            raise AssertionError(f"Duplicate policy statement Sid: {sid}")

        statements[sid] = source[opening:closing]

    return statements


def _policy_statement_actions(statement):
    match = re.search(r"\bAction\s*=\s*\[", statement)
    assert match is not None, "Policy statement is missing Action list"

    opening = match.end() - 1
    depth = 0
    closing = None

    for index in range(opening, len(statement)):
        if statement[index] == "[":
            depth += 1
        elif statement[index] == "]":
            depth -= 1
            if depth == 0:
                closing = index
                break

    assert closing is not None, "Unterminated policy Action list"

    return re.findall(
        r'"([^"]+)"',
        statement[opening + 1 : closing],
    )


def _policy_statement_resources(statement):
    match = re.search(r"\bResource\s*=\s*", statement)
    assert match is not None, "Policy statement is missing Resource"

    value = statement[match.end() :].lstrip()

    if value.startswith("["):
        depth = 0
        closing = None

        for index, char in enumerate(value):
            if char == "[":
                depth += 1
            elif char == "]":
                depth -= 1
                if depth == 0:
                    closing = index
                    break

        assert closing is not None, "Unterminated policy Resource list"

        return re.findall(
            r'"([^"]+)"',
            value[1:closing],
        )

    value = value.splitlines()[0].strip()

    if value.startswith('"') and value.endswith('"'):
        return value[1:-1]

    return value


def test_ec2_ssm_boundary_renders_scoped_ssm_ecs_and_ecr_permissions():
    import json

    template_path = (
        SHARED_MODULE
        / "templates"
        / "CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl"
    )
    template = read(template_path)

    replacements = {
        "${partition}": "aws",
        "${region}": "ap-south-1",
        "${account_id}": "123456789012",
        "${cluster_name}": "cloudsec-ecs-cluster",
        "${ecr_repository_name}": "cloudsec-backend",
    }

    rendered = template
    for placeholder, value in replacements.items():
        rendered = rendered.replace(placeholder, value)

    assert not re.search(r"\$\{[^}]+\}", rendered)

    policy = json.loads(rendered)
    statements = policy["Statement"]

    assert policy["Version"] == "2012-10-17"
    assert len(statements) == 10

    expected_ssm = [
        [
            "ssm:DescribeAssociation",
            "ssm:GetDeployablePatchSnapshotForInstance",
            "ssm:GetDocument",
            "ssm:DescribeDocument",
            "ssm:GetManifest",
            "ssm:GetParameter",
            "ssm:GetParameters",
            "ssm:ListAssociations",
            "ssm:ListInstanceAssociations",
            "ssm:PutInventory",
            "ssm:PutComplianceItems",
            "ssm:PutConfigurePackageResult",
            "ssm:UpdateAssociationStatus",
            "ssm:UpdateInstanceAssociationStatus",
            "ssm:UpdateInstanceInformation",
        ],
        [
            "ssmmessages:CreateControlChannel",
            "ssmmessages:CreateDataChannel",
            "ssmmessages:OpenControlChannel",
            "ssmmessages:OpenDataChannel",
        ],
        [
            "ec2messages:AcknowledgeMessage",
            "ec2messages:DeleteMessage",
            "ec2messages:FailMessage",
            "ec2messages:GetEndpoint",
            "ec2messages:GetMessages",
            "ec2messages:SendReply",
        ],
    ]

    for statement, expected_actions in zip(statements[:3], expected_ssm, strict=True):
        assert statement["Effect"] == "Allow"
        assert statement["Action"] == expected_actions
        assert statement["Resource"] == "*"

    rendered_statements = {
        statement["Sid"]: statement for statement in statements if "Sid" in statement
    }

    assert len(rendered_statements) == 7

    cluster_arn = "arn:aws:ecs:ap-south-1:123456789012:cluster/cloudsec-ecs-cluster"
    container_instance_arn = (
        "arn:aws:ecs:ap-south-1:123456789012:container-instance/cloudsec-ecs-cluster/*"
    )
    task_arn = "arn:aws:ecs:ap-south-1:123456789012:task/cloudsec-ecs-cluster/*"
    repository_arn = "arn:aws:ecr:ap-south-1:123456789012:repository/cloudsec-backend"

    assert rendered_statements["ECSClusterRegistrationAndReporting"]["Resource"] == [
        cluster_arn
    ]

    assert rendered_statements["ECSContainerInstanceCommunication"]["Resource"] == [
        container_instance_arn
    ]

    assert rendered_statements["ECSTagResourceDuringRegistration"]["Resource"] == [
        cluster_arn,
        container_instance_arn,
    ]

    assert rendered_statements["ECSListTaskAndContainerInstanceTags"]["Resource"] == [
        task_arn,
        container_instance_arn,
    ]

    assert rendered_statements["EC2ECRImagePull"]["Resource"] == [repository_arn]

    assert rendered_statements["EC2ECRAuthorizationToken"]["Resource"] == "*"

    registration = rendered_statements["ECSTagResourceDuringRegistration"]
    assert registration["Condition"] == {
        "StringEquals": {"ecs:CreateAction": ["RegisterContainerInstance"]}
    }

    module_source = read(SHARED_MODULE / "main.tf")

    for mapping in (
        r"partition\s*=\s*var\.inputs\.partition",
        r"region\s*=\s*var\.inputs\.region",
        r"account_id\s*=\s*var\.inputs\.account_id",
        r"cluster_name\s*=\s*var\.inputs\.ecs_cluster_name",
        r"ecr_repository_name\s*=\s*var\.inputs\.ecr_repository_name",
    ):
        assert re.search(mapping, module_source), (
            f"Missing EC2 SSM template input mapping: {mapping}"
        )

    boundary_source = read(BOUNDARIES / "iam-permissions-boundaries.tf")
    boundary = resource_block(
        boundary_source,
        "aws_iam_policy",
        "boundary_ec2_ssm",
    )
    assert "module.shared_iam_policy_documents.ec2_ssm_permissions_json" in boundary


def test_secrets_manager_endpoint_ingress_is_limited_to_application_hosts():
    config = _load_hcl("foundation/ecs-vpc-endpoints.tf")

    endpoint = _find_hcl_resource(
        config,
        "aws_vpc_endpoint",
        "secretsmanager",
    )
    ingress = _find_hcl_resource(
        config,
        "aws_vpc_security_group_ingress_rule",
        "ecs_endpoints_from_hosts",
    )
    egress = _find_hcl_resource(
        config,
        "aws_vpc_security_group_egress_rule",
        "app_to_ecs_endpoints",
    )

    assert _one(endpoint["vpc_endpoint_type"]) == "Interface"
    assert _one(endpoint["private_dns_enabled"]) is True
    assert _one(endpoint["security_group_ids"]) == [
        "${aws_security_group.ecs_endpoints.id}"
    ]

    assert _one(ingress["security_group_id"]) == (
        "${aws_security_group.ecs_endpoints.id}"
    )
    assert _one(ingress["referenced_security_group_id"]) == (
        "${aws_security_group.app.id}"
    )
    assert _one(ingress["from_port"]) == 443
    assert _one(ingress["to_port"]) == 443
    assert _one(ingress["ip_protocol"]) == "tcp"

    assert _one(egress["security_group_id"]) == ("${aws_security_group.app.id}")
    assert _one(egress["referenced_security_group_id"]) == (
        "${aws_security_group.ecs_endpoints.id}"
    )
    assert _one(egress["from_port"]) == 443
    assert _one(egress["to_port"]) == 443
    assert _one(egress["ip_protocol"]) == "tcp"

    source = read(TERRAFORM / "foundation" / "ecs-vpc-endpoints.tf")
    assert (
        len(
            re.findall(
                r'(?m)^\s*resource\s+"aws_vpc_security_group_ingress_rule"\s+'
                r'"ecs_endpoints_from_hosts"\s*\{',
                source,
            )
        )
        == 1
    )


def test_gateway_endpoint_policies_enforce_exact_actions_resources_and_principal_scope():
    source = read(TERRAFORM / "foundation" / "vpc-endpoints.tf")

    dynamodb = resource_block(
        source,
        "aws_vpc_endpoint",
        "dynamodb",
    )
    s3 = resource_block(
        source,
        "aws_vpc_endpoint",
        "s3",
    )

    dynamodb_statements = _extract_policy_statements(dynamodb)
    s3_statements = _extract_policy_statements(s3)

    expected_dynamodb = {
        "ECSSubmissionsTable": (
            [
                "dynamodb:GetItem",
                "dynamodb:BatchGetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem",
                "dynamodb:Query",
            ],
            "aws_dynamodb_table.submissions.arn",
        ),
        "ECSSubmissionsIndexes": (
            ["dynamodb:Query"],
            [
                "${aws_dynamodb_table.submissions.arn}/index/OwnerIndex",
                "${aws_dynamodb_table.submissions.arn}/index/TenantDocumentIndex",
            ],
        ),
        "ECSTenantMembershipsTable": (
            [
                "dynamodb:GetItem",
                "dynamodb:Query",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem",
                "dynamodb:ConditionCheckItem",
            ],
            "aws_dynamodb_table.tenant_memberships.arn",
        ),
        "ECSTenantMembershipsIndex": (
            ["dynamodb:Query"],
            "${aws_dynamodb_table.tenant_memberships.arn}/index/TenantMembersIndex",
        ),
        "ECSTenantsTable": (
            ["dynamodb:PutItem"],
            "aws_dynamodb_table.tenants.arn",
        ),
        "ECSAuditEventsTable": (
            ["dynamodb:PutItem", "dynamodb:Query"],
            "aws_dynamodb_table.audit_events.arn",
        ),
        "ECSAuditEventsIndex": (
            ["dynamodb:Query"],
            "${aws_dynamodb_table.audit_events.arn}/index/TenantAuditIndex",
        ),
        "ECSInvitationsTable": (
            [
                "dynamodb:GetItem",
                "dynamodb:PutItem",
                "dynamodb:UpdateItem",
            ],
            "aws_dynamodb_table.invitations.arn",
        ),
        "ECSInvitationsIndex": (
            ["dynamodb:Query"],
            "${aws_dynamodb_table.invitations.arn}/index/TenantInvitationsIndex",
        ),
    }

    expected_s3 = {
        "ECSApplicationDocuments": (
            [
                "s3:GetObject",
                "s3:GetObjectVersion",
                "s3:PutObject",
            ],
            "${aws_s3_bucket.application.arn}/tenants/*",
        ),
        "ECSApplicationJWKS": (
            ["s3:GetObject"],
            "${aws_s3_bucket.identity_metadata.arn}/security/jwks.json",
        ),
        "ECRImageLayerDownloads": (
            ["s3:GetObject"],
            "arn:aws:s3:::prod-ap-south-1-starport-layer-bucket/*",
        ),
    }

    assert set(dynamodb_statements) == set(expected_dynamodb)
    assert set(s3_statements) == set(expected_s3)
    assert len(dynamodb_statements) == 9
    assert len(s3_statements) == 3

    expected_principal = (
        "arn:${data.aws_partition.current.partition}:iam::"
        "${data.aws_caller_identity.current.account_id}:"
        "role/cloudsec-ecs-application-task-role"
    )

    for sid, (expected_actions, expected_resources) in expected_dynamodb.items():
        statement = dynamodb_statements[sid]

        assert re.search(r'\bEffect\s*=\s*"Allow"', statement), sid
        assert re.search(r'\bPrincipal\s*=\s*"\*"', statement), sid
        assert _policy_statement_actions(statement) == expected_actions, sid
        assert _policy_statement_resources(statement) == expected_resources, sid

        principal_condition = re.search(
            r'"aws:PrincipalArn"\s*=\s*"([^"]+)"',
            statement,
        )
        assert principal_condition is not None, sid
        assert principal_condition.group(1) == expected_principal, sid

    for sid, (expected_actions, expected_resources) in expected_s3.items():
        statement = s3_statements[sid]

        assert re.search(r'\bEffect\s*=\s*"Allow"', statement), sid
        assert re.search(r'\bPrincipal\s*=\s*"\*"', statement), sid
        assert _policy_statement_actions(statement) == expected_actions, sid
        assert _policy_statement_resources(statement) == expected_resources, sid

        if sid == "ECRImageLayerDownloads":
            assert "Condition" not in statement, sid
        else:
            principal_condition = re.search(
                r'"aws:PrincipalArn"\s*=\s*"([^"]+)"',
                statement,
            )
            assert principal_condition is not None, sid
            assert principal_condition.group(1) == expected_principal, sid
