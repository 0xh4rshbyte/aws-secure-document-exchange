#!/usr/bin/env python3

from __future__ import annotations

import argparse
import base64
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any

ROOTS = {
    "foundation",
    "boundary-administration",
    "oidc-administration",
    "iam-governance",
    "workloads",
}
SCHEMA_VERSION = 1
REPOSITORY = "0xh4rshbyte/aws-secure-document-exchange"
WORKFLOW_PATH = ".github/workflows/terraform-deploy.yml"


class ProvenanceError(RuntimeError):
    pass


def load_contract(path: Path) -> list[list[str]]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
        stages = value["deployment_order"]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise ProvenanceError(f"Cannot read deployment contract: {exc}") from exc

    if not isinstance(stages, list) or not stages:
        raise ProvenanceError("deployment_order must be a non-empty list.")

    flattened: list[str] = []
    for stage in stages:
        if not isinstance(stage, list) or not stage:
            raise ProvenanceError("Every deployment stage must be a non-empty list.")
        if any(not isinstance(root, str) or root not in ROOTS for root in stage):
            raise ProvenanceError("Contract contains an unknown root.")
        flattened.extend(stage)

    if len(flattened) != len(set(flattened)) or set(flattened) != ROOTS:
        raise ProvenanceError("Contract must contain each supported root exactly once.")
    return stages


def prerequisites(root: str, stages: list[list[str]]) -> list[str]:
    if root not in ROOTS:
        raise ProvenanceError(f"Unsupported root: {root}")
    result: list[str] = []
    for stage in stages:
        if root in stage:
            return result
        result.extend(stage)
    raise ProvenanceError(f"Root is absent from deployment_order: {root}")


def state_key(root: str) -> str:
    if root not in ROOTS:
        raise ProvenanceError(f"Unsupported root: {root}")
    return f"environments/dev/{root}/terraform.tfstate"


def attestation_key(root: str, version_id: str) -> str:
    if not version_id or version_id in {"None", "null"}:
        raise ProvenanceError(f"Missing S3 VersionId for {root}.")
    encoded = base64.urlsafe_b64encode(version_id.encode()).decode().rstrip("=")
    return f"deployment-attestations/dev/{root}/{encoded}.json"


def aws_json(*args: str) -> dict[str, Any]:
    command = ["aws", "s3api", *args, "--output", "json"]
    try:
        completed = subprocess.run(command, check=True, text=True, capture_output=True)
        value = json.loads(completed.stdout)
    except (OSError, subprocess.CalledProcessError, json.JSONDecodeError) as exc:
        detail = getattr(exc, "stderr", "") or str(exc)
        raise ProvenanceError(f"AWS S3 operation failed: {detail.strip()}") from exc
    if not isinstance(value, dict):
        raise ProvenanceError("AWS CLI returned an unexpected response.")
    return value


def current_state_version(bucket: str, root: str) -> str:
    result = aws_json("head-object", "--bucket", bucket, "--key", state_key(root))
    version = result.get("VersionId")
    if not isinstance(version, str) or not version or version == "null":
        raise ProvenanceError(
            f"State object for {root} has no usable S3 VersionId; "
            "verify bucket versioning and state existence."
        )
    return version


