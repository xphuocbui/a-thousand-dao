#!/usr/bin/env python3
"""Diagnostic CLI for detecting systematically undertuned and overtuned game components.

Analyzes all living character builds across ``assets/data/world_history.json`` and
``assets/data/cast_ratings.json`` using Pass 3 (v3.1) metrics from
``assign_build_levels.compute_cast_build_metrics()`` and static data from
``lint_compiled_builds.load_game_data()``.

Three complementary diagnostic signals:
  - Signal 1 — Same-Stage Elo Residual by Component (``ΔElo = elo - median_elo(realm, stage)``):
      Aggregates over clean (``P0 == 0``) living builds (and separately over clean high-synergy
      builds ``syn >= 7.0``) across five component categories:
        * ``main_tech`` (min N >= 3)
        * ``art``       (active non-vanilla arts, min N >= 4)
        * ``keystone``  (min N >= 3)
        * ``item_set``  (min N >= 3)
        * ``archetype`` (min N >= 10)
      Flags ``UNDERTUNED_COMPONENT`` when ``n_clean >= min_n``,
      ``mean_stage_delta <= --under-delta`` (-2000), ``frac_below_1500 >= 0.70``, and
      ``mean_synergy >= 6.0``.
      Flags ``OVERTUNED_COMPONENT`` when ``n_clean >= min_n``,
      ``mean_stage_delta >= --over-delta`` (+3000), and ``frac_above_2000 >= 0.70``.
  - Signal 2 — High-Synergy / Collapsed-Elo Divergence (``syn >= 7.5``, ``P0 == 0``,
      ``ΔElo <= -3500``):
      Lists individual high-synergy builds whose combat Elo still collapses, grouped by
      shared ``main_tech`` and ``keystone``, tagging ``COMPONENT_UNDERTUNED`` (peers also
      collapse) vs ``INDIVIDUAL_BUILD_GAP`` (peers on the same canon perform normally).
  - Signal 3 — Optional ``--telemetry`` Fight-Trace Root-Cause Tagger:
      Compiles representative users of top flagged undertuned components (or lowest-residual
      components when zero are flagged) through ``tools/design/combat_sim/fight.py`` and
      runs deterministic fights against the realm's neutral ``typical[r]`` reference fighter,
      reporting ``oom_pct``, ``idle_pct``, ``avg_fight_sec``, ``win_rate``, and
      ``root_cause_tag`` (``OOM_STARVED``, ``COOLDOWN_IDLE``, ``LOW_DPS``, ``FRAGILE_EHP``,
      or ``HEALTHY``).

CLI flags:
  --report          Human-readable ranked markdown/terminal report (default).
  --json <path>     Write full structured JSON payload to <path>.
  --telemetry       Run fight-trace telemetry on top flagged components (or lowest-residual).
  --selftest        Verify deterministic execution & schema (exit 0 on pass).
"""

from __future__ import annotations

import argparse
import copy
import json
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

# Ensure sibling imports work whether invoked as script or module
_THIS_DIR = Path(__file__).resolve().parent
if str(_THIS_DIR) not in sys.path:
    sys.path.insert(0, str(_THIS_DIR))

import assign_build_levels as abl  # noqa: E402
import lint_compiled_builds as lcb  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[3]
CAST_RATINGS_REL = Path("assets/data/cast_ratings.json")
WORLD_HISTORY_REL = Path("assets/data/world_history.json")
REF_FIGHTERS_REL = Path("assets/data/combat_reference_fighters.json")
REALMS_REL = Path("assets/data/cultivation_realms.json")
COMBAT_LIB_REL = Path("assets/data/combat_library.json")

SCHEMA_VERSION = 1

COMPONENT_TYPES: tuple[str, ...] = (
    "main_tech",
    "art",
    "keystone",
    "item_set",
    "archetype",
)

DEFAULT_MIN_N: dict[str, int] = {
    "main_tech": 3,
    "art": 4,
    "keystone": 3,
    "item_set": 3,
    "archetype": 10,
}

REALM_ORDER: dict[str, int] = {
    "luyen_khi": 0,
    "truc_co": 1,
    "ket_dan": 2,
    "nguyen_anh": 3,
    "hoa_than": 4,
}

_SIM_LOADED = False
_SIM_MODS: dict[str, Any] = {}


def _load_json(path: Path) -> Any:
    with path.open("r", encoding="utf-8") as fh:
        return json.load(fh)


def _extract_active_arts_and_keystones(
    cb: dict[str, Any],
    data: dict[str, Any],
) -> tuple[list[str], list[int], list[str]]:
    """Mirror assign_build_levels.py extraction of active non-vanilla arts, keystones, and held effects."""
    cp_by_id = data["cp_by_id"]
    named_by_id = data["named_by_id"]
    sets_list = data["sets_list"]
    set_min_pieces = data["set_min_pieces"]
    nodes_by_id = data["nodes_by_id"]
    arts_lib = data["arts_lib"]
    lib_items = data["lib_items"]
    lib_tech_effects = data["lib_tech_effects"]
    effects_lib = data["effects_lib"]

    main_obj = cb.get("main") if isinstance(cb.get("main"), dict) else {}
    main_tech = str(main_obj.get("tech") or "").strip()
    aux_list = [
        a for a in (cb.get("aux") or [])
        if isinstance(a, dict) and str(a.get("tech") or "").strip()
    ]
    all_tech_entries = ([main_obj] if main_tech else []) + aux_list

    all_unlocked_art_dicts: list[dict[str, Any]] = []
    seen_lib_arts: set[str] = set()
    held_effect_names: list[str] = []

    for tobj in all_tech_entries:
        tid = str(tobj.get("tech") or "").strip()
        lay = int(tobj.get("layer") or 1)
        tpl = cp_by_id.get(tid)
        if not tpl:
            continue
        for ab in tpl.get("abilities") or []:
            if isinstance(ab, dict) and int(ab.get("unlock_layer", 1)) <= lay:
                aid = str(ab.get("ability_id") or "").strip()
                if aid and aid in arts_lib and aid not in seen_lib_arts:
                    seen_lib_arts.add(aid)
                    all_unlocked_art_dicts.append(arts_lib[aid])
        te_list = tpl.get("effects") or lib_tech_effects.get(tid) or []
        for ef in te_list:
            if isinstance(ef, dict) and int(ef.get("unlock_layer", 1)) > lay:
                continue
            ename = lcb._short_eff_name(ef)
            if ename:
                held_effect_names.append(ename)

    gear_list = [g for g in (cb.get("gear") or []) if isinstance(g, dict)]
    equipped_named_ids: list[str] = []
    for g in gear_list:
        raw_nid = g.get("named")
        if raw_nid:
            nid_str = str(raw_nid)
            if nid_str in named_by_id:
                equipped_named_ids.append(nid_str)

    for nid in equipped_named_ids:
        it = named_by_id[nid]
        litem = lib_items.get(nid) or {}
        for aid in litem.get("arts") or []:
            aid_s = str(aid)
            if aid_s in arts_lib and aid_s not in seen_lib_arts:
                seen_lib_arts.add(aid_s)
                all_unlocked_art_dicts.append(arts_lib[aid_s])
        for aobj in it.get("arts") or []:
            aid_s = str(aobj.get("id") if isinstance(aobj, dict) else aobj)
            if aid_s in arts_lib and aid_s not in seen_lib_arts:
                seen_lib_arts.add(aid_s)
                all_unlocked_art_dicts.append(arts_lib[aid_s])
        for ef in it.get("effects") or []:
            ename = lcb._short_eff_name(ef)
            if ename:
                held_effect_names.append(ename)

    eq_named_set = set(equipped_named_ids)
    for st in sets_list:
        pieces = st.get("pieces") or []
        if not pieces:
            continue
        matched_pcs = sum(1 for pc in pieces if pc in eq_named_set)
        if matched_pcs >= set_min_pieces:
            for bn in st.get("bonuses") or []:
                if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched_pcs and bn.get("effect"):
                    ename = lcb._short_eff_name(bn["effect"])
                    if ename:
                        held_effect_names.append(ename)

    tree = cb.get("tree") if isinstance(cb.get("tree"), dict) else {}
    raw_targets = tree.get("targets") if isinstance(tree.get("targets"), list) else []
    keystone_ids: list[int] = []
    seen_ks: set[int] = set()
    for tid in raw_targets:
        if isinstance(tid, int) and tid in nodes_by_id:
            nd = nodes_by_id[tid]
            if nd.get("kind") == "keystone" and tid not in seen_ks:
                seen_ks.add(tid)
                keystone_ids.append(tid)
            if nd.get("effect"):
                ename = lcb._short_eff_name(nd["effect"])
                if ename:
                    held_effect_names.append(ename)

    only_tags: list[str] = []
    for ename in held_effect_names:
        ed = effects_lib.get(ename)
        if isinstance(ed, dict) and not ed.get("not_run") and ed.get("only_tag"):
            only_tags.append(str(ed["only_tag"]).strip().lower())

    active_arts = list(all_unlocked_art_dicts)
    for ot in only_tags:
        active_arts = [
            a for a in active_arts
            if ot in [str(t).lower() for t in (a.get("tags") or [])]
        ]

    active_art_ids = [str(a["id"]) for a in active_arts if a.get("id")]
    return active_art_ids, keystone_ids, held_effect_names


