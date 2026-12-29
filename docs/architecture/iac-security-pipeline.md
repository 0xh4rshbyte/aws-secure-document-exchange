# Infrastructure-as-Code Security Pipeline

**Project:** AWS Secure Infrastructure Blueprint  
**Document:** Infrastructure-as-Code Security Pipeline  
**Version:** 2.2
**Review date:** 19 December 2026
**Status:** CI, security scanning, and a manually dispatched Terraform deployment workflow are implemented and locally reviewed; remote GitHub Actions execution and AWS deployment remain unverified.

---

## 1. Objective

The objective of this pipeline is to integrate security validation into the development lifecycle of the AWS Secure Infrastructure Blueprint.

The pipeline combines infrastructure validation, static security analysis, application testing, dependency vulnerability scanning, secret detection and container image scanning.

The primary objectives are:

- Detect infrastructure misconfigurations before deployment.
- Identify insecure Terraform configurations.
- Enforce consistent infrastructure formatting and validation.
- Detect vulnerable application dependencies.
- Prevent accidental exposure of credentials and secrets.
- Identify container image vulnerabilities.
- Validate backend and frontend changes through automated tests.
- Provide repeatable security checks through GitHub Actions.
- Maintain documented risk decisions for accepted scanner findings.

The repository maintains CI and security-scanning workflows alongside a separate, manually dispatched Terraform deployment workflow. It supports saved-plan generation and an explicitly opt-in apply path; it is not triggered automatically by pushes or pull requests. Remote execution and AWS deployment remain unverified.

## 2. Pipeline Architecture

The repository maintains three GitHub Actions workflows.

| Workflow | File | Trigger | Responsibility |
|---|---|---|---|
| Continuous Integration | `.github/workflows/ci.yml` | Push to main, pull requests targeting main, manual dispatch | Backend, frontend, Terraform, and container build validation |
| Security Scanning | `.github/workflows/security.yml` | Push to main, pull requests targeting main, manual dispatch, weekly schedule | Secret detection, dependency auditing, infrastructure security scanning, and container scanning |
| Terraform Deployment | `.github/workflows/terraform-deploy.yml` | Manual workflow_dispatch only | Root-scoped Terraform planning and explicitly opt-in apply |

The security workflow runs weekly at Monday 02:30 UTC.

The CI and security workflows are validation workflows and do not require AWS deployment credentials.

The Terraform deployment workflow is separate:

- It is restricted by workflow conditions to the expected repository and main branch.
- The operator selects one of five supported Terraform roots.
- The plan job uses the terraform-plan environment and a dedicated OIDC role.
- The apply input defaults to false; apply runs only when explicitly enabled.
- The apply job uses a separate environment and OIDC role.
- The saved plan and provenance metadata are uploaded as an artifact retained for one day.
- The apply job verifies plan provenance before applying that exact saved plan.
- A state attestation is published after successful apply.

The deployment workflow uses AWS credentials through GitHub OIDC. This does not apply to the CI and security workflows.

Workflow environment names do not prove that GitHub environment protection rules or required reviewers are configured. Those settings require independent verification. Workflow inspection also does not establish successful remote execution.

Deployment concurrency uses cancel-in-progress: false.

## 3. Security Toolchain

| Tool | Version / Configuration | Responsibility |
|---|---|---|
| Terraform | 1.17.2 | Infrastructure definition and validation |
| Terraform fmt | Terraform built-in | Formatting consistency |
| Terraform validate | Terraform built-in | Configuration validation |
| TFLint | 0.66.0 | Terraform linting |
| TFLint AWS ruleset | 0.50.0 | AWS-specific Terraform checks |
| Checkov | 3.4.3 | Infrastructure security and compliance scanning |
| Trivy | 0.76.2 locally; GitHub Action v0.36.0 | Container image vulnerability scanning |
| Gitleaks | 8.30.1 locally; GitHub Action v3 | Secret detection |
| Ruff | 0.17.5 in CI | Python linting and formatting |
| pytest | Requirements-managed | Backend unit and integration testing |
| ESLint | Frontend package-managed | Frontend linting |
| Vitest | Frontend package-managed | Frontend testing |
| pip-audit | Installed during CI | Python dependency vulnerability auditing |
| npm audit | Node.js package tooling | Frontend dependency vulnerability auditing |
| Docker Buildx | GitHub Action | Container image building |
| GitHub Actions | Repository workflows | CI and security automation |

