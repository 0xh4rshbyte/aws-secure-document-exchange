import logging

from app.core.logging import JSONFormatter, configure_logging


def test_configure_logging_preserves_root_logger():
    root_logger = logging.getLogger()
    application_logger = logging.getLogger("app")

    original_root_handlers = root_logger.handlers[:]
    original_root_level = root_logger.level
    original_app_handlers = application_logger.handlers[:]
    original_app_level = application_logger.level
    original_app_propagate = application_logger.propagate

    sentinel_handler = logging.NullHandler()

    try:
        root_logger.handlers = [sentinel_handler]
        root_logger.setLevel(logging.WARNING)

        configure_logging("DEBUG")

        assert root_logger.handlers == [sentinel_handler]
        assert root_logger.level == logging.WARNING
        assert application_logger.level == logging.DEBUG
        assert application_logger.propagate is False
        assert any(
            getattr(handler, "_cloudsec_json_handler", False)
            for handler in application_logger.handlers
        )
    finally:
        root_logger.handlers = original_root_handlers
        root_logger.setLevel(original_root_level)
        application_logger.handlers = original_app_handlers
        application_logger.setLevel(original_app_level)
        application_logger.propagate = original_app_propagate


def test_configure_logging_is_idempotent():
    application_logger = logging.getLogger("app")

    original_handlers = application_logger.handlers[:]
    original_level = application_logger.level
    original_propagate = application_logger.propagate

    try:
        configure_logging("INFO")
        configure_logging("DEBUG")

        json_handlers = [
            handler
            for handler in application_logger.handlers
            if getattr(handler, "_cloudsec_json_handler", False)
        ]

        assert len(json_handlers) == 1
        assert isinstance(json_handlers[0].formatter, JSONFormatter)
        assert application_logger.level == logging.DEBUG
    finally:
        application_logger.handlers = original_handlers
        application_logger.setLevel(original_level)
        application_logger.propagate = original_propagate
