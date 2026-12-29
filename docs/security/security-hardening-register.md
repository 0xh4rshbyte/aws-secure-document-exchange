# Security Hardening Register

**Project:** AWS Secure Infrastructure Blueprint  
**Document:** Security Hardening Register  
**Version:** 1.0
**Review date:** 20 November 2026  
**Status:** Initial register established; remediation and AWS deployment validation pending.

---

## 1. Purpose

This register tracks security improvements, deployment prerequisites, validation gaps, and operational hardening activities identified during the project security review.

Its purpose is to:

- Convert review observations into actionable work items.
- Assign a priority based on security impact and deployment dependency.
- Define implementation and validation requirements.
- Establish measurable completion criteria.
- Prevent configuration assumptions from being mistaken for verified security outcomes.

This register is a project tracking document. It does not represent a list of confirmed vulnerabilities.

## 2. Scope

The register covers:

1. AWS deployment readiness.
2. Frontend production security.
3. Network and transport security.
4. API and application hardening.
5. Audit and monitoring coverage.
6. Document security.
7. CI/CD and software supply-chain security.
8. Operational resilience.
9. Defense-in-depth improvements.

The register is based on the reviewed application code, Terraform configuration, tests, and security documentation as of the review date.

## 3. Priority and Status Definitions

### 3.1 Priority

| Priority | Meaning |
|---|---|
| P0 — Deployment gate | Must be addressed or explicitly accepted before the relevant production deployment or exposure. |
| P1 — High | Significant security or deployment-readiness improvement; should be completed before production use. |
| P2 — Medium | Important hardening or operational improvement; schedule before or shortly after initial controlled deployment, depending on risk. |
| P3 — Low | Defense-in-depth or observability improvement that can be scheduled after higher-priority work. |

Priority describes remediation urgency, not proof of exploitability.

### 3.2 Status

| Status | Meaning |
|---|---|
| Open | Identified and not yet completed. |
| In progress | Implementation or validation has started. |
| Implemented — pending validation | Configuration or code has been changed, but acceptance evidence is incomplete. |
| Completed | Acceptance criteria have been met and evidence recorded. |
| Accepted risk | The project owner has explicitly accepted the residual risk. |
| Deferred | Intentionally postponed with a recorded reason and review point. |

All items initially remain **Open** unless evidence demonstrates otherwise.

## 4. Deployment Readiness

### HR-001 — Controlled AWS Deployment and Live Security Validation

**Priority:** P0 — Deployment gate  
**Category:** Deployment readiness  
**Classification:** Validation limitation, not a confirmed vulnerability  
**Status:** Open

**Observation**

The development environment has been deployed, and selected live validations have been completed. The ECS API service and deployed image digest have been verified; WAF sensitive-header redaction and controlled performance testing have also been documented.

Local validation and these selected live checks do not prove that every AWS service integration, IAM permission, network rule, or runtime security control operates as intended. Comprehensive live assurance remains outstanding.

**Required actions**

1. Reconcile deployed AWS resources against the intended Terraform roots and architecture.
2. Inspect deployed security groups, IAM policies and permissions boundaries, S3 settings, KMS policies, and Cognito configuration.
3. Test API authentication and tenant authorization against deployed services.
4. Verify document upload, completion, download, and lifecycle processing.
5. Validate CloudTrail delivery, alarms, and notification routing.
6. Verify Lambda schedules, failure handling, and deployment-signing enforcement.
7. Assess resource configuration, drift, operational recovery, and cost controls.
8. Record failures, deviations, residual risks, and remediation evidence.

**Acceptance criteria**

- Deployed resources match the reviewed architecture.
- Critical security controls are verified against actual AWS resources.
- Application integration tests pass in the deployed environment.
- Logging and alert delivery are demonstrated.
- Any deviations are documented and assessed.
- Cost and cleanup procedures are verified.

**Dependencies**

- Deployed-resource inventory and root-by-root Terraform state reconciliation.
- Access to the development AWS environment and relevant operational evidence.
- AWS budget and cost controls.
- Required application artifacts and test identities.

**Evidence**

- Reviewed Terraform plan.
- Deployed resource configuration.
- AWS CLI inspection results.
- Application integration test results.
- Security validation report.

**Important:** Do not classify the infrastructure as production-ready solely because Terraform validation and Checkov pass.

### HR-002 — Production Frontend Hosting and Security Headers

**Priority:** P0 — Deployment gate  
**Category:** Frontend security  
**Classification:** Production deployment control not activated
**Status:** Open

**Observation**

Private S3 frontend hosting, CloudFront distribution configuration, Origin Access Control, HTTPS redirection, and a CloudFront response headers policy are implemented in the extracted Terraform roots.

The response headers policy configures CSP, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, and HSTS. Local unit tests cover the response-header configuration.

However, `enable_frontend_hosting` defaults to `false` in both Foundation and Workloads. The extracted-root Terraform deployment workflow does not expose this feature flag or pass an enabling variable. The legacy Terraform variable files enable hosting, but the extracted-root workflow does not explicitly consume those files.

Consequently, local implementation and tests do not establish that frontend hosting or its security headers are activated in a deployed environment.

**Required actions**

1. Expose and validate the frontend-hosting feature flag in the extracted-root deployment process.
2. Define and document the staged deployment sequence required to establish the CloudFront origin and configure dependent Foundation resources.
3. Establish the intended production frontend origin and certificate/domain requirements.
4. Verify the CloudFront response headers policy against the actual application, Cognito, and API requirements.
5. Verify HTTPS redirection and private S3 origin access.
6. Inspect security headers on successful responses and relevant error responses.
7. Test authentication redirects and API communication under the deployed policy.
8. Confirm the deployed configuration matches the reviewed Terraform configuration.

**Acceptance criteria**

- Frontend hosting is explicitly enabled through the approved deployment configuration.
- Frontend content is served through the intended HTTPS origin.
- The S3 origin is private and accessible through the intended CloudFront distribution.
- Required security headers are present with the intended values.
- CSP permits only the required application, Cognito, and API resources.
- No unnecessary broad source expressions are introduced.
- Application authentication and normal workflows continue to function.
- Deployed response-header inspection confirms the expected policy.

**Dependencies**

- Extracted-root deployment workflow support for frontend-hosting activation.
- Production frontend origin and deployment sequencing.
- Cognito callback and logout URL configuration.
- Domain and certificate configuration, if a custom domain is selected.

**Evidence**

