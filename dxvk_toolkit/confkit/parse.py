"""Turning a reference dxvk.conf into the option model, and reading one back."""

from __future__ import annotations

from collections.abc import Sequence
from pathlib import Path
from typing import Any

from .base import (
    COMMENT_RE,
    KEY_RE,
    SECTION_RE,
    VALID_KEY_RE,
    _clean_value,
    _default_example,
    _dxvk_value,
    _infer_type,
)
from .curate import _FORK_CONF
from .model import ConfModel, Member, OptionGroup
from .validate import (
    ValidationError,
    validate_conf_text,
    validate_model_counts,
    validate_section_name,
)

KEY_ALIASES: tuple[tuple[str, ...], ...] = (
    ("syncInterval", "presentInterval"),
    ("maxFrameRate", "maxFrameRate"),
    ("maxFrameLatency", "maxFrameLatency"),
    ("enableHDR", "hdr"),
)

# Canonical section names used by our own generated files as "# [dxvk]" style
# headings. Any other [name] header is DXVK's per-executable conditional section.
_STANDARD_SECTIONS = frozenset({"dxvk", "dxgi", "d3d9", "d3d11", "d3d8"})

ALIAS_TO_CANONICAL: dict[str, str] = {
    alias: group[0] for group in KEY_ALIASES for alias in group
}


def canonical_key(key: str) -> str:
    """Map a key (or one of its aliases) onto its canonical group key."""
    return ALIAS_TO_CANONICAL.get(key, key)


def _alias_group(key: str) -> list[str]:
    canonical = canonical_key(key)
    for group in KEY_ALIASES:
        if canonical == group[0]:
            return list(group)
    return [canonical]


class ConfigValues(dict):
    """Imported option values with per-section detail and conflict notices.

    It is a plain ``dict`` for all existing callers. When a single option was
    set to different values in different sections, ``section_values`` keeps
    every qualified ``section.key`` so :func:`build_conf` can write them back
    without folding one section into another, and ``conflicts`` lists the
    differences for callers that want to warn the user.
    """

    def __init__(self, *args: Any, **kwargs: Any) -> None:
        super().__init__(*args, **kwargs)
        self.section_values: dict[str, Any] = {}
        self.conflicts: list[str] = []


def parse_conf_text(text: str) -> tuple[dict[str, list[Member]], list[Member], list[str]]:
    """Parse the reference document into sections, an ordered list and order."""
    text = text.lstrip("\ufeff")
    validate_conf_text(text)
    sections: dict[str, list[Member]] = {}
    ordered: list[Member] = []
    section_order: list[str] = []

    pending_comments: list[str] = []
    pending_raw: list[str] = []
    last_comments: list[str] = []
    last_raw: list[str] = []

    # DXVK splits on '\n' only (a trailing '\r' from CRLF is whitespace).
    for line_no, raw in enumerate(text.split("\n"), start=1):
        line = raw.lstrip("\ufeff")
        section_match = SECTION_RE.match(line)
        if section_match:
            section = section_match.group(1).strip()
            validate_section_name(section, line=line_no)
            if section not in section_order:
                section_order.append(section)
            pending_comments, pending_raw = [], []
            last_comments, last_raw = [], []
            continue

        key_match = KEY_RE.match(line)
        # A bracketed line that is not a valid section header is malformed
        # (e.g. an empty ``[]``, ``[dxvk] # comment`` or one containing ``]``)
        # and must be rejected rather than silently ignored.
        if line.strip().startswith("["):
            raise ValidationError(
                f"line {line_no}: malformed section header {line.strip()!r}"
            )
        if key_match:
            section, key, raw_value = key_match.group(1), key_match.group(2), key_match.group(3)
            example = _clean_value(raw_value)
            kind = _infer_type(example)
            comment = " ".join(pending_comments if pending_comments else last_comments).strip()
            raw_lines = list(pending_raw if pending_raw else last_raw)
            raw_lines.append(line)
            member = Member(
                section=section,
                key=key,
                example=example or _default_example(kind),
                type=kind,
                comment=comment,
                raw_block="\n".join(raw_lines),
            )
            if section not in sections:
                sections[section] = []
                if section not in section_order:
                    section_order.append(section)
            sections[section].append(member)
            ordered.append(member)
            pending_comments, pending_raw = [], []
            continue

        comment_match = COMMENT_RE.match(line)
        if comment_match:
            pending_comments.append(comment_match.group(1).rstrip())
            pending_raw.append(line)
            # Remember the block so several commented keys in a row can share
            # the documentation that precedes them.
            last_comments = list(pending_comments)
            last_raw = list(pending_raw)
            continue

        if line.strip() == "":
            # Blank lines keep the pending comment block alive on purpose.
            continue

    validate_model_counts(len(section_order), len(ordered))
    return sections, ordered, section_order


