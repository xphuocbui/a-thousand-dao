#!/usr/bin/env python3
"""V4 Bespoke Twilight-Elder (__p2) Portrait Authoring Validator & OpenAI Batch Pipeline.

Reads hand-authored v4 twilight-elder briefs from:
  design/world/depth/art/portraits-p2/shard_{1..4}_w{1..3}.json
Validates them against context packs in:
  build/portraits-p2-v4/context/shard_{1..4}_w{1..3}.json
Assembles gold-standard xianxia prompts conditioned on each character's base P0 portrait
(`assets/portraits/cast/<key>.webp`), and runs OpenAI `/v1/images/edits` (sync `probe` or
50%-off Batch `submit`), `collect`, `contact-sheets`, and `install`.

STANDING POLICY (HARD-ENFORCED):
  - Model:   "gpt-image-2.6-sunburst" ONLY
  - Quality: "low" ONLY (NEVER medium or high)
  - Size:    "1024x1536"
  - Batch:   50%-off OpenAI Batch API `/v1/images/edits` (chunks <= 120 MB)
  - Budget:  Hard safety cap <= $6.50 USD
  - API key: Read from os.environ["OPENAI_API_KEY"] or Windows HKCU\\Environment; NEVER printed.

Usage (repo root, with `python -I`):
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py validate --wave w1
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py validate --wave all
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py prompts
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py probe --keys <k1,k2>
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py submit --confirm-spend
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py status
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py collect
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py contact-sheets
  python -I tools/asset-pipeline/portraits/paint_authored_p2.py install
"""

from __future__ import annotations

import argparse
import base64
import glob
import io
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
CONTEXT_DIR = REPO_ROOT / "build" / "portraits-p2-v4" / "context"
STAGE_DIR = REPO_ROOT / "build" / "portraits-p2-v4"
CHUNKS_DIR = STAGE_DIR / "chunks"
RAW_DIR = STAGE_DIR / "raw"
META_DIR = STAGE_DIR / "meta"
OUT_JSONL_DIR = STAGE_DIR / "batch_outputs"
QC_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "portraits-p2-v4"

AUTHORED_P2_DIR = REPO_ROOT / "design" / "world" / "depth" / "art" / "portraits-p2"
ART_DIR = REPO_ROOT / "design" / "world" / "depth" / "art"
QUERY_COMMON_GD = REPO_ROOT / "src" / "gameplay" / "session" / "query_common.gd"

PROMPTS_OUT = STAGE_DIR / "assembled_prompts.txt"
JOBS_OUT = STAGE_DIR / "jobs.json"
FAILED_OUT = STAGE_DIR / "failed.json"

ASSETS_PORTRAITS = REPO_ROOT / "assets" / "portraits"
CAST_DIR = ASSETS_PORTRAITS / "cast"
TYPE_DIR = ASSETS_PORTRAITS / "type"
PORTRAITS_JSON = ASSETS_PORTRAITS / "portraits.json"

# HARD-LOCKED MODEL PARAMETERS (STANDING USER POLICY)
MODEL = "gpt-image-2.6-sunburst"
QUALITY = "low"  # STRICTLY "low" ONLY
SIZE = "1024x1536"
TARGET_PX = (1024, 1536)
REF_MAX_SIDE = 768  # 512x768 2:3 ref
WEBP_QUALITY = 90
WEBP_METHOD = 6
JPEG_QUALITY = 90

OPENAI_FILES_URL = "https://api.openai.com/v1/files"
OPENAI_BATCHES_URL = "https://api.openai.com/v1/batches"
OPENAI_EDIT_URL = "https://api.openai.com/v1/images/edits"
BATCH_ENDPOINT = "/v1/images/edits"

MAX_CHUNK_BYTES = 120 * 1024 * 1024
EST_SYNC_EDIT_LOW_USD = 0.0204
EST_BATCH_EDIT_LOW_USD = 0.0102
DEFAULT_MAX_SPEND_USD = 6.50
MIN_AGE = 50
MAX_AGE = 85

# Exact style & usage blocks from paint_authored.py
XIANXIA_STYLE = (
    "A single painted character portrait for a historical grand-strategy game set in an original Chinese cultivation "
    "(xianxia) world of immortal cultivators. Chest-up, three-quarter view, eyes alive. Refined semi-realistic oil "
    "painting with soft, visible brushwork, in the manner of a luminous xianxia illustration: soft ethereal light on "
    "the face as if lit by moonlight or spirit-light, a gentle glowing rim light, a dark painterly background with "
    "drifting mist and faint motes of light. East Asian features (Vietnamese and Chinese). Cultivators dress as the "
    "immortals of a xianxia world: flowing, layered hanfu of silk and spirit-woven gauze, two or three crossed collars "
    "showing at the neck, wide sleeves that fall in long folds, borders embroidered with clouds, cranes, waves or "
    "flames, sashes hung with jade pendants and tassels, long hair dressed with jade or silver hairpins, a small crown "
    "or ribbons; clear, rich colours. Even a junior disciple's robe is graceful silk; only a mortal wears plain cotton. "
    "Power may show where it suits the person: a soft aura, wisps of qi or floating motes in the colour of their "
    "element, stronger for the stronger, but not in every portrait. Not wuxia: no rough leather, no work aprons, no "
    "gritty realism unless the person's story asks for it. No armour unless asked. No text, no letters, no frame, no "
    "border, no watermark, no signature; the figure fills the picture, head in the upper third."
)

USAGE = (
    "How it is used: this is one person's own portrait in the game's character window, shown large in a carved "
    "rosewood and brass frame, and also cropped to a small round medallion about 36 pixels across in rankings, "
    "tooltips and on the map. So the face must read at that small size: the head and shoulders form a clear "
    "silhouette, the face is lit, and the one or two things that make this person recognisable are big and simple, "
    "not fine detail. The clothing's cut and collar shows at a glance what they are (a sect disciple, a loose "
    "cultivator in a travel cloak, a mortal in work clothes). "
    "Cultivators are never ragged: no worn, frayed or patched clothes unless the person's story calls for it. "
    "No numbers, writing or symbols that could read as text."
)

IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/portraits/{folder}/{key}.webp"

[params]

compress/mode=1
compress/high_quality=false
compress/lossy_quality=0.85
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""

REQUIRED_SECTIONS: list[tuple[str, re.Pattern[str]]] = [
    ("The moment:", re.compile(r"\bThe moment\s*:", re.I)),
    ("Face", re.compile(r"\bFace\b\s*(?:\([^)]*\))?\s*:", re.I)),
    ("Hair:", re.compile(r"\bHair\s*:", re.I)),
    ("Body:", re.compile(r"\bBody\s*:", re.I)),
    ("Clothing:", re.compile(r"\bClothing\s*:", re.I)),
    ("Hands and objects:", re.compile(r"\bHands and objects\s*:", re.I)),
    ("Background:", re.compile(r"\bBackground\s*:", re.I)),
    ("Light:", re.compile(r"\bLight\s*:", re.I)),
    ("Expression:", re.compile(r"\bExpression\s*:", re.I)),
]

