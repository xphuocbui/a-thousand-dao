#!/usr/bin/env python3
"""Worktree-aware Python CLI & persistent NDJSON client for ``tools/qa/capture_screen.gd``.

Auto-resolves the Godot 4.7.1 console executable via ``tools/run-tests-balanced.py``,
anchors ``--path`` to the active checkout/worktree root, writes structured JSONL run logs
(``ttd.run_log.v1``), and exposes an importable ``CaptureClient`` context manager for
driving ``capture_screen.gd --stay-open``.

CLI usage:
    python -I tools/qa/capture.py --list-targets
    python -I tools/qa/capture.py --dry-run --targets map,character,sect --res 1280x720 --json
    python -I tools/qa/capture.py --targets map,character,sect --res 1280x720 --locale en \
        --out production/qa/evidence/my-shot --fail-on-audit --json
"""

from __future__ import annotations

import argparse
import importlib.util
import json
import os
import pathlib
import queue
import subprocess
import sys
import threading
import time
from typing import Any, Sequence

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
CAPTURE_SCRIPT_RES = "res://tools/qa/capture_screen.gd"
DEFAULT_RES = "1920x1080"
DEFAULT_LOCALE = "en"
DEFAULT_SEED = 7
DEFAULT_TIMEOUT_SECS = 300.0
DEFAULT_BOOT_TIMEOUT_SECS = 120.0
DEFAULT_CMD_TIMEOUT_SECS = 60.0

_RESOLUTION_SHORTHANDS: dict[str, str] = {
    "720": "1280x720",
    "720p": "1280x720",
    "1080": "1920x1080",
    "1080p": "1920x1080",
    "1440": "2560x1440",
    "1440p": "2560x1440",
}

_PROTOCOL_TYPES: frozenset[str] = frozenset({"ready", "result", "bye"})


