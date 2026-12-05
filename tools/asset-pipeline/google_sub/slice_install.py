"""Smart 1x1 & sprite-sheet asset slicer/installer for Antigravity `image-generator` outputs.

Zero external image APIs. Installs full-resolution 1-by-1 images (--single / --batch-map)
or slices batch sprite sheets (--batch --sheet / --all-present) into exact game paths:
  - traits      -> 128x128 RGBA (512x512 supersampled circle mask) -> assets/icons/traits/<id>.png
                   + regenerates assets/icons/traits/index.json
  - techniques  -> 128x128 RGB -> assets/icons/techniques/tech_<id_underscored>.png
  - arts        -> 128x128 RGB + 256x256 RGB (@256) -> assets/icons/arts/art_<id_underscored>[@256].png
  - named_items -> 128x128 RGB -> assets/icons/items/named_<id>.png (hyphens preserved)
  - sects       -> border-flood-fill chroma-green key + 2px fringe despill/AA + tight crop
                   + 108px bottom-standing + brown Gaussian drop shadow on 128x128 RGBA
                   -> assets/map/symbols/places/<continent_id>.png
  - ui          -> 128x128 RGBA (circle-masked round medallions) -> assets/icons/ui/<id>.png
  - effects     -> 256x256 RGB -> assets/icons/status/effect_<id_underscored>.png
                   + updates assets/data/ui_hud.json fight_screen.effect_icons mapping
  - buffs_debuffs -> 256x256 RGB -> assets/icons/status/{buff,debuff}_<element>.png
                     (already wired by filename in fight_screen.gd & ui_windows.json; no ui_hud.json edit)

Usage (repo root):
  python -I tools/asset-pipeline/google_sub/slice_install.py --single --category sects --id 5 --image path/to/img.jpg
  python -I tools/asset-pipeline/google_sub/slice_install.py --batch-map map.json --category sects
  python -I tools/asset-pipeline/google_sub/slice_install.py --category traits --batch traits_talent_01 --sheet path/to/sheet.png
  python -I tools/asset-pipeline/google_sub/slice_install.py --all-present [--category traits]
  python -I tools/asset-pipeline/google_sub/slice_install.py --rebuild-traits-index
"""
from __future__ import annotations

import argparse
import collections
from datetime import datetime
import gzip
import json
import os
import re
import sys
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MANIFEST_DIR = os.path.join(HERE, "manifests")
SHEETS_DIR = os.path.join(HERE, "sheets")
PROMPTS_DIR = os.path.join(HERE, "prompts")
PROMPTS_1X1_DIR = os.path.join(HERE, "prompts_1x1")
META_DIR = os.path.join(HERE, "meta")
PROMPT_LOG_PATH = os.path.join(HERE, "prompt_log.jsonl.gz")
DATA_DIR = os.path.join(ROOT, "assets", "data")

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

SECT_SIDE = 128
SECT_PAD = 10


def load_json(path: str) -> Any:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def slugify_underscore(text: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9]+", "_", text.strip().lower()).strip("_")
    return s


def load_batches_for_category(category: str) -> dict[str, dict[str, Any]]:
    mf = os.path.join(MANIFEST_DIR, MANIFEST_FILE_FOR_CAT[category])
    if not os.path.exists(mf):
        raise FileNotFoundError(f"Manifest not found: {mf}. Run manifest_missing.py first.")
    data = load_json(mf)
    out: dict[str, dict[str, Any]] = {}
    for b in data.get("batches", []):
        sub = b.get("sub_category", b.get("category", category))
        if category in ("ui", "effects") and sub != category:
            continue
        out[str(b["batch_id"])] = b
    return out


def load_items_index_for_category(category: str) -> dict[str, dict[str, Any]]:
    """Return lookup map from id / key / slug -> manifest item dict (best-effort if manifest exists)."""
    mf = os.path.join(MANIFEST_DIR, MANIFEST_FILE_FOR_CAT[category])
    if not os.path.exists(mf):
        return {}
    data = load_json(mf)
    idx: dict[str, dict[str, Any]] = {}
    for b in data.get("batches", []):
        sub = b.get("sub_category", b.get("category", category))
        if category in ("ui", "effects") and sub != category:
            continue
        for it in b.get("items", []):
            iid = str(it.get("id", ""))
            key = str(it.get("key", ""))
            if iid:
                idx[iid] = it
                idx[iid.lower()] = it
                idx[slugify_underscore(iid)] = it
            if key:
                idx[key] = it
                idx[key.lower()] = it
                if key.startswith("effect_"):
                    idx[key[len("effect_"):]] = it
    return idx


# ---------------------------------------------------------------------------
# Smart grid splitting & cell extraction
# ---------------------------------------------------------------------------

def _find_split_positions(arr: np.ndarray, count: int, axis: int, mode: str) -> list[int]:
    """Return `count + 1` split coordinates along axis (0=rows/Y, 1=cols/X).

    Searches a +/-6% band around each nominal split line for the cleanest gutter
    (highest chroma-green score for sects, or darkest/flattest strip for dark-ground icons).
    Falls back to exact geometric split if no clear gutter exists.
    """
    length = arr.shape[axis]
    cuts = [0]
    band = max(4, int(round(length * 0.06)))

    r = arr[..., 0].astype(np.float32)
    g = arr[..., 1].astype(np.float32)
    b = arr[..., 2].astype(np.float32)

    if mode == "chroma":
        score_2d = g - np.maximum(r, b)
        profile = score_2d.mean(axis=1 - axis)
        for i in range(1, count):
            nom = int(round(i * length / count))
            lo, hi = max(1, nom - band), min(length - 1, nom + band)
            seg = profile[lo : hi + 1]
            best = int(np.argmax(seg))
            if seg[best] > 35.0:
                cuts.append(lo + best)
            else:
                cuts.append(nom)
    else:
        lum = np.maximum(np.maximum(r, g), b)
        prof_mean = lum.mean(axis=1 - axis)
        prof_std = lum.std(axis=1 - axis)
        cost = prof_mean + 0.5 * prof_std
        for i in range(1, count):
            nom = int(round(i * length / count))
            lo, hi = max(1, nom - band), min(length - 1, nom + band)
            seg = cost[lo : hi + 1]
            best = int(np.argmin(seg))
            if prof_mean[lo + best] < 48.0 or prof_std[lo + best] < 14.0:
                cuts.append(lo + best)
            else:
                cuts.append(nom)

    cuts.append(length)
    return cuts


