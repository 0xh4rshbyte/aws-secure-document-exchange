import io
import json
import zipfile

import pytest

from scripts import sign_lambda_release as signing

ACCOUNT = signing.ACCOUNT_ID
PROFILE = "cloudsec_lambda_test"
VERSION_ARN = (
    "arn:aws:signer:ap-south-1:117088935455:"
    "/signing-profiles/cloudsec_lambda_test/Version123"
)
RELEASE = "test-release-123"


def make_zip():
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w") as archive:
        archive.writestr("handler.py", "def handler(event, context): pass\n")
    return output.getvalue()


class FakeS3:
    def __init__(
        self,
        invalid_signed_zip=False,
        missing_upload_version=False,
        missing_signed_version=False,
        upload_version_id="unsigned-version-1",
        signed_version_id="signed-version-1",
    ):
        self.objects = {}
        self.bodies = []
        self.put_requests = []
        self.head_requests = []
        self.get_requests = []
        self.invalid_signed_zip = invalid_signed_zip
        self.missing_upload_version = missing_upload_version
        self.missing_signed_version = missing_signed_version
        self.upload_version_id = upload_version_id
        self.signed_version_id = signed_version_id

    def put_object(self, **kwargs):
        self.put_requests.append(kwargs.copy())
        self.objects[kwargs["Key"]] = kwargs["Body"]
        result = {}
        if not self.missing_upload_version:
            result["VersionId"] = self.upload_version_id
        return result

    def head_object(self, **kwargs):
        self.head_requests.append(kwargs.copy())
        result = {}
        if not self.missing_signed_version:
            result["VersionId"] = self.signed_version_id
        return result

    def get_object(self, **kwargs):
        self.get_requests.append(kwargs.copy())

        assert kwargs.get("VersionId") == self.signed_version_id, (
            "Signed object must be retrieved using its exact version ID."
        )
        assert self.head_requests, "HeadObject must precede GetObject."
        assert kwargs["Bucket"] == self.head_requests[-1]["Bucket"]
        assert kwargs["Key"] == self.head_requests[-1]["Key"]

        payload = b"not-a-zip" if self.invalid_signed_zip else make_zip()
        body = io.BytesIO(payload)
        self.bodies.append(body)
        return {"Body": body}


class FakeSigner:
    def __init__(
        self, status="Succeeded", wrong_profile=False, wrong_destination=False
    ):
        self.status = status
        self.wrong_profile = wrong_profile
        self.wrong_destination = wrong_destination
        self.jobs = 0
        self.destinations = {}
        self.sources = []

    def get_signing_profile(self, **kwargs):
        return {
            "status": "Active",
            "profileVersionArn": VERSION_ARN,
        }

    def start_signing_job(self, **kwargs):
        self.jobs += 1
        job_id = f"00000000-0000-4000-8000-{self.jobs:012d}"
        source = kwargs["source"]["s3"]
        self.sources.append(source.copy())
        destination = kwargs["destination"]["s3"]
        self.destinations[job_id] = destination
        return {"jobId": job_id}

    def describe_signing_job(self, **kwargs):
        destination = self.destinations[kwargs["jobId"]]
        return {
            "status": self.status,
            "statusReason": "simulated failure",
            "profileName": "wrong-profile" if self.wrong_profile else PROFILE,
            "profileVersion": "Version123",
            "signedObject": {
                "s3": {
                    "bucketName": (
                        "unexpected-bucket"
                        if self.wrong_destination
                        else destination["bucketName"]
                    ),
                    "key": f"{destination['prefix']}{kwargs['jobId']}.zip",
                }
            },
        }


class FakeSTS:
    def __init__(self, account=ACCOUNT):
        self.account = account

    def get_caller_identity(self):
        return {"Account": self.account}


