"""Generate 1x1 game icons via Google Gemini Web (Temporary Chat) in T3 Preview.

Opens up to `--workers` (default 2, max 3) isolated background T3 Preview tabs
using the authenticated `default` profile, starts a fresh Temporary Chat for every
single icon (`https://gemini.google.com/app` -> `Turn on temporary chat` ->
`Upload & tools` -> `Create image` -> `Aspect ratio: 1:1` -> `Format: Image`),
submits the pure text prompt from each brief's `## Prompt` section, extracts the
full-resolution 1024x1024 PNG via DOM canvas, and writes a `process_wave.py`-
compatible JSON map atomically after every completed icon.

Strictly enforces Option 4 (max 1 generation attempt per item, 0 retries) and stops
a worker immediately on rate-limit, login, or CAPTCHA gates without bypassing.

Usage (worktree root):
  python -I tools/asset-pipeline/google_sub/run_gemini_web_batch.py ^
    --batches tools/asset-pipeline/google_sub/batches/arts_b03.json ^
              tools/asset-pipeline/google_sub/batches/arts_b04.json ^
    --out-dir <scratch>/waveF1_web ^
    --map-out <scratch>/waveF1_web_map.json
"""
from __future__ import annotations

import argparse
import base64
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import threading
import time
from typing import Any

GEMINI_APP_URL = "https://gemini.google.com/app"
MAX_WORKERS = 3
CHUNK_SIZE = 55000
MIN_PNG_BYTES = 10240
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"

RATE_LIMIT_PHRASES = (
    "reached your limit",
    "too many requests",
    "try again later",
    "quota",
    "unusual traffic",
    "verify you are human",
    "captcha",
    "limit for image",
    "daily limit",
    "can't generate more images",
    "you've reached your image generation limit",
)

REFUSAL_PHRASES = (
    "can't generate",
    "cannot generate",
    "unable to create",
    "cannot create",
    "i can't create",
    "against my guidelines",
    "against our guidelines",
    "something went wrong",
)

GATE_URL_MARKERS = (
    "accounts.google.com",
    "/sorry/",
    "challenge",
)


def mcp(tool: str, payload: dict[str, Any]) -> dict[str, Any]:
    """Call a T3 Preview MCP tool synchronously via `T3_ACP_MCP_CALL`."""
    mcp_bin = os.environ.get("T3_ACP_MCP_CALL", "").strip()
    if not mcp_bin:
        raise RuntimeError("T3_ACP_MCP_CALL environment variable is not set.")
    res = subprocess.run(
        ["cmd", "/c", mcp_bin, tool, "-"],
        input=json.dumps(payload, ensure_ascii=True),
        text=True,
        encoding="utf-8",
        capture_output=True,
        timeout=90,
        check=False,
    )
    if res.returncode != 0:
        raise RuntimeError(f"{tool} failed rc={res.returncode}: {(res.stderr or res.stdout).strip()}")
    data = json.loads(res.stdout)
    if data.get("isError"):
        raise RuntimeError(f"{tool} returned MCP error: {res.stdout.strip()}")
    return data.get("structuredContent", {})


def extract_prompt_from_brief(md_path: Path) -> str:
    """Read a `prompts_1x1/*.md` brief's `## Prompt` block and format a clean 1:1 prompt."""
    text = md_path.read_text(encoding="utf-8")
    if "## Prompt" in text:
        body = text.split("## Prompt", 1)[1]
    else:
        body = text

    lines: list[str] = []
    for raw in body.splitlines():
        s = raw.strip()
        if not s:
            continue
        if s.startswith("## "):
            break
        if s.startswith("- "):
            s = s[2:].strip()
        s = s.replace("**", "").replace("`", "")
        s = re.sub(r"\s+", " ", s).strip()
        if s:
            lines.append(s)
    prompt = " ".join(lines).strip()
    if not prompt.lower().startswith("generate a 1:1 square icon"):
        prompt = f"Generate a 1:1 square icon. {prompt}"
    return prompt


def atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    """Atomically write JSON to `path` via a `.tmp` file replacement."""
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, path)


def _eval_js(tab_id: str, expr: str) -> Any:
    return mcp("preview_evaluate", {"tabId": tab_id, "expression": expr}).get("value")


def _find_click_text(tab_id: str, texts: list[str], y_min: int = 0, wait_s: float = 3.5) -> list[int]:
    js = f"""(() => {{
      const targets = {json.dumps(texts, ensure_ascii=True)};
      const els = Array.from(document.querySelectorAll('gem-menu-item, button, [role="menuitem"], [role="menuitemcheckbox"], [role="option"], div'));
      for (const el of els) {{
        const t = (el.innerText || el.textContent || '').trim();
        if (!targets.includes(t)) continue;
        if (el.tagName === 'DIV' && el.children.length > 0) continue;
        const r = el.getBoundingClientRect();
        if (r.width > 0 && r.height > 0 && r.y >= {int(y_min)}) {{
          return [Math.round(r.x + r.width / 2), Math.round(r.y + r.height / 2)];
        }}
      }}
      return null;
    }})()"""
    deadline = time.time() + wait_s
    pt = None
    while time.time() <= deadline:
        pt = _eval_js(tab_id, js)
        if pt:
            break
        time.sleep(0.3)
    if not pt:
        raise RuntimeError(f"Could not find UI element matching texts={texts!r} (y_min={y_min})")
    mcp("preview_act", {"tabId": tab_id, "action": "click", "x": pt[0], "y": pt[1]})
    return pt


def _open_dropdown_and_pick(
    tab_id: str,
    trigger_texts: list[str],
    option_texts: list[str],
    trigger_y_min: int = 400,
    option_y_min: int = 0,
) -> None:
    """Open a Gemini Web pill dropdown and pick an option, re-clicking trigger once if needed."""
    _find_click_text(tab_id, trigger_texts, y_min=trigger_y_min, wait_s=4.0)
    time.sleep(0.45)
    try:
        _find_click_text(tab_id, option_texts, y_min=option_y_min, wait_s=3.5)
    except RuntimeError:
        _find_click_text(tab_id, trigger_texts, y_min=trigger_y_min, wait_s=3.5)
        time.sleep(0.55)
        _find_click_text(tab_id, option_texts, y_min=option_y_min, wait_s=3.5)


def _insert_prompt(tab_id: str, prompt: str) -> None:
    """Insert prompt text instantaneously into Gemini's composer with slow-type fallback."""
    prompt_json = json.dumps(prompt, ensure_ascii=True)
    length = _eval_js(
        tab_id,
        f"""(() => {{
          const el = document.querySelector('[role="textbox"][aria-label="Enter a prompt for Gemini"]');
          if (!el) return 0;
          el.focus();
          const sel = window.getSelection();
          if (sel) {{
            const range = document.createRange();
            range.selectNodeContents(el);
            sel.removeAllRanges();
            sel.addRange(range);
          }}
          document.execCommand('insertText', false, {prompt_json});
          el.dispatchEvent(new InputEvent('input', {{bubbles: true, inputType: 'insertText'}}));
          return (el.innerText || el.textContent || '').trim().length;
        }})()""",
    )
    if not length or int(length) < 20:
        mcp(
            "preview_act",
            {
                "tabId": tab_id,
                "action": "type",
                "selector": '[role="textbox"][aria-label="Enter a prompt for Gemini"]',
                "text": prompt,
                "clear": True,
                "timeoutMs": 45000,
            },
        )