def split_sheet(im: Image.Image, cols: int, rows: int, mode: str) -> list[Image.Image]:
    rgb = im.convert("RGB")
    arr = np.asarray(rgb)
    y_cuts = _find_split_positions(arr, rows, axis=0, mode=mode)
    x_cuts = _find_split_positions(arr, cols, axis=1, mode=mode)
    cells: list[Image.Image] = []
    for r in range(rows):
        for c in range(cols):
            box = (x_cuts[c], y_cuts[r], x_cuts[c + 1], y_cuts[r + 1])
            cells.append(rgb.crop(box))
    return cells


def _robust_bbox(mask: np.ndarray, min_frac: float = 0.015) -> tuple[int, int, int, int] | None:
    """Return (x0, y0, x1, y1) inclusive-exclusive bbox ignoring stray 1-2px noise."""
    h, w = mask.shape
    row_counts = mask.sum(axis=1)
    col_counts = mask.sum(axis=0)
    min_r = max(2, int(w * min_frac))
    min_c = max(2, int(h * min_frac))
    ys = np.nonzero(row_counts >= min_r)[0]
    xs = np.nonzero(col_counts >= min_c)[0]
    if len(ys) == 0 or len(xs) == 0:
        ys, xs = np.nonzero(mask)
        if len(ys) == 0:
            return None
    return int(xs[0]), int(ys[0]), int(xs[-1]) + 1, int(ys[-1]) + 1


def _crop_padded_square(im: Image.Image, cx: float, cy: float, side: int, bg: tuple[int, int, int]) -> Image.Image:
    """Crop a square of size `side x side` centered on (cx, cy), padding with `bg` if it crosses cell edge."""
    side = max(16, int(round(side)))
    canvas = Image.new("RGB", (side, side), bg)
    x0 = int(round(cx - side / 2.0))
    y0 = int(round(cy - side / 2.0))
    x1 = x0 + side
    y1 = y0 + side

    sx0 = max(0, x0)
    sy0 = max(0, y0)
    sx1 = min(im.width, x1)
    sy1 = min(im.height, y1)
    if sx1 > sx0 and sy1 > sy0:
        patch = im.crop((sx0, sy0, sx1, sy1))
        canvas.paste(patch, (sx0 - x0, sy0 - y0))
    return canvas


def _flood_fill_border_mask(floodable: np.ndarray) -> np.ndarray:
    """4-connected BFS flood-fill seeded from all 4 outer borders on a boolean mask."""
    h, w = floodable.shape
    flood_bytes = floodable.astype(np.uint8).tobytes()
    visited = bytearray(h * w)
    q: collections.deque[int] = collections.deque()

    # Seed top and bottom borders
    bot_base = (h - 1) * w
    for x in range(w):
        if flood_bytes[x] and not visited[x]:
            visited[x] = 1
            q.append(x)
        i_bot = bot_base + x
        if flood_bytes[i_bot] and not visited[i_bot]:
            visited[i_bot] = 1
            q.append(i_bot)

    # Seed left and right borders
    for y in range(1, h - 1):
        i_left = y * w
        if flood_bytes[i_left] and not visited[i_left]:
            visited[i_left] = 1
            q.append(i_left)
        i_right = i_left + (w - 1)
        if flood_bytes[i_right] and not visited[i_right]:
            visited[i_right] = 1
            q.append(i_right)

    popleft = q.popleft
    append = q.append
    last_row_start = (h - 1) * w
    while q:
        idx = popleft()
        x = idx % w
        if x > 0:
            n = idx - 1
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if x + 1 < w:
            n = idx + 1
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if idx >= w:
            n = idx - w
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if idx < last_row_start:
            n = idx + w
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)

    return np.frombuffer(visited, dtype=np.uint8).reshape((h, w)) != 0


