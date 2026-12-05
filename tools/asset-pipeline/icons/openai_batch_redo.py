"""OpenAI Batch API full redo runner across all 8 icon categories (gpt-image-2 low).

Replaces all 848 earlier Google-generated icons plus the remaining item
`pvd-cinder-knuckle-ring` (849 total) using each category's original OpenAI
style templates and exact game asset output specs.

Usage (worktree root):
  python -I tools/asset-pipeline/icons/openai_batch_redo.py prepare --redo-dir <scratch>/openai_redo
  python -I tools/asset-pipeline/icons/openai_batch_redo.py submit  --redo-dir <scratch>/openai_redo
  python -I tools/asset-pipeline/icons/openai_batch_redo.py status  --redo-dir <scratch>/openai_redo
  python -I tools/asset-pipeline/icons/openai_batch_redo.py collect --redo-dir <scratch>/openai_redo
  python -I tools/asset-pipeline/icons/openai_batch_redo.py install --redo-dir <scratch>/openai_redo
"""
from __future__ import annotations

import argparse
import base64
from datetime import datetime
import gzip
import json
import os
from pathlib import Path
import subprocess
import sys
import urllib.error
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GOOGLE_SUB = ROOT / "tools" / "asset-pipeline" / "google_sub"
DEFAULT_GODOT = r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe"

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(GOOGLE_SUB))

from openai_batch_icons import (  # type: ignore  # noqa: E402
    ART_STYLE,
    ITEM_STYLE,
    RARITY_GLOW,
    TERMINAL_BATCH_STATES,
    _api_json,
    _download_stream,
    _lower_lead,
    _resolve_api_key,
    _upload_batch_file,
)
from manifest_missing import HUE_MAP, english_title  # type: ignore  # noqa: E402
from process_wave import flip_icon_mipmaps  # type: ignore  # noqa: E402
from subjects import TIER_BIND  # type: ignore  # noqa: E402

CHIP_STYLE = (
    "Small square status-effect icon for a game HUD, painted in a semi-realistic glowing concept-art manner, "
    "Chinese xianxia cultivation theme. One single bold emblem, centred, filling about two thirds of the square, "
    "with a thick simple silhouette that still reads at 24 pixels. The emblem is made of luminous {hue_name} "
    "light ({hex}) with a white-hot core and crisp edges, softly blooming, with a little painterly texture; the "
    "background is a deep, almost black {hue_name}-tinted vignette with a faint glow behind the emblem and dark "
    "space all round the edge. Minimal detail, no scene, no extra objects, no motion clutter. No text, no "
    "letters, no numbers, no border, no frame, no ring, no UI, no watermark."
)

TRAIT_STYLE = (
    "A single round medallion icon for a historical grand-strategy game set in an original Chinese cultivation (xianxia) "
    "world, seen flat and straight-on, filling the square, on a plain pure black background. The medallion has %s and a "
    "smooth enamel field in %s; in its centre one bold, simple, instantly readable symbol: %s. Painted in a refined "
    "semi-realistic style with crisp edges and strong contrast so it reads at 32 pixels: one clear silhouette, few small "
    "details, gentle light from the upper left. No text, no letters, no characters, no numbers, no border outside the "
    "medallion, no watermark."
)

UI_STYLE = (
    "A single round medallion icon for a historical grand-strategy game set in an original Chinese cultivation (xianxia) "
    "world, seen flat and straight-on, filling the square, on a plain pure black background. The medallion has a polished "
    "brass rim with a fine key-fret engraving and a smooth deep ink-blue enamel field; in its centre one bold, simple, "
    "instantly readable symbol: %s. Refined semi-realistic painting, crisp edges, strong contrast so it reads at 32 pixels, "
    "one clear silhouette, gentle light from the upper left. No text, no letters, no characters, no numbers, no watermark."
)

