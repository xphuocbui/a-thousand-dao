extends DaoTestSuite
## Unit tests for Phase 4 Emergent Multi-Stage NPC Arcs (`NpcArcEngine`, `AC-NA-07`, `AC-NA-09`).
## Covers Formula D mortality & cast early buffer, Formula D concurrency & `season_admitted_season`
## reset, Y1200 bootstrap across all 8 families, post-mass-closure recovery, Formula F anti-monotony
## family weights, Formula G stage advancement & 12-season timeout cleanup, atomic `actor_claims`
## `SEEDED -> ABORTED` rollback, and 40-season pair cooldowns.

const ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const Demographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")


func after_test() -> void:
	Agency.evict_db_cache(-1)
	super.after_test()


func _build_synthetic_world(num_cultivators: int) -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "71001", "start_year": 1200, "start_abs_season": 4800})
	db.put("world", {"id": "w_clock", "year": 1200, "season": 0})
	db.ensure_npc_arcs()

	for p_i in range(4):
		db.add("places", {
			"id": "l_%d" % p_i,
			"continent_id": p_i + 1,
			"name": "Spirit Peak %d" % p_i,
			"density": 1.5,
			"danger": 1,
			"market": p_i == 0,
		})

	db.add("sects", {
		"id": "s_alpha",
		"name": "Thanh Van Tong",
		"status": "active",
		"marriage_policy": "open",
		"place_id": "l_0",
	})
	db.add("sects", {
		"id": "s_beta",
		"name": "Liet Hoa Mon",
		"status": "active",
		"marriage_policy": "open",
		"place_id": "l_1",
	})

	for i in range(1, num_cultivators + 1):
		var pid: String = "p%d" % i
		var realm_idx: int = i % 4
		var sect_id: String = "s_alpha" if (i % 3 == 0) else ("s_beta" if (i % 3 == 1) else "")
		db.add("people", {
			"id": pid,
			"name": "Tu Si %d" % i,
			"alive": true,
			"is_beast": false,
			"is_player": false,
			"gender": "male" if (i % 2 == 0) else "female",
			"age": 24.0 + float(i % 20),
			"marital_status": "single",
			"location_id": "l_%d" % (i % 4),
			"sect_id": sect_id,
			"sect_rank": "noi_mon" if sect_id != "" else "",
			"realm_index": realm_idx,
			"stage": 0,
			"power": 120.0 + float(realm_idx * 150),
			"linh_thach": 200.0,
			"thien_phu": {"khi_van": 50},
		})
	return db


# --- 1. Formula D Mortality & Cast Early Buffer (AC-NA-09) ----------------------------------------


func test_formula_d_mortality_reachable_bounds_traits_and_spar() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_emergent_arcs().get("config", {}) as Dictionary

	# (a) Hoa Than (r = 4, +0.45) + Cautious (+0.15) + escape talisman (+0.25) in 0.12 "duel"
	#     -> escape_mitigation = 0.85, raw 0.12 * 0.15 = 0.018 -> binds fatal_floor = 0.02!
	var hoa_than_cautious := {
		"id": "p_ht_cautious",
		"realm_index": 4,
		"npc_traits": {"personality": ["cautious"]},
	}
	var m_a: Dictionary = ArcEngine.compute_mortality_prob(hoa_than_cautious, "duel", 1240, false, true, cfg)
	assert_near(float(m_a["base_fatal"]), 0.12, 1e-6, "(a) duel base_fatal == 0.12")
	assert_near(float(m_a["talisman_bonus"]), 0.25, 1e-6, "(a) talisman_bonus == 0.25")
	assert_near(float(m_a["cautious_bonus"]), 0.15, 1e-6, "(a) cautious_bonus == 0.15")
	assert_near(float(m_a["escape_mitigation"]), 0.85, 1e-6, "(a) escape_mitigation == 0.85")
	assert_near(float(m_a["p_fatal"]), 0.02, 1e-6, "(a) binds fatal_floor == 0.02 (0.12 * 0.15 = 0.018)")

	# (b) Reckless (-0.15) + severely wounded (-0.15) Luyen Khi (r = 0, 0.0) in 0.50 "extreme_execution"
	#     -> escape_mitigation = -0.30 (escape_floor), 0.50 * 1.30 = 0.65 -> binds fatal_cap = 0.65!
	var lk_reckless_wounded := {
		"id": "p_lk_reckless_wounded",
		"realm_index": 0,
		"npc_traits": {"personality": ["reckless"]},
		"injured_seasons": 2,
	}
	var m_b: Dictionary = ArcEngine.compute_mortality_prob(lk_reckless_wounded, "extreme_execution", 1240, false, false, cfg)
	assert_near(float(m_b["base_fatal"]), 0.50, 1e-6, "(b) extreme_execution base_fatal == 0.50")
	assert_near(float(m_b["cautious_bonus"]), -0.30, 1e-6, "(b) reckless + severe injury == -0.30")
	assert_near(float(m_b["escape_mitigation"]), -0.30, 1e-6, "(b) escape_mitigation hits escape_floor == -0.30")
	assert_near(float(m_b["p_fatal"]), 0.65, 1e-6, "(b) binds fatal_cap == 0.65 (0.50 * 1.30 = 0.65)")

	# (c) Reckless vs Neutral vs Cautious Luyen Khi in 0.28 "vendetta_ambush" -> 0.322 > 0.28 > 0.238!
	var lk_reckless := {"id": "p_lk_r", "realm_index": 0, "npc_traits": {"personality": ["reckless"]}}
	var lk_neutral := {"id": "p_lk_n", "realm_index": 0, "npc_traits": {}}
	var lk_cautious := {"id": "p_lk_c", "realm_index": 0, "npc_traits": {"personality": ["cautious"]}}
	var p_r: float = float(ArcEngine.compute_mortality_prob(lk_reckless, "vendetta_ambush", 1240, false, false, cfg)["p_fatal"])
	var p_n: float = float(ArcEngine.compute_mortality_prob(lk_neutral, "vendetta_ambush", 1240, false, false, cfg)["p_fatal"])
	var p_c: float = float(ArcEngine.compute_mortality_prob(lk_cautious, "vendetta_ambush", 1240, false, false, cfg)["p_fatal"])
	assert_near(p_r, 0.322, 1e-6, "(c) reckless Luyen Khi in vendetta_ambush == 0.322")
	assert_near(p_n, 0.280, 1e-6, "(c) neutral Luyen Khi in vendetta_ambush == 0.280")
	assert_near(p_c, 0.238, 1e-6, "(c) cautious Luyen Khi in vendetta_ambush == 0.238")
	assert_true(p_r > p_n and p_n > p_c, "(c) strict ordering: 0.322 > 0.28 > 0.238")

	# (d) cast_early_buffer: Y1190 clamps to 0.30, Y1200 == 0.30, Y1215 == 0.15, Y1230 == 0.0, Y1250 == 0.0, non-cast == 0.0.
	assert_near(ArcEngine.compute_cast_early_buffer(1190, true, cfg), 0.30, 1e-6, "(d) Y1190 cast buffer clamps to 0.30")
	assert_near(ArcEngine.compute_cast_early_buffer(1200, true, cfg), 0.30, 1e-6, "(d) Y1200 cast buffer == 0.30")
	assert_near(ArcEngine.compute_cast_early_buffer(1215, true, cfg), 0.15, 1e-6, "(d) Y1215 cast buffer == 0.15")
	assert_near(ArcEngine.compute_cast_early_buffer(1230, true, cfg), 0.0, 1e-6, "(d) Y1230 cast buffer == 0.0")
	assert_near(ArcEngine.compute_cast_early_buffer(1250, true, cfg), 0.0, 1e-6, "(d) Y1250 cast buffer == 0.0")
	assert_near(ArcEngine.compute_cast_early_buffer(1200, false, cfg), 0.0, 1e-6, "(d) non-cast buffer == 0.0")
	assert_near(ArcEngine.compute_cast_early_buffer(1190, false, cfg), 0.0, 1e-6, "(d) Y1190 non-cast buffer == 0.0")

	var cast_lk := {"id": "p_cast_lk", "realm_index": 0, "cast_key": "van_thanh_le"}
	var m_cast_1200: Dictionary = ArcEngine.compute_mortality_prob(cast_lk, "vendetta_ambush", 1200, false, false, cfg)
	var m_cast_1230: Dictionary = ArcEngine.compute_mortality_prob(cast_lk, "vendetta_ambush", 1230, false, false, cfg)
	assert_near(float(m_cast_1200["cast_early_buffer"]), 0.30, 1e-6, "cast_key applies +0.30 early buffer at Y1200")
	assert_near(float(m_cast_1200["p_fatal"]), 0.28 * 0.70, 1e-6, "Y1200 cast Luyen Khi vendetta_ambush == 0.196")
	assert_near(float(m_cast_1230["cast_early_buffer"]), 0.0, 1e-6, "cast early buffer expires to 0.0 at Y1230")
	assert_near(float(m_cast_1230["p_fatal"]), 0.28, 1e-6, "Y1230 cast Luyen Khi vendetta_ambush == 0.28")

	# (e) Non-lethal spar -> p_fatal == 0.0 unconditionally.
	var m_spar: Dictionary = ArcEngine.compute_mortality_prob(lk_reckless_wounded, "extreme_execution", 1240, true, false, cfg)
	assert_near(float(m_spar["p_fatal"]), 0.0, 1e-6, "(e) non-lethal spar always yields p_fatal == 0.0")