def process_circle_medallion(cell: Image.Image, size: int = 128) -> Image.Image:
    """Tight-crop a circular medallion handling dark, white, or mixed outer corners,
    then apply a 4x supersampled circular alpha mask slightly inset inside the outer rim.

    Shared by single/batch-map 1x1 and sprite-sheet modes for traits and circular UI medallions:
    1. Samples the 4 outer corner patches and runs border-seeded BFS flood-fill for BOTH
       near-black (max(R,G,B) <= 25) AND near-white/light (min(R,G,B) >= 225, low saturation <= 30)
       exterior regions while leaving interior white/dark art completely untouched.
    2. Computes the medallion's tight bounding box from the remaining foreground mask.
    3. Neutralizes flood-filled exterior pixels (and 2px light-corner AA fringe) to a dark
       rim-matched tone before LANCZOS downscaling so no white or black halo rings inward.
    4. Crops so the 512x512 (4x supersampled) circular alpha mask (`10..502`, matching OpenAI
       baseline diameter) trims ~4 px at 512 scale (~1 px at 128 scale) inside the outer rim,
       downscaled with BOX filtering for exact 4x4 subpixel AA with zero border ringing.
    """
    rgb = cell.convert("RGB")
    arr = np.asarray(rgb, dtype=np.float32)
    h, w, _ = arr.shape
    cmax = np.maximum(np.maximum(arr[..., 0], arr[..., 1]), arr[..., 2])
    cmin = np.minimum(np.minimum(arr[..., 0], arr[..., 1]), arr[..., 2])
    sat = cmax - cmin

    # Sample 4 outer corner patches to detect dark, light, or mixed exterior corners
    cs = max(2, min(16, min(h, w) // 32))
    corner_patches = (
        arr[:cs, :cs],
        arr[:cs, -cs:],
        arr[-cs:, :cs],
        arr[-cs:, -cs:],
    )
    has_dark_corner = any(float(np.median(c.max(axis=2))) <= 25.0 for c in corner_patches)
    has_light_corner = any(
        float(np.median(c.min(axis=2))) >= 225.0
        and float(np.median(c.max(axis=2) - c.min(axis=2))) <= 30.0
        for c in corner_patches
    )

    dark_bg = _flood_fill_border_mask(cmax <= 25.0) if (has_dark_corner or not has_light_corner) else np.zeros((h, w), dtype=bool)
    light_bg = _flood_fill_border_mask((cmin >= 225.0) & (sat <= 30.0)) if has_light_corner else np.zeros((h, w), dtype=bool)
    bg_mask = dark_bg | light_bg
    fg_mask = ~bg_mask

    # Circle chord at 1px inset is >6% of diameter; min_frac=0.06 ignores thin grey
    # black-to-white corner gradient seams on mixed-background images while staying <1px accurate.
    bbox = _robust_bbox(fg_mask, min_frac=0.06)
    if bbox is None:
        bbox = _robust_bbox(fg_mask, min_frac=0.02)

    # Estimate a dark warm rim-safe tone from just inside the medallion outer edge
    rim_ring = _dilate_mask_8(bg_mask, radius=6) & (~_dilate_mask_8(bg_mask, radius=2)) & fg_mask
    if rim_ring.any():
        rim_col = np.minimum(np.median(arr[rim_ring], axis=0), np.array([70.0, 55.0, 42.0], dtype=np.float32))
    else:
        rim_col = np.array([24.0, 18.0, 12.0], dtype=np.float32)
    rim_rgb = tuple(int(round(v)) for v in rim_col)

    # Neutralize exterior background (plus 2px light-background AA fringe) before LANCZOS resize
    clean = arr.copy()
    fill_mask = bg_mask
    if has_light_corner:
        fill_mask = fill_mask | (_dilate_mask_8(light_bg, radius=2) & (cmin >= 180.0) & (sat <= 45.0))
    clean[fill_mask] = rim_col
    clean_im = Image.fromarray(clean.clip(0, 255).astype(np.uint8), mode="RGB")

    mask_scale = 4
    mask_dim = size * mask_scale
    mask_inset = 10  # matches gen_traits.py OpenAI baseline (10..502 on 512x512)
    mask_diam = float(mask_dim - 2 * mask_inset)
    rim_trim_512 = 4.0  # ~4px at 512 scale (~1px at 128 scale) inset inside detected outer rim

    if bbox is not None:
        x0, y0, x1, y1 = bbox
        bw, bh = x1 - x0, y1 - y0
        cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
        diam = float(min(bw, bh)) if abs(bw - bh) <= max(bw, bh) * 0.08 else float((bw + bh) / 2.0)
        side = int(round(diam * float(mask_dim) / (mask_diam + 2.0 * rim_trim_512)))
        cropped = _crop_padded_square(clean_im, cx, cy, side, rim_rgb)
    else:
        side = min(w, h)
        cropped = _crop_padded_square(clean_im, w / 2.0, h / 2.0, side, rim_rgb)

    im = cropped.convert("RGBA").resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (mask_dim, mask_dim), 0)
    ImageDraw.Draw(mask).ellipse((mask_inset, mask_inset, mask_dim - mask_inset, mask_dim - mask_inset), fill=255)
    im.putalpha(mask.resize((size, size), Image.BOX))
    return im


def process_square_icon(cell: Image.Image, sizes: tuple[int, ...] = (128,)) -> list[Image.Image]:
    """Trim outer flat/dark gutters inside a cell, center-crop square, resize to requested RGB sizes."""
    rgb = cell.convert("RGB")
    arr = np.asarray(rgb, dtype=np.float32)
    h, w, _ = arr.shape

    corners = np.array([arr[0, 0], arr[0, -1], arr[-1, 0], arr[-1, -1]], dtype=np.float32)
    bg = np.median(corners, axis=0)
    dist = np.max(np.abs(arr - bg[None, None, :]), axis=2)

    max_trim_y = int(h * 0.12)
    max_trim_x = int(w * 0.12)
    row_fg = (dist > 18.0).mean(axis=1)
    col_fg = (dist > 18.0).mean(axis=0)

    y0 = 0
    while y0 < max_trim_y and row_fg[y0] < 0.08:
        y0 += 1
    y1 = h
    while y1 > h - max_trim_y and row_fg[y1 - 1] < 0.08:
        y1 -= 1
    x0 = 0
    while x0 < max_trim_x and col_fg[x0] < 0.08:
        x0 += 1
    x1 = w
    while x1 > w - max_trim_x and col_fg[x1 - 1] < 0.08:
        x1 -= 1

    trimmed = rgb.crop((x0, y0, x1, y1)) if (x1 - x0 >= 32 and y1 - y0 >= 32) else rgb
    tw, th = trimmed.size
    side = min(tw, th)
    lx = (tw - side) // 2
    ly = (th - side) // 2
    square = trimmed.crop((lx, ly, lx + side, ly + side))
    return [square.resize((s, s), Image.LANCZOS) for s in sizes]


def _flood_fill_border_green(r: np.ndarray, g: np.ndarray, b: np.ndarray) -> np.ndarray:
    """BFS flood-fill from all 4 outer borders on background-like green pixels.

    Preserves interior muted emerald/pine roof greens sealed inside the dark `#2E1A0B` outline.
    Also removes enclosed pure neon `#00FF00`-like holes (g > 210, r < 70, b < 70).
    """
    h, w = g.shape
    key = g - np.maximum(r, b)
    floodable = (g > 150.0) & (key > 45.0)
    flood_bytes = floodable.astype(np.uint8).tobytes()
    visited = bytearray(h * w)
    q: collections.deque[int] = collections.deque()

    # Seed top and bottom borders
    top_base = 0
    bot_base = (h - 1) * w
    for x in range(w):
        i_top = top_base + x
        if flood_bytes[i_top] and not visited[i_top]:
            visited[i_top] = 1
            q.append(i_top)
        i_bot = bot_base + x
        if flood_bytes[i_bot] and not visited[i_bot]:
            visited[i_bot] = 1
            q.append(i_bot)

    # Seed left and right borders
    for y in range(1, h - 1):
        i_left = y * w
        if flood_bytes[i_left] and not visited[i_left]:
            visited[i_left] = 1
            q.append(i_left)
        i_right = i_left + (w - 1)
        if flood_bytes[i_right] and not visited[i_right]:
            visited[i_right] = 1
            q.append(i_right)

    # 4-connected BFS flood fill
    popleft = q.popleft
    append = q.append
    last_row_start = (h - 1) * w
    while q:
        idx = popleft()
        x = idx % w
        if x > 0:
            n = idx - 1
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if x + 1 < w:
            n = idx + 1
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if idx >= w:
            n = idx - w
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)
        if idx < last_row_start:
            n = idx + w
            if flood_bytes[n] and not visited[n]:
                visited[n] = 1
                append(n)

    bg_mask = np.frombuffer(visited, dtype=np.uint8).reshape((h, w)) != 0
    # Enclosed pure neon #00FF00-like courtyard/arch holes only; never muted roof greens (#3A7D66/#3E7A56)
    neon_holes = (g > 210.0) & (r < 70.0) & (b < 70.0)
    return bg_mask | neon_holes


