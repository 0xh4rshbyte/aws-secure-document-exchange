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
          Action   = "sts:GetCallerIdentity"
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

run "terraform_plan_iam_governance_assumption_policy" {
  command = apply

  assert {
    condition = (
      aws_iam_policy.terraform_plan_assume_iam_governance.name ==
      "CloudSec-Terraform-Plan-Assume-IAMGov" &&
      aws_iam_role_policy_attachment.terraform_plan_assume_iam_governance.role ==
      aws_iam_role.terraform_plan.name
    )
    error_message = "The dedicated IAM governance assumption policy must attach to the Terraform Plan executor."
  }

  assert {
    condition = (
      one(jsondecode(
        aws_iam_policy.terraform_plan_assume_iam_governance.policy
      ).Statement).Effect == "Allow" &&
      one(jsondecode(
        aws_iam_policy.terraform_plan_assume_iam_governance.policy
      ).Statement).Action == ["sts:AssumeRole"] &&
      one(jsondecode(
        aws_iam_policy.terraform_plan_assume_iam_governance.policy
      ).Statement).Resource == aws_iam_role.terraform_iam_governance_plan.arn
    )
    error_message = "The Plan assumption policy must allow only sts:AssumeRole on the exact IAM governance Plan role."
  }

}

run "terraform_state_policy_attachment" {
  command = apply

  assert {
    condition = (
      aws_iam_role_policy_attachment.terraform_plan_state_managed.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_state_managed.policy_arn == aws_iam_policy.terraform_plan_state_managed.arn &&
      aws_iam_role_policy_attachment.terraform_apply_managed_state.role == aws_iam_role.terraform_apply.name
    )
    error_message = "State policies must attach to their respective executor roles."
  }

  assert {
    condition = (
      aws_iam_policy.terraform_plan_state_managed.policy == data.aws_iam_policy_document.terraform_plan_state.json &&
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
      toset(local.terraform_deployment_attestation_listing_prefixes) == toset([
        "deployment-attestations/dev/foundation/*",
        "deployment-attestations/dev/boundary-administration/*",
        "deployment-attestations/dev/oidc-administration/*",
        "deployment-attestations/dev/iam-governance/*",
        "deployment-attestations/dev/workloads/*",
      ]) &&
      length(local.terraform_deployment_attestation_listing_prefixes) == 5 &&
      length(toset(local.terraform_deployment_attestation_listing_prefixes)) == 5
    )
    error_message = "Attestation listing prefixes must cover exactly the five independent development roots."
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
        Statement = [
          {
            Sid      = "AllowDeploymentAttestationRead"
            Effect   = "Allow"
            Action   = ["s3:GetObject"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/*"]
          },
          {
            Sid      = "AllowDeploymentAttestationPrefixListing"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
            Condition = {
              StringLike = {
                "s3:prefix" = [
                  "deployment-attestations/dev/foundation/*",
                  "deployment-attestations/dev/boundary-administration/*",
                  "deployment-attestations/dev/oidc-administration/*",
                  "deployment-attestations/dev/iam-governance/*",
                  "deployment-attestations/dev/workloads/*",
                ]
              }
            }
          },
        ]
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
        for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
        statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
      ]).Effect == "Allow" &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
        ]).Action),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
        ]).Action]
      )) == toset(["s3:ListBucket"]) &&
      toset(try(
        tolist(one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
        ]).Resource),
        [one([
          for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
          statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
        ]).Resource]
      )) == toset([aws_s3_bucket.terraform_state.arn]) &&
      jsonencode(one([
        for statement in jsondecode(data.aws_iam_policy_document.terraform_plan_state.json).Statement :
        statement if statement.Sid == "AllowDeploymentAttestationPrefixListing"
        ]).Condition) == jsonencode({
        StringLike = {
          "s3:prefix" = local.terraform_deployment_attestation_listing_prefixes
        }
      })
    )
    error_message = "Plan attestation listing must grant only ListBucket on the state bucket with exact root-prefix restrictions."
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
      toset(data.aws_iam_policy_document.terraform_plan_s3.statement[0].actions) == toset([
        "s3:ListBucket",
        "s3:GetBucketLocation",
        "s3:GetLifecycleConfiguration",
        "s3:GetBucketOwnershipControls",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetBucketVersioning",
        "s3:GetEncryptionConfiguration",
        "s3:GetBucketPolicy",
        "s3:GetBucketCORS",
        "s3:GetBucketLogging",
        "s3:GetBucketAcl",
        "s3:GetBucketWebsite",
        "s3:GetAccelerateConfiguration",
        "s3:GetBucketRequestPayment",
        "s3:GetReplicationConfiguration",
        "s3:GetBucketObjectLockConfiguration",
        "s3:GetBucketTagging",
      ])
    )
    error_message = "The Plan S3 policy must contain exactly the required bucket-configuration read actions."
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
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[0].actions) == toset([
        "kms:DescribeKey",
        "kms:GetKeyPolicy",
        "kms:GetKeyRotationStatus",
        "kms:ListResourceTags",
      ]) &&
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[0].resources) == toset([
        "arn:${data.aws_partition.current.partition}:kms:ap-south-1:${data.aws_caller_identity.current.account_id}:key/*",
      ])
    )
    error_message = "The Plan KMS policy must grant only DescribeKey, GetKeyPolicy, and GetKeyRotationStatus on project-owned keys in the configured account and region."
  }

  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[1].actions) ==
      toset(["kms:ListAliases"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_kms.statement[1].resources) ==
      toset(["*"])
    )
    error_message = "KMS ListAliases must use a separate wildcard-resource statement."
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
  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_ecs.statement[0].actions) ==
      toset(["ecs:DescribeClusters"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_ecs.statement[0].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:ecs:ap-south-1:${data.aws_caller_identity.current.account_id}:cluster/cloudsec-application-cluster",
      ])
    )
    error_message = "The Plan ECS policy must grant only DescribeClusters on the application cluster."
  }
  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_sqs.statement[0].actions) ==
      toset(["sqs:GetQueueAttributes"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_sqs.statement[0].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-scheduler-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-sync-failures",
      ]) &&
      toset(data.aws_iam_policy_document.terraform_plan_sqs.statement[1].actions) ==
      toset(["sqs:ListQueueTags", "sqs:GetQueueAttributes"]) &&
      length(data.aws_iam_policy_document.terraform_plan_sqs.statement[1].resources) == 10 &&
      toset(data.aws_iam_policy_document.terraform_plan_sqs.statement[1].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-cleanup-lambda-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-cleanup-scheduler-dlq",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-expiry-lambda-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-expiry-scheduler-dlq",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-finalization-lambda-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-finalization-scheduler-dlq",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-version-hygiene-lambda-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-document-version-hygiene-scheduler-dlq",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-scheduler-failures",
        "arn:${data.aws_partition.current.partition}:sqs:ap-south-1:${data.aws_caller_identity.current.account_id}:cloudsec-jwks-sync-failures",
      ])
    )
    error_message = "The Plan SQS policy must grant GetQueueAttributes only on the two JWKS queues and ListQueueTags on the ten approved project queues."
  }
  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_cognito.statement[0].actions) ==
      toset([
        "cognito-idp:DescribeUserPool",
        "cognito-idp:GetUserPoolMfaConfig",
        "cognito-idp:DescribeUserPoolClient",
        "cognito-idp:DescribeResourceServer",
        "cognito-idp:DescribeManagedLoginBranding",
        "cognito-idp:ListUserPoolClients",
        "cognito-idp:DescribeManagedLoginBrandingByClient",
      ]) &&
      toset(data.aws_iam_policy_document.terraform_plan_cognito.statement[0].resources) ==
      toset(["arn:aws:cognito-idp:ap-south-1:117088935455:userpool/ap-south-1_eynQPsZjE"])
    )
    error_message = "User-pool read permissions must remain scoped to the application user pool."
  }
  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_cognito.statement[1].actions) ==
      toset(["cognito-idp:DescribeUserPoolDomain"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_cognito.statement[1].resources) ==
      toset(["*"])
    )
    error_message = "Cognito domain discovery must use its required wildcard resource scope and no other action."
  }
  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_ecr.statement[0].actions) ==
      toset(["ecr:DescribeRepositories", "ecr:ListTagsForResource", "ecr:GetLifecyclePolicy"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_ecr.statement[0].resources) ==
      toset(["arn:${data.aws_partition.current.partition}:ecr:${var.aws_region}:${data.aws_caller_identity.current.account_id}:repository/cloudsec-document-api"])
    )
    error_message = "The Plan ECR policy must grant only DescribeRepositories on the document API repository."
  }

  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_dynamodb.statement[0].actions) ==
      toset([
        "dynamodb:DescribeTable",
        "dynamodb:DescribeContinuousBackups",
        "dynamodb:DescribeTimeToLive",
        "dynamodb:ListTagsOfResource",
      ]) &&
      toset(data.aws_iam_policy_document.terraform_plan_dynamodb.statement[0].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-audit-events-dev",
        "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-submissions-dev",
        "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-tenant-memberships-dev",
        "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-tenants-dev",
        "arn:${data.aws_partition.current.partition}:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/cloudsec-invitations-dev",
      ]) &&
      toset(data.aws_iam_policy_document.terraform_plan_secretsmanager.statement[0].actions) ==
      toset(["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_secretsmanager.statement[0].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:secretsmanager:${var.aws_region}:${data.aws_caller_identity.current.account_id}:secret:cloudsec/ecs/backend-tls-7samIF"
      ])
    )
    error_message = "DynamoDB and Secrets Manager Plan permissions must remain restricted to the five approved tables and exact ECS TLS secret."
  }


  assert {
    condition = (
      toset(data.aws_iam_policy_document.terraform_plan_signer.statement[0].actions) ==
      toset(["signer:GetSigningProfile"]) &&
      toset(data.aws_iam_policy_document.terraform_plan_signer.statement[0].resources) ==
      toset([
        "arn:${data.aws_partition.current.partition}:signer:ap-south-1:${data.aws_caller_identity.current.account_id}:/signing-profiles/cloudsec_lambda_*",
      ])
    )
    error_message = "The Plan Signer policy must allow only GetSigningProfile on the project Lambda signing-profile prefix."
  }

  assert {
    condition = (
      length(data.aws_iam_policy_document.terraform_plan_signer.statement[0].condition) == 2 &&
      alltrue([
        for condition in data.aws_iam_policy_document.terraform_plan_signer.statement[0].condition :
        condition.test == "StringEquals" &&
        (
          (condition.variable == "aws:ResourceTag/Project" &&
          toset(condition.values) == toset(["AWS-Secure-Infrastructure"])) ||
          (condition.variable == "aws:ResourceTag/Environment" &&
          toset(condition.values) == toset(["dev"]))
        )
      ])
    )
    error_message = "The Plan Signer policy must require both project and development environment resource tags."
  }
}


run "iam_governance_role_separation" {
  command = apply

  override_data {
    target = data.aws_iam_policy_document.terraform_apply_managed_iam_governance
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          [
            for sid in [
              "CreateApprovedBoundaryPolicies",
              "ManageApprovedBoundaryPolicyVersions",
              "TagApprovedBoundaryPolicies",
              "ReadApprovedGovernanceRoles",
              "ManageApprovedGovernanceRoles",
              "AttachOnlyApprovedAWSManagedPolicies",
              "CreateApprovedEC2SSMInstanceProfile",
              "AddApprovedRoleToEC2SSMInstanceProfile",
              "PassApprovedEC2SSMRoleToEC2",
              "RemoveRoleFromEC2SSMInstanceProfile",
              "ReadAndDeleteApprovedEC2SSMInstanceProfile",
              "TagApprovedEC2SSMInstanceProfile",
              ] : {
              Sid      = sid
              Effect   = "Allow"
              Action   = "iam:GetRole"
              Resource = "*"
            }
          ],
          flatten([
            for role_name in [for role_index in range(18) : "GovernanceRole${role_index + 1}"] : [
              for prefix in [
                "TagApprovedRole",
                "CreateApprovedRole",
                "SetMatchingBoundary",
                ] : {
                Sid      = "${prefix}${replace(replace(role_name, "-", ""), "_", "")}"
                Effect   = "Allow"
                Action   = "iam:GetRole"
                Resource = "*"
              }
            ]
          ])
        )
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_iam_governance_plan_trust
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect = "Allow"
          Action = "sts:AssumeRole"
          Principal = {
            AWS = "arn:aws:iam::123456789012:role/CloudSec-Terraform-Plan"
          }
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_iam_governance_apply_trust
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect = "Allow"
          Action = "sts:AssumeRole"
          Principal = {
            AWS = "arn:aws:iam::123456789012:role/CloudSec-Terraform-Apply"
          }
        }]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_iam_governance_plan_state
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Sid      = "AllowStateBucketLocation"
            Effect   = "Allow"
            Action   = ["s3:GetBucketLocation"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
          },
          {
            Sid      = "AllowScopedStateBucketListing"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
            Condition = {
              StringLike = {
                "s3:prefix" = [
                  "environments/dev/foundation/terraform.tfstate",
                  "environments/dev/boundary-administration/terraform.tfstate",
                  "environments/dev/oidc-administration/terraform.tfstate",
                  "environments/dev/iam-governance/terraform.tfstate",
                  "environments/dev/iam-governance/terraform.tfstate.tflock",
                ]
              }
            }
          },
          {
            Sid    = "AllowUpstreamAndGovernanceStateRead"
            Effect = "Allow"
            Action = ["s3:GetObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/foundation/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/boundary-administration/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/oidc-administration/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/iam-governance/terraform.tfstate",
            ]
          },
          {
            Sid    = "AllowGovernanceLockfileOperations"
            Effect = "Allow"
            Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/iam-governance/terraform.tfstate.tflock"
            ]
          },
          {
            Sid    = "AllowUpstreamDeploymentAttestationRead"
            Effect = "Allow"
            Action = ["s3:GetObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/foundation/*",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/boundary-administration/*",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/oidc-administration/*",
            ]
          },
          {
            Sid      = "AllowUpstreamAttestationPrefixListing"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
            Condition = {
              StringLike = {
                "s3:prefix" = [
                  "deployment-attestations/dev/foundation/*",
                  "deployment-attestations/dev/boundary-administration/*",
                  "deployment-attestations/dev/oidc-administration/*",
                ]
              }
            }
          },
        ]
      })
    }
  }

  override_data {
    target = data.aws_iam_policy_document.terraform_iam_governance_apply_state
    values = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = [
          {
            Sid      = "AllowStateBucketLocation"
            Effect   = "Allow"
            Action   = ["s3:GetBucketLocation"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
          },
          {
            Sid      = "AllowScopedStateBucketListing"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
            Condition = {
              StringLike = {
                "s3:prefix" = [
                  "environments/dev/foundation/terraform.tfstate",
                  "environments/dev/boundary-administration/terraform.tfstate",
                  "environments/dev/oidc-administration/terraform.tfstate",
                  "environments/dev/iam-governance/terraform.tfstate",
                  "environments/dev/iam-governance/terraform.tfstate.tflock",
                ]
              }
            }
          },
          {
            Sid    = "AllowUpstreamAndGovernanceStateRead"
            Effect = "Allow"
            Action = ["s3:GetObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/foundation/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/boundary-administration/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/oidc-administration/terraform.tfstate",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/iam-governance/terraform.tfstate",
            ]
          },
          {
            Sid    = "AllowGovernanceStateWrite"
            Effect = "Allow"
            Action = ["s3:PutObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/iam-governance/terraform.tfstate"
            ]
          },
          {
            Sid    = "AllowGovernanceLockfileOperations"
            Effect = "Allow"
            Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/environments/dev/iam-governance/terraform.tfstate.tflock"
            ]
          },
          {
            Sid    = "AllowUpstreamDeploymentAttestationRead"
            Effect = "Allow"
            Action = ["s3:GetObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/foundation/*",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/boundary-administration/*",
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/oidc-administration/*",
            ]
          },
          {
            Sid      = "AllowUpstreamAttestationPrefixListing"
            Effect   = "Allow"
            Action   = ["s3:ListBucket"]
            Resource = ["arn:aws:s3:::cloudsec-tfstate-117088935455-test"]
            Condition = {
              StringLike = {
                "s3:prefix" = [
                  "deployment-attestations/dev/foundation/*",
                  "deployment-attestations/dev/boundary-administration/*",
                  "deployment-attestations/dev/oidc-administration/*",
                  "deployment-attestations/dev/iam-governance/*",
                ]
              }
            }
          },
          {
            Sid    = "AllowGovernanceDeploymentAttestationRead"
            Effect = "Allow"
            Action = ["s3:GetObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/iam-governance/*"
            ]
          },
          {
            Sid    = "AllowCreateGovernanceDeploymentAttestation"
            Effect = "Allow"
            Action = ["s3:PutObject"]
            Resource = [
              "arn:aws:s3:::cloudsec-tfstate-117088935455-test/deployment-attestations/dev/iam-governance/*"
            ]
            Condition = {
              StringEquals = {
                "s3:if-none-match" = "*"
              }
            }
          },
        ]
      })
    }
  }

  assert {
    condition = (
      aws_iam_role.terraform_iam_governance_plan.name == "CloudSec-Terraform-IAMGov-Plan" &&
      aws_iam_role.terraform_iam_governance_apply.name == "CloudSec-Terraform-IAMGov-Apply" &&
      aws_iam_role.terraform_iam_governance_plan.permissions_boundary == aws_iam_policy.terraform_plan_boundary.arn &&
      aws_iam_role.terraform_iam_governance_apply.permissions_boundary == aws_iam_policy.terraform_apply_boundary.arn
    )
    error_message = "Governance Plan and Apply roles must retain their dedicated names and permissions boundaries."
  }

  assert {
    condition = (
      strcontains(
        aws_iam_role.terraform_iam_governance_plan.assume_role_policy,
        "arn:aws:iam::123456789012:role/CloudSec-Terraform-Plan"
      ) &&
      strcontains(
        aws_iam_role.terraform_iam_governance_apply.assume_role_policy,
        "arn:aws:iam::123456789012:role/CloudSec-Terraform-Apply"
      )
    )
    error_message = "Governance roles must trust only their corresponding Terraform executor roles."
  }

  assert {
    condition = (
      aws_iam_role_policy.terraform_iam_governance_plan_iam_read.role ==
      aws_iam_role.terraform_iam_governance_plan.id &&
      toset(flatten([
        for statement in jsondecode(
          aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy
        ).Statement : statement.Action
        ])) == toset([
        "iam:GetRole",
        "iam:ListRolePolicies",
        "iam:GetRolePolicy",
        "iam:ListAttachedRolePolicies",
        "iam:ListRoleTags",
        "iam:ListInstanceProfilesForRole",
        "iam:GetInstanceProfile",
      ])
    )
    error_message = "Governance Plan must receive only the explicitly approved IAM read actions."
  }

  assert {
    condition = (
      alltrue([
        for statement in jsondecode(
          aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy
        ).Statement :
        statement.Effect == "Allow" &&
        alltrue([for resource in statement.Resource : resource != "*"])
      ]) &&
      !strcontains(
        aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy,
        "iam:Create"
      ) &&
      !strcontains(
        aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy,
        "iam:Delete"
      ) &&
      !strcontains(
        aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy,
        "iam:Put"
      ) &&
      !strcontains(
        aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy,
        "iam:Attach"
      ) &&
      !strcontains(
        aws_iam_role_policy.terraform_iam_governance_plan_iam_read.policy,
        "iam:Detach"
      )
    )
    error_message = "Governance Plan IAM permissions must be resource-scoped and read-only."
  }

  assert {
    condition = (
      aws_iam_role_policy.terraform_iam_governance_plan_state.role ==
      aws_iam_role.terraform_iam_governance_plan.id &&
      aws_iam_role_policy.terraform_iam_governance_plan_state.policy ==
      data.aws_iam_policy_document.terraform_iam_governance_plan_state.json &&
      aws_iam_role_policy.terraform_iam_governance_apply_state.role ==
      aws_iam_role.terraform_iam_governance_apply.id &&
      aws_iam_role_policy.terraform_iam_governance_apply_state.policy ==
      data.aws_iam_policy_document.terraform_iam_governance_apply_state.json &&
      length(aws_iam_role_policy_attachment.terraform_iam_governance_apply_shards) ==
      length(aws_iam_policy.terraform_apply_iam_governance_shard) &&
      alltrue([
        for attachment in values(
          aws_iam_role_policy_attachment.terraform_iam_governance_apply_shards
        ) :
        attachment.role == aws_iam_role.terraform_iam_governance_apply.name
      ])
    )
    error_message = "Governance roles must receive their dedicated state policies, and only Governance Apply may receive the governance mutation shards."
  }

  assert {
    condition = (
      length(local.terraform_iam_governance_state_object_arns) == 4 &&
      length(toset(local.terraform_iam_governance_state_object_arns)) == 4 &&
      toset(local.terraform_iam_governance_state_keys) == toset([
        "environments/dev/foundation/terraform.tfstate",
        "environments/dev/boundary-administration/terraform.tfstate",
        "environments/dev/oidc-administration/terraform.tfstate",
        "environments/dev/iam-governance/terraform.tfstate",
      ]) &&
      length(local.terraform_iam_governance_state_lockfile_arns) == 1 &&
      local.terraform_iam_governance_state_listing_prefixes == [
        "environments/dev/foundation/terraform.tfstate",
        "environments/dev/boundary-administration/terraform.tfstate",
        "environments/dev/oidc-administration/terraform.tfstate",
        "environments/dev/iam-governance/terraform.tfstate",
        "environments/dev/iam-governance/terraform.tfstate.tflock",
      ] &&
      length(local.terraform_iam_governance_upstream_attestation_object_arns) == 3 &&
      length(local.terraform_iam_governance_own_attestation_object_arns) == 1 &&
      local.terraform_iam_governance_upstream_attestation_listing_prefixes == [
        "deployment-attestations/dev/foundation/*",
        "deployment-attestations/dev/boundary-administration/*",
        "deployment-attestations/dev/oidc-administration/*",
      ] &&
      local.terraform_iam_governance_own_attestation_listing_prefixes == [
        "deployment-attestations/dev/iam-governance/*",
      ]
    )
    error_message = "Governance state access must cover exactly its own state, three upstream states, its own lockfile, and the intended attestation prefixes."
  }

  assert {
    condition = (
      alltrue([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement.Effect == "Allow" &&
        alltrue([for resource in statement.Resource : resource != "*"])
      ]) &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAndGovernanceStateRead"
      ]).Action == ["s3:GetObject"] &&
      toset(one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAndGovernanceStateRead"
      ]).Resource) == toset(local.terraform_iam_governance_state_object_arns) &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowGovernanceLockfileOperations"
      ]).Resource == local.terraform_iam_governance_state_lockfile_arns &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamDeploymentAttestationRead"
      ]).Resource == local.terraform_iam_governance_upstream_attestation_object_arns &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
      ]).Action == ["s3:ListBucket"] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
      ]).Resource == [aws_s3_bucket.terraform_state.arn] &&
      jsonencode(one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_plan_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
        ]).Condition) == jsonencode({
        StringLike = {
          "s3:prefix" = local.terraform_iam_governance_upstream_attestation_listing_prefixes
        }
      }) &&
      !strcontains(
        data.aws_iam_policy_document.terraform_iam_governance_plan_state.json,
        "s3:PutObjectVersion"
      ) &&
      !strcontains(
        data.aws_iam_policy_document.terraform_iam_governance_plan_state.json,
        "s3:GetObjectVersion"
      )
    )
    error_message = "Governance Plan state access must be read-only for four state objects, operate only on its own lockfile, and read only upstream attestations."
  }

  assert {
    condition = (
      alltrue([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement.Effect == "Allow" &&
        alltrue([for resource in statement.Resource : resource != "*"])
      ]) &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowGovernanceStateWrite"
      ]).Action == ["s3:PutObject"] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowGovernanceStateWrite"
        ]).Resource == [
        "${aws_s3_bucket.terraform_state.arn}/${local.terraform_state_keys.iam_governance}"
      ] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAndGovernanceStateRead"
      ]).Action == ["s3:GetObject"] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowGovernanceLockfileOperations"
      ]).Resource == local.terraform_iam_governance_state_lockfile_arns &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamDeploymentAttestationRead"
      ]).Resource == local.terraform_iam_governance_upstream_attestation_object_arns &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
      ]).Action == ["s3:ListBucket"] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
      ]).Resource == [aws_s3_bucket.terraform_state.arn] &&
      jsonencode(one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowUpstreamAttestationPrefixListing"
        ]).Condition) == jsonencode({
        StringLike = {
          "s3:prefix" = concat(
            local.terraform_iam_governance_upstream_attestation_listing_prefixes,
            local.terraform_iam_governance_own_attestation_listing_prefixes
          )
        }
      }) &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowGovernanceDeploymentAttestationRead"
      ]).Resource == local.terraform_iam_governance_own_attestation_object_arns &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowCreateGovernanceDeploymentAttestation"
      ]).Action == ["s3:PutObject"] &&
      one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowCreateGovernanceDeploymentAttestation"
      ]).Resource == local.terraform_iam_governance_own_attestation_object_arns &&
      jsonencode(one([
        for statement in jsondecode(
          data.aws_iam_policy_document.terraform_iam_governance_apply_state.json
        ).Statement :
        statement if statement.Sid == "AllowCreateGovernanceDeploymentAttestation"
        ]).Condition) == jsonencode({
        StringEquals = {
          "s3:if-none-match" = "*"
        }
      }) &&
      !strcontains(
        data.aws_iam_policy_document.terraform_iam_governance_apply_state.json,
        "s3:GetObjectVersion"
      )
    )
    error_message = "Governance Apply may write only its own state and conditionally create its own attestation; all other state and attestation access must remain read-only and scoped."
  }

  assert {
    condition = (
      length(local.terraform_apply_iam_governance_source_sids) ==
      length(toset(local.terraform_apply_iam_governance_source_sids)) &&
      length(local.terraform_apply_iam_governance_sharded_sids) ==
      length(toset(local.terraform_apply_iam_governance_sharded_sids)) &&
      length(local.terraform_apply_iam_governance_source_sids) ==
      length(local.terraform_apply_iam_governance_sharded_sids) &&
      toset(local.terraform_apply_iam_governance_source_sids) ==
      toset(local.terraform_apply_iam_governance_sharded_sids)
    )
    error_message = "All original IAM governance statements must appear exactly once across the generated shards."
  }

  assert {
    condition = (
      length(local.terraform_apply_iam_governance_role_statement_bundles) ==
      length(local.terraform_apply_iam_governance_role_names) &&
      alltrue([
        for bundle in local.terraform_apply_iam_governance_role_statement_bundles :
        length(jsondecode(bundle)) == 3
      ])
    )
    error_message = "Every approved governance role must retain its complete three-statement permission bundle."
  }

  assert {
    condition = alltrue([
      for policy in values(local.terraform_apply_iam_governance_shards) :
      length(policy) <= 6144
    ])
    error_message = "Every generated IAM governance managed policy must remain within the 6144-character limit."
  }
}


run "terraform_plan_managed_policy_migration_contract" {
  command = apply

  assert {
    condition = (
      aws_iam_policy.terraform_plan_compute.policy == jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          jsondecode(data.aws_iam_policy_document.terraform_plan_apigateway.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_elbv2.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_autoscaling.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_ssm.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_ec2.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_ecs.json).Statement
        )
      }) &&
      aws_iam_policy.terraform_plan_observability.policy == jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          jsondecode(data.aws_iam_policy_document.terraform_plan_cloudwatch_delivery.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_cloudtrail.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_cloudwatch.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_sns.json).Statement
        )
      }) &&
      aws_iam_policy.terraform_plan_application.policy == jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          jsondecode(data.aws_iam_policy_document.terraform_plan_kms.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_signer.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_sqs.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_cognito.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_ecr.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_dynamodb.json).Statement,
          jsondecode(data.aws_iam_policy_document.terraform_plan_secretsmanager.json).Statement
        )
      }) &&
      aws_iam_policy.terraform_plan_storage.policy == data.aws_iam_policy_document.terraform_plan_s3.json &&
      aws_iam_policy.terraform_plan_state_managed.policy == data.aws_iam_policy_document.terraform_plan_state.json
    )
    error_message = "The five managed Plan policies must preserve their exact source policy statements."
  }

  assert {
    condition = (
      aws_iam_policy.terraform_plan_compute.name == "CloudSec-Terraform-Plan-Compute" &&
      aws_iam_policy.terraform_plan_observability.name == "CloudSec-Terraform-Plan-Observability" &&
      aws_iam_policy.terraform_plan_application.name == "CloudSec-Terraform-Plan-Application" &&
      aws_iam_policy.terraform_plan_storage.name == "CloudSec-Terraform-Plan-Storage" &&
      aws_iam_policy.terraform_plan_state_managed.name == "CloudSec-Terraform-Plan-State"
    )
    error_message = "The five managed Plan policies must retain their approved names."
  }

  assert {
    condition = (
      aws_iam_role_policy_attachment.terraform_plan_compute.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_compute.policy_arn == aws_iam_policy.terraform_plan_compute.arn &&
      aws_iam_role_policy_attachment.terraform_plan_observability.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_observability.policy_arn == aws_iam_policy.terraform_plan_observability.arn &&
      aws_iam_role_policy_attachment.terraform_plan_application.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_application.policy_arn == aws_iam_policy.terraform_plan_application.arn &&
      aws_iam_role_policy_attachment.terraform_plan_storage.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_storage.policy_arn == aws_iam_policy.terraform_plan_storage.arn &&
      aws_iam_role_policy_attachment.terraform_plan_state_managed.role == aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_state_managed.policy_arn == aws_iam_policy.terraform_plan_state_managed.arn
    )
    error_message = "All five managed policies must attach to the Terraform Plan role."
  }

  assert {
    condition = alltrue([
      for policy in [
        aws_iam_policy.terraform_plan_compute,
        aws_iam_policy.terraform_plan_observability,
        aws_iam_policy.terraform_plan_application,
        aws_iam_policy.terraform_plan_storage,
        aws_iam_policy.terraform_plan_state_managed,
      ] :
      length(policy.policy) <= 6144
    ])
    error_message = "Every managed Plan policy must remain within the 6144-character IAM policy limit."
  }

}

run "terraform_plan_iam_read_policy_contract" {
  command = apply

  assert {
    condition = (
      aws_iam_policy.terraform_plan_iam_read.name ==
      "CloudSec-Terraform-Plan-IAM-Read" &&
      aws_iam_role_policy_attachment.terraform_plan_iam_read.role ==
      aws_iam_role.terraform_plan.name &&
      aws_iam_role_policy_attachment.terraform_plan_iam_read.policy_arn ==
      aws_iam_policy.terraform_plan_iam_read.arn
    )
    error_message = "The dedicated IAM read policy must attach to the Terraform Plan executor."
  }

  assert {
    condition = (
      aws_iam_policy.terraform_plan_iam_read.policy ==
      data.aws_iam_policy_document.terraform_plan_iam_read.json &&
      toset(flatten([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement.actions
        ])) == toset([
        "iam:GetPolicy",
        "iam:GetPolicyVersion",
        "iam:ListOpenIDConnectProviders",
        "iam:GetOpenIDConnectProvider",
        "iam:GetRolePolicy",
        "cloudfront:DescribeFunction",
        "cloudfront:GetCachePolicy",
        "cloudfront:GetDistribution",
        "cloudfront:GetFunction",
        "cloudfront:GetOriginAccessControl",
        "cloudfront:GetResponseHeadersPolicy",
        "cloudfront:ListTagsForResource",
        "ecs:DescribeCapacityProviders",
        "ecs:DescribeServices",
        "lambda:GetCodeSigningConfig",
        "lambda:GetFunction",
        "lambda:GetFunctionCodeSigningConfig",
        "lambda:GetFunctionEventInvokeConfig",
        "lambda:ListVersionsByFunction",
        "lambda:ListTags",
        "logs:ListTagsForResource",
        "scheduler:GetSchedule",
        "wafv2:GetLoggingConfiguration",
        "wafv2:GetWebACL",
        "wafv2:GetWebACLForResource",
        "wafv2:ListTagsForResource",
      ])
    )
    error_message = "The Plan IAM read policy must contain exactly the declared read-only discovery actions."
  }

  assert {
    condition = (
      one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadProjectBoundaryPolicies"
      ]).effect == "Allow" &&
      toset(one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadProjectBoundaryPolicies"
      ]).actions) == toset(["iam:GetPolicy", "iam:GetPolicyVersion"]) &&
      toset(one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadProjectBoundaryPolicies"
        ]).resources) == toset([
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-Boundary-*",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubBackendImagePublishBoundary",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubFrontendDeployBoundary",
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/CloudSec-GitHubLambdaSigningBoundary",
      ])
    )
    error_message = "GetPolicy must be restricted to project boundary managed policies."
  }

  assert {
    condition = (
      one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ListAccountOIDCProviders"
      ]).effect == "Allow" &&
      toset(one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ListAccountOIDCProviders"
      ]).resources) == toset(["*"])
    )
    error_message = "OIDC provider listing must use its required wildcard resource scope."
  }

  assert {
    condition = (
      one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadGitHubOIDCProvider"
      ]).effect == "Allow" &&
      toset(one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadGitHubOIDCProvider"
      ]).actions) == toset(["iam:GetOpenIDConnectProvider"]) &&
      toset(one([
        for statement in data.aws_iam_policy_document.terraform_plan_iam_read.statement :
        statement if statement.sid == "ReadGitHubOIDCProvider"
        ]).resources) == toset([
        "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"
      ])
    )
    error_message = "GitHub OIDC provider reads must be restricted to the configured provider."
  }
}
