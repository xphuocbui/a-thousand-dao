#!/usr/bin/env python3
"""Structured JSONL run log writer, reader, validator, and summarizer (`ttd.run_log.v1`).

Zero-dependency stdlib tool shared with ``tools/qa/run_log.gd`` so Python QA tools and
Godot capture/headless scripts emit one consistent machine-readable JSONL format.

CLI usage:
    python -I tools/qa/run_log.py wrap --tool check -- python -I tools/check.py --quick
    python -I tools/qa/run_log.py summarize reports/runs/check-20261220-003500.jsonl [--json]
    python -I tools/qa/run_log.py validate reports/runs/check-20261220-003500.jsonl [--allow-partial] [--json]
"""

from __future__ import annotations

import argparse
import collections
import datetime
import json
import os
import pathlib
import re
import secrets
import subprocess
import sys
import threading
import time
from typing import Any, Iterable

SCHEMA_VERSION = "ttd.run_log.v1"
DEFAULT_LOG_DIR = pathlib.Path("reports/runs")

VALID_RECORD_TYPES: frozenset[str] = frozenset(
    {"run_start", "step", "shot", "metric", "warning", "error", "run_end"}
)
VALID_STATUSES: frozenset[str] = frozenset(
    {"running", "ok", "pass", "fail", "warn", "skip", "error", "dry_run"}
)
_ARTIFACT_OK_STATUSES: frozenset[str] = frozenset({"ok", "pass"})

_ISO_UTC_RE = re.compile(
    r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|\+00:00)$"
)
_SAFE_SLUG_RE = re.compile(r"[^A-Za-z0-9._-]+")


def utc_now_iso() -> str:
    """Return the current UTC timestamp in ISO-8601 format with millisecond precision."""
    now = datetime.datetime.now(datetime.timezone.utc)
    return now.strftime("%Y-%m-%dT%H:%M:%S.") + f"{now.microsecond // 1000:03d}Z"


def compact_utc_stamp() -> str:
    """Return a filename-safe UTC timestamp (`YYYYMMDD-HHMMSS`)."""
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d-%H%M%S")


def sanitize_slug(raw: str, fallback: str = "run") -> str:
    """Sanitize a tool name or identifier for safe use in filenames and run IDs."""
    cleaned = _SAFE_SLUG_RE.sub("-", raw.strip()).strip("-._")
    return cleaned or fallback


def make_run_id(tool: str) -> str:
    """Generate a unique run identifier combining tool name, UTC timestamp, and random hex."""
    slug = sanitize_slug(tool, "qa")
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    return f"{slug}-{stamp}-{secrets.token_hex(3)}"


def default_log_path(tool: str, base_dir: pathlib.Path | None = None) -> pathlib.Path:
    """Build the default JSONL output path under `reports/runs/<tool>-<ts>.jsonl`."""
    root = base_dir if base_dir is not None else DEFAULT_LOG_DIR
    slug = sanitize_slug(tool, "qa")
    return root / f"{slug}-{compact_utc_stamp()}.jsonl"


def make_record(
    record_type: str,
    *,
    tool: str,
    run_id: str,
    status: str,
    elapsed_ms: int,
    details: dict[str, Any] | None = None,
    ts: str | None = None,
) -> dict[str, Any]:
    """Construct a schema-compliant `ttd.run_log.v1` record dictionary."""
    if record_type not in VALID_RECORD_TYPES:
        raise ValueError(f"Unsupported record type: {record_type!r}")
    if status not in VALID_STATUSES:
        raise ValueError(f"Unsupported status: {status!r}")
    if isinstance(elapsed_ms, bool) or not isinstance(elapsed_ms, int) or elapsed_ms < 0:
        raise ValueError(f"elapsed_ms must be a non-negative int, got {elapsed_ms!r}")
    if not isinstance(tool, str) or not tool.strip():
        raise ValueError("tool must be a non-empty string")
    if not isinstance(run_id, str) or not run_id.strip():
        raise ValueError("run_id must be a non-empty string")
    payload = dict(details) if details is not None else {}
    return {
        "schema": SCHEMA_VERSION,
        "type": record_type,
        "ts": ts if ts is not None else utc_now_iso(),
        "elapsed_ms": elapsed_ms,
        "tool": tool,
        "run_id": run_id,
        "status": status,
        "details": payload,
    }


