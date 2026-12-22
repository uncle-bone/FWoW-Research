#!/usr/bin/env python3
"""Mirror one small public GitHub repository into a folder of this repo.

Downloads the branch tarball from codeload.github.com (no git needed), writes the
files into --dest, removes files that no longer exist upstream, and records the
upstream commit, dates and per-file SHA-256 in <dest>/_sync.json. Files whose
content did not change are not rewritten (and _sync.json keeps its
last_changed_utc), so a daily run with no upstream change makes no commit.

Usage:
  python tools/sync_small_repo.py --repo thunder426/ForeverLevelingBiS-API --dest data/forever-leveling-bis-api
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import io
import json
import shutil
import tarfile
import time
import urllib.error
import urllib.request
from pathlib import Path

MAX_FILE_BYTES = 20 * 1024 * 1024
USER_AGENT = "FWoW-Research-mirror/1.0 (+https://github.com/uncle-bone/FWoW-Research)"


def now_utc() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def http_get(url: str, retries: int = 3, timeout: int = 180) -> bytes:
    last = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT, "Accept": "*/*"})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            last = exc
            if exc.code == 404:
                break
            if exc.code in (403, 429):
                wait = 30 * (attempt + 1)
                print(f"  {url}: HTTP {exc.code}, waiting {wait}s", flush=True)
                time.sleep(wait)
                continue
        except Exception as exc:  # noqa: BLE001
            last = exc
        time.sleep(3 * (attempt + 1))
    raise RuntimeError(f"download failed: {url}: {last}")


def upstream_commit(repo: str, branch: str) -> dict:
    """Latest commit on the branch, from the public GitHub API. Empty dict if unavailable."""
    try:
        raw = http_get(f"https://api.github.com/repos/{repo}/commits/{branch}?per_page=1", retries=1, timeout=30)
        data = json.loads(raw.decode("utf-8"))
        return {
            "sha": data.get("sha"),
            "date": ((data.get("commit") or {}).get("committer") or {}).get("date"),
            "message": ((data.get("commit") or {}).get("message") or "").splitlines()[0] if data.get("commit") else None,
        }
    except Exception as exc:  # noqa: BLE001 - optional metadata
        print(f"  note: could not read the upstream commit ({exc})", flush=True)
        return {}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo", required=True, help="owner/name, for example thunder426/ForeverLevelingBiS-API")
    ap.add_argument("--branch", default="main")
    ap.add_argument("--dest", required=True, help="destination folder in this repo")
    ap.add_argument("--keep", action="append", default=[], help="extra file names in dest that must not be deleted")
    args = ap.parse_args()

    dest = Path(args.dest)
    manifest_path = dest / "_sync.json"
    old_manifest: dict = {}
    if manifest_path.exists():
        old_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    keep = {"_sync.json"} | set(args.keep)

    url = f"https://codeload.github.com/{args.repo}/tar.gz/refs/heads/{args.branch}"
    print(f"downloading {url}", flush=True)
    blob = http_get(url, timeout=300)
    files: dict[str, bytes] = {}
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as tar:
        root = None
        for member in tar.getmembers():
            if not member.isfile():
                continue
            parts = member.name.split("/", 1)
            if root is None:
                root = parts[0]
            if len(parts) < 2:
                continue
            rel = parts[1]
            if rel.startswith("/") or ".." in rel.split("/"):
                continue
            if member.size > MAX_FILE_BYTES:
                print(f"  skipped (too big): {rel} ({member.size} bytes)", flush=True)
                continue
            f = tar.extractfile(member)
            if f is not None:
                files[rel] = f.read()

    created = updated = unchanged = 0
    file_manifest: dict[str, dict] = {}
    for rel in sorted(files):
        body = files[rel]
        file_manifest[rel] = {"bytes": len(body), "sha256": hashlib.sha256(body).hexdigest()}
        path = dest / rel
        if path.exists() and path.read_bytes() == body:
            unchanged += 1
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        existed = path.exists()
        path.write_bytes(body)
        if existed:
            updated += 1
            print(f"  updated: {rel} ({len(body)} bytes)", flush=True)
        else:
            created += 1
            print(f"  created: {rel} ({len(body)} bytes)", flush=True)

    removed = 0
    if dest.exists():
        wanted = set(files) | keep
        for path in sorted(dest.rglob("*")):
            if path.is_file() and path.relative_to(dest).as_posix() not in wanted:
                path.unlink()
                removed += 1
                print(f"  removed: {path.relative_to(dest).as_posix()}", flush=True)
        for folder in sorted({p.parent for p in dest.rglob("*") if p.is_dir()}, key=lambda p: len(p.parts), reverse=True):
            if folder != dest and folder.is_dir() and not any(folder.iterdir()):
                folder.rmdir()

    changed = created + updated + removed > 0
    commit = upstream_commit(args.repo, args.branch)
    manifest = {
        "source": f"https://github.com/{args.repo}",
        "branch": args.branch,
        "upstream_commit": commit,
        "last_changed_utc": now_utc() if changed else old_manifest.get("last_changed_utc") or now_utc(),
        "file_count": len(files),
        "total_bytes": sum(len(b) for b in files.values()),
        "files": file_manifest,
    }
    manifest_text = json.dumps(manifest, indent=1, sort_keys=True) + "\n"
    if not manifest_path.exists() or manifest_path.read_text(encoding="utf-8") != manifest_text:
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(manifest_text, encoding="utf-8")

    print(
        f"done: {args.repo} -> {dest}: {len(files)} files, {manifest['total_bytes']} bytes | "
        f"created {created}, updated {updated}, unchanged {unchanged}, removed {removed} | "
        f"upstream {commit.get('sha', 'unknown')[:8]} {(commit.get('date') or '')}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
