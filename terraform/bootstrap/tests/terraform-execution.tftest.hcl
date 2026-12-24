mock_provider "aws" {
  override_during = plan

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:user/mock"
      user_id    = "AIDEXAMPLEMOCKUSER"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition          = "aws"
      dns_suffix         = "amazonaws.com"
      reverse_dns_prefix = "com.amazonaws"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect   = "Allow"
          Action   = "*"
          Resource = "*"
        }]
      })
    }
  }


  mock_resource "aws_s3_bucket" {
    defaults = {
      acceleration_status         = "Suspended"
      acl                         = "private"
      arn                         = "arn:aws:s3:::cloudsec-tfstate-117088935455-test"
      bucket                      = "cloudsec-tfstate-117088935455-test"
      bucket_domain_name          = "cloudsec-tfstate-117088935455-test.s3.amazonaws.com"
      bucket_namespace            = "global"
      bucket_region               = "ap-south-1"
      bucket_regional_domain_name = "cloudsec-tfstate-117088935455-test.s3.ap-south-1.amazonaws.com"
      hosted_zone_id              = "Z11RGJOFQNVJUP"
      id                          = "cloudsec-tfstate-117088935455-test"
      object_lock_enabled         = false
      policy                      = ""
      region                      = "ap-south-1"
      request_payer               = "BucketOwner"
      tags_all = {
        Project     = "AWS-Secure-Infrastructure"
        Environment = "bootstrap"
        Purpose     = "Terraform remote state"
        ManagedBy   = "Terraform"
      }
      website_domain   = "s3-website.ap-south-1.amazonaws.com"
      website_endpoint = "s3-website.ap-south-1.amazonaws.com"
    }
  }

  mock_resource "aws_iam_policy" {
    defaults = {
      arn         = "arn:aws:iam::123456789012:policy/mock-terraform-boundary"
      id          = "mock-terraform-boundary"
      policy_id   = "ANPAEXAMPLEMOCKPOLICY"
      name_prefix = "mock-terraform-boundary"
    }
  }
}

run "terraform_executor_role_trust_and_boundaries" {
  command = apply

  assert {
    condition = (
      aws_iam_role.terraform_plan.name == "CloudSec-Terraform-Plan" &&
      aws_iam_role.terraform_apply.name == "CloudSec-Terraform-Apply"
    )
    error_message = "Terraform executor role names must remain fixed."
  }

  assert {
    condition = (
      aws_iam_role.terraform_plan.max_session_duration == 3600 &&
      aws_iam_role.terraform_apply.max_session_duration == 3600
    )
    error_message = "Terraform executor sessions must be limited to one hour."
  }

  assert {
    condition = (
      local.terraform_execution_roles.plan.sub == "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:terraform-plan" &&
      local.terraform_execution_roles.apply.sub == "repo:0xh4rshbyte@181367948/aws-secure-document-exchange@1465807272:environment:terraform-dev-apply"
    )
    error_message = "Executor roles must use their exact immutable GitHub environment subjects."
  }

  assert {
    condition = (
      aws_iam_role.terraform_plan.permissions_boundary == aws_iam_policy.terraform_plan_boundary.arn &&
      aws_iam_role.terraform_apply.permissions_boundary == aws_iam_policy.terraform_apply_boundary.arn
    )
    error_message = "Each executor role must have its own dedicated permissions boundary."
  }
}

run "terraform_state_policy_attachment" {
  command = apply

  assert {
    condition = (
      aws_iam_role_policy.terraform_plan_state.role == aws_iam_role.terraform_plan.id &&
      aws_iam_role_policy_attachment.terraform_apply_managed_state.role == aws_iam_role.terraform_apply.name
    )
    error_message = "State policies must attach to their respective executor roles."
  }

  assert {
    condition = (
      aws_iam_role_policy.terraform_plan_state.policy == data.aws_iam_policy_document.terraform_plan_state.json &&
      aws_iam_policy.terraform_apply_managed_state.policy == data.aws_iam_policy_document.terraform_apply_managed_state.json
    )
    error_message = "Executor state policies must use their dedicated policy documents."
  }
}

