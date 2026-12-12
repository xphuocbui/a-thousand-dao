#!/usr/bin/env python3
"""Compute, audit, and assign per-character Build Depth Levels (0-10) & v3.1 Synergy-First Scores.

Pass 3 (v3.1 Synergy-First Build Scoring System) — Single source of truth for:
  - ``BUILD_DESIGN_AXES`` (5 standardized character build axes, bilingual EN/VI)
  - ``BUILD_LEVEL_RUBRIC`` (bilingual EN/VI rubric for Decoupled Authoring Depth 0..10)
  - ``BUILD_LEVEL_BY_NUM`` (lookup dict keyed by level 0..10)
  - ``MIMIC_RATING_LABELS`` (bilingual EN/VI labels for player mimicability tiers)
  - ``PROCEDURAL_WORLD_START_COUNT`` (Level 0 unauthored procedural NPC count at world start)
  - ``compute_cast_build_metrics(repo_root)`` (Pass 3 / v3.1 metrics, LINT-B01..B25, causal synergy
    link graph, Synergy-First v3_craft_score, 3-bar readout, stature/role/dev badges, and checklists)
  - ``evaluate_build_checklist(metrics)`` (decoupled cumulative 0..10 authoring depth checklist)
  - ``assign_build_level(metrics)`` (deterministic decoupled build_depth 0..10 assignment)

Three-Layer Separation of Concerns (v3.1):
  1. Layer 1 — Decoupled Authoring Depth (``build_depth`` / ``build_level 0..10``):
     Measures authoring completeness (stats, tree, named gear, Way, thesis, diagram), NEVER
     penalizing lean single-canon builds or imposing raw art-count / Keystone bloat quotas.
  2. Layer 2 — Synergy-First Mechanical Craft (``v3_craft_score 0.0..10.0``) & ``v3_mimic_tier``:
     - ``S_syn``  (0.0–4.0, #1 weight): Alignment (0.0–1.5) + True Engine Synergy Causal Link
       Detector (0.0–2.5: setup->payoff chains, live cross-layer bridges, feedback loops).
     - ``S_elo``  (0.0–2.5): Stage-normalized viability floor (saturating at 92%) + ARTISAN allowance.
     - ``S_loop`` (0.0–2.0): Goldilocks loop integrity (3–7 arts, 2-art closed-loop exception).
     - ``S_ux``   (0.0–1.5): Readability & pilotability (rule word budget, Keystone & bar clarity).
     - Hard P0 caps from ``lint_compiled_builds.py`` (LINT-B01..B25) ALWAYS override raw Elo.
     - Normalized 3-bar readout: ``synergy_score``, ``viability_score``, ``clarity_score`` (0–10).
  3. Layer 3 — Stature/Role Badges & Internal Dev QA Axis 3 (``axis3_world_integrity``):
     Separates ``[OVERTUNED]`` / ``[HOT]`` / ``[HONEST]`` / ``[UNDERSTATURED]`` / ``[UNDERPOWERED]``,
     ``COMBAT`` / ``ARTISAN`` / ``PACIFIST``, and ``[CLONE_CLUSTER]`` / ``[ENGINE_SYSTEM_GAP]`` from
     loop craft.

CLI flags:
  --write    Update ``build_level`` on every entry in ``assets/data/world_history.json``.
  --check    Verify ``world_history.json`` matches computed levels (exit 0 on exact match).
  --report   Print full 0-10 distribution tables, v3.1 craft & mimic tiers, and audits.
"""

from __future__ import annotations

import argparse
import json
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

# Ensure sibling import of lint_compiled_builds works whether invoked as script or module
_THIS_DIR = Path(__file__).resolve().parent
if str(_THIS_DIR) not in sys.path:
    sys.path.insert(0, str(_THIS_DIR))

import lint_compiled_builds as lcb  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[3]
WORLD_HISTORY_REL = Path("assets/data/world_history.json")
PACK_HEROINES_REL = Path("design/world/depth/overnight_2026_12_05/pack_heroines.json")

PROCEDURAL_WORLD_START_COUNT: int = 3167

COMBAT_TRAIT_BUCKETS: tuple[str, ...] = ("path", "talent", "fate_given", "gained")

BUILD_DESIGN_AXES: tuple[dict[str, str], ...] = (
    {
        "id": "foundation",
        "name_en": "Foundation & Stats",
        "name_vi": "Căn Cơ & Thiên Phú",
    },
    {
        "id": "techniques",
        "name_en": "Technique & Combat Kit",
        "name_vi": "Công Pháp & Chiêu Thức",
    },
    {
        "id": "gear",
        "name_en": "Gear & Artifact Synergy",
        "name_vi": "Pháp Bảo & Bộ Trang Bị",
    },
    {
        "id": "dao",
        "name_en": "Đạo Đồ & The Way",
        "name_vi": "Đạo Đồ & Đại Đạo",
    },
    {
        "id": "tactics",
        "name_en": "Tactical Formation & Companions",
        "name_vi": "Trận Đồ & Linh Thú",
    },
)

MIMIC_RATING_LABELS: dict[str, dict[str, str]] = {
    "apex": {"name_en": "Apex Mimicable", "name_vi": "Đỉnh Phong Đáng Học"},
    "high": {"name_en": "High Mimicability", "name_vi": "Rất Đáng Học"},
    "solid": {"name_en": "Solid Mimicable", "name_vi": "Ổn Định Đáng Học"},
    "partial": {"name_en": "Partial / Under-Tuned", "name_vi": "Khung Sơ Bộ"},
    "trap": {"name_en": "Anti-Synergy / Trap", "name_vi": "Cạm Bẫy / Lệch Khớp"},
    "unauthored": {"name_en": "Unauthored", "name_vi": "Chưa Biên Soạn"},
}

TAG_CANON: dict[str, str] = dict(lcb.TAG_CANON)

TAG_LABELS_EN: dict[str, str] = {
    "fire": "Fire",
    "water": "Water",
    "earth": "Earth",
    "metal": "Metal",
    "wood": "Wood",
    "ice": "Ice",
    "thunder": "Thunder",
    "wind": "Wind",
    "light": "Light",
    "dark": "Dark",
    "chaos": "Chaos",
    "physical": "Physical",
    "force": "Force",
    "soul": "Soul",
    "blood": "Blood",
    "void": "Void",
    "sword": "Sword",
    "saber": "Saber",
    "spear": "Spear",
    "palm": "Palm",
    "fist": "Fist",
    "bow": "Bow",
    "needle": "Needle",
    "bell": "Bell",
    "song": "Song",
    "seal": "Seal",
    "talisman": "Talisman",
    "formation": "Formation",
    "companion": "Companion",
    "artifact": "Artifact",
    "curse": "Curse",
    "poison": "Poison",
    "bleed": "Bleed",
    "burn": "Burn",
    "over_time": "DoT",
    "heal": "Heal",
    "guard": "Guard",
    "buff": "Buff",
    "debuff": "Debuff",
}

TAG_LABELS_VI: dict[str, str] = {
    "fire": "Hỏa",
    "water": "Thủy",
    "earth": "Thổ",
    "metal": "Kim",
    "wood": "Mộc",
    "ice": "Băng",
    "thunder": "Lôi",
    "wind": "Phong",
    "light": "Quang",
    "dark": "Ám",
    "chaos": "Hỗn Độn",
    "physical": "Vật Lý",
    "force": "Kình Lực",
    "soul": "Thần Hồn",
    "blood": "Huyết",
    "void": "Hư Không",
    "sword": "Kiếm",
    "saber": "Đao",
    "spear": "Thương",
    "palm": "Chưởng",
    "fist": "Quyền",
    "bow": "Cung",
    "needle": "Châm",
    "bell": "Chung",
    "song": "Âm Luật",
    "seal": "Ấn Quyết",
    "talisman": "Phù Lục",
    "formation": "Trận Pháp",
    "companion": "Linh Thú",
    "artifact": "Pháp Bảo",
    "curse": "Chú Thuật",
    "poison": "Độc",
    "bleed": "Xuất Huyết",
    "burn": "Thiêu Đốt",
    "over_time": "Sát Thương Theo Giây",
    "heal": "Trị Liệu",
    "guard": "Hộ Thuẫn",
    "buff": "Cường Hóa",
    "debuff": "Suy Yếu",
}

ELEMENTS_CANON: frozenset[str] = frozenset(
    {"fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"}
)

FOCAL_CANDIDATE_TAGS: frozenset[str] = ELEMENTS_CANON | frozenset(
    {
        "physical",
        "chaos",
        "force",
        "soul",
        "blood",
        "void",
        "sword",
        "saber",
        "spear",
        "palm",
        "fist",
        "bow",
        "needle",
        "bell",
        "song",
        "seal",
        "talisman",
        "formation",
        "companion",
        "artifact",
        "curse",
        "poison",
        "bleed",
        "burn",
        "over_time",
        "heal",
        "guard",
        "buff",
        "debuff",
    }
)

GENERIC_FOCAL_TIEBREAK: frozenset[str] = frozenset(
    {"debuff", "buff", "physical", "over_time", "guard"}
)

DEFENSIVE_SCOPED_STATS: frozenset[str] = frozenset(lcb.DEFENSIVE_SCOPED_STATS)

ARTIFACT_LOCAL_STATS: frozenset[str] = frozenset(
    {
        "artifact_attack_pct",
        "artifact_defense_pct",
        "element_affinity_pct",
        "artifact_slots",
        "free_slots",
    }
)

# Pure craft / trade / calling non-combat stats used to identify ARTISAN notables
CRAFT_CALLING_STATS: frozenset[str] = frozenset(
    {
        "alchemy_success",
        "refining_success",
        "herb_growth_pct",
        "mission_income_pct",
        "co_duyen_pct",
        "travel_speed_pct",
        "pill_effect_pct",
    }
)

# Pass 3 (v3.1) Decoupled Authoring Depth Rubric (0..10) — explicitly NOT Build Quality
BUILD_LEVEL_RUBRIC: tuple[dict[str, Any], ...] = (
    {
        "level": 0,
        "name_en": "Unauthored Build",
        "name_vi": "Chưa biên soạn lối tu",
        "desc_en": (
            "Authoring Depth (NOT Build Quality): no authored combat build — covers all 3,167 procedural "
            "world-fill NPCs outside world_history.json plus historical/dead figures without cast_builds."
        ),
        "desc_vi": (
            "Độ Sâu Biên Soạn (KHÔNG phải Chất Lượng Lối Tu): không có lối tu biên soạn — gồm 3.167 NPC "
            "ngẫu nhiên ngoài world_history.json và cố nhân lịch sử không có mục cast_builds."
        ),
        "gate_summary_en": "No authored cast_build (procedural NPCs and historical/dead cast).",
        "gate_summary_vi": "Không có cast_build biên soạn (NPC ngẫu nhiên và cố nhân lịch sử).",
    },
    {
        "level": 1,
        "name_en": "Skeleton Build",
        "name_vi": "Lối Tu Sơ Khai",
        "desc_en": (
            "Bare authored build skeleton (root, archetype, main technique, >=1 gear slot, tree.start) "
            "or Spirit Beast with authored root and combat strikes."
        ),
        "desc_vi": (
            "Khung lối tu biên soạn tối giản (linh căn, hình mẫu, công pháp chính, >=1 pháp bảo, khởi Đạo Đồ) "
            "hoặc Linh Thú có linh căn và đòn chiến đấu."
        ),
        "gate_summary_en": "Authored skeleton (root, archetype, main tech, >=1 gear, tree.start) or beast root+combat.",
        "gate_summary_vi": "Khung lối tu cơ bản (linh căn, hình mẫu, công pháp chính, >=1 pháp bảo, khởi Đạo Đồ) hoặc linh thú.",
    },
    {
        "level": 2,
        "name_en": "Archetype-Fitted",
        "name_vi": "Lối Tu Định Hình",
        "desc_en": (
            "Lv 1 plus >=1 customization beyond the bare skeleton (aux >=1, gear >=2, skills >=1, "
            "build note, variant Linh Căn, or >=2 combat traits); or Spirit Beast with combat power share."
        ),
        "desc_vi": (
            "Lv 1 kèm >=1 tùy biến vượt khung sơ khai (phụ công >=1, pháp bảo >=2, kỹ nghệ >=1, "
            "ghi chú lối tu, biến dị linh căn, hoặc >=2 đặc chất chiến đấu); hoặc Linh Thú có tỷ lệ sức mạnh."
        ),
        "gate_summary_en": "Lv 1 + >=1 customization (aux, gear>=2, skills, note, variant root, or >=2 combat traits); or beast combat.",
        "gate_summary_vi": "Lv 1 + >=1 tùy biến (phụ công, >=2 bảo vật, kỹ nghệ, ghi chú, biến dị linh căn, >=2 đặc chất); hoặc linh thú.",
    },
    {
        "level": 3,
        "name_en": "Multi-Piece Kit",
        "name_vi": "Bộ Lối Tu Cơ Bản",
        "desc_en": (
            "Lv 2 plus >=2 customization layers (aux, gear >=2, skills, note >=20 chars, variant root, "
            "named item, Dao, tree targets, or thien_phu); or Spirit Beast with strikes + combat note "
            "(natural ceiling for Spirit Beasts)."
        ),
        "desc_vi": (
            "Lv 2 kèm >=2 lớp tùy biến (phụ công, >=2 bảo vật, kỹ nghệ, ghi chú >=20 ký tự, biến dị "
            "linh căn, pháp bảo hữu danh, Đại Đạo, nhánh Đạo Đồ, thiên phú); hoặc Linh Thú đủ chiêu + ghi chú."
        ),
        "gate_summary_en": "Lv 2 + >=2 customization layers, OR Spirit Beast with authored root + combat (strikes + note).",
        "gate_summary_vi": "Lv 2 + >=2 lớp tùy biến, HOẶC Linh Thú đủ linh căn + chiến đấu (đòn đánh + ghi chú).",
    },
    {
        "level": 4,
        "name_en": "Stat & Tree Crafted",
        "name_vi": "Lối Tu Biên Soạn",
        "desc_en": (
            "Lv 3 plus hand-authored 6-stat thien_phu AND an explicit Đạo Đồ target route "
            "(>=3 hand-picked tree.targets)."
        ),
        "desc_vi": (
            "Lv 3 kèm đủ 6 chỉ số thiên phú biên soạn tay VÀ lộ trình mục tiêu Đạo Đồ rõ ràng "
            "(>=3 nút mục tiêu tree.targets)."
        ),
        "gate_summary_en": "Lv 3 + hand-authored 6-stat thien_phu AND explicit Đạo Đồ route (tree.targets >=3).",
        "gate_summary_vi": "Lv 3 + đủ 6 thiên phú biên soạn tay VÀ lộ trình Đạo Đồ (tree.targets >=3).",
    },
    {
        "level": 5,
        "name_en": "Authored Kit",
        "name_vi": "Bộ Chiêu Biên Soạn",
        "desc_en": (
            "Lv 4 plus authored build focus (note >=20 chars, >=1 skill, or any valid Dao) and >=2 active "
            "combat arts (lean single-canon specialists fully qualify without aux bloat)."
        ),
        "desc_vi": (
            "Lv 4 kèm định hướng lối tu rõ rệt (ghi chú >=20 ký tự, >=1 kỹ nghệ, hoặc có Đại Đạo) "
            "và >=2 chiêu chiến đấu (chuyên tu một bộ công pháp đạt chuẩn không cần ép phụ công)."
        ),
        "gate_summary_en": "Lv 4 + authored build focus (note >=20c / skills / Dao) + >=2 active combat arts.",
        "gate_summary_vi": "Lv 4 + định hướng lối tu (ghi chú >=20c / kỹ nghệ / Đạo) + >=2 chiêu chiến đấu.",
    },
    {
        "level": 6,
        "name_en": "Signature Identity",
        "name_vi": "Lối Tu Bản Sắc",
        "desc_en": (
            "Lv 5 plus >=1 signature authoring pillar (Named Artifact, active Set, any valid Dao, "
            "Đạo Đồ Keystone, or Combat Spirit Beast)."
        ),
        "desc_vi": (
            "Lv 5 kèm >=1 trụ cột bản sắc biên soạn (pháp bảo hữu danh, Bộ Pháp Bảo, Đại Đạo, "
            "Keystone Đạo Đồ, hoặc Linh Thú chiến đấu)."
        ),
        "gate_summary_en": "Lv 5 + >=1 signature pillar (named_gear, active_sets, Dao, keystone, or owned_beasts).",
        "gate_summary_vi": "Lv 5 + >=1 trụ cột bản sắc (bảo vật hữu danh, Bộ, Đại Đạo, Keystone, hoặc Linh Thú).",
    },
    {
        "level": 7,
        "name_en": "Deep Custom Authoring",
        "name_vi": "Biên Soạn Chuyên Sâu",
        "desc_en": (
            "Lv 6 plus >=2 custom authoring layers (named_gear >=2, active_sets >=1, tree.targets >=5, "
            "canonical_dao, note >=40 chars, wards/reserves >=1, or owned_beasts >=1)."
        ),
        "desc_vi": (
            "Lv 6 kèm >=2 lớp biên soạn chuyên sâu (>=2 bảo vật hữu danh, có Bộ Pháp Bảo, >=5 nút Đạo Đồ, "
            "có Đại Đạo chính, ghi chú >=40 ký tự, có hộ thuẫn/dự trữ, hoặc có Linh Thú)."
        ),
        "gate_summary_en": "Lv 6 + >=2 custom authoring layers (named>=2, set, tree>=5, canonical_dao, note>=40, ward/res, beast).",
        "gate_summary_vi": "Lv 6 + >=2 lớp biên soạn sâu (bảo vật>=2, Bộ, Đạo Đồ>=5, Đạo chính, ghi chú>=40, hộ thuẫn/dự trữ, linh thú).",
    },
    {
        "level": 8,
        "name_en": "Boss / Flagship Breadth",
        "name_vi": "Tầm Vóc Thủ Lĩnh / Tiêu Biểu",
        "desc_en": (
            "Lv 7 plus >=2 Named Artifacts with custom mechanics, >=6 Đạo Đồ targets, active/scripted Way, "
            "build thesis (note >=40 chars), encounter breadth (ward/reserve OR bespoke set/item mechanic), "
            "and player_buildable compliance. Zero raw art-count or Keystone bloat quotas."
        ),
        "desc_vi": (
            "Lv 7 kèm >=2 pháp bảo hữu danh có cơ chế riêng, >=6 mục tiêu Đạo Đồ, Đại Đạo hoạt động/kịch bản, "
            "luận điểm (>=40 ký tự), chiều rộng thực chiến (hộ thuẫn/dự trữ HOẶC cơ chế bộ/bảo vật riêng), "
            "và người chơi dựng lại được (không ép số chiêu hay Keystone)."
        ),
        "gate_summary_en": "Lv 7 + >=2 custom Named + tree>=6 + active Way + note>=40 + boss/ward breadth + player-buildable.",
        "gate_summary_vi": "Lv 7 + >=2 bảo vật cơ chế + Đạo Đồ>=6 + Đạo + ghi chú>=40 + chiều rộng thủ lĩnh + dựng được.",
    },
    {
        "level": 9,
        "name_en": "Full Armory & Lore Completeness",
        "name_vi": "Biên Soạn Trọn Vẹn",
        "desc_en": (
            "Lv 8 plus full 3/3 Named Artifacts (or intentional partial-regalia with active set & holder-bound "
            "relics), unlocked Way, detailed thesis (note >=80 chars), and zero P0 lint traps."
        ),
        "desc_vi": (
            "Lv 8 kèm đủ 3/3 pháp bảo hữu danh (hoặc bộ pháp bảo khuyết có chủ đích), đã ngộ Đại Đạo, "
            "luận điểm chi tiết (>=80 ký tự), và không có lỗi P0 nghiêm trọng."
        ),
        "gate_summary_en": "Lv 8 + 3/3 Named (or partial-regalia) + unlocked Way + note>=80 + 0 P0 lints.",
        "gate_summary_vi": "Lv 8 + 3/3 bảo vật (hoặc khuyết có chủ đích) + đã ngộ Đạo + ghi chú>=80 + 0 lỗi P0.",
    },
    {
        "level": 10,
        "name_en": "Complete Masterwork Build",
        "name_vi": "Lối Tu Chí Tôn",
        "desc_en": (
            "True gold standard: Lv 9 plus a hand-authored Combat Formation Diagram (cast_builds.diagram "
            "validated against crafting_diagrams.json, consumed by cast_builds.gd:236)."
        ),
        "desc_vi": (
            "Chuẩn vàng tuyệt đối: Lv 9 kèm Trận Đồ Chiến Đấu biên soạn riêng (cast_builds.diagram "
            "hợp lệ theo crafting_diagrams.json, nạp tại cast_builds.gd:236)."
        ),
        "gate_summary_en": "Lv 9 + hand-authored Combat Formation Diagram (cast_builds.diagram).",
        "gate_summary_vi": "Lv 9 + Trận Đồ Chiến Đấu biên soạn tay (cast_builds.diagram).",
    },
)