# --- 2. Formula D Concurrency, Bootstrap, Recovery & Season Admitted Reset (AC-NA-07) -------------


func test_formula_d_concurrency_arc_slots_open_matrix() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_emergent_arcs().get("config", {}) as Dictionary

	# Exact matrix over active_count in [0, 54, 55, 64, 69, 70, 79, 80, 85] x season_admitted in [0, 3, 6, 10].
	# arc_band_min = 60 -> warmup threshold = 55 (arc_warmup_cap = 10 below 55, max_new = 6 at >= 55),
	# arc_target = 70, arc_hard_max = 80.
	var expected := {
		0: {0: 10, 3: 7, 6: 4, 10: 0},
		54: {0: 10, 3: 7, 6: 4, 10: 0},
		55: {0: 6, 3: 3, 6: 0, 10: 0},
		64: {0: 6, 3: 3, 6: 0, 10: 0},
		69: {0: 1, 3: 1, 6: 0, 10: 0},
		70: {0: 0, 3: 0, 6: 0, 10: 0},
		79: {0: 0, 3: 0, 6: 0, 10: 0},
		80: {0: 0, 3: 0, 6: 0, 10: 0},
		85: {0: 0, 3: 0, 6: 0, 10: 0},
	}
	for active_c in [0, 54, 55, 64, 69, 70, 79, 80, 85]:
		var row: Dictionary = expected[active_c] as Dictionary
		for adm in [0, 3, 6, 10]:
			var got: int = ArcEngine.compute_arc_slots_open(active_c, adm, cfg)
			assert_eq(got, int(row[adm]), "compute_arc_slots_open(active=%d, admitted=%d)" % [active_c, adm])
			assert_true(active_c + got <= 80 or active_c > 80, "never exceeds arc_hard_max = 80")

	# Verify hard cap enforcement even when arc_target is raised to 80.
	var cfg_hi: Dictionary = cfg.duplicate(true)
	cfg_hi["arc_target"] = 80
	assert_eq(ArcEngine.compute_arc_slots_open(79, 0, cfg_hi), 1, "active=79 with target=80 opens strictly 1 slot")
	assert_eq(ArcEngine.compute_arc_slots_open(80, 0, cfg_hi), 0, "active=80 with target=80 opens 0 slots")
	assert_eq(ArcEngine.compute_arc_slots_open(85, 0, cfg_hi), 0, "active=85 with target=80 opens 0 slots")


func test_bootstrap_y1200_populates_60_across_8_families_and_zero_season_admitted() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(260)

	var res: Dictionary = ArcEngine.bootstrap_y1200(db, gd, 7102, 4800)
	assert_eq(int(res["seeded"]), 60, "bootstrap_y1200 seeds exactly 60 arcs on >=240 eligible pool")
	assert_eq(int(res["active_count"]), 60, "bootstrap_y1200 reports active_count == 60")

	var arcs_rec: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	var active: Array = Array(arcs_rec.get("active", []))
	assert_eq(active.size(), 60, "w_npc_arcs.active has 60 entries")
	assert_eq(int(arcs_rec.get("season_admitted", -1)), 0, "bootstrap_y1200 leaves season_admitted == 0 (AC-NA-07)")
	assert_eq(int(arcs_rec.get("season_admitted_season", 0)), -1, "bootstrap_y1200 leaves season_admitted_season == -1")

	var fam_counts: Dictionary = {}
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
	var seen_actors: Dictionary = {}
	for raw_a in active:
		var arc: Dictionary = raw_a as Dictionary
		var aid: String = str(arc["arc_id"])
		var fam: String = str(arc["family"])
		fam_counts[fam] = int(fam_counts.get(fam, 0)) + 1
		var roles: Dictionary = arc["roles"] as Dictionary
		var la: String = str(roles["lead_a"])
		var lb: String = str(roles["lead_b"])
		assert_true(la != "" and lb != "" and la != lb, "arc %s has two distinct leads" % aid)
		assert_false(seen_actors.has(la), "lead_a %s is not double-booked across bootstrap arcs" % la)
		assert_false(seen_actors.has(lb), "lead_b %s is not double-booked across bootstrap arcs" % lb)
		seen_actors[la] = true
		seen_actors[lb] = true
		assert_eq(str(Dictionary(claims.get(la, {})).get("ref_id", "")), aid, "actor_claims binds lead_a to %s" % aid)
		assert_eq(str(Dictionary(claims.get(lb, {})).get("ref_id", "")), aid, "actor_claims binds lead_b to %s" % aid)
		assert_eq(str(Dictionary(db.peek_record("people", la).get("agent", {})).get("arc_id", "")), aid, "lead_a agent.arc_id matches")
		assert_eq(str(Dictionary(db.peek_record("people", lb).get("agent", {})).get("arc_id", "")), aid, "lead_b agent.arc_id matches")

	assert_eq(fam_counts.size(), 8, "all 8 canonical arc families are populated at Y1200 bootstrap")
	for fid in ArcEngine.FAMILIES:
		assert_true(int(fam_counts.get(fid, 0)) >= 7, "family %s has balanced bootstrap share (>=7 of 60)" % fid)


func test_post_mass_closure_recovery_within_6_seasons_and_never_exceeds_80() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(320)

	var boot: Dictionary = ArcEngine.bootstrap_y1200(db, gd, 7103, 4800)
	assert_eq(int(boot["active_count"]), 60, "precondition: bootstrapped 60 active arcs")

	# Force-close 20 arcs (>= 18), dropping active from 60 to 40 (< 50, triggering warmup recovery cap 10).
	var arcs_rec: Dictionary = db.ensure_npc_arcs()
	var active: Array = arcs_rec.get("active", []) as Array
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
	var kept: Array = []
	for i in range(active.size()):
		var arc: Dictionary = active[i] as Dictionary
		if i < 20:
			var roles: Dictionary = arc["roles"] as Dictionary
			var la: String = str(roles["lead_a"])
			var lb: String = str(roles["lead_b"])
			claims.erase(la)
			claims.erase(lb)
			db.set_person_agent_raw(la, null, false)
			db.set_person_agent_raw(lb, null, false)
		else:
			kept.append(arc)
	arcs_rec["active"] = kept
	arcs_rec["actor_claims"] = claims
	db.put("world", arcs_rec)
	assert_eq(kept.size(), 40, "precondition: force-closed 20 arcs, dropping active to 40 (< 50)")

	var recovered_season: int = -1
	var peak_active: int = 0
	for step in range(1, 7):
		var abs_s: int = 4800 + step
		@warning_ignore("integer_division")
		var yr: int = abs_s / 4
		var sn: int = abs_s % 4
		var tr: Dictionary = ArcEngine.tick_season(db, gd, abs_s, 7103, {"year": yr, "season": sn, "player_id": ""})
		var cur_active: int = int(tr["active_count"])
		peak_active = maxi(peak_active, cur_active)
		assert_true(cur_active <= 80, "season %d active arcs (%d) never exceed arc_hard_max = 80" % [abs_s, cur_active])
		if recovered_season < 0 and cur_active >= 60:
			recovered_season = step

	assert_true(recovered_season > 0 and recovered_season <= 6, "active arcs recovered to >= 60 within <= 6 seasons (recovered at step %d)" % recovered_season)
	var final_active: int = Array(db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("active", [])).size()
	assert_true(final_active >= 60 and final_active <= 80, "post-recovery active count (%d) sits cleanly in [60, 80]" % final_active)
	assert_true(peak_active <= 80, "peak active arcs (%d) never exceeded 80" % peak_active)


