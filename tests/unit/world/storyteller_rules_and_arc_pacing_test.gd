extends DaoTestSuite
## Unit tests for Story S1.1: `world:w_storyteller_rules` (StorytellerRules clamping, presets,
## legacy defaults, bypass_caps, subsystem wiring) and Grand-Sim v2 Arc Pacing (`stage_cooldowns`,
## `base_advance`, `stage_max_seasons = 16`, Season-10 Soft-Pivot local resolution, `arc_tempo_mult`,
## Tier-0/1 `seasons_since_life_beat = 0` reset, and compact `{comp_id, slots}` prose payloads).

const ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const Agency := preload("res://src/gameplay/world/npc_agency_engine.gd")
const S2 := preload("res://src/gameplay/world/world_ticker_s2.gd")
const Demographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")


func after_test() -> void:
	WorldSimBackend.force_gdscript = false
	WorldSimBackend.evict_agency_cache(-1)
	StorytellerRules.clear_cache()
	Agency.evict_db_cache(-1)
	super.after_test()


func _build_arc_db() -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "81001", "start_year": 1200, "start_abs_season": 4800})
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
	for i in range(1, 5):
		db.add("people", {
			"id": "p%d" % i,
			"name": "Tu Si %d" % i,
			"alive": true,
			"is_beast": false,
			"is_player": false,
			"gender": "male" if (i % 2 == 0) else "female",
			"age": 30.0 + float(i * 4),
			"marital_status": "single",
			"location_id": "l_%d" % ((i - 1) % 2),
			"sect_id": "s_alpha",
			"sect_rank": "truong_lao",
			"realm_index": 2,
			"stage": 0,
			"power": 300.0 + float(i * 25),
			"linh_thach": 400.0,
			"npc_traits": {"personality": ["ambitious" if i % 2 == 1 else "cautious"]},
			"thien_phu": {"khi_van": 50},
		})
	return db


func test_storyteller_rules_clamping_nan_inf_and_bypass_caps() -> void:
	var gd: GameData = TestFixtures.game_data()

	# Low clamp: all dials below 0.5 clamp strictly to 0.5.
	var low_c: Dictionary = StorytellerRules.clamp_rules({
		"preset": "custom",
		"mortality_mult": -3.0,
		"breakthrough_mult": 0.0,
		"qi_mult": 0.1,
		"war_mult": 0.49,
		"arc_tempo_mult": 0.05,
		"crisis_freq_mult": -1.0,
		"bypass_caps": "false",
	}, gd)
	assert_eq(str(low_c["id"]), StorytellerRules.RECORD_ID, "canonical id == w_storyteller_rules")
	assert_near(float(low_c["mortality_mult"]), 0.5, 1e-6, "mortality_mult clamps low to 0.5")
	assert_near(float(low_c["breakthrough_mult"]), 0.5, 1e-6, "breakthrough_mult clamps low to 0.5")
	assert_near(float(low_c["qi_mult"]), 0.5, 1e-6, "qi_mult clamps low to 0.5")
	assert_near(float(low_c["war_mult"]), 0.5, 1e-6, "war_mult clamps low to 0.5")
	assert_near(float(low_c["arc_tempo_mult"]), 0.5, 1e-6, "arc_tempo_mult clamps low to 0.5")
	assert_near(float(low_c["crisis_freq_mult"]), 0.5, 1e-6, "crisis_freq_mult clamps low to 0.5")
	assert_false(bool(low_c["bypass_caps"]), "string 'false' coerces to false")

	# High clamp: [0.5, 2.0] for core 4 dials; [0.5, 2.5] for arc_tempo_mult and crisis_freq_mult.
	var high_c: Dictionary = StorytellerRules.clamp_rules({
		"preset": "cataclysmic_chaos",
		"mortality_mult": 5.0,
		"breakthrough_mult": 3.0,
		"qi_mult": 9.5,
		"war_mult": 2.01,
		"arc_tempo_mult": 4.0,
		"crisis_freq_mult": 10.0,
		"bypass_caps": 1,
	}, gd)
	assert_near(float(high_c["mortality_mult"]), 2.0, 1e-6, "mortality_mult clamps high to 2.0")
	assert_near(float(high_c["breakthrough_mult"]), 2.0, 1e-6, "breakthrough_mult clamps high to 2.0")
	assert_near(float(high_c["qi_mult"]), 2.0, 1e-6, "qi_mult clamps high to 2.0")
	assert_near(float(high_c["war_mult"]), 2.0, 1e-6, "war_mult clamps high to 2.0")
	assert_near(float(high_c["arc_tempo_mult"]), 2.5, 1e-6, "arc_tempo_mult clamps high to 2.5")
	assert_near(float(high_c["crisis_freq_mult"]), 2.5, 1e-6, "crisis_freq_mult clamps high to 2.5")
	assert_true(bool(high_c["bypass_caps"]), "int 1 coerces to bypass_caps == true")

	# Non-finite / garbage inputs fall back safely to 1.0 (never poison state with NaN/Inf).
	var bad_c: Dictionary = StorytellerRules.clamp_rules({
		"mortality_mult": NAN,
		"breakthrough_mult": INF,
		"qi_mult": -INF,
		"war_mult": "not_a_number",
		"arc_tempo_mult": null,
		"crisis_freq_mult": "2.25",
		"bypass_caps": "true",
	}, gd)
	assert_near(float(bad_c["mortality_mult"]), 1.0, 1e-6, "NAN falls back to 1.0")
	assert_near(float(bad_c["breakthrough_mult"]), 1.0, 1e-6, "INF falls back to 1.0")
	assert_near(float(bad_c["qi_mult"]), 1.0, 1e-6, "-INF falls back to 1.0")
	assert_near(float(bad_c["war_mult"]), 1.0, 1e-6, "garbage string falls back to 1.0")
	assert_near(float(bad_c["arc_tempo_mult"]), 1.0, 1e-6, "null falls back to 1.0")
	assert_near(float(bad_c["crisis_freq_mult"]), 2.25, 1e-6, "numeric string parses cleanly")
	assert_true(bool(bad_c["bypass_caps"]), "string 'true' coerces to true")


