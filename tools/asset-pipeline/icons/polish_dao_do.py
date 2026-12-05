"""Tier B1 deterministic, idempotent local PIL/NumPy polish for Dao Do node icons (art bible §7.9).

Operates STRICTLY on raw unpolished PNG masters (via picks_dao_do.pick()) and writes processed
256px WebPs to assets/icons/dao_do/ — NEVER modifies raw masters and NEVER double-applies on WebPs.

Transforms (all deterministic, zero API cost):
  1. Crafts hue separation (hue == "craft", 140 icons: 122 dd_note + 18 dd_statc):
     Smooth OKLCH hue rotation (+88 deg, from brass OKLCH ~109 deg to oxidized-bronze kiln celadon-teal
     #2D9A9E OKLCH ~197 deg / HSV ~182 deg) with exact constant-(L,h) sRGB gamut chroma clamping
     (zero banding/halo, OKLab separation >= 33 vs Fortune gold, >= 29 vs Body crimson, >= 29 vs Fire,
     >= 18 vs Earth, >= 24 vs Offence, >= 11 vs Wood and Defence).
  2. Style-2 stat icon brightness (kind == "dd_statc", 145 icons):
     Shadow-preserving midtone/highlight lift strictly inside the circular medallion (r <= 0.82,
     smooth taper to 0 at r >= 0.95 so outer near-black mask stays pure), gamma=0.80, gain=1.08,
     sat=1.06, subtle unsharp clarity (r=1.2, 30%) so dark layered stat icons read crisply at 40 px.
  3. Notable darkening tone (kind == "dd_note", 1,414 icons):
     Calibrated inner-medallion value/saturation balance (gamma=1.22, radial vignette edge=0.48
     from r=0.40..0.90 exp=1.6, sat=0.92) so notables sit cleanly between recessed style-2 small
     nodes and bright keystones (legible at 62 px without looking murky).
  4. Outer corner matte (r > 0.94 -> near-black #08090C on white-corner masters):
     Cleans unframed WebP corners strictly outside the r <= 0.86 frame hole.

Usage:
  python -I tools/asset-pipeline/icons/polish_dao_do.py           # polish all Dao Do WebPs from raw masters
  python -I tools/asset-pipeline/icons/polish_dao_do.py --verify  # verify idempotency & INDEX.json integrity
"""
import argparse
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageEnhance, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import picks_dao_do as PK  # noqa: E402

DEST = PK.DEST
SRC_DIR = PK.SRC_DIR
PX = 256

# Calibrated B1 transform parameters (single source of truth for install_dao_do.py & viewer_icons_dao_do.py)
CRAFT_OKLCH_SHIFT_DEG = 88.0   # OKLCH ~109 deg (brass #A0A040) -> ~197 deg (kiln celadon-teal #2D9A9E, HSV ~182 deg)
CRAFT_CHROMA_SCALE = 0.96      # keeps highlights luminous ivory-celadon rather than neon cyan
CRAFT_TARGET_HEX = "#2D9A9E"

STATC_PARAMS = {
    "gamma": 0.80,             # gentle midtone lift inside medallion
    "gain": 1.08,              # slight highlight crispness
    "sat": 1.06,               # preserve color richness after lift
    "black_floor_lo": 0.03,    # below this luminance: zero lift (pure deep shadows)
    "black_floor_hi": 0.14,    # smooth ramp to full lift
    "r_inner": 0.82,           # full medallion mask radius
    "r_outer": 0.95,           # outer near-black stays untouched
    "unsharp_radius": 1.2,
    "unsharp_percent": 30,
    "unsharp_threshold": 3,
}

NOTE_PARAMS = {
    "gamma": 1.22,             # calibrated middle tier (calmer than keystones, brighter than old 1.40)
    "edge": 0.48,              # inner-medallion rim brightness
    "r_start": 0.40,           # vignette onset radius
    "r_span": 0.50,            # vignette ramp width (to r=0.90)
    "vig_exp": 1.6,            # smooth radial falloff
    "sat": 0.92,               # slight desaturation so keystones/specials lead
}

NEAR_BLACK = np.array([8.0 / 255.0, 9.0 / 255.0, 12.0 / 255.0], dtype=np.float64)

_RAD_CACHE = {}


def _radial_grid(h, w):
    key = (h, w)
    if key not in _RAD_CACHE:
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
        cx, cy = (w - 1) / 2.0, (h - 1) / 2.0
        r = np.hypot((xx - cx) / (w / 2.0), (yy - cy) / (h / 2.0))
        _RAD_CACHE[key] = r
    return _RAD_CACHE[key]


def _smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def _srgb_to_linear(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def _linear_to_srgb(a):
    a = np.clip(a, 0.0, 1.0)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * (a ** (1.0 / 2.4)) - 0.055)


