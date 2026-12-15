#!/usr/bin/env python3
"""Schema, Graph, Token, Glossary & Bilingual Parity Validator for NPC Emergent Arcs.

Validates:
  - assets/data/npc_emergent_arcs.json (schema_version == 1, Formula D/F/G config bounds,
    8 canonical families, complete 4-stage transition graphs, fallback branches, causal ripples)
  - assets/data/l10n/en/npc_emergent_arcs.json & assets/data/l10n/vi/npc_emergent_arcs.json
    (exact 1:1 key parity, every referenced *_key resolved, allowed {token} placeholders,
    zero raw '$' placeholders, zero printf specifiers, actor_died ghost-action guard,
    EN/VI token parity, glossary compliance: 'Secret Domain' not 'Secret Realm').

Also supports `--staged <dir>` mode for validating Story 4.2 staged arc content bundles
or per-family variant packs before merging into assets/data/.

Usage:
  python -I tools/qa/validate_npc_arcs.py
  python -I tools/qa/validate_npc_arcs.py --staged production/staging/arcs/
"""

from __future__ import annotations

import argparse
import json
import math
import pathlib
import re
import sys
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
DOMAIN = "npc_emergent_arcs"

CANONICAL_FAMILIES: tuple[str, ...] = (
    "blood_vendetta",
    "forbidden_bond",
    "relic_scramble",
    "mentor_betrayal",
    "prodigy_rivalry",
    "sect_schism",
    "fallen_sect_revival",
    "hermit_inheritance",
)
CANONICAL_FAMILY_SET = frozenset(CANONICAL_FAMILIES)

VALID_EVENT_TYPES = frozenset({"arc_stage_advance", "arc_duel", "arc_climax"})
VALID_TIE_EFFECTS = frozenset({"", "feud", "rival", "dao_lu", "ket_nghia", "friend", "enmity", "break_tie"})
REQUIRED_FALLBACK_REASONS: tuple[str, ...] = (
    "actor_died",
    "actor_possessed",
    "player_courting",
    "timeout",
)
REQUIRED_BASE_FATAL_KEYS: tuple[str, ...] = (
    "duel",
    "vendetta_ambush",
    "secret_realm_trap",
    "war_front",
    "extreme_execution",
)

ALLOWED_GENERAL_TOKENS = frozenset(
    {
        "lead_a",
        "lead_b",
        "place",
        "sect",
        "artifact",
        "arc_title",
        "family",
        "stage",
        "count",
        "reason",
        "survivor",
        "fallen",
    }
)
ALLOWED_FALLBACK_TOKENS = frozenset({"survivor", "fallen", "place", "arc_title"})

TOKEN_RE = re.compile(r"\{([A-Za-z0-9_]+)\}")
RAW_DOLLAR_RE = re.compile(r"\$(?:\{[A-Za-z0-9_]+\}|[A-Za-z_][A-Za-z0-9_]*)")
PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
FORBIDDEN_SECRET_REALM_RE = re.compile(r"(?<!\w)secret\s+realms?(?!\w)", re.IGNORECASE)
FORBIDDEN_KIM_DAN_RE = re.compile(r"(?<!\w)kim\s+đan(?!\w)", re.IGNORECASE)
FORBIDDEN_DAN_DIEN_RE = re.compile(r"(?<!\w)Đan\s+Điền(?!\w)")
FORBIDDEN_CHAN_TRUYEN_RE = re.compile(r"(?:chân\s+truyền|chan_truyen)", re.IGNORECASE)

# Dead-actor live-action ghost phrases (must never depict {fallen} acting/speaking)
GHOST_ACTION_EN_RE = re.compile(
    r"\{fallen\}\s+(?:spoke|said|declared|shouted|attacked|struck|chased|fled|departed|"
    r"smiled|laughed|vowed|claimed|swore|walked|fought|challenged|returned|agreed|refused)\b",
    re.IGNORECASE,
)
GHOST_ACTION_VI_RE = re.compile(
    r"\{fallen\}\s+(?:nói|tuyên bố|hét|xuất thủ|tấn công|truy sát|bỏ chạy|rời đi|"
    r"mỉm cười|cười|thề|đoạt|bước|giao đấu|khiêu chiến|quay về|đồng ý|từ chối)\b",
    re.IGNORECASE,
)


def _is_int(v: Any) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _is_num(v: Any) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(float(v))


