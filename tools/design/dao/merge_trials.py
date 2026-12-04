#!/usr/bin/env python3
"""Deterministic validator and merger for Way trial fragments (`ev_dao_trial_*`).

Reads all `tools/design/dao/trials/wave*_trials.json` (sorted) and:
  1. Validates every template against `player_dao_world_content_test.gd` invariants:
     - `id` starts with `ev_dao_trial_` (with non-empty `<way_id>`)
     - `npc_capable is False` and `once_per_life is True`
     - has a `player_can_glimpse_way` choice with `dao_glimpse` targeting `wid`
     - has a `player_has_way` choice with `tree_point >= 1`
     - has a `dao_slip` treasure choice with `way_id == wid`
     - has `>= 2` choices with empty `show_conditions`
     - has matching `l10n_vi` and `l10n_en` records with non-empty `title`, `text`, `log`
  2. Validates zero duplicate IDs across wave fragments.
  3. In `--check` mode (default): reports validation and merge status without modifying
     `assets/data/*`.
  4. In `--apply` mode: preserves all non-wave-trial items and existing trials, upserts
     wave trial templates into `events_hooks.json['templates']` (replacing in-place by `id`
     or appending sorted by `id`), and upserts `l10n_vi`/`l10n_en` into
     `assets/data/l10n/{vi,en}/events_hooks.json['records']` with deterministic formatting
     (`indent=2, ensure_ascii=False`, UTF-8 LF, NFC-normalized).

Usage:
  python -I tools/design/dao/merge_trials.py --check
  python -I tools/design/dao/merge_trials.py --apply
"""
from __future__ import annotations

import argparse
import glob
import json
import os
import sys
import unicodedata
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))

DEFAULT_TRIALS_DIR = os.path.join(HERE, "trials")
DEFAULT_EVENTS_HOOKS = os.path.join(ROOT, "assets", "data", "events_hooks.json")
DEFAULT_L10N_DIR = os.path.join(ROOT, "assets", "data", "l10n")

TRIAL_ID_PREFIX = "ev_dao_trial_"
REQUIRED_L10N_FIELDS = ("title", "text", "log")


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


def _load_json(path: str) -> Any:
    with open(path, "r", encoding="utf-8") as fh:
        return json.load(fh)


def _dump_json(data: Any) -> str:
    return json.dumps(_nfc(data), indent=2, ensure_ascii=False) + "\n"


def _discover_fragments(trials_dir: str) -> list[str]:
    if not os.path.isdir(trials_dir):
        return []
    pattern = os.path.join(trials_dir, "wave*_trials.json")
    return sorted(os.path.abspath(p) for p in glob.glob(pattern) if os.path.isfile(p))


def _validate_template(
    tmpl: Any,
    l10n_vi: dict[str, Any],
    l10n_en: dict[str, Any],
    source_label: str,
) -> list[str]:
    """Validate one trial template and its matching l10n records."""
    errors: list[str] = []
    if not isinstance(tmpl, dict):
        return [f"{source_label}: template entry must be a JSON object"]

    tid = tmpl.get("id")
    if not isinstance(tid, str) or not tid.startswith(TRIAL_ID_PREFIX) or len(tid) <= len(TRIAL_ID_PREFIX):
        return [f"{source_label}: invalid template id {tid!r} (must start with '{TRIAL_ID_PREFIX}')"]

    wid = tid[len(TRIAL_ID_PREFIX):]

    if tmpl.get("npc_capable") is not False:
        errors.append(f"{source_label} [{tid}]: npc_capable must be false")
    if tmpl.get("once_per_life") is not True:
        errors.append(f"{source_label} [{tid}]: once_per_life must be true")

    choices = tmpl.get("choices")
    if not isinstance(choices, list):
        errors.append(f"{source_label} [{tid}]: choices must be a list")
        choices = []

    has_glimpse_choice = False
    has_resonance_choice = False
    has_slip_choice = False
    uncond_count = 0

    for idx, ch in enumerate(choices):
        if not isinstance(ch, dict):
            errors.append(f"{source_label} [{tid}]: choice[{idx}] must be an object")
            continue
        sc = ch.get("show_conditions")
        if sc is None or (isinstance(sc, dict) and len(sc) == 0):
            uncond_count += 1
        sc_dict = sc if isinstance(sc, dict) else {}

        suc = ch.get("success")
        suc_fx = suc.get("effects", []) if isinstance(suc, dict) else []
        if not isinstance(suc_fx, list):
            suc_fx = []

        for fx in suc_fx:
            if not isinstance(fx, dict):
                continue
            ft = str(fx.get("type", ""))
            if (
                ft == "dao_glimpse"
                and isinstance(fx.get("preferred_ways"), list)
                and wid in fx.get("preferred_ways", [])
                and sc_dict.get("type") == "player_can_glimpse_way"
                and sc_dict.get("way_id") == wid
            ):
                has_glimpse_choice = True
            elif (
                ft == "tree_point"
                and int(fx.get("amount", 0)) >= 1
                and sc_dict.get("type") == "player_has_way"
                and sc_dict.get("way_id") == wid
            ):
                has_resonance_choice = True
            elif (
                ft == "treasure"
                and fx.get("treasure") == "dao_slip"
                and fx.get("way_id") == wid
            ):
                has_slip_choice = True

    if not has_glimpse_choice:
        errors.append(f"{source_label} [{tid}]: missing player_can_glimpse_way choice with dao_glimpse targeting '{wid}'")
    if not has_resonance_choice:
        errors.append(f"{source_label} [{tid}]: missing player_has_way choice with tree_point >= 1 for '{wid}'")
    if not has_slip_choice:
        errors.append(f"{source_label} [{tid}]: missing dao_slip treasure choice with way_id == '{wid}'")
    if uncond_count < 2:
        errors.append(f"{source_label} [{tid}]: must have >= 2 choices with empty show_conditions (got {uncond_count})")

    for loc_name, loc_map in (("l10n_vi", l10n_vi), ("l10n_en", l10n_en)):
        rec = loc_map.get(tid)
        if not isinstance(rec, dict):
            errors.append(f"{source_label} [{tid}]: missing {loc_name} record")
            continue
        for field in REQUIRED_L10N_FIELDS:
            val = rec.get(field)
            if not isinstance(val, str) or not val.strip():
                errors.append(f"{source_label} [{tid}]: {loc_name}.{field} must be a non-empty string")

    return errors