def validate_record(rec: Any, line_no: int = 1) -> list[str]:
    """Validate a single decoded JSONL record against `ttd.run_log.v1`."""
    errors: list[str] = []
    prefix = f"line {line_no}"
    if not isinstance(rec, dict):
        return [f"{prefix}: record must be a JSON object, got {type(rec).__name__}"]

    if rec.get("schema") != SCHEMA_VERSION:
        errors.append(
            f"{prefix}: expected schema {SCHEMA_VERSION!r}, got {rec.get('schema')!r}"
        )

    rec_type = rec.get("type")
    if not isinstance(rec_type, str) or rec_type not in VALID_RECORD_TYPES:
        errors.append(f"{prefix}: invalid type {rec_type!r}")

    ts = rec.get("ts")
    if not isinstance(ts, str) or not _ISO_UTC_RE.match(ts):
        errors.append(f"{prefix}: invalid ISO-8601 UTC timestamp {ts!r}")

    elapsed = rec.get("elapsed_ms")
    if isinstance(elapsed, bool) or not isinstance(elapsed, int) or elapsed < 0:
        errors.append(f"{prefix}: elapsed_ms must be a non-negative int, got {elapsed!r}")

    tool = rec.get("tool")
    if not isinstance(tool, str) or not tool.strip():
        errors.append(f"{prefix}: tool must be a non-empty string")

    run_id = rec.get("run_id")
    if not isinstance(run_id, str) or not run_id.strip():
        errors.append(f"{prefix}: run_id must be a non-empty string")

    status = rec.get("status")
    if not isinstance(status, str) or status not in VALID_STATUSES:
        errors.append(f"{prefix}: invalid status {status!r}")

    details = rec.get("details")
    if not isinstance(details, dict):
        errors.append(f"{prefix}: details must be a JSON object")
        return errors

    if rec_type == "step":
        step_name = details.get("name")
        step_target = details.get("target")
        has_name = isinstance(step_name, str) and bool(step_name.strip())
        has_target = isinstance(step_target, str) and bool(step_target.strip())
        if not (has_name or has_target):
            errors.append(
                f"{prefix}: step record requires non-empty details.name or details.target"
            )
    elif rec_type == "shot":
        target = details.get("target")
        if not isinstance(target, str) or not target.strip():
            errors.append(f"{prefix}: shot record requires non-empty details.target")
    elif rec_type == "metric":
        name = details.get("name")
        if not isinstance(name, str) or not name.strip():
            errors.append(f"{prefix}: metric record requires non-empty details.name")
        if "value" not in details:
            errors.append(f"{prefix}: metric record requires details.value")
    elif rec_type in ("warning", "error"):
        msg = details.get("message")
        if not isinstance(msg, str) or not msg.strip():
            errors.append(f"{prefix}: {rec_type} record requires non-empty details.message")

    return errors


