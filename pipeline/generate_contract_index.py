#!/usr/bin/env python3
"""Generate the small static contract catalog used by GitHub Pages."""

from __future__ import annotations

import argparse
import html
from pathlib import Path
from typing import Any

import yaml


def read_contract(path: Path) -> dict[str, Any]:
    with path.open(encoding="utf-8") as stream:
        value = yaml.safe_load(stream)
    if not isinstance(value, dict):
        raise ValueError(f"{path} is not a YAML object")
    return value


def owner(contract: dict[str, Any]) -> str:
    team = contract.get("team")
    if isinstance(team, dict) and team.get("name"):
        return str(team["name"])
    if isinstance(team, list) and team:
        return ", ".join(
            str(member.get("username", ""))
            for member in team
            if isinstance(member, dict)
        )
    return "(owner not declared)"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("contracts", nargs="+", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    entries = []
    for path in sorted(args.contracts):
        contract = read_contract(path)
        html_name = path.name.removesuffix(".odcs.yaml").removesuffix(".yaml") + ".html"
        entries.append(
            {
                "name": contract.get("name", path.stem),
                "domain": contract.get("domain", "(domain not declared)"),
                "version": contract.get("version", "(version not declared)"),
                "owner": owner(contract),
                "href": html_name,
            }
        )

    rows = []
    for entry in entries:
        rows.append(
            "      <tr>"
            f"<td><a href=\"{html.escape(str(entry['href']), quote=True)}\">{html.escape(str(entry['name']))}</a></td>"
            f"<td>{html.escape(str(entry['domain']))}</td>"
            f"<td>{html.escape(str(entry['owner']))}</td>"
            f"<td>{html.escape(str(entry['version']))}</td>"
            "</tr>"
        )

    document = """<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Data contracts</title>
    <style>
      body { font: 16px system-ui, sans-serif; margin: 2rem auto; max-width: 64rem; padding: 0 1rem; }
      table { border-collapse: collapse; width: 100%; }
      th, td { border-bottom: 1px solid #ddd; padding: .6rem; text-align: left; }
      th { background: #f4f4f4; }
    </style>
  </head>
  <body>
    <h1>Data contracts</h1>
    <p>Generated from the contracts stored with their producer domains.</p>
    <table>
      <thead><tr><th>Name</th><th>Domain</th><th>Owner</th><th>Version</th></tr></thead>
      <tbody>
""" + "\n".join(rows) + """
      </tbody>
    </table>
  </body>
</html>
"""
    (args.output / "index.html").write_text(document, encoding="utf-8")
    print(f"Wrote {args.output / 'index.html'} ({len(entries)} contract(s)).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
