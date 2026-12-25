import argparse
import json
from pathlib import Path

import pytest

from scripts import terraform_state_provenance as provenance


CONTRACT = {
    "deployment_order": [
        ["foundation"],
        ["boundary-administration", "oidc-administration"],
        ["iam-governance"],
        ["workloads"],
    ]
}


def valid_attestation(root="foundation", version="state-v1"):
    return {
        "schema_version": provenance.SCHEMA_VERSION,
        "root": root,
        "state_key": provenance.state_key(root),
        "state_version_id": version,
        "repository": provenance.REPOSITORY,
        "workflow_path": provenance.WORKFLOW_PATH,
        "commit": "commit-123",
        "run_id": "run-456",
        "result": "success",
    }


def test_contract_prerequisites_are_transitive():
    stages = (
        provenance.load_contract_from_value(CONTRACT)
        if hasattr(provenance, "load_contract_from_value")
        else CONTRACT["deployment_order"]
    )

    assert provenance.prerequisites("foundation", stages) == []
    assert provenance.prerequisites("boundary-administration", stages) == ["foundation"]
    assert provenance.prerequisites("oidc-administration", stages) == ["foundation"]
    assert provenance.prerequisites("iam-governance", stages) == [
        "foundation",
        "boundary-administration",
        "oidc-administration",
    ]
    assert provenance.prerequisites("workloads", stages) == [
        "foundation",
        "boundary-administration",
        "oidc-administration",
        "iam-governance",
    ]


@pytest.mark.parametrize(
    "root",
    ["unknown", "", "../foundation"],
)
def test_prerequisites_reject_unsupported_roots(root):
    with pytest.raises(provenance.ProvenanceError):
        provenance.prerequisites(root, CONTRACT["deployment_order"])


def test_attestation_key_encodes_version_id():
    key = provenance.attestation_key("foundation", "opaque/version+id")
    assert key.startswith("deployment-attestations/dev/foundation/")
    assert key.endswith(".json")
    assert "/" not in key.rsplit("/", 1)[1]


@pytest.mark.parametrize("version", ["", "None", "null"])
def test_attestation_key_rejects_missing_version(version):
    with pytest.raises(provenance.ProvenanceError):
        provenance.attestation_key("foundation", version)


def test_validate_attestation_accepts_matching_document():
    provenance.validate_attestation(valid_attestation(), "foundation", "state-v1")


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("root", "workloads"),
        ("state_key", "wrong.tfstate"),
        ("state_version_id", "different-version"),
        ("repository", "attacker/repository"),
        ("workflow_path", "other.yml"),
        ("result", "failure"),
        ("schema_version", 999),
        ("commit", ""),
        ("run_id", ""),
    ],
)
def test_validate_attestation_rejects_mismatches(field, value):
    document = valid_attestation()
    document[field] = value

    with pytest.raises(provenance.ProvenanceError):
        provenance.validate_attestation(document, "foundation", "state-v1")


def test_attest_writes_valid_json_with_real_newline(tmp_path, monkeypatch):
    args = argparse.Namespace(
        bucket="test-bucket",
        root="foundation",
        commit="commit-123",
        run_id="run-456",
    )
    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )

    observed = {}

    def fake_aws_json(*command):
        observed["command"] = command
        body_index = command.index("--body") + 1
        body = Path(command[body_index]).read_bytes()
        observed["body"] = body
        observed["document"] = json.loads(body)
        return {"VersionId": "attestation-v1"}

    monkeypatch.setattr(provenance, "aws_json", fake_aws_json)

    provenance.attest(args)

    assert observed["body"].endswith(b"\n")
    assert not observed["body"].endswith(b"\\n")
    assert observed["document"] == valid_attestation()
    command = observed["command"]
    assert command[command.index("--if-none-match") + 1] == "*"


def test_attest_propagates_non_collision_s3_errors(monkeypatch):
    args = argparse.Namespace(
        bucket="test-bucket",
        root="foundation",
        commit="commit-123",
        run_id="run-456",
    )
    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )

    def fail_write(*command):
        raise provenance.ProvenanceError(
            "AWS S3 operation failed: An error occurred (AccessDenied)"
        )

    monkeypatch.setattr(provenance, "aws_json", fail_write)

    def unexpected_read(*args):
        pytest.fail("Existing attestation must not be read after AccessDenied.")

    monkeypatch.setattr(provenance, "read_attestation", unexpected_read)

    with pytest.raises(provenance.ProvenanceError, match="AccessDenied"):
        provenance.attest(args)


