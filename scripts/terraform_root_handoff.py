#!/usr/bin/env python3

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parents[1]
BASE_ROOT = REPO_ROOT / "terraform/environments/dev"
CONTRACT_PATH = BASE_ROOT / "terraform-restructure-interface-contract-v6.json"

ROOTS = {
    "foundation": "foundation",
    "boundary-administration": "boundary-administration",
    "oidc-administration": "oidc-administration",
    "iam-governance": "iam-governance",
    "workloads": "workloads",
}

ALLOWED_EDGES = {
    ("foundation", "boundary-administration"),
    ("foundation", "iam-governance"),
    ("foundation", "workloads"),
    ("boundary-administration", "iam-governance"),
    ("oidc-administration", "iam-governance"),
    ("iam-governance", "workloads"),
}


class HandoffError(Exception):
    """Raised when a handoff cannot be generated safely."""


def load_contract(path: Path = CONTRACT_PATH) -> dict[str, Any]:
    try:
        contract = json.loads(path.read_text())
    except (OSError, json.JSONDecodeError) as exc:
        raise HandoffError(f"Cannot load interface contract: {exc}") from exc

    if not isinstance(contract, dict):
        raise HandoffError("Interface contract must be a JSON object.")

    if contract.get("artifact") != "terraform-restructure-interface-contract-v6":
        raise HandoffError("Unexpected contract artifact; expected contract v6.")

    required_sections = (
        "foundation_outputs",
        "consumer_inputs",
        "other_root_interfaces",
    )
    for section in required_sections:
        if not isinstance(contract.get(section), dict):
            raise HandoffError(f"Contract section is missing or malformed: {section}")

    shared_configuration = contract.get("shared_root_configuration")
    if not isinstance(shared_configuration, dict) or not shared_configuration:
        raise HandoffError(
            "Contract shared_root_configuration must be a non-empty object."
        )

    allowed_roots = set(ROOTS)

    for name, metadata in shared_configuration.items():
        label = f"shared_root_configuration.{name}"

        if not isinstance(name, str) or not name.strip():
            raise HandoffError(f"Invalid shared configuration name: {label}")

        if not isinstance(metadata, dict):
            raise HandoffError(f"Malformed shared configuration metadata: {label}")

        required_fields = (
            "roots",
            "required",
            "consistency",
            "state_handoff",
            "description",
            "validation",
        )
        missing_fields = [field for field in required_fields if field not in metadata]
        if missing_fields:
            raise HandoffError(
                f"Missing shared configuration fields in {label}: "
                + ", ".join(missing_fields)
            )

        roots = metadata["roots"]
        if (
            not isinstance(roots, list)
            or len(roots) < 2
            or any(
                not isinstance(root, str)
                or not root.strip()
                or root not in allowed_roots
                for root in roots
            )
        ):
            raise HandoffError(f"Invalid roots list in {label}.")

        if len(roots) != len(set(roots)):
            raise HandoffError(f"Duplicate roots in {label}.")

        if type(metadata["required"]) is not bool:
            raise HandoffError(f"Invalid required flag in {label}.")

        if metadata["consistency"] != "same-value-required-across-roots":
            raise HandoffError(f"Unsupported consistency rule in {label}.")

        if type(metadata["state_handoff"]) is not bool:
            raise HandoffError(f"Invalid state_handoff flag in {label}.")

        if metadata["state_handoff"]:
            raise HandoffError(
                f"Shared configuration cannot use state handoff: {label}"
            )

        for field in ("description", "validation"):
            value = metadata[field]
            if not isinstance(value, str) or not value.strip():
                raise HandoffError(f"Missing or invalid {field} in {label}.")

        if "default" in metadata:
            if metadata["required"]:
                raise HandoffError(
                    f"Required shared configuration cannot declare a default: {label}"
                )
            default = metadata["default"]
            if not isinstance(default, str) or not default.strip():
                raise HandoffError(
                    f"Invalid default value in {label}; expected a non-empty string."
                )

    def validate_consumers(
        metadata: dict[str, Any],
        label: str,
        *,
        allow_empty: bool,
        allow_missing: bool,
    ) -> None:
        if "consumers" not in metadata and allow_missing:
            return

        consumers = metadata.get("consumers")
        if not isinstance(consumers, dict):
            raise HandoffError(f"Malformed consumers mapping: {label}")
        if not consumers and not allow_empty:
            raise HandoffError(f"Empty consumers mapping: {label}")

        for target, attributes in consumers.items():
            if not isinstance(target, str) or not target.strip():
                raise HandoffError(f"Invalid consumer target: {label}")
            if target not in ROOTS.values():
                raise HandoffError(f"Unsupported consumer target: {label}.{target}")
            if (
                not isinstance(attributes, list)
                or not attributes
                or any(
                    not isinstance(attribute, str) or not attribute.strip()
                    for attribute in attributes
                )
            ):
                raise HandoffError(f"Invalid consumer attributes: {label}.{target}")

    def validate_metadata(
        entries: dict[str, Any],
        label: str,
        required_fields: tuple[str, ...],
        *,
        allow_empty_consumers: bool,
        allow_missing_consumers: bool = False,
    ) -> None:
        for name, metadata in entries.items():
            item_label = f"{label}.{name}"
            if not isinstance(name, str) or not name.strip():
                raise HandoffError(f"Invalid interface name: {item_label}")
            if not isinstance(metadata, dict):
                raise HandoffError(f"Malformed interface metadata: {item_label}")

            for field in required_fields:
                value = metadata.get(field)
                if not isinstance(value, str) or not value.strip():
                    raise HandoffError(
                        f"Missing or invalid {field} in interface metadata: {item_label}"
                    )

            validate_consumers(
                metadata,
                item_label,
                allow_empty=allow_empty_consumers,
                allow_missing=allow_missing_consumers,
            )

    validate_metadata(
        contract["foundation_outputs"],
        "foundation_outputs",
        ("resource", "attribute"),
        allow_empty_consumers=True,
    )

    consumer_inputs = contract["consumer_inputs"]
    expected_consumer_inputs = {
        "boundary_administration",
        "iam_governance",
        "workloads",
    }
    if set(consumer_inputs) != expected_consumer_inputs:
        missing = sorted(expected_consumer_inputs - set(consumer_inputs))
        unexpected = sorted(set(consumer_inputs) - expected_consumer_inputs)
        raise HandoffError(
            "Invalid consumer_inputs sections: "
            f"missing={missing}, unexpected={unexpected}"
        )

    for target, entries in consumer_inputs.items():
        if not isinstance(target, str) or not target.strip():
            raise HandoffError("Invalid consumer_inputs target.")
        if not isinstance(entries, dict) or not entries:
            raise HandoffError(f"Malformed or empty consumer_inputs section: {target}")

        validate_metadata(
            entries,
            f"consumer_inputs.{target}",
            ("resource", "attribute"),
            allow_empty_consumers=True,
        )

    interfaces = contract["other_root_interfaces"]
    expected_interfaces = {
        "boundary_administration_outputs",
        "oidc_administration_outputs",
        "iam_governance_outputs",
        "workloads_iam_governance_inputs",
    }
    if set(interfaces) != expected_interfaces:
        missing = sorted(expected_interfaces - set(interfaces))
        unexpected = sorted(set(interfaces) - expected_interfaces)
        raise HandoffError(
            "Invalid other_root_interfaces sections: "
            f"missing={missing}, unexpected={unexpected}"
        )

    for section in (
        "boundary_administration_outputs",
        "oidc_administration_outputs",
        "iam_governance_outputs",
    ):
        entries = interfaces.get(section)
        if not isinstance(entries, dict) or not entries:
            raise HandoffError(f"Contract interface is missing or malformed: {section}")

        validate_metadata(
            entries,
            section,
            ("resource", "type"),
            allow_empty_consumers=False,
            allow_missing_consumers=(section == "iam_governance_outputs"),
        )

    workloads_inputs = interfaces.get("workloads_iam_governance_inputs")
    if not isinstance(workloads_inputs, list) or not workloads_inputs:
        raise HandoffError("Malformed workloads IAM Governance input list.")

    if any(not isinstance(name, str) or not name.strip() for name in workloads_inputs):
        raise HandoffError("Workloads IAM Governance inputs must be non-empty strings.")

    if len(workloads_inputs) != len(set(workloads_inputs)):
        raise HandoffError("Duplicate names in workloads IAM Governance input list.")

    iam_outputs = interfaces["iam_governance_outputs"]
    unknown_inputs = set(workloads_inputs) - set(iam_outputs)
    if unknown_inputs:
        raise HandoffError(
            "Workloads IAM Governance inputs reference unknown outputs: "
            + ", ".join(sorted(unknown_inputs))
        )

    return contract


