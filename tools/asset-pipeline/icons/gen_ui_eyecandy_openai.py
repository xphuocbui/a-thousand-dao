#!/usr/bin/env python3
"""Track 2 UI Eye-Candy Hero Asset Generator via OpenAI gpt-image-2.6-sunburst (quality="low" ONLY).

Produces:
  - Batch 2A (5 Painted Realm Crest Medallions -> assets/icons/symbols/realm_*.png, 128x128 RGBA)
      realm_luyen_khi, realm_truc_co, realm_ket_dan, realm_nguyen_anh, realm_hoa_than
  - Batch 2B (7 Missing UI Medallions -> assets/icons/ui/*.png, 128x128 RGBA)
      achievement_earned, win_quests, win_news, win_codex, win_beasts, win_economy, win_wiki
  - Batch 2C (3 Painted Chroma-Green Ornament Masters -> build/ui-eyecandy-raw/orn_*.png)
      orn_crest_socket (1024x1024), orn_corner_and_pin (1536x1024), orn_bars_sheet (1536x1024)
      (Cut & registered into assets/ui/ornaments/ + assets/ui/kit.json by tools/asset-pipeline/ui/cut_ornaments.py)
  - Visual QC Contact Sheet:
      production/qa/evidence/ui-ux-overnight/qc_track2_hero_art.png

STANDING POLICY (HARD-ENFORCED):
  - Endpoint: POST https://api.openai.com/v1/images/generations
  - Model:    "gpt-image-2.6-sunburst" ONLY
  - Quality:  "low" ONLY (never "medium" or "high")
  - Never prints or logs OPENAI_API_KEY.
  - Raw masters saved to build/ui-eyecandy-raw/ (with .gdignore).
  - Never touches Track 1 assets (elem_*, dmg_*, sym_*, status_*, zoom_fit).

Usage (repo root):
  python -I tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py --dry
  python -I tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py --batch all --workers 6
  python -I tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py --only realm_ket_dan,win_codex --force
  python -I tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py --rebuild-only
  python -I tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py --qc-only
"""

from __future__ import annotations

import argparse
import base64
import collections
import concurrent.futures
import json
import os
import random
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
RAW_DIR = REPO_ROOT / "build" / "ui-eyecandy-raw"
SYMBOLS_DIR = REPO_ROOT / "assets" / "icons" / "symbols"
UI_ICONS_DIR = REPO_ROOT / "assets" / "icons" / "ui"
ORNAMENTS_DIR = REPO_ROOT / "assets" / "ui" / "ornaments"
QC_OUT = REPO_ROOT / "production" / "qa" / "evidence" / "ui-ux-overnight" / "qc_track2_hero_art.png"
RUN_LOG = RAW_DIR / "api_calls_log.jsonl"

OPENAI_URL = "https://api.openai.com/v1/images/generations"
OPENAI_MODEL = "gpt-image-2.6-sunburst"
OPENAI_QUALITY = "low"  # HARD INVARIANT: strictly "low" ONLY

# Rough per-image pricing benchmarks for gpt-image-2.6-sunburst quality="low"
EST_COST_BY_SIZE = {
    "1024x1024": 0.009,
    "1536x1024": 0.015,
}

_PACE_LOCK = threading.Lock()
_NEXT_TS = 0.0
_LOG_LOCK = threading.Lock()
_MIN_INTERVAL = 0.65

# =============================================================================
# Batch 2A — 5 Painted Realm Crest Medallions (128x128 RGBA, chroma cutout)
# =============================================================================
CHROMA_DESC = {
    "magenta": (
        "completely flat, uniform, solid pure chroma magenta (#FF00FF) background with ZERO gradients, "
        "ZERO vignette, ZERO lighting falloff, and ZERO shadow or outer glow cast onto the magenta",
        "ZERO magenta, ZERO pink, and ZERO purple anywhere inside the crest",
    ),
    "green": (
        "completely flat, uniform, solid pure chroma green (#00FF00) background with ZERO gradients, "
        "ZERO vignette, ZERO lighting falloff, and ZERO shadow or outer glow cast onto the green",
        "ZERO green and ZERO lime anywhere inside the crest",
    ),
}

REALM_STYLE = (
    "A single symmetrical heraldic cultivation realm crest medallion for a historical East Asian "
    "xianxia grand-strategy game (Victoria 3 / Crusader Kings 3 heirloom metalwork aesthetic), "
    "seen completely flat and straight-on, centered with generous clear margin (~78% frame fill) "
    "on a {bg_desc}: {subject}. "
    "Refined semi-realistic brushwork, sculpted metallic bevels and deep enamel inlays, warm directional "
    "key light from the upper left, crisp dark sepia-ink outer rim contour so the silhouette pops sharply "
    "against both warm light parchment (#E3D4AE) and dark rosewood (#2A1A12) even at 24 to 48 pixels. "
    "CRITICAL: {forbid_desc}. Strictly a single floating self-contained solid crest emblem with razor-crisp "
    "outer silhouette: ZERO detached floating mist or outer aura haze bleeding onto the chroma background, "
    "ZERO cast shadow, ZERO square frame, ZERO text, ZERO letters, ZERO Chinese characters, ZERO numbers, ZERO watermark."
)

