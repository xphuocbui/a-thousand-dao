#!/usr/bin/env python3
"""Static string-externalization & Tier-1 .po catalog linter (M3 Localization, AC-L10N-10/11).

Enforces:
  1. Zero bare `tr()`, `tr_n()`, `TranslationServer.translate()`, `Breakdown._fmt()`,
     or banned English-only concatenations/slicing under `src/ui/` (excluding `src/ui/l10n/`).
  2. Zero hardcoded 2-branch `locale == "vi"` / `locale.begins_with("vi")` checks under `src/`
     (excluding `src/debug_terminal/`).
  3. Tier-1 Gettext catalogs (`assets/l10n/ui/vi.po` and `assets/l10n/ui/en.po`):
     - Valid `Plural-Forms` headers (`vi`: `nplurals=1; plural=0;`, `en`: `nplurals=2; plural=(n != 1);`).
     - Zero positional printf specifiers (`%s`, `%d`, `%f`, `%.1f`, etc.) in `msgstr` / `msgstr[*]`.
     - 100% key coverage: `C_ui("vi") == C_ui("en") == 1.0` for all literal keys referenced in
       `src/ui/` plus required Guidance (`alert.*`, `hint.*`) and Achievements keys.
     - 100% semantic `{token}` parity between `vi.po` and `en.po` (validating register address tokens
       against `l10n_config.json:locale_profiles[L].supported_tokens` when present).
     - Valid `[[key|shown]]` / `[[key]]` Wiki links resolving in `glossary.json` or `ui_terms.json`.

Usage:
  python -I tools/l10n/lint_strings.py
  python -I tools/l10n/lint_strings.py --fixture path/to/file.gd
  python -I tools/l10n/lint_strings.py --json
"""

from __future__ import annotations

import argparse
import ast
import json
import pathlib
import re
import sys
from typing import Any


BANNED_TR_RE = re.compile(r"(?<![A-Za-z0-9_.])\b(?:tr|tr_n)\s*\(")
BANNED_TS_TRANSLATE_RE = re.compile(r"\bTranslationServer\.translate\s*\(")
BANNED_BREAKDOWN_FMT_RE = re.compile(r"\bBreakdown\._?fmt\s*\(")
BANNED_SLICE_RE = re.compile(r'\.get_slice\s*\(\s*"\s*\("\s*,\s*0\s*\)')
BANNED_LAND_CONCAT_RE = re.compile(r'"%s\s+Land"')
BANNED_OF_CONCAT_RE = re.compile(r'"%s\s+%s\s+of\s+%s"')
BANNED_LOCALE_BRANCH_RE = re.compile(
    r'(?:\blocale\s*[!=]=\s*"vi"|\blocale\.begins_with\s*\(\s*"vi"|\bget_locale\s*\(\s*\)\.begins_with\s*\(\s*"vi")'
)
BANNED_UI_EN_BRANCH_RE = re.compile(
    r'(?:\bfunc\s+_is_en\b|\b_is_en\s*\(|\blocale\s*[!=]=\s*"en"|\bactive_locale\s*\(\s*\)\s*[!=]=\s*"en"'
    r'|\bget_locale\s*\(\s*\)\s*[!=]=\s*"en"|\.begins_with\s*\(\s*"en")'
)
BANNED_PO_SPEC_JARGON_RE = re.compile(
    r'(?:\b(?:cave-abode|canh-gioi|npc_relationships)\.(?:md|json)\b'
    r'|\bAC-[A-Z]{2,4}-\d+\b'
    r'|\bW\d+\b'
    r'|\bCI_95\b'
    r'|\b(?:Bước|Step)\s+(?:9b|13b)\b'
    r'|步骤\s*(?:9b|13b)'
    r'|\bFormulas?\s+[A-Z]\b'
    r'|\bCông thức\s+[A-Z]\b'
    r'|\b(?:B_remaining|P_none|V_appraised|V_struct|V_STRUCT|V_cat|V_CAT|V_req|V_core|V_evolve|V_mit|N_deploy_min|B_swarm|S_plan|c_pb|pb_windup|pb_ready_cd|qi_cost|p_keep|companion_health_pct|linh_thach_khoang|maintain_feed|c_swarm_base|payload_scale|cap17_natal_bonus|fee_eff|craft_fuel|burn_craft|refining_commission|q_extras_ceiling_pp|buildgen|feed_cut|spared_by)\b'
    r'|--set\b'
    r'|\bbound:\s*true\b'
    r'|user://[a-z0-9_.-]+\.json\b'
    r'|\bnot in the game yet\b)',
    re.IGNORECASE,
)

# Regression guard (FP-12 / AC-L10N-10): forbid English-first "ASCII (VI)" names in vi Tier-2 overlays.
_VI_DIACRITIC_RE = re.compile(
    r"[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ"
    r"ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ]"
)
_VI_EN_FIRST_PAREN_RE = re.compile(r"^([^(]+?)\s*\(([^)]+)\)$")
_PURE_HV_VI_DOMAINS = frozenset({"combat_library", "items_named", "items_cong_phap"})