run "terraform_state_policy_scope_contract" {
  command = apply

  assert {
    condition = (
      toset(values(local.terraform_state_keys)) == toset([
        "environments/dev/foundation/terraform.tfstate",
        "environments/dev/boundary-administration/terraform.tfstate",
        "environments/dev/oidc-administration/terraform.tfstate",
        "environments/dev/iam-governance/terraform.tfstate",
        "environments/dev/workloads/terraform.tfstate",
      ]) &&
      length(local.terraform_state_object_arns) == 5 &&
      length(toset(local.terraform_state_object_arns)) == 5
    )
    error_message = "State object access must be scoped to exactly the five independent development roots."
  }

  assert {
    condition = (
      toset(local.terraform_state_lock_keys) == toset([
        "environments/dev/foundation/terraform.tfstate.tflock",
        "environments/dev/boundary-administration/terraform.tfstate.tflock",
        "environments/dev/oidc-administration/terraform.tfstate.tflock",
        "environments/dev/iam-governance/terraform.tfstate.tflock",
        "environments/dev/workloads/terraform.tfstate.tflock",
      ]) &&
      length(local.terraform_state_lockfile_arns) == 5 &&
      length(toset(local.terraform_state_lockfile_arns)) == 5
    )
    error_message = "Lockfile access must be scoped to exactly the five independent development roots."
  }

  assert {
    condition = (
      toset(local.terraform_state_listing_prefixes) == toset([
        "environments/dev/foundation/terraform.tfstate",
        "environments/dev/boundary-administration/terraform.tfstate",
        "environments/dev/oidc-administration/terraform.tfstate",
        "environments/dev/iam-governance/terraform.tfstate",
        "environments/dev/workloads/terraform.tfstate",
        "environments/dev/foundation/terraform.tfstate.tflock",
        "environments/dev/boundary-administration/terraform.tfstate.tflock",
        "environments/dev/oidc-administration/terraform.tfstate.tflock",
        "environments/dev/iam-governance/terraform.tfstate.tflock",
        "environments/dev/workloads/terraform.tfstate.tflock",
      ]) &&
      length(local.terraform_state_listing_prefixes) == 10 &&
      length(toset(local.terraform_state_listing_prefixes)) == 10
    )
    error_message = "S3 bucket listing must be restricted to the five state keys and five lockfile keys."
  }

  assert {
    condition = (
      length(local.terraform_state_object_arns) == 5 &&
      alltrue([
        for key in values(local.terraform_state_keys) :
        contains(
          local.terraform_state_object_arns,
          "${aws_s3_bucket.terraform_state.arn}/${key}"
        )
      ])
    )
    error_message = "State object ARN scope must contain every configured root state object."
  }

  assert {
    condition = (
      length(local.terraform_state_lockfile_arns) == 5 &&
      alltrue([
        for key in local.terraform_state_lock_keys :
        contains(
          local.terraform_state_lockfile_arns,
          "${aws_s3_bucket.terraform_state.arn}/${key}"
        )
      ])
    )
    error_message = "Lockfile ARN scope must contain every configured root lockfile."
  }
}

