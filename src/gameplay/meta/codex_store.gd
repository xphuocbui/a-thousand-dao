class_name CodexStore
extends RefCounted
## Profile-level persistent JSON store for the Codex (Thiên Thư), shared across all
## playthroughs and never rolled back by loading an older save. Design:
## design/gdd/codex-karmic-carryover.md (Rules 7, 9, 11; Edge Cases; AC-CK-12, 15, 16)
## and ADR-0011 Sections 2 & 5.
##
## With an empty [member path] (the default), the store lives strictly in memory and
## performs zero external I/O (used by unit tests and scripted runs). When given a path
## such as `"user://codex.json"`, writes are persisted atomically via the Windows-safe
## `<dst>.swap` backup-swap protocol, orphan `.swap` files are recovered on load, and
## unreadable regular files are quarantined to `<dst>.corrupt.<ts>.bak` with a one-time notice.
##
## Usage:
## [codeblock]
## var store := CodexStore.new("user://codex.json")
## var notice: String = store.take_notice()
## var r: Dictionary = store.promote("recipes", "tu_khi_dan", CodexStore.LEVEL_KNOWN, {"year": 1205, "life": "Lâm"})
## [/codeblock]

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _DataRegistry := preload("res://src/core/data/data_registry.gd")

const SCHEMA_VERSION := 1
## Hard defensive read cap (`16 MiB`) checked before calling `get_as_text()` or `JSON.parse()`.
const MAX_READ_BYTES: int = 16777216
const LEVEL_NONE := ""
const LEVEL_SEEN := "seen"
const LEVEL_KNOWN := "known"
const BOOK_RECIPES := "recipes"

## Path of the JSON file, or "" for pure in-memory storage.
var path: String = ""
## Book id -> {entry_id: {level, first_year, first_life, known_year?, known_life?, fates?}}.
var books: Dictionary = {}
## Chronicle records of ended lives, in chronological order (each carries `playthrough_id`).
var lives: Array = []
## One-time player-facing notice set when a corrupt file is backed up (cleared by [method take_notice]).
var load_notice: String = ""
## Path of the backup file created when a corrupt Codex file was quarantined ("" when none).
var backup_path: String = ""

var _file_ops: RefCounted = null


func _init(file_path: String = "", file_ops: RefCounted = null) -> void:
	path = file_path
	_file_ops = file_ops
	load_file()


## Loads from [member path] (no-op in memory or when the file does not exist).
## Refuses directory paths cleanly without modifying them, recovers orphaned `<path>.swap`
## backups, and quarantines unreadable or structurally invalid regular files to
## `<path>.corrupt.<ts>.bak` with a one-time notice (AC-CK-16, AC-SL-25a).
func load_file() -> void:
	books = {}
	lives = []
	load_notice = ""
	backup_path = ""
	if path == "":
		return
	var res: Dictionary = _AtomicFileStore.read_text(path, _file_ops, MAX_READ_BYTES)
	var status: String = str(res.get("status", "missing"))
	if status == "missing":
		return
	if status == "is_dir":
		load_notice = "Codex path '%s' is a directory; started with an empty Codex." % path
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
	books = Dictionary(d.get("books", {})).duplicate(true)
	lives = Array(d.get("lives", [])).duplicate(true)


## Writes the Codex atomically to [member path] via the Windows-safe `<dst>.swap` backup-swap
## protocol. Returns true in memory mode without touching the filesystem, or false on failure.
func save() -> bool:
	if path == "":
		return true
	var payload: String = JSON.stringify({
		"schema_version": SCHEMA_VERSION,
		"books": books,
		"lives": lives,
	}, "  ")
	return _AtomicFileStore.write_text(path, payload, _file_ops) == OK


## Returns the discovery level of [param entry_id] in [param book]: "", "seen", or "known".
func level_of(book: String, entry_id: String) -> String:
	var rec: Dictionary = Dictionary(books.get(book, {})).get(entry_id, {})
	return str(rec.get("level", LEVEL_NONE))


## Returns a copy of the stored entry record for [param entry_id] in [param book], or {}.
func entry(book: String, entry_id: String) -> Dictionary:
	var rec: Dictionary = Dictionary(books.get(book, {})).get(entry_id, {})
	return rec.duplicate(true)


## Returns a copy of the entry dictionary (`entry_id -> record`) for [param book].
func entries_in(book: String) -> Dictionary:
	return Dictionary(books.get(book, {})).duplicate(true)


## Total number of recorded knowledge entries across all non-Lives books.
func total_entries() -> int:
	var total: int = 0
	for book_id in books:
		if str(book_id) == "lives":
			continue
		if typeof(books[book_id]) == TYPE_DICTIONARY:
			total += Dictionary(books[book_id]).size()
	return total


## Counts entries in [param book]: `{seen, known, total}` (`seen` counts seen-only entries).
func count_book(book: String) -> Dictionary:
	if book == "lives":
		var n: int = lives.size()
		return {"seen": 0, "known": n, "total": n}
	var seen_only: int = 0
	var known_n: int = 0
	for rec in Dictionary(books.get(book, {})).values():
		var lv: String = str(Dictionary(rec).get("level", LEVEL_NONE))
		if lv == LEVEL_KNOWN:
			known_n += 1
		elif lv == LEVEL_SEEN:
			seen_only += 1
	return {"seen": seen_only, "known": known_n, "total": seen_only + known_n}


