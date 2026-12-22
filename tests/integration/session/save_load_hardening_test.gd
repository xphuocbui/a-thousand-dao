extends DaoTestSuite
## ADR-0011 Lane 3: GameSession / MapKnowledge / SeasonBatch / Character save/load hardening tests.
## Covers pre-mutation validation order, fail-closed w_meta gates, 64-bit string seed/rng round-trips,
## mid-season rating_current continuity, MapKnowledge base64 & bounds safety, OS-entropy playthrough_id,
## death_reloaded latching (including empty playthrough_id), ended-mode read-only enforcement,
## state-tuple invariants, deep-copy isolation, transient hygiene, and Rule 8 migration guards.


const _SessionPersistence := preload("res://src/gameplay/session/session_persistence.gd")
const _QCommon := preload("res://src/gameplay/session/query_common.gd")

static var _valid_off_dict_cache: Dictionary = {}
static var _valid_off_dict_load_check: Dictionary = {}


static func _valid_off_dict() -> Dictionary:
	if _valid_off_dict_cache.is_empty():
		var s := _base_off_session()
		_valid_off_dict_cache = JSON.parse_string(JSON.stringify(s.to_dict(false), "", false, true)) as Dictionary
		_valid_off_dict_load_check = s.load_dict(_valid_off_dict_cache)
		s.shutdown()
	return _valid_off_dict_cache