def _check_balanced_braces(text: str) -> bool:
    depth = 0
    for ch in text:
        if ch == "{":
            depth += 1
            if depth > 1:
                return False
        elif ch == "}":
            depth -= 1
            if depth < 0:
                return False
    return depth == 0


def _parse_overlay_key(key: str) -> tuple[str, str, str] | None:
    parts = key.split(".")
    if len(parts) != 3 or parts[0] != DOMAIN or not parts[1] or not parts[2]:
        return None
    return parts[0], parts[1], parts[2]


def _load_json(path: pathlib.Path, errors: list[str]) -> dict[str, Any] | None:
    if not path.is_file():
        errors.append(f"MISSING_FILE: {path.as_posix()} does not exist")
        return None
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        errors.append(f"INVALID_JSON: {path.as_posix()}: {exc}")
        return None
    if not isinstance(raw, dict):
        errors.append(f"INVALID_ROOT: {path.as_posix()}: root must be a JSON object")
        return None
    return raw


def _validate_config(doc: dict[str, Any], errors: list[str]) -> set[str]:
    valid_fatal_keys: set[str] = set(REQUIRED_BASE_FATAL_KEYS)

    sv = doc.get("schema_version")
    if not _is_int(sv) or sv != 1:
        errors.append(f"SCHEMA_VERSION: expected integer schema_version == 1, got {sv!r}")
    ver = doc.get("version")
    if not _is_int(ver) or ver < 1:
        errors.append(f"VERSION: expected integer version >= 1, got {ver!r}")

    cfg = doc.get("config")
    if not isinstance(cfg, dict):
        errors.append("CONFIG_MISSING: top-level 'config' object is required")
        return valid_fatal_keys

    exact_ints = {
        "arc_hard_max": 80,
        "arc_target": 70,
        "arc_band_min": 60,
        "max_new_arcs_per_season": 6,
        "arc_warmup_cap": 10,
        "warmup_seasons": 10,
        "bootstrap_count": 60,
        "stage_max_seasons": 12,
        "pair_arc_cooldown_seasons": 40,
    }
    for k, expected in exact_ints.items():
        val = cfg.get(k)
        if not _is_int(val) or val != expected:
            errors.append(f"CONFIG_EXACT: config.{k} must equal {expected}, got {val!r}")

    if not _is_int(cfg.get("recent_closed_cap")) or int(cfg["recent_closed_cap"]) < 16:
        errors.append(f"CONFIG_RANGE: config.recent_closed_cap must be int >= 16, got {cfg.get('recent_closed_cap')!r}")
    if not _is_int(cfg.get("stage_cooldown_default")) or int(cfg["stage_cooldown_default"]) < 1:
        errors.append(
            f"CONFIG_RANGE: config.stage_cooldown_default must be int >= 1, got {cfg.get('stage_cooldown_default')!r}"
        )

    sc = cfg.get("stage_cooldowns")
    if not isinstance(sc, dict):
        errors.append("CONFIG_MISSING: config.stage_cooldowns must be an object")
    else:
        for s in ("1", "2", "3", "4"):
            v = sc.get(s)
            if not _is_int(v) or v < 0 or v > 12:
                errors.append(f"CONFIG_RANGE: config.stage_cooldowns['{s}'] must be int in [0, 12], got {v!r}")

    ba = cfg.get("base_advance")
    if not isinstance(ba, dict):
        errors.append("CONFIG_MISSING: config.base_advance must be an object")
    else:
        for s in ("1", "2", "3", "4"):
            v = ba.get(s)
            if not _is_num(v) or not (0.0 < float(v) <= 1.0):
                errors.append(f"CONFIG_RANGE: config.base_advance['{s}'] must be float in (0.0, 1.0], got {v!r}")

    float_ranges = {
        "urgency_per_season": (0.01, 0.50),
        "advance_floor": (0.05, 0.50),
        "advance_cap": (0.50, 1.0),
        "family_share_min_mult": (0.1, 1.0),
        "family_share_max_mult": (1.0, 5.0),
        "family_share_floor": (0.005, 0.25),
        "max_family_share": (0.125, 0.50),
    }
    for k, (lo, hi) in float_ranges.items():
        v = cfg.get(k)
        if not _is_num(v) or not (lo <= float(v) <= hi):
            errors.append(f"CONFIG_RANGE: config.{k} must be in [{lo}, {hi}], got {v!r}")

    mort = cfg.get("mortality")
    if not isinstance(mort, dict):
        errors.append("CONFIG_MISSING: config.mortality object is required")
        return valid_fatal_keys

    exact_mort_floats = {
        "escape_floor": -0.30,
        "escape_cap": 0.85,
        "fatal_floor": 0.02,
        "fatal_cap": 0.65,
        "cast_early_buffer_max": 0.30,
        "cast_early_buffer_span_years": 30.0,
        "talisman_bonus": 0.25,
        "cautious_bonus": 0.15,
        "reckless_penalty": -0.15,
        "severe_injury_penalty": -0.15,
    }
    for k, expected in exact_mort_floats.items():
        v = mort.get(k)
        if not _is_num(v) or abs(float(v) - expected) > 1e-6:
            errors.append(f"MORTALITY_EXACT: config.mortality.{k} must equal {expected}, got {v!r}")

    end_y = mort.get("cast_early_buffer_end_year")
    if not _is_int(end_y) or end_y != 1230:
        errors.append(f"MORTALITY_EXACT: config.mortality.cast_early_buffer_end_year must equal 1230, got {end_y!r}")

    re_map = mort.get("realm_escape")
    if not isinstance(re_map, dict):
        errors.append("MORTALITY_MISSING: config.mortality.realm_escape must be an object")
    else:
        for r in ("0", "1", "2", "3", "4"):
            v = re_map.get(r)
            if not _is_num(v) or not (0.0 <= float(v) <= 0.85):
                errors.append(f"MORTALITY_RANGE: realm_escape['{r}'] must be in [0.0, 0.85], got {v!r}")

    bf = mort.get("base_fatal")
    if not isinstance(bf, dict):
        errors.append("MORTALITY_MISSING: config.mortality.base_fatal must be an object")
    else:
        valid_fatal_keys = set(bf.keys())
        for req_cause in REQUIRED_BASE_FATAL_KEYS:
            if req_cause not in bf:
                errors.append(f"MORTALITY_MISSING: config.mortality.base_fatal missing '{req_cause}'")
        for cause, prob in bf.items():
            if not _is_num(prob) or not (0.0 < float(prob) <= 1.0):
                errors.append(f"MORTALITY_RANGE: base_fatal['{cause}'] must be in (0.0, 1.0], got {prob!r}")

    return valid_fatal_keys