def _check_gate_text(tab_id: str) -> str | None:
    try:
        info = _eval_js(
            tab_id,
            """(() => ({
              url: String(location.href || ''),
              body: String(document.body ? (document.body.innerText || '') : '').slice(0, 1200)
            }))()""",
        ) or {}
    except Exception as exc:
        return f"inspect_failed: {exc}"
    url = str(info.get("url", "")).lower()
    body = str(info.get("body", "")).lower()
    if any(m in url for m in GATE_URL_MARKERS):
        return f"login_or_challenge_url: {url}"
    for ph in RATE_LIMIT_PHRASES:
        if ph in body:
            return f"gate_or_rate_limit_phrase ({ph})"
    return None


def _run_worker(
    worker_id: int,
    items: list[dict[str, Any]],
    out_dir: Path,
    map_out: Path,
    result_map: dict[str, Any],
    meta: dict[str, Any],
    lock: threading.Lock,
    delay: float,
    timeout: float,
) -> None:
    if not items:
        return
    if worker_id > 1:
        time.sleep((worker_id - 1) * 2.0)
    opened = mcp(
        "preview_open",
        {
            "url": GEMINI_APP_URL,
            "profileId": "default",
            "open": False,
            "reuseExistingTab": False,
        },
    )
    tab_id = str(opened["tabId"])
    print(f"[w{worker_id}] opened background tab {tab_id} ({len(items)} items)", flush=True)
    consec_ui_errors = 0

    try:
        for idx, it in enumerate(items):
            iid = str(it["id"])
            image_name = str(it["image_name"])
            brief_path = Path(str(it["prompt_file_abs"]))
            prompt = extract_prompt_from_brief(brief_path)

            if idx > 0:
                time.sleep(delay)
                mcp("preview_navigate", {"tabId": tab_id, "url": GEMINI_APP_URL, "readiness": "load"})

            try:
                mcp(
                    "preview_wait_for",
                    {
                        "tabId": tab_id,
                        "selector": 'button[aria-label="Turn on temporary chat"]',
                        "timeoutMs": 25000,
                    },
                )
            except Exception as exc:
                gate = _check_gate_text(tab_id) or str(exc)
                print(f"[w{worker_id}] STOPPING worker — temporary chat unavailable ({gate})", flush=True)
                with lock:
                    meta.setdefault("stopped_reasons", []).append({"worker": worker_id, "item": iid, "reason": gate})
                break

            try:
                mcp("preview_act", {"tabId": tab_id, "action": "click", "selector": 'button[aria-label="Turn on temporary chat"]'})
                time.sleep(1.5)
                mcp("preview_wait_for", {"tabId": tab_id, "selector": 'button[aria-label="Upload & tools"]', "timeoutMs": 10000})
                mcp("preview_act", {"tabId": tab_id, "action": "click", "selector": 'button[aria-label="Upload & tools"]'})
                time.sleep(1.4)
                try:
                    _find_click_text(tab_id, ["Create image"], y_min=0, wait_s=5.0)
                except RuntimeError:
                    time.sleep(1.2)
                    mcp("preview_act", {"tabId": tab_id, "action": "click", "selector": 'button[aria-label="Upload & tools"]'})
                    time.sleep(1.4)
                    _find_click_text(tab_id, ["Create image"], y_min=0, wait_s=5.0)
                time.sleep(0.8)
                try:
                    _open_dropdown_and_pick(tab_id, ["Aspect ratio"], ["1:1"], trigger_y_min=400, option_y_min=0)
                except RuntimeError:
                    # UI menu occasionally closes before registering on initial cold load; re-select mode cleanly before typing
                    mcp("preview_act", {"tabId": tab_id, "action": "click", "selector": 'button[aria-label="Upload & tools"]'})
                    time.sleep(0.9)
                    _find_click_text(tab_id, ["Create image"], y_min=0, wait_s=4.0)
                    time.sleep(0.9)
                    _open_dropdown_and_pick(tab_id, ["Aspect ratio"], ["1:1"], trigger_y_min=400, option_y_min=0)
                time.sleep(0.4)
                _open_dropdown_and_pick(tab_id, ["Format"], ["Image"], trigger_y_min=400, option_y_min=400)
                time.sleep(0.4)

                _insert_prompt(tab_id, prompt)
                mcp("preview_wait_for", {"tabId": tab_id, "selector": 'button[aria-label="Send message"]:not([disabled])', "timeoutMs": 5000})
                clicked = _eval_js(
                    tab_id,
                    """(() => {
                      const btn = document.querySelector('button[aria-label="Send message"]:not([disabled])');
                      if (!btn) return false;
                      btn.click();
                      return true;
                    })()""",
                )
                if not clicked:
                    mcp("preview_act", {"tabId": tab_id, "action": "click", "selector": 'button[aria-label="Send message"]'})
                consec_ui_errors = 0
            except Exception as exc:
                err_msg = f"ui_setup_failed: {exc}"
                print(f"[w{worker_id}] [{iid}] FAILED before send: {err_msg}", flush=True)
                with lock:
                    result_map[iid] = {"image_path": None, "error": err_msg, "source": "gemini_web_temp_chat"}
                    atomic_write_json(map_out, {**result_map, "_meta": meta})
                consec_ui_errors += 1
                if consec_ui_errors >= 2:
                    print(f"[w{worker_id}] STOPPING worker after {consec_ui_errors} consecutive UI failures", flush=True)
                    with lock:
                        meta.setdefault("stopped_reasons", []).append({"worker": worker_id, "item": iid, "reason": err_msg})
                    break
                continue

            t0 = time.time()
            ready_meta: dict[str, Any] | None = None
            stop_worker = False
            item_err: str | None = None

            while time.time() - t0 < timeout:
                time.sleep(2.0)
                st = _eval_js(
                    tab_id,
                    """(() => {
                      const imgs = Array.from(document.querySelectorAll('img')).filter(
                        i => i.complete && i.naturalWidth >= 512 && i.naturalHeight >= 512
                      );
                      const stop = !!document.querySelector('button[aria-label*="Stop"], button[aria-label*="stop"]');
                      const modelEls = Array.from(document.querySelectorAll(
                        'model-response, message-content, [data-message-author-role="model"], [role="alert"]'
                      ));
                      const modelText = modelEls.map(e => (e.innerText || '').trim()).join(' ').slice(0, 1500);
                      return {
                        cnt: imgs.length,
                        stop,
                        latest: imgs.length ? {w: imgs[imgs.length - 1].naturalWidth, h: imgs[imgs.length - 1].naturalHeight} : null,
                        modelText,
                        url: String(location.href || '')
                      };
                    })()""",
                ) or {}

                if int(st.get("cnt", 0)) >= 1 and not st.get("stop"):
                    ready_meta = st.get("latest")
                    break

                url_low = str(st.get("url", "")).lower()
                txt_low = str(st.get("modelText", "")).lower()

                if any(m in url_low for m in GATE_URL_MARKERS):
                    item_err = f"gate_url: {url_low}"
                    stop_worker = True
                    break

                matched_limit = next((ph for ph in RATE_LIMIT_PHRASES if ph in txt_low), None)
                if matched_limit and not st.get("stop") and int(st.get("cnt", 0)) == 0:
                    item_err = f"rate_limit ({matched_limit}): {txt_low[:180]}"
                    stop_worker = True
                    break

                elapsed = time.time() - t0
                if not st.get("stop") and int(st.get("cnt", 0)) == 0 and elapsed >= 14.0:
                    matched_refusal = next((ph for ph in REFUSAL_PHRASES if ph in txt_low), None)
                    if matched_refusal:
                        item_err = f"refusal ({matched_refusal}): {txt_low[:180]}"
                        break

            if stop_worker:
                print(f"[w{worker_id}] [{iid}] STOPPING worker immediately: {item_err}", flush=True)
                with lock:
                    result_map[iid] = {"image_path": None, "error": item_err, "source": "gemini_web_temp_chat"}
                    meta.setdefault("stopped_reasons", []).append({"worker": worker_id, "item": iid, "reason": item_err})
                    atomic_write_json(map_out, {**result_map, "_meta": meta})
                break

            if ready_meta is None:
                err_msg = item_err or f"timed_out_after_{timeout:.0f}s"
                print(f"[w{worker_id}] [{iid}] FAILED (0 retries per Option 4): {err_msg}", flush=True)
                with lock:
                    result_map[iid] = {"image_path": None, "error": err_msg, "source": "gemini_web_temp_chat"}
                    atomic_write_json(map_out, {**result_map, "_meta": meta})
                continue

            canvas_info = _eval_js(
                tab_id,
                """(() => {
                  const imgs = Array.from(document.querySelectorAll('img')).filter(
                    i => i.complete && i.naturalWidth >= 512 && i.naturalHeight >= 512
                  );
                  const img = imgs[imgs.length - 1];
                  const c = document.createElement('canvas');
                  c.width = img.naturalWidth;
                  c.height = img.naturalHeight;
                  c.getContext('2d').drawImage(img, 0, 0);
                  const b64 = c.toDataURL('image/png').split(',')[1];
                  window.__geminiLastB64 = b64;
                  return {w: c.width, h: c.height, len: b64.length};
                })()""",
            )
            parts: list[str] = []
            total_len = int(canvas_info["len"])
            for off in range(0, total_len, CHUNK_SIZE):
                chunk = _eval_js(tab_id, f"window.__geminiLastB64.slice({off}, {off + CHUNK_SIZE})")
                parts.append(str(chunk))
            _eval_js(tab_id, "window.__geminiLastB64 = null;")

            raw = base64.b64decode("".join(parts))
            if not raw.startswith(PNG_MAGIC) or len(raw) <= MIN_PNG_BYTES:
                err_msg = f"invalid_png (bytes={len(raw)}, magic_ok={raw.startswith(PNG_MAGIC)})"
                print(f"[w{worker_id}] [{iid}] FAILED: {err_msg}", flush=True)
                with lock:
                    result_map[iid] = {"image_path": None, "error": err_msg, "source": "gemini_web_temp_chat"}
                    atomic_write_json(map_out, {**result_map, "_meta": meta})
                continue

            out_file = out_dir / f"{image_name}.png"
            out_file.write_bytes(raw)
            w, h = int(canvas_info["w"]), int(canvas_info["h"])
            dt = time.time() - t0
            print(f"[w{worker_id}] [{iid}] saved {out_file} ({w}x{h}, {len(raw)} bytes, {dt:.1f}s)", flush=True)

            with lock:
                result_map[iid] = {
                    "image_path": str(out_file),
                    "prompt_used": prompt,
                    "style_refs": [],
                    "source": "gemini_web_temp_chat",
                    "dimensions": [w, h],
                }
                atomic_write_json(map_out, {**result_map, "_meta": meta})
    finally:
        try:
            mcp("t3_preview_close", {"tabId": tab_id})
            print(f"[w{worker_id}] closed tab {tab_id}", flush=True)
        except Exception as exc:
            print(f"[w{worker_id}] WARNING failed to close tab {tab_id}: {exc}", flush=True)