def read_attestation(
    bucket: str, root: str, state_version: str
) -> tuple[dict[str, Any], str, str]:
    key = attestation_key(root, state_version)

    listing = aws_json(
        "list-objects-v2",
        "--bucket",
        bucket,
        "--prefix",
        key,
        "--max-keys",
        "2",
    )
    contents = listing.get("Contents", [])
    if not isinstance(contents, list):
        raise ProvenanceError(f"S3 returned an invalid attestation listing for {root}.")

    if not any(isinstance(item, dict) and item.get("Key") == key for item in contents):
        raise ProvenanceError(
            f"Missing attestation for {root} state version {state_version}. "
            "Historical state provenance has not been established."
        )

    with tempfile.TemporaryDirectory(prefix="tf-provenance-") as directory:
        body_path = Path(directory) / "attestation.json"
        response = aws_json(
            "get-object",
            "--bucket",
            bucket,
            "--key",
            key,
            str(body_path),
        )
        try:
            document = json.loads(body_path.read_text(encoding="utf-8"))
        except (OSError, ValueError) as exc:
            raise ProvenanceError(
                f"Attestation for {root} is missing or invalid."
            ) from exc

    version = response.get("VersionId")
    if not isinstance(version, str) or not version or version == "null":
        raise ProvenanceError(f"Attestation for {root} has no S3 VersionId.")
    if not isinstance(document, dict):
        raise ProvenanceError(f"Attestation for {root} is not a JSON object.")
    validate_attestation(document, root, state_version)
    return document, version, key


def validate_attestation(
    document: dict[str, Any], root: str, state_version: str
) -> None:
    expected = {
        "schema_version": SCHEMA_VERSION,
        "root": root,
        "state_key": state_key(root),
        "state_version_id": state_version,
        "repository": REPOSITORY,
        "workflow_path": WORKFLOW_PATH,
        "result": "success",
    }
    for field, value in expected.items():
        if document.get(field) != value:
            raise ProvenanceError(f"Attestation mismatch for {root}: invalid {field}.")
    for field in ("commit", "run_id"):
        if not isinstance(document.get(field), str) or not document[field]:
            raise ProvenanceError(f"Attestation for {root} lacks {field}.")


def capture(args: argparse.Namespace) -> None:
    stages = load_contract(args.contract)
    upstream: dict[str, dict[str, str]] = {}

    for source in prerequisites(args.root, stages):
        version = current_state_version(args.bucket, source)
        document, attestation_version, key = read_attestation(
            args.bucket, source, version
        )
        upstream[source] = {
            "state_key": state_key(source),
            "state_version_id": version,
            "attestation_key": key,
            "attestation_version_id": attestation_version,
            "attestation_commit": document["commit"],
            "attestation_run_id": document["run_id"],
        }

    metadata = {
        "schema_version": SCHEMA_VERSION,
        "root": args.root,
        "commit": args.commit,
        "run_id": args.run_id,
        "repository": REPOSITORY,
        "workflow_path": WORKFLOW_PATH,
        "upstream": upstream,
    }
    write_json(args.output, metadata)
    print(f"Captured provenance for {args.root}: {len(upstream)} prerequisite roots.")


