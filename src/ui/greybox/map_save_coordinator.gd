extends RefCounted
## Cohesive save/sidecar row, metadata, autosave ring, and ADR-0007 frontend-block coordinator
## extracted from MapScreen (`ADR-0006`, `ADR-0011`). Pure RefCounted helper with no back-pointer
## to MapScreen.


## Resolves the save directory path, isolating automated/test runs into `<dir>_test`.
static func saves_dir(wcfg: Dictionary, is_test_run: bool) -> String:
	var dir: String = str(wcfg.get("saves", {}).get("dir", "user://saves"))
	return dir + "_test" if is_test_run else dir


## Current data version stamps used to validate save sidecars fail-closed (ADR-0011 §6.3).
static func current_world_versions(gd: GameData) -> Dictionary:
	var has_reg: bool = gd != null and gd.registry != null
	return {
		"map_version": str(gd.file(ContinentData.DATA_FILE).get("map_version", "")) if (has_reg and gd.registry.has_file(ContinentData.DATA_FILE)) else "",
		"provinces_version": int(gd.file(Provinces.FILE).get("provinces_version", 0)) if (has_reg and gd.registry.has_file(Provinces.FILE)) else 0,
		"world_data_version": int(gd.file("world_history").get("world_data_version", 0)) if (has_reg and gd.registry.has_file("world_history")) else 0,
	}


## Returns byte size of [param abs_path], or `-1` when missing or unreadable.
static func file_size_bytes(abs_path: String) -> int:
	if abs_path == "" or not FileAccess.file_exists(abs_path):
		return -1
	var f := FileAccess.open(abs_path, FileAccess.READ)
	if f == null:
		return -1
	var sz: int = int(f.get_length())
	f.close()
	return sz


