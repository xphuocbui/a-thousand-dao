"""OpenAI Batch API icon generator (gpt-image-2, quality="low", 1024x1024).

Uses the repository's original OpenAI art direction:
  - arts: gen_ai.py STYLE + subjects.py-style dark-silhouette-vs-blazing-energy briefs
  - named_items: gen_item_icons.py STYLE + creative pose variety & rarity-calibrated glow

Resolves OPENAI_API_KEY in memory only (Windows HKCU -> HKLM -> process env) and NEVER
logs or prints the key.

Usage (worktree root):
  python -I tools/asset-pipeline/icons/openai_batch_icons.py prepare --out-dir <scratch>/openai_batch
  python -I tools/asset-pipeline/icons/openai_batch_icons.py submit  --batch-dir <scratch>/openai_batch
  python -I tools/asset-pipeline/icons/openai_batch_icons.py status  --batch-dir <scratch>/openai_batch
  python -I tools/asset-pipeline/icons/openai_batch_icons.py collect --batch-dir <scratch>/openai_batch
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import urllib.error
import urllib.request
import uuid
from typing import Any

import base64

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
GOOGLE_SUB = ROOT / "tools" / "asset-pipeline" / "google_sub"
MANIFEST_DIR = GOOGLE_SUB / "manifests"

sys.path.insert(0, str(GOOGLE_SUB))
from manifest_missing import HUE_MAP, english_title  # type: ignore  # noqa: E402

ARTS_SUBJECTS_FILE = HERE / "arts_subjects_batch.json"
NAMED_CREATIVE_FILE = GOOGLE_SUB / "creative_briefs" / "named_items_creative.json"
MASTERS_ART_DIR = HERE / "ai" / "openai" / "art"
MASTERS_ITEM_DIR = HERE / "ai" / "openai" / "items"

ART_STYLE = (
    "Square game ability icon, semi-realistic painted concept art, cinematic spell-effect still, Chinese xianxia "
    "cultivation theme. The whole square is filled with a rich {hue_name} colour field ({hex}), darker toward the "
    "corners; nearly monochrome, one hue family from deep shadow to blazing white. The subject is caught mid-moment; "
    "solid forms are dark or mid-tone silhouettes cut against intense glowing energy, which is the brightest thing "
    "in the image. Strong bloom, sparks and motion streaks, a dynamic composition cropped tight so "
    "the effect fills the frame and runs off its edges. Vivid and luminous, high contrast, readable at 48 pixels. "
    "No text, no letters, no numbers, no border, no frame, no UI, no watermark."
)

RARITY_GLOW = {
    1: "honest worn humble craft with zero magical glow",
    2: "modest low-tier craft with only a faint localized wisp of spiritual energy",
    3: "refined sect-tier craftsmanship with a steady subtle glow of spiritual energy",
    4: "ornate masterwork craftsmanship wreathed in vibrant spiritual energy",
    5: "monumental apex sovereign relic radiating intense luminous spiritual energy",
    6: "transcendent sacred relic glowing with peerless celestial radiance",
}

ITEM_STYLE = (
    "A single inventory item icon for a historical grand-strategy RPG set in an original Chinese cultivation (xianxia) "
    "world: {title}, {subject}. The object alone, centred and filling about 80% of the square, {pose_and_angle}, on a "
    "plain very dark warm-brown background with a soft vignette. Refined semi-realistic painting, crisp edges and strong "
    "contrast so it reads at 48 pixels, gentle light from the upper left, {rarity_glow}. No text, no letters, no "
    "characters, no frame, no border, no watermark."
)

TERMINAL_BATCH_STATES = {"completed", "failed", "expired", "cancelled"}
PROPER_PREFIXES = (
    "Daoist", "Chinese", "Luan", "Han", "Qin", "Tang", "Chu", "Qing", "Lam", "Buddha", "Kinh", "Tuong",
)


def _lower_lead(s: str) -> str:
    s = s.strip()
    if not s:
        return s
    first = s.split()[0].strip(",.:;'\"")
    if first in PROPER_PREFIXES or first.isupper():
        return s
    return s[0].lower() + s[1:]


def _resolve_api_key() -> str:
    """Resolve OPENAI_API_KEY in memory (Windows HKCU -> HKLM -> process env)."""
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


def _load_manifest_items(fname: str) -> list[dict[str, Any]]:
    data = json.loads((MANIFEST_DIR / fname).read_text(encoding="utf-8"))
    return [it for b in data.get("batches", []) for it in b.get("items", [])]


def _api_json(url: str, api_key: str, method: str = "GET", body: dict[str, Any] | None = None, timeout: int = 120) -> dict[str, Any]:
    raw = json.dumps(body).encode("utf-8") if body is not None else None
    headers = {"Authorization": f"Bearer {api_key}"}
    if raw is not None:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=raw, method=method, headers=headers)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _upload_batch_file(jsonl_path: Path, api_key: str, timeout: int = 180) -> dict[str, Any]:
    boundary = f"----CodexBatch{uuid.uuid4().hex}"
    parts = [
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="purpose"\r\n\r\nbatch\r\n'
        ).encode("utf-8"),
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="file"; filename="{jsonl_path.name}"\r\n'
            f"Content-Type: application/jsonl\r\n\r\n"
        ).encode("utf-8"),
        jsonl_path.read_bytes(),
        f"\r\n--{boundary}--\r\n".encode("utf-8"),
    ]
    payload = b"".join(parts)
    req = urllib.request.Request(
        "https://api.openai.com/v1/files",
        data=payload,
        method="POST",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _download_stream(file_id: str, dest: Path, api_key: str, timeout: int = 300) -> int:
    req = urllib.request.Request(
        f"https://api.openai.com/v1/files/{file_id}/content",
        method="GET",
        headers={"Authorization": f"Bearer {api_key}"},
    )
    total = 0
    with urllib.request.urlopen(req, timeout=timeout) as resp, open(dest, "wb") as out_f:
        while True:
            chunk = resp.read(1024 * 1024)
            if not chunk:
                break
            out_f.write(chunk)
            total += len(chunk)
    return total


def _make_batch_line(custom_id: str, prompt: str) -> str:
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
            "background": "opaque",
        },
    }
    return json.dumps(row, ensure_ascii=False)


def cmd_prepare(out_dir: Path) -> int:
    """Build arts_185.jsonl, named_part1.jsonl, named_part2.jsonl and prompts_index.json."""
    out_dir.mkdir(parents=True, exist_ok=True)
    arts_items = _load_manifest_items("arts_missing.json")
    named_items = _load_manifest_items("named_items_missing.json")
    arts_subjects: dict[str, str] = json.loads(ARTS_SUBJECTS_FILE.read_text(encoding="utf-8"))
    named_creative: dict[str, dict[str, str]] = json.loads(NAMED_CREATIVE_FILE.read_text(encoding="utf-8"))

    prompts_index: dict[str, dict[str, Any]] = {}
    arts_lines: list[str] = []
    for it in arts_items:
        aid = str(it["id"])
        if aid not in arts_subjects:
            raise KeyError(f"Missing art subject for {aid} in {ARTS_SUBJECTS_FILE}")
        hk = str(it.get("hue_key", "phys"))
        hn, hx = HUE_MAP.get(hk, HUE_MAP["phys"])
        title = english_title(str(it.get("name", aid)))
        subj = _lower_lead(arts_subjects[aid].strip().rstrip("."))
        prompt = f"{title}: {subj}. " + ART_STYLE.format(hue_name=hn, hex=hx)
        cid = f"arts::{aid}"
        arts_lines.append(_make_batch_line(cid, prompt))
        prompts_index[cid] = {
            "category": "arts",
            "id": aid,
            "prompt": prompt,
            "master_path": str(MASTERS_ART_DIR / f"{aid}_0.png"),
        }

    named_lines: list[str] = []
    for it in named_items:
        iid = str(it["id"])
        if iid not in named_creative:
            raise KeyError(f"Missing named_item creative brief for {iid} in {NAMED_CREATIVE_FILE}")
        cb = named_creative[iid]
        title = english_title(str(it.get("name", iid)))
        rarity = max(1, min(6, int(it.get("rarity", 3))))
        subj = _lower_lead(cb["subject"].strip().rstrip("."))
        pose = _lower_lead(cb["pose_and_angle"].strip().rstrip("., "))
        prompt = ITEM_STYLE.format(
            title=title,
            subject=subj,
            pose_and_angle=pose,
            rarity_glow=RARITY_GLOW[rarity],
        )
        cid = f"named_items::{iid}"
        named_lines.append(_make_batch_line(cid, prompt))
        prompts_index[cid] = {
            "category": "named_items",
            "id": iid,
            "prompt": prompt,
            "master_path": str(MASTERS_ITEM_DIR / f"named_{iid}.png"),
        }

    mid = (len(named_lines) + 1) // 2
    jobs = [
        ("arts_185", arts_lines),
        ("named_part1", named_lines[:mid]),
        ("named_part2", named_lines[mid:]),
    ]
    for name, lines in jobs:
        (out_dir / f"{name}.jsonl").write_text("\n".join(lines) + "\n", encoding="utf-8")

    (out_dir / "prompts_index.json").write_text(
        json.dumps(prompts_index, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    counts_str = " + ".join(f"{name}={len(lines)}" for name, lines in jobs)
    total = sum(len(lines) for _, lines in jobs)
    print(f"Prepared {counts_str} (total={total}) in {out_dir}")
    print("\n--- Sample Rendered Prompts ---")
    for sample_cid in [f"arts::{arts_items[i]['id']}" for i in range(min(2, len(arts_items)))] + [
        f"named_items::{named_items[i]['id']}" for i in range(min(2, len(named_items)))
    ]:
        print(f"[{sample_cid}] {prompts_index[sample_cid]['prompt']}\n")
    return 0


def cmd_submit(batch_dir: Path) -> int:
    """Upload the 3 JSONL files and create OpenAI Batch API jobs."""
    api_key = _resolve_api_key()
    state_path = batch_dir / "batch_state.json"
    state: dict[str, Any] = json.loads(state_path.read_text(encoding="utf-8")) if state_path.exists() else {"jobs": {}}
    jobs_state: dict[str, Any] = state.setdefault("jobs", {})

    for job_name in ("arts_185", "named_part1", "named_part2"):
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
                    "metadata": {"job": job_name, "source": "my-game-scope1-low"},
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


def cmd_status(batch_dir: Path) -> int:
    """Poll status of submitted OpenAI batches. Returns 0 when all terminal, 10 while running."""
    api_key = _resolve_api_key()
    state_path = batch_dir / "batch_state.json"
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


def cmd_collect(batch_dir: Path) -> int:
    """Download completed batch outputs, decode PNG masters, emit maps and real cost summary."""
    api_key = _resolve_api_key()
    state = json.loads((batch_dir / "batch_state.json").read_text(encoding="utf-8"))
    prompts_index = json.loads((batch_dir / "prompts_index.json").read_text(encoding="utf-8"))

    MASTERS_ART_DIR.mkdir(parents=True, exist_ok=True)
    MASTERS_ITEM_DIR.mkdir(parents=True, exist_ok=True)

    arts_map: dict[str, dict[str, Any]] = {}
    named_map: dict[str, dict[str, Any]] = {}
    ok_counts = {"arts": 0, "named_items": 0}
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
                master.write_bytes(base64.b64decode(data_list[0]["b64_json"]))

                u = body.get("usage") or {}
                in_d = u.get("input_tokens_details") or {}
                out_d = u.get("output_tokens_details") or {}
                usage_totals["input_tokens"] += int(u.get("input_tokens", 0))
                usage_totals["output_tokens"] += int(u.get("output_tokens", 0))
                usage_totals["text_in"] += int(in_d.get("text_tokens", u.get("input_tokens", 0)))
                usage_totals["image_out"] += int(out_d.get("image_tokens", u.get("output_tokens", 0)))

                entry = {
                    "image_path": str(master),
                    "prompt_used": meta["prompt"],
                    "style_refs": [],
                    "notes": "openai batch gpt-image-2 quality=low",
                }
                if meta["category"] == "arts":
                    arts_map[meta["id"]] = entry
                    ok_counts["arts"] += 1
                else:
                    named_map[meta["id"]] = entry
                    ok_counts["named_items"] += 1

    (batch_dir / "arts_map.json").write_text(json.dumps(arts_map, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (batch_dir / "named_items_map.json").write_text(json.dumps(named_map, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if fail_list:
        (batch_dir / "failures.json").write_text(json.dumps(fail_list, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # OpenAI Batch API 50% discount estimate: $15/1M output image tokens + $2.50/1M text input tokens
    usd_out = usage_totals["image_out"] * 15.0 / 1_000_000
    usd_in = usage_totals["text_in"] * 2.50 / 1_000_000
    total_usd = usd_out + usd_in
    print(f"=== Collect Summary: ok={ok_counts} (total={sum(ok_counts.values())}), failed={len(fail_list)} ===")
    print(f"Tokens: text_in={usage_totals['text_in']:,}, image_out={usage_totals['image_out']:,}")
    print(f"Measured Batch USD cost (50% off): ${total_usd:.4f} (image_out=${usd_out:.4f} + text_in=${usd_in:.4f})")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="OpenAI Batch API runner for remaining game icons (gpt-image-2 low).")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_prep = sub.add_parser("prepare", help="Emit Batch JSONL files and prompts index.")
    p_prep.add_argument("--out-dir", type=Path, required=True)

    p_sub = sub.add_parser("submit", help="Upload JSONLs and create Batch jobs.")
    p_sub.add_argument("--batch-dir", type=Path, required=True)

    p_st = sub.add_parser("status", help="Check Batch job statuses.")
    p_st.add_argument("--batch-dir", type=Path, required=True)

    p_col = sub.add_parser("collect", help="Download completed outputs, decode PNGs, emit maps.")
    p_col.add_argument("--batch-dir", type=Path, required=True)

    args = ap.parse_args()
    if args.cmd == "prepare":
        return cmd_prepare(args.out_dir)
    if args.cmd == "submit":
        return cmd_submit(args.batch_dir)
    if args.cmd == "status":
        return cmd_status(args.batch_dir)
    return cmd_collect(args.batch_dir)


if __name__ == "__main__":
    raise SystemExit(main())
