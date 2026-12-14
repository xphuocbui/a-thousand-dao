#!/usr/bin/env python3
"""Permanent multi-implementation parity matrix static CI gate (<0.2s).

Catches cross-language schema, enum, and rule drift on the exact commit it happens,
without launching Godot or compiling C++:

  1. ``LogKind`` multi-way sync across:
     - GDScript ``FightLogRow.Kind`` (``src/gameplay/combat/fight/fight_log_row.gd``)
     - GDScript ``NativeFightUnpack.LOG_KIND_BY_NAME`` (``src/gameplay/combat/fight/native/native_unpack.gd``)
     - C++ ``fc::LogKind`` (``native/fight_core/src/effect_runner.hpp``) and ``row_to_array()``
       ``kinds[]`` (``native/fight_core/src/fight_core.cpp``) + C-API ``kKinds[]``
       (``native/fight_core/c_api/fight_c_internal.hpp``)
     - WASM ``write_log_row_wasm()`` ``kKinds[]`` (``native/fight_core/wasm/fight_wasm_api.cpp``)
  2. Resolved-art fields sync between C++ ``unpack_art_base()``
     (``native/fight_core/src/pack_common.hpp``) and WASM ``normalize_resolved_art()``
     (``native/fight_core/wasm/fight_wasm_api.cpp``), including ``extra_elements``.
  3. ``sealing_job`` persisted schema sync between ``Talismans.begin_sealing()``
     (``src/gameplay/crafting/talismans.gd``) and ``QueryTalismans.sealing_job()`` /
     ``_talisman_cache_key()`` (``src/gameplay/session/query_talismans.gd``).
  4. ``BuildPreflightAnalyzer`` <-> ``build_compiler.hpp`` / ``lint_compiled_builds.py``
     key compile-time gate mechanics (``art_tag_grant``, ``root_has``, ``root_lacks``,
     ``only_tag``).
  5. Parser non-vacuity self-test ensuring every extractor returns non-empty sets
     and detects synthetic drift.

Run: ``python -I -W default -m unittest discover -s tests/unit/tools -p test_parity_matrix_static.py -v``
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]

FIGHT_LOG_ROW_PATH = REPO_ROOT / "src/gameplay/combat/fight/fight_log_row.gd"
NATIVE_UNPACK_PATH = REPO_ROOT / "src/gameplay/combat/fight/native/native_unpack.gd"
EFFECT_RUNNER_HPP_PATH = REPO_ROOT / "native/fight_core/src/effect_runner.hpp"
FIGHT_CORE_CPP_PATH = REPO_ROOT / "native/fight_core/src/fight_core.cpp"
FIGHT_C_INTERNAL_HPP_PATH = REPO_ROOT / "native/fight_core/c_api/fight_c_internal.hpp"
FIGHT_WASM_API_CPP_PATH = REPO_ROOT / "native/fight_core/wasm/fight_wasm_api.cpp"
PACK_COMMON_HPP_PATH = REPO_ROOT / "native/fight_core/src/pack_common.hpp"
TALISMANS_GD_PATH = REPO_ROOT / "src/gameplay/crafting/talismans.gd"
QUERY_TALISMANS_GD_PATH = REPO_ROOT / "src/gameplay/session/query_talismans.gd"
PREFLIGHT_ANALYZER_GD_PATH = REPO_ROOT / "src/gameplay/combat/fight/build_preflight_analyzer.gd"
BUILD_COMPILER_HPP_PATH = REPO_ROOT / "native/fight_core/src/build_compiler.hpp"
LINT_COMPILED_BUILDS_PY_PATH = REPO_ROOT / "tools/design/world/lint_compiled_builds.py"

EXPECTED_SEALING_JOB_PERSISTED_KEYS = frozenset(
    {
        "seasons_remaining",
        "pending_resolution",
        "reserved_items",
        "reserved_ink",
        "tier",
        "sealed_art_id",
        "sealed_element",
        "pattern_id",
    }
)

# Documented backwards-compatibility fallbacks for legacy saves predating seasons_remaining.
LEGACY_SEALING_JOB_FALLBACK_KEYS = frozenset({"seasons_total", "seasons_done"})

REQUIRED_PREFLIGHT_GATE_MECHANICS = (
    "art_tag_grant",
    "root_has",
    "root_lacks",
    "only_tag",
)

# ---------------------------------------------------------------------------
# Comment / block helpers
# ---------------------------------------------------------------------------

_CPP_COMMENT_RE = re.compile(r'//[^\n]*|/\*[\s\S]*?\*/')
_GD_COMMENT_RE = re.compile(
    r'("""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\')|#[^\n]*'
)