def test_attest_reuses_existing_attestation_only_after_precondition_failure(
    monkeypatch,
):
    args = argparse.Namespace(
        bucket="test-bucket",
        root="foundation",
        commit="commit-123",
        run_id="run-456",
    )
    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )

    def collide(*command):
        raise provenance.ProvenanceError(
            "AWS S3 operation failed: An error occurred (PreconditionFailed)"
        )

    monkeypatch.setattr(provenance, "aws_json", collide)
    monkeypatch.setattr(
        provenance,
        "read_attestation",
        lambda bucket, root, version: (
            valid_attestation(root, version),
            "attestation-v1",
            provenance.attestation_key(root, version),
        ),
    )

    provenance.attest(args)


def test_attest_rejects_invalid_existing_attestation_after_collision(
    monkeypatch,
):
    args = argparse.Namespace(
        bucket="test-bucket",
        root="foundation",
        commit="commit-123",
        run_id="run-456",
    )
    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )

    def collide(*command):
        raise provenance.ProvenanceError(
            "AWS S3 operation failed: An error occurred (PreconditionFailed)"
        )

    monkeypatch.setattr(provenance, "aws_json", collide)

    invalid = valid_attestation()
    invalid["result"] = "failure"
    monkeypatch.setattr(
        provenance,
        "read_attestation",
        lambda bucket, root, version: (
            invalid,
            "attestation-v1",
            provenance.attestation_key(root, version),
        ),
    )

    with pytest.raises(provenance.ProvenanceError, match="result"):
        provenance.attest(args)


def test_capture_fails_closed_when_prerequisite_attestation_is_missing(
    tmp_path, monkeypatch
):
    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    args = argparse.Namespace(
        contract=contract,
        root="boundary-administration",
        bucket="test-bucket",
        commit="commit-123",
        run_id="run-456",
        output=tmp_path / "metadata.json",
    )

    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )

    def missing(*args):
        raise provenance.ProvenanceError("AccessDenied")

    monkeypatch.setattr(provenance, "read_attestation", missing)

    with pytest.raises(provenance.ProvenanceError, match="AccessDenied"):
        provenance.capture(args)

    assert not args.output.exists()


def test_verify_rejects_changed_upstream_state(tmp_path, monkeypatch):
    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    metadata = {
        "schema_version": provenance.SCHEMA_VERSION,
        "root": "boundary-administration",
        "commit": "commit-123",
        "run_id": "run-456",
        "repository": provenance.REPOSITORY,
        "workflow_path": provenance.WORKFLOW_PATH,
        "upstream": {
            "foundation": {
                "state_key": provenance.state_key("foundation"),
                "state_version_id": "old-state-version",
                "attestation_key": provenance.attestation_key(
                    "foundation", "old-state-version"
                ),
                "attestation_version_id": "attestation-v1",
                "attestation_commit": "commit-123",
                "attestation_run_id": "run-456",
            }
        },
    }

    metadata_path = tmp_path / "metadata.json"
    metadata_path.write_text(json.dumps(metadata), encoding="utf-8")

    args = argparse.Namespace(
        contract=contract,
        root="boundary-administration",
        bucket="test-bucket",
        commit="commit-123",
        run_id="run-456",
        metadata=metadata_path,
    )

    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "new-state-version"
    )

    with pytest.raises(provenance.ProvenanceError, match="state changed"):
        provenance.verify(args)


def test_prerequisites_cli_outputs_contract_order(tmp_path, monkeypatch, capsys):
    import sys

    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    monkeypatch.setattr(
        sys,
        "argv",
        [
            "terraform_state_provenance.py",
            "prerequisites",
            "--root",
            "iam-governance",
            "--contract",
            str(contract),
        ],
    )

    assert provenance.main() == 0
    assert capsys.readouterr().out.splitlines() == [
        "foundation",
        "boundary-administration",
        "oidc-administration",
    ]


