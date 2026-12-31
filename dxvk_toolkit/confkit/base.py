"""Small parsing helpers shared by the rest of the package."""

from __future__ import annotations

import re
from typing import Any

# U+FEFF is not Unicode whitespace, so an UTF-8 BOM must be accepted
# explicitly by every anchor that matches leading whitespace.
SECTION_RE = re.compile(r"^[\s\ufeff]*\[([^\]]+)\][\s\ufeff]*$")


KEY_RE = re.compile(
    r"^[\s\ufeff]*#?[\s\ufeff]*([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)[\s\ufeff]*=[\s\ufeff]*(.*)$"
)


COMMENT_RE = re.compile(r"^[\s\ufeff]*[#;]\s?(.*)$")


BOOLEAN_RE = re.compile(r"^(true|false)$", re.IGNORECASE)


INTEGER_RE = re.compile(r"^-?\d+$")


NUMBER_RE = re.compile(r"^-?\d+(?:\.\d+)?$")


# DXVK's isWhitespace()/isValidKeyChar() in util/config/config.cpp
DXVK_WHITESPACE = frozenset(" \t\r")
VALID_KEY_RE = re.compile(r"^[A-Za-z0-9_.]+$")


def _dxvk_value(raw: str) -> str:
    """Extract a value using DXVK's parseUserConfigLine rules.

    Every ``"`` toggles the string state and is stripped; outside a string the
    first whitespace character ends the value. Backslashes are never escapes.
    """
    # DXVK skips whitespace right after '=' before reading the value.
    raw = raw.lstrip(" \t\r")
    inside_string = False
    chars: list[str] = []
    for char in raw:
        if char == '"':
            inside_string = not inside_string
            continue
        if not inside_string and char in DXVK_WHITESPACE:
            break
        chars.append(char)
    return "".join(chars)


def _clean_value(raw: str) -> str:
    """Drop a trailing inline comment and surrounding whitespace.

    A ``#`` inside a quoted example (e.g. ``"RTX #1"``) is part of the value,
    not a comment.
    """
    inside_string = False
    for index, char in enumerate(raw):
        if char == '"':
            inside_string = not inside_string
        elif char == "#" and not inside_string:
            return raw[:index].strip()
    return raw.strip()


def _infer_type(example: str) -> str:
    if BOOLEAN_RE.match(example or ""):
        return "boolean"
    if NUMBER_RE.match(example or ""):
        return "number"
    return "string"


def _default_example(kind: str) -> str:
    if kind == "boolean":
        return "True"
    if kind == "number":
        return "0"
    return '""'


def _pretty_label(key: str) -> str:
    """dxvk.enableGraphicsPipelineLibrary -> Enable Graphics Pipeline Library."""
    spaced = re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", key)
    spaced = spaced.replace("_", " ")
    words = []
    for word in spaced.split():
        if word.isupper() and len(word) > 1:
            words.append(word)
        else:
            words.append(word[:1].upper() + word[1:].lower() if word else word)
    return " ".join(words)


def _has_value(value: Any) -> bool:
    if isinstance(value, bool):
        return value
    if value is None:
        return False
    if isinstance(value, str):
        return value.strip() != ""
    return True


_LABELS: dict[str, str] | None = None