def resolve_interface(
    contract: dict[str, Any], source: str, target: str
) -> dict[str, str]:
    """Return consumer variable -> producer output mappings."""
    if (source, target) not in ALLOWED_EDGES:
        raise HandoffError(f"Unsupported handoff: {source} -> {target}")

    mapping: dict[str, str] = {}

    if source == "foundation":
        outputs = contract["foundation_outputs"]
        contract_target = {
            "boundary-administration": "boundary_administration",
            "iam-governance": "iam_governance",
            "workloads": "workloads",
        }[target]
        inputs = contract["consumer_inputs"].get(contract_target, {})

        for variable, metadata in inputs.items():
            resource = metadata.get("resource")
            attribute = metadata.get("attribute")

            matches = [
                output
                for output, output_metadata in outputs.items()
                if output_metadata.get("resource") == resource
                and output_metadata.get("attribute") == attribute
            ]

            if len(matches) != 1:
                raise HandoffError(
                    f"Foundation mapping for {variable} resolved to "
                    f"{len(matches)} outputs; expected exactly one."
                )

            mapping[variable] = matches[0]

    else:
        interfaces = contract["other_root_interfaces"]

        section = {
            "boundary-administration": "boundary_administration_outputs",
            "oidc-administration": "oidc_administration_outputs",
            "iam-governance": "iam_governance_outputs",
        }[source]

        outputs = interfaces[section]

        if source == "iam-governance":
            variables = interfaces["workloads_iam_governance_inputs"]
        else:
            variables = [
                name
                for name, metadata in outputs.items()
                if target in metadata.get("consumers", {})
            ]

        for variable in variables:
            if variable not in outputs:
                raise HandoffError(
                    f"Contract references missing producer output: {variable}"
                )
            mapping[variable] = variable

    if not mapping:
        raise HandoffError(f"Contract contains no interface for {source} -> {target}")

    return mapping


