#!/usr/bin/env python3
"""Unit tests for tools/qa/run_log.py and ttd.run_log.v1 schema parity with run_log.gd.

Run:
    python -I -m unittest discover -s tests/unit/tools -p test_run_log.py -v
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import pathlib
import re
import sys
import tempfile
import time
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
RUN_LOG_PY = REPO_ROOT / "tools" / "qa" / "run_log.py"
RUN_LOG_GD = REPO_ROOT / "tools" / "qa" / "run_log.gd"


def _load_run_log():
    spec = importlib.util.spec_from_file_location("qa_run_log", RUN_LOG_PY)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


rl = _load_run_log()


class RunLoggerTest(unittest.TestCase):
    def test_context_manager_writes_valid_utf8_lf_jsonl(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_ctx_") as td:
            log_file = pathlib.Path(td) / "nested" / "sample.jsonl"
            with rl.RunLogger("capture_screen", log_file, metadata={"seed": 7}) as log:
                log.step("boot_world", status="ok", duration_ms=120)
                log.shot(
                    "map",
                    "production/qa/evidence/smoke/01_map.png",
                    width=1920,
                    height=1080,
                    duration_ms=45,
                    fps=59.8,
                    frame_time_ms=16.7,
                    status="pass",
                )
                log.shot(
                    "character",
                    "production/qa/evidence/smoke/02_character.png",
                    width=1920,
                    height=1080,
                    duration_ms=32,
                    status="pass",
                )
                log.metric("memory_mb", 412.5, unit="MiB")
                log.warning("minor tooltip offset")

            raw_bytes = log_file.read_bytes()
            self.assertNotIn(b"\r\n", raw_bytes)
            self.assertTrue(raw_bytes.endswith(b"\n"))

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])
            self.assertEqual(val["record_count"], 7)

            records = rl.read_log_file(log_file)
            self.assertEqual(records[0]["type"], "run_start")
            self.assertEqual(records[0]["details"]["seed"], 7)
            self.assertEqual(records[-1]["type"], "run_end")
            self.assertEqual(records[-1]["status"], "pass")
            self.assertEqual(records[-1]["details"]["warnings"], 1)
            self.assertEqual(records[-1]["details"]["errors"], 0)
            self.assertEqual(
                records[-1]["details"]["artifacts"],
                [
                    "production/qa/evidence/smoke/01_map.png",
                    "production/qa/evidence/smoke/02_character.png",
                ],
            )

    def test_context_manager_records_exception_and_marks_fail(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_exc_") as td:
            log_file = pathlib.Path(td) / "boom.jsonl"
            with self.assertRaises(RuntimeError):
                with rl.RunLogger("selftest", log_file) as log:
                    log.step("init", status="ok")
                    raise RuntimeError("simulated crash")

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])
            records = rl.read_log_file(log_file)
            self.assertEqual([r["type"] for r in records], ["run_start", "step", "error", "run_end"])
            self.assertIn("simulated crash", records[2]["details"]["message"])
            self.assertEqual(records[-1]["status"], "fail")
            self.assertEqual(records[-1]["details"]["exit_code"], 1)

    def test_dry_run_status_and_default_path(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_dry_") as td:
            base = pathlib.Path(td) / "reports" / "runs"
            with rl.RunLogger("capture screen!", base_dir=base, dry_run=True) as log:
                log.shot("map", "out/01_map.png", width=1280, height=720, status="dry_run")
                expected_path = log.log_path

            self.assertTrue(expected_path.is_file())
            self.assertEqual(expected_path.parent, base)
            self.assertTrue(expected_path.name.startswith("capture-screen-"))
            self.assertTrue(expected_path.name.endswith(".jsonl"))

            val = rl.validate_log_file(expected_path)
            self.assertTrue(val["ok"], val["errors"])
            records = rl.read_log_file(expected_path)
            self.assertEqual(records[0]["status"], "dry_run")
            self.assertEqual(records[-1]["status"], "dry_run")


class SchemaValidationTest(unittest.TestCase):
    def _write_lines(self, path: pathlib.Path, lines: list[str]) -> None:
        path.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")

    def test_gdscript_utc_timestamp_without_millis_is_valid(self) -> None:
        rec = rl.make_record(
            "run_start",
            tool="capture_screen",
            run_id="capture_screen-20261220T003500Z-abcdef",
            status="running",
            elapsed_ms=0,
            ts="2026-12-20T00:35:00Z",
        )
        self.assertEqual(rl.validate_record(rec, 1), [])

    def test_malformed_json_and_schema_violations_detected(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_bad_") as td:
            bad = pathlib.Path(td) / "bad.jsonl"
            valid_start = json.dumps(
                rl.make_record(
                    "run_start",
                    tool="t",
                    run_id="r1",
                    status="running",
                    elapsed_ms=0,
                )
            )
            wrong_schema = json.dumps(
                {
                    "schema": "ttd.run_log.v999",
                    "type": "step",
                    "ts": "2026-12-20T00:00:00Z",
                    "elapsed_ms": 1,
                    "tool": "t",
                    "run_id": "r1",
                    "status": "ok",
                    "details": {},
                }
            )
            bad_fields = json.dumps(
                {
                    "schema": rl.SCHEMA_VERSION,
                    "type": "bogus",
                    "ts": "not-a-timestamp",
                    "elapsed_ms": True,
                    "tool": "",
                    "run_id": "",
                    "status": "exploded",
                    "details": "not-a-dict",
                }
            )
            missing_shot_target = json.dumps(
                {
                    "schema": rl.SCHEMA_VERSION,
                    "type": "shot",
                    "ts": "2026-12-20T00:00:01Z",
                    "elapsed_ms": 10,
                    "tool": "t",
                    "run_id": "r2",
                    "status": "pass",
                    "details": {"path": "x.png"},
                }
            )
            self._write_lines(
                bad,
                [
                    valid_start,
                    "{not valid json",
                    "",
                    wrong_schema,
                    bad_fields,
                    missing_shot_target,
                ],
            )
            res = rl.validate_log_file(bad)
            self.assertFalse(res["ok"])
            joined = "\n".join(res["errors"])
            self.assertIn("line 2: malformed JSON", joined)
            self.assertIn("line 3: blank line", joined)
            self.assertIn("expected schema 'ttd.run_log.v1'", joined)
            self.assertIn("invalid type 'bogus'", joined)
            self.assertIn("invalid ISO-8601 UTC timestamp", joined)
            self.assertIn("elapsed_ms must be a non-negative int", joined)
            self.assertIn("details must be a JSON object", joined)
            self.assertIn("shot record requires non-empty details.target", joined)
            self.assertIn("missing required 'run_end'", joined)
            self.assertIn("multiple run_id values", joined)

    def test_partial_log_requires_allow_partial_flag(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_partial_") as td:
            partial = pathlib.Path(td) / "partial.jsonl"
            rec = rl.make_record(
                "run_start", tool="t", run_id="r1", status="running", elapsed_ms=0
            )
            self._write_lines(partial, [json.dumps(rec)])

            strict = rl.validate_log_file(partial, allow_partial=False)
            self.assertFalse(strict["ok"])
            self.assertIn("missing required 'run_end'", "\n".join(strict["errors"]))

            relaxed = rl.validate_log_file(partial, allow_partial=True)
            self.assertTrue(relaxed["ok"], relaxed["errors"])

    def test_missing_or_empty_file_fails_validation(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_empty_") as td:
            missing = pathlib.Path(td) / "nope.jsonl"
            self.assertFalse(rl.validate_log_file(missing)["ok"])

            empty = pathlib.Path(td) / "empty.jsonl"
            empty.write_text("", encoding="utf-8")
            res = rl.validate_log_file(empty)
            self.assertFalse(res["ok"])
            self.assertIn("empty", "\n".join(res["errors"]))

    def test_gdscript_and_python_schema_constants_match(self) -> None:
        gd_text = RUN_LOG_GD.read_text(encoding="utf-8")
        self.assertIn(f'const SCHEMA_VERSION := "{rl.SCHEMA_VERSION}"', gd_text)
        for rec_type in rl.VALID_RECORD_TYPES:
            self.assertRegex(gd_text, rf'"{re.escape(rec_type)}"')
        for st in rl.VALID_STATUSES:
            self.assertRegex(gd_text, rf'"{re.escape(st)}"')

    def test_validate_rejects_missing_step_name_duplicates_and_non_monotonic_elapsed(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_strict_") as td:
            bad = pathlib.Path(td) / "strict.jsonl"
            lines = [
                json.dumps(rl.make_record("run_start", tool="t", run_id="r1", status="running", elapsed_ms=10)),
                json.dumps(rl.make_record("run_start", tool="t", run_id="r1", status="running", elapsed_ms=15)),
                json.dumps(rl.make_record("step", tool="t", run_id="r1", status="ok", elapsed_ms=20, details={})),
                json.dumps(
                    rl.make_record(
                        "step", tool="t", run_id="r1", status="ok", elapsed_ms=12, details={"target": "map"}
                    )
                ),
                json.dumps(rl.make_record("run_end", tool="t", run_id="r1", status="pass", elapsed_ms=25)),
                json.dumps(rl.make_record("run_end", tool="t", run_id="r1", status="pass", elapsed_ms=30)),
            ]
            self._write_lines(bad, lines)
            res = rl.validate_log_file(bad)
            self.assertFalse(res["ok"])
            joined = "\n".join(res["errors"])
            self.assertIn("duplicate 'run_start'", joined)
            self.assertIn("duplicate 'run_end'", joined)
            self.assertIn("step record requires non-empty details.name or details.target", joined)
            self.assertIn("elapsed_ms must be monotonically non-decreasing (12 < 20)", joined)

            # A step with details.target (instead of details.name) is accepted when monotonic and single start/end.
            good = pathlib.Path(td) / "good_target.jsonl"
            self._write_lines(
                good,
                [
                    json.dumps(rl.make_record("run_start", tool="t", run_id="r2", status="running", elapsed_ms=0)),
                    json.dumps(
                        rl.make_record(
                            "step", tool="t", run_id="r2", status="ok", elapsed_ms=5, details={"target": "sect"}
                        )
                    ),
                    json.dumps(rl.make_record("run_end", tool="t", run_id="r2", status="pass", elapsed_ms=10)),
                ],
            )
            self.assertTrue(rl.validate_log_file(good)["ok"])

    def test_summarize_excludes_failed_and_skipped_shot_artifacts(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_art_") as td:
            log_file = pathlib.Path(td) / "shots.jsonl"
            with rl.RunLogger("capture_screen", log_file) as log:
                log.shot("map", "out/01_map.png", width=1920, height=1080, status="pass")
                log.shot("character", "out/02_char.png", width=1920, height=1080, status="ok")
                log.shot("dao_do", "out/03_failed.png", width=0, height=0, status="fail")
                log.shot("watchlist", "out/04_skipped.png", width=0, height=0, status="skip")
                log.shot("combat", "out/05_dry.png", width=1920, height=1080, status="dry_run")

            summary = rl.summarize_log(log_file)
            self.assertEqual(summary["artifacts"], ["out/01_map.png", "out/02_char.png"])
            self.assertNotIn("out/03_failed.png", summary["artifacts"])
            self.assertNotIn("out/04_skipped.png", summary["artifacts"])
            self.assertNotIn("out/05_dry.png", summary["artifacts"])


class CliWrapSummarizeValidateTest(unittest.TestCase):
    def test_wrap_passing_command_preserves_exit_and_output(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_wrap_ok_") as td:
            log_file = pathlib.Path(td) / "wrap-ok.jsonl"
            out_buf = io.StringIO()
            err_buf = io.StringIO()
            with contextlib.redirect_stdout(out_buf), contextlib.redirect_stderr(err_buf):
                rc = rl.main(
                    [
                        "wrap",
                        "--tool",
                        "echo_test",
                        "--log",
                        str(log_file),
                        "--",
                        sys.executable,
                        "-I",
                        "-c",
                        "print('hello-wrap')",
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertIn("hello-wrap", out_buf.getvalue())
            self.assertEqual(err_buf.getvalue(), "")

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])
            summary = rl.summarize_log(log_file)
            self.assertEqual(summary["status"], "pass")
            self.assertEqual(summary["exit_code"], 0)
            self.assertEqual(summary["tool"], "echo_test")
            self.assertEqual(summary["error_count"], 0)

    def test_wrap_failing_command_preserves_nonzero_exit_code(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_wrap_fail_") as td:
            log_file = pathlib.Path(td) / "wrap-fail.jsonl"
            out_buf = io.StringIO()
            err_buf = io.StringIO()
            with contextlib.redirect_stdout(out_buf), contextlib.redirect_stderr(err_buf):
                rc = rl.main(
                    [
                        "wrap",
                        "--tool",
                        "fail_test",
                        "--log",
                        str(log_file),
                        "--quiet",
                        "--",
                        sys.executable,
                        "-I",
                        "-c",
                        "import sys; sys.stderr.write('boom-detail\\n'); sys.exit(7)",
                    ]
                )
            self.assertEqual(rc, 7)
            self.assertEqual(out_buf.getvalue(), "")
            self.assertEqual(err_buf.getvalue(), "")

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])
            summary = rl.summarize_log(log_file)
            self.assertEqual(summary["status"], "fail")
            self.assertEqual(summary["exit_code"], 7)
            self.assertEqual(summary["error_count"], 1)
            self.assertIn("boom-detail", summary["errors"][0])

    def test_wrap_timeout_returns_124(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_wrap_to_") as td:
            log_file = pathlib.Path(td) / "wrap-timeout.jsonl"
            rc = rl.run_wrap_command(
                "slow_cmd",
                [sys.executable, "-I", "-c", "import time; time.sleep(5)"],
                log_path=log_file,
                timeout=0.2,
                quiet=True,
            )
            self.assertEqual(rc, 124)
            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])
            summary = rl.summarize_log(log_file)
            self.assertEqual(summary["status"], "fail")
            self.assertEqual(summary["exit_code"], 124)
            self.assertIn("timed out", summary["errors"][0])

    def test_cli_summarize_and_validate(self) -> None:
        with tempfile.TemporaryDirectory(prefix="run_log_cli_") as td:
            log_file = pathlib.Path(td) / "run.jsonl"
            with rl.RunLogger("capture_screen", log_file) as log:
                log.shot("map", "production/qa/evidence/a/01_map.png", width=1920, height=1080, status="pass")
                log.metric("shots_total", 1)

            # summarize --json
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc_json = rl.main(["summarize", str(log_file), "--json"])
            self.assertEqual(rc_json, 0)
            decoded = json.loads(buf.getvalue())
            self.assertEqual(decoded["status"], "pass")
            self.assertEqual(decoded["artifacts"], ["production/qa/evidence/a/01_map.png"])
            self.assertEqual(decoded["counts"]["shot"], 1)

            # summarize text
            buf_txt = io.StringIO()
            with contextlib.redirect_stdout(buf_txt):
                rc_txt = rl.main(["summarize", str(log_file)])
            self.assertEqual(rc_txt, 0)
            self.assertIn("[PASS] tool=capture_screen", buf_txt.getvalue())
            self.assertIn("01_map.png", buf_txt.getvalue())

            # validate CLI
            buf_val = io.StringIO()
            with contextlib.redirect_stdout(buf_val):
                rc_val = rl.main(["validate", str(log_file)])
            self.assertEqual(rc_val, 0)
            self.assertIn("VALID", buf_val.getvalue())

            # missing file summarize returns 1
            err_buf = io.StringIO()
            with contextlib.redirect_stderr(err_buf):
                rc_missing = rl.main(["summarize", str(pathlib.Path(td) / "missing.jsonl")])
            self.assertEqual(rc_missing, 1)

    def test_wrap_streams_stdout_live_before_child_exits(self) -> None:
        class _TimestampWriter:
            def __init__(self) -> None:
                self.events: list[tuple[float, str]] = []

            def write(self, s: str) -> int:
                if s:
                    self.events.append((time.monotonic(), s))
                return len(s)

            def flush(self) -> None:
                pass

        with tempfile.TemporaryDirectory(prefix="run_log_stream_") as td:
            log_file = pathlib.Path(td) / "stream.jsonl"
            writer = _TimestampWriter()
            err_buf = io.StringIO()
            with contextlib.redirect_stdout(writer), contextlib.redirect_stderr(err_buf):
                rc = rl.run_wrap_command(
                    "stream_test",
                    [
                        sys.executable,
                        "-I",
                        "-c",
                        "import sys, time; print('chunk-1', flush=True); time.sleep(0.25); print('chunk-2', flush=True)",
                    ],
                    log_path=log_file,
                )
            self.assertEqual(rc, 0)
            t_first = next(t for t, txt in writer.events if "chunk-1" in txt)
            t_second = next(t for t, txt in writer.events if "chunk-2" in txt)
            self.assertGreaterEqual(
                t_second - t_first,
                0.10,
                f"Expected live streaming gap >= 0.10s, got {t_second - t_first:.4f}s",
            )


if __name__ == "__main__":
    unittest.main()