def _validate_variant(
    variant: Any,
    fam_id: str,
    valid_fatal_keys: set[str],
    seen_variant_ids: set[str],
    seen_stage_ids: set[str],
    referenced_keys: dict[str, str],
    errors: list[str],
) -> int:
    """Validates one variant and returns count of stages validated."""
    if not isinstance(variant, dict):
        errors.append(f"VARIANT_TYPE: {fam_id}: variant must be a JSON object")
        return 0

    vid = variant.get("id")
    if not isinstance(vid, str) or not vid.strip():
        errors.append(f"VARIANT_ID: {fam_id}: variant missing non-empty string 'id'")
        return 0
    if vid in seen_variant_ids:
        errors.append(f"VARIANT_DUP_ID: duplicate variant id '{vid}'")
    seen_variant_ids.add(vid)

    tkey = variant.get("title_key")
    if not isinstance(tkey, str) or _parse_overlay_key(tkey) is None:
        errors.append(f"VARIANT_KEY: {vid}: invalid title_key {tkey!r} (expected '{DOMAIN}.<record>.<field>')")
    else:
        referenced_keys[tkey] = "title"

    stages = variant.get("stages")
    if not isinstance(stages, list) or len(stages) != 4:
        errors.append(f"VARIANT_STAGES: {vid}: must contain exactly 4 stages, got {type(stages).__name__} len={len(stages) if isinstance(stages, list) else 'n/a'}")
        return 0

    stage_nums: list[int] = []
    for idx, st in enumerate(stages):
        if not isinstance(st, dict):
            errors.append(f"STAGE_TYPE: {vid}.stages[{idx}] must be an object")
            continue
        snum = st.get("stage")
        if not _is_int(snum):
            errors.append(f"STAGE_NUM: {vid}.stages[{idx}].stage must be int, got {snum!r}")
        else:
            stage_nums.append(snum)

        sid = st.get("id")
        if not isinstance(sid, str) or not sid.strip():
            errors.append(f"STAGE_ID: {vid}.stages[{idx}] missing non-empty string 'id'")
        else:
            if sid in seen_stage_ids:
                errors.append(f"STAGE_DUP_ID: duplicate stage id '{sid}'")
            seen_stage_ids.add(sid)

        ev_type = st.get("event_type")
        if ev_type not in VALID_EVENT_TYPES:
            errors.append(f"STAGE_EVENT_TYPE: {vid}.stages[{idx}] invalid event_type {ev_type!r}")
        elif _is_int(snum) and snum == 4 and ev_type != "arc_climax":
            errors.append(f"STAGE_CLIMAX_TYPE: {vid}.stages[{idx}] stage 4 must use event_type 'arc_climax', got {ev_type!r}")

        for kf, kind in (("beat_label_key", "beat_label"), ("headline_key", "stage_headline")):
            kval = st.get(kf)
            if not isinstance(kval, str) or _parse_overlay_key(kval) is None:
                errors.append(f"STAGE_KEY: {vid}.stages[{idx}] invalid {kf} {kval!r}")
            else:
                referenced_keys[kval] = kind

        if not isinstance(st.get("has_duel"), bool):
            errors.append(f"STAGE_BOOL: {vid}.stages[{idx}].has_duel must be bool")
        if not isinstance(st.get("is_nonlethal_spar"), bool):
            errors.append(f"STAGE_BOOL: {vid}.stages[{idx}].is_nonlethal_spar must be bool")

        lcause = st.get("lethal_cause")
        if not isinstance(lcause, str) or (lcause != "" and lcause not in valid_fatal_keys):
            errors.append(f"STAGE_LETHAL_CAUSE: {vid}.stages[{idx}].lethal_cause {lcause!r} not in config.mortality.base_fatal")

        teff = st.get("tie_effect")
        if not isinstance(teff, str) or teff not in VALID_TIE_EFFECTS:
            errors.append(f"STAGE_TIE_EFFECT: {vid}.stages[{idx}].tie_effect {teff!r} invalid")

        cd = st.get("cooldown_seasons")
        if not _is_int(cd) or cd < 0 or cd > 12:
            errors.append(f"STAGE_COOLDOWN: {vid}.stages[{idx}].cooldown_seasons must be int in [0, 12], got {cd!r}")

        rfam = st.get("ripple_family")
        if not isinstance(rfam, str) or (rfam != "" and rfam not in CANONICAL_FAMILY_SET):
            errors.append(f"STAGE_RIPPLE_FAMILY: {vid}.stages[{idx}].ripple_family {rfam!r} not a valid family ID")

        rchance = st.get("ripple_chance")
        if not _is_num(rchance) or not (0.0 <= float(rchance) <= 0.5):
            errors.append(f"STAGE_RIPPLE_CHANCE: {vid}.stages[{idx}].ripple_chance must be in [0.0, 0.5], got {rchance!r}")
        if float(rchance) > 0.0 and not rfam:
            errors.append(f"STAGE_RIPPLE_ORPHAN: {vid}.stages[{idx}] has ripple_chance > 0 without ripple_family")

    if stage_nums != [1, 2, 3, 4]:
        errors.append(f"STAGE_GRAPH: {vid}: stage sequence must be [1, 2, 3, 4], got {stage_nums}")

    fb = variant.get("fallback")
    if not isinstance(fb, dict):
        errors.append(f"FALLBACK_MISSING: {vid}: missing 'fallback' object")
    else:
        for reason in REQUIRED_FALLBACK_REASONS:
            entry = fb.get(reason)
            if not isinstance(entry, dict):
                errors.append(f"FALLBACK_BRANCH: {vid}.fallback missing required reason '{reason}'")
                continue
            hkey = entry.get("headline_key")
            if not isinstance(hkey, str) or _parse_overlay_key(hkey) is None:
                errors.append(f"FALLBACK_KEY: {vid}.fallback.{reason} invalid headline_key {hkey!r}")
            else:
                referenced_keys[hkey] = f"fallback:{reason}"
            rfam = entry.get("ripple_family")
            if not isinstance(rfam, str) or (rfam != "" and rfam not in CANONICAL_FAMILY_SET):
                errors.append(f"FALLBACK_RIPPLE_FAMILY: {vid}.fallback.{reason}.ripple_family {rfam!r} invalid")
            rchance = entry.get("ripple_chance")
            if not _is_num(rchance) or not (0.0 <= float(rchance) <= 0.5):
                errors.append(f"FALLBACK_RIPPLE_CHANCE: {vid}.fallback.{reason}.ripple_chance must be in [0.0, 0.5], got {rchance!r}")
            if _is_num(rchance) and float(rchance) > 0.0 and not rfam:
                errors.append(f"FALLBACK_RIPPLE_ORPHAN: {vid}.fallback.{reason} has ripple_chance > 0 without ripple_family")

    return len(stages)


