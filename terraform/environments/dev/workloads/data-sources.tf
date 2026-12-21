data "aws_caller_identity" "current" {}

# Data sources required by workloads.

data "aws_acm_certificate" "internal_alb" {
  domain      = "alb.cloudsec.internal"
  statuses    = ["ISSUED"]
  most_recent = true
}

data "aws_region" "current" {}

data "aws_s3_object" "lambda_release_artifacts" {
  for_each = local.lambda_release_artifact_specs

  bucket = try(
    local.lambda_release_manifest.artifacts[each.key].bucket,
    ""
  )
  key = try(
    local.lambda_release_manifest.artifacts[each.key].key,
    ""
  )
  version_id = try(
    local.lambda_release_manifest.artifacts[each.key].version_id,
    ""
  )

  lifecycle {
    precondition {
      condition = try(
        local.lambda_release_manifest.schema_version == 1 &&
        local.lambda_release_manifest.account_id == data.aws_caller_identity.current.account_id &&
        local.lambda_release_manifest.region == data.aws_region.current.region &&
        can(regex("^[A-Za-z0-9._-]{1,128}$", local.lambda_release_manifest.release_id)) &&
        local.lambda_release_manifest.signing_profile_version_arn == var.signer_signing_profile_version_arn &&
        length(keys(local.lambda_release_manifest.artifacts)) == 5 &&
        local.lambda_release_manifest.artifacts[each.key].bucket == var.lambda_signing_artifacts_bucket_name &&
        can(regex(
          "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
          local.lambda_release_manifest.artifacts[each.key].signing_job_id
        )) &&
        local.lambda_release_manifest.artifacts[each.key].key == "${each.value.prefix}${local.lambda_release_manifest.release_id}/${local.lambda_release_manifest.artifacts[each.key].signing_job_id}.zip" &&
        local.lambda_release_manifest.artifacts[each.key].version_id != "" &&
        local.lambda_release_manifest.artifacts[each.key].source_object_version_id != "" &&
        can(regex("^[0-9a-f]{64}$", local.lambda_release_manifest.artifacts[each.key].source_sha256)) &&
        can(regex("^[0-9a-f]{64}$", local.lambda_release_manifest.artifacts[each.key].signed_sha256)) &&
        can(regex("^[A-Za-z0-9+/]{43}=$", local.lambda_release_manifest.artifacts[each.key].source_code_hash)) &&
        local.lambda_release_manifest.artifacts[each.key].signing_profile_version_arn == local.lambda_release_manifest.signing_profile_version_arn &&
        local.lambda_release_manifest.artifacts[each.key].signing_job_id != "",
        false
      )

      error_message = "Lambda release manifest failed account, region, profile, artifact identity, version, or digest validation."
    }
  }
}

data "aws_ssm_parameter" "amazon_linux_2023" {
  name = "/aws/service/ecs/optimized-ami/amazon-linux-2023/recommended/image_id"
}

data "aws_partition" "current" {}
