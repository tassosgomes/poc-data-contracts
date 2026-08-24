#!/usr/bin/env python3
"""Enforce contract compatibility and semantic-versioning policy.

``datacontract changelog`` is deliberately run first so the report produced by
the supported ODCS CLI is part of the CI log. The CLI reports structural
differences, but does not return a breaking/non-breaking decision, so this
small policy layer classifies the changes that matter to the PoC: removed or
changed fields, tightened nullability, and enum changes.
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

try:
    import yaml
except ImportError as exc:  # pragma: no cover - exercised by an environment error
    raise SystemExit(
        "PyYAML is required; install datacontract-cli==1.1.1 (or PyYAML)."
    ) from exc


SEMVER = re.compile(
    r"^(0|[1-9][0-9]*)\."
    r"(0|[1-9][0-9]*)\."
    r"(0|[1-9][0-9]*)"
    r"(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?"
    r"(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$"
)


def load_yaml(path: Path) -> dict[str, Any]:
    try:
        with path.open(encoding="utf-8") as stream:
            value = yaml.safe_load(stream)
    except (OSError, yaml.YAMLError) as exc:
        raise ValueError(f"cannot read YAML {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise ValueError(f"{path} must contain a YAML object")
    return value


def version(value: Any, label: str) -> tuple[int, int, int]:
    text = str(value or "")
    match = SEMVER.fullmatch(text)
    if not match:
        raise ValueError(f"{label} has invalid SemVer {text!r}")
    return tuple(int(part) for part in match.group(1, 2, 3))


def contract_object(contract: dict[str, Any], label: str) -> dict[str, Any]:
    objects = contract.get("schema")
    if not isinstance(objects, list) or not objects:
        raise ValueError(f"{label} has no ODCS schema object")

    matches = [
        item
        for item in objects
        if isinstance(item, dict)
        and (
            item.get("physicalName") == "cadastro.v_pub_obra_situacao"
            or item.get("name") == "v_pub_obra_situacao"
        )
    ]
    if len(matches) != 1:
        raise ValueError(
            f"{label} must contain exactly one cadastro.v_pub_obra_situacao object"
        )
    return matches[0]


def properties(contract: dict[str, Any], label: str) -> dict[str, dict[str, Any]]:
    obj = contract_object(contract, label)
    raw = obj.get("properties")
    if not isinstance(raw, list):
        raise ValueError(f"{label} contract object has no properties list")
    result: dict[str, dict[str, Any]] = {}
    for item in raw:
        if not isinstance(item, dict) or not isinstance(item.get("name"), str):
            raise ValueError(f"{label} contains a property without a name")
        name = item["name"]
        if name in result:
            raise ValueError(f"{label} contains duplicate property {name!r}")
        result[name] = item
    return result


def normal_type(value: Any) -> str:
    text = re.sub(r"\s+", " ", str(value or "").strip().lower())
    return {
        "int": "integer",
        "int4": "integer",
        "int32": "integer",
        "varchar": "character varying",
        "timestamptz": "timestamp with time zone",
        "timestampz": "timestamp with time zone",
        "decimal": "numeric",
    }.get(text, text)


def enum_values(prop: dict[str, Any]) -> frozenset[str] | None:
    """Read the PoC's enum extension and common ODCS-compatible variants."""

    custom = prop.get("customProperties")
    if isinstance(custom, list):
        for item in custom:
            if not isinstance(item, dict):
                continue
            key = str(item.get("property", "")).lower()
            value = item.get("value")
            if key in {"enumvalues", "enum_values", "enum"} and isinstance(value, list):
                return frozenset(str(element) for element in value)

    options = prop.get("logicalTypeOptions")
    if isinstance(options, dict) and isinstance(options.get("enum"), list):
        return frozenset(str(element) for element in options["enum"])

    value = prop.get("enum")
    if isinstance(value, list):
        return frozenset(str(element) for element in value)
    return None


def field_type(prop: dict[str, Any]) -> tuple[str, str]:
    return normal_type(prop.get("logicalType")), normal_type(prop.get("physicalType"))


