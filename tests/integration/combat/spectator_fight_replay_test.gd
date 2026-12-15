extends DaoTestSuite
## Integration suite for Story 1.3 — Outcome-Consistent Spectator Fight Replays
## (pre-settlement build snapshots surviving lethal gear strip, authoritative vs reenactment,
## double playback & save/reload determinism, 8 pinned replays, zero WorldDB/RNG mutation,
## and harmless failure on evicted/unknown replay_id) (ADR-0017 Decision 4, AC-OG-09).


func _make_observer_session(seed_v: int = 84201) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(false)
	var pre_db: WorldDB = TestFixtures.cached_small_world(seed_v, false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	assert_ok(s.new_game_with_world(seed_v, {}, pre_db, "observer"), "start observer session")
	return s


static func _make_equipped_cultivator(
	gd: GameData,
	db: WorldDB,
	pid: String,
	pname: String,
	realm: int,
	stage: int,
	element: String,
	place_id: String,
	with_artifact: bool = true
) -> Dictionary:
	var c := TestFixtures.character({element: 85}, 65, realm, stage)
	c.id = pid
	c.name = pname
	c.is_player = false
	c.archetype = "kiem_tu"
	c.location_id = place_id
	c.home_id = place_id
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("spec_rep_cp:" + pid)
	var main_m: Dictionary = items.cong_phap(cp_rng, mini(realm, 4), [element], "", {"kind": "main"})
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var rec: Dictionary = c.to_dict()
	rec["alive"] = true
	rec["equipped"] = []
	db.put("people", rec)

	var artifact_id: String = ""
	if with_artifact:
		artifact_id = db.add("items", {
			"kind": "artifact",
			"name": "Huyền Thiết Kiếm " + pid,
			"base": "phi_kiem",
			"tier": maxi(1, realm),
			"grade": 3,
			"element": element,
			"unique": true,
			"named": "",
			"attack": 65.0 + float(realm) * 20.0,
			"defense": 18.0,
			"affixes": [{"stat": "artifact_attack_pct", "value": 12.0}],
			"qty": 1,
			"owner_id": pid,
		})
		var live_rec: Dictionary = db.get_record("people", pid)
		live_rec["equipped"] = [artifact_id]
		db.put("people", live_rec)
	return {"person": db.get_record("people", pid), "artifact_id": artifact_id}


static func _serialize_fight_log(res: FightResult) -> String:
	if res == null:
		return "null"
	var rows: Array = []
	for row in res.log_rows:
		rows.append(row.to_array())
	return JSON.stringify(
		{
			"winner": res.winner,
			"ending": res.ending,
			"t_ms": res.t_ms,
			"deciding_layer": res.deciding_layer,
			"rows": rows,
		},
		"",
		false,
		true
	)


func test_lethal_duel_replays_pre_settlement_builds_and_reload() -> void:
	var s: GameSession = _make_observer_session(84201)
	var gd: GameData = s.gd
	var db: WorldDB = s.db

	var place_id: String = str((db.all("places")[0] as Dictionary).get("id", "l1"))
	var fa: Dictionary = _make_equipped_cultivator(gd, db, "p_duel_a", "Thanh Kiếm Tổ", 3, 2, "kim", place_id, true)
	var fb: Dictionary = _make_equipped_cultivator(gd, db, "p_duel_b", "Hàn Sương Khách", 2, 1, "thuy", place_id, true)
	var rec_a: Dictionary = fa["person"] as Dictionary
	var rec_b: Dictionary = fb["person"] as Dictionary
	var b_art_id: String = str(fb["artifact_id"])
	assert_true(b_art_id != "", "loser has equipped artifact before duel")

	assert_ok(s.observer_set_watch("npc", "p_duel_b", true, 2), "watch loser at ★★")

	# Capture pre-settlement spectator replay descriptor BEFORE lethal npc_death() strips loser's gear!
	var desc: Dictionary = WorldTicker.capture_spectator_replay(
		gd,
		db,
		s.builds,
		rec_a,
		rec_b,
		place_id,
		s.year,
		s.season,
		"p_duel_a",
		true,
		0.78,
		0.21,
		"world_duel",
		"reenactment",
		"84201",
		"e_lethal_test"
	)
	assert_false(desc.is_empty(), "capture_spectator_replay recorded descriptor")
	var rid: String = str(desc.get("replay_id", ""))
	assert_true(rid != "", "descriptor has non-empty replay_id")
	var pre_build_b_json: String = JSON.stringify(desc.get("build_b", {}), "", false, true)
	assert_true(pre_build_b_json.contains("Huyền Thiết Kiếm p_duel_b") or not Dictionary(desc.get("build_b", {})).is_empty(), "pre-settlement build_b captured")

	# Now settle the lethal duel: kill loser via WorldTicker.npc_death() AND strip/remove all gear from WorldDB.
	s.ticker.npc_death(
		db.get_record("people", "p_duel_b"),
		s.year,
		s.season,
		"Tử trận",
		"duel",
		"p_duel_a",
		"tick_duel_kill",
		{"a": "p_duel_a", "b": "p_duel_b", "place": place_id}
	)
	var dead_b: Dictionary = db.get_record("people", "p_duel_b")
	dead_b["equipped"] = []
	db.put("people", dead_b)
	if db.has_record("items", b_art_id):
		db.remove("items", b_art_id)
	assert_false(bool(db.peek_record("people", "p_duel_b").get("alive", true)), "loser is dead in WorldDB")
	assert_true(Array(db.peek_record("people", "p_duel_b").get("equipped", [])).is_empty(), "loser gear stripped in WorldDB")
	assert_false(db.has_record("items", b_art_id), "loser artifact removed from WorldDB")

	# Snapshot WorldDB, observer_state, and session.rng before playback to assert zero mutation.
	var rng_before: int = s.rng.state
	var hash_before: String = WorldTicker.sim_projection_hash(db)
	var obs_before: String = JSON.stringify(s.observer_state(), "", false, true)

	# 1. First playback.
	var r1: Dictionary = s.replay_spectator_fight(rid)
	assert_ok(r1, "first replay_spectator_fight succeeds after loser death & gear strip")
	assert_eq(str(r1.get("replay_kind", "")), "reenactment", "replay_kind == reenactment")
	assert_eq(str(r1.get("winner_id", "")), "p_duel_a", "replay winner matches recorded winner_id")
	assert_true(bool(r1.get("matched", false)), "reenactment matched recorded winner")
	assert_false(bool(r1.get("fallback", true)), "reenactment found matching seed (not fallback)")
	assert_true(bool(r1.get("lethal", false)), "lethal flag preserved")
	assert_true(r1.get("result", null) is FightResult, "returns FightResult")
	assert_true(int(r1.get("log_count", 0)) > 0, "combat log populated for playback")
	assert_eq(
		JSON.stringify(Dictionary(r1.get("descriptor", {})).get("build_b", {}), "", false, true),
		pre_build_b_json,
		"replayed descriptor preserves exact pre-settlement build_b snapshot"
	)

	# Assert ZERO mutation to WorldDB, observer_state, or session.rng.
	assert_eq(s.rng.state, rng_before, "replay_spectator_fight causes zero session.rng mutation")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before, "replay_spectator_fight causes zero WorldDB mutation")
	assert_eq(JSON.stringify(s.observer_state(), "", false, true), obs_before, "replay_spectator_fight causes zero observer_state mutation")

	# 2. Double playback is bit-identical.
	var r2: Dictionary = s.replay_spectator_fight(rid)
	assert_ok(r2, "second replay_spectator_fight succeeds")
	assert_eq(int(r2.get("seed_used", -1)), int(r1.get("seed_used", -2)), "double playback uses identical seed")
	assert_eq(str(r2.get("winner_id", "")), str(r1.get("winner_id", "")), "double playback matches winner")
	assert_eq(int(r2.get("log_count", -1)), int(r1.get("log_count", -2)), "double playback matches log_count")
	assert_eq(
		_serialize_fight_log(r2.get("result", null) as FightResult),
		_serialize_fight_log(r1.get("result", null) as FightResult),
		"double playback fight log is bit-identical"
	)
	assert_eq(s.rng.state, rng_before, "double playback causes zero session.rng mutation")

	# 3. Save/reload round-trip playback is bit-identical.
	var saved: Dictionary = s.to_dict(true)
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s_reloaded := GameSession.new(gd, llm2, TestFixtures.tree())
	track_session(s_reloaded)
	s_reloaded.ratings_background = false
	assert_ok(s_reloaded.load_dict(saved), "reload session with spectator replay")

	var rng_rel_before: int = s_reloaded.rng.state
	var r3: Dictionary = s_reloaded.replay_spectator_fight(rid)
	assert_ok(r3, "post-reload replay_spectator_fight succeeds")
	assert_eq(int(r3.get("seed_used", -1)), int(r1.get("seed_used", -2)), "post-reload uses identical seed")
	assert_eq(str(r3.get("winner_id", "")), str(r1.get("winner_id", "")), "post-reload matches winner")
	assert_eq(
		_serialize_fight_log(r3.get("result", null) as FightResult),
		_serialize_fight_log(r1.get("result", null) as FightResult),
		"post-reload fight log is bit-identical to pre-save playback"
	)
	assert_eq(s_reloaded.rng.state, rng_rel_before, "post-reload replay causes zero rng mutation")


