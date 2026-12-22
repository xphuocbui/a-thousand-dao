extends RefCounted
## Session serialization, save/load pre-mutation validation, and SAVE_VERSION migrations (ADR-0011, ADR-0006).
##
## Extracted collaborator behind [GameSession]. Zero back-references to [GameSession].

const SAVE_VERSION := 3
const SAVE_VERSIONS_READ := [3]
const WORLD_SCHEMA_MIGRATION := 2
const _QCommon := preload("res://src/gameplay/session/query_common.gd")
const _Succession := preload("res://src/gameplay/session/session_succession.gd")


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
	s._release_transient_multi_run(false)
	# Drain all in-flight rating and mirror batches strictly BEFORE db.to_dict() to prevent thread races.
	var rating_pending: Dictionary = _drain_batch(s, s._rating_prev)
	var rating_current: Dictionary = _drain_batch(s, s._rating_batch)
	var mirror_pending: Dictionary = _drain_batch(s, s._rating_mirror_prev)
	var mirror_current: Dictionary = _drain_batch(s, s._rating_mirror_batch)
	if s.db != null and s.db.has_record("world", s.OBSERVER_STATE_RECORD_ID):
		var raw_obs: Dictionary = s.db.observer_state()
		var raw_rc: Dictionary = Dictionary(raw_obs.get("rating_cursor", {}))
		var want_ov: bool = bool(s.observer_full_stride_overlap)
		if want_ov != bool(raw_rc.get("observer_full_stride_overlap", false)) or (not want_ov and raw_rc.has("observer_full_stride_overlap")):
			var st: Dictionary = s._ensure_observer_state_shallow()
			var rc: Dictionary = Dictionary(st.get("rating_cursor", {})).duplicate(false)
			if want_ov:
				rc["observer_full_stride_overlap"] = true
			else:
				rc.erase("observer_full_stride_overlap")
			st["rating_cursor"] = rc
			s.db.put("world", st)
	var is_sb: bool = s.has_method("is_sandbox_mode") and bool(s.call("is_sandbox_mode"))
	var doc: Dictionary = {
		"version": SAVE_VERSION,
		"seed": str(s.seed_value),
		"rng_state": str(s.rng.state),
		"rng_seed": str(s.rng.seed),
		"year": s.year,
		"season": s.season,
		"player_id": s.player.id if s.player != null else "",
		"db": s.db.to_dict(copy_tables),
		"pending_event": s.pending_event.duplicate(true),
		"pending_meta": s.pending_meta.duplicate(true),
		"pending_mercy": s.pending_mercy.duplicate(true),
		"pending_perk_offer": s.pending_perk_offer.duplicate(true),
		"pending_perk_context": s.pending_perk_context,
		"pending_way_glimpse": s.pending_way_glimpse.duplicate(true),
		"life_over": s.life_over,
		"epitaph": s.epitaph_text,
		"cheated": bool(s.cheated) or is_sb,
		"edge": s.edge,
		"co_duyen_used": s.co_duyen_used.duplicate(true),
		"season_time_used": s.season_time_used,
		"knowledge": s.knowledge.to_dict() if s.knowledge != null else {},
		"rating_pending": rating_pending,
		"rating_current": rating_current,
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
		"retreat_wake_prefs": s.retreat_wake_prefs.duplicate(true),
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
	if not mirror_pending.is_empty():
		doc["rating_mirror_pending"] = mirror_pending
	if not mirror_current.is_empty():
		doc["rating_mirror_current"] = mirror_current
	return doc


## Validates the serialized WorldDB structure before calling [method WorldDB.from_dict] (ADR-0011 Section 3).
static func validate_db_dict(raw_db: Dictionary) -> String:
	var native_err: Variant = WorldSimBackend.validate_db_dict(raw_db, PackedStringArray(WorldDB.TABLES.keys()))
	if native_err is String:
		return native_err as String
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return "Save database is missing a valid 'tables' object."
	if raw_db.has("next_id") and not (raw_db["next_id"] is Dictionary):
		return "Save database 'next_id' must be a Dictionary."
	var has_tech_defs: bool = false
	if raw_db.has("_tech_defs"):
		if not (raw_db["_tech_defs"] is Dictionary):
			return "Save database '_tech_defs' must be a Dictionary."
		has_tech_defs = true
	var tech_pool_size: int = 0
	if raw_db.has("_tech_pool"):
		var raw_pool_v: Variant = raw_db["_tech_pool"]
		if not (raw_pool_v is Array):
			return "Save database '_tech_pool' must be an Array."
		var raw_pool: Array = raw_pool_v as Array
		for raw_tp in raw_pool:
			if not (raw_tp is Dictionary):
				return "Save database '_tech_pool' entries must be Dictionaries."
		tech_pool_size = raw_pool.size()
	var raw_tables: Dictionary = raw_tables_v
	for t in WorldDB.TABLES:
		if not raw_tables.has(t):
			continue
		var tbl_v: Variant = raw_tables[t]
		if not (tbl_v is Dictionary):
			return "Save table '%s' must be a Dictionary." % t
		var tbl: Dictionary = tbl_v as Dictionary
		for k in tbl:
			if not (k is String):
				return "Save table '%s' contains an invalid record key." % t
			var ks: String = k as String
			if ks == "":
				return "Save table '%s' contains an invalid record key." % t
			var rec_v: Variant = tbl[k]
			if not (rec_v is Dictionary):
				return "Save record '%s' in table '%s' must be a Dictionary." % [ks, t]
			var rec_d: Dictionary = rec_v as Dictionary
			var rid_v: Variant = rec_d.get("id", null)
			if not (rid_v is String) or (rid_v as String) != ks:
				return "Save record '%s' in table '%s' has mismatched or missing id." % [ks, t]
			if t == "people":
				var techs_v: Variant = rec_d.get("techniques", null)
				if techs_v is Dictionary:
					var techs: Dictionary = techs_v as Dictionary
					for tk in techs:
						var ev: Variant = techs[tk]
						if not (ev is Dictionary):
							continue
						var dv: Variant = (ev as Dictionary).get("def", null)
						if dv is Dictionary and (dv as Dictionary).has("_tref"):
							var tref_v: Variant = (dv as Dictionary)["_tref"]
							if not DataRegistry.is_json_int(tref_v):
								return "Save person '%s' technique '%s' has non-integer '_tref'." % [ks, str(tk)]
							var tidx: int = int(tref_v)
							if tidx < 0 or tidx >= tech_pool_size:
								return "Save person '%s' technique '%s' references out-of-range '_tref' %d (pool size %d)." % [ks, str(tk), tidx, tech_pool_size]
			elif t == "items":
				if rec_d.has("_tref"):
					var itref_v: Variant = rec_d["_tref"]
					if not (has_tech_defs and itref_v is String):
						if not DataRegistry.is_json_int(itref_v):
							return "Save item '%s' has non-integer '_tref'." % ks
						var itidx: int = int(itref_v)
						if itidx < 0 or itidx >= tech_pool_size:
							return "Save item '%s' references out-of-range '_tref' %d (pool size %d)." % [ks, itidx, tech_pool_size]
				var idv: Variant = rec_d.get("def", null)
				if idv is Dictionary and (idv as Dictionary).has("_tref"):
					var idref_v: Variant = (idv as Dictionary)["_tref"]
					if not DataRegistry.is_json_int(idref_v):
						return "Save item '%s' def has non-integer '_tref'." % ks
					var ididx: int = int(idref_v)
					if ididx < 0 or ididx >= tech_pool_size:
						return "Save item '%s' def references out-of-range '_tref' %d (pool size %d)." % [ks, ididx, tech_pool_size]
	return ""


## Job. Serializes this session directly to [param store] under [param slot] using zero-copy
## `to_dict(false)` (ADR-0011 D4). Optional [param extra_fields] (e.g. `"frontend"`) are
## attached to the transient outer envelope only; live table records are never mutated.
## Returns [constant OK] or a Godot [enum Error].
static func save_to_store(s: Object, store: SaveStore, slot: String, extra_fields: Dictionary = {}) -> int:
	var is_obs: bool = s.has_method("is_observer_mode") and bool(s.call("is_observer_mode"))
	if store == null or s.db == null or (s.player == null and not is_obs):
		return ERR_INVALID_PARAMETER
	var doc: Dictionary = to_dict(s, false)
	for k in extra_fields:
		if str(k) != "db":
			doc[k] = extra_fields[k]
	if store.write_format == SaveStore.FORMAT_AUTO and store.compress_saves:
		return store.write_binary(slot, doc)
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
## Defaults [param skip_validation] to false so production saves always validate; trusted in-process test
## snapshots may pass true to skip redundant [method validate_db_dict] table traversal.
## Job. One at a time, off the main thread (ADR-0006).
static func load_dict(s: Object, d: Variant, owns_dict: bool = false, skip_validation: bool = false) -> Dictionary:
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
	if not (data["player_id"] is String):
		return _err("Save has invalid 'player_id'.")
	if not (data["db"] is Dictionary):
		return _err("Save has invalid 'db'.")
	var pid: String = str(data["player_id"])
	var raw_db: Dictionary = data["db"]

	# 1(c). Fail-closed fast-path w_meta & w_observer_state pre-checks BEFORE WorldDB.from_dict().
	var raw_tables_v: Variant = raw_db.get("tables", null)
	if not (raw_tables_v is Dictionary):
		return _err("Save database is missing a valid 'tables' object.")
	var raw_tables: Dictionary = raw_tables_v
	var raw_world_v: Variant = raw_tables.get("world", {})
	if not (raw_world_v is Dictionary):
		return _err("Save database has an invalid 'world' table.")
	var raw_world: Dictionary = raw_world_v as Dictionary
	var raw_meta_v: Variant = raw_world.get("w_meta", null)
	if raw_meta_v != null and not (raw_meta_v is Dictionary):
		return _err("Save database has an invalid 'w_meta' record.")
	var meta: Dictionary = raw_meta_v as Dictionary if raw_meta_v is Dictionary else {}

	var obs_mode: String = "MORTAL_PLAY"
	var obs_origin: String = ""
	var obs_sandbox_latched: bool = false
	var raw_obs_v: Variant = raw_world.get("w_observer_state", null)
	if raw_obs_v != null:
		if not (raw_obs_v is Dictionary):
			return _err("Save database has an invalid 'w_observer_state' record.")
		var raw_obs: Dictionary = raw_obs_v as Dictionary
		if raw_obs.has("session_mode"):
			if not (raw_obs["session_mode"] is String):
				return _err("Save 'w_observer_state.session_mode' must be a String.")
			obs_mode = str(raw_obs["session_mode"])
			if not obs_mode in [
				"MORTAL_PLAY",
				"OBSERVER_READONLY",
				"POST_DEATH_OBSERVER",
				"OBSERVER_GOD",
				"POSSESSED_SANDBOX",
			]:
				return _err("Save has unrecognized observer session_mode '%s'." % obs_mode)
		if raw_obs.has("detached_origin"):
			if not (raw_obs["detached_origin"] is String):
				return _err("Save 'w_observer_state.detached_origin' must be a String.")
			obs_origin = str(raw_obs["detached_origin"])
			if not obs_origin in ["", "start", "detach", "post_death"]:
				return _err("Save has unrecognized observer detached_origin '%s'." % obs_origin)
		if raw_obs.has("sandbox_latched"):
			if not (raw_obs["sandbox_latched"] is bool):
				return _err("Save 'w_observer_state.sandbox_latched' must be a bool.")
			obs_sandbox_latched = bool(raw_obs["sandbox_latched"])
		for obs_ak in [
			"watchlist_npcs",
			"watchlist_sects",
			"watchlist_arcs",
			"memorials",
			"spotlight_npcs",
			"replay_descriptors",
			"pinned_replays",
			"intervention_log",
		]:
			if raw_obs.has(obs_ak) and not (raw_obs[obs_ak] is Array):
				return _err("Save 'w_observer_state.%s' must be an Array." % obs_ak)
		if raw_obs.has("rating_cursor"):
			if not (raw_obs["rating_cursor"] is Dictionary):
				return _err("Save 'w_observer_state.rating_cursor' must be a Dictionary.")
			var raw_rc_check: Dictionary = raw_obs["rating_cursor"] as Dictionary
			if raw_rc_check.has("observer_full_stride_overlap") and not (raw_rc_check["observer_full_stride_overlap"] is bool):
				return _err("Save 'w_observer_state.rating_cursor.observer_full_stride_overlap' must be a bool.")
		if raw_obs.has("intervention_count") and not DataRegistry.is_json_int(raw_obs["intervention_count"]):
			return _err("Save 'w_observer_state.intervention_count' must be an exact integer.")
	var obs_is_detached: bool = obs_mode in ["OBSERVER_READONLY", "POST_DEATH_OBSERVER", "OBSERVER_GOD"]
	if obs_mode in ["OBSERVER_GOD", "POSSESSED_SANDBOX"] and not obs_sandbox_latched:
		return _err("Save has inconsistent sandbox_latched=false for sandbox session_mode '%s'." % obs_mode)
	if obs_mode in ["MORTAL_PLAY", "OBSERVER_READONLY", "POST_DEATH_OBSERVER"] and obs_sandbox_latched:
		return _err("Save has inconsistent sandbox_latched=true for non-sandbox session_mode '%s'." % obs_mode)
	if obs_mode == "POST_DEATH_OBSERVER" and obs_origin != "post_death":
		return _err("Save has inconsistent detached_origin '%s' for session_mode 'POST_DEATH_OBSERVER'." % obs_origin)
	if obs_mode == "OBSERVER_READONLY" and not (obs_origin in ["start", "detach"]):
		return _err("Save has inconsistent detached_origin '%s' for session_mode 'OBSERVER_READONLY'." % obs_origin)
	if obs_mode == "MORTAL_PLAY" and obs_origin != "":
		return _err("Save has inconsistent detached_origin '%s' for session_mode 'MORTAL_PLAY'." % obs_origin)
	if obs_is_detached and pid != "":
		return _err("Save has non-empty 'player_id' ('%s') in detached observer mode '%s'." % [pid, obs_mode])
	if not obs_is_detached and pid == "":
		return _err("Save has invalid 'player_id'.")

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
	if not skip_validation:
		var db_err: String = validate_db_dict(raw_db)
		if db_err != "":
			return _err(db_err)
	var raw_people_v: Variant = raw_tables.get("people", null)
	var raw_player_rec: Dictionary = {}
	if not obs_is_detached:
		if not (raw_people_v is Dictionary) or not (raw_people_v as Dictionary).has(pid):
			return _err("Save references missing player '%s'." % pid)
		raw_player_rec = (raw_people_v as Dictionary)[pid]
		var char_err: String = Character.validate_dict(raw_player_rec)
		if char_err != "":
			return _err("Save has invalid player record: %s" % char_err)
	elif raw_tables.has("people") and not (raw_people_v is Dictionary):
		return _err("Save database has an invalid 'people' table.")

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
		"rating_mirror_pending",
		"rating_mirror_current",
		"co_duyen_used",
		"heir_baselines",
		"retreat_wake_prefs"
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

	# State-tuple invariants: (session_mode, life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context).
	var next_life_over: bool = bool(data.get("life_over", false))
	var player_alive: bool = bool(raw_player_rec.get("alive", true)) if not obs_is_detached else false
	var next_mode: String = KarmicRules.MODE_ONE_LIFE
	if data.has("playthrough_mode"):
		if not (data["playthrough_mode"] is String):
			return _err("Save field 'playthrough_mode' must be a String.")
		next_mode = str(data["playthrough_mode"])
		if next_mode != KarmicRules.MODE_ONE_LIFE and next_mode != KarmicRules.MODE_CONTINUE:
			return _err("Save has unrecognized playthrough_mode '%s'." % next_mode)
	var next_status: String = "observer" if obs_is_detached else (KarmicRules.STATUS_ENDED if next_life_over else KarmicRules.STATUS_ACTIVE)
	if data.has("playthrough_status"):
		if not (data["playthrough_status"] is String):
			return _err("Save field 'playthrough_status' must be a String.")
		next_status = str(data["playthrough_status"])
		if not next_status in [KarmicRules.STATUS_ACTIVE, KarmicRules.STATUS_SUCCESSION, KarmicRules.STATUS_ENDED, "observer"]:
			return _err("Save has unrecognized playthrough_status '%s'." % next_status)
	if obs_is_detached:
		if next_status != "observer":
			return _err(
				"Save has inconsistent playthrough_status '%s' for detached observer mode '%s'."
				% [next_status, obs_mode]
			)
		if next_life_over:
			return _err("Save has life_over=true in detached observer mode '%s'." % obs_mode)
	else:
		if next_status == "observer":
			return _err(
				"Save has playthrough_status='observer' in non-observer session_mode '%s'." % obs_mode
			)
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
	var mirror_pending_dict: Dictionary = Dictionary(data.get("rating_mirror_pending", {}))
	var mirror_current_dict: Dictionary = Dictionary(data.get("rating_mirror_current", {}))
	for pair in [
		["rating_pending", pending_ratings_dict],
		["rating_current", current_ratings_dict],
		["rating_mirror_pending", mirror_pending_dict],
		["rating_mirror_current", mirror_current_dict],
	]:
		if not (pair[1] as Dictionary).is_empty():
			var r_err: String = SeasonBatch.validate_results(pair[1] as Dictionary)
			if r_err != "":
				return _err("Save has invalid '%s': %s" % [pair[0], r_err])

	var loaded_db: WorldDB = WorldDB.from_dict(raw_db, not owns_dict, true)
	if loaded_db == null:
		return _err("Save database contains corrupt or dangling '_tech_pool' references.")
	if not obs_is_detached and not loaded_db.has_record("people", pid):
		return _err("Save references missing player '%s'." % pid)

	# --- COMMIT POINT: all pre-mutation checks passed; apply state atomically ---
	s._release_transient_multi_run(false)
	s._finish_ratings(false)
	s._player_migrated = false
	s._player_migration_refund_pts = 0
	s._pending_sandbox_death = false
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

	if s.db.get_record("world", "w_clock").is_empty():
		Ties.migrate(s.gd, s.db, s.year * spy + s.season)
	migrate_world_schema(s.gd, s.db)
	var load_warnings: Array = []
	var tree_baseline: String = DaoDoTree.BASELINE
	var tree_nodes_map: Dictionary = s.tree.nodes
	var any_tree_realloc: bool = false
	var people_tbl_mig: Dictionary = s.db.table_view("people")
	var pre_item_scan: Dictionary = WorldSimBackend.scan_items_for_talisman_migration(s.db.table_view("items"))
	var pre_owners_res: Dictionary = pre_item_scan["owners_with_reserved"] as Dictionary if not pre_item_scan.is_empty() else {}
	var nat_ppl_scan: Dictionary = (
		WorldSimBackend.scan_people_for_load_migration(people_tbl_mig, tree_nodes_map, tree_baseline, pid, pre_owners_res)
		if not pre_item_scan.is_empty()
		else {}
	)
	if not nat_ppl_scan.is_empty():
		any_tree_realloc = bool(nat_ppl_scan["any_tree_realloc"])
		for raw_lpid in nat_ppl_scan["legacy_mig_pids"] as Array:
			var rec_v_l: Variant = people_tbl_mig.get(raw_lpid, null)
			if typeof(rec_v_l) != TYPE_DICTIONARY:
				continue
			var rec: Dictionary = rec_v_l as Dictionary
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
						if not tree_nodes_map.has(n):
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
		for raw_npid in nat_ppl_scan["natal_check_pids"] as Array:
			var rec_v_n: Variant = people_tbl_mig.get(raw_npid, null)
			if typeof(rec_v_n) == TYPE_DICTIONARY:
				var nat_warn_n: String = migrate_and_sanitize_natal_record(s, rec_v_n as Dictionary, spy)
				if nat_warn_n != "":
					load_warnings.append(nat_warn_n)
	else:
		for raw_pk_mig in people_tbl_mig:
			var rec: Dictionary = people_tbl_mig[raw_pk_mig] as Dictionary
			if not bool(rec.get("alive", true)) and (
				bool(rec.get("compacted", false)) or bool(rec.get("cast_compacted", false))
			):
				continue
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
						if not tree_nodes_map.has(n):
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
	s._wire(false)
	if any_tree_realloc:
		reallocate_migrated(s)
	migrate_and_sanitize_talismans(s, data, pid, load_warnings, pre_item_scan, nat_ppl_scan)
	if not obs_is_detached:
		s.player = Character.from_dict(s.db.get_record("people", pid))
	else:
		s.player = null
	if s.ticker != null:
		s.ticker.player = s.player
	var migrated: bool = s._player_migrated

	s.life_over = next_life_over
	var raw_pe: Dictionary = Dictionary(data.get("pending_event", {}))
	var raw_pm: Dictionary = Dictionary(data.get("pending_meta", {}))
	var raw_pmc: Dictionary = Dictionary(data.get("pending_mercy", {}))
	var raw_ptr: Dictionary = Dictionary(data.get("pending_tribulation_reward", {}))
	var raw_pties: Array = Array(data.get("past_ties", []))
	s.pending_event = raw_pe if owns_dict else raw_pe.duplicate(true)
	s.pending_meta = raw_pm if owns_dict else raw_pm.duplicate(true)
	s.pending_mercy = raw_pmc if owns_dict else raw_pmc.duplicate(true)
	s.pending_perk_offer = next_perk_offer if owns_dict else next_perk_offer.duplicate(true)
	s.pending_perk_context = next_perk_context
	s.pending_way_glimpse = next_way_glimpse if owns_dict else next_way_glimpse.duplicate(true)
	s.cheated = bool(data.get("cheated", false)) or s.force_cheated or obs_sandbox_latched
	s.edge = bool(data.get("edge", true))
	if s.player != null:
		if not raw_player_rec.has("has_edge"):
			s.player.has_edge = s.edge
		s.season_time_used = clampf(float(data.get("season_time_used", s.player.season_time_used)), 0.0, 1.0)
		s.player.season_time_used = s.season_time_used
	else:
		s.season_time_used = 0.0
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
		else (s.continue_generation if (s.player != null and s.player.birth_mode == "thien_dinh") else 0)
	)
	s.heir_baselines = normalize_heir_baselines(Dictionary(data.get("heir_baselines", {})))
	s.death_reloaded = bool(data.get("death_reloaded", false))
	s.past_ties = raw_pties if owns_dict else raw_pties.duplicate(true)
	s.recognition_used = clampi(int(data.get("recognition_used", 0)), 0, maxi(0, KarmicRules.recognition_max(s.gd)))
	s.tribulation_enabled = bool(data.get("tribulation_enabled", TribulationRules.is_enabled(s.gd)))
	s.pending_tribulation_reward = raw_ptr if owns_dict else raw_ptr.duplicate(true)
	var loaded_wake: Dictionary = s.DEFAULT_RETREAT_WAKE_PREFS.duplicate()
	if data.has("retreat_wake_prefs") and data["retreat_wake_prefs"] is Dictionary:
		var raw_wp: Dictionary = data["retreat_wake_prefs"] as Dictionary
		for wk in loaded_wake.keys():
			if raw_wp.has(wk):
				loaded_wake[wk] = bool(raw_wp[wk])
	s.retreat_wake_prefs = loaded_wake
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
	if s.player != null and not s.life_over and s.player.alive:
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
		var side_rec: Dictionary = SideTree.reconcile_orphaned_item_trees(s.player, s.db)
		if int(side_rec.get("refunded_points", 0)) > 0:
			load_warnings.append(
				"Side-Tree reconciled orphaned item(s): refunded %d point(s)." % int(side_rec.refunded_points)
			)
		# Codex #18: conservatively baseline `start_stage_this_life` once on first load of an active legacy Gen 2+ heir.
		if s.is_heir_life or s.continue_generation >= 2:
			_Succession.baseline_legacy_heir_start_stage(s.db, int(s.player.stage))
		s.sync_player()

	if s.event_engine != null:
		s.event_engine.busy = not s.pending_event.is_empty() or not s.pending_mercy.is_empty()
	if not s.life_over and not s.is_observer_mode() and s.playthrough_mode == KarmicRules.MODE_ONE_LIFE:
		if (
			s.playthrough_id == ""
			or Achievements.should_mark_death_reloaded(s.playthrough_mode, s.playthrough_id, s.codex_store)
		):
			s.death_reloaded = true

	s.knowledge = null if obs_is_detached else loaded_knowledge
	var loaded_obs_rc: Dictionary = Dictionary(s.db.observer_state().get("rating_cursor", {})) if s.db != null else {}
	s.observer_full_stride_overlap = bool(loaded_obs_rc.get("observer_full_stride_overlap", false))
	s.ratings.normalise_loaded()
	if not pending_ratings_dict.is_empty() and (not s.life_over or s.is_observer_mode()) and s.ratings_on():
		s._rating_prev = SeasonBatch.from_results(s.ratings, pending_ratings_dict)
	if (not s.life_over or s.is_observer_mode()) and s.ratings_on():
		if not current_ratings_dict.is_empty():
			s._rating_batch = SeasonBatch.from_results(s.ratings, current_ratings_dict)
		elif s.is_observer_mode() and data.has("rating_current"):
			# ADR-0017 Decision 3.3 reload-mid-stride guard: keep _rating_batch null when observer saved with empty rating_current.
			s._rating_batch = null
		else:
			s._start_ratings()
	if not mirror_pending_dict.is_empty() and (not s.life_over or s.is_observer_mode()) and s.ratings_on():
		s._rating_mirror_prev = SeasonBatch.from_results(s.ratings, mirror_pending_dict)
	if not mirror_current_dict.is_empty() and (not s.life_over or s.is_observer_mode()) and s.ratings_on():
		s._rating_mirror_batch = SeasonBatch.from_results(s.ratings, mirror_current_dict)
	var out: Array = []
	if s.player != null:
		out.append(
			"Loaded %s — %s, %s."
			% [s.player.name, s.gd.realm_label(s.player.realm_index, s.player.stage), s.clock_label()]
		)
		if migrated:
			out.append(
				(
					"The Đạo Đồ was redrawn: your open Dao marks came back as %d unspent points. %s"
					% [s.player.tree_points, s._start_line()]
				)
			)
	else:
		out.append("Loaded Observer World — %s." % s.clock_label())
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
static func migrate_and_sanitize_talismans(
	s: Object,
	data: Dictionary,
	pid: String,
	load_warnings: Array,
	pre_item_scan: Dictionary = {},
	pre_people_scan: Dictionary = {}
) -> void:
	if s.db == null or s.gd == null:
		return
	var talisman_items: Array = []
	var owners_with_reserved: Dictionary = {}
	var items_view: Dictionary = s.db.table_view("items")
	var nat_scan: Dictionary = pre_item_scan if not pre_item_scan.is_empty() else WorldSimBackend.scan_items_for_talisman_migration(items_view)
	if not nat_scan.is_empty():
		talisman_items = nat_scan["talisman_items"] as Array
		owners_with_reserved = nat_scan["owners_with_reserved"] as Dictionary
	else:
		for raw_ik in items_view:
			var it_v: Variant = items_view[raw_ik]
			if typeof(it_v) != TYPE_DICTIONARY:
				continue
			var it: Dictionary = it_v as Dictionary
			if it.get("kind") == "talisman":
				talisman_items.append(it)
			if it.has("reserved") and bool(it["reserved"]):
				var oid_v: Variant = it.get("owner_id", "")
				if typeof(oid_v) == TYPE_STRING and not (oid_v as String).is_empty():
					owners_with_reserved[oid_v as String] = true
	if not talisman_items.is_empty():
		Talismans.migrate_legacy_talisman_items(s.gd, s.db, s.items, talisman_items)
	var top_stray_ink: int = maxi(0, int(data.get("reserved_ink", 0)))
	var has_reserved_owners: bool = not owners_with_reserved.is_empty()
	var people_view: Dictionary = s.db.table_view("people")
	var ppl_iter: Variant = (
		pre_people_scan["talisman_mig_pids"] as Array
		if not pre_people_scan.is_empty() and pre_people_scan.has("talisman_mig_pids")
		else people_view
	)
	for raw_pk in ppl_iter:
		var rec_v: Variant = people_view.get(raw_pk, null)
		if typeof(rec_v) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = rec_v as Dictionary
		var rec_id: String = raw_pk as String if typeof(raw_pk) == TYPE_STRING else str(rec.get("id", ""))
		var is_player_rec: bool = rec_id == pid
		if (
			not is_player_rec
			and rec.get("alive") == false
			and (rec.get("compacted") == true or rec.get("cast_compacted") == true)
			and not (has_reserved_owners and owners_with_reserved.has(rec_id))
			and not rec.has("reserved_ink")
			and rec.get("sealing_job") == null
		):
			continue
		if rec.get("is_beast") == true:
			continue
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
			or (has_reserved_owners and owners_with_reserved.has(rec_id))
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