def build_component_dataset(
    repo_root: Path | str | None = None,
) -> dict[str, Any]:
    """Load live metrics, world_history, and cast_ratings and build per-character component rows."""
    root = Path(repo_root).resolve() if repo_root is not None else REPO_ROOT
    data = lcb.load_game_data(root)
    metrics = abl.compute_cast_build_metrics(root)
    cast_ratings = _load_json(root / CAST_RATINGS_REL)
    world_history = _load_json(root / WORLD_HISTORY_REL)

    ratings_entries: dict[str, Any] = cast_ratings.get("entries") or {}
    cast_builds: dict[str, Any] = world_history.get("cast_builds") or {}
    people: list[dict[str, Any]] = world_history.get("people") or []

    # Compute exact same-(realm, stage) medians over living people (fallback to realm median if bucket < 5)
    realm_elos: dict[str, list[float]] = defaultdict(list)
    stage_elos: dict[tuple[str, int], list[float]] = defaultdict(list)
    for p in people:
        if not bool(p.get("alive", True)):
            continue
        pk = str(p.get("key") or "")
        r_name = str(p.get("realm") or "")
        cb_p = cast_builds.get(pk) if isinstance(cast_builds.get(pk), dict) else {}
        st_num = int(cb_p.get("stage", p.get("stage", 0)) or 0)
        ev = (ratings_entries.get(pk) or {}).get("base")
        if ev is not None:
            ef = float(ev)
            realm_elos[r_name].append(ef)
            stage_elos[(r_name, st_num)].append(ef)

    realm_medians: dict[str, float] = {
        r_name: float(statistics.median(vals))
        for r_name, vals in realm_elos.items()
        if vals
    }
    stage_medians: dict[tuple[str, int], float] = {
        rs: float(statistics.median(vals))
        for rs, vals in stage_elos.items()
        if len(vals) >= 5
    }

    cp_by_id = data["cp_by_id"]
    arts_lib = data["arts_lib"]
    nodes_by_id = data["nodes_by_id"]
    sets_by_id = data["sets_by_id"]

    display_names: dict[str, dict[str, str]] = {
        "main_tech": {tid: str(t.get("name") or tid) for tid, t in cp_by_id.items()},
        "art": {aid: str(a.get("name") or aid) for aid, a in arts_lib.items()},
        "keystone": {
            str(nid): str(nd.get("name") or nid)
            for nid, nd in nodes_by_id.items()
            if nd.get("kind") == "keystone"
        },
        "item_set": {sid: str(s.get("name") or sid) for sid, s in sets_by_id.items()},
        "archetype": {},
    }

    rows: list[dict[str, Any]] = []
    for key in sorted(metrics.keys()):
        m = metrics[key]
        if m.get("kind") != "living" or not m.get("has_build"):
            continue
        elo_raw = (ratings_entries.get(key) or {}).get("base")
        if elo_raw is None:
            elo_raw = m.get("elo")
        if elo_raw is None:
            continue
        elo = float(elo_raw)
        realm = str(m.get("realm") or "")
        stage = int(m.get("stage") or 0)
        peer_med = stage_medians.get((realm, stage), realm_medians.get(realm))
        if peer_med is None:
            continue
        stage_delta = round(elo - peer_med, 1)

        cb = cast_builds.get(key) if isinstance(cast_builds.get(key), dict) else {}
        active_art_ids, keystone_ids, _ = _extract_active_arts_and_keystones(cb, data)
        arch = str(m.get("archetype") or "").strip()
        if arch:
            display_names["archetype"].setdefault(arch, arch)

        rows.append(
            {
                "key": key,
                "name": str(m.get("name") or key),
                "realm": realm,
                "stage": stage,
                "elo": round(elo, 1),
                "stage_median": round(peer_med, 1),
                "stage_delta": stage_delta,
                "p0_count": int(m.get("p0_count") or 0),
                "p1_count": int(m.get("p1_count") or 0),
                "synergy_score": float(m.get("synergy_score") or 0.0),
                "v3_craft_score": float(m.get("v3_craft_score") or 0.0),
                "role_tag": str(m.get("role_tag") or "COMBAT"),
                "stature_badge": str(m.get("stature_badge") or "HONEST"),
                "main_tech": str(m.get("main_tech") or "").strip(),
                "arts": active_art_ids,
                "keystones": [str(kid) for kid in keystone_ids],
                "item_sets": sorted(set(str(s) for s in (m.get("active_set_ids") or []) if s)),
                "archetype": arch,
                "expected_active_arts_count": int(m.get("active_non_vanilla_arts_count") or 0),
            }
        )

    return {
        "repo_root": root,
        "data": data,
        "rows": rows,
        "display_names": display_names,
        "summary_counts": {
            "total_cast_ratings_entries": len(ratings_entries),
            "cast_count": int(cast_ratings.get("cast_count") or 0),
            "beast_count": int(cast_ratings.get("beast_count") or 0),
            "living_builds_evaluated": len(rows),
            "clean_living_builds": sum(1 for r in rows if r["p0_count"] == 0),
            "clean_high_synergy_builds": sum(
                1 for r in rows if r["p0_count"] == 0 and r["synergy_score"] >= 7.0
            ),
            "p0_excluded_builds": sum(1 for r in rows if r["p0_count"] > 0),
        },
        "stage_medians": {f"{r}:s{s}": round(v, 1) for (r, s), v in sorted(stage_medians.items())},
        "realm_medians": {r: round(v, 1) for r, v in sorted(realm_medians.items())},
    }


def _aggregate_group(
    builds: list[dict[str, Any]],
) -> dict[str, Any]:
    """Compute residual and synergy summary stats over a non-empty list of build rows."""
    n = len(builds)
    if n == 0:
        return {
            "n": 0,
            "mean_stage_delta": None,
            "median_stage_delta": None,
            "min_stage_delta": None,
            "max_stage_delta": None,
            "frac_below_1500": 0.0,
            "frac_above_2000": 0.0,
            "mean_synergy": None,
            "mean_craft": None,
        }
    deltas = [float(b["stage_delta"]) for b in builds]
    syns = [float(b["synergy_score"]) for b in builds]
    crafts = [float(b["v3_craft_score"]) for b in builds]
    return {
        "n": n,
        "mean_stage_delta": round(sum(deltas) / n, 1),
        "median_stage_delta": round(float(statistics.median(deltas)), 1),
        "min_stage_delta": round(min(deltas), 1),
        "max_stage_delta": round(max(deltas), 1),
        "frac_below_1500": round(sum(1 for d in deltas if d <= -1500.0) / n, 4),
        "frac_above_2000": round(sum(1 for d in deltas if d >= 2000.0) / n, 4),
        "mean_synergy": round(sum(syns) / n, 2),
        "mean_craft": round(sum(crafts) / n, 2),
    }


