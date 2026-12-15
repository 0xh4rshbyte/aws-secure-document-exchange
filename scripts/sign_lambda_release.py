import base64
import hashlib
import io
import json
import os
import re
import tempfile
import time
import zipfile
from pathlib import Path

import boto3
from botocore.config import Config

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
OUTPUT = BUILD / "lambda-release-manifest.json"
ACCOUNT_ID = "117088935455"
REGION = "ap-south-1"
AWS_CLIENT_CONFIG = Config(
    connect_timeout=5,
    read_timeout=30,
    retries={
        "mode": "standard",
        "total_max_attempts": 3,
    },
)
SIGNING_JOB_TIMEOUT_SECONDS = 900
SIGNING_POLL_INTERVAL_SECONDS = 10
SIGNING_JOB_ID_PATTERN = re.compile(
    r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
)

FUNCTIONS = {
    "document_expiry": ("document_expiry.zip", "signed/document-expiry/"),
    "document_cleanup": ("document_cleanup.zip", "signed/document-cleanup/"),
    "document_finalization": (
        "document_finalization.zip",
        "signed/document-finalization/",
    ),
    "document_version_hygiene": (
        "document_version_hygiene.zip",
        "signed/document-version-hygiene/",
    ),
    "jwks_sync": ("jwks_sync.zip", "signed/jwks-sync/"),
}


def sha256_hex(payload):
    return hashlib.sha256(payload).hexdigest()


def source_code_hash(payload):
    return base64.b64encode(hashlib.sha256(payload).digest()).decode("ascii")


def is_valid_s3_version_id(value):
    return (
        isinstance(value, str)
        and bool(value)
        and value == value.strip()
        and value != "null"
    )


