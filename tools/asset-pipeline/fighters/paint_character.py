"""Swarm-safe Living Fighters painter and vision point-reader with Codex -> OpenAI API fallback.

Each worker writes ONLY to its own ``<key>`` files under ``--out-dir`` (zero shared mutable
state, safe for concurrent swarm lanes).

Subcommands:
    paint       Paint one full-body transparent fighter PNG using portrait (Image 1) + scale ref (Image 2).
                Tries Codex CLI (`codex exec` + built-in `image_gen`) first when `--provider auto`,
                automatically falling back to OpenAI `/v1/images/edits` on failure or quota exhaustion.
    points      Read the 10-landmark humanoid rig JSON for a painted fighter PNG (Codex -> OpenAI vision fallback).
    boss-points Read the 5-landmark boss/spirit-beast JSON for a 1024x1536 portrait (Codex -> OpenAI vision fallback).

Examples:
    python -I tools/asset-pipeline/fighters/paint_character.py paint \\
      --key lam_mac \\
      --portrait assets/portraits/cast/lam_mac.webp \\
      --prompt-file build/living-fighters-top38/prompts/lam_mac.txt \\
      --out-dir build/living-fighters-top38/raw

    python -I tools/asset-pipeline/fighters/paint_character.py points \\
      --key lam_mac \\
      --image build/living-fighters-top38/raw/lam_mac.png \\
      --out-json build/living-fighters-top38/raw/lam_mac.points.json

    python -I tools/asset-pipeline/fighters/paint_character.py boss-points \\
      --key tk_kim_loi_ton \\
      --image assets/portraits/tribulation/tk_kim_loi_ton__p2.webp \\
      --out-json build/living-fighters-bosses/points/tk_kim_loi_ton.points.json
"""

from __future__ import annotations

import argparse
import base64
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parents[3]
DEFAULT_SCALE_REF = REPO_ROOT / "assets" / "fighters" / "painted" / "lang_hong_tieu.webp"
CODEX_IMAGES_DIR = Path.home() / ".codex" / "generated_images"

OPENAI_IMAGE_MODELS = ("gpt-image-2.6-sunburst", "gpt-image-1.5")
OPENAI_VISION_MODELS = ("gpt-4.1-mini", "gpt-4o-mini")
OPENAI_IMAGE_SIZE = "1024x1536"
EST_COST_USD = {"low": 0.015, "medium": 0.063}

CODEX_SINGLE_SHOT_PREAMBLE = (
    "Use the built-in image_gen tool exactly once, then stop. "
    "Do not run shell commands, do not write files, do not retry for polish."
)

QUOTA_ERROR_MARKERS = (
    "rate_limit",
    "rate limit",
    "usage_limit",
    "usage limit",
    "quota",
    "limit reached",
    "capacity",
    "insufficient_quota",
    "too many requests",
    "overloaded",
    "hit your usage limit",
    "try again later",
)

POINTS_PROMPT = """Look at the attached picture of one full-body game character ({w} x {h} pixels, origin top-left). Do not use any tools. Reply with ONLY one JSON object, all numbers in picture pixels:
{{"head":[x,y,radius], "neck":[x,y], "chest":[x,y], "waist":[x,y],
"foot_back":[x,y], "foot_front":[x,y],
"hand_front":[x,y],
"shoulder_front":[x,y], "elbow_front":[x,y],
"weapon":null or [[x1,y1],[x2,y2]]}}
Field notes:
- foot_back, foot_front: soles where each foot touches the invisible floor.
- hand_front: forward casting or weapon-holding hand furthest toward the right.
- weapon: held weapon/flute/whisk/talisman/fan/staff from grip/butt end [x1,y1] to striking/outer tip [x2,y2]; null if bare-handed or holding nothing forward."""

BOSS_POINTS_PROMPT = """Look at the attached portrait/painting of one boss or spirit beast ({w} x {h} pixels, origin top-left, facing left toward the player). Do not use any tools. Reply with ONLY one JSON object, all numbers in picture pixels:
{{"head":[x,y], "neck":[x,y], "chest":[x,y], "core":[x,y], "hand":[x,y]}}
Field notes:
- head: center of the head / crown / eyes.
- neck: throat / collar / base of neck.
- chest: upper torso / heart / chest center.
- core: lower torso / dantian / belly / center of mass.
- hand: primary forward striking hand, claw, paw, weapon, or forward attack origin facing left."""


