#!/usr/bin/env python3
"""CL >= 5 Living Human Cast — Old (__p2) Life-Phase Portraits via OpenAI Batch API (50%-off).

Builds, verifies, submits, collects, and installs missing Old (`__p2`) twilight-elder
portraits for all living human `content_level >= 5` fixed-cast characters who already have
a base `assets/portraits/cast/<key>.webp` P0 portrait, do NOT yet have `__p2`, and are NOT
already visually/canonically old in their P0 portrait.

STANDING POLICY (HARD-ENFORCED):
  - Model:   "gpt-image-2.6-sunburst" ONLY
  - Quality: "low" ONLY (NEVER medium or high)
  - Size:    "1024x1536" (matches all existing 1024x1536 cast WebPs)
  - Batch:   50%-off OpenAI Batch API `/v1/images/edits` (chunks <= 120 MB)
  - Budget:  Hard safety cap <= $6.00 USD (est. ~$3.00-$3.60 for ~364 portraits at 50%-off)
  - API key: Read from os.environ["OPENAI_API_KEY"] or Windows HKCU\\Environment; NEVER printed.

Staging:  build/portraits-cl5-old/
  - canon_old_cl5.json      (audited already-old P0 cast skipped -> candidates for CANON_OLD_CAST)
  - manifest.json           (full queue + metadata)
  - planned_prompts.txt     (human-readable prompt dump)
  - probe_config.json       (verified image_url MIME/encoding from `probe`)
  - jobs.json               (submitted OpenAI Batch job IDs, chunks, statuses, counts)
  - chunks/                 (JSONL chunk files, each <= 120 MB)
  - raw/                    (collected 1024x1536 `<key>__p2.webp` images)
  - meta/                   (per-portrait usage & prompt records)
  - failed.json             (any failed custom_ids for clean retry)
QC Out:   production/qa/evidence/portraits-cl5-old/
Install:  assets/portraits/cast/<key>__p2.webp + .webp.import + assets/portraits/portraits.json

Usage (repo root, with `python -I`):
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py plan
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py probe
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py submit --confirm-spend
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py status
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py collect
  python -I tools/asset-pipeline/portraits/gen_cl5_old_batch.py install
"""

from __future__ import annotations

import argparse
import base64
import glob
import hashlib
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
STAGE_DIR = REPO_ROOT / "build" / "portraits-cl5-old"
CHUNKS_DIR = STAGE_DIR / "chunks"
RAW_DIR = STAGE_DIR / "raw"
META_DIR = STAGE_DIR / "meta"
OUT_JSONL_DIR = STAGE_DIR / "batch_outputs"
QC_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "portraits-cl5-old"

CANON_OLD_OUT = STAGE_DIR / "canon_old_cl5.json"
MANIFEST_OUT = STAGE_DIR / "manifest.json"
PROMPTS_OUT = STAGE_DIR / "planned_prompts.txt"
PROBE_CONFIG_OUT = STAGE_DIR / "probe_config.json"
JOBS_OUT = STAGE_DIR / "jobs.json"
FAILED_OUT = STAGE_DIR / "failed.json"

ASSETS_PORTRAITS = REPO_ROOT / "assets" / "portraits"
CAST_DIR = ASSETS_PORTRAITS / "cast"
TYPE_DIR = ASSETS_PORTRAITS / "type"
PORTRAITS_JSON = ASSETS_PORTRAITS / "portraits.json"
WORLD_HISTORY_JSON = REPO_ROOT / "assets" / "data" / "world_history.json"
WORLD_CONTINENT_JSON = REPO_ROOT / "assets" / "data" / "world_continent.json"
ART_DIR = REPO_ROOT / "design" / "world" / "depth" / "art"

# HARD-LOCKED MODEL PARAMETERS (STANDING USER POLICY)
MODEL = "gpt-image-2.6-sunburst"
QUALITY = "low"  # STRICTLY "low" ONLY — NEVER medium or high
SIZE = "1024x1536"
TARGET_PX = (1024, 1536)
REF_MAX_SIDE = 768  # 512x768 exact 2:3 ref -> crisp facial likeness, compact JSONL (~25 MB total)
WEBP_QUALITY = 90
WEBP_METHOD = 6
JPEG_QUALITY = 90

OPENAI_FILES_URL = "https://api.openai.com/v1/files"
OPENAI_BATCHES_URL = "https://api.openai.com/v1/batches"
BATCH_ENDPOINT = "/v1/images/edits"

# Chunking & Spend Guard
MAX_CHUNK_BYTES = 120 * 1024 * 1024  # 120 MB max per JSONL chunk (safely below OpenAI 200 MB cap)
EST_SYNC_EDIT_LOW_USD = 0.0204  # Measured live: ~1319 text + 704 img in, 664 img out
EST_BATCH_EDIT_LOW_USD = 0.0102  # 50%-off Batch API (exact half of measured sync edit cost)
DEFAULT_MAX_SPEND_USD = 6.00

# Already in src/gameplay/session/query_common.gd CANON_OLD_CAST (excluded from the 413 audit)
EXISTING_CANON_OLD_CAST: set[str] = {
    "mac_quy_khu",
    "thoi_khinh_hong",
    "ngu_tran_bac",
}

