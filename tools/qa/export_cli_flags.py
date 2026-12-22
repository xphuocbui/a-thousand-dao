#!/usr/bin/env python3
"""Scan `src/**/*.gd`, `tools/**/*.gd`, and `tests/performance/**/*.gd` for custom CLI flags and generate/verify `docs/cli-flags.md`.

Deterministically extracts every custom `--flag` parsed across the Godot runtime,
debug terminal, screenshot/UI harnesses, balance/autoplay scripts, native/perf
benchmarks, and QA/soak tools.

Usage:
  python -I tools/qa/export_cli_flags.py --write          # regenerate docs/cli-flags.md
  python -I tools/qa/export_cli_flags.py --check          # exit 0 if up to date, 1 if stale
  python -I tools/qa/export_cli_flags.py --json           # print structured JSON inventory
"""

from __future__ import annotations

import argparse
import dataclasses
import json
import re
import sys
from pathlib import Path

CATEGORY_ORDER: tuple[str, ...] = (
    "Debug Terminal",
    "Runtime, World, Seed & Locale",
    "Screenshot & UI Capture",
    "Native Backend & Performance",
    "Balance, Autoplay & Simulation",
    "QA, Fuzzing & Soak Harness",
)

# Regex patterns for GDScript CLI flag parsing contexts (evaluated on comment-stripped code).
_FLAG_TOKEN = r"--[a-zA-Z0-9][a-zA-Z0-9_-]*"

