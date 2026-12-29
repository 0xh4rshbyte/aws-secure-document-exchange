# AWS Secure Infrastructure Blueprint

**A security-focused, multi-tenant document exchange platform built with AWS, FastAPI, React, and Terraform.**

Designs and implements a secure document submission and review system, with tenant isolation, identity governance, encrypted storage, serverless lifecycle automation, container security, and security-focused infrastructure delivery.

> **Project status:** The development environment has been deployed to AWS, and selected live validations have been completed. Local implementation and verification results are documented below. Comprehensive live security assurance, validation of remaining operational controls, and production-readiness assessment remain outstanding.

## Project demo

[▶ Watch the 55-second project demonstration (MP4)](docs/media/aws-secure-infrastructure-blueprint-demo.mp4)

## Engineering impact

| Engineering outcome | Implemented capability and measurable scope |
|---|---|
| Tenant isolation | **3 application roles** — Submitter, Reviewer, Tenant Admin — with tenant membership and resource-level authorization |
| Least-privilege governance | **19 IAM role definitions** backed by **19 dedicated permissions-boundary policies**; 17 of each are enabled by default, with 2 optional deployment identities feature-gated off |
| Modular infrastructure delivery | **5 independently deployable development roots** plus 1 bootstrap root |
| Secure deployment identity | **2 OIDC roles** separating Terraform planning and deployment, avoiding long-lived AWS access keys in the workflow |
| Automated operations | **5 Lambda functions** supporting document lifecycle and identity workflows |
| Network security | **2 Availability Zones** in `ap-south-1`, with private application workloads |
| Controlled document exchange | **3 supported formats** — PDF, JPEG, PNG — with a **10 MiB upload limit** |

*These figures describe implemented capabilities and infrastructure design, not measured production outcomes. The development environment is deployed; selected live validations are complete, while comprehensive security assurance remains outstanding.*

## Architecture at a glance

### Application architecture

The request path uses Cognito authentication, API Gateway authorization, WAF protection, private VPC connectivity, and an internal load balancer before reaching the ECS-hosted API. Application authorization separately enforces tenant membership and resource access.

```mermaid
flowchart TD
    User["User / Browser"]
    Frontend["React frontend"]
    Cognito["Amazon Cognito"]
    WAF["AWS WAF"]
    API["API Gateway REST API<br/>Cognito authorizer and access scope"]
    Link["VPC Link V2"]
    ALB["Internal Application Load Balancer<br/>HTTPS 443"]
    ECS["ECS document API tasks<br/>HTTPS 8080"]
    Capacity["ECS capacity provider"]
    ECR["Amazon ECR"]
    S3["Private document bucket<br/>Versioning, SSE-KMS, S3 gateway endpoint"]
    DDB["DynamoDB<br/>Application and audit state, gateway endpoint"]
    Scheduler["EventBridge Scheduler"]
    Lambda["Scheduled document lifecycle Lambda<br/>Outside the VPC"]
    Security["CloudTrail / CloudWatch / SNS"]
    OptionalHosting["Optional S3 / CloudFront frontend hosting<br/>Disabled by default"]

    User --> Frontend
    Frontend --> Cognito
    Frontend -->|HTTPS access token| WAF
    WAF --> API
    API -->|Cognito-authenticated request| Link
    Link -->|Private HTTPS| ALB
    ALB -->|HTTPS 8080| ECS
    Capacity -.->|Compute capacity| ECS

    ECS -->|HTTPS via S3 gateway endpoint| S3
    ECS -->|HTTPS via DynamoDB gateway endpoint| DDB

    Scheduler --> Lambda
    Lambda --> S3
    Lambda --> DDB
    ECR -.->|Container image| ECS

    ECS -.-> Security
    Lambda -.-> Security

    Frontend -.->|Optional; disabled by default| OptionalHosting
```

### Infrastructure delivery workflow

The deployment workflow separates planning from applying. Apply is opt-in, uses a separate role and environment, and verifies saved-plan provenance before applying the saved plan. The bootstrap root is a separate operation.

```mermaid
flowchart TD
    Trigger["Manual GitHub Actions workflow_dispatch"]
    Guard["Repository and branch guards"]
    Select["Select one of five development Terraform roots"]

    PlanEnv["GitHub environment: terraform-plan"]
    PlanRole["Dedicated Terraform plan OIDC role"]
    Validate["Validate configuration and prerequisites"]
    Handoff["Resolve and validate root handoffs"]
    SavedPlan["Generate saved Terraform plan"]
    Provenance["Capture plan and state provenance"]
    Artifact["Upload terraform-dev-plan artifact<br/>One-day retention"]

    Decision{"Apply explicitly enabled?"}
    ApplyEnv["GitHub environment: terraform-dev-apply"]
    ApplyRole["Separate Terraform apply OIDC role"]
    Download["Download saved plan"]
    Verify["Verify plan provenance"]
    Apply["Apply the exact saved plan"]
    Attestation["Publish applied-state attestation"]

    Bootstrap["Separate bootstrap root<br/>Local state and backend setup"]

    Trigger --> Guard
    Guard --> Select
    Select --> PlanEnv
    PlanEnv --> PlanRole
    PlanRole --> Validate
    Validate --> Handoff
    Handoff --> SavedPlan
    SavedPlan --> Provenance
    Provenance --> Artifact
    Artifact --> Decision

    Decision -->|No; default| Complete["Plan only; no infrastructure changes"]
    Decision -->|Yes| ApplyEnv
    ApplyEnv --> ApplyRole
    ApplyRole --> Download
    Download --> Verify
    Verify --> Apply
    Apply --> Attestation
```

