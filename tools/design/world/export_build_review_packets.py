#!/usr/bin/env python3
"""Export ground-truth Build Review Packets (v1 Pilot 50 & v2 Multi-Wave).

Compiles completely self-contained, zero-guesswork ground-truth dossiers directly from
canonical ``assets/data/*.json`` sources and Pass 2 diagnostics in ``assign_build_levels.py``.

v1 Pilot 50 outputs under ``design/builds/cast-reviews/packets/``:
  - ``pilot50_manifest.json`` : ordered roster, pilot groups, batch assignments, advisor
                                staging paths, and cross-tier calibration anchors
  - ``pilot50_data.json``     : full machine-readable structured dossiers for all 50 builds
  - ``batch_01.md``           : compact Markdown dossiers for builds #1-#25
  - ``batch_02.md``           : compact Markdown dossiers for builds #26-#50

v2 Multi-Wave outputs under ``design/builds/cast-reviews/v2/packets/``:
  - ``manifest.json``         : ordered scope roster, wave specs (w01..wNN), calibration
                                anchors, and advisor/synthesis staging path templates
  - ``all_packets_data.json`` : full structured ground-truth dossiers for all builds in scope
  - ``w01.md`` .. ``wNN.md``  : self-contained 15-build wave Markdown dossiers

Usage:
  python -I tools/design/world/export_build_review_packets.py --pilot 50
  python -I tools/design/world/export_build_review_packets.py --v2 --scope handcrafted --wave-size 15
  python -I tools/design/world/export_build_review_packets.py --v2 --scope all-living --wave-size 15
"""

from __future__ import annotations

import argparse
import json
import sys
from collections import Counter
from pathlib import Path
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import assign_build_levels as abl  # noqa: E402

DEFAULT_OUT_DIR = REPO_ROOT / "design" / "builds" / "cast-reviews" / "packets"
DEFAULT_V2_OUT_DIR = REPO_ROOT / "design" / "builds" / "cast-reviews" / "v2" / "packets"

ADVISOR_IDS: tuple[str, ...] = (
    "lore-advisor",
    "game-master",
    "poe-vet",
    "sts-vet",
    "autobattler-vet",
)

FLAGSHIP_HEROINES_PRIORITY: tuple[str, ...] = (
    "tham_chieu_anh",
    "to_cam_loan",
    "ve_tinh_han",
    "bach_ngung_lo",
    "trieu_xich_ha",
    "ta_thanh_loan",
)

V2_PRIORITY_TRAPS: tuple[str, ...] = (
    "to_duong_chi",
    "co_da_lan",
    "ngu_tran_bac",
    "tram_tich_duong",
    "lang_hong_tieu",
    "tieu_lac_anh",
)

FLAGGED_TRAPS_PRIORITY: tuple[str, ...] = (
    "to_duong_chi",
    "co_da_lan",
    "ngu_tran_bac",
    "tram_tich_duong",
    "lang_hong_tieu",
    "tieu_lac_anh",
    "ngu_lam_son",
    "mac_van_thu",
    "bien_chan_loi",
    "chu_tinh_khu",
    "tu_khong_hac_nien",
)

V2_BL_GROUP_NAMES: dict[int, str] = {
    9: "apex_lv9",
    8: "mastercraft_lv8",
    7: "synergy_engine_lv7",
    6: "signature_concept_lv6",
    5: "kit_complete_lv5",
    4: "stat_tree_crafted_lv4",
    3: "foundation_lv3",
    2: "skeleton_lv2",
    1: "minimal_lv1",
    0: "unauthored_lv0",
}

TRAIT_CATEGORY_MAP: tuple[tuple[str, str], ...] = (
    ("personality", "personality"),
    ("calling", "callings"),
    ("fate_given", "fate"),
    ("gained", "gained"),
    ("upbringing", "upbringing"),
    ("talent", "talent"),
    ("path", "path"),
    ("lifestyle", "lifestyle"),
    ("health", "health"),
    ("coping", "coping"),
)

REALM_LABELS: dict[str, str] = {
    "luyen_khi": "Luyện Khí",
    "truc_co": "Trúc Cơ",
    "ket_dan": "Kết Đan",
    "nguyen_anh": "Nguyên Anh",
    "hoa_than": "Hóa Thần",
}


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _fmt_num(val: Any) -> str:
    if isinstance(val, float):
        if val.is_integer():
            return str(int(val))
        return f"{val:.3g}"
    return str(val)


def _fmt_mod(mod: dict[str, Any]) -> str:
    key = str(mod.get("key") or mod.get("stat") or "")
    val = mod.get("value")
    scope = mod.get("scope") or []
    sign = "+" if isinstance(val, (int, float)) and val >= 0 else ""
    val_s = f"{sign}{_fmt_num(val)}" if val is not None else ""
    if scope:
        return f"{key} {val_s} [{', '.join(str(s) for s in scope)}]"
    return f"{key} {val_s}".strip()


def _build_trait_index(traits_data: dict[str, Any]) -> dict[str, dict[str, dict[str, Any]]]:
    idx: dict[str, dict[str, dict[str, Any]]] = {}
    for pcat, tcat in TRAIT_CATEGORY_MAP:
        bucket: dict[str, dict[str, Any]] = {}
        entries = traits_data.get(tcat) or []
        if isinstance(entries, list):
            for entry in entries:
                if not isinstance(entry, dict):
                    continue
                for kfield in ("id", "name"):
                    kv = entry.get(kfield)
                    if kv:
                        bucket[str(kv).strip().lower()] = entry
        idx[pcat] = bucket
    for rk, rv in (traits_data.get("retired_fates") or {}).items():
        if isinstance(rv, dict):
            idx.setdefault("fate_given", {})[str(rk).strip().lower()] = rv
    return idx


def _resolve_traits(
    raw_traits: dict[str, Any],
    trait_index: dict[str, dict[str, dict[str, Any]]],
) -> dict[str, list[dict[str, Any]]]:
    out: dict[str, list[dict[str, Any]]] = {}
    for pcat, _ in TRAIT_CATEGORY_MAP:
        raw_val = raw_traits.get(pcat)
        if not raw_val:
            continue
        items = raw_val if isinstance(raw_val, list) else [raw_val]
        resolved_list: list[dict[str, Any]] = []
        bucket = trait_index.get(pcat, {})
        for it in items:
            if isinstance(it, dict):
                tid = str(it.get("id") or "").strip()
                tier = int(it.get("tier") or 1)
            else:
                tid = str(it).strip()
                tier = None
            if not tid:
                continue
            tdef = bucket.get(tid.lower()) or {}
            name = str(tdef.get("name") or tid)
            name_vi = str(tdef.get("name_vi") or "")
            meaning = str(tdef.get("meaning") or "").strip()

            stat_bits: list[str] = []
            if pcat == "talent" and tier is not None:
                tier_names = tdef.get("tier_names") or []
                tier_names_vi = tdef.get("tier_names_vi") or []
                if 1 <= tier <= len(tier_names):
                    name = f"{tier_names[tier - 1]} (T{tier})"
                if 1 <= tier <= len(tier_names_vi):
                    name_vi = str(tier_names_vi[tier - 1])
                tiers_list = tdef.get("tiers") or []
                if 1 <= tier <= len(tiers_list) and isinstance(tiers_list[tier - 1], dict):
                    t_obj = tiers_list[tier - 1]
                    for sk, sv in (t_obj.get("talent") or {}).items():
                        sign = "+" if isinstance(sv, (int, float)) and sv >= 0 else ""
                        stat_bits.append(f"{sk} {sign}{_fmt_num(sv)}")
                    for row in t_obj.get("rows") or []:
                        if isinstance(row, dict):
                            stat_bits.append(_fmt_mod(row))
            else:
                for row in tdef.get("boon") or []:
                    if isinstance(row, dict):
                        stat_bits.append(_fmt_mod(row))
                for row in tdef.get("cost") or []:
                    if isinstance(row, dict):
                        stat_bits.append(_fmt_mod(row))
                for row in tdef.get("rows") or []:
                    if isinstance(row, dict):
                        stat_bits.append(_fmt_mod(row))

            world_price = str(tdef.get("world_price") or "").strip()
            if world_price:
                stat_bits.append(f"world_price: {world_price}")
            trigger = str(tdef.get("trigger") or "").strip()
            if trigger:
                stat_bits.append(f"trigger: {trigger}")

            meaning_full = meaning
            if stat_bits:
                mods_txt = "; ".join(stat_bits)
                meaning_full = f"{meaning} ({mods_txt})" if meaning else mods_txt

            entry_rec: dict[str, Any] = {
                "id": str(tdef.get("id") or tid),
                "name": name,
                "name_vi": name_vi,
                "meaning": meaning_full,
            }
            if tier is not None:
                entry_rec["tier"] = tier
            resolved_list.append(entry_rec)
        if resolved_list:
            out[pcat] = resolved_list
    return out


def _resolve_effect_entry(
    raw_effect: Any,
    effects_lib: dict[str, dict[str, Any]],
) -> dict[str, Any]:
    if isinstance(raw_effect, dict):
        raw_name = str(raw_effect.get("name") or raw_effect.get("id") or "").strip()
        inline_rule = str(raw_effect.get("rule") or "").strip()
        inline_closes = str(raw_effect.get("closes") or "").strip()
    else:
        raw_name = str(raw_effect).strip()
        inline_rule = ""
        inline_closes = ""

    short_name = raw_name.split(" (")[0].strip()
    ed = effects_lib.get(short_name) or effects_lib.get(raw_name) or {}
    rule = str(ed.get("rule") or "").strip() or inline_rule
    rec: dict[str, Any] = {
        "name": raw_name,
        "key": short_name,
        "rule": rule,
    }
    if inline_closes:
        rec["closes"] = inline_closes
    if ed.get("only_tag"):
        rec["only_tag"] = str(ed["only_tag"]).strip().lower()
    if ed.get("not_run"):
        rec["not_run"] = True
    if ed.get("art_tag_grant"):
        rec["art_tag_grant"] = ed["art_tag_grant"]
    if ed.get("stack_alias"):
        rec["stack_alias"] = ed["stack_alias"]
    return rec


