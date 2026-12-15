import base64
import hashlib
import json
import subprocess
from pathlib import Path

import pytest

from scripts import fetch_lambda_release_manifest as fetcher

BUCKET = "cloudsec-lambda-signing-117088935455-462a40af8819ef7e1e67208662"
PROFILE_VERSION = (
    "arn:aws:signer:ap-south-1:117088935455:"
    "/signing-profiles/cloudsec_lambda_test/Version123"
)
RELEASE = "test-release-123"


def make_manifest():
    artifacts = {}
    for name, (prefix, filename) in fetcher.ARTIFACTS.items():
        digest = hashlib.sha256(name.encode()).digest()
        job_number = list(fetcher.ARTIFACTS).index(name) + 1
        job_id = f"00000000-0000-4000-8000-{job_number:012d}"
        artifacts[name] = {
            "bucket": BUCKET,
            "key": f"signed/{prefix}/{RELEASE}/{job_id}.zip",
            "version_id": f"signed-{name}-version",
            "source_object_version_id": f"source-{name}-version",
            "source_sha256": hashlib.sha256((name + "-source").encode()).hexdigest(),
            "signed_sha256": digest.hex(),
            "source_code_hash": base64.b64encode(digest).decode(),
            "signing_profile_version_arn": PROFILE_VERSION,
            "signing_job_id": job_id,
        }

    return {
        "schema_version": 1,
        "release_id": RELEASE,
        "account_id": fetcher.ACCOUNT_ID,
        "region": fetcher.REGION,
        "signing_profile_version_arn": PROFILE_VERSION,
        "artifacts": artifacts,
    }


def test_accepts_valid_manifest():
    manifest = make_manifest()
    assert fetcher.validate_manifest(manifest, BUCKET, PROFILE_VERSION) == manifest


@pytest.mark.parametrize(
    "mutate",
    [
        lambda m: m.update(schema_version=2),
        lambda m: m.update(extra="unexpected"),
        lambda m: m.update(account_id="000000000000"),
        lambda m: m.update(region="us-east-1"),
        lambda m: m.update(release_id="../unsafe"),
        lambda m: m.update(signing_profile_version_arn="wrong"),
        lambda m: m["artifacts"].pop("jwks_sync"),
        lambda m: m["artifacts"].update(extra={}),
        lambda m: m["artifacts"]["document_expiry"].update(bucket="wrong"),
        lambda m: m["artifacts"]["document_expiry"].update(key="signed/wrong.zip"),
        lambda m: m["artifacts"]["document_expiry"].update(version_id=""),
        lambda m: m["artifacts"]["document_expiry"].update(version_id="null"),
        lambda m: m["artifacts"]["document_expiry"].update(
            version_id=" signed-version "
        ),
        lambda m: m["artifacts"]["document_expiry"].update(
            source_object_version_id="null"
        ),
        lambda m: m["artifacts"]["document_expiry"].update(
            source_object_version_id=" source-version "
        ),
        lambda m: m["artifacts"]["document_expiry"].update(extra="unexpected"),
        lambda m: m["artifacts"]["document_expiry"].update(source_sha256="bad"),
        lambda m: m["artifacts"]["document_expiry"].update(signed_sha256="bad"),
        lambda m: m["artifacts"]["document_expiry"].update(source_code_hash="bad"),
        lambda m: m["artifacts"]["document_expiry"].update(signing_job_id=""),
        lambda m: m["artifacts"]["document_expiry"].update(signing_job_id="not-a-uuid"),
        lambda m: m["artifacts"]["document_expiry"].update(
            signing_profile_version_arn="wrong"
        ),
    ],
)
def test_rejects_invalid_manifest(mutate):
    manifest = make_manifest()
    mutate(manifest)
    with pytest.raises(ValueError):
        fetcher.validate_manifest(manifest, BUCKET, PROFILE_VERSION)


def test_rejects_source_code_hash_that_does_not_match_signed_digest():
    manifest = make_manifest()
    manifest["artifacts"]["document_expiry"]["source_code_hash"] = base64.b64encode(
        b"x" * 32
    ).decode()
    with pytest.raises(ValueError, match="does not match"):
        fetcher.validate_manifest(manifest, BUCKET, PROFILE_VERSION)


def test_rejects_duplicate_json_properties():
    payload = '{"schema_version":1,"schema_version":1}'
    with pytest.raises(ValueError, match="Duplicate JSON property"):
        json.loads(
            payload,
            object_pairs_hook=fetcher.reject_duplicate_json_properties,
        )


