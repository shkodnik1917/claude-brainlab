# Adapted from Claude Scholar (MIT), copyright (c) 2026 Gaorui Zhang.
"""Runnable examples of error-handling patterns using only the standard library."""

import logging
from functools import wraps
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)


def read_file(filepath: str) -> Optional[str]:
    """Handle expected file errors and return None when a read fails."""
    try:
        with open(filepath, encoding="utf-8") as file:
            return file.read()
    except FileNotFoundError:
        logger.error("File not found: %s", filepath)
    except PermissionError:
        logger.error("Permission denied: %s", filepath)
    except UnicodeDecodeError:
        logger.error("File is not UTF-8: %s", filepath)
    return None


def retry_operation(max_attempts: int = 3):
    """Retry a transient connection failure up to max_attempts times."""
    if max_attempts < 1:
        raise ValueError("max_attempts must be at least one")

    def decorator(func):
        @wraps(func)
        def wrapper(*args, **kwargs):
            for attempt in range(1, max_attempts + 1):
                try:
                    return func(*args, **kwargs)
                except (ConnectionError, TimeoutError):
                    if attempt == max_attempts:
                        raise
                    logger.warning("Attempt %d failed. Retrying.", attempt)
        return wrapper
    return decorator


@retry_operation(max_attempts=3)
def unstable_api_call() -> Dict[str, Any]:
    """Simulate a flaky API without making a network request."""
    import random

    if random.random() < 0.7:
        raise ConnectionError("Simulated API outage")
    return {"status": "success", "data": "result"}


class DatabaseConnection:
    """Release a simulated resource on both normal and exceptional exit."""

    def __init__(self, connection_string: str):
        self.connection_string = connection_string
        self.connection = None

    def __enter__(self):
        self.connection = f"Connection to {self.connection_string}"
        return self.connection

    def __exit__(self, exc_type, exc_val, exc_tb):
        self.connection = None
        return False


def validate_and_process(data: Dict[str, Any]) -> Any:
    """Add context to a validation failure while preserving its cause."""
    try:
        if "value" not in data:
            raise ValueError("The value field is required")
        value = data["value"]
        if not isinstance(value, (int, float)):
            raise TypeError("The value field must be numeric")
        return value * 2
    except (ValueError, TypeError) as error:
        raise RuntimeError("Could not process input data") from error


class Result:
    """Represent either a computed value or an expected failure."""

    def __init__(self, success: bool, value: Any = None, error: Optional[str] = None):
        self.success = success
        self.value = value
        self.error = error

    @classmethod
    def ok(cls, value: Any) -> "Result":
        return cls(success=True, value=value)

    @classmethod
    def err(cls, error: str) -> "Result":
        return cls(success=False, error=error)

    def is_ok(self) -> bool:
        return self.success

    def is_err(self) -> bool:
        return not self.success

    def unwrap(self) -> Any:
        if not self.success:
            raise ValueError(self.error)
        return self.value

    def unwrap_or(self, default: Any) -> Any:
        return self.value if self.success else default


def safe_divide_result(a: float, b: float) -> Result:
    """Return a Result for division, including expected arithmetic errors."""
    try:
        return Result.ok(a / b)
    except ZeroDivisionError:
        return Result.err("Cannot divide by zero")
    except TypeError as error:
        return Result.err(str(error))


class ValidationError(Exception):
    """Report all validation errors together."""

    def __init__(self, errors: List[str]):
        self.errors = errors
        super().__init__("\n".join(errors))


def validate_user(data: Dict[str, Any]) -> None:
    """Collect name, age, and optional email errors before raising."""
    errors = []

    if "name" not in data:
        errors.append("Name is required")
    elif not isinstance(data["name"], str):
        errors.append("Name must be a string")
    elif len(data["name"]) < 2:
        errors.append("Name must contain at least two characters")

    if "age" not in data:
        errors.append("Age is required")
    elif type(data["age"]) is not int:
        errors.append("Age must be an integer")
    elif not 0 <= data["age"] <= 150:
        errors.append("Age must be between 0 and 150")

    if "email" in data:
        email = data["email"]
        if not isinstance(email, str) or "@" not in email:
            errors.append("Email must be a string containing @")

    if errors:
        raise ValidationError(errors)


def get_config(config: Dict[str, Any], key: str, default: Any = None) -> Any:
    """Look up a dotted configuration key and fall back when it is absent."""
    value = config
    for part in key.split("."):
        if not isinstance(value, dict) or part not in value:
            return default
        value = value[part]
    return value


def get_user_preferences(user_id: int) -> Dict[str, Any]:
    """Try the cache, then the database, then local defaults."""
    try:
        return _get_from_cache(user_id)
    except ConnectionError as error:
        logger.warning("Cache unavailable: %s", error)

    try:
        return _get_from_database(user_id)
    except ConnectionError as error:
        logger.warning("Database unavailable: %s", error)

    return _get_default_preferences()


def _get_from_cache(user_id: int) -> Dict[str, Any]:
    raise ConnectionError("Simulated cache outage")


def _get_from_database(user_id: int) -> Dict[str, Any]:
    raise ConnectionError("Simulated database outage")


def _get_default_preferences() -> Dict[str, Any]:
    return {"theme": "light", "language": "zh-CN", "notifications": True}


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)

    success = safe_divide_result(10, 2)
    print(f"10 / 2 = {success.unwrap()}")

    failure = safe_divide_result(10, 0)
    print(f"10 / 0 = {failure.unwrap_or('N/A')} ({failure.error})")

    preferences = get_user_preferences(123)
    print(f"Using default preferences: {preferences}")

    with DatabaseConnection("localhost:5432") as connection:
        print(connection)