# Guard against raw combat/economy engine tokens and internal chronicle IDs leaking into Tier-2 overlays (W2-07).
BANNED_OVERLAY_ENGINE_TOKEN_RE = re.compile(
    r"(?:\b(?:c_trig|cooldown_min|x_soul|damage_more|ward_more|flee_score|travel_speed_pct|"
    r"W4_shield|W4_tal|foe_pressed|dampen_taken|flood_sec)\b|\(N-[a-z_]+-\d+\))"
)

# Extract string-literal localization lookup keys in src/ui/
KEY_CALL_RE = re.compile(
    r'(?:(?<![A-Za-z0-9_])(?:_t|_tr|_tn|_ui_text)\s*\(|\b(?:loc|_loc\(\)|default_loc\(\))\.(?:t|tn)\s*\()'
    r'\s*"([^"\n\\]+)"'
)

# Printf positional specifiers forbidden in .po values
PRINTF_RE = re.compile(r"(?<!%)%(?:[+\-0]?\d*(?:\.\d+)?[sdifxXo])")
TOKEN_RE = re.compile(r"\{([A-Za-z0-9_]+)\}")
WIKI_LINK_RE = re.compile(r"\[\[([^\]|\n]+)(?:\|[^\]\n]*)?\]\]")
ADDRESS_TOKENS = {"you", "self", "vocative", "vocative_lead"}


def _strip_gd_comment(line: str) -> str:
    """Strips trailing `# ...` comment outside string literals."""
    in_quote: str | None = None
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_quote is not None:
            escaped = True
            continue
        if in_quote is not None:
            if ch == in_quote:
                in_quote = None
            continue
        if ch in ('"', "'"):
            in_quote = ch
        elif ch == "#":
            return line[:idx]
    return line


def _strip_gd_strings_for_code_scan(code: str) -> str:
    """Replaces string literal contents with spaces so regexes only see code tokens."""
    out: list[str] = []
    in_quote: str | None = None
    escaped = False
    for ch in code:
        if escaped:
            escaped = False
            out.append(" ")
            continue
        if ch == "\\" and in_quote is not None:
            escaped = True
            out.append(" ")
            continue
        if in_quote is not None:
            if ch == in_quote:
                in_quote = None
                out.append(ch)
            else:
                out.append(" ")
            continue
        if ch in ('"', "'"):
            in_quote = ch
            out.append(ch)
        else:
            out.append(ch)
    return "".join(out)


def lint_gd_file(path: pathlib.Path, *, is_ui: bool, check_locale_branch: bool) -> list[dict[str, Any]]:
    violations: list[dict[str, Any]] = []
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    for lineno, raw in enumerate(lines, 1):
        if "# l10n-ignore" in raw:
            continue
        code = _strip_gd_comment(raw)
        if not code.strip():
            continue
        code_no_str = _strip_gd_strings_for_code_scan(code)
        if is_ui:
            if BANNED_TR_RE.search(code_no_str):
                violations.append({
                    "file": path.as_posix(),
                    "line": lineno,
                    "rule": "BANNED_TR",
                    "message": "Bare tr()/tr_n() call forbidden in src/ui/; inject and call Loc.t()/Loc.tn().",
                })
            if BANNED_TS_TRANSLATE_RE.search(code_no_str):
                violations.append({
                    "file": path.as_posix(),
                    "line": lineno,
                    "rule": "BANNED_TS_TRANSLATE",
                    "message": "TranslationServer.translate() forbidden in src/ui/; use Loc.t().",
                })
            if BANNED_BREAKDOWN_FMT_RE.search(code_no_str):
                violations.append({
                    "file": path.as_posix(),
                    "line": lineno,
                    "rule": "BANNED_BREAKDOWN_FMT",
                    "message": "Breakdown._fmt() forbidden in src/ui/; use loc.fmt.format_breakdown().",
                })
            if BANNED_SLICE_RE.search(code):
                violations.append({
                    "file": path.as_posix(),
                    "line": lineno,
                    "rule": "BANNED_SLICING",
                    "message": 'Parenthetical slicing `.get_slice(" (", 0)` forbidden; use short localized keys.',
                })
            if BANNED_LAND_CONCAT_RE.search(code) or BANNED_OF_CONCAT_RE.search(code):
                violations.append({
                    "file": path.as_posix(),
                    "line": lineno,
                    "rule": "BANNED_CONCAT",
                    "message": "Hardcoded English word-order concatenation forbidden; use a parameterized .po template.",
                })
        if is_ui and BANNED_UI_EN_BRANCH_RE.search(code):
            violations.append({
                "file": path.as_posix(),
                "line": lineno,
                "rule": "BANNED_LOCALE_BRANCH",
                "message": 'Hardcoded 2-branch `_is_en()` / `begins_with("en")` / `== "en"` UI locale switch forbidden; use Loc.t() / LocaleFormat.',
            })
        if check_locale_branch and BANNED_LOCALE_BRANCH_RE.search(code):
            violations.append({
                "file": path.as_posix(),
                "line": lineno,
                "rule": "BANNED_LOCALE_BRANCH",
                "message": 'Hardcoded 2-branch `locale == "vi"` / `begins_with("vi")` check forbidden; use LocaleFormat profile.',
            })
    return violations