def _atomic_write_bytes(path: Path, data: bytes) -> None:
    """Write bytes atomically via a unique temp file in the same directory."""
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.parent / f".{path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
    try:
        tmp.write_bytes(data)
        os.replace(tmp, path)
    finally:
        if tmp.exists():
            try:
                tmp.unlink()
            except OSError:
                pass


def _atomic_write_text(path: Path, text: str) -> None:
    _atomic_write_bytes(path, text.encode("utf-8"))


def _get_openai_api_key() -> str:
    """Load OPENAI_API_KEY from environment or Windows HKCU\\Environment without logging it."""
    val = os.environ.get("OPENAI_API_KEY", "").strip()
    if val:
        return val
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as reg_key:
                reg_val, _ = winreg.QueryValueEx(reg_key, "OPENAI_API_KEY")
                if reg_val and str(reg_val).strip():
                    return str(reg_val).strip()
        except OSError:
            pass
    raise RuntimeError("OPENAI_API_KEY not found in os.environ or HKCU\\Environment.")


def _has_openai_api_key() -> bool:
    try:
        return bool(_get_openai_api_key())
    except RuntimeError:
        return False


def _find_codex_bin() -> str | None:
    return shutil.which("codex")


def _ensure_codex_preamble(prompt: str) -> str:
    stripped = prompt.lstrip()
    if re.match(r"^Use the built-in image_gen tool", stripped, re.IGNORECASE):
        return stripped
    return f"{CODEX_SINGLE_SHOT_PREAMBLE}\n\n{stripped}"


def _strip_codex_preamble(prompt: str) -> str:
    """Strip Codex-only single-shot tool instructions before sending to OpenAI API."""
    lines = prompt.strip().splitlines()
    out: list[str] = []
    skipping_head = True
    for line in lines:
        s = line.strip()
        if skipping_head:
            if not s:
                continue
            if re.search(r"built-in\s+image_gen\s+tool|do not run shell commands|do not write files", s, re.IGNORECASE):
                continue
            skipping_head = False
        out.append(line)
    return "\n".join(out).strip()


def _prepare_portrait_png(portrait_path: Path, key: str) -> Path:
    """Convert any portrait format (webp/png/jpg) to a clean temporary RGB PNG."""
    if not portrait_path.exists():
        raise FileNotFoundError(f"Portrait not found: {portrait_path}")
    with tempfile.NamedTemporaryFile(prefix=f"{key}-portrait-", suffix=".png", delete=False) as tf:
        tmp_path = Path(tf.name)
    Image.open(portrait_path).convert("RGB").save(tmp_path, format="PNG")
    return tmp_path


def _prepare_scale_ref_png(scale_ref_path: Path, key: str) -> tuple[Path, tuple[int, int], bool]:
    """Prepare scale-ref as an unpadded RGBA PNG so Image 2 has zero padding distortion.

    If the source image has large transparent margins (>=10% on each side, e.g. padded
    ``assets/fighters/painted/lang_hong_tieu.webp``), crops tightly to the non-transparent
    figure bbox (`alpha > 10`) to match the clean unpadded reference frame.
    """
    if not scale_ref_path.exists():
        raise FileNotFoundError(f"Scale reference not found: {scale_ref_path}")
    im = Image.open(scale_ref_path).convert("RGBA")
    arr = np.asarray(im)
    alpha = arr[..., 3]
    cropped_flag = False
    if (alpha > 10).any():
        ys, xs = np.where(alpha > 10)
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        pad_x = (x0 + (im.width - x1)) / max(im.width, 1)
        pad_y = (y0 + (im.height - y1)) / max(im.height, 1)
        if pad_x >= 0.18 or pad_y >= 0.18:
            im = im.crop((x0, y0, x1, y1))
            cropped_flag = True
    with tempfile.NamedTemporaryFile(prefix=f"{key}-scaleref-", suffix=".png", delete=False) as tf:
        tmp_path = Path(tf.name)
    im.save(tmp_path, format="PNG")
    return tmp_path, im.size, cropped_flag


def _prepare_vision_png(image_path: Path, key: str) -> tuple[Path, tuple[int, int]]:
    """Ensure image is PNG on disk (converting webp/jpg to temp PNG if needed) and return (path, size)."""
    if not image_path.exists():
        raise FileNotFoundError(f"Image not found: {image_path}")
    im = Image.open(image_path)
    size = im.size
    if image_path.suffix.lower() == ".png":
        return image_path, size
    with tempfile.NamedTemporaryFile(prefix=f"{key}-vision-", suffix=".png", delete=False) as tf:
        tmp_path = Path(tf.name)
    im.convert("RGBA").save(tmp_path, format="PNG")
    return tmp_path, size


