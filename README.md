# AWS Secure Infrastructure Blueprint

**A security-focused, multi-tenant document exchange platform built with AWS, FastAPI, React, and Terraform.**

Designs and implements a secure document submission and review system, with tenant isolation, identity governance, encrypted storage, serverless lifecycle automation, container security, and security-focused infrastructure delivery.

> **Project status:** Local implementation and the verification checks listed below have been completed. AWS infrastructure has not been deployed. GitHub Actions workflow definitions have passed local validation, but complete remote CI, security, deployment, and live AWS validation remain outstanding. The Lambda signing workflow had a failed remote run due to an S3 access error; investigation is deferred.

## Project at a glance

| Measure | Implementation |
|---|---:|
| Application roles | **3** — Submitter, Reviewer, Tenant Admin |
| Lambda functions | **5** lifecycle and identity functions |
| Terraform roots | **6** — 1 bootstrap + 5 development roots |
| Development deployment units | **5** independently selectable roots |
| Availability Zones | **2** — ap-south-1 |
| Supported document formats | **3** — PDF, JPEG, PNG |
| Maximum document upload | **10 MiB** |
| Python tests | **1,940 passed** |
| Python subtests | **55 passed** |
| Frontend tests | **264 passed** |
| Checkov | **1,215 passed, 0 failed** |

*These are local verification results, not evidence of production deployment. Eight Python tests and 111 Checkov checks were skipped; see the verification section.*

## Architecture at a glance

### Application code map

The map links the React client, FastAPI routes, application services, tenant authorization, repositories, and storage implementation to their source files. The standalone Mermaid source is available at `docs/architecture/diagrams/application-code-map.mmd`.

