# Checkov Findings and Accepted Exceptions

**Project:** AWS Secure Infrastructure Blueprint  
**Document:** Checkov Findings and Accepted Exceptions  
**Version:** 2.3
**Review date:** 29 December 2026
**Status:** Exception register maintained. The latest post-archive local Checkov 3.4.3 validation scanned six roots: bootstrap and five extracted development roots. Aggregate result for the six active roots: 1,387 passed, 0 failed and 111 skipped. A separate full Terraform-directory scan identified five failures in the legacy monolith's optional frontend-hosting resources; these are tracked separately and are not included in the active-root result. These are scanner totals, not unique project-wide findings. The December 15, 2026 scan of the consolidated canonical root and five extracted roots is retained as historical evidence. The separate inline annotation inventory records 87 annotations across 32 unique rule IDs; it is not equivalent to the aggregate skipped-check count.

## Purpose

This document records Checkov findings that remain intentionally unresolved in the AWS Secure Infrastructure Blueprint.

Findings are not globally suppressed. They remain visible in security scans so their rationale and residual risks can be reviewed.

These decisions apply to this temporary demonstration environment. They are not blanket approvals for production deployments.

## 1. KMS key policy findings

Affected checks:
- CKV_AWS_356
- CKV_AWS_109
- CKV_AWS_111

Affected policy documents:
- `aws_iam_policy_document.application_kms`
- `aws_iam_policy_document.waf_logs`
- `aws_iam_policy_document.cloudtrail_kms`

Rationale:

The KMS key policies include an account-root principal statement with `kms:*`. This follows the standard AWS KMS account-level delegation model, allowing IAM policies in the account to delegate access to the key.

The `Resource = "*"` in a KMS key policy applies to the key associated with that policy. It does not independently grant every IAM identity access.

The service-principal statements are separately scoped to their intended services and, where applicable, their encryption contexts.

Decision:

Retain these statements. Review effective IAM permissions and key access before production use.

## 2. ALB Security Group Ingress Exception

Affected check:
- CKV_AWS_260

Affected resource:
- `aws_vpc_security_group_ingress_rule.alb_from_vpc_link`

Rationale:

The internal Application Load Balancer accepts inbound TCP port 443 traffic exclusively from the API Gateway VPC Link security group.

The Checkov policy does not correctly recognize the `referenced_security_group_id` attribute used by this standalone security group ingress rule.

The rule does not permit public CIDR-based ingress.

The network path is restricted through security-group references:

- API Gateway VPC Link security group → internal ALB, TCP 443.
- Internal ALB security group → ECS task security group, TCP 8080.
- ECS task security group accepts traffic only from the ALB security group.

Decision:

Retain the security-group-referenced ingress rule. Do not broaden ingress to public CIDR ranges to satisfy the scanner.

## 3. S3 encryption findings

Affected check:
- CKV_AWS_145

Affected resources:
- `aws_s3_bucket.vpc_flow_logs`
- `aws_s3_bucket.s3_access_logs`

### VPC Flow Logs bucket

Encryption:
- SSE-S3 (`AES256`)

Rationale:

The VPC Flow Logs bucket uses SSE-S3 for encryption at rest.

AWS supports SSE-S3 and SSE-KMS for VPC Flow Logs delivered to S3. A customer-managed KMS key would introduce additional key-policy configuration, service permissions and recurring KMS costs.

The current demonstration environment does not require customer-managed encryption keys for network flow logs.

### S3 server access logs destination bucket

Encryption:
- SSE-S3 (`AES256`)

Rationale:

The S3 server access logging destination bucket uses SSE-S3.

AWS requires the destination bucket to use SSE-S3 default encryption for S3 server access logging. SSE-KMS default encryption is not supported for this destination.

Using SSE-KMS here could prevent successful delivery of server access logs.

### Encryption architecture

The application data bucket and CloudTrail bucket separately use SSE-KMS with customer-managed KMS keys.

This provides differentiated encryption controls according to the storage purpose and service compatibility requirements.

Decision:

Retain SSE-S3 for both logging buckets.

Do not change their encryption configuration solely to satisfy CKV_AWS_145.

Reassess encryption requirements, key-management boundaries and service compatibility before production deployment.

### CKV_AWS_144 — S3 cross-region replication

**Affected resources:**
- `aws_s3_bucket.application`
- `aws_s3_bucket.cloudtrail`
- `aws_s3_bucket.vpc_flow_logs`
- `aws_s3_bucket.s3_access_logs`

**Decision:** Accepted exception.

