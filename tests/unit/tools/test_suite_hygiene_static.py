#!/usr/bin/env python3
"""Permanent static test-suite hygiene CI gate.

Enforces structural, naming, determinism, and assertion-hygiene invariants across
``tests/unit/``, ``tests/integration/``, and ``tests/parity/`` without launching Godot:

  1. No stray/duplicate directories (``tests/unit/{random,save,fight,audio}``,
     ``tests/integration/relationships``).
  2. No campaign/wave/phase/polish/lane/remediation/bugfix sprawl filenames.
  3. 100% ``extends DaoTestSuite`` for every ``*_test.gd`` under unit/integration/parity.
  4. Zero ``func before()`` overrides in ``DaoTestSuite`` subclasses missing ``super()``.
  5. Zero orphan ``.uid`` sidecars under ``tests/``.
  6. Zero bare GDScript ``assert(...)`` calls in ``tests/unit/`` and ``tests/integration/``.
  7. Zero unseeded ``RandomNumberGenerator.new()`` calls (must set ``.seed =`` nearby or use
     ``DaoTestSuite.rng(...)``).
  8. Zero empty / ``pass``-only ``func test_*`` stubs.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_suite_hygiene_static.py -v``
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
TESTS_ROOT = REPO_ROOT / "tests"
SUITE_ROOTS = (
    TESTS_ROOT / "unit",
    TESTS_ROOT / "integration",
    TESTS_ROOT / "parity",
)
ASSERT_CHECK_ROOTS = (
    TESTS_ROOT / "unit",
    TESTS_ROOT / "integration",
)

FORBIDDEN_DIRS = (
    "tests/unit/random",
    "tests/unit/save",
    "tests/unit/fight",
    "tests/unit/audio",
    "tests/integration/relationships",
)

SPRAWL_PATTERNS: tuple[re.Pattern[str], ...] = (
    re.compile(r"(^|_)wave_?[a-z0-9]*_", re.IGNORECASE),
    re.compile(r"(^|_)phase_?[a-z0-9]*_", re.IGNORECASE),
    re.compile(r"(^|_)polish_", re.IGNORECASE),
    re.compile(r"(^|_)lane_", re.IGNORECASE),
    re.compile(r"(^|_)act[0-9]+_", re.IGNORECASE),
    re.compile(r"(^|_)p3_fp[0-9]+", re.IGNORECASE),
    re.compile(r"_remediation_test\.gd$", re.IGNORECASE),
    re.compile(r"_bugfixes_test\.gd$", re.IGNORECASE),
    re.compile(r"(^|_)track_[a-z0-9]+_", re.IGNORECASE),
    re.compile(r"_sprint[0-9]+_", re.IGNORECASE),
)

LEGACY_BARE_ASSERT_ALLOWLIST: frozenset[tuple[str, int]] = frozenset()

_GD_STRIP_RE = re.compile(
    r'"""[\s\S]*?"""|\'\'\'[\s\S]*?\'\'\'|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|#[^\n]*'
)
_EXTENDS_RE = re.compile(r"^extends\s+([A-Za-z_][A-Za-z0-9_]*)\b")
_BEFORE_DEF_RE = re.compile(r"^func\s+before\s*\(")
_TEST_DEF_RE = re.compile(r"^func\s+(test_[A-Za-z0-9_]+)\s*\(")
_SUPER_CALL_RE = re.compile(r"\bsuper(?:\.before)?\s*\(")
_BARE_ASSERT_RE = re.compile(r"(?<!\.)(?<![A-Za-z0-9_])assert\s*\(")
_RNG_NEW_RE = re.compile(r"\bRandomNumberGenerator\s*\.\s*new\s*\(\s*\)")
_RNG_SEED_RE = re.compile(r"\.(?:seed\s*=|set_seed\s*\()")


def _rel(path: Path) -> str:
    return path.relative_to(REPO_ROOT).as_posix()


def iter_test_gd_files(roots: tuple[Path, ...] = SUITE_ROOTS) -> list[Path]:
    files: list[Path] = []
    for root in roots:
        if root.is_dir():
            files.extend(sorted(root.rglob("*_test.gd")))
    return files


def iter_all_gd_files(roots: tuple[Path, ...]) -> list[Path]:
    files: list[Path] = []
    for root in roots:
        if root.is_dir():
            files.extend(sorted(root.rglob("*.gd")))
    return files


def strip_gd_strings_and_comments(source: str) -> str:
    """Replace GDScript string literals and ``#`` comments with spaces, preserving line breaks."""
    return _GD_STRIP_RE.sub(lambda m: "\n" * m.group(0).count("\n") or " ", source)