```mermaid
%% Application code map — Secure Multi-Tenant Document Exchange Platform
flowchart TD

subgraph group_client["User experience"]
  node_frontend["React application<br/>[App.tsx]"]
  node_auth_ui["Authentication UI<br/>[AuthProvider.tsx]"]
  node_tenant_ui["Tenant experience<br/>[TenantProvider.tsx]"]
  node_submission_ui["Submission pages<br/>[SubmissionDetailPage.tsx]"]
  node_api_client["API services<br/>[apiServices.ts]"]
end

subgraph group_identity["Identity and access"]
  node_auth_verify["Token verification<br/>[security.py]"]
  node_jwks["JWKS provider<br/>[jwks.py]"]
  node_authorization["Tenant authorization<br/>[authorization.py]"]
end

subgraph group_api["API and workflows"]
  node_app["FastAPI application<br/>[main.py]"]
  node_router["API router<br/>[router.py]"]
  node_config["Application settings<br/>[config.py]"]
  node_submission_api["Submission endpoints<br/>[submissions.py]"]
  node_workflow_api["Workflow endpoints<br/>[workflow.py]"]
  node_documents_api["Document endpoints<br/>[documents.py]"]
  node_tenant_api["Tenant endpoints<br/>[tenants.py]"]
  node_invitations_api["Invitation endpoints<br/>[invitations.py]"]
  node_audit_api["Audit endpoints<br/>[audit.py]"]
  node_submission_service["Submission service<br/>[submissions.py]"]
  node_workflow_service["Workflow service<br/>[workflow.py]"]
  node_document_service["Document service<br/>[documents.py]"]
  node_tenant_service["Tenant services<br/>[tenants.py]"]
  node_membership_service["Membership service<br/>[memberships.py]"]
  node_invitation_service["Invitation service<br/>[invitations.py]"]
  node_audit_service["Audit service<br/>[audit.py]"]
end

subgraph group_data["Persistence and storage"]
  node_storage_service["S3 storage service<br/>[storage.py]"]
  node_submission_repo[("Submission repository<br/>[submission.py]")]
  node_document_repo[("Document repository<br/>[document.py]")]
  node_membership_repo[("Membership repository<br/>[membership.py]")]
  node_tenant_repo[("Tenant repository<br/>[tenant.py]")]
  node_invitation_repo[("Invitation repository<br/>[invitations.py]")]
  node_audit_repo[("Audit repository<br/>[audit.py]")]
end

node_user(("User / browser"))
node_cognito["Amazon Cognito"]
node_api_gateway["API Gateway"]

node_user -->|"uses"| node_frontend
node_frontend -->|"provides"| node_auth_ui
node_frontend -->|"routes through"| node_tenant_ui
node_frontend -->|"routes to"| node_submission_ui
node_auth_ui -.->|"authenticates"| node_cognito
node_frontend -.->|"uses"| node_api_client
node_api_client -.->|"sends requests"| node_api_gateway
node_user -->|"signs in"| node_cognito
node_api_gateway -->|"forwards requests"| node_app
node_config -->|"configures"| node_app
node_app -->|"mounts"| node_router
node_app -.->|"application security"| node_auth_verify
node_auth_verify -->|"gets signing key"| node_jwks
node_authorization -->|"reads membership"| node_membership_repo
node_router -->|"registers"| node_submission_api
node_router -->|"registers"| node_documents_api
node_router -->|"registers"| node_workflow_api
node_router -->|"registers"| node_tenant_api
node_router -->|"registers"| node_invitations_api
node_router -->|"registers"| node_audit_api
node_submission_api -->|"delegates"| node_submission_service
node_workflow_api -->|"delegates"| node_workflow_service
node_documents_api -->|"delegates"| node_document_service
node_tenant_api -->|"delegates"| node_tenant_service
node_tenant_api -->|"delegates"| node_membership_service
node_invitations_api -->|"delegates"| node_invitation_service
node_audit_api -->|"delegates"| node_audit_service
node_submission_service -->|"uses"| node_submission_repo
node_workflow_service -.->|"uses"| node_submission_repo
node_document_service -->|"uses"| node_document_repo
node_document_service -->|"uses"| node_submission_repo
node_document_service -->|"validates and signs"| node_storage_service
node_tenant_service -.->|"uses"| node_tenant_repo
node_membership_service -.->|"uses"| node_membership_repo
node_invitation_service -.->|"uses"| node_invitation_repo
node_audit_service -->|"uses"| node_audit_repo
node_audit_service -->|"reads submissions"| node_submission_repo

click node_frontend "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/frontend/src/App.tsx"
click node_auth_ui "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/frontend/src/features/auth/AuthProvider.tsx"
click node_tenant_ui "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/frontend/src/features/tenants/TenantProvider.tsx"
click node_submission_ui "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/frontend/src/pages/SubmissionDetailPage.tsx"
click node_api_client "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/frontend/src/lib/apiServices.ts"
click node_app "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/main.py"
click node_router "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/router.py"
click node_auth_verify "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/core/security.py"
click node_jwks "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/core/jwks.py"
click node_authorization "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/core/authorization.py"
click node_config "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/core/config.py"
click node_submission_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/submissions.py"
click node_workflow_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/workflow.py"
click node_documents_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/documents.py"
click node_tenant_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/tenants.py"
click node_invitations_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/invitations.py"
click node_audit_api "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/api/v1/endpoints/audit.py"
click node_submission_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/submissions.py"
click node_workflow_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/workflow.py"
click node_document_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/documents.py"
click node_storage_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/storage.py"
click node_tenant_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/tenants.py"
click node_membership_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/memberships.py"
click node_invitation_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/invitations.py"
click node_audit_service "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/services/audit.py"
click node_submission_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/submission.py"
click node_document_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/document.py"
click node_membership_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/membership.py"
click node_tenant_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/tenant.py"
click node_invitation_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/invitations.py"
click node_audit_repo "https://github.com/0xh4rshbyte/aws-secure-document-exchange/blob/main/app/repositories/audit.py"

classDef toneNeutral fill:#f8fafc,stroke:#334155,stroke-width:1.5px,color:#0f172a
classDef toneBlue fill:#dbeafe,stroke:#2563eb,stroke-width:1.5px,color:#172554
classDef toneAmber fill:#fef3c7,stroke:#d97706,stroke-width:1.5px,color:#78350f
classDef toneMint fill:#dcfce7,stroke:#16a34a,stroke-width:1.5px,color:#14532d
classDef toneRose fill:#ffe4e6,stroke:#e11d48,stroke-width:1.5px,color:#881337
classDef toneIndigo fill:#e0e7ff,stroke:#4f46e5,stroke-width:1.5px,color:#312e81
classDef toneTeal fill:#ccfbf1,stroke:#0f766e,stroke-width:1.5px,color:#134e4a
class node_frontend,node_auth_ui,node_tenant_ui,node_submission_ui,node_api_client,node_user toneBlue
class node_auth_verify,node_jwks,node_authorization toneAmber
class node_app,node_router,node_config,node_submission_api,node_workflow_api,node_documents_api,node_tenant_api,node_invitations_api,node_audit_api,node_submission_service,node_workflow_service,node_document_service,node_tenant_service,node_membership_service,node_invitation_service,node_audit_service,node_api_gateway toneMint
class node_storage_service,node_submission_repo,node_document_repo,node_membership_repo,node_tenant_repo,node_invitation_repo,node_audit_repo toneRose
class node_cognito toneIndigo
```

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
| Python `pytest -q` | **1,940 passed, 8 skipped** |
| Python subtests | **55 passed** |
| Frontend tests | **264 passed across 21 test files** |
| TypeScript build | Passed |
| ESLint | Passed |
| Frontend production build | Passed |
| Terraform formatting | Passed |
| Terraform validation | Passed across all 6 active roots |
| Bootstrap Terraform tests | **7 passed, 0 failed** |
| Checkov 3.4.3 | **1,215 passed, 0 failed, 111 skipped** |
| TFLint | Passed across all 6 active roots |
| GitHub Actions `actionlint` | Passed |
| Gitleaks | No leaks found in source/config scan; generated caches and virtual environments excluded |
| Lambda packaging tests | Passed |
| Docker build and health check | Passed |

