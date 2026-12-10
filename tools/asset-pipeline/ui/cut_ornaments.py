#!/usr/bin/env python3
"""Cut and install the 6 Ornate Rosewood & Brass UI Chrome Ornaments (Track 2 / B5) from chroma-green masters.

Reads raw painted chroma-green (#00FF00) masters from:
  build/ui-eyecandy-raw/orn_crest_socket.png    (1024x1024)
  build/ui-eyecandy-raw/orn_corner_and_pin.png  (1536x1024)
  build/ui-eyecandy-raw/orn_bars_sheet.png      (1536x1024)

Outputs both 2x and _1x sRGB 8-bit RGBA PNGs into assets/ui/ornaments/ and registers them in assets/ui/kit.json
(preserving all existing kit.json pieces verbatim):
  1. divider_brass_filigree.png  (512x24)  + _1x (256x12)
  2. header_ribbon_wood.png      (320x56)  + _1x (160x28)
  3. corner_flourish_brass.png   (64x64)   + _1x (32x32)
  4. crest_socket_realm.png      (160x160) + _1x (80x80)
  5. rarity_ribbon_mask.png      (128x36)  + _1x (64x18)
  6. tooltip_pin_brass.png       (48x48)   + _1x (24x24)

Usage (repo root):
  python -I tools/asset-pipeline/ui/cut_ornaments.py cut
  python -I tools/asset-pipeline/ui/cut_ornaments.py check
"""

from __future__ import annotations

import collections
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

REPO_ROOT = Path(__file__).resolve().parents[3]
RAW_DIR = REPO_ROOT / "build" / "ui-eyecandy-raw"
UI_DIR = REPO_ROOT / "assets" / "ui"
ORN_DIR = UI_DIR / "ornaments"
KIT_JSON = UI_DIR / "kit.json"

EXPECTED_SPECS = {
    "divider_brass_filigree": {"size": (512, 24), "margins": [48, 4, 48, 4], "border_zero": False},
    "header_ribbon_wood": {"size": (320, 56), "margins": [44, 12, 44, 12], "border_zero": False},
    "corner_flourish_brass": {"size": (64, 64), "margins": [0, 0, 0, 0], "border_zero": False},
    "crest_socket_realm": {"size": (160, 160), "margins": [32, 32, 32, 32], "border_zero": True},
    "rarity_ribbon_mask": {"size": (128, 36), "margins": [20, 8, 20, 8], "border_zero": False},
    "tooltip_pin_brass": {"size": (48, 48), "margins": [0, 0, 0, 0], "border_zero": True},
}


def _dilate_mask(mask: np.ndarray, radius: int) -> np.ndarray:
    if radius <= 0:
        return mask
    im = Image.fromarray((mask.astype(np.uint8) * 255), mode="L")
    im = im.filter(ImageFilter.MaxFilter(2 * radius + 1))
    return np.asarray(im) > 127