def _dilate_mask_8(mask: np.ndarray, radius: int = 2) -> np.ndarray:
    """8-connected binary dilation using fast NumPy shifts."""
    cur = mask
    for _ in range(radius):
        p = np.pad(cur, 1, mode="constant", constant_values=False)
        cur = (
            p[:-2, :-2] | p[:-2, 1:-1] | p[:-2, 2:]
            | p[1:-1, :-2] | p[1:-1, 1:-1] | p[1:-1, 2:]
            | p[2:, :-2] | p[2:, 1:-1] | p[2:, 2:]
        )
    return cur


def process_sect_silhouette(cell: Image.Image) -> Image.Image:
    """Style G border-flood-fill chroma-green key + 2px fringe despill/AA + tight crop
    + 108px bottom-standing + brown Gaussian drop shadow matching cut_symbols.py.
    """
    a = np.asarray(cell.convert("RGB"), dtype=np.float32).copy()
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = g - np.maximum(r, b)

    bg_mask = _flood_fill_border_green(r, g, b)
    fringe_mask = _dilate_mask_8(bg_mask, radius=2) & (~bg_mask)

    alpha = np.ones((a.shape[0], a.shape[1]), dtype=np.float32)
    alpha[bg_mask] = 0.0

    # Apply soft AA + green-fringe despill ONLY within distance 2 of the flood-filled background mask.
    # Interior pixels (including muted pine/emerald green roofs) remain 100% opaque and untouched.
    fringe_alpha = np.clip(1.0 - (key - 25.0) / 55.0, 0.0, 1.0)
    alpha = np.where(fringe_mask, fringe_alpha, alpha)
    spill = np.maximum(0.0, key)
    a[..., 1] = np.where(fringe_mask, g - spill * 0.9, g)

    rgba = np.dstack([a, alpha * 255.0]).clip(0, 255).astype(np.uint8)

    fg_mask = rgba[..., 3] > 20
    bbox = _robust_bbox(fg_mask, min_frac=0.004)
    if bbox is None:
        return Image.new("RGBA", (SECT_SIDE, SECT_SIDE), (0, 0, 0, 0))

    x0, y0, x1, y1 = bbox
    sp = Image.fromarray(rgba[y0:y1, x0:x1], mode="RGBA")
    f = (SECT_SIDE - 2 * SECT_PAD) / max(sp.size)
    sp = sp.resize((max(1, round(sp.size[0] * f)), max(1, round(sp.size[1] * f))), Image.LANCZOS)

    sp_arr = np.asarray(sp, dtype=np.float32).copy()
    sp_arr[..., 3] = np.where(sp_arr[..., 3] < 40, 0, sp_arr[..., 3])
    sp = Image.fromarray(sp_arr.clip(0, 255).astype(np.uint8), mode="RGBA")

    canvas = Image.new("RGBA", (SECT_SIDE, SECT_SIDE), (0, 0, 0, 0))
    ox = (SECT_SIDE - sp.size[0]) // 2
    oy = SECT_SIDE - SECT_PAD - sp.size[1]

    shadow = Image.new("RGBA", (SECT_SIDE, SECT_SIDE), (0, 0, 0, 0))
    sh = Image.new("RGBA", sp.size, (40, 26, 14, 0))
    sh.putalpha(sp.getchannel("A").point(lambda v: int(v * 0.55)))
    shadow.alpha_composite(sh, (ox + 3, oy + 4))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3))

    canvas.alpha_composite(shadow)
    canvas.alpha_composite(sp, (ox, oy))
    return canvas


# ---------------------------------------------------------------------------
# Metadata index updates (traits/index.json & ui_hud.json effect_icons)
# ---------------------------------------------------------------------------

def rebuild_traits_index() -> int:
    traits_data = load_json(os.path.join(DATA_DIR, "traits.json"))
    traits_dir = os.path.join(ROOT, "assets", "icons", "traits")
    os.makedirs(traits_dir, exist_ok=True)
    pngs = {os.path.splitext(f)[0] for f in os.listdir(traits_dir) if f.endswith(".png")}

    group_order = [
        ("personality", "personality"),
        ("callings", "callings"),
        ("fate", "fate"),
        ("retired_fates", "fate"),
        ("gained", "gained"),
        ("upbringing", "upbringing"),
        ("talent", "talent"),
        ("path", "path"),
        ("lifestyle", "lifestyle"),
        ("health", "health"),
        ("coping", "coping"),
    ]
    index: dict[str, dict[str, str]] = {}
    for data_key, out_group in group_order:
        recs = traits_data.get(data_key, [])
        if isinstance(recs, dict):
            iter_ids = [str(k) for k in recs.keys()]
        elif isinstance(recs, list):
            iter_ids = [str(r["id"]) if isinstance(r, dict) else str(r) for r in recs]
        else:
            continue
        for tid in iter_ids:
            if tid in pngs and tid not in index:
                index[tid] = {"group": out_group, "file": f"traits/{tid}.png"}

    out_path = os.path.join(traits_dir, "index.json")
    payload = {
        "_doc": "Trait medallions (gen_traits.py + google_sub/slice_install.py): trait id -> group and icon under assets/icons/.",
        "icons": index,
    }
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=1, ensure_ascii=False)
        f.write("\n")
    return len(index)


def update_ui_hud_effect_icons(updates: dict[str, str]) -> int:
    """Register newly installed combat effect icons in assets/data/ui_hud.json fight_screen.effect_icons."""
    if not updates:
        return 0
    hud_path = os.path.join(DATA_DIR, "ui_hud.json")
    if not os.path.exists(hud_path):
        return 0
    hud = load_json(hud_path)
    fs = hud.setdefault("fight_screen", {})
    table = fs.setdefault("effect_icons", {})
    changed = 0
    for effect_name, rel_icon in sorted(updates.items()):
        if table.get(effect_name) != rel_icon:
            table[effect_name] = rel_icon
            changed += 1
    if changed > 0:
        with open(hud_path, "w", encoding="utf-8") as f:
            json.dump(hud, f, indent=2, ensure_ascii=False)
            f.write("\n")
    return changed