def run_batches(
    batch_paths: list[Path],
    out_dir: Path,
    map_out: Path,
    workers: int = 2,
    delay: float = 3.0,
    timeout: float = 75.0,
) -> dict[str, Any]:
    """Execute one or more worker batches on Gemini Web Temporary Chat and write `map_out`."""
    all_items: list[dict[str, Any]] = []
    for bp in batch_paths:
        doc = json.loads(bp.read_text(encoding="utf-8"))
        all_items.extend(doc.get("items", []))

    existing_map: dict[str, Any] = {}
    if map_out.exists():
        raw_existing = json.loads(map_out.read_text(encoding="utf-8"))
        for k, v in raw_existing.items():
            if not str(k).startswith("_") and isinstance(v, dict):
                existing_map[str(k)] = v

    result_map: dict[str, Any] = dict(existing_map)
    todo: list[dict[str, Any]] = []
    skipped = 0
    for it in all_items:
        iid = str(it["id"])
        prev = existing_map.get(iid)
        img = prev.get("image_path") if isinstance(prev, dict) else None
        if img and Path(str(img)).exists() and Path(str(img)).stat().st_size > MIN_PNG_BYTES:
            skipped += 1
            continue
        todo.append(it)

    out_dir.mkdir(parents=True, exist_ok=True)
    meta: dict[str, Any] = {
        "source": "gemini_web_temp_chat",
        "batches": [str(bp) for bp in batch_paths],
        "requested": len(all_items),
        "skipped_existing": skipped,
        "stopped_reasons": [],
    }
    atomic_write_json(map_out, {**result_map, "_meta": meta})

    if not todo:
        print(f"All {len(all_items)} items already exist in {map_out}. Nothing to run.", flush=True)
        return result_map

    eff_workers = min(max(1, min(workers, MAX_WORKERS)), len(todo))
    slices = [todo[i::eff_workers] for i in range(eff_workers)]
    lock = threading.Lock()
    t_start = time.time()

    with ThreadPoolExecutor(max_workers=eff_workers) as pool:
        futs = [
            pool.submit(
                _run_worker,
                wi + 1,
                sl,
                out_dir,
                map_out,
                result_map,
                meta,
                lock,
                delay,
                timeout,
            )
            for wi, sl in enumerate(slices)
        ]
        for fut in futs:
            fut.result()

    meta["elapsed_s"] = round(time.time() - t_start, 2)
    atomic_write_json(map_out, {**result_map, "_meta": meta})

    ok_cnt = sum(
        1 for v in result_map.values()
        if isinstance(v, dict) and v.get("image_path") and Path(str(v["image_path"])).exists()
    )
    fail_cnt = sum(
        1 for v in result_map.values()
        if isinstance(v, dict) and not v.get("image_path")
    )
    print(
        f"=== Gemini Web Summary: {ok_cnt} ok, {fail_cnt} failed/skipped, "
        f"elapsed={meta['elapsed_s']}s, stopped_reasons={meta['stopped_reasons']} ===",
        flush=True,
    )
    return result_map


