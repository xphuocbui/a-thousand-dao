#!/usr/bin/env python3
"""Deterministic, cost-guarded multimodal Gemini UI visual QA sweeper for Ten Thousand Daos.

Scans rendered Godot UI screenshots (e.g., `production/qa/evidence/` or `--shots` capture
folders at 1280x720 / 1920x1080, VI & EN), audits them against a *Ten Thousand Daos* visual
rubric via the Gemini Batch API (default, 50% off) or Live API, and generates a filtered
HTML visual triage gallery + Markdown/JSON report showing ONLY flagged screens (`P0 -> P1 -> P2`)
by default.

Subcommands:
    plan     Inventory images, compute token + Batch/Live USD/EUR estimates, write `<out>/plan.json`,
             and exit 0 with ZERO API calls.
    run      Same dry-run planner by default; pass `--confirm-spend` to submit a Batch job
             (`--mode batch`, default) or execute immediate Live API calls (`--mode live`).
    status   Inspect the current state of a submitted Gemini Batch job (`--job <batch_name>`).
    collect  Download and parse a finished Gemini Batch job, update `<out>/cache.json`, and
             write `<out>/report.json`, `<out>/report.md`, and `<out>/report.html`.
    render   Re-render `report.md` and `report.html` offline from an existing `report.json` or
             `cache.json` with ZERO API calls.

Runs with pure Python 3 stdlib + Pillow (`PIL`) under `python -I`. `google.genai` is imported
lazily only when making actual API calls (`run --confirm-spend`, `status`, `collect`).
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import datetime as dt
import fnmatch
import hashlib
import html
import io
import json
import math
import os
import re
import sys
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path
from typing import Any, Iterable

from PIL import Image

# ---------------------------------------------------------------------------
# Constants & Configuration
# ---------------------------------------------------------------------------

SCRIPT_VERSION = "1.0.0"
PROMPT_VERSION = "ttd-visual-qa-v1"
CACHE_SCHEMA_VERSION = 1

DEFAULT_SRC = Path("production/qa/evidence")
DEFAULT_OUT = Path("build/qa-visual")
DEFAULT_MODEL = "gemini-4-hydrogen"
DEFAULT_MAX_EDGE = 1280
DEFAULT_UPLOAD_FORMAT = "webp"
DEFAULT_THINKING_LEVEL = "low"
VALID_THINKING_LEVELS: tuple[str, ...] = ("minimal", "low", "medium", "high", "xhigh")
THINKING_OUTPUT_MULTIPLIERS: dict[str, float] = {
    "minimal": 1.0,
    "low": 1.35,
    "medium": 1.85,
    "high": 2.5,
    "xhigh": 3.5,
}
DEFAULT_EUR_PER_USD = 0.92
# Thinking models (e.g. gemini-4-hydrogen / gemini-3.8-flash) share max_output_tokens across
# internal thought tokens and the final JSON payload; 8192 prevents MAX_TOKENS JSON truncation.
DEFAULT_MAX_OUTPUT_TOKENS = 8192
DEFAULT_EST_OUTPUT_TOKENS = 250
MAX_FINDINGS_PER_SCREEN = 8

SUPPORTED_IMAGE_EXTENSIONS: frozenset[str] = frozenset({".png", ".webp", ".jpg", ".jpeg"})

SEVERITY_ORDER: dict[str, int] = {
    "P0": 0,
    "P1": 1,
    "P2": 2,
    "ERROR": 3,
    "NONE": 4,
}
VALID_FINDING_SEVERITIES: tuple[str, ...] = ("P0", "P1", "P2")

DEFECT_CATEGORIES: tuple[str, ...] = (
    "text_clip_or_overflow",
    "diacritic_clip",
    "widget_overlap",
    "placeholder_art",
    "raw_l10n_or_debug_token",
    "contrast_or_readability",
    "crop_or_alignment",
)

CATEGORY_LABELS: dict[str, str] = {
    "text_clip_or_overflow": "Text Clip / Overflow",
    "diacritic_clip": "VI Diacritic Clip",
    "widget_overlap": "Widget Overlap",
    "placeholder_art": "Placeholder Art",
    "raw_l10n_or_debug_token": "Raw L10n / Debug Token",
    "contrast_or_readability": "Contrast / Readability",
    "crop_or_alignment": "Crop / Alignment",
}

# Verified Dec 2026 Live API pricing (USD per 1M tokens). Batch API is 50% off.
# Unknown models fall back to DEFAULT_MODEL pricing with a warning in the plan.
MODEL_PRICING_LIVE_USD_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-carbon": (4.00, 20.00),
    "gemini-4-hydrogen": (1.50, 7.50),
    "gemini-3.8-flash": (0.75, 3.75),  # intro through 2026-12-31; $1.50/$7.50 standard from 2027-01-01
    "gemini-3.8-flash-lite": (0.25, 1.25),
    "gemini-4-neon": (4.00, 20.00),  # conservative frontier fallback
}
BATCH_DISCOUNT_MULTIPLIER = 0.50

# Gemini Developer API Files upload soft warning threshold (~1.5 GB of 2 GB limit).
JSONL_WARN_BYTES = int(1.5 * 1024 * 1024 * 1024)

# ---------------------------------------------------------------------------
# Visual QA Rubric & Structured Output Schema
# ---------------------------------------------------------------------------

SYSTEM_PROMPT = """\
You are a meticulous visual QA auditor for the PC cultivation grand-strategy RPG \
*Ten Thousand Daos* (Vạn Đạo), built in Godot 4.

Visual identity & expected aesthetic:
- Carved dark hardwood & antique brass UI frames, parchment/paper inlays, painted xuanhuan \
portraits, icons, and campaign map layers.
- Supports both Vietnamese (with full stacked diacritics such as ệ, ẩ, ộ, ử, ế, ỡ, ự, ằ) \
and English UI typography.
- Intentional design elements (NOT defects): decorative wood/brass borders, ornate frames, \
painted map terrain, subtle vignette, or dark warm parchment styling that remains clearly legible.

Your job is to inspect ONE UI screenshot and detect genuine visual or layout defects across \
these exact 7 categories:
1. text_clip_or_overflow: Truncated labels, text cut off mid-word/mid-character, text bleeding \
outside its panel/button/tooltip border, or awkward ellipsis cutting essential text.
2. diacritic_clip: Vietnamese tone/vowel diacritics (e.g. ệ, ẩ, ộ, ử, ế, ỡ, ự, ằ, Ẩ, Ệ) \
clipped at the top or bottom of a line, button, tab, header, or table row.
3. widget_overlap: Buttons, tooltips, icons, headers, badges, scrollbars, or panels colliding \
or obscuring each other unintentionally.
4. placeholder_art: Magenta/striped PlaceholderArt boxes (often labeled PLACEHOLDER), missing \
icon/portrait frames, or obviously unrendered solid-color fallback boxes.
5. raw_l10n_or_debug_token: Visible localization keys (ui.*, l10n.*, [MISSING:...]), TODO, \
raw format tokens ({name}, {0}, %s), debug overlays that do not belong in player UI, or broken \
tofu/missing glyphs (□).
6. contrast_or_readability: Unreadable dark text on dark wood, washed-out gold/cream text on \
bright paper, or text rendered too dim/small to read comfortably at desktop viewing distance.
7. crop_or_alignment: Badly cropped portrait face/head/medallion, misaligned table columns or \
progress bars, visibly off-center icons/headers, or broken panel padding/margins.

Severity calibration:
- P0 (Blocker): Unusable or blatantly broken UI — severe overlap hiding controls, magenta \
PlaceholderArt in live UI, raw l10n/debug tokens, illegible contrast failure, or clipped \
primary headings/key numbers.
- P1 (Major): Clear visible defect — clipped Vietnamese diacritics, text touching or bleeding \
past a button/panel edge, cropped portrait face, misaligned columns/controls.
- P2 (Minor): Subtle polish issue — cramped padding, slight icon/label misalignment, mild \
contrast dip on secondary metadata text.

Strict accuracy rules:
- Report ONLY defects clearly visible in the screenshot. Do NOT invent or speculate about \
hidden elements or off-screen content.
- If the screenshot is clean, legible, properly aligned, and free of real defects, return \
verdict="PASS", max_severity="NONE", and findings=[].
- Report at most 8 distinct defects per screen, prioritized by severity (P0 -> P1 -> P2). \
Group repeated identical defects in the same region into one finding.
- Keep each description and suggested_fix concise (1 short sentence each), citing the exact \
visual region (e.g., "top-right resource bar", "left panel tab 2 label", "center portrait frame").
- Return ONLY valid JSON matching the requested schema.
"""

USER_PROMPT_TEMPLATE = """\
Audit this rendered UI screenshot from *Ten Thousand Daos*.
File: {rel_path}
Original resolution: {orig_width}x{orig_height}

Return a single JSON object with:
- image_path: "{rel_path}"
- verdict: "PASS" if there are zero real defects, otherwise "FLAGGED"
- max_severity: "NONE" if PASS, otherwise the highest severity among findings ("P0", "P1", or "P2")
- findings: array of at most {max_findings} distinct defect objects prioritized P0 -> P1 -> P2 (empty array [] if PASS), each with:
  - severity: "P0" | "P1" | "P2"
  - category: one of [text_clip_or_overflow, diacritic_clip, widget_overlap, placeholder_art, \
raw_l10n_or_debug_token, contrast_or_readability, crop_or_alignment]
  - region: short location phrase on screen
  - description: concise 1-sentence description of the visible defect (quote clipped/raw text if legible)
  - suggested_fix: concise 1-sentence UI/layout/font/art fix
