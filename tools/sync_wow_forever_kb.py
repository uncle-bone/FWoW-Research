#!/usr/bin/env python3
"""Mirror gBlaku/wow-forever-kb (WoW Forever item, quest and loot data) into this repo.

Source: https://github.com/gBlaku/wow-forever-kb
Site:   https://gblaku.github.io/wow-forever-kb/

How it works:
  1. Download the upstream repository (scripts only, no data) as a tar.gz.
  2. Download the current wow_forever.db from the published site.
  3. Run the upstream export scripts (export_web.py, export_api.py, export_ai.py).
     They write the same JSON, CSV and Markdown pages that the upstream site serves.
  4. Copy llms.txt, api/*, ai/** and wow_forever.db into this repo.

This builds the 23,000 item pages locally instead of downloading them one by one,
because GitHub Pages rate-limits a client that asks for thousands of files.

What is copied (default: everything the site publishes):
  llms.txt
  api/meta.json, api/items.json, api/item_sources.json, api/quests.json, api/proficiency.json
  api/items.csv, api/item_sources.csv, api/quests.csv
  wow_forever.db
  ai/<class>.md, ai/<class>/<level>.md, ai/<class>/<level>-quests.md
  ai/item/<id>.md  (one page per item, about 23,000)
  ai/zones.md, ai/zone/<zone>.md, ai/expertise.md, ai/quest-starters.md, ai/names/<x>.md

Not copied: the web page files (index.html, items.json, .nojekyll) - they are the
site viewer, not data.

Use --skip-item-pages or --skip-db for a smaller/faster run.

The script only writes files whose content changed, removes files that no longer
exist upstream, and keeps a small manifest in _sync.json. When nothing changed,
the manifest is left alone, so a daily run does not create empty commits.
The SQLite file is only replaced when other data changed too, to keep the git
history small.

Usage:
  python tools/sync_wow_forever_kb.py
  python tools/sync_wow_forever_kb.py --skip-item-pages --skip-db
  python tools/sync_wow_forever_kb.py --dest data/wow-forever-kb --jobs 12
"""

from __future__ import annotations

import argparse
import concurrent.futures
import datetime as dt
import hashlib
import io
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

SITE = "https://gblaku.github.io/wow-forever-kb/"
UPSTREAM_REPO = "https://github.com/gBlaku/wow-forever-kb"
TARBALL = "https://codeload.github.com/gBlaku/wow-forever-kb/tar.gz/refs/heads/main"
DB = "wow_forever.db"
SQLITE_HEADER = b"SQLite format 3\x00"
KEEP_LOCAL = {"README.md", "_sync.json"}  # files in the destination that the sync must not delete
EXPORT_SCRIPTS = ["export_web.py", "export_api.py", "export_ai.py"]
USER_AGENT = "FWoW-Research-mirror/2.0 (+https://github.com/uncle-bone/FWoW-Research)"


def now_utc() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def http_get(url: str, retries: int = 3, timeout: int = 180, optional: bool = False) -> bytes | None:
    """GET a URL into memory. Returns None on 404 when optional=True."""
    last = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            last = exc
            if exc.code == 404 and optional:
                return None
            if exc.code in (403, 429):
                wait = 30 * (attempt + 1)
                print(f"  {url}: HTTP {exc.code}, waiting {wait}s before retry", flush=True)
                time.sleep(wait)
                continue
        except Exception as exc:  # noqa: BLE001 - retry any network error
            last = exc
        time.sleep(3 * (attempt + 1))
    raise RuntimeError(f"download failed: {url}: {last}")


def http_download(url: str, dest: Path, retries: int = 3, timeout: int = 300) -> None:
    """Stream a (large) URL to a file."""
    last = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=timeout) as resp, open(dest, "wb") as f:
                shutil.copyfileobj(resp, f, length=1 << 20)
            return
        except urllib.error.HTTPError as exc:
            last = exc
            if exc.code in (403, 429):
                wait = 30 * (attempt + 1)
                print(f"  {url}: HTTP {exc.code}, waiting {wait}s before retry", flush=True)
                time.sleep(wait)
                continue
        except Exception as exc:  # noqa: BLE001
            last = exc
        time.sleep(3 * (attempt + 1))
    raise RuntimeError(f"download failed: {url}: {last}")