def validate_log_file(
    path: str | pathlib.Path, *, allow_partial: bool = False
) -> dict[str, Any]:
    """Validate every line and the run lifecycle of a JSONL run log file."""
    log_path = pathlib.Path(path)
    errors: list[str] = []
    record_count = 0
    seen_start = False
    seen_end = False
    run_ids: set[str] = set()
    first_type: str | None = None
    last_type: str | None = None
    prev_elapsed: int | None = None

    if not log_path.is_file():
        return {
            "ok": False,
            "path": str(log_path),
            "record_count": 0,
            "errors": [f"file not found: {log_path}"],
        }

    try:
        raw_lines = log_path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeDecodeError) as exc:
        return {
            "ok": False,
            "path": str(log_path),
            "record_count": 0,
            "errors": [f"failed to read file: {exc}"],
        }

    if not raw_lines:
        return {
            "ok": False,
            "path": str(log_path),
            "record_count": 0,
            "errors": ["log file is empty"],
        }

    for idx, line in enumerate(raw_lines, start=1):
        if not line.strip():
            errors.append(f"line {idx}: blank line is not allowed in JSONL run logs")
            continue
        try:
            decoded = json.loads(line)
        except json.JSONDecodeError as exc:
            errors.append(f"line {idx}: malformed JSON ({exc.msg})")
            continue
        record_count += 1
        rec_errors = validate_record(decoded, line_no=idx)
        errors.extend(rec_errors)
        if isinstance(decoded, dict):
            rtype = decoded.get("type")
            if isinstance(rtype, str):
                if first_type is None:
                    first_type = rtype
                last_type = rtype
                if rtype == "run_start":
                    if seen_start:
                        errors.append(f"line {idx}: duplicate 'run_start' record")
                    seen_start = True
                elif rtype == "run_end":
                    if seen_end:
                        errors.append(f"line {idx}: duplicate 'run_end' record")
                    seen_end = True
            rid = decoded.get("run_id")
            if isinstance(rid, str) and rid.strip():
                run_ids.add(rid)
            elapsed = decoded.get("elapsed_ms")
            if isinstance(elapsed, int) and not isinstance(elapsed, bool) and elapsed >= 0:
                if prev_elapsed is not None and elapsed < prev_elapsed:
                    errors.append(
                        f"line {idx}: elapsed_ms must be monotonically non-decreasing ({elapsed} < {prev_elapsed})"
                    )
                prev_elapsed = elapsed

    if record_count == 0:
        errors.append("no JSON records found")
    else:
        if not seen_start:
            errors.append("missing required 'run_start' record")
        elif first_type != "run_start":
            errors.append(f"first record should be 'run_start', got {first_type!r}")
        if not allow_partial:
            if not seen_end:
                errors.append("missing required 'run_end' record")
            elif last_type != "run_end":
                errors.append(f"last record should be 'run_end', got {last_type!r}")
        if len(run_ids) > 1:
            errors.append(f"multiple run_id values in one log file: {sorted(run_ids)}")

    return {
        "ok": len(errors) == 0,
        "path": str(log_path),
        "record_count": record_count,
        "errors": errors,
    }


