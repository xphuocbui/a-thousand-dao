"""Stage 5: Reusable Place Painting Pipeline (Pilot + Full 1,183-Place Production).

STRICT STANDING POLICY:
  - Endpoint: POST https://api.openai.com/v1/images/generations
  - Model:    gpt-image-2.6-sunburst
  - Size:     1536x1024 (center-cropped to exact 1536x864 16:9 banner)
  - Quality:  low ONLY (never medium, never high, never /v1/images/edits)
  - Output:   build/place-art-pipeline/raw/<id>.png
              build/place-art-pipeline/webp/<id>.webp (1536x864 WebP q=84)
              build/place-art-pipeline/meta/<id>.json
  - Install:  ONLY copies to assets/art/places/<id>.webp when --install is explicitly passed!

Usage (repo root):
  python -I tools/asset-pipeline/places/paint_remaining_places.py --prompts tools/asset-pipeline/places/pilot_20_prompts.json --plan
  python -I tools/asset-pipeline/places/paint_remaining_places.py --prompts tools/asset-pipeline/places/pilot_20_prompts.json --workers 6
  python -I tools/asset-pipeline/places/paint_remaining_places.py --prompts tools/asset-pipeline/places/pilot_20_prompts.json --only 934 --force
  python -I tools/asset-pipeline/places/paint_remaining_places.py --prompts tools/asset-pipeline/places/pilot_20_prompts.json --rebuild-only
  python -I tools/asset-pipeline/places/paint_remaining_places.py --prompts tools/asset-pipeline/places/pilot_20_prompts.json --install
"""
import argparse
import base64
import concurrent.futures
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.request

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
STAGE_DIR = os.path.join(ROOT, "build", "place-art-pipeline")
RAW_DIR = os.path.join(STAGE_DIR, "raw")
WEBP_DIR = os.path.join(STAGE_DIR, "webp")
META_DIR = os.path.join(STAGE_DIR, "meta")
GAME_PLACES_DIR = os.path.join(ROOT, "assets", "art", "places")
DEFAULT_SHEETS = os.path.join(HERE, "regional_style_sheets.json")

# HARD-LOCKED GENERATION PARAMETERS (DO NOT CHANGE)
API_URL = "https://api.openai.com/v1/images/generations"
MODEL = "gpt-image-2.6-sunburst"
API_SIZE = "1536x1024"
QUALITY = "low"
TARGET_W, TARGET_H = 1536, 864
WEBP_QUALITY = 84
EST_USD_PER_IMAGE = 0.015  # ~$0.013-$0.016 per 1536x1024 low

# EXACT unchanged PLACE_STYLE and PLACE_USAGE from tools/asset-pipeline/portraits/paint_authored.py (lines 144-158)
PLACE_STYLE = ("A painted illustration of one place in an original Chinese cultivation (xianxia) world, for a historical "
               "grand-strategy game. Seen from high above at a steep aerial angle, as a bird circling overhead would see "
               "it, so that the whole place and its setting fill the frame. The place is painted at its true, grand, "
               "scale, and cultivators build with magic: a great sect is a domain kilometres across that houses thousands of "
               "people (disciples, servants, artisans, mortal families), with hundreds of buildings, palace-sized halls, "
               "whole mountainsides carved into terraces, towers taller than any mortal could raise, and works no mortal "
               "could build; a minor sect is a walled settlement of dozens to a hundred buildings; a city has walls, "
               "districts and tens of thousands of roofs; a village has all its houses, yards and fields. It is never a "
               "miniature, a model or a small compound. Refined semi-realistic painting with soft visible brushwork, rich natural colour, "
               "golden-hour light from the upper left with long soft shadows to the lower right, matching the game's "
               "painted relief map. No text, labels, banners with writing, flags with symbols, frame, border or "
               "watermark; people appear only as tiny figures that show the scale.")
PLACE_USAGE = ("How it is used: this is the place's own picture, shown as the wide banner at the top of its window in a "
               "carved wood frame. It must read at a glance as this one place and no other, with its signature feature "
               "large and clear.")


def get_openai_api_key():
    """Read OPENAI_API_KEY from Windows HKCU\\Environment (winreg), falling back to os.environ. Never log it."""
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
                val, _ = winreg.QueryValueEx(key, "OPENAI_API_KEY")
                if val and str(val).strip():
                    return str(val).strip()
        except OSError:
            pass
    val = os.environ.get("OPENAI_API_KEY", "").strip()
    if not val:
        raise RuntimeError("OPENAI_API_KEY not found in HKCU\\Environment or process environment.")
    return val


def assemble_prompt(place, sheets):
    rid = str(place["region"])
    sheet = sheets[rid]
    region_name = sheet["region_name"]
    regional_style = sheet["style_block"]
    return (
        PLACE_STYLE
        + "\n\n"
        + PLACE_USAGE
        + f"\n\nRegional style ({region_name}): "
        + regional_style
        + "\n\nScale: "
        + place["size"]
        + "\n\nSetting & subject: "
        + place["subject"]
    )