func test_authoritative_vs_reenactment_and_fallback_distinction() -> void:
	var s: GameSession = _make_observer_session(84209)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var place_id: String = str((db.all("places")[0] as Dictionary).get("id", "l1"))

	var fa: Dictionary = _make_equipped_cultivator(gd, db, "p_auth_a", "Vân Tiêu", 2, 1, "kim", place_id, true)
	var fb: Dictionary = _make_equipped_cultivator(gd, db, "p_auth_b", "Lôi Chấn", 2, 1, "hoa", place_id, true)
	var rec_a: Dictionary = fa["person"] as Dictionary
	var rec_b: Dictionary = fb["person"] as Dictionary

	var build_a: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, rec_a)
	var build_b: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, rec_b)

	# Resolve an authoritative CombatService fight with a known seed.
	var auth_seed: int = 987654321
	var prof_a: FighterProfile = FighterCompiler.from_build_file(build_a, gd, [], [])
	var prof_b: FighterProfile = FighterCompiler.from_build_file(build_b, gd, [], [])
	var svc := CombatService.new(CombatConstants.from_game_data(gd))
	var req := FightRequest.new()
	req.a = prof_a
	req.b = prof_b
	req.fight_seed = auth_seed
	req.log_enabled = true
	var orig_res: FightResult = svc.resolve(req)
	assert_true(orig_res != null, "authoritative CombatService resolve succeeded")
	var exact_winner: String = "p_auth_a" if orig_res.winner == FightResult.Winner.A else "p_auth_b"

	s.record_spectator_replay({
		"replay_id": "rep_auth_exact",
		"replay_kind": "authoritative",
		"situation": "forced_lethal",
		"a_id": "p_auth_a",
		"b_id": "p_auth_b",
		"place_id": place_id,
		"year": s.year,
		"season": s.season,
		"winner_id": exact_winner,
		"lethal": true,
		"fight_seed": auth_seed,
		"build_a": build_a,
		"build_b": build_b,
	})
	s.record_spectator_replay({
		"replay_id": "rep_reenact_match",
		"replay_kind": "reenactment",
		"situation": "world_duel",
		"a_id": "p_auth_a",
		"b_id": "p_auth_b",
		"place_id": place_id,
		"year": s.year,
		"season": s.season,
		"winner_id": exact_winner,
		"lethal": false,
		"fight_seed": 0,
		"build_a": build_a,
		"build_b": build_b,
	})

	var rng_before: int = s.rng.state
	var hash_before: String = WorldTicker.sim_projection_hash(db)

	# Authoritative playback uses exact fight_seed and reproduces exact log.
	var r_auth: Dictionary = s.replay_spectator_fight("rep_auth_exact")
	assert_ok(r_auth, "authoritative replay ok")
	assert_eq(str(r_auth.get("replay_kind", "")), "authoritative", "distinguished as authoritative")
	assert_eq(int(r_auth.get("seed_used", -1)), auth_seed, "authoritative uses stored fight_seed directly")
	assert_eq(str(r_auth.get("winner_id", "")), exact_winner)
	assert_true(bool(r_auth.get("matched", false)))
	assert_false(bool(r_auth.get("fallback", true)))
	assert_eq(
		_serialize_fight_log(r_auth.get("result", null) as FightResult),
		_serialize_fight_log(orig_res),
		"authoritative replay matches original CombatService.resolve() log bit-for-bit"
	)

	# Reenactment playback derives seed via stable_hash("observer_reenact:<id>:<k>") and labels reenactment.
	var r_re: Dictionary = s.replay_spectator_fight("rep_reenact_match")
	assert_ok(r_re, "reenactment replay ok")
	assert_eq(str(r_re.get("replay_kind", "")), "reenactment", "distinguished as reenactment")
	assert_eq(str(r_re.get("winner_id", "")), exact_winner)
	assert_true(bool(r_re.get("matched", false)))
	var used_k: int = int(r_re.get("search_k", -1))
	assert_true(used_k >= 0 and used_k < 32, "reenactment search_k in 0..31")
	assert_eq(
		int(r_re.get("seed_used", -1)),
		int(RngUtils.stable_hash("observer_reenact:rep_reenact_match:%d" % used_k)),
		"reenactment seed matches RngUtils.stable_hash formula"
	)

	assert_eq(s.rng.state, rng_before, "authoritative/reenactment cause zero session.rng mutation")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before, "authoritative/reenactment cause zero WorldDB mutation")

	# Impossible upset reenactment (Realm 0 vs Realm 4) cleanly falls back after k=0..31 without mutating state.
	var f_weak: Dictionary = _make_equipped_cultivator(gd, db, "p_weak0", "Tân Thủ", 0, 0, "moc", place_id, false)
	var f_god: Dictionary = _make_equipped_cultivator(gd, db, "p_apex4", "Hóa Thần Lão Tổ", 4, 2, "kim", place_id, true)
	var b_weak: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, f_weak["person"] as Dictionary)
	var b_god: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, f_god["person"] as Dictionary)
	s.record_spectator_replay({
		"replay_id": "rep_impossible_upset",
		"replay_kind": "reenactment",
		"situation": "world_duel",
		"a_id": "p_weak0",
		"b_id": "p_apex4",
		"place_id": place_id,
		"year": s.year,
		"season": s.season,
		"winner_id": "p_weak0",
		"lethal": false,
		"chance": 0.02,
		"roll": 0.01,
		"build_a": b_weak,
		"build_b": b_god,
	})
	var rng_before_fb: int = s.rng.state
	var hash_before_fb: String = WorldTicker.sim_projection_hash(db)
	var r_fb: Dictionary = s.replay_spectator_fight("rep_impossible_upset")
	assert_ok(r_fb, "fallback summary card returns ok=true")
	assert_eq(str(r_fb.get("replay_kind", "")), "reenactment")
	assert_true(bool(r_fb.get("fallback", false)), "impossible 32-seed mismatch enters summary-card fallback")
	assert_false(bool(r_fb.get("matched", true)), "fallback matched == false")
	assert_eq(str(r_fb.get("winner_id", "")), "p_weak0", "fallback preserves recorded winner_id")

	assert_eq(s.rng.state, rng_before_fb, "fallback replay causes zero session.rng mutation")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before_fb, "fallback replay causes zero WorldDB mutation")


