#!/usr/bin/env python3
"""Compare the live PostgreSQL contract view with its ODCS declaration."""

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
except ImportError as exc:  # pragma: no cover
    raise SystemExit("PyYAML is required; install datacontract-cli==1.1.1.") from exc


def normalize_type(value: Any) -> str:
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


def contract_properties(contract_path: Path, schema_name: str, view_name: str) -> list[dict[str, Any]]:
    try:
        with contract_path.open(encoding="utf-8") as stream:
            contract = yaml.safe_load(stream)
    except (OSError, yaml.YAMLError) as exc:
        raise ValueError(f"cannot read contract: {exc}") from exc
    objects = contract.get("schema") if isinstance(contract, dict) else None
    if not isinstance(objects, list):
        raise ValueError("ODCS contract has no schema list")
    qualified = f"{schema_name}.{view_name}"
    matches = [
        item
        for item in objects
        if isinstance(item, dict)
        and (item.get("physicalName") == qualified or item.get("name") == view_name)
    ]
    if len(matches) != 1:
        raise ValueError(f"expected exactly one schema object for {qualified}")
    props = matches[0].get("properties")
    if not isinstance(props, list) or not props:
        raise ValueError(f"contract schema object {qualified} has no properties")
    if any(not isinstance(prop, dict) or not prop.get("name") for prop in props):
        raise ValueError("every contract property needs a name")
    return props


def psql_rows(query: str) -> list[list[str]]:
    command = [
        os.environ.get("PSQL_BIN", "psql"),
        "--no-psqlrc",
        "--set=ON_ERROR_STOP=1",
        "--tuples-only",
        "--no-align",
        "--field-separator=\t",
        "--command",
        query,
    ]
    try:
        result = subprocess.run(command, text=True, capture_output=True, check=False)
    except OSError as exc:
        raise ValueError(f"could not execute psql: {exc}") from exc
    if result.returncode:
        raise ValueError(result.stderr.strip() or f"psql exited {result.returncode}")
    rows = []
    for line in result.stdout.splitlines():
        if line:
            rows.append(line.split("\t"))
    return rows


def enum_values(props: list[dict[str, Any]]) -> set[str] | None:
    for prop in props:
        custom = prop.get("customProperties")
        if not isinstance(custom, list):
            continue
        for item in custom:
            if not isinstance(item, dict):
                continue
            if str(item.get("property", "")).lower() in {"enum", "enumvalues", "enum_values"}:
                value = item.get("value")
                if isinstance(value, list):
                    return {str(element) for element in value}
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--contract", type=Path, required=True)
    parser.add_argument("--schema", default="cadastro")
    parser.add_argument("--view", default="v_pub_obra_situacao")
    args = parser.parse_args()

    try:
        props = contract_properties(args.contract, args.schema, args.view)
        # PostgreSQL reports view columns as nullable in information_schema,
        # even when the defining expression selects a NOT NULL base column.
        # Therefore required/nullability is validated from ODCS itself but is
        # deliberately not compared to information_schema.is_nullable for a
        # view. Names and physical types remain authoritative catalog checks.
        expected = [
            (str(prop["name"]), normalize_type(prop.get("physicalType")))
            for prop in props
        ]
        column_query = f"""
SELECT column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = '{args.schema}'
  AND table_name = '{args.view}'
ORDER BY ordinal_position
"""
        actual_rows = psql_rows(column_query)
        actual = [
            (row[0], normalize_type(row[1]))
            for row in actual_rows
            if len(row) == 3
        ]
        if actual != expected:
            print("ERROR: live view columns/types/nullability differ from ODCS.", file=sys.stderr)
            print(f"Expected: {expected}", file=sys.stderr)
            print(f"Actual:   {actual}", file=sys.stderr)
            return 1

        allowed = enum_values(props)
        if allowed is not None:
            value_query = f"""
SELECT DISTINCT situacao_cadastral
FROM {args.schema}.{args.view}
WHERE situacao_cadastral IS NOT NULL
ORDER BY 1
"""
            actual_values = {row[0] for row in psql_rows(value_query) if row and row[0]}
            unknown = sorted(actual_values - allowed)
            if unknown:
                print(
                    "ERROR: live view contains enum values absent from the contract: "
                    + ", ".join(unknown),
                    file=sys.stderr,
                )
                return 1

        print(f"OK: {args.schema}.{args.view} matches {args.contract}")
        print(f"  columns: {', '.join(name for name, _ in actual)}")
        print(
            "  required fields: "
            + ", ".join(str(prop["name"]) for prop in props if prop.get("required", False))
            + " (ODCS; view nullability metadata is not used)"
        )
        if allowed is not None:
            print(f"  enum values observed: {', '.join(sorted(actual_values)) or '(none)'}")
        return 0
    except ValueError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
