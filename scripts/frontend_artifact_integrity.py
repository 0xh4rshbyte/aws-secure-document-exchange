from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import stat
import sys
import tempfile
from pathlib import Path, PurePosixPath
from typing import Any


MANIFEST_NAME = "frontend-artifact-manifest.json"
SCHEMA_VERSION = 1
SHA256_PATTERN = re.compile(r"[0-9a-f]{64}\Z")
REVISION_PATTERN = re.compile(r"[0-9a-f]{40}\Z")
CHUNK_SIZE = 1024 * 1024


class IntegrityError(Exception):
    """Raised when a frontend artifact fails integrity validation."""


def _validate_root(root: Path) -> Path:
    if root.is_symlink() or not root.is_dir():
        raise IntegrityError(f"Artifact root is not a regular directory: {root}")
    return root.resolve(strict=True)


def _payload_files(root: Path) -> dict[str, Path]:
    files: dict[str, Path] = {}

    for candidate in root.rglob("*"):
        if candidate.is_symlink():
            raise IntegrityError(
                f"Symlinks are not permitted in frontend artifacts: {candidate}"
            )

        if candidate.is_dir():
            continue

        if not candidate.is_file():
            raise IntegrityError(
                f"Non-regular filesystem entry in frontend artifact: {candidate}"
            )

        relative = candidate.relative_to(root).as_posix()

        if relative == MANIFEST_NAME:
            continue

        files[relative] = candidate

    return files


def _hash_file(file_path: Path) -> tuple[str, int]:
    before = file_path.stat()

    if not stat.S_ISREG(before.st_mode):
        raise IntegrityError(f"Artifact entry is not a regular file: {file_path}")

    digest = hashlib.sha256()
    byte_count = 0

    with file_path.open("rb") as stream:
        while chunk := stream.read(CHUNK_SIZE):
            digest.update(chunk)
            byte_count += len(chunk)

    after = file_path.stat()

    if (
        before.st_size != after.st_size
        or before.st_mtime_ns != after.st_mtime_ns
        or byte_count != after.st_size
    ):
        raise IntegrityError(f"Artifact file changed while being hashed: {file_path}")

    return digest.hexdigest(), byte_count


def create_manifest(root: Path, source_revision: str) -> Path:
    """Create an atomic manifest for every regular file under root."""
    root = _validate_root(root)

    if not REVISION_PATTERN.fullmatch(source_revision):
        raise IntegrityError("Source revision must be a 40-character Git commit SHA.")

    files = _payload_files(root)
    if "index.html" not in files:
        raise IntegrityError("Frontend artifact is missing index.html.")

    entries: list[dict[str, Any]] = []

    for relative in sorted(files):
        digest, size = _hash_file(files[relative])
        entries.append(
            {
                "path": relative,
                "sha256": digest,
                "size_bytes": size,
            }
        )

    manifest = {
        "schema_version": SCHEMA_VERSION,
        "source_revision": source_revision,
        "files": entries,
    }

    manifest_path = root / MANIFEST_NAME
    temporary_path: Path | None = None

    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            dir=root,
            prefix=".frontend-manifest-",
            suffix=".tmp",
            delete=False,
        ) as stream:
            temporary_path = Path(stream.name)
            json.dump(manifest, stream, indent=2, sort_keys=True)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())

        os.replace(temporary_path, manifest_path)
    finally:
        if temporary_path is not None and temporary_path.exists():
            temporary_path.unlink()

    return manifest_path


def _validate_manifest_path(value: Any) -> str:
    if not isinstance(value, str) or not value:
        raise IntegrityError("Manifest contains an invalid file path.")

    if "\\" in value or "\x00" in value:
        raise IntegrityError(f"Manifest contains an unsafe path: {value!r}")

    relative = PurePosixPath(value)

    if (
        relative.is_absolute()
        or relative.as_posix() != value
        or any(part in {"", ".", ".."} for part in relative.parts)
        or (relative.parts and relative.parts[0].endswith(":"))
    ):
        raise IntegrityError(f"Manifest contains an unsafe path: {value!r}")

    if value == MANIFEST_NAME:
        raise IntegrityError("Manifest must not list itself as an artifact file.")

    return value


