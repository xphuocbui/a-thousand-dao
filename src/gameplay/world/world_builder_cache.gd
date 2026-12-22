class_name WorldBuilderCache
extends RefCounted
## Content-hashed, Zstd-compressed binary cache for the seed-independent prefix of
## [WorldBuilder.generate] (`_step_base` through `_step_ties`, including all authored
## [CastBuilds] builds). Seed-dependent `bt_fate` and `talisman_pouch` rolls are re-applied
## per `game_seed` after restore so every seed produces bit-identical [WorldDB] state.

## Bump whenever prefix caching semantics or payload layout changes.
const PREFIX_CACHE_VERSION := 2
## Cache file prefix under `DataBinCache.cache_dir()`.
const CACHE_PREFIX := "cast_builds_prebaked_"
## Max stale prefix snapshots retained on disk.
const MAX_CACHE_FILES := 4
## Skip disk caching for tiny synthetic test fixtures below this total history people count.
const MIN_CACHE_PEOPLE := 200


## Returns the absolute disk cache path for a prefix [param fingerprint].
static func cache_path(fingerprint: String) -> String:
	return DataBinCache.cache_dir().path_join("%s%s.bin" % [CACHE_PREFIX, fingerprint])


## Computes the content-addressed fingerprint for the seed-independent [WorldBuilder] prefix,
## or returns `""` when caching is disabled, [param gd] is not a frozen canonical disk load of
## `res://assets/data`, [param wb]._tree is not the default [DaoDoTree], or the world data contains
## seed-sensitive cast entries.
static func prefix_fingerprint(gd: GameData, wb: WorldBuilder) -> String:
	if DataBinCache.is_disabled() or gd == null or gd.registry == null or wb == null or wb._tree == null:
		return ""
	if not gd.is_frozen() or not gd.registry.is_canonical_disk_dir("res://assets/data"):
		return ""
	if wb._tree != DaoDoTree.load_map(gd):
		return ""
	var hist: Dictionary = wb._hist
	var raw_people: Variant = hist.get("people", null)
	var raw_cb: Variant = hist.get("cast_builds", null)
	if not (raw_people is Array) or not (raw_cb is Dictionary):
		return ""
	var people: Array = raw_people as Array
	if people.size() < MIN_CACHE_PEOPLE:
		return ""
	var cast_builds: Dictionary = raw_cb as Dictionary
	if not _all_living_cast_seed_clean(gd, people, cast_builds):
		return ""
	var data_fp: String = DataBinCache.fingerprint_res_data("res://assets/data")
	if data_fp.is_empty():
		return ""
	var code_sig: String = WorldCacheBin.world_code_version_sig()
	var mem_key: String = _mem_key(gd, hist, wb._cd)
	var parts := PackedStringArray([
		"wb_prefix_v%d" % PREFIX_CACHE_VERSION,
		DataBinCache.godot_version_sig(),
		data_fp,
		code_sig,
		mem_key,
	])
	return "\n".join(parts).sha256_text().substr(0, 24)