def _unescape_po_str(quoted: str) -> str:
    return ast.literal_eval(quoted)


def parse_po_file(path: pathlib.Path) -> tuple[str, dict[tuple[str, str], dict[str, Any]], list[dict[str, Any]]]:
    """Parses a Gettext .po file.

    Returns (header_msgstr, entries[(msgctxt, msgid)] -> {line, plural, values: list[str]}, parse_errors).
    """
    entries: dict[tuple[str, str], dict[str, Any]] = {}
    errors: list[dict[str, Any]] = []
    header = ""

    cur_ctx = ""
    cur_id: str | None = None
    cur_plural: str | None = None
    cur_line = 0
    cur_vals: dict[int, str] = {}
    active_field: tuple[str, int] | None = None

    def flush() -> None:
        nonlocal header, cur_ctx, cur_id, cur_plural, cur_line, cur_vals, active_field
        if cur_id is not None:
            vals = [cur_vals[i] for i in sorted(cur_vals.keys())]
            if cur_id == "" and cur_ctx == "":
                header = vals[0] if vals else ""
            else:
                key = (cur_ctx, cur_id)
                if key in entries:
                    errors.append({
                        "file": path.as_posix(),
                        "line": cur_line,
                        "rule": "PO_DUPLICATE_KEY",
                        "message": f"Duplicate .po entry for msgctxt={cur_ctx!r} msgid={cur_id!r}.",
                    })
                entries[key] = {"line": cur_line, "plural": cur_plural, "values": vals}
        cur_ctx = ""
        cur_id = None
        cur_plural = None
        cur_line = 0
        cur_vals = {}
        active_field = None

    lines = path.read_text(encoding="utf-8").splitlines()
    for lineno, raw in enumerate(lines, 1):
        s = raw.strip()
        if not s:
            flush()
            continue
        if s.startswith("#"):
            continue
        try:
            if s.startswith("msgctxt "):
                flush()
                cur_ctx = _unescape_po_str(s[8:].strip())
                cur_line = lineno
                active_field = ("ctx", 0)
            elif s.startswith("msgid_plural "):
                cur_plural = _unescape_po_str(s[13:].strip())
                active_field = ("plural", 0)
            elif s.startswith("msgid "):
                if cur_id is not None:
                    flush()
                cur_id = _unescape_po_str(s[6:].strip())
                if cur_line == 0:
                    cur_line = lineno
                active_field = ("id", 0)
            elif s.startswith("msgstr["):
                m = re.match(r"msgstr\[(\d+)\]\s+(.*)$", s)
                if not m:
                    raise ValueError("malformed msgstr[n]")
                idx = int(m.group(1))
                cur_vals[idx] = _unescape_po_str(m.group(2).strip())
                active_field = ("val", idx)
            elif s.startswith("msgstr "):
                cur_vals[0] = _unescape_po_str(s[7:].strip())
                active_field = ("val", 0)
            elif s.startswith('"') and active_field is not None:
                chunk = _unescape_po_str(s)
                kind, idx = active_field
                if kind == "ctx":
                    cur_ctx += chunk
                elif kind == "id" and cur_id is not None:
                    cur_id += chunk
                elif kind == "plural" and cur_plural is not None:
                    cur_plural += chunk
                elif kind == "val":
                    cur_vals[idx] = cur_vals.get(idx, "") + chunk
        except Exception as exc:
            errors.append({
                "file": path.as_posix(),
                "line": lineno,
                "rule": "PO_PARSE_ERROR",
                "message": f"Failed to parse .po line: {exc}",
            })
    flush()
    return header, entries, errors


def _load_valid_wiki_keys(data_dir: pathlib.Path) -> set[str]:
    valid: set[str] = set()
    glossary_path = data_dir / "glossary.json"
    if glossary_path.exists():
        doc = json.loads(glossary_path.read_text(encoding="utf-8"))
        for term in doc.get("terms", []):
            if isinstance(term, dict):
                for fld in ("id", "wiki_key"):
                    val = str(term.get(fld, "")).strip()
                    if val:
                        valid.add(val)
    ui_terms_path = data_dir / "ui_terms.json"
    if ui_terms_path.exists():
        doc = json.loads(ui_terms_path.read_text(encoding="utf-8"))
        terms = doc.get("terms", {})
        if isinstance(terms, dict):
            valid.update(str(k) for k in terms.keys())
    return valid


def _load_supported_tokens(data_dir: pathlib.Path) -> dict[str, set[str]]:
    out: dict[str, set[str]] = {}
    cfg_path = data_dir / "l10n_config.json"
    if not cfg_path.exists():
        return out
    doc = json.loads(cfg_path.read_text(encoding="utf-8"))
    profiles = doc.get("locale_profiles", {})
    if isinstance(profiles, dict):
        for loc_code, prof in profiles.items():
            if isinstance(prof, dict) and isinstance(prof.get("supported_tokens"), list):
                out[str(loc_code)] = {str(t) for t in prof["supported_tokens"]}
    return out


