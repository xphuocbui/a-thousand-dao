#!/usr/bin/env python3
"""Static CI guard: every world-scope flag referenced by scripted world events or dialogue has a live setter (FP-59).

Collects every live world-scope flag setter from:
  - assets/data/world_scripted_events.json (branches[].mutations.set_world_flags)
  - assets/data/cast_life_events.json      (set_world_flags / world_flags / set_flag scope=="world")
  - assets/data/*.json                     (effects with type=="set_flag" & scope=="world", or type=="set_world_flag")
  - src/**/*.gd                            (set_world_flag(..., "<flag>") / set_flag(..., "world", "<flag>"))

Then validates that:
  1. Every flag in world_scripted_events.json branches[].requires_flags and branches[].forbidden_flags has a live setter.
  2. No event in world_scripted_events.json has duplicate identical requires_flags across sibling branches.
  3. Every event in world_scripted_events.json has at least one fallback branch (empty requires_flags).
  4. Every world flag referenced by npc_dialogue_lines.json (world_flag_lines / regional_rumours) has a live setter.

Exit code 0 = all world flags valid; 1 = unset flags or structural errors found.

Usage:  python -I tools/qa/check_world_flags.py [--root <repo root>] [--verbose]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

GD_SET_WORLD_RE = re.compile(r"""\bset_world_flag\(\s*[^,]+,\s*["']([A-Za-z0-9_:\-]+)["']""")
GD_SET_FLAG_WORLD_RE = re.compile(
    r"""\bset_flag\(\s*[^,]+,\s*["']world["']\s*,\s*["']([A-Za-z0-9_:\-]+)["']"""
)


def _walk_json_setters(obj: object, source: str, out: dict[str, list[str]], ctx: str = "") -> None:
    if isinstance(obj, dict):
        cur = str(obj.get("id", ctx)) if obj.get("id") else ctx
        if obj.get("type") in ("set_flag", "set_world_flag") and obj.get("flag"):
            sc = str(obj.get("scope", ""))
            if sc == "world" or obj.get("type") == "set_world_flag":
                out.setdefault(str(obj["flag"]).strip(), []).append("%s:%s" % (source, cur))
        for k in ("set_world_flags", "world_flags_set"):
            v = obj.get(k)
            if isinstance(v, list):
                for item in v:
                    if isinstance(item, str) and item.strip():
                        out.setdefault(item.strip(), []).append("%s:%s" % (source, cur))
        for v in obj.values():
            _walk_json_setters(v, source, out, cur)
    elif isinstance(obj, list):
        for item in obj:
            _walk_json_setters(item, source, out, ctx)


def collect_setters(root: Path) -> dict[str, list[str]]:
    """Returns {flag_name: [where...]} for every live world-scope flag setter."""
    setters: dict[str, list[str]] = {}
    data_dir = root / "assets/data"
    for jf in sorted(data_dir.glob("*.json")):
        try:
            doc = json.loads(jf.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        _walk_json_setters(doc, jf.name, setters)
    for gd in sorted((root / "src").rglob("*.gd")):
        text = gd.read_text(encoding="utf-8")
        rel = gd.relative_to(root).as_posix()
        for rx in (GD_SET_WORLD_RE, GD_SET_FLAG_WORLD_RE):
            for m in rx.finditer(text):
                line = text.count("\n", 0, m.start()) + 1
                setters.setdefault(m.group(1), []).append("%s:%d" % (rel, line))
    return setters


def check_scripted_events(root: Path, setters: dict[str, list[str]]) -> tuple[int, int, list[str]]:
    wse_path = root / "assets/data/world_scripted_events.json"
    doc = json.loads(wse_path.read_text(encoding="utf-8"))
    events = doc.get("events", [])
    errors: list[str] = []
    checked_refs = 0
    for ev in events:
        if not isinstance(ev, dict):
            continue
        eid = str(ev.get("id", "?"))
        branches = ev.get("branches", []) or []
        seen_req_sets: set[tuple[bool, tuple[str, ...]]] = set()
        has_fallback = False
        for bi, br in enumerate(branches):
            if not isinstance(br, dict):
                continue
            bid = str(br.get("branch_id", bi))
            reqs = [str(f).strip() for f in (br.get("requires_flags") or []) if str(f).strip()]
            forbs = [str(f).strip() for f in (br.get("forbidden_flags") or []) if str(f).strip()]
            if not reqs:
                has_fallback = True
            else:
                key = (bool(br.get("pact_fallback", False)), tuple(sorted(reqs)))
                if key in seen_req_sets:
                    errors.append(
                        "DUPLICATE requires_flags in %s branch '%s': %s" % (eid, bid, list(key[1]))
                    )
                seen_req_sets.add(key)
            for fl in reqs:
                checked_refs += 1
                if fl not in setters:
                    errors.append("UNSET requires_flags '%s' in %s branch '%s'" % (fl, eid, bid))
            for fl in forbs:
                checked_refs += 1
                if fl not in setters:
                    errors.append("UNSET forbidden_flags '%s' in %s branch '%s'" % (fl, eid, bid))
        if branches and not has_fallback:
            errors.append("NO FALLBACK branch (empty requires_flags) in %s" % eid)
    return len(events), checked_refs, errors


def check_dialogue_world_flags(root: Path, setters: dict[str, list[str]]) -> tuple[int, list[str]]:
    dl_path = root / "assets/data/npc_dialogue_lines.json"
    if not dl_path.exists():
        return 0, []
    doc = json.loads(dl_path.read_text(encoding="utf-8"))
    errors: list[str] = []
    checked = 0

    def _check_entry_flags(section: str, entry: dict, single_keys: tuple[str, ...]) -> None:
        nonlocal checked
        eid = entry.get("id", "?")
        for list_key in ("requires_flags", "forbidden_flags"):
            for raw_fl in entry.get(list_key) or []:
                fl = str(raw_fl).strip()
                if not fl:
                    continue
                checked += 1
                if fl not in setters:
                    errors.append(
                        "UNSET %s %s '%s' (id=%s) in npc_dialogue_lines.json"
                        % (section, list_key, fl, eid)
                    )
        for key in single_keys:
            fl = str(entry.get(key, "")).strip()
            if fl:
                checked += 1
                if fl not in setters:
                    errors.append(
                        "UNSET %s flag '%s' (id=%s) in npc_dialogue_lines.json"
                        % (section, fl, eid)
                    )

    wf_lines = doc.get("world_flag_lines", {})
    if isinstance(wf_lines, dict):
        for fl in wf_lines.keys():
            if not isinstance(fl, str) or not fl or fl.startswith("_"):
                continue
            checked += 1
            if fl not in setters:
                errors.append("UNSET world_flag_lines key '%s' in npc_dialogue_lines.json" % fl)
    elif isinstance(wf_lines, list):
        for entry in wf_lines:
            if isinstance(entry, dict):
                _check_entry_flags("world_flag_lines", entry, ("flag", "world_flag"))
    for entry in doc.get("regional_rumours", []) or []:
        if isinstance(entry, dict):
            _check_entry_flags("regional_rumours", entry, ("requires_world_flag", "world_flag", "flag"))
    return checked, errors


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)
    root = Path(args.root)
    try:
        setters = collect_setters(root)
        n_events, n_wse_refs, wse_errors = check_scripted_events(root, setters)
        n_dl_refs, dl_errors = check_dialogue_world_flags(root, setters)
    except (OSError, ValueError) as exc:
        print("ERROR: cannot read world flag data: %s" % exc)
        return 1
    errors = wse_errors + dl_errors
    if args.verbose:
        print("Live world-scope flag setters: %d" % len(setters))
        print("Checked %d world_scripted_events (%d flag refs), %d dialogue flag refs" % (n_events, n_wse_refs, n_dl_refs))
    for err in errors:
        print(err)
    print(
        "check_world_flags: %d setter(s), %d scripted event(s), %d flag ref(s), %d error(s)"
        % (len(setters), n_events, n_wse_refs + n_dl_refs, len(errors))
    )
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