def _synthesize_ward_rule(fields: dict[str, Any]) -> str:
    """Synthesize a concise ground-truth mechanical rule string from combat_library ward fields."""
    if not isinstance(fields, dict) or not fields:
        return ""
    model = str(fields.get("model") or "").strip()
    parts: list[str] = []
    pl = fields.get("payload")
    if isinstance(pl, dict) and pl:
        pl_s = ", ".join(f"+{_fmt_num(v)} {k}" for k, v in pl.items())
        parts.append(f"defense {pl_s}")
    if fields.get("shield") is not None:
        sh = float(fields["shield"])
        parts.append(f"shield {sh * 100:.1f}% HP")
    if fields.get("cost") is not None:
        parts.append(f"cost {float(fields['cost']) * 100:.2g}% Qi")
    if fields.get("reserve") is not None:
        parts.append(f"reserves {float(fields['reserve']) * 100:.2g}% Qi")
    if fields.get("drain_base") is not None:
        parts.append(f"drain {_fmt_num(fields['drain_base'])} Qi/s")
    if fields.get("cooldown") is not None:
        parts.append(f"cd {_fmt_num(fields['cooldown'])}s")
    if fields.get("up") is not None:
        parts.append(f"uptime {_fmt_num(fields['up'])}s")
    if not parts and not model:
        return ""
    prefix = f"{model.capitalize()} ward" if model else "Ward"
    return f"{prefix}: " + ", ".join(parts) if parts else prefix


def _summarize_art_mechanics(art: dict[str, Any]) -> tuple[dict[str, Any], str]:
    """Extract compact structured & human-readable mechanical fields for one combat art."""
    mechs: dict[str, Any] = {}
    parts: list[str] = []

    if art.get("debuff"):
        mechs["debuff"] = art["debuff"]
        d = art["debuff"]
        parts.append(f"debuff={d[0]}stk/{d[1]}s" if isinstance(d, list) and len(d) >= 2 else f"debuff={d}")
    if art.get("buff"):
        mechs["buff"] = art["buff"]
        b = art["buff"]
        parts.append(f"buff={b[0]}stk/{b[1]}s" if isinstance(b, list) and len(b) >= 2 else f"buff={b}")
    if art.get("empower"):
        mechs["empower_count"] = len(art["empower"])
        parts.append(f"empower({len(art['empower'])})")
    if art.get("steps"):
        mechs["steps_count"] = len(art["steps"])
        parts.append(f"steps({len(art['steps'])})")
    if art.get("states"):
        st_ids = [str(s.get("id") or s) if isinstance(s, dict) else str(s) for s in art["states"]]
        mechs["states"] = st_ids
        parts.append(f"states=[{','.join(st_ids)}]")
    if art.get("statuses"):
        su_ids = [
            f"{s.get('id')}({s.get('dur', '')}s)" if isinstance(s, dict) else str(s)
            for s in art["statuses"]
        ]
        mechs["statuses"] = su_ids
        parts.append(f"statuses=[{','.join(su_ids)}]")
    if art.get("counters"):
        c_ids = [str(c.get("id") or c) if isinstance(c, dict) else str(c) for c in art["counters"]]
        mechs["counters"] = c_ids
        parts.append(f"counters=[{','.join(c_ids)}]")
    if art.get("guards"):
        mechs["guards_count"] = len(art["guards"])
        parts.append(f"guards({len(art['guards'])})")
    if art.get("convert"):
        cv = art["convert"]
        mechs["convert"] = cv
        if isinstance(cv, dict):
            to_t = cv.get("to", "?")
            sh = cv.get("share")
            if isinstance(sh, (int, float)):
                parts.append(f"convert={to_t}({int(round(sh * 100))}%)")
            else:
                parts.append(f"convert={to_t}")
        else:
            parts.append(f"convert={cv}")
    if float(art.get("hp_cost") or 0) > 0:
        mechs["hp_cost"] = art["hp_cost"]
        parts.append(f"hp_cost={_fmt_num(art['hp_cost'])}")
    if int(art.get("cleanse") or 0) > 0:
        mechs["cleanse"] = art["cleanse"]
        parts.append(f"cleanse={art['cleanse']}")
    if float(art.get("bypass") or 0) > 0:
        mechs["bypass"] = art["bypass"]
        parts.append(f"bypass={_fmt_num(art['bypass'])}")
    if int(art.get("charges") or 1) > 1:
        mechs["charges"] = art["charges"]
        parts.append(f"charges={art['charges']}")
    if float(art.get("qi_restore") or 0) > 0:
        mechs["qi_restore"] = art["qi_restore"]
        parts.append(f"qi_restore={_fmt_num(art['qi_restore'])}")
    if art.get("split"):
        mechs["split"] = art["split"]
        parts.append(f"split={art['split']}")
    if float(art.get("soul_pct") or 0) > 0:
        mechs["soul_pct"] = art["soul_pct"]
        parts.append(f"soul_pct={_fmt_num(art['soul_pct'])}")
    if float(art.get("soul_part") or 0) > 0:
        mechs["soul_part"] = art["soul_part"]
        parts.append(f"soul_part={_fmt_num(art['soul_part'])}")
    if art.get("movements"):
        mechs["movements_count"] = len(art["movements"])
        parts.append(f"movements({len(art['movements'])})")
    if float(art.get("escape") or 0) > 0:
        mechs["escape"] = art["escape"]
        parts.append(f"escape={_fmt_num(art['escape'])}")
    if art.get("effects"):
        ev_triggers = [str(e.get("on") or "?") for e in art["effects"] if isinstance(e, dict)]
        mechs["effect_triggers"] = ev_triggers
        mechs["effects_count"] = len(art["effects"])
        parts.append(f"triggers=[{','.join(ev_triggers)}]")

    return mechs, ("; ".join(parts) if parts else "straight strike/effect")


def select_pilot_roster(
    metrics: dict[str, dict[str, Any]],
    count: int = 50,
) -> list[tuple[str, str]]:
    """Return deterministic ``[(cast_id, pilot_group), ...]`` of length ``count``."""
    selected: list[tuple[str, str]] = []
    seen: set[str] = set()

    def _add(cid: str, group: str) -> None:
        if len(selected) >= count or cid in seen:
            return
        m = metrics.get(cid)
        if not m or m.get("kind") != "living":
            return
        seen.add(cid)
        selected.append((cid, group))

    # 1. All Build Lv 9 Apex Builds (10)
    lv9 = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["build_level"] == 9),
        key=abl._sort_key_depth,
    )
    for m in lv9:
        _add(m["key"], "apex_lv9")

    # 2. All Build Lv 8 Proven Mastercraft Builds (28)
    lv8 = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["build_level"] == 8),
        key=abl._sort_key_depth,
    )
    for m in lv8:
        _add(m["key"], "mastercraft_lv8")

    # 3. Top Flagship Heroines & High-Content Cast not already in (1)+(2)
    for cid in FLAGSHIP_HEROINES_PRIORITY:
        _add(cid, "flagship_heroine")

    # 4. Top High-Profile Flagged trap / Anti-Synergy Builds not already selected
    for cid in FLAGGED_TRAPS_PRIORITY:
        _add(cid, "flagged_trap")

    # Deterministic fallback if count > 50
    if len(selected) < count:
        extra_traps = sorted(
            (
                m
                for m in metrics.values()
                if m["kind"] == "living" and m["mimic_rating"] == "trap" and m["key"] not in seen
            ),
            key=lambda m: (-m["content_level"], -m["build_level"], m["synergy_coherence"], m["key"]),
        )
        for m in extra_traps:
            _add(m["key"], "flagged_trap")

    if len(selected) < count:
        rest = sorted(
            (m for m in metrics.values() if m["kind"] == "living" and m["has_build"] and m["key"] not in seen),
            key=abl._sort_key_depth,
        )
        for m in rest:
            _add(m["key"], "additional")

    if len(selected) != count:
        raise RuntimeError(f"Expected exactly {count} pilot builds, got {len(selected)}")
    return selected


def select_v2_roster(
    metrics: dict[str, dict[str, Any]],
    scope: str = "handcrafted",
) -> list[tuple[str, str]]:
    """Return deterministic v2 ``[(cast_id, tier_group), ...]`` for ``handcrafted`` or ``all-living``."""
    if scope not in ("handcrafted", "all-living"):
        raise ValueError(f"Unsupported scope '{scope}'. Expected 'handcrafted' or 'all-living'.")

    min_bl = 4 if scope == "handcrafted" else 0
    selected: list[tuple[str, str]] = []
    seen: set[str] = set()

    def _elo_num(m: dict[str, Any]) -> float:
        e = m.get("elo")
        return float(e) if isinstance(e, (int, float)) else -1e18

    def _elo_desc_key(m: dict[str, Any]) -> tuple[float, int, str]:
        return (-_elo_num(m), -int(m.get("content_level") or 0), str(m["key"]))

    def _tier_sort_key(m: dict[str, Any]) -> tuple[int, float, str]:
        return (-int(m.get("content_level") or 0), -_elo_num(m), str(m["key"]))

    def _add(cid: str, group: str) -> None:
        if cid in seen:
            return
        m = metrics.get(cid)
        if not m or m.get("kind") != "living" or int(m.get("build_level") or 0) < min_bl:
            return
        seen.add(cid)
        selected.append((cid, group))

    # 1. All BL 9 Apex builds (sorted by Elo desc)
    lv9 = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["build_level"] == 9),
        key=_elo_desc_key,
    )
    for m in lv9:
        _add(m["key"], "apex_lv9")

    # 2. All BL 8 Mastercraft builds (sorted by Elo desc)
    lv8 = sorted(
        (m for m in metrics.values() if m["kind"] == "living" and m["build_level"] == 8),
        key=_elo_desc_key,
    )
    for m in lv8:
        _add(m["key"], "mastercraft_lv8")

    # 3. Remaining Pilot 50 priority Flagship Heroines & Flagged Traps
    for cid in FLAGSHIP_HEROINES_PRIORITY:
        _add(cid, "flagship_heroine")
    for cid in V2_PRIORITY_TRAPS:
        _add(cid, "flagged_trap")

    # 4. Remaining builds by descending BL tier (7 -> 6 -> 5 -> 4, plus 3 -> 0 if all-living),
    #    each tier sorted by (-content_level, -elo, id)
    for bl in range(7, min_bl - 1, -1):
        grp = V2_BL_GROUP_NAMES.get(bl, f"bl{bl}")
        tier_builds = sorted(
            (
                m
                for m in metrics.values()
                if m["kind"] == "living" and m["build_level"] == bl and m["key"] not in seen
            ),
            key=_tier_sort_key,
        )
        for m in tier_builds:
            _add(m["key"], grp)

    return selected