def _collect_required_ui_keys(ui_dir: pathlib.Path, data_dir: pathlib.Path) -> set[str]:
    keys: set[str] = set()
    for p in sorted(ui_dir.rglob("*.gd")):
        rel = p.relative_to(ui_dir).as_posix()
        if rel.startswith("l10n/"):
            continue
        lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        code = "\n".join(_strip_gd_comment(raw) for raw in lines)
        for m in KEY_CALL_RE.finditer(code):
            k = m.group(1)
            if k and not k.endswith(".") and "{" not in k:
                keys.add(k)
    # Also require Guidance alert/hint keys defined in session_advisor.json (if present)
    adv_path = data_dir / "session_advisor.json"
    if adv_path.exists():
        adv = json.loads(adv_path.read_text(encoding="utf-8"))
        for section in ("alerts", "onboarding_hints", "hints"):
            items = adv.get(section, [])
            if isinstance(items, dict):
                items = list(items.values())
            if isinstance(items, list):
                for item in items:
                    if isinstance(item, dict):
                        for fld in ("title_key", "body_key", "text_key", "cta_key"):
                            val = str(item.get(fld, "")).strip()
                            if val:
                                keys.add(val)
    return keys


def lint_po_single(path: pathlib.Path, valid_wiki_keys: set[str], expected_plural_substr: str | None = None) -> tuple[dict[tuple[str, str], dict[str, Any]], list[dict[str, Any]]]:
    header, entries, violations = parse_po_file(path)
    if expected_plural_substr and expected_plural_substr not in header:
        violations.append({
            "file": path.as_posix(),
            "line": 1,
            "rule": "PO_PLURAL_FORMS",
            "message": f"Expected Plural-Forms containing {expected_plural_substr!r} in header.",
        })
    for (ctx, msgid), rec in entries.items():
        line = int(rec["line"])
        vals: list[str] = rec["values"]
        if not vals or all(not v for v in vals):
            violations.append({
                "file": path.as_posix(),
                "line": line,
                "rule": "PO_EMPTY_MSGSTR",
                "message": f"Empty msgstr for msgctxt={ctx!r} msgid={msgid!r}.",
            })
        for v in vals:
            m = PRINTF_RE.search(v)
            if m:
                violations.append({
                    "file": path.as_posix(),
                    "line": line,
                    "rule": "PO_PRINTF_SPEC",
                    "message": f"Positional printf specifier {m.group(0)!r} forbidden in .po value for {msgid!r}; use named {{token}}.",
                })
            jm = BANNED_PO_SPEC_JARGON_RE.search(TOKEN_RE.sub("", v))
            if jm:
                violations.append({
                    "file": path.as_posix(),
                    "line": line,
                    "rule": "PO_SPEC_JARGON",
                    "message": f"Internal spec/formula jargon {jm.group(0)!r} forbidden in player-facing .po value for {msgid!r}.",
                })
            if valid_wiki_keys:
                for wkey in WIKI_LINK_RE.findall(v):
                    if wkey not in valid_wiki_keys:
                        violations.append({
                            "file": path.as_posix(),
                            "line": line,
                            "rule": "PO_BROKEN_WIKI_LINK",
                            "message": f"Wiki link [[{wkey}]] in {msgid!r} does not resolve in glossary.json or ui_terms.json.",
                        })
    return entries, violations