FACIAL_HAIR_RE = re.compile(
    r"\b(beard|beards|bearded|mustache|mustaches|moustache|moustaches|goatee|goatees|stubble|whisker|whiskers)\b",
    re.I,
)

LOOSE_ROYAL_SECT_RE = re.compile(
    r"\b(royal brocade|sovereign crown|imperial crown|sovereign diadem|sect seal|jade sect seal|"
    r"sect token|jade sect token|patriarch seal|sect uniform|sect emblem|sect crest)\b",
    re.I,
)

WAVES = ("w1", "w2", "w3")
SHARDS = (1, 2, 3, 4)


def get_openai_api_key() -> str:
    """Resolve OPENAI_API_KEY from os.environ or Windows HKCU\\Environment. Never print or log it."""
    val = os.environ.get("OPENAI_API_KEY", "").strip()
    if val:
        return val
    if sys.platform == "win32":
        try:
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
                reg_val, _ = winreg.QueryValueEx(key, "OPENAI_API_KEY")
                if reg_val and str(reg_val).strip():
                    return str(reg_val).strip()
        except OSError:
            pass
    raise RuntimeError("OPENAI_API_KEY not found in os.environ or HKCU\\Environment.")


def _atomic_write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with open(tmp, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    os.replace(tmp, path)


def _atomic_write_json(path: Path, obj: Any, indent: int = 2) -> None:
    _atomic_write_text(path, json.dumps(obj, ensure_ascii=False, indent=indent) + "\n")


def _ensure_stage_dirs() -> None:
    for d in (STAGE_DIR, CHUNKS_DIR, RAW_DIR, META_DIR, OUT_JSONL_DIR):
        d.mkdir(parents=True, exist_ok=True)
    gdignore = STAGE_DIR / ".gdignore"
    if not gdignore.exists():
        gdignore.write_text("", encoding="utf-8")


def load_canon_old_cast() -> set[str]:
    text = QUERY_COMMON_GD.read_text(encoding="utf-8")
    m = re.search(r"const CANON_OLD_CAST := \{(.*?)\}", text, re.S)
    if not m:
        raise RuntimeError(f"Could not locate CANON_OLD_CAST in {QUERY_COMMON_GD}")
    return set(re.findall(r'"([a-z0-9_]+)":\s*true', m.group(1)))


def load_dress_sheets() -> dict[str, str]:
    dress: dict[str, str] = {}
    base_dress = ART_DIR / "dress.json"
    if base_dress.is_file():
        dress.update(
            {k: v for k, v in json.loads(base_dress.read_text(encoding="utf-8")).items() if not k.startswith("_")}
        )
    for fp in sorted(glob.glob(str(ART_DIR / "portraits" / "*-dress.json"))):
        d = json.loads(Path(fp).read_text(encoding="utf-8"))
        dress.update({k: v for k, v in d.items() if not k.startswith("_")})
    return dress


def load_context_shards(
    waves: tuple[str, ...] = WAVES,
    shards: tuple[int, ...] = SHARDS,
) -> dict[str, dict[str, Any]]:
    """Load context records keyed by cast_key for the requested shards/waves."""
    by_key: dict[str, dict[str, Any]] = {}
    for s in shards:
        for w in waves:
            fp = CONTEXT_DIR / f"shard_{s}_{w}.json"
            if not fp.is_file():
                raise FileNotFoundError(f"Missing context shard: {fp}")
            doc = json.loads(fp.read_text(encoding="utf-8"))
            for rec in doc.get("people") or []:
                rk = rec["key"]
                rc = dict(rec)
                rc["_shard"] = s
                rc["_wave"] = w
                by_key[rk] = rc
    return by_key


def _word_count(text: str) -> int:
    return len(re.findall(r"\S+", text.strip()))


def _fourgrams(text: str) -> set[tuple[str, str, str, str]]:
    tokens = re.findall(r"[a-z0-9']+", text.lower())
    if len(tokens) < 4:
        return set()
    return {tuple(tokens[i : i + 4]) for i in range(len(tokens) - 3)}


def p0_fourgram_overlap(new_subject: str, p0_subject: str) -> float:
    g_new = _fourgrams(new_subject)
    g_p0 = _fourgrams(p0_subject)
    if not g_new or not g_p0:
        return 0.0
    return len(g_new & g_p0) / len(g_new)


def validate_entries(
    waves: tuple[str, ...] = WAVES,
    shards: tuple[int, ...] = SHARDS,
) -> tuple[list[dict[str, Any]], list[str]]:
    """Strictly validate authored shard_N_wK.json files. Returns (valid_records, errors)."""
    canon_old = load_canon_old_cast()
    ctx_by_key = load_context_shards(waves=waves, shards=shards)
    dress_sheets = load_dress_sheets()
    errors: list[str] = []
    seen_keys: dict[str, str] = {}
    loaded_records: list[dict[str, Any]] = []

    for s in shards:
        for w in waves:
            fp = AUTHORED_P2_DIR / f"shard_{s}_{w}.json"
            rel = fp.relative_to(REPO_ROOT).as_posix()
            if not fp.is_file():
                errors.append(f"MISSING FILE: {rel}")
                continue
            try:
                doc = json.loads(fp.read_text(encoding="utf-8"))
            except Exception as exc:
                errors.append(f"{rel}: invalid JSON: {exc}")
                continue

            if not isinstance(doc, dict) or not isinstance(doc.get("people"), list):
                errors.append(f"{rel}: must be a JSON object with a 'people' list")
                continue

            if doc.get("shard") not in (None, s):
                errors.append(f"{rel}: header 'shard' is {doc.get('shard')}, expected {s}")
            if doc.get("wave") not in (None, w):
                errors.append(f"{rel}: header 'wave' is {doc.get('wave')}, expected {w}")

            expected_here = {k for k, v in ctx_by_key.items() if v["_shard"] == s and v["_wave"] == w}
            found_here: set[str] = set()

            for idx, entry in enumerate(doc["people"]):
                if not isinstance(entry, dict):
                    errors.append(f"{rel}[{idx}]: entry is not an object")
                    continue
                k = str(entry.get("key") or "").strip()
                if not k:
                    errors.append(f"{rel}[{idx}]: missing 'key'")
                    continue
                loc = f"{rel}:{k}"

                if k in seen_keys:
                    errors.append(f"{loc}: duplicate key (already in {seen_keys[k]})")
                    continue
                seen_keys[k] = rel
                found_here.add(k)

                if k in canon_old:
                    errors.append(f"{loc}: LEAK — key is in CANON_OLD_CAST")
                    continue

                ctx = ctx_by_key.get(k)
                if ctx is None:
                    errors.append(f"{loc}: key not in target context for shard_{s}_{w}")
                    continue
                if ctx["_shard"] != s or ctx["_wave"] != w:
                    errors.append(
                        f"{loc}: wrong shard/wave (belongs in shard_{ctx['_shard']}_{ctx['_wave']})"
                    )

                # Required fields
                for req in ("key", "sex", "age", "dress", "imagined", "subject"):
                    if req not in entry:
                        errors.append(f"{loc}: missing required field '{req}'")

                sex = entry.get("sex")
                if sex not in ("m", "f"):
                    errors.append(f"{loc}: invalid sex={sex!r} (expected 'm' or 'f')")
                elif sex != ctx["sex"]:
                    errors.append(f"{loc}: sex={sex!r} mismatches context sex={ctx['sex']!r}")

                age = entry.get("age")
                if not isinstance(age, int) or not (MIN_AGE <= age <= MAX_AGE):
                    errors.append(f"{loc}: age={age!r} must be an integer in {MIN_AGE}..{MAX_AGE}")

                is_loose = not bool(str(ctx.get("sect") or "").strip())
                dress_val = entry.get("dress")
                if is_loose:
                    if dress_val not in (None, ""):
                        errors.append(f"{loc}: loose cultivator must have dress=null or '', got {dress_val!r}")
                else:
                    if not isinstance(dress_val, str) or not dress_val.strip():
                        errors.append(f"{loc}: sect cultivator ({ctx['sect']}) missing 'dress' key")
                    elif dress_val not in dress_sheets:
                        errors.append(f"{loc}: unknown dress key {dress_val!r}")

                imagined = str(entry.get("imagined") or "").strip()
                im_words = _word_count(imagined)
                if not (25 <= im_words <= 100):
                    errors.append(f"{loc}: 'imagined' has {im_words} words (required 25..100)")

                subject = str(entry.get("subject") or "").strip()
                subj_words = _word_count(subject)
                if not (180 <= subj_words <= 340):
                    errors.append(f"{loc}: 'subject' has {subj_words} words (required 180..340)")

                # 9 labelled sections in exact order
                last_pos = -1
                for label_name, pat in REQUIRED_SECTIONS:
                    m = pat.search(subject)
                    if not m:
                        errors.append(f"{loc}: 'subject' missing required section '{label_name}'")
                    else:
                        if m.start() <= last_pos:
                            errors.append(f"{loc}: 'subject' section '{label_name}' is out of order")
                        last_pos = m.start()

                if re.search(r"\bPower\s*:", subject, re.I):
                    errors.append(f"{loc}: 'subject' must not include a separate 'Power:' label")

                # Gender facial-hair guard
                if sex == "f":
                    for field_name, txt in (("imagined", imagined), ("subject", subject)):
                        fh_hits = FACIAL_HAIR_RE.findall(txt)
                        if fh_hits:
                            errors.append(
                                f"{loc}: female entry contains forbidden facial-hair word(s) in {field_name}: {sorted(set(fh_hits))}"
                            )

                # Loose-cultivator royal/sect guard
                if is_loose:
                    for field_name, txt in (("imagined", imagined), ("subject", subject)):
                        rs_hits = LOOSE_ROYAL_SECT_RE.findall(txt)
                        if rs_hits:
                            errors.append(
                                f"{loc}: loose cultivator contains forbidden royal/sect phrase(s) in {field_name}: {sorted(set(rs_hits))}"
                            )

                # Anti-copy check vs p0_subject
                overlap = p0_fourgram_overlap(subject, str(ctx.get("p0_subject") or ""))
                if overlap > 0.35:
                    errors.append(
                        f"{loc}: p0 4-gram overlap {overlap:.1%} exceeds 35% threshold (rewrite to avoid copying p0)"
                    )

                merged = dict(ctx)
                merged["authored_p2"] = entry
                merged["dress_key_resolved"] = dress_val or ""
                merged["dress_text_resolved"] = (
                    dress_sheets.get(dress_val, "") if (not is_loose and isinstance(dress_val, str)) else ""
                )
                loaded_records.append(merged)

            missing_here = sorted(expected_here - found_here)
            if missing_here:
                errors.append(
                    f"{rel}: missing {len(missing_here)} expected target(s): {', '.join(missing_here[:10])}"
                    + (" ..." if len(missing_here) > 10 else "")
                )

    return loaded_records, errors


def build_p2_prompt(rec: dict[str, Any]) -> tuple[str, Path]:
    """Assemble full OpenAI /v1/images/edits prompt matching gold-standard paint_authored.py + p0 continuity."""
    key = rec["key"]
    ref_path = CAST_DIR / f"{key}.webp"
    if not ref_path.is_file():
        raise FileNotFoundError(f"Missing base P0 portrait for {key}: {ref_path}")

    entry = rec["authored_p2"]
    sex = entry["sex"]
    age = int(entry["age"])
    sex_word = "woman" if sex == "f" else "man"
    pron = "her" if sex == "f" else "his"
    is_loose = not bool(str(rec.get("sect") or "").strip())

    # 1. Concise Continuity Reference header
    extra_rules: list[str] = []
    if sex == "f":
        extra_rules.append("strictly feminine features, ZERO facial hair")
    if is_loose:
        extra_rules.append("STRICT LOOSE-CULTIVATOR RULE: ZERO royal brocade, ZERO crown, ZERO sect seal")
    rule_clause = (" Rules: " + "; ".join(extra_rules) + ".") if extra_rules else ""

    continuity = (
        f"CONTINUITY REFERENCE: Preserve ONLY the attached p0 portrait's facial bone structure, eye shape/colour, "
        f"scars/marks, and identity ({rec.get('name', key)}) while painting the COMPLETELY NEW twilight-elder scene, "
        f"pose, lighting, and background described below, appearing about {age} years old.{rule_clause}"
    )

    parts = [continuity, XIANXIA_STYLE, USAGE]

    sheet = rec.get("dress_text_resolved") or rec.get("dress_text") or ""
    if not is_loose and sheet:
        parts.append(f"The sect's dress: {sheet}")

    parts.append(f"The subject, a twilight-elder {sex_word} who looks about {age}: {entry['subject'].strip()}")
    return "\n\n".join(parts), ref_path


def _load_records_for_paint(keys_filter: set[str] | None = None) -> list[dict[str, Any]]:
    records, errors = validate_entries(waves=WAVES, shards=SHARDS)
    if errors:
        preview = "\n  - ".join(errors[:25])
        raise SystemExit(
            f"REFUSED: Validation failed with {len(errors)} error(s):\n  - {preview}"
            + (f"\n  ... and {len(errors) - 25} more" if len(errors) > 25 else "")
        )
    if keys_filter:
        records = [r for r in records if r["key"] in keys_filter or f"{r['key']}__p2" in keys_filter]
        found = {r["key"] for r in records}
        missing = sorted(k[:-4] if k.endswith("__p2") else k for k in keys_filter)
        missing = [k for k in missing if k not in found]
        if missing:
            raise SystemExit(f"Requested key(s) not found in validated briefs: {', '.join(missing)}")
    return records


def encode_reference_data_uri(ref_webp: Path, fmt: str = "webp", max_side: int = REF_MAX_SIDE) -> str:
    with Image.open(ref_webp) as im:
        rgb = im.convert("RGB")
        if max(rgb.size) > max_side:
            rgb.thumbnail((max_side, max_side), Image.LANCZOS)
        buf = io.BytesIO()
        if fmt == "webp":
            rgb.save(buf, format="WEBP", quality=WEBP_QUALITY, method=4)
            mime = "image/webp"
        elif fmt == "jpeg":
            rgb.save(buf, format="JPEG", quality=JPEG_QUALITY, optimize=True)
            mime = "image/jpeg"
        elif fmt == "png":
            rgb.save(buf, format="PNG", optimize=True)
            mime = "image/png"
        else:
            raise ValueError(f"Unsupported reference format: {fmt}")
    b64 = base64.b64encode(buf.getvalue()).decode("ascii")
    return f"data:{mime};base64,{b64}"


def _webp_to_png_bytes(webp_path: Path, max_side: int = REF_MAX_SIDE) -> bytes:
    with Image.open(webp_path) as im:
        rgb = im.convert("RGB")
        if max(rgb.size) > max_side:
            rgb.thumbnail((max_side, max_side), Image.LANCZOS)
        buf = io.BytesIO()
        rgb.save(buf, format="PNG")
        return buf.getvalue()


def _make_job(rec: dict[str, Any]) -> dict[str, Any]:
    key = rec["key"]
    prompt, ref_path = build_p2_prompt(rec)
    out_key = f"{key}__p2"
    return {
        "base_key": key,
        "out_key": out_key,
        "custom_id": out_key,
        "name": rec.get("name", key),
        "sex": rec["authored_p2"]["sex"],
        "age": rec["authored_p2"]["age"],
        "realm": rec.get("realm", ""),
        "sect": rec.get("sect", "") or "",
        "ref_path": str(ref_path),
        "raw_path": str(RAW_DIR / f"{out_key}.webp"),
        "meta_path": str(META_DIR / f"{out_key}.json"),
        "dst_webp": str(CAST_DIR / f"{out_key}.webp"),
        "prompt": prompt,
    }


def build_batch_line(job: dict[str, Any], ref_fmt: str = "webp") -> bytes:
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"
    data_uri = encode_reference_data_uri(Path(job["ref_path"]), fmt=ref_fmt)
    record = {
        "custom_id": job["custom_id"],
        "method": "POST",
        "url": BATCH_ENDPOINT,
        "body": {
            "model": MODEL,
            "prompt": job["prompt"],
            "images": [{"image_url": data_uri}],
            "size": SIZE,
            "quality": QUALITY,
            "output_format": "webp",
        },
    }
    return (json.dumps(record, ensure_ascii=False) + "\n").encode("utf-8")


def _api_json_request(
    url: str,
    api_key: str,
    method: str = "GET",
    payload: dict[str, Any] | None = None,
    timeout: int = 120,
) -> dict[str, Any]:
    headers = {"Authorization": f"Bearer {api_key}"}
    data = None
    if payload is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as fh:
            return json.loads(fh.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:800]
        raise RuntimeError(f"HTTP {exc.code} from {url}: {body}") from exc


def _api_download_bytes(url: str, api_key: str, timeout: int = 300) -> bytes:
    req = urllib.request.Request(url, headers={"Authorization": f"Bearer {api_key}"}, method="GET")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as fh:
            return fh.read()
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:800]
        raise RuntimeError(f"HTTP {exc.code} downloading {url}: {body}") from exc