Tool availability locally does not independently establish CI integration. The workflow files define which tools actually execute in GitHub Actions.

## 4. Continuous Integration Workflow

File:

`.github/workflows/ci.yml`

The CI workflow contains four independent jobs.

### 4.1 Backend Tests and Quality

Job:

`backend`

Execution environment:

- Ubuntu latest GitHub-hosted runner.
- Python 3.12.
- DynamoDB Local 3.3.2 service container.

The workflow configures local AWS environment variables for testing and disables EC2 metadata access.

Validation sequence:

1. Check out the repository.
2. Set up Python 3.12.
3. Install development dependencies.
4. Install Ruff 0.17.5.
5. Wait for DynamoDB Local to become available.
6. Run Ruff linting.
7. Run Ruff formatting checks.
8. Compile Python application, Lambda, test and script modules.
9. Execute the backend pytest suite.
10. Package Lambda functions.

Commands:

```bash
ruff check .
ruff format --check .
python -m compileall -q app lambda tests scripts
pytest -q
python scripts/package_lambdas.py
```

The DynamoDB Local service allows integration tests to exercise DynamoDB interactions without requiring deployed AWS tables.

The workflow does not use production AWS credentials to execute these tests.

### 4.2 Frontend Tests and Build

Job:

`frontend`

Execution environment:

- Ubuntu latest GitHub-hosted runner.
- Node.js 22.
- Working directory: `frontend`.

Validation sequence:

1. Check out the repository.
2. Set up Node.js.
3. Install dependencies using `npm ci`.
4. Execute frontend tests.
5. Build the frontend.
6. Run ESLint.

Commands:

```bash
npm ci
npm run test:run
npm run build
npm run lint
```

Using `npm ci` ensures that dependency installation follows the committed lockfile.

### 4.3 Terraform Validation

Job:

`terraform`

Validation scope:

The bootstrap root and all five extracted development roots are initialized and validated independently. Recursive formatting checks cover the Terraform directory.

Validation sequence:

1. Check out the repository.
2. Install Terraform 1.17.2.
3. Install TFLint 0.66.0.
4. Check formatting recursively.
5. Initialize Terraform without a backend.
6. Validate Terraform configuration.
7. Initialize TFLint plugins.
8. Execute recursive TFLint checks.

Commands:

```bash
terraform fmt -check -recursive terraform
terraform init -backend=false -lockfile=readonly
terraform validate
```

TFLint initialization and execution:

```bash
tflint --recursive --init --config "$GITHUB_WORKSPACE/.tflint.hcl"

tflint --recursive \
  --config "$GITHUB_WORKSPACE/.tflint.hcl" \
  --format compact
```

The TFLint configuration enables:

- Terraform recommended rules.
- AWS-specific ruleset version 0.50.0.

The Terraform initialization uses:

- `-backend=false` to avoid configuring a remote state backend.
- `-lockfile=readonly` to avoid modifying the dependency lockfile during CI.

This job validates Terraform configuration without applying infrastructure changes.

### 4.4 Container Build

Job:

`container`

The workflow:

1. Checks out the repository.
2. Configures Docker Buildx.
3. Builds the application image.
4. Inspects the resulting image metadata.

Build command:

```bash
docker buildx build \
  --load \
  --tag cloudsec-platform:ci \
  .
```

The image is built locally within the GitHub Actions runner.

The workflow does not push the image to Amazon ECR or deploy it to EC2.

## 5. Security Scanning Workflow

File:

`.github/workflows/security.yml`

The security workflow contains four independent jobs.

### 5.1 Secret Detection

Job:

`secrets`

Scanner:

Gitleaks GitHub Action v3.