def run_repo_lint(repo_root: pathlib.Path, src_dir: pathlib.Path, ui_dir: pathlib.Path, po_dir: pathlib.Path, data_dir: pathlib.Path) -> dict[str, Any]:
    violations: list[dict[str, Any]] = []

    # 1 & 2: Scan GDScript files
    for p in sorted(src_dir.rglob("*.gd")):
        rel_src = p.relative_to(src_dir).as_posix()
        is_ui = p.is_relative_to(ui_dir) and not p.relative_to(ui_dir).as_posix().startswith("l10n/")
        check_branch = not rel_src.startswith("debug_terminal/")
        violations.extend(lint_gd_file(p, is_ui=is_ui, check_locale_branch=check_branch))

    # 3: Lint Tier-1 .po catalogs
    valid_wiki_keys = _load_valid_wiki_keys(data_dir)
    supported_tokens = _load_supported_tokens(data_dir)
    en_path = po_dir / "en.po"
    vi_path = po_dir / "vi.po"
    en_entries: dict[tuple[str, str], dict[str, Any]] = {}
    vi_entries: dict[tuple[str, str], dict[str, Any]] = {}

    if not en_path.exists():
        violations.append({"file": en_path.as_posix(), "line": 1, "rule": "PO_MISSING_FILE", "message": "Missing assets/l10n/ui/en.po."})
    else:
        en_entries, en_v = lint_po_single(en_path, valid_wiki_keys, "nplurals=2; plural=(n != 1);")
        violations.extend(en_v)

    if not vi_path.exists():
        violations.append({"file": vi_path.as_posix(), "line": 1, "rule": "PO_MISSING_FILE", "message": "Missing assets/l10n/ui/vi.po."})
    else:
        vi_entries, vi_v = lint_po_single(vi_path, valid_wiki_keys, "nplurals=1; plural=0;")
        violations.extend(vi_v)

    # Also enforce zero spec/code jargon in optional Beta catalogs (e.g. zh_CN.po) without gating missing keys (FP-30).
    zh_path = po_dir / "zh_CN.po"
    if zh_path.exists():
        _, zh_entries, _ = parse_po_file(zh_path)
        for (_, zh_msgid), zh_rec in zh_entries.items():
            for zh_val in zh_rec["values"]:
                jm = BANNED_PO_SPEC_JARGON_RE.search(TOKEN_RE.sub("", zh_val))
                if jm:
                    violations.append({
                        "file": zh_path.as_posix(),
                        "line": int(zh_rec["line"]),
                        "rule": "PO_SPEC_JARGON",
                        "message": f"Internal spec/formula jargon {jm.group(0)!r} forbidden in player-facing .po value for {zh_msgid!r}.",
                    })

    # Catalog key symmetry & token parity
    en_keys = set(en_entries.keys())
    vi_keys = set(vi_entries.keys())
    for missing in sorted(en_keys - vi_keys):
        violations.append({
            "file": vi_path.as_posix(),
            "line": 1,
            "rule": "PO_MISSING_KEY",
            "message": f"Key msgctxt={missing[0]!r} msgid={missing[1]!r} present in en.po but missing in vi.po.",
        })
    for missing in sorted(vi_keys - en_keys):
        violations.append({
            "file": en_path.as_posix(),
            "line": 1,
            "rule": "PO_MISSING_KEY",
            "message": f"Key msgctxt={missing[0]!r} msgid={missing[1]!r} present in vi.po but missing in en.po.",
        })

    for key in sorted(en_keys & vi_keys):
        en_toks = {t for v in en_entries[key]["values"] for t in TOKEN_RE.findall(v)}
        vi_toks = {t for v in vi_entries[key]["values"] for t in TOKEN_RE.findall(v)}
        en_non_addr = en_toks - ADDRESS_TOKENS
        vi_non_addr = vi_toks - ADDRESS_TOKENS
        if en_non_addr != vi_non_addr:
            violations.append({
                "file": vi_path.as_posix(),
                "line": int(vi_entries[key]["line"]),
                "rule": "PO_TOKEN_MISMATCH",
                "message": f"Token mismatch for {key[1]!r}: en={sorted(en_non_addr)} vs vi={sorted(vi_non_addr)}.",
            })
        for loc_code, toks, rec, fpath in (
            ("en", en_toks, en_entries[key], en_path),
            ("vi", vi_toks, vi_entries[key], vi_path),
        ):
            addr_used = toks & ADDRESS_TOKENS
            if addr_used and loc_code in supported_tokens:
                bad_addr = addr_used - supported_tokens[loc_code]
                if bad_addr:
                    violations.append({
                        "file": fpath.as_posix(),
                        "line": int(rec["line"]),
                        "rule": "PO_UNSUPPORTED_ADDRESS_TOKEN",
                        "message": f"Address token(s) {sorted(bad_addr)} unsupported by locale_profiles[{loc_code!r}].supported_tokens.",
                    })

    # Coverage C_ui(vi) & C_ui(en)
    req_keys = _collect_required_ui_keys(ui_dir, data_dir)
    en_msgids = {k[1] for k in en_entries.keys()}
    vi_msgids = {k[1] for k in vi_entries.keys()}
    missing_en = sorted(req_keys - en_msgids)
    missing_vi = sorted(req_keys - vi_msgids)
    for k in missing_en:
        violations.append({
            "file": en_path.as_posix(),
            "line": 1,
            "rule": "PO_UNCOVERED_KEY",
            "message": f"UI key {k!r} referenced in src/ui/ or data is missing from en.po.",
        })
    for k in missing_vi:
        violations.append({
            "file": vi_path.as_posix(),
            "line": 1,
            "rule": "PO_UNCOVERED_KEY",
            "message": f"UI key {k!r} referenced in src/ui/ or data is missing from vi.po.",
        })

    total_req = max(1, len(req_keys))
    c_ui_en = (len(req_keys) - len(missing_en)) / total_req if req_keys else 1.0
    c_ui_vi = (len(req_keys) - len(missing_vi)) / total_req if req_keys else 1.0

    # 4: Tier-2 P0 sidecar overlay coverage C_data(vi, "P0") & C_data(en, "P0")
    p0_stats = lint_p0_overlays(data_dir)
    violations.extend(p0_stats["violations"])

    # 5: Guard all Tier-2 overlays under assets/data/l10n/{vi,en}/ against raw engine tokens & internal slugs (W2-07)
    violations.extend(lint_overlay_prose_tokens(data_dir))

    return {
        "ok": len(violations) == 0,
        "required_ui_keys": len(req_keys),
        "en_catalog_entries": len(en_entries),
        "vi_catalog_entries": len(vi_entries),
        "C_ui_en": c_ui_en,
        "C_ui_vi": c_ui_vi,
        "required_p0_records": p0_stats["required_p0_records"],
        "C_data_vi_p0": p0_stats["C_data_vi_p0"],
        "C_data_en_p0": p0_stats["C_data_en_p0"],
        "violations": violations,
    }