REALM_SPECS: dict[str, dict[str, str]] = {
    "realm_luyen_khi": {
        "batch": "2a",
        "size": "1024x1024",
        "chroma": "magenta",
        "label": "Qi Refining (Luyện Khí)",
        "subject": (
            "a weathered antique-bronze octagonal cultivator seal crest with subtle carved cloud bevels "
            "and a dark smoky-slate inner recess cradling a swirling ring of pale silver-ivory mist "
            "around a crisp nascent azure-blue qi spark at the center"
        ),
    },
    "realm_truc_co": {
        "batch": "2a",
        "size": "1024x1024",
        "chroma": "magenta",
        "label": "Foundation (Trúc Cơ)",
        "subject": (
            "an ornate carved celadon-jade and antique-brass lotus-terrace pillar crest: a symmetrical "
            "stepped jade foundation plinth framed by beveled antique brass lotus petals, anchoring a "
            "luminous condensed azure spirit-energy core gem rising at the center"
        ),
    },
    "realm_ket_dan": {
        "batch": "2a",
        "size": "1024x1024",
        "chroma": "magenta",
        "label": "Core Formation (Kết Đan)",
        "subject": (
            "a polished gilded antique-brass Daoist medallion crest with intricate engraved key-fret "
            "and cloud-scroll rim surrounding a deep dark-lacquer crucible cradle that holds a single "
            "radiant, glossy golden-amber elixir orb (Kim Dan) with warm inner specular luster"
        ),
    },
    "realm_nguyen_anh": {
        "batch": "2a",
        "size": "1024x1024",
        "chroma": "green",
        "label": "Nascent Soul (Nguyên Anh)",
        "subject": (
            "an ornate imperial burnished-gold and deep lapis-lazuli celestial halo crest: sculpted "
            "golden flame-cloud ring inset with midnight-lapis enamel framing a serene luminous "
            "pearl-ivory spirit lotus blossom radiating a warm white-gold nascent soul aura contained cleanly inside the halo"
        ),
    },
    "realm_hoa_than": {
        "batch": "2a",
        "size": "1024x1024",
        "chroma": "magenta",
        "label": "Deity Transf. (Hóa Thần)",
        "subject": (
            "a supreme celestial antique-gold and warm carved-ivory sovereign realm crest: a majestic "
            "imperial golden starlight diadem crown flanked by symmetrical curling antique-gold cloud scrolls "
            "and a deep celestial midnight-blue jewel core inlaid with a crisp bright gold-white star"
        ),
    },
}

# =============================================================================
# Batch 2B — 7 Missing UI Medallions (128x128 RGBA, exact gen_ui_icons.py style)
# =============================================================================
MEDALLION_STYLE = (
    "A single round medallion icon for a historical grand-strategy game set in an original Chinese "
    "cultivation (xianxia) world, seen flat and straight-on, filling about 92% of the square, centered cleanly "
    "on a plain pure pitch-black (#000000) background with a clean uniform black margin around the entire circular rim. "
    "The medallion has a polished antique-brass circular rim with fine Chinese key-fret (huiwen) engraving "
    "and a smooth deep ink-blue enamel field; in its centre one bold, simple, instantly readable symbol: {subject}. "
    "Refined semi-realistic painting, crisp edges, strong contrast so it reads clearly at 32 pixels, "
    "one clear silhouette, gentle light from the upper left. "
    "No text, no letters, no Chinese characters, no numbers, no watermark."
)

UI_MEDALLION_SPECS: dict[str, dict[str, str]] = {
    "achievement_earned": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Achievement Earned",
        "subject": (
            "a gleaming golden laurel wreath encircling an imperial carved celadon-jade merit seal stamp "
            "with a rich cinnabar-crimson silk tassel hanging beneath it"
        ),
    },
    "win_quests": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Quests (J)",
        "subject": (
            "an unrolled warm parchment imperial bounty edict scroll with golden wooden rollers "
            "and a prominent glossy crimson-red wax seal stamp in the lower center"
        ),
    },
    "win_news": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "News (N)",
        "subject": (
            "a graceful white messenger crane with spread wings flying over small curled golden clouds, "
            "carrying a neat tied parchment scroll in its beak"
        ),
    },
    "win_codex": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Codex (X)",
        "subject": (
            "a thick clasped ancient jade-and-polished-gold celestial tome standing slightly angled "
            "with tiny glowing golden constellation stars inlaid on its cover"
        ),
    },
    "win_beasts": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Beasts",
        "subject": (
            "a sculpted antique-brass and pale-jade guardian spirit-beast qilin-lion crest head "
            "seen front-facing in bold high-contrast relief"
        ),
    },
    "win_economy": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Economy",
        "subject": (
            "a balanced antique polished-brass merchant scale paired with a neatly tied string "
            "of round square-holed bronze coins"
        ),
    },
    "win_wiki": {
        "batch": "2b",
        "size": "1024x1024",
        "label": "Wiki",
        "subject": (
            "an open scholar's warm ivory parchment ledger book resting beside an upright wooden "
            "calligraphy brush and a small carved dark inkstone"
        ),
    },
}

