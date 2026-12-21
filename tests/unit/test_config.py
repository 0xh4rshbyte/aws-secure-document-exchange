import pytest

from app.core.config import Settings


def valid_cognito_settings(**overrides) -> Settings:
    values = {
        "cognito_region": "ap-south-1",
        "cognito_user_pool_id": "ap-south-1_AbCdEf123",
        "cognito_api_client_id": "testclient123",
    }
    values.update(overrides)

    return Settings(**values, _env_file=None)


def test_valid_cognito_configuration():
    settings = valid_cognito_settings()

    settings.validate_cognito_configuration()

    assert settings.cognito_issuer == (
        "https://cognito-idp.ap-south-1.amazonaws.com/ap-south-1_AbCdEf123"
    )


def test_missing_cognito_configuration_is_rejected():
    settings = Settings(_env_file=None)

    with pytest.raises(ValueError, match="incomplete"):
        settings.validate_cognito_configuration()


def test_invalid_cognito_region_is_rejected():
    settings = valid_cognito_settings(cognito_region="invalid-region")

    with pytest.raises(ValueError, match="region is invalid"):
        settings.validate_cognito_configuration()


def test_user_pool_region_mismatch_is_rejected():
    settings = valid_cognito_settings(
        cognito_region="ap-south-1",
        cognito_user_pool_id="us-east-1_AbCdEf123",
    )

    with pytest.raises(ValueError, match="user pool ID is invalid"):
        settings.validate_cognito_configuration()


def test_invalid_user_pool_suffix_is_rejected():
    settings = valid_cognito_settings(
        cognito_user_pool_id="ap-south-1_invalid_suffix!",
    )

    with pytest.raises(ValueError, match="user pool ID is invalid"):
        settings.validate_cognito_configuration()


def test_invalid_client_id_is_rejected():
    settings = valid_cognito_settings(
        cognito_api_client_id="invalid-client-id!",
    )

    with pytest.raises(ValueError, match="app client ID is invalid"):
        settings.validate_cognito_configuration()


def test_oversized_client_id_is_rejected():
    settings = valid_cognito_settings(
        cognito_api_client_id="a" * 129,
    )

    with pytest.raises(ValueError, match="app client ID is invalid"):
        settings.validate_cognito_configuration()


def test_environment_defaults_to_production():
    settings = Settings(_env_file=None)

    assert settings.environment == "production"


def test_development_allows_missing_cognito_configuration():
    settings = Settings(environment="development", _env_file=None)

    assert settings.environment == "development"
    assert settings.cognito_region is None


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("development", "development"),
        ("test", "test"),
        ("production", "production"),
        (" Production ", "production"),
        ("DEVELOPMENT", "development"),
    ],
)
def test_environment_is_normalized(value, expected):
    settings = Settings(environment=value, _env_file=None)

    assert settings.environment == expected


@pytest.mark.parametrize(
    "value",
    [
        "prod",
        "staging",
        "production-debug",
        "",
        " ",
    ],
)
def test_unknown_environment_is_rejected(value):
    with pytest.raises(ValueError, match="Environment must be"):
        Settings(environment=value, _env_file=None)


def test_non_string_environment_is_rejected():
    with pytest.raises(ValueError, match="Environment must be a string"):
        Settings(environment=None, _env_file=None)


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("DEBUG", "DEBUG"),
        (" info ", "INFO"),
        ("WARNING", "WARNING"),
        ("ERROR", "ERROR"),
        ("CRITICAL", "CRITICAL"),
    ],
)
def test_log_level_is_normalized(value, expected):
    settings = Settings(log_level=value, _env_file=None)

    assert settings.log_level == expected


@pytest.mark.parametrize("value", ["", "INFOO", "WARN", "TRACE", "INFO;DEBUG", None])
def test_invalid_log_level_is_rejected(value):
    with pytest.raises(ValueError, match="Log level"):
        Settings(log_level=value, _env_file=None)


@pytest.mark.parametrize("value", ["", "/api", "/v1/api", "/backend-api"])
def test_stage_prefix_accepts_normalized_paths(value):
    settings = Settings(api_gateway_stage_prefix=value, _env_file=None)

    assert settings.api_gateway_stage_prefix == value


@pytest.mark.parametrize(
    "value",
    [
        "api",
        "/api/",
        "//api",
        "/api//v1",
        "/api?x=1",
        "/api#fragment",
        "/café",
        "/api path",
        "/../admin",
        None,
    ],
)
def test_invalid_stage_prefix_is_rejected(value):
    with pytest.raises(ValueError, match="stage prefix"):
        Settings(api_gateway_stage_prefix=value, _env_file=None)


@pytest.mark.parametrize(
    "value",
    [
        ["http://localhost:5173"],
        ["https://example.cloudfront.net"],
        ["https://app.example.com"],
        ["https://example.com:8443"],
        ["http://127.0.0.1:3000"],
    ],
)
def test_valid_cors_origins_are_accepted(value):
    settings = Settings(cors_allowed_origins=value, _env_file=None)

    assert settings.cors_allowed_origins == value


@pytest.mark.parametrize(
    "value",
    [
        ["*"],
        ["https://example.com/"],
        ["https://example.com/path"],
        ["https://user:password@example.com"],
        ["ftp://example.com"],
        ["https://example.com?query=1"],
        ["https://example.com#fragment"],
        ["https://example.com:invalid"],
        [" https://example.com"],
    ],
)
def test_invalid_cors_origins_are_rejected(value):
    with pytest.raises(ValueError, match="CORS"):
        Settings(cors_allowed_origins=value, _env_file=None)