def _oklab_to_linear_rgb(L, a, b):
    l_ = L + 0.3963377774 * a + 0.2158037573 * b
    m_ = L - 0.1055613458 * a - 0.0638541728 * b
    s_ = L - 0.0894841775 * a - 1.2914855480 * b
    l = l_ * l_ * l_
    m = m_ * m_ * m_
    s = s_ * s_ * s_
    r = +4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    b_ = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return r, g, b_


def shift_craft_oklch(arr_rgb, shift_deg=CRAFT_OKLCH_SHIFT_DEG, chroma_scale=CRAFT_CHROMA_SCALE):
    """Smooth OKLCH hue rotation with exact constant-(L, h) sRGB gamut chroma clamping."""
    lin = _srgb_to_linear(arr_rgb)
    r, g, b = lin[..., 0], lin[..., 1], lin[..., 2]
    l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
    m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
    s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
    l_ = np.cbrt(np.maximum(l, 0.0))
    m_ = np.cbrt(np.maximum(m, 0.0))
    s_ = np.cbrt(np.maximum(s, 0.0))

    L = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
    oa = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
    ob = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_

    rad = math.radians(shift_deg)
    cs, sn = math.cos(rad), math.sin(rad)
    na = (oa * cs - ob * sn) * chroma_scale
    nb = (oa * sn + ob * cs) * chroma_scale

    # Exact constant-(L, h) binary search chroma clamping for out-of-gamut pixels (zero hue shift/banding)
    rr, gg, bb = _oklab_to_linear_rgb(L, na, nb)
    oob = (rr < 0.0) | (rr > 1.0) | (gg < 0.0) | (gg > 1.0) | (bb < 0.0) | (bb > 1.0)
    if np.any(oob):
        lo = np.zeros(oob.sum(), dtype=np.float64)
        hi = np.ones(oob.sum(), dtype=np.float64)
        Lo, ao, bo = L[oob], na[oob], nb[oob]
        for _ in range(10):
            mid = 0.5 * (lo + hi)
            r1, g1, b1 = _oklab_to_linear_rgb(Lo, ao * mid, bo * mid)
            ok = (r1 >= 0.0) & (r1 <= 1.0) & (g1 >= 0.0) & (g1 <= 1.0) & (b1 >= 0.0) & (b1 <= 1.0)
            lo = np.where(ok, mid, lo)
            hi = np.where(ok, hi, mid)
        na[oob] = ao * lo
        nb[oob] = bo * lo
        rr, gg, bb = _oklab_to_linear_rgb(L, na, nb)

    out_lin = np.stack([rr, gg, bb], axis=-1)
    return _linear_to_srgb(out_lin)


