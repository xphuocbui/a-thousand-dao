"""Generate and install all 41 visual assets for the EU4-style Province Buildings & Great Projects redesign.

Assets produced:
  1. 21 Province Building Icons:
     - Raw masters:  tools/asset-pipeline/icons/ai/openai/buildings/<kind>.png (1024x1024, gitignored)
     - Installed:    assets/icons/buildings/<kind>.png (128x128 RGBA with unified 3px antique-brass beveled border)
  2. 10 Great Project Panoramic Banner Illustrations:
     - Raw masters:  tools/asset-pipeline/icons/ai/openai/gp_banners/<kind>.png (1536x1024, gitignored)
     - Installed:    assets/illustrations/great_projects/<kind>.png (640x256 RGB, center-cropped 2.5:1)
  3. 10 Great Project Far-Map Woodblock Landmark Symbols (Style G):
     - Raw masters:  tools/asset-pipeline/icons/ai/openai/gp_symbols/gp_<kind>.png (1024x1024 RGBA transparent, gitignored)
     - Installed:    assets/map/symbols/gp_<kind>.png (128x128 RGBA, trimmed & centered with ~10% padding)
  4. Combined Visual QC Contact Sheet:
     - production/qa/evidence/buildings-and-gp-art-qc.png

Usage (repo root):
  python -I tools/asset-pipeline/icons/gen_buildings_and_gp_art.py [--dry] [--set all|buildings|gp_banners|gp_symbols]
                                                                   [--only k1,k2] [--install-only] [--qc-only]
"""

import argparse
import base64
import concurrent.futures
import json
import os
import sys
import time
import urllib.error
import urllib.request

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))

RAW_BUILDINGS = os.path.join(HERE, "ai", "openai", "buildings")
RAW_GP_BANNERS = os.path.join(HERE, "ai", "openai", "gp_banners")
RAW_GP_SYMBOLS = os.path.join(HERE, "ai", "openai", "gp_symbols")

OUT_BUILDINGS = os.path.join(ROOT, "assets", "icons", "buildings")
OUT_GP_BANNERS = os.path.join(ROOT, "assets", "illustrations", "great_projects")
OUT_GP_SYMBOLS = os.path.join(ROOT, "assets", "map", "symbols")
QC_SHEET_PATH = os.path.join(ROOT, "production", "qa", "evidence", "buildings-and-gp-art-qc.png")

MODEL = "gpt-image-2"

BUILDING_STYLE = (
    "A refined semi-realistic painted architectural icon for a historical East Asian cultivation (xianxia) "
    "grand-strategy game (like Europa Universalis IV building icons reimagined in antique gilded brass, warm "
    "carved stone, rich timber, and deep royal ink-blue enamel tones). Seen from a crisp elevated three-quarter "
    "view, one bold architectural focal subject centered in the square against a deep ink-blue twilight sky "
    "background (#0E224A) with gentle directional warm golden light from the upper left: %s. "
    "Painterly brushwork matching refined classical strategy UI icons, crisp edges, strong value contrast so "
    "the building reads instantly at 48 pixels. Full-bleed edge-to-edge square illustration: NO border, NO frame, "
    "NO circular medallion, NO margin, NO text, NO letters, NO Chinese characters, NO numbers, NO seals, NO watermark."
)