## Repository map

```text
.
├── .github/workflows/       # CI, security, deployment and release workflows
├── app/                     # FastAPI backend and application services
├── frontend/                # React + TypeScript frontend
├── lambda/                  # Five lifecycle and identity Lambda functions
├── terraform/
│   ├── bootstrap/           # Remote-state and bootstrap infrastructure
│   ├── environments/dev/    # Five independent development roots
│   ├── modules/             # Shared Terraform modules
│   └── legacy/dev-monolith/ # Archived former monolithic root
├── docs/
│   ├── architecture/        # Architecture and deployment diagrams
│   ├── runbooks/            # Operational procedures
│   ├── security/            # Security reviews, controls and risk register
│   └── threat-model/        # Application threat model
├── evidence/                # Security assessment evidence
├── scripts/                 # Deployment, validation and support utilities
├── tests/                   # Unit, integration and regression tests
├── Dockerfile
└── pyproject.toml
```

## Security engineering highlights

| Domain | Implemented design |
|---|---|
| Authentication | Amazon Cognito, RS256 JWT verification, issuer/expiry/token-type/client/scope validation, JWKS synchronization |
| Tenant isolation | Strongly consistent membership reads, tenant and ownership checks, resource-level authorization |
| Workflow integrity | Conditional DynamoDB writes and transaction-level reviewer authorization |
| Document storage | Private S3 storage, SSE-KMS, server-generated object keys, short-lived presigned requests, object-version verification |
| Network architecture | Private application subnets, internal ALB, VPC Link V2, security-group restrictions, VPC endpoints |
| Edge protection | AWS WAF associated with API Gateway |
| Identity governance | Scoped IAM roles and policies, permissions-boundary configuration, GitHub OIDC deployment roles |
| Audit and monitoring | CloudTrail, CloudWatch logs and alarms, SNS notifications |
| Infrastructure assurance | Terraform validation, Checkov, TFLint, Gitleaks and dependency/container scanning |

### Application roles

| Role | Responsibility |
|---|---|
| `SUBMITTER` | Create submissions, upload supported documents, and view own submissions |
| `REVIEWER` | Review tenant-scoped submissions, access eligible documents, and perform permitted workflow transitions |
| `TENANT_ADMIN` | Manage tenant memberships and inspect tenant audit events |

Tenant administrators do not automatically receive document-content access. Backend authorization is the security boundary; frontend route protection is not.

### Document controls

- PDF, JPEG and PNG uploads, limited to 10 MiB.
- Server-generated object keys and short-lived presigned upload/download requests.
- SSE-KMS encryption and exact KMS key validation.
- Exact S3 object-version verification.
- Document ownership and workflow-state checks.
- Automated cleanup of expired and unaccepted document versions.

File-signature checks provide basic content validation. **Malware scanning and full document sanitization are not implemented.**

### Lifecycle automation

Five Lambda functions handle:

1. Cognito JWKS synchronization.
2. Expiry of pending document upload reservations.
3. Cleanup of expired document object versions.
4. Metadata finalization after object cleanup and verification.
5. S3 document-version hygiene while preserving accepted versions.

The workers use conditional DynamoDB operations, bounded processing, pagination validation, scoped IAM permissions, and failure handling.

## Infrastructure and delivery

### Terraform architecture

The six independent Terraform roots are:

| Root | Responsibility |
|---|---|
| `terraform/bootstrap/` | Bootstrap resources and remote-state infrastructure |
| `terraform/environments/dev/foundation/` | Foundational AWS infrastructure |
| `terraform/environments/dev/boundary-administration/` | Permissions-boundary administration |
| `terraform/environments/dev/oidc-administration/` | OIDC administration |
| `terraform/environments/dev/iam-governance/` | IAM roles, policies and governance |
| `terraform/environments/dev/workloads/` | Application workloads |

The former monolithic development configuration is archived in `terraform/legacy/dev-monolith/`; it is not an active deployment root.

The bootstrap root uses local state to establish remote-state infrastructure. The five development roots use separate state keys and explicit inter-root handoffs.

### CI/CD and security automation

Six GitHub Actions workflow files are present. The main workflows are:

- **Continuous integration (`ci.yml`):** Python 3.12/3.14 test matrix, DynamoDB Local integration service, Ruff, compilation checks, frontend tests/build, Terraform formatting and validation, TFLint, container build validation, and Lambda packaging.
- **Security (`security.yml`):** Gitleaks, `pip-audit`, `npm audit`, Checkov, and Trivy container scanning.
- **Terraform deployment (`terraform-deploy.yml`):** Manual selection of one of five development roots, OIDC-based plan/apply roles, root-handoff validation, saved plans, provenance checks, and opt-in apply.

Backend image publishing, frontend deployment, and Lambda signing are defined in separate workflows.

The Terraform deployment workflow defaults to plan-only. Applying requires explicit opt-in and a separate apply job. The saved plan is retained as an artifact for one day.

CI and security workflow actions are pinned to full commit SHAs. Some deployment workflow actions remain tag-pinned. GitHub environment names do not prove that required reviewers or protection rules are configured.

## Verification results

Latest recorded local verification:

| Check | Result |
|---|---:|
| Python `pytest -q` | **1,968 passed, 8 skipped** |
| Python subtests | **55 passed** |
| Frontend tests | **264 passed across 21 test files** |
| TypeScript build | Passed |
| ESLint | Passed |
| Frontend production build | Passed |
| Terraform formatting | Passed |
| Terraform validation | Passed across all 6 active roots |
| Bootstrap Terraform tests | **7 passed, 0 failed** |
| Checkov 3.4.3 | **1,387 passed, 0 failed, 111 skipped** |
| TFLint | Passed across all 6 active roots |
| GitHub Actions `actionlint` | Passed |
| Gitleaks | No leaks found in source/config scan; generated caches and virtual environments excluded |
| Lambda packaging tests | Passed |
| Docker build and health check | Passed |

The eight skipped Python tests require LocalStack (`RUN_LOCALSTACK_TESTS=1`). The 111 skipped Checkov checks are reported by the local scans; skipped checks are not counted as passes.

These results establish local validation. The Checkov totals cover the six active Terraform roots; the separate legacy monolith scan reported five failures in optional frontend-hosting resources. Complete GitHub-hosted workflow execution and comprehensive live AWS integration testing remain outstanding. Selected live checks are documented separately.

## Deployment and known limitations

- **AWS deployment:** The development environment is deployed. The ECS API service is running, and the deployed image digest has been verified.
- **Live validation:** Selected checks include WAF sensitive-header redaction and controlled performance testing. These do not constitute comprehensive AWS security assurance.
- **Remote workflows:** Workflow definitions have been reviewed and locally linted; complete successful remote execution is not established.
- **Lambda signing:** Successful live signing and deployment enforcement have not been independently verified.
- **Frontend hosting:** Optional S3/CloudFront hosting is configured in Terraform but disabled by default and not live-validated.
- **Container vulnerabilities:** The deployed image assessment records 16 unique HIGH-severity CVEs. These findings have been accepted as residual risk, not remediated. See the dated assessment and image-security report.
- **Transport identity:** HTTPS is configured on internal application paths, but peer-authentication validation remains outstanding.
- **Document inspection:** File-signature checks are not malware scanning or full sanitization.
- **Operational controls:** Comprehensive IAM, Cognito, KMS, S3, audit-delivery, alerting, recovery, and production-readiness validation remains outstanding.

## Detailed documentation

| Document | What it covers |
|---|---|
| [Application architecture](docs/architecture/application-architecture.md) | Application components and request flow |
| [AWS network architecture](docs/architecture/aws-network-architecture.md) | VPC, subnets, endpoints and network paths |
| [IaC security pipeline](docs/architecture/iac-security-pipeline.md) | CI/CD and Terraform security controls |
| [Security review overview](docs/security/security-review-overview.md) | Consolidated security assessment |
| [Security controls matrix](docs/security/security-controls-matrix.md) | Control implementation and validation status |
| [Security hardening register](docs/security/security-hardening-register.md) | Open risks, remediation and validation status |
| [Application threat model](docs/threat-model/application-threat-model.md) | Threats, trust boundaries and mitigations |
| [Container image security assessment](docs/security/container-image-security-assessment.md) | Deployed image security posture and assessment method |
| [Current container vulnerability assessment](docs/security/container-vulnerability-risk-assessment-2026-12-29.md) | Deployed image findings and accepted residual risk |
| [Historical container vulnerability assessment](docs/security/container-vulnerability-risk-assessment.md) | Earlier image assessment |
| [WAF sensitive-header redaction](docs/security/waf-sensitive-header-redaction.md) | WAF logging redaction configuration and live validation |
| [Security test report](docs/testing/security/security-test-report.md) | Security test results and limitations |
| [Performance test report](docs/testing/performance/performance-test-report.md) | Controlled performance test results |
| [Container vulnerability assessment](docs/security/container-vulnerability-risk-assessment.md) | Container findings and risk treatment |
| [Tenant-admin provisioning runbook](docs/runbooks/tenant-admin-provisioning.md) | Tenant administrator provisioning procedure |

---

**Engineering focus:** secure application design, cloud IAM governance, tenant isolation, infrastructure as code, security automation, and evidence-based validation.