def _border_flood_mask(candidate: np.ndarray) -> np.ndarray:
    h, w = candidate.shape
    visited = np.zeros((h, w), dtype=bool)
    q: collections.deque[tuple[int, int]] = collections.deque()

    for x in range(w):
        if candidate[0, x] and not visited[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if candidate[h - 1, x] and not visited[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if candidate[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if candidate[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        if cy > 0 and candidate[cy - 1, cx] and not visited[cy - 1, cx]:
            visited[cy - 1, cx] = True
            q.append((cy - 1, cx))
        if cy + 1 < h and candidate[cy + 1, cx] and not visited[cy + 1, cx]:
            visited[cy + 1, cx] = True
            q.append((cy + 1, cx))
        if cx > 0 and candidate[cy, cx - 1] and not visited[cy, cx - 1]:
            visited[cy, cx - 1] = True
            q.append((cy, cx - 1))
        if cx + 1 < w and candidate[cy, cx + 1] and not visited[cy, cx + 1]:
            visited[cy, cx + 1] = True
            q.append((cy, cx + 1))

    return visited


def key_green(path: Path) -> np.ndarray:
    """Border-seeded chroma-green key + interior pure-green hole punch + Porter-Duff edge despill."""
    arr = np.asarray(Image.open(path).convert("RGB")).astype(np.float32)
    r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
    h, w, _ = arr.shape

    border_samples = np.concatenate(
        [
            arr[0:10, 0:10].reshape(-1, 3),
            arr[0:10, w - 10 : w].reshape(-1, 3),
            arr[h - 10 : h, 0:10].reshape(-1, 3),
            arr[h - 10 : h, w - 10 : w].reshape(-1, 3),
        ],
        axis=0,
    )
    bg_rgb = np.median(border_samples, axis=0)
    excess = g - np.maximum(r, b)
    bg_dist = np.linalg.norm(arr - bg_rgb[None, None, :], axis=-1)

    bg_candidate = (excess > 18.0) | (bg_dist < 54.0)
    ext_bg = _border_flood_mask(bg_candidate)
    pure_holes = excess > 22.0
    key_zone = _dilate_mask(ext_bg | pure_holes, radius=3)

    raw_alpha = np.clip(1.0 - (excess - 14.0) / 48.0, 0.0, 1.0)
    alpha = np.where(key_zone, raw_alpha, 1.0)
    alpha = np.where(key_zone & (alpha < 0.10), 0.0, alpha)

    edge = key_zone & (alpha > 0.0) & (alpha < 0.995)
    a_safe = np.maximum(alpha, 0.20)[..., None]
    decontam = np.clip((arr - (1.0 - alpha[..., None]) * bg_rgb[None, None, :]) / a_safe, 0.0, 255.0)
    out_rgb = np.where(edge[..., None], decontam, arr)

    # None of the 6 brass/rosewood/ivory ornaments contain green: remove any residual green bounce globally
    nr, ng, nb = out_rgb[..., 0], out_rgb[..., 1], out_rgb[..., 2]
    spill = np.maximum(0.0, ng - np.maximum(nr, nb))
    ng = np.where(alpha > 0.0, ng - spill * 0.98, ng)
    out_rgb = np.stack([nr, ng, nb], axis=-1)
    out_rgb = np.where((alpha > 0.0)[..., None], out_rgb, 0.0)

    return np.dstack([out_rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)


def _runs(mask_1d: np.ndarray, min_len: int = 12, gap_tol: int = 10) -> list[tuple[int, int]]:
    idxs = np.where(mask_1d)[0]
    if len(idxs) == 0:
        return []
    splits = np.where(np.diff(idxs) > gap_tol)[0] + 1
    out: list[tuple[int, int]] = []
    for grp in np.split(idxs, splits):
        if len(grp) and (grp[-1] - grp[0] + 1) >= min_len:
            out.append((int(grp[0]), int(grp[-1]) + 1))
    return out


def _trim_rgba(rgba: np.ndarray, alpha_thresh: int = 64, pad: int = 4) -> np.ndarray:
    a = rgba[..., 3]
    ys, xs = np.nonzero(a > alpha_thresh)
    if len(xs) == 0:
        raise RuntimeError("Empty RGBA crop after thresholding")
    h, w = a.shape
    x0 = max(0, int(xs.min()) - pad)
    x1 = min(w, int(xs.max()) + 1 + pad)
    y0 = max(0, int(ys.min()) - pad)
    y1 = min(h, int(ys.max()) + 1 + pad)
    return rgba[y0:y1, x0:x1]


def _mirror_lr_average(img: Image.Image) -> Image.Image:
    """Enforce exact horizontal left-right symmetry by alpha-weighted blending with flipped copy."""
    a = np.asarray(img).astype(np.float32)
    b = a[:, ::-1, :]
    wa = a[..., 3:4]
    wb = b[..., 3:4]
    wsum = wa + wb
    rgb = np.where(wsum > 1e-3, (a[..., :3] * wa + b[..., :3] * wb) / np.maximum(wsum, 1e-3), 0.0)
    alpha = 0.5 * (wa + wb)
    out = np.concatenate([rgb, alpha], axis=-1).clip(0, 255).astype(np.uint8)
    out[out[..., 3] < 8, 3] = 0
    out[out[..., 3] == 0, :3] = 0
    return Image.fromarray(out, mode="RGBA")


def _stabilize_nineslice_center(img: Image.Image, margin_x: int, blend: float = 0.55) -> Image.Image:
    """Gently smooth horizontal luminance drift inside the 9-slice stretch zone so stretching shows zero seams."""
    arr = np.asarray(img).astype(np.float32)
    h, w, _ = arr.shape
    x0, x1 = margin_x, w - margin_x
    if x1 <= x0 + 4:
        return img
    mid = arr[:, x0:x1, :]
    col_profile = np.median(mid, axis=1, keepdims=True)
    # Feather smoothly near margin_x so there is no hard transition step
    xs = np.linspace(0.0, 1.0, x1 - x0, dtype=np.float32)
    feather = np.minimum(xs, 1.0 - xs) * 6.0
    feather = np.clip(feather, 0.0, 1.0)[None, :, None] * blend
    arr[:, x0:x1, :3] = mid[..., :3] * (1.0 - feather) + col_profile[..., :3] * feather
    return Image.fromarray(arr.clip(0, 255).astype(np.uint8), mode="RGBA")


def _save_pair(img: Image.Image, name: str, zero_border: bool = False) -> tuple[int, int]:
    ORN_DIR.mkdir(parents=True, exist_ok=True)
    arr = np.asarray(img).copy()
    if zero_border:
        arr[0, :, 3] = 0
        arr[-1, :, 3] = 0
        arr[:, 0, 3] = 0
        arr[:, -1, 3] = 0
    arr[arr[..., 3] == 0, :3] = 0
    im2 = Image.fromarray(arr, mode="RGBA")
    im2.save(ORN_DIR / f"{name}.png", optimize=True)
    im1 = im2.resize((max(1, im2.width // 2), max(1, im2.height // 2)), Image.LANCZOS)
    arr1 = np.asarray(im1).copy()
    if zero_border:
        arr1[0, :, 3] = 0
        arr1[-1, :, 3] = 0
        arr1[:, 0, 3] = 0
        arr1[:, -1, 3] = 0
    arr1[arr1[..., 3] == 0, :3] = 0
    Image.fromarray(arr1, mode="RGBA").save(ORN_DIR / f"{name}_1x.png", optimize=True)
    return im2.size


def cut_crest_socket() -> tuple[int, int]:
    rgba = key_green(RAW_DIR / "orn_crest_socket.png")
    crop = _trim_rgba(rgba, alpha_thresh=72, pad=4)
    im = Image.fromarray(crop, mode="RGBA")
    # Center inside 148x148 on 160x160 RGBA -> strict border alpha == 0 on both 2x and 1x
    scale = 148.0 / max(im.width, im.height)
    nw, nh = max(1, int(round(im.width * scale))), max(1, int(round(im.height * scale)))
    resized = im.resize((nw, nh), Image.LANCZOS)
    canvas = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((160 - nw) // 2, (160 - nh) // 2))
    canvas = _mirror_lr_average(canvas)
    return _save_pair(canvas, "crest_socket_realm", zero_border=True)


def cut_corner_and_pin() -> tuple[tuple[int, int], tuple[int, int]]:
    rgba = key_green(RAW_DIR / "orn_corner_and_pin.png")
    h, w, _ = rgba.shape
    solid = rgba[..., 3] > 96
    x_runs = _runs(solid.any(axis=0), min_len=60, gap_tol=24)
    if len(x_runs) >= 2:
        # Take the two widest runs, ordered left to right
        x_runs_sorted = sorted(x_runs, key=lambda r: r[1] - r[0], reverse=True)[:2]
        x_runs_sorted.sort(key=lambda r: r[0])
        left_band = rgba[:, x_runs_sorted[0][0] : x_runs_sorted[0][1]]
        right_band = rgba[:, x_runs_sorted[1][0] : x_runs_sorted[1][1]]
    else:
        left_band = rgba[:, : w // 2]
        right_band = rgba[:, w // 2 :]

    # 1) corner_flourish_brass (64x64): top-left aligned with 3px outer inset so both 2x & 1x stay border-clean
    c_crop = _trim_rgba(left_band, alpha_thresh=72, pad=3)
    c_im = Image.fromarray(c_crop, mode="RGBA")
    scale = 58.0 / max(c_im.width, c_im.height)
    nw, nh = max(1, int(round(c_im.width * scale))), max(1, int(round(c_im.height * scale)))
    c_res = c_im.resize((nw, nh), Image.LANCZOS)
    c_canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    c_canvas.alpha_composite(c_res, (3, 3))
    sz_corner = _save_pair(c_canvas, "corner_flourish_brass", zero_border=True)

    # 2) tooltip_pin_brass (48x48): centered in 40x40 with strict border alpha == 0 on both 2x and 1x
    p_crop = _trim_rgba(right_band, alpha_thresh=72, pad=3)
    p_im = Image.fromarray(p_crop, mode="RGBA")
    scale = 40.0 / max(p_im.width, p_im.height)
    pw, ph = max(1, int(round(p_im.width * scale))), max(1, int(round(p_im.height * scale)))
    p_res = p_im.resize((pw, ph), Image.LANCZOS)
    p_canvas = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    p_canvas.alpha_composite(p_res, ((48 - pw) // 2, (48 - ph) // 2))
    sz_pin = _save_pair(p_canvas, "tooltip_pin_brass", zero_border=True)
    return sz_corner, sz_pin


def cut_bars_sheet() -> tuple[tuple[int, int], tuple[int, int], tuple[int, int]]:
    rgba = key_green(RAW_DIR / "orn_bars_sheet.png")
    h, w, _ = rgba.shape
    solid = rgba[..., 3] > 96
    y_runs = _runs(solid.any(axis=1), min_len=36, gap_tol=18)
    if len(y_runs) >= 3:
        # Keep the 3 largest-area horizontal bands, ordered top -> bottom
        def band_area(yr: tuple[int, int]) -> int:
            return int(solid[yr[0] : yr[1], :].sum())

        top3 = sorted(y_runs, key=band_area, reverse=True)[:3]
        top3.sort(key=lambda r: r[0])
        bands = [rgba[y0:y1, :] for y0, y1 in top3]
    else:
        # Fallback: split equally into 3 horizontal thirds
        t = h // 3
        bands = [rgba[0:t, :], rgba[t : 2 * t, :], rgba[2 * t : h, :]]

    # 1) divider_brass_filigree (512x24) — preserve un-squished central diamond knot + graceful tapered wings
    div_crop = _trim_rgba(bands[0], alpha_thresh=64, pad=2)
    div_im = _mirror_lr_average(Image.fromarray(div_crop, mode="RGBA"))
    dw, dh = div_im.size
    # Split symmetrically into left wing | central knot (~26% width) | right wing
    c0 = int(round(dw * 0.37))
    c1 = dw - c0
    # Scale central knot cleanly to height=20 (leaving 2px vertical margin at 2x -> 1px clean at 1x)
    knot_w = max(44, min(110, int(round((c1 - c0) * (20.0 / max(1, dh)) * 1.15))))
    if knot_w % 2 != 0:
        knot_w += 1
    wing_w = (504 - knot_w) // 2
    left_res = div_im.crop((0, 0, c0, dh)).resize((wing_w, 20), Image.LANCZOS)
    knot_res = div_im.crop((c0, 0, c1, dh)).resize((knot_w, 20), Image.LANCZOS)
    right_res = left_res.transpose(Image.FLIP_LEFT_RIGHT)
    div_joined = Image.new("RGBA", (wing_w * 2 + knot_w, 20), (0, 0, 0, 0))
    div_joined.paste(left_res, (0, 0))
    div_joined.paste(knot_res, (wing_w, 0))
    div_joined.paste(right_res, (wing_w + knot_w, 0))
    div_canvas = Image.new("RGBA", (512, 24), (0, 0, 0, 0))
    div_canvas.alpha_composite(div_joined, ((512 - div_joined.width) // 2, 2))
    sz_div = _save_pair(div_canvas, "divider_brass_filigree", zero_border=True)

    # 2) header_ribbon_wood (320x56) — rosewood center clamped to Art Bible §4 (<= #40291B under text)
    hdr_crop = _trim_rgba(bands[1], alpha_thresh=72, pad=1)
    hdr_im = Image.fromarray(hdr_crop, mode="RGBA").resize((320, 56), Image.LANCZOS)
    hdr_im = _mirror_lr_average(hdr_im)
    hdr_im = _stabilize_nineslice_center(hdr_im, margin_x=44, blend=0.60)
    # Art Bible §4 compliance: keep interior rosewood behind text dark enough for Bone #E8D9B5 (>= 9.7:1)
    harr = np.asarray(hdr_im).astype(np.float32)
    inner = harr[14:42, 44:276, :3]
    lum_in = inner.mean(axis=2)
    if float(np.percentile(lum_in, 90)) > 56.0:
        scale_dark = 46.0 / max(1.0, float(np.percentile(lum_in, 90)))
        harr[14:42, 44:276, :3] = np.clip(inner * scale_dark, 0.0, 255.0)
    hdr_im = Image.fromarray(harr.clip(0, 255).astype(np.uint8), mode="RGBA")
    sz_hdr = _save_pair(hdr_im, "header_ribbon_wood")

    # 3) rarity_ribbon_mask (128x36) — clean neutral high-value ivory/silver silk for self_modulate tinting
    rar_crop = _trim_rgba(bands[2], alpha_thresh=72, pad=1)
    rar_im = Image.fromarray(rar_crop, mode="RGBA").resize((128, 36), Image.LANCZOS)
    rar_im = _mirror_lr_average(rar_im)
    rar_im = _stabilize_nineslice_center(rar_im, margin_x=20, blend=0.60)
    # Convert to pure neutral luminance with preserved bevel/silk contrast (145..252) so self_modulate tints cleanly
    rarr = np.asarray(rar_im).astype(np.float32)
    alpha_r = rarr[..., 3]
    lum = 0.299 * rarr[..., 0] + 0.587 * rarr[..., 1] + 0.114 * rarr[..., 2]
    fg = alpha_r > 128
    if fg.any():
        lo, hi = float(np.percentile(lum[fg], 3)), float(np.percentile(lum[fg], 98))
        norm = np.clip((lum - lo) / max(1.0, hi - lo), 0.0, 1.0)
        # Map shadows/groove to 135, silk body ~215..238, specular bevel to 252
        neutral = 135.0 + 117.0 * (norm ** 0.72)
        rarr[..., 0] = np.where(alpha_r > 0, neutral, 0.0)
        rarr[..., 1] = np.where(alpha_r > 0, neutral, 0.0)
        rarr[..., 2] = np.where(alpha_r > 0, neutral, 0.0)
    rar_im = Image.fromarray(rarr.clip(0, 255).astype(np.uint8), mode="RGBA")
    sz_rar = _save_pair(rar_im, "rarity_ribbon_mask")

    return sz_div, sz_hdr, sz_rar


def update_kit_json(sizes: dict[str, tuple[int, int]]) -> None:
    kit = json.loads(KIT_JSON.read_text(encoding="utf-8"))
    pieces = kit.setdefault("pieces", {})
    for name, spec in EXPECTED_SPECS.items():
        w, h = sizes[name]
        pieces[name] = {
            "file": f"ornaments/{name}.png",
            "size": [int(w), int(h)],
            "margins": list(spec["margins"]),
        }
    KIT_JSON.write_text(json.dumps(kit, indent=1) + "\n", encoding="utf-8")


def cmd_cut() -> None:
    sz_socket = cut_crest_socket()
    sz_corner, sz_pin = cut_corner_and_pin()
    sz_div, sz_hdr, sz_rar = cut_bars_sheet()
    sizes = {
        "divider_brass_filigree": sz_div,
        "header_ribbon_wood": sz_hdr,
        "corner_flourish_brass": sz_corner,
        "crest_socket_realm": sz_socket,
        "rarity_ribbon_mask": sz_rar,
        "tooltip_pin_brass": sz_pin,
    }
    update_kit_json(sizes)
    print("Cut & registered 6 ornaments in assets/ui/ornaments/ and assets/ui/kit.json:")
    for k, (w, h) in sizes.items():
        print(f"  - {k}: 2x={w}x{h}, 1x={w//2}x{h//2}, margins={EXPECTED_SPECS[k]['margins']}")


def cmd_check() -> None:
    problems: list[str] = []
    kit = json.loads(KIT_JSON.read_text(encoding="utf-8"))
    pieces = kit.get("pieces", {})
    for name, spec in EXPECTED_SPECS.items():
        exp_w, exp_h = spec["size"]
        p2 = ORN_DIR / f"{name}.png"
        p1 = ORN_DIR / f"{name}_1x.png"
        if not p2.exists():
            problems.append(f"missing 2x: {p2}")
            continue
        if not p1.exists():
            problems.append(f"missing 1x: {p1}")
            continue
        im2 = Image.open(p2)
        im1 = Image.open(p1)
        if im2.mode != "RGBA" or im1.mode != "RGBA":
            problems.append(f"{name}: non-RGBA mode ({im2.mode}, {im1.mode})")
        if im2.size != (exp_w, exp_h):
            problems.append(f"{name}: 2x size {im2.size} != {(exp_w, exp_h)}")
        if im1.size != (exp_w // 2, exp_h // 2):
            problems.append(f"{name}: 1x size {im1.size} != {(exp_w // 2, exp_h // 2)}")
        if spec["border_zero"]:
            a = np.asarray(im2)[..., 3]
            bmax = int(max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()))
            if bmax > 0:
                problems.append(f"{name}: border alpha {bmax} > 0")
        if name not in pieces:
            problems.append(f"{name}: missing from kit.json")
    for p in problems:
        print("PROBLEM:", p)
    print(f"Checked {len(EXPECTED_SPECS)} ornaments, {len(problems)} problems.")
    if problems:
        sys.exit(1)


if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "cut"
    if mode == "cut":
        cmd_cut()
    elif mode == "check":
        cmd_check()
    else:
        raise SystemExit(f"Unknown mode: {mode} (use 'cut' or 'check')")