BUILDINGS = [
    ("mine_works", "a timber mine shaft mouth built into a rugged rocky cliff with glowing jade-blue spirit-ore veins and a loaded wooden ore cart on rails"),
    ("hunting_lodge", "a mountain wood-and-tile hunter pavilion with curved eaves, recurve bows on a rack, glowing warm lanterns, and misty mountain pines"),
    ("spirit_fields", "terraced glowing jade-green spirit herb paddies stepping down a slope with carved stone irrigation channels and gentle luminous mist"),
    ("vein_dressing", "a carved stone spirit-vein aqueduct and white-jade sluice gate channelling a glowing ribbon of pale azure qi mist"),
    ("road", "a paved imperial stone post-road winding cleanly past a carved stone milestone marker and a windswept mountain pine"),
    ("caravan_post", "a walled roadside courier inn with glowing red lanterns, a grand tiled courtyard archway, and loaded wooden pack carts"),
    ("landing", "a carved stone river wharf with a moored wooden spirit-boat, a timber cargo crane, and a weathered pier over deep water"),
    ("storehouse", "a heavy tiled stone-and-timber imperial warehouse with thick masonry walls and iron-bound double timber doors"),
    ("market_hall", "an ornate two-story East Asian market pavilion with colourful fabric awning stalls, hanging warm lanterns, and a flagged stone plaza"),
    ("granary", "cylindrical clay-and-timber imperial grain silos with curved dark-tile eaves and stacked burlap grain sacks at the entrance"),
    ("warding_wall", "a crenellated stone city rampart with a tiled watchtower and faint glowing golden geometric formation glyphs carved on the masonry"),
    ("gathering_array", "a circular carved stone plaza inlaid with glowing golden-jade concentric spirit-gathering geometric rings and four corner stone pillars"),
    ("spirit_grove", "an ancient luminous spirit tree with radiant jade-gold foliage, hanging jade charms, and a small carved stone shrine bench beneath it"),
    ("qi_channel", "a carved white-jade conduit trough on stone piers carrying a glowing luminous stream of azure spiritual mist"),
    ("alchemy_hall", "a tiled pill-refining pavilion centered on a gleaming three-legged bronze tripod cauldron rising with golden herbal steam"),
    ("artifact_forge", "a timber-and-stone smithing hall with a glowing crimson spirit-hearth furnace, a heavy anvil, and a suspended luminous jade-forged blade"),
    ("talisman_hall", "a quiet scholar-cultivator workshop interior featuring a vermilion brush stand, glowing golden paper talisman strips, and a dark lacquer desk"),
    ("formation_hall", "an octagonal timber-and-stone pavilion centered on floating antique-brass astrolabe rings and engraved glowing array plates"),
    ("scripture_pavilion", "a tall multi-tiered timber library pavilion with upturned eaves glowing warmly with rows of scrolls and jade slips visible inside"),
    ("meditation_chamber", "a serene cliffside stone quiet-room with a smoking bronze incense brazier, a woven lotus cushion, and calm silver-blue moonlight"),
    ("recruitment_hall", "a grand cultivation sect outer gatehouse with broad stone steps, twin flaming bronze braziers, and an ornate carved tiled archway"),
]

GP_BANNER_STYLE = (
    "A dramatic wide panoramic East Asian cultivation (xianxia) architectural landscape painting for a grand-strategy "
    "monument header banner (inspired by Europa Universalis IV Great Project monument banners). Rich twilight and "
    "golden-hour atmospheric lighting, painterly ink-and-gold classical brushwork, monumental awe-inspiring sense of "
    "scale, sweeping horizon. Compose the primary monumental architecture cleanly inside the central horizontal band "
    "of the canvas (with dramatic open sky in the upper fifth and a darker, shadowed atmospheric foreground across "
    "the lower third so UI medallions overlaid along the bottom read crisply): %s. "
    "Full-bleed painting edge-to-edge: NO text, NO letters, NO Chinese characters, NO calligraphy, NO red seals, "
    "NO borders, NO frames, NO watermarks."
)

