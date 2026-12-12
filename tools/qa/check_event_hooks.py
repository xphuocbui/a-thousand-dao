#!/usr/bin/env python3
"""Static CI guard: every authored event hook has a live emitter (FP-01).

Collects every distinct hook name authored in
  - assets/data/events_hooks.json   (templates[].hook, string or list, plus templates[].hooks)
  - assets/data/events_stories.json (stories[].start.hook where start.mode == "hook")
and fails when any of them is never raised from src/gameplay/ through
``raise_hook("<hook>"`` / ``_raise_event_hook("<hook>"`` / ``raise_event_hook("<hook>"``
(whitespace and line breaks between the paren and the literal are allowed).

Registry keys in events_hooks.json ``hooks`` are reported too. A registry key is allowed without an emitter only
when it is listed in DEDICATED_HOOKS below (legacy templates dispatched by a dedicated generator, never by
raise_hook) and no events_hooks.json template or story uses it.

Exit code 0 = no orphaned hooks; 1 = orphans found or data unreadable.

Usage:  python -I tools/qa/check_event_hooks.py [--root <repo root>] [--verbose]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

# Hooks served by dedicated generators instead of EventEngine.raise_hook. Each needs a reason.
DEDICATED_HOOKS = {
    "interaction": (
        "legacy events_templates.json records (provoke_duel, threat_ambush, loan_collection) fired by forced "
        "template id from InteractionService via EventTemplateSource.generate_for_npc"
    ),
}

EMIT_RE = re.compile(r"""\b_?raise_(?:event_)?hook\(\s*["']([A-Za-z0-9_:]+)["']""")


def _hooks_of_template(t: dict) -> list[str]:
    out: list[str] = []
    hk = t.get("hook")
    if isinstance(hk, str) and hk:
        out.append(hk)
    elif isinstance(hk, list):
        out.extend(str(h) for h in hk if str(h))
    for h in t.get("hooks", []) or []:
        if str(h):
            out.append(str(h))
    return out


def collect_authored(root: Path) -> tuple[dict[str, list[str]], list[str]]:
    """Returns ({hook: [where...]}, registry_keys)."""
    hooks_doc = json.loads((root / "assets/data/events_hooks.json").read_text(encoding="utf-8"))
    stories_doc = json.loads((root / "assets/data/events_stories.json").read_text(encoding="utf-8"))
    used: dict[str, list[str]] = {}
    for t in hooks_doc.get("templates", []):
        if isinstance(t, dict):
            for h in _hooks_of_template(t):
                used.setdefault(h, []).append("events_hooks:%s" % t.get("id", "?"))
    for st in stories_doc.get("stories", []):
        if not isinstance(st, dict):
            continue
        start = st.get("start", {}) or {}
        if start.get("mode") == "hook" and str(start.get("hook", "")):
            used.setdefault(str(start["hook"]), []).append("events_stories:%s" % st.get("id", "?"))
    return used, sorted(str(k) for k in (hooks_doc.get("hooks", {}) or {}).keys())


def collect_emitters(root: Path) -> dict[str, list[str]]:
    """Returns {hook: [file:line...]} for literal hook raises under src/gameplay/."""
    out: dict[str, list[str]] = {}
    for gd in sorted((root / "src/gameplay").rglob("*.gd")):
        text = gd.read_text(encoding="utf-8")
        for m in EMIT_RE.finditer(text):
            line = text.count("\n", 0, m.start()) + 1
            out.setdefault(m.group(1), []).append("%s:%d" % (gd.relative_to(root).as_posix(), line))
    return out


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[2]))
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args(argv)
    root = Path(args.root)
    try:
        used, registry = collect_authored(root)
    except (OSError, ValueError) as e:
        print("ERROR: cannot read event data: %s" % e)
        return 1
    emitters = collect_emitters(root)
    errors: list[str] = []
    for hook in sorted(used):
        if hook not in emitters:
            refs = used[hook]
            errors.append(
                "ORPHAN hook '%s': %d authored record(s) (e.g. %s) but no raise_hook emitter in src/gameplay/"
                % (hook, len(refs), ", ".join(refs[:3]))
            )
    for key in registry:
        if key in emitters or key in used:
            continue
        if key in DEDICATED_HOOKS:
            if args.verbose:
                print("OK   registry '%s' dedicated: %s" % (key, DEDICATED_HOOKS[key]))
            continue
        errors.append("ORPHAN registry hook '%s' in events_hooks.json has no emitter" % key)
    for key in sorted(DEDICATED_HOOKS):
        if key in used:
            errors.append(
                "DEDICATED hook '%s' is used by %d events_hooks/story record(s) (e.g. %s) but raise_hook never "
                "draws it; re-tag them or add an emitter" % (key, len(used[key]), ", ".join(used[key][:3]))
            )
    if args.verbose:
        for hook in sorted(used):
            print(
                "OK   %-20s %4d record(s)  emitter: %s"
                % (hook, len(used[hook]), ", ".join(emitters.get(hook, ["-"])[:2]))
            )
    for e in errors:
        print(e)
    n_records = sum(len(v) for v in used.values())
    print(
        "check_event_hooks: %d hook(s), %d authored record(s), %d orphaned"
        % (len(used), n_records, len(errors))
    )
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
