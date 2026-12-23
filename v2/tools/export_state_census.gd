extends SceneTree
## Wave 0b Lane F: Export comprehensive state census + one compact full-precision JSON pre-state.
##
## Run against the frozen oracle worktree (TTD_DISABLE_DATA_CACHE=1):
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path ../my-game-oracle \
##       -s <abs>/v2/tools/export_state_census.gd -- \
##       --out-census <abs>/v2/tests/sim-oracle-tests/fixtures/state_census.json \
##       --out-prestate <abs>/v2/tests/sim-oracle-tests/fixtures/y200_prestate.json

const MAX_PRESTATE_BYTES: int = 15 * 1024 * 1024
const _WorldTicker := preload("res://src/gameplay/world/world_ticker.gd")


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


static func _arg(args: PackedStringArray, key: String, fallback: String) -> String:
	for i in range(args.size() - 1):
		if args[i] == key:
			return args[i + 1]
	return fallback


static func _type_name(v: Variant) -> String:
	match typeof(v):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_STRING, TYPE_STRING_NAME:
			return "string"
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_BYTE_ARRAY:
			return "array"
		TYPE_DICTIONARY:
			return "dict"
		_:
			return type_string(typeof(v))


static func _record_field_stats(stats: Dictionary, rec: Dictionary, track_nested: bool = true) -> void:
	for raw_k in rec.keys():
		var k: String = str(raw_k)
		var v: Variant = rec[raw_k]
		var t: String = _type_name(v)
		if not stats.has(k):
			stats[k] = {
				"types": {},
				"present_count": 0,
				"nested_keys": {},
				"array_elem_types": {},
			}
		var entry: Dictionary = stats[k] as Dictionary
		(entry["types"] as Dictionary)[t] = true
		entry["present_count"] = int(entry["present_count"]) + 1
		if track_nested and v is Dictionary:
			var nk: Dictionary = entry["nested_keys"] as Dictionary
			if nk.size() < 256:
				for sub_k in (v as Dictionary).keys():
					var sk: String = str(sub_k)
					if nk.size() >= 256 and not nk.has(sk):
						break
					nk[sk] = true
		elif v is Array:
			var aet: Dictionary = entry["array_elem_types"] as Dictionary
			var arr: Array = v as Array
			for idx in mini(arr.size(), 16):
				aet[_type_name(arr[idx])] = true