def build_upstream(work: Path, jobs: int) -> Path:
    """Download the upstream scripts, fetch the database, run the exports. Returns the site folder."""
    src = work / "upstream"
    if src.exists():
        shutil.rmtree(src)
    src.mkdir(parents=True)

    print("downloading upstream repository", flush=True)
    blob = http_get(TARBALL, timeout=300)
    with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as tar:
        members = tar.getmembers()
        root = members[0].name.split("/")[0]
        tar.extractall(work)
    extracted = work / root
    if extracted != src:
        if src.exists():
            shutil.rmtree(src)
        extracted.rename(src)

    print("downloading wow_forever.db from the published site", flush=True)
    db_path = src / DB
    http_download(SITE + DB, db_path, timeout=600)
    with open(db_path, "rb") as f:
        head = f.read(16)
    if head != SQLITE_HEADER:
        raise RuntimeError(f"wow_forever.db is not a SQLite file (got {head[:60]!r}); the site may be rate-limiting")
    with sqlite3.connect(db_path) as con:
        build = con.execute("SELECT value FROM meta WHERE key='build'").fetchone()[0]
    print(f"database OK: {db_path.stat().st_size / 1e6:.1f} MB, game build {build}", flush=True)

    for script in EXPORT_SCRIPTS:
        print(f"running upstream {script}", flush=True)
        res = subprocess.run([sys.executable, script], cwd=src, capture_output=True, text=True)
        out = (res.stdout or "").strip().splitlines()
        for line in out[-3:]:
            print(f"  {line}", flush=True)
        if res.returncode != 0:
            sys.stderr.write(res.stderr or "")
            raise RuntimeError(f"upstream {script} failed with exit code {res.returncode}")

    site = src / "site"
    if not (site / "llms.txt").exists() or not (site / "api" / "items.json").exists():
        raise RuntimeError("upstream export did not create site/llms.txt and site/api/items.json")
    return site