# ---------------------------------------------------------------------------
# Persistent Prompt Provenance Logging (prompt_log.jsonl + meta/<cat>_prompts.json)
# ---------------------------------------------------------------------------

def _to_repo_rel(path: str) -> str:
    """Normalize repo-internal paths to forward-slash repo-relative; keep external paths normalized."""
    if not path:
        return ""
    norm = os.path.normpath(path)
    try:
        rel = os.path.relpath(norm, ROOT)
    except ValueError:
        return norm
    if not rel.startswith("..") and not os.path.isabs(rel):
        return rel.replace("\\", "/")
    return norm


def _parse_1x1_brief_text(text: str) -> tuple[str, list[str]]:
    """Extract (prompt_used, style_refs) from a prompts_1x1 markdown brief."""
    refs: list[str] = []
    prompt_lines: list[str] = []
    section = ""
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("## "):
            heading = stripped[3:].strip().lower()
            if "reference" in heading:
                section = "refs"
            elif heading == "prompt":
                section = "prompt"
            else:
                section = "other"
            continue
        if section == "refs" and stripped.startswith("- "):
            m = re.search(r"`([^`]+)`", stripped)
            if m:
                refs.append(_to_repo_rel(m.group(1).strip()))
        elif section == "prompt":
            prompt_lines.append(line)

    prompt_text = "\n".join(prompt_lines).strip()
    if not prompt_text:
        prompt_text = text.strip()
    return prompt_text, refs


def _parse_sheet_brief_text(text: str, item_id: str, item_key: str) -> tuple[str, list[str]]:
    """Extract (effective_prompt, style_refs) for a specific item from a sprite-sheet brief."""
    refs: list[str] = []
    shared_lines: list[str] = []
    cell_line = ""
    section = ""
    needles = {f"`{item_id}`", f"`{item_key}`", f"`#{item_id}`"}

    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("## "):
            heading = stripped[3:].strip().lower()
            if "reference" in heading:
                section = "refs"
            elif "shared style" in heading:
                section = "shared"
            elif heading.startswith("cells") or heading.startswith("quadrants"):
                section = "cells"
            else:
                section = "other"
            continue
        if section == "refs" and stripped.startswith("- "):
            m = re.search(r"`([^`]+)`", stripped)
            if m:
                refs.append(_to_repo_rel(m.group(1).strip()))
        elif section == "shared":
            shared_lines.append(line)
        elif section == "cells" and stripped.startswith("- "):
            if any(n in stripped for n in needles):
                cell_line = stripped

    parts: list[str] = []
    if cell_line:
        parts.append(cell_line)
    shared_txt = "\n".join(shared_lines).strip()
    if shared_txt:
        parts.append(shared_txt)
    prompt_text = "\n".join(parts).strip() or text.strip()
    return prompt_text, refs


def _find_1x1_brief_path(category: str, item_id: str, item: dict[str, Any] | None) -> str | None:
    cands: list[str] = []
    if item:
        if category == "effects":
            key = str(item.get("key", ""))
            if key.startswith("effect_"):
                cands.append(key[len("effect_"):])
            if key:
                cands.append(key)
        iid = str(item.get("id", ""))
        if iid:
            cands.append(iid)
        key = str(item.get("key", ""))
        if key:
            cands.append(key)
    cands.append(str(item_id))
    cands.append(slugify_underscore(str(item_id)))
    for stem in cands:
        if not stem:
            continue
        p = os.path.join(PROMPTS_1X1_DIR, category, f"{stem}.md")
        if os.path.exists(p):
            return p
    return None


def _synthesize_1x1_brief(category: str, item: dict[str, Any]) -> tuple[str, list[str]]:
    """Fallback when prompts_1x1/<cat>/<id>.md was already cleaned/skipped."""
    try:
        if HERE not in sys.path:
            sys.path.insert(0, HERE)
        import build_prompts as bp

        if category == "traits":
            return _parse_1x1_brief_text(bp.render_1x1_trait_brief(item))
        if category == "sects":
            return _parse_1x1_brief_text(bp.render_1x1_sect_brief(item))
        if category == "ui":
            return _parse_1x1_brief_text(bp.render_1x1_ui_brief(item))
        if category == "effects":
            return _parse_1x1_brief_text(bp.render_1x1_effect_brief(item))
        if category == "techniques":
            return _parse_1x1_brief_text(bp.render_1x1_technique_brief(item, str(item.get("element_group", "none"))))
        if category == "arts":
            return _parse_1x1_brief_text(bp.render_1x1_art_brief(item, bp.build_existing_arts_by_hue()))
        if category == "named_items":
            return _parse_1x1_brief_text(bp.render_1x1_named_item_brief(item, bp.build_existing_named_by_family()))
    except Exception:
        pass
    subj = str(item.get("subject", item.get("look", item.get("name", ""))))
    return subj, []


def _resolve_provenance_fields(
    category: str,
    item_id: str,
    item: dict[str, Any] | None,
    mode: str,
    prompt_used: str | None = None,
    prompt_file: str | None = None,
    style_refs: list[str] | None = None,
    source_painting: str | None = None,
    batch_id: str | None = None,
) -> tuple[str, list[str], str | None]:
    resolved_prompt = (prompt_used or "").strip()
    resolved_refs: list[str] = [_to_repo_rel(r) for r in (style_refs or []) if str(r).strip()]
    resolved_painting = _to_repo_rel(source_painting) if source_painting else None

    if resolved_painting is None and category == "sects" and item and item.get("painting"):
        resolved_painting = _to_repo_rel(str(item["painting"]))

    if prompt_file and os.path.exists(prompt_file):
        text = open(prompt_file, encoding="utf-8").read()
        if mode.startswith("sheet_"):
            ikey = str(item.get("key", item_id)) if item else item_id
            p_txt, p_refs = _parse_sheet_brief_text(text, str(item_id), ikey)
        else:
            p_txt, p_refs = _parse_1x1_brief_text(text)
        if not resolved_prompt:
            resolved_prompt = p_txt
        if not resolved_refs:
            resolved_refs = p_refs

    if not resolved_prompt or not resolved_refs:
        if mode.startswith("sheet_") and batch_id:
            sheet_brief = os.path.join(PROMPTS_DIR, category, f"{batch_id}.md")
            if os.path.exists(sheet_brief):
                text = open(sheet_brief, encoding="utf-8").read()
                ikey = str(item.get("key", item_id)) if item else item_id
                p_txt, p_refs = _parse_sheet_brief_text(text, str(item_id), ikey)
                if not resolved_prompt:
                    resolved_prompt = p_txt
                if not resolved_refs:
                    resolved_refs = p_refs
        else:
            brief_path = _find_1x1_brief_path(category, item_id, item)
            if brief_path:
                text = open(brief_path, encoding="utf-8").read()
                p_txt, p_refs = _parse_1x1_brief_text(text)
                if not resolved_prompt:
                    resolved_prompt = p_txt
                if not resolved_refs:
                    resolved_refs = p_refs
            elif item:
                p_txt, p_refs = _synthesize_1x1_brief(category, item)
                if not resolved_prompt:
                    resolved_prompt = p_txt
                if not resolved_refs:
                    resolved_refs = p_refs

    return resolved_prompt, resolved_refs, resolved_painting