GP_BANNERS = [
    ("tu_linh_dai_tran", "colossal concentric golden-jade spirit-gathering formation spires and carved obelisk rings towering over an ancient mountain capital bathed in swirling golden qi light"),
    ("linh_mach_cu", "a monumental white-jade spirit-vein aqueduct and grand multi-arched stone canal spanning misty mountain river valleys with luminous azure spiritual water"),
    ("linh_dien", "vast sweeping mountainside terraces of radiant emerald-jade spirit-herb gardens stepping up dramatic slopes beneath glowing golden cloud mist and tiered pavilions"),
    ("thien_the", "a dizzying marble-and-cloud stairway of ten thousand steps winding up sheer misty mountain cliffs through lantern-lit stone archways and sky-bridges toward a golden summit"),
    ("thuong_hoi_quan", "a sprawling gilded imperial trade guild complex with grand lantern-lit courtyards, arched stone canals, soaring tiled guild halls, and bustling merchant barges at dusk"),
    ("hai_de", "immense curved stone sea-wall breakwaters, a towering coastal beacon lighthouse pagoda, and a sheltered jade harbour opening to misty sea cliffs under a golden sunset"),
    ("ho_thanh_dai_tran", "imposing multi-tiered mountain citadel walls and crenellated fortress gatehouses crowned by shimmering translucent golden geometric protective barrier domes"),
    ("tang_kinh_cac", "a soaring seven-story carved-timber imperial scripture library pagoda perched beside cascading waterfalls and ancient gnarled pines under warm amber lantern light"),
    ("dan_lo", "a colossal sacred bronze alchemy furnace cauldron built into a glowing geothermal spirit-cavern surrounded by terraced stone walkways, chains, and rising golden steam"),
    ("tinh_that", "a tranquil solitary jade-and-cedar hermit sanctuary pavilion perched atop a cloud-ringed mountain pinnacle under a deep indigo starlit twilight sky"),
]

GP_SYMBOL_STYLE = (
    "A single clean borderless game map marker icon for an East Asian cultivation (xianxia) grand-strategy "
    "paper map, centered with generous margin on a completely flat pure chroma green (#00FF00) background "
    "(no gradients, no shadow on the green): a bold, simplified, chunky architectural silhouette of %s in "
    "bright warm off-white / cream-ivory (#FFF2DC) with only ONE flat pale-cream shade (#EAD0A8) and thick, "
    "crisp, bold dark espresso-brown ink outlines (#2E1605) around the silhouette and major rooflines. "
    "Keep shapes simple, chunky, and flat-cel shaded (NO metallic gold shading, NO intricate hatching, NO tiny "
    "busy details, ZERO green anywhere inside the icon) for maximum high-contrast readability at 32-44 pixels "
    "on tan parchment paper, matching a modern grand-strategy settlement marker. "
    "Completely borderless: NO box, NO square frame, NO circle frame, NO badge background, NO terrain rectangle, "
    "NO drop shadow, NO text, NO letters, NO Chinese characters, NO numbers, NO watermark."
)

GP_SYMBOLS = [
    ("tu_linh_dai_tran", "a central tiered spirit-gathering pagoda flanked symmetrically by four tall simple standing stone obelisks in a ring"),
    ("linh_mach_cu", "a bold three-arch stone aqueduct bridge with a small curved-roof central sluice pavilion on top"),
    ("linh_dien", "four bold stacked terraced hillside steps crowned by a small curved-roof gathering shrine at the peak"),
    ("thien_the", "twin steep rocky mountain peaks linked near the top by a curved-roof sky-bridge with a bold zigzagging stairway climbing up"),
    ("thuong_hoi_quan", "a grand wide twin-gabled trade guild hall with sweeping upturned roofs and a bold arched central gateway"),
    ("hai_de", "a tall tiered coastal lighthouse pagoda standing at the tip of a thick curved stone harbour breakwater above stylized waves"),
    ("ho_thanh_dai_tran", "a sturdy crenellated fortress gatehouse with twin watchtowers crowned by a bold smooth protective arch curve overhead"),
    ("tang_kinh_cac", "a tall slender five-story octagonal scripture pagoda with bold upturned eaves and a pointed roof spire"),
    ("dan_lo", "a large iconic three-legged ritual bronze cauldron furnace on a low stone plinth with one bold curled cloud of steam rising above"),
    ("tinh_that", "a small serene hexagonal hermit pavilion perched atop a steep mountain peak beside a single bold stylized pine tree and two clouds"),
]

