#!/usr/bin/env python3
"""Stage 4 Wave 1 (MP-38 / UV-11): Life-Phase Aging Portraits & High-Tier Generic Faces.

Generates:
  1. 108 image-conditioned life-phase aging portraits (`__p1`, `__p2`) across 56 cast:
     - ALL 16 remaining Heroines (4 missing `__p2` + 12 missing `__p1` & `__p2` -> 28 portraits,
       bringing all 22 canonical Heroines to 100% 3-phase coverage)
     - All 7 Great Sect Heads + all 3 living Hoa Than apex patriarchs/matriarchs (10 cast -> 20)
     - 14 top recurring elders / minor sect heads / continental legends (14 cast -> 28)
     - 16 rising young/prime rivals & prodigies who age across phases in play (16 cast -> 32)
     Each phase portrait is conditioned on the character's existing `p0` portrait via
     OpenAI `/v1/images/edits` (preserving exact facial identity, eye colour, hair, and sect
     palette while clearly advancing age/gravitas, robes, ornaments, aura, and backdrop).
  2. 24 fresh high-tier generic `type` portraits (12 male + 12 female across loose, all 3 minor
     sect alignments, and all 7 Great Sects) via `/v1/images/generations` (or 50%-off Batch API).

STANDING POLICY (HARD-ENFORCED):
  - Model:   "gpt-image-2.6-sunburst" ONLY
  - Quality: "low" ONLY (NEVER medium or high)
  - Size:    "1024x1536" (matches all existing 1024x1536 cast & type WebPs)
  - Budget:  Hard safety cap <= $2.40 USD (actual usage tracked from API responses)
  - API key: Read from os.environ["OPENAI_API_KEY"] or Windows HKCU\\Environment; NEVER printed.

Staging:  build/portraits-s4-aging/{raw_cast,raw_type,meta,batch}/
QC Out:   production/qa/evidence/portraits-s4-2026-12-11/
Install:  assets/portraits/{cast,type}/*.webp + *.webp.import + assets/portraits/portraits.json

Usage (repo root):
  python -I tools/asset-pipeline/portraits/gen_s4_aging_and_generics.py plan
  python -I tools/asset-pipeline/portraits/gen_s4_aging_and_generics.py pilot
  python -I tools/asset-pipeline/portraits/gen_s4_aging_and_generics.py paint --kind all --jobs 6
  python -I tools/asset-pipeline/portraits/gen_s4_aging_and_generics.py contact-sheets
  python -I tools/asset-pipeline/portraits/gen_s4_aging_and_generics.py install
"""

from __future__ import annotations

import argparse
import base64
import concurrent.futures
import glob
import io
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any

from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[3]
STAGE_DIR = REPO_ROOT / "build" / "portraits-s4-aging"
RAW_CAST_DIR = STAGE_DIR / "raw_cast"
RAW_TYPE_DIR = STAGE_DIR / "raw_type"
META_DIR = STAGE_DIR / "meta"
BATCH_DIR = STAGE_DIR / "batch"
QC_DIR = REPO_ROOT / "production" / "qa" / "evidence" / "portraits-s4-2026-12-11"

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
WEBP_QUALITY = 90
WEBP_METHOD = 6

OPENAI_GEN_URL = "https://api.openai.com/v1/images/generations"
OPENAI_EDIT_URL = "https://api.openai.com/v1/images/edits"
OPENAI_FILES_URL = "https://api.openai.com/v1/files"
OPENAI_BATCHES_URL = "https://api.openai.com/v1/batches"

# Conservative cost estimator for hard budget guard (actual tokens logged per call)
EST_GEN_LOW_USD = 0.011
EST_EDIT_LOW_USD = 0.016
DEFAULT_MAX_SPEND_USD = 2.40

# Exact luminous Song/Tang xianxia painterly style block (matches paint_authored.py XIANXIA_STYLE)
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