"""

RESPONSE_JSON_SCHEMA: dict[str, Any] = {
    "type": "object",
    "properties": {
        "image_path": {"type": "string"},
        "verdict": {"type": "string", "enum": ["PASS", "FLAGGED"]},
        "max_severity": {"type": "string", "enum": ["NONE", "P0", "P1", "P2"]},
        "findings": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "severity": {"type": "string", "enum": ["P0", "P1", "P2"]},
                    "category": {"type": "string", "enum": list(DEFECT_CATEGORIES)},
                    "region": {"type": "string"},
                    "description": {"type": "string"},
                    "suggested_fix": {"type": "string"},
                },
                "required": ["severity", "category", "region", "description", "suggested_fix"],
            },
        },
    },
    "required": ["image_path", "verdict", "max_severity", "findings"],
}

# ---------------------------------------------------------------------------
# Data Structures
# ---------------------------------------------------------------------------


@dataclass
class ImageItem:
    """Discovered screenshot metadata prior to upload."""

    abs_path: str
    rel_path: str
    sha256: str
    file_bytes: int
    orig_width: int
    orig_height: int
    sent_width: int
    sent_height: int
    est_image_tokens: int
    est_prompt_tokens: int
    est_output_tokens: int
    est_upload_bytes: int
    cached: bool = False


@dataclass
class AuditFinding:
    """Single visual defect reported on a screenshot."""

    severity: str
    category: str
    region: str
    description: str
    suggested_fix: str


@dataclass
class AuditResult:
    """Normalized visual QA audit outcome for one screenshot."""

    image_path: str
    abs_path: str
    verdict: str  # "PASS" | "FLAGGED" | "ERROR"
    max_severity: str  # "NONE" | "P0" | "P1" | "P2" | "ERROR"
    findings: list[AuditFinding] = field(default_factory=list)
    sha256: str = ""
    orig_width: int = 0
    orig_height: int = 0
    model: str = ""
    from_cache: bool = False
    error: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "image_path": self.image_path,
            "abs_path": self.abs_path,
            "verdict": self.verdict,
            "max_severity": self.max_severity,
            "findings": [asdict(f) for f in self.findings],
            "sha256": self.sha256,
            "orig_width": self.orig_width,
            "orig_height": self.orig_height,
            "model": self.model,
            "from_cache": self.from_cache,
            "error": self.error,
        }


# ---------------------------------------------------------------------------
# Environment & API Key Helpers
# ---------------------------------------------------------------------------


def configure_stdio() -> None:
    """Ensure UTF-8 console output on Windows so Vietnamese text prints cleanly."""
    for stream in (sys.stdout, sys.stderr):
        reconf = getattr(stream, "reconfigure", None)
        if callable(reconf):
            try:
                reconf(encoding="utf-8", errors="replace")
            except Exception:
                pass


def resolve_gemini_api_key() -> str:
    """Resolve `GEMINI_API_KEY` from `os.environ` or Windows `HKCU\\Environment` fallback."""
    env_val = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_val:
        return env_val

    if os.name == "nt":
        try:
            import winreg  # type: ignore[import-not-found]

            reg_locations = (
                (winreg.HKEY_CURRENT_USER, r"Environment"),
                (
                    winreg.HKEY_LOCAL_MACHINE,
                    r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment",
                ),
            )
            for hive, subkey in reg_locations:
                try:
                    with winreg.OpenKey(hive, subkey) as kh:
                        val, _ = winreg.QueryValueEx(kh, "GEMINI_API_KEY")
                        if isinstance(val, str) and val.strip():
                            return val.strip()
                except OSError:
                    continue
        except ImportError:
            pass

    raise RuntimeError(
        "GEMINI_API_KEY was not found in environment variables or Windows HKCU\\Environment."
    )


def create_genai_client() -> tuple[Any, Any]:
    """Lazily import `google.genai` and return `(client, types)`."""
    api_key = resolve_gemini_api_key()
    try:
        from google import genai
        from google.genai import types
    except ImportError as exc:
        raise RuntimeError(
            "google-genai package is not installed in this Python environment. "
            "Install `google-genai` before running API commands."
        ) from exc

    client = genai.Client(api_key=api_key)
    return client, types


# ---------------------------------------------------------------------------
# Scanning, Hashing, Image Sizing & Token/Cost Estimation
# ---------------------------------------------------------------------------


def compute_sha256(path: Path) -> str:
    """Return hex SHA-256 digest of raw image file bytes."""
    h = hashlib.sha256()
    with path.open("rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def compute_scaled_dimensions(width: int, height: int, max_edge: int) -> tuple[int, int]:
    """Compute resized `(w, h)` preserving aspect ratio if `max_edge > 0`."""
    if max_edge <= 0 or width <= 0 or height <= 0:
        return width, height
    longest = max(width, height)
    if longest <= max_edge:
        return width, height
    scale = max_edge / float(longest)
    new_w = max(1, int(round(width * scale)))
    new_h = max(1, int(round(height * scale)))
    return new_w, new_h


def estimate_image_tokens(width: int, height: int) -> int:
    """Estimate Gemini multimodal vision tokens for an image of `(width, height)`.

    Gemini vision encodes images <=384px on both axes as a single 258-token tile;
    larger images are tiled into 768x768 chunks at 258 tokens per tile.
    """
    if width <= 0 or height <= 0:
        return 258
    if width <= 384 and height <= 384:
        return 258
    tiles_x = max(1, math.ceil(width / 768.0))
    tiles_y = max(1, math.ceil(height / 768.0))
    return tiles_x * tiles_y * 258


def estimate_text_tokens(text: str) -> int:
    """Conservative ~4 chars/token estimate for prompt text."""
    return max(1, math.ceil(len(text) / 4.0))


def estimate_upload_bytes(
    file_bytes: int,
    orig_w: int,
    orig_h: int,
    sent_w: int,
    sent_h: int,
    upload_format: str,
) -> int:
    """Rough payload byte estimate per image (pre-base64) for JSONL size budgeting."""
    orig_pixels = max(1, orig_w * orig_h)
    sent_pixels = max(1, sent_w * sent_h)
    area_ratio = min(1.0, sent_pixels / float(orig_pixels))
    est = int(file_bytes * max(0.25, area_ratio))
    if upload_format == "webp":
        est = int(est * 0.35)
    return max(4096, est)


def _matches_any_glob(rel_posix: str, filename: str, patterns: Iterable[str]) -> bool:
    rel_l = rel_posix.lower()
    name_l = filename.lower()
    for pat in patterns:
        p = pat.strip().lower()
        if not p:
            continue
        if fnmatch.fnmatchcase(name_l, p) or fnmatch.fnmatchcase(rel_l, p):
            return True
    return False


def discover_images(
    src: Path,
    include_globs: list[str] | None = None,
    exclude_globs: list[str] | None = None,
    limit: int | None = None,
) -> list[tuple[Path, str]]:
    """Discover matching image files recursively from `src` (file or directory).

    Returns a deterministically sorted list of `(absolute_path, rel_posix_path)`.
    """
    resolved_src = src.resolve()
    if not resolved_src.exists():
        raise FileNotFoundError(f"Source path does not exist: {src}")

    inc = [g for g in (include_globs or []) if g and g.strip()]
    exc = [g for g in (exclude_globs or []) if g and g.strip()]

    candidates: list[tuple[Path, str]] = []
    if resolved_src.is_file():
        if resolved_src.suffix.lower() not in SUPPORTED_IMAGE_EXTENSIONS:
            raise ValueError(
                f"Unsupported image extension '{resolved_src.suffix}' for {src}. "
                f"Supported: {sorted(SUPPORTED_IMAGE_EXTENSIONS)}"
            )
        rel = _friendly_rel_path(resolved_src, base_dir=resolved_src.parent)
        if (not inc or _matches_any_glob(rel, resolved_src.name, inc)) and not (
            exc and _matches_any_glob(rel, resolved_src.name, exc)
        ):
            candidates.append((resolved_src, rel))
    else:
        for path in resolved_src.rglob("*"):
            if not path.is_file():
                continue
            if path.suffix.lower() not in SUPPORTED_IMAGE_EXTENSIONS:
                continue
            rel = path.relative_to(resolved_src).as_posix()
            if inc and not _matches_any_glob(rel, path.name, inc):
                continue
            if exc and _matches_any_glob(rel, path.name, exc):
                continue
            candidates.append((path, rel))

    candidates.sort(key=lambda pair: pair[1].lower())
    if limit is not None and limit >= 0:
        candidates = candidates[:limit]
    return candidates


def _friendly_rel_path(path: Path, base_dir: Path | None = None) -> str:
    """Return repo-relative POSIX path if under cwd, else relative to base_dir or filename."""
    try:
        return path.resolve().relative_to(Path.cwd().resolve()).as_posix()
    except ValueError:
        if base_dir is not None:
            try:
                return path.resolve().relative_to(base_dir.resolve()).as_posix()
            except ValueError:
                pass
        return path.name


def format_user_prompt(rel_path: str, orig_width: int, orig_height: int) -> str:
    return USER_PROMPT_TEMPLATE.format(
        rel_path=rel_path,
        orig_width=orig_width,
        orig_height=orig_height,
        max_findings=MAX_FINDINGS_PER_SCREEN,
    )


def prepare_image_for_upload(
    abs_path: Path,
    max_edge: int = DEFAULT_MAX_EDGE,
    upload_format: str = DEFAULT_UPLOAD_FORMAT,
) -> tuple[bytes, str, tuple[int, int], tuple[int, int]]:
    """Read and optionally downscale an image IN MEMORY for API upload.

    NEVER modifies the original image on disk.
    Returns `(image_bytes, mime_type, (orig_w, orig_h), (sent_w, sent_h))`.
    """
    fmt = upload_format.lower()
    if fmt not in {"png", "webp"}:
        raise ValueError(f"Unsupported upload format '{upload_format}' (use 'png' or 'webp').")

    with Image.open(abs_path) as im:
        orig_w, orig_h = im.size
        needs_resize = max_edge > 0 and max(orig_w, orig_h) > max_edge

        # Fast path: original PNG already within max_edge -> send raw bytes verbatim.
        if fmt == "png" and not needs_resize and abs_path.suffix.lower() == ".png":
            return abs_path.read_bytes(), "image/png", (orig_w, orig_h), (orig_w, orig_h)

        # Convert palette/alpha cleanly to RGB so opaque screenshots stay compact and uniform.
        if im.mode in ("RGBA", "LA") or (im.mode == "P" and "transparency" in im.info):
            rgba = im.convert("RGBA")
            bg = Image.new("RGB", rgba.size, (18, 16, 14))
            bg.paste(rgba, mask=rgba.split()[-1])
            work = bg
        else:
            work = im.convert("RGB")

        if needs_resize:
            sent_w, sent_h = compute_scaled_dimensions(orig_w, orig_h, max_edge)
            work = work.resize((sent_w, sent_h), Image.Resampling.LANCZOS)
        else:
            sent_w, sent_h = orig_w, orig_h

        buf = io.BytesIO()
        if fmt == "png":
            work.save(buf, format="PNG", optimize=True)
            mime_type = "image/png"
        else:
            work.save(buf, format="WEBP", quality=94, method=4)
            mime_type = "image/webp"
        return buf.getvalue(), mime_type, (orig_w, orig_h), (sent_w, sent_h)


# ---------------------------------------------------------------------------
# SHA-256 Cache Management
# ---------------------------------------------------------------------------


def cache_key_for(sha256: str, model: str, prompt_version: str = PROMPT_VERSION) -> str:
    return f"{sha256}|{model}|{prompt_version}"


def load_cache(cache_path: Path) -> dict[str, Any]:
    """Load `<out>/cache.json`, returning an empty cache structure if absent."""
    if not cache_path.exists():
        return {
            "schema_version": CACHE_SCHEMA_VERSION,
            "prompt_version": PROMPT_VERSION,
            "entries": {},
        }
    try:
        data = json.loads(cache_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"[warn] Could not read cache {cache_path}: {exc}; starting fresh.", file=sys.stderr)
        return {
            "schema_version": CACHE_SCHEMA_VERSION,
            "prompt_version": PROMPT_VERSION,
            "entries": {},
        }
    if not isinstance(data, dict) or not isinstance(data.get("entries"), dict):
        return {
            "schema_version": CACHE_SCHEMA_VERSION,
            "prompt_version": PROMPT_VERSION,
            "entries": {},
        }
    return data


def save_cache(cache_path: Path, cache_data: dict[str, Any]) -> None:
    """Atomically write `<out>/cache.json`."""
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = cache_path.with_suffix(".json.tmp")
    tmp_path.write_text(
        json.dumps(cache_data, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    tmp_path.replace(cache_path)


def lookup_cached_result(
    cache_data: dict[str, Any],
    sha256: str,
    model: str,
    rel_path: str,
    abs_path: str,
    orig_width: int,
    orig_height: int,
) -> AuditResult | None:
    """Look up a previously audited result for identical bytes + model + prompt_version."""
    entries = cache_data.get("entries", {})
    key = cache_key_for(sha256, model, PROMPT_VERSION)
    entry = entries.get(key)
    # Also support plain sha256 keys if present with matching model + prompt_version.
    if entry is None:
        raw_entry = entries.get(sha256)
        if (
            isinstance(raw_entry, dict)
            and raw_entry.get("model") == model
            and raw_entry.get("prompt_version") == PROMPT_VERSION
        ):
            entry = raw_entry
    if not isinstance(entry, dict):
        return None
    raw_res = entry.get("result")
    if not isinstance(raw_res, dict):
        return None
    if raw_res.get("verdict") == "ERROR":
        return None

    res = normalize_result(
        raw_res,
        rel_path=rel_path,
        abs_path=abs_path,
        sha256=sha256,
        orig_width=orig_width,
        orig_height=orig_height,
        model=model,
        from_cache=True,
    )
    return res


def update_cache_with_results(cache_data: dict[str, Any], results: Iterable[AuditResult]) -> int:
    """Insert successful audit results into `cache_data` in place. Returns count updated."""
    entries = cache_data.setdefault("entries", {})
    now_iso = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")
    updated = 0
    for res in results:
        if res.verdict == "ERROR" or not res.sha256:
            continue
        model = res.model or DEFAULT_MODEL
        key = cache_key_for(res.sha256, model, PROMPT_VERSION)
        entries[key] = {
            "sha256": res.sha256,
            "model": model,
            "prompt_version": PROMPT_VERSION,
            "audited_at": now_iso,
            "last_image_path": res.image_path,
            "result": {
                "image_path": res.image_path,
                "verdict": res.verdict,
                "max_severity": res.max_severity,
                "findings": [asdict(f) for f in res.findings],
            },
        }
        updated += 1
    cache_data["schema_version"] = CACHE_SCHEMA_VERSION
    cache_data["prompt_version"] = PROMPT_VERSION
    return updated


# ---------------------------------------------------------------------------
# Planning & Cost Estimation
# ---------------------------------------------------------------------------


def lookup_model_pricing(model: str) -> tuple[float, float, bool]:
    """Return `(live_in_per_1m, live_out_per_1m, exact_match)` in USD."""
    clean = model.removeprefix("models/").strip()
    if clean in MODEL_PRICING_LIVE_USD_PER_1M:
        in_p, out_p = MODEL_PRICING_LIVE_USD_PER_1M[clean]
        return in_p, out_p, True
    for known, prices in sorted(
        MODEL_PRICING_LIVE_USD_PER_1M.items(), key=lambda kv: -len(kv[0])
    ):
        if clean.startswith(known):
            return prices[0], prices[1], True
    in_p, out_p = MODEL_PRICING_LIVE_USD_PER_1M[DEFAULT_MODEL]
    return in_p, out_p, False


def build_plan(
    src: Path,
    out_dir: Path,
    model: str = DEFAULT_MODEL,
    mode: str = "batch",
    max_edge: int = DEFAULT_MAX_EDGE,
    upload_format: str = DEFAULT_UPLOAD_FORMAT,
    include_globs: list[str] | None = None,
    exclude_globs: list[str] | None = None,
    changed_only: bool = False,
    limit: int | None = None,
    eur_per_usd: float = DEFAULT_EUR_PER_USD,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> tuple[dict[str, Any], list[ImageItem], list[AuditResult]]:
    """Inventory matching screenshots, check cache, and compute cost estimates with ZERO API calls."""
    thinking_level = thinking_level.strip().lower()
    if thinking_level not in VALID_THINKING_LEVELS:
        raise ValueError(
            f"Unsupported thinking_level {thinking_level!r}; valid: {', '.join(VALID_THINKING_LEVELS)}"
        )
    discovered = discover_images(
        src=src,
        include_globs=include_globs,
        exclude_globs=exclude_globs,
        limit=limit,
    )
    cache_path = out_dir / "cache.json"
    cache_data = load_cache(cache_path) if changed_only else {"entries": {}}

    sys_tokens = estimate_text_tokens(SYSTEM_PROMPT)
    items: list[ImageItem] = []
    cached_results: list[AuditResult] = []
    resolutions: dict[str, int] = {}

    for abs_path, rel_path in discovered:
        stat_size = abs_path.stat().st_size
        with Image.open(abs_path) as im:
            orig_w, orig_h = im.size
        sent_w, sent_h = compute_scaled_dimensions(orig_w, orig_h, max_edge)
        res_key = f"{orig_w}x{orig_h}"
        resolutions[res_key] = resolutions.get(res_key, 0) + 1

        sha = compute_sha256(abs_path)
        user_prompt = format_user_prompt(rel_path, orig_w, orig_h)
        est_img_tok = estimate_image_tokens(sent_w, sent_h)
        est_txt_tok = sys_tokens + estimate_text_tokens(user_prompt)
        est_up_bytes = estimate_upload_bytes(
            stat_size, orig_w, orig_h, sent_w, sent_h, upload_format
        )

        hit: AuditResult | None = None
        if changed_only:
            hit = lookup_cached_result(
                cache_data=cache_data,
                sha256=sha,
                model=model,
                rel_path=rel_path,
                abs_path=str(abs_path),
                orig_width=orig_w,
                orig_height=orig_h,
            )

        is_cached = hit is not None
        if hit is not None:
            cached_results.append(hit)

        items.append(
            ImageItem(
                abs_path=str(abs_path),
                rel_path=rel_path,
                sha256=sha,
                file_bytes=stat_size,
                orig_width=orig_w,
                orig_height=orig_h,
                sent_width=sent_w,
                sent_height=sent_h,
                est_image_tokens=est_img_tok,
                est_prompt_tokens=est_txt_tok,
                est_output_tokens=DEFAULT_EST_OUTPUT_TOKENS,
                est_upload_bytes=est_up_bytes,
                cached=is_cached,
            )
        )

    pending = [it for it in items if not it.cached]
    total_img_tokens = sum(it.est_image_tokens for it in pending)
    total_prompt_tokens = sum(it.est_prompt_tokens for it in pending)
    total_input_tokens = total_img_tokens + total_prompt_tokens
    total_visible_output_tokens = sum(it.est_output_tokens for it in pending)
    thinking_mult = THINKING_OUTPUT_MULTIPLIERS.get(
        thinking_level, THINKING_OUTPUT_MULTIPLIERS[DEFAULT_THINKING_LEVEL]
    )
    total_thinking_tokens = max(
        0, int(round(total_visible_output_tokens * (thinking_mult - 1.0)))
    )
    total_output_tokens = total_visible_output_tokens + total_thinking_tokens

    # Base64 expands binary by ~4/3 plus ~1.8 KB JSON framing per line.
    est_jsonl_bytes = sum(int(it.est_upload_bytes * 1.34) + 1800 for it in pending)

    live_in_rate, live_out_rate, exact_pricing = lookup_model_pricing(model)
    live_usd = (
        (total_input_tokens / 1_000_000.0) * live_in_rate
        + (total_output_tokens / 1_000_000.0) * live_out_rate
    )
    batch_usd = live_usd * BATCH_DISCOUNT_MULTIPLIER
    live_eur = live_usd * eur_per_usd
    batch_eur = batch_usd * eur_per_usd

    plan_doc: dict[str, Any] = {
        "schema_version": 1,
        "script_version": SCRIPT_VERSION,
        "prompt_version": PROMPT_VERSION,
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "source": str(src),
        "out_dir": str(out_dir),
        "mode": mode,
        "model": model,
        "thinking_level": thinking_level,
        "thinking_output_multiplier": thinking_mult,
        "max_edge": max_edge,
        "upload_format": upload_format,
        "include_globs": include_globs or [],
        "exclude_globs": exclude_globs or [],
        "changed_only": changed_only,
        "limit": limit,
        "counts": {
            "discovered": len(items),
            "cached_skipped": len(cached_results),
            "pending_api_calls": len(pending),
        },
        "resolutions": dict(sorted(resolutions.items(), key=lambda kv: (-kv[1], kv[0]))),
        "tokens": {
            "image_input_tokens": total_img_tokens,
            "text_input_tokens": total_prompt_tokens,
            "total_input_tokens": total_input_tokens,
            "est_visible_output_tokens": total_visible_output_tokens,
            "est_thinking_tokens": total_thinking_tokens,
            "est_output_tokens": total_output_tokens,
        },
        "payload": {
            "est_jsonl_bytes": est_jsonl_bytes,
            "est_jsonl_mb": round(est_jsonl_bytes / (1024.0 * 1024.0), 2),
            "exceeds_soft_warn_limit": est_jsonl_bytes > JSONL_WARN_BYTES,
        },
        "cost_estimate": {
            "pricing_exact_match": exact_pricing,
            "live_input_usd_per_1m": live_in_rate,
            "live_output_usd_per_1m": live_out_rate,
            "eur_per_usd": eur_per_usd,
            "batch_usd": round(batch_usd, 6),
            "batch_eur": round(batch_eur, 6),
            "live_usd": round(live_usd, 6),
            "live_eur": round(live_eur, 6),
            "selected_mode_usd": round(batch_usd if mode == "batch" else live_usd, 6),
            "selected_mode_eur": round(batch_eur if mode == "batch" else live_eur, 6),
        },
        "images": [asdict(it) for it in items],
    }
    return plan_doc, items, cached_results


def print_plan_summary(plan_doc: dict[str, Any], plan_path: Path) -> None:
    """Print a concise, readable summary of the dry-run plan and cost guard."""
    c = plan_doc["counts"]
    tok = plan_doc["tokens"]
    cost = plan_doc["cost_estimate"]
    payload = plan_doc["payload"]

    print("=== Ten Thousand Daos — Gemini Visual QA Plan ===")
    print(f"Source        : {plan_doc['source']}")
    print(
        f"Model / Mode  : {plan_doc['model']} ({plan_doc['mode']}) | "
        f"thinking={plan_doc.get('thinking_level', DEFAULT_THINKING_LEVEL)} "
        f"({plan_doc.get('thinking_output_multiplier', 1.0):.2f}x)"
    )
    print(f"Upload Resize : max-edge={plan_doc['max_edge']}px, format={plan_doc['upload_format']}")
    print(
        f"Screenshots   : {c['discovered']} discovered | "
        f"{c['cached_skipped']} cached (skipped) | "
        f"{c['pending_api_calls']} pending API calls"
    )
    if plan_doc["resolutions"]:
        top_res = ", ".join(f"{k} ({v})" for k, v in list(plan_doc["resolutions"].items())[:6])
        print(f"Resolutions   : {top_res}")
    print(
        f"Est. Tokens   : {tok['total_input_tokens']:,} input "
        f"({tok['image_input_tokens']:,} image + {tok['text_input_tokens']:,} text) | "
        f"{tok['est_visible_output_tokens']:,} visible output + "
        f"{tok['est_thinking_tokens']:,} est. thinking = "
        f"{tok['est_output_tokens']:,} billed output"
    )
    print(f"Est. JSONL    : ~{payload['est_jsonl_mb']:.2f} MB")
    if payload["exceeds_soft_warn_limit"]:
        print(
            "[warn] Estimated JSONL exceeds 1.5 GB; consider `--upload-format webp`, "
            "`--max-edge 1024`, or splitting with `--glob`/`--limit`."
        )
    print(
        f"Est. Batch    : ${cost['batch_usd']:.4f} USD / €{cost['batch_eur']:.4f} EUR (50% off)"
    )
    print(
        f"Est. Live     : ${cost['live_usd']:.4f} USD / €{cost['live_eur']:.4f} EUR (100%)"
    )
    if not cost["pricing_exact_match"]:
        print(
            f"[note] Model '{plan_doc['model']}' not in built-in rate table; "
            f"used fallback rates (${cost['live_input_usd_per_1m']}/1M in, "
            f"${cost['live_output_usd_per_1m']}/1M out)."
        )
    print(f"Plan written  : {plan_path}")


# ---------------------------------------------------------------------------
# Response Parsing & Normalization
# ---------------------------------------------------------------------------


def _strip_json_fences(text: str) -> str:
    stripped = text.strip()
    if stripped.startswith("```"):
        stripped = re.sub(r"^```(?:json)?\s*", "", stripped, flags=re.IGNORECASE)
        stripped = re.sub(r"\s*```$", "", stripped)
    return stripped.strip()


def _extract_response_text(response_obj: Any) -> str:
    """Extract concatenated text from either a google-genai response object or raw mldev dict."""
    if response_obj is None:
        return ""
    if isinstance(response_obj, str):
        return response_obj

    # google.genai.types.GenerateContentResponse
    text_attr = getattr(response_obj, "text", None)
    if isinstance(text_attr, str) and text_attr.strip():
        return text_attr

    # Dict format from Batch output JSONL: {"candidates": [{"content": {"parts": [{"text": "..."}]}}]}
    if isinstance(response_obj, dict):
        candidates = response_obj.get("candidates") or []
        parts_text: list[str] = []
        for cand in candidates:
            if not isinstance(cand, dict):
                continue
            content = cand.get("content") or {}
            for part in content.get("parts") or []:
                if isinstance(part, dict) and isinstance(part.get("text"), str):
                    if not part.get("thought"):
                        parts_text.append(part["text"])
        if parts_text:
            return "\n".join(parts_text)

    # SDK object fallback via candidates
    candidates = getattr(response_obj, "candidates", None) or []
    parts_text = []
    for cand in candidates:
        content = getattr(cand, "content", None)
        parts = getattr(content, "parts", None) or []
        for part in parts:
            t = getattr(part, "text", None)
            if isinstance(t, str) and not getattr(part, "thought", False):
                parts_text.append(t)
    return "\n".join(parts_text)


def _normalize_enum_str(value: Any) -> str:
    """Convert SDK enum or string values (e.g. FinishReason.MAX_TOKENS) to a clean label."""
    if value is None:
        return ""
    val = getattr(value, "value", value)
    text = str(val).strip()
    if "." in text:
        text = text.rsplit(".", 1)[-1]
    return text


def _extract_response_diagnostics(response_obj: Any) -> dict[str, Any]:
    """Extract `finish_reason`, `block_reason`, and token counts from SDK or Batch JSONL responses."""
    diag: dict[str, Any] = {}
    if response_obj is None:
        return diag

    if isinstance(response_obj, dict):
        candidates = response_obj.get("candidates") or []
        if candidates and isinstance(candidates[0], dict):
            fr = _normalize_enum_str(
                candidates[0].get("finishReason") or candidates[0].get("finish_reason")
            )
            if fr:
                diag["finish_reason"] = fr
            fm = candidates[0].get("finishMessage") or candidates[0].get("finish_message")
            if isinstance(fm, str) and fm.strip():
                diag["finish_message"] = fm.strip()
        pf = response_obj.get("promptFeedback") or response_obj.get("prompt_feedback") or {}
        if isinstance(pf, dict):
            br = _normalize_enum_str(pf.get("blockReason") or pf.get("block_reason"))
            if br:
                diag["block_reason"] = br
        usage = response_obj.get("usageMetadata") or response_obj.get("usage_metadata") or {}
        if isinstance(usage, dict):
            for out_key, camel, snake in (
                ("thoughts_tokens", "thoughtsTokenCount", "thoughts_token_count"),
                ("output_tokens", "candidatesTokenCount", "candidates_token_count"),
                ("total_tokens", "totalTokenCount", "total_token_count"),
            ):
                val = usage.get(camel) if camel in usage else usage.get(snake)
                if isinstance(val, int):
                    diag[out_key] = val
        return diag

    candidates = getattr(response_obj, "candidates", None) or []
    if candidates:
        first = candidates[0]
        fr = _normalize_enum_str(getattr(first, "finish_reason", None))
        if fr:
            diag["finish_reason"] = fr
        fm = getattr(first, "finish_message", None)
        if isinstance(fm, str) and fm.strip():
            diag["finish_message"] = fm.strip()
    pf = getattr(response_obj, "prompt_feedback", None)
    if pf is not None:
        br = _normalize_enum_str(getattr(pf, "block_reason", None))
        if br:
            diag["block_reason"] = br
    usage = getattr(response_obj, "usage_metadata", None)
    if usage is not None:
        for out_key, attr in (
            ("thoughts_tokens", "thoughts_token_count"),
            ("output_tokens", "candidates_token_count"),
            ("total_tokens", "total_token_count"),
        ):
            val = getattr(usage, attr, None)
            if isinstance(val, int):
                diag[out_key] = val
    return diag


def _format_response_diagnostics(diagnostics: dict[str, Any] | None) -> str:
    """Format compact `finish_reason=...` diagnostic string for error messages and logs."""
    if not diagnostics:
        return "finish_reason=UNKNOWN"
    parts: list[str] = [f"finish_reason={diagnostics.get('finish_reason') or 'UNKNOWN'}"]
    if diagnostics.get("block_reason"):
        parts.append(f"block_reason={diagnostics['block_reason']}")
    if "thoughts_tokens" in diagnostics:
        parts.append(f"thoughts_tokens={diagnostics['thoughts_tokens']}")
    if "output_tokens" in diagnostics:
        parts.append(f"output_tokens={diagnostics['output_tokens']}")
    if "total_tokens" in diagnostics:
        parts.append(f"total_tokens={diagnostics['total_tokens']}")
    if diagnostics.get("finish_message"):
        parts.append(f"finish_message={diagnostics['finish_message']!r}")
    return ", ".join(parts)


def normalize_result(
    payload: dict[str, Any],
    rel_path: str,
    abs_path: str,
    sha256: str = "",
    orig_width: int = 0,
    orig_height: int = 0,
    model: str = "",
    from_cache: bool = False,
) -> AuditResult:
    """Validate and deterministically normalize a parsed JSON audit payload."""
    raw_findings = payload.get("findings")
    if not isinstance(raw_findings, list):
        raw_findings = []

    findings: list[AuditFinding] = []
    for item in raw_findings:
        if not isinstance(item, dict):
            continue
        sev = str(item.get("severity", "P2")).upper().strip()
        if sev not in VALID_FINDING_SEVERITIES:
            sev = "P2"
        cat = str(item.get("category", "crop_or_alignment")).strip()
        if cat not in DEFECT_CATEGORIES:
            cat = "crop_or_alignment"
        region = str(item.get("region", "unspecified")).strip() or "unspecified"
        desc = str(item.get("description", "")).strip()
        fix = str(item.get("suggested_fix", "")).strip()
        if not desc:
            continue
        findings.append(
            AuditFinding(
                severity=sev,
                category=cat,
                region=region,
                description=desc,
                suggested_fix=fix or "Inspect layout/font constraints in the flagged region.",
            )
        )

    findings.sort(key=lambda f: (SEVERITY_ORDER.get(f.severity, 9), f.category, f.region))

    if findings:
        verdict = "FLAGGED"
        max_sev = min((f.severity for f in findings), key=lambda s: SEVERITY_ORDER.get(s, 9))
    else:
        verdict = "PASS"
        max_sev = "NONE"

    return AuditResult(
        image_path=rel_path or str(payload.get("image_path", "")),
        abs_path=abs_path,
        verdict=verdict,
        max_severity=max_sev,
        findings=findings,
        sha256=sha256,
        orig_width=orig_width,
        orig_height=orig_height,
        model=model,
        from_cache=from_cache,
        error="",
    )


def parse_audit_payload(
    raw_text: str,
    rel_path: str,
    abs_path: str,
    sha256: str = "",
    orig_width: int = 0,
    orig_height: int = 0,
    model: str = "",
    diagnostics: dict[str, Any] | None = None,
) -> AuditResult:
    """Parse JSON model output into a normalized `AuditResult` (or ERROR result on parse failure)."""
    diag_str = _format_response_diagnostics(diagnostics)
    cleaned = _strip_json_fences(raw_text)
    if not cleaned:
        err_msg = f"Empty model response ({diag_str})."
        print(f"[warn] {rel_path}: {err_msg}", file=sys.stderr)
        return AuditResult(
            image_path=rel_path,
            abs_path=abs_path,
            verdict="ERROR",
            max_severity="ERROR",
            sha256=sha256,
            orig_width=orig_width,
            orig_height=orig_height,
            model=model,
            error=err_msg,
        )
    try:
        parsed = json.loads(cleaned)
    except json.JSONDecodeError as exc:
        err_msg = f"Invalid JSON from model ({diag_str}): {exc} (snippet={cleaned[:160]!r})"
        print(f"[warn] {rel_path}: {err_msg}", file=sys.stderr)
        return AuditResult(
            image_path=rel_path,
            abs_path=abs_path,
            verdict="ERROR",
            max_severity="ERROR",
            sha256=sha256,
            orig_width=orig_width,
            orig_height=orig_height,
            model=model,
            error=err_msg,
        )
    if not isinstance(parsed, dict):
        err_msg = f"Expected JSON object, got {type(parsed).__name__} ({diag_str})."
        print(f"[warn] {rel_path}: {err_msg}", file=sys.stderr)
        return AuditResult(
            image_path=rel_path,
            abs_path=abs_path,
            verdict="ERROR",
            max_severity="ERROR",
            sha256=sha256,
            orig_width=orig_width,
            orig_height=orig_height,
            model=model,
            error=err_msg,
        )
    return normalize_result(
        parsed,
        rel_path=rel_path,
        abs_path=abs_path,
        sha256=sha256,
        orig_width=orig_width,
        orig_height=orig_height,
        model=model,
        from_cache=False,
    )


# ---------------------------------------------------------------------------
# Gemini Batch & Live API Execution (google-genai 3.6.1 mldev wire format)
# ---------------------------------------------------------------------------


def build_batch_jsonl_line(
    request_key: str,
    rel_path: str,
    orig_width: int,
    orig_height: int,
    image_bytes: bytes,
    mime_type: str,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Build one Gemini Developer API Batch JSONL request object.

    Uses exact camelCase protobuf JSON wire keys verified against `google-genai 3.6.1`
    (`_InlinedRequest_to_mldev`, `_Part_to_mldev`, `_GenerateContentConfig_to_mldev`).
    """
    b64_data = base64.b64encode(image_bytes).decode("ascii")
    user_prompt = format_user_prompt(rel_path, orig_width, orig_height)
    return {
        "key": request_key,
        "request": {
            "contents": [
                {
                    "role": "user",
                    "parts": [
                        {
                            "inlineData": {
                                "mimeType": mime_type,
                                "data": b64_data,
                            }
                        },
                        {"text": user_prompt},
                    ],
                }
            ],
            "systemInstruction": {
                "parts": [{"text": SYSTEM_PROMPT}],
            },
            "generationConfig": {
                "temperature": 0.0,
                "maxOutputTokens": DEFAULT_MAX_OUTPUT_TOKENS,
                "responseMimeType": "application/json",
                "responseJsonSchema": RESPONSE_JSON_SCHEMA,
                "thinkingConfig": {
                    "thinkingLevel": thinking_level.strip().upper(),
                },
            },
        },
    }