def _load_module(mod_name: str, file_path: pathlib.Path) -> Any:
    """Dynamically load a sibling tool module without mutating sys.path."""
    existing = sys.modules.get(mod_name)
    if existing is not None:
        return existing
    spec = importlib.util.spec_from_file_location(mod_name, file_path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Cannot load module {mod_name!r} from {file_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


def _get_run_log_module(repo_root: pathlib.Path | None = None) -> Any:
    root = repo_root if repo_root is not None else REPO_ROOT
    return _load_module("ttd_qa_run_log", root / "tools" / "qa" / "run_log.py")


def resolve_godot_console(
    cli_override: str | None = None,
    *,
    repo_root: pathlib.Path | None = None,
) -> str:
    """Resolve the Godot console binary via ``tools/run-tests-balanced.py``."""
    root = repo_root if repo_root is not None else REPO_ROOT
    runner_path = root / "tools" / "run-tests-balanced.py"
    if runner_path.is_file():
        runner = _load_module("ttd_run_tests_balanced", runner_path)
        return str(runner.resolve_godot_console(cli_override))
    if cli_override:
        return cli_override
    env_val = os.environ.get("GODOT_CONSOLE", "").strip()
    if env_val:
        return env_val
    return "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" if os.name == "nt" else "godot"


def normalize_resolution(raw: str) -> str:
    """Expand shorthand resolution aliases (e.g. ``720`` -> ``1280x720``)."""
    cleaned = raw.strip().lower()
    if cleaned in _RESOLUTION_SHORTHANDS:
        return _RESOLUTION_SHORTHANDS[cleaned]
    return raw.strip()


def empty_audit_totals() -> dict[str, int]:
    """Return a zeroed layout audit totals dictionary."""
    return {
        "shots_audited": 0,
        "clipped_labels": 0,
        "offscreen_controls": 0,
        "untranslated_keys": 0,
        "overlapping_buttons": 0,
        "blank_frames": 0,
        "finding_count": 0,
    }


def _accumulate_audit(totals: dict[str, int], audit: dict[str, Any]) -> None:
    totals["shots_audited"] += 1
    for key in ("clipped_labels", "offscreen_controls", "untranslated_keys", "overlapping_buttons"):
        entry = audit.get(key)
        if isinstance(entry, dict):
            totals[key] += int(entry.get("count", 0))
        elif isinstance(entry, int):
            totals[key] += entry
    if bool(audit.get("blank_frame", False)):
        totals["blank_frames"] += 1
    totals["finding_count"] += int(audit.get("finding_count", 0))


def build_godot_command(
    godot: str,
    *,
    repo_root: pathlib.Path | None = None,
    targets: str | None = None,
    scene: str | None = None,
    res: str = DEFAULT_RES,
    locale: str = DEFAULT_LOCALE,
    out: str | pathlib.Path | None = None,
    seed: int = DEFAULT_SEED,
    wait_frames: int | None = None,
    lens: str | None = None,
    observer: bool = False,
    ratings_on: bool = False,
    fresh_world: bool = False,
    reduced_motion: bool = False,
    animate: bool = False,
    fight_at_ms: float | None = None,
    extra_args: str | None = None,
    log_path: str | pathlib.Path | None = None,
    audit_layout: bool = True,
    fail_on_audit: bool = False,
    stay_open: bool = False,
    dry_run: bool = False,
    list_targets: bool = False,
    headless: bool = False,
) -> list[str]:
    """Construct the exact Godot 4.7.1 command line for ``tools/qa/capture_screen.gd``."""
    root = (repo_root if repo_root is not None else REPO_ROOT).resolve()
    norm_res = normalize_resolution(res)
    use_headless = bool(headless or dry_run or list_targets)

    cmd: list[str] = [godot]
    if use_headless:
        cmd.append("--headless")
    else:
        cmd.extend(["--windowed", "--resolution", norm_res])
    cmd.extend(["--path", str(root), "-s", CAPTURE_SCRIPT_RES, "--"])

    if list_targets:
        cmd.append("--list-targets")
        return cmd

    if scene:
        cmd.append(f"--scene={scene}")
    if targets:
        cmd.append(f"--targets={targets}")
    if out is not None and str(out).strip():
        cmd.append(f"--out={pathlib.Path(out).as_posix()}")
    if norm_res:
        cmd.append(f"--res={norm_res}")
    if locale:
        cmd.append(f"--locale={locale}")
    cmd.append(f"--seed={int(seed)}")
    if wait_frames is not None:
        cmd.append(f"--wait-frames={int(wait_frames)}")
    if lens:
        cmd.append(f"--lens={lens}")
    if observer:
        cmd.append("--observer")
    if ratings_on:
        cmd.append("--ratings-on")
    if fresh_world:
        cmd.append("--fresh-world")
    if reduced_motion:
        cmd.append("--reduced-motion")
    if animate:
        cmd.append("--animate")
    if fight_at_ms is not None:
        cmd.append(f"--fight-at-ms={fight_at_ms}")
    if extra_args:
        cmd.append(f"--extra-args={extra_args}")
    if log_path is not None and str(log_path).strip():
        cmd.append(f"--log={pathlib.Path(log_path).as_posix()}")
    if audit_layout:
        cmd.append("--audit-layout")
    else:
        cmd.append("--no-audit")
    if fail_on_audit:
        cmd.append("--fail-on-audit")
    if stay_open:
        cmd.append("--stay-open")
    if dry_run:
        cmd.append("--dry-run")
    return cmd


def summarize_capture_log(
    log_path: str | pathlib.Path,
    *,
    exit_code: int,
    repo_root: pathlib.Path | None = None,
) -> dict[str, Any]:
    """Parse a ``capture_screen.gd`` JSONL run log into a compact summary dict."""
    rl = _get_run_log_module(repo_root)
    lp = pathlib.Path(log_path)
    summary = rl.summarize_log(lp)
    records = rl.read_log_file(lp) if lp.is_file() else []

    shots: list[dict[str, Any]] = []
    audit_totals = empty_audit_totals()
    audit_summary_path = ""
    run_end_totals: dict[str, Any] | None = None

    for rec in records:
        rtype = rec.get("type")
        details = rec.get("details") if isinstance(rec.get("details"), dict) else {}
        if rtype == "shot":
            shot_entry: dict[str, Any] = {
                "target": str(details.get("target", "")),
                "path": str(details.get("path", "")),
                "status": str(rec.get("status", "")),
                "width": int(details.get("width", 0)),
                "height": int(details.get("height", 0)),
            }
            if "fps" in details:
                shot_entry["fps"] = details["fps"]
            if "frame_time_ms" in details:
                shot_entry["frame_time_ms"] = details["frame_time_ms"]
            if "reason" in details:
                shot_entry["reason"] = details["reason"]
            if isinstance(details.get("audit"), dict):
                shot_entry["audit"] = details["audit"]
                _accumulate_audit(audit_totals, details["audit"])
            shots.append(shot_entry)
        elif rtype == "run_end":
            if isinstance(details.get("audit_summary"), str):
                audit_summary_path = details["audit_summary"]
            if isinstance(details.get("audit_totals"), dict):
                run_end_totals = details["audit_totals"]

    if run_end_totals is not None:
        for k in audit_totals:
            if k in run_end_totals:
                audit_totals[k] = int(run_end_totals[k])

    log_valid = bool(summary.get("valid", False))
    return {
        "ok": exit_code == 0 and log_valid,
        "exit_code": int(exit_code),
        "status": str(summary.get("status", "unknown")),
        "run_id": str(summary.get("run_id", "")),
        "duration_ms": int(summary.get("duration_ms", 0)),
        "shots": shots,
        "artifacts": list(summary.get("artifacts", [])),
        "audit_totals": audit_totals,
        "audit_summary": audit_summary_path,
        "log": lp.as_posix(),
        "log_valid": log_valid,
        "warnings": list(summary.get("warnings", [])),
        "errors": list(summary.get("errors", [])),
    }


def _parse_list_targets_output(stdout_text: str) -> dict[str, Any]:
    targets: dict[str, str] = {}
    aliases: dict[str, str] = {}
    lenses: list[str] = []
    section = ""
    for raw_line in stdout_text.splitlines():
        line = raw_line.rstrip()
        if line.startswith("Supported capture targets"):
            section = "targets"
            continue
        if line.startswith("Aliases:"):
            section = "aliases"
            continue
        if line.startswith("Map lenses"):
            section = "lenses"
            continue
        if not line.strip():
            continue
        if section == "targets" and line.startswith("  "):
            parts = line.strip().split(None, 1)
            if len(parts) == 2:
                targets[parts[0]] = parts[1].strip()
        elif section == "aliases" and "->" in line:
            lhs, rhs = line.strip().split("->", 1)
            aliases[lhs.strip()] = rhs.strip()
        elif section == "lenses" and line.startswith("  "):
            lenses.extend([tok.strip() for tok in line.strip().split(",") if tok.strip()])
    return {"targets": targets, "aliases": aliases, "lenses": lenses}


class CaptureClient:
    """Context manager driving ``tools/qa/capture_screen.gd --stay-open`` over NDJSON stdio.

    Works in windowed Vulkan mode (for screenshots + layout audit), headless live mode
    (for state/layout auditing without popping GUI windows), and headless ``--dry-run``
    mode (for fast protocol testing).
    """

    def __init__(
        self,
        *,
        godot: str | None = None,
        repo_root: pathlib.Path | None = None,
        res: str = DEFAULT_RES,
        locale: str = DEFAULT_LOCALE,
        seed: int = DEFAULT_SEED,
        wait_frames: int | None = None,
        lens: str | None = None,
        observer: bool = False,
        ratings_on: bool = False,
        fresh_world: bool = False,
        reduced_motion: bool = False,
        animate: bool = False,
        headless: bool = False,
        dry_run: bool = False,
        audit_layout: bool = True,
        out: str | pathlib.Path | None = None,
        log_path: str | pathlib.Path | None = None,
        extra_args: str | None = None,
        boot_timeout: float = DEFAULT_BOOT_TIMEOUT_SECS,
        command_timeout: float = DEFAULT_CMD_TIMEOUT_SECS,
    ) -> None:
        self.repo_root = (repo_root if repo_root is not None else REPO_ROOT).resolve()
        self.godot = resolve_godot_console(godot, repo_root=self.repo_root)
        self.res = res
        self.locale = locale
        self.seed = seed
        self.wait_frames = wait_frames
        self.lens = lens
        self.observer = observer
        self.ratings_on = ratings_on
        self.fresh_world = fresh_world
        self.reduced_motion = reduced_motion
        self.animate = animate
        self.headless = bool(headless or dry_run)
        self.dry_run = dry_run
        self.audit_layout_enabled = audit_layout
        self.out = out
        self.log_path = log_path
        self.extra_args = extra_args
        self.boot_timeout = float(boot_timeout)
        self.command_timeout = float(command_timeout)

        self._proc: subprocess.Popen[str] | None = None
        self._stdout_q: queue.Queue[str | None] = queue.Queue()
        self._stdout_thread: threading.Thread | None = None
        self._stderr_thread: threading.Thread | None = None
        self._next_id: int = 1
        self._quit_sent: bool = False

        self.ready_info: dict[str, Any] = {}
        self.non_json_lines: list[str] = []
        self.stderr_lines: list[str] = []
        self.command: list[str] = []

    @property
    def returncode(self) -> int | None:
        """Return the subprocess exit code if exited, else None."""
        return None if self._proc is None else self._proc.poll()

    def _pump_stdout(self, pipe: Any) -> None:
        try:
            for line in pipe:
                self._stdout_q.put(line.rstrip("\r\n"))
        finally:
            self._stdout_q.put(None)

    def _pump_stderr(self, pipe: Any) -> None:
        for line in pipe:
            self.stderr_lines.append(line.rstrip("\r\n"))

    def start(self) -> dict[str, Any]:
        """Launch Godot in ``--stay-open`` mode and wait for the ``ready`` handshake."""
        if self._proc is not None:
            return self.ready_info
        self.command = build_godot_command(
            self.godot,
            repo_root=self.repo_root,
            res=self.res,
            locale=self.locale,
            out=self.out,
            seed=self.seed,
            wait_frames=self.wait_frames,
            lens=self.lens,
            observer=self.observer,
            ratings_on=self.ratings_on,
            fresh_world=self.fresh_world,
            reduced_motion=self.reduced_motion,
            animate=self.animate,
            extra_args=self.extra_args,
            log_path=self.log_path,
            audit_layout=self.audit_layout_enabled,
            stay_open=True,
            dry_run=self.dry_run,
            headless=self.headless,
        )
        self._proc = subprocess.Popen(
            self.command,
            cwd=str(self.repo_root),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        self._stdout_thread = threading.Thread(
            target=self._pump_stdout, args=(self._proc.stdout,), daemon=True
        )
        self._stderr_thread = threading.Thread(
            target=self._pump_stderr, args=(self._proc.stderr,), daemon=True
        )
        self._stdout_thread.start()
        self._stderr_thread.start()

        try:
            msg = self._read_protocol_message(
                timeout=self.boot_timeout,
                predicate=lambda m: m.get("type") == "ready",
            )
            self.ready_info = msg
            return msg
        except Exception:
            self.close()
            raise

    def _read_protocol_message(
        self,
        *,
        timeout: float,
        predicate: Any,
    ) -> dict[str, Any]:
        deadline = time.monotonic() + max(0.1, float(timeout))
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                stderr_tail = "\n".join(self.stderr_lines[-10:])
                raise TimeoutError(
                    f"Timed out after {timeout:.1f}s waiting for capture_screen NDJSON response. "
                    f"stderr_tail={stderr_tail!r}"
                )
            try:
                line = self._stdout_q.get(timeout=min(remaining, 0.25))
            except queue.Empty:
                if self._proc is not None and self._proc.poll() is not None and self._stdout_q.empty():
                    stderr_tail = "\n".join(self.stderr_lines[-10:])
                    raise RuntimeError(
                        f"capture_screen process exited early (code={self._proc.returncode}). "
                        f"stderr_tail={stderr_tail!r}"
                    )
                continue
            if line is None:
                rc = self._proc.poll() if self._proc is not None else None
                stderr_tail = "\n".join(self.stderr_lines[-10:])
                raise RuntimeError(
                    f"capture_screen stdout closed before expected NDJSON response (code={rc}). "
                    f"stderr_tail={stderr_tail!r}"
                )
            stripped = line.strip()
            if not stripped:
                continue
            if stripped.startswith("{"):
                try:
                    decoded = json.loads(stripped)
                except json.JSONDecodeError:
                    self.non_json_lines.append(line)
                    continue
                if isinstance(decoded, dict) and decoded.get("type") in _PROTOCOL_TYPES:
                    if predicate(decoded):
                        return decoded
                    # Store unexpected protocol messages if they didn't match.
                    self.non_json_lines.append(line)
                    continue
            self.non_json_lines.append(line)

    def send(
        self,
        cmd: str,
        *,
        timeout: float | None = None,
        **params: Any,
    ) -> dict[str, Any]:
        """Send one NDJSON command and return its matching response dictionary."""
        if self._proc is None or self._proc.stdin is None:
            raise RuntimeError("CaptureClient is not started")
        if self._proc.poll() is not None:
            raise RuntimeError(f"CaptureClient process already exited (code={self._proc.returncode})")

        req_id = self._next_id
        self._next_id += 1
        payload: dict[str, Any] = {"id": req_id, "cmd": cmd}
        for k, v in params.items():
            if v is not None:
                payload[k] = v

        line = json.dumps(payload, ensure_ascii=False)
        self._proc.stdin.write(line + "\n")
        self._proc.stdin.flush()

        eff_timeout = self.command_timeout if timeout is None else float(timeout)
        if cmd in ("quit", "exit"):
            self._quit_sent = True
            return self._read_protocol_message(
                timeout=eff_timeout,
                predicate=lambda m: m.get("type") == "bye",
            )
        return self._read_protocol_message(
            timeout=eff_timeout,
            predicate=lambda m: m.get("type") == "result" and m.get("id") == req_id,
        )

    def open_target(
        self,
        target: str,
        *,
        wait_frames: int | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        """Navigate to a built-in capture target (e.g. ``character:combat``)."""
        return self.send("open_target", target=target, wait_frames=wait_frames, timeout=timeout)

    def set_locale(self, locale: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Switch the active UI locale (e.g. ``en``, ``vi``, ``en_PSEUDO``)."""
        return self.send("set_locale", locale=locale, timeout=timeout)

    def set_lens(self, lens: str, *, timeout: float | None = None) -> dict[str, Any]:
        """Switch the active map province lens (e.g. ``economy_trade``)."""
        return self.send("set_lens", lens=lens, timeout=timeout)

    def advance_seasons(self, count: int = 1, *, timeout: float | None = None) -> dict[str, Any]:
        """Advance the live simulation by ``count`` seasons."""
        return self.send("advance_seasons", count=int(count), timeout=timeout)

    def audit_layout(self, *, timeout: float | None = None) -> dict[str, Any]:
        """Run the deterministic layout/clipping/l10n audit on the current screen."""
        return self.send("audit_layout", timeout=timeout)

    def screenshot(
        self,
        path: str | pathlib.Path | None = None,
        *,
        wait_frames: int | None = None,
        audit: bool | None = None,
        timeout: float | None = None,
    ) -> dict[str, Any]:
        """Capture the current viewport to a PNG (plus layout audit when enabled)."""
        path_str = pathlib.Path(path).as_posix() if path is not None else None
        return self.send("screenshot", path=path_str, wait_frames=wait_frames, audit=audit, timeout=timeout)

    def list_targets(self, *, timeout: float | None = None) -> dict[str, Any]:
        """Query the supported target catalog, aliases, and map lenses."""
        return self.send("list_targets", timeout=timeout)

    def quit(self, *, timeout: float = 15.0) -> dict[str, Any]:
        """Send the ``quit`` command and wait for ``{"type": "bye"}``."""
        return self.send("quit", timeout=timeout)

    def close(self) -> None:
        """Gracefully stop the Godot subprocess and drain reader threads."""
        proc = self._proc
        if proc is None:
            return
        try:
            if proc.poll() is None and not self._quit_sent and proc.stdin is not None:
                try:
                    self.quit(timeout=10.0)
                except Exception:
                    pass
            if proc.stdin is not None:
                try:
                    proc.stdin.close()
                except OSError:
                    pass
            if proc.poll() is None:
                try:
                    proc.wait(timeout=10.0)
                except subprocess.TimeoutExpired:
                    proc.terminate()
                    try:
                        proc.wait(timeout=5.0)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        proc.wait(timeout=5.0)
        finally:
            if self._stdout_thread is not None:
                self._stdout_thread.join(timeout=2.0)
            if self._stderr_thread is not None:
                self._stderr_thread.join(timeout=2.0)
            for stream in (proc.stdin, proc.stdout, proc.stderr):
                if stream is not None:
                    try:
                        stream.close()
                    except OSError:
                        pass
            self._proc = None

    def __enter__(self) -> "CaptureClient":
        self.start()
        return self

    def __exit__(self, exc_type: Any, exc_val: Any, exc_tb: Any) -> bool:
        self.close()
        return False


def build_arg_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser for ``tools/qa/capture.py``."""
    p = argparse.ArgumentParser(
        prog="capture.py",
        description="Worktree-aware Python wrapper for tools/qa/capture_screen.gd.",
    )
    p.add_argument("--targets", default=None, help="Comma-separated target keys (e.g. map,character,sect)")
    p.add_argument("--scene", default=None, help="Custom PackedScene res:// path")
    p.add_argument("--res", default=DEFAULT_RES, help=f"Viewport resolution WxH or shorthand (default: {DEFAULT_RES})")
    p.add_argument("--locale", default=DEFAULT_LOCALE, help=f"Active locale: en, vi, en_PSEUDO (default: {DEFAULT_LOCALE})")
    p.add_argument("--out", default=None, help="Output directory for PNG screenshots and audit-summary.json")
    p.add_argument("--seed", type=int, default=DEFAULT_SEED, help=f"Deterministic world seed (default: {DEFAULT_SEED})")
    p.add_argument("--wait-frames", type=int, default=None, help="Settling frames before each shot")
    p.add_argument("--lens", default=None, help="Map lens applied to 'map' target")
    p.add_argument("--observer", action="store_true", help="Boot in Observer Mode")
    p.add_argument("--ratings-on", action="store_true", help="Keep Power Rankings fights enabled")
    p.add_argument("--fresh-world", action="store_true", help="Bypass cached test world")
    p.add_argument("--reduced-motion", action="store_true", help="Enable reduced_motion accessibility mode")
    p.add_argument("--animate", action="store_true", help="Keep UI entrance/exit fade animations active")
    p.add_argument("--fight-at-ms", type=float, default=None, help="Seek timestamp in ms for 'combat' target")
    p.add_argument("--extra-args", default=None, help="Extra flags forwarded into MapScreen._args")
    p.add_argument("--no-audit", action="store_true", help="Disable deterministic layout/l10n audit")
    p.add_argument("--fail-on-audit", action="store_true", help="Exit 1 if any layout/l10n/blank-frame audit finding occurs")
    p.add_argument("--dry-run", action="store_true", help="Validate args and emit planned JSONL without rendering (auto --headless)")
    p.add_argument("--list-targets", action="store_true", help="Print all supported targets and exit 0 (auto --headless)")
    p.add_argument("--headless", action="store_true", help="Pass --headless to Godot (auto-enabled for --dry-run / --list-targets)")
    p.add_argument("--log", default=None, help="Path for ttd.run_log.v1 JSONL log (default: reports/runs/capture-<ts>.jsonl)")
    p.add_argument("--godot", default=None, help="Override path to Godot console executable")
    p.add_argument("--timeout", type=float, default=DEFAULT_TIMEOUT_SECS, help="Subprocess timeout in seconds")
    p.add_argument("--json", action="store_true", help="Emit compact JSON summary to stdout")
    return p


def _format_human_summary(summary: dict[str, Any]) -> str:
    status = "PASS" if summary.get("ok") else "FAIL"
    shots = summary.get("shots", [])
    totals = summary.get("audit_totals", {})
    lines = [
        f"[{status}] capture exit={summary.get('exit_code')} shots={len(shots)} "
        f"audit_findings={totals.get('finding_count', 0)} duration={summary.get('duration_ms', 0)}ms",
        f"  log: {summary.get('log', '')}",
    ]
    if summary.get("audit_summary"):
        lines.append(f"  audit_summary: {summary['audit_summary']}")
    for s in shots:
        audit = s.get("audit")
        f_part = f" findings={audit.get('finding_count', 0)}" if isinstance(audit, dict) else ""
        lines.append(f"  - [{s.get('status')}] {s.get('target')} -> {s.get('path')}{f_part}")
    for err in summary.get("errors", []):
        lines.append(f"  ! {err}")
    return "\n".join(lines)


def main(argv: Sequence[str] | None = None) -> int:
    """CLI entrypoint for ``tools/qa/capture.py``."""
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    godot = resolve_godot_console(args.godot, repo_root=REPO_ROOT)

    if args.list_targets:
        cmd = build_godot_command(godot, repo_root=REPO_ROOT, list_targets=True, headless=True)
        proc = subprocess.run(
            cmd,
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=args.timeout,
        )
        if args.json:
            parsed = _parse_list_targets_output(proc.stdout)
            print(
                json.dumps(
                    {
                        "ok": proc.returncode == 0,
                        "exit_code": proc.returncode,
                        **parsed,
                    },
                    ensure_ascii=False,
                )
            )
        else:
            if proc.stdout:
                sys.stdout.write(proc.stdout)
            if proc.returncode != 0 and proc.stderr:
                sys.stderr.write(proc.stderr)
        return int(proc.returncode)

    rl = _get_run_log_module(REPO_ROOT)
    log_path = (
        pathlib.Path(args.log)
        if args.log
        else rl.default_log_path("capture", base_dir=REPO_ROOT / "reports" / "runs")
    )
    if not log_path.is_absolute():
        log_path_for_read = REPO_ROOT / log_path
        log_path_arg = log_path
    else:
        log_path_for_read = log_path
        log_path_arg = log_path

    cmd = build_godot_command(
        godot,
        repo_root=REPO_ROOT,
        targets=args.targets,
        scene=args.scene,
        res=args.res,
        locale=args.locale,
        out=args.out,
        seed=args.seed,
        wait_frames=args.wait_frames,
        lens=args.lens,
        observer=args.observer,
        ratings_on=args.ratings_on,
        fresh_world=args.fresh_world,
        reduced_motion=args.reduced_motion,
        animate=args.animate,
        fight_at_ms=args.fight_at_ms,
        extra_args=args.extra_args,
        log_path=log_path_arg,
        audit_layout=not args.no_audit,
        fail_on_audit=args.fail_on_audit,
        dry_run=args.dry_run,
        headless=args.headless,
    )

    proc = subprocess.run(
        cmd,
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=args.timeout,
    )

    summary = summarize_capture_log(log_path_for_read, exit_code=proc.returncode, repo_root=REPO_ROOT)
    if proc.returncode != 0 and not summary["errors"] and proc.stderr.strip():
        summary["errors"] = [ln for ln in proc.stderr.strip().splitlines()[-5:]]

    if args.json:
        print(json.dumps(summary, ensure_ascii=False))
    else:
        print(_format_human_summary(summary))
        if proc.returncode != 0 and proc.stderr.strip():
            sys.stderr.write(proc.stderr)

    return int(proc.returncode)


if __name__ == "__main__":
    raise SystemExit(main())
