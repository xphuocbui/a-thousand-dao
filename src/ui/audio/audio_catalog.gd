class_name AudioCatalog
extends RefCounted
## Pure Presentation drop-in audio discovery & lazy stream cache (System #38 Audio, ADR-0006, ADR-0012).
## Scans folders configured in `assets/data/audio_config.json`, seamlessly handling both editor
## source files (`track.ogg`) and exported `.pck` import stubs (`track.ogg.import` -> stripped &
## deduplicated). Supports optional injectable file/directory listers and stream loaders for
## deterministic headless unit testing.

const DEFAULT_EXTENSIONS: Array[String] = [".ogg", ".mp3", ".wav"]
const MINOR_TITLE_WORDS: Dictionary = {
	"a": true, "an": true, "and": true, "as": true, "at": true, "by": true,
	"for": true, "from": true, "in": true, "into": true, "nor": true, "of": true,
	"on": true, "or": true, "the": true, "to": true, "with": true,
}

var _cfg: Dictionary = {}
var _base_dir_override: String = ""
var _file_lister: Callable = Callable()
var _dir_lister: Callable = Callable()
var _stream_loader: Callable = Callable()
var _supported_extensions: Array[String] = []
var _music_pools: Dictionary = {}        # pool_id -> pool config dict
var _pool_tracks: Dictionary = {}        # pool_id -> Array[Dictionary]
var _sect_tracks: Dictionary = {}        # sect_key -> Array[Dictionary]
var _ambience_files: Dictionary = {}     # pool_id -> PackedStringArray
var _sfx_files: Dictionary = {}          # cue_id -> PackedStringArray
var _sfx_meta: Dictionary = {}           # cue_id -> Dictionary
var _ui_files: Dictionary = {}           # cue_id -> PackedStringArray
var _ui_meta: Dictionary = {}            # cue_id -> Dictionary
var _stream_cache: Dictionary = {}       # res_path -> AudioStream (or null sentinel omitted)


## Constructs a catalog from [param cfg] (`audio_config.json`), with optional [param base_dir_override]
## and injectable filesystem/loader callables for unit tests.
func _init(
	cfg: Dictionary = {},
	base_dir_override: String = "",
	file_lister: Callable = Callable(),
	dir_lister: Callable = Callable(),
	stream_loader: Callable = Callable()
) -> void:
	_base_dir_override = base_dir_override
	_file_lister = file_lister
	_dir_lister = dir_lister
	_stream_loader = stream_loader
	configure(cfg, base_dir_override)


## Reconfigures the catalog from [param cfg] without mutating frozen `GameData` dictionaries,
## then scans configured folders immediately.
func configure(cfg: Dictionary, base_dir_override: String = "") -> void:
	_cfg = cfg.duplicate(true) if not cfg.is_empty() else {}
	if base_dir_override != "":
		_base_dir_override = base_dir_override
	_supported_extensions.clear()
	var raw_exts: Variant = _cfg.get("supported_extensions", DEFAULT_EXTENSIONS)
	if raw_exts is Array:
		for item in (raw_exts as Array):
			var ext: String = str(item).strip_edges().to_lower()
			if ext != "":
				if not ext.begins_with("."):
					ext = "." + ext
				if not _supported_extensions.has(ext):
					_supported_extensions.append(ext)
	if _supported_extensions.is_empty():
		_supported_extensions = DEFAULT_EXTENSIONS.duplicate()
	rescan()


## Rescans all configured Music, Ambience, SFX, and UI folders and rebuilds track/cue indices.
func rescan() -> void:
	_music_pools.clear()
	_pool_tracks.clear()
	_sect_tracks.clear()
	_ambience_files.clear()
	_sfx_files.clear()
	_sfx_meta.clear()
	_ui_files.clear()
	_ui_meta.clear()
	_scan_music()
	_scan_ambience()
	_scan_cues("sfx", _sfx_files, _sfx_meta)
	_scan_cues("ui", _ui_files, _ui_meta)


## Returns a deep copy of the configured music pool definitions (`pool_id -> dict`).
func music_pools() -> Dictionary:
	return _music_pools.duplicate(true)


