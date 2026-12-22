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
import subprocess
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

    def test_grew_violation_suggests_up_to_five_under_budget_siblings(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            sess = root / "src" / "gameplay" / "session"
            _write_lines(sess / "game_query.gd", 210)          # grew above baseline 200
            _write_lines(sess / "query_chronicle.gd", 40)      # under budget, shares 'query'
            _write_lines(sess / "query_economy.gd", 60)        # under budget, shares 'query'
            _write_lines(sess / "query_market.gd", 80)         # under budget, shares 'query'
            _write_lines(sess / "alpha_helper.gd", 30)         # under budget
            _write_lines(sess / "beta_helper.gd", 50)          # under budget
            _write_lines(sess / "gamma_helper.gd", 70)         # under budget (6th -> capped at 5)
            _write_lines(sess / "other_monolith.gd", 150)      # over budget (> 100) -> excluded
            _write_lines(root / "src" / "gameplay" / "other" / "query_other.gd", 20)  # other dir -> excluded

            baseline = root / "tools" / "qa" / "file_size_baseline.json"
            cfs.write_baseline(
                baseline,
                max_lines=100,
                files={
                    "src/gameplay/session/game_query.gd": 200,
                    "src/gameplay/session/other_monolith.gd": 150,
                },
            )

            rc, out, _ = _run_cli(["--root", str(root), "--check", "--json"])
            self.assertEqual(rc, 1)
            parsed = json.loads(out)
            self.assertEqual(len(parsed["violations"]), 1)
            v = parsed["violations"][0]
            self.assertEqual(v["kind"], "grew")
            sibs = v["suggested_siblings"]
            self.assertEqual(len(sibs), 5)
            sib_names = [s["name"] for s in sibs]
            # Token-matching siblings come first, over-budget and other-dir files excluded
            self.assertEqual(sib_names[:3], ["query_chronicle.gd", "query_economy.gd", "query_market.gd"])
            self.assertNotIn("other_monolith.gd", sib_names)
            self.assertNotIn("query_other.gd", sib_names)
            self.assertIn("query_chronicle.gd (40L)", v["message"])
            self.assertIn("query_economy.gd (60L)", v["message"])

    def test_check_monotonic_git_and_waivers(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            baseline = root / "tools" / "qa" / "file_size_baseline.json"
            cfs.write_baseline(
                baseline,
                max_lines=1500,
                files={"src/a.gd": 2000, "src/b.gd": 1800},
            )

            def _git(*args: str) -> None:
                res = subprocess.run(
                    ["git", *args],
                    cwd=root,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True,
                )
                self.assertEqual(res.returncode, 0, res.stdout)

            _git("init", "-b", "main")
            _git("config", "user.email", "test@example.com")
            _git("config", "user.name", "Test User")
            _git("add", "tools/qa/file_size_baseline.json")
            _git("commit", "-m", "initial baseline")

            # 1. Missing base ref (shallow clone) skips cleanly with exit 0
            rc_skip, out_skip, _ = _run_cli(
                ["--root", str(root), "--check-monotonic", "--base", "nonexistent_ref", "--json"]
            )
            self.assertEqual(rc_skip, 0, out_skip)
            self.assertTrue(json.loads(out_skip)["skipped"])

            # 2. Lowering a limit & removing a file passes
            cfs.write_baseline(baseline, max_lines=1500, files={"src/a.gd": 1900})
            rc_ok, out_ok, _ = _run_cli(["--root", str(root), "--check-monotonic", "--base", "main", "--json"])
            self.assertEqual(rc_ok, 0, out_ok)
            parsed_ok = json.loads(out_ok)
            self.assertTrue(parsed_ok["ok"])
            self.assertFalse(parsed_ok["skipped"])

            # 3. Raising max_lines, raising existing limit, or adding unwaived file -> FAIL
            cfs.write_baseline(
                baseline,
                max_lines=1600,
                files={"src/a.gd": 2100, "src/b.gd": 1800, "src/new_big.gd": 1700},
            )
            rc_fail, out_fail, _ = _run_cli(["--root", str(root), "--check-monotonic", "--base", "main", "--json"])
            self.assertEqual(rc_fail, 1, out_fail)
            parsed_fail = json.loads(out_fail)
            self.assertEqual(
                {v["kind"] for v in parsed_fail["violations"]},
                {"max_lines_raised", "limit_raised", "new_file_added"},
            )

            # 4. New file with explicit inline waiver_reason passes
            baseline.write_text(
                json.dumps(
                    {
                        "schema_version": 1,
                        "max_lines": 1500,
                        "scope": "src/**/*.gd",
                        "files": {
                            "src/a.gd": 2000,
                            "src/b.gd": 1800,
                            "src/new_big.gd": {
                                "lines": 1700,
                                "waiver_reason": "Generated parser table pending split in EPIC-099",
                            },
                        },
                    },
                    indent=2,
                )
                + "\n",
                encoding="utf-8",
            )
            rc_waived, out_waived, _ = _run_cli(
                ["--root", str(root), "--check-monotonic", "--base", "main", "--json"]
            )
            self.assertEqual(rc_waived, 0, out_waived)
            parsed_waived = json.loads(out_waived)
            self.assertTrue(parsed_waived["ok"])
            self.assertEqual(len(parsed_waived["waived_additions"]), 1)
            self.assertEqual(parsed_waived["waived_additions"][0]["path"], "src/new_big.gd")

            # 5. CLI --waiver-reason flag also waives a newly added file
            cfs.write_baseline(
                baseline,
                max_lines=1500,
                files={"src/a.gd": 2000, "src/b.gd": 1800, "src/new_big.gd": 1700},
            )
            rc_flag, out_flag, _ = _run_cli(
                [
                    "--root",
                    str(root),
                    "--check-monotonic",
                    "--base",
                    "main",
                    "--waiver-reason",
                    "Temporary waiver approved in review",
                    "--json",
                ]
            )
            self.assertEqual(rc_flag, 0, out_flag)
            self.assertTrue(json.loads(out_flag)["ok"])


if __name__ == "__main__":
    unittest.main()
