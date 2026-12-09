"""50%-Off OpenAI Batch API Generic Tile Landscape Painting Pipeline.

Matches the studio's standing OpenAI Batch API policy (batch_paint_places.py):
  - Endpoint: POST /v1/images/generations via /v1/files + /v1/batches (50%-off Batch API)
  - Model:    gpt-image-2.6-sunburst
  - Size:     1536x1024 (center-cropped to exact 1536x864 16:9 WebP quality=84, method=6)
  - Quality:  low ONLY
  - API key:  HKCU\\Environment (winreg), falling back to os.environ["OPENAI_API_KEY"] (NEVER logged)
  - Staging:  build/tile-art-pipeline/{raw,webp,meta,batch,qa_sheets}/
  - Install:  ONLY writes assets/art/tiles/<id>.webp and assets/data/tile_biome_art.json (v2)
              when `install` subcommand is explicitly invoked.

Subcommands (run from repo root):
  python -I tools/asset-pipeline/tiles/batch_paint_tiles.py prepare [--pilot]
  python -I tools/asset-pipeline/tiles/batch_paint_tiles.py submit [--pilot] --confirm-spend
  python -I tools/asset-pipeline/tiles/batch_paint_tiles.py status [--batch-id ...]
  python -I tools/asset-pipeline/tiles/batch_paint_tiles.py collect [--batch-id ...] [--build-sheets]
  python -I tools/asset-pipeline/tiles/batch_paint_tiles.py install
"""
import argparse
import base64
import glob
import json
import math
import os
import re
import shutil
import sys
import time
import urllib.error
import urllib.request
import uuid

from PIL import Image, ImageDraw, ImageFont, ImageStat

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import check_tile_prompts as ctp  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
DEFAULT_CATALOG = os.path.join(HERE, "tile_art_catalog.json")

STAGE_DIR = os.path.join(ROOT, "build", "tile-art-pipeline")
RAW_DIR = os.path.join(STAGE_DIR, "raw")
WEBP_DIR = os.path.join(STAGE_DIR, "webp")
META_DIR = os.path.join(STAGE_DIR, "meta")
BATCH_DIR = os.path.join(STAGE_DIR, "batch")
QA_SHEETS_DIR = os.path.join(STAGE_DIR, "qa_sheets")

GAME_TILES_DIR = os.path.join(ROOT, "assets", "art", "tiles")
GAME_MANIFEST_PATH = os.path.join(ROOT, "assets", "data", "tile_biome_art.json")

# HARD-LOCKED GENERATION PARAMETERS (DO NOT CHANGE)
OPENAI_FILES_URL = "https://api.openai.com/v1/files"
OPENAI_BATCHES_URL = "https://api.openai.com/v1/batches"
BATCH_ENDPOINT = "/v1/images/generations"
MODEL = "gpt-image-2.6-sunburst"
API_SIZE = "1536x1024"
QUALITY = "low"
TARGET_W, TARGET_H = 1536, 864
WEBP_QUALITY = 84
WEBP_METHOD = 6
EST_USD_PER_IMAGE_SYNC = 0.015  # ~$0.015 sync for 1536x1024 low
BATCH_EST_USD_PER_IMAGE = EST_USD_PER_IMAGE_SYNC * 0.5  # 50%-off Batch API pricing (~$0.0075/img)

# Aerial Golden-Hour Generic Terrain Art Direction (aligned with PLACE_STYLE in paint_remaining_places.py)
TILE_STYLE = (
    "A painted illustration of an ordinary stretch of wilderness or countryside in an original Chinese cultivation "
    "(xianxia) world, for a historical grand-strategy game. Seen from high above at a steep aerial angle, as a bird "
    "circling overhead would see it, so that wide expanses of terrain fill nearly the entire frame with little or no "
    "sky. Refined semi-realistic painting with soft visible brushwork, rich natural colour, golden-hour light from the "
    "upper left with long soft shadows to the lower right, matching the game's painted relief map. Unlike a famous "
    "landmark or settlement, this is ordinary unnamed countryside or wilderness at true geographic scale (kilometres "
    "across), with no central monument, no magical anomaly, no glowing pool, and no hero structure. Strictly NO "
    "temples, pagodas, sect halls, pavilions, palaces, fortresses, towns, villages, huts, houses, dug-out caves, "
    "tunnels, ruins, shrines, statues, boats, ships, caravans, people, horses, banners, flags, magical glow, floating "
    "rocks, text, labels, frames, borders, or watermarks."
)

TILE_USAGE = (
    "How it is used: this wide 16:9 aerial banner illustrates a generic wilderness or countryside map tile in the "
    "Tile Details panel inside a carved wood frame, matching the exact visual grammar of the game's aerial place "
    "banners. It represents ordinary unnamed land rather than a famous landmark. Tiles in the same terrain family "
    "must feel like neighboring stretches of the same map region painted by the same hand under the same golden-hour "
    "light."
)