The eight skipped Python tests require LocalStack (`RUN_LOCALSTACK_TESTS=1`). The 111 skipped Checkov checks are reported by the local scans; skipped checks are not counted as passes.

These results establish local validation only. Full GitHub-hosted CI/security/deployment execution and live AWS integration testing remain outstanding.

## Deployment and known limitations

- **AWS deployment:** Not completed; no live infrastructure validation is claimed.
- **Remote workflows:** Workflow definitions were reviewed and locally linted; complete successful remote execution is not established.
- **Lambda signing:** A remote signing workflow failed because the signing process could not access its S3 bucket. Investigation is deferred; successful signing and deployment enforcement are unverified.
- **Frontend hosting:** Optional S3/CloudFront hosting is configured in Terraform but disabled by default and not live-validated.
- **Container vulnerabilities:** Historical Trivy assessment identified unfixed HIGH-severity vulnerabilities in some Debian base-image packages. The findings are documented; the project does not claim a vulnerability-free image.
- **Transport identity:** HTTPS is configured on internal application paths, but peer-authentication validation remains outstanding.
- **Document inspection:** File-signature checks are not malware scanning or full sanitization.
- **Operational controls:** GitHub environment protections, branch-protection enforcement, and post-deployment AWS validation require separate evidence.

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
| [Container vulnerability assessment](docs/security/container-vulnerability-risk-assessment.md) | Container findings and risk treatment |
| [Tenant-admin provisioning runbook](docs/runbooks/tenant-admin-provisioning.md) | Tenant administrator provisioning procedure |

---

**Engineering focus:** secure application design, cloud IAM governance, tenant isolation, infrastructure as code, security automation, and evidence-based validation.