# =============================================================================
# Batch 2C — 3 Painted Chroma-Green Ornament Masters (cut by cut_ornaments.py)
# =============================================================================
ORNAMENT_SPECS: dict[str, dict[str, str]] = {
    "orn_crest_socket": {
        "batch": "2c",
        "size": "1024x1024",
        "chroma": "green",
        "label": "Crest Socket Master",
        "prompt": (
            "A single symmetrical octagonal antique-brass and dark rosewood-lacquer UI emblem socket frame "
            "for a historical East Asian xianxia grand-strategy game (matching carved dark rosewood #2A1A12 "
            "and antique brass #C9A25A furniture), seen completely flat and straight-on, centered cleanly at 82% "
            "scale on a completely flat, uniform, solid pure chroma green (#00FF00) background with ZERO gradients "
            "and ZERO cast shadows. Outer sculpted octagonal beveled antique-brass bezel with fine Chinese "
            "key-fretwork engraving and 8 tiny corner rivets, enclosing a recessed, completely empty, smooth "
            "deep dark-rosewood-lacquer (#20130C) octagonal center well ready to seat a round crest icon. "
            "Warm directional upper-left key lighting, crisp dark metallic edges. "
            "CRITICAL: ZERO green anywhere inside the frame, ZERO symbol or picture inside the dark empty center well, "
            "ZERO text, ZERO letters, ZERO numbers, ZERO Chinese characters, ZERO watermark."
        ),
    },
    "orn_corner_and_pin": {
        "batch": "2c",
        "size": "1536x1024",
        "chroma": "green",
        "label": "Corner + Pin Master",
        "prompt": (
            "Two completely separate, widely spaced painted UI metal chrome pieces side-by-side (left half and right half) "
            "on a completely flat, uniform, solid pure chroma green (#00FF00) background with ZERO gradients, ZERO shadows, "
            "and a wide empty pure-green vertical gap down the center separating the two items. "
            "Historical East Asian xianxia grand-strategy UI metalwork (antique brass #C9A25A with dark umber patina, "
            "warm upper-left lighting, flat orthographic 2D sprites). "
            "LEFT PIECE: a single crisp top-left L-shaped antique-brass Chinese key-fretwork (huiwen) corner flourish "
            "bracket fitting oriented strictly to the top-left corner (horizontal arm extending right across the top, "
            "vertical arm extending down the left, small sculpted brass corner stud at the top-left apex, inner lower-right "
            "L-pocket completely empty pure chroma green #00FF00). "
            "RIGHT PIECE: a single crisp antique-brass imperial pushpin / clasp tack icon oriented diagonally (head at upper-left, "
            "short metallic pin tip pointing lower-right), featuring a sculpted round brass floral-rivet head and beveled collar, "
            "bold chunky silhouette readable at 24 pixels. "
            "CRITICAL: ZERO green anywhere inside either metal object, ZERO text, ZERO letters, ZERO numbers, ZERO watermark."
        ),
    },
    "orn_bars_sheet": {
        "batch": "2c",
        "size": "1536x1024",
        "chroma": "green",
        "label": "Bars Sheet Master",
        "prompt": (
            "Three completely separate horizontal UI ornament bars stacked vertically in 3 evenly spaced horizontal rows "
            "(TOP row, MIDDLE row, BOTTOM row) on a completely flat, uniform, solid pure chroma green (#00FF00) background "
            "with wide empty pure-green horizontal gaps separating every row and generous pure-green margins on all four sides. "
            "Flat orthographic straight-on 2D UI kit sprites for a historical East Asian xianxia grand-strategy game, "
            "warm directional upper-left lighting, ZERO cast shadow onto the green, ZERO perspective tilt. "
            "TOP ROW: a wide slender horizontal carved antique-brass (#C9A25A) filigree section divider rule featuring "
            "an ornate symmetrical diamond cloud-knot emblem dead-center and fine mirrored carved brass scrollwork rods "
            "tapering symmetrically to crisp pointed tips on left and right. "
            "MIDDLE ROW: a wide rectangular dark carved rosewood (#2A1A12) UI header ribbon bar framed by a crisp beveled "
            "antique-brass rim with subtle Chinese key-fretwork accents and tiny brass rivets at the left and right ends, "
            "and a smooth uniform dark mahogany-rosewood horizontal interior band clean enough for nine-slice UI stretching. "
            "BOTTOM ROW: a wide rectangular neutral warm-ivory and pale silver-white woven silk UI banner ribbon framed by "
            "a crisp pale silver-ivory beveled trim with subtle notched ribbon end-caps; strictly monochrome neutral pale "
            "ivory-silver (near-white/light-grey shading only, zero strong color tint) so it can be cleanly color-tinted in-engine. "
            "CRITICAL: ZERO green anywhere inside any of the 3 bars, ZERO text, ZERO letters, ZERO Chinese characters, ZERO numbers, ZERO watermark."
        ),
    },
}


def all_specs() -> dict[str, dict[str, str]]:
    out: dict[str, dict[str, str]] = {}
    out.update(REALM_SPECS)
    out.update(UI_MEDALLION_SPECS)
    out.update(ORNAMENT_SPECS)
    return out


def build_prompt(key: str, spec: dict[str, str]) -> str:
    if spec["batch"] == "2a":
        bg_desc, forbid_desc = CHROMA_DESC[spec["chroma"]]
        return REALM_STYLE.format(bg_desc=bg_desc, forbid_desc=forbid_desc, subject=spec["subject"])
    if spec["batch"] == "2b":
        return MEDALLION_STYLE.format(subject=spec["subject"])
    return spec["prompt"]


def read_openai_api_key() -> str:
    """Read OPENAI_API_KEY from os.environ or Windows HKCU\\Environment. Never prints it."""
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as rk:
                val, _ = winreg.QueryValueEx(rk, "OPENAI_API_KEY")
                if isinstance(val, str) and val.strip():
                    return val.strip()
        except OSError:
            pass
    raise RuntimeError("OPENAI_API_KEY not found in environment or HKCU\\Environment.")


def _pace(extra_cooldown: float = 0.0) -> None:
    global _NEXT_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if extra_cooldown > 0.0:
            _NEXT_TS = max(_NEXT_TS, now + extra_cooldown)
            return
        wait = max(0.0, _NEXT_TS - now)
        _NEXT_TS = max(now, _NEXT_TS) + _MIN_INTERVAL + random.uniform(0.05, 0.25)
    if wait > 0.0:
        time.sleep(wait)