def _load_and_validate_fragments(
    fragment_paths: list[str],
) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]], dict[str, dict[str, Any]], list[str]]:
    merged_templates: dict[str, dict[str, Any]] = {}
    merged_vi: dict[str, dict[str, Any]] = {}
    merged_en: dict[str, dict[str, Any]] = {}

    seen_tmpl_src: dict[str, str] = {}
    seen_vi_src: dict[str, str] = {}
    seen_en_src: dict[str, str] = {}
    errors: list[str] = []

    for path in fragment_paths:
        rel = os.path.relpath(path, ROOT)
        try:
            doc = _load_json(path)
        except Exception as exc:
            errors.append(f"{rel}: failed to parse JSON: {exc}")
            continue

        if not isinstance(doc, dict):
            errors.append(f"{rel}: root must be a JSON object")
            continue

        templates = doc.get("templates")
        l10n_vi = doc.get("l10n_vi")
        l10n_en = doc.get("l10n_en")

        if not isinstance(templates, list):
            errors.append(f"{rel}: 'templates' must be a list")
            continue
        if not isinstance(l10n_vi, dict):
            errors.append(f"{rel}: 'l10n_vi' must be a dict")
            l10n_vi = {}
        if not isinstance(l10n_en, dict):
            errors.append(f"{rel}: 'l10n_en' must be a dict")
            l10n_en = {}

        for tmpl in templates:
            errors.extend(_validate_template(tmpl, l10n_vi, l10n_en, rel))
            if isinstance(tmpl, dict) and isinstance(tmpl.get("id"), str):
                tid = tmpl["id"]
                if tid in seen_tmpl_src:
                    errors.append(f"{rel} [{tid}]: duplicate template id (already in {seen_tmpl_src[tid]})")
                else:
                    seen_tmpl_src[tid] = rel
                    merged_templates[tid] = _nfc(tmpl)

        for tid, rec in l10n_vi.items():
            if tid in seen_vi_src:
                errors.append(f"{rel} [{tid}]: duplicate l10n_vi key (already in {seen_vi_src[tid]})")
            else:
                seen_vi_src[tid] = rel
                merged_vi[tid] = _nfc(rec)

        for tid, rec in l10n_en.items():
            if tid in seen_en_src:
                errors.append(f"{rel} [{tid}]: duplicate l10n_en key (already in {seen_en_src[tid]})")
            else:
                seen_en_src[tid] = rel
                merged_en[tid] = _nfc(rec)

    return merged_templates, merged_vi, merged_en, errors


def _plan_templates_merge(
    events_hooks_path: str,
    merged_templates: dict[str, dict[str, Any]],
) -> tuple[str, bool, int, int, int]:
    """Return (new_json_text, changed, existing_total, updated_count, added_count)."""
    with open(events_hooks_path, "r", encoding="utf-8") as fh:
        raw_text = fh.read()
    doc = json.loads(raw_text)
    existing_list: list[Any] = list(doc.get("templates", []))

    new_list: list[Any] = []
    seen_ids: set[str] = set()
    updated = 0

    for item in existing_list:
        if isinstance(item, dict) and isinstance(item.get("id"), str) and item["id"] in merged_templates:
            tid = item["id"]
            seen_ids.add(tid)
            replacement = merged_templates[tid]
            if _nfc(item) != replacement:
                updated += 1
            new_list.append(replacement)
        else:
            new_list.append(item)

    added = 0
    for tid in sorted(merged_templates.keys()):
        if tid not in seen_ids:
            new_list.append(merged_templates[tid])
            added += 1

    new_doc = dict(doc)
    new_doc["templates"] = new_list
    new_text = _dump_json(new_doc)
    changed = new_text != raw_text.replace("\r\n", "\n")
    return new_text, changed, len(new_list), updated, added