static func _base_off_session(codex_store: CodexStore = null) -> GameSession:
	var s := TestFixtures.cached_session(7700, {
		"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}, _gd_small(false), null, codex_store)
	s.pending_event = {}
	return s


static func _base_on_session() -> GameSession:
	var s := TestFixtures.cached_session(7701, {
		"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}, _gd_small(true))
	s.pending_event = {}
	return s


static func _shallow_world_copy(valid: Dictionary) -> Dictionary:
	var d: Dictionary = valid.duplicate(false)
	var db_d: Dictionary = (valid["db"] as Dictionary).duplicate(false)
	var tables_d: Dictionary = (db_d["tables"] as Dictionary).duplicate(false)
	var world_d: Dictionary = (tables_d["world"] as Dictionary).duplicate(false)
	if world_d.has("w_meta") and world_d["w_meta"] is Dictionary:
		world_d["w_meta"] = (world_d["w_meta"] as Dictionary).duplicate(false)
	tables_d["world"] = world_d
	db_d["tables"] = tables_d
	d["db"] = db_d
	return d


static func _shallow_player_copy(valid: Dictionary) -> Dictionary:
	var d: Dictionary = valid.duplicate(false)
	var db_d: Dictionary = (valid["db"] as Dictionary).duplicate(false)
	var tables_d: Dictionary = (db_d["tables"] as Dictionary).duplicate(false)
	var people_d: Dictionary = (tables_d["people"] as Dictionary).duplicate(false)
	var pid: String = str(valid["player_id"])
	people_d[pid] = (people_d[pid] as Dictionary).duplicate(false)
	tables_d["people"] = people_d
	db_d["tables"] = tables_d
	d["db"] = db_d
	return d


static func _gd_small(ratings_enabled: bool = false) -> GameData:
	return TestFixtures.small_game_data(ratings_enabled, 120, 60)


func _session(seed_v: int = 7701, ratings_enabled: bool = false, codex_store: CodexStore = null, extra_spec: Dictionary = {}) -> GameSession:
	var gd := _gd_small(ratings_enabled)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree(), codex_store)
	s.ratings_background = false
	var spec: Dictionary = {
		"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}
	for k in extra_spec:
		spec[k] = extra_spec[k]
	# Reuse cached_world while calling fresh new_game() so OS-entropy playthrough_id tests stay valid.
	s.new_game(seed_v, spec, TestFixtures.cached_world(seed_v, gd))
	s.pending_event = {}
	return s


func _snapshot_session(s: GameSession) -> Dictionary:
	return {
		"seed_value": s.seed_value,
		"rng_seed": s.rng.seed,
		"rng_state": s.rng.state,
		"year": s.year,
		"season": s.season,
		"player_id": s.player.id,
		"db_ref": s.db,
		"rating_batch": s._rating_batch,
		"life_over": s.life_over,
		"playthrough_status": s.playthrough_status,
	}


func _assert_unmutated(s: GameSession, before: Dictionary, label: String) -> void:
	assert_eq(s.seed_value, int(before.seed_value), "%s: seed_value unmutated" % label)
	assert_eq(s.rng.seed, int(before.rng_seed), "%s: rng.seed unmutated" % label)
	assert_eq(s.rng.state, int(before.rng_state), "%s: rng.state unmutated" % label)
	assert_eq(s.year, int(before.year), "%s: year unmutated" % label)
	assert_eq(s.season, int(before.season), "%s: season unmutated" % label)
	assert_eq(s.player.id, str(before.player_id), "%s: player.id unmutated" % label)
	assert_true(s.db == before.db_ref, "%s: db reference unmutated" % label)
	assert_true(s._rating_batch == before.rating_batch, "%s: _rating_batch unmutated" % label)
	assert_eq(s.life_over, bool(before.life_over), "%s: life_over unmutated" % label)
	assert_eq(s.playthrough_status, str(before.playthrough_status), "%s: playthrough_status unmutated" % label)


func _assert_valid_base_save() -> Dictionary:
	var valid: Dictionary = _valid_off_dict()
	assert_true(
		bool(_valid_off_dict_load_check.get("ok", false)),
		"base valid save loads cleanly before mutation: %s" % str(_valid_off_dict_load_check.get("lines", []))
	)
	return valid


func _assert_rejected(r: Dictionary, expected_substr: String, label: String) -> void:
	assert_false(bool(r.get("ok", true)), "%s: refused" % label)
	var lines: Array = Array(r.get("lines", []))
	assert_false(lines.is_empty(), "%s: rejection includes error lines" % label)
	var msg: String = str(lines[0]) if not lines.is_empty() else ""
	assert_false(msg.is_empty(), "%s: rejection error message non-empty" % label)
	assert_true(
		msg.contains(expected_substr),
		"%s: expected error containing '%s', got '%s'" % [label, expected_substr, msg]
	)


func test_pre_mutation_version_and_envelope_gates_leave_session_untouched() -> void:
	var s := _base_on_session()
	var valid: Dictionary = _assert_valid_base_save()
	var before: Dictionary = _snapshot_session(s)

	# Non-Dictionary root
	_assert_rejected(s.load_dict(null), "must be a Dictionary", "null root")
	_assert_unmutated(s, before, "null root")
	_assert_rejected(s.load_dict([]), "must be a Dictionary", "Array root")
	_assert_unmutated(s, before, "Array root")

	# Exact-int version checks: null, float 1.5, string "3", bool true, retired v1, future v99
	for bad_ver in [null, 1.5, "3", true, 1, 99]:
		var d: Dictionary = valid.duplicate(false)
		d["version"] = bad_ver
		_assert_rejected(s.load_dict(d), "not supported", "version=%s" % str(bad_ver))
		_assert_unmutated(s, before, "version=%s" % str(bad_ver))

	# Retired version 2 dedicated 300-level ladder message
	var d_v2: Dictionary = valid.duplicate(false)
	d_v2["version"] = 2
	_assert_rejected(s.load_dict(d_v2), "300-level", "version=2")
	_assert_unmutated(s, before, "version=2")

	# Missing version key
	var d_nover: Dictionary = valid.duplicate(false)
	d_nover.erase("version")
	_assert_rejected(s.load_dict(d_nover), "not supported", "missing version")
	_assert_unmutated(s, before, "missing version")

	# Invalid 64-bit integer strings / overflow / non-int
	for bad_int in ["abc", "3.5", " 42 ", "", "99999999999999999999999999", null, 1.5]:
		var d_seed: Dictionary = valid.duplicate(false)
		d_seed["seed"] = bad_int
		_assert_rejected(s.load_dict(d_seed), "invalid 'seed'", "bad seed=%s" % str(bad_int))
		_assert_unmutated(s, before, "bad seed=%s" % str(bad_int))

		var d_rng: Dictionary = valid.duplicate(false)
		d_rng["rng_state"] = bad_int
		_assert_rejected(s.load_dict(d_rng), "invalid 'rng_state'", "bad rng_state=%s" % str(bad_int))
		_assert_unmutated(s, before, "bad rng_state=%s" % str(bad_int))

	# Missing required envelope key
	var d_no_pid: Dictionary = valid.duplicate(false)
	d_no_pid.erase("player_id")
	_assert_rejected(s.load_dict(d_no_pid), "missing required field 'player_id'", "missing player_id")
	_assert_unmutated(s, before, "missing player_id")

	s.shutdown()


func test_fail_closed_w_meta_gates_and_observational_data_version() -> void:
	var s := _base_off_session()
	var valid: Dictionary = _assert_valid_base_save()
	var before: Dictionary = _snapshot_session(s)

	# Missing w_meta MUST be refused (fail-closed, no if-not-empty bypass!)
	var d_nometa: Dictionary = _shallow_world_copy(valid)
	d_nometa["db"]["tables"]["world"].erase("w_meta")
	_assert_rejected(s.load_dict(d_nometa), "missing world metadata (w_meta)", "missing w_meta")
	_assert_unmutated(s, before, "missing w_meta")

	# Empty w_meta {} MUST be refused
	var d_empty: Dictionary = _shallow_world_copy(valid)
	d_empty["db"]["tables"]["world"]["w_meta"] = {}
	_assert_rejected(s.load_dict(d_empty), "missing world metadata (w_meta)", "empty w_meta")
	_assert_unmutated(s, before, "empty w_meta")

	# Bad map_version refused
	var d_map: Dictionary = _shallow_world_copy(valid)
	d_map["db"]["tables"]["world"]["w_meta"]["map_version"] = "bad_map_hash"
	_assert_rejected(s.load_dict(d_map), "map version bad_map_hash", "wrong map_version")
	_assert_unmutated(s, before, "wrong map_version")

	# Bad provinces_version refused (non-int and wrong int)
	var d_prov: Dictionary = _shallow_world_copy(valid)
	d_prov["db"]["tables"]["world"]["w_meta"]["provinces_version"] = 999
	_assert_rejected(s.load_dict(d_prov), "provinces version 999", "wrong provinces_version")
	_assert_unmutated(s, before, "wrong provinces_version")

	# Bad world_data_version refused
	var d_wdv: Dictionary = _shallow_world_copy(valid)
	d_wdv["db"]["tables"]["world"]["w_meta"]["world_data_version"] = 999
	_assert_rejected(s.load_dict(d_wdv), "world data version 999", "wrong world_data_version")
	_assert_unmutated(s, before, "wrong world_data_version")

	# Fast-path w_meta check must refuse BEFORE WorldDB.from_dict() even if another table is corrupt
	var d_fast: Dictionary = _shallow_world_copy(valid)
	d_fast["db"]["tables"]["world"]["w_meta"]["world_data_version"] = 999
	d_fast["db"]["tables"]["events"] = "corrupt_non_dict"
	_assert_rejected(s.load_dict(d_fast), "world data version 999", "fast-path w_meta")
	_assert_unmutated(s, before, "fast-path w_meta")

	# Observational data_version MUST NEVER cause refusal (ADR-0009 Alternative 3)
	var d_obs: Dictionary = _shallow_world_copy(valid)
	d_obs["db"]["tables"]["world"]["w_meta"]["data_version"] = "different_content_hash_1234"
	var t := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree())
	t.ratings_background = false
	var r_obs: Dictionary = t.load_dict(d_obs)
	assert_true(bool(r_obs.ok), "different observational data_version still loads cleanly: %s" % str(r_obs.lines))

	s.shutdown()
	t.shutdown()


func test_map_knowledge_hardening_base64_and_bounds() -> void:
	var s := _base_off_session()
	var valid: Dictionary = _assert_valid_base_save()
	var before: Dictionary = _snapshot_session(s)

	# Corrupt base64 charset and bad length rejected WITHOUT calling Marshalls.base64_to_raw()
	for bad_b64 in ["!!!not-base64!!!", "ABC", "AB=C", "AAAA\n"]:
		assert_false(MapKnowledge.is_valid_base64(bad_b64), "is_valid_base64 rejects '%s'" % bad_b64)
		var d: Dictionary = valid.duplicate(false)
		d["knowledge"] = (valid["knowledge"] as Dictionary).duplicate(false)
		d["knowledge"]["known"] = bad_b64
		_assert_rejected(s.load_dict(d), "not valid base64", "corrupt base64 '%s'" % bad_b64)
		_assert_unmutated(s, before, "corrupt base64")

	# Truncated bitset (valid base64 "AAAA" = 3 bytes, far smaller than 540*360/8 = 24300 bytes)
	var d_trunc: Dictionary = valid.duplicate(false)
	d_trunc["knowledge"] = (valid["knowledge"] as Dictionary).duplicate(false)
	d_trunc["knowledge"]["known"] = "AAAA"
	_assert_rejected(s.load_dict(d_trunc), "byte length", "truncated bitset")
	_assert_unmutated(s, before, "truncated bitset")

	# Mismatched zero dimension (w > 0, h == 0)
	var d_dim: Dictionary = valid.duplicate(false)
	d_dim["knowledge"] = {"w": 10, "h": 0, "known": "", "crossed": "", "places": [], "clues": [], "found": {}}
	_assert_rejected(s.load_dict(d_dim), "both be zero or both positive", "mismatched zero dim")
	_assert_unmutated(s, before, "mismatched zero dim")

	# Out-of-bounds dimensions (exceeds continent grid)
	var d_big: Dictionary = valid.duplicate(false)
	d_big["knowledge"] = {"w": 99999, "h": 99999, "known": "", "crossed": "", "places": [], "clues": [], "found": {}}
	_assert_rejected(s.load_dict(d_big), "out of bounds", "oversized dim")
	_assert_unmutated(s, before, "oversized dim")

	# Direct MapKnowledge.from_dict() returns null on malformed dict and bounds-guards _bit_get/_bit_set
	assert_true(MapKnowledge.from_dict({"w": 8, "h": 8, "known": "!!!", "crossed": "AAAAAAAAAAAA"}) == null, "from_dict returns null on bad base64")
	var tiny := MapKnowledge.new()
	tiny.width = 16
	tiny.height = 16
	tiny._known = PackedByteArray([0])   # deliberately short buffer
	tiny._bit_set(tiny._known, 15, 15)   # must not crash out-of-bounds
	assert_false(tiny._bit_get(tiny._known, 15, 15), "_bit_get safely returns false past buffer end")
	tiny._bit_set(tiny._known, 0, 0)
	assert_true(tiny._bit_get(tiny._known, 0, 0), "_bit_set/_bit_get work in-bounds")

	s.shutdown()


func test_64bit_seed_and_negative_int64_rng_state_round_trip() -> void:
	# Seed strictly > 2^53 (9007199254740992) that would silently round as a raw JSON float!
	var big_seed: int = 9007199254740993
	var s := _session(big_seed)
	# Force a negative signed int64 rng.state (bit 63 set, occurs ~50% of the time in PCG).
	var neg_state: int = -4242424242424242421
	s.rng.state = neg_state
	assert_eq(s.rng.state, neg_state, "negative int64 rng.state accepted by Godot RNG")

	var raw: Dictionary = s.to_dict(false)
	assert_true(raw["seed"] is String, "seed serialized as String")
	assert_eq(raw["seed"], str(big_seed), "64-bit seed exact decimal string")
	assert_eq(raw["rng_state"], str(neg_state), "negative int64 rng_state exact decimal string")

	var json: String = JSON.stringify(raw, "", false, true)
	var parsed: Dictionary = JSON.parse_string(json)
	var t := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree())
	t.ratings_background = false
	var r: Dictionary = t.load_dict(parsed)
	assert_true(bool(r.ok), "64-bit save loads: %s" % str(r.lines))
	assert_eq(t.seed_value, big_seed, "64-bit seed > 2^53 round-tripped bit-exact")
	assert_eq(t.rng.seed, s.rng.seed, "rng.seed round-tripped bit-exact")
	assert_eq(t.rng.state, neg_state, "negative int64 rng.state round-tripped bit-exact (assigned after rng.seed)")
	assert_eq(t.rng.randi(), s.rng.randi(), "next RNG draw matches bit-for-bit")
	assert_eq(t.rng.randi(), s.rng.randi(), "second RNG draw matches bit-for-bit")

	# SeasonBatch.game_seed > 2^53 string round-trip
	var batch := SeasonBatch.new(s.ratings)
	batch.game_seed = big_seed
	batch.season = 12
	batch.budget = 100
	batch.panel_budget = 40
	batch.ran = true
	var bdict: Dictionary = batch.results_to_dict()
	assert_true(bdict["game_seed"] is String, "SeasonBatch game_seed serialized as String")
	var bjson: Dictionary = JSON.parse_string(JSON.stringify(bdict, "", false, true))
	var back_batch: SeasonBatch = SeasonBatch.from_results(s.ratings, bjson)
	assert_true(back_batch != null, "SeasonBatch.from_results succeeded")
	assert_eq(back_batch.game_seed, big_seed, "SeasonBatch 64-bit game_seed > 2^53 exact")

	# Backward compatibility: legacy JSON float seed <= 2^53 still accepted
	var legacy: Dictionary = parsed.duplicate(false)
	legacy["seed"] = 4242.0
	var t_leg := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree())
	t_leg.ratings_background = false
	assert_true(bool(t_leg.load_dict(legacy).ok), "legacy float seed <= 2^53 accepted")
	assert_eq(t_leg.seed_value, 4242, "legacy float seed restored as int")

	s.shutdown()
	t.shutdown()
	t_leg.shutdown()


func test_mid_season_rating_current_round_trip_determinism() -> void:
	var a := _base_on_session()
	a.cultivate(1)
	# Mid-season mutation BEFORE saving: raise player level/stats so re-planning would diverge!
	a.player.linh_thach += 500
	a.sync_player()

	var raw: Dictionary = a.to_dict(false)
	assert_false(Dictionary(raw.get("rating_pending", {})).is_empty(), "rating_pending serialized")
	assert_false(Dictionary(raw.get("rating_current", {})).is_empty(), "rating_current serialized mid-season")
	assert_true(raw["rating_current"]["game_seed"] is String, "rating_current game_seed is String")

	var saved: Dictionary = JSON.parse_string(JSON.stringify(raw, "", false, true))
	var b := GameSession.new(_gd_small(true), LlmService.new(_gd_small(true)), TestFixtures.tree())
	b.ratings_background = false
	var lr: Dictionary = b.load_dict(saved)
	assert_true(bool(lr.ok), "mid-season ratings save loaded: %s" % str(lr.lines))
	assert_true(b._rating_batch != null, "rating_current restored into _rating_batch")
	assert_true(b._rating_batch.ran, "restored _rating_batch already ran (not re-planned)")
	assert_eq(b._rating_batch.season, a._rating_batch.season, "restored batch season matches")
	assert_eq(b._rating_batch.panel_fights, a._rating_batch.panel_fights, "restored panel_fights matches")
	assert_eq(b._rating_batch.pair_fights, a._rating_batch.pair_fights, "restored pair_fights matches")

	# Advancing a season and finishing ratings produces identical ratings and RNG state.
	a._pass_season("cultivate")
	b._pass_season("cultivate")
	a._finish_ratings(true)
	b._finish_ratings(true)
	var ra: Dictionary = {}
	var rb: Dictionary = {}
	for rec in a.db.all(RatingService.TABLE):
		if str(rec.id) != RatingService.SEASON_RECORD:
			ra[str(rec.id)] = [float(rec.base), float(rec.offset), int(rec.n), str(rec.state)]
	for rec in b.db.all(RatingService.TABLE):
		if str(rec.id) != RatingService.SEASON_RECORD:
			rb[str(rec.id)] = [float(rec.base), float(rec.offset), int(rec.n), str(rec.state)]
	assert_eq(rb, ra, "mid-season reloaded ratings match unsaved run exactly")
	assert_eq(b.rng.state, a.rng.state, "mid-season reloaded RNG state matches unsaved run")

	# Legacy save omitting rating_current still loads and re-plans _rating_batch.
	var legacy: Dictionary = saved.duplicate(false)
	legacy.erase("rating_current")
	var c := GameSession.new(_gd_small(true), LlmService.new(_gd_small(true)), TestFixtures.tree())
	c.ratings_background = false
	assert_true(bool(c.load_dict(legacy).ok), "legacy save without rating_current loads")
	assert_true(c._rating_batch != null, "legacy save re-plans _rating_batch")

	a.shutdown()
	b.shutdown()
	c.shutdown()


func test_os_entropy_playthrough_id_zero_rng_draws_and_death_reloaded_latching() -> void:
	# Two identical new_game(same_seed, same_spec) calls must mint distinct playthrough_ids
	# while consuming ZERO draws from session.rng!
	var s1 := _session(7705)
	var s2 := _session(7705)
	assert_true(s1.playthrough_id != "", "s1 minted non-empty playthrough_id")
	assert_true(s2.playthrough_id != "", "s2 minted non-empty playthrough_id")
	assert_true(s1.playthrough_id != s2.playthrough_id, "same-seed retries get distinct OS-entropy playthrough_ids")
	assert_eq(s1.rng.seed, s2.rng.seed, "0 session.rng draws: rng.seed identical")
	assert_eq(s1.rng.state, s2.rng.state, "0 session.rng draws: rng.state identical")
	assert_eq(s1.player.thien_phu, s2.player.thien_phu, "0 session.rng draws: player stats identical")

	# Deterministic override via spec.playthrough_id still honored
	var s_det := _session(7705, false, null, {"playthrough_id": "pt_fixed_test_id"})
	assert_eq(s_det.playthrough_id, "pt_fixed_test_id", "spec.playthrough_id override honored")
	assert_eq(s_det.rng.state, s1.rng.state, "override also consumes 0 session.rng draws")

	# Inject CodexStore with death record -> loading pre-death One Life save latches death_reloaded = true
	var codex_store := CodexStore.new("")
	var s_live := _base_off_session(codex_store)
	var pre_death: Dictionary = JSON.parse_string(JSON.stringify(s_live.to_dict(false), "", false, true))
	s_live._end_life("Slain in battle", "", "duel")
	assert_true(codex_store.has_life_for_playthrough(s_live.playthrough_id), "Codex recorded death")

	var s_reload := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree(), codex_store)
	s_reload.ratings_background = false
	assert_true(bool(s_reload.load_dict(pre_death).ok), "pre-death One Life save loads")
	assert_true(s_reload.death_reloaded, "death_reloaded latched from injected CodexStore")
	assert_false(Achievements.one_life_eligible(s_reload), "one_life prestige denied after reload")

	# Empty playthrough_id == "" on One Life save MUST deny one_life prestige (never bypass reload detection!)
	var empty_id_save: Dictionary = pre_death.duplicate(false)
	empty_id_save["playthrough_id"] = ""
	var s_empty := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree(), CodexStore.new(""))
	s_empty.ratings_background = false
	assert_true(bool(s_empty.load_dict(empty_id_save).ok), "legacy empty playthrough_id One Life save loads")
	assert_true(s_empty.death_reloaded, "empty playthrough_id latches death_reloaded = true")
	assert_false(Achievements.one_life_eligible(s_empty), "empty playthrough_id denies one_life prestige eligibility")

	s1.shutdown()
	s2.shutdown()
	s_det.shutdown()
	s_live.shutdown()
	s_reload.shutdown()
	s_empty.shutdown()