The workflow:

- Checks out the repository with full Git history.
- Runs Gitleaks.
- Uses the GitHub token for action integration.
- Disables automatic pull-request comments.

Configuration:

```yaml
fetch-depth: 0
GITLEAKS_ENABLE_COMMENTS: "false"
```

Full Git history is available for secret detection rather than scanning only the current checkout.

The workflow is intended to identify accidentally committed credentials and other secret patterns.

A successful scan does not prove that no secret has ever been exposed outside the scanned repository history or through other systems.

### 5.2 Dependency Vulnerability Scanning

Job:

`dependencies`

The job audits Python and frontend dependencies.

#### Python dependencies

The workflow:

1. Sets up Python 3.12.
2. Installs the project and its development dependencies from `pyproject.toml`.
3. Runs pip-audit against the installed environment.

Command:

```bash
python -m pip install -e '.[dev]' pip-audit
pip-audit
```

This audits the installed runtime and development dependency set for known vulnerabilities.

#### Frontend dependencies

The workflow:

1. Sets up Node.js 22.
2. Installs dependencies using the frontend lockfile.
3. Runs npm audit.

Command:

```bash
npm audit --audit-level=high
```

The configured threshold is HIGH severity.

The dependency scanning job is intended to fail when the audit command reports findings at or above its configured threshold.

### 5.3 Infrastructure Security Scanning

Job:

`infrastructure`

Scanner:

Checkov 3.4.3.

Installation:

```bash
python -m pip install checkov==3.4.3
```

Execution:

```bash
checkov --config-file .checkov.yaml --quiet
```

The Checkov configuration defines:

- Scan directory: `terraform`.
- Framework: Terraform.
- Output: CLI.
- Compact output enabled.

Checkov evaluates infrastructure configuration against its built-in security policies.

The scan covers relevant areas such as:

- S3 bucket access controls.
- Storage encryption.
- IAM permissions.
- Network exposure.
- EC2 security configuration.
- Logging and monitoring configuration.
- AWS service security settings.

The project maintains a separate exception register:

`docs/security/checkov-exceptions.md`

The exception register documents the rationale, compensating controls and limitations associated with accepted findings.

Accepted exceptions are not equivalent to proof that the associated configurations are risk-free.

#### Custom policy status

The repository currently contains no custom Checkov policy files under:

`policies/checkov/`

Project-specific security decisions are currently represented through Terraform configuration and documented scanner exceptions.

Custom Checkov policies remain a possible future enhancement.

### 5.4 Container Vulnerability Scanning

Job:

`container`

Scanner:

Trivy GitHub Action v0.36.0.

The workflow:

1. Checks out the repository.
2. Configures Docker Buildx.
3. Builds the application image.
4. Scans the image for operating-system and library vulnerabilities.

Build command:

```bash
docker buildx build \
  --load \
  --tag cloudsec-platform:security \
  .
```

Trivy configuration:

| Setting | Value |
|---|---|
| Scan type | Image |
| Package types | OS and library |
| Severity | HIGH, CRITICAL |
| Ignore unfixed | true |
| Exit code on findings | 1 |
| Output | Table |

The configured scan fails when matching HIGH or CRITICAL vulnerabilities are reported under the selected scanner settings.

Unfixed vulnerabilities are excluded from the blocking scan.

This is a deliberate scanning threshold, not evidence that excluded vulnerabilities are harmless.

The workflow does not currently perform a separate Trivy Terraform configuration scan.

Local Trivy configuration scanning has been performed and its findings are documented separately.

## 6. Local Infrastructure Validation

Infrastructure validation is also performed in the local development environment.

The principal checks include:

```bash
terraform fmt -check -recursive terraform
terraform validate
tflint --recursive --config .tflint.hcl
checkov --config-file .checkov.yaml
```

These checks complement the GitHub Actions workflows.

### 6.1 Recorded Terraform and Checkov Results

The latest recorded Terraform validation completed successfully.

On December 15, 2026, Checkov 3.4.3 completed six local scan invocations using the CI scan configuration: the consolidated canonical root and five extracted roots.