SECT_STYLE = (
    "Paint a single small map symbol for a grand-strategy game set in an ancient East Asian cultivation (xianxia) world, "
    "centred with clear pure chroma-green (#00FF00) margin all around (symbol filling about 70% of the canvas), "
    "on a flat solid pure chroma green (#00FF00) background. "
    "Style: a clean game map marker — a bold simplified architectural silhouette in warm off-white with a dark brown outline, "
    "flat with one light shade (strictly warm ivory/cream and dark brown ONLY — NO green, no blue sky, no painted scenery or ground patch), "
    "maximum readability at tiny sizes (about 40 pixels), like a modern strategy game's settlement icon. "
    "Architectural subject to distil into one compact landmark silhouette: {subject}. "
    "No drop shadow on the green background, no frame, no text, no letters, no characters, no seals, no banners with writing or numbers anywhere."
)

JOB_NAMES = (
    "redo_arts_p1",
    "redo_arts_p2",
    "redo_named_158",
    "redo_tech_p1",
    "redo_tech_p2",
    "redo_misc_190",
    "redo_sects_63",
)

MASTER_SUBDIR = {
    "arts": HERE / "ai" / "openai" / "art",
    "named_items": HERE / "ai" / "openai" / "items",
    "techniques": HERE / "ai" / "openai" / "tech",
    "effects": HERE / "ai" / "openai" / "effects",
    "buffs_debuffs": HERE / "ai" / "openai" / "buffs_debuffs",
    "traits": HERE / "ai" / "openai" / "traits",
    "ui": HERE / "ai" / "openai" / "ui",
    "sects": ROOT / "tools" / "asset-pipeline" / "map" / "symbols" / "ai" / "openai",
}


def _batch_line(custom_id: str, prompt: str, background: str = "opaque") -> str:
    row = {
        "custom_id": custom_id,
        "method": "POST",
        "url": "/v1/images/generations",
        "body": {
            "model": "gpt-image-2",
            "prompt": prompt,
            "size": "1024x1024",
            "quality": "low",
            "n": 1,
            "output_format": "png",
            "background": background,
        },
    }
    return json.dumps(row, ensure_ascii=False)


def _master_path(cat: str, item: dict[str, Any]) -> Path:
    d = MASTER_SUBDIR[cat]
    iid = str(item["id"])
    if cat == "arts":
        return d / f"{iid}_0.png"
    if cat == "named_items":
        return d / f"named_{iid}.png"
    if cat == "techniques":
        return d / f"tech_{iid.replace('-', '_').lower()}.png"
    if cat == "effects":
        stem = Path(str(item["target"])).stem
        return d / f"{stem}.png"
    if cat == "traits":
        return d / f"{item['group']}_{iid}.png"
    return d / f"{iid}.png"