## Restores the seed-independent prefix through `_step_ties()` from disk cache (or bakes and
## publishes it on cache miss), then applies `wb._seed`-dependent `bt_fate` and `talisman_pouch`
## rolls. Falls back cleanly to uncached prefix execution on any mismatch or error.
static func run_or_restore_prefix(wb: WorldBuilder) -> void:
	var fp: String = prefix_fingerprint(wb._gd, wb)
	if fp.is_empty():
		_run_prefix_steps(wb)
		return
	var spy: int = maxi(1, int(wb._gd.cultivation_rules().get("seasons_per_year", 4)))
	var cpath: String = cache_path(fp)
	var cached_v: Variant = DataBinCache.read_zstd_var(cpath, PREFIX_CACHE_VERSION)
	if cached_v is Dictionary and _restore_payload(wb, cached_v as Dictionary):
		return
	# Cold bake with empty game_seed so the persisted snapshot carries zero seed-specific state.
	var saved_seed: String = wb._seed
	var unk_before: int = CastBuilds.unknown_ids.size()
	wb._seed = ""
	wb._builds.trait_seed = ""
	_run_prefix_steps(wb)
	wb._seed = saved_seed
	wb._builds.trait_seed = saved_seed
	if not wb.errors.is_empty():
		return
	var fate_entries: Array = _collect_fate_entries(wb)
	var talisman_entries: Array = _collect_talisman_entries(wb)
	if CastBuilds.unknown_ids.size() == unk_before:
		var region_ids: Dictionary = {}
		for rid in wb._cd.regions:
			var r: Dictionary = wb._cd.regions[rid] as Dictionary
			region_ids[int(rid)] = str(r.get("_db", ""))
		var payload: Dictionary = {
			"db_snap": wb._db.to_dict(true),
			"place_ids": wb.place_ids.duplicate(),
			"sect_ids": wb.sect_ids.duplicate(),
			"person_ids": wb.person_ids.duplicate(),
			"region_ids": region_ids,
			"fate_entries": fate_entries,
			"talisman_entries": talisman_entries,
		}
		DataBinCache.write_zstd_var(cpath, payload, PREFIX_CACHE_VERSION, CACHE_PREFIX, MAX_CACHE_FILES)
	_apply_cast_fates(wb._db, fate_entries, saved_seed)
	if not _apply_talisman_pouches(wb, talisman_entries):
		_reset_and_run_uncached(wb, spy, saved_seed)


static func _run_prefix_steps(wb: WorldBuilder) -> void:
	wb._step_base()
	wb._step_sects()
	wb._step_history()
	wb._step_cast()
	wb._step_beasts()
	wb._step_cast_legendary_items()
	wb._step_ties()


static func _reset_and_run_uncached(wb: WorldBuilder, spy: int, saved_seed: String) -> void:
	wb._db = WorldDB.new()
	wb._builds = BuildGenerator.new(wb._gd, wb._tree, wb._db)
	wb._builds.trait_seed = saved_seed
	wb.place_ids.clear()
	wb.sect_ids.clear()
	wb.person_ids.clear()
	wb.errors.clear()
	for rid in wb._cd.regions:
		(wb._cd.regions[rid] as Dictionary).erase("_db")
	Ties.set_now(wb._db, wb.current_year * spy)
	_run_prefix_steps(wb)


static func _restore_payload(wb: WorldBuilder, payload: Dictionary) -> bool:
	for req_k in ["db_snap", "place_ids", "sect_ids", "person_ids", "region_ids", "fate_entries", "talisman_entries"]:
		if not payload.has(req_k):
			return false
	var restored_db: WorldDB = WorldDB.from_dict(payload["db_snap"] as Dictionary, false, true)
	if restored_db == null:
		return false
	var saved_seed: String = wb._seed
	var spy: int = maxi(1, int(wb._gd.cultivation_rules().get("seasons_per_year", 4)))
	wb._db = restored_db
	wb._builds = BuildGenerator.new(wb._gd, wb._tree, wb._db)
	wb._builds.trait_seed = saved_seed
	wb.place_ids = (payload["place_ids"] as Dictionary).duplicate()
	wb.sect_ids = (payload["sect_ids"] as Dictionary).duplicate()
	wb.person_ids = (payload["person_ids"] as Dictionary).duplicate()
	var region_ids: Dictionary = payload["region_ids"] as Dictionary
	for rid in region_ids:
		if wb._cd.regions.has(rid):
			(wb._cd.regions[rid] as Dictionary)["_db"] = str(region_ids[rid])
	_apply_cast_fates(wb._db, payload["fate_entries"] as Array, saved_seed)
	if not _apply_talisman_pouches(wb, payload["talisman_entries"] as Array):
		_reset_and_run_uncached(wb, spy, saved_seed)
	return true


