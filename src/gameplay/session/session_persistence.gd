extends RefCounted
## Session serialization, save/load pre-mutation validation, and SAVE_VERSION migrations (ADR-0011, ADR-0006).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession].

const SAVE_VERSION := 3
const SAVE_VERSIONS_READ := [3]


static func _err(msg: String) -> Dictionary:
	return {"ok": false, "lines": [msg]}


static func _is_finite_num(v: Variant) -> bool:
	var t: int = typeof(v)
	return (t == TYPE_INT or t == TYPE_FLOAT) and not is_nan(float(v)) and not is_inf(float(v))


static func _drain_batch(s: Object, batch: SeasonBatch) -> Dictionary:
	if batch == null:
		return {}
	s._complete_batch(batch)
	return batch.results_to_dict()


## Whole session as a JSON-safe Dictionary (ADR-0011 Sections 3-5).
## Defaults [param copy_tables] to true for full deep-copy isolation; disk-save paths writing
## straight to [method SaveStore.write] without mutating table records may pass false (ADR-0011 D4).
## Job. One at a time, off the main thread (ADR-0006).
static func to_dict(s: Object, copy_tables: bool = true) -> Dictionary:
	s.sync_player(false)
	s.multi_end()
	return {
		"version": SAVE_VERSION,
		"seed": str(s.seed_value),
		"rng_state": str(s.rng.state),
		"rng_seed": str(s.rng.seed),
		"year": s.year,
		"season": s.season,
		"player_id": s.player.id,
		"db": s.db.to_dict(copy_tables),
		"pending_event": s.pending_event.duplicate(true),
		"pending_meta": s.pending_meta.duplicate(true),
		"pending_mercy": s.pending_mercy.duplicate(true),
		"pending_perk_offer": s.pending_perk_offer.duplicate(true),
		"pending_perk_context": s.pending_perk_context,
		"pending_way_glimpse": s.pending_way_glimpse.duplicate(true),
		"life_over": s.life_over,
		"epitaph": s.epitaph_text,
		"cheated": s.cheated,
		"edge": s.edge,
		"co_duyen_used": s.co_duyen_used.duplicate(true),
		"season_time_used": s.season_time_used,
		"knowledge": s.knowledge.to_dict() if s.knowledge != null else {},
		"rating_pending": _drain_batch(s, s._rating_prev),
		"rating_current": _drain_batch(s, s._rating_batch),
		"playthrough_mode": s.playthrough_mode,
		"playthrough_id": s.playthrough_id,
		"playthrough_status": s.playthrough_status,
		"karma": s.karma,
		"k_new_this_life": s.k_new_this_life,
		"start_realm_this_life": s.start_realm_this_life,
		"is_heir_life": s.is_heir_life,
		"continue_generation": s.continue_generation,
		"fated_continue_generation": s.fated_continue_generation,
		"heir_baselines": normalize_heir_baselines(s.heir_baselines),
		"death_reloaded": s.death_reloaded,
		"past_ties": s.past_ties.duplicate(true),
		"recognition_used": s.recognition_used,
		"tribulation_enabled": s.tribulation_enabled,
		"pending_tribulation_reward": s.pending_tribulation_reward.duplicate(true),
		"last_death":
		{
			"player_id": s._last_death_player_id,
			"killer": s._last_death_killer,
			"disciples": s._last_death_disciples.duplicate(true),
			"sect_id": s._last_death_sect_id,
			"region_id": s._last_death_region_id,
			"surname": s._last_death_surname,
			"karma_earned": s._last_death_karma_earned,
			"natal_beast_id": s._last_death_natal_beast_id,
			"estate_held": s._last_death_estate_held,
			"default_heir": s._last_death_default_heir,
		},
	}


## Validates the serialized WorldDB structure before calling [method WorldDB.from_dict] (ADR-0011 Section 3).
static func validate_db_dict(raw_db: Dictionary) -> String:
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return "Save database is missing a valid 'tables' object."
	if raw_db.has("next_id") and not (raw_db["next_id"] is Dictionary):
		return "Save database 'next_id' must be a Dictionary."
	var raw_tables: Dictionary = raw_tables_v
	for t in WorldDB.TABLES.keys():
		if not raw_tables.has(t):
			continue
		if not (raw_tables[t] is Dictionary):
			return "Save table '%s' must be a Dictionary." % t
		var tbl: Dictionary = raw_tables[t]
		for k in tbl:
			if not (k is String) or str(k) == "":
				return "Save table '%s' contains an invalid record key." % t
			if not (tbl[k] is Dictionary):
				return "Save record '%s' in table '%s' must be a Dictionary." % [str(k), t]
			var rid_v: Variant = (tbl[k] as Dictionary).get("id", null)
			if not (rid_v is String) or str(rid_v) != str(k):
				return "Save record '%s' in table '%s' has mismatched or missing id." % [str(k), t]
	return ""


## Job. Serializes this session directly to [param store] under [param slot] using zero-copy
## `to_dict(false)` (ADR-0011 D4). Optional [param extra_fields] (e.g. `"frontend"`) are
## attached to the transient outer envelope only; live table records are never mutated.
## Returns [constant OK] or a Godot [enum Error].
static func save_to_store(s: Object, store: SaveStore, slot: String, extra_fields: Dictionary = {}) -> int:
	if store == null or s.db == null or s.player == null:
		return ERR_INVALID_PARAMETER
	var doc: Dictionary = to_dict(s, false)
	for k in extra_fields:
		if str(k) != "db":
			doc[k] = extra_fields[k]
	return store.write(slot, doc)