def record_provenance(
    *,
    category: str,
    item_id: str,
    mode: str,
    raw_image_path: str,
    installed_paths: list[str],
    prompt_used: str,
    style_refs: list[str],
    source_painting: str | None = None,
    notes: str = "",
    timestamp: str | None = None,
) -> dict[str, Any]:
    """Append provenance record to prompt_log.jsonl and upsert meta/<category>_prompts.json."""
    rec: dict[str, Any] = {
        "timestamp": timestamp or datetime.now().astimezone().isoformat(timespec="seconds"),
        "category": category,
        "id": str(item_id),
        "mode": mode,
        "raw_image_path": _to_repo_rel(raw_image_path),
        "installed_paths": [_to_repo_rel(p) for p in installed_paths],
        "prompt_used": prompt_used,
        "style_refs": [_to_repo_rel(r) for r in style_refs],
        "source_painting": _to_repo_rel(source_painting) if source_painting else None,
        "notes": notes or "",
    }

    os.makedirs(os.path.dirname(PROMPT_LOG_PATH), exist_ok=True)
    line = json.dumps(rec, ensure_ascii=False) + "\n"
    if PROMPT_LOG_PATH.endswith(".gz"):
        with gzip.open(PROMPT_LOG_PATH, "at", encoding="utf-8", compresslevel=9) as f:
            f.write(line)
    else:
        with open(PROMPT_LOG_PATH, "a", encoding="utf-8") as f:
            f.write(line)

    os.makedirs(META_DIR, exist_ok=True)
    meta_path = os.path.join(META_DIR, f"{category}_prompts.json")
    if os.path.exists(meta_path):
        meta_doc = load_json(meta_path)
        if not isinstance(meta_doc, dict):
            meta_doc = {}
    else:
        meta_doc = {}
    meta_doc[str(item_id)] = rec
    ordered = {k: meta_doc[k] for k in sorted(meta_doc.keys(), key=lambda x: (int(x) if x.isdigit() else 10**9, x))}
    with open(meta_path, "w", encoding="utf-8") as f:
        json.dump(ordered, f, indent=2, ensure_ascii=False)
        f.write("\n")

    return rec


# ---------------------------------------------------------------------------
# Single-item & Batch-Map installation (1-by-1 full-res mode)
# ---------------------------------------------------------------------------

def _lookup_manifest_item(item_id: str, manifest_index: dict[str, dict[str, Any]]) -> dict[str, Any] | None:
    raw = str(item_id).strip()
    return (
        manifest_index.get(raw)
        or manifest_index.get(raw.lower())
        or manifest_index.get(slugify_underscore(raw))
    )


def resolve_single_target(
    category: str,
    item_id: str,
    manifest_index: dict[str, dict[str, Any]],
) -> tuple[str, str | None, str | None]:
    """Return (target_rel, target_256_rel_or_None, effect_display_name_or_None)."""
    raw = str(item_id).strip()
    it = _lookup_manifest_item(raw, manifest_index)

    if category == "traits":
        tid = str(it["id"]) if it else raw
        return f"assets/icons/traits/{tid}.png", None, None

    if category == "ui":
        uid = str(it["id"]) if it else raw
        return f"assets/icons/ui/{uid}.png", None, None

    if category == "sects":
        if it:
            sid = str(it["id"])
        else:
            sid = raw[len("place_"):] if raw.startswith("place_") and raw[len("place_"):].isdigit() else raw
        return f"assets/map/symbols/places/{sid}.png", None, None

    if category == "techniques":
        if it:
            return str(it["target"]), None, None
        slug = raw.replace("-", "_").lower()
        key = slug if slug.startswith("tech_") else f"tech_{slug}"
        return f"assets/icons/techniques/{key}.png", None, None

    if category == "arts":
        if it:
            return str(it["target"]), str(it["target_256"]), None
        slug = raw.replace("-", "_").lower()
        key = slug if slug.startswith("art_") else f"art_{slug}"
        return f"assets/icons/arts/{key}.png", f"assets/icons/arts/{key}@256.png", None

    if category == "named_items":
        if it:
            return str(it["target"]), None, None
        key = raw if raw.startswith("named_") else f"named_{raw}"
        return f"assets/icons/items/{key}.png", None, None

    if category == "effects":
        if it:
            target = str(it["target"])
            eff_name = str(it.get("id", it.get("name", raw)))
            return target, None, eff_name
        slug = slugify_underscore(raw)
        key = slug if slug.startswith("effect_") else f"effect_{slug}"
        return f"assets/icons/status/{key}.png", None, raw

    if category == "buffs_debuffs":
        if it:
            return str(it["target"]), None, None
        slug = slugify_underscore(raw)
        return f"assets/icons/status/{slug}.png", None, None

    raise ValueError(f"Unsupported category: {category}")