def analyze_signal1(
    rows: list[dict[str, Any]],
    display_names: dict[str, dict[str, str]],
    *,
    under_delta: float = -2000.0,
    under_frac: float = 0.70,
    min_synergy: float = 6.0,
    over_delta: float = 3000.0,
    over_frac: float = 0.70,
    high_syn_floor: float = 7.0,
    min_n_map: dict[str, int] | None = None,
) -> dict[str, Any]:
    """Signal 1: Same-Stage Elo Residual by Component over clean (P0 == 0) living builds."""
    mins = dict(DEFAULT_MIN_N)
    if min_n_map:
        mins.update(min_n_map)

    clean_rows = [r for r in rows if int(r["p0_count"]) == 0]
    buckets: dict[str, dict[str, list[dict[str, Any]]]] = {
        ctype: defaultdict(list) for ctype in COMPONENT_TYPES
    }

    for r in clean_rows:
        if r.get("main_tech"):
            buckets["main_tech"][str(r["main_tech"])].append(r)
        for aid in sorted(set(r.get("arts") or [])):
            buckets["art"][str(aid)].append(r)
        for kid in sorted(set(r.get("keystones") or [])):
            buckets["keystone"][str(kid)].append(r)
        for sid in sorted(set(r.get("item_sets") or [])):
            buckets["item_set"][str(sid)].append(r)
        if r.get("archetype"):
            buckets["archetype"][str(r["archetype"])].append(r)

    by_type: dict[str, list[dict[str, Any]]] = {}
    undertuned_all: list[dict[str, Any]] = []
    overtuned_all: list[dict[str, Any]] = []
    hs_undertuned_all: list[dict[str, Any]] = []
    hs_overtuned_all: list[dict[str, Any]] = []
    index_lookup: dict[str, dict[str, dict[str, Any]]] = {ctype: {} for ctype in COMPONENT_TYPES}

    for ctype in COMPONENT_TYPES:
        min_n = int(mins[ctype])
        entries: list[dict[str, Any]] = []
        for cid, members in sorted(buckets[ctype].items()):
            all_stats = _aggregate_group(members)
            hs_members = [m for m in members if float(m["synergy_score"]) >= high_syn_floor]
            hs_stats = _aggregate_group(hs_members)

            n_clean = all_stats["n"]
            n_hs = hs_stats["n"]
            mean_d = all_stats["mean_stage_delta"]
            mean_s = all_stats["mean_synergy"]

            is_undertuned = bool(
                n_clean >= min_n
                and mean_d is not None
                and mean_d <= under_delta
                and all_stats["frac_below_1500"] >= under_frac
                and mean_s is not None
                and mean_s >= min_synergy
            )
            is_overtuned = bool(
                n_clean >= min_n
                and mean_d is not None
                and mean_d >= over_delta
                and all_stats["frac_above_2000"] >= over_frac
            )
            hs_undertuned = bool(
                n_hs >= min_n
                and hs_stats["mean_stage_delta"] is not None
                and hs_stats["mean_stage_delta"] <= under_delta
                and hs_stats["frac_below_1500"] >= under_frac
            )
            hs_overtuned = bool(
                n_hs >= min_n
                and hs_stats["mean_stage_delta"] is not None
                and hs_stats["mean_stage_delta"] >= over_delta
                and hs_stats["frac_above_2000"] >= over_frac
            )

            if is_undertuned:
                flag = "UNDERTUNED_COMPONENT"
            elif is_overtuned:
                flag = "OVERTUNED_COMPONENT"
            elif n_clean < min_n:
                flag = "BELOW_MIN_N"
            else:
                flag = "OK"

            ordered_members = sorted(members, key=lambda x: (float(x["stage_delta"]), str(x["key"])))
            rec: dict[str, Any] = {
                "component_type": ctype,
                "component_id": cid,
                "component_name": display_names.get(ctype, {}).get(cid, cid),
                "min_n": min_n,
                "flag": flag,
                "n_clean": n_clean,
                "mean_stage_delta": all_stats["mean_stage_delta"],
                "median_stage_delta": all_stats["median_stage_delta"],
                "min_stage_delta": all_stats["min_stage_delta"],
                "max_stage_delta": all_stats["max_stage_delta"],
                "frac_below_1500": all_stats["frac_below_1500"],
                "frac_above_2000": all_stats["frac_above_2000"],
                "mean_synergy": all_stats["mean_synergy"],
                "mean_craft": all_stats["mean_craft"],
                "high_synergy": {
                    "n_clean": n_hs,
                    "mean_stage_delta": hs_stats["mean_stage_delta"],
                    "median_stage_delta": hs_stats["median_stage_delta"],
                    "frac_below_1500": hs_stats["frac_below_1500"],
                    "frac_above_2000": hs_stats["frac_above_2000"],
                    "mean_synergy": hs_stats["mean_synergy"],
                    "undertuned": hs_undertuned,
                    "overtuned": hs_overtuned,
                },
                "member_keys": [str(x["key"]) for x in ordered_members],
                "worst_users": [
                    {
                        "key": str(x["key"]),
                        "name": str(x["name"]),
                        "realm": str(x["realm"]),
                        "stage": int(x["stage"]),
                        "stage_delta": float(x["stage_delta"]),
                        "synergy_score": float(x["synergy_score"]),
                    }
                    for x in ordered_members[:5]
                ],
            }
            entries.append(rec)
            index_lookup[ctype][cid] = rec
            if is_undertuned:
                undertuned_all.append(rec)
            if is_overtuned:
                overtuned_all.append(rec)
            if hs_undertuned and not is_undertuned:
                hs_undertuned_all.append(rec)
            if hs_overtuned and not is_overtuned:
                hs_overtuned_all.append(rec)

        entries.sort(
            key=lambda x: (
                0 if x["n_clean"] >= x["min_n"] else 1,
                float(x["mean_stage_delta"]) if x["mean_stage_delta"] is not None else 0.0,
                str(x["component_id"]),
            )
        )
        by_type[ctype] = entries

    undertuned_all.sort(
        key=lambda x: (float(x["mean_stage_delta"]), str(x["component_type"]), str(x["component_id"]))
    )
    overtuned_all.sort(
        key=lambda x: (-float(x["mean_stage_delta"]), str(x["component_type"]), str(x["component_id"]))
    )
    hs_undertuned_all.sort(
        key=lambda x: (
            float(x["high_synergy"]["mean_stage_delta"]),
            str(x["component_type"]),
            str(x["component_id"]),
        )
    )
    hs_overtuned_all.sort(
        key=lambda x: (
            -float(x["high_synergy"]["mean_stage_delta"]),
            str(x["component_type"]),
            str(x["component_id"]),
        )
    )

    return {
        "thresholds": {
            "under_delta": under_delta,
            "under_frac": under_frac,
            "min_synergy": min_synergy,
            "over_delta": over_delta,
            "over_frac": over_frac,
            "high_syn_floor": high_syn_floor,
            "min_n": mins,
        },
        "undertuned": undertuned_all,
        "overtuned": overtuned_all,
        "high_synergy_only_undertuned": hs_undertuned_all,
        "high_synergy_only_overtuned": hs_overtuned_all,
        "by_type": by_type,
        "_lookup": index_lookup,
    }


def analyze_signal2(
    rows: list[dict[str, Any]],
    signal1: dict[str, Any],
    display_names: dict[str, dict[str, str]],
    *,
    min_synergy: float = 7.5,
    max_stage_delta: float = -3500.0,
) -> dict[str, Any]:
    """Signal 2: High-Synergy / Collapsed-Elo Divergence (syn >= 7.5, P0 == 0, ΔElo <= -3500)."""
    lookup = signal1["_lookup"]
    mt_lookup = lookup.get("main_tech") or {}
    ks_lookup = lookup.get("keystone") or {}

    collapsed_rows = [
        r for r in rows
        if int(r["p0_count"]) == 0
        and float(r["synergy_score"]) >= min_synergy
        and float(r["stage_delta"]) <= max_stage_delta
    ]
    collapsed_rows.sort(key=lambda x: (float(x["stage_delta"]), -float(x["synergy_score"]), str(x["key"])))

    entries: list[dict[str, Any]] = []
    by_main_tech: dict[str, list[dict[str, Any]]] = defaultdict(list)
    by_keystone: dict[str, list[dict[str, Any]]] = defaultdict(list)

    for r in collapsed_rows:
        mt = str(r.get("main_tech") or "")
        mt_stat = mt_lookup.get(mt)
        ks_ids = [str(k) for k in (r.get("keystones") or [])]

        peer_reasons: list[str] = []
        mt_peer_collapse = False
        if mt_stat is not None:
            if mt_stat["flag"] == "UNDERTUNED_COMPONENT":
                mt_peer_collapse = True
                peer_reasons.append(
                    f"main_tech '{mt}' flagged UNDERTUNED (n={mt_stat['n_clean']}, "
                    f"mean={mt_stat['mean_stage_delta']:+.0f}, < -1500={mt_stat['frac_below_1500']:.0%})"
                )
            elif (
                mt_stat["n_clean"] >= mt_stat["min_n"]
                and (
                    float(mt_stat["mean_stage_delta"]) <= -1500.0
                    or float(mt_stat["frac_below_1500"]) >= 0.60
                )
            ):
                mt_peer_collapse = True
                peer_reasons.append(
                    f"main_tech '{mt}' peers struggle (n={mt_stat['n_clean']}, "
                    f"mean={mt_stat['mean_stage_delta']:+.0f}, < -1500={mt_stat['frac_below_1500']:.0%})"
                )

        ks_peer_collapse = False
        ks_summaries: list[dict[str, Any]] = []
        for kid in ks_ids:
            kstat = ks_lookup.get(kid)
            if kstat is None:
                continue
            ks_summaries.append(
                {
                    "id": kid,
                    "name": kstat["component_name"],
                    "n_clean": kstat["n_clean"],
                    "mean_stage_delta": kstat["mean_stage_delta"],
                    "frac_below_1500": kstat["frac_below_1500"],
                    "flag": kstat["flag"],
                }
            )
            if kstat["flag"] == "UNDERTUNED_COMPONENT":
                ks_peer_collapse = True
                peer_reasons.append(
                    f"keystone '{kstat['component_name']}' flagged UNDERTUNED (n={kstat['n_clean']}, "
                    f"mean={kstat['mean_stage_delta']:+.0f})"
                )
            elif (
                kstat["n_clean"] >= kstat["min_n"]
                and (
                    float(kstat["mean_stage_delta"]) <= -1500.0
                    or float(kstat["frac_below_1500"]) >= 0.60
                )
            ):
                ks_peer_collapse = True
                peer_reasons.append(
                    f"keystone '{kstat['component_name']}' peers struggle (n={kstat['n_clean']}, "
                    f"mean={kstat['mean_stage_delta']:+.0f}, < -1500={kstat['frac_below_1500']:.0%})"
                )

        if mt_peer_collapse or ks_peer_collapse:
            culprit_tag = "COMPONENT_UNDERTUNED"
            culprit_reason = "; ".join(peer_reasons)
        else:
            culprit_tag = "INDIVIDUAL_BUILD_GAP"
            if mt_stat is not None and mt_stat["n_clean"] >= mt_stat["min_n"]:
                culprit_reason = (
                    f"main_tech '{mt}' peers perform normally (n={mt_stat['n_clean']}, "
                    f"mean={mt_stat['mean_stage_delta']:+.0f}, med={mt_stat['median_stage_delta']:+.0f}, "
                    f"< -1500={mt_stat['frac_below_1500']:.0%})"
                )
            elif mt_stat is not None:
                culprit_reason = (
                    f"rare main_tech '{mt}' (n={mt_stat['n_clean']} < min_n={mt_stat['min_n']}); "
                    f"no shared keystone peer collapse"
                )
            else:
                culprit_reason = "no shared undertuned canon or keystone peers"

        item = {
            "key": r["key"],
            "name": r["name"],
            "realm": r["realm"],
            "stage": r["stage"],
            "elo": r["elo"],
            "stage_median": r["stage_median"],
            "stage_delta": r["stage_delta"],
            "synergy_score": r["synergy_score"],
            "v3_craft_score": r["v3_craft_score"],
            "role_tag": r["role_tag"],
            "archetype": r["archetype"],
            "main_tech": mt,
            "main_tech_name": display_names.get("main_tech", {}).get(mt, mt),
            "main_tech_peer_n": mt_stat["n_clean"] if mt_stat else 0,
            "main_tech_peer_mean_delta": mt_stat["mean_stage_delta"] if mt_stat else None,
            "main_tech_peer_median_delta": mt_stat["median_stage_delta"] if mt_stat else None,
            "main_tech_peer_frac_below_1500": mt_stat["frac_below_1500"] if mt_stat else None,
            "keystones": ks_summaries,
            "culprit_tag": culprit_tag,
            "culprit_reason": culprit_reason,
        }
        entries.append(item)
        by_main_tech[mt or "(none)"].append(item)
        if ks_ids:
            for kid in ks_ids:
                by_keystone[kid].append(item)

    def _summarize_groups(
        grouped: dict[str, list[dict[str, Any]]],
        ctype: str,
    ) -> list[dict[str, Any]]:
        out: list[dict[str, Any]] = []
        for gid, members in grouped.items():
            stat = lookup.get(ctype, {}).get(gid)
            n_comp_tag = sum(1 for x in members if x["culprit_tag"] == "COMPONENT_UNDERTUNED")
            group_tag = "COMPONENT_UNDERTUNED" if n_comp_tag > 0 else "INDIVIDUAL_BUILD_GAP"
            out.append(
                {
                    "group_id": gid,
                    "group_name": display_names.get(ctype, {}).get(gid, gid),
                    "collapsed_count": len(members),
                    "mean_collapsed_delta": round(
                        sum(float(x["stage_delta"]) for x in members) / len(members), 1
                    ),
                    "peer_n_clean": stat["n_clean"] if stat else 0,
                    "peer_mean_delta": stat["mean_stage_delta"] if stat else None,
                    "peer_median_delta": stat["median_stage_delta"] if stat else None,
                    "peer_frac_below_1500": stat["frac_below_1500"] if stat else None,
                    "culprit_tag": group_tag,
                    "members": [
                        {
                            "key": x["key"],
                            "name": x["name"],
                            "realm": x["realm"],
                            "stage": x["stage"],
                            "synergy_score": x["synergy_score"],
                            "stage_delta": x["stage_delta"],
                            "culprit_tag": x["culprit_tag"],
                        }
                        for x in members
                    ],
                }
            )
        out.sort(key=lambda g: (-g["collapsed_count"], g["mean_collapsed_delta"], str(g["group_id"])))
        return out

    return {
        "thresholds": {
            "min_synergy": min_synergy,
            "max_stage_delta": max_stage_delta,
        },
        "total_collapsed": len(entries),
        "component_undertuned_count": sum(
            1 for e in entries if e["culprit_tag"] == "COMPONENT_UNDERTUNED"
        ),
        "individual_build_gap_count": sum(
            1 for e in entries if e["culprit_tag"] == "INDIVIDUAL_BUILD_GAP"
        ),
        "entries": entries,
        "grouped_by_main_tech": _summarize_groups(by_main_tech, "main_tech"),
        "grouped_by_keystone": _summarize_groups(by_keystone, "keystone"),
    }