## Job. Reads [param slot] from [param store] and restores it via zero-copy `load_dict(parsed, true)`
## because [method SaveStore.read] hands over a freshly parsed JSON tree owned exclusively by this load (ADR-0011 D4).
static func load_from_store(s: Object, store: SaveStore, slot: String) -> Dictionary:
	if store == null:
		return _err("Save store is not configured.")
	var parsed: Variant = store.read(slot)
	if not (parsed is Dictionary):
		return _err("Cannot read save '%s'." % slot)
	return load_dict(s, parsed, true)


## Restores a session saved by [method to_dict] with strict pre-mutation validation (ADR-0011 Sections 3-5).
## Returns {ok, lines}. On failure, no session fields are mutated and running rating batches are untouched.
## Defaults [param owns_dict] to false so caller mutations cannot alias live WorldDB records; disk-load paths
## handing over a freshly JSON-parsed dictionary owned exclusively by this load may pass true (ADR-0011 D4).
## Job. One at a time, off the main thread (ADR-0006).
static func load_dict(s: Object, d: Variant, owns_dict: bool = false) -> Dictionary:
	# 1(a). Root Dictionary and exact-integer version gate.
	if not (d is Dictionary):
		return _err("Save data must be a Dictionary.")
	var data: Dictionary = d
	var raw_ver: Variant = data.get("version", null)
	if not data.has("version") or not DataRegistry.is_json_int(raw_ver):
		return _err("Save version %s is not supported." % str(raw_ver))
	var ver: int = int(raw_ver)
	if ver == 2:
		return _err("This save uses the old 300-level ladder and cannot be loaded.")
	if not SAVE_VERSIONS_READ.has(ver):
		return _err("Save version %s is not supported." % str(ver))

	# 1(b). Required envelope keys and 64-bit integer string/number checks.
	for req_k in ["seed", "rng_seed", "rng_state", "year", "season", "player_id", "db"]:
		if not data.has(req_k):
			return _err("Save is missing required field '%s'." % req_k)
	var i64_vals: Dictionary = {}
	for k64 in ["seed", "rng_seed", "rng_state"]:
		var pk: Dictionary = SeasonBatch._parse_int64(data[k64])
		if not bool(pk.ok):
			return _err("Save has invalid '%s'." % k64)
		i64_vals[k64] = int(pk.value)
	for ik in ["year", "season"]:
		if not DataRegistry.is_json_int(data[ik]):
			return _err("Save has invalid '%s'." % ik)
	if not (data["player_id"] is String) or str(data["player_id"]) == "":
		return _err("Save has invalid 'player_id'.")
	if not (data["db"] is Dictionary):
		return _err("Save has invalid 'db'.")
	var pid: String = str(data["player_id"])
	var raw_db: Dictionary = data["db"]

	# 1(c). Fail-closed fast-path w_meta pre-check BEFORE WorldDB.from_dict().
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return _err("Save database is missing a valid 'tables' object.")
	var raw_tables: Dictionary = raw_tables_v
	var raw_world_v: Variant = raw_tables.get("world", {})
	if not (raw_world_v is Dictionary):
		return _err("Save database has an invalid 'world' table.")
	var raw_meta_v: Variant = (raw_world_v as Dictionary).get("w_meta", null)
	if raw_meta_v != null and not (raw_meta_v is Dictionary):
		return _err("Save database has an invalid 'w_meta' record.")
	var meta: Dictionary = raw_meta_v as Dictionary if raw_meta_v is Dictionary else {}

	var has_reg: bool = s.gd != null and s.gd.registry != null
	var map_now: String = (
		str(s.gd.file(ContinentData.DATA_FILE).get("map_version", ""))
		if (has_reg and s.gd.registry.has_file(ContinentData.DATA_FILE))
		else ""
	)
	var prov_now: int = (
		int(s.gd.file(Provinces.FILE).get("provinces_version", 0))
		if (has_reg and s.gd.registry.has_file(Provinces.FILE))
		else 0
	)
	var wdv_now: int = (
		int(s.gd.file("world_history").get("world_data_version", 0))
		if (has_reg and s.gd.registry.has_file("world_history"))
		else 0
	)
	if (map_now != "" or prov_now > 0 or wdv_now > 0) and meta.is_empty():
		return _err("This save is missing world metadata (w_meta) and cannot be loaded.")
	if map_now != "":
		var meta_map: String = str(meta.get("map_version", "")) if meta.get("map_version", null) is String else ""
		if meta_map != map_now:
			return _err(
				(
					"This save was made on map version %s; this game has map version %s. It cannot be loaded."
					% [meta_map if meta_map != "" else "?", map_now]
				)
			)
	if prov_now > 0:
		var mp: Variant = meta.get("provinces_version", null)
		if not DataRegistry.is_json_int(mp) or int(mp) != prov_now:
			return _err(
				(
					"This save was made before provinces were part of the world (provinces version %s; this game has %d). It cannot be loaded."
					% [str(int(mp)) if DataRegistry.is_json_int(mp) else str(mp), prov_now]
				)
			)
	if wdv_now > 0:
		var mw: Variant = meta.get("world_data_version", null)
		if not DataRegistry.is_json_int(mw) or int(mw) != wdv_now:
			return _err(
				(
					"This save was made with world data version %s; this game has %d. It cannot be loaded."
					% [str(int(mw)) if DataRegistry.is_json_int(mw) else str(mw), wdv_now]
				)
			)

	# 1(d). Structural validation across all remaining deserializers and state-tuple invariants (pre-mutation).
	var db_err: String = validate_db_dict(raw_db)
	if db_err != "":
		return _err(db_err)
	var raw_people_v: Variant = raw_tables.get("people", null)
	if not (raw_people_v is Dictionary) or not (raw_people_v as Dictionary).has(pid):
		return _err("Save references missing player '%s'." % pid)
	var raw_player_rec: Dictionary = (raw_people_v as Dictionary)[pid]
	var char_err: String = Character.validate_dict(raw_player_rec)
	if char_err != "":
		return _err("Save has invalid player record: %s" % char_err)

	for dk in [
		"pending_event",
		"pending_meta",
		"pending_mercy",
		"pending_way_glimpse",
		"pending_tribulation_reward",
		"last_death",
		"knowledge",
		"rating_pending",
		"rating_current",
		"co_duyen_used",
		"heir_baselines"
	]:
		if data.has(dk) and not (data[dk] is Dictionary):
			return _err("Save field '%s' must be a Dictionary." % dk)
	if data.has("heir_baselines"):
		for hbk in (data["heir_baselines"] as Dictionary).keys():
			if not _is_finite_num((data["heir_baselines"] as Dictionary)[hbk]):
				return _err("Save field 'heir_baselines.%s' must be a finite number." % str(hbk))
	if data.has("past_ties") and not (data["past_ties"] is Array):
		return _err("Save field 'past_ties' must be an Array.")
	if data.has("life_over") and not (data["life_over"] is bool):
		return _err("Save field 'life_over' must be a bool.")
	if data.has("playthrough_id") and not (data["playthrough_id"] is String):
		return _err("Save field 'playthrough_id' must be a String.")
	for int_key in [
		"karma",
		"k_new_this_life",
		"start_realm_this_life",
		"recognition_used",
		"continue_generation",
		"fated_continue_generation"
	]:
		if data.has(int_key) and not DataRegistry.is_json_int(data[int_key]):
			return _err("Save field '%s' must be an exact integer." % int_key)
	if data.has("season_time_used") and not _is_finite_num(data["season_time_used"]):
		return _err("Save field 'season_time_used' must be a finite number.")

	var raw_ld: Dictionary = Dictionary(data.get("last_death", {}))
	if raw_ld.has("disciples") and not (raw_ld["disciples"] is Array):
		return _err("Save field 'last_death.disciples' must be an Array.")
	if raw_ld.has("karma_earned") and not DataRegistry.is_json_int(raw_ld["karma_earned"]):
		return _err("Save field 'last_death.karma_earned' must be an exact integer.")
	for ld_sk in ["natal_beast_id", "default_heir"]:
		if raw_ld.has(ld_sk) and not (raw_ld[ld_sk] is String):
			return _err("Save field 'last_death.%s' must be a String." % ld_sk)
	if raw_ld.has("estate_held") and not (raw_ld["estate_held"] is bool):
		return _err("Save field 'last_death.estate_held' must be a bool.")

	var parsed_co_duyen: Dictionary = {}
	if data.has("co_duyen_used"):
		var raw_cdu: Dictionary = data["co_duyen_used"]
		for k in raw_cdu.keys():
			var pk: Dictionary = SeasonBatch._parse_int64(k)
			if not bool(pk.ok) or not DataRegistry.is_json_int(raw_cdu[k]):
				return _err("Save field 'co_duyen_used' has invalid key or count.")
			parsed_co_duyen[int(pk.value)] = maxi(0, int(raw_cdu[k]))

	# State-tuple invariants: (life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context).
	var next_life_over: bool = bool(data.get("life_over", false))
	var player_alive: bool = bool(raw_player_rec.get("alive", true))
	var next_mode: String = KarmicRules.MODE_ONE_LIFE
	if data.has("playthrough_mode"):
		if not (data["playthrough_mode"] is String):
			return _err("Save field 'playthrough_mode' must be a String.")
		next_mode = str(data["playthrough_mode"])
		if next_mode != KarmicRules.MODE_ONE_LIFE and next_mode != KarmicRules.MODE_CONTINUE:
			return _err("Save has unrecognized playthrough_mode '%s'." % next_mode)
	var next_status: String = KarmicRules.STATUS_ENDED if next_life_over else KarmicRules.STATUS_ACTIVE
	if data.has("playthrough_status"):
		if not (data["playthrough_status"] is String):
			return _err("Save field 'playthrough_status' must be a String.")
		next_status = str(data["playthrough_status"])
		if not next_status in [KarmicRules.STATUS_ACTIVE, KarmicRules.STATUS_SUCCESSION, KarmicRules.STATUS_ENDED]:
			return _err("Save has unrecognized playthrough_status '%s'." % next_status)
	if next_status == KarmicRules.STATUS_ACTIVE and (next_life_over or not player_alive):
		return _err(
			(
				"Save has inconsistent active playthrough state (life_over=%s, alive=%s)."
				% [str(next_life_over), str(player_alive)]
			)
		)
	if (
		next_status == KarmicRules.STATUS_SUCCESSION
		and (not next_life_over or next_mode != KarmicRules.MODE_CONTINUE or player_alive)
	):
		return _err(
			(
				"Save has inconsistent succession playthrough state (mode=%s, life_over=%s, alive=%s)."
				% [next_mode, str(next_life_over), str(player_alive)]
			)
		)
	if next_status == KarmicRules.STATUS_ENDED and (not next_life_over or player_alive):
		return _err(
			(
				"Save has inconsistent ended playthrough state (life_over=%s, alive=%s)."
				% [str(next_life_over), str(player_alive)]
			)
		)

	var next_perk_offer: Array = []
	if data.has("pending_perk_offer"):
		if not (data["pending_perk_offer"] is Array):
			return _err("Save field 'pending_perk_offer' must be an Array.")
		var has_edges: bool = has_reg and s.gd.registry.has_file("character_edges")
		for perk_v in data["pending_perk_offer"] as Array:
			if not (perk_v is String) or str(perk_v) == "":
				return _err("Save field 'pending_perk_offer' contains an invalid perk id.")
			if has_edges and ProgressionEdges.perk(s.gd, str(perk_v)).is_empty():
				return _err("Save field 'pending_perk_offer' references unknown perk '%s'." % str(perk_v))
			next_perk_offer.append(str(perk_v))
		if not next_perk_offer.is_empty() and (next_life_over or next_status != KarmicRules.STATUS_ACTIVE):
			return _err("Save has non-empty 'pending_perk_offer' on a non-active playthrough.")
	var next_perk_context: String = ""
	if data.has("pending_perk_context"):
		if not (data["pending_perk_context"] is String):
			return _err("Save field 'pending_perk_context' must be a String.")
		next_perk_context = str(data["pending_perk_context"])
		if not next_perk_context in ["", "birth", "heir", "rebirth"]:
			return _err("Save has unrecognized 'pending_perk_context' '%s'." % next_perk_context)

	var wg_chk: Dictionary = _validate_way_glimpse(s, data, has_reg, next_life_over, next_status)
	if not bool(wg_chk.ok):
		return _err(str(wg_chk.error))
	var next_way_glimpse: Dictionary = wg_chk.value

	# MapKnowledge & SeasonBatch validation pre-mutation.
	var loaded_knowledge: MapKnowledge = null
	var kd: Dictionary = Dictionary(data.get("knowledge", {}))
	if not kd.is_empty():
		var max_w: int = MapKnowledge.DEFAULT_MAX_DIM
		var max_h: int = MapKnowledge.DEFAULT_MAX_DIM
		if has_reg and s.gd.registry.has_file(ContinentData.DATA_FILE):
			var gsize: Variant = s.gd.file(ContinentData.DATA_FILE).get("grid", null)
			if gsize is Array and (gsize as Array).size() >= 2:
				max_w = maxi(1, int((gsize as Array)[0]))
				max_h = maxi(1, int((gsize as Array)[1]))
		var k_err: String = MapKnowledge.validate_dict(kd, max_w, max_h)
		if k_err != "":
			return _err("Save has invalid map knowledge: %s" % k_err)
		loaded_knowledge = MapKnowledge.from_dict(kd, max_w, max_h)
		if loaded_knowledge == null:
			return _err("Save has corrupt map knowledge bitset.")

	var pending_ratings_dict: Dictionary = Dictionary(data.get("rating_pending", {}))
	var current_ratings_dict: Dictionary = Dictionary(data.get("rating_current", {}))
	for pair in [["rating_pending", pending_ratings_dict], ["rating_current", current_ratings_dict]]:
		if not (pair[1] as Dictionary).is_empty():
			var r_err: String = SeasonBatch.validate_results(pair[1] as Dictionary)
			if r_err != "":
				return _err("Save has invalid '%s': %s" % [pair[0], r_err])

	var loaded_db: WorldDB = WorldDB.from_dict(raw_db, not owns_dict, true)
	if not loaded_db.has_record("people", pid):
		return _err("Save references missing player '%s'." % pid)

	# --- COMMIT POINT: all pre-mutation checks passed; apply state atomically ---
	s.multi_end()
	s._finish_ratings(false)
	s._player_migrated = false
	s._player_migration_refund_pts = 0
	s._notices = []
	s._events = []
	s.last_rating_batch = {}
	s.last_tribulation = {}
	s.tribulation_prep = {}
	s._bulk_left = -1
	s._bulk_share = 0
	s._bulk_rem = 0
	s._bulk_overshoot = false

	s.seed_value = int(i64_vals["seed"])
	# ADR-0011 Section 4 / deterministic-sim-core Rule 6: assign rng.seed strictly BEFORE signed int64 rng.state.
	s.rng.seed = int(i64_vals["rng_seed"])
	s.rng.state = int(i64_vals["rng_state"])
	s.year = int(data["year"])
	var spy: int = maxi(1, int(s.gd.cultivation_rules().get("seasons_per_year", 4)))
	s.season = clampi(int(data["season"]), 0, spy - 1)
	var old_db_id: int = s.db.get_instance_id() if (s.db != null and s.db != loaded_db) else 0
	s.db = loaded_db
	if old_db_id != 0:
		s.evict_db_caches(old_db_id)

	Ties.migrate(s.gd, s.db, s.year * spy + s.season)
	var load_warnings: Array = []
	var tree_baseline: String = DaoDoTree.BASELINE
	var tree_nodes_map: Dictionary = s.tree.nodes
	var any_tree_realloc: bool = false
	for rec in s.db.all("people"):
		var lc_v: Variant = rec.get("linh_can", null)
		if lc_v is Dictionary and not ((lc_v as Dictionary).has("variants") and (lc_v as Dictionary).has("rolled")):
			rec["linh_can"] = LinhCan.migrate_record(lc_v as Dictionary, s.gd)
		var old_ladder: bool = not rec.has("level")
		if old_ladder:
			Ladder.migrate_record(rec, s.gd)
		if not bool(rec.get("is_beast", false)):
			if not rec.has("techniques"):
				CongPhap.migrate_record(rec, s.db, s.gd)
			if old_ladder:
				rec["tree_nodes"] = []
				rec["tree_points"] = Ladder.points_total(s.gd, int(rec.level))
				rec["tree_baseline"] = ""
			if str(rec.get("tree_baseline", "")) != tree_baseline:
				migrate_tree_record(s, rec)
			if bool(rec.get("_tree_realloc", false)):
				any_tree_realloc = true
			var raw_tn: Variant = rec.get("tree_nodes", null)
			if raw_tn is Array and not (raw_tn as Array).is_empty():
				for n in raw_tn as Array:
					if not tree_nodes_map.has(int(n)):
						prune_removed_tree_nodes(s, rec)
						break
			var raw_ic: Variant = rec.get("insect_colonies", null)
			if (
				(raw_ic is Array and not (raw_ic as Array).is_empty())
				or (not (raw_ic is Array) and bool(rec.get("is_player", false)))
			):
				BeastKeeper.migrate_companion_record(rec, s.gd)
		else:
			if str(rec.get("tree_baseline", "")) != tree_baseline:
				rec["tree_baseline"] = tree_baseline
			BeastKeeper.migrate_companion_record(rec, s.gd)
		var nat_warn: String = migrate_and_sanitize_natal_record(s, rec, spy)
		if nat_warn != "":
			load_warnings.append(nat_warn)
	s._wire()
	if any_tree_realloc:
		reallocate_migrated(s)
	migrate_and_sanitize_talismans(s, data, pid, load_warnings)
	s.player = Character.from_dict(s.db.get_record("people", pid))
	if s.ticker != null:
		s.ticker.player = s.player
	var migrated: bool = s._player_migrated

	s.life_over = next_life_over
	s.pending_event = Dictionary(data.get("pending_event", {})).duplicate(true)
	s.pending_meta = Dictionary(data.get("pending_meta", {})).duplicate(true)
	s.pending_mercy = Dictionary(data.get("pending_mercy", {})).duplicate(true)
	s.pending_perk_offer = next_perk_offer.duplicate(true)
	s.pending_perk_context = next_perk_context
	s.pending_way_glimpse = next_way_glimpse.duplicate(true)
	s.cheated = bool(data.get("cheated", false)) or s.force_cheated
	s.edge = bool(data.get("edge", true))
	if not raw_player_rec.has("has_edge"):
		s.player.has_edge = s.edge
	s.season_time_used = clampf(float(data.get("season_time_used", s.player.season_time_used)), 0.0, 1.0)
	s.player.season_time_used = s.season_time_used
	s.co_duyen_used = parsed_co_duyen
	s.epitaph_text = str(data.get("epitaph", ""))
	s.playthrough_mode = next_mode
	s.playthrough_id = str(data.get("playthrough_id", ""))
	s.playthrough_status = next_status
	s.karma = maxi(0, int(data.get("karma", 0)))
	s.k_new_this_life = maxi(0, int(data.get("k_new_this_life", 0)))
	s.start_realm_this_life = clampi(int(data.get("start_realm_this_life", 0)), 0, maxi(0, s.gd.realms().size() - 1))
	s.is_heir_life = bool(data.get("is_heir_life", false))
	s.continue_generation = maxi(1, int(data.get("continue_generation", 1)))
	s.fated_continue_generation = (
		maxi(0, int(data["fated_continue_generation"]))
		if data.has("fated_continue_generation")
		else (s.continue_generation if s.player.birth_mode == "thien_dinh" else 0)
	)
	s.heir_baselines = normalize_heir_baselines(Dictionary(data.get("heir_baselines", {})))
	s.death_reloaded = bool(data.get("death_reloaded", false))
	s.past_ties = Array(data.get("past_ties", [])).duplicate(true)
	s.recognition_used = clampi(int(data.get("recognition_used", 0)), 0, maxi(0, KarmicRules.recognition_max(s.gd)))
	s.tribulation_enabled = bool(data.get("tribulation_enabled", TribulationRules.is_enabled(s.gd)))
	s.pending_tribulation_reward = Dictionary(data.get("pending_tribulation_reward", {})).duplicate(true)
	s._last_death_player_id = str(raw_ld.get("player_id", ""))
	s._last_death_killer = str(raw_ld.get("killer", ""))
	s._last_death_disciples = Array(raw_ld.get("disciples", [])).duplicate(true)
	s._last_death_sect_id = str(raw_ld.get("sect_id", ""))
	s._last_death_region_id = str(raw_ld.get("region_id", ""))
	s._last_death_surname = str(raw_ld.get("surname", ""))
	s._last_death_karma_earned = maxi(0, int(raw_ld.get("karma_earned", 0)))
	s._last_death_natal_beast_id = str(raw_ld.get("natal_beast_id", ""))
	s._last_death_estate_held = bool(raw_ld.get("estate_held", false))
	s._last_death_default_heir = str(raw_ld.get("default_heir", ""))
	if s.ticker != null:
		s.ticker.past_ties = s.past_ties
		if s._last_death_player_id != "":
			s.ticker.protected_person_ids[s._last_death_player_id] = true

	# Active-life-only post-character grandfathering (ADR-0011 Section 3 Rule 8).
	if not s.life_over and s.player.alive:
		if s.player.known_diagrams.is_empty():
			s._teach_starter_diagram()
		var home_l: Dictionary = s.db.get_record("places", s.player.home_id)
		if not home_l.get("qi", {}).is_empty():
			if str(home_l.get("owner_id", "")) == s.player.id and not home_l.qi.has("abode"):
				home_l.qi["abode"] = {
					"owner": s.player.id,
					"grade": 1,
					"unpaid": 0,
					"pending": 0,
					"state": "open",
					"order": [],
					"dormant": []
				}
				home_l.qi.abode["grade"] = CaveAbode.grade_to_hold(s.gd, home_l.qi, s.player)
			s.start_residence()
			CaveAbode.reconcile(s.gd, home_l.qi, s.player)
		var way_rec: Dictionary = DaoWay.reconcile_character(s.player, s.gd)
		if int(way_rec.get("refunded_points", 0)) > 0:
			load_warnings.append(
				"The Way reconciled removed data: refunded %d point(s)." % int(way_rec.refunded_points)
			)
		s.sync_player()

	if s.event_engine != null:
		s.event_engine.busy = not s.pending_event.is_empty() or not s.pending_mercy.is_empty()
	if not s.life_over and s.playthrough_mode == KarmicRules.MODE_ONE_LIFE:
		if (
			s.playthrough_id == ""
			or Achievements.should_mark_death_reloaded(s.playthrough_mode, s.playthrough_id, s.codex_store)
		):
			s.death_reloaded = true

	s.knowledge = loaded_knowledge
	s.ratings.normalise_loaded()
	if not pending_ratings_dict.is_empty() and not s.life_over and s.ratings_on():
		s._rating_prev = SeasonBatch.from_results(s.ratings, pending_ratings_dict)
	if not s.life_over and s.ratings_on():
		if not current_ratings_dict.is_empty():
			s._rating_batch = SeasonBatch.from_results(s.ratings, current_ratings_dict)
		else:
			s._start_ratings()
	var out: Array = [
		"Loaded %s — %s, %s." % [s.player.name, s.gd.realm_label(s.player.realm_index, s.player.stage), s.clock_label()]
	]
	if migrated:
		out.append(
			(
				"The Đạo Đồ was redrawn: your open Dao marks came back as %d unspent points. %s"
				% [s.player.tree_points, s._start_line()]
			)
		)
	s._reset_utility_talisman_toggles()
	s._bump_state_revision()
	return {"ok": true, "lines": out, "warnings": load_warnings, "newly_earned_achievements": s._check_achievements()}


