# AWS Operator IAM Security Review

## 1. Scope and evidence

This review covers the administrative IAM identity used to manage the AWS Secure
Infrastructure Blueprint, the preserved operator policy snapshots, and the current
local proposed policy set.

It examines:
- The `CloudSecurityProjectAdmin` role and its trust relationship.
- Eight customer-managed operator policy snapshots exported during the IAM audit.
- The historical `AdministratorAccess` attachment observed in that audit.
- Terraform workload roles and their permissions boundaries.
- Separation of routine role management, role creation, OIDC administration,
  privileged maintenance, and teardown permissions.

The observed policy snapshots and local proposed policy documents are preserved under
`docs/security/iam/operator-policies/`. Their hashes and observed versions are recorded
in `EVIDENCE-MANIFEST.md`.

This is a configuration and policy review. It does not establish current live AWS
state, effective permissions, successful deployment, or successful teardown.

## 2. Observed operator identity

The preserved audit snapshot recorded the following arrangement:

| Property | Configuration in preserved audit snapshot |
|---|---|
| IAM user | `harsh-cloudsec-operator` |
| Assumed role | `CloudSecurityProjectAdmin` |
| Trust principal | Exact IAM user ARN |
| MFA requirement | `aws:MultiFactorAuthPresent = true` |
| Maximum session duration | 3,600 seconds |
| Permissions boundary | None observed |
| AWS-managed administrator policy | `AdministratorAccess` attached at export time |
| Customer-managed policies | Eight project policies observed |

The role trust policy's MFA condition is a positive control. The preserved snapshot
showed no permissions boundary on the operator role.

**State qualification:** At the time of the preserved audit export,
`AdministratorAccess` was attached. The user subsequently reported detaching it.
Current AWS state has not been re-exported as part of this local review, so the
detachment is reported rather than independently verified here.

## 3. Confirmed findings in the preserved audit snapshot

### 3.1 Role creation and trust modification

The observed `CloudSec-IAM-Lifecycle` v6 policy included `iam:CreateRole`,
`iam:PutRolePolicy`, and `iam:UpdateAssumeRolePolicy` for named project roles without
a mandatory `iam:PermissionsBoundary` condition on role creation.

Terraform declaring permissions boundaries does not itself force an IAM caller to
include the boundary when invoking `CreateRole`.

**Remediation direction:** separate role creation from routine role management.
Require each exact role ARN to be created with its corresponding approved boundary.
Keep trust-policy administration separate from routine lifecycle permissions.

### 3.2 GitHub deployment role and boundary administration

The observed lifecycle policy permitted management of the GitHub frontend deployment
role's trust policy, inline policies, and permissions boundary. It also permitted
modification of the dedicated frontend deployment boundary policy.

This combines control over a role with control over its permissions ceiling.

**Remediation direction:** separate routine role management, role creation, and
boundary-policy administration. Boundary changes require a separately reviewed
administrative process.

### 3.3 Operator role permissions boundary

The preserved snapshot showed no permissions boundary on `CloudSecurityProjectAdmin`.
MFA protects role assumption but does not itself constrain the permissions granted
after assumption.

An operator permissions boundary remains a separate hardening consideration. It
should be designed and tested against the complete administrative workflow.

## 4. Current local proposed policy set

The original ten proposal files are retained unchanged as historical local snapshots.
Five revised v2 files and two additional narrowly scoped policies are created by this
review. These are local proposals only; none is deployed by this activity.

| Policy document | Intended responsibility |
|---|---|
| `CloudSec-BoundaryAdministrator-PolicyCreation-proposed-v1.json` | Initial creation of the exact approved boundary policies |
| `CloudSec-IAM-Lifecycle-proposed-v11.json` | Routine lifecycle and inventory operations for existing project roles and related resources |
| `CloudSec-Monitoring-Audit-proposed-v1.json` | Project CloudTrail management |
| `CloudSec-Monitoring-EdgeSecurity-proposed-v2.json` | WAF, API Gateway association, CloudFront distribution/function, and CloudFront policy management excluding the three separated policy-deletion actions |
| `CloudSec-Monitoring-Observability-proposed-v2.json` | Foundation log groups, frontend log delivery, CloudWatch alarms, and metrics; excludes unused account-wide log resource policy permissions |
| `CloudSec-Monitoring-Security-proposed-v8.json` | Project monitoring and security operations |
| `CloudSec-TerraformProvisioner-OIDCProvider-proposed-v2.json` | GitHub OIDC provider creation and routine management, without provider deletion or thumbprint maintenance |
| `CloudSec-TerraformProvisioner-RoleGovernance-Core-proposed-v2.json` | Assignment of exact approved permissions boundaries to 16 core roles |
| `CloudSec-TerraformProvisioner-RoleGovernance-GitHub-proposed-v2.json` | Assignment of exact approved permissions boundaries to three GitHub integration roles |
| `CloudSec-TerraformProvisioner-TrustAdministration-proposed-v1.json` | Separately governed creation and trust-policy administration for the 19 approved roles |
| `CloudSec-TerraformProvisioner-Teardown-proposed-v1.json` | Separated deletion permissions for 19 roles, the GitHub OIDC provider, and three CloudFront policy resource types |
| `CloudSec-TerraformProvisioner-OIDCProvider-PrivilegedMaintenance-proposed-v1.json` | Thumbprint update for the exact GitHub OIDC provider |

### 4.1 OIDC provider controls

The revised OIDC creation statement uses the `bootstrap` Environment tag value and
allows the `ManagedBy` tag key in addition to Project, Environment, and Name. It
retains the exact provider ARN and the issuer restriction for
`token.actions.githubusercontent.com`.