- Foundation and Workloads hosting configuration.
- CloudFront response headers policy and associated unit tests.
- Deployment workflow inputs and Terraform variable arguments.
- Deployed distribution, origin, HTTPS, and response-header inspection.
- CSP validation and browser authentication/workflow test results.

### HR-003 — Production Cognito and Application Origin Configuration

**Priority:** P0 — Deployment gate  
**Category:** Identity and frontend deployment  
**Classification:** Missing production deployment input and invalid default origin configuration
**Status:** Open

**Observation**

The extracted Foundation root declares `frontend_origin` as a nullable string with a default of `null`. The Terraform deployment workflow does not expose a corresponding workflow input, export `TF_VAR_frontend_origin`, or pass a `frontend_origin` variable argument.

The Cognito callback and logout URL lists unconditionally interpolate this value. When it is unset, the interpolations produce relative paths rather than valid absolute callback and logout URLs. The lists also retain localhost development URLs.

The default redirect URI uses localhost whenever frontend hosting is disabled. Although the deployment workflow accepts a Cognito domain prefix, that input does not configure the frontend origin.

The Workloads root also defaults `api_gateway_cors_origin` to `http://localhost:5173`, and the deployment workflow does not pass an override for this variable.

The extracted deployment process therefore lacks a demonstrated mechanism to configure valid production frontend origins consistently across Cognito and API CORS.

**Required actions**

1. Establish the production frontend origin and the deployment sequence that makes it available to Foundation and Workloads.
2. Add an explicit, validated production frontend-origin input to the extracted-root deployment process.
3. Ensure Foundation receives a non-null, valid absolute HTTPS origin for production configuration.
4. Ensure Cognito callback and logout URL lists contain only the intended production URLs for the production client configuration.
5. Prevent production configuration from silently falling back to localhost or accepting relative redirect paths.
6. Configure the Workloads API CORS origin explicitly for the production frontend.
7. Verify the browser client OAuth flow and exact redirect destinations.
8. Verify API Gateway authorizer configuration and required scopes.
9. Confirm the backend accepts only the intended browser client.
10. Test login, callback, refresh, logout, and expired-session behavior.

**Acceptance criteria**

- Production deployment explicitly supplies valid HTTPS frontend origins.
- Cognito callback and logout URLs are valid absolute URLs for the intended production origin.
- Development-only localhost URLs are not required or retained in the production client configuration.
- Default redirect configuration cannot silently select a localhost URL for production.
- API CORS permits the intended production frontend origin.
- Login and logout work using the production origin.
- API access tokens contain the expected issuer, client identity, token type, and scope.
- Invalid or expired tokens are rejected.

**Dependencies**

- HR-002.
- Production frontend origin and deployment sequencing.
- Cognito deployment.
- Extracted-root deployment workflow support for frontend-origin configuration.

**Evidence**

- Foundation variable declarations and Cognito client configuration.
- Workloads CORS variable declaration and application configuration.
- Extracted-root Terraform deployment workflow inputs and variable arguments.
- Production callback, logout, and CORS origin configuration.
- Authentication test results.
- API authorization test results.

## 5. Network and API Hardening

### HR-004 — Verify WAF URI Scope-Down Coverage

**Priority:** P1 — High  
**Category:** Network and API security  
**Classification:** Configuration validation  
**Status:** Open

**Observation**

The custom WAF rate-based rule scopes inspection to URI paths beginning with `/api/api/v1/`. The API Gateway stage is named `api`, and the API exposes a `{proxy+}` resource. The configured public request path is expected to include the stage prefix, but the URI observed by WAF must not be treated as proven solely from local Terraform configuration.

The API Gateway proxy integration forwards the captured resource path to the internal ALB. The backend stage-prefix middleware must therefore remain consistent with that forwarding configuration.

**Required actions**

1. Inspect the deployed API Gateway stage, resource path, integration, and WAF association.
2. Determine the URI evaluated by WAF for representative deployed API requests.
3. Test the configured rate-based rule against the actual request path.
4. Verify that intended API routes are covered.
5. Verify that unrelated paths are not unintentionally included.
6. Review rate-limit behavior and false-positive impact.
7. Perform a controlled rate-limit test and inspect WAF metrics and logs.

**Acceptance criteria**

- Intended API requests match the WAF scope-down condition.
- Unrelated routes do not unintentionally match.
- Rate-based blocking is demonstrated in a controlled test.
- WAF metrics and logs show the expected rule behavior.

**Dependencies**

- AWS deployment.
- API Gateway and WAF association.

**Evidence**

Static configuration and local test analysis:

- The canonical extracted Workloads root and legacy monolith define the custom rate-based rule using `uri_path`, `STARTS_WITH`, and `/api/api/v1/`.
- Both configurations aggregate by source IP and use configurable rate limits and evaluation windows.
- The extracted API Gateway stage is named `api`. Its `{proxy+}` resource uses an HTTP proxy integration that maps `method.request.path.proxy` to `integration.request.path.proxy` and forwards the captured path through the `/{proxy}` integration URI.
- The API Gateway stage is associated with the configured WAF web ACL in both Terraform implementations.
- The canonical extracted Workloads root sets `API_GATEWAY_STAGE_PREFIX` to an empty string in `locals.tf`. The legacy monolith sets the same value in `ecs.tf`.
- The middleware regression tests in `tests/unit/test_api_gateway_stage.py` cover stage-prefix removal, empty-prefix pass-through, path-boundary mismatches, raw-path consistency, and encoded path preservation. These are middleware unit tests; they do not exercise API Gateway or WAF.
- Focused API, middleware, and health tests: 28 passed. Historical full backend suite (17 December 2026): 1,940 passed, 55 subtests passed, 8 skipped (LocalStack). Recursive Terraform formatting check passed.
- These results establish local configuration and application-path consistency only. They do not establish the URI observed by the deployed WAF or prove that the deployed rate-based rule behaves as intended.

Deployment validation still required:

- Inspect the deployed WAF rule and API Gateway stage association.
- Confirm the URI evaluated by WAF using representative deployed API requests.
- Demonstrate intended route matching and exclusion of unrelated routes.
- Perform a controlled rate-limit test and inspect WAF metrics and logs.

### HR-005 — Validate Internal Transport Encryption

**Priority:** P1 — High
**Category:** Network security
**Classification:** Transport hardening
**Status:** Partially implemented locally; peer-authentication and deployment validation pending

**Observation**