BUILD_LEVEL_BY_NUM: dict[int, dict[str, Any]] = {
    entry["level"]: entry for entry in BUILD_LEVEL_RUBRIC
}


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _canon_tag(tag: str) -> str:
    tl = str(tag).strip().lower()
    return TAG_CANON.get(tl, tl)


def _word_count(text: str) -> int:
    return len(str(text or "").split())


def _compute_heroine_ids(
    repo_root: Path,
    people_by_id: dict[str, dict[str, Any]],
    stories_data: dict[str, Any],
    life_events_data: dict[str, Any],
) -> set[str]:
    """Derive canonical Heroine (Hồng Nhan) IDs matching assign_content_levels._compute_heroine_ids."""
    candidates: set[str] = set()

    pack_path = repo_root / PACK_HEROINES_REL
    if pack_path.is_file():
        pack_data = _load_json(pack_path)
        for entry in pack_data.get("heroines") or []:
            if not isinstance(entry, dict):
                continue
            person_obj = entry.get("person") if isinstance(entry.get("person"), dict) else entry
            ck = str(person_obj.get("key") or person_obj.get("id") or "").strip()
            if ck:
                candidates.add(ck)

    for story in stories_data.get("stories") or []:
        if not isinstance(story, dict):
            continue
        sid = str(story.get("id") or "")
        if not (sid.startswith("story_dl_") or sid.startswith("story_her_") or sid.startswith("story_her2_")):
            continue
        scopes = story.get("scopes") or {}
        if isinstance(scopes, dict):
            for sdef in scopes.values():
                if isinstance(sdef, dict) and sdef.get("mode") == "cast_key" and sdef.get("key"):
                    candidates.add(str(sdef["key"]).strip())

    for ta in life_events_data.get("timed_arrivals") or []:
        if not isinstance(ta, dict):
            continue
        gender = str(ta.get("gender") or ta.get("sex") or "").strip().upper()
        if ta.get("romanceable") is True and gender == "F":
            ck = str(ta.get("cast_key") or ta.get("key") or "").strip()
            if ck:
                candidates.add(ck)

    return {
        cid
        for cid in candidates
        if cid in people_by_id and str(people_by_id[cid].get("sex") or "").strip().upper() == "F"
    }


def _scan_effect_actions(
    eff_list: list[Any] | None,
    status_defs: dict[str, dict[str, Any]],
    out_stacks: set[tuple[str, str]],
    out_statuses: set[str],
    out_tags: set[str],
    out_roles: set[str],
    out_mechs: set[str],
) -> None:
    """Scan combat effect records (from arts or combat_effects.json) matching fight engine semantics."""
    for ef in eff_list or []:
        if not isinstance(ef, dict):
            continue
        ev_on = str(ef.get("on") or "")
        if ev_on in ("was_hit", "blocked", "evaded"):
            out_roles.add("counter_state")
        if ef.get("held"):
            out_roles.add("setup_combo")
        for act in ef.get("do") or []:
            if not isinstance(act, dict):
                continue
            if "stacks" in act and isinstance(act["stacks"], dict):
                st = act["stacks"]
                el = str(st.get("el") or "").strip().lower()
                side = str(st.get("side") or "foe").strip().lower()
                kd = str(st.get("kind") or ("buff" if side == "own" else "debuff")).strip().lower()
                if el:
                    ce_el = _canon_tag(el)
                    out_stacks.add((ce_el, kd))
                    out_stacks.add(("*", kd))
                    if kd == "debuff":
                        out_roles.add("debuff_status")
                        out_mechs.add("debuff")
                        out_tags.add("debuff")
                        if el == "fire":
                            out_tags.update({"burn", "over_time"})
                        elif el == "wood":
                            out_tags.update({"poison", "over_time"})
                    elif kd == "buff":
                        out_mechs.add("buff")
                        out_tags.add("buff")
            if "status" in act and isinstance(act["status"], dict):
                sid = str(act["status"].get("id") or "").strip().lower()
                if sid:
                    out_statuses.add(sid)
                    out_roles.add("debuff_status")
                    out_mechs.add("statuses")
                    sdef = status_defs.get(sid) or {}
                    if sdef.get("kind") == "curse":
                        out_tags.add("curse")
                    elif sdef.get("kind") == "tick":
                        out_tags.add("over_time")
                    if sid == "bleed":
                        out_tags.add("bleed")
            if "summon" in act or "decoy" in act:
                out_tags.add("companion")
                out_roles.add("companion_summon")
                out_mechs.add("summon")
            if "shield" in act or "protect" in act:
                out_roles.add("defense_guard")
                out_mechs.add("shield")
            if "heal" in act:
                out_roles.add("sustain_cleanse")
                out_mechs.add("heal")
            if "gain_qi" in act:
                out_roles.add("sustain_cleanse")
                out_mechs.add("qi_restore")
            if "cleanse" in act or "move_own_debuffs" in act:
                out_roles.add("sustain_cleanse")
                out_mechs.add("cleanse")
            if "state" in act:
                out_roles.add("counter_state")
                out_mechs.add("states")
            if "counter" in act or "fire_art" in act or "consume" in act or "bank" in act:
                out_roles.add("setup_combo")
            if "stop_clock" in act or "timer" in act:
                out_roles.add("reserve_tempo")
            if "burn_pill" in act:
                out_tags.update({"pill", "debuff"})
                out_roles.add("special_rule")
            if (
                "refuse_down" in act
                or "last_act" in act
                or "last_act_window" in act
                or "return_damage" in act
                or "swap_loadout" in act
                or "copy_foe_art" in act
            ):
                out_roles.add("special_rule")


def _extract_dsl_io(
    records: list[Any] | None,
    stack_aliases: dict[str, set[str]],
) -> tuple[set[str], set[str], set[str]]:
    """Extract (produces, consumes_or_reads, triggers_on) semantic tokens from engine DSL records."""
    produces: set[str] = set()
    consumes: set[str] = set()
    triggers: set[str] = set()

    def _parse_read(read_str: str) -> None:
        rs = str(read_str or "").strip().lower()
        if not rs:
            return
        parts = rs.split(".")
        if len(parts) >= 3:
            if parts[1] in ("buff", "debuff"):
                el_c = _canon_tag(parts[2])
                consumes.add(f"stack:{el_c}:{parts[1]}")
            elif parts[1] == "status":
                consumes.add(f"status:{parts[2]}")
            elif parts[1] == "counter":
                consumes.add(f"counter:{parts[2]}")
            elif parts[1] == "state":
                consumes.add(f"state:{parts[2]}")
        elif rs.endswith("qi_share") or "linh_luc" in rs:
            consumes.add("event:qi")
        elif rs.endswith("hp_share"):
            consumes.add("event:hp_threshold")

    def _walk_cond(cond: Any) -> None:
        if isinstance(cond, dict):
            if "read" in cond:
                _parse_read(str(cond["read"]))
            for k in ("any", "all"):
                if isinstance(cond.get(k), list):
                    for sub in cond[k]:
                        _walk_cond(sub)
        elif isinstance(cond, list):
            for sub in cond:
                _walk_cond(sub)

    for rec in records or []:
        if not isinstance(rec, dict):
            continue
        ev_on = str(rec.get("on") or "").strip().lower()
        if ev_on:
            triggers.add(ev_on)
            if ev_on == "heal_restored":
                consumes.add("event:heal")
            elif ev_on == "overflow":
                consumes.add("event:qi")
            elif ev_on == "shield_broken":
                consumes.add("event:shield")
            elif ev_on == "soul_hit":
                consumes.add("event:soul_hit")
            elif ev_on == "empowered":
                consumes.add("event:empower")
            elif ev_on in ("was_hit", "blocked", "evaded"):
                consumes.add("event:reactive")
            elif ev_on == "status_applied":
                st_f = str((rec.get("filter") or {}).get("status") or "").lower()
                if st_f:
                    consumes.add(f"status:{st_f}")

        flt = rec.get("filter") or {}
        if isinstance(flt, dict):
            if flt.get("kind") == "companion" or "bird" in (flt.get("tags") or []):
                consumes.add("event:companion")
            if flt.get("element"):
                consumes.add(f"elem:{_canon_tag(str(flt['element']))}")

        _walk_cond(rec.get("if"))
        if isinstance(rec.get("scale"), dict) and rec["scale"].get("read"):
            _parse_read(str(rec["scale"]["read"]))

        for act in rec.get("do") or []:
            if not isinstance(act, dict):
                continue
            if "stacks" in act and isinstance(act["stacks"], dict):
                st = act["stacks"]
                el = str(st.get("el") or "").strip().lower()
                side = str(st.get("side") or "foe").strip().lower()
                kd = str(st.get("kind") or ("buff" if side == "own" else "debuff")).strip().lower()
                if el:
                    el_c = _canon_tag(el)
                    produces.add(f"stack:{el_c}:{kd}")
                    for al in stack_aliases.get(el_c, ()):
                        produces.add(f"stack:{al}:{kd}")
            if "status" in act and isinstance(act["status"], dict):
                sid = str(act["status"].get("id") or "").strip().lower()
                if sid:
                    produces.add(f"status:{sid}")
            if "counter" in act and isinstance(act["counter"], dict):
                cid = str(act["counter"].get("id") or "").strip().lower()
                add_v = float(act["counter"].get("add") or 0.0)
                set_v = float(act["counter"].get("set") or 0.0)
                if cid and (add_v > 0.0 or set_v > 0.0):
                    produces.add(f"counter:{cid}")
            if "state" in act and isinstance(act["state"], dict):
                stid = str(act["state"].get("set") or "").strip().lower()
                if stid:
                    produces.add(f"state:{stid}")
            if "consume" in act and isinstance(act["consume"], dict):
                cs = act["consume"]
                if cs.get("el"):
                    el_c = _canon_tag(str(cs["el"]))
                    kd = str(cs.get("kind") or ("buff" if cs.get("side") == "own" else "debuff")).lower()
                    consumes.add(f"stack:{el_c}:{kd}")
                if cs.get("counter"):
                    consumes.add(f"counter:{str(cs['counter']).lower()}")
                if cs.get("status"):
                    consumes.add(f"status:{str(cs['status']).lower()}")
            if "heal" in act:
                produces.add("event:heal")
            if "shield" in act or "protect" in act:
                produces.add("event:shield")
            if "gain_qi" in act:
                produces.add("event:qi")
            if "summon" in act or "decoy" in act:
                produces.add("event:companion")
            if "fire_art" in act:
                produces.add("event:echo")

    return produces, consumes, triggers


