#!/usr/bin/env python3
"""Guarded two-stage migration of bootstrap apply-role inline IAM policies."""

from __future__ import annotations

import argparse
import os
import re
import stat
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "terraform-execution-policies.tf"
MANAGED = ROOT / "terraform-execution-apply-managed-policies.tf"
TEST = ROOT / "terraform-apply-managed-policy-contract.tftest.hcl"

FAILED_INLINE = {
    "terraform_apply_state",
    "terraform_apply_apigateway",
    "terraform_apply_ec2",
    "terraform_apply_cloudwatch_delivery",
    "terraform_apply_cloudtrail",
    "terraform_apply_cloudwatch",
}
EXISTING_INLINE = {
    "terraform_apply_pass_role",
    "terraform_apply_elbv2",
    "terraform_apply_autoscaling",
    "terraform_apply_ssm",
    "terraform_apply_flow_logs_delivery",
    "terraform_apply_sns",
}
ALL_INLINE = FAILED_INLINE | EXISTING_INLINE
ALL_APPLY_DOCS = {
    "terraform_apply_state",
    "terraform_apply_pass_role",
    "terraform_apply_apigateway",
    "terraform_apply_elbv2",
    "terraform_apply_autoscaling",
    "terraform_apply_ssm",
    "terraform_apply_ec2",
    "terraform_apply_flow_logs_delivery",
    "terraform_apply_cloudwatch_delivery",
    "terraform_apply_cloudtrail",
    "terraform_apply_cloudwatch",
    "terraform_apply_sns",
}
MANAGED_SUFFIXES = [
    "state",
    "pass_role",
    "apigateway_part_1",
    "apigateway_part_2",
    "elbv2",
    "autoscaling",
    "ssm",
    "ec2_part_1",
    "ec2_part_2",
    "ec2_part_3",
    "ec2_part_4",
    "flow_logs_delivery",
    "cloudwatch_delivery_part_1",
    "cloudwatch_delivery_part_2",
    "cloudtrail",
    "cloudwatch_part_1",
    "cloudwatch_part_2",
    "sns",
]
MANAGED_NAMES = [f"terraform_apply_managed_{suffix}" for suffix in MANAGED_SUFFIXES]


def matching_brace(text: str, opening: int) -> int:
    depth = 0
    in_string = False
    escaped = False
    line_comment = False
    block_comment = False
    i = opening
    while i < len(text):
        char = text[i]
        nxt = text[i + 1] if i + 1 < len(text) else ""
        if line_comment:
            if char == "\n":
                line_comment = False
            i += 1
            continue
        if block_comment:
            if char == "*" and nxt == "/":
                block_comment = False
                i += 2
            else:
                i += 1
            continue
        if in_string:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                in_string = False
            i += 1
            continue
        if char == '"':
            in_string = True
        elif char == "#" or (char == "/" and nxt == "/"):
            line_comment = True
            if char == "/":
                i += 1
        elif char == "/" and nxt == "*":
            block_comment = True
            i += 1
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    raise RuntimeError("Unmatched HCL block brace; refusing to edit.")


def block_spans(text: str, kind: str, names: set[str]) -> dict[str, tuple[int, int]]:
    if kind == "data":
        pattern = re.compile(r'(?m)^data\s+"aws_iam_policy_document"\s+"([^"]+)"\s*\{')
    else:
        pattern = re.compile(r'(?m)^resource\s+"aws_iam_role_policy"\s+"([^"]+)"\s*\{')

    found: dict[str, tuple[int, int]] = {}
    for match in pattern.finditer(text):
        name = match.group(1)
        if name not in names:
            continue
        opening = text.find("{", match.start(), match.end())
        closing = matching_brace(text, opening)
        end = closing + 1
        if end < len(text) and text[end] == "\r":
            end += 1
        if end < len(text) and text[end] == "\n":
            end += 1
        if name in found:
            raise RuntimeError(f"Duplicate {kind} block {name}; refusing to edit.")
        found[name] = (match.start(), end)
    return found


def state_addresses() -> set[str]:
    result = subprocess.run(
        ["terraform", "state", "list"],
        cwd=ROOT,
        text=True,
        capture_output=True,
        check=False,
    )
    if result.returncode != 0:
        raise RuntimeError(
            "terraform state list failed; no files changed.\n" + result.stderr.strip()
        )
    return {line.strip() for line in result.stdout.splitlines() if line.strip()}


def remove_spans(text: str, spans: list[tuple[int, int]]) -> str:
    for start, end in sorted(spans, reverse=True):
        text = text[:start] + text[end:]
    return text


def atomic_write(path: Path, content: str) -> None:
    mode = stat.S_IMODE(path.stat().st_mode)
    fd, temp_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="") as handle:
            handle.write(content)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(temp_name, mode)
        os.replace(temp_name, path)
    except Exception:
        try:
            os.unlink(temp_name)
        except FileNotFoundError:
            pass
        raise