def crop_and_encode_webp(raw_path, webp_path):
    """Center-crop 1536x1024 raw PNG to exact 1536x864 (16:9) and encode WebP q=84."""
    im = Image.open(raw_path).convert("RGB")
    w, h = im.size
    if (w, h) == (TARGET_W, TARGET_H):
        cropped = im
    elif w == TARGET_W and h > TARGET_H:
        top = (h - TARGET_H) // 2
        cropped = im.crop((0, top, TARGET_W, top + TARGET_H))
    else:
        # Proportional center-crop to 16:9 then resize cleanly to 1536x864
        target_ratio = TARGET_W / TARGET_H
        cur_ratio = w / h
        if cur_ratio > target_ratio:
            new_w = int(round(h * target_ratio))
            left = (w - new_w) // 2
            im = im.crop((left, 0, left + new_w, h))
        else:
            new_h = int(round(w / target_ratio))
            top = (h - new_h) // 2
            im = im.crop((0, top, w, top + new_h))
        cropped = im.resize((TARGET_W, TARGET_H), Image.LANCZOS)

    assert cropped.size == (TARGET_W, TARGET_H), f"Unexpected output size {cropped.size}"
    os.makedirs(os.path.dirname(webp_path), exist_ok=True)
    cropped.save(webp_path, "WEBP", quality=WEBP_QUALITY, method=6)
    return os.path.getsize(webp_path)


def paint_one(place, prompt_text, api_key, force=False, rebuild_only=False):
    pid = int(place["id"])
    raw_path = os.path.join(RAW_DIR, f"{pid}.png")
    webp_path = os.path.join(WEBP_DIR, f"{pid}.webp")
    meta_path = os.path.join(META_DIR, f"{pid}.json")

    if rebuild_only:
        if not os.path.exists(raw_path):
            return pid, "missing_raw", 0, None
        kb = crop_and_encode_webp(raw_path, webp_path) / 1024.0
        return pid, "rebuilt", kb, None

    if os.path.exists(raw_path) and not force:
        if not os.path.exists(webp_path):
            kb = crop_and_encode_webp(raw_path, webp_path) / 1024.0
            return pid, "skip_rebuilt", kb, None
        return pid, "skip", os.path.getsize(webp_path) / 1024.0, None

    # Strict guard against accidental quality/model drift
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert API_SIZE == "1536x1024"

    body = json.dumps(
        {
            "model": MODEL,
            "prompt": prompt_text,
            "n": 1,
            "size": API_SIZE,
            "quality": QUALITY,
        }
    ).encode("utf-8")

    headers = {
        "Authorization": "Bearer " + api_key,
        "Content-Type": "application/json",
    }

    last_err = None
    resp = None
    for attempt in range(4):
        try:
            req = urllib.request.Request(API_URL, data=body, headers=headers, method="POST")
            with urllib.request.urlopen(req, timeout=300) as fh:
                resp = json.loads(fh.read().decode("utf-8"))
            break
        except urllib.error.HTTPError as e:
            msg = e.read().decode("utf-8", errors="replace")[:300]
            last_err = f"HTTP {e.code}: {msg}"
            if e.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(15 * (attempt + 1))
                continue
            return pid, f"ERR {last_err}", 0, None
        except Exception as e:
            last_err = str(e)
            if attempt < 3:
                time.sleep(10 * (attempt + 1))
                continue
            return pid, f"ERR {last_err}", 0, None

    item = resp["data"][0]
    if "b64_json" in item:
        raw_bytes = base64.b64decode(item["b64_json"])
    elif "url" in item:
        with urllib.request.urlopen(item["url"], timeout=120) as ufh:
            raw_bytes = ufh.read()
    else:
        return pid, "ERR no b64_json or url in response", 0, None

    os.makedirs(RAW_DIR, exist_ok=True)
    os.makedirs(META_DIR, exist_ok=True)
    with open(raw_path, "wb") as fh:
        fh.write(raw_bytes)

    kb = crop_and_encode_webp(raw_path, webp_path) / 1024.0
    usage = resp.get("usage")
    with open(meta_path, "w", encoding="utf-8") as fh:
        json.dump(
            {
                "id": pid,
                "name": place["name"],
                "region": place["region"],
                "kind": place["kind"],
                "model": MODEL,
                "size": API_SIZE,
                "quality": QUALITY,
                "target_size": f"{TARGET_W}x{TARGET_H}",
                "webp_quality": WEBP_QUALITY,
                "webp_kb": round(kb, 1),
                "usage": usage,
                "prompt": prompt_text,
            },
            fh,
            ensure_ascii=False,
            indent=1,
        )
    return pid, "ok", kb, usage


