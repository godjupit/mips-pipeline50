#!/usr/bin/env python
"""Static checks for Pipeline50 Vivado submissions."""

import json
import re
import sys
from pathlib import Path, PureWindowsPath


def report(label, message, color):
    text = f"[{label}] {message}"
    if sys.stdout.isatty():
        text = f"\033[{color}m{text}\033[0m"
    print(text)


def check_readmemh(source):
    # Skip strings and comments so examples in comments do not count.
    tokens = re.compile(rb'"(?:\\.|[^"\\])*"|//[^\r\n]*|/\*.*?\*/|\$readmemh\b', re.S)
    calls = [m for m in tokens.finditer(source) if m[0] == b"$readmemh"]
    if len(calls) != 1:
        raise ValueError(f"Expected exactly one $readmemh call, found {len(calls)}")
    start = calls[0].start()
    line_start = source.rfind(b"\n", 0, start) + 1
    if source[line_start:start].strip() or not re.match(
        rb'\$readmemh\s*\(\s*"code\.txt"\s*,', source[start:]
    ):
        raise ValueError('Start a new line with $readmemh("code.txt", ...) without a directory prefix')


def check(meta):
    if meta.name != "meta.json":
        raise ValueError("The configuration file must be named meta.json")
    root = meta.resolve().parent
    config = json.loads(meta.read_text(encoding="utf-8-sig"))
    if not isinstance(config, dict) or config.get("compiler") != "vivado":
        raise ValueError('Set "compiler" to "vivado" in meta.json')

    paths = {}
    for key in ("test_file", "data_path", "code_path"):
        value = config.get(key)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"Missing or invalid {key}")
        if "\\" in value or PureWindowsPath(value).anchor:
            raise ValueError(f"{key} must be a relative path using /")
        path = (root / value).resolve()
        if not path.is_relative_to(root) or not path.is_file():
            raise ValueError(f"{key} must point to a file inside the submission: {value}")
        paths[key] = path

    if paths["test_file"].suffix.lower() != ".xpr":
        raise ValueError("test_file must point to a Vivado .xpr file")
    report("OK", "Vivado configuration and file paths", 32)

    files = [p for p in root.rglob("*") if p.is_file()]
    benches = [p for p in files if p.name == "mips_tb.v"]
    if len(benches) != 1:
        raise ValueError(f"Expected exactly one mips_tb.v, found {len(benches)}")
    report("OK", benches[0].relative_to(root), 32)

    for path in files:
        if path.suffix.lower() in {".v", ".sv", ".vh"}:
            with path.open("rb") as source:
                first = source.readline().removeprefix(b"\xef\xbb\xbf")
            if not re.fullmatch(rb"\s*`timescale[ \t]+1us[ \t]*/[ \t]*1us\s*(?://.*)?\s*", first):
                raise ValueError(f"{path.relative_to(root)}: first line must be `timescale 1us/1us")
    report("OK", "Source timescales", 32)
    check_readmemh(paths["code_path"].read_bytes())
    report("OK", 'Found one $readmemh("code.txt", ...) call', 32)
    report("INFO", "Static checks passed. Verify sim_1 and the simulation top in Vivado, then run simulation.", 36)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python check.py <path/to/meta.json>")
    try:
        check(Path(sys.argv[1]))
    except (OSError, ValueError) as error:
        report("ERROR", error, 31)
        sys.exit(1)