# Audited CL >= 5 living human cast whose existing P0 portrait is ALREADY unmistakably elderly
# (verified against both world_history appearance / authored portrait brief AND visual P0 WebP inspection).
# Skipped from __p2 generation and exported to build/portraits-cl5-old/canon_old_cl5.json for
# follow-up addition to CANON_OLD_CAST in query_common.gd.
CANON_OLD_CL5_VERIFIED: dict[str, str] = {
    "lu_tan_ha": "P0 ap_age=90; tiny deeply wrinkled white-haired old woman in rain",
    "bo_toa_tuyet": "P0 ap_age=86; tiny ancient white-bearded man in frost-white straw cape",
    "bo_tan_chieu": "P0 ap_age=85; bent 85-year-old man with sparse white hair in reed cape",
    "ha_thinh_tung": "P0 ap_age=85; long thin deeply lined old man with long white hair and beard",
    "su_ngung_mac": "P0 ap_age=85; bent frail extremely old woman with sparse snow-white hair",
    "tong_toa_van": "P0 ap_age=85; very old thin hermit with sparse white hair and long white beard",
    "uy_dan_duong": "P0 ap_age=85; gaunt silver-skinned old man with long white hair and beard",
    "phi_thoa_y": "P0 ap_age=80; tiny bent wrinkled 80-year-old woman with pure white hair",
    "thai_le_tuyet": "P0 ap_age=78; small delicate very old shaved-head woman under white hood",
    "chung_tan_huong": "P0 ap_age=75; huge slow old caster with deep folds and thin white hair/beard",
    "nhiem_thanh_lam": "P0 ap_age=75; deeply lined 75-year-old white-haired woman with indigo-dyed hands",
    "diem_tu_to": "P0 ap_age=72; gaunt deeply creased old man with long white hair and white beard",
    "dong_hong_lo": "P0 ap_age=72; short broad 72-year-old man with bald crown and ring of white hair",
    "mai_le_tuyen": "P0 ap_age=72; round laughing 72-year-old woman with thick white hair",
    "tuong_bach_luyen": "P0 ap_age=72; lean deeply lined old man with silver-grey hair and white goatee",
    "ham_tan_chung": "P0 ap_age=70; stooped 70-year-old man with thinning grey hair and pointed grey beard",
    "khau_thien_tu": "P0 ap_age=70; long-armed deeply lined old hunter with grey hair and frost-white brows",
    "lang_mac_khanh": "P0 ap_age=70; leathery 70-year-old charcoal burner with thin grey hair",
    "mai_thu_dien": "P0 ap_age=70; bent 70-year-old farmer with deeply creased face, white hair and beard",
    "mao_khai_dan": "P0 ap_age=70; bent deeply lined 70-year-old man with thin white hair and white beard",
    "phung_xich_kim": "P0 ap_age=70; stooped hollow-cheeked old smith with short iron-grey hair",
    "quy_thu_luy": "P0 ap_age=70; gaunt frail ash-grey old woman with white braided hair",
    "ta_cuu_duong": "P0 ap_age=70; thin upright old scholar with white hair and long white beard",
    "tieu_thua_am": "P0 ap_age=70; broad deeply tanned old man with thick white hair and white beard",
    "tuong_lau_thanh": "P0 ap_age=70; bony creased old man with sparse white hair and long wispy white beard",
    "can_tung_han": "P0 ap_age=68; gaunt long-boned old man with frost-white brows and thin white hair",
    "ha_tinh_can": "P0 ap_age=68; small frail sun-dark deeply lined old woman with white hair",
    "phan_co_dang": "P0 ap_age=68; small wrinkled wind-polished elderly woman with iron-grey hair",
    "ta_thanh_thuoc": "P0 ap_age=68; stooped deeply wrinkled elderly woman with white hair",
    "muc_tiem_uyen": "P0 ap_age=66; thin stooped 66-year-old man with sunken cheeks and thin white hair",
    "bang_lanh_toi": "P0 ap_age=65; thin 65-year-old man with sparse white beard and thin white hair",
    "bao_nham_tinh": "P0 ap_age=65; deeply stooped leathery 65-year-old man with thin white hair",
    "bao_thu_xuong": "P0 ap_age=65; soft-spoken 65-year-old man with deeply lined face and thin white hair",
    "boc_tram_chu": "P0 ap_age=65; barrel-chested old drinker with bushy white brows, white moustache and white hair",
    "cat_chau_nuong": "P0 ap_age=65; plump wrinkled elderly woman with white-and-grey coiled hair",
    "cu_thuy_bach": "P0 ap_age=65; tall bony weathered 65-year-old woman with deep lines and grey-white hair",
    "duong_kho_chi": "P0 ap_age=65; deeply furrowed 65-year-old man with long white hair and pointed white beard",
    "tiet_han_mai": "P0 ap_age=65; thin stooped deeply lined 65-year-old woman with thin white hair",
    "uong_muc_dich": "P0 ap_age=65; deeply weathered white-haired 65-year-old herder",
    "quan_hoai_son": "P0 ap_age=64; craggy ancient patriarch with full silver-white beard and thick silver-grey hair",
    "diem_hai_tao": "P0 ap_age=62; salt-cracked wrinkled elderly woman with full white hair",
    "kien_muc_hai": "P0 ap_age=62; deeply gaunt hollowed old mariner with thin white-grey hair and grey beard",
    "tong_thoi_kim": "P0 ap_age=62; heavily wrinkled bald old smith with ring of white stubble",
    "boc_thu_chung": "P0 ap_age=60; stooped kindly elderly herder with full white beard and thin white hair",
    "khong_duong_quy": "P0 ap_age=60; small stooped wrinkled elderly woman with full white-grey hair",
    "quach_tiep_van": "P0 ap_age=60; small stooped deeply wrinkled elderly man with thin grey hair",
    "su_truong_ngam": "P0 ap_age=60; bald deeply lined elderly chronicler with long braided white-grey beard",
    "tat_hanh_vu": "P0 ap_age=60; wiry deeply seamed old man with wild white hair and thick white brows",
    "tram_tich_duong": "P0 ap_age=60; heavy-jowled deeply lined elder with thin white-grey hair and grey beard",
}

# Reused exact luminous Song/Tang xianxia painterly style block (matches gen_s4_aging_and_generics.py)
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

ELEMENT_COLOUR: dict[str, str] = {
    "kim": "silver-white",
    "moc": "emerald jade-green",
    "thuy": "deep sapphire-blue",
    "hoa": "crimson-gold",
    "tho": "warm ochre-gold",
    "bang": "crystalline ice-blue",
    "loi": "bright violet-white",
    "phong": "pale cyan-silver",
    "am": "velvety indigo-violet",
    "quang": "radiant golden-white",
    "hon": "shifting iridescent mist",
    "huyet": "deep ruby-crimson",
    "hu_khong": "starlit silver-indigo",
}

# Varied dignified twilight-elder poses & hand placements (deliberately avoiding repeating
# the same upturned palm or jade-seal display on every portrait).
POSE_VARIANTS: list[str] = [
    "shoulders angled three-quarters left with head turned calmly toward the viewer, hands folded quietly inside wide layered sleeves",
    "shoulders angled three-quarters right with a serene unhurried gaze, arms relaxed naturally at the sides as evening breeze stirs the outer mantle",
    "standing upright in quiet contemplation with chin slightly raised, one aged hand resting lightly along the lapel collar while the other remains lowered out of frame",
    "seated unhurriedly in three-quarter profile glancing gently back toward the viewer, hands resting calmly on the knees beneath draped sleeves",
    "leaning subtly forward in an attentive elder posture, one hand lightly holding the edge of a folded travel cloak or outer robe drape",
    "turned three-quarters right with shoulders squared in calm twilight dignity, hands clasped serenely behind the back so the layered collar and silhouette read cleanly",
    "chest-up three-quarter left view with head tilted gently in quiet reflection, one hand resting loosely over a weathered wooden balustrade or stone rail",
    "relaxed unhurried three-quarter stance facing slightly leftward, one hand tucked into the opposite sleeve cuff while gazing steadily with quiet wisdom",
    "composed upright three-quarter portrait with a slight thoughtful half-turn of the head, fingers resting calmly along the woven sash knot",
    "standing in tranquil stillness facing nearly front-three-quarter, both shoulders draped gracefully in an outer mist-gauze shawl with arms lowered naturally",
    "turned gently three-quarters left beside weathered mountain timber, one hand poised quietly near a plain ceramic tea cup rising with faint steam",
    "dignified three-quarter right angle with eyes calm and deep-set, wearing a serene wistful half-smile with hands resting calmly out of frame below the chest",
]

# Varied twilight / dusk / moonlit / atmospheric lighting & backgrounds
LIGHTING_BACKDROP_VARIANTS: list[str] = [
    "soft silver autumn moonlight from upper left against blurred dark mountain pines and drifting twilight fog",
    "warm copper-amber dusk sunlight grazing one cheekbone against misty distant mountain ridges and fading clouds",
    "cool pale dawn fog over weathered temple stone steps with crisp blue-silver rim light along the shoulders and silver hair",
    "gentle warm paper-lantern glow under rain-darkened wooden eaves, muted indigo twilight mist swirling behind",
    "crisp winter twilight above frost-dusted cliff stones, cool pale starlight catching the hairline and collar folds",
    "quiet amber incense haze inside a shadowed timber pavilion, soft diffused side-light illuminating the weathered face",
    "late-afternoon golden light filtering through blurred bamboo leaves and drifting autumn dust motes",
    "misty lakeside dusk with cool slate-blue reflection light from below-left and faint drifting spirit-motes in the distance",
    "deep indigo evening sky above high cloud-veiled stone terraces, luminous pale moon-rim tracing head and shoulders",
    "warm hearth-amber side light against blurred dark courtyard shutters and drifting night mist",
]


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


