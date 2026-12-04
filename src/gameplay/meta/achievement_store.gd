class_name AchievementStore
extends RefCounted
## Profile-level persistent JSON store for earned Thành Tựu (Achievements), kept across lives
## and never rolled back by loading an older save. Design: design/gdd/achievements.md (Rule 9,
## Formula F4) and ADR-0011 Sections 2 & 5.
##
## With an empty [member path] (the default), the store lives only in memory and performs zero
## external I/O (tests, or a run that should not touch the player's record). When given a path
## such as `"user://achievements.json"`, writes use the Windows-safe `<dst>.swap` backup-swap
## protocol, orphan `.swap` files recover on load, and corrupt regular files quarantine to
## `<dst>.corrupt.<ts>.bak` with a one-time notice drained via [method take_notice].
##
## Usage:
## [codeblock]
## var store := AchievementStore.new("user://achievements.json")   # loads if present
## var notice: String = store.take_notice()
## store.earn("truc_co", {"life": "Lâm", "year": 312})
## store.save()
## [/codeblock]

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _DataRegistry := preload("res://src/core/data/data_registry.gd")

const SCHEMA_VERSION: int = 1
## Hard defensive read cap (`16 MiB`) checked before calling `get_as_text()` or `JSON.parse()`.
const MAX_READ_BYTES: int = 16777216
## Default profile-wide persistence path for normal player launches.
const DEFAULT_PATH: String = "user://achievements.json"

## Path of the JSON file, or "" for memory only.
var path: String = ""
## Achievement id -> {life, year, age}.
var earned: Dictionary = {}
## Profile-wide achievement metadata (e.g., `hoa_than_root_tiers`: sorted unique Array[int] in 1..5).
var meta: Dictionary = _default_meta()
## One-time player-facing notice set when a corrupt file is quarantined or path is a directory.
var load_notice: String = ""
## Path of the backup file created when a corrupt achievements file was quarantined ("" when none).
var backup_path: String = ""

var _file_ops: RefCounted = null


func _init(file_path: String = "", file_ops: RefCounted = null) -> void:
	path = file_path
	_file_ops = file_ops
	load_file()


## Returns true when [param args] contains any automated/test-run flag that isolates profile
## stores to in-memory `""` (`--demo`, `--shot-and-quit`, `--windowed-run`, `--commands`).
static func is_test_run_args(args: PackedStringArray) -> bool:
	for a in args:
		if a == "--demo" or a == "--windowed-run" or a == "--commands" or a == "--shot-and-quit":
			return true
		if a.begins_with("--shot-and-quit=") or a.begins_with("--commands="):
			return true
	return false


## Resolves the achievements store path from CLI user [param args] with unified precedence
## across [MapScreen] and [TerminalMain] (achievements.md Rule 9, AC-AC-05, ADR-0011 §5):
## 1. Explicit `--achievements-file <path>` (or `--achievements-file=<path>`) always wins, even
##    alongside test-run flags; missing or empty path fails cleanly (`ok = false`, `path = ""`)
##    without touching `user://achievements.json`.
## 2. Any test-run flag (`--demo`, `--shot-and-quit`, `--windowed-run`, `--commands`) resolves to
##    in-memory `""`.
## 3. Normal launches resolve to [constant DEFAULT_PATH] (`"user://achievements.json"`).
static func resolve_path_from_args(args: PackedStringArray) -> Dictionary:
	var has_flag: bool = false
	var custom: String = ""
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if a.begins_with("--achievements-file="):
			has_flag = true
			var val: String = a.substr("--achievements-file=".length()).strip_edges()
			if val == "":
				return {"ok": false, "path": "", "error": "--achievements-file: missing file path"}
			custom = val
		elif a == "--achievements-file":
			has_flag = true
			if i + 1 >= args.size():
				return {"ok": false, "path": "", "error": "--achievements-file: missing file path"}
			var next_val: String = args[i + 1].strip_edges()
			if next_val == "" or next_val.begins_with("--"):
				return {"ok": false, "path": "", "error": "--achievements-file: missing file path"}
			custom = next_val
			i += 1
		i += 1
	if has_flag:
		return {"ok": true, "path": custom, "error": ""}
	if is_test_run_args(args):
		return {"ok": true, "path": "", "error": ""}
	return {"ok": true, "path": DEFAULT_PATH, "error": ""}


static func _default_meta() -> Dictionary:
	var empty_tiers: Array[int] = []
	return {"hoa_than_root_tiers": empty_tiers}