static func _all_living_cast_seed_clean(gd: GameData, people: Array, cast_builds: Dictionary) -> bool:
	for p_v in people:
		if not (p_v is Dictionary):
			return false
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pkey: String = str(p.get("key", ""))
		if not cast_builds.has(pkey):
			return false
		var b_v: Variant = cast_builds[pkey]
		if not (b_v is Dictionary) or (b_v as Dictionary).is_empty():
			return false
		var b: Dictionary = b_v as Dictionary
		var r_idx: int = maxi(gd.realm_index(str(p.get("realm", ""))), 0)
		if (
			r_idx >= 2
			and not b.has("ways_unlocked")
			and not p.has("ways_unlocked")
			and bool(b.get("roll_dao_way", true))
		):
			var raw_sd: Variant = b.get("scripted_dao", p.get("scripted_dao", null))
			if not (raw_sd is Dictionary) or (raw_sd as Dictionary).is_empty():
				return false
	return true


static func _collect_fate_entries(wb: WorldBuilder) -> Array:
	var gd: GameData = wb._gd
	var age_mins: Array = gd.world_gen().get("people", {}).get("age_min_by_realm", [])
	var q0: Array = ProgressionEdges.config(gd).npc.get("fate_start_share", [])
	var max_realm: int = gd.realms().size() - 1
	var cast_builds: Dictionary = wb._hist.get("cast_builds", {}) as Dictionary
	var out: Array = []
	for p_v in wb._hist.get("people", []) as Array:
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pkey: String = str(p.get("key", ""))
		var b: Dictionary = cast_builds.get(pkey, {}) as Dictionary
		if b.is_empty():
			continue
		var r_idx: int = maxi(gd.realm_index(str(p.get("realm", ""))), 0)
		if r_idx >= max_realm:
			continue
		var stage: int = clampi(int(b.get("stage", 0)), 0, gd.stage_count(r_idx) - 1)
		var age: float = float(wb.current_year - int(p.get("born", 0)))
		var min_age: float = float(age_mins[r_idx]) if r_idx < age_mins.size() else 0.0
		var is_mature: bool = age > min_age + BuildGenerator.realm_climb_years(gd, r_idx)
		var is_peak: bool = stage == gd.stage_count(r_idx) - 1
		if not (is_peak or is_mature):
			continue
		if ProgressionEdges.authored_fate(p, r_idx) != null:
			continue
		var custom_q_raw: Variant = b.get("bt_fate_chance", p.get("bt_fate_chance", null))
		var custom_q: float = float(custom_q_raw) if custom_q_raw != null else -1.0
		if custom_q < 0.0 and r_idx >= q0.size():
			continue
		var q_eff: float = clampf(custom_q, 0.0, 1.0) if custom_q >= 0.0 else float(q0[r_idx])
		var pid: String = str(wb.person_ids.get(pkey, ""))
		if pid != "":
			out.append({"pid": pid, "key": pkey, "realm": r_idx, "q": q_eff})
	return out


static func _collect_talisman_entries(wb: WorldBuilder) -> Array:
	var out: Array = []
	for p_v in wb._hist.get("people", []) as Array:
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var pid: String = str(wb.person_ids.get(str(p.get("key", "")), ""))
		if pid == "":
			continue
		var rec: Dictionary = wb._db.peek_record("people", pid)
		var pouch_v: Variant = rec.get("talisman_pouch", null)
		if pouch_v is Array and not (pouch_v as Array).is_empty():
			out.append({"pid": pid, "old_ids": (pouch_v as Array).duplicate()})
	return out