def verify_manifest(root: Path, expected_revision: str) -> int:
    """Verify manifest structure, source revision, file set, sizes and hashes."""
    root = _validate_root(root)

    if not REVISION_PATTERN.fullmatch(expected_revision):
        raise IntegrityError("Expected revision must be a 40-character Git commit SHA.")

    manifest_path = root / MANIFEST_NAME

    if manifest_path.is_symlink() or not manifest_path.is_file():
        raise IntegrityError(
            "Frontend artifact integrity manifest is missing or invalid."
        )

    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise IntegrityError(f"Cannot read integrity manifest: {error}") from error

    if not isinstance(manifest, dict) or set(manifest) != {
        "schema_version",
        "source_revision",
        "files",
    }:
        raise IntegrityError("Integrity manifest has an invalid structure.")

    if (
        type(manifest["schema_version"]) is not int
        or manifest["schema_version"] != SCHEMA_VERSION
    ):
        raise IntegrityError("Unsupported integrity manifest schema version.")

    if manifest["source_revision"] != expected_revision:
        raise IntegrityError(
            "Artifact source revision does not match the current workflow commit."
        )

    entries = manifest["files"]
    if not isinstance(entries, list) or not entries:
        raise IntegrityError("Integrity manifest contains no file entries.")

    expected: dict[str, tuple[str, int]] = {}

    for entry in entries:
        if not isinstance(entry, dict) or set(entry) != {
            "path",
            "sha256",
            "size_bytes",
        }:
            raise IntegrityError("Integrity manifest contains an invalid file entry.")

        relative = _validate_manifest_path(entry["path"])
        digest = entry["sha256"]
        size = entry["size_bytes"]

        if not isinstance(digest, str) or not SHA256_PATTERN.fullmatch(digest):
            raise IntegrityError(f"Invalid SHA-256 digest for {relative}.")

        if type(size) is not int or size < 0:
            raise IntegrityError(f"Invalid file size for {relative}.")

        if relative in expected:
            raise IntegrityError(f"Duplicate manifest entry: {relative}")

        expected[relative] = (digest, size)

    actual_files = _payload_files(root)

    if set(actual_files) != set(expected):
        missing = sorted(set(expected) - set(actual_files))
        unexpected = sorted(set(actual_files) - set(expected))
        raise IntegrityError(
            f"Artifact file set mismatch; missing={missing}, unexpected={unexpected}"
        )

    for relative in sorted(expected):
        expected_digest, expected_size = expected[relative]
        actual_digest, actual_size = _hash_file(actual_files[relative])

        if actual_size != expected_size:
            raise IntegrityError(f"File size mismatch: {relative}")

        if actual_digest != expected_digest:
            raise IntegrityError(f"SHA-256 mismatch: {relative}")

    return len(expected)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="command", required=True)

    create_parser = subparsers.add_parser("create")
    create_parser.add_argument("--root", type=Path, required=True)
    create_parser.add_argument("--source-revision", required=True)

    verify_parser = subparsers.add_parser("verify")
    verify_parser.add_argument("--root", type=Path, required=True)
    verify_parser.add_argument("--expected-revision", required=True)

    arguments = parser.parse_args()

    try:
        if arguments.command == "create":
            manifest_path = create_manifest(
                arguments.root,
                arguments.source_revision,
            )
            print(f"Created {manifest_path}")
        else:
            count = verify_manifest(
                arguments.root,
                arguments.expected_revision,
            )
            print(f"Verified {count} frontend artifact files.")
    except (IntegrityError, OSError) as error:
        print(f"Frontend artifact integrity check failed: {error}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