## True if the achievement was earned in any life.
func has(achievement_id: String) -> bool:
	return earned.has(achievement_id)


## Records an achievement (first earning wins, deep-copying [param info]).
func earn(achievement_id: String, info: Dictionary) -> void:
	if not earned.has(achievement_id):
		earned[achievement_id] = info.duplicate(true)


## Returns [member load_notice] and clears it so a quarantine/path warning shows only once.
func take_notice() -> String:
	var msg: String = load_notice
	load_notice = ""
	return msg


## Loads from [member path] (resets in-memory state first; no-op I/O when [member path] is empty).
## Refuses directory paths cleanly, recovers orphaned `<path>.swap` backups, and quarantines
## corrupt or structurally invalid regular files to `<path>.corrupt.<ts>.bak` with a notice.
func load_file() -> void:
	earned = {}
	meta = _default_meta()
	load_notice = ""
	backup_path = ""
	if path == "":
		return
	var res: Dictionary = _AtomicFileStore.read_text(path, _file_ops, MAX_READ_BYTES)
	var status: String = str(res.get("status", "missing"))
	if status == "missing":
		return
	if status == "is_dir":
		load_notice = "Achievements path '%s' is a directory; started with an empty Achievements record." % path
		return
	if status == "too_large":
		_quarantine_corrupt("exceeded the maximum size limit", str(res.get("path", "")))
		return
	if status != "ok":
		_quarantine_corrupt("could not be opened", str(res.get("path", "")))
		return
	var json := JSON.new()
	if json.parse(str(res.get("text", ""))) != OK:
		_quarantine_corrupt("was unreadable", str(res.get("path", "")))
		return
	if typeof(json.data) != TYPE_DICTIONARY or not _is_valid_payload(json.data):
		_quarantine_corrupt("had invalid structure", str(res.get("path", "")))
		return
	var d: Dictionary = json.data
	earned = Dictionary(d.get("earned", {})).duplicate(true)
	var raw_meta: Dictionary = Dictionary(d.get("meta", {})).duplicate(true)
	var tiers: Array[int] = []
	var seen_tiers: Dictionary = {}
	for t in Array(raw_meta.get("hoa_than_root_tiers", [])):
		var ti: int = int(t)
		if not seen_tiers.has(ti):
			seen_tiers[ti] = true
			tiers.append(ti)
	tiers.sort()
	raw_meta["hoa_than_root_tiers"] = tiers
	meta = raw_meta


## Writes to [member path] atomically via the Windows-safe `<dst>.swap` backup-swap protocol.
## Returns false on failure (or true in memory mode without touching the filesystem).
func save() -> bool:
	if path == "":
		return true
	var payload: String = JSON.stringify({
		"schema_version": SCHEMA_VERSION,
		"earned": earned,
		"meta": meta,
	}, "  ")
	return _AtomicFileStore.write_text(path, payload, _file_ops) == OK


static func _is_valid_payload(d: Dictionary) -> bool:
	if not d.has("schema_version"):
		return false
	if not _DataRegistry.is_json_int(d["schema_version"]) or int(d["schema_version"]) != SCHEMA_VERSION:
		return false
	if d.has("earned"):
		if typeof(d["earned"]) != TYPE_DICTIONARY:
			return false
		for entry_val in Dictionary(d["earned"]).values():
			if typeof(entry_val) != TYPE_DICTIONARY:
				return false
	if d.has("meta"):
		if typeof(d["meta"]) != TYPE_DICTIONARY:
			return false
		var m: Dictionary = d["meta"]
		if m.has("hoa_than_root_tiers"):
			if typeof(m["hoa_than_root_tiers"]) != TYPE_ARRAY:
				return false
			for t in Array(m["hoa_than_root_tiers"]):
				if not _DataRegistry.is_json_int(t):
					return false
				var ti: int = int(t)
				if ti < 1 or ti > 5:
					return false
	return true


func _quarantine_corrupt(reason: String, src_abs: String = "") -> void:
	earned = {}
	meta = _default_meta()
	backup_path = _AtomicFileStore.quarantine_corrupt(path, src_abs, _file_ops, MAX_READ_BYTES)
	if backup_path != "":
		load_notice = "Achievements file %s; started with an empty Achievements record and saved a backup at %s." % [reason, backup_path]
	else:
		load_notice = "Achievements file %s; started with an empty Achievements record." % reason