The project intentionally uses a single-region architecture in `ap-south-1`. Cross-region replication is not configured for the four S3 buckets.

The application infrastructure, DynamoDB tables, KMS keys and networking are also deployed within the same region. Replicating S3 objects independently would not provide complete disaster recovery for the application.

Enabling cross-region replication would introduce additional destination storage, replication requests, inter-region data transfer costs, IAM permissions and, for SSE-KMS encrypted objects, additional KMS configuration and permissions.

The additional complexity and cost are not justified by the current development environment's availability and disaster-recovery requirements.

**Compensating controls:**
- S3 versioning is enabled on all four buckets.
- All buckets enforce private access through S3 Block Public Access.
- Server-side encryption is configured for all buckets.
- Lifecycle policies manage object retention and incomplete multipart uploads.
- CloudTrail provides centralized AWS API activity auditing.
- Dedicated buckets separate application documents, CloudTrail records, VPC Flow Logs and access logs.

**Limitations:**
- The architecture does not provide cross-region S3 disaster recovery.
- A regional outage can make the affected S3 data unavailable until the region recovers.
- Versioning does not provide independent protection against all account-level or privileged deletion scenarios.
- Replication into a separate account and region has not been implemented.

**Reconsider when:** Business continuity requirements, regional disaster-recovery objectives, regulatory obligations, or independent audit-log preservation requirements justify a multi-region or cross-account storage architecture.

### Bootstrap Terraform state bucket

Affected resource:
- `aws_s3_bucket.terraform_state` in `terraform/bootstrap/state-bucket.tf`

Accepted Checkov exceptions:

| Check | Decision | Rationale |
|---|---|---|
| CKV_AWS_145 | Retain SSE-S3 | SSE-S3 provides encryption at rest without introducing a customer-managed KMS dependency into the root responsible for creating foundational state infrastructure. |
| CKV2_AWS_62 | No event notifications | Terraform state operations do not require S3 event notifications. No event-driven consumer is configured for this bucket. |
| CKV_AWS_144 | No cross-region replication | The current bootstrap design does not provide independent regional disaster recovery. Replication would introduce another bucket, permissions, storage and transfer costs. |
| CKV_AWS_18 | No server access logging | A separate log destination would introduce another bootstrap dependency. This bucket therefore lacks S3 server-access-log evidence. |
| CKV2_AWS_61 | No lifecycle expiration | Expiring current or noncurrent state versions could remove recoverable Terraform state. Version retention is intentional. |

Existing security controls:

- SSE-S3 (`AES256`) default encryption.
- S3 versioning enabled.
- All four S3 Block Public Access controls enabled.
- Bucket-owner-enforced object ownership.
- Explicit bucket-policy denial of insecure transport.
- `force_destroy = false`.

Residual risks and limitations:

- SSE-S3 does not provide customer-managed key ownership or independent key-policy controls.
- Without server access logging, this bucket lacks that additional S3 request-level audit source.
- Without cross-region replication, versioning does not protect against every regional failure or loss of the bucket.
- Retained object versions require deliberate backup, recovery and storage-management procedures.

Decision:

Retain the current configuration for the bootstrap environment. Do not introduce KMS, replication, logging dependencies or lifecycle expiration solely to eliminate scanner findings.

Review triggers:

- Production deployment or a change in state-data classification.
- Requirements for independently managed encryption keys.
- Formal regional disaster-recovery objectives.
- A dedicated audit-log destination becoming available.
- A documented state backup and recovery policy.

These are accepted exceptions, not claims that the corresponding controls are implemented.

## 5. S3 event notifications

Affected check:
- CKV2_AWS_62

Affected resources:
- Application S3 bucket
- VPC Flow Logs bucket
- S3 access logs bucket
- CloudTrail bucket
- Identity metadata bucket (`aws_s3_bucket.identity_metadata`)

Rationale:

The current project does not require event-driven S3 processing.

No Lambda, SQS, or SNS workflow depends on S3 object-created notifications.

The CloudTrail SNS topic is used for CloudTrail log-delivery notifications; it does not require S3 event notifications.

Decision:

Do not add unused event notifications solely to satisfy the scanner. Reassess if an event-driven workflow is introduced.

## 6. WAF managed-rule coverage

Affected check:
- CKV2_AWS_76

Affected resource:
- `aws_lb.application`

Policy implementation reviewed:
- Checkov 3.4.3
- `ALBWebACLConfiguredWIthLog4jVulnerability.json`

The ALB is associated with a regional WAFv2 Web ACL.