def load_context() -> tuple[
    list[dict[str, Any]],
    dict[str, dict[str, Any]],
    dict[str, dict[str, Any]],
    dict[str, str],
    dict[str, dict[str, Any]],
]:
    """Load world_history people, cast_builds, authored p0 portrait entries, dress sheets, and sects."""
    wh = json.loads(WORLD_HISTORY_JSON.read_text(encoding="utf-8"))
    people = [p for p in wh.get("people", []) if isinstance(p, dict) and p.get("key")]
    cast_builds = wh.get("cast_builds") or {}

    cont = json.loads(WORLD_CONTINENT_JSON.read_text(encoding="utf-8"))
    sects = {s["key"]: s for s in cont.get("great_sects", []) + cont.get("minor_sects", [])}

    authored: dict[str, dict[str, Any]] = {}
    for fp in sorted(glob.glob(str(ART_DIR / "portraits" / "**" / "*.json"), recursive=True)):
        try:
            doc = json.loads(Path(fp).read_text(encoding="utf-8"))
        except Exception:
            continue
        for item in doc.get("people") or []:
            if isinstance(item, dict) and item.get("key"):
                authored[item["key"]] = item

    dress: dict[str, str] = {}
    base_dress = ART_DIR / "dress.json"
    if base_dress.is_file():
        dress.update(
            {k: v for k, v in json.loads(base_dress.read_text(encoding="utf-8")).items() if not k.startswith("_")}
        )
    for fp in sorted(glob.glob(str(ART_DIR / "portraits" / "*-dress.json"))):
        d = json.loads(Path(fp).read_text(encoding="utf-8"))
        dress.update({k: v for k, v in d.items() if not k.startswith("_")})

    return people, cast_builds, authored, dress, sects


def _dominant_element_colour(cast_key: str, person: dict[str, Any], cast_builds: dict[str, Any]) -> str:
    build = cast_builds.get(cast_key) if isinstance(cast_builds, dict) else None
    root = (build.get("root") if isinstance(build, dict) else None) or person.get("root") or {}
    merged: dict[str, float] = {}
    for src in (root.get("elements") or {}, root.get("variants") or {}):
        if isinstance(src, dict):
            for k, v in src.items():
                try:
                    merged[str(k)] = max(merged.get(str(k), 0.0), float(v))
                except (TypeError, ValueError):
                    pass
    if merged:
        top = max(merged, key=merged.get)
        if top in ELEMENT_COLOUR:
            return ELEMENT_COLOUR[top]
    return "pale spirit-gold and misty silver"


def _sect_dress_sheet(person: dict[str, Any], ap: dict[str, Any], dress: dict[str, str]) -> str:
    dkey = ap.get("dress") or ""
    if dkey and dkey in dress:
        return dress[dkey]
    sect = person.get("sect") or ""
    for cand in (f"x:{sect}", sect):
        if cand and cand in dress:
            return dress[cand]
    return ""


def _extract_face_hair_anchors(subject: str, max_chars: int = 340) -> str:
    """Extract facial/hair identity cues from the p0 brief (never copying p0's pose or background)."""
    txt = " ".join(str(subject or "").split())
    chunks: list[str] = []
    for marker in ("Face", "Hair"):
        idx = txt.find(marker)
        if idx >= 0:
            sub = txt[idx:]
            end = len(sub)
            for stop in ("Body:", "Clothing:", "Hands", "Power:", "Background:", "Light:", "Expression:"):
                si = sub.find(stop)
                if 0 < si < end:
                    end = si
            piece = sub[:end].strip()
            if piece:
                chunks.append(piece)
    combined = " ".join(chunks) if chunks else txt
    # Strip explicit youth/middle-age phrases from p0 anchor so they never fight old-age rendering
    combined = re.sub(
        r"\b(of\s+)?(about\s+|appearing\s+about\s+|in\s+looks,?\s*)?(twenty|thirty|forty|fifty)(-[a-z]+)?(\s+in\s+looks)?\b",
        "",
        combined,
        flags=re.I,
    )
    combined = re.sub(r"\s+([,.;:])", r"\1", combined)
    combined = re.sub(r"([,;:])\s*\.", ".", combined)
    combined = re.sub(r",\s*,", ",", combined)
    combined = re.sub(r"\s{2,}", " ", combined).strip()
    if len(combined) <= max_chars:
        return combined
    cut = combined[:max_chars]
    last_dot = cut.rfind(". ")
    if last_dot > max_chars // 2:
        return cut[: last_dot + 1]
    return cut.rstrip(" ,;") + "."


def _pick_variant(cast_key: str, pool: list[str], salt: str) -> str:
    digest = hashlib.sha256(f"{salt}:{cast_key}".encode("utf-8")).digest()
    idx = int.from_bytes(digest[:4], "big") % len(pool)
    return pool[idx]