def _detect_synergy_links(
    ctx: dict[str, Any],
    data: dict[str, Any],
    warnings: list[dict[str, Any]],
) -> dict[str, Any]:
    """True Engine Synergy (A -> B -> C) Causal Link Detector.

    Inspects the actual compiled rules/effects/tags of active arts, tech effects,
    active sets, named unique items, Keystones, and owned spirit beasts to detect
    three verifiable classes of causal synergy:
      1. ``setup_payoff``: Producer A emits a stack/status/counter/state/heal/shield/soul_hit
         consumed, scaled off, or triggered by a DIFFERENT Consumer B (distinguishing
         ``cross_source`` multi-scripture/layer links from default ``intra_canon`` links).
      2. ``cross_layer_bridge``: A live (non-dead) Set Bonus, Named Unique Item effect,
         Keystone, Tech Passive Effect, or Owned Spirit Beast rewires combat triggers/resources.
      3. ``feedback_loop``: Resource/Qi economy loop, valid echo/recast engine, coexisting
         combined stances, or reactive defense-to-offense loop.
    """
    active_arts: list[dict[str, Any]] = list(ctx.get("active_art_dicts") or [])
    art_origin: dict[str, str] = dict(ctx.get("art_origin_by_id") or {})
    stack_aliases: dict[str, set[str]] = ctx.get("stack_aliases") or {}
    effects_lib: dict[str, dict[str, Any]] = data["effects_lib"]
    named_by_id: dict[str, dict[str, Any]] = data["named_by_id"]
    sets_by_id: dict[str, dict[str, Any]] = data["sets_by_id"]
    nodes_by_id: dict[int, dict[str, Any]] = data["nodes_by_id"]
    cp_by_id: dict[str, dict[str, Any]] = data["cp_by_id"]

    # Identify dead/dormant target slots/effects from linter so dead pieces get ZERO synergy credit!
    dead_slots: set[str] = set()
    dead_culprits: set[str] = set()
    for w in warnings:
        if w["rule_id"] in ("LINT-B02", "LINT-B03", "LINT-B04", "LINT-B06", "LINT-B08", "LINT-B17", "LINT-B19", "LINT-B21", "LINT-B24"):
            if w["severity"] == "P0" or w.get("badge") == "DORMANT_CLAUSE":
                dead_slots.add(str(w["target_slot"]))
                for c in w.get("culprit_ids") or []:
                    dead_culprits.add(str(c))

    # 1. Per-art IO extraction
    art_produces: dict[str, set[str]] = {}
    art_consumes: dict[str, set[str]] = {}
    art_triggers: dict[str, set[str]] = {}
    build_produces: set[str] = set()
    active_art_ids: set[str] = set()
    art_elements: set[str] = set()

    if int(ctx.get("beasts_owned_count") or 0) > 0:
        build_produces.add("event:companion")
    if int(ctx.get("wards_count") or 0) > 0:
        build_produces.add("event:shield")

    for a in active_arts:
        aid = str(a.get("id") or "")
        if not aid:
            continue
        active_art_ids.add(aid)
        el = _canon_tag(str(a.get("element") or ""))
        if el:
            art_elements.add(el)
        prod, cons, trigs = _extract_dsl_io(a.get("effects"), stack_aliases)
        if a.get("buff") and el:
            prod.add(f"stack:{el}:buff")
            for al in stack_aliases.get(el, ()):
                prod.add(f"stack:{al}:buff")
        if a.get("debuff") and el:
            prod.add(f"stack:{el}:debuff")
            for al in stack_aliases.get(el, ()):
                prod.add(f"stack:{al}:debuff")
        for st in a.get("statuses") or []:
            if isinstance(st, dict) and st.get("id"):
                prod.add(f"status:{str(st['id']).lower()}")
        if float(a.get("c_heal") or 0.0) > 0.0:
            prod.add("event:heal")
        if float(a.get("qi_restore") or 0.0) > 0.0:
            prod.add("event:qi")
        if float(a.get("soul_pct") or 0.0) > 0.0 or float(a.get("soul_part") or 0.0) > 0.0:
            prod.add("event:soul_hit")
        if a.get("empower"):
            prod.add("event:empower")
            for sp in a.get("empower") or []:
                if isinstance(sp, dict):
                    if sp.get("debuff") and el:
                        prod.add(f"stack:{el}:debuff")
                    if sp.get("buff") and el:
                        prod.add(f"stack:{el}:buff")
                    for st in (sp.get("statuses") or []) + (sp.get("add_statuses") or []):
                        if isinstance(st, dict) and st.get("id"):
                            prod.add(f"status:{str(st['id']).lower()}")
                    # Empower conditions often read counters/stacks
                    if sp.get("counter"):
                        cons.add(f"counter:{str(sp['counter']).lower()}")
                    if isinstance(sp.get("if"), (dict, list)):
                        _, c2, _ = _extract_dsl_io([{"if": sp["if"]}], stack_aliases)
                        cons.update(c2)
        if a.get("steps"):
            for sp in a.get("steps") or []:
                if isinstance(sp, dict):
                    if sp.get("debuff") and el:
                        prod.add(f"stack:{el}:debuff")
                    if sp.get("buff") and el:
                        prod.add(f"stack:{el}:buff")
                    for st in (sp.get("statuses") or []) + (sp.get("add_statuses") or []):
                        if isinstance(st, dict) and st.get("id"):
                            prod.add(f"status:{str(st['id']).lower()}")
        if a.get("counters"):
            for co in a.get("counters") or []:
                if isinstance(co, dict) and co.get("id"):
                    cid_s = str(co["id"]).lower()
                    # If art has empower/steps and declares a counter, it likely consumes or interacts with it
                    if a.get("empower") or a.get("steps"):
                        cons.add(f"counter:{cid_s}")
        if a.get("states"):
            for st_obj in a.get("states") or []:
                if isinstance(st_obj, dict) and st_obj.get("id"):
                    prod.add(f"state:{str(st_obj['id']).lower()}")

        art_produces[aid] = prod
        art_consumes[aid] = cons
        art_triggers[aid] = trigs
        build_produces.update(prod)

    # 2. Setup -> Payoff Chains between DIFFERENT arts
    cross_source_chains: list[str] = []
    intra_canon_chains: list[str] = []
    seen_pairs: set[tuple[str, str, str]] = set()
    linkable_prefixes = ("stack:", "status:", "counter:", "state:", "event:heal", "event:shield", "event:soul_hit", "event:companion")

    art_ids_sorted = sorted(active_art_ids)
    for prod_id in art_ids_sorted:
        p_toks = {t for t in art_produces.get(prod_id, set()) if t.startswith(linkable_prefixes)}
        if not p_toks:
            continue
        p_src = art_origin.get(prod_id, "")
        for cons_id in art_ids_sorted:
            if cons_id == prod_id:
                continue
            c_toks = {t for t in art_consumes.get(cons_id, set()) if t.startswith(linkable_prefixes)}
            shared = sorted(p_toks & c_toks)
            if not shared:
                continue
            tok = shared[0]
            key = (prod_id, cons_id, tok)
            if key in seen_pairs:
                continue
            seen_pairs.add(key)
            c_src = art_origin.get(cons_id, "")
            label = f"{prod_id}->{cons_id} ({tok})"
            if p_src and c_src and p_src != c_src:
                cross_source_chains.append(f"cross:{label}")
            else:
                intra_canon_chains.append(f"chain:{label}")

    # 3. Build-Enabling Cross-Layer Bridges (Set / Named Unique / Keystone / Spirit Beast / Tech Passive Effect)
    bridges: list[str] = []
    bridge_layers: set[str] = set()
    # Track cross-layer effect producers/consumers so Item/Set/Keystone <-> Art/Set handoffs also register as cross_source chains
    extra_io_nodes: list[tuple[str, str, set[str], set[str]]] = []  # (node_id, origin_layer, prod, cons)

    def _effect_is_live(slot_id: str, ename: str) -> bool:
        if slot_id in dead_slots or f"effect:{ename}" in dead_culprits:
            return False
        ed = effects_lib.get(ename)
        if not isinstance(ed, dict) or ed.get("not_run"):
            return False
        return bool(ed.get("records") or ed.get("stack_alias") or ed.get("art_tag_grant") or ed.get("static") or ed.get("rule"))

    # 3a. Active Set Bonus Effects
    eq_named_set = set(ctx.get("equipped_named_ids") or [])
    for sid in ctx.get("active_set_ids") or []:
        slot = f"set:{sid}"
        if slot in dead_slots:
            continue
        st = sets_by_id.get(sid) or {}
        matched = sum(1 for pc in (st.get("pieces") or []) if pc in eq_named_set)
        for bn in st.get("bonuses") or []:
            if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched and bn.get("effect"):
                ename = lcb._short_eff_name(bn["effect"])
                if _effect_is_live(slot, ename):
                    ed = effects_lib.get(ename) or {}
                    e_prod, e_cons, _ = _extract_dsl_io(ed.get("records"), stack_aliases)
                    io_hit = sorted((e_cons & build_produces) or (e_prod & {t for cs in art_consumes.values() for t in cs}))
                    desc = io_hit[0] if io_hit else "combat_rewire"
                    bridges.append(f"bridge:set:{sid}:{ename}->{desc}")
                    bridge_layers.add("set")
                    extra_io_nodes.append((f"set:{sid}", f"set:{sid}", e_prod, e_cons))

    # 3b. Named Unique Item Effects (or Named Item custom combat arts/wards/reserves)
    for nid in ctx.get("equipped_named_ids") or []:
        slot = f"item:{nid}"
        if slot in dead_slots:
            continue
        it = named_by_id.get(nid) or {}
        for ef in it.get("effects") or []:
            ename = lcb._short_eff_name(ef)
            if _effect_is_live(slot, ename):
                ed = effects_lib.get(ename) or {}
                if ed.get("records") or ed.get("stack_alias") or ed.get("art_tag_grant"):
                    e_prod, e_cons, _ = _extract_dsl_io(ed.get("records"), stack_aliases)
                    io_hit = sorted((e_cons & build_produces) or (e_prod & {t for cs in art_consumes.values() for t in cs}))
                    desc = io_hit[0] if io_hit else "item_trigger"
                    bridges.append(f"bridge:item:{nid}:{ename}->{desc}")
                    bridge_layers.add("item")
                    extra_io_nodes.append((f"item:{nid}", f"item:{nid}", e_prod, e_cons))
        # Named item granting a custom combat art that links into kit
        for aobj in it.get("arts") or []:
            aid = str(aobj.get("id") if isinstance(aobj, dict) else aobj)
            if aid in active_art_ids:
                bridges.append(f"bridge:item_art:{nid}->{aid}")
                bridge_layers.add("item")

    # 3c. Live Keystones
    for tid in ctx.get("valid_targets") or []:
        nd = nodes_by_id.get(tid) or {}
        if nd.get("kind") != "keystone":
            continue
        slot = f"tree:{tid}"
        if slot in dead_slots:
            continue
        ename = lcb._short_eff_name(nd.get("effect") or nd.get("name"))
        if _effect_is_live(slot, ename):
            ed = effects_lib.get(ename) or {}
            e_prod, e_cons, _ = _extract_dsl_io(ed.get("records"), stack_aliases)
            has_alias = bool(ed.get("stack_alias"))
            io_hit = sorted(e_cons & build_produces)
            desc = io_hit[0] if io_hit else ("stack_alias" if has_alias else "keystone_rewire")
            bridges.append(f"bridge:keystone:{ename}->{desc}")
            bridge_layers.add("keystone")
            extra_io_nodes.append((f"ks:{ename}", f"ks:{ename}", e_prod, e_cons))

    # 3d. Owned Spirit Beasts paired with companion / bird / beast kit
    if int(ctx.get("beasts_owned_count") or 0) > 0:
        bridges.append(f"bridge:beast:{','.join(ctx.get('beasts_owned') or [])}->companion")
        bridge_layers.add("beast")

    # 3e. Technique Passive Effects (Layer-unlocked canon passives like Birds Pay Court / Struck It Answers / Empty Mountain's Answer)
    for tobj in ctx.get("all_tech_entries") or []:
        tid_s = str(tobj.get("tech") or "").strip()
        lay = int(tobj.get("layer") or 1)
        tpl = cp_by_id.get(tid_s) or {}
        for ef in (tpl.get("effects") or data["lib_tech_effects"].get(tid_s) or []):
            if isinstance(ef, dict) and int(ef.get("unlock_layer", 1)) > lay:
                continue
            ename = lcb._short_eff_name(ef)
            if _effect_is_live(f"tech:{tid_s}", ename):
                ed = effects_lib.get(ename) or {}
                if ed.get("records") or ed.get("art_tag_grant") or ed.get("stack_alias"):
                    e_prod, e_cons, _ = _extract_dsl_io(ed.get("records"), stack_aliases)
                    bridges.append(f"bridge:tech:{tid_s}:{ename}")
                    bridge_layers.add("tech_effect")
                    extra_io_nodes.append((f"tech_eff:{ename}", f"tech:{tid_s}", e_prod, e_cons))

    # 3f. Cross-layer handoffs between Set / Item / Keystone / Tech Passive and Arts (e.g. item -> counter -> set)
    all_io_nodes: list[tuple[str, str, set[str], set[str]]] = [
        (aid, art_origin.get(aid, f"art:{aid}"), art_produces.get(aid, set()), art_consumes.get(aid, set()))
        for aid in art_ids_sorted
    ] + extra_io_nodes
    for p_id, p_orig, p_raw, _ in all_io_nodes:
        p_toks = {t for t in p_raw if t.startswith(linkable_prefixes)}
        if not p_toks:
            continue
        for c_id, c_orig, _, c_raw in extra_io_nodes:
            if c_id == p_id or c_orig == p_orig:
                continue
            c_toks = {t for t in c_raw if t.startswith(linkable_prefixes)}
            shared = sorted(p_toks & c_toks)
            if shared:
                key = (p_id, c_id, shared[0])
                if key not in seen_pairs:
                    seen_pairs.add(key)
                    cross_source_chains.append(f"cross:{p_id}->{c_id} ({shared[0]})")
    for p_id, p_orig, p_raw, _ in extra_io_nodes:
        p_toks = {t for t in p_raw if t.startswith(linkable_prefixes)}
        if not p_toks:
            continue
        for c_id in art_ids_sorted:
            c_orig = art_origin.get(c_id, f"art:{c_id}")
            if c_id == p_id or c_orig == p_orig:
                continue
            c_toks = {t for t in art_consumes.get(c_id, set()) if t.startswith(linkable_prefixes)}
            shared = sorted(p_toks & c_toks)
            if shared:
                key = (p_id, c_id, shared[0])
                if key not in seen_pairs:
                    seen_pairs.add(key)
                    cross_source_chains.append(f"cross:{p_id}->{c_id} ({shared[0]})")

    # 4. Resource / Tempo / Trigger Feedback Loops
    loops: list[str] = []
    loop_types: set[str] = set()

    # 4a. Qi Economy / Dual-Resource Loop (qi_restore/gain_qi/overflow paired with costly spender or HP-cost + heal)
    has_qi_gen = "event:qi" in build_produces
    has_costly = any(
        float(a.get("cost_share") or 0.0) >= 0.12 or "costly" in [str(t).lower() for t in (a.get("tags") or [])]
        for a in active_arts
    )
    has_overflow = any("overflow" in art_triggers.get(aid, set()) for aid in active_art_ids)
    has_hp_cost = any(float(a.get("hp_cost") or 0.0) > 0.0 for a in active_arts)
    if (has_qi_gen and (has_costly or has_overflow)) or (has_hp_cost and "event:heal" in build_produces):
        loops.append("loop:resource_economy")
        loop_types.add("resource")

    # 4b. Valid Echo / Recast / Held-Combo Engine
    water_arts_cnt = sum(1 for a in active_arts if _canon_tag(str(a.get("element") or "")) == "water")
    has_valid_backwash = "backwash-seal" in active_art_ids and water_arts_cnt >= 2
    has_valid_cloud_echo = "cloud-in-the-pool" in active_art_ids and (
        len(active_art_ids - {"cloud-in-the-pool"}) >= 1 or len(ctx.get("active_rolled_art_dicts") or []) >= 1
    )
    has_valid_held_or_echo = any(
        any(isinstance(ef, dict) and (ef.get("held") or any(isinstance(ac, dict) and "fire_art" in ac for ac in (ef.get("do") or []))) for ef in (a.get("effects") or []))
        for a in active_arts
        if str(a.get("id") or "") != "cloud-in-the-pool"
    )
    has_second_spring_chain = "second-spring" in active_art_ids and (
        sum(1 for a in active_arts if float(a.get("c_heal") or 0.0) > 0.0 or "event:heal" in art_produces.get(str(a.get("id") or ""), set())) >= 2
    )
    if has_valid_backwash or has_valid_cloud_echo or has_valid_held_or_echo or has_second_spring_chain:
        loops.append("loop:echo_recast_combo")
        loop_types.add("echo")

    # 4c. Coexisting Combined Stances
    coexist_present = active_art_ids & lcb.COEXISTING_STANCE_IDS
    if len(coexist_present) >= 2:
        loops.append(f"loop:coexisting_stances({','.join(sorted(coexist_present))})")
        loop_types.add("stance")

    # 4d. Reactive Defense -> Offense Loop (was_hit / blocked / evaded / shield_broken with guard/ward/shield)
    has_reactive_art_or_eff = any(
        bool(art_triggers.get(aid, set()) & {"was_hit", "blocked", "evaded", "shield_broken"})
        for aid in active_art_ids
    ) or any(
        any(
            isinstance(r, dict) and str(r.get("on") or "") in ("was_hit", "blocked", "evaded", "shield_broken")
            for r in ((effects_lib.get(en) or {}).get("records") or [])
        )
        for en in (ctx.get("held_effect_names") or [])
        if f"effect:{en}" not in dead_culprits
    )
    if has_reactive_art_or_eff and ("event:shield" in build_produces or "defense_guard" in (ctx.get("combat_roles") or [])):
        loops.append("loop:reactive_defense")
        loop_types.add("reactive")

    # 5. Compute True Engine Synergy Score (0.0 .. 2.5)
    n_intra = len(intra_canon_chains)
    n_cross = len(cross_source_chains)
    n_bridges = len(bridges)
    n_bridge_layers = len(bridge_layers)
    n_loop_types = len(loop_types)

    # Intra-canon default synergy: diminishing returns, capped at 0.55
    s_intra = 0.0
    if n_intra >= 1:
        s_intra = min(0.55, 0.30 + 0.15 * min(n_intra - 1, 1) + 0.10 * max(0, min(n_intra - 2, 1)))

    # Cross-scripture causal chains: high value (up to 0.90)
    s_cross = min(0.90, 0.48 * n_cross)

    # Live Cross-Layer Bridges (Set / Named Item / Keystone / Beast / Tech Passive Effect): up to 1.20
    s_bridge = min(1.20, 0.45 * n_bridge_layers + 0.18 * max(0, n_bridges - n_bridge_layers))

    # Resource / Tempo / Trigger Feedback Loops: up to 0.70
    s_loop_bonus = min(0.70, 0.38 * n_loop_types)

    s_engine = s_intra + s_cross + s_bridge + s_loop_bonus

    # Plain single-scripture stat-stick guard:
    # If ZERO cross-scripture causal chains AND ZERO live cross-layer bridges (no Set/Unique/KS/Beast/TechEffect),
    # cap Engine Synergy at 1.15 / 2.5 so generic 1-canon clones (e.g. w28 Verdant Cycle) cannot masquerade as apex engines!
    if n_cross == 0 and n_bridges == 0:
        s_engine = min(s_engine, 1.15)

    s_engine = round(min(2.50, max(0.0, s_engine)), 3)

    all_links = (bridges[:5] + cross_source_chains[:4] + loops[:3] + intra_canon_chains[:3])[:10]
    return {
        "S_syn_engine": s_engine,
        "synergy_links": all_links,
        "cross_source_chains_count": n_cross,
        "intra_canon_chains_count": n_intra,
        "cross_layer_bridges_count": n_bridges,
        "cross_layer_bridge_layers": sorted(bridge_layers),
        "feedback_loops_count": n_loop_types,
    }


def _gate(
    gate_id: str,
    axis: str,
    label_en: str,
    label_vi: str,
    passed: bool,
    detail: str,
) -> dict[str, Any]:
    return {
        "id": gate_id,
        "axis": axis,
        "label_en": label_en,
        "label_vi": label_vi,
        "passed": bool(passed),
        "detail": detail,
    }


