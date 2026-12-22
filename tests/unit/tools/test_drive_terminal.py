"""Unit and live Godot 4.7.1 integration tests for ``tools/qa/drive_terminal.py``."""

from __future__ import annotations

import importlib.util
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]


def _load_mod(name: str, rel_path: str):
    path = REPO_ROOT / rel_path
    spec = importlib.util.spec_from_file_location(name, str(path))
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


drive_terminal = _load_mod("_test_drive_terminal_mod", "tools/qa/drive_terminal.py")
run_log = _load_mod("_test_run_log_mod", "tools/qa/run_log.py")


class _FakePipeWriter:
    """In-memory line-buffered stdin pipe feeding a handler callback on each newline."""

    def __init__(self, on_line):
        self._on_line = on_line
        self._buf = ""
        self.closed = False
        self.written: list[str] = []

    def write(self, data: str) -> int:
        if self.closed:
            raise ValueError("write to closed pipe")
        self._buf += data
        while "\n" in self._buf:
            line, self._buf = self._buf.split("\n", 1)
            self.written.append(line)
            self._on_line(line)
        return len(data)

    def flush(self) -> None:
        pass

    def close(self) -> None:
        self.closed = True


class _FakePipeReader:
    """Thread-safe blocking line iterator mimicking ``proc.stdout`` / ``proc.stderr``."""

    def __init__(self) -> None:
        self._cond = threading.Condition()
        self._lines: list[str | None] = []
        self.closed = False

    def push(self, line: str) -> None:
        with self._cond:
            self._lines.append(line + "\n")
            self._cond.notify_all()

    def push_eof(self) -> None:
        with self._cond:
            self._lines.append(None)
            self._cond.notify_all()

    def __iter__(self):
        return self

    def __next__(self) -> str:
        with self._cond:
            while not self._lines:
                if self.closed:
                    raise StopIteration
                self._cond.wait(timeout=0.05)
            item = self._lines.pop(0)
            if item is None:
                raise StopIteration
            return item

    def close(self) -> None:
        with self._cond:
            self.closed = True
            self._lines.append(None)
            self._cond.notify_all()


class _FakePopen:
    """Minimal ``subprocess.Popen`` fake for deterministic protocol/timeout/teardown tests."""

    def __init__(
        self,
        *,
        startup_frames: list[str],
        responder=None,
        hang_on_wait: bool = False,
        hang_on_terminate: bool = False,
        stderr_lines: list[str] | None = None,
    ) -> None:
        self.stdout = _FakePipeReader()
        self.stderr = _FakePipeReader()
        self.stdin = _FakePipeWriter(self._handle_stdin)
        self._responder = responder
        self._hang_on_wait = hang_on_wait
        self._hang_on_terminate = hang_on_terminate
        self._returncode: int | None = None
        self.terminated = False
        self.killed = False
        self.received_commands: list[dict[str, Any]] = []

        for sl in stderr_lines or []:
            self.stderr.push(sl)
        for line in startup_frames:
            self.stdout.push(line)

    def _handle_stdin(self, raw: str) -> None:
        req = json.loads(raw)
        self.received_commands.append(req)
        cmd = str(req.get("cmd", ""))
        req_id = req.get("id")
        if cmd == "quit":
            if not self._hang_on_wait:
                self.stdout.push(
                    json.dumps(
                        {
                            "type": "result",
                            "id": req_id,
                            "command": "quit",
                            "ok": True,
                            "output": "",
                            "data": None,
                            "error": "",
                        }
                    )
                )
                self.stdout.push(json.dumps({"type": "bye"}))
                self.stdout.push_eof()
                self.stderr.push_eof()
                self._returncode = 0
            return
        if self._responder is not None:
            resp = self._responder(req)
            if resp is not None:
                self.stdout.push(json.dumps(resp))

    def poll(self) -> int | None:
        return self._returncode

    def wait(self, timeout: float | None = None) -> int:
        if self._returncode is not None:
            return self._returncode
        if self._hang_on_wait and not self.killed:
            if not self.terminated or self._hang_on_terminate:
                raise subprocess.TimeoutExpired(cmd="fake", timeout=timeout or 0.1)
        self._returncode = 0
        return 0

    def terminate(self) -> None:
        self.terminated = True
        if not self._hang_on_terminate:
            self._returncode = -15
            self.stdout.push_eof()
            self.stderr.push_eof()

    def kill(self) -> None:
        self.killed = True
        self._returncode = -9
        self.stdout.push_eof()
        self.stderr.push_eof()