def build_old_p2_prompt(
    cast_key: str,
    person: dict[str, Any],
    ap: dict[str, Any],
    cast_builds: dict[str, Any],
    dress: dict[str, str],
) -> tuple[str, Path]:
    """Assemble an image-conditioned Old (__p2, 92%+ lifespan twilight elder) prompt."""
    ref_path = CAST_DIR / f"{cast_key}.webp"
    if not ref_path.is_file():
        raise FileNotFoundError(f"Missing base portrait for {cast_key}: {ref_path}")

    sex_code = "f" if (person.get("sex") == "F" or ap.get("sex") == "f") else "m"
    sex_word = "woman" if sex_code == "f" else "man"
    pron = "her" if sex_code == "f" else "his"
    subj_pron = "she" if sex_code == "f" else "he"

    base_ap_age = int(ap.get("age") or 36)
    realm = str(person.get("realm") or "truc_co")
    is_loose = not bool(str(person.get("sect") or "").strip())
    elem_col = _dominant_element_colour(cast_key, person, cast_builds)
    sheet = _sect_dress_sheet(person, ap, dress)

    name = str(person.get("name") or cast_key)
    gloss = str(person.get("gloss") or "")
    role = str(person.get("role") or "")
    appearance = " ".join(str(person.get("appearance") or "").split())
    tr = person.get("traits") or {}
    pers = ", ".join(str(t).lower() for t in (tr.get("personality") or []))

    p0_anchor = _extract_face_hair_anchors(ap.get("subject", ""), max_chars=320)
    pose_desc = _pick_variant(cast_key, POSE_VARIANTS, "pose")
    backdrop_desc = _pick_variant(cast_key, LIGHTING_BACKDROP_VARIANTS, "light")

    # Target apparent twilight-elder age (92%+ of realm lifespan)
    if base_ap_age <= 32:
        target_age = 68 if realm in ("nguyen_anh", "ket_dan") else 70
    elif base_ap_age <= 48:
        target_age = 72 if realm in ("nguyen_anh", "ket_dan") else 74
    else:
        target_age = min(80, max(72, base_ap_age + 18))

    if sex_code == "f":
        hair_aging = (
            f"gleaming silver-white hair (or dark hair heavily streaked with silver-white from temples and crown), "
            f"gracefully dressed in a dignified mature feminine chignon or elder bun secured with a refined "
            f"{'plain weathered wood or simple jade hairpin (NO royal crown)' if is_loose else 'jade or silver elder hairpin or modest elder comb'}"
        )
        face_aging = (
            f"unmistakably aged into a venerable elderly {sex_word} appearing about {target_age} — refined fine "
            f"wrinkles around the eyes, gentle creases at the corners of the mouth and cheeks, softened noble jaw, "
            f"and serene deeply experienced eyes holding decades of Dao contemplation (strictly feminine features, "
            f"no facial hair)"
        )
    else:
        hair_aging = (
            f"silver-white or heavily grey-streaked hair gathered cleanly into a weathered elder topknot secured "
            f"with a {'simple plain wood, bone, or iron pin (NO sovereign crown)' if is_loose else 'modest silver, bronze, or jade elder pin or elder cap'}, "
            f"with matching silver-grey brows and dignified neatly kept silver-white/grey beard or elder stubble "
            f"consistent with {pron} face"
        )
        face_aging = (
            f"unmistakably aged into a venerable elderly {sex_word} appearing about {target_age} — dignified "
            f"weathered lines across the forehead and around the eyes, deeper creases beside the nose and mouth, "
            f"slightly gaunt seasoned cheekbones, and calm fathomless eyes reflecting the twilight of a long life"
        )

    if is_loose:
        robes_desc = (
            f"refined, travel-weathered solitary hermit layered silk robes in subdued natural tones matching "
            f"{pron} personal palette (strictly loose-cultivator attire — NEVER royal brocade, NEVER palace gold "
            f"embroidery, NEVER a sovereign crown, NEVER a carved jade sect seal), draped comfortably with "
            f"soft aged silk folds and {pron} signature humble personal motif"
        )
    elif realm == "nguyen_anh":
        robes_desc = (
            f"dignified, weathered senior-patriarch layered spirit-silk robes of {pron} sect with three crisp "
            f"crossed collars subtly embroidered in antique gold or silver thread and a drifting translucent "
            f"elder gauze mantle, dignified rather than ostentatious"
        )
    elif realm == "ket_dan":
        robes_desc = (
            f"dignified senior-elder layered spirit-silk robes of {pron} sect with three crossed collars edged "
            f"in understated silver or muted gold cloud-scroll embroidery and softly weathered silk folds "
            f"befitting a twilight Core Formation elder"
        )
    else:
        robes_desc = (
            f"neat, softly weathered elder-disciple or senior-steward layered silk robes of {pron} sect with "
            f"crossed collars and restrained classic trim — graceful aged cultivator silk without imperial "
            f"crowns or excessive royal ostentation"
        )

    if realm == "nguyen_anh":
        aura_desc = (
            f"a hushed, majestic twilight Nascent Soul aura of faint shimmering {elem_col} qi motes drifting "
            f"tranquilly in the dusk air behind {pron} shoulders"
        )
    elif realm == "ket_dan":
        aura_desc = (
            f"a quiet, measured twilight Core Formation aura of subtle {elem_col} qi wisps and soft drifting "
            f"spirit-motes catching the rim light"
        )
    else:
        aura_desc = (
            f"only a whisper-faint, gentle shimmer of {elem_col} spirit-motes near the twilight rim light — "
            f"calm and restrained rather than overpowering"
        )

    continuity = (
        f"CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME {sex_word} ({name}) earlier "
        f"in life. Preserve {pron} EXACT facial bone structure, eye shape and iris colour, nose, brows, skin "
        f"undertone, and any distinctive personal scars or birthmarks so {subj_pron} is immediately recognisable "
        f"as the same individual — NOW {face_aging}, having crossed the twilight (92%+) of {pron} lifespan. "
        f"Repaint a COMPLETELY NEW twilight-elder portrait with {hair_aging}, NEW aged attire, NEW pose, NEW "
        f"lighting, and NEW atmospheric background (do NOT copy the reference pose, hand position, or backdrop, "
        f"and do NOT hold up an upturned palm of glowing qi or display a jade seal). "
        f"{'STRICT LOOSE-CULTIVATOR RULE: ZERO royal brocade, ZERO sovereign crown, ZERO jade sect seal! ' if is_loose else ''}"
        f"Keep luminous Song/Tang xianxia oil-painting brushwork, chest-up three-quarter framing, head in upper third."
    )

    parts = [continuity, XIANXIA_STYLE, USAGE]
    if sheet and not is_loose:
        parts.append(f"The sect's dress: {sheet}")
    elif sheet and is_loose:
        parts.append(
            f"Personal loose-cultivator attire note (strictly non-sect, NO royal brocade, NO crown, NO sect seal): {sheet}"
        )

    identity_line = f"{name}" + (f" ({gloss})" if gloss else "") + (f", {role}" if role else "")
    if pers:
        identity_line += f"; temperament: {pers}"

    motif_line = f"Canon personal appearance & motif to keep recognisable: {appearance} " if appearance else ""
    subject_block = (
        f"The subject, an aged twilight-elder {sex_word} ({identity_line}), now appearing about {target_age}: "
        f"{motif_line}"
        f"Facial & identity anchors carried faithfully from earlier life: {p0_anchor} "
        f"Twilight aging & hair: {face_aging}; {hair_aging}. "
        f"Attire: {subj_pron.capitalize()} wears {robes_desc}. "
        f"Aura: {aura_desc}. "
        f"Pose & composition: {pose_desc}. "
        f"Lighting & backdrop: {backdrop_desc}. "
        f"Strictly no text, no Chinese/Vietnamese characters, no glyphs, no frames, no borders, no watermarks."
    )
    parts.append(subject_block)
    return "\n\n".join(parts), ref_path


def audit_and_build_queue() -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, int]]:
    """Audit all living human CL >= 5 cast missing __p2 and separate canon-old vs paint queue."""
    people, cast_builds, authored, dress, _sects = load_context()
    existing_webps = {p.stem for p in CAST_DIR.glob("*.webp")}
    existing_p2 = {s[:-4] for s in existing_webps if s.endswith("__p2")}

    queue: list[dict[str, Any]] = []
    canon_old_records: list[dict[str, Any]] = []
    counts = {
        "total_people": len(people),
        "living_cl5_base_no_p2_excl_existing_canon_old": 0,
        "canon_old_skipped": 0,
        "to_paint": 0,
        "loose_to_paint": 0,
        "sect_to_paint": 0,
    }

    for p in people:
        k = p["key"]
        if not p.get("alive", True):
            continue
        cl = int(p.get("content_level") or 0)
        if cl < 5:
            continue
        if k not in existing_webps:
            continue
        if k in existing_p2:
            continue
        if k in EXISTING_CANON_OLD_CAST:
            continue

        counts["living_cl5_base_no_p2_excl_existing_canon_old"] += 1
        ap = authored.get(k, {})

        if k in CANON_OLD_CL5_VERIFIED:
            counts["canon_old_skipped"] += 1
            canon_old_records.append(
                {
                    "key": k,
                    "name": p.get("name", ""),
                    "sex": p.get("sex", ""),
                    "realm": p.get("realm", ""),
                    "content_level": cl,
                    "sect": p.get("sect", "") or "",
                    "p0_apparent_age": ap.get("age"),
                    "appearance": p.get("appearance", ""),
                    "reason": CANON_OLD_CL5_VERIFIED[k],
                }
            )
            continue

        prompt, ref_path = build_old_p2_prompt(k, p, ap, cast_builds, dress)
        is_loose = not bool(str(p.get("sect") or "").strip())
        if is_loose:
            counts["loose_to_paint"] += 1
        else:
            counts["sect_to_paint"] += 1

        queue.append(
            {
                "base_key": k,
                "out_key": f"{k}__p2",
                "custom_id": f"{k}__p2",
                "name": p.get("name", ""),
                "sex": p.get("sex", ""),
                "realm": p.get("realm", ""),
                "content_level": cl,
                "sect": p.get("sect", "") or "",
                "is_loose": is_loose,
                "p0_apparent_age": ap.get("age"),
                "ref_path": str(ref_path),
                "raw_path": str(RAW_DIR / f"{k}__p2.webp"),
                "meta_path": str(META_DIR / f"{k}__p2.json"),
                "dst_webp": str(CAST_DIR / f"{k}__p2.webp"),
                "prompt": prompt,
            }
        )

    # Sort deterministically: highest CL first, then highest realm, then key
    realm_order = {"hoa_than": 0, "nguyen_anh": 1, "ket_dan": 2, "truc_co": 3, "luyen_khi": 4}
    queue.sort(key=lambda r: (-r["content_level"], realm_order.get(r["realm"], 9), r["base_key"]))
    canon_old_records.sort(key=lambda r: (-(r.get("p0_apparent_age") or 0), r["key"]))
    counts["to_paint"] = len(queue)
    return queue, canon_old_records, counts


def encode_reference_data_uri(ref_webp: Path, fmt: str = "webp", max_side: int = REF_MAX_SIDE) -> str:
    """Encode a reference portrait WebP as a compact data URI (`image/webp`, `image/jpeg`, or `image/png`)."""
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