func test_season_admitted_season_boundary_reset_between_tick_and_in_tick() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(80)

	# Between-tick seed_arc_for twice at abs_season = 4800.
	var r1: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7104, {"family": "blood_vendetta", "target_id": "p1", "secondary_id": "p2"})
	var r2: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7104, {"family": "prodigy_rivalry", "target_id": "p3", "secondary_id": "p4"})
	assert_ok(r1, "first between-tick seed at 4800 succeeded")
	assert_ok(r2, "second between-tick seed at 4800 succeeded")
	var rec_4800_pre: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	assert_eq(int(rec_4800_pre.get("season_admitted", -1)), 2, "two between-tick seeds set season_admitted == 2")
	assert_eq(int(rec_4800_pre.get("season_admitted_season", -1)), 4800, "season_admitted_season stamped to 4800")

	# Same-season tick_season(4800) must share the 4800 budget (no reset!) -> at most 10 - 2 = 8 organic seeds.
	var t_same: Dictionary = ArcEngine.tick_season(db, gd, 4800, 7104, {"year": 1200, "season": 0, "player_id": ""})
	var rec_4800_post: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	assert_true(int(t_same["seeded"]) <= 8, "same-season tick shares warmup budget (seeded <= 8, got %d)" % int(t_same["seeded"]))
	assert_eq(
		int(rec_4800_post.get("season_admitted", -1)),
		2 + int(t_same["seeded"]),
		"same-season tick accumulates onto existing season_admitted without resetting"
	)
	assert_eq(int(rec_4800_post.get("season_admitted_season", -1)), 4800, "season_admitted_season remains 4800")

	# Next-season between-tick seed_arc_for(4801) must reset season_admitted to 0 then increment to 1!
	var r3: Dictionary = ArcEngine.seed_arc_for(db, gd, 4801, 7104, {"family": "relic_scramble", "target_id": "p71", "secondary_id": "p72"})
	assert_ok(r3, "next-season between-tick seed at 4801 succeeded")
	var rec_4801: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	assert_eq(int(rec_4801.get("season_admitted", -1)), 1, "new season 4801 seed_arc_for resets season_admitted to 1")
	assert_eq(int(rec_4801.get("season_admitted_season", -1)), 4801, "season_admitted_season advances to 4801")

	# Next-season tick_season(4802) must reset season_admitted for 4802!
	var t_next: Dictionary = ArcEngine.tick_season(db, gd, 4802, 7104, {"year": 1200, "season": 2, "player_id": ""})
	var rec_4802: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	assert_eq(int(rec_4802.get("season_admitted_season", -1)), 4802, "next-season tick advances season_admitted_season to 4802")
	assert_eq(
		int(rec_4802.get("season_admitted", -1)),
		int(t_next["seeded"]),
		"next-season tick resets season_admitted before seeding 4802 arcs"
	)


# --- 3. Formula F Family Anti-Monotony & Formula G Stage Advance / Timeout ------------------------


func test_formula_f_family_seed_weight_anti_monotony() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_emergent_arcs().get("config", {}) as Dictionary
	var fam_unit := {"id": "prodigy_rivalry", "base_weight": 1.0, "target_share": 0.125}

	# Under-represented families boosted up to 2.0x cap.
	var w_zero: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.0, 1.0, cfg)
	var w_low: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.08, 1.0, cfg)
	var w_eq: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.125, 1.0, cfg)
	var w_high: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.20, 1.0, cfg)
	var w_dom: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.60, 1.0, cfg)
	var w_inelig: float = ArcEngine.compute_family_seed_weight(fam_unit, 0.0, 0.0, cfg)

	assert_near(w_zero, 2.0, 1e-6, "0% observed share clamps boost to exactly 2.0x")
	assert_near(w_low, 0.125 / 0.08, 1e-6, "under-represented family (8%) boosted proportionally (1.5625x)")
	assert_near(w_eq, 1.0, 1e-6, "target share (12.5%) yields neutral 1.0x multiplier")
	assert_near(w_high, 0.125 / 0.20, 1e-6, "over-represented family (20%) damped proportionally (0.625x)")
	assert_near(w_dom, 0.5, 1e-6, "heavily over-represented family (60%) clamps damping to exactly 0.5x")
	assert_near(w_inelig, 0.0, 1e-6, "eligible_mask == 0.0 returns 0.0")
	assert_true(w_zero >= w_low and w_low > w_eq and w_eq > w_high and w_high >= w_dom, "monotonic anti-monotony weight ordering")

	# Non-unit base_weight scales bounds cleanly.
	var fam_bv := {"id": "blood_vendetta", "base_weight": 1.3, "target_share": 0.125}
	assert_near(ArcEngine.compute_family_seed_weight(fam_bv, 0.0, 1.0, cfg), 2.6, 1e-6, "base_weight=1.3 max boost == 2.6 (2.0x)")
	assert_near(ArcEngine.compute_family_seed_weight(fam_bv, 0.9, 1.0, cfg), 0.65, 1e-6, "base_weight=1.3 min damp == 0.65 (0.5x)")


func test_formula_g_stage_advance_prob_and_12_season_timeout_cleanup() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_emergent_arcs().get("config", {}) as Dictionary

	# Pure Formula G evaluations across cooldown, precondition, urgency, cap, and timeout=12.
	var arc_s1 := {"stage": 1, "stage_entered_season": 4800, "next_eligible_season": 4802, "stage_max_seasons": 12}
	var g_early: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4801, true, cfg)
	assert_near(float(g_early["p_advance"]), 0.0, 1e-6, "before next_eligible_season -> p_advance == 0.0")
	assert_false(bool(g_early["timed_out"]), "not timed out at 1 season in stage")

	var g_nopre: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4802, false, cfg)
	assert_near(float(g_nopre["p_advance"]), 0.0, 1e-6, "precondition_met == false -> p_advance == 0.0")

	var g_due: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4802, true, cfg)
	assert_near(float(g_due["p_advance"]), 0.65, 1e-6, "stage 1 at +2 seasons: 0.45 + 0.10*2 = 0.65")
	assert_eq(int(g_due["seasons_in_stage"]), 2, "seasons_in_stage == 2")
	assert_false(bool(g_due["timed_out"]), "not timed out at 2 seasons")

	var g_cap: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4811, true, cfg)
	assert_near(float(g_cap["p_advance"]), 1.0, 1e-6, "stage 1 at +11 seasons clamps to advance_cap == 1.0")
	assert_false(bool(g_cap["timed_out"]), "11 seasons < stage_max_seasons(12) -> timed_out == false")

	var g_to: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4812, true, cfg)
	assert_true(bool(g_to["timed_out"]), "12 seasons >= stage_max_seasons(12) -> timed_out == true")

	# Live tick_season timeout cleanup releases actor_claims & clears agent.arc_id.
	var db: WorldDB = _build_synthetic_world(4)
	var seeded: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7105, {
		"family": "blood_vendetta",
		"target_id": "p1",
		"secondary_id": "p2",
	})
	assert_ok(seeded, "seeded arc for timeout verification")
	var arc_id: String = str(seeded["arc_id"])
	assert_true(WorldTicker.is_actor_claimed(db, "p1", 4800), "p1 claimed while active")
	assert_true(WorldTicker.is_actor_claimed(db, "p2", 4800), "p2 claimed while active")

	# Lock p3 & p4 so Phase 3 cannot organically seed them during the timeout tick.
	assert_true(WorldTicker.try_claim_actors(db, ["p3", "p4"], "scripted", "test_pad", 4900, 4800), "padded p3/p4")

	var tick_to: Dictionary = ArcEngine.tick_season(db, gd, 4816, 7105, {"year": 1204, "season": 0, "player_id": ""})
	assert_eq(int(tick_to["fallback"]), 1, "16-season timeout transitions arc to FALLBACK_RESOLVED")
	assert_eq(int(tick_to["active_count"]), 0, "timed-out arc removed from w_npc_arcs.active")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", 4816), "timeout released actor_claims for lead_a")
	assert_false(WorldTicker.is_actor_claimed(db, "p2", 4816), "timeout released actor_claims for lead_b")
	assert_eq(str(Dictionary(db.peek_record("people", "p1").get("agent", {})).get("arc_id", "")), "", "timeout cleared lead_a agent.arc_id")
	assert_eq(str(Dictionary(db.peek_record("people", "p2").get("agent", {})).get("arc_id", "")), "", "timeout cleared lead_b agent.arc_id")

	var found_timeout_ev: bool = false
	for raw_eid in Array(tick_to["event_ids"]):
		var ev: Dictionary = db.peek_record("events", str(raw_eid))
		if str(ev.get("type", "")) == "arc_fallback_resolved":
			var data: Dictionary = ev.get("data", {}) as Dictionary
			if str(data.get("arc_id", "")) == arc_id and str(data.get("fallback_reason", "")) == "timeout":
				found_timeout_ev = true
				break
	assert_true(found_timeout_ev, "logged arc_fallback_resolved chronicle event with fallback_reason == 'timeout'")