def test_prerequisites_cli_outputs_nothing_for_foundation(
    tmp_path, monkeypatch, capsys
):
    import sys

    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    monkeypatch.setattr(
        sys,
        "argv",
        [
            "terraform_state_provenance.py",
            "prerequisites",
            "--root",
            "foundation",
            "--contract",
            str(contract),
        ],
    )

    assert provenance.main() == 0
    assert capsys.readouterr().out == ""


# Additional regression coverage for provenance validation.


# Additional regression coverage for provenance validation.


@pytest.mark.parametrize("version", [None, "", "null", 123])
def test_attest_rejects_unusable_s3_version_id(monkeypatch, version):
    args = argparse.Namespace(
        bucket="test-bucket",
        root="foundation",
        commit="commit-123",
        run_id="run-456",
    )
    monkeypatch.setattr(
        provenance, "current_state_version", lambda bucket, root: "state-v1"
    )
    monkeypatch.setattr(provenance, "aws_json", lambda *command: {"VersionId": version})

    with pytest.raises(
        provenance.ProvenanceError, match="usable attestation VersionId"
    ):
        provenance.attest(args)


def _verification_fixture(tmp_path, state_key_value=None):
    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    recorded_state_key = (
        provenance.state_key("foundation")
        if state_key_value is None
        else state_key_value
    )
    metadata = {
        "schema_version": provenance.SCHEMA_VERSION,
        "root": "boundary-administration",
        "commit": "commit-123",
        "run_id": "run-456",
        "repository": provenance.REPOSITORY,
        "workflow_path": provenance.WORKFLOW_PATH,
        "upstream": {
            "foundation": {
                "state_key": recorded_state_key,
                "state_version_id": "state-v1",
                "attestation_key": provenance.attestation_key("foundation", "state-v1"),
                "attestation_version_id": "attestation-v1",
                "attestation_commit": "commit-123",
                "attestation_run_id": "run-456",
            }
        },
    }
    metadata_path = tmp_path / "metadata.json"
    metadata_path.write_text(json.dumps(metadata), encoding="utf-8")

    args = argparse.Namespace(
        contract=contract,
        root="boundary-administration",
        bucket="test-bucket",
        commit="commit-123",
        run_id="run-456",
        metadata=metadata_path,
    )
    return args


def test_verify_accepts_matching_upstream_provenance(tmp_path, monkeypatch):
    args = _verification_fixture(tmp_path)
    key = provenance.attestation_key("foundation", "state-v1")

    monkeypatch.setattr(
        provenance,
        "current_state_version",
        lambda bucket, root: "state-v1",
    )
    monkeypatch.setattr(
        provenance,
        "read_attestation",
        lambda bucket, root, version: (
            valid_attestation(root, version),
            "attestation-v1",
            key,
        ),
    )

    provenance.verify(args)


def test_verify_rejects_tampered_upstream_state_key(tmp_path, monkeypatch):
    args = _verification_fixture(tmp_path, "attacker/other.tfstate")

    def unexpected_state_read(*args):
        pytest.fail("State must not be queried when metadata has an invalid state key.")

    monkeypatch.setattr(provenance, "current_state_version", unexpected_state_read)

    with pytest.raises(provenance.ProvenanceError, match="state key"):
        provenance.verify(args)


@pytest.mark.parametrize(
    ("body", "version", "message"),
    [
        (b"{", "attestation-v1", "missing or invalid"),
        (b"[]", "attestation-v1", "not a JSON object"),
        (
            json.dumps(valid_attestation()).encode(),
            None,
            "no S3 VersionId",
        ),
        (
            json.dumps(valid_attestation()).encode(),
            "null",
            "no S3 VersionId",
        ),
    ],
)
def test_read_attestation_rejects_invalid_object(
    tmp_path, monkeypatch, body, version, message
):
    def fake_aws_json(*command):
        if command[0] == "list-objects-v2":
            return {
                "Contents": [
                    {
                        "Key": provenance.attestation_key(
                            "foundation",
                            "state-v1",
                        )
                    }
                ]
            }

        if command[0] == "get-object":
            Path(command[-1]).write_bytes(body)
            return {"VersionId": version}

        pytest.fail(f"Unexpected S3 operation: {command[0]}")

    monkeypatch.setattr(provenance, "aws_json", fake_aws_json)

    with pytest.raises(provenance.ProvenanceError, match=message):
        provenance.read_attestation("test-bucket", "foundation", "state-v1")


