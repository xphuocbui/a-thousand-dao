#!/usr/bin/env python3
"""Deterministic Post-Sprint-1 4-Bucket Build-Enabler Funnel & 5-Batch Triage Pack.

Reads all 10,200 advisor pitches from:
  - ``design/builds/cast-reviews/v2/compiled_reviews.json`` (502 reviewed builds)

Computes live Post-Sprint-1 lint/score reality directly via:
  - ``tools/design/world/assign_build_levels.py`` (``compute_cast_build_metrics``)
  - ``tools/design/world/lint_compiled_builds.py`` (``load_game_data``, ``LINT-B01..B25``)

Classifies ALL 10,200 pitches into 4 mutually exclusive buckets:
  1. Bucket 1 — Solved by Sprint 1 (Archived)
  2. Bucket 2 — True P0/P1 Build Unbrickers (Still Broken Post-Sprint-1)
  3. Bucket 3 — Multi-Build Archetype Unlockers (>=3 builds or Flagship mechanics)
  4. Bucket 4 — One-Off Flavor Icebox (single-build flavor / story keepsakes)

Deduplicates Buckets 2 + 3 into 5 clean raw Triage Batches (A–E) for the
4-chair /swarm stress-test, and writes:
  - ``design/builds/cast-reviews/v2/triage_candidates.json``
  - ``design/builds/cast-reviews/v2/POST-SPRINT1-TRIAGE-FUNNEL.md``

CLI flags:
  --write   Generate and write both JSON and Markdown artifacts.
  --check   Verify on-disk artifacts match deterministic output byte-for-byte (exit 0 on match).
  --audit   Print diagnostic sample pitches from each bucket and batch summary to stdout.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

# Ensure sibling imports work under `python -I`
_THIS_DIR = Path(__file__).resolve().parent
if str(_THIS_DIR) not in sys.path:
    sys.path.insert(0, str(_THIS_DIR))

import assign_build_levels as abl  # noqa: E402
import lint_compiled_builds as lcb  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[3]
COMPILED_REVIEWS_REL = Path("design/builds/cast-reviews/v2/compiled_reviews.json")
CANDIDATES_JSON_REL = Path("design/builds/cast-reviews/v2/triage_candidates.json")
FUNNEL_MD_REL = Path("design/builds/cast-reviews/v2/POST-SPRINT1-TRIAGE-FUNNEL.md")

# ---------------------------------------------------------------------------
# Canonical Cast Anchor Sets (grounded in CURATED-WISHLIST-ARCHITECTURE & live data)
# ---------------------------------------------------------------------------
HEROINE_WAVE_1_IDS: tuple[str, ...] = (
    "mac_van_thu",
    "lang_hong_tieu",
    "tieu_lac_anh",
    "ve_tinh_han",
    "yen_thinh_dang",
    "tham_tich_vu",
    "ngu_tich_nguyet",
    "to_cam_loan",
)

HEROINE_WAVE_2_IDS: tuple[str, ...] = (
    "tham_chieu_anh",
    "lam_thuy_uyen",
    "ly_hong_sa",
    "hua_thanh_dao",
    "ninh_da_dang",
    "trieu_xich_ha",
    "do_thanh_tieu",
    "tan_tuyet_cam",
    "bach_ngung_lo",
    "lieu_binh_lan",
    "kim_ngoc_khe",
    "vuong_kim_tri",
    "ha_trieu_dao",
    "hua_thai_diep",
)

MISSING_BEAST_ANCHOR_IDS: tuple[str, ...] = (
    "giai_van_tieu",
    "khau_thanh_thao",
    "luc_truy_van",
    "ly_hong_sa",
    "lam_thuy_uyen",
    "so_cuu_tieu",
    "tong_thuy_vu",
    "sam_man_dang",
    "muc_tiem_uyen",
    "diep_suong_ngai",
    "tong_phi_thu",
)

# ---------------------------------------------------------------------------
# Bucket 1: Solved by Sprint 1 (commit 98ad1c22c — Tier-0 0.1..0.6 + Q)
# High-precision rules matching pitches whose request Sprint 1 already shipped.
# ---------------------------------------------------------------------------
SPRINT1_RULES: tuple[dict[str, Any], ...] = (
    {
        "id": "S1-0.1-bow-scope",
        "slice": "0.1",
        "label": "Bow notables re-scoped [kim]->[bow,physical], true cung/thuong/con bases, [fan] on ash-feather-gale, tag aliases & conversion propagation",
        "categories": ("new_effects_or_systems", "new_items_or_sets"),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"(re-?scop\w*.*\[?kim\]?.*bow|\[?kim\]?\s*(?:to|->|→)\s*\[?bow|"
            r"(?:taut string|drawn bow|wolf-tooth arrow).*(?:kim|bow|phys|re-?scop|tag|fix)|"
            r"\b(?:true|new|dedicated)\s+(?:bow|spear|lance|staff)\s+(?:weapon\s+)?base\b|"
            r"\bbase:(?:cung|thuong|con|mao)\b|ship[- ]anchor\s+(?:homograph|spear|lance|mão)|"
            r"\bmao\b.*(?:homograph|spear|lance|cavalry|steppe|replace)|"
            r"\[?fan\]?\s+tag\s+(?:on|to|for)\s+`?ash-feather-gale`?|"
            r"ash-feather-gale.*(?:missing\s+\[?fan\]?|add\s+\[?fan\]?|inherit.*fan)|"
            r"\[?saber\]?\s*(?:<->|↔|/|and)\s*\[?sword\]?\s*(?:alias|equival|merge)|"
            r"\[?heavy\]?\s*(?:<->|↔|/|and)\s*\[?slow\]?\s*(?:alias|equival|merge)|"
            r"(?:conversion|converted)\s+(?:element\s+)?tag\s+propagat|"
            r"(?:weapon|base)\s+(?:element|family)\s+(?:tag\s+)?inherit\w*|"
            r"elemental\s+base[- ]weapon\s+tagging)",
            re.I,
        ),
    },
    {
        "id": "S1-0.2-counter-safe-rolled",
        "slice": "0.2",
        "label": "Counter-safe rolled base weapons & 0-c_art cloud-in-the-pool echo fallback",
        "categories": ("new_effects_or_systems",),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"(is_common_rolled|"
            r"(?:exempt|ignore|prevent|stop|not\s+break|not\s+reset)\w*.*(?:rolled|basic|common|vanilla)\s+(?:weapon|poke|art|fan-gust|flying-sword-strike|string-cut)|"
            r"(?:fan-gust|flying-sword-strike|string-cut).*(?:not\s+break|not\s+reset|exempt|counterweight|dipper|serve a term|bar the gate|count\s+as\s+a\s+`?metal`?)|"
            r"cloud-in-the-pool.*(?:0[- ]c_art|c_art\s*=\s*0|fallback|zero[- ]damage|echo-target)|"
            r"(?:0[- ]c_art|c_art\s*=\s*0).*cloud-in-the-pool)",
            re.I,
        ),
    },
    {
        "id": "S1-0.3-dual-bar-self-debuff-rest",
        "slice": "0.3",
        "label": "Add a Voice Dual-Bar min(HP%, Soul%) parity, self-debuff resist bypass, Held Rest base charge",
        "categories": ("new_effects_or_systems",),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"(add[- ]a[- ]voice.*(?:soul|hp%|parity|dual[- ]bar|min\()|"
            r"min\(\s*(?:foe_)?hp.*soul|hp[- ]vs[- ]soul.*(?:parity|catch-?22|threshold)|"
            r"(?:self[- ]debuff|self[- ]affliction|self[- ]burn|into[- ]the[- ]vent|self[- ]poison).*(?:bypass|ignore|never\s+resist|status_resist|cool ash)|"
            r"cool ash.*(?:self[- ]burn|into[- ]the[- ]vent|bypass|never\s+resist)|"
            r"held[- ]rest.*(?:charge|bank|not\s+pure\s+silence|fix))",
            re.I,
        ),
    },
    {
        "id": "S1-0.4-ai-guards",
        "slice": "0.4",
        "label": "AI stance-exit threshold guards, empower charge-hold, stele cap & coin-shot guard",
        "categories": ("new_effects_or_systems",),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"((?:\bai\b|stance[- ]exit|toggle[- ]finale).*(?:threshold|hold|deep lake|marching dirge|run with the herd)|"
            r"(?:deep lake|marching dirge|run with the herd).*(?:\bai\b|exit\s+threshold|hold\s+until|stack\s+threshold)|"
            r"plant[- ]the[- ]stele.*(?:cap|oom|1\.5\^|mana\s+spiral|guard)|"
            r"coin[- ]shot.*(?:poach|steal|consum|empower|guard|assay|third price|block|1\.0s)|"
            r"(?:empower|next[- ]hit).*(?:charge[- ]hold|poach|coin[- ]shot|1\.0s\s+weapon))",
            re.I,
        ),
    },
    {
        "id": "S1-0.5-balance-guardrails",
        "slice": "0.5",
        "label": "Verdant Cycle cap, Ageless Pine stack-gate, Pine Wave 1.5s ICD, multi-beast diminishing power_share",
        "categories": ("new_effects_or_systems",),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"(verdant cycle.*(?:cap|nerf|guardrail|balance|cantrip|sprout|trúc cơ|tuning)|"
            r"ageless pine.*(?:stack[- ]gat|require.*wood\s+buff|stat[- ]stick|guardrail|nerf|power[- ]budget)|"
            r"(?:pine wave|answering wave).*(?:icd|1\.5s|cooldown|cap|heal[- ]proc)|"
            r"(?:multi[- ]beast|multi[- ]companion|power_share).*(?:diminish|cap|guardrail|linear))",
            re.I,
        ),
    },
    {
        "id": "S1-0.6-pill-belt-adapted-copy",
        "slice": "0.6",
        "label": "NPC Combat Pill Belt (pill-smoke / Alchemist's Heart) & adapted_copy lineage root bypass",
        "categories": ("new_effects_or_systems", "new_items_or_sets"),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"((?:npc|combat|default|auto[- ]equipped)\s+pill\s+(?:belt|slot)|auto[- ]drink.*pill|pre[- ]loaded\s+combat\s+pill|"
            r"pill[- ]smoke.*(?:belt|virtual\s+charge|npc|auto[- ]equipped|default\s+combat\s+pill)|"
            r"alchemist'?s\s+heart.*(?:belt|auto[- ]equipped|pre[- ]equips|default\s+combat\s+pill)|"
            r"\badapted_copy\b|congphap\.usable.*(?:bypass|lineage|root|adapted)|"
            r"lineage[- ]?adapted.*(?:copy|bypass|root))",
            re.I,
        ),
    },
    {
        "id": "S1-Q-quick-data-wins",
        "slice": "+Q",
        "label": "+Q fixes: mf-way-out-knot dedup, a-branch-in-spring 5.5s, the-pot-is-finished 8.5s, huong_thiet_lan, Mother's Lamp",
        "categories": ("new_effects_or_systems", "new_items_or_sets"),
        "exclude_keystone": True,
        "pattern": re.compile(
            r"(mf-way-out-knot.*(?:stolen|duplicate|wrong[- ]holder|replace|remove|deduplicat|copy[- ]pasted|hoang_phu_duyen)|"
            r"way[- ]out[- ]knot.*(?:stolen|duplicate|wrong[- ]holder|replace|remove|hoang_phu_duyen)|"
            r"a-branch-in-spring.*(?:5\.5s|5s\s+cooldown\s+vs\s+4s|window|extend)|"
            r"the-pot-is-finished.*(?:8\.5s|8s\s+vs\s+6s|6s\s+vs\s+8s|window|extend|self[- ]explod)|"
            r"(?:dm-sons-lamp|mother'?s\s+lamp|fed in blood).*(?:payoff|trigger|upside|pure[- ]penalty|-6%\s*hp|fix)|"
            r"frost seed.*(?:no ice|biograph|contradict|remove))",
            re.I,
        ),
    },
)

# Pure non-mechanical lore/quest/audio-only flavor filter (used to keep Bucket 4 crisp)
PURE_FLAVOR_ONLY_RX = re.compile(
    r"^(?:quest\s+consequence|story\s+consequence|narrative\s+hook|dialogue\s+option|"
    r"world[- ]state\s+(?:event|keepsake|reaction)|epilogue|cutscene|lore\s+entry|"
    r"audio[- ]visual\s+boss\s+signature|acoustic\s+resonance\s+audio|"
    r"sound\s+design|music\s+cue|voice\s+line|ambient\s+audio|"
    r"cosmetic|portrait|relationship\s+event|romance\s+event|faction\s+reputation)",
    re.I,
)
PURE_FLAVOR_BODY_RX = re.compile(
    r"(?:quest\s+consequence|narrative\s+quest\s+relic|\[story\s+relic\]|storyline\s+branch|"
    r"diplomatic\s+event|cutscene|lore\s+entry|dialogue\s+unlock|audio[- ]visual\s+boss\s+signature|"
    r"combat\s+soundtrack|ambient\s+sound|voice\s+over|epilogue\s+keepsake|"
    r"world[- ]state\s+keepsake|non[- ]combat\s+(?:keepsake|memento|token|letter|receipt))",
    re.I,
)
MECHANICAL_SIGNAL_RX = re.compile(
    r"(?:\bward\b|\breserve\b|\bkeystone\b|\bcloses:|\bstack|\bdebuff|\bbuff\b|"
    r"\bc_art\b|\bcd\b|\bcooldown|\bproc\b|\btrigger\b|\bdamage\b|\bsoul\b|"
    r"\bqi\b|\blinh lực|\bthần thức|\bheal\b|\bshield\b|\bblock\b|\bevade\b|"
    r"\bcrit\b|\bpen\b|\bmore\b|\bconvert|\bleech\b|\bcurse\b|\bpoison\b|"
    r"\bburn\b|\bbleed\b|\bstance\b|\bset\s+bonus|\b2-?piece|\b3-?piece|"
    r"\bspirit\s+beast|\bcompanion\b|\bsummon\b|\bweapon\s+base|\bhud\b|"
    r"\bpre[- ]flight|\btooltip|\bnotch|\bpip\b|\bclock\b|\bhalo\b|\btelegraph)",
    re.I,
)


# ---------------------------------------------------------------------------
# 5-Batch Deduplicated Candidate Catalog (A–E, 86 genuinely distinct candidates)
# ---------------------------------------------------------------------------
def build_candidate_specs() -> list[dict[str, Any]]:
    """Return ordered deterministic specs for Batches A–E (86 candidates)."""
    return [
        # =====================================================================
        # BATCH A (A1..A16) — Wards & Reserve Arts
        # =====================================================================
        {
            "id": "A1",
            "batch": "A",
            "name_en": "Drain Ward — Pear-Blossom Frost Veil (Ice / Cold Ward)",
            "name_hv": "Lê Hoa Sương Màn (Băng Hấp Hộ Thuẫn)",
            "enables_summary": "Ice/Frost Drain Ward converting incoming damage into Chill/Ice stacks & ward sustain; fills the Ice-sword drain-ward void (thai_le_tuyet, so_ngoc_ho, tiet_han_mai, co_lang_suong, on_sa_ngoc, nguy_thanh_han).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\bveil\b", re.I),
            "match_rx": re.compile(r"drain[- ]ward|pear[- ]blossom|frost\s+veil|\bice\b|\bfrost\b|\bcold\b|\bsnow\b|\brime\b|\bglacier\b", re.I),
            "exclude_rx": re.compile(r"\breserve\s+art\b", re.I),
            "anchor_ids": ("thai_le_tuyet", "so_ngoc_ho", "tiet_han_mai", "co_lang_suong", "on_sa_ngoc", "nguy_thanh_han"),
            "linter_rules": (),
        },
        {
            "id": "A2",
            "batch": "A",
            "name_en": "Cast Ward — Simmer-Lid Wood & Alchemy Ward",
            "name_hv": "Văn Hỏa Ổn Đỉnh Hộ (Mộc / Đan Thi Pháp Thuẫn)",
            "enables_summary": "Wood/Alchemy Cast Ward triggered on heal/simmer/pill/debuff casts; gives apothecary, wood-sustain, and furnace builds a live cast-ward slot (tao_mo_tu, uy_thanh_diem, diem_tu_to, hua_van_quang).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b", re.I),
            "match_rx": re.compile(r"cast[- ]ward|simmer[- ]lid|\bwood\b|\bmộc\b|\balchem|\bherb\b|\bpoison\b|\bpine\b|\bvine\b|\blotus\b|\bheal\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tao_mo_tu", "uy_thanh_diem", "diem_tu_to", "hua_van_quang", "bo_hanh_lam"),
            "linter_rules": (),
        },
        {
            "id": "A3",
            "batch": "A",
            "name_en": "Reactive / Counter-Thorns & Overheal-Reflect Ward",
            "name_hv": "Thiết Phản Chấn Hộ (Phản Kích / Hoàn Thương Thuẫn)",
            "enables_summary": "Reactive Ward firing on was_hit/blocked/evaded to return thorns/Force damage or bank overheal wrath for defensive/counter archetypes (ngu_lam_son, thich_minh_thu, doan_moc_thinh, chuc_hieu_nghi).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b", re.I),
            "match_rx": re.compile(r"reactive[- ]ward|counter[- ]ward|reflect|thorns|reprisal|overheal|was_hit|when\s+struck|retaliat", re.I),
            "exclude_rx": None,
            "anchor_ids": ("ngu_lam_son", "thich_minh_thu", "doan_moc_thinh", "chuc_hieu_nghi"),
            "linter_rules": (),
        },
        {
            "id": "A4",
            "batch": "A",
            "name_en": "t=0 Cornerstone Anchor Reserve & Earth Formation Ward",
            "name_hv": "Khai Trận Định Thạch (Thổ / Trận Pháp Khởi Chiến Trữ)",
            "enables_summary": "t=0 opening Reserve Art & Earth/Formation Ward providing immediate frame-0 protection for slow Stele/Formation/Earth rampers and breaking Thiên Xu clone templates.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"t\s*=\s*0|cornerstone|anchor|opening\s+ward|start\s+of\s+fight|\bearth\b|\bthổ\b|\bstele\b|\bformation\b|\bmountain\b|\bstone\b|\bwall\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tu_tri_tiet", "han_hai_binh", "la_trung_tin", "phuong_truc_ngon", "nhac_chinh_hanh"),
            "linter_rules": (),
        },
        {
            "id": "A5",
            "batch": "A",
            "name_en": "Dipper-Metal & Sword-Parry Ward",
            "name_hv": "Đẩu Bính Kim Hộ (Kim / Kiếm Hộ Thuẫn)",
            "enables_summary": "[metal, sword, guard] defensive Ward that protects Metal/Sword builds without breaking `the-handle-points-east` Metal streaks or `only_tag: sword` bars.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"dipper|\bmetal\b|\bkim\b|\bsword\b|\bsaber\b|\bsabre\b|\bblade\b|\biron\b|\bparry\b|\bsteel\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("loc_bat_quy", "mac_kinh_trap", "tu_tri_tiet", "hoang_phu_tich", "to_duong_chi", "co_da_lan"),
            "linter_rules": (),
        },
        {
            "id": "A6",
            "batch": "A",
            "name_en": "Spirit-Parasol Canopy & Water/Mirror-Tide Ward",
            "name_hv": "Linh Tán Thủy Màn (Thủy / Vũ / Kính Hộ Thuẫn)",
            "enables_summary": "Water/Rain/Mirror Canopy Ward with explicit break-trigger or mist-deflection payoff (tham_tich_vu, nhiem_thanh_lam, bao_te_hai, doan_thuong_hai).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b", re.I),
            "match_rx": re.compile(r"parasol|canopy|\bwater\b|\bthủy\b|\btide\b|\brain\b|\bmist\b|\bmirror\b|\bpool\b|\briver\b|\bsea\b|\bflood\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tham_tich_vu", "nhiem_thanh_lam", "bao_te_hai", "doan_thuong_hai"),
            "linter_rules": (),
        },
        {
            "id": "A7",
            "batch": "A",
            "name_en": "Glacier-Lock & Frozen-Tide Reserve Art",
            "name_hv": "Băng Phong Tích Trữ (Băng / Thủy Trữ Thức)",
            "enables_summary": "Ice/Water Reserve Art firing at HP or chill thresholds to freeze enemy buff/debuff timers or absorb burst spikes (van_thanh_le, pho_am_huong, khuong_luu_ly, tan_tuyet_cam, lieu_ngu_ca).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\breserve\b", re.I),
            "match_rx": re.compile(r"glacier|\bice\b|\bfrost\b|\bcold\b|\bsnow\b|\bwater\b|\btide\b|\bthaw\b|\bfrozen\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("van_thanh_le", "pho_am_huong", "khuong_luu_ly", "tan_tuyet_cam", "lieu_ngu_ca"),
            "linter_rules": (),
        },
        {
            "id": "A8",
            "batch": "A",
            "name_en": "Hundred-Bell Eaves & Soul-Cadence Reserve Art",
            "name_hv": "Bách Chung Thiềm Hưởng (Âm Luật / Thần Hồn Trữ Thức)",
            "enables_summary": "[metal/soul, bell, song] Reserve Art sounding automatically at HP/toll/stack milestones for Bell, Zither, and Soul-Song archetypes (yen_boi_ngoc, lo_van_khanh, to_cam_loan, lien_thieu_nghi).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\breserve\b", re.I),
            "match_rx": re.compile(r"\bbell\b|\bchime\b|\bzither\b|\bsong\b|\bmusic|\bsoul\b|\bflute\b|\bdrum\b|\bcadence\b|\bchorus\b|\bnote\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("yen_boi_ngoc", "lo_van_khanh", "to_cam_loan", "lien_thieu_nghi", "van_nhan_huong"),
            "linter_rules": (),
        },
        {
            "id": "A9",
            "batch": "A",
            "name_en": "Rest-as-Charge Silence Ward & Musical Cadence Ward",
            "name_hv": "Hưu Thanh Tụ Hộ (Tĩnh Mặc / Âm Luật Hộ Thuẫn)",
            "enables_summary": "Musical/Soul Ward that persists through voluntary Held Rest / silence while banking cadence or Soul-deflection (cu_dong_moc, quan_tich_am, ha_thinh_tung, bao_thu_xuong, co_ky_am).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b", re.I),
            "match_rx": re.compile(r"silence|held[- ]rest|\brest\b|\bsong\b|\bzither\b|\bbell\b|\bsoul\b|\bmusic|\bchime\b|\bflute\b|\bchorus\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("cu_dong_moc", "quan_tich_am", "ha_thinh_tung", "bao_thu_xuong", "co_ky_am"),
            "linter_rules": (),
        },
        {
            "id": "A10",
            "batch": "A",
            "name_en": "Furnace Ash-Veil & Quench-Steam Fire Ward",
            "name_hv": "Hôi Trần Luyện Hộ (Hỏa / Luyện Lô Hộ Thuẫn)",
            "enables_summary": "Fire/Ash/Steam Ward mitigating self-Burn recoil, protecting furnace rampers, or venting heat into steam shields (doi_liet_cuong, chu_xich_thiet, tan_tuyet_than, dong_hong_lo, lang_hong_tieu).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bfire\b|\bflame\b|\bember\b|\bash\b|\bkiln\b|\bfurnace\b|\bquench\b|\bsteam\b|\bburn\b|\bphoenix\b|\blamp\b|\bhỏa\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("doi_liet_cuong", "chu_xich_thiet", "tan_tuyet_than", "dong_hong_lo", "lang_hong_tieu"),
            "linter_rules": (),
        },
        {
            "id": "A11",
            "batch": "A",
            "name_en": "Blood-Ward & 1-HP Death-Refusal / Last-Breath Reserve",
            "name_hv": "Huyết Màn Cự Tử (Huyết / Cự Tử Hộ Trữ)",
            "enables_summary": "Blood Ward converting overleech/self-cost into shield + Last-Breath Reserve granting once-per-fight 1-HP death refusal or low-life shield (dam_da_hoa, do_xich_linh, hang_da_boi, trieu_huyet_y, khoai_thiet_ung).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bblood\b|\bhuyết\b|death[- ]refus|1\s*hp|last[- ]breath|fatal|lethal|low[- ]life|overleech|life[- ]pay|sacrifice|hp\s+threshold", re.I),
            "exclude_rx": None,
            "anchor_ids": ("dam_da_hoa", "do_xich_linh", "hang_da_boi", "trieu_huyet_y", "khoai_thiet_ung", "mat_thu_ninh"),
            "linter_rules": (),
        },
        {
            "id": "A12",
            "batch": "A",
            "name_en": "Oath-Covenant & Radiant Sun-Stele Sanctuary Ward",
            "name_hv": "Thệ Ước Quang Hộ (Quang / Ấn Quyết Hộ Thuẫn)",
            "enables_summary": "Light/Seal Cast Ward protecting Oath/Law/Covenant cultivators and synergizing with Exposed/Sun-Stele builds (trinh_quang_chieu, duong_minh_chinh, ve_tinh_han, van_tu_khe, tan_dinh_hanh).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\blight\b|\bquang\b|\bsun\b|\bdawn\b|\boath\b|\bcovenant\b|\bseal\b|\bverdict\b|\bradiant\b|\bjudgment\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("trinh_quang_chieu", "duong_minh_chinh", "ve_tinh_han", "van_tu_khe", "tan_dinh_hanh"),
            "linter_rules": (),
        },
        {
            "id": "A13",
            "batch": "A",
            "name_en": "Grave-Veil & Dark Omen-Curse Ward",
            "name_hv": "U Mộ Chú Màn (Ám / Chú Thuật Hộ Thuẫn)",
            "enables_summary": "Dark/Curse/Shadow Ward that hexes attackers or detonates an Omen/Curse when broken (on_tich_nhai, co_ky_am, tham_tho_bich, doi_huyen_nghien, ngu_mong_te, yen_thinh_dang).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bdark\b|\bshadow\b|\bcurse\b|\bgrave\b|\bomen\b|\bhex\b|\bnight\b|\bvoid\b|\bghost\b|\bphantom\b|\bám\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("on_tich_nhai", "co_ky_am", "tham_tho_bich", "doi_huyen_nghien", "ngu_mong_te", "yen_thinh_dang"),
            "linter_rules": (),
        },
        {
            "id": "A14",
            "batch": "A",
            "name_en": "Storm-Screen & Lightning-Arc Thunder Ward",
            "name_hv": "Lôi Bình Chấn Hộ (Lôi Điện Phản Chấn Thuẫn)",
            "enables_summary": "Thunder/Storm Ward discharging shock/Thunder stacks on incoming hits or absorbing Overload backlash (hua_thanh_diem, chu_tri_am, bien_chan_loi, nhieu_ha_loi, thach_lien_hoan).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bthunder\b|\blightning\b|\bstorm\b|\bshock\b|\boverload\b|\blôi\b|\bspark\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("hua_thanh_diem", "chu_tri_am", "bien_chan_loi", "nhieu_ha_loi", "thach_lien_hoan"),
            "linter_rules": (),
        },
        {
            "id": "A15",
            "batch": "A",
            "name_en": "White-Sail Veil & Wind Escape-Tempo Reserve",
            "name_hv": "Bạch Phàm Tỵ Phong (Phong / Thân Pháp Trữ Hộ)",
            "enables_summary": "Wind/Mobility Ward & Emergency Disengage Reserve turning evasion/escape windows into tempo or ward recovery (thuong_bach_pham, gia_chi_lo, hach_anh_ha, phi_thoa_y, chau_phi_van).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bwind\b|\bphong\b|\bsail\b|\bescape\b|\bevade\b|\bdodge\b|\bflight\b|\bfeather\b|\bgale\b|\bstep\b|\btempo\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("thuong_bach_pham", "gia_chi_lo", "hach_anh_ha", "phi_thoa_y", "chau_phi_van"),
            "linter_rules": (),
        },
        {
            "id": "A16",
            "batch": "A",
            "name_en": "Qi-Reservoir, Coin-Vault & Companion-Link Reserve Arts",
            "name_hv": "Tích Linh / Đồng Tức Trữ Thức (Linh Lực / Linh Thú Trữ)",
            "enables_summary": "Emergency Qi-bank Reserve (curing Boundless Sea OOM on mac_van_thu), Coin/Ledger Reserve (tu_binh_quyen, kieu_man_lau), and Beast-Link Guard Reserve (lam_tuyet_dieu, giai_van_tieu, ta_thanh_loan).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": re.compile(r"\bward\b|\breserve\b", re.I),
            "match_rx": re.compile(r"\bqi\b|\bmana\b|linh\s+lực|overflow|boundless\s+sea|\bcoin\b|\bledger\b|\bgranary\b|\bbeast\b|\bcompanion\b|\bbird\b|\bwolf\b|\bflock\b|\bpack\b|\buniversal\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("mac_van_thu", "bui_phieu_binh", "tu_binh_quyen", "kieu_man_lau", "lam_tuyet_dieu", "giai_van_tieu"),
            "linter_rules": ("LINT-B14",),
        },

        # =====================================================================
        # BATCH B (B1..B18) — Active Arts, Weapon Loops & Missing Tag Kits
        # =====================================================================
        {
            "id": "B1",
            "batch": "B",
            "name_en": "Rain-Veil Sword Cut (Non-loi Thunder/Rain Active Art)",
            "name_hv": "Vũ Màn Kiếm Trảm (Phi Lôi Căn Kiếm Chiêu)",
            "enables_summary": "Active [metal, sword, rain] Thunder-adjacent cut with NO `loi >= 40` root gate — directly unbricks all 10–11 live post-S1 LINT-B07 root-locked Thính Vũ Lâu builds.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"rain[- ]veil|non[- ]?loi|without\s+loi|root[- ]lock.*(?:thunder|loi|sword|light)|the-chain-carries-it-down|storm[- ]forge|charcoal.*lightning|dawn[- ]call.*root", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("hua_thanh_diem", "lu_tan_ha", "kieu_man_lau", "chu_tri_am", "co_da_lan", "tham_tich_vu", "nhiep_vo_thanh", "phuong_doan_vu", "quan_vu_thanh", "manh_da_vu", "chuc_hieu_nghi"),
            "linter_rules": ("LINT-B07",),
        },
        {
            "id": "B2",
            "batch": "B",
            "name_en": "Elemental & Artisan Needle Suite (Fire / Rime-Pin / Herb-Pulse / Đào Sa)",
            "name_hv": "Hỏa / Băng / Dược / Đào Sa Châm Pháp",
            "enables_summary": "Active [needle] arts across Fire, Ice, Wood, and Earth unbricking 0-needle LINT-B04 sets (doi_tam_nuong Pulled Tight, lu_tan_chu, kien_vien_chi, mai_le_tuyen, bach_ngung_lo).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"\bneedle\b|needle[- ]rain|rime[- ]pin|fire[- ]needle|herb[- ]pulse|đào\s+sa|dao\s+sa|pulled\s+tight|stitch|sewing|embroid", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("doi_tam_nuong", "lu_tan_chu", "kien_vien_chi", "mai_le_tuyen", "bach_ngung_lo", "diep_suong_ngai"),
            "linter_rules": (),
        },
        {
            "id": "B3",
            "batch": "B",
            "name_en": "Grave-Lining, Darkness-Starter & Mind-Blanking Curse Arts",
            "name_hv": "Mộ Lệ Chú / Ám Chú / Vong Âm Chú",
            "enables_summary": "Active [soul/dark, curse, song] Curse arts activating dead Grave Drum 1.70c curse echoes, curing LINT-B19 0-curse trees (doi_huyen_nghien, co_ky_am, on_tich_nhai, tham_tho_bich, ngu_mong_te, khuong_lac_huyen).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"\bcurse\b|grave[- ]lining|grave\s+drum|mind[- ]blank|forgotten\s+art|darkness[- ]curse|\bhex\b|off[- ]key\s+listener|dread\s+note", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("doi_huyen_nghien", "co_ky_am", "on_tich_nhai", "tham_tho_bich", "ngu_mong_te", "khuong_lac_huyen", "can_tung_han"),
            "linter_rules": (),
        },
        {
            "id": "B4",
            "batch": "B",
            "name_en": "Vermilion Brushstroke (c_art > 0 Brush / Ink Active Art)",
            "name_hv": "Chu Sa Nhất Bút (Họa Bút Thực Sát Chiêu)",
            "enables_summary": "Damaging [wood/ink, brush] active art (c_art: 1.4) giving all 5 cloud-in-the-pool painters and Reed-Brush scribes a live damaging ink target (tan_dao_anh, diep_to_quyen, me_phu_van, doi_kim_truc, cu_luc_truc, ta_quy_yen).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"vermilion\s+brush|\bbrushstroke\b|\bbrush\b|\bink\b.*(?:art|stroke|slash|strike|attack|c_art)|calligraph|scribe'?s.*(?:art|talisman|brush)|painting\s+art", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b|blood[- ]ink", re.I),
            "anchor_ids": ("tan_dao_anh", "diep_to_quyen", "me_phu_van", "doi_kim_truc", "cu_luc_truc", "ta_quy_yen"),
            "linter_rules": (),
        },
        {
            "id": "B5",
            "batch": "B",
            "name_en": "Aloud-Verse Chime (1.8s Fast Soul Cantrip)",
            "name_hv": "Tụng Thanh Linh (Tốc Phát Thần Hồn Khúc)",
            "enables_summary": "Fast 1.8s CD [soul, bell, song] cantrip directly curing van_nhan_huong's LINT-B21 impossible 6.25s > 6.0s Read Aloud clock and enriching Soul-recitation pacing (chuc_du_am, ham_tan_chung).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"aloud[- ]verse|read\s+aloud|fast\s+soul\s+(?:cantrip|art|chime)|1\.[5-9]s.*soul|soul\s+cantrip|recitation\s+(?:art|chime|cantrip)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("van_nhan_huong", "chuc_du_am", "ham_tan_chung"),
            "linter_rules": (),
        },
        {
            "id": "B6",
            "batch": "B",
            "name_en": "Cavalry Lance Charge & True Spear / Pole Arts",
            "name_hv": "Thiết Kỵ Xung Thương (Thương / Trường Can Chiêu)",
            "enables_summary": "Active [spear/pole, physical] kinetic momentum arts pairing with Sprint 1's new `thuong` base for steppe lancers & ferry-pole fighters (han_truy_phong, tan_thien_ly, cuu_bat_ngu, huong_van_chu, nghieu_vong_kinh).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"cavalry\s+lance|\blance\b|\bspear\b|\bpole\s+(?:art|strike|sweep|thrust)|ferry[- ]pole|harpoon|whale[- ]road", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("han_truy_phong", "tan_thien_ly", "cuu_bat_ngu", "huong_van_chu", "nghieu_vong_kinh"),
            "linter_rules": (),
        },
        {
            "id": "B7",
            "batch": "B",
            "name_en": "Hunter's Volley & Pure Archery Bow Suite",
            "name_hv": "Liệp Ưng Liên Tiễn (Cung Tiễn Chiêu Thức)",
            "enables_summary": "Active [bow, physical] drawn-string/volley arts pairing with Sprint 1's `cung` base to deepen archery loops beyond basic pokes (sam_van_nuong, hua_van_cung, ngac_hai_tieu).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"hunter'?s\s+volley|\bvolley\b|\bbow\s+art\b|\barrow\b|\barchery\b|\bdraw[- ]shot\b|\bsnare[- ]shot\b", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("sam_van_nuong", "hua_van_cung", "ngac_hai_tieu"),
            "linter_rules": (),
        },
        {
            "id": "B8",
            "batch": "B",
            "name_en": "Staff-Flow & Artisan Con-Stick Arts",
            "name_hv": "Hành Côn Lưu Pháp (Côn Bổng Chiêu Thức)",
            "enables_summary": "Active [staff, physical/wood/earth] arts pairing with Sprint 1's `con` staff base for staff cultivators (uc_diep_thanh, uc_da_diep, ky_khinh_ma, nghiem_quy_khu).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"staff[- ]flow|\bstaff\s+(?:art|strike|sweep|spin|form)|\bquarterstaff\b|\bcudgel\b|\brod\s+art\b|\bwalking[- ]stick\b", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("uc_diep_thanh", "uc_da_diep", "ky_khinh_ma", "nghiem_quy_khu"),
            "linter_rules": (),
        },
        {
            "id": "B9",
            "batch": "B",
            "name_en": "Blood-Ink Writ (`blood-ink-canon`) & Ember-Quench Blood Sabre Arts",
            "name_hv": "Huyết Mặc Thư / Phần Huyết Đao Pháp",
            "enables_summary": "Ships missing `blood-ink-writ` required by trieu_huyet_y's set (LINT-B04) plus active Blood-Sabre arts for self-cost/low-life cutters (do_xich_linh, dam_da_hoa, hang_da_boi, khoai_thiet_ung, hang_minh_sa).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"blood[- ]ink|blood[- ]sabre|blood[- ]saber|blood[- ]blade|ember[- ]quench|debt[- ]blade|blood\s+(?:cut|slash|writ|strike|art)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("trieu_huyet_y", "do_xich_linh", "dam_da_hoa", "hang_da_boi", "khoai_thiet_ung", "hang_minh_sa"),
            "linter_rules": (),
        },
        {
            "id": "B10",
            "batch": "B",
            "name_en": "Evening-Market Fan, Non-Resetting Song & Zither/Bell Active Arts",
            "name_hv": "Vãn Thị Phiến / Bất Đoạn Phượng Minh Khúc",
            "enables_summary": "Active [fan] arts unbricking LINT-B04 0-fan sets (hach_anh_ha, mau_tri_vien, ta_cuu_duong) + non-resetting [song]/zither/bell arts curing LINT-B17 sequence wipes (lo_van_khanh, to_cam_loan, lien_thieu_nghi, bach_vong_ngon).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"evening[- ]market\s+fan|fan[- ]gust|\bfan\s+(?:art|sweep|wave|cut|bellows)|phoenix\s+cry|non[- ]reset\w*.*song|remnant[- ]score|\bzither\b|\bbell\s+(?:art|strike|toll|peal)|\bflute\s+art|\bsong\s+art", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("hach_anh_ha", "vu_ngo_dong", "lo_van_khanh", "to_cam_loan", "lien_thieu_nghi", "bach_vong_ngon"),
            "linter_rules": ("LINT-B17",),
        },
        {
            "id": "B11",
            "batch": "B",
            "name_en": "Quench-Steam Valve, Venom-Detonator & Furnace Self-Burn Finishers",
            "name_hv": "Thối Hỏa Khí Phạt / Độc Bộc / Lô Hỏa Quyền",
            "enables_summary": "Active Fire/Water quench-steam detonators, Wood/Poison burst spenders, and Self-Burn fist finisher for furnace & apothecary loops (chu_xich_thiet, tan_tuyet_than, dong_hong_lo, o_thiem_tu, lu_niem_ha, doi_liet_cuong).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"\bquench\b|\bsteam\b|\bvenom\b|poison\s+(?:detonat|burst|rupture|bloom|strike|cloud|mist|fang|art)|self[- ]burn|kiln|furnace|simmer|alchem\w*\s+(?:art|strike|blast)|pill[- ]room|cauldron\s+(?:burst|blast|vent)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("chu_xich_thiet", "tan_tuyet_than", "dong_hong_lo", "o_thiem_tu", "lu_niem_ha", "doi_liet_cuong", "bo_hanh_lam"),
            "linter_rules": (),
        },
        {
            "id": "B12",
            "batch": "B",
            "name_en": "Repeatable Granary Refill & Lower-Layer Payoff Unlocks (Catch / Burning Thread)",
            "name_hv": "Tái Khai Thương Lẫm / Thu Câu / Phần Tuyến",
            "enables_summary": "Repeatable refill curing luc_ke_dien's 1-use Opened Granary (LINT-B22) + lower-layer Landing the Fish (nham_do_han, phuong_lo_hoa LINT-B25) and Burning Thread (tang_mong_kien LINT-B25).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"granary|opened[- ]granary|landing[- ]the[- ]fish|\bcatch\b.*(?:payoff|unlock|fish|line)|burning[- ]thread|silk[- ]knot.*(?:payoff|fire|finish)|once[- ]per[- ]fight.*refill", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("luc_ke_dien", "nham_do_han", "phuong_lo_hoa", "tang_mong_kien"),
            "linter_rules": ("LINT-B25",),
        },
        {
            "id": "B13",
            "batch": "B",
            "name_en": "Second T0 Starters & Stub-Rescue Active Arts (0-Offense / 1-Art / 0-Art Main)",
            "name_hv": "Sơ Môn Nhị Thức (Cứu Bộ Chiêu Đơn / Vô Công)",
            "enables_summary": "Low-tier damaging active arts rescuing 0-damage & 1-art LINT-B22 stubs (gia_chi_lo, kim_tich_phuc, ho_tieu_dam, cat_chau_nuong, huong_thiet_lan) and lang_hong_tieu's 0-art main canon (LINT-B05).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"second\s+t0|t0\s+(?:starter|art)|0[- ]damage|zero[- ]damage|1[- ]art|single[- ]art|0[- ]art\s+main|win[- ]condition|filler\s+attack|low[- ]tier\s+(?:attack|art)|heal[- ]to[- ]damage|basic\s+(?:attack|offens|strike)|starter\s+(?:art|attack|strike)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("gia_chi_lo", "kim_tich_phuc", "ho_tieu_dam", "cat_chau_nuong", "lang_hong_tieu", "huong_thiet_lan", "mong_thuy_huong", "la_tiem_da", "ke_thinh_dao", "hau_bach_chu"),
            "linter_rules": ("LINT-B05", "LINT-B22"),
        },
        {
            "id": "B14",
            "batch": "B",
            "name_en": "Quick Flaw-Strike & Fast-CD Debuff-Bridge Arts (LINT-B21 CD > Decay Fixers)",
            "name_hv": "Tốc Kích Điểm Khuyết (Chiêu Nối Chu Kỳ Nhanh)",
            "enables_summary": "Fast-CD (<=2.5s) follow-up & debuff-extender arts directly curing LINT-B21 `CD > decay` breaks (lieu_thinh_kim Sundered, doi_hau_cam Bound, hang_minh_sa Slowed-Time, tu_binh_quyen Metal window).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"flaw[- ]strike|ring[- ]the[- ]flaw|sundered.*(?:window|decay|fast|quick)|unbroken[- ]thread|cut[- ]the[- ]horse|slowed_time|decay.*exceed|cd\s*>\s*decay|quick\s+(?:strike|cut|jab|follow[- ]up)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("lieu_thinh_kim", "doi_hau_cam", "hang_minh_sa", "tu_binh_quyen"),
            "linter_rules": ("LINT-B21",),
        },
        {
            "id": "B15",
            "batch": "B",
            "name_en": "Oath-Seal, Frost-Tomb Seal, Radiant Sun-Stele & Plumb-Line Formation Arts",
            "name_hv": "Thệ Ấn / Sương Mộ Ấn / Nhật Bi / Chuẩn Thằng",
            "enables_summary": "Active [seal, formation, light/earth/ice] arts fixing 0-seal LINT-B04 (phan_co_dang), 0-Exposed LINT-B03 (trinh_quang_chieu, duong_minh_chinh, ve_tinh_han), Plumb-Line (cong_ton_duan), and Thiên Xu clones.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"oath[- ]seal|symmetric\s+oath|frost[- ]tomb|tomb[- ]seal|sun[- ]stele|radiant.*stele|plumb[- ]line|true\s+line|counter[- ]stamp|\bseal\s+(?:art|strike|palm|verdict)|\bexposed\b.*(?:art|apply|inflict)|\bstele\s+art", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("phan_co_dang", "trinh_quang_chieu", "duong_minh_chinh", "ve_tinh_han", "cong_ton_duan", "van_tu_khe", "tan_dinh_hanh", "thich_minh_thu"),
            "linter_rules": (),
        },
        {
            "id": "B16",
            "batch": "B",
            "name_en": "Ferry-Anchor, Cold-Geese / Breath-Held Sword, White-Sail & Mist-Axe Lạc Hà Arts",
            "name_hv": "Thiết Mão Trụy / Hàn Nhạn Kiếm / Bạch Phàm / Vụ Phủ",
            "enables_summary": "Active Lạc Hà Tông kit arts directly unbricking LINT-B04 dead triggers: Iron-Anchor Drop (hinh_trong_son, giang_cuu_khuc), Cold-Geese & Breath-Held Swords (canh_truong_thien, hinh_lac_nhan), White-Sail (thuong_bach_pham), Mountain-Cleave (luc_thanh_sam).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"anchor[- ]drop|iron[- ]anchor|cold[- ]geese|breath[- ]held|white[- ]sail|mist[- ]axe|mountain[- ]cleave|red\s+maple|ferry.*(?:art|strike|swing)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("hinh_trong_son", "giang_cuu_khuc", "canh_truong_thien", "hinh_lac_nhan", "thuong_bach_pham", "trieu_ngu_lang", "luc_thanh_sam", "chu_hong_diep"),
            "linter_rules": ("LINT-B04",),
        },
        {
            "id": "B17",
            "batch": "B",
            "name_en": "Tidal Surge Mana-Spender, Meltwater Ice-Sword & Canal-Skiff Omen Detonator",
            "name_hv": "Triều Dũng / Băng Huyệt Kiếm / Vận Hà Điềm Bộc",
            "enables_summary": "Heavy Water Qi-spender curing zero-spender Water mana pools (nhiem_thanh_lam, thu_van_trieu, bao_te_hai), Ice-Hole Meltwater Sword (tham_han_giang), and Canal-Skiff Omen Detonator (yen_thinh_dang).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"tidal\s+surge|heavy\s+water|water\s+(?:spender|nuke|dump)|meltwater|ice[- ]hole|ice[- ]sword|canal[- ]skiff|omen\s+detonat|glacier\s+(?:slash|strike|art)", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("nhiem_thanh_lam", "thu_van_trieu", "bao_te_hai", "tham_han_giang", "yen_thinh_dang"),
            "linter_rules": (),
        },
        {
            "id": "B18",
            "batch": "B",
            "name_en": "Abacus Barrage, Night-Market Hireling, Vault-Shears & Beast Pack-Fang Arts",
            "name_hv": "Bàn Toán Liên Châu / Khố Tiễn / Bầy Thú Hợp Kích",
            "enables_summary": "Merchant/Vault active arts (Abacus Barrage tu_binh_quyen, Hireling Call kieu_man_lau, Vault-Shears Soul Snip ninh_tich_dang, Con-Artist Talisman) + Companion Pack-Fang/Flock active arts (lam_tuyet_dieu, giai_van_tieu).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_arts_or_wards",),
            "must_rx": None,
            "match_rx": re.compile(r"abacus|hireling|night[- ]market|vault[- ]shears|wick\s+shears|soul\s+snip|con[- ]artist\s+(?:art|talisman)|pack[- ]fang|flock\s+(?:strike|dive)|beast\s+(?:command|strike|art)|dipper[- ]metal\s+(?:guard|art)|cloud[- ]crane\s+talisman", re.I),
            "exclude_rx": re.compile(r"\bward\b|\breserve\s+art\b", re.I),
            "anchor_ids": ("tu_binh_quyen", "kieu_man_lau", "ninh_tich_dang", "lam_tuyet_dieu", "giai_van_tieu", "mac_van_thu"),
            "linter_rules": (),
        },

        # =====================================================================
        # BATCH C (C1..C22) — Build-Around Keystones (Upside + Closes)
        # Includes ALL Part-B B1–B20 + 2 mined multi-build keystones.
        # Explicitly flags partial Sprint 1 overlap on B1, B15, B20!
        # =====================================================================
        {
            "id": "C1",
            "batch": "C",
            "name_en": "[B1] Balanced Scales / Unbroken Counter [PARTIAL S1 OVERLAP: 0.2 rolled-poke fix]",
            "name_hv": "Thiên Bình Bất Phá",
            "enables_summary": "Up: Authored utility/common pokes cannot reset alternation/sequence/no-hit counters (Dipper Handle, Counterweight, Serve a Term); +10%/unbroken cycle. Closes: -10% common-weapon dmg. [S1 OVERLAP NOTE: Sprint 1 (0.2) already exempted rolled common pokes; swarm to decide keep-as-keystone for authored counter protection + scaling vs cut.]",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"balanced\s+scales|unbroken\s+counter|alternat\w*.*(?:keystone|counter|pan|cycle)|counterweight\s+palm.*(?:keystone|scale)|serve\s+a\s+term.*(?:keystone|scale)|dipper.*(?:keystone|scale|unbroken)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("loc_bat_quy", "mac_kinh_trap", "doan_moc_thinh", "au_duong_kien", "khuc_liet_duong", "cuu_bat_ngu", "hoang_phu_tich", "tu_tri_tiet", "chu_binh_quan"),
            "linter_rules": (),
            "sprint1_overlap": "PARTIAL (0.2 shipped rolled-weapon counter immunity; authored non-Metal art wipes LINT-B17 & +10%/cycle scaling remain unshipped)",
        },
        {
            "id": "C2",
            "batch": "C",
            "name_en": "[B2] Petrified Heartwood / Generating-Cycle Bridge",
            "name_hv": "Hóa Thạch Tâm Mộc (Ngũ Hành Tương Sinh)",
            "enables_summary": "Up: Foe elemental debuffs count at 50% as self-buffs; Generating-Cycle bridge (Wood->Fire, Dark->Soul); Quench spends at most half of Burn. Closes: -15% base debuff duration.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"petrified\s+heartwood|generating[- ]cycle|five[- ]element.*(?:bridge|convert|cycle)|debuff.*count.*buff|mộc\s*->\s*hỏa|wood\s*(?:to|->|→)\s*fire|quench.*half\s+of\s+burn", re.I),
            "exclude_rx": None,
            "anchor_ids": ("cu_thuy_bach", "ngu_lam_son", "hoan_co_bach", "thieu_thanh_dai", "thoi_khinh_hong", "chu_xich_thiet", "tan_tuyet_than", "dong_hong_lo", "lich_huong_tram"),
            "linter_rules": (),
        },
        {
            "id": "C3",
            "batch": "C",
            "name_en": "[B3] Iron Covenant / Zero-Crit Verdict",
            "name_hv": "Thiết Ước Bất Bạo",
            "enables_summary": "Up: Attacks & Seals never crit; +22% MORE Force/Earth/Seal dmg, +20 block, mutual 6s No-Crit Pact. Closes: crit_chance = 0%. Cures Keen Edge / weigh-the-heart LINT-B02 clashes.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"iron\s+covenant|zero[- ]crit|no[- ]crit|never\s+crit|resolute\s+technique|weigh[- ]the[- ]heart.*(?:keystone|crit)|oath.*no[- ]crit", re.I),
            "exclude_rx": None,
            "anchor_ids": ("van_tu_khe", "tan_dinh_hanh", "la_trung_tin", "nguy_thiet_luat", "do_tinh_ha", "phuong_truc_ngon", "tong_toa_van", "kieu_truc_tam", "mac_phong_an", "trong_khac_ky"),
            "linter_rules": (),
        },
        {
            "id": "C4",
            "batch": "C",
            "name_en": "[B4] One Sword Only (Non-Stripping Single-Blade Keystone)",
            "name_hv": "Độc Kiếm Vô Nhị",
            "enables_summary": "Up: Exactly 1 blade artifact grants +25% sword potency, +15% pen, and keeps non-sword stances/utility UNSTRIPPED (directly fixes LINT-B01 `only_tag: sword` stripping!). Closes: No multi-sword scaling or shields.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"one\s+sword\s+only|single[- ]sword|single[- ]blade|only_tag.*(?:keystone|unstrip|fix|replace)|ten\s+thousand\s+swords.*(?:keystone|rework|replace|strip)|sole\s+blade", re.I),
            "exclude_rx": None,
            "anchor_ids": ("han_tu_nguu", "thang_vo_ta", "to_duong_chi", "co_da_lan", "tu_khong_hac_nien", "lang_dap_tuyet", "sai_mo_kiem", "mac_tam_phong", "thinh_kinh_han", "hinh_lac_nhan"),
            "linter_rules": ("LINT-B01",),
        },
        {
            "id": "C5",
            "batch": "C",
            "name_en": "[B5] Keeper of the Shard (Incomplete-Set Keystone)",
            "name_hv": "Thủ Tàn Bảo",
            "enables_summary": "Up: Each incomplete (1/3, 1/2, 2/3) named Artifact Set grants +12% MORE signature damage + unlocks its lore shard passive. Closes: Cannot activate 3/3 full set bonuses.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"keeper\s+of\s+the\s+shard|incomplete\s+(?:set|regalia|heirloom)|partial\s+(?:set|regalia)|fractured\s+(?:set|regalia|heirloom)|1/3|2/3.*(?:set|piece|bonus|keystone)|single\s+named\s+piece|missing\s+piece.*(?:set|bonus|keystone)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("cu_thuy_bach", "ngu_lam_son", "ninh_tich_dang", "su_hoanh_duc", "pho_am_huong", "nhiep_co_tan", "tiet_han_mai", "doan_ngoc_hanh", "hoa_trieu_duong", "co_ky_am"),
            "linter_rules": (),
        },
        {
            "id": "C6",
            "batch": "C",
            "name_en": "[B6] Ledger of Coin, Debt & Short-Selling",
            "name_hv": "Kim Tiền Khế Sổ",
            "enables_summary": "Up: Enemy casts/cleanses/crits write Debt stacks (or negative ledger credit scales Fair Weights), collecting Qi drain, Hired Guard strikes, or Karma-Debt. Closes: -10% raw elemental dmg.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"ledger\s+of\s+coin|short[- ]sell|\bdebt\b.*(?:stack|keystone|ledger|collect|karma)|fair\s+weights|merchant.*keystone|coin.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tu_binh_quyen", "quan_phuc_thu", "quan_than_ngon", "kieu_man_lau", "kim_van_ly", "phan_vat_hoa", "vuong_kim_tri", "kim_ngoc_khe", "lan_vien_pham", "thoi_tri_tiet"),
            "linter_rules": (),
        },
        {
            "id": "C7",
            "batch": "C",
            "name_en": "[B7] Unbroken Cadence (Non-Resetting Musical Sequence Keystone)",
            "name_hv": "Thiều Âm Bất Tuyệt",
            "enables_summary": "Up: Sequential musical arts (Remnant Score, Nine Shao, Measures) cannot be reset by other [song] arts (directly cures LINT-B17 song wipes!); every 3rd pulse/bell toll can crit & grants +2% ward eff. Closes: -15% basic speed.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"unbroken\s+cadence|remnant[- ]score.*(?:keystone|reset|song)|nine\s+shao|sequence.*\[?song\]?.*(?:reset|keystone)|musical.*keystone|cadence.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("lo_van_khanh", "to_cam_loan", "lien_thieu_nghi", "hoa_trieu_duong", "ha_thinh_tung", "gian_thu_dich", "bach_vong_ngon", "yen_boi_ngoc", "khuong_lac_huyen"),
            "linter_rules": (),
        },
        {
            "id": "C8",
            "batch": "C",
            "name_en": "[B8] Never Drawn Blood / Empty Mountain Stillness",
            "name_hv": "Bất Kiến Huyết (Không Sơn Tĩnh Đạo)",
            "enables_summary": "Up: Opening 6s deal -40% direct dmg for +35% ward capacity, +20% reflect/overheal-counter scaling, and Truth-Stamps when struck. Closes: No opening-burst crits.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"never\s+drawn\s+blood|empty\s+mountain\s+stillness|pacifist.*keystone|overheal[- ]counter|reflect.*keystone|truth[- ]stamp|opening\s+\d+s.*ward", re.I),
            "exclude_rx": None,
            "anchor_ids": ("ngu_lam_son", "thich_minh_thu", "chuc_hieu_nghi", "do_thanh_tieu", "du_tuc_doan", "diem_tu_to", "chau_phi_van", "su_ngung_mac", "gia_chi_lo"),
            "linter_rules": (),
        },
        {
            "id": "C9",
            "batch": "C",
            "name_en": "[B9] Mithridatic Vessel / Living Apothecary",
            "name_hv": "Thường Độc Thành Thân",
            "enables_summary": "Up: Inflicting Poison reflects 1 self-Poison; self-Poisons & pill_effect_pct grant +4% MORE Wood/Alch dmg, combat DoT/regen triggers, and ammo for Move the Sickness. Closes: Poison res capped at 50%.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"mithridatic|living\s+apothecary|self[- ]poison.*(?:keystone|more|ammo|move\s+the\s+sickness)|pill_effect_pct.*(?:combat|dmg|keystone)|apothecary.*keystone|poison.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("duong_kho_chi", "diep_suong_ngai", "gia_hoi_xuan", "tao_mo_tu", "nghe_xuan_chi", "khau_bach_thu", "o_thiem_tu", "lu_niem_ha"),
            "linter_rules": (),
        },
        {
            "id": "C10",
            "batch": "C",
            "name_en": "[B10] Endless Road, Steady Pace (Thin-Deck <=4 Arts Keystone)",
            "name_hv": "Nhất Đạo Hành Viễn",
            "enables_summary": "Up: While carrying <=4 active arts, highest-CD attack gains +25% MORE dmg and basic attacks inherit 15% Thorns/Ward-counter. Closes: Disables if a 5th art is slotted.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"endless\s+road|steady\s+pace|thin[- ]deck|<=?\s*[34]\s*(?:active\s+)?arts|lean\s+(?:bar|deck|kit).*keystone|few\s+arts.*keystone|5th\s+art", re.I),
            "exclude_rx": None,
            "anchor_ids": ("phi_thoa_y", "ham_tan_chung", "vien_co_yen", "lam_chieu_loan", "ky_ngan_chuc", "duong_hao_vu", "cat_doan_nhac", "chuc_du_am"),
            "linter_rules": (),
        },
        {
            "id": "C11",
            "batch": "C",
            "name_en": "[B11] Steeped to Saturation (Water Archmage Keystone)",
            "name_hv": "Tẩm Thủy Thành Hải",
            "enables_summary": "Up: Water arts cost +100% linh lực and gain +1% MORE dmg per 1% max linh lực above baseline (requires SYS-A04 / E1). Closes: -25% HP regen.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"steeped\s+to\s+saturation|archmage|mana[- ]stack\w*.*(?:more|water|dmg)|max\s+(?:qi|linh\s+lực|mana).*(?:more|dmg|keystone)|cost\s*\+\s*100%", re.I),
            "exclude_rx": None,
            "anchor_ids": ("nhiem_thanh_lam", "bao_te_hai", "bac_hai_am", "bo_toa_tuyet", "doan_thuong_hai", "mai_le_tuyen", "vu_thanh_tuyen", "bao_thinh_trieu"),
            "linter_rules": (),
        },
        {
            "id": "C12",
            "batch": "C",
            "name_en": "[B12] Arcane Flood / Overflow Reservoir",
            "name_hv": "Hồng Thủy Tích Mạch",
            "enables_summary": "Up: Linh lực past 100% banks into a 30% Flood Pool (+1.5% MORE heavy Water/Talisman dmg per 1% Flood or converts surplus regen to ward; requires SYS-A04 / E1). Closes: -15% max Qi.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"arcane\s+flood|overflow\s+reservoir|flood\s+pool|surplus\s+(?:qi|mana|regen).*(?:ward|bank|pool|dmg)|qi\s+past\s+100%", re.I),
            "exclude_rx": None,
            "anchor_ids": ("bac_hai_am", "bao_te_hai", "bo_toa_tuyet", "doan_thuong_hai", "mai_le_tuyen", "vu_thanh_tuyen", "ky_ngan_chuc"),
            "linter_rules": (),
        },
        {
            "id": "C13",
            "batch": "C",
            "name_en": "[B13] Spiritual Aid of the Hundred Birds / Frozen Pack",
            "name_hv": "Bách Điểu Đồng Mạch",
            "enables_summary": "Up: Companion Power/Damage applies to player elemental/Fan/Ice arts at 60–75% efficiency and redirects 25% dmg taken to highest-HP beast. Closes: -15% personal base HP.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"spiritual\s+aid|hundred\s+birds|frozen\s+pack|companion.*(?:applies\s+to\s+player|damage\s+share|redirect|keystone)|beast.*keystone|bird.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("lam_tuyet_dieu", "vu_ngo_dong", "ta_thanh_loan", "khau_muc_van", "uong_muc_dich", "tan_thien_ly", "giai_van_tieu"),
            "linter_rules": (),
        },
        {
            "id": "C14",
            "batch": "C",
            "name_en": "[B14] Blood-Debt Petrification / Asura's Blood-Price",
            "name_hv": "Huyết Trái Thạch Hóa",
            "enables_summary": "Up: Below 50% HP stagger 35% hit dmg over 4s; overleech past 70% converts to Blood Ward while debt-blade counts >=30% missing HP. Closes: External healing capped at 65% HP.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"blood[- ]debt|petrified\s+blood|petrification|asura'?s\s+blood|stagger.*hit\s+dmg|overleech.*(?:blood|ward|keystone)|low[- ]life.*keystone|blood.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("dam_da_hoa", "do_xich_linh", "hang_da_boi", "khoai_thiet_ung", "trieu_huyet_y", "khuc_thanh_dien"),
            "linter_rules": (),
        },
        {
            "id": "C15",
            "batch": "C",
            "name_en": "[B15] Mokou's Furnace / Tempered in One's Own Fire [PARTIAL S1 OVERLAP: 0.3 resist bypass]",
            "name_hv": "Tự Phần Luyện Thể",
            "enables_summary": "Up: Self-Burn deals 50% less self-dmg, grants Fire life leech + +3% Fire pen/stack, and applies 50% overcapped Fire res to Phys & Cold. Closes: No external heal-taken bonuses. [S1 OVERLAP NOTE: Sprint 1 (0.3) shipped base self-debuff resist bypass; swarm to decide keep-as-keystone for Chieftain leech/pen/overcap-res payoff vs cut.]",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"mokou|tempered\s+in\s+one'?s\s+own\s+fire|self[- ]burn.*(?:keystone|leech|pen|overcap|furnace|chieftain)|furnace.*keystone|self[- ]ignite.*keystone|overcap\w*\s+fire\s+res", re.I),
            "exclude_rx": None,
            "anchor_ids": ("doi_liet_cuong", "hung_phan_vu", "tao_tan_kien", "nhiep_tan_sa", "chu_xich_thiet"),
            "linter_rules": (),
            "sprint1_overlap": "PARTIAL (0.3 shipped self-debuff resist bypass; 50% self-Burn DR, Fire leech/pen/stack, and overcap Fire-res transfer remain unshipped)",
        },
        {
            "id": "C16",
            "batch": "C",
            "name_en": "[B16] Untaught Root Surge (Variant-Root Phys-as-Extra Keystone)",
            "name_hv": "Tự Khai Dị Căn",
            "enables_summary": "Up: When your highest Variant Root has 0 matching arts, [physical] weapon arts gain 30% Phys-as-Extra of that element & inherit its crit/speed mods. Closes: -15% non-matching res.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"untaught\s+root|variant\s+root.*(?:keystone|phys|convert|extra|0\s+matching)|phys[- ]as[- ]extra|hidden\s+root.*keystone|element\w*\s+conversion\s+keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("uc_diep_thanh", "ha_trieu_dao", "diep_suong_ngai", "cu_van_do", "ly_hong_sa"),
            "linter_rules": (),
        },
        {
            "id": "C17",
            "batch": "C",
            "name_en": "[B17] Gravity of the Mountain (Slow-Speed-to-More-Damage Keystone)",
            "name_hv": "Sơn Nhạc Trọng Áp",
            "enables_summary": "Up: Converts negative -art_speed_pct stance/heavy penalties into +1.5% MORE Physical/Force/Metal dmg per -1% speed. Closes: Art speed capped at 100%.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"gravity\s+of\s+the\s+mountain|negative\s+(?:-?art_speed|speed).*more|slow\w*.*(?:more\s+dmg|keystone|heavy)|immovable.*keystone|mountain.*weight.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tuong_bach_luyen", "nhac_chinh_hanh", "quan_hoai_son", "quyen_thanh_lam", "pham_thu_dien"),
            "linter_rules": (),
        },
        {
            "id": "C18",
            "batch": "C",
            "name_en": "[B18] Dual-Resource Harmonic (Linh Lực <-> Thần Thức Alternation)",
            "name_hv": "Khí Thần Cộng Chấn",
            "enables_summary": "Up: Alternating linh lực-paid and thần thức-paid arts grants +15% haste and refunds 8% of the alternate resource per swap. Closes: Casting the same resource 3x in a row costs +20%.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"dual[- ]resource|khí\s+thần|alternat\w*.*(?:qi|linh\s+lực).*(?:soul|thần\s+thức)|soul[- ]qi\s+(?:harmonic|weave|keystone)|spirit[- ]mana.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("chuc_du_am", "ham_tan_chung", "van_nhan_huong", "co_ky_am", "trinh_thu_linh"),
            "linter_rules": (),
        },
        {
            "id": "C19",
            "batch": "C",
            "name_en": "[B19] Cold-Kept Vitality (Ice-Frozen HoT/Seed Keystone)",
            "name_hv": "Hàn Bảo Sinh Cơ",
            "enables_summary": "Up: While foe has >=3 Ice stacks, HoTs/Seeds/Spores freeze decay timers; Ice arts inherit Wood-debuff scaling at 50%. Closes: -20% Fire resist.",
            "provisional_reuse": "Niche",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"cold[- ]kept|freeze\s+decay|ice.*(?:wood|seed|spore|hot|dot).*keystone|frost.*keystone|glacier.*keystone|chill.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("diep_suong_ngai", "tham_han_giang", "tiet_han_mai", "luong_suong_tung"),
            "linter_rules": (),
        },
        {
            "id": "C20",
            "batch": "C",
            "name_en": "[B20] Sound of Silence (Held-Rest Nuke Keystone) [PARTIAL S1 OVERLAP: 0.3 Held Rest charge]",
            "name_hv": "Vô Thanh Thắng Hữu Thanh",
            "enables_summary": "Up: Voluntary held_rest silences preserve wards, grant 40% DR, and bank +40% MORE Force/Soul dmg/sec onto next [song] art. Closes: No non-Song attacks during rest. [S1 OVERLAP NOTE: Sprint 1 (0.3) shipped base Held Rest charge banking; swarm to decide keep-as-keystone for ward preservation + 40% DR + 40%/sec nuke vs cut.]",
            "provisional_reuse": "Niche",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"sound\s+of\s+silence|vô\s+thanh|silence.*(?:40%|ward|dr|nuke|keystone)|rest[- ]as[- ]charge.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("cu_dong_moc", "quan_tich_am", "ha_thinh_tung", "bao_thu_xuong"),
            "linter_rules": (),
            "sprint1_overlap": "PARTIAL (0.3 shipped base Held Rest charge; ward preservation, 40% DR, and +40%/sec Force/Soul nuke keystone remain unshipped)",
        },
        {
            "id": "C21",
            "batch": "C",
            "name_en": "[MINED-KS1] Unstruck Bronze, Unending Ring (Passive/Triggered Bell & Proc Crit Keystone)",
            "name_hv": "Bất Kích Tự Minh",
            "enables_summary": "Mined across 48+ builds in compiled_reviews.json — Up: Passive/triggered bell rings, echoes, and ward-reflects can crit & grant +1% ward efficiency per chime. Closes: -20% active direct-cast damage.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": re.compile(r"\bkeystone\b|passive.*(?:bell|chime|proc)|triggered.*crit", re.I),
            "match_rx": re.compile(r"unstruck\s+bronze|unending\s+ring|bell.*(?:crit|keystone|resonan|chime)|chime.*keystone|echo.*keystone|mirror.*keystone", re.I),
            "exclude_rx": None,
            "anchor_ids": ("yen_boi_ngoc", "nguy_tram_am", "dong_kien_luy", "gian_thu_dich", "bach_vong_ngon"),
            "linter_rules": (),
        },
        {
            "id": "C22",
            "batch": "C",
            "name_en": "[MINED-KS2] Array Sovereign / Twin-Stance Harmony (Formation & Coexisting-Stance Keystone)",
            "name_hv": "Trận Chủ Song Thế",
            "enables_summary": "Mined across formation, stele, array, talisman, and multi-stance keystone pitches — Up: Maintain 2 simultaneous non-coexisting stances OR let Formation/Stele/Talisman arrays scale off Composed/guard stacks. Closes: -15% movement/art speed.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": re.compile(r"\bkeystone\b", re.I),
            "match_rx": re.compile(r"\bformation\b|\bstele\b|\barray\b|\btalisman\b|\bstance\b|\bcomposed\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("bien_chan_loi", "chau_phi_van", "co_lang_suong", "diep_to_quyen", "lac_to_binh", "can_tung_han"),
            "linter_rules": (),
        },

        # =====================================================================
        # BATCH D (D1..D14) — Heroine Signature Relics, Missing Spirit Beasts,
        #                     Blank Relics & De-Cloning Sets
        # =====================================================================
        {
            "id": "D1",
            "batch": "D",
            "name_en": "Heroine Signature Relic Wave 1 (8 Priority Broken/Trap Heroines)",
            "name_hv": "Hồng Nhan Danh Khí — Đợt 1 (8 Vị Trọng Điểm)",
            "enables_summary": "Signature named relics/sets lifting the 8 lowest-scoring/trap Wave 1 Heroines out of 0-named generic gear: mac_van_thu, lang_hong_tieu, tieu_lac_anh, ve_tinh_han, yen_thinh_dang, tham_tich_vu, ngu_tich_nguyet, to_cam_loan (note: tham_chieu_anh & lam_thuy_uyen also show live post-S1 trap status in Wave 2).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"cloud[- ]crane|spirit[- ]parasol|heroine|signature\s+(?:relic|set|weapon|item|artifact)|2-?piece|3-?piece|named\s+(?:relic|artifact|item|weapon|curio|robe|talisman|fan|sword|zither|lamp)", re.I),
            "exclude_rx": None,
            "anchor_ids": HEROINE_WAVE_1_IDS,
            "restrict_pitch_to_anchors": True,
            "linter_rules": (),
        },
        {
            "id": "D2",
            "batch": "D",
            "name_en": "Heroine Signature Relic Wave 2 (14 Remaining Generic-Geared Heroines)",
            "name_hv": "Hồng Nhan Danh Khí — Đợt 2 (14 Vị Còn Lại)",
            "enables_summary": "Signature named relics/sets for the remaining 14 Heroines still carrying 0 named gear post-Sprint-1 (including live post-S1 trap Heroines tham_chieu_anh & lam_thuy_uyen plus ly_hong_sa, hua_thanh_dao, ninh_da_dang, trieu_xich_ha, do_thanh_tieu, tan_tuyet_cam, bach_ngung_lo, lieu_binh_lan, kim_ngoc_khe, vuong_kim_tri, ha_trieu_dao, hua_thai_diep).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"heroine|signature\s+(?:relic|set|weapon|item|artifact)|2-?piece|3-?piece|named\s+(?:relic|artifact|item|weapon|curio|robe|talisman|fan|sword|needle|gourd|hairpin|mirror|seal)", re.I),
            "exclude_rx": None,
            "anchor_ids": HEROINE_WAVE_2_IDS,
            "restrict_pitch_to_anchors": True,
            "linter_rules": (),
        },
        {
            "id": "D3",
            "batch": "D",
            "name_en": "The 10 Missing Bonded Spirit Beasts (+ Live LINT-B08 Tamer Unbrickers)",
            "name_hv": "Thập Đại Linh Thú Khuyết (Cứu LINT-B08)",
            "enables_summary": "Authors the 10 missing bonded Spirit Beasts (Post-Bird Flock for giai_van_tieu, Frost-Moth Swarm for diep_suong_ngai, plus khau_thanh_thao, luc_truy_van, ly_hong_sa, lam_thuy_uyen, so_cuu_tieu, tong_thuy_vu, sam_man_dang, muc_tiem_uyen, tong_phi_thu), unbricking all 7 live post-S1 LINT-B08 P0 builds in 502 (11 across 1,833 living).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets", "new_arts_or_wards", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"spirit\s+beast|owned_beasts|post[- ]bird|frost[- ]moth|ice[- ]wolf|beast[- ]bond|companion\s+(?:beast|bird|wolf|flock|pet|mount|summon)|missing\s+(?:beast|companion)", re.I),
            "exclude_rx": re.compile(r"\bkeystone\b", re.I),
            "anchor_ids": MISSING_BEAST_ANCHOR_IDS,
            "linter_rules": ("LINT-B08",),
        },
        {
            "id": "D4",
            "batch": "D",
            "name_en": "27 Standalone Effectless Named Relics + Empty Notable 7790 (Live LINT-B13)",
            "name_hv": "Nhị Thập Thất Vô Hiệu Danh Bảo & Nút Rỗng 7790",
            "enables_summary": "Authors 1-line combat triggers/wards/reserves for all 27 live post-S1 LINT-B13 standalone effectless named relics (tx-hidden-string-zither, tp-nine-graves-zither, lh-last-ferry-anchor, ls-snare-wire-coins, lh-scribes-reed-brush, tvl-storm-forge-hammer, tvl-night-market-abacus, etc.) + fills empty Đạo Đồ notable tree:7790 (manh_luu_ly).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"effect[- ]?less|0\s+effects|blank.*relic|empty\s+notable|tree:7790|hidden[- ]string[- ]zither|nine[- ]graves[- ]zither|last[- ]ferry[- ]anchor|coal[- ]black[- ]apron|red[- ]maple[- ]gourd|snare[- ]wire[- ]coins|scribes[- ]reed[- ]brush|storm[- ]forge[- ]hammer|quench[- ]hammer|pool[- ]house[- ]mirror|cloud[- ]mother[- ]mirror|whale[- ]road[- ]spear|winter[- ]crack|crossing[- ]lamp|goose[- ]bone[- ]beads|miasma[- ]root[- ]charm|last[- ]light[- ]gourd|lake[- ]drum|between[- ]the[- ]notes|night[- ]market[- ]abacus|dipper[- ]talisman[- ]seal|season[- ]seal|ninety[- ]nine[- ]feather[- ]fan|lead[- ]raft[- ]banner|winter[- ]terrace[- ]cloak|last[- ]blue[- ]lamp|tower[- ]rain[- ]chain[- ]sword", re.I),
            "exclude_rx": None,
            "anchor_ids": (),
            "linter_rules": ("LINT-B13",),
        },
        {
            "id": "D5",
            "batch": "D",
            "name_en": "Fractured-Regalia & Split-Authority Partial-Set Shards (SYS-A11)",
            "name_hv": "Tàn Bảo Phân Quyền (Bộ Khuyết Hữu Hiệu)",
            "enables_summary": "Gives 1/3 and 2/3 incomplete lore heirlooms an authored fractured-shard passive so narrative restraint (cu_thuy_bach, ngu_lam_son, ta_tri_xuan, tiet_han_mai, pho_am_huong, ninh_tich_dang) is mechanically rewarding without forcing 3/3 completion.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_items_or_sets", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"fractured[- ]regalia|split[- ]authority|incomplete\s+(?:set|regalia|heirloom)|partial\s+set|1/3\s+(?:or\s+)?2/3|shard\s+passive|missing\s+piece.*set", re.I),
            "exclude_rx": re.compile(r"\bkeystone\b", re.I),
            "anchor_ids": ("cu_thuy_bach", "ngu_lam_son", "ta_tri_xuan", "tiet_han_mai", "pho_am_huong", "ninh_tich_dang"),
            "linter_rules": (),
        },
        {
            "id": "D6",
            "batch": "D",
            "name_en": "Hidden-Set Discovery & Secret-Lining Sets (SYS-A11)",
            "name_hv": "Ẩn Bộ Ám Lót (Cơ Chế Phục Bút Pháp Bảo)",
            "enables_summary": "Expands co_ky_am's *The Second Copy* secret-lining 2pc mechanic into a reusable spy/exile/undercover hidden-set discovery feature across covert builds.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_items_or_sets", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"hidden[- ]set|second\s+copy|secret[- ]lining|\blining\b.*(?:set|relic|robe)|undercover\s+set|disguis\w*\s+relic", re.I),
            "exclude_rx": None,
            "anchor_ids": ("co_ky_am", "on_tich_nhai", "tham_tho_bich", "yen_thinh_dang"),
            "linter_rules": (),
        },
        {
            "id": "D7",
            "batch": "D",
            "name_en": "Seasonal Relic Maintenance & Reweaving Sets (SYS-A11)",
            "name_hv": "Tứ Quý Tu Bổ Bộ (Bảo Trì Theo Mùa)",
            "enables_summary": "Expands tang_mong_kien's *Chars in a Season* robe into lived-in Xianxia seasonal relic maintenance (reweaving, re-tempering, re-inking between seasons for combat riders).",
            "provisional_reuse": "Niche",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_items_or_sets", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"seasonal\s+(?:maintenance|relic|upkeep|reweav|rider)|chars\s+in\s+a\s+season|reweav|re[- ]temper|re[- ]ink", re.I),
            "exclude_rx": None,
            "anchor_ids": ("tang_mong_kien", "thoi_tri_tiet", "cat_doan_nhac"),
            "linter_rules": (),
        },
        {
            "id": "D8",
            "batch": "D",
            "name_en": "Crafting, Alchemy & Travel-to-Combat Bridge Relics (SYS-A12)",
            "name_hv": "Luyện Khí Thông Chiến Bảo (Kỹ Nghệ Chuyển Chiến)",
            "enables_summary": "Adds *Pill-Fire Tempered*, *Furnace-Fed*, and *Current-Rider* relic riders converting refining_success, alchemy_success, herb_growth_pct, and travel_speed_pct into live combat triggers (khang_thien_chuy, dau_tien_xuan, tao_mo_tu, bo_hanh_lam).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_items_or_sets", "new_effects_or_systems"),
            "must_rx": None,
            "match_rx": re.compile(r"pill[- ]fire\s+tempered|furnace[- ]fed|current[- ]rider|refining_success|alchemy_success|herb_growth|travel_speed|crafting[- ]to[- ]combat|artisan.*combat\s+(?:rider|bridge|bonus)|non[- ]combat\s+notable.*convert", re.I),
            "exclude_rx": None,
            "anchor_ids": ("khang_thien_chuy", "dau_tien_xuan", "tao_mo_tu", "bo_hanh_lam", "on_song_ngoc", "tong_thoi_kim"),
            "linter_rules": (),
        },
        {
            "id": "D9",
            "batch": "D",
            "name_en": "Humble Artisan, Clerk & Con-Artist Weapon Bases",
            "name_hv": "Bách Công Phàm Khí (Toán Bàn / Họa Bút / Lục Lạc / Chùy)",
            "enables_summary": "Adds Abacus, Scribe's Brush, Ledger Fan, Pedlar's Bell, Smith's Hammer, Vault Shears, and Ferry Pole weapon bases — ending jarring generic mountain-cleave axes and phi_kiem swords on clerks, mourners, and con artists.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"humble\s+artisan|weapon\s+base|\babacus\b|scribe'?s\s+brush|ledger\s+fan|pedlar'?s?\s+bell|smith'?s?\s+hammer|\bchisel\b|\bshears\b|\btrowel\b|\boar\b|\bfishing\s+rod\b|\bshuttle\b|\bspindle\b|\bloom\b|replace.*mountain[- ]cleave|replace.*phi_kiem", re.I),
            "exclude_rx": None,
            "anchor_ids": ("mat_thu_ninh", "gia_chi_lo", "quan_than_ngon", "doi_liet_cuong", "ta_quy_yen", "kieu_man_lau", "tu_binh_quyen", "thach_lien_hoan"),
            "linter_rules": (),
        },
        {
            "id": "D10",
            "batch": "D",
            "name_en": "Thiên Xu Tông De-Cloning & Nguyên Anh Elder Sets (la_trung_tin + LINT-B15)",
            "name_hv": "Thiên Xu Phá Khuôn Bộ & Nguyên Anh Danh Khí",
            "enables_summary": "Bespoke Nguyên Anh signature set for la_trung_tin (sole generic-geared NA Elder), Hidden-String Zither set (bach_vong_ngon), and distinct Covenant/Dipper/Stele sets breaking Thiên Xu's 6x/5x clone clusters.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"thiên\s+xu|thien\s+xu|dipper|stele|oath|covenant|verdict|plumb[- ]line|touchstone|seal\s+(?:set|relic|regalia)|sun[- ]stele|nguyên\s+anh.*(?:set|gear|relic)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("la_trung_tin", "bach_vong_ngon", "trinh_quang_chieu", "van_tu_khe", "tan_dinh_hanh", "tu_tri_tiet", "loc_bat_quy", "mac_kinh_trap"),
            "linter_rules": (),
        },
        {
            "id": "D11",
            "batch": "D",
            "name_en": "Lạc Hà Tông & Thính Vũ Lâu De-Cloning Signature Sets",
            "name_hv": "Lạc Hà / Thính Vũ Phá Khuôn Bộ",
            "enables_summary": "Bespoke sets for hinh_lac_nhan (Breath-Held Sword), huong_van_chu (pole/ferry), hach_anh_ha (Evening-Market Fan), ninh_tich_dang (Wick Shears Soul/Fire fix), and Lạc Hà Evening-Song/Geese de-cloning.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"lạc\s+hà|lac\s+ha|thính\s+vũ|thinh\s+vu|ferry|anchor|geese|breath[- ]held|rain[- ]chain|wick\s+shears|vault[- ]shears|evening[- ]market|maple|canal|skiff", re.I),
            "exclude_rx": None,
            "anchor_ids": ("hinh_lac_nhan", "huong_van_chu", "hach_anh_ha", "ninh_tich_dang", "canh_truong_thien", "hinh_trong_son", "hua_thanh_diem"),
            "linter_rules": (),
        },
        {
            "id": "D12",
            "batch": "D",
            "name_en": "Phượng Minh, Minh Loan & Musical Lineage Signature Sets",
            "name_hv": "Phượng Minh / Minh Loan Âm Bộ",
            "enables_summary": "Sulphur Bellows Fan set (vu_ngo_dong), 803 Miasma-Bronze Clapper (yen_boi_ngoc), and distinct zither/bell/flute sets breaking the 5x Phượng Minh clone cluster.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"phượng\s+minh|phuong\s+minh|minh\s+loan|bellows\s+fan|bronze\s+clapper|zither|guqin|luan\s+bell|\bbell\b.*(?:set|relic|clapper|pendant)|flute|phoenix.*(?:set|relic|fan|feather)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("vu_ngo_dong", "yen_boi_ngoc", "lo_van_khanh", "lien_thieu_nghi", "hoa_trieu_duong", "khuong_lac_huyen", "nguy_tram_am"),
            "linter_rules": (),
        },
        {
            "id": "D13",
            "batch": "D",
            "name_en": "Ice, Wood-Cycle, Red-Sun & Blood/Tomb Sect De-Cloning Sets",
            "name_hv": "Băng / Mộc / Nhật / Huyết Tông Phá Khuôn Bộ",
            "enables_summary": "Signature 2pc/3pc sets breaking the largest remaining LINT-B15 clone clusters (7x Red Sun, 6x+5x Verdant Cycle, 4x Winter Toll) plus Blood-Ink & Frost-Tomb set fixes (trieu_huyet_y, phan_co_dang).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"2-?piece|3-?piece|artifact\s+set|set\s+bonus|winter\s+toll|verdant\s+cycle|red\s+sun|blood[- ]ink|frost[- ]tomb|digger'?s\s+kit|ice[- ]sword|glacier|furnace|kiln|pine|sword\s+set|saber\s+set|talisman\s+set|mirror\s+set|cloak\s+set|gourd\s+set", re.I),
            "exclude_rx": None,
            "anchor_ids": ("trieu_huyet_y", "phan_co_dang", "cung_mac_suong", "lam_tuyet_dieu", "nguy_dan_chu", "luc_thuong_lam", "dam_thanh_giang"),
            "linter_rules": (),
        },
        {
            "id": "D14",
            "batch": "D",
            "name_en": "Bespoke Combat Pills, Poultices & Pill-Rider Relics (Belt Expansion)",
            "name_hv": "Chiến Đan Dược Nang & Pháp Bảo Đan Dược",
            "enables_summary": "Authored combat pills, venom vials, and pill-rider relics expanding Sprint 1's 2-pill NPC Combat Belt (0.6) for alchemist/apothecary builds (la_tu_vi, o_thiem_tu, phung_xich_kim, ke_chu_sa, khuyet_van_ha, bo_hanh_lam).",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Data-Only JSON",
            "categories": ("new_items_or_sets",),
            "must_rx": None,
            "match_rx": re.compile(r"\bpill\b|\belixir\b|\bpoultice\b|\bdraught\b|\bbrew\b|\bincense\b|\bsachet\b|\bvial\b|\bapothecary\b|\bcauldron\b|\bmortar\b", re.I),
            "exclude_rx": None,
            "anchor_ids": ("la_tu_vi", "o_thiem_tu", "phung_xich_kim", "ke_chu_sa", "khuyet_van_ha", "bo_hanh_lam", "tao_mo_tu"),
            "linter_rules": (),
        },

        # =====================================================================
        # BATCH E (E1..E16) — Remaining Engine Primitives & Tier 4 Godot UI/HUD
        # =====================================================================
        {
            "id": "E1",
            "batch": "E",
            "name_en": "[SYS-A04] Overcap, Infinite-Duration, Overleech & Mana-Overflow / Archmage Hooks",
            "name_hv": "Cơ Chế Vượt Ngưỡng, Vĩnh Cửu & Hồng Thủy Linh Lực",
            "enables_summary": "Remaining Part-A engine primitive enabling overcapped resist/stat conversion, infinite-duration stack/buff retention, overleech-to-ward, and >100% Qi Flood Pool / Archmage spending (unlocks B11/B12/B14/B15).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Med C++ System",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"overcap|overflow|overleech|infinite[- ]duration|flood\s+pool|archmage|mana[- ]burn|surplus\s+(?:qi|heal|regen)\s+(?:bank|pool|convert)", re.I),
            "exclude_rx": re.compile(r"\bkeystone\b", re.I),
            "anchor_ids": ("nhiem_thanh_lam", "bao_te_hai", "bac_hai_am", "bo_toa_tuyet", "doan_thuong_hai", "doi_liet_cuong", "dam_da_hoa"),
            "linter_rules": (),
        },
        {
            "id": "E2",
            "batch": "E",
            "name_en": "[SYS-A09] Non-Lethal / Disengage / Outlast / Con-Artist Win Modes & Pacifist Scoring",
            "name_hv": "Cơ Chế Thắng Bất Sát / Thoát Thân / Thủ Thắng",
            "enables_summary": "Remaining Part-A engine system (176 pitches / 104 builds) adding non-lethal, outlast, disengage, and con-artist victory conditions so defensive monks, ferrymen, and tricksters score honestly without lethal DPS.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Med C++ System",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"non[- ]lethal|pacifist|outlast|disengage|con[- ]artist.*(?:win|mode|score)|surrender|escape\s+(?:win|victory|mode)|win\s+(?:mode|condition)|sparring\s+victory|stalemate\s+win", re.I),
            "exclude_rx": re.compile(r"\bkeystone\b", re.I),
            "anchor_ids": ("ngu_lam_son", "gia_chi_lo", "thich_minh_thu", "chuc_hieu_nghi", "do_thanh_tieu", "mat_thu_ninh", "trinh_chu_sa"),
            "linter_rules": (),
        },
        {
            "id": "E3",
            "batch": "E",
            "name_en": "[SYS-A10] Virtual Cost Credit (Free-Pay Synergy Hook)",
            "name_hv": "Cơ Chế Tín Dụng Hư Phí",
            "enables_summary": "Remaining Part-A engine hook allowing waived/free HP or Qi costs (Red Band HP waivers, free echoes, 0-cost procs) to still credit spend-counters and pay-triggers.",
            "provisional_reuse": "Archetype",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"free[- ]pay|virtual\s+cost|hp[- ]waiver|red\s+band.*(?:credit|waiver|count)|cost\s+credit|waived\s+cost|zero[- ]cost.*credit", re.I),
            "exclude_rx": None,
            "anchor_ids": ("do_xich_linh", "dam_da_hoa", "hang_da_boi", "trieu_huyet_y"),
            "linter_rules": (),
        },
        {
            "id": "E4",
            "batch": "E",
            "name_en": "bind-the-flame Wall-Mode vs. Fuse-Mode Toggle (Last 2 Live P0 ENGINE_SYSTEM_GAPs!)",
            "name_hv": "Công Tắc Tường / Ngòi Trói Lửa (Diệt 2 P0 Engine Cuối)",
            "enables_summary": "Directly resolves the ONLY 2 remaining live post-Sprint-1 P0 ENGINE_SYSTEM_GAPs (`LINT-B24` on `on_thu_dang` & `yen_thinh_dang`): lets `bind-the-flame` select Fuse-Mode when `The Lamp Flares` is slotted so default Wall-mode stops self-disabling seal breaks.",
            "provisional_reuse": "Niche",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems", "new_arts_or_wards"),
            "must_rx": None,
            "match_rx": re.compile(r"bind[- ]the[- ]flame|wall[- ]mode|fuse[- ]mode|the\s+lamp\s+flares|lamp\s+flares", re.I),
            "exclude_rx": None,
            "anchor_ids": ("on_thu_dang", "yen_thinh_dang"),
            "linter_rules": ("LINT-B24",),
        },
        {
            "id": "E5",
            "batch": "E",
            "name_en": "Legal Multi-Stance Coexistence & Stance-Slot Policy Engine (32 Live P1 LINT-B12 Builds)",
            "name_hv": "Hệ Thống Cộng Tồn Đa Thế (32 Lối Tu LINT-B12)",
            "enables_summary": "Resolves the 32 live post-S1 P1 ENGINE_SYSTEM_GAP multi-stance friction builds (46 across 1,833 living) via explicit coexistence rules, primary/secondary stance slots, or stance-rotation AI priority.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"coexist|multi[- ]stance|dual[- ]stance|stance\s+(?:overwrite|conflict|slot|stack|priority|rotation)", re.I),
            "exclude_rx": re.compile(r"\bkeystone\b", re.I),
            "anchor_ids": (),
            "linter_rules": ("LINT-B12",),
        },
        {
            "id": "E6",
            "batch": "E",
            "name_en": "False-Clean Scoped-Mod & Residual Engine-Gap Cleanup (41 LINT-B23 + 10 P1 B03 + 1 B25)",
            "name_hv": "Hoàn Thiện Kiểm Chứng Mod Chiêu 0 Sát Thương & Khoảng Trống Engine",
            "enables_summary": "Resolves the 41 live post-S1 P1 ENGINE_SYSTEM_GAP LINT-B23 builds (`attack_pct[el]` matching c_art==0 arts), 10 P1 LINT-B03 dormant `Ageless Pine` wood kits, and 1 P1 LINT-B25 (`quan_than_ngon` adapted_copy flag wiring).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Small C++ Hook",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"false[- ]clean|c_art\s*==?\s*0.*(?:attack_pct|mod|telemetry)|phantom\s+(?:tree|mod|companion)|unscoped\s+dead|scoped_mods_dead\s*=\s*0", re.I),
            "exclude_rx": None,
            "anchor_ids": ("quan_than_ngon",),
            "linter_rules": ("LINT-B23",),
        },
        {
            "id": "E7",
            "batch": "E",
            "name_en": "[UI #1] Pre-Flight Red/Amber Keystone Override Strikethroughs & only_tag Card Slashes",
            "name_hv": "UI #1 — Gạch Đỏ Keystone & Thẻ Chiêu Bị Lược",
            "enables_summary": "Tier 4 Build-Sheet Pre-Flight UI #1: renders Keystone-erased/taxed stats in red strikethrough and dims `only_tag`-stripped art cards to 35% opacity with a red slash (52+ builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"strikethrough|card\s+slash|keystone\s+(?:override|warning|ui|tooltip|indicator|conflict|linter|audit)|only_tag.*(?:ui|dim|slash|warn|sheet|linter|preview)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("trinh_quang_chieu", "mac_van_thu", "to_duong_chi", "la_trung_tin"),
            "linter_rules": (),
        },
        {
            "id": "E8",
            "batch": "E",
            "name_en": "[UI #2] Pre-Flight Red Variant-Root Padlocks & 0-Damage Bar Banners",
            "name_hv": "UI #2 — Khóa Đỏ Dị Căn & Cảnh Báo Vô Công",
            "enables_summary": "Tier 4 Build-Sheet Pre-Flight UI #2: stamps root-locked arts with a red padlock + root meter (`Requires Lôi >= 40`) and displays `NO OFFENSIVE WIN CONDITION` banner on 0-offense stubs.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"padlock|root[- ]lock.*(?:ui|banner|warn|icon|sheet|linter|preview|gate)|0[- ]damage.*(?:banner|warn|ui|linter)|no\s+offensive\s+win\s+condition|root\s+(?:gate|requirement)\s+(?:warn|ui|linter|indicator)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("hua_thanh_diem", "lu_tan_ha", "gia_chi_lo", "kim_tich_phuc"),
            "linter_rules": (),
        },
        {
            "id": "E9",
            "batch": "E",
            "name_en": "[UI #3] Pre-Flight Live 'Matches X Arts' & Phantom-Tree Pills",
            "name_hv": "UI #3 — Nhãn Khớp Chiêu Trực Tiếp & Nhánh Ảo",
            "enables_summary": "Tier 4 Build-Sheet Pre-Flight UI #3: stamps every scoped mod, set bonus, notable, and relic with a live green/red `Matches X Arts` pill, surfacing phantom companion/heal/curse trees (192+ builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"matches\s+\d+\s+arts|dead[- ]mod\s+(?:pill|warn|ui|tooltip|highlight|linter|check|audit)|pre[- ]flight|build[- ]?(?:sheet|validator|linter|checker)|scoped[- ]mod\s+(?:warn|ui|tooltip|linter)|phantom.*(?:warn|ui|linter)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("giai_van_tieu", "nhieu_ha_loi", "sam_van_nuong", "phuong_lo_hoa", "on_tich_nhai"),
            "linter_rules": (),
        },
        {
            "id": "E10",
            "batch": "E",
            "name_en": "[UI #4] Pre-Flight Self-Interference, Charge-Poacher, Clock Chips & 'Coexists' Badge",
            "name_hv": "UI #4 — Thẻ Xung Đột Chu Kỳ & Nhãn Cộng Tồn",
            "enables_summary": "Tier 4 Build-Sheet Pre-Flight UI #4: explicit amber conflict chips naming colliding arts/clock math (Dipper wipes, Charge Poacher, Read Aloud window, Wall Mode) + green `Coexists` badge on legal dual stances (170+ builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"conflict\s+(?:chip|linter|warning|detector|indicator)|charge[- ]poach|impossible[- ]clock|coexists\s+(?:badge|icon|indicator)|self[- ]interference|anti[- ]synergy\s+(?:warn|linter|flag|tooltip)|cooldown[- ]vs[- ]decay|no[- ]art[- ]hit.*linter|passive\s+conflict\s+linter|window\s+math\s+(?:linter|warn)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("van_nhan_huong", "on_song_ngoc", "doan_moc_thinh", "loc_bat_quy"),
            "linter_rules": (),
        },
        {
            "id": "E11",
            "batch": "E",
            "name_en": "[UI #5] One-Glance 3-Line 'Battle Readout' Sheet Header",
            "name_hv": "UI #5 — Khung Đọc Chiến Thuật 3 Dòng",
            "enables_summary": "Tier 4 Build-Sheet Pre-Flight UI #5: pins a compact 3-line summary atop every NPC & player sheet — (1) 1-Line Gameplan, (2) Key Clock/Threshold, (3) Counterplay Tip (all 502 builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"battle\s+readout|3[- ]line\s+(?:header|summary|readout)|one[- ]glance|counterplay\s+(?:tip|hint|tooltip|readout)|sheet\s+(?:header|summary|readability|clarity)|boss\s+(?:readout|dossier|scout|preview|intel)|inspect\s+(?:panel|tooltip|ui)", re.I),
            "exclude_rx": None,
            "anchor_ids": (),
            "linter_rules": (),
        },
        {
            "id": "E12",
            "batch": "E",
            "name_en": "[UI #6] Live Combat HUD — Calibrated HP/Qi Threshold Notches & Shattering 1-HP Pips",
            "name_hv": "UI #6 — Khắc Ngưỡng Huyết/Khí & Ngọc Cự Tử 1 HP",
            "enables_summary": "Tier 4 Combat HUD UI #6: diegetic brass/jade threshold notches on HP & Qi bars (50% Tide, 80% Brimming, 75/50/25% bells) + shattering glowing 1-HP death-refusal petal/shield pip (62+ builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"threshold\s+(?:notch|pip|marker|bar|telegraph|cue)|hp[- ]threshold.*(?:pip|notch|bar|telegraph|cue|ui|hud|visual)|hp/qi\s+notch|\bnotch(?:es)?\b.*(?:bar|hp|qi)|1\s*hp\s+(?:pip|petal|shield|indicator|freeze)|cheat[- ]death.*(?:visual|beat|freeze|hud|ui)|death[- ]refusal\s+(?:pip|icon|ui|hud|telegraph|visual)|last\s+blossom\s+freeze", re.I),
            "exclude_rx": None,
            "anchor_ids": ("nhiem_thanh_lam", "bao_te_hai", "luc_ke_dien", "dam_da_hoa", "ham_tan_chung", "cu_thuy_bach"),
            "linter_rules": (),
        },
        {
            "id": "E13",
            "batch": "E",
            "name_en": "[UI #7] Live Combat HUD — Dedicated Encounter Clock Widget (Dusk / Hours / Grain Rain)",
            "name_hv": "UI #7 — Đồng Hồ Trận Đấu & Canh Giờ",
            "enables_summary": "Tier 4 Combat HUD UI #7: compact boss/field dial beside arena timer for 20s Evening Glow dusk arcs, 12-segment Celestial Hours rings, 10s Grain Rain gauges, and synced Posture/Buff twin bars (75 timed-phase builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"encounter\s+clock|clock\s+(?:widget|ui|hud)|phase\s+clock|dusk\s+arc|celestial\s+hour|armillary|sundial|grain\s+rain\s+gauge|drought\s+countdown|timeline\s+telegraph|boss\s+(?:clock|dial|timer|phase\s+(?:bar|telegraph|ui))|countdown\s+(?:hud|dial|widget|telegraph|ui|meter)", re.I),
            "exclude_rx": None,
            "anchor_ids": ("thoi_tri_tiet", "hoa_trieu_duong", "lo_xuong_van", "duong_hao_vu"),
            "linter_rules": (),
        },
        {
            "id": "E14",
            "batch": "E",
            "name_en": "[UI #8] Live Combat HUD — Max-6-Slot Resource Pips, Constellation Counters & Empower Reticles",
            "name_hv": "UI #8 — Hạt Tích Lũy, Chòm Đẩu & Tâm Ngắm Cường Hóa",
            "enables_summary": "Tier 4 Combat HUD UI #8: 7-star Dipper Handle constellation, queued Next-Hit Empower reticle, and pulsing pre-cashout stack fractions (3/4 Ice, 8/9 Fold, 6/8 Tolls; 110+ builds).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"constellation\s+counter|dipper.*(?:hud|ui|pips|stars|telegraph)|empower\s+reticle|resource\s+(?:pip|hud|bar|meter)|counter\s+(?:hud|ui|pip|telegraph|tracker|widget)|stack\s+(?:hud|ui|counter|pip|gauge|tracker|meter)|pressure[- ]gauge|silo\s+counter|overlap\s+indicator|boss\s+resource\s+hud", re.I),
            "exclude_rx": None,
            "anchor_ids": ("loc_bat_quy", "mac_kinh_trap", "yen_boi_ngoc", "on_song_ngoc", "luc_thuong_lam", "la_tu_vi", "quach_tiep_van"),
            "linter_rules": (),
        },
        {
            "id": "E15",
            "batch": "E",
            "name_en": "[UI #9] Live Combat HUD — Composed Stillness Halo, Stance Banner & Mode/Silence Pill",
            "name_hv": "UI #9 — Vầng Tĩnh Tâm, Biểu Ngữ Thế & Nhãn Tĩnh Mặc",
            "enables_summary": "Tier 4 Combat HUD UI #9: 2s radial jade Stillness Halo around portrait (147 Composed builds = 29.3% of cast!), linked dual-stance pills, [WALL]/[FUSE] badges, and crimson Self-Silenced bar.",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"stillness\s+halo|composed\s+(?:halo|hud|ui|ring|indicator|timer|telegraph|visual)|stance\s+(?:banner|pill|hud|ui|indicator|icon|visual|resonance\s+icon)|self[- ]silenced\s+(?:bar|pill|hud|ui)|mode\s+(?:badge|pill|indicator)|tethered\s+to\s+the\s+vein", re.I),
            "exclude_rx": None,
            "anchor_ids": ("cu_dong_moc", "quan_tich_am", "on_thu_dang", "yen_thinh_dang", "cu_thuy_bach"),
            "linter_rules": (),
        },
        {
            "id": "E16",
            "batch": "E",
            "name_en": "[UI #10] Live Combat HUD — Dual-Track HP/Soul Bar (Parity Notches) & Ward-Intent Icons",
            "name_hv": "UI #10 — Thanh Song Hành Huyết–Hồn & Biểu Tượng Ý Định Hộ Thuẫn",
            "enables_summary": "Tier 4 Combat HUD UI #10: parallel indigo Soul Integrity bar beneath HP with min(HP%, Soul%) parity notches (60 Soul builds) + unmistakable Ward-Intent icons (Canopy padlock, Jade Vessel fuse, Reflect mirror, Overheal reservoir).",
            "provisional_reuse": "Broad",
            "provisional_layer": "Godot UI/HUD",
            "categories": ("new_effects_or_systems",),
            "must_rx": None,
            "match_rx": re.compile(r"dual[- ]track|soul[- ]bar|soul\s+integrity\s+bar|ward[- ]intent|ward\s+(?:icon|hud|ui|telegraph|visual|indicator|bar)|overheal[- ]as[- ]resource\s+meter|green\s+reservoir|secondary\s+bar|combat\s+hud|diegetic\s+(?:hud|ui|meter|bar|telegraph)|visual\s+telegraph", re.I),
            "exclude_rx": None,
            "anchor_ids": ("co_ky_am", "on_tich_nhai", "tham_tho_bich", "bao_thu_xuong", "ngu_lam_son"),
            "linter_rules": (),
        },
    ]


# ---------------------------------------------------------------------------
# Classification & Candidate Attribution Engine
# ---------------------------------------------------------------------------
def _clean_quote(text: str, max_len: int = 165) -> str:
    """Return a clean single-line verbatim short quote from a raw pitch."""
    s = re.sub(r"\s+", " ", str(text or "")).strip()
    if len(s) <= max_len:
        return s
    cut = s[: max_len - 1].rsplit(" ", 1)[0]
    return cut + "…"


def classify_sprint1(pitch_text: str, category: str) -> str | None:
    """Return Sprint 1 rule ID if the pitch is solved by Sprint 1, else None."""
    is_ks = bool(re.search(r"\bkeystone\b", pitch_text, re.I))
    for rule in SPRINT1_RULES:
        if category not in rule["categories"]:
            continue
        if rule.get("exclude_keystone") and is_ks:
            continue
        if rule["pattern"].search(pitch_text):
            return str(rule["id"])
    return None


def is_pure_flavor_pitch(pitch_text: str) -> bool:
    """True when a pitch is pure non-combat story/quest/audio/cosmetic flavor."""
    if PURE_FLAVOR_ONLY_RX.search(pitch_text):
        return True
    if PURE_FLAVOR_BODY_RX.search(pitch_text) and not MECHANICAL_SIGNAL_RX.search(pitch_text):
        return True
    return False


def match_primary_candidate(
    *,
    cast_id: str,
    category: str,
    text: str,
    specs: list[dict[str, Any]],
) -> str | None:
    """Deterministically select the best primary candidate ID in Batches A–E, or None."""
    best_id: str | None = None
    best_score: tuple[int, int] = (-999, -999)

    for idx, sp in enumerate(specs):
        if category not in sp["categories"]:
            continue
        if sp.get("restrict_pitch_to_anchors") and cast_id not in sp["anchor_ids"]:
            continue
        if sp["must_rx"] is not None and not sp["must_rx"].search(text):
            continue
        if sp["exclude_rx"] is not None and sp["exclude_rx"].search(text):
            continue
        m = sp["match_rx"].search(text)
        if not m:
            continue

        # Specificity priority:
        # 1. Exact anchor-cast match boosts precision (especially for Heroine/Beast/Sect packs)
        # 2. Specific candidates outrank broad catch-alls (C22, D13, E16)
        # 3. Earlier deterministic order breaks ties
        anchor_bonus = 3 if cast_id in sp["anchor_ids"] else 0
        broad_penalty = -2 if sp["id"] in ("C22", "D13", "A16", "E16") else 0
        if sp.get("restrict_pitch_to_anchors"):
            anchor_bonus += 2
        score = (anchor_bonus + broad_penalty, -idx)
        if score > best_score:
            best_score = score
            best_id = sp["id"]

    return best_id


def run_funnel(repo_root: Path = REPO_ROOT) -> dict[str, Any]:
    """Execute the full deterministic Post-Sprint-1 4-Bucket Funnel & 5-Batch Triage Pack."""
    compiled_path = repo_root / COMPILED_REVIEWS_REL
    cr = json.loads(compiled_path.read_text(encoding="utf-8"))
    builds = cr["builds"]
    reviewed_ids = {b["id"] for b in builds}

    # Live Post-Sprint-1 metrics via assign_build_levels + lint_compiled_builds
    metrics_by_id = abl.compute_cast_build_metrics(repo_root)
    game_data = lcb.load_game_data(repo_root)

    living_metrics = {
        k: m for k, m in metrics_by_id.items() if m.get("kind") == "living" and m.get("has_build")
    }
    rev_metrics = {k: metrics_by_id[k] for k in sorted(reviewed_ids) if k in metrics_by_id}

    # Precompute per-build live post-Sprint-1 flags and linter rule sets
    build_live_info: dict[str, dict[str, Any]] = {}
    rule_to_rev_builds: dict[str, set[str]] = defaultdict(set)
    rule_to_living_builds: dict[str, set[str]] = defaultdict(set)
    p0_eng_gap_builds: list[dict[str, Any]] = []

    for cid, m in living_metrics.items():
        for w in m.get("preflight_warnings") or []:
            rule_to_living_builds[w["rule_id"]].add(cid)

    for cid, m in rev_metrics.items():
        warnings = m.get("preflight_warnings") or []
        p0_cnt = int(m.get("p0_count") or 0)
        p1_cnt = int(m.get("p1_count") or 0)
        tier = str(m.get("v3_mimic_tier") or "unauthored")
        is_trap = tier == "trap"
        is_broken = p0_cnt > 0 or p1_cnt > 0 or is_trap
        is_healthy = (tier in ("solid", "high", "apex")) and (p0_cnt == 0)
        is_flagship = bool(
            m.get("is_heroine") or m.get("sect_leader_of") or m.get("great_sect_master_of")
        )
        rules_p0_p1 = {
            w["rule_id"] for w in warnings if w.get("severity") in ("P0", "P1")
        }
        for w in warnings:
            if w.get("severity") in ("P0", "P1"):
                rule_to_rev_builds[w["rule_id"]].add(cid)
            if w.get("severity") == "P0" and w.get("fix_layer") == "ENGINE_SYSTEM_GAP":
                p0_eng_gap_builds.append(
                    {
                        "cast_id": cid,
                        "rule_id": w["rule_id"],
                        "message_en": w["message_en"],
                    }
                )
        build_live_info[cid] = {
            "cast_id": cid,
            "name": m.get("name") or cid,
            "realm": m.get("realm") or "",
            "v3_craft_score": round(float(m.get("v3_craft_score") or 0.0), 2),
            "v3_mimic_tier": tier,
            "p0_count": p0_cnt,
            "p1_count": p1_cnt,
            "is_trap": is_trap,
            "is_broken": is_broken,
            "is_healthy": is_healthy,
            "is_flagship": is_flagship,
            "is_heroine": bool(m.get("is_heroine")),
            "wards_count": int(m.get("wards_count") or 0),
            "reserve_arts_count": int(m.get("reserve_arts_count") or 0),
            "beasts_owned_count": int(m.get("beasts_owned_count") or 0),
            "named_gear_count": int(m.get("named_gear_count") or 0),
            "rules_p0_p1": sorted(rules_p0_p1),
            "elo_vs_median": round(float(m.get("elo_vs_median") or 0.0), 2),
        }

    # Extract all 10,200 pitches in deterministic order
    all_pitches: list[dict[str, Any]] = []
    for b in sorted(builds, key=lambda x: str(x["id"])):
        cid = str(b["id"])
        revs = b.get("reviews") or {}
        for adv in sorted(revs.keys()):
            wl = (revs[adv] or {}).get("wishlist_additions") or {}
            for cat in ("new_arts_or_wards", "new_items_or_sets", "new_effects_or_systems"):
                for idx_i, txt in enumerate(wl.get(cat) or []):
                    all_pitches.append(
                        {
                            "cast_id": cid,
                            "advisor": adv,
                            "category": cat,
                            "idx": idx_i,
                            "text": str(txt),
                        }
                    )

    specs = build_candidate_specs()
    specs_by_id = {sp["id"]: sp for sp in specs}

    # Pass 1: Identify Bucket 1 (Solved by Sprint 1) + map non-Bucket-1 pitches to primary candidates
    s1_by_rule: Counter[str] = Counter()
    s1_by_slice: Counter[str] = Counter()
    cand_pitch_rows: dict[str, list[dict[str, Any]]] = defaultdict(list)

    for p in all_pitches:
        s1_id = classify_sprint1(p["text"], p["category"])
        if s1_id is not None:
            p["bucket"] = "bucket_1_solved_s1"
            p["s1_rule"] = s1_id
            p["candidate_id"] = None
            s1_by_rule[s1_id] += 1
            for r in SPRINT1_RULES:
                if r["id"] == s1_id:
                    s1_by_slice[r["slice"]] += 1
                    break
            continue

        p["s1_rule"] = None
        if is_pure_flavor_pitch(p["text"]):
            p["candidate_id"] = None
            p["pure_flavor"] = True
        else:
            p["pure_flavor"] = False
            cid_match = match_primary_candidate(
                cast_id=p["cast_id"],
                category=p["category"],
                text=p["text"],
                specs=specs,
            )
            p["candidate_id"] = cid_match
            if cid_match is not None:
                cand_pitch_rows[cid_match].append(p)

    # Determine which candidates have >= 3 distinct builds (for Bucket 3 multi-build qualification)
    cand_distinct_builds: dict[str, set[str]] = {
        sp["id"]: {p["cast_id"] for p in cand_pitch_rows.get(sp["id"], [])}
        for sp in specs
    }

    # Pass 2: Assign every non-Bucket-1 pitch into mutually exclusive Bucket 2, 3, or 4
    bucket_counts: Counter[str] = Counter()
    bucket_by_cat: dict[str, Counter[str]] = defaultdict(Counter)
    bucket4_subcounts: Counter[str] = Counter()
    bucket2_subcounts: Counter[str] = Counter()
    bucket3_subcounts: Counter[str] = Counter()

    for p in all_pitches:
        if p.get("bucket") == "bucket_1_solved_s1":
            bucket_counts["bucket_1_solved_s1"] += 1
            bucket_by_cat["bucket_1_solved_s1"][p["category"]] += 1
            continue

        info = build_live_info[p["cast_id"]]
        cand_id = p.get("candidate_id")
        is_pure_flavor = bool(p.get("pure_flavor"))
        is_multi_build_cand = cand_id is not None and (
            len(cand_distinct_builds[cand_id]) >= 3
            or len(specs_by_id[cand_id]["anchor_ids"]) >= 3
        )
        has_mech = bool(MECHANICAL_SIGNAL_RX.search(p["text"]))

        # Bucket 2: True P0/P1 Build Unbrickers (Still Broken Post-Sprint-1)
        if info["is_broken"] and not is_pure_flavor and (cand_id is not None or (info["p0_count"] > 0 or info["is_trap"]) and has_mech):
            p["bucket"] = "bucket_2_p0_p1_unbrickers"
            bucket_counts["bucket_2_p0_p1_unbrickers"] += 1
            bucket_by_cat["bucket_2_p0_p1_unbrickers"][p["category"]] += 1
            if info["p0_count"] > 0:
                bucket2_subcounts["on_p0_builds"] += 1
            elif info["is_trap"]:
                bucket2_subcounts["on_trap_non_p0_builds"] += 1
            else:
                bucket2_subcounts["on_p1_builds"] += 1
        # Bucket 3: Multi-Build Archetype Unlockers (>=3 builds or Flagship Heroines/Sect Heads)
        elif (not is_pure_flavor) and (
            is_multi_build_cand
            or (info["is_flagship"] and has_mech)
        ):
            p["bucket"] = "bucket_3_multi_build_archetypes"
            bucket_counts["bucket_3_multi_build_archetypes"] += 1
            bucket_by_cat["bucket_3_multi_build_archetypes"][p["category"]] += 1
            if is_multi_build_cand:
                bucket3_subcounts["matched_multi_build_candidate"] += 1
            else:
                bucket3_subcounts["flagship_heroine_or_sect_head_mechanic"] += 1
        # Bucket 4: One-Off Flavor Icebox
        else:
            p["bucket"] = "bucket_4_one_off_flavor_icebox"
            bucket_counts["bucket_4_one_off_flavor_icebox"] += 1
            bucket_by_cat["bucket_4_one_off_flavor_icebox"][p["category"]] += 1
            if is_pure_flavor:
                bucket4_subcounts["pure_lore_quest_audio_flavor"] += 1
            elif info["is_healthy"]:
                bucket4_subcounts["single_build_flavor_on_healthy_build"] += 1
            elif info["v3_mimic_tier"] == "partial":
                bucket4_subcounts["single_build_flavor_on_partial_0p0_build"] += 1
            else:
                bucket4_subcounts["unmatched_one_off_flavor_on_p1_or_trap"] += 1

    # Verify strict mutual exclusivity summing to 10,200
    assert sum(bucket_counts.values()) == len(all_pitches), (
        f"Bucket sum mismatch: {sum(bucket_counts.values())} != {len(all_pitches)}"
    )

    # Assemble the 5-Batch Candidate Pack (Buckets 2 + 3 deduplicated)
    candidates_out: list[dict[str, Any]] = []
    batch_counts: Counter[str] = Counter()

    for sp in specs:
        cid_key = sp["id"]
        matched_rows = [
            p for p in cand_pitch_rows.get(cid_key, [])
            if p["bucket"] in ("bucket_2_p0_p1_unbrickers", "bucket_3_multi_build_archetypes")
        ]
        pitch_cast_ids = {p["cast_id"] for p in matched_rows}

        # Live linter-verified cast IDs directly targeted by this candidate
        linter_cast_ids: set[str] = set()
        for lr in sp.get("linter_rules") or ():
            linter_cast_ids.update(rule_to_rev_builds.get(lr, set()))

        # Anchor cast IDs for explicitly scoped content packs (Heroine waves, Missing Beasts, etc.)
        anchor_in_rev = {a for a in (sp.get("anchor_ids") or ()) if a in build_live_info}
        all_matched_ids = sorted(pitch_cast_ids | linter_cast_ids | anchor_in_rev)

        # Compute live post-Sprint-1 unbrick metrics over matched builds
        unbricked_ids = [
            c for c in all_matched_ids if build_live_info[c]["is_broken"]
        ]
        # Prioritize P0 -> trap -> P1 -> lowest v3_craft_score for deterministic sample_unbricked_ids
        unbricked_sorted = sorted(
            unbricked_ids,
            key=lambda c: (
                0 if build_live_info[c]["p0_count"] > 0 else (1 if build_live_info[c]["is_trap"] else 2),
                build_live_info[c]["v3_craft_score"],
                c,
            ),
        )
        trap_ids = [c for c in all_matched_ids if build_live_info[c]["is_trap"]]
        p0_ids = [c for c in all_matched_ids if build_live_info[c]["p0_count"] > 0]

        # Select 2-3 crisp verbatim short quotes from compiled_reviews.json (prefer distinct cast_ids & broken builds)
        quote_pool = sorted(
            matched_rows,
            key=lambda p: (
                0 if p["cast_id"] in anchor_in_rev else 1,
                0 if build_live_info[p["cast_id"]]["p0_count"] > 0 else (1 if build_live_info[p["cast_id"]]["is_broken"] else 2),
                p["cast_id"],
                p["advisor"],
                p["idx"],
            ),
        )
        sample_pitches: list[str] = []
        seen_quote_casts: set[str] = set()
        for qp in quote_pool:
            if qp["cast_id"] in seen_quote_casts and len(quote_pool) >= 3:
                continue
            seen_quote_casts.add(qp["cast_id"])
            sample_pitches.append(f"[{qp['cast_id']} | {qp['advisor']}] {_clean_quote(qp['text'])}")
            if len(sample_pitches) >= 3:
                break
        # Fallback if a very specific linter candidate (e.g. D4/E4/E8) had <2 primary-matched rows
        if len(sample_pitches) < 2:
            fallback_rows = [
                p for p in all_pitches
                if p["cast_id"] in (anchor_in_rev | linter_cast_ids)
                and p["category"] in sp["categories"]
                and sp["match_rx"].search(p["text"])
            ]
            for qp in sorted(fallback_rows, key=lambda p: (p["cast_id"], p["advisor"], p["idx"])):
                qstr = f"[{qp['cast_id']} | {qp['advisor']}] {_clean_quote(qp['text'])}"
                if qstr not in sample_pitches:
                    sample_pitches.append(qstr)
                if len(sample_pitches) >= 3:
                    break

        entry: dict[str, Any] = {
            "id": cid_key,
            "batch": sp["batch"],
            "name_en": sp["name_en"],
            "name_hv": sp["name_hv"],
            "enables_summary": sp["enables_summary"],
            "raw_pitch_count": len(matched_rows),
            "pitch_matched_cast_count": len(pitch_cast_ids),
            "matching_cast_ids": all_matched_ids,
            "post_s1_p0_count": len(p0_ids),
            "post_s1_p0_p1_unbricked_count": len(unbricked_ids),
            "sample_unbricked_ids": unbricked_sorted[:6],
            "post_s1_trap_count": len(trap_ids),
            "sample_pitches": sample_pitches,
            "provisional_reuse": sp["provisional_reuse"],
            "provisional_layer": sp["provisional_layer"],
        }
        if sp.get("sprint1_overlap"):
            entry["sprint1_overlap_note"] = sp["sprint1_overlap"]

        candidates_out.append(entry)
        batch_counts[sp["batch"]] += 1

    # Live post-Sprint-1 summary stats (502 reviewed + 1,833 living)
    rev_tier_counts = Counter(build_live_info[c]["v3_mimic_tier"] for c in build_live_info)
    living_tier_counts = Counter(m.get("v3_mimic_tier") for m in living_metrics.values())
    rev_rule_counts = Counter()
    living_rule_counts = Counter()
    for cid, m in rev_metrics.items():
        for w in m.get("preflight_warnings") or []:
            rev_rule_counts[f"{w['severity']}:{w['rule_id']}"] += 1
    for cid, m in living_metrics.items():
        for w in m.get("preflight_warnings") or []:
            living_rule_counts[f"{w['severity']}:{w['rule_id']}"] += 1

    # Top Bucket 4 icebox categories for transparent archiving
    icebox_pitches = [p for p in all_pitches if p["bucket"] == "bucket_4_one_off_flavor_icebox"]
    icebox_by_advisor = Counter(p["advisor"] for p in icebox_pitches)
    icebox_by_category = Counter(p["category"] for p in icebox_pitches)
    icebox_sample = [
        f"[{p['cast_id']} | {p['advisor']} | {p['category']}] {_clean_quote(p['text'], 135)}"
        for p in icebox_pitches[:12]
    ]

    result: dict[str, Any] = {
        "schema_version": 1,
        "source_corpus": {
            "compiled_reviews_path": str(COMPILED_REVIEWS_REL).replace("\\", "/"),
            "reviewed_builds_count": len(builds),
            "living_builds_count": len(living_metrics),
            "total_pitches": len(all_pitches),
            "pitches_by_category": {
                cat: sum(1 for p in all_pitches if p["category"] == cat)
                for cat in ("new_arts_or_wards", "new_items_or_sets", "new_effects_or_systems")
            },
        },
        "live_post_sprint1_state": {
            "reviewed_502": {
                "v3_mimic_tiers": dict(sorted(rev_tier_counts.items())),
                "p0_builds": sum(1 for v in build_live_info.values() if v["p0_count"] > 0),
                "p1_builds": sum(1 for v in build_live_info.values() if v["p1_count"] > 0),
                "p0_or_p1_or_trap_builds": sum(1 for v in build_live_info.values() if v["is_broken"]),
                "healthy_0p0_builds": sum(1 for v in build_live_info.values() if v["is_healthy"]),
                "wards_count_zero": sum(1 for v in build_live_info.values() if v["wards_count"] == 0),
                "reserve_arts_count_zero": sum(1 for v in build_live_info.values() if v["reserve_arts_count"] == 0),
                "heroines_total": sum(1 for v in build_live_info.values() if v["is_heroine"]),
                "heroines_generic_gear": sum(1 for v in build_live_info.values() if v["is_heroine"] and v["named_gear_count"] == 0),
                "p0_engine_system_gaps": sorted(p0_eng_gap_builds, key=lambda x: x["cast_id"]),
                "warnings_by_rule": dict(sorted(rev_rule_counts.items())),
            },
            "living_1833": {
                "v3_mimic_tiers": dict(sorted(living_tier_counts.items())),
                "p0_builds": sum(1 for m in living_metrics.values() if (m.get("p0_count") or 0) > 0),
                "p1_builds": sum(1 for m in living_metrics.values() if (m.get("p1_count") or 0) > 0),
                "p0_or_p1_or_trap_builds": sum(
                    1 for m in living_metrics.values()
                    if (m.get("p0_count") or 0) > 0 or (m.get("p1_count") or 0) > 0 or m.get("v3_mimic_tier") == "trap"
                ),
                "wards_count_zero": sum(1 for m in living_metrics.values() if int(m.get("wards_count") or 0) == 0),
                "reserve_arts_count_zero": sum(1 for m in living_metrics.values() if int(m.get("reserve_arts_count") or 0) == 0),
                "warnings_by_rule": dict(sorted(living_rule_counts.items())),
            },
        },
        "four_bucket_breakdown": {
            "total_pitches": len(all_pitches),
            "bucket_1_solved_s1": {
                "count": bucket_counts["bucket_1_solved_s1"],
                "pct": round(100.0 * bucket_counts["bucket_1_solved_s1"] / len(all_pitches), 2),
                "by_category": dict(sorted(bucket_by_cat["bucket_1_solved_s1"].items())),
                "by_sprint1_slice": dict(sorted(s1_by_slice.items())),
                "by_rule": dict(sorted(s1_by_rule.items())),
            },
            "bucket_2_p0_p1_unbrickers": {
                "count": bucket_counts["bucket_2_p0_p1_unbrickers"],
                "pct": round(100.0 * bucket_counts["bucket_2_p0_p1_unbrickers"] / len(all_pitches), 2),
                "by_category": dict(sorted(bucket_by_cat["bucket_2_p0_p1_unbrickers"].items())),
                "subcounts": dict(sorted(bucket2_subcounts.items())),
            },
            "bucket_3_multi_build_archetypes": {
                "count": bucket_counts["bucket_3_multi_build_archetypes"],
                "pct": round(100.0 * bucket_counts["bucket_3_multi_build_archetypes"] / len(all_pitches), 2),
                "by_category": dict(sorted(bucket_by_cat["bucket_3_multi_build_archetypes"].items())),
                "subcounts": dict(sorted(bucket3_subcounts.items())),
            },
            "bucket_4_one_off_flavor_icebox": {
                "count": bucket_counts["bucket_4_one_off_flavor_icebox"],
                "pct": round(100.0 * bucket_counts["bucket_4_one_off_flavor_icebox"] / len(all_pitches), 2),
                "by_category": dict(sorted(icebox_by_category.items())),
                "by_advisor": dict(sorted(icebox_by_advisor.items())),
                "subcounts": dict(sorted(bucket4_subcounts.items())),
                "sample_archived_pitches": icebox_sample,
            },
        },
        "batch_summary": {
            "total_candidates": len(candidates_out),
            "counts_by_batch": {b: batch_counts[b] for b in ("A", "B", "C", "D", "E")},
            "raw_pitches_attributed_to_candidates": sum(c["raw_pitch_count"] for c in candidates_out),
        },
        "candidates": candidates_out,
    }
    return result


# ---------------------------------------------------------------------------
# Markdown Report Generator
# ---------------------------------------------------------------------------
BATCH_HEADERS: dict[str, tuple[str, str]] = {
    "A": (
        "Batch A — Wards & Reserve Arts",
        "Filling the `494 / 502` zero-ward and `496 / 502` zero-reserve void across Drain, Cast, Reactive, `t=0` Anchor, Element, Soul, Music, Alchemy, Formation, Blood, and Companion wards & reserves.",
    ),
    "B": (
        "Batch B — Active Arts, Weapon Loops & Missing Tag Kits",
        "Unbricking live post-Sprint-1 `LINT-B04`, `LINT-B05`, `LINT-B07`, `LINT-B17`, `LINT-B19`, `LINT-B21`, `LINT-B22`, and `LINT-B25` failures plus missing weapon/tag loops.",
    ),
    "C": (
        "Batch C — Build-Around Keystones (`Upside + Closes`)",
        "All `20` Part-B Keystones (`B1–B20`, with explicit Sprint 1 partial-overlap flags on `B1`/`B15`/`B20` for keep-vs-cut debate) plus `2` mined multi-build Keystones from `compiled_reviews.json`.",
    ),
    "D": (
        "Batch D — Heroine Signature Relics, Missing Spirit Beasts, Blank Relics & De-Cloning Sets",
        "Heroine Wave 1 (`8`) & Wave 2 (`14`), the `10` Missing Bonded Spirit Beasts (`LINT-B08`), the `27` Standalone Effectless Named Relics + `tree:7790` (`LINT-B13`), `SYS-A11`/`A12` set systems, Humble Artisan bases, Sect De-Cloning sets, and Combat Pill Belt items.",
    ),
    "E": (
        "Batch E — Remaining Engine Primitives & Tier 4 In-Game Godot UI/HUD Upgrades",
        "Remaining Part-A engine hooks (`SYS-A04`, `SYS-A09`, `SYS-A10`), the last `2` live `P0 ENGINE_SYSTEM_GAP`s (`on_thu_dang`/`yen_thinh_dang`), `LINT-B12`/`LINT-B23` engine gaps, and all `10` Tier 4 Pre-Flight Sheet & Live Combat HUD upgrades (`UI #1–#10`).",
    ),
}


def render_markdown(data: dict[str, Any]) -> str:
    """Render deterministic Markdown report ready for the 4-chair /swarm."""
    sc = data["source_corpus"]
    live502 = data["live_post_sprint1_state"]["reviewed_502"]
    live1833 = data["live_post_sprint1_state"]["living_1833"]
    fb = data["four_bucket_breakdown"]
    bs = data["batch_summary"]
    cands = data["candidates"]

    b1 = fb["bucket_1_solved_s1"]
    b2 = fb["bucket_2_p0_p1_unbrickers"]
    b3 = fb["bucket_3_multi_build_archetypes"]
    b4 = fb["bucket_4_one_off_flavor_icebox"]

    lines: list[str] = [
        "# Post-Sprint-1 Build-Enabler Triage Funnel & 5-Batch Candidate Pack",
        "",
        "> **Generated Deterministically By:** `python -I tools/design/world/triage_wishlist_funnel.py --write`  ",
        "> **Machine-Readable Pack:** [`triage_candidates.json`](triage_candidates.json)  ",
        f"> **Live Post-Sprint-1 Scope:** `{sc['reviewed_builds_count']}` Handcrafted Reviewed Builds (`{sc['total_pitches']:,}` advisor pitches) + `{sc['living_builds_count']:,}` Living Builds evaluated live via `assign_build_levels.py` & `lint_compiled_builds.py` (`LINT-B01..B25`).",
        "",
        "---",
        "",
        "## 1. Live Post-Sprint-1 Baseline Reality (NOT Pre-Sprint-1)",
        "",
        "| Cohort | Total | `apex` | `high` | `solid` | `partial` | `trap` | Live `P0` Builds | Live `P1` Builds | `P0 / P1 / trap` | `0`-Ward | `0`-Reserve |",
        "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
        (
            f"| **Reviewed Handcrafted** | **{sc['reviewed_builds_count']}** "
            f"| {live502['v3_mimic_tiers'].get('apex', 0)} "
            f"| {live502['v3_mimic_tiers'].get('high', 0)} "
            f"| {live502['v3_mimic_tiers'].get('solid', 0)} "
            f"| {live502['v3_mimic_tiers'].get('partial', 0)} "
            f"| {live502['v3_mimic_tiers'].get('trap', 0)} "
            f"| **{live502['p0_builds']}** "
            f"| **{live502['p1_builds']}** "
            f"| **{live502['p0_or_p1_or_trap_builds']}** "
            f"| {live502['wards_count_zero']} "
            f"| {live502['reserve_arts_count_zero']} |"
        ),
        (
            f"| **All Living Builds** | **{sc['living_builds_count']:,}** "
            f"| {live1833['v3_mimic_tiers'].get('apex', 0)} "
            f"| {live1833['v3_mimic_tiers'].get('high', 0)} "
            f"| {live1833['v3_mimic_tiers'].get('solid', 0)} "
            f"| {live1833['v3_mimic_tiers'].get('partial', 0)} "
            f"| {live1833['v3_mimic_tiers'].get('trap', 0)} "
            f"| **{live1833['p0_builds']}** "
            f"| **{live1833['p1_builds']}** "
            f"| **{live1833['p0_or_p1_or_trap_builds']}** "
            f"| {live1833['wards_count_zero']:,} "
            f"| {live1833['reserve_arts_count_zero']:,} |"
        ),
        "",
        f"- **Remaining Live `P0 ENGINE_SYSTEM_GAP`s (`{len(live502['p0_engine_system_gaps'])}`):** "
        + ", ".join(
            f"`{g['cast_id']}` (`{g['rule_id']}`: {g['message_en']})"
            for g in live502["p0_engine_system_gaps"]
        ),
        f"- **Heroines Still in Generic Gear (`named_gear == 0`):** `{live502['heroines_generic_gear']} / {live502['heroines_total']}`.",
        "",
        "---",
        "",
        "## 2. Exact 4-Bucket Breakdown (Mutually Exclusive, Sum = `10,200`)",
        "",
        "| Bucket | Pitches | Share | `new_arts_or_wards` | `new_items_or_sets` | `new_effects_or_systems` | Disposition |",
        "|---|---:|---:|---:|---:|---:|---|",
        (
            f"| **Bucket 1 — Solved by Sprint 1 (Archived)** | **{b1['count']:,}** | {b1['pct']:.2f}% "
            f"| {b1['by_category'].get('new_arts_or_wards', 0):,} "
            f"| {b1['by_category'].get('new_items_or_sets', 0):,} "
            f"| {b1['by_category'].get('new_effects_or_systems', 0):,} "
            f"| Archived (shipped in `98ad1c22c`: `0.1–0.6` + `+Q`) |"
        ),
        (
            f"| **Bucket 2 — True `P0/P1` Build Unbrickers** | **{b2['count']:,}** | {b2['pct']:.2f}% "
            f"| {b2['by_category'].get('new_arts_or_wards', 0):,} "
            f"| {b2['by_category'].get('new_items_or_sets', 0):,} "
            f"| {b2['by_category'].get('new_effects_or_systems', 0):,} "
            f"| Deduplicated into **Batches A–E** (live `P0`/`P1`/`trap` builds) |"
        ),
        (
            f"| **Bucket 3 — Multi-Build Archetype Unlockers** | **{b3['count']:,}** | {b3['pct']:.2f}% "
            f"| {b3['by_category'].get('new_arts_or_wards', 0):,} "
            f"| {b3['by_category'].get('new_items_or_sets', 0):,} "
            f"| {b3['by_category'].get('new_effects_or_systems', 0):,} "
            f"| Deduplicated into **Batches A–E** (`>= 3` builds or Flagships) |"
        ),
        (
            f"| **Bucket 4 — One-Off Flavor Icebox** | **{b4['count']:,}** | {b4['pct']:.2f}% "
            f"| {b4['by_category'].get('new_arts_or_wards', 0):,} "
            f"| {b4['by_category'].get('new_items_or_sets', 0):,} "
            f"| {b4['by_category'].get('new_effects_or_systems', 0):,} "
            f"| Archived cleanly in Icebox (healthy/single-NPC flavor) |"
        ),
        (
            f"| **TOTAL** | **{fb['total_pitches']:,}** | **100.00%** "
            f"| **{sc['pitches_by_category']['new_arts_or_wards']:,}** "
            f"| **{sc['pitches_by_category']['new_items_or_sets']:,}** "
            f"| **{sc['pitches_by_category']['new_effects_or_systems']:,}** "
            f"| Exact sum verified (`B1 + B2 + B3 + B4 = 10,200`) |"
        ),
        "",
        "### Bucket Sub-Breakdowns",
        "- **Bucket 1 by Sprint 1 Slice:** "
        + " · ".join(f"`{k}`: `{v}`" for k, v in b1["by_sprint1_slice"].items()),
        "- **Bucket 2 by Post-S1 Defect Tier:** "
        + " · ".join(f"`{k}`: `{v:,}`" for k, v in b2["subcounts"].items()),
        "- **Bucket 3 by Qualification Path:** "
        + " · ".join(f"`{k}`: `{v:,}`" for k, v in b3["subcounts"].items()),
        "- **Bucket 4 Icebox Sub-Breakdown:** "
        + " · ".join(f"`{k}`: `{v:,}`" for k, v in b4["subcounts"].items()),
        "",
        "---",
        "",
        f"## 3. Raw 5-Batch Candidate Pack Summary (`{bs['total_candidates']}` Candidates Ready for 4-Chair `/swarm`)",
        "",
        "| Batch | Domain | Candidates | Attributed Pitches |",
        "|:---:|---|---:|---:|",
    ]

    for bcode in ("A", "B", "C", "D", "E"):
        b_cands = [c for c in cands if c["batch"] == bcode]
        b_pitches = sum(c["raw_pitch_count"] for c in b_cands)
        lines.append(
            f"| **Batch {bcode}** | {BATCH_HEADERS[bcode][0].split(' — ', 1)[1]} "
            f"| **{len(b_cands)}** | {b_pitches:,} |"
        )
    lines.append(
        f"| **TOTAL** | **All 5 Triage Batches (`A–E`)** | **{bs['total_candidates']}** | **{bs['raw_pitches_attributed_to_candidates']:,}** |"
    )
    lines.append("")

    # Render each batch table
    for bcode in ("A", "B", "C", "D", "E"):
        title, desc = BATCH_HEADERS[bcode]
        b_cands = [c for c in cands if c["batch"] == bcode]
        lines.extend(
            [
                "---",
                "",
                f"## {title} (`{len(b_cands)}` Candidates)",
                "",
                desc,
                "",
                "| ID | Candidate (EN / HV) | Raw Pitches | Matched Builds | Post-S1 `P0/P1/trap` Unbricked | Post-S1 `trap` | Sample Unbricked `cast_id`s | Reuse | Layer |",
                "|:---:|---|---:|---:|---:|---:|---|:---:|:---:|",
            ]
        )
        for c in b_cands:
            unb = ", ".join(f"`{x}`" for x in c["sample_unbricked_ids"][:4]) or "—"
            lines.append(
                f"| **{c['id']}** | **{c['name_en']}** (*{c['name_hv']}*) "
                f"| {c['raw_pitch_count']:,} "
                f"| {len(c['matching_cast_ids'])} "
                f"| **{c['post_s1_p0_p1_unbricked_count']}** "
                f"| {c['post_s1_trap_count']} "
                f"| {unb} "
                f"| `{c['provisional_reuse']}` "
                f"| `{c['provisional_layer']}` |"
            )
        lines.append("")
        if bcode == "C":
            lines.extend(
                [
                    "> **Sprint 1 Partial-Overlap Flags for Swarm Debate (Batch C):**",
                    "> - **`C1` (`B1` Balanced Scales):** Sprint 1 (`0.2`) already exempted *rolled common weapon pokes* from resetting counters; swarm must decide **Keep-as-Keystone** (protects against authored non-Metal wipes `LINT-B17` + grants `+10%`/cycle scaling) vs **Cut/Merge**.",
                    "> - **`C15` (`B15` Mokou's Furnace):** Sprint 1 (`0.3`) already shipped base *self-debuff resist bypass*; swarm must decide **Keep-as-Keystone** (`-50%` self-Burn damage + Fire leech/pen + overcapped Fire-res transfer) vs **Cut/Fold into Relic**.",
                    "> - **`C20` (`B20` Sound of Silence):** Sprint 1 (`0.3`) already shipped base *Held Rest charge banking*; swarm must decide **Keep-as-Keystone** (ward preservation + `40%` DR + `+40% MORE`/sec Force/Soul nuke) vs **Cut**.",
                    "",
                ]
            )

    lines.extend(
        [
            "---",
            "",
            "## 4. Bucket 4 — One-Off Flavor Icebox Summary",
            "",
            f"All **`{b4['count']:,}`** archived pitches remain preserved inside `compiled_reviews.json` (zero data lost). Distribution by advisor: "
            + " · ".join(f"`{k}`: `{v:,}`" for k, v in b4["by_advisor"].items())
            + ".",
            "",
            "Representative Icebox samples:",
        ]
    )
    for sq in b4["sample_archived_pitches"][:8]:
        lines.append(f"- {sq}")
    lines.append("")

    return "\n".join(lines)


# ---------------------------------------------------------------------------
# CLI Entrypoint
# ---------------------------------------------------------------------------
def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Deterministic Post-Sprint-1 4-Bucket Build-Enabler Funnel & 5-Batch Triage Pack."
    )
    parser.add_argument("--write", action="store_true", help="Write JSON and Markdown artifacts.")
    parser.add_argument("--check", action="store_true", help="Verify on-disk artifacts match byte-for-byte.")
    parser.add_argument("--audit", action="store_true", help="Print bucket & batch audit summary to stdout.")
    args = parser.parse_args(argv)

    if not (args.write or args.check or args.audit):
        args.audit = True

    data = run_funnel(REPO_ROOT)
    json_text = json.dumps(data, ensure_ascii=False, indent=2) + "\n"
    md_text = render_markdown(data)

    json_path = REPO_ROOT / CANDIDATES_JSON_REL
    md_path = REPO_ROOT / FUNNEL_MD_REL

    if args.write:
        json_path.parent.mkdir(parents=True, exist_ok=True)
        json_path.write_text(json_text, encoding="utf-8", newline="\n")
        md_path.write_text(md_text, encoding="utf-8", newline="\n")
        print(f"Wrote {json_path.relative_to(REPO_ROOT)}")
        print(f"Wrote {md_path.relative_to(REPO_ROOT)}")

    if args.audit or args.write:
        fb = data["four_bucket_breakdown"]
        bs = data["batch_summary"]
        print(
            f"4-Bucket Breakdown (Total={fb['total_pitches']}): "
            f"B1={fb['bucket_1_solved_s1']['count']}, "
            f"B2={fb['bucket_2_p0_p1_unbrickers']['count']}, "
            f"B3={fb['bucket_3_multi_build_archetypes']['count']}, "
            f"B4={fb['bucket_4_one_off_flavor_icebox']['count']}"
        )
        print(
            f"Candidates ({bs['total_candidates']}): "
            + ", ".join(f"{k}={v}" for k, v in bs["counts_by_batch"].items())
        )

    if args.check:
        mismatches: list[str] = []
        for label, path, expected in (
            ("triage_candidates.json", json_path, json_text),
            ("POST-SPRINT1-TRIAGE-FUNNEL.md", md_path, md_text),
        ):
            if not path.is_file():
                mismatches.append(f"MISSING: {label}")
            else:
                actual = path.read_text(encoding="utf-8")
                if actual != expected:
                    mismatches.append(f"DIFF: {label} (actual={len(actual)} chars, expected={len(expected)} chars)")
        if mismatches:
            for msg in mismatches:
                print(f"CHECK FAIL: {msg}", file=sys.stderr)
            return 1
        print("CHECK PASS: triage_candidates.json and POST-SPRINT1-TRIAGE-FUNNEL.md match deterministically.")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
