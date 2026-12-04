extends DaoTestSuite
## Deterministic fuzz-derived invariant & save/load regression test for GameSession.
##
## Covers 3 seeds x 30 turns across all 3 origins (tan_tu, gia_toc, tong_mon) and
## both playthrough modes (one_life, continue), mixing randomized valid actions and
## boundary/edge-case calls, plus Continue-mode succession and Save -> Load roundtrips.
##
## Regression coverage for issues surfaced by tools/qa/fuzz_session.gd
## (production/qa/reports/fuzz-session-2026-12-04.md):
## 1) BUG-0004 (FIXED): ProvinceBuildings._proj_sig[db_id] post-load divergence is resolved;
##    this test now asserts both immediate Save -> Load parity and exact post-load state
##    continuity across follow-up turns against the un-reloaded live session.
## 2) BUG-0005 (FIXED): GameSession.search() -> _road_encounter() Array-vs-Vector2i tile
##    coercion is resolved.

const TEST_SAVE_DIR := "user://test_fuzz_invariant_saves"
const MONEY_GAP_TOL := 1e-3

var _store: SaveStore


func before_test() -> void:
	_store = SaveStore.new(TEST_SAVE_DIR)


func after_test() -> void:
	if _store != null:
		for slot in _store.list_slots():
			_store.delete(slot)
		var abs_dir: String = ProjectSettings.globalize_path(TEST_SAVE_DIR)
		if DirAccess.dir_exists_absolute(abs_dir):
			DirAccess.remove_absolute(abs_dir)
		_store = null


func _make_session(seed_v: int, origin: String, mode: String, defer_perk: bool) -> GameSession:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var res: Dictionary = s.new_game(seed_v, {
		"mode": "roll",
		"name": "Regress_%d" % seed_v,
		"gender": "male" if (seed_v % 2 == 0) else "female",
		"origin": origin,
		"playthrough_mode": mode,
		"playthrough_id": "reg_%d" % seed_v,
		"defer_perk_pick": defer_perk,
	})
	assert_true(bool(res.get("ok", false)), "new_game ok for seed %d" % seed_v)
	return s