static func _apply_cast_fates(db: WorldDB, fate_entries: Array, game_seed: String) -> void:
	for entry_v in fate_entries:
		var entry: Dictionary = entry_v as Dictionary
		var rec: Dictionary = db.get_record("people", str(entry["pid"]))
		if rec.is_empty():
			continue
		var fate_rng := RandomNumberGenerator.new()
		fate_rng.seed = RngUtils.stable_hash("%s:cast_fate:%s" % [game_seed, str(entry["key"])])
		rec["bt_fate"] = {"realm": int(entry["realm"]), "ok": fate_rng.randf() < float(entry["q"])}
		db.put("people", rec)


static func _apply_talisman_pouches(wb: WorldBuilder, talisman_entries: Array) -> bool:
	var db: WorldDB = wb._db
	for entry_v in talisman_entries:
		var entry: Dictionary = entry_v as Dictionary
		var pid: String = str(entry["pid"])
		var old_ids: Array = entry["old_ids"] as Array
		var rec: Dictionary = db.get_record("people", pid)
		if rec.is_empty():
			return false
		var c := Character.from_dict(rec)
		c.talisman_pouch = []
		var tmp_db := WorldDB.new()
		for eq_id_v in c.equipped:
			var eq_id: String = str(eq_id_v)
			var eq_it: Dictionary = db.peek_record("items", eq_id)
			if not eq_it.is_empty():
				tmp_db.put("items", eq_it)
		var new_ids: Array = BuildGenerator.populate_talisman_pouch(c, wb._gd, tmp_db, wb._items, wb._seed, false)
		if new_ids.size() != old_ids.size():
			return false
		for i in old_ids.size():
			var oid: String = str(old_ids[i])
			var nit: Dictionary = tmp_db.get_record("items", str(new_ids[i])).duplicate(true)
			nit["id"] = oid
			db.put("items", nit)
		rec["talisman_pouch"] = old_ids.duplicate()
		db.put("people", rec)
	return true


static func _mem_key(gd: GameData, hist: Dictionary, cd: ContinentData) -> String:
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var wg: Dictionary = gd.world_gen()
	var parts := PackedStringArray([
		str(hist.get("data_version", "")),
		str(hist.get("world_data_version", 0)),
		str(hist.get("start_year", 0)),
		str((hist.get("people", []) as Array).size()),
		str((hist.get("cast_builds", {}) as Dictionary).size()),
		str((hist.get("sects", []) as Array).size()),
		str((hist.get("fallen_sects", []) as Array).size()),
		str((hist.get("events", []) as Array).size()),
		str((hist.get("beasts", []) as Array).size()),
		str((hist.get("ties", []) as Array).size()),
		str((hist.get("legendary_items", []) as Array).size()),
		str(cont.get("map_version", "")),
		str(cont.get("grid_file", "")),
		str(cont.get("qi_file", "")),
		str(cd.places.size()),
		str(cd.regions.size()),
		str(cd.routes.size()),
		str(gd.realms().size()),
		str(gd.named_items().size()),
		str(gd.cultivation_rules().get("seasons_per_year", 4)),
		JSON.stringify(wg.get("continent", {}).get("authored_rank", {}), "", true, true),
		JSON.stringify(wg.get("npc_builds", {}), "", true, true),
		JSON.stringify(wg.get("sects", {}).get("alignments", []), "", true, true),
		JSON.stringify(wg.get("people", {}).get("age_min_by_realm", []), "", true, true),
		JSON.stringify(gd.file(Talismans.CONFIG_FILE) if gd.registry.has_file(Talismans.CONFIG_FILE) else {}, "", true, true),
		JSON.stringify(gd.file("character_edges") if gd.registry.has_file("character_edges") else {}, "", true, true),
		JSON.stringify(gd.file(MapWorks.DATA_FILE) if gd.registry.has_file(MapWorks.DATA_FILE) else {}, "", true, true),
		JSON.stringify(gd.file(WorldBuilder.TRAVEL_FILE) if gd.registry.has_file(WorldBuilder.TRAVEL_FILE) else {}, "", true, true),
	])
	return "\n".join(parts).sha256_text().substr(0, 24)