def install_single_item(
    category: str,
    item_id: str,
    image_path: str,
    manifest_index: dict[str, dict[str, Any]],
    effect_updates: dict[str, str],
    dry_run: bool = False,
    prompt_used: str | None = None,
    prompt_file: str | None = None,
    style_refs: list[str] | None = None,
    source_painting: str | None = None,
    notes: str = "",
    log_provenance: bool = True,
) -> int:
    if not os.path.exists(image_path):
        raise FileNotFoundError(f"Input image not found for {category}/{item_id}: {image_path}")

    it = _lookup_manifest_item(item_id, manifest_index)
    canonical_id = str(it["id"]) if it and "id" in it else str(item_id).strip()
    target_rel, target_256_rel, effect_name = resolve_single_target(category, item_id, manifest_index)
    target_abs = os.path.join(ROOT, target_rel)

    if dry_run:
        extra = f" + {target_256_rel}" if target_256_rel else ""
        print(f"  [dry] {category}/{canonical_id} -> {target_rel}{extra} (from {image_path})")
        return 1

    src = Image.open(image_path)
    os.makedirs(os.path.dirname(target_abs), exist_ok=True)
    installed_paths = [target_rel.replace("\\", "/")]

    if category in ("traits", "ui"):
        out_im = process_circle_medallion(src, size=128)
        out_im.save(target_abs)
    elif category == "sects":
        out_im = process_sect_silhouette(src)
        out_im.save(target_abs)
    elif category == "arts":
        im128, im256 = process_square_icon(src, sizes=(128, 256))
        im128.save(target_abs)
        if target_256_rel:
            t256_abs = os.path.join(ROOT, target_256_rel)
            os.makedirs(os.path.dirname(t256_abs), exist_ok=True)
            im256.save(t256_abs)
            installed_paths.append(target_256_rel.replace("\\", "/"))
    elif category in ("effects", "buffs_debuffs"):
        (im256,) = process_square_icon(src, sizes=(256,))
        im256.save(target_abs)
        if category == "effects" and effect_name:
            rel_under_icons = target_rel.replace("\\", "/")
            if rel_under_icons.startswith("assets/icons/"):
                rel_under_icons = rel_under_icons[len("assets/icons/"):]
            effect_updates[effect_name] = rel_under_icons
    else:
        (im128,) = process_square_icon(src, sizes=(128,))
        im128.save(target_abs)

    if log_provenance:
        p_used, s_refs, s_paint = _resolve_provenance_fields(
            category=category,
            item_id=canonical_id,
            item=it,
            mode="1x1",
            prompt_used=prompt_used,
            prompt_file=prompt_file,
            style_refs=style_refs,
            source_painting=source_painting,
        )
        record_provenance(
            category=category,
            item_id=canonical_id,
            mode="1x1",
            raw_image_path=image_path,
            installed_paths=installed_paths,
            prompt_used=p_used,
            style_refs=s_refs,
            source_painting=s_paint,
            notes=notes,
        )

    extra = f" + {target_256_rel}" if target_256_rel else ""
    print(f"  ok  {category}/{canonical_id} -> {target_rel}{extra}")
    return 1


# ---------------------------------------------------------------------------
# Sprite-sheet batch installation (legacy 2x2 / 3x3 sheets)
# ---------------------------------------------------------------------------

def install_batch(
    category: str,
    batch: dict[str, Any],
    sheet_path: str,
    effect_updates: dict[str, str],
    dry_run: bool = False,
    prompt_file: str | None = None,
    notes: str = "",
    log_provenance: bool = True,
) -> int:
    if not os.path.exists(sheet_path):
        raise FileNotFoundError(f"Sheet not found: {sheet_path}")

    cols, rows = int(batch["grid"][0]), int(batch["grid"][1])
    sheet_mode = f"sheet_{cols}x{rows}"
    split_mode = "chroma" if category == "sects" else "dark"
    sheet_im = Image.open(sheet_path)
    cells = split_sheet(sheet_im, cols, rows, mode=split_mode)

    installed = 0
    for item in batch["items"]:
        slot = int(item["slot"])
        if slot >= len(cells):
            print(f"  WARN: slot {slot} out of range for {batch['batch_id']}", file=sys.stderr)
            continue
        cell = cells[slot]
        mode = str(item.get("output_mode", ""))
        target_rel = str(item["target"]).replace("\\", "/")
        target = os.path.join(ROOT, target_rel)

        if dry_run:
            print(f"  [dry] slot {slot} ({item.get('pos', '')}) {item['key']} -> {target_rel} (cell {cell.size})")
            installed += 1
            continue

        os.makedirs(os.path.dirname(target), exist_ok=True)
        installed_paths = [target_rel]
        if mode == "rgba_circle_128" or category in ("traits", "ui"):
            out_im = process_circle_medallion(cell, size=128)
            out_im.save(target)
        elif mode == "sect_silhouette_128" or category == "sects":
            out_im = process_sect_silhouette(cell)
            out_im.save(target)
        elif mode == "rgb_art_128_256" or category == "arts":
            im128, im256 = process_square_icon(cell, sizes=(128, 256))
            im128.save(target)
            target_256_rel = str(item["target_256"]).replace("\\", "/")
            target_256 = os.path.join(ROOT, target_256_rel)
            os.makedirs(os.path.dirname(target_256), exist_ok=True)
            im256.save(target_256)
            installed_paths.append(target_256_rel)
        elif mode in ("rgb_effect_256",) or category in ("effects", "buffs_debuffs"):
            (im256,) = process_square_icon(cell, sizes=(256,))
            im256.save(target)
            if category == "effects":
                eff_name = str(item.get("id", item.get("name", "")))
                rel_under_icons = target_rel
                if rel_under_icons.startswith("assets/icons/"):
                    rel_under_icons = rel_under_icons[len("assets/icons/"):]
                if eff_name:
                    effect_updates[eff_name] = rel_under_icons
        else:
            (im128,) = process_square_icon(cell, sizes=(128,))
            im128.save(target)

        if log_provenance:
            item_id = str(item.get("id", item.get("key", slot)))
            p_used, s_refs, s_paint = _resolve_provenance_fields(
                category=category,
                item_id=item_id,
                item=item,
                mode=sheet_mode,
                prompt_file=prompt_file,
                batch_id=str(batch.get("batch_id", "")),
            )
            slot_note = f"batch={batch.get('batch_id', '')} slot={slot} ({item.get('pos', '')})"
            full_notes = f"{slot_note}; {notes}" if notes else slot_note
            record_provenance(
                category=category,
                item_id=item_id,
                mode=sheet_mode,
                raw_image_path=sheet_path,
                installed_paths=installed_paths,
                prompt_used=p_used,
                style_refs=s_refs,
                source_painting=s_paint,
                notes=full_notes,
            )

        installed += 1
        print(f"  ok  slot {slot} ({item.get('pos', '')}) -> {target_rel}")

    return installed