def main() -> int:
    """Parse CLI args and run pure text-to-image batches in Gemini Web Temporary Chat."""
    ap = argparse.ArgumentParser(description="Run 1x1 batches on Google Gemini Web Temporary Chat via T3 Preview.")
    ap.add_argument("--batches", nargs="+", required=True, help="One or more batches/*.json paths.")
    ap.add_argument("--out-dir", required=True, help="Directory to save extracted 1024x1024 PNGs.")
    ap.add_argument("--map-out", required=True, help="Destination process_wave.py-compatible batch-map JSON.")
    ap.add_argument("--workers", type=int, default=2, help="Concurrent background tabs (default 2, max 3).")
    ap.add_argument("--delay", type=float, default=3.0, help="Polite cooldown seconds between items per worker (default 3.0).")
    ap.add_argument("--timeout", type=float, default=75.0, help="Max wait seconds per image (default 75.0).")
    args = ap.parse_args()

    if not os.environ.get("T3_ACP_MCP_CALL", "").strip():
        print("ERROR: T3_ACP_MCP_CALL environment variable is not set.", file=sys.stderr)
        return 2
    if args.workers < 1:
        print("ERROR: --workers must be >= 1.", file=sys.stderr)
        return 2

    batch_paths = [Path(p) for p in args.batches]
    for bp in batch_paths:
        if not bp.is_file():
            print(f"ERROR: Batch JSON does not exist: {bp}", file=sys.stderr)
            return 2

    run_batches(
        batch_paths=batch_paths,
        out_dir=Path(args.out_dir),
        map_out=Path(args.map_out),
        workers=min(args.workers, MAX_WORKERS),
        delay=max(0.0, args.delay),
        timeout=max(15.0, args.timeout),
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