def _compile_roster_packets(
    repo_root: Path,
    metrics: dict[str, dict[str, Any]],
    roster: list[tuple[str, str]],
) -> tuple[list[dict[str, Any]], list[dict[str, str]]]:
    """Compile ground-truth packet dicts for an ordered ``[(cast_id, group), ...]`` roster."""
    data_dir = repo_root / "assets" / "data"
    wh = _load_json(data_dir / "world_history.json")
    traits_data = _load_json(data_dir / "traits.json")
    cp = _load_json(data_dir / "items_cong_phap.json")
    inamed = _load_json(data_dir / "items_named.json")
    iart = _load_json(data_dir / "items_artifacts.json")
    isets = _load_json(data_dir / "items_sets.json")
    ddm = _load_json(data_dir / "dao_do_map.json")
    dao = _load_json(data_dir / "dao.json")
    clib = _load_json(data_dir / "combat_library.json")
    cfx = _load_json(data_dir / "combat_effects.json")

    start_year = int(wh.get("start_year") or 1200)
    people_by_id = {p["key"]: p for p in (wh.get("people") or [])}
    beasts_by_id = {b["key"]: b for b in (wh.get("beasts") or [])}
    sects_by_id = {s["key"]: s for s in (wh.get("sects") or []) if isinstance(s, dict) and s.get("key")}
    cast_builds = wh.get("cast_builds") or {}

    trait_index = _build_trait_index(traits_data)
    cp_by_id = {str(t["id"]): t for t in (cp.get("templates") or []) if isinstance(t, dict) and t.get("id")}
    named_by_id = {str(it["id"]): it for it in (inamed.get("named") or []) if isinstance(it, dict) and it.get("id")}
    artifact_bases_by_id = {
        str(b["id"]): b for b in (iart.get("bases") or []) if isinstance(b, dict) and b.get("id")
    }
    sets_list = [s for s in (isets.get("sets") or []) if isinstance(s, dict)]
    set_min_pieces = int((isets.get("constants") or {}).get("set_bonus_min_pieces", 2))
    nodes_by_id = {
        int(n["id"]): n for n in (ddm.get("nodes") or []) if isinstance(n, dict) and n.get("id") is not None
    }
    ways_by_id = {str(w["id"]): w for w in (dao.get("ways") or []) if isinstance(w, dict) and w.get("id")}

    arts_lib: dict[str, dict[str, Any]] = clib.get("arts") or {}
    lib_items: dict[str, dict[str, Any]] = clib.get("items") or {}
    lib_tech_effects: dict[str, list[Any]] = clib.get("tech_effects") or {}
    lib_bases: dict[str, dict[str, Any]] = clib.get("bases") or {}
    effects_lib: dict[str, dict[str, Any]] = cfx.get("effects") or {}

    packets: list[dict[str, Any]] = []
    unresolved_rules: list[dict[str, str]] = []

    for idx, (cid, group) in enumerate(roster, start=1):
        p = people_by_id[cid]
        cb = cast_builds.get(cid) or {}
        m = metrics[cid]

        born = p.get("born")
        age = (start_year - int(born)) if isinstance(born, (int, float)) else None

        sect_key = str(p.get("sect") or "").strip()
        sect_obj = sects_by_id.get(sect_key)
        sect_info = (
            {
                "id": sect_key,
                "name": str(sect_obj.get("name") or sect_key),
                "name_han": str(sect_obj.get("name_han") or ""),
                "alignment": str(sect_obj.get("alignment") or ""),
                "kind": str(sect_obj.get("kind") or ""),
                "gloss": str(sect_obj.get("gloss") or ""),
                "specialty": str(sect_obj.get("specialty") or ""),
                "lineage_elements": list(sect_obj.get("lineage_elements") or []),
                "accepted_variants": list(sect_obj.get("accepted_variants") or []),
            }
            if sect_obj
            else None
        )

        # Owned beasts
        owned_beasts_info: list[dict[str, Any]] = []
        for bk in m["beasts_owned"]:
            b = beasts_by_id.get(bk)
            if not b:
                continue
            b_combat = b.get("combat") if isinstance(b.get("combat"), dict) else {}
            owned_beasts_info.append(
                {
                    "id": bk,
                    "name_hv": str(b.get("name_hv") or bk),
                    "name_han": str(b.get("name_han") or ""),
                    "species": str(b.get("species") or ""),
                    "realm": str(b.get("realm") or ""),
                    "stage": int(b.get("stage") or 0),
                    "loyalty": b.get("loyalty"),
                    "root": b.get("root") or {},
                    "combat": {
                        "strikes": b_combat.get("strikes"),
                        "power_share": b_combat.get("power_share"),
                        "note": str(b_combat.get("note") or "").strip(),
                    },
                }
            )

        # Collect held effects (with sources) so we know exact only_tag & art_tag_grant rules
        only_tag_rules: list[dict[str, str]] = []
        art_tag_grants: list[dict[str, Any]] = []

        def _register_effect(eff_rec: dict[str, Any], source_label: str) -> None:
            if not eff_rec.get("rule"):
                unresolved_rules.append(
                    {"cast_id": cid, "kind": "effect", "id": str(eff_rec.get("name") or ""), "source": source_label}
                )
            if eff_rec.get("not_run"):
                return
            if eff_rec.get("only_tag"):
                only_tag_rules.append(
                    {
                        "only_tag": str(eff_rec["only_tag"]),
                        "effect": str(eff_rec["name"]),
                        "source": source_label,
                    }
                )
            for rule in eff_rec.get("art_tag_grant") or []:
                if isinstance(rule, dict):
                    art_tag_grants.append(rule)

        # --- Techniques ---
        main_obj = cb.get("main") if isinstance(cb.get("main"), dict) else {}
        aux_list = [a for a in (cb.get("aux") or []) if isinstance(a, dict) and str(a.get("tech") or "").strip()]

        def _compile_tech(tobj: dict[str, Any], slot: str) -> dict[str, Any]:
            tid = str(tobj.get("tech") or "").strip()
            lay = int(tobj.get("layer") or 1)
            tpl = cp_by_id.get(tid) or {}
            unlocked_ids: list[str] = []
            for ab in tpl.get("abilities") or []:
                if isinstance(ab, dict) and int(ab.get("unlock_layer", 1)) <= lay:
                    aid = str(ab.get("ability_id") or "").strip()
                    if aid and aid not in unlocked_ids:
                        unlocked_ids.append(aid)

            raw_effs = tpl.get("effects") or lib_tech_effects.get(tid) or []
            tech_effs: list[dict[str, Any]] = []
            for ef in raw_effs:
                if isinstance(ef, dict) and int(ef.get("unlock_layer", 1)) > lay:
                    continue
                ename = str(ef.get("name") if isinstance(ef, dict) else ef).strip()
                if not ename:
                    continue
                erec = _resolve_effect_entry(ename, effects_lib)
                _register_effect(erec, f"tech:{tid}")
                tech_effs.append(erec)

            return {
                "slot": slot,
                "id": tid,
                "name": str(tpl.get("name") or tid),
                "tier": int(tpl.get("tier") or 0),
                "layer": lay,
                "max_layers": int(tpl.get("layers") or lay),
                "elements": list(tpl.get("names") or []),
                "bonuses": list(tpl.get("bonuses") or []),
                "passives": list(tpl.get("passives") or []),
                "effects": tech_effs,
                "unlocked_arts": unlocked_ids,
            }

        main_tech_info = _compile_tech(main_obj, "main") if str(main_obj.get("tech") or "").strip() else None
        aux_tech_infos = [_compile_tech(a, f"aux_{i}") for i, a in enumerate(aux_list, start=1)]

        # --- Gear & Artifact Sets ---
        gear_list = [g for g in (cb.get("gear") or []) if isinstance(g, dict)]
        equipped_named_ids: list[str] = []
        gear_infos: list[dict[str, Any]] = []
        wards_infos: list[dict[str, Any]] = []
        reserve_arts_infos: list[dict[str, Any]] = []
        item_art_sources: list[tuple[str, str, dict[str, Any] | None]] = []
        rolled_common_arts: list[tuple[str, str]] = []

        for g in gear_list:
            raw_nid = g.get("named")
            if raw_nid:
                nid = str(raw_nid)
                equipped_named_ids.append(nid)
                it = named_by_id.get(nid) or {}
                litem = lib_items.get(nid) or {}

                item_effs: list[dict[str, Any]] = []
                for ef in it.get("effects") or []:
                    erec = _resolve_effect_entry(ef, effects_lib)
                    _register_effect(erec, f"item:{nid}")
                    item_effs.append(erec)

                item_art_ids: list[str] = []
                for aid in litem.get("arts") or []:
                    aid_s = str(aid)
                    if aid_s not in item_art_ids:
                        item_art_ids.append(aid_s)
                        item_art_sources.append((aid_s, f"item:{nid}", None))
                for aobj in it.get("arts") or []:
                    aid_s = str(aobj.get("id") if isinstance(aobj, dict) else aobj)
                    if aid_s and aid_s not in item_art_ids:
                        item_art_ids.append(aid_s)
                        item_art_sources.append((aid_s, f"item:{nid}", aobj if isinstance(aobj, dict) else None))

                # Wards (merge items_named.json + combat_library.json["items"])
                lwards_by_id = {
                    str(w.get("id")): w for w in (litem.get("wards") or []) if isinstance(w, dict) and w.get("id")
                }
                item_ward_ids: list[str] = []
                for w in it.get("wards") or []:
                    if isinstance(w, dict):
                        wid = str(w.get("id") or "")
                        lw = lwards_by_id.get(wid) or {}
                        w_fields = lw.get("fields") or {}
                        item_ward_ids.append(wid)
                        w_rule = str(w.get("rule") or lw.get("rule") or "").strip() or _synthesize_ward_rule(w_fields)
                        if not w_rule:
                            unresolved_rules.append(
                                {"cast_id": cid, "kind": "ward", "id": wid, "source": f"item:{nid}"}
                            )
                        wards_infos.append(
                            {
                                "id": wid,
                                "name": str(w.get("name") or lw.get("name") or wid),
                                "source_item": nid,
                                "source_item_name": str(it.get("name") or nid),
                                "rule": w_rule,
                                "fields": w_fields,
                            }
                        )

                # Reserve arts (merge items_named.json + combat_library.json["items"])
                lres_by_id = {
                    str(r.get("id")): r
                    for r in (litem.get("reserve_arts") or [])
                    if isinstance(r, dict) and r.get("id")
                }
                item_res_ids: list[str] = []
                for r in it.get("reserve_arts") or []:
                    if isinstance(r, dict):
                        rid = str(r.get("id") or "")
                        lr = lres_by_id.get(rid) or {}
                        item_res_ids.append(rid)
                        r_rule = str(r.get("rule") or lr.get("rule") or "").strip()
                        if not r_rule:
                            unresolved_rules.append(
                                {"cast_id": cid, "kind": "reserve_art", "id": rid, "source": f"item:{nid}"}
                            )
                        reserve_arts_infos.append(
                            {
                                "id": rid,
                                "name": str(r.get("name") or lr.get("name") or rid),
                                "source_item": nid,
                                "source_item_name": str(it.get("name") or nid),
                                "reserve": r.get("reserve") if r.get("reserve") is not None else lr.get("reserve"),
                                "rule": r_rule,
                                "grants": list(lr.get("grants") or r.get("grants") or []),
                            }
                        )

                holder = str(it.get("holder") or "")
                gear_infos.append(
                    {
                        "kind": "named",
                        "id": nid,
                        "name": str(it.get("name") or nid),
                        "base": str(it.get("base") or ""),
                        "grade": int(it.get("grade") or 0),
                        "element": str(it.get("element") or ""),
                        "family": str(it.get("family") or ""),
                        "holder": holder,
                        "holder_matches": holder == cid,
                        "unique": bool(it.get("unique")),
                        "modifiers": list(it.get("modifiers") or []),
                        "effects": item_effs,
                        "arts": item_art_ids,
                        "wards": item_ward_ids,
                        "reserve_arts": item_res_ids,
                    }
                )
            else:
                bkey = str(g.get("base") or "")
                ab_def = artifact_bases_by_id.get(bkey) or {}
                lb_def = lib_bases.get(bkey) or {}
                common_art = str(lb_def.get("common_art") or "")
                raw_cw = lb_def.get("common_ward")
                if isinstance(raw_cw, dict):
                    common_ward: Any = {
                        "id": str(raw_cw.get("id") or ""),
                        "name": str(raw_cw.get("name") or raw_cw.get("id") or ""),
                        "fields": raw_cw.get("fields") or {},
                    }
                elif raw_cw:
                    common_ward = str(raw_cw)
                else:
                    common_ward = None
                if "weapon" in (lb_def.get("roles") or []) and common_art:
                    rolled_common_arts.append((common_art, f"base_weapon:{bkey}"))
                gear_infos.append(
                    {
                        "kind": "base",
                        "base": bkey,
                        "name": str(ab_def.get("name") or bkey),
                        "roles": list(lb_def.get("roles") or ab_def.get("roles") or []),
                        "grade": int(g.get("grade") or 0),
                        "element": str(g.get("element") or ""),
                        "common_art": common_art or None,
                        "common_ward": common_ward,
                    }
                )

        # Active & Partial Artifact Sets
        eq_named_set = set(equipped_named_ids)
        artifact_sets_infos: list[dict[str, Any]] = []
        for st in sets_list:
            pieces = [str(pc) for pc in (st.get("pieces") or [])]
            if not pieces:
                continue
            equipped_pcs = [pc for pc in pieces if pc in eq_named_set]
            if not equipped_pcs:
                continue
            missing_pcs = [pc for pc in pieces if pc not in eq_named_set]
            matched_cnt = len(equipped_pcs)
            is_active = matched_cnt >= set_min_pieces
            is_complete = matched_cnt >= len(pieces)

            unlocked_bonuses: list[dict[str, Any]] = []
            locked_bonuses: list[dict[str, Any]] = []
            for bn in st.get("bonuses") or []:
                if not isinstance(bn, dict):
                    continue
                req_pcs = int(bn.get("pieces", 99))
                eff_str = str(bn.get("effect") or "").strip()
                eff_rec = _resolve_effect_entry(eff_str, effects_lib) if eff_str else None
                b_entry = {
                    "pieces": req_pcs,
                    "modifiers": list(bn.get("modifiers") or []),
                    "effect": eff_rec,
                }
                if req_pcs <= matched_cnt:
                    unlocked_bonuses.append(b_entry)
                    if eff_rec:
                        _register_effect(eff_rec, f"set:{st.get('id')}")
                else:
                    locked_bonuses.append(b_entry)
                    if eff_rec and not eff_rec.get("rule"):
                        unresolved_rules.append(
                            {
                                "cast_id": cid,
                                "kind": "set_effect_locked",
                                "id": str(eff_rec.get("name") or ""),
                                "source": f"set:{st.get('id')}",
                            }
                        )

            artifact_sets_infos.append(
                {
                    "id": str(st.get("id") or ""),
                    "name": str(st.get("name") or ""),
                    "equipped_count": matched_cnt,
                    "total_pieces": len(pieces),
                    "is_active": is_active,
                    "is_complete": is_complete,
                    "equipped_pieces": equipped_pcs,
                    "missing_pieces": missing_pcs,
                    "unlocked_bonuses": unlocked_bonuses,
                    "locked_bonuses": locked_bonuses,
                    "story": str(st.get("story") or "").strip(),
                }
            )

        # --- Đạo Đồ Tree & The Way (register tree effects BEFORE checking only_tag on arts!) ---
        tree_raw = cb.get("tree") if isinstance(cb.get("tree"), dict) else {}
        tree_start = str(tree_raw.get("start") or "").strip()
        raw_targets = tree_raw.get("targets") if isinstance(tree_raw.get("targets"), list) else []
        tree_nodes_infos: list[dict[str, Any]] = []
        for tid_raw in raw_targets:
            if not isinstance(tid_raw, int) or tid_raw not in nodes_by_id:
                continue
            nd = nodes_by_id[tid_raw]
            eff_str = str(nd.get("effect") or "").strip()
            eff_rec = _resolve_effect_entry(eff_str, effects_lib) if eff_str else None
            if eff_rec:
                _register_effect(eff_rec, f"tree:{tid_raw}")
            tree_nodes_infos.append(
                {
                    "id": tid_raw,
                    "kind": str(nd.get("kind") or "small"),
                    "name": str(nd.get("name") or f"Node {tid_raw}"),
                    "area": str(nd.get("area") or ""),
                    "mods": list(nd.get("mods") or []),
                    "effect": eff_rec,
                    "closes": str(nd.get("closes") or "").strip(),
                }
            )

        # --- Unlocked Combat Arts (now that all only_tag & art_tag_grant effects are registered!) ---
        unlocked_arts_infos: list[dict[str, Any]] = []
        seen_art_ids: set[str] = set()

        def _append_art(
            aid: str,
            source_label: str,
            fallback_obj: dict[str, Any] | None = None,
            is_common_rolled: bool = False,
        ) -> None:
            if aid in seen_art_ids:
                return
            seen_art_ids.add(aid)
            ao = arts_lib.get(aid)
            if ao is None:
                ao = fallback_obj or {"id": aid, "name": aid}
            raw_tags = [str(t) for t in (ao.get("tags") or [])]
            lower_tags = [t.lower() for t in raw_tags]
            el = str(ao.get("element") or "").strip().lower()

            # Check only_tag stripping (exact match to assign_build_levels.py / build_file_compiler.gd)
            stripped_reasons: list[str] = []
            for otr in only_tag_rules:
                if otr["only_tag"] not in lower_tags:
                    stripped_reasons.append(f"only_tag='{otr['only_tag']}' ({otr['effect']})")

            # Check art_tag_grant additions
            granted_tags: list[str] = []
            for rule in art_tag_grants:
                if_tag = str(rule.get("if_tag") or "").lower()
                if if_tag and (el == if_tag or if_tag in lower_tags):
                    for nt in rule.get("add_tags") or []:
                        nts = str(nt)
                        if nts.lower() not in lower_tags and nts not in granted_tags:
                            granted_tags.append(nts)
                    ae = str(rule.get("also_element") or "").strip()
                    if ae and ae.lower() != el and ae not in granted_tags:
                        granted_tags.append(f"also_el:{ae}")

            mech_dict, mech_line = _summarize_art_mechanics(ao)
            art_rule = str(ao.get("rule") or (fallback_obj.get("rule") if fallback_obj else "") or "").strip()
            if not art_rule:
                unresolved_rules.append({"cast_id": cid, "kind": "art", "id": aid, "source": source_label})
            unlocked_arts_infos.append(
                {
                    "id": aid,
                    "name": str(ao.get("name") or aid),
                    "source": source_label,
                    "is_common_rolled": is_common_rolled,
                    "kind": str(ao.get("kind") or ""),
                    "element": str(ao.get("element") or ""),
                    "tags": raw_tags,
                    "granted_tags": granted_tags,
                    "cooldown": ao.get("cooldown"),
                    "cost_share": ao.get("cost_share"),
                    "c_art": ao.get("c_art"),
                    "c_heal": ao.get("c_heal"),
                    "rule": art_rule,
                    "mechanics": mech_dict,
                    "mechanics_summary": mech_line,
                    "stripped_by_only_tag": bool(stripped_reasons),
                    "stripped_reasons": stripped_reasons,
                }
            )

        for tinfo in ([main_tech_info] if main_tech_info else []) + aux_tech_infos:
            for aid in tinfo["unlocked_arts"]:
                _append_art(aid, f"tech:{tinfo['id']}")
        for aid, src, fb in item_art_sources:
            _append_art(aid, src, fb)
        for aid, src in rolled_common_arts:
            if aid in arts_lib:
                _append_art(aid, src, is_common_rolled=True)

        # Sanity verification against assign_build_levels.py stripped count
        authored_stripped = sum(
            1 for a in unlocked_arts_infos if not a["is_common_rolled"] and a["stripped_by_only_tag"]
        )
        if authored_stripped != m["only_tag_stripped_count"]:
            raise AssertionError(
                f"{cid}: stripped_by_only_tag mismatch ({authored_stripped} vs pass2 {m['only_tag_stripped_count']})"
            )

        # --- The Way (Dao) ---
        canonical_dao = str(cb.get("canonical_dao") or "").strip()
        dao_facet = str(cb.get("dao_facet") or "").strip()
        wu_raw = cb.get("ways_unlocked") or []
        if isinstance(wu_raw, str):
            wu_raw = [wu_raw]
        ways_unlocked = [str(w) for w in wu_raw if isinstance(w, str) and w]
        scripted_dao = cb.get("scripted_dao") if isinstance(cb.get("scripted_dao"), dict) else None

        referenced_way_ids: list[str] = []
        for wid in [canonical_dao] + ways_unlocked + (
            [str(scripted_dao.get("way_id") or scripted_dao.get("way") or "").strip()] if scripted_dao else []
        ):
            if wid and wid in ways_by_id and wid not in referenced_way_ids:
                referenced_way_ids.append(wid)

        way_details: dict[str, dict[str, Any]] = {}
        for wid in referenced_way_ids:
            w = ways_by_id[wid]
            way_details[wid] = {
                "id": wid,
                "name": str(w.get("name") or wid),
                "title": str(w.get("title") or ""),
                "gloss": str(w.get("gloss") or ""),
                "summary": str(w.get("summary") or ""),
                "theme_stats": list(w.get("theme_stats") or []),
            }

        # --- Pass 2 Engine Diagnostics ---
        next_level_gaps = [
            {
                "id": g["id"],
                "axis": g["axis"],
                "label_en": g["label_en"],
                "detail": g["detail"],
            }
            for g in m["next_level_gaps"]
        ]

        diagnostics = {
            "elo": m["elo"],
            "global_rank": m["global_rank"],
            "realm_elo_pct": m["realm_elo_pct"],
            "elo_vs_median": m["elo_vs_median"],
            "combat_proven": m["combat_proven"],
            "combat_strong": m["combat_strong"],
            "unlocked_arts_count": m["unlocked_arts_count"],
            "mechanic_arts_count": m["mechanic_arts_count"],
            "combat_roles": m["combat_roles"],
            "distinct_mechanics": m["distinct_mechanics"],
            "enabler_layers": m["enabler_layers"],
            "focal_tag": m["focal_tag"],
            "focal_layers": m["focal_layers"],
            "synergy_coherence": m["synergy_coherence"],
            "scoped_mods_matched": m["scoped_mods_matched"],
            "scoped_mods_dead": m["scoped_mods_dead"],
            "dead_mod_details": m["dead_mod_details"],
            "only_tag_stripped_count": m["only_tag_stripped_count"],
            "only_tag_rules": only_tag_rules,
            "mimic_rating": m["mimic_rating"],
            "synergy_summary": m["synergy_summary"],
            "synergy_summary_vi": m["synergy_summary_vi"],
            "build_next_level_gaps": next_level_gaps,
        }

        packet: dict[str, Any] = {
            "pilot_index": idx,
            "pilot_group": group,
            "character": {
                "id": cid,
                "name": str(p.get("name") or cid),
                "name_han": str(p.get("name_han") or ""),
                "gloss": str(p.get("gloss") or ""),
                "realm": str(p.get("realm") or ""),
                "realm_label": REALM_LABELS.get(str(p.get("realm") or ""), str(p.get("realm") or "")),
                "stage": int(cb.get("stage", p.get("stage", 0)) or 0),
                "age": age,
                "sex": str(p.get("sex") or ""),
                "tier": str(p.get("tier") or ""),
                "heroine": bool(m["is_heroine"]),
                "sect": sect_info,
                "rank": str(p.get("rank") or ""),
                "role": str(p.get("role") or ""),
                "wants": str(p.get("wants") or ""),
                "secret": str(p.get("secret") or ""),
                "traits": _resolve_traits(p.get("traits") or {}, trait_index),
                "owned_beasts": owned_beasts_info,
                "content_level": int(m["content_level"]),
                "build_level": int(m["build_level"]),
                "build_note": str(cb.get("note") or "").strip(),
            },
            "foundation": {
                "archetype": str(cb.get("archetype") or ""),
                "root": {
                    "elements": dict((cb.get("root") or {}).get("elements") or {}),
                    "variants": dict((cb.get("root") or {}).get("variants") or {}),
                },
                "thien_phu": dict(cb.get("thien_phu") or {}),
                "skills": dict(cb.get("skills") or {}),
            },
            "techniques": {
                "main": main_tech_info,
                "aux": aux_tech_infos,
                "unlocked_arts": unlocked_arts_infos,
                "wards": wards_infos,
                "reserve_arts": reserve_arts_infos,
            },
            "gear": {
                "items": gear_infos,
                "artifact_sets": artifact_sets_infos,
            },
            "dao_tree": {
                "start": tree_start,
                "targets": tree_nodes_infos,
                "canonical_dao": canonical_dao,
                "dao_facet": dao_facet,
                "ways_unlocked": ways_unlocked,
                "scripted_dao": scripted_dao,
                "way_details": way_details,
            },
            "diagnostics": diagnostics,
        }
        packets.append(packet)

    return packets, unresolved_rules