def evaluate_build_checklist(
    m: dict[str, Any],
) -> tuple[int, list[dict[str, Any]], list[dict[str, Any]]]:
    """Evaluate Pass 3 (v3.1) Decoupled Authoring Depth checklist (Levels 0..10).

    Retires legacy Pass 2 bloat gates (``lv5_multi_tech``, ``lv6_tag_baseline``,
    ``lv7_mechanic_kit``, ``lv8_deep_dao_do`` keystone quota, ``lv8_mechanic_depth``,
    ``lv9_interactive_loop``) per Section 2.1 of REDESIGNED-SCORING-CRITERIA.md.
    """
    kind = m["kind"]
    is_beast = kind == "beast"

    # --- Level 1: Skeleton Build ---
    person_lv1 = (
        m["has_build"]
        and m["has_root"]
        and bool(m["archetype"])
        and bool(m["main_tech"])
        and m["gear_count"] >= 1
        and bool(m["tree_start"])
    )
    beast_lv1 = is_beast and m["has_root"] and m["has_beast_combat"] and m["has_beast_strikes"]
    lv1_ok = beast_lv1 if is_beast else person_lv1
    lv1_detail = (
        f"beast root={m['has_root']}, strikes={m['beast_strikes'] or 'none'}, power_share={m['beast_power_share']}"
        if is_beast
        else (
            f"build={m['has_build']}, root={m['has_root']}, arch={m['archetype'] or '-'}, "
            f"main={m['main_tech'] or '-'}, gear={m['gear_count']}, start={m['tree_start'] or '-'}"
        )
    )
    lv1_gates = [
        _gate(
            "lv1_build_skeleton",
            "foundation",
            "Authored build skeleton (root, archetype, main tech, >=1 gear, tree.start) or Spirit Beast root+combat",
            "Khung lối tu biên soạn (linh căn, hình mẫu, công pháp chính, >=1 pháp bảo, khởi Đạo Đồ) hoặc Linh Thú có chiến đấu",
            lv1_ok,
            lv1_detail,
        )
    ]

    # --- Level 2: Archetype-Fitted ---
    person_lv2 = (
        m["aux_count"] >= 1
        or m["gear_count"] >= 2
        or m["skills_count"] >= 1
        or m["note_len"] > 0
        or m["has_variant_root"]
        or m["combat_traits_count"] >= 2
    )
    beast_lv2 = beast_lv1 and m["beast_power_share"] > 0.0
    lv2_ok = beast_lv2 if is_beast else person_lv2
    lv2_parts: list[str] = []
    if is_beast:
        if beast_lv2:
            lv2_parts.append(f"beast_combat(strikes={m['beast_strikes']}, share={m['beast_power_share']})")
    else:
        if m["aux_count"] >= 1:
            lv2_parts.append(f"aux={m['aux_count']}")
        if m["gear_count"] >= 2:
            lv2_parts.append(f"gear={m['gear_count']}")
        if m["skills_count"] >= 1:
            lv2_parts.append(f"skills={m['skills_count']}")
        if m["note_len"] > 0:
            lv2_parts.append(f"note={m['note_len']}c")
        if m["has_variant_root"]:
            lv2_parts.append("variant_root")
        if m["combat_traits_count"] >= 2:
            lv2_parts.append(f"combat_traits={m['combat_traits_count']}")
    lv2_gates = [
        _gate(
            "lv2_archetype_customization",
            "foundation",
            ">=1 customization beyond bare skeleton (aux, gear>=2, skills, note, variant root, or >=2 combat traits); or beast combat",
            ">=1 tùy biến vượt khung sơ khai (phụ công, >=2 bảo vật, kỹ nghệ, ghi chú, biến dị linh căn, >=2 đặc chất); hoặc linh thú",
            lv2_ok,
            ", ".join(lv2_parts) if lv2_parts else "bare skeleton only",
        )
    ]

    # --- Level 3: Multi-Piece Kit ---
    beast_lv3 = beast_lv2 and m["beast_combat_note_len"] > 0
    lv3_ok = beast_lv3 if is_beast else (m["customization_layers_count"] >= 2)
    lv3_detail = (
        f"beast strikes={m['beast_strikes']}, combat_note={m['beast_combat_note_len']}c"
        if is_beast
        else (
            f"{m['customization_layers_count']}/2 layers ("
            + (", ".join(m["customization_layers"]) if m["customization_layers"] else "none")
            + ")"
        )
    )
    lv3_gates = [
        _gate(
            "lv3_multi_piece_kit",
            "techniques",
            ">=2 customization layers (aux, gear>=2, skills, note>=20, variant root, named item, Dao, tree targets, thien_phu) OR beast strikes+note",
            ">=2 lớp tùy biến (phụ công, >=2 trang bị, kỹ nghệ, ghi chú>=20, biến dị, bảo vật hữu danh, Đạo, mục tiêu Đạo Đồ, thiên phú) HOẶC linh thú đủ chiêu+ghi chú",
            lv3_ok,
            lv3_detail,
        )
    ]

    # --- Level 4: Stat & Tree Crafted ---
    lv4_tp_ok = m["has_full_thien_phu"]
    lv4_tree_ok = m["tree_targets_count"] >= 3
    lv4_gates = [
        _gate(
            "lv4_thien_phu",
            "foundation",
            "Hand-authored 6-stat thien_phu",
            "Đủ 6 chỉ số thiên phú biên soạn tay",
            lv4_tp_ok,
            f"thien_phu={m['thien_phu_count']}/6",
        ),
        _gate(
            "lv4_tree_route",
            "dao",
            "Explicit Đạo Đồ target route (tree.targets >=3)",
            "Lộ trình mục tiêu Đạo Đồ rõ ràng (tree.targets >=3)",
            lv4_tree_ok,
            f"tree.targets={m['tree_targets_count']}/3 (ks={m['keystones_count']}, notables={m['notables_count']})",
        ),
    ]

    # --- Level 5: Authored Kit (lv5_multi_tech RETIRED!) ---
    lv5_focus_ok = m["note_len"] >= 20 or m["skills_count"] >= 1 or m["has_any_dao"]
    lv5_arts_ok = m["unlocked_arts_count"] >= 2
    lv5_gates = [
        _gate(
            "lv5_build_focus",
            "foundation",
            "Authored build focus (note >=20 chars OR skills >=1 OR any valid Dao)",
            "Định hướng lối tu rõ rệt (ghi chú >=20 ký tự HOẶC kỹ nghệ >=1 HOẶC có Đại Đạo)",
            lv5_focus_ok,
            f"note={m['note_len']}/20c, skills={m['skills_count']}, any_dao={m['has_any_dao']}",
        ),
        _gate(
            "lv5_active_arts",
            "techniques",
            "Authored active combat arts (>=2 unlocked combat arts)",
            "Bộ chiêu thức thực chiến (>=2 chiêu đã mở khóa)",
            lv5_arts_ok,
            f"arts={m['unlocked_arts_count']}/2",
        ),
    ]

    # --- Level 6: Signature Identity (lv6_tag_baseline RETIRED!) ---
    lv6_pillar_ok = (
        m["named_gear_count"] >= 1
        or m["has_any_dao"]
        or m["keystones_count"] >= 1
        or m["beasts_owned_count"] >= 1
        or m["active_sets_count"] >= 1
    )
    lv6_parts: list[str] = []
    if m["named_gear_count"] >= 1:
        lv6_parts.append(f"named_gear={m['named_gear_count']}")
    if m["active_sets_count"] >= 1:
        lv6_parts.append(f"sets={m['active_sets_count']}")
    if m["has_any_dao"]:
        lv6_parts.append(f"dao={m['canonical_dao'] or m['ways_unlocked_count']}")
    if m["keystones_count"] >= 1:
        lv6_parts.append(f"keystones={m['keystones_count']}")
    if m["beasts_owned_count"] >= 1:
        lv6_parts.append(f"beasts={m['beasts_owned_count']}")
    lv6_gates = [
        _gate(
            "lv6_signature_pillar",
            "gear",
            ">=1 signature pillar (named_gear >=1, active_sets >=1, any Dao, Đạo Đồ keystone >=1, or owned spirit beast >=1)",
            ">=1 trụ cột bản sắc (pháp bảo hữu danh >=1, Bộ Pháp Bảo, Đại Đạo, Keystone Đạo Đồ, hoặc linh thú chiến đấu)",
            lv6_pillar_ok,
            ", ".join(lv6_parts) if lv6_parts else "named=0, sets=0, dao=none, ks=0, beasts=0",
        ),
    ]

    # --- Level 7: Deep Custom Authoring (lv7_mechanic_kit RETIRED!) ---
    custom_layers: list[str] = []
    if m["named_gear_count"] >= 2:
        custom_layers.append("named>=2")
    if m["active_sets_count"] >= 1:
        custom_layers.append("active_set")
    if m["tree_targets_count"] >= 5:
        custom_layers.append("tree>=5")
    if m["has_canonical_dao"]:
        custom_layers.append("canonical_dao")
    if m["note_len"] >= 40:
        custom_layers.append("note>=40")
    if (m["wards_count"] + m["reserve_arts_count"]) >= 1:
        custom_layers.append("ward_or_reserve")
    if m["beasts_owned_count"] >= 1:
        custom_layers.append("owned_beast")
    lv7_ok = len(custom_layers) >= 2
    lv7_gates = [
        _gate(
            "lv7_custom_authoring_layers",
            "gear",
            ">=2 deep custom authoring layers (named>=2, active_set, tree>=5, canonical_dao, note>=40, ward/reserve, owned_beast)",
            ">=2 lớp biên soạn chuyên sâu (bảo vật>=2, Bộ, Đạo Đồ>=5, Đạo chính, ghi chú>=40, hộ thuẫn/dự trữ, linh thú)",
            lv7_ok,
            f"{len(custom_layers)}/2 layers ({', '.join(custom_layers) if custom_layers else 'none'})",
        ),
    ]

    # --- Level 8: Boss / Flagship Breadth (lv8_deep_dao_do KS quota & lv8_mechanic_depth RETIRED!) ---
    lv8_gear_ok = m["named_gear_count"] >= 2 and m["custom_gear_mechanics_count"] >= 1
    lv8_tree_ok = m["tree_targets_count"] >= 6
    lv8_dao_ok = m["has_canonical_dao"] and (m["ways_unlocked_count"] >= 1 or m["has_scripted_dao"])
    lv8_note_ok = m["note_len"] >= 40
    lv8_breadth_ok = (
        (m["wards_count"] + m["reserve_arts_count"]) >= 1
        or m["set_bonus_effects_count"] >= 1
        or m["custom_item_features_count"] >= 2
    )
    lv8_buildable_ok = bool(m["player_buildable"])
    lv8_gates = [
        _gate(
            "lv8_named_artifacts",
            "gear",
            ">=2 Named Artifacts with >=1 custom item effect/art/ward or active Set bonus effect",
            ">=2 pháp bảo hữu danh kèm >=1 hiệu ứng/chiêu/hộ thuẫn riêng hoặc hiệu ứng Bộ Pháp Bảo",
            lv8_gear_ok,
            f"named={m['named_gear_count']}/2, custom_mech={m['custom_gear_mechanics_count']}/1",
        ),
        _gate(
            "lv8_tree_depth",
            "dao",
            "Deep Đạo Đồ plan (tree.targets >=6; zero Keystone bloat quota)",
            "Đạo Đồ chuyên sâu (tree.targets >=6; không ép Keystone)",
            lv8_tree_ok,
            f"targets={m['tree_targets_count']}/6 (ks={m['keystones_count']})",
        ),
        _gate(
            "lv8_active_way",
            "dao",
            "Active or Scripted Way (canonical_dao AND (ways_unlocked >=1 OR scripted_dao))",
            "Đại Đạo hoạt động hoặc kịch bản (canonical_dao VÀ (ways_unlocked >=1 HOẶC scripted_dao))",
            lv8_dao_ok,
            f"canon={m['canonical_dao'] or '-'}, unlocked={m['ways_unlocked_count']}, scripted={m['has_scripted_dao']}",
        ),
        _gate(
            "lv8_build_thesis",
            "foundation",
            "Authored build thesis (note >=40 chars)",
            "Luận điểm lối tu biên soạn (ghi chú >=40 ký tự)",
            lv8_note_ok,
            f"note={m['note_len']}/40 chars",
        ),
        _gate(
            "lv8_boss_breadth",
            "tactics",
            "Encounter breadth (wards+reserves >=1 OR active set effect >=1 OR custom item features >=2)",
            "Chiều rộng thực chiến (hộ thuẫn/dự trữ >=1 HOẶC hiệu ứng Bộ >=1 HOẶC >=2 cơ chế bảo vật)",
            lv8_breadth_ok,
            f"wards+res={m['wards_count']+m['reserve_arts_count']}, set_eff={m['set_bonus_effects_count']}, item_feat={m['custom_item_features_count']}",
        ),
        _gate(
            "lv8_player_buildable",
            "foundation",
            "Player-buildable catalog pieces (all items & techniques valid and obtainable)",
            "Người chơi dựng lại được (toàn bộ pháp bảo & công pháp hợp lệ, không cấm NPC)",
            lv8_buildable_ok,
            f"player_buildable={m['player_buildable']}",
        ),
    ]

    # --- Level 9: Full Armory & Lore Completeness (lv9_interactive_loop RETIRED!) ---
    intentional_partial_regalia = (
        m["named_gear_count"] >= 2 and m["active_sets_count"] >= 1 and m["holder_bound_count"] >= 2
    )
    lv9_armory_ok = m["named_gear_count"] >= 3 or intentional_partial_regalia
    lv9_way_ok = m["ways_unlocked_count"] >= 1
    lv9_thesis_ok = m["note_len"] >= 80
    lv9_clean_ok = int(m.get("p0_count") or 0) == 0
    lv9_gates = [
        _gate(
            "lv9_full_armory",
            "gear",
            "Full 3/3 Named Artifacts OR intentional partial-regalia (>=2 holder-bound with active Set)",
            "Đủ 3/3 pháp bảo hữu danh HOẶC bộ pháp bảo khuyết có chủ đích (>=2 định danh chủ sở hữu kèm Bộ)",
            lv9_armory_ok,
            f"named={m['named_gear_count']}/3, holder_bound={m['holder_bound_count']}, active_sets={m['active_sets_count']}",
        ),
        _gate(
            "lv9_unlocked_way",
            "dao",
            "Unlocked Way (ways_unlocked >=1)",
            "Đã ngộ Đại Đạo (ways_unlocked >=1)",
            lv9_way_ok,
            f"ways_unlocked={m['ways_unlocked_count']}/1 ({', '.join(m['ways_unlocked']) if m['ways_unlocked'] else 'none'})",
        ),
        _gate(
            "lv9_detailed_thesis",
            "foundation",
            "Detailed build thesis (note >=80 chars)",
            "Luận điểm lối tu chi tiết (ghi chú >=80 ký tự)",
            lv9_thesis_ok,
            f"note={m['note_len']}/80 chars",
        ),
        _gate(
            "lv9_zero_p0_lints",
            "tactics",
            "Zero P0 static build lint traps (LINT-B01..B25)",
            "Không có lỗi cạm bẫy P0 (LINT-B01..B25)",
            lv9_clean_ok,
            f"p0_count={int(m.get('p0_count') or 0)}",
        ),
    ]

    # --- Level 10: Complete Masterwork Build ---
    lv10_diag_ok = m["has_authored_diagram"]
    lv10_gates = [
        _gate(
            "lv10_authored_diagram",
            "tactics",
            "Hand-authored Combat Formation Diagram (cast_builds.diagram, cast_builds.gd:236)",
            "Trận Đồ Chiến Đấu biên soạn tay (cast_builds.diagram, cast_builds.gd:236)",
            lv10_diag_ok,
            f"diagram={m['authored_diagram_id'] or 'none'}",
        )
    ]

    all_level_gates = [
        (1, lv1_gates),
        (2, lv2_gates),
        (3, lv3_gates),
        (4, lv4_gates),
        (5, lv5_gates),
        (6, lv6_gates),
        (7, lv7_gates),
        (8, lv8_gates),
        (9, lv9_gates),
        (10, lv10_gates),
    ]

    checklist: list[dict[str, Any]] = []
    cumulative_ok = True
    achieved_level = 0

    for lv, gates in all_level_gates:
        local_ok = all(g["passed"] for g in gates)
        cumulative_ok = cumulative_ok and local_ok
        if cumulative_ok:
            achieved_level = lv
        checklist.append(
            {
                "level": lv,
                "passed": cumulative_ok,
                "level_gates_passed": local_ok,
                "gates": gates,
            }
        )

    if achieved_level < 10:
        next_entry = checklist[achieved_level]
        next_level_gaps = [g for g in next_entry["gates"] if not g["passed"]]
    else:
        next_level_gaps = []

    return achieved_level, checklist, next_level_gaps


def assign_build_level(m: dict[str, Any]) -> int:
    """Assign a deterministic decoupled Authoring Depth Level (0..10)."""
    level, _, _ = evaluate_build_checklist(m)
    return level


def _score_v3_1_build(
    m: dict[str, Any],
    syn_info: dict[str, Any],
    warnings: list[dict[str, Any]],
) -> dict[str, Any]:
    """Compute Synergy-First v3.1 Mechanical Craft (0–10), 3-bar readout, mimic_tier & badges."""
    if m["kind"] == "dead" or not m["has_build"]:
        return {
            "v3_craft_score": 0.0,
            "synergy_score": 0.0,
            "viability_score": 0.0,
            "clarity_score": 0.0,
            "v3_score_breakdown": {
                "S_syn": 0.0,
                "S_syn_align": 0.0,
                "S_syn_engine": 0.0,
                "S_elo": 0.0,
                "S_loop": 0.0,
                "S_ux": 0.0,
                "p1_deduction": 0.0,
                "p0_cap": None,
            },
            "v3_mimic_tier": "unauthored" if m["kind"] != "beast" else "partial",
            "stature_badge": "HONEST",
            "role_tag": "COMBAT",
            "dev_badges": [],
            "axis3_world_integrity": 0.0,
        }

    p0_warnings = [w for w in warnings if w["severity"] == "P0"]
    p1_warnings = [w for w in warnings if w["severity"] == "P1"]
    badge_warnings = [w for w in warnings if w["severity"] == "BADGE"]
    p0_rule_ids = {w["rule_id"] for w in p0_warnings}
    n_p0 = len(p0_warnings)
    n_p1 = len(p1_warnings)

    # Role tag: ARTISAN / PACIFIST / COMBAT
    craft_notables = int(m.get("craft_notables_count") or 0)
    archetype_s = str(m.get("archetype") or "")
    dmg_arts_cnt = int(m.get("damaging_arts_count") or 0)
    soul_arts_cnt = int(m.get("soul_arts_count") or 0)
    if craft_notables >= 4 or (craft_notables >= 3 and archetype_s in ("dan_su", "luyen_khi", "phu_su")):
        role_tag = "ARTISAN"
    elif dmg_arts_cnt == 0 and soul_arts_cnt == 0 and int(m.get("heal_arts_count") or 0) >= 2:
        role_tag = "PACIFIST"
    else:
        role_tag = "COMBAT"

    # Effective stage-normalized Elo floor
    eff_elo_pct = float(m.get("eff_elo_pct") or 0.0)
    eff_vs_med = m.get("eff_vs_median")
    global_rank = m.get("global_rank")
    is_top5 = global_rank is not None and int(global_rank) <= 5
    has_elo = m.get("elo") is not None

    if role_tag == "ARTISAN":
        viable_floor_ok = bool(
            has_elo and (eff_elo_pct >= 0.30 or (eff_vs_med is not None and float(eff_vs_med) >= 0.85) or is_top5)
        )
    else:
        viable_floor_ok = bool(
            has_elo and (eff_elo_pct >= 0.35 or (eff_vs_med is not None and float(eff_vs_med) >= 0.90) or is_top5)
        )
    viable_strong_ok = bool(
        has_elo and (eff_elo_pct >= 0.65 or (eff_vs_med is not None and float(eff_vs_med) >= 1.00) or is_top5)
    )

    # -------------------------------------------------------------------------
    # 1. S_syn (0.0 .. 4.0) — #1 WEIGHT! Alignment (0..1.5) + True Engine Synergy (0..2.5)
    # -------------------------------------------------------------------------
    focal_layers = int(m.get("focal_layers") or 0)
    enabler_layers = int(m.get("enabler_layers") or 0)
    dead_mods = int(m.get("scoped_mods_dead") or 0)

    s_align = 0.22 * min(focal_layers, 5) + 0.08 * min(enabler_layers, 4)
    if dead_mods == 0:
        s_align += 0.22
    else:
        s_align -= min(1.25, 0.22 * dead_mods)
    s_align = round(min(1.50, max(0.0, s_align)), 3)

    s_engine = float(syn_info.get("S_syn_engine") or 0.0)
    s_syn = round(min(4.0, max(0.0, s_align + s_engine)), 3)

    # -------------------------------------------------------------------------
    # 2. S_elo (0.0 .. 2.5) — Stage-Normalized Viability Floor (saturating at 92%)
    # -------------------------------------------------------------------------
    if has_elo:
        # Protect tiny-realm global top-5 legends (e.g. Hóa Thần N=3) from 1/N percentile distortion
        elo_score_pct = max(eff_elo_pct, 0.85) if is_top5 else eff_elo_pct
        s_elo = 2.5 * ((min(elo_score_pct, 0.92) / 0.92) ** 0.95)
        if role_tag == "ARTISAN" and viable_floor_ok:
            s_elo = min(2.5, s_elo + 0.35)
    else:
        s_elo = 0.0
    s_elo = round(min(2.5, max(0.0, s_elo)), 3)

    # -------------------------------------------------------------------------
    # 3. S_loop (0.0 .. 2.0) — Goldilocks Loop Integrity
    # -------------------------------------------------------------------------
    n_arts = int(m.get("active_non_vanilla_arts_count") or 0)
    roles = int(m.get("combat_roles_count") or 0)
    dmech = int(m.get("distinct_mechanics_count") or 0)
    ks_cnt = int(m.get("keystones_count") or 0)
    fb_loops = int(syn_info.get("feedback_loops_count") or 0)

    if 3 <= n_arts <= 7:
        loop_base = 1.45
    elif n_arts == 2:
        if (roles >= 2 and dmech >= 2) or fb_loops >= 1:
            loop_base = 1.35
        else:
            loop_base = 0.85
    elif 8 <= n_arts <= 9:
        loop_base = 1.05
    elif n_arts >= 10:
        loop_base = 0.75
    else:
        loop_base = 0.20

    role_rich = min(0.55, 0.13 * min(roles, 3) + 0.055 * min(dmech, 3))
    ks_pen = 0.0
    if ks_cnt >= 3 or (ks_cnt >= 2 and n_p0 > 0):
        ks_pen = min(0.85, 0.30 * (ks_cnt - 1))
    s_loop = round(min(2.0, max(0.0, loop_base + role_rich - ks_pen)), 3)

    # -------------------------------------------------------------------------
    # 4. S_ux (0.0 .. 1.5) — Readability & Pilotability
    # -------------------------------------------------------------------------
    words = int(m.get("active_rule_words") or 0)
    ux_words = 0.65 if words <= 450 else (0.35 if words <= 650 else 0.0)
    ux_ks = 0.35 if ks_cnt <= 1 else 0.0
    ux_bar = 0.50 if (2 <= n_arts <= 7) else (0.15 if (8 <= n_arts <= 9) else 0.0)
    s_ux = round(min(1.5, ux_words + ux_ks + ux_bar), 3)

    # -------------------------------------------------------------------------
    # 5. Minor P1 deduction & Hard P0 caps (ALWAYS override raw Elo!)
    # -------------------------------------------------------------------------
    p1_ded = round(min(1.20, 0.30 * n_p1), 3)
    raw_craft = s_syn + s_elo + s_loop + s_ux - p1_ded
    craft = max(0.0, min(10.0, raw_craft))

    p0_cap: float | None = None
    if "LINT-B22" in p0_rule_ids:
        p0_cap = 3.5
        craft = min(craft, 3.5)
    elif n_p0 > 0:
        p0_cap = 4.8
        craft = min(craft, 4.8)
    craft = round(craft, 2)

    # Normalized 0.0-10.0 3-bar readout for Compendium UI
    synergy_score = round(s_syn / 4.0 * 10.0, 2)
    viability_score = round(s_elo / 2.5 * 10.0, 2)
    clarity_score = round((s_loop + s_ux) / 3.5 * 10.0, 2)

    # -------------------------------------------------------------------------
    # 6. Stature Badge & Dev Badges
    # -------------------------------------------------------------------------
    badge_set = {str(w.get("badge") or "") for w in warnings if w.get("badge")}
    elo_vs_med = m.get("elo_vs_median")
    realm = str(m.get("realm") or "")
    tier = str(m.get("tier") or "")
    is_heroine = bool(m.get("is_heroine"))
    is_flagship = tier == "A" or is_heroine or bool(m.get("great_sect_master_of"))

    if "OVERTUNED" in badge_set:
        stature_badge = "OVERTUNED"
    elif is_flagship and has_elo and eff_elo_pct < 0.35 and not is_top5:
        stature_badge = "UNDERSTATURED"
    elif "UNDERSTATURED" in badge_set and not viable_floor_ok:
        stature_badge = "UNDERSTATURED"
    elif not viable_floor_ok:
        stature_badge = "UNDERPOWERED"
    elif elo_vs_med is not None and float(elo_vs_med) > 1.25:
        stature_badge = "HOT"
    else:
        stature_badge = "HONEST"

    dev_badges: list[str] = sorted(
        b for b in badge_set if b in ("CLONE_CLUSTER", "ENGINE_SYSTEM_GAP", "DORMANT_CLAUSE", "POLARIZED")
    )

    # -------------------------------------------------------------------------
    # 7. v3.1 Mimic Tier ("Copy-Without-Regret" — 100% decoupled from build_depth)
    # -------------------------------------------------------------------------
    non_dilution_ok = (2 <= n_arts <= 7) or (synergy_score >= 8.0 and dead_mods == 0 and words <= 650)
    # Truthful absolute stage-peer Elo collapse (replaces forced bottom-12% percentile quota):
    # >= 8,000 Elo below same-(realm, stage) peer median = catastrophic collapse;
    # >= 5,000 Elo below peer median combined with weak mechanical craft (< 6.0) = low-craft collapse.
    elo_stage_deficit = m.get("elo_stage_deficit")
    severe_elo_collapse = bool(
        has_elo
        and elo_stage_deficit is not None
        and not viable_floor_ok
        and role_tag != "ARTISAN"
        and not is_top5
        and (
            float(elo_stage_deficit) >= 8000.0
            or (float(elo_stage_deficit) >= 5000.0 and craft < 6.0)
        )
    )

    if n_p0 > 0 or not m.get("player_buildable") or severe_elo_collapse:
        mimic_tier = "trap"
    elif (
        craft >= 8.0
        and synergy_score >= 7.0
        and viable_strong_ok
        and dead_mods <= 2
        and non_dilution_ok
    ):
        mimic_tier = "apex"
    elif craft >= 7.0 and viable_floor_ok:
        mimic_tier = "high"
    elif craft >= 5.5 and viable_floor_ok:
        mimic_tier = "solid"
    else:
        mimic_tier = "partial"

    # -------------------------------------------------------------------------
    # 8. Internal Dev QA Axis 3 (World & Progression Integrity 0.0-10.0)
    # -------------------------------------------------------------------------
    axis3 = 10.0
    if "CLONE_CLUSTER" in dev_badges:
        axis3 -= 2.5
    if stature_badge == "OVERTUNED":
        evm = float(elo_vs_med or 1.8)
        axis3 -= min(3.5, 1.5 + max(0.0, evm - 1.5) * 2.0)
    if stature_badge == "UNDERSTATURED":
        axis3 -= 2.5
    if (is_heroine or realm in ("nguyen_anh", "hoa_than")) and int(m.get("named_gear_count") or 0) == 0:
        axis3 -= 1.5
    if n_p0 > 0:
        axis3 -= min(3.0, 1.5 * n_p0)
    axis3 = round(max(0.0, min(10.0, axis3)), 2)

    return {
        "v3_craft_score": craft,
        "synergy_score": synergy_score,
        "viability_score": viability_score,
        "clarity_score": clarity_score,
        "v3_score_breakdown": {
            "S_syn": s_syn,
            "S_syn_align": s_align,
            "S_syn_engine": s_engine,
            "S_elo": s_elo,
            "S_loop": s_loop,
            "S_ux": s_ux,
            "p1_deduction": p1_ded,
            "p0_cap": p0_cap,
        },
        "viable_floor_ok": viable_floor_ok,
        "viable_strong_ok": viable_strong_ok,
        "v3_mimic_tier": mimic_tier,
        "stature_badge": stature_badge,
        "role_tag": role_tag,
        "dev_badges": dev_badges,
        "axis3_world_integrity": axis3,
    }