func _assert_session_invariants(s: GameSession, ctx: String) -> void:
	var gd: GameData = game_data()
	assert_true(s != null and s.player != null and s.db != null, "%s: core objects non-null" % ctx)
	var p: Character = s.player

	assert_false(is_nan(p.age) or is_inf(p.age), "%s: age finite" % ctx)
	assert_false(is_nan(p.tu_vi) or is_inf(p.tu_vi), "%s: tu_vi finite" % ctx)
	assert_false(is_nan(p.lifespan_bonus) or is_inf(p.lifespan_bonus), "%s: lifespan_bonus finite" % ctx)
	assert_false(is_nan(p.vitality) or is_inf(p.vitality), "%s: vitality finite" % ctx)
	assert_false(is_nan(p.dan_doc) or is_inf(p.dan_doc), "%s: dan_doc finite" % ctx)
	assert_false(is_nan(p.tam_ma) or is_inf(p.tam_ma), "%s: tam_ma finite" % ctx)
	assert_false(is_nan(s.season_time_used) or is_inf(s.season_time_used), "%s: season_time_used finite" % ctx)

	assert_true(p.linh_thach >= 0, "%s: linh_thach >= 0" % ctx)
	assert_true(p.age >= 0.0, "%s: age >= 0" % ctx)
	assert_true(p.tu_vi >= -1e-6, "%s: tu_vi >= 0" % ctx)
	assert_true(p.vitality >= -1e-6 and p.vitality <= 1.0 + 1e-6, "%s: vitality in [0,1]" % ctx)
	assert_true(p.dan_doc >= -1e-6 and p.dan_doc <= 100.0 + 1e-6, "%s: dan_doc in [0,100]" % ctx)
	assert_true(p.tam_ma >= -1e-6 and p.tam_ma <= 100.0 + 1e-6, "%s: tam_ma in [0,100]" % ctx)
	assert_true(p.realm_index >= 0 and p.realm_index < gd.realms().size(), "%s: realm_index in bounds" % ctx)
	assert_true(p.stage >= 0 and p.stage <= 3, "%s: stage in [0,3]" % ctx)
	assert_true(p.level >= 1 and p.level <= p.level_peak, "%s: level <= level_peak" % ctx)
	assert_true(p.tree_points >= 0, "%s: tree_points >= 0" % ctx)
	assert_true(s.karma >= 0, "%s: karma >= 0" % ctx)

	var spy: int = maxi(1, int(gd.cultivation_rules().seasons_per_year))
	assert_true(s.season >= 0 and s.season < spy, "%s: season in bounds" % ctx)

	if s.playthrough_status == KarmicRules.STATUS_ACTIVE:
		assert_false(s.life_over, "%s: ACTIVE implies !life_over" % ctx)
		assert_true(p.alive, "%s: ACTIVE implies player.alive" % ctx)
	elif s.playthrough_status == KarmicRules.STATUS_SUCCESSION:
		assert_true(s.life_over and not p.alive and s.playthrough_mode == KarmicRules.MODE_CONTINUE, "%s: SUCCESSION tuple valid" % ctx)
	elif s.playthrough_status == KarmicRules.STATUS_ENDED:
		assert_true(s.life_over and not p.alive, "%s: ENDED tuple valid" % ctx)

	assert_true(s.db.has_record("people", p.id), "%s: player in db" % ctx)
	assert_true(p.location_id != "" and s.db.has_record("places", p.location_id), "%s: valid location_id" % ctx)
	if p.home_id != "":
		assert_true(s.db.has_record("places", p.home_id), "%s: valid home_id" % ctx)
	if p.sect_id != "":
		assert_true(s.db.has_record("sects", p.sect_id), "%s: valid sect_id" % ctx)

	for eq_id in p.equipped:
		var it: Dictionary = s.db.get_record("items", str(eq_id))
		assert_false(it.is_empty(), "%s: equipped item exists" % ctx)
		assert_eq(str(it.get("owner_id", "")), p.id, "%s: equipped owned by player" % ctx)

	if s.db.count(WorldEconomy.TABLE) > 0 and s.db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		var chk: Dictionary = MoneyLedger.new(s.db, s.player).season_check()
		var gap: float = absf(float(chk.get("gap", 0.0)))
		assert_false(is_nan(gap) or is_inf(gap), "%s: money gap finite" % ctx)
		assert_true(gap <= MONEY_GAP_TOL, "%s: MoneyLedger conservation gap=%.6f" % [ctx, gap])


func _assert_session_state_parity(s: GameSession, s2: GameSession, tag: String) -> void:
	assert_eq(s2.seed_value, s.seed_value, "%s: seed_value parity" % tag)
	assert_eq(s2.rng.seed, s.rng.seed, "%s: rng.seed parity" % tag)
	assert_eq(s2.rng.state, s.rng.state, "%s: rng.state parity" % tag)
	assert_eq(s2.year, s.year, "%s: year parity" % tag)
	assert_eq(s2.season, s.season, "%s: season parity" % tag)
	assert_eq(s2.life_over, s.life_over, "%s: life_over parity" % tag)
	assert_eq(s2.playthrough_status, s.playthrough_status, "%s: status parity" % tag)
	assert_eq(s2.karma, s.karma, "%s: karma parity" % tag)
	assert_eq(s2.player.id, s.player.id, "%s: player.id parity" % tag)
	assert_eq(s2.player.realm_index, s.player.realm_index, "%s: realm_index parity" % tag)
	assert_eq(s2.player.stage, s.player.stage, "%s: stage parity" % tag)
	assert_eq(s2.player.linh_thach, s.player.linh_thach, "%s: linh_thach parity" % tag)
	assert_near(s2.player.age, s.player.age, 1e-5, "%s: age parity" % tag)
	assert_near(s2.player.tu_vi, s.player.tu_vi, 1e-3, "%s: tu_vi parity" % tag)
	assert_eq(s2.player.location_id, s.player.location_id, "%s: location_id parity" % tag)
	assert_eq(s2.player.sect_id, s.player.sect_id, "%s: sect_id parity" % tag)
	assert_eq(s2.player.tree_points, s.player.tree_points, "%s: tree_points parity" % tag)
	assert_eq(s2.player.tree_nodes, s.player.tree_nodes, "%s: tree_nodes parity" % tag)
	assert_eq(s2.has_pending_event(), s.has_pending_event(), "%s: pending_event parity" % tag)
	assert_eq(s2.has_pending_mercy(), s.has_pending_mercy(), "%s: pending_mercy parity" % tag)

	for tbl in WorldDB.TABLES.keys():
		assert_eq(s2.db.count(tbl), s.db.count(tbl), "%s: db table %s count parity" % [tag, tbl])

	var ma: float = MoneyLedger.new(s.db, s.player).money_in_world()
	var mb: float = MoneyLedger.new(s2.db, s2.player).money_in_world()
	assert_near(mb, ma, 1e-2, "%s: money_in_world parity" % tag)