def submit_batch_job(
    pending: list[ImageItem],
    cached_results: list[AuditResult],
    out_dir: Path,
    model: str,
    max_edge: int,
    upload_format: str,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
) -> dict[str, Any]:
    """Write JSONL batch file, upload via Files API, submit Batch job, and save manifest."""
    out_dir.mkdir(parents=True, exist_ok=True)
    jsonl_path = out_dir / "batch_requests.jsonl"
    manifest_items: dict[str, dict[str, Any]] = {}

    print(f"Encoding {len(pending)} screenshot(s) into {jsonl_path} ...")
    with jsonl_path.open("w", encoding="utf-8", newline="\n") as fh:
        for idx, item in enumerate(pending, start=1):
            req_key = f"img-{idx:05d}-{item.sha256[:12]}"
            img_bytes, mime_type, (ow, oh), (sw, sh) = prepare_image_for_upload(
                Path(item.abs_path),
                max_edge=max_edge,
                upload_format=upload_format,
            )
            line_obj = build_batch_jsonl_line(
                request_key=req_key,
                rel_path=item.rel_path,
                orig_width=ow,
                orig_height=oh,
                image_bytes=img_bytes,
                mime_type=mime_type,
                thinking_level=thinking_level,
            )
            fh.write(json.dumps(line_obj, ensure_ascii=False) + "\n")
            manifest_items[req_key] = {
                "key": req_key,
                "image_path": item.rel_path,
                "abs_path": item.abs_path,
                "sha256": item.sha256,
                "orig_width": ow,
                "orig_height": oh,
                "sent_width": sw,
                "sent_height": sh,
                "mime_type": mime_type,
                "upload_bytes": len(img_bytes),
            }

    jsonl_mb = jsonl_path.stat().st_size / (1024.0 * 1024.0)
    print(f"Batch JSONL ready ({jsonl_mb:.2f} MB). Uploading via Gemini Files API ...")

    client, types = create_genai_client()
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d-%H%M%S")
    display_name = f"ttd-visual-qa-{stamp}"

    uploaded_file = client.files.upload(
        file=str(jsonl_path),
        config=types.UploadFileConfig(
            display_name=display_name,
            mime_type="jsonl",
        ),
    )
    print(f"Uploaded input file: {uploaded_file.name}")

    batch_job = client.batches.create(
        model=model,
        src=uploaded_file.name,
        config=types.CreateBatchJobConfig(display_name=display_name),
    )

    manifest = {
        "schema_version": 1,
        "script_version": SCRIPT_VERSION,
        "prompt_version": PROMPT_VERSION,
        "submitted_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "job_name": batch_job.name,
        "display_name": display_name,
        "model": model,
        "thinking_level": thinking_level,
        "state": str(batch_job.state),
        "uploaded_file_name": uploaded_file.name,
        "jsonl_path": str(jsonl_path),
        "items": manifest_items,
        "cached_results": [r.to_dict() for r in cached_results],
    }
    manifest_path = out_dir / "batch_manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    print("=== Batch Job Submitted ===")
    print(f"Job name   : {batch_job.name}")
    print(f"State      : {batch_job.state}")
    print(f"Manifest   : {manifest_path}")
    print(f"Check      : python -I tools/qa/gemini_visual_qa.py status --job {batch_job.name}")
    print(
        f"Collect    : python -I tools/qa/gemini_visual_qa.py collect "
        f"--job {batch_job.name} --out {out_dir}"
    )
    return manifest