The Web ACL includes:
- `AWSManagedRulesKnownBadInputsRuleSet`
- `AWSManagedRulesAnonymousIpList`
- `AWSManagedRulesCommonRuleSet`
- A custom API rate-based rule scoped to `/api/v1/`

The installed Checkov policy requires:
- `AWSManagedRulesKnownBadInputsRuleSet`
- `AWSManagedRulesAnonymousIpList`

Despite its Log4j-related description, CKV2_AWS_76 checks for the presence of these managed rule groups. It does not independently verify comprehensive Log4j protection.

The Anonymous IP List managed rule group can block traffic originating from known anonymizing services, including certain VPNs, proxies and hosting providers.

This can affect legitimate users accessing the application through those networks.

Decision:

Retain the current managed-rule configuration for the development environment.

Before production deployment:
- Test legitimate access through expected VPN and proxy paths.
- Review managed-rule metrics and sampled requests.
- Evaluate false positives and consider rule exclusions where justified.
- Validate protection against the application's actual threat model.

Checkov currently passes CKV2_AWS_76. This confirms the policy's required rule-group presence, not comprehensive WAF effectiveness.

## 7. Review requirements

Before production use:

- Review KMS key policies and effective IAM permissions.
- Evaluate backend encryption between the ALB and EC2.
- Evaluate cross-region backup and replication requirements.
- Assess S3 event-driven monitoring requirements.
- Evaluate WAF managed-rule coverage and false-positive impact.
- Review all accepted findings against the production threat model.
- Consider a separate security/log archive account and cross-account log isolation.

## 8. Scope and limitations

These are documented risk decisions for a temporary portfolio demonstration.

They do not establish that the configuration is production-ready.

Checkov findings must remain visible during future scans. Any change to an accepted exception must be supported by an updated security review.

---

## DynamoDB Encryption Configuration

The three application DynamoDB tables use the project's application
customer-managed KMS key:

- `aws_dynamodb_table.submissions`
- `aws_dynamodb_table.tenant_memberships`
- `aws_dynamodb_table.audit_events`

Their Terraform `server_side_encryption` blocks explicitly reference
`aws_kms_key.application.arn`.

The application key has key rotation enabled and is governed by the
project's KMS key policy and IAM permissions.

**CKV_AWS_119 is not an accepted exception for these tables.**
The previous documentation describing AWS-owned-key encryption was
outdated and has been removed.

---

## JWKS Metadata Bucket — Additional Findings

### CKV_AWS_145 — Customer-managed KMS encryption

Affected resource:
- `aws_s3_bucket.identity_metadata`

Decision: Accepted exception.

The bucket stores public Cognito JWKS metadata. These public signing keys are not confidential credentials or private key material.

SSE-S3 provides encryption at rest without introducing an additional KMS dependency.

The integrity and availability of the JWKS document are more important than confidentiality of its public contents.

Controls:
- S3 Block Public Access enabled.
- BucketOwnerEnforced ownership controls.
- Versioning enabled.
- TLS-only bucket policy.
- EC2 read permission restricted to the exact JWKS object.
- Lambda write permission restricted to the exact JWKS object.

Retain SSE-S3.

### CKV_AWS_144 — Cross-region replication

Affected resource:
- `aws_s3_bucket.identity_metadata`

Decision: Accepted exception.

The metadata bucket follows the project's single-region development architecture.

The JWKS document can be regenerated by the synchronization Lambda from Cognito's public JWKS endpoint.

Versioning provides recovery from some accidental object updates, but does not provide regional disaster recovery.

Reassess independent regional recovery requirements before production deployment.

### CKV2_AWS_62 — S3 event notifications

Affected resource:
- `aws_s3_bucket.identity_metadata`

Decision: Accepted exception.

The JWKS synchronization process is initiated by EventBridge Scheduler. It does not depend on S3 object-created notifications.

Adding notifications would not improve the current synchronization design.

---

## JWKS Lambda Security Findings

### CKV_AWS_158 — CloudWatch Logs KMS encryption

Affected resource:
- `aws_cloudwatch_log_group.jwks_sync`

Decision: Accepted development exception.

The JWKS Lambda log group uses CloudWatch Logs encryption at rest with AWS-managed service encryption rather than a dedicated customer-managed KMS key.

The function logs operational synchronization information. It does not intentionally log JWTs, private signing keys, passwords or other application secrets.

A dedicated CMK would add key-policy configuration and operational dependencies for this low-sensitivity operational log group.

Reassess customer-managed encryption requirements before production deployment.

### CKV_AWS_338 — Log retention below one year

Affected resource:
- `aws_cloudwatch_log_group.jwks_sync`