static func _validate_way_glimpse(
	s: Object, data: Dictionary, has_reg: bool, next_life_over: bool, next_status: String
) -> Dictionary:
	if not data.has("pending_way_glimpse"):
		return {"ok": true, "value": {}}
	var raw_wg: Dictionary = data["pending_way_glimpse"] as Dictionary
	if raw_wg.is_empty():
		return {"ok": true, "value": {}}
	if next_life_over or next_status != KarmicRules.STATUS_ACTIVE:
		return {"ok": false, "error": "Save has non-empty 'pending_way_glimpse' on a non-active playthrough."}
	var wg_realm_v: Variant = raw_wg.get("realm", null)
	if not DataRegistry.is_json_int(wg_realm_v) or int(wg_realm_v) < 0:
		return {"ok": false, "error": "Save field 'pending_way_glimpse.realm' must be a non-negative integer."}
	var wg_offer_v: Variant = raw_wg.get("offer", null)
	if not (wg_offer_v is Array) or (wg_offer_v as Array).is_empty():
		return {"ok": false, "error": "Save field 'pending_way_glimpse.offer' must be a non-empty Array."}
	var has_dao_file: bool = has_reg and s.gd.registry.has_file(DaoWay.DATA_FILE)
	var clean_offer: Array = []
	for w_item in wg_offer_v as Array:
		if not (w_item is String) or (w_item as String).strip_edges() == "":
			return {"ok": false, "error": "Save field 'pending_way_glimpse.offer' contains an invalid Way id."}
		var w_id: String = (w_item as String).strip_edges()
		if has_dao_file and DaoWay.way(s.gd, w_id).is_empty():
			return {"ok": false, "error": "Save field 'pending_way_glimpse.offer' references unknown Way '%s'." % w_id}
		clean_offer.append(w_id)
	var wg_src_v: Variant = raw_wg.get("source_event", "")
	if not (wg_src_v is String):
		return {"ok": false, "error": "Save field 'pending_way_glimpse.source_event' must be a String."}
	var out: Dictionary = {"realm": int(wg_realm_v), "offer": clean_offer, "source_event": str(wg_src_v)}
	if raw_wg.has("rerolls_used"):
		var wg_rr_v: Variant = raw_wg["rerolls_used"]
		if not DataRegistry.is_json_int(wg_rr_v) or int(wg_rr_v) < 0:
			return {
				"ok": false,
				"error": "Save field 'pending_way_glimpse.rerolls_used' must be a non-negative integer.",
			}
		out["rerolls_used"] = int(wg_rr_v)
	if raw_wg.has("slot_key"):
		var wg_sk_v: Variant = raw_wg["slot_key"]
		if not (wg_sk_v is String):
			return {"ok": false, "error": "Save field 'pending_way_glimpse.slot_key' must be a String."}
		var wg_slot_s: String = (wg_sk_v as String).strip_edges()
		if (
			wg_slot_s != ""
			and wg_slot_s != DaoWay.AVATAR_GLIMPSE_KEY
			and not (wg_slot_s.is_valid_int() and wg_slot_s.to_int() >= 0)
		):
			return {"ok": false, "error": "Save field 'pending_way_glimpse.slot_key' is invalid ('%s')." % wg_slot_s}
		if wg_slot_s != "":
			out["slot_key"] = wg_slot_s
	return {"ok": true, "value": out}