class DriveTerminalUnitTests(unittest.TestCase):
    """Fast deterministic tests using mocked subprocesses."""

    def test_build_godot_command_uses_editor_console_and_worktree_path(self) -> None:
        cmd = drive_terminal.build_godot_command(
            godot="C:/Godot/Godot_v4.7.1-stable_win64_console.exe",
            project_root=REPO_ROOT,
            seed=42,
            overrides=["combat_rankings.enabled=false"],
        )
        self.assertEqual(cmd[0], "C:/Godot/Godot_v4.7.1-stable_win64_console.exe")
        self.assertIn("--headless", cmd)
        self.assertIn("--no-header", cmd)
        self.assertIn("--path", cmd)
        self.assertEqual(cmd[cmd.index("--path") + 1], str(REPO_ROOT.resolve()))
        self.assertIn("res://src/debug_terminal/terminal_main.gd", cmd)
        self.assertIn("--json", cmd)
        self.assertIn("--stay-open", cmd)
        self.assertIn("--no-llm", cmd)
        self.assertEqual(cmd[cmd.index("--seed") + 1], "42")
        self.assertEqual(cmd[cmd.index("--set") + 1], "combat_rankings.enabled=false")

    def test_client_context_manager_mocked_roundtrip_and_teardown(self) -> None:
        fake_holder: dict[str, _FakePopen] = {}

        def _respond(req: dict[str, Any]) -> dict[str, Any]:
            cmd = str(req["cmd"])
            return {
                "type": "result",
                "id": req["id"],
                "command": cmd,
                "ok": not cmd.startswith("bad"),
                "output": f"ran {cmd}",
                "data": {"echo": cmd},
                "error": "Unknown command" if cmd.startswith("bad") else "",
            }

        def _popen(*_args, **_kwargs):
            p = _FakePopen(
                startup_frames=[
                    "Godot Engine noise line ignored",
                    json.dumps(
                        {
                            "type": "ready",
                            "protocol_version": 1,
                            "seed": 42,
                            "mode": "stay_open",
                            "has_session": False,
                            "overrides": [],
                        }
                    ),
                ],
                responder=_respond,
            )
            fake_holder["proc"] = p
            return p

        with drive_terminal.TerminalClient(seed=42, popen_factory=_popen) as tc:
            self.assertEqual(tc.ready.get("protocol_version"), 1)
            self.assertEqual(tc.noise_lines, ["Godot Engine noise line ignored"])
            r1 = tc.send("status")
            self.assertTrue(r1["ok"])
            self.assertEqual(r1["data"], {"echo": "status"})
            r2 = tc.snapshot_save("s0")
            self.assertEqual(r2["command"], "snapshot save s0")
            r3 = tc.query("world_ledgers", "eras", {"limit": 5})
            self.assertEqual(r3["command"], 'query world_ledgers eras {"limit":5}')
            r4 = tc.snapshot_load("s0")
            self.assertEqual(r4["command"], "snapshot load s0")

        proc = fake_holder["proc"]
        self.assertEqual(proc.poll(), 0)
        self.assertEqual(proc.received_commands[-1]["cmd"], "quit")
        self.assertFalse(proc.terminated)
        self.assertFalse(proc.killed)

    def test_client_timeout_and_forced_kill_fallback(self) -> None:
        fake_holder: dict[str, _FakePopen] = {}

        def _popen(*_args, **_kwargs):
            p = _FakePopen(
                startup_frames=[
                    json.dumps({"type": "ready", "protocol_version": 1, "mode": "stay_open"})
                ],
                responder=lambda _req: None,  # never responds -> triggers timeout
                hang_on_wait=True,
                hang_on_terminate=True,
                stderr_lines=["simulated hang"],
            )
            fake_holder["proc"] = p
            return p

        with self.assertRaises(drive_terminal.TerminalTimeoutError) as ctx:
            with drive_terminal.TerminalClient(
                timeout=0.08, close_timeout=0.05, popen_factory=_popen
            ) as tc:
                tc.send("cul 1")
        self.assertIn("simulated hang", str(ctx.exception))
        proc = fake_holder["proc"]
        self.assertTrue(proc.terminated)
        self.assertTrue(proc.killed)

    def test_client_startup_error_frame_raises_and_closes(self) -> None:
        fake_holder: dict[str, _FakePopen] = {}

        def _popen(*_args, **_kwargs):
            p = _FakePopen(
                startup_frames=[
                    json.dumps(
                        {
                            "type": "error",
                            "protocol_version": 1,
                            "ok": False,
                            "error": "--set bad.key=1: no data file bad",
                        }
                    )
                ],
            )
            fake_holder["proc"] = p
            return p

        with self.assertRaises(drive_terminal.TerminalStartupError) as ctx:
            drive_terminal.TerminalClient(popen_factory=_popen).start()
        self.assertIn("no data file bad", str(ctx.exception))
        self.assertTrue(fake_holder["proc"].stdin.closed)

    def test_cli_summary_ndjson_compact_exit_codes_and_run_log(self) -> None:
        def _respond(req: dict[str, Any]) -> dict[str, Any]:
            cmd = str(req["cmd"])
            ok = cmd != "boom"
            return {
                "type": "result",
                "id": req["id"],
                "command": cmd,
                "ok": ok,
                "output": f"out:{cmd}",
                "data": {"cmd": cmd} if ok else None,
                "error": "" if ok else "Unknown command 'boom'",
            }

        def _make_client(**kwargs):
            def _popen(*_a, **_kw):
                return _FakePopen(
                    startup_frames=[
                        json.dumps({"type": "ready", "protocol_version": 1, "mode": "stay_open"})
                    ],
                    responder=_respond,
                )

            return drive_terminal.TerminalClient(popen_factory=_popen, **kwargs)

        with tempfile.TemporaryDirectory() as tmp:
            script_path = Path(tmp) / "cmds.txt"
            script_path.write_text("# comment\nstatus\n\nquery clock\n", encoding="utf-8")
            log_path = Path(tmp) / "terminal.jsonl"

            # 1. Summary + compact + run_log + save-slot + script + commands + cmd
            out_buf = io.StringIO()
            rc = drive_terminal.run_cli(
                [
                    "--save-slot",
                    "slot1",
                    "--script",
                    str(script_path),
                    "--commands",
                    "snapshot save s0; cul 1",
                    "--cmd",
                    "snapshot load s0",
                    "--compact",
                    "--log",
                    str(log_path),
                ],
                client_factory=_make_client,
                stdout=out_buf,
            )
            self.assertEqual(rc, 0)
            raw_out = out_buf.getvalue().strip()
            self.assertEqual(len(raw_out.splitlines()), 1, "--compact emits single-line JSON")
            summary = json.loads(raw_out)
            self.assertTrue(summary["ok"])
            self.assertEqual(
                [r["command"] for r in summary["results"]],
                [
                    "load slot1",
                    "status",
                    "query clock",
                    "snapshot save s0",
                    "cul 1",
                    "snapshot load s0",
                ],
            )
            self.assertIsInstance(summary["elapsed_ms"], int)
            val = run_log.validate_log_file(log_path)
            self.assertTrue(val["ok"], f"run_log validation failed: {val['errors']}")

            # 2. Failure preserves non-zero exit code + --ndjson stream
            nd_buf = io.StringIO()
            rc_fail = drive_terminal.run_cli(
                ["--cmd", "status", "--cmd", "boom", "--ndjson"],
                client_factory=_make_client,
                stdout=nd_buf,
            )
            self.assertEqual(rc_fail, 1)
            frames = [json.loads(line) for line in nd_buf.getvalue().splitlines() if line.strip()]
            self.assertEqual([f["type"] for f in frames], ["ready", "result", "result", "bye"])
            self.assertTrue(frames[1]["ok"])
            self.assertFalse(frames[2]["ok"])


