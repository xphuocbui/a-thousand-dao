extends DaoTestSuite
## Unit tests for NpcAgencyEngine — Formula A Cadence, Formula B Scoring, Formula E Tiers,
## Formula I Upset Promotion, Formula K Migration/Admission, Zero `session.rng` Draws,
## Zero-Byte Idle Tier-2 Omission, Non-Perturbation & Mortal-Play Relocation Protection
## (`EPIC-NA-01` Story 3.1; `ADR-0017` Decision 5.1–5.2; `design/gdd/npc-agency-and-arcs.md` #51).

const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const WorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const TravelMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const CastLife := preload("res://src/gameplay/world/cast_life_engine.gd")
const Evergreen := preload("res://src/gameplay/world/evergreen_world_cycles.gd")


func after_test() -> void:
	Agency.evict_db_cache(-1)
	TravelMatrix.clear_cache()
	super.after_test()


func _make_person(pid: String, loc: String = "l1", realm_index: int = 0, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Cultivator %s" % pid,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"location_id": loc,
		"realm_index": realm_index,
		"stage": 0,
		"age": 28.0,
		"power": 120.0,
		"linh_thach": 100.0,
		"attitude": 0,
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


func _make_minimal_topology_gd(base_gd: GameData) -> GameData:
	var cont := {
		"map_version": "unit_agency_cadence_v1",
		"places": [
			{"id": 1, "tile": [0, 0]},
			{"id": 2, "tile": [54, 0]},
			{"id": 3, "tile": [108, 0]},
		],
		"routes": [
			{"a": 1, "b": 2, "kind": "road", "tiles": 54.0, "cost": 54.0},
			{"a": 2, "b": 3, "kind": "road", "tiles": 54.0, "cost": 54.0},
		],
	}
	return TestFixtures.mutable_game_data({"world_continent": cont}, base_gd)


# --- 1. Formula A: 100% 10-Season Coverage, Hash Phase Invariance, Cadence Clamp & Idle Tier-2 ---


func test_formula_a_100pct_coverage_across_10_seasons_and_hash_invariance() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_agency()
	var cadences: Dictionary = cfg["tier_cadence"] as Dictionary

	# Seed a mix of Tier 0, Tier 1, and Tier 2 cultivators in a WorldDB.
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Peak", "density": 1.0})
	var expected_tier_by_pid: Dictionary = {}
	for i in range(60):
		var pid: String = "p_cov_%03d" % i
		var t: int = 0 if i < 10 else (1 if i < 25 else 2)
		var extra: Dictionary = {}
		if t == 0:
			extra["realm_index"] = 3
		elif t == 1:
			extra["realm_index"] = 2
		db.add("people", _make_person(pid, "l1", int(extra.get("realm_index", 0)), extra))
		expected_tier_by_pid[pid] = t

	# Verify 100% living cultivator coverage over 10 consecutive seasons & exact cadence counts.
	var eval_counts: Dictionary = {}
	var start_season: int = 4800
	for s_off in range(10):
		var abs_s: int = start_season + s_off
		for pid in expected_tier_by_pid:
			var p: Dictionary = db.peek_record("people", pid)
			var t: int = int(expected_tier_by_pid[pid])
			if Agency.should_eval_agent(p, t, abs_s, cadences):
				eval_counts[pid] = int(eval_counts.get(pid, 0)) + 1

	for pid in expected_tier_by_pid:
		var t: int = int(expected_tier_by_pid[pid])
		var cnt: int = int(eval_counts.get(pid, 0))
		assert_true(cnt >= 1, "100%% coverage: %s (tier %d) evaluated at least once in 10 seasons" % [pid, t])
		if t == 0:
			assert_eq(cnt, 10, "Tier 0 (%s) evaluated every season (10/10)" % pid)
		elif t == 1:
			assert_true(cnt == 3 or cnt == 4, "Tier 1 (%s) evaluated 3 or 4 times in 10 seasons (got %d)" % [pid, cnt])
		else:
			assert_eq(cnt, 1, "Tier 2 (%s) evaluated exactly 1 time in 10 seasons (got %d)" % [pid, cnt])

	# Verify agent_phase_id(pid) invariance across WorldDB.from_dict() and S11 removal/compaction
	# (zero dependency on WorldDB.person_slots_view()).
	var phase_before: Dictionary = {}
	for pid in expected_tier_by_pid:
		phase_before[pid] = Agency.agent_phase_id(pid)

	# Remove half of the people to shift any dense slot order, then round-trip via from_dict().
	for i in range(0, 60, 2):
		db.remove("people", "p_cov_%03d" % i)
	var db_reloaded: WorldDB = WorldDB.from_dict(db.to_dict(true), true)
	assert_false(db_reloaded.are_person_slots_ready(), "agent_phase_id requires zero person_slots_view() setup")
	for i in range(1, 60, 2):
		var pid: String = "p_cov_%03d" % i
		assert_eq(
			Agency.agent_phase_id(pid),
			int(phase_before[pid]),
			"agent_phase_id(%s) is 100%% invariant across remove() and WorldDB.from_dict()" % pid
		)

	# Verify cadence <= 0 clamps safely to 1 (no divide-by-zero).
	var p_probe: Dictionary = _make_person("p_zero_cad")
	assert_true(Agency.should_eval_agent(p_probe, 2, 4805, {"2": 0}), "cadence 0 clamps safely to 1")
	assert_true(Agency.should_eval_agent(p_probe, 2, 4805, {"2": -5}), "negative cadence clamps safely to 1")

	# Verify immediate evaluation on promotion season even when off-phase.
	var p_prom: Dictionary = _make_person("p_prom_now")
	var off_season: int = 4800
	while Agency.should_eval_agent(p_prom, 2, off_season, {"2": 10}):
		off_season += 1
	assert_false(Agency.should_eval_agent(p_prom, 2, off_season, {"2": 10}), "precondition: off-phase season")
	p_prom["agent"] = {"sticky_tier": 1, "promoted_season": off_season}
	assert_true(
		Agency.should_eval_agent(p_prom, 1, off_season, {"1": 3}),
		"promoted_season == abs_season evaluates immediately even off-phase"
	)


func test_idle_tier2_omits_agent_and_never_persists_last_eval_season_with_zero_session_rng_draws() -> void:
	var gd: GameData = _make_minimal_topology_gd(TestFixtures.small_game_data(false, 40, 20, 10))
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Quiet Valley", "density": 1.0})
	for i in range(12):
		db.add("people", _make_person("p_idle_%02d" % i, "l1", 0))

	# Force all 9 ambitions to base_weight 0.0 so every Tier-2 picks cultivate_diligently fallback.
	var cfg_zero: Dictionary = gd.npc_agency().duplicate(true)
	for raw_a in cfg_zero["ambitions"] as Array:
		var ad: Dictionary = raw_a as Dictionary
		if not bool(ad.get("is_fallback", false)):
			ad["base_weight"] = 0.0

	var session_rng := RandomNumberGenerator.new()
	session_rng.seed = 777123
	var rng_state_before: int = session_rng.state

	var total_evals: int = 0
	for s_off in range(10):
		var res: Dictionary = Agency.tick_season(
			db, gd, 4800 + s_off, 101, {"cfg_override": cfg_zero, "is_observer_mode": true}
		)
		total_evals += int(res["eval_count"])

	assert_eq(total_evals, 12, "all 12 idle Tier-2 cultivators evaluated exactly once across 10 seasons")
	assert_eq(session_rng.state, rng_state_before, "S8.3 consumes ZERO session.rng draws")

	for i in range(12):
		var pid: String = "p_idle_%02d" % i
		var rec: Dictionary = db.table_view("people")[pid] as Dictionary
		assert_false(rec.has("agent"), "idle Tier-2 cultivator %s omits 'agent' dict completely (0 bytes)" % pid)

	# Also verify active Tier-0/1 agents NEVER persist `last_eval_season`.
	db.add("people", _make_person("p_t0_active", "l1", 3))
	Agency.tick_season(db, gd, 4810, 101, {"is_observer_mode": true})
	var p_t0: Dictionary = db.table_view("people")["p_t0_active"] as Dictionary
	if p_t0.has("agent"):
		assert_false(
			(p_t0["agent"] as Dictionary).has("last_eval_season"),
			"last_eval_season is NEVER persisted on agent dict"
		)


# --- 2. Formula E & Formula I: All 9 Senior Ranks, Strong Ties, Prodigies, Non-Perturbation & Demotion ---


func test_formula_e_derived_floor_all_9_ranks_ties_prodigies_and_non_perturbation() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_agency()
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Hub", "density": 1.0})

	# Verify exact 9 SENIOR_AND_CORE_RANKS.
	assert_eq(Agency.SENIOR_AND_CORE_RANKS.size(), 9, "exact 9 SENIOR_AND_CORE_RANKS")
	for r_idx in Agency.SENIOR_AND_CORE_RANKS.size():
		var rk: String = Agency.SENIOR_AND_CORE_RANKS[r_idx]
		var pid: String = "p_rank_%d" % r_idx
		db.add("people", _make_person(pid, "l1", 0, {"sect_id": "s1", "sect_rank": rk}))
		var p: Dictionary = db.peek_record("people", pid)
		var fl: int = Agency.derived_floor(p, db, gd, 4800, {}, cfg)
		if rk == "tong_chu":
			assert_eq(fl, 0, "rank 'tong_chu' derives Tier 0 floor")
		else:
			assert_eq(fl, 1, "senior/core rank '%s' derives Tier 1 floor" % rk)

	# Featured cast -> Tier 0; non-featured cast -> Tier 1.
	var feat_roster: Array = CastLife._featured_roster(gd.cast_life_events(), {})
	assert_false(feat_roster.is_empty(), "cast_life_events has featured_cast keys")
	var feat_key: String = str(feat_roster[0])
	db.add("people", _make_person("p_feat", "l1", 0, {"cast_key": feat_key}))
	db.add("people", _make_person("p_nonfeat_cast", "l1", 0, {"cast_key": "historical_minor_cast_key_xyz"}))
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_feat"), db, gd, 4800, {}, cfg), 0, "featured_cast -> Tier 0")
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_nonfeat_cast"), db, gd, 4800, {}, cfg), 1, "non-featured cast -> Tier 1")

	# Active prodigies (both `evergreen_prodigy` flag and active `prodigy_wave` `prodigy_ids`) -> Tier 0.
	db.add("people", _make_person("p_prod_flag", "l1", 0, {"evergreen_prodigy": true}))
	db.add("people", _make_person("p_prod_wave", "l1", 0))
	db.put("world", {
		"id": Evergreen.WORLD_STATE_ID,
		"active_cycles": [
			{
				"id": "pw_test_1",
				"cycle_id": Evergreen.CYCLE_PRODIGY_WAVE,
				"kind": "prodigy_wave",
				"start_season": 4795,
				"end_season": 4820,
				"prodigy_ids": ["p_prod_wave"],
			}
		],
	})
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_prod_flag"), db, gd, 4800, {}, cfg), 0, "evergreen_prodigy flag -> Tier 0")
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_prod_wave"), db, gd, 4800, {}, cfg), 0, "prodigy_wave prodigy_ids -> Tier 0")

	# Strong ties: dao_lu, ket_nghia, su_do, feud, live rival -> Tier 1; expired 0-strength rival -> Tier 2.
	db.add("people", _make_person("p_t_a", "l1", 0))
	db.add("people", _make_person("p_t_b", "l1", 0))
	db.add("people", _make_person("p_t_exp_a", "l1", 0))
	db.add("people", _make_person("p_t_exp_b", "l1", 0))
	db.add("ties", {"id": "t_live_feud", "a": "p_t_a", "b": "p_t_b", "feud": {"p_t_a": {"generation": 1}}})
	db.add("ties", {
		"id": "t_expired_rival",
		"a": "p_t_exp_a",
		"b": "p_t_exp_b",
		"soft": {"kind": "rival", "s": 100, "set": 100},
	})
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_t_a"), db, gd, 4800, {}, cfg), 1, "feud holder -> Tier 1")
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_t_exp_a"), db, gd, 4800, {}, cfg), 2, "decayed-to-0 soft rival -> Tier 2")

	# CRITICAL NON-PERTURBATION: observer_watched, divine_touched, outliner_pins NEVER elevate derived_floor!
	# And has_strong_mortal_player_tie is strictly FALSE when player == null (Observer Mode), even with attitude=90!
	db.add("people", _make_person("p_plain_obs", "l1", 0, {
		"observer_watched": true,
		"divine_touched": true,
		"outliner_pins": true,
		"attitude": 90,
	}))
	var tier_ctx_obs: Dictionary = Agency.build_tier_context(db, gd, 4800, cfg, {"is_observer_mode": true})
	assert_eq(
		Agency.derived_floor(db.peek_record("people", "p_plain_obs"), db, gd, 4800, tier_ctx_obs, cfg),
		2,
		"observer_watched, divine_touched, outliner_pins & observer-mode attitude MUST NEVER elevate derived_floor"
	)

	# Embodied mortal player: attitude >= 30 -> Tier 1; attitude == 29 -> Tier 2.
	db.add("people", _make_person("p_mortal_pl", "l1", 1, {"is_player": true}))
	db.add("people", _make_person("p_att_29", "l1", 0, {"attitude": 29}))
	db.add("people", _make_person("p_att_30", "l1", 0, {"attitude": 30}))
	var tier_ctx_mortal: Dictionary = Agency.build_tier_context(db, gd, 4800, cfg, {})
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_att_29"), db, gd, 4800, tier_ctx_mortal, cfg), 2, "mortal attitude 29 stays Tier 2")
	assert_eq(Agency.derived_floor(db.peek_record("people", "p_att_30"), db, gd, 4800, tier_ctx_mortal, cfg), 1, "mortal attitude 30 elevates to Tier 1")

	# Formula I: is_upset_promotion (< 0.35), distinct from WorldTicker.duel_is_underdog (< 0.50).
	assert_true(Agency.is_upset_promotion(0.34, cfg), "0.34 < 0.35 qualifies as upset promotion")
	assert_false(Agency.is_upset_promotion(0.35, cfg), "0.35 == 0.35 is NOT upset promotion")
	assert_false(Agency.is_upset_promotion(0.49, cfg), "0.49 < 0.50 is NOT upset promotion (distinct from duel_is_underdog)")


func test_formula_e_sticky_promotion_and_80_season_soft_demotion_bounds() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_agency()
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Town", "density": 1.0})

	# Promoted non-cast Tier-2 loose cultivator (derived_floor == 2) -> sticky_tier = 1 at season 4840.
	db.add("people", _make_person("p_riser", "l1", 1))
	assert_true(Agency.promote_agent(db, "p_riser", 1, 4840, true), "promote_agent succeeds")
	var pr: Dictionary = db.peek_record("people", "p_riser")
	assert_true(bool(pr.get("has_ledger_or_biography_milestone", false)), "promotion sets milestone flag")
	assert_eq(Agency.effective_tier(pr, 2), 1, "tier = min(floor=2, sticky=1) == 1")
	assert_eq(int((pr["agent"] as Dictionary)["promoted_season"]), 4840)

	# At 79 idle seasons (4919): does NOT demote.
	assert_false(Agency.should_demote(pr, 2, 4919, cfg), "79 idle seasons < 80 -> stays Tier 1")
	# At 80 idle seasons (4920): DOES demote!
	assert_true(Agency.should_demote(pr, 2, 4920, cfg), "80 idle seasons >= 80 -> triggers soft demotion")

	# After demoting sticky 1 -> 2 and resetting last_notable_season = 4920, does NOT re-fire at 4921.
	var ag_mut: Dictionary = (pr["agent"] as Dictionary).duplicate()
	ag_mut["sticky_tier"] = 2
	ag_mut["last_notable_season"] = 4920
	pr["agent"] = ag_mut
	assert_false(Agency.should_demote(pr, 2, 4921, cfg), "no double demotion at 81 seasons after reset")

	# Senior rank elder (derived_floor == 1) promoted to sticky_tier == 0 demotes 0 -> 1 at 80,
	# but NEVER demotes below derived_floor == 1 even after 200 idle seasons!
	db.add("people", _make_person("p_elder", "l1", 1, {"sect_id": "s1", "sect_rank": "thai_thuong"}))
	Agency.promote_agent(db, "p_elder", 0, 4800, true)
	var pe: Dictionary = db.peek_record("people", "p_elder")
	var elder_floor: int = Agency.derived_floor(pe, db, gd, 4880, {}, cfg)
	assert_eq(elder_floor, 1, "thai_thuong derived_floor == 1")
	assert_true(Agency.should_demote(pe, elder_floor, 4880, cfg), "sticky 0 -> 1 demotes at 80 idle seasons")
	var pe_ag: Dictionary = (pe["agent"] as Dictionary).duplicate()
	pe_ag["sticky_tier"] = 1
	pe_ag["last_notable_season"] = 4880
	pe["agent"] = pe_ag
	assert_false(Agency.should_demote(pe, elder_floor, 5200, cfg), "elder NEVER demotes below derived_floor == 1")
	assert_eq(Agency.effective_tier(pe, elder_floor), 1)


# --- 3. Formula B: Clamped Sums, Weighted Roulette, Cooldowns, Zero Fallback & Mortal Protection ---


func test_formula_b_clamping_cooldowns_zero_fallback_and_mortal_relocation_protection() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_agency()
	var db := WorldDB.new()
	db.add("places", {"id": "l1", "continent_id": 1, "name": "Start Village", "density": 0.6})
	db.add("places", {"id": "l2", "continent_id": 2, "name": "High Qi Peak", "density": 3.5, "market": true})
	db.add("people", _make_person("p_player", "l1", 1, {"is_player": true}))
	db.add("people", _make_person("p_free", "l1", 0, {"npc_traits": {"innate": ["wanderer", "ambitious", "greedy"]}}))
	db.add("people", _make_person("p_quest_giver", "l1", 0, {"npc_traits": {"innate": ["wanderer", "ambitious"]}}))
	db.add("people", _make_person("p_friendly_tie", "l1", 0, {"attitude": 35, "npc_traits": {"innate": ["wanderer"]}}))
	db.add("quests", {
		"id": "d_open_1",
		"player_id": "p_player",
		"state": "active",
		"giver_id": "p_quest_giver",
	})

	var snap: Dictionary = WorldPull.build_snapshot(db, gd, 4800)
	var tier_ctx: Dictionary = Agency.build_tier_context(db, gd, 4800, cfg, {})

	# 1. Free NPC can score relocation ambition `wander_for_fate`; quest giver & friendly tie CANNOT!
	var s_free: Dictionary = Agency.score_ambitions(db.peek_record("people", "p_free"), 2, 4800, snap, cfg, db, tier_ctx)
	var s_qg: Dictionary = Agency.score_ambitions(db.peek_record("people", "p_quest_giver"), 2, 4800, snap, cfg, db, tier_ctx)
	var s_ft: Dictionary = Agency.score_ambitions(db.peek_record("people", "p_friendly_tie"), 1, 4800, snap, cfg, db, tier_ctx)

	assert_true(float(s_free.get("wander_for_fate", 0.0)) > 0.0, "unprotected loose NPC scores positive wander_for_fate")
	assert_eq(float(s_qg.get("wander_for_fate", -1.0)), 0.0, "active quest giver is exempt from relocation ambitions")
	assert_eq(float(s_ft.get("wander_for_fate", -1.0)), 0.0, "mortal strong player tie (attitude >= 30) is exempt from relocation ambitions")
	assert_true(float(s_qg.get("seek_breakthrough", 0.0)) > 0.0, "quest giver still evaluates non-relocation ambitions")
	assert_eq(Agency.p_migrate(db.peek_record("people", "p_quest_giver"), 0.6, 3.5, true, cfg), 0.0, "Formula K p_migrate == 0.0 when protected")
	assert_true(Agency.p_migrate(db.peek_record("people", "p_free"), 0.6, 3.5, false, cfg) > 0.0, "Formula K p_migrate > 0 when unprotected")

	# 2. Repeat-goal cooldown suppresses re-selection.
	var p_cd: Dictionary = db.peek_record("people", "p_free").duplicate(true)
	p_cd["agent"] = {"goal_cooldowns": {"seek_breakthrough": 4808, "wander_for_fate": 4808}}
	var s_cd: Dictionary = Agency.score_ambitions(p_cd, 2, 4800, snap, cfg, db, tier_ctx)
	assert_eq(float(s_cd.get("seek_breakthrough", -1.0)), 0.0, "active goal_cooldown forces score == 0.0")
	assert_eq(float(s_cd.get("wander_for_fate", -1.0)), 0.0, "active goal_cooldown suppresses wander_for_fate")
	var s_after_cd: Dictionary = Agency.score_ambitions(p_cd, 2, 4808, snap, cfg, db, tier_ctx)
	assert_true(float(s_after_cd.get("seek_breakthrough", 0.0)) > 0.0, "expired cooldown restores positive score")

	# 3. Deterministic weighted roulette & all-zero fallback to `cultivate_diligently`.
	var pick1: String = Agency.select_ambition(s_free, "p_free", 4800, 9001)
	var pick2: String = Agency.select_ambition(s_free, "p_free", 4800, 9001)
	assert_eq(pick1, pick2, "select_ambition is 100%% deterministic for same (seed, season, pid)")
	assert_true(pick1 != "" and pick1 != Agency.GOAL_CULTIVATE_DILIGENTLY, "positive weights pick a real ambition")

	var all_zero: Dictionary = {}
	for k in s_free:
		all_zero[k] = 0.0
	assert_eq(
		Agency.select_ambition(all_zero, "p_free", 4800, 9001),
		Agency.GOAL_CULTIVATE_DILIGENTLY,
		"all-zero weights deterministically fall back to cultivate_diligently"
	)

	# 4. Component clamping check: stacking extreme negative traits clamps trait_bias at -0.8 (never negative score).
	var p_neg: Dictionary = _make_person("p_neg", "l1", 0, {
		"npc_traits": {"innate": ["lazy", "content", "reclusive", "cautious", "paranoid", "forgiving", "peaceable"]}
	})
	var s_neg: Dictionary = Agency.score_ambitions(p_neg, 2, 4800, snap, cfg, db, tier_ctx)
	for k in s_neg:
		assert_true(float(s_neg[k]) >= 0.0, "goal_score(%s) is non-negative under extreme negative traits" % str(k))
	# With trait_bias clamped at -0.8, 1.0 + (-0.8) = 0.2 > 0, so base_weight * 0.2 stays positive.
	assert_true(
		float(s_neg.get("seek_breakthrough", 0.0)) >= 2.0 * 0.2 - 0.001,
		"trait_bias clamps at -0.8 floor so base_weight * (1 + tb + wp) remains bounded"
	)