def run_changelog(old: Path, new: Path) -> None:
    command = [os.environ.get("DATACONTRACT_BIN", "datacontract"), "changelog", str(old), str(new)]
    print("$ " + " ".join(command))
    try:
        result = subprocess.run(command, text=True, capture_output=True, check=False)
    except OSError as exc:
        raise ValueError(
            "datacontract CLI is required for compatibility checks; "
            f"could not execute {command[0]!r}: {exc}"
        ) from exc
    if result.stdout:
        print(result.stdout.rstrip())
    if result.stderr:
        print(result.stderr.rstrip(), file=sys.stderr)
    if result.returncode:
        raise ValueError(f"datacontract changelog failed with exit code {result.returncode}")


def classify(old: dict[str, Any], new: dict[str, Any]) -> tuple[list[str], list[str]]:
    old_props = properties(old, "old")
    new_props = properties(new, "new")
    breaking: list[str] = []
    compatible_additions: list[str] = []

    old_object = contract_object(old, "old")
    new_object = contract_object(new, "new")
    if normal_type(old_object.get("physicalType")) != normal_type(new_object.get("physicalType")):
        breaking.append("the published object's physical type changed")
    if old_object.get("physicalName") != new_object.get("physicalName"):
        breaking.append("the published object's physical name changed")

    for name in sorted(old_props.keys() - new_props.keys()):
        breaking.append(f"property {name!r} was removed or renamed")

    for name in sorted(new_props.keys() - old_props.keys()):
        if bool(new_props[name].get("required", False)):
            breaking.append(f"new property {name!r} is required")
        else:
            compatible_additions.append(name)

    for name in sorted(old_props.keys() & new_props.keys()):
        old_prop = old_props[name]
        new_prop = new_props[name]
        if field_type(old_prop) != field_type(new_prop):
            breaking.append(
                f"property {name!r} changed type from {field_type(old_prop)} "
                f"to {field_type(new_prop)}"
            )

        old_required = bool(old_prop.get("required", False))
        new_required = bool(new_prop.get("required", False))
        if not old_required and new_required:
            breaking.append(f"property {name!r} changed from nullable to required")

        old_enum = enum_values(old_prop)
        new_enum = enum_values(new_prop)
        if old_enum != new_enum:
            if old_enum is None:
                breaking.append(f"property {name!r} gained an enum restriction")
            elif new_enum is None:
                breaking.append(f"property {name!r} lost its published enum")
            else:
                removed = sorted(old_enum - new_enum)
                added = sorted(new_enum - old_enum)
                detail = []
                if removed:
                    detail.append("removed " + ", ".join(removed))
                if added:
                    detail.append("added " + ", ".join(added))
                breaking.append(f"property {name!r} enum changed ({'; '.join(detail)})")

    return breaking, compatible_additions


def check(old_path: Path, new_path: Path) -> int:
    old = load_yaml(old_path)
    new = load_yaml(new_path)
    old_version = version(old.get("version"), "old contract")
    new_version = version(new.get("version"), "new contract")
    if new_version < old_version:
        print(
            f"ERROR: contract version regressed from {old.get('version')} "
            f"to {new.get('version')}",
            file=sys.stderr,
        )
        return 1

    breaking, compatible_additions = classify(old, new)
    if breaking and new_version[0] <= old_version[0]:
        print("BREAKING CHANGE: published contract changed without a major bump:")
        for item in breaking:
            print(f"  - {item}")
        print(
            f"Required: version {old_version[0] + 1}.0.0 or higher and CODEOWNERS "
            "approval from the Cadastro owner.",
            file=sys.stderr,
        )
        return 1

    if compatible_additions and new_version[0] == old_version[0] and new_version[1] <= old_version[1]:
        print("ERROR: compatible schema additions require a SemVer minor bump:", file=sys.stderr)
        for item in compatible_additions:
            print(f"  - optional property {item!r} was added", file=sys.stderr)
        print(
            f"Required: version >={old_version[0]}.{old_version[1] + 1}.0 "
            "(or an intentional major bump).",
            file=sys.stderr,
        )
        return 1

    if breaking:
        print("OK: breaking changes are covered by a major version bump.")
        for item in breaking:
            print(f"  - {item}")
    elif compatible_additions:
        print("OK: compatible optional additions have a minor (or major) bump.")
        for item in compatible_additions:
            print(f"  - optional property {item!r} was added")
    else:
        print("OK: no breaking schema change detected; description/metadata changes are compatible.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old", type=Path, help="contract from the base branch")
    parser.add_argument("new", type=Path, help="contract from the pull request")
    args = parser.parse_args()
    try:
        run_changelog(args.old, args.new)
        return check(args.old, args.new)
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