def _load_combat_sim(repo_root: Path, data: dict[str, Any]) -> dict[str, Any]:
    """Lazily load tools/design/combat_sim modules and sync shipped assets/data into fight._LIB."""
    global _SIM_LOADED
    if _SIM_LOADED:
        return _SIM_MODS

    sim_dir = repo_root / "tools" / "design" / "combat_sim"
    if str(sim_dir) not in sys.path:
        sys.path.insert(0, str(sim_dir))

    import engine as E  # noqa: E402
    import export_reference_fighters as ERF  # noqa: E402
    import fight as F  # noqa: E402
    import parity_export as P  # noqa: E402

    F._library()
    clib = _load_json(repo_root / COMBAT_LIB_REL)
    for aid, art in (clib.get("arts") or {}).items():
        F._LIB["arts"][aid] = copy.deepcopy(art)

    bases = F._LIB.setdefault("bases", {})
    items = F._LIB.setdefault("items", {})
    for iid, lit in (clib.get("items") or {}).items():
        role = str(lit.get("role") or "")
        role_base = f"_shipped_role_{role}"
        if role_base not in bases:
            bases[role_base] = {"id": role_base, "roles": [role] if role else []}
        if iid in items:
            cit = items[iid]
            cit["name"] = lit.get("name", cit.get("name", iid))
            cit["modifiers"] = copy.deepcopy(lit.get("modifiers", []))
            cit["effects"] = copy.deepcopy(lit.get("effects", []))
            if "art_tags" in lit:
                cit["arts"] = [{"tags": list(t)} for t in lit.get("art_tags", [])]
            if "wards" in lit:
                cit["wards"] = copy.deepcopy(lit.get("wards", []))
            if role and not (bases.get(cit.get("base"), {}).get("roles") or []):
                cit["base"] = role_base
        else:
            items[iid] = {
                "id": iid,
                "name": lit.get("name", iid),
                "base": role_base,
                "modifiers": copy.deepcopy(lit.get("modifiers", [])),
                "effects": copy.deepcopy(lit.get("effects", [])),
                "arts": [{"tags": list(t)} for t in lit.get("art_tags", [])],
                "wards": copy.deepcopy(lit.get("wards", [])),
                "reserve_arts": copy.deepcopy(lit.get("reserve_arts", [])),
            }

    techs = F._LIB.setdefault("techs", {})
    lib_tech_effects = data.get("lib_tech_effects") or {}
    for tid, tpl in (data.get("cp_by_id") or {}).items():
        teffs = list(tpl.get("effects") or lib_tech_effects.get(tid) or [])
        if tid not in techs:
            techs[tid] = {
                "id": tid,
                "name": tpl.get("name", tid),
                "layers": int(tpl.get("layers") or 10),
                "passives": copy.deepcopy(tpl.get("passives") or []),
                "effects": copy.deepcopy(teffs),
            }
        else:
            if not techs[tid].get("effects") and teffs:
                techs[tid]["effects"] = copy.deepcopy(teffs)

    ref_data = _load_json(repo_root / REF_FIGHTERS_REL)
    typical_builds = [
        P.to_build(rec, f"typical-r{idx}")
        for idx, rec in enumerate(ref_data["fighters"]["typical"])
    ]
    realms_data = _load_json(repo_root / REALMS_REL)
    stage_power_step = float((realms_data.get("ladder") or {}).get("stage_power_step", 0.15))

    _SIM_MODS.update(
        {
            "engine": E,
            "export_ref": ERF,
            "fight": F,
            "parity_export": P,
            "clib": clib,
            "typical_builds": typical_builds,
            "stage_power_step": stage_power_step,
        }
    )
    _SIM_LOADED = True
    return _SIM_MODS


def _compile_cast_member_for_sim(
    key: str,
    row: dict[str, Any],
    data: dict[str, Any],
    sim_mods: dict[str, Any],
    *,
    focus_type: str = "",
    focus_id: str = "",
) -> tuple[Any, int, list[str]]:
    """Compile a living cast member's component kit on a neutral post-Dao-Do chassis vs typical[r].

    Uses ``export_reference_fighters.post_dao_do_typical_file(r)`` so the tested kit
    (arts, purity, technique effects, keystone/tree effects, item & set effects) fights
    ``typical[r]`` on equal apples-to-apples base stats without double-counting raw stat
    passives or missing BFS Dao Do path nodes.
    """
    F = sim_mods["fight"]
    ERF = sim_mods["export_ref"]
    clib = sim_mods["clib"]

    r = REALM_ORDER.get(str(row["realm"]), 0)
    cb = (data.get("cast_builds") or {}).get(key) or {}
    base = copy.deepcopy(ERF.post_dao_do_typical_file(r))
    slots = int((clib.get("constants") or {}).get("slots_by_realm", [3, 4, 5, 6, 7])[r])

    cm = (data.get("ceng") or {}).get("CHARACTER_MODS") or {}
    scope_el = cm.get("scope_element") or {}
    effects_lib = data["effects_lib"]

    # Root purity
    purity: dict[str, float] = {}
    root_obj = cb.get("root") if isinstance(cb.get("root"), dict) else {}
    for bucket_k in ("elements", "variants"):
        bmap = root_obj.get(bucket_k) if isinstance(root_obj.get(bucket_k), dict) else {}
        for el_k, val in bmap.items():
            eng_el = scope_el.get(str(el_k).lower(), str(el_k).lower())
            fv = float(val or 0.0)
            if fv > 0.0:
                purity[eng_el] = fv

    # Technique effects + layers (mechanical effects only, no raw passive stat double-counting)
    main_obj = cb.get("main") if isinstance(cb.get("main"), dict) else {}
    main_tech = str(main_obj.get("tech") or "").strip()
    aux_list = [
        a for a in (cb.get("aux") or [])
        if isinstance(a, dict) and str(a.get("tech") or "").strip()
    ]
    cp_by_id = data["cp_by_id"]
    lib_tech_effects = data["lib_tech_effects"]
    tech_layers: dict[str, int] = {}
    tech_effects: list[str] = []
    seen_eff: set[str] = set()
    for tobj in ([main_obj] if main_tech else []) + aux_list:
        tid = str(tobj.get("tech") or "").strip()
        lay = int(tobj.get("layer") or 1)
        if not tid:
            continue
        tech_layers[tid] = lay
        tpl = cp_by_id.get(tid) or {}
        for ef in (tpl.get("effects") or lib_tech_effects.get(tid) or []):
            if isinstance(ef, dict) and int(ef.get("unlock_layer", 1)) > lay:
                continue
            ename = lcb._short_eff_name(ef)
            ed = effects_lib.get(ename)
            if ename and ename not in seen_eff and isinstance(ed, dict) and not ed.get("not_run"):
                seen_eff.add(ename)
                tech_effects.append(ename)

    # Active named item & set effects (mechanical effects only)
    named_by_id = data["named_by_id"]
    sets_list = data["sets_list"]
    set_min_pieces = data["set_min_pieces"]
    equipped_named_ids: list[str] = []
    for g in cb.get("gear") or []:
        if isinstance(g, dict) and g.get("named"):
            nid = str(g["named"])
            if nid in named_by_id:
                equipped_named_ids.append(nid)
    for nid in equipped_named_ids:
        for ef in named_by_id[nid].get("effects") or []:
            ename = lcb._short_eff_name(ef)
            ed = effects_lib.get(ename)
            if ename and ename not in seen_eff and isinstance(ed, dict) and not ed.get("not_run"):
                seen_eff.add(ename)
                tech_effects.append(ename)
    eq_named_set = set(equipped_named_ids)
    for st in sets_list:
        pcs = st.get("pieces") or []
        matched_pcs = sum(1 for pc in pcs if pc in eq_named_set)
        if pcs and matched_pcs >= set_min_pieces:
            for bn in st.get("bonuses") or []:
                if isinstance(bn, dict) and int(bn.get("pieces", 99)) <= matched_pcs and bn.get("effect"):
                    ename = lcb._short_eff_name(bn["effect"])
                    ed = effects_lib.get(ename)
                    if ename and ename not in seen_eff and isinstance(ed, dict) and not ed.get("not_run"):
                        seen_eff.add(ename)
                        tech_effects.append(ename)

    # Tree effects (keystones & notables)
    nodes_by_id = data["nodes_by_id"]
    tree = cb.get("tree") if isinstance(cb.get("tree"), dict) else {}
    tree_effects: list[str] = []
    seen_te: set[str] = set()
    for tid in tree.get("targets") or []:
        if not isinstance(tid, int) or tid not in nodes_by_id:
            continue
        nd = nodes_by_id[tid]
        if nd.get("effect"):
            ename = lcb._short_eff_name(nd["effect"])
            ed = effects_lib.get(ename)
            if ename and ename not in seen_te and ename not in seen_eff and isinstance(ed, dict) and not ed.get("not_run"):
                seen_te.add(ename)
                tree_effects.append(ename)

    # Active arts: ensure focused art (when testing an art component) is always slotted first
    arts_lib = F._LIB.get("arts", {})
    raw_arts = [a for a in (row.get("arts") or []) if a in arts_lib]
    if focus_type == "art" and focus_id in raw_arts:
        raw_arts = [focus_id] + [a for a in raw_arts if a != focus_id]
    art_entries = [{"lib": a} for a in raw_arts[:slots]]
    if not art_entries:
        art_entries = copy.deepcopy(base["arts"])

    inp: dict[str, Any] = dict(base)
    inp.update(
        {
            "name": str(key),
            "realm": r,
            "arts": art_entries,
            "tech_effects": tech_effects,
            "tech_layers": tech_layers,
            "tree_effects": tree_effects,
            "purity": purity,
            "stage_mult": 1.0,
        }
    )

    notes: list[str] = []
    exp = F.expand_library(inp)
    if len(exp.get("arts") or []) > slots:
        ord_kept = []
        free_kept = []
        for a in exp["arts"]:
            if isinstance(a, dict) and (a.get("talisman_free_slot") or a.get("free_slot_kind")):
                free_kept.append(a)
            elif len(ord_kept) < slots:
                ord_kept.append(a)
        exp["arts"] = ord_kept + free_kept
    build = F.to_build(exp, r, notes, str(key))
    return build, r, notes


