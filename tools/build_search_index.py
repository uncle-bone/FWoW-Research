#!/usr/bin/env python3
"""Build a sharded word index of every text file in the repository for search_repo.

Output in docs/search/:
  files.txt        one line per file id: the repository path
  shards/<xx>.bin  postings for tokens whose first two characters are <xx>:
                   [varint token length][token utf-8][varint file count][delta varint file ids]...
  index.json       build time, file count, token count, shard list

The Cloudflare Worker (mcp/fwow-research-mcp/worker.js) reads only the shards
needed for the words in a query, intersects the file lists and then fetches
the few best files to show matching lines. That keeps a cross-repository text
search within Worker CPU and memory limits.

Usage: python tools/build_search_index.py [--root .] [--out docs/search]
"""

from __future__ import annotations

import argparse
import datetime as dt
import gzip
import json
import os
import re
import time
from collections import defaultdict

SKIP_DIRS = {".git", "docs/search"}
SKIP_FILES = {"docs/manifest.json"}  # generated file list, not content
# same binary types the Worker does not serve as text
BINARY_EXT = {
    ".db", ".sqlite", ".sqlite3", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".zip", ".gz",
    ".7z", ".rar", ".pdf", ".exe", ".dll", ".bin", ".woff", ".woff2", ".ttf", ".ico",
    ".otf", ".mp3", ".ogg", ".wav", ".mp4", ".webm", ".class", ".jar", ".dylib", ".so",
}
MAX_FILE_BYTES = 30 * 1024 * 1024
TOKEN_RE = re.compile(r"[a-z0-9]{2,}")


def varint(n: int) -> bytes:
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def iter_files(root: str):
    for dirpath, dirnames, filenames in os.walk(root):
        rel_dir = os.path.relpath(dirpath, root).replace(os.sep, "/")
        if rel_dir == ".":
            rel_dir = ""
        keep = []
        for d in sorted(dirnames):
            full = f"{rel_dir}/{d}" if rel_dir else d
            if d in SKIP_DIRS or full in SKIP_DIRS or full.startswith(".git/") or d == ".git":
                continue
            keep.append(d)
        dirnames[:] = keep
        for fn in sorted(filenames):
            ext = os.path.splitext(fn)[1].lower()
            if ext in BINARY_EXT:
                continue
            path = os.path.join(dirpath, fn)
            rel = f"{rel_dir}/{fn}" if rel_dir else fn
            if rel in SKIP_FILES:
                continue
            try:
                size = os.path.getsize(path)
            except OSError:
                continue
            if size == 0 or size > MAX_FILE_BYTES:
                continue
            yield rel, path, size


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--out", default="docs/search")
    args = ap.parse_args()
    root = os.path.abspath(args.root)
    out_dir = os.path.join(root, args.out)
    os.makedirs(os.path.join(out_dir, "shards"), exist_ok=True)

    t0 = time.time()
    paths: list[str] = []
    # token -> file ids (ascending, because files are processed in id order)
    postings: dict[str, list[int]] = defaultdict(list)
    total_bytes = 0
    skipped_binaryish = 0

    files = list(iter_files(root))
    files.sort(key=lambda x: x[0])
    for rel, full, size in files:
        try:
            with open(full, "rb") as fh:
                raw = fh.read()
        except OSError:
            continue
        if b"\x00" in raw[:8192]:
            skipped_binaryish += 1
            continue
        text = raw.decode("utf-8", errors="replace").lower()
        fid = len(paths)
        paths.append(rel)
        total_bytes += len(raw)
        seen = set(TOKEN_RE.findall(text))
        for tok in seen:
            if len(tok) <= 40:
                postings[tok].append(fid)

    print(f"indexed {len(paths)} files, {total_bytes/1e6:.1f} MB text, {len(postings)} tokens in {time.time()-t0:.1f}s (skipped {skipped_binaryish} binary files)", flush=True)

    shards: dict[str, list[tuple[str, list[int]]]] = defaultdict(list)
    for tok, ids in postings.items():
        shards[tok[:2]].append((tok, ids))

    shard_dir = os.path.join(out_dir, "shards")
    for old in os.listdir(shard_dir):
        if old.endswith((".bin", ".gz")):
            os.remove(os.path.join(shard_dir, old))

    shard_meta = {}
    total_index = 0
    raw_total = 0
    for prefix in sorted(shards):
        buf = bytearray()
        for tok, ids in sorted(shards[prefix]):
            tb = tok.encode("utf-8")
            buf += varint(len(tb))
            buf += tb
            buf += varint(len(ids))
            prev = 0
            for fid in ids:
                buf += varint(fid - prev)
                prev = fid
        raw_total += len(buf)
        gz = gzip.compress(bytes(buf), compresslevel=9, mtime=0)
        if len(gz) < len(buf):
            name = f"{prefix}.bin.gz"
            data = gz
        else:
            name = f"{prefix}.bin"
            data = bytes(buf)
        with open(os.path.join(shard_dir, name), "wb") as fh:
            fh.write(data)
        total_index += len(data)
        shard_meta[prefix] = {"file": name, "tokens": len(shards[prefix]), "bytes": len(data), "raw_bytes": len(buf)}

    with open(os.path.join(out_dir, "files.txt"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(paths) + "\n")
    meta = {
        "built_utc": dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "file_count": len(paths),
        "text_bytes": total_bytes,
        "token_count": len(postings),
        "shard_count": len(shard_meta),
        "index_bytes": total_index,
        "tokenizer": "[a-z0-9]{2,} on lowercased UTF-8 text; words up to 40 characters",
        "shards": shard_meta,
    }
    with open(os.path.join(out_dir, "index.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(meta, fh, separators=(",", ":"), sort_keys=True)
        fh.write("\n")
    print(f"shards {len(shard_meta)}, raw {raw_total/1e6:.1f} MB, stored {total_index/1e6:.1f} MB, files.txt {os.path.getsize(os.path.join(out_dir,'files.txt'))/1e6:.2f} MB, build {time.time()-t0:.1f}s")
    biggest = sorted(shard_meta.items(), key=lambda kv: -kv[1]["raw_bytes"])[:8]
    print("biggest shards:", [(k, round(v["raw_bytes"] / 1e6, 2), v["tokens"]) for k, v in biggest])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