def stage1() -> None:
    if not MANAGED.is_file() or not TEST.is_file():
        raise RuntimeError(
            "Copy terraform-execution-apply-managed-policies.tf and "
            "terraform-apply-managed-policy-contract.tftest.hcl into this directory first."
        )
    managed_text = MANAGED.read_text(encoding="utf-8")
    expected_resource_names = set(MANAGED_NAMES)
    policy_names = set(
        re.findall(
            r'^resource "aws_iam_policy" "([^"]+)"',
            managed_text,
            re.M,
        )
    )
    attachment_names = set(
        re.findall(
            r'^resource "aws_iam_role_policy_attachment" "([^"]+)"',
            managed_text,
            re.M,
        )
    )
    if (
        policy_names != expected_resource_names
        or attachment_names != expected_resource_names
    ):
        raise RuntimeError(
            "Managed-policy HCL must contain exactly 18 matching policy and attachment "
            "resources; no files changed."
        )

    state = state_addresses()
    present = {f"aws_iam_role_policy.{name}" for name in EXISTING_INLINE}
    absent = {f"aws_iam_role_policy.{name}" for name in FAILED_INLINE}
    if not present.issubset(state):
        raise RuntimeError(
            "Expected six successfully-created inline policies are not all in state; "
            "no files changed. Missing: " + ", ".join(sorted(present - state))
        )
    if absent & state:
        raise RuntimeError(
            "A policy previously classified as failed is present in state; "
            "no files changed. Present: " + ", ".join(sorted(absent & state))
        )

    text = SOURCE.read_text(encoding="utf-8")
    inline_spans = block_spans(text, "resource", ALL_INLINE)
    current_inline = set(inline_spans)

    if current_inline not in (ALL_INLINE, EXISTING_INLINE):
        raise RuntimeError(
            "Expected either the original 12 or the staged six apply "
            "inline-policy declarations; "
            f"found {len(current_inline)}. No files changed."
        )
    doc_spans = block_spans(text, "data", ALL_APPLY_DOCS)
    if set(doc_spans) != ALL_APPLY_DOCS:
        raise RuntimeError(
            "Expected exactly 12 original apply policy documents; "
            f"found {len(doc_spans)}. No files changed."
        )
    if current_inline == ALL_INLINE:
        updated = remove_spans(text, [inline_spans[name] for name in FAILED_INLINE])
        atomic_write(SOURCE, updated)
        print("Removed the six failed inline-policy declarations.")
    else:
        print(
            "Six failed inline-policy declarations are already absent; no source edit needed."
        )
    print("Stage 1 prepared.")
    print("Removed the six failed inline-policy declarations (absent from state).")
    print(
        "Retained the six existing inline policies until managed attachments are confirmed."
    )
    print("Added managed-policy HCL remains in its separate .tf file.")
    print("No AWS API calls or Terraform apply were performed.")


def stage2() -> None:
    state = state_addresses()
    expected_managed = {f"aws_iam_policy.{name}" for name in MANAGED_NAMES} | {
        f"aws_iam_role_policy_attachment.{name}" for name in MANAGED_NAMES
    }
    missing = expected_managed - state
    if missing:
        raise RuntimeError(
            "All 18 managed policies and 18 role attachments must be present in Terraform "
            "state before removing the remaining inline policies. No files changed. Missing: "
            + ", ".join(sorted(missing))
        )

    existing_addresses = {f"aws_iam_role_policy.{name}" for name in EXISTING_INLINE}
    if not existing_addresses.issubset(state):
        raise RuntimeError(
            "Expected six existing inline policies are not all in state; "
            "no files changed. Missing: "
            + ", ".join(sorted(existing_addresses - state))
        )

    text = SOURCE.read_text(encoding="utf-8")
    inline_spans = block_spans(text, "resource", EXISTING_INLINE)
    if set(inline_spans) != EXISTING_INLINE:
        raise RuntimeError(
            "Expected exactly six remaining apply inline-policy declarations; "
            f"found {len(inline_spans)}. No files changed."
        )
    doc_spans = block_spans(text, "data", ALL_APPLY_DOCS)
    if set(doc_spans) != ALL_APPLY_DOCS:
        raise RuntimeError(
            "Expected exactly 12 original apply policy documents; "
            f"found {len(doc_spans)}. No files changed."
        )

    updated = remove_spans(
        text,
        [inline_spans[name] for name in EXISTING_INLINE]
        + [doc_spans[name] for name in ALL_APPLY_DOCS],
    )
    atomic_write(SOURCE, updated)
    print("Stage 2 prepared.")
    print(
        "Removed the six existing inline-policy declarations and 12 legacy data documents."
    )
    print("The 18 managed policies and 18 role attachments remain configured.")
    print("Terraform will plan deletion of the six existing inline policies.")
    print("No AWS API calls or Terraform apply were performed.")


def main() -> None:
    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--stage1", action="store_true")
    group.add_argument("--stage2", action="store_true")
    args = parser.parse_args()

    if not SOURCE.is_file():
        raise RuntimeError(f"Missing {SOURCE}")
    if args.stage1:
        stage1()
    else:
        stage2()


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        raise SystemExit(f"ABORTED: {exc}")