def _plan_l10n_merge(
    target_path: str,
    merged_records: dict[str, dict[str, Any]],
) -> tuple[str, bool, int, int, int]:
    """Return (new_json_text, changed, total_records, updated_count, added_count)."""
    with open(target_path, "r", encoding="utf-8") as fh:
        raw_text = fh.read()
    doc = json.loads(raw_text)
    existing_records: dict[str, Any] = dict(doc.get("records", {}))

    new_records: dict[str, Any] = {}
    updated = 0
    for key, val in existing_records.items():
        if key in merged_records:
            replacement = merged_records[key]
            if _nfc(val) != replacement:
                updated += 1
            new_records[key] = replacement
        else:
            new_records[key] = val

    added = 0
    for key in sorted(merged_records.keys()):
        if key not in new_records:
            new_records[key] = merged_records[key]
            added += 1

    new_doc = dict(doc)
    new_doc["records"] = new_records
    new_text = _dump_json(new_doc)
    changed = new_text != raw_text.replace("\r\n", "\n")
    return new_text, changed, len(new_records), updated, added


def run_merge(
    *,
    apply: bool,
    trials_dir: str,
    events_hooks_path: str,
    l10n_dir: str,
) -> int:
    fragment_paths = _discover_fragments(trials_dir)
    if not fragment_paths:
        print(f"FAIL: no wave*_trials.json files found in {trials_dir}", file=sys.stderr)
        return 1

    merged_templates, merged_vi, merged_en, errors = _load_and_validate_fragments(fragment_paths)
    if errors:
        print(f"FAIL: {len(errors)} validation error(s) across {len(fragment_paths)} fragment(s):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    eh_text, eh_changed, eh_total, eh_upd, eh_add = _plan_templates_merge(events_hooks_path, merged_templates)

    vi_path = os.path.join(l10n_dir, "vi", "events_hooks.json")
    en_path = os.path.join(l10n_dir, "en", "events_hooks.json")
    vi_text, vi_changed, vi_total, vi_upd, vi_add = _plan_l10n_merge(vi_path, merged_vi)
    en_text, en_changed, en_total, en_upd, en_add = _plan_l10n_merge(en_path, merged_en)

    if not apply:
        print(
            f"OK (CHECK): {len(fragment_paths)} fragment(s), {len(merged_templates)} trial template(s) validated "
            f"(0 errors, 0 duplicate IDs)."
        )
        print(
            f"  - {os.path.relpath(events_hooks_path, ROOT)}: "
            f"{'pending' if eh_changed else 'up to date'} (+{eh_add} new, ~{eh_upd} updated, total={eh_total})"
        )
        print(
            f"  - {os.path.relpath(vi_path, ROOT)}: "
            f"{'pending' if vi_changed else 'up to date'} (+{vi_add} new, ~{vi_upd} updated, total={vi_total})"
        )
        print(
            f"  - {os.path.relpath(en_path, ROOT)}: "
            f"{'pending' if en_changed else 'up to date'} (+{en_add} new, ~{en_upd} updated, total={en_total})"
        )
        return 0

    written: list[str] = []
    for path, text, changed, add, upd, total in (
        (events_hooks_path, eh_text, eh_changed, eh_add, eh_upd, eh_total),
        (vi_path, vi_text, vi_changed, vi_add, vi_upd, vi_total),
        (en_path, en_text, en_changed, en_add, en_upd, en_total),
    ):
        if changed:
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(text)
            written.append(f"{os.path.relpath(path, ROOT)} (+{add} new, ~{upd} updated, total={total})")

    if written:
        print(f"APPLIED ({len(fragment_paths)} fragment(s), {len(merged_templates)} trial template(s)):")
        for line in written:
            print(f"  - {line}")
    else:
        print(f"OK (APPLY): already up to date ({len(fragment_paths)} fragment(s), {len(merged_templates)} trial(s)).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate and deterministically merge Way trial fragments.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Validate fragments and report merge status without writing (default).")
    mode.add_argument("--apply", action="store_true", help="Merge validated trial fragments into events_hooks.json and l10n files.")
    parser.add_argument("--trials-dir", default=DEFAULT_TRIALS_DIR, help="Directory containing wave*_trials.json fragments.")
    parser.add_argument("--events-hooks", default=DEFAULT_EVENTS_HOOKS, help="Path to assets/data/events_hooks.json.")
    parser.add_argument("--l10n-dir", default=DEFAULT_L10N_DIR, help="Path to assets/data/l10n directory.")
    args = parser.parse_args(argv)

    return run_merge(
        apply=bool(args.apply),
        trials_dir=args.trials_dir,
        events_hooks_path=args.events_hooks,
        l10n_dir=args.l10n_dir,
    )


if __name__ == "__main__":
    raise SystemExit(main())