def strip_cpp_comments(src: str) -> str:
    """Strip C++ // and /* */ comments while preserving string literals cleanly."""
    # Preserve string literals while stripping comments.
    pattern = re.compile(r'("(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\')|//[^\n]*|/\*[\s\S]*?\*/')
    return pattern.sub(lambda m: m.group(1) if m.group(1) is not None else " ", src)


def strip_gd_comments(src: str) -> str:
    """Strip GDScript # comments while preserving string literals."""
    return _GD_COMMENT_RE.sub(lambda m: m.group(1) if m.group(1) is not None else "", src)


def extract_brace_block(src: str, open_brace_idx: int) -> str:
    """Return substring inside matching ``{ ... }`` starting at ``open_brace_idx`` (exclusive)."""
    if open_brace_idx < 0 or open_brace_idx >= len(src) or src[open_brace_idx] != "{":
        raise ValueError(f"Expected '{{' at index {open_brace_idx}")
    depth = 0
    in_str: str | None = None
    escaped = False
    for idx in range(open_brace_idx, len(src)):
        ch = src[idx]
        if in_str is not None:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == in_str:
                in_str = None
            continue
        if ch in ('"', "'"):
            in_str = ch
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return src[open_brace_idx + 1 : idx]
    raise ValueError("Unbalanced braces while extracting block")


def extract_cpp_function_body(src: str, func_sig_pattern: str) -> str:
    """Locate a C++ function definition matching ``func_sig_pattern`` and return its brace-balanced body.

    Skips forward declarations ending in ``;`` before ``{``.
    """
    cleaned = strip_cpp_comments(src)
    for m in re.finditer(func_sig_pattern, cleaned, re.MULTILINE):
        # Scan from the signature match end to find the first '{' or ';' outside nested parens.
        depth = 0
        idx = m.end() - 1
        while idx < len(cleaned):
            ch = cleaned[idx]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth = max(0, depth - 1)
            elif depth == 0 and ch == ";":
                # Forward declaration — keep searching for the definition.
                break
            elif depth == 0 and ch == "{":
                return extract_brace_block(cleaned, idx)
            idx += 1
    raise ValueError(f"C++ function definition not found: {func_sig_pattern}")


def extract_gd_function_body(src: str, func_name: str) -> str:
    """Extract the indented body of a top-level GDScript ``[static] func <func_name>(...)``."""
    lines = strip_gd_comments(src).splitlines()
    hdr_re = re.compile(rf"^(?:static\s+)?func\s+{re.escape(func_name)}\s*\(")
    start_idx = -1
    for i, line in enumerate(lines):
        if hdr_re.match(line):
            start_idx = i
            break
    if start_idx < 0:
        raise ValueError(f"GDScript function not found: {func_name}")
    body_lines: list[str] = []
    # Advance past multi-line parameter list to the ':' line if needed.
    i = start_idx
    while i < len(lines) and ":" not in lines[i]:
        i += 1
    for j in range(i + 1, len(lines)):
        line = lines[j]
        if not line.strip():
            body_lines.append("")
            continue
        if not line[0].isspace():
            break
        body_lines.append(line)
    return "\n".join(body_lines)


# ---------------------------------------------------------------------------
# Specific schema / enum parsers
# ---------------------------------------------------------------------------


def parse_gd_fight_log_row_kinds(src: str) -> list[str]:
    """Parse ``enum Kind { ... }`` in ``fight_log_row.gd`` -> normalized lowercase names."""
    cleaned = strip_gd_comments(src)
    m = re.search(r"\benum\s+Kind\s*\{", cleaned)
    if not m:
        return []
    block = extract_brace_block(cleaned, m.end() - 1)
    out: list[str] = []
    for raw_item in block.split(","):
        tok = raw_item.strip().split("=")[0].strip()
        if tok and re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", tok):
            out.append(tok.lower())
    return out


def parse_gd_native_unpack_log_kinds(src: str) -> dict[str, str]:
    """Parse ``const LOG_KIND_BY_NAME := { ... }`` -> ``{name: enum_member_lower}``."""
    cleaned = strip_gd_comments(src)
    m = re.search(r"\bconst\s+LOG_KIND_BY_NAME\b[^=]*=\s*\{", cleaned)
    if not m:
        return {}
    block = extract_brace_block(cleaned, m.end() - 1)
    pairs = re.findall(r'"([a-z0-9_]+)"\s*:\s*FightLogRow\.Kind\.([A-Z0-9_]+)', block)
    return {k: v.lower() for k, v in pairs}


