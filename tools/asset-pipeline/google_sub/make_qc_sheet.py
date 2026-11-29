"""Generate visual QC comparison strips comparing existing baseline assets vs
newly installed assets at native 128px and scaled 48px/40px (and for sect silhouettes:
source painting + native 128px silhouette + silhouettes composited on dark green & tan
map terrain patches at 64px/54px for great seats or 54px/46px for minor seats/halls).

Zero external APIs. Outputs under tools/asset-pipeline/google_sub/qc/ by default.

Usage (repo root):
  python -I tools/asset-pipeline/google_sub/make_qc_sheet.py --category traits --batch traits_talent_01
  python -I tools/asset-pipeline/google_sub/make_qc_sheet.py --category sects --ids 2,5,214,449,558,874,1110 --out tools/asset-pipeline/google_sub/qc/great_sects_7_qc.png
  python -I tools/asset-pipeline/google_sub/make_qc_sheet.py --category sects --batches great_seat_01,great_seat_02
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from typing import Any

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MANIFEST_DIR = os.path.join(HERE, "manifests")
QC_DIR = os.path.join(HERE, "qc")

CATEGORIES = ("traits", "sects", "ui", "effects", "buffs_debuffs", "techniques", "arts", "named_items")

MANIFEST_FILE_FOR_CAT = {
    "traits": "traits_missing.json",
    "sects": "sects_missing.json",
    "ui": "ui_missing.json",
    "effects": "ui_missing.json",
    "buffs_debuffs": "buffs_debuffs_rework.json",
    "techniques": "techniques_missing.json",
    "arts": "arts_missing.json",
    "named_items": "named_items_missing.json",
}

BASELINE_SAMPLES = {
    "traits": [
        "assets/icons/traits/brave.png",
        "assets/icons/traits/greedy.png",
        "assets/icons/traits/alchemist.png",
        "assets/icons/traits/scarred.png",
    ],
    "ui": [
        "assets/icons/ui/win_abode.png",
        "assets/icons/ui/win_sect.png",
        "assets/icons/ui/win_places.png",
        "assets/icons/ui/tp_khi_van.png",
    ],
    "effects": [
        "assets/icons/status/counter_tide.png",
        "assets/icons/status/counter_heat.png",
        "assets/icons/status/stance_brazier.png",
        "assets/icons/status/status_bleed.png",
    ],
    "buffs_debuffs": [
        "assets/icons/status/effect_the_empty_mountain_s_answer.png",
        "assets/icons/status/effect_final_clause.png",
        "assets/icons/status/effect_water_table.png",
        "assets/icons/status/effect_cold_feet.png",
    ],
    "techniques": [
        "assets/icons/techniques/tech_red_sun_scripture.png",
        "assets/icons/techniques/tech_hundred_blades_canon.png",
        "assets/icons/techniques/tech_still_moon_tide_scripture.png",
        "assets/icons/techniques/tech_unbroken_flesh_canon.png",
    ],
    "arts": [
        "assets/icons/arts/art_twin_flame_echo.png",
        "assets/icons/arts/art_swelling_tide_palm.png",
        "assets/icons/arts/art_sheathed_edge.png",
        "assets/icons/arts/art_harvest_bloom.png",
    ],
    "named_items": [
        "assets/icons/items/named_blade-edge-hiding-robe.png",
        "assets/icons/items/artifact_phi_kiem.png",
        "assets/icons/items/artifact_an.png",
        "assets/icons/items/artifact_ho_lo.png",
    ],
    "sects": [
        "assets/map/symbols/great_seat.png",
        "assets/map/symbols/minor_seat.png",
        "assets/map/symbols/sect_hall.png",
    ],
}

# Theme colours (ui_hud.json Rosewood Campaign Table)
BG_CANVAS = (24, 17, 13)
BG_ROSEWOOD = (42, 26, 18)
BG_PARCHMENT = (227, 212, 174)
BG_GREEN_TERRAIN = (72, 102, 62)
BG_TAN_TERRAIN = (203, 185, 146)
TEXT_BONE = (238, 226, 198)
TEXT_MUTED = (176, 160, 132)
ACCENT_BRASS = (201, 162, 90)


def load_json(path: str) -> Any:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for rel in (
        "assets/fonts/literata/literata_vf.ttf",
        "assets/fonts/cormorant_garamond/cormorant_garamond_vf.ttf",
    ):
        fp = os.path.join(ROOT, rel)
        if os.path.exists(fp):
            try:
                return ImageFont.truetype(fp, size)
            except Exception:
                pass
    return ImageFont.load_default()


def _checker(w: int, h: int, sq: int = 12) -> Image.Image:
    im = Image.new("RGB", (w, h), (38, 34, 30))
    dr = ImageDraw.Draw(im)
    for y in range(0, h, sq):
        for x in range(0, w, sq):
            if ((x // sq) + (y // sq)) % 2 == 0:
                dr.rectangle([x, y, x + sq - 1, y + sq - 1], fill=(56, 50, 44))
    return im


def _paste_rgba(dst: Image.Image, src: Image.Image, pos: tuple[int, int]) -> None:
    if src.mode == "RGBA":
        dst.paste(src, pos, src.getchannel("A"))
    else:
        dst.paste(src.convert("RGB"), pos)


def _draw_icon_row(
    canvas: Image.Image,
    y: int,
    label: str,
    meta: str,
    rel_path: str,
    font_lbl: ImageFont.ImageFont,
    font_sm: ImageFont.ImageFont,
) -> None:
    dr = ImageDraw.Draw(canvas)
    row_h = 152
    dr.rectangle([12, y, canvas.width - 13, y + row_h - 1], fill=(32, 23, 17), outline=(66, 48, 34))
    dr.text((24, y + 18), label, fill=TEXT_BONE, font=font_lbl)
    dr.text((24, y + 46), meta, fill=TEXT_MUTED, font=font_sm)

    full = os.path.join(ROOT, rel_path)
    if not os.path.exists(full):
        dr.text((280, y + 60), f"MISSING: {rel_path}", fill=(235, 110, 95), font=font_lbl)
        return

    im = Image.open(full)
    dr.text((24, y + 72), f"{im.size[0]}x{im.size[1]} {im.mode}", fill=ACCENT_BRASS, font=font_sm)

    chk = _checker(128, 128)
    im128 = im.resize((128, 128), Image.LANCZOS) if im.size != (128, 128) else im
    _paste_rgba(chk, im128, (0, 0))
    canvas.paste(chk, (280, y + 12))
    dr.text((280, y + 141), "128px", fill=TEXT_MUTED, font=font_sm)

    im48 = im.resize((48, 48), Image.LANCZOS)
    sw_r48 = Image.new("RGB", (68, 68), BG_ROSEWOOD)
    _paste_rgba(sw_r48, im48, (10, 10))
    canvas.paste(sw_r48, (434, y + 40))
    dr.text((442, y + 114), "48px wood", fill=TEXT_MUTED, font=font_sm)

    sw_p48 = Image.new("RGB", (68, 68), BG_PARCHMENT)
    _paste_rgba(sw_p48, im48, (10, 10))
    canvas.paste(sw_p48, (518, y + 40))
    dr.text((520, y + 114), "48px paper", fill=TEXT_MUTED, font=font_sm)

    im40 = im.resize((40, 40), Image.LANCZOS)
    sw_r40 = Image.new("RGB", (60, 60), BG_ROSEWOOD)
    _paste_rgba(sw_r40, im40, (10, 10))
    canvas.paste(sw_r40, (612, y + 44))
    dr.text((616, y + 114), "40px wood", fill=TEXT_MUTED, font=font_sm)

    sw_p40 = Image.new("RGB", (60, 60), BG_PARCHMENT)
    _paste_rgba(sw_p40, im40, (10, 10))
    canvas.paste(sw_p40, (688, y + 44))
    dr.text((690, y + 114), "40px paper", fill=TEXT_MUTED, font=font_sm)


def _make_terrain_patch(color: tuple[int, int, int], w: int, h: int) -> Image.Image:
    """Create a subtly textured map terrain swatch (green forest or tan paper)."""
    patch = Image.new("RGB", (w, h), color)
    dr = ImageDraw.Draw(patch)
    line_col = tuple(max(0, c - 14) for c in color)
    for off in range(14, h, 24):
        dr.arc([-20, off - 12, w + 20, off + 28], 190, 350, fill=line_col, width=1)
    return patch


def _draw_sect_row(
    canvas: Image.Image,
    y: int,
    label: str,
    meta: str,
    painting_rel: str | None,
    sym_rel: str,
    font_lbl: ImageFont.ImageFont,
    font_sm: ImageFont.ImageFont,
    sizes: tuple[int, int] = (64, 54),
) -> None:
    dr = ImageDraw.Draw(canvas)
    row_h = 160
    dr.rectangle([12, y, canvas.width - 13, y + row_h - 1], fill=(32, 23, 17), outline=(66, 48, 34))
    dr.text((22, y + 18), label[:28], fill=TEXT_BONE, font=font_lbl)
    dr.text((22, y + 46), meta[:34], fill=TEXT_MUTED, font=font_sm)

    if painting_rel and os.path.exists(os.path.join(ROOT, painting_rel)):
        p_im = Image.open(os.path.join(ROOT, painting_rel)).convert("RGB").resize((224, 126), Image.LANCZOS)
        canvas.paste(p_im, (262, y + 16))
    else:
        dr.rectangle([262, y + 16, 486, y + 142], fill=(42, 34, 28), outline=(72, 58, 46))
        dr.text((308, y + 70), "(generic baseline)", fill=TEXT_MUTED, font=font_sm)

    full_sym = os.path.join(ROOT, sym_rel)
    if not os.path.exists(full_sym):
        dr.text((510, y + 68), f"MISSING: {sym_rel}", fill=(235, 110, 95), font=font_lbl)
        return

    sym = Image.open(full_sym).convert("RGBA")
    dr.text((22, y + 74), f"{sym.size[0]}x{sym.size[1]} {sym.mode}", fill=ACCENT_BRASS, font=font_sm)

    # Native 128px on checkerboard
    chk = _checker(128, 128)
    _paste_rgba(chk, sym.resize((128, 128), Image.LANCZOS), (0, 0))
    canvas.paste(chk, (502, y + 16))

    big_px, small_px = sizes
    s_big = sym.resize((big_px, big_px), Image.LANCZOS)
    s_small = sym.resize((small_px, small_px), Image.LANCZOS)

    # Green terrain patch (e.g. 64px + 54px)
    green = _make_terrain_patch(BG_GREEN_TERRAIN, 176, 126)
    _paste_rgba(green, s_big, (18, 92 - big_px))
    _paste_rgba(green, s_small, (104, 92 - small_px))
    gdr = ImageDraw.Draw(green)
    gdr.text((30, 102), f"{big_px}px", fill=(235, 240, 225), font=font_sm)
    gdr.text((112, 102), f"{small_px}px", fill=(235, 240, 225), font=font_sm)
    canvas.paste(green, (646, y + 16))

    # Tan paper terrain patch (e.g. 64px + 54px)
    tan = _make_terrain_patch(BG_TAN_TERRAIN, 176, 126)
    _paste_rgba(tan, s_big, (18, 92 - big_px))
    _paste_rgba(tan, s_small, (104, 92 - small_px))
    tdr = ImageDraw.Draw(tan)
    tdr.text((30, 102), f"{big_px}px", fill=(45, 34, 24), font=font_sm)
    tdr.text((112, 102), f"{small_px}px", fill=(45, 34, 24), font=font_sm)
    canvas.paste(tan, (838, y + 16))


def _collect_items(
    category: str,
    batch_ids: list[str] | None = None,
    item_ids: list[str] | None = None,
) -> tuple[list[dict[str, Any]], str]:
    mf = os.path.join(MANIFEST_DIR, MANIFEST_FILE_FOR_CAT[category])
    data = load_json(mf)
    batches = data.get("batches", [])

    if item_ids:
        by_id: dict[str, dict[str, Any]] = {}
        for b in batches:
            sub = b.get("sub_category", b.get("category", category))
            if category in ("ui", "effects") and sub != category:
                continue
            for it in b.get("items", []):
                by_id[str(it["id"])] = it
                by_id[str(it["key"])] = it
        installed_cache: dict[str, dict[str, Any]] | None = None
        items: list[dict[str, Any]] = []
        for raw in item_ids:
            k = raw.strip()
            if k in by_id:
                items.append(by_id[k])
                continue
            if category == "arts":
                if installed_cache is None:
                    cl_path = os.path.join(ROOT, "assets", "data", "combat_library.json")
                    installed_cache = load_json(cl_path).get("arts", {}) if os.path.exists(cl_path) else {}
                rec = installed_cache.get(k, {})
                slug = k.replace("-", "_").lower()
                key = slug if slug.startswith("art_") else f"art_{slug}"
                target = f"assets/icons/arts/{key}.png"
                if os.path.exists(os.path.join(ROOT, target)):
                    items.append({
                        "id": k,
                        "key": key,
                        "name": str(rec.get("name", k)),
                        "hue_key": str(rec.get("element", "phys") or "phys"),
                        "target": target,
                    })
                    continue
            elif category == "named_items":
                if installed_cache is None:
                    nm_path = os.path.join(ROOT, "assets", "data", "items_named.json")
                    nm_list = load_json(nm_path).get("named", []) if os.path.exists(nm_path) else []
                    installed_cache = {str(x["id"]): x for x in nm_list if isinstance(x, dict) and "id" in x}
                rec = installed_cache.get(k, {})
                key = k if k.startswith("named_") else f"named_{k}"
                target = f"assets/icons/items/{key}.png"
                if os.path.exists(os.path.join(ROOT, target)):
                    items.append({
                        "id": k,
                        "key": key,
                        "name": str(rec.get("name", k)),
                        "family": str(rec.get("family", "")),
                        "target": target,
                    })
                    continue
            raise KeyError(f"Item id '{k}' not found in {mf}")
        return items, f"ids_{len(items)}"

    if not batch_ids:
        raise ValueError("Provide --batch, --batches, or --ids.")

    by_batch = {str(b["batch_id"]): b for b in batches}
    items = []
    for bid in batch_ids:
        if bid not in by_batch:
            raise KeyError(f"Batch '{bid}' not found in {mf}")
        items.extend(by_batch[bid]["items"])
    return items, "+".join(batch_ids)


def build_qc_sheet(
    category: str,
    batch_ids: list[str] | None = None,
    item_ids: list[str] | None = None,
    out_path: str | None = None,
    title: str | None = None,
) -> str:
    items, tag = _collect_items(category, batch_ids=batch_ids, item_ids=item_ids)
    baselines = [p for p in BASELINE_SAMPLES.get(category, []) if os.path.exists(os.path.join(ROOT, p))]

    font_hdr = load_font(22)
    font_sec = load_font(16)
    font_lbl = load_font(16)
    font_sm = load_font(13)

    is_sect = category == "sects"
    W = 1036 if is_sect else 780
    row_step = 168 if is_sect else 160
    header_h = 54
    sec_h = 32
    H = header_h + sec_h + len(baselines) * row_step + sec_h + len(items) * row_step + 24

    canvas = Image.new("RGB", (W, H), BG_CANVAS)
    dr = ImageDraw.Draw(canvas)
    hdr_text = title or f"QC Sheet · {category} · {tag} ({len(items)} items)"
    dr.text((16, 14), hdr_text, fill=ACCENT_BRASS, font=font_hdr)

    y = header_h
    dr.text((16, y + 6), "EXISTING BASELINE REFERENCE", fill=TEXT_MUTED, font=font_sec)
    y += sec_h
    for rel in baselines:
        name = os.path.splitext(os.path.basename(rel))[0]
        if is_sect:
            sz = (64, 54) if name == "great_seat" else (54, 46)
            _draw_sect_row(canvas, y, name, "baseline", None, rel, font_lbl, font_sm, sizes=sz)
        else:
            _draw_icon_row(canvas, y, name, "baseline", rel, font_lbl, font_sm)
        y += row_step

    dr.text((16, y + 6), f"INSTALLED ASSETS ({len(items)} items)", fill=ACCENT_BRASS, font=font_sec)
    y += sec_h
    for it in items:
        if is_sect:
            lbl = f"#{it['id']} {it['name']}"
            meta = f"{it['kind']} · {it['sect_name']}"
            sz = (64, 54) if it.get("kind") == "great_seat" else (54, 46)
            _draw_sect_row(canvas, y, lbl, meta, it.get("painting"), it["target"], font_lbl, font_sm, sizes=sz)
        else:
            lbl = f"{it['key']}"
            if category == "buffs_debuffs":
                meta = f"{it.get('name', '')} ({it.get('polarity', '')}/{it.get('element', '')})"
            elif category in ("named_items", "techniques") and it.get("rarity") and it.get("rarity_name"):
                sub_lbl = it.get("family", it.get("hue_key", ""))
                meta = f"R{it['rarity']} {it['rarity_name']} · {it.get('name', '')} ({sub_lbl})"
            else:
                meta = f"{it.get('name', '')} ({it.get('group', it.get('hue_key', it.get('family', '')))})"
            _draw_icon_row(canvas, y, lbl[:30], meta[:38], it["target"], font_lbl, font_sm)
        y += row_step

    os.makedirs(QC_DIR, exist_ok=True)
    dest = out_path or os.path.join(QC_DIR, f"qc_{category}_{tag}.png")
    os.makedirs(os.path.dirname(os.path.abspath(dest)), exist_ok=True)
    canvas.save(dest, optimize=True)
    return dest


def main() -> int:
    ap = argparse.ArgumentParser(description="Build visual QC comparison sheets for installed assets.")
    ap.add_argument("--category", required=True, choices=CATEGORIES)
    ap.add_argument("--batch", help="Single batch id from the category manifest.")
    ap.add_argument("--batches", help="Comma-separated batch ids from the category manifest.")
    ap.add_argument("--ids", help="Comma-separated item ids/keys from the category manifest.")
    ap.add_argument("--title", help="Optional header title for the QC image.")
    ap.add_argument("--out", help="Optional custom output PNG path.")
    args = ap.parse_args()

    batch_ids: list[str] | None = None
    item_ids: list[str] | None = None
    if args.ids:
        item_ids = [s.strip() for s in args.ids.split(",") if s.strip()]
    elif args.batches:
        batch_ids = [s.strip() for s in args.batches.split(",") if s.strip()]
    elif args.batch:
        batch_ids = [args.batch]
    else:
        ap.error("Provide --batch, --batches, or --ids.")

    dest = build_qc_sheet(args.category, batch_ids=batch_ids, item_ids=item_ids, out_path=args.out, title=args.title)
    print(f"Wrote QC sheet: {dest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