def _audit_single_live(
    client: Any,
    types: Any,
    item: ImageItem,
    model: str,
    max_edge: int,
    upload_format: str,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
    max_retries: int = 3,
) -> AuditResult:
    """Execute one Live `generate_content` call with exponential backoff on transient errors."""
    img_bytes, mime_type, (ow, oh), _ = prepare_image_for_upload(
        Path(item.abs_path),
        max_edge=max_edge,
        upload_format=upload_format,
    )
    user_prompt = format_user_prompt(item.rel_path, ow, oh)
    contents = [
        types.Part.from_bytes(data=img_bytes, mime_type=mime_type),
        types.Part.from_text(text=user_prompt),
    ]
    config = types.GenerateContentConfig(
        system_instruction=SYSTEM_PROMPT,
        temperature=0.0,
        max_output_tokens=DEFAULT_MAX_OUTPUT_TOKENS,
        response_mime_type="application/json",
        response_json_schema=RESPONSE_JSON_SCHEMA,
        thinking_config=types.ThinkingConfig(
            thinking_level=types.ThinkingLevel[thinking_level.strip().upper()],
        ),
    )

    last_err = ""
    for attempt in range(1, max_retries + 1):
        try:
            resp = client.models.generate_content(
                model=model,
                contents=contents,
                config=config,
            )
            raw_text = _extract_response_text(resp)
            diagnostics = _extract_response_diagnostics(resp)
            return parse_audit_payload(
                raw_text=raw_text,
                rel_path=item.rel_path,
                abs_path=item.abs_path,
                sha256=item.sha256,
                orig_width=ow,
                orig_height=oh,
                model=model,
                diagnostics=diagnostics,
            )
        except Exception as exc:
            last_err = f"{type(exc).__name__}: {exc}"
            if attempt < max_retries:
                sleep_s = min(12.0, 1.5 * (2 ** (attempt - 1)))
                time.sleep(sleep_s)

    return AuditResult(
        image_path=item.rel_path,
        abs_path=item.abs_path,
        verdict="ERROR",
        max_severity="ERROR",
        sha256=item.sha256,
        orig_width=ow,
        orig_height=oh,
        model=model,
        error=f"Live API failed after {max_retries} attempts: {last_err}",
    )