func test_state_tuple_validation_and_ended_read_only_enforcement() -> void:
	var s := _base_off_session()
	var valid: Dictionary = _assert_valid_base_save()
	var before: Dictionary = _snapshot_session(s)

	# Unrecognized playthrough_mode refused
	var d_mode: Dictionary = valid.duplicate(false)
	d_mode["playthrough_mode"] = "hardcore"
	_assert_rejected(s.load_dict(d_mode), "unrecognized playthrough_mode 'hardcore'", "bad mode")
	_assert_unmutated(s, before, "bad mode")

	# Unrecognized playthrough_status ("awaiting_succession") refused
	var d_st: Dictionary = valid.duplicate(false)
	d_st["playthrough_status"] = "awaiting_succession"
	_assert_rejected(s.load_dict(d_st), "unrecognized playthrough_status 'awaiting_succession'", "awaiting_succession")
	_assert_unmutated(s, before, "awaiting_succession")

	# Contradictory tuples refused
	var d_act_dead: Dictionary = valid.duplicate(false)
	d_act_dead["life_over"] = true
	d_act_dead["playthrough_status"] = "active"
	_assert_rejected(s.load_dict(d_act_dead), "inconsistent active playthrough state", "active+life_over")
	_assert_unmutated(s, before, "active+life_over")

	var d_suc_ol: Dictionary = _shallow_player_copy(valid)
	d_suc_ol["life_over"] = true
	d_suc_ol["playthrough_mode"] = "one_life"
	d_suc_ol["playthrough_status"] = "succession"
	d_suc_ol["db"]["tables"]["people"][d_suc_ol["player_id"]]["alive"] = false
	_assert_rejected(s.load_dict(d_suc_ol), "inconsistent succession playthrough state", "succession+one_life")
	_assert_unmutated(s, before, "succession+one_life")

	var d_end_alive: Dictionary = _shallow_player_copy(valid)
	d_end_alive["life_over"] = true
	d_end_alive["playthrough_status"] = "ended"
	d_end_alive["db"]["tables"]["people"][d_end_alive["player_id"]]["alive"] = true
	_assert_rejected(s.load_dict(d_end_alive), "inconsistent ended playthrough state", "ended+alive")
	_assert_unmutated(s, before, "ended+alive")

	# Non-empty pending_perk_offer on non-active save or unknown perk id refused
	var first_perk_id: String = str(ProgressionEdges.perks(s.gd)[0].id)
	var d_perk_dead: Dictionary = _shallow_player_copy(valid)
	d_perk_dead["life_over"] = true
	d_perk_dead["playthrough_status"] = "ended"
	d_perk_dead["db"]["tables"]["people"][d_perk_dead["player_id"]]["alive"] = false
	d_perk_dead["pending_perk_offer"] = [first_perk_id]
	_assert_rejected(s.load_dict(d_perk_dead), "non-empty 'pending_perk_offer'", "perk_offer on ended")
	_assert_unmutated(s, before, "perk_offer on ended")

	var d_perk_bad: Dictionary = valid.duplicate(false)
	d_perk_bad["pending_perk_offer"] = ["nonexistent_perk_xyz"]
	_assert_rejected(s.load_dict(d_perk_bad), "unknown perk 'nonexistent_perk_xyz'", "unknown perk id")
	_assert_unmutated(s, before, "unknown perk id")

	var d_pctx_bad: Dictionary = valid.duplicate(false)
	d_pctx_bad["pending_perk_context"] = "invalid_ctx"
	_assert_rejected(s.load_dict(d_pctx_bad), "unrecognized 'pending_perk_context' 'invalid_ctx'", "invalid perk context")
	_assert_unmutated(s, before, "invalid perk context")

	# Valid ended save loads into read-only mode blocking all mutating/time-passing actions
	s._end_life("Old age", "", "old_age")
	var ended_save: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict(false), "", false, true))
	var t_end := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree())
	t_end.ratings_background = false
	var r_end: Dictionary = t_end.load_dict(ended_save)
	assert_true(bool(r_end.ok), "valid ended save loads cleanly: %s" % str(r_end.lines))
	assert_eq(t_end.playthrough_status, KarmicRules.STATUS_ENDED, "status is ended")
	assert_true(t_end.life_over, "life_over is true")
	assert_false(t_end.player.alive, "player is dead")

	# Mutating/time-passing actions blocked cleanly
	assert_false(bool(t_end.cultivate(1).ok), "ended: cultivate blocked")
	assert_false(bool(t_end.closed_door(1).ok), "ended: closed_door blocked")
	assert_false(bool(t_end.buy("i1").ok), "ended: buy blocked")
	assert_false(bool(t_end.tree_allocate(1, false).ok), "ended: tree_allocate blocked")
	assert_false(bool(t_end.tree_choose_start("hoa").ok), "ended: tree_choose_start blocked")
	assert_false(bool(t_end.abode_sleep("w1").ok), "ended: abode_sleep blocked")
	assert_false(bool(t_end.learn_diagram("line").ok), "ended: learn_diagram blocked")
	assert_false(bool(t_end.succeed_heir("p1").ok), "ended: succeed_heir blocked")
	assert_false(bool(t_end.succeed_rebirth({"name": "New"}).ok), "ended: succeed_rebirth blocked")
	assert_false(bool(t_end.end_playthrough().ok), "ended: end_playthrough blocked")

	# Read-only inspection still works on ended save
	assert_true(t_end.clock_label() != "", "ended: clock_label inspectable")
	assert_true(t_end.sheet() != null, "ended: character sheet inspectable")

	s.shutdown()
	t_end.shutdown()


