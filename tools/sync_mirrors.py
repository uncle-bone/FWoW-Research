#!/usr/bin/env python3
"""Mirror every repo listed in tools/mirror_repos.json with tools/sync_small_repo.py.

Usage: python tools/sync_mirrors.py [--config tools/mirror_repos.json]
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default="tools/mirror_repos.json")
    args = ap.parse_args()
    repos = json.loads(Path(args.config).read_text(encoding="utf-8")).get("repos", [])
    failed = []
    for entry in repos:
        cmd = [sys.executable, "tools/sync_small_repo.py", "--repo", entry["repo"], "--branch", entry.get("branch", "main"), "--dest", entry["dest"]]
        print(f"== {entry['repo']} -> {entry['dest']}", flush=True)
        rc = subprocess.call(cmd)
        if rc != 0:
            failed.append(entry["repo"])
    if failed:
        print("failed repos: " + ", ".join(failed), flush=True)
        return 1
    print(f"synced {len(repos)} repos", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
