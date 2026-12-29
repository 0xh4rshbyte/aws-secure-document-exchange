# Security Test Report

**Project:** AWS Secure Document Exchange
**Environment:** Development
**AWS Region:** ap-south-1
**AWS Account:** 117088935455
**Test date:** 28 December 2026

## 1. Executive Summary

The deployed AWS Secure Document Exchange application underwent application security testing, authentication and authorization testing, tenant-isolation validation, container security inspection, dependency auditing, and live AWS configuration review.

The results demonstrate effective authentication enforcement, tenant-scoped authorization, container hardening, and restrictive network security controls.

However, the container vulnerability scan identified findings requiring further triage. Rate-limiting configuration was verified but behavioural enforcement was not independently established.

**Overall assessment: Security controls validated in several important areas; vulnerability remediation and remaining control verification are outstanding.**

## 2. Authentication and Authorization

### Application authentication

Tests performed:

- Requests without authentication credentials.
- Requests with invalid bearer tokens.
- Authenticated requests using valid Cognito tokens.

Results:

| Test | Result |
|---|---|
| Unauthenticated API request | HTTP 401 |
| Invalid bearer token | HTTP 401 |
| Valid authenticated request | HTTP 200 |
| Authenticated tenant listing | Successful |

**Assessment: PASS**

The API rejects unauthenticated and invalid-token requests while accepting valid authenticated requests.

### Authorization and RBAC

Application code review covered:

- Tenant membership validation.
- Active membership enforcement.
- Role validation.
- Submitter ownership checks.
- Reviewer access restrictions.
- Tenant-scoped document access.
- Submission authorization.

The application validates the relationship between the authenticated user, tenant membership, and requested resource before performing sensitive document operations.

**Assessment: PASS for reviewed authorization paths.**

## 3. Tenant Isolation

The following security properties were reviewed:

1. URL tenant identifiers must match authenticated tenant membership.
2. Membership must belong to the authenticated user.
3. Inactive memberships are rejected.
4. Submission records must match the requested tenant and submission.
5. Submitters can access only their own permitted submissions.
6. Document lookups are tenant-scoped.
7. Upload and download URL generation occurs after authorization checks.
8. Returned document metadata is validated against the requested resource.

Existing regression tests cover cross-tenant document listing, upload, download, submission access, audit cursors, and invitation authorization.

Focused test execution:

```bash
pytest -q \
  tests/unit/test_authentication.py \
  tests/unit/test_auth_api.py \
  tests/unit/test_tenant_authorization.py \
  tests/unit/test_submission_authorization.py \
  tests/unit/test_document_service.py \
  tests/integration/test_documents_api.py
```

**Result: 233 passed in 2.59 seconds.**

**Assessment: PASS for reviewed code paths and regression tests.**

This is not a claim that every possible cross-tenant attack has been exhaustively tested.

## 4. Container Security

Deployed ECS task definition: `cloudsec-document-api:8`

Live configuration inspected:

| Control | Configuration | Assessment |
|---|---|---|
| Container user | UID 10001 | PASS |
| Privileged mode | Disabled | PASS |
| Root filesystem | Read-only | PASS |
| Linux capabilities | ALL dropped | PASS |
| Additional capabilities | None | PASS |
| Init process | Enabled | PASS |
| Temporary filesystem | `/tmp` with noexec, nosuid, nodev | PASS |
| Container image | Pinned by SHA-256 digest | PASS |

The application runs as a non-root user with a read-only root filesystem and restricted Linux capabilities.

**Assessment: PASS for inspected runtime hardening controls.**

## 5. Network Security

Live AWS security group and load balancer configuration was inspected.

### ECS task security group

- Inbound TCP 8080 only from the ALB security group.
- Outbound TCP 443 restricted to S3 and DynamoDB managed prefix lists.
- No unrestricted internet egress rule observed.

### Application Load Balancer

- Internal ALB.
- HTTPS listener on port 443.
- Inbound access restricted to the VPC Link security group.
- Outbound TCP 8080 restricted to the ECS task security group.

### Target health

- Target: `10.20.12.22:8080`
- Health status: Healthy.

**Assessment: PASS for inspected ALB and ECS security group boundaries.**

This assessment is limited to the inspected network controls and does not constitute a complete network penetration test.

## 6. Dependency Security

### Runtime Python dependencies

The runtime dependency export from `uv.lock` contained 45 packages.

