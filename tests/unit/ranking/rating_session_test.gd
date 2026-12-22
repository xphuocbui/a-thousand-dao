extends DaoTestSuite
## Power Rankings in a running game (design/gdd/power-rankings.md rules 1, 7, 11, 13, 14, 16; ADR-0003 step 3): a
## small generated world (80 cultivators) with the flag on in this test's own copy of the data, and a small season
## budget so a season stays quick. The shipped combat_rankings.json stays off (rating_service_test).

const BUDGET := 240
const WORLDGEN_BUDGET := 120


static var _full_on: GameData


## A small GameData with ratings on (shared across rating_session_test except the full-cast count check).
static func _gd_on() -> GameData:
	return TestFixtures.small_game_data(true, BUDGET, WORLDGEN_BUDGET)


static func _gd_full_cast_on() -> GameData:
	if _full_on == null:
		_full_on = TestFixtures.mutable_game_data(
			{
				"combat_rankings": {
					"enabled": true,
					"season_fight_budget": BUDGET,
					"worldgen_fight_budget": WORLDGEN_BUDGET,
				},
			},
			TestFixtures.game_data()
		)
	return _full_on


func _session_fresh(seed: int, background: bool = false, gd_override: GameData = null) -> GameSession:
	var gd: GameData = gd_override if gd_override != null else _gd_on()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := track_session(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = background
	s.new_game(seed, {"mode": "roll", "name": "Thí Sinh", "gender": "male", "origin": "tan_tu"})
	return s


func _session(seed: int, background: bool = false) -> GameSession:
	var s := track_session(TestFixtures.cached_session(seed, {"mode": "roll", "name": "Thí Sinh", "gender": "male", "origin": "tan_tu"}, _gd_on()))
	s.ratings_background = background
	return s


static func _ratings(s: GameSession) -> Dictionary:
	var out := {}
	for rec in s.db.all(RatingService.TABLE):
		if str(rec.id) != RatingService.SEASON_RECORD:
			out[rec.id] = [float(rec.base), float(rec.offset), int(rec.n), str(rec.state)]
	return out


func test_world_generation_rates_the_player_and_the_load_set_ac_pr_26() -> void:
	var s := _session_fresh(31, false, _gd_full_cast_on())
	var prec: Dictionary = s.db.get_record(RatingService.TABLE, s.player.id)
	assert_eq(str(prec.state), RatingService.RATED, "the player is Rated from a full panel")
	var cast_rated := 0
	var gen_total := 0
	var gen_stale := 0
	var gen_high: Array = []
	for p in s.db.all("people"):
		if not p.alive or p.get("is_player", false):
			continue
		var rec: Dictionary = s.db.get_record(RatingService.TABLE, p.id)
		var st: String = str(rec.state)
		if p.has("cast_key"):
			assert_eq(st, RatingService.RATED, "%s (authored cast) starts Rated from cast_ratings.json" % p.id)
			assert_eq(int(rec.n), 0, "%s starts with 0 pair fights" % p.id)
			cast_rated += 1
		else:
			gen_total += 1
			assert_true(st == RatingService.STALE or st == RatingService.PROVISIONAL, "%s (generated) starts Stale or Provisional" % p.id)
			if st == RatingService.STALE:
				gen_stale += 1
			if int(p.realm_index) >= 2:
				gen_high.append(p)
	assert_eq(cast_rated, 1895, "all 1,851 living authored cast + 44 beasts loaded as Rated")
	assert_true(gen_total > 0, "generated non-cast NPCs exist (%d)" % gen_total)
	if not gen_high.is_empty():
		gen_high.sort_custom(func(x, y): return int(x.realm_index) > int(y.realm_index) or (int(x.realm_index) == int(y.realm_index) and RatingService.id_less(x.id, y.id)))
		assert_eq(str(s.db.get_record(RatingService.TABLE, gen_high[0].id).state), RatingService.STALE, "the strongest generated high-realm NPC got a coarse panel")
		assert_true(gen_stale > 0, "coarse panels ran for generated NPCs (%d)" % gen_stale)
	s.shutdown()


func test_world_generation_falls_back_to_rule_16_without_cast_ratings_ac_pr_58() -> void:
	var base := _gd_on()
	var files_copy: Dictionary = base.registry.files().duplicate()
	files_copy.erase(RatingService.CAST_RATINGS_FILE)
	var gd_no_cache := GameData.new()
	gd_no_cache.setup(DataRegistry.from_files(files_copy))
	var llm := LlmService.new(gd_no_cache)
	llm.enabled = false
	var s := GameSession.new(gd_no_cache, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(31, {"mode": "roll", "name": "Thí Sinh", "gender": "male", "origin": "tan_tu"})
	var prec: Dictionary = s.db.get_record(RatingService.TABLE, s.player.id)
	assert_eq(str(prec.state), RatingService.RATED, "the player is Rated from a full panel")
	var high: Array = s.db.find("people", func(p): return p.alive and not p.get("is_player", false) and int(p.realm_index) >= 2)
	var stale := 0
	for p in s.db.all("people"):
		if not p.alive or p.get("is_player", false):
			continue
		var st: String = str(s.db.get_record(RatingService.TABLE, p.id).state)
		assert_true(st == RatingService.STALE or st == RatingService.PROVISIONAL, "%s falls back to Stale or Provisional" % p.id)
		if st == RatingService.STALE:
			stale += 1
	assert_true(stale > 0, "coarse panels ran under fallback (%d)" % stale)
	high.sort_custom(func(x, y): return int(x.realm_index) > int(y.realm_index) or (int(x.realm_index) == int(y.realm_index) and RatingService.id_less(x.id, y.id)))
	assert_eq(str(s.db.get_record(RatingService.TABLE, high[0].id).state), RatingService.STALE, "strongest NPC got a coarse panel under fallback")
	s.shutdown()


func test_the_batch_follows_rule_14s_order_and_never_pairs_the_player_or_beasts_ac_pr_24_13_01() -> void:
	var s := _session(31)
	s.player.stage = mini(s.player.stage + 1, 3)   # a build change: the player is Stale
	s.sync_player()
	var top: int = s.db.find("people", func(p): return p.alive and not p.get("is_player", false) and not p.get("is_beast", false) and int(p.realm_index) >= 3).size()
	var b: SeasonBatch = s.ratings.plan_season(s.seed_value, s.season_index(), s.year, s.season, s.player, s.sheet(), maxi(BUDGET, top * (top - 1) / 2 + 120))
	assert_eq(b.panels[0].id, s.player.id, "the player's panel first")
	var last_realm := 99
	for i in range(1, b.panels.size()):
		assert_true(b.panels[i].realm <= last_realm, "then higher realms first")
		last_realm = b.panels[i].realm
	var kinds: Array = b.pairs.map(func(f): return f.kind)
	var rank := {"rr": 0, "match": 1, "kd": 2}
	for i in range(1, kinds.size()):
		assert_true(rank[kinds[i]] >= rank[kinds[i - 1]], "round robin, then matchmaking, then the Kết Đan slice")
	var beasts := {}
	for p in s.db.all("people"):
		if p.get("is_beast", false):
			beasts[p.id] = true
	for f in b.pairs:
		assert_true(f.a != s.player.id and f.b != s.player.id, "the player is never paired")
		assert_false(beasts.has(f.a) or beasts.has(f.b), "beasts are never paired")
	assert_eq(kinds.count("rr"), top * (top - 1) / 2, "every top-realm pair once (AC-PR-14)")


func test_a_season_runs_its_budget_and_applies_one_season_late_ac_pr_25() -> void:
	# Rule 13, one season late (user decision 2026-11-22): the batch planned at the start of season N applies at the end
	# of season N+1.
	var s := _session(31)
	var first: int = s.season_index()
	s.cultivate(1)
	assert_true(s.last_rating_batch.is_empty(), "nothing applies at the end of the first season")
	s.pending_event = {}
	s.cultivate(1)
	var lb: Dictionary = s.last_rating_batch
	assert_false(lb.is_empty(), "the first season's batch applied at the end of the second")
	assert_eq(int(lb.season), first, "it is the batch planned at the start of the first season")
	assert_true(int(lb.panel_fights) <= BUDGET / 2, "panels within their share")
	assert_true(int(lb.panel_fights) + int(lb.pair_fights) <= BUDGET, "within the season budget")
	var rated: int = s.db.all(RatingService.TABLE).filter(func(r): return str(r.get("state", "")) == RatingService.RATED).size()
	assert_true(rated > 1, "NPCs became Rated (%d)" % rated)
	var moved: int = s.db.all(RatingService.TABLE).filter(func(r): return int(r.get("n", 0)) > 0).size()
	assert_true(moved > 0, "pair fights moved offsets")


func test_two_batches_are_in_flight_and_pairing_reads_ratings_without_the_last_seasons_results() -> void:
	# Rule 13, one season late: after one season the season-0 batch is still pending and the season-1 batch was planned
	# on ratings that do not yet hold it.
	var s := _session(31)
	var before: Dictionary = _ratings(s)
	var first: int = s.season_index()
	s.cultivate(1)
	assert_true(s._rating_prev != null and s._rating_prev.season == first, "the first season's batch waits a season")
	assert_true(s._rating_batch != null and s._rating_batch.season == first + 1, "this season's batch is planned")
	# Provisional ratings follow realm and stage (Formulas G), and the world tick advances stages and can kill NPCs
	# (a precomputed Rated cast member whose build changes in the tick legitimately transitions Rated -> Stale or
	# Provisional on breakthrough when season 1 plans refresh()); what must not happen yet is any fight result: no
	# offset or pair count moves, and no Provisional/Stale fighter becomes Rated.
	var after: Dictionary = _ratings(s)
	for id in before:
		if not bool(s.db.get_record("people", str(id)).get("alive", false)):
			assert_eq([after[id][1], after[id][2], after[id][3]], [before[id][1], before[id][2], RatingService.GONE], "%s: died in the tick with no fight result applied" % id)
		else:
			assert_eq([after[id][1], after[id][2]], [before[id][1], before[id][2]], "%s: offset and n unchanged (no fight result applied yet)" % id)
			if before[id][3] != RatingService.RATED:
				assert_true(after[id][3] != RatingService.RATED, "%s: no panel made a non-Rated fighter Rated yet" % id)


func test_background_and_blocking_seasons_give_identical_ratings_ac_pr_52() -> void:
	var a := _session(31, false)
	var b := _session(31, true)
	a.cultivate(2)
	b.cultivate(2)
	b._finish_ratings()
	a._finish_ratings()
	assert_eq(_ratings(a), _ratings(b), "every base, offset, n and state")
	assert_eq(a.rng.state, b.rng.state, "the session stream moved the same")


func test_a_reloaded_game_rates_exactly_as_one_never_saved_ac_pr_48() -> void:
	# Serialised as SaveStore writes saves (unsorted keys, full precision; src/core/save/save_store.gd). Rule 13, one
	# season late: the previous season's batch, still unapplied, is saved as its results and applies at the end of this
	# season after the load; the current season's batch is not saved: it is planned again from the saved state, so it
	# must come out identical, and the next season must rate exactly as in a game never saved (stored ratings are
	# re-snapped on load: JSON does not give back every double bit-exact).
	var a := _session_fresh(35)
	a.cultivate(1)
	var raw: Dictionary = a.to_dict()
	assert_false(Dictionary(raw.get("rating_pending", {})).is_empty(), "the unapplied previous batch is in the save")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(raw, "", false, true))
	var llm := LlmService.new(_gd_on())
	llm.enabled = false
	var b := GameSession.new(_gd_on(), llm, TestFixtures.tree())
	b.ratings_background = false
	b.load_dict(saved)
	assert_eq(_ratings(b), _ratings(a), "every rating record after the load")
	var pa: SeasonBatch = a._rating_batch
	var pb: SeasonBatch = b._rating_batch
	assert_eq(pb.panels.map(func(p): return [p.id, p.warm, p.start_k, p.counts.size()]),
		pa.panels.map(func(p): return [p.id, p.warm, p.start_k, p.counts.size()]), "the same panels in the same order")
	assert_eq(pb.pairs.map(func(f): return f.seed), pa.pairs.map(func(f): return f.seed), "the same pair fights and seeds")
	a._pass_season("cultivate")
	b._pass_season("cultivate")
	a._finish_ratings()
	b._finish_ratings()
	assert_eq(_ratings(b), _ratings(a), "the next season rates exactly the same")
	assert_eq(b.rng.state, a.rng.state, "and the session stream matches")


func test_a_world_fight_is_formulas_f_on_the_ratings_ac_pr_19_34() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var a := {"id": "p1", "alive": true, "realm_index": 1, "stage": 0, "level": 0, "power": 1.0, "thien_phu": {"khi_van": 60}}
	var b := {"id": "p2", "alive": true, "realm_index": 1, "stage": 0, "level": 0, "power": 1.0, "thien_phu": {"khi_van": 50}}
	db.put("people", a)
	db.put("people", b)
	for pr in [["p1", 1450.0], ["p2", 1400.0]]:
		db.put(RatingService.TABLE, {"id": pr[0], "base": pr[1], "offset": 0.0, "n": 0, "state": RatingService.RATED, "realm": 1,
			"version": "", "sig": rs.build_sig(a), "seeds": {"season": -1, "counts": {}}})
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var before: int = rng.state
	var r: Dictionary = rs.world_fight(a, b, rng)
	assert_near(float(r.chance), 0.581, 0.001, "0.571 + 10 khí vận x 0.001")
	var once := RandomNumberGenerator.new()
	once.seed = 9
	once.randf()
	assert_eq(rng.state, once.state, "exactly one session draw")
	assert_true(before != rng.state, "the stream moved")
	a["vitality"] = 0.9
	a.thien_phu.khi_van = 50
	var hurt: float = float(rs.world_fight(a, b, rng).chance)
	var he: float = float(rs.knob("health_elo"))
	assert_near(hurt, PanelSearch.expected(1450.0 + he * log(0.9) / log(10.0), 1400.0), 1e-9, "the injury lowers the roll rating")
	a["vitality"] = 0.05
	var floor_hit: float = float(rs.world_fight(a, b, rng).chance)
	a["vitality"] = 0.4
	assert_eq(floor_hit, float(rs.world_fight(a, b, rng).chance), "v below v_c reads v_c")
	assert_near(float(db.get_record(RatingService.TABLE, "p1").base), 1450.0, 1e-9, "the stored rating is untouched")
	assert_eq(int(db.get_record(RatingService.TABLE, "p1").n), 0, "and no offset moved")


func test_the_ranking_orders_by_rating_then_fights_then_age_then_id_provisional_mixed_in_ac_pr_16() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var rs := RatingService.new(gd, db)
	var rows := [["p7", 1500.0, 10, 50.0, RatingService.RATED], ["p9", 1500.0, 10, 80.0, RatingService.RATED],
		["p3", 1500.0, 12, 30.0, RatingService.RATED], ["p5", 1600.0, 0, 40.0, RatingService.PROVISIONAL]]
	for row in rows:
		var p := {"id": row[0], "alive": true, "realm_index": 1, "stage": 0, "level": 0, "power": 1.0, "age": row[3]}
		db.put("people", p)
		db.put(RatingService.TABLE, {"id": row[0], "base": row[1], "offset": 0.0, "n": row[2], "state": row[4], "realm": 1,
			"version": str(rs.knob("data_version")), "sig": rs.build_sig(p), "seeds": {"season": -1, "counts": {}}})
	var order: Array = rs.ranking([1]).map(func(r): return r.id)
	assert_eq(order, ["p5", "p3", "p9", "p7"], "the Provisional 1600 by its estimate (user 2026-11-24), then n, age, id")


func test_a_multi_season_command_shares_one_season_budget_user_decision() -> void:
	# User decision 2026-11-14: the seasons that begin inside a multi-season command share one season_fight_budget
	var s := _session(31)
	s.closed_door(1)   # 4 seasons, no events
	assert_eq(int(s.last_rating_batch.budget), BUDGET / 3, "the 3 seasons begun inside the command get a third each")
	assert_true(int(s.last_rating_batch.panel_fights) + int(s.last_rating_batch.pair_fights) <= BUDGET / 3, "and keep to it")
	assert_eq(s._rating_batch.budget, BUDGET, "the season after the command is planned at the full budget")
	assert_eq(s._bulk_left, -1, "the command's budget ends with it")


func test_observer_full_stride_overlap_applies_at_x_plus_stride_and_matches_blocking() -> void:
	# Verify observer_mode.json data key cannot accidentally activate full-stride overlap (strictly code opt-in).
	var gd_data_flag: GameData = TestFixtures.mutable_game_data(
		{"observer_mode": {"ratings": {"observer_rating_stride": 4, "observer_season_fight_budget": 120, "budget_min": 60, "observer_full_stride_overlap": true}}},
		_gd_on()
	)
	var llm_d := LlmService.new(gd_data_flag)
	llm_d.enabled = false
	var sd := track_session(GameSession.new(gd_data_flag, llm_d, TestFixtures.tree()))
	sd.ratings_background = false
	assert_ok(sd.new_game_with_world(37, {}, TestFixtures.cached_world(37, gd_data_flag), "observer"), "default observer start")
	assert_false(sd._use_full_stride_overlap(), "observer_mode.json key alone never activates full-stride overlap")
	var default_snap: Dictionary = sd.to_dict()
	assert_false(default_snap.has("rating_mirror_pending"), "default save omits rating_mirror_pending")
	assert_false(default_snap.has("rating_mirror_current"), "default save omits rating_mirror_current")
	assert_false(
		Dictionary(sd.observer_state().get("rating_cursor", {})).has("observer_full_stride_overlap"),
		"default save omits rating_cursor.observer_full_stride_overlap"
	)
	sd.shutdown()

	var gd: GameData = TestFixtures.mutable_game_data(
		{"observer_mode": {"ratings": {"observer_rating_stride": 4, "observer_season_fight_budget": 120, "budget_min": 60}}},
		_gd_on()
	)
	var pre_a: WorldDB = TestFixtures.cached_world(37, gd)
	var pre_b: WorldDB = TestFixtures.cached_world(37, gd)
	var llm_a := LlmService.new(gd)
	llm_a.enabled = false
	var llm_b := LlmService.new(gd)
	llm_b.enabled = false
	var sa := track_session(GameSession.new(gd, llm_a, TestFixtures.tree()))
	var sb := track_session(GameSession.new(gd, llm_b, TestFixtures.tree()))
	sa.ratings_background = true
	sb.ratings_background = false
	sa.observer_full_stride_overlap = true
	sb.observer_full_stride_overlap = true
	assert_ok(sa.new_game_with_world(37, {}, pre_a, "observer"), "bg full-stride observer start")
	assert_ok(sb.new_game_with_world(37, {}, pre_b, "observer"), "sync full-stride observer start")
	var anchor: int = sa.season_index()
	assert_true(sa._rating_batch != null and sa._rating_batch.season == anchor, "anchor stride planned")

	# Steps 1..2: anchor batch stays overlapped in _rating_prev across X+1..X+2!
	for step_i in range(1, 3):
		assert_ok(sa.observer_step("10x", {"preset": "quiet"}, {}), "bg step %d" % step_i)
		assert_ok(sb.observer_step("10x", {"preset": "quiet"}, {}), "sync step %d" % step_i)
		assert_true(sa._rating_prev != null and sa._rating_prev.season == anchor, "anchor batch held in _rating_prev at anchor + %d" % step_i)
		assert_eq(int(Dictionary(sa.observer_state().get("rating_cursor", {})).get("applied_season", -99)), -1, "not applied before anchor + 4")

	# Save mid-stride at anchor + 2 and reload into a fresh session (default observer_full_stride_overlap == false)!
	var mid_snap: Dictionary = sa.to_dict()
	var llm_c := LlmService.new(gd)
	llm_c.enabled = false
	var sc := track_session(GameSession.new(gd, llm_c, TestFixtures.tree()))
	sc.ratings_background = true
	assert_false(sc.observer_full_stride_overlap, "fresh session starts with observer_full_stride_overlap == false")
	assert_ok(sc.load_dict(mid_snap), "mid-stride save loads cleanly")
	assert_true(sc.observer_full_stride_overlap, "load_dict restores observer_full_stride_overlap from rating_cursor")
	assert_true(sc._rating_prev != null and sc._rating_prev.season == anchor, "mid-stride _rating_prev restored")
	assert_true(sc._rating_batch == null, "mid-stride _rating_batch stays null on reload")

	# Step 3 (anchor + 3): all 3 sessions still hold anchor in _rating_prev!
	assert_ok(sa.observer_step("10x", {"preset": "quiet"}, {}), "bg step 3")
	assert_ok(sb.observer_step("10x", {"preset": "quiet"}, {}), "sync step 3")
	assert_ok(sc.observer_step("10x", {"preset": "quiet"}, {}), "reloaded step 3")
	assert_true(sc._rating_prev != null and sc._rating_prev.season == anchor, "reloaded session holds anchor at anchor + 3")
	assert_eq(int(Dictionary(sc.observer_state().get("rating_cursor", {})).get("applied_season", -99)), -1, "reloaded not applied before anchor + 4")

	# Step 4 (anchor + 4): anchor batch joins and applies right before anchor + 4 plans!
	assert_ok(sa.observer_step("10x", {"preset": "quiet"}, {}), "bg step 4")
	assert_ok(sb.observer_step("10x", {"preset": "quiet"}, {}), "sync step 4")
	assert_ok(sc.observer_step("10x", {"preset": "quiet"}, {}), "reloaded step 4")
	assert_eq(int(Dictionary(sa.observer_state().get("rating_cursor", {})).get("applied_season", -99)), anchor, "anchor batch applied at anchor + 4")
	assert_eq(int(Dictionary(sc.observer_state().get("rating_cursor", {})).get("applied_season", -99)), anchor, "reloaded anchor batch applied at anchor + 4")
	assert_true(sa._rating_batch != null and sa._rating_batch.season == anchor + 4, "next stride planned at anchor + 4")
	assert_true(sc._rating_batch != null and sc._rating_batch.season == anchor + 4, "reloaded next stride planned at anchor + 4")
	assert_eq(_ratings(sa), _ratings(sb), "full-stride overlap background matches blocking bit-identically")
	assert_eq(_ratings(sc), _ratings(sb), "mid-stride save/reload matches uninterrupted blocking bit-identically")
	assert_eq(sa.rng.state, sb.rng.state, "full-stride overlap rng.state matches blocking")
	assert_eq(sc.rng.state, sb.rng.state, "mid-stride save/reload rng.state matches blocking")

	# Mirror-lane persistence & pre-mutation validation check
	var mp := SeasonBatch.new(sc.ratings)
	mp.game_seed = sc.seed_value
	mp.season = anchor + 3
	var mm: SeasonBatch.MirrorEval = mp.add_mirror("auc_test", "p1", "it_test", 0, 12345, false)
	mm.result = ["A", 0.75, 0.0]
	mp.mirror_fights = 1
	mp.ran = true
	sc._rating_mirror_prev = mp
	var mirror_snap: Dictionary = sc.to_dict()
	assert_true(mirror_snap.has("rating_mirror_pending"), "non-empty mirror_prev serialized additively")
	var bad_snap: Dictionary = mirror_snap.duplicate(true)
	bad_snap["rating_mirror_pending"] = {"season": "corrupt"}
	var llm_bad := LlmService.new(gd)
	llm_bad.enabled = false
	var s_bad := track_session(GameSession.new(gd, llm_bad, TestFixtures.tree()))
	assert_false(bool(s_bad.load_dict(bad_snap).ok), "corrupt rating_mirror_pending rejected pre-mutation")
	assert_ok(s_bad.load_dict(mirror_snap), "valid rating_mirror_pending loads cleanly")
	assert_true(s_bad._rating_mirror_prev != null and s_bad._rating_mirror_prev.mirrors.size() == 1, "rating_mirror_prev restored with mirrors")
	s_bad.shutdown()
	sa.shutdown()
	sb.shutdown()
	sc.shutdown()
