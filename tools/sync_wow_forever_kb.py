#!/usr/bin/env python3
"""Mirror gBlaku/wow-forever-kb (WoW Forever item, quest and loot data) into this repo.

Source: https://github.com/gBlaku/wow-forever-kb
Site:   https://gblaku.github.io/wow-forever-kb/

What is copied (default):
  llms.txt
  api/meta.json, api/items.json, api/item_sources.json, api/quests.json, api/proficiency.json
  ai/<class>.md, ai/<class>/<level>.md, ai/<class>/<level>-quests.md
  ai/zones.md, ai/zone/<zone>.md, ai/expertise.md, ai/quest-starters.md, ai/names/<x>.md

Not copied by default:
  ai/item/<id>.md  (about 23,000 small pages; item data is in api/items.json)
  wow_forever.db   (about 23 MB SQLite; use --with-db to copy it)

The script only writes files whose content changed, and keeps a manifest in
_sync.json. When nothing changed, the manifest is left alone, so a daily run
does not create empty commits.

Usage:
  python tools/sync_wow_forever_kb.py
  python tools/sync_wow_forever_kb.py --with-db
  python tools/sync_wow_forever_kb.py --dest data/wow-forever-kb --jobs 12
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import hashlib
import json
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

BASE = "https://gblaku.github.io/wow-forever-kb/"
CORE = [
    "llms.txt",
    "api/meta.json",
    "api/items.json",
    "api/item_sources.json",
    "api/quests.json",
    "api/proficiency.json",
]
LINK_RE = re.compile(r"https://gblaku\.github\.io/wow-forever-kb/([A-Za-z0-9_./-]+\.md)")
SKIP_PREFIXES = ("ai/item/",)
JSON_CHECK = ("api/meta.json", "api/items.json", "api/item_sources.json", "api/quests.json", "api/proficiency.json")
USER_AGENT = "FWoW-Research-mirror/1.0 (+https://github.com/uncle-bone/FWoW-Research)"


def now_utc() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def fetch(base: str, rel: str, retries: int = 4, timeout: int = 120) -> bytes:
    url = base + rel
    last = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            last = exc
            if exc.code == 404:
                break
        except Exception as exc:  # noqa: BLE001 - retry any network error
            last = exc
        time.sleep(1.5 * (attempt + 1))
    raise RuntimeError(f"download failed: {url}: {last}")


def links_in(text: bytes) -> set[str]:
    found = set()
    for m in LINK_RE.finditer(text.decode("utf-8", "replace")):
        rel = m.group(1)
        if rel.startswith(SKIP_PREFIXES):
            continue
        found.add(rel)
    return found


def discover(base: str, jobs: int) -> dict[str, bytes]:
    """Download core files and every AI Markdown page reachable from them (except ai/item/)."""
    data: dict[str, bytes] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
        futs = {pool.submit(fetch, base, rel): rel for rel in CORE}
        for fut in concurrent.futures.as_completed(futs):
            rel = futs[fut]
            data[rel] = fut.result()
    pending: set[str] = set()
    for rel in list(data):
        if rel.endswith(".md") or rel == "llms.txt":
            pending |= links_in(data[rel])
    pending -= set(data)
    round_no = 0
    while pending and round_no < 6:
        round_no += 1
        print(f"discovery round {round_no}: {len(pending)} new pages", flush=True)
        with concurrent.futures.ThreadPoolExecutor(max_workers=jobs) as pool:
            futs = {pool.submit(fetch, base, rel): rel for rel in sorted(pending)}
            for fut in concurrent.futures.as_completed(futs):
                rel = futs[fut]
                body = fut.result()
                data[rel] = body
        nxt: set[str] = set()
        for rel in pending:
            nxt |= links_in(data[rel])
        pending = nxt - set(data)
    return data


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dest", default="data/wow-forever-kb", help="destination folder (default: data/wow-forever-kb)")
    ap.add_argument("--base", default=BASE, help="base URL of the published site")
    ap.add_argument("--jobs", type=int, default=10, help="parallel downloads (default: 10)")
    ap.add_argument("--with-db", action="store_true", help="also copy wow_forever.db (about 23 MB)")
    args = ap.parse_args()

    dest = Path(args.dest)
    manifest_path = dest / "_sync.json"
    old_manifest: dict = {}
    if manifest_path.exists():
        old_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    old_files: dict = old_manifest.get("files", {})

    print(f"syncing {args.base} -> {dest}", flush=True)
    data = discover(args.base, args.jobs)
    if args.with_db:
        data["wow_forever.db"] = fetch(args.base, "wow_forever.db")

    created = updated = unchanged = 0
    files_manifest: dict[str, dict] = {}
    total_bytes = 0
    for rel in sorted(data):
        body = data[rel]
        if rel in JSON_CHECK:
            try:
                json.loads(body.decode("utf-8"))
            except Exception as exc:  # noqa: BLE001
                print(f"ERROR: {rel} is not valid JSON: {exc}", file=sys.stderr)
                return 1
        sha = hashlib.sha256(body).hexdigest()
        files_manifest[rel] = {"sha256": sha, "bytes": len(body)}
        total_bytes += len(body)
        path = dest / rel
        if path.exists() and path.read_bytes() == body:
            unchanged += 1
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        status = "updated" if path.exists() else "created"
        path.write_bytes(body)
        if status == "created":
            created += 1
        else:
            updated += 1
        print(f"  {status}: {rel} ({len(body)} bytes)", flush=True)

    removed = 0
    for rel in sorted(set(old_files) - set(data)):
        path = dest / rel
        if path.exists():
            path.unlink()
            removed += 1
            print(f"  removed: {rel}", flush=True)
    if removed:
        # drop empty folders left behind
        for folder in sorted({(dest / rel).parent for rel in old_files} , key=lambda p: len(p.parts), reverse=True):
            while folder != dest and folder.is_dir() and not any(folder.iterdir()):
                folder.rmdir()
                folder = folder.parent

    changed = created + updated + removed > 0
    meta = json.loads(data["api/meta.json"].decode("utf-8"))
    manifest = {
        "source": "https://github.com/gBlaku/wow-forever-kb",
        "site": args.base,
        "upstream_generated_utc": meta.get("generated_utc"),
        "upstream_client_build": meta.get("client_build"),
        "last_changed_utc": now_utc() if changed else old_manifest.get("last_changed_utc") or now_utc(),
        "file_count": len(files_manifest),
        "total_bytes": total_bytes,
        "files": files_manifest,
    }
    manifest_text = json.dumps(manifest, indent=1, sort_keys=True) + "\n"
    if manifest_path.exists() and manifest_path.read_text(encoding="utf-8") == manifest_text:
        pass
    else:
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(manifest_text, encoding="utf-8")

    print(
        f"done: {len(files_manifest)} files, {total_bytes / 1e6:.1f} MB | "
        f"created {created}, updated {updated}, unchanged {unchanged}, removed {removed} | "
        f"upstream build {meta.get('client_build')} generated {meta.get('generated_utc')}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