def _detect_quota_or_limit(text: str) -> bool:
    low = text.lower()
    return any(marker in low for marker in QUOTA_ERROR_MARKERS) or bool(re.search(r"\b429\b", low))


def _run_codex_exec(
    prompt: str,
    images: list[Path],
    work_dir: Path,
    log_path: Path,
    timeout_sec: int = 560,
) -> dict:
    """Invoke `codex exec --json --skip-git-repo-check --ignore-rules -s read-only` safely."""
    codex_bin = _find_codex_bin()
    if not codex_bin:
        return {
            "ok": False,
            "returncode": -1,
            "thread_id": "",
            "text": "",
            "usage": None,
            "elapsed_s": 0.0,
            "quota_hit": False,
            "reason": "codex_not_found",
            "images": [],
        }

    work_dir.mkdir(parents=True, exist_ok=True)
    cmd = [
        codex_bin,
        "exec",
        "--json",
        "--skip-git-repo-check",
        "--ignore-rules",
        "-s",
        "read-only",
        "-C",
        str(work_dir),
    ]
    for img in images:
        cmd.extend(["-i", str(img)])
    cmd.append("-")

    t0 = time.time()
    try:
        proc = subprocess.run(
            cmd,
            input=prompt,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout_sec,
        )
    except subprocess.TimeoutExpired as exc:
        elapsed = round(time.time() - t0, 2)
        out_txt = (exc.stdout or "") if isinstance(exc.stdout, str) else ""
        err_txt = (exc.stderr or "") if isinstance(exc.stderr, str) else ""
        _atomic_write_text(log_path, f"TIMEOUT after {timeout_sec}s\n{out_txt}\n--stderr--\n{err_txt}")
        return {
            "ok": False,
            "returncode": -2,
            "thread_id": "",
            "text": "",
            "usage": None,
            "elapsed_s": elapsed,
            "quota_hit": False,
            "reason": "codex_timeout",
            "images": [],
        }

    elapsed = round(time.time() - t0, 2)
    combined = proc.stdout + "\n--stderr--\n" + proc.stderr
    _atomic_write_text(log_path, combined)

    events = []
    for line in proc.stdout.splitlines():
        if line.startswith("{"):
            try:
                events.append(json.loads(line))
            except json.JSONDecodeError:
                pass

    thread_id = next((e.get("thread_id", "") for e in events if e.get("type") == "thread.started"), "")
    messages = [
        e["item"]["text"]
        for e in events
        if e.get("type") == "item.completed" and e.get("item", {}).get("type") == "agent_message"
    ]
    error_msgs = [
        str(e.get("message", e.get("error", "")))
        for e in events
        if e.get("type") in ("error", "turn.failed")
    ]
    usage = next((e.get("usage") for e in reversed(events) if e.get("type") == "turn.completed"), None)
    gen_imgs = (
        sorted((CODEX_IMAGES_DIR / thread_id).glob("*.png"), key=lambda p: p.stat().st_mtime)
        if thread_id and (CODEX_IMAGES_DIR / thread_id).is_dir()
        else []
    )

    err_text = proc.stderr + "\n" + "\n".join(error_msgs)
    quota_hit = bool(error_msgs or proc.returncode != 0) and _detect_quota_or_limit(err_text)
    if proc.returncode == 0 and not error_msgs:
        quota_hit = False
    reason = None
    if quota_hit:
        reason = "codex_quota_or_rate_limit"
    elif proc.returncode != 0:
        reason = f"codex_exit_{proc.returncode}"

    return {
        "ok": proc.returncode == 0 and not quota_hit,
        "returncode": proc.returncode,
        "thread_id": thread_id,
        "text": messages[-1] if messages else "",
        "usage": usage,
        "elapsed_s": elapsed,
        "quota_hit": quota_hit,
        "reason": reason,
        "images": gen_imgs,
    }