def main():
    ap = argparse.ArgumentParser(description="Paint remaining places via gpt-image-2.6-sunburst low quality.")
    ap.add_argument("--prompts", required=True, help="Path to authored prompts JSON file")
    ap.add_argument("--sheets", default=DEFAULT_SHEETS, help="Path to regional_style_sheets.json")
    ap.add_argument("--workers", type=int, default=6, help="Concurrent API workers (default 6)")
    ap.add_argument("--only", default="", help="Comma-separated place IDs to process")
    ap.add_argument("--force", action="store_true", help="Overwrite existing raw PNG / webp for selected places")
    ap.add_argument("--plan", action="store_true", help="Dry-run: print assembled prompts and estimated cost")
    ap.add_argument("--rebuild-only", action="store_true", help="Re-crop/re-encode WebPs from existing raw PNGs")
    ap.add_argument("--install", action="store_true", help="Copy verified 1536x864 WebPs into assets/art/places/")
    args = ap.parse_args()

    with open(args.prompts, encoding="utf-8") as fh:
        places = json.load(fh)["places"]
    with open(args.sheets, encoding="utf-8") as fh:
        sheets = json.load(fh)["regions"]

    if args.only.strip():
        wanted = {int(x.strip()) for x in args.only.split(",") if x.strip()}
        places = [p for p in places if int(p["id"]) in wanted]
        if not places:
            sys.exit(f"No matching place IDs found for --only {args.only}")

    assembled = [(p, assemble_prompt(p, sheets)) for p in places]

    if args.plan:
        os.makedirs(STAGE_DIR, exist_ok=True)
        dump_path = os.path.join(STAGE_DIR, "planned_prompts.txt")
        with open(dump_path, "w", encoding="utf-8") as fh:
            for p, txt in assembled:
                fh.write(f"=== ID {p['id']} | {p['name']} | R{p['region']:02d} | {p['kind']} ===\n")
                fh.write(txt + "\n\n")
        todo = [p for p, _ in assembled if args.force or not os.path.exists(os.path.join(RAW_DIR, f"{p['id']}.png"))]
        print(f"PLAN: {len(places)} selected, {len(todo)} to paint (model={MODEL}, size={API_SIZE}, quality={QUALITY})")
        print(f"Estimated cost: ~${len(todo) * EST_USD_PER_IMAGE:.2f} USD (@ ~${EST_USD_PER_IMAGE:.3f}/img)")
        print(f"Assembled prompts written to: {dump_path}")
        return

    if args.install:
        os.makedirs(GAME_PLACES_DIR, exist_ok=True)
        installed = 0
        total_bytes = 0
        for p in places:
            pid = int(p["id"])
            src = os.path.join(WEBP_DIR, f"{pid}.webp")
            if not os.path.exists(src):
                sys.exit(f"ERROR: cannot install missing staged WebP {src}")
            im = Image.open(src)
            if im.size != (TARGET_W, TARGET_H):
                sys.exit(f"ERROR: {src} has size {im.size} != ({TARGET_W}, {TARGET_H})")
            dst = os.path.join(GAME_PLACES_DIR, f"{pid}.webp")
            shutil.copy2(src, dst)
            total_bytes += os.path.getsize(dst)
            installed += 1
        print(f"INSTALLED {installed} verified {TARGET_W}x{TARGET_H} WebP banners to assets/art/places/ ({total_bytes / 1e6:.2f} MB)")
        return

    api_key = None if args.rebuild_only else get_openai_api_key()
    print(
        f"Running {'REBUILD-ONLY' if args.rebuild_only else 'PAINT'} on {len(assembled)} places "
        f"(model={MODEL}, size={API_SIZE}, quality={QUALITY}, workers={args.workers})..."
    )

    kbs = []
    errors = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
        futs = [
            ex.submit(paint_one, p, txt, api_key, args.force, args.rebuild_only)
            for p, txt in assembled
        ]
        for fut in concurrent.futures.as_completed(futs):
            pid, status, kb, usage = fut.result()
            p_rec = next(p for p in places if int(p["id"]) == pid)
            tok_info = f" tokens={usage.get('total_tokens')}" if isinstance(usage, dict) else ""
            print(f"  [{status:12s}] id={pid:4d} R{p_rec['region']:02d} {p_rec['kind']:14s} {kb:6.1f} KB{tok_info} | {p_rec['name']}", flush=True)
            if status.startswith("ERR"):
                errors.append((pid, status))
            elif kb > 0:
                kbs.append(kb)

    if kbs:
        avg_kb = sum(kbs) / len(kbs)
        proj_mb = (avg_kb * 1183) / 1024.0
        print(
            f"\nSummary: {len(kbs)}/{len(assembled)} ready | avg {TARGET_W}x{TARGET_H} WebP q={WEBP_QUALITY} = {avg_kb:.1f} KB "
            f"(min {min(kbs):.1f} KB, max {max(kbs):.1f} KB) | projected 1,183 places = {proj_mb:.1f} MB"
        )
    if errors:
        print(f"ERRORS ({len(errors)}):", errors)
        sys.exit(1)


if __name__ == "__main__":
    main()