def _upload_batch_file(filepath: Path, api_key: str) -> dict[str, Any]:
    boundary = f"----P2V4Batch{uuid.uuid4().hex}"
    filename = filepath.name
    file_bytes = filepath.read_bytes()
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="purpose"\r\n\r\nbatch\r\n'.encode("utf-8"),
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{filename}"\r\n'
            f"Content-Type: application/jsonl\r\n\r\n"
        ).encode("utf-8"),
        file_bytes,
        f"\r\n--{boundary}--\r\n".encode("utf-8"),
    ]
    req = urllib.request.Request(
        OPENAI_FILES_URL,
        data=b"".join(parts),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=600) as fh:
            return json.loads(fh.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        msg = exc.read().decode("utf-8", errors="replace")[:800]
        raise RuntimeError(f"HTTP {exc.code} uploading {filename}: {msg}") from exc


def _create_batch(input_file_id: str, api_key: str, metadata: dict[str, str] | None = None) -> dict[str, Any]:
    payload: dict[str, Any] = {
        "input_file_id": input_file_id,
        "endpoint": BATCH_ENDPOINT,
        "completion_window": "24h",
    }
    if metadata:
        payload["metadata"] = metadata
    return _api_json_request(OPENAI_BATCHES_URL, api_key, method="POST", payload=payload, timeout=120)


def _call_direct_edit(prompt: str, ref_webp: Path, api_key: str) -> dict[str, Any]:
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"
    png_bytes = _webp_to_png_bytes(ref_webp, max_side=REF_MAX_SIDE)
    boundary = f"----P2V4Probe{uuid.uuid4().hex}"
    fields = {
        "model": MODEL,
        "prompt": prompt,
        "n": "1",
        "size": SIZE,
        "quality": QUALITY,
        "output_format": "webp",
    }
    chunks: list[bytes] = []
    for k, v in fields.items():
        chunks.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode("utf-8"))
    chunks.append(
        (
            f'--{boundary}\r\nContent-Disposition: form-data; name="image[]"; filename="{ref_webp.stem}.png"\r\n'
            f"Content-Type: image/png\r\n\r\n"
        ).encode("utf-8")
    )
    chunks.append(png_bytes)
    chunks.append(f"\r\n--{boundary}--\r\n".encode("utf-8"))
    req = urllib.request.Request(
        OPENAI_EDIT_URL,
        data=b"".join(chunks),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=600) as fh:
            return json.loads(fh.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        msg = exc.read().decode("utf-8", errors="replace")[:800]
        raise RuntimeError(f"HTTP {exc.code} from {OPENAI_EDIT_URL}: {msg}") from exc


def _estimate_cost_from_usage(usage: dict[str, Any] | None, batch_discount: bool) -> float:
    if not isinstance(usage, dict):
        return EST_BATCH_EDIT_LOW_USD if batch_discount else EST_SYNC_EDIT_LOW_USD
    in_det = usage.get("input_tokens_details") or {}
    out_det = usage.get("output_tokens_details") or {}
    text_in = int(in_det.get("text_tokens", 0) or 0)
    img_in = int(in_det.get("image_tokens", 0) or 0)
    img_out = int(out_det.get("image_tokens", usage.get("output_tokens", 0)) or 0)
    sync_calc = (text_in * 4.0 + img_in * 6.0 + img_out * 16.5) / 1_000_000.0
    if sync_calc <= 0.0:
        return EST_BATCH_EDIT_LOW_USD if batch_discount else EST_SYNC_EDIT_LOW_USD
    return round(sync_calc * (0.5 if batch_discount else 1.0), 5)


def _save_webp_and_meta(
    raw_bytes: bytes,
    job: dict[str, Any],
    usage: dict[str, Any] | None,
    batch_discount: bool,
) -> tuple[Path, float]:
    out_path = Path(job["raw_path"])
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(io.BytesIO(raw_bytes)) as im:
        rgb = im.convert("RGB")
        if rgb.size != TARGET_PX:
            rgb = rgb.resize(TARGET_PX, Image.LANCZOS)
        tmp_out = out_path.with_suffix(".webp.tmp")
        rgb.save(tmp_out, "WEBP", quality=WEBP_QUALITY, method=WEBP_METHOD)
        os.replace(tmp_out, out_path)

    est_cost = _estimate_cost_from_usage(usage, batch_discount=batch_discount)
    meta_path = Path(job["meta_path"])
    _atomic_write_json(
        meta_path,
        {
            "custom_id": job["custom_id"],
            "base_key": job["base_key"],
            "out_key": job["out_key"],
            "model": MODEL,
            "quality": QUALITY,
            "size": SIZE,
            "endpoint": BATCH_ENDPOINT,
            "batch_discount": "50%" if batch_discount else "none",
            "usage": usage,
            "est_cost_usd": est_cost,
            "ref_path": job["ref_path"],
            "prompt": job["prompt"],
        },
        indent=1,
    )
    return out_path, est_cost


def _load_jobs_state() -> dict[str, Any]:
    if JOBS_OUT.is_file():
        return json.loads(JOBS_OUT.read_text(encoding="utf-8"))
    return {
        "schema_version": 1,
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "endpoint": BATCH_ENDPOINT,
        "jobs": [],
    }


def _save_jobs_state(state: dict[str, Any]) -> None:
    _atomic_write_json(JOBS_OUT, state, indent=2)


def _already_handled_keys(state: dict[str, Any]) -> set[str]:
    handled: set[str] = {p.stem for p in RAW_DIR.glob("*__p2.webp") if p.stat().st_size > 0}
    for job in state.get("jobs", []):
        st = str(job.get("status") or "")
        if st in ("failed", "cancelled", "expired"):
            continue
        for cid in job.get("custom_ids") or []:
            handled.add(cid)
    return handled


def cmd_validate(args: argparse.Namespace) -> int:
    waves = WAVES if args.wave == "all" else (args.wave,)
    shards = (args.shard,) if args.shard else SHARDS
    records, errors = validate_entries(waves=waves, shards=shards)
    print(
        f"Validated wave={args.wave} shard={args.shard or 'all'}: "
        f"{len(records)} brief(s) checked, {len(errors)} error(s)."
    )
    if errors:
        for err in errors[:100]:
            print(f"  [ERR] {err}")
        if len(errors) > 100:
            print(f"  ... and {len(errors) - 100} more error(s)")
        return 1
    print("VALIDATE PASS (100% schema, coverage, CANON_OLD_CAST, gender, loose-cultivator, p0 anti-copy).")
    return 0


def cmd_prompts(args: argparse.Namespace) -> int:
    _ensure_stage_dirs()
    waves = WAVES if args.wave == "all" else (args.wave,)
    records, errors = validate_entries(waves=waves, shards=SHARDS)
    if errors:
        preview = "\n  - ".join(errors[:25])
        raise SystemExit(f"REFUSED: Validation failed ({len(errors)} errors):\n  - {preview}")

    lines = [
        f"# V4 Twilight-Elder (__p2) Assembled OpenAI Prompts — {len(records)} portrait(s)",
        f"# Model: {MODEL} | Quality: {QUALITY} | Size: {SIZE} | Endpoint: {BATCH_ENDPOINT}",
        "",
    ]
    for rec in records:
        prompt, _ = build_p2_prompt(rec)
        ap = rec["authored_p2"]
        lines.append(
            f"=== {rec['key']}__p2 | shard={rec['_shard']} {rec['_wave']} | CL={rec.get('content_level')} | "
            f"{rec.get('realm')} | sex={ap['sex']} | age={ap['age']} | sect={rec.get('sect') or 'LOOSE'} ==="
        )
        lines.append(prompt)
        lines.append("")

    _atomic_write_text(PROMPTS_OUT, "\n".join(lines))
    print(f"Wrote {len(records)} assembled prompt(s) -> {PROMPTS_OUT.relative_to(REPO_ROOT)}")
    return 0


def cmd_probe(args: argparse.Namespace) -> int:
    _ensure_stage_dirs()
    keys_filter = {k.strip() for k in args.keys.split(",") if k.strip()} if args.keys else None
    if not keys_filter:
        raise SystemExit("Pass --keys <k1,k2,...> to probe.")
    records = _load_records_for_paint(keys_filter)
    jobs = [_make_job(r) for r in records]
    est_cost = len(jobs) * EST_SYNC_EDIT_LOW_USD
    if est_cost > args.max_spend:
        raise SystemExit(f"REFUSED: Probe estimated sync cost ${est_cost:.2f} exceeds --max-spend ${args.max_spend:.2f}")

    api_key = get_openai_api_key()
    total_cost = 0.0
    for j in jobs:
        out_p = Path(j["raw_path"])
        if out_p.is_file() and out_p.stat().st_size > 0 and not args.force:
            print(f"[skip] {j['out_key']} already exists (pass --force to overwrite)")
            continue
        print(f"[probe] Direct /v1/images/edits for {j['out_key']}...", flush=True)
        resp = _call_direct_edit(j["prompt"], Path(j["ref_path"]), api_key)
        data_list = resp.get("data") or []
        if not data_list or not data_list[0].get("b64_json"):
            raise RuntimeError(f"Probe response for {j['out_key']} missing data[0].b64_json")
        raw_bytes = base64.b64decode(data_list[0]["b64_json"])
        saved_p, cost = _save_webp_and_meta(raw_bytes, j, resp.get("usage"), batch_discount=False)
        total_cost += cost
        print(f"  [OK] Saved {saved_p.relative_to(REPO_ROOT)} (~${cost:.4f})", flush=True)

    print(f"Probe complete ({len(jobs)} requested, ~${total_cost:.4f} USD).")
    return 0


def cmd_submit(args: argparse.Namespace) -> int:
    if not args.confirm_spend:
        raise SystemExit("REFUSED: 'submit' spends real OpenAI Batch API credits. Re-run with --confirm-spend.")

    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"

    _ensure_stage_dirs()
    keys_filter = {k.strip() for k in args.keys.split(",") if k.strip()} if args.keys else None
    records = _load_records_for_paint(keys_filter)
    jobs = [_make_job(r) for r in records]

    state = _load_jobs_state()
    if args.force and keys_filter:
        remaining = jobs
    else:
        handled = _already_handled_keys(state)
        remaining = [j for j in jobs if j["custom_id"] not in handled]

    if not remaining:
        print("Nothing left to submit — all target __p2 cast are already queued or collected.")
        return 0

    est_cost = len(remaining) * EST_BATCH_EDIT_LOW_USD
    if est_cost > args.max_spend:
        raise SystemExit(
            f"REFUSED: Estimated 50%-off Batch spend ${est_cost:.2f} exceeds --max-spend ${args.max_spend:.2f}!"
        )

    ref_fmt = args.ref_format or "webp"
    existing_chunk_idx = len([j for j in state.get("jobs", []) if j.get("kind") == "batch"])
    chunk_records: list[tuple[Path, list[str], int]] = []
    cur_buf = bytearray()
    cur_cids: list[str] = []

    def _flush_chunk() -> None:
        nonlocal existing_chunk_idx, cur_buf, cur_cids
        if not cur_cids:
            return
        existing_chunk_idx += 1
        cpath = CHUNKS_DIR / f"p2_v4_chunk_{existing_chunk_idx:02d}.jsonl"
        cpath.write_bytes(bytes(cur_buf))
        chunk_records.append((cpath, list(cur_cids), len(cur_buf)))
        cur_buf = bytearray()
        cur_cids = []

    for j in remaining:
        ln = build_batch_line(j, ref_fmt=ref_fmt)
        if cur_cids and len(cur_buf) + len(ln) > MAX_CHUNK_BYTES:
            _flush_chunk()
        cur_buf.extend(ln)
        cur_cids.append(j["custom_id"])
    _flush_chunk()

    print(
        f"Submitting {len(remaining)} portrait(s) across {len(chunk_records)} chunk(s) "
        f"(ref=image/{ref_fmt}, model={MODEL}, quality={QUALITY}, size={SIZE}, est=${est_cost:.2f} <= ${args.max_spend:.2f})...",
        flush=True,
    )

    api_key = get_openai_api_key()
    submitted: list[dict[str, Any]] = []
    for cpath, cids, nbytes in chunk_records:
        print(f"Uploading {cpath.name} ({len(cids)} reqs, {nbytes / (1024 * 1024):.2f} MB)...", flush=True)
        file_resp = _upload_batch_file(cpath, api_key)
        input_file_id = file_resp["id"]
        batch_resp = _create_batch(
            input_file_id,
            api_key,
            metadata={
                "purpose": "portraits_p2_v4_batch",
                "chunk": cpath.name,
                "ref_format": ref_fmt,
                "count": str(len(cids)),
            },
        )
        job_entry = {
            "kind": "batch",
            "chunk_file": cpath.name,
            "batch_id": batch_resp["id"],
            "input_file_id": input_file_id,
            "ref_format": ref_fmt,
            "count": len(cids),
            "bytes": nbytes,
            "custom_ids": cids,
            "status": batch_resp.get("status", "validating"),
            "request_counts": batch_resp.get("request_counts", {}),
            "output_file_id": batch_resp.get("output_file_id"),
            "error_file_id": batch_resp.get("error_file_id"),
            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "collected": False,
        }
        state["jobs"].append(job_entry)
        _save_jobs_state(state)
        submitted.append(job_entry)
        print(f"  -> batch {job_entry['batch_id']} (status={job_entry['status']}, count={len(cids)})", flush=True)

    if not args.no_verify_accept:
        print("Waiting 12s to confirm OpenAI accepts batch validation cleanly...", flush=True)
        time.sleep(12)
        for job_entry in submitted:
            resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{job_entry['batch_id']}", api_key, method="GET")
            job_entry["status"] = resp.get("status", job_entry["status"])
            job_entry["request_counts"] = resp.get("request_counts", {})
            job_entry["output_file_id"] = resp.get("output_file_id")
            job_entry["error_file_id"] = resp.get("error_file_id")
            if resp.get("errors"):
                job_entry["errors"] = resp["errors"]
            print(
                f"  -> {job_entry['batch_id']} ({job_entry['chunk_file']}): "
                f"status={job_entry['status']} counts={job_entry['request_counts']}",
                flush=True,
            )
            if job_entry["status"] == "failed":
                _save_jobs_state(state)
                raise SystemExit(f"Batch {job_entry['batch_id']} failed validation: {resp.get('errors')}")
        _save_jobs_state(state)

    print(f"SUBMIT COMPLETE: {len(submitted)} batch job(s) queued -> {JOBS_OUT.relative_to(REPO_ROOT)}")
    return 0


def cmd_status(_args: argparse.Namespace) -> int:
    state = _load_jobs_state()
    jobs = state.get("jobs") or []
    if not jobs:
        print(f"No batch jobs recorded in {JOBS_OUT.relative_to(REPO_ROOT)}.")
        return 0

    api_key = get_openai_api_key()
    tot_all = comp_all = fail_all = 0
    print(f"OpenAI Batch Jobs ({JOBS_OUT.relative_to(REPO_ROOT)}):")
    for job in jobs:
        bid = job["batch_id"]
        resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{bid}", api_key, method="GET")
        job["status"] = resp.get("status", job.get("status"))
        job["output_file_id"] = resp.get("output_file_id")
        job["error_file_id"] = resp.get("error_file_id")
        job["request_counts"] = resp.get("request_counts") or {}
        if resp.get("errors"):
            job["errors"] = resp["errors"]

        rc = job["request_counts"]
        comp = int(rc.get("completed", 0) or 0)
        fail = int(rc.get("failed", 0) or 0)
        tot = int(rc.get("total", job.get("count", 0)) or 0)
        if job.get("status") not in ("failed", "cancelled", "expired"):
            tot_all += tot
            comp_all += comp
            fail_all += fail
        print(
            f"  {bid} | {job.get('chunk_file', ''):24s} | status={job['status']:11s} | "
            f"{comp:3d}/{tot:3d} ok, {fail:2d} fail | collected={job.get('collected', False)}"
        )

    _save_jobs_state(state)
    print(f"Totals: {comp_all}/{tot_all} completed, {fail_all} failed.")
    return 0


def _decode_and_save_output_record(rec: dict[str, Any], job_by_cid: dict[str, dict[str, Any]]) -> tuple[bool, str, float]:
    cid = str(rec.get("custom_id") or "")
    resp = rec.get("response") or {}
    status_code = int(resp.get("status_code") or 0)
    body = resp.get("body") or {}
    err = rec.get("error")
    if err or status_code != 200:
        return False, f"HTTP {status_code}: {json.dumps(err or body, ensure_ascii=False)[:400]}", 0.0
    data_list = body.get("data") or []
    if not data_list or not data_list[0].get("b64_json"):
        return False, "Missing data[0].b64_json in batch response", 0.0

    raw_bytes = base64.b64decode(data_list[0]["b64_json"])
    jinfo = job_by_cid.get(cid)
    if jinfo is None:
        jinfo = {
            "custom_id": cid,
            "base_key": cid[:-4] if cid.endswith("__p2") else cid,
            "out_key": cid,
            "raw_path": str(RAW_DIR / f"{cid}.webp"),
            "meta_path": str(META_DIR / f"{cid}.json"),
            "ref_path": str(CAST_DIR / f"{cid[:-4]}.webp"),
            "prompt": "",
        }
    out_p, cost = _save_webp_and_meta(raw_bytes, jinfo, body.get("usage"), batch_discount=True)
    return True, f"saved {out_p.name} (~${cost:.5f})", cost


def cmd_collect(args: argparse.Namespace) -> int:
    _ensure_stage_dirs()
    records = _load_records_for_paint()
    job_by_cid = {f"{r['key']}__p2": _make_job(r) for r in records}

    state = _load_jobs_state()
    jobs = state.get("jobs") or []
    if not jobs:
        print(f"No batch jobs in {JOBS_OUT.relative_to(REPO_ROOT)}.")
        return 0

    api_key = get_openai_api_key()
    failures: list[dict[str, Any]] = []
    saved_now = 0
    total_cost = 0.0

    for job in jobs:
        bid = job["batch_id"]
        resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{bid}", api_key, method="GET")
        job["status"] = resp.get("status", job.get("status"))
        job["output_file_id"] = resp.get("output_file_id")
        job["error_file_id"] = resp.get("error_file_id")
        job["request_counts"] = resp.get("request_counts") or {}

        if job["status"] != "completed":
            print(f"[wait] {bid} ({job.get('chunk_file')}) is {job['status']} — skipping.")
            continue
        if job.get("collected") and not args.force:
            print(f"[skip] {bid} already collected.")
            continue

        out_fid = job.get("output_file_id")
        if out_fid:
            print(f"Downloading output for {bid}...", flush=True)
            out_bytes = _api_download_bytes(f"{OPENAI_FILES_URL}/{out_fid}/content", api_key)
            (OUT_JSONL_DIR / f"{bid}_output.jsonl").write_bytes(out_bytes)
            for ln in out_bytes.decode("utf-8").splitlines():
                if not ln.strip():
                    continue
                rec = json.loads(ln)
                ok, msg, cost = _decode_and_save_output_record(rec, job_by_cid)
                if ok:
                    saved_now += 1
                    total_cost += cost
                else:
                    failures.append({"batch_id": bid, "custom_id": rec.get("custom_id"), "error": msg})

        err_fid = job.get("error_file_id")
        if err_fid:
            err_bytes = _api_download_bytes(f"{OPENAI_FILES_URL}/{err_fid}/content", api_key)
            (OUT_JSONL_DIR / f"{bid}_error.jsonl").write_bytes(err_bytes)
            for ln in err_bytes.decode("utf-8").splitlines():
                if not ln.strip():
                    continue
                rec = json.loads(ln)
                failures.append(
                    {"batch_id": bid, "custom_id": rec.get("custom_id"), "error": rec.get("error") or rec.get("response")}
                )

        job["collected"] = True
        _save_jobs_state(state)

    _atomic_write_json(FAILED_OUT, {"count": len(failures), "failures": failures}, indent=2)
    collected_keys = sorted(p.stem[:-4] for p in RAW_DIR.glob("*__p2.webp") if p.stat().st_size > 0)
    sheets = [] if args.no_sheets or not collected_keys else _build_pair_contact_sheets(collected_keys, pairs_per_sheet=20)
    print(
        f"\nCOLLECT SUMMARY:\n"
        f"  Decoded this run   : {saved_now} (~${total_cost:.3f} est. 50%-off cost)\n"
        f"  Total raw __p2     : {len(collected_keys)} / {len(records)}\n"
        f"  Failed requests    : {len(failures)} (logged -> {FAILED_OUT.relative_to(REPO_ROOT)})\n"
        f"  QC contact sheets  : {len(sheets)} sheet(s) in {QC_DIR.relative_to(REPO_ROOT)}"
    )
    return 0


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for cand in (
        "C:/Windows/Fonts/consola.ttf",
        "C:/Windows/Fonts/segoeui.ttf",
        "C:/Windows/Fonts/arial.ttf",
    ):
        if os.path.exists(cand):
            try:
                return ImageFont.truetype(cand, size)
            except OSError:
                continue
    return ImageFont.load_default()


def _build_pair_contact_sheets(
    base_keys: list[str], pairs_per_sheet: int = 20, prefix: str = "qc_p2_v4_"
) -> list[Path]:
    QC_DIR.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    cols = 4
    tw, th = 160, 240
    igap = 4
    cell_w = tw * 2 + igap
    label_h = 26
    gx, gy = 14, 14
    margin = 18
    hdr_h = 34
    font_hdr = _load_font(18)
    font_lbl = _load_font(12)
    font_bdg = _load_font(11)

    for sheet_idx, start in enumerate(range(0, len(base_keys), pairs_per_sheet), 1):
        chunk = base_keys[start : start + pairs_per_sheet]
        rows = (len(chunk) + cols - 1) // cols
        sw = margin * 2 + cols * cell_w + (cols - 1) * gx
        sh = margin * 2 + hdr_h + rows * (th + label_h) + (rows - 1) * gy
        sheet = Image.new("RGB", (sw, sh), (18, 18, 22))
        draw = ImageDraw.Draw(sheet)
        draw.text(
            (margin, margin + 4),
            f"V4 Bespoke Twilight (__p2) QC Sheet {sheet_idx:02d} ({start + 1}-{start + len(chunk)} / {len(base_keys)})",
            fill=(238, 214, 148),
            font=font_hdr,
        )
        for idx, bk in enumerate(chunk):
            r, c = divmod(idx, cols)
            x = margin + c * (cell_w + gx)
            y = margin + hdr_h + r * (th + label_h + gy)
            p0 = CAST_DIR / f"{bk}.webp"
            p2 = RAW_DIR / f"{bk}__p2.webp"
            if not p2.is_file():
                p2 = CAST_DIR / f"{bk}__p2.webp"

            for off, src, badge in ((0, p0, "P0"), (tw + igap, p2, "NEW")):
                if src.is_file():
                    with Image.open(src) as im:
                        tile = im.convert("RGB").resize((tw, th), Image.LANCZOS)
                    sheet.paste(tile, (x + off, y))
                    draw.rectangle([x + off + 4, y + 4, x + off + 36, y + 20], fill=(18, 16, 20))
                    draw.text((x + off + 7, y + 5), badge, fill=(238, 214, 148), font=font_bdg)
                else:
                    draw.rectangle([x + off, y, x + off + tw - 1, y + th - 1], fill=(42, 22, 28), outline=(170, 60, 70))
                    draw.text((x + off + 8, y + th // 2 - 6), f"MISS {badge}", fill=(230, 140, 150), font=font_bdg)
            draw.rectangle([x, y + th, x + cell_w - 1, y + th + label_h - 1], fill=(28, 28, 34))
            draw.text((x + 6, y + th + 6), f"{start + idx + 1:03d}. {bk}", fill=(232, 228, 218), font=font_lbl)

        out_path = QC_DIR / f"{prefix}{sheet_idx:02d}.png"
        sheet.save(out_path, "PNG")
        written.append(out_path)
    return written


def cmd_contact_sheets(args: argparse.Namespace) -> int:
    if args.keys:
        base_keys = sorted({k.strip()[:-4] if k.strip().endswith("__p2") else k.strip() for k in args.keys.split(",") if k.strip()})
    else:
        base_keys = sorted(p.stem[:-4] for p in RAW_DIR.glob("*__p2.webp") if p.stat().st_size > 0)
    if not base_keys:
        raise SystemExit(f"No raw *__p2.webp files found in {RAW_DIR.relative_to(REPO_ROOT)}.")
    written = _build_pair_contact_sheets(base_keys, pairs_per_sheet=args.pairs_per_sheet, prefix=args.prefix)
    print(f"Wrote {len(written)} contact sheet(s) -> {QC_DIR.relative_to(REPO_ROOT)}")
    return 0


def _write_import_file(folder: str, key: str, force: bool = False) -> bool:
    imp_path = ASSETS_PORTRAITS / folder / f"{key}.webp.import"
    if imp_path.is_file() and not force:
        return False
    content = IMPORT_TEMPLATE.format(folder=folder, key=key)
    with open(imp_path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(content)
    return True


def cmd_install(args: argparse.Namespace) -> int:
    records = _load_records_for_paint()
    target_out_keys = [f"{r['key']}__p2" for r in records]
    missing = [ok for ok in target_out_keys if not (RAW_DIR / f"{ok}.webp").is_file()]
    if missing and not args.partial:
        raise SystemExit(
            f"Missing {len(missing)} raw __p2 WebP(s) (e.g. {', '.join(missing[:10])}). "
            f"Re-run with --partial to install completed subset."
        )

    installed = 0
    imports_written = 0
    total_bytes = 0
    for out_key in target_out_keys:
        raw_p = RAW_DIR / f"{out_key}.webp"
        if not raw_p.is_file():
            continue
        dst_p = CAST_DIR / f"{out_key}.webp"
        if args.force or not dst_p.is_file() or raw_p.stat().st_mtime > dst_p.stat().st_mtime:
            with Image.open(raw_p) as im:
                rgb = im.convert("RGB")
                if rgb.size != TARGET_PX:
                    rgb = rgb.resize(TARGET_PX, Image.LANCZOS)
                rgb.save(dst_p, "WEBP", quality=WEBP_QUALITY, method=WEBP_METHOD)
        total_bytes += dst_p.stat().st_size
        if _write_import_file("cast", out_key, force=args.force_imports):
            imports_written += 1
        installed += 1

    idx = json.loads(PORTRAITS_JSON.read_text(encoding="utf-8"))
    idx["type"] = sorted(p.stem for p in TYPE_DIR.glob("*.webp"))
    idx["cast"] = sorted(p.stem for p in CAST_DIR.glob("*.webp"))
    with open(PORTRAITS_JSON, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(json.dumps(idx, ensure_ascii=False, indent=1))

    p1_keys = [k for k in idx["cast"] if k.endswith("__p1")]
    p2_keys = [k for k in idx["cast"] if k.endswith("__p2")]
    print(
        f"INSTALLED OK:\n"
        f"  Installed __p2 WebPs : {installed} ({total_bytes / 1e6:.2f} MB)\n"
        f"  New .webp.import     : {imports_written}\n"
        f"  portraits.json total : cast={len(idx['cast'])} (__p1={len(p1_keys)}, __p2={len(p2_keys)}), type={len(idx['type'])}"
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="V4 Bespoke Twilight-Elder (__p2) portrait validator and OpenAI pipeline.")
    sub = p.add_subparsers(dest="cmd", required=True)

    p_val = sub.add_parser("validate", help="Validate authored shard_N_wK.json briefs.")
    p_val.add_argument("--wave", choices=("w1", "w2", "w3", "all"), default="all")
    p_val.add_argument("--shard", type=int, choices=(1, 2, 3, 4), default=0)

    p_prm = sub.add_parser("prompts", help="Dump assembled OpenAI prompts to build/portraits-p2-v4/assembled_prompts.txt.")
    p_prm.add_argument("--wave", choices=("w1", "w2", "w3", "all"), default="all")

    p_prb = sub.add_parser("probe", help="Direct /v1/images/edits call for specific keys.")
    p_prb.add_argument("--keys", required=True, help="Comma-separated base keys (or <key>__p2).")
    p_prb.add_argument("--max-spend", type=float, default=1.00)
    p_prb.add_argument("--force", action="store_true")

    p_sub = sub.add_parser("submit", help="Submit 50%%-off OpenAI Batch API /v1/images/edits jobs.")
    p_sub.add_argument("--confirm-spend", action="store_true")
    p_sub.add_argument("--keys", default="", help="Optional comma-separated keys subset.")
    p_sub.add_argument("--ref-format", choices=("webp", "jpeg", "png"), default="webp")
    p_sub.add_argument("--max-spend", type=float, default=DEFAULT_MAX_SPEND_USD)
    p_sub.add_argument("--force", action="store_true")
    p_sub.add_argument("--no-verify-accept", action="store_true")

    sub.add_parser("status", help="Poll OpenAI Batch job status.")

    p_col = sub.add_parser("collect", help="Download completed batch outputs and generate QC contact sheets.")
    p_col.add_argument("--force", action="store_true")
    p_col.add_argument("--no-sheets", action="store_true")

    p_cs = sub.add_parser("contact-sheets", help="Generate side-by-side P0 | NEW contact sheets.")
    p_cs.add_argument("--keys", default="", help="Optional comma-separated keys.")
    p_cs.add_argument("--pairs-per-sheet", type=int, default=20)
    p_cs.add_argument("--prefix", default="qc_p2_v4_", help="Output sheet filename prefix.")

    p_ins = sub.add_parser("install", help="Install raw __p2 WebPs into assets/portraits/cast/ and update portraits.json.")
    p_ins.add_argument("--partial", action="store_true")
    p_ins.add_argument("--force", action="store_true")
    p_ins.add_argument("--force-imports", action="store_true")
    return p


def main() -> int:
    args = build_parser().parse_args()
    if args.cmd == "validate":
        return cmd_validate(args)
    if args.cmd == "prompts":
        return cmd_prompts(args)
    if args.cmd == "probe":
        return cmd_probe(args)
    if args.cmd == "submit":
        return cmd_submit(args)
    if args.cmd == "status":
        return cmd_status(args)
    if args.cmd == "collect":
        return cmd_collect(args)
    if args.cmd == "contact-sheets":
        return cmd_contact_sheets(args)
    if args.cmd == "install":
        return cmd_install(args)
    raise SystemExit(f"Unknown command: {args.cmd}")


if __name__ == "__main__":
    sys.exit(main())