def _build_openai_edits_multipart(
    model: str,
    prompt: str,
    quality: str,
    image_files: list[tuple[str, bytes]],
    size: str = OPENAI_IMAGE_SIZE,
    background: str = "transparent",
    output_format: str = "png",
) -> tuple[bytes, str]:
    """Build multipart/form-data body and Content-Type header for OpenAI `/v1/images/edits`."""
    boundary = uuid.uuid4().hex
    fields = {
        "model": model,
        "prompt": prompt,
        "n": "1",
        "size": size,
        "quality": quality,
        "background": background,
        "output_format": output_format,
    }
    chunks: list[bytes] = []
    for k, v in fields.items():
        chunks.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode("utf-8")
        )
    for fname, raw_bytes in image_files:
        chunks.append(
            (
                f'--{boundary}\r\nContent-Disposition: form-data; name="image[]"; filename="{fname}"\r\n'
                f"Content-Type: image/png\r\n\r\n"
            ).encode("utf-8")
        )
        chunks.append(raw_bytes)
        chunks.append(b"\r\n")
    chunks.append(f"--{boundary}--\r\n".encode("utf-8"))
    return b"".join(chunks), f"multipart/form-data; boundary={boundary}"


def _run_openai_image_edit(
    prompt: str,
    image_paths: list[tuple[str, Path]],
    quality: str,
    models: tuple[str, ...] = OPENAI_IMAGE_MODELS,
    timeout_sec: int = 900,
) -> tuple[bytes, dict]:
    """Call OpenAI POST /v1/images/edits with transparent PNG output and model fallback."""
    api_key = _get_openai_api_key()
    image_files = [(fname, path.read_bytes()) for fname, path in image_paths]
    last_err = ""

    for model in models:
        body, content_type = _build_openai_edits_multipart(
            model=model,
            prompt=prompt,
            quality=quality,
            image_files=image_files,
        )
        for attempt in range(3):
            t0 = time.time()
            req = urllib.request.Request(
                "https://api.openai.com/v1/images/edits",
                data=body,
                headers={
                    "Authorization": "Bearer " + api_key,
                    "Content-Type": content_type,
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
                    payload = json.loads(resp.read().decode("utf-8"))
                elapsed = round(time.time() - t0, 2)
                item = payload["data"][0]
                if "b64_json" in item:
                    png_bytes = base64.b64decode(item["b64_json"])
                elif "url" in item:
                    with urllib.request.urlopen(item["url"], timeout=120) as img_resp:
                        png_bytes = img_resp.read()
                else:
                    raise RuntimeError(f"OpenAI response missing b64_json/url keys: {list(item.keys())}")
                meta = {
                    "provider": "openai",
                    "model": model,
                    "quality": quality,
                    "size": OPENAI_IMAGE_SIZE,
                    "elapsed_s": elapsed,
                    "usage": payload.get("usage"),
                    "est_cost_usd": EST_COST_USD.get(quality),
                }
                return png_bytes, meta
            except urllib.error.HTTPError as e:
                err_body = e.read().decode("utf-8", errors="replace")[:1200]
                last_err = f"HTTP {e.code} ({model}): {err_body}"
                # Try next model if this model is invalid/not found/unsupported on /images/edits
                if e.code in (400, 404) and any(
                    tok in err_body.lower()
                    for tok in ("model_not_found", "does not exist", "invalid model", "not supported", "model")
                ):
                    break
                if e.code in (429, 500, 502, 503) and attempt < 2:
                    time.sleep(15 * (attempt + 1))
                    continue
                raise RuntimeError(last_err) from e
            except Exception as e:
                last_err = f"{type(e).__name__} ({model}): {e}"
                if attempt < 2:
                    time.sleep(10 * (attempt + 1))
                    continue
                raise RuntimeError(last_err) from e

    raise RuntimeError(f"All OpenAI image models failed. Last error: {last_err}")


def _run_openai_vision_json(
    prompt: str,
    png_path: Path,
    models: tuple[str, ...] = OPENAI_VISION_MODELS,
    timeout_sec: int = 180,
) -> tuple[dict, dict]:
    """Call OpenAI /v1/chat/completions with a base64 PNG data URL and JSON response format."""
    api_key = _get_openai_api_key()
    b64 = base64.b64encode(png_path.read_bytes()).decode("ascii")
    data_url = f"data:image/png;base64,{b64}"
    last_err = ""

    for model in models:
        req_payload = {
            "model": model,
            "temperature": 0,
            "response_format": {"type": "json_object"},
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": prompt},
                        {"type": "image_url", "image_url": {"url": data_url, "detail": "high"}},
                    ],
                }
            ],
        }
        body = json.dumps(req_payload).encode("utf-8")
        for attempt in range(3):
            t0 = time.time()
            req = urllib.request.Request(
                "https://api.openai.com/v1/chat/completions",
                data=body,
                headers={
                    "Authorization": "Bearer " + api_key,
                    "Content-Type": "application/json",
                },
            )
            try:
                with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
                    r = json.loads(resp.read().decode("utf-8"))
                elapsed = round(time.time() - t0, 2)
                content = r["choices"][0]["message"]["content"]
                parsed = _extract_json_object(content)
                meta = {
                    "provider": "openai",
                    "model": model,
                    "elapsed_s": elapsed,
                    "usage": r.get("usage"),
                }
                return parsed, meta
            except urllib.error.HTTPError as e:
                err_body = e.read().decode("utf-8", errors="replace")[:1200]
                last_err = f"HTTP {e.code} ({model}): {err_body}"
                if e.code in (400, 404) and any(
                    tok in err_body.lower() for tok in ("model_not_found", "does not exist", "invalid model")
                ):
                    break
                if e.code in (429, 500, 502, 503) and attempt < 2:
                    time.sleep(10 * (attempt + 1))
                    continue
                raise RuntimeError(last_err) from e
            except Exception as e:
                last_err = f"{type(e).__name__} ({model}): {e}"
                if attempt < 2:
                    time.sleep(5 * (attempt + 1))
                    continue
                raise RuntimeError(last_err) from e

    raise RuntimeError(f"All OpenAI vision models failed. Last error: {last_err}")