def configure(
    monkeypatch,
    tmp_path,
    *,
    account=ACCOUNT,
    signer_status="Succeeded",
    profile_status="Active",
    profile_version=VERSION_ARN,
    wrong_job_profile=False,
    invalid_signed_zip=False,
    missing_upload_version=False,
    missing_signed_version=False,
    wrong_destination=False,
    invalid_source_zip=False,
    upload_version_id="unsigned-version-1",
    signed_version_id="signed-version-1",
):
    build = tmp_path / "build"
    build.mkdir()

    for filename, _ in signing.FUNCTIONS.values():
        (build / filename).write_bytes(make_zip())

    if invalid_source_zip:
        first_filename = next(iter(signing.FUNCTIONS.values()))[0]
        (build / first_filename).write_bytes(b"not-a-zip")

    fake_s3 = FakeS3(
        invalid_signed_zip=invalid_signed_zip,
        missing_upload_version=missing_upload_version,
        missing_signed_version=missing_signed_version,
        upload_version_id=upload_version_id,
        signed_version_id=signed_version_id,
    )
    fake_signer = FakeSigner(
        status=signer_status,
        wrong_profile=wrong_job_profile,
        wrong_destination=wrong_destination,
    )
    fake_sts = FakeSTS(account)

    original_get_profile = fake_signer.get_signing_profile

    def get_profile(**kwargs):
        result = original_get_profile(**kwargs)
        result["status"] = profile_status
        result["profileVersionArn"] = profile_version
        return result

    fake_signer.get_signing_profile = get_profile

    clients = {
        "s3": fake_s3,
        "signer": fake_signer,
        "sts": fake_sts,
    }
    client_calls = []

    def create_client(service, **kwargs):
        client_calls.append((service, kwargs.copy()))
        return clients[service]

    fake_s3.client_calls = client_calls

    monkeypatch.setattr(
        signing.boto3,
        "client",
        create_client,
    )
    monkeypatch.setattr(signing, "BUILD", build)
    monkeypatch.setattr(signing, "OUTPUT", build / "lambda-release-manifest.json")
    monkeypatch.setattr(signing.time, "sleep", lambda _: None)

    monkeypatch.setenv("SIGNING_BUCKET", "test-bucket")
    monkeypatch.setenv("SIGNING_PROFILE", PROFILE)
    monkeypatch.setenv("EXPECTED_PROFILE_VERSION_ARN", VERSION_ARN)
    monkeypatch.setenv("RELEASE_ID", RELEASE)

    return fake_s3, fake_signer, build


def test_success_creates_complete_manifest(monkeypatch, tmp_path):
    s3, signer, build = configure(monkeypatch, tmp_path)

    signing.main()

    manifest = json.loads((build / "lambda-release-manifest.json").read_text())

    assert manifest["schema_version"] == 1
    assert manifest["release_id"] == RELEASE
    assert manifest["account_id"] == ACCOUNT
    assert manifest["signing_profile_version_arn"] == VERSION_ARN
    assert set(manifest["artifacts"]) == set(signing.FUNCTIONS)
    assert signer.jobs == 5
    assert len(s3.bodies) == 5
    assert all(body.closed for body in s3.bodies)
    assert len(s3.put_requests) == 5
    assert len(s3.head_requests) == 5
    assert len(s3.get_requests) == 5
    assert len(signer.sources) == 5

    for (name, (filename, _)), upload, source in zip(
        signing.FUNCTIONS.items(),
        s3.put_requests,
        signer.sources,
        strict=True,
    ):
        assert source == {
            "bucketName": "test-bucket",
            "key": upload["Key"],
            "version": "unsigned-version-1",
        }
        assert upload["Key"] == f"unsigned/{RELEASE}/{filename}"
        assert upload["Metadata"]["function"] == name

    for head, download in zip(
        s3.head_requests,
        s3.get_requests,
        strict=True,
    ):
        assert download == {
            "Bucket": head["Bucket"],
            "Key": head["Key"],
            "VersionId": "signed-version-1",
        }

    for artifact in manifest["artifacts"].values():
        assert artifact["version_id"] == "signed-version-1"
        assert artifact["source_object_version_id"] == "unsigned-version-1"
        assert len(artifact["source_sha256"]) == 64
        assert len(artifact["signed_sha256"]) == 64
        assert artifact["signing_profile_version_arn"] == VERSION_ARN


def test_all_aws_clients_use_bounded_sdk_configuration(monkeypatch, tmp_path):
    s3, _, _ = configure(monkeypatch, tmp_path)

    signing.main()

    assert {service for service, _ in s3.client_calls} == {
        "s3",
        "signer",
        "sts",
    }

    for _, kwargs in s3.client_calls:
        assert kwargs["region_name"] == signing.REGION
        config = kwargs["config"]
        assert config.connect_timeout == 5
        assert config.read_timeout == 30
        assert config.retries == {
            "mode": "standard",
            "total_max_attempts": 3,
        }


def test_rejects_wrong_aws_account(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, account="000000000000")

    with pytest.raises(RuntimeError, match="Unexpected AWS account"):
        signing.main()


def test_rejects_inactive_signing_profile(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, profile_status="Inactive")

    with pytest.raises(RuntimeError, match="not Active"):
        signing.main()


def test_rejects_unapproved_profile_version(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, profile_version="unexpected-version")

    with pytest.raises(RuntimeError, match="does not match"):
        signing.main()


def test_rejects_missing_unsigned_version_id(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, missing_upload_version=True)

    with pytest.raises(RuntimeError, match="not versioned"):
        signing.main()