`pip-audit` reported:

**No known vulnerabilities in the audited runtime dependency set.**

### Local development environment

A separate audit of the active local virtual environment identified 55 vulnerability records across six packages:

- asteval
- ecdsa
- filelock
- orjson
- pillow
- pip

These findings were not present in the audited runtime lock export.

They must remain tracked as development-environment findings rather than being incorrectly attributed to the deployed runtime image.

**Assessment: PASS for audited runtime dependencies; development-environment findings require separate review.**

## 7. Container Image Vulnerability Scan

The deployed container image was scanned using Trivy 0.76.2.

Image:

`cloudsec-document-api@sha256:ca9c875bad3ab1eedb8aaa13039e633a55cd0a8e15a61e95add873cfa85f9ed7`

Scan summary:

| Category | Result |
|---|---:|
| Scan records | 136 |
| Unique CVEs | 68 |
| Critical | 0 |
| High | 53 |
| Medium | 83 |

The severity counts represent scan records and should not be interpreted as unique CVE counts.

Findings were associated with Debian operating-system packages.

Additional investigation established:

- The image uses Debian 13.8.
- Installed package versions were checked against available package candidates.
- `apt-get update` did not identify available package upgrades in the inspected image environment.
- A temporary image build using `apt-get upgrade` did not eliminate the existing findings and introduced additional setuptools findings.
- Some Trivy findings require Debian tracker verification and exploitability assessment.

**Assessment: REVIEW REQUIRED.**

The vulnerability findings must not be classified as false positives solely because the affected utilities are not directly invoked by application code.

Each finding requires consideration of:

- Debian security status.
- Installed package version.
- Available security fixes.
- Exploit prerequisites.
- Application exposure.
- Runtime privileges.
- Actual reachability.

Zero Critical findings does not mean the image is vulnerability-free.

## 8. API Rate Limiting and WAF

Live configuration was verified against the Terraform configuration.

### API Gateway

| Setting | Value |
|---|---:|
| Rate limit | 5 requests/second |
| Burst limit | 10 |
| Access logging | Enabled |
| Detailed data tracing | Disabled |

### AWS WAF

The deployed WAF includes:

- AWSManagedRulesKnownBadInputsRuleSet
- AWSManagedRulesAnonymousIpList
- AWSManagedRulesCommonRuleSet
- ApiRateLimit

Rate-based rule:

| Setting | Value |
|---|---:|
| Threshold | 300 requests |
| Evaluation window | 300 seconds |
| Aggregation key | Source IP |
| Action | Block |

**Assessment: PASS for configuration verification.**

Behavioural enforcement under controlled threshold-exceeding traffic remains unverified.

## 9. Security Test Summary

| Security control | Result |
|---|---|
| Unauthenticated request rejection | PASS |
| Invalid-token rejection | PASS |
| Valid authentication | PASS |
| Tenant membership validation | PASS |
| Role-based authorization | PASS |
| Cross-tenant regression tests | PASS |
| Document ownership enforcement | PASS |
| Container non-root execution | PASS |
| Read-only root filesystem | PASS |
| Linux capability restrictions | PASS |
| ECS network restrictions | PASS |
| ALB network restrictions | PASS |
| Runtime dependency audit | PASS |
| Container vulnerability scan | REVIEW REQUIRED |
| Development dependency audit | REVIEW REQUIRED |
| API Gateway throttling configuration | VERIFIED |
| WAF rate-based configuration | VERIFIED |
| Rate-limit behavioural testing | PENDING |

## 10. Outstanding Security Work

The following items remain before claiming comprehensive security validation:

1. Triage and document all relevant Trivy vulnerability findings.
2. Review and resolve applicable development dependency vulnerabilities.
3. Perform controlled API Gateway throttling verification.
4. Perform controlled WAF rate-limit verification.
5. Complete any remaining IAM privilege and policy regression review.
6. Retest and document any remediated findings.

## 11. Final Assessment

The application demonstrates strong security controls across authentication, tenant authorization, document ownership enforcement, container hardening, and inspected network boundaries.

Runtime Python dependencies passed the recorded vulnerability audit.

The deployed container image still has vulnerability findings requiring package-level and exploitability assessment. Rate-limiting behaviour also requires additional validation.

**Final status: PARTIALLY VALIDATED — core application and infrastructure security controls passed their recorded tests; vulnerability triage and outstanding behavioural tests remain open.**