def _expected_p0_record_ids(data_dir: pathlib.Path) -> dict[str, set[str]]:
    """Computes required P0 Tier-2 overlay record IDs directly from base assets/data/*.json."""
    expected: dict[str, set[str]] = {}

    def _load(name: str) -> dict[str, Any] | None:
        p = data_dir / f"{name}.json"
        if not p.exists():
            return None
        return json.loads(p.read_text(encoding="utf-8"))

    d = _load("cultivation_realms")
    if d:
        expected["cultivation_realms"] = {str(r["id"]) for r in d.get("realms", []) if isinstance(r, dict) and r.get("id")}

    d = _load("character_attributes")
    if d:
        ids = {str(x["id"]) for x in d.get("thien_phu", []) if isinstance(x, dict) and x.get("id")}
        ids |= {"grade_ha", "grade_trung", "grade_thuong", "grade_cuc_pham", "grade_thien"}
        ids |= {str(x["id"]) for x in d.get("origins", []) if isinstance(x, dict) and x.get("id")}
        expected["character_attributes"] = ids

    d = _load("character_stat_labels")
    if d and isinstance(d.get("labels"), dict):
        expected["character_stat_labels"] = {str(k) for k in d["labels"].keys()}

    d = _load("character_elements")
    if d:
        ids = {str(k) for k in d.get("elements", {}).keys()}
        ids |= {str(v["id"]) for v in d.get("variants", []) if isinstance(v, dict) and v.get("id")}
        ids |= {f"tier_{k}" for k in d.get("tiers", {}).keys()}
        expected["character_elements"] = ids

    d = _load("traits")
    if d:
        ids: set[str] = set()
        for grp in ("personality", "callings", "fate", "gained", "upbringing", "talent", "path", "lifestyle", "health", "coping"):
            for item in d.get(grp, []):
                if isinstance(item, dict) and item.get("id"):
                    ids.add(str(item["id"]))
        expected["traits"] = ids

    d = _load("meta_achievements")
    if d:
        ids = set()
        for c in d.get("categories", []):
            if isinstance(c, dict) and c.get("id"):
                cid = str(c["id"])
                ids.add(cid)
                ids.add(f"cat.{cid}")
        for a in d.get("achievements", []):
            if isinstance(a, dict) and a.get("id"):
                ids.add(str(a["id"]))
        expected["meta_achievements"] = ids

    d = _load("combat_effects")
    if d and isinstance(d.get("effects"), dict):
        expected["combat_effects"] = {str(k) for k in d["effects"].keys()}

    for dom, list_key in (
        ("items_herbs", "herbs"),
        ("items_recipes", "recipes"),
        ("items_materials", "materials"),
        ("items_named", "named"),
        ("items_treasures", "treasures"),
        ("crafting_talismans", "talismans"),
        ("crafting_diagrams", "diagrams"),
        ("crafting_formations", "formations"),
        ("dao_do_capabilities", "capabilities"),
        ("dao", "ways"),
        ("events_cultivation", "templates"),
        ("events_hooks", "templates"),
        ("events_templates", "templates"),
        ("quest_templates", "templates"),
        ("tribulation_rules", "tribulation_steps"),
        ("tribulation_bosses", "bosses"),
    ):
        d = _load(dom)
        if d:
            expected[dom] = {str(x["id"]) for x in d.get(list_key, []) if isinstance(x, dict) and x.get("id") is not None}

    d = _load("items_artifacts")
    if d:
        ids = {f"grade.{x['id']}" for x in d.get("grades", []) if isinstance(x, dict) and x.get("id")}
        ids |= {f"tier.{x['realm']}" for x in d.get("tiers", []) if isinstance(x, dict) and x.get("realm")}
        ids |= {str(x["id"]) for x in d.get("bases", []) if isinstance(x, dict) and x.get("id")}
        ids |= {f"affix.{x['id']}" for x in d.get("affixes", []) if isinstance(x, dict) and x.get("id")}
        expected["items_artifacts"] = ids

    d = _load("items_cong_phap")
    if d:
        ids = {f"tier.{x['id']}" for x in d.get("tiers", []) if isinstance(x, dict) and x.get("id")}
        ids |= {str(x["id"]) for x in d.get("templates", []) if isinstance(x, dict) and x.get("id")}
        expected["items_cong_phap"] = ids

    for dom, dict_key in (
        ("creatures_linh_thu", "beast_families"),
        ("creatures_linh_trung", "species"),
        ("combat_library", "arts"),
        ("dao_do_side_trees", "templates"),
    ):
        d = _load(dom)
        if d and isinstance(d.get(dict_key), dict):
            expected[dom] = {str(k) for k in d[dict_key].keys()}

    d = _load("dao_do_map")
    if d:
        expected["dao_do_map"] = {str(n["id"]) for n in d.get("nodes", []) if isinstance(n, dict) and n.get("name")}

    d = _load("dao_do_masteries")
    if d and isinstance(d.get("groups"), dict):
        ids = set()
        for gid, grp in d["groups"].items():
            if not isinstance(grp, dict):
                continue
            ids.add(f"group:{gid}")
            for opt in grp.get("options", []):
                if isinstance(opt, dict) and opt.get("id"):
                    ids.add(str(opt["id"]))
        expected["dao_do_masteries"] = ids

    d = _load("events_stories")
    if d:
        ids = {str(x["id"]) for x in d.get("stories", []) if isinstance(x, dict) and x.get("id")}
        ids |= {str(x["id"]) for x in d.get("events", []) if isinstance(x, dict) and x.get("id")}
        expected["events_stories"] = ids

    d = _load("ui_terms")
    if d:
        ids = {str(k) for k in d.get("terms", {}).keys()}
        ids |= {f"wiki.{k}" for k in d.get("wiki", {}).keys()}
        expected["ui_terms"] = ids

    d = _load("npc_dialogue_lines")
    if d:
        ids = {"default_tokens", "fallback_empty"}
        ids |= {f"address.{k}" for k in d.get("address_table", {}).keys()}
        expected["npc_dialogue_lines"] = ids

    d = _load("world_generation")
    if d and isinstance(d.get("history", {}).get("texts"), dict):
        ids = set()
        for k in list(d["history"]["texts"].keys()) + ["mercy_spare", "mercy_kill", "npc_event", "story_end"]:
            ids.add(str(k))
            ids.add(f"history.{k}")
        expected["world_generation"] = ids

    return expected