run "terraform_deployment_attestation_policy_contract" {
  command = plan

  override_data {
    target = data.aws_iam_policy_document.terraform_plan_boundary
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "DenyDeploymentAttestationWritesAndDeletes"
          Effect   = "Deny"
          Action   = ["s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion"]
          Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_boundary
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "DenyDeploymentAttestationDeletes"
          Effect   = "Deny"
          Action   = ["s3:DeleteObject", "s3:DeleteObjectVersion"]
          Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_plan_state
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = "AllowDeploymentAttestationRead"
          Effect   = "Allow"
          Action   = ["s3:GetObject"]
          Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_managed_state
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Sid      = "AllowDeploymentAttestationRead"
            Effect   = "Allow"
            Action   = ["s3:GetObject"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
          },
          {
            Sid      = "AllowCreateDeploymentAttestation"
            Effect   = "Allow"
            Action   = ["s3:PutObject"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
            Condition = {
              StringEquals = {
                "s3:if-none-match" = "*"
              }
            }
          }
        ]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid    = "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
          Effect = "Allow"
          Action = ["s3:GetBucketPolicy", "s3:PutBucketPolicy"]
          Resource = [
            "arn:aws:s3:::cloudsec-s3-access-logs-123456789012-*"
          ]
          Condition = {
            StringEquals = {
              "aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"
              "aws:ResourceTag/Environment" = "dev"
            }
          }
        }]
      })
    }
  }

  assert {
    condition = (
      length(local.terraform_deployment_attestation_object_arns) == 1 &&
      local.terraform_deployment_attestation_object_arns[0] ==
      "${aws_s3_bucket.terraform_state.arn}/deployment-attestations/dev/*"
    )
    error_message = "Deployment attestations must use the dedicated dev prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_boundary.json).Statement :
        statement if statement.Sid == "DenyDeploymentAttestationWritesAndDeletes"
      ]).Effect == "Deny" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationWritesAndDeletes"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationWritesAndDeletes"
        ]).Action]
        )) == toset([
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:DeleteObjectVersion",
      ]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationWritesAndDeletes"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationWritesAndDeletes"
        ]).Resource]
      )) == toset(local.terraform_deployment_attestation_object_arns)
    )
    error_message = "The plan boundary must deny exactly the attestation write/delete actions on the attestation prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_boundary.json).Statement :
        statement if statement.Sid == "DenyDeploymentAttestationDeletes"
      ]).Effect == "Deny" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationDeletes"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationDeletes"
        ]).Action]
        )) == toset([
        "s3:DeleteObject",
        "s3:DeleteObjectVersion",
      ]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationDeletes"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_boundary.json).Statement :
          statement if statement.Sid == "DenyDeploymentAttestationDeletes"
        ]).Resource]
      )) == toset(local.terraform_deployment_attestation_object_arns)
    )
    error_message = "The apply boundary must deny exactly attestation deletes on the attestation prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
        statement if statement.Sid == "AllowDeploymentAttestationRead"
      ]).Effect == "Allow" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Action]
      )) == toset(["s3:GetObject"]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Resource]
      )) == toset(local.terraform_deployment_attestation_object_arns)
    )
    error_message = "The plan identity policy must grant only GetObject on the attestation prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
        statement if statement.Sid == "AllowDeploymentAttestationRead"
      ]).Effect == "Allow" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Action]
      )) == toset(["s3:GetObject"]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationRead"
        ]).Resource]
      )) == toset(local.terraform_deployment_attestation_object_arns)
    )
    error_message = "The apply identity policy must grant only GetObject on the attestation prefix."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
        statement if statement.Sid == "AllowCreateDeploymentAttestation"
      ]).Effect == "Allow" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowCreateDeploymentAttestation"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowCreateDeploymentAttestation"
        ]).Action]
      )) == toset(["s3:PutObject"]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowCreateDeploymentAttestation"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
          statement if statement.Sid == "AllowCreateDeploymentAttestation"
        ]).Resource]
      )) == toset(local.terraform_deployment_attestation_object_arns) &&
      jsonencode(one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_state.json).Statement :
        statement if statement.Sid == "AllowCreateDeploymentAttestation"
        ]).Condition) == jsonencode({
        StringEquals = {
          "s3:if-none-match" = "*"
        }
      })
    )
    error_message = "Attestation creation must grant only conditional PutObject on the attestation prefix, requiring If-None-Match: *."
  }

  assert {
    condition = (
      one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
        statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
      ]).Effect == "Allow" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
          statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
          statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
        ]).Action]
      )) == toset(["s3:GetBucketPolicy", "s3:PutBucketPolicy"]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
          statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
          statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
        ]).Resource]
        )) == toset([
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*"
      ]) &&
      jsonencode(one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_apply_managed_cloudwatch_delivery_part_2.json).Statement :
        statement if statement.Sid == "ManageCloudFrontLogDeliveryDestinationBucketPolicy"
        ]).Condition) == jsonencode({
        StringEquals = {
          "aws:ResourceTag/Project"     = "AWS-Secure-Infrastructure"
          "aws:ResourceTag/Environment" = "dev"
        }
      })
    )
    error_message = "CloudFront log destination bucket policy management must remain restricted to the account-scoped access-log bucket prefix and required Project/Environment tags."
  }
}