# Vertical crop position (0.0 = top, 0.5 = center, 1.0 = bottom) for 1536x1024 -> 1536x614 (2.5:1) banners
# so tall spires, pagoda finials, and mountain summits are never clipped while retaining a shadowed lower third.
GP_BANNER_CROP_Y = {
    "tu_linh_dai_tran": 0.10,
    "hai_de": 0.27,
    "tang_kinh_cac": 0.04,
    "dan_lo": 0.23,
    "tinh_that": 0.24,
}


def call_openai_image(prompt: str, size: str, quality: str, background: str) -> dict:
    """Invoke OpenAI /v1/images/generations with retry on transient errors."""
    api_key = os.environ.get("OPENAI_API_KEY", "")
    if not api_key:
        raise RuntimeError("OPENAI_API_KEY environment variable is not set")
    payload = {
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": size,
        "quality": quality,
        "output_format": "png",
        "background": background,
    }
    body = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=body,
        headers={
            "Authorization": "Bearer " + api_key,
            "Content-Type": "application/json",
        },
    )
    last_err = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=600) as resp:
                return json.load(resp)
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:400]
            last_err = f"HTTP {e.code}: {err_body}"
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


def paint_job(job: dict) -> tuple[str, str]:
    """Generate a single raw master image if it does not already exist."""
    raw_path = job["raw_path"]
    label = job["id"]
    if os.path.exists(raw_path):
        return label, "skip"
    os.makedirs(os.path.dirname(raw_path), exist_ok=True)
    try:
        r = call_openai_image(job["prompt"], job["size"], job["quality"], job["background"])
        img_bytes = base64.b64decode(r["data"][0]["b64_json"])
        with open(raw_path, "wb") as f:
            f.write(img_bytes)
        meta_path = raw_path[:-4] + "-meta.json"
        with open(meta_path, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "id": label,
                    "model": MODEL,
                    "size": job["size"],
                    "quality": job["quality"],
                    "background": job["background"],
                    "prompt": job["prompt"],
                    "usage": r.get("usage"),
                },
                f,
                ensure_ascii=False,
                indent=2,
            )
        return label, "ok"
    except Exception as e:
        return label, f"ERROR: {e}"


