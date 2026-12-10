"""Generate and visually QC the 15 Dao Do Keystone icons (nodes 9017..9031).

Uses the repo's exact Dao Do OpenAI icon pipeline (gpt-image-2, quality="low", 1024x1024),
resolving OPENAI_API_KEY in-memory via HKCU -> HKLM -> env without ever printing or logging it.

Saves raw 1024x1024 masters to tools/asset-pipeline/icons/ai/openai/dd_keystone/<slug>_<tag>0.png
and logs each generation to tools/asset-pipeline/icons/ai/openai/dd_b3_log.jsonl so picks_dao_do.py,
catalogue_dao_do.py, install_dao_do.py, and game_icons_dao_do.py pick them up automatically.

Usage (from repo root):
  python -I tools/asset-pipeline/icons/gen_daodo_keystones_9017_9031.py --dry-run
  python -I tools/asset-pipeline/icons/gen_daodo_keystones_9017_9031.py --paint --tag b3 --workers 6
  python -I tools/asset-pipeline/icons/gen_daodo_keystones_9017_9031.py --qc-sheet
  python -I tools/asset-pipeline/icons/gen_daodo_keystones_9017_9031.py --paint --tag b3r --ids slug1,slug2
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, HERE)
import gen_ai as G  # noqa: E402
import picks_dao_do as PK  # noqa: E402
import polish_dao_do as POL  # noqa: E402
import subjects_dao_do as D  # noqa: E402

AI_KS_DIR = os.path.join(HERE, "ai", "openai", "dd_keystone")
LOG_PATH = os.path.join(HERE, "ai", "openai", "dd_b3_log.jsonl")
QC_SHEET_PATH = os.path.join(HERE, "qc_daodo_keystones_15.png")

MODEL = "gpt-image-2"
QUALITY = "low"  # HARD CAP: strictly low only, never medium or high
SIZE = "1024x1024"
EST_USD_PER_IMG = 0.01

KEYSTONES_15 = [
    (9017, "iron_covenant"),
    (9018, "ledger_of_coin_and_debt"),
    (9019, "never_drawn_blood"),
    (9020, "petrified_heartwood"),
    (9021, "one_sword_only"),
    (9022, "keeper_of_the_shard"),
    (9023, "unbroken_measure"),
    (9024, "mithridatic_vessel"),
    (9025, "endless_road_steady_pace"),
    (9026, "steeped_to_saturation"),
    (9027, "spiritual_aid_of_the_hundred_birds"),
    (9028, "blood_debt_petrification"),
    (9029, "untaught_root_surge"),
    (9030, "gravity_of_the_mountain"),
    (9031, "unstruck_bronze_unending_ring"),
]

# Matching redo_dao_do_b3.py: crisp circular medallions on #08090C outer black,
# dark charcoal-slate interior for Metal so silver-white pops without whiteout.
KEYSTONE_METAL = (
    "Circular medallion keystone icon for a passive skill tree node, dramatic semi-realistic painted concept art, "
    "Chinese xianxia cultivation theme. The subject is centred and composed to fit cleanly inside a circle, filling "
    "about four fifths of it, with a bold iconic silhouette immediately readable at 48 pixels. Forged in gleaming "
    "luminous silver-white metallic light (#FFFFFF) and pale moonlit steel highlights against a deep dark "
    "charcoal-slate atmospheric interior ground (#151A22), high chiaroscuro contrast so the bright silver-white "
    "subject pops dramatically (never a white background). All surfaces are completely blank and uninscribed. "
    "The area outside the circle is pure flat near-black (#08090C). Dramatic, iconic, emblem-like; crisp rim glow, "
    "painterly texture. No text, no letters, no numbers, no digits, no Chinese characters, no runes, no symbols, "
    "no border, no frame, no ring drawn around it, no UI, no watermark."
)

KEYSTONE_STD = (
    "Circular medallion keystone icon for a passive skill tree node, dramatic semi-realistic painted concept art, "
    "Chinese xianxia cultivation theme. The subject is centred and composed to fit cleanly inside a circle, filling "
    "about four fifths of it, with a bold iconic silhouette immediately readable at 48 pixels. Lit strongly by "
    "luminous {hue_name} light ({hex}) with bright rim highlights and a glowing focal core against deep dark tinted "
    "shadow inside the circle, strong chiaroscuro depth (never murky or blown out); the {hue_name} clearly dominates. "
    "All surfaces are completely blank and uninscribed. The area outside the circle is pure flat near-black (#08090C). "
    "Dramatic, iconic, emblem-like rather than a busy scene; rich painterly texture and soft bloom. No text, no "
    "letters, no numbers, no digits, no Chinese characters, no runes, no symbols, no border, no frame, no ring drawn "
    "around it, no UI, no watermark."
)


def _resolve_api_key() -> str:
    """Resolve OPENAI_API_KEY in memory (Windows HKCU -> HKLM -> process env). Never print or log."""
    try:
        import winreg  # type: ignore

        for hive, subkey in (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        ):
            try:
                with winreg.OpenKey(hive, subkey) as key_handle:
                    val, _ = winreg.QueryValueEx(key_handle, "OPENAI_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                pass
    except ImportError:
        pass
    env_val = os.environ.get("OPENAI_API_KEY", "").strip()
    if env_val:
        return env_val
    raise RuntimeError("OPENAI_API_KEY is not set in Windows registry or environment.")


def visual_only(subject: str) -> str:
    """Strip 'Title (VN): ' prefix so title words never induce text or homonym hallucinations."""
    if ": " in subject:
        return subject.split(": ", 1)[1].strip()
    return subject.strip()


def build_prompt(slug: str, hue: str, subject: str, extra: str = "") -> str:
    desc = visual_only(subject)
    if extra:
        desc = f"{desc}; {extra}"
    hn, hx = G.HUE[hue]
    if hue in ("metal", "sword"):
        style = KEYSTONE_METAL
    else:
        style = KEYSTONE_STD.format(hue_name=hn, hex=hx)
    return f"{desc}. {style}"


def call_openai(prompt: str, api_key: str) -> tuple[bytes, dict]:
    body = {
        "model": MODEL,
        "prompt": prompt,
        "size": SIZE,
        "quality": QUALITY,
        "n": 1,
        "output_format": "png",
        "background": "opaque",
    }
    req = urllib.request.Request(
        "https://api.openai.com/v1/images/generations",
        data=json.dumps(body).encode("utf-8"),
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
    )
    with urllib.request.urlopen(req, timeout=180) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    img_bytes = base64.b64decode(res["data"][0]["b64_json"])
    return img_bytes, res.get("usage", {})


def cmd_paint(slugs: list[str], tag: str, workers: int, overwrite: bool, extra_notes: dict[str, str], dry_run: bool) -> int:
    assert tag in ("b3", "b3r"), f"Unsupported tag: {tag}"
    if tag == "b3r":
        assert len(slugs) <= 3, f"Hard repaint cap exceeded: {len(slugs)} > 3"
    else:
        assert len(slugs) <= 15, f"Hard initial paint cap exceeded: {len(slugs)} > 15"

    jobs = []
    for nid, slug in KEYSTONES_15:
        if slug not in slugs:
            continue
        hue, subj = D.KEYSTONE[slug]
        prompt = build_prompt(slug, hue, subj, extra=extra_notes.get(slug, ""))
        jobs.append((nid, slug, hue, prompt))

    print(f"plan\t{len(jobs)} keystones | model={MODEL} quality={QUALITY} size={SIZE} tag={tag} | est=${len(jobs) * EST_USD_PER_IMG:.2f}")
    if dry_run:
        for nid, slug, hue, prompt in jobs:
            print(f"  {nid} {slug} [{hue}]: {prompt[:160]}...")
        return 0

    api_key = _resolve_api_key()
    os.makedirs(AI_KS_DIR, exist_ok=True)
    lock = threading.Lock()
    stats = {"done": 0, "skipped": 0, "fails": 0, "in_tok": 0, "out_tok": 0}

    def run_one(job: tuple[int, str, str, str]) -> None:
        nid, slug, hue, prompt = job
        out_path = os.path.join(AI_KS_DIR, f"{slug}_{tag}0.png")
        if os.path.exists(out_path) and not overwrite:
            with lock:
                stats["skipped"] += 1
                print(f"skip\t{nid} {slug} ({os.path.basename(out_path)} exists)", flush=True)
            return

        for attempt in range(4):
            try:
                img_bytes, usage = call_openai(prompt, api_key)
                break
            except urllib.error.HTTPError as exc:
                err_body = exc.read()[:300].decode("utf-8", "replace")
                if exc.code == 429 and "quota" not in err_body and "billing" not in err_body and attempt < 3:
                    time.sleep(15 * (attempt + 1))
                    continue
                with lock:
                    stats["fails"] += 1
                    print(f"FAIL\t{nid} {slug}\tHTTP {exc.code} {err_body}", flush=True)
                return
            except Exception as exc:
                if attempt < 2:
                    time.sleep(8)
                    continue
                with lock:
                    stats["fails"] += 1
                    print(f"FAIL\t{nid} {slug}\t{exc}", flush=True)
                return

        with lock:
            with open(out_path, "wb") as fh:
                fh.write(img_bytes)
            rec = {
                "t": time.time(),
                "provider": "openai",
                "model": MODEL,
                "kind": "dd_keystone",
                "id": slug,
                "n": 1,
                "quality": QUALITY,
                "tag": tag,
                "prompt": prompt,
                "usage": usage,
            }
            with open(LOG_PATH, "a", encoding="utf-8") as lf:
                lf.write(json.dumps(rec, ensure_ascii=False) + "\n")
            stats["done"] += 1
            stats["in_tok"] += int(usage.get("input_tokens", 0))
            stats["out_tok"] += int(usage.get("output_tokens", 0))
            print(f"ok\t{nid} {slug} [{hue}] -> {os.path.basename(out_path)} ({stats['done']}/{len(jobs)})", flush=True)

    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
        list(ex.map(run_one, jobs))

    # Standard API pricing estimate for gpt-image-2 low (1024x1024 ~ $0.01/img)
    est_cost = stats["done"] * EST_USD_PER_IMG
    print(
        f"summary\tdone={stats['done']} skipped={stats['skipped']} fails={stats['fails']} "
        f"in_tok={stats['in_tok']} out_tok={stats['out_tok']} est_usd=${est_cost:.2f}"
    )
    return 1 if stats["fails"] else 0


def cmd_qc_sheet() -> int:
    """Build a labeled 5x3 QC contact sheet showing all 15 keystones (polished + framed preview)."""
    import frames_painted as P

    cols, rows = 5, 3
    cell_w, cell_h = 340, 380
    pad = 16
    header_h = 46
    W = pad + cols * (cell_w + pad)
    H = header_h + pad + rows * (cell_h + pad)
    sheet = Image.new("RGB", (W, H), (18, 20, 26))
    dr = ImageDraw.Draw(sheet)

    try:
        font_hdr = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 22)
        font_lbl = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 14)
        font_sub = ImageFont.truetype("C:/Windows/Fonts/arial.ttf", 12)
    except Exception:
        font_hdr = font_lbl = font_sub = ImageFont.load_default()

    dr.text((pad, 12), "Dao Do Keystones 9017..9031 — Visual QC Sheet (5x3, raw medallion + framed preview)", fill=(235, 226, 200), font=font_hdr)

    frame_p = PK.frame_path("keystone")
    missing = []
    for idx, (nid, slug) in enumerate(KEYSTONES_15):
        r, c = divmod(idx, cols)
        x0 = pad + c * (cell_w + pad)
        y0 = header_h + pad + r * (cell_h + pad)
        dr.rectangle([x0, y0, x0 + cell_w, y0 + cell_h], fill=(28, 30, 38), outline=(72, 68, 58), width=1)

        hue, subj = D.KEYSTONE[slug]
        title = subj.split(" (")[0]
        src, tag = PK.pick("dd_keystone", slug)
        if not src or not os.path.exists(src):
            missing.append(slug)
            dr.text((x0 + 20, y0 + 140), f"MISSING: {slug}", fill=(255, 90, 90), font=font_lbl)
        else:
            # Left/main: 240px polished medallion; bottom-right inset: 112px framed preview
            med = POL.polish_image(src, "dd_keystone", hue, px=256)
            med_disp = med.resize((240, 240), Image.LANCZOS)
            sheet.paste(med_disp, (x0 + 12, y0 + 12))

            framed = P.node(med, frame_p, "keystone", 116, None, 1.0)
            sheet.paste(framed, (x0 + cell_w - 122, y0 + 148), framed)

        dr.text((x0 + 12, y0 + 272), f"{nid}  {title}", fill=(242, 234, 212), font=font_lbl)
        dr.text((x0 + 12, y0 + 294), f"slug: {slug}", fill=(175, 185, 200), font=font_sub)
        dr.text((x0 + 12, y0 + 314), f"hue: {hue}   tag: {tag or 'NONE'}", fill=(215, 190, 125), font=font_sub)

    sheet.save(QC_SHEET_PATH, "PNG")
    print(f"qc_sheet\t{os.path.relpath(QC_SHEET_PATH, ROOT)} ({W}x{H}, missing={len(missing)})")
    return 1 if missing else 0


def main() -> int:
    ap = argparse.ArgumentParser(description="Generate & QC Dao Do Keystones 9017..9031.")
    ap.add_argument("--paint", action="store_true", help="Paint keystones via OpenAI gpt-image-2 low.")
    ap.add_argument("--qc-sheet", action="store_true", help="Build 5x3 QC contact sheet.")
    ap.add_argument("--dry-run", action="store_true", help="Print plan and prompt previews without API calls.")
    ap.add_argument("--tag", default="b3", choices=["b3", "b3r"], help="b3 for initial, b3r for QC repaint.")
    ap.add_argument("--ids", default="", help="Optional comma-separated subset of slugs.")
    ap.add_argument("--workers", type=int, default=6, help="Parallel OpenAI workers.")
    ap.add_argument("--overwrite", action="store_true", help="Overwrite existing file for this tag.")
    ap.add_argument("--note", action="append", default=[], help="Extra repaint guidance as slug=text.")
    args = ap.parse_args()

    all_slugs = [s for _, s in KEYSTONES_15]
    if args.ids:
        slugs = [s.strip() for s in args.ids.split(",") if s.strip()]
        for s in slugs:
            assert s in all_slugs, f"Unknown keystone slug: {s}"
    else:
        slugs = all_slugs

    extra_notes: dict[str, str] = {}
    for item in args.note:
        k, v = item.split("=", 1)
        extra_notes[k.strip()] = v.strip()

    if args.dry_run:
        return cmd_paint(slugs, args.tag, args.workers, args.overwrite, extra_notes, dry_run=True)
    rc = 0
    if args.paint:
        rc = cmd_paint(slugs, args.tag, args.workers, args.overwrite, extra_notes, dry_run=False)
        if rc != 0:
            return rc
    if args.qc_sheet:
        rc = cmd_qc_sheet()
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