def classify_telemetry_root_cause(
    *,
    win_rate: float,
    oom_pct: float,
    idle_pct: float,
    avg_fight_sec: float,
    dealt_ratio: float = 0.0,
) -> str:
    """Classify fight-trace telemetry into a deterministic root-cause tag."""
    if oom_pct >= 50.0:
        return "OOM_STARVED"
    if idle_pct >= 60.0 and oom_pct < 35.0:
        return "COOLDOWN_IDLE"
    if win_rate >= 0.45 and oom_pct < 35.0 and idle_pct < 45.0:
        return "HEALTHY"
    if oom_pct >= 35.0:
        return "OOM_STARVED"
    if idle_pct >= 45.0:
        return "COOLDOWN_IDLE"
    if win_rate < 0.45 and (avg_fight_sec <= 18.0 or (avg_fight_sec <= 22.0 and dealt_ratio >= 0.45)):
        return "FRAGILE_EHP"
    if win_rate < 0.45:
        return "LOW_DPS"
    return "HEALTHY"


def measure_build_telemetry(
    build: Any,
    enemy: Any,
    engine_mod: Any,
    *,
    seeds: int = 6,
) -> dict[str, Any]:
    """Run deterministic logged fights of ``build`` vs ``enemy`` and extract trace metrics."""
    qi_costs = [
        float(a.cost) * max(0.0, 1.0 - float(getattr(build, "cost_red", 0.0)))
        for a in getattr(build, "arts", [])
        if str(getattr(a, "pool", "qi")) == "qi" and float(getattr(a, "cost", 0.0)) > 0.0
    ]
    min_qi_cost_share = min(qi_costs) if qi_costs else 0.0

    wins = 0
    losses = 0
    draws = 0
    fight_secs: list[float] = []
    oom_fracs: list[float] = []
    idle_fracs: list[float] = []
    dealt_ratios: list[float] = []

    for s in range(1, max(1, seeds) + 1):
        res = engine_mod.fight(build, enemy, seed=s, order="random", log=True, telemetry=True)
        w = str(res.get("win") or "")
        if w == "A":
            wins += 1
        elif w == "B":
            losses += 1
        else:
            draws += 1

        t_sec = max(1.0, float(res.get("t") or 0.0))
        fight_secs.append(t_sec)

        a_end = res["A"]
        b_end = res["B"]
        dealt_ratios.append(float(a_end.dealt) / max(1.0, float(b_end.hp_max)))

        plog = res.get("plog") or []
        qi_thresh = max(
            0.05 * float(a_end.qi_max_val),
            min_qi_cost_share * float(a_end.qi_base),
        )
        pulse_total = 0
        pulse_oom = 0
        art_times: list[float] = []
        for ev in plog:
            if not ev:
                continue
            kind = ev[0]
            if kind == "pulse" and len(ev) >= 5 and ev[2] == "A":
                pulse_total += 1
                if min_qi_cost_share > 0.0 and float(ev[4]) < qi_thresh:
                    pulse_oom += 1
            elif kind == "art" and len(ev) >= 4 and ev[2] == "A":
                art_times.append(float(ev[1]) / 1000.0)

        if pulse_total > 0:
            oom_fracs.append(pulse_oom / pulse_total)
        elif a_end.dry_at is not None and t_sec > 0.0:
            oom_fracs.append(max(0.0, (t_sec - float(a_end.dry_at)) / t_sec))
        else:
            oom_fracs.append(0.0)

        # Idle time: fraction of fight spent in inter-cast gaps > 2.0 s
        art_times.sort()
        stamps = [0.0] + art_times + [t_sec]
        excess_idle = 0.0
        for i in range(1, len(stamps)):
            gap = stamps[i] - stamps[i - 1]
            if gap > 2.0:
                excess_idle += gap - 2.0
        idle_fracs.append(min(1.0, excess_idle / t_sec))

    n = len(fight_secs)
    win_rate = round((wins + 0.5 * draws) / n, 4)
    oom_pct = round(100.0 * sum(oom_fracs) / n, 1)
    idle_pct = round(100.0 * sum(idle_fracs) / n, 1)
    avg_fight_sec = round(sum(fight_secs) / n, 1)
    dealt_ratio = round(sum(dealt_ratios) / n, 3)
    tag = classify_telemetry_root_cause(
        win_rate=win_rate,
        oom_pct=oom_pct,
        idle_pct=idle_pct,
        avg_fight_sec=avg_fight_sec,
        dealt_ratio=dealt_ratio,
    )
    return {
        "seeds": n,
        "wins": wins,
        "losses": losses,
        "draws": draws,
        "win_rate": win_rate,
        "oom_pct": oom_pct,
        "idle_pct": idle_pct,
        "avg_fight_sec": avg_fight_sec,
        "dealt_ratio": dealt_ratio,
        "root_cause_tag": tag,
    }


def run_telemetry_for_components(
    dataset: dict[str, Any],
    signal1: dict[str, Any],
    *,
    top_n: int = 10,
    seeds: int = 6,
    max_reps: int = 3,
) -> dict[str, Any]:
    """Signal 3: Run deterministic fight-trace telemetry on top flagged (or lowest-residual) components."""
    root = dataset["repo_root"]
    data = dataset["data"]
    rows_by_key = {str(r["key"]): r for r in dataset["rows"]}

    flagged = list(signal1.get("undertuned") or [])
    if flagged:
        selection_mode = "flagged_undertuned"
        targets = flagged[:top_n]
    else:
        selection_mode = "fallback_lowest_residual"
        candidates: list[dict[str, Any]] = []
        for ctype in COMPONENT_TYPES:
            for rec in signal1["by_type"].get(ctype) or []:
                if rec["n_clean"] >= rec["min_n"] and rec["mean_stage_delta"] is not None:
                    candidates.append(rec)
        candidates.sort(
            key=lambda x: (float(x["mean_stage_delta"]), str(x["component_type"]), str(x["component_id"]))
        )
        targets = candidates[:top_n]

    sim_mods = _load_combat_sim(root, data)
    engine_mod = sim_mods["engine"]
    typical_builds = sim_mods["typical_builds"]

    results: list[dict[str, Any]] = []
    for comp in targets:
        mkeys = list(comp.get("member_keys") or [])
        # Prefer high-synergy (>=6.0) members sorted by worst stage_delta
        syn_members = [
            k for k in mkeys
            if k in rows_by_key and float(rows_by_key[k]["synergy_score"]) >= 6.0
        ]
        pool = syn_members if syn_members else [k for k in mkeys if k in rows_by_key]
        rep_keys = pool[:max_reps]

        rep_runs: list[dict[str, Any]] = []
        compile_errors: list[str] = []
        for rk in rep_keys:
            row = rows_by_key[rk]
            try:
                build, r_idx, _ = _compile_cast_member_for_sim(
                    rk,
                    row,
                    data,
                    sim_mods,
                    focus_type=str(comp["component_type"]),
                    focus_id=str(comp["component_id"]),
                )
                enemy = typical_builds[r_idx]
                tm = measure_build_telemetry(build, enemy, engine_mod, seeds=seeds)
                rep_runs.append(
                    {
                        "key": rk,
                        "name": row["name"],
                        "realm": row["realm"],
                        "stage": row["stage"],
                        "stage_delta": row["stage_delta"],
                        **tm,
                    }
                )
            except Exception as exc:  # noqa: BLE001
                compile_errors.append(f"{rk}: {exc}")

        if rep_runs:
            n_rep = len(rep_runs)
            avg_wr = round(sum(x["win_rate"] for x in rep_runs) / n_rep, 4)
            avg_oom = round(sum(x["oom_pct"] for x in rep_runs) / n_rep, 1)
            avg_idle = round(sum(x["idle_pct"] for x in rep_runs) / n_rep, 1)
            avg_sec = round(sum(x["avg_fight_sec"] for x in rep_runs) / n_rep, 1)
            avg_dr = round(sum(x["dealt_ratio"] for x in rep_runs) / n_rep, 3)
            comp_tag = classify_telemetry_root_cause(
                win_rate=avg_wr,
                oom_pct=avg_oom,
                idle_pct=avg_idle,
                avg_fight_sec=avg_sec,
                dealt_ratio=avg_dr,
            )
        else:
            avg_wr = 0.0
            avg_oom = 0.0
            avg_idle = 0.0
            avg_sec = 0.0
            avg_dr = 0.0
            comp_tag = "COMPILE_ERROR"

        results.append(
            {
                "component_type": comp["component_type"],
                "component_id": comp["component_id"],
                "component_name": comp["component_name"],
                "signal1_flag": comp["flag"],
                "mean_stage_delta": comp["mean_stage_delta"],
                "n_clean": comp["n_clean"],
                "reps_simulated": len(rep_runs),
                "win_rate": avg_wr,
                "oom_pct": avg_oom,
                "idle_pct": avg_idle,
                "avg_fight_sec": avg_sec,
                "dealt_ratio": avg_dr,
                "root_cause_tag": comp_tag,
                "representatives": rep_runs,
                "compile_errors": compile_errors,
            }
        )

    return {
        "selection_mode": selection_mode,
        "top_n": top_n,
        "seeds_per_rep": seeds,
        "max_reps": max_reps,
        "components": results,
    }