## Additive idempotent SAVE_VERSION = 3 migration for legacy `nurtured_id` / `nurture_years` keys and
## orphaned `natal_item_id` sanitization (Artifact Refining Rule 9, AC-AR-13b, ADR-0011).
## Returns a warning string if an orphaned Natal Treasure reference was sanitized (zero heart_demon penalty).
static func migrate_and_sanitize_natal_record(s: Object, rec: Dictionary, spy: int) -> String:
	if bool(rec.get("is_beast", false)):
		return ""
	var has_legacy: bool = rec.has("nurtured_id") or rec.has("nurture_years")
	if not has_legacy:
		var nid_v: Variant = rec.get("natal_item_id", null)
		var nb_v: Variant = rec.get("natal_base_seasons", null)
		var na_v: Variant = rec.get("natal_anchor_season", null)
		var base_ok: bool = (
			typeof(nb_v) in [TYPE_INT, TYPE_FLOAT]
			and int(nb_v) == 0
			and typeof(na_v) in [TYPE_INT, TYPE_FLOAT]
			and int(na_v) == -1
		)
		if base_ok:
			if nid_v is String and (nid_v as String) == "":
				var ns_v: Variant = rec.get("natal_seasons", null)
				if (
					typeof(ns_v) in [TYPE_INT, TYPE_FLOAT]
					and int(ns_v) >= 0
					and typeof(rec.get("natal_paused", null)) == TYPE_BOOL
				):
					rec["natal_seasons"] = int(ns_v)
					rec["natal_base_seasons"] = 0
					rec["natal_anchor_season"] = -1
					return ""
			elif nid_v == null and not rec.has("natal_seasons") and not rec.has("natal_paused"):
				rec["natal_base_seasons"] = 0
				rec["natal_anchor_season"] = -1
				return ""
	if rec.has("natal_item_id") or rec.has("natal_seasons") or rec.has("natal_paused"):
		rec["natal_item_id"] = str(rec.get("natal_item_id", ""))
		rec["natal_seasons"] = maxi(0, int(rec.get("natal_seasons", 0)))
		rec["natal_paused"] = bool(rec.get("natal_paused", false))
	elif has_legacy:
		var leg_id: String = str(rec.get("nurtured_id", ""))
		rec["natal_item_id"] = leg_id
		rec["natal_seasons"] = maxi(0, int(rec.get("nurture_years", 0)) * maxi(1, spy)) if leg_id != "" else 0
		rec["natal_paused"] = false
	rec["natal_base_seasons"] = maxi(0, int(rec.get("natal_base_seasons", 0)))
	rec["natal_anchor_season"] = int(rec.get("natal_anchor_season", -1))
	if has_legacy:
		rec.erase("nurtured_id")
		rec.erase("nurture_years")

	var nid: String = str(rec.get("natal_item_id", ""))
	if nid == "":
		rec["natal_base_seasons"] = 0
		rec["natal_anchor_season"] = -1
		return ""
	var pid: String = str(rec.get("id", ""))
	var item: Dictionary = s.db.get_record("items", nid)
	var valid: bool = (
		not item.is_empty()
		and not item.has("destroyed_year")
		and str(item.get("owner_id", "")) == pid
		and str(item.get("kind", "")) == "artifact"
		and Array(rec.get("equipped", [])).has(nid)
	)
	if not valid:
		rec["natal_item_id"] = ""
		rec["natal_seasons"] = 0
		rec["natal_paused"] = false
		rec["natal_base_seasons"] = 0
		rec["natal_anchor_season"] = -1
		var warn: String = (
			"Sanitized orphaned natal_item_id '%s' on person '%s' during save load (reset to unbound with +0 heart_demon)."
			% [nid, pid]
		)
		push_warning(warn)
		return warn
	return ""


