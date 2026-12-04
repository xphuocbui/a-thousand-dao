#!/usr/bin/env python3
"""Validate a single Dao wave module (plus optional paired l10n module) without writing output files.

Checks:
  a) Runs export_dao._run_only_module logic (baseline + wave Ways with patterns/p_*.py + lint_dao.lint_catalog).
  b) Verifies every Effect referenced by mod.WAYS exists in mod.EFFECTS or assets/data/combat_effects.json,
     and mod.EFFECTS does not collide with combat_effects.json keys from other sources or other waves.
  c) Validates every Effect in mod.EFFECTS against Combat Engine rules (assets/data/combat_engine.json
     and src/gameplay/combat/fight/effect_compiler.gd vocabulary), including not_run entries.
  d) Verifies L10N_VI_DAO / L10N_EN_DAO cover all mod.WAYS and L10N_VI_EFFECTS / L10N_EN_EFFECTS
     (on mod or paired l10n_<wave>.py) cover all mod.EFFECTS, and runs lint_glossary C1-C10 checks.

Usage:
  python -I tools/design/dao/validate_wave_module.py --module wave3
  python -I tools/design/dao/validate_wave_module.py --module tools/design/dao/waves/wave3.py
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import unicodedata
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
L10N_TOOLS_DIR = os.path.join(ROOT, "tools", "l10n")

for _p in (HERE, L10N_TOOLS_DIR):
    if _p not in sys.path:
        sys.path.insert(0, _p)

import export_dao  # noqa: E402
import lint_glossary  # noqa: E402
import merge_waves  # noqa: E402
import sync_glossary  # noqa: E402

COMBAT_ENGINE_PATH = os.path.join(ROOT, "assets", "data", "combat_engine.json")
COMBAT_EFFECTS_PATH = os.path.join(ROOT, "assets", "data", "combat_effects.json")
GLOSSARY_PATH = os.path.join(ROOT, "assets", "data", "glossary.json")

RECORD_FIELDS: frozenset[str] = frozenset({
    "id", "on", "filter", "if", "scale", "limit", "chance", "held", "do", "name", "text", "source", "fixed",
})
FILTER_KEYS: frozenset[str] = frozenset({
    "for", "dtype", "element", "tags", "kind", "stack", "status", "art_id", "not_tags", "is_crit", "source", "group",
})
_RECORD_FILTER_KEYS: frozenset[str] = frozenset({
    "art_id", "dtype", "element", "group", "is_crit", "kind", "not_art_id", "not_tags", "source", "status", "tags",
})
_EVENT_READS_SET: frozenset[str] = frozenset({
    "amount", "cost", "crit", "failed", "hp_paid_share", "reflected", "rekindled", "share", "stacks", "stance_ward",
})
_OPS_SET: frozenset[str] = frozenset({"<=", ">=", "<", ">", "=="})
_SIDE_READS_SET: frozenset[str] = frozenset({
    "hp_share", "hp_missing_share", "qi_share", "qi_missing_share", "distinct_statuses", "fired",
    "curses", "cleansable", "ward_paid", "body_shield_share", "boss", "tam_ma", "state.any",
    "buff_elements", "evade", "since_hit", "hp_max_lead", "composed", "composed_time",
    "pressing", "foe_pressed", "since_act", "field_up", "broken", "wounded", "ward_share",
    "ward_peak", "ward_of_peak", "divine_sense_lead",
})
_VALID_DTYPES: frozenset[str] = frozenset({
    "phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light",
})
_VALID_ELEMENTS: frozenset[str] = frozenset({
    "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark",
})
_VALID_LAYERS: frozenset[str] = frozenset({"L1", "L2", "L3", "L4", "L5"})
_VALID_PLACE_KINDS: frozenset[str] = frozenset({
    "abode", "any", "beast_lair", "blessed_land", "city", "forest", "gorge", "great_seat",
    "hot_spring", "island", "lake", "lava_vent", "market", "mine", "minor_seat", "peak",
    "ruin", "sect_hall", "spirit_vein", "town", "village", "volcano",
})
_VALID_CHECK_STATS: frozenset[str] = frozenset({
    "can_cot", "dao_tam", "khi_van", "mi_luc", "ngo_tinh", "than_hon",
})
_VALID_CHOICE_TAGS: frozenset[str] = frozenset({
    "aggressive", "ambitious", "bold", "cautious", "cruel", "deceitful", "devout", "diligent",
    "generous", "greedy", "honest", "humble", "just", "loyal", "merciful", "pragmatic",
    "social", "vengeful",
})
WAY_L10N_FIELDS = ("name", "title", "gloss", "summary")
EFFECT_L10N_FIELDS = ("name", "summary")


def _nfc(val: str) -> str:
    return unicodedata.normalize("NFC", val)


def _load_json(path: str) -> dict[str, Any]:
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _resolve_paired_l10n_path(wave_path: str) -> str | None:
    stem = os.path.splitext(os.path.basename(wave_path))[0]
    if stem.startswith("l10n_"):
        return None
    candidates = [
        os.path.join(os.path.dirname(wave_path), f"l10n_{stem}.py"),
        os.path.join(export_dao.WAVES_DIR, f"l10n_{stem}.py"),
    ]
    for cand in candidates:
        if os.path.isfile(cand):
            return os.path.abspath(cand)
    return None


def _collect_l10n_dict(attr_name: str, mod: Any, l10n_mod: Any | None, errors: list[str]) -> dict[str, Any]:
    merged: dict[str, Any] = {}
    for src_label, src_mod in [("wave", mod), ("l10n", l10n_mod)]:
        if src_mod is None:
            continue
        raw = getattr(src_mod, attr_name, None)
        if raw is None:
            continue
        if not isinstance(raw, dict):
            errors.append(f"{src_label}: {attr_name} must be a dict")
            continue
        for k, v in raw.items():
            nk = _nfc(str(k))
            if nk in merged:
                errors.append(f"{src_label}: duplicate {attr_name}[{nk!r}]")
                continue
            merged[nk] = v
    return merged


def _is_valid_float_str(val: str) -> bool:
    try:
        num = float(val)
    except ValueError:
        return False
    return num == num and num not in (float("inf"), float("-inf"))


def _check_dtype_value(dtype_val: Any, where: str, errors: list[str], *, allow_same: bool = False) -> None:
    dt = str(dtype_val)
    if dt in _VALID_DTYPES or (allow_same and dt == "same"):
        return
    errors.append(f"{where}: invalid dtype {dtype_val!r}")


def _check_readable(
    read_key: str,
    where: str,
    status_ids: set[str],
    local_counters: set[str],
    module_counters: set[str],
    local_states: set[str],
    errors: list[str],
) -> None:
    if not read_key:
        errors.append(f"{where}: empty readable key")
        return
    if read_key == "time" or read_key.startswith("tag."):
        return
    if read_key.startswith("event."):
        ev_key = read_key[len("event."):]
        if ev_key not in _EVENT_READS_SET:
            errors.append(f"{where}: unknown event readable {read_key!r}")
        return
    if read_key.startswith("cycle."):
        param = read_key[len("cycle."):]
        if not param.isdigit() or int(param) < 1:
            errors.append(f"{where}: read {read_key!r}: cycle.<n> needs a whole n >= 1")
        return
    if "." not in read_key:
        errors.append(f"{where}: unknown readable {read_key!r}")
        return
    side, rest = read_key.split(".", 1)
    if side not in ("own", "foe"):
        errors.append(f"{where}: unknown readable side in {read_key!r}")
        return
    if rest in _SIDE_READS_SET or rest.startswith("tech_layer.") or rest.startswith(("since.", "step.")):
        return
    if rest.startswith("layer."):
        layer_id = rest[len("layer."):]
        if layer_id not in _VALID_LAYERS:
            errors.append(f"{where}: read {read_key!r}: {layer_id!r} is not one of L1..L5")
        return
    if rest.startswith("has_tag."):
        if not rest[len("has_tag."):]:
            errors.append(f"{where}: read {read_key!r}: missing tag")
        return
    if rest.startswith("life."):
        if not rest[len("life."):]:
            errors.append(f"{where}: read {read_key!r}: missing life key")
        return
    if rest.startswith(("buff.", "debuff.")):
        el = rest.split(".", 1)[1]
        if el not in _VALID_ELEMENTS:
            errors.append(f"{where}: read {read_key!r}: {el!r} is not an element")
        return
    if rest.startswith("status."):
        sid = rest[len("status."):]
        if sid != "internal_injury" and sid not in status_ids:
            errors.append(f"{where}: status {sid!r} in readable {read_key!r} is not in combat_engine.STATUS")
        return
    if rest.startswith(("counter.", "counter_hours.", "counter_this_hour.")):
        cid = rest.split(".", 1)[1]
        if side == "own" and cid not in local_counters and cid not in module_counters:
            errors.append(f"{where}: own counter {cid!r} in readable {read_key!r} is not defined in module counters")
        return
    if rest.startswith("state."):
        stid = rest[len("state."):]
        if not stid:
            errors.append(f"{where}: empty state id in readable {read_key!r}")
        elif side == "own" and stid not in local_states:
            errors.append(f"{where}: own state {stid!r} in readable {read_key!r} is not declared in entry 'states'")
        return
    if rest.startswith("lost_last."):
        lp = rest.split(".")
        if len(lp) != 3 or lp[1] not in ("hp", "qi") or not _is_valid_float_str(lp[2]):
            errors.append(f"{where}: read {read_key!r}: expected lost_last.<hp|qi>.<seconds>")
        return
    if rest.startswith("fired_within."):
        parts = rest.split(".")
        if len(parts) < 3 or not _is_valid_float_str(parts[1]) or parts[2] not in ("all", "tag", "group", "art"):
            errors.append(
                f"{where}: read {read_key!r}: expected fired_within.<seconds>.<all|tag|group|art>[.<value>]"
            )
        return
    errors.append(f"{where}: unknown readable {read_key!r}")


def _check_condition(
    cond: Any,
    where: str,
    status_ids: set[str],
    local_counters: set[str],
    module_counters: set[str],
    local_states: set[str],
    errors: list[str],
) -> None:
    if not isinstance(cond, dict):
        errors.append(f"{where}: condition must be a dict (got {type(cond).__name__})")
        return
    if "any" in cond:
        any_list = cond.get("any")
        if not isinstance(any_list, list):
            errors.append(f"{where}: condition 'any' must be a list")
            return
        for sub in any_list:
            _check_condition(sub, where, status_ids, local_counters, module_counters, local_states, errors)
        return
    _check_readable(
        str(cond.get("read", "")),
        where,
        status_ids,
        local_counters,
        module_counters,
        local_states,
        errors,
    )
    op = str(cond.get("op", ">="))
    if op not in _OPS_SET:
        errors.append(f"{where}: unknown condition op {op!r}")
    val = cond.get("value", 0)
    if isinstance(val, bool) or not isinstance(val, (int, float)):
        errors.append(
            f"{where}: condition 'value' must be int or float (not {type(val).__name__}: {val!r})"
        )


def _check_action(
    act: Any,
    where: str,
    actions: set[str],
    events: set[str],
    event_alias: dict[str, str],
    mod_keys: set[str],
    status_ids: set[str],
    local_counters: set[str],
    local_states: set[str],
    errors: list[str],
) -> None:
    if not isinstance(act, dict) or len(act) != 1:
        errors.append(f"{where}: action must be a single-key dict (got {act!r})")
        return
    verb, arg = next(iter(act.items()))
    if verb not in actions:
        errors.append(f"{where}: action {verb!r} is not in combat_engine.ACTIONS (or 'cull')")
        return
    if not isinstance(arg, dict):
        return
    if verb == "mod":
        if "dtype" in arg:
            _check_dtype_value(arg["dtype"], f"{where} (mod)", errors)
        if "cost_red" in arg:
            cr = arg["cost_red"]
            if isinstance(cr, bool) or not isinstance(cr, (int, float)):
                errors.append(f"{where}: mod.cost_red must be numeric (got {cr!r})")
            elif abs(float(cr)) > 1.0:
                errors.append(
                    f"{where}: mod.cost_red {cr!r} must have abs(val) <= 1.0 (share of cost, not points)"
                )
        for mk in arg:
            if mk not in mod_keys and mk not in FILTER_KEYS:
                errors.append(f"{where}: mod key {mk!r} is not in combat_engine.MOD_KEYS or FILTER_KEYS")
    elif verb == "return_damage":
        if "dtype" in arg and arg["dtype"] is not None:
            _check_dtype_value(arg["dtype"], f"{where} (return_damage)", errors)
    elif verb == "status":
        sid = str(arg.get("id", ""))
        if sid != "internal_injury" and sid not in status_ids:
            errors.append(f"{where}: status {sid!r} is not in combat_engine.STATUS")
        if arg.get("dtype") is not None and str(arg.get("dtype")) != "":
            _check_dtype_value(arg["dtype"], f"{where} (status)", errors)
    elif verb == "self_hit":
        _check_dtype_value(arg.get("dtype", "phys"), f"{where} (self_hit)", errors)
    elif verb == "free_hit":
        _check_dtype_value(arg.get("dtype", "phys"), f"{where} (free_hit)", errors, allow_same=True)
    elif verb == "counter":
        ctag = str(arg.get("tag", ""))
        if ctag:
            if ctag != "growing":
                errors.append(f"{where}: counter tag {ctag!r} is not supported")
        elif str(arg.get("side", "own")) != "foe":
            cid = str(arg.get("id", ""))
            if cid not in local_counters:
                errors.append(f"{where}: counter {cid!r} is not defined on this Effect")
    elif verb == "state":
        if "toggle" in arg:
            errors.append(f"{where}: state action uses unsupported 'toggle' (use 'set')")
        set_val = arg.get("set")
        if not isinstance(set_val, str) or not set_val or set_val not in local_states:
            errors.append(
                f"{where}: state 'set' must match a declared states[*]['id'] in {sorted(local_states)!r} (got {set_val!r})"
            )
    elif verb == "emit":
        ev = str(arg.get("event", ""))
        if event_alias.get(ev, ev) not in events:
            errors.append(f"{where}: emit event {ev!r} is not in combat_engine.EVENTS")
    elif verb == "timer":
        if "side" in arg and arg["side"] not in ("own", "foe"):
            errors.append(f"{where}: timer action 'side' must be 'own' or 'foe' (got {arg['side']!r})")
    elif verb == "meter":
        for sub_key in ("success", "failure"):
            for sub in arg.get(sub_key, []) or []:
                _check_action(
                    sub, where, actions, events, event_alias, mod_keys, status_ids,
                    local_counters, local_states, errors,
                )
    elif verb in ("stacks", "consume"):
        el = arg.get("el")
        valid_els = _VALID_ELEMENTS | {"ice"}
        if not isinstance(el, str) or not el or el not in valid_els:
            errors.append(f"{where}: {verb} action must have non-empty 'el' in {sorted(valid_els)!r} (got {el!r})")
        side = arg.get("side")
        if side not in ("own", "foe"):
            errors.append(f"{where}: {verb} action 'side' must be 'own' or 'foe' (got {side!r})")
        if verb == "consume":
            for sub in arg.get("then", []) or []:
                _check_action(
                    sub, where, actions, events, event_alias, mod_keys, status_ids,
                    local_counters, local_states, errors,
                )


def _validate_effects(
    mod_effects: dict[str, Any],
    mod_way_ids: set[str],
    existing_effects: dict[str, Any],
    engine: dict[str, Any],
    errors: list[str],
) -> None:
    events = set(engine.get("EVENTS", []))
    event_alias = dict(engine.get("EVENT_ALIAS", {}))
    actions = set(engine.get("ACTIONS", [])) | {"cull"}
    mod_keys = set(engine.get("MOD_KEYS", []))
    status_ids = set(engine.get("STATUS", {}).keys())

    module_counters: set[str] = set()
    module_states: set[str] = set()
    for entry in mod_effects.values():
        if not isinstance(entry, dict):
            continue
        for c in entry.get("counters") or []:
            if isinstance(c, dict) and isinstance(c.get("id"), str) and c["id"]:
                module_counters.add(c["id"])
        for s in entry.get("states") or []:
            if isinstance(s, dict) and isinstance(s.get("id"), str) and s["id"]:
                module_states.add(s["id"])

    for raw_k, entry in mod_effects.items():
        ek = _nfc(str(raw_k))
        if ek in existing_effects:
            ex = existing_effects[ek]
            ex_hdao = ex.get("host_dao") if isinstance(ex, dict) else None
            if (
                not isinstance(ex, dict)
                or ex.get("source") != "The Way"
                or not isinstance(ex_hdao, list)
                or not ex_hdao
                or not (set(str(w) for w in ex_hdao) <= mod_way_ids)
            ):
                errors.append(f"EFFECTS[{ek!r}]: collides with combat_effects.json entry from another source/wave")

        if not isinstance(entry, dict):
            errors.append(f"EFFECTS[{ek!r}]: entry must be a dict")
            continue

        if entry.get("not_run"):
            host = entry.get("host")
            if not isinstance(host, str) or not host.strip():
                errors.append(f"EFFECTS[{ek!r}]: not_run=True requires non-empty string 'host'")
            continue

        rule = entry.get("rule")
        if not isinstance(rule, str) or not rule.strip():
            errors.append(f"EFFECTS[{ek!r}]: active Effect must have non-empty 'rule'")
        if entry.get("source") != "The Way":
            errors.append(f"EFFECTS[{ek!r}]: active Effect must have source == 'The Way' (got {entry.get('source')!r})")
        hosts = entry.get("hosts")
        if not isinstance(hosts, list) or "dao" not in hosts:
            errors.append(f"EFFECTS[{ek!r}]: active Effect must have 'dao' in 'hosts'")
        hdao = entry.get("host_dao")
        if not isinstance(hdao, list) or not hdao or not all(isinstance(w, str) and w.strip() for w in hdao):
            errors.append(f"EFFECTS[{ek!r}]: active Effect must have non-empty 'host_dao' list")

        local_counters: set[str] = set()
        raw_counters = entry.get("counters")
        if raw_counters is not None:
            if not isinstance(raw_counters, list):
                errors.append(f"EFFECTS[{ek!r}]: 'counters' must be a list")
            else:
                for ci, c in enumerate(raw_counters):
                    if not isinstance(c, dict) or not isinstance(c.get("id"), str) or not c["id"].strip():
                        errors.append(f"EFFECTS[{ek!r}].counters[{ci}]: must be a dict with non-empty 'id'")
                    else:
                        local_counters.add(c["id"])

        local_states: set[str] = set()
        raw_states = entry.get("states")
        if raw_states is not None:
            if not isinstance(raw_states, list):
                errors.append(f"EFFECTS[{ek!r}]: 'states' must be a list")
            else:
                for si, s in enumerate(raw_states):
                    if not isinstance(s, dict) or not isinstance(s.get("id"), str) or not s["id"].strip():
                        errors.append(f"EFFECTS[{ek!r}].states[{si}]: must be a dict with non-empty 'id'")
                    else:
                        sid = s["id"]
                        local_states.add(sid)
                        smods = s.get("mods")
                        if isinstance(smods, dict):
                            for mk in smods:
                                if mk not in mod_keys and mk not in FILTER_KEYS:
                                    errors.append(f"EFFECTS[{ek!r}].states[{si}]: mod key {mk!r} is not in MOD_KEYS or FILTER_KEYS")

        records = entry.get("records")
        if not isinstance(records, list) or not records:
            errors.append(f"EFFECTS[{ek!r}]: active Effect must have non-empty 'records' list")
            continue

        for ri, rec in enumerate(records):
            where = f"EFFECTS[{ek!r}].records[{ri}]"
            if not isinstance(rec, dict):
                errors.append(f"{where}: record must be a dict")
                continue
            rid = rec.get("id")
            if not isinstance(rid, str) or not rid.strip():
                errors.append(f"{where}: record missing non-empty 'id'")
            else:
                where = f"EFFECTS[{ek!r}] ({rid})"

            for field in rec:
                if field not in RECORD_FIELDS:
                    errors.append(f"{where}: unknown record field {field!r}")

            on_raw = str(rec.get("on", ""))
            on_resolved = event_alias.get(on_raw, on_raw)
            if on_resolved not in events:
                errors.append(f"{where}: event {on_raw!r} is not in combat_engine.EVENTS or EVENT_ALIAS")

            if "filter" in rec and rec["filter"] is not None:
                filt = rec["filter"]
                if not isinstance(filt, dict):
                    errors.append(f"{where}: 'filter' must be a dict")
                else:
                    for fk in filt:
                        if fk not in _RECORD_FILTER_KEYS:
                            errors.append(f"{where} (filter): unknown filter key {fk!r}")
                    if "dtype" in filt:
                        _check_dtype_value(filt["dtype"], f"{where} (filter)", errors)
                    if "element" in filt:
                        el = str(filt["element"])
                        if el != "" and el not in _VALID_ELEMENTS:
                            errors.append(f"{where} (filter): invalid element {filt['element']!r}")

            if "if" in rec:
                conds = rec.get("if")
                if not isinstance(conds, list):
                    errors.append(f"{where}: 'if' must be a list")
                else:
                    for cond in conds:
                        _check_condition(
                            cond, where, status_ids, local_counters, module_counters,
                            local_states, errors,
                        )

            if "scale" in rec and rec["scale"] is not None:
                sc = rec["scale"]
                if not isinstance(sc, dict):
                    errors.append(f"{where}: 'scale' must be a dict")
                else:
                    _check_readable(
                        str(sc.get("read", "")), where, status_ids, local_counters, module_counters,
                        local_states, errors,
                    )

            if "do" in rec:
                acts = rec.get("do")
                if not isinstance(acts, list):
                    errors.append(f"{where}: 'do' must be a list")
                else:
                    for act in acts:
                        _check_action(
                            act, where, actions, events, event_alias, mod_keys, status_ids,
                            local_counters, local_states, errors,
                        )


def _validate_l10n(
    mod: Any,
    l10n_mod: Any | None,
    mod_way_ids: set[str],
    mod_effect_keys: set[str],
    errors: list[str],
) -> None:
    glossary = sync_glossary.load_json_nfc(Path(GLOSSARY_PATH)) if os.path.isfile(GLOSSARY_PATH) else {}
    exemptions: dict[str, list[str]] = glossary.get("exemptions", {}) if isinstance(glossary, dict) else {}

    l10n_vi_dao = _collect_l10n_dict("L10N_VI_DAO", mod, l10n_mod, errors)
    l10n_en_dao = _collect_l10n_dict("L10N_EN_DAO", mod, l10n_mod, errors)
    l10n_vi_eff = _collect_l10n_dict("L10N_VI_EFFECTS", mod, l10n_mod, errors)
    l10n_en_eff = _collect_l10n_dict("L10N_EN_EFFECTS", mod, l10n_mod, errors)

    for bucket_name, bucket in (("L10N_VI_DAO", l10n_vi_dao), ("L10N_EN_DAO", l10n_en_dao)):
        for wid in sorted(mod_way_ids):
            rec = bucket.get(wid)
            if not isinstance(rec, dict):
                errors.append(f"{bucket_name}: missing Way id {wid!r}")
                continue
            for fld in WAY_L10N_FIELDS:
                val = rec.get(fld)
                if not isinstance(val, str) or not val.strip():
                    errors.append(f"{bucket_name}[{wid!r}]: missing non-empty '{fld}'")

    for bucket_name, bucket in (("L10N_VI_EFFECTS", l10n_vi_eff), ("L10N_EN_EFFECTS", l10n_en_eff)):
        for ek in sorted(mod_effect_keys):
            rec = bucket.get(ek)
            if not isinstance(rec, dict):
                errors.append(f"{bucket_name}: missing Effect key {ek!r}")
                continue
            for fld in EFFECT_L10N_FIELDS:
                val = rec.get(fld)
                if not isinstance(val, str) or not val.strip():
                    errors.append(f"{bucket_name}[{ek!r}]: missing non-empty '{fld}'")

    for bucket_name, bucket in (
        ("L10N_VI_DAO", l10n_vi_dao),
        ("L10N_EN_DAO", l10n_en_dao),
        ("L10N_VI_EFFECTS", l10n_vi_eff),
        ("L10N_EN_EFFECTS", l10n_en_eff),
    ):
        for rec_id, rec in bucket.items():
            if not isinstance(rec, dict):
                continue
            for fld, val in rec.items():
                if isinstance(val, str):
                    for v in lint_glossary.check_text_rules(
                        val,
                        f"{bucket_name}:{rec_id}.{fld}",
                        exemptions,
                        key=f"{rec_id}.{fld}",
                        check_c6_c8=False,
                    ):
                        errors.append(v.format_line())


def _check_trial_effects(eff_list: Any, where: str, errors: list[str]) -> None:
    if eff_list is None:
        return
    if not isinstance(eff_list, list):
        errors.append(f"{where}: effects must be a list")
        return
    for ei, ef in enumerate(eff_list):
        if not isinstance(ef, dict) or not isinstance(ef.get("type"), str) or not ef["type"].strip():
            errors.append(f"{where}[{ei}]: effect must be a dict with non-empty 'type'")


def _check_no_secret_realm(obj: Any, where: str, errors: list[str]) -> None:
    if isinstance(obj, str):
        if "secret realm" in obj.lower():
            errors.append(f"{where}: l10n_en contains forbidden 'secret realm' (lint_glossary C5)")
    elif isinstance(obj, dict):
        for k, v in obj.items():
            _check_no_secret_realm(v, f"{where}.{k}", errors)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            _check_no_secret_realm(v, f"{where}[{i}]", errors)


def _validate_trials(trials_path: str, mod_way_ids: set[str], errors: list[str]) -> None:
    rel_name = os.path.basename(trials_path)
    try:
        data = _load_json(trials_path)
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"{rel_name}: failed to load JSON ({exc})")
        return
    if not isinstance(data, dict):
        errors.append(f"{rel_name}: root must be a JSON object")
        return

    templates = data.get("templates")
    if not isinstance(templates, list):
        errors.append(f"{rel_name}: 'templates' must be a list")
        templates = []

    for ti, tpl in enumerate(templates):
        if not isinstance(tpl, dict):
            errors.append(f"{rel_name}.templates[{ti}]: template must be a dict")
            continue
        tid = tpl.get("id")
        t_where = f"{rel_name}.templates[{ti}] ({tid!r})"
        if not isinstance(tid, str) or not tid.startswith("ev_dao_trial_"):
            errors.append(f"{t_where}: template id must be 'ev_dao_trial_<wid>'")
        else:
            wid = tid[len("ev_dao_trial_"):]
            if not wid or (mod_way_ids and wid not in mod_way_ids):
                errors.append(f"{t_where}: template id {tid!r} does not match a Way in module ({wid!r})")

        place_kinds = tpl.get("place_kinds")
        if not isinstance(place_kinds, list) or not place_kinds:
            errors.append(f"{t_where}: 'place_kinds' must be a non-empty list")
        else:
            for pk in place_kinds:
                if not isinstance(pk, str) or pk not in _VALID_PLACE_KINDS:
                    errors.append(f"{t_where}: invalid place_kind {pk!r}")

        choices = tpl.get("choices")
        if not isinstance(choices, list) or not choices:
            errors.append(f"{t_where}: 'choices' must be a non-empty list")
            continue
        for ci, ch in enumerate(choices):
            c_where = f"{t_where}.choices[{ci}]"
            if not isinstance(ch, dict):
                errors.append(f"{c_where}: choice must be a dict")
                continue

            check = ch.get("check")
            if isinstance(check, dict) and (check.get("type") == "stat" or "stat" in check):
                stat = check.get("stat")
                if not isinstance(stat, str) or stat not in _VALID_CHECK_STATS:
                    errors.append(f"{c_where}: invalid check.stat {stat!r}")

            tags = ch.get("tags")
            if tags is not None:
                if not isinstance(tags, list):
                    errors.append(f"{c_where}: 'tags' must be a list")
                else:
                    for tag in tags:
                        if not isinstance(tag, str) or tag not in _VALID_CHOICE_TAGS:
                            errors.append(f"{c_where}: invalid choice tag {tag!r}")

            _check_trial_effects(ch.get("always"), f"{c_where}.always", errors)

            succ = ch.get("success")
            if not isinstance(succ, dict):
                errors.append(f"{c_where}: missing 'success' dict")
            else:
                stext = succ.get("text")
                if not isinstance(stext, str) or not stext.strip():
                    errors.append(f"{c_where}: 'success.text' must be a non-empty string")
                _check_trial_effects(succ.get("effects"), f"{c_where}.success.effects", errors)

            fail = ch.get("failure")
            if isinstance(fail, dict):
                _check_trial_effects(fail.get("effects"), f"{c_where}.failure.effects", errors)

    l10n_en = data.get("l10n_en")
    if isinstance(l10n_en, dict):
        _check_no_secret_realm(l10n_en, f"{rel_name}.l10n_en", errors)


def validate_module(module_arg: str, *, skip_trials: bool = False) -> tuple[bool, list[str], str]:
    errors: list[str] = []
    wave_path = export_dao.resolve_wave_module_path(module_arg)
    l10n_path = _resolve_paired_l10n_path(wave_path)

    # (a) Run export_dao._run_only_module (baseline + wave Ways + patterns/p_*.py + lint_dao.lint_catalog)
    try:
        rc = export_dao._run_only_module(module_arg)
        if rc != 0:
            errors.append(f"export_dao._run_only_module({module_arg!r}) failed with exit code {rc}")
    except Exception as exc:  # noqa: BLE001
        errors.append(f"export_dao._run_only_module({module_arg!r}) raised {type(exc).__name__}: {exc}")

    mod = export_dao.load_wave_module(wave_path)
    l10n_mod = merge_waves._load_module(l10n_path, "l10n") if l10n_path else None

    ways = getattr(mod, "WAYS", None) or []
    mod_way_ids = {str(w["id"]) for w in ways if isinstance(w, dict) and w.get("id")}
    raw_effects = getattr(mod, "EFFECTS", None)
    if raw_effects is None:
        mod_effects: dict[str, Any] = {}
    elif not isinstance(raw_effects, dict):
        errors.append(f"{os.path.basename(wave_path)}: EFFECTS must be a dict")
        mod_effects = {}
    else:
        mod_effects = {_nfc(str(k)): v for k, v in raw_effects.items()}

    existing_effects: dict[str, Any] = {}
    if os.path.isfile(COMBAT_EFFECTS_PATH):
        ce_data = _load_json(COMBAT_EFFECTS_PATH)
        existing_effects = {_nfc(str(k)): v for k, v in (ce_data.get("effects") or {}).items()}

    # (b) Every Effect referenced by mod.WAYS exists in mod.EFFECTS or combat_effects.json
    available_effects = set(mod_effects.keys()) | set(existing_effects.keys())
    for wspec in ways:
        if not isinstance(wspec, dict):
            continue
        wid = str(wspec.get("id", "<unknown>"))
        for raw_eff in merge_waves._referenced_effects_in_way(wspec):
            ek = _nfc(raw_eff)
            base_ek = ek.split(" (")[0]
            if ek not in available_effects and base_ek not in available_effects:
                errors.append(
                    f"Way {wid!r} references Effect {ek!r} missing from mod.EFFECTS and combat_effects.json"
                )

    # (c) Validate mod.EFFECTS entries against Combat Engine rules & collisions
    engine = _load_json(COMBAT_ENGINE_PATH)
    _validate_effects(mod_effects, mod_way_ids, existing_effects, engine, errors)

    # (d) L10N coverage + lint_glossary C1-C10
    _validate_l10n(mod, l10n_mod, mod_way_ids, set(mod_effects.keys()), errors)

    # (e) Trial fragment validation (when tools/design/dao/trials/<wave>_trials.json exists)
    stem = os.path.splitext(os.path.basename(wave_path))[0]
    trials_path = os.path.join(HERE, "trials", f"{stem}_trials.json")
    trials_note = ""
    if not skip_trials and os.path.isfile(trials_path):
        _validate_trials(trials_path, mod_way_ids, errors)
        trials_note = f" + {os.path.basename(trials_path)}"

    l10n_note = f" + {os.path.basename(l10n_path)}" if l10n_path else ""
    summary = (
        f"{os.path.basename(wave_path)}{l10n_note}{trials_note}: "
        f"{len(mod_way_ids)} Ways, {len(mod_effects)} Effects, {len(errors)} errors"
    )
    return len(errors) == 0, errors, summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate a single Dao wave module without writing output files.")
    parser.add_argument("--module", required=True, help="Wave module name (e.g. wave3) or path to .py file.")
    parser.add_argument("--skip-trials", action="store_true", help="Skip tools/design/dao/trials/<wave>_trials.json validation.")
    args = parser.parse_args(argv)

    ok, errors, summary = validate_module(args.module, skip_trials=args.skip_trials)
    if not ok:
        for err in errors:
            print(f"VALIDATION ERROR: {err}", file=sys.stderr)
        print(f"VALIDATION FAIL: {summary}", file=sys.stderr)
        return 1
    print(f"VALIDATION PASS: {summary}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
