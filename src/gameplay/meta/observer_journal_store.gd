class_name ObserverJournalStore
extends RefCounted
## Isolated profile-level JSON store for optional Thiên Đạo Journal sandbox milestones
## (ADR-0017 Decision 1.2, Story 2.3). Persists strictly to `user://observer_journal.json`
## via the Windows-safe `<dst>.swap` atomic backup-swap protocol with test-run isolation.

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _DataRegistry := preload("res://src/core/data/data_registry.gd")

const SCHEMA_VERSION: int = 1
## Hard defensive read cap (`16 MiB`) checked before calling `get_as_text()` or `JSON.parse()`.
const MAX_READ_BYTES: int = 16777216
## Default profile-wide persistence path for normal player launches.
const DEFAULT_PATH: String = "user://observer_journal.json"

## Canonical Thiên Đạo Journal milestone identifiers.
const MILESTONE_IDS: PackedStringArray = [
	"first_century_watched",
	"first_divine_intervention",
	"first_possession",
	"sparked_great_war",
	"anointed_underdog",
	"witnessed_ascension",
	"spectated_duel",
	"shifted_dragon_vein",
	"rebuilt_dynasty",
	"chronicled_artifact",
]

## Static localization-key metadata for canonical Thiên Đạo Journal milestones.
const MILESTONE_CATALOG: Array = [
	{
		"id": "first_century_watched",
		"title_key": "ui.observer_journal.first_century_watched.title",
		"desc_key": "ui.observer_journal.first_century_watched.desc",
		"category": "observe",
	},
	{
		"id": "first_divine_intervention",
		"title_key": "ui.observer_journal.first_divine_intervention.title",
		"desc_key": "ui.observer_journal.first_divine_intervention.desc",
		"category": "intervene",
	},
	{
		"id": "first_possession",
		"title_key": "ui.observer_journal.first_possession.title",
		"desc_key": "ui.observer_journal.first_possession.desc",
		"category": "incarnate",
	},
	{
		"id": "sparked_great_war",
		"title_key": "ui.observer_journal.sparked_great_war.title",
		"desc_key": "ui.observer_journal.sparked_great_war.desc",
		"category": "world",
	},
	{
		"id": "anointed_underdog",
		"title_key": "ui.observer_journal.anointed_underdog.title",
		"desc_key": "ui.observer_journal.anointed_underdog.desc",
		"category": "sculpt",
	},
	{
		"id": "witnessed_ascension",
		"title_key": "ui.observer_journal.witnessed_ascension.title",
		"desc_key": "ui.observer_journal.witnessed_ascension.desc",
		"category": "observe",
	},
	{
		"id": "spectated_duel",
		"title_key": "ui.observer_journal.spectated_duel.title",
		"desc_key": "ui.observer_journal.spectated_duel.desc",
		"category": "observe",
	},
	{
		"id": "shifted_dragon_vein",
		"title_key": "ui.observer_journal.shifted_dragon_vein.title",
		"desc_key": "ui.observer_journal.shifted_dragon_vein.desc",
		"category": "world",
	},
	{
		"id": "rebuilt_dynasty",
		"title_key": "ui.observer_journal.rebuilt_dynasty.title",
		"desc_key": "ui.observer_journal.rebuilt_dynasty.desc",
		"category": "world",
	},
	{
		"id": "chronicled_artifact",
		"title_key": "ui.observer_journal.chronicled_artifact.title",
		"desc_key": "ui.observer_journal.chronicled_artifact.desc",
		"category": "sculpt",
	},
]

## Path of the JSON file, or "" for pure in-memory storage.
var path: String = ""
## Unlocked milestone id -> {id, unlocked, unlocked_unix, meta}.
var entries: Dictionary = {}
## One-time notice set when a corrupt file is quarantined or path is a directory.
var load_notice: String = ""
## Path of the backup file created when a corrupt journal file was quarantined ("" when none).
var backup_path: String = ""

var _file_ops: RefCounted = null


func _init(file_path: String = "", file_ops: RefCounted = null) -> void:
	path = file_path
	_file_ops = file_ops
	load_file()


## Instantiates and loads an [ObserverJournalStore] from [param file_path] (defaults to [constant DEFAULT_PATH]).
static func load_from(file_path: String = DEFAULT_PATH, file_ops: RefCounted = null) -> ObserverJournalStore:
	return new(file_path, file_ops)


## Returns true when [param args] contains any automated/test-run flag that isolates profile writes.
static func is_test_run_args(args: PackedStringArray) -> bool:
	for a in args:
		if a == "--demo" or a == "--windowed-run" or a == "--commands" or a == "--shot-and-quit":
			return true
		if a.begins_with("--shot-and-quit=") or a.begins_with("--commands="):
			return true
	return false


## Resolves the observer journal store path from CLI user [param args] with test-run isolation.
static func resolve_path_from_args(args: PackedStringArray) -> Dictionary:
	var has_flag: bool = false
	var custom: String = ""
	var i: int = 0
	while i < args.size():
		var a: String = args[i]
		if a.begins_with("--observer-journal-file="):
			has_flag = true
			var val: String = a.substr("--observer-journal-file=".length()).strip_edges()
			if val == "":
				return {"ok": false, "path": "", "error": "--observer-journal-file: missing file path"}
			custom = val
		elif a == "--observer-journal-file":
			has_flag = true
			if i + 1 >= args.size():
				return {"ok": false, "path": "", "error": "--observer-journal-file: missing file path"}
			var next_val: String = args[i + 1].strip_edges()
			if next_val == "" or next_val.begins_with("--"):
				return {"ok": false, "path": "", "error": "--observer-journal-file: missing file path"}
			custom = next_val
			i += 1
		i += 1
	if has_flag:
		return {"ok": true, "path": custom, "error": ""}
	if is_test_run_args(args):
		return {"ok": true, "path": "", "error": ""}
	return {"ok": true, "path": DEFAULT_PATH, "error": ""}