def read_log_file(path: str | pathlib.Path) -> list[dict[str, Any]]:
    """Read all valid JSON object lines from a JSONL log file."""
    log_path = pathlib.Path(path)
    records: list[dict[str, Any]] = []
    for idx, line in enumerate(log_path.read_text(encoding="utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        obj = json.loads(line)
        if not isinstance(obj, dict):
            raise ValueError(f"line {idx}: expected JSON object, got {type(obj).__name__}")
        records.append(obj)
    return records


def summarize_log(path: str | pathlib.Path) -> dict[str, Any]:
    """Produce a concise structured summary dictionary from a JSONL run log."""
    log_path = pathlib.Path(path)
    validation = validate_log_file(log_path, allow_partial=True)
    records: list[dict[str, Any]] = []
    parse_errors: list[str] = []

    if log_path.is_file():
        for idx, line in enumerate(
            log_path.read_text(encoding="utf-8", errors="replace").splitlines(), start=1
        ):
            if not line.strip():
                continue
            try:
                obj = json.loads(line)
                if isinstance(obj, dict):
                    records.append(obj)
                else:
                    parse_errors.append(f"line {idx}: expected JSON object")
            except json.JSONDecodeError as exc:
                parse_errors.append(f"line {idx}: malformed JSON ({exc.msg})")
    else:
        parse_errors.append(f"file not found: {log_path}")

    counts: dict[str, int] = {k: 0 for k in sorted(VALID_RECORD_TYPES)}
    step_counts: dict[str, int] = {}
    shot_counts: dict[str, int] = {}
    warnings: list[str] = []
    errors: list[str] = []
    metrics: list[dict[str, Any]] = []
    artifacts: list[str] = []
    seen_artifacts: set[str] = set()
    rejected_artifacts: set[str] = set()

    def _add_artifact(raw_p: Any) -> None:
        if isinstance(raw_p, str):
            clean = raw_p.strip()
            if clean and clean not in seen_artifacts:
                seen_artifacts.add(clean)
                artifacts.append(clean)

    def _reject_artifact(raw_p: Any) -> None:
        if isinstance(raw_p, str):
            clean = raw_p.strip()
            if clean:
                rejected_artifacts.add(clean)

    tool = ""
    run_id = ""
    schema = ""
    started_at = ""
    ended_at = ""
    status = "unknown"
    duration_ms = 0
    exit_code: int | None = None

    for rec in records:
        rtype = str(rec.get("type", ""))
        rstatus = str(rec.get("status", ""))
        details = rec.get("details") if isinstance(rec.get("details"), dict) else {}
        if not tool and isinstance(rec.get("tool"), str):
            tool = rec["tool"]
        if not run_id and isinstance(rec.get("run_id"), str):
            run_id = rec["run_id"]
        if not schema and isinstance(rec.get("schema"), str):
            schema = rec["schema"]
        elapsed = rec.get("elapsed_ms")
        if isinstance(elapsed, int) and not isinstance(elapsed, bool) and elapsed > duration_ms:
            duration_ms = elapsed

        if rtype in counts:
            counts[rtype] += 1

        if rtype == "run_start":
            started_at = str(rec.get("ts", ""))
            if status == "unknown":
                status = rstatus or "running"
        elif rtype == "step":
            step_counts[rstatus] = step_counts.get(rstatus, 0) + 1
            if rstatus in _ARTIFACT_OK_STATUSES:
                _add_artifact(details.get("path"))
            else:
                _reject_artifact(details.get("path"))
        elif rtype == "shot":
            shot_counts[rstatus] = shot_counts.get(rstatus, 0) + 1
            if rstatus in _ARTIFACT_OK_STATUSES:
                _add_artifact(details.get("path"))
            else:
                _reject_artifact(details.get("path"))
        elif rtype == "metric":
            metrics.append(
                {
                    "name": str(details.get("name", "")),
                    "value": details.get("value"),
                    "unit": str(details.get("unit", "")),
                }
            )
        elif rtype == "warning":
            warnings.append(str(details.get("message", "")))
        elif rtype == "error":
            errors.append(str(details.get("message", "")))
        elif rtype == "run_end":
            ended_at = str(rec.get("ts", ""))
            status = rstatus or status
            d_ms = details.get("duration_ms")
            if isinstance(d_ms, int) and not isinstance(d_ms, bool):
                duration_ms = d_ms
            ec = details.get("exit_code")
            if isinstance(ec, int) and not isinstance(ec, bool):
                exit_code = ec
            raw_arts = details.get("artifacts")
            if isinstance(raw_arts, list):
                for item in raw_arts:
                    if isinstance(item, str) and item.strip() in rejected_artifacts:
                        continue
                    _add_artifact(item)

    if status == "running" and ended_at == "":
        status = "incomplete"

    return {
        "path": str(log_path),
        "schema": schema or SCHEMA_VERSION,
        "tool": tool or "unknown",
        "run_id": run_id or "",
        "status": status,
        "exit_code": exit_code,
        "started_at": started_at,
        "ended_at": ended_at,
        "duration_ms": duration_ms,
        "record_count": len(records),
        "counts": counts,
        "step_counts": step_counts,
        "shot_counts": shot_counts,
        "warning_count": len(warnings),
        "error_count": len(errors),
        "warnings": warnings,
        "errors": errors,
        "metrics": metrics,
        "artifacts": artifacts,
        "valid": bool(validation.get("ok", False)) and not parse_errors,
        "validation_errors": list(validation.get("errors", [])) + parse_errors,
    }


def format_summary_text(summary: dict[str, Any]) -> str:
    """Format a summary dictionary into a concise, scannable plain-text report."""
    lines: list[str] = []
    status = str(summary.get("status", "unknown")).upper()
    tool = str(summary.get("tool", "unknown"))
    run_id = str(summary.get("run_id", ""))
    dur_ms = int(summary.get("duration_ms", 0))
    ec = summary.get("exit_code")
    ec_part = f" exit={ec}" if ec is not None else ""
    lines.append(f"[{status}] tool={tool} run_id={run_id} duration={dur_ms}ms{ec_part}")
    lines.append(f"  log: {summary.get('path', '')}")

    counts = summary.get("counts", {})
    step_counts = summary.get("step_counts", {})
    shot_counts = summary.get("shot_counts", {})
    parts = [
        f"records={summary.get('record_count', 0)}",
        f"steps={counts.get('step', 0)}"
        + (f" ({_fmt_kv(step_counts)})" if step_counts else ""),
        f"shots={counts.get('shot', 0)}"
        + (f" ({_fmt_kv(shot_counts)})" if shot_counts else ""),
        f"metrics={counts.get('metric', 0)}",
        f"warnings={summary.get('warning_count', 0)}",
        f"errors={summary.get('error_count', 0)}",
    ]
    lines.append("  counts: " + " | ".join(parts))

    metrics = summary.get("metrics", [])
    if metrics:
        m_items = [
            f"{m['name']}={m['value']}{(' ' + m['unit']) if m.get('unit') else ''}"
            for m in metrics[:8]
        ]
        lines.append("  metrics: " + ", ".join(m_items))

    artifacts = summary.get("artifacts", [])
    if artifacts:
        lines.append(f"  artifacts ({len(artifacts)}):")
        for art in artifacts[:12]:
            lines.append(f"    - {art}")
        if len(artifacts) > 12:
            lines.append(f"    ... (+{len(artifacts) - 12} more)")

    errors = summary.get("errors", [])
    if errors:
        lines.append(f"  errors ({len(errors)}):")
        for err in errors[:10]:
            lines.append(f"    ! {err}")
        if len(errors) > 10:
            lines.append(f"    ... (+{len(errors) - 10} more)")

    warnings = summary.get("warnings", [])
    if warnings:
        lines.append(f"  warnings ({len(warnings)}):")
        for warn in warnings[:6]:
            lines.append(f"    * {warn}")

    val_errors = summary.get("validation_errors", [])
    if val_errors:
        lines.append(f"  schema_issues ({len(val_errors)}):")
        for ve in val_errors[:6]:
            lines.append(f"    ? {ve}")

    return "\n".join(lines)


def _fmt_kv(d: dict[str, int]) -> str:
    return ", ".join(f"{k}:{v}" for k, v in sorted(d.items()))


class RunLogger:
    """Context manager and structured JSONL logger for `ttd.run_log.v1`."""

    def __init__(
        self,
        tool: str,
        log_path: str | pathlib.Path | None = None,
        *,
        run_id: str | None = None,
        metadata: dict[str, Any] | None = None,
        dry_run: bool = False,
        base_dir: pathlib.Path | None = None,
    ) -> None:
        self.tool = tool
        self.run_id = run_id if run_id else make_run_id(tool)
        self.log_path = (
            pathlib.Path(log_path)
            if log_path is not None
            else default_log_path(tool, base_dir=base_dir)
        )
        self.metadata = dict(metadata) if metadata else {}
        self.dry_run = dry_run
        self._start_mono = time.monotonic()
        self._fh: Any = None
        self._started = False
        self._finished = False
        self.warning_count = 0
        self.error_count = 0
        self.step_count = 0
        self.failed_step_count = 0
        self.shot_count = 0
        self.failed_shot_count = 0
        self.artifacts: list[str] = []
        self._seen_artifacts: set[str] = set()

    def elapsed_ms(self) -> int:
        """Return non-negative milliseconds elapsed since this logger was created/started."""
        return max(0, int((time.monotonic() - self._start_mono) * 1000))

    def _ensure_open(self) -> None:
        if self._fh is None:
            self.log_path.parent.mkdir(parents=True, exist_ok=True)
            self._fh = self.log_path.open("w", encoding="utf-8", newline="\n")

    def _emit(
        self,
        record_type: str,
        status: str,
        details: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        self._ensure_open()
        rec = make_record(
            record_type,
            tool=self.tool,
            run_id=self.run_id,
            status=status,
            elapsed_ms=self.elapsed_ms(),
            details=details,
        )
        self._fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
        self._fh.flush()
        return rec

    def _track_artifact(self, path_str: str | None) -> None:
        if path_str:
            clean = path_str.strip()
            if clean and clean not in self._seen_artifacts:
                self._seen_artifacts.add(clean)
                self.artifacts.append(clean)

    def start(self, details: dict[str, Any] | None = None) -> dict[str, Any]:
        """Emit the opening `run_start` record (idempotent)."""
        if self._started:
            return {}
        self._start_mono = time.monotonic()
        self._started = True
        payload = dict(self.metadata)
        if details:
            payload.update(details)
        status = "dry_run" if self.dry_run else "running"
        return self._emit("run_start", status, payload)

    def step(
        self,
        name: str,
        status: str = "ok",
        *,
        duration_ms: int | None = None,
        details: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Emit a `step` record."""
        if not self._started:
            self.start()
        self.step_count += 1
        if status in ("fail", "error"):
            self.failed_step_count += 1
        payload: dict[str, Any] = {"name": name}
        if duration_ms is not None:
            payload["duration_ms"] = max(0, int(duration_ms))
        if details:
            payload.update(details)
            if status in _ARTIFACT_OK_STATUSES and isinstance(details.get("path"), str):
                self._track_artifact(details["path"])
        return self._emit("step", status, payload)

    def shot(
        self,
        target: str,
        path: str,
        *,
        width: int = 0,
        height: int = 0,
        duration_ms: int | None = None,
        fps: float | None = None,
        frame_time_ms: float | None = None,
        status: str = "ok",
        details: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Emit a screenshot `shot` record."""
        if not self._started:
            self.start()
        self.shot_count += 1
        if status in ("fail", "error"):
            self.failed_shot_count += 1
        elif status in _ARTIFACT_OK_STATUSES:
            self._track_artifact(path)
        payload: dict[str, Any] = {
            "target": target,
            "path": path,
            "width": int(width),
            "height": int(height),
        }
        if duration_ms is not None:
            payload["duration_ms"] = max(0, int(duration_ms))
        if fps is not None:
            payload["fps"] = round(float(fps), 2)
        if frame_time_ms is not None:
            payload["frame_time_ms"] = round(float(frame_time_ms), 2)
        if details:
            payload.update(details)
        return self._emit("shot", status, payload)

    def metric(
        self,
        name: str,
        value: int | float | str | bool,
        unit: str = "",
        *,
        details: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Emit a `metric` record."""
        if not self._started:
            self.start()
        payload: dict[str, Any] = {"name": name, "value": value}
        if unit:
            payload["unit"] = unit
        if details:
            payload.update(details)
        return self._emit("metric", "ok", payload)

    def warning(
        self, message: str, *, details: dict[str, Any] | None = None
    ) -> dict[str, Any]:
        """Emit a `warning` record."""
        if not self._started:
            self.start()
        self.warning_count += 1
        payload: dict[str, Any] = {"message": message}
        if details:
            payload.update(details)
        return self._emit("warning", "warn", payload)

    def error(
        self, message: str, *, details: dict[str, Any] | None = None
    ) -> dict[str, Any]:
        """Emit an `error` record."""
        if not self._started:
            self.start()
        self.error_count += 1
        payload: dict[str, Any] = {"message": message}
        if details:
            payload.update(details)
        return self._emit("error", "error", payload)

    def finish(
        self,
        status: str | None = None,
        *,
        exit_code: int | None = None,
        details: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """Emit the closing `run_end` record and close the underlying file handle."""
        if self._finished:
            return {}
        if not self._started:
            self.start()
        self._finished = True
        has_failure = (
            self.error_count > 0
            or self.failed_step_count > 0
            or self.failed_shot_count > 0
            or (exit_code is not None and exit_code != 0)
        )
        final_status = status
        if final_status is None:
            if has_failure:
                final_status = "fail"
            elif self.dry_run:
                final_status = "dry_run"
            else:
                final_status = "pass"
        payload: dict[str, Any] = {
            "duration_ms": self.elapsed_ms(),
            "steps": self.step_count,
            "shots": self.shot_count,
            "warnings": self.warning_count,
            "errors": self.error_count,
            "artifacts": list(self.artifacts),
        }
        if exit_code is not None:
            payload["exit_code"] = int(exit_code)
        if details:
            payload.update(details)
        rec = self._emit("run_end", final_status, payload)
        self.close()
        return rec

    def close(self) -> None:
        """Close the log file handle if open."""
        if self._fh is not None:
            try:
                self._fh.close()
            finally:
                self._fh = None

    def __enter__(self) -> "RunLogger":
        self.start()
        return self

    def __exit__(self, exc_type: Any, exc_val: Any, exc_tb: Any) -> bool:
        if exc_type is not None:
            self.error(
                f"{exc_type.__name__}: {exc_val}",
                details={"exception_type": exc_type.__name__},
            )
            self.finish(status="fail", exit_code=1)
        elif not self._finished:
            self.finish()
        else:
            self.close()
        return False


def _tail_lines(text: str, max_lines: int) -> list[str]:
    if max_lines <= 0 or not text:
        return []
    lines = text.splitlines()
    return lines[-max_lines:]


def run_wrap_command(
    tool: str,
    cmd: list[str],
    *,
    log_path: str | pathlib.Path | None = None,
    cwd: str | pathlib.Path | None = None,
    timeout: float | None = None,
    tail_lines: int = 40,
    quiet: bool = False,
    print_log_path: bool = False,
) -> int:
    """Wrap any command, stream stdout/stderr live, record duration/exit code to JSONL, preserve exit code."""
    if not cmd:
        raise ValueError("No command supplied after '--'")
    resolved_cwd = str(pathlib.Path(cwd).resolve()) if cwd is not None else os.getcwd()
    logger = RunLogger(
        tool=tool,
        log_path=log_path,
        metadata={"command": list(cmd), "cwd": resolved_cwd},
    )
    logger.start()
    t0 = time.monotonic()
    exit_code = 1
    timed_out = False
    spawn_error: str | None = None

    keep_max = max(int(tail_lines), 5)
    stdout_tail_buf: collections.deque[str] = collections.deque(maxlen=keep_max)
    stderr_tail_buf: collections.deque[str] = collections.deque(maxlen=keep_max)
    byte_counts: dict[str, int] = {"stdout": 0, "stderr": 0}
    parent_stdout = sys.stdout
    parent_stderr = sys.stderr

    def _pump(
        stream: Any,
        target_stream: Any,
        tail_buf: collections.deque[str],
        count_key: str,
    ) -> None:
        if stream is None:
            return
        try:
            for line in iter(stream.readline, ""):
                byte_counts[count_key] += len(line.encode("utf-8"))
                tail_buf.append(line.rstrip("\r\n"))
                if not quiet:
                    target_stream.write(line)
                    target_stream.flush()
        except (OSError, ValueError):
            pass
        finally:
            try:
                stream.close()
            except OSError:
                pass

    proc: subprocess.Popen[str] | None = None
    t_out: threading.Thread | None = None
    t_err: threading.Thread | None = None
    try:
        proc = subprocess.Popen(
            cmd,
            cwd=resolved_cwd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
            bufsize=1,
        )
        t_out = threading.Thread(
            target=_pump,
            args=(proc.stdout, parent_stdout, stdout_tail_buf, "stdout"),
            daemon=True,
        )
        t_err = threading.Thread(
            target=_pump,
            args=(proc.stderr, parent_stderr, stderr_tail_buf, "stderr"),
            daemon=True,
        )
        t_out.start()
        t_err.start()
        try:
            exit_code = int(proc.wait(timeout=timeout))
        except subprocess.TimeoutExpired:
            timed_out = True
            exit_code = 124
            spawn_error = f"command timed out after {timeout}s"
            try:
                proc.kill()
            except OSError:
                pass
            try:
                proc.wait(timeout=2.0)
            except subprocess.TimeoutExpired:
                pass
        t_out.join(timeout=2.0)
        t_err.join(timeout=2.0)
    except OSError as exc:
        exit_code = 127
        spawn_error = f"failed to launch command: {exc}"

    duration_ms = max(0, int((time.monotonic() - t0) * 1000))
    stdout_tail = list(stdout_tail_buf)[-tail_lines:] if tail_lines > 0 else []
    stderr_tail_full = list(stderr_tail_buf)
    stderr_tail = stderr_tail_full[-tail_lines:] if tail_lines > 0 else []

    step_status = "pass" if exit_code == 0 else "fail"
    logger.step(
        "exec",
        status=step_status,
        duration_ms=duration_ms,
        details={
            "command": list(cmd),
            "exit_code": exit_code,
            "timed_out": timed_out,
            "stdout_bytes": byte_counts["stdout"],
            "stderr_bytes": byte_counts["stderr"],
            "stdout_tail": stdout_tail,
            "stderr_tail": stderr_tail,
        },
    )
    if spawn_error:
        logger.error(spawn_error, details={"exit_code": exit_code, "timed_out": timed_out})
    elif exit_code != 0:
        err_hint = ""
        err_hint_lines = stderr_tail_full[-5:]
        if err_hint_lines:
            err_hint = " | " + err_hint_lines[-1]
        logger.error(
            f"command exited with code {exit_code}{err_hint}",
            details={"exit_code": exit_code},
        )

    logger.finish(status="pass" if exit_code == 0 else "fail", exit_code=exit_code)
    if print_log_path:
        sys.stderr.write(f"RUN_LOG {logger.log_path}\n")
        sys.stderr.flush()
    return exit_code


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="run_log.py",
        description="Structured JSONL run log writer/summarizer/validator (ttd.run_log.v1).",
    )
    sub = parser.add_subparsers(dest="subcommand", required=True)

    p_wrap = sub.add_parser(
        "wrap",
        help="Wrap any command, capture output/duration/exit code, write JSONL log.",
    )
    p_wrap.add_argument("--tool", required=True, help="Logical tool name recorded in the log.")
    p_wrap.add_argument("--log", default=None, help="Output JSONL path (default: reports/runs/<tool>-<ts>.jsonl).")
    p_wrap.add_argument("--cwd", default=None, help="Working directory for the wrapped command.")
    p_wrap.add_argument("--timeout", type=float, default=None, help="Optional timeout in seconds.")
    p_wrap.add_argument("--tail-lines", type=int, default=40, help="Lines of stdout/stderr tail stored per run.")
    p_wrap.add_argument("--quiet", action="store_true", help="Do not echo child stdout/stderr to parent streams.")
    p_wrap.add_argument("--print-log-path", action="store_true", help="Print 'RUN_LOG <path>' to stderr when done.")
    p_wrap.add_argument("command", nargs=argparse.REMAINDER, help="Command to execute (prefix with '--').")

    p_sum = sub.add_parser("summarize", help="Summarize a JSONL run log.")
    p_sum.add_argument("logfile", help="Path to the .jsonl run log.")
    p_sum.add_argument("--json", action="store_true", dest="as_json", help="Emit summary as JSON.")

    p_val = sub.add_parser("validate", help="Validate every line against ttd.run_log.v1.")
    p_val.add_argument("logfile", help="Path to the .jsonl run log.")
    p_val.add_argument(
        "--allow-partial",
        action="store_true",
        help="Allow logs that do not yet have a closing run_end record.",
    )
    p_val.add_argument("--json", action="store_true", dest="as_json", help="Emit validation result as JSON.")

    return parser


def main(argv: Iterable[str] | None = None) -> int:
    """CLI entrypoint for `tools/qa/run_log.py`."""
    parser = _build_parser()
    args = parser.parse_args(list(argv) if argv is not None else None)

    if args.subcommand == "wrap":
        cmd = list(args.command)
        if cmd and cmd[0] == "--":
            cmd = cmd[1:]
        if not cmd:
            parser.error("wrap requires a command after '--'")
        return run_wrap_command(
            tool=args.tool,
            cmd=cmd,
            log_path=args.log,
            cwd=args.cwd,
            timeout=args.timeout,
            tail_lines=args.tail_lines,
            quiet=args.quiet,
            print_log_path=args.print_log_path,
        )

    if args.subcommand == "summarize":
        log_path = pathlib.Path(args.logfile)
        if not log_path.is_file():
            sys.stderr.write(f"error: log file not found: {log_path}\n")
            return 1
        summary = summarize_log(log_path)
        if args.as_json:
            print(json.dumps(summary, indent=2, ensure_ascii=False))
        else:
            print(format_summary_text(summary))
        return 0

    if args.subcommand == "validate":
        result = validate_log_file(args.logfile, allow_partial=args.allow_partial)
        if args.as_json:
            print(json.dumps(result, indent=2, ensure_ascii=False))
        else:
            if result["ok"]:
                print(
                    f"VALID {result['path']} ({result['record_count']} records, schema={SCHEMA_VERSION})"
                )
            else:
                print(f"INVALID {result['path']} ({len(result['errors'])} errors):")
                for err in result["errors"]:
                    print(f"  - {err}")
        return 0 if result["ok"] else 1

    return 2


if __name__ == "__main__":
    raise SystemExit(main())