def run_analysis(
    repo_root: Path | str | None = None,
    *,
    under_delta: float = -2000.0,
    under_frac: float = 0.70,
    min_synergy: float = 6.0,
    over_delta: float = 3000.0,
    over_frac: float = 0.70,
    s2_min_syn: float = 7.5,
    s2_max_delta: float = -3500.0,
    telemetry: bool = False,
    top_n: int = 10,
    seeds: int = 6,
) -> dict[str, Any]:
    """Run full diagnostic pipeline and return serializable report payload."""
    dataset = build_component_dataset(repo_root)
    sig1 = analyze_signal1(
        dataset["rows"],
        dataset["display_names"],
        under_delta=under_delta,
        under_frac=under_frac,
        min_synergy=min_synergy,
        over_delta=over_delta,
        over_frac=over_frac,
    )
    sig2 = analyze_signal2(
        dataset["rows"],
        sig1,
        dataset["display_names"],
        min_synergy=s2_min_syn,
        max_stage_delta=s2_max_delta,
    )
    sig3 = (
        run_telemetry_for_components(dataset, sig1, top_n=top_n, seeds=seeds)
        if telemetry
        else None
    )

    sig1_public = {k: v for k, v in sig1.items() if k != "_lookup"}
    return {
        "schema_version": SCHEMA_VERSION,
        "summary": dataset["summary_counts"],
        "stage_medians": dataset["stage_medians"],
        "realm_medians": dataset["realm_medians"],
        "signal1": sig1_public,
        "signal2": sig2,
        "signal3_telemetry": sig3,
    }


def _fmt_comp_label(rec: dict[str, Any]) -> str:
    cid = str(rec["component_id"])
    cname = str(rec["component_name"])
    if cname and cname != cid:
        return f"{cname} [{cid}]"
    return cid


def format_report(payload: dict[str, Any], *, top_n: int = 10) -> str:
    """Format a human-readable ranked markdown/terminal report."""
    lines: list[str] = []
    s = payload["summary"]
    sig1 = payload["signal1"]
    sig2 = payload["signal2"]
    sig3 = payload.get("signal3_telemetry")
    th1 = sig1["thresholds"]
    th2 = sig2["thresholds"]

    lines.append("# Undertuned & Overtuned Component Diagnostic Report")
    lines.append("")
    lines.append("## Cast Coverage Summary")
    lines.append(
        f"- Rated cast entries (`cast_ratings.json`): **{s['total_cast_ratings_entries']}** "
        f"(cast: {s['cast_count']}, beasts: {s['beast_count']})"
    )
    lines.append(
        f"- Living authored builds evaluated: **{s['living_builds_evaluated']}** "
        f"(clean P0==0: **{s['clean_living_builds']}**, P0-excluded: **{s['p0_excluded_builds']}**, "
        f"clean high-synergy syn>=7.0: **{s['clean_high_synergy_builds']}**)"
    )
    lines.append(
        f"- Signal 1 flags: **{len(sig1['undertuned'])}** `UNDERTUNED_COMPONENT`, "
        f"**{len(sig1['overtuned'])}** `OVERTUNED_COMPONENT` "
        f"(high-syn-only extra: {len(sig1['high_synergy_only_undertuned'])} under / "
        f"{len(sig1['high_synergy_only_overtuned'])} over)"
    )
    lines.append(
        f"- Signal 2 High-Synergy/Collapsed-Elo builds (`syn >= {th2['min_synergy']}`, "
        f"`ΔElo <= {th2['max_stage_delta']:+.0f}`): **{sig2['total_collapsed']}** "
        f"(`COMPONENT_UNDERTUNED`: {sig2['component_undertuned_count']}, "
        f"`INDIVIDUAL_BUILD_GAP`: {sig2['individual_build_gap_count']})"
    )
    lines.append("")

    # Signal 1: Undertuned
    lines.append(
        f"## Signal 1A — Flagged `UNDERTUNED_COMPONENT` "
        f"(mean ΔElo <= {th1['under_delta']:+.0f}, frac<=-1500 >= {th1['under_frac']:.0%}, "
        f"mean syn >= {th1['min_synergy']:.1f})"
    )
    if not sig1["undertuned"]:
        lines.append("_None — 0 components flagged as `UNDERTUNED_COMPONENT` across all 5 categories._")
    else:
        lines.append(
            "| Type | Component | N | Mean ΔElo | Med ΔElo | <=-1500 | Mean Syn | HS N | HS Mean ΔElo |"
        )
        lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|")
        for r in sig1["undertuned"]:
            hs = r["high_synergy"]
            hs_d = f"{hs['mean_stage_delta']:+.0f}" if hs["mean_stage_delta"] is not None else "—"
            lines.append(
                f"| `{r['component_type']}` | {_fmt_comp_label(r)} | {r['n_clean']} | "
                f"{r['mean_stage_delta']:+.0f} | {r['median_stage_delta']:+.0f} | "
                f"{r['frac_below_1500']:.0%} | {r['mean_synergy']:.2f} | {hs['n_clean']} | {hs_d} |"
            )
    if sig1["high_synergy_only_undertuned"]:
        lines.append("")
        lines.append("### High-Synergy Slice Only (`syn >= 7.0`) Undertuned Watch")
        lines.append("| Type | Component | HS N | HS Mean ΔElo | HS <=-1500 | All N | All Mean ΔElo |")
        lines.append("|---|---|---:|---:|---:|---:|---:|")
        for r in sig1["high_synergy_only_undertuned"]:
            hs = r["high_synergy"]
            lines.append(
                f"| `{r['component_type']}` | {_fmt_comp_label(r)} | {hs['n_clean']} | "
                f"{hs['mean_stage_delta']:+.0f} | {hs['frac_below_1500']:.0%} | "
                f"{r['n_clean']} | {r['mean_stage_delta']:+.0f} |"
            )
    lines.append("")

    # Signal 1: Overtuned watchlist
    lines.append(
        f"## Signal 1B — Flagged `OVERTUNED_COMPONENT` Watchlist "
        f"(mean ΔElo >= {th1['over_delta']:+.0f}, frac>=+2000 >= {th1['over_frac']:.0%})"
    )
    if not sig1["overtuned"]:
        lines.append("_None — 0 components flagged as `OVERTUNED_COMPONENT`._")
    else:
        lines.append(
            "| Type | Component | N | Mean ΔElo | Med ΔElo | >=+2000 | Mean Syn | HS N | HS Mean ΔElo |"
        )
        lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|")
        for r in sig1["overtuned"]:
            hs = r["high_synergy"]
            hs_d = f"{hs['mean_stage_delta']:+.0f}" if hs["mean_stage_delta"] is not None else "—"
            lines.append(
                f"| `{r['component_type']}` | {_fmt_comp_label(r)} | {r['n_clean']} | "
                f"{r['mean_stage_delta']:+.0f} | {r['median_stage_delta']:+.0f} | "
                f"{r['frac_above_2000']:.0%} | {r['mean_synergy']:.2f} | {hs['n_clean']} | {hs_d} |"
            )
    lines.append("")

    # Lowest-residual overview per component type (top 5 per category)
    lines.append("## Signal 1C — Lowest-Residual Eligible Components by Category (Watch Table)")
    for ctype in COMPONENT_TYPES:
        eligible = [r for r in sig1["by_type"][ctype] if r["n_clean"] >= r["min_n"]]
        lines.append(
            f"### `{ctype}` (min_n={th1['min_n'][ctype]}, eligible={len(eligible)})"
        )
        if not eligible:
            lines.append("_No eligible components._")
            continue
        lines.append("| Flag | Component | N | Mean ΔElo | Med ΔElo | <=-1500 | Mean Syn | HS N | HS Mean ΔElo |")
        lines.append("|---|---|---:|---:|---:|---:|---:|---:|---:|")
        for r in eligible[: min(5, top_n)]:
            hs = r["high_synergy"]
            hs_d = f"{hs['mean_stage_delta']:+.0f}" if hs["mean_stage_delta"] is not None else "—"
            lines.append(
                f"| `{r['flag']}` | {_fmt_comp_label(r)} | {r['n_clean']} | "
                f"{r['mean_stage_delta']:+.0f} | {r['median_stage_delta']:+.0f} | "
                f"{r['frac_below_1500']:.0%} | {r['mean_synergy']:.2f} | {hs['n_clean']} | {hs_d} |"
            )
    lines.append("")

    # Signal 2
    lines.append(
        f"## Signal 2 — High-Synergy / Collapsed-Elo Divergence "
        f"(syn >= {th2['min_synergy']:.1f}, P0 == 0, ΔElo <= {th2['max_stage_delta']:+.0f})"
    )
    if not sig2["entries"]:
        lines.append("_None — 0 high-synergy clean builds collapse past the threshold._")
    else:
        lines.append(
            f"Found **{sig2['total_collapsed']}** builds "
            f"(`COMPONENT_UNDERTUNED`: {sig2['component_undertuned_count']}, "
            f"`INDIVIDUAL_BUILD_GAP`: {sig2['individual_build_gap_count']})."
        )
        lines.append("")
        lines.append("### Grouped by Shared `main_tech`")
        lines.append("| Culprit | Main Tech | Collapsed | Mean Collapsed ΔElo | Peer N | Peer Mean ΔElo | Peer <=-1500 |")
        lines.append("|---|---|---:|---:|---:|---:|---:|")
        for g in sig2["grouped_by_main_tech"]:
            pm = f"{g['peer_mean_delta']:+.0f}" if g["peer_mean_delta"] is not None else "—"
            pf = f"{g['peer_frac_below_1500']:.0%}" if g["peer_frac_below_1500"] is not None else "—"
            lines.append(
                f"| `{g['culprit_tag']}` | {g['group_name']} [{g['group_id']}] | "
                f"{g['collapsed_count']} | {g['mean_collapsed_delta']:+.0f} | "
                f"{g['peer_n_clean']} | {pm} | {pf} |"
            )

        if sig2["grouped_by_keystone"]:
            lines.append("")
            lines.append("### Grouped by Shared `keystone`")
            lines.append("| Culprit | Keystone | Collapsed | Mean Collapsed ΔElo | Peer N | Peer Mean ΔElo | Peer <=-1500 |")
            lines.append("|---|---|---:|---:|---:|---:|---:|")
            for g in sig2["grouped_by_keystone"]:
                pm = f"{g['peer_mean_delta']:+.0f}" if g["peer_mean_delta"] is not None else "—"
                pf = f"{g['peer_frac_below_1500']:.0%}" if g["peer_frac_below_1500"] is not None else "—"
                lines.append(
                    f"| `{g['culprit_tag']}` | {g['group_name']} [{g['group_id']}] | "
                    f"{g['collapsed_count']} | {g['mean_collapsed_delta']:+.0f} | "
                    f"{g['peer_n_clean']} | {pm} | {pf} |"
                )

        lines.append("")
        lines.append("### Individual Collapsed High-Synergy Builds")
        lines.append("| Character | Realm | Stage | Syn | ΔElo | Main Tech | Culprit | Peer Context |")
        lines.append("|---|---|---:|---:|---:|---|---|---|")
        for e in sig2["entries"]:
            lines.append(
                f"| {e['name']} (`{e['key']}`) | `{e['realm']}` | s{e['stage']} | "
                f"{e['synergy_score']:.2f} | {e['stage_delta']:+.0f} | "
                f"`{e['main_tech']}` | `{e['culprit_tag']}` | {e['culprit_reason']} |"
            )
    lines.append("")

    # Signal 3
    if sig3 is not None:
        lines.append(
            f"## Signal 3 — Fight-Trace Telemetry Root-Cause Tagger "
            f"(mode=`{sig3['selection_mode']}`, seeds={sig3['seeds_per_rep']}/rep)"
        )
        if not sig3["components"]:
            lines.append("_No components selected for telemetry._")
        else:
            lines.append(
                "| Type | Component | S1 Flag | Mean ΔElo | Reps | Win Rate | OOM% | Idle% | Avg Sec | Root Cause |"
            )
            lines.append("|---|---|---|---:|---:|---:|---:|---:|---:|---|")
            for c in sig3["components"]:
                lines.append(
                    f"| `{c['component_type']}` | {_fmt_comp_label(c)} | `{c['signal1_flag']}` | "
                    f"{c['mean_stage_delta']:+.0f} | {c['reps_simulated']} | "
                    f"{c['win_rate']:.0%} | {c['oom_pct']:.1f}% | {c['idle_pct']:.1f}% | "
                    f"{c['avg_fight_sec']:.1f}s | `{c['root_cause_tag']}` |"
                )
        lines.append("")

    return "\n".join(lines)