def _build_prompt(cat: str, item: dict[str, Any], briefs: dict[str, Any]) -> str:
    iid = str(item["id"])
    if cat == "arts":
        hk = str(item.get("hue_key", "phys"))
        hn, hx = HUE_MAP.get(hk, HUE_MAP["phys"])
        title = english_title(str(item.get("name", iid)))
        subj = _lower_lead(str(briefs["arts"][iid]).strip().rstrip("."))
        return f"{title}: {subj}. " + ART_STYLE.format(hue_name=hn, hex=hx)

    if cat == "named_items":
        cb = briefs["named_items"][iid]
        title = str(cb.get("title_override") or english_title(str(item.get("name", iid))))
        rarity = max(1, min(6, int(item.get("rarity", 3))))
        subj = _lower_lead(str(cb["subject"]).strip().rstrip("."))
        pose = _lower_lead(str(cb["pose_and_angle"]).strip().rstrip("., "))
        return ITEM_STYLE.format(
            title=title,
            subject=subj,
            pose_and_angle=pose,
            rarity_glow=RARITY_GLOW[rarity],
        )

    if cat == "techniques":
        hk = str(item.get("hue_key", "none"))
        hn, hx = HUE_MAP.get(hk, HUE_MAP["none"])
        title = english_title(str(item.get("name", iid)))
        subj = _lower_lead(str(briefs["techniques"][iid]).strip().rstrip("."))
        kind = str(item.get("tech_kind", "main"))
        tier = int(item.get("tier", 0))
        if kind == "body":
            what = f"{title}, a body-refining art: {subj}"
        else:
            bind = TIER_BIND.get(tier, "celestial gold-and-jade covers")
            what = f"{title}: a closed cultivation scripture book with {bind}, seen at a slight angle, {subj}"
        return f"{what}. " + ART_STYLE.format(hue_name=hn, hex=hx)

    if cat == "effects":
        hn = str(item.get("hue_name") or HUE_MAP["phys"][0])
        hx = str(item.get("hue_hex") or HUE_MAP["phys"][1])
        subj = _lower_lead(str(briefs["effects"][iid]).strip().rstrip("."))
        return f"{item['name']}: {subj}. " + ART_STYLE.format(hue_name=hn, hex=hx)

    if cat == "buffs_debuffs":
        hk = str(item.get("hue_key", "metal"))
        hn, hx = HUE_MAP.get(hk, HUE_MAP["metal"])
        subj = str(item["subject"]).strip().rstrip(".")
        return f"{subj}. " + CHIP_STYLE.format(hue_name=hn, hex=hx)

    if cat == "traits":
        return TRAIT_STYLE % (item["rim"], item["field"], item["subject"])

    if cat == "ui":
        return UI_STYLE % (item["subject"],)

    if cat == "sects":
        subj = str(item["subject"]).strip().rstrip(".")
        return SECT_STYLE.format(subject=subj)

    raise ValueError(f"Unsupported category: {cat}")