Configured retention:
- 30 days.

Decision: Accepted development exception.

The JWKS Lambda log group contains operational execution logs rather than the authoritative application audit trail.

A 30-day retention period is sufficient for initial development troubleshooting while limiting log storage costs.

This does not replace the project's longer-term CloudTrail and application audit-event retention strategy.

Reassess retention against production incident investigation and compliance requirements.

### CKV_AWS_116 — Lambda Dead Letter Queue

Affected resource:
- `aws_lambda_function.jwks_sync`

Decision: Retain the configured asynchronous failure destination.

The Lambda asynchronous invocation configuration specifies an SQS failure destination through `aws_lambda_function_event_invoke_config.jwks_sync`.

The configuration also defines bounded asynchronous retries and event-age limits.

Checkov continues to report CKV_AWS_116 because its DLQ check does not necessarily recognize Lambda asynchronous failure destinations as equivalent to the function-level dead-letter configuration.

The configured SQS destination captures failed asynchronous invocation records and provides a mechanism for later investigation.

Do not add a duplicate failure mechanism solely to clear the finding. Verify actual failure delivery in AWS after deployment.

### CKV_AWS_117 — Lambda VPC attachment

Affected resource:
- `aws_lambda_function.jwks_sync`

Decision: Accepted architectural exception.

The synchronization Lambda intentionally runs outside the VPC.

It retrieves the public Cognito JWKS document over HTTPS. Keeping it outside the VPC avoids requiring NAT Gateway or another outbound internet connectivity mechanism.

The Lambda does not need private access to application resources other than its narrowly scoped S3 permissions.

Its execution role restricts S3 access to the designated JWKS object and limits other AWS permissions to logging, metrics and failure delivery.

Do not attach this Lambda to the VPC without first designing and validating an alternative outbound connectivity architecture.

### CKV_AWS_173 — Lambda environment variable encryption

Affected resource:
- `aws_lambda_function.jwks_sync`

Decision: Accepted exception.

The configured environment variables contain resource identifiers and configuration values:
- Cognito User Pool ID.
- JWKS metadata bucket name.
- CloudWatch metric namespace.

No passwords, access keys, tokens or other application secrets are stored in these variables.

The environment variables do not contain confidential authentication material requiring an additional customer-managed encryption key.

Reassess if secrets are introduced in future versions.

### CKV_AWS_50 — X-Ray tracing

Affected resource:
- `aws_lambda_function.jwks_sync`

Decision: Deferred.

Active X-Ray tracing is not currently required for the small scheduled synchronization function.

CloudWatch logs, Lambda execution metrics and failure alarms provide the initial operational visibility required by this development environment.

Reassess distributed tracing if the synchronization workflow becomes more complex or production observability requirements justify it.

### CKV_AWS_272 — Lambda code signing

Affected resource:
- `aws_lambda_function.jwks_sync`

Decision: Deferred to controlled artifact release and deployment.

The project has implemented GitHub Actions CI workflows and Lambda packaging. However, the existence of CI packaging and Lambda code-signing infrastructure does not establish that the complete release process builds, signs, publishes and deploys trusted artifacts through an enforced pipeline.

A manual Terraform AWS deployment workflow is defined, but remote workflow execution and AWS deployment have not been verified. The current project validation also does not establish verified end-to-end artifact-signing enforcement.

Before production deployment:
- Integrate artifact signing into the controlled release process.
- Restrict accepted signing profiles and publishers.
- Verify that Lambda code-signing enforcement is enabled for the deployed function.
- Validate the complete build-to-deployment artifact chain.
- Retain signing and deployment evidence.

### CKV_AWS_297 — EventBridge Scheduler encryption

Affected resource:
- `aws_scheduler_schedule.jwks_sync`

Decision: Accepted development exception.

The schedule target input contains an empty JSON object and does not carry credentials, tokens or confidential application data.

The schedule does not currently require a dedicated customer-managed KMS key for payload confidentiality.

Reassess if sensitive schedule input or production-specific encryption requirements are introduced.

## API Gateway, ALB and S3 Lifecycle Exceptions

### CKV2_AWS_20 — ALB HTTPS redirection

Affected resource:
- `aws_lb.application`

Decision: Accepted architectural exception.

The application load balancer is internal and deployed in private subnets. It accepts traffic only from the API Gateway VPC Link security group. The current Terraform configuration defines an HTTPS listener on port 443 and does not define a separate HTTP listener requiring redirection.

This source configuration supersedes the earlier HTTP-listener rationale. Live listener behavior and certificate validity remain unverified until deployment.