func test_storyteller_presets_from_observer_mode_json() -> void:
	var gd: GameData = TestFixtures.game_data()
	var obs: Dictionary = gd.observer_mode()
	assert_true(obs.has("storyteller_rules"), "observer_mode.json defines storyteller_rules")

	var names: PackedStringArray = StorytellerRules.preset_names(gd)
	for req in ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]:
		assert_true(names.has(req), "preset '%s' exposed in preset_names" % req)
		assert_true(StorytellerRules.has_preset(req, gd), "has_preset('%s') == true" % req)

	var p_std: Dictionary = StorytellerRules.preset_rules("standard", gd)
	var p_peace: Dictionary = StorytellerRules.preset_rules("peaceful_dao", gd)
	var p_turb: Dictionary = StorytellerRules.preset_rules("turbulent_jianghu", gd)
	var p_cat: Dictionary = StorytellerRules.preset_rules("cataclysmic_chaos", gd)

	assert_near(float(p_std["mortality_mult"]), 1.0, 1e-6, "standard mortality == 1.0")
	assert_near(float(p_peace["mortality_mult"]), 0.7, 1e-6, "peaceful_dao mortality == 0.7")
	assert_near(float(p_peace["war_mult"]), 0.5, 1e-6, "peaceful_dao war == 0.5")
	assert_near(float(p_peace["crisis_freq_mult"]), 0.5, 1e-6, "peaceful_dao crisis == 0.5")
	assert_near(float(p_peace["breakthrough_mult"]), 1.15, 1e-6, "peaceful_dao breakthrough == 1.15")
	assert_near(float(p_peace["qi_mult"]), 1.15, 1e-6, "peaceful_dao qi == 1.15")
	assert_near(float(p_peace["arc_tempo_mult"]), 0.85, 1e-6, "peaceful_dao arc_tempo == 0.85")

	assert_near(float(p_turb["mortality_mult"]), 1.25, 1e-6, "turbulent_jianghu mortality == 1.25")
	assert_near(float(p_turb["war_mult"]), 1.45, 1e-6, "turbulent_jianghu war == 1.45")
	assert_near(float(p_turb["arc_tempo_mult"]), 1.5, 1e-6, "turbulent_jianghu arc_tempo == 1.5")
	assert_near(float(p_turb["crisis_freq_mult"]), 1.45, 1e-6, "turbulent_jianghu crisis == 1.45")

	assert_near(float(p_cat["mortality_mult"]), 1.75, 1e-6, "cataclysmic_chaos mortality == 1.75")
	assert_near(float(p_cat["war_mult"]), 2.0, 1e-6, "cataclysmic_chaos war == 2.0")
	assert_near(float(p_cat["arc_tempo_mult"]), 2.2, 1e-6, "cataclysmic_chaos arc_tempo == 2.2")
	assert_near(float(p_cat["crisis_freq_mult"]), 2.4, 1e-6, "cataclysmic_chaos crisis == 2.4")
	assert_near(float(p_cat["breakthrough_mult"]), 1.35, 1e-6, "cataclysmic_chaos breakthrough == 1.35")
	assert_near(float(p_cat["qi_mult"]), 1.3, 1e-6, "cataclysmic_chaos qi == 1.3")

	# Strict intensity ordering across peaceful -> standard -> turbulent -> cataclysmic.
	for k in ["mortality_mult", "war_mult", "arc_tempo_mult", "crisis_freq_mult"]:
		assert_true(
			float(p_peace[k]) < float(p_std[k])
			and float(p_std[k]) < float(p_turb[k])
			and float(p_turb[k]) < float(p_cat[k]),
			"preset ordering holds for %s" % k
		)

	var db := WorldDB.new()
	var applied: Dictionary = StorytellerRules.apply_rules(db, {"preset": "cataclysmic_chaos", "bypass_caps": true}, gd)
	assert_eq(str(applied["preset"]), "cataclysmic_chaos", "apply_rules stores preset name")
	assert_near(StorytellerRules.mult(db, "arc_tempo_mult", gd), 2.2, 1e-6, "mult() reads stored arc_tempo_mult")
	assert_true(StorytellerRules.is_bypass_caps(db), "is_bypass_caps() reads stored bypass_caps")
	assert_false(StorytellerRules.is_default_multipliers(db), "non-1.0 rules report is_default_multipliers == false")