ELEMENT_COLOUR = {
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

# =============================================================================
# 1. Canonical 56-Cast Life-Phase Aging Roster (108 Phase Portraits)
# =============================================================================
HEROINES_P2_ONLY: list[str] = [
    "kim_ngoc_khe",
    "lieu_binh_lan",
    "hua_thai_diep",
    "yen_thinh_dang",
]

HEROINES_BOTH: list[str] = [
    "to_cam_loan",
    "ve_tinh_han",
    "hua_thanh_dao",
    "tan_tuyet_cam",
    "tieu_lac_anh",
    "ngu_tich_nguyet",
    "tham_tich_vu",
    "lam_thuy_uyen",
    "lang_hong_tieu",
    "ha_trieu_dao",
    "mac_van_thu",
    "ly_hong_sa",
]

GREAT_HEADS_AND_HOA_THAN: list[str] = [
    "dam_tung_lai",     # Tung Dao Cung head (M, NA)
    "manh_da_vu",       # Thinh Vu Lau head (M, NA)
    "so_ngoc_ho",       # Bang Tam Cac head (F, NA)
    "doan_ngoc_hanh",   # Thien Xu Tong head (M, NA)
    "to_van_chieu",     # Lac Ha Tong head (F, NA)
    "ngu_lam_son",      # Thuy Vi Tong head (M, NA)
    "hoa_trieu_duong",  # Phuong Minh Cung head (F, NA)
    "mac_quy_khu",      # Living Hoa Than apex (M, HT)
    "thoi_khinh_hong",  # Living Hoa Than apex / Tung Dao retired head (F, HT)
    "han_tu_nguu",      # Living Hoa Than apex (M, HT)
]

TOP_RECURRING_LEADERS: list[str] = [
    "le_tieu_hon",      # Thinh Vu elder (M, NA, 26 refs)
    "co_lang_suong",    # Bang Tam grand elder (F, NA, 23 refs)
    "phan_vat_hoa",     # Thien Bao Trai head (F, NA, 19 refs)
    "tong_hong_tu",     # Hong Dau true disciple (F, KD, 22 refs)
    "tham_bac_than",    # Cung Tinh head (M, NA, 18 refs)
    "cat_luu_quang",    # Thoi Tinh head (M, KD, 19 refs)
    "ung_hac_minh",     # Cuu Cao head (F, KD, 18 refs)
    "nhiep_co_tan",     # Tung Dao elder (M, NA, 19 refs)
    "co_da_lan",        # Thinh Vu elder (F, NA, 19 refs)
    "canh_truong_thien",# Lac Ha elder (M, NA, 20 refs)
    "hang_da_boi",      # Da Quang head (M, KD, 17 refs)
    "do_tinh_ha",       # Thien Xu elder (M, NA, 19 refs)
    "ngu_tran_bac",     # Thien Xu elder (M, NA, 17 refs)
    "tham_han_giang",   # Bang Tam elder (M, NA, 17 refs)
]

RISING_RIVALS_AND_PRODIGIES: list[str] = [
    "dam_da_hoa",       # Da Quang (F, TC, age 38)
    "tong_mac_tinh",    # Hoa Tinh (M, TC, age 42)
    "lam_chieu_loan",   # Minh Loan (F, TC, age 37)
    "ta_truc_quan",     # Truc Thuc (F, TC, age 39)
    "ha_pho_lan",       # Nam Pho (F, TC, age 37)
    "doan_hi_hoa",      # Thien Xu (F, TC, age 70)
    "hua_van_quang",    # Yen Quang (F, TC, age 35)
    "hua_van_cung",     # Tuan Tung head (M, TC, age 50)
    "tieu_van_phong",   # Tam Kiem head (M, TC, age 62)
    "so_han_y",         # Bang Tam (F, TC, age 60)
    "nhiep_van_dao",    # Tung Dao true disciple (F, TC, age 34)
    "ky_ngao_mai",      # Ngao Tuyet (F, TC, age 36)
    "kien_vien_chi",    # Thuy Vi (M, TC, age 34)
    "lu_tan_chu",       # Lac Ha (M, TC, age 34)
    "ung_thinh_thien",  # Thinh Vu true disciple (M, TC, age 30)
    "chuc_hieu_nghi",   # Phuong Minh inner disciple (F, TC, age 30)
]

ALL_CAST_KEYS: list[str] = (
    HEROINES_P2_ONLY
    + HEROINES_BOTH
    + GREAT_HEADS_AND_HOA_THAN
    + TOP_RECURRING_LEADERS
    + RISING_RIVALS_AND_PRODIGIES
)

# =============================================================================
# 2. 24 High-Tier Generic Type Portraits (12 Male + 12 Female)
# =============================================================================
TYPE_SPECS: list[dict[str, str]] = [
    # --- Female High-Tier (12) ---
    {
        "key": "f_prime_loose_high_1",
        "sex": "f",
        "look": "prime",
        "attire": "loose",
        "age": "36",
        "archetype": (
            "a composed, travel-hardened wandering Golden Core swordswoman of thirty-six with sharp cheekbones, "
            "warm olive-ivory skin, observant dark-brown eyes, and glossy black hair pinned high with a carved "
            "dark-wood and green-jade hairpin; layered deep-indigo and slate-grey fine silk travelling robes "
            "edged with subtle cloud embroidery and a pale jade gourd at her sash, faint silver-cyan wind-qi "
            "motes drifting past a misty mountain-pass twilight backdrop"
        ),
    },
    {
        "key": "f_elder_loose_high_1",
        "sex": "f",
        "look": "elder",
        "age": "64",
        "attire": "loose",
        "archetype": (
            "a serene, silver-haired solitary Nascent Soul matriarch who looks about sixty-four with wise laugh-lines "
            "around bright dark eyes, silver-white hair coiled cleanly beneath a weathered antique jade hairpin; "
            "flowing layered taupe-bronze and muted teal spirit-silk hermit robes with heavy woven-cloud cuffs, "
            "a soft aura of warm ochre-gold qi glowing calmly around her shoulders against a blurred mist-veiled "
            "cliffside bamboo grove at dusk"
        ),
    },
    {
        "key": "f_prime_minor_chinh_high_1",
        "sex": "f",
        "look": "prime",
        "age": "38",
        "attire": "minor_chinh",
        "archetype": (
            "a dignified righteous-sect hall mistress of thirty-eight with refined oval features, clear ivory skin, "
            "steady upright gaze, and long black hair crowned with a neat silver-and-celadon hairpin; layered "
            "celadon-blue and cream spirit-silk robes with three crossed collars embroidered in pale silver "
            "mountain-scrolls and a carved jade sect-elder seal at her sash, gentle pale-gold righteous qi "
            "shimmering in cool morning hall light"
        ),
    },
    {
        "key": "f_prime_minor_trung_high_1",
        "sex": "f",
        "look": "prime",
        "age": "35",
        "attire": "minor_trung",
        "archetype": (
            "a poised, perceptive neutral guild-house elder and auction appraiser of thirty-five with warm almond eyes, "
            "a subtle confident half-smile, and dark hair swept neatly under an openwork bronze-and-amber comb; "
            "rich layered teal-slate and warm bronze brocade robes edged in spun gold thread with a carved ivory "
            "trade-seal pendant, faint golden-amber qi glinting in warm lantern-lit chamber light"
        ),
    },
    {
        "key": "f_prime_minor_ma_high_1",
        "sex": "f",
        "look": "prime",
        "age": "34",
        "attire": "minor_ma",
        "archetype": (
            "a strikingly beautiful, imperious female demonic-sect (ma đạo) Golden Core mistress of thirty-four — "
            "unmistakably a woman with slender oval face, translucent porcelain skin, delicate arched dark brows, "
            "alluring slanted phoenix eyes, soft crimson-tinted lips, dangled dark-jade earrings, and long glossy "
            "midnight hair swept into an intricate feminine court chignon pinned with black-obsidian and crimson "
            "floral hairpins; opulent layered obsidian-black and deep wine-crimson silk hanfu robes with high "
            "crossed collars stitched in dark silver flame-scrolls, subtle violet-crimson qi wisps curling in moonlit mist"
        ),
    },
    {
        "key": "f_prime_thien_xu_high_1",
        "sex": "f",
        "look": "prime",
        "age": "39",
        "attire": "thien_xu",
        "archetype": (
            "a stately, luminously beautiful female Thiên Xu Tông senior elder and arbiter of thirty-nine — "
            "unmistakably a woman with refined oval East Asian face, slender graceful neck, fine arched brows, "
            "clear amber-dark eyes, soft rose-tinted lips, delicate pearl-and-gold drop earrings, and long raven "
            "hair coiled in an elegant feminine half-crown chignon beneath a slender openwork pale-gold seven-star "
            "Dipper tiara and white-jade hairpin; layered white, deep bronze, and obsidian spirit-silk hanfu robes "
            "with crisp ochre-gold star-pivot embroidery along three crossed collars and a yellow-jade seal, crisp "
            "pale-gold starlight qi glowing against blurred dark palace eaves"
        ),
    },
    {
        "key": "f_prime_tung_dao_high_1",
        "sex": "f",
        "look": "prime",
        "age": "37",
        "attire": "tung_dao",
        "archetype": (
            "a graceful Tùng Đào Cung Core Formation elder of thirty-seven with calm warm eyes, gentle poise, "
            "and dark hair pinned with a carved green-jade pine-bough hairpin and pale blossom accent; rich "
            "layered deep pine-green silk over pale-jade and wave-blue inner collars embroidered with pine needles "
            "and flowing water, soft emerald Wood-qi motes drifting through sunlit mountain mist"
        ),
    },
    {
        "key": "f_prime_lac_ha_high_1",
        "sex": "f",
        "look": "prime",
        "age": "33",
        "attire": "lac_ha",
        "archetype": (
            "a spirited, proud Lạc Hà Tông sword-peak elder of thirty-three with high cheekbones, bright fearless "
            "eyes, and glossy black hair tied in a sweeping half-up martial coiffure with a gold cloud-crest; "
            "splendid layered sunset-rose, amber-gold, and dusk-violet spirit-silk robes embroidered with drifting "
            "evening clouds and a burnished bronze sash clasp, warm sunset-fire qi glowing along her sleeves"
        ),
    },
    {
        "key": "f_prime_thinh_vu_high_1",
        "sex": "f",
        "look": "prime",
        "age": "36",
        "attire": "thinh_vu",
        "archetype": (
            "an enigmatic Thính Vũ Lâu senior intelligence mistress of thirty-six with cool moonlit complexion, "
            "quietly watchful dark eyes, and sleek ink-black hair coiled low with paired silver raindrop needles; "
            "flowing layered rain-grey, charcoal-indigo, and slate-blue silk under a sheer rain-mist gauze mantle "
            "stitched in silver rain-thread, faint silver-blue water-qi droplets shimmering in lantern-lit dusk"
        ),
    },
    {
        "key": "f_prime_bang_tam_high_1",
        "sex": "f",
        "look": "prime",
        "age": "35",
        "attire": "bang_tam",
        "archetype": (
            "a serene, poised Băng Tâm Các glacier-pavilion elder of thirty-five with porcelain-pale skin, clear "
            "silver-dark eyes, and waist-long black hair pinned with a white-jade plum-blossom hairpin; exquisite "
            "layered snow-white and pale ice-blue spirit-silk beneath a drifting glacier-gauze mantle edged with "
            "silver snowflakes and frost-white collar trim, delicate crystalline Ice-qi motes gleaming in winter dusk"
        ),
    },
    {
        "key": "f_prime_thuy_vi_high_1",
        "sex": "f",
        "look": "prime",
        "age": "34",
        "attire": "thuy_vi",
        "archetype": (
            "a vibrant, keen-eyed Thúy Vi Tông herb-and-beast hall elder of thirty-four with warm sunlit ivory skin, "
            "expressive hazel-dark eyes, and thick dark hair braided along the crown with an emerald-jade leaf pin; "
            "flowing layered emerald-jade and misty-white spirit-silk robes richly embroidered with medicinal orchid "
            "vines and mountain haze, lush jade-green Wood-qi mist curling softly around her cuffs"
        ),
    },
    {
        "key": "f_prime_phuong_minh_high_1",
        "sex": "f",
        "look": "prime",
        "age": "36",
        "attire": "phuong_minh",
        "archetype": (
            "a radiant, commanding Phượng Minh Cung flame-hall elder of thirty-six with luminous warm features, "
            "bright amber eyes, and raven hair crowned with an ornate gold phoenix-feather filigree crest; "
            "magnificent layered vermilion-crimson and dawn-gold spirit-silk robes embroidered heavily in spun gold "
            "with soaring phoenix plumes, warm crimson-gold Fire-qi embers orbiting softly in twilight glow"
        ),
    },
    # --- Male High-Tier (12) ---
    {
        "key": "m_prime_loose_high_1",
        "sex": "m",
        "look": "prime",
        "age": "38",
        "attire": "loose",
        "archetype": (
            "a broad-shouldered, composed wandering Golden Core swordsman of thirty-eight with angular weathered "
            "features, sharp steady eyes, neatly trimmed short beard, and black hair knotted high with a plain "
            "dark-iron and jade crown-pin; layered deep-brown, charcoal, and faded-indigo fine silk robes with "
            "heavy travel cloak drapes and a jade spirit-token at his sash, subtle silver Metal-qi glinting at his collar"
        ),
    },
    {
        "key": "m_elder_loose_high_1",
        "sex": "m",
        "look": "elder",
        "age": "66",
        "attire": "loose",
        "archetype": (
            "a venerable, eagle-eyed solitary Nascent Soul hermit sage of sixty-six with lean noble features, "
            "long flowing silver-grey beard, and white-streaked hair bound in a simple carved wood topknot pin; "
            "layered weathered ink-grey and muted bronze spirit-silk robes of exquisite hidden weave, a quiet "
            "imposing aura of pale golden-cyan qi drifting around his shoulders against blurred misty mountain peaks"
        ),
    },
    {
        "key": "m_prime_minor_chinh_high_1",
        "sex": "m",
        "look": "prime",
        "age": "40",
        "attire": "minor_chinh",
        "archetype": (
            "an upright, scholarly righteous-sect elder of forty with refined cheekbones, calm discerning eyes, "
            "a neat goatee, and glossy black hair bound beneath a silver-and-jade scholar's crown; crisp layered "
            "slate-blue and pine-green spirit-silk robes with three crossed collars edged in pale silver cloud-trim "
            "and a carved jade elder seal, calm pale-blue qi shimmering in clear hall light"
        ),
    },
    {
        "key": "m_prime_minor_trung_high_1",
        "sex": "m",
        "look": "prime",
        "age": "42",
        "attire": "minor_trung",
        "archetype": (
            "a shrewd, dignified neutral guild-house master and artifact refiner of forty-two with sturdy square jaw, "
            "appraising dark eyes, short neatly groomed beard, and dark hair pinned with a polished bronze crown; "
            "tailored layered warm-brown, deep teal, and burnished-gold brocade robes hung with an ornate jade "
            "guild token, faint ochre-gold Earth-qi sparks glinting in warm chamber lantern light"
        ),
    },
    {
        "key": "m_prime_minor_ma_high_1",
        "sex": "m",
        "look": "prime",
        "age": "37",
        "attire": "minor_ma",
        "archetype": (
            "a formidable, cold-eyed demonic-sect (ma đạo) Golden Core war-elder of thirty-seven with gaunt aristocratic "
            "bone structure, pale skin, narrow calculating eyes, and long ink-black hair swept beneath a dark-iron "
            "serpent-scroll crown; layered jet-black and deep blood-crimson spirit-silk robes with high standing "
            "crossed collars embroidered in tarnished silver, eerie dark-violet and crimson qi curling behind him"
        ),
    },
    {
        "key": "m_prime_thien_xu_high_1",
        "sex": "m",
        "look": "prime",
        "age": "41",
        "attire": "thien_xu",
        "archetype": (
            "a stern, noble Thiên Xu Tông law-hall elder of forty-one with strong straight brows, resolute eyes, "
            "neatly trimmed dark beard, and black hair held in a pale-gold Dipper crown; stately layered white, "
            "slate-bronze, and dark-ochre spirit-silk robes richly stitched in gold thread with star-pivot motifs "
            "along three crossed collars, crisp silver-gold Metal-and-Light qi radiating in twilight mist"
        ),
    },
    {
        "key": "m_prime_tung_dao_high_1",
        "sex": "m",
        "look": "prime",
        "age": "39",
        "attire": "tung_dao",
        "archetype": (
            "a serene, warm-hearted Tùng Đào Cung alchemy-and-sword elder of thirty-nine with refined features, "
            "kind perceptive eyes, and dark hair bound with a carved deep-green pine-jade crown; layered deep "
            "pine-green and misty wave-blue spirit-silk robes embroidered with pine needles and curling mountain "
            "clouds, a luminous emerald Wood-qi mist glowing gently around his shoulders"
        ),
    },
    {
        "key": "m_prime_lac_ha_high_1",
        "sex": "m",
        "look": "prime",
        "age": "36",
        "attire": "lac_ha",
        "archetype": (
            "a proud, charismatic Lạc Hà Tông sword-master of thirty-six with sharp handsome features, intense "
            "amber-dark eyes, and thick black hair bound in a burnished gold sunset-cloud topknot crown; rich "
            "layered dusk-amber, rose-crimson, and deep plum spirit-silk robes with wide flowing sleeves trimmed "
            "in spun gold clouds, vibrant fiery sunset-gold qi streaking across a twilight cliff backdrop"
        ),
    },
    {
        "key": "m_prime_thinh_vu_high_1",
        "sex": "m",
        "look": "prime",
        "age": "38",
        "attire": "thinh_vu",
        "archetype": (
            "a quiet, razor-sharp Thính Vũ Lâu senior strategist of thirty-eight with lean scholarly features, "
            "cool shadowed eyes, and sleek black hair fastened with a slender silver-and-dark-jade pin; refined "
            "layered rain-grey, midnight-slate, and indigo silk beneath a drifting dark rain-silk mantle stitched "
            "with silver rain-streaks, cool silver-blue mist swirling against blurred lantern-lit rain eaves"
        ),
    },
    {
        "key": "m_prime_bang_tam_high_1",
        "sex": "m",
        "look": "prime",
        "age": "37",
        "attire": "bang_tam",
        "archetype": (
            "an austere, cool-headed Băng Tâm Các glacier-hall elder of thirty-seven with pale sculpted features, "
            "calm frost-dark eyes, and long black hair bound beneath an openwork silver-and-white-jade crown; "
            "stately layered snow-white and pale glacier-blue spirit-silk robes with frost-white fur collar trim "
            "and silver snowflake embroidery, crisp pale ice-blue qi frost motes gleaming in winter starlight"
        ),
    },
    {
        "key": "m_prime_thuy_vi_high_1",
        "sex": "m",
        "look": "prime",
        "age": "40",
        "attire": "thuy_vi",
        "archetype": (
            "a ruggedly handsome, mountain-bred Thúy Vi Tông beast-and-spirit-field elder of forty with warm sun-kissed "
            "skin, clear steady eyes, short dark beard, and thick black hair crowned with a carved jade-and-bronze "
            "leaf circlet; flowing layered blue-green jade and misty-white spirit-silk robes embroidered with "
            "herb leaves and forest cloud-scrolls, fresh emerald Wood-qi mist drifting around his sleeves"
        ),
    },
    {
        "key": "m_prime_phuong_minh_high_1",
        "sex": "m",
        "look": "prime",
        "age": "39",
        "attire": "phuong_minh",
        "archetype": (
            "a regal, fiery Phượng Minh Cung elder of thirty-nine with aristocratic sculpted brow, luminous amber "
            "eyes, neatly trimmed beard, and raven hair crowned with an ornate gold flame-crest diadem; magnificent "
            "layered vermilion-red and burnished-gold spirit-silk robes heavily embroidered with phoenix feathers "
            "and curling flame-scrolls, radiant red-gold Fire-qi embers glowing warmly in palace twilight"
        ),
    },
]

_SPEND_LOCK = threading.Lock()
_SPEND_USD = 0.0
_PACE_LOCK = threading.Lock()
_NEXT_TS = 0.0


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


def load_context() -> tuple[dict[str, dict], dict[str, dict], dict[str, str], dict[str, dict]]:
    """Load world_history people, authored p0 portrait entries, dress sheets, and sects."""
    wh = json.loads(WORLD_HISTORY_JSON.read_text(encoding="utf-8"))
    by_key = {p["key"]: p for p in wh.get("people", []) if isinstance(p, dict) and p.get("key")}

    cont = json.loads(WORLD_CONTINENT_JSON.read_text(encoding="utf-8"))
    sects = {s["key"]: s for s in cont.get("great_sects", []) + cont.get("minor_sects", [])}

    authored: dict[str, dict] = {}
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
        dress.update({k: v for k, v in json.loads(base_dress.read_text(encoding="utf-8")).items() if not k.startswith("_")})
    for fp in sorted(glob.glob(str(ART_DIR / "portraits" / "*-dress.json"))):
        d = json.loads(Path(fp).read_text(encoding="utf-8"))
        dress.update({k: v for k, v in d.items() if not k.startswith("_")})

    return by_key, authored, dress, sects


def _dominant_element_colour(person: dict) -> str:
    root = person.get("root") or {}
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


def _sect_dress_sheet(person: dict, ap: dict, dress: dict[str, str]) -> str:
    dkey = ap.get("dress") or ""
    if dkey and dkey in dress:
        return dress[dkey]
    sect = person.get("sect") or ""
    for cand in (f"x:{sect}", sect):
        if cand and cand in dress:
            return dress[cand]
    return ""


def _extract_face_hair_anchors(subject: str, max_chars: int = 340) -> str:
    """Extract only facial/hair identity cues from the p0 brief (never copying p0's pose or background)."""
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
    if len(combined) <= max_chars:
        return combined
    cut = combined[:max_chars]
    last_dot = cut.rfind(". ")
    if last_dot > max_chars // 2:
        return cut[: last_dot + 1]
    return cut.rstrip(" ,;") + "."


def build_cast_phase_prompt(
    cast_key: str,
    phase: int,
    person: dict,
    ap: dict,
    dress: dict[str, str],
) -> tuple[str, Path]:
    """Assemble an image-conditioned life-phase prompt and resolve its reference portrait path."""
    sex_code = "f" if (person.get("sex") == "F" or ap.get("sex") == "f") else "m"
    sex_word = "woman" if sex_code == "f" else "man"
    pron = "her" if sex_code == "f" else "his"
    subj_pron = "she" if sex_code == "f" else "he"

    base_ap_age = int(ap.get("age") or 30)
    elem_col = _dominant_element_colour(person)
    sheet = _sect_dress_sheet(person, ap, dress)
    name = person.get("name") or cast_key
    gloss = person.get("gloss") or ""
    role = person.get("role") or ""
    tr = person.get("traits") or {}
    pers = ", ".join(str(t).lower() for t in (tr.get("personality") or []))

    # Always condition on existing p0 portrait (or p1 for p2-only heroines? Wait: p0 is the base face anchor!)
    ref_path = CAST_DIR / f"{cast_key}.webp"
    if not ref_path.is_file():
        raise FileNotFoundError(f"Missing base portrait for {cast_key}: {ref_path}")

    p0_anchor = _extract_face_hair_anchors(ap.get("subject", ""), max_chars=340)
    is_loose = not bool(str(person.get("sect") or "").strip())

    # Bespoke canon loose-hermit overrides for living Hoa Than legends (no sect robes, crowns, or jade seals!)
    if cast_key == "mac_quy_khu":
        if phase == 1:
            continuity = (
                "CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME weathered old coastal "
                "hermit (Mạc Quy Khư, age 1,440, living Hóa Thần with ZERO sect allegiance). Keep his EXACT small, "
                "deeply sun-browned seamed old face, wisp of white beard, thin white hair tied with plain sea-grass, "
                "and his unmistakable bright eyes banded in FIVE COLOURS (pale gold, green, blue, red, brown). "
                "NEVER dress him in royal brocade, palace robes, a crown, or a jade sect seal — he MUST remain a "
                "humble barefoot coastal fisherman-hermit in a faded indigo and sea-grey cloth/silk fisherman's coat! "
                "Paint a COMPLETELY NEW three-quarter pose on misty coastal rock at golden dawn."
            )
            subject_block = (
                "The subject, an ancient barefoot coastal hermit (Mạc Quy Khư) appearing about 72: "
                f"Canon identity anchors: {p0_anchor} "
                "Phase evolution: Standing unhurried beside wet black tide-rocks of Dục Nhật Đảo as dawn sea-wind "
                "stirs his humble faded indigo and sea-grey fisherman's coat (worn soft cloth-like silk with neat "
                "elbow patches, sea-pebble cord at the neck — STRICTLY NO royal brocade, NO crown, NO jade sect seal). "
                "One gnarled brown hand steadies a plain weathered unglazed clay vase beaded with cold morning dew "
                "while the other rests lightly on a humble bamboo fishing staff. "
                "Power: Vast, hushed Hóa Thần aura of faint concentric five-element motes (pale gold, jade green, "
                "deep blue, crimson, earth amber) drifting quietly above the sea mist. "
                "Composition & lighting: Fresh three-quarter angle against a pale rose-gold dawn sea and jagged "
                "black cliff rocks, warm sunrise rim light catching his five-colour-banded eyes and sea-grass hair knot. "
                "Strictly no text, no letters, no characters, no frames, no borders, no watermarks."
            )
        else:
            continuity = (
                "CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME ancient coastal hermit "
                "(Mạc Quy Khư, living Hóa Thần, ZERO sect allegiance). Keep his EXACT small, deeply sun-browned "
                "seamed old face, white wispy beard, thin white hair tied simply with a strip of sea-grass, and "
                "large luminous eyes banded in FIVE COLOURS (gold, green, blue, red, brown). STRICTLY NO royal "
                "brocade, NO sovereign crown, NO jade sect seal — he is a pre-sect hidden immortal in a humble "
                "faded fisherman's coat! Paint a COMPLETELY NEW transcendent apex portrait above a vast dawn sea."
            )
            subject_block = (
                "The subject, the pre-sect hidden immortal hermit Mạc Quy Khư in transcendent stillness, appearing about 78: "
                f"Canon identity anchors: {p0_anchor} "
                "Phase evolution: Wind-tossed gleaming white hair bound only with a humble sea-grass strip (zero crown); "
                "wearing his weathered, faded indigo and sea-grey fisherman's coat whose plain hems shimmer faintly "
                "with quiet five-colour spirit-light, string of sea-polished pebbles at his neck (STRICTLY NO palace "
                "brocade, NO ornate embroidery, NO jade sect seal). Gnarled hands relaxed at his sides or gently cupped "
                "around a single floating translucent bead of seawater holding a tiny mote of golden sand. "
                "Power: A breathtaking, silent Hóa Thần domain aura — vast pale halos of all five elements (gold, green, "
                "sapphire, crimson, amber) turning effortlessly in the ocean mist behind him. "
                "Composition & lighting: Majestic low-angle three-quarter portrait overlooking an endless misty sunrise "
                "ocean and ancient sea-clouds, luminous pink-gold horizon light illuminating his ancient mild half-smile. "
                "Strictly no text, no letters, no characters, no frames, no borders, no watermarks."
            )
        return "\n\n".join([continuity, XIANXIA_STYLE, USAGE, subject_block]), ref_path

    if cast_key == "han_tu_nguu":
        if phase == 1:
            continuity = (
                "CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME desert-tanned wandering "
                "swordsman (Hàn Tử Ngưu, living Hóa Thần loose cultivator, ZERO sect allegiance). Keep his EXACT "
                "broad, sun-bronzed rugged face, deep laugh lines, dark brows, fearless calm eyes, crooked half-smile, "
                "and weathered stubble — now matured ~10 years with subtle silver strands at his temples. "
                "STRICTLY NO royal brocade, NO palace crown, NO jade sect seal! He MUST keep his humble wandering "
                "swordsman look: dusty slate-indigo & sand-grey travelling robes, wide rain-weathered woven bamboo "
                "hat slung behind his shoulders, chipped amber sorghum wine gourd on hemp rope, and blunt notched "
                "iron sword wrapped in oiled cloth/twine. Paint a COMPLETELY NEW pose & desert-dusk background."
            )
            subject_block = (
                "The subject, the wandering frontier sword immortal Hàn Tử Ngưu, matured to about 50: "
                f"Canon identity anchors: {p0_anchor} "
                "Phase evolution: Broad-shouldered and desert-tanned, tousled dark hair threaded subtly with silver at "
                "the temples and tied casually with a plain hemp cord (NO crown); wearing weathered dusty slate-indigo "
                "and bone-grey travelling robes (humble wanderer's silk/linen, STRICTLY NO royal gold brocade or sect "
                "seal), wide woven bamboo traveller's hat slung across his upper back on a hemp cord. One sun-browned "
                "hand rests loosely on the coarse-twine hilt of his blunt, notched dark-iron blade while the other "
                "lifts his chipped amber sorghum wine gourd mended with tiny silver rivets. "
                "Power: Effortless, razor-sharp Hóa Thần aura of pale silver-white Metal sword-qi and crisp desert "
                "Wind wisps curling cleanly around his shoulders and iron hilt. "
                "Composition & lighting: Fresh three-quarter stance against sweeping crimson-amber desert dunes and "
                "blurred frontier caravan ruins at twilight, warm sunset key light catching his crooked smile. "
                "Strictly no text, no letters, no characters, no frames, no borders, no watermarks."
            )
        else:
            continuity = (
                "CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME desert-tanned wandering "
                "swordsman (Hàn Tử Ngưu, living Hóa Thần loose cultivator, ZERO sect allegiance). Keep his EXACT "
                "broad, sun-bronzed face, deep laugh lines, fearless eyes, and weathered stubble — now aged across "
                "centuries into a timeless silver-streaked sword-hermit appearing about 60. STRICTLY NO royal brocade, "
                "NO sovereign crown, NO jade sect seal! He remains a humble vagabond immortal with his wide woven "
                "bamboo hat, weathered wandering robes, chipped wine gourd, and blunt notched iron blade. "
                "Paint a COMPLETELY NEW transcendent starlit-desert portrait."
            )
            subject_block = (
                "The subject, the transcendent desert sword-vagabond Hàn Tử Ngưu in apex Hóa Thần stillness, appearing about 60: "
                f"Canon identity anchors: {p0_anchor} "
                "Phase evolution: Windswept dark hair now generously streaked with gleaming silver-white and tied "
                "loosely with a plain hemp cord (ZERO crown!), silver-flecked rugged jaw stubble; wearing faded "
                "bone-white and weathered dusty-indigo wanderer's robes billowing cleanly in night wind (STRICTLY NO "
                "imperial brocade, NO sect crest, NO jade seal), wide woven bamboo hat slung behind his shoulders, "
                "chipped sorghum wine gourd tied at his hemp sash, and his plain blunt notched black-iron sword "
                "angled calmly across his shoulder or hovering quietly in pale sword-light behind him. "
                "Power: A vast, awe-inspiring Hóa Thần domain aura — luminous silver-white sword-light arcs and "
                "pale silver-green wind currents bending the starlit desert air around his unhurried silhouette. "
                "Composition & lighting: Majestic three-quarter portrait under an endless starlit desert night sky "
                "above moonlit dunes, cool silver starlight rimming his bamboo hat and windswept hair. "
                "Strictly no text, no letters, no characters, no frames, no borders, no watermarks."
            )
        return "\n\n".join([continuity, XIANXIA_STYLE, USAGE, subject_block]), ref_path

    if phase == 1:
        if base_ap_age <= 30:
            target_age = max(36, base_ap_age + 14)
            stage_desc = (
                f"CLEARLY matured by ~14-18 years into a poised, seasoned Core Formation (Kết Đan) cultivator "
                f"appearing about {target_age} — noticeably more mature cheekbones, deeper composed eyes, and "
                f"seasoned authority while keeping {pron} exact bone structure, iris colour, brows, nose, lips, "
                f"and personal motif unmistakable"
            )
            robes_desc = (
                (
                    f"completely NEW refined wandering-master layered travelling robes of fine subdued spirit-silk "
                    f"(strictly loose-cultivator style, NO sect badge or royal sect seal), with graceful weathered "
                    f"drape and a personal heirloom ornament"
                )
                if is_loose
                else (
                    f"completely NEW upgraded Core Formation senior-master layered spirit-silk robes of {pron} sect "
                    f"with three crisp crossed collars richly embroidered in spun gold/silver thread, a flowing "
                    f"translucent gauze over-robe, and an elevated openwork jade-or-gold hairpin/circlet"
                )
            )
            aura_desc = (
                f"a crisp, visible Core Formation aura of luminous {elem_col} qi wisps and spirit-motes curling "
                f"around {pron} cuffs and shoulders"
            )
            pose_desc = (
                f"a COMPLETELY NEW pose and silhouette — head and shoulders turned at a fresh angle, distinct "
                f"composed hand gesture or subtle elemental qi focus (do NOT repeat the reference pose or hand "
                f"placement), set against a newly painted atmospheric twilight terrace or grand lantern-lit sect "
                f"pavilion backdrop"
            )
        elif base_ap_age <= 46:
            target_age = base_ap_age + 12
            stage_desc = (
                f"clearly matured into seasoned grand-elder majesty appearing about {target_age} — subtle fine "
                f"character lines around the eyes, heightened sovereign composure, and commanding presence while "
                f"keeping {pron} exact facial identity, eye colour, brows, nose, and lips unmistakable"
            )
            robes_desc = (
                (
                    f"completely NEW solitary high-realm wanderer's layered robes of fine understated spirit-silk "
                    f"in weathered natural tones (strictly loose hermit style — NO sect uniform, NO royal crown, "
                    f"NO jade sect seal), paired with {pron} signature personal travel prop"
                )
                if is_loose
                else (
                    f"completely NEW grand ceremonial layered spirit-silk robes of {pron} sect with heavier gold-and-jade "
                    f"embroidery along three high crossed collars, sumptuous trailing sleeves, a noble openwork coronet "
                    f"or formal hair-crown, and a carved jade sovereign seal"
                )
            )
            aura_desc = (
                f"a rich, stately Nascent Soul aura of luminous {elem_col} qi and drifting spirit-motes circling "
                f"{pron} shoulders and sleeves"
            )
            pose_desc = (
                f"a COMPLETELY NEW ceremonial three-quarter pose with distinct shoulder turn and noble hand posture "
                f"(do NOT copy the reference pose, props, or background), framed against an elevated moonlit "
                f"mountain-terrace or incense-misted grand sect hall"
            )
        else:
            target_age = min(74, base_ap_age + 8)
            hair_age_desc = "hair" if sex_code == "f" else "hair/beard"
            stage_desc = (
                f"in grand war-council / formal patriarch splendor appearing about {target_age} — deeper dignified "
                f"weathering, fuller silver-grey streaks in {hair_age_desc}, and imposing gravitas while preserving "
                f"{pron} EXACT facial identity, eye shape, nose, and brows"
            )
            robes_desc = (
                (
                    f"completely NEW weathered solitary-hermit layered robes of fine understated silk and linen "
                    f"(strictly loose cultivator attire — NO royal brocade, NO sovereign crown, NO carved jade sect seal)"
                )
                if is_loose
                else (
                    f"completely NEW formal Grand Master ceremonial layered spirit-silk robes with high crossed brocade "
                    f"collars heavily embroidered in spun gold and jade, an imposing sovereign sect crown, and a heavy "
                    f"carved jade patriarch seal"
                )
            )
            aura_desc = (
                f"a formidable, luminous high-realm aura of swirling {elem_col} qi radiating calmly from {pron} "
                f"shoulders and cuffs"
            )
            pose_desc = (
                f"a COMPLETELY NEW commanding three-quarter portrait with fresh head tilt and noble hand posture "
                f"(do NOT repeat the reference pose or background), framed against misty golden-dusk peaks and "
                f"grand temple eaves"
            )
        continuity = (
            f"CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME {sex_word} ({name}) "
            f"earlier in life. Keep ONLY {pron} facial identity unmistakable — identical face shape, eye shape "
            f"and iris colour, eyebrows, nose, lips, and skin tone — now {stage_desc}. You MUST repaint a "
            f"completely NEW pose, NEW attire/robes, NEW ornaments, stronger aura, NEW lighting, and NEW background "
            f"so this reads instantly as a later life phase rather than a minor edit of the reference. Keep Song/Tang "
            f"luminous xianxia oil-painting brushwork, chest-up three-quarter framing, head in upper third."
        )
    else:
        # Phase 2: Transcendent Elder / Nascent Soul / Spirit Transformation Apex
        if base_ap_age <= 34:
            target_age = max(50, base_ap_age + 26)
            stage_desc = (
                f"visibly aged and ascended across decades into a transcendent Nascent Soul (Nguyên Anh) grand "
                f"master appearing about {target_age} — noble mature contours, unmistakable gleaming silver-white "
                f"strands streaking both temples of {pron} hair, luminous fathomless eyes holding a century of Dao "
                f"insight, while keeping {pron} EXACT facial identity unmistakable"
            )
        elif base_ap_age <= 50:
            target_age = max(58, base_ap_age + 20)
            stage_desc = (
                f"visibly aged and ascended into a transcendent Nascent Soul / Spirit Transformation grand sovereign "
                f"appearing about {target_age} — timeless noble maturity, unmistakable silver-white streaks flowing "
                f"from both temples through {pron} hair, deep starry stillness in the eyes, while keeping {pron} "
                f"EXACT facial structure and eye colour unmistakable"
            )
        else:
            target_age = min(84, base_ap_age + 14)
            snow_hair_desc = "snow-white/silver hair" if sex_code == "f" else "snow-white/silver hair and beard"
            stage_desc = (
                f"transcendent half-step immortal patriarch/matriarch majesty appearing about {target_age} — full "
                f"gleaming {snow_hair_desc}, serene weathered nobility illuminated by ethereal "
                f"spirit-light, awe-inspiring eyes, while keeping {pron} EXACT facial identity and bone structure "
                f"immediately recognisable"
            )
        robes_desc = (
            (
                f"completely NEW ethereal solitary-hermit layered robes of faded natural spirit-silk and drifting "
                f"mist-gauze (strictly loose wanderer attire — NO royal brocade, NO sovereign crown, NO jade sect seal)"
            )
            if is_loose
            else (
                f"completely NEW magnificent transcendent grand-sovereign layered spirit-silk robes beneath a drifting "
                f"translucent celestial gauze mantle glowing at its hems, three crossed collars richly wrought in spun "
                f"gold and silver cloud-scrolls, crowned with a majestic sovereign openwork diadem/crown"
            )
        )
        aura_desc = (
            f"a vast, radiant transcendent domain aura of shimmering {elem_col} qi, luminous spirit-motes, and "
            f"drifting celestial mist enveloping {pron} silhouette in awe-inspiring calm"
        )
        pose_desc = (
            f"a COMPLETELY NEW majestic three-quarter portrait (distinct pose, distinct head angle, zero copied "
            f"props or background from the reference), standing serene above a vast starlit sea of clouds or "
            f"moonlit celestial summit with dramatic ethereal rim light from above-left"
        )
        continuity = (
            f"CONTINUITY REFERENCE INSTRUCTION: The attached image shows this EXACT SAME {sex_word} ({name}) "
            f"decades earlier. Keep ONLY {pron} facial identity unmistakable — identical face shape, eye shape "
            f"and iris colour, eyebrows, nose, and lips — now {stage_desc}. Paint a COMPLETELY NEW transcendent "
            f"elder/apex portrait with unmistakable aging/silver temple streaks, majestic sovereign robes, celestial "
            f"diadem, radiant domain aura, fresh pose, and sweeping starlit/cloud-sea summit backdrop. Keep Song/Tang "
            f"luminous xianxia oil-painting brushwork, chest-up three-quarter framing, head in upper third."
        )

    parts = [continuity, XIANXIA_STYLE, USAGE]
    if sheet:
        parts.append(f"The sect's dress: {sheet}")
    identity_line = f"{name}" + (f" ({gloss})" if gloss else "") + (f", {role}" if role else "")
    if pers:
        identity_line += f"; temperament: {pers}"
    subject_block = (
        f"The subject, a {sex_word} ({identity_line}), now appearing about {target_age}: "
        f"Canon identity anchors carried faithfully from earlier life: {p0_anchor} "
        f"Phase evolution: {subj_pron.capitalize()} wears {robes_desc}. "
        f"Power: {aura_desc}. "
        f"Composition & lighting: {pose_desc}. "
        f"Strictly no text, no Chinese/Vietnamese characters, no glyphs, no frames, no borders, no watermarks."
    )
    parts.append(subject_block)
    return "\n\n".join(parts), ref_path


def build_type_prompt(spec: dict[str, str], dress: dict[str, str]) -> str:
    """Assemble a fresh high-tier generic type portrait prompt matching existing cast/type art direction."""
    att = spec["attire"]
    sheet = dress.get(f"x:{att}") or dress.get(att) or ""
    parts = [XIANXIA_STYLE, USAGE]
    if sheet:
        parts.append(f"The sect's dress: {sheet}")
    parts.append(
        f"The subject: {spec['archetype']}. "
        f"High-realm cultivator bearing (Kết Đan / Nguyên Anh): rich layered silk robes with fine embroidery, "
        f"jade or silver/gold ornaments, quiet formidable presence, and subtle luminous qi motes. "
        f"Strictly no text, no letters, no characters, no frames, no borders, no watermarks."
    )
    return "\n\n".join(parts)


def collect_jobs() -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Build deterministic ordered job lists for all 108 cast phase portraits and 24 high-tier type portraits."""
    by_key, authored, dress, _sects = load_context()
    cast_jobs: list[dict[str, Any]] = []
    for ck in ALL_CAST_KEYS:
        if ck not in by_key:
            raise SystemExit(f"Cast key missing from world_history.json: {ck}")
        if ck not in authored:
            raise SystemExit(f"Cast key missing from authored portraits: {ck}")
        phases = [2] if ck in HEROINES_P2_ONLY else [1, 2]
        group = (
            "heroine"
            if ck in HEROINES_P2_ONLY or ck in HEROINES_BOTH
            else ("great_head_ht" if ck in GREAT_HEADS_AND_HOA_THAN else ("top_leader" if ck in TOP_RECURRING_LEADERS else "rising_rival"))
        )
        for ph in phases:
            out_key = f"{ck}__p{ph}"
            prompt, ref_path = build_cast_phase_prompt(ck, ph, by_key[ck], authored[ck], dress)
            cast_jobs.append(
                {
                    "kind": "cast",
                    "group": group,
                    "base_key": ck,
                    "phase": ph,
                    "key": out_key,
                    "prompt": prompt,
                    "ref_path": str(ref_path),
                    "raw_path": str(RAW_CAST_DIR / f"{out_key}.png"),
                    "meta_path": str(META_DIR / f"cast__{out_key}.json"),
                    "dst_webp": str(CAST_DIR / f"{out_key}.webp"),
                }
            )

    type_jobs: list[dict[str, Any]] = []
    for spec in TYPE_SPECS:
        tk = spec["key"]
        type_jobs.append(
            {
                "kind": "type",
                "group": f"type_{spec['sex']}_{spec['attire']}",
                "base_key": tk,
                "phase": 0,
                "key": tk,
                "prompt": build_type_prompt(spec, dress),
                "ref_path": "",
                "raw_path": str(RAW_TYPE_DIR / f"{tk}.png"),
                "meta_path": str(META_DIR / f"type__{tk}.json"),
                "dst_webp": str(TYPE_DIR / f"{tk}.webp"),
            }
        )
    return cast_jobs, type_jobs


def _pace(min_interval: float = 0.25) -> None:
    global _NEXT_TS
    with _PACE_LOCK:
        now = time.monotonic()
        if now < _NEXT_TS:
            time.sleep(_NEXT_TS - now)
        _NEXT_TS = max(now, _NEXT_TS) + min_interval


def _estimate_cost_from_usage(usage: dict | None, is_edit: bool) -> float:
    """Estimate actual USD cost calibrated to gpt-image-2.6-sunburst low pricing (~$0.011 gen, ~$0.015 edit)."""
    if not isinstance(usage, dict):
        return EST_EDIT_LOW_USD if is_edit else EST_GEN_LOW_USD
    in_det = usage.get("input_tokens_details") or {}
    out_det = usage.get("output_tokens_details") or {}
    text_in = int(in_det.get("text_tokens", 0) or 0)
    img_in = int(in_det.get("image_tokens", 0) or 0)
    img_out = int(out_det.get("image_tokens", usage.get("output_tokens", 0)) or 0)
    calc = (text_in * 4.0 + img_in * 6.0 + img_out * 16.5) / 1_000_000.0
    if calc <= 0.0:
        return EST_EDIT_LOW_USD if is_edit else EST_GEN_LOW_USD
    return round(calc, 5)


def _webp_to_png_bytes(webp_path: Path, max_side: int = 1024) -> bytes:
    """Convert reference portrait WebP to clean PNG bytes (resized gently to keep upload fast & crisp)."""
    with Image.open(webp_path) as im:
        rgb = im.convert("RGB")
        # 512x768 preserves complete facial identity at lower input image token cost (~384-768 tokens)
        if max(rgb.size) > max_side:
            rgb.thumbnail((max_side, max_side), Image.LANCZOS)
        buf = io.BytesIO()
        rgb.save(buf, format="PNG")
        return buf.getvalue()


def _call_edit(prompt: str, ref_webp: Path, api_key: str) -> dict:
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"

    png_bytes = _webp_to_png_bytes(ref_webp, max_side=512)
    boundary = f"----S4PortraitEdit{uuid.uuid4().hex}"
    fields = {
        "model": MODEL,
        "prompt": prompt,
        "n": "1",
        "size": SIZE,
        "quality": QUALITY,
        "output_format": "png",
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
    body = b"".join(chunks)

    req = urllib.request.Request(
        OPENAI_EDIT_URL,
        data=body,
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": f"multipart/form-data; boundary={boundary}",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=600) as fh:
        return json.loads(fh.read().decode("utf-8"))


def _call_generate(prompt: str, api_key: str) -> dict:
    assert MODEL == "gpt-image-2.6-sunburst"
    assert QUALITY == "low"
    assert SIZE == "1024x1536"

    payload = json.dumps(
        {
            "model": MODEL,
            "prompt": prompt,
            "n": 1,
            "size": SIZE,
            "quality": QUALITY,
            "output_format": "png",
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        OPENAI_GEN_URL,
        data=payload,
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=600) as fh:
        return json.loads(fh.read().decode("utf-8"))


def paint_job(job: dict[str, Any], api_key: str, force: bool, max_spend: float) -> tuple[str, str, float]:
    """Paint one cast phase or type portrait with retries and strict budget guard."""
    global _SPEND_USD
    raw_path = Path(job["raw_path"])
    meta_path = Path(job["meta_path"])
    tag = f"{job['kind']}/{job['key']}"

    if raw_path.is_file() and raw_path.stat().st_size > 0 and not force:
        return tag, "skip", 0.0

    is_edit = bool(job["ref_path"])
    est_next = EST_EDIT_LOW_USD if is_edit else EST_GEN_LOW_USD
    with _SPEND_LOCK:
        if _SPEND_USD + est_next > max_spend:
            return tag, f"budget_cap (${_SPEND_USD:.3f} >= ${max_spend:.2f})", 0.0
        _SPEND_USD += est_next

    t0 = time.monotonic()
    resp = None
    last_err = ""
    for attempt in range(4):
        _pace(0.25)
        try:
            if is_edit:
                resp = _call_edit(job["prompt"], Path(job["ref_path"]), api_key)
            else:
                resp = _call_generate(job["prompt"], api_key)
            break
        except urllib.error.HTTPError as exc:
            msg = exc.read().decode("utf-8", errors="replace")[:350]
            last_err = f"HTTP {exc.code}: {msg}"
            if exc.code in (429, 500, 502, 503, 504) and attempt < 3:
                time.sleep(12 * (attempt + 1))
                continue
            break
        except Exception as exc:
            last_err = f"error: {exc}"
            if attempt < 3:
                time.sleep(8 * (attempt + 1))
                continue
            break

    if resp is None:
        with _SPEND_LOCK:
            _SPEND_USD = max(0.0, _SPEND_USD - est_next)
        return tag, f"FAIL {last_err}", 0.0

    raw_bytes = base64.b64decode(resp["data"][0]["b64_json"])
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_raw = raw_path.with_suffix(".png.tmp")
    tmp_raw.write_bytes(raw_bytes)
    os.replace(tmp_raw, raw_path)

    usage = resp.get("usage")
    actual_est = _estimate_cost_from_usage(usage, is_edit=is_edit)
    with _SPEND_LOCK:
        _SPEND_USD = max(0.0, _SPEND_USD - est_next + actual_est)

    meta_path.parent.mkdir(parents=True, exist_ok=True)
    meta = {
        "kind": job["kind"],
        "group": job["group"],
        "key": job["key"],
        "base_key": job["base_key"],
        "phase": job["phase"],
        "endpoint": "edits" if is_edit else "generations",
        "ref_path": job["ref_path"] or None,
        "model": MODEL,
        "quality": QUALITY,
        "size": SIZE,
        "elapsed_s": round(time.monotonic() - t0, 2),
        "usage": usage,
        "est_cost_usd": actual_est,
        "prompt": job["prompt"],
    }
    meta_path.write_text(json.dumps(meta, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return tag, f"ok ({meta['elapsed_s']}s, ~${actual_est:.4f})", actual_est


def cmd_plan(_args: argparse.Namespace) -> int:
    cast_jobs, type_jobs = collect_jobs()
    STAGE_DIR.mkdir(parents=True, exist_ok=True)
    gdignore = STAGE_DIR / ".gdignore"
    if not gdignore.exists():
        gdignore.write_text("", encoding="utf-8")

    # Save prompt dump for inspection
    lines = [
        f"# Stage 4 Portrait Pipeline Plan — {len(cast_jobs)} cast phase + {len(type_jobs)} type = {len(cast_jobs) + len(type_jobs)} total",
        f"# Model: {MODEL} | Quality: {QUALITY} | Size: {SIZE}",
        "",
    ]
    for j in cast_jobs + type_jobs:
        lines.append(f"=== {j['kind'].upper()} | {j['key']} | group={j['group']} | ref={j['ref_path'] or 'none'} ===")
        lines.append(j["prompt"])
        lines.append("")
    (STAGE_DIR / "planned_prompts.txt").write_text("\n".join(lines), encoding="utf-8")

    todo_cast = sum(1 for j in cast_jobs if not Path(j["raw_path"]).is_file())
    todo_type = sum(1 for j in type_jobs if not Path(j["raw_path"]).is_file())
    est_cast = todo_cast * EST_EDIT_LOW_USD
    est_type = todo_type * EST_GEN_LOW_USD
    print(f"Plan ready -> {STAGE_DIR / 'planned_prompts.txt'}")
    print(f"  Cast phase portraits : {len(cast_jobs)} total ({todo_cast} remaining) across {len(ALL_CAST_KEYS)} cast")
    print(f"    - Heroines         : {len(HEROINES_P2_ONLY) + len(HEROINES_BOTH)} cast -> {len(HEROINES_P2_ONLY) + 2*len(HEROINES_BOTH)} portraits")
    print(f"    - Great Heads + HT : {len(GREAT_HEADS_AND_HOA_THAN)} cast -> {2*len(GREAT_HEADS_AND_HOA_THAN)} portraits")
    print(f"    - Top Leaders      : {len(TOP_RECURRING_LEADERS)} cast -> {2*len(TOP_RECURRING_LEADERS)} portraits")
    print(f"    - Rising Rivals    : {len(RISING_RIVALS_AND_PRODIGIES)} cast -> {2*len(RISING_RIVALS_AND_PRODIGIES)} portraits")
    print(f"  Type high portraits  : {len(type_jobs)} total ({todo_type} remaining; 12 F + 12 M)")
    print(f"  Model / Quality / Sz : {MODEL} / {QUALITY} / {SIZE}")
    print(f"  Est. sync cost       : ~${est_cast + est_type:.2f} USD (cast edits ~${est_cast:.2f} + type gens ~${est_type:.2f})")
    return 0


def cmd_pilot(args: argparse.Namespace) -> int:
    """Run a 2-image live pilot (1 cast edit + 1 type generation) to verify exact usage & visual continuity."""
    cast_jobs, type_jobs = collect_jobs()
    STAGE_DIR.mkdir(parents=True, exist_ok=True)
    (STAGE_DIR / ".gdignore").write_text("", encoding="utf-8")
    api_key = get_openai_api_key()

    sample_cast = next(j for j in cast_jobs if j["key"] == "to_cam_loan__p1")
    sample_type = next(j for j in type_jobs if j["key"] == "f_prime_loose_high_1")

    for j in (sample_cast, sample_type):
        tag, status, cost = paint_job(j, api_key, force=args.force, max_spend=0.50)
        meta = json.loads(Path(j["meta_path"]).read_text(encoding="utf-8")) if Path(j["meta_path"]).is_file() else {}
        print(f"PILOT {tag}: {status} | usage={meta.get('usage')}")
    return 0


def cmd_paint(args: argparse.Namespace) -> int:
    cast_jobs, type_jobs = collect_jobs()
    STAGE_DIR.mkdir(parents=True, exist_ok=True)
    (STAGE_DIR / ".gdignore").write_text("", encoding="utf-8")

    selected: list[dict[str, Any]] = []
    if args.kind in ("cast", "all"):
        selected.extend(cast_jobs)
    if args.kind in ("type", "all"):
        selected.extend(type_jobs)

    if args.only:
        wanted = {k.strip() for k in args.only.split(",") if k.strip()}
        selected = [j for j in selected if j["key"] in wanted or j["base_key"] in wanted]
        if not selected:
            raise SystemExit(f"No jobs matched --only {args.only!r}")

    todo = [j for j in selected if args.force or not (Path(j["raw_path"]).is_file() and Path(j["raw_path"]).stat().st_size > 0)]
    print(
        f"Painting {len(todo)}/{len(selected)} portrait(s) "
        f"(model={MODEL}, quality={QUALITY}, size={SIZE}, jobs={args.jobs}, max_spend=${args.max_spend:.2f})",
        flush=True,
    )
    if not todo:
        print("Nothing to paint — all selected raw PNGs exist.")
        return 0

    api_key = get_openai_api_key()
    failures: list[tuple[str, str]] = []
    done = 0
    total_cost = 0.0
    t_start = time.monotonic()

    with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as ex:
        futs = [ex.submit(paint_job, j, api_key, args.force, args.max_spend) for j in todo]
        for fut in concurrent.futures.as_completed(futs):
            tag, status, cost = fut.result()
            done += 1
            total_cost += cost
            if status.startswith("FAIL") or status.startswith("budget_cap"):
                failures.append((tag, status))
            print(f"[{done:3d}/{len(todo):3d}] {tag:34s} {status}", flush=True)

    elapsed = time.monotonic() - t_start
    print(f"\nFinished {done} jobs in {elapsed:.1f}s | est spend this run: ~${total_cost:.3f} | failures: {len(failures)}")
    if failures:
        for tag, st in failures:
            print(f"  FAILURE: {tag} -> {st}", file=sys.stderr)
        return 1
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


def _paste_portrait(sheet: Image.Image, draw: ImageDraw.ImageDraw, src: Path, x: int, y: int, w: int, h: int, badge: str, font) -> bool:
    if src.is_file():
        with Image.open(src) as im:
            tile = im.convert("RGB").resize((w, h), Image.LANCZOS)
        sheet.paste(tile, (x, y))
        draw.rectangle([x + 4, y + 4, x + 36, y + 22], fill=(18, 16, 20))
        draw.text((x + 8, y + 6), badge, fill=(238, 214, 148), font=font)
        return True
    draw.rectangle([x, y, x + w - 1, y + h - 1], fill=(42, 22, 28), outline=(170, 60, 70), width=2)
    draw.text((x + 10, y + h // 2 - 8), f"MISS {badge}", fill=(230, 140, 150), font=font)
    return False


def _build_triplet_sheet(cast_keys: list[str], out_path: Path, title: str, cols: int = 2) -> None:
    """Build a visual QC contact sheet of [p0 | p1 | p2] triplets for cast aging continuity."""
    tw, th = 160, 240  # exact 2:3 ratio
    igap = 4
    cell_w = tw * 3 + igap * 2
    label_h = 28
    gx, gy = 18, 16
    margin = 20
    hdr_h = 36
    rows = (len(cast_keys) + cols - 1) // cols

    sw = margin * 2 + cols * cell_w + (cols - 1) * gx
    sh = margin * 2 + hdr_h + rows * (th + label_h) + (rows - 1) * gy
    sheet = Image.new("RGB", (sw, sh), (18, 18, 22))
    draw = ImageDraw.Draw(sheet)
    font_hdr = _load_font(20)
    font_lbl = _load_font(15)
    font_bdg = _load_font(12)

    draw.text((margin, margin + 4), title, fill=(238, 214, 148), font=font_hdr)

    for idx, ck in enumerate(cast_keys):
        r, c = divmod(idx, cols)
        x = margin + c * (cell_w + gx)
        y = margin + hdr_h + r * (th + label_h + gy)

        p0 = CAST_DIR / f"{ck}.webp"
        p1 = RAW_CAST_DIR / f"{ck}__p1.png"
        if not p1.is_file():
            p1 = CAST_DIR / f"{ck}__p1.webp"
        p2 = RAW_CAST_DIR / f"{ck}__p2.png"
        if not p2.is_file():
            p2 = CAST_DIR / f"{ck}__p2.webp"

        _paste_portrait(sheet, draw, p0, x, y, tw, th, "P0", font_bdg)
        _paste_portrait(sheet, draw, p1, x + tw + igap, y, tw, th, "P1", font_bdg)
        _paste_portrait(sheet, draw, p2, x + (tw + igap) * 2, y, tw, th, "P2", font_bdg)

        draw.rectangle([x, y + th, x + cell_w - 1, y + th + label_h - 1], fill=(28, 28, 34))
        draw.text((x + 8, y + th + 6), f"{idx + 1:02d}. {ck}  (P0 -> P1 -> P2)", fill=(232, 228, 218), font=font_lbl)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, "PNG")
    print(f"wrote {out_path.relative_to(REPO_ROOT)} ({sw}x{sh}, {len(cast_keys)} triplets)")


def _build_type_sheet(out_path: Path) -> None:
    """Build a 6x4 QC contact sheet of all 24 high-tier generic type portraits."""
    cols, rows = 6, 4
    tw, th = 220, 330
    label_h = 30
    gx, gy = 14, 14
    margin = 20
    hdr_h = 36

    sw = margin * 2 + cols * tw + (cols - 1) * gx
    sh = margin * 2 + hdr_h + rows * (th + label_h) + (rows - 1) * gy
    sheet = Image.new("RGB", (sw, sh), (18, 18, 22))
    draw = ImageDraw.Draw(sheet)
    font_hdr = _load_font(20)
    font_lbl = _load_font(12)
    font_bdg = _load_font(12)

    draw.text((margin, margin + 4), "Stage 4 High-Tier Generic Portraits (+24: 12 Female top 2 rows | 12 Male bottom 2 rows)", fill=(238, 214, 148), font=font_hdr)

    for idx, spec in enumerate(TYPE_SPECS):
        r, c = divmod(idx, cols)
        x = margin + c * (tw + gx)
        y = margin + hdr_h + r * (th + label_h + gy)
        tk = spec["key"]
        src = RAW_TYPE_DIR / f"{tk}.png"
        if not src.is_file():
            src = TYPE_DIR / f"{tk}.webp"
        _paste_portrait(sheet, draw, src, x, y, tw, th, spec["sex"].upper(), font_bdg)
        draw.rectangle([x, y + th, x + tw - 1, y + th + label_h - 1], fill=(28, 28, 34))
        draw.text((x + 6, y + th + 7), tk, fill=(232, 228, 218), font=font_lbl)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path, "PNG")
    print(f"wrote {out_path.relative_to(REPO_ROOT)} ({sw}x{sh}, {len(TYPE_SPECS)} type portraits)")


def cmd_contact_sheets(_args: argparse.Namespace) -> int:
    QC_DIR.mkdir(parents=True, exist_ok=True)
    heroines = HEROINES_P2_ONLY + HEROINES_BOTH
    others = GREAT_HEADS_AND_HOA_THAN + TOP_RECURRING_LEADERS + RISING_RIVALS_AND_PRODIGIES
    _build_triplet_sheet(heroines, QC_DIR / "qc_01_heroines_16.png", "QC Sheet 1: 16 Heroines Life-Phase Triplets (P0 -> P1 -> P2)", cols=2)
    _build_triplet_sheet(others[:20], QC_DIR / "qc_02_leaders_20.png", "QC Sheet 2: Great Sect Heads, Hoa Than & Top Leaders (20 Triplets)", cols=2)
    _build_triplet_sheet(others[20:], QC_DIR / "qc_03_rivals_20.png", "QC Sheet 3: Top Leaders & Rising Rivals (20 Triplets)", cols=2)
    _build_type_sheet(QC_DIR / "qc_04_type_high_24.png")
    _build_triplet_sheet(["mac_quy_khu", "han_tu_nguu"], QC_DIR / "qc_05_hermits_fix.png", "QC Sheet 5: P1-4 Canon Loose-Hermit Hoa Than Repaint (P0 -> P1 -> P2)", cols=1)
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
    cast_jobs, type_jobs = collect_jobs()
    missing_raw = [j["key"] for j in (cast_jobs + type_jobs) if not Path(j["raw_path"]).is_file()]
    if missing_raw and not args.partial:
        raise SystemExit(f"Missing {len(missing_raw)} raw PNG(s): {', '.join(missing_raw[:12])}")

    installed_cast = 0
    installed_type = 0
    imports_written = 0
    total_bytes = 0

    for j in cast_jobs + type_jobs:
        raw_p = Path(j["raw_path"])
        if not raw_p.is_file():
            continue
        dst_p = Path(j["dst_webp"])
        dst_p.parent.mkdir(parents=True, exist_ok=True)
        if args.force or not dst_p.is_file() or raw_p.stat().st_mtime > dst_p.stat().st_mtime:
            with Image.open(raw_p) as im:
                rgb = im.convert("RGB")
                if rgb.size != TARGET_PX:
                    rgb = rgb.resize(TARGET_PX, Image.LANCZOS)
                rgb.save(dst_p, "WEBP", quality=WEBP_QUALITY, method=WEBP_METHOD)
        total_bytes += dst_p.stat().st_size
        if _write_import_file(j["kind"], j["key"], force=args.force_imports):
            imports_written += 1
        if j["kind"] == "cast":
            installed_cast += 1
        else:
            installed_type += 1

    # Rebuild portraits.json preserving exact layout (indent=1, no trailing newline)
    idx = json.loads(PORTRAITS_JSON.read_text(encoding="utf-8"))
    idx["type"] = sorted(p.stem for p in TYPE_DIR.glob("*.webp"))
    idx["cast"] = sorted(p.stem for p in CAST_DIR.glob("*.webp"))
    with open(PORTRAITS_JSON, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(json.dumps(idx, ensure_ascii=False, indent=1))

    # Print comprehensive integrity summary
    p1_keys = [k for k in idx["cast"] if k.endswith("__p1")]
    p2_keys = [k for k in idx["cast"] if k.endswith("__p2")]
    multi_bases = {k[:-4] for k in p1_keys} | {k[:-4] for k in p2_keys}

    # Sum actual tracked spend from meta files
    meta_files = sorted(META_DIR.glob("*.json"))
    total_spend = 0.0
    for mf in meta_files:
        try:
            total_spend += float(json.loads(mf.read_text(encoding="utf-8")).get("est_cost_usd", 0.0))
        except Exception:
            pass

    print(
        f"INSTALLED OK:\n"
        f"  New cast phase WebPs : {installed_cast}\n"
        f"  New type high WebPs  : {installed_type}\n"
        f"  New .webp.import     : {imports_written}\n"
        f"  Encoded size         : {total_bytes / 1e6:.2f} MB\n"
        f"  portraits.json totals: type={len(idx['type'])}, cast={len(idx['cast'])}, tribulation={len(idx.get('tribulation', []))}\n"
        f"  Phase totals         : __p1={len(p1_keys)}, __p2={len(p2_keys)}, multi_portrait_cast={len(multi_bases)}\n"
        f"  Meta est total spend : ~${total_spend:.3f} USD ({len(meta_files)} meta files)"
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="Stage 4 Life-Phase Aging & High-Tier Generic Portraits Pipeline.")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("plan", help="Validate 108 cast + 24 type jobs, dump prompts, report cost.")

    pp = sub.add_parser("pilot", help="Paint 2 pilot images (1 cast edit + 1 type gen) to verify usage & quality.")
    pp.add_argument("--force", action="store_true")

    pa = sub.add_parser("paint", help="Paint portraits via OpenAI gpt-image-2.6-sunburst at quality=low.")
    pa.add_argument("--kind", choices=("cast", "type", "all"), default="all")
    pa.add_argument("--only", default="", help="Comma-separated key(s) or base_key(s) to paint/repaint.")
    pa.add_argument("--jobs", type=int, default=6)
    pa.add_argument("--force", action="store_true")
    pa.add_argument("--max-spend", type=float, default=DEFAULT_MAX_SPEND_USD)

    sub.add_parser("contact-sheets", help="Build labeled visual QC contact sheets.")

    pi = sub.add_parser("install", help="Encode 1024x1536 WebPs, write .webp.import files, update portraits.json.")
    pi.add_argument("--partial", action="store_true")
    pi.add_argument("--force", action="store_true")
    pi.add_argument("--force-imports", action="store_true")
    return p


def main() -> int:
    args = build_parser().parse_args()
    if args.cmd == "plan":
        return cmd_plan(args)
    if args.cmd == "pilot":
        return cmd_pilot(args)
    if args.cmd == "paint":
        return cmd_paint(args)
    if args.cmd == "contact-sheets":
        return cmd_contact_sheets(args)
    if args.cmd == "install":
        return cmd_install(args)
    raise SystemExit(f"Unknown command: {args.cmd}")


if __name__ == "__main__":
    sys.exit(main())