| Aggregate scan result | Count |
|---|---:|
| Passed | 1,509 |
| Failed | 0 |
| Skipped | 169 |

These are historical aggregate invocation counts, not unique project-wide findings. The December 15 scan included the consolidated canonical root and five extracted roots. The latest Checkov validation of the six active roots (bootstrap and five extracted development roots) reported 1,387 passed, 0 failed and 111 skipped. A separate full Terraform-directory scan also identified five failures in the legacy monolith's optional frontend-hosting resources. These later counts are also aggregate scanner results, not unique findings.

The skipped checks and accepted exceptions are documented in:

`docs/security/checkov-exceptions.md`

This was a local scan. GitHub-hosted workflow execution and its results remain unverified.

The previously identified DynamoDB GSI `hash_key`/`range_key` deprecation warning was resolved by migrating the affected GSI to the provider's `key_schema` configuration. The latest recorded `terraform validate` completed successfully without that warning.

### 6.2 Local Trivy Configuration Scan

A local Trivy configuration scan was also performed.

Recorded command:

```bash
trivy config \
  --tf-vars terraform/legacy/dev-monolith/terraform.tfvars \
  --format table \
  terraform/legacy/dev-monolith
```

The latest recorded local scan on 2026-11-27 identified 13
configuration misconfigurations:

- One CRITICAL internal HTTP transport finding.
- Three HIGH S3 encryption findings.
- Nine LOW configuration findings.

This is a historical scan result from 2026-11-27. The internal transport configuration was subsequently changed to HTTPS on the VPC Link-to-ALB and ALB-to-ECS target paths. The historical finding must not be treated as confirmation of the current configuration. A fresh Trivy configuration scan is required to verify whether it is resolved. The three HIGH findings concern the documented SSE-S3 decisions for selected buckets.

An earlier scan reported a public load balancer finding. That finding
related to an outdated configuration and is superseded by the current
internal ALB design. It is not part of the latest recorded result.

The Trivy configuration scan is not currently part of the GitHub
Actions security workflow.

The findings and their architectural review decisions are maintained
in the security exception documentation.

## 7. Security Gate Behavior

The workflows use command exit statuses to determine job success or failure.

Examples:

- Ruff failures affect backend CI.
- Backend test failures affect backend CI.
- Frontend test, build or lint failures affect frontend CI.
- Terraform validation or TFLint failures affect Terraform CI.
- Checkov failures affect infrastructure security scanning.
- Gitleaks findings can fail secret detection.
- Dependency audit failures can fail dependency scanning.
- Configured HIGH or CRITICAL Trivy image findings can fail container scanning.

Because these are independent jobs, a failure in one job does not necessarily stop other jobs from executing.

GitHub reports the resulting workflow and job statuses.

### 7.1 Repository Merge Protection

The workflow files do not independently establish whether GitHub branch protection or repository rulesets require all CI and security checks to pass before merging.

Required status checks, reviewer approval requirements and branch protection must be configured and verified separately.

The existence of pull-request workflows alone does not prove that merging is blocked when a security job fails.

## 8. Deployment Security Gate

The repository contains a separate Terraform deployment workflow:

`.github/workflows/terraform-deploy.yml`

It is manually dispatched and restricted by workflow conditions to the expected repository and main branch. It is not automatically triggered by pushes or pull requests.

### 8.1 Plan Stage

The plan job:

- Accepts one of five supported independent Terraform roots.
- Validates deployment configuration and the configured role ARN.
- Uses the terraform-plan GitHub environment.
- Obtains short-lived AWS credentials through GitHub OIDC using CloudSec-Terraform-Plan.
- Checks the resulting AWS identity.
- Initializes contract prerequisites and runs Terraform validation and planning.
- Captures plan provenance metadata.
- Uploads the saved plan and metadata as terraform-dev-plan, with one-day retention.

### 8.2 Opt-in Apply Stage

The apply job depends on the plan job. It runs only when manually dispatched with the apply input explicitly set to true, in addition to the repository and branch conditions.

