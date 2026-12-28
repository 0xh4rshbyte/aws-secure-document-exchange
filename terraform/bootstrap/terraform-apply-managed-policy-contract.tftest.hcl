mock_provider "aws" {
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
}

run "apply_managed_policy_contract" {
  command = plan

  override_resource {
    target = aws_s3_bucket.terraform_state

    values = {
      arn = "arn:aws:s3:::cloudsec-tfstate-117088935455-320b6cbd29725ac3ec37c42dcd"
    }

    override_during = plan
  }







  assert {
    condition = alltrue([
      aws_iam_role_policy_attachment.terraform_apply_managed_state.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_pass_role.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_apigateway_part_1.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_apigateway_part_2.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_elbv2.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_autoscaling.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ssm.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ec2_part_1.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ec2_part_2.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ec2_part_3.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ec2_part_4.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_flow_logs_delivery.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_cloudwatch_delivery_part_1.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_cloudwatch_delivery_part_2.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_cloudtrail.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_cloudwatch_part_1.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_cloudwatch_part_2.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_sns.role == aws_iam_role.terraform_apply.name,
      aws_iam_role_policy_attachment.terraform_apply_managed_ecs.role == aws_iam_role.terraform_apply.name,
    ])
    error_message = "Every apply managed policy must be attached to the Terraform apply role."
  }
}