def run_live_sweep(
    pending: list[ImageItem],
    cached_results: list[AuditResult],
    out_dir: Path,
    model: str,
    max_edge: int,
    upload_format: str,
    thinking_level: str = DEFAULT_THINKING_LEVEL,
    concurrency: int = 4,
) -> list[AuditResult]:
    """Audit pending images immediately via the Live Gemini API and write all reports."""
    client, types = create_genai_client()
    results: list[AuditResult] = list(cached_results)
    workers = max(1, min(concurrency, len(pending), 8))

    print(f"Running Live visual QA on {len(pending)} screenshot(s) (workers={workers}) ...")
    completed = 0
    if workers == 1:
        for item in pending:
            res = _audit_single_live(
                client, types, item, model, max_edge, upload_format, thinking_level
            )
            results.append(res)
            completed += 1
            print(f"  [{completed}/{len(pending)}] {res.verdict:7s} {res.max_severity:5s} {res.image_path}")
    else:
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            futs = {
                pool.submit(
                    _audit_single_live,
                    client,
                    types,
                    item,
                    model,
                    max_edge,
                    upload_format,
                    thinking_level,
                ): item
                for item in pending
            }
            for fut in concurrent.futures.as_completed(futs):
                res = fut.result()
                results.append(res)
                completed += 1
                print(
                    f"  [{completed}/{len(pending)}] {res.verdict:7s} "
                    f"{res.max_severity:5s} {res.image_path}"
                )

    cache_path = out_dir / "cache.json"
    cache_data = load_cache(cache_path)
    update_cache_with_results(cache_data, results)
    save_cache(cache_path, cache_data)

    write_reports(
        results=results,
        out_dir=out_dir,
        metadata={
            "mode": "live",
            "model": model,
            "thinking_level": thinking_level,
            "job_name": "",
            "prompt_version": PROMPT_VERSION,
        },
    )
    return results


def parse_batch_output_jsonl(
    jsonl_text: str,
    manifest_items: dict[str, dict[str, Any]],
    model: str,
) -> list[AuditResult]:
    """Parse Gemini Batch JSONL output lines into normalized `AuditResult` objects."""
    results: list[AuditResult] = []
    seen_keys: set[str] = set()

    for line_no, raw_line in enumerate(jsonl_text.splitlines(), start=1):
        line = raw_line.strip()
        if not line:
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError as exc:
            results.append(
                AuditResult(
                    image_path=f"<batch-line-{line_no}>",
                    abs_path="",
                    verdict="ERROR",
                    max_severity="ERROR",
                    model=model,
                    error=f"Malformed JSONL output line {line_no}: {exc}",
                )
            )
            continue

        req_key = str(row.get("key") or "")
        meta = manifest_items.get(req_key, {})
        if req_key:
            seen_keys.add(req_key)

        rel_path = str(meta.get("image_path") or req_key or f"line-{line_no}")
        abs_path = str(meta.get("abs_path") or "")
        sha = str(meta.get("sha256") or "")
        ow = int(meta.get("orig_width") or 0)
        oh = int(meta.get("orig_height") or 0)

        err_obj = row.get("error") or (row.get("status") if row.get("status", {}).get("code") else None)
        if err_obj:
            results.append(
                AuditResult(
                    image_path=rel_path,
                    abs_path=abs_path,
                    verdict="ERROR",
                    max_severity="ERROR",
                    sha256=sha,
                    orig_width=ow,
                    orig_height=oh,
                    model=model,
                    error=json.dumps(err_obj, ensure_ascii=False),
                )
            )
            continue

        resp_obj = row.get("response")
        raw_text = _extract_response_text(resp_obj)
        diagnostics = _extract_response_diagnostics(resp_obj)
        results.append(
            parse_audit_payload(
                raw_text=raw_text,
                rel_path=rel_path,
                abs_path=abs_path,
                sha256=sha,
                orig_width=ow,
                orig_height=oh,
                model=model,
                diagnostics=diagnostics,
            )
        )

    # Flag any manifest item that went missing from the output file.
    for req_key, meta in manifest_items.items():
        if req_key not in seen_keys:
            results.append(
                AuditResult(
                    image_path=str(meta.get("image_path") or req_key),
                    abs_path=str(meta.get("abs_path") or ""),
                    verdict="ERROR",
                    max_severity="ERROR",
                    sha256=str(meta.get("sha256") or ""),
                    orig_width=int(meta.get("orig_width") or 0),
                    orig_height=int(meta.get("orig_height") or 0),
                    model=model,
                    error=f"No response returned for batch key '{req_key}'.",
                )
            )

    return results


def _resolve_job_name(job_arg: str | None, out_dir: Path) -> str:
    if job_arg and job_arg.strip():
        return job_arg.strip()
    manifest_path = out_dir / "batch_manifest.json"
    if manifest_path.exists():
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
        name = str(data.get("job_name") or "").strip()
        if name:
            return name
    raise ValueError(
        "Missing --job <batch_name> and no batch_manifest.json found in output directory."
    )


def handle_status(args: argparse.Namespace) -> int:
    job_name = _resolve_job_name(args.job, Path(args.out))
    client, _ = create_genai_client()
    job = client.batches.get(name=job_name)

    print("=== Gemini Batch Job Status ===")
    print(f"Name         : {job.name}")
    print(f"Display Name : {job.display_name or '-'}")
    print(f"Model        : {job.model or '-'}")
    print(f"State        : {job.state}")
    print(f"Created      : {job.create_time or '-'}")
    print(f"Updated      : {job.update_time or '-'}")
    print(f"Ended        : {job.end_time or '-'}")
    if job.completion_stats is not None:
        print(f"Stats        : {job.completion_stats}")
    if job.dest is not None:
        if job.dest.file_name:
            print(f"Output File  : {job.dest.file_name}")
        if job.dest.inlined_responses:
            print(f"Inlined Resp : {len(job.dest.inlined_responses)}")
    if job.error is not None:
        print(f"Error        : {job.error}")
    return 0


def handle_collect(args: argparse.Namespace) -> int:
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    job_name = _resolve_job_name(args.job, out_dir)

    manifest_path = out_dir / "batch_manifest.json"
    manifest: dict[str, Any] = {}
    if manifest_path.exists():
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest_items: dict[str, dict[str, Any]] = manifest.get("items") or {}

    client, _ = create_genai_client()
    job = client.batches.get(name=job_name)
    state_str = str(job.state)
    model = str(manifest.get("model") or (job.model or DEFAULT_MODEL)).removeprefix("models/")

    done_states = {"JOB_STATE_SUCCEEDED", "JOB_STATE_PARTIALLY_SUCCEEDED"}
    state_tail = state_str.split(".")[-1]
    if state_tail not in done_states:
        print(f"Batch job '{job.name}' is not ready to collect (state={state_str}).", file=sys.stderr)
        if job.error:
            print(f"Error: {job.error}", file=sys.stderr)
        return 2

    collected: list[AuditResult] = []
    if job.dest and job.dest.file_name:
        print(f"Downloading batch output file: {job.dest.file_name} ...")
        raw_bytes = client.files.download(file=job.dest.file_name)
        if raw_bytes is None:
            raise RuntimeError(f"Failed to download output file '{job.dest.file_name}'.")
        raw_jsonl_path = out_dir / "batch_responses.jsonl"
        raw_jsonl_path.write_bytes(raw_bytes)
        collected = parse_batch_output_jsonl(
            jsonl_text=raw_bytes.decode("utf-8", errors="replace"),
            manifest_items=manifest_items,
            model=model,
        )
    elif job.dest and job.dest.inlined_responses:
        manifest_list = list(manifest_items.values())
        for idx, inlined in enumerate(job.dest.inlined_responses):
            meta_dict = inlined.metadata or {}
            req_key = str(meta_dict.get("key") or "")
            meta = manifest_items.get(req_key) or (
                manifest_list[idx] if idx < len(manifest_list) else {}
            )
            rel_path = str(meta.get("image_path") or req_key or f"inlined-{idx + 1}")
            abs_path = str(meta.get("abs_path") or "")
            sha = str(meta.get("sha256") or "")
            ow = int(meta.get("orig_width") or 0)
            oh = int(meta.get("orig_height") or 0)
            if inlined.error:
                collected.append(
                    AuditResult(
                        image_path=rel_path,
                        abs_path=abs_path,
                        verdict="ERROR",
                        max_severity="ERROR",
                        sha256=sha,
                        orig_width=ow,
                        orig_height=oh,
                        model=model,
                        error=str(inlined.error),
                    )
                )
            else:
                raw_text = _extract_response_text(inlined.response)
                diagnostics = _extract_response_diagnostics(inlined.response)
                collected.append(
                    parse_audit_payload(
                        raw_text=raw_text,
                        rel_path=rel_path,
                        abs_path=abs_path,
                        sha256=sha,
                        orig_width=ow,
                        orig_height=oh,
                        model=model,
                        diagnostics=diagnostics,
                    )
                )
    else:
        raise RuntimeError(f"Batch job '{job.name}' succeeded but has no output file or responses.")

    # Merge any cached results recorded in the manifest for this sweep.
    for cached_dict in manifest.get("cached_results") or []:
        if not isinstance(cached_dict, dict):
            continue
        collected.append(
            normalize_result(
                cached_dict,
                rel_path=str(cached_dict.get("image_path", "")),
                abs_path=str(cached_dict.get("abs_path", "")),
                sha256=str(cached_dict.get("sha256", "")),
                orig_width=int(cached_dict.get("orig_width") or 0),
                orig_height=int(cached_dict.get("orig_height") or 0),
                model=str(cached_dict.get("model") or model),
                from_cache=True,
            )
        )

    cache_path = out_dir / "cache.json"
    cache_data = load_cache(cache_path)
    updated_cache = update_cache_with_results(cache_data, collected)
    save_cache(cache_path, cache_data)

    paths = write_reports(
        results=collected,
        out_dir=out_dir,
        metadata={
            "mode": "batch",
            "model": model,
            "job_name": job.name,
            "job_state": state_str,
            "prompt_version": PROMPT_VERSION,
        },
    )
    print(f"Cache updated ({updated_cache} entries): {cache_path}")
    print(f"JSON report   : {paths['json']}")
    print(f"Markdown      : {paths['md']}")
    print(f"HTML gallery  : {paths['html']}")
    return 0