func _assert_roundtrip_parity(s: GameSession, use_disk: bool, tag: String) -> GameSession:
	var gd: GameData = game_data()
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false

	var lr: Dictionary
	if use_disk:
		var slot: String = "reg_%s" % tag
		var err: int = s.save_to_store(_store, slot)
		assert_eq(err, OK, "%s: save_to_store OK" % tag)
		lr = s2.load_from_store(_store, slot)
		_store.delete(slot)
	else:
		lr = s2.load_dict(s.to_dict(true), false)

	assert_true(bool(lr.get("ok", false)), "%s: load ok" % tag)
	_assert_session_state_parity(s, s2, tag)
	return s2


func _step_session(s: GameSession, frng: RandomNumberGenerator, turn: int) -> void:
	if s.life_over:
		return
	if not s.pending_perk_offer.is_empty():
		assert_false(bool(s.commit_perk("nonexistent_perk").get("ok", false)), "invalid perk rejected")
		var pid: String = str(s.pending_perk_offer[0])
		assert_true(bool(s.commit_perk(pid).get("ok", false)), "valid perk committed")
		return
	if s.has_pending_way_glimpse():
		var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
		var pick: String = str(offer[0]) if not offer.is_empty() else ""
		s.way_pick_glimpse(pick)
		return
	if s.has_pending_event():
		assert_false(bool(s.choose(-1).get("ok", false)), "oob negative choice rejected")
		assert_false(bool(s.choose(999).get("ok", false)), "oob high choice rejected")
		assert_false(bool(s.cultivate(1).get("ok", false)), "cultivate blocked during pending event")
		var choices: Array = Array(s.pending_event.get("choices", []))
		var pick_idx: int = 0
		for ci in choices.size():
			if bool(s.resolver.can_choose(s.player, s.pending_event, ci).get("ok", false)):
				pick_idx = ci
				break
		assert_true(bool(s.choose(pick_idx).get("ok", false)), "valid event choice resolves")
		return
	if s.has_pending_mercy():
		assert_false(bool(s.cultivate(1).get("ok", false)), "cultivate blocked during pending mercy")
		s.choose_mercy(frng.randf() < 0.5)
		return
	if not s.pending_tribulation_reward.is_empty():
		s.claim_tribulation_reward(0)
		return

	if CultivationRules.at_bottleneck(s.player, game_data()) and frng.randf() < 0.5:
		s.breakthrough(false, null, false)
		return

	match turn % 8:
		0:
			assert_false(bool(s.cultivate(-2).get("ok", true)) and s.season_index() < 0, "cultivate clamps safely")
			s.cultivate(1)
		1:
			s.explore()
		2:
			assert_false(bool(s.travel("nonexistent_place_xyz", "ground").get("ok", false)), "bad travel rejected")
			var kp: Array = GameQuery.known_places(s)
			for p in kp:
				if p is Dictionary and str((p as Dictionary).get("id", "")) != s.player.location_id:
					s.travel(str((p as Dictionary).get("id", "")), "ground")
					break
		3:
			s.sect_status()
			if s.player.sect_id == "":
				s.join_sect("")
			else:
				s.mission()
		4:
			var mv: Dictionary = GameQuery.market_view(s)
			var buy_rows: Array = mv.get("buy", []) if mv.get("buy", []) is Array else []
			if not buy_rows.is_empty() and buy_rows[0] is Dictionary:
				s.buy(str((buy_rows[0] as Dictionary).get("id", "")))
			assert_false(bool(s.sell("nonexistent_item").get("ok", false)), "bad sell rejected")
		5:
			s.closed_door(1)
		6:
			if s.player.tree_points > 0:
				var open_set: Dictionary = {}
				for nid in s.player.tree_nodes:
					open_set[int(nid)] = true
				for nid in s.player.tree_nodes:
					var allocated: bool = false
					for nb in TestFixtures.tree().neighbors(int(nid)):
						if not open_set.has(int(nb)) and bool(TestFixtures.tree().can_allocate(s.player, int(nb), game_data()).get("ok", false)):
							s.tree_allocate(int(nb), false)
							allocated = true
							break
					if allocated:
						break
			else:
				s.formation_build("tu_linh")
		_:
			s.cultivate(2)