def install_building_icon(raw_path: str, dst_path: str) -> None:
    """Downscale building master to 128x128 RGBA with a unified 3px antique-brass beveled border."""
    im = Image.open(raw_path).convert("RGBA")
    # Crop centered square if needed and resize cleanly to inner area 120x120, placed inside 128x128 frame
    w, h = im.size
    side = min(w, h)
    im = im.crop(((w - side) // 2, (h - side) // 2, (w + side) // 2, (h + side) // 2))
    # Resize full image to 122x122 so outer 3px is cleanly framed (1px dark hairline + 2px brass bevel + 1px inner groove)
    art = im.resize((120, 120), Image.LANCZOS)

    canvas = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    canvas.paste(art, (4, 4))

    d = ImageDraw.Draw(canvas)
    # 1px outer dark walnut/ink hairline (x=0..127)
    dark_outer = (28, 19, 12, 255)
    brass_hi = (232, 196, 118, 255)
    brass_mid = (194, 150, 74, 255)
    brass_lo = (118, 82, 34, 255)
    inner_groove = (18, 14, 12, 235)

    # Outer border (0..127)
    d.rectangle([0, 0, 127, 127], outline=dark_outer, width=1)
    # Bevel ring outer (1..126): bright top/left, deep bronze bottom/right
    d.line([(1, 1), (126, 1)], fill=brass_hi, width=1)
    d.line([(1, 1), (1, 126)], fill=brass_hi, width=1)
    d.line([(1, 126), (126, 126)], fill=brass_lo, width=1)
    d.line([(126, 1), (126, 126)], fill=brass_lo, width=1)
    # Middle antique brass band (2..125)
    d.rectangle([2, 2, 125, 125], outline=brass_mid, width=1)
    # Inner dark recessed bevel (3..124)
    d.rectangle([3, 3, 124, 124], outline=inner_groove, width=1)

    # Subtle 1px transparent corner notch for crisp tile silhouette
    for cx, cy in [(0, 0), (127, 0), (0, 127), (127, 127)]:
        canvas.putpixel((cx, cy), (0, 0, 0, 0))
    for cx, cy in [(1, 1), (126, 1), (1, 126), (126, 126)]:
        canvas.putpixel((cx, cy), brass_hi if (cx == 1 and cy == 1) else brass_mid)

    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    canvas.save(dst_path, "PNG")


def install_gp_banner(raw_path: str, dst_path: str, crop_y_frac: float = 0.5) -> None:
    """Crop 1536x1024 master to 1536x614 (2.5:1) using crop_y_frac (default center 0.5) and resize with LANCZOS to 640x256 RGB."""
    im = Image.open(raw_path).convert("RGB")
    w, h = im.size
    target_h = int(round(w / 2.5))  # 1536 -> 614
    if target_h <= h:
        slack = h - target_h
        y0 = max(0, min(slack, int(round(slack * crop_y_frac))))
        im = im.crop((0, y0, w, y0 + target_h))
    else:
        target_w = int(round(h * 2.5))
        x0 = (w - target_w) // 2
        im = im.crop((x0, 0, x0 + target_w, h))
    out = im.resize((640, 256), Image.LANCZOS)
    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    out.save(dst_path, "PNG")


def install_gp_symbol(raw_path: str, dst_path: str) -> dict:
    """Chroma-key (#00FF00) + despill (matching cut_symbols.py / great_seat.png), trim, center on 128x128 RGBA with ~10% padding and soft brown drop shadow."""
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im).astype(np.float32)

    # If the raw master is already transparent, preserve alpha; otherwise chroma-key pure green (#00FF00)
    orig_alpha = arr[..., 3]
    is_transparent_src = int(min(orig_alpha[0, 0], orig_alpha[0, -1], orig_alpha[-1, 0], orig_alpha[-1, -1])) < 16
    if not is_transparent_src:
        r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
        key = g - np.maximum(r, b)
        alpha = np.clip(1.0 - (key - 38.0) / 58.0, 0.0, 1.0)
        # Despill any residual green fringe on semi-transparent edges
        arr[..., 1] = g - np.maximum(0.0, key) * (alpha < 1.0) * 0.95
        rgba = np.dstack([arr[..., :3], alpha * 255.0]).clip(0, 255).astype(np.uint8)
    else:
        rgba = arr.clip(0, 255).astype(np.uint8)

    alpha_u8 = rgba[..., 3]
    corners = [int(alpha_u8[0, 0]), int(alpha_u8[0, -1]), int(alpha_u8[-1, 0]), int(alpha_u8[-1, -1])]
    max_corner = max(corners)

    ys, xs = np.nonzero(alpha_u8 > 24)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError(f"Symbol {raw_path} appears completely transparent after keying!")

    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = Image.fromarray(rgba[y0:y1, x0:x1])

    # Fit inside 104x104 so ~12px (~9.4%) transparent padding remains on each side (matches great_seat.png)
    side = 128
    max_inner = 104
    cw, ch = cropped.size
    scale = max_inner / max(cw, ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    sp = cropped.resize((nw, nh), Image.LANCZOS)

    # Drop faint semi-transparent chroma remnants just like cut_symbols.py
    sa = np.asarray(sp).copy()
    sa[..., 3] = np.where(sa[..., 3] < 40, 0, sa[..., 3])
    sp = Image.fromarray(sa)

    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    ox = (side - nw) // 2
    oy = (side - nh) // 2

    # Exact soft warm-brown drop shadow from cut_symbols.py
    shadow = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sh = Image.new("RGBA", sp.size, (40, 26, 14, 0))
    sh.putalpha(sp.getchannel("A").point(lambda v: int(v * 0.55)))
    shadow.alpha_composite(sh, (min(side - nw, ox + 3), min(side - nh, oy + 4)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3))

    canvas.alpha_composite(shadow)
    canvas.alpha_composite(sp, (ox, oy))

    os.makedirs(os.path.dirname(dst_path), exist_ok=True)
    canvas.save(dst_path, "PNG")
    return {
        "max_corner_alpha": max_corner,
        "crop_size": (cw, ch),
        "placed_size": (nw, nh),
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
    """Build combined visual QC contact sheet for all 41 assets."""
    font_h1 = _load_font(22)
    font_lbl = _load_font(13)

    # Layout constants
    sheet_w = 1380
    pad = 24

    # Section 1: 21 building icons (7 cols x 3 rows, 128x128 + label) on dark rosewood (#241412)
    b_cols = 7
    b_rows = 3
    b_cell_w = 186
    b_cell_h = 166
    sec1_h = 44 + b_rows * b_cell_h + 16

    # Section 2: 10 GP banners (2 cols x 5 rows, 640x256 + label) on dark slate-wood (#1D1412)
    g_cols = 2
    g_rows = 5
    g_cell_w = 666
    g_cell_h = 290
    sec2_h = 44 + g_rows * g_cell_h + 16

    # Section 3: 10 GP symbols + great_seat reference (6 cols x 2 rows) on warm parchment (#D8C7A0)
    s_cols = 6
    s_rows = 2
    s_cell_w = 218
    s_cell_h = 172
    sec3_h = 44 + s_rows * s_cell_h + 24

    total_h = pad + sec1_h + pad + sec2_h + pad + sec3_h + pad
    sheet = Image.new("RGBA", (sheet_w, total_h), (24, 14, 12, 255))
    draw = ImageDraw.Draw(sheet)

    y = pad

    # --- Section 1: 21 Province Building Icons ---
    draw.rectangle([pad, y, sheet_w - pad, y + sec1_h], fill=(38, 21, 18, 255), outline=(120, 86, 44, 255), width=2)
    draw.text((pad + 14, y + 10), "1. Province Building Icons (21x 128x128 RGBA on dark rosewood)", fill=(242, 219, 170, 255), font=font_h1)
    grid_x0 = pad + (sheet_w - 2 * pad - b_cols * b_cell_w) // 2
    grid_y0 = y + 46
    for idx, (key, _) in enumerate(BUILDINGS):
        r, c = divmod(idx, b_cols)
        cx = grid_x0 + c * b_cell_w + (b_cell_w - 128) // 2
        cy = grid_y0 + r * b_cell_h
        p = os.path.join(OUT_BUILDINGS, key + ".png")
        if os.path.exists(p):
            icon = Image.open(p).convert("RGBA")
            sheet.alpha_composite(icon, (cx, cy))
        else:
            draw.rectangle([cx, cy, cx + 127, cy + 127], outline=(220, 60, 60, 255), width=2)
        draw.text((cx + 2, cy + 134), key, fill=(235, 220, 195, 255), font=font_lbl)
    y += sec1_h + pad

    # --- Section 2: 10 Great Project Panoramic Banners ---
    draw.rectangle([pad, y, sheet_w - pad, y + sec2_h], fill=(28, 18, 16, 255), outline=(120, 86, 44, 255), width=2)
    draw.text((pad + 14, y + 10), "2. Great Project Panoramic Banners (10x 640x256, 2.5:1)", fill=(242, 219, 170, 255), font=font_h1)
    grid_x0 = pad + (sheet_w - 2 * pad - g_cols * g_cell_w) // 2
    grid_y0 = y + 46
    for idx, (key, _) in enumerate(GP_BANNERS):
        r, c = divmod(idx, g_cols)
        cx = grid_x0 + c * g_cell_w + (g_cell_w - 640) // 2
        cy = grid_y0 + r * g_cell_h
        p = os.path.join(OUT_GP_BANNERS, key + ".png")
        if os.path.exists(p):
            banner = Image.open(p).convert("RGBA")
            sheet.alpha_composite(banner, (cx, cy))
            draw.rectangle([cx, cy, cx + 639, cy + 255], outline=(168, 130, 68, 255), width=1)
        else:
            draw.rectangle([cx, cy, cx + 639, cy + 255], outline=(220, 60, 60, 255), width=2)
        draw.text((cx + 4, cy + 261), key, fill=(235, 220, 195, 255), font=font_lbl)
    y += sec2_h + pad

    # --- Section 3: 10 Far-Map Woodblock Symbols on Warm Parchment (#D8C7A0) ---
    parchment = (216, 199, 160, 255)  # #D8C7A0
    draw.rectangle([pad, y, sheet_w - pad, y + sec3_h], fill=parchment, outline=(110, 78, 42, 255), width=2)
    draw.text(
        (pad + 14, y + 10),
        "3. Far-Map Woodblock Landmark Symbols (10x 128x128 RGBA + great_seat ref, on parchment #D8C7A0; shown at 128px & 44px)",
        fill=(52, 30, 14, 255),
        font=font_h1,
    )
    grid_x0 = pad + (sheet_w - 2 * pad - s_cols * s_cell_w) // 2
    grid_y0 = y + 48
    sym_items = [("REF: great_seat", os.path.join(OUT_GP_SYMBOLS, "great_seat.png"))] + [
        (f"gp_{k}", os.path.join(OUT_GP_SYMBOLS, f"gp_{k}.png")) for k, _ in GP_SYMBOLS
    ]
    for idx, (label, path) in enumerate(sym_items):
        r, c = divmod(idx, s_cols)
        cell_x = grid_x0 + c * s_cell_w
        cell_y = grid_y0 + r * s_cell_h
        if os.path.exists(path):
            sym = Image.open(path).convert("RGBA")
            sheet.alpha_composite(sym, (cell_x + 12, cell_y))
            # Also show realistic far-map 44px preview right beside it!
            small = sym.resize((44, 44), Image.LANCZOS)
            sheet.alpha_composite(small, (cell_x + 150, cell_y + 42))
            draw.text((cell_x + 152, cell_y + 90), "44px", fill=(90, 62, 36, 255), font=font_lbl)
        else:
            draw.rectangle([cell_x + 12, cell_y, cell_x + 139, cell_y + 127], outline=(200, 40, 40, 255), width=2)
        draw.text((cell_x + 12, cell_y + 134), label, fill=(46, 26, 12, 255), font=font_lbl)

    os.makedirs(os.path.dirname(QC_SHEET_PATH), exist_ok=True)
    sheet.convert("RGB").save(QC_SHEET_PATH, "PNG")
    return QC_SHEET_PATH


def build_jobs(which_set: str, only_keys: set[str]) -> list[dict]:
    jobs = []
    if which_set in ("all", "buildings"):
        for key, desc in BUILDINGS:
            if only_keys and key not in only_keys:
                continue
            jobs.append({
                "set": "buildings",
                "id": f"buildings/{key}",
                "key": key,
                "prompt": BUILDING_STYLE % desc,
                "size": "1024x1024",
                "quality": "low",
                "background": "opaque",
                "raw_path": os.path.join(RAW_BUILDINGS, key + ".png"),
                "dst_path": os.path.join(OUT_BUILDINGS, key + ".png"),
            })
    if which_set in ("all", "gp_banners"):
        for key, desc in GP_BANNERS:
            if only_keys and key not in only_keys and f"banner_{key}" not in only_keys:
                continue
            jobs.append({
                "set": "gp_banners",
                "id": f"gp_banners/{key}",
                "key": key,
                "prompt": GP_BANNER_STYLE % desc,
                "size": "1536x1024",
                "quality": "medium",
                "background": "opaque",
                "raw_path": os.path.join(RAW_GP_BANNERS, key + ".png"),
                "dst_path": os.path.join(OUT_GP_BANNERS, key + ".png"),
            })
    if which_set in ("all", "gp_symbols"):
        for key, desc in GP_SYMBOLS:
            sym_key = f"gp_{key}"
            if only_keys and key not in only_keys and sym_key not in only_keys:
                continue
            jobs.append({
                "set": "gp_symbols",
                "id": f"gp_symbols/{sym_key}",
                "key": sym_key,
                "prompt": GP_SYMBOL_STYLE % desc,
                "size": "1024x1024",
                "quality": "medium",
                "background": "opaque",
                "raw_path": os.path.join(RAW_GP_SYMBOLS, sym_key + ".png"),
                "dst_path": os.path.join(OUT_GP_SYMBOLS, sym_key + ".png"),
            })
    return jobs


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate & install 41 Province Building & Great Project assets.")
    ap.add_argument("--dry", action="store_true", help="Print sample prompts and job counts without calling API.")
    ap.add_argument("--set", default="all", choices=["all", "buildings", "gp_banners", "gp_symbols"])
    ap.add_argument("--only", default="", help="Comma-separated keys to process (e.g. mine_works,gp_dan_lo).")
    ap.add_argument("--install-only", action="store_true", help="Skip API generation; re-run post-processing & QC.")
    ap.add_argument("--qc-only", action="store_true", help="Only rebuild the QC contact sheet.")
    ap.add_argument("--jobs", type=int, default=8, help="ThreadPoolExecutor worker count (default 8).")
    args = ap.parse_args()

    if args.qc_only:
        out = build_qc_contact_sheet()
        print(f"QC contact sheet written: {out}")
        return 0

    only_keys = {k.strip() for k in args.only.split(",") if k.strip()}
    jobs = build_jobs(args.set, only_keys)

    if args.dry:
        print(f"Total jobs selected: {len(jobs)}")
        seen_sets = set()
        for j in jobs:
            if j["set"] not in seen_sets:
                seen_sets.add(j["set"])
                print(f"\n--- Sample [{j['id']}] ({j['size']}, quality={j['quality']}, bg={j['background']}) ---")
                print(j["prompt"])
        return 0

    errors = []
    if not args.install_only:
        todo = [j for j in jobs if not os.path.exists(j["raw_path"])]
        print(f"Generating {len(todo)}/{len(jobs)} missing masters with ThreadPoolExecutor({args.jobs})...", flush=True)
        if todo:
            with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
                for label, status in ex.map(paint_job, todo):
                    print(f"  [{status}] {label}", flush=True)
                    if status.startswith("ERROR"):
                        errors.append((label, status))
        else:
            print("All selected raw masters already exist (skipping API calls).", flush=True)

    # Install game-ready assets
    installed = {"buildings": 0, "gp_banners": 0, "gp_symbols": 0}
    sym_warnings = []
    for j in jobs:
        if not os.path.exists(j["raw_path"]):
            continue
        if j["set"] == "buildings":
            install_building_icon(j["raw_path"], j["dst_path"])
            installed["buildings"] += 1
        elif j["set"] == "gp_banners":
            install_gp_banner(j["raw_path"], j["dst_path"], GP_BANNER_CROP_Y.get(j["key"], 0.5))
            installed["gp_banners"] += 1
        elif j["set"] == "gp_symbols":
            diag = install_gp_symbol(j["raw_path"], j["dst_path"])
            installed["gp_symbols"] += 1
            if diag["max_corner_alpha"] > 10:
                sym_warnings.append((j["key"], diag))

    print(
        f"Installed: buildings={installed['buildings']}/21, "
        f"gp_banners={installed['gp_banners']}/10, gp_symbols={installed['gp_symbols']}/10",
        flush=True,
    )
    if sym_warnings:
        print("WARNING: Non-transparent corners detected on symbols:", sym_warnings, flush=True)

    qc_path = build_qc_contact_sheet()
    print(f"QC contact sheet written: {qc_path}", flush=True)

    if errors:
        print(f"FAILED JOBS ({len(errors)}):", errors, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
