#!/usr/bin/env python3
r"""Resumable Wave 4 item-icon generator & contact-sheet builder for Act X.

Reads the 51 locked `icon_prompt` briefs from:
  - `design/world/depth/act10_craft_treasures/pack_act10_herbs.json`     (17 herbs -> `herb_<id>`)
  - `design/world/depth/act10_craft_treasures/pack_act10_pills.json`     (22 pills -> `pill_<id>`)
  - `design/world/depth/act10_craft_treasures/pack_act10_treasures.json` (11 new + 1 existing `dao_slip` -> `treasure_<id>`)

Supports:
  - `--provider gemini` (default; `gemini-3.1-flash-image` via Google AI Studio `GEMINI_API_KEY`,
    anchored to 1 existing reference icon per category for 100% visual cohesion)
  - `--provider openai` (`gpt-image-2`, `quality="low"`, hard cap $0.50)

Saves raw masters + `128x128` RGB PNG (`LANCZOS`) staged icons under:
  `tools/asset-pipeline/icons/ai/<provider>/act10/{raw,staged}/`
and builds a labeled review contact sheet at:
  `production/qa/evidence/act10-craft-treasures-2026-12-06/act10-icons-contact-sheet.png`

Does NOT write to `assets/icons/` unless `--install` is explicitly passed after user review!

Usage:
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --dry
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --only herb_bach_kim_hoa
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --workers 6
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --only pill_xich_diem_dan --force
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --contact-only
  python -I tools/asset-pipeline/icons/gen_act10_item_icons.py --provider gemini --install
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures
import io
import json
import os
from pathlib import Path
import re
import shutil
import sys
import time
import urllib.error
import urllib.request
from typing import Any

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
STAGING_PACKS_DIR = ROOT / "design" / "world" / "depth" / "act10_craft_treasures"
CONTACT_PATH = ROOT / "production" / "qa" / "evidence" / "act10-craft-treasures-2026-12-06" / "act10-icons-contact-sheet.png"
GAME_ITEMS_DIR = ROOT / "assets" / "icons" / "items"
GAME_TRADE_DIR = ROOT / "assets" / "icons" / "trade_goods"

OPENAI_MODEL = "gpt-image-2"
OPENAI_QUALITY = "low"
OPENAI_SIZE = "1024x1024"
OPENAI_EST_COST = 0.006
OPENAI_BUDGET_CAP_USD = 0.50

GEMINI_DEFAULT_MODEL = "gemini-3.1-flash-image"

# Category style anchors (live reference icons in assets/icons/items/)
CATEGORY_REF_ICONS: dict[str, Path] = {
    "herbs": GAME_ITEMS_DIR / "herb_hoa_linh_chi.png",
    "pills": GAME_ITEMS_DIR / "pill_hoang_long_dan.png",
    "treasures": GAME_ITEMS_DIR / "treasure_linh_can_qua.png",
}

OPENAI_STYLE = (
    "A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) "
    "world: %s. The object alone, centred and filling about 80 %% of the square, three-quarter view, on a plain very dark "
    "warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong contrast so it "
    "reads at 48 pixels, gentle light from the upper left, a faint glow of spiritual energy where it suits. No text, no "
    "letters, no characters, no frame, no border, no watermark."
)

GEMINI_STYLE = (
    "Use the attached image ONLY as a visual style, lighting, and background reference. "
    "Match its exact refined semi-realistic xianxia painterly rendering, its plain pitch-dark warm-black vignette background "
    "fading smoothly to pure black at the edges, its gentle upper-left key light, its crisp high-contrast edges readable at "
    "48 pixels, and its faint ethereal spiritual-energy glow hugging the object. "
    "Do NOT copy the object or colors from the reference image — paint a completely new inventory item icon showing ONLY this "
    "requested subject: {subject}. "
    "Composition: the single object alone, centered, three-quarter view, filling about 78% of the 1:1 square canvas with clean "
    "dark margin on all four sides (never cropped at any edge). "
    "STRICTLY NO text, NO letters, NO Chinese characters, NO numbers, NO UI frame, NO border, NO pedestal box, NO watermark."
)

STRIP_TAIL_RE = re.compile(r",\s*muted\s+dark\s+xianxia.*$", re.IGNORECASE)
STRIP_LEAD_RE = re.compile(r"^(?:Isolated|Centered)\s+", re.IGNORECASE)


def resolve_gemini_api_key() -> str:
    """Resolve `GEMINI_API_KEY` from `os.environ` or Windows `HKCU\\Environment` fallback."""
    env_val = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_val:
        return env_val
    if os.name == "nt":
        try:
            import winreg  # type: ignore[import-not-found]

            for hive, subkey in (
                (winreg.HKEY_CURRENT_USER, r"Environment"),
                (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
            ):
                try:
                    with winreg.OpenKey(hive, subkey) as kh:
                        val, _ = winreg.QueryValueEx(kh, "GEMINI_API_KEY")
                        if isinstance(val, str) and val.strip():
                            return val.strip()
                except OSError:
                    continue
        except ImportError:
            pass
    raise RuntimeError("GEMINI_API_KEY was not found in environment variables or Windows registry.")


def _clean_subject(raw_prompt: str) -> str:
    s = STRIP_TAIL_RE.sub("", raw_prompt.strip()).strip().rstrip(".")
    s = STRIP_LEAD_RE.sub("", s).strip()
    if s and s[0].isupper():
        s = s[0].lower() + s[1:]
    return s


def load_specs() -> list[dict[str, str]]:
    """Loads the exact 51 Act X icon specs in canonical pack order."""
    specs: list[dict[str, str]] = []
    sources = [
        ("herbs", "herb_", "pack_act10_herbs.json"),
        ("pills", "pill_", "pack_act10_pills.json"),
        ("treasures", "treasure_", "pack_act10_treasures.json"),
    ]
    for group, prefix, fname in sources:
        doc = json.loads((STAGING_PACKS_DIR / fname).read_text(encoding="utf-8"))
        for e in doc["entries"]:
            raw_p = str(e.get("icon_prompt", "")).strip()
            if not raw_p:
                raise ValueError(f"Missing icon_prompt on {fname}:{e['id']}")
            specs.append(
                {
                    "key": f"{prefix}{e['id']}",
                    "id": str(e["id"]),
                    "group": group,
                    "name_en": str(e["name_en"]),
                    "subject": _clean_subject(raw_p),
                }
            )
        for pe in doc.get("existing_polish", []) or []:
            raw_p = str(pe.get("icon_prompt", "")).strip()
            if raw_p:
                specs.append(
                    {
                        "key": f"{prefix}{pe['id']}",
                        "id": str(pe["id"]),
                        "group": group,
                        "name_en": str(pe["id"]),
                        "subject": _clean_subject(raw_p),
                    }
                )
    return specs


def _save_master_and_staged(raw_dir: Path, staged_dir: Path, key: str, raw_bytes: bytes, meta: dict[str, Any]) -> None:
    raw_dir.mkdir(parents=True, exist_ok=True)
    staged_dir.mkdir(parents=True, exist_ok=True)
    raw_path = raw_dir / f"{key}.png"
    staged_path = staged_dir / f"{key}.png"
    im = Image.open(io.BytesIO(raw_bytes)).convert("RGB")
    im.save(raw_path, format="PNG")
    im.resize((128, 128), Image.LANCZOS).save(staged_path, format="PNG")
    (raw_dir / f"{key}-meta.json").write_text(
        json.dumps(meta, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n"
    )


def paint_gemini(
    spec: dict[str, str],
    *,
    raw_dir: Path,
    staged_dir: Path,
    api_key: str,
    model: str,
    ref_bytes_map: dict[str, bytes],
    force: bool = False,
    subject_override: str = "",
) -> tuple[str, str]:
    key = spec["key"]
    raw_path = raw_dir / f"{key}.png"
    staged_path = staged_dir / f"{key}.png"
    if not force and raw_path.exists():
        if not staged_path.exists():
            staged_dir.mkdir(parents=True, exist_ok=True)
            Image.open(raw_path).convert("RGB").resize((128, 128), Image.LANCZOS).save(staged_path, format="PNG")
        return key, "skip"

    from google import genai
    from google.genai import types

    subj = subject_override or spec["subject"]
    prompt = GEMINI_STYLE.format(subject=subj)
    ref_bytes = ref_bytes_map[spec["group"]]
    client = genai.Client(api_key=api_key)

    last_err = ""
    for attempt in range(4):
        try:
            resp = client.models.generate_content(
                model=model,
                contents=[
                    types.Part.from_bytes(data=ref_bytes, mime_type="image/png"),
                    prompt,
                ],
                config=types.GenerateContentConfig(
                    response_modalities=["IMAGE"],
                    image_config=types.ImageConfig(aspect_ratio="1:1", image_size="1K"),
                ),
            )
            img_bytes: bytes | None = None
            for cand in getattr(resp, "candidates", []) or []:
                content = getattr(cand, "content", None)
                for part in getattr(content, "parts", []) or []:
                    inline = getattr(part, "inline_data", None)
                    if inline is not None and getattr(inline, "data", None):
                        data_val = inline.data
                        img_bytes = base64.b64decode(data_val) if isinstance(data_val, str) else bytes(data_val)
                        break
                if img_bytes:
                    break
            if img_bytes:
                meta = {
                    "key": key,
                    "group": spec["group"],
                    "provider": "gemini",
                    "model": model,
                    "ref_icon": CATEGORY_REF_ICONS[spec["group"]].name,
                    "subject": subj,
                    "prompt": prompt,
                }
                _save_master_and_staged(raw_dir, staged_dir, key, img_bytes, meta)
                return key, "ok"
            last_err = "empty image response"
        except Exception as exc:
            last_err = str(exc)[:280]
            if any(code in last_err for code in ("429", "500", "502", "503", "504", "RESOURCE_EXHAUSTED", "UNAVAILABLE")):
                time.sleep(8 * (attempt + 1))
                continue
        if attempt < 3:
            time.sleep(4 * (attempt + 1))
    return key, f"error: {last_err}"


def paint_openai(
    spec: dict[str, str],
    *,
    raw_dir: Path,
    staged_dir: Path,
    force: bool = False,
    subject_override: str = "",
) -> tuple[str, str]:
    key = spec["key"]
    raw_path = raw_dir / f"{key}.png"
    staged_path = staged_dir / f"{key}.png"
    if not force and raw_path.exists():
        if not staged_path.exists():
            staged_dir.mkdir(parents=True, exist_ok=True)
            Image.open(raw_path).convert("RGB").resize((128, 128), Image.LANCZOS).save(staged_path, format="PNG")
        return key, "skip"

    subj = subject_override or spec["subject"]
    prompt = OPENAI_STYLE % subj
    body = json.dumps(
        {"model": OPENAI_MODEL, "prompt": prompt, "n": 1, "size": OPENAI_SIZE, "quality": OPENAI_QUALITY}
    ).encode("utf-8")
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=body,
        headers={
            "Authorization": "Bearer " + os.environ["OPENAI_API_KEY"],
            "Content-Type": "application/json",
        },
    )
    resp: dict[str, Any] | None = None
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=300) as fh:
                resp = json.load(fh)
            break
        except urllib.error.HTTPError as e:
            err_body = e.read().decode("utf-8", errors="replace")[:300]
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            return key, f"HTTP {e.code} {err_body}"
        except Exception as exc:
            if attempt < 3:
                time.sleep(5 * (attempt + 1))
                continue
            return key, f"error {exc}"

    assert resp is not None
    raw_bytes = base64.b64decode(resp["data"][0]["b64_json"])
    meta = {
        "key": key,
        "group": spec["group"],
        "provider": "openai",
        "model": OPENAI_MODEL,
        "quality": OPENAI_QUALITY,
        "size": OPENAI_SIZE,
        "subject": subj,
        "prompt": prompt,
        "usage": resp.get("usage"),
    }
    _save_master_and_staged(raw_dir, staged_dir, key, raw_bytes, meta)
    return key, "ok"


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for cand in (
        "C:/Windows/Fonts/consolab.ttf",
        "C:/Windows/Fonts/consola.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ):
        if Path(cand).exists():
            try:
                return ImageFont.truetype(cand, size)
            except Exception:
                pass
    return ImageFont.load_default()


def build_contact_sheet(
    specs: list[dict[str, str]],
    staged_dir: Path,
    subtitle: str,
    out_path: Path = CONTACT_PATH,
) -> Path:
    """Builds a crisp, high-readability labeled contact sheet grouped by Herbs, Pills, Treasures."""
    cols = 8
    tile = 128
    pad_x = 18
    pad_y = 14
    label_h = 34
    cell_w = tile + pad_x
    cell_h = tile + label_h + pad_y
    margin = 24
    title_h = 48
    header_h = 36

    groups = [
        ("SPIRIT HERBS (17)", [s for s in specs if s["group"] == "herbs"]),
        ("ALCHEMY PILLS (22)", [s for s in specs if s["group"] == "pills"]),
        ("HEAVENLY TREASURES (12: 11 NEW + DAO_SLIP)", [s for s in specs if s["group"] == "treasures"]),
    ]

    total_h = margin + title_h
    for _, items in groups:
        rows = (len(items) + cols - 1) // cols
        total_h += header_h + rows * cell_h + 16
    total_h += margin
    total_w = margin * 2 + cols * cell_w - pad_x

    canvas = Image.new("RGB", (total_w, total_h), (20, 17, 15))
    draw = ImageDraw.Draw(canvas)
    font_title = _load_font(22)
    font_hdr = _load_font(16)
    font_lbl = _load_font(11)

    draw.text(
        (margin, margin),
        f"Act X Item Icons — {len(specs)} Staged 128x128 Icons ({subtitle})",
        fill=(238, 224, 198),
        font=font_title,
    )

    y = margin + title_h
    for hdr, items in groups:
        draw.rectangle([margin, y, total_w - margin, y + header_h - 6], fill=(42, 34, 28))
        draw.text((margin + 10, y + 6), hdr, fill=(235, 200, 130), font=font_hdr)
        y += header_h

        for idx, s in enumerate(items):
            r = idx // cols
            c = idx % cols
            x = margin + c * cell_w
            cy = y + r * cell_h
            img_p = staged_dir / f"{s['key']}.png"
            if img_p.exists():
                im = Image.open(img_p).convert("RGB").resize((tile, tile), Image.LANCZOS)
                canvas.paste(im, (x, cy))
                draw.rectangle([x - 1, cy - 1, x + tile, cy + tile], outline=(78, 66, 54), width=1)
            else:
                draw.rectangle([x, cy, x + tile, cy + tile], fill=(60, 20, 20), outline=(220, 80, 80), width=2)
                draw.text((x + 28, cy + 56), "MISSING", fill=(255, 180, 180), font=font_lbl)

            lbl = s["id"]
            if len(lbl) > 19:
                parts = lbl.split("_")
                mid = max(1, len(parts) // 2)
                l1 = "_".join(parts[:mid])
                l2 = "_".join(parts[mid:])
                draw.text((x, cy + tile + 4), l1[:20], fill=(224, 216, 202), font=font_lbl)
                draw.text((x, cy + tile + 18), l2[:20], fill=(185, 175, 160), font=font_lbl)
            else:
                draw.text((x, cy + tile + 6), lbl, fill=(224, 216, 202), font=font_lbl)

        rows = (len(items) + cols - 1) // cols
        y += rows * cell_h + 16

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG")
    return out_path


def install_staged(specs: list[dict[str, str]], staged_dir: Path) -> tuple[int, int]:
    """Copies staged 128x128 RGB PNGs into assets/icons/items/ (+ trade_goods/ for 17 herbs)."""
    GAME_ITEMS_DIR.mkdir(parents=True, exist_ok=True)
    GAME_TRADE_DIR.mkdir(parents=True, exist_ok=True)
    n_items = 0
    n_trade = 0
    for s in specs:
        src = staged_dir / f"{s['key']}.png"
        if not src.exists():
            raise FileNotFoundError(f"Missing staged icon: {src}")
        shutil.copy2(src, GAME_ITEMS_DIR / f"{s['key']}.png")
        n_items += 1
        if s["group"] == "herbs":
            shutil.copy2(src, GAME_TRADE_DIR / f"{s['id']}.png")
            n_trade += 1
    return n_items, n_trade


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Generate staged Act X item icons + contact sheet.")
    ap.add_argument("--provider", choices=["gemini", "openai"], default="gemini")
    ap.add_argument("--gemini-model", default=GEMINI_DEFAULT_MODEL)
    ap.add_argument("--only", default="", help="Comma-separated icon keys (e.g. herb_bach_kim_hoa,pill_xich_diem_dan).")
    ap.add_argument("--workers", type=int, default=6, help="Parallel worker threads (default 6).")
    ap.add_argument("--dry", action="store_true", help="Print plan without calling API.")
    ap.add_argument("--force", action="store_true", help="Repaint selected keys even if master exists.")
    ap.add_argument("--subject-override", default="", help="Optional custom subject string when repainting a single --only key.")
    ap.add_argument("--contact-only", action="store_true", help="Rebuild contact sheet from existing staged PNGs.")
    ap.add_argument("--install", action="store_true", help="Install staged 128x128 PNGs into assets/icons/items/ and trade_goods/ (ONLY after user approval!).")
    args = ap.parse_args(argv)

    out_root = HERE / "ai" / args.provider / "act10"
    raw_dir = out_root / "raw"
    staged_dir = out_root / "staged"
    subtitle = f"{args.gemini_model}, style-anchored" if args.provider == "gemini" else f"{OPENAI_MODEL}, quality={OPENAI_QUALITY}"

    specs = load_specs()
    spec_by_key = {s["key"]: s for s in specs}

    if args.install:
        ni, nt = install_staged(specs, staged_dir)
        print(f"INSTALLED ({args.provider}): {ni} icons -> assets/icons/items/ + {nt} herb icons -> assets/icons/trade_goods/")
        return 0

    if args.contact_only:
        out = build_contact_sheet(specs, staged_dir, subtitle)
        print(f"CONTACT SHEET BUILT: {out.as_posix()} ({len(specs)} tiles)")
        return 0

    if args.only:
        req_keys = [k.strip() for k in args.only.split(",") if k.strip()]
        unknown = [k for k in req_keys if k not in spec_by_key]
        if unknown:
            print(f"ERROR: unknown key(s): {unknown}", file=sys.stderr)
            return 2
        selected = [spec_by_key[k] for k in req_keys]
    else:
        selected = specs

    if args.subject_override and len(selected) != 1:
        print("ERROR: --subject-override requires exactly one key via --only.", file=sys.stderr)
        return 2

    to_paint = [s for s in selected if args.force or not (raw_dir / f"{s['key']}.png").exists()]
    print(f"Act X Icons ({args.provider}): {len(selected)} selected ({len(to_paint)} to paint, {len(selected) - len(to_paint)} cached)")
    if args.provider == "gemini":
        print(f"Model: {args.gemini_model} | aspect_ratio=1:1, image_size=1K -> 128x128 RGB PNG | style refs: { {k: v.name for k, v in CATEGORY_REF_ICONS.items()} }")
    else:
        est = len(to_paint) * OPENAI_EST_COST
        print(f"Model: {OPENAI_MODEL} | quality={OPENAI_QUALITY} | est cost=${est:.4f} / cap ${OPENAI_BUDGET_CAP_USD:.2f}")
        if not args.dry and est > OPENAI_BUDGET_CAP_USD + 1e-9:
            print(f"ABORT: Estimated cost ${est:.4f} exceeds hard cap ${OPENAI_BUDGET_CAP_USD:.2f}!", file=sys.stderr)
            return 1

    if args.dry:
        for i, s in enumerate(selected, 1):
            print(f"  [{i:02d}/{len(selected):02d}] {s['key']} :: {s['subject']}")
        return 0

    t0 = time.time()
    ok_cnt = skip_cnt = err_cnt = 0

    if args.provider == "gemini":
        api_key = resolve_gemini_api_key()
        ref_bytes_map = {grp: p.read_bytes() for grp, p in CATEGORY_REF_ICONS.items()}
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
            futs = [
                ex.submit(
                    paint_gemini,
                    s,
                    raw_dir=raw_dir,
                    staged_dir=staged_dir,
                    api_key=api_key,
                    model=args.gemini_model,
                    ref_bytes_map=ref_bytes_map,
                    force=args.force,
                    subject_override=args.subject_override,
                )
                for s in selected
            ]
            for fut in concurrent.futures.as_completed(futs):
                k, res = fut.result()
                if res == "ok":
                    ok_cnt += 1
                    print(f"  OK {k} ({ok_cnt + skip_cnt}/{len(selected)})", flush=True)
                elif res == "skip":
                    skip_cnt += 1
                else:
                    err_cnt += 1
                    print(f"  FAIL {k}: {res}", flush=True)
    else:
        if not os.environ.get("OPENAI_API_KEY"):
            print("ABORT: OPENAI_API_KEY not found in environment.", file=sys.stderr)
            return 1
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
            futs = [
                ex.submit(
                    paint_openai,
                    s,
                    raw_dir=raw_dir,
                    staged_dir=staged_dir,
                    force=args.force,
                    subject_override=args.subject_override,
                )
                for s in selected
            ]
            for fut in concurrent.futures.as_completed(futs):
                k, res = fut.result()
                if res == "ok":
                    ok_cnt += 1
                elif res == "skip":
                    skip_cnt += 1
                else:
                    err_cnt += 1
                    print(f"  FAIL {k}: {res}", flush=True)

    elapsed = time.time() - t0
    print(f"Painted: {ok_cnt} | Skipped: {skip_cnt} | Errors: {err_cnt} | Elapsed: {elapsed:.1f}s")
    if ok_cnt + skip_cnt > 0 and not args.only:
        out = build_contact_sheet(specs, staged_dir, subtitle)
        print(f"Contact sheet: {out.as_posix()}")
    return 0 if err_cnt == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
