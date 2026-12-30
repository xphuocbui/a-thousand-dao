#!/usr/bin/env python3
"""Losslessly transcode repository TTF/OTF subset fonts to WOFF2 under v2/apps/web/public/fonts/.

Uses `fontTools.ttLib.woff2` with native Python `brotli`/`brotlicffi` when available,
or a deterministic in-memory shim backed by Node's built-in `node:zlib` Brotli C library
(`BROTLI_MODE_FONT`, quality 11) so zero external pip installs are required.

Verifies round-trip integrity for every transcoded font (wOF2 magic, exact glyph count,
exact Unicode cmap coverage including Vietnamese diacritics / CJK / Noto Symbols 2, and
exact variable-font `fvar` axes), updates `manifest.json`, and removes superseded
`.ttf`/`.otf` copies from `v2/apps/web/public/fonts/`.

Usage:
    python -I v2/apps/web/scripts/transcode_fonts_woff2.py
"""

from __future__ import annotations

import hashlib
import importlib.util
import json
import subprocess
import sys
import types
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[4]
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

NODE_BROTLI_COMPRESS = (
    "const zlib=require('node:zlib'),fs=require('node:fs');"
    "const mode=Number(process.argv[1]);"
    "const quality=Number(process.argv[2]);"
    "const input=fs.readFileSync(0);"
    "const out=zlib.brotliCompressSync(input,{params:{"
    "[zlib.constants.BROTLI_PARAM_MODE]:mode,"
    "[zlib.constants.BROTLI_PARAM_QUALITY]:quality,"
    "[zlib.constants.BROTLI_PARAM_SIZE_HINT]:input.length"
    "}});"
    "process.stdout.write(out);"
)

NODE_BROTLI_DECOMPRESS = (
    "const zlib=require('node:zlib'),fs=require('node:fs');"
    "const input=fs.readFileSync(0);"
    "process.stdout.write(zlib.brotliDecompressSync(input));"
)


def install_brotli_backend() -> str:
    """Ensures `fontTools.ttLib.woff2` has a working Brotli codec; returns backend name."""
    import fontTools.ttLib.woff2 as w2  # type: ignore[import-untyped]

    if w2.haveBrotli:
        return "python-brotli"

    if importlib.util.find_spec("brotlicffi") is not None:
        import brotlicffi  # type: ignore[import-not-found]

        w2.brotli = brotlicffi
        w2.haveBrotli = True
        return "brotlicffi"

    shim = types.ModuleType("brotli")
    shim.MODE_GENERIC = 0  # type: ignore[attr-defined]
    shim.MODE_TEXT = 1  # type: ignore[attr-defined]
    shim.MODE_FONT = 2  # type: ignore[attr-defined]

    def compress(data: bytes, mode: int = 0, quality: int = 11, **_kwargs: Any) -> bytes:
        proc = subprocess.run(
            ["node", "-e", NODE_BROTLI_COMPRESS, str(mode), str(quality)],
            input=bytes(data),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"Node brotli compress failed: {proc.stderr.decode('utf-8', 'replace')}")
        return proc.stdout

    def decompress(data: bytes) -> bytes:
        proc = subprocess.run(
            ["node", "-e", NODE_BROTLI_DECOMPRESS],
            input=bytes(data),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"Node brotli decompress failed: {proc.stderr.decode('utf-8', 'replace')}")
        return proc.stdout

    class Decompressor:
        def __init__(self) -> None:
            self._finished = False

        def process(self, data: bytes, output_buffer_limit: int = 0) -> bytes:
            out = decompress(data)
            if output_buffer_limit > 0 and len(out) > output_buffer_limit:
                raise RuntimeError(f"Decompressed size {len(out)} exceeds limit {output_buffer_limit}")
            self._finished = True
            return out

        def is_finished(self) -> bool:
            return self._finished

    shim.compress = compress  # type: ignore[attr-defined]
    shim.decompress = decompress  # type: ignore[attr-defined]
    shim.Decompressor = Decompressor  # type: ignore[attr-defined]

    sys.modules["brotli"] = shim
    w2.brotli = shim
    w2.haveBrotli = True
    return "node:zlib-brotli"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def verify_lossless_woff2(src: Path, dest: Path) -> dict[str, Any]:
    from fontTools.ttLib import TTFont  # type: ignore[import-untyped]

    magic = dest.read_bytes()[:4]
    if magic != b"wOF2":
        raise ValueError(f"{dest.name}: expected wOF2 magic, got {magic!r}")

    src_font = TTFont(str(src))
    dst_font = TTFont(str(dest))
    try:
        src_glyphs = src_font.getGlyphOrder()
        dst_glyphs = dst_font.getGlyphOrder()
        if len(src_glyphs) != len(dst_glyphs):
            raise ValueError(f"{dest.name}: glyph count mismatch {len(dst_glyphs)} != {len(src_glyphs)}")

        src_cmap = set((src_font.getBestCmap() or {}).keys())
        dst_cmap = set((dst_font.getBestCmap() or {}).keys())
        if src_cmap != dst_cmap:
            missing = sorted(src_cmap - dst_cmap)[:10]
            raise ValueError(f"{dest.name}: cmap mismatch (missing sample: {missing})")

        src_axes = (
            [(a.axisTag, a.minValue, a.defaultValue, a.maxValue) for a in src_font["fvar"].axes]
            if "fvar" in src_font
            else []
        )
        dst_axes = (
            [(a.axisTag, a.minValue, a.defaultValue, a.maxValue) for a in dst_font["fvar"].axes]
            if "fvar" in dst_font
            else []
        )
        if src_axes != dst_axes:
            raise ValueError(f"{dest.name}: fvar axis mismatch {dst_axes} != {src_axes}")

        return {
            "glyph_count": len(dst_glyphs),
            "cmap_codepoints": len(dst_cmap),
            "fvar_axes": [a[0] for a in dst_axes],
        }
    finally:
        src_font.close()
        dst_font.close()