### CKV2_AWS_51 — API Gateway client certificate

Affected resource:
- `aws_api_gateway_stage.application`

Decision: Deferred.

This Checkov policy requires an API Gateway client certificate for authentication to the backend. It does not check browser-to-API mutual TLS.

The current Terraform configuration uses an HTTPS listener on the internal ALB for the VPC Link integration. Cognito authorizes API callers through the API Gateway Cognito authorizer. This does not establish mutual TLS or certificate-based backend client authentication; those controls require separate review if mandated by deployment security requirements.

### CKV2_AWS_53 — API Gateway request validation

Affected resources:
- `aws_api_gateway_method.proxy`
- `aws_api_gateway_method.root`
- `aws_api_gateway_method.proxy_options`
- `aws_api_gateway_method.root_options`

Decision: Accepted architectural exception for methods without applicable request parameters.

The proxy method uses an API Gateway request validator to validate request parameters.

The root method has no path parameters requiring API Gateway validation. FastAPI and Pydantic perform application-level input validation.

The OPTIONS methods use MOCK integrations for CORS preflight and do not forward requests to the backend.

These exceptions do not replace application-level request validation.

### CKV_AWS_103 — ALB TLS policy

Affected resource:
- Internal ALB HTTPS listener.

Decision: The previous HTTP-listener exception is superseded by the current Terraform configuration.

The internal ALB listener is now configured for HTTPS on port 443 with `ELBSecurityPolicy-TLS13-1-2-2021-06`. The target group is configured for HTTPS on port 8080. This is source-configuration evidence only; live certificate validity and listener behavior have not been verified.

Re-run Checkov against the current Terraform roots and remove this exception from any active suppression configuration if it is no longer reported.

### CKV_AWS_120 — API Gateway response caching

Affected resource:
- `aws_api_gateway_stage.application`

Decision: Accepted architectural exception.

API Gateway response caching is intentionally disabled for the authenticated multi-tenant document API.

Tenant-scoped authorization, document permissions, frequently changing membership records and document states make shared response caching an unnecessary data-isolation and staleness risk.

Disabling caching also avoids additional API Gateway cache charges.

Retain the current configuration unless a future caching design can demonstrate safe tenant isolation and authorization-aware cache behavior.

### CKV_AWS_225 — API Gateway method caching

Affected resource:
- `aws_api_gateway_method_settings.application`

Decision: Accepted architectural exception.

Method-level caching is intentionally disabled.

Authorization and document-access decisions must be evaluated against current application state. Cached responses could otherwise become stale or incorrectly scoped.

Retain the current configuration.

### CKV_AWS_237 — API Gateway replacement lifecycle

Affected resource:
- `aws_api_gateway_rest_api.application`

Decision: Accepted architectural exception.

The REST API currently has no custom domain or API mapping.

Replacing the REST API changes its execute-api endpoint. Enabling `create_before_destroy` alone cannot guarantee endpoint continuity.

Reconsider when a stable custom-domain deployment strategy is implemented.

### CKV_AWS_300 — S3 incomplete multipart upload lifecycle

Affected resource:
- `aws_s3_bucket_lifecycle_configuration.lambda_signing_artifacts`

Decision: Existing lifecycle configuration satisfies the underlying requirement.

Both unsigned and signed Lambda artifact lifecycle rules explicitly abort incomplete multipart uploads after seven days.

The Checkov suppression records that the required cleanup configuration is already present. No additional lifecycle rule is necessary solely to satisfy the scanner.

Retain the existing lifecycle configuration and verify its behavior after deployment.

### CKV_AWS_378 — ALB target transport encryption

Status: Superseded; no longer an active Checkov exception.

The previous HTTP transport rationale is obsolete. Both the canonical
configuration and extracted workloads root configure the ALB target group
to use HTTPS on TCP port 8080, with HTTPS health checks.

The ECS task security group accepts this traffic only from the ALB security
group. Tasks do not receive public ingress.

Validation evidence:
- Canonical root scan: 2 passed, 0 failed, 0 skipped.
- Workloads root scan: 1 passed, 0 failed, 0 skipped.
- Checkov version: 3.4.3.
- Check: `CKV_AWS_378`.

These results establish that both Terraform target-group configurations pass
the Checkov policy. They do not establish deployed certificate validity,
target health or end-to-end TLS enforcement.

Retain this entry as historical rationale. Do not count it as an active
exception unless a future scan or configuration change identifies a new
finding.

### CKV_AWS_73 — API Gateway X-Ray tracing

Affected resource:
- `aws_api_gateway_stage.application`

Decision: Deferred.