## Pure off-thread-safe save-row builder (ADR-0011 §6.3): reads only sidecars (`meta/<slot>.json`),
## applies an explicit typed allowlist, detects stale sidecars via `save_mtime` and `save_size`,
## fails closed when required version stamps are omitted or mismatched, and mirrors
## `GameSession.load_dict()`'s dedicated v2 300-level ladder refusal key.
static func build_save_rows(saves_dir_path: String, versions: Dictionary) -> Array:
	var rows: Array = []
	var store := SaveStore.new(saves_dir_path)
	var meta := SaveStore.new(saves_dir_path.path_join("meta"))
	var map_now: String = str(versions.get("map_version", ""))
	var prov_now: int = int(versions.get("provinces_version", 0))
	var wdv_now: int = int(versions.get("world_data_version", 0))
	var no_details_key: String = "ui.map.no_details_for_this_file_an_older_save"
	for slot in store.list_slots():
		var abs_save: String = ProjectSettings.globalize_path(saves_dir_path.path_join(slot + ".json"))
		if not FileAccess.file_exists(abs_save):
			abs_save = store.describe_path(slot)
		var actual_mtime: int = int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0
		var actual_size: int = file_size_bytes(abs_save)
		var row := {
			"slot": slot,
			"name": slot,
			"date": "",
			"realm": "",
			"time": "",
			"ok": true,
			"reason": "",
			"reason_key": "",
			"reason_params": {},
			"unix": actual_mtime,
			"playthrough_mode": "",
			"playthrough_status": "",
		}
		var m: Variant = meta.read(slot)
		if not (m is Dictionary):
			row["reason_key"] = no_details_key
			rows.append(row)
			continue
		var md: Dictionary = m as Dictionary
		var has_stat: bool = md.has("save_mtime") or md.has("save_size")
		if has_stat:
			var sm_v: Variant = md.get("save_mtime", null)
			var ss_v: Variant = md.get("save_size", null)
			var stat_ok: bool = DataRegistry.is_json_int(sm_v) and DataRegistry.is_json_int(ss_v) \
				and int(sm_v) == actual_mtime and actual_size >= 0 and int(ss_v) == actual_size
			if not stat_ok:
				row["reason_key"] = no_details_key
				rows.append(row)
				continue
		if md.get("name") is String and str(md["name"]).strip_edges() != "":
			row["name"] = str(md["name"])
		if md.get("date") is String:
			row["date"] = str(md["date"])
		if md.get("realm") is String:
			row["realm"] = str(md["realm"])
		if DataRegistry.is_json_int(md.get("year", null)) and DataRegistry.is_json_int(md.get("season", null)):
			row["year"] = int(md["year"])
			row["season"] = int(md["season"])
		if DataRegistry.is_json_int(md.get("realm_index", null)) and DataRegistry.is_json_int(md.get("stage", null)):
			row["realm_index"] = int(md["realm_index"])
			row["stage"] = int(md["stage"])
		if md.get("time") is String:
			row["time"] = str(md["time"])
		if DataRegistry.is_json_int(md.get("unix", null)):
			row["unix"] = int(md["unix"])
		var pm: Variant = md.get("playthrough_mode", null)
		if pm is String and (str(pm) == KarmicRules.MODE_ONE_LIFE or str(pm) == KarmicRules.MODE_CONTINUE):
			row["playthrough_mode"] = str(pm)
		var ps: Variant = md.get("playthrough_status", null)
		if ps is String and (str(ps) == KarmicRules.STATUS_ACTIVE or str(ps) == KarmicRules.STATUS_SUCCESSION or str(ps) == KarmicRules.STATUS_ENDED):
			row["playthrough_status"] = str(ps)
		var ver_v: Variant = md.get("version", null)
		if not DataRegistry.is_json_int(ver_v):
			row["ok"] = false
			row["reason_key"] = "ui.map.made_by_another_version_of_the_game_it_canno"
		elif int(ver_v) == 2:
			row["ok"] = false
			row["reason_key"] = "ui.map.this_save_uses_the_old_300_level_ladder_and"
		elif not GameSession.SAVE_VERSIONS_READ.has(int(ver_v)):
			row["ok"] = false
			row["reason_key"] = "ui.map.made_by_another_version_of_the_game_it_canno"
		elif map_now != "" and (not (md.get("map_version", null) is String) or str(md.get("map_version", "")) != map_now):
			row["ok"] = false
			row["reason_key"] = "ui.map.made_on_another_map_version_it_cannot_be_loa"
		elif prov_now > 0 and (not DataRegistry.is_json_int(md.get("provinces_version", null)) or int(md.get("provinces_version", 0)) != prov_now):
			row["ok"] = false
			row["reason_key"] = "ui.map.made_on_another_provinces_version_it_cannot"
		elif wdv_now > 0 and (not DataRegistry.is_json_int(md.get("world_data_version", null)) or int(md.get("world_data_version", 0)) != wdv_now):
			row["ok"] = false
			row["reason_key"] = "ui.map.made_on_another_world_data_version_it_cannot"
		rows.append(row)
	rows.sort_custom(func(a, b): return int(a.get("unix", 0)) > int(b.get("unix", 0)))
	return rows


## Main-thread post-pass resolving pure l10n keys returned by [method build_save_rows] via injected [Loc].
static func localize_save_rows(rows: Array, loc_service: Loc) -> Array:
	var out: Array = []
	for item in rows:
		if item is Dictionary:
			var row: Dictionary = (item as Dictionary).duplicate(true)
			if loc_service != null:
				var rk: String = str(row.get("reason_key", "")).strip_edges()
				if rk != "":
					var rp: Dictionary = Dictionary(row.get("reason_params", {}))
					row["reason"] = loc_service.t(rk, rp)
			out.append(row)
		else:
			out.append(item)
	return out


## Deletes save [param slot] via `SaveStore.delete()` and removes its paired `meta/<slot>.json`
## sidecar (ADR-0011 §6.2, AC-SL-29).
static func delete_save_slot(saves_dir_path: String, slot: String) -> int:
	var store := SaveStore.new(saves_dir_path)
	var err: int = store.delete(slot)
	var meta_dir: String = saves_dir_path.path_join("meta")
	var meta_store := SaveStore.new(meta_dir)
	meta_store.delete(slot)
	var abs_raw_meta: String = ProjectSettings.globalize_path(meta_dir.path_join(slot + ".json"))
	if FileAccess.file_exists(abs_raw_meta):
		DirAccess.remove_absolute(abs_raw_meta)
	return err