func test_seeded_to_aborted_on_claim_conflict_and_pair_cooldown_40() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(6)

	# Part A: Atomic actor_claims failure -> SEEDED -> ABORTED (zero chronicle, claims untouched).
	assert_true(WorldTicker.try_claim_actors(db, ["p2"], "scripted", "se_existing_lock", 4840, 4800), "pre-claimed p2 under scripted")
	var ev_count_before: int = db.count("events")
	var adm_before: int = int(db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("season_admitted", 0))

	var aborted: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7106, {
		"family": "blood_vendetta",
		"target_id": "p1",
		"secondary_id": "p2",
	})
	assert_false(bool(aborted.get("ok", true)), "seed_arc_for aborts when lead_b is already claimed")
	assert_eq(str(aborted.get("reason", "")), "actor_already_claimed", "abort reason == actor_already_claimed")
	assert_eq(db.count("events"), ev_count_before, "aborted seed emits ZERO chronicle events")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", 4800), "unclaimed lead_a remains unclaimed after abort")
	var p2_claim: Dictionary = Dictionary(db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("actor_claims", {})).get("p2", {}) as Dictionary
	assert_eq(str(p2_claim.get("owner", "")), "scripted", "existing scripted claim on p2 untouched")
	assert_eq(str(p2_claim.get("ref_id", "")), "se_existing_lock", "existing scripted ref_id on p2 untouched")
	assert_eq(int(db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("season_admitted", -1)), adm_before, "aborted seed does not increment season_admitted")

	# Direct atomic WorldTicker.try_claim_actors check on overlapping pair also rolls back completely.
	assert_false(WorldTicker.try_claim_actors(db, ["p1", "p2"], "arc", "arc_atomic_probe", 4820, 4800), "atomic try_claim_actors fails cleanly on conflict")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", 4800), "p1 stays completely unclaimed after failed atomic try_claim_actors")

	# Part B: pair_arc_cooldown_seasons = 40 blocks re-seeding until abs_season + 40.
	assert_true(WorldTicker.try_claim_actors(db, ["p1", "p5", "p6"], "scripted", "pad_pair", 4950, 4800), "padded p1/p5/p6")
	var r_seed: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7106, {
		"family": "prodigy_rivalry",
		"target_id": "p3",
		"secondary_id": "p4",
	})
	assert_ok(r_seed, "seeded (p3, p4) at 4800")

	# Force clean timeout at 4812 -> sets pair_cooldowns["p3|p4"] = 4812 + 40 = 4852.
	var t_close: Dictionary = ArcEngine.tick_season(db, gd, 4812, 7106, {"year": 1203, "season": 0, "player_id": ""})
	assert_eq(int(t_close["fallback"]), 1, "closed (p3, p4) via timeout at 4812")
	var pcds: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID).get("pair_cooldowns", {}) as Dictionary
	assert_eq(int(pcds.get("p3|p4", -1)), 4852, "pair_cooldowns stamped to 4812 + 40 == 4852")

	var ev_before_cd: int = db.count("events")
	for blocked_s in [4812, 4813, 4851]:
		var r_blk: Dictionary = ArcEngine.seed_arc_for(db, gd, blocked_s, 7106, {
			"family": "blood_vendetta",
			"target_id": "p3",
			"secondary_id": "p4",
		})
		assert_false(bool(r_blk.get("ok", true)), "re-seeding (p3, p4) at season %d blocked by 40-season cooldown" % blocked_s)
		assert_eq(str(r_blk.get("reason", "")), "pair_on_cooldown", "blocked reason == pair_on_cooldown at %d" % blocked_s)
	assert_eq(db.count("events"), ev_before_cd, "pair cooldown rejections emit ZERO chronicle events")

	var r_ok_after: Dictionary = ArcEngine.seed_arc_for(db, gd, 4852, 7106, {
		"family": "blood_vendetta",
		"target_id": "p3",
		"secondary_id": "p4",
	})
	assert_ok(r_ok_after, "re-seeding (p3, p4) succeeds cleanly once 40-season cooldown expires at 4852")


# --- 4. Role-Plausible Casting, Stage-4 Single-Step/WorldLedgers, Co-Location & Marriage Guard ----


static func _make_role_db() -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "71100", "start_year": 1200, "start_abs_season": 4800})
	db.put("world", {"id": "w_clock", "year": 1200, "season": 4800})
	db.ensure_npc_arcs()
	db.add("places", {"id": "l_0", "continent_id": 1, "name": "Thanh Van", "density": 1.5, "danger": 1})
	db.add("sects", {"id": "s_alpha", "name": "Thanh Van Tong", "status": "active", "marriage_policy": "open", "place_id": "l_0"})
	db.add("sects", {"id": "s_beta", "name": "Liet Hoa Mon", "status": "active", "marriage_policy": "open", "place_id": "l_0"})
	return db


static func _put_person(db: WorldDB, pid: String, extra: Dictionary = {}) -> void:
	var rec := {
		"id": pid,
		"name": "Tu Si %s" % pid,
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"gender": "male",
		"age": 28.0,
		"marital_status": "single",
		"location_id": "l_0",
		"sect_id": "",
		"sect_rank": "",
		"realm_index": 1,
		"stage": 0,
		"power": 200.0,
		"linh_thach": 200.0,
		"thien_phu": {"khi_van": 50},
	}
	for k in extra:
		rec[k] = extra[k]
	db.put("people", rec)


func test_role_plausible_casting_sect_schism_mentor_prodigy_and_vendetta() -> void:
	var gd: GameData = TestFixtures.game_data()

	# 1) sect_schism strictly requires same non-empty sect.
	var db_s1: WorldDB = _make_role_db()
	_put_person(db_s1, "p_a", {"sect_id": "s_alpha"})
	_put_person(db_s1, "p_b", {"sect_id": "s_beta"})
	_put_person(db_s1, "p_c", {"sect_id": ""})
	var sch_no_peer: Dictionary = ArcEngine.seed_arc_for(db_s1, gd, 4800, 7111, {"family": "sect_schism", "target_id": "p_a"})
	assert_false(bool(sch_no_peer.get("ok", true)), "sect_schism rejects when no same-sect peer exists")
	assert_eq(str(sch_no_peer.get("reason", "")), "no_partner_available", "sect_schism reason == no_partner_available")
	var sch_loose: Dictionary = ArcEngine.seed_arc_for(db_s1, gd, 4800, 7111, {"family": "sect_schism", "target_id": "p_c"})
	assert_false(bool(sch_loose.get("ok", true)), "sect_schism rejects unaffiliated target")

	var db_s2: WorldDB = _make_role_db()
	_put_person(db_s2, "p_a", {"sect_id": "s_alpha"})
	_put_person(db_s2, "p_b", {"sect_id": "s_beta"})
	_put_person(db_s2, "p_peer", {"sect_id": "s_alpha"})
	var sch_ok: Dictionary = ArcEngine.seed_arc_for(db_s2, gd, 4800, 7111, {"family": "sect_schism", "target_id": "p_a"})
	assert_ok(sch_ok, "sect_schism succeeds with same-sect peer")
	assert_eq(str(sch_ok["roles"]["lead_a"]), "p_a", "sect_schism lead_a == p_a")
	assert_eq(str(sch_ok["roles"]["lead_b"]), "p_peer", "sect_schism strictly casts same-sect peer p_peer")

	# 2) mentor_betrayal picks existing su_do tie first (orienting master -> disciple),
	#    or enforces senior -> junior (realm_a > realm_b or age_a >= age_b + 15).
	var db_m_sudo: WorldDB = _make_role_db()
	_put_person(db_m_sudo, "p_disc", {"realm_index": 1, "age": 24.0})
	_put_person(db_m_sudo, "p_master", {"realm_index": 3, "age": 95.0})
	for i in range(1, 6):
		_put_person(db_m_sudo, "p_other_%d" % i, {"realm_index": 2, "age": 60.0})
	db_m_sudo.add("ties", {
		"a": "p_master",
		"b": "p_disc",
		"pin": {"su_do": "p_master"},
		"feud": {},
		"debt": {},
		"soft": {},
	})
	var mb_sudo: Dictionary = ArcEngine.seed_arc_for(db_m_sudo, gd, 4800, 7112, {"family": "mentor_betrayal", "target_id": "p_disc"})
	assert_ok(mb_sudo, "mentor_betrayal picks existing su_do tie")
	assert_eq(str(mb_sudo["roles"]["lead_a"]), "p_master", "mentor_betrayal orients su_do master as lead_a")
	assert_eq(str(mb_sudo["roles"]["lead_b"]), "p_disc", "mentor_betrayal orients su_do disciple as lead_b")

	var db_m_eq: WorldDB = _make_role_db()
	_put_person(db_m_eq, "p_eq1", {"realm_index": 1, "age": 30.0})
	_put_person(db_m_eq, "p_eq2", {"realm_index": 1, "age": 38.0})
	var mb_eq_rej: Dictionary = ArcEngine.seed_arc_for(db_m_eq, gd, 4800, 7112, {"family": "mentor_betrayal", "target_id": "p_eq1"})
	assert_false(bool(mb_eq_rej.get("ok", true)), "mentor_betrayal rejects peers with equal realm and age gap < 15")

	var db_m_realm: WorldDB = _make_role_db()
	_put_person(db_m_realm, "p_jr", {"realm_index": 1, "age": 30.0})
	_put_person(db_m_realm, "p_sr", {"realm_index": 2, "age": 30.0})
	var mb_realm: Dictionary = ArcEngine.seed_arc_for(db_m_realm, gd, 4800, 7112, {"family": "mentor_betrayal", "target_id": "p_jr"})
	assert_ok(mb_realm, "mentor_betrayal succeeds via realm seniority")
	assert_eq(str(mb_realm["roles"]["lead_a"]), "p_sr", "higher-realm actor swapped to lead_a (senior)")
	assert_eq(str(mb_realm["roles"]["lead_b"]), "p_jr", "lower-realm actor placed as lead_b (junior)")

	var db_m_age: WorldDB = _make_role_db()
	_put_person(db_m_age, "p_young", {"realm_index": 1, "age": 22.0})
	_put_person(db_m_age, "p_elder", {"realm_index": 1, "age": 40.0})
	var mb_age: Dictionary = ArcEngine.seed_arc_for(db_m_age, gd, 4800, 7112, {"family": "mentor_betrayal", "target_id": "p_young"})
	assert_ok(mb_age, "mentor_betrayal succeeds via same-realm age gap >= 15")
	assert_eq(str(mb_age["roles"]["lead_a"]), "p_elder", "elder (age_a >= age_b + 15) swapped to lead_a")
	assert_eq(str(mb_age["roles"]["lead_b"]), "p_young", "younger peer placed as lead_b")

	# 3) prodigy_rivalry strictly enforces |Δrealm| <= 1.
	var db_pr_rej: WorldDB = _make_role_db()
	_put_person(db_pr_rej, "p_r0", {"realm_index": 0, "age": 22.0})
	_put_person(db_pr_rej, "p_r2", {"realm_index": 2, "age": 24.0})
	_put_person(db_pr_rej, "p_r3", {"realm_index": 3, "age": 26.0})
	var pr_rej: Dictionary = ArcEngine.seed_arc_for(db_pr_rej, gd, 4800, 7113, {"family": "prodigy_rivalry", "target_id": "p_r0"})
	assert_false(bool(pr_rej.get("ok", true)), "prodigy_rivalry rejects when all peers have |Δrealm| > 1")

	var db_pr_ok: WorldDB = _make_role_db()
	_put_person(db_pr_ok, "p_r0", {"realm_index": 0, "age": 22.0})
	_put_person(db_pr_ok, "p_r3", {"realm_index": 3, "age": 24.0})
	_put_person(db_pr_ok, "p_r1", {"realm_index": 1, "age": 24.0})
	var pr_ok: Dictionary = ArcEngine.seed_arc_for(db_pr_ok, gd, 4800, 7113, {"family": "prodigy_rivalry", "target_id": "p_r0"})
	assert_ok(pr_ok, "prodigy_rivalry succeeds with |Δrealm| <= 1 peer")
	assert_eq(str(pr_ok["roles"]["lead_b"]), "p_r1", "prodigy_rivalry strictly picks p_r1 (|Δrealm| == 1)")

	# 4) blood_vendetta prefers existing hostile ties over peaceful peers.
	var db_bv: WorldDB = _make_role_db()
	_put_person(db_bv, "p_v0", {"realm_index": 1, "age": 30.0})
	for i in range(1, 13):
		_put_person(db_bv, "p_peace_%02d" % i, {"realm_index": 1, "age": 30.0})
	_put_person(db_bv, "p_foe", {"realm_index": 1, "age": 30.0})
	db_bv.add("ties", {
		"a": "p_v0",
		"b": "p_foe",
		"pin": {},
		"feud": {"cause": "duel_kill"},
		"debt": {},
		"soft": {"kind": "enmity", "s": 60.0},
	})
	var bv_ok: Dictionary = ArcEngine.seed_arc_for(db_bv, gd, 4800, 7114, {"family": "blood_vendetta", "target_id": "p_v0"})
	assert_ok(bv_ok, "blood_vendetta succeeds")
	assert_eq(str(bv_ok["roles"]["lead_b"]), "p_foe", "blood_vendetta prefers existing hostile-tie partner p_foe")


