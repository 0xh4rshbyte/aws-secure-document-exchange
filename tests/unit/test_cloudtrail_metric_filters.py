import json
import re
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

import pytest


ROOT = Path(__file__).resolve().parents[2]

LIVE_TEST_PATH = ROOT / "tests/test_cloudtrail_metric_filters.py"
WORKLOADS_LOCALS_PATH = ROOT / "terraform/environments/dev/workloads/locals.tf"

SCENARIO_KEYS = {
    "Root account usage": "root_account_usage",
    "Failed console sign-ins": "failed_console_signins",
    "Unauthorized API calls": "unauthorized_api_calls",
    "IAM policy changes": "iam_policy_changes",
    "IAM identity and credential changes": ("iam_identity_and_credential_changes"),
    "Security group changes": "security_group_changes",
    "CloudTrail tampering": "cloudtrail_tampering",
}

MAP_START = re.compile(r"^\s{2}cloudtrail_security_detections\s*=\s*\{\s*$")
MAP_ENTRY = re.compile(r"^\s{4}([a-z][a-z0-9_]*)\s*=\s*\{\s*$")
FILTER_PATTERN = re.compile(r'^\s{6}filter_pattern\s*=\s*("(?:\\.|[^"\\])*")\s*$')


def load_live_scenarios():
    spec = spec_from_file_location(
        "cloudtrail_metric_filter_live_check",
        LIVE_TEST_PATH,
    )
    if spec is None or spec.loader is None:
        raise RuntimeError("Unable to load the CloudTrail integration test.")

    module = module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.TESTS


LIVE_SCENARIOS = load_live_scenarios()


def extract_terraform_patterns(path):
    source = path.read_text(encoding="utf-8")
    lines = source.splitlines()

    starts = [number for number, line in enumerate(lines) if MAP_START.fullmatch(line)]
    assert len(starts) == 1, (
        f"{path}: expected exactly one cloudtrail_security_detections map, "
        f"found {len(starts)}"
    )

    patterns = {}
    current_key = None
    map_closed = False

    for line in lines[starts[0] + 1 :]:
        if line == "  }":
            map_closed = True
            break

        entry_match = MAP_ENTRY.fullmatch(line)
        if entry_match:
            current_key = entry_match.group(1)
            continue

        pattern_match = FILTER_PATTERN.fullmatch(line)
        if pattern_match and current_key is not None:
            assert current_key not in patterns, (
                f"{path}: duplicate filter pattern for {current_key}"
            )
            patterns[current_key] = json.loads(pattern_match.group(1))

    assert map_closed, f"{path}: detection map closing brace not found"
    assert patterns, f"{path}: no filter_pattern assignments found"

    return patterns


def test_live_scenarios_match_parent_terraform_patterns():
    assert set(LIVE_SCENARIOS) == set(SCENARIO_KEYS)

    terraform_patterns = extract_terraform_patterns(WORKLOADS_LOCALS_PATH)

    assert set(terraform_patterns) == set(SCENARIO_KEYS.values())

    for scenario_name, terraform_key in SCENARIO_KEYS.items():
        assert (
            LIVE_SCENARIOS[scenario_name]["pattern"]
            == (terraform_patterns[terraform_key])
        ), f"Pattern drift detected for {scenario_name}"


@pytest.mark.parametrize(
    "scenario_name",
    sorted(SCENARIO_KEYS),
)
def test_live_scenario_fixtures_are_well_formed(scenario_name):
    scenario = LIVE_SCENARIOS[scenario_name]

    events = scenario["events"]
    expected_matches = scenario["expected_matches"]

    assert isinstance(events, list) and events, (
        f"{scenario_name}: events must be a non-empty list"
    )
    assert all(isinstance(event, dict) for event in events), (
        f"{scenario_name}: every event must be a dictionary"
    )

    assert isinstance(expected_matches, list) and expected_matches, (
        f"{scenario_name}: expected_matches must not be empty"
    )
    assert all(type(index) is int for index in expected_matches), (
        f"{scenario_name}: match indexes must be integers"
    )
    assert len(expected_matches) == len(set(expected_matches)), (
        f"{scenario_name}: duplicate expected match indexes"
    )
    assert all(0 <= index < len(events) for index in expected_matches), (
        f"{scenario_name}: expected match index is out of range"
    )
    assert len(expected_matches) < len(events), (
        f"{scenario_name}: fixtures need both matching and non-matching events"
    )
