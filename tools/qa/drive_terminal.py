#!/usr/bin/env python3
"""Worktree-aware headless Debug Terminal driver & persistent ``TerminalClient``.

Runs the Godot editor console binary directly in ``--headless --no-header`` mode
with ``--json --stay-open --no-llm`` so git worktrees never stall exporting
``combat_bench.console.exe`` and always honor local ``override.cfg``.

CLI examples:
    python -I tools/qa/drive_terminal.py --cmd "new quick Tester 42" --cmd "status" --cmd "snapshot save s0"
    python -I tools/qa/drive_terminal.py --seed 42 --commands "new quick Tester 42; query clock; cul 1" --compact
    python -I tools/qa/drive_terminal.py --script commands.txt --log reports/runs/terminal.jsonl
    python -I tools/qa/drive_terminal.py --save-slot autosave --cmd "status" --ndjson

Python context-manager usage:
    from tools.qa.drive_terminal import TerminalClient
    with TerminalClient(seed=42) as tc:
        tc.send("new quick Tester 42")
        tc.snapshot_save("s0")
        tc.send("cul 2")
        tc.snapshot_load("s0")
        clk = tc.query("clock")
"""

from __future__ import annotations

import argparse
import collections
import importlib.util
import json
import os
import queue
import subprocess
import sys
import threading
import time
from pathlib import Path
from types import ModuleType
from typing import Any, Callable, Iterable, Sequence

REPO_ROOT = Path(__file__).resolve().parents[2]
TERMINAL_SCRIPT_RES = "res://src/debug_terminal/terminal_main.gd"
DEFAULT_STARTUP_TIMEOUT = 60.0
DEFAULT_COMMAND_TIMEOUT = 90.0
DEFAULT_CLOSE_TIMEOUT = 5.0
STDERR_TAIL_LIMIT = 80

_BALANCED_RUNNER_MOD: ModuleType | None = None
_RUN_LOG_MOD: ModuleType | None = None


class TerminalError(RuntimeError):
    """Base error raised by ``TerminalClient``."""


class TerminalStartupError(TerminalError):
    """Raised when the headless Debug Terminal fails during startup or handshake."""


class TerminalTimeoutError(TerminalError):
    """Raised when a startup handshake or command exceeds its timeout."""


class TerminalProtocolError(TerminalError):
    """Raised when the subprocess exits early or emits an unexpected protocol frame."""