@pytest.mark.parametrize("job_status", ["Failed", "Canceled"])
def test_rejects_failed_or_cancelled_signing_job(monkeypatch, tmp_path, job_status):
    configure(monkeypatch, tmp_path, signer_status=job_status)

    with pytest.raises(RuntimeError, match="Signing failed"):
        signing.main()


def test_rejects_wrong_profile_used_by_signing_job(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, wrong_job_profile=True)

    with pytest.raises(RuntimeError, match="unexpected signing profile"):
        signing.main()


def test_rejects_missing_signed_version_id(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, missing_signed_version=True)

    with pytest.raises(RuntimeError, match="no version ID"):
        signing.main()


def test_rejects_invalid_signed_zip(monkeypatch, tmp_path):
    s3, _, _ = configure(monkeypatch, tmp_path, invalid_signed_zip=True)

    with pytest.raises(RuntimeError, match="not a valid ZIP"):
        signing.main()
    assert len(s3.bodies) == 1
    assert s3.bodies[0].closed


@pytest.mark.parametrize("version_id", ["null", " null", "null ", " version-1 "])
def test_rejects_invalid_unsigned_version_id(monkeypatch, tmp_path, version_id):
    configure(monkeypatch, tmp_path, upload_version_id=version_id)
    with pytest.raises(RuntimeError, match="not versioned"):
        signing.main()


@pytest.mark.parametrize("version_id", ["null", " null", "null ", " version-1 "])
def test_rejects_invalid_signed_version_id(monkeypatch, tmp_path, version_id):
    configure(monkeypatch, tmp_path, signed_version_id=version_id)
    with pytest.raises(RuntimeError, match="no valid version ID"):
        signing.main()


def test_rejects_invalid_release_id(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path)
    monkeypatch.setenv("RELEASE_ID", "../unsafe-release")

    with pytest.raises(SystemExit, match="Invalid release ID"):
        signing.main()


def test_rejects_signing_job_timeout(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, signer_status="InProgress")
    clock = iter((100.0, 1001.0))
    monkeypatch.setattr(signing.time, "monotonic", lambda: next(clock))

    with pytest.raises(TimeoutError, match="timed out"):
        signing.main()


def test_rejects_signing_success_received_after_deadline(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, signer_status="Succeeded")
    clock = iter((100.0, 1001.0))
    monkeypatch.setattr(signing.time, "monotonic", lambda: next(clock))

    with pytest.raises(TimeoutError, match="timed out"):
        signing.main()


def test_rejects_invalid_source_zip(monkeypatch, tmp_path):
    s3, _, _ = configure(monkeypatch, tmp_path, invalid_source_zip=True)

    with pytest.raises(RuntimeError, match="Source package is not a valid ZIP"):
        signing.main()

    assert not s3.objects


def test_rejects_unexpected_signed_destination(monkeypatch, tmp_path):
    configure(monkeypatch, tmp_path, wrong_destination=True)

    with pytest.raises(RuntimeError, match="Unexpected signed object location"):
        signing.main()


def test_rejects_missing_lambda_package(monkeypatch, tmp_path):
    _, _, build = configure(monkeypatch, tmp_path)
    first_filename = next(iter(signing.FUNCTIONS.values()))[0]
    (build / first_filename).unlink()

    with pytest.raises(FileNotFoundError):
        signing.main()


def test_preflights_missing_last_lambda_package_before_upload(monkeypatch, tmp_path):
    s3, signer, build = configure(monkeypatch, tmp_path)
    last_filename = list(signing.FUNCTIONS.values())[-1][0]
    (build / last_filename).unlink()

    with pytest.raises(FileNotFoundError):
        signing.main()

    assert s3.put_requests == []
    assert s3.objects == {}
    assert signer.jobs == 0


def test_preflights_invalid_last_lambda_package_before_upload(monkeypatch, tmp_path):
    s3, signer, build = configure(monkeypatch, tmp_path)
    last_filename = list(signing.FUNCTIONS.values())[-1][0]
    (build / last_filename).write_bytes(b"not-a-valid-zip")

    with pytest.raises(RuntimeError, match="Source package is not a valid ZIP"):
        signing.main()

    assert s3.put_requests == []
    assert s3.objects == {}
    assert signer.jobs == 0


def test_does_not_overwrite_existing_manifest_on_signing_failure(monkeypatch, tmp_path):
    _, _, build = configure(monkeypatch, tmp_path, invalid_signed_zip=True)
    manifest_path = build / "lambda-release-manifest.json"
    original_manifest = '{"existing": "manifest"}\n'
    manifest_path.write_text(original_manifest)

    with pytest.raises(RuntimeError, match="not a valid ZIP"):
        signing.main()

    assert manifest_path.read_text() == original_manifest
    assert not list(build.glob(".lambda-release-manifest.*.tmp"))