## Additive idempotent SAVE_VERSION = 3 migration for legacy talisman stacks, missing talisman
## character fields, and load-time orphan sanitizer (Talismans #18 Rule 5d, AC-TL-18, ADR-0011).
static func migrate_and_sanitize_talismans(s: Object, data: Dictionary, pid: String, load_warnings: Array) -> void:
	if s.db == null or s.gd == null:
		return
	var has_any_talisman: bool = false
	var owners_with_reserved: Dictionary = {}
	for it in s.db.all("items"):
		if not has_any_talisman and str(it.get("kind", "")) == "talisman":
			has_any_talisman = true
		if bool(it.get("reserved", false)) and str(it.get("owner_id", "")) != "":
			owners_with_reserved[str(it.get("owner_id", ""))] = true
	if has_any_talisman:
		Talismans.migrate_legacy_talisman_items(s.gd, s.db, s.items)
	var top_stray_ink: int = maxi(0, int(data.get("reserved_ink", 0)))
	for rec in s.db.all("people"):
		if bool(rec.get("is_beast", false)):
			continue
		var rec_id: String = str(rec.get("id", ""))
		var is_player_rec: bool = rec_id == pid
		if is_player_rec:
			if not rec.has("known_talisman_patterns") or not (rec["known_talisman_patterns"] is Array):
				rec["known_talisman_patterns"] = []
			rec["sealing_job"] = Character.normalize_sealing_job(rec.get("sealing_job", null))
			rec["sealing_exhaustion_seasons"] = maxi(0, int(rec.get("sealing_exhaustion_seasons", 0)))
		else:
			if rec.has("sealing_job") and rec["sealing_job"] != null:
				rec["sealing_job"] = Character.normalize_sealing_job(rec["sealing_job"])
			if rec.has("sealing_exhaustion_seasons"):
				rec["sealing_exhaustion_seasons"] = maxi(0, int(rec.get("sealing_exhaustion_seasons", 0)))
		var extra_ink: int = top_stray_ink if is_player_rec else 0
		if (
			extra_ink > 0
			or rec.has("reserved_ink")
			or rec.get("sealing_job", null) != null
			or owners_with_reserved.has(rec_id)
		):
			var w: String = str(Talismans.sanitize_orphaned_sealing(s.db, rec, extra_ink).get("warning", ""))
			if w != "":
				push_warning(w)
				load_warnings.append(w)
		elif rec_id != "" and not rec.has("sealing_job"):
			rec["sealing_job"] = null