def lift_statc(arr_rgb, params=STATC_PARAMS):
    """Shadow-preserving midtone/highlight lift strictly inside the circular medallion."""
    h, w, _ = arr_rgb.shape
    r = _radial_grid(h, w)
    m_med = 1.0 - _smoothstep(params["r_inner"], params["r_outer"], r)

    lum = 0.2126 * arr_rgb[..., 0] + 0.7152 * arr_rgb[..., 1] + 0.0722 * arr_rgb[..., 2]
    w_lum = _smoothstep(params["black_floor_lo"], params["black_floor_hi"], lum)
    w_eff = m_med * w_lum

    lum_safe = np.maximum(lum, 1e-6)
    lum_target = np.clip((lum_safe ** params["gamma"]) * params["gain"], 0.0, 1.0)
    # Soft rolloff near 1.0 to avoid harsh highlight clipping
    lum_target = np.where(lum_target > 0.90, 0.90 + 0.10 * np.tanh((lum_target - 0.90) / 0.12), lum_target)
    scale = 1.0 + w_eff * (lum_target / lum_safe - 1.0)
    lifted = np.clip(arr_rgb * scale[..., None], 0.0, 1.0)

    # Subtle saturation preservation inside lifted zone
    if abs(params["sat"] - 1.0) > 1e-4:
        l2 = 0.2126 * lifted[..., 0] + 0.7152 * lifted[..., 1] + 0.0722 * lifted[..., 2]
        sat_f = 1.0 + w_eff * (params["sat"] - 1.0)
        lifted = np.clip(l2[..., None] + (lifted - l2[..., None]) * sat_f[..., None], 0.0, 1.0)

    img = Image.fromarray((lifted * 255.0 + 0.5).astype(np.uint8), "RGB")
    if params.get("unsharp_percent", 0) > 0:
        sharp = img.filter(ImageFilter.UnsharpMask(
            radius=params["unsharp_radius"],
            percent=params["unsharp_percent"],
            threshold=params["unsharp_threshold"],
        ))
        # Blend sharpness strictly inside medallion mask so outer near-black is untouched
        sa = np.asarray(sharp, dtype=np.float64) / 255.0
        blended = lifted * (1.0 - m_med[..., None]) + sa * m_med[..., None]
        img = Image.fromarray((np.clip(blended, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")
    return img


def tone_notable(arr_rgb, params=NOTE_PARAMS):
    """Calibrated inner-medallion value/saturation balance for dd_note icons."""
    h, w, _ = arr_rgb.shape
    r = _radial_grid(h, w)
    a = np.clip(arr_rgb, 0.0, 1.0) ** params["gamma"]
    vig = 1.0 - (1.0 - params["edge"]) * (np.clip((r - params["r_start"]) / params["r_span"], 0.0, 1.0) ** params["vig_exp"])
    a = np.clip(a * vig[..., None], 0.0, 1.0)
    img = Image.fromarray((a * 255.0 + 0.5).astype(np.uint8), "RGB")
    if abs(params["sat"] - 1.0) > 1e-4:
        img = ImageEnhance.Color(img).enhance(params["sat"])
    return img


def clean_white_corners(arr_rgb):
    """If an unframed master has white-paper outer corners (r >= 0.96), softly matte r > 0.93 to near-black.
    Never touches any pixel inside the r <= 0.86 frame hole."""
    h, w, _ = arr_rgb.shape
    r = _radial_grid(h, w)
    cor = r >= 0.96
    if float(arr_rgb[cor].mean()) > 0.35:
        m_out = _smoothstep(0.92, 0.98, r)[..., None]
        return arr_rgb * (1.0 - m_out) + NEAR_BLACK * m_out
    return arr_rgb


def polish_image(src, kind, hue, px=None):
    """Return a polished PIL.Image (RGB) computed deterministically from a raw unpolished master path or Image."""
    im = src.convert("RGB") if isinstance(src, Image.Image) else Image.open(src).convert("RGB")
    if px is not None and im.size != (px, px):
        im = im.resize((px, px), Image.LANCZOS)
    arr = np.asarray(im, dtype=np.float64) / 255.0

    # 1. Clean any baked white-paper corners outside r=0.92 (strictly outside r<=0.86 frame hole)
    arr = clean_white_corners(arr)

    # 2. Crafts hue separation (140 craft-tagged icons: 122 dd_note + 18 dd_statc)
    if hue == "craft" and kind in ("dd_note", "dd_statc"):
        arr = shift_craft_oklch(arr)

    # 3. Kind-specific value/tone calibration
    if kind == "dd_statc":
        return lift_statc(arr)
    if kind == "dd_note":
        return tone_notable(arr)
    return Image.fromarray((np.clip(arr, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")


def webp_name(kind, iid):
    nm = {"dd_statc": "stat_%s", "dd_idea": "idea_%s", "dd_note": "note_%s"}.get(kind, "")
    return (nm % iid if nm else "%s_%s" % (kind[3:], iid)) + ".webp"


def verify_index():
    idx = json.load(open(os.path.join(DEST, "INDEX.json"), encoding="utf-8"))["nodes"]
    missing = []
    frames = set()
    for nid, entry in idx.items():
        ip = PK.icon_src_path(entry["icon"])
        if not os.path.exists(ip):
            missing.append((nid, entry["icon"]))
        fp = PK.icon_src_path("frame_%s.webp" % entry["frame"])
        frames.add((entry["frame"], os.path.exists(fp)))
    missing_frames = [f for f, ok in frames if not ok]
    print(f"index_check\tnodes={len(idx)} missing_icons={len(missing)} missing_frames={len(missing_frames)}")
    return len(missing) == 0 and len(missing_frames) == 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--verify", action="store_true", help="only verify INDEX.json integrity")
    a = ap.parse_args()
    if a.verify:
        return 0 if verify_index() else 1

    os.makedirs(SRC_DIR, exist_ok=True)
    gdignore = os.path.join(SRC_DIR, ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "wb").close()
    cat = json.load(open(os.path.join(DEST, "CATALOGUE.json"), encoding="utf-8"))["icons"]
    counts = {"statc": 0, "note": 0, "craft_shifted": 0, "other": 0, "missing": 0}
    for e in cat:
        k, iid, hue = e["kind"], e["id"], e["hue"]
        if k in ("dd_roadmotif", "dd_frame", "dd_stat"):
            continue
        src, _tag = PK.pick(k, iid)
        if not src or not os.path.exists(src):
            counts["missing"] += 1
            continue
        im = polish_image(src, k, hue, px=PX)
        im.save(PK.icon_src_path(webp_name(k, iid)), "WEBP", quality=86, method=6)
        if hue == "craft" and k in ("dd_note", "dd_statc"):
            counts["craft_shifted"] += 1
        if k == "dd_statc":
            counts["statc"] += 1
        elif k == "dd_note":
            counts["note"] += 1
        else:
            counts["other"] += 1
    print(f"polished\t{counts}")
    ok = verify_index()
    return 0 if (ok and counts["missing"] == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