def collect(site: Path, skip_item_pages: bool) -> dict[str, bytes]:
    """Read the built site files that we mirror."""
    data: dict[str, bytes] = {}
    data["llms.txt"] = (site / "llms.txt").read_bytes()
    for path in sorted((site / "api").glob("*")):
        if path.is_file():
            data[f"api/{path.name}"] = path.read_bytes()
    ai = site / "ai"
    item_pages: list[Path] = []
    for dirpath, _dirnames, filenames in os.walk(ai):
        rel_dir = Path(dirpath).relative_to(ai)
        for name in filenames:
            if not name.endswith(".md"):
                continue
            rel = (Path("ai") / rel_dir / name).as_posix()
            if rel.startswith("ai/item/") and skip_item_pages:
                item_pages.append(Path(dirpath) / name)
                continue
            data[rel] = (Path(dirpath) / name).read_bytes()
    print(f"collected {len(data)} files from the built site"
          + (f" (skipped {len(item_pages)} item pages)" if item_pages else ""), flush=True)
    return data


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dest", default="data/wow-forever-kb", help="destination folder (default: data/wow-forever-kb)")
    ap.add_argument("--jobs", type=int, default=10, help="unused, kept for compatibility")
    ap.add_argument("--skip-item-pages", action="store_true", help="do not copy ai/item/<id>.md (about 23,000 pages)")
    ap.add_argument("--skip-db", action="store_true", help="do not copy wow_forever.db (about 23 MB)")
    ap.add_argument("--work", default=None, help="work folder for the build (default: a new temp folder)")
    args = ap.parse_args()

    dest = Path(args.dest)
    manifest_path = dest / "_sync.json"
    old_manifest: dict = {}
    if manifest_path.exists():
        old_manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

    work = Path(args.work) if args.work else Path(tempfile.mkdtemp(prefix="wow-forever-kb-"))
    work.mkdir(parents=True, exist_ok=True)
    try:
        site = build_upstream(work, args.jobs)
        data = collect(site, args.skip_item_pages)

        # Use the upstream published meta.json when we can, so generated_utc is the real build time.
        up_meta = None
        try:
            up_meta = http_get(SITE + "api/meta.json", retries=1, timeout=30, optional=True)
            if up_meta:
                parsed = json.loads(up_meta.decode("utf-8"))
                if parsed.get("generated_utc"):
                    data["api/meta.json"] = up_meta
        except Exception as exc:  # noqa: BLE001 - optional nicety, local meta.json is fine
            print(f"  note: could not read upstream api/meta.json ({exc}); using local meta.json", flush=True)

        # Read the database before the work folder is removed.
        db_bytes = None if args.skip_db else (site.parent / DB).read_bytes()
    finally:
        if not args.work:
            shutil.rmtree(work, ignore_errors=True)

    meta = json.loads(data["api/meta.json"].decode("utf-8"))

    # Database: only replace it when other data changed too, to keep the git history small.
    db_note = "skipped"
    if db_bytes is not None:
        old_db = dest / DB
        # meta.json changes with every upstream build, so it does not count as a data change.
        data_changed = False
        for rel, body in data.items():
            if rel == "api/meta.json":
                continue
            p = dest / rel
            if not p.exists() or p.read_bytes() != body:
                data_changed = True
                break
        if not data_changed and dest.exists():
            for p in dest.rglob("*"):
                rel = p.relative_to(dest).as_posix()
                if p.is_file() and rel not in KEEP_LOCAL and rel not in data and rel != DB:
                    data_changed = True
                    break
        if old_db.exists() and old_db.read_bytes() == db_bytes:
            db_note = "unchanged"
        elif old_db.exists() and not data_changed:
            db_note = "old kept (no data change)"
            db_bytes = None
        else:
            db_note = "written"
    if db_bytes is not None:
        data[DB] = db_bytes

    created = updated = unchanged = 0
    total_bytes = 0
    core_sha: dict[str, str] = {}
    for rel in sorted(data):
        body = data[rel]
        if rel.startswith("api/") and rel.endswith(".json"):
            try:
                json.loads(body.decode("utf-8"))
            except Exception as exc:  # noqa: BLE001
                print(f"ERROR: {rel} is not valid JSON: {exc}", file=sys.stderr)
                return 1
        total_bytes += len(body)
        if not rel.startswith("ai/"):
            core_sha[rel] = hashlib.sha256(body).hexdigest()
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
        if not rel.startswith("ai/"):
            print(f"  {status}: {rel} ({len(body)} bytes)", flush=True)

    # Remove files that are no longer published upstream.
    removed = 0
    if dest.exists():
        wanted = set(data) | KEEP_LOCAL
        for path in sorted(dest.rglob("*")):
            rel = path.relative_to(dest).as_posix()
            if path.is_file() and rel not in wanted:
                path.unlink()
                removed += 1
                print(f"  removed: {rel}", flush=True)
        for folder in sorted({p.parent for p in dest.rglob("*") if p.is_dir()}, key=lambda p: len(p.parts), reverse=True):
            if folder != dest and folder.is_dir() and not any(folder.iterdir()):
                folder.rmdir()

    changed = created + updated + removed > 0
    manifest = {
        "source": UPSTREAM_REPO,
        "site": SITE,
        "mode": "built from upstream repository + wow_forever.db",
        "upstream_generated_utc": meta.get("generated_utc"),
        "upstream_client_build": meta.get("client_build"),
        "last_changed_utc": now_utc() if changed else old_manifest.get("last_changed_utc") or now_utc(),
        "file_count": len(data),
        "total_bytes": total_bytes,
        "counts": {
            "api": sum(1 for r in data if r.startswith("api/")),
            "item_pages": sum(1 for r in data if r.startswith("ai/item/")),
            "other_ai_pages": sum(1 for r in data if r.endswith(".md") and not r.startswith("ai/item/")),
            "database": sum(1 for r in data if r == DB),
        },
        "database_status": db_note,
        "core_sha256": core_sha,
    }
    manifest_text = json.dumps(manifest, indent=1, sort_keys=True) + "\n"
    if not manifest_path.exists() or manifest_path.read_text(encoding="utf-8") != manifest_text:
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_path.write_text(manifest_text, encoding="utf-8")

    print(
        f"done: {len(data)} files, {total_bytes / 1e6:.1f} MB | "
        f"created {created}, updated {updated}, unchanged {unchanged}, removed {removed} | db: {db_note} | "
        f"upstream build {meta.get('client_build')} generated {meta.get('generated_utc')}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
