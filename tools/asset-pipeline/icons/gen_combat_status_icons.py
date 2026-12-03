"""Generate and install all 16 backgroundless (true transparent RGBA) combat element buff
and debuff icons for FightChip HUD display.

Note on OpenAI gpt-image-2:
  gpt-image-2 rejects `background="transparent"` (HTTP 400 invalid_value), so each icon is generated
  on an opposing flat pure chroma-key ground (#00FF00 green, #FF00FF magenta, or #0000FF blue, chosen
  per icon to be 100% disjoint from its emblem palette) and cleanly chroma-keyed + despilled into a
  true transparent RGBA PNG (matching tools/asset-pipeline/icons/gen_buildings_and_gp_art.py).

Sources of truth:
  - assets/data/combat_engine.json  (BUFF: 8, DEBUFF: 8 -> 16 total)
  - assets/data/ui_hud.json         (fight_screen.element_colors)

Outputs:
  - Raw 1024x1024 masters (gitignored):
      tools/asset-pipeline/icons/ai/openai/status_cutout/<key>.png
  - Installed 128x128 RGBA icons (8 px transparent margin, 112x112 centered):
      assets/icons/status/<key>.png
  - Visual QC contact sheet:
      production/qa/evidence/combat-status-icons-qc.png

Usage (from repo root):
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py --dry
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py --only buff_fire,buff_wood,debuff_wood
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py --only buff_fire --force
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py --install-only
  python -I tools/asset-pipeline/icons/gen_combat_status_icons.py --qc-only
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
from typing import Dict, List, Tuple

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
RAW_DIR = os.path.join(HERE, "ai", "openai", "status_cutout")
GAME_DIR = os.path.join(ROOT, "assets", "icons", "status")
QC_PATH = os.path.join(ROOT, "production", "qa", "evidence", "combat-status-icons-qc.png")
COMBAT_ENGINE_JSON = os.path.join(ROOT, "assets", "data", "combat_engine.json")
UI_HUD_JSON = os.path.join(ROOT, "assets", "data", "ui_hud.json")

MODEL = "gpt-image-2"
QUALITY = "low"
SIZE = "1024x1024"
EST_COST_PER_IMAGE = 0.006  # USD estimate for gpt-image-2 1024x1024 quality="low"
BUDGET_CAP_USD = 0.37

# Canvas & trim constants
OUT_SIZE = 128
INNER_MAX = 112  # 8 px transparent margin on all 4 sides for FightChip circular halo & count plate
TRIM_ALPHA_THRESH = 16

CHROMA_META = {
    "green": {
        "name": "pure bright chroma-key green (#00FF00)",
        "avoid": "green or lime",
        "ideal_rgb": (0.0, 255.0, 0.0),
    },
    "magenta": {
        "name": "pure bright chroma-key magenta (#FF00FF)",
        "avoid": "magenta, hot pink, or fuchsia",
        "ideal_rgb": (255.0, 0.0, 255.0),
    },
    "blue": {
        "name": "pure bright chroma-key royal blue (#0000FF)",
        "avoid": "pure blue or cobalt blue",
        "ideal_rgb": (0.0, 0.0, 255.0),
    },
}

STYLE_BASE = (
    "A single bold, iconic combat status emblem for a Chinese cultivation (xianxia) RPG HUD, "
    "isolated floating painted symbol centered with generous empty margin on a completely flat, solid, "
    "uniform {chroma_name} background (strictly flat solid {chroma_name} edge-to-edge, ZERO gradients, "
    "ZERO lighting falloff, ZERO aura bleed onto the background, ZERO drop shadow on the background, "
    "ZERO {chroma_avoid} anywhere inside the emblem). "
    "Subject: {subject}. Palette anchored on {palette}. "
    "{polarity_cue} "
    "Refined semi-realistic hand-painted concept art with a vibrant glowing luminous core, rich saturated colour, "
    "and a crisp, clean, solid dark charcoal-ink outer contour rim around the entire silhouette so it pops cleanly "
    "at 32x32 pixels on both dark rosewood and pale parchment with sharp, clean outer edges against the flat chroma ground. "
    "Centred, bold chunky silhouette filling about 76% of the square with generous solid chroma margin on all four sides. "
    "Minimal detail, one unmistakable focal shape. "
    "STRICTLY NO square box, NO circle frame, NO ring border, NO medallion, NO badge plaque, NO dark backdrop, "
    "NO vignette, NO drop shadow, NO text, NO letters, NO Chinese characters, NO numbers, NO arrows, NO watermark."
)

BUFF_CUE = (
    "Uplifting, intact, harmonious, bright radiant silhouette expressing positive empowerment or serene protection "
    "purely through graceful ascending form and vivid inner light."
)

DEBUFF_CUE = (
    "Hostile, fractured, binding, draining, or ominous affliction silhouette expressing harm or impairment "
    "purely through jagged, cracked, piercing, tangled, or downward-pressing form and intense contrast."
)

# Exact 16 specs: (key, group, polarity, chroma_key, palette_desc, subject_desc)
SPECS: List[Tuple[str, str, str, str, str, str]] = [
    # ---- a) 8 Element Buffs (combat_engine.json BUFF) ----
    (
        "buff_fire",
        "buff",
        "buff",
        "green",
        "blazing vermilion-orange (#FF7A1A) and incandescent solar gold with white-hot core",
        "a radiant rising phoenix-flame crest with symmetrical sweeping upward tongues of pure solar fire and golden embers",
    ),
    (
        "buff_water",
        "buff",
        "buff",
        "green",
        "luminous sapphire-azure (#2A50E0) and gleaming sky-cyan water highlights",
        "a luminous surging tidal crest curling gracefully around a glowing orb of pure flowing spirit water",
    ),
    (
        "buff_earth",
        "buff",
        "buff",
        "green",
        "rich ochre-gold (#B47A40), warm amber-brass ridges, and solid stone highlights",
        "a solid upright layered mountain-shield bastion emblem forged of carved golden-ochre stone peaks",
    ),
    (
        "buff_metal",
        "buff",
        "buff",
        "green",
        "gleaming pale-silver white (#FFFFFF) and burnished pale-gold metallic specular sheen",
        "twin crossed razor-keen jian sword-blades gleaming with a bright four-point star glint at their crossing",
    ),
    (
        "buff_wood",
        "buff",
        "buff",
        "magenta",
        "vibrant emerald-jade (#22B07A) and luminous spring-gold leaf veins",
        "a vibrant sprouting jade lotus-leaf and ascending living vine emblem brimming with fresh vitality glow",
    ),
    (
        "buff_thunder",
        "buff",
        "buff",
        "green",
        "crackling electric violet (#B060FF) and blinding lavender-white lightning core",
        "a bold upright forked lightning-bolt crest crackling with focused bright electric sparks",
    ),
    (
        "buff_wind",
        "buff",
        "buff",
        "magenta",
        "luminous pale-mint celadon (#B5F5E0) and crisp jade-white air streaks",
        "a sweeping aerodynamic gale wing and graceful spiraling wind-feather crest surging forward",
    ),
    (
        "buff_dark",
        "buff",
        "buff",
        "green",
        "deep royal indigo-amethyst (#8A3AB8) with a luminous silver-violet rim glow",
        "an elusive shadowy crescent eclipse wisp cradling a serene silver-violet phantom moon gleam",
    ),
    # ---- b) 8 Element Debuffs (combat_engine.json DEBUFF) ----
    (
        "debuff_fire",
        "debuff",
        "debuff",
        "green",
        "searing fiery vermilion (#FF7A1A), scorched ember-crimson, and molten black-cracked crust",
        "a jagged searing cracked ember flame dripping molten sparks with a fierce burning hostility",
    ),
    (
        "debuff_earth",
        "debuff",
        "debuff",
        "green",
        "heavy cracked ochre-brown (#B47A40), dark umber rock, and dusty amber fissure glow",
        "a heavy jagged cracked stone weight boulder shedding blinding swirling dust grit downward",
    ),
    (
        "debuff_metal",
        "debuff",
        "debuff",
        "green",
        "cold gleaming silver-white (#FFFFFF) steel split by a blazing crimson-gold fissure",
        "a shattered and pierced silver armor plate cracked open by a sharp glowing red-gold rent",
    ),
    (
        "debuff_wood",
        "debuff",
        "debuff",
        "blue",
        "venomous toxic jade-green (#22B07A), acid-lime sheen, and sinister dark-purple poison tint",
        "a venomous coiled thorn-fang dripping a heavy luminous drop of corrosive jade-purple poison",
    ),
    (
        "debuff_ice",
        "debuff",
        "debuff",
        "green",
        "razor-sharp pale frost-cyan (#C8F8FF), deep glacier-blue core, and icy white glints",
        "a jagged asymmetric frost-crystal spike shard locking and freezing a pale swirl of chilled qi",
    ),
    (
        "debuff_thunder",
        "debuff",
        "debuff",
        "green",
        "hostile jagged electric violet (#B060FF), stark white fracture core, and dark storm-purple contour",
        "a violently fractured erratic lightning shock crackle splintering inward like a shattered nerve",
    ),
    (
        "debuff_wind",
        "debuff",
        "debuff",
        "magenta",
        "sickly muted pale-mint (#B5F5E0) and dark storm-slate swirling streaks",
        "a torn tangled ragged wind vortex twisting downward into jagged disrupted eddies",
    ),
    (
        "debuff_dark",
        "debuff",
        "debuff",
        "green",
        "devouring dark-magenta (#C02CA8), obsidian black-violet, and ominous crimson-amethyst glare",
        "a devouring shadowy obsidian void maw and sinister narrowed curse-eye pulling dark energy inward",
    ),
]


def verify_against_combat_engine() -> None:
    """Assert SPECS matches assets/data/combat_engine.json BUFF and DEBUFF exactly (16 total)."""
    with open(COMBAT_ENGINE_JSON, encoding="utf-8") as f:
        data = json.load(f)
    expected = [f"buff_{k}" for k in data["BUFF"].keys()] + [f"debuff_{k}" for k in data["DEBUFF"].keys()]
    actual = [s[0] for s in SPECS]
    if set(expected) != set(actual) or len(expected) != len(actual):
        missing = sorted(set(expected) - set(actual))
        extra = sorted(set(actual) - set(expected))
        raise RuntimeError(f"Spec mismatch vs combat_engine.json! missing={missing} extra={extra}")
    for key, _group, _polarity, chroma_key, _, _ in SPECS:
        if chroma_key not in CHROMA_META:
            raise RuntimeError(f"Invalid chroma_key={chroma_key} for {key}")


def build_prompt(spec: Tuple[str, str, str, str, str, str]) -> str:
    _, _, polarity, chroma_key, palette, subject = spec
    cue = BUFF_CUE if polarity == "buff" else DEBUFF_CUE
    cm = CHROMA_META[chroma_key]
    return STYLE_BASE.format(
        chroma_name=cm["name"],
        chroma_avoid=cm["avoid"],
        subject=subject,
        palette=palette,
        polarity_cue=cue,
    )


def call_openai_image(prompt: str) -> Tuple[dict, bool]:
    """Call OpenAI /v1/images/generations with gpt-image-2 low quality, falling back without output_format if rejected."""
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")

    include_output_format = True
    last_err = None
    for attempt in range(4):
        payload = {
            "model": MODEL,
            "prompt": prompt,
            "n": 1,
            "size": SIZE,
            "quality": QUALITY,
            "background": "opaque",
        }
        if include_output_format:
            payload["output_format"] = "png"

        body = json.dumps(payload).encode("utf-8")
        req = urllib.request.Request(
            "https://api.openai.com/v1/images/generations",
            data=body,
            headers={
                "Authorization": "Bearer " + api_key,
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=600) as resp:
                return json.load(resp), include_output_format
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:500]
            last_err = f"HTTP {e.code}: {err_body}"
            if e.code == 400 and include_output_format and "output_format" in err_body:
                include_output_format = False
                continue
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            raise RuntimeError(last_err)
    raise RuntimeError(last_err or "unknown error")


_api_counter_lock = threading.Lock()
_api_calls_made = 0


def paint_one(spec: Tuple[str, str, str, str, str, str], force: bool = False) -> Tuple[str, str]:
    """Generate a raw 1024x1024 master PNG if missing (or when force=True)."""
    global _api_calls_made
    key = spec[0]
    raw_path = os.path.join(RAW_DIR, f"{key}.png")
    if not force and os.path.exists(raw_path):
        return key, "skip"

    prompt = build_prompt(spec)
    resp, used_fmt = call_openai_image(prompt)
    with _api_counter_lock:
        _api_calls_made += 1

    b64 = resp["data"][0]["b64_json"]
    os.makedirs(RAW_DIR, exist_ok=True)
    with open(raw_path, "wb") as f:
        f.write(base64.b64decode(b64))

    meta = {
        "key": key,
        "group": spec[1],
        "polarity": spec[2],
        "chroma_key": spec[3],
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "background": "opaque",
        "output_format_sent": "png" if used_fmt else None,
        "prompt": prompt,
        "usage": resp.get("usage"),
    }
    with open(os.path.join(RAW_DIR, f"{key}-meta.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=2)
    return key, "ok"


def _chroma_matte(raw_im: Image.Image, chroma_key: str) -> Tuple[np.ndarray, dict]:
    """Key out flat chroma background (#00FF00 / #FF00FF / #0000FF) with edge-localized despill.
    Preserves native transparency if the source already has transparent corners.
    """
    arr = np.asarray(raw_im.convert("RGBA")).astype(np.float32)
    orig_alpha = arr[..., 3]
    corners_orig = [
        int(orig_alpha[0, 0]),
        int(orig_alpha[0, -1]),
        int(orig_alpha[-1, 0]),
        int(orig_alpha[-1, -1]),
    ]
    if max(corners_orig) < 16:
        return arr.clip(0, 255).astype(np.uint8), {"native_transparent": True, "bg_rgb": None}

    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]

    # Sample 16x16 patches in all 4 corners to measure actual background chroma color
    patches = np.concatenate(
        [
            arr[:16, :16, :3].reshape(-1, 3),
            arr[:16, -16:, :3].reshape(-1, 3),
            arr[-16:, :16, :3].reshape(-1, 3),
            arr[-16:, -16:, :3].reshape(-1, 3),
        ],
        axis=0,
    )
    bg_rgb = np.median(patches, axis=0)
    dist = np.sqrt(
        (r - bg_rgb[0]) ** 2 + (g - bg_rgb[1]) ** 2 + (b - bg_rgb[2]) ** 2
    )

    if chroma_key == "green":
        key = g - np.maximum(r, b)
    elif chroma_key == "magenta":
        key = np.minimum(r, b) - g
    elif chroma_key == "blue":
        key = b - np.maximum(r, g)
    else:
        raise ValueError(f"Unsupported chroma_key: {chroma_key}")

    # Smooth alpha from chroma excess (matching gen_buildings_and_gp_art.py / cut_kit.py)
    alpha_chroma = np.clip(1.0 - (key - 34.0) / 62.0, 0.0, 1.0)
    # Also catch subtle shaded chroma pixels very close to the measured corner bg_rgb
    alpha_dist = np.clip((dist - 28.0) / 36.0, 0.0, 1.0)

    # Combine: anything clearly matching the chroma key becomes transparent
    alpha = np.minimum(alpha_chroma, np.where(key > 24.0, alpha_dist, 1.0))

    # Edge-aware despill: clean up chroma tint on semi-transparent fringe AND 2px inward border adjacent to bg
    bg_mask = Image.fromarray(((alpha < 0.92).astype(np.uint8) * 255), mode="L")
    edge_band = np.asarray(bg_mask.filter(ImageFilter.MaxFilter(5))) > 0

    out_rgb = arr[..., :3].copy()
    if chroma_key == "green":
        excess = np.maximum(0.0, g - np.maximum(r, b))
        out_rgb[..., 1] = np.where(edge_band, g - excess * 0.96, g)
    elif chroma_key == "magenta":
        # Despill both R and B toward G along anti-aliased magenta boundary
        target = np.minimum(r, b)
        excess = np.maximum(0.0, target - g)
        out_rgb[..., 0] = np.where(edge_band, r - excess * 0.92, r)
        out_rgb[..., 2] = np.where(edge_band, b - excess * 0.92, b)
    elif chroma_key == "blue":
        excess = np.maximum(0.0, b - np.maximum(r, g))
        out_rgb[..., 2] = np.where(edge_band, b - excess * 0.96, b)

    # Zero out faint background dust
    alpha_u8 = (alpha * 255.0).clip(0, 255)
    alpha_u8 = np.where(alpha_u8 < 22.0, 0.0, alpha_u8)

    rgba = np.dstack([out_rgb, alpha_u8]).clip(0, 255).astype(np.uint8)
    return rgba, {
        "native_transparent": False,
        "bg_rgb": [round(float(x), 1) for x in bg_rgb],
    }


def postprocess_and_install(spec: Tuple[str, str, str, str, str, str]) -> dict:
    """Chroma-key + despill, verify transparency, trim bbox (alpha > 16), scale with LANCZOS into 112x112 on 128x128 RGBA."""
    key, _, _, chroma_key, _, _ = spec
    raw_path = os.path.join(RAW_DIR, f"{key}.png")
    dst_path = os.path.join(GAME_DIR, f"{key}.png")
    if not os.path.exists(raw_path):
        raise FileNotFoundError(f"Missing raw master: {raw_path}")

    raw_im = Image.open(raw_path).convert("RGBA")
    rgba, matte_info = _chroma_matte(raw_im, chroma_key)
    alpha = rgba[..., 3]

    keyed_alpha_min = int(alpha.min())
    keyed_corners = [
        int(alpha[0, 0]),
        int(alpha[0, -1]),
        int(alpha[-1, 0]),
        int(alpha[-1, -1]),
    ]
    keyed_corner_max = max(keyed_corners)

    ys, xs = np.nonzero(alpha > TRIM_ALPHA_THRESH)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"{key}: image is completely transparent after matting!")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = Image.fromarray(rgba[y0:y1, x0:x1], mode="RGBA")
    cw, ch = cropped.size

    scale = INNER_MAX / float(max(cw, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = cropped.resize((nw, nh), Image.LANCZOS)

    # Clean up ultra-faint halo alpha after LANCZOS downscale
    ra = np.asarray(resized).copy()
    ra[..., 3] = np.where(ra[..., 3] < 12, 0, ra[..., 3])
    resized = Image.fromarray(ra, mode="RGBA")

    canvas = Image.new("RGBA", (OUT_SIZE, OUT_SIZE), (0, 0, 0, 0))
    ox = (OUT_SIZE - nw) // 2
    oy = (OUT_SIZE - nh) // 2
    canvas.paste(resized, (ox, oy), resized)

    os.makedirs(GAME_DIR, exist_ok=True)
    canvas.save(dst_path, "PNG")

    out_arr = np.asarray(canvas)
    out_alpha = out_arr[..., 3]
    out_corners = [
        int(out_alpha[0, 0]),
        int(out_alpha[0, -1]),
        int(out_alpha[-1, 0]),
        int(out_alpha[-1, -1]),
    ]
    opaque_frac = float((out_alpha > 16).sum()) / float(OUT_SIZE * OUT_SIZE)
    return {
        "key": key,
        "chroma_key": chroma_key,
        "bg_rgb": matte_info["bg_rgb"],
        "keyed_alpha_min": keyed_alpha_min,
        "keyed_corner_max": keyed_corner_max,
        "crop_size": (cw, ch),
        "placed_size": (nw, nh),
        "out_size": canvas.size,
        "out_mode": canvas.mode,
        "out_alpha_min": int(out_alpha.min()),
        "out_corner_max": max(out_corners),
        "opaque_frac": round(opaque_frac, 3),
    }


def _load_font(size: int):
    for name in ("arial.ttf", "DejaVuSans.ttf", "segoeui.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except Exception:
            pass
    try:
        return ImageFont.load_default(size=size)
    except Exception:
        return ImageFont.load_default()


def build_qc_contact_sheet() -> str:
    """Build production/qa/evidence/combat-status-icons-qc.png showing ALL 16 element buff & debuff icons grouped by:
    Element Buffs (8) and Element Debuffs (8).
    Each cell displays: 64px on dark rosewood (#1B130E), 32px on dark rosewood (#1B130E),
    32px on parchment (#ECE5D3), and a clear label.
    """
    font_title = _load_font(22)
    font_sec = _load_font(17)
    font_lbl = _load_font(12)
    font_sub = _load_font(10)

    bg_sheet = (18, 13, 10)        # deep walnut sheet surround
    bg_rosewood = (27, 19, 14)     # #1B130E exact dark rosewood
    bg_parchment = (236, 229, 211) # #ECE5D3 exact parchment
    col_gold = (232, 217, 181)     # bone/gold text
    col_muted = (176, 158, 130)
    col_buff = (91, 214, 107)      # #5BD66B
    col_debuff = (229, 56, 79)     # #E5384F
    col_card = (38, 28, 22)
    col_card_border = (86, 66, 50)

    cols = 4
    cell_w = 186
    cell_h = 114
    gap_x = 12
    gap_y = 12
    pad = 24
    sec_hdr_h = 34
    sec_gap = 20

    groups = [
        ("1. Element Buffs (8)", [s for s in SPECS if s[1] == "buff"]),
        ("2. Element Debuffs (8)", [s for s in SPECS if s[1] == "debuff"]),
    ]

    sheet_w = pad * 2 + cols * cell_w + (cols - 1) * gap_x
    header_h = 56
    total_h = pad + header_h
    for _, items in groups:
        rows = (len(items) + cols - 1) // cols
        total_h += sec_hdr_h + rows * cell_h + max(0, rows - 1) * gap_y + sec_gap
    total_h += pad

    sheet = Image.new("RGB", (sheet_w, total_h), bg_sheet)
    draw = ImageDraw.Draw(sheet)

    draw.text(
        (pad, pad),
        "Combat Element Buffs & Debuffs — 16 Backgroundless RGBA Icons QC",
        fill=col_gold,
        font=font_title,
    )
    draw.text(
        (pad, pad + 28),
        "Each cell: 64px on Rosewood (#1B130E)  |  32px on Rosewood (#1B130E)  |  32px on Parchment (#ECE5D3)   —   128x128 RGBA",
        fill=col_muted,
        font=font_lbl,
    )

    y = pad + header_h
    for title, items in groups:
        draw.text((pad, y + 6), title, fill=col_gold, font=font_sec)
        draw.line((pad, y + 28, sheet_w - pad, y + 28), fill=col_card_border, width=1)
        y += sec_hdr_h

        for idx, (key, _grp, polarity, _, _, _) in enumerate(items):
            r = idx // cols
            c = idx % cols
            cx = pad + c * (cell_w + gap_x)
            cy = y + r * (cell_h + gap_y)

            draw.rounded_rectangle(
                (cx, cy, cx + cell_w - 1, cy + cell_h - 1),
                radius=6,
                fill=col_card,
                outline=col_card_border,
                width=1,
            )

            accent = col_buff if polarity == "buff" else col_debuff
            draw.rectangle((cx + 6, cy + 7, cx + 10, cy + 21), fill=accent)

            draw.text((cx + 15, cy + 7), key, fill=col_gold, font=font_lbl)

            icon_path = os.path.join(GAME_DIR, f"{key}.png")
            if os.path.exists(icon_path):
                ic = Image.open(icon_path).convert("RGBA")
                ic64 = ic.resize((64, 64), Image.LANCZOS)
                ic32 = ic.resize((32, 32), Image.LANCZOS)

                # Tile 1: 64px on dark rosewood (#1B130E)
                t1x, t1y = cx + 8, cy + 28
                tile64 = Image.new("RGB", (72, 72), bg_rosewood)
                tile64.paste(ic64, (4, 4), ic64)
                sheet.paste(tile64, (t1x, t1y))
                draw.rectangle((t1x, t1y, t1x + 71, t1y + 71), outline=(66, 50, 38), width=1)
                draw.text((t1x + 20, t1y + 73), "64px", fill=col_muted, font=font_sub)

                # Tile 2: 32px on dark rosewood (#1B130E)
                t2x, t2y = cx + 88, cy + 28
                tile32d = Image.new("RGB", (42, 42), bg_rosewood)
                tile32d.paste(ic32, (5, 5), ic32)
                sheet.paste(tile32d, (t2x, t2y))
                draw.rectangle((t2x, t2y, t2x + 41, t2y + 41), outline=(66, 50, 38), width=1)
                draw.text((t2x + 4, t2y + 45), "32 dark", fill=col_muted, font=font_sub)

                # Tile 3: 32px on parchment (#ECE5D3)
                t3x, t3y = cx + 136, cy + 28
                tile32l = Image.new("RGB", (42, 42), bg_parchment)
                tile32l.paste(ic32, (5, 5), ic32)
                sheet.paste(tile32l, (t3x, t3y))
                draw.rectangle((t3x, t3y, t3x + 41, t3y + 41), outline=(145, 132, 112), width=1)
                draw.text((t3x + 2, t3y + 45), "32 paper", fill=col_muted, font=font_sub)
            else:
                draw.text((cx + 12, cy + 48), "MISSING", fill=col_debuff, font=font_lbl)

        rows = (len(items) + cols - 1) // cols
        y += rows * cell_h + max(0, rows - 1) * gap_y + sec_gap

    os.makedirs(os.path.dirname(QC_PATH), exist_ok=True)
    sheet.save(QC_PATH, "PNG")
    return QC_PATH


def parse_args(argv: List[str]) -> argparse.Namespace:
    ap = argparse.ArgumentParser(description="Generate & install 16 transparent combat element buff/debuff icons via OpenAI gpt-image-2.")
    ap.add_argument("--only", default="", help="Comma-separated list of icon keys to generate/process.")
    ap.add_argument("--dry", action="store_true", help="Validate specs and print estimated cost without API calls.")
    ap.add_argument("--force", action="store_true", help="Repaint selected keys even if raw master already exists.")
    ap.add_argument("--install-only", action="store_true", help="Skip OpenAI API calls; only post-process, install, and build QC sheet.")
    ap.add_argument("--qc-only", action="store_true", help="Skip API calls and install; only rebuild the 16-icon QC contact sheet.")
    ap.add_argument("--workers", type=int, default=8, help="ThreadPoolExecutor concurrency (default 8).")
    return ap.parse_args(argv)


def main(argv: List[str] | None = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)
    verify_against_combat_engine()

    if args.qc_only:
        print(f"Verified {len(SPECS)} specs against combat_engine.json (8 buffs, 8 debuffs).")
        qc = build_qc_contact_sheet()
        print(f"Wrote QC contact sheet: {qc}")
        return 0

    spec_map: Dict[str, Tuple[str, str, str, str, str, str]] = {s[0]: s for s in SPECS}
    if args.only.strip():
        keys = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in keys if k not in spec_map]
        if unknown:
            raise SystemExit(f"Unknown keys in --only: {unknown}")
        selected = [spec_map[k] for k in keys]
    else:
        selected = list(SPECS)

    to_generate = [
        s for s in selected if args.force or not os.path.exists(os.path.join(RAW_DIR, f"{s[0]}.png"))
    ]
    est_cost = len(to_generate) * EST_COST_PER_IMAGE
    print(f"Verified {len(SPECS)} specs against combat_engine.json (8 buffs, 8 debuffs).")
    print(f"Selected: {len(selected)} | To generate via API: {len(to_generate)} | Est. cost: ${est_cost:.3f} (cap ${BUDGET_CAP_USD:.2f})")

    if args.dry:
        for sample_key in ("buff_fire", "buff_wood", "debuff_wood"):
            if sample_key in spec_map:
                print(f"\n--- Sample prompt ({sample_key}) ---\n{build_prompt(spec_map[sample_key])}")
        return 0

    if not args.install_only and to_generate:
        t0 = time.time()
        errors: List[Tuple[str, str]] = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
            futs = {ex.submit(paint_one, s, args.force): s[0] for s in to_generate}
            done = 0
            for fut in concurrent.futures.as_completed(futs):
                k = futs[fut]
                done += 1
                try:
                    _, status = fut.result()
                    print(f"[{done:02d}/{len(to_generate):02d}] {k}: {status}", flush=True)
                except Exception as exc:
                    print(f"[{done:02d}/{len(to_generate):02d}] {k}: ERROR {exc}", flush=True)
                    errors.append((k, str(exc)))
        elapsed = time.time() - t0
        print(
            f"Generation done in {elapsed:.1f}s | API calls made: {_api_calls_made} | "
            f"Est. run cost: ${_api_calls_made * EST_COST_PER_IMAGE:.3f} | Errors: {len(errors)}",
            flush=True,
        )
        if errors:
            for k, msg in errors:
                print(f"  FAILED {k}: {msg}", file=sys.stderr)
            return 1

    install_targets = [s for s in selected if os.path.exists(os.path.join(RAW_DIR, f"{s[0]}.png"))]
    reports = []
    warnings = []
    for spec in install_targets:
        rep = postprocess_and_install(spec)
        reports.append(rep)
        if rep["keyed_alpha_min"] > 0 or rep["keyed_corner_max"] > 16:
            warnings.append(
                f"{rep['key']}: keyed transparency suspect (alpha_min={rep['keyed_alpha_min']}, corner_max={rep['keyed_corner_max']}, bg_rgb={rep['bg_rgb']})"
            )
        if rep["out_size"] != (OUT_SIZE, OUT_SIZE) or rep["out_mode"] != "RGBA" or rep["out_corner_max"] > 0:
            warnings.append(
                f"{rep['key']}: installed check failed (size={rep['out_size']}, mode={rep['out_mode']}, corner_max={rep['out_corner_max']})"
            )
        if rep["opaque_frac"] > 0.72 or rep["opaque_frac"] < 0.08:
            warnings.append(
                f"{rep['key']}: unusual opaque_frac={rep['opaque_frac']} (crop={rep['crop_size']}, bg_rgb={rep['bg_rgb']})"
            )

    print(f"Installed {len(reports)}/{len(selected)} icons to {GAME_DIR}.")
    if warnings:
        print("WARNINGS:")
        for w in warnings:
            print("  !", w)
    else:
        print("All installed icons passed transparency, 128x128 RGBA, and corner-alpha checks.")

    qc = build_qc_contact_sheet()
    print(f"Wrote QC contact sheet: {qc}")

    os.makedirs(RAW_DIR, exist_ok=True)
    summary_path = os.path.join(RAW_DIR, "_last_run_report.json")
    with open(summary_path, "w", encoding="utf-8") as f:
        json.dump(
            {
                "api_calls_this_run": _api_calls_made,
                "est_cost_this_run_usd": round(_api_calls_made * EST_COST_PER_IMAGE, 4),
                "installed_count": len(reports),
                "warnings": warnings,
                "icons": reports,
            },
            f,
            indent=2,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