The Terraform configuration enables HTTPS on both internal application transport segments:

- API Gateway VPC Link to the internal ALB listener on TCP 443.
- Internal ALB to ECS task IP targets on TCP 8080, including HTTPS target-group health checks.

However, HTTPS encryption does not establish authenticated peer identity on either segment:

- **API Gateway to ALB:** Both proxy and root integrations set `insecure_skip_verification = true`. The canonical configuration documents that API Gateway private-CA trust is not configured for this integration. Consequently, API Gateway does not verify the ALB certificate chain.
- **ALB to ECS:** The target group uses HTTPS, but Application Load Balancers do not validate certificates presented by HTTPS targets. This encrypts the target connection without authenticating the ECS target certificate.

The application separately validates its local HTTPS health endpoint against the configured private root CA. The container TLS smoke test exercises certificate verification against an ephemeral test CA. Neither establishes certificate verification by API Gateway or the ALB.

These are known configuration limitations, not merely outstanding deployment checks. Live certificate validity, deployed connectivity, and target health remain unverified.

**Implemented controls**

- HTTPS ALB listener on port 443 with the configured TLS security policy and ACM certificate.
- HTTPS target-group communication to ECS task IP targets on port 8080.
- HTTPS target-group health checks on `/health`.
- Application startup validation of the injected certificate and private key.
- Local HTTPS health checking against the configured private root CA.
- Security-group restrictions on the ALB and ECS task communication path.

**Required actions**

1. Evaluate and implement a supported method for API Gateway to authenticate the ALB certificate, or formally document and approve the residual risk of disabled verification.
2. Evaluate backend target identity assurance for the ALB-to-ECS segment. If certificate authentication is required, select an architecture that provides it rather than treating HTTPS alone as sufficient.
3. Deploy only through the approved infrastructure workflow.
4. Verify deployed certificate provisioning, listener policy, target health, and end-to-end request behavior.
5. Document the actual encryption and peer-authentication properties of each transport segment, including any accepted residual risk.

**Acceptance criteria**

- Both internal transport segments use the intended HTTPS configuration.
- API Gateway-to-ALB certificate verification is enabled, or its limitation has explicit risk acceptance and documented compensating controls.
- ALB-to-ECS target identity assurance is addressed according to the approved security requirement; HTTPS encryption is not misrepresented as target certificate authentication.
- Deployed listener, target-group, certificate, and health-check configurations match the reviewed design.
- Controlled requests demonstrate expected application behavior.
- Remaining transport limitations are explicitly documented and risk-assessed.

**Dependencies**

- Approved infrastructure deployment.
- Certificate provisioning and management.
- Decision on acceptable peer-authentication requirements and any required architecture changes.
- API Gateway, ALB, and ECS integration validation.

**Evidence**

- Canonical and legacy Terraform integration, listener, and target-group configuration.
- API Gateway TLS verification settings and documented exception.
- Application TLS entrypoint, private-CA health check, and runtime tests.
- Container TLS smoke-test implementation and results.
- Deployed certificate configuration, target-health results, and controlled connectivity tests.
### HR-006 — Restrict Production API Documentation

**Priority:** P1 — High  
**Category:** Application security  
**Classification:** Application hardening  
**Status:** Implemented locally; deployment validation pending

**Observation**

FastAPI interactive documentation and OpenAPI schema exposure require an explicit environment-dependent policy. Unrestricted documentation endpoints can disclose API structure and provide unnecessary interactive functionality in production.

**Implemented controls**

1. `/docs`, `/redoc`, and `/openapi.json` are enabled only in explicitly configured `development` and `test` environments.
2. Production disables all three endpoints.
3. The application environment defaults to `production`, ensuring that a missing environment setting fails closed.
4. Development configuration explicitly sets `ENVIRONMENT=development`.

**Acceptance criteria**

- Production configuration disables `/docs`.
- Production configuration disables `/redoc`.
- OpenAPI schema exposure follows the same environment policy.
- Automated tests verify production and development endpoint behavior.
- Missing environment configuration defaults to the production policy.

**Dependencies**

- Application configuration.
- Environment-specific deployment settings.

**Evidence**

- `app/core/config.py`: production environment default.
- `app/main.py`: environment-dependent FastAPI documentation endpoint configuration.
- `tests/unit/test_config.py`: regression test for the production default.
- `tests/unit/test_main.py`: production endpoint rejection and development endpoint availability tests.
- Focused configuration and application tests: 65 passed.
- Historical full backend test suite (17 December 2026): 1,940 passed, 55 subtests passed, 8 skipped (LocalStack).
- Deployment inspection remains pending; no production deployment or live endpoint verification is claimed.

### HR-007 — Evaluate API Distributed Tracing

**Priority:** P3 — Low  
**Category:** Observability  
**Classification:** Observability improvement  
**Status:** Deferred

**Observation**

API Gateway X-Ray tracing is disabled, and distributed tracing has not been established across the application request path.

**Decision**

Distributed tracing is deferred for the current project scope. Existing API Gateway access logs, integration latency metrics, CloudWatch alarms, encrypted application logs, CloudTrail, WAF logs, and application request-ID logging provide the current operational observability baseline.

Enabling X-Ray without application-level instrumentation and end-to-end trace propagation would provide incomplete visibility while adding cost and operational complexity.

**Current controls**

1. API Gateway access logs record request IDs, extended request IDs, source IP, request metadata, response status and latency, and integration status and latency.
2. ECS application logs use structured JSON and CloudWatch Logs with KMS encryption and 365-day retention.
3. Application middleware generates a request UUID, returns it in `X-Request-ID`, and propagates it through application logging and audit events.
4. Operational access logs do not intentionally include authorization headers, request bodies, query-string values, or document contents.
5. API Gateway X-Ray tracing remains disabled in both the canonical and extracted workloads configurations.

**Known limitation**

API Gateway request IDs and application-generated request IDs are currently independent. The middleware generates a new UUID instead of adopting the incoming API Gateway request ID. Consequently, direct request-ID correlation between API Gateway access logs and application logs is not established.

**Reassessment criteria**

Reconsider distributed tracing when production operations, multi-service latency investigations, or incident-response requirements demonstrate a need that existing logs and metrics cannot satisfy.

Any future implementation must establish end-to-end trace propagation, exclude credentials and sensitive document data, define sampling behavior, and document trace retention and access controls before activation.

**Dependencies**

- Deployment architecture.
- Logging and data-minimization policy.
- Demonstrated operational tracing requirements.