API Gateway X-Ray tracing is disabled because the FastAPI application does not currently have distributed tracing instrumentation.

Current observability includes:
- API Gateway access logs.
- API Gateway integration latency metrics.
- CloudWatch alarms.
- CloudTrail.
- AWS WAF logs.

Reconsider when application-level distributed tracing instrumentation and end-to-end trace propagation are implemented.

---

## Trivy Configuration Scan — Accepted Findings

### Scan details

Scanner: Trivy 0.76.2

Command:

`trivy config --tf-vars terraform/legacy/dev-monolith/terraform.tfvars --format table terraform/legacy/dev-monolith`

Scan scope:
- Historical monolithic Terraform configuration in `terraform/legacy/dev-monolith`.
- 9 configuration files detected in that historical scan.
- Terraform variable values supplied through the archived `terraform.tfvars`.
- This command documents the historical scan and is not the current CI scan scope.

Latest recorded result — 2026-11-27:
- 13 misconfigurations.
- 1 CRITICAL internal HTTP transport finding.
- 3 HIGH S3 encryption findings.
- 9 LOW configuration findings.

This is a historical scan result from 2026-11-27. The Terraform configuration was subsequently changed to use HTTPS for VPC Link-to-ALB and ALB-to-ECS target traffic. The historical result is not evidence that the current configuration still uses HTTP. A fresh Trivy configuration scan is required to verify whether the finding is resolved. Live TLS behavior remains unverified until deployment.

The three HIGH S3 findings concern buckets intentionally configured
with SSE-S3 rather than dedicated customer-managed KMS keys. Their
individual architectural justifications are documented below.

The LOW findings remain visible in scanner output and are not treated
as automatically resolved. Their severity does not independently
establish exploitability.

The earlier nine-finding result is historical evidence and must not
be confused with this latest recorded scan.

These decisions are not globally suppressed scanner checks.

### 1. AWS-0053 — Public Application Load Balancer

Status: Superseded by the current network architecture.

The earlier Trivy finding described an internet-facing Application Load Balancer with `internal = false`.

The current Terraform configuration uses:

- `internal = true`.
- Private subnets in two Availability Zones.
- An HTTPS listener on TCP 443, with ingress restricted to the API Gateway VPC Link security group.
- HTTPS ALB target traffic to ECS task IP addresses on TCP 8080.
- No public ALB ingress.
- Public HTTPS termination at Regional API Gateway.

The earlier public ALB finding must not be treated as a current accepted exposure. The current Terraform source reflects the corrected internal ALB configuration; confirm it through a fresh Trivy scan and deployment testing.

Both internal transport legs are configured for HTTPS. Live certificate validity and end-to-end enforcement remain unverified until deployment.

### 2. AWS-0066 — Lambda Active Tracing Disabled

Severity: LOW

Affected resources:
- `aws_lambda_function.document_cleanup`
- `aws_lambda_function.document_expiry`
- `aws_lambda_function.document_finalization`
- `aws_lambda_function.document_version_hygiene`
- `aws_lambda_function.jwks_sync`

Finding:

The five Lambda functions do not have active AWS X-Ray tracing enabled.

Decision: Accepted development exception.

Active tracing is deferred to control development-environment costs and operational complexity.

The current scheduled Lambda workflows have CloudWatch logging, execution metrics, alarms and asynchronous failure destinations where applicable.

These provide the initial operational visibility required by the development environment.

Limitations:
- Distributed traces are unavailable.
- End-to-end request and service dependency analysis is limited.
- Diagnosing complex latency and cross-service execution problems may require additional investigation through logs and metrics.

Reconsider when:

The application moves toward production, workflows become more complex, or incident investigation and performance monitoring requirements justify distributed tracing.

### 3. AWS-0132 — S3 Customer-Managed KMS Encryption

Severity: HIGH

Affected resources:
- `aws_s3_bucket.identity_metadata`
- `aws_s3_bucket.lambda_signing_artifacts`
- `aws_s3_bucket.vpc_flow_logs`

Finding:

The three buckets use SSE-S3 (`AES256`) rather than SSE-KMS with a customer-managed KMS key.

Decision: Accepted encryption-design exception.

#### Identity metadata bucket

Resource:
- `aws_s3_bucket.identity_metadata`

The bucket stores public Cognito JWKS metadata.

The signing keys contained in the JWKS document are public verification keys, not private signing keys or confidential credentials.

SSE-S3 provides encryption at rest without introducing another KMS dependency for this metadata.

