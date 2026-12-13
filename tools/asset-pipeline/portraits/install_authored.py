"""Install the authored xianxia portraits as the game's cast portraits (world-depth plan Stage 3; DECISIONS-2026-11-26:
xianxia v1, painted at low quality; the x-* batches are the only source, the older p* and pilot batches are
superseded).

Source: tools/asset-pipeline/portraits/out/authored/x-<group>/<key>.png (1024x1536; outside git).
Output: assets/portraits/cast/<key>.webp at the painted 1024x1536, WebP quality 90 (user 2026-11-26: high resolution,
so the portrait stays sharp at every screen size and UI scale), replacing any older picture of that
key, and assets/portraits/portraits.json's "cast" list rebuilt from the files present (the type set is kept).
A cast webp whose key has no authored portrait is reported, never deleted.
No image API calls. Usage (repo root): python -I tools/asset-pipeline/portraits/install_authored.py [--check]
"""
import glob
import json
import os
import sys

from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
SRC = os.path.join(ROOT, "tools/asset-pipeline/portraits/out/authored")
OUT = os.path.join(ROOT, "assets/portraits/cast")
INDEX = os.path.join(ROOT, "assets/portraits/portraits.json")
WORLD_HISTORY = os.path.join(ROOT, "assets/data/world_history.json")
DESIGN_PORTRAITS = os.path.join(ROOT, "design/world/depth/art/portraits")
PHASE_SUFFIXES = ("__p1", "__p2")


def split_phase_key(key):
    """Splits a life-phase portrait key ('<cast_key>__p1' / '__p2') into (base_key, suffix)."""
    for suf in PHASE_SUFFIXES:
        if key.endswith(suf) and len(key) > len(suf):
            return key[:-len(suf)], suf
    return key, ""


def known_cast_keys():
    """Collects valid cast keys from world_history.json and design/world/depth/art/portraits/."""
    keys = set()
    if os.path.isfile(WORLD_HISTORY):
        try:
            wh = json.load(open(WORLD_HISTORY, encoding="utf-8"))
            for p in wh.get("people", []):
                if isinstance(p, dict) and p.get("key"):
                    keys.add(str(p["key"]))
        except Exception:
            pass
    if os.path.isdir(DESIGN_PORTRAITS):
        for root_dir, _dirs, files in os.walk(DESIGN_PORTRAITS):
            for fname in files:
                if not fname.endswith(".json"):
                    continue
                fpath = os.path.join(root_dir, fname)
                try:
                    doc = json.load(open(fpath, encoding="utf-8"))
                except Exception:
                    continue
                stack = [doc]
                while stack:
                    cur = stack.pop()
                    if isinstance(cur, dict):
                        kv = cur.get("key")
                        if isinstance(kv, str) and kv:
                            base, _ = split_phase_key(kv)
                            keys.add(base)
                        for v in cur.values():
                            if isinstance(v, (dict, list)):
                                stack.append(v)
                    elif isinstance(cur, list):
                        for item in cur:
                            if isinstance(item, (dict, list)):
                                stack.append(item)
    return keys


NON_CAST_BATCHES = ("x-tribulation", "x-beasts")
NON_CAST_PREFIXES = ("contact_sheet", "qc_")


def sources():
    out = {}
    for f in sorted(glob.glob(os.path.join(SRC, "x-*", "*.png"))):
        batch = os.path.basename(os.path.dirname(f))
        if batch in NON_CAST_BATCHES:
            continue
        key = os.path.basename(f)[:-4]
        if key.startswith(NON_CAST_PREFIXES):
            continue
        if key in out:
            raise SystemExit("portrait %s is in two batches: %s, %s" % (key, out[key], f))
        out[key] = f
    return out


def main():
    check = "--check" in sys.argv
    src = sources()
    valid_cast = known_cast_keys() | {split_phase_key(k)[0] for k in src}
    os.makedirs(OUT, exist_ok=True)
    have = {os.path.basename(f)[:-5] for f in glob.glob(os.path.join(OUT, "*.webp"))}
    phase_have = set()
    orphans = []
    for key in sorted(have):
        base, suf = split_phase_key(key)
        if suf:
            phase_have.add(key)
            if key in src or base in valid_cast:
                continue
        if key not in src:
            orphans.append(key)
    print("authored portraits %d; installed now %d (phase variants %d); cast webp with no authored portrait: %s" % (
        len(src), len(have), len(phase_have), ", ".join(orphans) or "none"))
    if check:
        return 0
    force = "--force" in sys.argv
    size = 0
    written = 0
    for key, f in src.items():
        dst = os.path.join(OUT, key + ".webp")
        if force or (not os.path.isfile(dst)) or os.path.getsize(dst) == 0 or os.path.getmtime(f) > os.path.getmtime(dst):
            Image.open(f).convert("RGB").save(dst, "WEBP", quality=90, method=6)   # full painted size
            written += 1
        size += os.path.getsize(dst)
    idx = json.load(open(INDEX, encoding="utf-8"))
    idx["cast"] = sorted({os.path.basename(f)[:-5] for f in glob.glob(os.path.join(OUT, "*.webp"))})
    with open(INDEX, "w", encoding="utf-8", newline="") as fh:
        fh.write(json.dumps(idx, ensure_ascii=False, indent=1))   # the file's own layout: indent 1, no final newline
    print("installed %d portraits (%d newly encoded), %.1f MB; portraits.json cast %d" % (len(src), written, size / 1e6, len(idx["cast"])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
