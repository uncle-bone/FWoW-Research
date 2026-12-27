"""The build's first job reads other projects' files (some of them Lua that has to be run) without any key or right to
write. This hands its result to the second job, which may publish: only data and licence texts, each by name, and the
sources' versions, each checked (audit 2026-12-26).

  python tools/handover.py pack handover       after the imports
  python tools/handover.py take handover       in the publishing job: files to their places, versions to $GITHUB_ENV
"""
import json, os, re, shutil, sys

SOURCES = ("client", "questie", "att", "vmangos", "cmangos", "pfquest", "legacy", "spf", "terrain", "clientloc", "spells", "inflight")
FILES = {**{"src-%s.json" % s: "work/cache/src-%s.json" % s for s in SOURCES},
         "droptables.json": "work/src/droptables/data/shared.json",
         "cmangos-licence.txt": "work/src/cmangos/LICENSE.md", "questie-licence.txt": "work/src/questie/gpl-3.0.md",
         "pfquest-licence.txt": "work/src/pfquest/LICENSE", "att-licence.txt": "work/src/att/LICENSE",
         "droptables-licence.txt": "work/src/droptables/LICENSE-DATA", "inflight-licence.txt": "work/src/inflight/LICENSE"}
REFS = tuple("REF_" + s for s in ("CMANGOS", "VMANGOS", "PFQUEST", "QUESTIE", "ATT", "LEGACY", "SPF", "INFLIGHT", "DROPTABLES")) + ("NEED_CLIENT_TABLES",)
REF = re.compile(r"[A-Za-z0-9][A-Za-z0-9._+-]{0,79}")


def pack(folder):
    os.makedirs(folder, exist_ok=True)
    for name, path in FILES.items():
        if os.path.isfile(path) and not os.path.islink(path):
            shutil.copyfile(path, os.path.join(folder, name))
    with open(os.path.join(folder, "refs.json"), "w") as f:
        json.dump({k: os.environ[k] for k in REFS if os.environ.get(k)}, f)


def take(folder):
    for name, path in FILES.items():
        p = os.path.join(folder, name)
        if not os.path.isfile(p) or os.path.islink(p):
            continue
        if name.endswith(".json"):
            with open(p, encoding="utf-8") as f:
                json.load(f)                    # (data that can be read, or the build stops here)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        shutil.copyfile(p, path)
    with open(os.path.join(folder, "refs.json"), encoding="utf-8") as f:
        refs = json.load(f)
    good = {k: refs[k] for k in REFS if isinstance(refs.get(k), str) and REF.fullmatch(refs[k])}
    with open(os.environ["GITHUB_ENV"], "a") as f:
        for k, v in good.items():
            f.write("%s=%s\n" % (k, v))
    print("handed over:", ", ".join("%s %s" % kv for kv in good.items()))


if __name__ == "__main__":
    {"pack": pack, "take": take}[sys.argv[1]](sys.argv[2])
