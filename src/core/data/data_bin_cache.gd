class_name DataBinCache
extends RefCounted
## Content-hashed, Zstd-compressed, atomic binary cache for [DataRegistry], [Loc] `.po` catalogs,
## and cross-process world/grid caches (`user://cache/*.bin`).

## Cache root under Godot's `user://` directory.
const CACHE_DIR := "user://cache"
## 8-byte ASCII magic identifying a binary Zstd Variant cache file.
const MAGIC := "TTDBIN01"
## Fixed header length: 8B magic + 4B version + 4B raw_size + 4B comp_size + 8B sha256 prefix.
const HEADER_SIZE := 28
## Hard allocation cap (256 MiB) preventing corrupt headers from triggering OOM on decompress.
const MAX_RAW_BYTES := 268435456
## Bump whenever [DataRegistry] cache semantics change.
const REGISTRY_SCHEMA_VERSION := 1
## Files modified within this many seconds also mix SHA-256 into their fingerprint to prevent
## same-second same-size overwrite collisions (e.g. rapid edits or unit tests).
const _RECENT_MTIME_WINDOW_SEC := 2
## Maximum cached `.po`/`.mo` [Translation] entries kept in-process.
const _MAX_PO_CACHE_ENTRIES := 32
## Minimum file age (seconds) before pruning may remove an older cache entry (parallel-worker safe).
const _PRUNE_GRACE_SEC := 60

static var _tmp_seq: int = 0
static var _po_cache: Dictionary = {}
static var _po_cache_order: Array[String] = []
static var _godot_ver_sig: String = ""
static var _cache_dir_override: String = ""


## Returns true when `TTD_DISABLE_DATA_CACHE` disables binary/static data caching.
static func is_disabled() -> bool:
	var raw: String = OS.get_environment("TTD_DISABLE_DATA_CACHE").strip_edges().to_lower()
	return raw == "1" or raw == "true" or raw == "yes"


## Overrides the binary cache directory path (for isolated tests); pass `""` to restore [constant CACHE_DIR].
static func set_cache_dir_override(dir_path: String) -> void:
	_cache_dir_override = dir_path


## Clears any active cache directory override, restoring [constant CACHE_DIR].
static func clear_cache_dir_override() -> void:
	_cache_dir_override = ""


## Returns the globalized OS path to the binary cache directory (or the active override when set).
static func cache_dir() -> String:
	return ProjectSettings.globalize_path(_cache_dir_override if not _cache_dir_override.is_empty() else CACHE_DIR)


## Returns a stable Godot engine version signature string for cache keys.
static func godot_version_sig() -> String:
	if _godot_ver_sig.is_empty():
		var vi: Dictionary = Engine.get_version_info()
		_godot_ver_sig = "%s|%d.%d.%d.%s" % [
			str(vi.get("string", "")),
			int(vi.get("major", 0)),
			int(vi.get("minor", 0)),
			int(vi.get("patch", 0)),
			str(vi.get("status", "")),
		]
	return _godot_ver_sig


## Returns a fast content fingerprint for [param path]: `size|mtime` (plus `|sha256` when `mtime <= 0`
## or modified within the last 2 seconds so same-second edits invalidate immediately).
static func file_fingerprint(path: String, now_sec: int = -1) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return "missing"
	var fsize: int = _file_size(path)
	if fsize < 0:
		return "missing"
	var mtime: int = FileAccess.get_modified_time(path)
	var cur_sec: int = now_sec if now_sec >= 0 else int(Time.get_unix_time_from_system())
	if mtime <= 0 or (cur_sec - mtime) <= _RECENT_MTIME_WINDOW_SEC:
		return "%d|%d|%s" % [fsize, mtime, FileAccess.get_sha256(path)]
	return "%d|%d" % [fsize, mtime]


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	var sz: int = f.get_length()
	f.close()
	return sz


## Computes a content-addressed SHA-256 prefix over sorted JSON filenames, sizes, mtimes,
## schema version, and Godot version for [param dir_path].
static func fingerprint_dir(dir_path: String, sorted_json_names: Array[String]) -> String:
	var now_sec: int = int(Time.get_unix_time_from_system())
	var parts := PackedStringArray()
	parts.append("reg_v%d" % REGISTRY_SCHEMA_VERSION)
	parts.append(godot_version_sig())
	parts.append(ProjectSettings.globalize_path(dir_path))
	for file_name in sorted_json_names:
		var path: String = dir_path.path_join(file_name)
		parts.append("%s=%s" % [file_name, file_fingerprint(path, now_sec)])
	return "\n".join(parts).sha256_text().substr(0, 24)