func test_legacy_save_defaults_and_ensure_default() -> void:
	var gd: GameData = TestFixtures.game_data()
	var legacy_db := WorldDB.new()
	assert_false(legacy_db.has_record("world", StorytellerRules.RECORD_ID), "precondition: legacy db lacks record")

	var rules: Dictionary = StorytellerRules.get_rules(legacy_db, gd)
	assert_false(legacy_db.has_record("world", StorytellerRules.RECORD_ID), "get_rules() is pure read (no mutation)")
	assert_eq(str(rules["preset"]), "standard", "legacy default preset == standard")
	assert_false(StorytellerRules.is_bypass_caps(legacy_db), "legacy default bypass_caps == false")
	assert_true(StorytellerRules.is_default_multipliers(legacy_db), "legacy default is_default_multipliers == true")
	for k in StorytellerRules.DIAL_KEYS:
		assert_near(float(rules[k]), 1.0, 1e-6, "legacy default %s == 1.0" % k)
		assert_near(StorytellerRules.mult(legacy_db, k, gd), 1.0, 1e-6, "legacy mult(%s) == 1.0" % k)

	# ensure_default creates the record cleanly and does not overwrite existing custom rules.
	var ensured: Dictionary = StorytellerRules.ensure_default(legacy_db, gd)
	assert_true(legacy_db.has_record("world", StorytellerRules.RECORD_ID), "ensure_default persists record")
	assert_eq(str(ensured["preset"]), "standard", "ensure_default writes standard preset")

	StorytellerRules.apply_rules(legacy_db, {"preset": "peaceful_dao"}, gd)
	var after_reensure: Dictionary = StorytellerRules.ensure_default(legacy_db, gd)
	assert_eq(str(after_reensure["preset"]), "peaceful_dao", "ensure_default preserves existing custom preset")
	assert_near(float(after_reensure["war_mult"]), 0.5, 1e-6, "ensure_default preserves existing war_mult")


func test_npc_agency_json_v2_pacing_and_milestone_knobs() -> void:
	var gd: GameData = TestFixtures.game_data()
	var ag: Dictionary = gd.npc_agency()
	assert_eq(Array(ag.get("stage_cooldowns", [])), [3, 4, 4, 3], "stage_cooldowns == [3, 4, 4, 3]")
	var ba: Array = Array(ag.get("base_advance", []))
	assert_eq(ba.size(), 4, "base_advance has 4 stage entries")
	assert_near(float(ba[0]), 0.30, 1e-6, "base_advance[0] == 0.30")
	assert_near(float(ba[1]), 0.30, 1e-6, "base_advance[1] == 0.30")
	assert_near(float(ba[2]), 0.28, 1e-6, "base_advance[2] == 0.28")
	assert_near(float(ba[3]), 0.45, 1e-6, "base_advance[3] == 0.45")
	assert_eq(int(ag.get("stage_max_seasons", 0)), 16, "stage_max_seasons == 16")
	assert_eq(int(ag.get("stage_soft_pivot_season", 0)), 10, "stage_soft_pivot_season == 10")

	# Lane P1-B memory & milestone tuning knobs.
	assert_eq(int(ag.get("max_npc_memories", 0)), 16, "max_npc_memories == 16")
	assert_eq(int(ag.get("trait_evolution_cooldown_seasons", 0)), 60, "trait_evolution_cooldown_seasons == 60")
	assert_eq(int(ag.get("milestone_lull_start_seasons", 0)), 12, "milestone_lull_start_seasons == 12")
	assert_eq(int(ag.get("milestone_lull_ceiling_seasons", 0)), 28, "milestone_lull_ceiling_seasons == 28")
	assert_eq(int(ag.get("milestone_dur_min", 0)), 3, "milestone_dur_min == 3")
	assert_eq(int(ag.get("milestone_dur_max", 0)), 6, "milestone_dur_max == 6")
	assert_eq(int(ag.get("max_forged_per_npc", 0)), 1, "max_forged_per_npc == 1")
	assert_eq(int(ag.get("max_dynamic_techniques_global", 0)), 128, "max_dynamic_techniques_global == 128")
	assert_near(float(ag.get("milestone_cult_bonus_cap", 0.0)), 0.08, 1e-6, "milestone_cult_bonus_cap == 0.08")