# ---------------------------------------------------------------------------
# Report Generation: JSON, Markdown, and Self-Contained Dark HTML Gallery
# ---------------------------------------------------------------------------


def sort_results_for_triage(results: list[AuditResult]) -> list[AuditResult]:
    """Order results deterministically: P0 -> P1 -> P2 -> ERROR -> PASS, then path."""
    return sorted(
        results,
        key=lambda r: (
            SEVERITY_ORDER.get(r.max_severity, 9),
            -len(r.findings),
            r.image_path.lower(),
        ),
    )


def summarize_results(results: list[AuditResult]) -> dict[str, Any]:
    """Compute summary counts by verdict, max severity, and finding category."""
    verdict_counts = {"PASS": 0, "FLAGGED": 0, "ERROR": 0}
    sev_screen_counts = {"P0": 0, "P1": 0, "P2": 0}
    sev_finding_counts = {"P0": 0, "P1": 0, "P2": 0}
    category_counts = {cat: 0 for cat in DEFECT_CATEGORIES}
    cached_count = 0

    for res in results:
        verdict_counts[res.verdict] = verdict_counts.get(res.verdict, 0) + 1
        if res.from_cache:
            cached_count += 1
        if res.max_severity in sev_screen_counts:
            sev_screen_counts[res.max_severity] += 1
        for f in res.findings:
            if f.severity in sev_finding_counts:
                sev_finding_counts[f.severity] += 1
            if f.category in category_counts:
                category_counts[f.category] += 1

    return {
        "total": len(results),
        "flagged": verdict_counts["FLAGGED"],
        "passed": verdict_counts["PASS"],
        "errors": verdict_counts["ERROR"],
        "cached": cached_count,
        "screens_by_max_severity": sev_screen_counts,
        "findings_by_severity": sev_finding_counts,
        "findings_by_category": category_counts,
        "total_findings": sum(sev_finding_counts.values()),
    }


def _file_uri_for_result(res: AuditResult) -> str:
    candidate = res.abs_path or res.image_path
    if not candidate:
        return ""
    try:
        return Path(candidate).resolve().as_uri()
    except Exception:
        return ""


def _md_escape(text: str) -> str:
    return text.replace("|", "\\|").replace("\r\n", " ").replace("\n", " ").strip()


def render_markdown_report(
    results: list[AuditResult],
    summary: dict[str, Any],
    metadata: dict[str, Any],
) -> str:
    """Render ranked `P0 -> P1 -> P2` Markdown triage report."""
    ordered = sort_results_for_triage(results)
    flagged = [r for r in ordered if r.verdict == "FLAGGED"]
    errors = [r for r in ordered if r.verdict == "ERROR"]
    sev = summary["screens_by_max_severity"]

    lines: list[str] = [
        "# Ten Thousand Daos — Visual QA Triage Report",
        "",
        f"- **Generated:** {metadata.get('generated_at', '')}",
        f"- **Model / Mode:** `{metadata.get('model', '')}` (`{metadata.get('mode', '')}`)",
    ]
    if metadata.get("job_name"):
        lines.append(f"- **Batch Job:** `{metadata['job_name']}`")
    lines.extend(
        [
            f"- **Summary:** **{summary['total']}** audited — "
            f"**{summary['flagged']}** FLAGGED "
            f"(P0: **{sev['P0']}**, P1: **{sev['P1']}**, P2: **{sev['P2']}**) | "
            f"**{summary['passed']}** PASS | **{summary['errors']}** ERROR | "
            f"{summary['cached']} from cache",
            "",
            "## Findings by Category",
            "",
            "| Category | Findings |",
            "| --- | ---: |",
        ]
    )
    for cat in DEFECT_CATEGORIES:
        lines.append(f"| `{cat}` | {summary['findings_by_category'][cat]} |")

    lines.extend(["", "## Ranked Flagged Screenshots (`P0 -> P1 -> P2`)", ""])
    if not flagged:
        lines.append("_No flagged screenshots — all audited screens passed!_")
    else:
        lines.append("| Max | Screen | Resolution | Findings | Top Issue |")
        lines.append("| :---: | --- | :---: | ---: | --- |")
        for res in flagged:
            uri = _file_uri_for_result(res)
            label = f"[{_md_escape(res.image_path)}]({uri})" if uri else f"`{_md_escape(res.image_path)}`"
            dims = f"{res.orig_width}x{res.orig_height}" if res.orig_width and res.orig_height else "-"
            top = res.findings[0]
            top_txt = f"`{top.category}` ({_md_escape(top.region)}): {_md_escape(top.description)}"
            lines.append(
                f"| **{res.max_severity}** | {label} | {dims} | {len(res.findings)} | {top_txt} |"
            )

        lines.extend(["", "## Detailed Findings", ""])
        for res in flagged:
            uri = _file_uri_for_result(res)
            heading = f"[{res.image_path}]({uri})" if uri else res.image_path
            dims = f" ({res.orig_width}x{res.orig_height})" if res.orig_width and res.orig_height else ""
            lines.append(f"### [{res.max_severity}] {heading}{dims}")
            lines.append("")
            for f in res.findings:
                lines.append(
                    f"- **{f.severity}** `{f.category}` — *{f.region}*: {f.description}  "
                )
                lines.append(f"  - Suggested fix: {f.suggested_fix}")
            lines.append("")

    if errors:
        lines.extend(["", "## Audit Errors", ""])
        lines.append("| Screen | Error |")
        lines.append("| --- | --- |")
        for res in errors:
            lines.append(f"| `{_md_escape(res.image_path)}` | {_md_escape(res.error)} |")

    lines.append("")
    return "\n".join(lines)


def _esc(val: Any) -> str:
    return html.escape(str(val), quote=True)


def render_html_report(
    results: list[AuditResult],
    summary: dict[str, Any],
    metadata: dict[str, Any],
) -> str:
    """Render a self-contained dark-themed HTML visual triage gallery.

    Shows ONLY flagged screenshots by default (`P0 -> P1 -> P2`), with an interactive toggle
    to reveal clean `PASS` screenshots, severity filters, category filters, search, and a
    full-resolution lightbox + clickable `file:///` links to every original screenshot.
    """
    ordered = sort_results_for_triage(results)
    sev_screens = summary["screens_by_max_severity"]

    category_buttons_html: list[str] = []
    for cat in DEFECT_CATEGORIES:
        cnt = summary["findings_by_category"][cat]
        label = CATEGORY_LABELS.get(cat, cat)
        category_buttons_html.append(
            f'<button type="button" class="pill cat-pill" data-cat="{_esc(cat)}">'
            f'{_esc(label)} <span class="cnt">{cnt}</span></button>'
        )

    cards_html: list[str] = []
    for idx, res in enumerate(ordered):
        uri = _file_uri_for_result(res)
        cats_set = sorted({f.category for f in res.findings})
        cats_attr = ",".join(cats_set)
        search_blob = " ".join(
            [
                res.image_path,
                res.max_severity,
                res.verdict,
                res.error,
                *(f"{f.category} {f.region} {f.description} {f.suggested_fix}" for f in res.findings),
            ]
        ).lower()

        dims_str = (
            f"{res.orig_width}×{res.orig_height}"
            if res.orig_width and res.orig_height
            else "unknown size"
        )
        badge_cls = {
            "P0": "badge-p0",
            "P1": "badge-p1",
            "P2": "badge-p2",
            "NONE": "badge-pass",
            "ERROR": "badge-err",
        }.get(res.max_severity, "badge-pass")
        badge_label = "PASS" if res.verdict == "PASS" else res.max_severity

        hidden_cls = " is-hidden" if res.verdict == "PASS" else ""
        cached_badge = '<span class="meta-chip">CACHED</span>' if res.from_cache else ""

        if uri:
            thumb_html = (
                f'<button type="button" class="thumb-btn" data-full-src="{_esc(uri)}" '
                f'data-caption="{_esc(res.image_path)} ({_esc(dims_str)})" '
                f'aria-label="Inspect full resolution {_esc(res.image_path)}">'
                f'<img loading="lazy" src="{_esc(uri)}" alt="{_esc(res.image_path)}" />'
                f"</button>"
            )
            link_html = (
                f'<a class="file-link" href="{_esc(uri)}" target="_blank" rel="noopener">'
                f"{_esc(res.image_path)}</a>"
            )
        else:
            thumb_html = '<div class="thumb-missing">No local image path</div>'
            link_html = f'<span class="file-link">{_esc(res.image_path)}</span>'

        body_parts: list[str] = []
        if res.verdict == "ERROR":
            body_parts.append(
                f'<div class="error-box"><strong>Audit Error:</strong> {_esc(res.error)}</div>'
            )
        elif not res.findings:
            body_parts.append('<div class="pass-note">No visual defects detected.</div>')
        else:
            body_parts.append('<ul class="findings-list">')
            for f in res.findings:
                f_cls = f"badge-{f.severity.lower()}"
                cat_label = CATEGORY_LABELS.get(f.category, f.category)
                body_parts.append(
                    "<li class='finding-item'>"
                    f"<div class='finding-head'>"
                    f"<span class='badge {f_cls}'>{_esc(f.severity)}</span>"
                    f"<span class='cat-tag'>{_esc(cat_label)}</span>"
                    f"<span class='region-tag'>Region: {_esc(f.region)}</span>"
                    f"</div>"
                    f"<div class='finding-desc'>{_esc(f.description)}</div>"
                    f"<div class='finding-fix'><strong>Fix:</strong> {_esc(f.suggested_fix)}</div>"
                    "</li>"
                )
            body_parts.append("</ul>")

        cards_html.append(
            f'<article class="card{hidden_cls}" id="card-{idx}" '
            f'data-verdict="{_esc(res.verdict)}" '
            f'data-severity="{_esc(res.max_severity)}" '
            f'data-categories="{_esc(cats_attr)}" '
            f'data-search="{_esc(search_blob)}">'
            f'<div class="card-media">{thumb_html}</div>'
            f'<div class="card-body">'
            f'<div class="card-header">'
            f'<span class="badge {badge_cls}">{_esc(badge_label)}</span>'
            f'<div class="card-title">{link_html}</div>'
            f'<div class="card-meta"><span class="meta-chip">{_esc(dims_str)}</span>{cached_badge}</div>'
            f"</div>"
            f"{''.join(body_parts)}"
            f"</div>"
            f"</article>"
        )

    cards_joined = "\n".join(cards_html)
    cat_buttons_joined = "\n".join(category_buttons_html)
    model_str = _esc(metadata.get("model", ""))
    mode_str = _esc(metadata.get("mode", ""))
    gen_str = _esc(metadata.get("generated_at", ""))
    job_str = _esc(metadata.get("job_name", ""))
    job_meta = f" · Job: <code>{job_str}</code>" if job_str else ""

    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Ten Thousand Daos — Visual QA Triage Gallery</title>