_RE_FUNC_DEF = re.compile(r"^\s*(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
_RE_BEGINS_WITH = re.compile(rf"""\.begins_with\(\s*["']({_FLAG_TOKEN})(=?)["']\s*\)""")
_RE_HAS_OR_FIND = re.compile(rf"""\.(?:has|find)\(\s*["']({_FLAG_TOKEN})(=?)["']\s*\)""")
_RE_EQ_RIGHT = re.compile(rf"""[!=]=\s*["']({_FLAG_TOKEN})(=?)["']""")
_RE_EQ_LEFT = re.compile(rf"""["']({_FLAG_TOKEN})(=?)["']\s*[!=]=""")
_RE_IN_LIST = re.compile(r"""\bin\s*\[([^\]]+)\]""")
_RE_LIST_ITEM = re.compile(rf"""["']({_FLAG_TOKEN})(=?)["']""")
_RE_HELPER_CALL = re.compile(
    rf"""\b([A-Za-z0-9_]*?(?:arg|flag|opt)[A-Za-z0-9_]*)\(\s*(?:[^,)"']+\s*,\s*)?["']({_FLAG_TOKEN})(=?)["'](?:\s*,\s*([^)]+))?\)""",
    re.IGNORECASE,
)
_RE_HELPER_VAR_CALL = re.compile(
    r"""\b([A-Za-z0-9_]*?(?:list_arg|scalar_arg|arg_val|arg_value|arg|flag|opt)[A-Za-z0-9_]*)\(\s*(?:[^,)"']+\s*,\s*)?([A-Za-z_][A-Za-z0-9_]*)(?:\s*,\s*([^)]+))?\)""",
    re.IGNORECASE,
)
_RE_VAR_ASSIGN = re.compile(r"""^\s*var\s+([A-Za-z_][A-Za-z0-9_]*)\b[^=]*=(.+)$""")
_RE_TRIM_PREFIX_EQ = re.compile(r"""\.trim_prefix\(\s*["']--["']\s*\)\.split\(\s*["']=["']""")
_RE_EQ_SPLIT_IN_FUNC = re.compile(r"""\.(?:find|split)\(\s*["']=["']""")
_RE_DICT_ASSIGN_KEY = re.compile(r"""^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\[\s*[A-Za-z_][A-Za-z0-9_]*\s*\[\s*0\s*\]\s*\]\s*=""")
_RE_DICT_GET = re.compile(r"""\b([A-Za-z_][A-Za-z0-9_]*)\.get\(\s*["']([a-zA-Z0-9][a-zA-Z0-9_-]*)["'](?:\s*,\s*([^)]+))?\)""")
_RE_CONST_FLAG = re.compile(
    rf"""^\s*const\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*String\s*)?:?=\s*["']({_FLAG_TOKEN})(=?)["']"""
)
_RE_MATCH_ARM = re.compile(r"""^\s*(["']--[^:]+):\s*$""")
_RE_HEADER_FLAG_DOC = re.compile(rf"""^\s*#+\s*({_FLAG_TOKEN})(?:[\s=](.+))?$""")
_RE_SIMPLE_DEFAULT = re.compile(r"""^(?:"([^"]*)"|'([^']*)'|(-?\d+(?:\.\d+)?)|true|false)$""")

# Godot engine flags passed when spawning child Godot processes (not user-level parsed flags).
_ENGINE_SPAWN_FLAGS: frozenset[str] = frozenset(
    {
        "--headless",
        "--path",
        "--script",
        "--quiet",
        "--no-header",
        "--export-release",
        "--export-debug",
        "--import",
        "--remote-debug",
    }
)


@dataclasses.dataclass(frozen=True)
class FlagOccurrence:
    """Single parsed CLI flag site in a GDScript file."""

    flag: str
    file: str
    line: int
    function: str
    takes_value: bool
    equals_form: bool
    default: str
    description: str


@dataclasses.dataclass(frozen=True)
class FlagRecord:
    """Aggregated record for one unique CLI flag across the repository."""

    flag: str
    category: str
    takes_value: bool
    equals_form: bool
    defaults: tuple[str, ...]
    description: str
    occurrences: tuple[FlagOccurrence, ...]


def _split_code_and_comment(line: str) -> tuple[str, str]:
    """Splits one GDScript line into (code, comment) respecting single/double quotes."""
    in_quote: str = ""
    escaped: bool = False
    for idx, ch in enumerate(line):
        if in_quote:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == in_quote:
                in_quote = ""
        else:
            if ch in ("'", '"'):
                in_quote = ch
            elif ch == "#":
                return line[:idx], line[idx + 1 :].strip()
    return line, ""


def _clean_comment(raw: str) -> str:
    txt = raw.lstrip("#").strip()
    # Collapse internal whitespace and escape pipes for Markdown tables.
    return re.sub(r"\s+", " ", txt)


def _extract_header_docs(lines: list[str]) -> dict[str, str]:
    """Extracts `--flag ...` documentation lines from the top comment block of a script."""
    docs: dict[str, str] = {}
    in_header = True
    for line in lines[:80]:
        stripped = line.strip()
        if stripped == "" or stripped.startswith(("extends ", "class_name ", "@tool")):
            continue
        if not stripped.startswith("#"):
            if in_header and docs:
                break
            in_header = False
            continue
        m = _RE_HEADER_FLAG_DOC.match(stripped)
        if m:
            flag = m.group(1)
            rest = (m.group(2) or "").strip()
            # Skip shell command continuations / raw example invocations rather than prose descriptions.
            if (
                not rest
                or rest.startswith("[")
                or rest.endswith("\\")
                or re.search(r"(?:^|\s)--[a-zA-Z0-9]", rest)
                or rest.startswith(("res://", "user://", "production/", "reports/", "build/"))
                or re.match(r"^[0-9,xX\.\-]+$", rest)
            ):
                continue
            if flag not in docs:
                docs[flag] = _clean_comment(rest)
    return docs


def _preceding_comment(lines: list[str], line_idx: int) -> str:
    """Returns the closest contiguous comment block directly above 0-indexed `line_idx`."""
    collected: list[str] = []
    cur = line_idx - 1
    while cur >= 0 and len(collected) < 2:
        s = lines[cur].strip()
        if not s.startswith("#"):
            break
        cleaned = _clean_comment(s)
        if not cleaned or cleaned.startswith("---") or cleaned.startswith("==="):
            break
        # Ignore usage examples or Godot CLI invocations as descriptions if too noisy.
        collected.append(cleaned)
        cur -= 1
    if not collected:
        return ""
    collected.reverse()
    return " ".join(collected)


def _extract_default(raw_expr: str | None) -> str:
    if not raw_expr:
        return ""
    expr = raw_expr.strip()
    # Strip trailing arguments if any.
    if "," in expr and not (expr.startswith('"') or expr.startswith("'")):
        expr = expr.split(",", 1)[0].strip()
    m = _RE_SIMPLE_DEFAULT.match(expr)
    if not m:
        return ""
    if m.group(1) is not None:
        return f'"{m.group(1)}"' if m.group(1) != "" else '""'
    if m.group(2) is not None:
        return f'"{m.group(2)}"' if m.group(2) != "" else '""'
    if m.group(3) is not None:
        return m.group(3)
    return expr


def _looks_like_next_arg_value(lines: list[str], line_idx: int) -> bool:
    """Heuristic: checks the next 4 lines for `args[i + 1]` / `idx + 1` value consumption."""
    window = "\n".join(lines[line_idx : min(len(lines), line_idx + 5)])
    return bool(re.search(r"\[\s*[A-Za-z_][A-Za-z0-9_]*\s*\+\s*1\s*\]", window))


def _match_arm_uses_value(lines: list[str], line_idx: int) -> bool:
    """Checks the body of a `match` arm for `val` usage (excluding `_parse_bool_flag` boolean toggles)."""
    body_lines: list[str] = []
    for j in range(line_idx + 1, min(len(lines), line_idx + 5)):
        s = lines[j].strip()
        if s.endswith(":") and (s.startswith('"') or s.startswith("'") or s.startswith("_")):
            break
        body_lines.append(s)
    body = "\n".join(body_lines)
    if "_parse_bool_flag" in body:
        return False
    return bool(re.search(r"\bval\b", body)) or _looks_like_next_arg_value(lines, line_idx)


def extract_flags_from_source(text: str, rel_path: str) -> list[FlagOccurrence]:
    """Extracts all parsed CLI flag occurrences from one GDScript source string."""
    lines = text.splitlines()
    header_docs = _extract_header_docs(lines)
    current_func = "<module>"
    func_splits_eq = False
    func_flag_vars: dict[str, list[str]] = {}
    func_trim_eq_dicts: set[str] = set()
    func_has_trim_eq = False
    results: list[FlagOccurrence] = []
    seen_on_line: set[tuple[int, str]] = set()

    def _upgrade_flag_in_func(flag: str, takes_value: bool, equals_form: bool, default: str) -> bool:
        updated = False
        for idx, prev in enumerate(results):
            if prev.function == current_func and prev.flag == flag:
                results[idx] = FlagOccurrence(
                    flag=prev.flag,
                    file=prev.file,
                    line=prev.line,
                    function=prev.function,
                    takes_value=prev.takes_value or takes_value,
                    equals_form=prev.equals_form or equals_form,
                    default=prev.default or default,
                    description=prev.description,
                )
                updated = True
        return updated

    def _add(
        lineno: int,
        flag: str,
        takes_value: bool,
        equals_form: bool,
        default: str,
        inline_comment: str,
        line_idx: int,
    ) -> None:
        if flag in _ENGINE_SPAWN_FLAGS:
            return
        key = (lineno, flag)
        if key in seen_on_line:
            # Upgrade takes_value / equals_form / default if a second pattern on the same line adds info.
            for idx, prev in enumerate(results):
                if prev.line == lineno and prev.flag == flag:
                    results[idx] = FlagOccurrence(
                        flag=prev.flag,
                        file=prev.file,
                        line=prev.line,
                        function=prev.function,
                        takes_value=prev.takes_value or takes_value,
                        equals_form=prev.equals_form or equals_form,
                        default=prev.default or default,
                        description=prev.description,
                    )
                    return
            return
        seen_on_line.add(key)
        desc = header_docs.get(flag, "")
        if not desc and inline_comment:
            desc = _clean_comment(inline_comment)
        if not desc:
            desc = _preceding_comment(lines, line_idx)
        results.append(
            FlagOccurrence(
                flag=flag,
                file=rel_path,
                line=lineno,
                function=current_func,
                takes_value=takes_value,
                equals_form=equals_form,
                default=default,
                description=desc,
            )
        )

    for line_idx, raw_line in enumerate(lines):
        lineno = line_idx + 1
        code, comment = _split_code_and_comment(raw_line)
        fm = _RE_FUNC_DEF.match(code)
        if fm:
            current_func = fm.group(1)
            func_splits_eq = False
            func_flag_vars = {}
            func_trim_eq_dicts = set()
            func_has_trim_eq = False
            continue

        if _RE_EQ_SPLIT_IN_FUNC.search(code):
            func_splits_eq = True
        if _RE_TRIM_PREFIX_EQ.search(code):
            func_has_trim_eq = True
        if func_has_trim_eq:
            dm = _RE_DICT_ASSIGN_KEY.match(code)
            if dm:
                func_trim_eq_dicts.add(dm.group(1))
            if func_trim_eq_dicts:
                for gm in _RE_DICT_GET.finditer(code):
                    dict_name, key_name, def_expr = gm.group(1), gm.group(2), gm.group(3)
                    if dict_name in func_trim_eq_dicts:
                        _add(lineno, f"--{key_name}", True, True, _extract_default(def_expr), comment, line_idx)

        # Resolve variable-indirected flag helpers (e.g. `var origins_flag = "--origins" if ... else "--origin"` + `_list_arg(args, origins_flag, ...)`).
        if func_flag_vars:
            for vm in _RE_HELPER_VAR_CALL.finditer(code):
                helper_name, var_name, default_expr = vm.group(1), vm.group(2), vm.group(3)
                if var_name not in func_flag_vars:
                    continue
                is_bool_helper = "has_flag" in helper_name.lower() or helper_name.lower().startswith("has_")
                if not is_bool_helper:
                    def_val = _extract_default(default_expr)
                    for bound_flag in func_flag_vars[var_name]:
                        if not _upgrade_flag_in_func(bound_flag, True, False, def_val):
                            _add(lineno, bound_flag, True, False, def_val, comment, line_idx)

        if "--" not in code:
            continue
        # Skip pure error/print strings that are not comparing or calling flag helpers.
        stripped = code.strip()
        if stripped.startswith(("printerr(", "print(", "push_error(", "push_warning(")):
            continue

        # Track local string variables holding CLI flag names (e.g. `var seeds_flag = "--seeds" if ... else "--seed"`).
        vam = _RE_VAR_ASSIGN.match(code)
        if vam:
            vname, rhs = vam.group(1), vam.group(2)
            rhs_flags = [m.group(1) for m in _RE_LIST_ITEM.finditer(rhs)]
            if rhs_flags:
                func_flag_vars[vname] = list(dict.fromkeys(rhs_flags))

        # 1. Constant flag definitions (e.g. const CLI_ARG_PREFIX := "--fight-backend=")
        cm = _RE_CONST_FLAG.match(code)
        if cm:
            const_name, flag, eq = cm.group(1), cm.group(2), cm.group(3)
            if any(tok in const_name.upper() for tok in ("FLAG", "ARG", "OPT", "CLI", "PREFIX")):
                _add(lineno, flag, bool(eq), bool(eq), "", comment, line_idx)
                continue

        # 2. Match arm literals (e.g. "--quick": or "--foo", "--bar":)
        mm = _RE_MATCH_ARM.match(code)
        if mm:
            arm_expr = mm.group(1)
            next_val = _match_arm_uses_value(lines, line_idx)
            eq_form = func_splits_eq and next_val
            for item in _RE_LIST_ITEM.finditer(arm_expr):
                flag, eq = item.group(1), item.group(2)
                _add(lineno, flag, bool(eq) or next_val, bool(eq) or eq_form, "", comment, line_idx)
            continue

        # 3. Helper calls: _arg(args, "--seed", "0"), _arg_value("--res=", "1080"), _has_flag("--foo"), etc.
        for m in _RE_HELPER_CALL.finditer(code):
            helper_name, flag, eq, default_expr = m.group(1), m.group(2), m.group(3), m.group(4)
            is_bool_helper = "has_flag" in helper_name.lower() or helper_name.lower().startswith("has_")
            takes_val = (not is_bool_helper) or bool(eq)
            default_val = "" if is_bool_helper else _extract_default(default_expr)
            _add(lineno, flag, takes_val, bool(eq), default_val, comment, line_idx)

        # 4. .begins_with("--foo=")
        for m in _RE_BEGINS_WITH.finditer(code):
            flag, eq = m.group(1), m.group(2)
            _add(lineno, flag, True, bool(eq), "", comment, line_idx)

        # 5. .has("--foo") / .find("--foo")
        for m in _RE_HAS_OR_FIND.finditer(code):
            flag, eq = m.group(1), m.group(2)
            is_find = ".find(" in m.group(0)
            takes_val = bool(eq) or (is_find and _looks_like_next_arg_value(lines, line_idx))
            _add(lineno, flag, takes_val, bool(eq), "", comment, line_idx)

        # 6. Equality comparisons: a == "--foo" / "--foo" == a
        for rx in (_RE_EQ_RIGHT, _RE_EQ_LEFT):
            for m in rx.finditer(code):
                flag, eq = m.group(1), m.group(2)
                takes_val = bool(eq) or _looks_like_next_arg_value(lines, line_idx)
                _add(lineno, flag, takes_val, bool(eq), "", comment, line_idx)

        # 7. Membership lists: a in ["--json", "--stay-open", ...]
        for m in _RE_IN_LIST.finditer(code):
            for item in _RE_LIST_ITEM.finditer(m.group(1)):
                flag, eq = item.group(1), item.group(2)
                _add(lineno, flag, bool(eq), bool(eq), "", comment, line_idx)

    return results


def _file_category(rel_path: str) -> str:
    p = rel_path.replace("\\", "/")
    if p.startswith("src/debug_terminal/"):
        return "Debug Terminal"
    if (
        p.startswith("src/ui/greybox/map_shot_harness.gd")
        or p.startswith("src/ui/fight/")
        or p.startswith("src/ui/windows/")
        or p.startswith("tools/qa/capture_")
        or p.startswith("tools/asset-pipeline/ui/")
    ):
        return "Screenshot & UI Capture"
    if p.startswith("src/gameplay/combat/") or p.startswith("tools/perf/") or p.startswith("tests/performance/"):
        return "Native Backend & Performance"
    if p.startswith("tools/balance/") or p.startswith("tools/design/"):
        return "Balance, Autoplay & Simulation"
    if p.startswith("tools/qa/"):
        return "QA, Fuzzing & Soak Harness"
    return "Runtime, World, Seed & Locale"


def categorize_flag(flag: str, occurrences: list[FlagOccurrence]) -> str:
    """Assigns a deterministic primary category for a CLI flag from its usage sites."""
    cats = {_file_category(o.file) for o in occurrences}
    # Shared core runtime flags stay under Runtime even if capture scripts also read them.
    if "Runtime, World, Seed & Locale" in cats and flag in (
        "--seed",
        "--data-dir",
        "--locale",
        "--dev-locales",
        "--demo",
        "--windowed-run",
        "--windowed",
        "--achievements-file",
        "--codex-file",
        "--observer-journal-file",
        "--fresh-world",
        "--world-cache",
        "--ratings-off",
        "--ratings-on",
        "--ui-scale",
        "--world-ticker-profile",
    ):
        return "Runtime, World, Seed & Locale"
    if "Screenshot & UI Capture" in cats and (
        "shot" in flag or "fixture" in flag or flag in ("--res", "--reduced-motion", "--cb", "--crowded")
    ):
        return "Screenshot & UI Capture"
    for cat in CATEGORY_ORDER:
        if cat in cats:
            return cat
    return CATEGORY_ORDER[0]


def _pick_best_description(occurrences: list[FlagOccurrence]) -> str:
    candidates = [o.description for o in occurrences if o.description]
    if not candidates:
        return ""
    # Prefer informative non-trivial descriptions, deterministically picking first from sorted occurrences.
    for desc in candidates:
        if len(desc) >= 12:
            return desc
    return candidates[0]


def scan_repository(root: Path, scan_dirs: tuple[str, ...] = ("src", "tools", "tests/performance")) -> list[FlagRecord]:
    """Scans all `.gd` files under `scan_dirs` and returns sorted aggregated `FlagRecord`s."""
    by_flag: dict[str, list[FlagOccurrence]] = {}
    for d in scan_dirs:
        base = root / d
        if not base.exists():
            continue
        for gd_path in sorted(base.rglob("*.gd")):
            rel = gd_path.relative_to(root).as_posix()
            text = gd_path.read_text(encoding="utf-8", errors="replace")
            for occ in extract_flags_from_source(text, rel):
                by_flag.setdefault(occ.flag, []).append(occ)

    records: list[FlagRecord] = []
    for flag in sorted(by_flag):
        occs = sorted(by_flag[flag], key=lambda o: (o.file, o.line))
        # Deduplicate repeated hits within the same file (keep earliest line per file, preserving takes_value/default).
        by_file: dict[str, FlagOccurrence] = {}
        for o in occs:
            if o.file not in by_file:
                by_file[o.file] = o
            else:
                prev = by_file[o.file]
                by_file[o.file] = FlagOccurrence(
                    flag=prev.flag,
                    file=prev.file,
                    line=prev.line,
                    function=prev.function,
                    takes_value=prev.takes_value or o.takes_value,
                    equals_form=prev.equals_form or o.equals_form,
                    default=prev.default or o.default,
                    description=prev.description or o.description,
                )
        deduped = sorted(by_file.values(), key=lambda o: (o.file, o.line))
        takes_value = any(o.takes_value for o in occs)
        equals_form = any(o.equals_form for o in occs)
        defaults = tuple(sorted({o.default for o in occs if o.default != ""}))
        category = categorize_flag(flag, deduped)
        desc = _pick_best_description(deduped)
        records.append(
            FlagRecord(
                flag=flag,
                category=category,
                takes_value=takes_value,
                equals_form=equals_form,
                defaults=defaults,
                description=desc,
                occurrences=tuple(deduped),
            )
        )
    return records


def _md_escape(text: str) -> str:
    return text.replace("|", "\\|").replace("\n", " ").strip()


def _format_form(rec: FlagRecord) -> str:
    if rec.equals_form and rec.takes_value:
        return f"`{rec.flag}=<val>` / `{rec.flag} <val>`"
    if rec.takes_value:
        return f"`{rec.flag} <val>`"
    return f"`{rec.flag}`"


def render_markdown(records: list[FlagRecord]) -> str:
    """Renders a deterministic Markdown CLI flags reference from `records`."""
    by_cat: dict[str, list[FlagRecord]] = {cat: [] for cat in CATEGORY_ORDER}
    for rec in records:
        by_cat.setdefault(rec.category, []).append(rec)

    unique_files = sorted({o.file for r in records for o in r.occurrences})
    lines: list[str] = [
        "# CLI, Runtime, Screenshot & Test Flags Reference",
        "",
        "<!-- AUTO-GENERATED by `python -I tools/qa/export_cli_flags.py --write`. Do not edit by hand. -->",
        "",
        "Complete inventory of custom user CLI flags parsed in `src/**/*.gd`, `tools/**/*.gd`, and `tests/performance/**/*.gd`.",
        "Pass user flags to Godot after the `--` separator:",
        "",
        "```bash",
        "C:/Godot/Godot_v4.7.1-stable_win64_console.exe --headless --no-header --path . \\",
        "  -s res://src/debug_terminal/terminal_main.gd -- --json --no-llm --commands \"new quick Hero 42; status\"",
        "```",
        "",
        f"- **Total custom flags**: {len(records)}",
        f"- **Source files parsing flags**: {len(unique_files)}",
        "- **Verify freshness**: `python -I tools/qa/export_cli_flags.py --check`",
        "- **Regenerate**: `python -I tools/qa/export_cli_flags.py --write`",
        "",
        "## Categories",
        "",
        "| Category | Flags |",
        "|---|---:|",
    ]
    for cat in CATEGORY_ORDER:
        cat_recs = by_cat.get(cat, [])
        if not cat_recs:
            continue
        anchor = re.sub(r"[^a-z0-9\- ]", "", cat.lower()).replace(" ", "-")
        lines.append(f"| [{cat}](#{anchor}) | {len(cat_recs)} |")

    for cat in CATEGORY_ORDER:
        cat_recs = sorted(by_cat.get(cat, []), key=lambda r: r.flag)
        if not cat_recs:
            continue
        lines.extend(
            [
                "",
                f"## {cat}",
                "",
                "| Flag | Syntax | Default | Defined In | Notes |",
                "|---|---|---|---|---|",
            ]
        )
        for rec in cat_recs:
            default_txt = ", ".join(f"`{d}`" for d in rec.defaults) if rec.defaults else "—"
            locs: list[str] = []
            for o in rec.occurrences[:4]:
                fn_tag = f" (`{o.function}`)" if o.function != "<module>" else ""
                locs.append(f"`{o.file}:{o.line}`{fn_tag}")
            if len(rec.occurrences) > 4:
                locs.append(f"+{len(rec.occurrences) - 4} more")
            loc_txt = "<br>".join(locs)
            note_txt = _md_escape(rec.description) if rec.description else "—"
            if len(note_txt) > 160:
                note_txt = note_txt[:157].rstrip() + "..."
            lines.append(
                f"| `{rec.flag}` | {_format_form(rec)} | {default_txt} | {loc_txt} | {note_txt} |"
            )

    lines.append("")
    return "\n".join(lines)


def records_to_json(records: list[FlagRecord]) -> str:
    payload = {
        "total_flags": len(records),
        "flags": [
            {
                "flag": r.flag,
                "category": r.category,
                "takes_value": r.takes_value,
                "equals_form": r.equals_form,
                "defaults": list(r.defaults),
                "description": r.description,
                "occurrences": [dataclasses.asdict(o) for o in r.occurrences],
            }
            for r in records
        ],
    }
    return json.dumps(payload, indent=2, ensure_ascii=False)


def check_markdown(root: Path, out_path: Path) -> tuple[bool, str]:
    """Compares generated Markdown against `out_path`; returns `(is_fresh, message)`."""
    records = scan_repository(root)
    expected = render_markdown(records)
    if not out_path.exists():
        return False, f"STALE: {out_path.as_posix()} does not exist. Run `python -I tools/qa/export_cli_flags.py --write`."
    actual = out_path.read_text(encoding="utf-8").replace("\r\n", "\n")
    if actual != expected:
        return (
            False,
            f"STALE: {out_path.as_posix()} is out of date ({len(records)} flags discovered). "
            "Run `python -I tools/qa/export_cli_flags.py --write`.",
        )
    return True, f"OK: {out_path.as_posix()} is up to date ({len(records)} flags)."


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export or verify docs/cli-flags.md from GDScript CLI parsers.")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2], help="Repository root path.")
    parser.add_argument("--out", type=Path, default=None, help="Output Markdown path (default: <root>/docs/cli-flags.md).")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true", help="Write docs/cli-flags.md.")
    mode.add_argument("--check", action="store_true", help="Exit 0 if docs/cli-flags.md matches, 1 if stale.")
    mode.add_argument("--json", action="store_true", help="Emit structured JSON to stdout.")
    args = parser.parse_args(argv)

    root: Path = args.root.resolve()
    out_path: Path = args.out.resolve() if args.out else (root / "docs" / "cli-flags.md")

    if args.check:
        ok, msg = check_markdown(root, out_path)
        print(msg)
        return 0 if ok else 1

    records = scan_repository(root)
    if args.json:
        print(records_to_json(records))
        return 0

    rendered = render_markdown(records)
    if args.write:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(rendered, encoding="utf-8", newline="\n")
        print(f"Wrote {out_path.as_posix()} ({len(records)} flags).")
        return 0

    sys.stdout.write(rendered)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