## Computes the directory fingerprint for [param dir_path] (default `res://assets/data`).
static func fingerprint_res_data(dir_path: String = "res://assets/data") -> String:
	var names: PackedStringArray = DirAccess.get_files_at(dir_path)
	if names.is_empty():
		return ""
	var json_names: Array[String] = []
	for n in names:
		if n.ends_with(".json"):
			json_names.append(n)
	if json_names.is_empty():
		return ""
	json_names.sort()
	return fingerprint_dir(dir_path, json_names)


## Returns the absolute disk cache path for a [DataRegistry] [param fingerprint].
static func registry_cache_path(fingerprint: String) -> String:
	return cache_dir().path_join("data_registry_%s.bin" % fingerprint)


## Loads a cached [DataRegistry] file dictionary for [param fingerprint], or returns `null` on miss/corruption.
static func try_load_registry(fingerprint: String) -> Variant:
	if fingerprint.is_empty() or is_disabled():
		return null
	var v: Variant = read_zstd_var(registry_cache_path(fingerprint), REGISTRY_SCHEMA_VERSION)
	return v if v is Dictionary else null


## Saves a validated [DataRegistry] file dictionary atomically for [param fingerprint].
static func save_registry(fingerprint: String, files: Dictionary) -> bool:
	if fingerprint.is_empty() or is_disabled():
		return false
	return write_zstd_var(
		registry_cache_path(fingerprint),
		files,
		REGISTRY_SCHEMA_VERSION,
		"data_registry_",
		16
	)


## Reads and validates a Zstd-compressed binary Variant cache file at [param abs_path].
## On corruption or mismatch, deletes the corrupt file and returns `null`.
static func read_zstd_var(abs_path: String, expected_version: int = 1) -> Variant:
	if abs_path.is_empty() or not FileAccess.file_exists(abs_path):
		return null
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return null
	var total_len: int = f.get_length()
	if total_len < HEADER_SIZE:
		f.close()
		DirAccess.remove_absolute(abs_path)
		return null
	var buf: PackedByteArray = f.get_buffer(total_len)
	f.close()
	if buf.size() < HEADER_SIZE:
		DirAccess.remove_absolute(abs_path)
		return null
	if buf.slice(0, 8).get_string_from_ascii() != MAGIC:
		DirAccess.remove_absolute(abs_path)
		return null
	var ver: int = buf.decode_u32(8)
	var raw_size: int = buf.decode_u32(12)
	var comp_size: int = buf.decode_u32(16)
	if ver != expected_version or raw_size <= 0 or raw_size > MAX_RAW_BYTES or comp_size <= 0:
		DirAccess.remove_absolute(abs_path)
		return null
	if HEADER_SIZE + comp_size != buf.size():
		DirAccess.remove_absolute(abs_path)
		return null
	var comp: PackedByteArray = buf.slice(HEADER_SIZE, HEADER_SIZE + comp_size)
	var expected_hash: PackedByteArray = buf.slice(20, 28)
	var actual_hash: PackedByteArray = _sha256_prefix8(comp)
	if actual_hash != expected_hash:
		DirAccess.remove_absolute(abs_path)
		return null
	var raw: PackedByteArray = comp.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		DirAccess.remove_absolute(abs_path)
		return null
	var decoded: Variant = bytes_to_var(raw)
	if decoded == null:
		DirAccess.remove_absolute(abs_path)
		return null
	return decoded