func test_deep_copy_isolation_transient_hygiene_and_counter_clamping() -> void:
	var s := _base_off_session()
	var first_perk_id: String = str(ProgressionEdges.perks(s.gd)[0].id)
	s.pending_event = {"title": "Test Event", "nested": {"x": 1}}
	s.pending_meta = {"source": "template", "warnings": ["w1"]}
	s.pending_mercy = {"title": "Mercy", "target_id": "p2"}
	s.pending_perk_offer = [first_perk_id]
	s.pending_perk_context = "birth"
	s.co_duyen_used = {0: 2}
	s._bulk_left = 4
	s._bulk_share = 50

	var dump: Dictionary = s.to_dict()
	# to_dict() called multi_end(), clearing transient bulk counters
	assert_eq(s._bulk_left, -1, "to_dict() releases _bulk_left via multi_end()")
	assert_eq(s._bulk_share, 0, "to_dict() releases _bulk_share via multi_end()")

	# Mutating dump after to_dict() must NOT alias live session s
	dump["pending_event"]["nested"]["x"] = 999
	dump["pending_meta"]["warnings"].append("tampered")
	dump["pending_mercy"]["target_id"] = "tampered"
	dump["pending_perk_offer"].append("tampered")
	dump["co_duyen_used"][0] = 999
	assert_eq(int(s.pending_event.nested.x), 1, "to_dict isolates pending_event")
	assert_eq(s.pending_meta.warnings, ["w1"], "to_dict isolates pending_meta")
	assert_eq(str(s.pending_mercy.target_id), "p2", "to_dict isolates pending_mercy")
	assert_eq(s.pending_perk_offer, [first_perk_id], "to_dict isolates pending_perk_offer")
	assert_eq(int(s.co_duyen_used[0]), 2, "to_dict isolates co_duyen_used")

	# Now load into a reused dirty session with negative/unclamped counters in input
	var clean_dump: Dictionary = s.to_dict()
	clean_dump["karma"] = -5
	clean_dump["k_new_this_life"] = -3
	clean_dump["start_realm_this_life"] = -2
	clean_dump["recognition_used"] = 99
	clean_dump["season"] = 99

	var t := _base_off_session()
	t._notices = ["stale notice"]
	t._events = [{"kind": "stale"}]
	t.last_rating_batch = {"season": 99}
	t.last_tribulation = {"step": "stale"}
	t._bulk_left = 3
	t._bulk_share = 20

	var lr: Dictionary = t.load_dict(clean_dump)
	assert_true(bool(lr.ok), "load_dict succeeded: %s" % str(lr.lines))
	assert_eq(t._notices, [], "transient _notices cleared on load")
	assert_eq(t._events, [], "transient _events cleared on load")
	assert_eq(t.last_rating_batch, {}, "transient last_rating_batch cleared on load")
	assert_eq(t.last_tribulation, {}, "transient last_tribulation cleared on load")
	assert_eq(t._bulk_left, -1, "transient _bulk_left cleared on load")
	assert_eq(t._bulk_share, 0, "transient _bulk_share cleared on load")
	assert_true(t.event_engine.busy, "event_engine.busy restored when pending_event/pending_mercy non-empty")

	# Counters clamped safely
	assert_eq(t.karma, 0, "karma clamped >= 0")
	assert_eq(t.k_new_this_life, 0, "k_new_this_life clamped >= 0")
	assert_eq(t.start_realm_this_life, 0, "start_realm_this_life clamped >= 0")
	assert_eq(t.recognition_used, KarmicRules.recognition_max(t.gd), "recognition_used clamped <= recognition_max")
	assert_eq(t.season, int(t.gd.cultivation_rules().seasons_per_year) - 1, "season clamped to seasons_per_year - 1")

	# Mutating clean_dump AFTER load_dict() must NOT alias loaded session t
	clean_dump["pending_event"]["nested"]["x"] = 777
	clean_dump["pending_meta"]["warnings"].append("after_load")
	clean_dump["pending_mercy"]["target_id"] = "after_load"
	clean_dump["pending_perk_offer"].append("after_load")
	clean_dump["co_duyen_used"][0] = 777
	assert_eq(int(t.pending_event.nested.x), 1, "load_dict isolates pending_event")
	assert_eq(t.pending_meta.warnings, ["w1"], "load_dict isolates pending_meta")
	assert_eq(str(t.pending_mercy.target_id), "p2", "load_dict isolates pending_mercy")
	assert_eq(t.pending_perk_offer, [first_perk_id], "load_dict isolates pending_perk_offer")
	assert_eq(int(t.co_duyen_used[0]), 2, "load_dict isolates co_duyen_used")

	# shutdown() releases bulk counters cleanly
	t._bulk_left = 2
	t._bulk_share = 10
	t.shutdown()
	assert_eq(t._bulk_left, -1, "shutdown() releases _bulk_left")
	assert_eq(t._bulk_share, 0, "shutdown() releases _bulk_share")

	s.shutdown()