func test_arc_pacing_formula_g_tempo_scaling_and_cooldowns() -> void:
	var gd: GameData = TestFixtures.game_data()
	var ag_cfg: Dictionary = gd.npc_agency()

	# Formula G with v2 base_advance [0.30, 0.30, 0.28, 0.45], stage_soft_pivot_season = 10, stage_max_seasons = 16.
	var arc_s1 := {"stage": 1, "stage_entered_season": 4800, "next_eligible_season": 4803, "stage_max_seasons": 16}
	var g_cd: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4802, true, ag_cfg, 1.0)
	assert_near(float(g_cd["p_advance"]), 0.0, 1e-6, "blocked during 3-season Stage-1 cooldown")

	var g_std: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4803, true, ag_cfg, 1.0)
	assert_near(float(g_std["p_advance"]), 0.60, 1e-6, "Stage 1 at +3s: 0.30 + 0.10*3 = 0.60")
	assert_false(bool(g_std["should_soft_pivot"]), "should_soft_pivot == false when precondition met")
	assert_false(bool(g_std["timed_out"]), "not timed out at +3s")

	# arc_tempo_mult scaling (0.5x slows, 2.5x speeds up clamped strictly <= 0.95).
	var g_slow: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4803, true, ag_cfg, 0.5)
	var g_fast: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4803, true, ag_cfg, 2.5)
	assert_near(float(g_slow["p_advance"]), 0.30, 1e-6, "0.5x arc_tempo_mult scales 0.60 -> 0.30")
	assert_near(float(g_fast["p_advance"]), 0.95, 1e-6, "2.5x arc_tempo_mult clamps cleanly at 0.95")

	# Soft-pivot state transitions: seasons 9 (false) -> 10 (true) -> 15 (true) -> 16 (timed_out, soft_pivot false).
	var g_s9: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4809, false, ag_cfg, 1.0)
	var g_s10: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4810, false, ag_cfg, 1.0)
	var g_s15: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4815, false, ag_cfg, 1.0)
	var g_s16: Dictionary = ArcEngine.compute_stage_advance_prob(arc_s1, 4816, false, ag_cfg, 1.0)
	assert_false(bool(g_s9["should_soft_pivot"]), "season 9 apart does not trigger soft-pivot")
	assert_near(float(g_s9["p_advance"]), 0.0, 1e-6, "season 9 apart yields p_advance == 0.0")
	assert_true(bool(g_s10["should_soft_pivot"]), "season 10 apart triggers soft-pivot")
	assert_true(float(g_s10["p_advance"]) >= 0.95, "season 10 soft-pivot has high p_advance")
	assert_true(bool(g_s15["should_soft_pivot"]) and not bool(g_s15["timed_out"]), "season 15 still soft-pivots before 16")
	assert_true(bool(g_s16["timed_out"]) and not bool(g_s16["should_soft_pivot"]), "season 16 triggers hard timeout")

	# Live seeded arc gets stage_max_seasons == 16 and stage 1 cooldown == 3.
	var db: WorldDB = _build_arc_db()
	var seeded: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 8102, {
		"family": "blood_vendetta",
		"target_id": "p1",
		"secondary_id": "p2",
	})
	assert_ok(seeded, "seed_arc_for succeeded")
	var active: Array = Array(db.npc_arcs().get("active", []))
	assert_eq(active.size(), 1, "1 active arc seeded")
	var a0: Dictionary = active[0] as Dictionary
	assert_eq(int(a0.get("stage_max_seasons", 0)), 16, "seeded arc stamped with stage_max_seasons == 16")
	assert_eq(int(a0.get("next_eligible_season", 0)), 4803, "Stage 1 cooldown == 3 seasons (4800 + 3)")