def _validate_families(
    doc: dict[str, Any],
    valid_fatal_keys: set[str],
    referenced_keys: dict[str, str],
    errors: list[str],
) -> tuple[int, int, int]:
    families = doc.get("families")
    if not isinstance(families, list):
        errors.append("FAMILIES_MISSING: top-level 'families' array is required")
        return 0, 0, 0

    seen_fams: set[str] = set()
    seen_variants: set[str] = set()
    seen_stages: set[str] = set()
    stage_count = 0

    for idx, fam in enumerate(families):
        if not isinstance(fam, dict):
            errors.append(f"FAMILY_TYPE: families[{idx}] must be an object")
            continue
        fid = fam.get("id")
        if not isinstance(fid, str) or fid not in CANONICAL_FAMILY_SET:
            errors.append(f"FAMILY_ID: families[{idx}].id {fid!r} not in canonical 8 families")
            continue
        if fid in seen_fams:
            errors.append(f"FAMILY_DUP: duplicate family id '{fid}'")
            continue
        seen_fams.add(fid)

        for kf, kind in (("name_key", "family_name"), ("desc_key", "family_desc")):
            kval = fam.get(kf)
            if not isinstance(kval, str) or _parse_overlay_key(kval) is None:
                errors.append(f"FAMILY_KEY: {fid}: invalid {kf} {kval!r}")
            else:
                referenced_keys[kval] = kind

        bw = fam.get("base_weight")
        if not _is_num(bw) or not (0.1 <= float(bw) <= 5.0):
            errors.append(f"FAMILY_WEIGHT: {fid}.base_weight must be in [0.1, 5.0], got {bw!r}")
        ts = fam.get("target_share")
        if not _is_num(ts) or not (0.05 <= float(ts) <= 0.25):
            errors.append(f"FAMILY_SHARE: {fid}.target_share must be in [0.05, 0.25], got {ts!r}")

        roles = fam.get("roles")
        if not isinstance(roles, list):
            errors.append(f"FAMILY_ROLES: {fid}.roles must be a list")
        else:
            role_ids: list[str] = []
            for r_i, role in enumerate(roles):
                if not isinstance(role, dict):
                    errors.append(f"FAMILY_ROLE_TYPE: {fid}.roles[{r_i}] must be an object")
                    continue
                rid = role.get("id")
                if not isinstance(rid, str) or not rid:
                    errors.append(f"FAMILY_ROLE_ID: {fid}.roles[{r_i}] missing 'id'")
                else:
                    role_ids.append(rid)
                mr = role.get("min_realm")
                if not _is_int(mr) or not (0 <= mr <= 4):
                    errors.append(f"FAMILY_ROLE_REALM: {fid}.roles[{r_i}].min_realm must be int in [0, 4], got {mr!r}")
                if not isinstance(role.get("require_alive"), bool):
                    errors.append(f"FAMILY_ROLE_ALIVE: {fid}.roles[{r_i}].require_alive must be bool")
            if "lead_a" not in role_ids or "lead_b" not in role_ids:
                errors.append(f"FAMILY_ROLE_BINDINGS: {fid}.roles must bind both 'lead_a' and 'lead_b', got {role_ids}")

        dlc = fam.get("default_lethal_cause")
        if not isinstance(dlc, str) or dlc not in valid_fatal_keys:
            errors.append(f"FAMILY_LETHAL_CAUSE: {fid}.default_lethal_cause {dlc!r} not in base_fatal")

        rt = fam.get("ripple_targets")
        if not isinstance(rt, list) or not rt:
            errors.append(f"FAMILY_RIPPLE_TARGETS: {fid}.ripple_targets must be a non-empty list of family IDs")
        else:
            for target in rt:
                if not isinstance(target, str) or target not in CANONICAL_FAMILY_SET:
                    errors.append(f"FAMILY_RIPPLE_TARGET: {fid}.ripple_targets contains invalid family {target!r}")

        variants = fam.get("variants")
        if not isinstance(variants, list) or not variants:
            errors.append(f"FAMILY_VARIANTS: {fid}.variants must contain at least 1 playable variant")
            continue
        for var in variants:
            stage_count += _validate_variant(
                var, fid, valid_fatal_keys, seen_variants, seen_stages, referenced_keys, errors
            )

    missing_fams = [f for f in CANONICAL_FAMILIES if f not in seen_fams]
    if missing_fams:
        errors.append(f"MISSING_FAMILIES: missing canonical family IDs: {missing_fams}")

    return len(seen_fams), len(seen_variants), stage_count