def _format_synergy_summaries(m: dict[str, Any], build_level: int) -> tuple[str, str]:
    """Build concise 1-line EN and VI synergy/effectiveness summaries (v3.1 Synergy-First)."""
    if build_level == 0 or m["kind"] == "dead":
        return (
            "Unauthored build (historical/dead cast)",
            "Chưa biên soạn lối tu (cố nhân lịch sử)",
        )
    if m["kind"] == "beast":
        el_en = ", ".join(TAG_LABELS_EN.get(_canon_tag(e), e) for e in (m["root_elements"] + m["root_variants"])) or "Beast"
        el_vi = ", ".join(TAG_LABELS_VI.get(_canon_tag(e), e) for e in (m["root_elements"] + m["root_variants"])) or "Linh Thú"
        en = f"Spirit Beast · {el_en} · strikes: {m['beast_strikes'] or '-'}"
        vi = f"Linh Thú · {el_vi} · chiêu thức: {m['beast_strikes'] or '-'}"
        return en, vi

    ft = m["focal_tag"]
    ft_en = TAG_LABELS_EN.get(ft, ft.capitalize() if ft else "Unfocused")
    ft_vi = TAG_LABELS_VI.get(ft, ft.capitalize() if ft else "Chưa tụ hướng")
    rpct = int(round(float(m.get("eff_elo_pct", m["realm_elo_pct"])) * 100))

    en_parts = [
        ft_en,
        f"Craft {m['v3_craft_score']:.1f} (Syn {m['synergy_score']:.1f} / Via {m['viability_score']:.1f} / Clr {m['clarity_score']:.1f})",
        f"{m['active_non_vanilla_arts_count']} arts ({m['combat_roles_count']} roles)",
        f"{rpct}% eff Elo [{m['stature_badge']}]",
    ]
    vi_parts = [
        ft_vi,
        f"Craft {m['v3_craft_score']:.1f} (Phối hợp {m['synergy_score']:.1f} / Thực chiến {m['viability_score']:.1f} / Mạch lạc {m['clarity_score']:.1f})",
        f"{m['active_non_vanilla_arts_count']} chiêu ({m['combat_roles_count']} vai trò)",
        f"{rpct}% Elo [{m['stature_badge']}]",
    ]
    if m.get("p0_count", 0) > 0:
        en_parts.append(f"{m['p0_count']} P0 trap(s)")
        vi_parts.append(f"{m['p0_count']} bẫy P0")
    return " · ".join(en_parts), " · ".join(vi_parts)


