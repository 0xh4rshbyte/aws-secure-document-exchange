import json
from contextlib import redirect_stderr
from io import StringIO
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts.terraform_root_handoff import (
    HandoffError,
    build_payload,
    generate_handoff,
    load_contract,
    load_outputs,
    main,
    resolve_interface,
    write_secure_json,
)


class HandoffTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.contract = load_contract()

    def test_all_six_handoff_edges_resolve(self):
        edges = [
            ("foundation", "boundary-administration"),
            ("foundation", "iam-governance"),
            ("foundation", "workloads"),
            ("boundary-administration", "iam-governance"),
            ("oidc-administration", "iam-governance"),
            ("iam-governance", "workloads"),
        ]
        for source, target in edges:
            with self.subTest(source=source, target=target):
                self.assertTrue(resolve_interface(self.contract, source, target))

    def test_foundation_iam_prefix_mapping(self):
        mapping = resolve_interface(self.contract, "foundation", "iam-governance")
        self.assertEqual(
            mapping["foundation_ecr_repository_arn"],
            "ecr_repository_arn",
        )
        self.assertEqual(
            mapping["foundation_ecs_cluster_name"],
            "ecs_cluster_name",
        )

    def test_foundation_workloads_cloudtrail_security_alert_mappings(self):
        mapping = resolve_interface(self.contract, "foundation", "workloads")

        expected = {
            "cloudtrail_log_group_name": "cloudtrail_log_group_name",
            "security_alerts_sns_topic_arn": "security_alerts_sns_topic_arn",
        }

        for consumer_input, producer_output in expected.items():
            with self.subTest(consumer_input=consumer_input):
                self.assertEqual(mapping.get(consumer_input), producer_output)

    def test_foundation_boundary_handoff_excludes_scheduler_dlqs(self):
        mapping = resolve_interface(
            self.contract, "foundation", "boundary-administration"
        )

        scheduler_dlqs = {
            "document_cleanup_scheduler_dlq_arn",
            "document_expiry_scheduler_dlq_arn",
            "document_finalization_scheduler_dlq_arn",
            "document_version_hygiene_scheduler_dlq_arn",
            "jwks_scheduler_dlq_arn",
        }

        self.assertEqual(len(mapping), 35)
        self.assertEqual(
            mapping.get("frontend_bucket_arn"),
            "frontend_bucket_arn",
        )
        self.assertTrue(scheduler_dlqs.isdisjoint(mapping))

    def test_scheduler_dlq_foundation_outputs_preserve_other_consumers(self):
        scheduler_dlqs = {
            "document_cleanup_scheduler_dlq_arn",
            "document_expiry_scheduler_dlq_arn",
            "document_finalization_scheduler_dlq_arn",
            "document_version_hygiene_scheduler_dlq_arn",
            "jwks_scheduler_dlq_arn",
        }

        for name in scheduler_dlqs:
            with self.subTest(output=name):
                metadata = self.contract["foundation_outputs"][name]
                consumers = metadata["consumers"]

                self.assertNotIn("boundary-administration", consumers)
                self.assertIn("workloads", consumers)
                self.assertIn("iam-governance", consumers)

    def test_rejects_unsupported_edge(self):
        with self.assertRaises(HandoffError):
            resolve_interface(self.contract, "workloads", "foundation")

    def test_rejects_missing_output(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with self.assertRaises(HandoffError):
                build_payload(
                    {"example": "missing_output"},
                    {},
                    root,
                )

    def test_rejects_sensitive_output(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            with self.assertRaises(HandoffError):
                build_payload(
                    {"example": "secret"},
                    {"secret": {"value": "hidden", "sensitive": True}},
                    root,
                )

    def test_builds_payload_with_correct_variable_mapping(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = build_payload(
                {"consumer_name": "producer_name"},
                {"producer_name": {"value": "example", "sensitive": False}},
                Path(directory),
            )

            self.assertEqual(payload, {"consumer_name": "example"})

    def test_rejects_empty_or_whitespace_mapping_names(self):
        invalid_mappings = (
            {"": "producer_name"},
            {"  ": "producer_name"},
            {"consumer_name": ""},
            {"consumer_name": "  "},
        )

        with tempfile.TemporaryDirectory() as directory:
            for mapping in invalid_mappings:
                with self.subTest(mapping=mapping):
                    with self.assertRaisesRegex(HandoffError, "non-empty string names"):
                        build_payload(
                            mapping,
                            {
                                "producer_name": {
                                    "value": "example",
                                    "sensitive": False,
                                }
                            },
                            Path(directory),
                        )

    def test_rejects_malformed_output(self):
        malformed_outputs = [
            {"output": None},
            {"output": "invalid"},
            {"output": {}},
        ]

        with tempfile.TemporaryDirectory() as directory:
            for outputs in malformed_outputs:
                with self.subTest(outputs=outputs):
                    with self.assertRaises(HandoffError):
                        build_payload(
                            {"consumer_input": "output"},
                            outputs,
                            Path(directory),
                        )

    def test_rejects_null_without_explicit_null_default(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(HandoffError):
                build_payload(
                    {"consumer_input": "optional_output"},
                    {"optional_output": {"value": None, "sensitive": False}},
                    Path(directory),
                )

    def test_accepts_null_with_explicit_null_default(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "variables.tf").write_text(
                'variable "optional_input" {\n  type    = string\n  default = null\n}\n'
            )

            payload = build_payload(
                {"optional_input": "optional_output"},
                {"optional_output": {"value": None, "sensitive": False}},
                root,
            )

            self.assertEqual(payload, {"optional_input": None})

    def test_accepts_omitted_output_with_explicit_null_default(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "variables.tf").write_text(
                'variable "optional_input" {\n  type    = string\n  default = null\n}\n'
            )

            payload = build_payload(
                {"optional_input": "omitted_optional_output"},
                {},
                root,
            )

            self.assertEqual(payload, {"optional_input": None})

    def test_writes_private_json_atomically(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / ".generated" / "handoff.tfvars.json"
            write_secure_json(destination, {"example": "value"}, root)

            self.assertEqual(json.loads(destination.read_text()), {"example": "value"})
            self.assertEqual(destination.stat().st_mode & 0o777, 0o600)
            self.assertEqual(destination.parent.stat().st_mode & 0o777, 0o700)

    def test_serialization_failure_preserves_destination_and_cleans_temp(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "handoff.json"
            original = b'{"original": true}\n'
            destination.write_bytes(original)

            with self.assertRaises(TypeError):
                write_secure_json(
                    destination,
                    {"invalid": object()},
                    root,
                )

            self.assertEqual(destination.read_bytes(), original)
            self.assertEqual(list(root.glob(".handoff-*.tmp")), [])

    def test_replace_failure_preserves_destination_and_cleans_temp(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "handoff.json"
            original = b'{"original": true}\n'
            destination.write_bytes(original)

            with patch(
                "scripts.terraform_root_handoff.os.replace",
                side_effect=OSError("simulated replacement failure"),
            ):
                with self.assertRaisesRegex(OSError, "simulated replacement failure"):
                    write_secure_json(
                        destination,
                        {"updated": True},
                        root,
                    )

            self.assertEqual(destination.read_bytes(), original)
            self.assertEqual(list(root.glob(".handoff-*.tmp")), [])

    def test_directory_fsync_failure_reports_error_after_replacement(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "handoff.json"
            original = b'{"original": true}\n'
            destination.write_bytes(original)

            with patch(
                "scripts.terraform_root_handoff.os.fsync",
                side_effect=[
                    None,
                    OSError("simulated directory fsync failure"),
                ],
            ):
                with self.assertRaisesRegex(
                    OSError, "simulated directory fsync failure"
                ):
                    write_secure_json(
                        destination,
                        {"updated": True},
                        root,
                    )

            self.assertEqual(
                json.loads(destination.read_text()),
                {"updated": True},
            )
            self.assertNotEqual(destination.read_bytes(), original)
            self.assertEqual(list(root.glob(".handoff-*.tmp")), [])

    def test_rejects_path_escape(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "outside" / "handoff.json"

            with self.assertRaises(HandoffError):
                write_secure_json(destination, {"example": "value"}, root / "allowed")

            self.assertFalse(destination.exists())

    def test_rejects_symlink_destination(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "allowed"
            root.mkdir()
            outside = Path(directory) / "outside.json"
            outside.write_text('{"original": true}')
            destination = root / "handoff.json"
            destination.symlink_to(outside)

            with self.assertRaises(HandoffError):
                write_secure_json(destination, {"changed": True}, root)

            self.assertEqual(json.loads(outside.read_text()), {"original": True})

    def test_rejects_symlinked_parent_even_when_target_is_inside_root(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "allowed"
            root.mkdir()
            actual = root / "actual"
            actual.mkdir()
            (root / "linked").symlink_to(actual, target_is_directory=True)

            with self.assertRaises(HandoffError):
                write_secure_json(
                    root / "linked" / "handoff.json",
                    {"example": "value"},
                    root,
                )

            self.assertFalse((actual / "handoff.json").exists())

    def test_preserves_existing_parent_permissions(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            parent = root / "existing"
            parent.mkdir(mode=0o750)
            parent.chmod(0o750)

            write_secure_json(
                parent / "handoff.json",
                {"example": "value"},
                root,
            )

            self.assertEqual(parent.stat().st_mode & 0o777, 0o750)
            self.assertEqual(
                (parent / "handoff.json").stat().st_mode & 0o777,
                0o600,
            )

    def test_rejects_existing_directory_destination(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / "handoff"
            destination.mkdir()

            with self.assertRaises(HandoffError):
                write_secure_json(destination, {"example": "value"}, root)

    def test_rejects_non_object_contract(self):
        with tempfile.TemporaryDirectory() as directory:
            contract_path = Path(directory) / "contract.json"
            contract_path.write_text("[]")

            with self.assertRaises(HandoffError):
                load_contract(contract_path)

    def test_rejects_unexpected_contract_artifact_with_v6_diagnostic(self):
        with tempfile.TemporaryDirectory() as directory:
            contract_path = Path(directory) / "contract.json"
            contract_path.write_text(json.dumps({"artifact": "unexpected"}))

            with self.assertRaisesRegex(
                HandoffError,
                "Unexpected contract artifact; expected contract v6",
            ):
                load_contract(contract_path)

    def test_rejects_contract_with_missing_sections(self):
        with tempfile.TemporaryDirectory() as directory:
            contract_path = Path(directory) / "contract.json"
            contract_path.write_text(
                json.dumps(
                    {
                        "artifact": "terraform-restructure-interface-contract-v6",
                        "foundation_outputs": {},
                    }
                )
            )

            with self.assertRaises(HandoffError):
                load_contract(contract_path)

    def test_rejects_invalid_output_fixture_json(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Path(directory) / "outputs.json"
            fixture.write_text("{invalid json")

            with self.assertRaisesRegex(HandoffError, "Cannot read output fixture"):
                load_outputs(Path("/unused"), fixture)

    def test_rejects_non_object_output_fixture(self):
        with tempfile.TemporaryDirectory() as directory:
            fixture = Path(directory) / "outputs.json"
            fixture.write_text("[]")

            with self.assertRaisesRegex(HandoffError, "JSON object"):
                load_outputs(Path("/unused"), fixture)

    def test_handles_terraform_output_nonzero_exit(self):
        result = subprocess.CompletedProcess(
            args=["terraform", "output", "-json"],
            returncode=1,
            stdout="",
            stderr="state unavailable",
        )

        with patch(
            "scripts.terraform_root_handoff.subprocess.run",
            return_value=result,
        ) as run:
            with self.assertRaisesRegex(HandoffError, "state unavailable"):
                load_outputs(Path("/unused"))

        run.assert_called_once()
        self.assertEqual(run.call_args.kwargs["timeout"], 30)

    def test_rejects_invalid_terraform_output_json(self):
        result = subprocess.CompletedProcess(
            args=["terraform", "output", "-json"],
            returncode=0,
            stdout="{invalid json",
            stderr="",
        )

        with patch(
            "scripts.terraform_root_handoff.subprocess.run",
            return_value=result,
        ) as run:
            with self.assertRaisesRegex(HandoffError, "invalid output JSON"):
                load_outputs(Path("/unused"))

        run.assert_called_once()

    def test_handles_terraform_output_timeout(self):
        timeout = subprocess.TimeoutExpired(cmd="terraform output -json", timeout=30)

        with patch(
            "scripts.terraform_root_handoff.subprocess.run",
            side_effect=timeout,
        ) as run:
            with self.assertRaisesRegex(HandoffError, "30-second timeout"):
                load_outputs(Path("/unused"))

        run.assert_called_once()
        self.assertEqual(run.call_args.kwargs["timeout"], 30)

    def test_rejects_missing_or_invalid_sensitivity_metadata(self):
        malformed = [
            {"value": "example"},
            {"value": "example", "sensitive": "false"},
            {"value": "example", "sensitive": None},
        ]

        with tempfile.TemporaryDirectory() as directory:
            for output in malformed:
                with self.subTest(output=output):
                    with self.assertRaises(HandoffError):
                        build_payload(
                            {"consumer_input": "producer_output"},
                            {"producer_output": output},
                            Path(directory),
                        )


class ContractValidationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.contract_path = (
            Path("terraform/environments/dev")
            / "terraform-restructure-interface-contract-v6.json"
        )
        cls.original = json.loads(cls.contract_path.read_text())

    def load_mutated_contract(self, mutate):
        contract = json.loads(json.dumps(self.original))
        mutate(contract)

        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "contract.json"
            path.write_text(json.dumps(contract))
            return load_contract(path)

    def test_rejects_malformed_foundation_output_metadata(self):
        def mutate(contract):
            name = next(iter(contract["foundation_outputs"]))
            contract["foundation_outputs"][name] = "invalid"

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_missing_foundation_output_attribute(self):
        def mutate(contract):
            name = next(iter(contract["foundation_outputs"]))
            del contract["foundation_outputs"][name]["attribute"]

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_missing_consumer_inputs_section(self):
        def mutate(contract):
            del contract["consumer_inputs"]["workloads"]

        with self.assertRaisesRegex(HandoffError, "Invalid consumer_inputs sections"):
            self.load_mutated_contract(mutate)

    def test_rejects_unexpected_consumer_inputs_section(self):
        def mutate(contract):
            contract["consumer_inputs"]["unknown_root"] = {
                "example": {
                    "resource": "example",
                    "attribute": "arn",
                }
            }

        with self.assertRaisesRegex(HandoffError, "Invalid consumer_inputs sections"):
            self.load_mutated_contract(mutate)

    def test_rejects_missing_other_root_interface_section(self):
        def mutate(contract):
            del contract["other_root_interfaces"]["oidc_administration_outputs"]

        with self.assertRaisesRegex(
            HandoffError, "Invalid other_root_interfaces sections"
        ):
            self.load_mutated_contract(mutate)

    def test_rejects_unexpected_other_root_interface_section(self):
        def mutate(contract):
            contract["other_root_interfaces"]["unknown_outputs"] = {}

        with self.assertRaisesRegex(
            HandoffError, "Invalid other_root_interfaces sections"
        ):
            self.load_mutated_contract(mutate)

    def test_rejects_malformed_consumer_input_metadata(self):
        def mutate(contract):
            target = next(iter(contract["consumer_inputs"]))
            name = next(iter(contract["consumer_inputs"][target]))
            contract["consumer_inputs"][target][name] = None

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_unknown_foundation_consumer_target(self):
        def mutate(contract):
            outputs = contract["foundation_outputs"]
            name = next(
                name for name, metadata in outputs.items() if metadata.get("consumers")
            )
            outputs[name]["consumers"]["unknown-root"] = ["example_attribute"]

        with self.assertRaisesRegex(HandoffError, "Unsupported consumer target"):
            self.load_mutated_contract(mutate)

    def test_rejects_unknown_other_root_consumer_target(self):
        def mutate(contract):
            outputs = contract["other_root_interfaces"][
                "boundary_administration_outputs"
            ]
            name = next(iter(outputs))
            outputs[name]["consumers"]["unknown-root"] = ["example_attribute"]

        with self.assertRaisesRegex(HandoffError, "Unsupported consumer target"):
            self.load_mutated_contract(mutate)

    def test_rejects_boundary_output_without_consumers(self):
        def mutate(contract):
            outputs = contract["other_root_interfaces"][
                "boundary_administration_outputs"
            ]
            name = next(iter(outputs))
            del outputs[name]["consumers"]

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_invalid_boundary_consumer_attributes(self):
        def mutate(contract):
            outputs = contract["other_root_interfaces"][
                "boundary_administration_outputs"
            ]
            name = next(iter(outputs))
            target = next(iter(outputs[name]["consumers"]))
            outputs[name]["consumers"][target] = []

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_oidc_output_without_consumers(self):
        def mutate(contract):
            outputs = contract["other_root_interfaces"]["oidc_administration_outputs"]
            name = next(iter(outputs))
            del outputs[name]["consumers"]

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_allows_iam_output_without_consumers_when_not_an_input(self):
        outputs = self.original["other_root_interfaces"]["iam_governance_outputs"]
        inputs = set(
            self.original["other_root_interfaces"]["workloads_iam_governance_inputs"]
        )
        candidates = [
            name
            for name, metadata in outputs.items()
            if "consumers" not in metadata and name not in inputs
        ]

        self.assertTrue(
            candidates,
            "Expected an IAM output without consumers that is not a Workloads input.",
        )

        # The unmodified contract must remain valid with this intentional omission.
        self.load_mutated_contract(lambda contract: None)

    def test_rejects_duplicate_workloads_iam_inputs(self):
        def mutate(contract):
            inputs = contract["other_root_interfaces"][
                "workloads_iam_governance_inputs"
            ]
            inputs.append(inputs[0])

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_unknown_workloads_iam_input(self):
        def mutate(contract):
            contract["other_root_interfaces"]["workloads_iam_governance_inputs"].append(
                "nonexistent_output"
            )

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_accepts_valid_shared_root_configuration(self):
        contract = self.load_mutated_contract(lambda contract: None)
        self.assertEqual(
            set(contract["shared_root_configuration"]),
            {"cognito_domain_prefix", "api_gateway_cors_origin"},
        )

    def test_rejects_missing_shared_root_configuration(self):
        def mutate(contract):
            del contract["shared_root_configuration"]

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_unknown_or_duplicate_shared_roots(self):
        mutations = [
            lambda metadata: metadata["roots"].append("unknown-root"),
            lambda metadata: metadata["roots"].append(metadata["roots"][0]),
        ]

        for mutate_metadata in mutations:

            def mutate(contract):
                metadata = contract["shared_root_configuration"][
                    "cognito_domain_prefix"
                ]
                mutate_metadata(metadata)

            with self.subTest(mutation=mutate_metadata):
                with self.assertRaises(HandoffError):
                    self.load_mutated_contract(mutate)

    def test_rejects_invalid_shared_configuration_field_types(self):
        mutations = [
            lambda metadata: metadata.update(required="true"),
            lambda metadata: metadata.update(state_handoff=0),
            lambda metadata: metadata.update(description=" "),
            lambda metadata: metadata.update(validation=None),
            lambda metadata: metadata.update(roots="foundation,workloads"),
        ]

        for mutate_metadata in mutations:

            def mutate(contract):
                mutate_metadata(
                    contract["shared_root_configuration"]["cognito_domain_prefix"]
                )

            with self.subTest(mutation=mutate_metadata):
                with self.assertRaises(HandoffError):
                    self.load_mutated_contract(mutate)

    def test_rejects_shared_configuration_state_handoff(self):
        def mutate(contract):
            contract["shared_root_configuration"]["cognito_domain_prefix"][
                "state_handoff"
            ] = True

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_required_shared_configuration_with_default(self):
        def mutate(contract):
            contract["shared_root_configuration"]["cognito_domain_prefix"][
                "default"
            ] = "example"

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_structured_shared_configuration_default(self):
        def mutate(contract):
            metadata = contract["shared_root_configuration"]["api_gateway_cors_origin"]
            metadata["default"] = {"value": "http://localhost:5173"}

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_rejects_non_string_or_empty_shared_configuration_default(self):
        invalid_defaults = (None, False, 123, "", "  ")

        for default in invalid_defaults:

            def mutate(contract):
                metadata = contract["shared_root_configuration"][
                    "api_gateway_cors_origin"
                ]
                metadata["default"] = default

            with self.subTest(default=default):
                with self.assertRaisesRegex(HandoffError, "Invalid default value"):
                    self.load_mutated_contract(mutate)

    def test_rejects_unsupported_shared_configuration_consistency(self):
        def mutate(contract):
            contract["shared_root_configuration"]["cognito_domain_prefix"][
                "consistency"
            ] = "independent-values"

        with self.assertRaises(HandoffError):
            self.load_mutated_contract(mutate)

    def test_generate_handoff_rejects_invalid_edges_before_loading_contract(self):
        invalid_edges = (
            ("unknown-root", "boundary-administration"),
            ("foundation", "foundation"),
            ("workloads", "foundation"),
        )

        with patch("scripts.terraform_root_handoff.load_contract") as load_contract:
            for source, target in invalid_edges:
                with self.subTest(source=source, target=target):
                    with self.assertRaises(HandoffError):
                        generate_handoff(source, target)

        load_contract.assert_not_called()

    def test_generate_handoff_runs_valid_orchestration(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            source_root = root / "foundation"
            target_root = root / "boundary-administration"
            source_root.mkdir()
            target_root.mkdir()

            contract = {"contract": "fixture"}
            mapping = {"consumer_input": "producer_output"}
            outputs = {"producer_output": {"value": "example"}}
            payload = {"consumer_input": "example"}
            destination = (
                target_root
                / ".generated"
                / "foundation-to-boundary-administration.tfvars.json"
            )

            with (
                patch("scripts.terraform_root_handoff.BASE_ROOT", root),
                patch(
                    "scripts.terraform_root_handoff.load_contract",
                    return_value=contract,
                ) as load_contract,
                patch(
                    "scripts.terraform_root_handoff.resolve_interface",
                    return_value=mapping,
                ) as resolve_interface,
                patch(
                    "scripts.terraform_root_handoff.load_outputs",
                    return_value=outputs,
                ) as load_outputs,
                patch(
                    "scripts.terraform_root_handoff.build_payload",
                    return_value=payload,
                ) as build_payload,
                patch(
                    "scripts.terraform_root_handoff.write_secure_json",
                ) as write_secure_json,
            ):
                result = generate_handoff(
                    "foundation",
                    "boundary-administration",
                )

            self.assertEqual(result, destination)
            load_contract.assert_called_once()
            resolve_interface.assert_called_once_with(
                contract, "foundation", "boundary-administration"
            )
            load_outputs.assert_called_once_with(source_root, None)
            build_payload.assert_called_once_with(mapping, outputs, target_root)
            write_secure_json.assert_called_once_with(destination, payload, target_root)

    def test_generate_handoff_rejects_output_path_escape(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            target_root = root / "boundary-administration"
            target_root.mkdir()
            outside = root / "outside.tfvars.json"

            with (
                patch(
                    "scripts.terraform_root_handoff.BASE_ROOT",
                    root,
                ),
                patch(
                    "scripts.terraform_root_handoff.load_contract",
                    return_value={},
                ),
                patch(
                    "scripts.terraform_root_handoff.resolve_interface",
                    return_value={"example": "example_output"},
                ),
                patch(
                    "scripts.terraform_root_handoff.load_outputs",
                    return_value={},
                ),
                patch(
                    "scripts.terraform_root_handoff.build_payload",
                    return_value={"example": "value"},
                ),
                patch(
                    "scripts.terraform_root_handoff.write_secure_json",
                ) as writer,
            ):
                with self.assertRaisesRegex(HandoffError, "inside the consumer root"):
                    generate_handoff(
                        "foundation",
                        "boundary-administration",
                        output_path=outside,
                    )

            writer.assert_not_called()
            self.assertFalse(outside.exists())

    def test_main_handles_terraform_executable_launch_failure(self):
        stderr = StringIO()

        with (
            patch(
                "sys.argv",
                [
                    "terraform_root_handoff.py",
                    "--source",
                    "foundation",
                    "--target",
                    "boundary-administration",
                ],
            ),
            patch(
                "scripts.terraform_root_handoff.subprocess.run",
                side_effect=FileNotFoundError("terraform executable not found"),
            ) as run,
            redirect_stderr(stderr),
        ):
            result = main()

        self.assertEqual(result, 1)
        self.assertIn("HANDOFF FAILED:", stderr.getvalue())
        self.assertIn("terraform executable not found", stderr.getvalue())
        run.assert_called_once()


if __name__ == "__main__":
    unittest.main()