def load_outputs(source_root: Path, fixture: Path | None = None) -> dict[str, Any]:
    if fixture is not None:
        try:
            data = json.loads(fixture.read_text())
        except (OSError, json.JSONDecodeError) as exc:
            raise HandoffError(f"Cannot read output fixture: {exc}") from exc
    else:
        command = [
            "terraform",
            f"-chdir={source_root}",
            "output",
            "-json",
        ]
        try:
            result = subprocess.run(
                command,
                capture_output=True,
                text=True,
                check=False,
                timeout=30,
            )
        except subprocess.TimeoutExpired as exc:
            raise HandoffError(
                "terraform output exceeded the 30-second timeout."
            ) from exc

        if result.returncode:
            raise HandoffError(
                "terraform output failed. Confirm the source root has initialized "
                "state and has been successfully applied. "
                f"Details: {result.stderr.strip()}"
            )

        try:
            data = json.loads(result.stdout)
        except json.JSONDecodeError as exc:
            raise HandoffError("Terraform returned invalid output JSON.") from exc

    if not isinstance(data, dict):
        raise HandoffError("Terraform outputs must be a JSON object.")

    return data


def variable_has_null_default(root: Path, name: str) -> bool:
    """Check whether a consumer variable explicitly defaults to null."""
    pattern = re.compile(
        rf'(?m)^variable\s+"{re.escape(name)}"\s*\{{(.*?)^\}}\s*$',
        re.DOTALL,
    )

    for path in sorted(root.glob("*.tf")):
        try:
            text = path.read_text()
        except OSError as exc:
            raise HandoffError(f"Cannot read variable file {path}: {exc}") from exc

        match = pattern.search(text)
        if match:
            return bool(
                re.search(
                    r"^\s*default\s*=\s*null\s*(?:#.*)?$",
                    match.group(1),
                    re.M,
                )
            )

    raise HandoffError(f"Consumer variable declaration not found: {name}")