class DriveTerminalLiveGodotTests(unittest.TestCase):
    """Live end-to-end tests against the real headless Godot 4.7.1 Debug Terminal."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.godot_bin = drive_terminal.resolve_godot_console(None)
        if os.name == "nt" and not Path(cls.godot_bin).is_file():
            raise unittest.SkipTest(f"Godot console binary not found at {cls.godot_bin}")

    @unittest.skipUnless(
        os.environ.get("TTD_RUN_LIVE_GODOT_TESTS") == "1",
        "set TTD_RUN_LIVE_GODOT_TESTS=1 to run live Godot integration tests",
    )
    def test_live_terminal_client_snapshot_rewind_and_query(self) -> None:
        with drive_terminal.TerminalClient(
            seed=42,
            overrides=["combat_rankings.enabled=false"],
            startup_timeout=60.0,
            timeout=90.0,
        ) as tc:
            self.assertEqual(tc.ready.get("type"), "ready")
            self.assertEqual(tc.ready.get("protocol_version"), 1)

            r_new = tc.send("new quick LiveTester 42")
            self.assertTrue(r_new["ok"], f"new quick failed: {r_new}")

            r_clk0 = tc.query("clock")
            self.assertTrue(r_clk0["ok"], f"query clock failed: {r_clk0}")
            abs0 = int(r_clk0["data"]["abs_season"])
            year0 = int(r_clk0["data"]["year"])
            season0 = int(r_clk0["data"]["season"])

            r_pl = tc.query("GameQuery.player")
            self.assertTrue(r_pl["ok"], f"query player failed: {r_pl}")
            self.assertEqual(r_pl["data"]["name"], "LiveTester")

            r_led = tc.query("world_ledgers", "eras", {"limit": 3})
            self.assertTrue(r_led["ok"], f"query world_ledgers failed: {r_led}")
            self.assertIsInstance(r_led["data"], dict)

            r_save = tc.snapshot_save("s0")
            self.assertTrue(r_save["ok"], f"snapshot save failed: {r_save}")
            self.assertEqual(r_save["data"]["name"], "s0")
            self.assertEqual(r_save["data"]["count"], 1)

            r_cul = tc.send("cul 2")
            self.assertTrue(r_cul["ok"], f"cul 2 failed: {r_cul}")
            r_clk1 = tc.query("clock")
            self.assertGreater(int(r_clk1["data"]["abs_season"]), abs0)

            r_load = tc.snapshot_load("s0")
            self.assertTrue(r_load["ok"], f"snapshot load failed: {r_load}")
            r_clk2 = tc.query("clock")
            self.assertEqual(int(r_clk2["data"]["abs_season"]), abs0)
            self.assertEqual(int(r_clk2["data"]["year"]), year0)
            self.assertEqual(int(r_clk2["data"]["season"]), season0)

            r_list = tc.snapshot_list()
            self.assertTrue(r_list["ok"])
            self.assertEqual(r_list["data"]["count"], 1)

            r_drop = tc.snapshot_drop("s0")
            self.assertTrue(r_drop["ok"])
            self.assertEqual(r_drop["data"]["count"], 0)

        self.assertIsNotNone(tc.proc)
        assert tc.proc is not None
        self.assertEqual(tc.proc.poll(), 0)

    @unittest.skipUnless(
        os.environ.get("TTD_RUN_LIVE_GODOT_TESTS") == "1",
        "set TTD_RUN_LIVE_GODOT_TESTS=1 to run live Godot integration tests",
    )
    def test_live_cli_invocation_rewind_and_run_log(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            log_path = Path(tmp) / "live_terminal.jsonl"
            proc = subprocess.run(
                [
                    sys.executable,
                    "-I",
                    str(REPO_ROOT / "tools" / "qa" / "drive_terminal.py"),
                    "--seed",
                    "42",
                    "--set",
                    "combat_rankings.enabled=false",
                    "--cmd",
                    "new quick CliTester 42",
                    "--cmd",
                    "snapshot save s0",
                    "--cmd",
                    "cul 1",
                    "--cmd",
                    "snapshot load s0",
                    "--cmd",
                    "query clock",
                    "--compact",
                    "--log",
                    str(log_path),
                ],
                cwd=str(REPO_ROOT),
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=180,
                check=False,
            )
            self.assertEqual(
                proc.returncode,
                0,
                f"CLI failed (rc={proc.returncode}): stdout={proc.stdout!r} stderr={proc.stderr!r}",
            )
            summary = json.loads(proc.stdout.strip())
            self.assertTrue(summary["ok"])
            self.assertEqual(len(summary["results"]), 5)
            saved_abs = int(summary["results"][1]["data"]["abs_season"])
            final_abs = int(summary["results"][4]["data"]["abs_season"])
            self.assertEqual(final_abs, saved_abs)

            val = run_log.validate_log_file(log_path)
            self.assertTrue(val["ok"], f"Live run_log invalid: {val['errors']}")

            # Non-zero exit code when a command returns ok=false.
            fail_proc = subprocess.run(
                [
                    sys.executable,
                    "-I",
                    str(REPO_ROOT / "tools" / "qa" / "drive_terminal.py"),
                    "--cmd",
                    "snapshot load does_not_exist",
                    "--compact",
                ],
                cwd=str(REPO_ROOT),
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=90,
                check=False,
            )
            self.assertEqual(fail_proc.returncode, 1)
            fail_summary = json.loads(fail_proc.stdout.strip())
            self.assertFalse(fail_summary["ok"])
            self.assertFalse(fail_summary["results"][0]["ok"])


if __name__ == "__main__":
    unittest.main()
