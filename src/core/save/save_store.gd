class_name SaveStore
extends RefCounted
## Reads, writes, lists, and deletes opaque JSON save documents under a root directory

const _AtomicFileStore := preload("res://src/core/save/atomic_file_store.gd")
const _TextNorm := preload("res://src/core/text_norm.gd")

## Hard defensive cap (`64 MiB`) on raw on-disk file size checked BEFORE calling `get_buffer()`,
## `get_as_text()`, or `decompress_dynamic()`.
const MAX_COMPRESSED_READ_BYTES: int = 67108864
## Hard defensive cap (`256 MiB`) on decompressed UTF-8 JSON payload size passed to
## `PackedByteArray.decompress_dynamic()` (FP-09 / TR-08). Allows long multi-century saves
## (which compress ~7-8x with gzip) to load safely well beyond the 64 MiB raw-file cap.
const MAX_DECOMPRESSED_READ_BYTES: int = 268435456
## Write-side warning threshold (`128 MiB`, 50% of [constant MAX_DECOMPRESSED_READ_BYTES]).
## Crossing this threshold emits a warning on write so save growth is surfaced early.
const WRITE_WARN_DECOMPRESSED_BYTES: int = 134217728
## Backward-compatible alias for [constant MAX_COMPRESSED_READ_BYTES] (`64 MiB`).
const MAX_READ_BYTES: int = MAX_COMPRESSED_READ_BYTES
## Minimum UTF-8 payload byte size (`1024 B`) for transparent gzip compression on write.
## Tiny payloads (such as `meta/<slot>.json` sidecars) remain plain UTF-8 JSON because RFC 1952
## framing overhead outweighs any savings.
const GZIP_MIN_BYTES: int = 1024
## RFC 1952 gzip header magic bytes (`0x1F 0x8B`).
const GZIP_MAGIC_0: int = 0x1F
const GZIP_MAGIC_1: int = 0x8B

## Directory that holds the save files.
var root: String = "user://saves"
## When true (default), payloads at or above [constant GZIP_MIN_BYTES] are written transparently as
## gzip-compressed JSON while [method read] accepts both gzip and legacy plain-text UTF-8 JSON.
var compress_saves: bool = true
## Per-instance raw on-disk file read cap in bytes (defaults to [constant MAX_COMPRESSED_READ_BYTES]).
var max_compressed_read_bytes: int = MAX_COMPRESSED_READ_BYTES
## Per-instance decompressed gzip payload read cap in bytes (defaults to [constant MAX_DECOMPRESSED_READ_BYTES]).
var max_decompressed_read_bytes: int = MAX_DECOMPRESSED_READ_BYTES
## Per-instance write-side warning threshold in bytes (defaults to [constant WRITE_WARN_DECOMPRESSED_BYTES]).
var write_warn_decompressed_bytes: int = WRITE_WARN_DECOMPRESSED_BYTES
## Telemetry recorded by the most recent [method write] call.
var last_write_uncompressed_bytes: int = 0
var last_write_stored_bytes: int = 0
var last_write_size_warning: String = ""

var _file_ops: RefCounted = null


func _init(root_dir: String = "user://saves", file_ops: RefCounted = null) -> void:
	root = root_dir
	_file_ops = file_ops


## Canonicalizes [param slot] through [method TextNorm.safe_slot_stem] (UTF-8 NFC, Vietnamese
static func normalize_slot(slot: String) -> String:
	return _TextNorm.safe_slot_stem(slot)


## True if [param bytes] starts with the RFC 1952 gzip magic header (`0x1F 0x8B`).
static func is_gzip_bytes(bytes: PackedByteArray) -> bool:
	return bytes.size() >= 2 and bytes[0] == GZIP_MAGIC_0 and bytes[1] == GZIP_MAGIC_1


