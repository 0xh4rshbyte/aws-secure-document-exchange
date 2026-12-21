"""Regression tests for frontend artifact integrity verification."""

import json
from pathlib import Path

import pytest

from scripts.frontend_artifact_integrity import (
    MANIFEST_NAME,
    IntegrityError,
    create_manifest,
    verify_manifest,
)


REVISION = "a" * 40


def _build_artifact(root: Path) -> None:
    (root / "assets").mkdir(parents=True)
    (root / "index.html").write_text(
        '<html><script src="/assets/app.js"></script></html>',
        encoding="utf-8",
    )
    (root / "assets/app.js").write_text(
        "console.log('frontend');",
        encoding="utf-8",
    )


def _read_manifest(root: Path) -> dict:
    return json.loads((root / MANIFEST_NAME).read_text(encoding="utf-8"))


def _write_manifest(root: Path, manifest: dict) -> None:
    (root / MANIFEST_NAME).write_text(
        json.dumps(manifest),
        encoding="utf-8",
    )


def test_manifest_creation_and_verification(tmp_path: Path):
    _build_artifact(tmp_path)

    manifest_path = create_manifest(tmp_path, REVISION)

    assert manifest_path.is_file()
    assert verify_manifest(tmp_path, REVISION) == 2


def test_manifest_is_deterministic(tmp_path: Path):
    _build_artifact(tmp_path)

    create_manifest(tmp_path, REVISION)
    first = (tmp_path / MANIFEST_NAME).read_bytes()

    create_manifest(tmp_path, REVISION)
    second = (tmp_path / MANIFEST_NAME).read_bytes()

    assert first == second


def test_manifest_rejects_modified_file(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    (tmp_path / "assets/app.js").write_text("modified", encoding="utf-8")

    with pytest.raises(IntegrityError, match="size mismatch|SHA-256 mismatch"):
        verify_manifest(tmp_path, REVISION)


def test_manifest_rejects_missing_file(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    (tmp_path / "assets/app.js").unlink()

    with pytest.raises(IntegrityError, match="file set mismatch"):
        verify_manifest(tmp_path, REVISION)


def test_manifest_rejects_unexpected_file(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    (tmp_path / "unexpected.js").write_text("unexpected", encoding="utf-8")

    with pytest.raises(IntegrityError, match="file set mismatch"):
        verify_manifest(tmp_path, REVISION)


def test_manifest_rejects_wrong_source_revision(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    with pytest.raises(IntegrityError, match="source revision"):
        verify_manifest(tmp_path, "b" * 40)


@pytest.mark.parametrize(
    "unsafe_path",
    [
        "../outside.txt",
        "/absolute.txt",
        "assets/../outside.txt",
        r"assets\\outside.txt",
    ],
)
def test_manifest_rejects_unsafe_paths(tmp_path: Path, unsafe_path: str):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    manifest = _read_manifest(tmp_path)
    manifest["files"][0]["path"] = unsafe_path
    _write_manifest(tmp_path, manifest)

    with pytest.raises(IntegrityError, match="unsafe path"):
        verify_manifest(tmp_path, REVISION)


def test_manifest_rejects_duplicate_entries(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    manifest = _read_manifest(tmp_path)
    manifest["files"].append(manifest["files"][0])
    _write_manifest(tmp_path, manifest)

    with pytest.raises(IntegrityError, match="Duplicate"):
        verify_manifest(tmp_path, REVISION)


def test_manifest_rejects_symlinks(tmp_path: Path):
    _build_artifact(tmp_path)
    (tmp_path / "linked.js").symlink_to(tmp_path / "index.html")

    with pytest.raises(IntegrityError, match="Symlinks"):
        create_manifest(tmp_path, REVISION)


def test_manifest_requires_index_html(tmp_path: Path):
    (tmp_path / "app.js").write_text("console.log('test');", encoding="utf-8")

    with pytest.raises(IntegrityError, match="index.html"):
        create_manifest(tmp_path, REVISION)


def test_manifest_rejects_invalid_digest(tmp_path: Path):
    _build_artifact(tmp_path)
    create_manifest(tmp_path, REVISION)

    manifest = _read_manifest(tmp_path)
    manifest["files"][0]["sha256"] = "not-a-digest"
    _write_manifest(tmp_path, manifest)

    with pytest.raises(IntegrityError, match="SHA-256"):
        verify_manifest(tmp_path, REVISION)