func test_season_10_soft_pivot_prose_payloads_and_life_beat_reset() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_arc_db()
	assert_true(WorldTicker.try_claim_actors(db, ["p3", "p4"], "scripted", "pad_sp", 5200, 4800), "locked p3/p4")

	# Seed p1 (at l_0) and p2 (at l_1) apart; pre-populate high seasons_since_life_beat on both Tier-1 elders.
	for pid in ["p1", "p2"]:
		db.set_person_agent_raw(pid, {"state": "IDLE_CULTIVATING", "tier": 1, "sticky_tier": 1, "seasons_since_life_beat": 14}, false)

	var seeded: Dictionary = ArcEngine.seed_arc_for(db, gd, 4800, 8103, {
		"family": "blood_vendetta",
		"target_id": "p1",
		"secondary_id": "p2",
		"place_id": "l_0",
	})
	assert_ok(seeded, "seeded apart arc for soft-pivot & prose verification")
	var arc_id: String = str(seeded["arc_id"])
	var s1_eid: String = str(seeded["event_id"])
	assert_true(s1_eid != "", "Stage 1 event logged")

	# Verify Stage 1 compact `data["prose"]` payload matches Shared Prose Contract (`arc_stage`).
	var ev_s1: Dictionary = db.peek_record("events", s1_eid)
	var d_s1: Dictionary = ev_s1.get("data", {}) as Dictionary
	assert_true(d_s1.get("prose", null) is Dictionary, "Stage 1 event attaches compact data.prose")
	var prose_s1: Dictionary = d_s1["prose"] as Dictionary
	assert_eq(str(prose_s1.get("comp_id", "")), "arc_stage", "stage event comp_id == 'arc_stage'")
	var slots_s1: Dictionary = prose_s1.get("slots", {}) as Dictionary
	for req_k in ["family", "beat", "motive", "trait_tag", "place_id", "sect_id", "realm", "mem_kind", "actor", "target", "variant_idx"]:
		assert_true(slots_s1.has(req_k), "arc_stage prose.slots includes '%s'" % req_k)
	assert_eq(str(slots_s1["family"]), "blood_vendetta", "prose family matches")
	assert_eq(int(slots_s1["beat"]), 1, "prose beat == 1")
	assert_eq(str(slots_s1["motive"]), "vengeance", "blood_vendetta motive == vengeance")
	assert_eq(str(slots_s1["trait_tag"]), "ambitious", "lead_a trait_tag extracted from npc_traits")
	assert_eq(str(slots_s1["sect_id"]), "s_alpha", "sect_id propagated")
	assert_eq(int(slots_s1["realm"]), 2, "realm propagated")
	assert_true(str(d_s1.get("text_key", "")) != "", "legacy text_key preserved as fallback")

	# Set seasons_since_life_beat back to 11 to prove soft-pivot resets it to 0.
	for pid in ["p1", "p2"]:
		var ag_p: Dictionary = (db.peek_record("people", pid).get("agent", {}) as Dictionary).duplicate(true)
		ag_p["seasons_since_life_beat"] = 11
		ag_p.erase("travel")
		db.set_person_agent_raw(pid, ag_p, false)

	# Keep p1 at l_0, p2 at l_1; tick at season 4808 (8 seasons in stage < 10) -> must stay active.
	var tr_s8: Dictionary = ArcEngine.tick_season(db, gd, 4808, 8103, {"year": 1202, "season": 0, "player_id": ""})
	assert_eq(int(tr_s8["active_count"]), 1, "arc remains active at 8 seasons apart (< soft-pivot 10)")
	assert_eq(int(tr_s8.get("soft_pivots", 0)), 0, "zero soft-pivots before season 10")

	# Clear any newly launched travel so leads remain apart at season 4810 (seasons_in_stage == 10).
	for pid in ["p1", "p2"]:
		var ag_p2: Dictionary = (db.peek_record("people", pid).get("agent", {}) as Dictionary).duplicate(true)
		ag_p2.erase("travel")
		db.set_person_agent_raw(pid, ag_p2, false)

	var tr_s10: Dictionary = ArcEngine.tick_season(db, gd, 4810, 8103, {"year": 1202, "season": 2, "player_id": ""})
	assert_eq(int(tr_s10.get("soft_pivots", 0)), 1, "season-10 soft-pivot resolved stalled apart arc")
	assert_eq(int(tr_s10["active_count"]), 0, "soft-pivoted arc removed cleanly from active")
	assert_false(WorldTicker.is_actor_claimed(db, "p1", 4810), "soft-pivot released lead_a claim")
	assert_false(WorldTicker.is_actor_claimed(db, "p2", 4810), "soft-pivot released lead_b claim")

	# Verify seasons_since_life_beat reset to 0 on both Tier-1 leads!
	assert_eq(int(Dictionary(db.peek_record("people", "p1").get("agent", {})).get("seasons_since_life_beat", -1)), 0, "soft-pivot reset p1 seasons_since_life_beat == 0")
	assert_eq(int(Dictionary(db.peek_record("people", "p2").get("agent", {})).get("seasons_since_life_beat", -1)), 0, "soft-pivot reset p2 seasons_since_life_beat == 0")

	# Verify soft-pivot event metadata & Shared Prose Contract (`arc_fallback`).
	var found_sp: bool = false
	for raw_eid in Array(tr_s10["event_ids"]):
		var ev: Dictionary = db.peek_record("events", str(raw_eid))
		var dd: Dictionary = ev.get("data", {}) as Dictionary
		if str(dd.get("arc_id", "")) == arc_id and str(dd.get("fallback_reason", "")) == "soft_pivot":
			found_sp = true
			assert_true(bool(dd.get("soft_pivot", false)), "soft_pivot flag stamped")
			assert_eq(str(dd.get("place", "")), "l_0", "soft-pivot resolved at lead_a current location l_0")
			assert_true(str(dd.get("text_key", "")) != "", "soft-pivot keeps valid fallback text_key")
			var pr: Dictionary = dd.get("prose", {}) as Dictionary
			assert_eq(str(pr.get("comp_id", "")), "arc_fallback", "soft-pivot prose.comp_id == 'arc_fallback'")
			var sl: Dictionary = pr.get("slots", {}) as Dictionary
			for req_fk in ["family", "beat", "outcome", "place_id", "sect_id", "actor", "target"]:
				assert_true(sl.has(req_fk), "arc_fallback prose.slots includes '%s'" % req_fk)
			assert_eq(str(sl["outcome"]), "soft_pivot", "soft-pivot canonical prose outcome == 'soft_pivot'")
			assert_eq(str(dd.get("soft_pivot_outcome", "")), "soft_pivot_ambush", "blood_vendetta soft_pivot_outcome == soft_pivot_ambush")
			break
	assert_true(found_sp, "logged arc_fallback_resolved with fallback_reason == 'soft_pivot'")