## Rule 19: a people record from the generated map (no `tree_baseline`) is migrated once: every open node but the old
## root comes back as an unspent point, its hidden-cluster state is dropped, and it takes the start of its strongest
## element (the player may move it with [method tree_choose_start] before opening a Dao mark). A record on the
## current baseline is left alone. Returns true if it migrated.
## Internal: a frontend never calls it (ADR-0006 decision 2).
static func migrate_tree_record(s: Object, rec: Dictionary) -> bool:
	if str(rec.get("tree_baseline", "")) == DaoDoTree.BASELINE:
		return false
	if rec.get("is_beast", false):
		rec["tree_baseline"] = DaoDoTree.BASELINE
		return false
	var unique_nodes: Dictionary = {}
	for n in Array(rec.get("tree_nodes", [])):
		unique_nodes[int(n)] = true
	var opened: int = maxi(0, unique_nodes.size() - 1)
	rec["tree_points"] = int(rec.get("tree_points", 0)) + opened
	for k in ["unsealed", "discovered", "fills", "tree_visibility", "open_unseals"]:
		rec.erase(k)
	rec["capabilities"] = []
	var sid: int = s.tree.npc_start(LinhCan.from_dict(rec.get("linh_can", {})), s.gd)
	rec["tree_nodes"] = [sid] if sid >= 0 else []
	rec["tree_baseline"] = DaoDoTree.BASELINE
	if bool(rec.get("is_player", false)):
		s._player_migrated = true
		s._player_migration_refund_pts = opened
	elif opened > 0 or int(rec.get("tree_points", 0)) > 0:
		rec["_tree_realloc"] = true
	return true