## Validates all 4 ADR-0007 `"frontend"` keys independently with per-field typed guards so missing
## or malformed payloads never crash on the main thread or deadlock `GameMenu`.
static func parse_frontend_block(block: Variant) -> Dictionary:
	var out := {
		"has_pins": false,
		"outliner_pins": [],
		"focus_baselines": {},
		"once_per_bottleneck": false,
		"once_per_lifespan": false,
	}
	if not (block is Dictionary):
		return out
	var d: Dictionary = block as Dictionary
	if d.has("outliner_pins") and d.get("outliner_pins") is Array:
		out["has_pins"] = true
		out["outliner_pins"] = (d.get("outliner_pins") as Array).duplicate(true)
	var raw_fb: Variant = d.get("focus_baselines", null)
	if raw_fb is Dictionary:
		var clean_fb: Dictionary = {}
		for k in (raw_fb as Dictionary):
			var v: Variant = (raw_fb as Dictionary)[k]
			if k is String and (v is String or v is Dictionary or v is int or v is float or v is bool):
				clean_fb[str(k)] = (v as Dictionary).duplicate(true) if v is Dictionary else v
		out["focus_baselines"] = clean_fb
	var raw_bn: Variant = d.get("once_per_bottleneck", null)
	if raw_bn is bool:
		out["once_per_bottleneck"] = bool(raw_bn)
	var raw_ls: Variant = d.get("once_per_lifespan", null)
	if raw_ls is bool:
		out["once_per_lifespan"] = bool(raw_ls)
	return out


## Picks the next rotating autosave slot in `autosave_1..autosave_<ring_size>`, recycling the oldest
## autosave slot once full and NEVER targeting player-named manual slots (ADR-0011 §6.1, AC-SL-29).
static func next_autosave_slot(saves_dir_path: String, ring_size: int, last_index: int = 0) -> Dictionary:
	var k: int = maxi(1, ring_size)
	if last_index >= 1 and last_index <= k:
		var next_idx: int = (last_index % k) + 1
		return {"index": next_idx, "slot": "autosave_%d" % next_idx}
	var meta_store := SaveStore.new(saves_dir_path.path_join("meta"))
	var oldest_idx: int = 1
	var oldest_ts: int = 9223372036854775807
	for idx in range(1, k + 1):
		var candidate: String = "autosave_%d" % idx
		var abs_path: String = ProjectSettings.globalize_path(saves_dir_path.path_join(candidate + ".json"))
		if not FileAccess.file_exists(abs_path):
			return {"index": idx, "slot": candidate}
		var ts: int = int(FileAccess.get_modified_time(abs_path))
		var m: Variant = meta_store.read(candidate)
		if m is Dictionary and DataRegistry.is_json_int((m as Dictionary).get("unix", null)):
			ts = int((m as Dictionary)["unix"])
		if ts < oldest_ts:
			oldest_ts = ts
			oldest_idx = idx
	return {"index": oldest_idx, "slot": "autosave_%d" % oldest_idx}


## Auto-disambiguates [param raw_name] against [param existing_slots] case-insensitively using
## `_2`, `_3`, ... while trimming the base stem so the final slot stays <= `max_bytes` UTF-8 bytes
## and satisfies `TextNorm.safe_slot_stem()` (ADR-0011 §6.4 Quit & Save contract).
static func disambiguate_slot(raw_name: String, existing_slots: PackedStringArray, max_bytes: int = TextNorm.DEFAULT_SLOT_MAX_BYTES) -> String:
	var cap: int = maxi(TextNorm.MIN_SLOT_MAX_BYTES, max_bytes)
	var base: String = TextNorm.safe_slot_stem(raw_name, cap)
	var taken: Dictionary = {}
	for s in existing_slots:
		taken[str(s).to_lower()] = true
	if not taken.has(base.to_lower()):
		return base
	var n: int = 2
	while true:
		var suffix: String = "_%d" % n
		var base_cap: int = maxi(1, cap - suffix.to_utf8_buffer().size())
		var trimmed: String = base.substr(0, mini(base.length(), base_cap))
		while trimmed.ends_with("_"):
			trimmed = trimmed.substr(0, trimmed.length() - 1)
		if trimmed.is_empty():
			trimmed = TextNorm.DEFAULT_SLOT_STEM
		var candidate: String = TextNorm.safe_slot_stem(trimmed + suffix, cap)
		if not taken.has(candidate.to_lower()):
			return candidate
		n += 1
	return base