def build_payload(
    mapping: dict[str, str],
    outputs: dict[str, Any],
    target_root: Path,
) -> dict[str, Any]:
    if not isinstance(mapping, dict) or not mapping:
        raise HandoffError("Handoff mapping must be a non-empty object.")

    if not isinstance(outputs, dict):
        raise HandoffError("Producer outputs must be an object.")

    payload: dict[str, Any] = {}

    for variable, output_name in mapping.items():
        if (
            not isinstance(variable, str)
            or not variable.strip()
            or not isinstance(output_name, str)
            or not output_name.strip()
        ):
            raise HandoffError("Handoff mappings must contain non-empty string names.")

        if output_name not in outputs:
            if not variable_has_null_default(target_root, variable):
                raise HandoffError(f"Missing producer output: {output_name}")
            value = None
        else:
            item = outputs[output_name]
            if not isinstance(item, dict) or "value" not in item:
                raise HandoffError(f"Malformed Terraform output: {output_name}")

            if not isinstance(item.get("sensitive"), bool):
                raise HandoffError(
                    f"Terraform output lacks valid sensitivity metadata: {output_name}"
                )

            if item["sensitive"]:
                raise HandoffError(
                    f"Refusing to export sensitive output: {output_name}"
                )

            value = item["value"]

            if value is None and not variable_has_null_default(target_root, variable):
                raise HandoffError(
                    f"Output {output_name} is null, but consumer variable "
                    f"{variable} does not explicitly default to null."
                )

        payload[variable] = value

    return payload