Routine provider management retains tagging and client-ID list operations. Provider
deletion is separated into the teardown proposal; thumbprint updates are separated
into privileged maintenance. The Terraform bootstrap configuration remains the
declared owner of the provider.

The IAM action authorization model does not provide a client-ID condition in the
reviewed policy statement to restrict the add/remove client-ID actions to a particular
client ID. The Terraform declaration specifies `sts.amazonaws.com`; that configuration
does not create an IAM condition.

### 4.2 Role governance and teardown separation

The revised core and GitHub role-governance proposals retain 16 and three exact
`iam:PutRolePermissionsBoundary` statements, respectively. Each statement preserves
its exact role ARN and matching `ArnEquals` permissions-boundary ARN condition.

The 19 `iam:DeleteRole` statements are moved into the teardown proposal. This is a
separation of deletion permissions, not proof that the policy alone enables a complete
Terraform destroy workflow. Role cleanup can require additional permissions for
inline policies, attached policies, and instance profiles. Those dependencies must
be evaluated during a controlled teardown test before claiming teardown completeness.

### 4.3 Edge security and observability

The revised EdgeSecurity proposal removes only:
- `cloudfront:DeleteOriginAccessControl`
- `cloudfront:DeleteCachePolicy`
- `cloudfront:DeleteResponseHeadersPolicy`

Those actions are placed in the separate teardown proposal with their respective
CloudFront resource ARN patterns. The WAF association permission remains scoped to
the WAF Web ACL ARN, while `apigateway:SetWebACL` remains scoped to API Gateway stage
ARNs. These are distinct service actions and resource types.

The revised Observability proposal removes the account-wide
`logs:PutResourcePolicy` and `logs:DescribeResourcePolicies` statement because no
active Terraform resource or reference to those operations was identified in the
reviewed project configuration.

The delivery-source deletion resource is intentionally retained as the exact
delivery-destination ARN used by the reviewed authorization model. The existing
CloudWatch metric/alarm and nine foundation log-group scopes are otherwise retained.

## 5. Required validation and future migration sequence

All revisions described here are local policy proposals. Any future migration is a
separately approved IAM change.

Before migration:

1. Re-export all live policy versions and inspect current role attachments and trust.
2. Confirm the exact 19 Terraform role-to-boundary mappings against current Terraform
   source.
3. Review all boundary JSON documents against their Terraform policy resources.
4. Validate every proposed policy against the current AWS IAM Service Authorization
   Reference and IAM Access Analyzer.
5. Validate OIDC bootstrap ownership and provider tags against the bootstrap Terraform
   configuration.
6. Test role creation with the exact boundary and confirm omission or substitution of
   the boundary is denied.
7. Test that routine lifecycle permissions cannot alter trust policies, delete roles,
   or modify boundary policies beyond their explicitly reviewed scope.
8. Test privileged OIDC thumbprint maintenance separately from routine provider
   operations.
9. Review teardown dependencies, including role inline/attached policies and instance
   profiles, before any controlled destroy test.
10. Reconcile all operator policy attachments and run policy simulation and controlled
    non-production tests before any live transition.

Do not infer that the historical `AdministratorAccess` attachment is still present
or absent from the preserved export. Re-export current AWS state before relying on
any attachment claim. No AWS IAM changes are authorized by this review or by creation
of these local documents.

## 6. Other customer-managed policy observations

- `CloudSec-PassRole` uses exact role ARNs and `iam:PassedToService` conditions for
  intended AWS services. Preserve these service restrictions.
- `CloudSec-SSM-Signer` references a specific signing profile and version. Revalidate
  these identifiers if the signing infrastructure is recreated.
- `CloudSec-Identity-API-Data` scopes Cognito, API Gateway, and DynamoDB operations
  using resource and condition restrictions. Continue reviewing API Gateway tagging
  and VPC Link condition semantics.
- `CloudSec-Storage-KMS` constrains project storage and KMS operations using resource
  patterns, tags, and regional conditions. KMS key-policy and grant operations remain
  sensitive administrative capabilities.
- `CloudSec-Networking-Compute` includes regional EC2, VPC, Auto Scaling, and load
  balancing permissions. Resource-level and condition-key semantics for launch
  operations should be validated against actual AWS authorization behavior.
- `CloudSec-Monitoring-Security` contains CloudTrail and CloudFront management
  permissions. Global-service and resource-level authorization limitations require
  explicit acceptance and testing.
- `CloudSec-Serverless` scopes most Lambda, Scheduler, SQS, SNS, and ECR actions to
  project resources, but service-specific create and inventory operations still
  require careful review.

These are review observations, not assertions that every listed policy contains a
confirmed exploitable vulnerability.

## 7. Validation and deployment status

- Eight observed customer-managed policy snapshots are preserved as historical audit
  evidence.
- Ten original local proposed policy files are retained unchanged.
- Five revised v2 policy documents and two additional split policy documents are
  created locally.
- The revised core and GitHub role-governance documents retain 19 exact boundary
  assignment statements in total.
- The teardown proposal contains 19 role deletion statements, one OIDC provider
  deletion statement, and three CloudFront policy-resource deletion statements.
- The OIDC privileged-maintenance proposal contains only the exact provider
  thumbprint-update permission.
- The previous Access Analyzer zero-findings result applies only to the four older
  proposal documents listed in the historical evidence section of the manifest. It
  does not validate these revised proposals.
- Current proposed policy hashes are recorded in the evidence manifest.
- No AWS IAM policy, attachment, role, trust relationship, or permissions boundary
  was modified by this local documentation activity.
- Static policy review is not live infrastructure verification or deployment proof.

**Overall status:** Local proposal revision and evidence-manifest update complete
after successful script execution. AWS authorization validation, effective-permission
verification, migration, and controlled teardown testing remain pending.