def cmd_prepare(redo_dir: Path) -> int:
    """Emit the 7 balanced JSONL batch files and prompts_index.json under <redo-dir>/batch/."""
    batch_dir = redo_dir / "batch"
    batch_dir.mkdir(parents=True, exist_ok=True)
    targets = json.loads((redo_dir / "targets.json").read_text(encoding="utf-8"))
    briefs = json.loads((redo_dir / "merged_briefs.json").read_text(encoding="utf-8"))

    prompts_index: dict[str, dict[str, Any]] = {}
    per_cat_lines: dict[str, list[str]] = {c: [] for c in targets}

    for cat, items in targets.items():
        bg = "opaque"
        for it in items:
            iid = str(it["id"])
            cid = f"{cat}::{iid}"
            prompt = _build_prompt(cat, it, briefs)
            per_cat_lines[cat].append(_batch_line(cid, prompt, background=bg))
            prompts_index[cid] = {
                **it,
                "category": cat,
                "custom_id": cid,
                "prompt": prompt,
                "master_path": str(_master_path(cat, it)),
            }

    arts_mid = (len(per_cat_lines["arts"]) + 1) // 2
    tech_mid = (len(per_cat_lines["techniques"]) + 1) // 2
    misc_lines = (
        per_cat_lines["effects"]
        + per_cat_lines["buffs_debuffs"]
        + per_cat_lines["traits"]
        + per_cat_lines["ui"]
    )
    jobs = [
        ("redo_arts_p1", per_cat_lines["arts"][:arts_mid]),
        ("redo_arts_p2", per_cat_lines["arts"][arts_mid:]),
        ("redo_named_158", per_cat_lines["named_items"]),
        ("redo_tech_p1", per_cat_lines["techniques"][:tech_mid]),
        ("redo_tech_p2", per_cat_lines["techniques"][tech_mid:]),
        ("redo_misc_190", misc_lines),
        ("redo_sects_63", per_cat_lines["sects"]),
    ]

    for jname, lines in jobs:
        (batch_dir / f"{jname}.jsonl").write_text("\n".join(lines) + "\n", encoding="utf-8")

    (batch_dir / "prompts_index.json").write_text(
        json.dumps(prompts_index, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    counts_str = " + ".join(f"{j}={len(l)}" for j, l in jobs)
    total = sum(len(l) for _, l in jobs)
    print(f"Prepared {counts_str} (total={total}) in {batch_dir}")
    assert total == 849, f"Expected 849 requests, got {total}"
    print("\n--- Sample Rendered Prompts (1 per category) ---")
    for cat in ("arts", "named_items", "techniques", "effects", "buffs_debuffs", "traits", "ui", "sects"):
        sample_it = targets[cat][0]
        cid = f"{cat}::{sample_it['id']}"
        print(f"[{cid}] {prompts_index[cid]['prompt']}\n")
    return 0


def cmd_submit(redo_dir: Path) -> int:
    """Upload the 7 JSONL files and create OpenAI Batch API jobs."""
    api_key = _resolve_api_key()
    batch_dir = redo_dir / "batch"
    state_path = batch_dir / "batch_state.json"
    state: dict[str, Any] = json.loads(state_path.read_text(encoding="utf-8")) if state_path.exists() else {"jobs": {}}
    jobs_state: dict[str, Any] = state.setdefault("jobs", {})

    for job_name in JOB_NAMES:
        jsonl_path = batch_dir / f"{job_name}.jsonl"
        if not jsonl_path.exists():
            raise FileNotFoundError(f"Run prepare first; missing {jsonl_path}")
        existing = jobs_state.get(job_name)
        if isinstance(existing, dict) and existing.get("batch_id"):
            print(f"[skip] {job_name} already submitted (batch_id={existing['batch_id']})")
            continue
        try:
            up = _upload_batch_file(jsonl_path, api_key)
            file_id = str(up["id"])
            created = _api_json(
                "https://api.openai.com/v1/batches",
                api_key,
                method="POST",
                body={
                    "input_file_id": file_id,
                    "endpoint": "/v1/images/generations",
                    "completion_window": "24h",
                    "metadata": {"job": job_name, "source": "my-game-redo-849"},
                },
            )
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", "replace")[:800]
            print(f"SUBMIT FAILED on {job_name}: HTTP {exc.code} {err_body}", file=sys.stderr)
            return 1
        except Exception as exc:
            print(f"SUBMIT FAILED on {job_name}: {exc}", file=sys.stderr)
            return 1

        jobs_state[job_name] = {
            "input_file_id": file_id,
            "batch_id": created["id"],
            "status": created.get("status"),
            "request_counts": created.get("request_counts"),
        }
        state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
        print(f"[submitted] {job_name} -> batch_id={created['id']} status={created.get('status')} counts={created.get('request_counts')}")
    return 0


def cmd_status(redo_dir: Path) -> int:
    """Check status of submitted OpenAI Batch jobs. Returns 0 when all terminal, 10 while running."""
    api_key = _resolve_api_key()
    state_path = redo_dir / "batch" / "batch_state.json"
    state = json.loads(state_path.read_text(encoding="utf-8"))
    all_terminal = True
    for job_name, info in state.get("jobs", {}).items():
        bid = info["batch_id"]
        res = _api_json(f"https://api.openai.com/v1/batches/{bid}", api_key)
        st = str(res.get("status", "unknown"))
        info.update({
            "status": st,
            "request_counts": res.get("request_counts"),
            "output_file_id": res.get("output_file_id"),
            "error_file_id": res.get("error_file_id"),
        })
        if st not in TERMINAL_BATCH_STATES:
            all_terminal = False
        print(
            f"{job_name}: batch_id={bid} status={st} counts={res.get('request_counts')} "
            f"out={res.get('output_file_id')} err={res.get('error_file_id')}"
        )
    state_path.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")
    return 0 if all_terminal else 10


def cmd_collect(redo_dir: Path) -> int:
    """Download completed batch outputs, decode 1024x1024 masters, record usage & cost."""
    api_key = _resolve_api_key()
    batch_dir = redo_dir / "batch"
    state = json.loads((batch_dir / "batch_state.json").read_text(encoding="utf-8"))
    prompts_index = json.loads((batch_dir / "prompts_index.json").read_text(encoding="utf-8"))

    for d in MASTER_SUBDIR.values():
        d.mkdir(parents=True, exist_ok=True)

    collected: dict[str, dict[str, Any]] = {}
    ok_counts: dict[str, int] = {}
    fail_list: list[dict[str, Any]] = []
    usage_totals = {"text_in": 0, "image_out": 0, "input_tokens": 0, "output_tokens": 0}

    for job_name, info in state.get("jobs", {}).items():
        out_fid = info.get("output_file_id")
        err_fid = info.get("error_file_id")
        if err_fid:
            err_path = batch_dir / f"{job_name}_errors.jsonl"
            _download_stream(str(err_fid), err_path, api_key)
            print(f"[downloaded errors] {err_path}")
        if not out_fid:
            print(f"[warn] {job_name} has no output_file_id (status={info.get('status')})")
            continue

        out_path = batch_dir / f"{job_name}_output.jsonl"
        nbytes = _download_stream(str(out_fid), out_path, api_key)
        print(f"[downloaded] {job_name} -> {out_path} ({nbytes / (1024 * 1024):.1f} MiB)")

        with open(out_path, encoding="utf-8") as fh:
            for line in fh:
                if not line.strip():
                    continue
                row = json.loads(line)
                cid = str(row.get("custom_id", ""))
                resp = row.get("response") or {}
                if resp.get("status_code") != 200 or row.get("error"):
                    fail_list.append({"custom_id": cid, "status": resp.get("status_code"), "error": row.get("error") or resp.get("body")})
                    continue
                body = resp.get("body") or {}
                data_list = body.get("data") or []
                if not data_list or not data_list[0].get("b64_json"):
                    fail_list.append({"custom_id": cid, "error": "missing data[0].b64_json"})
                    continue

                meta = prompts_index[cid]
                master = Path(meta["master_path"])
                master.parent.mkdir(parents=True, exist_ok=True)
                master.write_bytes(base64.b64decode(data_list[0]["b64_json"]))

                u = body.get("usage") or {}
                in_d = u.get("input_tokens_details") or {}
                out_d = u.get("output_tokens_details") or {}
                usage_totals["input_tokens"] += int(u.get("input_tokens", 0))
                usage_totals["output_tokens"] += int(u.get("output_tokens", 0))
                usage_totals["text_in"] += int(in_d.get("text_tokens", u.get("input_tokens", 0)))
                usage_totals["image_out"] += int(out_d.get("image_tokens", u.get("output_tokens", 0)))

                cat = str(meta["category"])
                ok_counts[cat] = ok_counts.get(cat, 0) + 1
                collected[cid] = {
                    **meta,
                    "master_path": str(master),
                }

    usd_out = usage_totals["image_out"] * 15.0 / 1_000_000
    usd_in = usage_totals["text_in"] * 2.50 / 1_000_000
    total_usd = usd_out + usd_in
    summary = {
        "ok_counts": ok_counts,
        "total_ok": sum(ok_counts.values()),
        "failed_count": len(fail_list),
        "usage_totals": usage_totals,
        "measured_batch_usd": round(total_usd, 4),
        "usd_image_out": round(usd_out, 4),
        "usd_text_in": round(usd_in, 4),
    }
    (batch_dir / "collected_index.json").write_text(json.dumps(collected, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (batch_dir / "usage_summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    if fail_list:
        (batch_dir / "failures.json").write_text(json.dumps(fail_list, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"=== Collect Summary: ok={ok_counts} (total={summary['total_ok']}), failed={len(fail_list)} ===")
    print(f"Tokens: text_in={usage_totals['text_in']:,}, image_out={usage_totals['image_out']:,}")
    print(f"Measured Batch USD cost (50% off): ${total_usd:.4f} (image_out=${usd_out:.4f} + text_in=${usd_in:.4f})")
    return 0


def _circle_alpha_128(master_path: Path, dest_path: Path) -> None:
    """Resize medallion to 128x128 RGBA with 4x supersampled circle mask matching gen_traits.py/gen_ui_icons.py."""
    im = Image.open(master_path).convert("RGBA").resize((128, 128), Image.LANCZOS)
    mask = Image.new("L", (512, 512), 0)
    ImageDraw.Draw(mask).ellipse((10, 10, 502, 502), fill=255)
    im.putalpha(mask.resize((128, 128), Image.LANCZOS))
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    im.save(dest_path)


def _sect_silhouette_128(master_path: Path, dest_path: Path) -> None:
    """Chroma-key (#00FF00), despill, trim, fit into 108x108, bottom-align with soft brown drop shadow (cut_symbols.py)."""
    a = np.asarray(Image.open(master_path).convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    key = g - np.maximum(r, b)
    alpha = np.clip(1.0 - (key - 40.0) / 60.0, 0.0, 1.0)
    a[..., 1] = g - np.maximum(0.0, key) * (alpha < 1.0) * 0.9  # despill green fringe
    rgba = np.dstack([a, alpha * 255.0]).clip(0, 255).astype(np.uint8)
    ys, xs = np.nonzero(rgba[..., 3] > 40)
    if not len(ys):
        ys, xs = np.nonzero(rgba[..., 3] > 20)
    if len(ys):
        sp = Image.fromarray(rgba[int(ys.min()):int(ys.max()) + 1, int(xs.min()):int(xs.max()) + 1])
    else:
        sp = Image.fromarray(rgba)
    side, pad = 128, 10
    f = (side - 2 * pad) / max(1, max(sp.size))
    sp = sp.resize((max(1, round(sp.size[0] * f)), max(1, round(sp.size[1] * f))), Image.LANCZOS)
    arr = np.asarray(sp).astype(np.float32)
    arr[..., 3] = np.where(arr[..., 3] < 40, 0, arr[..., 3])  # drop faint green-shadow remnants
    sp = Image.fromarray(arr.clip(0, 255).astype(np.uint8))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    ox, oy = (side - sp.size[0]) // 2, side - pad - sp.size[1]  # stand on bottom base
    shadow = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sh = Image.new("RGBA", sp.size, (40, 26, 14, 0))
    sh.putalpha(sp.getchannel("A").point(lambda v: int(v * 0.55)))
    shadow.alpha_composite(sh, (ox + 3, oy + 4))
    shadow = shadow.filter(ImageFilter.GaussianBlur(3))
    canvas.alpha_composite(shadow)
    canvas.alpha_composite(sp, (ox, oy))
    dest_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(dest_path)


def _flip_all_icon_mipmaps(wt_root: Path) -> int:
    flipped = flip_icon_mipmaps(wt_root)
    places_dir = wt_root / "assets" / "map" / "symbols" / "places"
    if places_dir.exists():
        for p in sorted(places_dir.rglob("*.png.import")):
            raw = p.read_bytes()
            if b"mipmaps/generate=false" not in raw:
                continue
            eol = b"\r\n" if b"\r\n" in raw else b"\n"
            lines = raw.decode("utf-8").splitlines()
            new_lines = ["mipmaps/generate=true" if l == "mipmaps/generate=false" else l for l in lines]
            trailing = eol if raw.endswith(b"\n") else b""
            p.write_bytes(eol.join(l.encode("utf-8") for l in new_lines) + trailing)
            flipped += 1
    return flipped


def _run(cmd: list[str]) -> None:
    print(f"$ {' '.join(cmd)}", flush=True)
    res = subprocess.run(cmd, cwd=str(ROOT), check=False)
    if res.returncode != 0:
        raise SystemExit(res.returncode)


def cmd_install(redo_dir: Path, godot: str) -> int:
    """Install all collected masters with exact category specs, update prompt_log & Godot import."""
    batch_dir = redo_dir / "batch"
    collected = json.loads((batch_dir / "collected_index.json").read_text(encoding="utf-8"))
    log_path = GOOGLE_SUB / "prompt_log.jsonl.gz"
    now_iso = datetime.now().astimezone().isoformat(timespec="seconds")

    installed_counts: dict[str, int] = {}
    new_log_lines: list[str] = []

    for cid, meta in collected.items():
        cat = str(meta["category"])
        master = Path(meta["master_path"])
        target_rel = str(meta["target"]).replace("\\", "/")
        dest = ROOT / target_rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        installed_paths = [target_rel]

        if cat == "arts":
            im = Image.open(master).convert("RGB")
            im.resize((128, 128), Image.LANCZOS).save(dest)
            t256_rel = str(meta["target_256"]).replace("\\", "/")
            t256 = ROOT / t256_rel
            im.resize((256, 256), Image.LANCZOS).save(t256)
            installed_paths.append(t256_rel)
        elif cat in ("named_items", "techniques"):
            Image.open(master).convert("RGB").resize((128, 128), Image.LANCZOS).save(dest)
        elif cat in ("effects", "buffs_debuffs"):
            Image.open(master).convert("RGB").resize((256, 256), Image.LANCZOS).save(dest)
        elif cat in ("traits", "ui"):
            _circle_alpha_128(master, dest)
        elif cat == "sects":
            _sect_silhouette_128(master, dest)
        else:
            raise ValueError(f"Unsupported category: {cat}")

        installed_counts[cat] = installed_counts.get(cat, 0) + 1
        try:
            raw_rel = os.path.relpath(str(master), str(ROOT)).replace("\\", "/")
        except ValueError:
            raw_rel = str(master).replace("\\", "/")
        rec = {
            "timestamp": now_iso,
            "category": cat,
            "id": str(meta["id"]),
            "mode": "1x1",
            "raw_image_path": raw_rel,
            "installed_paths": repr(installed_paths),
            "prompt_used": meta["prompt"],
            "style_refs": "[]",
            "source_painting": "None",
            "notes": "openai batch gpt-image-2 quality=low",
        }
        new_log_lines.append(json.dumps(rec, ensure_ascii=False))

    with gzip.open(log_path, "at", encoding="utf-8", compresslevel=9) as fh:
        for ln in new_log_lines:
            fh.write(ln + "\n")

    print(f"Installed {sum(installed_counts.values())} assets: {installed_counts}")
    _run([sys.executable, "-I", str(GOOGLE_SUB / "manifest_missing.py"), "--no-collages"])
    _run([sys.executable, "-I", str(GOOGLE_SUB / "make_batches.py")])
    _run([godot, "--headless", "--path", str(ROOT), "--import"])

    flipped = _flip_all_icon_mipmaps(ROOT)
    print(f"Flipped mipmaps/generate=true on {flipped} .png.import file(s)")
    if flipped > 0:
        _run([godot, "--headless", "--path", str(ROOT), "--import"])
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="OpenAI Batch API full 849-icon redo runner.")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("prepare", "submit", "status", "collect", "install"):
        p = sub.add_parser(name)
        p.add_argument("--redo-dir", type=Path, required=True)
        if name == "install":
            p.add_argument("--godot", default=DEFAULT_GODOT)

    args = ap.parse_args()
    if args.cmd == "prepare":
        return cmd_prepare(args.redo_dir)
    if args.cmd == "submit":
        return cmd_submit(args.redo_dir)
    if args.cmd == "status":
        return cmd_status(args.redo_dir)
    if args.cmd == "collect":
        return cmd_collect(args.redo_dir)
    return cmd_install(args.redo_dir, args.godot)


if __name__ == "__main__":
    raise SystemExit(main())