def _flatten_overlay_records(doc: dict[str, Any], locale: str, path_label: str, errors: list[str]) -> dict[str, str]:
    flat: dict[str, str] = {}
    sv = doc.get("schema_version")
    if not _is_int(sv) or sv < 1:
        errors.append(f"OVERLAY_SCHEMA: {path_label}: schema_version must be integer >= 1, got {sv!r}")
    if doc.get("locale") != locale:
        errors.append(f"OVERLAY_META: {path_label}: expected locale={locale!r}, got {doc.get('locale')!r}")
    if doc.get("domain") != DOMAIN:
        errors.append(f"OVERLAY_META: {path_label}: expected domain={DOMAIN!r}, got {doc.get('domain')!r}")

    records = doc.get("records")
    if not isinstance(records, dict):
        errors.append(f"OVERLAY_RECORDS: {path_label}: missing 'records' object")
        return flat

    for rec_id, rec in records.items():
        if not isinstance(rec, dict):
            errors.append(f"OVERLAY_RECORD_TYPE: {path_label}: records['{rec_id}'] must be an object")
            continue
        for field, val in rec.items():
            full_key = f"{DOMAIN}.{rec_id}.{field}"
            if not isinstance(val, str) or not val.strip():
                errors.append(f"OVERLAY_EMPTY: {path_label}: '{full_key}' must be a non-empty string")
                continue
            flat[full_key] = val
    return flat