def _record_call(entry: dict) -> None:
    with _LOG_LOCK:
        RAW_DIR.mkdir(parents=True, exist_ok=True)
        with open(RUN_LOG, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")


def call_openai_image(api_key: str, prompt: str, size: str) -> dict:
    """Strictly invokes gpt-image-2.6-sunburst at quality='low' via /v1/images/generations."""
    assert OPENAI_MODEL == "gpt-image-2.6-sunburst", f"Forbidden model: {OPENAI_MODEL}"
    assert OPENAI_QUALITY == "low", f"Forbidden quality: {OPENAI_QUALITY}"
    assert size in ("1024x1024", "1536x1024"), f"Unexpected size: {size}"

    payload = json.dumps(
        {
            "model": OPENAI_MODEL,
            "prompt": prompt,
            "size": size,
            "quality": OPENAI_QUALITY,
            "n": 1,
        }
    ).encode("utf-8")

    last_err = ""
    for attempt in range(5):
        _pace()
        req = urllib.request.Request(
            OPENAI_URL,
            data=payload,
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
                "Accept": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=240) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            body = ""
            try:
                body = e.read().decode("utf-8", errors="replace")[:400]
            except Exception:
                pass
            last_err = f"HTTP {e.code}: {body}"
            if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                backoff = min(60.0, (8.0 * (2**attempt)) + random.uniform(1.0, 4.0))
                _pace(extra_cooldown=backoff * 0.5)
                time.sleep(backoff)
                continue
            raise RuntimeError(last_err) from e
        except Exception as e:
            last_err = str(e)
            if attempt < 4:
                time.sleep(6.0 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from e
    raise RuntimeError(last_err or "Unknown OpenAI error")


def ensure_raw_dir() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    gdignore = RAW_DIR / ".gdignore"
    if not gdignore.exists():
        gdignore.write_text("", encoding="utf-8")


def generate_one(key: str, spec: dict[str, str], api_key: str, force: bool = False) -> tuple[str, str, dict]:
    raw_path = RAW_DIR / f"{key}.png"
    if raw_path.exists() and not force:
        return key, "skip", {}

    prompt = build_prompt(key, spec)
    size = spec["size"]
    t0 = time.time()
    resp = call_openai_image(api_key, prompt, size)
    elapsed = round(time.time() - t0, 2)

    data_list = resp.get("data") or []
    if not data_list:
        raise RuntimeError(f"Empty data list returned for {key}")
    first = data_list[0]
    if first.get("b64_json"):
        img_bytes = base64.b64decode(first["b64_json"])
    elif first.get("url"):
        with urllib.request.urlopen(first["url"], timeout=120) as dl:
            img_bytes = dl.read()
    else:
        raise RuntimeError(f"Response missing b64_json and url for {key}")

    ensure_raw_dir()
    raw_path.write_bytes(img_bytes)
    usage = resp.get("usage") or {}
    meta = {
        "key": key,
        "batch": spec["batch"],
        "model": OPENAI_MODEL,
        "quality": OPENAI_QUALITY,
        "size": size,
        "chroma": spec.get("chroma"),
        "elapsed_sec": elapsed,
        "usage": usage,
        "est_cost_usd": EST_COST_BY_SIZE[size],
        "prompt": prompt,
        "ts": time.strftime("%Y-%m-%dT%H:%M:%S"),
    }
    (RAW_DIR / f"{key}-meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    _record_call(
        {
            "key": key,
            "batch": spec["batch"],
            "model": OPENAI_MODEL,
            "quality": OPENAI_QUALITY,
            "size": size,
            "est_cost_usd": EST_COST_BY_SIZE[size],
            "usage": usage,
            "ts": meta["ts"],
        }
    )
    return key, "ok", meta


# =============================================================================
# Post-Processing: Chroma-Key Cutout (Batch 2A) & Medallion Circle Cutout (Batch 2B)
# =============================================================================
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


def key_chroma_background(arr_rgba: np.ndarray, chroma: str) -> tuple[np.ndarray, dict]:
    """Border-seeded chroma-keying + enclosed pure-chroma hole punching + Porter-Duff edge decontamination."""
    rgb = arr_rgba[..., :3].astype(np.float32)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    h, w, _ = rgb.shape

    border_samples = np.concatenate(
        [
            rgb[0:10, 0:10].reshape(-1, 3),
            rgb[0:10, w - 10 : w].reshape(-1, 3),
            rgb[h - 10 : h, 0:10].reshape(-1, 3),
            rgb[h - 10 : h, w - 10 : w].reshape(-1, 3),
        ],
        axis=0,
    )
    bg_rgb = np.median(border_samples, axis=0)

    if chroma == "green":
        excess = g - np.maximum(r, b)
        expected_ok = (bg_rgb[1] - max(bg_rgb[0], bg_rgb[2])) > 85.0
    else:  # magenta
        excess = np.minimum(r, b) - g
        expected_ok = (min(bg_rgb[0], bg_rgb[2]) - bg_rgb[1]) > 85.0

    bg_dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=-1)

    if expected_ok:
        bg_candidate = (excess > 18.0) | (bg_dist < 54.0)
        ext_bg = _border_flood_mask(bg_candidate)
        pure_holes = excess > 48.0
        key_zone = _dilate_mask(ext_bg | pure_holes, radius=3)

        raw_alpha = np.clip(1.0 - (excess - 15.0) / 56.0, 0.0, 1.0)
        alpha = np.where(key_zone, raw_alpha, 1.0)
        alpha = np.where(key_zone & (alpha < 0.08), 0.0, alpha)

        edge = key_zone & (alpha > 0.0) & (alpha < 0.995)
        a_safe = np.maximum(alpha, 0.20)[..., None]
        decontam = np.clip((rgb - (1.0 - alpha[..., None]) * bg_rgb[None, None, :]) / a_safe, 0.0, 255.0)
        out_rgb = np.where(edge[..., None], decontam, rgb)

        despill_zone = _dilate_mask(alpha < 0.98, radius=3) & (alpha > 0.0)
        nr, ng, nb = out_rgb[..., 0], out_rgb[..., 1], out_rgb[..., 2]
        if chroma == "green":
            spill = np.maximum(0.0, ng - np.maximum(nr, nb))
            ng = np.where(despill_zone, ng - spill * 0.98, ng)
        else:
            spill = np.maximum(0.0, np.minimum(nr, nb) - ng)
            nr = np.where(despill_zone, nr - spill * 0.98, nr)
            nb = np.where(despill_zone, nb - spill * 0.98, nb)
        out_rgb = np.stack([nr, ng, nb], axis=-1)
        anomaly = None
    else:
        bg_candidate = bg_dist < 40.0
        ext_bg = _border_flood_mask(bg_candidate)
        key_zone = _dilate_mask(ext_bg, radius=2)
        raw_alpha = np.clip((bg_dist - 20.0) / 30.0, 0.0, 1.0)
        alpha = np.where(key_zone, raw_alpha, 1.0)
        alpha = np.where(ext_bg & (bg_dist < 26.0), 0.0, alpha)
        out_rgb = rgb
        anomaly = f"non-chroma corners bg_rgb={np.round(bg_rgb).astype(int).tolist()} for chroma={chroma}"

    out_rgb = np.where((alpha > 0.0)[..., None], out_rgb, 0.0)
    rgba = np.dstack([out_rgb, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    return rgba, {"bg_rgb": np.round(bg_rgb).astype(int).tolist(), "chroma_ok": expected_ok, "anomaly": anomaly}


def process_realm_crest(key: str, spec: dict[str, str]) -> dict:
    """Cut chroma background, trim, and center into 114x114 inside 128x128 RGBA (border alpha == 0)."""
    raw_path = RAW_DIR / f"{key}.png"
    dst_path = SYMBOLS_DIR / f"{key}.png"
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im)
    rgba, info = key_chroma_background(arr, spec["chroma"])

    alpha = rgba[..., 3]
    # Use core threshold (> 96) to ignore stray micro-speckles far from the crest
    cys, cxs = np.nonzero(alpha > 96)
    if len(cxs) == 0:
        raise RuntimeError(f"{key}: empty alpha after chroma keying")
    # Expand bbox slightly around core to include soft AA edges
    pad = 6
    x0 = max(0, int(cxs.min()) - pad)
    x1 = min(rgba.shape[1], int(cxs.max()) + 1 + pad)
    y0 = max(0, int(cys.min()) - pad)
    y1 = min(rgba.shape[0], int(cys.max()) + 1 + pad)

    crop = Image.fromarray(rgba[y0:y1, x0:x1], mode="RGBA")
    cw, ch = crop.size
    target_box = 114  # leaves 7px clean transparent margin per side on 128x128
    scale = target_box / max(cw, ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    resized = crop.resize((nw, nh), Image.LANCZOS)

    canvas = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((128 - nw) // 2, (128 - nh) // 2))

    # Enforce strict border alpha == 0 and clean RGB=0 where alpha==0
    out_arr = np.asarray(canvas).copy()
    out_arr[0, :, 3] = 0
    out_arr[-1, :, 3] = 0
    out_arr[:, 0, 3] = 0
    out_arr[:, -1, 3] = 0
    out_arr[out_arr[..., 3] == 0, :3] = 0

    SYMBOLS_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out_arr, mode="RGBA").save(dst_path, optimize=True)

    bmax = int(max(out_arr[0, :, 3].max(), out_arr[-1, :, 3].max(), out_arr[:, 0, 3].max(), out_arr[:, -1, 3].max()))
    return {"path": str(dst_path), "size": [128, 128], "border_alpha": bmax, **info}


def process_ui_medallion(key: str) -> dict:
    """Detect actual circular brass medallion on pure black, crop cleanly, mask with 512->128 AA circle (border alpha==0)."""
    raw_path = RAW_DIR / f"{key}.png"
    dst_path = UI_ICONS_DIR / f"{key}.png"
    im = Image.open(raw_path).convert("RGBA")
    arr = np.asarray(im)
    rgb = arr[..., :3]
    h, w, _ = rgb.shape

    # Detect medallion foreground vs pure black background
    lum = rgb.max(axis=2)
    fg = lum > 22
    ys, xs = np.nonzero(fg)
    if len(xs) < 1000:
        raise RuntimeError(f"{key}: could not detect medallion on black background")

    # Robust bounding box using 0.2%..99.8% quantiles to ignore any single stray pixel
    x0 = float(np.percentile(xs, 0.15))
    x1 = float(np.percentile(xs, 99.85))
    y0 = float(np.percentile(ys, 0.15))
    y1 = float(np.percentile(ys, 99.85))

    cx = 0.5 * (x0 + x1)
    cy = 0.5 * (y0 + y1)
    # Trim 1.2% inward from detected radius so zero black fringe leaks inside the brass rim
    r_raw = 0.5 * min(x1 - x0, y1 - y0)
    r_crop = r_raw * 0.988

    # Extract square centered on (cx, cy) padded cleanly if near edge
    side = int(round(r_crop * 2.0))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 255))
    src_x0 = int(round(cx - r_crop))
    src_y0 = int(round(cy - r_crop))
    sq.paste(im, (-src_x0, -src_y0))

    # Resize to 512x512, apply crisp circular alpha mask matching gen_ui_icons.py but border-clean
    hi = sq.resize((512, 512), Image.LANCZOS)
    mask_hi = Image.new("L", (512, 512), 0)
    # Inset circle by 12px at 512px (= 3px at 128px) -> border alpha strictly 0 while medallion fills ~95%
    ImageDraw.Draw(mask_hi).ellipse((12, 12, 500, 500), fill=255)
    hi_arr = np.asarray(hi).copy()
    hi_arr[..., 3] = np.asarray(mask_hi)
    # Resize medallion to 124x124 and center on 128x128 for guaranteed border alpha == 0
    med = Image.fromarray(hi_arr, mode="RGBA").resize((128, 128), Image.LANCZOS)
    out_arr = np.asarray(med).copy()
    out_arr[0, :, 3] = 0
    out_arr[-1, :, 3] = 0
    out_arr[:, 0, 3] = 0
    out_arr[:, -1, 3] = 0
    out_arr[out_arr[..., 3] == 0, :3] = 0

    UI_ICONS_DIR.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out_arr, mode="RGBA").save(dst_path, optimize=True)

    bmax = int(max(out_arr[0, :, 3].max(), out_arr[-1, :, 3].max(), out_arr[:, 0, 3].max(), out_arr[:, -1, 3].max()))
    return {
        "path": str(dst_path),
        "size": [128, 128],
        "detected_center": [round(cx, 1), round(cy, 1)],
        "detected_radius": round(r_raw, 1),
        "border_alpha": bmax,
    }