## Records milestone [param id] with optional metadata [param meta]. Returns `true` strictly on first unlock.
func record_milestone(id: String, meta: Dictionary = {}) -> bool:
	var clean_id: String = id.strip_edges()
	if clean_id == "" or entries.has(clean_id):
		return false
	var now_unix: int = int(Time.get_unix_time_from_system())
	entries[clean_id] = {
		"id": clean_id,
		"unlocked": true,
		"unlocked_unix": now_unix,
		"meta": meta.duplicate(true),
	}
	return true


## Returns `true` if milestone [param id] has been unlocked.
func is_unlocked(id: String) -> bool:
	var clean_id: String = id.strip_edges()
	return clean_id != "" and entries.has(clean_id)


## Returns a deep copy of the stored entry for [param id], or `{}` if not unlocked.
func get_entry(id: String) -> Dictionary:
	var clean_id: String = id.strip_edges()
	if clean_id == "" or not entries.has(clean_id):
		return {}
	return (entries[clean_id] as Dictionary).duplicate(true)


## Returns a deterministically ordered deep copy of all unlocked journal entries.
func list_entries() -> Array:
	var out: Array = []
	for key in entries:
		var v: Variant = entries[key]
		if v is Dictionary:
			out.append((v as Dictionary).duplicate(true))
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a.get("unlocked_unix", 0))
			var tb: int = int(b.get("unlocked_unix", 0))
			if ta != tb:
				return ta < tb
			return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


## Returns the full milestone catalog annotated with current unlock status and entry copy.
func list_catalog() -> Array:
	var out: Array = []
	for raw_def in MILESTONE_CATALOG:
		var d: Dictionary = (raw_def as Dictionary).duplicate(true)
		var mid: String = str(d.get("id", ""))
		var unlocked: bool = entries.has(mid)
		d["unlocked"] = unlocked
		d["entry"] = (entries[mid] as Dictionary).duplicate(true) if unlocked else {}
		out.append(d)
	return out


## Returns the number of unlocked milestones in the journal.
func unlocked_count() -> int:
	return entries.size()


## Clears all in-memory journal entries and notices (does not delete any file until saved).
func reset() -> void:
	entries = {}
	load_notice = ""
	backup_path = ""


## Returns [member load_notice] and clears it so a quarantine/path warning shows only once.
func take_notice() -> String:
	var msg: String = load_notice
	load_notice = ""
	return msg


## Loads from [member path] (resets in-memory state first; no-op I/O when [member path] is empty).
func load_file() -> void:
	entries = {}
	load_notice = ""
	backup_path = ""
	if path == "":
		return
	var res: Dictionary = _AtomicFileStore.read_text(path, _file_ops, MAX_READ_BYTES)
	var status: String = str(res.get("status", "missing"))
	if status == "missing":
		return
	if status == "is_dir":
		load_notice = "Observer journal path '%s' is a directory; started with an empty journal." % path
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
	var d: Dictionary = json.data as Dictionary
	var raw_entries: Dictionary = Dictionary(d.get("entries", {}))
	for k in raw_entries:
		var clean_id: String = str(k).strip_edges()
		if clean_id == "":
			continue
		var ev: Dictionary = (raw_entries[k] as Dictionary).duplicate(true)
		ev["id"] = clean_id
		ev["unlocked"] = true
		ev["unlocked_unix"] = int(ev.get("unlocked_unix", 0))
		if not (ev.get("meta") is Dictionary):
			ev["meta"] = {}
		entries[clean_id] = ev


## Writes to [param target_path] (or [member path] when empty) atomically via `<dst>.swap` backup-swap.
func save_to(target_path: String = "") -> bool:
	var dst: String = target_path.strip_edges() if target_path.strip_edges() != "" else path
	if dst == "":
		return true
	var payload: String = JSON.stringify({"schema_version": SCHEMA_VERSION, "entries": entries}, "  ")
	return _AtomicFileStore.write_text(dst, payload, _file_ops) == OK


## Alias for [method save_to] using [member path].
func save() -> bool:
	return save_to("")


static func _is_valid_payload(d: Dictionary) -> bool:
	if not d.has("schema_version"):
		return false
	if not _DataRegistry.is_json_int(d["schema_version"]) or int(d["schema_version"]) != SCHEMA_VERSION:
		return false
	if d.has("entries"):
		if typeof(d["entries"]) != TYPE_DICTIONARY:
			return false
		for entry_val in Dictionary(d["entries"]).values():
			if typeof(entry_val) != TYPE_DICTIONARY:
				return false
			var ed: Dictionary = entry_val as Dictionary
			if ed.has("meta") and typeof(ed["meta"]) != TYPE_DICTIONARY:
				return false
	return true


func _quarantine_corrupt(reason: String, src_abs: String = "") -> void:
	entries = {}
	backup_path = _AtomicFileStore.quarantine_corrupt(path, src_abs, _file_ops, MAX_READ_BYTES)
	if backup_path != "":
		load_notice = (
			"Observer journal file %s; started with an empty journal and saved a backup at %s."
			% [reason, backup_path]
		)
	else:
		load_notice = "Observer journal file %s; started with an empty journal." % reason