def write_secure_json(
    destination: Path,
    payload: dict[str, Any],
    allowed_root: Path,
) -> None:
    """Atomically write a private JSON file without changing existing directory modes."""
    try:
        allowed_root = allowed_root.resolve(strict=True)
    except OSError as exc:
        raise HandoffError(f"Allowed root does not exist: {exc}") from exc

    destination = Path(os.path.abspath(destination))

    if not allowed_root.is_dir():
        raise HandoffError("Allowed root is not a directory.")

    if not destination.is_relative_to(allowed_root):
        raise HandoffError("Output path escapes the target root.")

    # Reject symlinks in every existing destination-parent component.
    # This prevents paths from being redirected, even to another location
    # that happens to remain inside the allowed root.
    for component in (destination.parent, *destination.parent.parents):
        if component == allowed_root.parent:
            break
        if component.is_symlink():
            raise HandoffError("Refusing symlinked output parent components.")
        if component == allowed_root:
            break

    if destination.is_symlink():
        raise HandoffError("Refusing to overwrite a symbolic link.")

    if destination.exists() and not destination.is_file():
        raise HandoffError("Destination exists and is not a regular file.")

    # Create missing parent directories privately. Never chmod an existing directory.
    missing = []
    cursor = destination.parent

    while not cursor.exists():
        missing.append(cursor)
        parent = cursor.parent
        if parent == cursor:
            raise HandoffError("Cannot locate an existing output parent directory.")
        cursor = parent

    try:
        existing_parent = cursor.resolve(strict=True)
    except OSError as exc:
        raise HandoffError(f"Cannot resolve output parent: {exc}") from exc

    if not existing_parent.is_relative_to(allowed_root):
        raise HandoffError("Output parent resolves outside the target root.")

    if not existing_parent.is_dir():
        raise HandoffError("Output parent is not a directory.")

    for directory in reversed(missing):
        try:
            directory.mkdir(mode=0o700)
            directory.chmod(0o700)
        except FileExistsError:
            if not directory.is_dir():
                raise HandoffError("Output parent path is not a directory.")

    try:
        resolved_parent = destination.parent.resolve(strict=True)
    except OSError as exc:
        raise HandoffError(f"Cannot resolve created output parent: {exc}") from exc

    if not resolved_parent.is_relative_to(allowed_root):
        raise HandoffError("Output parent escapes the target root.")

    if destination.is_symlink():
        raise HandoffError("Refusing to overwrite a symbolic link.")

    fd, temporary_name = tempfile.mkstemp(
        prefix=".handoff-",
        suffix=".tmp",
        dir=resolved_parent,
    )

    try:
        with os.fdopen(fd, "w") as stream:
            os.fchmod(stream.fileno(), 0o600)
            json.dump(payload, stream, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())

        os.replace(temporary_name, destination)

        # Persist the directory entry where supported.
        directory_fd = os.open(
            resolved_parent, os.O_RDONLY | getattr(os, "O_DIRECTORY", 0)
        )
        try:
            os.fsync(directory_fd)
        finally:
            os.close(directory_fd)

    except Exception:
        try:
            os.unlink(temporary_name)
        except FileNotFoundError:
            pass
        raise


def generate_handoff(
    source: str,
    target: str,
    output_path: Path | None = None,
    fixture: Path | None = None,
    contract_path: Path = CONTRACT_PATH,
) -> Path:
    if source not in ROOTS or target not in ROOTS:
        raise HandoffError("Unknown source or target root.")

    if source == target:
        raise HandoffError("Source and target roots must be different.")

    if (source, target) not in ALLOWED_EDGES:
        raise HandoffError(f"Unsupported handoff: {source} -> {target}")

    contract = load_contract(contract_path)
    mapping = resolve_interface(contract, source, target)

    source_root = BASE_ROOT / ROOTS[source]
    target_root = BASE_ROOT / ROOTS[target]

    outputs = load_outputs(source_root, fixture)
    payload = build_payload(mapping, outputs, target_root)

    destination = output_path or (
        target_root / ".generated" / f"{source}-to-{target}.tfvars.json"
    )

    # Do not resolve the final path component: the writer must inspect the
    # original destination for symlinks before replacing anything.
    destination = Path(os.path.abspath(destination))
    if not destination.is_relative_to(target_root.resolve()):
        raise HandoffError("Handoff file must be inside the consumer root.")

    write_secure_json(destination, payload, target_root)
    return destination


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, choices=ROOTS)
    parser.add_argument("--target", required=True, choices=ROOTS)
    parser.add_argument(
        "--outputs-json",
        type=Path,
        help="Offline Terraform output JSON fixture; intended for testing.",
    )
    parser.add_argument(
        "--contract",
        type=Path,
        default=CONTRACT_PATH,
    )
    args = parser.parse_args()

    try:
        destination = generate_handoff(
            args.source,
            args.target,
            fixture=args.outputs_json,
            contract_path=args.contract,
        )
    except (HandoffError, OSError, ValueError) as exc:
        print(f"HANDOFF FAILED: {exc}", file=sys.stderr)
        return 1

    print(f"HANDOFF GENERATED: {destination}")
    print(f"Permissions: {oct(destination.stat().st_mode & 0o777)}")
    print("Pass this file to Terraform with -var-file.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
