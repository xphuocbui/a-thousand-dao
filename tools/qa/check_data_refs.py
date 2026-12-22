#!/usr/bin/env python3
"""Cross-file ID uniqueness and referential integrity validator for assets/data/ and assets/map/.

Performs fast (< 1 s) stdlib-only checks across canonical game data JSONs:
  - Unique ID checks across provinces, continent places/regions, place lore, Dao ways/facets/nodes,
    Đạo Đồ map nodes, named items, item sets, công pháp templates, traits, combat effects (including
    raw duplicate JSON key detection), and world history entities.
  - Cross-file referential integrity checks across province/map parity, place lore/continent parity,
    Đạo Đồ edge styles -> map edges/nodes, item sets -> named items -> combat library/effects,
    Đạo Đồ side-trees -> techniques/items, world history cast_builds/ties/traits/sects -> all
    referenced registries, cast_ratings -> cast/beasts, and cast_life_events -> cast/timed_arrivals.

Usage:
  python -I tools/qa/check_data_refs.py --check
  python -I tools/qa/check_data_refs.py --check --verbose
  python -I tools/qa/check_data_refs.py --check --json
  python -I tools/qa/check_data_refs.py --root <path> --check

Exit codes:
  0  all checks passed
  1  one or more uniqueness or referential integrity checks failed
  2  bad CLI usage
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import re
import sys
import time
from pathlib import Path
from typing import Any, Sequence

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ROOT = ROOT
MAX_ERRORS_PER_CHECK = 20

TRAIT_GROUPS = (
    "personality",
    "callings",
    "fate",
    "gained",
    "upbringing",
    "talent",
    "path",
    "lifestyle",
    "health",
    "coping",
)

_PAREN_SUFFIX_RE = re.compile(r"\s*\([^)]*\)\s*$")
_EDGE_KEY_RE = re.compile(r"^(\d+):(\d+)$")
_DAO_EXCL_REF_RE = re.compile(r"^[a-z0-9_]+:[0-9]+$")


@dataclasses.dataclass
class CheckResult:
    """Result of one uniqueness or referential integrity check."""

    name: str
    ok: bool
    checked: int
    errors: list[str]


def _strip_paren(text: str) -> str:
    return _PAREN_SUFFIX_RE.sub("", text).strip()


def _cap_errors(errors: list[str]) -> list[str]:
    if len(errors) <= MAX_ERRORS_PER_CHECK:
        return errors
    extra = len(errors) - MAX_ERRORS_PER_CHECK
    return [*errors[:MAX_ERRORS_PER_CHECK], f"... and {extra} more error(s)"]


def _load_json(path: Path, *, check_dup_keys: bool = False) -> tuple[Any, list[str]]:
    """Load a JSON file, optionally detecting duplicate object keys in raw JSON."""
    if not path.is_file():
        return None, [f"missing file: {path.as_posix()}"]
    try:
        raw = path.read_text(encoding="utf-8")
    except OSError as exc:
        return None, [f"cannot read {path.as_posix()}: {exc}"]

    dup_errors: list[str] = []

    def _no_dups_hook(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
        obj: dict[str, Any] = {}
        for k, v in pairs:
            if k in obj and len(dup_errors) < MAX_ERRORS_PER_CHECK + 1:
                dup_errors.append(f"duplicate JSON object key {k!r} in {path.name}")
            obj[k] = v
        return obj

    try:
        if check_dup_keys:
            data = json.loads(raw, object_pairs_hook=_no_dups_hook)
        else:
            data = json.loads(raw)
    except ValueError as exc:
        return None, [f"invalid JSON in {path.name}: {exc}"]

    return data, _cap_errors(dup_errors)


def _check_unique_field(
    items: Any,
    field: str,
    label: str,
    *,
    allow_int: bool = True,
) -> tuple[set[Any], int, list[str]]:
    """Verify every dict item in a list has a non-empty unique field value."""
    errors: list[str] = []
    seen: set[Any] = set()
    if not isinstance(items, list):
        return seen, 0, [f"{label}: expected list, got {type(items).__name__}"]
    for idx, item in enumerate(items):
        if not isinstance(item, dict):
            errors.append(f"{label}[{idx}]: expected object, got {type(item).__name__}")
            continue
        val = item.get(field)
        valid = False
        if isinstance(val, str) and val.strip():
            valid = True
        elif allow_int and isinstance(val, int) and not isinstance(val, bool):
            valid = True
        if not valid:
            errors.append(f"{label}[{idx}]: missing or invalid '{field}' ({val!r})")
            continue
        if val in seen:
            errors.append(f"{label}: duplicate {field} {val!r}")
        else:
            seen.add(val)
    return seen, len(items), _cap_errors(errors)


def run_all_checks(root: Path = DEFAULT_ROOT) -> list[CheckResult]:
    """Run all unique-ID and cross-file referential integrity checks under ``root``."""
    root = Path(root)
    results: list[CheckResult] = []

    def load_rel(rel: str, *, check_dup_keys: bool = False) -> tuple[Any, list[str]]:
        return _load_json(root / rel, check_dup_keys=check_dup_keys)

    # Load all participating data files once
    wp, wp_errs = load_rel("assets/data/world_provinces.json")
    mp, mp_errs = load_rel("assets/map/continent_11_provinces.json")
    wc, wc_errs = load_rel("assets/data/world_continent.json")
    wpl, wpl_errs = load_rel("assets/data/world_place_lore.json", check_dup_keys=True)
    dao, dao_errs = load_rel("assets/data/dao.json")
    ddm, ddm_errs = load_rel("assets/data/dao_do_map.json")
    ddes, ddes_errs = load_rel("assets/data/dao_do_edge_styles.json", check_dup_keys=True)
    ddst, ddst_errs = load_rel("assets/data/dao_do_side_trees.json")
    inamed, inamed_errs = load_rel("assets/data/items_named.json")
    isets, isets_errs = load_rel("assets/data/items_sets.json")
    icp, icp_errs = load_rel("assets/data/items_cong_phap.json")
    traits, traits_errs = load_rel("assets/data/traits.json")
    ce, ce_errs = load_rel("assets/data/combat_effects.json", check_dup_keys=True)
    cl, cl_errs = load_rel("assets/data/combat_library.json")
    wh, wh_errs = load_rel("assets/data/world_history.json")
    cr, cr_errs = load_rel("assets/data/cast_ratings.json", check_dup_keys=True)
    cle, cle_errs = load_rel("assets/data/cast_life_events.json")

    # ------------------------------------------------------------------
    # 1. Unique ID checks
    # ------------------------------------------------------------------

    # 1a. world_provinces.json
    wp_ids: set[int] = set()
    wp_keys: set[str] = set()
    if wp_errs or not isinstance(wp, dict):
        results.append(CheckResult("unique.world_provinces", False, 0, wp_errs or ["root must be object"]))
    else:
        wp_ids, n1, e1 = _check_unique_field(wp.get("provinces"), "id", "world_provinces.provinces")
        wp_keys, n2, e2 = _check_unique_field(wp.get("provinces"), "key", "world_provinces.provinces", allow_int=False)
        errs = _cap_errors(e1 + e2)
        results.append(CheckResult("unique.world_provinces", not errs, n1 + n2, errs))

    # 1b. continent_11_provinces.json
    mp_ids: set[int] = set()
    mp_keys: set[str] = set()
    if mp_errs or not isinstance(mp, dict):
        results.append(CheckResult("unique.continent_11_provinces", False, 0, mp_errs or ["root must be object"]))
    else:
        mp_ids, n1, e1 = _check_unique_field(mp.get("provinces"), "id", "continent_11_provinces.provinces")
        mp_keys, n2, e2 = _check_unique_field(
            mp.get("provinces"), "key", "continent_11_provinces.provinces", allow_int=False
        )
        errs = _cap_errors(e1 + e2)
        results.append(CheckResult("unique.continent_11_provinces", not errs, n1 + n2, errs))

    # 1c. world_continent.json
    wc_place_ids: set[int] = set()
    wc_region_ids: set[int] = set()
    if wc_errs or not isinstance(wc, dict):
        results.append(CheckResult("unique.world_continent", False, 0, wc_errs or ["root must be object"]))
    else:
        wc_place_ids, n1, e1 = _check_unique_field(wc.get("places"), "id", "world_continent.places")
        wc_region_ids, n2, e2 = _check_unique_field(wc.get("regions"), "id", "world_continent.regions")
        errs = _cap_errors(e1 + e2)
        results.append(CheckResult("unique.world_continent", not errs, n1 + n2, errs))

    # 1d. world_place_lore.json
    wpl_place_ids: set[int] = set()
    if not isinstance(wpl, dict):
        results.append(CheckResult("unique.world_place_lore", False, 0, wpl_errs or ["root must be object"]))
    else:
        errs = list(wpl_errs)
        places_map = wpl.get("places")
        if not isinstance(places_map, dict):
            errs.append("world_place_lore.places: expected object")
            checked = 0
        else:
            checked = len(places_map)
            for k in places_map:
                try:
                    pid = int(k)
                except ValueError:
                    errs.append(f"world_place_lore.places: non-integer place key {k!r}")
                    continue
                if pid in wpl_place_ids:
                    errs.append(f"world_place_lore.places: duplicate numeric place id {pid} (key {k!r})")
                else:
                    wpl_place_ids.add(pid)
        errs = _cap_errors(errs)
        results.append(CheckResult("unique.world_place_lore", not errs, checked, errs))

    # 1e. dao.json
    way_ids: set[str] = set()
    way_node_counts: dict[str, int] = {}
    if dao_errs or not isinstance(dao, dict):
        results.append(CheckResult("unique.dao", False, 0, dao_errs or ["root must be object"]))
    else:
        way_ids, n_ways, e_ways = _check_unique_field(dao.get("ways"), "id", "dao.ways", allow_int=False)
        _, n_prep, e_prep = _check_unique_field(dao.get("prep_choices"), "id", "dao.prep_choices", allow_int=False)
        errs = list(e_ways) + list(e_prep)
        n_nodes = 0
        for w in dao.get("ways") or []:
            if not isinstance(w, dict):
                continue
            wid = str(w.get("id", "?"))
            _, _, e_fac = _check_unique_field(w.get("facets", []), "id", f"dao.ways[{wid}].facets", allow_int=False)
            errs.extend(e_fac)
            pack = w.get("nodes_pack")
            nc = w.get("node_count")
            if isinstance(pack, str):
                lines = [ln for ln in pack.splitlines() if ln]
                n_nodes += len(lines)
                if isinstance(nc, int) and not isinstance(nc, bool):
                    way_node_counts[wid] = nc
                    if len(lines) != nc:
                        errs.append(f"dao.ways[{wid}]: nodes_pack has {len(lines)} lines != node_count {nc}")
                else:
                    way_node_counts[wid] = len(lines)
            elif isinstance(w.get("nodes"), list):
                _, cn, e_nd = _check_unique_field(w.get("nodes"), "id", f"dao.ways[{wid}].nodes")
                n_nodes += cn
                way_node_counts[wid] = cn
                errs.extend(e_nd)
        errs = _cap_errors(errs)
        results.append(CheckResult("unique.dao", not errs, n_ways + n_prep + n_nodes, errs))

    # 1f. dao_do_map.json
    ddm_node_ids: set[int] = set()
    if ddm_errs or not isinstance(ddm, dict):
        results.append(CheckResult("unique.dao_do_map", False, 0, ddm_errs or ["root must be object"]))
    else:
        ddm_node_ids, n_ddm, e_ddm = _check_unique_field(ddm.get("nodes"), "id", "dao_do_map.nodes")
        results.append(CheckResult("unique.dao_do_map", not e_ddm, n_ddm, e_ddm))

    # 1g. items_named.json
    named_ids: set[str] = set()
    if inamed_errs or not isinstance(inamed, dict):
        results.append(CheckResult("unique.items_named", False, 0, inamed_errs or ["root must be object"]))
    else:
        named_ids, n_in, e_in = _check_unique_field(inamed.get("named"), "id", "items_named.named", allow_int=False)
        results.append(CheckResult("unique.items_named", not e_in, n_in, e_in))

    # 1h. items_sets.json
    set_ids: set[str] = set()
    if isets_errs or not isinstance(isets, dict):
        results.append(CheckResult("unique.items_sets", False, 0, isets_errs or ["root must be object"]))
    else:
        set_ids, n_is, e_is = _check_unique_field(isets.get("sets"), "id", "items_sets.sets", allow_int=False)
        results.append(CheckResult("unique.items_sets", not e_is, n_is, e_is))

    # 1i. items_cong_phap.json
    cp_ids: set[str] = set()
    if icp_errs or not isinstance(icp, dict):
        results.append(CheckResult("unique.items_cong_phap", False, 0, icp_errs or ["root must be object"]))
    else:
        cp_ids, n_cp, e_cp = _check_unique_field(
            icp.get("templates"), "id", "items_cong_phap.templates", allow_int=False
        )
        results.append(CheckResult("unique.items_cong_phap", not e_cp, n_cp, e_cp))

    # 1j. traits.json
    trait_ids: set[str] = set()
    trait_lookup: set[str] = set()
    if traits_errs or not isinstance(traits, dict):
        results.append(CheckResult("unique.traits", False, 0, traits_errs or ["root must be object"]))
    else:
        errs = []
        checked = 0
        for group in TRAIT_GROUPS:
            arr = traits.get(group)
            if arr is None:
                continue
            g_ids, n_g, e_g = _check_unique_field(arr, "id", f"traits.{group}", allow_int=False)
            checked += n_g
            errs.extend(e_g)
            for tid in g_ids:
                if tid in trait_ids:
                    errs.append(f"traits.{group}: trait id {tid!r} duplicates another trait group")
                else:
                    trait_ids.add(tid)
            if isinstance(arr, list):
                for t in arr:
                    if not isinstance(t, dict):
                        continue
                    tid = t.get("id")
                    if isinstance(tid, str) and tid:
                        trait_lookup.add(tid)
                        trait_lookup.add(tid.lower())
                    nm = t.get("name")
                    if isinstance(nm, str) and nm:
                        trait_lookup.add(nm)
                        trait_lookup.add(_strip_paren(nm))
        if isinstance(traits.get("verb_hooks"), list):
            _, n_vh, e_vh = _check_unique_field(traits["verb_hooks"], "id", "traits.verb_hooks", allow_int=False)
            checked += n_vh
            errs.extend(e_vh)
        errs = _cap_errors(errs)
        results.append(CheckResult("unique.traits", not errs, checked, errs))

    # 1k. combat_effects.json
    ce_ids: set[str] = set()
    if not isinstance(ce, dict):
        results.append(CheckResult("unique.combat_effects", False, 0, ce_errs or ["root must be object"]))
    else:
        errs = list(ce_errs)
        effs = ce.get("effects")
        if not isinstance(effs, dict):
            errs.append("combat_effects.effects: expected object")
            checked = 0
        else:
            ce_ids = set(effs.keys())
            checked = len(ce_ids)
        errs = _cap_errors(errs)
        results.append(CheckResult("unique.combat_effects", not errs, checked, errs))

    # 1l. world_history.json
    people_keys: set[str] = set()
    beast_keys: set[str] = set()
    sect_keys: set[str] = set()
    fallen_sect_keys: set[str] = set()
    if wh_errs or not isinstance(wh, dict):
        results.append(CheckResult("unique.world_history", False, 0, wh_errs or ["root must be object"]))
    else:
        people_keys, n_p, e_p = _check_unique_field(wh.get("people"), "key", "world_history.people", allow_int=False)
        beast_keys, n_b, e_b = _check_unique_field(wh.get("beasts", []), "key", "world_history.beasts", allow_int=False)
        sect_keys, n_s, e_s = _check_unique_field(wh.get("sects"), "key", "world_history.sects", allow_int=False)
        fallen_sect_keys, n_fs, e_fs = _check_unique_field(
            wh.get("fallen_sects", []), "key", "world_history.fallen_sects", allow_int=False
        )
        _, n_ev, e_ev = _check_unique_field(wh.get("events", []), "id", "world_history.events")
        _, n_cl, e_cl = _check_unique_field(wh.get("clans", []), "id", "world_history.clans", allow_int=False)
        overlap = people_keys & beast_keys
        e_ov = [f"world_history: actor key {k!r} appears in both people and beasts" for k in sorted(overlap)]
        errs = _cap_errors(e_p + e_b + e_s + e_fs + e_ev + e_cl + e_ov)
        results.append(
            CheckResult("unique.world_history", not errs, n_p + n_b + n_s + n_fs + n_ev + n_cl, errs)
        )

    # ------------------------------------------------------------------
    # 2. Cross-file & intra-file referential integrity checks
    # ------------------------------------------------------------------

    # 2a. world_provinces.json <-> assets/map/continent_11_provinces.json parity
    if isinstance(wp, dict) and isinstance(mp, dict):
        errs = []
        only_wp_id = sorted(wp_ids - mp_ids)
        only_mp_id = sorted(mp_ids - wp_ids)
        only_wp_key = sorted(wp_keys - mp_keys)
        only_mp_key = sorted(mp_keys - wp_keys)
        if only_wp_id:
            errs.append(f"province IDs in world_provinces.json missing from continent_11_provinces.json: {only_wp_id[:10]}")
        if only_mp_id:
            errs.append(f"province IDs in continent_11_provinces.json missing from world_provinces.json: {only_mp_id[:10]}")
        if only_wp_key:
            errs.append(f"province keys in world_provinces.json missing from continent_11_provinces.json: {only_wp_key[:10]}")
        if only_mp_key:
            errs.append(f"province keys in continent_11_provinces.json missing from world_provinces.json: {only_mp_key[:10]}")
        results.append(CheckResult("refs.province_parity", not errs, len(wp_ids) + len(mp_ids), errs))

    # 2b. world_provinces.json internal & continent refs
    if isinstance(wp, dict) and isinstance(wc, dict):
        errs = []
        checked = 0
        for prov in wp.get("provinces") or []:
            if not isinstance(prov, dict):
                continue
            pkey = prov.get("key", prov.get("id"))
            reg = prov.get("region")
            if reg is not None:
                checked += 1
                if reg not in wc_region_ids:
                    errs.append(f"world_provinces[{pkey}]: unknown region {reg!r}")
            seat = prov.get("seat_place")
            if seat is not None:
                checked += 1
                if seat not in wc_place_ids:
                    errs.append(f"world_provinces[{pkey}]: unknown seat_place {seat!r}")
            for pl in prov.get("places") or []:
                if isinstance(pl, dict) and "id" in pl:
                    checked += 1
                    if pl["id"] not in wc_place_ids:
                        errs.append(f"world_provinces[{pkey}]: unknown place id {pl['id']!r}")
            for nb in prov.get("neighbours") or []:
                target = nb.get("province") if isinstance(nb, dict) else nb
                checked += 1
                if target not in wp_keys:
                    errs.append(f"world_provinces[{pkey}]: unknown neighbour province {target!r}")
            for pt in prov.get("passes_to") or []:
                target = pt.get("province") if isinstance(pt, dict) else pt
                checked += 1
                if target not in wp_keys:
                    errs.append(f"world_provinces[{pkey}]: unknown passes_to province {target!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.world_provinces", not errs, checked, errs))

    # 2c. continent_11_provinces.json lines, seed_place, region
    if isinstance(mp, dict) and isinstance(wc, dict):
        errs = []
        checked = 0
        for prov in mp.get("provinces") or []:
            if not isinstance(prov, dict):
                continue
            pkey = prov.get("key", prov.get("id"))
            reg = prov.get("region")
            if reg is not None:
                checked += 1
                if reg not in wc_region_ids:
                    errs.append(f"continent_11_provinces[{pkey}]: unknown region {reg!r}")
            sp = prov.get("seed_place")
            if sp is not None:
                checked += 1
                if sp not in wc_place_ids:
                    errs.append(f"continent_11_provinces[{pkey}]: unknown seed_place {sp!r}")
        for idx, line in enumerate(mp.get("lines") or []):
            if not isinstance(line, dict):
                continue
            for side in ("a", "b"):
                pid = line.get(side)
                checked += 1
                if pid != 0 and pid not in mp_ids:
                    errs.append(f"continent_11_provinces.lines[{idx}].{side}: unknown province id {pid!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.continent_11_provinces", not errs, checked, errs))

    # 2d. world_place_lore.json <-> world_continent.json parity
    if isinstance(wpl, dict) and isinstance(wc, dict):
        errs = []
        dangling = sorted(wpl_place_ids - wc_place_ids)
        missing = sorted(wc_place_ids - wpl_place_ids)
        if dangling:
            errs.append(f"world_place_lore.json place IDs missing from world_continent.json: {dangling[:10]}")
        if missing:
            errs.append(f"world_continent.json place IDs missing from world_place_lore.json: {missing[:10]}")
        results.append(CheckResult("refs.world_place_lore", not errs, len(wpl_place_ids) + len(wc_place_ids), errs))

    # 2e. dao_do_edge_styles.json -> dao_do_map.json
    ddm_edge_set: set[tuple[int, int]] = set()
    if isinstance(ddm, dict):
        for edge in ddm.get("edges") or []:
            if isinstance(edge, list) and len(edge) >= 2 and isinstance(edge[0], int) and isinstance(edge[1], int):
                a, b = edge[0], edge[1]
                ddm_edge_set.add((a, b) if a <= b else (b, a))

    if not isinstance(ddes, dict):
        results.append(CheckResult("refs.dao_do_edge_styles", False, 0, ddes_errs or ["root must be object"]))
    elif isinstance(ddm, dict):
        errs = list(ddes_errs)
        checked = 0
        for section in ("colors", "arcs"):
            mapping = ddes.get(section)
            if not isinstance(mapping, dict):
                errs.append(f"dao_do_edge_styles.{section}: expected object")
                continue
            for key in mapping:
                checked += 1
                m = _EDGE_KEY_RE.match(key)
                if not m:
                    errs.append(f"dao_do_edge_styles.{section}: malformed edge key {key!r}")
                    continue
                u, v = int(m.group(1)), int(m.group(2))
                if u not in ddm_node_ids or v not in ddm_node_ids:
                    errs.append(f"dao_do_edge_styles.{section}[{key!r}]: node not in dao_do_map.nodes")
                elif (u, v) not in ddm_edge_set and (v, u) not in ddm_edge_set:
                    errs.append(f"dao_do_edge_styles.{section}[{key!r}]: edge not in dao_do_map.edges")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.dao_do_edge_styles", not errs, checked, errs))

    # 2f. dao_do_map.json internal + -> combat_effects.json
    if isinstance(ddm, dict) and isinstance(ce, dict):
        errs = []
        checked = 0
        for sk, nid in (ddm.get("starts") or {}).items():
            checked += 1
            if nid not in ddm_node_ids:
                errs.append(f"dao_do_map.starts[{sk!r}]: unknown node id {nid!r}")
        for idx, edge in enumerate(ddm.get("edges") or []):
            checked += 1
            if not isinstance(edge, list) or len(edge) < 2:
                errs.append(f"dao_do_map.edges[{idx}]: malformed edge {edge!r}")
                continue
            if edge[0] not in ddm_node_ids or edge[1] not in ddm_node_ids:
                errs.append(f"dao_do_map.edges[{idx}]: unknown endpoint in {edge!r}")
        for node in ddm.get("nodes") or []:
            if not isinstance(node, dict):
                continue
            ef = node.get("effect")
            if isinstance(ef, str) and ef.strip():
                checked += 1
                if ef not in ce_ids and _strip_paren(ef) not in ce_ids:
                    errs.append(f"dao_do_map.nodes[{node.get('id')}]: unknown effect {ef!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.dao_do_map", not errs, checked, errs))

    # 2g. dao.json internal refs
    if isinstance(dao, dict):
        errs = []
        checked = 0
        for pc in dao.get("prep_choices") or []:
            if not isinstance(pc, dict):
                continue
            wref = pc.get("way")
            if isinstance(wref, str) and wref:
                checked += 1
                if wref not in way_ids:
                    errs.append(f"dao.prep_choices[{pc.get('id')}]: unknown way {wref!r}")
        for w in dao.get("ways") or []:
            if not isinstance(w, dict):
                continue
            wid = str(w.get("id", "?"))
            pack = w.get("nodes_pack")
            if not isinstance(pack, str):
                continue
            for line in pack.splitlines():
                cols = line.split("\t")
                if len(cols) >= 7 and cols[6]:
                    for tok in cols[6].split(","):
                        tok = tok.strip()
                        if _DAO_EXCL_REF_RE.match(tok):
                            checked += 1
                            tw, tn_s = tok.split(":")
                            tn = int(tn_s)
                            if tw not in way_node_counts:
                                errs.append(f"dao.ways[{wid}]: exclusive ref to unknown way {tok!r}")
                            elif tn < 0 or tn >= way_node_counts[tw]:
                                errs.append(
                                    f"dao.ways[{wid}]: exclusive ref node index out of range {tok!r} "
                                    f"(way has {way_node_counts[tw]} nodes)"
                                )
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.dao", not errs, checked, errs))

    # 2h. items_sets.json -> items_named.json & combat_effects.json
    if isinstance(isets, dict) and isinstance(inamed, dict) and isinstance(ce, dict):
        errs = []
        checked = 0
        for s in isets.get("sets") or []:
            if not isinstance(s, dict):
                continue
            sid = s.get("id", "?")
            for piece in s.get("pieces") or []:
                checked += 1
                if piece not in named_ids:
                    errs.append(f"items_sets[{sid}]: unknown piece item {piece!r}")
            for bonus in s.get("bonuses") or []:
                if not isinstance(bonus, dict):
                    continue
                ef = bonus.get("effect")
                if isinstance(ef, str) and ef.strip():
                    checked += 1
                    if ef not in ce_ids and _strip_paren(ef) not in ce_ids:
                        errs.append(f"items_sets[{sid}]: unknown bonus effect {ef!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.items_sets", not errs, checked, errs))

    # 2i. items_named.json -> combat_effects.json & combat_library.json
    if isinstance(inamed, dict) and isinstance(ce, dict) and isinstance(cl, dict):
        errs = []
        checked = 0
        for it in inamed.get("named") or []:
            if not isinstance(it, dict):
                continue
            iid = it.get("id", "?")
            if it.get("set") and it["set"] not in set_ids:
                checked += 1
                errs.append(f"items_named[{iid}]: unknown set {it['set']!r}")
            for ef in it.get("effects") or []:
                if isinstance(ef, str) and ef.strip():
                    checked += 1
                    if ef not in ce_ids and _strip_paren(ef) not in ce_ids:
                        errs.append(f"items_named[{iid}]: unknown effect {ef!r}")
        cl_items = cl.get("items")
        if isinstance(cl_items, dict):
            cl_item_ids = set(cl_items.keys())
            checked += len(cl_item_ids) + len(named_ids)
            only_cl = sorted(cl_item_ids - named_ids)
            only_named = sorted(named_ids - cl_item_ids)
            if only_cl:
                errs.append(f"combat_library.items IDs missing from items_named.json: {only_cl[:10]}")
            if only_named:
                errs.append(f"items_named.json IDs missing from combat_library.items: {only_named[:10]}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.items_named", not errs, checked, errs))
    elif cl_errs:
        results.append(CheckResult("refs.items_named", False, 0, cl_errs))

    # 2j. dao_do_side_trees.json -> items_cong_phap.json & items_named.json
    if ddst_errs or not isinstance(ddst, dict):
        results.append(CheckResult("refs.dao_do_side_trees", False, 0, ddst_errs or ["root must be object"]))
    elif isinstance(icp, dict) and isinstance(inamed, dict):
        errs = []
        checked = 0
        for tk in (ddst.get("tech_bindings") or {}).keys():
            checked += 1
            if tk not in cp_ids:
                errs.append(f"dao_do_side_trees.tech_bindings: unknown công pháp id {tk!r}")
        for ik in (ddst.get("item_bindings") or {}).keys():
            checked += 1
            if ik not in named_ids:
                errs.append(f"dao_do_side_trees.item_bindings: unknown named item id {ik!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.dao_do_side_trees", not errs, checked, errs))

    # 2k. traits.json opposed_v2 pairs
    if isinstance(traits, dict):
        errs = []
        checked = 0
        for idx, pair in enumerate(traits.get("opposed_v2") or []):
            if not isinstance(pair, list) or len(pair) != 2:
                errs.append(f"traits.opposed_v2[{idx}]: expected 2-element list, got {pair!r}")
                continue
            for tid in pair:
                checked += 1
                if tid not in trait_ids:
                    errs.append(f"traits.opposed_v2[{idx}]: unknown trait id {tid!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.traits_opposed", not errs, checked, errs))

    # 2l. world_history.json cross-file refs
    all_actor_keys = people_keys | beast_keys
    all_sect_keys = sect_keys | fallen_sect_keys
    if isinstance(wh, dict) and isinstance(dao, dict) and isinstance(ddm, dict) and isinstance(inamed, dict) and isinstance(icp, dict) and isinstance(traits, dict):
        errs = []
        checked = 0
        for idx, tie in enumerate(wh.get("ties") or []):
            if not isinstance(tie, dict):
                continue
            for side in ("a", "b"):
                ak = tie.get(side)
                checked += 1
                if ak not in all_actor_keys:
                    errs.append(f"world_history.ties[{idx}].{side}: unknown actor {ak!r}")

        for p in wh.get("people") or []:
            if not isinstance(p, dict):
                continue
            pk = p.get("key", "?")
            sk = p.get("sect")
            if isinstance(sk, str) and sk:
                checked += 1
                if sk not in all_sect_keys:
                    errs.append(f"world_history.people[{pk}]: unknown sect {sk!r}")
            tr = p.get("traits")
            if isinstance(tr, dict):
                for tk, tv in tr.items():
                    items = tv if isinstance(tv, list) else ([tv] if tv else [])
                    for item in items:
                        tid = item.get("id") if isinstance(item, dict) else item
                        if isinstance(tid, str) and tid:
                            checked += 1
                            if tid not in trait_lookup and tid.lower() not in trait_lookup:
                                errs.append(f"world_history.people[{pk}].traits.{tk}: unknown trait {tid!r}")

        for ck, cb in (wh.get("cast_builds") or {}).items():
            checked += 1
            if ck not in all_actor_keys:
                errs.append(f"world_history.cast_builds[{ck!r}]: unknown actor key")
            if not isinstance(cb, dict):
                continue
            cd = cb.get("canonical_dao")
            if isinstance(cd, str) and cd:
                checked += 1
                if cd not in way_ids:
                    errs.append(f"world_history.cast_builds[{ck}].canonical_dao: unknown way {cd!r}")
            for w in cb.get("ways_unlocked") or []:
                wid = w if isinstance(w, str) else (w.get("id") if isinstance(w, dict) else None)
                if wid:
                    checked += 1
                    if wid not in way_ids:
                        errs.append(f"world_history.cast_builds[{ck}].ways_unlocked: unknown way {wid!r}")
            main_tech = cb.get("main")
            mid = main_tech if isinstance(main_tech, str) else (main_tech.get("id") if isinstance(main_tech, dict) else None)
            if mid:
                checked += 1
                if mid not in cp_ids:
                    errs.append(f"world_history.cast_builds[{ck}].main: unknown công pháp {mid!r}")
            for aux_t in cb.get("aux") or []:
                aid = aux_t if isinstance(aux_t, str) else (aux_t.get("id") if isinstance(aux_t, dict) else None)
                if aid:
                    checked += 1
                    if aid not in cp_ids:
                        errs.append(f"world_history.cast_builds[{ck}].aux: unknown công pháp {aid!r}")
            gear = cb.get("gear")
            gear_vals = gear.values() if isinstance(gear, dict) else (gear or [])
            for g in gear_vals:
                gid = g if isinstance(g, str) else (g.get("id") if isinstance(g, dict) else None)
                if gid:
                    checked += 1
                    if gid not in named_ids:
                        errs.append(f"world_history.cast_builds[{ck}].gear: unknown named item {gid!r}")
            for tn in cb.get("tree") or []:
                if isinstance(tn, int) and not isinstance(tn, bool):
                    checked += 1
                    if tn not in ddm_node_ids:
                        errs.append(f"world_history.cast_builds[{ck}].tree: unknown dao_do node {tn!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.world_history", not errs, checked, errs))

    # 2m. cast_ratings.json -> world_history.json
    if not isinstance(cr, dict):
        results.append(CheckResult("refs.cast_ratings", False, 0, cr_errs or ["root must be object"]))
    elif isinstance(wh, dict):
        errs = list(cr_errs)
        entries = cr.get("entries")
        checked = 0
        if not isinstance(entries, dict):
            errs.append("cast_ratings.entries: expected object")
        else:
            for ak in entries:
                checked += 1
                if ak not in all_actor_keys:
                    errs.append(f"cast_ratings.entries: unknown actor key {ak!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.cast_ratings", not errs, checked, errs))

    # 2n. cast_life_events.json -> world_history.json
    if cle_errs or not isinstance(cle, dict):
        results.append(CheckResult("refs.cast_life_events", False, 0, cle_errs or ["root must be object"]))
    elif isinstance(wh, dict):
        errs = []
        checked = 0
        timed_keys = {
            t["cast_key"]
            for t in (cle.get("timed_arrivals") or [])
            if isinstance(t, dict) and isinstance(t.get("cast_key"), str) and t["cast_key"]
        }
        known_cast = people_keys | timed_keys
        for fk in cle.get("featured_cast") or []:
            checked += 1
            if fk not in people_keys:
                errs.append(f"cast_life_events.featured_cast: unknown person key {fk!r}")
        for arc in cle.get("courtship_arcs") or []:
            if not isinstance(arc, dict):
                continue
            aid = arc.get("id", "?")
            for side in ("actor_a", "actor_b"):
                ak = arc.get(side)
                if isinstance(ak, str) and ak:
                    checked += 1
                    if ak not in known_cast:
                        errs.append(f"cast_life_events.courtship_arcs[{aid}].{side}: unknown actor {ak!r}")
        errs = _cap_errors(errs)
        results.append(CheckResult("refs.cast_life_events", not errs, checked, errs))

    return results


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entry point for cross-file data ID referential integrity checks."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(
        description=__doc__.splitlines()[0],
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--root", default=str(DEFAULT_ROOT), help="Repository root directory")
    parser.add_argument("--check", action="store_true", help="Run all data referential integrity checks (default)")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON output")
    parser.add_argument("--verbose", action="store_true", help="Show passing checks as well as failures")
    args = parser.parse_args(list(argv) if argv is not None else None)

    started = time.monotonic()
    results = run_all_checks(Path(args.root))
    elapsed = time.monotonic() - started
    failed = [r for r in results if not r.ok]
    total_refs = sum(r.checked for r in results)

    if args.json:
        print(
            json.dumps(
                {
                    "ok": not failed,
                    "seconds": round(elapsed, 3),
                    "checks_run": len(results),
                    "passed": len(results) - len(failed),
                    "failed": len(failed),
                    "items_checked": total_refs,
                    "results": [dataclasses.asdict(r) for r in results],
                },
                ensure_ascii=False,
                indent=2,
            )
        )
        return 1 if failed else 0

    for r in results:
        if not r.ok or args.verbose:
            tag = "PASS" if r.ok else "FAIL"
            print(f"{tag:<4}  {r.name:<30}  ({r.checked:,} checked)")
            for err in r.errors:
                print(f"      - {err}")

    print(
        f"check_data_refs: {len(results) - len(failed)}/{len(results)} passed "
        f"({total_refs:,} IDs/refs checked), {len(failed)} failed in {elapsed:.2f}s"
    )
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
