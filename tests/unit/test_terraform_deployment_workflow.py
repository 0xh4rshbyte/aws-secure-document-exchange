"""Offline regression tests for the multi-root Terraform deployment workflow."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/terraform-deploy.yml"
SIGNING_WORKFLOW = ROOT / ".github/workflows/lambda-signing.yml"
PUBLISH_WORKFLOW = ROOT / ".github/workflows/backend-image-publish.yml"
EXPECTED_PLAN_ROLE_ARN = "arn:aws:iam::117088935455:role/CloudSec-Terraform-Plan"
EXPECTED_APPLY_ROLE_ARN = "arn:aws:iam::117088935455:role/CloudSec-Terraform-Apply"
ROOTS = (
    "foundation",
    "boundary-administration",
    "oidc-administration",
    "iam-governance",
    "workloads",
)


def test_workflow_exposes_only_the_five_independent_roots():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    for root in ROOTS:
        assert f"         - {root}" in workflow
    assert "terraform/environments/dev/${{ inputs.root }}" in workflow
    assert "terraform/environments/dev/terraform.tfstate" not in workflow


def test_apply_is_opt_in_and_requires_a_successful_plan_job():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert "type: boolean" in workflow
    assert "default: false" in workflow
    assert "needs: plan" in workflow
    assert "&& inputs.apply" in workflow


def test_plan_and_apply_use_separate_scoped_roles_and_environments():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert EXPECTED_PLAN_ROLE_ARN in workflow
    assert EXPECTED_APPLY_ROLE_ARN in workflow
    # Initial Plan/Apply roles and chained IAM Governance roles
    # must all enforce the expected AWS account.
    assert workflow.count('allowed-account-ids: "117088935455"') == 4
    assert "environment: terraform-plan" in workflow
    assert "environment: terraform-dev-apply" in workflow
    assert "id-token: write" in workflow


def test_workflow_serializes_deployments_and_checks_out_the_same_revision():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert "group: terraform-dev-deployment" in workflow
    assert "cancel-in-progress: false" in workflow
    assert workflow.count("ref: ${{ github.sha }}") == 2


def test_each_downstream_root_uses_only_its_declared_handoff_sources():
    import re

    workflow = WORKFLOW.read_text(encoding="utf-8")
    expected = {
        "foundation": "",
        "boundary-administration": "foundation",
        "oidc-administration": "",
        "iam-governance": "foundation boundary-administration oidc-administration",
        "workloads": "foundation iam-governance",
    }

    for root, sources in expected.items():
        pattern = (
            rf"{re.escape(root)}\)\s+"
            rf'TF_ROOT="\$BASE/{re.escape(root)}"\s+'
            rf"HANDOFF_SOURCES=\({re.escape(sources)}\)"
        )
        assert re.search(pattern, workflow), f"Incorrect handoff sources for {root}"

    assert "python scripts/terraform_root_handoff.py" in workflow
    assert '--source "$source"' in workflow
    assert '--target "$ROOT"' in workflow
    assert 'test -s "$HANDOFF_FILE"' in workflow


def test_plan_initializes_upstream_roots_with_locked_providers_before_handoffs():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert "-lockfile=readonly" in workflow
    assert '-backend-config="bucket=$TF_STATE_BUCKET"' in workflow
    assert 'terraform -chdir="$SOURCE_ROOT" init' in workflow
    assert 'terraform -chdir="$TF_ROOT" init' in workflow
    assert "Deployment prerequisites are broader than handoff sources." in workflow
    assert "terraform_state_provenance.py prerequisites" in workflow
    assert 'for source in "${DEPLOYMENT_PREREQUISITES[@]}"' in workflow
    assert 'test -f "$SOURCE_ROOT/.terraform.lock.hcl"' in workflow
    assert 'terraform -chdir="$TF_ROOT" validate' in workflow


def test_restructured_root_guard_and_shared_cognito_input_are_explicit():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert '"-var=allow_restructured_root_deployment=true"' in workflow
    assert 'if [[ "$ROOT" == foundation || "$ROOT" == workloads ]]; then' in workflow
    assert '"-var=cognito_domain_prefix=$COGNITO_DOMAIN_PREFIX"' in workflow
    assert "A valid 1-63 character lowercase Cognito domain prefix" in workflow


def test_all_roots_receive_the_canonical_shared_feature_configuration():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    features = ROOT / "terraform/environments/dev/shared-features.tfvars"

    assert features.is_file()
    feature_values = features.read_text(encoding="utf-8")
    assert "enable_frontend_hosting         = true" in feature_values
    assert "enable_backend_image_publishing = true" in feature_values
    assert "enable_lambda_signing           = true" in feature_values

    plan_start = workflow.index("name: Initialize roots and generate upstream handoffs")
    plan_end = workflow.index("name: Upload saved plan and metadata")
    plan = workflow[plan_start:plan_end]

    assert 'FEATURE_FLAGS_FILE="$GITHUB_WORKSPACE/$BASE/shared-features.tfvars"' in plan
    assert 'test -s "$FEATURE_FLAGS_FILE"' in plan
    assert '"-var-file=$FEATURE_FLAGS_FILE"' in plan
    assert '"-var=enable_frontend_hosting=true"' not in plan


def test_plan_artifact_is_bound_to_root_commit_and_workflow_run():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert "-out=tfplan" in workflow
    assert "terraform_state_provenance.py capture" in workflow
    assert '--commit "$GITHUB_SHA"' in workflow
    assert '--run-id "$GITHUB_RUN_ID"' in workflow
    assert '--metadata "$TF_ROOT/plan-metadata.json"' in workflow
    assert "name: terraform-dev-plan" in workflow
    assert "retention-days: 1" in workflow
    assert "actions/upload-artifact@v4" in workflow
    assert "actions/download-artifact@v4" in workflow
    assert "terraform_state_provenance.py verify" in workflow


def test_apply_verifies_plan_provenance_before_applying_saved_plan():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    verify_position = workflow.index("name: Verify plan provenance")
    apply_position = workflow.index("name: Apply reviewed saved plan")
    apply_block = workflow[apply_position:]
    assert verify_position < apply_position
    assert 'test -s "$TF_ROOT/tfplan"' in workflow
    assert 'test -s "$TF_ROOT/plan-metadata.json"' in workflow
    assert "terraform_state_provenance.py verify" in workflow
    assert 'terraform -chdir="$TF_ROOT" apply' in apply_block
    assert "tfplan" in apply_block
    assert "terraform apply -auto-approve" not in workflow


def test_plan_initializes_contract_prerequisites_not_only_handoff_sources():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    init_position = workflow.index(
        "name: Initialize roots and generate upstream handoffs"
    )
    plan = workflow[
        init_position : workflow.index("name: Upload saved plan and metadata")
    ]
    assert "terraform-restructure-interface-contract-v6.json" in plan
    assert "terraform_state_provenance.py prerequisites" in plan
    assert "mapfile -t DEPLOYMENT_PREREQUISITES" in plan
    assert 'for source in "${DEPLOYMENT_PREREQUISITES[@]}"' in plan
    assert 'for source in "${HANDOFF_SOURCES[@]}"' in plan
    assert "terraform_state_provenance.py capture" in plan
    assert plan.index("terraform_state_provenance.py capture") < plan.index(
        "terraform_root_handoff.py"
    )


def test_apply_verifies_upstream_provenance_and_attests_only_after_apply():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    verify_position = workflow.index("name: Verify plan provenance")
    apply_position = workflow.index("name: Apply reviewed saved plan")
    attest_position = workflow.index("name: Publish applied state attestation")
    assert verify_position < apply_position < attest_position
    assert "terraform_state_provenance.py verify" in workflow
    assert "terraform_state_provenance.py attest" in workflow
    assert (
        'terraform -chdir="$TF_ROOT" apply' in workflow[apply_position:attest_position]
    )


def test_workflow_rejects_unrecognized_roots_and_unexpected_aws_roles():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    assert workflow.count('echo "::error::Unsupported Terraform root."') == 3
    assert "Unexpected Terraform plan role ARN." in workflow
    assert EXPECTED_PLAN_ROLE_ARN in workflow
    assert EXPECTED_APPLY_ROLE_ARN in workflow


def test_foundation_plan_requires_and_passes_security_alert_email():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    validation_start = workflow.index("      - name: Validate deployment configuration")
    fetch_start = workflow.index("      - name: Fetch verified Lambda release manifest")
    validation_block = workflow[validation_start:fetch_start]

    assert "SECURITY_ALERT_EMAIL: ${{ vars.SECURITY_ALERT_EMAIL }}" in validation_block
    assert 'if [[ "$ROOT" == foundation ]]; then' in validation_block
    assert 'test -n "$SECURITY_ALERT_EMAIL"' in validation_block
    assert (
        "A valid SECURITY_ALERT_EMAIL repository variable is required"
        in validation_block
    )

    assert workflow.count("SECURITY_ALERT_EMAIL: ${{ vars.SECURITY_ALERT_EMAIL }}") == 2

    assert 'VAR_ARGS+=("-var=security_alert_email=$SECURITY_ALERT_EMAIL")' in workflow


def test_workloads_plan_requires_a_verified_manifest_from_the_exact_commit():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    plan_start = workflow.index("  plan:")
    apply_start = workflow.index("\n  apply:")
    plan = workflow[plan_start:apply_start]

    assert (
        """    permissions:
      contents: read
      actions: read
      id-token: write"""
        in plan
    )

    fetch_position = plan.index("name: Fetch verified Lambda release manifest")
    init_position = plan.index("name: Initialize roots and generate upstream handoffs")
    validate_position = plan.index('terraform -chdir="$TF_ROOT" validate')

    assert fetch_position < init_position < validate_position

    fetch_block = plan[fetch_position:init_position]

    assert "if: inputs.root == 'workloads'" in fetch_block
    assert "LAMBDA_SIGNING_ENABLED" in fetch_block
    assert '[[ "$LAMBDA_SIGNING_ENABLED" != "true" ]]' in fetch_block
    assert "head_sha=${GITHUB_SHA}" in fetch_block
    assert '.head_branch == "main"' in fetch_block
    assert '.conclusion == "success"' in fetch_block
    assert "No successful Lambda signing run exists" in fetch_block
    assert "scripts/fetch_lambda_release_manifest.py" in fetch_block
    assert '--run-id "$RUN_ID"' in fetch_block
    assert '--bucket "$LAMBDA_SIGNING_BUCKET"' in fetch_block
    assert '--profile-version-arn "$LAMBDA_SIGNING_PROFILE_VERSION_ARN"' in fetch_block


def test_backend_image_publisher_uploads_commit_bound_digest_manifest():
    workflow = PUBLISH_WORKFLOW.read_text(encoding="utf-8")

    assert "name: Write immutable backend image digest manifest" in workflow
    assert '"source_sha": source_sha' in workflow
    assert '"image_digest": digest' in workflow
    assert '"schema_version": 1' in workflow
    assert "name: backend-image-digest" in workflow
    assert "retention-days: 30" in workflow


def test_workloads_plan_fetches_and_validates_exact_commit_image_digest():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    fetch_start = workflow.index("name: Fetch verified backend image digest")
    init_start = workflow.index("name: Initialize roots and generate upstream handoffs")
    fetch_block = workflow[fetch_start:init_start]

    assert fetch_start < init_start
    assert "if: inputs.root == 'workloads'" in fetch_block
    assert "backend-image-publish.yml/runs" in fetch_block
    assert '.conclusion == "success"' in fetch_block
    assert "gh run download" in fetch_block
    assert "--name backend-image-digest" in fetch_block
    assert 'manifest.get("source_sha") == expected_sha' in fetch_block
    assert (
        "No successful backend image publishing artifact matches deployment commit"
        in fetch_block
    )

    assert (
        "APPLICATION_IMAGE_DIGEST: ${{ steps.backend_image.outputs.digest }}"
        in workflow
    )
    assert '"-var=application_image_digest=$APPLICATION_IMAGE_DIGEST"' in workflow


def test_lambda_signing_runs_for_every_main_branch_push():
    workflow = SIGNING_WORKFLOW.read_text(encoding="utf-8")

    push_start = workflow.index("  push:")
    dispatch_position = workflow.index("  workflow_dispatch:", push_start)
    push_block = workflow[push_start:dispatch_position]

    assert "branches: [main]" in push_block
    assert "paths:" not in push_block
    assert "paths-ignore:" not in push_block
    assert "workflow_dispatch:" in workflow


def test_workloads_apply_fetches_verified_lambda_manifest_before_apply():
    workflow = WORKFLOW.read_text(encoding="utf-8")
    apply_start = workflow.index("\n  apply:")
    apply = workflow[apply_start:]

    assert (
        "    permissions:\n"
        "      contents: read\n"
        "      actions: read\n"
        "      id-token: write"
    ) in apply

    fetch_position = apply.index(
        "name: Fetch verified Lambda release manifest"
    )
    apply_position = apply.index("name: Apply reviewed saved plan")
    assert fetch_position < apply_position

    fetch_block = apply[fetch_position:apply_position]
    assert "if: inputs.root == 'workloads'" in fetch_block
    assert "GH_TOKEN: ${{ github.token }}" in fetch_block
    assert "head_sha=${GITHUB_SHA}" in fetch_block
    assert ".head_branch == \"main\"" in fetch_block
    assert ".conclusion == \"success\"" in fetch_block
    assert "scripts/fetch_lambda_release_manifest.py" in fetch_block
    assert '--run-id "$RUN_ID"' in fetch_block
    assert '--bucket "$LAMBDA_SIGNING_BUCKET"' in fetch_block
    assert '--profile-version-arn "$LAMBDA_SIGNING_PROFILE_VERSION_ARN"' in fetch_block