## Versioned, idempotent pre-campaign world-schema migration (`WORLD_SCHEMA_MIGRATION = 2`).
## Restores missing static sect policies/archetypes, cast authored ranks, elderly visage sync,
## live-reconciled social fields (without replaying Year-1200 ties over later history), and
## famous-site keys/lore on saves loaded without running [WorldBuilder].
## Returns true when the migration pass ran, or false when already at target version / unavailable.
static func migrate_world_schema(gd: GameData, db: WorldDB) -> bool:
	if gd == null or db == null:
		return false
	if gd.registry == null or not gd.registry.has_file("world_history"):
		return false
	var has_meta: bool = db.has_record("world", "w_meta")
	var meta: Dictionary = db.get_record("world", "w_meta") if has_meta else {}
	if has_meta and int(meta.get("world_schema_migration", 0)) >= WORLD_SCHEMA_MIGRATION:
		return false

	var hist: Dictionary = gd.file("world_history")
	var rank_map: Dictionary = Dictionary(gd.world_gen().get("continent", {}).get("authored_rank", {}))

	# --- 1. Sects (keyed by sect.key): restore missing static policy/archetype/metadata ---
	var hist_sects: Dictionary = {}
	for raw_s in Array(hist.get("sects", [])):
		if raw_s is Dictionary:
			var sk: String = str((raw_s as Dictionary).get("key", "")).strip_edges()
			if sk != "":
				hist_sects[sk] = raw_s as Dictionary
	var hist_fallen: Dictionary = {}
	for raw_f in Array(hist.get("fallen_sects", [])):
		if raw_f is Dictionary:
			var fk: String = str((raw_f as Dictionary).get("key", "")).strip_edges()
			if fk != "":
				hist_fallen[fk] = raw_f as Dictionary

	var sect_id_to_key: Dictionary = {}
	for srec in db.all("sects"):
		var sid: String = str(srec.get("id", ""))
		var skey: String = str(srec.get("key", "")).strip_edges()
		if sid != "" and skey != "":
			sect_id_to_key[sid] = skey
		var src: Dictionary = (
			hist_sects[skey]
			if hist_sects.has(skey)
			else (hist_fallen[skey] if hist_fallen.has(skey) else {})
		)
		if src.is_empty():
			continue
		if str(srec.get("marriage_policy", "")).strip_edges() == "":
			var mp_raw: Variant = src.get("marriage_policy", null)
			var mp: String = str(mp_raw).strip_edges().to_lower() if mp_raw != null else ""
			srec["marriage_policy"] = mp if mp != "" else "open"
		if str(srec.get("archetype", "")).strip_edges() == "":
			var arch: String = str(src.get("archetype", "")).strip_edges()
			if arch != "" or not srec.has("archetype"):
				srec["archetype"] = arch
		if str(srec.get("doctrine", "")).strip_edges() == "":
			var doc_s: String = str(src.get("doctrine", "")).strip_edges()
			if doc_s != "":
				srec["doctrine"] = doc_s
		if str(srec.get("status", "")) != "fallen":
			if not srec.has("capacity_mult") and src.has("capacity_mult"):
				srec["capacity_mult"] = maxf(0.1, float(src.get("capacity_mult", 1.0)))
		else:
			if str(srec.get("ruin_slot", "")).strip_edges() == "" and src.has("ruin_slot"):
				var rs_raw: Variant = src.get("ruin_slot", null)
				if rs_raw != null and str(rs_raw).strip_edges() != "":
					srec["ruin_slot"] = str(rs_raw).strip_edges()

	# --- 2. Cast & living people: rank preservation, aged_old sync, and live-reconciled social fields ---
	var hist_people: Dictionary = {}
	for raw_p in Array(hist.get("people", [])):
		if raw_p is Dictionary:
			var pk: String = str((raw_p as Dictionary).get("key", "")).strip_edges()
			if pk != "":
				hist_people[pk] = raw_p as Dictionary

	for rec in db.table_view("people").values():
		if bool(rec.get("is_beast", false)) or bool(rec.get("compacted", false)):
			continue
		var pid: String = str(rec.get("id", ""))
		var ck: String = str(rec.get("cast_key", "")).strip_edges()
		var src: Dictionary = hist_people[ck] if (ck != "" and hist_people.has(ck)) else {}

		# Inspect ACTUAL live/deceased dao_lu ties in db (never replay Year-1200 ties over save history).
		var living_sp_id: String = ""
		var dead_sp_rec: Dictionary = {}
		if pid != "":
			for t_rec in db.ties_of(pid):
				if not Dictionary(t_rec.get("pin", {})).has("dao_lu"):
					continue
				var other_id: String = Ties._other(t_rec, pid)
				if other_id == "":
					continue
				var other_rec: Dictionary = db.peek_record("people", other_id)
				if other_rec.is_empty():
					continue
				if bool(other_rec.get("alive", false)):
					if living_sp_id == "":
						living_sp_id = other_id
				else:
					if dead_sp_rec.is_empty():
						dead_sp_rec = other_rec

		if src.is_empty():
			# Non-cast record: only reconcile missing marital_status when alive with a living dao_lu tie.
			if bool(rec.get("alive", false)) and living_sp_id != "" and str(rec.get("marital_status", "")).strip_edges() == "":
				rec["marital_status"] = "married"
			continue

		# 2(a). Bidirectional elderly visage / aged_old sync (must run before widowing age check).
		var cur_vab: String = str(rec.get("visual_age_band", "")).strip_edges().to_lower()
		if not rec.has("visual_age_band") or cur_vab == "":
			var hist_vab_raw: Variant = src.get("visual_age_band", null)
			var vab: String = str(hist_vab_raw).strip_edges().to_lower() if hist_vab_raw != null else ""
			if (src.get("aged_old", false) is bool and bool(src.get("aged_old", false))) or _QCommon.CANON_OLD_CAST.has(ck):
				rec["aged_old"] = true
			if rec.has("age"):
				var rl: int = int(rec.get("realm_index", 0))
				var r_life: float = maxf(1.0, float(gd.realm(rl).get("lifespan", 120.0)))
				if float(rec.get("age", 16.0)) >= 0.92 * r_life:
					rec["aged_old"] = true
			if vab == "elderly":
				rec["aged_old"] = true
			elif bool(rec.get("aged_old", false)):
				vab = "elderly"
			rec["visual_age_band"] = vab
		else:
			if cur_vab == "elderly" and not bool(rec.get("aged_old", false)):
				rec["aged_old"] = true
			elif bool(rec.get("aged_old", false)) and cur_vab != "elderly":
				rec["visual_age_band"] = "elderly"

		# 2(b). Authored rank & missing mechanical sect_rank (respecting promotions and transfers).
		var orig_sect_key: String = str(src.get("sect", "")).strip_edges()
		var cur_sect_id: String = str(rec.get("sect_id", "")).strip_edges()
		var cur_sect_key: String = str(sect_id_to_key.get(cur_sect_id, ""))
		var same_sect: bool = (cur_sect_key == orig_sect_key)
		var raw_rank: String = str(src.get("rank", "")).strip_edges()
		var mapped_rank: String = str(rank_map.get(raw_rank, ""))
		var cur_sect_rank: String = str(rec.get("sect_rank", "")).strip_edges()
		if not rec.has("authored_rank") or str(rec.get("authored_rank", "")).strip_edges() == "":
			if same_sect and raw_rank != "":
				if cur_sect_rank == "" or cur_sect_rank == mapped_rank:
					rec["authored_rank"] = raw_rank
					if cur_sect_rank == "" and mapped_rank != "" and cur_sect_id != "":
						rec["sect_rank"] = mapped_rank
				else:
					rec["authored_rank"] = cur_sect_rank
			elif not rec.has("authored_rank"):
				rec["authored_rank"] = cur_sect_rank

		# 2(c). Static clan_id and romance_open (only when missing).
		if str(rec.get("clan_id", "")).strip_edges() == "":
			var cid_raw: Variant = src.get("clan_id", null)
			var cid_s: String = str(cid_raw).strip_edges().to_lower() if cid_raw != null else ""
			if cid_s != "":
				rec["clan_id"] = cid_s
		if not rec.has("romance_open"):
			var ro_raw: Variant = src.get("romance_open", null)
			rec["romance_open"] = bool(ro_raw) if ro_raw != null else false

		# 2(d). Marital status & bereavement reconciliation against live save ties.
		var is_alive: bool = bool(rec.get("alive", false))
		var cur_ms: String = str(rec.get("marital_status", "")).strip_edges().to_lower()
		if is_alive and living_sp_id != "":
			if cur_ms != "married":
				rec["marital_status"] = "married"
		elif not rec.has("marital_status") or (is_alive and cur_ms == ""):
			if not is_alive:
				if not rec.has("marital_status"):
					rec["marital_status"] = ""
			elif not dead_sp_rec.is_empty():
				if bool(rec.get("is_player", false)):
					rec["marital_status"] = "widowed_open"
				else:
					var vab_now: String = str(rec.get("visual_age_band", "")).strip_edges().to_lower()
					var is_aged: bool = (
						vab_now == "elderly"
						or bool(rec.get("aged_old", false))
						or _QCommon.is_elderly_visage(gd, rec)
					)
					if not is_aged and rec.has("age"):
						var w_rl: int = int(rec.get("realm_index", 0))
						var w_life: float = maxf(1.0, float(gd.realm(w_rl).get("lifespan", 120.0)))
						if float(rec.get("age", 0.0)) >= 0.70 * w_life:
							is_aged = true
					rec["marital_status"] = "vowed_widow" if is_aged else "widowed_open"
				var cur_ls_v: Variant = rec.get("late_spouse", null)
				if cur_ls_v == null or (cur_ls_v is String and (cur_ls_v as String).strip_edges() == ""):
					rec["late_spouse"] = str(dead_sp_rec.get("name", str(dead_sp_rec.get("id", ""))))
				if str(rec.get("late_dao_lu", "")).strip_edges() == "":
					var dead_ck: String = str(dead_sp_rec.get("cast_key", "")).strip_edges()
					rec["late_dao_lu"] = dead_ck if dead_ck != "" else str(dead_sp_rec.get("id", ""))
			else:
				var hist_ms_raw: Variant = src.get("marital_status", null)
				var hist_ms: String = str(hist_ms_raw).strip_edges().to_lower() if hist_ms_raw != null else ""
				if hist_ms == "vowed":
					rec["marital_status"] = "vowed" if same_sect else "single"
				elif hist_ms == "solitary" or hist_ms == "vowed_widow" or hist_ms == "widowed_open":
					rec["marital_status"] = hist_ms
				elif hist_ms == "married":
					# No live or deceased dao_lu tie in this save; avoid orphan "married" without a spouse.
					rec["marital_status"] = "single"
				else:
					rec["marital_status"] = hist_ms

		var final_ms: String = str(rec.get("marital_status", "")).strip_edges().to_lower()
		var is_widowed_ms: bool = final_ms in ["vowed_widow", "widowed_open"]
		var cur_ls_post: Variant = rec.get("late_spouse", null)
		var ls_empty_post: bool = cur_ls_post == null or (cur_ls_post is String and (cur_ls_post as String).strip_edges() == "")
		if not rec.has("late_spouse") or (is_widowed_ms and ls_empty_post and src.get("late_spouse", null) != null):
			var ls_raw: Variant = src.get("late_spouse", null) if is_widowed_ms else null
			if ls_raw == null:
				rec["late_spouse"] = ""
			elif ls_raw is Dictionary or ls_raw is Array:
				rec["late_spouse"] = ls_raw.duplicate(true)
			else:
				rec["late_spouse"] = str(ls_raw).strip_edges()
		var ldl_empty_post: bool = str(rec.get("late_dao_lu", "")).strip_edges() == ""
		if not rec.has("late_dao_lu") or (is_widowed_ms and ldl_empty_post and src.get("late_dao_lu", null) != null):
			var ldl_raw: Variant = src.get("late_dao_lu", null) if is_widowed_ms else null
			rec["late_dao_lu"] = str(ldl_raw).strip_edges() if ldl_raw != null else ""

	# --- 3. Famous sites: backfill missing famous_site_key, lore, and note (never etymology_note) ---
	var famous_by_name: Dictionary = {}
	for raw_fs in Array(hist.get("famous_sites", [])):
		if raw_fs is Dictionary:
			var fs_d: Dictionary = raw_fs as Dictionary
			var fs_nm: String = str(fs_d.get("name", "")).strip_edges()
			if fs_nm != "":
				famous_by_name[fs_nm] = fs_d
	if not famous_by_name.is_empty():
		for pl in db.all("places"):
			if not bool(pl.get("famous", false)):
				continue
			var pl_nm: String = str(pl.get("name", "")).strip_edges()
			if not famous_by_name.has(pl_nm):
				continue
			var fsrc: Dictionary = famous_by_name[pl_nm]
			if str(pl.get("famous_site_key", "")).strip_edges() == "":
				var raw_fsk: String = str(fsrc.get("key", "")).strip_edges()
				if raw_fsk == "":
					raw_fsk = str(fsrc.get("id", "")).strip_edges()
				if raw_fsk == "":
					raw_fsk = pl_nm
				pl["famous_site_key"] = (
					raw_fsk
					if raw_fsk.begins_with("site.")
					else ("site." + raw_fsk if raw_fsk != "" else "")
				)
			if str(pl.get("lore", "")).strip_edges() == "":
				var fs_lore: String = str(fsrc.get("lore", "")).strip_edges()
				if fs_lore != "":
					pl["lore"] = fs_lore
			if str(pl.get("note", "")).strip_edges() == "":
				var fs_note: String = str(fsrc.get("note", "")).strip_edges()
				if fs_note != "":
					pl["note"] = fs_note

	if has_meta:
		meta["world_schema_migration"] = WORLD_SCHEMA_MIGRATION
	return true