def compute_cast_build_metrics(repo_root: Path | str | None = None) -> dict[str, dict[str, Any]]:
    """Inspect all build-relevant data sources and return Pass 3 (v3.1) metrics, lints & checklists."""
    root = Path(repo_root).resolve() if repo_root is not None else REPO_ROOT
    data_dir = root / "assets" / "data"

    data = lcb.load_game_data(root)
    wh = data["wh"]
    es = _load_json(data_dir / "events_stories.json")
    cle = _load_json(data_dir / "cast_life_events.json")

    people: list[dict[str, Any]] = data["people"]
    beasts: list[dict[str, Any]] = data["beasts"]
    people_by_id: dict[str, dict[str, Any]] = data["people_by_id"]
    beasts_by_id: dict[str, dict[str, Any]] = data["beasts_by_id"]
    cast_builds: dict[str, dict[str, Any]] = data["cast_builds"]

    heroine_ids = _compute_heroine_ids(root, people_by_id, es, cle)

    # Sects & Great Sect Masters metadata
    great_sect_by_leader: dict[str, str] = {}
    sect_name_by_leader: dict[str, str] = {}
    for sect in wh.get("sects") or []:
        if not isinstance(sect, dict):
            continue
        leader = sect.get("leader")
        sname = str(sect.get("name") or "")
        if isinstance(leader, str) and leader in people_by_id:
            sect_name_by_leader[leader] = sname
            if sect.get("kind") == "great":
                great_sect_by_leader[leader] = sname

    cp_by_id = data["cp_by_id"]
    named_by_id = data["named_by_id"]
    sets_list = data["sets_list"]
    set_min_pieces = data["set_min_pieces"]
    valid_starts = data["valid_starts"]
    nodes_by_id = data["nodes_by_id"]
    node_kind_by_id: dict[int, str] = {nid: str(n.get("kind") or "") for nid, n in nodes_by_id.items()}
    valid_way_ids = data["valid_way_ids"]
    valid_diagram_ids = data["valid_diagram_ids"]

    arts_lib = data["arts_lib"]
    lib_items = data["lib_items"]
    lib_tech_effects = data["lib_tech_effects"]
    bases_lib = data["bases_lib"]

    ceng = data["ceng"]
    cm: dict[str, Any] = ceng.get("CHARACTER_MODS") or {}
    scope_el: dict[str, str] = cm.get("scope_element") or {}
    scope_dt: dict[str, str] = cm.get("scope_dtype") or {}
    raw_out_of_fight: set[str] = set(cm.get("out_of_fight") or [])
    out_of_fight: set[str] = raw_out_of_fight | ARTIFACT_LOCAL_STATS
    elem_type: dict[str, str] = ceng.get("ELEM_TYPE") or {}
    status_defs: dict[str, dict[str, Any]] = ceng.get("STATUS") or {}
    effects_lib = data["effects_lib"]
    sim_telemetry = data["sim_telemetry"]

    # Elo ratings, overall rank, realm distributions AND (realm, stage) peer distributions!
    ratings_entries: dict[str, dict[str, Any]] = data["ratings_entries"]
    elo_sorted_keys = sorted(
        (k for k, v in ratings_entries.items() if isinstance(v, dict) and v.get("base") is not None),
        key=lambda k: (-float(ratings_entries[k]["base"]), k),
    )
    elo_rank_by_key: dict[str, int] = {k: idx + 1 for idx, k in enumerate(elo_sorted_keys)}

    realm_elos: dict[str, list[float]] = defaultdict(list)
    stage_elos: dict[tuple[str, int], list[float]] = defaultdict(list)
    for p in people:
        if bool(p.get("alive", True)):
            pk = p["key"]
            r_name = str(p.get("realm") or "")
            cb_p = cast_builds.get(pk) if isinstance(cast_builds.get(pk), dict) else {}
            st_num = int(cb_p.get("stage", p.get("stage", 0)) or 0)
            ev = (ratings_entries.get(pk) or {}).get("base")
            if ev is not None:
                ef = float(ev)
                realm_elos[r_name].append(ef)
                stage_elos[(r_name, st_num)].append(ef)
    realm_medians: dict[str, float] = {
        r_name: statistics.median(vals) for r_name, vals in realm_elos.items() if vals
    }
    stage_medians: dict[tuple[str, int], float] = {
        rs: statistics.median(vals) for rs, vals in stage_elos.items() if len(vals) >= 5
    }

    # Index beasts owned per person
    owned_beasts_by_person: dict[str, list[str]] = {}
    for p in people:
        pk = p["key"]
        owned_beasts_by_person[pk] = [
            str(bk) for bk in (p.get("beasts") or []) if isinstance(bk, str) and bk in beasts_by_id
        ]
    for b in beasts:
        oid = b.get("owner_id")
        if isinstance(oid, str) and oid in owned_beasts_by_person:
            if b["key"] not in owned_beasts_by_person[oid]:
                owned_beasts_by_person[oid].append(b["key"])

    ordered_keys = [p["key"] for p in people] + [b["key"] for b in beasts]

    # Pass A: Build compiled per-character raw context (needed for cross-peer LINT-B15 clone cluster index)
    raw_entries: dict[str, dict[str, Any]] = {}
    lint_contexts: dict[str, dict[str, Any]] = {}
    peer_rows: dict[str, dict[str, Any]] = {}

    for k in ordered_keys:
        rating_rec = ratings_entries.get(k) or {}
        elo_val = float(rating_rec["base"]) if rating_rec.get("base") is not None else None
        elo_rank = elo_rank_by_key.get(k)

        if k in people_by_id:
            p = people_by_id[k]
            alive = bool(p.get("alive", True))
            kind = "living" if alive else "dead"
            realm = str(p.get("realm") if alive else p.get("peak_realm") or "")
            cb = cast_builds.get(k)
            has_build = isinstance(cb, dict) and bool(cb)
            cb_dict = cb if has_build else {}

            # --- Axis 1: Foundation & Stats ---
            root_obj = cb_dict.get("root") if isinstance(cb_dict.get("root"), dict) else {}
            root_elements = root_obj.get("elements") if isinstance(root_obj.get("elements"), dict) else {}
            root_variants = root_obj.get("variants") if isinstance(root_obj.get("variants"), dict) else {}
            has_root = bool(root_elements or root_variants)
            has_variant_root = bool(root_variants)

            tp = cb_dict.get("thien_phu") if isinstance(cb_dict.get("thien_phu"), dict) else {}
            thien_phu_count = len(tp)
            has_full_thien_phu = thien_phu_count == 6

            archetype = str(cb_dict.get("archetype") or "").strip()
            stage = int(cb_dict.get("stage", p.get("stage", 0)) or 0)
            note = str(cb_dict.get("note") or "").strip()
            note_len = len(note)

            traits = p.get("traits") if isinstance(p.get("traits"), dict) else {}
            combat_traits_count = 0
            for bucket in COMBAT_TRAIT_BUCKETS:
                val = traits.get(bucket)
                if isinstance(val, list):
                    combat_traits_count += sum(1 for item in val if item)
                elif isinstance(val, str) and val.strip():
                    combat_traits_count += 1

            # --- Axis 2: Technique & Combat Kit ---
            main_obj = cb_dict.get("main") if isinstance(cb_dict.get("main"), dict) else {}
            main_tech = str(main_obj.get("tech") or "").strip()
            main_layer = int(main_obj.get("layer") or 0)
            main_tpl = cp_by_id.get(main_tech)
            main_tier = int(main_tpl.get("tier") or 0) if main_tpl else 0

            aux_list = [
                a for a in (cb_dict.get("aux") or []) if isinstance(a, dict) and str(a.get("tech") or "").strip()
            ]
            aux_count = len(aux_list)

            unlocked_tech_arts: list[str] = []
            tech_passives_count = 0
            tech_effects_count = 0
            player_buildable = bool(has_build)
            held_effect_names: list[str] = []
            all_unlocked_art_dicts: list[dict[str, Any]] = []
            rolled_common_art_dicts: list[dict[str, Any]] = []
            art_origin_by_id: dict[str, str] = {}
            seen_lib_arts: set[str] = set()
            seen_rolled_arts: set[str] = set()

            all_tech_entries = ([main_obj] if main_tech else []) + aux_list
            adapted_tech_ids: set[str] = set()
            adapted_art_ids: set[str] = set()
            for tobj in all_tech_entries:
                tid = str(tobj.get("tech") or "").strip()
                lay = int(tobj.get("layer") or 1)
                is_adapted_tech = bool(tobj.get("adapted_copy"))
                if is_adapted_tech and tid:
                    adapted_tech_ids.add(tid)
                tpl = cp_by_id.get(tid)
                if not tpl:
                    player_buildable = False
                    continue
                if tpl.get("npc_forbidden") is True or tpl.get("unobtainable") is True:
                    player_buildable = False
                for ab in tpl.get("abilities") or []:
                    if isinstance(ab, dict) and int(ab.get("unlock_layer", 1)) <= lay:
                        aid = str(ab.get("ability_id") or "").strip()
                        if aid and is_adapted_tech:
                            adapted_art_ids.add(aid)
                        if aid and aid not in unlocked_tech_arts:
                            unlocked_tech_arts.append(aid)
                        if aid and aid in arts_lib and aid not in seen_lib_arts:
                            seen_lib_arts.add(aid)
                            all_unlocked_art_dicts.append(arts_lib[aid])
                            art_origin_by_id[aid] = f"tech:{tid}"
                tech_passives_count += len(tpl.get("passives") or [])
                tech_effects_count += len(tpl.get("effects") or [])
                te_list = tpl.get("effects") or lib_tech_effects.get(tid) or []
                for ef in te_list:
                    if isinstance(ef, dict) and int(ef.get("unlock_layer", 1)) > lay:
                        continue
                    ename = lcb._short_eff_name(ef)
                    if ename:
                        held_effect_names.append(ename)

            skills_dict = cb_dict.get("skills") if isinstance(cb_dict.get("skills"), dict) else {}
            skills_count = len(skills_dict)

            # --- Axis 3: Gear & Artifact Synergy ---
            gear_list = [g for g in (cb_dict.get("gear") or []) if isinstance(g, dict)]
            gear_count = len(gear_list)
            equipped_named_ids: list[str] = []
            for g in gear_list:
                raw_nid = g.get("named")
                if raw_nid:
                    nid_str = str(raw_nid)
                    if nid_str in named_by_id:
                        equipped_named_ids.append(nid_str)
                    else:
                        player_buildable = False
                elif g.get("base") in bases_lib:
                    bdef = bases_lib[g["base"]]
                    if "weapon" in (bdef.get("roles") or []):
                        ca = str(bdef.get("common_art") or "")
                        if ca in arts_lib and ca not in seen_lib_arts and ca not in seen_rolled_arts:
                            seen_rolled_arts.add(ca)
                            # 0.1 Elemental base weapon tag inheritance & is_common_rolled parity
                            art_copy = dict(arts_lib[ca])
                            art_copy["is_common_rolled"] = True
                            art_copy["tags"] = list(arts_lib[ca].get("tags") or [])
                            raw_el = str(g.get("element") or g.get("el") or "").strip().lower()
                            if raw_el:
                                eng_el = _canon_tag(scope_el.get(raw_el, raw_el))
                                if eng_el in ELEMENTS_CANON:
                                    base_el = _canon_tag(str(art_copy.get("element") or ""))
                                    if not base_el:
                                        art_copy["element"] = eng_el
                                    elif base_el != eng_el:
                                        ex_els = list(art_copy.get("extra_elements") or [])
                                        if eng_el not in ex_els:
                                            ex_els.append(eng_el)
                                        art_copy["extra_elements"] = ex_els
                                    if eng_el not in [str(t).strip().lower() for t in art_copy["tags"]]:
                                        art_copy["tags"].append(eng_el)
                            rolled_common_art_dicts.append(art_copy)
            named_gear_count = len(equipped_named_ids)

            holder_bound_count = 0
            unique_named_count = 0
            max_named_grade = 0
            item_effects_count = 0
            item_arts_count = 0
            item_wards_count = 0
            item_reserve_arts_count = 0
            for nid in equipped_named_ids:
                it = named_by_id[nid]
                if it.get("npc_forbidden") is True or it.get("unobtainable") is True:
                    player_buildable = False
                if it.get("holder") == k:
                    holder_bound_count += 1
                if it.get("unique") is True:
                    unique_named_count += 1
                max_named_grade = max(max_named_grade, int(it.get("grade") or 0))
                item_effects_count += len(it.get("effects") or [])
                item_arts_count += len(it.get("arts") or [])
                item_wards_count += len(it.get("wards") or [])
                item_reserve_arts_count += len(it.get("reserve_arts") or [])
                litem = lib_items.get(nid) or {}
                for aid in litem.get("arts") or []:
                    aid_s = str(aid)
                    if aid_s in arts_lib and aid_s not in seen_lib_arts:
                        seen_lib_arts.add(aid_s)
                        all_unlocked_art_dicts.append(arts_lib[aid_s])
                        art_origin_by_id[aid_s] = f"item:{nid}"
                for aobj in it.get("arts") or []:
                    aid_s = str(aobj.get("id") if isinstance(aobj, dict) else aobj)
                    if aid_s in arts_lib and aid_s not in seen_lib_arts:
                        seen_lib_arts.add(aid_s)
                        all_unlocked_art_dicts.append(arts_lib[aid_s])
                        art_origin_by_id[aid_s] = f"item:{nid}"
                for ef in it.get("effects") or []:
                    ename = lcb._short_eff_name(ef)
                    if ename:
                        held_effect_names.append(ename)

            item_combat_arts_count = item_arts_count + item_wards_count + item_reserve_arts_count
            custom_item_features_count = item_effects_count + item_combat_arts_count
            unlocked_arts_count = len(unlocked_tech_arts) + item_combat_arts_count

            eq_named_set = set(equipped_named_ids)
            active_set_ids: list[str] = []
            full_set_ids: list[str] = []
            set_bonus_effects_count = 0
            for st in sets_list:
                pieces = st.get("pieces") or []
                if not pieces:
                    continue
                matched_pcs = sum(1 for pc in pieces if pc in eq_named_set)
                if matched_pcs >= set_min_pieces:
                    sid = str(st.get("id") or "")
                    active_set_ids.append(sid)
                    for bn in st.get("bonuses") or []:
                        if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched_pcs and bn.get("effect"):
                            set_bonus_effects_count += 1
                            ename = lcb._short_eff_name(bn["effect"])
                            if ename:
                                held_effect_names.append(ename)
                if matched_pcs >= len(pieces):
                    full_set_ids.append(str(st.get("id") or ""))

            custom_gear_mechanics_count = custom_item_features_count + set_bonus_effects_count

            # --- Axis 4: Đạo Đồ & The Way ---
            tree = cb_dict.get("tree") if isinstance(cb_dict.get("tree"), dict) else {}
            raw_start = str(tree.get("start") or "").strip()
            tree_start = raw_start if (not valid_starts or raw_start in valid_starts) else ""
            raw_targets = tree.get("targets") if isinstance(tree.get("targets"), list) else []
            valid_targets = [int(tid) for tid in raw_targets if isinstance(tid, int) and tid in node_kind_by_id]
            tree_targets_count = len(valid_targets)
            keystones_count = sum(1 for tid in valid_targets if node_kind_by_id.get(tid) == "keystone")
            notables_count = sum(1 for tid in valid_targets if node_kind_by_id.get(tid) == "notable")
            keystone_tradeoffs_count = 0
            craft_notables_count = 0
            for tid in valid_targets:
                nd = nodes_by_id[tid]
                if nd.get("kind") == "keystone" and str(nd.get("closes") or "").strip():
                    keystone_tradeoffs_count += 1
                if nd.get("effect"):
                    ename = lcb._short_eff_name(nd["effect"])
                    if ename:
                        held_effect_names.append(ename)
                if nd.get("kind") == "notable":
                    n_mods = [m_obj for m_obj in (nd.get("mods") or []) if isinstance(m_obj, dict)]
                    if n_mods and any(str(m_obj.get("stat") or "") in CRAFT_CALLING_STATS for m_obj in n_mods):
                        craft_notables_count += 1

            raw_canon = str(cb_dict.get("canonical_dao") or "").strip()
            canonical_dao = raw_canon if raw_canon in valid_way_ids else ""
            has_canonical_dao = bool(canonical_dao)
            dao_facet = str(cb_dict.get("dao_facet") or "").strip()

            wu_raw = cb_dict.get("ways_unlocked") or []
            if isinstance(wu_raw, str):
                wu_raw = [wu_raw]
            ways_unlocked = [str(w) for w in wu_raw if isinstance(w, str) and w in valid_way_ids]
            ways_unlocked_count = len(ways_unlocked)

            sd_raw = cb_dict.get("scripted_dao")
            scripted_dao_way = ""
            if isinstance(sd_raw, dict) and sd_raw:
                sw = str(sd_raw.get("way_id") or sd_raw.get("way") or "").strip()
                if sw in valid_way_ids:
                    scripted_dao_way = sw
            has_scripted_dao = bool(scripted_dao_way)
            has_any_dao = has_canonical_dao or ways_unlocked_count >= 1 or has_scripted_dao

            # --- Axis 5: Tactical Formation & Companions ---
            diag_raw = cb_dict.get("diagram")
            has_authored_diagram = False
            authored_diagram_id = ""
            if isinstance(diag_raw, dict) and diag_raw:
                did = str(diag_raw.get("id") or "").strip()
                inline_rec = diag_raw.get("record")
                if (did and did in valid_diagram_ids) or (isinstance(inline_rec, dict) and bool(inline_rec)):
                    has_authored_diagram = True
                    authored_diagram_id = did or str((inline_rec or {}).get("id") or "custom")

            owned_beasts = owned_beasts_by_person.get(k) or []
            held_gear_count = len([g for g in (cb_dict.get("held_gear") or []) if isinstance(g, dict)])
            perks_count = len([pk for pk in (cb_dict.get("perks") or []) if pk])
            has_background = bool(str(cb_dict.get("background") or "").strip())
            has_bt_fate_chance = cb_dict.get("bt_fate_chance") is not None
            has_authored_fates = bool(p.get("fates"))

            # --- Engine-Accurate Art Mechanics, Roles, Cross-Layer Synergy & Dead Mods ---
            art_tag_grants: list[dict[str, Any]] = []
            stack_aliases: dict[str, set[str]] = defaultdict(set)
            only_tags: list[str] = []
            active_stacks: set[tuple[str, str]] = set()
            active_statuses: set[str] = set()
            active_extra_tags: set[str] = set()
            combat_roles: set[str] = set()
            distinct_mechs: set[str] = set()

            for ename in held_effect_names:
                ed = effects_lib.get(ename)
                if not isinstance(ed, dict) or ed.get("not_run"):
                    continue
                for rule in ed.get("art_tag_grant") or []:
                    if isinstance(rule, dict):
                        art_tag_grants.append(rule)
                for k_el, v_list in (ed.get("stack_alias") or {}).items():
                    for v_el in v_list:
                        stack_aliases[_canon_tag(k_el)].add(_canon_tag(v_el))
                if ed.get("only_tag"):
                    only_tags.append(str(ed["only_tag"]).strip().lower())
                _scan_effect_actions(
                    ed.get("records"),
                    status_defs,
                    active_stacks,
                    active_statuses,
                    active_extra_tags,
                    combat_roles,
                    distinct_mechs,
                )

            # Apply only_tag filtering to active arts
            active_arts = list(all_unlocked_art_dicts)
            active_rolled_arts = list(rolled_common_art_dicts)
            only_tag_stripped_count = 0
            for ot in only_tags:
                kept = [a for a in active_arts if ot in [str(t).lower() for t in (a.get("tags") or [])]]
                only_tag_stripped_count += len(active_arts) - len(kept)
                active_arts = kept
                active_rolled_arts = [
                    a for a in active_rolled_arts if ot in [str(t).lower() for t in (a.get("tags") or [])]
                ]

            wards_count = item_wards_count
            reserve_arts_count = item_reserve_arts_count
            if len(owned_beasts) > 0:
                active_extra_tags.add("companion")
                combat_roles.add("companion_summon")
            if wards_count > 0:
                active_extra_tags.add("guard")
                combat_roles.add("defense_guard")
                distinct_mechs.add("shield")
            if reserve_arts_count > 0:
                combat_roles.add("reserve_tempo")
                distinct_mechs.add("reserve")
            if has_authored_diagram:
                active_extra_tags.add("formation")
            if custom_gear_mechanics_count >= 1 or keystone_tradeoffs_count >= 1:
                combat_roles.add("special_rule")

            # Active rule reading budget (UX word count across active authored arts + unique active held effects)
            active_rule_words = sum(_word_count(a.get("rule") or "") for a in active_arts)
            for en in sorted(set(held_effect_names)):
                ed = effects_lib.get(en)
                if isinstance(ed, dict) and not ed.get("not_run"):
                    active_rule_words += _word_count(ed.get("rule") or "")

            damaging_arts_count = sum(1 for a in active_arts if float(a.get("c_art") or 0.0) > 0.0)
            soul_arts_count = sum(
                1 for a in active_arts
                if float(a.get("soul_pct") or 0.0) > 0.0 or float(a.get("soul_part") or 0.0) > 0.0
            )
            heal_arts_count = sum(
                1 for a in active_arts
                if float(a.get("c_heal") or 0.0) > 0.0 or "heal" in [str(t).lower() for t in (a.get("tags") or [])]
            )

            # 0.1 Sheet-level Phys -> Element conversion (>= 15%) tag propagation onto physical arts
            conv_totals: dict[str, float] = defaultdict(float)

            def _accum_convert(st_k_c: str, val_c: Any, sc_c: Any) -> None:
                if st_k_c != "convert_pct" or not sc_c:
                    return
                fv = float(val_c or 0.0)
                for sc_v in sc_c:
                    scs = str(sc_v).strip().lower()
                    if scs.startswith("physical>"):
                        conv_totals[scs[9:]] += fv
                    elif scs.startswith("phys>"):
                        conv_totals[scs[5:]] += fv

            for tid in valid_targets:
                for mod in (nodes_by_id[tid].get("mods") or []):
                    if isinstance(mod, dict):
                        _accum_convert(str(mod.get("stat") or ""), mod.get("value"), mod.get("scope"))
            for nid in equipped_named_ids:
                for mod in (named_by_id[nid].get("modifiers") or []):
                    if isinstance(mod, dict):
                        _accum_convert(str(mod.get("key") or ""), mod.get("value"), mod.get("scope"))
            for st in sets_list:
                pcs = st.get("pieces") or []
                matched_pcs = sum(1 for pc in pcs if pc in eq_named_set)
                if matched_pcs >= set_min_pieces:
                    for bn in st.get("bonuses") or []:
                        if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched_pcs:
                            for mod in bn.get("modifiers") or []:
                                if isinstance(mod, dict):
                                    _accum_convert(str(mod.get("key") or ""), mod.get("value"), mod.get("scope"))
            for tobj in all_tech_entries:
                tpl_c = cp_by_id.get(str(tobj.get("tech") or "").strip()) or {}
                for mod in tpl_c.get("passives") or []:
                    if isinstance(mod, dict):
                        _accum_convert(str(mod.get("key") or ""), mod.get("value"), mod.get("scope"))

            sheet_convert_grant_els: set[str] = set()
            for tgt_k, tot_v in conv_totals.items():
                if tot_v >= 15.0 - 1e-9:
                    c_el = _canon_tag(scope_el.get(tgt_k, lcb.DT_TO_EL.get(tgt_k, tgt_k)))
                    if c_el in ELEMENTS_CANON:
                        sheet_convert_grant_els.add(c_el)

            mechanic_arts_count = 0
            art_effects_count = 0
            art_contexts: list[dict[str, Any]] = []
            for is_authored_art, a in [(True, x) for x in active_arts] + [(False, x) for x in active_rolled_arts]:
                if is_authored_art:
                    has_mech = False
                    if a.get("effects"):
                        has_mech = True
                        distinct_mechs.add("effects")
                        art_effects_count += len(a["effects"])
                    if a.get("counters"):
                        has_mech = True
                        distinct_mechs.add("counters")
                        combat_roles.add("setup_combo")
                    if a.get("empower"):
                        has_mech = True
                        distinct_mechs.add("empower")
                        combat_roles.add("setup_combo")
                    if a.get("steps"):
                        has_mech = True
                        distinct_mechs.add("steps")
                        combat_roles.add("setup_combo")
                    if a.get("states"):
                        has_mech = True
                        distinct_mechs.add("states")
                        combat_roles.add("counter_state")
                    if a.get("statuses"):
                        has_mech = True
                        distinct_mechs.add("statuses")
                        combat_roles.add("debuff_status")
                    if a.get("debuff"):
                        has_mech = True
                        distinct_mechs.add("debuff")
                        combat_roles.add("debuff_status")
                    if a.get("guards"):
                        has_mech = True
                        distinct_mechs.add("guards")
                        combat_roles.add("counter_state")
                    if a.get("convert"):
                        has_mech = True
                        distinct_mechs.add("convert")
                        combat_roles.add("special_rule")
                    if float(a.get("hp_cost") or 0) > 0:
                        has_mech = True
                        distinct_mechs.add("hp_cost")
                        combat_roles.add("special_rule")
                    if int(a.get("cleanse") or 0) > 0:
                        has_mech = True
                        distinct_mechs.add("cleanse")
                        combat_roles.add("sustain_cleanse")
                    if float(a.get("bypass") or 0) > 0:
                        has_mech = True
                        distinct_mechs.add("bypass")
                        combat_roles.add("special_rule")
                    if int(a.get("charges") or 1) > 1:
                        has_mech = True
                        distinct_mechs.add("charges")
                        combat_roles.add("reserve_tempo")
                    if float(a.get("qi_restore") or 0) > 0:
                        has_mech = True
                        distinct_mechs.add("qi_restore")
                        combat_roles.add("sustain_cleanse")
                    if has_mech:
                        mechanic_arts_count += 1

                    if float(a.get("c_art") or 0) > 0 or float(a.get("soul_pct") or 0) > 0 or a.get("split"):
                        combat_roles.add("strike")
                    if float(a.get("c_heal") or 0) > 0:
                        combat_roles.add("sustain_cleanse")
                        distinct_mechs.add("heal")
                    if a.get("buff"):
                        distinct_mechs.add("buff")
                    if a.get("split"):
                        distinct_mechs.add("split")
                        combat_roles.add("special_rule")
                    if float(a.get("soul_pct") or 0) > 0 or float(a.get("soul_part") or 0) > 0:
                        distinct_mechs.add("soul")
                        combat_roles.add("special_rule")
                    if a.get("movements"):
                        distinct_mechs.add("movements")
                        combat_roles.add("setup_combo")
                    if float(a.get("escape") or 0) > 0:
                        distinct_mechs.add("escape")
                        combat_roles.add("reserve_tempo")

                el = str(a.get("element") or "").strip().lower()
                art_kind = str(a.get("kind") or "phys").strip().lower()
                tags = {str(t).strip().lower() for t in (a.get("tags") or [])}
                if is_authored_art:
                    if tags & {"ward", "guard"}:
                        combat_roles.add("defense_guard")
                    if tags & {"stance", "counter"}:
                        combat_roles.add("counter_state")
                    if tags & {"heal", "cleanse"}:
                        combat_roles.add("sustain_cleanse")
                    if tags & {"summon", "companion"}:
                        combat_roles.add("companion_summon")
                        distinct_mechs.add("summon")
                    if tags & {"movement", "quick", "cheap"}:
                        combat_roles.add("reserve_tempo")
                    if tags & {"curse", "poison", "bleed"}:
                        combat_roles.add("debuff_status")

                extra_els: set[str] = {
                    str(xe).strip().lower() for xe in (a.get("extra_elements") or []) if str(xe).strip()
                }
                for rule in art_tag_grants:
                    if_tag = str(rule.get("if_tag") or "").lower()
                    if if_tag and (el == if_tag or if_tag in tags):
                        for nt in rule.get("add_tags") or []:
                            tags.add(str(nt).lower())
                        ae = str(rule.get("also_element") or "").lower()
                        if ae:
                            extra_els.add(ae)

                # 0.1 Phys -> Element conversion (>= 15%) tag & element propagation
                if art_kind == "phys" and sheet_convert_grant_els:
                    for ge in sheet_convert_grant_els:
                        extra_els.add(ge)
                        tags.add(ge)
                conv = a.get("convert")
                if isinstance(conv, dict) and conv.get("to"):
                    conv_to = str(conv["to"]).strip().lower()
                    if art_kind == "phys" and float(conv.get("share") or 0.0) >= 0.15 - 1e-9:
                        conv_el = _canon_tag(scope_el.get(conv_to, lcb.DT_TO_EL.get(conv_to, conv_to)))
                        if conv_el in ELEMENTS_CANON:
                            extra_els.add(conv_el)
                            tags.add(conv_el)

                els_raw = ({el} if el else set()) | extra_els
                els_canon = {_canon_tag(e) for e in els_raw}
                dtypes: set[str] = set()
                if art_kind == "phys":
                    dtypes.add("phys")
                elif art_kind == "elem":
                    dtypes.add("elem")
                    for e in els_raw:
                        if e in elem_type:
                            dtypes.add(elem_type[e])
                if isinstance(conv, dict) and conv.get("to"):
                    dtypes.add(str(conv["to"]).lower())
                if float(a.get("soul_pct") or 0) > 0 or float(a.get("soul_part") or 0) > 0:
                    dtypes.add("soul")
                    tags.add("soul")

                canon_tags = {_canon_tag(t) for t in tags} | els_canon | {_canon_tag(dt) for dt in dtypes}
                if a.get("buff"):
                    if el:
                        active_stacks.add((_canon_tag(el), "buff"))
                    active_stacks.add(("*", "buff"))
                    canon_tags.add("buff")
                if a.get("debuff"):
                    if el:
                        active_stacks.add((_canon_tag(el), "debuff"))
                        if el == "fire":
                            canon_tags.update({"burn", "over_time"})
                        elif el == "wood":
                            canon_tags.update({"poison", "over_time"})
                    active_stacks.add(("*", "debuff"))
                    canon_tags.add("debuff")
                for st_obj in a.get("statuses") or []:
                    if isinstance(st_obj, dict) and st_obj.get("id"):
                        sid = str(st_obj["id"]).lower()
                        active_statuses.add(sid)
                        sdef = status_defs.get(sid) or {}
                        if sdef.get("kind") == "curse":
                            canon_tags.add("curse")
                        elif sdef.get("kind") == "tick":
                            canon_tags.add("over_time")
                        if sid == "bleed":
                            canon_tags.add("bleed")
                for lst in (a.get("steps") or [], a.get("empower") or []):
                    for sp in lst:
                        if not isinstance(sp, dict):
                            continue
                        if sp.get("debuff") and el:
                            active_stacks.add((_canon_tag(el), "debuff"))
                            canon_tags.add("debuff")
                            if el == "fire":
                                canon_tags.update({"burn", "over_time"})
                            elif el == "wood":
                                canon_tags.update({"poison", "over_time"})
                        if sp.get("buff") and el:
                            active_stacks.add((_canon_tag(el), "buff"))
                            canon_tags.add("buff")
                        for st_obj in (sp.get("statuses") or []) + (sp.get("add_statuses") or []):
                            if isinstance(st_obj, dict) and st_obj.get("id"):
                                sid = str(st_obj["id"]).lower()
                                active_statuses.add(sid)
                                sdef = status_defs.get(sid) or {}
                                if sdef.get("kind") == "curse":
                                    canon_tags.add("curse")
                                elif sdef.get("kind") == "tick":
                                    canon_tags.add("over_time")
                                if sid == "bleed":
                                    canon_tags.add("bleed")
                        sconv = sp.get("convert")
                        if isinstance(sconv, dict) and sconv.get("to"):
                            dtypes.add(str(sconv["to"]).lower())
                            canon_tags.add(_canon_tag(str(sconv["to"])))

                _scan_effect_actions(
                    a.get("effects"),
                    status_defs,
                    active_stacks,
                    active_statuses,
                    active_extra_tags,
                    combat_roles,
                    distinct_mechs,
                )
                art_cd_val = float(a.get("cooldown") or 0.0)
                match_tags_canon = lcb.expand_aliased_tags(canon_tags, art_cd_val)
                art_contexts.append(
                    {
                        "id": a.get("id", ""),
                        "kind": art_kind,
                        "cooldown": art_cd_val,
                        "is_common_rolled": bool(a.get("is_common_rolled")),
                        "els_raw": els_raw,
                        "els_canon": els_canon,
                        "dtypes": dtypes,
                        "tags_raw": tags,
                        "tags_canon": canon_tags,
                        "match_tags_canon": match_tags_canon,
                    }
                )

            # Apply stack_alias (e.g. Water Begets Wood, Wood Begets Fire)
            for el_c, kd in list(active_stacks):
                for alias_el in stack_aliases.get(el_c, ()):
                    active_stacks.add((alias_el, kd))

            # Collect scoped mods + 5-layer focal tag contributions
            layer_tags: dict[str, set[str]] = {
                "tree": set(),
                "gear": set(),
                "set": set(),
                "tech": set(),
                "arts": set(),
            }
            tag_mentions: Counter[str] = Counter()

            for ac in art_contexts:
                for tg in ac["tags_canon"] & FOCAL_CANDIDATE_TAGS:
                    layer_tags["arts"].add(tg)
                    tag_mentions[tg] += 1

            scoped_mods: list[tuple[str, str, list[str]]] = []

            # Layer 1: Đạo Đồ tree targets
            for tid in valid_targets:
                nd = nodes_by_id[tid]
                area = str(nd.get("area") or "").strip().lower()
                for apart in area.split(":"):
                    if apart and apart not in ("el", "var", "border", "exact"):
                        ct = _canon_tag(apart)
                        if ct in FOCAL_CANDIDATE_TAGS:
                            layer_tags["tree"].add(ct)
                for mod in nd.get("mods") or []:
                    if not isinstance(mod, dict):
                        continue
                    st_k = str(mod.get("stat") or "")
                    if mod.get("scope"):
                        sc = [str(x) for x in mod["scope"]]
                        scoped_mods.append((f"tree:{tid}", st_k, sc))
                        if st_k not in DEFENSIVE_SCOPED_STATS and st_k not in out_of_fight:
                            for t in sc:
                                for part in t.split(">"):
                                    ct = _canon_tag(part)
                                    if ct in FOCAL_CANDIDATE_TAGS:
                                        layer_tags["tree"].add(ct)
                                        tag_mentions[ct] += 1
                    elif st_k in ("healing_pct", "health_regen_pct", "health_regen_inc_pct"):
                        layer_tags["tree"].add("heal")
                        tag_mentions["heal"] += 1
                if nd.get("effect"):
                    sh = lcb._short_eff_name(nd["effect"])
                    ed = effects_lib.get(sh) or {}
                    for k_el, v_list in (ed.get("stack_alias") or {}).items():
                        layer_tags["tree"].add(_canon_tag(k_el))
                        for v_el in v_list:
                            layer_tags["tree"].add(_canon_tag(v_el))
                    if ed.get("only_tag"):
                        ct = _canon_tag(ed["only_tag"])
                        if ct in FOCAL_CANDIDATE_TAGS:
                            layer_tags["tree"].add(ct)
                            tag_mentions[ct] += 2

            # Layer 2: Equipped Gear (Named Items + Rolled Element Gear)
            for g in gear_list:
                if not g.get("named"):
                    el_g = str(g.get("element") or "").strip().lower()
                    if el_g and _canon_tag(el_g) in FOCAL_CANDIDATE_TAGS:
                        layer_tags["gear"].add(_canon_tag(el_g))
                        tag_mentions[_canon_tag(el_g)] += 1
            for nid in equipped_named_ids:
                it = named_by_id[nid]
                el_it = str(it.get("element") or "").strip().lower()
                if el_it and _canon_tag(el_it) in FOCAL_CANDIDATE_TAGS:
                    layer_tags["gear"].add(_canon_tag(el_it))
                    tag_mentions[_canon_tag(el_it)] += 1
                for mod in it.get("modifiers") or []:
                    if not isinstance(mod, dict):
                        continue
                    st_k = str(mod.get("key") or "")
                    if mod.get("scope"):
                        sc = [str(x) for x in mod["scope"]]
                        scoped_mods.append((f"item:{nid}", st_k, sc))
                        if st_k not in DEFENSIVE_SCOPED_STATS and st_k not in out_of_fight:
                            for t in sc:
                                for part in t.split(">"):
                                    ct = _canon_tag(part)
                                    if ct in FOCAL_CANDIDATE_TAGS:
                                        layer_tags["gear"].add(ct)
                                        tag_mentions[ct] += 1
                        if st_k == "stack_grant":
                            els = [_canon_tag(scope_el[t]) for t in sc if t in scope_el]
                            kds = [t for t in sc if t in ("buff", "debuff")] or ["buff", "debuff"]
                            for e in (els or ["*"]):
                                for kd in kds:
                                    active_stacks.add((e, kd))
                                    active_extra_tags.add(kd)
                                    if kd == "debuff" and e == "fire":
                                        active_extra_tags.update({"burn", "over_time"})
                                    elif kd == "debuff" and e == "wood":
                                        active_extra_tags.update({"poison", "over_time"})
                    elif st_k in ("healing_pct", "health_regen_pct", "health_regen_inc_pct"):
                        layer_tags["gear"].add("heal")
                        tag_mentions["heal"] += 1
                for aobj in it.get("arts") or []:
                    aid_s = str(aobj.get("id") if isinstance(aobj, dict) else aobj)
                    ao = arts_lib.get(aid_s) or {}
                    if ao.get("element") and _canon_tag(ao["element"]) in FOCAL_CANDIDATE_TAGS:
                        layer_tags["gear"].add(_canon_tag(ao["element"]))
                    for tg in ao.get("tags") or []:
                        if _canon_tag(tg) in FOCAL_CANDIDATE_TAGS:
                            layer_tags["gear"].add(_canon_tag(tg))
                for ra in it.get("reserve_arts") or []:
                    if not isinstance(ra, dict):
                        continue
                    for mod in ra.get("grants") or []:
                        if isinstance(mod, dict) and mod.get("scope"):
                            scoped_mods.append((f"res:{nid}", str(mod.get("key") or ""), [str(x) for x in mod["scope"]]))

            # Layer 3: Active Artifact Sets
            for st in sets_list:
                pcs = st.get("pieces") or []
                matched_pcs = sum(1 for pc in pcs if pc in eq_named_set)
                if matched_pcs >= set_min_pieces:
                    for pc in pcs:
                        if pc in eq_named_set and pc in named_by_id:
                            el_pc = str(named_by_id[pc].get("element") or "").strip().lower()
                            if el_pc and _canon_tag(el_pc) in FOCAL_CANDIDATE_TAGS:
                                layer_tags["set"].add(_canon_tag(el_pc))
                            for mod in named_by_id[pc].get("modifiers") or []:
                                if isinstance(mod, dict) and mod.get("scope"):
                                    for t in mod["scope"]:
                                        ct = _canon_tag(str(t))
                                        if ct in FOCAL_CANDIDATE_TAGS:
                                            layer_tags["set"].add(ct)
                    for bn in st.get("bonuses") or []:
                        if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched_pcs:
                            for mod in bn.get("modifiers") or []:
                                if not isinstance(mod, dict):
                                    continue
                                st_k = str(mod.get("key") or "")
                                if mod.get("scope"):
                                    sc = [str(x) for x in mod["scope"]]
                                    scoped_mods.append((f"set:{st.get('id')}", st_k, sc))
                                    if st_k not in DEFENSIVE_SCOPED_STATS and st_k not in out_of_fight:
                                        for t in sc:
                                            ct = _canon_tag(t)
                                            if ct in FOCAL_CANDIDATE_TAGS:
                                                layer_tags["set"].add(ct)
                                                tag_mentions[ct] += 1
                                elif st_k in ("healing_pct", "health_regen_pct", "health_regen_inc_pct"):
                                    layer_tags["set"].add("heal")
                                    tag_mentions["heal"] += 1
                            if bn.get("effect"):
                                sh = lcb._short_eff_name(bn["effect"])
                                ed = effects_lib.get(sh) or {}
                                tmp_st: set[tuple[str, str]] = set()
                                tmp_su: set[str] = set()
                                tmp_tg: set[str] = set()
                                tmp_r: set[str] = set()
                                tmp_m: set[str] = set()
                                _scan_effect_actions(
                                    ed.get("records"), status_defs, tmp_st, tmp_su, tmp_tg, tmp_r, tmp_m
                                )
                                for el_c, _ in tmp_st:
                                    if el_c in FOCAL_CANDIDATE_TAGS:
                                        layer_tags["set"].add(el_c)
                                layer_tags["set"].update(tmp_tg & FOCAL_CANDIDATE_TAGS)
                                if "heal" in tmp_m:
                                    layer_tags["set"].add("heal")

            # Layer 4: Slotted Techniques
            for tobj in all_tech_entries:
                tid = str(tobj.get("tech") or "").strip()
                tpl = cp_by_id.get(tid) or {}
                for mod in tpl.get("passives") or []:
                    if not isinstance(mod, dict):
                        continue
                    st_k = str(mod.get("key") or "")
                    if mod.get("scope"):
                        sc = [str(x) for x in mod["scope"]]
                        scoped_mods.append((f"tech:{tid}", st_k, sc))
                        if st_k not in DEFENSIVE_SCOPED_STATS and st_k not in out_of_fight:
                            for t in sc:
                                ct = _canon_tag(t)
                                if ct in FOCAL_CANDIDATE_TAGS:
                                    layer_tags["tech"].add(ct)
                                    tag_mentions[ct] += 1
                    elif st_k in ("healing_pct", "health_regen_pct", "health_regen_inc_pct"):
                        layer_tags["tech"].add("heal")
                        tag_mentions["heal"] += 1
                for ef in (tpl.get("effects") or lib_tech_effects.get(tid) or []):
                    ename = lcb._short_eff_name(ef)
                    ed = effects_lib.get(ename) or {}
                    tmp_st2: set[tuple[str, str]] = set()
                    tmp_su2: set[str] = set()
                    tmp_tg2: set[str] = set()
                    tmp_r2: set[str] = set()
                    tmp_m2: set[str] = set()
                    _scan_effect_actions(
                        ed.get("records"), status_defs, tmp_st2, tmp_su2, tmp_tg2, tmp_r2, tmp_m2
                    )
                    for el_c, _ in tmp_st2:
                        if el_c in FOCAL_CANDIDATE_TAGS:
                            layer_tags["tech"].add(el_c)
                    layer_tags["tech"].update(tmp_tg2 & FOCAL_CANDIDATE_TAGS)
                    for rule in ed.get("art_tag_grant") or []:
                        if isinstance(rule, dict):
                            for rt in [rule.get("if_tag"), rule.get("also_element")] + list(rule.get("add_tags") or []):
                                if rt and _canon_tag(str(rt)) in FOCAL_CANDIDATE_TAGS:
                                    layer_tags["tech"].add(_canon_tag(str(rt)))

            all_art_tags_canon = set(active_extra_tags)
            for ac in art_contexts:
                all_art_tags_canon.update(ac.get("match_tags_canon") or ac["tags_canon"])
            root_canon = {_canon_tag(e) for e in root_elements} | {_canon_tag(e) for e in root_variants}

            def _mod_matches(stat: str, scope: list[str]) -> bool | None:
                if stat in DEFENSIVE_SCOPED_STATS or stat in out_of_fight:
                    return None
                if stat == "convert_pct":
                    for t in scope:
                        parts = [_canon_tag(p_s) for p_s in t.split(">")]
                        if any(p_s in all_art_tags_canon or p_s in root_canon for p_s in parts):
                            return True
                    return False
                if stat in ("stack_effect_pct", "stack_duration_pct", "stack_grant"):
                    req_els = [_canon_tag(t) for t in scope if t in scope_el or _canon_tag(t) in ELEMENTS_CANON]
                    req_kds = [t for t in scope if t in ("buff", "debuff")]
                    other = [
                        _canon_tag(t)
                        for t in scope
                        if t not in scope_el and t not in ("buff", "debuff") and _canon_tag(t) not in ELEMENTS_CANON
                    ]
                    if stat == "stack_grant":
                        return True if not req_els else any(e in all_art_tags_canon or e in root_canon for e in req_els)
                    if req_els and req_kds:
                        return any((e, kd) in active_stacks for e in req_els for kd in req_kds)
                    if req_els:
                        return any(e == el_c for (el_c, _) in active_stacks for e in req_els)
                    if req_kds:
                        return any(kd == k_c for (_, k_c) in active_stacks for kd in req_kds)
                    if other:
                        return any(t in all_art_tags_canon for t in other)
                    return True
                if stat in ("status_duration_pct", "status_chance_pct"):
                    return any(_canon_tag(t) in all_art_tags_canon or _canon_tag(t) in active_statuses for t in scope)

                req_els_list: list[str] = []
                req_dts_list: list[str] = []
                req_tags_list: list[str] = []
                for t in scope:
                    ts = t.strip().lower()
                    if ts in scope_el:
                        req_els_list.append(scope_el[ts])
                    elif ts in scope_dt:
                        req_dts_list.append(scope_dt[ts])
                    else:
                        req_tags_list.append(ts)

                if not req_els_list and not req_dts_list and req_tags_list:
                    if "art" in req_tags_list and len(art_contexts) > 0:
                        return True
                    if any(_canon_tag(t) in active_extra_tags for t in req_tags_list):
                        return True
                if req_tags_list and all(
                    _canon_tag(t) in ("over_time", "debuff", "buff", "curse", "poison", "bleed", "burn")
                    for t in req_tags_list
                ):
                    if req_els_list:
                        for e in req_els_list:
                            ec = _canon_tag(e)
                            if any(
                                ec in ac["els_canon"] and any(_canon_tag(rt) in ac["tags_canon"] for rt in req_tags_list)
                                for ac in art_contexts
                            ):
                                return True
                            if (ec, "debuff") in active_stacks and any(
                                _canon_tag(rt) in ("over_time", "debuff", "burn", "poison") for rt in req_tags_list
                            ):
                                return True
                        return False

                for ac in art_contexts:
                    ac_match = ac.get("match_tags_canon") or ac["tags_canon"]
                    ok = True
                    if req_els_list:
                        if not any(
                            _canon_tag(e) in ac["els_canon"]
                            or e in ac["tags_raw"]
                            or _canon_tag(e) in ac_match
                            for e in req_els_list
                        ):
                            ok = False
                    if ok and req_dts_list:
                        if not any(dt in ac["dtypes"] or _canon_tag(dt) in ac_match for dt in req_dts_list):
                            ok = False
                    if ok and req_tags_list:
                        if not any(rt in ac["tags_raw"] or _canon_tag(rt) in ac_match for rt in req_tags_list):
                            ok = False
                    if ok:
                        return True
                return False

            scoped_mods_matched = 0
            dead_mods_all: list[str] = []
            for src, stat, sc in scoped_mods:
                res = _mod_matches(stat, sc)
                if res is None:
                    continue
                if res:
                    scoped_mods_matched += 1
                else:
                    dead_mods_all.append(f"{src}:{stat}{sc}")
            scoped_mods_dead = len(dead_mods_all)
            synergy_coherence = (
                round(scoped_mods_matched / (scoped_mods_matched + scoped_mods_dead), 3)
                if (scoped_mods_matched + scoped_mods_dead) > 0
                else 1.0
            )

            tag_layer_counts: Counter[str] = Counter()
            for tset in layer_tags.values():
                for tg in tset:
                    tag_layer_counts[tg] += 1
            if tag_layer_counts:
                focal_tag, focal_layers = max(
                    tag_layer_counts.items(),
                    key=lambda kv: (
                        kv[1],
                        tag_mentions[kv[0]],
                        kv[0] in layer_tags["arts"],
                        kv[0] not in GENERIC_FOCAL_TIEBREAK,
                        kv[0],
                    ),
                )
            else:
                focal_tag, focal_layers = "", 0

            enabler_layers = (
                int(keystone_tradeoffs_count >= 1 or keystones_count >= 1)
                + int(custom_item_features_count >= 1)
                + int(set_bonus_effects_count >= 1)
                + int((art_effects_count + tech_effects_count) >= 3)
                + int(ways_unlocked_count >= 1)
            )

            # Combat Effectiveness: realm-relative AND (realm, stage)-normalized!
            r_vals = realm_elos.get(realm, [])
            r_med = realm_medians.get(realm)
            if alive and elo_val is not None and r_vals:
                realm_elo_pct = round(sum(1 for e in r_vals if e <= elo_val) / len(r_vals), 4)
                elo_vs_median = round(elo_val / r_med, 4) if (r_med is not None and r_med > 0.0) else None
            else:
                realm_elo_pct = 0.0
                elo_vs_median = None

            s_vals = stage_elos.get((realm, stage), [])
            s_med = stage_medians.get((realm, stage))
            peer_med_for_deficit = s_med if (len(s_vals) >= 5 and s_med is not None) else r_med
            if alive and elo_val is not None and peer_med_for_deficit is not None:
                elo_stage_deficit = round(float(peer_med_for_deficit) - float(elo_val), 1)
            else:
                elo_stage_deficit = None
            if alive and elo_val is not None and len(s_vals) >= 5 and s_med is not None and s_med > 0.0:
                stage_elo_pct = round(sum(1 for e in s_vals if e <= elo_val) / len(s_vals), 4)
                elo_vs_stage_median = round(elo_val / s_med, 4)
            else:
                stage_elo_pct = realm_elo_pct
                elo_vs_stage_median = elo_vs_median

            eff_elo_pct = max(realm_elo_pct, stage_elo_pct)
            if elo_vs_median is not None and elo_vs_stage_median is not None:
                eff_vs_median = max(elo_vs_median, elo_vs_stage_median)
            else:
                eff_vs_median = elo_vs_median if elo_vs_median is not None else elo_vs_stage_median

            combat_proven = bool(
                alive
                and elo_val is not None
                and (
                    eff_elo_pct >= 0.50
                    or (eff_vs_median is not None and eff_vs_median >= 0.95)
                    or (elo_rank is not None and elo_rank <= 5)
                )
            )
            combat_strong = bool(
                alive
                and elo_val is not None
                and (
                    eff_elo_pct >= 0.65
                    or (eff_vs_median is not None and eff_vs_median >= 1.00)
                    or (elo_rank is not None and elo_rank <= 5)
                )
            )

            # Customization layers for Level 3
            layers: list[str] = []
            if aux_count >= 1:
                layers.append("aux")
            if gear_count >= 2:
                layers.append("gear>=2")
            if skills_count >= 1:
                layers.append("skills")
            if note_len >= 20:
                layers.append("note>=20")
            if has_variant_root:
                layers.append("variant_root")
            if named_gear_count >= 1:
                layers.append("named_item")
            if has_any_dao:
                layers.append("dao")
            if tree_targets_count >= 1:
                layers.append("tree_targets")
            if has_full_thien_phu:
                layers.append("thien_phu")

            synergy_pillars: list[str] = []
            if len(active_set_ids) >= 1 or (named_gear_count >= 2 and custom_gear_mechanics_count >= 1):
                synergy_pillars.append("artifact_synergy")
            if keystones_count >= 1 and tree_targets_count >= 5:
                synergy_pillars.append("keystone_tree")
            if has_canonical_dao and (ways_unlocked_count >= 1 or has_scripted_dao):
                synergy_pillars.append("active_way")
            if aux_count >= 2 and unlocked_arts_count >= 6:
                synergy_pillars.append("full_tech_kit")
            if note_len >= 40 and tree_targets_count >= 5:
                synergy_pillars.append("build_thesis_route")

            m: dict[str, Any] = {
                "key": k,
                "name": str(p.get("name") or k),
                "kind": kind,
                "alive": alive,
                "tier": str(p.get("tier") or ""),
                "realm": realm,
                "content_level": int(p.get("content_level") or 0),
                "is_heroine": k in heroine_ids,
                "sect_leader_of": sect_name_by_leader.get(k, ""),
                "great_sect_master_of": great_sect_by_leader.get(k, ""),
                "has_build": has_build,
                "has_root": has_root,
                "has_variant_root": has_variant_root,
                "root_elements": sorted(root_elements.keys()),
                "root_variants": sorted(root_variants.keys()),
                "thien_phu_count": thien_phu_count,
                "has_full_thien_phu": has_full_thien_phu,
                "archetype": archetype,
                "stage": stage,
                "note_len": note_len,
                "combat_traits_count": combat_traits_count,
                "main_tech": main_tech,
                "main_layer": main_layer,
                "main_tier": main_tier,
                "aux_count": aux_count,
                "unlocked_tech_arts_count": len(unlocked_tech_arts),
                "item_combat_arts_count": item_combat_arts_count,
                "unlocked_arts_count": unlocked_arts_count,
                "active_non_vanilla_arts_count": len(active_arts),
                "damaging_arts_count": damaging_arts_count,
                "soul_arts_count": soul_arts_count,
                "heal_arts_count": heal_arts_count,
                "active_rule_words": active_rule_words,
                "craft_notables_count": craft_notables_count,
                "tech_passives_count": tech_passives_count,
                "tech_effects_count": tech_effects_count,
                "skills_count": skills_count,
                "gear_count": gear_count,
                "named_gear_count": named_gear_count,
                "holder_bound_count": holder_bound_count,
                "unique_named_count": unique_named_count,
                "max_named_grade": max_named_grade,
                "item_effects_count": item_effects_count,
                "item_arts_count": item_arts_count,
                "item_wards_count": item_wards_count,
                "item_reserve_arts_count": item_reserve_arts_count,
                "custom_item_features_count": custom_item_features_count,
                "set_bonus_effects_count": set_bonus_effects_count,
                "custom_gear_mechanics_count": custom_gear_mechanics_count,
                "active_sets_count": len(active_set_ids),
                "active_set_ids": active_set_ids,
                "full_sets_count": len(full_set_ids),
                "full_set_ids": full_set_ids,
                "tree_start": tree_start,
                "tree_targets_count": tree_targets_count,
                "keystones_count": keystones_count,
                "notables_count": notables_count,
                "canonical_dao": canonical_dao,
                "has_canonical_dao": has_canonical_dao,
                "dao_facet": dao_facet,
                "ways_unlocked": ways_unlocked,
                "ways_unlocked_count": ways_unlocked_count,
                "scripted_dao_way": scripted_dao_way,
                "has_scripted_dao": has_scripted_dao,
                "has_any_dao": has_any_dao,
                "has_authored_diagram": has_authored_diagram,
                "authored_diagram_id": authored_diagram_id,
                "beasts_owned_count": len(owned_beasts),
                "beasts_owned": owned_beasts,
                "held_gear_count": held_gear_count,
                "perks_count": perks_count,
                "has_background": has_background,
                "has_bt_fate_chance": has_bt_fate_chance,
                "has_authored_fates": has_authored_fates,
                "has_beast_combat": False,
                "has_beast_strikes": False,
                "beast_strikes": "",
                "beast_power_share": 0.0,
                "beast_combat_note_len": 0,
                "customization_layers": layers,
                "customization_layers_count": len(layers),
                "synergy_pillar_names": synergy_pillars,
                "synergy_pillars_count": len(synergy_pillars),
                # Art & Mechanic Complexity
                "mechanic_arts_count": mechanic_arts_count,
                "wards_count": wards_count,
                "reserve_arts_count": reserve_arts_count,
                "combat_roles": sorted(combat_roles),
                "combat_roles_count": len(combat_roles),
                "distinct_mechanics": sorted(distinct_mechs),
                "distinct_mechanics_count": len(distinct_mechs),
                "art_effects_count": art_effects_count,
                "keystone_tradeoffs_count": keystone_tradeoffs_count,
                "only_tag_stripped_count": only_tag_stripped_count,
                # Cross-Layer Synergy
                "scoped_mods_matched": scoped_mods_matched,
                "scoped_mods_dead": scoped_mods_dead,
                "dead_mod_details": dead_mods_all[:6],
                "synergy_coherence": synergy_coherence,
                "focal_tag": focal_tag,
                "focal_layers": focal_layers,
                "enabler_layers": enabler_layers,
                # Combat Effectiveness (Realm + Stage-Normalized)
                "elo_rating": elo_val,
                "elo_rank": elo_rank,
                "elo": elo_val,
                "global_rank": elo_rank,
                "realm_elo_pct": realm_elo_pct,
                "elo_vs_median": elo_vs_median,
                "stage_elo_pct": stage_elo_pct,
                "elo_vs_stage_median": elo_vs_stage_median,
                "elo_stage_deficit": elo_stage_deficit,
                "eff_elo_pct": eff_elo_pct,
                "eff_vs_median": eff_vs_median,
                "combat_proven": combat_proven,
                "combat_strong": combat_strong,
                "player_buildable": player_buildable,
            }

            raw_entries[k] = m
            lint_contexts[k] = {
                **m,
                "note": note,
                "traits": traits,
                "skills": skills_dict,
                "root_elements_map": root_elements,
                "root_variants_map": root_variants,
                "all_tech_entries": all_tech_entries,
                "adapted_tech_ids": adapted_tech_ids,
                "adapted_art_ids": adapted_art_ids,
                "gear_list": gear_list,
                "equipped_named_ids": equipped_named_ids,
                "valid_targets": valid_targets,
                "held_effect_names": held_effect_names,
                "active_art_dicts": active_arts,
                "active_rolled_art_dicts": active_rolled_arts,
                "art_origin_by_id": art_origin_by_id,
                "art_contexts": art_contexts,
                "active_stacks": active_stacks,
                "active_statuses": active_statuses,
                "all_art_tags_canon": all_art_tags_canon,
                "stack_aliases": stack_aliases,
            }
            peer_rows[k] = {
                "alive": alive,
                "has_build": has_build,
                "sect": str(p.get("sect") or ""),
                "is_heroine": k in heroine_ids,
                "non_rolled_art_ids": {str(a.get("id") or "") for a in active_arts if a.get("id")},
            }
        else:
            b = beasts_by_id[k]
            root_obj = b.get("root") if isinstance(b.get("root"), dict) else {}
            root_elements = root_obj.get("elements") if isinstance(root_obj.get("elements"), dict) else {}
            root_variants = root_obj.get("variants") if isinstance(root_obj.get("variants"), dict) else {}
            has_root = bool(root_elements or root_variants)
            has_variant_root = bool(root_variants)

            combat = b.get("combat") if isinstance(b.get("combat"), dict) else {}
            has_beast_combat = bool(combat)
            strikes_raw = combat.get("strikes")
            if isinstance(strikes_raw, list):
                beast_strikes = ",".join(str(x).strip() for x in strikes_raw if str(x).strip())
            else:
                beast_strikes = str(strikes_raw or "").strip()
            has_beast_strikes = bool(beast_strikes)
            beast_power_share = float(combat.get("power_share") or 0.0)
            beast_combat_note_len = len(str(combat.get("note") or "").strip())
            b_realm = str(b.get("realm") or "")
            r_vals = realm_elos.get(b_realm, [])
            r_med = realm_medians.get(b_realm)
            if elo_val is not None and r_vals:
                b_rpct = round(sum(1 for e in r_vals if e <= elo_val) / len(r_vals), 4)
                b_vmed = round(elo_val / r_med, 4) if (r_med is not None and r_med > 0.0) else None
            else:
                b_rpct = 0.0
                b_vmed = None

            m = {
                "key": k,
                "name": str(b.get("name_hv") or k),
                "kind": "beast",
                "alive": bool(b.get("alive", True)),
                "tier": "beast",
                "realm": b_realm,
                "content_level": int(b.get("content_level") or 0),
                "is_heroine": False,
                "sect_leader_of": "",
                "great_sect_master_of": "",
                "has_build": False,
                "has_root": has_root,
                "has_variant_root": has_variant_root,
                "root_elements": sorted(root_elements.keys()),
                "root_variants": sorted(root_variants.keys()),
                "thien_phu_count": 0,
                "has_full_thien_phu": False,
                "archetype": "",
                "stage": int(b.get("stage") or 0),
                "note_len": beast_combat_note_len,
                "combat_traits_count": 0,
                "main_tech": "",
                "main_layer": 0,
                "main_tier": 0,
                "aux_count": 0,
                "unlocked_tech_arts_count": 0,
                "item_combat_arts_count": 0,
                "unlocked_arts_count": 0,
                "active_non_vanilla_arts_count": 0,
                "damaging_arts_count": 0,
                "soul_arts_count": 0,
                "heal_arts_count": 0,
                "active_rule_words": 0,
                "craft_notables_count": 0,
                "tech_passives_count": 0,
                "tech_effects_count": 0,
                "skills_count": 0,
                "gear_count": 0,
                "named_gear_count": 0,
                "holder_bound_count": 0,
                "unique_named_count": 0,
                "max_named_grade": 0,
                "item_effects_count": 0,
                "item_arts_count": 0,
                "item_wards_count": 0,
                "item_reserve_arts_count": 0,
                "custom_item_features_count": 0,
                "set_bonus_effects_count": 0,
                "custom_gear_mechanics_count": 0,
                "active_sets_count": 0,
                "active_set_ids": [],
                "full_sets_count": 0,
                "full_set_ids": [],
                "tree_start": "",
                "tree_targets_count": 0,
                "keystones_count": 0,
                "notables_count": 0,
                "canonical_dao": "",
                "has_canonical_dao": False,
                "dao_facet": "",
                "ways_unlocked": [],
                "ways_unlocked_count": 0,
                "scripted_dao_way": "",
                "has_scripted_dao": False,
                "has_any_dao": False,
                "has_authored_diagram": False,
                "authored_diagram_id": "",
                "beasts_owned_count": 0,
                "beasts_owned": [],
                "held_gear_count": 0,
                "perks_count": 0,
                "has_background": False,
                "has_bt_fate_chance": False,
                "has_authored_fates": False,
                "has_beast_combat": has_beast_combat,
                "has_beast_strikes": has_beast_strikes,
                "beast_strikes": beast_strikes,
                "beast_power_share": beast_power_share,
                "beast_combat_note_len": beast_combat_note_len,
                "customization_layers": [],
                "customization_layers_count": 0,
                "synergy_pillar_names": [],
                "synergy_pillars_count": 0,
                "mechanic_arts_count": 0,
                "wards_count": 0,
                "reserve_arts_count": 0,
                "combat_roles": ["strike"] if has_beast_strikes else [],
                "combat_roles_count": 1 if has_beast_strikes else 0,
                "distinct_mechanics": [],
                "distinct_mechanics_count": 0,
                "art_effects_count": 0,
                "keystone_tradeoffs_count": 0,
                "only_tag_stripped_count": 0,
                "scoped_mods_matched": 0,
                "scoped_mods_dead": 0,
                "dead_mod_details": [],
                "synergy_coherence": 1.0,
                "focal_tag": _canon_tag(next(iter(root_elements or root_variants), "")),
                "focal_layers": 1 if has_root else 0,
                "enabler_layers": 0,
                "elo_rating": elo_val,
                "elo_rank": elo_rank,
                "elo": elo_val,
                "global_rank": elo_rank,
                "realm_elo_pct": b_rpct,
                "elo_vs_median": b_vmed,
                "stage_elo_pct": b_rpct,
                "elo_vs_stage_median": b_vmed,
                "elo_stage_deficit": round(float(r_med) - float(elo_val), 1) if (elo_val is not None and r_med is not None) else None,
                "eff_elo_pct": b_rpct,
                "eff_vs_median": b_vmed,
                "combat_proven": bool(b_rpct >= 0.50 or (b_vmed is not None and b_vmed >= 0.95)),
                "combat_strong": bool(b_rpct >= 0.65 or (b_vmed is not None and b_vmed >= 1.00)),
                "player_buildable": False,
            }
            raw_entries[k] = m

    # Pass B: Cross-peer clone index (LINT-B15) + per-character LINT-B01..B25 + v3.1 Synergy-First Scoring
    peer_clone_index = lcb.build_peer_clone_index(peer_rows)
    result: dict[str, dict[str, Any]] = {}

    for k in ordered_keys:
        m = raw_entries[k]
        if k in lint_contexts:
            ctx = lint_contexts[k]
            warnings = lcb.lint_character(
                ctx,
                data,
                peer_clone_info=peer_clone_index.get(k),
                sim_entry=sim_telemetry.get(k),
            )
            syn_info = _detect_synergy_links(ctx, data, warnings)
        else:
            warnings = []
            syn_info = {
                "S_syn_engine": 0.0,
                "synergy_links": [],
                "cross_source_chains_count": 0,
                "intra_canon_chains_count": 0,
                "cross_layer_bridges_count": 0,
                "cross_layer_bridge_layers": [],
                "feedback_loops_count": 0,
            }

        m["preflight_warnings"] = warnings
        m["p0_count"] = sum(1 for w in warnings if w["severity"] == "P0")
        m["p1_count"] = sum(1 for w in warnings if w["severity"] == "P1")
        m["badge_count"] = sum(1 for w in warnings if w["severity"] == "BADGE")
        m["synergy_links"] = syn_info["synergy_links"]
        m["synergy_link_counts"] = {
            "cross_source": syn_info["cross_source_chains_count"],
            "intra_canon": syn_info["intra_canon_chains_count"],
            "cross_layer_bridges": syn_info["cross_layer_bridges_count"],
            "feedback_loops": syn_info["feedback_loops_count"],
        }

        # Evaluate decoupled build_depth (0..10) AFTER p0_count is known (for Lv 9 zero-P0 gate)
        level, checklist, next_level_gaps = evaluate_build_checklist(m)
        m["build_level"] = level
        m["build_depth"] = level
        m["checklist"] = checklist
        m["next_level_gaps"] = next_level_gaps

        # Compute v3.1 Synergy-First Craft Score, 3-bar readout, mimic_tier & badges
        v3_out = _score_v3_1_build(m, syn_info, warnings)
        m.update(v3_out)
        # Keep backward-compatible mimic_rating synced to v3_mimic_tier
        m["mimic_rating"] = m["v3_mimic_tier"]

        syn_en, syn_vi = _format_synergy_summaries(m, level)
        m["synergy_summary"] = syn_en
        m["synergy_summary_vi"] = syn_vi
        result[k] = m

    return result


