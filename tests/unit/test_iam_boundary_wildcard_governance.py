import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

SSM_TEMPLATES = (
    ROOT
    / "terraform/modules/shared-iam-policy-documents/templates/CloudSec-Boundary-cloudsec-ec2-ssm-role.json.tftpl",
)

JWKS_TEMPLATES = (
    ROOT
    / "terraform/modules/shared-iam-policy-documents/templates/CloudSec-Boundary-cloudsec-jwks-sync-lambda-role.json.tftpl",
)


def load_policy(file_path):
    return json.loads(file_path.read_text())


def find_statement(document, sid):
    matches = [
        statement for statement in document["Statement"] if statement.get("Sid") == sid
    ]
    assert len(matches) == 1, f"Expected exactly one statement: {sid}"
    return matches[0]


def test_ssm_managed_instance_permissions_are_preserved():
    document = load_policy(SSM_TEMPLATES[0])

    assert document["Statement"][0]["Action"] == [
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
    ]
    assert document["Statement"][0]["Resource"] == "*"

    assert document["Statement"][1]["Action"] == [
        "ssmmessages:CreateControlChannel",
        "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel",
        "ssmmessages:OpenDataChannel",
    ]
    assert document["Statement"][1]["Resource"] == "*"

    assert document["Statement"][2]["Action"] == [
        "ec2messages:AcknowledgeMessage",
        "ec2messages:DeleteMessage",
        "ec2messages:FailMessage",
        "ec2messages:GetEndpoint",
        "ec2messages:GetMessages",
        "ec2messages:SendReply",
    ]
    assert document["Statement"][2]["Resource"] == "*"


def test_ec2_tag_describe_permission_is_not_granted():
    for file_path in SSM_TEMPLATES:
        document = load_policy(file_path)
        all_actions = []

        for statement in document["Statement"]:
            actions = statement.get("Action", [])
            all_actions.extend([actions] if isinstance(actions, str) else actions)

        assert "ec2:DescribeTags" not in all_actions

        discovery = find_statement(document, "ECSAgentEndpointDiscovery")
        assert discovery["Action"] == ["ecs:DiscoverPollEndpoint"]
        assert discovery["Resource"] == "*"


def test_ecs_registration_and_container_operations_are_scoped():
    document = load_policy(SSM_TEMPLATES[0])

    registration = find_statement(document, "ECSClusterRegistrationAndReporting")
    assert registration["Resource"] == [
        "arn:${partition}:ecs:${region}:${account_id}:cluster/${cluster_name}"
    ]

    communication = find_statement(document, "ECSContainerInstanceCommunication")
    assert communication["Resource"] == [
        "arn:${partition}:ecs:${region}:${account_id}:container-instance/${cluster_name}/*"
    ]


def test_ecs_tag_resource_is_limited_to_registration():
    document = load_policy(SSM_TEMPLATES[0])
    statement = find_statement(document, "ECSTagResourceDuringRegistration")

    assert statement["Action"] == ["ecs:TagResource"]
    assert statement["Condition"] == {
        "StringEquals": {"ecs:CreateAction": ["RegisterContainerInstance"]}
    }


def test_ecr_authorization_and_image_pull_scopes_are_preserved():
    document = load_policy(SSM_TEMPLATES[0])

    authorization = find_statement(document, "EC2ECRAuthorizationToken")
    assert authorization["Action"] == ["ecr:GetAuthorizationToken"]
    assert authorization["Resource"] == "*"

    image_pull = find_statement(document, "EC2ECRImagePull")
    assert image_pull["Resource"] == [
        "arn:${partition}:ecr:${region}:${account_id}:repository/${ecr_repository_name}"
    ]


def test_jwks_metric_wildcard_is_namespace_restricted():
    for file_path in JWKS_TEMPLATES:
        document = load_policy(file_path)
        statement = find_statement(document, "JWKSHeartbeatMetric")

        assert statement["Action"] == "cloudwatch:PutMetricData"
        assert statement["Resource"] == "*"
        assert statement["Condition"] == {
            "StringEquals": {"cloudwatch:namespace": "CloudSec/JWKS"}
        }