func test_pinned_replays_cap_8_eviction_and_harmless_failures() -> void:
	var s: GameSession = _make_observer_session(84217)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var place_id: String = str((db.all("places")[0] as Dictionary).get("id", "l1"))

	var fa: Dictionary = _make_equipped_cultivator(gd, db, "p_pin_a", "Giáp", 2, 1, "kim", place_id, true)
	var fb: Dictionary = _make_equipped_cultivator(gd, db, "p_pin_b", "Ất", 1, 0, "moc", place_id, false)
	var build_a: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, fa["person"] as Dictionary)
	var build_b: Dictionary = WorldTicker._compile_replay_build(gd, db, s.builds, fb["person"] as Dictionary)

	# Record 10 initial replays and pin the first 8 (rep_0 .. rep_7).
	for i in range(10):
		s.record_spectator_replay({
			"replay_id": "rep_%d" % i,
			"replay_kind": "reenactment",
			"situation": "world_duel",
			"a_id": "p_pin_a",
			"b_id": "p_pin_b",
			"place_id": place_id,
			"year": s.year,
			"season": s.season,
			"winner_id": "p_pin_a",
			"lethal": false,
			"build_a": build_a,
			"build_b": build_b,
		})
	for i in range(8):
		var pin_res: Dictionary = s.observer_pin_replay("rep_%d" % i, true)
		assert_ok(pin_res, "pin replay rep_%d succeeds" % i)
		assert_eq(int(pin_res.get("pinned_count", -1)), i + 1)

	# 9th pin must be refused at cap 8.
	var over_pin: Dictionary = s.observer_pin_replay("rep_8", true)
	assert_err(over_pin, "9th pinned replay rejected at cap 8")
	assert_eq(Array(s.observer_state().get("pinned_replays", [])).size(), 8, "pinned_replays stays at 8")

	# Push 35 more replays (rep_10 .. rep_44) so rep_0 .. rep_12 are all evicted from the 32-entry ring!
	for i in range(10, 45):
		s.record_spectator_replay({
			"replay_id": "rep_%d" % i,
			"replay_kind": "reenactment",
			"situation": "world_duel",
			"a_id": "p_pin_a",
			"b_id": "p_pin_b",
			"place_id": place_id,
			"year": s.year,
			"season": s.season,
			"winner_id": "p_pin_a",
			"lethal": false,
			"build_a": build_a,
			"build_b": build_b,
		})

	var obs: Dictionary = s.observer_state()
	assert_eq(Array(obs.get("replay_descriptors", [])).size(), 32, "replay ring buffer capped strictly at 32")
	assert_eq(Array(obs.get("pinned_replays", [])).size(), 8, "all 8 pinned replays survive ring eviction")

	var rng_before: int = s.rng.state
	var hash_before: String = WorldTicker.sim_projection_hash(db)

	# Pinned rep_0 still replays cleanly even after eviction from replay_descriptors!
	var r_pinned: Dictionary = s.replay_spectator_fight("rep_0")
	assert_ok(r_pinned, "pinned replay rep_0 survives 32-ring eviction and replays cleanly")
	assert_eq(str(r_pinned.get("winner_id", "")), "p_pin_a")

	# Unpinned evicted rep_8 fails harmlessly (ok == false).
	var r_evicted: Dictionary = s.replay_spectator_fight("rep_8")
	assert_err(r_evicted, "evicted unpinned replay rep_8 fails harmlessly")
	assert_eq(str(r_evicted.get("error", "")), "replay_not_found")

	# Unknown and empty replay_ids fail harmlessly (ok == false).
	var r_unknown: Dictionary = s.replay_spectator_fight("rep_does_not_exist")
	assert_err(r_unknown, "unknown replay_id fails harmlessly")
	assert_eq(str(r_unknown.get("error", "")), "replay_not_found")

	var r_empty: Dictionary = s.replay_spectator_fight("")
	assert_err(r_empty, "empty replay_id fails harmlessly")
	assert_eq(str(r_empty.get("error", "")), "replay_not_found")

	assert_eq(s.rng.state, rng_before, "evicted/unknown replay failures cause zero rng mutation")
	assert_eq(WorldTicker.sim_projection_hash(db), hash_before, "evicted/unknown replay failures cause zero WorldDB mutation")

	# Unpin rep_0 -> pinned_count drops to 7, rep_0 is now unavailable, and rep_44 can be pinned.
	var unpin_res: Dictionary = s.observer_pin_replay("rep_0", false)
	assert_ok(unpin_res, "unpin rep_0 succeeds")
	assert_eq(int(unpin_res.get("pinned_count", -1)), 7)
	assert_err(s.replay_spectator_fight("rep_0"), "unpinned evicted rep_0 now fails harmlessly")
	assert_ok(s.observer_pin_replay("rep_44", true), "freed pin slot accepts rep_44")
	assert_eq(Array(s.observer_state().get("pinned_replays", [])).size(), 8)