## A layout edit on the v5 map (design/dao-do/layout/v5-layout-2026-11-20.json) may remove Dao marks; ids are never
## reused (rule 19). A saved record that has one open drops it and gets its point back, unspent; the marks around a
## removed one were re-linked, so the rest of the build stays connected. Returns how many it dropped.
## Internal: a frontend never calls it (ADR-0006 decision 2).
static func prune_removed_tree_nodes(s: Object, rec: Dictionary) -> int:
	if bool(rec.get("is_beast", false)):
		return 0
	var raw_nodes: Variant = rec.get("tree_nodes", null)
	if not (raw_nodes is Array) or (raw_nodes as Array).is_empty():
		return 0
	var tree_nodes_map: Dictionary = s.tree.nodes
	var any_missing: bool = false
	for n in raw_nodes as Array:
		if not tree_nodes_map.has(int(n)):
			any_missing = true
			break
	if not any_missing:
		return 0
	var kept: Array = []
	var seen_kept: Dictionary = {}
	var seen_dropped: Dictionary = {}
	for n in raw_nodes as Array:
		var nid: int = int(n)
		if tree_nodes_map.has(nid):
			if not seen_kept.has(nid):
				seen_kept[nid] = true
				kept.append(nid)
		else:
			seen_dropped[nid] = true
	var dropped: int = seen_dropped.size()
	if dropped > 0:
		var has_start: bool = false
		for nid in kept:
			if str(s.tree.node(int(nid)).get("kind", "")) == "start" or s.tree.start_of.has(int(nid)):
				has_start = true
				break
		var refund: int = dropped
		if not has_start and rec.get("linh_can", null) is Dictionary:
			var sid: int = s.tree.npc_start(LinhCan.from_dict(rec["linh_can"]), s.gd)
			if sid >= 0:
				kept.push_front(sid)
				refund = maxi(0, dropped - 1)
		rec["tree_nodes"] = kept
		rec["tree_points"] = int(rec.get("tree_points", 0)) + refund
		var caps: Array = []
		for nid in kept:
			var cap_id: int = int(s.tree.node(int(nid)).get("cap", 0))
			if cap_id > 0 and not caps.has(cap_id):
				caps.append(cap_id)
		rec["capabilities"] = caps
	return dropped