func test_stage4_single_step_resolution_world_ledgers_and_climax_imminent() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 20, 10, 12)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	track_session(s)
	assert_ok(s.new_game_with_world(7115, {}, TestFixtures.cached_world(7115, gd), "observer"), "observer session init")

	# Clear bootstrap arcs cleanly so our Stage-3 -> Stage-4 arc is isolated.
	var arcs_init: Dictionary = s.db.ensure_npc_arcs()
	for raw_a in Array(arcs_init.get("active", [])):
		if raw_a is Dictionary:
			var roles_i: Dictionary = (raw_a as Dictionary).get("roles", {}) as Dictionary
			for raw_pid in roles_i.values():
				s.db.set_person_agent_raw(str(raw_pid), null, false)
	arcs_init["active"] = []
	arcs_init["actor_claims"] = {}
	arcs_init["season_admitted"] = 0
	arcs_init["season_admitted_season"] = -1
	s.db.put("world", arcs_init)

	var pair: Array[String] = []
	for p in s.db.living():
		if not bool(p.get("is_beast", false)) and not bool(p.get("is_player", false)):
			pair.append(str(p.get("id", "")))
			if pair.size() == 2:
				break
	assert_eq(pair.size(), 2, "found 2 living cultivators for Stage-4 test")
	var la: String = pair[0]
	var lb: String = pair[1]
	var pl_id: String = str(s.db.peek_record("people", la).get("location_id", ""))
	assert_true(pl_id != "", "valid location_id for co-location")

	var pb_loc: Dictionary = s.db.get_record("people", lb)
	pb_loc["location_id"] = pl_id
	s.db.put("people", pb_loc)

	var cur_abs: int = s.season_index()
	var seeded: Dictionary = ArcEngine.seed_arc_for(s.db, s.gd, cur_abs, s.seed_value, {
		"family": "prodigy_rivalry",
		"target_id": la,
		"secondary_id": lb,
		"place_id": pl_id,
	})
	assert_ok(seeded, "seeded prodigy_rivalry arc")
	var arc_id: String = str(seeded["arc_id"])
	var variant_id: String = str(seeded["variant_id"])

	# Look up canonical Stage-4 headline_key for this variant.
	var s4_headline_key: String = ""
	for raw_f in Array(s.gd.npc_emergent_arcs().get("families", [])):
		if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")) == "prodigy_rivalry":
			for raw_v in Array((raw_f as Dictionary).get("variants", [])):
				if raw_v is Dictionary and str((raw_v as Dictionary).get("id", "")) == variant_id:
					for raw_st in Array((raw_v as Dictionary).get("stages", [])):
						if raw_st is Dictionary and int((raw_st as Dictionary).get("stage", 0)) == 4:
							s4_headline_key = str((raw_st as Dictionary).get("headline_key", ""))
							break
	assert_true(s4_headline_key != "", "located Stage-4 headline_key for %s" % variant_id)

	# Verify GameQuery.active_arcs() reports climax_imminent == (stage == 3) across stages 1, 2, 3.
	for check_stage in [1, 2, 3]:
		var arcs_st: Dictionary = s.db.ensure_npc_arcs()
		for raw_a in Array(arcs_st.get("active", [])):
			if raw_a is Dictionary and str((raw_a as Dictionary).get("arc_id", "")) == arc_id:
				var ad: Dictionary = raw_a as Dictionary
				ad["stage"] = check_stage
				ad["stage_entered_season"] = cur_abs - 10
				ad["next_eligible_season"] = cur_abs
		s.db.put("world", arcs_st)
		s._bump_state_revision()

		var view: Dictionary = GameQuery.active_arcs(s, {"page_size": 80})
		var found_row: Dictionary = {}
		for raw_r in Array(view.get("rows", [])):
			if raw_r is Dictionary and str((raw_r as Dictionary).get("arc_id", "")) == arc_id:
				found_row = raw_r as Dictionary
				break
		assert_false(found_row.is_empty(), "active_arcs contains %s at stage %d" % [arc_id, check_stage])
		assert_eq(int(found_row.get("stage", 0)), check_stage, "active_arcs stage == %d" % check_stage)
		assert_eq(
			bool(found_row.get("climax_imminent", false)),
			check_stage == 3,
			"climax_imminent strictly equals (stage == 3) at stage %d" % check_stage
		)

	# Cap seasonal admissions so Phase 3 cannot add noise, and ensure both leads have no active travel.
	for lpid in [la, lb]:
		var ag_rec: Dictionary = s.db.peek_record("people", lpid).get("agent", {}) as Dictionary
		if ag_rec.has("travel"):
			var ag_clean: Dictionary = ag_rec.duplicate(true)
			ag_clean.erase("travel")
			s.db.set_person_agent_raw(lpid, ag_clean, false)
	var arcs_pre4: Dictionary = s.db.ensure_npc_arcs()
	arcs_pre4["season_admitted"] = 10
	arcs_pre4["season_admitted_season"] = cur_abs
	s.db.put("world", arcs_pre4)

	# Single tick from Stage 3 -> Stage 4 MUST resolve directly into RESOLVED (zero Stage-4 limbo!).
	var tr: Dictionary = ArcEngine.tick_season(s.db, s.gd, cur_abs, s.seed_value, {
		"year": s.year,
		"season": s.season,
		"player_id": "",
		"ticker": s.ticker,
	})
	assert_eq(int(tr["resolved"]), 1, "Stage 3 -> Stage 4 resolves directly in 1 step")
	assert_eq(int(tr["active_count"]), 0, "resolved arc removed immediately from w_npc_arcs.active")
	assert_false(WorldTicker.is_actor_claimed(s.db, la, cur_abs), "lead_a claim released on Stage-4 RESOLVED")
	assert_false(WorldTicker.is_actor_claimed(s.db, lb, cur_abs), "lead_b claim released on Stage-4 RESOLVED")
	assert_true(
		Array(s.db.npc_arcs().get("recent_closed_ids", [])).has(arc_id),
		"resolved arc_id recorded in recent_closed_ids"
	)

	# Verify strictly ONE Stage-4 climax event & zero duplicate s4_headline_key.
	var s4_ev_count: int = 0
	var s4_hk_count: int = 0
	for raw_ev in s.db.all("events"):
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		var d: Dictionary = ev.get("data", {}) as Dictionary
		if str(d.get("arc_id", "")) != arc_id:
			continue
		if int(d.get("stage", 0)) == 4:
			s4_ev_count += 1
		if str(d.get("text_key", "")) == s4_headline_key:
			s4_hk_count += 1
	assert_eq(s4_ev_count, 1, "exactly ONE Stage-4 climax event logged")
	assert_eq(s4_hk_count, 1, "zero duplicate s4_headline_key logged")

	# Verify WorldLedgers recorded the resolved arc entry.
	var ledgers: Dictionary = s.db.peek_record("world", "w_world_ledgers")
	var expected_src: String = "npc_arc:" + arc_id
	var found_ledger_era: bool = false
	for raw_era in Array(ledgers.get("eras", [])):
		if raw_era is Dictionary:
			var era: Dictionary = raw_era as Dictionary
			if str(era.get("source_id", "")) == expected_src and str(era.get("kind", "")) == "arc_resolved":
				assert_eq(str(era.get("era_id", "")), arc_id, "WorldLedgers era_id matches arc_id")
				found_ledger_era = true
				break
	assert_true(found_ledger_era, "Stage-4 resolution recorded entry in WorldLedgers (%s)" % expected_src)

	# Subsequent tick emits ZERO extra events for the already-resolved arc.
	var arcs_next: Dictionary = s.db.ensure_npc_arcs()
	arcs_next["season_admitted"] = 10
	arcs_next["season_admitted_season"] = cur_abs + 1
	s.db.put("world", arcs_next)
	var tr_after: Dictionary = ArcEngine.tick_season(s.db, s.gd, cur_abs + 1, s.seed_value, {
		"year": s.year,
		"season": (s.season + 1) % 4,
		"player_id": "",
		"ticker": s.ticker,
	})
	for raw_eid in Array(tr_after.get("event_ids", [])):
		var ev_a: Dictionary = s.db.peek_record("events", str(raw_eid))
		assert_true(
			str(Dictionary(ev_a.get("data", {})).get("arc_id", "")) != arc_id,
			"zero duplicate Stage-4 events on subsequent season"
		)