def _insert_build_level_after_content_level(entry: dict[str, Any], value: int) -> dict[str, Any]:
    """Return a shallow copy of ``entry`` with ``build_level`` placed immediately after ``content_level``."""
    out: dict[str, Any] = {}
    inserted = False
    for k, v in entry.items():
        if k == "build_level":
            continue
        out[k] = v
        if k == "content_level":
            out["build_level"] = value
            inserted = True
    if not inserted:
        out["build_level"] = value
    return out


def write_build_levels(repo_root: Path, metrics: dict[str, dict[str, Any]]) -> tuple[int, int]:
    """Write computed ``build_level`` (0..10) right after ``content_level`` in world_history.json.

    Preserves existing key ordering and exact 1-space JSON formatting (UTF-8, LF, trailing newline).
    Returns ``(updated_count, total_entries)``.
    """
    wh_path = repo_root / WORLD_HISTORY_REL
    wh = _load_json(wh_path)

    updated = 0
    total = 0
    for section in ("people", "beasts"):
        entries = wh.get(section) or []
        new_entries: list[dict[str, Any]] = []
        for entry in entries:
            k = entry["key"]
            target_lv = metrics[k]["build_level"]
            total += 1
            keys_list = list(entry.keys())
            already_positioned = (
                type(entry.get("build_level")) is int
                and entry.get("build_level") == target_lv
                and (
                    "content_level" not in entry
                    or (
                        "build_level" in entry
                        and keys_list.index("build_level") == keys_list.index("content_level") + 1
                    )
                )
            )
            if not already_positioned:
                updated += 1
            new_entries.append(_insert_build_level_after_content_level(entry, target_lv))
        wh[section] = new_entries

    rendered = json.dumps(wh, ensure_ascii=False, indent=1) + "\n"
    wh_path.write_text(rendered, encoding="utf-8", newline="\n")
    return updated, total


