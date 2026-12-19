#!/usr/bin/env python3
"""Unit tests for tools/qa/check_file_sizes.py and tools/qa/file_size_baseline.json.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_file_sizes.py -v``
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "check_file_sizes", REPO_ROOT / "tools" / "qa" / "check_file_sizes.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


cfs = _load_module()


def _write_lines(path: pathlib.Path, count: int, newline: str = "\n") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = newline.join(f"# line {i}" for i in range(1, count + 1)) + (newline if count else "")
    with path.open("w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    out = io.StringIO()
    err = io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        rc = cfs.main(argv)
    return rc, out.getvalue(), err.getvalue()


class RepoFileSizeTest(unittest.TestCase):
    def test_real_repo_passes_check(self) -> None:
        rc, out, _ = _run_cli(["--check", "--json"])
        self.assertEqual(rc, 0, out)
        parsed = json.loads(out)
        self.assertTrue(parsed["ok"])
        self.assertEqual(parsed["max_lines"], cfs.DEFAULT_MAX_LINES)
        self.assertEqual(parsed["violations"], [])

    def test_real_repo_report_json(self) -> None:
        rc, out, _ = _run_cli(["--report", "--json"])
        self.assertEqual(rc, 0)
        parsed = json.loads(out)
        self.assertLessEqual(len(parsed["top_files"]), 20)
        line_counts = [item["lines"] for item in parsed["top_files"]]
        self.assertEqual(line_counts, sorted(line_counts, reverse=True))


class RatchetBehaviorTest(unittest.TestCase):
    def test_compliant_new_oversized_and_grew_rules(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write_lines(root / "src" / "small.gd", 100)
            _write_lines(root / "src" / "exact_limit.gd", 100)
            _write_lines(root / "src" / "legacy.gd", 160)
            _write_lines(root / "src" / "addons" / "thirdparty.gd", 500)
            _write_lines(root / "src" / "prototypes" / "spike.gd", 500)

            baseline = root / "tools" / "qa" / "file_size_baseline.json"
            cfs.write_baseline(baseline, max_lines=100, files={"src/legacy.gd": 160})

            # Clean pass (addons/ and prototypes/ excluded)
            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 0, out)
            parsed = json.loads(out)
            self.assertEqual(parsed["total_files"], 3)
            self.assertEqual(parsed["compliant_files"], 2)
            self.assertEqual(parsed["grandfathered_files"], 1)

            # New oversized file not in baseline -> FAIL
            _write_lines(root / "src" / "brand_new.gd", 101)
            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            parsed = json.loads(out)
            self.assertEqual(len(parsed["violations"]), 1)
            self.assertEqual(parsed["violations"][0]["kind"], "new_oversized")
            self.assertEqual(parsed["violations"][0]["path"], "src/brand_new.gd")

            # Remove brand_new.gd and grow grandfathered legacy.gd by 1 line -> FAIL
            (root / "src" / "brand_new.gd").unlink()
            _write_lines(root / "src" / "legacy.gd", 161)
            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            parsed = json.loads(out)
            self.assertEqual(len(parsed["violations"]), 1)
            self.assertEqual(parsed["violations"][0]["kind"], "grew")
            self.assertEqual(parsed["violations"][0]["delta"], 1)

    def test_shrink_hints_and_tighten_never_raises(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            _write_lines(root / "src" / "shrunk_lots.gd", 120)    # was 200 (-80 -> hint)
            _write_lines(root / "src" / "shrunk_little.gd", 170)  # was 200 (-30 -> no hint)
            _write_lines(root / "src" / "now_ok.gd", 90)          # was 150 (<= 100 -> hint + removed)
            _write_lines(root / "src" / "grew_bad.gd", 220)       # was 200 (grew! tighten must NOT raise)
            _write_lines(root / "src" / "new_bad.gd", 130)        # not in baseline (tighten must NOT add)

            baseline = root / "tools" / "qa" / "file_size_baseline.json"
            cfs.write_baseline(
                baseline,
                max_lines=100,
                files={
                    "src/shrunk_lots.gd": 200,
                    "src/shrunk_little.gd": 200,
                    "src/now_ok.gd": 150,
                    "src/deleted.gd": 180,
                    "src/grew_bad.gd": 200,
                },
            )

            # Check detects 2 violations (grew_bad + new_bad) and 3 hints (shrunk_lots, now_ok, deleted)
            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            parsed = json.loads(out)
            self.assertEqual({v["kind"] for v in parsed["violations"]}, {"grew", "new_oversized"})
            self.assertEqual(
                {h["kind"] for h in parsed["hints"]},
                {"shrunk", "now_compliant", "missing_from_disk"},
            )

            # --tighten lowers shrunk_lots & shrunk_little, removes now_ok & deleted,
            # keeps grew_bad at 200, and does NOT add new_bad.
            rc, out, _ = _run_cli(["--root", str(root), "--tighten", "--json"])
            self.assertEqual(rc, 0)
            tightened = cfs.load_baseline(baseline)["files"]
            self.assertEqual(
                tightened,
                {
                    "src/grew_bad.gd": 200,
                    "src/shrunk_little.gd": 170,
                    "src/shrunk_lots.gd": 120,
                },
            )

            # Violations still fail after --tighten
            rc, _, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 1)

            # --update-baseline intentionally refreshes baseline and makes --check pass
            rc, out, _ = _run_cli(["--root", str(root), "--update-baseline", "--json"])
            self.assertEqual(rc, 0)
            upd = json.loads(out)
            self.assertEqual([x["path"] for x in upd["diff"]["added"]], ["src/new_bad.gd"])
            self.assertEqual([x["path"] for x in upd["diff"]["raised"]], ["src/grew_bad.gd"])
            rc, _, _ = _run_cli(["--root", str(root), "--check"])
            self.assertEqual(rc, 0)

    def test_crlf_and_lf_count_identically(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            p_lf = root / "lf.gd"
            p_crlf = root / "crlf.gd"
            _write_lines(p_lf, 42, newline="\n")
            _write_lines(p_crlf, 42, newline="\r\n")
            self.assertEqual(cfs.count_file_lines(p_lf), 42)
            self.assertEqual(cfs.count_file_lines(p_crlf), 42)


if __name__ == "__main__":
    unittest.main()