def build_batch_line(job: dict[str, Any], ref_fmt: str = "webp") -> bytes:
    """Build one OpenAI Batch JSONL request line for `/v1/images/edits`."""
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
    boundary = f"----CL5OldBatch{uuid.uuid4().hex}"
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
    body = b"".join(parts)
    req = urllib.request.Request(
        OPENAI_FILES_URL,
        data=body,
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
    """Return custom_ids already collected in raw/ OR present in any non-failed/non-cancelled batch job."""
    handled: set[str] = {p.stem for p in RAW_DIR.glob("*__p2.webp") if p.stat().st_size > 0}
    for job in state.get("jobs", []):
        st = str(job.get("status") or "")
        if st in ("failed", "cancelled", "expired"):
            continue
        for cid in job.get("custom_ids") or []:
            handled.add(cid)
    return handled


def _write_canon_old_and_manifest(
    queue: list[dict[str, Any]],
    canon_old_records: list[dict[str, Any]],
    counts: dict[str, int],
) -> None:
    _ensure_stage_dirs()
    _atomic_write_json(
        CANON_OLD_OUT,
        {
            "description": (
                "CL >= 5 living human cast whose existing P0 portrait is already visually/canonically elderly. "
                "Excluded from __p2 Old portrait painting; candidates to add to CANON_OLD_CAST in "
                "src/gameplay/session/query_common.gd."
            ),
            "existing_canon_old_cast": sorted(EXISTING_CANON_OLD_CAST),
            "count": len(canon_old_records),
            "keys": [r["key"] for r in canon_old_records],
            "records": canon_old_records,
        },
        indent=2,
    )
    _atomic_write_json(
        MANIFEST_OUT,
        {
            "model": MODEL,
            "quality": QUALITY,
            "size": SIZE,
            "endpoint": BATCH_ENDPOINT,
            "counts": counts,
            "queue": [
                {
                    "base_key": j["base_key"],
                    "out_key": j["out_key"],
                    "name": j["name"],
                    "sex": j["sex"],
                    "realm": j["realm"],
                    "content_level": j["content_level"],
                    "sect": j["sect"],
                    "is_loose": j["is_loose"],
                    "p0_apparent_age": j["p0_apparent_age"],
                }
                for j in queue
            ],
        },
        indent=2,
    )


def _estimate_chunks(queue: list[dict[str, Any]], ref_fmt: str = "webp") -> list[dict[str, Any]]:
    """Measure exact JSONL chunk count and byte sizes without uploading."""
    chunks: list[dict[str, Any]] = []
    cur_count = 0
    cur_bytes = 0
    for j in queue:
        ln_bytes = len(build_batch_line(j, ref_fmt=ref_fmt))
        if cur_count > 0 and cur_bytes + ln_bytes > MAX_CHUNK_BYTES:
            chunks.append({"count": cur_count, "bytes": cur_bytes})
            cur_count = 0
            cur_bytes = 0
        cur_count += 1
        cur_bytes += ln_bytes
    if cur_count > 0:
        chunks.append({"count": cur_count, "bytes": cur_bytes})
    return chunks


def _estimate_cost_from_usage(usage: dict[str, Any] | None) -> float:
    """Estimate 50%-off Batch USD cost from response usage."""
    if not isinstance(usage, dict):
        return EST_BATCH_EDIT_LOW_USD
    in_det = usage.get("input_tokens_details") or {}
    out_det = usage.get("output_tokens_details") or {}
    text_in = int(in_det.get("text_tokens", 0) or 0)
    img_in = int(in_det.get("image_tokens", 0) or 0)
    img_out = int(out_det.get("image_tokens", usage.get("output_tokens", 0)) or 0)
    sync_calc = (text_in * 4.0 + img_in * 6.0 + img_out * 16.5) / 1_000_000.0
    if sync_calc <= 0.0:
        return EST_BATCH_EDIT_LOW_USD
    return round(sync_calc * 0.5, 5)


def cmd_plan(args: argparse.Namespace) -> int:
    queue, canon_old_records, counts = audit_and_build_queue()
    _write_canon_old_and_manifest(queue, canon_old_records, counts)

    # Dump full prompt list for inspection
    plines = [
        f"# CL >= 5 Old (__p2) Portrait Batch Plan — {len(queue)} queued | {len(canon_old_records)} canon-old skipped",
        f"# Model: {MODEL} | Quality: {QUALITY} | Size: {SIZE} | Endpoint: {BATCH_ENDPOINT}",
        "",
    ]
    for j in queue:
        plines.append(
            f"=== {j['out_key']} | CL={j['content_level']} | {j['realm']} | {j['sex']} | "
            f"sect={j['sect'] or 'LOOSE'} | p0_age={j['p0_apparent_age']} ==="
        )
        plines.append(j["prompt"])
        plines.append("")
    _atomic_write_text(PROMPTS_OUT, "\n".join(plines))

    ref_fmt = args.ref_format
    if not ref_fmt and PROBE_CONFIG_OUT.is_file():
        ref_fmt = json.loads(PROBE_CONFIG_OUT.read_text(encoding="utf-8")).get("ref_format", "webp")
    ref_fmt = ref_fmt or "webp"

    state = _load_jobs_state()
    handled = _already_handled_keys(state)
    remaining = [j for j in queue if j["custom_id"] not in handled]

    chunks = _estimate_chunks(remaining, ref_fmt=ref_fmt)
    total_mb = sum(c["bytes"] for c in chunks) / (1024 * 1024)
    est_batch_all = len(queue) * EST_BATCH_EDIT_LOW_USD
    est_batch_rem = len(remaining) * EST_BATCH_EDIT_LOW_USD
    est_sync_all = len(queue) * EST_SYNC_EDIT_LOW_USD

    realms: dict[str, int] = {}
    for j in queue:
        realms[j["realm"]] = realms.get(j["realm"], 0) + 1

    print(f"CL >= 5 Old (__p2) Batch Plan")
    print(f"  Audited living CL>=5 cast (base webp, no __p2, excl. 3 CANON_OLD_CAST): {counts['living_cl5_base_no_p2_excl_existing_canon_old']}")
    print(f"  Canon-old P0 skipped (saved -> {CANON_OLD_OUT.relative_to(REPO_ROOT)}) : {counts['canon_old_skipped']}")
    print(f"  Total needing __p2 portraits                                          : {len(queue)}")
    print(f"    - By realm   : {realms}")
    print(f"    - Sect/Loose : {counts['sect_to_paint']} sect | {counts['loose_to_paint']} loose")
    print(f"  Already probed/queued/collected                                       : {len(queue) - len(remaining)}")
    print(f"  Remaining to submit                                                   : {len(remaining)}")
    print(f"  Model / Quality / Size / Endpoint : {MODEL} / {QUALITY} / {SIZE} / {BATCH_ENDPOINT}")
    print(f"  Ref image encoding (512x768)      : image/{ref_fmt}")
    print(f"  JSONL chunks (<= {MAX_CHUNK_BYTES // (1024*1024)} MB each)      : {len(chunks)} chunk(s), {total_mb:.2f} MB total")
    for idx, c in enumerate(chunks, 1):
        print(f"    - chunk_{idx:02d}.jsonl : {c['count']} reqs, {c['bytes'] / (1024 * 1024):.2f} MB")
    print(f"  50%-off Batch cost estimate       : ~${est_batch_all:.2f} USD total (~${est_batch_rem:.2f} remaining; vs ~${est_sync_all:.2f} sync)")
    print(f"  Hard spend cap                    : ${DEFAULT_MAX_SPEND_USD:.2f} USD")
    print(f"  Prompt dump                       : {PROMPTS_OUT.relative_to(REPO_ROOT)}")
    return 0


def _decode_and_save_output_record(
    rec: dict[str, Any],
    job_by_cid: dict[str, dict[str, Any]],
) -> tuple[bool, str, float]:
    """Decode one Batch output JSONL line and save 1024x1536 WebP to raw/ + meta JSON."""
    cid = str(rec.get("custom_id") or "")
    resp = rec.get("response") or {}
    status_code = int(resp.get("status_code") or 0)
    body = resp.get("body") or {}
    err = rec.get("error")

    if err or status_code != 200:
        err_msg = json.dumps(err or body, ensure_ascii=False)[:400]
        return False, f"HTTP {status_code}: {err_msg}", 0.0

    data_list = body.get("data") or []
    if not data_list or not data_list[0].get("b64_json"):
        return False, "Missing data[0].b64_json in batch response", 0.0

    raw_bytes = base64.b64decode(data_list[0]["b64_json"])
    out_path = RAW_DIR / f"{cid}.webp"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(io.BytesIO(raw_bytes)) as im:
        rgb = im.convert("RGB")
        if rgb.size != TARGET_PX:
            rgb = rgb.resize(TARGET_PX, Image.LANCZOS)
        tmp_out = out_path.with_suffix(".webp.tmp")
        rgb.save(tmp_out, "WEBP", quality=WEBP_QUALITY, method=WEBP_METHOD)
        os.replace(tmp_out, out_path)

    usage = body.get("usage")
    est_cost = _estimate_cost_from_usage(usage)
    jinfo = job_by_cid.get(cid, {})
    meta_path = META_DIR / f"{cid}.json"
    _atomic_write_json(
        meta_path,
        {
            "custom_id": cid,
            "base_key": jinfo.get("base_key", cid[:-4] if cid.endswith("__p2") else cid),
            "out_key": cid,
            "model": MODEL,
            "quality": QUALITY,
            "size": SIZE,
            "endpoint": BATCH_ENDPOINT,
            "batch_discount": "50%",
            "usage": usage,
            "est_batch_cost_usd": est_cost,
            "ref_path": jinfo.get("ref_path"),
            "prompt": jinfo.get("prompt"),
        },
        indent=1,
    )
    return True, f"saved {out_path.name} ({out_path.stat().st_size / 1024:.1f} KB, ~${est_cost:.5f})", est_cost


def cmd_probe(args: argparse.Namespace) -> int:
    """Submit a 1-request Batch probe to verify /v1/images/edits schema & image_url MIME support."""
    queue, canon_old_records, counts = audit_and_build_queue()
    _write_canon_old_and_manifest(queue, canon_old_records, counts)
    if not queue:
        print("Queue is empty — nothing to probe.")
        return 0

    target = queue[0]
    if args.key:
        matches = [j for j in queue if j["base_key"] == args.key or j["out_key"] == args.key]
        if not matches:
            raise SystemExit(f"Probe key not found in queue: {args.key}")
        target = matches[0]

    api_key = get_openai_api_key()
    state = _load_jobs_state()
    job_by_cid = {j["custom_id"]: j for j in queue}

    formats_to_try = [args.ref_format] if args.ref_format else ["webp", "jpeg", "png"]
    last_failure = ""

    for fmt in formats_to_try:
        probe_jsonl = CHUNKS_DIR / f"probe_{target['out_key']}_{fmt}.jsonl"
        line_bytes = build_batch_line(target, ref_fmt=fmt)
        probe_jsonl.write_bytes(line_bytes)

        print(
            f"[probe] Testing image/{fmt} for {target['out_key']} "
            f"({len(line_bytes) / 1024:.1f} KB JSONL)...",
            flush=True,
        )
        file_resp = _upload_batch_file(probe_jsonl, api_key)
        input_file_id = file_resp["id"]
        batch_resp = _create_batch(
            input_file_id,
            api_key,
            metadata={"purpose": "cl5_old_p2_probe", "ref_format": fmt, "custom_id": target["custom_id"]},
        )
        batch_id = batch_resp["id"]
        status = str(batch_resp.get("status") or "validating")
        print(f"  -> batch {batch_id} created (status={status}, file={input_file_id})", flush=True)

        # Poll until batch either fails, completes, or reaches in_progress and waits up to wait_seconds
        t0 = time.monotonic()
        poll_interval = 6
        saw_in_progress_at: float | None = None
        while True:
            resp = _api_json_request(f"{OPENAI_BATCHES_URL}/{batch_id}", api_key, method="GET")
            status = str(resp.get("status") or status)
            rc = resp.get("request_counts") or {}
            elapsed = time.monotonic() - t0
            print(
                f"  [{elapsed:5.1f}s] status={status} counts={rc}",
                flush=True,
            )
            if status in ("failed", "expired", "cancelled"):
                errs = resp.get("errors")
                err_fid = resp.get("error_file_id")
                err_detail = json.dumps(errs, ensure_ascii=False)[:600] if errs else ""
                if err_fid:
                    err_txt = _api_download_bytes(f"{OPENAI_FILES_URL}/{err_fid}/content", api_key).decode(
                        "utf-8", errors="replace"
                    )[:600]
                    err_detail += f" | error_file: {err_txt}"
                last_failure = f"fmt={fmt} batch {batch_id} {status}: {err_detail}"
                print(f"  [!] Probe failed: {last_failure}", flush=True)
                state["jobs"].append(
                    {
                        "kind": "probe",
                        "chunk_file": probe_jsonl.name,
                        "batch_id": batch_id,
                        "input_file_id": input_file_id,
                        "ref_format": fmt,
                        "count": 1,
                        "bytes": len(line_bytes),
                        "custom_ids": [target["custom_id"]],
                        "status": status,
                        "request_counts": rc,
                        "output_file_id": resp.get("output_file_id"),
                        "error_file_id": err_fid,
                        "errors": errs,
                        "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                        "collected": False,
                    }
                )
                _save_jobs_state(state)
                break

            if status == "completed":
                out_fid = resp.get("output_file_id")
                err_fid = resp.get("error_file_id")
                if err_fid and not out_fid:
                    err_txt = _api_download_bytes(f"{OPENAI_FILES_URL}/{err_fid}/content", api_key).decode(
                        "utf-8", errors="replace"
                    )[:600]
                    last_failure = f"fmt={fmt} batch {batch_id} completed with error_file only: {err_txt}"
                    print(f"  [!] Probe request error: {last_failure}", flush=True)
                    state["jobs"].append(
                        {
                            "kind": "probe",
                            "chunk_file": probe_jsonl.name,
                            "batch_id": batch_id,
                            "input_file_id": input_file_id,
                            "ref_format": fmt,
                            "count": 1,
                            "bytes": len(line_bytes),
                            "custom_ids": [target["custom_id"]],
                            "status": "failed",
                            "request_counts": rc,
                            "output_file_id": out_fid,
                            "error_file_id": err_fid,
                            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                            "collected": False,
                        }
                    )
                    _save_jobs_state(state)
                    break

                # Check output JSONL for HTTP 200
                out_bytes = _api_download_bytes(f"{OPENAI_FILES_URL}/{out_fid}/content", api_key)
                (OUT_JSONL_DIR / f"{batch_id}_output.jsonl").write_bytes(out_bytes)
                lines = [ln for ln in out_bytes.decode("utf-8").splitlines() if ln.strip()]
                rec = json.loads(lines[0])
                ok, msg, cost = _decode_and_save_output_record(rec, job_by_cid)
                if not ok:
                    last_failure = f"fmt={fmt} batch {batch_id} inner error: {msg}"
                    print(f"  [!] Probe inner failure: {last_failure}", flush=True)
                    state["jobs"].append(
                        {
                            "kind": "probe",
                            "chunk_file": probe_jsonl.name,
                            "batch_id": batch_id,
                            "input_file_id": input_file_id,
                            "ref_format": fmt,
                            "count": 1,
                            "bytes": len(line_bytes),
                            "custom_ids": [target["custom_id"]],
                            "status": "failed",
                            "request_counts": rc,
                            "output_file_id": out_fid,
                            "error_file_id": err_fid,
                            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                            "collected": False,
                        }
                    )
                    _save_jobs_state(state)
                    break

                print(f"  [OK] Probe COMPLETED & DECODED: {msg}", flush=True)
                state["jobs"].append(
                    {
                        "kind": "probe",
                        "chunk_file": probe_jsonl.name,
                        "batch_id": batch_id,
                        "input_file_id": input_file_id,
                        "ref_format": fmt,
                        "count": 1,
                        "bytes": len(line_bytes),
                        "custom_ids": [target["custom_id"]],
                        "status": "completed",
                        "request_counts": rc,
                        "output_file_id": out_fid,
                        "error_file_id": err_fid,
                        "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                        "collected": True,
                        "probe_cost_usd": cost,
                    }
                )
                _save_jobs_state(state)
                _atomic_write_json(
                    PROBE_CONFIG_OUT,
                    {
                        "verified": True,
                        "verified_stage": "completed_200_decoded",
                        "ref_format": fmt,
                        "batch_id": batch_id,
                        "custom_id": target["custom_id"],
                        "model": MODEL,
                        "quality": QUALITY,
                        "size": SIZE,
                        "endpoint": BATCH_ENDPOINT,
                        "verified_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                    },
                )
                return 0

            if status in ("in_progress", "finalizing"):
                if saw_in_progress_at is None:
                    saw_in_progress_at = time.monotonic()
                    print(
                        f"  [OK] Schema PASSED validation -> status={status} (waiting up to {args.wait_seconds}s for full 200 check)...",
                        flush=True,
                    )
                if elapsed >= args.wait_seconds:
                    print(
                        f"  [OK] Probe validated cleanly and remains {status} after {elapsed:.0f}s — recording verified config.",
                        flush=True,
                    )
                    state["jobs"].append(
                        {
                            "kind": "probe",
                            "chunk_file": probe_jsonl.name,
                            "batch_id": batch_id,
                            "input_file_id": input_file_id,
                            "ref_format": fmt,
                            "count": 1,
                            "bytes": len(line_bytes),
                            "custom_ids": [target["custom_id"]],
                            "status": status,
                            "request_counts": rc,
                            "output_file_id": resp.get("output_file_id"),
                            "error_file_id": resp.get("error_file_id"),
                            "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                            "collected": False,
                        }
                    )
                    _save_jobs_state(state)
                    _atomic_write_json(
                        PROBE_CONFIG_OUT,
                        {
                            "verified": True,
                            "verified_stage": status,
                            "ref_format": fmt,
                            "batch_id": batch_id,
                            "custom_id": target["custom_id"],
                            "model": MODEL,
                            "quality": QUALITY,
                            "size": SIZE,
                            "endpoint": BATCH_ENDPOINT,
                            "verified_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                        },
                    )
                    return 0

            if elapsed >= max(args.wait_seconds, 120):
                print(
                    f"  [!] Probe still {status} after {elapsed:.0f}s; saving job to jobs.json for status polling.",
                    flush=True,
                )
                state["jobs"].append(
                    {
                        "kind": "probe",
                        "chunk_file": probe_jsonl.name,
                        "batch_id": batch_id,
                        "input_file_id": input_file_id,
                        "ref_format": fmt,
                        "count": 1,
                        "bytes": len(line_bytes),
                        "custom_ids": [target["custom_id"]],
                        "status": status,
                        "request_counts": rc,
                        "output_file_id": resp.get("output_file_id"),
                        "error_file_id": resp.get("error_file_id"),
                        "submitted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                        "collected": False,
                    }
                )
                _save_jobs_state(state)
                return 0

            time.sleep(poll_interval)

    raise SystemExit(f"All probe formats failed. Last failure: {last_failure}")


def cmd_submit(args: argparse.Namespace) -> int:
    if not args.confirm_spend:
        raise SystemExit(
            "REFUSED: 'submit' spends real OpenAI Batch API credits. Re-run with --confirm-spend."
        )

    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"

    queue, canon_old_records, counts = audit_and_build_queue()
    _write_canon_old_and_manifest(queue, canon_old_records, counts)

    if not args.ref_format:
        if not PROBE_CONFIG_OUT.is_file():
            raise SystemExit(
                f"REFUSED: {PROBE_CONFIG_OUT.relative_to(REPO_ROOT)} not found. Run 'probe' first to verify schema."
            )
        probe_cfg = json.loads(PROBE_CONFIG_OUT.read_text(encoding="utf-8"))
        ref_fmt = probe_cfg.get("ref_format", "webp")
    else:
        ref_fmt = args.ref_format

    state = _load_jobs_state()
    handled = _already_handled_keys(state)
    remaining = [j for j in queue if j["custom_id"] not in handled]

    if not remaining:
        print("Nothing left to submit — all CL >= 5 __p2 cast are already queued or collected.")
        return 0

    est_cost = len(remaining) * EST_BATCH_EDIT_LOW_USD
    if est_cost > args.max_spend:
        raise SystemExit(
            f"REFUSED: Estimated 50%-off Batch spend ${est_cost:.2f} exceeds --max-spend ${args.max_spend:.2f}!"
        )

    print(
        f"Building JSONL chunk(s) for {len(remaining)} remaining cast "
        f"(ref=image/{ref_fmt}, model={MODEL}, quality={QUALITY}, size={SIZE}, est=${est_cost:.2f} <= ${args.max_spend:.2f})...",
        flush=True,
    )

    # Pack into <= 120 MB chunks
    existing_chunk_idx = len([j for j in state.get("jobs", []) if j.get("kind") == "batch"])
    chunk_records: list[tuple[Path, list[str], int]] = []
    cur_buf = bytearray()
    cur_cids: list[str] = []

    def _flush_chunk() -> None:
        nonlocal existing_chunk_idx, cur_buf, cur_cids
        if not cur_cids:
            return
        existing_chunk_idx += 1
        cpath = CHUNKS_DIR / f"cl5_old_chunk_{existing_chunk_idx:02d}.jsonl"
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

    api_key = get_openai_api_key()
    submitted: list[dict[str, Any]] = []
    for cpath, cids, nbytes in chunk_records:
        print(
            f"Uploading {cpath.name} ({len(cids)} requests, {nbytes / (1024 * 1024):.2f} MB)...",
            flush=True,
        )
        file_resp = _upload_batch_file(cpath, api_key)
        input_file_id = file_resp["id"]
        batch_resp = _create_batch(
            input_file_id,
            api_key,
            metadata={
                "purpose": "cl5_old_p2_batch",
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
        print(
            f"  -> created batch {job_entry['batch_id']} "
            f"(status={job_entry['status']}, count={len(cids)}, file={input_file_id})",
            flush=True,
        )

    # Brief 12s sanity poll to ensure batches pass initial validation cleanly without immediate schema rejection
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

    print(
        f"\nSUBMIT COMPLETE: {len(submitted)} batch job(s) accepted ({len(remaining)} portraits, "
        f"est. 50%-off cost ~${est_cost:.2f} USD). Saved -> {JOBS_OUT.relative_to(REPO_ROOT)}"
    )
    return 0


def cmd_status(_args: argparse.Namespace) -> int:
    state = _load_jobs_state()
    jobs = state.get("jobs") or []
    if not jobs:
        print(f"No batch jobs recorded in {JOBS_OUT.relative_to(REPO_ROOT)}.")
        return 0

    api_key = get_openai_api_key()
    tot_all = 0
    comp_all = 0
    fail_all = 0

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
            f"  {bid} | {job.get('kind', 'batch'):5s} | {job.get('chunk_file', ''):28s} | "
            f"status={job['status']:11s} | {comp:3d}/{tot:3d} ok, {fail:2d} fail | "
            f"collected={job.get('collected', False)}"
        )

    _save_jobs_state(state)
    print(f"Totals (active/completed): {comp_all}/{tot_all} completed, {fail_all} failed.")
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


def _build_pair_contact_sheets(base_keys: list[str], pairs_per_sheet: int = 20) -> list[Path]:
    """Build labeled [P0 | P2] comparison contact sheets in production/qa/evidence/portraits-cl5-old/."""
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
            f"CL >= 5 Old (__p2) QC Sheet {sheet_idx:02d} ({start + 1}-{start + len(chunk)} / {len(base_keys)})",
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

            for off, src, badge in ((0, p0, "P0"), (tw + igap, p2, "P2")):
                if src.is_file():
                    with Image.open(src) as im:
                        tile = im.convert("RGB").resize((tw, th), Image.LANCZOS)
                    sheet.paste(tile, (x + off, y))
                    draw.rectangle([x + off + 4, y + 4, x + off + 30, y + 20], fill=(18, 16, 20))
                    draw.text((x + off + 7, y + 5), badge, fill=(238, 214, 148), font=font_bdg)
                else:
                    draw.rectangle([x + off, y, x + off + tw - 1, y + th - 1], fill=(42, 22, 28), outline=(170, 60, 70))
                    draw.text((x + off + 8, y + th // 2 - 6), f"MISS {badge}", fill=(230, 140, 150), font=font_bdg)
            draw.rectangle([x, y + th, x + cell_w - 1, y + th + label_h - 1], fill=(28, 28, 34))
            draw.text((x + 6, y + th + 6), f"{start + idx + 1:03d}. {bk} (P0 -> P2)", fill=(232, 228, 218), font=font_lbl)

        out_path = QC_DIR / f"qc_cl5_old_{sheet_idx:02d}.png"
        sheet.save(out_path, "PNG")
        written.append(out_path)
    return written


def cmd_collect(args: argparse.Namespace) -> int:
    """Download completed batch outputs, decode to raw/<key>__p2.webp, log failures, build contact sheets."""
    _ensure_stage_dirs()
    queue, _, _ = audit_and_build_queue()
    job_by_cid = {j["custom_id"]: j for j in queue}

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
            print(f"[wait] {bid} ({job.get('chunk_file')}) is {job['status']} — skipping download for now.")
            continue
        if job.get("collected") and not args.force:
            print(f"[skip] {bid} already collected.")
            continue

        out_fid = job.get("output_file_id")
        if out_fid:
            print(f"Downloading output for {bid} ({out_fid})...", flush=True)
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
            print(f"Downloading error file for {bid} ({err_fid})...", flush=True)
            err_bytes = _api_download_bytes(f"{OPENAI_FILES_URL}/{err_fid}/content", api_key)
            (OUT_JSONL_DIR / f"{bid}_error.jsonl").write_bytes(err_bytes)
            for ln in err_bytes.decode("utf-8").splitlines():
                if not ln.strip():
                    continue
                rec = json.loads(ln)
                failures.append(
                    {
                        "batch_id": bid,
                        "custom_id": rec.get("custom_id"),
                        "error": rec.get("error") or rec.get("response"),
                    }
                )

        job["collected"] = True
        _save_jobs_state(state)

    _atomic_write_json(FAILED_OUT, {"count": len(failures), "failures": failures}, indent=2)

    collected_keys = sorted(p.stem[:-4] for p in RAW_DIR.glob("*__p2.webp") if p.stat().st_size > 0)
    sheets: list[Path] = []
    if collected_keys and not args.no_sheets:
        sheets = _build_pair_contact_sheets(collected_keys, pairs_per_sheet=20)

    print(
        f"\nCOLLECT SUMMARY:\n"
        f"  Decoded this run   : {saved_now} (~${total_cost:.3f} est. 50%-off batch cost)\n"
        f"  Total raw __p2     : {len(collected_keys)} / {len(queue)}\n"
        f"  Failed requests    : {len(failures)} (logged -> {FAILED_OUT.relative_to(REPO_ROOT)})\n"
        f"  QC contact sheets  : {len(sheets)} sheet(s) in {QC_DIR.relative_to(REPO_ROOT)}"
    )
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
    """Install verified raw/<key>__p2.webp into assets/portraits/cast/, write LF .webp.import, update portraits.json."""
    queue, _, _ = audit_and_build_queue()
    raw_files = sorted(RAW_DIR.glob("*__p2.webp"))
    if not raw_files:
        raise SystemExit(f"No raw *__p2.webp files found in {RAW_DIR.relative_to(REPO_ROOT)}. Run 'collect' first.")

    missing = [j["out_key"] for j in queue if not Path(j["raw_path"]).is_file()]
    if missing and not args.partial:
        raise SystemExit(
            f"Missing {len(missing)} raw __p2 WebP(s) (e.g. {', '.join(missing[:10])}). "
            f"Re-run with --partial to install completed subset."
        )

    installed = 0
    imports_written = 0
    total_bytes = 0

    for raw_p in raw_files:
        out_key = raw_p.stem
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

    # Rebuild portraits.json preserving exact layout (indent=1, LF, no trailing newline)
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
    p = argparse.ArgumentParser(
        description="50%-off OpenAI Batch API pipeline for CL >= 5 living human Old (__p2) portraits."
    )
    sub = p.add_subparsers(dest="cmd", required=True)

    p_plan = sub.add_parser("plan", help="Audit CL>=5 cast, write canon_old_cl5.json, estimate chunks & 50%%-off cost.")
    p_plan.add_argument("--ref-format", choices=("webp", "jpeg", "png"), default="")

    p_probe = sub.add_parser("probe", help="Submit a 1-request Batch probe to verify /v1/images/edits schema.")
    p_probe.add_argument("--key", default="", help="Optional specific base_key/out_key to probe.")
    p_probe.add_argument("--ref-format", choices=("webp", "jpeg", "png"), default="")
    p_probe.add_argument("--wait-seconds", type=int, default=180)

    p_sub = sub.add_parser("submit", help="Upload remaining JSONL chunk(s) and submit 50%%-off Batch job(s).")
    p_sub.add_argument("--confirm-spend", action="store_true", help="Required guard acknowledging real API spend.")
    p_sub.add_argument("--ref-format", choices=("webp", "jpeg", "png"), default="")
    p_sub.add_argument("--max-spend", type=float, default=DEFAULT_MAX_SPEND_USD)
    p_sub.add_argument("--no-verify-accept", action="store_true")

    sub.add_parser("status", help="Poll and print status + request counts for all jobs in jobs.json.")

    p_col = sub.add_parser("collect", help="Download completed batch outputs, decode WebPs, build QC contact sheets.")
    p_col.add_argument("--force", action="store_true")
    p_col.add_argument("--no-sheets", action="store_true")

    p_ins = sub.add_parser("install", help="Install raw __p2 WebPs into assets/portraits/cast/ and update portraits.json.")
    p_ins.add_argument("--partial", action="store_true")
    p_ins.add_argument("--force", action="store_true")
    p_ins.add_argument("--force-imports", action="store_true")
    return p


def main() -> int:
    args = build_parser().parse_args()
    if args.cmd == "plan":
        return cmd_plan(args)
    if args.cmd == "probe":
        return cmd_probe(args)
    if args.cmd == "submit":
        return cmd_submit(args)
    if args.cmd == "status":
        return cmd_status(args)
    if args.cmd == "collect":
        return cmd_collect(args)
    if args.cmd == "install":
        return cmd_install(args)
    raise SystemExit(f"Unknown command: {args.cmd}")


if __name__ == "__main__":
    sys.exit(main())