**Evidence**

- Canonical and extracted API Gateway Terraform configurations: X-Ray disabled and structured access logging configured.
- `app/middleware/request_context.py`: application request-ID generation and response propagation.
- `app/core/logging.py`: structured JSON logging with request-ID context.
- ECS Terraform configuration: CloudWatch application log group, KMS encryption, and 365-day retention.
- Existing Checkov exception CKV_AWS_73 documents the tracing deferral rationale.
- Static source inspection completed; no live trace inspection or deployed tracing validation is claimed.

## 6. Audit and Monitoring Hardening

### HR-008 — Evaluate CloudTrail S3 Data Events

**Priority:** P2 — Medium  
**Category:** Audit and monitoring  
**Classification:** Audit coverage limitation  
**Status:** Open

**Observation**

The reviewed CloudTrail trail captures management read/write events and global service events. No S3 object-level data event selectors were observed.

Management events do not provide complete object-level visibility for application bucket activity.

**Required actions**

1. Determine which S3 buckets and object prefixes require data-event auditing.
2. Evaluate the security value and cost of enabling S3 data events.
3. Define whether read events, write events, or both are required.
4. Scope selectors to relevant resources.
5. Update Terraform if the requirement is approved.
6. Test event delivery and queryability.

**Acceptance criteria**

- Required object-level activities are recorded.
- Selectors cover the intended buckets and prefixes.
- Unnecessary event volume is avoided.
- Events can be retrieved from the configured audit destination.
- Cost implications are documented.

**Dependencies**

- AWS deployment.
- Audit requirements.
- CloudTrail cost assessment.

**Evidence**

- Approved event-selector design.
- Terraform configuration.
- Controlled S3 operation and corresponding CloudTrail event.

### HR-009 — Review CloudTrail SNS KMS Permissions

**Priority:** P2 — Medium  
**Category:** IAM and cryptographic security  
**Classification:** Accepted AWS service-integration requirement
**Status:** Accepted — AWS-documented permission; deployment validation pending

**Observation**

The CloudTrail KMS key policy includes `AllowCloudTrailToUseKMSForSNS`, which grants the `cloudtrail.amazonaws.com` service principal `kms:GenerateDataKey*` and `kms:Decrypt` without `aws:SourceArn` or `aws:SourceAccount` conditions.

This matches the KMS key-policy statement explicitly documented by AWS for CloudTrail notifications delivered to an AWS KMS-encrypted SNS topic. These permissions must not be modified by adding unsupported restrictions without confirming AWS service compatibility.

The separate SNS topic policy restricts `sns:Publish` to the intended CloudTrail trail ARN through `aws:SourceArn`.

Both the canonical Foundation configuration and legacy configuration contain the same KMS permission and trail-scoped SNS publishing policy. This is an accepted service-integration requirement, not a confirmed vulnerability.

**Required actions**

1. Preserve the AWS-documented KMS permissions required for encrypted CloudTrail SNS notifications.
2. Preserve the `aws:SourceArn` restriction on the SNS topic publishing policy.
3. Reassess the permissions if AWS changes its documented integration requirements.
4. Validate encrypted SNS notification delivery after deployment.
5. Confirm that unrelated principals do not receive unnecessary KMS or SNS permissions.

**Acceptance criteria**

- The KMS statement remains compatible with AWS's documented CloudTrail encrypted-SNS integration.
- The SNS topic policy restricts publishing to the intended trail ARN.
- Canonical and legacy configurations remain consistent.
- No unsupported KMS conditions are introduced.
- Deployment validation evidence confirms successful encrypted notification delivery.

**Dependencies**

- AWS CloudTrail encrypted SNS integration requirements.
- AWS deployment and notification-delivery validation.

**Evidence**

- AWS documentation: Amazon SNS topic policy for CloudTrail.
- Canonical KMS policy: `terraform/environments/dev/foundation/data-sources.tf`.
- Legacy KMS policy: `terraform/legacy/dev-monolith/cloudtrail-kms.tf`.
- Canonical SNS topic policy: `terraform/environments/dev/foundation/data-sources.tf`.
- Legacy SNS topic policy: `terraform/legacy/dev-monolith/cloudtrail-sns.tf`.
- Encrypted SNS delivery test remains outstanding.
### HR-010 — Validate Operational Alert Delivery

**Priority:** P1 — High  
**Category:** Monitoring and incident response  
**Classification:** Operational validation  
**Status:** Open

**Observation**

CloudWatch alarms are configured across the extracted workloads, and a CloudTrail security log metric filter and alarm are defined. A KMS-encrypted SNS security-alert topic and an optional email subscription are configured in Foundation. Not every operational alarm is backed by a dedicated log metric filter; detector mechanisms vary. Live alarm evaluation, SNS delivery, and subscriber confirmation have not been demonstrated.

**Required actions**

1. Deploy the required logging and monitoring resources.
2. Generate controlled test events for selected detection rules.
3. Verify metric filter behavior.
4. Verify alarm state transitions.
5. Verify SNS delivery to the intended subscribers.
6. Record false positives and missing detection cases.
7. Document the operational response procedure.

**Acceptance criteria**

- Selected test events produce the expected metrics.
- Relevant alarms enter the expected state.
- Notifications reach the intended destination.
- Alarm recovery behavior is understood.
- Response ownership and escalation steps are documented.

**Dependencies**

- AWS deployment.
- CloudTrail delivery.
- CloudWatch and SNS configuration.

**Evidence**

- CloudWatch metrics.
- Alarm history.
- SNS delivery confirmation.
- Controlled detection test report.

## 7. Frontend Security Hardening

### HR-011 — Review Browser Token Storage Strategy

**Priority:** P2 — Medium  
**Category:** Frontend authentication  
**Classification:** Browser security hardening  
**Status:** Open

**Observation**

The Amplify configuration explicitly sets the Cognito user-pool token provider to use `sessionStorage`; it does not rely on the default local-storage token behavior. Browser-accessible tokens remain readable by successful same-origin script execution, so this does not eliminate the impact of XSS. No confirmed XSS vulnerability was identified during the reviewed source inspection. Authentication flow tests also exercise session-storage cleanup.

**Required actions**

1. Review the current Amplify token-storage behavior and exact token lifecycle.
2. Evaluate the security and operational implications of alternative storage approaches.
3. Consider whether a backend-for-frontend architecture is justified.
4. Evaluate session persistence, refresh behavior, logout, and multi-tab behavior.
5. Avoid introducing a storage change without regression testing.
6. Document the accepted residual risk if the current approach remains.