## Writes [param data] as compact, unsorted-key, full-precision JSON (`full_precision = true`).
## Payloads at or above [constant GZIP_MIN_BYTES] are transparently gzip-compressed using the same
## Windows-safe `<dst>.tmp` -> `<dst>.swap` atomic backup-swap protocol as [AtomicFileStore].
## Emits a warning if the uncompressed UTF-8 payload exceeds [member write_warn_decompressed_bytes]
## (default 50% of [constant MAX_DECOMPRESSED_READ_BYTES], i.e. 128 MiB).
func write(slot: String, data: Variant) -> int:
	var payload: String = JSON.stringify(data, "", false, true)
	var utf8: PackedByteArray = payload.to_utf8_buffer()
	last_write_uncompressed_bytes = utf8.size()
	last_write_stored_bytes = utf8.size()
	last_write_size_warning = ""
	if max_decompressed_read_bytes > 0 and utf8.size() > max_decompressed_read_bytes:
		last_write_size_warning = (
			"SaveStore.write('%s'): uncompressed payload %d bytes (%.1f MiB) exceeds MAX_DECOMPRESSED_READ_BYTES (%d bytes / %.1f MiB); save may fail to reload."
			% [
				slot,
				utf8.size(),
				float(utf8.size()) / 1048576.0,
				max_decompressed_read_bytes,
				float(max_decompressed_read_bytes) / 1048576.0,
			]
		)
		push_warning(last_write_size_warning)
	elif write_warn_decompressed_bytes > 0 and utf8.size() > write_warn_decompressed_bytes:
		last_write_size_warning = (
			"SaveStore.write('%s'): uncompressed payload %d bytes (%.1f MiB) exceeds 50%% of MAX_DECOMPRESSED_READ_BYTES (%d bytes / %.1f MiB)."
			% [
				slot,
				utf8.size(),
				float(utf8.size()) / 1048576.0,
				max_decompressed_read_bytes,
				float(max_decompressed_read_bytes) / 1048576.0,
			]
		)
		push_warning(last_write_size_warning)
	if compress_saves and utf8.size() >= GZIP_MIN_BYTES:
		var gz: PackedByteArray = utf8.compress(FileAccess.COMPRESSION_GZIP)
		if not gz.is_empty():
			last_write_stored_bytes = gz.size()
			if max_compressed_read_bytes > 0 and gz.size() > max_compressed_read_bytes:
				last_write_size_warning = (
					"SaveStore.write('%s'): compressed payload %d bytes (%.1f MiB) exceeds MAX_COMPRESSED_READ_BYTES (%d bytes / %.1f MiB); save may fail to reload."
					% [
						slot,
						gz.size(),
						float(gz.size()) / 1048576.0,
						max_compressed_read_bytes,
						float(max_compressed_read_bytes) / 1048576.0,
					]
				)
				push_warning(last_write_size_warning)
			return _write_bytes_atomic(_path(slot), gz, _file_ops, payload)
	if max_compressed_read_bytes > 0 and utf8.size() > max_compressed_read_bytes:
		last_write_size_warning = (
			"SaveStore.write('%s'): uncompressed on-disk payload %d bytes (%.1f MiB) exceeds MAX_COMPRESSED_READ_BYTES (%d bytes / %.1f MiB); save may fail to reload."
			% [
				slot,
				utf8.size(),
				float(utf8.size()) / 1048576.0,
				max_compressed_read_bytes,
				float(max_compressed_read_bytes) / 1048576.0,
			]
		)
		push_warning(last_write_size_warning)
	return _AtomicFileStore.write_text(_path(slot), payload, _file_ops)


## Reads `<root>/<canonical_slot>.json` with orphan `<dst>.swap` recovery, split
## [constant MAX_COMPRESSED_READ_BYTES] / [constant MAX_DECOMPRESSED_READ_BYTES] enforcement,
## and transparent gzip (`0x1F 0x8B`) or legacy plain-text UTF-8 JSON auto-detection.
func read(slot: String) -> Variant:
	var res: Dictionary = _read_payload_text(
		_path(slot), _file_ops, max_compressed_read_bytes, max_decompressed_read_bytes
	)
	if str(res.get("status", "")) != "ok":
		return null
	var json := JSON.new()
	if json.parse(str(res.get("text", ""))) != OK:
		return null
	return json.data


## Lists slot names that exist under [member root]. Enumerates `.json` files and surfaces/recovers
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