def _run_selftest(repo_root: Path) -> int:
    """Verify deterministic logic on synthetic fixtures + live schema & parity invariants."""
    errors: list[str] = []

    def check(label: str, cond: bool, detail: str = "") -> None:
        if not cond:
            errors.append(f"FAIL: {label}" + (f" ({detail})" if detail else ""))

    # 1. Synthetic unit tests for Signal 1 & Signal 2
    synth_names = {
        "main_tech": {
            "weak-canon": "Weak Canon",
            "low-syn-canon": "Low Syn Canon",
            "op-canon": "OP Canon",
            "ok-canon": "OK Canon",
        },
        "art": {"weak-art": "Weak Art"},
        "keystone": {"1001": "Weak Keystone", "1002": "Healthy Keystone"},
        "item_set": {"weak-set": "Weak Set"},
        "archetype": {"weak_arch": "weak_arch"},
    }
    synth_rows: list[dict[str, Any]] = []
    # 4 clean high-syn users on weak-canon (all collapse -> UNDERTUNED_COMPONENT)
    for i in range(4):
        synth_rows.append(
            {
                "key": f"w_{i}",
                "name": f"Weak {i}",
                "realm": "ket_dan",
                "stage": 1,
                "elo": 4000.0,
                "stage_median": 8000.0,
                "stage_delta": -4000.0,
                "p0_count": 0,
                "p1_count": 0,
                "synergy_score": 8.0,
                "v3_craft_score": 7.5,
                "role_tag": "COMBAT",
                "stature_badge": "UNDERPOWERED",
                "main_tech": "weak-canon",
                "arts": ["weak-art"],
                "keystones": ["1001"],
                "item_sets": ["weak-set"],
                "archetype": "weak_arch",
            }
        )
    # 4 clean LOW-synergy users on low-syn-canon (must NOT be flagged UNDERTUNED due to mean_syn < 6.0)
    for i in range(4):
        synth_rows.append(
            {
                "key": f"ls_{i}",
                "name": f"LowSyn {i}",
                "realm": "ket_dan",
                "stage": 1,
                "elo": 4000.0,
                "stage_median": 8000.0,
                "stage_delta": -4000.0,
                "p0_count": 0,
                "p1_count": 0,
                "synergy_score": 4.5,
                "v3_craft_score": 4.5,
                "role_tag": "COMBAT",
                "stature_badge": "UNDERPOWERED",
                "main_tech": "low-syn-canon",
                "arts": [],
                "keystones": [],
                "item_sets": [],
                "archetype": "low_syn_arch",
            }
        )
    # 3 clean users on op-canon (all +4000 -> OVERTUNED_COMPONENT)
    for i in range(3):
        synth_rows.append(
            {
                "key": f"op_{i}",
                "name": f"OP {i}",
                "realm": "ket_dan",
                "stage": 1,
                "elo": 12000.0,
                "stage_median": 8000.0,
                "stage_delta": 4000.0,
                "p0_count": 0,
                "p1_count": 0,
                "synergy_score": 8.2,
                "v3_craft_score": 8.5,
                "role_tag": "COMBAT",
                "stature_badge": "OVERTUNED",
                "main_tech": "op-canon",
                "arts": [],
                "keystones": ["1002"],
                "item_sets": [],
                "archetype": "ok_arch",
            }
        )
    # 4 clean users on ok-canon: 3 perform well (+500), 1 collapses (-4000, syn 8.5 -> INDIVIDUAL_BUILD_GAP)
    for i in range(3):
        synth_rows.append(
            {
                "key": f"ok_{i}",
                "name": f"OK {i}",
                "realm": "ket_dan",
                "stage": 1,
                "elo": 8500.0,
                "stage_median": 8000.0,
                "stage_delta": 500.0,
                "p0_count": 0,
                "p1_count": 0,
                "synergy_score": 8.0,
                "v3_craft_score": 8.0,
                "role_tag": "COMBAT",
                "stature_badge": "HONEST",
                "main_tech": "ok-canon",
                "arts": [],
                "keystones": ["1002"],
                "item_sets": [],
                "archetype": "ok_arch",
            }
        )
    synth_rows.append(
        {
            "key": "ok_outlier",
            "name": "OK Outlier",
            "realm": "ket_dan",
            "stage": 1,
            "elo": 4000.0,
            "stage_median": 8000.0,
            "stage_delta": -4000.0,
            "p0_count": 0,
            "p1_count": 0,
            "synergy_score": 8.5,
            "v3_craft_score": 7.0,
            "role_tag": "COMBAT",
            "stature_badge": "UNDERPOWERED",
            "main_tech": "ok-canon",
            "arts": [],
            "keystones": ["1002"],
            "item_sets": [],
            "archetype": "ok_arch",
        }
    )
    # P0-broken build must be excluded from Signal 1 & Signal 2
    synth_rows.append(
        {
            "key": "p0_broken",
            "name": "P0 Broken",
            "realm": "ket_dan",
            "stage": 1,
            "elo": 1000.0,
            "stage_median": 8000.0,
            "stage_delta": -7000.0,
            "p0_count": 2,
            "p1_count": 0,
            "synergy_score": 9.0,
            "v3_craft_score": 4.8,
            "role_tag": "COMBAT",
            "stature_badge": "UNDERPOWERED",
            "main_tech": "ok-canon",
            "arts": [],
            "keystones": ["1002"],
            "item_sets": [],
            "archetype": "ok_arch",
        }
    )

    s1 = analyze_signal1(synth_rows, synth_names)
    under_ids = {(r["component_type"], r["component_id"]) for r in s1["undertuned"]}
    over_ids = {(r["component_type"], r["component_id"]) for r in s1["overtuned"]}
    check("synthetic undertuned main_tech flagged", ("main_tech", "weak-canon") in under_ids, str(under_ids))
    check("synthetic undertuned art flagged", ("art", "weak-art") in under_ids, str(under_ids))
    check("synthetic undertuned keystone flagged", ("keystone", "1001") in under_ids, str(under_ids))
    check("synthetic undertuned item_set flagged", ("item_set", "weak-set") in under_ids, str(under_ids))
    check("synthetic low-syn canon NOT flagged undertuned", ("main_tech", "low-syn-canon") not in under_ids)
    check("synthetic below min_n archetype NOT flagged", ("archetype", "weak_arch") not in under_ids)
    check("synthetic overtuned main_tech flagged", ("main_tech", "op-canon") in over_ids, str(over_ids))

    s2 = analyze_signal2(synth_rows, s1, synth_names)
    s2_by_key = {e["key"]: e for e in s2["entries"]}
    check("synthetic Signal 2 excludes P0 build", "p0_broken" not in s2_by_key)
    check("synthetic Signal 2 excludes low-syn builds", "ls_0" not in s2_by_key)
    check(
        "synthetic Signal 2 tags weak-canon peers as COMPONENT_UNDERTUNED",
        s2_by_key.get("w_0", {}).get("culprit_tag") == "COMPONENT_UNDERTUNED",
        str(s2_by_key.get("w_0")),
    )
    check(
        "synthetic Signal 2 tags ok_outlier as INDIVIDUAL_BUILD_GAP",
        s2_by_key.get("ok_outlier", {}).get("culprit_tag") == "INDIVIDUAL_BUILD_GAP",
        str(s2_by_key.get("ok_outlier")),
    )

    # 2. Synthetic root-cause tagger tests
    check(
        "tagger OOM_STARVED",
        classify_telemetry_root_cause(win_rate=0.2, oom_pct=55.0, idle_pct=20.0, avg_fight_sec=35.0)
        == "OOM_STARVED",
    )
    check(
        "tagger COOLDOWN_IDLE",
        classify_telemetry_root_cause(win_rate=0.2, oom_pct=10.0, idle_pct=55.0, avg_fight_sec=35.0)
        == "COOLDOWN_IDLE",
    )
    check(
        "tagger FRAGILE_EHP",
        classify_telemetry_root_cause(win_rate=0.1, oom_pct=5.0, idle_pct=10.0, avg_fight_sec=14.0)
        == "FRAGILE_EHP",
    )
    check(
        "tagger LOW_DPS",
        classify_telemetry_root_cause(win_rate=0.1, oom_pct=5.0, idle_pct=15.0, avg_fight_sec=45.0)
        == "LOW_DPS",
    )
    check(
        "tagger HEALTHY",
        classify_telemetry_root_cause(win_rate=0.6, oom_pct=10.0, idle_pct=10.0, avg_fight_sec=28.0)
        == "HEALTHY",
    )

    # 3. Live dataset schema, parity, and determinism checks
    dataset = build_component_dataset(repo_root)
    check("live dataset has living builds", len(dataset["rows"]) > 1000, f"got {len(dataset['rows'])}")
    art_mismatches = [
        r["key"] for r in dataset["rows"]
        if len(r["arts"]) != r["expected_active_arts_count"]
    ]
    check(
        "live active non-vanilla arts extraction matches assign_build_levels 100%",
        len(art_mismatches) == 0,
        f"mismatches={len(art_mismatches)} sample={art_mismatches[:5]}",
    )

    sig1_a = analyze_signal1(dataset["rows"], dataset["display_names"])
    sig2_a = analyze_signal2(dataset["rows"], sig1_a, dataset["display_names"])
    sig1_b = analyze_signal1(dataset["rows"], dataset["display_names"])
    sig2_b = analyze_signal2(dataset["rows"], sig1_b, dataset["display_names"])

    pub_a = json.dumps(
        {
            "signal1": {k: v for k, v in sig1_a.items() if k != "_lookup"},
            "signal2": sig2_a,
        },
        sort_keys=True,
    )
    pub_b = json.dumps(
        {
            "signal1": {k: v for k, v in sig1_b.items() if k != "_lookup"},
            "signal2": sig2_b,
        },
        sort_keys=True,
    )
    check("live Signal 1 + Signal 2 serialization is bit-for-bit deterministic", pub_a == pub_b)

    # 4. Telemetry smoke check (1 component, 2 seeds, deterministic)
    t1 = run_telemetry_for_components(dataset, sig1_a, top_n=1, seeds=2, max_reps=1)
    t2 = run_telemetry_for_components(dataset, sig1_a, top_n=1, seeds=2, max_reps=1)
    check("telemetry smoke produced 1 component", len(t1["components"]) == 1, str(t1))
    if t1["components"]:
        c0 = t1["components"][0]
        check(
            "telemetry root_cause_tag valid",
            c0["root_cause_tag"] in ("OOM_STARVED", "COOLDOWN_IDLE", "LOW_DPS", "FRAGILE_EHP", "HEALTHY"),
            str(c0["root_cause_tag"]),
        )
        check(
            "telemetry deterministic across repeated runs",
            json.dumps(t1, sort_keys=True) == json.dumps(t2, sort_keys=True),
        )

    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        print(f"SELFTEST FAILED ({len(errors)} error(s))", file=sys.stderr)
        return 1

    print(
        f"SELFTEST PASS: synthetic checks OK, live builds={len(dataset['rows'])} "
        f"(art parity 100%, deterministic Signal 1/2/3 OK)."
    )
    return 0


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    p = argparse.ArgumentParser(
        description="Detect systematically undertuned and overtuned game components across living builds."
    )
    p.add_argument(
        "--report",
        action="store_true",
        help="Print human-readable ranked markdown/terminal report (default).",
    )
    p.add_argument(
        "--json",
        dest="json_path",
        metavar="PATH",
        default=None,
        help="Optional path to dump full structured JSON diagnostics.",
    )
    p.add_argument(
        "--telemetry",
        action="store_true",
        help="Run deterministic fight-trace telemetry on top flagged (or lowest-residual) components.",
    )
    p.add_argument(
        "--selftest",
        action="store_true",
        help="Run deterministic synthetic & live-schema self-tests and exit 0 on pass.",
    )
    p.add_argument(
        "--under-delta",
        type=float,
        default=-2000.0,
        help="Mean same-stage ΔElo threshold for UNDERTUNED_COMPONENT (default: -2000).",
    )
    p.add_argument(
        "--under-frac",
        type=float,
        default=0.70,
        help="Minimum fraction of builds <= -1500 ΔElo for UNDERTUNED_COMPONENT (default: 0.70).",
    )
    p.add_argument(
        "--min-synergy",
        type=float,
        default=6.0,
        help="Minimum mean synergy_score for UNDERTUNED_COMPONENT (default: 6.0).",
    )
    p.add_argument(
        "--over-delta",
        type=float,
        default=3000.0,
        help="Mean same-stage ΔElo threshold for OVERTUNED_COMPONENT (default: +3000).",
    )
    p.add_argument(
        "--over-frac",
        type=float,
        default=0.70,
        help="Minimum fraction of builds >= +2000 ΔElo for OVERTUNED_COMPONENT (default: 0.70).",
    )
    p.add_argument(
        "--s2-min-syn",
        type=float,
        default=7.5,
        help="Minimum synergy_score for Signal 2 collapsed builds (default: 7.5).",
    )
    p.add_argument(
        "--s2-max-delta",
        type=float,
        default=-3500.0,
        help="Maximum ΔElo threshold for Signal 2 collapsed builds (default: -3500).",
    )
    p.add_argument(
        "--top",
        type=int,
        default=10,
        help="Number of top components to probe with --telemetry (default: 10).",
    )
    p.add_argument(
        "--seeds",
        type=int,
        default=6,
        help="Number of deterministic fight seeds per representative user in --telemetry (default: 6).",
    )
    p.add_argument(
        "--repo-root",
        default=None,
        help="Override repository root directory (default: auto-detected).",
    )
    return p.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    root = Path(args.repo_root).resolve() if args.repo_root else REPO_ROOT

    if args.selftest:
        return _run_selftest(root)

    payload = run_analysis(
        root,
        under_delta=args.under_delta,
        under_frac=args.under_frac,
        min_synergy=args.min_synergy,
        over_delta=args.over_delta,
        over_frac=args.over_frac,
        s2_min_syn=args.s2_min_syn,
        s2_max_delta=args.s2_max_delta,
        telemetry=args.telemetry,
        top_n=args.top,
        seeds=args.seeds,
    )

    if args.json_path:
        out_path = Path(args.json_path)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        with out_path.open("w", encoding="utf-8") as fh:
            json.dump(payload, fh, indent=2, ensure_ascii=False)
            fh.write("\n")

    if args.report or not args.json_path:
        print(format_report(payload, top_n=args.top))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