**Acceptance criteria**

- Token-storage behavior is explicitly documented.
- The selected strategy has a threat-model justification.
- Authentication, refresh, and logout tests pass.
- User and tenant cache-clearing behavior remains correct.
- The decision and residual risk are recorded.

**Dependencies**

- Frontend authentication architecture.
- Cognito integration tests.

**Evidence**

- Authentication architecture decision.
- Storage configuration.
- Security and regression test results.

### HR-012 — Establish Production Content Security Policy

**Priority:** P1 — High  
**Category:** Frontend browser security  
**Classification:** Locally configured control; production activation and validation pending
**Status:** Open

**Observation**

The extracted frontend-hosting configuration defines a CloudFront response headers policy with a restrictive CSP, including explicit script, style, image, font, connection, form, and frame directives. The policy is conditional on `enable_frontend_hosting`; the feature flag defaults to disabled. Production activation and effective response-header behavior have not been verified.

**Required actions**

1. Identify all required script, style, image, font, connection, and frame sources.
2. Include only the necessary application and Cognito origins.
3. Avoid broad wildcards and unnecessary `unsafe-eval`.
4. Avoid `unsafe-inline` where practical.
5. Evaluate nonce- or hash-based script authorization if required.
6. Test in report-only mode before enforcement where appropriate.
7. Review violations and remove unnecessary allowances.

**Acceptance criteria**

- CSP is served as an HTTP response header.
- Authentication and application workflows work under the policy.
- No unnecessary broad origin allowances remain.
- CSP violations are reviewed.
- Enforcement behavior is tested in the production-like environment.

**Dependencies**

- HR-002.
- Final Cognito and API origins.

**Evidence**

- CSP configuration.
- Browser console and report results.
- Production-like workflow tests.

### HR-013 — Establish Additional Browser Security Headers

**Priority:** P1 — High  
**Category:** Frontend browser security  
**Classification:** Locally configured controls; production activation and validation pending
**Status:** Open

**Observation**