## Writes raw [param payload] bytes to [param dst] using the same Windows-safe `<dst>.tmp` ->
## `<dst>.swap` backup-swap protocol and zero double-deletion invariant as [AtomicFileStore].
static func _write_bytes_atomic(
	dst: String, payload: PackedByteArray, file_ops: RefCounted = null, fallback_text: String = ""
) -> int:
	if dst == "":
		return ERR_INVALID_PARAMETER
	var ops: RefCounted = _AtomicFileStore.resolve_ops(file_ops)
	var abs_dst: String = ops.globalize_path(dst)
	if ops.dir_exists(abs_dst):
		return ERR_FILE_CANT_WRITE
	var parent_dir: String = abs_dst.get_base_dir()
	if parent_dir != "" and not ops.dir_exists(parent_dir):
		var mk_err: int = ops.make_dir_recursive(parent_dir)
		if mk_err != OK and not ops.dir_exists(parent_dir):
			return mk_err
	var abs_tmp: String = abs_dst + ".tmp"
	var abs_swap: String = abs_dst + ".swap"
	var f: Variant = ops.open_write(abs_tmp)
	if f == null:
		var open_err: int = ops.get_open_error()
		return open_err if open_err != OK else ERR_FILE_CANT_OPEN
	var wrote: bool = false
	if f is FileAccess or f.has_method("store_buffer"):
		wrote = f.store_buffer(payload)
	elif f.has_method("store_string") and fallback_text != "":
		wrote = f.store_string(fallback_text)
	else:
		f.close()
		if ops.file_exists(abs_tmp):
			ops.remove(abs_tmp)
		return ERR_FILE_CANT_WRITE
	var stage_err: int = OK
	if not wrote:
		stage_err = f.get_error()
		if stage_err == OK:
			stage_err = ERR_FILE_CANT_WRITE
	else:
		f.flush()
		stage_err = f.get_error()
	f.close()
	if stage_err != OK:
		if ops.file_exists(abs_tmp):
			ops.remove(abs_tmp)
		return stage_err
	var had_dst: bool = ops.file_exists(abs_dst)
	if had_dst:
		if ops.file_exists(abs_swap):
			var rm_swap_err: int = ops.remove(abs_swap)
			if rm_swap_err != OK:
				if ops.file_exists(abs_tmp):
					ops.remove(abs_tmp)
				return rm_swap_err
		var bak_err: int = ops.rename(abs_dst, abs_swap)
		if bak_err != OK:
			if ops.file_exists(abs_tmp):
				ops.remove(abs_tmp)
			return bak_err
	var commit_err: int = ops.rename(abs_tmp, abs_dst)
	if commit_err == OK:
		if ops.file_exists(abs_swap):
			ops.remove(abs_swap)
		return OK
	if had_dst and ops.file_exists(abs_swap) and not ops.file_exists(abs_dst):
		ops.rename(abs_swap, abs_dst)
	return commit_err


## Reads a save file from [param dst] with directory refusal, orphan `<dst>.swap` recovery,
## split [param max_bytes] (on-disk raw cap) and [param max_decompressed_bytes] (gzip output cap)
## enforcement, and transparent gzip (`0x1F 0x8B`) or plain UTF-8 decoding.
static func _read_payload_text(
	dst: String,
	file_ops: RefCounted = null,
	max_bytes: int = -1,
	max_decompressed_bytes: int = -1
) -> Dictionary:
	if dst == "":
		return {"status": "missing", "path": "", "text": "", "recovered_from_swap": false}
	var ops: RefCounted = _AtomicFileStore.resolve_ops(file_ops)
	var abs_dst: String = ops.globalize_path(dst)
	if ops.dir_exists(abs_dst):
		return {"status": "is_dir", "path": abs_dst, "text": "", "recovered_from_swap": false}
	var read_path: String = abs_dst
	var recovered: bool = false
	if not ops.file_exists(abs_dst):
		var abs_swap: String = abs_dst + ".swap"
		if ops.file_exists(abs_swap):
			var restore_err: int = ops.rename(abs_swap, abs_dst)
			recovered = true
			if restore_err == OK and ops.file_exists(abs_dst):
				read_path = abs_dst
			else:
				read_path = abs_swap
		else:
			return {"status": "missing", "path": abs_dst, "text": "", "recovered_from_swap": false}
	var f: Variant = ops.open_read(read_path)
	if f == null:
		return {"status": "open_error", "path": read_path, "text": "", "recovered_from_swap": recovered}
	var file_len: int = int(f.get_length())
	if max_bytes >= 0 and file_len > max_bytes:
		f.close()
		return {"status": "too_large", "path": read_path, "text": "", "recovered_from_swap": recovered}
	if not (f is FileAccess) and not f.has_method("get_buffer"):
		var mock_text: String = f.get_as_text()
		var mock_err: int = f.get_error()
		f.close()
		if mock_err != OK and mock_err != ERR_FILE_EOF:
			return {"status": "read_error", "path": read_path, "text": "", "recovered_from_swap": recovered}
		return {"status": "ok", "path": read_path, "text": mock_text, "recovered_from_swap": recovered}
	var raw: PackedByteArray = f.get_buffer(file_len) if file_len > 0 else PackedByteArray()
	var read_err: int = f.get_error()
	f.close()
	if read_err != OK and read_err != ERR_FILE_EOF:
		return {"status": "read_error", "path": read_path, "text": "", "recovered_from_swap": recovered}
	if is_gzip_bytes(raw):
		var cap: int = max_decompressed_bytes if max_decompressed_bytes >= 0 else MAX_DECOMPRESSED_READ_BYTES
		var plain: PackedByteArray = raw.decompress_dynamic(cap, FileAccess.COMPRESSION_GZIP)
		if plain.is_empty() or (cap >= 0 and plain.size() > cap):
			return {"status": "corrupt_gzip", "path": read_path, "text": "", "recovered_from_swap": recovered}
		return {"status": "ok", "path": read_path, "text": plain.get_string_from_utf8(), "recovered_from_swap": recovered}
	return {"status": "ok", "path": read_path, "text": raw.get_string_from_utf8(), "recovered_from_swap": recovered}