func test_three_seeds_thirty_turns_invariants_and_roundtrips() -> void:
	var configs := [
		{"seed": 2001, "origin": "tan_tu", "mode": "one_life", "defer": false},
		{"seed": 2038, "origin": "gia_toc", "mode": "continue", "defer": true},
		{"seed": 2075, "origin": "tong_mon", "mode": "one_life", "defer": false},
	]
	for cfg in configs:
		var seed_v: int = int(cfg.seed)
		var origin: String = str(cfg.origin)
		var mode: String = str(cfg.mode)
		var s: GameSession = _make_session(seed_v, origin, mode, bool(cfg.defer))
		var frng: RandomNumberGenerator = rng(seed_v * 17)
		_assert_session_invariants(s, "seed=%d T0" % seed_v)

		for t in range(1, 31):
			_step_session(s, frng, t)
			_assert_session_invariants(s, "seed=%d T%d" % [seed_v, t])
			if t == 15 and not s.life_over:
				var s_mem: GameSession = _assert_roundtrip_parity(s, false, "s%d_t15_mem" % seed_v)
				_assert_session_invariants(s_mem, "seed=%d T15 mem_loaded" % seed_v)
				s_mem.shutdown()
			elif t == 30 and not s.life_over:
				var s_disk: GameSession = _assert_roundtrip_parity(s, true, "s%d_t30_disk" % seed_v)
				_assert_session_invariants(s_disk, "seed=%d T30 disk_loaded" % seed_v)
				# Verify loaded session executes follow-up turns with exact state continuity vs live session.
				var frng_live := RandomNumberGenerator.new()
				frng_live.seed = frng.seed
				frng_live.state = frng.state
				var frng_disk := RandomNumberGenerator.new()
				frng_disk.seed = frng.seed
				frng_disk.state = frng.state
				for ft in [31, 32]:
					_step_session(s, frng_live, ft)
					_step_session(s_disk, frng_disk, ft)
					_assert_session_invariants(s, "seed=%d T%d live" % [seed_v, ft])
					_assert_session_invariants(s_disk, "seed=%d T%d post_load" % [seed_v, ft])
					_assert_session_state_parity(s, s_disk, "s%d_t%d_post_load" % [seed_v, ft])
					if s.life_over:
						break
				s_disk.shutdown()
			if s.life_over:
				break
		s.shutdown()


func test_continue_succession_roundtrip_and_invariants() -> void:
	var s: GameSession = _make_session(9101, "tan_tu", "continue", false)
	var frng: RandomNumberGenerator = rng(9101)
	for t in range(1, 6):
		_step_session(s, frng, t)
	# Clear any pending modal before aging out
	for _i in 4:
		if not s.pending_perk_offer.is_empty():
			s.commit_perk(str(s.pending_perk_offer[0]))
		elif s.has_pending_event():
			s.choose(0)
		elif s.has_pending_mercy():
			s.choose_mercy(false)
		else:
			break
	if not s.life_over:
		var life_cap: float = CultivationRules.lifespan(s.player, game_data(), s.sheet()).total
		s.player.age = maxf(s.player.age, life_cap - 1.25)
		s.sync_player()
		for _step in 8:
			if s.life_over:
				break
			s.closed_door(1)

	assert_true(s.life_over, "continue test character died at lifespan")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "entered STATUS_SUCCESSION")
	_assert_session_invariants(s, "succ_pending")

	var s_succ: GameSession = _assert_roundtrip_parity(s, true, "succ_9101")
	_assert_session_invariants(s_succ, "succ_loaded")
	s_succ.shutdown()

	var reb: Dictionary = s.succeed_rebirth({"origin": "gia_toc", "defer_perk_pick": true})
	assert_true(bool(reb.get("ok", false)), "succeed_rebirth succeeded")
	_assert_session_invariants(s, "post_rebirth")
	_step_session(s, frng, 1)
	_assert_session_invariants(s, "post_rebirth_step1")
	s.shutdown()