def _walk_overlay_printf(obj: Any, path_str: str, violations: list[dict[str, Any]]) -> None:
    if isinstance(obj, str):
        m = PRINTF_RE.search(obj)
        if m:
            violations.append({
                "file": path_str,
                "line": 1,
                "rule": "OVERLAY_PRINTF_SPEC",
                "message": f"Positional printf specifier {m.group(0)!r} forbidden in Tier-2 overlay; use named {{token}}.",
            })
    elif isinstance(obj, list):
        for item in obj:
            _walk_overlay_printf(item, path_str, violations)
    elif isinstance(obj, dict):
        for val in obj.values():
            _walk_overlay_printf(val, path_str, violations)


def _walk_overlay_engine_tokens(obj: Any, path_str: str, violations: list[dict[str, Any]]) -> None:
    if isinstance(obj, str):
        m = BANNED_OVERLAY_ENGINE_TOKEN_RE.search(obj)
        if m:
            violations.append({
                "file": path_str,
                "line": 1,
                "rule": "OVERLAY_RAW_ENGINE_TOKEN",
                "message": f"Raw engine token or internal slug {m.group(0)!r} forbidden in Tier-2 overlay prose.",
            })
    elif isinstance(obj, list):
        for item in obj:
            _walk_overlay_engine_tokens(item, path_str, violations)
    elif isinstance(obj, dict):
        for val in obj.values():
            _walk_overlay_engine_tokens(val, path_str, violations)


def lint_overlay_prose_tokens(data_dir: pathlib.Path) -> list[dict[str, Any]]:
    """Scans all Tier-2 overlay JSON values under assets/data/l10n/{vi,en}/ for raw engine tokens & dev slugs."""
    violations: list[dict[str, Any]] = []
    l10n_root = data_dir / "l10n"
    if not l10n_root.exists():
        return violations
    for loc_code in ("vi", "en"):
        loc_dir = l10n_root / loc_code
        if not loc_dir.exists():
            continue
        for fpath in sorted(loc_dir.glob("*.json")):
            try:
                doc = json.loads(fpath.read_text(encoding="utf-8"))
            except Exception:
                continue
            records = doc.get("records") if isinstance(doc, dict) else None
            if isinstance(records, dict):
                _walk_overlay_engine_tokens(records, fpath.as_posix(), violations)
                if loc_code == "vi":
                    dom = fpath.stem
                    for rid, rec in records.items():
                        if not isinstance(rec, dict):
                            continue
                        for fld in ("name", "title"):
                            val = rec.get(fld)
                            if not isinstance(val, str):
                                continue
                            m = _VI_EN_FIRST_PAREN_RE.match(val.strip())
                            if not m:
                                continue
                            left, right = m.group(1).strip(), m.group(2).strip()
                            is_en_first_vi = (not _VI_DIACRITIC_RE.search(left)) and bool(_VI_DIACRITIC_RE.search(right))
                            if is_en_first_vi or (dom in _PURE_HV_VI_DOMAINS and fld == "name"):
                                violations.append({
                                    "file": fpath.as_posix(),
                                    "line": 1,
                                    "rule": "VI_OVERLAY_EN_FIRST_NAME",
                                    "message": f"English-first or bilingual parenthetical name {val!r} forbidden in vi overlay record {rid!r} (AC-L10N-10).",
                                })
    return violations