func test_rule8_prune_removed_tree_nodes_guards_beasts_dedups_and_reanchors_start() -> void:
	var s := _base_off_session()
	# Beast record must be ignored completely by prune_removed_tree_nodes
	var beast_rec := {"is_beast": true, "tree_nodes": [999999], "tree_points": 0, "tree_baseline": DaoDoTree.BASELINE}
	assert_eq(s.prune_removed_tree_nodes(beast_rec), 0, "beasts ignored by prune_removed_tree_nodes")
	assert_eq(int(beast_rec.tree_points), 0, "beasts receive 0 refunded tree_points")

	# Missing start node + duplicate removed id: re-anchors start node without refunding free start, deduplicates
	var rec := {
		"is_beast": false,
		"tree_nodes": [999998, 999998, 999997],
		"tree_points": 2,
		"capabilities": [1],
		"linh_can": {"elements": {"hoa": 70}, "variants": {}, "rolled": [], "declined": []},
		"tree_baseline": DaoDoTree.BASELINE,
	}
	var dropped: int = s.prune_removed_tree_nodes(rec)
	assert_eq(dropped, 2, "two unique removed nodes counted (duplicate ignored)")
	assert_eq(rec.tree_nodes.size(), 1, "re-anchored to valid start node")
	assert_true(s.tree.start_of.has(int(rec.tree_nodes[0])), "re-anchored node is a valid start")
	assert_eq(int(rec.tree_points), 3, "only 1 point refunded (free start node not refunded)")
	assert_eq(rec.capabilities, [], "capabilities recomputed from surviving nodes")
	assert_eq(s.prune_removed_tree_nodes(rec), 0, "second pass is idempotent (0 mutations)")

	s.shutdown()