def _validate_prose_string(
    full_key: str,
    text: str,
    locale: str,
    kind: str,
    errors: list[str],
) -> set[str]:
    if not _check_balanced_braces(text):
        errors.append(f"UNBALANCED_BRACES: [{locale}] {full_key}: unbalanced '{{' or '}}'")

    m_dollar = RAW_DOLLAR_RE.search(text)
    if m_dollar:
        errors.append(f"RAW_DOLLAR_TOKEN: [{locale}] {full_key}: forbidden '$' placeholder {m_dollar.group(0)!r}")

    m_printf = PRINTF_RE.search(text)
    if m_printf:
        errors.append(f"PRINTF_TOKEN: [{locale}] {full_key}: forbidden printf specifier {m_printf.group(0)!r}")

    tokens = set(TOKEN_RE.findall(text))
    allowed = ALLOWED_FALLBACK_TOKENS if kind.startswith("fallback:") else ALLOWED_GENERAL_TOKENS
    unknown = sorted(tokens - allowed)
    if unknown:
        errors.append(f"UNKNOWN_TOKEN: [{locale}] {full_key}: disallowed placeholder(s) {unknown}")

    if kind == "fallback:actor_died":
        if "lead_a" in tokens or "lead_b" in tokens:
            errors.append(f"GHOST_TOKEN: [{locale}] {full_key}: actor_died fallback must not reference lead_a/lead_b")
        ghost_re = GHOST_ACTION_EN_RE if locale == "en" else GHOST_ACTION_VI_RE
        m_ghost = ghost_re.search(text)
        if m_ghost:
            errors.append(
                f"GHOST_ACTION: [{locale}] {full_key}: actor_died depicts {{fallen}} acting/speaking ({m_ghost.group(0)!r})"
            )

    if locale == "en":
        m_sr = FORBIDDEN_SECRET_REALM_RE.search(text)
        if m_sr:
            errors.append(
                f"GLOSSARY_C5: [en] {full_key}: forbidden {m_sr.group(0)!r}; use 'Secret Domain'"
            )
    if FORBIDDEN_KIM_DAN_RE.search(text):
        errors.append(f"GLOSSARY_C2: [{locale}] {full_key}: forbidden 'Kim Đan' (use 'Kết Đan')")
    if FORBIDDEN_DAN_DIEN_RE.search(text):
        errors.append(f"GLOSSARY_C4: [{locale}] {full_key}: forbidden 'Đan Điền' (use 'Đạo Nguyên')")
    if FORBIDDEN_CHAN_TRUYEN_RE.search(text):
        errors.append(f"GLOSSARY_C8: [{locale}] {full_key}: avoid uncontextualized 'chân truyền' in overlay")

    return tokens