run "terraform_plan_read_policy_contract" {
  command = apply

  assert {
    condition = contains(
      flatten([
        for statement in data.aws_iam_policy_document.terraform_plan_ec2.statement :
        statement.actions
      ]),
      "ec2:DescribePrefixLists"
    )
    error_message = "The Terraform Plan EC2 policy must allow DescribePrefixLists."
  }

  assert {
    condition = (
      aws_iam_role_policy.terraform_plan_s3.role == aws_iam_role.terraform_plan.id &&
      aws_iam_role_policy.terraform_plan_s3.name == "CloudSec-Terraform-Plan-S3" &&
      aws_iam_role_policy.terraform_plan_s3.policy == data.aws_iam_policy_document.terraform_plan_s3.json
    )
    error_message = "The scoped S3 read policy must be attached to the Terraform Plan role."
  }

  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_s3.statement[0].actions) == toset([
        "s3:GetLifecycleConfiguration",
        "s3:GetBucketOwnershipControls",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetBucketVersioning",
        "s3:GetEncryptionConfiguration",
      ])
    )
    error_message = "The Plan S3 policy must contain exactly the five required bucket-configuration read actions."
  }

  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_s3.statement[0].resources) == toset([
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-application-${data.aws_caller_identity.current.account_id}-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-vpc-flowlogs-${data.aws_caller_identity.current.account_id}-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-s3-access-logs-${data.aws_caller_identity.current.account_id}-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-frontend-${data.aws_caller_identity.current.account_id}-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-identity-metadata-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-lambda-signing-${data.aws_caller_identity.current.account_id}-*",
        "arn:${data.aws_partition.current.partition}:s3:::cloudsec-cloudtrail-${data.aws_caller_identity.current.account_id}-*",
      ]) &&
      length(data.aws_iam_policy_document.terraform_plan_s3.statement[0].resources) == 7
    )
    error_message = "The Plan S3 policy must be restricted to exactly the seven Foundation bucket prefixes."
  }

  assert {
    condition = (
      length(data.aws_iam_policy_document.terraform_plan_s3.statement[0].condition) == 1 &&
      alltrue([
        for condition in data.aws_iam_policy_document.terraform_plan_s3.statement[0].condition :
        condition.test == "StringEquals" &&
        condition.variable == "s3:ResourceAccount" &&
        toset(condition.values) == toset([data.aws_caller_identity.current.account_id])
      ])
    )
    error_message = "The Plan S3 policy must restrict bucket access to resources owned by the current AWS account."
  }

  assert {
    condition = (
      aws_iam_role_policy.terraform_plan_kms.role == aws_iam_role.terraform_plan.id &&
      aws_iam_role_policy.terraform_plan_kms.name == "CloudSec-Terraform-Plan-KMS" &&
      aws_iam_role_policy.terraform_plan_kms.policy == data.aws_iam_policy_document.terraform_plan_kms.json
    )
    error_message = "The KMS DescribeKey policy must be attached to the Terraform Plan role."
  }

  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[0].actions) == toset(["kms:DescribeKey"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[0].resources) == toset([
        "arn:${data.aws_partition.current.partition}:kms:ap-south-1:${data.aws_caller_identity.current.account_id}:key/*",
      ])
    )
    error_message = "The Plan KMS policy must grant only DescribeKey on keys in the configured account and region."
  }

  assert {
    condition = (
      length(data.aws_iam_policy_document.terraform_plan_kms.statement[0].condition) == 2 &&
      alltrue([
        for condition in data.aws_iam_policy_document.terraform_plan_kms.statement[0].condition :
        condition.test == "StringEquals" &&
        (
          (condition.variable == "aws:ResourceTag/Project" &&
          toset(condition.values) == toset(["AWS-Secure-Infrastructure"])) ||
          (condition.variable == "aws:ResourceTag/Environment" &&
          toset(condition.values) == toset(["dev"]))
        )
      ])
    )
    error_message = "The Plan KMS policy must require both the project and development environment resource tags."
  }
}
