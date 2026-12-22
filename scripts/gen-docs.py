#!/usr/bin/env python3
"""Generate deterministic docs/CMDLETS.md from the live uush Reflection Registry.

Zero external dependencies (Python 3 stdlib only). Queries:
  - Get-Module | ConvertTo-Json
  - Get-Command -Module <ModName> | ConvertTo-Json
  - Get-Help <CmdletName> | ConvertTo-Json

Usage:
  python3 scripts/gen-docs.py [--uush PATH] [--check]
"""

from __future__ import annotations

import argparse
import difflib
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any


REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_UUSH = REPO_ROOT / "zig-out" / "bin" / "uush"
DEFAULT_OUTPUT = REPO_ROOT / "docs" / "CMDLETS.md"


def run_uush(uush_bin: Path, command: str) -> str:
    proc = subprocess.run(
        [str(uush_bin), "-c", command],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        detail = proc.stderr.strip() or proc.stdout.strip() or f"exit {proc.returncode}"
        raise RuntimeError(f"uush command failed ({command!r}): {detail}")
    return proc.stdout


def query_json(uush_bin: Path, command: str) -> list[dict[str, Any]]:
    raw = run_uush(uush_bin, command).strip()
    if not raw:
        return []
    data = json.loads(raw)
    if isinstance(data, dict):
        return [data]
    if isinstance(data, list):
        return data
    raise RuntimeError(f"Unexpected JSON payload for {command!r}: {type(data).__name__}")


def query_version(uush_bin: Path) -> str:
    proc = subprocess.run(
        [str(uush_bin), "--version"],
        capture_output=True,
        text=True,
        check=False,
    )
    text = (proc.stdout or proc.stderr).strip()
    match = re.search(r"\b(\d+\.\d+\.\d+(?:[-+.\w]*)?)\b", text)
    return f"v{match.group(1)}" if match else "v0.6.0"


def escape_table_cell(text: str) -> str:
    """Escape Markdown table delimiters and raw HTML angle brackets."""
    cleaned = " ".join(str(text).replace("\r", " ").replace("\n", " ").split())
    cleaned = cleaned.replace("&", "&amp;")
    cleaned = cleaned.replace("|", r"\|")
    cleaned = cleaned.replace("<", "&lt;")
    cleaned = cleaned.replace(">", "&gt;")
    return cleaned


def module_anchor(name: str) -> str:
    return re.sub(r"[^a-z0-9-]+", "", name.lower().replace(".", ""))


def format_aliases(raw_aliases: str) -> str:
    if not raw_aliases or raw_aliases.strip() in ("(none)", "-"):
        return "—"
    parts = [p.strip() for p in raw_aliases.split(",") if p.strip()]
    if not parts:
        return "—"
    return ", ".join(f"`{escape_table_cell(p)}`" for p in parts)


def format_parameters(raw_params: str) -> str:
    cleaned = str(raw_params or "").strip()
    if not cleaned or cleaned == "(none)":
        return "—"
    return escape_table_cell(cleaned)


def render_markdown(uush_bin: Path) -> str:
    version = query_version(uush_bin)
    modules = query_json(uush_bin, "Get-Module | ConvertTo-Json")

    module_sections: list[tuple[dict[str, Any], list[dict[str, Any]]]] = []
    total_cmdlets = 0
    total_aliases = 0

    for mod in modules:
        mod_name = str(mod["Name"])
        cmds = query_json(uush_bin, f"Get-Command -Module {mod_name} | ConvertTo-Json")
        enriched: list[dict[str, Any]] = []
        for cmd in cmds:
            cmd_name = str(cmd["Name"])
            help_items = query_json(uush_bin, f"Get-Help {cmd_name} | ConvertTo-Json")
            help_info = help_items[0] if help_items else {}
            aliases_str = str(cmd.get("Aliases") or help_info.get("Aliases") or "").strip()
            alias_list = [a.strip() for a in aliases_str.split(",") if a.strip()] if aliases_str else []
            total_aliases += len(alias_list)
            enriched.append(
                {
                    "name": cmd_name,
                    "aliases": aliases_str,
                    "parameters": str(help_info.get("Parameters") or "").strip(),
                    "output_type": str(cmd.get("OutputType") or help_info.get("OutputType") or "any").strip(),
                    "summary": str(cmd.get("Summary") or help_info.get("Summary") or "").strip(),
                    "example": str(help_info.get("Example") or "").strip(),
                }
            )
        total_cmdlets += len(enriched)
        module_sections.append((mod, enriched))

    lines: list[str] = [
        f"# uush Cmdlet Reference ({version})",
        "",
        f"**{total_cmdlets} cmdlets** across **{len(module_sections)} modules** with **{total_aliases} built-in aliases**.",
        "",
        "> Auto-generated from the live `uush` Reflection Registry (`Get-Module`, `Get-Command`, `Get-Help`) via `python3 scripts/gen-docs.py`. Do not edit by hand; run `python3 scripts/gen-docs.py --check` to verify sync.",
        "",
        "## Modules",
        "",
        "| Module | Cmdlets | Aliases |",
        "| --- | ---: | ---: |",
    ]

    for mod, cmds in module_sections:
        mod_name = str(mod["Name"])
        anchor = module_anchor(mod_name)
        alias_count = int(mod.get("AliasCount", 0))
        lines.append(f"| [{mod_name}](#{anchor}) | {len(cmds)} | {alias_count} |")

    for mod, cmds in module_sections:
        mod_name = str(mod["Name"])
        lines.extend(
            [
                "",
                f"## {mod_name}",
                "",
                "| Cmdlet | Aliases | Parameters | Output Type | Summary |",
                "| --- | --- | --- | --- | --- |",
            ]
        )

        examples: list[tuple[str, str]] = []
        for cmd in cmds:
            name_cell = f"`{escape_table_cell(cmd['name'])}`"
            aliases_cell = format_aliases(cmd["aliases"])
            params_cell = format_parameters(cmd["parameters"])
            output_cell = f"`{escape_table_cell(cmd['output_type'])}`"
            summary_cell = escape_table_cell(cmd["summary"])
            lines.append(
                f"| {name_cell} | {aliases_cell} | {params_cell} | {output_cell} | {summary_cell} |"
            )
            if cmd["example"]:
                examples.append((cmd["name"], cmd["example"]))

        if examples:
            lines.extend(
                [
                    "",
                    "<details>",
                    f"<summary>{mod_name} Examples ({len(examples)})</summary>",
                    "",
                    "```sh",
                ]
            )
            for cmd_name, example in examples:
                lines.append(f"# {cmd_name}")
                lines.append(example)
            lines.extend(
                [
                    "```",
                    "",
                    "</details>",
                ]
            )

    lines.append("")
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser(
        description="Generate docs/CMDLETS.md from the live uush Reflection Registry."
    )
    ap.add_argument(
        "--uush",
        type=Path,
        default=DEFAULT_UUSH,
        help="Path to the uush binary (default: zig-out/bin/uush relative to repo root).",
    )
    ap.add_argument(
        "--check",
        action="store_true",
        help="Verify docs/CMDLETS.md matches the generated output without writing.",
    )
    args = ap.parse_args()

    uush_bin = args.uush
    if not uush_bin.is_file():
        print(f"error: uush binary not found at {uush_bin}", file=sys.stderr)
        print("Build it first with: zig build -Doptimize=ReleaseFast", file=sys.stderr)
        return 1

    generated = render_markdown(uush_bin)

    if args.check:
        if not DEFAULT_OUTPUT.is_file():
            print(
                f"error: {DEFAULT_OUTPUT.relative_to(REPO_ROOT)} is missing. "
                "Run: python3 scripts/gen-docs.py",
                file=sys.stderr,
            )
            return 1
        existing = DEFAULT_OUTPUT.read_text(encoding="utf-8")
        if existing != generated:
            diff = list(
                difflib.unified_diff(
                    existing.splitlines(keepends=True),
                    generated.splitlines(keepends=True),
                    fromfile=str(DEFAULT_OUTPUT.relative_to(REPO_ROOT)),
                    tofile="<generated>",
                    n=2,
                )
            )
            print(
                f"error: {DEFAULT_OUTPUT.relative_to(REPO_ROOT)} is out of sync with {uush_bin}. "
                "Run: python3 scripts/gen-docs.py",
                file=sys.stderr,
            )
            sys.stderr.writelines(diff[:60])
            if len(diff) > 60:
                print(f"... ({len(diff) - 60} more diff lines omitted)", file=sys.stderr)
            return 1
        return 0

    DEFAULT_OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    DEFAULT_OUTPUT.write_text(generated, encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