def _validate_overlays(
    referenced_keys: dict[str, str],
    en_flat: dict[str, str],
    vi_flat: dict[str, str],
    errors: list[str],
    *,
    strict_orphans: bool = True,
) -> int:
    en_keys = set(en_flat.keys())
    vi_keys = set(vi_flat.keys())

    only_en = sorted(en_keys - vi_keys)
    only_vi = sorted(vi_keys - en_keys)
    for k in only_en:
        errors.append(f"PARITY_MISSING_VI: key '{k}' exists in EN overlay but missing in VI overlay")
    for k in only_vi:
        errors.append(f"PARITY_MISSING_EN: key '{k}' exists in VI overlay but missing in EN overlay")

    ref_set = set(referenced_keys.keys())
    for k in sorted(ref_set):
        if k not in en_flat:
            errors.append(f"UNRESOLVED_EN_KEY: base key '{k}' missing in EN overlay")
        if k not in vi_flat:
            errors.append(f"UNRESOLVED_VI_KEY: base key '{k}' missing in VI overlay")

    if strict_orphans:
        for k in sorted(en_keys - ref_set):
            errors.append(f"ORPHAN_OVERLAY_KEY: overlay key '{k}' is not referenced by npc_emergent_arcs.json")

    checked = 0
    for k in sorted(en_keys & vi_keys):
        kind = referenced_keys.get(k, "general")
        en_toks = _validate_prose_string(k, en_flat[k], "en", kind, errors)
        vi_toks = _validate_prose_string(k, vi_flat[k], "vi", kind, errors)
        if en_toks != vi_toks:
            errors.append(
                f"TOKEN_MISMATCH: '{k}': EN tokens {sorted(en_toks)} != VI tokens {sorted(vi_toks)}"
            )
        checked += 1
    return checked


def validate_bundle(
    base_path: pathlib.Path,
    en_path: pathlib.Path,
    vi_path: pathlib.Path,
) -> tuple[list[str], dict[str, int]]:
    errors: list[str] = []
    base_doc = _load_json(base_path, errors)
    en_doc = _load_json(en_path, errors)
    vi_doc = _load_json(vi_path, errors)
    if base_doc is None or en_doc is None or vi_doc is None:
        return errors, {}

    valid_fatal_keys = _validate_config(base_doc, errors)
    referenced_keys: dict[str, str] = {}
    fam_count, var_count, stage_count = _validate_families(base_doc, valid_fatal_keys, referenced_keys, errors)

    en_flat = _flatten_overlay_records(en_doc, "en", en_path.as_posix(), errors)
    vi_flat = _flatten_overlay_records(vi_doc, "vi", vi_path.as_posix(), errors)
    keys_checked = _validate_overlays(referenced_keys, en_flat, vi_flat, errors, strict_orphans=True)

    stats = {
        "families": fam_count,
        "variants": var_count,
        "stages": stage_count,
        "l10n_keys": keys_checked,
    }
    return errors, stats


