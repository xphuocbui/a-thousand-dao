class_name SaveStore
extends RefCounted
## Reads, writes, lists, and deletes opaque JSON save documents under a root directory
## (default `user://saves`). Foundation layer: zero gameplay or UI dependencies (ADR-0011).
##
## Uses the uniform Windows-safe `<dst>.swap` backup-swap write protocol via [AtomicFileStore],
## enforces canonical slot-stem validation via [TextNorm.safe_slot_stem], caps reads at
## [constant MAX_READ_BYTES] (`64 MiB`), and serializes exclusively with `full_precision = true`.
##
## Usage:
## [codeblock]
## var store := SaveStore.new("user://saves")
## store.write("slot1", {"hello": 1})
## var doc: Variant = store.read("slot1")
## store.delete("slot1")
## [/codeblock]

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _TextNorm := preload("res://src/core/text_norm.gd")

## Hard defensive read cap (`64 MiB`) checked before calling `get_as_text()` or `JSON.parse()`.
const MAX_READ_BYTES: int = 67108864

## Directory that holds the save files.
var root: String = "user://saves"

var _file_ops: RefCounted = null


func _init(root_dir: String = "user://saves", file_ops: RefCounted = null) -> void:
	root = root_dir
	_file_ops = file_ops


## Canonicalizes [param slot] through [method TextNorm.safe_slot_stem] (UTF-8 NFC, Vietnamese
## diacritic folding, ASCII control-char stripping, `<= 64` UTF-8 bytes, Windows DOS reserved
## device-name prefixing).
static func normalize_slot(slot: String) -> String:
	return _TextNorm.safe_slot_stem(slot)


## Writes [param data] as compact, unsorted-key, full-precision JSON (`full_precision = true`)
## to `<root>/<canonical_slot>.json` via the Windows-safe `<dst>.swap` backup-swap protocol.
## Returns [constant OK] or a Godot [enum Error].
func write(slot: String, data: Variant) -> int:
	var payload: String = JSON.stringify(data, "", false, true)
	return _AtomicFileStore.write_text(_path(slot), payload, _file_ops)


## Reads `<root>/<canonical_slot>.json` with orphan `<dst>.swap` recovery and [constant MAX_READ_BYTES]
## defensive cap. Returns parsed JSON data or `null` if missing, oversized, a directory, or corrupt
## (leaving corrupt files untouched on disk).
func read(slot: String) -> Variant:
	var res: Dictionary = _AtomicFileStore.read_text(_path(slot), _file_ops, MAX_READ_BYTES)
	if str(res.get("status", "")) != "ok":
		return null
	var json := JSON.new()
	if json.parse(str(res.get("text", ""))) != OK:
		return null
	return json.data


## Lists slot names that exist under [member root]. Enumerates `.json` files and surfaces/recovers
## orphaned `<slot>.json.swap` files when `<slot>.json` is absent so interrupted saves never vanish.
func list_slots() -> PackedStringArray:
	var out := PackedStringArray()
	var ops: RefCounted = _AtomicFileStore.resolve_ops(_file_ops)
	var abs_root: String = ops.globalize_path(root)
	if not ops.dir_exists(abs_root):
		return out
	var files: PackedStringArray = ops.get_files_at(abs_root)
	var seen: Dictionary = {}
	for f in files:
		if f.ends_with(".json"):
			var stem: String = f.substr(0, f.length() - 5)
			if stem != "" and not seen.has(stem):
				seen[stem] = true
				out.append(stem)
	for f in files:
		if f.ends_with(".json.swap"):
			var stem: String = f.substr(0, f.length() - 10)
			if stem != "" and not seen.has(stem):
				var abs_swap: String = abs_root.path_join(f)
				var abs_dst: String = abs_root.path_join(stem + ".json")
				if not ops.dir_exists(abs_dst) and not ops.file_exists(abs_dst):
					ops.rename(abs_swap, abs_dst)
				seen[stem] = true
				out.append(stem)
	return out


## Deletes `<root>/<canonical_slot>.json` and any orphaned `<root>/<canonical_slot>.json.swap`.
## Rejects empty/dot-only/degenerate inputs with [constant ERR_INVALID_PARAMETER] (never falling
## back to `"save.json"`) and refuses directory targets with [constant ERR_FILE_CANT_WRITE].
func delete(slot: String) -> int:
	if not _has_alnum_stem(slot):
		return ERR_INVALID_PARAMETER
	var ops: RefCounted = _AtomicFileStore.resolve_ops(_file_ops)
	var abs_dst: String = ops.globalize_path(_path(slot))
	var abs_swap: String = abs_dst + ".swap"
	if ops.dir_exists(abs_dst) or ops.dir_exists(abs_swap):
		return ERR_FILE_CANT_WRITE
	var first_err: int = OK
	if ops.file_exists(abs_dst):
		var err_dst: int = ops.remove(abs_dst)
		if err_dst != OK:
			first_err = err_dst
	if ops.file_exists(abs_swap):
		var err_swap: int = ops.remove(abs_swap)
		if err_swap != OK and first_err == OK:
			first_err = err_swap
	return first_err


## Absolute (globalized) path of a slot, for local display only.
func describe_path(slot: String) -> String:
	var ops: RefCounted = _AtomicFileStore.resolve_ops(_file_ops)
	return ops.globalize_path(_path(slot))


func _path(slot: String) -> String:
	return root.path_join(normalize_slot(slot) + ".json")


static func _has_alnum_stem(slot: String) -> bool:
	var folded: String = _TextNorm.fold(slot)
	for i in folded.length():
		var cp: int = folded.unicode_at(i)
		if (cp >= 0x61 and cp <= 0x7A) or (cp >= 0x30 and cp <= 0x39) or cp >= 0x80:
			return true
	return false