def _extract_top_level_func_body(stripped_lines: list[str], start_idx: int) -> list[str]:
    """Return the indented body lines following a top-level ``func`` header at ``start_idx``."""
    body: list[str] = []
    for j in range(start_idx + 1, len(stripped_lines)):
        line = stripped_lines[j]
        if not line.strip():
            continue
        if not line[0].isspace():
            break
        body.append(line)
    return body


def find_sprawl_filename_violations(paths: list[Path]) -> list[str]:
    bad: list[str] = []
    for p in paths:
        name = p.name
        matched = [pat.pattern for pat in SPRAWL_PATTERNS if pat.search(name)]
        if matched:
            bad.append(f"{_rel(p)} (matched {matched[0]})")
    return bad


def find_non_dao_suite_violations(stripped_lines_by_rel: dict[str, list[str]]) -> list[str]:
    bad: list[str] = []
    for rel, lines in sorted(stripped_lines_by_rel.items()):
        top_extends: str | None = None
        for line in lines:
            if not line.strip() or line[0].isspace():
                continue
            m = _EXTENDS_RE.match(line)
            if m:
                top_extends = m.group(1)
                break
        if top_extends != "DaoTestSuite":
            bad.append(f"{rel}: extends {top_extends!r} (expected 'DaoTestSuite')")
    return bad


def find_before_missing_super_violations(stripped_lines_by_rel: dict[str, list[str]]) -> list[str]:
    bad: list[str] = []
    for rel, lines in sorted(stripped_lines_by_rel.items()):
        for idx, line in enumerate(lines):
            if _BEFORE_DEF_RE.match(line):
                body = _extract_top_level_func_body(lines, idx)
                if not any(_SUPER_CALL_RE.search(bl) for bl in body):
                    bad.append(f"{rel}:{idx + 1}: func before() override missing super()")
    return bad


def find_orphan_uid_files(tests_root: Path = TESTS_ROOT) -> list[str]:
    bad: list[str] = []
    if not tests_root.is_dir():
        return bad
    for uid_path in sorted(tests_root.rglob("*.uid")):
        target = uid_path.with_suffix("")
        if not target.exists():
            bad.append(_rel(uid_path))
    return bad


def find_bare_assert_violations(
    stripped_lines_by_rel: dict[str, list[str]],
    allowlist: frozenset[tuple[str, int]] = LEGACY_BARE_ASSERT_ALLOWLIST,
) -> list[str]:
    bad: list[str] = []
    for rel, lines in sorted(stripped_lines_by_rel.items()):
        for idx, line in enumerate(lines):
            line_no = idx + 1
            if _BARE_ASSERT_RE.search(line) and (rel, line_no) not in allowlist:
                bad.append(f"{rel}:{line_no}: bare GDScript assert() call")
    return bad


def find_unseeded_rng_violations(stripped_lines_by_rel: dict[str, list[str]]) -> list[str]:
    bad: list[str] = []
    for rel, lines in sorted(stripped_lines_by_rel.items()):
        n = len(lines)
        for idx, line in enumerate(lines):
            if not _RNG_NEW_RE.search(line):
                continue
            seeded = bool(_RNG_SEED_RE.search(line))
            if not seeded:
                checked = 0
                for j in range(idx + 1, n):
                    nxt = lines[j]
                    if not nxt.strip():
                        continue
                    if not nxt[0].isspace():
                        break
                    if _RNG_SEED_RE.search(nxt):
                        seeded = True
                        break
                    checked += 1
                    if checked >= 6:
                        break
            if not seeded:
                bad.append(
                    f"{rel}:{idx + 1}: unseeded RandomNumberGenerator.new() "
                    f"(assign .seed = nearby or use DaoTestSuite.rng())"
                )
    return bad


def find_empty_test_stubs(stripped_lines_by_rel: dict[str, list[str]]) -> list[str]:
    bad: list[str] = []
    for rel, lines in sorted(stripped_lines_by_rel.items()):
        for idx, line in enumerate(lines):
            m = _TEST_DEF_RE.match(line)
            if not m:
                continue
            body = [bl.strip() for bl in _extract_top_level_func_body(lines, idx)]
            if not body or all(stmt == "pass" for stmt in body):
                bad.append(f"{rel}:{idx + 1}: empty/pass-only stub {m.group(1)}()")
    return bad


def _stripped_lines_map(paths: list[Path]) -> dict[str, list[str]]:
    return {
        _rel(p): strip_gd_strings_and_comments(p.read_text(encoding="utf-8")).splitlines()
        for p in paths
    }


def _strip_single(source: str) -> list[str]:
    return strip_gd_strings_and_comments(source).splitlines()


class TestSuiteHygieneStaticTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.test_gd_paths = iter_test_gd_files(SUITE_ROOTS)
        all_suite_paths = iter_all_gd_files(SUITE_ROOTS)
        cls.all_suite_lines = _stripped_lines_map(all_suite_paths)
        test_rels = {_rel(p) for p in cls.test_gd_paths}
        cls.test_gd_lines = {rel: cls.all_suite_lines[rel] for rel in test_rels}
        cls.assert_gd_lines = {
            rel: lines
            for rel, lines in cls.all_suite_lines.items()
            if rel.startswith(("tests/unit/", "tests/integration/"))
        }

    def test_no_stray_or_duplicate_directories(self) -> None:
        present = [d for d in FORBIDDEN_DIRS if (REPO_ROOT / d).exists()]
        self.assertEqual(present, [], f"Stray/duplicate test directories exist: {present}")

    def test_no_sprawl_filenames(self) -> None:
        self.assertTrue(self.test_gd_paths, "expected *_test.gd files under tests/")
        violations = find_sprawl_filename_violations(self.test_gd_paths)
        self.assertEqual(violations, [], "Campaign/wave/sprawl test filenames found:\n" + "\n".join(violations))

    def test_all_test_suites_extend_dao_test_suite(self) -> None:
        violations = find_non_dao_suite_violations(self.test_gd_lines)
        self.assertEqual(violations, [], "Suites not extending DaoTestSuite:\n" + "\n".join(violations))

    def test_before_overrides_call_super(self) -> None:
        violations = find_before_missing_super_violations(self.test_gd_lines)
        self.assertEqual(violations, [], "func before() overrides missing super():\n" + "\n".join(violations))

    def test_no_orphan_uid_sidecars(self) -> None:
        violations = find_orphan_uid_files(TESTS_ROOT)
        self.assertEqual(violations, [], "Orphan .uid sidecars under tests/:\n" + "\n".join(violations))

    def test_no_bare_gdscript_assert_calls(self) -> None:
        violations = find_bare_assert_violations(self.assert_gd_lines)
        self.assertEqual(violations, [], "Bare GDScript assert() calls found:\n" + "\n".join(violations))

    def test_no_unseeded_random_number_generators(self) -> None:
        violations = find_unseeded_rng_violations(self.all_suite_lines)
        self.assertEqual(violations, [], "Unseeded RandomNumberGenerator.new() calls found:\n" + "\n".join(violations))

    def test_no_empty_test_stubs(self) -> None:
        violations = find_empty_test_stubs(self.test_gd_lines)
        self.assertEqual(violations, [], "Empty/pass-only func test_* stubs found:\n" + "\n".join(violations))

    # --- Gate self-tests verifying every detector catches synthetic regressions ---

    def test_gate_detectors_catch_synthetic_violations(self) -> None:
        self.assertTrue(
            find_sprawl_filename_violations([REPO_ROOT / "tests/unit/combat/wave_a_remediation_test.gd"])
        )
        self.assertTrue(
            find_non_dao_suite_violations(
                {"tests/unit/x_test.gd": _strip_single("extends GdUnitTestSuite\nfunc test_a() -> void:\n\tassert_true(true)\n")}
            )
        )
        self.assertTrue(
            find_before_missing_super_violations(
                {"tests/unit/x_test.gd": _strip_single("extends DaoTestSuite\nfunc before() -> void:\n\tvar x := 1\n")}
            )
        )
        self.assertEqual(
            find_before_missing_super_violations(
                {"tests/unit/x_test.gd": _strip_single("extends DaoTestSuite\nfunc before() -> void:\n\tsuper()\n\tvar x := 1\n")}
            ),
            [],
        )
        self.assertTrue(
            find_bare_assert_violations(
                {"tests/unit/x_test.gd": _strip_single("func test_a() -> void:\n\tassert(1 == 1)\n")},
                allowlist=frozenset(),
            )
        )
        self.assertEqual(
            find_bare_assert_violations(
                {
                    "tests/unit/x_test.gd": _strip_single(
                        '# assert(false)\n'
                        'func test_a() -> void:\n'
                        '\tvar s := "assert(false)"\n'
                        '\tassert_true(s != "")\n'
                    )
                },
                allowlist=frozenset(),
            ),
            [],
        )
        self.assertTrue(
            find_unseeded_rng_violations(
                {"tests/unit/x_test.gd": _strip_single("func test_a() -> void:\n\tvar r := RandomNumberGenerator.new()\n\tr.randomize()\n")}
            )
        )
        self.assertEqual(
            find_unseeded_rng_violations(
                {"tests/unit/x_test.gd": _strip_single("func test_a() -> void:\n\tvar r := RandomNumberGenerator.new()\n\tr.seed = 42\n")}
            ),
            [],
        )
        self.assertTrue(
            find_empty_test_stubs(
                {"tests/unit/x_test.gd": _strip_single("func test_todo() -> void:\n\t# comment\n\tpass\n")}
            )
        )


if __name__ == "__main__":
    unittest.main()