def main() -> int:
    from fontTools.ttLib import woff2  # type: ignore[import-untyped]

    backend = install_brotli_backend()
    DEST_FONTS_DIR.mkdir(parents=True, exist_ok=True)
    print(f"[transcode_fonts_woff2] backend={backend}")

    staged_entries: list[dict[str, Any]] = []
    total_src_bytes = 0
    total_dst_bytes = 0

    for spec in FONT_SPECS:
        src = SRC_FONTS_DIR / spec["rel_src"]
        if not src.is_file():
            raise FileNotFoundError(f"Missing source font: {src}")
        dest = DEST_FONTS_DIR / f"{spec['stem']}.woff2"
        woff2.compress(str(src), str(dest))
        checks = verify_lossless_woff2(src, dest)

        src_bytes = src.stat().st_size
        dst_bytes = dest.stat().st_size
        total_src_bytes += src_bytes
        total_dst_bytes += dst_bytes

        # Remove superseded uncompressed .ttf / .otf duplicate from public/fonts/.
        legacy = DEST_FONTS_DIR / src.name
        if legacy.exists():
            legacy.unlink()

        entry: dict[str, Any] = {
            "family": spec["family"],
            "weight": spec["weight"],
            "style": spec["style"],
            "source": f"assets/fonts/{spec['rel_src']}",
            "file": dest.name,
            "url": f"/fonts/{dest.name}",
            "format": "woff2",
            "mode": "woff2_converted",
            "size_bytes": dst_bytes,
            "source_bytes": src_bytes,
            "glyph_count": checks["glyph_count"],
            "cmap_codepoints": checks["cmap_codepoints"],
            "fvar_axes": checks["fvar_axes"],
            "sha256": sha256_file(dest),
        }
        staged_entries.append(entry)
        pct = (1.0 - dst_bytes / src_bytes) * 100.0
        print(
            f"  {dest.name:<32} {src_bytes:>9,} B -> {dst_bytes:>9,} B "
            f"(-{pct:4.1f}%)  glyphs={checks['glyph_count']}  axes={checks['fvar_axes']}"
        )

    manifest = {
        "schema_version": 1,
        "woff2_enabled": True,
        "total_bytes": total_dst_bytes,
        "source_total_bytes": total_src_bytes,
        "fonts": staged_entries,
    }
    manifest_path = DEST_FONTS_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")

    saved_pct = (1.0 - total_dst_bytes / total_src_bytes) * 100.0
    print(
        f"[transcode_fonts_woff2] PASS: {len(staged_entries)} fonts, "
        f"{total_src_bytes / (1024 * 1024):.3f} MiB -> {total_dst_bytes / (1024 * 1024):.3f} MiB "
        f"(-{saved_pct:.1f}%)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
