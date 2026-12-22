extends RefCounted
## Lightweight GDScript JSONL structured run log helper (`schema: "ttd.run_log.v1"`).
##
## Matches `tools/qa/run_log.py` so Godot QA / capture / headless scripts emit the exact same
## UTF-8 LF JSONL schema validated by `python -I tools/qa/run_log.py validate <file.jsonl>`.
## No autoload required — preload directly:
##   const QaRunLog := preload("res://tools/qa/run_log.gd")

const SCHEMA_VERSION := "ttd.run_log.v1"
const VALID_RECORD_TYPES: Array[String] = [
	"run_start",
	"step",
	"shot",
	"metric",
	"warning",
	"error",
	"run_end",
]
const VALID_STATUSES: Array[String] = [
	"running",
	"ok",
	"pass",
	"fail",
	"warn",
	"skip",
	"error",
	"dry_run",
]

var tool_name: String = "qa"
var run_id: String = ""
var log_path: String = ""
var echo_stdout: bool = false
var dry_run: bool = false

var warning_count: int = 0
var error_count: int = 0
var step_count: int = 0
var failed_step_count: int = 0
var shot_count: int = 0
var failed_shot_count: int = 0
var artifacts: Array[String] = []

var _start_msec: int = 0
var _started: bool = false
var _finished: bool = false
var _file: FileAccess = null
var _records: Array[Dictionary] = []
var _seen_artifacts: Dictionary = {}


## Initializes a new structured run logger. Pass an empty [param p_log_path] for stdout/memory-only logging.
func _init(
	p_tool: String = "qa",
	p_log_path: String = "",
	p_echo_stdout: bool = false,
	p_run_id: String = "",
	p_dry_run: bool = false
) -> void:
	tool_name = p_tool.strip_edges() if p_tool.strip_edges() != "" else "qa"
	run_id = p_run_id.strip_edges() if p_run_id.strip_edges() != "" else make_run_id(tool_name)
	log_path = p_log_path.strip_edges()
	echo_stdout = p_echo_stdout
	dry_run = p_dry_run
	_start_msec = Time.get_ticks_msec()


## Returns the current UTC timestamp formatted as ISO-8601 (`YYYY-MM-DDTHH:MM:SSZ`).
static func utc_now_iso() -> String:
	return Time.get_datetime_string_from_system(true) + "Z"


## Returns a filename-safe compact UTC timestamp (`YYYYMMDD-HHMMSS`).
static func compact_utc_stamp() -> String:
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	return "%04d%02d%02d-%02d%02d%02d" % [
		int(dt.get("year", 1970)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]


## Sanitizes a tool name or identifier for safe use in filenames and run IDs.
static func sanitize_slug(raw: String, fallback: String = "qa") -> String:
	var out: String = ""
	var prev_dash: bool = false
	for i in raw.length():
		var code: int = raw.unicode_at(i)
		var is_ok: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or code == 45
			or code == 46
			or code == 95
		)
		if is_ok:
			out += char(code)
			prev_dash = false
		elif not prev_dash:
			out += "-"
			prev_dash = true
	out = out.strip_edges()
	while out.begins_with("-") or out.begins_with(".") or out.begins_with("_"):
		out = out.substr(1)
	while out.ends_with("-") or out.ends_with(".") or out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	return out if out != "" else fallback


## Generates a unique run identifier combining tool name, UTC timestamp, and random hex.
static func make_run_id(p_tool: String) -> String:
	var slug: String = sanitize_slug(p_tool, "qa")
	var dt: Dictionary = Time.get_datetime_dict_from_system(true)
	var stamp: String = "%04d%02d%02dT%02d%02d%02dZ" % [
		int(dt.get("year", 1970)),
		int(dt.get("month", 1)),
		int(dt.get("day", 1)),
		int(dt.get("hour", 0)),
		int(dt.get("minute", 0)),
		int(dt.get("second", 0)),
	]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var suffix: String = "%06x" % (rng.randi() & 0xFFFFFF)
	return "%s-%s-%s" % [slug, stamp, suffix]


## Resolves `res://`, `user://`, relative, or absolute paths to an absolute OS filesystem path.
static func resolve_path(raw_path: String) -> String:
	var trimmed: String = raw_path.strip_edges()
	if trimmed == "":
		return ""
	if trimmed.begins_with("res://") or trimmed.begins_with("user://"):
		return ProjectSettings.globalize_path(trimmed)
	if trimmed.is_absolute_path():
		return trimmed
	return ProjectSettings.globalize_path("res://").path_join(trimmed)


## Returns the default run log path under `reports/runs/<tool>-<ts>.jsonl`.
static func default_log_path(p_tool: String) -> String:
	var slug: String = sanitize_slug(p_tool, "qa")
	return "res://reports/runs/%s-%s.jsonl" % [slug, compact_utc_stamp()]


## Returns non-negative milliseconds elapsed since this logger started.
func elapsed_ms() -> int:
	return maxi(0, Time.get_ticks_msec() - _start_msec)


## Returns a shallow copy of all emitted JSONL records.
func records() -> Array[Dictionary]:
	return _records.duplicate()


## Emits the opening `run_start` record (idempotent).
func start(details: Dictionary = {}, status_override: String = "") -> Dictionary:
	if _started:
		return {}
	_start_msec = Time.get_ticks_msec()
	_started = true
	var st: String = status_override if status_override != "" else ("dry_run" if dry_run else "running")
	return _emit("run_start", st, details.duplicate(true))


