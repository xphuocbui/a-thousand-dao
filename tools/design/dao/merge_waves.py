#!/usr/bin/env python3
"""Deterministic wave merger for The Way (Đạo) combat_effects.json, lint_glossary.py, and l10n overlays.

Reads all `tools/design/dao/waves/wave*.py` (sorted) and optional `tools/design/dao/waves/l10n_*.py`
(sorted) modules and:
  1. Validates zero duplicate Way IDs (against the 24 baseline Ways and across wave modules).
  2. Validates zero duplicate `combat_effects` keys (across wave modules and against the 914 protected
     baseline keys in `assets/data/combat_effects.json`).
  3. Validates every Effect key referenced by a wave's `WAYS` exists in `assets/data/combat_effects.json`
     or a wave module's `EFFECTS`.
  4. Preserves all 914 existing baseline keys in `assets/data/combat_effects.json` verbatim
     (byte-identical order & content) and merges wave `EFFECTS` deterministically (updating in place if
     already present from an earlier wave merge, or appending sorted by key).
  5. Updates `BASELINE_COMBAT_EFFECTS_COUNT` and `BASELINE_COMBAT_EFFECTS_SHA256` in
     `tools/l10n/lint_glossary.py` when `--apply` changes `combat_effects.json`.
  6. Deterministically merges `L10N_VI_DAO`, `L10N_EN_DAO`, `L10N_VI_EFFECTS`, `L10N_EN_EFFECTS`
     into `assets/data/l10n/{vi,en}/{dao,combat_effects}.json` (preserving all existing records
     verbatim, NFC-normalized UTF-8 LF).

Usage:
  python -I tools/design/dao/merge_waves.py --check
  python -I tools/design/dao/merge_waves.py --apply
"""
from __future__ import annotations

import argparse
import glob
import hashlib
import importlib.util
import json
import os
import re
import sys
import unicodedata
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))

DEFAULT_WAVES_DIR = os.path.join(HERE, "waves")
DEFAULT_COMBAT_EFFECTS = os.path.join(ROOT, "assets", "data", "combat_effects.json")
DEFAULT_LINT_GLOSSARY = os.path.join(ROOT, "tools", "l10n", "lint_glossary.py")
DEFAULT_L10N_DIR = os.path.join(ROOT, "assets", "data", "l10n")

import export_dao  # noqa: E402
import wave_loader  # noqa: E402

BASELINE_WAY_IDS: frozenset[str] = frozenset(w["id"] for w in export_dao.WAY_SPECS)

_RE_COUNT = re.compile(r"^(BASELINE_COMBAT_EFFECTS_COUNT\s*=\s*)\d+(\s*)$", re.MULTILINE)
_RE_SHA = re.compile(r'^(BASELINE_COMBAT_EFFECTS_SHA256\s*=\s*")[0-9a-fA-F]{64}("\s*)$', re.MULTILINE)


def _nfc(obj: Any) -> Any:
    """Recursively NFC-normalize all strings inside JSON-compatible Python data."""
    if isinstance(obj, str):
        return unicodedata.normalize("NFC", obj)
    if isinstance(obj, list):
        return [_nfc(v) for v in obj]
    if isinstance(obj, tuple):
        return [_nfc(v) for v in obj]
    if isinstance(obj, dict):
        return {_nfc(k): _nfc(v) for k, v in obj.items()}
    return obj


def _compute_keys_fingerprint(keys: list[str]) -> tuple[int, str]:
    sorted_keys = sorted(keys)
    digest = hashlib.sha256("\n".join(sorted_keys).encode("utf-8")).hexdigest()
    return len(sorted_keys), digest


def _is_protected_baseline_effect(entry: Any) -> bool:
    """True for all 914 pre-Wave-3 baseline combat_effects.json entries (474 original + 440 Alpha/Wave-2 Ways)."""
    if not isinstance(entry, dict):
        return True
    if entry.get("source") != "The Way":
        return True
    hdao = entry.get("host_dao")
    if not isinstance(hdao, list) or not hdao:
        return True
    return bool(set(str(w) for w in hdao) & BASELINE_WAY_IDS)


