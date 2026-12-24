#!/usr/bin/env python3
"""Stage local Vietnamese Latin, CJK (zh_CN), and Symbol fonts into v2/apps/web/public/fonts/.

Uses fontTools to convert TTF/OTF subsets to WOFF2 when both `fontTools` and `brotli`
are installed; otherwise cleanly copies the verified repository TTF/OTF subset files.
Zero external CDN fetches.

Usage:
    python -I v2/tools/package_fonts.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import shutil
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
SRC_FONTS_DIR = REPO_ROOT / "assets" / "fonts"
DEST_FONTS_DIR = REPO_ROOT / "v2" / "apps" / "web" / "public" / "fonts"

FONT_SPECS: tuple[dict[str, str], ...] = (
    {
        "family": "Literata",
        "weight": "200 900",
        "style": "normal",
        "rel_src": "literata/literata_vf.ttf",
        "stem": "literata_vf",
    },
    {
        "family": "Literata",
        "weight": "200 900",
        "style": "italic",
        "rel_src": "literata/literata_italic_vf.ttf",
        "stem": "literata_italic_vf",
    },
    {
        "family": "Cormorant Garamond",
        "weight": "300 700",
        "style": "normal",
        "rel_src": "cormorant_garamond/cormorant_garamond_vf.ttf",
        "stem": "cormorant_garamond_vf",
    },
    {
        "family": "Noto Serif CJK SC",
        "weight": "400 700",
        "style": "normal",
        "rel_src": "cjk/noto_serif_cjk_subset.otf",
        "stem": "noto_serif_cjk_subset",
    },
    {
        "family": "Noto Symbols 2",
        "weight": "400",
        "style": "normal",
        "rel_src": "symbols/noto_symbols2_subset.ttf",
        "stem": "noto_symbols2_subset",
    },
)


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def format_for_ext(ext: str) -> str:
    ext_low = ext.lower()
    if ext_low == ".woff2":
        return "woff2"
    if ext_low == ".otf":
        return "opentype"
    return "truetype"


def can_write_woff2() -> bool:
    return (
        importlib.util.find_spec("fontTools") is not None
        and importlib.util.find_spec("brotli") is not None
    )


def stage_font(spec: dict[str, str], use_woff2: bool) -> dict[str, Any]:
    src = SRC_FONTS_DIR / spec["rel_src"]
    if not src.is_file():
        raise FileNotFoundError(f"Missing source font: {src}")

    if use_woff2:
        from fontTools.ttLib import TTFont  # type: ignore[import-untyped]

        dest = DEST_FONTS_DIR / f"{spec['stem']}.woff2"
        font = TTFont(str(src))
        font.flavor = "woff2"
        font.save(str(dest))
        mode = "woff2_converted"
    else:
        dest = DEST_FONTS_DIR / src.name
        shutil.copy2(src, dest)
        mode = "copied_subset"

    size_bytes = dest.stat().st_size
    return {
        "family": spec["family"],
        "weight": spec["weight"],
        "style": spec["style"],
        "source": f"assets/fonts/{spec['rel_src']}",
        "file": dest.name,
        "url": f"/fonts/{dest.name}",
        "format": format_for_ext(dest.suffix),
        "mode": mode,
        "size_bytes": size_bytes,
        "sha256": sha256_file(dest),
    }


def main() -> int:
    use_woff2 = "--copy-only" not in sys.argv and can_write_woff2()
    DEST_FONTS_DIR.mkdir(parents=True, exist_ok=True)

    staged_entries: list[dict[str, Any]] = []
    for spec in FONT_SPECS:
        entry = stage_font(spec, use_woff2)
        staged_entries.append(entry)
        print(
            f"[package_fonts] {entry['mode']}: {entry['file']} "
            f"({entry['size_bytes']:,} B, format={entry['format']})"
        )

    total_bytes = sum(e["size_bytes"] for e in staged_entries)
    manifest = {
        "schema_version": 1,
        "woff2_enabled": use_woff2,
        "total_bytes": total_bytes,
        "fonts": staged_entries,
    }
    manifest_path = DEST_FONTS_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")

    if not use_woff2:
        print(
            "[package_fonts] note: brotli module not installed; staged verified TTF/OTF subsets directly."
        )
    print(f"[package_fonts] PASS: {len(staged_entries)} font(s), {total_bytes / (1024 * 1024):.2f} MiB total -> {DEST_FONTS_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
