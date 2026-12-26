extends SceneTree
## One-shot standalone legacy Godot save exporter (Wave 4 Lane 4B).
##
## Reads any legacy Godot save (`TTDB` v1/v2 binary Zstd, RFC 1952 gzip JSON, or plain UTF-8 JSON)
## via `SaveStore` from the frozen oracle (`--path ../my-game-oracle`) and writes a full-precision
## UTF-8 JSON export consumable by `v2`'s `Command::ImportGodotJson` (`0` unconsumed paths; keeps
## `v2` 100% free of `TTDB`/`TKV2`/`ruzstd`/`flate2` decoders).
##
## Usage:
##   godot --headless --path C:/Users/xphuo/IdeaProjects/my-game-oracle \
##     -s C:/Users/xphuo/IdeaProjects/my-game/v2/tools/export_godot_save_to_json.gd \
##     -- --in=<legacy.sav|ttdb|json> --out=<export.json>

const _SaveStore := preload("res://src/core/save/save_store.gd")
const _SaveBinaryCodec := preload("res://src/core/save/save_binary_codec.gd")


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


static func _parse_flag(args: PackedStringArray, key: String) -> String:
	var prefix: String = key + "="
	for i in args.size():
		var a: String = args[i]
		if a.begins_with(prefix):
			return a.substr(prefix.length())
		if a == key and i + 1 < args.size():
			return args[i + 1]
	return ""


static func _load_legacy_save(in_path: String) -> Dictionary:
	if in_path.is_empty():
		return {"ok": false, "error": "missing --in=<path> argument"}
	if not FileAccess.file_exists(in_path):
		return {"ok": false, "error": "input save file not found: %s" % in_path}
	var f: FileAccess = FileAccess.open(in_path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "cannot open input file: %s" % in_path}
	var file_len: int = f.get_length()
	if file_len <= 0 or file_len > _SaveStore.MAX_COMPRESSED_READ_BYTES:
		f.close()
		return {"ok": false, "error": "invalid input file length: %d" % file_len}
	var raw: PackedByteArray = f.get_buffer(file_len)
	f.close()

	var format: String = "json"
	var data: Variant = null
	var raw_json_text: String = ""
	if _SaveStore.is_ttdb_bytes(raw):
		format = "ttdb"
		var dec: Variant = _SaveBinaryCodec.decode(raw, _SaveStore.MAX_DECOMPRESSED_READ_BYTES)
		if typeof(dec) != TYPE_DICTIONARY:
			return {"ok": false, "error": "TTDB decode failed (corrupt, unsupported, or exceeded 256 MiB cap)"}
		data = dec
	elif _SaveStore.is_gzip_bytes(raw):
		format = "gzip"
		var inflated: PackedByteArray = raw.decompress_dynamic(
			_SaveStore.MAX_DECOMPRESSED_READ_BYTES, FileAccess.COMPRESSION_GZIP
		)
		if inflated.is_empty():
			return {"ok": false, "error": "gzip decompress failed or exceeded 256 MiB cap"}
		raw_json_text = inflated.get_string_from_utf8()
		var json_gz := JSON.new()
		if json_gz.parse(raw_json_text) != OK:
			return {"ok": false, "error": "gzip JSON parse error: %s" % json_gz.get_error_message()}
		data = json_gz.data
	else:
		raw_json_text = raw.get_string_from_utf8()
		var json_plain := JSON.new()
		if json_plain.parse(raw_json_text) != OK:
			return {"ok": false, "error": "JSON parse error: %s" % json_plain.get_error_message()}
		data = json_plain.data

	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "decoded save root must be a Dictionary"}
	return {"ok": true, "format": format, "data": data, "raw_json_text": raw_json_text}


func _run(args: PackedStringArray) -> int:
	var in_path: String = _parse_flag(args, "--in")
	var out_path: String = _parse_flag(args, "--out")
	if in_path.is_empty() or out_path.is_empty():
		printerr("usage: --in=<legacy.sav|ttdb|json> --out=<export.json>")
		return 2

	# Reuse SaveStore when input is a directory+stem, else decode raw bytes directly.
	var loaded: Dictionary = _load_legacy_save(in_path)
	if not bool(loaded.get("ok", false)):
		printerr("[export_godot_save_to_json] ERROR: %s" % str(loaded.get("error", "failed")))
		return 1

	var data: Dictionary = loaded["data"] as Dictionary
	var raw_json_text: String = str(loaded.get("raw_json_text", ""))
	# Preserve original integer/float JSON tokens verbatim for gzip/plain JSON inputs;
	# TTDB binary preserves exact TYPE_INT vs TYPE_FLOAT via var_to_bytes.
	var text: String = (
		raw_json_text if not raw_json_text.is_empty() else JSON.stringify(data, "", false, true)
	)
	var out_dir: String = out_path.get_base_dir()
	if not out_dir.is_empty():
		var mk_err: int = DirAccess.make_dir_recursive_absolute(out_dir)
		if mk_err != OK:
			printerr("[export_godot_save_to_json] ERROR: cannot create output dir %s (err=%d)" % [out_dir, mk_err])
			return 1
	var wf: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if wf == null:
		printerr("[export_godot_save_to_json] ERROR: cannot open output: %s" % out_path)
		return 1
	wf.store_string(text)
	wf.close()

	var summary := {
		"ok": true,
		"source_format": str(loaded.get("format", "unknown")),
		"input": in_path,
		"output": out_path,
		"json_bytes": text.to_utf8_buffer().size(),
		"version": data.get("version", null),
		"year": data.get("year", null),
		"season": data.get("season", null),
		"player_id": data.get("player_id", ""),
	}
	print(JSON.stringify(summary))
	return 0