Additional controls:
- S3 Block Public Access.
- Bucket ownership enforced through BucketOwnerEnforced.
- Versioning enabled.
- TLS-only bucket access.
- EC2 read access restricted to the required JWKS object.
- Lambda write access restricted to the required JWKS object.

The confidentiality benefit of a dedicated customer-managed key is limited for this particular public metadata.

Retain SSE-S3.

#### Lambda signing artifacts bucket

Resource:
- `aws_s3_bucket.lambda_signing_artifacts`

The bucket stores private Lambda deployment and code-signing artifacts.

SSE-S3 provides encryption at rest for these artifacts.

The current development workflow does not require an additional customer-managed KMS key for this temporary artifact storage.

This decision does not imply that the artifacts are public or that their integrity is unimportant.

Artifact integrity is addressed separately through the Lambda code-signing workflow and deployment controls.

Reconsider customer-managed encryption if production artifact-protection requirements, regulatory obligations or key-management policies justify it.

#### VPC Flow Logs bucket

Resource:
- `aws_s3_bucket.vpc_flow_logs`

The bucket stores network flow-log records and uses SSE-S3.

The development architecture does not currently require customer-managed encryption keys for this logging destination.

Introducing a dedicated KMS key would add key-policy configuration, service permissions and recurring KMS costs.

The logs remain protected through private bucket access, encryption at rest and the configured storage lifecycle controls.

Reassess the encryption choice if production security classification, compliance or independent key-management requirements demand customer-managed encryption.

#### Overall decision

Retain SSE-S3 for all three buckets.

Do not change their encryption configuration solely to satisfy AWS-0132.

The application's sensitive document storage and CloudTrail storage separately use SSE-KMS with customer-managed keys. Encryption decisions are differentiated according to storage purpose and security requirements.

### 4. Review requirements

Before production deployment:

- Reassess the public API Gateway ingress and edge-protection architecture.
- Evaluate internal transport encryption between API Gateway, ALB and application targets.
- Review internal certificate provisioning, trust and renewal requirements.
- Reassess X-Ray tracing and distributed observability requirements.
- Review the sensitivity classification of each S3 bucket.
- Reassess customer-managed KMS requirements for signing artifacts and network logs.
- Verify that all documented compensating controls are actually enforced after deployment.
- Review Trivy findings again when Terraform configurations or scanner policies change.

### 5. Scope and limitations

These decisions apply to the temporary development and portfolio demonstration environment.

A HIGH severity scanner finding does not automatically establish an exploitable vulnerability. However, accepted findings still represent security trade-offs and must not be treated as universally safe configurations.

The decisions documented here do not establish production readiness.

All findings must remain visible during subsequent Trivy scans. Any change to an accepted exception must be supported by an updated security review.


## Additional Exceptions — Current Scan Scope

The following exceptions relate to the current Terraform scan scope: the bootstrap root and five extracted development roots, scanned independently. These explanations supplement the earlier exception records above. Invocation results may overlap.

### CKV2_AWS_10 — CloudTrail log group and delivery-role relationship

The CloudTrail log group and its delivery role are managed in separate Terraform
roots. The logging configuration consumes the relevant resource identifiers
through root inputs rather than declaring both resources in the same scanned
root. The finding is therefore a cross-root visibility limitation, not evidence
that the delivery configuration is intentionally omitted.

**Residual risk:** The relationship must remain correctly wired when the roots
are deployed or changed independently.

**Review trigger:** Reassess if the root boundaries, CloudTrail delivery
architecture, or logging resources change.

### CKV2_AWS_5 — Security group attachment visibility

The four findings arise because security groups are defined in the Foundation
root and attached to resources managed in the Workloads root. An isolated
Checkov graph scan cannot see the complete cross-root resource relationship.

The Workloads root consumes the security-group identifiers supplied by the
Foundation root. The security groups are associated with the intended workload,
ALB, VPC Link, and EC2 resources through those inputs.

**Residual risk:** Incorrect root inputs or deployment ordering could result
in an unintended attachment or missing association.

**Review trigger:** Reassess whenever security-group ownership, root inputs,
or workload network attachments change.

### CKV2_AWS_42 — CloudFront certificate configuration

The distribution currently uses the CloudFront default certificate because
the project has no custom domain or ACM certificate configured for CloudFront.

A custom certificate would require an appropriate ACM certificate in
us-east-1 and corresponding DNS/domain configuration.

**Residual risk:** The default certificate does not provide a project-specific
custom hostname.

**Review trigger:** Reassess before introducing a custom domain or production
hostname.

### CKV2_AWS_47 and CKV_AWS_68 — CloudFront WAF association