def _discover_modules(waves_dir: str, pattern: str) -> list[str]:
    if pattern == "wave*.py":
        return wave_loader.discover_wave_refs(waves_dir)
    if pattern == "l10n_*.py":
        return wave_loader.discover_l10n_refs(waves_dir)
    if not os.path.isdir(waves_dir):
        return []
    return sorted(os.path.abspath(p) for p in glob.glob(os.path.join(waves_dir, pattern)) if os.path.isfile(p))


def _load_module(path: str, prefix: str) -> Any:
    if path.startswith("json:"):
        return wave_loader.load_wave_ref(path)
    if path.startswith("json-l10n:"):
        return wave_loader.load_l10n_ref(path)
    sys.modules.setdefault("export_dao", export_dao)
    stem = os.path.splitext(os.path.basename(path))[0]
    mod_name = f"_dao_merge_{prefix}_{stem}"
    spec = importlib.util.spec_from_file_location(mod_name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Could not load module spec from {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _referenced_effects_in_way(wspec: dict[str, Any]) -> list[str]:
    """Extract every Effect key referenced by a Way spec (facets major/minors, capstones, or raw nodes)."""
    refs: list[str] = []
    for f in wspec.get("facets", []) or []:
        if not isinstance(f, dict):
            continue
        maj = f.get("major")
        if isinstance(maj, dict) and maj.get("effect"):
            refs.append(str(maj["effect"]))
        for mn in f.get("minors", []) or []:
            if isinstance(mn, dict) and mn.get("effect"):
                refs.append(str(mn["effect"]))
    for cap in wspec.get("capstones", []) or []:
        if isinstance(cap, dict) and cap.get("effect"):
            refs.append(str(cap["effect"]))
    for n in wspec.get("nodes", []) or []:
        if isinstance(n, dict) and n.get("effect"):
            refs.append(str(n["effect"]))
    return refs


def _serialize_json_nfc(data: dict[str, Any]) -> str:
    return unicodedata.normalize("NFC", json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def _update_lint_glossary_text(text: str, count: int, sha256_hex: str) -> str:
    new_text, n_cnt = _RE_COUNT.subn(rf"\g<1>{count}\g<2>", text, count=1)
    if n_cnt != 1:
        raise RuntimeError("Could not locate BASELINE_COMBAT_EFFECTS_COUNT in tools/l10n/lint_glossary.py")
    new_text, n_sha = _RE_SHA.subn(rf"\g<1>{sha256_hex}\g<2>", new_text, count=1)
    if n_sha != 1:
        raise RuntimeError("Could not locate BASELINE_COMBAT_EFFECTS_SHA256 in tools/l10n/lint_glossary.py")
    return new_text


def _merge_ordered_dict(
    existing: dict[str, Any],
    incoming: dict[str, Any],
    protected_keys: set[str],
    label: str,
    errors: list[str],
) -> tuple[dict[str, Any], int, int]:
    """Preserve all existing keys verbatim in order; update non-protected existing keys in place; append new keys sorted."""
    merged: dict[str, Any] = {}
    updated = 0
    added = 0
    for k, v in existing.items():
        if k in incoming:
            if k in protected_keys:
                errors.append(f"{label}: incoming key {k!r} collides with protected baseline key")
                merged[k] = v
            else:
                new_val = _nfc(incoming[k])
                if new_val != v:
                    updated += 1
                merged[k] = new_val
        else:
            merged[k] = v

    for k in sorted(incoming.keys()):
        if k not in existing:
            if k in protected_keys:
                errors.append(f"{label}: incoming key {k!r} collides with protected baseline key")
                continue
            merged[k] = _nfc(incoming[k])
            added += 1
    return merged, updated, added


def run_merge(
    *,
    apply: bool,
    waves_dir: str = DEFAULT_WAVES_DIR,
    combat_effects_path: str = DEFAULT_COMBAT_EFFECTS,
    lint_glossary_path: str = DEFAULT_LINT_GLOSSARY,
    l10n_dir: str = DEFAULT_L10N_DIR,
) -> int:
    wave_paths = _discover_modules(waves_dir, "wave*.py")
    l10n_paths = _discover_modules(waves_dir, "l10n_*.py")

    if not wave_paths and not l10n_paths:
        mode = "APPLY" if apply else "CHECK"
        print(f"OK ({mode}): 0 wave modules under {waves_dir}; no files modified.")
        return 0

    errors: list[str] = []

    # 1. Load existing combat_effects.json
    if not os.path.exists(combat_effects_path):
        print(f"FAIL: missing {combat_effects_path}", file=sys.stderr)
        return 1
    ce_raw_text = open(combat_effects_path, encoding="utf-8").read()
    ce_data = json.loads(ce_raw_text)
    existing_effects: dict[str, Any] = ce_data.get("effects", {})
    if not isinstance(existing_effects, dict):
        print(f"FAIL: {combat_effects_path} missing 'effects' dict", file=sys.stderr)
        return 1
    protected_effect_keys = {k for k, v in existing_effects.items() if _is_protected_baseline_effect(v)}

    # 2. Collect all wave & l10n module payloads with strict duplicate validation
    seen_way_ids: dict[str, str] = {wid: "export_dao.py" for wid in BASELINE_WAY_IDS}
    seen_wave_effects: dict[str, str] = {}
    wave_effects: dict[str, Any] = {}
    way_effect_refs: list[tuple[str, str, str]] = []  # (src_file, way_id, effect_key)

    l10n_buckets: dict[str, dict[str, Any]] = {
        "L10N_VI_DAO": {},
        "L10N_EN_DAO": {},
        "L10N_VI_EFFECTS": {},
        "L10N_EN_EFFECTS": {},
    }
    l10n_sources: dict[str, dict[str, str]] = {k: {} for k in l10n_buckets}

    for path in wave_paths:
        label = wave_loader.ref_label(path)
        mod = _load_module(path, "wave")

        # Validate Way IDs and collect referenced Effects
        for wspec in getattr(mod, "WAYS", None) or []:
            if not isinstance(wspec, dict):
                errors.append(f"{label}: WAYS entry must be a dict")
                continue
            wid = str(wspec.get("id", "")).strip()
            if not wid:
                errors.append(f"{label}: WAYS entry missing 'id'")
                continue
            if wid in seen_way_ids:
                errors.append(f"{label}: duplicate Way id {wid!r} (already defined in {seen_way_ids[wid]})")
            else:
                seen_way_ids[wid] = label
            for eff_key in _referenced_effects_in_way(wspec):
                way_effect_refs.append((label, wid, _nfc(eff_key)))

        # Collect EFFECTS
        m_effs = getattr(mod, "EFFECTS", None) or {}
        if not isinstance(m_effs, dict):
            errors.append(f"{label}: EFFECTS must be a dict")
        else:
            for raw_k, raw_v in m_effs.items():
                ek = _nfc(str(raw_k))
                if ek in protected_effect_keys:
                    errors.append(f"{label}: EFFECTS[{ek!r}] collides with protected baseline key in combat_effects.json")
                    continue
                if ek in seen_wave_effects:
                    errors.append(f"{label}: duplicate EFFECTS key {ek!r} (already defined in {seen_wave_effects[ek]})")
                    continue
                seen_wave_effects[ek] = label
                wave_effects[ek] = _nfc(raw_v)

        # Collect L10N_* dicts from wave module
        for attr_name in l10n_buckets:
            m_map = getattr(mod, attr_name, None) or {}
            if not isinstance(m_map, dict):
                errors.append(f"{label}: {attr_name} must be a dict")
                continue
            for raw_k, raw_v in m_map.items():
                lk = _nfc(str(raw_k))
                if lk in l10n_sources[attr_name]:
                    errors.append(
                        f"{label}: duplicate {attr_name}[{lk!r}] (already defined in {l10n_sources[attr_name][lk]})"
                    )
                    continue
                l10n_sources[attr_name][lk] = label
                l10n_buckets[attr_name][lk] = _nfc(raw_v)

    for path in l10n_paths:
        label = wave_loader.ref_label(path)
        mod = _load_module(path, "l10n")
        for attr_name in l10n_buckets:
            m_map = getattr(mod, attr_name, None) or {}
            if not isinstance(m_map, dict):
                errors.append(f"{label}: {attr_name} must be a dict")
                continue
            for raw_k, raw_v in m_map.items():
                lk = _nfc(str(raw_k))
                if lk in l10n_sources[attr_name]:
                    errors.append(
                        f"{label}: duplicate {attr_name}[{lk!r}] (already defined in {l10n_sources[attr_name][lk]})"
                    )
                    continue
                l10n_sources[attr_name][lk] = label
                l10n_buckets[attr_name][lk] = _nfc(raw_v)

    # 3. Validate every Effect key referenced by wave WAYS exists in combat_effects.json or wave EFFECTS
    all_available_effects = set(existing_effects.keys()) | set(wave_effects.keys())
    for label, wid, eff_key in way_effect_refs:
        base_key = eff_key.split(" (")[0]
        if eff_key not in all_available_effects and base_key not in all_available_effects:
            errors.append(
                f"{label}: Way {wid!r} references Effect {eff_key!r} which is missing from combat_effects.json and EFFECTS"
            )

    # 4. Prepare merged combat_effects.json
    merged_effects, ce_updated, ce_added = _merge_ordered_dict(
        existing_effects,
        wave_effects,
        protected_effect_keys,
        "combat_effects.json",
        errors,
    )
    new_ce_data = dict(ce_data)
    new_ce_data["effects"] = merged_effects
    new_ce_text = _serialize_json_nfc(new_ce_data)
    ce_changed = new_ce_text != ce_raw_text

    # 5. Prepare updated tools/l10n/lint_glossary.py fingerprint
    ce_count, ce_sha = _compute_keys_fingerprint(list(merged_effects.keys()))
    glossary_raw_text = open(lint_glossary_path, encoding="utf-8").read()
    new_glossary_text = _update_lint_glossary_text(glossary_raw_text, ce_count, ce_sha)
    glossary_changed = new_glossary_text != glossary_raw_text

    # 6. Prepare merged l10n files
    l10n_targets: list[tuple[str, str, set[str]]] = [
        ("L10N_VI_DAO", os.path.join(l10n_dir, "vi", "dao.json"), set(BASELINE_WAY_IDS)),
        ("L10N_EN_DAO", os.path.join(l10n_dir, "en", "dao.json"), set(BASELINE_WAY_IDS)),
        ("L10N_VI_EFFECTS", os.path.join(l10n_dir, "vi", "combat_effects.json"), protected_effect_keys),
        ("L10N_EN_EFFECTS", os.path.join(l10n_dir, "en", "combat_effects.json"), protected_effect_keys),
    ]
    l10n_plans: list[tuple[str, str, str, bool, int, int]] = []
    for attr_name, target_path, prot_keys in l10n_targets:
        incoming = l10n_buckets[attr_name]
        if not os.path.exists(target_path):
            errors.append(f"missing l10n target file: {target_path}")
            continue
        raw_text = open(target_path, encoding="utf-8").read()
        l10n_data = json.loads(raw_text)
        existing_recs = l10n_data.get("records", {})
        if not isinstance(existing_recs, dict):
            errors.append(f"{target_path}: missing 'records' dict")
            continue
        merged_recs, upd, add = _merge_ordered_dict(
            existing_recs,
            incoming,
            prot_keys,
            f"{os.path.relpath(target_path, ROOT)}",
            errors,
        )
        new_l10n_data = dict(l10n_data)
        new_l10n_data["records"] = merged_recs
        new_text = _serialize_json_nfc(new_l10n_data)
        l10n_plans.append((attr_name, target_path, new_text, new_text != raw_text, upd, add))

    if errors:
        for err in errors:
            print(f"FAIL: {err}", file=sys.stderr)
        return 1

    if not apply:
        out_of_date: list[str] = []
        if ce_changed:
            out_of_date.append(f"{combat_effects_path} (+{ce_added} new, ~{ce_updated} updated)")
        if glossary_changed:
            out_of_date.append(f"{lint_glossary_path} (expected count={ce_count}, sha256={ce_sha[:12]}...)")
        for attr_name, target_path, _, changed, upd, add in l10n_plans:
            if changed:
                out_of_date.append(f"{target_path} ({attr_name}: +{add} new, ~{upd} updated)")
        if out_of_date:
            print("FAIL: wave merge is out of date; re-run merge_waves.py --apply:", file=sys.stderr)
            for item in out_of_date:
                print(f"  - {item}", file=sys.stderr)
            return 1
        print(
            f"OK (CHECK): {len(wave_paths)} wave module(s), {len(l10n_paths)} l10n module(s) — "
            f"combat_effects.json ({ce_count} keys, sha={ce_sha[:12]}...), lint_glossary.py, and 4 l10n files are up to date."
        )
        return 0

    # Apply mode: write only files that actually changed (UTF-8 LF, NFC-normalized)
    written: list[str] = []
    if ce_changed:
        with open(combat_effects_path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(new_ce_text)
        written.append(f"{combat_effects_path} ({ce_count} keys: +{ce_added}, ~{ce_updated})")
        if glossary_changed:
            with open(lint_glossary_path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(new_glossary_text)
            written.append(f"{lint_glossary_path} (count={ce_count}, sha={ce_sha[:12]}...)")
    elif glossary_changed:
        # Keep lint_glossary.py in sync if combat_effects.json already had wave keys merged
        with open(lint_glossary_path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(new_glossary_text)
        written.append(f"{lint_glossary_path} (count={ce_count}, sha={ce_sha[:12]}...)")

    for attr_name, target_path, new_text, changed, upd, add in l10n_plans:
        if changed:
            with open(target_path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(new_text)
            written.append(f"{target_path} ({attr_name}: +{add}, ~{upd})")

    if written:
        print(f"APPLIED ({len(wave_paths)} wave module(s), {len(l10n_paths)} l10n module(s)):")
        for wline in written:
            print(f"  - {wline}")
    else:
        print(f"OK (APPLY): already up to date ({len(wave_paths)} wave module(s), {ce_count} combat_effects keys).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate and deterministically merge The Way wave modules.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Verify merged outputs match without writing files (default).")
    mode.add_argument("--apply", action="store_true", help="Merge wave EFFECTS, lint_glossary.py baseline, and l10n overlays.")
    parser.add_argument("--waves-dir", default=DEFAULT_WAVES_DIR, help="Directory containing wave*.py modules.")
    parser.add_argument("--combat-effects", default=DEFAULT_COMBAT_EFFECTS, help="Path to combat_effects.json.")
    parser.add_argument("--lint-glossary", default=DEFAULT_LINT_GLOSSARY, help="Path to tools/l10n/lint_glossary.py.")
    parser.add_argument("--l10n-dir", default=DEFAULT_L10N_DIR, help="Path to assets/data/l10n directory.")
    args = parser.parse_args(argv)

    return run_merge(
        apply=bool(args.apply),
        waves_dir=args.waves_dir,
        combat_effects_path=args.combat_effects,
        lint_glossary_path=args.lint_glossary,
        l10n_dir=args.l10n_dir,
    )


if __name__ == "__main__":
    raise SystemExit(main())