def consolidate(ordered: Sequence[Member]) -> list[OptionGroup]:
    """Collapse aliases and repeated keys into one control per option (O(n)).

    Members are indexed once by canonical key and visited in document order,
    so duplicate ``section.key`` lines cannot produce duplicate groups or
    duplicate config lines.
    """
    by_key: dict[str, list[tuple[int, Member]]] = {}
    for index, member in enumerate(ordered):
        by_key.setdefault(canonical_key(member.key), []).append((index, member))

    groups: list[OptionGroup] = []
    used: set[int] = set()
    for index, member in enumerate(ordered):
        if index in used:
            continue
        canonical = canonical_key(member.key)
        members: list[Member] = []
        seen_qualified: set[str] = set()
        kind = member.type
        example = member.example
        comment = member.comment
        for position, other in by_key[canonical]:
            if position in used:
                continue
            used.add(position)
            if other.qualified in seen_qualified:
                continue
            seen_qualified.add(other.qualified)
            members.append(other)
            if kind != other.type:
                if {kind, other.type} == {"boolean", "number"}:
                    kind = "number"
                else:
                    kind = "string"
            if not example and other.example:
                example = other.example
            if not comment and other.comment:
                comment = other.comment
        groups.append(
            OptionGroup(
                key=canonical,
                members=members or [member],
                type=kind,
                example=example or _default_example(kind),
                comment=comment,
            )
        )
    return groups


def _fork_groups(existing: list[OptionGroup]) -> list[OptionGroup]:
    """Option groups that only the GPLAsync fork provides."""
    known = {group.key for group in existing}
    parsed = consolidate(parse_conf_text(_FORK_CONF)[1])
    return [group for group in parsed if group.key not in known]


def build_model(text: str, *, source: str = "", path: Path | None = None) -> ConfModel:
    sections, ordered, section_order = parse_conf_text(text)
    groups = consolidate(ordered)
    groups.extend(_fork_groups(groups))
    return ConfModel(
        source=source,
        source_path=path,
        sections=sections,
        ordered=ordered,
        section_order=section_order,
        groups=groups,
    )


def _known_aliases(model: ConfModel) -> dict[str, str]:
    """Map every known key and alias onto its canonical group key."""
    aliases: dict[str, str] = {}
    for group in model.groups:
        canonical = canonical_key(group.key)
        aliases[canonical] = canonical
        for alias in _alias_group(canonical):
            aliases[alias] = canonical
        for member in group.members:
            aliases.setdefault(member.key, canonical)
    return aliases


def parse_config_values(
    text: str, model: ConfModel, *, exe_name: str | None = None
) -> tuple[ConfigValues, list[str]]:
    """Read an existing dxvk.conf and return the options it actually sets.

    Commented lines are skipped; values follow DXVK's parseUserConfigLine
    rules (quotes toggle and are stripped, unquoted whitespace ends the value,
    backslashes are literal). Explicit ``False`` booleans are preserved so
    default-true options can be turned off.

    ``[exeName]`` headers are DXVK's per-application conditional sections:
    unless ``exe_name`` matches, their lines are not imported. Known section
    headers such as ``[dxvk]`` remain global. Per-section differences are kept
    in ``values.section_values`` and noted in ``values.conflicts``.
    """
    text = text.lstrip("\ufeff")
    validate_conf_text(text)
    alias_map = _known_aliases(model)
    known = {canonical_key(group.key): group for group in model.groups}
    group_sections = {
        canonical_key(group.key): {member.section for member in group.members}
        for group in model.groups
    }
    known_sections = _STANDARD_SECTIONS | set(model.sections)
    values = ConfigValues()
    section_values: dict[str, Any] = {}
    seen_qualified: set[str] = set()
    unknown: list[str] = []
    section_count = 0
    option_count = 0
    active = True

    for line_no, raw in enumerate(text.split("\n"), start=1):
        line = raw.lstrip("\ufeff")
        stripped = line.strip()
        if not stripped or stripped[0] in "#;":
            continue
        if stripped[0] == "[":
            match = SECTION_RE.match(line)
            if not match:
                raise ValidationError(
                    f"line {line_no}: malformed section header {stripped!r}"
                )
            header = match.group(1).strip()
            validate_section_name(header, line=line_no)
            section_count += 1
            active = header in known_sections or (
                exe_name is not None and header == exe_name
            )
            continue
        if not active:
            continue

        eq = stripped.find("=")
        if eq < 0:
            continue
        # DXVK reads only [A-Za-z0-9_.] for the key, then requires '='.
        key_part = stripped[:eq].strip()
        if not VALID_KEY_RE.match(key_part):
            continue
        section, dot, key = key_part.partition(".")
        if not dot or not section or not key:
            continue
        option_count += 1

        canonical = alias_map.get(key)
        if canonical is None or section not in group_sections[canonical]:
            unknown.append(key_part)
            continue

        group = known[canonical]
        value = _dxvk_value(stripped[eq + 1:])
        if group.type == "boolean":
            lowered = value.lower()
            if lowered == "true":
                parsed: Any = True
            elif lowered == "false":
                parsed = False
            else:
                continue
        else:
            if value == "":
                continue
            parsed = value

        qualified = f"{section}.{key}"
        if qualified not in seen_qualified:
            seen_qualified.add(qualified)
            section_values[qualified] = parsed
        if canonical not in values:
            values[canonical] = parsed
        elif values[canonical] != parsed:
            values.conflicts.append(
                f"{canonical}: conflicting values across sections "
                f"({values[canonical]!r} vs {parsed!r} in {qualified})"
            )

    validate_model_counts(section_count, option_count)
    values.section_values = section_values
    return values, unknown