func test_forbidden_bond_v3_s2_has_no_break_tie_effect() -> void:
	var gd: GameData = TestFixtures.game_data()
	var doc: Dictionary = gd.npc_emergent_arcs()
	var found_s2: Dictionary = {}
	for raw_f in Array(doc.get("families", [])):
		if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")) == "forbidden_bond":
			for raw_v in Array((raw_f as Dictionary).get("variants", [])):
				if raw_v is Dictionary and str((raw_v as Dictionary).get("id", "")) == "forbidden_bond_v3":
					for raw_st in Array((raw_v as Dictionary).get("stages", [])):
						if raw_st is Dictionary and str((raw_st as Dictionary).get("id", "")) == "forbidden_bond_v3_s2":
							found_s2 = raw_st as Dictionary
							break
	assert_false(found_s2.is_empty(), "found forbidden_bond_v3_s2 stage definition")
	assert_true(
		str(found_s2.get("tie_effect", "")).strip_edges().to_lower() != "break_tie",
		"forbidden_bond_v3_s2 must NOT trigger break_tie lover betrayal"
	)


func test_strict_colocation_blocks_apart_beats_and_syncs_place_on_meeting() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(4)
	# Lock p3 & p4 so Phase 3 cannot seed unrelated arcs.
	assert_true(WorldTicker.try_claim_actors(db, ["p3", "p4"], "scripted", "pad_coloc", 5200, 4800), "locked p3/p4")

	var p1_r: Dictionary = db.get_record("people", "p1")
	var p2_r: Dictionary = db.get_record("people", "p2")
	p1_r["location_id"] = "l_0"
	p2_r["location_id"] = "l_1"
	db.put("people", p1_r)
	db.put("people", p2_r)

	var seeded: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7116, {
		"family": "blood_vendetta",
		"target_id": "p1",
		"secondary_id": "p2",
		"place_id": "l_0",
	})
	assert_ok(seeded, "seeded arc for strict co-location test")
	var arc_id: String = str(seeded["arc_id"])

	# Across Stages 1->2, 2->3, and 3->4: while leads remain at different places (l_0 vs l_1),
	# even with p_advance == 1.0 (9 seasons in stage, below v2 season-10 soft-pivot), strictly ZERO apart beats advance!
	var apart_beats: int = 0
	for stg in [1, 2, 3]:
		var abs_t: int = 4810 + stg
		for lpid in ["p1", "p2"]:
			var lr: Dictionary = db.get_record("people", lpid)
			lr["location_id"] = "l_0" if lpid == "p1" else "l_1"
			if lr.get("agent", null) is Dictionary:
				var ag_d: Dictionary = (lr["agent"] as Dictionary).duplicate(true)
				ag_d.erase("travel")
				lr["agent"] = ag_d
			db.put("people", lr)
		var arcs_rec: Dictionary = db.ensure_npc_arcs()
		for raw_a in Array(arcs_rec.get("active", [])):
			if raw_a is Dictionary and str((raw_a as Dictionary).get("arc_id", "")) == arc_id:
				var ad: Dictionary = raw_a as Dictionary
				ad["stage"] = stg
				ad["place_id"] = "l_0"
				ad["stage_entered_season"] = abs_t - 9
				ad["next_eligible_season"] = abs_t
		db.put("world", arcs_rec)

		@warning_ignore("integer_division")
		var tr_apart: Dictionary = ArcEngine.tick_season(db, gd, abs_t, 7116, {
			"year": abs_t / 4,
			"season": abs_t % 4,
			"player_id": "",
		})
		apart_beats += int(tr_apart["advanced"])
		assert_eq(int(tr_apart["advanced"]), 0, "stage %d->%d blocked while leads are apart" % [stg, stg + 1])
		assert_eq(int(tr_apart["resolved"]), 0, "stage %d->%d does not resolve while leads are apart" % [stg, stg + 1])
	assert_eq(apart_beats, 0, "strict co-location guarantees apart_beats == 0")

	# Co-locate BOTH leads at a meeting place l_2 (distinct from arc.place_id == l_0) with no travel.
	# Use Summer season (4821 % 4 == 1) so post-beat Spring relocation does not move the newly-synced locus.
	var abs_meet: int = 4821
	for lpid in ["p1", "p2"]:
		var lr: Dictionary = db.get_record("people", lpid)
		lr["location_id"] = "l_2"
		if lr.get("agent", null) is Dictionary:
			var ag_d: Dictionary = (lr["agent"] as Dictionary).duplicate(true)
			ag_d.erase("travel")
			lr["agent"] = ag_d
		db.put("people", lr)
	var arcs_meet: Dictionary = db.ensure_npc_arcs()
	for raw_a in Array(arcs_meet.get("active", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("arc_id", "")) == arc_id:
			var ad: Dictionary = raw_a as Dictionary
			ad["stage"] = 1
			ad["place_id"] = "l_0"
			ad["stage_entered_season"] = abs_meet - 10
			ad["next_eligible_season"] = abs_meet
	db.put("world", arcs_meet)

	var tr_meet: Dictionary = ArcEngine.tick_season(db, gd, abs_meet, 7116, {
		"year": 1205,
		"season": 1,
		"player_id": "",
	})
	assert_eq(int(tr_meet["advanced"]), 1, "co-located leads advance cleanly from stage 1 to 2")
	var active_after: Array = Array(db.npc_arcs().get("active", []))
	assert_eq(active_after.size(), 1, "arc remains active at stage 2")
	var updated_arc: Dictionary = active_after[0] as Dictionary
	assert_eq(int(updated_arc.get("stage", 0)), 2, "arc advanced to stage 2")
	assert_eq(
		str(updated_arc.get("place_id", "")),
		"l_2",
		"arc.place_id synced to true co-location meeting place l_2"
	)
	var last_eid: String = str(updated_arc.get("last_event_id", ""))
	assert_true(last_eid != "", "stage advance logged event")
	var ev_meet: Dictionary = db.peek_record("events", last_eid)
	assert_eq(
		str(Dictionary(ev_meet.get("data", {})).get("place", "")),
		"l_2",
		"logged stage event data.place records true meeting place l_2"
	)
	assert_true(
		Array(ev_meet.get("places", [])).has("l_2"),
		"logged stage event places array includes true meeting place l_2"
	)


func test_procedural_marriages_skips_claimed_active_forbidden_bond_leads() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _make_role_db()
	_put_person(db, "p_fb_m", {"name": "Trần Phong", "gender": "male", "sect_id": "s_alpha", "age": 28.0, "realm_index": 1})
	_put_person(db, "p_fb_f", {"name": "Lý Tuyết", "gender": "female", "sect_id": "s_alpha", "age": 27.0, "realm_index": 1})
	_put_person(db, "p_free_m", {"name": "Chu Minh", "gender": "male", "sect_id": "s_alpha", "age": 29.0, "realm_index": 1})
	_put_person(db, "p_free_f", {"name": "Vương Lan", "gender": "female", "sect_id": "s_alpha", "age": 26.0, "realm_index": 1})

	var fb: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 7117, {
		"family": "forbidden_bond",
		"target_id": "p_fb_m",
		"secondary_id": "p_fb_f",
	})
	assert_ok(fb, "seeded active forbidden_bond on (p_fb_m, p_fb_f)")
	assert_true(WorldTicker.is_actor_claimed(db, "p_fb_m", 4800), "p_fb_m claimed by forbidden_bond")
	assert_true(WorldTicker.is_actor_claimed(db, "p_fb_f", 4800), "p_fb_f claimed by forbidden_bond")

	var demo := Demographics.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	var married_evs: Array = demo.tick_procedural_marriages(1200, 0, "7117", null, 4)
	assert_eq(married_evs.size(), 1, "only the 1 unclaimed eligible pair marries")
	assert_eq(Ties.dao_lu_of(db, "p_fb_m"), "", "claimed forbidden_bond lead_a skipped by tick_procedural_marriages")
	assert_eq(Ties.dao_lu_of(db, "p_fb_f"), "", "claimed forbidden_bond lead_b skipped by tick_procedural_marriages")
	assert_eq(str(db.peek_record("people", "p_fb_m").get("marital_status", "")), "single", "p_fb_m remains single")
	assert_eq(str(db.peek_record("people", "p_fb_f").get("marital_status", "")), "single", "p_fb_f remains single")
	assert_eq(Ties.dao_lu_of(db, "p_free_m"), "p_free_f", "unclaimed control pair married cleanly")
	assert_eq(str(db.peek_record("people", "p_free_m").get("marital_status", "")), "married", "control p_free_m married")