@pytest.mark.parametrize("version", [None, "", "null", 123])
def test_current_state_version_rejects_unusable_version_id(monkeypatch, version):
    monkeypatch.setattr(provenance, "aws_json", lambda *command: {"VersionId": version})

    with pytest.raises(provenance.ProvenanceError, match="no usable S3 VersionId"):
        provenance.current_state_version("test-bucket", "foundation")


def test_write_json_persists_data_with_restrictive_permissions(tmp_path):
    import stat

    output = tmp_path / "metadata.json"
    expected = {"root": "foundation", "schema_version": 1}

    provenance.write_json(output, expected)

    assert json.loads(output.read_text(encoding="utf-8")) == expected
    assert stat.S_IMODE(output.stat().st_mode) == 0o600
    assert list(tmp_path.glob(".metadata.json.*.tmp")) == []


def test_write_json_cleans_up_after_serialization_failure(tmp_path, monkeypatch):
    output = tmp_path / "metadata.json"
    original = '{"original": true}\n'
    output.write_text(original, encoding="utf-8")

    def fail_dump(*args, **kwargs):
        raise TypeError("simulated serialization failure")

    monkeypatch.setattr(provenance.json, "dump", fail_dump)

    with pytest.raises(TypeError, match="simulated serialization failure"):
        provenance.write_json(output, {"replacement": True})

    assert output.read_text(encoding="utf-8") == original
    assert list(tmp_path.glob(".metadata.json.*.tmp")) == []


def test_write_json_preserves_existing_file_when_replace_fails(tmp_path, monkeypatch):
    output = tmp_path / "metadata.json"
    original = '{"original": true}\n'
    output.write_text(original, encoding="utf-8")

    def fail_replace(source, destination):
        raise OSError("simulated atomic replacement failure")

    monkeypatch.setattr(provenance.os, "replace", fail_replace)

    with pytest.raises(OSError, match="simulated atomic replacement failure"):
        provenance.write_json(output, {"replacement": True})

    assert output.read_text(encoding="utf-8") == original
    assert list(tmp_path.glob(".metadata.json.*.tmp")) == []


@pytest.mark.parametrize(
    "contract_value",
    [
        "not-json",
        "[]",
        "{}",
        '{"deployment_order": []}',
        '{"deployment_order": ["foundation"]}',
        '{"deployment_order": [[]]}',
        '{"deployment_order": [["unknown"]]}',
        '{"deployment_order": [["foundation"], ["foundation"], '
        '["boundary-administration"], ["oidc-administration"], '
        '["iam-governance"], ["workloads"]]}',
        '{"deployment_order": [["foundation"], '
        '["boundary-administration"], ["oidc-administration"], '
        '["iam-governance"]]}',
    ],
)
def test_load_contract_rejects_malformed_contracts(tmp_path, contract_value):
    contract = tmp_path / "contract.json"
    contract.write_text(contract_value, encoding="utf-8")

    with pytest.raises(provenance.ProvenanceError):
        provenance.load_contract(contract)


def test_aws_json_wraps_missing_executable(monkeypatch):
    def missing_executable(*args, **kwargs):
        raise FileNotFoundError("aws executable not found")

    monkeypatch.setattr(provenance.subprocess, "run", missing_executable)

    with pytest.raises(provenance.ProvenanceError, match="aws executable not found"):
        provenance.aws_json("head-object", "--bucket", "test-bucket")


def test_aws_json_wraps_command_failure(monkeypatch):
    def failed_command(*args, **kwargs):
        raise provenance.subprocess.CalledProcessError(
            1, ["aws", "s3api"], stderr="AccessDenied"
        )

    monkeypatch.setattr(provenance.subprocess, "run", failed_command)

    with pytest.raises(provenance.ProvenanceError, match="AccessDenied"):
        provenance.aws_json("head-object", "--bucket", "test-bucket")


