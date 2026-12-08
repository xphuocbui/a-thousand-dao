"""Stage 5B: 50%-Off OpenAI Batch API Place Painting Pipeline.

Reuses the exact prompt assembly, API key loading (HKCU\\Environment via winreg,
fallback os.environ), generation parameters (gpt-image-2.6-sunburst, 1536x1024,
quality=low), and 1536x864 center-crop WebP q=84 post-processing from
paint_remaining_places.py, plus pre-spend validation from check_place_prompts.py.

Subcommands (run from repo root):
  python -I tools/asset-pipeline/places/batch_paint_places.py prepare
  python -I tools/asset-pipeline/places/batch_paint_places.py submit --confirm-spend
  python -I tools/asset-pipeline/places/batch_paint_places.py status
  python -I tools/asset-pipeline/places/batch_paint_places.py collect --build-sheets
  python -I tools/asset-pipeline/places/batch_paint_places.py install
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

import check_place_prompts as cpp  # noqa: E402
import paint_remaining_places as prp  # noqa: E402

ROOT = prp.ROOT
STAGE_DIR = prp.STAGE_DIR
RAW_DIR = prp.RAW_DIR
WEBP_DIR = prp.WEBP_DIR
GAME_PLACES_DIR = prp.GAME_PLACES_DIR
BATCH_DIR = os.path.join(STAGE_DIR, "batch")
QA_SHEETS_DIR = os.path.join(STAGE_DIR, "qa_sheets")

DEFAULT_PROMPTS_DIR = os.path.join(HERE, "prompts_by_region")
DEFAULT_PILOT = os.path.join(HERE, "pilot_20_prompts.json")
DEFAULT_SHEETS = prp.DEFAULT_SHEETS
DEFAULT_DOSSIERS = cpp.DEFAULT_DOSSIERS

OPENAI_FILES_URL = "https://api.openai.com/v1/files"
OPENAI_BATCHES_URL = "https://api.openai.com/v1/batches"
BATCH_ENDPOINT = "/v1/images/generations"
BATCH_EST_USD_PER_IMAGE = prp.EST_USD_PER_IMAGE * 0.5  # 50%-off Batch API pricing
TOTAL_WORLD_PLACES = 1494

# Contact sheet styling (matches build_pilot_comparison.py)
TILE_W, TILE_H = 480, 270
CAP_H = 44
PAD = 14
HDR_H = 40
BG = (20, 22, 26)
CAP_BG = (30, 33, 40)
ANCHOR_CAP_BG = (52, 42, 22)
ANCHOR_BORDER = (224, 180, 74)
TILE_BORDER = (80, 88, 102)
TEXT_MAIN = (242, 240, 232)
TEXT_SUB = (182, 190, 204)
TEXT_GOLD = (248, 214, 118)


def _atomic_write_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def _is_valid_webp(path):
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        return False
    try:
        with Image.open(path) as im:
            return im.format == "WEBP" and im.size == (prp.TARGET_W, prp.TARGET_H)
    except Exception:
        return False


def _load_all_prompts(prompts_dir, pilot_path):
    """Load r01.json..r20.json from prompts_dir plus pilot_path, deduping by id."""
    files = []
    if prompts_dir and os.path.isdir(prompts_dir):
        region_files = sorted(glob.glob(os.path.join(prompts_dir, "r[0-9][0-9].json")))
        files.extend(region_files)
    elif prompts_dir:
        print(f"Note: prompts-dir not found ({prompts_dir}); checking --pilot only.")

    if pilot_path and os.path.isfile(pilot_path):
        files.append(pilot_path)

    if not files:
        sys.exit("ERROR: No prompt JSON files found in --prompts-dir or --pilot.")

    by_id = {}
    raw_count = 0
    for fp in files:
        with open(fp, encoding="utf-8") as fh:
            payload = json.load(fh)
        places = payload.get("places")
        if not isinstance(places, list):
            sys.exit(f"ERROR: {fp} missing 'places' list.")
        for entry in places:
            raw_count += 1
            pid = entry.get("id")
            if pid is None:
                sys.exit(f"ERROR: entry missing 'id' in {fp}")
            pid_int = int(pid)
            if pid_int not in by_id:
                by_id[pid_int] = entry

    deduped = [by_id[k] for k in sorted(by_id)]
    return deduped, raw_count, len(files)


def _validate_all(places, dossiers_path, sheets_path):
    with open(dossiers_path, encoding="utf-8") as fh:
        d_raw = json.load(fh)
    dossiers = {int(p["id"]): p for p in d_raw["places"]}

    with open(sheets_path, encoding="utf-8") as fh:
        sheets = json.load(fh)["regions"]

    all_errors = []
    all_warnings = []
    for entry in places:
        pid = int(entry["id"])
        errs, warns = cpp.validate_entry(entry, dossiers.get(pid), sheets)
        all_errors.extend(errs)
        all_warnings.extend(warns)

    for w in all_warnings:
        print("WARN:", w)
    if all_errors:
        for e in all_errors:
            print("ERROR:", e)
        sys.exit(
            f"Validation FAILED: {len(all_errors)} errors, {len(all_warnings)} warnings across {len(places)} places."
        )
    print(f"Validation PASS: {len(places)}/{len(places)} places valid ({len(all_warnings)} warnings).")
    return sheets


def cmd_prepare(args):
    places, raw_count, file_count = _load_all_prompts(args.prompts_dir, args.pilot)
    sheets = _validate_all(places, args.dossiers, args.sheets)

    todo = []
    skipped_stage = 0
    skipped_game = 0
    for p in places:
        pid = int(p["id"])
        if not args.include_existing:
            if _is_valid_webp(os.path.join(WEBP_DIR, f"{pid}.webp")):
                skipped_stage += 1
                continue
            if _is_valid_webp(os.path.join(GAME_PLACES_DIR, f"{pid}.webp")):
                skipped_game += 1
                continue
        prompt_text = prp.assemble_prompt(p, sheets)
        line_obj = {
            "custom_id": f"place_{pid}",
            "method": "POST",
            "url": BATCH_ENDPOINT,
            "body": {
                "model": prp.MODEL,
                "prompt": prompt_text,
                "size": prp.API_SIZE,
                "quality": prp.QUALITY,
                "output_format": "png",
            },
        }
        todo.append((pid, line_obj))

    shard_size = max(1, int(args.shard_size))
    shards = [todo[i : i + shard_size] for i in range(0, len(todo), shard_size)]
    total_bytes = 0

    if not args.dry_run:
        os.makedirs(args.out_dir, exist_ok=True)
        for old_shard in glob.glob(os.path.join(args.out_dir, "shard_*.jsonl")):
            os.remove(old_shard)

    for idx, chunk in enumerate(shards, start=1):
        shard_name = f"shard_{idx:02d}.jsonl"
        payload_bytes = ("\n".join(json.dumps(item, ensure_ascii=False) for _, item in chunk) + "\n").encode("utf-8")
        total_bytes += len(payload_bytes)
        if not args.dry_run:
            shard_path = os.path.join(args.out_dir, shard_name)
            with open(shard_path, "wb") as fh:
                fh.write(payload_bytes)

    est_cost = len(todo) * BATCH_EST_USD_PER_IMAGE
    mode_tag = "DRY-RUN " if args.dry_run else ""
    print(
        f"\n{mode_tag}PREPARE SUMMARY:\n"
        f"  Prompt files loaded : {file_count} ({raw_count} raw entries -> {len(places)} unique IDs)\n"
        f"  Skipped existing    : {skipped_stage} in staged webp/, {skipped_game} in assets/art/places/\n"
        f"  Requests to batch   : {len(todo)}\n"
        f"  Shards (size<={shard_size:<3d}) : {len(shards)}"
        + (f" ({args.out_dir})" if not args.dry_run else " (dry-run, nothing written)")
        + f"\n  Total JSONL size    : {total_bytes / 1e6:.2f} MB\n"
        f"  Est. 50%-off cost   : ~${est_cost:.2f} USD (@ ~${BATCH_EST_USD_PER_IMAGE:.4f}/img, model={prp.MODEL}, {prp.API_SIZE}, {prp.QUALITY})"
    )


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
    boundary = f"----AntigravityBatch{uuid.uuid4().hex}"
    filename = os.path.basename(filepath)
    with open(filepath, "rb") as fh:
        file_bytes = fh.read()

    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"purpose\"\r\n\r\nbatch\r\n".encode("utf-8"),
        (
            f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{filename}\"\r\n"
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


def _load_state(batch_dir):
    state_path = os.path.join(batch_dir, "batch_state.json")
    if os.path.exists(state_path):
        with open(state_path, encoding="utf-8") as fh:
            return json.load(fh), state_path
    return {"batches": {}}, state_path


def cmd_submit(args):
    if not args.confirm_spend:
        sys.exit(
            "REFUSED: 'submit' spends real API credits. Re-run with --confirm-spend to upload shards and create batches."
        )

    shard_paths = sorted(glob.glob(os.path.join(args.batch_dir, "shard_*.jsonl")))
    if not shard_paths:
        sys.exit(f"ERROR: No shard_*.jsonl files found in {args.batch_dir}. Run 'prepare' first.")

    api_key = prp.get_openai_api_key()
    state, state_path = _load_state(args.batch_dir)
    batches = state.setdefault("batches", {})

    submitted_now = 0
    for sp in shard_paths:
        shard_name = os.path.basename(sp)
        existing = batches.get(shard_name)
        if existing and existing.get("batch_id"):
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
            "batch_id": batch_resp["id"],
            "input_file_id": input_file_id,
            "count": line_count,
            "status": batch_resp.get("status", "validating"),
            "output_file_id": batch_resp.get("output_file_id"),
            "error_file_id": batch_resp.get("error_file_id"),
            "request_counts": batch_resp.get("request_counts", {}),
            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "collected": False,
        }
        _atomic_write_json(state_path, state)
        submitted_now += 1
        print(f"  -> created batch {batch_resp['id']} (status={batches[shard_name]['status']})", flush=True)

    print(f"\nSubmit complete: {submitted_now} new batch(es) created. State saved to {state_path}")


def cmd_status(args):
    state, state_path = _load_state(args.batch_dir)
    batches = state.get("batches", {})
    if not batches:
        print(f"No batches found in {state_path}.")
        return

    api_key = prp.get_openai_api_key()
    rows = []
    for shard_name in sorted(batches):
        rec = batches[shard_name]
        bid = rec["batch_id"]
        resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{bid}", api_key, method="GET")
        rec["status"] = resp.get("status", rec.get("status"))
        rec["output_file_id"] = resp.get("output_file_id")
        rec["error_file_id"] = resp.get("error_file_id")
        rec["request_counts"] = resp.get("request_counts", {})
        rc = rec["request_counts"] or {}
        comp = rc.get("completed", 0)
        fail = rc.get("failed", 0)
        tot = rc.get("total", rec.get("count", 0))
        rows.append(
            (
                shard_name,
                bid,
                rec["status"],
                f"{comp}/{fail}/{tot}",
                rec["output_file_id"] or "-",
                rec["error_file_id"] or "-",
            )
        )

    _atomic_write_json(state_path, state)

    headers = ("shard", "batch_id", "status", "completed/failed/total", "output_file_id", "error_file_id")
    widths = [max(len(h), *(len(r[i]) for r in rows)) for i, h in enumerate(headers)]
    fmt = "  ".join(f"{{:{w}}}" for w in widths)
    print(fmt.format(*headers))
    print("  ".join("-" * w for w in widths))
    for r in rows:
        print(fmt.format(*r))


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


def _qa_check_webp(webp_path):
    """Run automated QA on a 1536x864 WebP: exact dimensions, non-blank luma, border frame heuristic."""
    warnings = []
    with Image.open(webp_path) as im:
        if im.size != (prp.TARGET_W, prp.TARGET_H):
            warnings.append(f"unexpected dimensions {im.size} != ({prp.TARGET_W}, {prp.TARGET_H})")
            return warnings
        gray = im.convert("L")
        stat = ImageStat.Stat(gray)
        mean_luma = stat.mean[0]
        std_luma = stat.stddev[0]
        if mean_luma < 8.0 or mean_luma > 247.0 or std_luma < 8.0:
            warnings.append(f"blank/flat image suspicion (mean_luma={mean_luma:.1f}, std={std_luma:.1f})")

        # Border frame/edge anomaly heuristic: compare 8px outer strips against interior variance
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


def _build_qa_sheets(dossiers_path, sheets_path):
    with open(dossiers_path, encoding="utf-8") as fh:
        dossiers = {int(p["id"]): p for p in json.load(fh)["places"]}
    with open(sheets_path, encoding="utf-8") as fh:
        region_sheets = json.load(fh)["regions"]

    staged_by_region = {}
    for wp in sorted(glob.glob(os.path.join(WEBP_DIR, "*.webp"))):
        stem = os.path.splitext(os.path.basename(wp))[0]
        if not stem.isdigit():
            continue
        pid = int(stem)
        dos = dossiers.get(pid)
        if not dos:
            continue
        rid = int(dos["region"])
        staged_by_region.setdefault(rid, []).append((pid, dos, wp))

    if not staged_by_region:
        print("No staged WebPs matched dossiers; skipping QA sheets.")
        return

    os.makedirs(QA_SHEETS_DIR, exist_ok=True)
    f_hdr = _load_font(16, bold=True)
    f_title = _load_font(13, bold=True)
    f_sub = _load_font(11, bold=False)

    per_sheet_new = 15  # 1 anchor + up to 15 new = 16 panels (4x4 grid)
    cols = 4
    total_sheets = 0

    for rid in sorted(staged_by_region):
        items = sorted(staged_by_region[rid], key=lambda x: x[0])
        rs = region_sheets.get(str(rid), {})
        reg_name = rs.get("region_name", f"Region {rid:02d}")
        anchor_ids = rs.get("anchor_painted_ids") or []
        anchor_card = None
        for aid in anchor_ids:
            ap = os.path.join(GAME_PLACES_DIR, f"{aid}.webp")
            if os.path.exists(ap):
                ados = dossiers.get(int(aid), {})
                anchor_card = {
                    "is_anchor": True,
                    "img_path": ap,
                    "line1": f"ANCHOR #{aid}: {ados.get('name', '?')}",
                    "line2": f"R{rid:02d} | {os.path.getsize(ap)/1024:.1f} KB (existing)",
                }
                break

        chunks = [items[i : i + per_sheet_new] for i in range(0, len(items), per_sheet_new)]
        for s_idx, chunk in enumerate(chunks, start=1):
            cards = ([anchor_card] if anchor_card else []) + [
                {
                    "is_anchor": False,
                    "img_path": wp,
                    "line1": f"#{pid}: {dos.get('name', '?')} [{dos.get('kind', '?')}]",
                    "line2": f"R{rid:02d} | {os.path.getsize(wp)/1024:.1f} KB",
                }
                for pid, dos, wp in chunk
            ]
            rows = math.ceil(len(cards) / cols)
            sheet_w = PAD + cols * (TILE_W + PAD)
            sheet_h = PAD + HDR_H + rows * (TILE_H + CAP_H + PAD)
            canvas = Image.new("RGB", (sheet_w, sheet_h), BG)
            draw = ImageDraw.Draw(canvas)

            draw.rectangle([PAD, PAD, sheet_w - PAD, PAD + HDR_H - 6], fill=(34, 38, 46))
            draw.text(
                (PAD + 12, PAD + 8),
                f"R{rid:02d}: {reg_name} — Sheet {s_idx}/{len(chunks)} ({len(chunk)} painted)",
                fill=TEXT_GOLD,
                font=f_hdr,
            )

            for idx, card in enumerate(cards):
                r = idx // cols
                c = idx % cols
                x0 = PAD + c * (TILE_W + PAD)
                y0 = PAD + HDR_H + r * (TILE_H + CAP_H + PAD)
                with Image.open(card["img_path"]) as im:
                    thumb = im.convert("RGB").resize((TILE_W, TILE_H), Image.LANCZOS)
                canvas.paste(thumb, (x0, y0))
                border = ANCHOR_BORDER if card["is_anchor"] else TILE_BORDER
                cap_bg = ANCHOR_CAP_BG if card["is_anchor"] else CAP_BG
                draw.rectangle([x0, y0 + TILE_H, x0 + TILE_W, y0 + TILE_H + CAP_H], fill=cap_bg)
                draw.rectangle([x0, y0, x0 + TILE_W, y0 + TILE_H + CAP_H], outline=border, width=2 if card["is_anchor"] else 1)
                draw.text((x0 + 8, y0 + TILE_H + 5), card["line1"][:54], fill=TEXT_GOLD if card["is_anchor"] else TEXT_MAIN, font=f_title)
                draw.text((x0 + 8, y0 + TILE_H + 23), card["line2"][:62], fill=TEXT_SUB, font=f_sub)

            out_png = os.path.join(QA_SHEETS_DIR, f"r{rid:02d}_sheet_{s_idx:02d}.png")
            canvas.save(out_png, "PNG", optimize=True)
            total_sheets += 1

    print(f"Built {total_sheets} per-region QA contact sheet(s) in {QA_SHEETS_DIR}")


def cmd_collect(args):
    state, state_path = _load_state(args.batch_dir)
    batches = state.get("batches", {})
    if not batches:
        sys.exit(f"No batches found in {state_path}.")

    api_key = prp.get_openai_api_key()
    succeeded = []
    failed = []
    qa_warnings = []
    total_bytes = 0

    for shard_name in sorted(batches):
        rec = batches[shard_name]
        if rec.get("status") != "completed":
            print(f"[skip] {shard_name} status={rec.get('status')} (run 'status' first if finished)")
            continue
        out_id = rec.get("output_file_id")
        if not out_id:
            print(f"[skip] {shard_name} has no output_file_id")
            continue
        if rec.get("collected"):
            print(f"[skip] {shard_name} already collected")
            continue

        out_jsonl = os.path.join(args.batch_dir, f"out_{shard_name}")
        print(f"Downloading {shard_name} output ({out_id}) -> {out_jsonl}...", flush=True)
        _download_file(out_id, out_jsonl, api_key)

        if rec.get("error_file_id"):
            err_jsonl = os.path.join(args.batch_dir, f"err_{shard_name}")
            _download_file(rec["error_file_id"], err_jsonl, api_key)

        os.makedirs(RAW_DIR, exist_ok=True)
        os.makedirs(WEBP_DIR, exist_ok=True)

        with open(out_jsonl, encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                row = json.loads(line)
                cid = row.get("custom_id", "")
                m = re.match(r"^place_(\d+)$", cid)
                pid = int(m.group(1)) if m else cid
                resp = row.get("response") or {}
                if row.get("error") or resp.get("status_code") != 200:
                    failed.append({"id": pid, "custom_id": cid, "error": row.get("error") or resp.get("body")})
                    continue

                data_list = (resp.get("body") or {}).get("data") or []
                if not data_list or "b64_json" not in data_list[0]:
                    failed.append({"id": pid, "custom_id": cid, "error": "missing data[0].b64_json"})
                    continue

                raw_path = os.path.join(RAW_DIR, f"{pid}.png")
                webp_path = os.path.join(WEBP_DIR, f"{pid}.webp")
                with open(raw_path, "wb") as rfh:
                    rfh.write(base64.b64decode(data_list[0]["b64_json"]))

                byte_sz = prp.crop_and_encode_webp(raw_path, webp_path)
                total_bytes += byte_sz
                warns = _qa_check_webp(webp_path)
                if warns:
                    qa_warnings.append({"id": pid, "warnings": warns})
                succeeded.append({"id": pid, "webp_kb": round(byte_sz / 1024.0, 1)})

        rec["collected"] = True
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
        _build_qa_sheets(args.dossiers, args.sheets)


def cmd_install(args):
    if not os.path.isdir(WEBP_DIR):
        sys.exit(f"ERROR: Staged WebP directory not found: {WEBP_DIR}")
    os.makedirs(GAME_PLACES_DIR, exist_ok=True)

    staged = []
    for wp in glob.glob(os.path.join(WEBP_DIR, "*.webp")):
        stem = os.path.splitext(os.path.basename(wp))[0]
        if stem.isdigit():
            staged.append((int(stem), wp))
    staged.sort(key=lambda x: x[0])

    copied = 0
    skipped = 0
    for pid, src in staged:
        if not _is_valid_webp(src):
            sys.exit(f"ERROR: Staged WebP invalid or wrong dimensions (!= {prp.TARGET_W}x{prp.TARGET_H}): {src}")
        dst = os.path.join(GAME_PLACES_DIR, f"{pid}.webp")
        if os.path.exists(dst) and not args.overwrite:
            skipped += 1
            continue
        shutil.copy2(src, dst)
        copied += 1

    all_installed = glob.glob(os.path.join(GAME_PLACES_DIR, "*.webp"))
    total_bytes = sum(os.path.getsize(p) for p in all_installed)
    print(
        f"INSTALL COMPLETE: copied {copied}, skipped existing {skipped} (overwrite={args.overwrite})\n"
        f"assets/art/places/ total: {len(all_installed):,} / {TOTAL_WORLD_PLACES:,} banners ({total_bytes / 1e6:.2f} MB)"
    )


def build_parser():
    ap = argparse.ArgumentParser(
        description="50%-off OpenAI Batch API Place Painting Pipeline (gpt-image-2.6-sunburst low, 1536x864 WebP q=84)."
    )
    sub = ap.add_subparsers(dest="command", required=True)

    p_prep = sub.add_parser("prepare", help="Validate prompts, skip existing 1536x864 WebPs, and write Batch JSONL shards.")
    p_prep.add_argument("--prompts-dir", default=DEFAULT_PROMPTS_DIR, help="Directory with r01.json..r20.json")
    p_prep.add_argument("--pilot", default=DEFAULT_PILOT, help="Optional pilot prompts JSON to merge/dedupe")
    p_prep.add_argument("--shard-size", type=int, default=250, help="Max requests per JSONL shard (default 250)")
    p_prep.add_argument("--dossiers", default=DEFAULT_DOSSIERS, help="Path to dossiers.json")
    p_prep.add_argument("--sheets", default=DEFAULT_SHEETS, help="Path to regional_style_sheets.json")
    p_prep.add_argument("--out-dir", default=BATCH_DIR, help="Output directory for shard_XX.jsonl")
    p_prep.add_argument("--include-existing", action="store_true", help="Do not skip places with existing 1536x864 WebPs")
    p_prep.add_argument("--dry-run", action="store_true", help="Validate and report counts/cost without writing shard files")
    p_prep.set_defaults(func=cmd_prepare)

    p_sub = sub.add_parser("submit", help="Upload prepared JSONL shards and create OpenAI Batch jobs.")
    p_sub.add_argument("--confirm-spend", action="store_true", help="Required flag to authorize real API spend")
    p_sub.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing shard_XX.jsonl and batch_state.json")
    p_sub.set_defaults(func=cmd_submit)

    p_stat = sub.add_parser("status", help="Poll OpenAI Batch API for all submitted shards.")
    p_stat.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing batch_state.json")
    p_stat.set_defaults(func=cmd_status)

    p_col = sub.add_parser("collect", help="Download completed batch outputs, crop/encode 1536x864 WebP q=84, and run QA.")
    p_col.add_argument("--batch-dir", default=BATCH_DIR, help="Directory containing batch_state.json")
    p_col.add_argument("--build-sheets", action="store_true", help="Generate per-region QA contact sheets in qa_sheets/")
    p_col.add_argument("--dossiers", default=DEFAULT_DOSSIERS, help="Path to dossiers.json")
    p_col.add_argument("--sheets", default=DEFAULT_SHEETS, help="Path to regional_style_sheets.json")
    p_col.set_defaults(func=cmd_collect)

    p_inst = sub.add_parser("install", help="Copy verified 1536x864 WebPs from build/place-art-pipeline/webp/ to assets/art/places/.")
    p_inst.add_argument("--overwrite", action="store_true", help="Allow overwriting existing banners in assets/art/places/")
    p_inst.set_defaults(func=cmd_install)

    return ap


def main():
    ap = build_parser()
    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
