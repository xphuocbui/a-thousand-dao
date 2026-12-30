#!/usr/bin/env python3
"""Fast inner-loop and CI gate checker for the v2/ Rust + Electron/Web workspace.

    python -I v2/tools/v2_check.py                          fast inner loop (< 15 s target)
    python -I v2/tools/v2_check.py --crate sim-core         scope cargo check/clippy to one crate
    python -I v2/tools/v2_check.py --check-locks            enforce write-lock policy on locked paths
    python -I v2/tools/v2_check.py --only sizes,banned,code-map [--json]
    python -I v2/tools/v2_check.py --ci [--json]            full CI gate suite
    python -I v2/tools/v2_check.py --sync-code-map          regenerate v2/code-map.md from v2/code-map.json
    python -I v2/tools/v2_check.py --list                   list available gates

Split modules:
  - `v2_check_scanners.py`: Rust/JS/TOML comment, string, regex-literal, and `#[cfg(test)]` scanners
  - `v2_check_codemap.py`: `v2/code-map.json` validation & `v2/code-map.md` rendering

Exit codes: 0 all selected gates passed/skipped, 1 a gate failed, 2 bad usage.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import difflib
import fnmatch
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Callable, Optional

_TOOLS_DIR = Path(__file__).resolve().parent
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from v2_check_codemap import CODE_MAP_JSON, CODE_MAP_MD, render_code_map_md, sync_code_map, validate_code_map
from v2_check_scanners import scan_rust, strip_js_comments_and_strings, strip_rust_cfg_test, strip_toml_comments

REPO_ROOT = Path(__file__).resolve().parents[2]
V2_ROOT = REPO_ROOT / "v2"
GENERATED_BRIDGE_REL = "v2/packages/bridge-types/src/generated/"
BRIDGE_TYPES_DIR = V2_ROOT / "packages" / "bridge-types"

PASS, FAIL, SKIP = "PASS", "FAIL", "SKIP"

RUST_PROD_LOC_LIMIT = 780
TS_PROD_LOC_LIMIT = 600
WAIVER_LOC_LIMIT = 1500
WAIVER_HEADER_LINES = 20
CMD_TIMEOUT_S = 300
GIT_TIMEOUT_S = 30

SKIP_DIRS = frozenset({
    ".targets",
    "target",
    "node_modules",
    "dist",
    "build",
    ".turbo",
    ".vite",
    "__pycache__",
    "pkg",
    "native",
})
SIZE_EXTS = frozenset({".rs", ".ts", ".tsx", ".css"})
DESKTOP_SRC_JS_PREFIX = "v2/apps/desktop/src/"
SIM_API_BINDINGS_PREFIX = "v2/crates/sim-api/bindings/"
TEST_FILE_PATTERNS = (
    "*_tests.rs",
    "*_tests_*.rs",
    "*_test.rs",
    "*.test.ts",
    "*.test.tsx",
    "*.spec.ts",
    "*.spec.tsx",
    "*.test.js",
    "*.test.mjs",
    "test-*.mjs",
)
JS_EXTS = frozenset({".ts", ".tsx", ".js", ".mjs", ".cjs"})
TS_EXTS = frozenset({".ts", ".tsx"})
LOC_WAIVER_RE = re.compile(r"(?://|/\*)[ \t]*LOC-WAIVER:[ \t]*(\S.*?)(?:\*/|$)", re.MULTILINE)

# Note: Superset of the 4 core paths listed in `v2/AGENTS.md` §5 to additionally protect
# Cargo manifests, parity manifests, mutation gates, and checker scripts.
LOCKED_PATTERNS = (
    "v2/tests/sim-oracle-tests/**",
    "v2/Cargo.toml",
    "v2/crates/*/Cargo.toml",
    "v2/edge/*/Cargo.toml",
    "v2/tools/oracle*.py",
    "v2/tools/run_mutation_gate.py",
    "v2/tools/run_rust_mutation_gate.py",
    "v2/tools/v2_check*.py",
    "v2/parity/**",
    "v2/clippy.toml",
    "v2/eslint.config.mjs",
)

APPROVED_CLIPPY_ALLOWS: frozenset[tuple[str, str]] = frozenset({
    ("v2/crates/sim-session/tests/perf_ratchet.rs", "disallowed_types"),
    ("v2/crates/sim-session/tests/perf_ratchet.rs", "disallowed_methods"),
    ("v2/crates/sim-session/tests/soak_35_checks.rs", "disallowed_types"),
    ("v2/crates/sim-session/tests/soak_35_checks.rs", "disallowed_methods"),
    ("v2/edge/sim-cli/src/fight_batch_cmd.rs", "disallowed_types"),
    ("v2/edge/sim-cli/src/fight_batch_cmd.rs", "disallowed_methods"),
    ("v2/edge/sim-cli/src/main.rs", "disallowed_types"),
    ("v2/edge/sim-cli/src/main.rs", "disallowed_methods"),
    ("v2/edge/sim-cli/src/rate_cast_cmd.rs", "disallowed_types"),
    ("v2/edge/sim-cli/src/rate_cast_cmd.rs", "disallowed_methods"),
    ("v2/edge/sim-cli/src/soak_cmd.rs", "disallowed_types"),
    ("v2/edge/sim-cli/src/soak_cmd.rs", "disallowed_methods"),
})

SLOTMAP_RE = re.compile(r"\bslotmap\b")
DENY_TOML_CRATE_RE = re.compile(
    r"(?m)^\s*(zstd(?:-safe|-sys)?|openssl(?:-sys)?|getrandom|rand|tsify(?:-next)?|tokio|async-std|smol|chrono|time|uuid|reqwest|hyper|curl|parking_lot)\s*="
    r"|\bpackage\s*=\s*\"(zstd(?:-safe|-sys)?|openssl(?:-sys)?|getrandom|rand|tsify(?:-next)?|tokio|async-std|smol|chrono|time|uuid|reqwest|hyper|curl|parking_lot)\""
)
STD_HASH_TYPE_RE = re.compile(r"\bstd::collections::(?:Hash(?:Map|Set)\b|\{[^}]*\bHash(?:Map|Set)\b)")
BUFFER_FROM_EXT_RE = re.compile(r"\bBuffer::from_external\b")
SEND_SYNC_RE = re.compile(r"\.\s*sendSync\s*\(")
WAIT_FOR_TIMEOUT_RE = re.compile(r"\.\s*waitForTimeout\s*\(")
INNER_HTML_ASSIGN_RE = re.compile(r"\.\s*innerHTML\s*=")
DANGEROUSLY_SET_INNER_HTML_RE = re.compile(r"\bdangerouslySetInnerHTML\b")
SHARED_ARRAY_BUFFER_RE = re.compile(r"\bSharedArrayBuffer\b")
NODE_INTEGRATION_TRUE_RE = re.compile(r"\bnodeIntegration\s*:\s*true\b")
ATTR_IGNORE_RE = re.compile(r"#\[\s*ignore(?:\s*=\s*[^\]]*)?\s*\]")
ALLOW_OR_EXPECT_RE = re.compile(r"#!?\[\s*(allow|expect)\s*\(([^)]*)\)")
CFG_ATTR_ALLOW_RE = re.compile(r"#!?\[\s*cfg_attr\s*\([^]]*\b(allow|expect)\s*\(([^)]*)\)")
CLIPPY_LINT_RE = re.compile(r"\bclippy::([a-z0-9_]+)\b")
UNSAFE_OR_WARNINGS_RE = re.compile(r"\b(unsafe_code|warnings)\b")
AS_ANY_RE = re.compile(r"\bas\s+any\b")
AS_UNKNOWN_AS_RE = re.compile(r"\bas\s+unknown\s+as\b")
TS_IGNORE_RE = re.compile(r"@ts-ignore\b")
TS_NOCHECK_RE = re.compile(r"@ts-nocheck\b")

# T-115 / RC24-118: raw controlled text inputs drop Unikey / EVKey Vietnamese keystrokes.
WEB_SRC_PREFIX = "v2/apps/web/src/"
WEB_TESTS_PREFIX = "v2/apps/web/tests/"
COVERAGE_SUMMARY_JSON = V2_ROOT / "parity" / "coverage_summary.json"
WASM_PKG_BIN = V2_ROOT / "edge" / "sim-wasm" / "pkg" / "sim_wasm_bg.wasm"
CARGO_LOCK_GATES = frozenset({
    "cargo", "cargo-clippy", "cargo-nextest", "validate-data", "wasm-check", "ts-rs-drift",
    "binary-freshness", "perf-release",
})
JS_LOCK_GATES = frozenset({"bridge-types-dist", "pnpm-typecheck", "pnpm-lint"})
IME_WAIVER_RE = re.compile(r"(?://|/\*)[ \t]*IME-WAIVER:[ \t]*(?!\*/)\S")
JSX_TEXT_TAG_RE = re.compile(r"<(input|textarea)(?=[\s/>])")
CREATE_TEXT_ELEMENT_RE = re.compile(r"\bcreateElement\(\s*([\"'])(input|textarea)\1\s*,\s*(?=\{)")
JSX_ATTR_NAME_RE = re.compile(r"[A-Za-z_$][\w$:.-]*")
JS_STRING_LITERAL_RE = re.compile(r"\s*([\"'`])([\w-]+)\1\s*")
OBJECT_VALUE_KEY_RE = re.compile(r"[{,]\s*value\s*[:,}]")
OBJECT_TYPE_KEY_RE = re.compile(r"[{,]\s*type\s*:")
# Input types with no free text entry, so no IME can compose into them.
NON_IME_INPUT_TYPES = frozenset({
    "button", "checkbox", "color", "date", "datetime-local", "file", "hidden", "image", "month",
    "number", "radio", "range", "reset", "submit", "time", "week",
})


@dataclasses.dataclass
class GateResult:
    name: str
    status: str
    seconds: float
    note: str = ""
    warnings: list[str] = dataclasses.field(default_factory=list)
    errors: list[str] = dataclasses.field(default_factory=list)
    output: str = ""

    def to_dict(self) -> dict[str, Any]:
        payload: dict[str, Any] = {
            "name": self.name,
            "status": self.status,
            "seconds": round(self.seconds, 3),
            "note": self.note,
            "warnings": self.warnings,
            "errors": self.errors,
        }
        if self.output:
            payload["output"] = self.output
        return payload


def _rel_posix(path: Path) -> str:
    return path.resolve().relative_to(REPO_ROOT.resolve()).as_posix()


def _is_crate_bindings_path(rel_path: str) -> bool:
    norm = rel_path.replace("\\", "/").lstrip("./")
    parts = norm.split("/")
    return len(parts) >= 5 and parts[0] == "v2" and parts[1] == "crates" and parts[3] == "bindings"


def _is_exempt_generated_or_fixture(rel_path: str) -> bool:
    if _is_crate_bindings_path(rel_path):
        return True
    parts = rel_path.replace("\\", "/").lstrip("./").split("/")
    if "fixtures" in parts:
        return True
    for i in range(len(parts) - 1):
        if parts[i] == "src" and parts[i + 1] == "generated":
            return True
    return False


def _is_size_exempt_test_or_bindings(rel_path: str) -> bool:
    """Exempt test files and ts-rs bindings from `gate_sizes()` only (never `gate_banned()`)."""
    norm = rel_path.replace("\\", "/").lstrip("./")
    if _is_crate_bindings_path(norm):
        return True
    parts = norm.split("/")
    dir_parts = parts[:-1]
    if "tests" in dir_parts or "__tests__" in dir_parts:
        return True
    name = parts[-1]
    return any(fnmatch.fnmatch(name, pat) for pat in TEST_FILE_PATTERNS)


def _iter_v2_files(root: Path = V2_ROOT) -> list[Path]:
    if not root.is_dir():
        return []
    found: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIRS)
        for fname in sorted(filenames):
            found.append(Path(dirpath) / fname)
    return found


def _read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def _line_of_offset(text: str, offset: int) -> int:
    return text.count("\n", 0, offset) + 1


def gate_sizes() -> GateResult:
    started = time.monotonic()
    warnings: list[str] = []
    errors: list[str] = []
    checked = 0
    exempt = 0
    for path in _iter_v2_files():
        rel = _rel_posix(path)
        is_desktop_src_js = path.suffix == ".js" and rel.startswith(DESKTOP_SRC_JS_PREFIX)
        if path.suffix not in SIZE_EXTS and not is_desktop_src_js:
            continue
        if _is_exempt_generated_or_fixture(rel) or _is_size_exempt_test_or_bindings(rel):
            exempt += 1
            continue
        checked += 1
        text = _read_text(path)
        header = "\n".join(text.splitlines()[:WAIVER_HEADER_LINES])
        waiver_match = LOC_WAIVER_RE.search(header)
        waived = waiver_match is not None and bool(waiver_match.group(1).strip())
        is_rust = path.suffix == ".rs"
        prod_limit = RUST_PROD_LOC_LIMIT if is_rust else TS_PROD_LOC_LIMIT
        countable = strip_rust_cfg_test(text) if is_rust else text
        loc = len(countable.splitlines()) if countable else 0
        if waived:
            if loc > WAIVER_LOC_LIMIT:
                errors.append(f"{rel}: {loc} LOC (exceeds waiver hard cap {WAIVER_LOC_LIMIT})")
            elif loc > prod_limit:
                warnings.append(f"{rel}: {loc} LOC (LOC-WAIVER active; prod cap {prod_limit}, hard {WAIVER_LOC_LIMIT})")
        elif loc > prod_limit:
            errors.append(f"{rel}: {loc} LOC (exceeds production hard cap {prod_limit}; add LOC-WAIVER only for tables)")
    status = FAIL if errors else PASS
    note = f"{checked} prod file(s) checked, {exempt} exempt, {len(warnings)} warning(s), {len(errors)} error(s)"
    return GateResult("sizes", status, time.monotonic() - started, note, warnings, errors)


def _match_js_brace(raw: str, start: int) -> Optional[tuple[int, str]]:
    """Return (end offset, string/comment-blanked text) of the `{...}` at `start`, or None if unbalanced."""
    for window in (4000, len(raw) - start):
        masked = strip_js_comments_and_strings(raw[start:start + window])
        depth = 0
        for idx, ch in enumerate(masked):
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    return start + idx + 1, masked[:idx + 1]
    return None


def _top_level_keys(masked_object: str) -> str:
    """Blank everything nested inside a `{...}` object literal so only its own keys remain visible."""
    out: list[str] = []
    depth = 0
    for ch in masked_object:
        if ch in "}])":
            depth -= 1
        out.append(ch if depth <= 1 and not (depth == 1 and ch in "}])") else " ")
        if ch in "{[(":
            depth += 1
    return "".join(out[:-1]) + "}"


def _is_text_input_type(tag: str, type_source: Optional[str]) -> bool:
    """True unless `type` is a literal non-text type. A dynamic `type={expr}` counts as text."""
    if tag == "textarea" or type_source is None:
        return True
    literal = JS_STRING_LITERAL_RE.fullmatch(type_source)
    return literal is None or literal.group(2).lower() not in NON_IME_INPUT_TYPES


def _scan_jsx_text_tag(raw: str, tag: str, pos: int) -> tuple[bool, int]:
    """Parse JSX attributes from `pos`; return (is a controlled text entry, end offset). Fails closed."""
    controlled = False
    type_source: Optional[str] = None
    n = len(raw)
    while pos < n:
        ch = raw[pos]
        if ch.isspace() or (ch == "/" and raw[pos + 1:pos + 2] not in ("/", "*")):
            pos += 1
            continue
        if ch == ">":
            return controlled and _is_text_input_type(tag, type_source), pos
        if ch == "/":
            end = raw.find("\n" if raw[pos + 1] == "/" else "*/", pos + 2)
            pos = n if end == -1 else end + (1 if raw[pos + 1] == "/" else 2)
            continue
        if ch == "{":  # `{...spread}`
            block = _match_js_brace(raw, pos)
            if block is None:
                break
            pos, masked = block
            controlled = controlled or OBJECT_VALUE_KEY_RE.search(masked) is not None
            continue
        name = JSX_ATTR_NAME_RE.match(raw, pos)
        if name is None:
            break
        pos = name.end()
        assign = re.compile(r"\s*=\s*").match(raw, pos)
        if assign is None:
            continue
        start = assign.end()
        opener = raw[start:start + 1]
        if opener == "{":
            block = _match_js_brace(raw, start)
            if block is None:
                break
            pos = block[0]
            value_source = raw[start + 1:pos - 1]
        elif opener in ("\"", "'"):
            close = raw.find(opener, start + 1)
            if close == -1:
                break
            pos = close + 1
            value_source = raw[start:pos]
        else:
            break
        if name.group(0) == "value":
            controlled = True
        elif name.group(0) == "type":
            type_source = value_source
    return True, min(pos, n)


def _is_in_comment(raw: str, offset: int) -> bool:
    prefix = raw[raw.rfind("\n", 0, offset) + 1:offset]
    lead = prefix.lstrip()
    if lead.startswith("//") or (lead.startswith("*") and not lead.startswith("*/")):
        return True
    return prefix.rfind("/*") > prefix.rfind("*/")


def _has_ime_waiver(raw: str, start: int, end: int) -> bool:
    """A waiver sits inside the tag, on its first line, or on the line directly above it."""
    line_start = raw.rfind("\n", 0, start) + 1
    prev_line_start = raw.rfind("\n", 0, max(0, line_start - 1)) + 1
    return IME_WAIVER_RE.search(raw, prev_line_start, end) is not None


def scan_controlled_text_inputs(rel: str, raw: str) -> list[str]:
    """Report raw controlled text `<input value>` / `<textarea value>` (T-115 Vietnamese IME safety).

    Use `<UncontrolledTextInput syncValue={x} onRawInput={setX} />` instead, or document an exception with
    `IME-WAIVER: <reason>` in a comment inside the tag or on the line above it.
    """
    hits: list[tuple[int, str]] = []
    for m in JSX_TEXT_TAG_RE.finditer(raw):
        if _is_in_comment(raw, m.start()):
            continue
        controlled, end = _scan_jsx_text_tag(raw, m.group(1), m.end())
        if controlled and not _has_ime_waiver(raw, m.start(), end):
            hits.append((m.start(), m.group(1)))
    for m in CREATE_TEXT_ELEMENT_RE.finditer(raw):
        if _is_in_comment(raw, m.start()):
            continue
        block = _match_js_brace(raw, m.end())
        end = len(raw) if block is None else block[0]
        if block is not None:
            keys = _top_level_keys(block[1])
            type_key = OBJECT_TYPE_KEY_RE.search(keys)
            type_source: Optional[str] = None
            if type_key is not None:
                type_source = raw[m.end() + type_key.end():end - 1].split(",", 1)[0]
            if OBJECT_VALUE_KEY_RE.search(keys) is None or not _is_text_input_type(m.group(2), type_source):
                continue
        if not _has_ime_waiver(raw, m.start(), end):
            hits.append((m.start(), m.group(2)))
    return [
        f"{rel}:{_line_of_offset(raw, offset)}: banned controlled text '<{tag} value=...>' (breaks Vietnamese IME; "
        "use <UncontrolledTextInput syncValue onRawInput> or document 'IME-WAIVER: <reason>')"
        for offset, tag in sorted(hits)
    ]


def gate_banned() -> GateResult:
    started = time.monotonic()
    errors: list[str] = []
    checked = 0
    for path in _iter_v2_files():
        rel = _rel_posix(path)
        is_cargo_toml = path.name == "Cargo.toml"
        if not is_cargo_toml and path.suffix not in (JS_EXTS | {".rs"}):
            continue
        if not is_cargo_toml and _is_exempt_generated_or_fixture(rel):
            continue
        checked += 1
        raw = _read_text(path)
        in_crates = rel.startswith("v2/crates/")
        in_edge = rel.startswith("v2/edge/")

        if is_cargo_toml:
            clean = strip_toml_comments(raw)
            for m in SLOTMAP_RE.finditer(clean):
                errors.append(f"{rel}:{_line_of_offset(clean, m.start())}: banned dependency 'slotmap'")
            for m in DENY_TOML_CRATE_RE.finditer(clean):
                crate_name = m.group(1) or m.group(2)
                errors.append(f"{rel}:{_line_of_offset(clean, m.start())}: banned deny.toml dependency '{crate_name}'")
            continue

        if path.suffix == ".rs":
            code = scan_rust(raw, blank_comments=True, blank_strings=True)
            for m in SLOTMAP_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned pattern 'slotmap'")
            for m in BUFFER_FROM_EXT_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned pattern 'Buffer::from_external'")
            for m in ATTR_IGNORE_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned test suppression '#[ignore]'")
            if in_crates:
                for m in STD_HASH_TYPE_RE.finditer(code):
                    errors.append(
                        f"{rel}:{_line_of_offset(code, m.start())}: banned 'std::collections::{m.group(0).split('::')[-1]}' in crates/"
                    )
            if in_crates or in_edge:
                scope = "crates/" if in_crates else "edge/"
                for attr_re in (ALLOW_OR_EXPECT_RE, CFG_ATTR_ALLOW_RE):
                    for m in attr_re.finditer(code):
                        attr_kind = m.group(1)
                        inner = m.group(2)
                        line = _line_of_offset(code, m.start())
                        for lint_m in CLIPPY_LINT_RE.finditer(inner):
                            lint = lint_m.group(1)
                            if (rel, lint) not in APPROVED_CLIPPY_ALLOWS:
                                errors.append(f"{rel}:{line}: unapproved '#[{attr_kind}(clippy::{lint})]' in {scope}")
                        for bad_m in UNSAFE_OR_WARNINGS_RE.finditer(inner):
                            lint = bad_m.group(1)
                            errors.append(f"{rel}:{line}: unapproved '#[{attr_kind}({lint})]' in {scope}")
            continue

        for m in TS_IGNORE_RE.finditer(raw):
            errors.append(f"{rel}:{_line_of_offset(raw, m.start())}: banned '@ts-ignore'")
        for m in TS_NOCHECK_RE.finditer(raw):
            errors.append(f"{rel}:{_line_of_offset(raw, m.start())}: banned '@ts-nocheck'")
        code = strip_js_comments_and_strings(raw, blank_strings=True)
        for m in SEND_SYNC_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned '.sendSync('")
        for m in INNER_HTML_ASSIGN_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned '.innerHTML =' assignment")
        for m in DANGEROUSLY_SET_INNER_HTML_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'dangerouslySetInnerHTML'")
        for m in SHARED_ARRAY_BUFFER_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'SharedArrayBuffer'")
        for m in NODE_INTEGRATION_TRUE_RE.finditer(code):
            errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'nodeIntegration: true'")
        if rel.startswith(WEB_TESTS_PREFIX):
            for m in WAIT_FOR_TIMEOUT_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned '.waitForTimeout(' sleep in Playwright tests")
        if path.suffix in TS_EXTS:
            for m in AS_ANY_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'as any'")
            for m in AS_UNKNOWN_AS_RE.finditer(code):
                errors.append(f"{rel}:{_line_of_offset(code, m.start())}: banned 'as unknown as'")
            if rel.startswith(WEB_SRC_PREFIX) and not _is_size_exempt_test_or_bindings(rel):
                errors.extend(scan_controlled_text_inputs(rel, raw))

    status = FAIL if errors else PASS
    note = f"{checked} file(s) scanned, {len(errors)} violation(s)"
    return GateResult("banned", status, time.monotonic() - started, note, errors=errors)


def gate_code_map() -> GateResult:
    started = time.monotonic()
    errors: list[str] = []
    if not CODE_MAP_JSON.is_file():
        return GateResult("code-map", FAIL, time.monotonic() - started, "missing v2/code-map.json", errors=["missing v2/code-map.json"])
    try:
        data = json.loads(_read_text(CODE_MAP_JSON))
    except json.JSONDecodeError as exc:
        msg = f"invalid JSON in v2/code-map.json: {exc}"
        return GateResult("code-map", FAIL, time.monotonic() - started, msg, errors=[msg])
    errors.extend(validate_code_map(data))
    if not errors:
        expected = render_code_map_md(data)
        if not CODE_MAP_MD.is_file():
            errors.append("missing v2/code-map.md (run --sync-code-map)")
        elif CODE_MAP_MD.read_text(encoding="utf-8") != expected:
            errors.append("v2/code-map.md is out of sync with v2/code-map.json (run --sync-code-map)")
    note = "in sync" if not errors else f"{len(errors)} issue(s)"
    return GateResult("code-map", FAIL if errors else PASS, time.monotonic() - started, note, errors=errors)


def gate_bridge_types_dist() -> GateResult:
    """Detects stale or missing `v2/packages/bridge-types/dist/` outputs vs `src/`."""
    started = time.monotonic()
    src_dir = BRIDGE_TYPES_DIR / "src"
    dist_dir = BRIDGE_TYPES_DIR / "dist"
    if not src_dir.is_dir():
        return GateResult("bridge-types-dist", SKIP, time.monotonic() - started, "missing bridge-types/src")
    if not dist_dir.is_dir():
        msg = "missing v2/packages/bridge-types/dist (run pnpm --dir v2 --filter @ttd/bridge-types build)"
        return GateResult("bridge-types-dist", FAIL, time.monotonic() - started, msg, errors=[msg])
    errors: list[str] = []
    for src_file in sorted(src_dir.rglob("*.ts")):
        rel = src_file.relative_to(src_dir)
        dist_dts = (dist_dir / rel).with_suffix(".d.ts")
        if not dist_dts.is_file():
            errors.append(f"missing {dist_dts.relative_to(REPO_ROOT).as_posix()}")
        elif src_file.stat().st_mtime > dist_dts.stat().st_mtime + 1.0:
            errors.append(f"stale {dist_dts.relative_to(REPO_ROOT).as_posix()} older than src/{rel.as_posix()}")
    note = "up to date" if not errors else f"{len(errors)} stale/missing declaration(s)"
    return GateResult("bridge-types-dist", FAIL if errors else PASS, time.monotonic() - started, note, errors=errors)


def _matches_locked(rel_path: str) -> bool:
    norm = rel_path.replace("\\", "/").lstrip("./")
    for pat in LOCKED_PATTERNS:
        if pat.endswith("/**"):
            prefix = pat[:-3]
            if norm == prefix or norm.startswith(prefix + "/"):
                return True
        elif fnmatch.fnmatch(norm, pat):
            return True
    return False


def _git_lines(*args: str) -> tuple[int, list[str], str]:
    proc = subprocess.run(
        ["git", "-c", "core.quotepath=off", *args],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=GIT_TIMEOUT_S,
    )
    return proc.returncode, [ln.strip() for ln in proc.stdout.splitlines() if ln.strip()], proc.stderr.strip()


def gate_locks() -> GateResult:
    started = time.monotonic()
    try:
        rc1, staged, err1 = _git_lines("diff", "--cached", "--name-only")
        rc2, unstaged, err2 = _git_lines("diff", "--name-only")
        rc3, untracked, err3 = _git_lines("ls-files", "--others", "--exclude-standard")
    except (OSError, subprocess.TimeoutExpired) as exc:
        return GateResult("locks", FAIL, time.monotonic() - started, f"git failed: {exc}", errors=[str(exc)])
    if rc1 != 0 or rc2 != 0 or rc3 != 0:
        msg = err1 or err2 or err3 or "git diff/ls-files failed"
        return GateResult("locks", FAIL, time.monotonic() - started, msg, errors=[msg])
    touched = sorted({p for p in (*staged, *unstaged, *untracked) if _matches_locked(p)})
    if not touched:
        return GateResult("locks", PASS, time.monotonic() - started, "no locked paths modified")
    if os.environ.get("ALLOW_LOCK_EDIT") == "1":
        return GateResult(
            "locks",
            PASS,
            time.monotonic() - started,
            f"ALLOW_LOCK_EDIT=1 override active ({len(touched)} locked path(s))",
            warnings=[f"lock override: {p}" for p in touched],
        )
    return GateResult(
        "locks",
        FAIL,
        time.monotonic() - started,
        f"{len(touched)} locked path(s) modified without ALLOW_LOCK_EDIT=1",
        errors=[f"locked path modified: {p}" for p in touched],
    )


def _cargo_env() -> dict[str, str]:
    env = dict(os.environ)
    raw_target = env.get("CARGO_TARGET_DIR")
    if not raw_target:
        env["CARGO_TARGET_DIR"] = str(V2_ROOT / ".targets" / "slot-0")
    else:
        target_path = Path(raw_target)
        if not target_path.is_absolute():
            env["CARGO_TARGET_DIR"] = str((REPO_ROOT / target_path).resolve())
    return env


def _run_cmd(name: str, cmd: list[str], cwd: Path, missing_msg: Optional[str] = None, env: Optional[dict[str, str]] = None) -> GateResult:
    started = time.monotonic()
    if missing_msg is not None:
        return GateResult(name, FAIL, 0.0, missing_msg, errors=[missing_msg])
    try:
        proc = subprocess.run(
            cmd, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, encoding="utf-8", errors="replace", timeout=CMD_TIMEOUT_S,
        )
    except subprocess.TimeoutExpired:
        msg = f"timed out after {CMD_TIMEOUT_S} s"
        return GateResult(name, FAIL, time.monotonic() - started, msg, errors=[msg])
    except OSError as exc:
        msg = f"could not run {' '.join(cmd)}: {exc}"
        return GateResult(name, FAIL, time.monotonic() - started, msg, errors=[msg])
    out = proc.stdout.strip()
    if proc.returncode == 0:
        return GateResult(name, PASS, time.monotonic() - started, "ok", output=out[-2000:] if out else "")
    tail = "\n".join(out.splitlines()[-20:]) if out else f"exit {proc.returncode}"
    return GateResult(name, FAIL, time.monotonic() - started, f"exit {proc.returncode}", errors=[tail], output=out[-4000:])


def _require_tool(tool: str, name: str, ci: bool) -> tuple[Optional[str], Optional[GateResult]]:
    exe = shutil.which(tool)
    if exe:
        return exe, None
    status = FAIL if ci else SKIP
    msg = f"{tool} not found on PATH"
    return None, GateResult(name, status, 0.0, msg, errors=[msg] if ci else [])


def gate_cargo_fast(crate: Optional[str], ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        return GateResult("cargo", FAIL if ci else SKIP, 0.0, "v2/Cargo.toml not scaffolded yet")
    cargo, err = _require_tool("cargo", "cargo", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    started = time.monotonic()
    env = _cargo_env()
    if crate:
        r1 = _run_cmd("cargo", [cargo, "check", "-p", crate], V2_ROOT, env=env)
        if r1.status == FAIL:
            r1.seconds = time.monotonic() - started
            return r1
        r2 = _run_cmd("cargo", [cargo, "clippy", "-p", crate, "--all-targets", "--", "-D", "warnings"], V2_ROOT, env=env)
        r2.seconds = time.monotonic() - started
        r2.note = f"check+clippy -p {crate}: {r2.note}"
        return r2
    res = _run_cmd("cargo", [cargo, "check", "--workspace"], V2_ROOT, env=env)
    res.seconds = time.monotonic() - started
    res.note = f"workspace check: {res.note}"
    return res


def gate_cargo_simple(name: str, args: list[str], ci: bool, require_nextest: bool = False) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        return GateResult(name, FAIL if ci else SKIP, 0.0, "v2/Cargo.toml not found")
    cargo, err = _require_tool("cargo", name, ci)
    if err is not None or cargo is None:
        return err or GateResult(name, FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    if require_nextest:
        _, err2 = _require_tool("cargo-nextest", name, ci)
        if err2 is not None:
            return err2
    return _run_cmd(name, [cargo, *args], V2_ROOT, env=_cargo_env())


def gate_pnpm(name: str, script: str, ci: bool) -> GateResult:
    if not (V2_ROOT / "pnpm-workspace.yaml").is_file() and not (V2_ROOT / "package.json").is_file():
        return GateResult(name, FAIL if ci else SKIP, 0.0, "v2 JS workspace not scaffolded yet")
    exe = shutil.which("pnpm")
    if not exe:
        msg = "pnpm not found on PATH"
        return GateResult(name, FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    return _run_cmd(name, [exe, script], V2_ROOT)


def _collect_ts_tree(root: Path) -> dict[str, bytes]:
    files: dict[str, bytes] = {}
    for path in sorted(root.rglob("*")):
        if path.is_file():
            rel = path.relative_to(root).as_posix()
            files[rel] = path.read_bytes()
    return files


def gate_ts_rs_drift(ci: bool) -> GateResult:
    gen_dir = REPO_ROOT / GENERATED_BRIDGE_REL
    if not gen_dir.is_dir():
        msg = f"missing {GENERATED_BRIDGE_REL}"
        return GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    fix_script = BRIDGE_TYPES_DIR / "scripts" / "fix_generated_extensions.mjs"
    if not fix_script.is_file():
        msg = f"missing {fix_script.relative_to(REPO_ROOT).as_posix()}"
        return GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    cargo, err = _require_tool("cargo", "ts-rs-drift", ci)
    if err is not None or cargo is None:
        return err or GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    node, err_node = _require_tool("node", "ts-rs-drift", ci)
    if err_node is not None or node is None:
        return err_node or GateResult("ts-rs-drift", FAIL if ci else SKIP, 0.0, "node not found on PATH")

    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix="ttd_ts_rs_drift_") as tmp:
        tmp_root = Path(tmp)
        tmp_gen = tmp_root / "src" / "generated"
        tmp_scripts = tmp_root / "scripts"
        tmp_gen.mkdir(parents=True, exist_ok=True)
        tmp_scripts.mkdir(parents=True, exist_ok=True)
        tmp_fix_script = tmp_scripts / fix_script.name
        shutil.copy2(fix_script, tmp_fix_script)

        env = _cargo_env()
        env.pop("TS_RS_IMPORT_EXTENSION", None)
        env.pop("TS_RS_USE_V11_HASHMAP", None)
        env["TS_RS_EXPORT_DIR"] = str(tmp_gen)
        env["TS_RS_LARGE_INT"] = "number"
        regen = _run_cmd(
            "ts-rs-drift",
            [cargo, "test", "-p", "sim-api", "-p", "sim-core", "--lib", "export_bindings"],
            V2_ROOT,
            env=env,
        )
        if regen.status == FAIL:
            regen.seconds = time.monotonic() - started
            return regen

        fix = _run_cmd("ts-rs-drift", [node, str(tmp_fix_script)], tmp_root)
        if fix.status == FAIL:
            fix.seconds = time.monotonic() - started
            return fix

        expected = _collect_ts_tree(tmp_gen)
        actual = _collect_ts_tree(gen_dir)

    errors: list[str] = []
    for rel in sorted(set(expected) - set(actual)):
        errors.append(f"missing generated binding: {GENERATED_BRIDGE_REL}{rel}")
    for rel in sorted(set(actual) - set(expected)):
        errors.append(f"stale/extra generated binding: {GENERATED_BRIDGE_REL}{rel}")

    diff_previews: list[str] = []
    for rel in sorted(set(expected) & set(actual)):
        if actual[rel] != expected[rel]:
            errors.append(f"drifted generated binding: {GENERATED_BRIDGE_REL}{rel}")
            if len(diff_previews) < 5:
                diff_lines = list(difflib.unified_diff(
                    actual[rel].decode("utf-8", errors="replace").splitlines(),
                    expected[rel].decode("utf-8", errors="replace").splitlines(),
                    fromfile=f"a/{GENERATED_BRIDGE_REL}{rel}",
                    tofile=f"b/{GENERATED_BRIDGE_REL}{rel}",
                    lineterm="",
                ))
                diff_previews.append("\n".join(diff_lines[:25]))

    rc_u, untracked, err_u = _git_lines("ls-files", "--others", "--exclude-standard", "--", GENERATED_BRIDGE_REL)
    if rc_u != 0:
        return GateResult("ts-rs-drift", FAIL, time.monotonic() - started, err_u or "git ls-files failed", errors=[err_u or "git ls-files failed"])
    for p in untracked:
        errors.append(f"untracked generated binding: {p}")

    elapsed = time.monotonic() - started
    if errors:
        return GateResult(
            "ts-rs-drift",
            FAIL,
            elapsed,
            (
                f"{len(errors)} binding drift issue(s) (read-only check; working tree untouched; "
                "regenerate with: TS_RS_EXPORT_DIR=packages/bridge-types/src/generated "
                "cargo test --manifest-path v2/Cargo.toml -p sim-api -p sim-core --lib export_bindings "
                "&& node v2/packages/bridge-types/scripts/fix_generated_extensions.mjs)"
            ),
            errors=errors,
            output="\n\n".join(diff_previews),
        )
    return GateResult(
        "ts-rs-drift",
        PASS,
        elapsed,
        f"{len(expected)} binding file(s) match read-only tempdir export",
    )


def gate_perf_release(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        return GateResult("perf-release", FAIL if ci else SKIP, 0.0, "v2/Cargo.toml not found")
    cargo, err = _require_tool("cargo", "perf-release", ci)
    if err is not None or cargo is None:
        return err or GateResult("perf-release", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    started = time.monotonic()
    last: Optional[GateResult] = None
    for attempt in range(1, 4):
        res = _run_cmd("perf-release", [cargo, "test", "--release", "-p", "sim-session", "--test", "perf_ratchet", "--", "--nocapture"], V2_ROOT, env=_cargo_env())
        last = res
        if res.status == PASS:
            res.seconds = time.monotonic() - started
            res.note = f"passed on attempt {attempt}/3"
            return res
    assert last is not None
    last.seconds = time.monotonic() - started
    last.note = "failed all 3 attempts"
    return last


def gate_cargo_deny(ci: bool) -> GateResult:
    if not (V2_ROOT / "Cargo.toml").is_file():
        return GateResult("cargo-deny", FAIL if ci else SKIP, 0.0, "v2/Cargo.toml not found")
    cargo, err = _require_tool("cargo", "cargo-deny", ci)
    if err is not None or cargo is None:
        return err or GateResult("cargo-deny", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    _, err2 = _require_tool("cargo-deny", "cargo-deny", ci)
    if err2 is not None:
        return err2
    return _run_cmd("cargo-deny", [cargo, "deny", "check"], V2_ROOT, env=_cargo_env())


def _rust_compile_inputs(v2_root: Path, edge_member: str) -> tuple[tuple[Path, ...], tuple[Path, ...]]:
    """Return explicit `(src_roots, extra_files)` compile inputs for `edge/<edge_member>`."""
    src_roots: list[Path] = []
    extra_files: list[Path] = [v2_root / "Cargo.toml", v2_root / "Cargo.lock"]
    portraits_json = v2_root.parent / "assets" / "portraits" / "portraits.json"
    if portraits_json.is_file():
        extra_files.append(portraits_json)

    members: list[Path] = []
    crates_dir = v2_root / "crates"
    if crates_dir.is_dir():
        members.extend(sorted(p for p in crates_dir.iterdir() if p.is_dir() and p.name not in SKIP_DIRS))
    edge_dir = v2_root / "edge" / edge_member
    if edge_dir.is_dir():
        members.append(edge_dir)

    for member in members:
        manifest = member / "Cargo.toml"
        if manifest.is_file():
            extra_files.append(manifest)
        build_rs = member / "build.rs"
        if build_rs.is_file():
            extra_files.append(build_rs)
        src_dir = member / "src"
        if src_dir.is_dir():
            src_roots.append(src_dir)

    return tuple(src_roots), tuple(extra_files)


def _latest_source_mtime(roots: tuple[Path, ...], extra_files: tuple[Path, ...], exts: frozenset[str]) -> tuple[float, Optional[Path]]:
    """Return `(max_mtime, newest_path)` across `roots` (excluding `SKIP_DIRS`) and `extra_files`."""
    latest = 0.0
    newest: Optional[Path] = None
    for fp in extra_files:
        try:
            if fp.is_file():
                mt = fp.stat().st_mtime
                if mt > latest:
                    latest, newest = mt, fp
        except OSError:
            continue
    for root in roots:
        if not root.is_dir():
            continue
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
            for fname in filenames:
                fp = Path(dirpath) / fname
                if fp.suffix not in exts:
                    continue
                try:
                    mt = fp.stat().st_mtime
                    if mt > latest:
                        latest, newest = mt, fp
                except OSError:
                    continue
    return latest, newest


def _check_binary_fresh(
    binary: Path,
    roots: tuple[Path, ...],
    extra_files: tuple[Path, ...],
    exts: frozenset[str],
    rebuild_hint: str,
) -> Optional[str]:
    """Return an error string if `binary` predates any source file, or None if fresh."""
    if not binary.is_file():
        return None
    latest, newest = _latest_source_mtime(roots, extra_files, exts)
    if latest <= 0.0:
        return None
    if binary.stat().st_mtime + 1.0 < latest:
        bin_rel = _rel_posix(binary) if binary.resolve().is_relative_to(REPO_ROOT.resolve()) else str(binary)
        src_rel = _rel_posix(newest) if newest and newest.resolve().is_relative_to(REPO_ROOT.resolve()) else str(newest)
        return f"stale binary {bin_rel} predates source {src_rel} (rebuild: {rebuild_hint})"
    return None


def gate_binary_freshness() -> GateResult:
    """Fail fast if prebuilt validation binaries (`sim-cli`, `sim_wasm_bg.wasm`) predate Rust compile inputs."""
    started = time.monotonic()
    rust_exts = frozenset({".rs", ".toml"})
    cli_roots, cli_files = _rust_compile_inputs(V2_ROOT, "sim-cli")
    wasm_roots, wasm_files = _rust_compile_inputs(V2_ROOT, "sim-wasm")
    env = _cargo_env()
    target_dir = Path(env["CARGO_TARGET_DIR"])
    exe_name = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"

    errors: list[str] = []
    checked = 0
    for profile in ("release", "debug"):
        cand = target_dir / profile / exe_name
        if cand.is_file():
            checked += 1
            hint = f"cargo build --manifest-path v2/Cargo.toml {'--release ' if profile == 'release' else ''}-p sim-cli"
            err = _check_binary_fresh(cand, cli_roots, cli_files, rust_exts, hint)
            if err:
                errors.append(err)

    if WASM_PKG_BIN.is_file():
        checked += 1
        err_wasm = _check_binary_fresh(
            WASM_PKG_BIN,
            wasm_roots,
            wasm_files,
            rust_exts,
            "pnpm --dir v2 build:wasm",
        )
        if err_wasm:
            errors.append(err_wasm)

    note = f"{checked} binary artifact(s) checked, {len(errors)} stale"
    return GateResult("binary-freshness", FAIL if errors else PASS, time.monotonic() - started, note, errors=errors)


def gate_coverage_refs() -> GateResult:
    """Verify every non-retired `v2_target` in `v2/parity/coverage_summary.json` exists on disk."""
    started = time.monotonic()
    if not COVERAGE_SUMMARY_JSON.is_file():
        msg = "missing v2/parity/coverage_summary.json"
        return GateResult("coverage-refs", FAIL, time.monotonic() - started, msg, errors=[msg])
    try:
        data = json.loads(_read_text(COVERAGE_SUMMARY_JSON))
    except json.JSONDecodeError as exc:
        msg = f"invalid JSON in v2/parity/coverage_summary.json: {exc}"
        return GateResult("coverage-refs", FAIL, time.monotonic() - started, msg, errors=[msg])
    suites = data.get("suites") if isinstance(data, dict) else None
    if not isinstance(suites, list):
        msg = "v2/parity/coverage_summary.json missing suites list"
        return GateResult("coverage-refs", FAIL, time.monotonic() - started, msg, errors=[msg])
    errors: list[str] = []
    checked = 0
    for entry in suites:
        if not isinstance(entry, dict):
            continue
        target = entry.get("v2_target")
        if not isinstance(target, str) or not target or target.startswith("retired:"):
            continue
        checked += 1
        if not (REPO_ROOT / target).is_file():
            errors.append(f"broken v2_target '{target}' for {entry.get('path', '<unknown>')}")
    note = f"{checked} suite target(s) checked, {len(errors)} broken"
    return GateResult("coverage-refs", FAIL if errors else PASS, time.monotonic() - started, note, errors=errors)


def gate_validate_data(ci: bool) -> GateResult:
    data_dir = REPO_ROOT / "assets" / "data"
    if not data_dir.is_dir():
        msg = "missing assets/data directory"
        return GateResult("validate-data", FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    env = _cargo_env()
    target_dir = Path(env["CARGO_TARGET_DIR"])
    exe_name = "sim-cli.exe" if sys.platform == "win32" else "sim-cli"
    rust_exts = frozenset({".rs", ".toml"})
    cli_roots, cli_files = _rust_compile_inputs(V2_ROOT, "sim-cli")
    stale_errors: list[str] = []
    for profile in ("release", "debug"):
        cand = target_dir / profile / exe_name
        if cand.is_file():
            stale = _check_binary_fresh(
                cand,
                cli_roots,
                cli_files,
                rust_exts,
                f"cargo build --manifest-path v2/Cargo.toml {'--release ' if profile == 'release' else ''}-p sim-cli",
            )
            if stale is None:
                return _run_cmd("validate-data", [str(cand), "validate-data", "--data-dir", str(data_dir)], V2_ROOT, env=env)
            stale_errors.append(stale)
    if stale_errors:
        return GateResult("validate-data", FAIL, 0.0, "stale sim-cli binary", errors=stale_errors)
    cargo, err = _require_tool("cargo", "validate-data", ci)
    if err is not None or cargo is None:
        return err or GateResult("validate-data", FAIL if ci else SKIP, 0.0, "cargo not found on PATH")
    return _run_cmd(
        "validate-data",
        [cargo, "run", "--quiet", "-p", "sim-cli", "--", "validate-data", "--data-dir", str(data_dir)],
        V2_ROOT,
        env=env,
    )


def gate_smoke_wasm(ci: bool) -> GateResult:
    wasm_roots, wasm_files = _rust_compile_inputs(V2_ROOT, "sim-wasm")
    stale_wasm = _check_binary_fresh(
        WASM_PKG_BIN,
        wasm_roots,
        wasm_files,
        frozenset({".rs", ".toml"}),
        "pnpm --dir v2 build:wasm",
    )
    if stale_wasm:
        return GateResult("smoke-wasm", FAIL, 0.0, "stale wasm binary", errors=[stale_wasm])
    return gate_node_script("smoke-wasm", "apps/web/scripts/smoke_3browser_wasm.mjs", ci)


def gate_node_script(name: str, rel_script: str, ci: bool) -> GateResult:
    script_path = V2_ROOT / rel_script
    if not script_path.is_file():
        msg = f"missing v2/{rel_script}"
        return GateResult(name, FAIL if ci else SKIP, 0.0, msg, errors=[msg] if ci else [])
    node, err = _require_tool("node", name, ci)
    if err is not None or node is None:
        return err or GateResult(name, FAIL if ci else SKIP, 0.0, "node not found on PATH")
    return _run_cmd(name, [node, str(script_path)], V2_ROOT)


def build_gate_registry(crate: Optional[str], ci: bool) -> dict[str, tuple[str, Callable[[], GateResult]]]:
    return {
        "sizes": ("production file-size caps (<=780 .rs / <=600 .ts,.tsx,.css,desktop src .js; 1500 LOC-WAIVER; excludes #[cfg(test)], tests/**, test/spec files, crates/*/bindings/**)", gate_sizes),
        "banned": ("banned patterns (slotmap, deny.toml crates, HashMap/HashSet in crates/, .sendSync(, .waitForTimeout( in web/tests, .innerHTML=, dangerouslySetInnerHTML, SharedArrayBuffer, nodeIntegration:true, Buffer::from_external, #[ignore], allow/expect/cfg_attr clippy/unsafe_code/warnings, as any, as unknown as, @ts-ignore, @ts-nocheck, controlled text <input value> in web/src)", gate_banned),
        "code-map": ("validate v2/code-map.json and verify v2/code-map.md sync", gate_code_map),
        "coverage-refs": ("verify every non-retired v2_target in v2/parity/coverage_summary.json exists", gate_coverage_refs),
        "binary-freshness": ("fail fast if prebuilt sim-cli or sim_wasm_bg.wasm predates Rust sources", gate_binary_freshness),
        "bridge-types-dist": ("verify v2/packages/bridge-types/dist/ declarations match src/", gate_bridge_types_dist),
        "locks": ("verify no locked paths touched without ALLOW_LOCK_EDIT=1", gate_locks),
        "cargo": ("fast cargo check (or check+clippy when --crate is set)", lambda: gate_cargo_fast(crate, ci)),
        "cargo-fmt": ("cargo fmt --check (CI)", lambda: gate_cargo_simple("cargo-fmt", ["fmt", "--check"], ci)),
        "cargo-clippy": ("cargo clippy --workspace --all-targets -- -D warnings (CI)", lambda: gate_cargo_simple("cargo-clippy", ["clippy", "--workspace", "--all-targets", "--", "-D", "warnings"], ci)),
        "cargo-deny": ("cargo deny check (CI)", lambda: gate_cargo_deny(ci)),
        "cargo-nextest": ("cargo nextest run (CI)", lambda: gate_cargo_simple("cargo-nextest", ["nextest", "run", "--workspace", "--exclude", "napi-sim", "--exclude", "napi-steam"], ci, require_nextest=True)),
        "validate-data": ("sim-cli validate-data 88-JSON roundtrip with source freshness check (CI)", lambda: gate_validate_data(ci)),
        "wasm-check": ("cargo check -p sim-wasm --target wasm32-unknown-unknown (CI)", lambda: gate_cargo_simple("wasm-check", ["check", "-p", "sim-wasm", "--target", "wasm32-unknown-unknown"], ci)),
        "pnpm-typecheck": ("pnpm typecheck (CI)", lambda: gate_pnpm("pnpm-typecheck", "typecheck", ci)),
        "pnpm-lint": ("pnpm lint (CI)", lambda: gate_pnpm("pnpm-lint", "lint", ci)),
        "ts-rs-drift": (f"read-only ts-rs tempdir export + .js rewrite diff against {GENERATED_BRIDGE_REL} (CI)", lambda: gate_ts_rs_drift(ci)),
        "perf-release": ("release perf_ratchet best-of-3 (<=10ms mean, <=20ms p99, <=100ms TTD2, <=300MiB RSS)", lambda: gate_perf_release(ci)),
        "bundle-budget": ("web gzip core bundle budget (<=20.0 MiB)", lambda: gate_node_script("bundle-budget", "apps/web/scripts/check_bundle_budget.mjs", ci)),
        "smoke-wasm": ("headless browser WASM parity smoke with WASM freshness check", lambda: gate_smoke_wasm(ci)),
        "desktop-rss": ("packaged real-GPU desktop RSS incl. 8 live seasons (<=1400 MiB)", lambda: gate_node_script("desktop-rss", "apps/desktop/scripts/measure_desktop_rss.mjs", ci)),
    }


def _execute_gates(
    selected: list[str],
    registry: dict[str, tuple[str, Callable[[], GateResult]]],
    *,
    parallel: bool,
) -> list[GateResult]:
    """Run selected gates, parallelizing non-conflicting lanes while serializing Cargo and JS dist/build lanes."""
    if not parallel or len(selected) <= 1:
        return [registry[name][1]() for name in selected]

    cargo_lane = [name for name in selected if name in CARGO_LOCK_GATES]
    js_lane = [name for name in selected if name in JS_LOCK_GATES]
    free_lane = [name for name in selected if name not in CARGO_LOCK_GATES and name not in JS_LOCK_GATES]
    out: dict[str, GateResult] = {}

    def _run_serial_lane(lane: list[str]) -> list[tuple[str, GateResult]]:
        return [(name, registry[name][1]()) for name in lane]

    serial_count = (1 if cargo_lane else 0) + (1 if js_lane else 0)
    max_workers = min(6, max(1, len(free_lane) + serial_count))
    with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
        cargo_future = pool.submit(_run_serial_lane, cargo_lane) if cargo_lane else None
        js_future = pool.submit(_run_serial_lane, js_lane) if js_lane else None
        free_futures = {pool.submit(registry[name][1]): name for name in free_lane}
        for fut, name in free_futures.items():
            out[name] = fut.result()
        if cargo_future is not None:
            for name, res in cargo_future.result():
                out[name] = res
        if js_future is not None:
            for name, res in js_future.result():
                out[name] = res
    return [out[name] for name in selected]


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Fast inner-loop and CI checker for v2/.")
    parser.add_argument("--crate", help="Scope fast cargo check+clippy to a single crate name.")
    parser.add_argument("--check-locks", action="store_true", help="Run the write-lock guard check.")
    parser.add_argument("--ci", action="store_true", help="Run full CI gate suite (parallelized across non-conflicting lanes).")
    parser.add_argument("--serial", action="store_true", help="Disable parallel lane execution in --ci mode.")
    parser.add_argument("--budgets", action="store_true", help="Run release budget & live smoke gates.")
    parser.add_argument("--only", help="Comma-separated list of gate names to run.")
    parser.add_argument("--json", action="store_true", dest="as_json", help="Emit a single JSON report to stdout.")
    parser.add_argument("--sync-code-map", action="store_true", help="Regenerate v2/code-map.md from v2/code-map.json.")
    parser.add_argument("--list", action="store_true", help="List available gates and exit.")
    args = parser.parse_args(argv)

    if args.sync_code_map:
        return sync_code_map()

    registry = build_gate_registry(args.crate, args.ci or args.budgets)

    if args.list:
        for name, (desc, _) in registry.items():
            print(f"{name:18s} {desc}")
        return 0

    if args.only:
        selected = [part.strip() for part in args.only.split(",") if part.strip()]
        unknown = [name for name in selected if name not in registry]
        if not selected or unknown:
            print(f"ERROR: unknown gate(s): {', '.join(unknown) or '(empty)'}; use --list", file=sys.stderr)
            return 2
        if args.check_locks and "locks" not in selected:
            selected.append("locks")
    elif args.budgets:
        selected = ["binary-freshness", "perf-release", "bundle-budget", "smoke-wasm", "desktop-rss"]
    elif args.ci:
        selected = [
            "sizes", "banned", "code-map", "coverage-refs", "binary-freshness",
            "bridge-types-dist", "locks",
            "cargo-fmt", "cargo-clippy", "cargo-deny", "cargo-nextest",
            "validate-data", "wasm-check", "pnpm-typecheck", "pnpm-lint", "ts-rs-drift",
        ]
    else:
        selected = ["sizes", "banned", "code-map", "cargo"]
        if args.check_locks:
            selected.append("locks")

    results: list[GateResult] = _execute_gates(selected, registry, parallel=args.ci and not args.serial)
    failed = any(r.status == FAIL for r in results)

    if args.as_json:
        payload = {
            "ok": not failed,
            "mode": "budgets" if args.budgets else ("ci" if args.ci else ("only" if args.only else "fast")),
            "gates": [r.to_dict() for r in results],
        }
        print(json.dumps(payload, indent=2))
    else:
        for r in results:
            suffix = f" ({r.note})" if r.note else ""
            print(f"[{r.status:4s}] {r.name:18s} {r.seconds:5.2f}s{suffix}")
            for w in r.warnings:
                print(f"  WARN: {w}")
            for e in r.errors:
                print(f"  ERR : {e}")

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