func test_stage1_colocation_defers_beat_and_tie_until_leads_meet() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_synthetic_world(2)

	# Configure p1 and p2 at distinct places (l_0 vs l_1), eligible across all 8 arc families
	# (opposite gender, single, same open sect, |Δrealm| == 1, age gap >= 15, realm >= 1).
	var p1_r: Dictionary = db.get_record("people", "p1")
	p1_r["location_id"] = "l_0"
	p1_r["gender"] = "male"
	p1_r["age"] = 24.0
	p1_r["realm_index"] = 1
	p1_r["sect_id"] = "s_alpha"
	p1_r["marital_status"] = "single"
	db.put("people", p1_r)

	var p2_r: Dictionary = db.get_record("people", "p2")
	p2_r["location_id"] = "l_1"
	p2_r["gender"] = "female"
	p2_r["age"] = 42.0
	p2_r["realm_index"] = 2
	p2_r["sect_id"] = "s_alpha"
	p2_r["marital_status"] = "single"
	db.put("people", p2_r)

	assert_eq(db.count("events"), 0, "precondition: zero chronicle events before organic seed")
	assert_true(Array(db.peek_record("world", TieTick.QUEUE).get("items", [])).is_empty(), "precondition: tie queue empty")

	# Tick 1 (Summer): organic in-tick arc seeds while p1 and p2 are apart -> stage1_pending == true,
	# ZERO apart Stage-1 events logged, ZERO premature ties queued.
	var tr_seed: Dictionary = ArcEngine.tick_season(db, gd, 4801, 7120, {
		"year": 1200,
		"season": 1,
		"player_id": "",
	})
	assert_eq(int(tr_seed["seeded"]), 1, "organic in-tick arc seeded cleanly")
	assert_eq(int(tr_seed["active_count"]), 1, "1 active arc after organic seed")
	var active_1: Array = Array(db.npc_arcs().get("active", []))
	assert_eq(active_1.size(), 1, "w_npc_arcs.active holds 1 arc")
	var arc_1: Dictionary = active_1[0] as Dictionary
	var arc_id: String = str(arc_1.get("arc_id", ""))
	assert_eq(int(arc_1.get("stage", 0)), 1, "newly seeded arc starts at stage 1")
	assert_true(bool(arc_1.get("stage1_pending", false)), "apart leads set stage1_pending == true")
	assert_eq(str(arc_1.get("last_event_id", "")), "", "deferred Stage-1 arc has empty last_event_id")
	assert_eq(db.count("events"), 0, "ZERO apart Stage-1 chronicle events logged while leads are apart")
	assert_true(Array(tr_seed.get("event_ids", [])).is_empty(), "tick returned ZERO event_ids while Stage-1 is deferred")
	assert_true(Array(db.peek_record("world", TieTick.QUEUE).get("items", [])).is_empty(), "ZERO premature ties queued while leads are apart")

	# Tick 2 while still apart: Stage-1 stays pending with ZERO apart events and ZERO premature ties.
	var tr_still_apart: Dictionary = ArcEngine.tick_season(db, gd, 4802, 7120, {
		"year": 1200,
		"season": 2,
		"player_id": "",
	})
	assert_eq(int(tr_still_apart["advanced"]), 0, "still-apart arc does not advance")
	assert_eq(db.count("events"), 0, "still ZERO apart Stage-1 events logged on subsequent apart tick")
	assert_true(Array(db.peek_record("world", TieTick.QUEUE).get("items", [])).is_empty(), "still ZERO premature ties while apart")

	# Co-locate BOTH leads settled at l_2 (distinct from initial l_0/l_1) and clear any travel.
	for lpid in ["p1", "p2"]:
		var lr: Dictionary = db.get_record("people", lpid)
		lr["location_id"] = "l_2"
		if lr.get("agent", null) is Dictionary:
			var ag_d: Dictionary = (lr["agent"] as Dictionary).duplicate(true)
			ag_d.erase("travel")
			lr["agent"] = ag_d
		db.put("people", lr)

	# Tick 3 (Winter): leads meet at l_2 -> stage1_pending clears, arc.place_id syncs to l_2,
	# Stage-1 event logs truthfully at l_2, stage_entered_season resets (seasons_in_stage == 0), and tie queues!
	var tr_meet: Dictionary = ArcEngine.tick_season(db, gd, 4803, 7120, {
		"year": 1200,
		"season": 3,
		"player_id": "",
	})
	var active_2: Array = Array(db.npc_arcs().get("active", []))
	assert_eq(active_2.size(), 1, "arc remains active after deferred Stage-1 beat fires")
	var arc_2: Dictionary = active_2[0] as Dictionary
	assert_eq(str(arc_2.get("arc_id", "")), arc_id, "same arc_id preserved")
	assert_eq(int(arc_2.get("stage", 0)), 1, "arc stays at Stage 1 after firing deferred Stage-1 beat")
	assert_false(bool(arc_2.get("stage1_pending", false)), "stage1_pending cleared once leads co-locate")
	assert_eq(str(arc_2.get("place_id", "")), "l_2", "arc.place_id synced to meeting place l_2")
	assert_eq(int(arc_2.get("stage_entered_season", -1)), 4803, "stage_entered_season reset to meeting season (seasons_in_stage == 0)")
	assert_true(int(arc_2.get("next_eligible_season", -1)) > 4803, "next_eligible_season set after Stage-1 cooldown")

	var s1_eid: String = str(arc_2.get("last_event_id", ""))
	assert_true(s1_eid != "", "Stage-1 beat logged chronicle event upon co-location")
	assert_true(Array(tr_meet.get("event_ids", [])).has(s1_eid), "tick returned newly logged Stage-1 event_id")
	var ev_s1: Dictionary = db.peek_record("events", s1_eid)
	assert_eq(str(ev_s1.get("type", "")), "arc_stage_advance", "deferred Stage-1 logged arc_stage_advance")
	var ev_data: Dictionary = ev_s1.get("data", {}) as Dictionary
	assert_eq(int(ev_data.get("stage", 0)), 1, "logged event stage == 1")
	assert_eq(str(ev_data.get("place", "")), "l_2", "Stage-1 event data.place == l_2")
	assert_true(Array(ev_s1.get("places", [])).has("l_2"), "Stage-1 event places includes l_2")

	var queued_ties: Array = Array(db.peek_record("world", TieTick.QUEUE).get("items", []))
	assert_eq(queued_ties.size(), 1, "Stage-1 tie effect queued strictly once upon co-location")
	var tie_item: Dictionary = queued_ties[0] as Dictionary
	assert_eq(str(Dictionary(tie_item.get("cause", {})).get("event", "")), s1_eid, "queued Stage-1 tie links to Stage-1 event_id")