def validate_staged_dir(repo_root: pathlib.Path, staged_dir: pathlib.Path) -> tuple[list[str], dict[str, int]]:
    """Validates either a full staged bundle or per-family staged variant pack JSON files."""
    errors: list[str] = []
    if not staged_dir.is_dir():
        return [f"MISSING_DIR: staged directory {staged_dir.as_posix()} does not exist"], {}

    staged_base = staged_dir / "npc_emergent_arcs.json"
    if staged_base.is_file():
        en_candidates = [
            staged_dir / "l10n" / "en" / "npc_emergent_arcs.json",
            staged_dir / "en" / "npc_emergent_arcs.json",
            repo_root / "assets" / "data" / "l10n" / "en" / "npc_emergent_arcs.json",
        ]
        vi_candidates = [
            staged_dir / "l10n" / "vi" / "npc_emergent_arcs.json",
            staged_dir / "vi" / "npc_emergent_arcs.json",
            repo_root / "assets" / "data" / "l10n" / "vi" / "npc_emergent_arcs.json",
        ]
        en_path = next((p for p in en_candidates if p.is_file()), en_candidates[0])
        vi_path = next((p for p in vi_candidates if p.is_file()), vi_candidates[0])
        return validate_bundle(staged_base, en_path, vi_path)

    # Fragment / per-family staged pack mode (Story 4.2 worker staging files)
    base_doc = _load_json(repo_root / "assets" / "data" / "npc_emergent_arcs.json", errors)
    if base_doc is None:
        return errors, {}
    valid_fatal_keys = _validate_config(base_doc, errors)

    pack_files = sorted(p for p in staged_dir.glob("*.json") if p.is_file())
    if not pack_files:
        return [f"EMPTY_STAGED_DIR: no .json files found in {staged_dir.as_posix()}"], {}

    seen_variants: set[str] = set()
    seen_stages: set[str] = set()
    referenced_keys: dict[str, str] = {}
    en_flat: dict[str, str] = {}
    vi_flat: dict[str, str] = {}
    stage_count = 0
    families_seen: set[str] = set()

    for pf in pack_files:
        pack = _load_json(pf, errors)
        if pack is None:
            continue
        fam_id = pack.get("family_id")
        if isinstance(fam_id, str):
            if fam_id not in CANONICAL_FAMILY_SET:
                errors.append(f"STAGED_FAMILY: {pf.name}: invalid family_id {fam_id!r}")
                continue
            families_seen.add(fam_id)
            for var in pack.get("variants", []):
                stage_count += _validate_variant(
                    var, fam_id, valid_fatal_keys, seen_variants, seen_stages, referenced_keys, errors
                )
        elif isinstance(pack.get("families"), list):
            for fobj in pack["families"]:
                if isinstance(fobj, dict) and isinstance(fobj.get("id"), str) and fobj["id"] in CANONICAL_FAMILY_SET:
                    families_seen.add(fobj["id"])
                    for var in fobj.get("variants", []):
                        stage_count += _validate_variant(
                            var, fobj["id"], valid_fatal_keys, seen_variants, seen_stages, referenced_keys, errors
                        )
        else:
            errors.append(f"STAGED_SCHEMA: {pf.name}: expected 'family_id'+'variants' or 'families'")
            continue

        l10n_block = pack.get("l10n") if isinstance(pack.get("l10n"), dict) else pack
        for loc, target_map in (("en", en_flat), ("vi", vi_flat)):
            loc_map = l10n_block.get(loc)
            if not isinstance(loc_map, dict):
                errors.append(f"STAGED_L10N: {pf.name}: missing '{loc}' records dictionary")
                continue
            recs = loc_map.get("records") if isinstance(loc_map.get("records"), dict) else loc_map
            for rec_id, rec in recs.items():
                if not isinstance(rec, dict):
                    errors.append(f"STAGED_L10N_REC: {pf.name}[{loc}].{rec_id} must be an object")
                    continue
                for fld, val in rec.items():
                    fk = f"{DOMAIN}.{rec_id}.{fld}"
                    if not isinstance(val, str) or not val.strip():
                        errors.append(f"STAGED_L10N_EMPTY: {pf.name}[{loc}]: '{fk}' is empty")
                    else:
                        target_map[fk] = val

    keys_checked = _validate_overlays(referenced_keys, en_flat, vi_flat, errors, strict_orphans=False)
    stats = {
        "families": len(families_seen),
        "variants": len(seen_variants),
        "stages": stage_count,
        "l10n_keys": keys_checked,
    }
    return errors, stats


def main(argv: list[str] | None = None) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    if hasattr(sys.stderr, "reconfigure"):
        sys.stderr.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(description="Validate NPC emergent arcs schema, transitions, and EN/VI overlays.")
    parser.add_argument("--repo-root", type=pathlib.Path, default=REPO_ROOT)
    parser.add_argument(
        "--staged",
        type=pathlib.Path,
        default=None,
        help="Validate a staged bundle or directory of per-family Story 4.2 packs instead of assets/data/.",
    )
    args = parser.parse_args(argv)

    repo_root = args.repo_root.resolve()
    if args.staged is not None:
        errors, stats = validate_staged_dir(repo_root, args.staged.resolve())
        mode = f"staged:{args.staged.as_posix()}"
    else:
        base_path = repo_root / "assets" / "data" / "npc_emergent_arcs.json"
        en_path = repo_root / "assets" / "data" / "l10n" / "en" / "npc_emergent_arcs.json"
        vi_path = repo_root / "assets" / "data" / "l10n" / "vi" / "npc_emergent_arcs.json"
        errors, stats = validate_bundle(base_path, en_path, vi_path)
        mode = "assets/data/npc_emergent_arcs.json"

    if errors:
        print(f"FAIL [validate_npc_arcs] ({mode}): {len(errors)} error(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    print(
        f"PASS [validate_npc_arcs] ({mode}): "
        f"families={stats.get('families', 0)}/8 | "
        f"variants={stats.get('variants', 0)} | "
        f"stages={stats.get('stages', 0)} | "
        f"l10n_keys={stats.get('l10n_keys', 0)} (EN/VI 1:1 parity, 0 errors)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