def check_build_levels(repo_root: Path, metrics: dict[str, dict[str, Any]]) -> list[str]:
    """Verify every person and beast in world_history.json has exact computed build_level (0..10)."""
    wh = _load_json(repo_root / WORLD_HISTORY_REL)
    errors: list[str] = []
    seen: set[str] = set()

    for section in ("people", "beasts"):
        for entry in wh.get(section) or []:
            k = entry["key"]
            seen.add(k)
            expected = metrics[k]["build_level"]
            actual = entry.get("build_level")
            if type(actual) is not int or actual != expected:
                errors.append(
                    f"{section}.{k}: expected build_level={expected}, found {actual!r}"
                )
            elif not (0 <= actual <= 10):
                errors.append(
                    f"{section}.{k}: build_level={actual} out of range 0..10"
                )

    missing = set(metrics) - seen
    for k in sorted(missing):
        errors.append(f"metrics.{k}: missing from world_history.json")
    return errors


def _sort_key_depth(m: dict[str, Any]) -> tuple[Any, ...]:
    """Deterministic sort by v3.1 Craft, decoupled build_depth, synergy & Elo."""
    return (
        -m["build_level"],
        -m["v3_craft_score"],
        -m["synergy_score"],
        -m["eff_elo_pct"],
        m["key"],
    )


def _fmt_row(m: dict[str, Any]) -> str:
    gaps = ",".join(g["id"] for g in m["next_level_gaps"]) if m["next_level_gaps"] else "-"
    elo_str = f"{m['elo_rating']:6.0f}" if m["elo_rating"] is not None else "     -"
    rpct_str = f"{m['eff_elo_pct']*100:3.0f}%" if m["elo_rating"] is not None else "  -"
    return (
        f"  BL{m['build_level']:2d} CL{m['content_level']:2d} "
        f"| {m['key']:22s} {m['kind'][0].upper()} "
        f"T={m['tier'][:2]:2s} {m['realm']:10s} "
        f"craft={m['v3_craft_score']:4.2f}(S={m['synergy_score']:4.1f},V={m['viability_score']:4.1f},C={m['clarity_score']:4.1f}) "
        f"elo={elo_str}({rpct_str}) mim={m['v3_mimic_tier']:7s} [{m['stature_badge']:13s}] "
        f"P0={m['p0_count']} P1={m['p1_count']} | next={gaps}"
    )


def print_report(metrics: dict[str, dict[str, Any]]) -> None:
    """Print full 0-10 decoupled depth distribution, v3.1 mimic tiers, and audits."""
    print("=== STANDARDIZED CHARACTER BUILD DEPTH LEVEL DISTRIBUTION (0-10) [PASS 3 / v3.1 SYNERGY-FIRST] ===")
    print(
        f"{'Lv':>3s}  {'Name (EN)':32s} {'Living':>7s} {'Dead':>6s} {'Beast':>6s} {'WH Tot':>7s}"
        f" | {'T-A':>5s} {'T-B':>5s} {'T-C':>5s} {'Other':>5s}"
    )
    print("-" * 95)

    tot_l = tot_d = tot_b = tot_wh = tot_ta = tot_tb = tot_tc = tot_to = 0
    for lv in range(0, 11):
        ms = [m for m in metrics.values() if m["build_level"] == lv]
        l_cnt = sum(1 for m in ms if m["kind"] == "living")
        d_cnt = sum(1 for m in ms if m["kind"] == "dead")
        b_cnt = sum(1 for m in ms if m["kind"] == "beast")
        ta = sum(1 for m in ms if m["tier"] == "A")
        tb = sum(1 for m in ms if m["tier"] == "B")
        tc = sum(1 for m in ms if m["tier"] == "C")
        to = len(ms) - ta - tb - tc
        tot_l += l_cnt
        tot_d += d_cnt
        tot_b += b_cnt
        tot_wh += len(ms)
        tot_ta += ta
        tot_tb += tb
        tot_tc += tc
        tot_to += to
        name_en = BUILD_LEVEL_BY_NUM[lv]["name_en"]
        suffix = f" (+{PROCEDURAL_WORLD_START_COUNT} proc NPCs)" if lv == 0 else ""
        print(
            f"{lv:3d}  {name_en:32s} {l_cnt:7d} {d_cnt:6d} {b_cnt:6d} {len(ms):7d}"
            f" | {ta:5d} {tb:5d} {tc:5d} {to:5d}{suffix}"
        )
    print("-" * 95)
    print(
        f"{'0-10':>4s} {'World History Total':31s} {tot_l:7d} {tot_d:6d} {tot_b:6d} {tot_wh:7d}"
        f" | {tot_ta:5d} {tot_tb:5d} {tot_tc:5d} {tot_to:5d}"
    )

    mim_dist = Counter(m["v3_mimic_tier"] for m in metrics.values())
    print("\n=== v3.1 SYNERGY-FIRST MIMICABILITY TIER DISTRIBUTION ===")
    for rk in ("apex", "high", "solid", "partial", "trap", "unauthored"):
        print(f"  {rk:12s} ({MIMIC_RATING_LABELS[rk]['name_en']:22s}): {mim_dist[rk]:4d}")

    st_dist = Counter(m["stature_badge"] for m in metrics.values() if m["kind"] == "living" and m["has_build"])
    print("\n=== STATURE BADGE DISTRIBUTION (LIVING AUTHORED) ===")
    for sb in ("OVERTUNED", "HOT", "HONEST", "UNDERSTATURED", "UNDERPOWERED"):
        print(f"  {sb:16s}: {st_dist[sb]:4d}")

    apex_ms = sorted(
        (m for m in metrics.values() if m["v3_mimic_tier"] == "apex"),
        key=lambda m: (-m["v3_craft_score"], -m["synergy_score"], m["key"]),
    )
    print(f"\n=== TOP 20 v3.1 APEX BUILDS ({len(apex_ms)} total) ===")
    for m in apex_ms[:20]:
        print(_fmt_row(m))

    lv9 = sorted((m for m in metrics.values() if m["build_level"] == 9), key=_sort_key_depth)
    print(f"\n=== ALL LEVEL 9 — FULL ARMORY & LORE COMPLETENESS ({len(lv9)}) ===")
    for m in lv9[:25]:
        print(_fmt_row(m))

    traps = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["v3_mimic_tier"] == "trap"),
        key=lambda m: (-m["p0_count"], m["v3_craft_score"], m["key"]),
    )
    print(f"\n=== P0 TRAP & BROKEN BUILDS ({len(traps)} total, showing top 25) ===")
    for m in traps[:25]:
        rids = ",".join(sorted({w["rule_id"] for w in m["preflight_warnings"] if w["severity"] == "P0"}))
        print(f"  {m['key']:22s} {m['realm']:10s} craft={m['v3_craft_score']:4.2f} P0=[{rids or 'elo/buildable'}]")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Assign, verify, and report Pass 3 (v3.1 Synergy-First) Build Depth Levels & Craft Scores."
    )
    parser.add_argument(
        "--write",
        action="store_true",
        help="Write computed build_level (0..10) into assets/data/world_history.json.",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify assets/data/world_history.json matches computed build_level values.",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="Print full 0-10 distribution tables, v3.1 craft/mimic tiers, and audits.",
    )
    args = parser.parse_args(argv)

    if not (args.write or args.check or args.report):
        args.report = True

    metrics = compute_cast_build_metrics(REPO_ROOT)

    if args.write:
        updated, total = write_build_levels(REPO_ROOT, metrics)
        print(f"WRITE OK: updated {updated}/{total} entries in {WORLD_HISTORY_REL.as_posix()}")

    if args.report:
        print_report(metrics)

    if args.check:
        errors = check_build_levels(REPO_ROOT, metrics)
        if errors:
            print(
                f"CHECK FAIL: {len(errors)} build_level drift(s) in {WORLD_HISTORY_REL.as_posix()}:",
                file=sys.stderr,
            )
            for err in errors[:30]:
                print(f"  - {err}", file=sys.stderr)
            if len(errors) > 30:
                print(f"  ... and {len(errors) - 30} more", file=sys.stderr)
            return 1
        print(
            f"CHECK PASS: all {len(metrics)} entries in {WORLD_HISTORY_REL.as_posix()} "
            "match computed build_level (0..10)."
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