## Atomically writes [param value] as a Zstd-compressed binary Variant cache file at [param abs_path]
## via `<abs_path>.tmp.<pid>.<usec>.<seq>` + rename so parallel workers never observe partial files.
static func write_zstd_var(
	abs_path: String,
	value: Variant,
	format_version: int = 1,
	prune_prefix: String = "",
	max_files: int = 24
) -> bool:
	if abs_path.is_empty():
		return false
	var parent_dir: String = abs_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		var mk_err: int = DirAccess.make_dir_recursive_absolute(parent_dir)
		if mk_err != OK and not DirAccess.dir_exists_absolute(parent_dir):
			return false
	var raw: PackedByteArray = var_to_bytes(value)
	if raw.is_empty() or raw.size() > MAX_RAW_BYTES:
		return false
	var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
	if comp.is_empty():
		return false
	var header := PackedByteArray()
	header.resize(HEADER_SIZE)
	var magic_bytes: PackedByteArray = MAGIC.to_ascii_buffer()
	for i in 8:
		header[i] = magic_bytes[i]
	header.encode_u32(8, format_version)
	header.encode_u32(12, raw.size())
	header.encode_u32(16, comp.size())
	var hash8: PackedByteArray = _sha256_prefix8(comp)
	for i in 8:
		header[20 + i] = hash8[i]

	_tmp_seq += 1
	var tmp_path: String = "%s.tmp.%d.%d.%d" % [abs_path, OS.get_process_id(), Time.get_ticks_usec(), _tmp_seq]
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return false
	var ok_h: bool = f.store_buffer(header)
	var ok_c: bool = ok_h and f.store_buffer(comp)
	f.flush()
	var ferr: int = f.get_error()
	f.close()
	if not ok_c or ferr != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		return false
	var ren_err: int = DirAccess.rename_absolute(tmp_path, abs_path)
	if ren_err != OK:
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_path)
		# Another parallel worker may have published the identical content-addressed file first.
		return FileAccess.file_exists(abs_path)
	if not prune_prefix.is_empty() and max_files > 0:
		_prune_old_entries(parent_dir, prune_prefix, abs_path.get_file(), max_files)
	return true


static func _sha256_prefix8(data: PackedByteArray) -> PackedByteArray:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(data)
	return hc.finish().slice(0, 8)


static func _prune_old_entries(dir_path: String, prefix: String, keep_name: String, max_files: int) -> void:
	var files: PackedStringArray = DirAccess.get_files_at(dir_path)
	var now_sec: int = int(Time.get_unix_time_from_system())
	var candidates: Array = []
	for name in files:
		if name.contains(".tmp."):
			var tp: String = dir_path.path_join(name)
			if now_sec - FileAccess.get_modified_time(tp) > 300:
				DirAccess.remove_absolute(tp)
			continue
		if not name.begins_with(prefix) or not name.ends_with(".bin"):
			continue
		var full_p: String = dir_path.path_join(name)
		candidates.append([FileAccess.get_modified_time(full_p), name, full_p])
	if candidates.size() <= max_files:
		return
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var to_remove: int = candidates.size() - max_files
	for entry in candidates:
		if to_remove <= 0:
			break
		var name: String = str(entry[1])
		var mtime: int = int(entry[0])
		if name == keep_name or (now_sec - mtime) < _PRUNE_GRACE_SEC:
			continue
		DirAccess.remove_absolute(str(entry[2]))
		to_remove -= 1


## Process-wide lossless `.po`/`.mo` [Translation] cache keyed on `(path, locale_code, size, mtime)`.
## Returns the shared read-only [Translation] resource, or `null` if [param path] fails to load.
static func load_translation_cached(path: String, locale_code: String) -> Translation:
	if path.is_empty():
		return null
	if is_disabled():
		return _load_translation_uncached(path, locale_code)
	var fp: String = file_fingerprint(path)
	var key: String = "%s|%s|%s" % [ProjectSettings.globalize_path(path), locale_code, fp]
	if _po_cache.has(key):
		return _po_cache[key] as Translation
	var tr_res: Translation = _load_translation_uncached(path, locale_code)
	if tr_res == null:
		return null
	if _po_cache_order.size() >= _MAX_PO_CACHE_ENTRIES:
		_po_cache.erase(_po_cache_order.pop_front())
	_po_cache[key] = tr_res
	_po_cache_order.append(key)
	return tr_res


static func _load_translation_uncached(path: String, locale_code: String) -> Translation:
	var loaded: Resource = ResourceLoader.load(path, "Translation", ResourceLoader.CACHE_MODE_IGNORE)
	if not (loaded is Translation):
		return null
	var tr_res: Translation = loaded as Translation
	if tr_res.locale.is_empty():
		tr_res.locale = locale_code
	return tr_res


## Clears the in-process `.po`/`.mo` [Translation] cache (for unit tests).
static func clear_translation_cache() -> void:
	_po_cache.clear()
	_po_cache_order.clear()