The extracted CloudFront response headers policy configures `Content-Security-Policy`, `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, HSTS, and a custom `Permissions-Policy` header. The policy is conditional on frontend hosting being enabled. Production activation, HTTPS behavior, and effective headers on delivered responses remain unverified.

**Required actions**

Validate the configured response-header policy after frontend hosting is enabled:

- Confirm `X-Content-Type-Options: nosniff`.
- Confirm the configured `Referrer-Policy`.
- Confirm CSP `frame-ancestors` and the restrictive CSP directives.
- Confirm the custom `Permissions-Policy` value.
- Verify HTTPS and certificate behavior before relying on HSTS.

**Acceptance criteria**

- Headers are present on relevant production responses.
- Values match the documented security policy.
- HTTPS and certificate behavior are verified before HSTS enforcement.
- No conflicting header values are introduced by upstream layers.

**Dependencies**

- HR-002.
- HR-012.

**Evidence**

- Response-header inspection.
- Browser security tests.
- Hosting configuration.

## 8. Document Security Hardening

### HR-014 — Evaluate Malware Scanning and Structural Validation

**Priority:** P1 — High  
**Category:** Document security  
**Classification:** Defense-in-depth improvement  
**Status:** Open

**Observation**

Current document validation checks file type, size, encryption metadata, and expected file signatures.

PDF validation checks the expected header signature. It does not establish structural integrity, benign content, or absence of malware.

**Required actions**

1. Define supported document threat scenarios.
2. Evaluate an isolated malware-scanning workflow.
3. Evaluate deeper PDF and image validation.
4. Determine whether uploads must remain quarantined until scanning completes.
5. Define failure, timeout, retry, and rescan behavior.
6. Ensure scanning cannot bypass tenant authorization or accepted-version controls.
7. Document the impact on the submission workflow.

**Acceptance criteria**

- A documented document-validation policy exists.
- Supported file formats have appropriate validation.
- Malicious test files are handled according to policy.
- Failed or incomplete scanning does not mark a document as safe.
- Accepted document-version behavior remains correct.
- Operational cost and processing latency are understood.

**Dependencies**

- Document lifecycle architecture.
- Storage workflow.
- Scanning technology selection.

**Evidence**

- Threat-model update.
- Scanning architecture.
- Test results using controlled test files.
- Workflow integration evidence.

### HR-015 — Define High-Volume Version Hygiene Operations

**Priority:** P2 — Medium  
**Category:** Storage lifecycle  
**Classification:** Operational hardening  
**Status:** Open

**Observation**

Stage D intentionally fails closed when a document exceeds the configured 5,000-version processing threshold.

This prevents unbounded processing but requires an operational procedure for exceptional cases.

**Required actions**

1. Define how threshold failures are detected.
2. Document how affected documents are identified.
3. Establish an authorized investigation and recovery process.
4. Preserve the accepted version during recovery.
5. Verify exact-key filtering and deletion behavior.
6. Define escalation and audit requirements.

**Acceptance criteria**

- Threshold failures produce an actionable operational signal.
- Recovery procedures do not delete the accepted version.
- Recovery actions are authorized and auditable.
- Processing can resume safely after remediation.

**Dependencies**

- Stage D deployment.
- Operational monitoring.
- Document recovery procedure.

**Evidence**

- Runbook.
- Controlled test scenario.
- Recovery and audit evidence.

## 9. CI/CD and Supply-Chain Hardening

### HR-016 — Complete Automated Security Gates

**Priority:** P1 — High  
**Category:** CI/CD  
**Classification:** Pipeline completeness  
**Status:** Open

**Observation**

The repository defines CI and security workflows covering backend tests, frontend tests and build, linting, Terraform formatting and validation, TFLint, Gitleaks, Python and frontend dependency audits, Checkov, container build and TLS smoke testing, and Trivy image scanning. Workflow definitions establish configured checks, not successful remote execution or enforcement through repository branch-protection rules. Those controls and required-check settings have not been independently verified.

**Required actions**

1. Verify successful remote execution of the configured CI and security workflows.
2. Verify required status checks and branch-protection or ruleset enforcement for protected branches.
3. Confirm failures in each required job prevent the relevant merge or deployment.
4. Review whether Terraform plans receive an appropriate security review before deployment.
5. Confirm accepted Checkov and scanner exceptions remain documented, scoped, and reviewed.
6. Retain workflow run evidence and periodically verify that pinned tools and actions remain maintained.

**Acceptance criteria**

- Configured CI and security workflows execute successfully on relevant changes.
- Required checks are enforced by repository protection or rulesets.
- Required job failures block the intended merge or deployment path.
- Exceptions are documented, scoped, and reviewed.
- CI results are reproducible and do not expose secret values.

**Dependencies**

- GitHub repository protection or ruleset configuration and required-check selection.
- Successful remote CI and security workflow execution, including retained run evidence.

**Evidence**

- Workflow definitions.
- Successful CI execution.
- Controlled failing-check demonstration.
- Security scan reports.

### HR-017 — Establish Secure Operator and Deployment IAM Governance

**Priority:** P1 — High  
**Category:** Administrative IAM and CI/CD identity security
**Classification:** Historical observed IAM governance weakness; local boundary definitions present; live remediation unverified
**Status:** Open

**Observation**

Historical account inspection recorded the `CloudSecurityProjectAdmin` role as assumed by a dedicated IAM user with an MFA trust condition. At that time, the role had no permissions boundary and retained the AWS-managed `AdministratorAccess` policy. The historical inspection also recorded `CloudSec-IAM-Lifecycle` v6 permissions that allowed project-role creation and modification of inline policies and trust relationships without consistently requiring approved boundaries. The GitHub frontend deployment role and its boundary policy were also within the observed operator policy scope.

The extracted IAM governance configuration now contains 19 project role resources and 19 permissions-boundary assignments. The bootstrap execution policy inspected during this review restricts creation and management of the CloudTrail logging role to its named role and approved boundary. That specific policy does not establish remediation of the separately observed live `CloudSec-IAM-Lifecycle` policy or prove that the historical operator role and GitHub deployment permissions have been changed. The original live-account finding therefore remains open pending read-only AWS-side verification.

**Required actions**

1. Preserve and review the observed live operator policies and their versions.
2. Separate role creation from routine role lifecycle permissions.
3. Require the exact approved permissions boundary when each of the 19 Terraform roles is created.
4. Remove unnecessary trust-policy and boundary-policy administration from routine lifecycle permissions.
5. Establish a separately governed boundary-policy bootstrap and maintenance process.
6. Validate the effective operator permissions before removing broad administrator access.
7. Retain MFA-protected role assumption and short-lived sessions.
8. Verify GitHub OIDC trust, deployment permissions and environment approval controls.
9. Record IAM changes and verify them through read-only inspection and controlled tests.

**Acceptance criteria**

- All project roles are created with their exact approved permissions boundaries.
- Routine lifecycle permissions cannot create boundaryless roles or modify role trust policies.
- The operator cannot weaken the approved boundary-policy set through routine permissions.
- Required Terraform operations work with the reviewed least-privilege policy set.
- Broad administrator access is removed only after successful permission validation.
- Deployment identity and approval controls are independently verified.

**Dependencies**

- Terraform IAM role and boundary definitions.
- Preserved operator policy evidence under `docs/security/iam/operator-policies/`.
- `docs/security/iam/operator-iam-review.md`.
- HR-016 and GitHub environment configuration.

**Evidence**

- Live policy snapshots and SHA-256 evidence manifest.
- Proposed lifecycle, role-creation and boundary bootstrap policies.
- Access Analyzer validation results.
- IAM policy simulation and controlled authorization tests.
- Verified operator role attachments and trust policy.
- Controlled deployment test.

**Deployment status**

The proposed policy documents are local only. No IAM migration or AWS modification has been performed as part of this review.

## 10. Network Resilience and Operational Dependencies

### HR-018 — Validate ECS Host Bootstrap Dependencies

**Priority:** P2 — Medium
**Category:** Network and compute operations  
**Classification:** Deployment dependency  
**Status:** Implemented locally; deployment validation pending

**Observation**

The VPC has no NAT Gateway or default internet route in its private route table. The current bootstrap template does not install Docker or retrieve packages. It writes `/etc/ecs/ecs.config` with the cluster name and ECS task-IAM isolation settings, then enables and starts the ECS agent.

The host therefore depends on the selected ECS-optimized AL2023 AMI supplying a compatible Docker runtime and ECS agent before user data runs. Required AWS service connectivity is provided through private VPC endpoints.

**Required actions**

1. Verify the SSM-resolved AMI is an ECS-optimized AL2023 image with Docker and the ECS agent preinstalled.
2. During controlled deployment, verify the ECS service starts successfully and the instance registers with the intended cluster.
3. Verify ECR image retrieval, CloudWatch Logs, Secrets Manager, and Systems Manager connectivity through the private endpoints.
4. Retain bootstrap logs and investigate failures without adding public egress or unapproved package repositories.

**Acceptance criteria**

- The selected AMI supplies the required container runtime and ECS agent.
- Bootstrap completes without public package retrieval.
- The container instance registers with the intended ECS cluster.
- Required private endpoint connectivity is verified.
- Bootstrap failures are visible and actionable.

**Dependencies**

- ECS-optimized AL2023 AMI selection.
- Private endpoint, DNS, routing, and security-group configuration.
- Controlled AWS deployment.

**Evidence**

- Resolved AMI identity and release information.
- Bootstrap logs and ECS agent status.
- Container instance registration.
- Deployed endpoint and connectivity inspection.

### HR-019 — Interface Endpoint Availability Across Zones

**Priority:** P2 — Medium  
**Category:** Network resilience  
**Classification:** Resilience improvement  
**Status:** Implemented locally; deployment validation pending

**Observation**

The Terraform configuration previously placed all nine required interface
endpoints in `private_a`, while the ECS capacity pool and application network
configuration span both private Availability Zones.

This created an AZ dependency for ECS control-plane communication, container
image retrieval, logging, Secrets Manager access, and Systems Manager access.

This was a resilience limitation rather than proof of an exploitable vulnerability.

**Implemented changes**

All nine interface endpoints now include both private subnets:

- ECS
- ECS Agent
- ECS Telemetry
- CloudWatch Logs
- Secrets Manager
- Systems Manager
- Systems Manager Messages
- ECR API
- ECR Docker Registry

Terraform regression coverage asserts that every endpoint uses both private
subnets, the expected regional service name, interface endpoint type, and
private DNS.

The S3 and DynamoDB gateway endpoints remain associated with the existing
private route table; gateway endpoint placement is not controlled through
interface endpoint subnet associations.

**Cost and operational impact**

Adding the second subnet creates an endpoint network interface in the
additional Availability Zone for each of the nine interface endpoints.
This increases recurring interface endpoint hourly charges and may increase
data-processing charges. The exact regional cost must be checked against
current AWS PrivateLink pricing before deployment.

The design intentionally accepts this additional cost to reduce the
single-AZ endpoint dependency. Both private subnets must retain compatible
routing, DNS, and security-group connectivity.

**Required actions**

1. Validate Terraform configuration and regression tests.
2. Confirm current regional endpoint pricing before deployment.
3. During controlled deployment, verify endpoint ENIs exist in both AZs.
4. Verify ECS registration, image retrieval, logging, Secrets Manager, and
   Systems Manager connectivity.
5. Perform an appropriate AZ impairment or failure-mode validation.

**Acceptance criteria**

- All nine interface endpoints declare both private subnet IDs.
- Automated Terraform tests enforce the multi-AZ endpoint configuration.
- Endpoint security groups continue to restrict HTTPS access to the
  application host security group.
- Deployment evidence confirms endpoint ENIs and required connectivity
  across both Availability Zones.
- The recurring cost increase is reviewed and accepted before deployment.

**Dependencies**

- Deployment architecture.
- Availability and cost requirements.
- Private subnet DNS, routing, and security-group configuration.

**Evidence**

- Terraform endpoint resource configuration.
- Terraform regression assertions.
- Terraform validation and test results.
- AWS endpoint ENI and connectivity verification after controlled deployment.
- Regional PrivateLink cost assessment.

## 11. Defense-in-Depth Improvements

### HR-020 — Evaluate Pagination Cursor Signing

**Priority:** P3 — Low  
**Category:** API hardening  
**Classification:** Defense-in-depth  
**Status:** Open

**Observation**

Pagination cursors are unsigned, but their contents are validated and bound to tenant, user, role, and expected key structure.

No cross-tenant bypass was identified during the review.

**Required actions**

1. Assess whether cursor integrity provides meaningful additional protection.
2. If adopted, define a versioned cursor format.
3. Sign cursor contents using a suitable server-side mechanism.
4. Validate signature, expiry, tenant, user, and role.
5. Ensure signing-key rotation does not break valid pagination unexpectedly.

**Acceptance criteria**

- The decision is documented.
- If implemented, modified cursor contents are rejected.
- Existing tenant and user binding remains enforced.
- Pagination compatibility and key rotation are tested.

**Dependencies**

- API design.
- Key-management approach if signing is implemented.

**Evidence**

- Architecture decision.
- Cursor implementation and tests, if adopted.

### HR-021 — Review CloudTrail and Audit Retention Requirements

**Priority:** P2 — Medium  
**Category:** Audit and compliance readiness  
**Classification:** Governance and operational hardening  
**Status:** Open

**Observation**

The project has configured retention policies for several log destinations, but a consolidated retention and access policy has not been established as an operational standard.

**Required actions**

1. Define retention requirements for each log category.
2. Distinguish application audit events from infrastructure logs.
3. Identify access and deletion permissions.
4. Evaluate legal, privacy, and cost requirements.
5. Document restoration and investigation procedures.
6. Verify lifecycle behavior after deployment.

**Acceptance criteria**

- A retention policy exists for all relevant log categories.
- Access is restricted to authorized roles.
- Retention and lifecycle settings match the approved policy.
- Cost and deletion behavior are understood.

**Dependencies**

- Audit and operational requirements.
- AWS deployment.

**Evidence**

- Retention policy.
- Terraform configuration.
- Deployed lifecycle inspection.

### HR-022 — ECS Managed Termination Protection

**Priority:** P2 — Medium
**Category:** Compute resilience
**Classification:** Resilience hardening
**Status:** Implemented locally; deployment validation pending

**Observation**

The ECS capacity provider uses managed scaling and managed draining. Managed termination protection and ASG scale-in protection are enabled together. The ASG rolling instance refresh previously did not explicitly define how protected instances are handled, risking skipped replacements or refresh timeouts.

**Implemented changes**

- The application Auto Scaling group enables `protect_from_scale_in`.
- The ECS capacity provider enables `managed_termination_protection` and `managed_draining`.
- The ASG has a configured maximum capacity of three instances; its minimum and initial desired capacities are zero. ECS capacity-provider managed scaling controls desired capacity at runtime. When desired capacity reaches two, the third instance provides capacity for a sequential replacement, subject to available capacity and successful task placement.
- ASG instance refresh sets `scale_in_protected_instances = "Refresh"` so protected instances are replaced rather than silently skipped or left waiting for protection removal.
- A Terraform regression assertion verifies the coordinated settings.

ECS manages protection for instances hosting tasks. During an ASG instance refresh, protected instances are selected for replacement; ECS managed draining coordinates graceful task handling. This does not prevent every form of instance termination or guarantee uninterrupted service. Refresh safety still depends on replacement capacity, service deployment limits, health checks, and successful task rescheduling.

**Required actions**

1. Validate the Terraform regression test and provider schema for the refresh preference.
2. During controlled deployment, verify the capacity provider reports managed termination protection and managed draining enabled.
3. Verify ECS applies and removes instance scale-in protection as task placement changes.
4. Exercise a controlled instance refresh and confirm protected instances are replaced, ECS tasks drain and reschedule, and service health is maintained.
5. Exercise a controlled scale-in after confirming service availability and draining behavior.

**Acceptance criteria**

- ASG scale-in protection is enabled.
- ECS managed termination protection and managed draining are enabled.
- ASG permits one additional instance for sequential refresh capacity.
- Instance refresh explicitly replaces scale-in-protected instances.
- ECS can manage instance protection for task-bearing instances.
- Refresh, scale-in, and draining behavior is validated in AWS.

**Dependencies**

- ECS capacity provider and Auto Scaling group.
- Controlled deployment and scale-in testing.

**Evidence**

- Terraform configuration and regression test.
- Deployed capacity provider and ASG instance refresh configuration.
- Instance scale-in protection observations.

### HR-023 — EC2 Detailed Monitoring Cost Trade-off

**Priority:** P3 — Low
**Category:** Monitoring and operations
**Classification:** Accepted cost/observability trade-off
**Status:** Accepted; revisit before production

**Observation**

The EC2 launch template leaves detailed monitoring disabled. EC2 basic monitoring remains available, while detailed one-minute instance metrics are not enabled.

**Decision**

Detailed monitoring remains disabled to limit recurring costs for the development environment and its constrained budget. This is an observability trade-off, not a security control failure. The Terraform regression test preserves visibility of this decision.

**Required actions**

1. Reassess detailed monitoring when production availability and response-time objectives are defined.
2. Enable it only if the operational value justifies the recurring per-instance charge.
3. Ensure application, ECS, and infrastructure alarms provide sufficient coverage for the development environment.

**Acceptance criteria**

- The current cost decision is documented and tested.
- Monitoring requirements are reassessed before production.
- Any future enablement is reflected in Terraform and regression tests.

**Evidence**

- Launch template monitoring configuration.
- Terraform regression assertion.
- Monitoring and alarm review.

### HR-024 — Review Exception Logging for Sensitive-Data Exposure

**Priority:** P2 — Medium
**Category:** Application logging and data protection
**Classification:** Logging data-exposure review
**Status:** Open

**Observation**

The application records unhandled exceptions through the exception logger. The logging formatter serializes exception information, including formatted traceback details. Client-facing error responses are designed to avoid exposing internal exception details, but that does not establish that sensitive information is absent from server-side logs.

No confirmed sensitive-data disclosure has been established by the current evidence. The potential exposure depends on the contents of exception messages, traceback context, and the data accessible to log readers.

**Required actions**

1. Review exception messages and traceback content across application error paths.
2. Determine whether credentials, access tokens, session data, personal information, document contents, or other sensitive values can enter logged exceptions.
3. Review request and application logging paths for accidental serialization of sensitive data.
4. Establish appropriate redaction or sanitization where sensitive values could be logged.
5. Verify log access controls, retention, and downstream log forwarding.
6. Add regression tests proving representative sensitive values are not emitted in application logs.
7. Preserve useful diagnostic context without exposing secrets or unnecessary user data.

**Acceptance criteria**

- Exception logging has been reviewed for sensitive-data exposure.
- Sensitive values are excluded or reliably redacted from log output.
- Log access and retention are documented and appropriately restricted.
- Regression tests cover representative sensitive values and exception paths.
- Client responses continue to avoid exposing internal exception details.
- Remaining limitations are documented and assessed.

**Dependencies**

- Application exception handlers and logging configuration.
- Centralized logging and operational access controls.
- Security and privacy requirements for application log data.

**Evidence**

- `app/core/exceptions.py`.
- `app/core/logging.py`.
- `tests/unit/test_exceptions.py`.
- Relevant logging and exception-handling tests.
- Log access and retention configuration review.
- Sensitive-data redaction regression results.

## 12. Recommended Remediation Sequence

The following sequence groups work by dependency rather than suggesting that every item must be completed immediately.

| Sequence | Work items | Objective |
|---|---|---|
| 1 | HR-001 | Establish controlled deployment and live validation process. |
| 2 | HR-002, HR-012, HR-013 | Establish production frontend hosting and browser security controls. |
| 3 | HR-003 | Configure and validate production identity and redirect behavior. |
| 4 | HR-004, HR-005, HR-018, HR-022 | Validate WAF coverage, internal transport, and private bootstrap connectivity. |
| 5 | HR-006, HR-010, HR-023, HR-024 | Harden API documentation, exception logging, and validate alert delivery. |
| 6 | HR-008, HR-009, HR-021 | Improve audit coverage, KMS policy scoping, and retention governance. |
| 7 | HR-014, HR-015 | Evaluate document scanning and exceptional version-hygiene operations. |
| 8 | HR-016, HR-017 | Complete CI security gates and secure deployment identity. |
| 9 | HR-011, HR-019 | Review browser token storage and network resilience. |
| 10 | HR-007, HR-020 | Evaluate distributed tracing and cursor signing. |

The order may change when implementation dependencies or newly discovered risks justify reprioritization.

## 13. Risk Acceptance Requirements

An item should only be marked **Accepted risk** when the decision includes:

- A clear description of the residual risk.
- The reason remediation is not currently being performed.
- The expected impact and likelihood.
- Any compensating controls.
- The person or role authorizing acceptance.
- A review date or trigger for reassessment.

A deferred item is not automatically an accepted risk.

Deployment prerequisites must not be silently waived merely because the corresponding Terraform resource exists.

## 14. Change and Evidence Management

For each item, maintain:

1. Item identifier.
2. Current status.
3. Implementation date.
4. Relevant source files or AWS resources.
5. Test or validation evidence.
6. Any remaining limitations.
7. Risk acceptance or deferral rationale, where applicable.

After a change:

- Re-run relevant unit and integration tests.
- Re-run Terraform formatting and validation for infrastructure changes.
- Re-run applicable Checkov checks.
- Review the relevant security documentation.
- Record actual AWS validation separately from local validation.

Do not mark an item completed based solely on code modification.

## 15. Current Assessment

As of December 29, 2026:

- The AWS development environment is deployed, and the ECS API service is running.
- The deployed container image digest has been verified against the image assessed locally.
- Selected live validations include WAF sensitive-header redaction and controlled performance testing.
- The deployed image assessment records 16 unique HIGH-severity CVEs. These findings have been accepted as residual risk; they have not been remediated.
- Terraform formatting and validation have passed across all six active roots.
- The latest Checkov aggregate for the six active roots reports 1,387 passed, 0 failed, and 111 skipped. A separate full Terraform-directory scan reported five failures in the legacy monolith's optional frontend-hosting resources. These are aggregate scan counts, not unique findings.
- Backend and frontend automated test results are recorded in their respective validation reports; they should not be interpreted as proof of comprehensive live AWS assurance.
- Comprehensive live validation of IAM, Cognito, KMS, S3, network enforcement, CloudTrail, alerting, Lambda operations, and recovery remains outstanding.
- Production frontend hosting and complete CI/CD security enforcement remain outstanding.

The open items in this register should be tracked through implementation and evidence collection. Their presence does not imply that each item is an exploitable vulnerability.

## 16. Conclusion

This register establishes a practical remediation and validation backlog for the AWS Secure Infrastructure Blueprint.

The immediate focus is to complete live security assurance for the deployed development environment, address or formally track residual risks, demonstrate operational monitoring and recovery, and establish production readiness. Frontend hosting and complete CI/CD security enforcement remain outstanding.

Further defense-in-depth improvements should be implemented according to their assessed value, operational cost, and impact on the architecture.

The register should be reviewed whenever the architecture changes, a new security finding is confirmed, or deployment validation reveals a discrepancy.
