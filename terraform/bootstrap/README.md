# Terraform Bootstrap

This root owns foundational Terraform automation resources:

- Dedicated S3 remote-state bucket.
- S3 versioning, encryption, public-access blocking and TLS-only bucket policy.
- Shared GitHub Actions OIDC identity provider.

## State strategy

This root intentionally starts with local state because it creates the remote
state bucket itself. It must not configure its own S3 backend.

The five independent development roots use the S3 bucket created here.
Each root has a separate state object and native S3 lockfile:

| Root | State key |
|---|---|
| Foundation | `environments/dev/foundation/terraform.tfstate` |
| Boundary Administration | `environments/dev/boundary-administration/terraform.tfstate` |
| OIDC Administration | `environments/dev/oidc-administration/terraform.tfstate` |
| IAM Governance | `environments/dev/iam-governance/terraform.tfstate` |
| Workloads | `environments/dev/workloads/terraform.tfstate` |

The dedicated Terraform plan and apply roles are scoped to these five state
objects and their corresponding lockfiles. The plan role can read state and
manage lockfiles but cannot write state objects.

The bootstrap state must be preserved and backed up securely. Migrating this
root to remote state is a separate, explicitly approved operation.

## State bucket security decisions

The bootstrap state bucket uses SSE-S3 (`AES256`) rather than a
customer-managed KMS key. Versioning is enabled, all four S3 Block Public
Access controls are enabled, bucket ownership is enforced, and insecure
transport is explicitly denied by the bucket policy. Destruction through
Terraform is disabled with `force_destroy = false`.

The bucket intentionally has no S3 server access logging, event
notifications, cross-region replication or lifecycle expiration:

- A separate logging destination would introduce another bootstrap
  dependency. S3 request-level access-log evidence is therefore unavailable
  for this bucket.
- Event notifications are not required for Terraform state operations.
- Cross-region replication is outside the current single-region recovery
  design and would introduce additional resources and costs.
- Lifecycle expiration could remove recoverable Terraform state versions.

These decisions are recorded as accepted Checkov exceptions in
`docs/security/checkov-exceptions.md`. They are subject to reassessment
before production use and do not establish independent regional disaster
recovery or complete S3 request-level auditing.

## Initial execution

From this directory:

~~~bash
terraform init -backend=false -lockfile=readonly
terraform fmt -check
terraform validate
terraform test
~~~

These commands validate configuration locally. They do not provision AWS
resources.

## Ownership

The bootstrap root is the sole Terraform owner of the shared GitHub Actions
OIDC provider. The development roots must consume that provider through a
data source, not declare a second resource for it.

The dedicated Terraform plan and apply roles receive narrowly scoped access
to the five development state objects and lockfiles.
