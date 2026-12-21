"""Offline regression tests for the frontend deployment workflow."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/frontend-deploy.yml"
EXPECTED_ROLE_ARN = "arn:aws:iam::117088935455:role/CloudSec-GitHubFrontendDeployRole"


def test_frontend_deployment_checks_expected_role_and_account():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert EXPECTED_ROLE_ARN in workflow
    assert 'allowed-account-ids: "117088935455"' in workflow
    assert 'account_id" != "117088935455"' in workflow
    assert (
        "arn:aws:sts::117088935455:assumed-role/"
        "CloudSec-GitHubFrontendDeployRole/frontend-deploy-"
    ) in workflow


def test_frontend_deployment_waits_for_cloudfront_invalidation():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert "aws cloudfront create-invalidation" in workflow
    assert "aws cloudfront wait invalidation-completed" in workflow
    assert '--id "$invalidation_id"' in workflow

    create_position = workflow.index("aws cloudfront create-invalidation")
    wait_position = workflow.index("aws cloudfront wait invalidation-completed")

    assert create_position < wait_position


def test_frontend_deployment_timeout_allows_invalidation_waiter():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert "timeout-minutes: 20" in workflow


def test_frontend_artifact_manifest_is_generated_after_build_before_upload():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    build_position = workflow.index("npm run build")
    manifest_position = workflow.index("Generate frontend artifact integrity manifest")
    upload_position = workflow.index("Upload frontend build artifact")

    assert build_position < manifest_position < upload_position
    assert "--root frontend/dist" in workflow
    assert '--source-revision "$GITHUB_SHA"' in workflow
    assert "path: frontend/dist/" in workflow


def test_frontend_artifact_is_verified_before_aws_credentials():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    checkout_position = workflow.index("Checkout repository for artifact verification")
    download_position = workflow.index("Download frontend build artifact")
    verify_position = workflow.index("Verify frontend artifact integrity")
    credentials_position = workflow.index("Configure AWS credentials using OIDC")

    assert checkout_position < download_position < verify_position
    assert verify_position < credentials_position
    assert '--expected-revision "$GITHUB_SHA"' in workflow


def test_frontend_artifact_manifest_is_excluded_from_s3_uploads():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    upload_position = workflow.index("Deploy non-HTML frontend files")
    assets_position = workflow.index("Deploy fingerprinted assets")
    html_position = workflow.index("Deploy SPA entry point")

    general_upload = workflow[upload_position:assets_position]
    assets_upload = workflow[assets_position:html_position]

    assert '--exclude "frontend-artifact-manifest.json"' in general_upload
    assert "frontend-artifact-manifest.json" not in assets_upload


def test_frontend_artifact_integrity_changes_trigger_deployment_workflow():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert '      - "scripts/frontend_artifact_integrity.py"' in workflow


def test_frontend_deployment_serializes_releases():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert "concurrency:" in workflow
    assert "group: frontend-deployment-${{ github.ref }}" in workflow
    assert "cancel-in-progress: false" in workflow


def test_frontend_jobs_checkout_the_triggering_commit():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assert workflow.count("ref: ${{ github.sha }}") == 2

    build_checkout = workflow[
        workflow.index("name: Checkout repository") : workflow.index(
            "name: Set up Node.js"
        )
    ]

    deploy_checkout = workflow[
        workflow.index(
            "name: Checkout repository for artifact verification"
        ) : workflow.index("name: Download frontend build artifact")
    ]

    assert "ref: ${{ github.sha }}" in build_checkout
    assert "ref: ${{ github.sha }}" in deploy_checkout


def test_frontend_deployment_rejects_stale_revisions():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    stale_guard = workflow.index("Reject stale frontend deployments")
    credentials = workflow.index("Configure AWS credentials using OIDC")

    guard_block = workflow[stale_guard:credentials]

    assert stale_guard < credentials
    assert "git fetch --no-tags origin refs/heads/main" in guard_block
    assert "git rev-parse FETCH_HEAD" in guard_block
    assert '"$latest_main_revision" != "$EXPECTED_REVISION"' in guard_block
    assert "exit 1" in guard_block


def test_frontend_general_files_use_short_lived_cache_control():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    general_start = workflow.index("Deploy non-HTML frontend files")
    assets_start = workflow.index("Deploy fingerprinted assets")
    general_upload = workflow[general_start:assets_start]

    assert '--cache-control "public,max-age=300,must-revalidate"' in general_upload
    assert '--exclude "index.html"' in general_upload
    assert '--exclude "assets/*"' in general_upload
    assert '--exclude "frontend-artifact-manifest.json"' in general_upload


def test_frontend_fingerprinted_assets_use_immutable_one_year_cache():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assets_start = workflow.index("Deploy fingerprinted assets")
    html_start = workflow.index("Deploy SPA entry point")
    assets_upload = workflow[assets_start:html_start]

    assert "frontend/dist/assets/" in assets_upload
    assert "s3://${FRONTEND_BUCKET}/assets/" in assets_upload
    assert "--recursive" in assets_upload
    assert '--cache-control "public,max-age=31536000,immutable"' in assets_upload


def test_frontend_html_entry_point_is_uploaded_last_without_caching():
    workflow = WORKFLOW.read_text(encoding="utf-8")

    assets_start = workflow.index("Deploy fingerprinted assets")
    html_start = workflow.index("Deploy SPA entry point")
    invalidation_start = workflow.index("Invalidate CloudFront cache")

    assets_upload = workflow[assets_start:html_start]
    html_upload = workflow[html_start:invalidation_start]

    assert assets_start < html_start < invalidation_start
    assert "aws s3 cp frontend/dist/assets/" in assets_upload
    assert "frontend/dist/index.html" in html_upload
    assert "s3://${FRONTEND_BUCKET}/index.html" in html_upload
    assert '--content-type "text/html; charset=utf-8"' in html_upload
    assert '--cache-control "no-cache, no-store, must-revalidate"' in html_upload