The apply job:

- Uses the separate terraform-dev-apply environment.
- Obtains AWS credentials through GitHub OIDC using CloudSec-Terraform-Apply.
- Downloads the saved plan artifact.
- Verifies provenance, including commit, workflow run, and upstream state attestations.
- Applies the exact saved plan after successful verification.
- Publishes a state attestation after successful apply.

Environment names do not prove that required reviewers or GitHub environment protection rules are configured. Verify those controls separately in repository settings.

### 8.3 Remaining Controls and Limitations

The workflow does not currently implement:

- Dedicated Terraform plan security scanning.
- Automated infrastructure cost estimation.
- Post-deployment AWS configuration or security validation.
- A complete rollback and recovery procedure.

The workflow YAML has been reviewed and locally tested, but remote GitHub Actions execution has not been verified. The presence of the workflow is not evidence of a successful remote plan or apply.

Passing static security scans does not independently authorize infrastructure deployment.

## 9. Infrastructure Security Requirements

The security pipeline is intended to detect or help review the following infrastructure risks:

| Security area | Expected control |
|---|---|
| S3 public exposure | Public access restrictions and bucket policy review |
| S3 encryption | Appropriate encryption configuration |
| IAM permissions | Least-privilege policy validation |
| Security groups | Restricted inbound and outbound access |
| EC2 metadata | IMDSv2 enforcement |
| EBS storage | Encryption at rest |
| Network architecture | Public/private segmentation |
| Logging | Required logging and retention configuration |
| KMS | Key policy and encryption configuration review |
| API security | WAF and authorization configuration |
| Lambda security | Runtime, execution role and invocation controls |
| Container security | Image vulnerability scanning |
| Supply chain | Dependency and secret scanning |

Static scanners cannot independently establish application authorization correctness, tenant isolation, runtime behavior or complete AWS security posture.

Those areas require application testing, architecture review and post-deployment validation.

## 10. Exception Management

Scanner findings that are intentionally retained are documented in:

`docs/security/checkov-exceptions.md`

The register records:

- Affected scanner checks.
- Affected Terraform resources.
- Technical rationale.
- Compensating controls.
- Residual limitations.
- Conditions requiring reassessment.

The exception register covers accepted Checkov findings and documented Trivy configuration findings.

Exceptions should be:

- Specific to the affected resource and finding.
- Supported by technical reasoning.
- Reviewed against the current architecture.
- Reassessed when requirements or implementation change.

A scanner exception must not be treated as a blanket waiver for unrelated resources.

## 11. Pipeline Security and Supply-Chain Considerations

The current workflows implement several useful controls:

- CI and security workflows declare `contents: read` at workflow level. The Terraform deployment workflow grants `id-token: write` to its plan and apply jobs; the plan job also receives `actions: read`.
- CI and security-scanning workflows do not require AWS deployment credentials; the separate Terraform deployment workflow uses dedicated OIDC roles for plan and apply.
- Dependency installation through committed lockfiles where configured.
- Explicit versions for Terraform, TFLint, Checkov and Ruff.
- Separate CI and security workflows.
- Full Git history for Gitleaks scanning.
- Container image vulnerability scanning.
- Scheduled security scanning.

Additional hardening opportunities remain:

- Maintain immutable commit-SHA pins for third-party GitHub Actions and review pin updates.
- Review third-party action permissions and provenance.
- Evaluate artifact attestations and build provenance.
- Introduce controlled artifact signing and verification.
- Define dependency update and vulnerability remediation policies.
- Configure and verify branch protection.
- Establish protected deployment environments.
- Independently verify AWS OIDC trust policies, role permissions, and GitHub deployment-environment protections.
- Retain security scan reports as reviewable build evidence.

Third-party GitHub Actions in the CI and security workflows are pinned to full commit SHAs. The Terraform deployment workflow pins `aws-actions/configure-aws-credentials` to a full commit SHA but retains tag-pinned actions, including `actions/checkout@v4`, `hashicorp/setup-terraform@v3`, and the upload/download artifact actions at `@v4`. These mutable references should be reviewed and migrated to verified commit-SHA pins. All SHA pins require periodic review and controlled updates.