def _extract_json_object(text: str) -> dict:
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError(f"No JSON object found in model reply: {text[:300]!r}")
    parsed = json.loads(m.group(0))
    if not isinstance(parsed, dict):
        raise ValueError("Parsed JSON is not an object.")
    return parsed


def _validate_fighter_points(data: dict, w: int, h: int) -> list[str]:
    errs: list[str] = []
    if not isinstance(data.get("head"), list) or len(data["head"]) != 3:
        errs.append("head must be [x,y,radius]")
    for k in ("neck", "chest", "waist", "foot_back", "foot_front", "hand_front", "shoulder_front", "elbow_front"):
        v = data.get(k)
        if not isinstance(v, list) or len(v) != 2:
            errs.append(f"{k} must be [x,y]")
        else:
            try:
                fx, fy = float(v[0]), float(v[1])
                if not (-w * 0.1 <= fx <= w * 1.1 and -h * 0.1 <= fy <= h * 1.1):
                    errs.append(f"{k} out of bounds: {v}")
            except (TypeError, ValueError):
                errs.append(f"{k} non-numeric: {v}")
    wp = data.get("weapon")
    if wp is not None:
        if (
            not isinstance(wp, list)
            or len(wp) != 2
            or not all(isinstance(pt, list) and len(pt) == 2 for pt in wp)
        ):
            errs.append("weapon must be null or [[x1,y1],[x2,y2]]")
    return errs


def _validate_boss_points(data: dict, w: int, h: int) -> list[str]:
    errs: list[str] = []
    for k in ("head", "neck", "chest", "core", "hand"):
        v = data.get(k)
        if not isinstance(v, list) or len(v) != 2:
            errs.append(f"{k} must be [x,y]")
        else:
            try:
                fx, fy = float(v[0]), float(v[1])
                if not (0 <= fx <= w and 0 <= fy <= h):
                    errs.append(f"{k} out of bounds: {v}")
            except (TypeError, ValueError):
                errs.append(f"{k} non-numeric: {v}")
    return errs


