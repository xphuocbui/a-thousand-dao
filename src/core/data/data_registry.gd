class_name DataRegistry
extends RefCounted
## Loads every JSON data file in a directory and serves them by file name (ADR-0012).

## Exact IEEE-754 64-bit float integer ceiling (2^53).
const MAX_EXACT_JSON_INT: int = 9007199254740992
const MAX_EXACT_JSON_FLOAT: float = 9007199254740992.0

## Human-readable load errors, empty when everything loaded.
var errors: PackedStringArray = PackedStringArray()

var _files: Dictionary = {}
var _frozen: bool = false
var _loaded_disk_dir: String = ""
var _mutated_in_memory: bool = false


## Returns true iff [param v] is a finite whole number (int or float) within [-2^53, 2^53].
static func is_json_int(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_INT:
		var i: int = int(v)
		return i >= -MAX_EXACT_JSON_INT and i <= MAX_EXACT_JSON_INT
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return not is_nan(f) and not is_inf(f) and absf(f) <= MAX_EXACT_JSON_FLOAT and floor(f) == f
	return false


## Recursively validates that [param v] contains only pure JSON-compatible Variant types
static func validate_json_value(v: Variant, path: String = "$") -> String:
	if _validate_json_fast(v):
		return ""
	return _validate_json_with_path(v, path)


static func _validate_json_fast(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_NIL or t == TYPE_BOOL or t == TYPE_INT or t == TYPE_FLOAT or t == TYPE_STRING:
		return true
	if t == TYPE_ARRAY:
		for item in v as Array:
			if not _validate_json_fast(item):
				return false
		return true
	if t == TYPE_DICTIONARY:
		var d: Dictionary = v as Dictionary
		for k in d:
			if typeof(k) != TYPE_STRING:
				return false
			if not _validate_json_fast(d[k]):
				return false
		return true
	return false


static func _validate_json_with_path(v: Variant, path: String) -> String:
	var t: int = typeof(v)
	match t:
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING:
			return ""
		TYPE_ARRAY:
			var arr: Array = v
			for i in arr.size():
				var err: String = _validate_json_with_path(arr[i], "%s[%d]" % [path, i])
				if err != "":
					return err
			return ""
		TYPE_DICTIONARY:
			var d: Dictionary = v
			for k in d:
				if typeof(k) != TYPE_STRING:
					return "%s: non-string dictionary key (%s)" % [path, type_string(typeof(k))]
				var child_path: String = "%s.%s" % [path, str(k)] if path != "" else str(k)
				var err: String = _validate_json_with_path(d[k], child_path)
				if err != "":
					return err
			return ""
		TYPE_OBJECT:
			var cls: String = v.get_class() if v != null else "Object"
			return "%s: non-JSON value (Object: %s)" % [path, cls]
		_:
			return "%s: non-JSON value (%s)" % [path, type_string(t)]


## Loads all top-level `*.json` files in [param dir_path] in deterministic sorted order.
func load_dir(dir_path: String) -> bool:
	if _frozen:
		push_error("DataRegistry: cannot load_dir('%s') on a frozen registry" % dir_path)
		return false
	errors.clear()
	_files.clear()
	_loaded_disk_dir = ""
	_mutated_in_memory = false
	var names: PackedStringArray = DirAccess.get_files_at(dir_path)
	if names.is_empty():
		errors.append("No files found in %s" % dir_path)
		return false
	var sorted: Array[String] = []
	for n in names:
		if n.ends_with(".json"):
			sorted.append(n)
	if sorted.is_empty():
		errors.append("No JSON files found in %s" % dir_path)
		return false
	sorted.sort()
	var cache_fp: String = ""
	if not DataBinCache.is_disabled():
		cache_fp = DataBinCache.fingerprint_dir(dir_path, sorted)
		var cached: Variant = DataBinCache.try_load_registry(cache_fp)
		if cached is Dictionary and (cached as Dictionary).size() == sorted.size():
			_files = cached as Dictionary
			_loaded_disk_dir = dir_path
			_mutated_in_memory = false
			return true
	for file_name in sorted:
		var path: String = dir_path.path_join(file_name)
		var err_before: int = errors.size()
		var parsed: Variant = load_json_file(path)
		if errors.size() > err_before:
			continue
		if typeof(parsed) != TYPE_DICTIONARY:
			errors.append("%s: top level must be an object" % path)
			continue
		var d: Dictionary = parsed
		if not d.has("schema_version") or not is_json_int(d["schema_version"]) or float(d["schema_version"]) < 1.0:
			errors.append("%s: missing or invalid schema_version (expected integer >= 1)" % path)
			continue
		var file_id: String = file_name.get_basename()
		if file_id == "provinces":
			if (
				not d.has("provinces_version")
				or not is_json_int(d["provinces_version"])
				or float(d["provinces_version"]) < 1.0
			):
				errors.append("%s: missing or invalid provinces_version (expected integer >= 1)" % path)
				continue
		elif file_id == "world_history":
			if (
				not d.has("world_data_version")
				or not is_json_int(d["world_data_version"])
				or float(d["world_data_version"]) < 1.0
			):
				errors.append("%s: missing or invalid world_data_version (expected integer >= 1)" % path)
				continue
		_files[file_id] = d
	if errors.is_empty():
		_loaded_disk_dir = dir_path
		_mutated_in_memory = false
		if not cache_fp.is_empty():
			DataBinCache.save_registry(cache_fp, _files)
	return errors.is_empty()


## Registers an already-parsed data file in memory. Exempt from schema_version validation for minimal
func set_file(file_id: String, content: Dictionary) -> void:
	if _frozen:
		push_error("DataRegistry: cannot set_file('%s') on a frozen registry" % file_id)
		return
	var err: String = validate_json_value(content, file_id)
	if err != "":
		push_error("DataRegistry.set_file: %s" % err)
		return
	mark_mutated()
	_files[file_id] = content


## Every loaded file by id (the live dictionaries, not copies): a snapshot of the data as this process holds it,
func files() -> Dictionary:
	return _files


## A registry holding [param files_v] (file id -> content), as [method files] gave them.
## Always treated as non-canonical in-memory data so disk caches keyed on canonical paths bypass it.
static func from_files(files_v: Dictionary) -> DataRegistry:
	var reg := DataRegistry.new()
	reg._files = files_v
	reg._loaded_disk_dir = ""
	reg._mutated_in_memory = true
	return reg


## Marks this registry as modified in memory so disk caches keyed on canonical disk paths bypass it.
func mark_mutated() -> void:
	_loaded_disk_dir = ""
	_mutated_in_memory = true


## Returns true iff this registry was loaded cleanly from [param dir_path] and has not been
## replaced, constructed from memory, or marked mutated.
func is_canonical_disk_dir(dir_path: String) -> bool:
	if _mutated_in_memory or _loaded_disk_dir.is_empty() or dir_path.is_empty():
		return false
	var a: String = _loaded_disk_dir.simplify_path().trim_suffix("/")
	var b: String = dir_path.simplify_path().trim_suffix("/")
	if a == b:
		return true
	return (
		ProjectSettings.globalize_path(a).simplify_path().trim_suffix("/")
		== ProjectSettings.globalize_path(b).simplify_path().trim_suffix("/")
	)


## Returns true if a data file with this id (file name without extension) is loaded.
func has_file(file_id: String) -> bool:
	return _files.has(file_id)


## Returns the parsed content of a data file, or an empty Dictionary if missing.
func get_file(file_id: String) -> Dictionary:
	if not _files.has(file_id):
		push_warning("DataRegistry: missing data file '%s'" % file_id)
		return {}
	return _files[file_id]


## Recursively seals every nested Dictionary and Array inside loaded files read-only in post-order,
func freeze() -> void:
	if _frozen:
		return
	_freeze_recursive(_files)
	_frozen = true


## Returns true after [method freeze] has sealed this registry.
func is_frozen() -> bool:
	return _frozen


static func _freeze_recursive(v: Variant) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		for k in d:
			_freeze_recursive(d[k])
		if not d.is_read_only():
			d.make_read_only()
	elif v is Array:
		var a: Array = v
		for item in a:
			_freeze_recursive(item)
		if not a.is_read_only():
			a.make_read_only()


## Parses one JSON file. Returns null and appends an error on open or parse failure.
func load_json_file(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		errors.append("%s: cannot open (error %d)" % [path, FileAccess.get_open_error()])
		return null
	var json := JSON.new()
	var err: int = json.parse(file.get_as_text())
	if err != OK:
		errors.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data