DEV_TIER_DIRECTIVES = {
    "wild": (
        "Human footprint (aerial scale): none — 100% untouched wilderness across kilometres of terrain, with zero "
        "trails, paths, tracks, roads, fences, stone walls, clearings, fields, terraces, bridges, smoke, or "
        "structures of any kind."
    ),
    "rural": (
        "Human footprint (aerial scale): minimal rural margin — seen from high above, at most a thin unpaved dirt "
        "footpath, narrow winding country track, or subtle cleared grazing strip occupying less than ten percent of "
        "the terrain; zero villages, hero compounds, buildings, huts, houses, roofs, shrines, towers, horses, or "
        "people."
    ),
    "settled": (
        "Human footprint (aerial scale): quiet open rural countryside — seen from high above, a quiet worn stone or "
        "dirt country road and patchwork terraced farmland with low dry-stone field walls across the valley floor and "
        "gentle slopes; still open rural countryside with zero villages, towns, hero compounds, houses, huts, roofs, "
        "towers, horses, or people."
    ),
}

# Contact sheet palette
BG = (20, 22, 26)
CAP_BG = (30, 33, 40)
PAIR_BORDER = (118, 178, 146)
TILE_BORDER = (80, 88, 102)
TEXT_MAIN = (242, 240, 232)
TEXT_SUB = (182, 190, 204)
TEXT_HDR = (232, 214, 152)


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


def _atomic_write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    os.replace(tmp, path)


def _is_valid_webp(path):
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        return False
    try:
        with Image.open(path) as im:
            return im.format == "WEBP" and im.size == (TARGET_W, TARGET_H)
    except Exception:
        return False


def crop_and_encode_webp(raw_path, webp_path):
    """Center-crop 1536x1024 raw PNG to exact 1536x864 (16:9) and encode WebP quality=84, method=6."""
    with Image.open(raw_path) as src_im:
        im = src_im.convert("RGB")
        w, h = im.size
        if (w, h) == (TARGET_W, TARGET_H):
            cropped = im
        elif w == TARGET_W and h > TARGET_H:
            top = (h - TARGET_H) // 2
            cropped = im.crop((0, top, TARGET_W, top + TARGET_H))
        else:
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
        cropped.save(webp_path, "WEBP", quality=WEBP_QUALITY, method=WEBP_METHOD)
    return os.path.getsize(webp_path)


def assemble_prompt(card, families):
    """Assemble exact generation prompt inheriting verbatim family_anchor for sibling cohesion."""
    fam = families[card["family"]]
    dev_tiers = card.get("dev_tier") or ["wild"]
    if "settled" in dev_tiers:
        dev_key = "settled"
    elif "rural" in dev_tiers:
        dev_key = "rural"
    else:
        dev_key = "wild"
    return (
        TILE_STYLE
        + "\n\n"
        + TILE_USAGE
        + f"\n\nTerrain family look ({fam['label']}): "
        + fam["family_anchor"]
        + "\n\n"
        + DEV_TIER_DIRECTIVES[dev_key]
        + "\n\nAerial terrain composition: "
        + card["variant_composition"]
    )


def _load_and_validate_catalog(catalog_path):
    with open(catalog_path, encoding="utf-8") as fh:
        catalog = json.load(fh)
    errors, warnings, stats = ctp.validate_catalog(catalog)
    for w in warnings:
        print("WARN:", w)
    if errors:
        for e in errors:
            print("ERROR:", e)
        sys.exit(f"Pre-spend lint FAILED: {len(errors)} errors, {len(warnings)} warnings.")
    print(
        f"Pre-spend lint PASS: {stats['total_cards']} cards, {stats['total_families']} families, "
        f"{stats['biomes_covered']}/19 biomes, {stats['pilot_count']} pilot cards ({len(warnings)} warnings)."
    )
    return catalog


def _shard_prefix(is_pilot):
    return "pilot_shard_" if is_pilot else "shard_"


def _load_state(batch_dir):
    state_path = os.path.join(batch_dir, "state.json")
    if os.path.exists(state_path):
        with open(state_path, encoding="utf-8") as fh:
            return json.load(fh), state_path
    return {"batches": {}}, state_path


