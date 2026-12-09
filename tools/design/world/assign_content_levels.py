#!/usr/bin/env python3
"""Compute, audit, and assign per-character Content Levels (0-10) for Ten Thousand Daos.

Single source of truth for:
  - ``DESIGN_AXES`` (5 standardized character design axes, bilingual EN/VI)
  - ``CONTENT_LEVEL_RUBRIC`` (bilingual EN/VI rubric + gate summaries for Levels 0..10)
  - ``CONTENT_LEVEL_BY_NUM`` (lookup dict keyed by level 0..10)
  - ``PROCEDURAL_WORLD_START_COUNT`` (Level 0 unauthored procedural NPC count at world start)
  - ``compute_cast_content_metrics(repo_root)`` (full authoring inventory + structured checklist)
  - ``evaluate_content_checklist(metrics)`` (strict cumulative 1..10 checklist evaluation)
  - ``assign_content_level(metrics)`` (deterministic cumulative checklist 1..10 assignment)

Levels ``1..10`` are defined strictly by explicit, inspectable ``[x] / [ ]`` cumulative
checklist gates across 5 Design Axes (zero opaque float scores). Every authored entry in
``assets/data/world_history.json`` (1,994 people + 21 spirit beasts = 2,015 total entries)
receives an integer ``content_level`` in ``1..10``. Level ``0`` is reserved strictly for
unauthored procedural world-fill NPCs (3,167 at world start, outside ``world_history.json``).
Timed arrivals (16 entries in ``cast_life_events.json``) are tracked separately outside
``world_history.json``.

This module is intentionally self-contained (no import of ``tools/site/export_characters.py``)
so ``export_characters.py`` can import ``CONTENT_LEVEL_RUBRIC``, ``DESIGN_AXES``, and
``compute_cast_content_metrics`` cleanly without circular dependencies.

CLI flags:
  --write    Update ``content_level`` on every entry in ``assets/data/world_history.json``.
  --check    Verify ``world_history.json`` matches computed levels (exit 0 on exact match).
  --report   Print full 0-10 distribution tables, top cast checklist status, and audits.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
WORLD_HISTORY_REL = Path("assets/data/world_history.json")
PACK_HEROINES_REL = Path("design/world/depth/overnight_2026_12_05/pack_heroines.json")

PROCEDURAL_WORLD_START_COUNT: int = 3167

DESIGN_AXES: tuple[dict[str, str], ...] = (
    {
        "id": "identity_lore",
        "name_en": "Identity & Lore",
        "name_vi": "Danh Tính & Điển Tích",
    },
    {
        "id": "voice_interactivity",
        "name_en": "Voice & Interactivity",
        "name_vi": "Lời Thoại & Tương Tác",
    },
    {
        "id": "storyline_depth",
        "name_en": "Storyline Depth",
        "name_vi": "Chiều Sâu Cốt Truyện",
    },
    {
        "id": "world_fate_impact",
        "name_en": "World & Fate Impact",
        "name_vi": "Tác Động Thế Cục & Vận Mệnh",
    },
    {
        "id": "mortality_aftermath",
        "name_en": "Mortality & Aftermath",
        "name_vi": "Sinh Tử & Hậu Sự",
    },
)

CONTENT_LEVEL_RUBRIC: tuple[dict[str, Any], ...] = (
    {
        "level": 0,
        "name_en": "Unauthored",
        "name_vi": "Chưa biên soạn",
        "desc_en": (
            "Procedural world-fill cultivators generated at world start (3,167 NPCs outside "
            "world_history.json), with no hand-authored identity or custom portrait."
        ),
        "desc_vi": (
            "Tu sĩ ngẫu nhiên sinh ra lúc khởi thế (3.167 NPC ngoài world_history.json), "
            "không có hồ sơ hay chân dung biên soạn riêng."
        ),
        "gate_summary_en": "Procedural world-fill NPC (not in world_history.json).",
        "gate_summary_vi": "NPC sinh ngẫu nhiên (không nằm trong world_history.json).",
    },
    {
        "level": 1,
        "name_en": "Roster Stub",
        "name_vi": "Hồ Sơ Sơ Khai",
        "desc_en": (
            "Authored entry in world_history.json with identity (name, role/species), custom "
            "portrait, and base build or historical record."
        ),
        "desc_vi": (
            "Hồ sơ biên soạn tối giản trong world_history.json gồm danh tính (tên, vai trò/chủng "
            "loài), chân dung riêng và lối tu hoặc sử ký cơ bản."
        ),
        "gate_summary_en": "Authored entry with name, role/species, portrait, and build/record.",
        "gate_summary_vi": "Có hồ sơ gồm tên, vai trò/loài, chân dung riêng và lối tu hoặc sử ký.",
    },
    {
        "level": 2,
        "name_en": "Connected Cast",
        "name_vi": "Nhân Vật Cơ Bản",
        "desc_en": (
            "Lv 1 plus authored gloss and a world anchor: 1+ authored tie, 1+ chronicle/place-lore "
            "entry, or spirit beast owner and backstory."
        ),
        "desc_vi": (
            "Lv 1 kèm thích nghĩa và điểm neo thế giới: 1+ nhân duyên, 1+ sử liệu/địa chí, "
            "hoặc chủ nhân và lai lịch linh thú."
        ),
        "gate_summary_en": "Lv 1 + gloss + world anchor (1+ tie, 1+ lore entry, or beast owner+backstory).",
        "gate_summary_vi": "Lv 1 + thích nghĩa + điểm neo (1+ nhân duyên, 1+ sử/địa chí, hoặc chủ+lai lịch thú).",
    },
    {
        "level": 3,
        "name_en": "Textured Cast",
        "name_vi": "Nhân Vật Có Nét",
        "desc_en": (
            "Lv 2 plus extra craft: 3+ ties, custom canonical/scripted Dao, signature named/set/"
            "legendary item, 2+ chronicle/place-lore entries, beast backstory+bond, or any "
            "dialogue/wants/secret/SWE/CLE/story touchpoint."
        ),
        "desc_vi": (
            "Lv 2 kèm điểm nhấn riêng: 3+ nhân duyên, Đạo lộ riêng, pháp bảo/bộ trang bị hữu danh, "
            "2+ sử liệu/địa chí, lai lịch+khế ước linh thú, hoặc bất kỳ điểm chạm thoại/sự kiện nào."
        ),
        "gate_summary_en": (
            "Lv 2 + extra craft (3+ ties, custom Dao, signature item, 2+ lore, beast bond, or any narrative touchpoint)."
        ),
        "gate_summary_vi": (
            "Lv 2 + điểm nhấn (3+ nhân duyên, Đạo lộ, bảo vật hữu danh, 2+ sử/địa chí, khế ước thú, hoặc điểm chạm tự sự)."
        ),
    },
    {
        "level": 4,
        "name_en": "Profiled / Chronicled",
        "name_vi": "Có Chiều Sâu",
        "desc_en": (
            "Lv 3 plus interiority or deep historical legacy: wants + secret, personal greeting "
            "dialogue, or 4+ chronicle/place-lore entries (natural ceiling for dead historical legends)."
        ),
        "desc_vi": (
            "Lv 3 kèm nội tâm hoặc dấu ấn lịch sử sâu đậm: có tâm nguyện + bí mật, lời chào riêng, "
            "hoặc 4+ sử liệu/địa chí (mức trần tự nhiên của cố nhân lịch sử)."
        ),
        "gate_summary_en": "Lv 3 + interiority (wants+secret or greet) OR 4+ chronicle/place-lore entries.",
        "gate_summary_vi": "Lv 3 + nội tâm (tâm nguyện+bí mật hoặc lời chào) HOẶC 4+ sử liệu/địa chí.",
    },
    {
        "level": 5,
        "name_en": "Voiced Interactive",
        "name_vi": "Có Lời Thoại",
        "desc_en": (
            "Living character at Lv 4 with full interior profile (wants + secret) and personal "
            "dialogue (greet plus news, bond lines, custom talk template, primary story, or primary SWE)."
        ),
        "desc_vi": (
            "Nhân vật sống đạt Lv 4 có đủ tâm nguyện + bí mật và lời thoại cá nhân (lời chào kèm "
            "tin thế sự, thoại nhân duyên, mẫu đối thoại riêng, cốt truyện chính hoặc biến cố chính)."
        ),
        "gate_summary_en": "Living + Lv 4 + wants & secret + greet + news/bond/custom-talk/primary arc.",
        "gate_summary_vi": "Còn sống + Lv 4 + tâm nguyện & bí mật + lời chào + tin tức/nhân duyên/tuyến chính.",
    },
    {
        "level": 6,
        "name_en": "Active World Cast",
        "name_vi": "Nhân Vật Hoạt Động",
        "desc_en": (
            "Lv 5 plus 1+ active narrative system: primary story, player-steerable SWE, 2+ CastLife "
            "scenarios, courtship arc, or bond lines paired with hooks/quests/world-flag lines."
        ),
        "desc_vi": (
            "Lv 5 kèm 1+ hệ thống tự sự hoạt động: cốt truyện chính, biến cố thế giới có thể định "
            "hướng, 2+ kịch bản đời sống, tuyến cầu duyên, hoặc thoại nhân duyên kèm móc nối/nhiệm vụ/thoại thế sự."
        ),
        "gate_summary_en": "Lv 5 + 1+ active system (story, steerable SWE, 2+ CastLife, courtship, or bond+hook/quest/2+ WFL).",
        "gate_summary_vi": "Lv 5 + 1+ hệ thống tự sự (truyện, SWE định hướng, 2+ đời sống, cầu duyên, hoặc nhân duyên+móc nối).",
    },
    {
        "level": 7,
        "name_en": "Storied Cast",
        "name_vi": "Nhân Vật Nổi Bật",
        "desc_en": (
            "Lv 6 plus a real playable storyline (1+ primary story with >=3 stage beats and >=6 "
            "player choices) and >=1 second narrative/world pillar."
        ),
        "desc_vi": (
            "Lv 6 kèm tuyến cốt truyện chơi được hoàn chỉnh (1+ cốt truyện chính với >=3 nhịp sự "
            "kiện và >=6 lựa chọn) cùng >=1 trụ cột tự sự/thế giới thứ hai."
        ),
        "gate_summary_en": "Lv 6 + playable story (>=1 story, >=3 beats, >=6 choices) + >=1 second pillar.",
        "gate_summary_vi": "Lv 6 + cốt truyện chơi được (>=1 truyện, >=3 nhịp, >=6 lựa chọn) + >=1 trụ cột phụ.",
    },
    {
        "level": 8,
        "name_en": "Multi-Arc & Consequential",
        "name_vi": "Nhân Vật Quan Trọng",
        "desc_en": (
            "Lv 7 plus multi-arc storyline (>=2 stories, >=8 beats, >=20 choices) OR major fate "
            "steerer (>=2 steerable SWEs + >=4 beats & >=12 choices), paired with CastLife/courtship "
            "and reactive world presence."
        ),
        "desc_vi": (
            "Lv 7 kèm đa tuyến cốt truyện (>=2 truyện, >=8 nhịp, >=20 lựa chọn) HOẶC nhân vật xoay "
            "chuyển thế cục (>=2 SWE định hướng + >=4 nhịp & >=12 lựa chọn), cùng đời sống/cầu duyên và thoại phản hồi."
        ),
        "gate_summary_en": (
            "Lv 7 + (multi-arc >=2 st/8b/20ch OR >=2 SWE + 4b/12ch) + (2+ CastLife or courtship) + (3+ WFL / 2+ rumours / bond)."
        ),
        "gate_summary_vi": (
            "Lv 7 + (đa tuyến >=2 truyện/8 nhịp/20 chọn HOẶC >=2 SWE + 4 nhịp/12 chọn) + đời sống/cầu duyên + phản hồi thế sự."
        ),
    },
    {
        "level": 9,
        "name_en": "Pillar Character",
        "name_vi": "Nhân Vật Trụ Cột",
        "desc_en": (
            "Lv 8 plus all 3 core engines (>=3 stories with >=10 beats, >=28 choices, >=2 world flags; "
            ">=2 steerable SWEs; >=3 CastLife or courtship), >=2 interactivity pillars, and >=5 "
            "reactive world-flag/rumour lines."
        ),
        "desc_vi": (
            "Lv 8 hội tụ đủ cả 3 trục cốt lõi (>=3 truyện, >=10 nhịp, >=28 lựa chọn, >=2 cờ thế giới; "
            ">=2 SWE định hướng; >=3 kịch bản đời sống hoặc cầu duyên), >=2 trụ cột tương tác và >=5 dòng thoại/đồn đại thế sự."
        ),
        "gate_summary_en": (
            "Lv 8 + 3 core engines (>=3 st/10b/28ch/2fl; >=2 SWE; >=3 CastLife or courtship) + >=2 pillars + >=5 WFL+rumours."
        ),
        "gate_summary_vi": (
            "Lv 8 + đủ 3 trục (>=3 truyện/10 nhịp/28 chọn/2 cờ; >=2 SWE; >=3 đời sống/cầu duyên) + >=2 trụ tương tác + >=5 thế sự."
        ),
    },
    {
        "level": 10,
        "name_en": "Complete Flagship",
        "name_vi": "Nhân Vật Hạt Nhân",
        "desc_en": (
            "True gold standard: Lv 9 plus sprawling storyline (>=4 stories, >=15 beats, >=50 choices, "
            ">=4 flags), >=3 steerable SWEs, full voice & intimacy (greet+news+bond), >=3 interactivity "
            "pillars, >=7 world-flag lines, and Death / Aftermath Reactivity."
        ),
        "desc_vi": (
            "Chuẩn vàng tuyệt đối: Lv 9 kèm đại tuyến truyện (>=4 truyện, >=15 nhịp, >=50 lựa chọn, "
            ">=4 cờ), >=3 SWE định hướng, đủ thoại & tình cảm (chào+tin+nhân duyên), >=3 trụ tương tác, "
            ">=7 thoại thế sự và Phản Ứng Sinh Tử / Hậu Sự."
        ),
        "gate_summary_en": (
            "Lv 9 + sprawling story (>=4 st/15b/50ch/4fl) + >=3 SWE + greet+news+bond + >=3 pillars + >=7 WFL + death reactivity."
        ),
        "gate_summary_vi": (
            "Lv 9 + đại tuyến (>=4 truyện/15 nhịp/50 chọn/4 cờ) + >=3 SWE + chào+tin+nhân duyên + >=3 trụ + >=7 WFL + hậu sự sinh tử."
        ),
    },
)

CONTENT_LEVEL_BY_NUM: dict[int, dict[str, Any]] = {
    entry["level"]: entry for entry in CONTENT_LEVEL_RUBRIC
}

# Classification of world_scripted_events.json branch mutation keys
SWE_WORLD_MUTATION_KEYS: frozenset[str] = frozenset(
    {
        "set_world_flags",
        "market_shock",
        "sect_relations",
        "region_qi_shift",
        "sect_diplomacy",
        "vassal_loyalty",
        "trade_partnership",
        "technique_dissemination",
        "place_scar",
        "great_project_start",
        "royal_marriage",
        "sect_war_start",
        "sect_war_end",
    }
)

SWE_LIFE_MUTATION_KEYS: frozenset[str] = frozenset(
    {
        "add_tech",
        "stage",
        "realm",
        "ties_add",
        "rank",
        "grant_traits",
        "portrait_phase",
        "grant_gear",
        "awaken_dao",
        "home",
        "set_coping",
        "person",
    }
)

# Strict death-aftermath token matcher (avoids false hits like diep_* or fallen_sect)
DEATH_FLAG_RE = re.compile(
    r"(?:^|_)(?:dead|died|death|slain|killed|perished|mourning|mourn|martyr|funeral|aftermath_death|memorial)(?:_|$)",
    re.IGNORECASE,
)


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _count_non_empty_strings(obj: Any) -> int:
    """Count actual non-empty string lines inside a nested person_lines dict/list."""
    if isinstance(obj, str):
        return 1 if obj.strip() else 0
    if isinstance(obj, list):
        return sum(_count_non_empty_strings(item) for item in obj)
    if isinstance(obj, dict):
        return sum(_count_non_empty_strings(val) for val in obj.values())
    return 0


def _extract_set_world_flags(obj: Any) -> set[str]:
    """Extract world flag names set by a story event, SWE branch, or Cast Life scenario."""
    flags: set[str] = set()
    if isinstance(obj, dict):
        typ = obj.get("type")
        if typ in ("set_flag", "world_flag", "set_world_flag") and obj.get("flag"):
            if obj.get("scope") in (None, "world") or typ == "set_world_flag":
                flags.add(str(obj["flag"]))
        for key, val in obj.items():
            if key in ("set_world_flags", "world_flags", "world_flags_set") and isinstance(val, list):
                for item in val:
                    if isinstance(item, str) and item.strip():
                        flags.add(item)
                    elif isinstance(item, dict) and item.get("flag"):
                        flags.add(str(item["flag"]))
            else:
                flags |= _extract_set_world_flags(val)
    elif isinstance(obj, list):
        for item in obj:
            flags |= _extract_set_world_flags(item)
    return flags


def _extract_condition_cast_keys(obj: Any, valid_keys: set[str]) -> set[str]:
    """Extract cast keys referenced inside condition trees (cast_key / type=='cast_key')."""
    out: set[str] = set()
    if isinstance(obj, dict):
        ck = obj.get("cast_key")
        if isinstance(ck, str) and ck in valid_keys:
            out.add(ck)
        if obj.get("type") == "cast_key":
            val = obj.get("value")
            if isinstance(val, str) and val in valid_keys:
                out.add(val)
        for val in obj.values():
            out |= _extract_condition_cast_keys(val, valid_keys)
    elif isinstance(obj, list):
        for item in obj:
            out |= _extract_condition_cast_keys(item, valid_keys)
    return out


def _extract_dead_condition_keys(obj: Any, valid_keys: set[str]) -> set[str]:
    """Extract cast keys tested as dead (person_alive==False or requires_dead) in any tree."""
    out: set[str] = set()
    if isinstance(obj, dict):
        if obj.get("type") == "person_alive" and obj.get("value") is False:
            ck = obj.get("cast_key")
            if isinstance(ck, str) and ck in valid_keys:
                out.add(ck)
        req_dead = obj.get("requires_dead")
        if isinstance(req_dead, list):
            for k in req_dead:
                if isinstance(k, str) and k in valid_keys:
                    out.add(k)
        elif isinstance(req_dead, str) and req_dead in valid_keys:
            out.add(req_dead)
        for val in obj.values():
            out |= _extract_dead_condition_keys(val, valid_keys)
    elif isinstance(obj, list):
        for item in obj:
            out |= _extract_dead_condition_keys(item, valid_keys)
    return out


def _has_dao_lu_tie_add(obj: Any) -> bool:
    """Return True if a story event tree contains a tie_add effect creating a dao_lu bond."""
    if isinstance(obj, dict):
        if obj.get("type") == "tie_add" and (obj.get("kind") == "dao_lu" or obj.get("tie") == "dao_lu"):
            return True
        return any(_has_dao_lu_tie_add(val) for val in obj.values())
    if isinstance(obj, list):
        return any(_has_dao_lu_tie_add(item) for item in obj)
    return False


def _build_place_and_sect_collision_names(
    wh: dict[str, Any],
    wpl: dict[str, Any],
    wp: dict[str, Any],
) -> set[str]:
    """Collect known place, province, and sect names to avoid false prose name hits."""
    blocked: set[str] = set()
    for pinfo in (wpl.get("places") or {}).values():
        if isinstance(pinfo, dict) and pinfo.get("name"):
            nm = str(pinfo["name"]).strip()
            blocked.add(nm)
            parts = nm.split()
            if len(parts) >= 3:
                blocked.add(" ".join(parts[:-1]))
    for prov in wp.get("provinces") or []:
        if isinstance(prov, dict):
            if prov.get("name"):
                blocked.add(str(prov["name"]).strip())
            for pl in prov.get("places") or []:
                if isinstance(pl, dict) and pl.get("name"):
                    blocked.add(str(pl["name"]).strip())
    for sect in (wh.get("sects") or []) + (wh.get("fallen_sects") or []):
        if isinstance(sect, dict) and sect.get("name"):
            blocked.add(str(sect["name"]).strip())
    return blocked


def _compute_heroine_ids(
    repo_root: Path,
    people_by_id: dict[str, dict[str, Any]],
    stories_data: dict[str, Any],
    life_events_data: dict[str, Any],
) -> set[str]:
    """Derive canonical Heroine (Hồng Nhan) IDs matching export_characters._compute_heroine_ids."""
    candidates: set[str] = set()

    # 1. Act I Flagship Heroines pack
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

    # 2. Heroine story arcs & post-dao_lu companion chapters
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

    # 3. Female romanceable timed_arrivals (if present in world_history)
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


def evaluate_content_checklist(
    m: dict[str, Any],
) -> tuple[int, list[dict[str, Any]], list[dict[str, Any]]]:
    """Evaluate strict cumulative Level 1..10 checklist gates for one cast entry.

    Returns ``(content_level, checklist, next_level_gaps)`` where:
      - ``content_level`` is an int in ``1..10`` (highest contiguous passed level, min 1).
      - ``checklist`` is a 10-element list for Levels 1..10, each with ``level``,
        ``passed`` (cumulative), ``level_gates_passed`` (local gates only), and ``gates``.
      - ``next_level_gaps`` is the exact list of unchecked gate dicts blocking ``level + 1``
        (empty list if ``content_level == 10``).
    """
    kind = m["kind"]
    lore_entries = m["lore_entries"]
    sig_items = m["signature_items"]
    has_greet = m["has_greet"]
    has_news = m["has_news"]
    has_full_profile = m["has_wants"] and m["has_secret"]
    pillars = m["interactivity_pillars"]
    pillar_list = ", ".join(m["interactivity_pillar_names"]) if m["interactivity_pillar_names"] else "none"

    # --- Level 1: Roster Stub ---
    lv1_ok = (
        m["has_name"]
        and (m["has_role"] or m["has_species"])
        and m["portrait_count"] >= 1
        and (m["has_build"] or m["has_record"] or m["has_combat"])
    )
    lv1_gates = [
        _gate(
            "lv1_roster_stub",
            "identity_lore",
            "Authored identity, custom portrait, and base build or historical record",
            "Hồ sơ biên soạn gồm danh tính, chân dung riêng và lối tu hoặc sử ký",
            lv1_ok,
            f"portrait={m['portrait_count']}, build={m['has_build']}, record={m['has_record']}, combat={m['has_combat']}",
        )
    ]

    # --- Level 2: Connected Cast ---
    beast_anchor = kind == "beast" and m["has_owner"] and m["has_backstory"]
    lv2_anchor_ok = m["tie_count"] >= 1 or lore_entries >= 1 or beast_anchor
    lv2_gates = [
        _gate(
            "lv2_gloss",
            "identity_lore",
            "Authored gloss / epithet",
            "Có thích nghĩa / danh hiệu biên soạn",
            m["has_gloss"],
            "present" if m["has_gloss"] else "missing",
        ),
        _gate(
            "lv2_world_anchor",
            "identity_lore",
            "World anchor (1+ tie, 1+ chronicle/place-lore entry, or beast owner+backstory)",
            "Điểm neo thế giới (1+ nhân duyên, 1+ sử liệu/địa chí, hoặc chủ+lai lịch linh thú)",
            lv2_anchor_ok,
            f"ties={m['tie_count']}, lore={lore_entries}" + (", beast_owner+backstory" if beast_anchor else ""),
        ),
    ]

    # --- Level 3: Textured Cast ---
    has_touchpoint = (
        m["person_lines_count"] >= 1
        or m["bond_lines_count"] >= 1
        or m["world_flag_lines_count"] >= 1
        or m["regional_rumours_count"] >= 1
        or m["has_wants"]
        or m["has_secret"]
        or m["swe_primary"] >= 1
        or m["swe_secondary"] >= 1
        or m["cle_scenarios"] >= 1
        or m["cle_courtships"] >= 1
        or m["cle_featured"]
        or m["stories_primary"] >= 1
        or m["stories_secondary"] >= 1
        or m["hooks_count"] >= 1
        or m["quests_count"] >= 1
        or m["event_templates_count"] >= 1
    )
    beast_bond_craft = kind == "beast" and m["has_backstory"] and m["has_bond"]
    lv3_craft_ok = (
        m["tie_count"] >= 3
        or m["has_canonical_dao"]
        or m["has_scripted_dao"]
        or sig_items >= 1
        or lore_entries >= 2
        or beast_bond_craft
        or has_touchpoint
    )
    lv3_reasons: list[str] = []
    if m["tie_count"] >= 3:
        lv3_reasons.append(f"ties={m['tie_count']}")
    if m["has_canonical_dao"] or m["has_scripted_dao"]:
        lv3_reasons.append("custom_dao")
    if sig_items >= 1:
        lv3_reasons.append(f"sig_items={sig_items}")
    if lore_entries >= 2:
        lv3_reasons.append(f"lore={lore_entries}")
    if beast_bond_craft:
        lv3_reasons.append("beast_backstory+bond")
    if has_touchpoint:
        lv3_reasons.append("narrative_touchpoint")
    lv3_gates = [
        _gate(
            "lv3_extra_craft",
            "identity_lore",
            "Extra craft (3+ ties, custom Dao, signature item, 2+ lore, beast bond, or any narrative touchpoint)",
            "Điểm nhấn biên soạn (3+ nhân duyên, Đạo lộ, bảo vật hữu danh, 2+ sử/địa chí, khế ước thú, hoặc điểm chạm tự sự)",
            lv3_craft_ok,
            ", ".join(lv3_reasons) if lv3_reasons else f"ties={m['tie_count']}, lore={lore_entries}, sig_items={sig_items}",
        )
    ]

    # --- Level 4: Profiled / Chronicled ---
    lv4_ok = has_full_profile or has_greet or lore_entries >= 4
    lv4_parts: list[str] = []
    if has_full_profile:
        lv4_parts.append("wants+secret")
    if has_greet:
        lv4_parts.append("greet")
    if lore_entries >= 4:
        lv4_parts.append(f"lore={lore_entries}")
    lv4_gates = [
        _gate(
            "lv4_interiority_or_legacy",
            "identity_lore",
            "Interiority (wants+secret or greet) OR deep historical legacy (4+ chronicle/place-lore entries)",
            "Nội tâm (tâm nguyện+bí mật hoặc lời chào) HOẶC dấu ấn lịch sử sâu đậm (4+ sử liệu/địa chí)",
            lv4_ok,
            ", ".join(lv4_parts) if lv4_parts else f"wants={m['has_wants']}, secret={m['has_secret']}, greet={has_greet}, lore={lore_entries}",
        )
    ]

    # --- Level 5: Voiced Interactive ---
    lv5_second_voice = (
        has_news
        or m["bond_lines_count"] >= 1
        or m["event_templates_count"] >= 1
        or m["stories_primary"] >= 1
        or m["swe_primary"] >= 1
    )
    lv5_voice_ok = has_greet and lv5_second_voice
    lv5_gates = [
        _gate(
            "lv5_living",
            "identity_lore",
            "Living character (non-historical, non-beast)",
            "Nhân vật còn sống (không phải cố nhân hay linh thú)",
            kind == "living",
            f"kind={kind}",
        ),
        _gate(
            "lv5_full_profile",
            "identity_lore",
            "Full interior profile (wants + secret)",
            "Đầy đủ hồ sơ nội tâm (tâm nguyện + bí mật)",
            has_full_profile,
            f"wants={m['has_wants']}, secret={m['has_secret']}",
        ),
        _gate(
            "lv5_personal_dialogue",
            "voice_interactivity",
            "Personal dialogue (greet + news/bond_lines/custom talk/primary story/primary SWE)",
            "Lời thoại cá nhân (lời chào + tin tức/nhân duyên/đối thoại riêng/tuyến chính)",
            lv5_voice_ok,
            f"verbs={m['dialogue_verbs']}, bond={m['bond_lines_count']}, et={m['event_templates_count']}, stP={m['stories_primary']}, sweP={m['swe_primary']}",
        ),
    ]

    # --- Level 6: Active World Cast ---
    lv6_bond_combo = m["bond_lines_count"] >= 1 and (
        m["hooks_count"] >= 1 or m["quests_count"] >= 1 or m["world_flag_lines_count"] >= 2
    )
    lv6_ok = (
        m["stories_primary"] >= 1
        or m["swe_steerable"] >= 1
        or m["cle_scenarios"] >= 2
        or m["cle_courtships"] >= 1
        or lv6_bond_combo
    )
    lv6_gates = [
        _gate(
            "lv6_active_system",
            "storyline_depth",
            "1+ active narrative system (primary story, steerable SWE, 2+ CastLife, courtship, or bond + hook/quest/2+ WFL)",
            "1+ hệ thống tự sự hoạt động (cốt truyện, SWE định hướng, 2+ đời sống, cầu duyên, hoặc nhân duyên + móc nối)",
            lv6_ok,
            f"stories={m['stories_primary']}, swe_steer={m['swe_steerable']}, cle={m['cle_scenarios']}, court={m['cle_courtships']}, bond={m['bond_lines_count']}, hooks={m['hooks_count']}, quests={m['quests_count']}, wfl={m['world_flag_lines_count']}",
        )
    ]

    # --- Level 7: Storied Cast ---
    lv7_story_ok = m["stories_primary"] >= 1 and m["story_beats"] >= 3 and m["story_choices"] >= 6
    lv7_pillar_ok = (
        m["swe_steerable"] >= 1
        or m["cle_scenarios"] >= 1
        or m["cle_courtships"] >= 1
        or m["bond_lines_count"] >= 1
        or m["hooks_count"] >= 1
        or m["quests_count"] >= 1
        or m["event_templates_count"] >= 1
        or m["world_flag_lines_count"] >= 3
        or m["regional_rumours_count"] >= 2
    )
    lv7_gates = [
        _gate(
            "lv7_playable_storyline",
            "storyline_depth",
            "Playable primary storyline (>=1 story, >=3 beats, >=6 choices via story.stages)",
            "Tuyến cốt truyện chơi được (>=1 truyện, >=3 nhịp sự kiện, >=6 lựa chọn)",
            lv7_story_ok,
            f"{m['stories_primary']} stories, {m['story_beats']} beats, {m['story_choices']} choices",
        ),
        _gate(
            "lv7_second_pillar",
            "world_fate_impact",
            ">=1 second pillar (steerable SWE, CastLife/courtship, bond/hook/quest/custom talk, or 3+ WFL / 2+ rumours)",
            ">=1 trụ cột thứ hai (SWE định hướng, đời sống/cầu duyên, nhân duyên/móc nối/nhiệm vụ, hoặc 3+ WFL / 2+ đồn đại)",
            lv7_pillar_ok,
            f"swe={m['swe_steerable']}, cle={m['cle_scenarios']}/{m['cle_courtships']}, bond={m['bond_lines_count']}, hk={m['hooks_count']}, qt={m['quests_count']}, et={m['event_templates_count']}, wfl={m['world_flag_lines_count']}, rr={m['regional_rumours_count']}",
        ),
    ]

    # --- Level 8: Multi-Arc & Consequential ---
    lv8_multi_arc = m["stories_primary"] >= 2 and m["story_beats"] >= 8 and m["story_choices"] >= 20
    lv8_fate_steerer = m["swe_steerable"] >= 2 and m["story_beats"] >= 4 and m["story_choices"] >= 12
    lv8_arc_ok = lv8_multi_arc or lv8_fate_steerer
    lv8_cle_ok = m["cle_scenarios"] >= 2 or m["cle_courtships"] >= 1
    lv8_react_ok = (
        m["world_flag_lines_count"] >= 3
        or m["regional_rumours_count"] >= 2
        or m["bond_lines_count"] >= 1
    )
    lv8_gates = [
        _gate(
            "lv8_multi_arc_or_fate",
            "storyline_depth",
            "Multi-arc storyline (>=2 stories, >=8 beats, >=20 choices) OR major fate steerer (>=2 steerable SWEs + >=4 beats & >=12 choices)",
            "Đa tuyến truyện (>=2 truyện, >=8 nhịp, >=20 lựa chọn) HOẶC định hướng thế cục (>=2 SWE + >=4 nhịp & >=12 lựa chọn)",
            lv8_arc_ok,
            f"{m['stories_primary']} stories, {m['story_beats']} beats, {m['story_choices']} choices, {m['swe_steerable']} steerable SWEs",
        ),
        _gate(
            "lv8_cast_life",
            "world_fate_impact",
            "Living cast life (>=2 CastLife scenarios OR >=1 courtship arc)",
            "Đời sống nhân vật (>=2 kịch bản CastLife HOẶC >=1 tuyến cầu duyên)",
            lv8_cle_ok,
            f"cle_scenarios={m['cle_scenarios']}, courtships={m['cle_courtships']}",
        ),
        _gate(
            "lv8_world_reactivity",
            "voice_interactivity",
            "World & intimacy reactivity (world_flag_lines >=3 OR regional_rumours >=2 OR bond_lines >=1)",
            "Phản hồi thế sự & tình cảm (>=3 thoại thế sự HOẶC >=2 đồn đại vùng HOẶC >=1 thoại nhân duyên)",
            lv8_react_ok,
            f"wfl={m['world_flag_lines_count']}, rumours={m['regional_rumours_count']}, bond={m['bond_lines_count']}",
        ),
    ]

    # --- Level 9: Pillar Character ---
    lv9_story_ok = (
        m["stories_primary"] >= 3
        and m["story_beats"] >= 10
        and m["story_choices"] >= 28
        and m["story_flags"] >= 2
    )
    lv9_swe_ok = m["swe_steerable"] >= 2
    lv9_cle_ok = m["cle_scenarios"] >= 3 or m["cle_courtships"] >= 1
    lv9_pillars_ok = pillars >= 2
    lv9_chatter_ok = (m["world_flag_lines_count"] >= 5) or (
        (m["world_flag_lines_count"] + m["regional_rumours_count"]) >= 5
    )
    lv9_gates = [
        _gate(
            "lv9_story_engine",
            "storyline_depth",
            "Story engine (>=3 primary stories, >=10 beats, >=28 choices, >=2 story world flags)",
            "Trục cốt truyện (>=3 truyện chính, >=10 nhịp, >=28 lựa chọn, >=2 cờ thế giới)",
            lv9_story_ok,
            f"{m['stories_primary']}/3 stories, {m['story_beats']}/10 beats, {m['story_choices']}/28 choices, {m['story_flags']}/2 flags",
        ),
        _gate(
            "lv9_swe_engine",
            "world_fate_impact",
            "Fate engine (>=2 player-steerable SWEs)",
            "Trục biến cố thế giới (>=2 SWE định hướng)",
            lv9_swe_ok,
            f"{m['swe_steerable']}/2 steerable SWEs (world_muts={m['swe_world_mutations']}, life_muts={m['swe_life_mutations']})",
        ),
        _gate(
            "lv9_cle_engine",
            "world_fate_impact",
            "CastLife engine (>=3 CastLife scenarios OR >=1 courtship arc)",
            "Trục đời sống nhân vật (>=3 kịch bản CastLife HOẶC >=1 tuyến cầu duyên)",
            lv9_cle_ok,
            f"{m['cle_scenarios']}/3 scenarios, {m['cle_courtships']}/1 courtships",
        ),
        _gate(
            "lv9_interactivity_pillars",
            "voice_interactivity",
            ">=2 interactivity pillars (bond, quests, hooks, custom talk, courtship, romance story, 3-phase portrait)",
            ">=2 trụ cột tương tác (nhân duyên, nhiệm vụ, móc nối, đối thoại riêng, cầu duyên, tuyến tình cảm, chân dung 3 giai đoạn)",
            lv9_pillars_ok,
            f"{pillars}/2 pillars ({pillar_list})",
        ),
        _gate(
            "lv9_reactive_chatter",
            "voice_interactivity",
            "Reactive world chatter (world_flag_lines >=5 OR world_flag_lines + regional_rumours >=5)",
            "Thoại & đồn đại thế sự (world_flag_lines >=5 HOẶC tổng WFL + đồn đại >=5)",
            lv9_chatter_ok,
            f"wfl={m['world_flag_lines_count']}, rumours={m['regional_rumours_count']} (sum={m['world_flag_lines_count'] + m['regional_rumours_count']}/5)",
        ),
    ]

    # --- Level 10: Complete Flagship (Option A — True Gold Standard) ---
    lv10_story_ok = (
        m["stories_primary"] >= 4
        and m["story_beats"] >= 15
        and m["story_choices"] >= 50
        and m["story_flags"] >= 4
    )
    lv10_swe_ok = m["swe_steerable"] >= 3
    lv10_voice_ok = has_greet and has_news and m["bond_lines_count"] >= 1
    lv10_pillars_ok = pillars >= 3
    lv10_wfl_ok = m["world_flag_lines_count"] >= 7
    lv10_death_ok = m["death_reactivity"] >= 1
    lv10_gates = [
        _gate(
            "lv10_sprawling_storyline",
            "storyline_depth",
            "Sprawling storyline (>=4 primary stories, >=15 beats, >=50 choices, >=4 story flags)",
            "Đại tuyến cốt truyện (>=4 truyện chính, >=15 nhịp, >=50 lựa chọn, >=4 cờ thế giới)",
            lv10_story_ok,
            f"{m['stories_primary']}/4 stories, {m['story_beats']}/15 beats, {m['story_choices']}/50 choices, {m['story_flags']}/4 flags",
        ),
        _gate(
            "lv10_swe_steerable",
            "world_fate_impact",
            "Flagship fate steerer (>=3 player-steerable SWEs)",
            "Định hướng thế cục hạt nhân (>=3 SWE định hướng)",
            lv10_swe_ok,
            f"{m['swe_steerable']}/3 steerable SWEs",
        ),
        _gate(
            "lv10_full_voice_intimacy",
            "voice_interactivity",
            "Full voice & intimacy (greet + news + >=1 bond_lines)",
            "Đủ giọng thoại & tình cảm (lời chào + tin thế sự + >=1 thoại nhân duyên)",
            lv10_voice_ok,
            f"greet={has_greet}, news={has_news}, bond_lines={m['bond_lines_count']}/1",
        ),
        _gate(
            "lv10_interactivity_pillars",
            "voice_interactivity",
            ">=3 interactivity pillars (bond, quests, hooks, custom talk, courtship, romance story, 3-phase portrait)",
            ">=3 trụ cột tương tác (nhân duyên, nhiệm vụ, móc nối, đối thoại riêng, cầu duyên, tuyến tình cảm, chân dung 3 giai đoạn)",
            lv10_pillars_ok,
            f"{pillars}/3 pillars ({pillar_list})",
        ),
        _gate(
            "lv10_world_flag_lines",
            "world_fate_impact",
            "Broad world-flag dialogue reactivity (>=7 world_flag_lines)",
            "Độ phủ thoại phản hồi thế sự rộng (>=7 world_flag_lines)",
            lv10_wfl_ok,
            f"{m['world_flag_lines_count']}/7 world_flag_lines",
        ),
        _gate(
            "lv10_death_reactivity",
            "mortality_aftermath",
            "Death / Aftermath Reactivity (death-reactive world_flag_lines OR post-death story/SWE branch)",
            "Phản ứng Sinh Tử / Hậu Sự (thoại thế sự hoặc nhánh cốt truyện/SWE hậu sự khi nhân vật tử vong)",
            lv10_death_ok,
            f"death_reactivity={m['death_reactivity']}/1 (death_wfl={m['death_wfl']}, story={m['death_story_branches']}, swe={m['death_swe_branches']})",
        ),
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
    achieved_level = 1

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
        next_entry = checklist[achieved_level]  # 0-indexed: achieved_level -> Level (achieved_level + 1)
        next_level_gaps = [g for g in next_entry["gates"] if not g["passed"]]
    else:
        next_level_gaps = []

    return achieved_level, checklist, next_level_gaps


def assign_content_level(m: dict[str, Any]) -> int:
    """Assign a deterministic, strict cumulative checklist Content Level (1..10) to one cast entry.

    Level 0 is reserved exclusively for unauthored procedural NPCs outside world_history.json.
    """
    level, _, _ = evaluate_content_checklist(m)
    return level


def compute_cast_content_metrics(repo_root: Path | str | None = None) -> dict[str, dict[str, Any]]:
    """Inspect all 13 authoring data sources and return per-character metrics and checklists.

    Each returned entry includes all individual authoring counts, world-weaving signals,
    mortality/aftermath reactivity counts, ``content_level`` (1..10), structured
    ``checklist`` (Levels 1..10), and ``next_level_gaps`` (unchecked gates blocking ``level + 1``).
    """
    root = Path(repo_root).resolve() if repo_root is not None else REPO_ROOT
    data_dir = root / "assets" / "data"

    # 9 core sources + 4 world-weaving sources
    wh = _load_json(data_dir / "world_history.json")
    dl = _load_json(data_dir / "npc_dialogue_lines.json")
    es = _load_json(data_dir / "events_stories.json")
    eh = _load_json(data_dir / "events_hooks.json")
    swe = _load_json(data_dir / "world_scripted_events.json")
    cle = _load_json(data_dir / "cast_life_events.json")
    qt = _load_json(data_dir / "quest_templates.json")
    et = _load_json(data_dir / "events_templates.json")
    inamed = _load_json(data_dir / "items_named.json")
    isets = _load_json(data_dir / "items_sets.json")
    wpl = _load_json(data_dir / "world_place_lore.json")
    wp = _load_json(data_dir / "world_provinces.json")

    people: list[dict[str, Any]] = wh.get("people") or []
    beasts: list[dict[str, Any]] = wh.get("beasts") or []
    people_by_id: dict[str, dict[str, Any]] = {p["key"]: p for p in people}
    beasts_by_id: dict[str, dict[str, Any]] = {b["key"]: b for b in beasts}
    all_keys: set[str] = set(people_by_id) | set(beasts_by_id)
    cast_builds: dict[str, dict[str, Any]] = wh.get("cast_builds") or {}

    heroine_ids = _compute_heroine_ids(root, people_by_id, es, cle)

    # --- 1. World History internal structures ---
    tie_counts: Counter[str] = Counter()
    for tie in wh.get("ties") or []:
        if not isinstance(tie, dict):
            continue
        for fld in ("a", "b"):
            k = tie.get(fld)
            if isinstance(k, str) and k in all_keys:
                tie_counts[k] += 1

    chronicle_counts: Counter[str] = Counter()
    for ev in wh.get("events") or []:
        if not isinstance(ev, dict):
            continue
        for k in ev.get("people") or []:
            if isinstance(k, str) and k in all_keys:
                chronicle_counts[k] += 1

    legendary_counts: Counter[str] = Counter()
    for item in wh.get("legendary_items") or []:
        if not isinstance(item, dict):
            continue
        holder = item.get("holder")
        if isinstance(holder, str) and holder in all_keys:
            legendary_counts[holder] += 1

    sect_leaders: set[str] = {
        s["leader"]
        for s in (wh.get("sects") or [])
        if isinstance(s, dict) and isinstance(s.get("leader"), str) and s["leader"] in all_keys
    }

    # --- 2. Portraits (1 base + multi-phase __p1 / __p2) ---
    portrait_counts: Counter[str] = Counter()
    portraits_dir = root / "assets" / "portraits" / "cast"
    if portraits_dir.is_dir():
        for pfile in portraits_dir.glob("*.webp"):
            stem = pfile.stem
            if stem in all_keys:
                portrait_counts[stem] += 1
            else:
                match = re.match(r"^(.+)__p(\d+)$", stem)
                if match and match.group(1) in all_keys:
                    portrait_counts[match.group(1)] += 1

    # --- 3. Dialogue: person_lines (verbs: greet, news) & bond_lines ---
    person_line_counts: Counter[str] = Counter()
    dialogue_verbs_by_key: dict[str, set[str]] = defaultdict(set)
    for k, val in (dl.get("person_lines") or {}).items():
        if k not in all_keys:
            continue
        person_line_counts[k] = _count_non_empty_strings(val)
        if isinstance(val, dict):
            for verb_name, verb_body in val.items():
                if _count_non_empty_strings(verb_body) > 0:
                    dialogue_verbs_by_key[k].add(str(verb_name))

    bond_line_counts: Counter[str] = Counter()
    for bl in dl.get("bond_lines") or []:
        if not isinstance(bl, dict):
            continue
        ck = bl.get("target_cast_key")
        if isinstance(ck, str) and ck in all_keys:
            bond_line_counts[ck] += 1

    # --- 4. Stories & Exact story.stages -> events linkage ---
    ev_by_id: dict[str, dict[str, Any]] = {
        str(ev["id"]): ev
        for ev in (es.get("events") or [])
        if isinstance(ev, dict) and ev.get("id")
    }

    stories_primary: Counter[str] = Counter()
    stories_secondary: Counter[str] = Counter()
    story_beats: Counter[str] = Counter()
    story_choices: Counter[str] = Counter()
    story_flags_sets: dict[str, set[str]] = defaultdict(set)
    romance_stories: Counter[str] = Counter()
    story_primary_keys: dict[str, set[str]] = defaultdict(set)
    flag_to_keys: dict[str, set[str]] = defaultdict(set)
    death_story_branches: Counter[str] = Counter()

    for story in es.get("stories") or []:
        if not isinstance(story, dict):
            continue
        sid = str(story.get("id") or "")
        scopes = story.get("scopes") or {}
        scope_to_key: dict[str, str] = {}
        prim: set[str] = set()
        if isinstance(scopes, dict):
            for scope_name, sdef in scopes.items():
                if isinstance(sdef, dict) and sdef.get("mode") == "cast_key":
                    ck = sdef.get("key")
                    if isinstance(ck, str) and ck in all_keys:
                        prim.add(ck)
                        scope_to_key[str(scope_name)] = ck
        sec = _extract_condition_cast_keys(story.get("start") or {}, all_keys) - prim

        linked_events: list[dict[str, Any]] = []
        for st in story.get("stages") or []:
            if not isinstance(st, dict):
                continue
            eid = st.get("event_id")
            if isinstance(eid, str) and eid in ev_by_id:
                linked_events.append(ev_by_id[eid])

        beats_cnt = len(linked_events)
        choices_cnt = sum(len(ev.get("choices") or []) for ev in linked_events)
        world_flags: set[str] = set()
        for ev in linked_events:
            world_flags |= _extract_set_world_flags(ev)

        is_romance = (
            sid.startswith(("story_dl_", "story_her_", "story_her2_", "story_seed2_"))
            or _has_dao_lu_tie_add(linked_events)
        )

        # Death-aftermath story branches: person_alive==False, requires_dead, or non-fail on_scope_death handler
        dead_keys_in_story = _extract_dead_condition_keys(story, all_keys)
        for ev in linked_events:
            dead_keys_in_story |= _extract_dead_condition_keys(ev, all_keys)
        on_scope_death = story.get("on_scope_death")
        if isinstance(on_scope_death, dict):
            for sname, handler in on_scope_death.items():
                h_str = str(handler or "").strip()
                if h_str and h_str not in ("fail", "abort", "cancel") and sname in scope_to_key:
                    dead_keys_in_story.add(scope_to_key[sname])
        for dk in dead_keys_in_story:
            death_story_branches[dk] += 1

        for k in prim:
            stories_primary[k] += 1
            story_beats[k] += beats_cnt
            story_choices[k] += choices_cnt
            story_flags_sets[k] |= world_flags
            if is_romance:
                romance_stories[k] += 1
            story_primary_keys[sid].add(k)
            for fl in world_flags:
                flag_to_keys[fl].add(k)
        for k in sec:
            stories_secondary[k] += 1

    # Direct NPC-spoken event count (diagnostic visibility alongside stage-linked story_beats)
    story_events_primary: Counter[str] = Counter()
    story_events_secondary: Counter[str] = Counter()
    for ev in es.get("events") or []:
        if not isinstance(ev, dict):
            continue
        npc = ev.get("npc") or {}
        nk = (
            npc.get("key")
            if isinstance(npc, dict) and isinstance(npc.get("key"), str) and npc["key"] in all_keys
            else None
        )
        if nk:
            story_events_primary[nk] += 1
        choice_keys = _extract_condition_cast_keys(ev.get("choices") or [], all_keys)
        if nk:
            choice_keys.discard(nk)
        for k in choice_keys:
            story_events_secondary[k] += 1

    # --- 5. Events Hooks ---
    hook_counts: Counter[str] = Counter()
    for tpl in eh.get("templates") or []:
        if not isinstance(tpl, dict):
            continue
        ks = _extract_condition_cast_keys(tpl.get("conditions") or {}, all_keys)
        npc = tpl.get("npc") or {}
        if isinstance(npc, dict) and isinstance(npc.get("key"), str) and npc["key"] in all_keys:
            ks.add(npc["key"])
        for k in ks:
            hook_counts[k] += 1

    # --- 6. World Scripted Events (steerable branches, world/life mutations, death branches) ---
    swe_primary: Counter[str] = Counter()
    swe_secondary: Counter[str] = Counter()
    swe_steerable: Counter[str] = Counter()
    swe_world_mutations: Counter[str] = Counter()
    swe_life_mutations: Counter[str] = Counter()
    death_swe_branches: Counter[str] = Counter()

    for ev in swe.get("events") or []:
        if not isinstance(ev, dict):
            continue
        ck = ev.get("cast_key")
        prim: set[str] = {ck} if isinstance(ck, str) and ck in all_keys else set()
        branches = [br for br in (ev.get("branches") or []) if isinstance(br, dict)]
        is_steerable = len(branches) >= 2 and any(
            bool(br.get("requires_flags") or br.get("forbidden_flags")) for br in branches
        )
        sec: set[str] = {
            k for k in (ev.get("requires_alive") or []) if isinstance(k, str) and k in all_keys
        }
        w_muts = 0
        l_muts = 0
        dead_in_swe = _extract_dead_condition_keys(ev, all_keys)

        for br in branches:
            chr_people = [
                k for k in ((br.get("chronicle") or {}).get("people") or [])
                if isinstance(k, str) and k in all_keys
            ]
            sec.update(chr_people)
            muts = br.get("mutations") or {}
            if isinstance(muts, dict):
                w_muts += sum(1 for mk in muts if mk in SWE_WORLD_MUTATION_KEYS)
                l_muts += sum(1 for mk in muts if mk in SWE_LIFE_MUTATION_KEYS)
                if isinstance(muts.get("person"), str) and muts["person"] in all_keys:
                    sec.add(muts["person"])
                for ta in muts.get("ties_add") or []:
                    if isinstance(ta, dict):
                        for fld in ("a", "b"):
                            if isinstance(ta.get(fld), str) and ta[fld] in all_keys:
                                sec.add(ta[fld])
                for td in muts.get("technique_dissemination") or []:
                    if isinstance(td, dict) and isinstance(td.get("inventor"), str) and td["inventor"] in all_keys:
                        sec.add(td["inventor"])
                for rm in muts.get("royal_marriage") or []:
                    if isinstance(rm, dict):
                        for fld in ("spouse_a", "spouse_b"):
                            if isinstance(rm.get(fld), str) and rm[fld] in all_keys:
                                sec.add(rm[fld])
            targets = prim if prim else set(chr_people)
            for fl in _extract_set_world_flags(br):
                for k in targets:
                    flag_to_keys[fl].add(k)
            # Check death-reactive branch flags targeting prim
            for rfl in br.get("requires_flags") or []:
                if DEATH_FLAG_RE.search(str(rfl)):
                    for k in targets:
                        dead_in_swe.add(k)

        for dk in dead_in_swe:
            death_swe_branches[dk] += 1

        sec -= prim
        for k in prim:
            swe_primary[k] += 1
            if is_steerable:
                swe_steerable[k] += 1
            swe_world_mutations[k] += w_muts
            swe_life_mutations[k] += l_muts
        for k in sec:
            swe_secondary[k] += 1

    # --- 7. Cast Life Events ---
    cle_featured: set[str] = {
        k for k in (cle.get("featured_cast") or []) if isinstance(k, str) and k in all_keys
    }
    cle_scenarios: Counter[str] = Counter()
    for sc in cle.get("scenarios") or []:
        if not isinstance(sc, dict):
            continue
        sc_keys: set[str] = set()
        for actor in sc.get("actors") or []:
            if isinstance(actor, dict):
                for k in actor.get("cast_keys") or []:
                    if isinstance(k, str) and k in all_keys:
                        sc_keys.add(k)
        for k in sc_keys:
            cle_scenarios[k] += 1
        for fl in _extract_set_world_flags(sc):
            for k in sc_keys:
                flag_to_keys[fl].add(k)

    cle_courtships: Counter[str] = Counter()
    for ca in cle.get("courtship_arcs") or []:
        if not isinstance(ca, dict):
            continue
        for fld in ("actor_a", "actor_b"):
            k = ca.get(fld)
            if isinstance(k, str) and k in all_keys:
                cle_courtships[k] += 1

    # --- 8. Reactive Dialogue: world_flag_lines, death_wfl & regional_rumours ---
    wfl_counts: Counter[str] = Counter()
    death_wfl_counts: Counter[str] = Counter()
    for wfl in dl.get("world_flag_lines") or []:
        if not isinstance(wfl, dict):
            continue
        ks = {
            k for k in (wfl.get("exclude_cast_keys") or []) if isinstance(k, str) and k in all_keys
        }
        req_flags = [str(fl) for fl in (wfl.get("requires_flags") or [])]
        if not ks:
            for fl in req_flags:
                ks |= flag_to_keys.get(fl, set())
        for k in ks:
            wfl_counts[k] += 1

        # Death-reactive world_flag_lines detection
        dead_wfl_keys = _extract_dead_condition_keys(wfl, all_keys)
        is_death_flagged = any(DEATH_FLAG_RE.search(fl) for fl in req_flags)
        if is_death_flagged:
            if ks:
                dead_wfl_keys |= ks
            else:
                for fl in req_flags:
                    for ck in all_keys:
                        if ck in fl:
                            dead_wfl_keys.add(ck)
        for dk in dead_wfl_keys:
            death_wfl_counts[dk] += 1

    rr_counts: Counter[str] = Counter()
    for rum in dl.get("regional_rumours") or []:
        if not isinstance(rum, dict):
            continue
        sid = str(rum.get("story_id") or "")
        ks = set(story_primary_keys.get(sid, ()))
        for fl in rum.get("requires_flags") or []:
            ks |= flag_to_keys.get(str(fl), set())
        for k in ks:
            rr_counts[k] += 1

    # --- 9. Quest Templates & Event Templates ---
    quest_counts: Counter[str] = Counter()
    for tpl in qt.get("templates") or []:
        if not isinstance(tpl, dict):
            continue
        ks: set[str] = set()
        for sdef in (tpl.get("slots") or {}).values():
            if isinstance(sdef, dict) and sdef.get("bind") == "cast_key":
                ck = sdef.get("key")
                if isinstance(ck, str) and ck in all_keys:
                    ks.add(ck)
        for k in ks:
            quest_counts[k] += 1

    event_template_counts: Counter[str] = Counter()
    for tpl in et.get("templates") or []:
        if not isinstance(tpl, dict):
            continue
        for k in tpl.get("cast_keys") or []:
            if isinstance(k, str) and k in all_keys:
                event_template_counts[k] += 1

    # --- 10-13. World-Weaving Signals: items_named, items_sets, world_place_lore, world_provinces ---
    items_named_held: Counter[str] = Counter()
    for item in inamed.get("named") or []:
        if not isinstance(item, dict):
            continue
        holder = item.get("holder")
        if isinstance(holder, str) and holder in all_keys:
            items_named_held[holder] += 1

    blocked_place_sect_names = _build_place_and_sect_collision_names(wh, wpl, wp)
    name_to_key: dict[str, str] = {}
    for p in people:
        nm = str(p.get("name") or "").strip()
        if nm and nm not in blocked_place_sect_names:
            name_to_key[nm] = p["key"]
    for b in beasts:
        nm = str(b.get("name_hv") or "").strip()
        if nm and nm not in blocked_place_sect_names:
            name_to_key[nm] = b["key"]

    names_sorted = sorted(name_to_key.keys(), key=len, reverse=True)
    name_pattern = (
        re.compile(r"(?<!\w)(" + "|".join(re.escape(nm) for nm in names_sorted) + r")(?!\w)")
        if names_sorted
        else None
    )

    def _scan_names(text: str) -> set[str]:
        if not text or name_pattern is None:
            return set()
        return {name_to_key[m.group(1)] for m in name_pattern.finditer(text)}

    items_sets_mentions: Counter[str] = Counter()
    for st in isets.get("sets") or []:
        if not isinstance(st, dict):
            continue
        txt = " ".join(str(st.get(fld) or "") for fld in ("name", "story"))
        for k in _scan_names(txt):
            items_sets_mentions[k] += 1

    place_lore_mentions: Counter[str] = Counter()
    for pinfo in (wpl.get("places") or {}).values():
        if not isinstance(pinfo, dict):
            continue
        txt = " ".join(str(pinfo.get(fld) or "") for fld in ("lore", "history", "look"))
        for k in _scan_names(txt):
            place_lore_mentions[k] += 1

    province_lore_mentions: Counter[str] = Counter()
    for prov in wp.get("provinces") or []:
        if not isinstance(prov, dict):
            continue
        parts = [str(prov.get("lore") or "")]
        for pl in prov.get("places") or []:
            if isinstance(pl, dict):
                parts.append(str(pl.get("lore") or ""))
                parts.append(str(pl.get("look") or ""))
        for k in _scan_names(" ".join(parts)):
            province_lore_mentions[k] += 1

    # --- Assemble per-character metrics in deterministic world_history order ---
    ordered_keys = [p["key"] for p in people] + [b["key"] for b in beasts]
    result: dict[str, dict[str, Any]] = {}

    for k in ordered_keys:
        if k in people_by_id:
            p = people_by_id[k]
            alive = bool(p.get("alive", True))
            kind = "living" if alive else "dead"
            cb = cast_builds.get(k) or {}
            named_gear = sum(
                1 for g in (cb.get("gear") or []) if isinstance(g, dict) and g.get("named")
            )
            m: dict[str, Any] = {
                "key": k,
                "name": str(p.get("name") or k),
                "kind": kind,
                "alive": alive,
                "tier": str(p.get("tier") or ""),
                "realm": str(p.get("realm") if alive else p.get("peak_realm") or ""),
                "is_heroine": k in heroine_ids,
                "has_name": bool(str(p.get("name") or "").strip()),
                "has_gloss": bool(str(p.get("gloss") or "").strip()),
                "has_role": bool(str(p.get("role") or "").strip()),
                "has_species": False,
                "has_owner": False,
                "has_appearance": bool(str(p.get("appearance") or "").strip()),
                "has_wants": bool(str(p.get("wants") or "").strip()),
                "has_secret": bool(str(p.get("secret") or "").strip()),
                "has_backstory": bool(str(p.get("backstory") or "").strip()),
                "has_bond": False,
                "has_combat": False,
                "has_record": bool(p.get("record")),
                "has_abode_slot": bool(p.get("abode_slot")),
                "owned_beasts_count": len(p.get("beasts") or []),
                "tie_count": tie_counts[k],
                "chronicle_events": chronicle_counts[k],
                "place_lore_mentions": place_lore_mentions[k],
                "province_lore_mentions": province_lore_mentions[k],
                "legendary_items_held": legendary_counts[k],
                "items_named_held": items_named_held[k],
                "items_sets_mentions": items_sets_mentions[k],
                "sect_leader": k in sect_leaders,
                "has_build": k in cast_builds,
                "has_canonical_dao": bool(cb.get("canonical_dao")),
                "has_scripted_dao": bool(cb.get("scripted_dao")),
                "named_gear_count": named_gear,
                "has_build_note": bool(str(cb.get("note") or "").strip()),
                "portrait_count": portrait_counts[k],
                "person_lines_count": person_line_counts[k],
                "dialogue_verbs": sorted(dialogue_verbs_by_key[k]),
                "has_greet": "greet" in dialogue_verbs_by_key[k],
                "has_news": "news" in dialogue_verbs_by_key[k],
                "bond_lines_count": bond_line_counts[k],
                "world_flag_lines_count": wfl_counts[k],
                "regional_rumours_count": rr_counts[k],
                "stories_primary": stories_primary[k],
                "stories_secondary": stories_secondary[k],
                "story_beats": story_beats[k],
                "story_choices": story_choices[k],
                "story_flags": len(story_flags_sets[k]),
                "romance_stories": romance_stories[k],
                "story_events_primary": story_events_primary[k],
                "story_events_secondary": story_events_secondary[k],
                "hooks_count": hook_counts[k],
                "swe_primary": swe_primary[k],
                "swe_secondary": swe_secondary[k],
                "swe_steerable": swe_steerable[k],
                "swe_world_mutations": swe_world_mutations[k],
                "swe_life_mutations": swe_life_mutations[k],
                "cle_featured": k in cle_featured,
                "cle_scenarios": cle_scenarios[k],
                "cle_courtships": cle_courtships[k],
                "quests_count": quest_counts[k],
                "event_templates_count": event_template_counts[k],
                "death_wfl": death_wfl_counts[k],
                "death_story_branches": death_story_branches[k],
                "death_swe_branches": death_swe_branches[k],
            }
        else:
            b = beasts_by_id[k]
            m = {
                "key": k,
                "name": str(b.get("name_hv") or k),
                "kind": "beast",
                "alive": bool(b.get("alive", True)),
                "tier": "beast",
                "realm": str(b.get("realm") or ""),
                "is_heroine": False,
                "has_name": bool(str(b.get("name_hv") or "").strip()),
                "has_gloss": bool(str(b.get("gloss") or "").strip()),
                "has_role": False,
                "has_species": bool(str(b.get("species") or "").strip()),
                "has_owner": bool(str(b.get("owner_id") or "").strip()),
                "has_appearance": bool(str(b.get("appearance") or "").strip()),
                "has_wants": False,
                "has_secret": False,
                "has_backstory": bool(str(b.get("backstory") or "").strip()),
                "has_bond": bool(b.get("bond")),
                "has_combat": bool(b.get("combat")),
                "has_record": False,
                "has_abode_slot": False,
                "owned_beasts_count": 0,
                "tie_count": tie_counts[k],
                "chronicle_events": chronicle_counts[k],
                "place_lore_mentions": place_lore_mentions[k],
                "province_lore_mentions": province_lore_mentions[k],
                "legendary_items_held": legendary_counts[k],
                "items_named_held": items_named_held[k],
                "items_sets_mentions": items_sets_mentions[k],
                "sect_leader": False,
                "has_build": False,
                "has_canonical_dao": False,
                "has_scripted_dao": False,
                "named_gear_count": 0,
                "has_build_note": False,
                "portrait_count": portrait_counts[k],
                "person_lines_count": person_line_counts[k],
                "dialogue_verbs": sorted(dialogue_verbs_by_key[k]),
                "has_greet": "greet" in dialogue_verbs_by_key[k],
                "has_news": "news" in dialogue_verbs_by_key[k],
                "bond_lines_count": bond_line_counts[k],
                "world_flag_lines_count": wfl_counts[k],
                "regional_rumours_count": rr_counts[k],
                "stories_primary": stories_primary[k],
                "stories_secondary": stories_secondary[k],
                "story_beats": story_beats[k],
                "story_choices": story_choices[k],
                "story_flags": len(story_flags_sets[k]),
                "romance_stories": romance_stories[k],
                "story_events_primary": story_events_primary[k],
                "story_events_secondary": story_events_secondary[k],
                "hooks_count": hook_counts[k],
                "swe_primary": swe_primary[k],
                "swe_secondary": swe_secondary[k],
                "swe_steerable": swe_steerable[k],
                "swe_world_mutations": swe_world_mutations[k],
                "swe_life_mutations": swe_life_mutations[k],
                "cle_featured": k in cle_featured,
                "cle_scenarios": cle_scenarios[k],
                "cle_courtships": cle_courtships[k],
                "quests_count": quest_counts[k],
                "event_templates_count": event_template_counts[k],
                "death_wfl": death_wfl_counts[k],
                "death_story_branches": death_story_branches[k],
                "death_swe_branches": death_swe_branches[k],
            }

        # Derived transparent integer aggregates (zero opaque floats)
        m["lore_entries"] = (
            m["chronicle_events"] + m["place_lore_mentions"] + m["province_lore_mentions"]
        )
        m["signature_items"] = (
            m["items_named_held"]
            + m["named_gear_count"]
            + m["legendary_items_held"]
            + m["items_sets_mentions"]
        )
        m["death_reactivity"] = (
            m["death_wfl"] + m["death_story_branches"] + m["death_swe_branches"]
        )

        pillar_names: list[str] = []
        if m["bond_lines_count"] >= 1:
            pillar_names.append("bond_lines")
        if m["quests_count"] >= 1:
            pillar_names.append("quests")
        if m["hooks_count"] >= 1:
            pillar_names.append("hooks")
        if m["event_templates_count"] >= 1:
            pillar_names.append("event_templates")
        if m["cle_courtships"] >= 1:
            pillar_names.append("courtship")
        if m["romance_stories"] >= 1:
            pillar_names.append("romance_story")
        if m["portrait_count"] >= 3:
            pillar_names.append("portrait_3phase")
        m["interactivity_pillar_names"] = pillar_names
        m["interactivity_pillars"] = len(pillar_names)

        sys_story = 1 if m["stories_primary"] >= 1 else 0
        sys_swe = 1 if m["swe_steerable"] >= 1 else 0
        sys_cle = 1 if (m["cle_scenarios"] >= 1 or m["cle_courtships"] >= 1) else 0
        sys_react = 1 if (m["bond_lines_count"] >= 1 or m["world_flag_lines_count"] >= 2) else 0
        sys_extra = 1 if (
            m["hooks_count"] >= 1 or m["quests_count"] >= 1 or m["event_templates_count"] >= 1
        ) else 0
        m["core_systems"] = sys_story + sys_swe + sys_cle
        m["active_systems"] = sys_story + sys_swe + sys_cle + sys_react + sys_extra

        level, checklist, next_level_gaps = evaluate_content_checklist(m)
        m["content_level"] = level
        m["checklist"] = checklist
        m["next_level_gaps"] = next_level_gaps
        result[k] = m

    return result


def write_content_levels(repo_root: Path, metrics: dict[str, dict[str, Any]]) -> tuple[int, int]:
    """Write computed ``content_level`` into every person and beast in world_history.json.

    Preserves existing key ordering and exact 1-space JSON formatting (UTF-8, LF, trailing newline).
    Returns ``(updated_count, total_entries)``.
    """
    wh_path = repo_root / WORLD_HISTORY_REL
    wh = _load_json(wh_path)

    updated = 0
    total = 0
    for section in ("people", "beasts"):
        for entry in wh.get(section) or []:
            k = entry["key"]
            target_lv = metrics[k]["content_level"]
            total += 1
            if entry.get("content_level") != target_lv or type(entry.get("content_level")) is not int:
                entry["content_level"] = target_lv
                updated += 1

    rendered = json.dumps(wh, ensure_ascii=False, indent=1) + "\n"
    wh_path.write_text(rendered, encoding="utf-8", newline="\n")
    return updated, total


def check_content_levels(repo_root: Path, metrics: dict[str, dict[str, Any]]) -> list[str]:
    """Verify every person and beast in world_history.json has exact computed content_level."""
    wh = _load_json(repo_root / WORLD_HISTORY_REL)
    errors: list[str] = []
    seen: set[str] = set()

    for section in ("people", "beasts"):
        for entry in wh.get(section) or []:
            k = entry["key"]
            seen.add(k)
            expected = metrics[k]["content_level"]
            actual = entry.get("content_level")
            if type(actual) is not int or actual != expected:
                errors.append(
                    f"{section}.{k}: expected content_level={expected}, found {actual!r}"
                )
            elif not (1 <= actual <= 10):
                errors.append(
                    f"{section}.{k}: content_level={actual} out of authored range 1..10"
                )

    missing = set(metrics) - seen
    for k in sorted(missing):
        errors.append(f"metrics.{k}: missing from world_history.json")
    return errors


def _sort_key_richness(m: dict[str, Any]) -> tuple[Any, ...]:
    """Deterministic richness sort using inspectable checklist progress & concrete counts."""
    return (
        -m["content_level"],
        len(m["next_level_gaps"]),
        -m["story_beats"],
        -m["story_choices"],
        -m["swe_steerable"],
        -m["world_flag_lines_count"],
        -m["interactivity_pillars"],
        -m["lore_entries"],
        -m["tie_count"],
        m["key"],
    )


def _fmt_row(m: dict[str, Any]) -> str:
    gaps = ",".join(g["id"] for g in m["next_level_gaps"]) if m["next_level_gaps"] else "-"
    return (
        f"  Lv{m['content_level']:2d} gaps={len(m['next_level_gaps'])} "
        f"| {m['key']:22s} {m['kind'][0].upper()} "
        f"T={m['tier'][:2]:2s} {m['realm']:10s} H={'Y' if m['is_heroine'] else '.'} "
        f"P={m['portrait_count']} st={m['stories_primary']}/{m['story_beats']:2d}b/{m['story_choices']:3d}c/{m['story_flags']:2d}f "
        f"swe={m['swe_steerable']} cle={m['cle_scenarios']}/{m['cle_courtships']} "
        f"bl={m['bond_lines_count']} wfl={m['world_flag_lines_count']:2d} rr={m['regional_rumours_count']} "
        f"pil={m['interactivity_pillars']} lore={m['lore_entries']:2d} tie={m['tie_count']:2d} "
        f"dr={m['death_reactivity']} | next={gaps}"
    )


def print_report(metrics: dict[str, dict[str, Any]]) -> None:
    """Print full 0-10 distribution tables, Level 9-10 roster, samples, and boundary audits."""
    print("=== STANDARDIZED CHARACTER CONTENT LEVEL DISTRIBUTION (0-10) ===")
    print(
        f"{'Lv':>3s}  {'Name (EN)':26s} {'Living':>7s} {'Dead':>6s} {'Beast':>6s} {'Total':>6s}"
        f" | {'T-A':>5s} {'T-B':>5s} {'T-C':>5s} {'Other':>5s}"
    )
    print("-" * 86)
    r0 = CONTENT_LEVEL_BY_NUM[0]
    print(
        f"{0:3d}  {r0['name_en']:26s} {PROCEDURAL_WORLD_START_COUNT:7d} {0:6d} {0:6d} "
        f"{PROCEDURAL_WORLD_START_COUNT:6d} | {'-':>5s} {'-':>5s} {'-':>5s} {'-':>5s}"
    )

    tot_l = tot_d = tot_b = tot_a = tot_ta = tot_tb = tot_tc = tot_to = 0
    for lv in range(1, 11):
        ms = [m for m in metrics.values() if m["content_level"] == lv]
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
        tot_a += len(ms)
        tot_ta += ta
        tot_tb += tb
        tot_tc += tc
        tot_to += to
        name_en = CONTENT_LEVEL_BY_NUM[lv]["name_en"]
        print(
            f"{lv:3d}  {name_en:26s} {l_cnt:7d} {d_cnt:6d} {b_cnt:6d} {len(ms):6d}"
            f" | {ta:5d} {tb:5d} {tc:5d} {to:5d}"
        )
    print("-" * 86)
    print(
        f"{'1-10':>4s} {'Authored Total':25s} {tot_l:7d} {tot_d:6d} {tot_b:6d} {tot_a:6d}"
        f" | {tot_ta:5d} {tot_tb:5d} {tot_tc:5d} {tot_to:5d}"
    )

    # All Level 10 entries
    lv10 = sorted((m for m in metrics.values() if m["content_level"] == 10), key=_sort_key_richness)
    print(f"\n=== ALL LEVEL 10 — COMPLETE FLAGSHIP ({len(lv10)}) ===")
    if not lv10:
        print("  (0 characters — Option A True Gold Standard: Death / Aftermath Reactivity required)")
    for m in lv10:
        print(_fmt_row(m))

    # All Level 9 entries
    lv9 = sorted((m for m in metrics.values() if m["content_level"] == 9), key=_sort_key_richness)
    print(f"\n=== ALL LEVEL 9 — PILLAR CHARACTER ({len(lv9)}) ===")
    for m in lv9:
        print(_fmt_row(m))

    # Top Level 8 entries
    lv8 = sorted((m for m in metrics.values() if m["content_level"] == 8), key=_sort_key_richness)
    print(f"\n=== TOP LEVEL 8 — MULTI-ARC & CONSEQUENTIAL ({len(lv8)} total, showing top 15) ===")
    for m in lv8[:15]:
        print(_fmt_row(m))

    # Audit 1: All Heroines
    heroines = sorted((m for m in metrics.values() if m["is_heroine"]), key=_sort_key_richness)
    print(f"\n=== AUDIT: ALL HEROINES ({len(heroines)}) ===")
    for m in heroines:
        print(_fmt_row(m))

    # Audit 2: All Hoa Than & Living Nguyen Anh
    top_realms = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["realm"] in ("hoa_than", "nguyen_anh")),
        key=lambda m: (0 if m["realm"] == "hoa_than" else 1, *_sort_key_richness(m)),
    )
    print(f"\n=== AUDIT: ALL HOA THAN & LIVING NGUYEN ANH ({len(top_realms)}) ===")
    for m in top_realms:
        print(_fmt_row(m))

    # Audit 3: Historical / Dead Figures
    dead_ms = sorted((m for m in metrics.values() if m["kind"] == "dead"), key=_sort_key_richness)
    dead_dist = Counter(m["content_level"] for m in dead_ms)
    print(f"\n=== AUDIT: HISTORICAL / DEAD FIGURES ({len(dead_ms)}) — {dict(sorted(dead_dist.items()))} ===")
    for m in dead_ms[:10]:
        print(_fmt_row(m))

    # Audit 4: Spirit Beasts
    beasts_ms = sorted((m for m in metrics.values() if m["kind"] == "beast"), key=_sort_key_richness)
    beast_dist = Counter(m["content_level"] for m in beasts_ms)
    print(f"\n=== AUDIT: SPIRIT BEASTS ({len(beasts_ms)}) — {dict(sorted(beast_dist.items()))} ===")
    for m in beasts_ms[:5]:
        print(_fmt_row(m))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Assign, verify, and report standardized per-character Content Levels (0-10)."
    )
    parser.add_argument(
        "--write",
        action="store_true",
        help="Write computed content_level (1..10) into assets/data/world_history.json.",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Verify assets/data/world_history.json matches computed content_level values.",
    )
    parser.add_argument(
        "--report",
        action="store_true",
        help="Print full 0-10 distribution tables, top cast checklist status, and boundary audits.",
    )
    args = parser.parse_args(argv)

    if not (args.write or args.check or args.report):
        args.report = True

    metrics = compute_cast_content_metrics(REPO_ROOT)

    if args.write:
        updated, total = write_content_levels(REPO_ROOT, metrics)
        print(f"WRITE OK: updated {updated}/{total} entries in {WORLD_HISTORY_REL.as_posix()}")

    if args.report:
        print_report(metrics)

    if args.check:
        errors = check_content_levels(REPO_ROOT, metrics)
        if errors:
            print(
                f"CHECK FAIL: {len(errors)} content_level drift(s) in {WORLD_HISTORY_REL.as_posix()}:",
                file=sys.stderr,
            )
            for err in errors[:30]:
                print(f"  - {err}", file=sys.stderr)
            if len(errors) > 30:
                print(f"  ... and {len(errors) - 30} more", file=sys.stderr)
            return 1
        print(
            f"CHECK PASS: all {len(metrics)} entries in {WORLD_HISTORY_REL.as_posix()} "
            "match computed content_level (1..10)."
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