static func _finalize_field_stats(stats: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = stats.keys()
	keys.sort()
	for k in keys:
		var raw: Dictionary = stats[k] as Dictionary
		var types: Array = (raw["types"] as Dictionary).keys()
		types.sort()
		var item: Dictionary = {
			"types": types,
			"present_count": int(raw["present_count"]),
		}
		var nk_dict: Dictionary = raw["nested_keys"] as Dictionary
		if not nk_dict.is_empty():
			var nk: Array = nk_dict.keys()
			nk.sort()
			item["nested_keys"] = nk
		var aet_dict: Dictionary = raw["array_elem_types"] as Dictionary
		if not aet_dict.is_empty():
			var aet: Array = aet_dict.keys()
			aet.sort()
			item["array_elem_types"] = aet
		out[str(k)] = item
	return out


static func _inspect_dict_shallow(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var keys: Array = d.keys()
	keys.sort()
	for raw_k in keys:
		var k: String = str(raw_k)
		var v: Variant = d[raw_k]
		var info: Dictionary = {"type": _type_name(v)}
		if v is Dictionary:
			var sub_keys: Array = []
			for sk in (v as Dictionary).keys():
				sub_keys.append(str(sk))
			sub_keys.sort()
			info["key_count"] = sub_keys.size()
			if sub_keys.size() <= 128:
				info["keys"] = sub_keys
			else:
				info["keys_sample"] = sub_keys.slice(0, 64)
		elif v is Array:
			info["len"] = (v as Array).size()
		out[k] = info
	return out


static func _clear_blockers(session: GameSession) -> void:
	for _i in 16:
		var blk: Dictionary = session.pending_blocker()
		var kind: String = str(blk.get("kind", "none"))
		if kind == "none" or kind == "life_over":
			return
		if kind == "event" and session.has_pending_event():
			var resolved: bool = false
			for ci in 8:
				var cr: Dictionary = session.choose(ci)
				if bool(cr.get("ok", false)):
					resolved = true
					break
			if not resolved:
				printerr("WARN: unable to clear pending_event: %s" % str(session.pending_event.get("id", "")))
				return
		elif kind == "mercy":
			var mr: Dictionary = session.choose_mercy(false)
			if not bool(mr.get("ok", false)):
				return
		elif kind == "perk_pick":
			var offers: Array = session.pending_perk_offer
			if not offers.is_empty() and offers[0] is Dictionary:
				var pr: Dictionary = session.commit_perk(str((offers[0] as Dictionary).get("id", "")))
				if not bool(pr.get("ok", false)):
					return
			else:
				return
		elif kind == "way_glimpse":
			var opts: Array = Array(session.pending_way_glimpse.get("options", []))
			if not opts.is_empty():
				var wid: String = str((opts[0] as Dictionary).get("way_id", (opts[0] as Dictionary).get("id", ""))) if opts[0] is Dictionary else str(opts[0])
				var wr: Dictionary = session.way_pick_glimpse(wid)
				if not bool(wr.get("ok", false)):
					return
			else:
				return
		else:
			printerr("WARN: unhandled blocker kind=%s" % kind)
			return


static func _diff_dbs(db_a: WorldDB, db_b: WorldDB) -> Array[String]:
	var diffs: Array[String] = []
	var tnames: Array = WorldDB.TABLES.keys()
	tnames.sort()
	for raw_t in tnames:
		var t: String = str(raw_t)
		var va: Dictionary = db_a.table_view(t)
		var vb: Dictionary = db_b.table_view(t)
		if va.size() != vb.size():
			diffs.append("%s: size %d vs %d" % [t, va.size(), vb.size()])
			continue
		var found: int = 0
		for raw_id in va.keys():
			if not vb.has(raw_id):
				diffs.append("%s.%s: missing in b" % [t, str(raw_id)])
				found += 1
				if found >= 2:
					break
				continue
			var sa: String = JSON.stringify(va[raw_id], "", true, true)
			var sb: String = JSON.stringify(vb[raw_id], "", true, true)
			if sa != sb:
				var da: Dictionary = va[raw_id] as Dictionary
				var db_r: Dictionary = vb[raw_id] as Dictionary
				var kdiff: String = ""
				for dk in da.keys():
					if not db_r.has(dk):
						kdiff = "missing_b:%s" % str(dk)
						break
					if JSON.stringify(da[dk], "", true, true) != JSON.stringify(db_r[dk], "", true, true):
						kdiff = "val:%s a=%s(%s) b=%s(%s)" % [
							str(dk),
							str(da[dk]).substr(0, 40),
							_type_name(da[dk]),
							str(db_r[dk]).substr(0, 40),
							_type_name(db_r[dk]),
						]
						break
				if kdiff == "":
					for dk in db_r.keys():
						if not da.has(dk):
							kdiff = "extra_b:%s" % str(dk)
							break
				diffs.append("%s.%s: %s" % [t, str(raw_id), kdiff])
				found += 1
				if found >= 2:
					break
	return diffs


static func _count_table_sizes(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	var tables: Array = WorldDB.TABLES.keys()
	tables.sort()
	for t in tables:
		var tv: Dictionary = db.table_view(str(t))
		out[str(t)] = tv.size()
	var living: int = 0
	var dead: int = 0
	var pview: Dictionary = db.table_view("people")
	for pid in pview:
		var rec: Variant = pview[pid]
		if rec is Dictionary:
			if bool((rec as Dictionary).get("alive", true)):
				living += 1
			else:
				dead += 1
	out["people_living"] = living
	out["people_dead"] = dead
	return out


static func _scan_live_db(
	db: WorldDB,
	table_stats: Dictionary,
	world_records: Dictionary,
	money_records: Dictionary,
	counts_out: Dictionary
) -> void:
	for raw_t in WorldDB.TABLES.keys():
		var t: String = str(raw_t)
		var tv: Dictionary = db.table_view(t)
		counts_out[t] = tv.size()
		if not table_stats.has(t):
			table_stats[t] = {}
		var fstats: Dictionary = table_stats[t] as Dictionary
		for raw_id in tv.keys():
			var rec_v: Variant = tv[raw_id]
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				_record_field_stats(fstats, rec, t != "events")
				if t == "world":
					var wid: String = str(raw_id)
					if not world_records.has(wid):
						world_records[wid] = {}
					_record_field_stats(world_records[wid] as Dictionary, rec, true)
				elif t == "money":
					var mid: String = str(raw_id)
					var sample_key: String = mid if (mid == "m_books" or mid.begins_with("m_")) else (
						"pool:*" if mid.begins_with("pool:") else ("stash:*" if mid.begins_with("stash:") else mid)
					)
					if not money_records.has(sample_key):
						money_records[sample_key] = {}
					_record_field_stats(money_records[sample_key] as Dictionary, rec, true)


static func _scan_compacted_db(db_dict: Dictionary, out_info: Dictionary) -> void:
	var top_keys: Array = db_dict.keys()
	top_keys.sort()
	var top_summary: Dictionary = {}
	for raw_k in top_keys:
		var k: String = str(raw_k)
		var v: Variant = db_dict[raw_k]
		if k == "tables" and v is Dictionary:
			top_summary[k] = {"type": "dict", "table_count": (v as Dictionary).size()}
		elif v is Dictionary:
			top_summary[k] = {"type": "dict", "entry_count": (v as Dictionary).size()}
		elif v is Array:
			top_summary[k] = {"type": "array", "len": (v as Array).size()}
		else:
			top_summary[k] = {"type": _type_name(v)}
	var tables_v: Variant = db_dict.get("tables", {})
	var per_table_fields: Dictionary = {}
	if tables_v is Dictionary:
		var tables: Dictionary = tables_v as Dictionary
		var tnames: Array = tables.keys()
		tnames.sort()
		for raw_t in tnames:
			var t: String = str(raw_t)
			var tbl_v: Variant = tables[raw_t]
			if not (tbl_v is Dictionary):
				continue
			var fset: Dictionary = {}
			var tbl: Dictionary = tbl_v as Dictionary
			for rid in tbl:
				var rv: Variant = tbl[rid]
				if rv is Dictionary:
					for fk in (rv as Dictionary).keys():
						fset[str(fk)] = true
			var flist: Array = fset.keys()
			flist.sort()
			per_table_fields[t] = {"record_count": tbl.size(), "field_count": flist.size(), "fields": flist}
	out_info["top_level"] = top_summary
	out_info["tables"] = per_table_fields


static func _ensure_parent_dir(file_path: String) -> void:
	var dir_path: String = file_path.get_base_dir()
	if dir_path != "":
		DirAccess.make_dir_recursive_absolute(dir_path)


static func _write_text(file_path: String, text: String) -> bool:
	_ensure_parent_dir(file_path)
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		printerr("ERROR: failed to open for write: %s (err=%d)" % [file_path, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.close()
	return true


func _run(args: PackedStringArray) -> int:
	var out_census: String = _arg(args, "--out-census", "")
	var out_prestate: String = _arg(args, "--out-prestate", "")
	var seed_v: int = int(_arg(args, "--seed", "11"))
	var mortal_seasons: int = int(_arg(args, "--mortal-seasons", "8"))
	var observer_seasons: int = int(_arg(args, "--observer-seasons", "4"))
	if out_census == "" or out_prestate == "":
		printerr("Usage: export_state_census.gd -- --out-census <path> --out-prestate <path>")
		return 2

	var t0: int = Time.get_ticks_msec()
	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	if gd == null:
		printerr("ERROR: GameData.load_from failed")
		return 1

	var table_stats: Dictionary = {}
	var world_records: Dictionary = {}
	var money_records: Dictionary = {}
	var mortal_counts: Dictionary = {}
	var observer_counts: Dictionary = {}

	# 1. Mortal run (8 seasons) — also produces the real full-precision JSON pre-state.
	var llm_m := LlmService.new(gd)
	var tree_m: DaoDoTree = DaoDoTree.load_map(gd)
	var s_m := GameSession.new(gd, llm_m, tree_m)
	s_m.ratings_background = false
	var init_m: Dictionary = s_m.new_game(
		seed_v,
		{"name": "CensusMortal_%d" % seed_v, "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"},
		null,
		"mortal"
	)
	if not bool(init_m.get("ok", false)):
		printerr("ERROR: mortal new_game failed: %s" % str(init_m))
		return 1
	for _i in mortal_seasons:
		_clear_blockers(s_m)
		if s_m.is_life_over():
			break
		s_m.cultivate(1)
	_clear_blockers(s_m)

	# Flush via to_dict(false) before scanning live DB so deferred ages/purses/econ fields are materialized.
	var save_doc_m: Dictionary = s_m.to_dict(false)
	var frontend_default: Dictionary = GameSession.validate_frontend_block({})
	save_doc_m["frontend"] = frontend_default
	var mortal_hash: String = _WorldTicker.sim_projection_hash(s_m.db)
	var mortal_rng_state: String = str(s_m.rng.state)
	var mortal_year: int = s_m.year
	var mortal_season: int = s_m.season
	var mortal_table_counts: Dictionary = _count_table_sizes(s_m.db)
	_scan_live_db(s_m.db, table_stats, world_records, money_records, mortal_counts)

	var compacted_info: Dictionary = {}
	_scan_compacted_db(save_doc_m["db"] as Dictionary, compacted_info)

	# Check session save envelope structure.
	var envelope_info: Dictionary = _inspect_dict_shallow(save_doc_m)
	var last_death_info: Dictionary = _inspect_dict_shallow(save_doc_m.get("last_death", {}) as Dictionary)
	var knowledge_info: Dictionary = _inspect_dict_shallow(save_doc_m.get("knowledge", {}) as Dictionary)
	var retreat_prefs_info: Dictionary = _inspect_dict_shallow(save_doc_m.get("retreat_wake_prefs", {}) as Dictionary)

	# Serialize full-precision JSON pre-state matching SaveStore.write()
	var prestate_json: String = JSON.stringify(save_doc_m, "", false, true)
	var prestate_utf8: PackedByteArray = prestate_json.to_utf8_buffer()
	var prestate_bytes: int = prestate_utf8.size()
	var prestate_gz_bytes: int = prestate_utf8.compress(FileAccess.COMPRESSION_GZIP).size()
	if not _write_text(out_prestate, prestate_json):
		return 1

	# Roundtrip check: parse the written JSON and load into a fresh GameSession.
	var parser := JSON.new()
	var parse_err: int = parser.parse(prestate_json)
	var roundtrip_ok: bool = false
	var roundtrip_hash: String = ""
	var roundtrip_lines: Array = []
	var roundtrip_diffs: Array[String] = []
	if parse_err == OK and parser.data is Dictionary:
		var s_rt := GameSession.new(gd, LlmService.new(gd), tree_m)
		s_rt.ratings_background = false
		var ld_res: Dictionary = s_rt.load_dict(parser.data as Dictionary, true)
		roundtrip_ok = bool(ld_res.get("ok", false))
		roundtrip_lines = Array(ld_res.get("lines", []))
		if roundtrip_ok:
			roundtrip_hash = _WorldTicker.sim_projection_hash(s_rt.db)
			if roundtrip_hash != mortal_hash:
				roundtrip_diffs = _diff_dbs(s_m.db, s_rt.db)

	# 2. Observer run (4 seasons) — union observer-only fields (w_observer_state, observer_watched, etc.).
	var s_o := GameSession.new(gd, LlmService.new(gd), tree_m)
	s_o.ratings_background = false
	var init_o: Dictionary = s_o.new_game(seed_v, {}, null, "observer")
	if not bool(init_o.get("ok", false)):
		printerr("ERROR: observer new_game failed: %s" % str(init_o))
		return 1
	for _j in observer_seasons:
		s_o.observer_step("10x")
	s_o.to_dict(false)
	_scan_live_db(s_o.db, table_stats, world_records, money_records, observer_counts)

	# Assemble final table census
	var finalized_tables: Dictionary = {}
	var table_names: Array = WorldDB.TABLES.keys()
	table_names.sort()
	for raw_t in table_names:
		var t: String = str(raw_t)
		var fdict: Dictionary = _finalize_field_stats(table_stats.get(t, {}) as Dictionary)
		finalized_tables[t] = {
			"id_prefix": str(WorldDB.TABLES[t]),
			"mortal_record_count": int(mortal_counts.get(t, 0)),
			"observer_record_count": int(observer_counts.get(t, 0)),
			"field_count": fdict.size(),
			"fields": fdict,
		}

	var finalized_world_recs: Dictionary = {}
	var w_keys: Array = world_records.keys()
	w_keys.sort()
	for wk in w_keys:
		finalized_world_recs[str(wk)] = _finalize_field_stats(world_records[wk] as Dictionary)

	var finalized_money_recs: Dictionary = {}
	var m_keys: Array = money_records.keys()
	m_keys.sort()
	for mk in m_keys:
		finalized_money_recs[str(mk)] = _finalize_field_stats(money_records[mk] as Dictionary)

	var people_fields: Array = (finalized_tables["people"]["fields"] as Dictionary).keys()
	var items_fields: Array = (finalized_tables["items"]["fields"] as Dictionary).keys()
	var ap_defaults: Dictionary = frontend_default["observer_auto_pause"] as Dictionary
	var ap_keys: Array = ap_defaults.keys()
	ap_keys.sort()
	var fe_keys: Array = frontend_default.keys()
	fe_keys.sort()

	var census: Dictionary = {
		"schema_version": 1,
		"oracle_worktree": "my-game-oracle",
		"oracle_commit": "ec1fde9a9",
		"sources_sampled": [
			{"mode": "mortal", "seed": seed_v, "seasons": mortal_seasons},
			{"mode": "observer", "seed": seed_v, "seasons": observer_seasons},
		],
		"table_count": table_names.size(),
		"tables_order": table_names,
		"people_field_count": people_fields.size(),
		"people_fields": people_fields,
		"items_field_count": items_fields.size(),
		"items_fields": items_fields,
		"world_db_tables": finalized_tables,
		"world_named_records": finalized_world_recs,
		"money_record_shapes": finalized_money_recs,
		"compacted_db_to_dict": compacted_info,
		"session_save_envelope": {
			"top_level_key_count": envelope_info.size(),
			"top_level": envelope_info,
			"last_death": last_death_info,
			"knowledge": knowledge_info,
			"retreat_wake_prefs": retreat_prefs_info,
		},
		"frontend_block": {
			"top_level_key_count": fe_keys.size(),
			"top_level_keys": fe_keys,
			"legacy_aliases": {"map_lens": "observer_map_lens"},
			"defaults": frontend_default,
			"allowed_enums": {
				"observer_last_run_speed": Array(GameSession.FRONTEND_OBSERVER_SPEEDS),
				"observer_auto_pause_presets": Array(GameSession.FRONTEND_AUTO_PAUSE_PRESETS),
				"map_traveler_filter": Array(GameSession.FRONTEND_TRAVELER_FILTERS),
				"observer_map_lens": Array(GameSession.FRONTEND_MAP_LENSES),
				"observer_auto_pause_trigger_keys": Array(GameSession.FRONTEND_AUTO_PAUSE_TRIGGER_KEYS),
			},
			"observer_auto_pause_key_count": ap_keys.size(),
			"observer_auto_pause_keys": ap_keys,
			"observer_auto_pause_trigger_count": GameSession.FRONTEND_AUTO_PAUSE_TRIGGER_KEYS.size(),
		},
		"prestate_file": {
			"path": "v2/tests/sim-oracle-tests/fixtures/y200_prestate.json",
			"format": "full_precision_compact_json_save_store_v3",
			"bytes": prestate_bytes,
			"mib": snappedf(float(prestate_bytes) / 1048576.0, 0.001),
			"gzip_bytes": prestate_gz_bytes,
			"gzip_mib": snappedf(float(prestate_gz_bytes) / 1048576.0, 0.001),
			"within_15mib_raw": prestate_bytes <= MAX_PRESTATE_BYTES,
			"within_15mib_gzip": prestate_gz_bytes <= MAX_PRESTATE_BYTES,
			"seed": seed_v,
			"mode": "mortal",
			"seasons_elapsed": mortal_seasons,
			"year": mortal_year,
			"season": mortal_season,
			"rng_state": mortal_rng_state,
			"sim_projection_hash": mortal_hash,
			"table_counts": mortal_table_counts,
			"roundtrip_parse_ok": parse_err == OK,
			"roundtrip_load_ok": roundtrip_ok,
			"roundtrip_hash_match": roundtrip_ok and roundtrip_hash == mortal_hash,
			"roundtrip_hash": roundtrip_hash,
			"roundtrip_diffs": roundtrip_diffs,
			"roundtrip_lines": roundtrip_lines,
		},
		"elapsed_ms": Time.get_ticks_msec() - t0,
	}

	if not _write_text(out_census, JSON.stringify(census, "  ", false, true) + "\n"):
		return 1

	print("STATE_CENSUS_OK")
	print("  tables: %d" % table_names.size())
	print("  people_fields_live: %d" % people_fields.size())
	print("  items_fields_live: %d" % items_fields.size())
	print("  world_named_records: %s" % str(w_keys))
	print("  session_envelope_keys: %d" % envelope_info.size())
	print("  frontend_top_keys: %d, observer_auto_pause_keys: %d (triggers=%d)" % [
		fe_keys.size(), ap_keys.size(), GameSession.FRONTEND_AUTO_PAUSE_TRIGGER_KEYS.size()
	])
	print("  prestate: %d bytes (%.3f MiB raw, %.3f MiB gzip), Y%d S%d, roundtrip_ok=%s, hash_match=%s" % [
		prestate_bytes,
		float(prestate_bytes) / 1048576.0,
		float(prestate_gz_bytes) / 1048576.0,
		mortal_year,
		mortal_season,
		str(roundtrip_ok),
		str(roundtrip_ok and roundtrip_hash == mortal_hash),
	])
	if not roundtrip_diffs.is_empty():
		print("  roundtrip_diffs (%d): %s" % [roundtrip_diffs.size(), str(roundtrip_diffs)])
	print("  elapsed_ms: %d" % (Time.get_ticks_msec() - t0))
	return 0 if roundtrip_ok else 1