A CloudFront-scoped WAF deployment is deferred to avoid introducing a second
recurring WAF cost in this demonstration environment. The existing regional
AWS WAF protects the API Gateway stage; it does not inspect CloudFront viewer
requests or protect static frontend delivery at the edge.

These findings are accepted as a documented edge-protection limitation,
not as evidence that the regional API WAF protects CloudFront.

**Residual risk:** Static frontend requests and other CloudFront viewer traffic
do not receive CloudFront-scoped WAF inspection.

**Review trigger:** Reassess before production exposure, increased public
traffic, or a change in the project's cost constraints.

### CKV2_AWS_57 — ECS TLS secret rotation

The ECS workload retrieves certificate and private-key material from
Secrets Manager. Its entrypoint validates the certificate/key pair, writes
the material to files with restrictive permissions, removes the sensitive
environment variable, and performs a TLS health check that validates the
CA, hostname, and certificate validity.

Automatic certificate renewal and task refresh are not currently implemented.
Rotation is therefore a manual operational responsibility.

**Residual risk:** A certificate can approach expiry without an automated
renewal and deployment workflow.

**Review trigger:** Reassess before production use and whenever certificate
lifetime, issuer, or TLS deployment procedures change. Establish and test a
documented rotation procedure before relying on this service operationally.

### CKV_AWS_65 — ECS Container Insights

Enhanced ECS Container Insights is deferred to limit monitoring costs in the
development environment. Existing application and infrastructure monitoring
remains in place through the configured CloudWatch logs, metrics, and alarms.

**Residual risk:** The environment has less granular ECS-level observability
than it would with Container Insights enabled.

**Review trigger:** Reassess when operational troubleshooting requirements,
production readiness, or the monitoring budget changes.

### CKV_AWS_86 — CloudFront access logging

CloudFront access logging is configured using CloudWatch Logs delivery
resources and the newer logging delivery architecture. The destination,
delivery source, selected JSON fields, and destination bucket policy are
configured explicitly.

Checkov 3.4.3 evaluates the legacy CloudFront distribution
`logging_config.bucket` attribute for this rule. That check does not recognize
the configured CloudWatch Logs delivery-v2 implementation.

**Residual risk:** The scanner result alone cannot establish that delivery
is functioning. Logging delivery must be verified operationally.

**Review trigger:** Reassess if the logging architecture changes or Checkov
adds support for the delivery-v2 configuration.

### CKV_AWS_174 — CloudFront viewer TLS policy

The distribution uses the CloudFront default certificate. That certificate
constrains the available viewer TLS policy compared with a distribution
configured with an appropriate custom ACM certificate.

The current configuration retains HTTPS-only viewer access and the supported
TLS policy for the default certificate.

**Residual risk:** The viewer TLS configuration cannot be strengthened to
the desired custom-certificate policy without introducing a custom certificate.

**Review trigger:** Reassess when a custom domain and ACM certificate in
us-east-1 are introduced.

### CKV_AWS_259 — HSTS policy parameters

The CloudFront response headers policy sets HSTS with a one-year max-age.
It intentionally does not enable `includeSubDomains` or `preload` because
the project currently uses the CloudFront default hostname rather than
a controlled custom domain and verified subdomain estate.

Enabling those directives without control over the complete hostname scope
could create unintended browser-side restrictions.

**Residual risk:** The policy does not request browser preload inclusion
or enforce HSTS across subdomains.

**Review trigger:** Reassess when a custom domain and all relevant subdomains
are under the project's control and the implications of preload have been
reviewed.

### CKV_AWS_310 — CloudFront origin failover

The distribution currently has one private S3 origin protected by Origin
Access Control. There is no secondary origin or configured origin group
because the project has not defined a multi-origin disaster-recovery
architecture.

This is an accepted availability limitation for the development demonstration,
not a claim that origin failover is configured.

**Residual risk:** The frontend has no CloudFront origin failover if its
single origin becomes unavailable.

**Review trigger:** Reassess when multi-region recovery requirements,
availability objectives, RTO, and RPO are defined.

### CKV_AWS_374 — CloudFront geographic restrictions

CloudFront viewer access is intentionally global. The distribution uses
`restriction_type = "none"` rather than restricting access to a geographic
allowlist or denylist.

CloudFront access logging records the viewer country using the configured
`c-country` field. Logging geographic information is for visibility and
does not constitute geographic access enforcement.

**Residual risk:** Requests are not blocked based on viewer geography.

**Review trigger:** Reassess if legal, contractual, abuse-prevention, or
business requirements introduce geographic access restrictions.
