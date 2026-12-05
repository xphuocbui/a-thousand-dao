#!/usr/bin/env python3
"""Unpack a lossless *.bundle.json or *.bundle.json.gz archive back to its directory tree.

Usage:
    python -I design/builds/unpack_bundle.py <bundle.json[.gz]> [dest_dir]
"""
import gzip
import json
import pathlib
import shutil
import sys


def _load_bundle(bundle_path: pathlib.Path) -> dict:
    if bundle_path.suffix == ".gz":
        with gzip.open(bundle_path, "rt", encoding="utf-8") as f:
            return json.load(f)
    return json.loads(bundle_path.read_text(encoding="utf-8"))


def unpack(bundle_path: pathlib.Path, dest_dir: pathlib.Path) -> int:
    data = _load_bundle(bundle_path)
    count = 0
    for rel, content in data.get("files", {}).items():
        out = dest_dir / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, str):
            with open(out, "w", encoding="utf-8", newline="") as f:
                f.write(content)
        else:
            with open(out, "w", encoding="utf-8", newline="\n") as f:
                json.dump(content, f, ensure_ascii=False, indent=2)
                f.write("\n")
        count += 1
    for rel, ref_rel in data.get("refs", {}).items():
        src = (bundle_path.parent / ref_rel).resolve()
        out = dest_dir / rel
        out.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, out)
        count += 1
    return count


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Usage: python -I design/builds/unpack_bundle.py <bundle.json[.gz]> [dest_dir]")
    src = pathlib.Path(sys.argv[1])
    stem = src.name.removesuffix(".bundle.json.gz").removesuffix(".bundle.json")
    dst = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else src.parent / stem
    n = unpack(src, dst)
    print(f"Unpacked {n} files -> {dst}")