def parse_cpp_log_kind_enum(src: str) -> list[str]:
    """Parse ``enum LogKind { LK_PULSE, ... }`` -> ordered normalized lowercase names."""
    cleaned = strip_cpp_comments(src)
    m = re.search(r"\benum\s+LogKind\s*\{", cleaned)
    if not m:
        return []
    block = extract_brace_block(cleaned, m.end() - 1)
    out: list[str] = []
    for raw_item in block.split(","):
        tok = raw_item.strip().split("=")[0].strip()
        if not tok:
            continue
        if tok.startswith("LK_"):
            out.append(tok[3:].lower())
    return out


def parse_cpp_string_table_in_func(src: str, func_sig_pattern: str, table_var: str) -> list[str]:
    """Parse ``static const char *<table_var>[] = { "a", "b", ... }`` inside a C++ function."""
    body = extract_cpp_function_body(src, func_sig_pattern)
    m = re.search(rf"\b{re.escape(table_var)}\s*\[\s*\]\s*=\s*\{{", body)
    if not m:
        return []
    block = extract_brace_block(body, m.end() - 1)
    return re.findall(r'"([a-z0-9_]+)"', block)


def parse_pack_common_art_base_keys(src: str) -> set[str]:
    """Extract all resolved-art dictionary keys read from ``ad`` inside ``unpack_art_base()``."""
    body = extract_cpp_function_body(src, r"\binline\s+bool\s+unpack_art_base\s*\(")
    keys: set[str] = set()
    # Matches detail::try_get_field<Adapter>(ad, "key", ...), try_get_non_nil<Adapter>(ad, "key", ...),
    # r.num(ad, "key"), r.num_or(ad, "key", ...), r.str_or(ad, "key", ...), r.flag(ad, "key"), r.flag_or(ad, "key", ...)
    for m in re.finditer(
        r'(?:try_get_field|try_get_non_nil|Adapter::has|Adapter::get|r\.(?:num_or|num|str_or|flag_or|flag|has|read_doubles))\s*(?:<[^>]+>)?\s*\(\s*ad\s*,\s*"([a-zA-Z0-9_]+)"',
        body,
    ):
        keys.add(m.group(1))
    return keys


def parse_wasm_normalize_resolved_art_keys(src: str) -> tuple[set[str], set[str]]:
    """Return ``(emitted_keys, read_keys)`` inside ``normalize_resolved_art()``."""
    body = extract_cpp_function_body(src, r"\binline\s+fc::json::JsonVal\s+normalize_resolved_art\s*\(")
    emitted = set(re.findall(r'out\.obj_set\s*\(\s*"([a-zA-Z0-9_]+)"', body))
    read_keys = set(
        re.findall(r'(?:a\.find|jstr|jnum|jbool)\s*\(\s*(?:a\s*,\s*)?"([a-zA-Z0-9_]+)"', body)
    )
    return emitted, read_keys


def parse_begin_sealing_persisted_keys(src: str) -> set[str]:
    """Parse dictionary keys written to ``c.sealing_job = { ... }`` in ``Talismans.begin_sealing()``."""
    body = extract_gd_function_body(src, "begin_sealing")
    m = re.search(r"\bc\.sealing_job\s*=\s*\{", body)
    if not m:
        return set()
    block = extract_brace_block(body, m.end() - 1)
    return set(re.findall(r'"([a-zA-Z0-9_]+)"\s*:', block))


def parse_gd_dict_read_keys(body: str, var_name: str) -> set[str]:
    """Parse all ``<var>.get("key", ...)``, ``<var>.has("key")``, and ``<var>["key"]`` reads."""
    keys: set[str] = set()
    for m in re.finditer(rf'\b{re.escape(var_name)}\.(?:get|has)\s*\(\s*"([a-zA-Z0-9_]+)"', body):
        keys.add(m.group(1))
    for m in re.finditer(rf'\b{re.escape(var_name)}\s*\[\s*"([a-zA-Z0-9_]+)"\s*\]', body):
        keys.add(m.group(1))
    return keys


def find_present_tokens_in_code(cleaned_src: str, tokens: tuple[str, ...]) -> set[str]:
    """Return the subset of ``tokens`` that appear as identifiers or string keys in ``cleaned_src``."""
    found: set[str] = set()
    for tok in tokens:
        if re.search(rf'(?:["\']{re.escape(tok)}["\']|\b{re.escape(tok)}\b)', cleaned_src):
            found.add(tok)
    return found