## Captures the pre-job main-thread request dictionary (sidecar display metadata, versions, and
## ADR-0007 `"frontend"` block) before dispatching an off-thread save worker.
static func build_save_request(
	session: GameSession,
	saves_dir_path: String,
	slot: String,
	display_name: String,
	is_autosave: bool,
	frontend_block: Dictionary,
	versions: Dictionary
) -> Dictionary:
	var clock: Dictionary = GameQuery.clock(session)
	var pt_meta: Dictionary = GameQuery.playthrough_meta(session)
	var snap: Dictionary = StateSnapshot.take(session)
	var realm_label: String = str(GameQuery.player(session).get("realm_label", ""))
	return {
		"saves_dir": saves_dir_path,
		"slot": slot,
		"name": display_name,
		"autosave": is_autosave,
		"frontend": frontend_block,
		"versions": versions,
		"sidecar_meta": {
			"name": display_name,
			"date": str(clock.label),
			"realm": realm_label,
			"year": int(clock.get("year", snap.get("year", 0))),
			"season": int(clock.get("season", snap.get("season", 0))),
			"realm_index": int(snap.get("realm_index", 0)),
			"stage": int(snap.get("stage", 0)),
			"playthrough_mode": str(pt_meta.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": str(pt_meta.get("playthrough_status", KarmicRules.STATUS_ACTIVE)),
		},
	}


## Worker-thread save routine: serializes `session.to_dict(false)`, attaches the pre-captured
## `"frontend"` snapshot, writes `<slot>.json` and `meta/<slot>.json`, and rebuilds save rows.
static func execute_save_job(session: GameSession, req: Dictionary) -> Dictionary:
	var saves_dir_path: String = str(req.get("saves_dir", "user://saves"))
	var raw_slot: String = str(req.get("slot", "save"))
	var actual_slot: String = SaveStore.normalize_slot(raw_slot)
	var display_name: String = str(req.get("name", actual_slot))
	var versions: Dictionary = Dictionary(req.get("versions", {}))
	var out: Dictionary = session.to_dict(false)
	if not out.has("db"):
		return {
			"ok": false,
			"err": ERR_INVALID_DATA,
			"meta_err": OK,
			"slot": actual_slot,
			"name": display_name,
			"autosave": bool(req.get("autosave", false)),
			"rows": build_save_rows(saves_dir_path, versions),
		}
	var frontend_snap: Variant = req.get("frontend", null)
	if frontend_snap is Dictionary:
		out["frontend"] = (frontend_snap as Dictionary).duplicate(true)
	var store := SaveStore.new(saves_dir_path)
	var err: int = store.write(actual_slot, out)
	var meta_err: int = OK
	if err == OK:
		var abs_save: String = store.describe_path(actual_slot)
		var save_mtime: int = int(FileAccess.get_modified_time(abs_save)) if FileAccess.file_exists(abs_save) else 0
		var save_size: int = file_size_bytes(abs_save)
		var sm: Dictionary = Dictionary(req.get("sidecar_meta", {}))
		var sidecar := {
			"name": display_name,
			"date": str(sm.get("date", "")),
			"realm": str(sm.get("realm", "")),
			"year": int(sm.get("year", 0)),
			"season": int(sm.get("season", 0)),
			"realm_index": int(sm.get("realm_index", 0)),
			"stage": int(sm.get("stage", 0)),
			"time": Time.get_datetime_string_from_system(false, true),
			"unix": int(Time.get_unix_time_from_system()),
			"playthrough_mode": str(sm.get("playthrough_mode", KarmicRules.MODE_ONE_LIFE)),
			"playthrough_status": str(sm.get("playthrough_status", KarmicRules.STATUS_ACTIVE)),
			"version": int(out.get("version", 0)),
			"map_version": str(versions.get("map_version", "")),
			"provinces_version": int(versions.get("provinces_version", 0)),
			"world_data_version": int(versions.get("world_data_version", 0)),
			"save_mtime": save_mtime,
			"save_size": save_size,
		}
		var meta_store := SaveStore.new(saves_dir_path.path_join("meta"))
		meta_err = meta_store.write(actual_slot, sidecar)
	var rows: Array = build_save_rows(saves_dir_path, versions)
	return {
		"ok": err == OK,
		"err": err,
		"meta_err": meta_err,
		"slot": actual_slot,
		"name": display_name,
		"autosave": bool(req.get("autosave", false)),
		"rows": rows,
	}