func test_cached_session_and_cached_world_isolate_mutations_between_restores() -> void:
	var a := _base_off_session()
	var b := _base_off_session()
	var orig_lt: int = b.player.linh_thach
	var orig_name: String = b.player.name
	var orig_rng_state: int = b.rng.state
	var orig_people_count: int = b.db.count("people")
	var orig_clues_count: int = b.knowledge.clues.size()

	# Heavily mutate session A across player, WorldDB, nested session dicts, MapKnowledge, and RNG.
	a.player.linh_thach = orig_lt + 999999
	a.player.name = "MUTATED_A"
	a.sync_player()
	a.db.get_record("places", a.player.location_id)["name"] = "MUTATED_PLACE"
	a.db.add("people", {"name": "Injected NPC", "alive": true})
	a.pending_event = {"id": "mutated_ev", "nested": {"v": 42}}
	a.co_duyen_used[0] = 77
	a.knowledge.clues.append({"slot": "S-MUT", "kind": "rumour", "region": "r0", "quality": 0.5, "false": true})
	a.rng.randi()

	# Session B (already restored) and session C (restored AFTER A's mutations) must be completely untouched.
	var c := _base_off_session()
	for label_sess in [["B", b], ["C", c]]:
		var lbl: String = str(label_sess[0])
		var x: GameSession = label_sess[1] as GameSession
		assert_eq(x.player.linh_thach, orig_lt, "cached_session %s linh_thach isolated" % lbl)
		assert_eq(x.player.name, orig_name, "cached_session %s player.name isolated" % lbl)
		assert_eq(x.rng.state, orig_rng_state, "cached_session %s rng.state isolated" % lbl)
		assert_eq(x.db.count("people"), orig_people_count, "cached_session %s db.people count isolated" % lbl)
		assert_true(str(x.db.get_record("places", x.player.location_id).get("name", "")) != "MUTATED_PLACE", "cached_session %s place record isolated" % lbl)
		assert_true(x.pending_event.is_empty(), "cached_session %s pending_event isolated" % lbl)
		assert_true(x.co_duyen_used.is_empty(), "cached_session %s co_duyen_used isolated" % lbl)
		assert_eq(x.knowledge.clues.size(), orig_clues_count, "cached_session %s MapKnowledge clues isolated" % lbl)

	# Verify TestFixtures.cached_world isolation as well.
	var w1 := TestFixtures.cached_world(7709, _gd_small(false))
	var w_orig_places: int = w1.count("places")
	var first_place_id: String = str(w1.all("places")[0].id)
	var first_place_name: String = str(w1.get_record("places", first_place_id).name)
	w1.get_record("places", first_place_id)["name"] = "MUTATED_WORLD_PLACE"
	w1.add("places", {"name": "Extra Place"})
	var w2 := TestFixtures.cached_world(7709, _gd_small(false))
	assert_eq(w2.count("places"), w_orig_places, "cached_world place count isolated")
	assert_eq(str(w2.get_record("places", first_place_id).name), first_place_name, "cached_world place name isolated")

	a.shutdown()
	b.shutdown()
	c.shutdown()


class _PersistStub extends RefCounted:
	var db: WorldDB
	var gd: GameData
	var items: ItemFactory


func test_pending_way_glimpse_fail_closed_validation_rejects_corrupt_shapes() -> void:
	var s := _base_off_session()
	var valid: Dictionary = _assert_valid_base_save()
	var before: Dictionary = _snapshot_session(s)
	var way_ids: PackedStringArray = DaoWay.way_ids(s.gd)
	assert_true(way_ids.size() > 0, "dao.json provides at least one Way id")
	var valid_way: String = str(way_ids[0])

	# Corrupt pending_way_glimpse shapes must fail closed with zero session mutation.
	var bad_cases: Array = [
		["non_dict", ["bad"], "'pending_way_glimpse' must be a Dictionary"],
		["unknown_way_id", {"realm": 1, "offer": ["nonexistent_way_xyz"]}, "unknown Way 'nonexistent_way_xyz'"],
		["empty_offer", {"realm": 1, "offer": []}, "'pending_way_glimpse.offer' must be a non-empty Array"],
		["blank_way_id", {"realm": 1, "offer": ["   "]}, "invalid Way id"],
		["non_string_way_id", {"realm": 1, "offer": [123]}, "invalid Way id"],
		["negative_realm", {"realm": -1, "offer": [valid_way]}, "'pending_way_glimpse.realm' must be a non-negative integer"],
		["float_realm", {"realm": 1.5, "offer": [valid_way]}, "'pending_way_glimpse.realm' must be a non-negative integer"],
		["negative_rerolls", {"realm": 1, "offer": [valid_way], "rerolls_used": -1}, "'pending_way_glimpse.rerolls_used' must be a non-negative integer"],
		["float_rerolls", {"realm": 1, "offer": [valid_way], "rerolls_used": 0.5}, "'pending_way_glimpse.rerolls_used' must be a non-negative integer"],
		["bad_slot_key_str", {"realm": 1, "offer": [valid_way], "slot_key": "bad_slot"}, "'pending_way_glimpse.slot_key' is invalid"],
		["bad_slot_key_neg", {"realm": 1, "offer": [valid_way], "slot_key": "-2"}, "'pending_way_glimpse.slot_key' is invalid"],
		["bad_slot_key_int", {"realm": 1, "offer": [valid_way], "slot_key": 42}, "'pending_way_glimpse.slot_key' must be a String"],
		["bad_source_event", {"realm": 1, "offer": [valid_way], "source_event": 99}, "'pending_way_glimpse.source_event' must be a String"],
	]
	for entry in bad_cases:
		var lbl: String = str(entry[0])
		var expected_err: String = str(entry[2])
		var d: Dictionary = valid.duplicate(false)
		d["pending_way_glimpse"] = entry[1]
		_assert_rejected(s.load_dict(d), expected_err, "way_glimpse:%s" % lbl)
		_assert_unmutated(s, before, "way_glimpse:%s" % lbl)

	# Non-active playthrough with a syntactically valid pending_way_glimpse must be rejected.
	var d_ended: Dictionary = _shallow_player_copy(valid)
	d_ended["life_over"] = true
	d_ended["playthrough_status"] = KarmicRules.STATUS_ENDED
	d_ended["db"]["tables"]["people"][d_ended["player_id"]]["alive"] = false
	d_ended["pending_way_glimpse"] = {"realm": 1, "offer": [valid_way], "source_event": "ev_test"}
	_assert_rejected(s.load_dict(d_ended), "non-empty 'pending_way_glimpse' on a non-active playthrough", "way_glimpse:ended")
	_assert_unmutated(s, before, "way_glimpse:ended")

	# Valid pending_way_glimpse (avatar and numeric slot_key) loads cleanly and preserves fields.
	for slot_k in [DaoWay.AVATAR_GLIMPSE_KEY, "0"]:
		var d_ok: Dictionary = valid.duplicate(false)
		d_ok["pending_way_glimpse"] = {
			"realm": 2,
			"offer": [valid_way],
			"source_event": "ev_glimpse",
			"rerolls_used": 1,
			"slot_key": slot_k,
		}
		var t := GameSession.new(_gd_small(false), LlmService.new(_gd_small(false)), TestFixtures.tree())
		t.ratings_background = false
		var r_ok: Dictionary = t.load_dict(d_ok)
		assert_true(bool(r_ok.ok), "valid pending_way_glimpse (slot_key=%s) loads: %s" % [slot_k, str(r_ok.lines)])
		assert_eq(int(t.pending_way_glimpse.get("realm", -1)), 2, "realm restored")
		assert_eq(t.pending_way_glimpse.get("offer", []), [valid_way], "offer restored")
		assert_eq(int(t.pending_way_glimpse.get("rerolls_used", -1)), 1, "rerolls_used restored")
		assert_eq(str(t.pending_way_glimpse.get("slot_key", "")), slot_k, "slot_key restored")
		t.shutdown()

	s.shutdown()


