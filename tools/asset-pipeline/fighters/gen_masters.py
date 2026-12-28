"""Codex image_gen & vision point-reading runner with a strict MAX_PAINTS budget cap.

Usage:
    python -I tools/asset-pipeline/fighters/gen_masters.py status
    python -I tools/asset-pipeline/fighters/gen_masters.py paint [key ...]
    python -I tools/asset-pipeline/fighters/gen_masters.py repaint <key> --note "fix ..."
    python -I tools/asset-pipeline/fighters/gen_masters.py points [key ...]
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import master_roster as R  # noqa: E402

MAX_PAINTS = 24
CODEX_IMAGES_DIR = Path.home() / ".codex" / "generated_images"
BUDGET_FILE = R.BUILD_DIR / "budget.json"
_BUDGET_LOCK = threading.Lock()

POINTS_PROMPT = """Look at the attached picture of one full-body game character ({w} x {h} pixels, origin top-left). Do not use any tools. Reply with ONLY one JSON object, all numbers in picture pixels:
{{"head":[x,y,radius], "neck":[x,y], "chest":[x,y], "waist":[x,y],
"foot_back":[x,y], "foot_front":[x,y] (soles, where each foot touches the floor),
"hand_front":[x,y] (the forward casting or weapon-holding hand furthest toward the right),
"shoulder_front":[x,y], "elbow_front":[x,y],
"weapon":null or [[x,y],[x,y]] (held weapon/flute/whisk/talisman from grip/butt end to striking/outer tip; null if bare-handed or holding nothing forward)}}"""


def _load_budget() -> dict:
    R.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    if BUDGET_FILE.exists():
        return json.loads(BUDGET_FILE.read_text(encoding="utf-8"))
    return {
        "max_paints": MAX_PAINTS,
        "paints_used": 0,
        "point_reads_used": 0,
        "history": [],
    }


def _save_budget(data: dict) -> None:
    BUDGET_FILE.write_text(json.dumps(data, indent=2), encoding="utf-8")


def _reserve_paint_slot(key: str, tag: str) -> int:
    """Atomically reserve one paint slot; raises RuntimeError if MAX_PAINTS reached."""
    with _BUDGET_LOCK:
        b = _load_budget()
        if b["paints_used"] >= MAX_PAINTS:
            raise RuntimeError(
                f"HARD BUDGET CAP REACHED: {b['paints_used']}/{MAX_PAINTS} paints used. "
                f"Refusing to paint {key} ({tag})."
            )
        b["paints_used"] += 1
        slot_num = b["paints_used"]
        b["history"].append(
            {
                "kind": "paint",
                "slot": slot_num,
                "key": key,
                "tag": tag,
                "ts": datetime.now(timezone.utc).isoformat(),
            }
        )
        _save_budget(b)
        return slot_num


def _record_point_read(key: str) -> int:
    with _BUDGET_LOCK:
        b = _load_budget()
        b["point_reads_used"] += 1
        num = b["point_reads_used"]
        b["history"].append(
            {
                "kind": "points",
                "slot": num,
                "key": key,
                "ts": datetime.now(timezone.utc).isoformat(),
            }
        )
        _save_budget(b)
        return num


def run_codex(prompt: str, images: list[Path], log_path: Path) -> tuple[int, str, str, dict | None, float]:
    t0 = time.time()
    R.BUILD_DIR.mkdir(parents=True, exist_ok=True)
    cmd = [
        "codex",
        "exec",
        "--json",
        "--skip-git-repo-check",
        "--ignore-rules",
        "-s",
        "read-only",
        "-C",
        str(R.BUILD_DIR),
    ]
    for img in images:
        cmd.extend(["-i", str(img)])
    cmd.append("-")
    proc = subprocess.run(
        cmd,
        input=prompt,
        capture_output=True,
        text=True,
        encoding="utf-8",
        timeout=560,
    )
    log_path.write_text(proc.stdout + "\n--stderr--\n" + proc.stderr, encoding="utf-8")
    events = []
    for line in proc.stdout.splitlines():
        if line.startswith("{"):
            try:
                events.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    thread_id = next((e["thread_id"] for e in events if e.get("type") == "thread.started"), "")
    messages = [
        e["item"]["text"]
        for e in events
        if e.get("type") == "item.completed" and e.get("item", {}).get("type") == "agent_message"
    ]
    usage = next((e.get("usage") for e in reversed(events) if e.get("type") == "turn.completed"), None)
    return proc.returncode, thread_id, messages[-1] if messages else "", usage, time.time() - t0


def paint_one(key: str, tag: str = "v1", extra_note: str = "", overwrite: bool = False) -> str:
    out_png = R.BUILD_DIR / f"{key}.png"
    if out_png.exists() and not overwrite and tag == "v1":
        return f"{key}: skipped (already exists; use repaint or --overwrite)"

    slot = _reserve_paint_slot(key, tag)
    portrait_webp = R.CAST_PORTRAITS_DIR / f"{key}.webp"
    if not portrait_webp.exists():
        raise FileNotFoundError(f"Portrait missing: {portrait_webp}")

    # Convert portrait webp -> temp png for Codex -i compatibility
    with tempfile.NamedTemporaryFile(suffix=f"-{key}-ref.png", delete=False) as tf:
        ref_png = Path(tf.name)
    Image.open(portrait_webp).convert("RGB").save(ref_png)

    prompt = R.build_paint_prompt(key, style="painted", extra_note=extra_note)
    (R.BUILD_DIR / f"{key}-{tag}.prompt.txt").write_text(prompt, encoding="utf-8")

    try:
        rc, thread_id, _, usage, secs = run_codex(
            prompt,
            [ref_png, R.SCALE_REF_IMAGE],
            R.BUILD_DIR / f"{key}-{tag}.log",
        )
    finally:
        if ref_png.exists():
            ref_png.unlink()

    got = (
        sorted((CODEX_IMAGES_DIR / thread_id).glob("*.png"), key=lambda p: p.stat().st_mtime)
        if thread_id and (CODEX_IMAGES_DIR / thread_id).is_dir()
        else []
    )
    if got:
        versioned = R.BUILD_DIR / f"{key}-{tag}.png"
        shutil.copy2(got[-1], versioned)
        shutil.copy2(got[-1], out_png)
        # Invalidate stale points JSON if repainted
        pts_json = R.BUILD_DIR / f"{key}.points.json"
        if pts_json.exists():
            pts_json.unlink()
    return f"[paint {slot}/{MAX_PAINTS}] {key} ({tag}): exit={rc}, images={len(got)}, {secs:.0f}s, usage={usage}"


def read_points_one(key: str, force: bool = False) -> str:
    src_png = R.BUILD_DIR / f"{key}.png"
    pts_json = R.BUILD_DIR / f"{key}.points.json"
    if not src_png.exists():
        return f"{key}: missing {src_png}"
    if pts_json.exists() and not force:
        return f"{key}: points cached"
    slot = _record_point_read(key)
    w, h = Image.open(src_png).size
    rc, _, text, usage, secs = run_codex(
        POINTS_PROMPT.format(w=w, h=h),
        [src_png],
        R.BUILD_DIR / f"{key}.points.log",
    )
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        return f"[points #{slot}] {key}: FAILED to parse JSON (exit={rc}, {secs:.0f}s)"
    parsed = json.loads(m.group(0))
    pts_json.write_text(json.dumps(parsed, indent=2), encoding="utf-8")
    return f"[points #{slot}] {key}: ok ({w}x{h}), {secs:.0f}s, usage={usage}"


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate master fighters and read rig points via Codex.")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("status", help="Show current paint budget and generated files.")

    p_paint = sub.add_parser("paint", help="Paint Wave 1 masters in parallel.")
    p_paint.add_argument("keys", nargs="*", help="Optional subset of master keys.")
    p_paint.add_argument("--workers", type=int, default=5)
    p_paint.add_argument("--overwrite", action="store_true")

    p_rep = sub.add_parser("repaint", help="Repaint one or more masters with refined notes.")
    p_rep.add_argument("keys", nargs="+", help="Master keys to repaint.")
    p_rep.add_argument("--tag", default="v2")
    p_rep.add_argument("--note", default="")
    p_rep.add_argument("--workers", type=int, default=4)

    p_pts = sub.add_parser("points", help="Read vision rig points JSON for generated PNGs.")
    p_pts.add_argument("keys", nargs="*", help="Optional subset of master keys.")
    p_pts.add_argument("--workers", type=int, default=5)
    p_pts.add_argument("--force", action="store_true")

    args = parser.parse_args()
    all_keys = [m["key"] for m in R.MASTER_FIGHTERS]

    if args.cmd == "status":
        b = _load_budget()
        print(f"Budget: {b['paints_used']} / {b['max_paints']} paints used | {b['point_reads_used']} point reads")
        for k in all_keys:
            png = (R.BUILD_DIR / f"{k}.png").exists()
            pts = (R.BUILD_DIR / f"{k}.points.json").exists()
            print(f"  {k:20} | png={png!s:5} | points={pts!s:5} | {R.MASTER_BY_KEY[k]['archetype']}")
        return

    if args.cmd == "paint":
        keys = args.keys or all_keys
        with ThreadPoolExecutor(max_workers=min(args.workers, len(keys))) as ex:
            futs = [ex.submit(paint_one, k, "v1", "", args.overwrite) for k in keys]
            for f in futs:
                print(f.result(), flush=True)
        return

    if args.cmd == "repaint":
        keys = args.keys
        with ThreadPoolExecutor(max_workers=min(args.workers, len(keys))) as ex:
            futs = [ex.submit(paint_one, k, args.tag, args.note, True) for k in keys]
            for f in futs:
                print(f.result(), flush=True)
        return

    if args.cmd == "points":
        keys = args.keys or all_keys
        with ThreadPoolExecutor(max_workers=min(args.workers, len(keys))) as ex:
            futs = [ex.submit(read_points_one, k, args.force) for k in keys]
            for f in futs:
                print(f.result(), flush=True)
        return


if __name__ == "__main__":
    main()
