import argparse
import base64
import binascii
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

ACCOUNT_ID = "117088935455"
REGION = "ap-south-1"
REPOSITORY = "0xh4rshbyte/aws-secure-document-exchange"
WORKFLOW_NAME = "Lambda Artifact Signing"
ARTIFACT_NAME = "lambda-release-manifest"
ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "lambda-release-manifest.json"

ARTIFACTS = {
    "document_expiry": ("document-expiry", "document_expiry.zip"),
    "document_cleanup": ("document-cleanup", "document_cleanup.zip"),
    "document_finalization": ("document-finalization", "document_finalization.zip"),
    "document_version_hygiene": (
        "document-version-hygiene",
        "document_version_hygiene.zip",
    ),
    "jwks_sync": ("jwks-sync", "jwks_sync.zip"),
}

RELEASE_ID_PATTERN = re.compile(r"[A-Za-z0-9._-]{1,128}")
SHA256_PATTERN = re.compile(r"[0-9a-f]{64}")
BASE64_PATTERN = re.compile(r"[A-Za-z0-9+/]{43}=")
SIGNING_JOB_ID_PATTERN = re.compile(
    r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
)


def reject_duplicate_json_properties(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate JSON property: {key}")
        result[key] = value
    return result


def validate_manifest(manifest, expected_bucket, expected_profile_version):
    if not isinstance(manifest, dict):
        raise TypeError("Manifest root must be a JSON object.")

    expected_manifest_fields = {
        "schema_version",
        "release_id",
        "account_id",
        "region",
        "signing_profile_version_arn",
        "artifacts",
    }
    if set(manifest) != expected_manifest_fields:
        raise ValueError("Manifest contains missing or unexpected fields.")

    if (
        isinstance(manifest.get("schema_version"), bool)
        or not isinstance(manifest.get("schema_version"), int)
        or manifest["schema_version"] != 1
    ):
        raise ValueError("Unsupported manifest schema version.")
    if manifest.get("account_id") != ACCOUNT_ID:
        raise ValueError("Manifest AWS account does not match.")
    if manifest.get("region") != REGION:
        raise ValueError("Manifest AWS region does not match.")
    if manifest.get("signing_profile_version_arn") != expected_profile_version:
        raise ValueError("Manifest signing profile version does not match.")

    release_id = manifest.get("release_id")
    if not isinstance(release_id, str) or not RELEASE_ID_PATTERN.fullmatch(release_id):
        raise ValueError("Manifest release ID is invalid.")

    artifacts = manifest.get("artifacts")
    if not isinstance(artifacts, dict) or set(artifacts) != set(ARTIFACTS):
        raise ValueError("Manifest must contain exactly the five expected artifacts.")

    for name, (prefix, filename) in ARTIFACTS.items():
        item = artifacts[name]
        if not isinstance(item, dict):
            raise TypeError(f"Artifact entry is invalid: {name}")

        expected_artifact_fields = {
            "bucket",
            "key",
            "version_id",
            "source_object_version_id",
            "source_sha256",
            "signed_sha256",
            "source_code_hash",
            "signing_profile_version_arn",
            "signing_job_id",
        }
        if set(item) != expected_artifact_fields:
            raise ValueError(f"Artifact contains missing or unexpected fields: {name}")

        for field in ("version_id", "source_object_version_id"):
            value = item.get(field)
            if (
                not isinstance(value, str)
                or not value
                or value != value.strip()
                or value == "null"
            ):
                raise ValueError(f"Invalid {field}: {name}")

        job_id = item.get("signing_job_id")
        if not isinstance(job_id, str) or not job_id:
            raise ValueError(f"Missing signing_job_id: {name}")

        if not SIGNING_JOB_ID_PATTERN.fullmatch(item["signing_job_id"]):
            raise ValueError(f"Invalid signing_job_id: {name}")

        expected_key = f"signed/{prefix}/{release_id}/{item['signing_job_id']}.zip"
        if item.get("bucket") != expected_bucket:
            raise ValueError(f"Unexpected artifact bucket: {name}")
        if item.get("key") != expected_key:
            raise ValueError(f"Unexpected artifact key: {name}")

        for field in ("source_sha256", "signed_sha256"):
            value = item.get(field)
            if not isinstance(value, str) or not SHA256_PATTERN.fullmatch(value):
                raise ValueError(f"Invalid {field}: {name}")

        encoded_hash = item.get("source_code_hash")
        if not isinstance(encoded_hash, str) or not BASE64_PATTERN.fullmatch(
            encoded_hash
        ):
            raise ValueError(f"Invalid source_code_hash: {name}")

        try:
            decoded_hash = base64.b64decode(encoded_hash, validate=True)
        except (binascii.Error, ValueError) as exc:
            raise ValueError(f"Invalid source_code_hash encoding: {name}") from exc

        if len(decoded_hash) != 32 or decoded_hash.hex() != item["signed_sha256"]:
            raise ValueError(f"source_code_hash does not match signed_sha256: {name}")

        if item.get("signing_profile_version_arn") != expected_profile_version:
            raise ValueError(f"Artifact signing profile version does not match: {name}")

    return manifest


def run_gh(*args):
    return subprocess.run(
        ["gh", *args],
        check=True,
        capture_output=True,
        text=True,
    )


def verify_run(run_id):
    repository = json.loads(run_gh("repo", "view", "--json", "nameWithOwner").stdout)
    if repository.get("nameWithOwner", "").lower() != REPOSITORY.lower():
        raise RuntimeError(
            "The active GitHub repository is not the expected repository."
        )

    run = json.loads(
        run_gh(
            "run",
            "view",
            str(run_id),
            "--json",
            "databaseId,headBranch,headSha,attempt,status,conclusion,workflowName",
        ).stdout
    )

    if str(run.get("databaseId")) != str(run_id):
        raise RuntimeError("GitHub returned a different workflow run.")
    if run.get("headBranch") != "main":
        raise RuntimeError("Signing run was not executed from main.")
    if run.get("status") != "completed" or run.get("conclusion") != "success":
        raise RuntimeError("Signing workflow run did not complete successfully.")
    if run.get("workflowName") != WORKFLOW_NAME:
        raise RuntimeError(
            "The selected run is not the Lambda Artifact Signing workflow."
        )
    if not re.fullmatch(r"[0-9a-f]{40}", run.get("headSha", "")):
        raise RuntimeError("The selected run has an invalid source commit SHA.")
    if not isinstance(run.get("attempt"), int) or run["attempt"] < 1:
        raise RuntimeError("The selected run has an invalid attempt number.")
    return run


def validate_run_manifest(manifest, run_id, run):
    expected_release_id = f"{run['headSha']}-{run_id}-{run['attempt']}"
    if manifest.get("release_id") != expected_release_id:
        raise ValueError("Manifest release ID does not match the selected GitHub run.")


def fetch_manifest(run_id, bucket, profile_version, output=OUTPUT):
    run = verify_run(run_id)

    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="lambda-manifest-download-") as temp:
        download_dir = Path(temp)
        run_gh(
            "run",
            "download",
            str(run_id),
            "--name",
            ARTIFACT_NAME,
            "--dir",
            str(download_dir),
        )

        downloaded = download_dir / "lambda-release-manifest.json"
        if not downloaded.is_file():
            raise RuntimeError(
                "Downloaded artifact does not contain the expected manifest."
            )

        try:
            manifest = json.loads(
                downloaded.read_text(encoding="utf-8"),
                object_pairs_hook=reject_duplicate_json_properties,
            )
        except (UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise ValueError("Downloaded release manifest is not valid JSON.") from exc

        validate_manifest(manifest, bucket, profile_version)
        validate_run_manifest(manifest, run_id, run)
        content = json.dumps(manifest, indent=2) + "\n"

        temporary_path = None
        try:
            with tempfile.NamedTemporaryFile(
                mode="w",
                encoding="utf-8",
                dir=output.parent,
                prefix=".lambda-release-manifest.",
                suffix=".tmp",
                delete=False,
            ) as temporary:
                temporary.write(content)
                temporary.flush()
                os.fsync(temporary.fileno())
                temporary_path = Path(temporary.name)

            os.replace(temporary_path, output)
        finally:
            if temporary_path and temporary_path.exists():
                temporary_path.unlink()

    return output


def main():
    parser = argparse.ArgumentParser(
        description="Fetch and validate a successful Lambda signing release manifest."
    )
    parser.add_argument(
        "--run-id", required=True, help="Successful GitHub signing workflow run ID."
    )
    parser.add_argument(
        "--bucket", required=True, help="Expected versioned signing artifact bucket."
    )
    parser.add_argument(
        "--profile-version-arn",
        required=True,
        help="Approved AWS Signer profile version ARN.",
    )
    args = parser.parse_args()

    path = fetch_manifest(
        args.run_id,
        args.bucket,
        args.profile_version_arn,
    )
    print(f"Verified release manifest: {path}")


if __name__ == "__main__":
    main()