def main():
    bucket = os.environ["SIGNING_BUCKET"]
    profile = os.environ["SIGNING_PROFILE"]
    expected_profile_version = os.environ["EXPECTED_PROFILE_VERSION_ARN"]
    release_id = os.environ["RELEASE_ID"]

    if not all((bucket, profile, expected_profile_version, release_id)):
        raise SystemExit("Missing signing configuration.")
    if not re.fullmatch(r"[A-Za-z0-9._-]{1,128}", release_id):
        raise SystemExit("Invalid release ID.")

    signer = boto3.client(
        "signer",
        region_name=REGION,
        config=AWS_CLIENT_CONFIG,
    )
    s3 = boto3.client(
        "s3",
        region_name=REGION,
        config=AWS_CLIENT_CONFIG,
    )
    sts = boto3.client(
        "sts",
        region_name=REGION,
        config=AWS_CLIENT_CONFIG,
    )

    if sts.get_caller_identity()["Account"] != ACCOUNT_ID:
        raise RuntimeError("Unexpected AWS account.")

    profile_info = signer.get_signing_profile(profileName=profile)
    if profile_info.get("status") != "Active":
        raise RuntimeError("Signing profile is not Active.")
    actual_version = profile_info.get("profileVersionArn")
    if actual_version != expected_profile_version:
        raise RuntimeError(
            "Signing profile version does not match the approved version."
        )

    # Validate and cache every package before performing any AWS writes.
    preflight_packages = {}

    for name, (filename, prefix) in FUNCTIONS.items():
        package = BUILD / filename
        if not package.is_file():
            raise FileNotFoundError(package)

        payload = package.read_bytes()
        if not zipfile.is_zipfile(io.BytesIO(payload)):
            raise RuntimeError(f"Source package is not a valid ZIP: {name}")

        preflight_packages[name] = (
            filename,
            prefix,
            payload,
            sha256_hex(payload),
        )

    artifacts = {}

    for name in FUNCTIONS:
        filename, prefix, payload, unsigned_sha256 = preflight_packages[name]
        unsigned_key = f"unsigned/{release_id}/{filename}"

        upload = s3.put_object(
            Bucket=bucket,
            Key=unsigned_key,
            Body=payload,
            ContentType="application/zip",
            Metadata={
                "release-id": release_id,
                "sha256": unsigned_sha256,
                "function": name,
            },
        )
        unsigned_version = upload.get("VersionId")
        if not is_valid_s3_version_id(unsigned_version):
            raise RuntimeError(f"Unsigned upload is not versioned: {name}")

        client_request_token = hashlib.sha256(
            f"{release_id}:{name}".encode()
        ).hexdigest()

        job = signer.start_signing_job(
            clientRequestToken=client_request_token,
            source={
                "s3": {
                    "bucketName": bucket,
                    "key": unsigned_key,
                    "version": unsigned_version,
                }
            },
            destination={
                "s3": {
                    "bucketName": bucket,
                    "prefix": f"{prefix}{release_id}/",
                }
            },
            profileName=profile,
        )
        job_id = job["jobId"]
        if not isinstance(job_id, str) or not SIGNING_JOB_ID_PATTERN.fullmatch(job_id):
            raise RuntimeError(f"Signer returned an invalid signing job ID: {name}")

        deadline = time.monotonic() + SIGNING_JOB_TIMEOUT_SECONDS
        while True:
            if time.monotonic() >= deadline:
                raise TimeoutError(f"Signing job timed out: {name}")

            result = signer.describe_signing_job(jobId=job_id)

            # An API response received after the deadline is not accepted,
            # even if the signing service reports success.
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError(f"Signing job timed out: {name}")

            job_status = result["status"]
            if job_status == "Succeeded":
                break
            if job_status in ("Failed", "Canceled"):
                raise RuntimeError(
                    f"Signing failed for {name}: "
                    f"{result.get('statusReason', job_status)}"
                )

            time.sleep(min(SIGNING_POLL_INTERVAL_SECONDS, remaining))

        job_profile_version = result.get("profileVersion")
        expected_version_id = expected_profile_version.rsplit("/", 1)[-1]
        if (
            result.get("profileName") != profile
            or job_profile_version != expected_version_id
        ):
            raise RuntimeError(
                f"Signing job used an unexpected signing profile version: {name}"
            )

        signed = result.get("signedObject", {}).get("s3", {})
        signed_bucket = signed.get("bucketName")
        signed_key = signed.get("key")
        expected_prefix = f"{prefix}{release_id}/"

        expected_signed_key = f"{expected_prefix}{job_id}.zip"
        if signed_bucket != bucket or signed_key != expected_signed_key:
            raise RuntimeError(f"Unexpected signed object location: {name}")

        head = s3.head_object(Bucket=signed_bucket, Key=signed_key)
        signed_version = head.get("VersionId")
        if not is_valid_s3_version_id(signed_version):
            raise RuntimeError(
                f"Signed object has no version ID or no valid version ID: {name}"
            )

        response = s3.get_object(
            Bucket=signed_bucket,
            Key=signed_key,
            VersionId=signed_version,
        )
        body = response.get("Body")
        if body is None or not callable(getattr(body, "read", None)):
            raise RuntimeError(f"Signed object response has no readable body: {name}")
        try:
            downloaded = body.read()
        finally:
            body.close()
        if not isinstance(downloaded, bytes):
            raise RuntimeError(f"Signed object body is not bytes: {name}")

        if not zipfile.is_zipfile(io.BytesIO(downloaded)):
            raise RuntimeError(f"Signed artifact is not a valid ZIP: {name}")

        artifacts[name] = {
            "bucket": signed_bucket,
            "key": signed_key,
            "version_id": signed_version,
            "source_object_version_id": unsigned_version,
            "source_sha256": unsigned_sha256,
            "signed_sha256": sha256_hex(downloaded),
            "source_code_hash": source_code_hash(downloaded),
            "signing_profile_version_arn": actual_version,
            "signing_job_id": job_id,
        }

    manifest = {
        "schema_version": 1,
        "release_id": release_id,
        "account_id": ACCOUNT_ID,
        "region": REGION,
        "signing_profile_version_arn": expected_profile_version,
        "artifacts": artifacts,
    }

    BUILD.mkdir(parents=True, exist_ok=True)
    content = json.dumps(manifest, indent=2) + "\n"
    with tempfile.NamedTemporaryFile(
        mode="w",
        encoding="utf-8",
        dir=BUILD,
        prefix=".lambda-release-manifest.",
        suffix=".tmp",
        delete=False,
    ) as temporary:
        temporary.write(content)
        temporary_path = Path(temporary.name)

    temporary_path.replace(OUTPUT)
    print(f"Created {OUTPUT}")
    print(f"Release: {release_id}")
    print(f"Signed artifacts: {len(artifacts)}")


if __name__ == "__main__":
    main()