@pytest.mark.parametrize("stdout", ["not-json", "[]", "null", "123"])
def test_aws_json_rejects_invalid_responses(monkeypatch, stdout):
    class Completed:
        def __init__(self):
            self.stdout = stdout

    monkeypatch.setattr(
        provenance.subprocess, "run", lambda *args, **kwargs: Completed()
    )

    with pytest.raises(provenance.ProvenanceError):
        provenance.aws_json("head-object", "--bucket", "test-bucket")


def test_capture_fails_without_metadata_when_later_prerequisite_fails(
    tmp_path, monkeypatch
):
    contract = tmp_path / "contract.json"
    contract.write_text(json.dumps(CONTRACT), encoding="utf-8")

    output = tmp_path / "metadata.json"
    args = argparse.Namespace(
        contract=contract,
        root="iam-governance",
        bucket="test-bucket",
        commit="commit-123",
        run_id="run-456",
        output=output,
    )

    monkeypatch.setattr(
        provenance,
        "current_state_version",
        lambda bucket, root: f"{root}-version",
    )

    calls = []

    def read_attestation(bucket, root, version):
        calls.append(root)
        if root == "foundation":
            return (
                valid_attestation(root, version),
                "attestation-v1",
                provenance.attestation_key(root, version),
            )
        raise provenance.ProvenanceError("simulated later prerequisite failure")

    monkeypatch.setattr(provenance, "read_attestation", read_attestation)

    with pytest.raises(provenance.ProvenanceError, match="later prerequisite failure"):
        provenance.capture(args)

    assert calls == ["foundation", "boundary-administration"]
    assert not output.exists()


def test_read_attestation_checks_exact_key_before_get_object(tmp_path, monkeypatch):
    root = "foundation"
    state_version = "state-v1"
    key = provenance.attestation_key(root, state_version)
    calls = []

    def fake_aws_json(*command):
        calls.append(command)

        if command[0] == "list-objects-v2":
            assert command[command.index("--bucket") + 1] == "test-bucket"
            assert command[command.index("--prefix") + 1] == key
            assert command[command.index("--max-keys") + 1] == "2"
            return {"Contents": [{"Key": key}]}

        if command[0] == "get-object":
            body_path = Path(command[-1])
            body_path.write_text(
                json.dumps(valid_attestation(root, state_version)),
                encoding="utf-8",
            )
            return {"VersionId": "attestation-v1"}

        pytest.fail(f"Unexpected S3 operation: {command[0]}")

    monkeypatch.setattr(provenance, "aws_json", fake_aws_json)

    document, attestation_version, observed_key = provenance.read_attestation(
        "test-bucket",
        root,
        state_version,
    )

    assert document == valid_attestation(root, state_version)
    assert attestation_version == "attestation-v1"
    assert observed_key == key
    assert [call[0] for call in calls] == ["list-objects-v2", "get-object"]


def test_read_attestation_rejects_similarly_prefixed_key(
    monkeypatch,
):
    root = "foundation"
    state_version = "state-v1"
    key = provenance.attestation_key(root, state_version)

    monkeypatch.setattr(
        provenance,
        "aws_json",
        lambda *command: {"Contents": [{"Key": f"{key}.unrelated"}]},
    )

    with pytest.raises(provenance.ProvenanceError, match="Missing attestation"):
        provenance.read_attestation("test-bucket", root, state_version)


def test_read_attestation_rejects_missing_attestation(
    monkeypatch,
):
    monkeypatch.setattr(
        provenance,
        "aws_json",
        lambda *command: {"Contents": []},
    )

    with pytest.raises(
        provenance.ProvenanceError,
        match="Historical state provenance has not been established",
    ):
        provenance.read_attestation("test-bucket", "foundation", "state-v1")


def test_read_attestation_propagates_listing_access_denied(
    monkeypatch,
):
    def fail_listing(*command):
        assert command[0] == "list-objects-v2"
        raise provenance.ProvenanceError(
            "AWS S3 operation failed: An error occurred (AccessDenied)"
        )

    monkeypatch.setattr(provenance, "aws_json", fail_listing)

    with pytest.raises(provenance.ProvenanceError, match="AccessDenied"):
        provenance.read_attestation("test-bucket", "foundation", "state-v1")