## Emits a `step` record.
func step(
	step_name: String,
	status: String = "ok",
	duration_ms: int = -1,
	details: Dictionary = {}
) -> Dictionary:
	if not _started:
		start()
	step_count += 1
	if status == "fail" or status == "error":
		failed_step_count += 1
	var payload: Dictionary = details.duplicate(true)
	payload["name"] = step_name
	if duration_ms >= 0:
		payload["duration_ms"] = duration_ms
	if payload.has("path"):
		_track_artifact(str(payload["path"]))
	return _emit("step", status, payload)


## Emits a screenshot `shot` record.
func shot(
	target: String,
	output_path: String,
	width: int = 0,
	height: int = 0,
	duration_ms: int = -1,
	fps: float = -1.0,
	frame_time_ms: float = -1.0,
	status: String = "ok",
	details: Dictionary = {}
) -> Dictionary:
	if not _started:
		start()
	shot_count += 1
	if status == "fail" or status == "error":
		failed_shot_count += 1
	elif status != "skip":
		_track_artifact(output_path)
	var payload: Dictionary = details.duplicate(true)
	payload["target"] = target
	payload["path"] = output_path
	payload["width"] = width
	payload["height"] = height
	if duration_ms >= 0:
		payload["duration_ms"] = duration_ms
	if fps >= 0.0:
		payload["fps"] = snappedf(fps, 0.01)
	if frame_time_ms >= 0.0:
		payload["frame_time_ms"] = snappedf(frame_time_ms, 0.01)
	return _emit("shot", status, payload)


## Emits a `metric` record.
func metric(
	metric_name: String,
	value: Variant,
	unit: String = "",
	details: Dictionary = {}
) -> Dictionary:
	if not _started:
		start()
	var payload: Dictionary = details.duplicate(true)
	payload["name"] = metric_name
	payload["value"] = value
	if unit != "":
		payload["unit"] = unit
	return _emit("metric", "ok", payload)


## Emits a `warning` record.
func warning(message: String, details: Dictionary = {}) -> Dictionary:
	if not _started:
		start()
	warning_count += 1
	var payload: Dictionary = details.duplicate(true)
	payload["message"] = message
	return _emit("warning", "warn", payload)


## Emits an `error` record.
func error(message: String, details: Dictionary = {}) -> Dictionary:
	if not _started:
		start()
	error_count += 1
	var payload: Dictionary = details.duplicate(true)
	payload["message"] = message
	return _emit("error", "error", payload)


## Emits the closing `run_end` record and closes the output file handle.
func finish(
	status_override: String = "",
	exit_code: int = -1,
	details: Dictionary = {}
) -> Dictionary:
	if _finished:
		return {}
	if not _started:
		start()
	_finished = true
	var has_failure: bool = (
		error_count > 0
		or failed_step_count > 0
		or failed_shot_count > 0
		or exit_code > 0
	)
	var final_status: String = status_override
	if final_status == "":
		if has_failure:
			final_status = "fail"
		elif dry_run:
			final_status = "dry_run"
		else:
			final_status = "pass"
	var payload: Dictionary = details.duplicate(true)
	payload["duration_ms"] = elapsed_ms()
	payload["steps"] = step_count
	payload["shots"] = shot_count
	payload["warnings"] = warning_count
	payload["errors"] = error_count
	payload["artifacts"] = artifacts.duplicate()
	if exit_code >= 0:
		payload["exit_code"] = exit_code
	var rec: Dictionary = _emit("run_end", final_status, payload)
	close()
	return rec


## Closes the underlying file handle if open.
func close() -> void:
	if _file != null:
		_file.flush()
		_file.close()
		_file = null


func _ensure_open() -> void:
	if _file != null or log_path == "":
		return
	var abs_path: String = resolve_path(log_path)
	if abs_path == "":
		return
	var base_dir: String = abs_path.get_base_dir()
	if base_dir != "":
		DirAccess.make_dir_recursive_absolute(base_dir)
	_file = FileAccess.open(abs_path, FileAccess.WRITE)
	if _file == null:
		printerr("RUN_LOG_ERR failed to open log file '%s' (err=%d)" % [abs_path, int(FileAccess.get_open_error())])


func _track_artifact(path_str: String) -> void:
	var clean: String = path_str.strip_edges()
	if clean != "" and not _seen_artifacts.has(clean):
		_seen_artifacts[clean] = true
		artifacts.append(clean)


func _emit(record_type: String, status: String, details: Dictionary) -> Dictionary:
	var safe_type: String = record_type if VALID_RECORD_TYPES.has(record_type) else "step"
	var safe_status: String = status if VALID_STATUSES.has(status) else "ok"
	var rec: Dictionary = {
		"schema": SCHEMA_VERSION,
		"type": safe_type,
		"ts": utc_now_iso(),
		"elapsed_ms": elapsed_ms(),
		"tool": tool_name,
		"run_id": run_id,
		"status": safe_status,
		"details": details,
	}
	_records.append(rec)
	var line: String = JSON.stringify(rec)
	_ensure_open()
	if _file != null:
		var _ok: bool = _file.store_string(line + "\n")
		_file.flush()
	if echo_stdout:
		print(line)
	return rec