def _load_module_from_path(name: str, path: Path) -> ModuleType:
    spec = importlib.util.spec_from_file_location(name, str(path))
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load module {name!r} from {path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


def _get_balanced_runner() -> ModuleType:
    global _BALANCED_RUNNER_MOD
    if _BALANCED_RUNNER_MOD is None:
        _BALANCED_RUNNER_MOD = _load_module_from_path(
            "_ttd_run_tests_balanced", REPO_ROOT / "tools" / "run-tests-balanced.py"
        )
    return _BALANCED_RUNNER_MOD


def _get_run_log_module() -> ModuleType:
    global _RUN_LOG_MOD
    if _RUN_LOG_MOD is None:
        _RUN_LOG_MOD = _load_module_from_path(
            "_ttd_run_log", REPO_ROOT / "tools" / "qa" / "run_log.py"
        )
    return _RUN_LOG_MOD


def resolve_godot_console(cli_override: str | None = None) -> str:
    """Resolve the Godot console executable via ``tools/run-tests-balanced.py``."""
    return str(_get_balanced_runner().resolve_godot_console(cli_override))


def build_godot_command(
    *,
    godot: str | None = None,
    project_root: str | Path | None = None,
    seed: int | None = None,
    overrides: Sequence[str] = (),
    extra_args: Sequence[str] = (),
) -> list[str]:
    """Build the headless editor-console command line for ``terminal_main.gd``."""
    godot_bin = resolve_godot_console(godot)
    root = Path(project_root).resolve() if project_root is not None else REPO_ROOT
    cmd: list[str] = [
        godot_bin,
        "--headless",
        "--no-header",
        "--path",
        str(root),
        "-s",
        TERMINAL_SCRIPT_RES,
        "--",
        "--json",
        "--stay-open",
        "--no-llm",
    ]
    if seed is not None:
        cmd.extend(["--seed", str(int(seed))])
    for ov in overrides:
        ov_s = str(ov).strip()
        if ov_s:
            cmd.extend(["--set", ov_s])
    for extra in extra_args:
        cmd.append(str(extra))
    return cmd


def _format_query_arg(arg: Any) -> str:
    if isinstance(arg, (dict, list)):
        return json.dumps(arg, ensure_ascii=False, separators=(",", ":"))
    if isinstance(arg, bool):
        return "true" if arg else "false"
    if arg is None:
        return "null"
    s = str(arg)
    if s == "" or any(ch.isspace() for ch in s) or s.startswith(("{", "[", '"', "'")):
        return json.dumps(s, ensure_ascii=False)
    return s


def split_inline_commands(raw: str) -> list[str]:
    """Split a semicolon-separated inline command string into trimmed commands."""
    out: list[str] = []
    for part in raw.split(";"):
        cmd = part.strip()
        if cmd and not cmd.startswith("#"):
            out.append(cmd)
    return out


def load_script_commands(path: str | Path) -> list[str]:
    """Load newline-delimited commands from a script file, skipping blanks and ``#`` comments."""
    script_path = Path(path)
    out: list[str] = []
    for line in script_path.read_text(encoding="utf-8").splitlines():
        cmd = line.strip()
        if cmd and not cmd.startswith("#"):
            out.append(cmd)
    return out


class TerminalClient:
    """Persistent context-manager client for the headless Debug Terminal ``--stay-open --json`` loop."""

    def __init__(
        self,
        *,
        godot: str | None = None,
        project_root: str | Path | None = None,
        seed: int | None = None,
        save_slot: str | int | None = None,
        overrides: Sequence[str] = (),
        extra_args: Sequence[str] = (),
        startup_timeout: float = DEFAULT_STARTUP_TIMEOUT,
        timeout: float = DEFAULT_COMMAND_TIMEOUT,
        close_timeout: float = DEFAULT_CLOSE_TIMEOUT,
        strict_save_load: bool = True,
        env: dict[str, str] | None = None,
        popen_factory: Callable[..., subprocess.Popen[str]] | None = None,
    ) -> None:
        self.project_root = (
            Path(project_root).resolve() if project_root is not None else REPO_ROOT
        )
        self.command = build_godot_command(
            godot=godot,
            project_root=self.project_root,
            seed=seed,
            overrides=overrides,
            extra_args=extra_args,
        )
        self.seed = seed
        self.save_slot = str(save_slot) if save_slot is not None else None
        self.startup_timeout = float(startup_timeout)
        self.timeout = float(timeout)
        self.close_timeout = float(close_timeout)
        self.strict_save_load = bool(strict_save_load)
        self._env = dict(env) if env is not None else None
        self._popen_factory = popen_factory

        self.proc: subprocess.Popen[str] | None = None
        self.ready: dict[str, Any] = {}
        self.save_load_result: dict[str, Any] | None = None
        self.noise_lines: list[str] = []
        self._stderr_lines: collections.deque[str] = collections.deque(
            maxlen=STDERR_TAIL_LIMIT
        )
        self._out_queue: queue.Queue[tuple[str, str | None]] = queue.Queue()
        self._stdout_thread: threading.Thread | None = None
        self._stderr_thread: threading.Thread | None = None
        self._next_id: int = 0
        self._started: bool = False
        self._closed: bool = False
        self._saw_bye: bool = False

    @property
    def stderr_tail(self) -> list[str]:
        """Return the most recent stderr lines emitted by Godot."""
        return list(self._stderr_lines)

    def _stderr_snippet(self) -> str:
        tail = self.stderr_tail
        if not tail:
            return ""
        return " | stderr: " + " ; ".join(tail[-6:])

    def _pump_stdout(self, stream: Any) -> None:
        try:
            for raw in stream:
                self._out_queue.put(("line", raw.rstrip("\r\n")))
        except Exception as exc:  # pragma: no cover - defensive pipe teardown
            self._out_queue.put(("err", str(exc)))
        finally:
            self._out_queue.put(("eof", None))

    def _pump_stderr(self, stream: Any) -> None:
        try:
            for raw in stream:
                line = raw.rstrip("\r\n")
                if line:
                    self._stderr_lines.append(line)
        except Exception:  # pragma: no cover - defensive pipe teardown
            pass

    def start(self) -> "TerminalClient":
        """Spawn the headless Debug Terminal subprocess and wait for the ``ready`` frame."""
        if self._started:
            return self
        self._closed = False
        self._saw_bye = False
        popen_fn = self._popen_factory if self._popen_factory is not None else subprocess.Popen
        spawn_env = self._env if self._env is not None else os.environ.copy()
        try:
            self.proc = popen_fn(
                self.command,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                encoding="utf-8",
                errors="replace",
                bufsize=1,
                cwd=str(self.project_root),
                env=spawn_env,
            )
        except OSError as exc:
            raise TerminalStartupError(
                f"Failed to launch Godot console ({self.command[0]}): {exc}"
            ) from exc

        if self.proc.stdin is None or self.proc.stdout is None or self.proc.stderr is None:
            self.close()
            raise TerminalStartupError("Subprocess pipes were not initialized.")

        self._stdout_thread = threading.Thread(
            target=self._pump_stdout,
            args=(self.proc.stdout,),
            name="drive_terminal_stdout",
            daemon=True,
        )
        self._stderr_thread = threading.Thread(
            target=self._pump_stderr,
            args=(self.proc.stderr,),
            name="drive_terminal_stderr",
            daemon=True,
        )
        self._stdout_thread.start()
        self._stderr_thread.start()
        self._started = True

        try:
            frame = self._read_frame(timeout=self.startup_timeout, context="startup handshake")
            ftype = str(frame.get("type", ""))
            if ftype == "error":
                raise TerminalStartupError(
                    str(frame.get("error", "Debug terminal startup error"))
                    + self._stderr_snippet()
                )
            if ftype != "ready":
                raise TerminalStartupError(
                    f"Expected 'ready' frame on startup, got {frame!r}{self._stderr_snippet()}"
                )
            self.ready = frame
            if self.save_slot is not None:
                load_res = self.send(f"load {self.save_slot}")
                self.save_load_result = load_res
                if self.strict_save_load and not bool(load_res.get("ok", False)):
                    raise TerminalStartupError(
                        f"Failed to load save slot {self.save_slot!r}: "
                        f"{load_res.get('error', 'load failed')}"
                    )
        except Exception:
            self.close()
            raise
        return self

    def _read_frame(self, *, timeout: float, context: str) -> dict[str, Any]:
        deadline = time.monotonic() + max(0.01, float(timeout))
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TerminalTimeoutError(
                    f"Timed out after {timeout:.2f}s waiting for {context}{self._stderr_snippet()}"
                )
            try:
                kind, payload = self._out_queue.get(timeout=remaining)
            except queue.Empty as exc:
                raise TerminalTimeoutError(
                    f"Timed out after {timeout:.2f}s waiting for {context}{self._stderr_snippet()}"
                ) from exc

            if kind == "eof":
                rc = self.proc.poll() if self.proc is not None else None
                raise TerminalProtocolError(
                    f"Debug terminal closed stdout unexpectedly during {context} (exit={rc})"
                    f"{self._stderr_snippet()}"
                )
            if kind == "err":
                raise TerminalProtocolError(
                    f"Error reading debug terminal stdout during {context}: {payload}"
                    f"{self._stderr_snippet()}"
                )
            line = (payload or "").strip()
            if not line:
                continue
            if not line.startswith("{"):
                self.noise_lines.append(line)
                continue
            try:
                decoded = json.loads(line)
            except json.JSONDecodeError:
                self.noise_lines.append(line)
                continue
            if not isinstance(decoded, dict):
                self.noise_lines.append(line)
                continue
            if decoded.get("type") == "bye":
                self._saw_bye = True
            return decoded

    def send(self, command: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Send one command line over the persistent NDJSON pipe and return its ``result`` object."""
        if not self._started or self._closed or self.proc is None or self.proc.stdin is None:
            raise TerminalProtocolError("TerminalClient is not running.")
        cmd_text = str(command).strip()
        if not cmd_text:
            raise ValueError("command must be a non-empty string")
        self._next_id += 1
        req_id = self._next_id
        wire = json.dumps({"id": req_id, "cmd": cmd_text}, ensure_ascii=False) + "\n"
        try:
            self.proc.stdin.write(wire)
            self.proc.stdin.flush()
        except OSError as exc:
            raise TerminalProtocolError(
                f"Failed writing command {cmd_text!r} to debug terminal: {exc}{self._stderr_snippet()}"
            ) from exc

        eff_timeout = self.timeout if timeout is None else float(timeout)
        while True:
            frame = self._read_frame(timeout=eff_timeout, context=f"command {cmd_text!r}")
            ftype = str(frame.get("type", ""))
            if ftype == "result":
                if "id" in frame and frame["id"] != req_id:
                    continue
                return frame
            if ftype == "bye":
                raise TerminalProtocolError(
                    f"Debug terminal emitted 'bye' before answering {cmd_text!r}"
                )

    def send_many(
        self,
        commands: Iterable[str],
        *,
        stop_on_error: bool = False,
        timeout: float | None = None,
    ) -> list[dict[str, Any]]:
        """Execute multiple commands sequentially against the live world."""
        results: list[dict[str, Any]] = []
        for cmd in commands:
            res = self.send(cmd, timeout=timeout)
            results.append(res)
            if stop_on_error and not bool(res.get("ok", False)):
                break
        return results

    def snapshot_save(self, name: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Save an in-memory world checkpoint under ``name``."""
        return self.send(f"snapshot save {name}", timeout=timeout)

    def snapshot_load(self, name: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Restore the in-memory world checkpoint ``name`` in-place."""
        return self.send(f"snapshot load {name}", timeout=timeout)

    def snapshot_list(self, *, timeout: float | None = None) -> dict[str, Any]:
        """List saved in-memory world checkpoints."""
        return self.send("snapshot list", timeout=timeout)

    def snapshot_drop(self, name: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Drop a named in-memory world checkpoint."""
        return self.send(f"snapshot drop {name}", timeout=timeout)

    def snapshot_clear(self, *, timeout: float | None = None) -> dict[str, Any]:
        """Drop all in-memory world checkpoints."""
        return self.send("snapshot clear", timeout=timeout)

    def query(
        self, method: str, *args: Any, timeout: float | None = None
    ) -> dict[str, Any]:
        """Invoke a read-only ``GameQuery.<method>`` via the ``query`` terminal command."""
        parts = ["query", str(method).strip()]
        for arg in args:
            parts.append(_format_query_arg(arg))
        return self.send(" ".join(parts), timeout=timeout)

    def close(self) -> None:
        """Gracefully shut down the terminal subprocess (`quit` -> `terminate` -> `kill`)."""
        if self._closed:
            return
        self._closed = True
        proc = self.proc
        if proc is not None:
            try:
                if proc.poll() is None and proc.stdin is not None and not proc.stdin.closed:
                    try:
                        self._next_id += 1
                        quit_wire = (
                            json.dumps({"id": self._next_id, "cmd": "quit"}, ensure_ascii=False)
                            + "\n"
                        )
                        proc.stdin.write(quit_wire)
                        proc.stdin.flush()
                    except OSError:
                        pass
                    try:
                        proc.stdin.close()
                    except OSError:
                        pass
                if proc.poll() is None:
                    try:
                        proc.wait(timeout=self.close_timeout)
                    except subprocess.TimeoutExpired:
                        proc.terminate()
                        try:
                            proc.wait(timeout=min(3.0, self.close_timeout))
                        except subprocess.TimeoutExpired:
                            proc.kill()
                            proc.wait(timeout=3.0)
            finally:
                for stream in (proc.stdin, proc.stdout, proc.stderr):
                    if stream is not None:
                        try:
                            stream.close()
                        except OSError:
                            pass
                if self._stdout_thread is not None and self._stdout_thread.is_alive():
                    self._stdout_thread.join(timeout=1.0)
                if self._stderr_thread is not None and self._stderr_thread.is_alive():
                    self._stderr_thread.join(timeout=1.0)

    def __enter__(self) -> "TerminalClient":
        return self.start()

    def __exit__(self, exc_type: Any, exc_val: Any, exc_tb: Any) -> bool:
        self.close()
        return False


def _collect_cli_commands(args: argparse.Namespace) -> list[str]:
    commands: list[str] = []
    if args.save_slot is not None:
        commands.append(f"load {args.save_slot}")
    if args.script:
        for sp in args.script:
            commands.extend(load_script_commands(sp))
    if args.commands:
        for block in args.commands:
            commands.extend(split_inline_commands(block))
    if args.cmd:
        for c in args.cmd:
            stripped = str(c).strip()
            if stripped:
                commands.append(stripped)
    return commands


def run_cli(
    argv: Sequence[str] | None = None,
    *,
    client_factory: Callable[..., TerminalClient] = TerminalClient,
    stdout: Any = None,
    stderr: Any = None,
) -> int:
    """CLI entry point returning exit code 0 when all commands succeed, non-zero otherwise."""
    out_stream = sys.stdout if stdout is None else stdout
    err_stream = sys.stderr if stderr is None else stderr

    parser = argparse.ArgumentParser(
        description="Drive the headless Godot Debug Terminal (--json --stay-open) from CLI."
    )
    parser.add_argument(
        "--cmd",
        action="append",
        default=[],
        help="Verbatim terminal command to run (repeatable).",
    )
    parser.add_argument(
        "--commands",
        action="append",
        default=[],
        help="Semicolon-separated inline terminal commands (repeatable).",
    )
    parser.add_argument(
        "--script",
        action="append",
        default=[],
        help="Path to a newline-delimited command script file (repeatable).",
    )
    parser.add_argument("--seed", type=int, default=None, help="World seed (--seed N).")
    parser.add_argument(
        "--save-slot",
        default=None,
        help="Save slot name/number to load before queued commands.",
    )
    parser.add_argument(
        "--set",
        dest="overrides",
        action="append",
        default=[],
        help="In-memory GameData override file.key=value (repeatable).",
    )
    parser.add_argument("--godot", default=None, help="Explicit Godot console binary path.")
    parser.add_argument(
        "--project-root",
        default=None,
        help="Godot project root directory (defaults to current repo/worktree root).",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=DEFAULT_COMMAND_TIMEOUT,
        help=f"Per-command timeout in seconds (default {DEFAULT_COMMAND_TIMEOUT:.0f}).",
    )
    parser.add_argument(
        "--startup-timeout",
        type=float,
        default=DEFAULT_STARTUP_TIMEOUT,
        help=f"Startup handshake timeout in seconds (default {DEFAULT_STARTUP_TIMEOUT:.0f}).",
    )
    parser.add_argument(
        "--stop-on-error",
        action="store_true",
        help="Stop executing remaining commands after the first ok=false result.",
    )
    parser.add_argument(
        "--compact",
        action="store_true",
        help="Emit compact single-line JSON output (no indentation).",
    )
    parser.add_argument(
        "--ndjson",
        action="store_true",
        help="Emit raw NDJSON stream (ready, each result, bye) instead of a summary object.",
    )
    parser.add_argument(
        "--log",
        default=None,
        help="Write a structured ttd.run_log.v1 JSONL run log to this path.",
    )

    args = parser.parse_args(list(argv) if argv is not None else None)
    try:
        commands = _collect_cli_commands(args)
    except OSError as exc:
        err_stream.write(f"drive_terminal error: {exc}\n")
        return 2

    t0 = time.monotonic()
    logger: Any = None
    if args.log:
        run_log = _get_run_log_module()
        logger = run_log.RunLogger(
            tool="drive_terminal",
            log_path=args.log,
            metadata={
                "seed": args.seed,
                "save_slot": args.save_slot,
                "overrides": list(args.overrides),
                "command_count": len(commands),
                "project_root": str(
                    Path(args.project_root).resolve() if args.project_root else REPO_ROOT
                ),
            },
        )
        logger.start()

    ready_frame: dict[str, Any] = {}
    results: list[dict[str, Any]] = []
    fatal_error: str = ""
    all_ok: bool = True

    try:
        with client_factory(
            godot=args.godot,
            project_root=args.project_root,
            seed=args.seed,
            overrides=args.overrides,
            startup_timeout=args.startup_timeout,
            timeout=args.timeout,
        ) as tc:
            ready_frame = dict(tc.ready)
            if args.ndjson:
                out_stream.write(json.dumps(ready_frame, ensure_ascii=False) + "\n")
                out_stream.flush()
            for cmd in commands:
                cmd_t0 = time.monotonic()
                res = tc.send(cmd, timeout=args.timeout)
                cmd_ms = max(0, int((time.monotonic() - cmd_t0) * 1000))
                results.append(res)
                cmd_ok = bool(res.get("ok", False))
                if not cmd_ok:
                    all_ok = False
                if args.ndjson:
                    out_stream.write(json.dumps(res, ensure_ascii=False) + "\n")
                    out_stream.flush()
                if logger is not None:
                    logger.step(
                        cmd,
                        status="ok" if cmd_ok else "fail",
                        duration_ms=cmd_ms,
                        details={
                            "command": cmd,
                            "id": res.get("id"),
                            "error": str(res.get("error", "")),
                        },
                    )
                    if not cmd_ok:
                        logger.error(
                            str(res.get("error", "")) or f"Command failed: {cmd}",
                            details={"command": cmd},
                        )
                if not cmd_ok and args.stop_on_error:
                    break
            if args.ndjson:
                out_stream.write(json.dumps({"type": "bye"}, ensure_ascii=False) + "\n")
                out_stream.flush()
    except TerminalError as exc:
        all_ok = False
        fatal_error = str(exc)
        if logger is not None:
            logger.error(fatal_error)
        if args.ndjson:
            out_stream.write(
                json.dumps(
                    {"type": "error", "ok": False, "error": fatal_error},
                    ensure_ascii=False,
                )
                + "\n"
            )
            out_stream.flush()

    elapsed_ms = max(0, int((time.monotonic() - t0) * 1000))
    exit_code = 0 if all_ok else 1

    if logger is not None:
        failed_count = sum(1 for r in results if not bool(r.get("ok", False)))
        logger.metric("commands_total", len(results))
        logger.metric("commands_failed", failed_count)
        logger.metric("elapsed_ms", elapsed_ms, unit="ms")
        logger.finish(status="pass" if all_ok else "fail", exit_code=exit_code)

    if not args.ndjson:
        summary: dict[str, Any] = {
            "ok": all_ok,
            "ready": ready_frame,
            "results": results,
            "elapsed_ms": elapsed_ms,
        }
        if fatal_error:
            summary["error"] = fatal_error
        if args.compact:
            out_stream.write(
                json.dumps(summary, ensure_ascii=False, separators=(",", ":")) + "\n"
            )
        else:
            out_stream.write(json.dumps(summary, ensure_ascii=False, indent=2) + "\n")
        out_stream.flush()

    return exit_code


if __name__ == "__main__":
    raise SystemExit(run_cli())