def main() -> int:
    ap = argparse.ArgumentParser(description="Install 1x1 images or slice sprite sheets into the game repo.")
    ap.add_argument("--category", choices=CATEGORIES, help="Asset category.")
    ap.add_argument("--single", action="store_true", help="Install one full-res 1-by-1 image (--category, --id, --image).")
    ap.add_argument("--id", dest="item_id", help="Item id for --single mode.")
    ap.add_argument("--image", help="Input image path (PNG/JPG/WEBP) for --single mode.")
    ap.add_argument(
        "--batch-map",
        help=(
            "JSON file mapping {<item_id>: <image_path>} or "
            "{<item_id>: {'image_path': ..., 'prompt_used': ..., 'style_refs': [...], 'notes': ...}} "
            "for wave 1x1 install (--category required)."
        ),
    )
    ap.add_argument("--batch", help="Batch id from the category manifest (sprite-sheet mode).")
    ap.add_argument("--sheet", help="Path to the input sprite sheet PNG.")
    ap.add_argument("--all-present", action="store_true", help="Auto-install all sheets found under sheets/<cat>/<batch_id>.png.")
    ap.add_argument("--prompt-file", help="Optional path to prompt brief .md/.txt file to record in prompt provenance logs.")
    ap.add_argument("--notes", default="", help="Optional provenance notes string appended to logged records.")
    ap.add_argument("--no-log", action="store_true", help="Skip appending to prompt_log.jsonl / meta/<cat>_prompts.json.")
    ap.add_argument("--rebuild-traits-index", action="store_true", help="Rebuild assets/icons/traits/index.json from disk.")
    ap.add_argument("--dry-run", action="store_true", help="Preview processing without writing output files.")
    args = ap.parse_args()

    if args.rebuild_traits_index and not (args.all_present or args.batch or args.single or args.batch_map):
        n = rebuild_traits_index()
        print(f"Rebuilt assets/icons/traits/index.json ({n} icons)")
        return 0

    total_installed = 0
    traits_touched = False
    effect_updates: dict[str, str] = {}
    do_log = not args.no_log

    if args.single:
        if not (args.category and args.item_id and args.image):
            ap.error("--single requires --category, --id, and --image.")
        idx = load_items_index_for_category(args.category)
        total_installed += install_single_item(
            args.category,
            args.item_id,
            args.image,
            idx,
            effect_updates,
            dry_run=args.dry_run,
            prompt_file=args.prompt_file,
            notes=args.notes,
            log_provenance=do_log,
        )
        if args.category == "traits":
            traits_touched = True

    elif args.batch_map:
        if not args.category:
            ap.error("--batch-map requires --category.")
        if not os.path.exists(args.batch_map):
            ap.error(f"Batch map JSON not found: {args.batch_map}")
        mapping = load_json(args.batch_map)
        if not isinstance(mapping, dict):
            ap.error("--batch-map JSON must be an object mapping {<item_id>: <image_path or entry dict>, ...}.")
        idx = load_items_index_for_category(args.category)
        print(f"[{args.category}] Installing {len(mapping)} item(s) from {args.batch_map} ...")
        for item_id, spec in mapping.items():
            if isinstance(spec, dict):
                img_path = str(spec.get("image_path") or spec.get("image") or "")
                p_used = spec.get("prompt_used") or spec.get("prompt")
                p_file = spec.get("prompt_file") or args.prompt_file
                s_refs = spec.get("style_refs")
                s_paint = spec.get("source_painting")
                item_notes = str(spec.get("notes") or args.notes or "")
            else:
                img_path = str(spec)
                p_used = None
                p_file = args.prompt_file
                s_refs = None
                s_paint = None
                item_notes = args.notes
            total_installed += install_single_item(
                args.category,
                str(item_id),
                img_path,
                idx,
                effect_updates,
                dry_run=args.dry_run,
                prompt_used=p_used,
                prompt_file=p_file,
                style_refs=s_refs,
                source_painting=s_paint,
                notes=item_notes,
                log_provenance=do_log,
            )
        if args.category == "traits":
            traits_touched = True

    elif args.all_present:
        cats = [args.category] if args.category else list(CATEGORIES)
        for cat in cats:
            cat_dir = os.path.join(SHEETS_DIR, cat)
            if not os.path.isdir(cat_dir):
                continue
            batches = load_batches_for_category(cat)
            for batch_id, batch in batches.items():
                sheet_file = os.path.join(cat_dir, f"{batch_id}.png")
                if not os.path.exists(sheet_file):
                    continue
                print(f"[{cat}] Installing {batch_id} from {os.path.relpath(sheet_file, ROOT)} ...")
                total_installed += install_batch(
                    cat,
                    batch,
                    sheet_file,
                    effect_updates,
                    dry_run=args.dry_run,
                    prompt_file=args.prompt_file,
                    notes=args.notes,
                    log_provenance=do_log,
                )
                if cat == "traits":
                    traits_touched = True

    else:
        if not (args.category and args.batch and args.sheet):
            ap.error(
                "Provide (--single --category --id --image), (--batch-map --category), "
                "(--category --batch --sheet), --all-present, or --rebuild-traits-index."
            )
        batches = load_batches_for_category(args.category)
        if args.batch not in batches:
            ap.error(f"Batch '{args.batch}' not found in {args.category} manifest. Available: {list(batches)[:10]}")
        print(f"[{args.category}] Installing {args.batch} from {args.sheet} ...")
        total_installed += install_batch(
            args.category,
            batches[args.batch],
            args.sheet,
            effect_updates,
            dry_run=args.dry_run,
            prompt_file=args.prompt_file,
            notes=args.notes,
            log_provenance=do_log,
        )
        if args.category == "traits":
            traits_touched = True

    if (traits_touched or args.rebuild_traits_index) and not args.dry_run:
        n = rebuild_traits_index()
        print(f"Rebuilt assets/icons/traits/index.json ({n} icons)")

    if effect_updates and not args.dry_run:
        changed = update_ui_hud_effect_icons(effect_updates)
        print(f"Updated assets/data/ui_hud.json fight_screen.effect_icons (+{changed} entries)")

    print(f"Done. Installed {total_installed} asset(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