def inspect_painted_png(png_path: Path) -> dict:
    """Compute post-paint sanity stats (size, transparent corner %, edge clips, fringe)."""
    im = Image.open(png_path).convert("RGBA")
    w, h = im.size
    arr = np.asarray(im)
    alpha = arr[..., 3]

    cw = max(8, min(32, w // 16))
    ch = max(8, min(32, h // 16))
    corners = np.concatenate(
        [
            alpha[:ch, :cw].ravel(),
            alpha[:ch, -cw:].ravel(),
            alpha[-ch:, :cw].ravel(),
            alpha[-ch:, -cw:].ravel(),
        ]
    )
    transparent_corner_pct = round(float((corners < 16).mean() * 100.0), 1)
    transparent_total_pct = round(float((alpha < 16).mean() * 100.0), 1)

    clip_sides = []
    if (alpha[0, :] > 32).any():
        clip_sides.append("top")
    if (alpha[-1, :] > 32).any():
        clip_sides.append("bottom")
    if (alpha[:, 0] > 32).any():
        clip_sides.append("left")
    if (alpha[:, -1] > 32).any():
        clip_sides.append("right")

    visible = int((alpha > 12).sum())
    semi = int(((alpha > 12) & (alpha < 220)).sum())
    fringe_ratio = round(float(semi / max(visible, 1)), 3)

    warnings: list[str] = []
    if transparent_corner_pct < 90.0:
        warnings.append(f"OPAQUE_CORNERS({transparent_corner_pct}%)")
    if clip_sides:
        warnings.append(f"EDGE_CLIP({','.join(clip_sides)})")
    if visible < int(w * h * 0.04):
        warnings.append("TINY_FIGURE")
    if fringe_ratio > 0.14:
        warnings.append(f"HIGH_FRINGE({fringe_ratio})")

    return {
        "width": w,
        "height": h,
        "transparent_corner_pct": transparent_corner_pct,
        "transparent_total_pct": transparent_total_pct,
        "edge_clipped": bool(clip_sides),
        "edge_clip_sides": clip_sides,
        "fringe_ratio": fringe_ratio,
        "warnings": warnings,
    }


def cmd_paint(args: argparse.Namespace) -> int:
    key: str = args.key
    out_dir: Path = args.out_dir
    out_png = out_dir / f"{key}.png"
    meta_path = out_dir / f"{key}-meta.json"
    codex_log = out_dir / f"{key}.codex.log"

    if out_png.exists() and not args.overwrite and not args.dry:
        sanity = inspect_painted_png(out_png)
        print(
            f"[SKIP] {key}: {out_png} already exists (pass --overwrite to repaint) | "
            f"{sanity['width']}x{sanity['height']} corners_alpha={sanity['transparent_corner_pct']}% "
            f"clip={sanity['edge_clip_sides'] or 'NONE'}"
        )
        return 0

    prompt_text = args.prompt_file.read_text(encoding="utf-8-sig").strip()
    if not prompt_text:
        raise ValueError(f"Prompt file is empty: {args.prompt_file}")

    use_scale_ref = str(args.scale_ref).strip().lower() not in ("", "none", "null")
    scale_ref_path = Path(args.scale_ref) if use_scale_ref else None

    tmp_files: list[Path] = []
    try:
        portrait_png = _prepare_portrait_png(args.portrait, key)
        tmp_files.append(portrait_png)
        ref_images: list[tuple[str, Path]] = [(f"{key}_portrait.png", portrait_png)]
        scale_info = "none"
        if scale_ref_path is not None:
            scale_png, scale_sz, was_cropped = _prepare_scale_ref_png(scale_ref_path, key)
            tmp_files.append(scale_png)
            ref_images.append(("scale_ref.png", scale_png))
            scale_info = f"{scale_ref_path} -> {scale_sz[0]}x{scale_sz[1]} (cropped={was_cropped})"

        codex_prompt = _ensure_codex_preamble(prompt_text)
        openai_prompt = _strip_codex_preamble(prompt_text)

        if args.dry:
            sample_body, sample_ct = _build_openai_edits_multipart(
                model=OPENAI_IMAGE_MODELS[0],
                prompt=openai_prompt,
                quality=args.openai_quality,
                image_files=[(n, p.read_bytes()) for n, p in ref_images],
            )
            print(f"[DRY-RUN paint] key={key} provider={args.provider}")
            print(f"  portrait : {args.portrait} -> temp PNG ({portrait_png.stat().st_size:,} B)")
            print(f"  scale_ref: {scale_info}")
            print(f"  out_png  : {out_png}")
            print(f"  codex_bin: {_find_codex_bin() or 'MISSING'}")
            print(f"  openai   : key_available={_has_openai_api_key()} models={OPENAI_IMAGE_MODELS} quality={args.openai_quality} size={OPENAI_IMAGE_SIZE}")
            print(f"  payload  : {len(sample_body):,} bytes | {sample_ct}")
            print(f"  prompt   : codex={len(codex_prompt)} chars | openai={len(openai_prompt)} chars")
            return 0

        out_dir.mkdir(parents=True, exist_ok=True)
        fallback_reason: str | None = None
        provider_meta: dict | None = None
        painted_bytes: bytes | None = None

        if args.provider in ("auto", "codex"):
            res = _run_codex_exec(
                prompt=codex_prompt,
                images=[p for _, p in ref_images],
                work_dir=out_dir,
                log_path=codex_log,
                timeout_sec=args.timeout,
            )
            if res["ok"] and res["images"]:
                painted_bytes = res["images"][-1].read_bytes()
                provider_meta = {
                    "provider": "codex",
                    "model": "codex-image_gen",
                    "quality": "codex_default",
                    "size": "codex_default",
                    "elapsed_s": res["elapsed_s"],
                    "usage": res["usage"],
                    "thread_id": res["thread_id"],
                }
            else:
                fallback_reason = res["reason"] or "codex_no_image_produced"
                if args.provider == "codex":
                    raise RuntimeError(
                        f"Codex paint failed for {key} ({fallback_reason}); --provider codex disables fallback. See {codex_log}"
                    )
                print(
                    f"[FALLBACK] {key}: Codex failed ({fallback_reason}, {res['elapsed_s']}s) -> falling back to OpenAI /v1/images/edits...",
                    flush=True,
                )

        if painted_bytes is None:
            painted_bytes, provider_meta = _run_openai_image_edit(
                prompt=openai_prompt,
                image_paths=ref_images,
                quality=args.openai_quality,
            )

        _atomic_write_bytes(out_png, painted_bytes)
        sanity = inspect_painted_png(out_png)
        full_meta = {
            "key": key,
            **(provider_meta or {}),
            "fallback_reason": fallback_reason,
            "portrait": str(args.portrait),
            "scale_ref": str(scale_ref_path) if scale_ref_path else None,
            "prompt_file": str(args.prompt_file),
            "sanity": sanity,
            "ts": datetime.now(timezone.utc).isoformat(),
        }
        _atomic_write_text(meta_path, json.dumps(full_meta, indent=2, ensure_ascii=False) + "\n")

        warn_str = "OK" if not sanity["warnings"] else "WARN: " + ", ".join(sanity["warnings"])
        print(
            f"[PAINTED] {key} | provider={full_meta['provider']} ({full_meta['model']}, {full_meta['elapsed_s']}s) "
            f"| {sanity['width']}x{sanity['height']} | corners_transparent={sanity['transparent_corner_pct']}% "
            f"| fringe={sanity['fringe_ratio']} | {warn_str}",
            flush=True,
        )
        return 0
    finally:
        for tf in tmp_files:
            if tf.exists():
                try:
                    tf.unlink()
                except OSError:
                    pass


def _cmd_points_common(args: argparse.Namespace, is_boss: bool) -> int:
    key: str = args.key
    out_json: Path = args.out_json
    log_path = out_json.with_suffix(".codex.log")

    if out_json.exists() and not args.force and not args.dry:
        print(f"[SKIP] {key}: {out_json} already exists (pass --force to overwrite)")
        return 0

    tmp_png: Path | None = None
    try:
        vision_png, (w, h) = _prepare_vision_png(args.image, key)
        if vision_png != args.image:
            tmp_png = vision_png

        prompt = (BOSS_POINTS_PROMPT if is_boss else POINTS_PROMPT).format(w=w, h=h)
        vision_models = (args.openai_vision_model,) + tuple(
            m for m in OPENAI_VISION_MODELS if m != args.openai_vision_model
        )

        if args.dry:
            kind = "boss-points" if is_boss else "points"
            print(f"[DRY-RUN {kind}] key={key} provider={args.provider}")
            print(f"  image    : {args.image} ({w}x{h})")
            print(f"  out_json : {out_json}")
            print(f"  codex_bin: {_find_codex_bin() or 'MISSING'}")
            print(f"  openai   : key_available={_has_openai_api_key()} models={vision_models}")
            return 0

        fallback_reason: str | None = None
        parsed: dict | None = None
        used_provider = ""
        used_model = ""
        elapsed = 0.0

        if args.provider in ("auto", "codex"):
            res = _run_codex_exec(
                prompt=prompt,
                images=[vision_png],
                work_dir=out_json.parent,
                log_path=log_path,
                timeout_sec=args.timeout,
            )
            if res["ok"] and res["text"]:
                try:
                    cand = _extract_json_object(res["text"])
                    errs = _validate_boss_points(cand, w, h) if is_boss else _validate_fighter_points(cand, w, h)
                    if not errs:
                        parsed = cand
                        used_provider = "codex"
                        used_model = "codex-vision"
                        elapsed = res["elapsed_s"]
                    else:
                        fallback_reason = "codex_invalid_points:" + ";".join(errs)
                except Exception as exc:
                    fallback_reason = f"codex_parse_error:{exc}"
            else:
                fallback_reason = res["reason"] or "codex_empty_reply"

            if parsed is None:
                if args.provider == "codex":
                    raise RuntimeError(f"Codex points failed for {key} ({fallback_reason}). See {log_path}")
                print(
                    f"[FALLBACK] {key} points: Codex failed ({fallback_reason}) -> OpenAI vision API...",
                    flush=True,
                )

        if parsed is None:
            cand, vmeta = _run_openai_vision_json(prompt=prompt, png_path=vision_png, models=vision_models)
            errs = _validate_boss_points(cand, w, h) if is_boss else _validate_fighter_points(cand, w, h)
            if errs:
                raise RuntimeError(f"OpenAI vision points validation failed for {key}: {errs} | raw={cand}")
            parsed = cand
            used_provider = vmeta["provider"]
            used_model = vmeta["model"]
            elapsed = vmeta["elapsed_s"]

        _atomic_write_text(out_json, json.dumps(parsed, indent=2, ensure_ascii=False) + "\n")
        kind = "BOSS-POINTS" if is_boss else "POINTS"
        print(
            f"[{kind}] {key} | provider={used_provider} ({used_model}, {elapsed}s) | {w}x{h} -> {out_json}",
            flush=True,
        )
        return 0
    finally:
        if tmp_png is not None and tmp_png.exists():
            try:
                tmp_png.unlink()
            except OSError:
                pass


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Swarm-safe Living Fighters painter & vision point reader with Codex -> OpenAI API fallback."
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_paint = sub.add_parser("paint", help="Paint one character sprite with portrait + scale-ref.")
    p_paint.add_argument("--key", required=True, help="Character or preset key (used for output filenames).")
    p_paint.add_argument("--portrait", required=True, type=Path, help="Canonical portrait image (Image 1).")
    p_paint.add_argument("--prompt-file", required=True, type=Path, help="Hand-authored character prompt file.")
    p_paint.add_argument("--out-dir", required=True, type=Path, help="Output directory for <key>.png & <key>-meta.json.")
    p_paint.add_argument(
        "--scale-ref",
        default=str(DEFAULT_SCALE_REF),
        help=f"Scale/lighting reference fighter image (Image 2), or 'none'. Default: {DEFAULT_SCALE_REF}",
    )
    p_paint.add_argument("--provider", choices=("auto", "codex", "openai"), default="auto")
    p_paint.add_argument("--openai-quality", choices=("low", "medium"), default="low")
    p_paint.add_argument("--timeout", type=int, default=560, help="Codex timeout in seconds.")
    p_paint.add_argument("--overwrite", action="store_true", help="Repaint even if <out-dir>/<key>.png exists.")
    p_paint.add_argument("--dry", action="store_true", help="Validate inputs and OpenAI multipart payload without API calls.")

    for name, help_txt in (
        ("points", "Read 10-landmark humanoid rig points JSON for a painted fighter."),
        ("boss-points", "Read 5-landmark boss/spirit-beast points JSON for a 1024x1536 portrait."),
    ):
        p_pts = sub.add_parser(name, help=help_txt)
        p_pts.add_argument("--key", required=True, help="Character / boss key.")
        p_pts.add_argument("--image", required=True, type=Path, help="Painted fighter PNG or boss/beast WebP/PNG.")
        p_pts.add_argument("--out-json", required=True, type=Path, help="Destination points JSON path.")
        p_pts.add_argument("--provider", choices=("auto", "codex", "openai"), default="auto")
        p_pts.add_argument("--openai-vision-model", default=OPENAI_VISION_MODELS[0])
        p_pts.add_argument("--timeout", type=int, default=240)
        p_pts.add_argument("--force", action="store_true", help="Re-read points even if --out-json exists.")
        p_pts.add_argument("--dry", action="store_true", help="Validate inputs without API calls.")

    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    if args.cmd == "paint":
        return cmd_paint(args)
    if args.cmd == "points":
        return _cmd_points_common(args, is_boss=False)
    if args.cmd == "boss-points":
        return _cmd_points_common(args, is_boss=True)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