# ---------------------------------------------------------------------------
# CI Gate Test Suite
# ---------------------------------------------------------------------------


class ParityMatrixStaticGateTest(unittest.TestCase):
    def test_log_kind_four_way_sync(self) -> None:
        gd_enum = parse_gd_fight_log_row_kinds(FIGHT_LOG_ROW_PATH.read_text(encoding="utf-8"))
        gd_unpack = parse_gd_native_unpack_log_kinds(NATIVE_UNPACK_PATH.read_text(encoding="utf-8"))
        cpp_enum = parse_cpp_log_kind_enum(EFFECT_RUNNER_HPP_PATH.read_text(encoding="utf-8"))
        cpp_gdext_kinds = parse_cpp_string_table_in_func(
            FIGHT_CORE_CPP_PATH.read_text(encoding="utf-8"),
            r"\bArray\s+row_to_array\s*\(",
            "kinds",
        )
        cpp_capi_kinds = parse_cpp_string_table_in_func(
            FIGHT_C_INTERNAL_HPP_PATH.read_text(encoding="utf-8"),
            r"\binline\s+void\s+write_log_row\s*\(",
            "kKinds",
        )
        wasm_kinds = parse_cpp_string_table_in_func(
            FIGHT_WASM_API_CPP_PATH.read_text(encoding="utf-8"),
            r"\binline\s+void\s+write_log_row_wasm\s*\(",
            "kKinds",
        )

        # Non-empty & duplicate guards
        self.assertGreaterEqual(len(gd_enum), 20, f"Suspiciously small FightLogRow.Kind: {gd_enum}")
        self.assertEqual(len(gd_enum), len(set(gd_enum)), f"Duplicate FightLogRow.Kind entries: {gd_enum}")
        self.assertEqual(len(cpp_enum), len(set(cpp_enum)), f"Duplicate fc::LogKind entries: {cpp_enum}")
        self.assertEqual(len(wasm_kinds), len(set(wasm_kinds)), f"Duplicate WASM kKinds entries: {wasm_kinds}")

        # Exact set parity across all implementations
        expected_set = set(cpp_enum)
        self.assertEqual(
            set(gd_enum),
            expected_set,
            f"FightLogRow.Kind drifted from fc::LogKind: only_gd={set(gd_enum) - expected_set}, only_cpp={expected_set - set(gd_enum)}",
        )
        self.assertEqual(
            set(gd_unpack.keys()),
            expected_set,
            f"NativeFightUnpack.LOG_KIND_BY_NAME drifted from fc::LogKind: only_unpack={set(gd_unpack.keys()) - expected_set}, only_cpp={expected_set - set(gd_unpack.keys())}",
        )
        for name, mapped_enum in gd_unpack.items():
            self.assertEqual(
                name,
                mapped_enum,
                f"LOG_KIND_BY_NAME['{name}'] maps to mismatched FightLogRow.Kind.{mapped_enum.upper()}",
            )

        # Positional order parity for C++ enum-indexed lookup tables (kinds[r.kind] / kKinds[kind_idx])
        self.assertEqual(
            cpp_gdext_kinds,
            cpp_enum,
            "fight_core.cpp row_to_array() kinds[] order/content drifted from fc::LogKind",
        )
        self.assertEqual(
            cpp_capi_kinds,
            cpp_enum,
            "fight_c_internal.hpp write_log_row() kKinds[] order/content drifted from fc::LogKind",
        )
        self.assertEqual(
            wasm_kinds,
            cpp_enum,
            "fight_wasm_api.cpp write_log_row_wasm() kKinds[] order/content drifted from fc::LogKind",
        )

    def test_resolved_art_fields_sync_pack_common_and_wasm(self) -> None:
        pack_keys = parse_pack_common_art_base_keys(PACK_COMMON_HPP_PATH.read_text(encoding="utf-8"))
        wasm_emitted, wasm_read = parse_wasm_normalize_resolved_art_keys(
            FIGHT_WASM_API_CPP_PATH.read_text(encoding="utf-8")
        )

        self.assertGreaterEqual(len(pack_keys), 30, f"Expected >=30 unpack_art_base keys, got {sorted(pack_keys)}")
        self.assertGreaterEqual(
            len(wasm_emitted), 30, f"Expected >=30 normalize_resolved_art keys, got {sorted(wasm_emitted)}"
        )

        missing_in_wasm = sorted(pack_keys - wasm_emitted)
        self.assertEqual(
            missing_in_wasm,
            [],
            f"normalize_resolved_art() in fight_wasm_api.cpp is missing canonical fields read by unpack_art_base(): {missing_in_wasm}",
        )
        self.assertIn("extra_elements", pack_keys, "unpack_art_base() must read extra_elements")
        self.assertIn("extra_elements", wasm_emitted, "normalize_resolved_art() must emit extra_elements")
        self.assertIn("extra_elements", wasm_read, "normalize_resolved_art() must read extra_elements from input")

    def test_sealing_job_schema_sync_talismans_and_query(self) -> None:
        persisted_keys = parse_begin_sealing_persisted_keys(TALISMANS_GD_PATH.read_text(encoding="utf-8"))
        self.assertEqual(
            persisted_keys,
            EXPECTED_SEALING_JOB_PERSISTED_KEYS,
            f"Talismans.begin_sealing() persisted keys drifted: got {sorted(persisted_keys)}, expected {sorted(EXPECTED_SEALING_JOB_PERSISTED_KEYS)}",
        )

        query_src = QUERY_TALISMANS_GD_PATH.read_text(encoding="utf-8")
        sealing_job_body = extract_gd_function_body(query_src, "sealing_job")
        query_read_keys = parse_gd_dict_read_keys(sealing_job_body, "raw")
        self.assertGreaterEqual(
            len(query_read_keys),
            5,
            f"Expected >=5 sealing_job key reads in QueryTalismans.sealing_job(), got {sorted(query_read_keys)}",
        )

        canonical_query_reads = query_read_keys - LEGACY_SEALING_JOB_FALLBACK_KEYS
        unknown_reads = sorted(canonical_query_reads - persisted_keys)
        self.assertEqual(
            unknown_reads,
            [],
            f"QueryTalismans.sealing_job() reads non-persisted keys not written by Talismans.begin_sealing(): {unknown_reads}",
        )

        # Also verify the read-cache key signature stays aligned with persisted sealing_job keys.
        cache_key_body = extract_gd_function_body(query_src, "_talisman_cache_key")
        cache_read_keys = parse_gd_dict_read_keys(cache_key_body, "sjd")
        self.assertGreaterEqual(len(cache_read_keys), 5, f"Expected >=5 sjd key reads, got {sorted(cache_read_keys)}")
        unknown_cache_reads = sorted((cache_read_keys - LEGACY_SEALING_JOB_FALLBACK_KEYS) - persisted_keys)
        self.assertEqual(
            unknown_cache_reads,
            [],
            f"QueryTalismans._talisman_cache_key() reads non-persisted keys: {unknown_cache_reads}",
        )

    def test_build_preflight_analyzer_and_compiler_gate_coverage(self) -> None:
        preflight_code = strip_gd_comments(PREFLIGHT_ANALYZER_GD_PATH.read_text(encoding="utf-8"))
        compiler_code = strip_cpp_comments(BUILD_COMPILER_HPP_PATH.read_text(encoding="utf-8"))
        lint_code = LINT_COMPILED_BUILDS_PY_PATH.read_text(encoding="utf-8")

        preflight_found = find_present_tokens_in_code(preflight_code, REQUIRED_PREFLIGHT_GATE_MECHANICS)
        compiler_found = find_present_tokens_in_code(compiler_code, REQUIRED_PREFLIGHT_GATE_MECHANICS)

        self.assertEqual(
            preflight_found,
            set(REQUIRED_PREFLIGHT_GATE_MECHANICS),
            f"build_preflight_analyzer.gd missing gate mechanics: {sorted(set(REQUIRED_PREFLIGHT_GATE_MECHANICS) - preflight_found)}",
        )
        self.assertEqual(
            compiler_found,
            set(REQUIRED_PREFLIGHT_GATE_MECHANICS),
            f"build_compiler.hpp missing gate mechanics: {sorted(set(REQUIRED_PREFLIGHT_GATE_MECHANICS) - compiler_found)}",
        )

        # Also verify lint_compiled_builds.py retains its core compile-time gate checks alongside preflight.
        lint_found = find_present_tokens_in_code(lint_code, ("only_tag", "root_has"))
        self.assertEqual(
            lint_found,
            {"only_tag", "root_has"},
            f"lint_compiled_builds.py missing expected core lint checks: {sorted({'only_tag', 'root_has'} - lint_found)}",
        )

    def test_parsers_extract_non_empty_sets_and_detect_synthetic_drift(self) -> None:
        # 1. Verify real repo extractions are all genuinely non-empty (no vacuous set() == set()).
        self.assertTrue(parse_gd_fight_log_row_kinds(FIGHT_LOG_ROW_PATH.read_text(encoding="utf-8")))
        self.assertTrue(parse_gd_native_unpack_log_kinds(NATIVE_UNPACK_PATH.read_text(encoding="utf-8")))
        self.assertTrue(parse_cpp_log_kind_enum(EFFECT_RUNNER_HPP_PATH.read_text(encoding="utf-8")))
        self.assertTrue(
            parse_cpp_string_table_in_func(
                FIGHT_WASM_API_CPP_PATH.read_text(encoding="utf-8"),
                r"\binline\s+void\s+write_log_row_wasm\s*\(",
                "kKinds",
            )
        )
        self.assertTrue(parse_pack_common_art_base_keys(PACK_COMMON_HPP_PATH.read_text(encoding="utf-8")))
        wasm_emitted, wasm_read = parse_wasm_normalize_resolved_art_keys(
            FIGHT_WASM_API_CPP_PATH.read_text(encoding="utf-8")
        )
        self.assertTrue(wasm_emitted)
        self.assertTrue(wasm_read)
        self.assertTrue(parse_begin_sealing_persisted_keys(TALISMANS_GD_PATH.read_text(encoding="utf-8")))

        # 2. Negative controls: confirm parsers catch synthetic drift and ignore commented-out tokens.
        synth_enum = "enum LogKind {\n\tLK_PULSE,\n\t// LK_COMMENTED_OUT,\n\tLK_MISS\n};\n"
        self.assertEqual(parse_cpp_log_kind_enum(synth_enum), ["pulse", "miss"])

        synth_gd_enum = "enum Kind {\n\tPULSE,\n\t# FAKE_COMMENT\n\tHIT,\n\tMISS\n}\n"
        self.assertEqual(parse_gd_fight_log_row_kinds(synth_gd_enum), ["pulse", "hit", "miss"])
        self.assertNotEqual(set(parse_gd_fight_log_row_kinds(synth_gd_enum)), set(parse_cpp_log_kind_enum(synth_enum)))

        synth_pack = (
            'inline bool unpack_art_base(const Constants &k, const Val &ad, ArtDef &a, std::string &err) {\n'
            '    a.c = r.num(ad, "c");\n'
            '    // r.num(ad, "ignored_comment_field");\n'
            '    if (detail::try_get_non_nil<Adapter>(ad, "extra_elements", v)) {}\n'
            '}\n'
        )
        self.assertEqual(parse_pack_common_art_base_keys(synth_pack), {"c", "extra_elements"})

        synth_wasm = (
            'inline fc::json::JsonVal normalize_resolved_art(const fc::json::JsonVal &a);\n'
            'inline fc::json::JsonVal decoy(const fc::json::JsonVal &a) { out.obj_set("decoy", x); return out; }\n'
            'inline fc::json::JsonVal normalize_resolved_art(const fc::json::JsonVal &a) {\n'
            '    out.obj_set("c", JsonVal::make_double(jnum(a, "c", 0.0)));\n'
            '    return out;\n'
            '}\n'
        )
        emitted_s, read_s = parse_wasm_normalize_resolved_art_keys(synth_wasm)
        self.assertEqual(emitted_s, {"c"})
        self.assertEqual(read_s, {"c"})
        self.assertEqual(parse_pack_common_art_base_keys(synth_pack) - emitted_s, {"extra_elements"})

        synth_sealing = (
            'func begin_sealing(c: Character) -> Dictionary:\n'
            '\tc.sealing_job = {\n'
            '\t\t"tier": 2,\n'
            '\t\t# "commented_key": 1,\n'
            '\t\t"seasons_remaining": 3\n'
            '\t}\n'
            '\treturn {}\n'
        )
        self.assertEqual(parse_begin_sealing_persisted_keys(synth_sealing), {"tier", "seasons_remaining"})

        synth_comment_only_gate = "# only_tag root_has root_lacks art_tag_grant\nfunc noop() -> void:\n\tpass\n"
        self.assertEqual(
            find_present_tokens_in_code(strip_gd_comments(synth_comment_only_gate), REQUIRED_PREFLIGHT_GATE_MECHANICS),
            set(),
        )


if __name__ == "__main__":
    unittest.main()