# =============================================================================
# Visual QC Contact Sheet (Parchment #E3D4AE + Rosewood #2A1A12)
# =============================================================================
def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for cand in (
        REPO_ROOT / "assets" / "fonts" / "Literata-Variable.ttf",
        Path("C:/Windows/Fonts/segoeui.ttf"),
        Path("C:/Windows/Fonts/arial.ttf"),
    ):
        if cand.exists():
            try:
                return ImageFont.truetype(str(cand), size)
            except Exception:
                pass
    return ImageFont.load_default()


def build_qc_sheet() -> Path:
    """Build dual-surface QC contact sheet for all 5 Realm Crests, 7 UI Medallions, and 6 Ornaments."""
    PARCHMENT = (0xE3, 0xD4, 0xAE, 255)
    ROSEWOOD = (0x2A, 0x1A, 0x12, 255)
    INK = (0x2B, 0x21, 0x18, 255)
    BONE = (0xE8, 0xD9, 0xB5, 255)
    BRASS = (0xC9, 0xA2, 0x5A, 255)
    GILT = (0x5E, 0x43, 0x16, 255)

    W = 1880
    H = 2280
    canvas = Image.new("RGBA", (W, H), (22, 16, 13, 255))
    draw = ImageDraw.Draw(canvas)
    f_title = _load_font(26)
    f_sec = _load_font(20)
    f_lbl = _load_font(14)
    f_sm = _load_font(12)

    draw.text(
        (28, 18),
        "TRACK 2 HERO ART VISUAL QC — 5 Realm Crests + 7 UI Medallions + 6 Ornaments (Parchment #E3D4AE & Rosewood #2A1A12)",
        fill=BRASS,
        font=f_title,
    )

    y = 66

    # --- Helper to draw a split dual-surface card for an icon ---
    def draw_icon_row(title: str, items: list[tuple[str, Path]], cols: int, card_w: int, card_h: int) -> int:
        nonlocal y
        draw.text((28, y), title, fill=BONE, font=f_sec)
        y += 30
        gap = 14
        x0 = 28
        for idx, (name, path) in enumerate(items):
            col = idx % cols
            row = idx // cols
            cx = x0 + col * (card_w + gap)
            cy = y + row * (card_h + gap)
            half_w = card_w // 2
            # Left half: Parchment; Right half: Rosewood
            draw.rectangle((cx, cy, cx + half_w - 1, cy + card_h - 26), fill=PARCHMENT)
            draw.rectangle((cx + half_w, cy, cx + card_w - 1, cy + card_h - 26), fill=ROSEWOOD)
            draw.rectangle((cx, cy + card_h - 26, cx + card_w - 1, cy + card_h - 1), fill=(36, 24, 18, 255))
            draw.rectangle((cx, cy, cx + card_w - 1, cy + card_h - 1), outline=BRASS, width=1)

            status = "MISSING"
            if path.exists():
                im = Image.open(path).convert("RGBA")
                a = np.asarray(im)[..., 3]
                bmax = int(max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()))
                # Render 96px + 32px on Parchment, 96px + 32px on Rosewood
                big = im.resize((96, 96), Image.LANCZOS)
                sm = im.resize((32, 32), Image.LANCZOS)
                canvas.alpha_composite(big, (cx + (half_w - 96) // 2, cy + 10))
                canvas.alpha_composite(sm, (cx + (half_w - 32) // 2, cy + 114))
                canvas.alpha_composite(big, (cx + half_w + (half_w - 96) // 2, cy + 10))
                canvas.alpha_composite(sm, (cx + half_w + (half_w - 32) // 2, cy + 114))
                status = f"{im.width}x{im.height} b={bmax}"
            draw.text((cx + 6, cy + card_h - 22), f"{name}  [{status}]", fill=BONE, font=f_sm)
        rows = (len(items) + cols - 1) // cols
        y += rows * (card_h + gap) + 16
        return y

    # Section 1: 5 Realm Crests
    realm_items = [(k, SYMBOLS_DIR / f"{k}.png") for k in REALM_SPECS]
    draw_icon_row("BATCH 2A — 5 PAINTED REALM CREST MEDALLIONS (96px + 32px on Parchment | Rosewood)", realm_items, cols=5, card_w=352, card_h=184)

    # Section 2: 7 UI Medallions (also include win_sect reference on slot 8!)
    med_items = [(k, UI_ICONS_DIR / f"{k}.png") for k in UI_MEDALLION_SPECS]
    med_items.append(("REF: win_sect", UI_ICONS_DIR / "win_sect.png"))
    draw_icon_row("BATCH 2B — 7 MISSING UI MEDALLIONS + Existing win_sect Reference (96px + 32px)", med_items, cols=4, card_w=444, card_h=184)

    # Section 3: 6 Ornate Rosewood & Brass Ornaments on BOTH Parchment & Rosewood
    draw.text((28, y), "BATCH 2C — 6 ORNATE ROSEWOOD & BRASS UI ORNAMENTS (2x & 1x on Parchment | Rosewood)", fill=BONE, font=f_sec)
    y += 32

    orn_names = [
        "divider_brass_filigree",
        "header_ribbon_wood",
        "rarity_ribbon_mask",
        "corner_flourish_brass",
        "crest_socket_realm",
        "tooltip_pin_brass",
    ]
    # Layout: left panel Parchment (900px), right panel Rosewood (900px)
    panel_w = 900
    panel_h = 1120
    px_left = 28
    px_right = 28 + panel_w + 24
    draw.rectangle((px_left, y, px_left + panel_w, y + panel_h), fill=PARCHMENT, outline=BRASS, width=2)
    draw.rectangle((px_right, y, px_right + panel_w, y + panel_h), fill=ROSEWOOD, outline=BRASS, width=2)
    draw.text((px_left + 14, y + 10), "ON PARCHMENT (#E3D4AE)", fill=GILT, font=f_lbl)
    draw.text((px_right + 14, y + 10), "ON ROSEWOOD (#2A1A12)", fill=BRASS, font=f_lbl)

    row_y = y + 40
    for name in orn_names:
        p2x = ORNAMENTS_DIR / f"{name}.png"
        p1x = ORNAMENTS_DIR / f"{name}_1x.png"
        info_txt = f"{name}: MISSING"
        if p2x.exists():
            im2 = Image.open(p2x).convert("RGBA")
            im1 = Image.open(p1x).convert("RGBA") if p1x.exists() else None
            a = np.asarray(im2)[..., 3]
            bmax = int(max(a[0].max(), a[-1].max(), a[:, 0].max(), a[:, -1].max()))
            info_txt = f"{name}  2x={im2.width}x{im2.height}" + (f"  1x={im1.width}x{im1.height}" if im1 else "") + f"  b={bmax}"

            for panel_x, txt_col in ((px_left, INK), (px_right, BONE)):
                draw.text((panel_x + 16, row_y), info_txt, fill=txt_col, font=f_lbl)
                oy = row_y + 22
                canvas.alpha_composite(im2, (panel_x + 16, oy))
                if im1 is not None:
                    canvas.alpha_composite(im1, (panel_x + 16 + im2.width + 24, oy + max(0, (im2.height - im1.height) // 2)))

                # Bonus composite preview for specific ornaments:
                if name == "crest_socket_realm" and (SYMBOLS_DIR / "realm_ket_dan.png").exists():
                    crest = Image.open(SYMBOLS_DIR / "realm_ket_dan.png").convert("RGBA").resize((120, 120), Image.LANCZOS)
                    comp_x = panel_x + 16 + im2.width + 24 + (im1.width if im1 else 0) + 40
                    canvas.alpha_composite(im2, (comp_x, oy))
                    canvas.alpha_composite(crest, (comp_x + (im2.width - 120) // 2, oy + (im2.height - 120) // 2))
                    draw.text((comp_x + im2.width + 10, oy + 68), "socket +\nrealm_ket_dan", fill=txt_col, font=f_sm)

                if name == "rarity_ribbon_mask":
                    # Show tinted with 3 rarity colors (Jade, Amethyst, Wine)
                    tint_x = panel_x + 16 + im2.width + 24 + (im1.width if im1 else 0) + 24
                    for lbl, rgb_t in (("Ha", (0x14, 0x52, 0x3B)), ("Thuong", (0x5E, 0x2A, 0x84)), ("Thanh", (0x7A, 0x10, 0x30))):
                        arr_t = np.asarray(im2).astype(np.float32)
                        arr_t[..., 0] = arr_t[..., 0] * (rgb_t[0] / 255.0)
                        arr_t[..., 1] = arr_t[..., 1] * (rgb_t[1] / 255.0)
                        arr_t[..., 2] = arr_t[..., 2] * (rgb_t[2] / 255.0)
                        tinted = Image.fromarray(arr_t.clip(0, 255).astype(np.uint8), "RGBA")
                        canvas.alpha_composite(tinted, (tint_x, oy))
                        draw.text((tint_x + 8, oy + 10), lbl, fill=BONE, font=f_sm)
                        tint_x += im2.width + 12

                if name == "corner_flourish_brass":
                    # Show 4x mirrored frame preview
                    fx = panel_x + 16 + im2.width + 24 + (im1.width if im1 else 0) + 32
                    fw, fh = 156, 92
                    draw.rectangle((fx, oy, fx + fw, oy + fh), outline=BRASS, width=1)
                    c1 = im1 if im1 is not None else im2.resize((32, 32), Image.LANCZOS)
                    canvas.alpha_composite(c1, (fx, oy))
                    canvas.alpha_composite(c1.transpose(Image.FLIP_LEFT_RIGHT), (fx + fw - c1.width, oy))
                    canvas.alpha_composite(c1.transpose(Image.FLIP_TOP_BOTTOM), (fx, oy + fh - c1.height))
                    canvas.alpha_composite(c1.transpose(Image.FLIP_LEFT_RIGHT).transpose(Image.FLIP_TOP_BOTTOM), (fx + fw - c1.width, oy + fh - c1.height))

            step_h = max(im2.height, 64) + 46
            row_y += step_h
        else:
            for panel_x, txt_col in ((px_left, INK), (px_right, BONE)):
                draw.text((panel_x + 16, row_y), info_txt, fill=txt_col, font=f_lbl)
            row_y += 64

    QC_OUT.parent.mkdir(parents=True, exist_ok=True)
    # Trim excess bottom height cleanly
    final_h = min(H, max(row_y + 40, y + 200))
    canvas.crop((0, 0, W, final_h)).save(QC_OUT, optimize=True)
    return QC_OUT


def main() -> None:
    parser = argparse.ArgumentParser(description="Track 2 UI Eye-Candy OpenAI Asset Pipeline")
    parser.add_argument("--batch", choices=("2a", "2b", "2c", "all"), default="all")
    parser.add_argument("--only", default="", help="Comma-separated list of asset keys to process")
    parser.add_argument("--workers", type=int, default=6)
    parser.add_argument("--force", action="store_true", help="Regenerate raw masters even if cached")
    parser.add_argument("--dry", action="store_true", help="Print plan & sample prompts without calling API")
    parser.add_argument("--rebuild-only", action="store_true", help="Skip API calls, only reprocess cached raw masters")
    parser.add_argument("--qc-only", action="store_true", help="Only rebuild the visual QC contact sheet")
    args = parser.parse_args()

    if args.qc_only:
        out = build_qc_sheet()
        print(f"QC sheet written: {out}")
        return

    specs = all_specs()
    if args.only:
        keys = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in keys if k not in specs]
        if unknown:
            raise SystemExit(f"Unknown keys: {unknown}")
    else:
        keys = [k for k, v in specs.items() if args.batch == "all" or v["batch"] == args.batch]

    if args.dry:
        est = sum(EST_COST_BY_SIZE[specs[k]["size"]] for k in keys)
        print(f"Model={OPENAI_MODEL} Quality={OPENAI_QUALITY} Count={len(keys)} EstCost=${est:.3f}")
        for k in keys:
            print(f"  - {k} ({specs[k]['batch']}, {specs[k]['size']})")
        print("\nSample 2A prompt:\n", build_prompt("realm_ket_dan", REALM_SPECS["realm_ket_dan"]))
        print("\nSample 2B prompt:\n", build_prompt("achievement_earned", UI_MEDALLION_SPECS["achievement_earned"]))
        return

    ensure_raw_dir()
    api_calls = 0
    est_spend = 0.0
    errors: list[str] = []

    if not args.rebuild_only:
        api_key = read_openai_api_key()
        workers = max(1, min(6, args.workers))
        print(f"Generating {len(keys)} assets with {OPENAI_MODEL} quality={OPENAI_QUALITY} (workers={workers})...", flush=True)
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
            futs = {ex.submit(generate_one, k, specs[k], api_key, args.force): k for k in keys}
            for fut in concurrent.futures.as_completed(futs):
                k = futs[fut]
                try:
                    key, status, meta = fut.result()
                    if status == "ok":
                        api_calls += 1
                        est_spend += float(meta.get("est_cost_usd", 0.0))
                        print(f"  [OK]   {key} ({meta['size']}, {meta['elapsed_sec']}s)", flush=True)
                    else:
                        print(f"  [SKIP] {key} (cached)", flush=True)
                except Exception as e:
                    errors.append(f"{k}: {e}")
                    print(f"  [ERR]  {k}: {e}", flush=True)

    # Process 2A & 2B into game asset paths
    print("\nPost-processing Batch 2A (Realm Crests) and Batch 2B (UI Medallions)...", flush=True)
    for k in keys:
        sp = specs[k]
        raw = RAW_DIR / f"{k}.png"
        if not raw.exists():
            print(f"  [MISS] {k}: raw file missing", flush=True)
            continue
        if sp["batch"] == "2a":
            info = process_realm_crest(k, sp)
            print(f"  [2A] {k} -> border_alpha={info['border_alpha']} chroma_ok={info['chroma_ok']} anomaly={info['anomaly']}", flush=True)
        elif sp["batch"] == "2b":
            info = process_ui_medallion(k)
            print(f"  [2B] {k} -> center={info['detected_center']} r={info['detected_radius']} border_alpha={info['border_alpha']}", flush=True)

    print(f"\nDone generation phase: api_calls={api_calls}, est_spend=${est_spend:.3f}, errors={len(errors)}", flush=True)
    if errors:
        for err in errors:
            print("  ERROR:", err)
        sys.exit(1)


if __name__ == "__main__":
    main()