def lint_p0_overlays(data_dir: pathlib.Path) -> dict[str, Any]:
    """Validates P0 Tier-2 overlays under assets/data/l10n/{vi,en}/ and computes C_data(L, 'P0')."""
    expected = _expected_p0_record_ids(data_dir)
    if not expected:
        return {"required_p0_records": 0, "C_data_vi_p0": 1.0, "C_data_en_p0": 1.0, "violations": []}

    violations: list[dict[str, Any]] = []
    total_req = sum(len(ids) for ids in expected.values())
    covered: dict[str, int] = {"vi": 0, "en": 0}
    l10n_root = data_dir / "l10n"

    for loc_code in ("vi", "en"):
        loc_dir = l10n_root / loc_code
        for domain, req_ids in sorted(expected.items()):
            fpath = loc_dir / f"{domain}.json"
            if not fpath.exists():
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_MISSING",
                    "message": f"Missing P0 Tier-2 overlay for locale={loc_code!r} domain={domain!r}.",
                })
                continue
            try:
                doc = json.loads(fpath.read_text(encoding="utf-8"))
            except Exception as exc:
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_JSON_ERROR",
                    "message": f"Failed to parse overlay JSON: {exc}",
                })
                continue
            if not isinstance(doc, dict) or not isinstance(doc.get("schema_version"), int) or isinstance(doc.get("schema_version"), bool) or doc["schema_version"] < 1:
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_SCHEMA",
                    "message": "Overlay must declare integer schema_version >= 1.",
                })
                continue
            if doc.get("locale") != loc_code or doc.get("domain") != domain:
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_META",
                    "message": f"Overlay locale/domain mismatch (got locale={doc.get('locale')!r}, domain={doc.get('domain')!r}).",
                })
            records = doc.get("records")
            if not isinstance(records, dict):
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_RECORDS",
                    "message": "Overlay missing 'records' dictionary.",
                })
                continue
            _walk_overlay_printf(doc, fpath.as_posix(), violations)
            missing = sorted(req_ids - set(records.keys()))
            covered[loc_code] += len(req_ids) - len(missing)
            for mid in missing[:20]:
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_MISSING_RECORD",
                    "message": f"Missing P0 record {mid!r} in {loc_code}/{domain}.json.",
                })
            if len(missing) > 20:
                violations.append({
                    "file": fpath.as_posix(),
                    "line": 1,
                    "rule": "P0_OVERLAY_MISSING_RECORD",
                    "message": f"... and {len(missing) - 20} more missing records in {loc_code}/{domain}.json.",
                })

    denom = max(1, total_req)
    return {
        "required_p0_records": total_req,
        "C_data_vi_p0": covered["vi"] / denom,
        "C_data_en_p0": covered["en"] / denom,
        "violations": violations,
    }


def main(argv: list[str] | None = None) -> int:
    default_root = pathlib.Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description="Lint UI string externalization and Tier-1 .po catalogs.")
    parser.add_argument("--repo-root", type=pathlib.Path, default=default_root)
    parser.add_argument("--src-dir", type=pathlib.Path, default=None)
    parser.add_argument("--ui-dir", type=pathlib.Path, default=None)
    parser.add_argument("--po-dir", type=pathlib.Path, default=None)
    parser.add_argument("--data-dir", type=pathlib.Path, default=None)
    parser.add_argument("--fixture", type=pathlib.Path, default=None, help="Lint a single .gd or .po fixture file.")
    parser.add_argument("--json", action="store_true", help="Emit JSON report.")
    args = parser.parse_args(argv)

    repo_root = args.repo_root.resolve()
    data_dir = (args.data_dir or (repo_root / "assets/data")).resolve()

    if args.fixture is not None:
        fpath = args.fixture.resolve()
        if not fpath.exists():
            print(f"ERROR: fixture not found: {fpath}", file=sys.stderr)
            return 2
        if fpath.suffix == ".po":
            valid_wiki = _load_valid_wiki_keys(data_dir)
            _, violations = lint_po_single(fpath, valid_wiki)
        else:
            violations = lint_gd_file(fpath, is_ui=True, check_locale_branch=True)
        report = {"ok": len(violations) == 0, "fixture": fpath.as_posix(), "violations": violations}
        if args.json:
            print(json.dumps(report, ensure_ascii=False, indent=2))
        else:
            for v in violations:
                print(f"{v['file']}:{v['line']}: [{v['rule']}] {v['message']}")
            if not violations:
                print(f"OK: fixture {fpath.as_posix()} passed with 0 violations.")
        return 0 if report["ok"] else 1

    src_dir = (args.src_dir or (repo_root / "src")).resolve()
    ui_dir = (args.ui_dir or (repo_root / "src/ui")).resolve()
    po_dir = (args.po_dir or (repo_root / "assets/l10n/ui")).resolve()

    report = run_repo_lint(repo_root, src_dir, ui_dir, po_dir, data_dir)
    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        for v in report["violations"]:
            print(f"{v['file']}:{v['line']}: [{v['rule']}] {v['message']}")
        print(
            f"lint_strings: ok={report['ok']} "
            f"C_ui(vi)={report['C_ui_vi']:.4f} C_ui(en)={report['C_ui_en']:.4f} "
            f"C_data(vi,P0)={report['C_data_vi_p0']:.4f} C_data(en,P0)={report['C_data_en_p0']:.4f} "
            f"required_keys={report['required_ui_keys']} required_p0={report['required_p0_records']} "
            f"catalogs(en={report['en_catalog_entries']}, vi={report['vi_catalog_entries']}) "
            f"violations={len(report['violations'])}"
        )
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