## Returns discovered/configured track dictionaries for [param pool_id] (or for [param sect_key]
## when [param pool_id] is `"sect_theme"`).
func tracks_for_pool(pool_id: String, sect_key: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pool_id == "sect_theme":
		var key: String = sect_key.strip_edges()
		if key != "" and _sect_tracks.has(key):
			for tr_dict in (_sect_tracks[key] as Array):
				out.append((tr_dict as Dictionary).duplicate(true))
		return out
	if _pool_tracks.has(pool_id):
		for tr_dict in (_pool_tracks[pool_id] as Array):
			out.append((tr_dict as Dictionary).duplicate(true))
	return out


## Returns true iff at least one track exists for [param sect_key] under `music/sects/<sect_key>/`.
func has_sect_tracks(sect_key: String) -> bool:
	var key: String = sect_key.strip_edges()
	return key != "" and _sect_tracks.has(key) and not (_sect_tracks[key] as Array).is_empty()


## Returns sorted discovered ambience file paths for [param pool_id].
func ambience_files(pool_id: String) -> PackedStringArray:
	if _ambience_files.has(pool_id):
		return (_ambience_files[pool_id] as PackedStringArray).duplicate()
	return PackedStringArray()


## Returns sorted discovered SFX file paths for [param cue_id] (single file or subfolder variants).
func sfx_cue_files(cue_id: String) -> PackedStringArray:
	if _sfx_files.has(cue_id):
		return (_sfx_files[cue_id] as PackedStringArray).duplicate()
	return PackedStringArray()


## Returns metadata (`{volume_db, pitch_jitter}`) for SFX [param cue_id].
func sfx_cue_meta(cue_id: String) -> Dictionary:
	return (_sfx_meta.get(cue_id, {"volume_db": 0.0, "pitch_jitter": 0.0}) as Dictionary).duplicate(true)


## Returns sorted discovered UI file paths for [param cue_id] (single file or subfolder variants).
func ui_cue_files(cue_id: String) -> PackedStringArray:
	if _ui_files.has(cue_id):
		return (_ui_files[cue_id] as PackedStringArray).duplicate()
	return PackedStringArray()


## Returns metadata (`{volume_db, pitch_jitter}`) for UI [param cue_id].
func ui_cue_meta(cue_id: String) -> Dictionary:
	return (_ui_meta.get(cue_id, {"volume_db": 0.0, "pitch_jitter": 0.0}) as Dictionary).duplicate(true)


## Lazy-loads and caches an [AudioStream] for [param res_path]. Returns `null` silently if missing.
func load_stream(res_path: String) -> AudioStream:
	if res_path == "":
		return null
	if _stream_cache.has(res_path):
		return _stream_cache[res_path] as AudioStream
	var stream: AudioStream = null
	if _stream_loader.is_valid():
		var loaded: Variant = _stream_loader.call(res_path)
		if loaded is AudioStream:
			stream = loaded as AudioStream
	elif ResourceLoader.exists(res_path):
		var res: Resource = ResourceLoader.load(res_path)
		if res is AudioStream:
			stream = res as AudioStream
	if stream != null:
		_stream_cache[res_path] = stream
	return stream


## Clears the lazy-loaded [AudioStream] cache.
func clear_stream_cache() -> void:
	_stream_cache.clear()


## Derives a clean human-readable "Now Playing" title from a filename
## (e.g. `war_council_at_the_sect_gates.ogg` -> `"War Council at the Sect Gates"`).
static func title_from_filename(file_path: String) -> String:
	var stem: String = file_path.get_file().get_basename()
	var spaced: String = stem.replace("_", " ").replace("-", " ").strip_edges()
	if spaced == "":
		return stem
	var raw_words: PackedStringArray = spaced.split(" ", false)
	var out: PackedStringArray = PackedStringArray()
	for i in raw_words.size():
		var w: String = raw_words[i]
		var lw: String = w.to_lower()
		if i > 0 and i < raw_words.size() - 1 and MINOR_TITLE_WORDS.has(lw):
			out.append(lw)
		else:
			out.append(lw.left(1).to_upper() + lw.substr(1))
	return " ".join(out)


func _resolve_folder(configured_folder: String) -> String:
	if _base_dir_override == "":
		return configured_folder
	if configured_folder.begins_with("res://assets/audio"):
		var rel: String = configured_folder.substr("res://assets/audio".length())
		if rel.begins_with("/"):
			rel = rel.substr(1)
		return _base_dir_override.path_join(rel) if rel != "" else _base_dir_override
	return configured_folder


func _is_supported_audio_file(name: String) -> bool:
	var low: String = name.to_lower()
	for ext in _supported_extensions:
		if low.ends_with(ext):
			return true
	return false


func _list_audio_files(folder: String) -> PackedStringArray:
	var raw: PackedStringArray = PackedStringArray()
	if folder == "":
		return raw
	if _file_lister.is_valid():
		var res: Variant = _file_lister.call(folder)
		if res is PackedStringArray:
			raw = res
		elif res is Array:
			for item in (res as Array):
				raw.append(str(item))
	else:
		raw = DirAccess.get_files_at(folder)
	var seen: Dictionary = {}
	var sorted_names: Array[String] = []
	for entry in raw:
		var name: String = str(entry).strip_edges()
		if name == "":
			continue
		# In exported .pck files, Godot often lists `track.ogg.import` rather than `track.ogg`.
		if name.ends_with(".import"):
			name = name.left(name.length() - 7)
		if not _is_supported_audio_file(name):
			continue
		if not seen.has(name):
			seen[name] = true
			sorted_names.append(name)
	sorted_names.sort()
	var out: PackedStringArray = PackedStringArray()
	for n in sorted_names:
		out.append(folder.path_join(n))
	return out


func _list_subdirs(folder: String) -> PackedStringArray:
	var raw: PackedStringArray = PackedStringArray()
	if folder == "":
		return raw
	if _dir_lister.is_valid():
		var res: Variant = _dir_lister.call(folder)
		if res is PackedStringArray:
			raw = res
		elif res is Array:
			for item in (res as Array):
				raw.append(str(item))
	else:
		raw = DirAccess.get_directories_at(folder)
	var sorted_dirs: Array[String] = []
	for entry in raw:
		var dname: String = str(entry).strip_edges()
		if dname != "" and not dname.begins_with("."):
			sorted_dirs.append(dname)
	sorted_dirs.sort()
	var out: PackedStringArray = PackedStringArray()
	for d in sorted_dirs:
		out.append(d)
	return out


func _scan_music() -> void:
	var mcfg: Dictionary = _cfg.get("music", {}) as Dictionary
	var pools_raw: Variant = mcfg.get("pools", {})
	var overrides_by_file: Dictionary = {}
	var explicit_tracks: Array[Dictionary] = []
	var raw_tracks: Variant = mcfg.get("tracks", [])
	if raw_tracks is Array:
		for item in (raw_tracks as Array):
			if item is Dictionary:
				var td: Dictionary = (item as Dictionary).duplicate(true)
				var fpath: String = _resolve_folder(str(td.get("file", "")))
				if fpath != "":
					td["file"] = fpath
					overrides_by_file[fpath] = td
					explicit_tracks.append(td)
	if pools_raw is Dictionary:
		var pool_keys: Array[String] = []
		for pk in (pools_raw as Dictionary):
			pool_keys.append(str(pk))
		pool_keys.sort()
		for pool_id in pool_keys:
			var pdef_raw: Variant = (pools_raw as Dictionary)[pool_id]
			if not (pdef_raw is Dictionary):
				continue
			var pdef: Dictionary = (pdef_raw as Dictionary).duplicate(true)
			_music_pools[pool_id] = pdef
			var folder: String = _resolve_folder(str(pdef.get("folder", "")))
			if pool_id == "sect_theme":
				var sect_root: String = _resolve_folder(str(mcfg.get("sect_folder_root", folder)))
				for sect_key in _list_subdirs(sect_root):
					var sfiles: PackedStringArray = _list_audio_files(sect_root.path_join(sect_key))
					if sfiles.is_empty():
						continue
					var stracks: Array[Dictionary] = []
					for fp in sfiles:
						stracks.append(_build_track_entry(fp, "sect_theme", overrides_by_file, sect_key))
					_sect_tracks[sect_key] = stracks
			else:
				var discovered: Array[Dictionary] = []
				var seen_files: Dictionary = {}
				for fp in _list_audio_files(folder):
					seen_files[fp] = true
					discovered.append(_build_track_entry(fp, pool_id, overrides_by_file))
				_pool_tracks[pool_id] = discovered
				# Also attach explicit config tracks referencing this pool when present in overrides
				for et in explicit_tracks:
					var ef: String = str(et.get("file", ""))
					if seen_files.has(ef):
						continue
					var epools: Variant = et.get("pools", [])
					if epools is Array and (epools as Array).has(pool_id):
						if _stream_loader.is_valid() or ResourceLoader.exists(ef):
							seen_files[ef] = true
							discovered.append(_build_track_entry(ef, pool_id, overrides_by_file))


func _build_track_entry(
	file_path: String,
	pool_id: String,
	overrides_by_file: Dictionary,
	sect_key: String = ""
) -> Dictionary:
	var stem: String = file_path.get_file().get_basename()
	var default_id: String = ("%s:%s:%s" % [pool_id, sect_key, stem]) if sect_key != "" else ("%s:%s" % [pool_id, stem])
	var entry: Dictionary = {
		"id": default_id,
		"title": title_from_filename(file_path),
		"file": file_path,
		"pool": pool_id,
		"pools": [pool_id],
		"weight": 1.0,
		"source": "",
		"generated": "",
	}
	if sect_key != "":
		entry["sect_key"] = sect_key
	if overrides_by_file.has(file_path):
		var ov: Dictionary = overrides_by_file[file_path] as Dictionary
		if str(ov.get("id", "")) != "":
			entry["id"] = str(ov["id"])
		if str(ov.get("title", "")) != "":
			entry["title"] = str(ov["title"])
		if ov.has("weight"):
			entry["weight"] = maxf(0.01, float(ov["weight"]))
		if ov.get("pools", null) is Array and not (ov["pools"] as Array).is_empty():
			entry["pools"] = (ov["pools"] as Array).duplicate()
		if ov.has("source"):
			entry["source"] = str(ov["source"])
		if ov.has("generated"):
			entry["generated"] = str(ov["generated"])
	return entry


func _scan_ambience() -> void:
	var acfg: Dictionary = _cfg.get("ambience", {}) as Dictionary
	var pools_raw: Variant = acfg.get("pools", {})
	if not (pools_raw is Dictionary):
		return
	for pool_id in (pools_raw as Dictionary):
		var pdef: Variant = (pools_raw as Dictionary)[pool_id]
		if not (pdef is Dictionary):
			continue
		var folder: String = _resolve_folder(str((pdef as Dictionary).get("folder", "")))
		_ambience_files[str(pool_id)] = _list_audio_files(folder)


func _scan_cues(section: String, out_files: Dictionary, out_meta: Dictionary) -> void:
	var scfg: Dictionary = _cfg.get(section, {}) as Dictionary
	var folder: String = _resolve_folder(str(scfg.get("folder", "")))
	var cues_raw: Variant = scfg.get("cues", {})
	var cue_ids: Dictionary = {}
	if cues_raw is Dictionary:
		for cid in (cues_raw as Dictionary):
			var key: String = str(cid)
			cue_ids[key] = true
			var raw_meta: Variant = (cues_raw as Dictionary)[cid]
			if raw_meta is Dictionary:
				out_meta[key] = {
					"volume_db": float((raw_meta as Dictionary).get("volume_db", 0.0)),
					"pitch_jitter": maxf(0.0, float((raw_meta as Dictionary).get("pitch_jitter", 0.0))),
				}
			else:
				out_meta[key] = {"volume_db": 0.0, "pitch_jitter": 0.0}
	# Collect direct single-file cues `<folder>/<cue_id>.<ext>`
	var direct_by_stem: Dictionary = {}
	for fp in _list_audio_files(folder):
		var stem: String = fp.get_file().get_basename()
		if not direct_by_stem.has(stem):
			direct_by_stem[stem] = PackedStringArray()
		var arr: PackedStringArray = direct_by_stem[stem]
		arr.append(fp)
		direct_by_stem[stem] = arr
		cue_ids[stem] = true
	# Collect subfolder multi-variant cues `<folder>/<cue_id>/*.<ext>`
	var sub_by_cue: Dictionary = {}
	for sub in _list_subdirs(folder):
		var sfiles: PackedStringArray = _list_audio_files(folder.path_join(sub))
		if not sfiles.is_empty():
			sub_by_cue[sub] = sfiles
			cue_ids[sub] = true
	for cid in cue_ids:
		var merged: Array[String] = []
		var seen: Dictionary = {}
		if direct_by_stem.has(cid):
			for fp in (direct_by_stem[cid] as PackedStringArray):
				if not seen.has(fp):
					seen[fp] = true
					merged.append(fp)
		if sub_by_cue.has(cid):
			for fp in (sub_by_cue[cid] as PackedStringArray):
				if not seen.has(fp):
					seen[fp] = true
					merged.append(fp)
		merged.sort()
		var packed := PackedStringArray()
		for m in merged:
			packed.append(m)
		out_files[cid] = packed
		if not out_meta.has(cid):
			out_meta[cid] = {"volume_db": 0.0, "pitch_jitter": 0.0}