## Promotes [param entry_id] in [param book] to [param target_level] ("seen" or "known").
## Entries never downgrade (known stays known; seen stays seen or rises to known).
## Persists immediately on change and returns `{changed, newly_known, saved}`.
func promote(book: String, entry_id: String, target_level: String, info: Dictionary = {}) -> Dictionary:
	if book == "" or entry_id == "" or (target_level != LEVEL_SEEN and target_level != LEVEL_KNOWN):
		return {"changed": false, "newly_known": false, "saved": true}
	var cur_level: String = level_of(book, entry_id)
	var cur_rank: int = _level_rank(cur_level)
	var new_rank: int = _level_rank(target_level)
	if new_rank <= cur_rank:
		return {"changed": false, "newly_known": false, "saved": true}
	if not books.has(book) or typeof(books[book]) != TYPE_DICTIONARY:
		books[book] = {}
	var rec: Dictionary = Dictionary(books[book].get(entry_id, {})).duplicate(true)
	rec["level"] = target_level
	if not rec.has("first_year"):
		rec["first_year"] = int(info.get("year", 0))
	if not rec.has("first_life"):
		rec["first_life"] = str(info.get("life", ""))
	if target_level == LEVEL_KNOWN:
		rec["known_year"] = int(info.get("year", 0))
		rec["known_life"] = str(info.get("life", ""))
	books[book][entry_id] = rec
	var saved: bool = save()
	return {
		"changed": true,
		"newly_known": target_level == LEVEL_KNOWN and cur_rank < 2,
		"saved": saved,
	}


## Appends a past-life fate record for a fixed-cast member [param cast_key] and saves.
func add_cast_fate(cast_key: String, fate_entry: Dictionary) -> bool:
	if cast_key == "":
		return false
	if not books.has("cast") or typeof(books["cast"]) != TYPE_DICTIONARY:
		books["cast"] = {}
	var rec: Dictionary = Dictionary(books["cast"].get(cast_key, {})).duplicate(true)
	if str(rec.get("level", LEVEL_NONE)) == LEVEL_NONE:
		rec["level"] = LEVEL_SEEN
		rec["first_year"] = int(fate_entry.get("year", 0))
		rec["first_life"] = str(fate_entry.get("life", ""))
	var fates: Array = Array(rec.get("fates", [])).duplicate(true)
	fates.append(fate_entry.duplicate(true))
	rec["fates"] = fates
	books["cast"][cast_key] = rec
	return save()


## Appends an ended life record to [member lives] and saves immediately.
func add_life(life_rec: Dictionary) -> bool:
	lives.append(life_rec.duplicate(true))
	return save()


## Records a discovered repeatable artifact blueprint [param named_id] in the profile Codex
## ([constant BOOK_RECIPES] / Đan & Khí Phương book) at [constant LEVEL_KNOWN], strictly outside save slots.
func record_blueprint(named_id: String, info: Dictionary = {}) -> Dictionary:
	return promote(BOOK_RECIPES, named_id, LEVEL_KNOWN, info)


## True if repeatable artifact blueprint [param named_id] is recorded as known in the profile Codex.
func has_blueprint(named_id: String) -> bool:
	return level_of(BOOK_RECIPES, named_id) == LEVEL_KNOWN


## True if any recorded life in [member lives] belongs to [param playthrough_id] (Rule 11).
func has_life_for_playthrough(playthrough_id: String) -> bool:
	if playthrough_id == "":
		return false
	for l in lives:
		if typeof(l) == TYPE_DICTIONARY and str(l.get("playthrough_id", "")) == playthrough_id:
			return true
	return false


## Returns [member load_notice] and clears it so a corruption warning shows only once (AC-CK-16).
func take_notice() -> String:
	var msg: String = load_notice
	load_notice = ""
	return msg


static func _level_rank(lv: String) -> int:
	if lv == LEVEL_KNOWN:
		return 2
	if lv == LEVEL_SEEN:
		return 1
	return 0


static func _is_valid_payload(d: Dictionary) -> bool:
	if not d.has("schema_version"):
		return false
	if not _DataRegistry.is_json_int(d["schema_version"]) or int(d["schema_version"]) != SCHEMA_VERSION:
		return false
	if d.has("books"):
		if typeof(d["books"]) != TYPE_DICTIONARY:
			return false
		for book_val in Dictionary(d["books"]).values():
			if typeof(book_val) != TYPE_DICTIONARY:
				return false
			for entry_val in Dictionary(book_val).values():
				if typeof(entry_val) != TYPE_DICTIONARY:
					return false
	if d.has("lives"):
		if typeof(d["lives"]) != TYPE_ARRAY:
			return false
		for life_val in Array(d["lives"]):
			if typeof(life_val) != TYPE_DICTIONARY:
				return false
	return true


func _quarantine_corrupt(reason: String, src_abs: String = "") -> void:
	books = {}
	lives = []
	backup_path = _AtomicFileStore.quarantine_corrupt(path, src_abs, _file_ops, MAX_READ_BYTES)
	if backup_path != "":
		load_notice = "Codex file %s; started with an empty Codex and saved a backup at %s." % [reason, backup_path]
	else:
		load_notice = "Codex file %s; started with an empty Codex." % reason
