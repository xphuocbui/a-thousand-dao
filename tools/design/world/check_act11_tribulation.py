#!/usr/bin/env python3
r"""Strict upfront staging-pack validator for Act XI: Heavenly Tribulation (Thiên Kiếp).

Validates staging packs under `design/world/depth/act11_thien_kiep/pack_step*_bosses.json`
against `PACK_SCHEMA.md`, `ENGINE_SPEC.md`, `RUBRIC_TRIBULATION.md`, `RUBRIC_PROSE.md`,
live `assets/data/*.json`, live `assets/data/l10n/{vi,en}/*.json`, and
`tools/l10n/lint_glossary.py` (Glossary C1-C10 with `check_c6_c8=True`).

Usage:
  python -I tools/design/world/check_act11_tribulation.py <pack.json ...>
  python -I tools/design/world/check_act11_tribulation.py --all
  python -I tools/design/world/check_act11_tribulation.py --all --json
  python -I tools/design/world/check_act11_tribulation.py --self-test
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
import json
import math
from pathlib import Path
import re
import sys
import tempfile
import unicodedata
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act11_thien_kiep"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

if str(L10N_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(L10N_TOOLS_DIR))

import lint_glossary  # noqa: E402

EPS = 1e-9

# --- Act XI Step & Schema Constants ---------------------------------------------------------------

PACK_SPECS: dict[str, dict[str, Any]] = {
    "pack_step1_na_bosses": {
        "step_id": "ket_dan_to_nguyen_anh",
        "from_realm": "ket_dan",
        "to_realm": "nguyen_anh",
        "wave_count": 2,
        "boss_count": 6,
        "per_kind_count": 2,
        "buff_source": "tribulation_tempered_na",
        "max_buff_w": 40.0,
        "min_reward_rarity": 3,
        "max_reward_rarity": 5,
    },
    "pack_step2_ht_bosses": {
        "step_id": "nguyen_anh_to_hoa_than",
        "from_realm": "nguyen_anh",
        "to_realm": "hoa_than",
        "wave_count": 3,
        "boss_count": 9,
        "per_kind_count": 3,
        "buff_source": "tribulation_tempered",
        "max_buff_w": 60.0,
        "min_reward_rarity": 4,
        "max_reward_rarity": 6,
    },
}

REQUIRED_TOP_KEYS = {"schema_version", "pack_id", "owner", "step", "bosses"}
REQUIRED_STEP_KEYS = {
    "id",
    "from_realm",
    "to_realm",
    "name_vi",
    "name_en",
    "lore_vi",
    "lore_en",
    "wave_count",
    "pool_ramp",
    "baseline_ref",
    "tempered_buff_w",
    "targets",
    "tempered_buff",
}
OPTIONAL_STEP_KEYS = {"bm_max", "rest_pulses", "pool_target"}
REQUIRED_TARGETS_KEYS = {
    "p_t_edge",
    "p_t_edge_tol",
    "p_t_edge_floor",
    "p_t_base",
    "p_t_base_tol",
    "harness_n",
}
REQUIRED_BUFF_KEYS = {"source", "label_vi", "label_en", "mods"}

REQUIRED_BOSS_KEYS = {
    "id",
    "name_vi",
    "name_en",
    "lore_vi",
    "lore_en",
    "tactical_note_vi",
    "tactical_note_en",
    "provisional",
    "steps",
    "weight",
    "main_kind",
    "boss_pool_mult",
    "off_estimate",
    "ehp_estimate",
    "off_shares",
    "resist",
    "build",
    "reward",
}
OPTIONAL_BOSS_KEYS: set[str] = set()

THREAT_KINDS = ("body", "qi", "soul")
VALID_DTYPES = {"phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light"}
VALID_COMBAT_ELEMENTS = {"", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"}
NON_EMPTY_COMBAT_ELEMENTS = VALID_COMBAT_ELEMENTS - {""}
CANONICAL_ITEM_ELEMENTS = {
    "moc", "hoa", "tho", "kim", "thuy",
    "phong", "huyet", "hu_khong", "loi", "am", "hon_don", "quang", "bang",
}

BUILD_FILE_KEYS = {
    "name", "realm", "layers", "n_body", "n_qi", "ward", "arts", "items",
    "modifiers", "purity", "effects", "counters", "states", "unmodelled",
    "wards", "reserved", "stack_eff", "stack_dur", "body", "divine_sense",
    "stage_mult", "tree_effects", "tree_lines_on_sheet", "counts", "stack_alias",
    "no_ward", "diagram_always", "pill", "tech_layers", "tech_effects", "meters",
    "companions", "bonus_slots", "max_companions", "phu_bao", "tags", "life",
    "free_slots", "prep_choices", "alt_arts", "chosen_tag",
}
FORBIDDEN_BUILD_KEYS = {"equiv_realm", "realm", "name", "resist"}
WARD_KEYS = {"model", "payload", "drain_base", "ws_base", "we", "layers", "block", "shield_prep_pts"}
BODY_KEYS = {"block", "resistance", "shield", "layers"}
ART_KEYS = {
    "lib", "id", "c_art", "cost_share", "cooldown", "element", "kind", "buff",
    "debuff", "c_heal", "qi_restore", "cleanse", "x", "_comment", "tags",
    "guards", "statuses", "split", "soul_pct", "soul_part", "bypass", "pool",
    "convert", "hp_cost", "charges", "group", "steps", "empower", "escape",
    "movements", "movement_counter", "is_talisman", "talisman_tier",
    "talisman_stock", "talisman_ward_s", "talisman_ward_dur",
    "talisman_cleanse_share", "talisman_cleanse_curses", "talisman_template",
    "talisman_free_slot", "talisman_cost_cd_mult", "free_slot_kind", "extra_elements",
}
SOUL_PART_MAX = 0.85

VALID_REWARD_KINDS = ("material", "treasure", "talisman", "pill", "herb", "artifact", "cong_phap")
NON_STACKABLE_REWARD_KINDS = {"treasure", "herb", "artifact", "cong_phap"}
REQUIRED_REWARD_KEYS = {"kind", "template", "qty", "rarity", "label_vi", "label_en"}
OPTIONAL_REWARD_KEYS = {"quality", "age", "grade", "tier", "element", "way_id"}
STACKABLE_QTY_BOUNDS: dict[str, tuple[int, int]] = {
    "material": (2, 6),
    "pill": (1, 3),
    "talisman": (1, 3),
}

# Length bounds (RUBRIC_PROSE.md §1)
CHAR_BOUNDS: dict[str, tuple[int, int]] = {
    "boss.name_vi": (6, 32),
    "boss.name_en": (8, 38),
    "boss.lore_vi": (70, 190),
    "boss.lore_en": (75, 210),
    "boss.tactical_note_vi": (35, 110),
    "boss.tactical_note_en": (40, 120),
    "step.name_vi": (10, 42),
    "step.name_en": (12, 48),
    "step.lore_vi": (70, 180),
    "step.lore_en": (75, 200),
    "buff.label_vi": (8, 36),
    "buff.label_en": (10, 42),
    "reward.label_vi": (1, 42),
    "reward.label_en": (1, 48),
}

WITHIN_STEP_JACCARD_WARN = 0.42
WITHIN_STEP_JACCARD_ERR = 0.50
CROSS_PACK_JACCARD_ERR = 0.55

# --- Compiled Regex Gates (RUBRIC_PROSE.md §7 & Glossary C1-C10) ----------------------------------

BOSS_ID_RE = re.compile(r"^tk_[a-z0-9_]+$")
HANZI_RE = re.compile(r"[\u4e00-\u9fff\u3400-\u4dbf]")
CONTROL_WS_RE = re.compile(r"[\r\n\t]")
DOUBLE_SPACE_RE = re.compile(r"  +")
PRINTF_RE = re.compile(r"(?<!%)%(?:\([a-z_]+\))?(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
TOKEN_BRACE_RE = re.compile(r"\{[^{}\n]*\}")
BBCODE_MD_RE = re.compile(r"\[/?(?:b|i|u|color|url|img|center|right|left)\b|\*\*|__|```", re.IGNORECASE)
EXCLAMATION_RE = re.compile(r"!")
EMOJI_RE = re.compile(r"[\U0001F300-\U0001FAFF\u2600-\u27BF]")

INLINE_BILINGUAL_VI_RE = re.compile(r"\([^)]*[A-Za-z]{3,}[^)]*\)")
INLINE_BILINGUAL_EN_RE = re.compile(
    r"\([^)]*[àáảãạăắằẳẵặâấầẩẫậđèéẻẽẹêếềểễệìíỉĩịòóỏõọôốồổỗộơớờởỡợùúủũụưứừửữựỳýỷỹỵ"
    r"ÀÁẢÃẠĂẮẰẲẴẶÂẤẦẨẪẬĐÈÉẺẼẸÊẾỀỂỄỆÌÍỈĨỊÒÓỎÕỌÔỐỒỔỖỘƠỚỜỞỠỢÙÚỦŨỤƯỨỪỬỮỰỲÝỶỸỴ][^)]*\)"
)
ASCII_QTY_RE = re.compile(r"(?:\s|^)x\s*\d+\b", re.IGNORECASE)

STAT_PCT_RE = re.compile(r"[+\-]\s*\d+(?:\.\d+)?\s*%|\b\d+(?:\.\d+)?\s*%")
STAT_VI_PCT_RE = re.compile(r"(?<!\w)(?:tăng|cộng|giảm)\s+\d+(?:\.\d+)?\s*%", re.IGNORECASE)
RAW_ID_LEAK_RE = re.compile(
    r"(?<!\w)("
    r"attack_pct|defense_pct|khi_huyet_pct|linh_luc_pct|than_thuc_pct|soul_res_pct|"
    r"body_shield_pct|ward_efficiency_pct|status_resist_pct|tam_ma_resist_pct|"
    r"boss_pool_mult|off_estimate|ehp_estimate|off_shares|main_kind|tempered_buff_w|"
    r"iron-spark|anchor-drop|forked-light|rolling-thunder|static-charge|heart-lamp-lance|"
    r"mind-thorn|bleeding-slash|binding-thrust|bone-turning-palm|drowning-palm"
    r")(?!\w)",
    re.IGNORECASE,
)

# Glossary extensions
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
    r"\b(?:taels?\s+of\s+silver|silver\s+(?:taels?|coins?|ingots?|pieces?|currency|fee|cost)|gold\s+coins?)\b",
    re.IGNORECASE,
)
SILVER_CURRENCY_VI_RE = re.compile(
    r"(?<!\w)(?:lạng\s+bạc|bạc\s+nén|nén\s+bạc|đồng\s+bạc|bạc\s+vụn|tiền\s+bạc|đồng\s+vàng)(?!\w)",
    re.IGNORECASE,
)

# Novel IP Banlist (RUBRIC_PROSE.md §2.1 & §7)
NOVEL_IP_RE = re.compile(
    r"(?<!\w)("
    r"hàn\s+lập|han\s+li|thanh\s+trúc|thiên\s+nam|loạn\s+tinh\s+hải|"
    r"phệ\s+kim\s+trùng|chưởng\s+thiên\s+bình|hư\s+thiên\s+đỉnh|"
    r"tịch\s+tà\s+thần\s+lôi|phong\s+lôi\s+sí|đại\s+diễn\s+quyết|"
    r"phạm\s+thánh|thanh\s+nguyên\s+kiếm\s+quyết|bắc\s+cực\s+nguyên\s+quang|"
    r"huyết\s+sắc\s+cấm\s+địa|lạc\s+vân\s+tông|hợp\s+hoan\s+tông|"
    r"vạn\s+niên\s+linh\s+nhũ|cửu\s+khúc\s+linh\s+sâm|huyết\s+luyện\s+thần\s+quang|"
    r"mặc\s+phủ|nam\s+cung\s+uyển|lệ\s+phi\s+vũ|nguyên\s+dao|"
    r"vương\s+lâm|mạnh\s+hạo|bạch\s+tiểu\s+thuần|tần\s+vũ|tiêu\s+viêm|"
    r"lâm\s+động|thạch\s+hạo|diệp\s+phàm|cửu\s+thiên\s+thập\s+địa|dị\s+hỏa|cổ\s+đế|đấu\s+khí"
    r")(?!\w)",
    re.IGNORECASE,
)

# Modern / Sci-Fi Banlist (RUBRIC_PROSE.md §2.2 & §7)
MODERNISM_EN_RE = re.compile(
    r"\b("
    r"overdrive|geothermal|high-voltage|voltage|amperage|watt|circuit|short-circuit|"
    r"plasma|electromagnetic|emp|laser|microwave|radar|sonar|frequency|"
    r"kinetic|thermal|thermodynamic|pressuri[sz]ed|pressure|calibrat\w*|"
    r"overload|overclock|battery|batteries|capacitor|static\s+charge|"
    r"chemical|chemicals|acidic?|radiation|radioactive|nuclear|shockwave|"
    r"missile|missiles|artillery|torpedo|audit\w*|budget|budgets|"
    r"clinic|clinics|canteen|canteens|laboratory|laboratories|molecule|molecular|"
    r"synthetic|dosage|dosages|metabolism|valve|valves|kerosene"
    r")\b",
    re.IGNORECASE,
)
MODERNISM_VI_RE = re.compile(
    r"(?<!\w)("
    r"quá\s+tải|địa\s+nhiệt|điện\s+áp|cao\s+áp|hiệu\s+điện\s+thế|mạch\s+điện|đoản\s+mạch|"
    r"tĩnh\s+điện|dòng\s+điện|xung\s+điện|từ\s+trường|tần\s+số|động\s+năng|nhiệt\s+năng|"
    r"áp\s+lực|áp\s+suất|hiệu\s+chuẩn|h[oó]a\s+chất|axit|phóng\s+xạ|hạt\s+nhân|"
    r"tên\s+lửa|pháo\s+kích|kiểm\s+toán|ngân\s+sách|phòng\s+khám|căng\s+tin|căn\s+tin|"
    r"phòng\s+thí\s+nghiệm|h[oó]a\s+học|liều\s+lượng|dầu\s+h[oỏ]a|bi\s+đông|tụt\s+áp|sụt\s+áp"
    r")(?!\w)",
    re.IGNORECASE,
)

# Western RPG / MMO Banlist (RUBRIC_PROSE.md §2.3 & §7)
RPG_CALQUE_EN_RE = re.compile(
    r"\b("
    r"dps|aoe|tank(?:ing|y)?|debuffs?|buffs?|procs?|proccing|meta|cooldowns?|mana|"
    r"hp|mp|atk|def|crit\s+rate|stat\s+boosts?|stat\s+stick|burst\s+window|nuke|"
    r"one-?shot|glass\s+cannon|kit(?:e|ing)|aggro|rng|cheese|farm(?:ing)?|grind|"
    r"enchant\w*|reagents?|health\s+potions?|mana\s+potions?|healing\s+potions?|"
    r"item\s+slots?|boss\s+fight|phase\s+2|enrage\s+timer|min-?max"
    r")\b",
    re.IGNORECASE,
)
RPG_CALQUE_VI_RE = re.compile(
    r"(?<!\w)("
    r"dps|aoe|tank|debuff|buff|proc|meta|hồi\s+chiêu|bình\s+máu|bình\s+mana|"
    r"cày\s+cuốc|đánh\s+trùm|lên\s+cấp|sát\s+thương\s+diện\s+rộng|phép\s+thuật|ma\s+pháp"
    r")(?!\w)",
    re.IGNORECASE,
)
LORE_RPG_VI_RE = re.compile(r"(?<!\w)(?:chỉ\s+số|ô\s+trang\s+bị)(?!\w)", re.IGNORECASE)

# Similes (RUBRIC_PROSE.md §2.4 & §7)
SIMILE_VI_RE = re.compile(
    r"(?<!\w)(?:tựa(?:\s+hồ)?|như\s+thể|giống\s+như(?:\s+thể)?|như\s+muốn)(?!\w)",
    re.IGNORECASE,
)
SIMILE_EN_RE = re.compile(r"\b(?:like\s+an?|as\s+if|as\s+though|resembling\s+an?)\b", re.IGNORECASE)

# Hype / Melodrama (RUBRIC_PROSE.md §2.4 & §7)
HYPE_EN_RE = re.compile(
    r"\b("
    r"legendary|devastating|unstoppable|terrifying|almighty|supreme|godlike|"
    r"earth-shattering|unmatched|fearsome|mythic|epic|miraculous|ultimate|"
    r"insane|overpowered|peerless|cataclysmic|apocalyptic|unimaginable"
    r")\b",
    re.IGNORECASE,
)
HYPE_VI_RE = re.compile(
    r"(?<!\w)("
    r"vô\s+địch|vô\s+song|kinh\s+thiên\s+động\s+địa|tuyệt\s+thế|bá\s+đạo|"
    r"thần\s+kỳ|kinh\s+khủng|khủng\s+khiếp|nghịch\s+thiên|chấn\s+động\s+thiên\s+địa|"
    r"huyền\s+thoại|tối\s+thượng|siêu\s+phàm|hủy\s+thiên\s+diệt\s+địa|khó\s+tưởng\s+tượng"
    r")(?!\w)",
    re.IGNORECASE,
)

# Clichés & Template Openers (RUBRIC_PROSE.md §2.4)
CLICHE_EN_RE = re.compile(
    r"\b(?:nods?\s+(?:warmly|slightly)|cold\s+smile|cannot\s+help\s+but|a\s+reminder\s+that|jade\s+slips?)\b",
    re.IGNORECASE,
)
CLICHE_VI_RE = re.compile(
    r"(?<!\w)(?:ngọc\s+giản|khẽ\s+gật\s+đầu|cười\s+lạnh|khóe\s+môi|khoé\s+môi|"
    r"mắt\s+lóe\s+hàn\s+quang|siết\s+chặt|trầm\s+mặc\s+hồi\s+lâu|khiến\s+người\s+đời\s+hiểu\s+ra\s+rằng)(?!\w)",
    re.IGNORECASE,
)
TEMPLATE_OPENER_VI_RE = re.compile(
    r"^(?:tương\s+truyền|đạo\s+thiên\s+kiếp\s+này|đạo\s+kiếp\s+lôi\s+này|tên\s+yêu\s+ma\s+này)\b",
    re.IGNORECASE,
)
TEMPLATE_OPENER_EN_RE = re.compile(
    r"^(?:legend\s+says|said\s+to\s+be|this\s+(?:tribulation|boss|bolt))\b",
    re.IGNORECASE,
)

# UK English Spelling (RUBRIC_PROSE.md §2.4 & §7)
UK_SPELLING_EN_RE = re.compile(
    r"\b("
    r"defence(?:s)?|offence(?:s)?|armour(?:s|ed|ing)?|vapour(?:s|ed|ing)?|"
    r"flavour(?:s|ed|ing)?|colour(?:s|ed|ing)?|grey(?:s|ed|ing|ish)?|"
    r"centre(?:s|d)?|stabilis\w+|catalys\w+|sulphur\w*|catalogue(?:s|d)?|"
    r"mould(?:s|ed|ing|y)?|honour(?:s|ed|ing)?|vigour|rumour(?:s|ed)?|savour(?:s|ed|ing)?"
    r")\b",
    re.IGNORECASE,
)

# Spatial / Environment Hallucination in tactical_note (RUBRIC_PROSE.md §2.4 & §7)
SPATIAL_ENV_EN_RE = re.compile(
    r"\b(?:keep\s+distance|kite|flank(?:ing)?|melee\s+range|close\s+the\s+gap|"
    r"step\s+back|dodge\s+sideways|high\s+ground|standing\s+on|mountain\s+vein|"
    r"terrain|biome|weather)\b",
    re.IGNORECASE,
)
SPATIAL_ENV_VI_RE = re.compile(
    r"(?<!\w)(?:giữ\s+khoảng\s+cách|áp\s+sát\s+tầm\s+gần|đánh\s+tầm\s+xa|"
    r"địa\s+hình|thời\s+tiết|đứng\s+trên\s+cao|lùi\s+lại)(?!\w)",
    re.IGNORECASE,
)

# Raw W budget leak in tempered_buff.label
BUFF_W_LEAK_RE = re.compile(r"\b\d+\s*W\b|\[.*W\]", re.IGNORECASE)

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


# --- Live Data Reference Loader -------------------------------------------------------------------


class LiveTribulationRef:
    """Loads live rules, combat library/effects/engine, realms, item registries & L10n names."""

    def __init__(self, data_dir: Path = DEFAULT_DATA_DIR) -> None:
        self.data_dir = data_dir
        self.rules: dict[str, Any] = self._load("tribulation_rules.json")
        self.stat_weights: dict[str, float] = {
            str(k): float(v) for k, v in self.rules.get("stat_power_weights", {}).items()
        }
        self.band_min: float = float(self.rules.get("band_min", 0.10))
        self.band_max: float = float(self.rules.get("band_max", 0.35))
        self.stall_time: float = float(self.rules.get("stall_time", 60.0))
        self.soul_share_max: float = float(self.rules.get("soul_share_max", 0.50))
        self.kind_share_max: float = float(self.rules.get("kind_share_max", 0.50))
        self.m_cap: float = float(self.rules.get("m_cap", 10.0))
        self.global_bm_max: float = float(self.rules.get("bm_max", 1.5))

        # Realms
        realms_doc = self._load("cultivation_realms.json")
        self.realm_indices: dict[str, int] = {}
        for idx, r in enumerate(realms_doc.get("realms", [])):
            if isinstance(r, dict) and r.get("id"):
                self.realm_indices[str(r["id"])] = idx
        self.max_realm_idx: int = max(0, len(self.realm_indices) - 1) if self.realm_indices else 4

        # Combat library, effects, engine constants
        lib_doc = self._load("combat_library.json")
        self.lib_arts: dict[str, dict[str, Any]] = {
            str(k): v for k, v in lib_doc.get("arts", {}).items() if isinstance(v, dict)
        }
        eff_doc = self._load("combat_effects.json")
        self.effects: set[str] = (
            {str(k) for k in eff_doc.get("effects", {}).keys()}
            if isinstance(eff_doc.get("effects"), dict)
            else set()
        )
        eng_doc = self._load("combat_engine.json")
        self.cooldown_min: float = float(eng_doc.get("K", {}).get("cooldown_min", 0.5))
        cm = eng_doc.get("CHARACTER_MODS", {})
        self.combat_mod_keys: set[str] = (
            set(str(k) for k in cm.get("passive", {}).keys())
            | set(str(k) for k in cm.get("static", []))
        )
        self.effect_events: set[str] = (
            set(str(e) for e in eng_doc.get("EVENTS", []))
            | set(str(k) for k in eng_doc.get("EVENT_ALIAS", {}).keys())
        )
        self.effect_actions: set[str] = set(str(a) for a in eng_doc.get("ACTIONS", []))
        self.effect_mod_keys: set[str] = set(str(m) for m in eng_doc.get("MOD_KEYS", []))

        # Rarity ladder
        rar_doc = self._load("items_rarity.json")
        self.rarity_max: int = int(rar_doc.get("rarity_max", 6))
        self.kind_offset: dict[str, int] = {
            str(k): int(v) for k, v in rar_doc.get("kind_offset", {}).items()
        }
        self.pill_band_edges: list[float] = [
            float(x) for x in rar_doc.get("pill_band_edges", [20, 150, 1500, 8000, 60000])
        ]

        # Item registries
        self.materials: dict[str, dict[str, Any]] = self._index_list("items_materials.json", "materials")
        self.treasures: dict[str, dict[str, Any]] = self._index_list("items_treasures.json", "treasures")
        self.talismans: dict[str, dict[str, Any]] = self._index_list("crafting_talismans.json", "talismans")
        self.recipes: dict[str, dict[str, Any]] = self._index_list("items_recipes.json", "recipes")
        self.herbs: dict[str, dict[str, Any]] = self._index_list("items_herbs.json", "herbs")
        self.artifact_bases: dict[str, dict[str, Any]] = self._index_list("items_artifacts.json", "bases")
        self.named_items: dict[str, dict[str, Any]] = self._index_list("items_named.json", "named")
        self.cong_phap: dict[str, dict[str, Any]] = self._index_list("items_cong_phap.json", "templates")
        self.cong_phap_tiers: dict[str, int] = {}
        for t in self._load("items_cong_phap.json").get("tiers", []):
            if isinstance(t, dict) and t.get("id"):
                self.cong_phap_tiers[str(t["id"])] = int(t.get("rank", 0))

        # Canonical L10n item names for reward.label_vi / label_en truth check
        self.item_l10n: dict[str, dict[str, dict[str, str]]] = {"vi": {}, "en": {}}
        for loc in ("vi", "en"):
            for dom in (
                "items_materials",
                "items_treasures",
                "crafting_talismans",
                "items_recipes",
                "items_herbs",
                "items_artifacts",
                "items_named",
                "items_cong_phap",
            ):
                recs = self._load(f"l10n/{loc}/{dom}.json").get("records", {})
                if isinstance(recs, dict):
                    self.item_l10n[loc][dom] = {
                        str(k): str(v.get("name", ""))
                        for k, v in recs.items()
                        if isinstance(v, dict) and v.get("name")
                    }
                else:
                    self.item_l10n[loc][dom] = {}

        # Glossary exemptions
        g = self._load("glossary.json")
        self.exemptions: dict[str, list[str]] = (
            g.get("exemptions", {})
            if isinstance(g, dict) and isinstance(g.get("exemptions"), dict)
            else {}
        )

    def _load(self, rel_path: str) -> dict[str, Any]:
        p = self.data_dir / rel_path
        if not p.exists():
            return {}
        return json.loads(p.read_text(encoding="utf-8"))

    def _index_list(self, rel_path: str, list_key: str) -> dict[str, dict[str, Any]]:
        doc = self._load(rel_path)
        out: dict[str, dict[str, Any]] = {}
        for item in doc.get(list_key, []):
            if isinstance(item, dict) and item.get("id"):
                out[str(item["id"])] = item
        return out

    def reward_template_exists(self, kind: str, tpl: str) -> bool:
        if kind == "material":
            return tpl in self.materials
        if kind == "treasure":
            return tpl in self.treasures
        if kind == "talisman":
            return tpl in self.talismans
        if kind == "pill":
            return tpl in self.recipes
        if kind == "herb":
            return tpl in self.herbs
        if kind == "artifact":
            return tpl in self.artifact_bases or tpl in self.named_items
        if kind == "cong_phap":
            return tpl in self.cong_phap
        return False

    def canonical_reward_name(self, kind: str, tpl: str, loc: str) -> str | None:
        dom_map = {
            "material": ("items_materials",),
            "treasure": ("items_treasures",),
            "talisman": ("crafting_talismans",),
            "pill": ("items_recipes",),
            "herb": ("items_herbs",),
            "artifact": ("items_named", "items_artifacts"),
            "cong_phap": ("items_cong_phap",),
        }
        for dom in dom_map.get(kind, ()):
            hit = self.item_l10n.get(loc, {}).get(dom, {}).get(tpl)
            if hit:
                return hit
        return None

    def expected_reward_rarity(self, rew: dict[str, Any], dest_realm_idx: int) -> int | None:
        """Exact mirror of src/gameplay/items/item_rarity.gd:ItemRarity.of()."""
        kind = str(rew.get("kind", ""))
        tpl = str(rew.get("template", ""))
        offset = self.kind_offset.get(kind, 0)
        rank = 1
        if kind == "herb":
            rec = self.herbs.get(tpl)
            if not rec:
                return None
            rank = int(rec.get("rarity", 1))
        elif kind == "material":
            rec = self.materials.get(tpl)
            if not rec:
                return None
            rank = int(rec.get("rarity", 1))
        elif kind == "treasure":
            rec = self.treasures.get(tpl)
            if not rec:
                return None
            rank = int(rec.get("rarity", 4))
        elif kind == "pill":
            rec = self.recipes.get(tpl)
            if not rec:
                return None
            price = float(rec.get("price", 1))
            for edge in self.pill_band_edges:
                if price > edge:
                    rank += 1
        elif kind == "talisman":
            td = self.talismans.get(tpl)
            if not td:
                return None
            if str(td.get("tier_mode", "")) == "fixed" and td.get("fixed_tier") is not None:
                tier = int(td["fixed_tier"])
            else:
                tier = int(rew.get("tier", dest_realm_idx))
            rank = max(0, min(tier, self.max_realm_idx))
        elif kind == "artifact":
            if tpl in self.named_items:
                rank = int(self.named_items[tpl].get("grade", rew.get("grade", 3)))
            elif tpl in self.artifact_bases:
                rank = int(rew.get("grade", 3))
            else:
                return None
        elif kind == "cong_phap":
            rec = self.cong_phap.get(tpl)
            if not rec:
                return None
            t_raw = rec.get("tier", 0)
            if isinstance(t_raw, int):
                rank = t_raw
            else:
                rank = self.cong_phap_tiers.get(str(t_raw), 0)
        else:
            return None
        return max(1, min(rank + offset, self.rarity_max))


# --- Text & Similarity Helpers --------------------------------------------------------------------


def _is_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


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


# --- Prose & L10n Validation ----------------------------------------------------------------------


def _check_text(
    text: Any,
    lang: str,
    bound_key: str,
    loc: str,
    ref: LiveTribulationRef,
    issues: list[Issue],
    *,
    is_lore: bool = False,
    is_tactical: bool = False,
    is_label_or_name: bool = False,
    is_buff_label: bool = False,
    own_title: str = "",
) -> str:
    if not isinstance(text, str) or not text.strip():
        issues.append(Issue("ERROR", "EMPTY_TEXT", loc, "Must be a non-empty string."))
        return ""
    if text != text.strip():
        issues.append(Issue("ERROR", "EDGE_WHITESPACE", loc, "Leading or trailing whitespace forbidden."))
    if DOUBLE_SPACE_RE.search(text):
        issues.append(Issue("ERROR", "DOUBLE_SPACE", loc, "Consecutive spaces forbidden."))
    if unicodedata.normalize("NFC", text) != text:
        issues.append(Issue("ERROR", "NON_NFC", loc, "String is not UTF-8 NFC normalized."))
    if CONTROL_WS_RE.search(text):
        issues.append(Issue("ERROR", "CONTROL_WS", loc, "Newlines/tabs forbidden in single-line fields."))
    if HANZI_RE.search(text):
        issues.append(Issue("ERROR", "HANZI_FORBIDDEN", loc, "CJK/Hanzi characters forbidden in vi/en text."))
    if EMOJI_RE.search(text):
        issues.append(Issue("ERROR", "EMOJI_FORBIDDEN", loc, "Emojis/uncovered symbols forbidden (tofu risk)."))
    if TOKEN_BRACE_RE.search(text):
        issues.append(Issue("ERROR", "TOKEN_FORBIDDEN", loc, "Unresolved {token} placeholder forbidden."))
    if PRINTF_RE.search(text):
        issues.append(Issue("ERROR", "PRINTF_FORBIDDEN", loc, "Positional printf specifier forbidden (run_l10n_ci)."))
    if BBCODE_MD_RE.search(text):
        issues.append(Issue("ERROR", "MARKUP_FORBIDDEN", loc, "BBCode or Markdown markup forbidden."))
    if EXCLAMATION_RE.search(text):
        issues.append(Issue("ERROR", "EXCLAMATION", loc, "Exclamation mark '!' forbidden."))

    lo, hi = CHAR_BOUNDS[bound_key]
    if len(text) < lo or len(text) > hi:
        issues.append(Issue("ERROR", "TEXT_LENGTH", loc, f"Length {len(text)} outside [{lo}, {hi}] ({bound_key})."))

    # Inline bilingual mix guard
    if is_label_or_name:
        if lang == "vi" and INLINE_BILINGUAL_VI_RE.search(text):
            issues.append(Issue("ERROR", "INLINE_BILINGUAL", loc, f"Inline English parenthetical forbidden in VI: {text!r}."))
        if lang == "en" and INLINE_BILINGUAL_EN_RE.search(text):
            issues.append(Issue("ERROR", "INLINE_BILINGUAL", loc, f"Inline Vietnamese parenthetical forbidden in EN: {text!r}."))

    if is_buff_label and BUFF_W_LEAK_RE.search(text):
        issues.append(Issue("ERROR", "BUFF_W_LEAK", loc, f"Raw W budget text forbidden inside tempered_buff.label: {text!r}."))

    # Glossary CI C1-C10 (check_c6_c8=True)
    for gv in lint_glossary.check_text_rules(text, loc, ref.exemptions, check_c6_c8=True):
        issues.append(Issue("ERROR", f"GLOSSARY_{gv.rule}", loc, gv.message))

    # Extended Glossary & Currency checks
    if lang == "vi":
        if ARTIFACT_LUYEN_KHI_VI_RE.search(text):
            issues.append(Issue("ERROR", "GLOSSARY_C1", loc, "Use Luyện Bảo/Khí Đạo instead of Luyện Khí for artifact craft."))
        if SILVER_CURRENCY_VI_RE.search(text):
            issues.append(Issue("ERROR", "CURRENCY_VI", loc, "Silver/gold mortal currency forbidden (use linh thạch)."))
    else:
        if DAO_ORIGIN_RE.search(text):
            issues.append(Issue("ERROR", "GLOSSARY_C4", loc, "Use 'Dao Source', never 'Dao Origin'."))
        if GOLDEN_CORE_EN_RE.search(text):
            issues.append(Issue("ERROR", "GLOSSARY_C2", loc, "Use 'Core Formation', never 'Golden Core'."))
        m_hv = BARE_HV_REALM_EN_RE.search(text)
        if m_hv:
            issues.append(Issue("ERROR", "BARE_HV_REALM_EN", loc, f"Bare Hán-Việt realm {m_hv.group(0)!r} forbidden in EN."))
        if SILVER_CURRENCY_EN_RE.search(text):
            issues.append(Issue("ERROR", "CURRENCY_EN", loc, "Silver/gold mortal currency forbidden (use Spirit Stones)."))

    # Raw ID leak
    m_raw = RAW_ID_LEAK_RE.search(text)
    if m_raw:
        issues.append(Issue("ERROR", "RAW_ID_LEAK", loc, f"Raw internal ID {m_raw.group(0)!r} leaked into player prose."))

    # Banlists
    m_ip = NOVEL_IP_RE.search(text)
    if m_ip:
        issues.append(Issue("ERROR", "NOVEL_IP", loc, f"Forbidden novel-IP term {m_ip.group(0)!r}."))

    if lang == "en":
        m_mod = MODERNISM_EN_RE.search(text)
        if m_mod:
            issues.append(Issue("ERROR", "MODERNISM_EN", loc, f"Modern/sci-fi term {m_mod.group(0)!r} forbidden."))
        m_rpg = RPG_CALQUE_EN_RE.search(text)
        if m_rpg:
            issues.append(Issue("ERROR", "RPG_CALQUE_EN", loc, f"Western-RPG/MMO term {m_rpg.group(0)!r} forbidden."))
        m_sim = SIMILE_EN_RE.search(text)
        if m_sim:
            issues.append(Issue("ERROR", "SIMILE_EN", loc, f"Simile {m_sim.group(0)!r} forbidden."))
        m_hyp = HYPE_EN_RE.search(text)
        if m_hyp:
            issues.append(Issue("ERROR", "HYPE_EN", loc, f"Hype/melodrama word {m_hyp.group(0)!r} forbidden."))
        m_uk = UK_SPELLING_EN_RE.search(text)
        if m_uk:
            issues.append(Issue("ERROR", "UK_SPELLING", loc, f"UK spelling {m_uk.group(0)!r} forbidden (use US English)."))
        if is_lore:
            m_cl = CLICHE_EN_RE.search(text)
            if m_cl:
                issues.append(Issue("ERROR", "CLICHE_EN", loc, f"Cliché {m_cl.group(0)!r} forbidden in lore."))
            m_op = TEMPLATE_OPENER_EN_RE.search(text)
            if m_op:
                issues.append(Issue("ERROR", "TEMPLATE_OPENER_EN", loc, f"Stock template opener {m_op.group(0)!r} forbidden in lore."))
        if is_tactical:
            m_sp = SPATIAL_ENV_EN_RE.search(text)
            if m_sp:
                issues.append(Issue("ERROR", "SPATIAL_ENV_TACTICAL", loc, f"Spatial/environment combat claim {m_sp.group(0)!r} forbidden."))
    else:
        m_mod = MODERNISM_VI_RE.search(text)
        if m_mod:
            issues.append(Issue("ERROR", "MODERNISM_VI", loc, f"Modern/sci-fi term {m_mod.group(0)!r} forbidden."))
        m_rpg = RPG_CALQUE_VI_RE.search(text)
        if m_rpg:
            issues.append(Issue("ERROR", "RPG_CALQUE_VI", loc, f"Western-RPG/MMO term {m_rpg.group(0)!r} forbidden."))
        m_sim = SIMILE_VI_RE.search(text)
        if m_sim:
            issues.append(Issue("ERROR", "SIMILE_VI", loc, f"Simile {m_sim.group(0)!r} forbidden."))
        m_hyp = HYPE_VI_RE.search(text)
        if m_hyp:
            issues.append(Issue("ERROR", "HYPE_VI", loc, f"Hype/melodrama word {m_hyp.group(0)!r} forbidden."))
        if is_lore:
            m_cl = CLICHE_VI_RE.search(text)
            if m_cl:
                issues.append(Issue("ERROR", "CLICHE_VI", loc, f"Cliché {m_cl.group(0)!r} forbidden in lore."))
            m_lr = LORE_RPG_VI_RE.search(text)
            if m_lr:
                issues.append(Issue("ERROR", "RPG_CALQUE_VI", loc, f"Gamey term {m_lr.group(0)!r} forbidden in lore."))
            m_op = TEMPLATE_OPENER_VI_RE.search(text)
            if m_op:
                issues.append(Issue("ERROR", "TEMPLATE_OPENER_VI", loc, f"Stock template opener {m_op.group(0)!r} forbidden in lore."))
        if is_tactical:
            m_sp = SPATIAL_ENV_VI_RE.search(text)
            if m_sp:
                issues.append(Issue("ERROR", "SPATIAL_ENV_TACTICAL", loc, f"Spatial/environment combat claim {m_sp.group(0)!r} forbidden."))

    if is_lore:
        if STAT_PCT_RE.search(text) or (lang == "vi" and STAT_VI_PCT_RE.search(text)):
            issues.append(Issue("ERROR", "STAT_PARROT_LORE", loc, "Raw percentage/stat-parroting forbidden in lore."))
        if own_title and len(own_title.strip()) >= 4 and own_title.strip().lower() in text.lower():
            issues.append(Issue("ERROR", "TITLE_ECHO", loc, f"Lore must not echo its own title {own_title!r}."))

    return text


def _check_pair(
    vi_val: Any,
    en_val: Any,
    bound_prefix: str,
    loc: str,
    ref: LiveTribulationRef,
    issues: list[Issue],
    *,
    is_lore: bool = False,
    is_tactical: bool = False,
    is_label_or_name: bool = False,
    is_buff_label: bool = False,
    own_title_vi: str = "",
    own_title_en: str = "",
) -> tuple[str, str]:
    sv = _check_text(
        vi_val, "vi", f"{bound_prefix}_vi", f"{loc}_vi", ref, issues,
        is_lore=is_lore, is_tactical=is_tactical, is_label_or_name=is_label_or_name,
        is_buff_label=is_buff_label, own_title=own_title_vi,
    )
    se = _check_text(
        en_val, "en", f"{bound_prefix}_en", f"{loc}_en", ref, issues,
        is_lore=is_lore, is_tactical=is_tactical, is_label_or_name=is_label_or_name,
        is_buff_label=is_buff_label, own_title=own_title_en,
    )
    if sv and se and sv.strip().lower() == se.strip().lower():
        issues.append(Issue("ERROR", "VI_EN_IDENTICAL", loc, f"VI and EN strings must not be identical ({sv!r})."))
    return sv, se


# --- Build & Reward Validation --------------------------------------------------------------------


def _validate_build(
    build: Any, bid: str, loc: str, ref: LiveTribulationRef, issues: list[Issue]
) -> tuple[tuple[str, ...], tuple[str, ...]]:
    """Validates boss build dict; returns (sorted_lib_arts, sorted_effects)."""
    if not isinstance(build, dict) or not build:
        issues.append(Issue("ERROR", "BUILD_MISSING", loc, "Boss 'build' must be a non-empty object."))
        return (), ()

    for fk in FORBIDDEN_BUILD_KEYS:
        if fk in build:
            issues.append(Issue("ERROR", "BUILD_FORBIDDEN_KEY", f"{loc}.{fk}", f"Key {fk!r} forbidden inside build (injected by compile_boss or belongs at top level)."))

    unknown_bk = sorted(set(build.keys()) - BUILD_FILE_KEYS - FORBIDDEN_BUILD_KEYS)
    if unknown_bk:
        issues.append(Issue("ERROR", "BUILD_UNKNOWN_KEY", loc, f"Unknown BuildFileCompiler keys: {unknown_bk}."))

    # layers
    layers = build.get("layers")
    if not isinstance(layers, list) or len(layers) != 5 or not all(_is_num(x) and float(x) >= 0.0 for x in layers):
        issues.append(Issue("ERROR", "BUILD_LAYERS", f"{loc}.layers", "build.layers must be an array of 5 non-negative numbers."))

    # n_body, n_qi
    for pk in ("n_body", "n_qi"):
        pv = build.get(pk)
        if not _is_num(pv) or float(pv) <= 0.0:
            issues.append(Issue("ERROR", "BUILD_POOLS", f"{loc}.{pk}", f"build.{pk} must be a positive number."))

    # ward
    if "ward" in build:
        w = build["ward"]
        if not isinstance(w, dict):
            issues.append(Issue("ERROR", "BUILD_WARD", f"{loc}.ward", "build.ward must be an object."))
        else:
            bad_wk = sorted(set(w.keys()) - WARD_KEYS)
            if bad_wk:
                issues.append(Issue("ERROR", "BUILD_WARD_KEY", f"{loc}.ward", f"Unknown ward keys: {bad_wk}."))

    # body
    if "body" in build:
        bd = build["body"]
        if not isinstance(bd, dict):
            issues.append(Issue("ERROR", "BUILD_BODY", f"{loc}.body", "build.body must be an object."))
        else:
            bad_bk = sorted(set(bd.keys()) - BODY_KEYS)
            if bad_bk:
                issues.append(Issue("ERROR", "BUILD_BODY_KEY", f"{loc}.body", f"Unknown body keys: {bad_bk}."))

    # purity
    if "purity" in build:
        pur = build["purity"]
        if not isinstance(pur, dict):
            issues.append(Issue("ERROR", "BUILD_PURITY", f"{loc}.purity", "build.purity must be an object."))
        else:
            for ek, ev in pur.items():
                if ek not in NON_EMPTY_COMBAT_ELEMENTS:
                    issues.append(Issue("ERROR", "BUILD_PURITY_ELEMENT", f"{loc}.purity.{ek}", f"Unknown combat element {ek!r} (valid: {sorted(NON_EMPTY_COMBAT_ELEMENTS)})."))
                if not _is_num(ev) or float(ev) < 0.0:
                    issues.append(Issue("ERROR", "BUILD_PURITY_VALUE", f"{loc}.purity.{ek}", "Purity value must be >= 0."))

    # divine_sense, stage_mult
    if "divine_sense" in build and (not _is_num(build["divine_sense"]) or float(build["divine_sense"]) <= 0.0):
        issues.append(Issue("ERROR", "BUILD_DIVINE_SENSE", f"{loc}.divine_sense", "divine_sense must be > 0."))
    if "stage_mult" in build and (not _is_num(build["stage_mult"]) or float(build["stage_mult"]) <= 0.0):
        issues.append(Issue("ERROR", "BUILD_STAGE_MULT", f"{loc}.stage_mult", "stage_mult must be > 0."))

    # effects (supports both live combat_effects.json string IDs and inline FightCore EffectDicts per BUILD_SPEC §1)
    eff_ids: list[str] = []
    if "effects" in build:
        effs = build["effects"]
        if not isinstance(effs, list):
            issues.append(Issue("ERROR", "BUILD_EFFECTS", f"{loc}.effects", "build.effects must be a list of effect IDs or inline EffectDicts."))
        else:
            seen_ef: set[str] = set()
            for idx, ef in enumerate(effs):
                eloc = f"{loc}.effects[{idx}]"
                if isinstance(ef, str):
                    if not ef:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_TYPE", eloc, "Effect string entry must be non-empty."))
                        continue
                    if ef not in ref.effects:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_UNKNOWN", eloc, f"Unknown combat effect {ef!r} not in combat_effects.json."))
                    ef_id = ef
                elif isinstance(ef, dict):
                    ef_id = str(ef.get("id", ""))
                    if not ef_id:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_DICT_ID", eloc, "Inline EffectDict must declare a non-empty string 'id'."))
                    ev_on = str(ef.get("on", ""))
                    if not ev_on or (ref.effect_events and ev_on not in ref.effect_events):
                        issues.append(Issue("ERROR", "BUILD_EFFECT_EVENT", eloc, f"Inline EffectDict 'on'={ev_on!r} not in combat_engine.json EVENTS."))
                    do_list = ef.get("do")
                    if not isinstance(do_list, list) or not do_list:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_DO", eloc, "Inline EffectDict 'do' must be a non-empty list of actions."))
                    else:
                        for ai, act in enumerate(do_list):
                            if not isinstance(act, dict) or not act:
                                issues.append(Issue("ERROR", "BUILD_EFFECT_ACTION", f"{eloc}.do[{ai}]", "Action must be a non-empty object."))
                                continue
                            if ref.effect_actions:
                                unknown_acts = sorted(k for k in act.keys() if k not in ref.effect_actions and not str(k).startswith("_"))
                                if unknown_acts:
                                    issues.append(Issue("ERROR", "BUILD_EFFECT_ACTION_UNKNOWN", f"{eloc}.do[{ai}]", f"Unknown FightCore action key(s): {unknown_acts}."))
                            if isinstance(act.get("mod"), dict) and ref.effect_mod_keys:
                                bad_mk = sorted(k for k in act["mod"].keys() if k not in ref.effect_mod_keys)
                                if bad_mk:
                                    issues.append(Issue("ERROR", "BUILD_EFFECT_MOD_KEY", f"{eloc}.do[{ai}].mod", f"Unknown FightCore MOD_KEYS: {bad_mk}."))
                else:
                    issues.append(Issue("ERROR", "BUILD_EFFECT_TYPE", eloc, "Effect entry must be a string ID or inline EffectDict object."))
                    continue
                if ef_id:
                    if ef_id in seen_ef:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_DUP", eloc, f"Duplicate combat effect {ef_id!r} on boss {bid}."))
                    seen_ef.add(ef_id)
                    eff_ids.append(ef_id)

    for named_eff_key in ("tech_effects", "tree_effects"):
        if named_eff_key in build:
            ne = build[named_eff_key]
            if not isinstance(ne, list):
                issues.append(Issue("ERROR", "BUILD_EFFECTS", f"{loc}.{named_eff_key}", f"{named_eff_key} must be a list of strings."))
            else:
                for idx, ef in enumerate(ne):
                    if not isinstance(ef, str) or ef not in ref.effects:
                        issues.append(Issue("ERROR", "BUILD_EFFECT_UNKNOWN", f"{loc}.{named_eff_key}[{idx}]", f"Unknown combat effect {ef!r} not in combat_effects.json."))

    if "counters" in build:
        ctrs = build["counters"]
        if not isinstance(ctrs, list) or any(not isinstance(c, dict) or not str(c.get("id", "")) for c in ctrs):
            issues.append(Issue("ERROR", "BUILD_COUNTERS", f"{loc}.counters", "build.counters must be a list of objects with non-empty 'id'."))
    if "states" in build:
        sts = build["states"]
        if not isinstance(sts, list) or any(not isinstance(s, dict) or not str(s.get("id", "")) for s in sts):
            issues.append(Issue("ERROR", "BUILD_STATES", f"{loc}.states", "build.states must be a list of objects with non-empty 'id'."))

    # modifiers
    if "modifiers" in build:
        mods = build["modifiers"]
        if not isinstance(mods, list):
            issues.append(Issue("ERROR", "BUILD_MODIFIERS", f"{loc}.modifiers", "build.modifiers must be a list."))
        else:
            for idx, m in enumerate(mods):
                if not isinstance(m, dict):
                    issues.append(Issue("ERROR", "BUILD_MODIFIER_ITEM", f"{loc}.modifiers[{idx}]", "Modifier must be an object."))
                    continue
                mk = str(m.get("key", ""))
                if ref.combat_mod_keys and mk not in ref.combat_mod_keys:
                    issues.append(Issue("ERROR", "BUILD_MODIFIER_KEY", f"{loc}.modifiers[{idx}]", f"Unknown combat modifier key {mk!r}."))
                if not _is_num(m.get("value")):
                    issues.append(Issue("ERROR", "BUILD_MODIFIER_VAL", f"{loc}.modifiers[{idx}]", "Modifier value must be numeric."))

    # arts (AC-TK-73)
    lib_art_ids: list[str] = []
    raw_arts = build.get("arts")
    if not isinstance(raw_arts, list) or len(raw_arts) < 2 or len(raw_arts) > 5:
        n = len(raw_arts) if isinstance(raw_arts, list) else -1
        issues.append(Issue("ERROR", "BOSS_ARTS_COUNT", f"{loc}.arts", f"Boss arts count {n} must be in 2..5 (AC-TK-73)."))
        return (), tuple(sorted(eff_ids))

    seen_arts: set[str] = set()
    for idx, a in enumerate(raw_arts):
        aloc = f"{loc}.arts[{idx}]"
        if not isinstance(a, dict):
            issues.append(Issue("ERROR", "BOSS_ART_TYPE", aloc, "Art entry must be an object."))
            continue
        bad_ak = sorted(set(a.keys()) - ART_KEYS)
        if bad_ak:
            issues.append(Issue("ERROR", "BOSS_ART_UNKNOWN_KEY", aloc, f"Unknown art keys: {bad_ak}."))
        if "lib" in a:
            aid = str(a["lib"])
            if aid not in ref.lib_arts:
                issues.append(Issue("ERROR", "BOSS_ART_NOT_FOUND", aloc, f"Library art {aid!r} not found in combat_library.json."))
                continue
            if aid in seen_arts:
                issues.append(Issue("ERROR", "BOSS_ART_DUP_SELF", aloc, f"Duplicate art {aid!r} on the same boss {bid}."))
            seen_arts.add(aid)
            lib_art_ids.append(aid)
            src = ref.lib_arts[aid]
            esc = float(a.get("escape", src.get("escape", 0.0)))
            tags = set(str(t) for t in (src.get("tags", []) or [])) | set(str(t) for t in (a.get("tags", []) or []))
            if esc > 0.0 or "escape" in tags:
                issues.append(Issue("ERROR", "BOSS_ESCAPE_ART", aloc, f"Escape art {aid!r} (escape={esc}, tags={sorted(tags)}) forbidden on tribulation bosses (AC-TK-73)."))
            cd = float(a.get("cooldown", src.get("cooldown", 1.0)))
            if cd < ref.cooldown_min - EPS:
                issues.append(Issue("ERROR", "BOSS_ART_COOLDOWN", aloc, f"Art {aid!r} cooldown {cd:.3f} below cooldown_min {ref.cooldown_min:.2f}."))
            sp = float(a.get("soul_part", src.get("soul_part", 0.0)))
            if sp > SOUL_PART_MAX + EPS:
                issues.append(Issue("ERROR", "BOSS_ART_SOUL_PART", aloc, f"Art {aid!r} soul_part {sp:.3f} exceeds {SOUL_PART_MAX:.2f}."))
            req = src.get("requires")
            if isinstance(req, dict) and req.get("root_has"):
                req_els = req["root_has"] if isinstance(req["root_has"], list) else [req["root_has"]]
                pur_dict = build.get("purity", {}) if isinstance(build.get("purity"), dict) else {}
                for rel in req_els:
                    if str(rel) not in pur_dict or float(pur_dict.get(str(rel), 0.0)) <= 0.0:
                        issues.append(Issue("ERROR", "BOSS_ART_REQUIRES_PURITY", aloc, f"Art {aid!r} requires purity.{rel} > 0 (BUILD_SPEC §1.2)."))
        else:
            inline_tags = set(str(t) for t in (a.get("tags", []) or []))
            if float(a.get("escape", 0.0)) > 0.0 or "escape" in inline_tags:
                issues.append(Issue("ERROR", "BOSS_ESCAPE_ART", aloc, "Inline escape art forbidden on tribulation bosses (AC-TK-73)."))
            if "cooldown" in a and (not _is_num(a["cooldown"]) or float(a["cooldown"]) < ref.cooldown_min - EPS):
                issues.append(Issue("ERROR", "BOSS_ART_COOLDOWN", aloc, f"Inline art cooldown below cooldown_min {ref.cooldown_min:.2f}."))
            if float(a.get("c_art", 0.0)) < 0.0:
                issues.append(Issue("ERROR", "BOSS_ART_CART", aloc, "Inline art negative c_art."))
            cs = float(a.get("cost_share", 0.0))
            if cs < 0.0 or cs > 1.0:
                issues.append(Issue("ERROR", "BOSS_ART_COST", aloc, "Inline art cost_share outside [0, 1]."))
            if float(a.get("soul_part", 0.0)) > SOUL_PART_MAX + EPS:
                issues.append(Issue("ERROR", "BOSS_ART_SOUL_PART", aloc, f"Inline art soul_part exceeds {SOUL_PART_MAX:.2f}."))
            if int(a.get("charges", 1)) < 1:
                issues.append(Issue("ERROR", "BOSS_ART_CHARGES", aloc, "Inline art charges must be >= 1."))
            el = str(a.get("element", ""))
            if el not in VALID_COMBAT_ELEMENTS:
                issues.append(Issue("ERROR", "BOSS_ART_ELEMENT", aloc, f"Inline art unknown element {el!r}."))
            ak = str(a.get("kind", "phys"))
            if ak not in ("phys", "elem"):
                issues.append(Issue("ERROR", "BOSS_ART_KIND", aloc, f"Inline art kind {ak!r} must be 'phys' or 'elem'."))

    return tuple(sorted(lib_art_ids)), tuple(sorted(eff_ids))


def _validate_reward(
    rew: Any,
    bid: str,
    loc: str,
    spec: dict[str, Any],
    dest_realm_idx: int,
    ref: LiveTribulationRef,
    issues: list[Issue],
) -> tuple[str, str]:
    """Validates boss reward dict; returns (kind, template)."""
    if not isinstance(rew, dict) or not rew:
        issues.append(Issue("ERROR", "REWARD_MISSING", loc, "Boss reward must be a non-empty object (AC-TK-78)."))
        return "", ""

    missing_rk = sorted(REQUIRED_REWARD_KEYS - set(rew.keys()))
    if missing_rk:
        issues.append(Issue("ERROR", "REWARD_MISSING_KEYS", loc, f"Missing reward keys: {missing_rk}."))
    extra_rk = sorted(set(rew.keys()) - REQUIRED_REWARD_KEYS - OPTIONAL_REWARD_KEYS)
    if extra_rk:
        issues.append(Issue("ERROR", "REWARD_UNKNOWN_KEYS", loc, f"Unknown reward keys: {extra_rk}."))

    kind = str(rew.get("kind", ""))
    tpl = str(rew.get("template", ""))
    if kind not in VALID_REWARD_KINDS or (ref.kind_offset and kind not in ref.kind_offset):
        issues.append(Issue("ERROR", "REWARD_KIND", f"{loc}.kind", f"Invalid reward kind {kind!r} (valid: {list(VALID_REWARD_KINDS)})."))
        return kind, tpl

    if not tpl or not ref.reward_template_exists(kind, tpl):
        issues.append(Issue("ERROR", "REWARD_TEMPLATE", f"{loc}.template", f"Unknown {kind} template {tpl!r} not found in live item registries (AC-TK-78)."))
        return kind, tpl

    # Guard against world-unique named artifact collision (RUBRIC_TRIBULATION G4.5)
    if kind == "artifact" and tpl in ref.named_items and bool(ref.named_items[tpl].get("unique", False)):
        issues.append(Issue("ERROR", "REWARD_UNIQUE_NAMED_COLLISION", f"{loc}.template", f"World-unique named artifact {tpl!r} forbidden as tribulation reward (collision risk)."))

    # Qty checks
    qty = rew.get("qty")
    if not _is_int(qty) or qty < 1:
        issues.append(Issue("ERROR", "REWARD_QTY", f"{loc}.qty", f"Reward qty {qty!r} must be integer >= 1."))
        qty_i = 1
    else:
        qty_i = qty
        if kind in NON_STACKABLE_REWARD_KINDS and qty_i != 1:
            issues.append(Issue("ERROR", "REWARD_NONSTACKABLE_QTY", f"{loc}.qty", f"Non-stackable reward kind {kind!r} MUST have qty == 1 (got {qty_i})."))
        elif kind in STACKABLE_QTY_BOUNDS:
            lo_q, hi_q = STACKABLE_QTY_BOUNDS[kind]
            if qty_i > hi_q:
                issues.append(Issue("ERROR", "REWARD_QTY_CAP", f"{loc}.qty", f"Stackable {kind} qty {qty_i} exceeds cap {hi_q}."))
            elif qty_i < lo_q:
                issues.append(Issue("WARN", "REWARD_QTY_LOW", f"{loc}.qty", f"Stackable {kind} qty {qty_i} below recommended minimum {lo_q}."))

    # Optional field type checks
    if "quality" in rew and (not _is_int(rew["quality"]) or not (0 <= rew["quality"] <= 3)):
        issues.append(Issue("ERROR", "REWARD_QUALITY", f"{loc}.quality", "Pill quality must be int in 0..3."))
    if "age" in rew and (not _is_num(rew["age"]) or float(rew["age"]) <= 0.0):
        issues.append(Issue("ERROR", "REWARD_AGE", f"{loc}.age", "Herb age must be > 0."))
    if "grade" in rew and (not _is_int(rew["grade"]) or not (0 <= rew["grade"] <= 4)):
        issues.append(Issue("ERROR", "REWARD_GRADE", f"{loc}.grade", "Artifact grade must be int in 0..4."))
    if "tier" in rew and (not _is_int(rew["tier"]) or not (0 <= rew["tier"] <= ref.max_realm_idx)):
        issues.append(Issue("ERROR", "REWARD_TIER", f"{loc}.tier", f"Reward tier must be int in 0..{ref.max_realm_idx}."))
    if "element" in rew and str(rew["element"]) not in (CANONICAL_ITEM_ELEMENTS | {""}):
        issues.append(Issue("ERROR", "REWARD_ELEMENT", f"{loc}.element", f"Unknown item element {rew['element']!r}."))

    # Rarity truthfulness & step tier bounds (RUBRIC_TRIBULATION G4.2 & G4.3)
    rar = rew.get("rarity")
    if not _is_int(rar) or rar < 1 or rar > ref.rarity_max:
        issues.append(Issue("ERROR", "REWARD_RARITY_RANGE", f"{loc}.rarity", f"Reward rarity {rar!r} outside 1..{ref.rarity_max}."))
    else:
        exp_rar = ref.expected_reward_rarity(rew, dest_realm_idx)
        if exp_rar is not None and rar != exp_rar:
            issues.append(
                Issue(
                    "ERROR",
                    "REWARD_RARITY_MISMATCH",
                    f"{loc}.rarity",
                    f"Declared rarity {rar} disagrees with live ItemRarity.of()={exp_rar} for {kind}:{tpl}.",
                )
            )
        lo_r, hi_r = spec["min_reward_rarity"], spec["max_reward_rarity"]
        if rar < lo_r or rar > hi_r:
            issues.append(
                Issue(
                    "ERROR",
                    "REWARD_STEP_RARITY_BAND",
                    f"{loc}.rarity",
                    f"Reward rarity {rar} outside step {spec['step_id']} band [{lo_r}, {hi_r}] (G4.3).",
                )
            )

    # Bilingual label checks & canonical L10n truth check (RUBRIC_PROSE §1, §4, §7.7)
    l_vi, l_en = _check_pair(
        rew.get("label_vi"),
        rew.get("label_en"),
        "reward.label",
        f"{loc}.label",
        ref,
        issues,
        is_label_or_name=True,
    )
    for lang, lbl in (("vi", l_vi), ("en", l_en)):
        if not lbl:
            continue
        if ASCII_QTY_RE.search(lbl):
            issues.append(Issue("ERROR", "REWARD_ASCII_X", f"{loc}.label_{lang}", f"Use Unicode '×' instead of ASCII 'x' in {lbl!r}."))
        if qty_i == 1 and ("×1" in lbl or "× 1" in lbl):
            issues.append(Issue("ERROR", "REWARD_SPURIOUS_X1", f"{loc}.label_{lang}", f"Omit '×1' suffix when qty == 1 ({lbl!r})."))
        canon = ref.canonical_reward_name(kind, tpl, lang)
        if canon:
            expected_lbl = f"{canon} ×{qty_i}" if qty_i > 1 else canon
            if lbl != expected_lbl:
                issues.append(
                    Issue(
                        "ERROR",
                        "REWARD_LABEL_CANON",
                        f"{loc}.label_{lang}",
                        f"Expected canonical L10n reward label {expected_lbl!r}, got {lbl!r}.",
                    )
                )

    return kind, tpl


# --- Pack & Cross-Pack Validation -----------------------------------------------------------------


def validate_packs(
    pack_paths: list[Path],
    ref: LiveTribulationRef,
    *,
    require_all_packs: bool = False,
) -> dict[str, Any]:
    issues: list[Issue] = []
    summaries: list[dict[str, Any]] = []
    seen_pack_ids: set[str] = set()
    global_boss_ids: dict[str, str] = {}
    global_art_sets: dict[tuple[str, ...], str] = {}
    all_lore_tokens: list[tuple[str, str, set[str], set[str]]] = []  # (pack_id, bid, vi_toks, en_toks)

    if not pack_paths:
        issues.append(Issue("ERROR", "NO_PACKS", "cli", "No staging pack JSON files provided or found."))

    for p in pack_paths:
        ploc = p.name
        if not p.exists():
            issues.append(Issue("ERROR", "FILE_MISSING", str(p), "Staging pack file does not exist."))
            continue
        raw_bytes = p.read_bytes()
        if raw_bytes.startswith(b"\xef\xbb\xbf"):
            issues.append(Issue("ERROR", "UTF8_BOM", ploc, "UTF-8 BOM forbidden."))
        if b"\r\n" in raw_bytes:
            issues.append(Issue("ERROR", "CRLF_FORBIDDEN", ploc, "CRLF line endings forbidden; use LF."))
        try:
            raw_text = raw_bytes.decode("utf-8")
        except UnicodeDecodeError as exc:
            issues.append(Issue("ERROR", "UTF8_DECODE", ploc, f"Invalid UTF-8: {exc}"))
            continue
        if unicodedata.normalize("NFC", raw_text) != raw_text:
            issues.append(Issue("ERROR", "FILE_NON_NFC", ploc, "File content is not UTF-8 NFC normalized."))
        if not raw_text.endswith("\n"):
            issues.append(Issue("WARN", "TRAILING_NEWLINE", ploc, "File should end with a single trailing LF."))
        try:
            doc = json.loads(raw_text)
        except json.JSONDecodeError as exc:
            issues.append(Issue("ERROR", "JSON_PARSE", ploc, f"Invalid JSON: {exc}"))
            continue

        if not isinstance(doc, dict):
            issues.append(Issue("ERROR", "TOP_TYPE", ploc, "Top-level JSON must be an object."))
            continue

        missing_top = sorted(REQUIRED_TOP_KEYS - set(doc.keys()))
        extra_top = sorted(set(doc.keys()) - REQUIRED_TOP_KEYS)
        if missing_top:
            issues.append(Issue("ERROR", "TOP_MISSING_KEYS", ploc, f"Missing top-level keys: {missing_top}."))
        if extra_top:
            issues.append(Issue("ERROR", "TOP_UNKNOWN_KEYS", ploc, f"Unknown top-level keys: {extra_top}."))

        if doc.get("schema_version") != 1 or isinstance(doc.get("schema_version"), bool):
            issues.append(Issue("ERROR", "SCHEMA_VERSION", ploc, "schema_version must be integer 1."))

        pack_id = str(doc.get("pack_id", ""))
        if pack_id != p.stem:
            issues.append(Issue("ERROR", "PACK_ID_MISMATCH", ploc, f"pack_id {pack_id!r} must match filename stem {p.stem!r}."))
        if pack_id not in PACK_SPECS:
            issues.append(Issue("ERROR", "PACK_ID_UNKNOWN", ploc, f"Unknown pack_id {pack_id!r} (expected one of {sorted(PACK_SPECS)})."))
            continue
        if pack_id in seen_pack_ids:
            issues.append(Issue("ERROR", "PACK_ID_DUP", ploc, f"Duplicate pack_id {pack_id!r}."))
        seen_pack_ids.add(pack_id)

        owner = doc.get("owner")
        if not isinstance(owner, str) or not owner.strip():
            issues.append(Issue("ERROR", "OWNER_MISSING", ploc, "Top-level 'owner' must be a non-empty string."))

        spec = PACK_SPECS[pack_id]
        step = doc.get("step")
        bosses = doc.get("bosses")

        # --- Validate Step ---
        step_id = spec["step_id"]
        s_waves = spec["wave_count"]
        s_ramp = 1.5
        s_bm_max = ref.global_bm_max
        s_ref_off = 1500.0
        s_ref_ehp = 9400.0
        s_buff_w = spec["max_buff_w"]
        dest_realm_idx = ref.realm_indices.get(spec["to_realm"], 4)

        if not isinstance(step, dict):
            issues.append(Issue("ERROR", "STEP_TYPE", f"{ploc}:step", "step must be an object."))
        else:
            sloc = f"{ploc}:step"
            miss_sk = sorted(REQUIRED_STEP_KEYS - set(step.keys()))
            extra_sk = sorted(set(step.keys()) - REQUIRED_STEP_KEYS - OPTIONAL_STEP_KEYS)
            if miss_sk:
                issues.append(Issue("ERROR", "STEP_MISSING_KEYS", sloc, f"Missing step keys: {miss_sk}."))
            if extra_sk:
                issues.append(Issue("ERROR", "STEP_UNKNOWN_KEYS", sloc, f"Unknown step keys: {extra_sk}."))

            if str(step.get("id", "")) != spec["step_id"]:
                issues.append(Issue("ERROR", "STEP_ID", f"{sloc}.id", f"Expected step.id={spec['step_id']!r}, got {step.get('id')!r}."))
            fr = str(step.get("from_realm", ""))
            tr = str(step.get("to_realm", ""))
            if fr != spec["from_realm"]:
                issues.append(Issue("ERROR", "STEP_FROM_REALM", f"{sloc}.from_realm", f"Expected {spec['from_realm']!r}, got {fr!r}."))
            if tr != spec["to_realm"]:
                issues.append(Issue("ERROR", "STEP_TO_REALM", f"{sloc}.to_realm", f"Expected {spec['to_realm']!r}, got {tr!r}."))
            if fr in ref.realm_indices and tr in ref.realm_indices:
                if ref.realm_indices[tr] != ref.realm_indices[fr] + 1:
                    issues.append(Issue("ERROR", "STEP_REALM_ORDER", sloc, f"to_realm {tr!r} must be immediately after from_realm {fr!r}."))
                dest_realm_idx = ref.realm_indices[tr]

            s_name_vi, s_name_en = _check_pair(
                step.get("name_vi"), step.get("name_en"), "step.name", f"{sloc}.name", ref, issues,
                is_label_or_name=True,
            )
            _check_pair(
                step.get("lore_vi"), step.get("lore_en"), "step.lore", f"{sloc}.lore", ref, issues,
                is_lore=True, own_title_vi=s_name_vi, own_title_en=s_name_en,
            )

            wc = step.get("wave_count")
            if not _is_int(wc) or wc != spec["wave_count"]:
                issues.append(Issue("ERROR", "STEP_WAVE_COUNT", f"{sloc}.wave_count", f"Expected wave_count={spec['wave_count']}, got {wc!r}."))
            else:
                s_waves = wc

            pr = step.get("pool_ramp")
            if not _is_num(pr) or float(pr) < 1.0 - EPS:
                issues.append(Issue("ERROR", "STEP_POOL_RAMP", f"{sloc}.pool_ramp", f"pool_ramp {pr!r} must be >= 1.0 (AC-TK-69)."))
            else:
                s_ramp = float(pr)

            if "bm_max" in step:
                bm = step["bm_max"]
                if not _is_num(bm) or float(bm) < 1.0 - EPS:
                    issues.append(Issue("ERROR", "STEP_BM_MAX", f"{sloc}.bm_max", f"bm_max {bm!r} must be >= 1.0 (AC-TK-68)."))
                else:
                    s_bm_max = float(bm)
            else:
                s_bm_max = min(ref.global_bm_max, s_ramp)

            if s_bm_max > s_ramp + EPS:
                issues.append(Issue("ERROR", "STEP_BM_EXCEEDS_RAMP", sloc, f"bm_max {s_bm_max:.4f} exceeds pool_ramp {s_ramp:.4f} (AC-TK-68)."))
            last_mult = s_bm_max * (s_ramp ** max(0, s_waves - 1))
            if last_mult > ref.m_cap + EPS:
                issues.append(Issue("ERROR", "STEP_RAMP_CAP", sloc, f"bm_max * pool_ramp^({s_waves}-1) = {last_mult:.4f} exceeds m_cap {ref.m_cap:.4f} (AC-TK-69)."))

            if "rest_pulses" in step and (not _is_int(step["rest_pulses"]) or step["rest_pulses"] < 0):
                issues.append(Issue("ERROR", "STEP_REST_PULSES", f"{sloc}.rest_pulses", "rest_pulses must be int >= 0."))
            if "pool_target" in step and (not _is_int(step["pool_target"]) or step["pool_target"] < s_waves):
                issues.append(Issue("ERROR", "STEP_POOL_TARGET", f"{sloc}.pool_target", f"pool_target must be int >= {s_waves}."))

            bref = step.get("baseline_ref")
            if not isinstance(bref, dict) or set(bref.keys()) != {"off", "ehp"} or not _is_num(bref.get("off")) or not _is_num(bref.get("ehp")) or float(bref["off"]) <= 0.0 or float(bref["ehp"]) <= 0.0:
                issues.append(Issue("ERROR", "STEP_BASELINE_REF", f"{sloc}.baseline_ref", "baseline_ref must be {off: >0, ehp: >0}."))
            else:
                s_ref_off = float(bref["off"])
                s_ref_ehp = float(bref["ehp"])

            tbw = step.get("tempered_buff_w")
            if not _is_num(tbw) or float(tbw) <= 0.0 or float(tbw) > spec["max_buff_w"] + EPS:
                issues.append(Issue("ERROR", "STEP_BUFF_W_BUDGET", f"{sloc}.tempered_buff_w", f"tempered_buff_w {tbw!r} must be in (0, {spec['max_buff_w']}]."))
            else:
                s_buff_w = float(tbw)

            tgs = step.get("targets")
            if not isinstance(tgs, dict) or set(tgs.keys()) != REQUIRED_TARGETS_KEYS:
                issues.append(Issue("ERROR", "STEP_TARGETS_KEYS", f"{sloc}.targets", f"targets must have exact keys {sorted(REQUIRED_TARGETS_KEYS)}."))
            else:
                pe = tgs.get("p_t_edge")
                pet = tgs.get("p_t_edge_tol")
                pef = tgs.get("p_t_edge_floor")
                pb = tgs.get("p_t_base")
                pbt = tgs.get("p_t_base_tol")
                hn = tgs.get("harness_n")
                if not all(_is_num(x) for x in (pe, pet, pef, pb, pbt)) or not _is_int(hn):
                    issues.append(Issue("ERROR", "STEP_TARGETS_TYPE", f"{sloc}.targets", "targets fields must be numeric (harness_n int)."))
                else:
                    if not (0.0 < float(pb) < float(pe) <= 1.0) or not (0.0 < float(pef) <= float(pe)) or float(pet) <= 0.0 or float(pbt) <= 0.0 or hn < 2000:
                        issues.append(Issue("ERROR", "STEP_TARGETS_RANGE", f"{sloc}.targets", "targets probability bounds invalid or harness_n < 2000."))

            tb = step.get("tempered_buff")
            if not isinstance(tb, dict) or set(tb.keys()) != REQUIRED_BUFF_KEYS:
                issues.append(Issue("ERROR", "BUFF_SCHEMA", f"{sloc}.tempered_buff", f"tempered_buff must have exact keys {sorted(REQUIRED_BUFF_KEYS)}."))
            else:
                if str(tb.get("source", "")) != spec["buff_source"]:
                    issues.append(Issue("ERROR", "BUFF_SOURCE", f"{sloc}.tempered_buff.source", f"Expected locked source {spec['buff_source']!r}, got {tb.get('source')!r} (ENGINE_SPEC §1.2)."))
                _check_pair(
                    tb.get("label_vi"), tb.get("label_en"), "buff.label", f"{sloc}.tempered_buff.label", ref, issues,
                    is_label_or_name=True, is_buff_label=True,
                )
                mods = tb.get("mods")
                if not isinstance(mods, list) or not mods:
                    issues.append(Issue("ERROR", "BUFF_MODS_EMPTY", f"{sloc}.tempered_buff.mods", "tempered_buff.mods must be a non-empty list."))
                else:
                    total_w = 0.0
                    for mi, m in enumerate(mods):
                        mloc = f"{sloc}.tempered_buff.mods[{mi}]"
                        if not isinstance(m, dict) or set(m.keys()) != {"stat", "value"}:
                            issues.append(Issue("ERROR", "BUFF_MOD_SHAPE", mloc, "Each mod must have exact keys {'stat', 'value'}."))
                            continue
                        st = str(m["stat"])
                        val = m["value"]
                        if not _is_num(val) or float(val) <= 0.0:
                            issues.append(Issue("ERROR", "BUFF_MOD_VALUE", mloc, f"Mod value for {st!r} must be > 0 (AC-TK-79)."))
                            continue
                        if st not in ref.stat_weights or ref.stat_weights[st] <= 0.0:
                            issues.append(Issue("ERROR", "BUFF_MOD_STAT", mloc, f"Unknown stat key {st!r} not in stat_power_weights (AC-TK-79)."))
                            continue
                        total_w += float(val) * ref.stat_weights[st]
                    if total_w > s_buff_w + EPS:
                        issues.append(Issue("ERROR", "BUFF_W_OVER_BUDGET", f"{sloc}.tempered_buff", f"Total buff weight {total_w:.4f} W exceeds step budget {s_buff_w:.4f} W (AC-TK-79)."))

        # --- Validate Bosses ---
        if not isinstance(bosses, list):
            issues.append(Issue("ERROR", "BOSSES_TYPE", f"{ploc}:bosses", "bosses must be an array."))
            continue
        if len(bosses) != spec["boss_count"]:
            issues.append(Issue("ERROR", "BOSSES_COUNT", f"{ploc}:bosses", f"Expected exactly {spec['boss_count']} bosses for {pack_id}, got {len(bosses)}."))

        ref_f = s_ref_off * s_ref_ehp
        kind_counts: Counter[str] = Counter()
        kind_weights: defaultdict[str, float] = defaultdict(float)
        total_weight = 0.0
        step_rewards_seen: dict[tuple[str, str], str] = {}
        step_reward_kinds: set[str] = set()
        step_boss_kits: list[tuple[str, set[str], set[str], set[str]]] = []  # (bid, arts, effs, res_keys)
        step_lore_rows: list[tuple[str, set[str], set[str]]] = []
        openers_vi: Counter[str] = Counter()
        openers_en: Counter[str] = Counter()

        for bi, b in enumerate(bosses):
            if not isinstance(b, dict):
                issues.append(Issue("ERROR", "BOSS_TYPE", f"{ploc}:bosses[{bi}]", "Boss entry must be an object."))
                continue
            bid = str(b.get("id", f"<idx:{bi}>"))
            bloc = f"{ploc}:{bid}"

            if "equiv_realm" in b:
                issues.append(Issue("ERROR", "BOSS_EQUIV_REALM", bloc, "equiv_realm key is strictly forbidden (AC-TK-74)."))

            miss_bk = sorted(REQUIRED_BOSS_KEYS - set(b.keys()))
            extra_bk = sorted(set(b.keys()) - REQUIRED_BOSS_KEYS - OPTIONAL_BOSS_KEYS - {"equiv_realm"})
            if miss_bk:
                issues.append(Issue("ERROR", "BOSS_MISSING_KEYS", bloc, f"Missing boss keys: {miss_bk}."))
            if extra_bk:
                issues.append(Issue("ERROR", "BOSS_UNKNOWN_KEYS", bloc, f"Unknown boss keys: {extra_bk}."))

            if not BOSS_ID_RE.match(bid):
                issues.append(Issue("ERROR", "BOSS_ID_FORMAT", bloc, f"Boss id {bid!r} must match ^tk_[a-z0-9_]+$."))
            elif bid in global_boss_ids:
                issues.append(Issue("ERROR", "BOSS_ID_DUP", bloc, f"Duplicate boss id {bid!r} (already defined in {global_boss_ids[bid]})."))
            else:
                global_boss_ids[bid] = pack_id

            if b.get("provisional") is not False:
                issues.append(Issue("ERROR", "BOSS_PROVISIONAL", f"{bloc}.provisional", f"Boss provisional must be boolean false (got {b.get('provisional')!r})."))

            b_steps = b.get("steps")
            if not isinstance(b_steps, list) or b_steps != [step_id]:
                issues.append(Issue("ERROR", "BOSS_STEPS", f"{bloc}.steps", f"Boss steps must equal {[step_id]!r}, got {b_steps!r}."))

            # Bilingual text checks
            n_vi, n_en = _check_pair(
                b.get("name_vi"), b.get("name_en"), "boss.name", f"{bloc}.name", ref, issues,
                is_label_or_name=True,
            )
            l_vi, l_en = _check_pair(
                b.get("lore_vi"), b.get("lore_en"), "boss.lore", f"{bloc}.lore", ref, issues,
                is_lore=True, own_title_vi=n_vi, own_title_en=n_en,
            )
            _check_pair(
                b.get("tactical_note_vi"), b.get("tactical_note_en"), "boss.tactical_note", f"{bloc}.tactical_note",
                ref, issues, is_tactical=True,
            )

            if l_vi and l_en:
                tok_vi = _content_tokens(l_vi, "vi")
                tok_en = _content_tokens(l_en, "en")
                step_lore_rows.append((bid, tok_vi, tok_en))
                all_lore_tokens.append((pack_id, bid, tok_vi, tok_en))
                ov = _three_word_opener(l_vi)
                oe = _three_word_opener(l_en)
                if ov:
                    openers_vi[ov] += 1
                if oe:
                    openers_en[oe] += 1

            # Weight & multiplier
            w = b.get("weight")
            if not _is_num(w) or float(w) <= 0.0:
                issues.append(Issue("ERROR", "BOSS_WEIGHT", f"{bloc}.weight", f"weight {w!r} must be > 0 (AC-TK-75)."))
                wf = 0.0
            else:
                wf = float(w)
            total_weight += wf

            mult = b.get("boss_pool_mult")
            if not _is_num(mult) or float(mult) < 1.0 - EPS or float(mult) > s_bm_max + EPS:
                issues.append(Issue("ERROR", "BOSS_POOL_MULT", f"{bloc}.boss_pool_mult", f"boss_pool_mult {mult!r} outside [1.0, {s_bm_max:.4f}] (AC-TK-68)."))
                mf = 1.0
            else:
                mf = float(mult)

            # Power band & kill time (AC-TK-70, AC-TK-71)
            off_e = b.get("off_estimate")
            ehp_e = b.get("ehp_estimate")
            if not _is_num(off_e) or float(off_e) <= 0.0 or not _is_num(ehp_e) or float(ehp_e) <= 0.0:
                issues.append(Issue("ERROR", "BOSS_ESTIMATES", bloc, "off_estimate and ehp_estimate must be > 0."))
            else:
                off_f = float(off_e)
                ehp_f = float(ehp_e)
                r_b = (off_f * ehp_f) / ref_f if ref_f > 0.0 else 0.0
                if r_b < ref.band_min - EPS or r_b > ref.band_max + EPS:
                    issues.append(
                        Issue(
                            "ERROR",
                            "BOSS_POWER_BAND",
                            bloc,
                            f"r_b={r_b:.5f} outside [{ref.band_min:.2f}, {ref.band_max:.2f}] against step baseline_ref (AC-TK-70).",
                        )
                    )
                m_eff_last = min(ref.m_cap, mf * (s_ramp ** max(0, s_waves - 1)))
                kill_t = (ehp_f * m_eff_last) / s_ref_off if s_ref_off > 0.0 else math.inf
                if kill_t > ref.stall_time + EPS:
                    issues.append(
                        Issue(
                            "ERROR",
                            "BOSS_STALL_TIME",
                            bloc,
                            f"Last-wave kill_t={kill_t:.2f} s exceeds stall_time {ref.stall_time:.1f} s (AC-TK-71).",
                        )
                    )

            # main_kind & off_shares (AC-TK-72, AC-TK-77)
            mk = str(b.get("main_kind", ""))
            shares = b.get("off_shares")
            if mk not in THREAT_KINDS:
                issues.append(Issue("ERROR", "BOSS_MAIN_KIND", f"{bloc}.main_kind", f"main_kind {mk!r} must be one of {list(THREAT_KINDS)}."))
            else:
                kind_counts[mk] += 1
                kind_weights[mk] += wf

            if not isinstance(shares, dict) or set(shares.keys()) != set(THREAT_KINDS):
                issues.append(Issue("ERROR", "BOSS_OFF_SHARES_SCHEMA", f"{bloc}.off_shares", "off_shares must have exact keys {body, qi, soul}."))
            elif not all(_is_num(shares[k]) and 0.0 <= float(shares[k]) <= 1.0 for k in THREAT_KINDS):
                issues.append(Issue("ERROR", "BOSS_OFF_SHARES_RANGE", f"{bloc}.off_shares", "off_shares values must be in [0.0, 1.0]."))
            else:
                s_sum = sum(float(shares[k]) for k in THREAT_KINDS)
                if abs(s_sum - 1.0) > 0.01 + EPS:
                    issues.append(Issue("ERROR", "BOSS_OFF_SHARES_SUM", f"{bloc}.off_shares", f"off_shares sum {s_sum:.4f} must be 1.00 ± 0.01."))
                soul_s = float(shares["soul"])
                if soul_s > ref.soul_share_max + EPS:
                    issues.append(Issue("ERROR", "BOSS_SOUL_SHARE", f"{bloc}.off_shares.soul", f"soul share {soul_s:.4f} exceeds soul_share_max {ref.soul_share_max:.2f} (AC-TK-72)."))
                if mk in THREAT_KINDS:
                    mk_val = float(shares[mk])
                    max_val = max(float(shares[k]) for k in THREAT_KINDS)
                    if mk_val <= 0.0 or mk_val + EPS < max_val:
                        issues.append(Issue("ERROR", "BOSS_MAIN_KIND_MISMATCH", bloc, f"main_kind {mk!r} ({mk_val:.4f}) is not largest off_shares ({max_val:.4f}) (AC-TK-77)."))

            # resist
            res = b.get("resist")
            res_keys: set[str] = set()
            if not isinstance(res, dict):
                issues.append(Issue("ERROR", "BOSS_RESIST_TYPE", f"{bloc}.resist", "resist must be an object."))
            else:
                for rk, rv in res.items():
                    if rk not in VALID_DTYPES:
                        issues.append(Issue("ERROR", "BOSS_RESIST_DTYPE", f"{bloc}.resist.{rk}", f"Unknown resist dtype {rk!r} (valid: {sorted(VALID_DTYPES)})."))
                    elif not _is_num(rv) or float(rv) < -100.0 or float(rv) >= 90.0:
                        issues.append(Issue("ERROR", "BOSS_RESIST_VALUE", f"{bloc}.resist.{rk}", f"Resist value {rv!r} outside [-100, 90) (no immunity walls)."))
                    res_keys.add(str(rk))

            # build
            art_tuple, eff_tuple = _validate_build(b.get("build"), bid, f"{bloc}.build", ref, issues)
            if art_tuple:
                if art_tuple in global_art_sets:
                    issues.append(
                        Issue(
                            "ERROR",
                            "BOSS_IDENTICAL_ARTS",
                            bloc,
                            f"Boss {bid} shares an identical art set {list(art_tuple)} with {global_art_sets[art_tuple]} (G1.2).",
                        )
                    )
                else:
                    global_art_sets[art_tuple] = bid
                step_boss_kits.append((bid, set(art_tuple), set(eff_tuple), res_keys))

            # reward
            r_kind, r_tpl = _validate_reward(b.get("reward"), bid, f"{bloc}.reward", spec, dest_realm_idx, ref, issues)
            if r_kind and r_tpl:
                step_reward_kinds.add(r_kind)
                rk_pair = (r_kind, r_tpl)
                if rk_pair in step_rewards_seen:
                    issues.append(
                        Issue(
                            "ERROR",
                            "REWARD_DUPLICATE_IN_STEP",
                            f"{bloc}.reward",
                            f"Duplicate reward ({r_kind}, {r_tpl}) in {step_id} (already used by {step_rewards_seen[rk_pair]}) (G4.1).",
                        )
                    )
                else:
                    step_rewards_seen[rk_pair] = bid

        # --- Step-Level Coverage, Anti-Clone, Diversity & Anti-Snowclone ---
        for tk in THREAT_KINDS:
            if kind_counts[tk] != spec["per_kind_count"]:
                issues.append(
                    Issue(
                        "ERROR",
                        "STEP_KIND_SPLIT",
                        ploc,
                        f"Expected {spec['per_kind_count']} bosses with main_kind={tk!r}, got {kind_counts[tk]} (G1.1).",
                    )
                )
            if total_weight > 0.0:
                share = kind_weights[tk] / total_weight
                if share > ref.kind_share_max + EPS:
                    issues.append(
                        Issue(
                            "ERROR",
                            "STEP_KIND_WEIGHT_SHARE",
                            ploc,
                            f"main_kind {tk!r} weight share {share:.4f} exceeds kind_share_max {ref.kind_share_max:.2f} (AC-TK-77).",
                        )
                    )
                elif share > 0.40 + EPS:
                    issues.append(
                        Issue(
                            "WARN",
                            "STEP_KIND_WEIGHT_SKEW",
                            ploc,
                            f"main_kind {tk!r} weight share {share:.4f} exceeds ideal 0.40 balance band (target 33.3%).",
                        )
                    )

        if len(step_reward_kinds) < 3:
            issues.append(
                Issue(
                    "ERROR",
                    "REWARD_KIND_DIVERSITY",
                    ploc,
                    f"Step {step_id} uses only {len(step_reward_kinds)} reward kind(s) ({sorted(step_reward_kinds)}); require >= 3 (G4.4).",
                )
            )

        # Intra-step kit overlap (G1.2)
        for i in range(len(step_boss_kits)):
            bid_a, arts_a, effs_a, res_a = step_boss_kits[i]
            for j in range(i + 1, len(step_boss_kits)):
                bid_b, arts_b, effs_b, res_b = step_boss_kits[j]
                shared = sorted(arts_a & arts_b)
                if len(shared) >= 2:
                    if effs_a == effs_b and res_a == res_b:
                        issues.append(
                            Issue(
                                "ERROR",
                                "CLONE_BOSS_KIT",
                                f"{ploc}:{bid_a}+{bid_b}",
                                f"Bosses share >= 2 arts ({shared}) with identical effects & resist keys (G1.2).",
                            )
                        )
                    else:
                        issues.append(
                            Issue(
                                "WARN",
                                "ART_OVERLAP_WARN",
                                f"{ploc}:{bid_a}+{bid_b}",
                                f"Bosses share >= 2 arts ({shared}); verify distinct archetypes in critic review (G1.2).",
                            )
                        )

        # Intra-step lore Jaccard & repeated openers (RUBRIC_PROSE §6 P1)
        for i in range(len(step_lore_rows)):
            bid_a, vi_a, en_a = step_lore_rows[i]
            for j in range(i + 1, len(step_lore_rows)):
                bid_b, vi_b, en_b = step_lore_rows[j]
                jv = _jaccard(vi_a, vi_b)
                je = _jaccard(en_a, en_b)
                for lang, jv_cur in (("vi", jv), ("en", je)):
                    if jv_cur >= WITHIN_STEP_JACCARD_ERR:
                        issues.append(
                            Issue(
                                "ERROR",
                                "SNOWCLONE_WITHIN_STEP",
                                f"{ploc}:{bid_a}+{bid_b}",
                                f"Within-step {lang} lore Jaccard {jv_cur:.2f} >= {WITHIN_STEP_JACCARD_ERR:.2f}.",
                            )
                        )
                    elif jv_cur >= WITHIN_STEP_JACCARD_WARN:
                        issues.append(
                            Issue(
                                "WARN",
                                "SNOWCLONE_WITHIN_STEP_WARN",
                                f"{ploc}:{bid_a}+{bid_b}",
                                f"Within-step {lang} lore Jaccard {jv_cur:.2f} >= {WITHIN_STEP_JACCARD_WARN:.2f}.",
                            )
                        )

        for lang, op_cnt in (("vi", openers_vi), ("en", openers_en)):
            for opener, cnt in op_cnt.items():
                if cnt >= 3:
                    issues.append(
                        Issue(
                            "ERROR",
                            "REPEATED_OPENER",
                            ploc,
                            f"{cnt} bosses share the same 3-word {lang} lore opener {opener!r} (max 2).",
                        )
                    )

        summaries.append(
            {
                "pack": ploc,
                "step_id": step_id,
                "bosses": len(bosses),
                "kind_counts": dict(kind_counts),
                "reward_kinds": sorted(step_reward_kinds),
            }
        )

    # Cross-pack lore anti-snowclone check
    for i in range(len(all_lore_tokens)):
        p_a, bid_a, vi_a, en_a = all_lore_tokens[i]
        for j in range(i + 1, len(all_lore_tokens)):
            p_b, bid_b, vi_b, en_b = all_lore_tokens[j]
            if p_a == p_b:
                continue
            for lang, ja, jb in (("vi", vi_a, vi_b), ("en", en_a, en_b)):
                jac = _jaccard(ja, jb)
                if jac >= CROSS_PACK_JACCARD_ERR:
                    issues.append(
                        Issue(
                            "ERROR",
                            "SNOWCLONE_CROSS_PACK",
                            f"{bid_a}+{bid_b}",
                            f"Cross-pack {lang} lore Jaccard {jac:.2f} >= {CROSS_PACK_JACCARD_ERR:.2f}.",
                        )
                    )

    if require_all_packs:
        missing_packs = sorted(set(PACK_SPECS.keys()) - seen_pack_ids)
        if missing_packs:
            issues.append(Issue("ERROR", "MISSING_PACKS", "staging", f"Missing required staging packs: {missing_packs}."))

    n_err = sum(1 for x in issues if x.severity == "ERROR")
    n_warn = sum(1 for x in issues if x.severity == "WARN")
    return {
        "ok": n_err == 0,
        "errors": n_err,
        "warnings": n_warn,
        "packs": summaries,
        "issues": [asdict(x) for x in issues],
    }


# --- Synthetic Fixture Builder & Self-Test Suite --------------------------------------------------


def _synth_lore(idx: int) -> tuple[str, str]:
    """Deterministic unique-vocab VI/EN lore guaranteed clean on every prose, glossary & Jaccard gate."""
    tv = [f"v{chr(97 + ((idx * (k + 3) + k * 7) % 26))}{chr(97 + ((idx + k * 11) % 26))}{idx:02d}{k}" for k in range(8)]
    te = [f"e{chr(97 + ((idx * (k + 5) + k * 9) % 26))}{chr(97 + ((idx + k * 13) % 26))}{idx:02d}{k}" for k in range(8)]
    lv = (
        f"Mây {tv[0]} tụ trên {tv[1]} rồi dội {tv[2]} xuống {tv[3]}, "
        f"ép {tv[4]} rạn {tv[5]} và đốt {tv[6]} thành {tv[7]}."
    )
    le = (
        f"Clouds {te[0]} gather above {te[1]} and drop {te[2]} onto {te[3]}, "
        f"splitting {te[4]} across {te[5]} until {te[6]} turns {te[7]}."
    )
    return lv, le


def build_clean_synthetic_packs(out_dir: Path, ref: LiveTribulationRef) -> list[Path]:
    """Writes 2 clean synthetic Act XI packs (6 Step 1 + 9 Step 2 bosses) using real live IDs."""
    # Pick 45 distinct non-escape valid library arts so all 15 bosses have 3 disjoint arts
    good_arts = sorted(
        aid for aid, rec in ref.lib_arts.items()
        if float(rec.get("escape", 0.0)) == 0.0
        and "escape" not in (rec.get("tags", []) or [])
        and not rec.get("requires")
        and float(rec.get("cooldown", 1.0)) >= ref.cooldown_min
        and float(rec.get("soul_part", 0.0)) <= SOUL_PART_MAX
    )
    assert len(good_arts) >= 45, f"Expected >= 45 valid combat_library arts, found {len(good_arts)}"
    good_effs = sorted(ref.effects)
    assert len(good_effs) >= 15, f"Expected >= 15 combat_effects, found {len(good_effs)}"

    def _mk_reward(kind: str, tpl: str, qty: int, dest_r: int, extra: dict[str, Any] | None = None) -> dict[str, Any]:
        rew: dict[str, Any] = {"kind": kind, "template": tpl, "qty": qty}
        if extra:
            rew.update(extra)
        rar = ref.expected_reward_rarity(rew, dest_r)
        assert rar is not None, f"Could not resolve rarity for {kind}:{tpl}"
        c_vi = ref.canonical_reward_name(kind, tpl, "vi") or tpl
        c_en = ref.canonical_reward_name(kind, tpl, "en") or tpl
        rew["rarity"] = rar
        rew["label_vi"] = f"{c_vi} ×{qty}" if qty > 1 else c_vi
        rew["label_en"] = f"{c_en} ×{qty}" if qty > 1 else c_en
        return rew

    step1_rewards = [
        _mk_reward("material", "dia_hoa_tinh", 3, 3),        # R4
        _mk_reward("material", "linh_moc_tam", 3, 3),        # R4
        _mk_reward("treasure", "dao_an", 1, 3),              # R4
        _mk_reward("treasure", "ngu_sac_linh_lo", 1, 3),     # R4
        _mk_reward("talisman", "pha_canh", 2, 3),            # R3
        _mk_reward("pill", "ngoc_tuy_dan", 2, 3, {"quality": 1}),  # R4
    ]
    step2_rewards = [
        _mk_reward("material", "loi_kich_moc", 3, 4),             # R5
        _mk_reward("material", "tu_kim_sa", 3, 4),                # R5
        _mk_reward("treasure", "thien_loi_dao_tuy", 1, 4),        # R5
        _mk_reward("treasure", "han_bang_linh_phach", 1, 4),      # R5
        _mk_reward("treasure", "ngo_dao_co_tra", 1, 4),           # R5
        _mk_reward("treasure", "thai_at_tinh_can_lien", 1, 4),    # R6
        _mk_reward("treasure", "cuu_chuyen_dinh_hon_chau", 1, 4), # R5
        _mk_reward("talisman", "kim_cuong", 2, 4, {"tier": 4}),   # R5
        _mk_reward("pill", "thanh_lo_nguyen_dan", 2, 4, {"quality": 2}),  # R5
    ]

    kind_shares = {
        "body": {"body": 0.65, "qi": 0.25, "soul": 0.10},
        "qi": {"body": 0.20, "qi": 0.65, "soul": 0.15},
        "soul": {"body": 0.22, "qi": 0.30, "soul": 0.48},
    }
    kind_res = {
        "body": {"phys": 25.0, "lightning": 35.0},
        "qi": {"fire": 30.0, "lightning": 35.0},
        "soul": {"soul": 30.0, "lightning": 30.0},
    }
    kind_tact = {
        "body": (
            "Đòn thể chất nặng, kháng Vật lý và Lôi; hãy dùng đỡ đòn và hộ thể cương khí.",
            "Heavy physical blows with Physical and Lightning resistance; answer with block and body shield.",
        ),
        "qi": (
            "Lôi hỏa dồn mạnh vào hộ thuẫn; hãy tích kháng Lôi và giải trừ trạng thái kịp lúc.",
            "Lightning and fire drain the ward; stack Lightning resistance and cleanse afflictions early.",
        ),
        "soul": (
            "Công kích thần hồn khoét tâm ma; hãy củng cố Đạo tâm và kháng thần hồn trước khi độ kiếp.",
            "Soul strikes press the Heart Demon; reinforce Dao Heart and Soul resistance before committing.",
        ),
    }

    art_cursor = 0
    lore_cursor = 0

    def _mk_bosses(step_id: str, names: list[tuple[str, str, str, str]], rewards: list[dict[str, Any]], off_v: float, ehp_v: float) -> list[dict[str, Any]]:
        nonlocal art_cursor, lore_cursor
        out: list[dict[str, Any]] = []
        for idx, (bid, n_vi, n_en, mk) in enumerate(names):
            lv, le = _synth_lore(lore_cursor)
            lore_cursor += 1
            arts = [{"lib": good_arts[art_cursor + k]} for k in range(3)]
            art_cursor += 3
            tv, te = kind_tact[mk]
            out.append(
                {
                    "id": bid,
                    "name_vi": n_vi,
                    "name_en": n_en,
                    "lore_vi": lv,
                    "lore_en": le,
                    "tactical_note_vi": tv,
                    "tactical_note_en": te,
                    "provisional": False,
                    "steps": [step_id],
                    "weight": 1.0,
                    "main_kind": mk,
                    "boss_pool_mult": 1.15,
                    "off_estimate": off_v,
                    "ehp_estimate": ehp_v,
                    "off_shares": dict(kind_shares[mk]),
                    "resist": dict(kind_res[mk]),
                    "build": {
                        "layers": [24, 16, 10, 4, 0],
                        "n_body": 0.35,
                        "n_qi": 0.35,
                        "ward": {"ws_base": 80.0, "block": 3.2},
                        "body": {"block": 1.5, "shield": 0.10},
                        "purity": {"thunder": 75.0, "metal": 55.0},
                        "divine_sense": 1.5,
                        "stage_mult": 1.0,
                        "arts": arts,
                        "effects": [
                            {"id": f"tk:synth_passive_{idx}", "on": "always", "do": [{"mod": {"crit": 8.0}}]},
                        ],
                    },
                    "reward": rewards[idx],
                }
            )
        return out

    s1_names = [
        ("tk_na_canh_loi_chuy", "Canh Kim Lôi Chùy", "Keen-Metal Thunder Hammer", "body"),
        ("tk_na_xich_phong_tuy", "Xích Phong Đoán Cốt", "Crimson-Gale Bone Scour", "body"),
        ("tk_na_thanh_loi_kiet", "Thanh Lôi Tẩy Tủy", "Azure-Thunder Marrow Wash", "qi"),
        ("tk_na_cuu_viem_hoa", "Cửu Viêm Hỏa Kiếp", "Nine-Blaze Fire Tribulation", "qi"),
        ("tk_na_tam_ma_dao_anh", "Tâm Ma Đạo Ảnh", "Heart-Demon Dao Shade", "soul"),
        ("tk_na_am_phong_hon", "Âm Phong Thực Hồn", "Yin-Wind Soul Gnaw", "soul"),
    ]
    s2_names = [
        ("tk_kim_loi_ton", "Tử Kim Lôi Tôn", "Purple-Gold Thunder Sovereign", "body"),
        ("tk_cuu_tieu_hinh", "Cửu Tiêu Thiết Hình", "Nine-Heavens Iron Verdict", "body"),
        ("tk_huyen_nhac_loi", "Huyền Nhạc Trấn Kiếp", "Dark-Peak Crushing Tribulation", "body"),
        ("tk_thien_hoa_kiem", "Thiên Hỏa Lô Kiếp", "Skyfire Furnace Tribulation", "qi"),
        ("tk_huyen_bang_loi", "Huyền Âm Băng Lôi", "Yin-Frost Calamity Lightning", "qi"),
        ("tk_ngu_hanh_loi", "Ngũ Hành Hợp Lôi", "Five-Element Convergence Bolt", "qi"),
        ("tk_tam_ma_loi_anh", "Tâm Ma Kính Ảnh", "Heart-Demon Mirror Shade", "soul"),
        ("tk_u_minh_than_kiep", "U Minh Đoạn Hồn Lôi", "Nether-Soul Severing Thunder", "soul"),
        ("tk_nghiep_hoa_loi_kiep", "Nghiệp Quả Thiên Lôi", "Karmic-Debt Heaven Thunder", "soul"),
    ]

    pack1 = {
        "schema_version": 1,
        "pack_id": "pack_step1_na_bosses",
        "owner": "@tk-build-smith",
        "step": {
            "id": "ket_dan_to_nguyen_anh",
            "from_realm": "ket_dan",
            "to_realm": "nguyen_anh",
            "name_vi": "Nguyên Anh Tiểu Thiên Kiếp",
            "name_en": "Minor Nascent-Soul Tribulation",
            "lore_vi": "Phá đan thành anh tất chiêu hai đợt tiểu kiếp khảo nghiệm gân cốt và đạo tâm. Qua kiếp thì nguyên anh vững chắc; bại nửa chừng tất thân tử đạo tiêu.",
            "lore_en": "Shattering the core to birth a Nascent Soul draws two tribulation waves testing bone and Dao Heart. Survival seals the new realm; any defeat ends the life.",
            "wave_count": 2,
            "pool_ramp": 1.35,
            "bm_max": 1.35,
            "baseline_ref": {"off": 320.0, "ehp": 2400.0},
            "tempered_buff_w": 36.0,
            "targets": {
                "p_t_edge": 0.93,
                "p_t_edge_tol": 0.03,
                "p_t_edge_floor": 0.85,
                "p_t_base": 0.60,
                "p_t_base_tol": 0.05,
                "harness_n": 4000,
            },
            "tempered_buff": {
                "source": "tribulation_tempered_na",
                "label_vi": "Tiểu Kiếp Tôi Luyện",
                "label_en": "Minor Tribulation-Tempered",
                "mods": [
                    {"stat": "attack_pct", "value": 18.0},
                    {"stat": "defense_pct", "value": 18.0},
                ],
            },
        },
        "bosses": _mk_bosses("ket_dan_to_nguyen_anh", s1_names, step1_rewards, 95.0, 1800.0),
    }

    pack2 = {
        "schema_version": 1,
        "pack_id": "pack_step2_ht_bosses",
        "owner": "@tk-build-smith",
        "step": {
            "id": "nguyen_anh_to_hoa_than",
            "from_realm": "nguyen_anh",
            "to_realm": "hoa_than",
            "name_vi": "Hóa Thần Đại Thiên Kiếp",
            "name_en": "Grand Deity-Transformation Tribulation",
            "lore_vi": "Bước qua cánh cửa Hóa Thần tất dẫn ba đợt kiếp lôi liên hoàn không ngừng nghỉ. Khí huyết giữ nguyên giữa các đợt, chỉ kẻ toàn diện mới bước sang cảnh giới mới.",
            "lore_en": "Crossing into Deity Transformation draws three relentless tribulation waves without pause. Vitality carries across every fight, leaving only rounded builds standing.",
            "wave_count": 3,
            "pool_ramp": 1.5,
            "bm_max": 1.5,
            "baseline_ref": {"off": 1500.0, "ehp": 9400.0},
            "tempered_buff_w": 60.0,
            "targets": {
                "p_t_edge": 0.90,
                "p_t_edge_tol": 0.03,
                "p_t_edge_floor": 0.80,
                "p_t_base": 0.50,
                "p_t_base_tol": 0.05,
                "harness_n": 4000,
            },
            "tempered_buff": {
                "source": "tribulation_tempered",
                "label_vi": "Thiên Kiếp Tôi Luyện",
                "label_en": "Tribulation-Tempered",
                "mods": [
                    {"stat": "attack_pct", "value": 30.0},
                    {"stat": "defense_pct", "value": 30.0},
                ],
            },
        },
        "bosses": _mk_bosses("nguyen_anh_to_hoa_than", s2_names, step2_rewards, 420.0, 8000.0),
    }

    p1 = out_dir / "pack_step1_na_bosses.json"
    p2 = out_dir / "pack_step2_ht_bosses.json"
    for p, payload in ((p1, pack1), (p2, pack2)):
        p.write_text(
            unicodedata.normalize("NFC", json.dumps(payload, ensure_ascii=False, indent=2) + "\n"),
            encoding="utf-8",
            newline="\n",
        )
    return [p1, p2]


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR) -> int:
    ref = LiveTribulationRef(data_dir)
    assert ref.lib_arts, "Expected live combat_library.json to load"
    assert ref.effects, "Expected live combat_effects.json to load"

    # Find one real escape art for negative testing
    escape_art = next(
        (
            aid for aid, rec in ref.lib_arts.items()
            if float(rec.get("escape", 0.0)) > 0.0 or "escape" in (rec.get("tags", []) or [])
        ),
        None,
    )
    assert escape_art is not None, "Expected at least one escape art in combat_library.json"

    # Find one world-unique named artifact for negative testing
    unique_named = next(
        (nid for nid, rec in ref.named_items.items() if bool(rec.get("unique", False))),
        None,
    )
    assert unique_named is not None, "Expected at least one unique named item in items_named.json"

    with tempfile.TemporaryDirectory(prefix="act11_tk_selftest_") as td:
        tdir = Path(td)
        paths = build_clean_synthetic_packs(tdir, ref)

        # 1. Clean 2-pack fixture must pass with 0 errors and 0 warnings
        clean_rep = validate_packs(paths, ref, require_all_packs=True)
        if not clean_rep["ok"] or clean_rep["warnings"] != 0:
            print("SELF-TEST FAIL: clean 2-pack fixture failed:", json.dumps(clean_rep, ensure_ascii=False, indent=2))
            return 1

        def _expect_rule(fname: str, mutator, expected_rule: str) -> None:
            p = tdir / fname
            orig = p.read_text(encoding="utf-8")
            try:
                doc = json.loads(orig)
                mutator(doc)
                p.write_text(
                    unicodedata.normalize("NFC", json.dumps(doc, ensure_ascii=False, indent=2) + "\n"),
                    encoding="utf-8",
                    newline="\n",
                )
                rep = validate_packs([p], ref)
                rules = {i["rule"] for i in rep["issues"] if i["severity"] == "ERROR"}
                assert expected_rule in rules, f"Expected {expected_rule} on {fname}, got {sorted(rules)}"
            finally:
                p.write_text(orig, encoding="utf-8", newline="\n")

        # Structural & Engine Lint Negative Tests (AC-TK-68..79)
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("equiv_realm", 3), "BOSS_EQUIV_REALM")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("provisional", True), "BOSS_PROVISIONAL")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("boss_pool_mult", 2.0), "BOSS_POOL_MULT")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("off_estimate", 900.0), "BOSS_POWER_BAND")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("ehp_estimate", 19000.0), "BOSS_STALL_TIME")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][4]["off_shares"].update({"body": 0.15, "qi": 0.30, "soul": 0.55}), "BOSS_SOUL_SHARE")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("main_kind", "qi"), "BOSS_MAIN_KIND_MISMATCH")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["resist"].__setitem__("arcane", 25.0), "BOSS_RESIST_DTYPE")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["resist"].__setitem__("phys", 95.0), "BOSS_RESIST_VALUE")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["arts"].append({"lib": escape_art}), "BOSS_ESCAPE_ART")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["arts"].__setitem__(0, {"lib": "nonexistent-art"}), "BOSS_ART_NOT_FOUND")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["effects"].__setitem__(0, "Invented Fake Effect"), "BUILD_EFFECT_UNKNOWN")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["effects"].__setitem__(0, {"id": "tk:bad_ev", "on": "bogus_event", "do": [{"mod": {"crit": 5.0}}]}), "BUILD_EFFECT_EVENT")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["effects"].__setitem__(0, {"id": "tk:bad_do", "on": "always", "do": []}), "BUILD_EFFECT_DO")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["build"]["effects"].__setitem__(0, {"id": "tk:bad_mod", "on": "always", "do": [{"mod": {"not_a_mod_key": 5.0}}]}), "BUILD_EFFECT_MOD_KEY")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][1]["build"].__setitem__("arts", list(d["bosses"][0]["build"]["arts"])), "BOSS_IDENTICAL_ARTS")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["step"]["tempered_buff"].__setitem__("source", "tribulation_tempered"), "BUFF_SOURCE")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["step"]["tempered_buff"]["mods"][0].__setitem__("value", 35.0), "BUFF_W_OVER_BUDGET")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["step"]["tempered_buff"]["mods"][0].__setitem__("stat", "made_up_stat"), "BUFF_MOD_STAT")

        # Reward Negative Tests (G4.1–G4.5)
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["reward"].__setitem__("template", "fake_item_xyz"), "REWARD_TEMPLATE")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][2]["reward"].__setitem__("qty", 2), "REWARD_NONSTACKABLE_QTY")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][1].__setitem__("reward", dict(d["bosses"][0]["reward"])), "REWARD_DUPLICATE_IN_STEP")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["reward"].__setitem__("rarity", 5), "REWARD_RARITY_MISMATCH")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][2]["reward"].update({"kind": "treasure", "template": "thai_at_tinh_can_lien", "rarity": 6, "label_vi": "Thái Ất Tịnh Căn Liên", "label_en": "Grand-Unity Root-Purifying Lotus"}), "REWARD_STEP_RARITY_BAND")
        _expect_rule("pack_step2_ht_bosses.json", lambda d: d["bosses"][0]["reward"].update({"kind": "artifact", "template": unique_named, "qty": 1, "rarity": 5, "label_vi": "Hắc Bối Kính", "label_en": "Black-Backed Mirror"}), "REWARD_UNIQUE_NAMED_COLLISION")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["reward"].__setitem__("label_en", "Earth-Fire Crystal x3"), "REWARD_ASCII_X")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0]["reward"].__setitem__("label_en", "Earth-Fire Essence ×3"), "REWARD_LABEL_CANON")

        # Prose, Glossary & Parity Negative Tests (RUBRIC_PROSE §1–§7)
        _expect_rule("pack_step2_ht_bosses.json", lambda d: d["bosses"][0].__setitem__("name_vi", "Kim Lôi Tôn (Golden Thunder)"), "INLINE_BILINGUAL")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["step"].__setitem__("lore_vi", "Phá Kim Đan thành Nguyên Anh tất chiêu hai đợt tiểu kiếp khảo nghiệm gân cốt và đạo tâm suốt canh dài."), "GLOSSARY_C2")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["step"].__setitem__("lore_en", "Shattering the Golden Core draws two tribulation waves testing bone and Dao Heart without mercy."), "GLOSSARY_C2")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_en", "Tribulation clouds surge with high-voltage overdrive and drop across granite ridges in cold silence."), "MODERNISM_EN")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("tactical_note_en", "High-DPS boss with brutal AoE procs; keep distance and kite through the burst window."), "RPG_CALQUE_EN")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("tactical_note_en", "Heavy lightning blows punish wards; step back and hold high ground for stone cover."), "SPATIAL_ENV_TACTICAL")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_vi", "Mây tím nén nặng tựa búa sắt giáng thẳng xuống đỉnh đầu, làm vỡ đá núi quanh đài độ kiếp."), "SIMILE_VI")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_en", "Clouds compress like a heavy hammer and drop straight onto bone, shattering stone ridges below."), "SIMILE_EN")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_vi", "Đạo sét này sánh ngang Tịch Tà Thần Lôi giáng thẳng xuống đỉnh đầu khiến đá núi sụp vỡ vụn."), "NOVEL_IP")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_en", "Purple thunder tests every cultivator's defence and armour before bone gives way to ash."), "UK_SPELLING")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][0].__setitem__("lore_vi", "Canh Kim Lôi Chùy giáng thẳng xuống đỉnh đầu khiến đá núi sụp vỡ thành bụi mịn trong im lặng."), "TITLE_ECHO")
        _expect_rule("pack_step1_na_bosses.json", lambda d: d["bosses"][1].__setitem__("lore_en", d["bosses"][0]["lore_en"]), "SNOWCLONE_WITHIN_STEP")

    print("SELF-TEST PASS: clean 2-pack (15-boss) fixture PASS + 39/39 negative rule checks verified.")
    return 0


# --- CLI Entrypoint -------------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Validate Act XI Heavenly Tribulation staging packs.")
    ap.add_argument("packs", nargs="*", help="Explicit staging pack JSON path(s).")
    ap.add_argument("--pack", dest="pack_flags", action="append", default=[], help="Alias for explicit pack JSON path(s).")
    ap.add_argument("--all", action="store_true", help="Validate both pack_step*_bosses.json files in staging dir.")
    ap.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    ap.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON report.")
    ap.add_argument("--self-test", action="store_true", help="Run built-in positive & negative unit self-tests.")
    args = ap.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir)

    if args.all:
        pack_paths = sorted(args.staging_dir.glob("pack_step*_bosses.json"))
    else:
        pack_paths = [Path(p) for p in (list(args.pack_flags) + list(args.packs))]

    ref = LiveTribulationRef(args.data_dir)
    report = validate_packs(pack_paths, ref, require_all_packs=args.all)

    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        status = "PASS" if report["ok"] else "FAIL"
        print(f"Act XI Tribulation Validator: {status} ({report['errors']} errors, {report['warnings']} warnings)")
        for ps in report["packs"]:
            print(
                f"  - {ps['pack']} ({ps['step_id']}): {ps['bosses']} bosses, "
                f"kinds={ps['kind_counts']}, reward_kinds={ps['reward_kinds']}"
            )
        for iss in report["issues"]:
            print(f"  [{iss['severity']}:{iss['rule']}] {iss['location']}: {iss['message']}")

    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