def _api_json_request(url, api_key, method="GET", payload=None, timeout=120):
    headers = {"Authorization": f"Bearer {api_key}"}
    data = None
    if payload is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as fh:
            return json.loads(fh.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")[:500]
        raise RuntimeError(f"HTTP {e.code} from {url}: {body}") from e


def _upload_batch_file(filepath, api_key):
    boundary = f"----AntigravityTileBatch{uuid.uuid4().hex}"
    filename = os.path.basename(filepath)
    with open(filepath, "rb") as fh:
        file_bytes = fh.read()

    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="purpose"\r\n\r\nbatch\r\n'.encode("utf-8"),
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{filename}"\r\n'
            f"Content-Type: application/jsonl\r\n\r\n"
        ).encode("utf-8"),
        file_bytes,
        f"\r\n--{boundary}--\r\n".encode("utf-8"),
    ]
    body = b"".join(parts)
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": f"multipart/form-data; boundary={boundary}",
    }
    req = urllib.request.Request(OPENAI_FILES_URL, data=body, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=300) as fh:
            return json.loads(fh.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        msg = e.read().decode("utf-8", errors="replace")[:500]
        raise RuntimeError(f"HTTP {e.code} uploading {filename}: {msg}") from e


def _download_file(file_id, out_path, api_key):
    url = f"{OPENAI_FILES_URL}/{file_id}/content"
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {api_key}"}, method="GET")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    tmp = f"{out_path}.tmp.{os.getpid()}"
    try:
        with urllib.request.urlopen(req, timeout=600) as fh, open(tmp, "wb") as out_fh:
            shutil.copyfileobj(fh, out_fh, length=1024 * 1024)
        os.replace(tmp, out_path)
    except Exception:
        if os.path.exists(tmp):
            os.remove(tmp)
        raise


def cmd_prepare(args):
    # Strict policy guard
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert API_SIZE == "1536x1024"

    catalog = _load_and_validate_catalog(args.catalog)
    families = catalog["families"]
    tiles = catalog["tiles"]

    if args.pilot:
        selected = [c for c in tiles if c.get("pilot")]
        if not selected:
            sys.exit("ERROR: No cards marked with pilot=true in catalog.")
    else:
        selected = list(tiles)

    todo = []
    skipped_stage = 0
    skipped_game = 0
    for card in selected:
        cid = card["id"]
        if not args.include_existing:
            if _is_valid_webp(os.path.join(WEBP_DIR, f"{cid}.webp")):
                skipped_stage += 1
                continue
            if _is_valid_webp(os.path.join(GAME_TILES_DIR, f"{cid}.webp")):
                skipped_game += 1
                continue
        prompt_text = assemble_prompt(card, families)
        line_obj = {
            "custom_id": f"tile__{cid}",
            "method": "POST",
            "url": BATCH_ENDPOINT,
            "body": {
                "model": MODEL,
                "prompt": prompt_text,
                "size": API_SIZE,
                "quality": QUALITY,
                "output_format": "png",
            },
        }
        todo.append((card, prompt_text, line_obj))

    prefix = _shard_prefix(args.pilot)
    shard_size = max(1, int(args.shard_size))
    shards = [todo[i : i + shard_size] for i in range(0, len(todo), shard_size)]
    total_bytes = 0

    if not args.dry_run:
        os.makedirs(args.out_dir, exist_ok=True)
        for old_shard in glob.glob(os.path.join(args.out_dir, f"{prefix}*.jsonl")):
            os.remove(old_shard)
        dump_name = "planned_prompts_pilot.txt" if args.pilot else "planned_prompts.txt"
        with open(os.path.join(args.out_dir, dump_name), "w", encoding="utf-8") as pfh:
            for card, ptxt, _ in todo:
                pfh.write(
                    f"=== {card['id']} | family={card['family']} | biome={card['biome']} "
                    f"| climate={card['climate']} | dev={card['dev_tier']} | geo={card['geography']} ===\n"
                )
                pfh.write(ptxt + "\n\n")

    for idx, chunk in enumerate(shards, start=1):
        shard_name = f"{prefix}{idx:02d}.jsonl"
        payload_bytes = (
            "\n".join(json.dumps(item, ensure_ascii=False) for _, _, item in chunk) + "\n"
        ).encode("utf-8")
        total_bytes += len(payload_bytes)
        if not args.dry_run:
            with open(os.path.join(args.out_dir, shard_name), "wb") as fh:
                fh.write(payload_bytes)

    est_cost = len(todo) * BATCH_EST_USD_PER_IMAGE
    mode_tag = "DRY-RUN " if args.dry_run else ""
    scope_tag = "PILOT" if args.pilot else "FULL CATALOG"
    print(
        f"\n{mode_tag}PREPARE SUMMARY ({scope_tag}):\n"
        f"  Catalog cards selected : {len(selected)} / {len(tiles)}\n"
        f"  Skipped existing       : {skipped_stage} in staged webp/, {skipped_game} in assets/art/tiles/\n"
        f"  Requests to batch      : {len(todo)}\n"
        f"  Shards (size<={shard_size:<3d})    : {len(shards)} ({prefix}*.jsonl in {args.out_dir})\n"
        f"  Total JSONL size       : {total_bytes / 1e3:.1f} KB\n"
        f"  Est. 50%-off cost      : ~${est_cost:.3f} USD (~${est_cost:.2f}) "
        f"(@ ~${BATCH_EST_USD_PER_IMAGE:.4f}/img, model={MODEL}, {API_SIZE}, quality={QUALITY})"
    )


def cmd_submit(args):
    if not args.confirm_spend:
        sys.exit(
            "REFUSED: 'submit' spends real API credits. Re-run with --confirm-spend to upload shards and create batches."
        )

    prefix = _shard_prefix(args.pilot)
    shard_paths = sorted(glob.glob(os.path.join(args.batch_dir, f"{prefix}*.jsonl")))
    if not shard_paths:
        flag = " --pilot" if args.pilot else ""
        sys.exit(f"ERROR: No {prefix}*.jsonl files found in {args.batch_dir}. Run 'prepare{flag}' first.")

    api_key = get_openai_api_key()
    state, state_path = _load_state(args.batch_dir)
    batches = state.setdefault("batches", {})

    submitted_now = 0
    for sp in shard_paths:
        shard_name = os.path.basename(sp)
        existing = batches.get(shard_name)
        if existing and existing.get("batch_id") and not args.force_resubmit:
            print(f"[skip] {shard_name} already submitted -> {existing['batch_id']} ({existing.get('status')})")
            continue

        with open(sp, encoding="utf-8") as fh:
            line_count = sum(1 for ln in fh if ln.strip())
        if line_count == 0:
            print(f"[skip] {shard_name} is empty")
            continue

        print(f"Uploading {shard_name} ({line_count} requests)...", flush=True)
        file_resp = _upload_batch_file(sp, api_key)
        input_file_id = file_resp["id"]

        batch_resp = _api_json_request(
            OPENAI_BATCHES_URL,
            api_key,
            method="POST",
            payload={
                "input_file_id": input_file_id,
                "endpoint": BATCH_ENDPOINT,
                "completion_window": "24h",
            },
        )
        batches[shard_name] = {
            "shard": shard_name,
            "pilot": bool(args.pilot),
            "batch_id": batch_resp["id"],
            "input_file_id": input_file_id,
            "count": line_count,
            "est_usd": round(line_count * BATCH_EST_USD_PER_IMAGE, 4),
            "status": batch_resp.get("status", "validating"),
            "output_file_id": batch_resp.get("output_file_id"),
            "error_file_id": batch_resp.get("error_file_id"),
            "request_counts": batch_resp.get("request_counts", {}),
            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "collected": False,
        }
        _atomic_write_json(state_path, state)
        submitted_now += 1
        print(
            f"  -> created batch {batch_resp['id']} "
            f"(status={batches[shard_name]['status']}, count={line_count}, est=${batches[shard_name]['est_usd']:.3f})",
            flush=True,
        )

    print(f"\nSubmit complete: {submitted_now} new batch(es) created. State saved to {state_path}")


def _refresh_batch_record(rec, api_key):
    bid = rec["batch_id"]
    resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{bid}", api_key, method="GET")
    rec["status"] = resp.get("status", rec.get("status"))
    rec["output_file_id"] = resp.get("output_file_id")
    rec["error_file_id"] = resp.get("error_file_id")
    rec["request_counts"] = resp.get("request_counts", {})
    rec["checked_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    return rec


def cmd_status(args):
    state, state_path = _load_state(args.batch_dir)
    batches = state.get("batches", {})
    api_key = get_openai_api_key()

    targets = []
    if args.batch_id:
        matched = [k for k, v in batches.items() if v.get("batch_id") == args.batch_id]
        if matched:
            for k in matched:
                targets.append((k, batches[k]))
        else:
            # Allow inspecting an arbitrary batch ID directly
            resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{args.batch_id}", api_key, method="GET")
            rc = resp.get("request_counts") or {}
            print(
                f"batch_id={args.batch_id} status={resp.get('status')} "
                f"counts={rc.get('completed', 0)}/{rc.get('failed', 0)}/{rc.get('total', 0)} "
                f"output_file_id={resp.get('output_file_id') or '-'}"
            )
            return
    else:
        if not batches:
            print(f"No batches found in {state_path}.")
            return
        targets = [(k, batches[k]) for k in sorted(batches)]

    rows = []
    for shard_name, rec in targets:
        _refresh_batch_record(rec, api_key)
        rc = rec.get("request_counts") or {}
        comp = rc.get("completed", 0)
        fail = rc.get("failed", 0)
        tot = rc.get("total", rec.get("count", 0))
        rows.append(
            (
                shard_name,
                rec["batch_id"],
                rec["status"],
                f"{comp}/{fail}/{tot}",
                rec.get("output_file_id") or "-",
                rec.get("error_file_id") or "-",
                "yes" if rec.get("collected") else "no",
            )
        )

    _atomic_write_json(state_path, state)

    headers = ("shard", "batch_id", "status", "completed/failed/total", "output_file_id", "error_file_id", "collected")
    widths = [max(len(h), *(len(r[i]) for r in rows)) for i, h in enumerate(headers)]
    fmt = "  ".join(f"{{:{w}}}" for w in widths)
    print(fmt.format(*headers))
    print("  ".join("-" * w for w in widths))
    for r in rows:
        print(fmt.format(*r))


def _qa_check_webp(webp_path):
    """Run automated QA on a 1536x864 WebP: exact dimensions, non-blank luma, border frame heuristic."""
    warnings = []
    with Image.open(webp_path) as im:
        if im.size != (TARGET_W, TARGET_H):
            warnings.append(f"unexpected dimensions {im.size} != ({TARGET_W}, {TARGET_H})")
            return warnings
        gray = im.convert("L")
        stat = ImageStat.Stat(gray)
        mean_luma = stat.mean[0]
        std_luma = stat.stddev[0]
        if mean_luma < 8.0 or mean_luma > 247.0 or std_luma < 8.0:
            warnings.append(f"blank/flat image suspicion (mean_luma={mean_luma:.1f}, std={std_luma:.1f})")

        w, h = gray.size
        strips = [
            gray.crop((0, 0, w, 8)),
            gray.crop((0, h - 8, w, h)),
            gray.crop((0, 0, 8, h)),
            gray.crop((w - 8, 0, w, h)),
        ]
        flat_edges = 0
        for s in strips:
            st = ImageStat.Stat(s)
            if st.stddev[0] < 3.5 and (st.mean[0] < 18.0 or st.mean[0] > 238.0):
                flat_edges += 1
        if flat_edges >= 2 and std_luma > 15.0:
            warnings.append(f"possible solid border/frame detected ({flat_edges}/4 flat extreme edges)")
    return warnings


def _load_font(size, bold=False):
    candidates = [
        "C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf",
    ]
    for p in candidates:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except OSError:
                pass
    return ImageFont.load_default()


def _order_cards_for_sibling_rows(items, cols):
    """Order cards so multi-card sibling families appear immediately adjacent and aligned on rows."""
    by_fam = {}
    for card, wp in items:
        by_fam.setdefault(card["family"], []).append((card, wp))
    for fid in by_fam:
        by_fam[fid].sort(key=lambda x: x[0]["id"])

    # Put multi-card sibling families first so 2-card pairs land cleanly side-by-side in 2-col or 4-col grids
    multi = sorted((fid for fid, arr in by_fam.items() if len(arr) >= 2), key=lambda f: (by_fam[f][0][0]["biome"], f))
    single = sorted((fid for fid, arr in by_fam.items() if len(arr) == 1), key=lambda f: (by_fam[f][0][0]["biome"], f))

    ordered = []
    for fid in multi:
        ordered.extend(by_fam[fid])
    for fid in single:
        ordered.extend(by_fam[fid])
    return ordered, {fid for fid in multi}


def _render_sheet(items, multi_fams, title, out_png, cols=2, tile_w=640, tile_h=360):
    pad = 16
    hdr_h = 44
    cap_h = 48
    rows = math.ceil(len(items) / cols)
    sheet_w = pad + cols * (tile_w + pad)
    sheet_h = pad + hdr_h + rows * (tile_h + cap_h + pad)
    canvas = Image.new("RGB", (sheet_w, sheet_h), BG)
    draw = ImageDraw.Draw(canvas)

    f_hdr = _load_font(18, bold=True)
    f_title = _load_font(14, bold=True)
    f_sub = _load_font(12, bold=False)

    draw.rectangle([pad, pad, sheet_w - pad, pad + hdr_h - 6], fill=(34, 38, 46))
    draw.text((pad + 14, pad + 8), title, fill=TEXT_HDR, font=f_hdr)

    for idx, (card, wp) in enumerate(items):
        r = idx // cols
        c = idx % cols
        x0 = pad + c * (tile_w + pad)
        y0 = pad + hdr_h + r * (tile_h + cap_h + pad)
        with Image.open(wp) as im:
            thumb = im.convert("RGB").resize((tile_w, tile_h), Image.LANCZOS)
        canvas.paste(thumb, (x0, y0))

        is_pair = card["family"] in multi_fams
        border = PAIR_BORDER if is_pair else TILE_BORDER
        draw.rectangle([x0, y0 + tile_h, x0 + tile_w, y0 + tile_h + cap_h], fill=CAP_BG)
        draw.rectangle([x0, y0, x0 + tile_w, y0 + tile_h + cap_h], outline=border, width=2 if is_pair else 1)

        kb = os.path.getsize(wp) / 1024.0
        tag_pair = " [SIBLING PAIR]" if is_pair else ""
        line1 = f"{card['id']}{tag_pair}"
        climate_s = "/".join(card["climate"])
        dev_s = "/".join(card["dev_tier"])
        geo_s = "/".join(card["geography"])
        feat_s = f" feat={','.join(card['features'])}" if card.get("features") else ""
        line2 = f"fam={card['family']} | {climate_s} · {dev_s} · {geo_s}{feat_s} | {kb:.1f} KB"

        draw.text((x0 + 10, y0 + tile_h + 6), line1[:78], fill=TEXT_MAIN, font=f_title)
        draw.text((x0 + 10, y0 + tile_h + 26), line2[:94], fill=TEXT_SUB, font=f_sub)

    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    canvas.save(out_png, "PNG", optimize=True)
    return out_png


def build_qa_sheets(catalog_path):
    with open(catalog_path, encoding="utf-8") as fh:
        catalog = json.load(fh)
    cards_by_id = {c["id"]: c for c in catalog["tiles"]}

    staged = []
    for wp in sorted(glob.glob(os.path.join(WEBP_DIR, "*.webp"))):
        cid = os.path.splitext(os.path.basename(wp))[0]
        if cid in cards_by_id:
            staged.append((cards_by_id[cid], wp))

    if not staged:
        print("No staged WebPs matched catalog; skipping QA sheets.")
        return []

    os.makedirs(QA_SHEETS_DIR, exist_ok=True)
    written = []

    if len(staged) <= 12:
        # Pilot / compact contact sheet: 2 columns at large 640x360 panels with sibling pairs side-by-side
        ordered, multi_fams = _order_cards_for_sibling_rows(staged, cols=2)
        out_png = os.path.join(QA_SHEETS_DIR, "pilot_contact_sheet.png")
        _render_sheet(
            ordered,
            multi_fams,
            f"Generic Tile Art Pilot Contact Sheet ({len(ordered)} cards — green border = sibling cohesion pair)",
            out_png,
            cols=2,
            tile_w=640,
            tile_h=360,
        )
        written.append(out_png)
    else:
        # Full-catalog sheets: group by biome (or chunk into 16-card 4x4 sheets keeping families adjacent)
        ordered, multi_fams = _order_cards_for_sibling_rows(staged, cols=4)
        by_biome = {}
        for item in ordered:
            by_biome.setdefault(item[0]["biome"], []).append(item)
        for biome in sorted(by_biome):
            b_items = by_biome[biome]
            b_ordered, b_multi = _order_cards_for_sibling_rows(b_items, cols=4)
            cols = 2 if len(b_ordered) <= 4 else 4
            tile_w, tile_h = (640, 360) if cols == 2 else (480, 270)
            out_png = os.path.join(QA_SHEETS_DIR, f"biome_{biome}.png")
            _render_sheet(
                b_ordered,
                b_multi,
                f"Tile Art Biome Sheet: {biome} ({len(b_ordered)} cards)",
                out_png,
                cols=cols,
                tile_w=tile_w,
                tile_h=tile_h,
            )
            written.append(out_png)

    print(f"Built {len(written)} QA contact sheet(s) in {QA_SHEETS_DIR}:")
    for p in written:
        print(f"  - {p}")
    return written


def cmd_collect(args):
    with open(args.catalog, encoding="utf-8") as fh:
        catalog = json.load(fh)
    families = catalog["families"]
    cards_by_id = {c["id"]: c for c in catalog["tiles"]}

    state, state_path = _load_state(args.batch_dir)
    batches = state.get("batches", {})
    if not batches:
        sys.exit(f"No batches found in {state_path}.")

    api_key = get_openai_api_key()
    targets = []
    if args.batch_id:
        for k, rec in batches.items():
            if rec.get("batch_id") == args.batch_id:
                targets.append((k, rec))
        if not targets:
            sys.exit(f"ERROR: batch_id {args.batch_id} not found in {state_path}.")
    else:
        targets = [(k, batches[k]) for k in sorted(batches)]

    succeeded = []
    failed = []
    qa_warnings = []
    total_bytes = 0

    for shard_name, rec in targets:
        if rec.get("status") != "completed":
            _refresh_batch_record(rec, api_key)
            _atomic_write_json(state_path, state)
        if rec.get("status") != "completed":
            print(f"[skip] {shard_name} ({rec['batch_id']}) status={rec.get('status')}")
            continue
        out_id = rec.get("output_file_id")
        if not out_id:
            print(f"[skip] {shard_name} has no output_file_id")
            continue
        if rec.get("collected") and not args.recollect:
            print(f"[skip] {shard_name} already collected (use --recollect to re-decode)")
            continue

        out_jsonl = os.path.join(args.batch_dir, f"out_{shard_name}")
        print(f"Downloading {shard_name} output ({out_id}) -> {out_jsonl}...", flush=True)
        _download_file(out_id, out_jsonl, api_key)

        if rec.get("error_file_id"):
            err_jsonl = os.path.join(args.batch_dir, f"err_{shard_name}")
            _download_file(rec["error_file_id"], err_jsonl, api_key)

        os.makedirs(RAW_DIR, exist_ok=True)
        os.makedirs(WEBP_DIR, exist_ok=True)
        os.makedirs(META_DIR, exist_ok=True)

        with open(out_jsonl, encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                row = json.loads(line)
                custom_id = row.get("custom_id", "")
                m = re.match(r"^tile__(.+)$", custom_id)
                cid = m.group(1) if m else custom_id
                resp = row.get("response") or {}
                if row.get("error") or resp.get("status_code") != 200:
                    failed.append({"id": cid, "custom_id": custom_id, "error": row.get("error") or resp.get("body")})
                    continue

                body = resp.get("body") or {}
                data_list = body.get("data") or []
                if not data_list or "b64_json" not in data_list[0]:
                    failed.append({"id": cid, "custom_id": custom_id, "error": "missing data[0].b64_json"})
                    continue

                raw_path = os.path.join(RAW_DIR, f"{cid}.png")
                webp_path = os.path.join(WEBP_DIR, f"{cid}.webp")
                meta_path = os.path.join(META_DIR, f"{cid}.json")
                with open(raw_path, "wb") as rfh:
                    rfh.write(base64.b64decode(data_list[0]["b64_json"]))

                byte_sz = crop_and_encode_webp(raw_path, webp_path)
                total_bytes += byte_sz
                warns = _qa_check_webp(webp_path)
                if warns:
                    qa_warnings.append({"id": cid, "warnings": warns})

                card = cards_by_id.get(cid)
                meta = {
                    "id": cid,
                    "batch_id": rec["batch_id"],
                    "shard": shard_name,
                    "family": card["family"] if card else None,
                    "biome": card["biome"] if card else None,
                    "tags": (
                        {
                            "climate": card["climate"],
                            "elevation": card["elevation"],
                            "geography": card["geography"],
                            "dev_tier": card["dev_tier"],
                            "features": card["features"],
                            "good_hint": card["good_hint"],
                        }
                        if card
                        else None
                    ),
                    "model": MODEL,
                    "size": API_SIZE,
                    "quality": QUALITY,
                    "target_size": f"{TARGET_W}x{TARGET_H}",
                    "webp_quality": WEBP_QUALITY,
                    "webp_kb": round(byte_sz / 1024.0, 1),
                    "usage": body.get("usage"),
                    "qa_warnings": warns,
                    "prompt": assemble_prompt(card, families) if card else None,
                }
                _atomic_write_json(meta_path, meta)
                succeeded.append({"id": cid, "webp_kb": round(byte_sz / 1024.0, 1)})

        rec["collected"] = True
        rec["collected_at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        _atomic_write_json(state_path, state)

    report = {
        "succeeded_count": len(succeeded),
        "failed_count": len(failed),
        "qa_warning_count": len(qa_warnings),
        "total_kb": round(total_bytes / 1024.0, 1),
        "avg_kb": round((total_bytes / 1024.0) / len(succeeded), 1) if succeeded else 0.0,
        "succeeded": succeeded,
        "failed": failed,
        "qa_warnings": qa_warnings,
    }
    report_path = os.path.join(args.batch_dir, "collect_report.json")
    _atomic_write_json(report_path, report)
    print(
        f"\nCollect complete: {len(succeeded)} succeeded, {len(failed)} failed, "
        f"{len(qa_warnings)} QA warnings | total {report['total_kb']:.1f} KB (avg {report['avg_kb']:.1f} KB)\n"
        f"Report: {report_path}"
    )

    if args.build_sheets:
        build_qa_sheets(args.catalog)


def cmd_install(args):
    catalog = _load_and_validate_catalog(args.catalog)
    tiles = catalog["tiles"]

    if not os.path.isdir(WEBP_DIR):
        sys.exit(f"ERROR: Staged WebP directory not found: {WEBP_DIR}")

    missing = []
    ready = []
    for card in tiles:
        cid = card["id"]
        src = os.path.join(WEBP_DIR, f"{cid}.webp")
        if _is_valid_webp(src):
            ready.append((card, src))
        else:
            missing.append(cid)

    if missing and not args.allow_partial:
        sys.exit(
            f"REFUSED: {len(missing)}/{len(tiles)} catalog WebPs are missing or invalid in {WEBP_DIR} "
            f"(first 5: {missing[:5]}). Pass --allow-partial only if intentionally installing a subset."
        )

    os.makedirs(GAME_TILES_DIR, exist_ok=True)
    copied = 0
    total_bytes = 0
    manifest_tiles = []
    biomes_index = {}

    for card, src in ready:
        cid = card["id"]
        dst = os.path.join(GAME_TILES_DIR, f"{cid}.webp")
        shutil.copy2(src, dst)
        copied += 1
        total_bytes += os.path.getsize(dst)

        rel_path = f"res://assets/art/tiles/{cid}.webp"
        manifest_tiles.append(
            {
                "id": cid,
                "path": rel_path,
                "family": card["family"],
                "biome": card["biome"],
                "climate": card["climate"],
                "elevation": card["elevation"],
                "geography": card["geography"],
                "dev_tier": card["dev_tier"],
                "features": card["features"],
                "good_hint": card["good_hint"],
            }
        )
        biomes_index.setdefault(card["biome"], []).append(cid)

    manifest = {
        "schema_version": 2,
        "_doc": (
            "Generic tile landscape art manifest (v2 tagged schema). Backed by 1536x864 WebP banners in "
            "assets/art/tiles/<id>.webp grouped into cohesive archetype families."
        ),
        "installed_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "default": biomes_index.get("temperate_forest", [t["id"] for t in manifest_tiles[:4]]),
        "biomes": biomes_index,
        "tiles": manifest_tiles,
    }
    _atomic_write_json(GAME_MANIFEST_PATH, manifest)
    print(
        f"INSTALL COMPLETE: copied {copied} verified {TARGET_W}x{TARGET_H} WebPs to {GAME_TILES_DIR} "
        f"({total_bytes / 1e6:.2f} MB) and wrote v2 manifest to {GAME_MANIFEST_PATH}."
    )


def build_parser():
    ap = argparse.ArgumentParser(
        description="50%-off OpenAI Batch API Generic Tile Landscape Painting Pipeline "
        "(gpt-image-2.6-sunburst low, 1536x864 WebP q=84)."
    )
    sub = ap.add_subparsers(dest="command", required=True)

    p_prep = sub.add_parser("prepare", help="Lint catalog, skip existing WebPs, and write Batch JSONL shards.")
    p_prep.add_argument("--pilot", action="store_true", help="Select only pilot=true cards")
    p_prep.add_argument("--catalog", default=DEFAULT_CATALOG, help="Path to tile_art_catalog.json")
    p_prep.add_argument("--shard-size", type=int, default=150, help="Max requests per JSONL shard (default 150)")
    p_prep.add_argument("--out-dir", default=BATCH_DIR, help="Output directory for shard JSONL files")
    p_prep.add_argument("--include-existing", action="store_true", help="Do not skip cards with existing 1536x864 WebPs")
    p_prep.add_argument("--dry-run", action="store_true", help="Lint and report counts/cost without writing JSONL")
    p_prep.set_defaults(func=cmd_prepare)

    p_sub = sub.add_parser("submit", help="Upload prepared JSONL shards and create OpenAI Batch jobs.")
    p_sub.add_argument("--pilot", action="store_true", help="Submit pilot_shard_*.jsonl instead of full shard_*.jsonl")
    p_sub.add_argument("--confirm-spend", action="store_true", help="Required flag to authorize real API spend")
    p_sub.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing shards and state.json")
    p_sub.add_argument("--force-resubmit", action="store_true", help="Allow re-submitting an already submitted shard")
    p_sub.set_defaults(func=cmd_submit)

    p_stat = sub.add_parser("status", help="Poll OpenAI Batch API for submitted batches.")
    p_stat.add_argument("--batch-id", default="", help="Optional specific OpenAI batch_id to check")
    p_stat.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing state.json")
    p_stat.set_defaults(func=cmd_status)

    p_col = sub.add_parser("collect", help="Download completed batch outputs, crop/encode 1536x864 WebP q=84, and run QA.")
    p_col.add_argument("--batch-id", default="", help="Optional specific OpenAI batch_id to collect")
    p_col.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing state.json")
    p_col.add_argument("--catalog", default=DEFAULT_CATALOG, help="Path to tile_art_catalog.json")
    p_col.add_argument("--build-sheets", action="store_true", help="Generate QA contact sheets in qa_sheets/")
    p_col.add_argument("--recollect", action="store_true", help="Re-download and re-decode already collected batches")
    p_col.set_defaults(func=cmd_collect)

    p_inst = sub.add_parser(
        "install",
        help="Copy verified 1536x864 WebPs to assets/art/tiles/ and write v2 manifest to assets/data/tile_biome_art.json.",
    )
    p_inst.add_argument("--catalog", default=DEFAULT_CATALOG, help="Path to tile_art_catalog.json")
    p_inst.add_argument("--allow-partial", action="store_true", help="Allow installing when only a subset of WebPs exist")
    p_inst.set_defaults(func=cmd_install)

    return ap


def main():
    ap = build_parser()
    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