CALIBRATION_ANCHOR_SPECS: tuple[tuple[str, str], ...] = (
    ("mac_quy_khu", "Apex Lv 9 benchmark (strong cohesive multi-layer engine, 100% coherence, top Elo)"),
    ("doan_thanh_lang", "Mastercraft Lv 8 benchmark (high-coherence proven mastercraft build)"),
    ("to_cam_loan", "Flagship Heroine benchmark (mid-realm BL7 heroine with high narrative depth)"),
    ("to_duong_chi", "Flagged Trap benchmark — only_tag cannibalization (8 arts stripped by Ten Thousand Swords)"),
    ("lang_hong_tieu", "Flagged Trap benchmark — severe dead-mod anti-synergy (30.8% coherence)"),
)


def build_ground_truth_packets(
    repo_root: Path,
    pilot_count: int = 50,
) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    """Build v1 manifest + structured ground-truth packet list for the pilot roster."""
    metrics = abl.compute_cast_build_metrics(repo_root)
    roster = select_pilot_roster(metrics, count=pilot_count)
    packets, _ = _compile_roster_packets(repo_root, metrics, roster)

    half = (pilot_count + 1) // 2
    for pk in packets:
        pk["batch"] = "batch_01" if pk["pilot_index"] <= half else "batch_02"

    # Build calibration anchors from concrete pilot builds spanning every tier
    packets_by_id = {pk["character"]["id"]: pk for pk in packets}
    calibration_anchors: list[dict[str, Any]] = []
    for aid, role_note in CALIBRATION_ANCHOR_SPECS:
        pk = packets_by_id.get(aid)
        if not pk:
            continue
        d = pk["diagnostics"]
        c = pk["character"]
        calibration_anchors.append(
            {
                "id": aid,
                "name": c["name"],
                "pilot_group": pk["pilot_group"],
                "batch": pk["batch"],
                "realm": c["realm"],
                "build_level": c["build_level"],
                "elo": d["elo"],
                "realm_elo_pct": d["realm_elo_pct"],
                "synergy_coherence": d["synergy_coherence"],
                "only_tag_stripped_count": d["only_tag_stripped_count"],
                "mimic_rating": d["mimic_rating"],
                "anchor_note": role_note,
            }
        )

    batch_01_ids = [pk["character"]["id"] for pk in packets if pk["batch"] == "batch_01"]
    batch_02_ids = [pk["character"]["id"] for pk in packets if pk["batch"] == "batch_02"]
    group_counts = dict(Counter(pk["pilot_group"] for pk in packets))

    manifest: dict[str, Any] = {
        "schema_version": 1,
        "pilot_count": len(packets),
        "group_counts": group_counts,
        "advisors": [
            {
                "id": adv,
                "staging_batch_01": f"design/builds/cast-reviews/staging/{adv}_b01.json",
                "staging_batch_02": f"design/builds/cast-reviews/staging/{adv}_b02.json",
            }
            for adv in ADVISOR_IDS
        ],
        "batches": {
            "batch_01": {
                "file": "design/builds/cast-reviews/packets/batch_01.md",
                "count": len(batch_01_ids),
                "ids": batch_01_ids,
            },
            "batch_02": {
                "file": "design/builds/cast-reviews/packets/batch_02.md",
                "count": len(batch_02_ids),
                "ids": batch_02_ids,
            },
        },
        "calibration_anchors": calibration_anchors,
        "builds": [
            {
                "pilot_index": pk["pilot_index"],
                "id": pk["character"]["id"],
                "name": pk["character"]["name"],
                "name_han": pk["character"]["name_han"],
                "pilot_group": pk["pilot_group"],
                "batch": pk["batch"],
                "realm": pk["character"]["realm"],
                "tier": pk["character"]["tier"],
                "heroine": pk["character"]["heroine"],
                "build_level": pk["character"]["build_level"],
                "content_level": pk["character"]["content_level"],
                "elo": pk["diagnostics"]["elo"],
                "realm_elo_pct": pk["diagnostics"]["realm_elo_pct"],
                "synergy_coherence": pk["diagnostics"]["synergy_coherence"],
                "only_tag_stripped_count": pk["diagnostics"]["only_tag_stripped_count"],
                "mimic_rating": pk["diagnostics"]["mimic_rating"],
            }
            for pk in packets
        ],
    }
    return manifest, packets


