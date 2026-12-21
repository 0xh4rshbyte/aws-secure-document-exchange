import json
import logging
from contextvars import ContextVar
from datetime import UTC, datetime

request_id_context: ContextVar[str] = ContextVar(
    "request_id",
    default="-",
)


class JSONFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        log_entry = {
            "timestamp": datetime.now(UTC).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
            "request_id": request_id_context.get(),
        }

        for field in (
            "method",
            "path",
            "status_code",
            "duration_ms",
            "event",
        ):
            value = getattr(record, field, None)
            if value is not None:
                log_entry[field] = value

        if record.exc_info:
            log_entry["exception"] = self.formatException(record.exc_info)

        return json.dumps(log_entry)


def configure_logging(log_level: str = "INFO") -> None:
    application_logger = logging.getLogger("app")

    handler = next(
        (
            existing_handler
            for existing_handler in application_logger.handlers
            if getattr(existing_handler, "_cloudsec_json_handler", False)
        ),
        None,
    )

    if handler is None:
        handler = logging.StreamHandler()
        handler._cloudsec_json_handler = True
        application_logger.addHandler(handler)

    handler.setFormatter(JSONFormatter())
    application_logger.setLevel(log_level.upper())
    application_logger.propagate = False