func test_causal_ripple_deferred_when_at_hard_max_and_seeded_when_slot_opens() -> void:
	var gd: GameData = TestFixtures.game_data()
	var cfg: Dictionary = gd.npc_emergent_arcs().get("config", {}) as Dictionary
	var hard_max: int = maxi(1, int(cfg.get("arc_hard_max", 80)))
	var db: WorldDB = _build_synthetic_world(hard_max * 2 + 10)

	# Fill w_npc_arcs.active to exact arc_hard_max using p1..p{2*hard_max}, keeping p{2*hard_max+1}.. free.
	var arcs_rec: Dictionary = db.ensure_npc_arcs()
	var active: Array = []
	var claims: Dictionary = {}
	for i in range(hard_max):
		var aid: String = "arc_%06d" % (i + 1)
		var la: String = "p%d" % (i * 2 + 1)
		var lb: String = "p%d" % (i * 2 + 2)
		claims[la] = {"owner": "arc", "ref_id": aid, "until_season": 4820}
		claims[lb] = {"owner": "arc", "ref_id": aid, "until_season": 4820}
		db.set_person_agent_raw(la, {"arc_id": aid, "state": "IN_ARC"}, false)
		db.set_person_agent_raw(lb, {"arc_id": aid, "state": "IN_ARC"}, false)
		active.append({
			"arc_id": aid,
			"family": "blood_vendetta",
			"variant_id": "blood_vendetta_v1",
			"stage": 1,
			"state": "STAGE_ACTIVE",
			"roles": {"lead_a": la, "lead_b": lb},
			"place_id": "l_0",
			"seeded_season": 4800,
			"stage_entered_season": 4800,
			"next_eligible_season": 4810,
			"stage_max_seasons": 12,
			"cause_ref": "test_pad",
			"last_event_id": "",
		})
	arcs_rec["active"] = active
	arcs_rec["actor_claims"] = claims
	arcs_rec["next_arc_seq"] = hard_max + 1
	arcs_rec["season_admitted"] = 0
	arcs_rec["season_admitted_season"] = 4800
	db.put("world", arcs_rec)

	var rip_primary: String = "p%d" % (hard_max * 2 + 1)
	var tr_full: Dictionary = ArcEngine.tick_season(db, gd, 4801, 7121, {
		"year": 1200,
		"season": 1,
		"player_id": "",
		"pending_ripples": [{
			"family": "blood_vendetta",
			"primary_pid": rip_primary,
			"place_id": "l_0",
			"cause_ref": "ev_ripple_origin",
		}],
	})
	assert_eq(int(tr_full["seeded"]), 0, "at arc_hard_max, causal ripple cannot seed immediately")
	assert_eq(int(tr_full["active_count"]), hard_max, "active_count stays capped at arc_hard_max")

	var deferred_1: Array = Array(db.npc_arcs().get("deferred_ripples", []))
	assert_eq(deferred_1.size(), 1, "unconsumed causal ripple persisted in deferred_ripples (not dropped)")
	var def_entry: Dictionary = deferred_1[0] as Dictionary
	assert_eq(str(def_entry.get("family", "")), "blood_vendetta", "deferred ripple preserves family")
	assert_eq(str(def_entry.get("primary_pid", "")), rip_primary, "deferred ripple preserves primary_pid")
	assert_eq(str(def_entry.get("cause_ref", "")), "ev_ripple_origin", "deferred ripple preserves cause_ref")
	assert_eq(int(def_entry.get("queued_season", -1)), 4801, "deferred ripple stamps queued_season == 4801")

	# Inject one stale (> 8 seasons old) ripple ahead of the valid one, and free 1 slot (hard_max - 1).
	var arcs_open: Dictionary = db.ensure_npc_arcs()
	var active_open: Array = arcs_open["active"] as Array
	var removed_arc: Dictionary = active_open.pop_back() as Dictionary
	var rem_roles: Dictionary = removed_arc["roles"] as Dictionary
	var claims_open: Dictionary = arcs_open["actor_claims"] as Dictionary
	claims_open.erase(str(rem_roles["lead_a"]))
	claims_open.erase(str(rem_roles["lead_b"]))
	db.set_person_agent_raw(str(rem_roles["lead_a"]), null, false)
	db.set_person_agent_raw(str(rem_roles["lead_b"]), null, false)
	var def_with_expired: Array = [{
		"family": "prodigy_rivalry",
		"primary_pid": "p%d" % (hard_max * 2 + 2),
		"place_id": "l_0",
		"cause_ref": "ev_expired_ripple",
		"queued_season": 4790,
	}]
	def_with_expired.append_array(Array(arcs_open.get("deferred_ripples", [])))
	arcs_open["deferred_ripples"] = def_with_expired
	db.put("world", arcs_open)
	assert_eq(Array(db.npc_arcs().get("active", [])).size(), hard_max - 1, "precondition: 1 slot freed below arc_hard_max")

	var tr_open: Dictionary = ArcEngine.tick_season(db, gd, 4802, 7121, {
		"year": 1200,
		"season": 2,
		"player_id": "",
	})
	assert_eq(int(tr_open["seeded"]), 1, "freed slot below arc_hard_max pops and seeds the deferred causal ripple")
	assert_eq(int(tr_open["active_count"]), hard_max, "active_count returns cleanly to arc_hard_max")
	assert_true(Array(db.npc_arcs().get("deferred_ripples", [])).is_empty(), "deferred_ripples drained (expired entry pruned, valid entry seeded)")

	var found_ripple_arc: Dictionary = {}
	for raw_a in Array(db.npc_arcs().get("active", [])):
		if raw_a is Dictionary and str((raw_a as Dictionary).get("cause_ref", "")) == "ev_ripple_origin":
			found_ripple_arc = raw_a as Dictionary
			break
	assert_false(found_ripple_arc.is_empty(), "seeded deferred ripple arc present in w_npc_arcs.active")
	assert_eq(str(found_ripple_arc.get("family", "")), "blood_vendetta", "seeded ripple arc has matching family")
	assert_eq(str(Dictionary(found_ripple_arc.get("roles", {})).get("lead_a", "")), rip_primary, "seeded ripple arc binds original primary_pid")


## Regression (P1 Claude): When `reason == "actor_died"` on a `mentor_betrayal` arc where the
## disciple (`lead_b`) died and the master (`lead_a`) survived, `(actor, target)` MUST bind
## `(living master, fallen disciple)` — NEVER `"After {living master} fell, {dead disciple}..."`.
func test_mentor_betrayal_actor_died_binds_survivor_and_fallen_correctly() -> void:
	var db := WorldDB.new()
	db.put("places", {"id": "l_mb", "name": "Thanh Vân Phong", "region_id": "r1"})
	var master := {"id": "p_master", "name": "Sư Tôn Thanh Hư", "alive": true, "realm_index": 3, "location_id": "l_mb"}
	var disciple := {"id": "p_disciple", "name": "Đệ Tử Phản Đồ", "alive": false, "realm_index": 2, "location_id": "l_mb"}
	db.put("people", master)
	db.put("people", disciple)

	var eid: String = ArcEngine._log_arc_pivot_climax_event(
		db,
		db.table_view("people"),
		db.table_view("places"),
		1220,
		1,
		"arc_mb_1",
		"mentor_betrayal",
		{"id": "v1"},
		"actor_died",
		"p_master",
		"p_disciple",
		"p_master",
		"p_disciple",
		master,
		disciple,
		"l_mb",
		"ev_prev",
		"Mentor Betrayal",
		3
	)
	assert_true(eid != "", "pivot climax event logged")
	var ev: Dictionary = db.peek_record("events", eid)
	var data: Dictionary = ev.get("data", {}) as Dictionary
	assert_eq(str(data.get("actor_id", "")), "p_master", "actor_id is the living survivor (master)")
	assert_eq(str(data.get("target_id", "")), "p_disciple", "target_id is the fallen lead (disciple)")
	var txt: String = str(ev.get("text", ""))
	assert_true(txt.begins_with("After Đệ Tử Phản Đồ fell, Sư Tôn Thanh Hư"), "fallback text states fallen disciple first, living master as actor (got: %s)" % txt)
	var p_slots: Dictionary = (data.get("prose", {}) as Dictionary).get("slots", {}) as Dictionary
	assert_eq(str(p_slots.get("actor_id", "")), "p_master", "prose actor_id binds living survivor (master)")
	assert_eq(str(p_slots.get("target_id", "")), "p_disciple", "prose target_id binds fallen lead (disciple)")