def build_v2_wave_packets(
    repo_root: Path,
    scope: str = "handcrafted",
    wave_size: int = 15,
) -> tuple[dict[str, Any], list[dict[str, Any]], dict[str, list[dict[str, Any]]]]:
    """Build v2 manifest, structured packet list, and wave-grouped packets."""
    if wave_size < 1:
        raise ValueError(f"--wave-size must be >= 1, got {wave_size}")

    metrics = abl.compute_cast_build_metrics(repo_root)
    roster = select_v2_roster(metrics, scope=scope)
    packets, unresolved_rules = _compile_roster_packets(repo_root, metrics, roster)

    waves_meta: list[dict[str, Any]] = []
    waves_packets: dict[str, list[dict[str, Any]]] = {}

    for w_idx_0 in range(0, len(packets), wave_size):
        w_num = (w_idx_0 // wave_size) + 1
        wave_id = f"w{w_num:02d}"
        chunk = packets[w_idx_0 : w_idx_0 + wave_size]
        for w_pos, pk in enumerate(chunk, start=1):
            pk["index"] = pk["pilot_index"]
            pk["tier_group"] = pk["pilot_group"]
            pk["wave"] = wave_id
            pk["wave_pos"] = w_pos
        waves_packets[wave_id] = chunk
        waves_meta.append(
            {
                "id": wave_id,
                "index": w_num,
                "start_index": chunk[0]["index"],
                "end_index": chunk[-1]["index"],
                "count": len(chunk),
                "ids": [pk["character"]["id"] for pk in chunk],
                "packet_md": f"design/builds/cast-reviews/v2/packets/{wave_id}.md",
                "staging_files": {
                    adv: f"design/builds/cast-reviews/v2/staging/{adv}_{wave_id}.json" for adv in ADVISOR_IDS
                },
                "synthesis_file": f"design/builds/cast-reviews/v2/staging/synthesis_{wave_id}.json",
                "group_counts": dict(Counter(pk["tier_group"] for pk in chunk)),
                "build_level_counts": dict(sorted(Counter(pk["character"]["build_level"] for pk in chunk).items())),
            }
        )

    packets_by_id = {pk["character"]["id"]: pk for pk in packets}
    calibration_anchors: list[dict[str, Any]] = []
    for aid, role_note in CALIBRATION_ANCHOR_SPECS:
        pk = packets_by_id.get(aid)
        if not pk:
            continue
        d = pk["diagnostics"]
        c = pk["character"]
        calibration_anchors.append(
            {
                "id": aid,
                "name": c["name"],
                "tier_group": pk["tier_group"],
                "wave": pk["wave"],
                "realm": c["realm"],
                "build_level": c["build_level"],
                "elo": d["elo"],
                "realm_elo_pct": d["realm_elo_pct"],
                "synergy_coherence": d["synergy_coherence"],
                "only_tag_stripped_count": d["only_tag_stripped_count"],
                "mimic_rating": d["mimic_rating"],
                "anchor_note": role_note,
            }
        )

    group_counts = dict(Counter(pk["tier_group"] for pk in packets))
    bl_counts = {str(k): v for k, v in sorted(Counter(pk["character"]["build_level"] for pk in packets).items(), reverse=True)}

    manifest: dict[str, Any] = {
        "schema_version": 2,
        "scope": scope,
        "total_builds": len(packets),
        "wave_size": wave_size,
        "total_waves": len(waves_meta),
        "unresolved_rules_count": len(unresolved_rules),
        "unresolved_rules": unresolved_rules[:50],
        "group_counts": group_counts,
        "build_level_counts": bl_counts,
        "advisors": [
            {
                "id": adv,
                "staging_template": f"design/builds/cast-reviews/v2/staging/{adv}_{{wave}}.json",
            }
            for adv in ADVISOR_IDS
        ],
        "synthesis_template": "design/builds/cast-reviews/v2/staging/synthesis_{wave}.json",
        "calibration_anchors": calibration_anchors,
        "waves": waves_meta,
        "builds": [
            {
                "index": pk["index"],
                "wave": pk["wave"],
                "wave_pos": pk["wave_pos"],
                "id": pk["character"]["id"],
                "name": pk["character"]["name"],
                "name_han": pk["character"]["name_han"],
                "tier_group": pk["tier_group"],
                "realm": pk["character"]["realm"],
                "tier": pk["character"]["tier"],
                "heroine": pk["character"]["heroine"],
                "build_level": pk["character"]["build_level"],
                "content_level": pk["character"]["content_level"],
                "elo": pk["diagnostics"]["elo"],
                "realm_elo_pct": pk["diagnostics"]["realm_elo_pct"],
                "synergy_coherence": pk["diagnostics"]["synergy_coherence"],
                "only_tag_stripped_count": pk["diagnostics"]["only_tag_stripped_count"],
                "mimic_rating": pk["diagnostics"]["mimic_rating"],
            }
            for pk in packets
        ],
    }
    return manifest, packets, waves_packets


def _render_packet_md(pk: dict[str, Any], *, v2: bool = False) -> str:
    c = pk["character"]
    f = pk["foundation"]
    t = pk["techniques"]
    g = pk["gear"]
    dt = pk["dao_tree"]
    d = pk["diagnostics"]

    lines: list[str] = []
    han = f" ({c['name_han']})" if c["name_han"] else ""
    hero_badge = " · HEROINE" if c["heroine"] else ""
    if v2:
        lines.append(
            f"## #{pk['index']:03d} ({pk['wave']} #{pk['wave_pos']:02d}) — "
            f"{c['name']}{han} [`{c['id']}`]"
        )
    else:
        lines.append(
            f"## #{pk['pilot_index']:02d} — {c['name']}{han} [`{c['id']}`] · Group: `{pk['pilot_group']}`"
        )
    lines.append("")

    # 1. Character & Lore Context
    sect = c["sect"]
    sect_s = (
        f"{sect['name']} ({sect['alignment']}/{sect['kind']}; {sect['gloss']})"
        if sect
        else "Unaffiliated / Rogue"
    )
    age_s = f"{c['age']}y" if c["age"] is not None else "?"
    lines.append("### 1. Character & Lore Context")
    if v2:
        lines.append(
            f"- **Identity:** Realm `{c['realm']}` ({c['realm_label']} stage {c['stage']}) · Age {age_s} · "
            f"Sex `{c['sex']}` · Tier `{c['tier']}`{hero_badge}"
        )
    else:
        lines.append(
            f"- **Identity:** Realm `{c['realm']}` ({c['realm_label']} stage {c['stage']}) · Age {age_s} · "
            f"Sex `{c['sex']}` · Tier `{c['tier']}`{hero_badge} · CL `{c['content_level']}` / BL `{c['build_level']}`"
        )
    if c["gloss"]:
        lines.append(f"- **Name Gloss:** {c['gloss']}")
    lines.append(f"- **Sect / Rank / Role:** {sect_s} | Rank: {c['rank'] or '-'} | Role: {c['role'] or '-'}")
    if c["wants"]:
        lines.append(f"- **Wants:** {c['wants']}")
    if c["secret"]:
        lines.append(f"- **Secret:** {c['secret']}")
    if c["build_note"]:
        lines.append(f"- **Authored Build Thesis (`build_note`):** {c['build_note']}")

    # Traits
    if c["traits"]:
        t_chunks: list[str] = []
        for cat, items in c["traits"].items():
            formatted = [
                f"{it['name']}: {it['meaning']}" if it["meaning"] else it["name"] for it in items
            ]
            t_chunks.append(f"`{cat}`: " + "; ".join(formatted))
        lines.append("- **Traits:** " + " | ".join(t_chunks))
    else:
        lines.append("- **Traits:** none")

    # Beasts
    if c["owned_beasts"]:
        b_strs = []
        for b in c["owned_beasts"]:
            bc = b["combat"]
            b_strs.append(
                f"{b['name_hv']} (`{b['id']}`, {b['species']}, {b['realm']} s{b['stage']}, "
                f"strikes={bc.get('strikes')}, power_share={bc.get('power_share')}): {bc.get('note') or '-'}"
            )
        lines.append("- **Owned Spirit Beasts:** " + " ; ".join(b_strs))
    lines.append("")

    # 2. Stats & Foundation
    els = ", ".join(f"{k}:{v}" for k, v in f["root"]["elements"].items()) or "none"
    vars_s = ", ".join(f"{k}:{v}" for k, v in f["root"]["variants"].items()) or "none"
    tp_s = ", ".join(f"{k}:{v}" for k, v in f["thien_phu"].items()) or "none"
    sk_s = ", ".join(f"{k}:{v}" for k, v in f["skills"].items()) or "none"
    lines.append("### 2. Stats & Foundation")
    lines.append(f"- **Archetype:** `{f['archetype']}` · **Root Elements:** {els} · **Variant Roots:** {vars_s}")
    lines.append(f"- **Thiên Phú (6 stats):** {tp_s}")
    lines.append(f"- **Skills:** {sk_s}")
    lines.append("")

    # 3. Techniques & Every Unlocked Combat Art
    lines.append("### 3. Techniques & Unlocked Combat Arts")
    all_techs = ([t["main"]] if t["main"] else []) + t["aux"]
    for te in all_techs:
        role_lbl = "MAIN" if te["slot"] == "main" else te["slot"].upper()
        mods = [_fmt_mod(x) for x in te["bonuses"]] + [_fmt_mod(x) for x in te["passives"]]
        mods_s = "; ".join(mods) if mods else "none"
        lines.append(
            f"- **{role_lbl} `{te['id']}`** — {te['name']} (Tier {te['tier']}, Layer {te['layer']}/{te['max_layers']}) | "
            f"Passives/Bonuses: {mods_s} | Unlocks: `{', '.join(te['unlocked_arts']) or '-'}`"
        )
        for ef in te["effects"]:
            lines.append(f"  - *Tech Effect* **{ef['name']}**: {ef['rule'] or '(no rule text)'}")

    lines.append(f"- **Unlocked Combat Arts ({len(t['unlocked_arts'])} total):**")
    for art in t["unlocked_arts"]:
        strip_tag = f" **[STRIPPED BY {'; '.join(art['stripped_reasons'])}]**" if art["stripped_by_only_tag"] else ""
        roll_tag = " *(base-weapon rolled)*" if art["is_common_rolled"] else ""
        tags_s = ",".join(art["tags"])
        if art["granted_tags"]:
            tags_s += f" (+granted:{','.join(art['granted_tags'])})"
        cd_s = f"{_fmt_num(art['cooldown'])}s" if art["cooldown"] is not None else "-"
        cost_s = f"{_fmt_num(art['cost_share'])}" if art["cost_share"] is not None else "-"
        cart_s = f"{_fmt_num(art['c_art'])}" if art["c_art"] is not None else "-"
        cheal_s = f" c_heal={_fmt_num(art['c_heal'])}" if art.get("c_heal") else ""
        lines.append(
            f"  - `{art['id']}` ({art['name']}, from `{art['source']}`){roll_tag}{strip_tag} — "
            f"`{art['kind']}/{art['element'] or '-'}` tags=[{tags_s}] cd={cd_s} cost={cost_s} c_art={cart_s}{cheal_s} | "
            f"Mechs: {art['mechanics_summary']}"
        )
        if art["rule"]:
            lines.append(f"    - *Rule:* {art['rule']}")

    if t["wards"]:
        lines.append("- **Equipped Wards:**")
        for w in t["wards"]:
            flds = w["fields"]
            f_parts: list[str] = []
            if isinstance(flds, dict) and flds:
                pl = flds.get("payload")
                if isinstance(pl, dict) and pl:
                    f_parts.append("payload=" + ",".join(f"{k}:{_fmt_num(v)}" for k, v in pl.items()))
                if flds.get("shield") is not None:
                    f_parts.append(f"shield={_fmt_num(flds['shield'])}")
                if flds.get("model"):
                    f_parts.append(f"model={flds['model']}")
                if flds.get("drain_base") is not None:
                    f_parts.append(f"drain={_fmt_num(flds['drain_base'])}")
                if flds.get("reserve") is not None:
                    f_parts.append(f"reserve={_fmt_num(flds['reserve'])}")
                if flds.get("cost") is not None:
                    f_parts.append(f"cost={_fmt_num(flds['cost'])}")
                if flds.get("cooldown") is not None:
                    f_parts.append(f"cd={_fmt_num(flds['cooldown'])}s")
                if flds.get("up") is not None:
                    f_parts.append(f"up={_fmt_num(flds['up'])}s")
            f_str = f" ({', '.join(f_parts)})" if f_parts else ""
            lines.append(
                f"  - `{w['id']}` ({w['name']}, from `{w['source_item']}`){f_str}"
                + (f" — *Rule:* {w['rule']}" if w["rule"] else "")
            )
    if t["reserve_arts"]:
        lines.append("- **Equipped Reserve Arts:**")
        for r in t["reserve_arts"]:
            gr_s = "; ".join(_fmt_mod(x) for x in r["grants"]) if r["grants"] else "-"
            lines.append(
                f"  - `{r['id']}` ({r['name']}, from `{r['source_item']}`, reserve={r['reserve']}) "
                f"grants=[{gr_s}] — *Rule:* {r['rule'] or '-'}"
            )
    lines.append("")

    # 4. Gear & Artifact Sets
    lines.append("### 4. Gear & Artifact Sets")
    for it in g["items"]:
        if it["kind"] == "named":
            flags = []
            if it["unique"]:
                flags.append("unique")
            if it["holder"]:
                flags.append(f"holder={it['holder']}({'MATCH' if it['holder_matches'] else 'other'})")
            fl_s = f" [{', '.join(flags)}]" if flags else ""
            mods_s = "; ".join(_fmt_mod(x) for x in it["modifiers"]) or "none"
            lines.append(
                f"- **Named `{it['id']}`** — {it['name']} (G{it['grade']}, base `{it['base']}`, "
                f"el `{it['element'] or '-'}`, fam `{it['family'] or '-'}`){fl_s} | Mods: {mods_s}"
            )
            for ef in it["effects"]:
                ot_s = f" [ONLY_TAG={ef['only_tag']}]" if ef.get("only_tag") else ""
                cl_s = f" | **Closes:** {ef['closes']}" if ef.get("closes") else ""
                lines.append(f"  - *Item Effect* **{ef['name']}**{ot_s}: {ef['rule'] or '(no rule text)'}{cl_s}")
        else:
            extras = []
            if it["common_art"]:
                extras.append(f"common_art={it['common_art']}")
            if it["common_ward"]:
                cw = it["common_ward"]
                if isinstance(cw, dict):
                    cw_name = cw.get("name") or cw.get("id") or ""
                    cw_flds = cw.get("fields") or {}
                    cw_pl = cw_flds.get("payload")
                    pl_s = (
                        " (" + ",".join(f"{k}:{_fmt_num(v)}" for k, v in cw_pl.items()) + ")"
                        if isinstance(cw_pl, dict) and cw_pl
                        else ""
                    )
                    extras.append(f"common_ward={cw_name}{pl_s}")
                else:
                    extras.append(f"common_ward={cw}")
            ex_s = f" | {', '.join(extras)}" if extras else ""
            lines.append(
                f"- **Base `{it['base']}`** ({it['name']}, G{it['grade']}, el `{it['element'] or '-'}`, "
                f"roles={','.join(it['roles'])}){ex_s}"
            )

    if g["artifact_sets"]:
        lines.append("- **Artifact Sets (Active & Partial):**")
        for st in g["artifact_sets"]:
            status = "COMPLETE" if st["is_complete"] else ("ACTIVE" if st["is_active"] else "PARTIAL")
            lines.append(
                f"  - **{st['name']}** (`{st['id']}`, {st['equipped_count']}/{st['total_pieces']} — {status}) | "
                f"Equipped: `{', '.join(st['equipped_pieces'])}`"
                + (f" | Missing: `{', '.join(st['missing_pieces'])}`" if st["missing_pieces"] else "")
            )
            for bn in st["unlocked_bonuses"]:
                bmods = "; ".join(_fmt_mod(x) for x in bn["modifiers"]) or "none"
                beff = bn["effect"]
                eff_txt = f" | Effect **{beff['name']}**: {beff['rule']}" if beff else ""
                lines.append(f"    - *Unlocked ({bn['pieces']}pc):* {bmods}{eff_txt}")
            for bn in st["locked_bonuses"]:
                bmods = "; ".join(_fmt_mod(x) for x in bn["modifiers"]) or "none"
                beff = bn["effect"]
                eff_txt = f" | Effect **{beff['name']}**" if beff else ""
                lines.append(f"    - *Locked ({bn['pieces']}pc):* {bmods}{eff_txt}")
            if st["story"]:
                lines.append(f"    - *Set Story:* {st['story']}")
    else:
        lines.append("- **Artifact Sets:** none")
    lines.append("")

    # 5. Đạo Đồ Tree & The Way
    lines.append("### 5. Đạo Đồ Tree & The Way")
    keystones = [n for n in dt["targets"] if n["kind"] == "keystone"]
    notables = [n for n in dt["targets"] if n["kind"] == "notable"]
    others = [n for n in dt["targets"] if n["kind"] not in ("keystone", "notable")]
    lines.append(
        f"- **Tree Start:** `{dt['start'] or '-'}` · **Targets ({len(dt['targets'])}):** "
        f"{len(keystones)} keystones, {len(notables)} notables"
        + (f", {len(others)} other" if others else "")
    )
    for nd in keystones:
        mods_s = "; ".join(_fmt_mod(x) for x in nd["mods"]) or "none"
        eff = nd["effect"]
        eff_s = f" | Effect **{eff['name']}**: {eff['rule']}" if eff else ""
        closes_s = f" | **CLOSES (Downside):** {nd['closes']}" if nd["closes"] else ""
        lines.append(f"  - **KEYSTONE `{nd['id']}` {nd['name']}**: {mods_s}{eff_s}{closes_s}")
    for nd in notables + others:
        mods_s = "; ".join(_fmt_mod(x) for x in nd["mods"]) or "none"
        eff = nd["effect"]
        eff_s = f" | Effect **{eff['name']}**: {eff['rule']}" if eff else ""
        closes_s = f" | **CLOSES:** {nd['closes']}" if nd["closes"] else ""
        lines.append(f"  - `{nd['kind']} {nd['id']}` **{nd['name']}**: {mods_s}{eff_s}{closes_s}")

    sd_s = (
        f"way=`{dt['scripted_dao'].get('way_id') or dt['scripted_dao'].get('way')}`, "
        f"facet=`{dt['scripted_dao'].get('facet')}`, trigger=`{dt['scripted_dao'].get('trigger')}`"
        if dt["scripted_dao"]
        else "none"
    )
    lines.append(
        f"- **The Way:** canonical=`{dt['canonical_dao'] or '-'}` · facet=`{dt['dao_facet'] or '-'}` · "
        f"unlocked=`{', '.join(dt['ways_unlocked']) or '-'}` · scripted=`{sd_s}`"
    )
    for wid, wd in dt["way_details"].items():
        lines.append(
            f"  - **Way `{wid}` ({wd['name']} — {wd['title']}):** {wd['gloss']}. {wd['summary']} "
            f"(theme_stats: `{', '.join(wd['theme_stats'])}`)"
        )
    lines.append("")

    # 6. Objective Engine & Combat Telemetry (v2 blind) / Pass 2 Engine Diagnostics (v1)
    elo_s = f"{d['elo']:.1f}" if d["elo"] is not None else "-"
    vmed_s = f"{d['elo_vs_median']:.3f}x" if d["elo_vs_median"] is not None else "-"
    if v2:
        lines.append("### 6. Objective Engine & Combat Telemetry")
        lines.append(
            f"- **Combat Performance:** Elo `{elo_s}` (Global Rank `#{d['global_rank'] or '-'}`, "
            f"Realm Pct `{d['realm_elo_pct']*100:.1f}%`, vs Realm Median `{vmed_s}`)"
        )
        lines.append(
            f"- **Compiled Kit Counts:** unlocked_arts=`{len(t['unlocked_arts'])}` · "
            f"wards=`{len(t['wards'])}` · reserve_arts=`{len(t['reserve_arts'])}` · "
            f"only_tag_stripped=`{d['only_tag_stripped_count']}`"
        )
        lines.append(
            f"- **Modifier & Tag Audit:** focal_tag=`{d['focal_tag'] or '-'}` "
            f"(focal_layers=`{d['focal_layers']}`) · "
            f"scoped_mods_matched=`{d['scoped_mods_matched']}` · "
            f"scoped_mods_dead=`{d['scoped_mods_dead']}`"
        )
        if d["dead_mod_details"]:
            lines.append(f"- **Dead Scoped Mods:** `{'; '.join(d['dead_mod_details'])}`")
    else:
        lines.append("### 6. Pass 2 Engine Diagnostics")
        lines.append(
            f"- **Combat Performance:** Elo `{elo_s}` (Global Rank `#{d['global_rank'] or '-'}`, "
            f"Realm Pct `{d['realm_elo_pct']*100:.1f}%`, vs Realm Median `{vmed_s}`) · "
            f"combat_proven=`{d['combat_proven']}` · combat_strong=`{d['combat_strong']}`"
        )
        lines.append(
            f"- **Kit Depth:** unlocked_arts=`{d['unlocked_arts_count']}` · mechanic_arts=`{d['mechanic_arts_count']}` · "
            f"roles=`{', '.join(d['combat_roles']) or '-'}` · distinct_mechanics=`{', '.join(d['distinct_mechanics']) or '-'}`"
        )
        lines.append(
            f"- **Synergy & Coherence:** focal=`{d['focal_tag'] or '-'}` ({d['focal_layers']} layers) · "
            f"enabler_layers=`{d['enabler_layers']}` · coherence=`{d['synergy_coherence']*100:.1f}%` "
            f"(`{d['scoped_mods_matched']}` matched / `{d['scoped_mods_dead']}` dead) · "
            f"only_tag_stripped=`{d['only_tag_stripped_count']}` · mimic_rating=`{d['mimic_rating']}`"
        )
        lines.append(f"- **Synergy Summary:** {d['synergy_summary']}")
        if d["dead_mod_details"]:
            lines.append(f"- **Dead Scoped Mods:** `{'; '.join(d['dead_mod_details'])}`")
        if d["build_next_level_gaps"]:
            gap_s = "; ".join(f"`{g_item['id']}` ({g_item['axis']}): {g_item['label_en']} [{g_item['detail']}]" for g_item in d["build_next_level_gaps"])
            lines.append(f"- **Next Build Level Gaps (blocking BL{c['build_level'] + 1}):** {gap_s}")
        else:
            lines.append("- **Next Build Level Gaps:** none")
    lines.append("")
    lines.append("---")
    lines.append("")
    return "\n".join(lines)


def _render_batch_md(
    batch_name: str,
    batch_packets: list[dict[str, Any]],
    manifest: dict[str, Any],
) -> str:
    idx_start = batch_packets[0]["pilot_index"]
    idx_end = batch_packets[-1]["pilot_index"]
    lines: list[str] = [
        f"# Pilot 50 Ground-Truth Build Review Packets — `{batch_name}` (Builds #{idx_start:02d}–#{idx_end:02d})",
        "",
        "Self-contained ground-truth build dossiers compiled directly from `assets/data/*.json` + Pass 2 engine diagnostics.",
        "Every combat art rule, item/set/tree effect, keystone downside (`closes`), `only_tag` strip flag, and dead scoped mod is verbatim from engine data.",
        "",
        "## Cross-Batch Scoring & Calibration Reference",
        "- **Score Scale:** `1.0` to `10.0` in `0.5` steps. Use the full range honestly — do NOT compress all scores into 7.5–9.0.",
        "- **Verdict Enum:** `masterpiece` (~9.0–10.0) | `strong` (~7.5–8.5) | `solid` (~6.0–7.0) | `flawed` (~4.0–5.5) | `broken` (~1.0–3.5).",
        "- **Cross-Tier Calibration Anchors (shared across `batch_01` and `batch_02`):**",
    ]
    for anc in manifest["calibration_anchors"]:
        elo_s = f"{anc['elo']:.0f}" if anc["elo"] is not None else "-"
        lines.append(
            f"  - `{anc['id']}` ({anc['name']}, `{anc['batch']}`, `{anc['pilot_group']}`, BL{anc['build_level']}, "
            f"Elo {elo_s} / {anc['realm_elo_pct']*100:.0f}% realm, coh {anc['synergy_coherence']*100:.0f}%, "
            f"stripped={anc['only_tag_stripped_count']}, mimic=`{anc['mimic_rating']}`): {anc['anchor_note']}"
        )
    lines.append("")
    lines.append(f"## Index ({len(batch_packets)} Builds in `{batch_name}`)")
    lines.append("| # | ID | Name | Group | Realm | BL | CL | Elo (Realm%) | Coh | Strip | Mimic |")
    lines.append("|---:|---|---|---|---|---:|---:|---|---:|---:|---|")
    for pk in batch_packets:
        c = pk["character"]
        d = pk["diagnostics"]
        elo_s = f"{d['elo']:.0f} ({d['realm_elo_pct']*100:.0f}%)" if d["elo"] is not None else "-"
        lines.append(
            f"| {pk['pilot_index']:02d} | `{c['id']}` | {c['name']} | `{pk['pilot_group']}` | "
            f"`{c['realm']}` | {c['build_level']} | {c['content_level']} | {elo_s} | "
            f"{d['synergy_coherence']*100:.0f}% | {d['only_tag_stripped_count']} | `{d['mimic_rating']}` |"
        )
    lines.append("")
    lines.append("---")
    lines.append("")

    for pk in batch_packets:
        lines.append(_render_packet_md(pk))

    return "\n".join(lines).rstrip() + "\n"


def _render_wave_md(
    wave_id: str,
    wave_packets: list[dict[str, Any]],
    manifest: dict[str, Any],
) -> str:
    idx_start = wave_packets[0]["index"]
    idx_end = wave_packets[-1]["index"]
    lines: list[str] = [
        f"# v2 Deep Expressive Build Review Packet — `{wave_id}` (Builds #{idx_start:03d}–#{idx_end:03d} / {manifest['total_builds']})",
        "",
        f"Scope: `{manifest['scope']}` · Wave `{wave_id}` of `{manifest['total_waves']}` (`{len(wave_packets)}` builds).",
        "Self-contained ground-truth build dossiers compiled directly from `assets/data/*.json` + objective engine & combat telemetry.",
        "Every combat art rule, ward, reserve art, item/set/tree effect, keystone downside (`closes`), `only_tag` strip flag, and dead scoped mod is verbatim from engine data.",
        "",
        "## v2 Expressive Review Contract — Unanchored First-Principles Review",
        "- **Unanchored First-Principles Review Note:** Judge EVERY build completely fresh from first principles through your own playtester/designer instincts—do NOT follow any prior rubric or score system. If a build is good, explicitly unpack WHY it is good (the exact combos, synergies, flavor, and player-feel moments that make it shine). Also freely pitch new arts, wards, reserve arts, items, sets, effects, Keystones, or game systems that would make each build even more exciting!",
        "- **Score Scale:** `1.0` to `10.0` in `0.5` steps. Use the full range honestly — do NOT compress all scores into 7.5–9.0.",
        "- **Strict Verdict Bands:** `masterpiece` (`8.5–10.0`) | `strong` (`7.0–9.0`) | `solid` (`5.5–7.5`) | `flawed` (`3.5–6.0`) | `broken` (`1.0–4.5`).",
        "- **Free-Expression Depth:** Write real multi-paragraph expert prose in `deep_dive` (`>= 90` words target, `>= 80` enforced, no upper cap) and concrete advice in `how_to_improve` (`>= 40` words target, `>= 30` enforced).",
        "- **Creative Wishlist (`wishlist_additions`):** Pitch `0–4` concrete named ideas per category (`new_arts_or_wards`, `new_items_or_sets`, `new_effects_or_systems`), with **at least 2 of 3 categories non-empty** on every build.",
        "- **Highlights:** One crisp `best_thing` sentence and one crisp `biggest_gap` sentence.",
    ]
    lines.append("")
    lines.append(f"## Wave Index ({len(wave_packets)} Builds in `{wave_id}`)")
    lines.append("| # | Pos | ID | Name | Realm | Sect | Elo (Realm%) | Arts | Strip |")
    lines.append("|---:|---:|---|---|---|---|---|---:|---:|")
    for pk in wave_packets:
        c = pk["character"]
        t = pk["techniques"]
        d = pk["diagnostics"]
        sect_name = c["sect"]["name"] if c["sect"] else "Unaffiliated"
        elo_s = f"{d['elo']:.0f} ({d['realm_elo_pct']*100:.0f}%)" if d["elo"] is not None else "-"
        arts_n = len(t["unlocked_arts"])
        lines.append(
            f"| {pk['index']:03d} | {pk['wave_pos']:02d} | `{c['id']}` | {c['name']} | "
            f"`{c['realm']}` | {sect_name} | {elo_s} | {arts_n} | {d['only_tag_stripped_count']} |"
        )
    lines.append("")
    lines.append("---")
    lines.append("")

    for pk in wave_packets:
        lines.append(_render_packet_md(pk, v2=True))

    return "\n".join(lines).rstrip() + "\n"


def export_packets(repo_root: Path, out_dir: Path, pilot_count: int = 50) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest, packets = build_ground_truth_packets(repo_root, pilot_count=pilot_count)

    manifest_path = out_dir / "pilot50_manifest.json"
    data_path = out_dir / "pilot50_data.json"
    b1_path = out_dir / "batch_01.md"
    b2_path = out_dir / "batch_02.md"

    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    data_payload = {
        "schema_version": 1,
        "pilot_count": len(packets),
        "packets": packets,
    }
    data_path.write_text(json.dumps(data_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")

    b1_packets = [pk for pk in packets if pk["batch"] == "batch_01"]
    b2_packets = [pk for pk in packets if pk["batch"] == "batch_02"]
    b1_path.write_text(_render_batch_md("batch_01", b1_packets, manifest), encoding="utf-8", newline="\n")
    b2_path.write_text(_render_batch_md("batch_02", b2_packets, manifest), encoding="utf-8", newline="\n")

    return {
        "manifest": manifest,
        "files": {
            "manifest": str(manifest_path),
            "data": str(data_path),
            "batch_01": str(b1_path),
            "batch_02": str(b2_path),
        },
        "sizes": {
            "manifest": manifest_path.stat().st_size,
            "data": data_path.stat().st_size,
            "batch_01": b1_path.stat().st_size,
            "batch_02": b2_path.stat().st_size,
        },
    }


def export_v2_packets(
    repo_root: Path,
    out_dir: Path,
    scope: str = "handcrafted",
    wave_size: int = 15,
) -> dict[str, Any]:
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest, packets, waves_packets = build_v2_wave_packets(
        repo_root, scope=scope, wave_size=wave_size
    )

    manifest_path = out_dir / "manifest.json"
    data_path = out_dir / "all_packets_data.json"

    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    data_payload = {
        "schema_version": 2,
        "scope": scope,
        "total_builds": len(packets),
        "wave_size": wave_size,
        "total_waves": manifest["total_waves"],
        "packets": packets,
    }
    data_path.write_text(
        json.dumps(data_payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
        newline="\n",
    )

    wave_files: dict[str, str] = {}
    wave_sizes: dict[str, int] = {}
    for w_meta in manifest["waves"]:
        wid = w_meta["id"]
        w_path = out_dir / f"{wid}.md"
        w_path.write_text(
            _render_wave_md(wid, waves_packets[wid], manifest),
            encoding="utf-8",
            newline="\n",
        )
        wave_files[wid] = str(w_path)
        wave_sizes[wid] = w_path.stat().st_size

    return {
        "manifest": manifest,
        "files": {
            "manifest": str(manifest_path),
            "data": str(data_path),
            "waves": wave_files,
        },
        "sizes": {
            "manifest": manifest_path.stat().st_size,
            "data": data_path.stat().st_size,
            "waves": wave_sizes,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Export ground-truth Build Review Packets (v1 Pilot 50 or v2 multi-wave)."
    )
    parser.add_argument(
        "--v2",
        action="store_true",
        help="Export v2 multi-wave Deep Expressive Build Review packets.",
    )
    parser.add_argument(
        "--scope",
        type=str,
        choices=("handcrafted", "all-living"),
        default="handcrafted",
        help="Roster scope for --v2 mode: handcrafted (living BL >= 4) or all-living (default: handcrafted).",
    )
    parser.add_argument(
        "--wave-size",
        type=int,
        default=15,
        help="Number of builds per wave packet in --v2 mode (default: 15).",
    )
    parser.add_argument(
        "--pilot",
        type=int,
        default=50,
        help="Exact number of pilot builds to export in v1 mode (default: 50).",
    )
    parser.add_argument(
        "--out-dir",
        type=Path,
        default=None,
        help=f"Output directory (default: {DEFAULT_OUT_DIR} for v1, {DEFAULT_V2_OUT_DIR} for --v2).",
    )
    args = parser.parse_args(argv)

    if args.v2:
        out_dir = args.out_dir if args.out_dir is not None else DEFAULT_V2_OUT_DIR
        res = export_v2_packets(REPO_ROOT, out_dir, scope=args.scope, wave_size=args.wave_size)
        manifest = res["manifest"]
        w_sizes = list(res["sizes"]["waves"].values())
        min_kb = min(w_sizes) / 1024.0 if w_sizes else 0.0
        max_kb = max(w_sizes) / 1024.0 if w_sizes else 0.0
        avg_kb = (sum(w_sizes) / len(w_sizes)) / 1024.0 if w_sizes else 0.0
        print(
            f"Exported v2 ({manifest['scope']}) {manifest['total_builds']} ground-truth build packets "
            f"across {manifest['total_waves']} waves (wave_size={manifest['wave_size']}) to {out_dir}"
        )
        print(f"Unresolved rules: {manifest['unresolved_rules_count']}")
        print(f"Group counts: {manifest['group_counts']}")
        print(f"Build level counts: {manifest['build_level_counts']}")
        print(
            f"  manifest   : {res['sizes']['manifest']:9d} bytes -> {res['files']['manifest']}"
        )
        print(
            f"  data       : {res['sizes']['data']:9d} bytes -> {res['files']['data']}"
        )
        print(
            f"  wave MDs   : {len(w_sizes)} files ({manifest['waves'][0]['id']}..{manifest['waves'][-1]['id']}) "
            f"| min={min_kb:.1f} KB, avg={avg_kb:.1f} KB, max={max_kb:.1f} KB"
        )
        return 0

    out_dir = args.out_dir if args.out_dir is not None else DEFAULT_OUT_DIR
    res = export_packets(REPO_ROOT, out_dir, pilot_count=args.pilot)
    manifest = res["manifest"]
    print(f"Exported {manifest['pilot_count']} ground-truth build packets to {out_dir}")
    print(f"Group counts: {manifest['group_counts']}")
    print(
        f"Batches: batch_01={manifest['batches']['batch_01']['count']} builds, "
        f"batch_02={manifest['batches']['batch_02']['count']} builds"
    )
    for k, sz in res["sizes"].items():
        print(f"  {k:10s}: {sz:8d} bytes -> {res['files'][k]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