def verify(args: argparse.Namespace) -> None:
    stages = load_contract(args.contract)
    try:
        metadata = json.loads(args.metadata.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise ProvenanceError(f"Cannot read plan metadata: {exc}") from exc

    if not isinstance(metadata, dict):
        raise ProvenanceError("Plan metadata must be a JSON object.")

    expected = {
        "schema_version": SCHEMA_VERSION,
        "root": args.root,
        "commit": args.commit,
        "run_id": args.run_id,
        "repository": REPOSITORY,
        "workflow_path": WORKFLOW_PATH,
    }
    for field, value in expected.items():
        if metadata.get(field) != value:
            raise ProvenanceError(f"Plan metadata mismatch: invalid {field}.")

    required = prerequisites(args.root, stages)
    upstream = metadata.get("upstream")
    if not isinstance(upstream, dict) or set(upstream) != set(required):
        raise ProvenanceError("Plan metadata prerequisite set differs from contract.")

    for source in required:
        recorded = upstream[source]
        if not isinstance(recorded, dict):
            raise ProvenanceError(f"Invalid provenance entry for {source}.")
        if recorded.get("state_key") != state_key(source):
            raise ProvenanceError(f"Invalid provenance state key for {source}.")

        current_version = current_state_version(args.bucket, source)
        if current_version != recorded.get("state_version_id"):
            raise ProvenanceError(f"Upstream state changed after planning: {source}.")

        document, attestation_version, key = read_attestation(
            args.bucket, source, current_version
        )
        if (
            key != recorded.get("attestation_key")
            or attestation_version != recorded.get("attestation_version_id")
            or document["commit"] != recorded.get("attestation_commit")
            or document["run_id"] != recorded.get("attestation_run_id")
        ):
            raise ProvenanceError(
                f"Upstream attestation changed after planning: {source}."
            )

    print(f"Verified plan provenance for {args.root}: {len(required)} prerequisites.")


def attest(args: argparse.Namespace) -> None:
    version = current_state_version(args.bucket, args.root)
    key = attestation_key(args.root, version)
    document = {
        "schema_version": SCHEMA_VERSION,
        "root": args.root,
        "state_key": state_key(args.root),
        "state_version_id": version,
        "repository": REPOSITORY,
        "workflow_path": WORKFLOW_PATH,
        "commit": args.commit,
        "run_id": args.run_id,
        "result": "success",
    }

    with tempfile.TemporaryDirectory(prefix="tf-provenance-") as directory:
        body_path = Path(directory) / "attestation.json"
        body_path.write_text(
            json.dumps(document, sort_keys=True) + "\n", encoding="utf-8"
        )
        try:
            response = aws_json(
                "put-object",
                "--bucket",
                args.bucket,
                "--key",
                key,
                "--body",
                str(body_path),
                "--content-type",
                "application/json",
                "--if-none-match",
                "*",
            )
        except ProvenanceError as exc:
            # Only an S3 conditional-write collision permits reuse.
            if "(PreconditionFailed)" not in str(exc):
                raise

            existing, _, _ = read_attestation(args.bucket, args.root, version)
            validate_attestation(existing, args.root, version)
            print(f"Existing successful attestation retained for {args.root}.")
            return

    version_id = response.get("VersionId")
    if not isinstance(version_id, str) or not version_id or version_id == "null":
        raise ProvenanceError("S3 did not return a usable attestation VersionId.")
    print(f"Published successful state attestation for {args.root}.")


def write_json(path: Path, value: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=path.parent,
            prefix=f".{path.name}.",
            suffix=".tmp",
            delete=False,
        ) as stream:
            temporary = Path(stream.name)
            os.chmod(temporary, 0o600)
            json.dump(value, stream, sort_keys=True, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        temporary = None
        persisted = json.loads(path.read_text(encoding="utf-8"))
        if persisted != value:
            raise ProvenanceError("Plan metadata persistence verification failed.")
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def parser() -> argparse.ArgumentParser:
    root = argparse.ArgumentParser(description=__doc__)
    commands = root.add_subparsers(dest="command", required=True)

    def common(name: str) -> argparse.ArgumentParser:
        command = commands.add_parser(name)
        command.add_argument("--root", required=True, choices=sorted(ROOTS))
        command.add_argument("--bucket", required=True)
        return command

    command = commands.add_parser("prerequisites")
    command.add_argument("--root", required=True, choices=sorted(ROOTS))
    command.add_argument("--contract", type=Path, required=True)

    command = common("capture")
    command.add_argument("--contract", type=Path, required=True)
    command.add_argument("--commit", required=True)
    command.add_argument("--run-id", required=True)
    command.add_argument("--output", type=Path, required=True)

    command = common("verify")
    command.add_argument("--contract", type=Path, required=True)
    command.add_argument("--commit", required=True)
    command.add_argument("--run-id", required=True)
    command.add_argument("--metadata", type=Path, required=True)

    command = common("attest")
    command.add_argument("--commit", required=True)
    command.add_argument("--run-id", required=True)
    return root


def main() -> int:
    args = parser().parse_args()
    try:
        if args.command == "prerequisites":
            stages = load_contract(args.contract)
            for prerequisite in prerequisites(args.root, stages):
                print(prerequisite)
        elif args.command == "capture":
            capture(args)
        elif args.command == "verify":
            verify(args)
        elif args.command == "attest":
            attest(args)
        else:
            raise ProvenanceError("Unsupported command.")
    except ProvenanceError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