func test_subsystem_wiring_and_1x_default_parity() -> void:
	var gd: GameData = TestFixtures.game_data()

	# 1. LandQi wiring: 1.0x is bit-identical to absent record; 0.5x lowers; 2.0x raises & lifts settled cap.
	var db_leg := WorldDB.new()
	var db_std := WorldDB.new()
	StorytellerRules.ensure_default(db_std, gd)
	var db_hi := WorldDB.new()
	StorytellerRules.apply_rules(db_hi, {"qi_mult": 2.0}, gd)
	var db_lo := WorldDB.new()
	StorytellerRules.apply_rules(db_lo, {"qi_mult": 0.5}, gd)
	var qi_settled := {"settled": true, "shares": {}}
	var place_rec := {"id": "l_q", "density": 1.5, "qi": qi_settled}

	var st_leg: Dictionary = LandQi.stacked_density(gd, null, qi_settled, 1.5, 0.0, 0.0, 0.0, db_leg, "l_q")
	var st_std: Dictionary = LandQi.stacked_density(gd, null, qi_settled, 1.5, 0.0, 0.0, 0.0, db_std, "l_q")
	var st_hi: Dictionary = LandQi.stacked_density(gd, null, qi_settled, 1.5, 0.0, 0.0, 0.0, db_hi, "l_q")
	var st_lo: Dictionary = LandQi.stacked_density(gd, null, qi_settled, 1.5, 0.0, 0.0, 0.0, db_lo, "l_q")
	assert_near(float(st_std["total"]), float(st_leg["total"]), 1e-12, "LandQi 1.0x matches legacy default bit-identically")
	assert_eq(Array(st_std["lines"]), Array(st_leg["lines"]), "LandQi 1.0x produces zero extra lines")
	assert_near(float(st_lo["total"]), 0.75, 1e-6, "LandQi 0.5x halves density (1.5 -> 0.75)")
	assert_near(float(st_hi["total"]), 3.0, 1e-6, "LandQi 2.0x doubles density & lifts settled cap (1.5 -> 3.0)")
	assert_near(LandQi.effective_base_density(place_rec, false, db_std), 1.5, 1e-12, "effective_base_density 1.0x no-op")
	assert_near(LandQi.effective_base_density(place_rec, false, db_hi), 3.0, 1e-6, "effective_base_density 2.0x scales")

	# 2. SectPolitics war_mult wiring.
	assert_near(SectPolitics.effective_war_odds(1.4, 1.0), 1.4, 1e-12, "war_mult 1.0x exact identity")
	assert_true(SectPolitics.effective_war_odds(1.4, 2.0) < 1.4, "war_mult 2.0x lowers required war odds")
	assert_true(SectPolitics.effective_war_odds(1.4, 0.5) > 1.4, "war_mult 0.5x raises required war odds")

	# 3. EvergreenWorldCycles crisis_freq_mult wiring.
	var next_def: int = EvergreenWorldCycles.next_cycle_year("seed_s11", EvergreenWorldCycles.CYCLE_BEAST_TIDE, 1250, gd, 1.0)
	var next_legacy: int = EvergreenWorldCycles.next_cycle_year("seed_s11", EvergreenWorldCycles.CYCLE_BEAST_TIDE, 1250, gd)
	assert_eq(next_def, next_legacy, "EvergreenWorldCycles 1.0x matches legacy schedule identically")
	var fires_peace: int = 0
	var fires_cat: int = 0
	for yr in range(1250, 1451):
		if EvergreenWorldCycles.cycle_index_for_year("seed_s11", EvergreenWorldCycles.CYCLE_BEAST_TIDE, yr, gd, 0.6) >= 0:
			fires_peace += 1
		if EvergreenWorldCycles.cycle_index_for_year("seed_s11", EvergreenWorldCycles.CYCLE_BEAST_TIDE, yr, gd, 2.2) >= 0:
			fires_cat += 1
	assert_true(fires_cat > fires_peace, "Cataclysmic crisis_freq_mult (2.2x -> %d) fires more crises than Peaceful (0.6x -> %d)" % [fires_cat, fires_peace])

	# 4. WorldTickerS2 helpers & live GDScript fallback routing when mortality_mult / breakthrough_mult != 1.0.
	assert_near(S2.effective_fated_bt_prob(0.25, 1.0), 0.25, 1e-12, "S2 fated_bt 1.0x exact identity")
	assert_near(S2.effective_fated_bt_prob(0.25, 2.0), 0.50, 1e-6, "S2 fated_bt 2.0x doubles")
	assert_near(S2.effective_lifespan_for_mortality(100.0, 1.0), 100.0, 1e-12, "S2 lifespan 1.0x exact identity")
	assert_true(S2.effective_lifespan_for_mortality(100.0, 2.0) < 100.0, "S2 lifespan shrinks at 2.0x mortality")
	assert_true(S2.effective_lifespan_for_mortality(100.0, 0.5) > 100.0, "S2 lifespan extends at 0.5x mortality")
	assert_near(S2.organic_mortality_hazard_prob(1.0, true), 0.0, 1e-12, "S2 organic hazard 0.0 at 1.0x")
	assert_true(S2.organic_mortality_hazard_prob(2.0, true) > S2.organic_mortality_hazard_prob(2.0, false), "S2 waning hazard > normal hazard at 2.0x")

	# Live WorldTicker S2 tick with custom mortality_mult & breakthrough_mult executes cleanly without error.
	var db_s2 := WorldDB.new()
	var rid: String = db_s2.add("regions", {"name": "Trung Vuc", "places": []})
	var pl_id: String = db_s2.add("places", {
		"name": "Thu Thanh", "type": "thanh", "kind": "thanh", "region_id": rid,
		"density": 1.2, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	db_s2.get_record("regions", rid).places.append(pl_id)
	StorytellerRules.apply_rules(db_s2, {"mortality_mult": 1.75, "breakthrough_mult": 1.5, "bypass_caps": true}, gd)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db_s2)
	var r_s2 := rng(8105)
	var pid_s2: String = builds.create_person(r_s2, {"realm_index": 0, "stage": 0, "age": 30.0, "location_id": pl_id})
	var ticker := WorldTicker.new(gd, db_s2, builds)
	ticker.tick(r_s2, 1200, 0)
	var p_after: Dictionary = db_s2.peek_record("people", pid_s2)
	assert_true(not p_after.is_empty(), "custom storyteller S2 GDScript fallback preserved person record")
	assert_true(float(p_after.get("age", 0.0)) > 30.0 or not bool(p_after.get("alive", true)), "custom storyteller S2 aged or resolved person cleanly")


func test_storyteller_presets_native_vs_forced_gdscript_parity() -> void:
	var gd: GameData = TestFixtures.small_game_data(false, 40, 20, 20)
	var presets: Array[String] = ["peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]
	for idx in presets.size():
		var preset_name: String = presets[idx]
		var seed_v: int = 81500 + idx
		WorldSimBackend.force_gdscript = false
		var base_snap: Dictionary = TestFixtures.cached_world(seed_v, gd).to_dict(false)
		var hashes: Dictionary = {}
		for force_gd in [false, true]:
			WorldSimBackend.force_gdscript = force_gd
			WorldSimBackend.evict_agency_cache(-1)
			StorytellerRules.clear_cache()
			Agency.evict_db_cache(-1)
			var llm := LlmService.new(gd)
			llm.enabled = false
			var sess := GameSession.new(gd, llm, TestFixtures.tree())
			sess.ratings_background = false
			track_session(sess)
			assert_ok(sess.new_game_with_world(seed_v, {}, WorldDB.from_dict(base_snap, true, false), "observer"))
			StorytellerRules.apply_rules(sess.db, {"preset": preset_name}, gd)
			for step_i in 8:
				@warning_ignore("integer_division")
				var yr: int = 1200 + int(step_i / 4)
				var sea: int = step_i % 4
				sess.ticker.tick(sess.rng, yr, sea)
			sess.db.to_dict(false)
			hashes[force_gd] = WorldTicker.sim_projection_hash(sess.db)
		WorldSimBackend.force_gdscript = false
		assert_eq(
			str(hashes[false]),
			str(hashes[true]),
			"Native vs Forced-GDScript 100%% bit-identical sim_projection_hash for Storyteller preset '%s'" % preset_name
		)


func test_arc_stage_winner_actor_and_arc_fallback_canonical_outcomes() -> void:
	var gd: GameData = TestFixtures.game_data()
	var db: WorldDB = _build_arc_db()
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var pa: Dictionary = people_tbl["p1"] as Dictionary
	var pb: Dictionary = people_tbl["p2"] as Dictionary

	# When lead_b wins a duel on arc_stage, prose.slots.actor MUST be lead_b (not blindly lead_a!).
	var stage_prose_b: Dictionary = ArcEngine._build_arc_stage_prose(
		"blood_vendetta", 3, "bv_v1", pa, pb, "Tu Si 1", "Tu Si 2", "l_0", true, "p1", "p2", "p2"
	)
	var sl_b: Dictionary = stage_prose_b["slots"] as Dictionary
	assert_eq(str(sl_b["actor"]), "Tu Si 2", "arc_stage sets actor to winning lead_b")
	assert_eq(str(sl_b["target"]), "Tu Si 1", "arc_stage sets target to losing lead_a")
	assert_eq(str(sl_b["trait_tag"]), "cautious", "arc_stage trait_tag matches winning protagonist lead_b")

	var stage_prose_a: Dictionary = ArcEngine._build_arc_stage_prose(
		"blood_vendetta", 3, "bv_v1", pa, pb, "Tu Si 1", "Tu Si 2", "l_0", true, "p1", "p2", "p1"
	)
	assert_eq(str((stage_prose_a["slots"] as Dictionary)["actor"]), "Tu Si 1", "arc_stage sets actor to winning lead_a")

	# Verify canonical arc_fallback outcomes map every reason cleanly into the 6-value contract.
	var expected_map := {
		"soft_pivot": "soft_pivot",
		"actor_died": "actor_died",
		"timeout": "timeout",
		"actor_possessed": "possessed",
		"player_courting": "courting",
		"other_unknown": "closure",
	}
	for raw_r in expected_map:
		var ev_id: String = ArcEngine._log_arc_fallback_event(
			db, people_tbl, places_tbl, 1202, 0, "arc_fb_%s" % raw_r, "blood_vendetta",
			{"id": "bv_v1"}, raw_r, "p1", "p2", "p1", "p2", "l_0", "", "Blood Vendetta", 2,
			"soft_pivot_ambush" if raw_r == "soft_pivot" else ""
		)
		var ev: Dictionary = db.peek_record("events", ev_id)
		var sl: Dictionary = ((ev["data"] as Dictionary)["prose"] as Dictionary)["slots"] as Dictionary
		assert_eq(
			str(sl.get("outcome", "")),
			str(expected_map[raw_r]),
			"arc_fallback reason '%s' maps to canonical outcome '%s'" % [raw_r, str(expected_map[raw_r])]
		)
