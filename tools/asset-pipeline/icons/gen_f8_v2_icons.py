"""Lane A3 (Tier B2 / Art Bible §7.8 F8): Repaint exact 143 v1-palette fight icons to Palette v2.

Reads assets/icons/PROVENANCE.json (read-only), selects the exact 143 keys whose prompt contains
any v1 palette hex (#E3B341 Metal, #B9772E Earth, #E8442A Fire, #2FBF8A Wood, #3F6FE0 Water),
rewrites their prompts to Art Bible §7.5 / design/research/poe-node-icons.md §4b Palette v2
(preserving each subject & enforcing F4: no fire glow on debuffs), generates 1024x1024 masters
with OpenAI gpt-image-2 at quality="low" ONLY using ThreadPoolExecutor(max_workers=8), installs
game-ready RGB PNGs at exact existing per-category dimensions:
  - arts/        128x128 RGB  (97)
  - status/      256x256 RGB  (26)
  - techniques/  128x128 RGB  (13)
  - wards/       256x256 RGB  (7)
Writes labeled QC contact sheets:
  - production/qa/evidence/art-tierB2-f8-contact-1.png  (arts 1-72)
  - production/qa/evidence/art-tierB2-f8-contact-2.png  (arts 73-97 + status + techniques + wards = 71)
Writes provenance sidecar (NEVER modifies assets/icons/PROVENANCE.json):
  - tools/asset-pipeline/icons/provenance_tierB2_f8.json

Usage (from repo root):
  python -I tools/asset-pipeline/icons/gen_f8_v2_icons.py --dry
  python -I tools/asset-pipeline/icons/gen_f8_v2_icons.py
  python -I tools/asset-pipeline/icons/gen_f8_v2_icons.py --only arts/art_sheathed_edge,wards/ward_golden_bell --force
  python -I tools/asset-pipeline/icons/gen_f8_v2_icons.py --install-only
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.request
import zlib
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PROVENANCE_PATH = ROOT / "assets" / "icons" / "PROVENANCE.json"
ASSETS_ICONS = ROOT / "assets" / "icons"
RAW_ROOT = HERE / "ai" / "openai" / "f8_v2"
SIDECAR_PATH = HERE / "provenance_tierB2_f8.json"
CONTACT_1 = ROOT / "production" / "qa" / "evidence" / "art-tierB2-f8-contact-1.png"
CONTACT_2 = ROOT / "production" / "qa" / "evidence" / "art-tierB2-f8-contact-2.png"

MODEL = "gpt-image-2"
QUALITY = "low"  # STRICT STANDING RULE: low quality ONLY
SIZE = "1024x1024"

# OpenAI gpt-image-2 standard (non-batch) token pricing reference:
# Text input ~$5/1M tokens, image output ~$40/1M tokens (or ~$0.006-$0.011/image at low).
# We report exact measured API tokens AND computed USD estimates from both token rates & per-image rate.
PRICE_TEXT_IN_PER_M = 5.0
PRICE_IMAGE_OUT_PER_M = 40.0

V1_HEX_TO_ELEMENT = {
    "#E3B341": "metal",
    "#B9772E": "earth",
    "#E8442A": "fire",
    "#2FBF8A": "wood",
    "#3F6FE0": "water",
}

# Exact Palette v2 definitions from Art Bible §7.5 & design/research/poe-node-icons.md §4b
PALETTE_V2 = {
    "fire": {
        "name": "flame orange",
        "hex": "#FF7A1A",
        "field": (
            "rich flame orange colour field (#FF7A1A), shading from deep dark burnt-amber shadow in the corners "
            "through vivid blazing tangerine-orange fire to white-hot solar core; vibrant flame orange rather than crimson red"
        ),
        "chip_emblem": (
            "luminous flame orange light (#FF7A1A) with a white-hot solar core and crisp edges, softly blooming, "
            "with a little painterly texture; the background is a deep, almost black burnt-orange tinted vignette "
            "with a faint glow behind the emblem and dark space all round the edge"
        ),
    },
    "wood": {
        "name": "qing blue-green",
        "hex": "#22B07A",
        "field": (
            "rich qing blue-green colour field (#22B07A), shading from deep dark pine-teal shadow in the corners "
            "through luminous emerald-qing green to bright pale mint-white highlights"
        ),
        "chip_emblem": (
            "luminous qing blue-green light (#22B07A) with a white-hot core and crisp edges, softly blooming, "
            "with a little painterly texture; the background is a deep, almost black qing-green tinted vignette "
            "with a faint glow behind the emblem and dark space all round the edge"
        ),
    },
    "water": {
        "name": "sapphire blue",
        "hex": "#2A50E0",
        "field": (
            "rich deep sapphire blue colour field (#2A50E0), shading from deep dark abyssal indigo-navy in the corners "
            "through vivid cobalt-sapphire water to bright pale ice-white highlights"
        ),
        "chip_emblem": (
            "luminous sapphire blue light (#2A50E0) with a white-hot core and crisp edges, softly blooming, "
            "with a little painterly texture; the background is a deep, almost black sapphire-blue tinted vignette "
            "with a faint glow behind the emblem and dark space all round the edge"
        ),
    },
    "earth": {
        "name": "ochre brown",
        "hex": "#B47A40",
        "field": (
            "rich earthy ochre brown colour field (#B47A40), shading from deep dark umber-brown in the corners "
            "through warm raw-ochre stone brown to bright pale sandstone-ivory highlights; earthy brown rather than yellow gold"
        ),
        "chip_emblem": (
            "luminous earthy ochre brown light (#B47A40) with a warm pale-ivory core and crisp edges, softly blooming, "
            "with a little painterly texture; the background is a deep, almost black dark-umber tinted vignette "
            "with a faint glow behind the emblem and dark space all round the edge"
        ),
    },
    "metal": {
        "name": "silver-white",
        "hex": "#FFFFFF",
        "field": (
            "rich cool silver-white platinum colour field (#FFFFFF), shading from deep dark charcoal-slate shadow in the corners "
            "through gleaming cold steel-silver to blazing pure white highlights; strictly silver-white metallic, NO gold and NO yellow tint"
        ),
        "chip_emblem": (
            "luminous cool silver-white platinum light (#FFFFFF) with a blazing pure white core and crisp metallic edges, "
            "strictly silver-white with NO gold or yellow tint, softly blooming, with a little painterly texture; "
            "the background is a deep, almost black cool charcoal-slate vignette with a faint silver glow behind the emblem "
            "and dark space all round the edge"
        ),
    },
    # Physical bone (#BFB39A) used strictly for status/status_sundered per Art Bible §7.8 F4 (no fire glow on debuffs)
    "phys": {
        "name": "bone",
        "hex": "#BFB39A",
        "field": (
            "rich pale bone colour field (#BFB39A), shading from deep dark charcoal-ash shadow in the corners "
            "through weathered bone-grey to stark ivory-white highlights; cool ash and bone palette, strictly NO fire, NO orange, and NO red glow"
        ),
        "chip_emblem": (
            "luminous pale bone light (#BFB39A) with a stark white core and crisp edges, softly blooming; "
            "the background is a deep charcoal vignette with dark space all round the edge"
        ),
    },
}

# Exact per-category output size on disk (verified against existing assets/icons/)
CAT_OUT_SIZE = {
    "arts": 128,
    "status": 256,
    "techniques": 128,
    "wards": 256,
}

STYLE_TEMPLATE = (
    "Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese xianxia "
    "cultivation theme. The whole square is filled with a {field}; nearly monochrome, one hue family from deep shadow "
    "to blazing white. The subject is caught mid-moment; solid forms are dark or mid-tone silhouettes cut against intense "
    "glowing energy, which is the brightest thing in the image. Strong bloom, sparks and motion streaks, a dynamic often "
    "diagonal composition cropped tight so the effect fills the frame and runs off its edges. Vivid and luminous, high "
    "contrast, readable at 48 pixels. No text, no letters, no numbers, no border, no frame, no UI, no watermark."
)

WARD_STYLE_TEMPLATE = (
    "Square game ability icon, semi-realistic painted concept art, cinematic protective spell-effect still, Chinese xianxia "
    "cultivation theme. The whole square is filled with a {field}; nearly monochrome, one hue family from deep shadow "
    "to blazing white. Symmetric, closed, calm protective barrier with concentric rings and centred luminous glow, no hectic "
    "spark trails; solid forms are dark or mid-tone silhouettes cut against steady glowing energy. High contrast, readable "
    "at 48 pixels. No text, no letters, no numbers, no border, no frame, no UI, no watermark."
)

CHIP_STYLE_TEMPLATE = (
    "Small square status-effect icon for a game HUD, painted in a semi-realistic glowing concept-art manner, "
    "Chinese xianxia cultivation theme. One single bold emblem, centred, filling about two thirds of the square, "
    "with a thick simple silhouette that still reads at 24 pixels. The emblem is made of {chip_emblem}. "
    "Minimal detail, no scene, no extra objects, no motion clutter. No text, no letters, no numbers, no border, "
    "no frame, no ring, no UI, no watermark."
)

# Explicit per-key subject overrides where v1 subject wording explicitly encoded old gold/vermilion/fire-on-debuff cues.
# Every subject preserves the exact original silhouette and concept while cleanly harmonising hue words with Palette v2 & F4.
SUBJECT_OVERRIDES: dict[str, str] = {
    # --- Metal (#E3B341 gold -> #FFFFFF silver-white) ---
    "arts/art_blood_quench_blade": (
        "Blood-Quench Blade: a blazing white-hot steel blade plunged into a dark quenching basin, "
        "a dramatic burst of steam and crisp silver-white metallic sparks erupting"
    ),
    "arts/art_closing_palm": (
        "Closing Palm: two dark-silhouetted palms clapping shut on a steel blade, crisp silver-white sparks bursting between them"
    ),
    "arts/art_flying_blade_retinue": (
        "Flying Blade Retinue: a formation of many small flying silver-white steel blades sweeping through the air "
        "in one arc like a flock of birds, all pointing the same way"
    ),
    "arts/art_last_stitch": (
        "Last Stitch: a gleaming silver-white steel needle pulling the final luminous thread stitch taut through a closing seam"
    ),
    "arts/art_ledger_reckoning": (
        "Ledger Reckoning: a burnished silver-steel abacus with a sharp jian sword laid across it, gleaming silver beads flying outward"
    ),
    "arts/art_lustral_bell": (
        "Lustral Bell: a radiant silver-white spirit bell ringing, concentric waves of pure white metallic light washing dark motes out of the air"
    ),
    "arts/art_needle_rain": (
        "Needle Rain: a dense slanting rain of fine silver-white steel needles, each one a razor-bright platinum streak"
    ),
    "arts/art_notch_the_foe": (
        "Notch the Foe: a keen sword point carving three sharp glowing silver-white notches into a dark steel armour plate"
    ),
    "arts/art_peg_line_cut": (
        "Peg-Line Cut: a steel sword cutting cleanly along a taut blazing silver-white chalk line stretched between two iron pegs"
    ),
    "arts/art_quench": (
        "Quench: a blazing white-hot sword plunged into dark water, a dramatic burst of vapour and blinding silver-white metallic light"
    ),
    "arts/art_quick_draw_cut": (
        "Quick Draw Cut: a sword flashing out of its dark scabbard in a single blinding razor-line of pure silver-white light"
    ),
    "arts/art_re_temper": (
        "Re-Temper: a cracked steel blade being re-forged on a dark anvil, a heavy hammer blow throwing bright silver-white sparks"
    ),
    "arts/art_shatter_edge_cleave": (
        "Shatter-Edge Cleave: a heavy dark steel blade cleaving down and bursting into flying razor-bright silver-white shards at the moment of impact"
    ),
    "arts/art_sheathed_edge": (
        "Sheathed Edge: a straight jian sword thrusting diagonally, its blade blazing with intense silver-white metallic light, charged and held back as pure white qi gathers"
    ),
    "arts/art_sundering_wedge": (
        "Sundering Wedge: a gleaming silver-steel wedge hammered into a dark iron breastplate, the plate cracking open in two along a blinding white seam"
    ),
    "arts/art_thorn_chorus": (
        "Thorn Chorus: a steel blade bristling with sharp silver-white metallic barbs, each barb gleaming bright like a chorus of points"
    ),
    "arts/art_through_the_mountain": (
        "Through the Mountain: a silver sword piercing straight through a dark mountain peak, a blinding beam of pure silver-white light pouring through the breach"
    ),
    "arts/art_whetstone_pass": (
        "Whetstone Pass: a keen steel blade edge drawn along a dark whetstone in one fast pass, a bright fountain of silver-white sparks spraying off it"
    ),
    "arts/art_writ_of_reckoning": (
        "Writ of Reckoning: a luminous silver-white writ scroll pinned to dark stone by a gleaming steel blade"
    ),
    "status/counter_temper": (
        "a sharp steel sword tip glowing white-hot silver from the tempering forge, one bright platinum spark"
    ),
    "status/element_metal": (
        "a gleaming silver-white platinum yuanbao ingot with crisp metallic facets"
    ),
    "status/status_exposed": (
        "a dark steel breastplate pierced by a sharp glowing silver-white target reticle cutting cleanly through its centre, strictly no fire or orange glow"
    ),
    "wards/ward_golden_bell": (
        "A protective ward, symmetric and calm, no motion: a huge translucent silver-white spirit bell dome covering a meditating cultivator, pure platinum-silver metallic sheen"
    ),
    "wards/ward_golden_light_shield": (
        "A protective ward, symmetric and calm, no motion: a radiant round shield of pure silver-white metallic light hanging before a calm figure"
    ),

    # --- Earth (#B9772E ochre -> #B47A40 earthy ochre brown) ---
    "arts/art_bedrock_breath": (
        "Bedrock Breath: a meditating cultivator seated on dark bedrock, breath rising like warm ochre-brown stone dust, the earth glowing beneath"
    ),
    "arts/art_mending_breath": (
        "Mending Breath: a stream of glowing warm ochre-brown earthen dust flowing over a cracked stone body and sealing the fissures"
    ),
    "arts/art_quarry_offering": (
        "Quarry Offering: dark ritual drops falling onto a cracked quarry boulder, the stone splitting along veins of glowing warm ochre-brown earth light where each drop lands"
    ),
    "techniques/tech_deep_vein_scripture": (
        "Deep Vein Scripture: a closed cultivation scripture book with weathered dark bronze-inlaid stone covers, seen at a slight angle, "
        "a miner's scripture half-buried in rock, glowing warm ochre-brown ore veins running out of its pages into the stone"
    ),

    # --- Fire (#E8442A vermilion -> #FF7A1A flame orange) ---
    "arts/art_red_lotus_ring": (
        "Red Lotus Ring: a spinning ring of blazing flame-orange lotus petals sculpted from roaring solar fire, whirling in mid-air"
    ),
    "status/counter_heat": (
        "a single incandescent flame-orange glowing coal radiating waves of white-hot heat"
    ),
    "techniques/tech_red_sun_scripture": (
        "Red Sun Scripture: a closed cultivation scripture book with dark lacquered binding, seen at a slight angle, "
        "a blazing flame-orange solar emblem on its cover with four swirling tongues of bright orange fire rising from its pages"
    ),

    # --- F4 Debuff Rule: status/status_sundered moved from Fire #E8442A to Physical bone #BFB39A ---
    "status/status_sundered": (
        "a heavy dark iron breastplate cleaved cleanly in two halves, stark pale bone-white fracture shockwave splitting the jagged seam, "
        "cool ash-grey shards, strictly no fire, no flames, no orange, no red glow"
    ),
}

# Explicit element override for F4 compliance
ELEMENT_OVERRIDES: dict[str, str] = {
    "status/status_sundered": "phys",
}


def resolve_api_key() -> str:
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    try:
        import winreg  # type: ignore

        for hive, subkey in (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        ):
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    val, _ = winreg.QueryValueEx(kh, "OPENAI_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                pass
    except ImportError:
        pass
    raise RuntimeError("OPENAI_API_KEY not found in environment or Windows registry.")


def load_f8_targets() -> list[dict[str, Any]]:
    """Read PROVENANCE.json and extract the exact 143 v1-palette fight icon targets."""
    prov = json.loads(PROVENANCE_PATH.read_text(encoding="utf-8"))
    targets: list[dict[str, Any]] = []
    for key in sorted(prov.keys()):
        entry = prov[key]
        if not isinstance(entry, dict):
            continue
        old_prompt = str(entry.get("prompt") or "")
        hits = [h for h in V1_HEX_TO_ELEMENT if h.lower() in old_prompt.lower()]
        if not hits:
            continue
        assert len(hits) == 1, f"Unexpected multi-hex match on {key}: {hits}"
        old_hex = hits[0]
        old_el = V1_HEX_TO_ELEMENT[old_hex]
        new_el = ELEMENT_OVERRIDES.get(key, old_el)
        cat, name = key.split("/", 1)
        is_chip = "Small square status-effect icon" in old_prompt
        is_ward = cat == "wards"

        # Extract subject cleanly from original prompt unless overridden
        if key in SUBJECT_OVERRIDES:
            subject = SUBJECT_OVERRIDES[key].strip().rstrip(".")
        else:
            parts = re.split(
                r"\s*(?:Square game ability icon|Small square status-effect icon)",
                old_prompt,
                maxsplit=1,
            )
            subject = parts[0].strip().rstrip(".")

        pal = PALETTE_V2[new_el]
        if is_chip:
            style = CHIP_STYLE_TEMPLATE.format(chip_emblem=pal["chip_emblem"])
        elif is_ward:
            style = WARD_STYLE_TEMPLATE.format(field=pal["field"])
        else:
            style = STYLE_TEMPLATE.format(field=pal["field"])

        new_prompt = f"{subject}. {style}"
        seed = zlib.crc32(f"f8_v2::{key}".encode("utf-8")) % 100000

        targets.append(
            {
                "key": key,
                "cat": cat,
                "name": name,
                "old_hex": old_hex,
                "old_el": old_el,
                "new_el": new_el,
                "new_hex": pal["hex"],
                "new_hue_name": pal["name"],
                "is_chip": is_chip,
                "subject": subject,
                "prompt": new_prompt,
                "seed": seed,
                "out_size": CAT_OUT_SIZE[cat],
                "raw_path": RAW_ROOT / cat / f"{name}.png",
                "meta_path": RAW_ROOT / cat / f"{name}-meta.json",
                "game_path": ASSETS_ICONS / cat / f"{name}.png",
            }
        )

    # Assert exact expected scope counts (97 arts, 26 status, 13 techniques, 7 wards = 143)
    by_cat: dict[str, int] = {}
    for t in targets:
        by_cat[t["cat"]] = by_cat.get(t["cat"], 0) + 1
    expected_cat = {"arts": 97, "status": 26, "techniques": 13, "wards": 7}
    if len(targets) != 143 or by_cat != expected_cat:
        raise RuntimeError(f"Scope assertion failed: total={len(targets)} by_cat={by_cat}, expected {expected_cat}")
    return targets


def call_openai(prompt: str, api_key: str) -> dict[str, Any]:
    """Call OpenAI /v1/images/generations with gpt-image-2 at quality='low' ONLY."""
    payload = {
        "model": MODEL,
        "prompt": prompt,
        "n": 1,
        "size": SIZE,
        "quality": QUALITY,
        "output_format": "png",
        "background": "opaque",
    }
    body = json.dumps(payload).encode("utf-8")
    last_err = "unknown"
    for attempt in range(6):
        req = urllib.request.Request(
            "https://api.openai.com/v1/images/generations",
            data=body,
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                return json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = f"HTTP {exc.code}: {err_body}"
            if exc.code in (401, 403) or "insufficient_quota" in err_body or "billing" in err_body:
                raise RuntimeError(f"FATAL_BILLING: {last_err}")
            if exc.code in (429, 500, 502, 503, 504) and attempt < 5:
                wait = min(60, 8 * (2**attempt))
                time.sleep(wait)
                continue
            raise RuntimeError(last_err)
        except Exception as exc:
            last_err = str(exc)
            if attempt < 5:
                time.sleep(min(30, 5 * (attempt + 1)))
                continue
            raise RuntimeError(last_err)
    raise RuntimeError(last_err)


def paint_one(
    target: dict[str, Any],
    api_key: str,
    force: bool = False,
    extra_prompt_note: str = "",
) -> tuple[str, str, dict[str, Any] | None]:
    raw_path: Path = target["raw_path"]
    meta_path: Path = target["meta_path"]
    if not force and raw_path.exists() and meta_path.exists():
        return target["key"], "skip", None

    prompt = target["prompt"]
    if extra_prompt_note:
        prompt = f"{extra_prompt_note.strip().rstrip('.')}. {prompt}"

    resp = call_openai(prompt, api_key)
    b64 = resp["data"][0]["b64_json"]
    raw_bytes = base64.b64decode(b64)

    raw_path.parent.mkdir(parents=True, exist_ok=True)
    # Archive previous attempt on repaint so history is preserved
    prev_history: list[dict[str, Any]] = []
    if force and meta_path.exists():
        try:
            old_m = json.loads(meta_path.read_text(encoding="utf-8"))
            prev_history = list(old_m.get("history", []))
            prev_history.append(
                {
                    "timestamp": old_m.get("timestamp"),
                    "prompt": old_m.get("prompt"),
                    "usage": old_m.get("usage"),
                }
            )
        except Exception:
            pass
        if raw_path.exists():
            arch_dir = RAW_ROOT / "_replaced" / target["cat"]
            arch_dir.mkdir(parents=True, exist_ok=True)
            idx = len(prev_history)
            (arch_dir / f"{target['name']}_v{idx}.png").write_bytes(raw_path.read_bytes())

    raw_path.write_bytes(raw_bytes)
    meta = {
        "key": target["key"],
        "cat": target["cat"],
        "name": target["name"],
        "old_hex": target["old_hex"],
        "old_el": target["old_el"],
        "new_el": target["new_el"],
        "new_hex": target["new_hex"],
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "seed": target["seed"],
        "prompt": prompt,
        "usage": resp.get("usage") or {},
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "repaint_count": len(prev_history),
        "history": prev_history,
    }
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return target["key"], "ok", resp.get("usage") or {}


def install_all(targets: list[dict[str, Any]]) -> int:
    installed = 0
    for t in targets:
        raw_path: Path = t["raw_path"]
        game_path: Path = t["game_path"]
        if not raw_path.exists():
            raise FileNotFoundError(f"Missing raw master for {t['key']}: {raw_path}")
        im = Image.open(raw_path).convert("RGB")
        sz = t["out_size"]
        im_out = im.resize((sz, sz), Image.LANCZOS)
        game_path.parent.mkdir(parents=True, exist_ok=True)
        im_out.save(game_path, "PNG")
        installed += 1
    return installed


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


def _hex_to_rgb(hx: str) -> tuple[int, int, int]:
    return (int(hx[1:3], 16), int(hx[3:5], 16), int(hx[5:7], 16))


def _build_sheet(
    out_path: Path,
    title: str,
    subtitle: str,
    sections: list[tuple[str, list[dict[str, Any]]]],
    cols: int = 9,
) -> None:
    font_title = _load_font(22)
    font_sec = _load_font(16)
    font_lbl = _load_font(11)
    font_tag = _load_font(10)

    bg_sheet = (20, 15, 12)
    col_card = (36, 28, 22)
    col_border = (86, 68, 52)
    col_gold = (236, 222, 190)
    col_muted = (176, 160, 134)

    thumb = 128
    cell_w = thumb + 16
    cell_h = thumb + 40
    gap_x = 10
    gap_y = 10
    pad = 24
    header_h = 58
    sec_hdr_h = 32
    sec_gap = 18

    sheet_w = pad * 2 + cols * cell_w + (cols - 1) * gap_x
    total_h = pad + header_h
    for _, items in sections:
        rows = (len(items) + cols - 1) // cols
        total_h += sec_hdr_h + rows * cell_h + max(0, rows - 1) * gap_y + sec_gap
    total_h += pad

    sheet = Image.new("RGB", (sheet_w, total_h), bg_sheet)
    draw = ImageDraw.Draw(sheet)

    draw.text((pad, pad), title, fill=col_gold, font=font_title)
    draw.text((pad, pad + 30), subtitle, fill=col_muted, font=font_lbl)

    y = pad + header_h
    for sec_title, items in sections:
        draw.text((pad, y + 6), sec_title, fill=col_gold, font=font_sec)
        draw.line((pad, y + 27, sheet_w - pad, y + 27), fill=col_border, width=1)
        y += sec_hdr_h

        for idx, t in enumerate(items):
            r = idx // cols
            c = idx % cols
            cx = pad + c * (cell_w + gap_x)
            cy = y + r * (cell_h + gap_y)

            draw.rounded_rectangle(
                (cx, cy, cx + cell_w - 1, cy + cell_h - 1),
                radius=5,
                fill=col_card,
                outline=col_border,
                width=1,
            )

            # Swatch dot showing target Palette v2 hex
            sw_col = _hex_to_rgb(t["new_hex"])
            draw.rectangle((cx + 8, cy + 7, cx + 18, cy + 17), fill=sw_col, outline=(220, 220, 220))
            short_name = t["name"]
            for pref in ("art_", "tech_", "ward_"):
                if short_name.startswith(pref):
                    short_name = short_name[len(pref) :]
            if len(short_name) > 20:
                short_name = short_name[:19] + "…"
            draw.text((cx + 22, cy + 6), short_name, fill=col_gold, font=font_lbl)
            draw.text(
                (cx + 8, cy + 21),
                f"{t['new_el']} {t['new_hex']} ({t['out_size']})",
                fill=col_muted,
                font=font_tag,
            )

            gp: Path = t["game_path"]
            if gp.exists():
                ic = Image.open(gp).convert("RGB").resize((thumb, thumb), Image.LANCZOS)
                sheet.paste(ic, (cx + 8, cy + 34))
                draw.rectangle((cx + 8, cy + 34, cx + 8 + thumb - 1, cy + 34 + thumb - 1), outline=(30, 34, 39), width=1)
            else:
                draw.text((cx + 24, cy + 80), "MISSING", fill=(230, 60, 70), font=font_sec)

        rows = (len(items) + cols - 1) // cols
        y += rows * cell_h + max(0, rows - 1) * gap_y + sec_gap

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, "PNG")


def build_contact_sheets(targets: list[dict[str, Any]]) -> None:
    arts = [t for t in targets if t["cat"] == "arts"]
    status = [t for t in targets if t["cat"] == "status"]
    techs = [t for t in targets if t["cat"] == "techniques"]
    wards = [t for t in targets if t["cat"] == "wards"]

    _build_sheet(
        CONTACT_1,
        "F8 Palette v2 Fight Icons — Contact Sheet 1 (Arts 1–72)",
        "gpt-image-2 quality=low | Metal #FFFFFF | Earth #B47A40 | Fire #FF7A1A | Wood #22B07A | Water #2A50E0",
        [("Arts 1–72 (72 of 97, 128x128 RGB)", arts[:72])],
        cols=9,
    )
    _build_sheet(
        CONTACT_2,
        "F8 Palette v2 Fight Icons — Contact Sheet 2 (Remaining 71: Arts 73–97, Status, Techniques, Wards)",
        "gpt-image-2 quality=low | Metal #FFFFFF | Earth #B47A40 | Fire #FF7A1A | Wood #22B07A | Water #2A50E0 | F4 Sundered #BFB39A",
        [
            ("Arts 73–97 (25 of 97, 128x128 RGB)", arts[72:]),
            ("Status / Counter / Stance / Element Chips (26, 256x256 RGB)", status),
            ("Techniques (13, 128x128 RGB)", techs),
            ("Wards (7, 256x256 RGB)", wards),
        ],
        cols=9,
    )


def write_provenance_sidecar(targets: list[dict[str, Any]]) -> dict[str, Any]:
    entries: dict[str, dict[str, Any]] = {}
    totals = {"api_calls": 0, "input_tokens": 0, "text_in": 0, "output_tokens": 0, "image_out": 0}
    repainted_keys: list[str] = []

    def _add_usage(u: dict[str, Any] | None) -> None:
        if not isinstance(u, dict) or not u:
            return
        totals["api_calls"] += 1
        in_tok = int(u.get("input_tokens", 0))
        out_tok = int(u.get("output_tokens", 0))
        in_d = u.get("input_tokens_details") or {}
        out_d = u.get("output_tokens_details") or {}
        totals["input_tokens"] += in_tok
        totals["output_tokens"] += out_tok
        totals["text_in"] += int(in_d.get("text_tokens", in_tok))
        totals["image_out"] += int(out_d.get("image_tokens", out_tok))

    for t in targets:
        meta_path: Path = t["meta_path"]
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        _add_usage(meta.get("usage"))
        hist = meta.get("history") or []
        if hist:
            repainted_keys.append(t["key"])
            for h in hist:
                _add_usage(h.get("usage"))

        entries[t["key"]] = {
            "source": f"ai/openai/f8_v2/{t['cat']}/{t['name']}.png",
            "provider": "openai",
            "model": MODEL,
            "quality": QUALITY,
            "seed": meta.get("seed", t["seed"]),
            "prompt": meta.get("prompt", t["prompt"]),
            "picked_by": "lane-A3-f8-v2-qc",
        }

    usd_text = totals["text_in"] * PRICE_TEXT_IN_PER_M / 1_000_000
    usd_img = totals["image_out"] * PRICE_IMAGE_OUT_PER_M / 1_000_000
    usd_total = usd_text + usd_img

    payload = {
        "meta": {
            "lane": "tierB2_f8",
            "model": MODEL,
            "quality": QUALITY,
            "palette": "Art Bible §7.5 / design/research/poe-node-icons.md §4b Palette v2",
            "counts": {
                "total": len(targets),
                "arts": sum(1 for t in targets if t["cat"] == "arts"),
                "status": sum(1 for t in targets if t["cat"] == "status"),
                "techniques": sum(1 for t in targets if t["cat"] == "techniques"),
                "wards": sum(1 for t in targets if t["cat"] == "wards"),
            },
            "palette_v2_hex_mapping": {
                "metal": {"v1": "#E3B341", "v2": "#FFFFFF", "hue": "silver-white", "count": 30},
                "earth": {"v1": "#B9772E", "v2": "#B47A40", "hue": "ochre brown", "count": 27},
                "fire": {"v1": "#E8442A", "v2": "#FF7A1A", "hue": "flame orange", "count": 29},
                "phys_f4_sundered": {
                    "v1": "#E8442A",
                    "v2": "#BFB39A",
                    "hue": "bone (F4 debuff rule: no fire glow on status_sundered)",
                    "count": 1,
                },
                "wood": {"v1": "#2FBF8A", "v2": "#22B07A", "hue": "qing blue-green", "count": 28},
                "water": {"v1": "#3F6FE0", "v2": "#2A50E0", "hue": "sapphire blue", "count": 28},
            },
            "repainted_keys": repainted_keys,
            "repaint_count": len(repainted_keys),
            "usage_totals": totals,
            "cost_usd_measured": {
                "text_input_usd": round(usd_text, 4),
                "image_output_usd": round(usd_img, 4),
                "total_usd": round(usd_total, 4),
                "rates_note": f"text_in=${PRICE_TEXT_IN_PER_M}/1M, image_out=${PRICE_IMAGE_OUT_PER_M}/1M (gpt-image-2 low)",
            },
        },
        "entries": entries,
    }
    SIDECAR_PATH.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return payload["meta"]


def main() -> int:
    ap = argparse.ArgumentParser(description="Repaint 143 F8 fight icons to Palette v2 with gpt-image-2 quality=low.")
    ap.add_argument("--dry", action="store_true", help="Print counts and sample rewritten prompts without API calls.")
    ap.add_argument("--only", default="", help="Comma-separated PROVENANCE keys (e.g. arts/art_sheathed_edge,wards/ward_golden_bell).")
    ap.add_argument("--force", action="store_true", help="Force regeneration of selected keys (archives old masters).")
    ap.add_argument("--note", default="", help="Optional extra prompt guidance prepended during targeted --only --force repaints.")
    ap.add_argument("--install-only", action="store_true", help="Skip API calls; install from masters, rebuild contact sheets & sidecar.")
    ap.add_argument("--workers", type=int, default=8, help="Parallel worker threads (default 8).")
    args = ap.parse_args()

    targets = load_f8_targets()
    by_key = {t["key"]: t for t in targets}

    if args.only.strip():
        want = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in want if k not in by_key]
        if unknown:
            raise SystemExit(f"Unknown keys not in 143 F8 set: {unknown}")
        selected = [by_key[k] for k in want]
    else:
        selected = targets

    to_gen = [t for t in selected if args.force or not (t["raw_path"].exists() and t["meta_path"].exists())]
    print(f"F8 targets verified: total={len(targets)} | selected={len(selected)} | to_generate={len(to_gen)} | quality={QUALITY}")

    if args.dry:
        sample_keys = [
            "arts/art_sheathed_edge",
            "arts/art_strata_hammer",
            "arts/art_twin_flame_echo",
            "arts/art_harvest_bloom",
            "arts/art_swelling_tide_palm",
            "status/element_metal",
            "status/status_sundered",
            "wards/ward_golden_bell",
            "techniques/tech_red_sun_scripture",
        ]
        for sk in sample_keys:
            t = by_key[sk]
            print(f"\n[{sk}] {t['old_el']}({t['old_hex']}) -> {t['new_el']}({t['new_hex']})\n  {t['prompt']}")
        return 0

    if not args.install_only and to_gen:
        api_key = resolve_api_key()
        t0 = time.time()
        errors: list[tuple[str, str]] = []
        done = 0
        lock = threading.Lock()
        with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
            futs = {ex.submit(paint_one, t, api_key, args.force, args.note): t["key"] for t in to_gen}
            for fut in concurrent.futures.as_completed(futs):
                k = futs[fut]
                try:
                    _, st, usage = fut.result()
                    with lock:
                        done += 1
                        if done % 10 == 0 or done == len(to_gen) or len(to_gen) <= 25:
                            tok_s = ""
                            if isinstance(usage, dict) and usage:
                                tok_s = f" in={usage.get('input_tokens', 0)} out={usage.get('output_tokens', 0)}"
                            print(f"[{done:03d}/{len(to_gen):03d}] {k}: {st}{tok_s}", flush=True)
                except Exception as exc:
                    with lock:
                        done += 1
                        print(f"[{done:03d}/{len(to_gen):03d}] {k}: ERROR {exc}", flush=True)
                        errors.append((k, str(exc)))
        elapsed = time.time() - t0
        print(f"Generation finished in {elapsed:.1f}s | errors={len(errors)}", flush=True)
        if errors:
            for k, msg in errors:
                print(f"  FAILED {k}: {msg}", file=sys.stderr)
            return 1

    n_inst = install_all(targets)
    print(f"Installed {n_inst}/143 icons to assets/icons/{{arts,status,techniques,wards}}/")
    build_contact_sheets(targets)
    print(f"Wrote contact sheets:\n  {CONTACT_1}\n  {CONTACT_2}")
    meta = write_provenance_sidecar(targets)
    print(f"Wrote provenance sidecar: {SIDECAR_PATH}")
    print("Measured usage:", json.dumps(meta["usage_totals"]))
    print("Measured cost USD:", json.dumps(meta["cost_usd_measured"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