<style>
  :root {{
    --bg: #12100e;
    --surface: #1b1714;
    --surface-2: #241e19;
    --border: #3a2f25;
    --brass: #c9a15b;
    --text: #ece4d5;
    --muted: #a99b88;
    --p0: #e05252;
    --p0-bg: rgba(224, 82, 82, 0.16);
    --p1: #e6a23c;
    --p1-bg: rgba(230, 162, 60, 0.16);
    --p2: #4ea1f3;
    --p2-bg: rgba(78, 161, 243, 0.16);
    --pass: #52b788;
    --pass-bg: rgba(82, 183, 136, 0.16);
    --err: #c084fc;
    --err-bg: rgba(192, 132, 252, 0.16);
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0;
    font-family: "Segoe UI", system-ui, -apple-system, sans-serif;
    background: var(--bg);
    color: var(--text);
    line-height: 1.45;
  }}
  header {{
    padding: 20px 28px 16px;
    border-bottom: 1px solid var(--border);
    background: linear-gradient(180deg, #1d1813 0%, var(--bg) 100%);
  }}
  h1 {{
    margin: 0 0 6px;
    font-size: 1.35rem;
    color: var(--brass);
    letter-spacing: 0.02em;
  }}
  .subtitle {{
    color: var(--muted);
    font-size: 0.88rem;
  }}
  .subtitle code {{
    color: var(--text);
    background: var(--surface-2);
    padding: 1px 6px;
    border-radius: 4px;
  }}
  .kpi-grid {{
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
    margin-top: 14px;
  }}
  .kpi {{
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 8px 14px;
    min-width: 108px;
  }}
  .kpi .num {{ font-size: 1.3rem; font-weight: 700; display: block; }}
  .kpi .lbl {{ font-size: 0.76rem; color: var(--muted); text-transform: uppercase; letter-spacing: 0.04em; }}
  .kpi.p0 .num {{ color: var(--p0); }}
  .kpi.p1 .num {{ color: var(--p1); }}
  .kpi.p2 .num {{ color: var(--p2); }}
  .kpi.pass .num {{ color: var(--pass); }}
  .kpi.err .num {{ color: var(--err); }}
  .toolbar {{
    position: sticky;
    top: 0;
    z-index: 20;
    background: rgba(18, 16, 14, 0.96);
    backdrop-filter: blur(6px);
    border-bottom: 1px solid var(--border);
    padding: 12px 28px;
    display: flex;
    flex-direction: column;
    gap: 10px;
  }}
  .toolbar-row {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
  }}
  .pill {{
    background: var(--surface);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 999px;
    padding: 5px 12px;
    font-size: 0.82rem;
    cursor: pointer;
    transition: border-color 0.12s, background 0.12s;
  }}
  .pill:hover {{ border-color: var(--brass); }}
  .pill.active {{
    background: var(--surface-2);
    border-color: var(--brass);
    color: var(--brass);
    font-weight: 600;
  }}
  .pill .cnt {{
    opacity: 0.75;
    margin-left: 4px;
    font-size: 0.76rem;
  }}
  .toggle-label {{
    display: inline-flex;
    align-items: center;
    gap: 6px;
    font-size: 0.85rem;
    color: var(--text);
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 999px;
    padding: 5px 12px;
    cursor: pointer;
    user-select: none;
  }}
  .search-input {{
    flex: 1 1 220px;
    max-width: 360px;
    background: var(--surface);
    color: var(--text);
    border: 1px solid var(--border);
    border-radius: 8px;
    padding: 6px 11px;
    font-size: 0.86rem;
  }}
  .search-input:focus {{ outline: none; border-color: var(--brass); }}
  .visible-count {{
    margin-left: auto;
    font-size: 0.83rem;
    color: var(--muted);
  }}
  main {{
    padding: 20px 28px 48px;
    display: flex;
    flex-direction: column;
    gap: 16px;
  }}
  .card {{
    display: grid;
    grid-template-columns: minmax(280px, 420px) 1fr;
    gap: 18px;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 10px;
    overflow: hidden;
    padding: 14px;
  }}
  .card.is-hidden {{ display: none; }}
  @media (max-width: 900px) {{
    .card {{ grid-template-columns: 1fr; }}
  }}
  .card-media {{
    display: flex;
    align-items: flex-start;
    justify-content: center;
    background: #0c0a09;
    border: 1px solid #2b231c;
    border-radius: 6px;
    overflow: hidden;
  }}
  .thumb-btn {{
    display: block;
    width: 100%;
    padding: 0;
    border: 0;
    background: transparent;
    cursor: zoom-in;
  }}
  .thumb-btn img {{
    display: block;
    width: 100%;
    height: auto;
    max-height: 290px;
    object-fit: contain;
  }}
  .thumb-missing {{
    padding: 36px 16px;
    color: var(--muted);
    font-size: 0.85rem;
  }}
  .card-header {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 10px;
    margin-bottom: 10px;
  }}
  .card-title {{
    flex: 1 1 200px;
    min-width: 0;
    word-break: break-word;
  }}
  .file-link {{
    color: var(--text);
    text-decoration: none;
    font-weight: 600;
    font-size: 0.95rem;
  }}
  a.file-link:hover {{ color: var(--brass); text-decoration: underline; }}
  .card-meta {{ display: flex; gap: 6px; align-items: center; }}
  .meta-chip {{
    font-size: 0.75rem;
    color: var(--muted);
    background: var(--surface-2);
    border: 1px solid var(--border);
    padding: 2px 7px;
    border-radius: 4px;
  }}
  .badge {{
    display: inline-block;
    font-size: 0.74rem;
    font-weight: 700;
    padding: 2px 8px;
    border-radius: 5px;
    letter-spacing: 0.03em;
  }}
  .badge-p0 {{ color: var(--p0); background: var(--p0-bg); border: 1px solid var(--p0); }}
  .badge-p1 {{ color: var(--p1); background: var(--p1-bg); border: 1px solid var(--p1); }}
  .badge-p2 {{ color: var(--p2); background: var(--p2-bg); border: 1px solid var(--p2); }}
  .badge-pass {{ color: var(--pass); background: var(--pass-bg); border: 1px solid var(--pass); }}
  .badge-err {{ color: var(--err); background: var(--err-bg); border: 1px solid var(--err); }}
  .findings-list {{
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 10px;
  }}
  .finding-item {{
    background: var(--surface-2);
    border: 1px solid var(--border);
    border-radius: 7px;
    padding: 10px 12px;
  }}
  .finding-head {{
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: 8px;
    margin-bottom: 6px;
  }}
  .cat-tag {{
    font-size: 0.78rem;
    color: var(--brass);
    background: rgba(201, 161, 91, 0.12);
    border: 1px solid rgba(201, 161, 91, 0.35);
    padding: 1px 8px;
    border-radius: 4px;
  }}
  .region-tag {{
    font-size: 0.8rem;
    color: var(--muted);
  }}
  .finding-desc {{ font-size: 0.9rem; margin-bottom: 4px; }}
  .finding-fix {{ font-size: 0.84rem; color: #cfc3af; }}
  .pass-note {{ color: var(--pass); font-size: 0.9rem; padding: 6px 2px; }}
  .error-box {{
    color: var(--err);
    background: var(--err-bg);
    border: 1px solid var(--err);
    border-radius: 6px;
    padding: 10px 12px;
    font-size: 0.86rem;
    word-break: break-word;
  }}
  .empty-state {{
    text-align: center;
    padding: 48px 20px;
    color: var(--muted);
    border: 1px dashed var(--border);
    border-radius: 10px;
    display: none;
  }}
  .lightbox {{
    position: fixed;
    inset: 0;
    z-index: 100;
    background: rgba(0, 0, 0, 0.88);
    display: none;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    padding: 20px;
  }}
  .lightbox.open {{ display: flex; }}
  .lightbox img {{
    max-width: 96vw;
    max-height: 86vh;
    border: 1px solid var(--brass);
    border-radius: 6px;
    box-shadow: 0 12px 48px rgba(0, 0, 0, 0.7);
  }}
  .lightbox-bar {{
    margin-top: 10px;
    color: var(--text);
    font-size: 0.9rem;
    display: flex;
    gap: 14px;
    align-items: center;
  }}
  .lightbox-close {{
    background: var(--surface-2);
    color: var(--text);
    border: 1px solid var(--brass);
    border-radius: 6px;
    padding: 4px 12px;
    cursor: pointer;
  }}
</style>
</head>
<body>
<header>
  <h1>Ten Thousand Daos — Visual QA Triage Gallery</h1>
  <div class="subtitle">
    Model: <code>{model_str}</code> · Mode: <code>{mode_str}</code> · Generated: <code>{gen_str}</code>{job_meta}
  </div>
  <div class="kpi-grid">
    <div class="kpi"><span class="num">{summary['total']}</span><span class="lbl">Audited</span></div>
    <div class="kpi p0"><span class="num">{sev_screens['P0']}</span><span class="lbl">P0 Blocker</span></div>
    <div class="kpi p1"><span class="num">{sev_screens['P1']}</span><span class="lbl">P1 Major</span></div>
    <div class="kpi p2"><span class="num">{sev_screens['P2']}</span><span class="lbl">P2 Minor</span></div>
    <div class="kpi pass"><span class="num">{summary['passed']}</span><span class="lbl">Clean PASS</span></div>
    <div class="kpi err"><span class="num">{summary['errors']}</span><span class="lbl">Errors</span></div>
  </div>
</header>

<section class="toolbar" aria-label="Triage filters">
  <div class="toolbar-row">
    <button type="button" class="pill sev-pill active" data-sev="ALL">All Flagged <span class="cnt">{summary['flagged']}</span></button>
    <button type="button" class="pill sev-pill" data-sev="P0">P0 <span class="cnt">{sev_screens['P0']}</span></button>
    <button type="button" class="pill sev-pill" data-sev="P1">P1 <span class="cnt">{sev_screens['P1']}</span></button>
    <button type="button" class="pill sev-pill" data-sev="P2">P2 <span class="cnt">{sev_screens['P2']}</span></button>
    <button type="button" class="pill sev-pill" data-sev="ERROR">Errors <span class="cnt">{summary['errors']}</span></button>
    <label class="toggle-label">
      <input type="checkbox" id="toggle-pass" />
      Show clean PASS screenshots ({summary['passed']})
    </label>
    <input type="search" id="search-box" class="search-input" placeholder="Filter by filename, region, or defect text..." />
    <span class="visible-count" id="visible-count"></span>
  </div>
  <div class="toolbar-row">
    <button type="button" class="pill cat-pill active" data-cat="ALL">All Categories</button>
    {cat_buttons_joined}
  </div>
</section>

<main id="gallery">
  {cards_joined}
  <div class="empty-state" id="empty-state">No screenshots match the active filters.</div>
</main>

<div class="lightbox" id="lightbox" role="dialog" aria-modal="true">
  <img id="lightbox-img" src="" alt="" />
  <div class="lightbox-bar">
    <span id="lightbox-caption"></span>
    <button type="button" class="lightbox-close" id="lightbox-close">Close (Esc)</button>
  </div>
</div>

<script>
(function () {{
  var activeSev = "ALL";
  var activeCat = "ALL";
  var cards = Array.prototype.slice.call(document.querySelectorAll(".card"));
  var togglePass = document.getElementById("toggle-pass");
  var searchBox = document.getElementById("search-box");
  var visibleCount = document.getElementById("visible-count");
  var emptyState = document.getElementById("empty-state");

  function applyFilters() {{
    var showPass = !!(togglePass && togglePass.checked);
    var query = (searchBox ? searchBox.value : "").trim().toLowerCase();
    var shown = 0;

    cards.forEach(function (card) {{
      var verdict = card.getAttribute("data-verdict") || "";
      var sev = card.getAttribute("data-severity") || "";
      var cats = (card.getAttribute("data-categories") || "").split(",").filter(Boolean);
      var blob = card.getAttribute("data-search") || "";

      var visible = true;
      if (verdict === "PASS" && !showPass) {{
        visible = false;
      }}
      if (visible && activeSev !== "ALL") {{
        if (verdict === "PASS") {{
          visible = false;
        }} else if (activeSev === "ERROR") {{
          visible = verdict === "ERROR";
        }} else {{
          visible = sev === activeSev;
        }}
      }}
      if (visible && activeCat !== "ALL") {{
        visible = cats.indexOf(activeCat) !== -1;
      }}
      if (visible && query && blob.indexOf(query) === -1) {{
        visible = false;
      }}

      card.classList.toggle("is-hidden", !visible);
      if (visible) shown += 1;
    }});

    if (visibleCount) {{
      visibleCount.textContent = "Showing " + shown + " of " + cards.length;
    }}
    if (emptyState) {{
      emptyState.style.display = shown === 0 ? "block" : "none";
    }}
  }}

  document.querySelectorAll(".sev-pill").forEach(function (btn) {{
    btn.addEventListener("click", function () {{
      document.querySelectorAll(".sev-pill").forEach(function (b) {{ b.classList.remove("active"); }});
      btn.classList.add("active");
      activeSev = btn.getAttribute("data-sev") || "ALL";
      applyFilters();
    }});
  }});

  document.querySelectorAll(".cat-pill").forEach(function (btn) {{
    btn.addEventListener("click", function () {{
      document.querySelectorAll(".cat-pill").forEach(function (b) {{ b.classList.remove("active"); }});
      btn.classList.add("active");
      activeCat = btn.getAttribute("data-cat") || "ALL";
      applyFilters();
    }});
  }});

  if (togglePass) togglePass.addEventListener("change", applyFilters);
  if (searchBox) searchBox.addEventListener("input", applyFilters);

  var lb = document.getElementById("lightbox");
  var lbImg = document.getElementById("lightbox-img");
  var lbCap = document.getElementById("lightbox-caption");
  var lbClose = document.getElementById("lightbox-close");

  function closeLightbox() {{
    if (lb) lb.classList.remove("open");
    if (lbImg) lbImg.src = "";
  }}

  document.querySelectorAll(".thumb-btn").forEach(function (btn) {{
    btn.addEventListener("click", function () {{
      if (!lb || !lbImg) return;
      lbImg.src = btn.getAttribute("data-full-src") || "";
      lbImg.alt = btn.getAttribute("data-caption") || "";
      if (lbCap) lbCap.textContent = btn.getAttribute("data-caption") || "";
      lb.classList.add("open");
    }});
  }});

  if (lbClose) lbClose.addEventListener("click", closeLightbox);
  if (lb) {{
    lb.addEventListener("click", function (ev) {{
      if (ev.target === lb) closeLightbox();
    }});
  }}
  document.addEventListener("keydown", function (ev) {{
    if (ev.key === "Escape") closeLightbox();
  }});

  applyFilters();
}})();
</script>
</body>
</html>
"""


def write_reports(
    results: list[AuditResult],
    out_dir: Path,
    metadata: dict[str, Any] | None = None,
) -> dict[str, Path]:
    """Write `report.json`, `report.md`, and `report.html` into `out_dir`."""
    out_dir.mkdir(parents=True, exist_ok=True)
    ordered = sort_results_for_triage(results)
    summary = summarize_results(ordered)
    meta = {
        "script_version": SCRIPT_VERSION,
        "prompt_version": PROMPT_VERSION,
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        **(metadata or {}),
    }

    report_doc = {
        "schema_version": 1,
        "metadata": meta,
        "summary": summary,
        "results": [r.to_dict() for r in ordered],
    }

    json_path = out_dir / "report.json"
    md_path = out_dir / "report.md"
    html_path = out_dir / "report.html"

    json_path.write_text(
        json.dumps(report_doc, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    md_path.write_text(
        render_markdown_report(ordered, summary, meta),
        encoding="utf-8",
    )
    html_path.write_text(
        render_html_report(ordered, summary, meta),
        encoding="utf-8",
    )
    return {"json": json_path, "md": md_path, "html": html_path}


# ---------------------------------------------------------------------------
# Subcommand Handlers & CLI
# ---------------------------------------------------------------------------


def handle_plan_or_run(args: argparse.Namespace, allow_execute: bool) -> int:
    src = Path(args.src)
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)

    plan_doc, items, cached_results = build_plan(
        src=src,
        out_dir=out_dir,
        model=args.model,
        mode=args.mode,
        max_edge=args.max_edge,
        upload_format=args.upload_format,
        include_globs=args.glob,
        exclude_globs=args.exclude_glob,
        changed_only=args.changed_only,
        limit=args.limit,
        eur_per_usd=args.eur_rate,
        thinking_level=args.thinking_level,
    )

    plan_path = out_dir / "plan.json"
    plan_path.write_text(
        json.dumps(plan_doc, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print_plan_summary(plan_doc, plan_path)

    if not allow_execute or not args.confirm_spend:
        if allow_execute:
            print(
                "\n[dry-run] Cost guard active: 0 API calls made. "
                "Re-run with `--confirm-spend` to execute."
            )
        return 0

    pending = [it for it in items if not it.cached]
    if not pending:
        if cached_results:
            print(
                f"\nAll {len(cached_results)} matching screenshot(s) are unchanged in cache. "
                "0 API calls needed; rendering reports from cache."
            )
            paths = write_reports(
                results=cached_results,
                out_dir=out_dir,
                metadata={
                    "mode": f"{args.mode} (cache-hit)",
                    "model": args.model,
                    "job_name": "",
                },
            )
            print(f"JSON report   : {paths['json']}")
            print(f"Markdown      : {paths['md']}")
            print(f"HTML gallery  : {paths['html']}")
        else:
            print("\nNo matching screenshots found. 0 API calls made.")
        return 0

    if args.mode == "batch":
        submit_batch_job(
            pending=pending,
            cached_results=cached_results,
            out_dir=out_dir,
            model=args.model,
            max_edge=args.max_edge,
            upload_format=args.upload_format,
            thinking_level=args.thinking_level,
        )
        return 0

    if args.mode == "live":
        run_live_sweep(
            pending=pending,
            cached_results=cached_results,
            out_dir=out_dir,
            model=args.model,
            max_edge=args.max_edge,
            upload_format=args.upload_format,
            thinking_level=args.thinking_level,
            concurrency=args.concurrency,
        )
        return 0

    raise ValueError(f"Unsupported mode: {args.mode}")


def handle_render(args: argparse.Namespace) -> int:
    in_path = Path(args.input)
    out_dir = Path(args.out)
    data = json.loads(in_path.read_text(encoding="utf-8"))

    raw_items: list[dict[str, Any]] = []
    meta: dict[str, Any] = {}
    if isinstance(data, dict) and isinstance(data.get("results"), list):
        raw_items = data["results"]
        meta = dict(data.get("metadata") or {})
    elif isinstance(data, list):
        raw_items = data
    else:
        raise ValueError(f"Expected report JSON object with 'results' list in {in_path}")

    parsed: list[AuditResult] = []
    for row in raw_items:
        if not isinstance(row, dict):
            continue
        if row.get("verdict") == "ERROR":
            parsed.append(
                AuditResult(
                    image_path=str(row.get("image_path", "")),
                    abs_path=str(row.get("abs_path", "")),
                    verdict="ERROR",
                    max_severity="ERROR",
                    sha256=str(row.get("sha256", "")),
                    orig_width=int(row.get("orig_width") or 0),
                    orig_height=int(row.get("orig_height") or 0),
                    model=str(row.get("model") or meta.get("model", "")),
                    from_cache=bool(row.get("from_cache", False)),
                    error=str(row.get("error", "Unknown error")),
                )
            )
        else:
            parsed.append(
                normalize_result(
                    row,
                    rel_path=str(row.get("image_path", "")),
                    abs_path=str(row.get("abs_path", "")),
                    sha256=str(row.get("sha256", "")),
                    orig_width=int(row.get("orig_width") or 0),
                    orig_height=int(row.get("orig_height") or 0),
                    model=str(row.get("model") or meta.get("model", "")),
                    from_cache=bool(row.get("from_cache", False)),
                )
            )

    paths = write_reports(parsed, out_dir, metadata=meta)
    print(f"JSON report   : {paths['json']}")
    print(f"Markdown      : {paths['md']}")
    print(f"HTML gallery  : {paths['html']}")
    return 0


def _add_scan_arguments(parser: argparse.ArgumentParser, include_confirm: bool) -> None:
    parser.add_argument(
        "--src",
        default=str(DEFAULT_SRC),
        help="Image file or directory scanned recursively for .png/.webp/.jpg (default: production/qa/evidence).",
    )
    parser.add_argument(
        "--glob",
        action="append",
        default=[],
        help="Optional filename/path glob filter (repeatable, e.g. --glob '*.png' --glob '*window*').",
    )
    parser.add_argument(
        "--exclude-glob",
        action="append",
        default=[],
        help="Optional exclusion glob filter (repeatable, e.g. --exclude-glob '*contact*' --exclude-glob '*compare*').",
    )
    parser.add_argument(
        "--mode",
        choices=("batch", "live"),
        default="batch",
        help="API transport mode: 'batch' (default, 50%% off) or 'live' (immediate).",
    )
    parser.add_argument(
        "--model",
        default=DEFAULT_MODEL,
        help=f"Gemini model ID (default: {DEFAULT_MODEL}; e.g. gemini-3.8-flash).",
    )
    parser.add_argument(
        "--thinking-level",
        choices=VALID_THINKING_LEVELS,
        default=DEFAULT_THINKING_LEVEL,
        help=f"Gemini thinking level controlling thought tokens (default: {DEFAULT_THINKING_LEVEL}).",
    )
    parser.add_argument(
        "--max-edge",
        type=int,
        default=DEFAULT_MAX_EDGE,
        help=f"Max width/height in px for API upload only; originals untouched (default: {DEFAULT_MAX_EDGE}; 0 disables resize).",
    )
    parser.add_argument(
        "--upload-format",
        choices=("png", "webp"),
        default=DEFAULT_UPLOAD_FORMAT,
        help=f"In-memory encoding for API upload (default: {DEFAULT_UPLOAD_FORMAT} for compact JSONL; png for lossless).",
    )
    parser.add_argument(
        "--changed-only",
        action="store_true",
        help="Skip screenshots whose SHA-256 bytes are already cached in <out>/cache.json.",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="Optional max number of matching screenshots to process (for small smoke sweeps).",
    )
    parser.add_argument(
        "--out",
        default=str(DEFAULT_OUT),
        help=f"Output directory for plan, cache, and reports (default: {DEFAULT_OUT}).",
    )
    parser.add_argument(
        "--eur-rate",
        type=float,
        default=DEFAULT_EUR_PER_USD,
        help=f"USD-to-EUR display conversion rate (default: {DEFAULT_EUR_PER_USD}).",
    )
    if include_confirm:
        parser.add_argument(
            "--concurrency",
            type=int,
            default=4,
            help="Parallel worker count for --mode live (default: 4).",
        )
        parser.add_argument(
            "--confirm-spend",
            action="store_true",
            help="REQUIRED to make any paid Gemini API call. Without it, runs dry-run planning only.",
        )
    else:
        parser.add_argument(
            "--confirm-spend",
            action="store_true",
            help="Ignored on `plan` (always dry-run with 0 API calls).",
        )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="gemini_visual_qa.py",
        description="Deterministic, cost-guarded multimodal Gemini UI visual QA sweeper for Ten Thousand Daos.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_plan = sub.add_parser("plan", help="Dry-run inventory and cost estimator (0 API calls).")
    _add_scan_arguments(p_plan, include_confirm=False)

    p_run = sub.add_parser(
        "run",
        help="Dry-run planner by default; pass --confirm-spend to execute Batch or Live audit.",
    )
    _add_scan_arguments(p_run, include_confirm=True)

    p_status = sub.add_parser("status", help="Check status of a submitted Gemini Batch job.")
    p_status.add_argument(
        "--job",
        default=None,
        help="Batch job name (e.g. batches/123456). Defaults to job_name in <out>/batch_manifest.json.",
    )
    p_status.add_argument(
        "--out",
        default=str(DEFAULT_OUT),
        help=f"Output directory containing batch_manifest.json (default: {DEFAULT_OUT}).",
    )

    p_collect = sub.add_parser(
        "collect",
        help="Download batch results, update cache.json, and write report.{json,md,html}.",
    )
    p_collect.add_argument(
        "--job",
        default=None,
        help="Batch job name (e.g. batches/123456). Defaults to job_name in <out>/batch_manifest.json.",
    )
    p_collect.add_argument(
        "--out",
        default=str(DEFAULT_OUT),
        help=f"Output directory for cache and reports (default: {DEFAULT_OUT}).",
    )

    p_render = sub.add_parser(
        "render",
        help="Re-render report.md and report.html offline from an existing report.json (0 API calls).",
    )
    p_render.add_argument(
        "--input",
        required=True,
        help="Path to an existing report.json or JSON list of audit result objects.",
    )
    p_render.add_argument(
        "--out",
        default=str(DEFAULT_OUT),
        help=f"Output directory for rendered reports (default: {DEFAULT_OUT}).",
    )

    return parser


def main(argv: list[str] | None = None) -> int:
    configure_stdio()
    parser = build_parser()
    args = parser.parse_args(argv)

    if args.command == "plan":
        return handle_plan_or_run(args, allow_execute=False)
    if args.command == "run":
        return handle_plan_or_run(args, allow_execute=True)
    if args.command == "status":
        return handle_status(args)
    if args.command == "collect":
        return handle_collect(args)
    if args.command == "render":
        return handle_render(args)
    parser.error(f"Unknown command: {args.command}")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
