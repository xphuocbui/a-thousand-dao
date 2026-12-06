#!/usr/bin/env python3
r"""Strict upfront staging-pack validator for Act X: Elixirs, Arrays & Heavenly Treasures.

Validates staging packs under `design/world/depth/act10_craft_treasures/pack_act10_*.json`
against `PACK_SCHEMA.md`, `ENGINE_SPEC.md`, `XIANXIA_GUIDE.md`, `CANON_HOOKS.md`,
`RUBRIC_CRAFT.md`, `RUBRIC_PROSE.md`, live `assets/data/*.json`, live
`assets/data/world_continent.json` + `assets/map/continent_11_grid.bin`, and
`tools/l10n/lint_glossary.py` (Glossary C1-C10 with `check_c6_c8=True`).

Usage:
  python -I tools/design/world/check_act10_craft.py <pack.json ...>
  python -I tools/design/world/check_act10_craft.py --all
  python -I tools/design/world/check_act10_craft.py --all --require-polish
  python -I tools/design/world/check_act10_craft.py --all --json
  python -I tools/design/world/check_act10_craft.py --self-test
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
import json
import math
from pathlib import Path
import re
import struct
import sys
import tempfile
import unicodedata
import zlib
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_MAP_DIR = REPO_ROOT / "assets" / "map"
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act10_craft_treasures"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

if str(L10N_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(L10N_TOOLS_DIR))

import lint_glossary  # noqa: E402

# --- Domain & Locked Roster Constants -------------------------------------------------------------

VALID_DOMAINS = ("items_herbs", "items_recipes", "crafting_formations", "items_treasures")
VALID_OWNERS = ("@a10-herbs", "@a10-pills", "@a10-formations", "@a10-treasures")
DOMAIN_VALID_OWNERS: dict[str, set[str]] = {
    "items_herbs": {"@a10-herbs", "@a10-xianxia-expert"},
    "items_recipes": {"@a10-pills", "@a10-xianxia-expert"},
    "crafting_formations": {"@a10-formations", "@a10-lore-advisor"},
    "items_treasures": {"@a10-treasures", "@a10-lore-advisor"},
}
DOMAIN_PACK_ID: dict[str, str] = {
    "items_herbs": "pack_act10_herbs",
    "items_recipes": "pack_act10_pills",
    "crafting_formations": "pack_act10_formations",
    "items_treasures": "pack_act10_treasures",
}
DOMAIN_EXPECTED_NEW: dict[str, int] = {
    "items_herbs": 17,
    "items_recipes": 22,
    "crafting_formations": 9,
    "items_treasures": 11,
}
ICON_REQUIRED_DOMAINS = {"items_herbs", "items_recipes", "items_treasures"}

VALID_ANGLES = (
    "material_craft",
    "process_tell",
    "continent_origin",
    "sensory_price",
    "trade_ledger",
    "historical_trace",
)

# Per-pack diversity caps (RUBRIC_CRAFT.md §3.3)
PACK_MIN_ANGLES: dict[str, int] = {
    "items_herbs": 5,
    "items_recipes": 5,
    "crafting_formations": 4,
    "items_treasures": 5,
}
PACK_MAX_SINGLE_ANGLE: dict[str, int] = {
    "items_herbs": 5,
    "items_recipes": 6,
    "crafting_formations": 3,
    "items_treasures": 3,
}
PACK_MAX_OPENER_COUNT: dict[str, int] = {
    "items_herbs": 2,
    "items_recipes": 2,
    "crafting_formations": 1,
    "items_treasures": 1,
}

VALID_TOP_KEYS = {"schema_version", "pack_id", "owner", "domain", "entries", "existing_polish"}
REQUIRED_TOP_KEYS = {"schema_version", "pack_id", "owner", "domain", "entries"}
BASE_ENTRY_KEYS = {"id", "angle", "name_vi", "name_en", "desc_vi", "desc_en", "lore_vi", "lore_en", "data"}
OPTIONAL_ENTRY_KEYS = {"icon_prompt"}
POLISH_REQUIRED_KEYS = {"id", "angle", "lore_vi", "lore_en"}
POLISH_OPTIONAL_KEYS = {"desc_vi", "desc_en", "icon_prompt"}

# Locked 59-ID roster (PACK_SCHEMA.md §6 & XIANXIA_GUIDE.md + #386)
LOCKED_NEW_ROSTER: dict[str, dict[str, tuple[str, str]]] = {
    "items_herbs": {
        "bach_kim_hoa": ("Bạch Kim Hoa", "Pale-Gold Blossom"),
        "thanh_lo_truc": ("Thanh Lộ Trúc", "Azure-Dew Bamboo"),
        "tu_loi_truc": ("Tử Lôi Trúc", "Purple-Thunder Bamboo"),
        "thanh_phong_diep": ("Thanh Phong Diệp", "Azure-Gale Leaf"),
        "u_minh_chi": ("U Minh Chi", "Nether-Shade Spirit Mushroom"),
        "dia_nhu_sam": ("Địa Nhũ Sâm", "Earth-Marrow Ginseng"),
        "han_suong_lien": ("Hàn Sương Liên", "Cold-Frost Lotus"),
        "huyet_ngoc_qua": ("Huyết Ngọc Quả", "Blood-Jade Fruit"),
        "ngoc_tuy_chi": ("Ngọc Tủy Chi", "Jade-Marrow Spirit Mushroom"),
        "hau_tho_linh_sam": ("Hậu Thổ Linh Sâm", "Deep-Earth Spirit Ginseng"),
        "thuy_nguyet_lan": ("Thủy Nguyệt Lan", "Water-Moon Orchid"),
        "thai_duong_qua": ("Thái Dương Quả", "Solar-Radiance Fruit"),
        "hu_khong_hoa": ("Hư Không Hoa", "Void-Rift Blossom"),
        "huyen_hoang_qua": ("Huyền Hoàng Quả", "Dark-Yellow Earth Fruit"),
        "xich_tinh_linh_chi": ("Xích Tinh Linh Chi", "Crimson-Star Spirit Mushroom"),
        "hon_nguyen_dao_chi": ("Hỗn Nguyên Đạo Chi", "Primordial-Origin Spirit Mushroom"),
        "thien_ha_ngoc_lien": ("Thiên Hà Ngọc Liên", "Star-River Jade Lotus"),
    },
    "items_recipes": {
        "xich_diem_dan": ("Xích Diễm Đan", "Crimson-Flame Pill"),
        "lieu_nguyen_dan": ("Liêu Nguyên Đan", "Prairie-Fire Pill"),
        "ngoc_tuy_dan": ("Ngọc Tủy Đan", "Jade-Marrow Pill"),
        "huyet_sat_dan": ("Huyết Sát Đan", "Blood-Fiend Pill"),
        "thanh_lo_nguyen_dan": ("Thanh Lộ Nguyên Đan", "Azure-Dew Origin Pill"),
        "thien_hoa_nguyen_dan": ("Thiên Hỏa Nguyên Đan", "Heaven-Fire Origin Pill"),
        "thai_thanh_hoa_dan": ("Thái Thanh Hóa Đan", "Grand-Purity Transformation Pill"),
        "phan_thien_dao_dan": ("Phần Thiên Đạo Đan", "Sky-Scorching Dao Pill"),
        "khai_ngo_dan": ("Khai Ngộ Đan", "Enlightenment-Opening Pill"),
        "duong_hon_dan": ("Dưỡng Hồn Đan", "Soul-Nourishing Pill"),
        "kien_tam_dan": ("Kiên Tâm Đan", "Steadfast-Heart Pill"),
        "tu_van_dan": ("Tụ Vận Đan", "Fortune-Gathering Pill"),
        "tuyet_lien_giai_doc_dan": ("Tuyết Liên Giải Độc Đan", "Snow-Lotus Detox Pill"),
        "bang_tam_ngung_than_dan": ("Băng Tâm Ngưng Thần Đan", "Frost-Heart Spirit-Stilling Pill"),
        "thanh_hu_tinh_tran_dan": ("Thanh Hư Tịnh Trần Đan", "Clear-Void Dust-Washing Pill"),
        "sinh_co_tao_hoa_dan": ("Sinh Cơ Tạo Hóa Đan", "Life-Weaving Creation Pill"),
        "canh_kim_tinh_can_dan": ("Canh Kim Tịnh Căn Đan", "Keen-Metal Root-Purifying Pill"),
        "thanh_moc_tinh_can_dan": ("Thanh Mộc Tịnh Căn Đan", "Verdant-Wood Root-Purifying Pill"),
        "huyen_thuy_tinh_can_dan": ("Huyền Thủy Tịnh Căn Đan", "Profound-Water Root-Purifying Pill"),
        "xich_diem_tinh_can_dan": ("Xích Diễm Tịnh Căn Đan", "Scarlet-Flame Root-Purifying Pill"),
        "hau_tho_tinh_can_dan": ("Hậu Thổ Tịnh Căn Đan", "Deep-Earth Root-Purifying Pill"),
        "thien_nguyen_tho_dan": ("Thiên Nguyên Thọ Đan", "Heaven-Origin Longevity Pill"),
    },
    "crafting_formations": {
        "dia_hoa_dan": ("Địa Hỏa Tụ Đan Trận", "Earth-Fire Alchemy Array"),
        "linh_cham_bao": ("Linh Châm Luyện Bảo Trận", "Spirit-Anvil Refining Array"),
        "thanh_mac_phu": ("Thanh Mặc Phù Án Trận", "Clear-Ink Talisman Array"),
        "tinh_tam_tran": ("Tĩnh Tâm Ngưng Thần Trận", "Heart-Stilling Array"),
        "thanh_tuyen_tran": ("Thanh Tuyền Tẩy Độc Trận", "Clear-Spring Detox Array"),
        "an_vu_tran": ("Ẩn Vụ Mê Tung Trận", "Mist-Veil Concealment Array"),
        "ngu_thu_vien": ("Ngự Thú Linh Uẩn Trận", "Spirit-Beast Sanctuary Array"),
        "dan_van_tran": ("Đan Vận Hồi Nguyên Trận", "Elixir-Resonance Array"),
        "ngu_hanh_dinh": ("Ngũ Hành Định Mạch Trận", "Five-Element Stabilizing Array"),
    },
    "items_treasures": {
        "han_bang_linh_phach": ("Hàn Băng Linh Phách", "Glacial-Ice Spirit Amber"),
        "thien_loi_dao_tuy": ("Thiên Lôi Đạo Tủy", "Heaven-Thunder Dao Marrow"),
        "thai_hu_khong_tinh": ("Thái Hư Không Tinh", "Grand-Void Astral Crystal"),
        "ngu_sac_linh_lo": ("Ngũ Sắc Linh Lộ", "Five-Hue Spirit Dew"),
        "thai_at_tinh_can_lien": ("Thái Ất Tịnh Căn Liên", "Grand-Unity Root-Purifying Lotus"),
        "tay_tran_linh_tuyen": ("Tẩy Trần Linh Tuyền", "Dust-Washing Spirit Spring"),
        "ngo_dao_co_tra": ("Ngộ Đạo Cổ Trà", "Ancient Dao-Comprehension Tea"),
        "dia_mach_linh_tam": ("Địa Mạch Linh Tâm", "Earth-Vein Spirit Core"),
        "bat_tu_thanh_moc_tam": ("Bất Tử Thanh Mộc Tâm", "Undying Verdant-Wood Heart"),
        "cuu_chuyen_dinh_hon_chau": ("Cửu Chuyển Định Hồn Châu", "Nine-Turn Soul-Anchoring Pearl"),
        "thien_cong_dao_tinh": ("Thiên Công Đạo Tinh", "Heavenly-Artisan Dao Crystal"),
    },
}

# Locked herb metadata fallback (used when validating pack_act10_pills.json solo before herbs pack exists)
LOCKED_HERB_META: dict[str, tuple[tuple[str, ...], int]] = {
    "bach_kim_hoa": (("kim", "tho"), 14),
    "thanh_lo_truc": (("moc", "thuy"), 18),
    "tu_loi_truc": (("loi", "kim"), 55),
    "thanh_phong_diep": (("phong", "moc"), 48),
    "u_minh_chi": (("am", "tho"), 68),
    "dia_nhu_sam": (("tho", "kim"), 58),
    "han_suong_lien": (("bang", "thuy"), 165),
    "huyet_ngoc_qua": (("huyet", "hoa"), 160),
    "ngoc_tuy_chi": (("moc", "thuy"), 170),
    "hau_tho_linh_sam": (("tho", "hoa"), 185),
    "thuy_nguyet_lan": (("thuy", "moc"), 155),
    "thai_duong_qua": (("quang", "hoa"), 680),
    "hu_khong_hoa": (("hu_khong", "kim"), 720),
    "huyen_hoang_qua": (("tho", "kim"), 760),
    "xich_tinh_linh_chi": (("hoa", "tho"), 620),
    "hon_nguyen_dao_chi": (("hon_don", "tho", "moc"), 2800),
    "thien_ha_ngoc_lien": (("thuy", "kim", "bang"), 2600),
}

BASE_ELEMENTS = ("moc", "hoa", "tho", "kim", "thuy")
VARIANT_ELEMENTS = ("phong", "huyet", "hu_khong", "loi", "am", "hon_don", "quang", "bang")
ALL_ELEMENTS = set(BASE_ELEMENTS) | set(VARIANT_ELEMENTS)
CANONICAL_REALMS = ("luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than")
THIEN_PHU_KEYS = ("ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc")
VALID_PILL_EFFECT_TYPES = (
    "tu_vi", "dan_doc", "tam_ma", "heal_pct", "stat",
    "lifespan", "purity", "element_purity", "dual_cleanse",
)
VALID_FORMATION_STATS: dict[str, tuple[str, float, float]] = {
    # stat_key: (required_applies, min_per_level, max_per_level)
    "alchemy_success": ("home", 4.0, 10.0),
    "refining_success": ("home", 4.0, 10.0),
    "talisman_success": ("home", 4.0, 10.0),
    "tam_ma_resist_pct": ("home", 3.0, 12.0),
    "dan_doc_decay": ("home", 0.3, 1.0),
    "stealth": ("home", 2.5, 8.0),
    "companion_power_pct": ("always", 3.0, 10.0),
    "pill_effect_pct": ("home", 3.0, 10.0),
    "qi_deviation_pct": ("home", -15.0, -3.0),
}
VALID_TREASURE_EFFECT_TYPES = (
    "variant_catalyst",
    "targeted_purity",
    "cleanse_tolerance",
    "dao_tea",
    "abode_vein_core",
    "soul_longevity",
    "craft_catalyst",
)
VALID_CRAFT_SKILLS = ("dan_dao", "luyen_khi", "tran_phap", "phu_luc")
VALID_CRAFT_BONUS_STATS = ("alchemy_success", "refining_success", "talisman_success", "formation_power_pct")

# Herb economy bounds by rarity (RUBRIC_CRAFT.md §2.1): (min_yr, max_yr, min_v, max_v, min_s, max_s, max_yield_per_yr)
HERB_RARITY_BOUNDS: dict[int, tuple[int, int, int, int, int, int, float]] = {
    2: (5, 12, 10, 28, 7, 20, 2.0),
    3: (15, 35, 40, 85, 25, 55, 1.5),
    4: (40, 70, 130, 300, 75, 180, 2.5),
    5: (60, 120, 380, 1200, 200, 600, 11.0),
    6: (100, 150, 2000, 4500, 900, 2000, 24.0),
}
TREASURE_VALUE_BOUNDS: dict[int, tuple[int, int]] = {
    4: (800, 3000),
    5: (3500, 15000),
    6: (18000, 65000),
}

# Length bounds (RUBRIC_PROSE.md §1)
MIN_DESC_LEN = 15
MAX_DESC_VI = 140
MAX_DESC_EN = 150
MIN_LORE_VI = 80
MAX_LORE_VI = 220
MIN_LORE_EN = 90
MAX_LORE_EN = 240
MIN_ICON_PROMPT = 40
MAX_ICON_PROMPT = 280
WITHIN_PACK_JACCARD_WARN = 0.45
WITHIN_PACK_JACCARD_ERR = 0.55
CROSS_PACK_JACCARD_ERR = 0.60

# --- Compiled Regex Gates -------------------------------------------------------------------------

HANZI_RE = re.compile(r"[\u4e00-\u9fff\u3400-\u4dbf]")
PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
TOKEN_BRACE_RE = re.compile(r"\{[^{}\n]*\}")
BBCODE_MD_RE = re.compile(r"\[/?(?:b|i|u|color|url|img|center|right|left)\b|\*\*|__|```", re.IGNORECASE)
EXCLAMATION_RE = re.compile(r"!")
CONTROL_WS_RE = re.compile(r"[\r\n\t]")

# Stat-parroting in lore
STAT_PCT_RE = re.compile(r"[+\-]\s*\d+(?:\.\d+)?\s*%")
STAT_VI_PCT_RE = re.compile(r"(?<!\w)(?:tăng|cộng|giảm)\s+\d+(?:\.\d+)?\s*%", re.IGNORECASE)
RAW_STAT_KEY_RE = re.compile(
    r"(?<!\w)("
    r"max_uses|per_level|base_value|seed_price|realm_scale|alchemy_success|refining_success|"
    r"talisman_success|tam_ma_resist_pct|dan_doc_decay|companion_power_pct|pill_effect_pct|"
    r"qi_deviation_pct|density_bonus|herb_growth_pct|defense_pct|formation_power_pct|"
    r"evade_pct|khi_huyet_pct|linh_luc_pct|than_thuc_pct|dan_doc_resist_pct"
    r")(?!\w)",
    re.IGNORECASE,
)

# Glossary C1-C10 extensions
LUYEN_KHI_PHONG_RE = re.compile(r"luyện\s+khí\s+phòng", re.IGNORECASE)
ARTIFACT_LUYEN_KHI_VI_RE = re.compile(
    r"(?:"
    r"(?:chợ|lò|phường|tiệm|xưởng|thợ|nghề|đài|điện|đường|hội|phố|sạp|quầy|đồ|món|nghệ|trận)\s+luyện\s+khí|"
    r"luyện\s+khí\s+(?:sư|đài|lò|đỉnh|thuật|pháp\s+khí|pháp\s+bảo|linh\s+khí|cổ\s+khí|vũ\s+khí)"
    r")",
    re.IGNORECASE,
)
DAO_ORIGIN_RE = re.compile(r"\bdao\s+origin\b", re.IGNORECASE)
GOLDEN_CORE_EN_RE = re.compile(r"\bgolden\s+core\b", re.IGNORECASE)
BARE_HV_REALM_EN_RE = re.compile(
    r"\b("
    r"Luyện\s+Khí|Luyen\s+Khi|"
    r"Trúc\s+Cơ|Truc\s+Co|"
    r"Kết\s+Đan|Ket\s+Dan|"
    r"Kim\s+Đan|Kim\s+Dan|"
    r"Nguyên\s+Anh|Nguyen\s+Anh|"
    r"Hóa\s+Thần|Hoá\s+Thần|Hoa\s+Than"
    r")\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_EN_RE = re.compile(
    r"\b(?:"
    r"taels?\s+of\s+silver|"
    r"silver\s+(?:taels?|coins?|ingots?|pieces?|currency|stipend|fee|bribe|fine|pay|payment|debt|bounty|reward|pouches?|notes?|wages?|price|cost)|"
    r"gold\s+coins?|"
    r"(?:\d+|few|some|several|handful\s+of|pouch\s+of|bag\s+of|purse\s+of|pay(?:s|ing|ed)?|paid|cost(?:s|ing)?|worth|spend(?:s|ing)?|spent|earn(?:s|ed|ing)?|pocket(?:s|ed|ing)?|for|in)\s+(?:a\s+|some\s+|few\s+|several\s+)?silver"
    r")\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_VI_RE = re.compile(
    r"(?<!\w)(?:lạng\s+bạc|bạc\s+nén|nén\s+bạc|đồng\s+bạc|bạc\s+vụn|tiền\s+bạc|đồng\s+vàng)(?!\w)",
    re.IGNORECASE,
)

# Modernisms (RUBRIC_PROSE.md §3 + Act IX)
MODERNISM_EN_RE = re.compile(
    r"(?<!\w)("
    r"acid(?:ic|s|-leach\w*)?|"
    r"audit\w*|"
    r"(?:re)?calibrat\w*|"
    r"(?:over|under|high-|low-)?pressur(?:e|es|ed|ing|iz\w*)?|"
    r"checkpoints?|"
    r"pharmac(?:y|ies|ist|ists)|"
    r"whistleblow(?:er|ers|ing)|"
    r"credit\s+lines?|"
    r"censor[\-\s]agents?|"
    r"clinics?|canteens?|budgets?|missiles?|industrial|chemicals?|invoices?|valves?|voltage|"
    r"batter(?:y|ies)|laborator(?:y|ies)|dosages?|supplements?|metabolism|molecul\w*|synthetic|"
    r"kerosene|beakers?|thermos|static\s+charge|geothermal|overdrive"
    r")(?!\w)",
    re.IGNORECASE,
)
MODERNISM_VI_RE = re.compile(
    r"(?<!\w)("
    r"tụt\s+áp|sụt\s+áp|áp\s+lực|hiệu\s+chuẩn|"
    r"công\s+nghiệp|hóa\s+chất|hoá\s+chất|axit|"
    r"hóa\s+đơn|hoá\s+đơn|về\s+hưu|kiểm\s+toán|tích\s+điện|"
    r"dầu\s+h[oỏ]a|bi\s+đông|phòng\s+khám|căng\s+tin|căn\s+tin|"
    r"ngân\s+sách|tên\s+lửa|nhà\s+thuốc\s+tây|phòng\s+thí\s+nghiệm|"
    r"hóa\s+học|hoá\s+học|liều\s+lượng"
    r")(?!\w)|"
    r"(?<!\w)van\s+(?!xin\b|lạy\b|nài\b|vỉ\b)",
    re.IGNORECASE,
)

# Lore-only jade slip cliché ban (dao_slip desc is exempt)
JADE_SLIP_EN_RE = re.compile(r"\bjade\s+slips?\b", re.IGNORECASE)
JADE_SLIP_VI_RE = re.compile(r"(?<!\w)ngọc\s+giản(?!\w)", re.IGNORECASE)

# Western RPG calques (RUBRIC_PROSE.md §3 & XIANXIA_GUIDE.md §5.3)
RPG_CALQUE_EN_RE = re.compile(
    r"(?<!\w)("
    r"mana(?:\s+potions?)?|health\s+potions?|healing\s+potions?|"
    r"buffs?|debuffs?|cooldowns?|dps|enchant(?:s|ed|ing|ments?)?|"
    r"alchemical\s+reagents?|reagents?|item\s+slots?|spell\s+slots?|"
    r"stat\s+boosts?|crit(?:ical)?\s+(?:rate|chance|damage|dmg)|"
    r"magic\s+circles?|potion\s+brewers?|druids?|arcane|rpg"
    r")(?!\w)|\b(?:HP|MP|ATK|DEF|CD|DPS)\b",
    re.IGNORECASE,
)
RPG_CALQUE_VI_RE = re.compile(
    r"(?<!\w)("
    r"bình\s+máu|bình\s+mana|hồi\s+chiêu|cường\s+hóa\s+phép|phép\s+thuật|ma\s+pháp|"
    r"phù\s+phép|cày\s+cuốc|nguyên\s+liệu\s+phép"
    r")(?!\w)",
    re.IGNORECASE,
)
LORE_RPG_VI_RE = re.compile(r"(?<!\w)(?:chỉ\s+số|ô\s+trang\s+bị)(?!\w)", re.IGNORECASE)

# Hype adjectives / melodrama (RUBRIC_PROSE.md §3)
HYPE_EN_RE = re.compile(
    r"\b("
    r"legendary|devastating|unstoppable|terrifying|almighty|supreme|godlike|"
    r"earth[\-\s]shattering|unmatched|fearsome|mythic|epic|miraculous|ultimate|"
    r"insane|overpowered|peerless"
    r")\b",
    re.IGNORECASE,
)
HYPE_VI_RE = re.compile(
    r"(?<!\w)("
    r"vô\s+địch|vô\s+song|kinh\s+thiên\s+động\s+địa|tuyệt\s+thế|bá\s+đạo|"
    r"thần\s+kỳ|kinh\s+khủng|khủng\s+khiếp|nghịch\s+thiên|chấn\s+động\s+thiên\s+địa|"
    r"huyền\s+thoại|tối\s+thượng|siêu\s+phàm"
    r")(?!\w)",
    re.IGNORECASE,
)

# Simile crutches & Act VIII clichés (RUBRIC_PROSE.md §3)
SIMILE_EN_RE = re.compile(r"\bas\s+(?:if|though)\b", re.IGNORECASE)
SIMILE_VI_RE = re.compile(r"(?<!\w)(?:như\s+thể|tựa\s+hồ|tựa|như\s+muốn|giống\s+như\s+thể)(?!\w)", re.IGNORECASE)
CLICHE_EN_RE = re.compile(
    r"\b(?:nods?\s+(?:warmly|slightly)|cold\s+smile|cannot\s+help\s+but|a\s+reminder\s+that)\b",
    re.IGNORECASE,
)
CLICHE_VI_RE = re.compile(
    r"(?<!\w)(?:khẽ\s+gật\s+đầu|cười\s+lạnh|khóe\s+môi|khoé\s+môi|mắt\s+lóe\s+hàn\s+quang|"
    r"trầm\s+mặc\s+hồi\s+lâu|khiến\s+người\s+đời\s+hiểu\s+ra\s+rằng)(?!\w)",
    re.IGNORECASE,
)

# Buddhist creep ban (CANON_HOOKS.md §3.1 & XIANXIA_GUIDE.md §5.1)
BUDDHIST_VI_RE = re.compile(
    r"(?<!\w)(?:nhà\s+chùa|ngôi\s+chùa|thiền\s+sư|ni\s+cô|tụng\s+kinh|niết\s+bàn|xá\s+lợi|phật\s+quang)(?!\w)",
    re.IGNORECASE,
)
BUDDHIST_EN_RE = re.compile(r"\b(?:buddhist|monastery|monasteries|nirvana|sutra|sutras|zen\s+monk)\b", re.IGNORECASE)

# US English spelling gate (RUBRIC_PROSE.md §3 & §8)
UK_SPELLING_EN_RE = re.compile(
    r"\b("
    r"colour(?:s|ed|ing)?|flavour(?:s|ed|ing)?|vapour(?:s|ed|ing)?|"
    r"defence(?:s)?|offence(?:s)?|grey(?:s|ed|ing|ish)?|centre(?:s|d)?|"
    r"stabilis\w+|catalys\w+|sulphur\w*|catalogue(?:s|d)?|"
    r"armour(?:s|ed|ing)?|mould(?:s|ed|ing|y)?|honour(?:s|ed|ing)?|"
    r"vigour|rumour(?:s|ed)?|savour(?:s|ed|ing)?"
    r")\b",
    re.IGNORECASE,
)

# Forbidden Novel-IP Blacklist (XIANXIA_GUIDE.md §5.2)
NOVEL_IP_RE = re.compile(
    r"(?<!\w)("
    r"chưởng\s+thiên\s+bình|heaven[\-\s]palm\s+vial|"
    r"hư\s+thiên\s+đỉnh|heaven[\-\s]trampling\s+cauldron|"
    r"cửu\s+khúc\s+linh\s+sâm|nine[\-\s]bend\s+spirit\s+ginseng|"
    r"định\s+linh\s+đan|hợp\s+khí\s+đan|chân\s+nguyên\s+đan|hàng\s+trần\s+đan|"
    r"tuyết\s+linh\s+thủy|hạo\s+nguyên\s+đan|thanh\s+trúc\s+phong\s+vân\s+kiếm|"
    r"phệ\s+kim\s+trùng|huyền\s+thiên\s+chi\s+bảo|thông\s+thiên\s+linh\s+bảo|"
    r"đại\s+diễn\s+quyết|thanh\s+nguyên\s+kiếm\s+quyết|luyện\s+thần\s+thuật|"
    r"thất\s+huyền\s+môn|hoàng\s+phong\s+cốc|yểm\s+nguyệt\s+tông|loạn\s+tinh\s+hải|"
    r"hàn\s+lập|han\s+li|"
    r"tạo\s+hóa\s+ngọc\s+điệp|hỗn\s+độn\s+thanh\s+liên|bồ\s+đề\s+cổ\s+thụ|"
    r"bất\s+tử\s+thần\s+dược|cửu\s+diệp\s+kiếm\s+thảo|thế\s+giới\s+thụ|"
    r"tru\s+tiên\s+kiếm\s+trận|chu\s+thiên\s+tinh\s+đấu\s+đại\s+trận|"
    r"đô\s+thiên\s+thần\s+sát\s+đại\s+trận|cửu\s+chuyển\s+kim\s+đan|"
    r"bổ\s+thiên\s+đan|tụ\s+hồn\s+phan|đả\s+thần\s+tiên|thiên\s+đạo\s+công\s+đức"
    r")(?!\w)",
    re.IGNORECASE,
)

# Banned template openers in lore (RUBRIC_CRAFT.md §3.3 & RUBRIC_PROSE.md §3)
TEMPLATE_OPENER_VI_RE = re.compile(
    r"^(?:một\s+loại\s+(?:linh\s+thảo|đan\s+dược|thảo\s+dược)|một\s+tòa\s+trận\s+pháp|"
    r"một\s+kiện\s+(?:chí\s+bảo|bảo\s+vật)|(?:linh\s+thảo|thảo\s+dược|đan\s+dược|viên\s+đan|"
    r"trận\s+pháp|bảo\s+vật|chí\s+bảo)\s+này|tương\s+truyền|được\s+(?:luyện|rèn|trồng)\s+từ|tạo\s+ra\s+từ)\b",
    re.IGNORECASE,
)
TEMPLATE_OPENER_EN_RE = re.compile(
    r"^(?:a\s+(?:rare|precious)\s+(?:herb|pill|elixir)|an\s+ancient\s+(?:formation|array)|"
    r"a\s+heavenly\s+treasure|this\s+(?:herb|pill|elixir|formation|array|treasure)|"
    r"legend\s+says|said\s+to\s+be|brewed\s+from|forged\s+from|crafted\s+from)\b",
    re.IGNORECASE,
)

# Canon spelling traps (CANON_HOOKS.md §3.1)
CANON_TRAP_RE = re.compile(
    r"(?<!\w)(?:phượng\s+minh\s+(?:tông|palace)|lãnh\s+độ|lục\s+lô)(?!\w)",
    re.IGNORECASE,
)

WORD_RE = re.compile(r"[^\W_]+", re.UNICODE)

STOPWORDS_EN = {
    "the", "and", "for", "that", "with", "from", "this", "into", "over", "under",
    "after", "before", "when", "where", "while", "whose", "which", "their", "they",
    "them", "than", "then", "still", "only", "once", "each", "every", "some", "have",
    "has", "had", "were", "was", "are", "been", "being", "will", "would", "could",
    "should", "about", "through", "between", "against", "without", "within", "along",
    "until", "since", "because", "though", "more", "most", "much", "very", "just",
    "also", "even", "back", "down", "away", "near", "upon", "onto", "your", "ours",
}
STOPWORDS_VI = {
    "của", "và", "các", "những", "một", "trong", "cho", "với", "từ", "đến",
    "tới", "trên", "dưới", "sau", "trước", "khi", "nơi", "mà", "đã", "đang",
    "sẽ", "vẫn", "còn", "chỉ", "không", "chưa", "chẳng", "hay", "hoặc", "nhưng",
    "nên", "vì", "bởi", "theo", "như", "được", "bị", "lại", "rồi", "để",
    "tại", "về", "qua", "ra", "vào", "lên", "xuống", "này", "đó", "kia",
    "ấy", "người", "kẻ", "cả", "mỗi", "từng", "cũng", "đều", "thì", "là",
}


@dataclass
class Issue:
    severity: str  # "ERROR" | "WARN"
    rule: str
    location: str
    message: str

    def format_line(self) -> str:
        return f"[{self.severity}:{self.rule}] {self.location}: {self.message}"


# --- Continent Climate & Formula G / H2 Loader ----------------------------------------------------


class ContinentClimate:
    """Bit-accurate Python mirror of `ContinentGrid` + `HerbFit.fit_value` + Formula H2."""

    def __init__(self, data_dir: Path, map_dir: Path) -> None:
        self.places: list[dict[str, Any]] = []
        self.t_range: tuple[float, float] = (-10.0, 40.0)
        self.r_range: tuple[float, float] = (0.0, 1600.0)
        self.fit_cfg: dict[str, Any] = {}
        self.settle_cfg: dict[str, Any] = {}
        self.loaded: bool = False

        cont_p = data_dir / "world_continent.json"
        wmap_p = data_dir / "world_map.json"
        herbs_p = data_dir / "items_herbs.json"
        res_p = data_dir / "map_resources.json"
        grid_p = map_dir / "continent_11_grid.bin"
        if not (cont_p.exists() and wmap_p.exists() and herbs_p.exists()):
            return

        cont = json.loads(cont_p.read_text(encoding="utf-8"))
        wmap = json.loads(wmap_p.read_text(encoding="utf-8"))
        ih = json.loads(herbs_p.read_text(encoding="utf-8"))
        if res_p.exists():
            mr = json.loads(res_p.read_text(encoding="utf-8"))
            self.settle_cfg = mr.get("settlement_output", {})

        ci = wmap.get("climate_index", {"t_c": [-10.0, 40.0], "r_mm": [0.0, 1600.0]})
        self.t_range = (float(ci["t_c"][0]), float(ci["t_c"][1]))
        self.r_range = (float(ci["r_mm"][0]), float(ci["r_mm"][1]))
        self.fit_cfg = ih.get("fit", {})

        region_means: dict[int, tuple[float, float]] = {}
        for r in cont.get("regions", []):
            if isinstance(r, dict) and "id" in r:
                region_means[int(r["id"])] = (
                    float(r.get("mean_temp_c", 15.0)),
                    float(r.get("mean_rain_mm", 800.0)),
                )

        grid_w = grid_h = 0
        temp_layer: tuple[int, bool, bytes] | None = None
        rain_layer: tuple[int, bool, bytes] | None = None
        if grid_p.exists():
            buf = grid_p.read_bytes()
            if len(buf) >= 14 and buf[:8] == b"DAOGRID1":
                grid_w, grid_h, n_layers = struct.unpack_from("<HHH", buf, 8)
                at = 14
                for _ in range(n_layers):
                    if at + 14 > len(buf):
                        break
                    tag = buf[at : at + 4].decode("ascii", errors="ignore")
                    nb, signed_b, raw_len, comp_len = struct.unpack_from("<BBII", buf, at + 4)
                    at += 14
                    if tag in ("TEMP", "RAIN") and raw_len > 0:
                        data = zlib.decompress(buf[at : at + comp_len])
                        if tag == "TEMP":
                            temp_layer = (nb, bool(signed_b), data)
                        else:
                            rain_layer = (nb, bool(signed_b), data)
                    at += comp_len

        def _grid_val(layer: tuple[int, bool, bytes], x: int, y: int) -> int:
            nb, signed, data = layer
            if x < 0 or y < 0 or x >= grid_w or y >= grid_h:
                return 0
            idx = (y * grid_w + x) * nb
            if nb == 1:
                return data[idx]
            return struct.unpack_from("<h" if signed else "<H", data, idx)[0]

        t0, t1 = self.t_range
        r0, r1 = self.r_range
        for p in cont.get("places", []):
            if not isinstance(p, dict):
                continue
            qi = p.get("qi", {})
            if not isinstance(qi, dict) or not qi:
                continue
            tile = p.get("tile", [0, 0])
            reg = int(p.get("region", 0))
            if temp_layer and rain_layer and isinstance(tile, list) and len(tile) == 2:
                tx, ty = int(tile[0]), int(tile[1])
                tc = _grid_val(temp_layer, tx, ty) / 2.0 - 50.0
                rm = float(_grid_val(rain_layer, tx, ty))
            else:
                tc, rm = region_means.get(reg, (15.0, 800.0))
            cl_t = max(0.0, min(100.0, (tc - t0) / (t1 - t0) * 100.0))
            cl_r = max(0.0, min(100.0, (rm - r0) / (r1 - r0) * 100.0))
            self.places.append(
                {
                    "id": str(p.get("id", "")),
                    "kind": str(p.get("kind", "")),
                    "region": reg,
                    "density": float(p.get("density", 1.0)),
                    "land_density": float(qi.get("land_density", p.get("density", 1.0))),
                    "livability": float(p.get("livability", 0.0)),
                    "shares": qi.get("shares", {}),
                    "variants": qi.get("variants", {}),
                    "cl_t": cl_t,
                    "cl_r": cl_r,
                }
            )
        self.loaded = bool(self.places)

    @staticmethod
    def _band(x: float, ideal: float, tol: float, fall: float) -> float:
        return max(0.0, min(1.0, 1.0 - max(0.0, abs(x - ideal) - tol) / fall))

    def fit_value(self, herb: dict[str, Any], place: dict[str, Any]) -> float:
        cfg = self.fit_cfg
        e_floor = float(cfg.get("elem_floor", 0.3))
        s_base = float(cfg.get("elem_full_share", 25.0))
        s_var = float(cfg.get("elem_full_share_variant", 15.0))
        fall = float(cfg.get("fall", 30.0))
        needs = cfg.get("density_need_by_rarity", [0, 0, 0, 1.0, 1.2, 1.5, 1.8])
        shares = place["shares"]
        variants = place["variants"]
        els = herb.get("elements") or [herb.get("element", "")]
        f_e = -1.0
        for el in els:
            is_b = el in shares
            sh = float(shares[el]) if is_b else float(variants.get(el, 0.0))
            f_e = max(f_e, e_floor + (1.0 - e_floor) * min(1.0, sh / (s_base if is_b else s_var)))
        if f_e < 0.0:
            f_e = e_floor
        f_t = self._band(place["cl_t"], float(herb["temp_ideal"]), float(herb["temp_tol"]), fall)
        f_r = self._band(place["cl_r"], float(herb["rain_ideal"]), float(herb["rain_tol"]), fall)
        rarity = int(herb.get("rarity", 1))
        need = float(needs[max(0, min(rarity, len(needs) - 1))])
        f_d = 1.0 if need <= 0.0 else (min(1.0, place["density"] / need) ** 2)
        return f_e * f_t * f_r * f_d

    def count_good_regions(self, herb: dict[str, Any], threshold: float = 0.60) -> tuple[int, int, list[int]]:
        regs: set[int] = set()
        n_places = 0
        for p in self.places:
            if self.fit_value(herb, p) >= threshold:
                n_places += 1
                regs.add(p["region"])
        return len(regs), n_places, sorted(regs)

    def settlement_herb_output(self, herbs: list[dict[str, Any]]) -> float:
        """Estimates total continent settlement herb output (Formula H2, `omega=0.5`, `fit >= 0.60`)."""
        so = self.settle_cfg
        w_size = so.get("w_size", {})
        h_s = float(so.get("h_s", 44.0))
        liv_def = float(so.get("livability_default", 1.0))
        total = 0.0
        for p in self.places:
            ws = float(w_size.get(p["kind"], 0.0))
            if ws <= 0.0:
                continue
            liv = p["livability"] if p["livability"] > 0.0 else liv_def
            pop = round(ws * liv, 3)
            wsum = 0.0
            for h in herbs:
                f = self.fit_value(h, p)
                if f >= 0.60:
                    omega = 0.5 ** (int(h.get("rarity", 1)) - 1)
                    wsum += f * omega
            total += math.floor(h_s * pop * p["land_density"] * wsum + 0.5)
        return total


# --- Live Registry Reference Loader ---------------------------------------------------------------


class LiveCraftRef:
    """Loads existing live IDs across all 11 registries, base records, and glossary exemptions."""

    def __init__(self, data_dir: Path = DEFAULT_DATA_DIR, map_dir: Path = DEFAULT_MAP_DIR) -> None:
        self.data_dir = data_dir
        self.map_dir = map_dir
        self.climate = ContinentClimate(data_dir, map_dir)

        self.existing_herbs: dict[str, dict[str, Any]] = {}
        self.existing_recipes: dict[str, dict[str, Any]] = {}
        self.existing_formations: dict[str, dict[str, Any]] = {}
        self.existing_treasures: dict[str, dict[str, Any]] = {}
        self.existing_domain_ids: dict[str, set[str]] = {d: set() for d in VALID_DOMAINS}
        self.foreign_registry_ids: dict[str, set[str]] = {}
        self.existing_overlay_names: dict[str, dict[str, tuple[str, str]]] = {d: {} for d in VALID_DOMAINS}

        ih = self._load("items_herbs.json")
        for h in ih.get("herbs", []):
            if isinstance(h, dict) and h.get("id"):
                hid = str(h["id"])
                self.existing_herbs[hid] = h
                self.existing_domain_ids["items_herbs"].add(hid)

        ir = self._load("items_recipes.json")
        for r in ir.get("recipes", []):
            if isinstance(r, dict) and r.get("id"):
                rid = str(r["id"])
                self.existing_recipes[rid] = r
                self.existing_domain_ids["items_recipes"].add(rid)

        cf = self._load("crafting_formations.json")
        for f in cf.get("formations", []):
            if isinstance(f, dict) and f.get("id"):
                fid = str(f["id"])
                self.existing_formations[fid] = f
                self.existing_domain_ids["crafting_formations"].add(fid)

        it = self._load("items_treasures.json")
        for t in it.get("treasures", []):
            if isinstance(t, dict) and t.get("id"):
                tid = str(t["id"])
                self.existing_treasures[tid] = t
                self.existing_domain_ids["items_treasures"].add(tid)

        # Load existing overlay names for title-echo checks on existing_polish
        for dom in VALID_DOMAINS:
            vi_ov = self._load(f"l10n/vi/{dom}.json").get("records", {})
            en_ov = self._load(f"l10n/en/{dom}.json").get("records", {})
            for eid in self.existing_domain_ids[dom]:
                n_vi = str(vi_ov.get(eid, {}).get("name", ""))
                n_en = str(en_ov.get(eid, {}).get("name", ""))
                self.existing_overlay_names[dom][eid] = (n_vi, n_en)

        # Load all 7 foreign registries for zero-collision checking (11 total registries)
        self.foreign_registry_ids["crafting_diagrams"] = self._extract_ids(self._load("crafting_diagrams.json"), "diagrams")
        self.foreign_registry_ids["crafting_talismans"] = self._extract_ids(self._load("crafting_talismans.json"), "talismans")
        self.foreign_registry_ids["items_named"] = self._extract_ids(self._load("items_named.json"), "named")
        self.foreign_registry_ids["items_cong_phap"] = self._extract_ids(self._load("items_cong_phap.json"), "templates")
        cl = self._load("combat_library.json").get("arts", {})
        self.foreign_registry_ids["combat_library"] = {str(k) for k in cl.keys()} if isinstance(cl, dict) else set()
        self.foreign_registry_ids["items_materials"] = self._extract_ids(self._load("items_materials.json"), "materials")
        ia = self._load("items_artifacts.json")
        art_ids: set[str] = set()
        for k in ("kinds", "affixes", "base_items", "artifacts"):
            art_ids |= self._extract_ids(ia, k)
        self.foreign_registry_ids["items_artifacts"] = art_ids

        # pill_band_edges
        rarity_doc = self._load("items_rarity.json")
        self.pill_band_edges: list[int] = [int(x) for x in rarity_doc.get("pill_band_edges", [20, 150, 1500, 8000, 60000])]

        # Glossary exemptions
        g = self._load("glossary.json")
        self.exemptions: dict[str, list[str]] = (
            g.get("exemptions", {}) if isinstance(g, dict) and isinstance(g.get("exemptions"), dict) else {}
        )

    def _load(self, rel_path: str) -> dict[str, Any]:
        p = self.data_dir / rel_path
        if not p.exists():
            return {}
        return json.loads(p.read_text(encoding="utf-8"))

    @staticmethod
    def _extract_ids(doc: dict[str, Any], key: str) -> set[str]:
        val = doc.get(key)
        if isinstance(val, list):
            return {str(x["id"]) for x in val if isinstance(x, dict) and x.get("id")}
        if isinstance(val, dict):
            return {str(k) for k in val.keys()}
        return set()

    def all_occupied_ids(self) -> dict[str, str]:
        """Returns {id: registry_name} across all 11 live registries (excluding locked Act X IDs if already merged)."""
        out: dict[str, str] = {}
        for dom in VALID_DOMAINS:
            locked = set(LOCKED_NEW_ROSTER[dom].keys())
            for eid in self.existing_domain_ids[dom]:
                if eid not in locked:
                    out[eid] = dom
        for reg, ids in self.foreign_registry_ids.items():
            for eid in ids:
                out.setdefault(eid, reg)
        return out

    def baseline_existing_ids(self, domain: str) -> set[str]:
        """Returns the pre-Act-X existing IDs for a domain (safe even after Wave 3 merge)."""
        locked = set(LOCKED_NEW_ROSTER[domain].keys())
        return {eid for eid in self.existing_domain_ids[domain] if eid not in locked}


# --- Text & Similarity Helpers --------------------------------------------------------------------


def _words(text: str) -> list[str]:
    return [w.lower() for w in WORD_RE.findall(unicodedata.normalize("NFC", text))]


def _three_word_opener(text: str) -> str:
    ws = _words(text)
    return " ".join(ws[:3]) if len(ws) >= 3 else ""


def _content_tokens(text: str, lang: str) -> set[str]:
    stops = STOPWORDS_VI if lang == "vi" else STOPWORDS_EN
    return {w for w in _words(text) if len(w) >= 2 and w not in stops}


def _jaccard(a: set[str], b: set[str]) -> float:
    if not a or not b:
        return 0.0
    inter = len(a & b)
    return 0.0 if inter == 0 else inter / float(len(a | b))


def _is_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


# --- Prose & Glossary Checker ---------------------------------------------------------------------


def _check_text_common(
    text: str,
    lang: str,
    field: str,  # "name" | "desc" | "lore"
    loc: str,
    exemptions: dict[str, list[str]],
    issues: list[Issue],
    *,
    entry_id: str = "",
    own_name: str = "",
) -> None:
    if text != text.strip():
        issues.append(Issue("ERROR", "WHITESPACE_TRIM", loc, "Leading or trailing whitespace forbidden."))
    if CONTROL_WS_RE.search(text):
        issues.append(Issue("ERROR", "CONTROL_CHAR", loc, "Newline or tab character forbidden."))
    if unicodedata.normalize("NFC", text) != text:
        issues.append(Issue("ERROR", "NON_NFC", loc, "Text is not UTF-8 NFC normalized."))

    length = len(text)
    if field == "desc":
        mx = MAX_DESC_VI if lang == "vi" else MAX_DESC_EN
        if length < MIN_DESC_LEN or length > mx:
            issues.append(Issue("ERROR", "DESC_LENGTH", loc, f"desc length {length} outside [{MIN_DESC_LEN}, {mx}]."))
    elif field == "lore":
        mn = MIN_LORE_VI if lang == "vi" else MIN_LORE_EN
        mx = MAX_LORE_VI if lang == "vi" else MAX_LORE_EN
        if length < mn or length > mx:
            issues.append(Issue("ERROR", "LORE_LENGTH", loc, f"lore length {length} outside [{mn}, {mx}]."))
    elif field == "name":
        if length < 2 or length > 60:
            issues.append(Issue("ERROR", "NAME_LENGTH", loc, f"name length {length} outside [2, 60]."))

    m_hz = HANZI_RE.search(text)
    if m_hz:
        issues.append(Issue("ERROR", "HANZI", loc, f"CJK/Hanzi character {m_hz.group(0)!r} forbidden."))
    m_pf = PRINTF_RE.search(text)
    if m_pf:
        issues.append(Issue("ERROR", "PRINTF", loc, f"Printf specifier {m_pf.group(0)!r} forbidden."))
    if EXCLAMATION_RE.search(text):
        issues.append(Issue("ERROR", "EXCLAMATION", loc, "Exclamation mark '!' forbidden."))
    m_tk = TOKEN_BRACE_RE.search(text)
    if m_tk:
        issues.append(Issue("ERROR", "TOKEN_PLACEHOLDER", loc, f"Brace token {m_tk.group(0)!r} forbidden."))
    m_bb = BBCODE_MD_RE.search(text)
    if m_bb:
        issues.append(Issue("ERROR", "MARKUP", loc, f"BBCode/Markdown {m_bb.group(0)!r} forbidden."))

    # Glossary C1-C10 with check_c6_c8=True
    for gv in lint_glossary.check_text_rules(text, loc, exemptions, key=loc, check_c6_c8=True):
        issues.append(Issue("ERROR", f"GLOSSARY_{gv.rule}", loc, f"{gv.message} ({gv.snippet!r})"))

    # Canon spelling traps & novel-IP blacklist
    m_ct = CANON_TRAP_RE.search(text)
    if m_ct:
        issues.append(Issue("ERROR", "CANON_SPELLING", loc, f"Forbidden canon misspelling {m_ct.group(0)!r}."))
    m_ip = NOVEL_IP_RE.search(text)
    if m_ip:
        issues.append(Issue("ERROR", "NOVEL_IP", loc, f"Forbidden novel-IP name {m_ip.group(0)!r}."))

    if lang == "vi":
        c1_clean = LUYEN_KHI_PHONG_RE.sub(" ", text)
        m_c1 = ARTIFACT_LUYEN_KHI_VI_RE.search(c1_clean)
        if m_c1:
            issues.append(Issue("ERROR", "GLOSSARY_C1", loc, f"Artifact-refining 'luyện khí' phrase {m_c1.group(0)!r} forbidden (use Luyện Bảo / Khí Đạo)."))
        m_sil = SILVER_CURRENCY_VI_RE.search(text)
        if m_sil:
            issues.append(Issue("ERROR", "CURRENCY_SILVER", loc, f"Silver/gold currency {m_sil.group(0)!r} forbidden (use linh thạch)."))
        m_mod = MODERNISM_VI_RE.search(text)
        if m_mod:
            issues.append(Issue("ERROR", "MODERNISM_VI", loc, f"Banned VI modernism {m_mod.group(0).strip()!r}."))
        m_rpg = RPG_CALQUE_VI_RE.search(text)
        if m_rpg:
            issues.append(Issue("ERROR", "RPG_CALQUE_VI", loc, f"Banned VI RPG calque {m_rpg.group(0)!r}."))
        m_hyp = HYPE_VI_RE.search(text)
        if m_hyp:
            issues.append(Issue("ERROR", "HYPE_VI", loc, f"Banned VI hype adjective {m_hyp.group(0)!r}."))
        m_sim = SIMILE_VI_RE.search(text)
        if m_sim:
            issues.append(Issue("ERROR", "SIMILE_VI", loc, f"Banned VI simile crutch {m_sim.group(0)!r}."))
        m_cli = CLICHE_VI_RE.search(text)
        if m_cli:
            issues.append(Issue("ERROR", "CLICHE_VI", loc, f"Banned VI cliché {m_cli.group(0)!r}."))
        m_bud = BUDDHIST_VI_RE.search(text)
        if m_bud:
            issues.append(Issue("ERROR", "BUDDHIST_CREEP", loc, f"Banned Buddhist term {m_bud.group(0)!r} on Daoist craft."))
        if field == "lore":
            if JADE_SLIP_VI_RE.search(text):
                issues.append(Issue("ERROR", "CLICHE_JADE_SLIP", loc, "Banned 'ngọc giản' cliché in lore."))
            if LORE_RPG_VI_RE.search(text):
                issues.append(Issue("ERROR", "RPG_CALQUE_VI", loc, "RPG UI term forbidden in lore."))
            if STAT_PCT_RE.search(text) or STAT_VI_PCT_RE.search(text) or RAW_STAT_KEY_RE.search(text):
                issues.append(Issue("ERROR", "STAT_PARROT", loc, "Mechanical stat/percentage parroting forbidden in lore."))
            if TEMPLATE_OPENER_VI_RE.search(text):
                issues.append(Issue("ERROR", "TEMPLATE_OPENER", loc, "Banned VI template opener in lore."))
            if own_name and len(own_name) >= 4 and own_name.lower() in text.lower():
                issues.append(Issue("ERROR", "TITLE_ECHO", loc, f"lore_vi echoes entry name {own_name!r}."))
    else:
        if DAO_ORIGIN_RE.search(text):
            issues.append(Issue("ERROR", "GLOSSARY_C4", loc, "Forbidden 'Dao Origin' (use 'Dao Source')."))
        if GOLDEN_CORE_EN_RE.search(text):
            issues.append(Issue("ERROR", "GLOSSARY_C2", loc, "Forbidden 'golden core' (use 'Core Formation')."))
        m_hv = BARE_HV_REALM_EN_RE.search(text)
        if m_hv:
            issues.append(Issue("ERROR", "BARE_HV_REALM_EN", loc, f"Bare Hán-Việt realm {m_hv.group(0)!r} forbidden in EN."))
        m_sil = SILVER_CURRENCY_EN_RE.search(text)
        if m_sil:
            issues.append(Issue("ERROR", "CURRENCY_SILVER", loc, f"Silver/gold currency {m_sil.group(0)!r} forbidden (use spirit stones)."))
        m_mod = MODERNISM_EN_RE.search(text)
        if m_mod:
            issues.append(Issue("ERROR", "MODERNISM_EN", loc, f"Banned EN modernism {m_mod.group(0)!r}."))
        m_rpg = RPG_CALQUE_EN_RE.search(text)
        if m_rpg:
            issues.append(Issue("ERROR", "RPG_CALQUE_EN", loc, f"Banned EN RPG calque {m_rpg.group(0)!r}."))
        m_hyp = HYPE_EN_RE.search(text)
        if m_hyp:
            issues.append(Issue("ERROR", "HYPE_EN", loc, f"Banned EN hype adjective {m_hyp.group(0)!r}."))
        m_sim = SIMILE_EN_RE.search(text)
        if m_sim:
            issues.append(Issue("ERROR", "SIMILE_EN", loc, f"Banned EN simile crutch {m_sim.group(0)!r}."))
        m_cli = CLICHE_EN_RE.search(text)
        if m_cli:
            issues.append(Issue("ERROR", "CLICHE_EN", loc, f"Banned EN cliché {m_cli.group(0)!r}."))
        m_bud = BUDDHIST_EN_RE.search(text)
        if m_bud:
            issues.append(Issue("ERROR", "BUDDHIST_CREEP", loc, f"Banned Buddhist term {m_bud.group(0)!r} on Daoist craft."))
        m_uk = UK_SPELLING_EN_RE.search(text)
        if m_uk:
            issues.append(Issue("ERROR", "UK_SPELLING", loc, f"UK English spelling {m_uk.group(0)!r} forbidden (use US English)."))
        if field == "lore":
            if JADE_SLIP_EN_RE.search(text):
                issues.append(Issue("ERROR", "CLICHE_JADE_SLIP", loc, "Banned 'jade slip' cliché in lore."))
            if STAT_PCT_RE.search(text) or RAW_STAT_KEY_RE.search(text):
                issues.append(Issue("ERROR", "STAT_PARROT", loc, "Mechanical stat/percentage parroting forbidden in lore."))
            if TEMPLATE_OPENER_EN_RE.search(text):
                issues.append(Issue("ERROR", "TEMPLATE_OPENER", loc, "Banned EN template opener in lore."))
            if own_name and len(own_name) >= 4 and own_name.lower() in text.lower():
                issues.append(Issue("ERROR", "TITLE_ECHO", loc, f"lore_en echoes entry name {own_name!r}."))


# --- Domain Mechanics Validators ------------------------------------------------------------------


def _validate_herb_data(
    eid: str,
    data: dict[str, Any],
    eloc: str,
    ref: LiveCraftRef,
    issues: list[Issue],
) -> dict[str, Any] | None:
    req = {"element", "elements", "mature_years", "base_value", "seed_price", "rarity", "temp_ideal", "temp_tol", "rain_ideal", "rain_tol"}
    missing = sorted(req - set(data.keys()))
    extra = sorted(set(data.keys()) - req)
    if missing:
        issues.append(Issue("ERROR", "HERB_KEYS_MISSING", eloc, f"Missing herb data keys: {missing}"))
        return None
    if extra:
        issues.append(Issue("ERROR", "HERB_KEYS_EXTRA", eloc, f"Extra herb data keys: {extra}"))

    el = data["element"]
    els = data["elements"]
    if not isinstance(el, str) or el not in ALL_ELEMENTS:
        issues.append(Issue("ERROR", "HERB_ELEMENT", eloc, f"Invalid primary element {el!r} (valid: {sorted(ALL_ELEMENTS)})."))
        return None
    if not isinstance(els, list) or len(els) < 2 or len(els) != len(set(els)):
        issues.append(Issue("ERROR", "HERB_ELEMENTS", eloc, f"New herb MUST have >= 2 unique elements (preserves 5 basic herbs), got {els!r}."))
        return None
    for x in els:
        if not isinstance(x, str) or x not in ALL_ELEMENTS:
            issues.append(Issue("ERROR", "HERB_ELEMENT", eloc, f"Invalid element {x!r} in elements[]."))
            return None
    if els[0] != el:
        issues.append(Issue("ERROR", "HERB_PRIMARY_ORDER", eloc, f"elements[0] ({els[0]!r}) must equal primary element ({el!r})."))
    if not any(x in BASE_ELEMENTS for x in els):
        issues.append(Issue("ERROR", "HERB_NO_BASE_ELEMENT", eloc, f"Variant herb {eid!r} MUST pair at least one base element in elements[] ({els!r})."))

    rarity = data["rarity"]
    my = data["mature_years"]
    bv = data["base_value"]
    sp = data["seed_price"]
    ti, tt = data["temp_ideal"], data["temp_tol"]
    ri, rt = data["rain_ideal"], data["rain_tol"]
    if not all(_is_int(v) for v in (rarity, my, bv, sp, ti, tt, ri, rt)):
        issues.append(Issue("ERROR", "HERB_TYPES", eloc, "rarity, mature_years, base_value, seed_price, climate fields must be integers."))
        return None
    if rarity == 1:
        issues.append(Issue("ERROR", "HERB_R1_FORBIDDEN", eloc, "0 new R1 herbs permitted (protects Formula H2 settlement herb cap)."))
    elif rarity not in HERB_RARITY_BOUNDS:
        issues.append(Issue("ERROR", "HERB_RARITY", eloc, f"Invalid rarity {rarity}; expected 2..6."))
    else:
        mn_y, mx_y, mn_v, mx_v, mn_s, mx_s, max_ypy = HERB_RARITY_BOUNDS[rarity]
        if not (mn_y <= my <= mx_y):
            issues.append(Issue("ERROR", "HERB_MATURE_YEARS", eloc, f"R{rarity} mature_years {my} outside [{mn_y}, {mx_y}]."))
        if not (mn_v <= bv <= mx_v):
            issues.append(Issue("ERROR", "HERB_BASE_VALUE", eloc, f"R{rarity} base_value {bv} outside [{mn_v}, {mx_v}]."))
        if not (mn_s <= sp <= mx_s):
            issues.append(Issue("ERROR", "HERB_SEED_PRICE", eloc, f"R{rarity} seed_price {sp} outside [{mn_s}, {mx_s}]."))
        if sp >= bv:
            issues.append(Issue("ERROR", "HERB_SEED_GE_BASE", eloc, f"R{rarity} seed_price ({sp}) must be < base_value ({bv})."))
        ypy = (bv - sp) / float(max(my, 1))
        if ypy > max_ypy + 1e-9:
            issues.append(Issue("ERROR", "HERB_HYPER_FAUCET", eloc, f"R{rarity} yield/year {ypy:.2f} > cap {max_ypy:.2f}."))

    if not (5 <= ti <= 95 and 5 <= ri <= 95):
        issues.append(Issue("ERROR", "HERB_CLIMATE_IDEAL", eloc, f"Climate ideals (T={ti}, R={ri}) must be in [5, 95]."))
    if not (15 <= tt <= 25 and 15 <= rt <= 25):
        issues.append(Issue("ERROR", "HERB_CLIMATE_TOL", eloc, f"Climate tolerances (T_tol={tt}, R_tol={rt}) must be in [15, 25]."))
    if rarity == 2 and (tt > 20 or rt > 20):
        issues.append(Issue("ERROR", "HERB_R2_NARROW", eloc, f"R2 herbs must keep narrow tolerances <= 20 (got T_tol={tt}, R_tol={rt})."))

    hrec = {"id": eid, **data}
    if ref.climate.loaded:
        n_regs, n_places, _ = ref.climate.count_good_regions(hrec, 0.60)
        if n_regs < 3:
            issues.append(
                Issue("ERROR", "FORMULA_G_FIT", eloc, f"Herb achieves fit >= 0.60 in only {n_regs} continent regions ({n_places} places); >= 3 required.")
            )
    return hrec


def _validate_recipe_data(
    eid: str,
    data: dict[str, Any],
    eloc: str,
    herb_catalog: dict[str, tuple[tuple[str, ...], int]],
    issues: list[Issue],
) -> tuple[dict[str, Any] | None, set[str]]:
    used_usuals: set[str] = set()
    req = {"ingredients", "difficulty", "min_level", "yield", "xp", "toxicity", "price", "effect"}
    missing = sorted(req - set(data.keys()))
    extra = sorted(set(data.keys()) - req)
    if missing:
        issues.append(Issue("ERROR", "RECIPE_KEYS_MISSING", eloc, f"Missing recipe data keys: {missing}"))
        return None, used_usuals
    if extra:
        issues.append(Issue("ERROR", "RECIPE_KEYS_EXTRA", eloc, f"Extra recipe data keys: {extra}"))

    ings = data["ingredients"]
    if not isinstance(ings, list) or len(ings) == 0:
        issues.append(Issue("ERROR", "RECIPE_INGREDIENTS", eloc, "ingredients must be a non-empty array."))
        return None, used_usuals

    v_in = 0.0
    for i_idx, ing in enumerate(ings):
        iloc = f"{eloc}.ingredients[{i_idx}]"
        if not isinstance(ing, dict):
            issues.append(Issue("ERROR", "INGREDIENT_TYPE", iloc, "Ingredient must be an object."))
            continue
        if "herb" in ing:
            issues.append(Issue("ERROR", "BREAKTHROUGH_ING_FORBIDDEN", iloc, "Strict main-herb ingredients are reserved for the 4 locked breakthrough pills."))
            continue
        if set(ing.keys()) != {"element", "value", "usual"}:
            issues.append(Issue("ERROR", "INGREDIENT_KEYS", iloc, f"Expected exact keys ['element','usual','value'], got {sorted(ing.keys())}."))
            continue
        iel = ing["element"]
        ival = ing["value"]
        iusual = ing["usual"]
        if not isinstance(iel, str) or iel not in ALL_ELEMENTS:
            issues.append(Issue("ERROR", "INGREDIENT_ELEMENT", iloc, f"Invalid ingredient element {iel!r}."))
            continue
        if not _is_num(ival) or float(ival) <= 0:
            issues.append(Issue("ERROR", "INGREDIENT_VALUE", iloc, f"Ingredient value must be > 0, got {ival!r}."))
            continue
        if not isinstance(iusual, str) or iusual not in herb_catalog:
            issues.append(Issue("ERROR", "INGREDIENT_USUAL_UNKNOWN", iloc, f"usual herb {iusual!r} does not exist in 28-herb catalogue."))
            continue
        h_els, h_bv = herb_catalog[iusual]
        if iel not in h_els:
            issues.append(Issue("ERROR", "INGREDIENT_USUAL_ELEMENT", iloc, f"usual herb {iusual!r} (elements={list(h_els)}) does not list element {iel!r}."))
        if float(ival) < float(h_bv):
            issues.append(Issue("ERROR", "INGREDIENT_VALUE_LT_BASE", iloc, f"Ingredient value {ival} < base_value({iusual})={h_bv}."))
        used_usuals.add(iusual)
        v_in += float(ival)

    diff = data["difficulty"]
    mlv = data["min_level"]
    yld = data["yield"]
    xp = data["xp"]
    tox = data["toxicity"]
    price = data["price"]
    if not all(_is_int(v) for v in (diff, mlv, yld, xp, tox, price)):
        issues.append(Issue("ERROR", "RECIPE_NUM_TYPES", eloc, "difficulty, min_level, yield, xp, toxicity, price must be integers."))
        return None, used_usuals
    if not (35 <= diff <= 90):
        issues.append(Issue("ERROR", "RECIPE_DIFFICULTY", eloc, f"difficulty {diff} outside [35, 90]."))
    if not (1 <= mlv <= 9):
        issues.append(Issue("ERROR", "RECIPE_MIN_LEVEL", eloc, f"min_level {mlv} outside [1, 9]."))
    if not (1 <= yld <= 3):
        issues.append(Issue("ERROR", "RECIPE_YIELD", eloc, f"yield {yld} outside [1, 3]."))
    if xp <= 0 or price <= 0 or tox < 0:
        issues.append(Issue("ERROR", "RECIPE_BOUNDS", eloc, f"Invalid xp={xp}, price={price}, toxicity={tox}."))

    # Formula J craft margin check (with Alchemy F2 fuel = ceil(0.05 * price))
    if v_in > 0 and price > 0 and yld > 0:
        fuel = math.ceil(0.05 * price)
        cost = 1.10 * v_in + fuel
        rev = 0.60 * price * yld
        margin = rev / cost
        profit = rev - cost
        if margin < 1.15 - 1e-9 or margin > 2.20 + 1e-9:
            issues.append(Issue("ERROR", "FORMULA_J_MARGIN", eloc, f"Formula J margin {margin:.3f} outside [1.15, 2.20] (V_in={v_in}, fuel={fuel}, price={price}, yield={yld})."))
        elif margin < 1.20 - 1e-9 or margin > 2.00 + 1e-9:
            issues.append(Issue("WARN", "FORMULA_J_TARGET", eloc, f"Formula J margin {margin:.3f} outside preferred [1.20, 2.00]."))
        if margin > 2.50 and profit >= 600:
            issues.append(Issue("ERROR", "FORMULA_J_EXPLOIT", eloc, f"Triggers Formula J exploit warning (margin={margin:.2f}, profit={profit:.0f})."))
        if price * yld < 1.25 * v_in:
            issues.append(Issue("ERROR", "RECIPE_NEGATIVE_SPREAD", eloc, f"price*yield ({price*yld}) < 1.25*V_in ({1.25*v_in:.1f})."))

    fx = data["effect"]
    if not isinstance(fx, dict) or not isinstance(fx.get("type"), str):
        issues.append(Issue("ERROR", "PILL_EFFECT_TYPE", eloc, "effect must be an object with string 'type'."))
        return None, used_usuals
    etype = fx["type"]
    if etype == "breakthrough":
        issues.append(Issue("ERROR", "BREAKTHROUGH_FORBIDDEN", eloc, "0 new breakthrough recipes permitted (preserves 4 locked breakthrough main herbs)."))
    elif etype not in VALID_PILL_EFFECT_TYPES:
        issues.append(Issue("ERROR", "PILL_EFFECT_UNKNOWN", eloc, f"Unknown pill effect.type {etype!r}; allowed: {list(VALID_PILL_EFFECT_TYPES)}."))
    elif etype == "tu_vi":
        if not _is_num(fx.get("value")) or float(fx["value"]) <= 0:
            issues.append(Issue("ERROR", "PILL_TUVI_VALUE", eloc, "tu_vi effect requires positive value."))
        if fx.get("realm_scale") not in CANONICAL_REALMS:
            issues.append(Issue("ERROR", "PILL_REALM_SCALE", eloc, f"Invalid realm_scale {fx.get('realm_scale')!r}."))
        if tox < 5:
            issues.append(Issue("ERROR", "PILL_TUVI_TOX", eloc, f"tu_vi pill must have toxicity >= 5 (got {tox})."))
    elif etype == "dan_doc":
        if not _is_num(fx.get("value")) or float(fx["value"]) >= 0:
            issues.append(Issue("ERROR", "PILL_DANDOC_VALUE", eloc, "dan_doc cleanse requires negative value."))
        if tox != 0:
            issues.append(Issue("ERROR", "PILL_DANDOC_TOX", eloc, f"dan_doc cleanse pill must have toxicity == 0 (got {tox})."))
    elif etype == "tam_ma":
        if not _is_num(fx.get("value")) or float(fx["value"]) >= 0:
            issues.append(Issue("ERROR", "PILL_TAMMA_VALUE", eloc, "tam_ma cleanse requires negative value."))
        if tox > 6:
            issues.append(Issue("ERROR", "PILL_TAMMA_TOX", eloc, f"tam_ma pill toxicity {tox} > 6."))
    elif etype == "dual_cleanse":
        if not _is_num(fx.get("dan_doc")) or float(fx["dan_doc"]) >= 0 or not _is_num(fx.get("tam_ma")) or float(fx["tam_ma"]) >= 0:
            issues.append(Issue("ERROR", "PILL_DUAL_CLEANSE", eloc, "dual_cleanse requires negative dan_doc and negative tam_ma."))
        if tox != 0:
            issues.append(Issue("ERROR", "PILL_DUAL_CLEANSE_TOX", eloc, f"dual_cleanse pill must have toxicity == 0 (got {tox})."))
    elif etype == "heal_pct":
        if not _is_num(fx.get("value")) or not (1 <= float(fx["value"]) <= 100):
            issues.append(Issue("ERROR", "PILL_HEAL_VALUE", eloc, "heal_pct value must be in 1..100."))
        if tox > 6:
            issues.append(Issue("ERROR", "PILL_HEAL_TOX", eloc, f"heal_pct toxicity {tox} > 6."))
    elif etype == "stat":
        sk = fx.get("stat")
        if sk not in THIEN_PHU_KEYS:
            issues.append(Issue("ERROR", "PILL_STAT_KEY", eloc, f"Invalid thien_phu stat {sk!r} (valid: {list(THIEN_PHU_KEYS)}; NEVER 'than_thuc'!)."))
        if not _is_num(fx.get("value")) or not (1 <= float(fx["value"]) <= 5):
            issues.append(Issue("ERROR", "PILL_STAT_VALUE", eloc, f"Permanent stat value {fx.get('value')!r} outside [1, 5]."))
        if not _is_int(fx.get("max_uses")) or not (1 <= int(fx["max_uses"]) <= 3):
            issues.append(Issue("ERROR", "PILL_MAX_USES", eloc, f"Permanent stat pill requires max_uses in 1..3 (got {fx.get('max_uses')!r})."))
    elif etype == "element_purity":
        if fx.get("element") not in BASE_ELEMENTS:
            issues.append(Issue("ERROR", "PILL_ELEM_PURITY_EL", eloc, f"element_purity requires base element in {list(BASE_ELEMENTS)}."))
        if not _is_num(fx.get("value")) or not (1 <= float(fx["value"]) <= 10):
            issues.append(Issue("ERROR", "PILL_ELEM_PURITY_VAL", eloc, "element_purity value must be in 1..10."))
        if not _is_int(fx.get("max_uses")) or not (1 <= int(fx["max_uses"]) <= 3):
            issues.append(Issue("ERROR", "PILL_MAX_USES", eloc, "element_purity requires max_uses in 1..3."))
    elif etype == "purity":
        if not _is_num(fx.get("value")) or not (1 <= float(fx["value"]) <= 10):
            issues.append(Issue("ERROR", "PILL_PURITY_VAL", eloc, "purity value must be in 1..10."))
        if not _is_int(fx.get("max_uses")) or not (1 <= int(fx["max_uses"]) <= 3):
            issues.append(Issue("ERROR", "PILL_MAX_USES", eloc, "purity requires max_uses in 1..3."))
    elif etype == "lifespan":
        if not _is_num(fx.get("value")) or not (5 <= float(fx["value"]) <= 40):
            issues.append(Issue("ERROR", "PILL_LIFESPAN_VAL", eloc, "lifespan value must be in 5..40."))
        if not _is_int(fx.get("max_uses")) or not (1 <= int(fx["max_uses"]) <= 2):
            issues.append(Issue("ERROR", "PILL_MAX_USES", eloc, "lifespan pill requires max_uses in 1..2."))

    return {"id": eid, **data}, used_usuals


def _validate_formation_data(
    eid: str,
    name_vi: str,
    name_en: str,
    data: dict[str, Any],
    eloc: str,
    seen_stats: dict[str, str],
    issues: list[Issue],
) -> None:
    if not name_vi.endswith("Trận"):
        issues.append(Issue("ERROR", "FORMATION_SUFFIX_VI", eloc, f"Formation name_vi {name_vi!r} must end with 'Trận'."))
    if not name_en.endswith("Array"):
        issues.append(Issue("ERROR", "FORMATION_SUFFIX_EN", eloc, f"Formation name_en {name_en!r} must end with 'Array'."))

    req = {"stat", "per_level", "applies", "max_level", "cost_lt", "cost_growth", "materials_per_level", "material_rarity", "upkeep_lt_per_level"}
    missing = sorted(req - set(data.keys()))
    extra = sorted(set(data.keys()) - req)
    if missing:
        issues.append(Issue("ERROR", "FORMATION_KEYS_MISSING", eloc, f"Missing formation data keys: {missing}"))
        return
    if extra:
        issues.append(Issue("ERROR", "FORMATION_KEYS_EXTRA", eloc, f"Extra formation data keys: {extra}"))

    stat = data["stat"]
    if not isinstance(stat, str) or stat not in VALID_FORMATION_STATS:
        issues.append(Issue("ERROR", "FORMATION_STAT_INVALID", eloc, f"Invalid or dead StatSheet key {stat!r}; allowed: {sorted(VALID_FORMATION_STATS)}."))
        return
    if stat in seen_stats:
        issues.append(Issue("ERROR", "FORMATION_STAT_DUP", eloc, f"Duplicate formation stat {stat!r} (already owned by {seen_stats[stat]})."))
    else:
        seen_stats[stat] = eid

    req_applies, mn_pl, mx_pl = VALID_FORMATION_STATS[stat]
    pl = data["per_level"]
    applies = data["applies"]
    if not _is_num(pl) or not (mn_pl - 1e-9 <= float(pl) <= mx_pl + 1e-9):
        issues.append(Issue("ERROR", "FORMATION_PER_LEVEL", eloc, f"{stat} per_level {pl!r} outside [{mn_pl}, {mx_pl}] (check sign polarity!)."))
    if applies != req_applies:
        issues.append(Issue("ERROR", "FORMATION_APPLIES", eloc, f"{stat} must use applies={req_applies!r}, got {applies!r}."))

    mlv = data["max_level"]
    clt = data["cost_lt"]
    cg = data["cost_growth"]
    mpl = data["materials_per_level"]
    mr = data["material_rarity"]
    up = data["upkeep_lt_per_level"]
    if mlv != 5:
        issues.append(Issue("ERROR", "FORMATION_MAX_LEVEL", eloc, f"max_level must be 5 (got {mlv!r})."))
    if not _is_int(clt) or not (80 <= clt <= 320):
        issues.append(Issue("ERROR", "FORMATION_COST", eloc, f"cost_lt {clt!r} outside [80, 320]."))
    if not _is_num(cg) or not (2.2 <= float(cg) <= 2.8):
        issues.append(Issue("ERROR", "FORMATION_GROWTH", eloc, f"cost_growth {cg!r} outside [2.2, 2.8]."))
    if not _is_int(mpl) or mpl not in (1, 2):
        issues.append(Issue("ERROR", "FORMATION_MAT_QTY", eloc, f"materials_per_level {mpl!r} must be 1 or 2."))
    if not _is_int(mr) or not (1 <= mr <= 3):
        issues.append(Issue("ERROR", "FORMATION_MAT_RARITY", eloc, f"material_rarity {mr!r} outside [1, 3]."))
    if not _is_int(up) or not (6 <= up <= 20):
        issues.append(Issue("ERROR", "FORMATION_UPKEEP", eloc, f"upkeep_lt_per_level {up!r} outside [6, 20]."))


def _validate_treasure_data(eid: str, data: dict[str, Any], eloc: str, issues: list[Issue]) -> None:
    req = {"base_value", "rarity", "effect"}
    missing = sorted(req - set(data.keys()))
    extra = sorted(set(data.keys()) - req)
    if missing:
        issues.append(Issue("ERROR", "TREASURE_KEYS_MISSING", eloc, f"Missing treasure data keys: {missing}"))
        return
    if extra:
        issues.append(Issue("ERROR", "TREASURE_KEYS_EXTRA", eloc, f"Extra treasure data keys: {extra}"))

    rarity = data["rarity"]
    bv = data["base_value"]
    if not _is_int(rarity) or rarity not in TREASURE_VALUE_BOUNDS:
        issues.append(Issue("ERROR", "TREASURE_RARITY", eloc, f"Treasure rarity must be in 4..6 (got {rarity!r})."))
    else:
        mn_v, mx_v = TREASURE_VALUE_BOUNDS[rarity]
        if not _is_int(bv) or not (mn_v <= bv <= mx_v):
            issues.append(Issue("ERROR", "TREASURE_VALUE", eloc, f"R{rarity} base_value {bv!r} outside [{mn_v}, {mx_v}]."))

    fx = data["effect"]
    if not isinstance(fx, dict) or not isinstance(fx.get("type"), str):
        issues.append(Issue("ERROR", "TREASURE_EFFECT", eloc, "effect must be an object with string 'type'."))
        return
    etype = fx["type"]
    if etype not in VALID_TREASURE_EFFECT_TYPES:
        issues.append(Issue("ERROR", "TREASURE_EFFECT_UNKNOWN", eloc, f"Unknown treasure effect.type {etype!r}; allowed: {list(VALID_TREASURE_EFFECT_TYPES)}."))
        return

    mu = fx.get("max_uses")
    if not _is_int(mu) or not (1 <= mu <= 2):
        issues.append(Issue("ERROR", "TREASURE_MAX_USES", eloc, f"Treasure effect requires integer max_uses in 1..2 (got {mu!r})."))
        return

    if etype == "variant_catalyst":
        if fx.get("variant") not in VARIANT_ELEMENTS:
            issues.append(Issue("ERROR", "TREASURE_VARIANT", eloc, f"Invalid variant {fx.get('variant')!r}."))
        pur = fx.get("purity")
        if not (isinstance(pur, list) and len(pur) == 2 and all(_is_int(x) for x in pur) and 10 <= pur[0] <= pur[1] <= 80):
            issues.append(Issue("ERROR", "TREASURE_PURITY_RANGE", eloc, f"variant_catalyst purity must be [min, max] ints in 10..80 (got {pur!r})."))
        if not _is_int(fx.get("raise")) or not (1 <= int(fx["raise"]) <= 25):
            issues.append(Issue("ERROR", "TREASURE_RAISE", eloc, "variant_catalyst raise must be int in 1..25."))
        if not isinstance(fx.get("require_parents"), bool):
            issues.append(Issue("ERROR", "TREASURE_REQ_PARENTS", eloc, "variant_catalyst require_parents must be boolean."))
        if mu != 1:
            issues.append(Issue("ERROR", "TREASURE_MAX_USES", eloc, "variant_catalyst must set max_uses == 1."))
    elif etype == "targeted_purity":
        if not _is_int(fx.get("raise")) or not (5 <= int(fx["raise"]) <= 25):
            issues.append(Issue("ERROR", "TREASURE_RAISE", eloc, "targeted_purity raise must be int in 5..25."))
        if fx.get("cap") not in (100, -1):
            issues.append(Issue("ERROR", "TREASURE_CAP", eloc, f"targeted_purity cap must be 100 or -1 (got {fx.get('cap')!r})."))
    elif etype == "cleanse_tolerance":
        if mu != 1:
            issues.append(Issue("ERROR", "TREASURE_MAX_USES", eloc, "cleanse_tolerance strictly requires max_uses == 1."))
        if not isinstance(fx.get("dan_doc_clear"), bool):
            issues.append(Issue("ERROR", "TREASURE_CLEANSE", eloc, "cleanse_tolerance requires boolean dan_doc_clear."))
        if not _is_num(fx.get("tam_ma_delta")) or float(fx["tam_ma_delta"]) > 0:
            issues.append(Issue("ERROR", "TREASURE_CLEANSE", eloc, "cleanse_tolerance requires tam_ma_delta <= 0."))
        if fx.get("reset_pill_uses") != 1:
            issues.append(Issue("ERROR", "TREASURE_CLEANSE", eloc, "cleanse_tolerance requires reset_pill_uses == 1."))
    elif etype == "dao_tea":
        if mu != 1:
            issues.append(Issue("ERROR", "TREASURE_MAX_USES", eloc, "dao_tea strictly requires max_uses == 1."))
        if not _is_int(fx.get("tree_points")) or not (1 <= int(fx["tree_points"]) <= 2):
            issues.append(Issue("ERROR", "TREASURE_DAO_TEA", eloc, "dao_tea requires tree_points in 1..2."))
        if "stat" in fx and fx["stat"] not in THIEN_PHU_KEYS:
            issues.append(Issue("ERROR", "TREASURE_STAT_KEY", eloc, f"Invalid dao_tea stat {fx['stat']!r}."))
        if "tu_vi_frac" in fx and (not _is_num(fx["tu_vi_frac"]) or not (0.0 <= float(fx["tu_vi_frac"]) <= 0.35)):
            issues.append(Issue("ERROR", "TREASURE_DAO_TEA", eloc, "dao_tea tu_vi_frac must be in [0.0, 0.35]."))
    elif etype == "abode_vein_core":
        if not _is_num(fx.get("density")) or not (0.1 <= float(fx["density"]) <= 0.5):
            issues.append(Issue("ERROR", "TREASURE_VEIN", eloc, "abode_vein_core density must be in [0.1, 0.5]."))
        el = fx.get("element")
        if el == "pick":
            if not _is_num(fx.get("push_amount")) or not (10 <= float(fx["push_amount"]) <= 35):
                issues.append(Issue("ERROR", "TREASURE_VEIN", eloc, "abode_vein_core with element=='pick' requires push_amount in [10, 35]."))
        elif el in BASE_ELEMENTS:
            push = fx.get("push")
            if not isinstance(push, dict) or not push:
                issues.append(Issue("ERROR", "TREASURE_VEIN", eloc, "abode_vein_core with fixed element requires non-empty push dict."))
        else:
            issues.append(Issue("ERROR", "TREASURE_VEIN", eloc, f"Invalid abode_vein_core element {el!r} ('pick' or base element)."))
    elif etype == "soul_longevity":
        if mu != 1:
            issues.append(Issue("ERROR", "TREASURE_MAX_USES", eloc, "soul_longevity requires max_uses == 1."))
        if fx.get("stat") not in (None, "") and fx.get("stat") not in THIEN_PHU_KEYS:
            issues.append(Issue("ERROR", "TREASURE_STAT_KEY", eloc, f"Invalid soul_longevity stat {fx.get('stat')!r} (NEVER 'than_thuc'!)."))
        if not _is_int(fx.get("lifespan_years", 0)) or not (0 <= int(fx.get("lifespan_years", 0)) <= 60):
            issues.append(Issue("ERROR", "TREASURE_LIFESPAN", eloc, "soul_longevity lifespan_years must be in 0..60."))
    elif etype == "craft_catalyst":
        if fx.get("skill") not in VALID_CRAFT_SKILLS:
            issues.append(Issue("ERROR", "TREASURE_CRAFT_SKILL", eloc, f"Invalid craft_catalyst skill {fx.get('skill')!r}."))
        if fx.get("bonus_stat") not in VALID_CRAFT_BONUS_STATS:
            issues.append(Issue("ERROR", "TREASURE_CRAFT_STAT", eloc, f"Invalid craft_catalyst bonus_stat {fx.get('bonus_stat')!r}."))
        if not _is_int(fx.get("xp")) or not (50 <= int(fx["xp"]) <= 400):
            issues.append(Issue("ERROR", "TREASURE_CRAFT_XP", eloc, "craft_catalyst xp must be in 50..400."))
        if not _is_num(fx.get("bonus_value")) or not (5.0 <= float(fx["bonus_value"]) <= 40.0):
            issues.append(Issue("ERROR", "TREASURE_CRAFT_BONUS", eloc, "craft_catalyst bonus_value must be in 5..40."))
        if not _is_int(fx.get("duration_seasons")) or not (4 <= int(fx["duration_seasons"]) <= 16):
            issues.append(Issue("ERROR", "TREASURE_CRAFT_DUR", eloc, "craft_catalyst duration_seasons must be in 4..16."))


# --- Pack & Cross-Pack Validation -----------------------------------------------------------------


def validate_packs(
    pack_paths: list[Path],
    ref: LiveCraftRef,
    *,
    require_all_packs: bool = False,
    require_polish: bool = False,
) -> dict[str, Any]:
    issues: list[Issue] = []
    occupied_ids = ref.all_occupied_ids()

    if not pack_paths:
        issues.append(Issue("ERROR", "NO_PACKS", "staging", "No staging pack files provided or found."))
        return {"ok": False, "errors": 1, "warnings": 0, "packs": [], "issues": [asdict(i) for i in issues]}

    # Pass 0: Parse JSON & collect herbs from pack_act10_herbs.json (if present) so pills validate against live pack herbs
    parsed_docs: list[tuple[Path, dict[str, Any]]] = []
    herb_catalog: dict[str, tuple[tuple[str, ...], int]] = {}
    for hid, h in ref.existing_herbs.items():
        if hid not in LOCKED_NEW_ROSTER["items_herbs"]:
            els = tuple(h.get("elements") or [h.get("element", "")])
            herb_catalog[hid] = (els, int(h.get("base_value", 1)))
    # Seed with locked Act X herbs (overridden below by actual pack_act10_herbs.json when present)
    herb_catalog.update(LOCKED_HERB_META)

    for ppath in sorted(pack_paths, key=lambda p: p.name):
        pname = ppath.name
        try:
            raw = ppath.read_text(encoding="utf-8")
        except Exception as exc:
            issues.append(Issue("ERROR", "READ_ERROR", pname, f"Failed to read UTF-8 file: {exc}"))
            continue
        if raw.startswith("\ufeff"):
            issues.append(Issue("ERROR", "UTF8_BOM", pname, "UTF-8 BOM forbidden."))
            raw = raw.lstrip("\ufeff")
        if "\r" in raw:
            issues.append(Issue("ERROR", "CRLF", pname, "CRLF line endings forbidden; use LF ('\\n')."))
        if unicodedata.normalize("NFC", raw) != raw:
            issues.append(Issue("ERROR", "NON_NFC_FILE", pname, "File contains non-NFC Unicode sequences."))
        try:
            doc = json.loads(raw)
        except Exception as exc:
            issues.append(Issue("ERROR", "JSON_PARSE", pname, f"Invalid JSON: {exc}"))
            continue
        if not isinstance(doc, dict):
            issues.append(Issue("ERROR", "SCHEMA_TOP", pname, "Top-level JSON must be an object."))
            continue
        parsed_docs.append((ppath, doc))
        if doc.get("domain") == "items_herbs" and isinstance(doc.get("entries"), list):
            for e in doc["entries"]:
                if isinstance(e, dict) and isinstance(e.get("id"), str) and isinstance(e.get("data"), dict):
                    d = e["data"]
                    if isinstance(d.get("elements"), list) and _is_int(d.get("base_value")):
                        herb_catalog[e["id"]] = (tuple(str(x) for x in d["elements"]), int(d["base_value"]))

    seen_domains: set[str] = set()
    seen_new_ids_global: dict[str, str] = {}
    all_lore_records: list[dict[str, Any]] = []
    all_new_herbs: list[dict[str, Any]] = []
    all_new_recipes: list[dict[str, Any]] = []
    all_recipe_usuals: set[str] = set()
    pack_summaries: list[dict[str, Any]] = []

    for ppath, doc in parsed_docs:
        pname = ppath.name
        missing_top = sorted(REQUIRED_TOP_KEYS - set(doc.keys()))
        extra_top = sorted(set(doc.keys()) - VALID_TOP_KEYS)
        if missing_top:
            issues.append(Issue("ERROR", "SCHEMA_TOP_MISSING", pname, f"Missing required top-level keys: {missing_top}"))
        if extra_top:
            issues.append(Issue("ERROR", "SCHEMA_TOP_EXTRA", pname, f"Unknown top-level keys: {extra_top}"))

        sv = doc.get("schema_version")
        if not _is_int(sv) or sv != 1:
            issues.append(Issue("ERROR", "SCHEMA_VERSION", pname, f"schema_version must be integer 1 (got {sv!r})."))

        domain = str(doc.get("domain", "")).strip()
        if domain not in VALID_DOMAINS:
            issues.append(Issue("ERROR", "INVALID_DOMAIN", pname, f"Invalid domain {domain!r}; expected one of {list(VALID_DOMAINS)}."))
            continue
        if domain in seen_domains:
            issues.append(Issue("ERROR", "DUPLICATE_DOMAIN_PACK", pname, f"Multiple packs claim domain {domain!r}."))
        seen_domains.add(domain)

        pack_id = str(doc.get("pack_id", "")).strip()
        if pack_id != ppath.stem:
            issues.append(Issue("ERROR", "PACK_ID_MISMATCH", pname, f"pack_id {pack_id!r} must match filename stem {ppath.stem!r}."))
        if pack_id != DOMAIN_PACK_ID[domain]:
            issues.append(Issue("ERROR", "PACK_ID_DOMAIN", pname, f"Expected pack_id {DOMAIN_PACK_ID[domain]!r} for domain {domain!r}, got {pack_id!r}."))

        owner = str(doc.get("owner", "")).strip()
        if owner not in DOMAIN_VALID_OWNERS[domain]:
            issues.append(Issue("ERROR", "OWNER_DOMAIN_MISMATCH", pname, f"Expected owner in {sorted(DOMAIN_VALID_OWNERS[domain])} for domain {domain!r}, got {owner!r}."))

        entries = doc.get("entries")
        if not isinstance(entries, list):
            issues.append(Issue("ERROR", "ENTRIES_TYPE", pname, "entries must be a JSON array."))
            continue
        exp_n = DOMAIN_EXPECTED_NEW[domain]
        if len(entries) != exp_n:
            issues.append(Issue("ERROR", "ENTRY_COUNT", pname, f"Expected exactly {exp_n} new entries for {domain}, got {len(entries)}."))

        locked_map = LOCKED_NEW_ROSTER[domain]
        seen_in_pack: set[str] = set()
        angle_counts: Counter[str] = Counter()
        opener_vi: dict[str, list[str]] = defaultdict(list)
        opener_en: dict[str, list[str]] = defaultdict(list)
        pack_tok_vi: list[tuple[str, set[str]]] = []
        pack_tok_en: list[tuple[str, set[str]]] = []
        seen_form_stats: dict[str, str] = {}
        r2_herb_count = 0
        pack_herbs: list[dict[str, Any]] = []

        for idx, e in enumerate(entries):
            eloc = f"{pname}:entries[{idx}]"
            if not isinstance(e, dict):
                issues.append(Issue("ERROR", "ENTRY_TYPE", eloc, "Entry must be an object."))
                continue
            missing_k = sorted(BASE_ENTRY_KEYS - set(e.keys()))
            extra_k = sorted(set(e.keys()) - (BASE_ENTRY_KEYS | OPTIONAL_ENTRY_KEYS))
            if missing_k:
                issues.append(Issue("ERROR", "ENTRY_KEYS_MISSING", eloc, f"Missing keys: {missing_k}"))
                continue
            if extra_k:
                issues.append(Issue("ERROR", "ENTRY_KEYS_EXTRA", eloc, f"Unknown keys: {extra_k}"))

            eid = e["id"]
            if not isinstance(eid, str) or not eid or eid != eid.strip():
                issues.append(Issue("ERROR", "INVALID_ID", eloc, f"Invalid id {eid!r}."))
                continue
            eloc = f"{pname}:{eid}"

            if eid not in locked_map:
                issues.append(Issue("ERROR", "UNLISTED_ID", eloc, f"ID {eid!r} is not in the locked {domain} roster (PACK_SCHEMA.md §6)."))
            if eid in occupied_ids:
                issues.append(Issue("ERROR", "ID_COLLISION_LIVE", eloc, f"ID {eid!r} collides with live registry {occupied_ids[eid]!r}."))
            if eid in seen_in_pack:
                issues.append(Issue("ERROR", "DUPLICATE_ID_PACK", eloc, f"Duplicate ID {eid!r} in pack."))
            seen_in_pack.add(eid)
            if eid in seen_new_ids_global:
                issues.append(Issue("ERROR", "DUPLICATE_ID_CROSS_PACK", eloc, f"ID {eid!r} already claimed by {seen_new_ids_global[eid]}."))
            seen_new_ids_global[eid] = pname

            angle = e["angle"]
            if not isinstance(angle, str) or angle not in VALID_ANGLES:
                issues.append(Issue("ERROR", "INVALID_ANGLE", eloc, f"Invalid angle {angle!r}; allowed: {list(VALID_ANGLES)}."))
            else:
                angle_counts[angle] += 1

            n_vi, n_en = e["name_vi"], e["name_en"]
            d_vi, d_en = e["desc_vi"], e["desc_en"]
            l_vi, l_en = e["lore_vi"], e["lore_en"]
            if not all(isinstance(s, str) for s in (n_vi, n_en, d_vi, d_en, l_vi, l_en)):
                issues.append(Issue("ERROR", "TEXT_TYPE", eloc, "name_vi/en, desc_vi/en, lore_vi/en must all be strings."))
                continue

            if eid in locked_map:
                exp_vi, exp_en = locked_map[eid]
                if n_vi != exp_vi:
                    issues.append(Issue("ERROR", "LOCKED_NAME_VI", eloc, f"name_vi {n_vi!r} != locked {exp_vi!r}."))
                if n_en != exp_en:
                    issues.append(Issue("ERROR", "LOCKED_NAME_EN", eloc, f"name_en {n_en!r} != locked {exp_en!r}."))

            if n_vi.strip() == n_en.strip():
                issues.append(Issue("ERROR", "VI_EQ_EN", f"{eloc}.name", "name_vi == name_en."))
            if d_vi.strip() == d_en.strip():
                issues.append(Issue("ERROR", "VI_EQ_EN", f"{eloc}.desc", "desc_vi == desc_en."))
            if l_vi.strip() == l_en.strip():
                issues.append(Issue("ERROR", "VI_EQ_EN", f"{eloc}.lore", "lore_vi == lore_en."))

            _check_text_common(n_vi, "vi", "name", f"{eloc}.name_vi", ref.exemptions, issues, entry_id=eid)
            _check_text_common(n_en, "en", "name", f"{eloc}.name_en", ref.exemptions, issues, entry_id=eid)
            _check_text_common(d_vi, "vi", "desc", f"{eloc}.desc_vi", ref.exemptions, issues, entry_id=eid)
            _check_text_common(d_en, "en", "desc", f"{eloc}.desc_en", ref.exemptions, issues, entry_id=eid)
            _check_text_common(l_vi, "vi", "lore", f"{eloc}.lore_vi", ref.exemptions, issues, entry_id=eid, own_name=n_vi)
            _check_text_common(l_en, "en", "lore", f"{eloc}.lore_en", ref.exemptions, issues, entry_id=eid, own_name=n_en)

            # icon_prompt check
            iprompt = e.get("icon_prompt")
            if domain in ICON_REQUIRED_DOMAINS:
                if not isinstance(iprompt, str) or not (MIN_ICON_PROMPT <= len(iprompt.strip()) <= MAX_ICON_PROMPT):
                    issues.append(Issue("ERROR", "ICON_PROMPT", eloc, f"icon_prompt required ({MIN_ICON_PROMPT}..{MAX_ICON_PROMPT} chars) for {domain}."))
                elif HANZI_RE.search(iprompt) or CONTROL_WS_RE.search(iprompt) or unicodedata.normalize("NFC", iprompt) != iprompt:
                    issues.append(Issue("ERROR", "ICON_PROMPT_HYGIENE", eloc, "icon_prompt must be single-line UTF-8 NFC English with zero CJK/control chars."))

            # Opener & Jaccard tracking
            op_v = _three_word_opener(l_vi)
            op_e = _three_word_opener(l_en)
            if op_v:
                opener_vi[op_v].append(eid)
            if op_e:
                opener_en[op_e].append(eid)
            tv = _content_tokens(l_vi, "vi")
            te = _content_tokens(l_en, "en")
            pack_tok_vi.append((eid, tv))
            pack_tok_en.append((eid, te))
            all_lore_records.append({"pack": pname, "id": eid, "tok_vi": tv, "tok_en": te})

            # Domain mechanics validation
            data = e["data"]
            if not isinstance(data, dict):
                issues.append(Issue("ERROR", "DATA_TYPE", eloc, "data must be an object."))
                continue
            if domain == "items_herbs":
                hrec = _validate_herb_data(eid, data, eloc, ref, issues)
                if hrec is not None:
                    pack_herbs.append(hrec)
                    all_new_herbs.append(hrec)
                    if hrec["rarity"] == 2:
                        r2_herb_count += 1
            elif domain == "items_recipes":
                rrec, r_usuals = _validate_recipe_data(eid, data, eloc, herb_catalog, issues)
                if rrec is not None:
                    all_new_recipes.append(rrec)
                    all_recipe_usuals |= r_usuals
            elif domain == "crafting_formations":
                _validate_formation_data(eid, n_vi, n_en, data, eloc, seen_form_stats, issues)
            elif domain == "items_treasures":
                _validate_treasure_data(eid, data, eloc, issues)

        # Missing locked IDs in pack
        missing_locked = sorted(set(locked_map.keys()) - seen_in_pack)
        if missing_locked:
            issues.append(Issue("ERROR", "MISSING_LOCKED_IDS", pname, f"Missing locked IDs for {domain}: {missing_locked}"))

        # Herb pack-level checks: R2 cap, climate separation, Formula H2 settlement output guard
        if domain == "items_herbs":
            if r2_herb_count > 2:
                issues.append(Issue("ERROR", "HERB_R2_COUNT", pname, f"Max 2 new R2 herbs allowed (got {r2_herb_count})."))
            existing_base_herbs = [h for hid, h in ref.existing_herbs.items() if hid not in locked_map]
            combined_herbs = existing_base_herbs + pack_herbs
            for i in range(len(combined_herbs)):
                ha = combined_herbs[i]
                for j in range(i + 1, len(combined_herbs)):
                    hb = combined_herbs[j]
                    if ha["id"] in ref.existing_herbs and hb["id"] in ref.existing_herbs and ha["id"] not in locked_map and hb["id"] not in locked_map:
                        continue
                    if ha.get("rarity") != hb.get("rarity"):
                        continue
                    ea = set(ha.get("elements") or [ha.get("element", "")])
                    eb = set(hb.get("elements") or [hb.get("element", "")])
                    if ea == eb:
                        dt = abs(int(ha["temp_ideal"]) - int(hb["temp_ideal"]))
                        dr = abs(int(ha["rain_ideal"]) - int(hb["rain_ideal"]))
                        if max(dt, dr) < 20:
                            issues.append(
                                Issue("ERROR", "HERB_CLIMATE_CLONE", pname, f"Same-rarity same-elements herbs ({ha['id']}, {hb['id']}) lack >=20 climate separation (dT={dt}, dR={dr}).")
                            )
            if ref.climate.loaded and pack_herbs:
                base_lh = ref.climate.settlement_herb_output(existing_base_herbs)
                new_lh = ref.climate.settlement_herb_output(combined_herbs)
                # Baseline wild herb output on continent 11 is ~137,000 (lh/(lh+wild) ~= 0.33); warn/error if ratio exits [0.25, 0.40]
                wild_est = max(1.0, base_lh * (0.67 / 0.33))
                est_share = new_lh / (new_lh + wild_est)
                if est_share > 0.40 or est_share < 0.25:
                    issues.append(
                        Issue("ERROR", "FORMULA_H2_SETTLE_CAP", pname, f"Estimated settlement herb share {est_share:.3f} (base_lh={base_lh:.0f} -> new_lh={new_lh:.0f}) breaches [0.25, 0.40].")
                    )

        # Angle diversity & opener cap on new entries
        if len(entries) == exp_n:
            if len(angle_counts) < PACK_MIN_ANGLES[domain]:
                issues.append(Issue("ERROR", "ANGLE_DIVERSITY", pname, f"Only {len(angle_counts)}/6 angles used (min {PACK_MIN_ANGLES[domain]}): {dict(angle_counts)}."))
            for ang, cnt in sorted(angle_counts.items()):
                if cnt > PACK_MAX_SINGLE_ANGLE[domain]:
                    issues.append(Issue("ERROR", "ANGLE_CAP", pname, f"Angle {ang!r} used {cnt} times (max {PACK_MAX_SINGLE_ANGLE[domain]})."))
            op_cap = PACK_MAX_OPENER_COUNT[domain]
            for lang_lbl, op_map in (("vi", opener_vi), ("en", opener_en)):
                for op, eids in sorted(op_map.items()):
                    if len(eids) > op_cap:
                        issues.append(Issue("ERROR", "OPENER_CAP", f"{pname} ({lang_lbl})", f"3-word opener {op!r} repeated {len(eids)} times (max {op_cap}): {eids}"))

        # Existing-entry polish validation (optional unless --require-polish)
        polish_list = doc.get("existing_polish")
        base_existing = ref.baseline_existing_ids(domain)
        seen_polish: set[str] = set()
        if polish_list is None:
            if require_polish:
                issues.append(Issue("ERROR", "POLISH_MISSING", pname, f"existing_polish missing for {domain} ({len(base_existing)} existing entries)."))
        elif not isinstance(polish_list, list):
            issues.append(Issue("ERROR", "POLISH_TYPE", pname, "existing_polish must be an array."))
        else:
            for pidx, pe in enumerate(polish_list):
                ploc = f"{pname}:existing_polish[{pidx}]"
                if not isinstance(pe, dict):
                    issues.append(Issue("ERROR", "POLISH_ENTRY_TYPE", ploc, "existing_polish entry must be an object."))
                    continue
                miss_p = sorted(POLISH_REQUIRED_KEYS - set(pe.keys()))
                extra_p = sorted(set(pe.keys()) - (POLISH_REQUIRED_KEYS | POLISH_OPTIONAL_KEYS))
                if miss_p:
                    issues.append(Issue("ERROR", "POLISH_KEYS_MISSING", ploc, f"Missing keys: {miss_p}"))
                    continue
                if extra_p:
                    issues.append(Issue("ERROR", "POLISH_KEYS_EXTRA", ploc, f"Unknown keys: {extra_p}"))
                pid = pe["id"]
                if not isinstance(pid, str) or pid not in base_existing:
                    issues.append(Issue("ERROR", "POLISH_UNKNOWN_ID", ploc, f"existing_polish id {pid!r} is not an existing pre-Act-X {domain} ID."))
                    continue
                ploc = f"{pname}:polish:{pid}"
                if pid in seen_polish:
                    issues.append(Issue("ERROR", "POLISH_DUP_ID", ploc, f"Duplicate existing_polish id {pid!r}."))
                seen_polish.add(pid)
                if pe["angle"] not in VALID_ANGLES:
                    issues.append(Issue("ERROR", "INVALID_ANGLE", ploc, f"Invalid polish angle {pe['angle']!r}."))
                lv, le = pe["lore_vi"], pe["lore_en"]
                if not isinstance(lv, str) or not isinstance(le, str):
                    issues.append(Issue("ERROR", "TEXT_TYPE", ploc, "lore_vi and lore_en must be strings."))
                    continue
                if lv.strip() == le.strip():
                    issues.append(Issue("ERROR", "VI_EQ_EN", f"{ploc}.lore", "lore_vi == lore_en."))
                own_vi, own_en = ref.existing_overlay_names[domain].get(pid, ("", ""))
                _check_text_common(lv, "vi", "lore", f"{ploc}.lore_vi", ref.exemptions, issues, entry_id=pid, own_name=own_vi)
                _check_text_common(le, "en", "lore", f"{ploc}.lore_en", ref.exemptions, issues, entry_id=pid, own_name=own_en)

                has_dv = "desc_vi" in pe
                has_de = "desc_en" in pe
                if has_dv != has_de:
                    issues.append(Issue("ERROR", "POLISH_DESC_PARITY", ploc, "Provide both desc_vi and desc_en together, or omit both."))
                elif not has_dv and domain != "items_treasures":
                    issues.append(Issue("ERROR", "POLISH_DESC_REQUIRED", ploc, f"desc_vi and desc_en are required on existing_polish for {domain}."))
                elif has_dv:
                    dv, de = pe["desc_vi"], pe["desc_en"]
                    if not isinstance(dv, str) or not isinstance(de, str):
                        issues.append(Issue("ERROR", "TEXT_TYPE", ploc, "desc_vi and desc_en must be strings."))
                    else:
                        if dv.strip() == de.strip():
                            issues.append(Issue("ERROR", "VI_EQ_EN", f"{ploc}.desc", "desc_vi == desc_en."))
                        _check_text_common(dv, "vi", "desc", f"{ploc}.desc_vi", ref.exemptions, issues, entry_id=pid)
                        _check_text_common(de, "en", "desc", f"{ploc}.desc_en", ref.exemptions, issues, entry_id=pid)

                ptv = _content_tokens(lv, "vi")
                pte = _content_tokens(le, "en")
                pack_tok_vi.append((f"polish:{pid}", ptv))
                pack_tok_en.append((f"polish:{pid}", pte))
                all_lore_records.append({"pack": pname, "id": f"polish:{pid}", "tok_vi": ptv, "tok_en": pte})

            if require_polish:
                miss_pol = sorted(base_existing - seen_polish)
                if miss_pol:
                    issues.append(Issue("ERROR", "POLISH_INCOMPLETE", pname, f"Missing existing_polish IDs for {domain}: {miss_pol}"))

        # Within-pack Jaccard anti-repetition (new + polish combined)
        for lang_lbl, tok_list in (("vi", pack_tok_vi), ("en", pack_tok_en)):
            n_t = len(tok_list)
            for i in range(n_t):
                id_a, sa = tok_list[i]
                for j in range(i + 1, n_t):
                    id_b, sb = tok_list[j]
                    sim = _jaccard(sa, sb)
                    if sim >= WITHIN_PACK_JACCARD_ERR - 1e-9:
                        issues.append(Issue("ERROR", "SNOWCLONE_WITHIN_PACK", f"{pname} ({lang_lbl})", f"Pair ({id_a}, {id_b}) Jaccard={sim:.3f} >= {WITHIN_PACK_JACCARD_ERR:.2f}."))
                    elif sim >= WITHIN_PACK_JACCARD_WARN - 1e-9:
                        issues.append(Issue("WARN", "SNOWCLONE_WARN", f"{pname} ({lang_lbl})", f"Pair ({id_a}, {id_b}) Jaccard={sim:.3f} >= {WITHIN_PACK_JACCARD_WARN:.2f}."))

        pack_summaries.append(
            {
                "pack": pname,
                "domain": domain,
                "owner": owner,
                "new_entries": len(entries),
                "existing_polish": len(seen_polish),
                "angles": dict(sorted(angle_counts.items())),
            }
        )

    # Cross-pack Jaccard (< 0.60)
    if len(parsed_docs) >= 2 and len(all_lore_records) >= 2:
        for lang_lbl, tok_key in (("vi", "tok_vi"), ("en", "tok_en")):
            n_all = len(all_lore_records)
            for i in range(n_all):
                ra = all_lore_records[i]
                for j in range(i + 1, n_all):
                    rb = all_lore_records[j]
                    if ra["pack"] == rb["pack"]:
                        continue
                    sim = _jaccard(ra[tok_key], rb[tok_key])
                    if sim >= CROSS_PACK_JACCARD_ERR - 1e-9:
                        issues.append(
                            Issue("ERROR", "SNOWCLONE_CROSS_PACK", f"cross-pack ({lang_lbl})", f"Pair ({ra['pack']}:{ra['id']}, {rb['pack']}:{rb['id']}) Jaccard={sim:.3f} >= {CROSS_PACK_JACCARD_ERR:.2f}.")
                        )

    # Market #20 repeatable pill1..pill5 coverage check (when pills pack is present)
    if "items_recipes" in seen_domains and all_new_recipes:
        existing_base_recipes = [r for rid, r in ref.existing_recipes.items() if rid not in LOCKED_NEW_ROSTER["items_recipes"]]
        combined_recipes = existing_base_recipes + all_new_recipes
        edges = ref.pill_band_edges
        covered_buckets: set[int] = set()
        for r in combined_recipes:
            fx = r.get("effect", {})
            if fx.get("type") == "breakthrough" or int(fx.get("max_uses", 0)) > 0:
                continue
            pr = int(r.get("price", 0))
            b_idx = len(edges) - 1
            for k, edge in enumerate(edges):
                if pr <= edge:
                    b_idx = k
                    break
            covered_buckets.add(b_idx)
        missing_buckets = [f"pill{i+1}" for i in range(len(edges)) if i not in covered_buckets]
        if missing_buckets:
            issues.append(Issue("ERROR", "MARKET20_PILL_BANDS", "items_recipes", f"Repeatable pills missing Market #20 tiers: {missing_buckets}."))

        # Check every one of the 17 new herbs appears as `usual` in >= 1 recipe and all 28 herbs have >= 1 recipe
        missing_usuals = sorted(set(LOCKED_NEW_ROSTER["items_herbs"].keys()) - all_recipe_usuals)
        if missing_usuals:
            issues.append(Issue("ERROR", "HERB_UNUSED_AS_USUAL", "items_recipes", f"New herbs never referenced as `usual` in any Act X recipe: {missing_usuals}."))
        recipe_elements: set[str] = set()
        for r in combined_recipes:
            for ing in r.get("ingredients", []):
                if isinstance(ing, dict) and ing.get("element"):
                    recipe_elements.add(str(ing["element"]))
        for hid, (h_els, _) in sorted(herb_catalog.items()):
            if not any(el in recipe_elements for el in h_els):
                issues.append(Issue("ERROR", "HERB_ZERO_RECIPES", "cross-pack", f"Herb {hid!r} (elements={list(h_els)}) matches 0 recipes (breaks economy_query_test.gd:251)."))

    if require_all_packs:
        missing_doms = sorted(set(VALID_DOMAINS) - seen_domains)
        if missing_doms:
            issues.append(Issue("ERROR", "MISSING_DOMAIN_PACKS", "staging", f"Missing staging packs for domains: {missing_doms}."))

    n_err = sum(1 for i in issues if i.severity == "ERROR")
    n_warn = sum(1 for i in issues if i.severity == "WARN")
    return {
        "ok": n_err == 0,
        "errors": n_err,
        "warnings": n_warn,
        "packs": pack_summaries,
        "issues": [asdict(i) for i in issues],
    }


# --- Synthetic Fixture Builder & Self-Test Suite --------------------------------------------------


def _synth_lore(idx: int) -> tuple[str, str]:
    """Deterministic unique-vocab VI/EN lore guaranteed clean on every prose, glossary & Jaccard rule."""
    # Generate 10 distinct per-entry tokens so Jaccard between any pair stays < 0.25 across 100+ items.
    toks_vi = [f"v{chr(97 + ((idx * (k + 3) + k * 7) % 26))}{chr(97 + ((idx + k * 11) % 26))}{idx:02d}{k}" for k in range(8)]
    toks_en = [f"e{chr(97 + ((idx * (k + 5) + k * 9) % 26))}{chr(97 + ((idx + k * 13) % 26))}{idx:02d}{k}" for k in range(8)]
    lv = (
        f"Thợ {toks_vi[0]} {toks_vi[1]} tại {toks_vi[2]} gọt {toks_vi[3]} "
        f"bên {toks_vi[4]} trước lúc {toks_vi[5]} quanh {toks_vi[6]} giữ lớp {toks_vi[7]} nguyên vẹn."
    )
    le = (
        f"Keeper {toks_en[0]} {toks_en[1]} near {toks_en[2]} trims {toks_en[3]} "
        f"beside {toks_en[4]} before {toks_en[5]} across {toks_en[6]} keeping pale {toks_en[7]} intact."
    )
    return lv, le


def build_clean_synthetic_packs(out_dir: Path, ref: LiveCraftRef) -> list[Path]:
    """Writes 4 clean synthetic Act X packs (+ all 29 existing_polish entries) matching XIANXIA_GUIDE.md."""
    herb_specs = [
        ("bach_kim_hoa", "kim", ["kim", "tho"], 6, 14, 10, 2, 35, 15, 25, 15),
        ("thanh_lo_truc", "moc", ["moc", "thuy"], 8, 18, 13, 2, 62, 18, 75, 18),
        ("tu_loi_truc", "loi", ["loi", "kim"], 25, 55, 36, 3, 42, 20, 82, 20),
        ("thanh_phong_diep", "phong", ["phong", "moc"], 20, 48, 32, 3, 42, 20, 35, 20),
        ("u_minh_chi", "am", ["am", "tho"], 30, 68, 44, 3, 42, 20, 52, 20),
        ("dia_nhu_sam", "tho", ["tho", "kim"], 25, 58, 38, 3, 48, 20, 25, 20),
        ("han_suong_lien", "bang", ["bang", "thuy"], 50, 165, 95, 4, 24, 20, 55, 20),
        ("huyet_ngoc_qua", "huyet", ["huyet", "hoa"], 45, 160, 92, 4, 60, 20, 62, 20),
        ("ngoc_tuy_chi", "moc", ["moc", "thuy"], 50, 170, 98, 4, 45, 20, 58, 20),
        ("hau_tho_linh_sam", "tho", ["tho", "hoa"], 55, 185, 105, 4, 65, 20, 35, 20),
        ("thuy_nguyet_lan", "thuy", ["thuy", "moc"], 45, 155, 90, 4, 66, 20, 82, 20),
        ("thai_duong_qua", "quang", ["quang", "hoa"], 80, 680, 340, 5, 42, 22, 55, 22),
        ("hu_khong_hoa", "hu_khong", ["hu_khong", "kim"], 80, 720, 360, 5, 35, 22, 75, 22),
        ("huyen_hoang_qua", "tho", ["tho", "kim"], 90, 760, 380, 5, 38, 22, 28, 22),
        ("xich_tinh_linh_chi", "hoa", ["hoa", "tho"], 75, 620, 310, 5, 62, 22, 30, 22),
        ("hon_nguyen_dao_chi", "hon_don", ["hon_don", "tho", "moc"], 120, 2800, 1150, 6, 42, 25, 75, 25),
        ("thien_ha_ngoc_lien", "thuy", ["thuy", "kim", "bang"], 110, 2600, 1100, 6, 28, 25, 82, 25),
    ]
    pill_specs = [
        ("xich_diem_dan", [{"element": "hoa", "value": 10, "usual": "hoa_linh_chi"}, {"element": "moc", "value": 2, "usual": "ngung_khi_thao"}], 46, 2, 2, 35, 15, 20, {"type": "tu_vi", "value": 48, "realm_scale": "luyen_khi"}),
        ("lieu_nguyen_dan", [{"element": "hoa", "value": 50, "usual": "xich_huyet_dang"}, {"element": "kim", "value": 28, "usual": "bach_kim_hoa"}], 64, 4, 2, 80, 22, 135, {"type": "tu_vi", "value": 280, "realm_scale": "truc_co"}),
        ("ngoc_tuy_dan", [{"element": "moc", "value": 170, "usual": "ngoc_tuy_chi"}, {"element": "thuy", "value": 18, "usual": "thanh_lo_truc"}], 65, 4, 1, 120, 8, 640, {"type": "tu_vi", "value": 800, "realm_scale": "ket_dan"}),
        ("huyet_sat_dan", [{"element": "hoa", "value": 160, "usual": "huyet_ngoc_qua"}, {"element": "kim", "value": 180, "usual": "kim_tuy_qua"}], 72, 5, 1, 165, 24, 1220, {"type": "tu_vi", "value": 1650, "realm_scale": "ket_dan"}),
        ("thanh_lo_nguyen_dan", [{"element": "moc", "value": 420, "usual": "van_nien_moc_linh"}, {"element": "thuy", "value": 550, "usual": "thuy_nguyet_lan"}], 74, 6, 1, 240, 10, 3450, {"type": "tu_vi", "value": 4200, "realm_scale": "nguyen_anh"}),
        ("thien_hoa_nguyen_dan", [{"element": "hoa", "value": 1100, "usual": "xich_tinh_linh_chi"}, {"element": "tho", "value": 760, "usual": "huyen_hoang_qua"}], 80, 7, 1, 310, 26, 6500, {"type": "tu_vi", "value": 8500, "realm_scale": "nguyen_anh"}),
        ("thai_thanh_hoa_dan", [{"element": "thuy", "value": 3200, "usual": "thien_ha_ngoc_lien"}, {"element": "moc", "value": 3000, "usual": "hon_nguyen_dao_chi"}], 82, 8, 1, 400, 12, 22000, {"type": "tu_vi", "value": 24000, "realm_scale": "hoa_than"}),
        ("phan_thien_dao_dan", [{"element": "hoa", "value": 6000, "usual": "hoa_than_qua"}, {"element": "tho", "value": 4800, "usual": "hon_nguyen_dao_chi"}], 86, 9, 1, 480, 30, 38000, {"type": "tu_vi", "value": 46000, "realm_scale": "hoa_than"}),
        ("khai_ngo_dan", [{"element": "moc", "value": 50, "usual": "thanh_phong_diep"}, {"element": "thuy", "value": 60, "usual": "bang_tam_thao"}], 62, 4, 1, 110, 8, 380, {"type": "stat", "stat": "ngo_tinh", "value": 2, "max_uses": 3}),
        ("duong_hon_dan", [{"element": "tho", "value": 70, "usual": "u_minh_chi"}, {"element": "thuy", "value": 165, "usual": "han_suong_lien"}], 68, 5, 1, 150, 8, 820, {"type": "stat", "stat": "than_hon", "value": 2, "max_uses": 3}),
        ("kien_tam_dan", [{"element": "tho", "value": 185, "usual": "hau_tho_linh_sam"}, {"element": "kim", "value": 65, "usual": "tu_loi_truc"}], 66, 5, 1, 145, 6, 880, {"type": "stat", "stat": "dao_tam", "value": 2, "max_uses": 3}),
        ("tu_van_dan", [{"element": "kim", "value": 720, "usual": "hu_khong_hoa"}, {"element": "moc", "value": 180, "usual": "ngoc_tuy_chi"}], 74, 6, 1, 240, 10, 3200, {"type": "stat", "stat": "khi_van", "value": 2, "max_uses": 3}),
        ("tuyet_lien_giai_doc_dan", [{"element": "thuy", "value": 165, "usual": "han_suong_lien"}, {"element": "moc", "value": 20, "usual": "thanh_lo_truc"}], 62, 4, 1, 115, 0, 660, {"type": "dan_doc", "value": -60}),
        ("bang_tam_ngung_than_dan", [{"element": "hoa", "value": 680, "usual": "thai_duong_qua"}, {"element": "thuy", "value": 165, "usual": "han_suong_lien"}], 72, 6, 1, 210, 0, 2900, {"type": "tam_ma", "value": -60}),
        ("thanh_hu_tinh_tran_dan", [{"element": "thuy", "value": 2600, "usual": "thien_ha_ngoc_lien"}, {"element": "kim", "value": 150, "usual": "kim_tuy_qua"}], 78, 7, 1, 320, 0, 9600, {"type": "dual_cleanse", "dan_doc": -50, "tam_ma": -40}),
        ("sinh_co_tao_hoa_dan", [{"element": "moc", "value": 170, "usual": "ngoc_tuy_chi"}, {"element": "hoa", "value": 160, "usual": "huyet_ngoc_qua"}], 66, 5, 1, 160, 4, 1150, {"type": "heal_pct", "value": 100}),
        ("canh_kim_tinh_can_dan", [{"element": "kim", "value": 150, "usual": "kim_tuy_qua"}, {"element": "tho", "value": 60, "usual": "dia_nhu_sam"}], 70, 5, 1, 175, 18, 750, {"type": "element_purity", "element": "kim", "value": 6, "max_uses": 2}),
        ("thanh_moc_tinh_can_dan", [{"element": "moc", "value": 170, "usual": "ngoc_tuy_chi"}, {"element": "thuy", "value": 60, "usual": "bang_tam_thao"}], 70, 5, 1, 175, 18, 820, {"type": "element_purity", "element": "moc", "value": 6, "max_uses": 2}),
        ("huyen_thuy_tinh_can_dan", [{"element": "thuy", "value": 160, "usual": "thuy_nguyet_lan"}, {"element": "kim", "value": 55, "usual": "tu_loi_truc"}], 70, 5, 1, 175, 18, 770, {"type": "element_purity", "element": "thuy", "value": 6, "max_uses": 2}),
        ("xich_diem_tinh_can_dan", [{"element": "hoa", "value": 160, "usual": "huyet_ngoc_qua"}, {"element": "moc", "value": 50, "usual": "thanh_phong_diep"}], 70, 5, 1, 175, 18, 750, {"type": "element_purity", "element": "hoa", "value": 6, "max_uses": 2}),
        ("hau_tho_tinh_can_dan", [{"element": "tho", "value": 185, "usual": "hau_tho_linh_sam"}, {"element": "hoa", "value": 45, "usual": "xich_huyet_dang"}], 70, 5, 1, 175, 18, 820, {"type": "element_purity", "element": "tho", "value": 6, "max_uses": 2}),
        ("thien_nguyen_tho_dan", [{"element": "moc", "value": 2800, "usual": "hon_nguyen_dao_chi"}, {"element": "tho", "value": 760, "usual": "huyen_hoang_qua"}], 84, 8, 1, 420, 8, 12500, {"type": "lifespan", "value": 35, "max_uses": 1}),
    ]
    form_specs = [
        ("dia_hoa_dan", "alchemy_success", 8.0, "home", 160, 2, 12),
        ("linh_cham_bao", "refining_success", 8.0, "home", 180, 2, 12),
        ("thanh_mac_phu", "talisman_success", 8.0, "home", 140, 1, 10),
        ("tinh_tam_tran", "tam_ma_resist_pct", 10.0, "home", 170, 2, 11),
        ("thanh_tuyen_tran", "dan_doc_decay", 0.5, "home", 190, 2, 12),
        ("an_vu_tran", "stealth", 5.0, "home", 150, 2, 9),
        ("ngu_thu_vien", "companion_power_pct", 6.0, "always", 210, 2, 14),
        ("dan_van_tran", "pill_effect_pct", 6.0, "home", 240, 3, 16),
        ("ngu_hanh_dinh", "qi_deviation_pct", -10.0, "home", 220, 3, 15),
    ]
    treas_specs = [
        ("han_bang_linh_phach", 5500, 5, {"type": "variant_catalyst", "variant": "bang", "purity": [25, 45], "raise": 10, "require_parents": True, "max_uses": 1}),
        ("thien_loi_dao_tuy", 6500, 5, {"type": "variant_catalyst", "variant": "loi", "purity": [25, 45], "raise": 10, "require_parents": True, "max_uses": 1}),
        ("thai_hu_khong_tinh", 22000, 6, {"type": "variant_catalyst", "variant": "hu_khong", "purity": [30, 50], "raise": 12, "require_parents": True, "max_uses": 1}),
        ("ngu_sac_linh_lo", 2400, 4, {"type": "targeted_purity", "raise": 12, "cap": 100, "max_uses": 2}),
        ("thai_at_tinh_can_lien", 24000, 6, {"type": "targeted_purity", "raise": 18, "cap": -1, "max_uses": 1}),
        ("tay_tran_linh_tuyen", 6000, 5, {"type": "cleanse_tolerance", "dan_doc_clear": True, "tam_ma_delta": -30, "reset_pill_uses": 1, "max_uses": 1}),
        ("ngo_dao_co_tra", 7500, 5, {"type": "dao_tea", "tree_points": 1, "stat": "ngo_tinh", "stat_value": 3, "tam_ma_delta": -15, "tu_vi_frac": 0.15, "max_uses": 1}),
        ("dia_mach_linh_tam", 5000, 5, {"type": "abode_vein_core", "density": 0.25, "element": "pick", "push_amount": 20, "max_uses": 2}),
        ("bat_tu_thanh_moc_tam", 28000, 6, {"type": "soul_longevity", "stat": "can_cot", "stat_value": 4, "lifespan_years": 45, "tam_ma_delta": 0, "vitality_full": True, "max_uses": 1}),
        ("cuu_chuyen_dinh_hon_chau", 6800, 5, {"type": "soul_longevity", "stat": "than_hon", "stat_value": 6, "lifespan_years": 0, "tam_ma_delta": -35, "vitality_full": True, "max_uses": 1}),
        ("thien_cong_dao_tinh", 2000, 4, {"type": "craft_catalyst", "skill": "luyen_khi", "xp": 220, "bonus_stat": "refining_success", "bonus_value": 25.0, "duration_seasons": 8, "max_uses": 2}),
    ]

    g_idx = 0
    out_paths: list[Path] = []

    def _mk_polish(dom: str) -> list[dict[str, Any]]:
        nonlocal g_idx
        res: list[dict[str, Any]] = []
        for pid in sorted(ref.baseline_existing_ids(dom)):
            lv, le = _synth_lore(g_idx)
            g_idx += 1
            item: dict[str, Any] = {
                "id": pid,
                "angle": VALID_ANGLES[g_idx % 6],
                "lore_vi": lv,
                "lore_en": le,
            }
            if dom != "items_treasures":
                item["desc_vi"] = f"Mô tả cơ chế chuẩn xác cho mục số {g_idx} trong tu luyện và động phủ."
                item["desc_en"] = f"Accurate cultivation tooltip for catalog entry {g_idx} in craft and abode play."
            res.append(item)
        return res

    # 1. Herbs
    h_entries = []
    for i, (hid, el, els, my, bv, sp, rar, ti, tt, ri, rt) in enumerate(herb_specs):
        n_vi, n_en = LOCKED_NEW_ROSTER["items_herbs"][hid]
        lv, le = _synth_lore(g_idx)
        g_idx += 1
        h_entries.append(
            {
                "id": hid,
                "angle": VALID_ANGLES[i % 6],
                "name_vi": n_vi,
                "name_en": n_en,
                "desc_vi": f"Linh thảo chín sau {my} năm, dùng trong luyện đan và trồng tại linh điền.",
                "desc_en": f"Spirit herb maturing in {my} years; brewed in alchemy and grown in spirit fields.",
                "lore_vi": lv,
                "lore_en": le,
                "icon_prompt": f"Isolated xianxia painterly spirit herb {n_en}, matte dark ink and mineral pigment on slate background, no text.",
                "data": {
                    "element": el, "elements": els, "mature_years": my, "base_value": bv, "seed_price": sp,
                    "rarity": rar, "temp_ideal": ti, "temp_tol": tt, "rain_ideal": ri, "rain_tol": rt,
                },
            }
        )
    p_herbs = out_dir / "pack_act10_herbs.json"
    p_herbs.write_text(unicodedata.normalize("NFC", json.dumps({"schema_version": 1, "pack_id": "pack_act10_herbs", "owner": "@a10-herbs", "domain": "items_herbs", "entries": h_entries, "existing_polish": _mk_polish("items_herbs")}, ensure_ascii=False, indent=2) + "\n"), encoding="utf-8", newline="\n")
    out_paths.append(p_herbs)

    # 2. Pills
    p_entries = []
    for i, (pid, ings, diff, mlv, yld, xp, tox, pr, fx) in enumerate(pill_specs):
        n_vi, n_en = LOCKED_NEW_ROSTER["items_recipes"][pid]
        lv, le = _synth_lore(g_idx)
        g_idx += 1
        p_entries.append(
            {
                "id": pid,
                "angle": VALID_ANGLES[i % 6],
                "name_vi": n_vi,
                "name_en": n_en,
                "desc_vi": f"Đan dược tu luyện bậc {mlv}, dược lực chuẩn mực theo công thức luyện đan.",
                "desc_en": f"Tier-{mlv} alchemical pill crafted for cultivation progression and recovery.",
                "lore_vi": lv,
                "lore_en": le,
                "icon_prompt": f"Isolated xianxia painterly pill {n_en} in matte celadon dish, muted mineral tones on dark slate, no text.",
                "data": {"ingredients": ings, "difficulty": diff, "min_level": mlv, "yield": yld, "xp": xp, "toxicity": tox, "price": pr, "effect": fx},
            }
        )
    p_pills = out_dir / "pack_act10_pills.json"
    p_pills.write_text(unicodedata.normalize("NFC", json.dumps({"schema_version": 1, "pack_id": "pack_act10_pills", "owner": "@a10-pills", "domain": "items_recipes", "entries": p_entries, "existing_polish": _mk_polish("items_recipes")}, ensure_ascii=False, indent=2) + "\n"), encoding="utf-8", newline="\n")
    out_paths.append(p_pills)

    # 3. Formations
    f_entries = []
    for i, (fid, stat, pl, app, clt, mr, up) in enumerate(form_specs):
        n_vi, n_en = LOCKED_NEW_ROSTER["crafting_formations"][fid]
        lv, le = _synth_lore(g_idx)
        g_idx += 1
        f_entries.append(
            {
                "id": fid,
                "angle": VALID_ANGLES[i % 6],
                "name_vi": n_vi,
                "name_en": n_en,
                "desc_vi": f"Trận pháp động phủ ổn định linh mạch mỗi cấp khi ở động phủ hoặc du hành.",
                "desc_en": f"Cave abode array reinforcing spiritual flow per level for dedicated craft.",
                "lore_vi": lv,
                "lore_en": le,
                "data": {"stat": stat, "per_level": pl, "applies": app, "max_level": 5, "cost_lt": clt, "cost_growth": 2.5, "materials_per_level": 1, "material_rarity": mr, "upkeep_lt_per_level": up},
            }
        )
    p_forms = out_dir / "pack_act10_formations.json"
    p_forms.write_text(unicodedata.normalize("NFC", json.dumps({"schema_version": 1, "pack_id": "pack_act10_formations", "owner": "@a10-formations", "domain": "crafting_formations", "entries": f_entries, "existing_polish": _mk_polish("crafting_formations")}, ensure_ascii=False, indent=2) + "\n"), encoding="utf-8", newline="\n")
    out_paths.append(p_forms)

    # 4. Treasures
    t_entries = []
    for i, (tid, bv, rar, fx) in enumerate(treas_specs):
        n_vi, n_en = LOCKED_NEW_ROSTER["items_treasures"][tid]
        lv, le = _synth_lore(g_idx)
        g_idx += 1
        t_entries.append(
            {
                "id": tid,
                "angle": VALID_ANGLES[i % 6],
                "name_vi": n_vi,
                "name_en": n_en,
                "desc_vi": f"Chí bảo quý hiếm bậc {rar}, dùng để tạo bước ngoặt tu luyện với giới hạn mỗi đời.",
                "desc_en": f"Rare tier-{rar} heavenly treasure consumed once for a pivotal cultivation turning point.",
                "lore_vi": lv,
                "lore_en": le,
                "icon_prompt": f"Isolated xianxia painterly treasure {n_en}, jade and mineral artifact on dark slate background, zero text.",
                "data": {"base_value": bv, "rarity": rar, "effect": fx},
            }
        )
    p_treas = out_dir / "pack_act10_treasures.json"
    p_treas.write_text(unicodedata.normalize("NFC", json.dumps({"schema_version": 1, "pack_id": "pack_act10_treasures", "owner": "@a10-treasures", "domain": "items_treasures", "entries": t_entries, "existing_polish": _mk_polish("items_treasures")}, ensure_ascii=False, indent=2) + "\n"), encoding="utf-8", newline="\n")
    out_paths.append(p_treas)

    return out_paths


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR, map_dir: Path = DEFAULT_MAP_DIR) -> int:
    ref = LiveCraftRef(data_dir, map_dir)
    assert ref.climate.loaded, "Expected live continent climate grid to load"

    with tempfile.TemporaryDirectory(prefix="act10_check_selftest_") as td:
        tdir = Path(td)
        paths = build_clean_synthetic_packs(tdir, ref)

        # 1. Clean full 4-pack + 29-polish validation must PASS with 0 errors and 0 warnings
        clean_rep = validate_packs(paths, ref, require_all_packs=True, require_polish=True)
        if not clean_rep["ok"] or clean_rep["warnings"] != 0:
            print("SELF-TEST FAIL: clean 4-pack fixture failed:", json.dumps(clean_rep, ensure_ascii=False, indent=2))
            return 1

        def _expect_rule(fname: str, mutator, expected_rule: str) -> None:
            p = tdir / fname
            orig = p.read_text(encoding="utf-8")
            try:
                doc = json.loads(orig)
                mutator(doc)
                p.write_text(unicodedata.normalize("NFC", json.dumps(doc, ensure_ascii=False, indent=2) + "\n"), encoding="utf-8", newline="\n")
                rep = validate_packs([p], ref)
                rules = {i["rule"] for i in rep["issues"] if i["severity"] == "ERROR"}
                assert expected_rule in rules, f"Expected {expected_rule} on {fname}, got {sorted(rules)}"
            finally:
                p.write_text(orig, encoding="utf-8", newline="\n")

        # Negative tests across all major Act X rules
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][9]["data"]["effect"].__setitem__("stat", "than_thuc"), "PILL_STAT_KEY")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0]["data"].__setitem__("price", 500), "FORMULA_J_MARGIN")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0]["data"]["ingredients"][0].__setitem__("usual", "bang_tam_thao"), "INGREDIENT_USUAL_ELEMENT")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0]["data"].__setitem__("toxicity", 0), "PILL_TUVI_TOX")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0]["data"].__setitem__("elements", ["kim"]), "HERB_ELEMENTS")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0]["data"].__setitem__("rarity", 1), "HERB_R1_FORBIDDEN")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][16]["data"].update({"temp_ideal": 95, "temp_tol": 15, "rain_ideal": 5, "rain_tol": 15}), "FORMULA_G_FIT")
        _expect_rule("pack_act10_formations.json", lambda d: d["entries"][0]["data"].__setitem__("stat", "pill_quality_chance"), "FORMATION_STAT_INVALID")
        _expect_rule("pack_act10_formations.json", lambda d: d["entries"][8]["data"].__setitem__("per_level", 10.0), "FORMATION_PER_LEVEL")
        _expect_rule("pack_act10_formations.json", lambda d: d["entries"][0]["data"].__setitem__("applies", "always"), "FORMATION_APPLIES")
        _expect_rule("pack_act10_treasures.json", lambda d: d["entries"][5]["data"]["effect"].__setitem__("max_uses", 2), "TREASURE_MAX_USES")
        _expect_rule("pack_act10_treasures.json", lambda d: d["entries"][0]["data"]["effect"].__setitem__("variant", "duong"), "TREASURE_VARIANT")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("lore_en", "Gatherer inspects audit ledgers near cold slopes after frost before sap turns black on horn knives."), "MODERNISM_EN")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("desc_en", "Earth- and Fire-natured ginseng maturing in 55 years; geothermal root brewed for Dao Heart."), "MODERNISM_EN")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("desc_en", "Fire- and Earth-natured spirit mushroom maturing in 75 years; fungus for overdrive pills."), "MODERNISM_EN")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Thợ thảo đổ dầu hỏa quanh vách đá lạnh mùa sương muối để cắt cuống thảo bằng dao sừng trước bình minh."), "MODERNISM_VI")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_en", "Alchemists brew mana potions over pine embers through winter nights to drive off bitter smoke cleanly."), "RPG_CALQUE_EN")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_en", "Alchemists hold dry flames as if winter wind blew across the furnace rim before sealing clay lids."), "SIMILE_EN")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Đan sư giữ lửa rơm khô như thể gió bấc thổi qua miệng lò đất trước khi thu mẻ đan vào hộp ngọc."), "SIMILE_VI")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Đài sen sáu mươi năm kết một nhụy cong tựa hài đồng ngủ yên giữa đầm nước lạnh vùng sơn cốc."), "SIMILE_VI")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_en", "Alchemists preserve subtle flavour inside cold clay jars after sealing the furnace rim at dusk."), "UK_SPELLING")
        _expect_rule("pack_act10_treasures.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Người xưa từng đồn bảo vật này sánh ngang Chưởng Thiên Bình khi mở nắp hộp gỗ hương trong đêm tĩnh."), "NOVEL_IP")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Bạch Kim Hoa mọc sát vách đá lạnh mùa sương muối, thợ hái thảo phải dùng dao sừng cắt trước bình minh."), "TITLE_ECHO")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][0].__setitem__("lore_en", "Gatherers climb cold slate ridges before dawn frost turns pale stems brittle across iron seams!"), "EXCLAMATION")
        _expect_rule("pack_act10_pills.json", lambda d: d["entries"][0].__setitem__("lore_vi", "Đây là bí phương chân truyền của đan sư vùng núi lạnh, giữ lửa rơm suốt hai canh trước khi thu lò."), "GLOSSARY_C8")
        _expect_rule("pack_act10_formations.json", lambda d: d["entries"][1].__setitem__("lore_vi", "Thợ ở chợ luyện khí chôn bốn trụ đá xanh quanh bệ rèn để giữ lửa lò không tạt trong gió núi."), "GLOSSARY_C1")
        _expect_rule("pack_act10_herbs.json", lambda d: d["entries"][1].__setitem__("lore_en", d["entries"][0]["lore_en"]), "SNOWCLONE_WITHIN_PACK")

    print("SELF-TEST PASS: clean 4-pack + 29-polish fixture PASS + 27/27 negative rule checks verified.")
    return 0


# --- CLI Entrypoint -------------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Validate Act X craft & treasures staging packs.")
    ap.add_argument("packs", nargs="*", help="Explicit staging pack JSON path(s).")
    ap.add_argument("--pack", dest="pack_flags", action="append", default=[], help="Alias for explicit staging pack JSON path(s).")
    ap.add_argument("--all", action="store_true", help="Validate all 4 pack_act10_*.json files in staging dir.")
    ap.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    ap.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    ap.add_argument("--map-dir", type=Path, default=DEFAULT_MAP_DIR)
    ap.add_argument("--require-polish", action="store_true", help="Require complete 29-entry existing_polish coverage.")
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON report.")
    ap.add_argument("--self-test", action="store_true", help="Run built-in positive & negative self-tests.")
    args = ap.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir, args.map_dir)

    pack_paths: list[Path] = []
    if args.all:
        pack_paths = sorted(args.staging_dir.glob("pack_act10_*.json"))
    else:
        pack_paths = [Path(p) for p in (list(args.pack_flags) + list(args.packs))]

    ref = LiveCraftRef(args.data_dir, args.map_dir)
    report = validate_packs(pack_paths, ref, require_all_packs=args.all, require_polish=args.require_polish)

    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        status = "PASS" if report["ok"] else "FAIL"
        print(f"Act X Craft Validator: {status} ({report['errors']} errors, {report['warnings']} warnings)")
        for ps in report["packs"]:
            print(f"  - {ps['pack']} ({ps['domain']}): {ps['new_entries']} new, {ps['existing_polish']} polish, angles={ps['angles']}")
        for iss in report["issues"]:
            print(f"  [{iss['severity']}:{iss['rule']}] {iss['location']}: {iss['message']}")

    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
