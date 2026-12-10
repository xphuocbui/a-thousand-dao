#!/usr/bin/env python3
"""Deterministic static CI linter (LINT-B01..B25) for compiled character builds.

Implements all 25 Roundtable-ratified rules (v3.1) as pure functions over
``assets/data/*.json`` + compiled per-character build context, emitting the
Unified Sheet Pre-Flight Warning JSON payload shared by CI scoring
(``assign_build_levels.py`` Pass 3 / v3.1) and the in-game Godot Build Sheet UI.

Rule severity classes:
  - ``P0``    : Hard build trap (``blocks_mimic = True``, caps Craft <= 4.8 or <= 3.5 for B22).
  - ``P1``    : Minor warning / engine gap (``blocks_mimic = False``, smooth deduction, never trap
                unless optional ``cast_sim_telemetry.json`` triggers P0 escalation).
  - ``BADGE`` : Stature / progression / QA telemetry badge (``blocks_mimic = False``, 0 Craft penalty).

Mandatory ``fix_layer`` classification:
  - ``BUILD_AUTHOR_BUG``  : Fixable on the individual character build / item / tree.
  - ``ENGINE_SYSTEM_GAP`` : Rooted in shared engine/schema/balance systems (SYS-A01..A14).

CLI flags:
  --selftest        Run built-in deterministic rule self-tests (exit 0 on pass).
  --report          Print full cast lint summary grouped by fix_layer, severity, and rule_id.
  --check           Run full static check across world_history.json (add --fail-on-p0 to gate CI).
  --json <path>     Write Unified Sheet Pre-Flight Warning JSON for all authored builds.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
SIM_TELEMETRY_REL = Path("assets/data/cast_sim_telemetry.json")

# Canonical tag normalization matching combat_engine.json + stat_sheet.gd + assign_build_levels.py
TAG_CANON: dict[str, str] = {
    "phys": "physical",
    "physical": "physical",
    "kim": "metal",
    "metal": "metal",
    "moc": "wood",
    "wood": "wood",
    "thuy": "water",
    "water": "water",
    "hoa": "fire",
    "fire": "fire",
    "tho": "earth",
    "earth": "earth",
    "phong": "wind",
    "wind": "wind",
    "huyet": "blood",
    "blood": "blood",
    "hu_khong": "void",
    "void": "void",
    "loi": "thunder",
    "thunder": "thunder",
    "lightning": "thunder",
    "am": "dark",
    "dark": "dark",
    "darkness": "dark",
    "shadow": "dark",
    "hon_don": "chaos",
    "chaos": "chaos",
    "quang": "light",
    "light": "light",
    "bang": "ice",
    "ice": "ice",
    "cold": "ice",
    "frost": "ice",
    "summon": "companion",
    "companion": "companion",
    "creature": "companion",
    "ward": "guard",
    "guard": "guard",
    "sabre": "saber",
    "saber": "saber",
}

VARIANT_KEY_BY_CANON: dict[str, str] = {
    "thunder": "loi",
    "loi": "loi",
    "lightning": "loi",
    "light": "quang",
    "quang": "quang",
    "ice": "bang",
    "bang": "bang",
    "cold": "bang",
    "frost": "bang",
    "dark": "am",
    "am": "am",
    "wind": "phong",
    "phong": "phong",
}

WEAPON_BASE_FAMILY_TAG: dict[str, str] = {
    "phien": "fan",
    "cham": "needle",
    "kiem": "sword",
    "phi_kiem": "sword",
    "dao": "saber",
    "truong": "pole",
    "loi_truong": "pole",
    "phu": "axe",
    "cung": "bow",
    "thuong": "spear",
    "con": "staff",
    "cam": "song",
    "chung": "bell",
    "chuong": "bell",
    "an": "seal",
    "phu_luc": "talisman",
    "ban_tinh": "coin",
    "but_long": "brush",
    "quat_so": "fan",
    "chuong_rong": "bell",
    "bua_ren": "hammer",
    "keo_cat": "cut",
    "sao_do": "staff",
}

DT_TO_EL: dict[str, str] = {
    "fire": "fire",
    "cold": "water",
    "lightning": "thunder",
    "force": "wind",
    "chaos": "wood",
    "light": "light",
}

SPECIFIC_FORM_TAGS: frozenset[str] = frozenset(
    {
        "needle",
        "fan",
        "sword",
        "saber",
        "seal",
        "pole",
        "sail",
        "song",
        "talisman",
        "bow",
        "spear",
        "fist",
        "palm",
        "escape",
        "field",
        "flag",
        "curse",
        "drain",
        "pipe",
        "coin",
        "formation",
        "bird",
        "crane",
        "steam",
    }
)

COEXISTING_STANCE_IDS: frozenset[str] = frozenset(
    {
        "the-pot-is-finished",
        "rooted-form",
        "haze-field",
        "pine-against-the-wind",
        "deep-winter-form",
        "eighth-month-snow",
    }
)


def _states_can_coexist(s1: dict[str, Any], s2: dict[str, Any]) -> bool:
    """Mirror C++ StateDef::can_coexist_with (effect_runner.hpp)."""
    g1 = str(s1.get("stance_group") or "").strip()
    g2 = str(s2.get("stance_group") or "").strip()
    if g1 and g2 and g1 == g2:
        return False
    cw1_raw = s1.get("coexists_with")
    cw2_raw = s2.get("coexists_with")
    if cw1_raw in ("*", True) or cw2_raw in ("*", True):
        return True
    id1 = str(s1.get("id") or "")
    id2 = str(s2.get("id") or "")
    cw1 = (
        {str(x) for x in cw1_raw}
        if isinstance(cw1_raw, list)
        else ({str(cw1_raw)} if isinstance(cw1_raw, str) and cw1_raw else set())
    )
    cw2 = (
        {str(x) for x in cw2_raw}
        if isinstance(cw2_raw, list)
        else ({str(cw2_raw)} if isinstance(cw2_raw, str) and cw2_raw else set())
    )
    if (id2 and id2 in cw1) or (id1 and id1 in cw2):
        return True
    if g1 and g2 and g1 != g2:
        return True
    return False


def _has_protect_counter(held_effect_names: list[str], effects_lib: dict[str, Any]) -> bool:
    """Return True if any active effect record grants protect_counter > 0 (C++ MK_PROTECT_COUNTER)."""
    for ename in held_effect_names:
        edef = effects_lib.get(ename)
        if not isinstance(edef, dict):
            continue
        for rec in edef.get("records") or []:
            if not isinstance(rec, dict):
                continue
            for act in rec.get("do") or []:
                if not isinstance(act, dict):
                    continue
                mod = act.get("mod")
                if isinstance(mod, dict) and float(mod.get("protect_counter") or 0.0) > 0.0:
                    return True
    return False

ONCE_PER_FIGHT_ART_IDS: frozenset[str] = frozenset({"opened-granary"})

# Known locked-payoff stack families: (buildup_art_id_or_tag, payoff_art_id, canon_id)
LOCKED_PAYOFF_PAIRS: tuple[tuple[str, str, str], ...] = (
    ("line-through-the-ice", "landing-the-fish", "ice-fishing-line"),
    ("a-bite-on-the-line", "landing-the-fish", "ice-fishing-line"),
    ("silk-knot", "burning-thread", "five-colour-thread"),
)

# Ward-specific stat keys that do nothing without a ward or ward-tagged art
WARD_BONUS_STATS: frozenset[str] = frozenset(
    {
        "ward_bill_pct",
        "cast_ward_duration",
        "cast_ward_duration_pct",
        "ward_strength_pct",
        "ward_drain_pct",
    }
)

DEFENSIVE_SCOPED_STATS: frozenset[str] = frozenset(
    {
        "resist_pct",
        "status_resist_pct",
        "damage_taken_pct",
        "evade_pct",
        "block_rating",
        "block_pct",
        "ward_resist_pct",
        "healing_taken_pct",
        "soul_res_pct",
        "timer_resist_pct",
    }
)


def canon_tag(tag: str) -> str:
    tl = str(tag).strip().lower()
    return TAG_CANON.get(tl, tl)


def expand_aliased_tags(tags_canon: set[str], cooldown: float = 0.0) -> set[str]:
    """0.1 Runtime tag aliasing: [saber]/[sabre] <-> [sword], and [heavy] <-> [slow] for >= 5.0s arts."""
    out = set(tags_canon)
    if "saber" in out or "sabre" in out:
        out.add("sword")
        out.add("saber")
    elif "sword" in out:
        out.add("saber")
    if cooldown >= 5.0 - 1e-9:
        if "heavy" in out:
            out.add("slow")
        if "slow" in out:
            out.add("heavy")
    return out


def _short_eff_name(raw: Any) -> str:
    if isinstance(raw, dict):
        raw = raw.get("name") or raw.get("id") or ""
    return str(raw or "").split(" (")[0].strip()


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def min_time_to_N_casts(n_casts: int, effective_cds: list[float]) -> float:
    """Compute the minimum elapsed time (seconds) from the 1st cast to the Nth cast.

    Assumes all matching arts are off cooldown at t = 0 and may fire at
    ``0, cd_i, 2*cd_i, ...``. Returns ``math.inf`` if no art can cast.
    """
    if n_casts <= 1:
        return 0.0 if effective_cds else math.inf
    valid_cds = [float(c) for c in effective_cds if c is not None and float(c) > 0.0]
    if not valid_cds:
        return math.inf
    stamps: list[float] = []
    for cd in valid_cds:
        for k in range(n_casts):
            stamps.append(k * cd)
    stamps.sort()
    if len(stamps) < n_casts:
        return math.inf
    return round(stamps[n_casts - 1], 4)


def make_warning(
    *,
    rule_id: str,
    severity: str,
    fix_layer: str,
    ui_widget: str,
    target_slot: str,
    culprit_ids: list[str],
    message_en: str,
    message_vi: str,
    badge: str = "",
) -> dict[str, Any]:
    """Build one Unified Sheet Pre-Flight Warning dict."""
    w: dict[str, Any] = {
        "rule_id": rule_id,
        "severity": severity,
        "fix_layer": fix_layer,
        "ui_widget": ui_widget,
        "target_slot": target_slot,
        "culprit_ids": list(culprit_ids),
        "message_en": message_en,
        "message_vi": message_vi,
        "blocks_mimic": severity == "P0",
    }
    if badge:
        w["badge"] = badge
    return w


def load_game_data(repo_root: Path | str | None = None) -> dict[str, Any]:
    """Load all static game data JSON files + optional sim telemetry sidecar."""
    root = Path(repo_root).resolve() if repo_root is not None else REPO_ROOT
    data_dir = root / "assets" / "data"

    wh = _load_json(data_dir / "world_history.json")
    cp = _load_json(data_dir / "items_cong_phap.json")
    inamed = _load_json(data_dir / "items_named.json")
    isets = _load_json(data_dir / "items_sets.json")
    ddm = _load_json(data_dir / "dao_do_map.json")
    dao = _load_json(data_dir / "dao.json")
    cd = _load_json(data_dir / "crafting_diagrams.json")
    cr = _load_json(data_dir / "cast_ratings.json")
    clib = _load_json(data_dir / "combat_library.json")
    ceng = _load_json(data_dir / "combat_engine.json")
    cfx = _load_json(data_dir / "combat_effects.json")
    traits_data = _load_json(data_dir / "traits.json")

    sim_path = root / SIM_TELEMETRY_REL
    sim_telemetry: dict[str, dict[str, Any]] = {}
    if sim_path.is_file():
        raw_sim = _load_json(sim_path)
        if isinstance(raw_sim, dict):
            sim_telemetry = raw_sim.get("entries") or raw_sim.get("builds") or raw_sim

    health_by_id: dict[str, dict[str, Any]] = {}
    for h in traits_data.get("health") or []:
        if isinstance(h, dict) and h.get("id"):
            health_by_id[str(h["id"])] = h

    talent_by_id: dict[str, dict[str, Any]] = {}
    for t in traits_data.get("talent") or []:
        if isinstance(t, dict) and t.get("id"):
            talent_by_id[str(t["id"])] = t

    people = wh.get("people") or []
    beasts = wh.get("beasts") or []

    sets_list = [s for s in (isets.get("sets") or []) if isinstance(s, dict)]
    piece_to_sets: dict[str, list[str]] = defaultdict(list)
    for st in sets_list:
        sid = str(st.get("id") or "")
        for pc in st.get("pieces") or []:
            piece_to_sets[str(pc)].append(sid)

    return {
        "repo_root": root,
        "wh": wh,
        "people": people,
        "beasts": beasts,
        "people_by_id": {p["key"]: p for p in people},
        "beasts_by_id": {b["key"]: b for b in beasts},
        "cast_builds": wh.get("cast_builds") or {},
        "cp_by_id": {
            str(t["id"]): t for t in (cp.get("templates") or []) if isinstance(t, dict) and t.get("id")
        },
        "named_by_id": {
            str(it["id"]): it for it in (inamed.get("named") or []) if isinstance(it, dict) and it.get("id")
        },
        "sets_list": sets_list,
        "sets_by_id": {str(s["id"]): s for s in sets_list if s.get("id")},
        "set_min_pieces": int((isets.get("constants") or {}).get("set_bonus_min_pieces", 2)),
        "piece_to_sets": dict(piece_to_sets),
        "nodes_by_id": {
            int(n["id"]): n
            for n in (ddm.get("nodes") or [])
            if isinstance(n, dict) and n.get("id") is not None
        },
        "valid_starts": {str(k) for k in (ddm.get("starts") or {})},
        "valid_way_ids": {
            str(w["id"]) for w in (dao.get("ways") or []) if isinstance(w, dict) and w.get("id")
        },
        "valid_diagram_ids": {
            str(dg["id"]) for dg in (cd.get("diagrams") or []) if isinstance(dg, dict) and dg.get("id")
        },
        "ratings_entries": cr.get("entries") or {},
        "arts_lib": clib.get("arts") or {},
        "lib_items": clib.get("items") or {},
        "lib_tech_effects": clib.get("tech_effects") or {},
        "bases_lib": clib.get("bases") or {},
        "ceng": ceng,
        "effects_lib": cfx.get("effects") or {},
        "health_by_id": health_by_id,
        "talent_by_id": talent_by_id,
        "sim_telemetry": sim_telemetry,
    }


def build_peer_clone_index(
    peer_rows: dict[str, dict[str, Any]],
) -> dict[str, dict[str, Any]]:
    """Detect LINT-B15 [CLONE_CLUSTER] memberships across living characters.

    Each entry in ``peer_rows`` needs:
      - ``sect`` (str)
      - ``is_heroine`` (bool)
      - ``non_rolled_art_ids`` (set[str] or list[str])
      - ``alive`` (bool)
      - ``has_build`` (bool)

    Predicate:
      - ``>= 3`` living same-sect peers with pairwise ``Jaccard(non_rolled_arts) >= 0.85``
      - OR ``>= 2`` living Heroines with ``Jaccard(non_rolled_arts) >= 0.80``
    """
    by_sect: dict[str, list[tuple[str, frozenset[str]]]] = defaultdict(list)
    heroines: list[tuple[str, frozenset[str]]] = []

    for cid, row in peer_rows.items():
        if not row.get("alive") or not row.get("has_build"):
            continue
        aset = frozenset(row.get("non_rolled_art_ids") or ())
        if len(aset) < 2:
            continue
        sect = str(row.get("sect") or "").strip()
        if sect:
            by_sect[sect].append((cid, aset))
        if row.get("is_heroine"):
            heroines.append((cid, aset))

    out: dict[str, dict[str, Any]] = {}

    def _jaccard(a: frozenset[str], b: frozenset[str]) -> float:
        union = len(a | b)
        return (len(a & b) / union) if union else 0.0

    # Same-sect >= 3 clusters
    for sect, members in by_sect.items():
        if len(members) < 3:
            continue
        adj: dict[str, set[str]] = defaultdict(set)
        for i in range(len(members)):
            ci, ai = members[i]
            for j in range(i + 1, len(members)):
                cj, aj = members[j]
                if _jaccard(ai, aj) >= 0.85:
                    adj[ci].add(cj)
                    adj[cj].add(ci)
        visited: set[str] = set()
        for ci, _ in members:
            if ci in visited or not adj.get(ci):
                continue
            comp: list[str] = []
            stack = [ci]
            visited.add(ci)
            while stack:
                cur = stack.pop()
                comp.append(cur)
                for nxt in adj.get(cur, ()):
                    if nxt not in visited:
                        visited.add(nxt)
                        stack.append(nxt)
            if len(comp) >= 3:
                comp_sorted = sorted(comp)
                for member_id in comp_sorted:
                    out[member_id] = {
                        "kind": "sect_cluster",
                        "sect": sect,
                        "cluster_size": len(comp_sorted),
                        "peers": [x for x in comp_sorted if x != member_id][:5],
                    }

    # Heroine >= 2 clusters
    for i in range(len(heroines)):
        ci, ai = heroines[i]
        for j in range(i + 1, len(heroines)):
            cj, aj = heroines[j]
            if _jaccard(ai, aj) >= 0.80:
                for member_id, peer_id in ((ci, cj), (cj, ci)):
                    if member_id not in out:
                        out[member_id] = {
                            "kind": "heroine_cluster",
                            "sect": str(peer_rows[member_id].get("sect") or ""),
                            "cluster_size": 2,
                            "peers": [peer_id],
                        }

    return out


def _collect_unscoped_stats(
    ctx: dict[str, Any],
    data: dict[str, Any],
) -> tuple[dict[str, float], dict[str, float], list[tuple[str, str, float, list[str]]]]:
    """Aggregate unscoped stats from tree, named gear, sets, tech passives, and traits.

    Returns ``(total_unscoped, tree_only_unscoped, scoped_detail_list)``.
    """
    nodes_by_id = data["nodes_by_id"]
    named_by_id = data["named_by_id"]
    sets_by_id = data["sets_by_id"]
    cp_by_id = data["cp_by_id"]
    health_by_id = data["health_by_id"]
    talent_by_id = data["talent_by_id"]

    total_unscoped: dict[str, float] = defaultdict(float)
    tree_unscoped: dict[str, float] = defaultdict(float)
    scoped_rows: list[tuple[str, str, float, list[str]]] = []

    for tid in ctx.get("valid_targets") or []:
        nd = nodes_by_id.get(tid) or {}
        for mod in nd.get("mods") or []:
            if not isinstance(mod, dict):
                continue
            sk = str(mod.get("stat") or "")
            val = float(mod.get("value") or 0.0)
            sc = [str(x) for x in (mod.get("scope") or [])]
            if sc:
                scoped_rows.append((f"tree:{tid}", sk, val, sc))
            else:
                total_unscoped[sk] += val
                tree_unscoped[sk] += val

    for nid in ctx.get("equipped_named_ids") or []:
        it = named_by_id.get(nid) or {}
        for mod in it.get("modifiers") or []:
            if not isinstance(mod, dict):
                continue
            sk = str(mod.get("key") or "")
            val = float(mod.get("value") or 0.0)
            sc = [str(x) for x in (mod.get("scope") or [])]
            if sc:
                scoped_rows.append((f"item:{nid}", sk, val, sc))
            else:
                total_unscoped[sk] += val

    eq_named_set = set(ctx.get("equipped_named_ids") or [])
    for sid in ctx.get("active_set_ids") or []:
        st = sets_by_id.get(sid) or {}
        pcs = st.get("pieces") or []
        matched = sum(1 for pc in pcs if pc in eq_named_set)
        for bn in st.get("bonuses") or []:
            if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched:
                for mod in bn.get("modifiers") or []:
                    if not isinstance(mod, dict):
                        continue
                    sk = str(mod.get("key") or "")
                    val = float(mod.get("value") or 0.0)
                    sc = [str(x) for x in (mod.get("scope") or [])]
                    if sc:
                        scoped_rows.append((f"set:{sid}", sk, val, sc))
                    else:
                        total_unscoped[sk] += val

    for tobj in ctx.get("all_tech_entries") or []:
        tid = str(tobj.get("tech") or "").strip()
        tpl = cp_by_id.get(tid) or {}
        for mod in tpl.get("passives") or []:
            if not isinstance(mod, dict):
                continue
            sk = str(mod.get("key") or "")
            val = float(mod.get("value") or 0.0)
            sc = [str(x) for x in (mod.get("scope") or [])]
            if sc:
                scoped_rows.append((f"tech:{tid}", sk, val, sc))
            else:
                total_unscoped[sk] += val

    # Include health & talent trait rows (e.g., meridian_scar -> art_speed_pct: -4)
    traits = ctx.get("traits") or {}
    if isinstance(traits, dict):
        for hid in traits.get("health") or []:
            hdef = health_by_id.get(str(hid)) or {}
            for row in hdef.get("rows") or []:
                if isinstance(row, dict) and row.get("stat"):
                    total_unscoped[str(row["stat"])] += float(row.get("value") or 0.0)
        for tobj in traits.get("talent") or []:
            tid_s = str(tobj.get("id") if isinstance(tobj, dict) else tobj)
            tdef = talent_by_id.get(tid_s) or {}
            tier_n = int(tobj.get("tier", 1)) if isinstance(tobj, dict) else 1
            for row in tdef.get("rows") or []:
                if isinstance(row, dict) and row.get("stat"):
                    total_unscoped[str(row["stat"])] += float(row.get("value") or 0.0) * tier_n

    return dict(total_unscoped), dict(tree_unscoped), scoped_rows


def _has_heal_source(ctx: dict[str, Any], data: dict[str, Any]) -> bool:
    """True if any active art or active held effect restores HP (c_heal > 0 or heal action)."""
    for a in ctx.get("active_art_dicts") or []:
        if float(a.get("c_heal") or 0.0) > 0.0:
            return True
        if "heal" in [str(t).lower() for t in (a.get("tags") or [])]:
            return True
        for ef in a.get("effects") or []:
            if isinstance(ef, dict):
                for act in ef.get("do") or []:
                    if isinstance(act, dict) and "heal" in act:
                        return True
        for lst in (a.get("steps") or [], a.get("empower") or []):
            for sp in lst:
                if isinstance(sp, dict) and (float(sp.get("c_heal") or 0.0) > 0.0 or sp.get("heal")):
                    return True
    effects_lib = data["effects_lib"]
    for ename in ctx.get("held_effect_names") or []:
        ed = effects_lib.get(ename) or {}
        if ed.get("not_run"):
            continue
        for rec in ed.get("records") or []:
            if isinstance(rec, dict):
                for act in rec.get("do") or []:
                    if isinstance(act, dict) and "heal" in act:
                        return True
    return False


def _has_curse_source(ctx: dict[str, Any], data: dict[str, Any]) -> bool:
    status_defs = (data["ceng"].get("STATUS") or {})
    for sid in ctx.get("active_statuses") or set():
        if (status_defs.get(sid) or {}).get("kind") == "curse":
            return True
    for a in ctx.get("active_art_dicts") or []:
        if "curse" in [str(t).lower() for t in (a.get("tags") or [])]:
            return True
    return False


def _has_shield_or_ward_source(ctx: dict[str, Any]) -> bool:
    if int(ctx.get("wards_count") or 0) > 0:
        return True
    for a in ctx.get("active_art_dicts") or []:
        tags = {str(t).lower() for t in (a.get("tags") or [])}
        if tags & {"ward", "guard"}:
            return True
        for ef in a.get("effects") or []:
            if isinstance(ef, dict):
                for act in ef.get("do") or []:
                    if isinstance(act, dict) and ("shield" in act or "protect" in act):
                        return True
    return False


def lint_character(
    ctx: dict[str, Any],
    data: dict[str, Any],
    peer_clone_info: dict[str, Any] | None = None,
    sim_entry: dict[str, Any] | None = None,
) -> list[dict[str, Any]]:
    """Run all 25 deterministic static rules (LINT-B01..B25) on one compiled character context.

    Returns a deterministic list of Unified Sheet Pre-Flight Warning dicts sorted by
    severity (P0 -> P1 -> BADGE) then rule_id.
    """
    if ctx.get("kind") != "living" or not ctx.get("has_build"):
        return []

    warnings: list[dict[str, Any]] = []
    cast_id = str(ctx["key"])
    nodes_by_id = data["nodes_by_id"]
    named_by_id = data["named_by_id"]
    sets_by_id = data["sets_by_id"]
    cp_by_id = data["cp_by_id"]
    arts_lib = data["arts_lib"]
    effects_lib = data["effects_lib"]
    people_by_id = data["people_by_id"]
    piece_to_sets = data["piece_to_sets"]
    scope_el = (data["ceng"].get("CHARACTER_MODS") or {}).get("scope_element") or {}

    active_arts: list[dict[str, Any]] = list(ctx.get("active_art_dicts") or [])
    rolled_arts: list[dict[str, Any]] = list(ctx.get("active_rolled_art_dicts") or [])
    non_rolled_arts: list[dict[str, Any]] = [a for a in active_arts if not a.get("is_common_rolled")]
    all_combat_arts = active_arts + rolled_arts
    active_art_ids: set[str] = {str(a.get("id") or "") for a in active_arts if a.get("id")}
    non_rolled_art_ids: set[str] = {str(a.get("id") or "") for a in non_rolled_arts if a.get("id")}
    all_combat_art_ids: set[str] = {str(a.get("id") or "") for a in all_combat_arts if a.get("id")}
    art_contexts: list[dict[str, Any]] = list(ctx.get("art_contexts") or [])
    art_ctx_by_id: dict[str, dict[str, Any]] = {
        str(ac.get("id") or ""): ac for ac in art_contexts if ac.get("id")
    }

    active_stacks: set[tuple[str, str]] = set(ctx.get("active_stacks") or set())
    active_statuses: set[str] = set(ctx.get("active_statuses") or set())
    all_art_tags_canon: set[str] = set(ctx.get("all_art_tags_canon") or set())
    all_art_tags_raw: set[str] = set()
    for ac in art_contexts:
        all_art_tags_raw.update(ac.get("tags_raw") or set())
        all_art_tags_raw.update(ac.get("els_raw") or set())

    held_effect_names: list[str] = list(ctx.get("held_effect_names") or [])
    held_effect_set: set[str] = set(held_effect_names)
    equipped_named_ids: list[str] = list(ctx.get("equipped_named_ids") or [])
    active_set_ids: list[str] = list(ctx.get("active_set_ids") or [])
    gear_list: list[dict[str, Any]] = list(ctx.get("gear_list") or [])
    valid_targets: list[int] = list(ctx.get("valid_targets") or [])
    owned_beasts: list[str] = list(ctx.get("beasts_owned") or [])
    traits: dict[str, Any] = ctx.get("traits") or {}

    unscoped_totals, tree_unscoped, scoped_rows = _collect_unscoped_stats(ctx, data)

    # Keystone map: short_name -> node_id
    ks_by_short: dict[str, int] = {}
    for tid in valid_targets:
        nd = nodes_by_id.get(tid) or {}
        if nd.get("kind") == "keystone":
            sn = _short_eff_name(nd.get("effect") or nd.get("name"))
            if sn:
                ks_by_short[sn] = tid

    # Damaging & soul art counts
    dmg_arts = [a for a in active_arts if float(a.get("c_art") or 0.0) > 0.0]
    soul_arts = [
        a for a in active_arts
        if float(a.get("soul_pct") or 0.0) > 0.0
        or float(a.get("soul_part") or 0.0) > 0.0
        or "soul" in [str(t).lower() for t in (a.get("tags") or [])]
    ]
    hp_cost_arts = [a for a in active_arts if float(a.get("hp_cost") or 0.0) > 0.0]
    qi_restore_count = sum(
        1 for a in active_arts
        if float(a.get("qi_restore") or 0.0) > 0.0
        or any(
            isinstance(act, dict) and "gain_qi" in act
            for ef in (a.get("effects") or []) if isinstance(ef, dict)
            for act in (ef.get("do") or [])
        )
    )
    qi_spenders = [a for a in active_arts if float(a.get("cost_share") or 0.0) > 0.0]
    heal_arts_count = sum(
        1 for a in active_arts
        if float(a.get("c_heal") or 0.0) > 0.0 or "heal" in [str(t).lower() for t in (a.get("tags") or [])]
    )
    has_heal = _has_heal_source(ctx, data)
    has_curse = _has_curse_source(ctx, data)
    has_shield_or_ward = _has_shield_or_ward_source(ctx)
    has_summon_art = any(
        "summon" in [str(t).lower() for t in (a.get("tags") or [])]
        or "companion" in [str(t).lower() for t in (a.get("tags") or [])]
        or any(
            isinstance(act, dict) and "summon" in act
            for ef in (a.get("effects") or []) if isinstance(ef, dict)
            for act in (ef.get("do") or [])
        )
        for a in active_arts
    )

    art_elements: set[str] = set()
    for a in active_arts:
        el = str(a.get("element") or "").strip().lower()
        if el:
            art_elements.add(canon_tag(el))

    # =========================================================================
    # LINT-B01 (P0): Compile-time only_tag art stripping (>= 1)
    # =========================================================================
    stripped_cnt = int(ctx.get("only_tag_stripped_count") or 0)
    if stripped_cnt >= 1:
        culprits = [f"tree:{ks_by_short['Ten Thousand Swords Return']}"] if "Ten Thousand Swords Return" in ks_by_short else ["only_tag"]
        warnings.append(
            make_warning(
                rule_id="LINT-B01",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="techniques",
                culprit_ids=culprits,
                message_en=f"Compile-Time Art Stripping: `only_tag` deletes {stripped_cnt} unlocked art(s) from your bar.",
                message_vi=f"Chiêu bị lược khi biên dịch: điều kiện `only_tag` xóa {stripped_cnt} chiêu đã mở khỏi thanh chiến đấu.",
            )
        )

    # =========================================================================
    # LINT-B02 (P0): Keystone closes / mutual annihilation colliding w/ stats/gear
    # =========================================================================
    b02_hits: list[tuple[str, list[str], str, str]] = []
    block_invested = float(unscoped_totals.get("block_rating", 0.0)) + float(unscoped_totals.get("block_pct", 0.0))
    evade_invested = float(unscoped_totals.get("evade_pct", 0.0))
    art_speed_invested = float(unscoped_totals.get("art_speed_pct", 0.0))
    has_shield_gear = any(
        (g.get("base") == "thuan") or ((named_by_id.get(str(g.get("named") or "")) or {}).get("base") == "thuan")
        for g in gear_list
    )

    if "Keen Edge" in ks_by_short:
        if "Layered Earth" in ks_by_short:
            b02_hits.append((
                f"tree:{ks_by_short['Keen Edge']}",
                [f"tree:{ks_by_short['Keen Edge']}", f"tree:{ks_by_short['Layered Earth']}"],
                "Keystone Contradiction: `Keen Edge` nullifies block while `Layered Earth` nullifies evade.",
                "Keystone mâu thuẫn: `Lợi Phong` xóa đỡ đòn trong khi `Hậu Thổ Tích` xóa né tránh.",
            ))
        elif block_invested >= 10.0 or has_shield_gear:
            b02_hits.append((
                f"tree:{ks_by_short['Keen Edge']}",
                [f"tree:{ks_by_short['Keen Edge']}"],
                f"Keystone Self-Sabotage: `Keen Edge` nullifies your invested block (block={block_invested:.0f}, shield={has_shield_gear}).",
                f"Keystone tự hủy: `Lợi Phong` vô hiệu hóa chỉ số đỡ đòn đã đầu tư (block={block_invested:.0f}).",
            ))

    if "Layered Earth" in ks_by_short and evade_invested >= 10.0:
        b02_hits.append((
            f"tree:{ks_by_short['Layered Earth']}",
            [f"tree:{ks_by_short['Layered Earth']}"],
            f"Keystone Self-Sabotage: `Layered Earth` nullifies your invested evade ({evade_invested:.0f}%).",
            f"Keystone tự hủy: `Hậu Thổ Tích` vô hiệu hóa né tránh đã đầu tư ({evade_invested:.0f}%).",
        ))

    if "Open Sky" in ks_by_short and len(gear_list) >= 3:
        b02_hits.append((
            f"tree:{ks_by_short['Open Sky']}",
            [f"tree:{ks_by_short['Open Sky']}"],
            f"Keystone Self-Sabotage: `Open Sky` (-30% artifact power) equipped alongside {len(gear_list)} full gear pieces.",
            f"Keystone tự hủy: `Không Thiên` (-30% uy lực pháp bảo) dùng cùng {len(gear_list)} trang bị đầy đủ.",
        ))

    if "Boundless Sea" in ks_by_short and len(qi_spenders) >= 4 and qi_restore_count < 2:
        b02_hits.append((
            f"tree:{ks_by_short['Boundless Sea']}",
            [f"tree:{ks_by_short['Boundless Sea']}"],
            f"Keystone OOM Trap: `Boundless Sea` disables natural Qi regen with {len(qi_spenders)} spenders and only {qi_restore_count} Qi-restore source(s).",
            f"Cạm bẫy cạn linh lực: `Vô Biên Hải` tắt hồi linh lực tự nhiên với {len(qi_spenders)} chiêu tốn khí và chỉ {qi_restore_count} nguồn hồi khí.",
        ))

    if "Utmost Yang" in ks_by_short and "Utmost Yin" in ks_by_short:
        b02_hits.append((
            f"tree:{ks_by_short['Utmost Yang']}",
            [f"tree:{ks_by_short['Utmost Yang']}", f"tree:{ks_by_short['Utmost Yin']}"],
            "Keystone Mutual Annihilation: `Utmost Yang` and `Utmost Yin` simultaneously sabotage wards and hit damage.",
            "Keystone triệt tiêu nhau: `Dương Cực` và `Âm Cực` cùng lúc tự trừ hộ thuẫn và sát thương đòn đánh.",
        ))

    if "Hidden Moon" in ks_by_short and (len(hp_cost_arts) >= 1 or block_invested >= 10.0 or has_shield_gear):
        b02_hits.append((
            f"tree:{ks_by_short['Hidden Moon']}",
            [f"tree:{ks_by_short['Hidden Moon']}"],
            "Keystone Self-Sabotage: `Hidden Moon` removes block/body shields and HP while colliding with HP-cost or block/shield investment.",
            "Keystone tự hủy: `Ẩn Nguyệt` xóa đỡ đòn/hộ thuẫn thân thể và máu khi lối tu đang dùng chiêu tốn máu hoặc đỡ đòn.",
        ))

    if "Still Water" in ks_by_short and (heal_arts_count >= 2 or float(unscoped_totals.get("healing_pct", 0.0)) >= 15.0):
        b02_hits.append((
            f"tree:{ks_by_short['Still Water']}",
            [f"tree:{ks_by_short['Still Water']}"],
            "Keystone Self-Sabotage: `Still Water` (-50% healing taken) directly undercuts heavy healing investment.",
            "Keystone tự hủy: `Tĩnh Thủy` (-50% trị liệu nhận vào) tự cắt mạnh đầu tư trị liệu của lối tu.",
        ))

    if "No Ward" in ks_by_short and (int(ctx.get("wards_count") or 0) >= 1 or sum(1 for a in active_arts if "ward" in [str(t).lower() for t in (a.get("tags") or [])]) >= 2):
        b02_hits.append((
            f"tree:{ks_by_short['No Ward']}",
            [f"tree:{ks_by_short['No Ward']}"],
            "Keystone Self-Sabotage: `No Ward` disables all wards while the kit invests in wards.",
            "Keystone tự hủy: `Vô Hộ` vô hiệu hóa toàn bộ hộ thuẫn trong khi lối tu mang nhiều chiêu/pháp bảo hộ thuẫn.",
        ))

    if "Fire Feeds Fire" in ks_by_short and "Frost Seal" in ks_by_short:
        b02_hits.append((
            f"tree:{ks_by_short['Fire Feeds Fire']}",
            [f"tree:{ks_by_short['Fire Feeds Fire']}", f"tree:{ks_by_short['Frost Seal']}"],
            "Keystone Mutual Annihilation: `Fire Feeds Fire` and `Frost Seal` penalize each other's elements.",
            "Keystone triệt tiêu nhau: `Dĩ Hỏa Dưỡng Hỏa` và `Băng Phong` tự khắc chế nguyên tố của nhau.",
        ))

    if "Immovable Mountain" in ks_by_short and art_speed_invested >= 15.0:
        b02_hits.append((
            f"tree:{ks_by_short['Immovable Mountain']}",
            [f"tree:{ks_by_short['Immovable Mountain']}"],
            f"Keystone Self-Sabotage: `Immovable Mountain` nullifies +{art_speed_invested:.0f}% invested art speed.",
            f"Keystone tự hủy: `Bất Động Sơn` vô hiệu hóa +{art_speed_invested:.0f}% tốc độ thi triển đã đầu tư.",
        ))

    if "Thousand Talismans" in ks_by_short and "talisman" not in all_art_tags_canon:
        b02_hits.append((
            f"tree:{ks_by_short['Thousand Talismans']}",
            [f"tree:{ks_by_short['Thousand Talismans']}"],
            "Keystone Self-Sabotage: `Thousand Talismans` (-30% non-talisman damage) taken with 0 talisman arts.",
            "Keystone tự hủy: `Thiên Phù` (-30% sát thương phi-phù) nhưng không có chiêu phù lục nào.",
        ))

    if "Glass Meridians" in ks_by_short and len(hp_cost_arts) >= 1:
        b02_hits.append((
            f"tree:{ks_by_short['Glass Meridians']}",
            [f"tree:{ks_by_short['Glass Meridians']}"],
            "Keystone Self-Sabotage: `Glass Meridians` (-25% max HP) paired with HP-cost arts.",
            "Keystone tự hủy: `Lưu Ly Kinh Mạch` (-25% khí huyết tối đa) đi cùng chiêu tiêu hao khí huyết.",
        ))

    for slot, culprits, msg_en, msg_vi in b02_hits:
        warnings.append(
            make_warning(
                rule_id="LINT-B02",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot=slot,
                culprit_ids=culprits,
                message_en=msg_en,
                message_vi=msg_vi,
            )
        )

    # =========================================================================
    # LINT-B03 (SPLIT P0 / P1): Keystone prerequisite producer == 0
    # =========================================================================
    if "Heaven's Eye" in ks_by_short and "exposed" not in active_statuses:
        tid = ks_by_short["Heaven's Eye"]
        warnings.append(
            make_warning(
                rule_id="LINT-B03",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot=f"tree:{tid}",
                culprit_ids=[f"tree:{tid}"],
                message_en="Dead Keystone Tax: `Heaven's Eye` (-30% ward strength) has 0 `Exposed` producers.",
                message_vi="Keystone chết kèm phạt: `Thiên Nhãn` (-30% hộ thuẫn) nhưng không có chiêu tạo trạng thái `Lộ Hở`.",
            )
        )

    if "Fire Feeds Fire" in ks_by_short:
        tid = ks_by_short["Fire Feeds Fire"]
        has_burn = ("fire", "debuff") in active_stacks or "burn" in all_art_tags_canon
        has_water_art = "water" in art_elements
        if not has_burn or has_water_art:
            warnings.append(
                make_warning(
                    rule_id="LINT-B03",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot=f"tree:{tid}",
                    culprit_ids=[f"tree:{tid}"],
                    message_en="Dead/Self-Harm Keystone: `Fire Feeds Fire` lacks Burn producers or clashes with Water arts (-50%).",
                    message_vi="Keystone chết/tự hại: `Dĩ Hỏa Dưỡng Hỏa` thiếu nguồn Thiêu Đốt hoặc xung đột với chiêu Thủy (-50%).",
                )
            )

    if "Ageless Pine" in ks_by_short:
        tid = ks_by_short["Ageless Pine"]
        has_wood_buff = ("wood", "buff") in active_stacks
        has_wood_art = "wood" in art_elements
        if not has_wood_buff:
            if not has_wood_art:
                warnings.append(
                    make_warning(
                        rule_id="LINT-B03",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="red_strikethrough",
                        target_slot=f"tree:{tid}",
                        culprit_ids=[f"tree:{tid}"],
                        message_en="Dead Keystone Tax: `Ageless Pine` (-25% Fire resist) with 0 Wood arts and 0 Wood-buff producers.",
                        message_vi="Keystone chết kèm phạt: `Vạn Niên Tùng` (-25% kháng Hỏa) nhưng không có chiêu Mộc hay nguồn buff Mộc.",
                    )
                )
            else:
                # Roundtable D3 split: P1 [DORMANT_CLAUSE] on in-element Wood kit (saves #005 cu_thuy_bach!)
                warnings.append(
                    make_warning(
                        rule_id="LINT-B03",
                        severity="P1",
                        fix_layer="ENGINE_SYSTEM_GAP",
                        ui_widget="amber_conflict_chip",
                        target_slot=f"tree:{tid}",
                        culprit_ids=[f"tree:{tid}"],
                        message_en="Dormant Keystone Clause: `Ageless Pine` has 0 explicit Wood-buff generators on this Wood kit (pending live activation check).",
                        message_vi="Điều khoản Keystone chưa kích: `Vạn Niên Tùng` chưa có nguồn buff Mộc tường minh trên bộ chiêu Mộc.",
                        badge="DORMANT_CLAUSE",
                    )
                )

    if "Strangling Vines" in ks_by_short and ("wood", "debuff") not in active_stacks:
        tid = ks_by_short["Strangling Vines"]
        warnings.append(
            make_warning(
                rule_id="LINT-B03",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot=f"tree:{tid}",
                culprit_ids=[f"tree:{tid}"],
                message_en="Dead Keystone Tax: `Strangling Vines` (-15% art speed) has 0 Wood-debuff producers.",
                message_vi="Keystone chết kèm phạt: `Đằng Triền` (-15% tốc độ chiêu) nhưng không có nguồn độc/suy yếu Mộc.",
            )
        )

    if "Frost Seal" in ks_by_short:
        tid = ks_by_short["Frost Seal"]
        has_ice = ("ice", "debuff") in active_stacks or "ice" in art_elements or "ice" in all_art_tags_canon
        has_fire_art = "fire" in art_elements
        if not has_ice or has_fire_art:
            warnings.append(
                make_warning(
                    rule_id="LINT-B03",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot=f"tree:{tid}",
                    culprit_ids=[f"tree:{tid}"],
                    message_en="Dead/Self-Harm Keystone: `Frost Seal` has 0 Ice producers or clashes with Fire arts (-50%).",
                    message_vi="Keystone chết/tự hại: `Băng Phong` thiếu nguồn Băng hoặc xung đột với chiêu Hỏa (-50%).",
                )
            )

    for ks_name, src_el, pen_el in (
        ("Water Begets Wood", "water", "earth"),
        ("Wood Begets Fire", "wood", "metal"),
        ("Metal Begets Water", "metal", "wood"),
    ):
        if ks_name in ks_by_short:
            tid = ks_by_short[ks_name]
            has_src = (src_el, "buff") in active_stacks or (src_el, "debuff") in active_stacks or src_el in art_elements
            if not has_src:
                sev = "P0" if pen_el in art_elements else "P1"
                warnings.append(
                    make_warning(
                        rule_id="LINT-B03",
                        severity=sev,
                        fix_layer="BUILD_AUTHOR_BUG" if sev == "P0" else "ENGINE_SYSTEM_GAP",
                        ui_widget="red_strikethrough" if sev == "P0" else "amber_conflict_chip",
                        target_slot=f"tree:{tid}",
                        culprit_ids=[f"tree:{tid}"],
                        message_en=f"Dormant/Misaligned Keystone: `{ks_name}` has 0 {src_el.title()} producers.",
                        message_vi=f"Keystone chưa kích: `{ks_name}` không có nguồn tạo hiệu ứng nguyên tố {src_el}.",
                        badge="" if sev == "P0" else "DORMANT_CLAUSE",
                    )
                )

    if "Rising Tide" in ks_by_short:
        tid = ks_by_short["Rising Tide"]
        has_water = "water" in art_elements or ("water", "buff") in active_stacks or ("water", "debuff") in active_stacks
        if not has_water:
            warnings.append(
                make_warning(
                    rule_id="LINT-B03",
                    severity="P1",
                    fix_layer="ENGINE_SYSTEM_GAP",
                    ui_widget="amber_conflict_chip",
                    target_slot=f"tree:{tid}",
                    culprit_ids=[f"tree:{tid}"],
                    message_en="Dormant Keystone Clause: `Rising Tide` has 0 Water producers.",
                    message_vi="Điều khoản Keystone chưa kích: `Triều Dâng` không có nguồn Thủy.",
                    badge="DORMANT_CLAUSE",
                )
            )

    # =========================================================================
    # LINT-B04 (SPLIT P0 / P1): Active set / unique effect requires missing art_id, tag, or status
    # =========================================================================
    # Collect equipped weapon bases that grant an item art (for SYS-A01 family-tag P1 exemption)
    equipped_weapon_family_with_art: set[str] = set()
    for nid in equipped_named_ids:
        it = named_by_id.get(nid) or {}
        base_k = str(it.get("base") or "")
        fam = WEAPON_BASE_FAMILY_TAG.get(base_k)
        if fam and (it.get("arts") or (data["lib_items"].get(nid) or {}).get("arts")):
            equipped_weapon_family_with_art.add(fam)

    effect_sources: list[tuple[str, str]] = []  # (slot_id, effect_short_name)
    for nid in equipped_named_ids:
        it = named_by_id.get(nid) or {}
        for ef in it.get("effects") or []:
            sn = _short_eff_name(ef)
            if sn:
                effect_sources.append((f"item:{nid}", sn))
    eq_named_set = set(equipped_named_ids)
    for sid in active_set_ids:
        st = sets_by_id.get(sid) or {}
        pcs = st.get("pieces") or []
        matched = sum(1 for pc in pcs if pc in eq_named_set)
        for bn in st.get("bonuses") or []:
            if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched and bn.get("effect"):
                sn = _short_eff_name(bn["effect"])
                if sn:
                    effect_sources.append((f"set:{sid}", sn))

    seen_b04_slots: set[tuple[str, str]] = set()
    for slot_id, ename in effect_sources:
        if (slot_id, ename) in seen_b04_slots:
            continue
        ed = effects_lib.get(ename)
        if not isinstance(ed, dict) or ed.get("not_run"):
            continue
        recs = [r for r in (ed.get("records") or []) if isinstance(r, dict)]
        if not recs:
            continue

        # 1. Check status_applied triggers requiring a specific status the build never applies
        # (e.g., Reach and Root on huong_van_chu requiring status "off_guard")
        req_statuses: set[str] = set()
        for r in recs:
            if r.get("on") == "status_applied":
                flt = r.get("filter") or {}
                if flt.get("status"):
                    req_statuses.add(str(flt["status"]).lower())
        if req_statuses and not (req_statuses & active_statuses):
            seen_b04_slots.add((slot_id, ename))
            st_str = ", ".join(sorted(req_statuses))
            warnings.append(
                make_warning(
                    rule_id="LINT-B04",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot=slot_id,
                    culprit_ids=[slot_id, f"effect:{ename}"],
                    message_en=f"Dead Effect Trigger: `{ename}` requires status `{st_str}`, but 0 active arts apply it.",
                    message_vi=f"Hiệu ứng chết: `{ename}` cần trạng thái `{st_str}`, nhưng không có chiêu nào tạo ra.",
                )
            )
            continue

        # 2. Check art_fired / hit_landed / crit / always-mod records requiring art_id or specific form tag
        # Group non-passive trigger records (ignore pure escape/fallback non-duel triggers)
        active_trigger_recs = []
        for r in recs:
            do_list = r.get("do") or []
            if do_list and all(isinstance(a, dict) and "mod" in a and set(a["mod"].keys()) <= {"escape", "for"} for a in do_list):
                continue
            active_trigger_recs.append(r)
        if not active_trigger_recs:
            continue

        # Check explicit art_id / form-tag requirements across trigger records
        rec_req_art_ids: set[str] = set()
        rec_req_form_tags: set[str] = set()
        has_unrestricted_combat_rec = False
        for r in active_trigger_recs:
            # Skip pure drawback/penalty `always` mods (e.g., Half of a Pair's `crit: -8`)
            if r.get("on") == "always":
                do_list = r.get("do") or []
                if do_list and all(
                    isinstance(a, dict)
                    and isinstance(a.get("mod"), dict)
                    and all(
                        (not isinstance(v, (int, float))) or float(v) <= 0.0
                        for k_m, v in a["mod"].items()
                        if k_m not in ("tags", "tag", "art_id", "for", "kind")
                    )
                    for a in do_list
                ):
                    continue
            flt = r.get("filter") or {}
            aid_req = str(flt.get("art_id") or "").strip()
            tags_req = {str(t).lower() for t in (flt.get("tags") or [])}
            if flt.get("tag"):
                tags_req.add(str(flt["tag"]).lower())
            # Also check mod.art_id or mod.tags in `do`
            mod_aid_req = ""
            mod_tags_req: set[str] = set()
            for a in r.get("do") or []:
                if isinstance(a, dict) and isinstance(a.get("mod"), dict):
                    if a["mod"].get("art_id"):
                        mod_aid_req = str(a["mod"]["art_id"]).strip()
                    for mt in a["mod"].get("tags") or []:
                        mod_tags_req.add(str(mt).lower())

            eff_aid = aid_req or mod_aid_req
            eff_ftags = (tags_req | mod_tags_req) & SPECIFIC_FORM_TAGS
            if eff_aid:
                rec_req_art_ids.add(eff_aid)
            elif eff_ftags:
                rec_req_form_tags.update(eff_ftags)
            elif r.get("on") in ("art_fired", "hit_landed", "crit", "was_hit", "evaded", "blocked", "pulse", "fight_start"):
                # Counter-gated follow-up records (if own.counter.X >= 1) depend on the arming record!
                conds = r.get("if") or []
                is_counter_followup = any(
                    isinstance(c, dict) and str(c.get("read") or "").startswith("own.counter.")
                    for c in conds
                )
                if not is_counter_followup:
                    has_unrestricted_combat_rec = True

        # Check SYS-A01 family-tag P1 exemption (e.g., vu_ngo_dong: The Birds Fight First has `tags: ["fan"]`
        # alongside `art_id: "ash-feather-gale"` workaround, while ash-feather-gale lacks the `fan` tag!)
        if "fan" in rec_req_form_tags and "fan" not in all_art_tags_raw and "fan" not in all_art_tags_canon:
            if "fan" in equipped_weapon_family_with_art:
                seen_b04_slots.add((slot_id, ename))
                warnings.append(
                    make_warning(
                        rule_id="LINT-B04",
                        severity="P1",
                        fix_layer="ENGINE_SYSTEM_GAP",
                        ui_widget="amber_conflict_chip",
                        target_slot=slot_id,
                        culprit_ids=[slot_id, f"effect:{ename}"],
                        message_en=f"Weapon-Base Tag Gap (SYS-A01): `{ename}` targets `[fan]` arts; equipped fan weapon art lacks inherited `[fan]` tag.",
                        message_vi=f"Thiếu kế thừa thẻ vũ khí (SYS-A01): `{ename}` nhắm chiêu `[quạt]`; chiêu từ quạt trang bị chưa kế thừa thẻ `[fan]`.",
                        badge="ENGINE_SYSTEM_GAP",
                    )
                )
                continue

        # Check if ALL specific art_id / form-tag trigger clauses fail to match any active combat art
        if (rec_req_art_ids or rec_req_form_tags) and not has_unrestricted_combat_rec:
            aid_matched = bool(rec_req_art_ids & all_combat_art_ids)
            tag_matched = any(
                (t in all_art_tags_raw or canon_tag(t) in all_art_tags_canon)
                for t in rec_req_form_tags
            )
            # Also allow companion/bird tag if owned_beasts > 0
            if "bird" in rec_req_form_tags and len(owned_beasts) > 0:
                tag_matched = True
            if "formation" in rec_req_form_tags and bool(ctx.get("has_authored_diagram")):
                tag_matched = True

            if not aid_matched and not tag_matched:
                seen_b04_slots.add((slot_id, ename))
                # Check if missing tag is purely a SYS-A01 weapon-base inheritance gap
                fam_gap = bool(rec_req_form_tags & equipped_weapon_family_with_art) and not rec_req_art_ids
                req_desc = ", ".join(sorted(rec_req_art_ids | rec_req_form_tags))
                if fam_gap:
                    warnings.append(
                        make_warning(
                            rule_id="LINT-B04",
                            severity="P1",
                            fix_layer="ENGINE_SYSTEM_GAP",
                            ui_widget="amber_conflict_chip",
                            target_slot=slot_id,
                            culprit_ids=[slot_id, f"effect:{ename}"],
                            message_en=f"Weapon-Base Tag Gap (SYS-A01): `{ename}` needs `[{req_desc}]`; matching weapon base lacks tag inheritance.",
                            message_vi=f"Thiếu kế thừa thẻ vũ khí (SYS-A01): `{ename}` cần `[{req_desc}]`; pháp bảo đúng loại chưa kế thừa thẻ.",
                            badge="ENGINE_SYSTEM_GAP",
                        )
                    )
                else:
                    warnings.append(
                        make_warning(
                            rule_id="LINT-B04",
                            severity="P0",
                            fix_layer="BUILD_AUTHOR_BUG",
                            ui_widget="red_strikethrough",
                            target_slot=slot_id,
                            culprit_ids=[slot_id, f"effect:{ename}"],
                            message_en=f"100%-Dead Effect Trigger: `{ename}` requires `{req_desc}` with 0 matching active arts.",
                            message_vi=f"Hiệu ứng chết 100%: `{ename}` yêu cầu `{req_desc}` nhưng không có chiêu thức nào khớp.",
                        )
                    )

    # =========================================================================
    # LINT-B05 (P0): 0 unlocked arts on main technique
    # =========================================================================
    main_tech = str(ctx.get("main_tech") or "")
    main_layer = int(ctx.get("main_layer") or 0)
    main_tpl = cp_by_id.get(main_tech) or {}
    main_unlocked = [
        ab for ab in (main_tpl.get("abilities") or [])
        if isinstance(ab, dict) and int(ab.get("unlock_layer", 1)) <= main_layer
    ]
    if main_tech and len(main_unlocked) == 0:
        warnings.append(
            make_warning(
                rule_id="LINT-B05",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="padlock",
                target_slot=f"tech:{main_tech}",
                culprit_ids=[f"tech:{main_tech}"],
                message_en=f"0-Art Main Technique: `{main_tech}` at layer {main_layer} unlocks 0 active arts.",
                message_vi=f"Công pháp chính không có chiêu: `{main_tech}` ở tầng {main_layer} mở khóa 0 chiêu thức.",
            )
        )

    # =========================================================================
    # LINT-B06 (P0): Echo starvation — cloud-in-the-pool has 0 other arts to echo
    # (0.2 runtime grants cloud-in-the-pool a 0.65c ink-reflection echo fallback for 0-c_art kits)
    # =========================================================================
    other_echoable_arts = [
        a for a in all_combat_arts if str(a.get("id") or "") and str(a.get("id") or "") != "cloud-in-the-pool"
    ]
    if "cloud-in-the-pool" in active_art_ids and len(other_echoable_arts) == 0:
        warnings.append(
            make_warning(
                rule_id="LINT-B06",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="art:cloud-in-the-pool",
                culprit_ids=["art:cloud-in-the-pool"],
                message_en="Echo Starvation: `cloud-in-the-pool` has 0 other active arts to copy or trigger its ink-reflection echo.",
                message_vi="Phân thân vô ích: `Đàm Trung Vân` không có chiêu thức nào khác để phản chiếu hay kích hoạt thủy mặc ảnh.",
            )
        )
    elif "Figure on the Clouds" in held_effect_set and "cloud-in-the-pool" not in active_art_ids:
        warnings.append(
            make_warning(
                rule_id="LINT-B06",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="effect:Figure on the Clouds",
                culprit_ids=["effect:Figure on the Clouds"],
                message_en="Orphaned Reflection Set: `Figure on the Clouds` requires `cloud-in-the-pool`, which is not on the bar.",
                message_vi="Bộ hiệu ứng thiếu chiêu gốc: `Vân Thượng Hình` yêu cầu `Đàm Trung Vân` nhưng không có trên thanh chiêu.",
            )
        )

    # =========================================================================
    # LINT-B07 (P0, or advisory P1 with adapted_copy): Art requires.root_has unsatisfied (variant < 40)
    # =========================================================================
    root_variants_map: dict[str, float] = ctx.get("root_variants_map") or {}
    root_elements_map: dict[str, float] = ctx.get("root_elements_map") or {}
    adapted_art_ids: set[str] = set(ctx.get("adapted_art_ids") or ())
    for a in active_arts:
        req = a.get("requires")
        if not isinstance(req, dict):
            continue
        aid = str(a.get("id") or "")
        is_adapted = (aid in adapted_art_ids) or bool(a.get("adapted_copy"))
        for req_el in req.get("root_has") or []:
            vk = VARIANT_KEY_BY_CANON.get(str(req_el).lower(), str(req_el).lower())
            val = float(root_variants_map.get(vk, root_elements_map.get(vk, 0.0)) or 0.0)
            if val < 40.0:
                if is_adapted:
                    # 0.6 adapted_copy bypasses root-gating at -10% efficiency (advisory P1 only, never P0)
                    warnings.append(
                        make_warning(
                            rule_id="LINT-B07",
                            severity="P1",
                            fix_layer="BUILD_AUTHOR_BUG",
                            ui_widget="amber_conflict_chip",
                            target_slot=f"art:{aid}",
                            culprit_ids=[f"art:{aid}", f"root:{vk}"],
                            message_en=f"Adapted Lineage Copy (-10% eff): `{aid}` bypasses `{req_el}` root >= 40 via `adapted_copy` (current: {val:.0f}).",
                            message_vi=f"Bản chép thích ứng (-10% hiệu suất): `{aid}` vượt cổng linh căn `{req_el}` >= 40 qua `adapted_copy` (hiện tại: {val:.0f}).",
                        )
                    )
                else:
                    warnings.append(
                        make_warning(
                            rule_id="LINT-B07",
                            severity="P0",
                            fix_layer="BUILD_AUTHOR_BUG",
                            ui_widget="padlock",
                            target_slot=f"art:{aid}",
                            culprit_ids=[f"art:{aid}", f"root:{vk}"],
                            message_en=f"Unsatisfied Root Gate: `{aid}` requires `{req_el}` root >= 40 (current: {val:.0f}).",
                            message_vi=f"Không đủ linh căn mở chiêu: `{aid}` yêu cầu linh căn `{req_el}` >= 40 (hiện tại: {val:.0f}).",
                        )
                    )

    # =========================================================================
    # LINT-B08 (P0): Phantom companion tree (Beast-bonded or >=2 companion mods, 0 beasts, 0 summons)
    # =========================================================================
    path_traits = traits.get("path") if isinstance(traits, dict) else []
    has_beast_bonded = "beast_bonded" in [str(x).lower() for x in (path_traits or [])]
    companion_mod_srcs: list[str] = []
    for src, sk, _val, sc in scoped_rows:
        if sk.startswith("companion_") or any(canon_tag(t) == "companion" for t in sc):
            companion_mod_srcs.append(src)
    for sk, val in unscoped_totals.items():
        if sk.startswith("companion_") and val != 0.0:
            companion_mod_srcs.append(f"stat:{sk}")

    if (has_beast_bonded or len(companion_mod_srcs) >= 2) and len(owned_beasts) == 0 and not has_summon_art:
        culprits = (["trait:beast_bonded"] if has_beast_bonded else []) + companion_mod_srcs[:4]
        warnings.append(
            make_warning(
                rule_id="LINT-B08",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="companions",
                culprit_ids=culprits,
                message_en=f"Phantom Companion Build: companion investment ({len(companion_mod_srcs)} mods, beast_bonded={has_beast_bonded}) with 0 owned beasts and 0 summon arts.",
                message_vi=f"Lối tu linh thú rỗng: đầu tư linh thú ({len(companion_mod_srcs)} dòng, đặc chất={has_beast_bonded}) nhưng không có linh thú hay chiêu triệu hồi.",
            )
        )

    # =========================================================================
    # LINT-B09 (BADGE [OVERTUNED]): Realm/stage Elo outlier (never P0 trap)
    # =========================================================================
    realm = str(ctx.get("realm") or "")
    stage = int(ctx.get("stage") or 0)
    tier = str(ctx.get("tier") or "")
    elo_vs_med = ctx.get("elo_vs_median")
    is_overtuned = False
    if elo_vs_med is not None:
        evm = float(elo_vs_med)
        if realm == "truc_co" and evm > 1.80:
            is_overtuned = True
        elif realm in ("ket_dan", "nguyen_anh", "hoa_than") and evm > 1.50:
            is_overtuned = True
        elif stage == 0 and tier != "A" and evm > 1.35:
            is_overtuned = True
    if is_overtuned:
        warnings.append(
            make_warning(
                rule_id="LINT-B09",
                severity="BADGE",
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="stature_badge",
                target_slot="elo",
                culprit_ids=[f"realm:{realm}"],
                message_en=f"Overtuned Stature Outlier: Elo {float(elo_vs_med):.2f}x realm median ({realm} s{stage}).",
                message_vi=f"Chỉ số Elo vượt ngưỡng: đạt {float(elo_vs_med):.2f}x trung vị cảnh giới ({realm} tầng {stage}).",
                badge="OVERTUNED",
            )
        )

    # =========================================================================
    # LINT-B10 (SPLIT P0 / P1): Dead scoped mods (retires coh < 65% cliff!)
    # =========================================================================
    dead_cnt = int(ctx.get("scoped_mods_dead") or 0)
    matched_cnt = int(ctx.get("scoped_mods_matched") or 0)
    coh = float(ctx.get("synergy_coherence") if ctx.get("synergy_coherence") is not None else 1.0)
    dead_details = list(ctx.get("dead_mod_details") or [])
    if (dead_cnt >= 5 and coh < 0.50) or (matched_cnt == 0 and dead_cnt >= 2):
        warnings.append(
            make_warning(
                rule_id="LINT-B10",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="scoped_mods",
                culprit_ids=dead_details[:5],
                message_en=f"Severe Dead-Mod Collapse: {dead_cnt} dead scoped mods ({matched_cnt} matched, coherence {coh*100:.0f}%).",
                message_vi=f"Sụp đổ đồng bộ thẻ nghiêm trọng: {dead_cnt} dòng chỉ số chết ({matched_cnt} khớp, đồng bộ {coh*100:.0f}%).",
            )
        )
    elif dead_cnt >= 1:
        warnings.append(
            make_warning(
                rule_id="LINT-B10",
                severity="P1",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="match_pill",
                target_slot="scoped_mods",
                culprit_ids=dead_details[:4],
                message_en=f"Minor Dead Scoped Mods: {dead_cnt} scoped mod(s) unmatched by active arts.",
                message_vi=f"Dòng chỉ số chưa khớp nhẹ: {dead_cnt} dòng có phạm vi thẻ chưa khớp chiêu thức.",
            )
        )

    # =========================================================================
    # LINT-B11 (P1 ENGINE_SYSTEM_GAP): pill-smoke / Alchemist's Heart w/ empty pill belt
    # (0.6 runtime auto-preloads 2 realm-grade combat pills for NPCs carrying pill-smoke,
    #  Alchemist's Heart, or dan_dao >= 5 + pill trigger; only flag when belt is explicitly empty)
    # =========================================================================
    has_pill_trigger = "pill-smoke" in active_art_ids or any(
        "pill" in [str(t).lower() for t in (a.get("tags") or [])] for a in active_arts
    )
    has_alchemist_ks = "Alchemist's Heart" in ks_by_short
    dan_dao_lv = int((ctx.get("skills") or {}).get("dan_dao") or 0)
    needs_combat_pills = (
        "pill-smoke" in active_art_ids
        or has_alchemist_ks
        or (dan_dao_lv >= 5 and has_pill_trigger)
    )
    belt_explicitly_empty = (
        bool(ctx.get("no_pill_belt"))
        or (ctx.get("pill_count") is not None and int(ctx.get("pill_count") or 0) <= 0)
        or (bool(ctx.get("is_player")) and int(ctx.get("pill_count") or 0) <= 0)
    )
    if needs_combat_pills and belt_explicitly_empty:
        culprits = []
        if "pill-smoke" in active_art_ids:
            culprits.append("art:pill-smoke")
        if has_alchemist_ks:
            culprits.append(f"tree:{ks_by_short['Alchemist\'s Heart']}")
        if not culprits:
            culprits.append("pill:belt")
        warnings.append(
            make_warning(
                rule_id="LINT-B11",
                severity="P1",
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="amber_conflict_chip",
                target_slot=culprits[0],
                culprit_ids=culprits,
                message_en="Empty Combat Pill Belt: `pill-smoke` / `Alchemist's Heart` has 0 combat pills slotted in belt.",
                message_vi="Túi đan chiến đấu trống: `Đan Yên` / `Đan Tâm` chưa nạp đan dược vào túi chiến đấu.",
                badge="ENGINE_SYSTEM_GAP",
            )
        )

    # =========================================================================
    # LINT-B12 (P1 -> P0 via sim): Multi-stance friction, rooted+thorn-rain, non-rolled coin-shot poacher
    # (0.4 runtime protects empowers from cheap rolled coin-shot & enforces <35% qi guard;
    #  E5 runtime allows up to 2 coexisting stances via stance_group / coexists_with)
    # =========================================================================
    state_stance_entries: list[tuple[str, dict[str, Any]]] = []
    for a in active_arts:
        aid = str(a.get("id") or "")
        if "stance" not in [str(t).lower() for t in (a.get("tags") or [])]:
            continue
        if aid in COEXISTING_STANCE_IDS:
            continue
        st_list = [s for s in (a.get("states") or []) if isinstance(s, dict) and s.get("id")]
        if not st_list:
            continue  # Counter-based stance (no StateDef slot occupied; coexists freely)
        state_stance_entries.append((aid, st_list[0]))
    b12_reasons: list[tuple[str, str, list[str]]] = []
    colliding_stances: list[str] = []
    if len(state_stance_entries) >= 2:
        for idx_i in range(len(state_stance_entries)):
            aid_i, st_i = state_stance_entries[idx_i]
            for idx_j in range(idx_i + 1, len(state_stance_entries)):
                aid_j, st_j = state_stance_entries[idx_j]
                if not _states_can_coexist(st_i, st_j):
                    if aid_i not in colliding_stances:
                        colliding_stances.append(aid_i)
                    if aid_j not in colliding_stances:
                        colliding_stances.append(aid_j)
        if not colliding_stances and len(state_stance_entries) > 2:
            colliding_stances = [aid for aid, _ in state_stance_entries]
    if colliding_stances:
        b12_reasons.append((
            f"Multi-Stance Friction: {len(colliding_stances)} non-coexisting stances ({', '.join(colliding_stances)}) overwrite each other.",
            f"Xung đột thế đứng: {len(colliding_stances)} chiêu thế đứng ({', '.join(colliding_stances)}) ghi đè lẫn nhau.",
            [f"art:{x}" for x in colliding_stances],
        ))
    if "rooted-form" in active_art_ids and "thorn-rain" in active_art_ids:
        b12_reasons.append((
            "Stance Suppression: `rooted-form` suppresses `thorn-rain` while active.",
            "Thế đứng khóa chiêu: `Trát Căn Thế` tạm khóa `Kinh Cức Vũ` khi đang bật.",
            ["art:rooted-form", "art:thorn-rain"],
        ))
    if "coin-shot" in non_rolled_art_ids and "coin" not in all_art_tags_canon:
        has_next_hit_empower = any(bool(a.get("empower")) for a in active_arts) or "assay-the-ore" in active_art_ids
        if has_next_hit_empower:
            b12_reasons.append((
                "1.0s Charge Poacher: non-rolled `coin-shot` consumes next-hit empowers/guaranteed crits.",
                "Cướp cường hóa đòn kế: `Tiền Tiêu` chủ động hồi 1,0 giây dễ ăn mất cường hóa đòn kế/bạo kích chắc chắn.",
                ["art:coin-shot"],
            ))

    sim_escalate_b12 = False
    if isinstance(sim_entry, dict):
        if float(sim_entry.get("self_counter_resets") or 0.0) >= 2.0:
            sim_escalate_b12 = True
        if float(sim_entry.get("self_silence_uptime_pct") or 0.0) > 25.0:
            sim_escalate_b12 = True
        if float(sim_entry.get("empower_waste_pct") or 0.0) > 50.0:
            sim_escalate_b12 = True
        if float(sim_entry.get("dead_cast_ratio") or 0.0) > 40.0:
            sim_escalate_b12 = True

    if b12_reasons:
        sev = "P0" if sim_escalate_b12 else "P1"
        msg_en, msg_vi, culprits = b12_reasons[0]
        warnings.append(
            make_warning(
                rule_id="LINT-B12",
                severity=sev,
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="red_strikethrough" if sev == "P0" else "amber_conflict_chip",
                target_slot=culprits[0],
                culprit_ids=culprits,
                message_en=msg_en,
                message_vi=msg_vi,
            )
        )
    elif sim_escalate_b12:
        warnings.append(
            make_warning(
                rule_id="LINT-B12",
                severity="P0",
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="red_strikethrough",
                target_slot="sim_telemetry",
                culprit_ids=["sim:SIM_SELF_WIPE"],
                message_en="Live Sim Escalation: excessive self-counter wipes, silence uptime, or empower waste (>50%).",
                message_vi="Cảnh báo mô phỏng thực chiến: tự xóa bộ đếm, tự câm lặng hoặc lãng phí cường hóa (>50%).",
            )
        )

    # =========================================================================
    # LINT-B13 (P1): Empty notable OR standalone effectless unique named relic
    # =========================================================================
    empty_notables = [
        f"tree:{tid}"
        for tid in valid_targets
        if not (nodes_by_id.get(tid) or {}).get("mods") and not (nodes_by_id.get(tid) or {}).get("effect")
    ]
    if empty_notables:
        warnings.append(
            make_warning(
                rule_id="LINT-B13",
                severity="P1",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="amber_conflict_chip",
                target_slot=empty_notables[0],
                culprit_ids=empty_notables,
                message_en=f"Empty Đạo Đồ Notable: {', '.join(empty_notables)} grants 0 mods and 0 effects.",
                message_vi=f"Nút Đạo Đồ rỗng: {', '.join(empty_notables)} không có chỉ số lẫn hiệu ứng.",
            )
        )

    standalone_empty_items: list[str] = []
    for nid in equipped_named_ids:
        it = named_by_id.get(nid) or {}
        if it.get("unique") is True and nid not in piece_to_sets:
            has_any_feat = bool(
                (it.get("effects") or [])
                or (it.get("arts") or [])
                or (it.get("wards") or [])
                or (it.get("reserve_arts") or [])
            )
            if not has_any_feat:
                standalone_empty_items.append(f"item:{nid}")
    if standalone_empty_items:
        warnings.append(
            make_warning(
                rule_id="LINT-B13",
                severity="P1",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="amber_conflict_chip",
                target_slot=standalone_empty_items[0],
                culprit_ids=standalone_empty_items,
                message_en=f"Standalone Effectless Relic: {', '.join(standalone_empty_items)} has 0 effects/arts/wards/reserves and no set.",
                message_vi=f"Pháp bảo độc bản trống cơ chế: {', '.join(standalone_empty_items)} không có hiệu ứng/chiêu/bộ.",
            )
        )

    # =========================================================================
    # LINT-B14 (P1): Wasted reserve_eff_pct w/ 0 reserves, or ward bonus w/ 0 wards/ward arts
    # =========================================================================
    res_eff = float(unscoped_totals.get("reserve_eff_pct", 0.0))
    if res_eff >= 8.0 and int(ctx.get("reserve_arts_count") or 0) == 0:
        # Note: a reserve art may also exist via effect.reserve in combat_effects.json
        has_eff_reserve = any(bool((effects_lib.get(en) or {}).get("reserve")) for en in held_effect_names)
        if not has_eff_reserve:
            warnings.append(
                make_warning(
                    rule_id="LINT-B14",
                    severity="P1",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="match_pill",
                    target_slot="reserve_arts",
                    culprit_ids=["stat:reserve_eff_pct"],
                    message_en=f"Wasted Reserve Budget: +{res_eff:.0f}% `reserve_eff_pct` with 0 compiled reserve arts.",
                    message_vi=f"Lãng phí chỉ số dự trữ: +{res_eff:.0f}% `reserve_eff_pct` nhưng có 0 chiêu dự trữ.",
                )
            )

    ward_bonus_val = sum(float(unscoped_totals.get(wk, 0.0)) for wk in WARD_BONUS_STATS)
    if ward_bonus_val > 0.0 and not has_shield_or_ward:
        warnings.append(
            make_warning(
                rule_id="LINT-B14",
                severity="P1",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="match_pill",
                target_slot="wards",
                culprit_ids=[f"stat:{wk}" for wk in sorted(WARD_BONUS_STATS) if unscoped_totals.get(wk, 0.0) > 0.0],
                message_en="Wasted Ward Budget: ward-specific stat bonuses with 0 wards or ward/shield arts.",
                message_vi="Lãng phí chỉ số hộ thuẫn: có chỉ số hộ thuẫn nhưng không có pháp bảo/chiêu hộ thuẫn.",
            )
        )

    # =========================================================================
    # LINT-B15 (BADGE [CLONE_CLUSTER]): Same-sect >=3 Jaccard>=0.85 or Heroines >=2 >=0.80
    # =========================================================================
    if peer_clone_info:
        warnings.append(
            make_warning(
                rule_id="LINT-B15",
                severity="BADGE",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="dev_badge",
                target_slot="techniques",
                culprit_ids=[f"peer:{x}" for x in (peer_clone_info.get("peers") or [])],
                message_en=f"Clone Cluster: shares >=85% identical art bar with {peer_clone_info['cluster_size'] - 1} sect/heroine peer(s).",
                message_vi=f"Trùng khuôn lối tu: trùng >=85% bộ chiêu với {peer_clone_info['cluster_size'] - 1} nhân vật cùng tông/hồng nhan.",
                badge="CLONE_CLUSTER",
            )
        )

    # =========================================================================
    # LINT-B16 (BADGE [UNDERSTATURED]): Heroine/NA w/ 0 named gear, or Tier A / s2 < 35% eff Elo
    # =========================================================================
    eff_elo_pct = float(ctx.get("eff_elo_pct", ctx.get("realm_elo_pct", 0.0)) or 0.0)
    global_rank = ctx.get("global_rank")
    is_top5 = global_rank is not None and int(global_rank) <= 5
    is_heroine = bool(ctx.get("is_heroine"))
    named_cnt = int(ctx.get("named_gear_count") or 0)
    understatured_reasons: list[str] = []
    if (is_heroine or realm in ("nguyen_anh", "hoa_than")) and named_cnt == 0:
        understatured_reasons.append("0_named_gear")
    if (tier == "A" or is_heroine or stage >= 2) and eff_elo_pct < 0.35 and not is_top5 and ctx.get("elo") is not None:
        understatured_reasons.append("low_stage_elo")
    if understatured_reasons:
        warnings.append(
            make_warning(
                rule_id="LINT-B16",
                severity="BADGE",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="stature_badge",
                target_slot="gear" if "0_named_gear" in understatured_reasons else "elo",
                culprit_ids=understatured_reasons,
                message_en=f"Understatured Flagship: {', '.join(understatured_reasons)} (eff_elo_pct={eff_elo_pct*100:.1f}%, named={named_cnt}).",
                message_vi=f"Chưa xứng tầm vị thế: {', '.join(understatured_reasons)} (Elo={eff_elo_pct*100:.1f}%, bảo vật hữu danh={named_cnt}).",
                badge="UNDERSTATURED",
            )
        )

    # =========================================================================
    # LINT-B17 (P0): Cross-art reset wipes from non-rolled authored arts
    # (0.2 runtime exempts rolled common base weapons; 0.4 runtime caps plant-the-stele at >=3 / <35% qi)
    # =========================================================================
    if "the-handle-points-east" in active_art_ids:
        non_metal: list[str] = []
        for a in non_rolled_arts:
            aid_s = str(a.get("id") or "")
            if not aid_s or aid_s == "the-handle-points-east":
                continue
            ac_m = art_ctx_by_id.get(aid_s) or {}
            els_c = set(ac_m.get("els_canon") or set())
            if a.get("element"):
                els_c.add(canon_tag(str(a["element"])))
            tgs_c = set(ac_m.get("tags_canon") or set()) | {canon_tag(t) for t in (a.get("tags") or [])}
            if "metal" not in els_c and "metal" not in tgs_c:
                non_metal.append(aid_s)
        if non_metal:
            warnings.append(
                make_warning(
                    rule_id="LINT-B17",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot="art:the-handle-points-east",
                    culprit_ids=["art:the-handle-points-east"] + [f"art:{x}" for x in non_metal[:3]],
                    message_en=f"Cross-Art Counter Wipe: authored non-Metal art(s) ({', '.join(non_metal[:3])}) reset `the-handle-points-east`.",
                    message_vi=f"Xóa bộ đếm chéo: chiêu chủ động phi-Kim ({', '.join(non_metal[:3])}) làm mất chuỗi `Đẩu Bính Chỉ Đông`.",
                )
            )

    if "remnant-next-movement" in active_art_ids and not _has_protect_counter(held_effect_names, effects_lib):
        other_songs = [
            str(a.get("id") or "")
            for a in non_rolled_arts
            if str(a.get("id") or "") != "remnant-next-movement"
            and "song" in [str(t).lower() for t in (a.get("tags") or [])]
        ]
        if other_songs:
            warnings.append(
                make_warning(
                    rule_id="LINT-B17",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot="art:remnant-next-movement",
                    culprit_ids=["art:remnant-next-movement"] + [f"art:{x}" for x in other_songs[:3]],
                    message_en=f"Sequence Reset Wipe: other authored `[song]` art(s) ({', '.join(other_songs[:3])}) reset `remnant-next-movement`.",
                    message_vi=f"Đứt chuỗi nhạc phổ: chiêu `[âm luật]` khác ({', '.join(other_songs[:3])}) làm đứt `Tàn Phổ Kế Khúc`.",
                )
            )

    # =========================================================================
    # LINT-B18 (P0): Wrong-holder unique named relic (holder == different living cast_id)
    # =========================================================================
    for nid in equipped_named_ids:
        it = named_by_id.get(nid) or {}
        holder = str(it.get("holder") or "").strip()
        if holder and holder != cast_id and holder in people_by_id:
            if bool(people_by_id[holder].get("alive", True)):
                warnings.append(
                    make_warning(
                        rule_id="LINT-B18",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="padlock",
                        target_slot=f"item:{nid}",
                        culprit_ids=[f"item:{nid}", f"holder:{holder}"],
                        message_en=f"Wrong-Holder Unique Relic: `{nid}` belongs to living character `{holder}`.",
                        message_vi=f"Trùng chủ pháp bảo độc bản: `{nid}` thuộc sở hữu của nhân vật đang sống `{holder}`.",
                    )
                )

    # =========================================================================
    # LINT-B19 (P0): Channel / unscoped tree disjointness
    # (0.3 runtime evaluates min(foe_hp_share, foe_soul_share) for add-a-voice when caster has a Soul art)
    # =========================================================================
    if "add-a-voice" in active_art_ids and len(dmg_arts) == 0 and len(soul_arts) == 0:
        warnings.append(
            make_warning(
                rule_id="LINT-B19",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="art:add-a-voice",
                culprit_ids=["art:add-a-voice"],
                message_en="Unreachable Threshold Trigger: `add-a-voice` triggers on foe HP or Soul drops, but 0 active arts deal HP or Soul damage.",
                message_vi="Ngưỡng kích hoạt bất khả thi: `Gia Thanh` cần địch tụt khí huyết hoặc thần hồn, nhưng có 0 chiêu gây sát thương.",
            )
        )

    heal_pct_tot = float(unscoped_totals.get("healing_pct", 0.0))
    if heal_pct_tot >= 10.0 and not has_heal:
        warnings.append(
            make_warning(
                rule_id="LINT-B19",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="tree",
                culprit_ids=["stat:healing_pct"],
                message_en=f"Unscoped Dead Healing Tree: +{heal_pct_tot:.1f}% `healing_pct` with 0 healing arts or heal effects.",
                message_vi=f"Nhánh trị liệu chết: +{heal_pct_tot:.1f}% hiệu quả trị liệu nhưng có 0 chiêu/hiệu ứng hồi máu.",
            )
        )

    curse_eff_tot = float(unscoped_totals.get("curse_effect_pct", 0.0))
    if curse_eff_tot >= 15.0 and not has_curse:
        warnings.append(
            make_warning(
                rule_id="LINT-B19",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="tree",
                culprit_ids=["stat:curse_effect_pct"],
                message_en=f"Unscoped Dead Curse Tree: +{curse_eff_tot:.1f}% `curse_effect_pct` with 0 curse producers.",
                message_vi=f"Nhánh chú thuật chết: +{curse_eff_tot:.1f}% hiệu quả chú thuật nhưng có 0 nguồn tạo chú.",
            )
        )

    status_dur_tot = float(unscoped_totals.get("status_duration_pct", 0.0))
    if status_dur_tot >= 25.0 and len(active_statuses) == 0:
        warnings.append(
            make_warning(
                rule_id="LINT-B19",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="tree",
                culprit_ids=["stat:status_duration_pct"],
                message_en=f"Unscoped Dead Status Tree: +{status_dur_tot:.1f}% `status_duration_pct` with 0 status producers.",
                message_vi=f"Nhánh trạng thái chết: +{status_dur_tot:.1f}% thời lượng trạng thái nhưng có 0 nguồn tạo trạng thái.",
            )
        )

    # =========================================================================
    # LINT-B20 (P1): Weapon-base homograph (base:mao anchor on spear/cavalry; base:cham needle on bow)
    # =========================================================================
    p_rec = people_by_id.get(cast_id) or {}
    flavor_blob = " ".join(
        str(x or "")
        for x in (
            p_rec.get("role"),
            p_rec.get("appearance"),
            ctx.get("note"),
            ctx.get("main_tech"),
        )
    ).lower()
    for g in gear_list:
        base_k = str(g.get("base") or "")
        if g.get("named"):
            base_k = str((named_by_id.get(str(g["named"])) or {}).get("base") or base_k)
        if base_k == "mao":
            is_spear_cavalry = bool(
                re.search(r"\b(spear|lance|lancer|cavalry|horse|steppe|halberd)\b", flavor_blob)
                or "spear" in all_art_tags_canon
            )
            is_naval = bool(re.search(r"\b(anchor|fleet|ship|ferry|boat|river|sea|harbour|harbor|port|sail)\b", flavor_blob))
            if is_spear_cavalry and not is_naval:
                warnings.append(
                    make_warning(
                        rule_id="LINT-B20",
                        severity="P1",
                        fix_layer="ENGINE_SYSTEM_GAP",
                        ui_widget="amber_conflict_chip",
                        target_slot="gear:base:mao",
                        culprit_ids=["base:mao"],
                        message_en="Weapon-Base Homograph: `base:mao` (ship anchor, 6s CD) assigned to a spear/cavalry character.",
                        message_vi="Nhầm đồng âm loại vũ khí: `base:mao` (mỏ neo tàu, hồi 6s) gắn cho nhân vật thương/kỵ binh.",
                    )
                )
        elif base_k == "cham":
            if "bow" in all_art_tags_canon or re.search(r"\b(bow|archer|arrow|hunters-reach)\b", flavor_blob):
                warnings.append(
                    make_warning(
                        rule_id="LINT-B20",
                        severity="P1",
                        fix_layer="ENGINE_SYSTEM_GAP",
                        ui_widget="amber_conflict_chip",
                        target_slot="gear:base:cham",
                        culprit_ids=["base:cham"],
                        message_en="Weapon-Base Homograph: `base:cham` (needle) assigned to an archer/bow kit.",
                        message_vi="Nhầm loại vũ khí: `base:cham` (châm) gắn thay cho cung tiễn.",
                    )
                )

    # =========================================================================
    # LINT-B21 (P0): Clock reachability failure
    # =========================================================================
    # Compute global effective art speed multiplier (art_speed_pct from traits/tree/gear)
    spd_pct = float(unscoped_totals.get("art_speed_pct", 0.0))
    speed_mult = max(0.25, 1.0 + spd_pct / 100.0)

    def _eff_cd(art_dict: dict[str, Any]) -> float:
        raw_cd = float(art_dict.get("cooldown") or 0.0)
        if raw_cd <= 0.0:
            return 0.0
        # Add matching scoped art_speed_pct if any (respecting 0.1 tag aliasing & converted elements)
        extra_spd = 0.0
        aid_k = str(art_dict.get("id") or "")
        ac_k = art_ctx_by_id.get(aid_k)
        if ac_k:
            a_tags = set(ac_k.get("match_tags_canon") or ac_k.get("tags_canon") or set()) | set(ac_k.get("els_canon") or set())
        else:
            a_tags = {canon_tag(t) for t in (art_dict.get("tags") or [])}
            a_el = canon_tag(str(art_dict.get("element") or ""))
            if a_el:
                a_tags.add(a_el)
            a_tags = expand_aliased_tags(a_tags, raw_cd)
        for _src, sk, val, sc in scoped_rows:
            if sk == "art_speed_pct":
                if all(canon_tag(t) in a_tags for t in sc):
                    extra_spd += val
        m = max(0.25, 1.0 + (spd_pct + extra_spd) / 100.0)
        return raw_cd / m

    # 1. Read Aloud (vk-readers-pair): 3 Soul casts within 6.0s window
    if "Read Aloud" in held_effect_set:
        soul_cds = [_eff_cd(a) for a in soul_arts if float(a.get("cooldown") or 0.0) > 0.0]
        min_t = min_time_to_N_casts(3, soul_cds)
        if min_t > 6.0 + 1e-6:
            culprits = [f"art:{a['id']}" for a in soul_arts[:2]]
            if "meridian_scar" in (traits.get("health") or []):
                culprits.append("trait:meridian_scar")
            warnings.append(
                make_warning(
                    rule_id="LINT-B21",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="amber_conflict_chip",
                    target_slot="set:vk-readers-pair",
                    culprit_ids=culprits,
                    message_en=f"Impossible Window Math: `Read Aloud` needs 3 Soul casts in 6.0s (shortest cadence: {min_t:.2f}s).",
                    message_vi=f"Cửa sổ bất khả thi: `Lãng Độc` cần 3 chiêu Hồn trong 6,0 giây (nhịp nhanh nhất: {min_t:.2f} giây).",
                )
            )

    # 2. the-pot-is-finished: 8s posture vs 8.5s buff stack window (+Q data parity: 6.0s -> 8.5s)
    if "the-pot-is-finished" in active_art_ids:
        pot_cd = _eff_cd(arts_lib.get("the-pot-is-finished") or {})
        fw_cds = [
            _eff_cd(a)
            for a in active_arts
            if str(a.get("id") or "") != "the-pot-is-finished"
            and canon_tag(str(a.get("element") or "")) in ("fire", "water")
            and float(a.get("cooldown") or 0.0) > 0.0
        ]
        has_f_art = any(canon_tag(str(a.get("element") or "")) == "fire" and a.get("id") != "the-pot-is-finished" for a in active_arts)
        has_w_art = any(canon_tag(str(a.get("element") or "")) == "water" and a.get("id") != "the-pot-is-finished" for a in active_arts)
        if not (has_f_art and has_w_art) or (pot_cd > 8.5 + 1e-6 and len(fw_cds) < 2):
            warnings.append(
                make_warning(
                    rule_id="LINT-B21",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="amber_conflict_chip",
                    target_slot="art:the-pot-is-finished",
                    culprit_ids=["art:the-pot-is-finished"],
                    message_en="Clock/Posture Window Failure: `the-pot-is-finished` (8s posture / 8.5s stack window) lacks both Fire & Water cycle cadence.",
                    message_vi="Lệch nhịp cửa sổ: `Ký Tế` (thế 8s / cửa sổ 8,5s) thiếu đủ cả chiêu Hỏa và Thủy xoay vòng kịp thời.",
                )
            )

    # 3. Solo a-branch-in-spring (+Q data parity: growth window widened 4.0s -> 5.5s)
    if "a-branch-in-spring" in active_art_ids:
        other_wood_poison = [
            a for a in active_arts
            if str(a.get("id") or "") != "a-branch-in-spring"
            and (
                "poison" in [str(t).lower() for t in (a.get("tags") or [])]
                or (canon_tag(str(a.get("element") or "")) == "wood" and bool(a.get("debuff")))
            )
        ]
        branch_cd = _eff_cd(arts_lib.get("a-branch-in-spring") or {})
        if not other_wood_poison and branch_cd > 5.5 + 1e-6:
            warnings.append(
                make_warning(
                    rule_id="LINT-B21",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="amber_conflict_chip",
                    target_slot="art:a-branch-in-spring",
                    culprit_ids=["art:a-branch-in-spring"],
                    message_en=f"Impossible Window Math: solo `a-branch-in-spring` ({branch_cd:.2f}s CD > 5.5s window) cannot refresh its own Wood poison cadence.",
                    message_vi=f"Cửa sổ bất khả thi: `Xuân Chi` đơn lẻ (hồi {branch_cd:.2f}s > cửa sổ 5,5s) không thể tự duy trì nhịp độc Mộc.",
                )
            )

    # 4. Single-art Sundered / Metal-buff clock decay (e.g. lieu_thinh_kim 4.5s > 3.0s)
    if len(active_arts) == 1 and active_arts:
        sole_a = active_arts[0]
        sole_cd = _eff_cd(sole_a)
        for st_obj in sole_a.get("statuses") or []:
            if isinstance(st_obj, dict) and float(st_obj.get("dur") or 0.0) > 0.0:
                dur = float(st_obj["dur"])
                if sole_cd > dur + 0.5:
                    warnings.append(
                        make_warning(
                            rule_id="LINT-B21",
                            severity="P0",
                            fix_layer="BUILD_AUTHOR_BUG",
                            ui_widget="amber_conflict_chip",
                            target_slot=f"art:{sole_a['id']}",
                            culprit_ids=[f"art:{sole_a['id']}"],
                            message_en=f"Decay Exceeds Cooldown: `{sole_a['id']}` ({sole_cd:.2f}s CD) outlasts its own `{st_obj.get('id')}` ({dur:.1f}s).",
                            message_vi=f"Hồi chiêu dài hơn thời lượng trạng thái: `{sole_a['id']}` ({sole_cd:.2f}s) dài hơn `{st_obj.get('id')}` ({dur:.1f}s).",
                        )
                    )
                    break

    # =========================================================================
    # LINT-B22 (P0 Stub Cap <= 3.5): 0-win-con / <=1 active art / sole art once_per_fight
    # =========================================================================
    has_dot_or_free_hit = (
        ("fire", "debuff") in active_stacks
        or ("wood", "debuff") in active_stacks
        or "bleed" in active_statuses
        or ("cloud-in-the-pool" in active_art_ids and len(other_echoable_arts) >= 1)
        or any(
            isinstance(act, dict)
            and (
                "free_hit" in act
                or "return_damage" in act
                or (isinstance(act.get("summon"), dict) and float(act["summon"].get("c") or 0.0) > 0.0)
            )
            for a in active_arts
            for ef in (a.get("effects") or []) if isinstance(ef, dict)
            for act in (ef.get("do") or [])
        )
        or any(
            isinstance(act, dict)
            and (
                "free_hit" in act
                or "return_damage" in act
                or (isinstance(act.get("summon"), dict) and float(act["summon"].get("c") or 0.0) > 0.0)
            )
            for en in held_effect_names
            for rec in ((effects_lib.get(en) or {}).get("records") or []) if isinstance(rec, dict)
            for act in (rec.get("do") or [])
        )
    )
    zero_win_con = (
        len(dmg_arts) == 0
        and len([a for a in active_arts if float(a.get("soul_pct") or 0.0) > 0.0 or float(a.get("soul_part") or 0.0) > 0.0]) == 0
        and not has_dot_or_free_hit
        and heal_arts_count < 2
        and len(owned_beasts) == 0
    )
    sole_once_per_fight = len(active_arts) == 1 and (active_arts[0].get("id") in ONCE_PER_FIGHT_ART_IDS)
    is_single_art_stub = len(active_arts) <= 1

    if is_single_art_stub or sole_once_per_fight or zero_win_con:
        reason_parts = []
        if is_single_art_stub:
            reason_parts.append(f"active_arts={len(active_arts)}")
        if sole_once_per_fight:
            reason_parts.append("sole_art_once_per_fight")
        if zero_win_con:
            reason_parts.append("zero_win_condition")
        warnings.append(
            make_warning(
                rule_id="LINT-B22",
                severity="P0",
                fix_layer="BUILD_AUTHOR_BUG",
                ui_widget="red_strikethrough",
                target_slot="techniques",
                culprit_ids=[f"art:{a['id']}" for a in active_arts] or ["techniques:empty"],
                message_en=f"Stub / Zero-Win-Condition Floor: {', '.join(reason_parts)} (hard-capped Craft <= 3.5).",
                message_vi=f"Khung chiêu quá mỏng / không có điều kiện thắng: {', '.join(reason_parts)} (trần Craft <= 3,5).",
            )
        )

    # =========================================================================
    # LINT-B23 (P1): False-clean telemetry — attack_pct[el] matching ONLY c_art == 0 arts
    # =========================================================================
    dmg_els_canon: set[str] = set()
    for a in all_combat_arts:
        if float(a.get("c_art") or 0.0) > 0.0 or float(a.get("soul_pct") or 0.0) > 0.0:
            aid_d = str(a.get("id") or "")
            ac_d = art_ctx_by_id.get(aid_d)
            if ac_d:
                dmg_els_canon.update(ac_d.get("els_canon") or set())
                dmg_els_canon.update(ac_d.get("match_tags_canon") or ac_d.get("tags_canon") or set())
            else:
                el = str(a.get("element") or "").strip().lower()
                if el:
                    dmg_els_canon.add(canon_tag(el))
                for tg in a.get("tags") or []:
                    dmg_els_canon.add(canon_tag(tg))
    false_clean_srcs: list[str] = []
    for src, sk, val, sc in scoped_rows:
        if sk == "attack_pct" and val > 0.0:
            req_els = [canon_tag(scope_el[t]) for t in sc if t in scope_el]
            if req_els:
                # Matches some art in all_art_tags_canon, yet NO damaging art has that element!
                if any(e in all_art_tags_canon for e in req_els) and not any(e in dmg_els_canon for e in req_els):
                    false_clean_srcs.append(f"{src}:attack_pct{sc}")
    if false_clean_srcs:
        warnings.append(
            make_warning(
                rule_id="LINT-B23",
                severity="P1",
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="match_pill",
                target_slot="scoped_mods",
                culprit_ids=false_clean_srcs[:4],
                message_en=f"False-Clean Telemetry: `attack_pct` matches only zero-damage (`c_art == 0`) art(s): {', '.join(false_clean_srcs[:2])}.",
                message_vi=f"Đánh giá khớp ảo: `attack_pct` chỉ khớp chiêu không sát thương (`c_art == 0`): {', '.join(false_clean_srcs[:2])}.",
            )
        )

    # =========================================================================
    # LINT-B24 (SPLIT P0 / P1): Authored fast-art disruption, Wall-mode self-disable,
    # pure-penalty unique relic (0.2 exempts rolled common base weapons; 0.3 resolved Held Rest
    # into Rest-as-Charge and bypassed self-debuff status_resist_pct)
    # =========================================================================
    # 1. Non-rolled authored fast damaging art breaking Counterweight Palm pans / Serve a Term / Bar the Gate
    fast_authored = [
        a for a in non_rolled_arts
        if 0.0 < float(a.get("cooldown") or 99.0) <= 2.5 and float(a.get("c_art") or 0.0) > 0.0
    ]
    if fast_authored:
        if "counterweight-palm" in active_art_ids:
            non_em_fast = []
            for a in fast_authored:
                aid_f = str(a.get("id") or "")
                if aid_f == "counterweight-palm":
                    continue
                ac_f = art_ctx_by_id.get(aid_f) or {}
                els_f = set(ac_f.get("els_canon") or set())
                if a.get("element"):
                    els_f.add(canon_tag(str(a["element"])))
                if not (els_f & {"earth", "metal"}):
                    non_em_fast.append(a)
            if non_em_fast:
                warnings.append(
                    make_warning(
                        rule_id="LINT-B24",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="red_strikethrough",
                        target_slot="art:counterweight-palm",
                        culprit_ids=["art:counterweight-palm"] + [f"art:{a['id']}" for a in non_em_fast],
                        message_en=f"Fast Art Pan-Break: authored `{non_em_fast[0]['id']}` empties `counterweight-palm` Earth/Metal pans.",
                        message_vi=f"Chiêu nhanh phá cân bằng: `{non_em_fast[0]['id']}` làm rỗng đĩa cân `Thừa Trọng Chưởng`.",
                    )
                )

    # 2. Wall-mode bind-the-flame disabling The Lamp Flares on low-damage bar (on_thu_dang, yen_thinh_dang)
    btf_effects = (arts_lib.get("bind-the-flame") or {}).get("effects") or []
    btf_has_fuse_auto_branch = any(
        isinstance(e, dict) and str(e.get("id") or "") == "bind-the-flame-fuse"
        for e in btf_effects
    )
    if "bind-the-flame" in active_art_ids and "The Lamp Flares" in held_effect_set and not btf_has_fuse_auto_branch:
        if len(dmg_arts) <= 2:
            warnings.append(
                make_warning(
                    rule_id="LINT-B24",
                    severity="P0",
                    fix_layer="ENGINE_SYSTEM_GAP",
                    ui_widget="red_strikethrough",
                    target_slot="art:bind-the-flame",
                    culprit_ids=["art:bind-the-flame", "effect:The Lamp Flares"],
                    message_en="Wall-Mode Self-Disable: default Wall-mode `bind-the-flame` prevents seals from breaking, disabling `The Lamp Flares` on a low-damage bar.",
                    message_vi="Tự vô hiệu hóa kích nổ: `Trói Lửa` mặc định chế độ Tường ngăn ấn vỡ, vô hiệu hóa `Đăng Bùng` trên bộ chiêu ít sát thương.",
                )
            )

    # 3. Pure-penalty unique item (negative HP/core stat + 0 runnable combat effect records)
    for nid in equipped_named_ids:
        it = named_by_id.get(nid) or {}
        if it.get("unique") is not True:
            continue
        has_hp_pen = any(
            isinstance(m, dict) and str(m.get("key") or "") == "khi_huyet_pct" and float(m.get("value") or 0.0) < 0.0
            for m in (it.get("modifiers") or [])
        )
        if has_hp_pen:
            effs = it.get("effects") or []
            has_runnable = any(
                bool((effects_lib.get(_short_eff_name(e)) or {}).get("records"))
                and not (effects_lib.get(_short_eff_name(e)) or {}).get("not_run")
                for e in effs
            )
            if not has_runnable and not (it.get("arts") or []) and not (it.get("wards") or []):
                warnings.append(
                    make_warning(
                        rule_id="LINT-B24",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="red_strikethrough",
                        target_slot=f"item:{nid}",
                        culprit_ids=[f"item:{nid}"],
                        message_en=f"Pure-Penalty Unique Relic: `{nid}` carries a negative HP penalty with 0 runnable combat upside.",
                        message_vi=f"Pháp bảo độc bản chỉ có phạt: `{nid}` trừ khí huyết nhưng không có hiệu ứng chiến đấu kích hoạt.",
                    )
                )

    # =========================================================================
    # LINT-B25 (P1): Locked-payoff orphaned stack, bio-exclusion contradiction, rigid root lockout
    # =========================================================================
    # 1. Locked-payoff stack in a slotted canon (payoff art exists in canon at unlock_layer > current_layer)
    for tobj in ctx.get("all_tech_entries") or []:
        tid_s = str(tobj.get("tech") or "").strip()
        cur_lay = int(tobj.get("layer") or 1)
        tpl = cp_by_id.get(tid_s) or {}
        locked_aids = {
            str(ab.get("ability_id") or "")
            for ab in (tpl.get("abilities") or [])
            if isinstance(ab, dict) and int(ab.get("unlock_layer", 1)) > cur_lay
        }
        for buildup_id, payoff_id, _fam in LOCKED_PAYOFF_PAIRS:
            if buildup_id in active_art_ids and payoff_id in locked_aids and payoff_id not in active_art_ids:
                warnings.append(
                    make_warning(
                        rule_id="LINT-B25",
                        severity="P1",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="padlock",
                        target_slot=f"tech:{tid_s}",
                        culprit_ids=[f"art:{buildup_id}", f"locked:{payoff_id}"],
                        message_en=f"Locked-Payoff Orphaned Stack: `{buildup_id}` builds stacks whose payoff `{payoff_id}` is locked above layer {cur_lay}.",
                        message_vi=f"Tích tầng thiếu chiêu kích nổ: `{buildup_id}` tích tầng nhưng chiêu kết liễu `{payoff_id}` bị khóa trên tầng {cur_lay}.",
                    )
                )

    # 2. Bio / role explicit root exclusion contradiction (e.g. "root with no Ice" taking Ice/Frost notable)
    role_text = str(p_rec.get("role") or "").lower()
    m_excl = re.search(r"\b(?:root\s+with\s+no|with\s+no|lacks)\s+(ice|fire|water|wood|metal|earth|thunder|lightning|dark|light|wind)\b", role_text)
    if m_excl:
        excl_el = canon_tag(m_excl.group(1))
        for tid in valid_targets:
            nd = nodes_by_id.get(tid) or {}
            n_area = str(nd.get("area") or "").lower()
            n_name = str(nd.get("name") or "").lower()
            n_mod_els = {
                canon_tag(t)
                for m in (nd.get("mods") or []) if isinstance(m, dict)
                for t in (m.get("scope") or [])
            }
            if excl_el in n_mod_els or (excl_el == "ice" and ("frost" in n_name or "ice" in n_name or "bang" in n_area)):
                warnings.append(
                    make_warning(
                        rule_id="LINT-B25",
                        severity="P1",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="amber_conflict_chip",
                        target_slot=f"tree:{tid}",
                        culprit_ids=[f"tree:{tid}", f"bio_no_{excl_el}"],
                        message_en=f"Bio-Exclusion Contradiction: bio specifies `no {excl_el}` yet tree takes `{nd.get('name')}`.",
                        message_vi=f"Mâu thuẫn tiểu sử: tiểu sử ghi rõ không có `{excl_el}` nhưng Đạo Đồ chọn `{nd.get('name')}`.",
                    )
                )
                break

    # 3. Rigid CongPhap.usable() family-canon root lockout documented in build note (unless adapted_copy is used)
    note_text = str(ctx.get("note") or "")
    has_adapted_copy = any(bool(t.get("adapted_copy")) for t in (ctx.get("all_tech_entries") or []))
    if not has_adapted_copy and ("CongPhap.usable" in note_text or ("stand-in" in note_text.lower() and "lacks" in note_text.lower())):
        warnings.append(
            make_warning(
                rule_id="LINT-B25",
                severity="P1",
                fix_layer="ENGINE_SYSTEM_GAP",
                ui_widget="amber_conflict_chip",
                target_slot=f"tech:{main_tech}",
                culprit_ids=[f"tech:{main_tech}"],
                message_en="Rigid Family-Canon Root Lockout: build note flags a stand-in canon due to `CongPhap.usable()` root lock (needs `adapted_copy`).",
                message_vi="Khóa công pháp gia tộc cứng nhắc: ghi chú chỉ ra phải dùng công pháp thay thế do `CongPhap.usable()` (cần `adapted_copy`).",
                badge="ENGINE_SYSTEM_GAP",
            )
        )

    # =========================================================================
    # Optional Live Sim-Telemetry P0/P1 Overlay (assets/data/cast_sim_telemetry.json)
    # =========================================================================
    if isinstance(sim_entry, dict):
        dormant_rules = list(sim_entry.get("dormant_rules") or [])
        if dormant_rules:
            # Exempt known ENGINE_SYSTEM_GAP pill-only rules
            non_exempt = [r for r in dormant_rules if "pill" not in str(r).lower() and "alchemist" not in str(r).lower()]
            if non_exempt:
                warnings.append(
                    make_warning(
                        rule_id="SIM-DORMANT",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="red_strikethrough",
                        target_slot="sim_telemetry",
                        culprit_ids=[f"sim:{x}" for x in non_exempt[:4]],
                        message_en=f"Live Sim Dormant Rule (`SIM_DORMANT_RULE`): 0 activations across benchmark duels for {', '.join(non_exempt[:3])}.",
                        message_vi=f"Hiệu ứng không kích khi thực chiến (`SIM_DORMANT_RULE`): 0 lần kích hoạt cho {', '.join(non_exempt[:3])}.",
                    )
                )
        if float(sim_entry.get("oom_uptime_pct") or 0.0) > 30.0:
            warnings.append(
                make_warning(
                    rule_id="SIM-OOM",
                    severity="P0",
                    fix_layer="BUILD_AUTHOR_BUG",
                    ui_widget="red_strikethrough",
                    target_slot="sim_telemetry",
                    culprit_ids=["sim:SIM_OOM_LOCK"],
                    message_en=f"Live Sim OOM Lock (`SIM_OOM_LOCK`): OOM uptime {float(sim_entry['oom_uptime_pct']):.1f}% > 30%.",
                    message_vi=f"Cạn linh lực thực chiến (`SIM_OOM_LOCK`): thời gian cạn khí {float(sim_entry['oom_uptime_pct']):.1f}% > 30%.",
                )
            )
        comp_up = sim_entry.get("companion_uptime_pct")
        if comp_up is not None and len(companion_mod_srcs) >= 3:
            cu_val = float(comp_up)
            if cu_val <= 0.0:
                warnings.append(
                    make_warning(
                        rule_id="LINT-B08",
                        severity="P0",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="red_strikethrough",
                        target_slot="companions",
                        culprit_ids=["sim:companion_uptime_0"],
                        message_en="Live Sim 0% Companion Uptime with >=3 companion mods.",
                        message_vi="Thực chiến 0% thời lượng linh thú với >=3 dòng chỉ số linh thú.",
                    )
                )
            elif cu_val < 50.0:
                warnings.append(
                    make_warning(
                        rule_id="SIM-COMPANION",
                        severity="P1",
                        fix_layer="BUILD_AUTHOR_BUG",
                        ui_widget="amber_conflict_chip",
                        target_slot="companions",
                        culprit_ids=["sim:companion_uptime_low"],
                        message_en=f"Low Companion Uptime: {cu_val:.1f}% (<50%) with >=3 companion mods.",
                        message_vi=f"Thời lượng linh thú thấp: {cu_val:.1f}% (<50%) với >=3 dòng chỉ số linh thú.",
                    )
                )
        if float(sim_entry.get("matchup_polarity_spread") or 0.0) > 75.0:
            warnings.append(
                make_warning(
                    rule_id="SIM-POLARIZED",
                    severity="BADGE",
                    fix_layer="ENGINE_SYSTEM_GAP",
                    ui_widget="dev_badge",
                    target_slot="sim_telemetry",
                    culprit_ids=["sim:matchup_polarity"],
                    message_en=f"Polarized Matchup Spread: {float(sim_entry['matchup_polarity_spread']):.1f}pp (>75pp).",
                    message_vi=f"Kèo đấu phân cực mạnh: biên độ thắng {float(sim_entry['matchup_polarity_spread']):.1f}pp (>75pp).",
                    badge="POLARIZED",
                )
            )

    sev_rank = {"P0": 0, "P1": 1, "BADGE": 2}
    warnings.sort(key=lambda w: (sev_rank.get(w["severity"], 9), w["rule_id"], w["target_slot"]))
    return warnings


def lint_all_builds(repo_root: Path | str | None = None) -> dict[str, dict[str, Any]]:
    """Run LINT-B01..B25 across every character in world_history.json via assign_build_levels."""
    # Deferred import to avoid circular module initialization
    this_dir = Path(__file__).resolve().parent
    if str(this_dir) not in sys.path:
        sys.path.insert(0, str(this_dir))
    import assign_build_levels as abl  # noqa: E402

    metrics = abl.compute_cast_build_metrics(repo_root)
    payload: dict[str, dict[str, Any]] = {}
    for cid, m in metrics.items():
        if m.get("kind") != "living" or not m.get("has_build"):
            continue
        payload[cid] = {
            "cast_id": cid,
            "v3_version": "3.1",
            "build_depth": m["build_level"],
            "v3_craft_score": m["v3_craft_score"],
            "synergy_score": m["synergy_score"],
            "viability_score": m["viability_score"],
            "clarity_score": m["clarity_score"],
            "v3_mimic_tier": m["v3_mimic_tier"],
            "stature_badge": m["stature_badge"],
            "role_tag": m["role_tag"],
            "dev_badges": m["dev_badges"],
            "synergy_links": m["synergy_links"],
            "preflight_warnings": m["preflight_warnings"],
        }
    return payload


def _run_selftest() -> int:
    """Fast deterministic unit self-test covering clock math + synthetic rule checks."""
    # 1. Clock reachability math
    assert abs(min_time_to_N_casts(3, [3.12]) - 6.24) < 1e-3, "van_nhan_huong 3 casts @ 3.12s must be 6.24s"
    assert abs(min_time_to_N_casts(3, [3.0]) - 6.0) < 1e-3, "1 art @ 3.0s -> 6.0s"
    assert abs(min_time_to_N_casts(3, [3.12, 3.12]) - 3.12) < 1e-3, "2 arts @ 3.12s -> 3.12s"
    assert math.isinf(min_time_to_N_casts(3, [])), "0 arts -> inf"

    # 2. Peer clone index
    peers = {
        "a": {"alive": True, "has_build": True, "sect": "s1", "is_heroine": False, "non_rolled_art_ids": {"x", "y", "z"}},
        "b": {"alive": True, "has_build": True, "sect": "s1", "is_heroine": False, "non_rolled_art_ids": {"x", "y", "z"}},
        "c": {"alive": True, "has_build": True, "sect": "s1", "is_heroine": False, "non_rolled_art_ids": {"x", "y", "z"}},
        "d": {"alive": True, "has_build": True, "sect": "s1", "is_heroine": False, "non_rolled_art_ids": {"p", "q", "r"}},
    }
    clones = build_peer_clone_index(peers)
    assert set(clones.keys()) == {"a", "b", "c"}, f"unexpected clone keys: {clones}"

    # 3. Warning schema invariant
    w = make_warning(
        rule_id="LINT-B01",
        severity="P0",
        fix_layer="BUILD_AUTHOR_BUG",
        ui_widget="red_strikethrough",
        target_slot="techniques",
        culprit_ids=["only_tag"],
        message_en="test en",
        message_vi="test vi",
    )
    assert w["blocks_mimic"] is True
    assert set(w.keys()) >= {"rule_id", "severity", "fix_layer", "ui_widget", "target_slot", "culprit_ids", "message_en", "message_vi", "blocks_mimic"}
    print("SELFTEST PASS: clock math, clone cluster detection, and warning schema verified.")
    return 0


def _print_report(payload: dict[str, dict[str, Any]]) -> None:
    by_rule_sev: Counter[tuple[str, str, str]] = Counter()
    p0_chars = 0
    p1_chars = 0
    badge_chars = 0
    for rec in payload.values():
        ws = rec["preflight_warnings"]
        if any(w["severity"] == "P0" for w in ws):
            p0_chars += 1
        if any(w["severity"] == "P1" for w in ws):
            p1_chars += 1
        if any(w["severity"] == "BADGE" for w in ws):
            badge_chars += 1
        for w in ws:
            by_rule_sev[(w["rule_id"], w["severity"], w["fix_layer"])] += 1

    print(f"=== COMPILED BUILD LINTER REPORT (LINT-B01..B25) | n={len(payload)} living authored builds ===")
    print(f"  Builds with >=1 P0 trap:  {p0_chars:4d}")
    print(f"  Builds with >=1 P1 warn:  {p1_chars:4d}")
    print(f"  Builds with >=1 Badge:    {badge_chars:4d}")
    print(f"\n{'Rule':12s} {'Sev':6s} {'Fix Layer':20s} {'Hits':>6s}")
    print("-" * 48)
    for (rid, sev, fl), cnt in sorted(by_rule_sev.items()):
        print(f"{rid:12s} {sev:6s} {fl:20s} {cnt:6d}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Deterministic static CI linter (LINT-B01..B25) for compiled builds.")
    parser.add_argument("--selftest", action="store_true", help="Run built-in unit self-tests.")
    parser.add_argument("--report", action="store_true", help="Print grouped lint report across all living builds.")
    parser.add_argument("--check", action="store_true", help="Validate linter output schema across all living builds.")
    parser.add_argument("--fail-on-p0", action="store_true", help="With --check, exit 1 if any P0 BUILD_AUTHOR_BUG is present.")
    parser.add_argument("--json", dest="json_out", metavar="PATH", help="Write Unified Pre-Flight Warning JSON to PATH.")
    args = parser.parse_args(argv)

    if args.selftest:
        rc = _run_selftest()
        if rc != 0:
            return rc
        if not (args.report or args.check or args.json_out):
            return 0

    if not (args.report or args.check or args.json_out or args.selftest):
        args.report = True

    payload = lint_all_builds(REPO_ROOT)

    if args.json_out:
        out_path = Path(args.json_out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(
            json.dumps({"v3_version": "3.1", "count": len(payload), "builds": payload}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        print(f"JSON OK: wrote {len(payload)} build preflight records to {out_path}")

    if args.report:
        _print_report(payload)

    if args.check:
        p0_author = 0
        p0_engine = 0
        p1_total = 0
        req_keys = {"rule_id", "severity", "fix_layer", "ui_widget", "target_slot", "culprit_ids", "message_en", "message_vi", "blocks_mimic"}
        for cid, rec in payload.items():
            for w in rec["preflight_warnings"]:
                missing = req_keys - set(w.keys())
                if missing:
                    print(f"SCHEMA FAIL: {cid} warning {w.get('rule_id')} missing {missing}", file=sys.stderr)
                    return 1
                if w["severity"] == "P0":
                    if w["fix_layer"] == "BUILD_AUTHOR_BUG":
                        p0_author += 1
                    else:
                        p0_engine += 1
                elif w["severity"] == "P1":
                    p1_total += 1
        print(
            f"CHECK PASS: {len(payload)} living builds linted "
            f"(P0 author={p0_author}, P0 engine={p0_engine}, P1={p1_total})."
        )
        if args.fail_on_p0 and p0_author > 0:
            return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