## After a migration (rule 19), every migrated NPC spends its refunded points on the new map by rule 5, from a stream
## keyed on the game seed and its id (ADR-0002), so a reload gives the same trees. The player chooses for itself.
static func reallocate_migrated(s: Object) -> void:
	for rec in s.db.all("people"):
		if not rec.get("_tree_realloc", false):
			continue
		rec.erase("_tree_realloc")
		var c := Character.from_dict(rec)
		var r := RandomNumberGenerator.new()
		r.seed = RngUtils.stable_hash("tree_migrate:%d:%s" % [s.seed_value, str(rec.get("id", ""))])
		var focus: Array = s.gd.archetype(c.archetype).get("tree_focus", []).duplicate()
		if focus.is_empty():
			focus = [c.linh_can.strongest_element()]
		s.builds.allocate(c, r, focus)
		var c_dict: Dictionary = c.to_dict()
		for k in ["tree_nodes", "tree_points", "capabilities", "linh_can"]:
			rec[k] = c_dict[k]
		rec["power"] = s.builds.power_of(c)
		s.db.put("people", rec)


## Deep-copies and normalizes flat [member heir_baselines] so JSON float-widening never breaks round-trips.
static func normalize_heir_baselines(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw.keys():
		var ks: String = str(k)
		if ks == "" or not _is_finite_num(raw[k]):
			continue
		var fv: float = float(raw[k])
		out[ks] = maxf(0.0, fv) if ks == "age" else maxi(0, int(roundf(fv)))
	return out