func test_migrate_world_schema_idempotency_sect_backfill_bereavement_and_authored_rank() -> void:
	var gd := _gd_small(false)
	var hist: Dictionary = gd.file("world_history")
	var rank_map: Dictionary = Dictionary(gd.world_gen().get("continent", {}).get("authored_rank", {}))

	# Locate a real history sect and a cast person in that sect with a mapped rank.
	var sect_src: Dictionary = {}
	for raw_s in Array(hist.get("sects", [])):
		if raw_s is Dictionary and str((raw_s as Dictionary).get("key", "")) != "":
			sect_src = raw_s as Dictionary
			break
	assert_false(sect_src.is_empty(), "world_history has a sect entry")
	var skey: String = str(sect_src.get("key", ""))

	var cast_src: Dictionary = {}
	for raw_p in Array(hist.get("people", [])):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var prk: String = str(pd.get("rank", "")).strip_edges()
			var pck: String = str(pd.get("key", "")).strip_edges()
			if (
				str(pd.get("sect", "")).strip_edges() == skey
				and prk != ""
				and str(rank_map.get(prk, "")) != ""
				and not _QCommon.CANON_OLD_CAST.has(pck)
			):
				cast_src = pd
				break
	assert_false(cast_src.is_empty(), "world_history has a cast person for sect '%s'" % skey)
	var ckey: String = str(cast_src.get("key", ""))
	var raw_rank: String = str(cast_src.get("rank", "")).strip_edges()
	var mapped_rank: String = str(rank_map.get(raw_rank, ""))

	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "world_schema_migration": 0})
	db.put("sects", {"id": "s_mig", "key": skey, "status": "active", "name": "Mig Sect"})

	# Cast records covering authored_rank backfill, promotion preservation, and explicit preservation.
	db.put("people", {
		"id": "p_backfill", "name": "Backfill", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "sect_rank": "",
	})
	db.put("people", {
		"id": "p_promoted", "name": "Promoted", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "sect_rank": "custom_promoted_rank",
	})
	db.put("people", {
		"id": "p_preset", "name": "Preset", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "sect_rank": mapped_rank, "authored_rank": "Grand Patriarch",
	})

	# Bereavement / widow reconciliation from live vs deceased dao_lu ties.
	db.put("people", {"id": "p_sp_alive", "name": "Living Spouse", "alive": true})
	db.put("people", {"id": "p_sp_dead_y", "name": "Late Young Spouse", "alive": false, "cast_key": "late_y_ck"})
	db.put("people", {"id": "p_sp_dead_o", "name": "Late Elder Spouse", "alive": false})
	db.put("people", {
		"id": "p_married", "name": "Married Cast", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "marital_status": "",
	})
	db.put("people", {
		"id": "p_widow_young", "name": "Young Widow", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "age": 24.0, "realm_index": 0, "visual_age_band": "mature", "marital_status": "",
	})
	db.put("people", {
		"id": "p_widow_old", "name": "Elder Widow", "alive": true, "cast_key": ckey,
		"sect_id": "s_mig", "age": 115.0, "realm_index": 0, "visual_age_band": "elderly", "marital_status": "",
	})
	db.put("people", {"id": "p_noncast_married", "name": "Noncast", "alive": true, "marital_status": ""})
	db.put("ties", {"id": "t_m1", "a": "p_married", "b": "p_sp_alive", "pin": {"dao_lu": true}})
	db.put("ties", {"id": "t_m2", "a": "p_noncast_married", "b": "p_sp_alive", "pin": {"dao_lu": true}})
	db.put("ties", {"id": "t_wy", "a": "p_widow_young", "b": "p_sp_dead_y", "pin": {"dao_lu": true}})
	db.put("ties", {"id": "t_wo", "a": "p_widow_old", "b": "p_sp_dead_o", "pin": {"dao_lu": true}})

	# First pass runs and bumps w_meta.world_schema_migration to WORLD_SCHEMA_MIGRATION.
	assert_true(_SessionPersistence.migrate_world_schema(gd, db), "first migrate_world_schema returns true")
	assert_eq(
		int(db.get_record("world", "w_meta").get("world_schema_migration", 0)),
		_SessionPersistence.WORLD_SCHEMA_MIGRATION,
		"w_meta updated to WORLD_SCHEMA_MIGRATION"
	)

	# Sect static policies/archetype backfilled.
	var srec: Dictionary = db.get_record("sects", "s_mig")
	var expected_mp: String = str(sect_src.get("marriage_policy", "")).strip_edges().to_lower()
	assert_eq(str(srec.get("marriage_policy", "")), expected_mp if expected_mp != "" else "open", "sect marriage_policy backfilled")
	assert_eq(str(srec.get("archetype", "")), str(sect_src.get("archetype", "")).strip_edges(), "sect archetype backfilled")
	if str(sect_src.get("doctrine", "")).strip_edges() != "":
		assert_eq(str(srec.get("doctrine", "")), str(sect_src.get("doctrine", "")).strip_edges(), "sect doctrine backfilled")
	if sect_src.has("capacity_mult"):
		assert_near(float(srec.get("capacity_mult", 0.0)), maxf(0.1, float(sect_src.get("capacity_mult", 1.0))), 1e-6, "sect capacity_mult backfilled")

	# Authored rank backfill & preservation.
	var p_bf: Dictionary = db.get_record("people", "p_backfill")
	assert_eq(str(p_bf.get("authored_rank", "")), raw_rank, "missing authored_rank backfilled from history")
	assert_eq(str(p_bf.get("sect_rank", "")), mapped_rank, "missing sect_rank backfilled from rank_map")
	assert_eq(str(db.get_record("people", "p_promoted").get("authored_rank", "")), "custom_promoted_rank", "promoted rank preserved over history")
	assert_eq(str(db.get_record("people", "p_preset").get("authored_rank", "")), "Grand Patriarch", "existing authored_rank preserved")

	# Live dao_lu tie & bereavement reconciliation.
	assert_eq(str(db.get_record("people", "p_married").get("marital_status", "")), "married", "live dao_lu sets married")
	assert_eq(str(db.get_record("people", "p_noncast_married").get("marital_status", "")), "married", "non-cast live dao_lu sets married")
	var p_wy: Dictionary = db.get_record("people", "p_widow_young")
	assert_eq(str(p_wy.get("marital_status", "")), "widowed_open", "young bereaved cast becomes widowed_open")
	assert_eq(str(p_wy.get("late_spouse", "")), "Late Young Spouse", "young widow late_spouse populated")
	assert_eq(str(p_wy.get("late_dao_lu", "")), "late_y_ck", "young widow late_dao_lu uses cast_key")
	var p_wo: Dictionary = db.get_record("people", "p_widow_old")
	assert_eq(str(p_wo.get("marital_status", "")), "vowed_widow", "elderly bereaved cast becomes vowed_widow")
	assert_true(bool(p_wo.get("aged_old", false)), "elderly visual_age_band syncs aged_old=true")
	assert_eq(str(p_wo.get("late_spouse", "")), "Late Elder Spouse", "elder widow late_spouse populated")
	assert_eq(str(p_wo.get("late_dao_lu", "")), "p_sp_dead_o", "elder widow late_dao_lu falls back to spouse id")

	# Second pass is strictly idempotent and returns false.
	srec["marriage_policy"] = "manual_override"
	assert_false(_SessionPersistence.migrate_world_schema(gd, db), "second migrate_world_schema returns false (idempotent)")
	assert_eq(str(srec.get("marriage_policy", "")), "manual_override", "idempotent second pass does not re-mutate")


