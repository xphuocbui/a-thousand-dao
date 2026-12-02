#!/usr/bin/env python3
"""Deterministic OFL font subset builder for Ten Thousand Daos (M3 Localization Story 003).

Builds:
  1. assets/fonts/cjk/noto_serif_cjk_subset.otf  (<= 4.0 MB, OFL-1.1 Noto Serif CJK TC)
  2. assets/fonts/symbols/noto_symbols2_subset.ttf (< 50 KB, OFL-1.1 Noto Sans Symbols 2)

Alongside OFL.txt and subset_manifest.json in each folder.

Usage:
  python -I tools/asset-pipeline/ui/build_font_subsets.py [--source-dir <dir>]
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
import shutil
import sys
import tempfile
import urllib.request
from pathlib import Path

from fontTools import subset as ft_subset
from fontTools.ttLib import TTFont

REPO_ROOT = Path(__file__).resolve().parents[3]
MAX_CJK_BYTES = 4 * 1024 * 1024  # 4,194,304 bytes (4.0 MiB)
MAX_SYMBOL_BYTES = 50 * 1024     # 51,200 bytes (50 KiB)

SOURCES = {
    "cjk_font": (
        "NotoSerifCJKtc-Regular.otf",
        "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Serif/OTF/TraditionalChinese/NotoSerifCJKtc-Regular.otf",
    ),
    "cjk_license": (
        "NotoSerifCJK-OFL.txt",
        "https://raw.githubusercontent.com/notofonts/noto-cjk/main/Serif/LICENSE",
    ),
    "sym_font": (
        "NotoSansSymbols2-Regular.ttf",
        "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssymbols2/NotoSansSymbols2-Regular.ttf",
    ),
    "sym_license": (
        "NotoSansSymbols2-OFL.txt",
        "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssymbols2/OFL.txt",
    ),
}

# Core CJK marks (live UI, ZH profiles, CJK punctuation, plus covered UI chrome ↗ and │).
EXPLICIT_CJK_CHARS = (
    "宗金木水火土冰雷風风光暗混壽寿武道"
    "魔苗鼎洞槌函獸陣圖卷器虛虚空血沌嗣毒"
    "万萬亿億下中上极極春夏秋冬第名天元年品灵靈石简體繁休体文級级階阶層层境界"
    "、。，：；！？（）「」『』《》【】·—…～"
    "↗│ρ"
)

# Surviving UI geometric chrome marks (OFL Noto Sans Symbols 2).
EXPLICIT_SYMBOL_CHARS = "✓✗▸▾●○◈✦❖▲▼▶◀◆◇"


def _is_cjk_or_cjk_punct(cp: int) -> bool:
    return (
        (0x3000 <= cp <= 0x303F)
        or (0x3400 <= cp <= 0x4DBF)
        or (0x4E00 <= cp <= 0x9FFF)
        or (0xF900 <= cp <= 0xFAFF)
        or (0xFF00 <= cp <= 0xFFEF)
    )


def _strip_gd_comment(line: str) -> str:
    in_s = False
    quote = ""
    esc = False
    for idx, ch in enumerate(line):
        if esc:
            esc = False
            continue
        if ch == "\\" and in_s:
            esc = True
            continue
        if in_s:
            if ch == quote:
                in_s = False
        else:
            if ch in ('"', "'"):
                in_s = True
                quote = ch
            elif ch == "#":
                return line[:idx]
    return line


def collect_cjk_codepoints() -> tuple[set[int], dict[str, int]]:
    cps: set[int] = {ord(ch) for ch in EXPLICIT_CJK_CHARS}
    stats = {
        "name_han_entries": 0,
        "name_han_codepoints": 0,
        "data_cjk_codepoints": 0,
        "ui_cjk_codepoints": 0,
        "l10n_cjk_codepoints": 0,
    }

    name_han_cps: set[int] = set()
    data_cjk_cps: set[int] = set()

    def walk_json(obj: object) -> None:
        if isinstance(obj, dict):
            for k, v in obj.items():
                if k == "name_han" and isinstance(v, str) and v.strip():
                    stats["name_han_entries"] += 1
                    for ch in v:
                        if ord(ch) > 127:
                            name_han_cps.add(ord(ch))
                elif k == "han_tu" and isinstance(v, str) and v.strip():
                    for ch in v:
                        if ord(ch) > 127:
                            data_cjk_cps.add(ord(ch))
                else:
                    walk_json(v)
        elif isinstance(obj, list):
            for item in obj:
                walk_json(item)

    for fn in sorted(glob.glob(str(REPO_ROOT / "assets" / "data" / "*.json"))):
        txt = Path(fn).read_text(encoding="utf-8")
        walk_json(json.loads(txt))
        for ch in txt:
            cp = ord(ch)
            if _is_cjk_or_cjk_punct(cp):
                data_cjk_cps.add(cp)

    stats["name_han_codepoints"] = len(name_han_cps)
    stats["data_cjk_codepoints"] = len(data_cjk_cps)
    cps |= name_han_cps | data_cjk_cps

    # Scan src/ui/**/*.gd for CJK codepoints.
    ui_cjk_cps: set[int] = set()
    for root, _, files in os.walk(REPO_ROOT / "src" / "ui"):
        for fn in sorted(files):
            if not fn.endswith(".gd"):
                continue
            for line in (Path(root) / fn).read_text(encoding="utf-8").splitlines():
                for ch in _strip_gd_comment(line):
                    cp = ord(ch)
                    if _is_cjk_or_cjk_punct(cp):
                        ui_cjk_cps.add(cp)
    stats["ui_cjk_codepoints"] = len(ui_cjk_cps)
    cps |= ui_cjk_cps

    # Scan assets/l10n/**/*.po and assets/data/l10n/**/*.json if present.
    l10n_cjk_cps: set[int] = set()
    for pattern in ("assets/l10n/**/*.po", "assets/data/l10n/**/*.json"):
        for fn in sorted(glob.glob(str(REPO_ROOT / pattern), recursive=True)):
            txt = Path(fn).read_text(encoding="utf-8")
            for ch in txt:
                cp = ord(ch)
                if _is_cjk_or_cjk_punct(cp):
                    l10n_cjk_cps.add(cp)
    stats["l10n_cjk_codepoints"] = len(l10n_cjk_cps)
    cps |= l10n_cjk_cps

    return cps, stats


def ensure_sources(source_dir: Path) -> dict[str, Path]:
    source_dir.mkdir(parents=True, exist_ok=True)
    paths: dict[str, Path] = {}
    for key, (filename, url) in SOURCES.items():
        dst = source_dir / filename
        if not dst.exists() or dst.stat().st_size < 1000:
            print(f"Downloading {filename} from {url} ...")
            req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
            with urllib.request.urlopen(req, timeout=90) as resp:
                dst.write_bytes(resp.read())
        paths[key] = dst
    return paths


def subset_font(src: Path, dst: Path, unicodes: set[int], max_bytes: int) -> dict[str, object]:
    font = TTFont(str(src))
    src_cmap = set(font.getBestCmap().keys())
    missing_in_src = sorted(cp for cp in unicodes if cp not in src_cmap)
    if missing_in_src:
        sample = ", ".join(f"U+{cp:04X}({chr(cp)})" for cp in missing_in_src[:15])
        raise RuntimeError(f"{src.name} is missing {len(missing_in_src)} requested codepoints: {sample}")

    opts = ft_subset.Options()
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.name_legacy = True
    opts.name_languages = ["*"]
    opts.notdef_outline = True
    opts.recalc_bounds = True
    opts.recalc_timestamp = False
    opts.drop_tables += ["DSIG"]

    subsetter = ft_subset.Subsetter(options=opts)
    subsetter.populate(unicodes=sorted(unicodes))
    subsetter.subset(font)

    # Normalize fallback vertical metrics strictly around the subset's actual glyph bounds
    # (all CJK/symbol glyphs sit within [-206, 880] / 1000 UPM) so attaching fallbacks to
    # FontVariation.fallbacks never inflates Literata (1177/-308) or Cormorant (924/-287).
    upm = int(font["head"].unitsPerEm)
    target_asc = round(0.920 * upm)
    target_desc = -round(0.240 * upm)
    if "hhea" in font:
        font["hhea"].ascent = target_asc
        font["hhea"].descent = target_desc
        font["hhea"].lineGap = 0
    if "OS/2" in font:
        font["OS/2"].sTypoAscender = target_asc
        font["OS/2"].sTypoDescender = target_desc
        font["OS/2"].sTypoLineGap = 0
        font["OS/2"].usWinAscent = target_asc
        font["OS/2"].usWinDescent = abs(target_desc)

    dst.parent.mkdir(parents=True, exist_ok=True)
    font.save(str(dst))
    font.close()

    # Verify output coverage and size budget.
    out_font = TTFont(str(dst))
    out_cmap = set(out_font.getBestCmap().keys())
    out_font.close()
    missing_in_out = sorted(cp for cp in unicodes if cp not in out_cmap)
    if missing_in_out:
        raise RuntimeError(f"Subset {dst.name} dropped {len(missing_in_out)} codepoints!")

    size_bytes = dst.stat().st_size
    if size_bytes > max_bytes:
        raise RuntimeError(f"Subset {dst.name} exceeds budget: {size_bytes:,} > {max_bytes:,} bytes")

    sha256 = hashlib.sha256(dst.read_bytes()).hexdigest()
    return {
        "file": dst.name,
        "source": src.name,
        "license": "OFL-1.1",
        "codepoint_count": len(unicodes),
        "glyph_count_covered": len(out_cmap),
        "size_bytes": size_bytes,
        "budget_bytes": max_bytes,
        "sha256": sha256,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Build deterministic OFL CJK & symbol font subsets.")
    parser.add_argument(
        "--source-dir",
        type=Path,
        default=Path(tempfile.gettempdir()) / "my_game_font_sources",
        help="Directory holding (or caching) upstream OFL Noto source fonts.",
    )
    args = parser.parse_args()

    sources = ensure_sources(args.source_dir)
    cjk_cps, cjk_stats = collect_cjk_codepoints()
    sym_cps = {ord(ch) for ch in EXPLICIT_SYMBOL_CHARS}

    cjk_dir = REPO_ROOT / "assets" / "fonts" / "cjk"
    sym_dir = REPO_ROOT / "assets" / "fonts" / "symbols"

    cjk_info = subset_font(sources["cjk_font"], cjk_dir / "noto_serif_cjk_subset.otf", cjk_cps, MAX_CJK_BYTES)
    shutil.copyfile(sources["cjk_license"], cjk_dir / "OFL.txt")
    cjk_manifest = {
        "schema_version": 1,
        "stats": cjk_stats,
        **cjk_info,
    }
    (cjk_dir / "subset_manifest.json").write_text(
        json.dumps(cjk_manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    sym_info = subset_font(sources["sym_font"], sym_dir / "noto_symbols2_subset.ttf", sym_cps, MAX_SYMBOL_BYTES)
    shutil.copyfile(sources["sym_license"], sym_dir / "OFL.txt")
    sym_manifest = {
        "schema_version": 1,
        "symbols": list(EXPLICIT_SYMBOL_CHARS),
        **sym_info,
    }
    (sym_dir / "subset_manifest.json").write_text(
        json.dumps(sym_manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )

    print(
        f"CJK subset OK: {cjk_info['file']} = {cjk_info['size_bytes']:,} bytes "
        f"({cjk_info['size_bytes'] / (1024 * 1024):.3f} MiB <= 4.000 MiB), "
        f"codepoints={cjk_info['codepoint_count']}, name_han_entries={cjk_stats['name_han_entries']}"
    )
    print(
        f"Symbols subset OK: {sym_info['file']} = {sym_info['size_bytes']:,} bytes "
        f"({sym_info['size_bytes'] / 1024:.2f} KiB < 50.00 KiB), "
        f"codepoints={sym_info['codepoint_count']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
