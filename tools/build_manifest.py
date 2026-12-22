#!/usr/bin/env python3
"""Build docs/manifest.json: the file list the FWoW Research MCP worker reads.

The manifest lists every file in the repository with its size in bytes and, for
text files, its number of lines. The 23,000 item pages under
data/wow-forever-kb/ai/item/ are left out (one line per folder in "omitted");
they are served directly by the find_wow_item tool and by read_file.

Run from the repository root:
  python tools/build_manifest.py
"""

from __future__ import annotations

import datetime as dt
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "docs" / "manifest.json"
OMIT_PREFIXES = ("data/wow-forever-kb/ai/item/",)
SKIP_PREFIXES = (".git/",)
SKIP_FILES = {"docs/manifest.json"}
TEXT_EXT = {
    ".md", ".txt", ".json", ".jsonl", ".lua", ".py", ".yml", ".yaml", ".csv", ".toml",
    ".toc", ".xml", ".sql", ".js", ".ts", ".html", ".css", ".ini", ".cfg", ".sh", ".ps1",
}


def line_count(path: Path) -> int:
    data = path.read_bytes()
    if not data:
        return 0
    n = data.count(b"\n")
    if not data.endswith(b"\n"):
        n += 1
    return n


def main() -> int:
    files: list[list] = []
    omitted: dict[str, int] = {}
    total_bytes = 0
    for path in sorted(ROOT.rglob("*")):
        if not path.is_file():
            continue
        rel = path.relative_to(ROOT).as_posix()
        if rel in SKIP_FILES or rel.startswith(SKIP_PREFIXES):
            continue
        skip = next((p for p in OMIT_PREFIXES if rel.startswith(p)), None)
        if skip:
            key = skip.rstrip("/") + "/*"
            omitted[key] = omitted.get(key, 0) + 1
            continue
        size = path.stat().st_size
        total_bytes += size
        lines = line_count(path) if path.suffix.lower() in TEXT_EXT else 0
        files.append([rel, size, lines])

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "repo": "uncle-bone/FWoW-Research",
        "branch": "main",
        "file_count": len(files),
        "total_bytes": total_bytes,
        "omitted": omitted,
        "files": files,
    }
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(manifest, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"wrote {OUT.relative_to(ROOT)}: {len(files)} files, {total_bytes / 1e6:.1f} MB"
          + (f", omitted {omitted}" if omitted else ""))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
