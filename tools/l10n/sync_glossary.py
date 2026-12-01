#!/usr/bin/env python3
"""Deterministic glossary SSOT validator and sync helper (tools/l10n/sync_glossary.py).

Reads assets/data/glossary.json (schema_version >= 1) as the single machine-readable
source of truth for the 5-tier Hán-Việt taxonomy (design/gdd/localization.md Rule 13,
ADR-0010) and validates or regenerates synchronized outputs:
  - --check (default): validates glossary.json schema, UTF-8 NFC normalization,
    ui_terms.json term/wiki [[key|shown]] and [[key]] cross-links, and reports
    drift without modifying any files.
  - --write-ui-terms: updates assets/data/ui_terms.json "terms" entries from
    glossary.json terms where wiki_enabled == true (preserving "wiki" entries).
  - --render-markdown: prints generated Markdown tables for design/glossary.md
    to stdout (or --output <path>).

Standard-library Python 3 only; compatible with `python -I`.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import unicodedata
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_GLOSSARY = REPO_ROOT / "assets" / "data" / "glossary.json"
DEFAULT_UI_TERMS = REPO_ROOT / "assets" / "data" / "ui_terms.json"

VALID_TIERS = ("1a", "1b", "2", "3", "4", "5")
REQUIRED_TERM_FIELDS = (
    "id",
    "tier",
    "en",
    "en_prose_case",
    "vi",
    "zh_cn",
    "zh_tw",
    "han_tu",
    "en_rich_format",
    "context_notes",
    "forbidden_aliases",
    "wiki_enabled",
    "wiki_summary_en",
    "wiki_summary_vi",
    "wiki_body_en",
    "wiki_body_vi",
)
WIKI_LINK_RE = re.compile(r"\[\[([A-Za-z0-9_]+)(?:\|[^\]]+)?\]\]")


def is_valid_schema_version(value: Any) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and value >= 1


def load_json_nfc(path: Path) -> Any:
    raw = path.read_text(encoding="utf-8")
    return json.loads(raw)


def check_nfc_strings(obj: Any, path_prefix: str, errors: list[str]) -> None:
    if isinstance(obj, str):
        if unicodedata.normalize("NFC", obj) != obj:
            errors.append(f"[NFC] {path_prefix}: string is not UTF-8 NFC normalized")
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            check_nfc_strings(item, f"{path_prefix}[{idx}]", errors)
    elif isinstance(obj, dict):
        for k, v in obj.items():
            if isinstance(k, str) and unicodedata.normalize("NFC", k) != k:
                errors.append(f"[NFC] {path_prefix}.{k}: key is not UTF-8 NFC normalized")
            check_nfc_strings(v, f"{path_prefix}.{k}", errors)


def validate_glossary(glossary: Any, source_label: str = "assets/data/glossary.json") -> tuple[dict[str, dict[str, Any]], list[str]]:
    errors: list[str] = []
    by_id: dict[str, dict[str, Any]] = {}
    if not isinstance(glossary, dict):
        return by_id, [f"[SCHEMA] {source_label}: root must be a JSON object"]
    if not is_valid_schema_version(glossary.get("schema_version")):
        errors.append(f"[SCHEMA_VERSION] {source_label}: schema_version must be integer >= 1")

    check_nfc_strings(glossary, source_label, errors)

    tiers_meta = glossary.get("tiers")
    if not isinstance(tiers_meta, dict):
        errors.append(f"[SCHEMA] {source_label}: missing 'tiers' object")
    else:
        for t in VALID_TIERS:
            if t not in tiers_meta:
                errors.append(f"[SCHEMA] {source_label}: tiers missing required tier '{t}'")

    exemptions = glossary.get("exemptions")
    if not isinstance(exemptions, dict):
        errors.append(f"[SCHEMA] {source_label}: missing 'exemptions' object")

    terms = glossary.get("terms")
    if not isinstance(terms, list) or not terms:
        errors.append(f"[SCHEMA] {source_label}: 'terms' must be a non-empty array")
        return by_id, errors

    seen_tiers: set[str] = set()
    for idx, term in enumerate(terms):
        loc = f"{source_label}:terms[{idx}]"
        if not isinstance(term, dict):
            errors.append(f"[SCHEMA] {loc}: term must be an object")
            continue
        for field in REQUIRED_TERM_FIELDS:
            if field not in term:
                errors.append(f"[SCHEMA] {loc}: missing required field '{field}'")
        tid = term.get("id")
        if not isinstance(tid, str) or not tid:
            errors.append(f"[SCHEMA] {loc}: 'id' must be a non-empty string")
            continue
        if tid in by_id:
            errors.append(f"[SCHEMA] {loc}: duplicate term id '{tid}'")
            continue
        tier = term.get("tier")
        if tier not in VALID_TIERS:
            errors.append(f"[SCHEMA] {loc} ({tid}): invalid tier '{tier}' (expected one of {VALID_TIERS})")
        else:
            seen_tiers.add(tier)
        if not isinstance(term.get("forbidden_aliases"), list):
            errors.append(f"[SCHEMA] {loc} ({tid}): 'forbidden_aliases' must be an array")
        if not isinstance(term.get("wiki_enabled"), bool):
            errors.append(f"[SCHEMA] {loc} ({tid}): 'wiki_enabled' must be a boolean")
        by_id[tid] = term

    for t in VALID_TIERS:
        if t not in seen_tiers:
            errors.append(f"[SCHEMA] {source_label}: no glossary terms defined for tier '{t}'")

    # Validate [[key|shown]] / [[key]] links inside glossary wiki bodies
    for tid, term in by_id.items():
        for field in ("wiki_body_en", "wiki_body_vi"):
            val = term.get(field, "")
            if isinstance(val, str):
                for m in WIKI_LINK_RE.finditer(val):
                    target = m.group(1)
                    if target not in by_id:
                        errors.append(
                            f"[BROKEN_LINK] {source_label}:{tid}.{field}: [[{target}]] does not resolve to any glossary term"
                        )
    return by_id, errors


def validate_ui_terms_links(
    ui_terms: Any,
    glossary_by_id: dict[str, dict[str, Any]],
    source_label: str = "assets/data/ui_terms.json",
) -> list[str]:
    errors: list[str] = []
    if not isinstance(ui_terms, dict):
        return [f"[SCHEMA] {source_label}: root must be a JSON object"]
    if not is_valid_schema_version(ui_terms.get("schema_version")):
        errors.append(f"[SCHEMA_VERSION] {source_label}: schema_version must be integer >= 1")

    check_nfc_strings(ui_terms, source_label, errors)

    terms = ui_terms.get("terms")
    if not isinstance(terms, dict):
        errors.append(f"[SCHEMA] {source_label}: missing 'terms' object")
        return errors

    valid_targets = set(glossary_by_id.keys()) | set(terms.keys())

    for key, entry in terms.items():
        if key not in glossary_by_id:
            errors.append(f"[GLOSSARY_SYNC] {source_label}:terms.{key} is missing from assets/data/glossary.json")
        if not isinstance(entry, dict):
            errors.append(f"[SCHEMA] {source_label}:terms.{key} must be an object")
            continue
        for field in ("title", "summary", "body", "fact"):
            val = entry.get(field)
            if isinstance(val, str):
                for m in WIKI_LINK_RE.finditer(val):
                    target = m.group(1)
                    if target not in valid_targets:
                        errors.append(
                            f"[BROKEN_LINK] {source_label}:terms.{key}.{field}: [[{target}]] does not resolve"
                        )

    wiki = ui_terms.get("wiki", {})
    if isinstance(wiki, dict):
        for wkey, entry in wiki.items():
            if not isinstance(entry, dict):
                continue
            for field in ("title", "summary", "body"):
                val = entry.get(field)
                if isinstance(val, str):
                    for m in WIKI_LINK_RE.finditer(val):
                        target = m.group(1)
                        if target not in valid_targets:
                            errors.append(
                                f"[BROKEN_LINK] {source_label}:wiki.{wkey}.{field}: [[{target}]] does not resolve"
                            )
    return errors


def render_markdown(glossary: dict[str, Any]) -> str:
    lines: list[str] = [
        "# Glossary (Generated from assets/data/glossary.json)",
        "",
    ]
    tiers_meta = glossary.get("tiers", {})
    terms = glossary.get("terms", [])
    for tier in VALID_TIERS:
        meta = tiers_meta.get(tier, {})
        tname = meta.get("name", f"Tier {tier}")
        tier_terms = [t for t in terms if t.get("tier") == tier]
        if not tier_terms:
            continue
        lines.append(f"## Tier {tier} — {tname}")
        lines.append("")
        lines.append("| ID | English | Hán-Việt (`vi`) | Hán tự | Rich EN Format | Notes |")
        lines.append("|---|---|---|---|---|---|")
        for t in tier_terms:
            notes = str(t.get("context_notes", "")).replace("|", "\\|")
            lines.append(
                f"| `{t['id']}` | {t['en']} | {t['vi']} | {t['han_tu']} | {t['en_rich_format']} | {notes} |"
            )
        lines.append("")
    return unicodedata.normalize("NFC", "\n".join(lines))


def sync_ui_terms(glossary_by_id: dict[str, dict[str, Any]], ui_terms_path: Path) -> dict[str, Any]:
    existing = load_json_nfc(ui_terms_path) if ui_terms_path.exists() else {"schema_version": 1, "terms": {}, "wiki": {}}
    out_terms: dict[str, Any] = dict(existing.get("terms", {}))
    for tid, term in glossary_by_id.items():
        if not term.get("wiki_enabled", False):
            continue
        if tid in out_terms:
            continue
        out_terms[tid] = {
            "title": term["en_rich_format"],
            "summary": term["wiki_summary_en"],
            "body": term["wiki_body_en"],
        }
    existing["schema_version"] = max(1, int(existing.get("schema_version", 1)))
    existing["terms"] = out_terms
    return existing


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate and sync assets/data/glossary.json SSOT.")
    parser.add_argument("--glossary", type=Path, default=DEFAULT_GLOSSARY, help="Path to glossary.json")
    parser.add_argument("--ui-terms", type=Path, default=DEFAULT_UI_TERMS, help="Path to ui_terms.json")
    parser.add_argument("--check", action="store_true", help="Validate schema and cross-links (default mode)")
    parser.add_argument("--write-ui-terms", action="store_true", help="Add missing wiki_enabled terms to ui_terms.json")
    parser.add_argument("--render-markdown", action="store_true", help="Render Markdown glossary tables")
    parser.add_argument("--output", type=Path, default=None, help="Output file for --render-markdown")
    args = parser.parse_args(argv)

    glossary = load_json_nfc(args.glossary)
    by_id, errors = validate_glossary(glossary, str(args.glossary))

    if args.ui_terms.exists():
        ui_terms = load_json_nfc(args.ui_terms)
        errors.extend(validate_ui_terms_links(ui_terms, by_id, str(args.ui_terms)))

    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        return 1

    if args.write_ui_terms:
        updated = sync_ui_terms(by_id, args.ui_terms)
        payload = unicodedata.normalize("NFC", json.dumps(updated, ensure_ascii=False, indent=2) + "\n")
        args.ui_terms.write_text(payload, encoding="utf-8")

    if args.render_markdown:
        md = render_markdown(glossary)
        if args.output is not None:
            args.output.write_text(md, encoding="utf-8")
        else:
            sys.stdout.write(md)
    else:
        print(f"OK: glossary.json ({len(by_id)} terms across {len(VALID_TIERS)} tiers) and ui_terms.json cross-links verified.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