func test_migrate_and_sanitize_natal_record_and_talismans_cleanup_malformed_legacy() -> void:
	var gd := _gd_small(false)
	var db := WorldDB.new()
	var stub := _PersistStub.new()
	stub.db = db
	stub.gd = gd
	stub.items = ItemFactory.new(gd)

	# 1. Natal migration & sanitization.
	db.put("items", {"id": "it_valid_art", "kind": "artifact", "owner_id": "p_leg", "name": "Valid Blade"})
	db.put("items", {"id": "it_wrong_owner", "kind": "artifact", "owner_id": "p_other", "name": "Other Blade"})
	db.put("items", {"id": "it_not_art", "kind": "material", "owner_id": "p_bad_kind", "name": "Ore"})
	db.put("items", {"id": "it_destroyed", "kind": "artifact", "owner_id": "p_dest", "destroyed_year": 100})

	# Legacy nurtured_id / nurture_years with valid equipped artifact.
	var rec_leg := {
		"id": "p_leg", "alive": true, "is_beast": false,
		"nurtured_id": "it_valid_art", "nurture_years": 5, "equipped": ["it_valid_art"],
	}
	assert_eq(_SessionPersistence.migrate_and_sanitize_natal_record(stub, rec_leg, 4), "", "valid legacy natal migrates cleanly")
	assert_eq(str(rec_leg.get("natal_item_id", "")), "it_valid_art", "nurtured_id migrated to natal_item_id")
	assert_eq(int(rec_leg.get("natal_seasons", -1)), 20, "nurture_years converted by spy=4")
	assert_false(rec_leg.has("nurtured_id"), "legacy nurtured_id erased")
	assert_false(rec_leg.has("nurture_years"), "legacy nurture_years erased")
	assert_eq(_SessionPersistence.migrate_and_sanitize_natal_record(stub, rec_leg, 4), "", "second natal migration pass is idempotent")

	# Negative natal_seasons / natal_base_seasons clamped cleanly when valid.
	var rec_clamp := {
		"id": "p_leg", "alive": true, "is_beast": false,
		"natal_item_id": "it_valid_art", "natal_seasons": -9, "natal_base_seasons": -4,
		"natal_paused": false, "equipped": ["it_valid_art"],
	}
	assert_eq(_SessionPersistence.migrate_and_sanitize_natal_record(stub, rec_clamp, 4), "", "clamped valid natal returns no warning")
	assert_eq(int(rec_clamp.get("natal_seasons", -1)), 0, "negative natal_seasons clamped to 0")
	assert_eq(int(rec_clamp.get("natal_base_seasons", -1)), 0, "negative natal_base_seasons clamped to 0")

	# Orphaned / invalid natal references (missing item, wrong owner, wrong kind, destroyed, unequipped) reset cleanly.
	var orphan_cases: Array = [
		{"id": "p_miss", "natal_item_id": "it_missing", "natal_seasons": 10, "equipped": ["it_missing"]},
		{"id": "p_wrong_o", "natal_item_id": "it_wrong_owner", "natal_seasons": 10, "equipped": ["it_wrong_owner"]},
		{"id": "p_bad_kind", "natal_item_id": "it_not_art", "natal_seasons": 10, "equipped": ["it_not_art"]},
		{"id": "p_dest", "natal_item_id": "it_destroyed", "natal_seasons": 10, "equipped": ["it_destroyed"]},
		{"id": "p_leg", "natal_item_id": "it_valid_art", "natal_seasons": 10, "equipped": []},
	]
	for orec in orphan_cases:
		var warn: String = _SessionPersistence.migrate_and_sanitize_natal_record(stub, orec, 4)
		assert_true(warn.contains("Sanitized orphaned natal_item_id"), "orphan natal emits sanitizer warning: %s" % warn)
		assert_eq(str(orec.get("natal_item_id", "x")), "", "orphan natal_item_id cleared")
		assert_eq(int(orec.get("natal_seasons", -1)), 0, "orphan natal_seasons reset to 0")
		assert_eq(int(orec.get("natal_base_seasons", -1)), 0, "orphan natal_base_seasons reset to 0")
		assert_eq(int(orec.get("natal_anchor_season", 0)), -1, "orphan natal_anchor_season reset to -1")

	# Beast record ignored completely.
	var beast_rec := {"id": "b1", "is_beast": true, "nurtured_id": "it_missing"}
	assert_eq(_SessionPersistence.migrate_and_sanitize_natal_record(stub, beast_rec, 4), "", "beast ignored")
	assert_true(beast_rec.has("nurtured_id"), "beast record untouched")

	# 2. Talisman migration & orphan sealing sanitizer.
	db.put("people", {
		"id": "p_pl", "alive": true, "is_beast": false, "is_player": true,
		"linh_thach": 100,
		"known_talisman_patterns": "corrupt_not_array",
		"sealing_job": "corrupt_job",
		"sealing_exhaustion_seasons": -7,
		"reserved_ink": 40,
	})
	db.put("people", {
		"id": "p_npc", "alive": true, "is_beast": false, "is_player": false,
		"linh_thach": 50,
		"sealing_exhaustion_seasons": -3,
	})
	db.put("items", {
		"id": "it_res_mat", "kind": "material", "owner_id": "p_pl", "name": "Cinnabar",
		"qty": 2, "reserved": true, "reserved_reason": Talismans.RESERVED_REASON_SEALING,
	})
	db.put("items", {
		"id": "it_leg_pb", "kind": "talisman", "owner_id": "p_pl", "name": "Legacy Phu Bao",
		"is_phu_bao": true, "tier": 1.0, "max_charges": 0.0, "charges": 99.0, "qty": 2.0,
	})

	var warnings: Array = []
	var save_data := {"reserved_ink": 15}
	_SessionPersistence.migrate_and_sanitize_talismans(stub, save_data, "p_pl", warnings)

	var pl_after: Dictionary = db.get_record("people", "p_pl")
	assert_eq(pl_after.get("known_talisman_patterns", null), [], "malformed known_talisman_patterns reset to []")
	assert_true(pl_after.get("sealing_job", "bad") == null, "malformed sealing_job normalized to null")
	assert_eq(int(pl_after.get("sealing_exhaustion_seasons", -1)), 0, "negative player sealing_exhaustion_seasons clamped to 0")
	assert_false(pl_after.has("reserved_ink"), "player reserved_ink cleared")
	assert_eq(int(pl_after.get("linh_thach", 0)), 155, "stray ink (40 + 15) refunded to player linh_thach")
	assert_eq(int(db.get_record("people", "p_npc").get("sealing_exhaustion_seasons", -1)), 0, "negative NPC sealing_exhaustion_seasons clamped to 0")
	assert_false(bool(db.get_record("items", "it_res_mat").get("reserved", false)), "orphaned sealing-reserved item unflagged")
	assert_true(warnings.size() >= 1, "orphan sealing sanitizer recorded warning")

	var pb_after: Dictionary = db.get_record("items", "it_leg_pb")
	assert_true(int(pb_after.get("tier", 0)) >= 2, "legacy Phu Bao tier clamped >= 2")
	assert_eq(int(pb_after.get("max_charges", 0)), 1, "legacy Phu Bao max_charges clamped >= 1")
	assert_eq(int(pb_after.get("charges", -1)), 1, "legacy Phu Bao charges clamped <= max_charges")
	assert_true(bool(pb_after.get("blind_auto_arm", false)), "legacy Phu Bao blind_auto_arm defaulted true")
	assert_eq(int(pb_after.get("qty", 0)), 1, "legacy Phu Bao qty coerced to 1")

	# Second pass without top-level stray ink is idempotent (no duplicate refund or warnings).
	var warnings2: Array = []
	_SessionPersistence.migrate_and_sanitize_talismans(stub, {}, "p_pl", warnings2)
	assert_eq(int(db.get_record("people", "p_pl").get("linh_thach", 0)), 155, "idempotent second pass refunds 0 extra stones")
	assert_eq(warnings2.size(), 0, "idempotent second pass emits 0 new warnings")