def test_rejects_non_object_manifest():
    with pytest.raises(TypeError, match="JSON object"):
        fetcher.validate_manifest([], BUCKET, PROFILE_VERSION)


def test_rejects_wrong_repository(monkeypatch):
    def fake_run(*args):
        return subprocess.CompletedProcess(
            args=args,
            returncode=0,
            stdout=json.dumps({"nameWithOwner": "someone/else"}),
            stderr="",
        )

    monkeypatch.setattr(fetcher, "run_gh", fake_run)
    with pytest.raises(RuntimeError, match="expected repository"):
        fetcher.verify_run("123")


@pytest.mark.parametrize(
    "run",
    [
        {
            "databaseId": 123,
            "headBranch": "feature",
            "headSha": "a" * 40,
            "attempt": 1,
            "status": "completed",
            "conclusion": "success",
            "workflowName": fetcher.WORKFLOW_NAME,
        },
        {
            "databaseId": 123,
            "headBranch": "main",
            "headSha": "a" * 40,
            "attempt": 1,
            "status": "in_progress",
            "conclusion": None,
            "workflowName": fetcher.WORKFLOW_NAME,
        },
        {
            "databaseId": 123,
            "headBranch": "main",
            "headSha": "a" * 40,
            "attempt": 1,
            "status": "completed",
            "conclusion": "failure",
            "workflowName": fetcher.WORKFLOW_NAME,
        },
        {
            "databaseId": 123,
            "headBranch": "main",
            "headSha": "a" * 40,
            "attempt": 1,
            "status": "completed",
            "conclusion": "success",
            "workflowName": "Other workflow",
        },
    ],
)
def test_rejects_untrusted_run_metadata(monkeypatch, run):
    calls = iter(
        [
            subprocess.CompletedProcess(
                [], 0, json.dumps({"nameWithOwner": fetcher.REPOSITORY}), ""
            ),
            subprocess.CompletedProcess([], 0, json.dumps(run), ""),
        ]
    )
    monkeypatch.setattr(fetcher, "run_gh", lambda *args: next(calls))
    with pytest.raises(RuntimeError):
        fetcher.verify_run("123")


def test_accepts_successful_run_and_returns_provenance(monkeypatch):
    run = {
        "databaseId": 123,
        "headBranch": "main",
        "headSha": "a" * 40,
        "attempt": 2,
        "status": "completed",
        "conclusion": "success",
        "workflowName": fetcher.WORKFLOW_NAME,
    }
    calls = iter(
        [
            subprocess.CompletedProcess(
                [], 0, json.dumps({"nameWithOwner": fetcher.REPOSITORY}), ""
            ),
            subprocess.CompletedProcess([], 0, json.dumps(run), ""),
        ]
    )
    monkeypatch.setattr(fetcher, "run_gh", lambda *args: next(calls))

    assert fetcher.verify_run("123") == run


def test_rejects_manifest_from_a_different_workflow_run():
    manifest = {"release_id": "a" * 40 + "-123-1"}
    run = {"headSha": "b" * 40, "attempt": 1}

    with pytest.raises(ValueError, match="does not match"):
        fetcher.validate_run_manifest(manifest, "123", run)


def test_accepts_manifest_from_the_selected_workflow_run():
    run = {"headSha": "a" * 40, "attempt": 2}
    manifest = {"release_id": "a" * 40 + "-123-2"}

    fetcher.validate_run_manifest(manifest, "123", run)


def test_fetch_does_not_overwrite_existing_manifest_on_validation_failure(
    monkeypatch, tmp_path
):
    output = tmp_path / "build" / "lambda-release-manifest.json"
    output.parent.mkdir()
    output.write_text('{"existing":"good"}\n')

    def fake_verify(_):
        return {"headSha": "a" * 40, "attempt": 1}

    monkeypatch.setattr(fetcher, "verify_run", fake_verify)

    def download_to_temp(*args):
        destination = Path(args[args.index("--dir") + 1])
        destination.mkdir(parents=True, exist_ok=True)
        (destination / "lambda-release-manifest.json").write_text("{}")
        return subprocess.CompletedProcess(args, 0, "", "")

    monkeypatch.setattr(fetcher, "run_gh", download_to_temp)

    with pytest.raises(ValueError):
        fetcher.fetch_manifest("123", BUCKET, PROFILE_VERSION, output)

    assert output.read_text() == '{"existing":"good"}\n'
    assert not list(output.parent.glob(".lambda-release-manifest.*.tmp"))