The existing Lambda code-signing infrastructure is a separate artifact-integrity control. It does not by itself establish that the complete CI build and release process is audited or enforced.

## 12. Current Implementation Status

| Component | Status |
|---|---|
| Backend CI and DynamoDB Local integration testing | Implemented |
| Ruff linting and formatting | Implemented |
| Python compile checks and pytest execution | Implemented |
| Lambda packaging in CI | Implemented |
| Frontend testing, ESLint, and production build | Implemented |
| Terraform formatting, initialization, and validation in CI | Implemented |
| TFLint AWS ruleset | Implemented |
| Checkov Terraform scanning | Implemented |
| Gitleaks secret detection | Implemented |
| Python and frontend dependency auditing | Implemented |
| Container image build and Trivy scanning | Implemented |
| Local Trivy Terraform configuration scan | Executed locally; not in CI |
| Custom Checkov policies | Not implemented |
| Manual Terraform deployment workflow | Implemented in YAML; remote execution unverified |
| Saved-plan generation | Implemented in YAML; remote execution unverified |
| Saved-plan provenance verification before apply | Implemented in YAML; remote execution unverified |
| Explicit opt-in Terraform apply | Implemented in YAML; remote execution unverified |
| Dedicated OIDC plan and apply roles | Referenced by workflow; AWS-side configuration and successful use not verified here |
| Terraform plan security scanning | Not implemented |
| Automated cost estimation | Not implemented |
| Third-party action SHA pinning | CI and security workflows use full SHA pins; deployment workflow contains tag-pinned actions |
| Required branch status checks | Not established by workflow files |
| GitHub environment protection and required reviewers | Not verified from workflow files |
| Post-deployment AWS validation | Not implemented |
| Remote GitHub Actions execution | Pending |
| AWS deployment | Pending |

These statuses describe repository implementation and local review. They do not establish successful remote execution, AWS-side role configuration, or live infrastructure behavior.

## 13. Deployment Readiness

The repository contains a manually dispatched Terraform deployment workflow with a plan stage and an explicitly opt-in apply stage.

The workflow includes root selection, repository and branch restrictions, separate OIDC plan and apply roles, saved-plan artifact handoff, provenance verification before apply, and a post-apply state attestation.

The presence of these controls in workflow YAML is not evidence that the workflow has executed remotely or that AWS-side configuration is correct.

Before treating the deployment path as operationally ready, verify or complete:

- Successful remote plan workflow execution.
- Successful remote apply workflow execution in an appropriately controlled environment.
- AWS-side OIDC trust and role permissions.
- GitHub environment protection rules and required reviewers.
- Required branch protection and status checks.
- Plan security analysis and cost-impact assessment.
- Post-deployment security and configuration validation.
- Operational monitoring, recovery, and rollback procedures.
- Retention and review of deployment evidence.

The development environment is deployed, with selected live validations documented separately. Comprehensive state reconciliation and resource-configuration drift assessment across all Terraform roots remain outstanding.

## 14. Conclusion

The project maintains separate CI, security-scanning, and Terraform deployment workflows.

CI and security scanning validate application code, Terraform configuration, dependencies, secrets, and container images. Backend and frontend tests provide application-level validation, while Gitleaks, dependency auditing, Checkov, and Trivy extend security coverage.

The Terraform deployment workflow is manually dispatched. It supports saved-plan generation and an explicitly opt-in apply path, with separate OIDC roles and provenance verification before apply. Remote execution of this workflow remains unverified; the development environment has been deployed, with selected live validations documented separately.

Accepted scanner findings are documented rather than silently treated as resolved.

The current implementation provides substantial local validation, a defined deployment workflow, and a deployed development environment. It is not evidence of a production-ready AWS deployment process; comprehensive live security assurance remains outstanding.

A successful pipeline run demonstrates that configured checks passed for that revision. It does not independently prove that deployed AWS infrastructure is secure or production-ready.
