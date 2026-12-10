extends DaoTestSuite
## Integration & Dual-Engine Parity tests for M1 Spirit Beasts Story 006 (m1-sb-006):
## AC-1: Companion compilation, Cap #16/#17, Hölder-conjugate split, anti-exploit bounds & RatingService.
## AC-2: All 8 Beast Families + all 8 Insect Species parity (_fx true/false), t36 exact fixture, < 50 ms budget.
## AC-3: F6 post-fight attrition/injury, 4-state fled_side, FighterEnd.crossed, Tribulation & skip guards.
## AC-4: Fight Prep overrides, Blind lock, GameQuery.practice_fight(), FightLog & FightPlayback identity plumbing.

const _Colonies := preload("res://src/gameplay/character/insect_colony_keeper.gd")

static var _gd_practice: GameData = null


func _data() -> GameData:
	return game_data()


static func _practice_gd() -> GameData:
	if _gd_practice == null:
		var base: GameData = game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 20
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var cr: Dictionary = base.file("combat_rules").duplicate(true)
		cr["fight_engine"]["enabled"] = true
		files_copy["combat_rules"] = cr
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd_practice = gd
	return _gd_practice


func _make_owner(db: WorldDB, id: String, realm: int, stage: int = 0, caps: Array = [],
		ngu_thu: int = 0, than_hon: float = 60.0) -> Character:
	var c := Character.new()
	c.id = id
	c.name = "Owner " + id
	c.is_player = (id == "player")
	c.alive = true
	c.realm_index = realm
	c.stage = stage
	c.thien_phu = {
		"can_cot": 50.0,
		"ngo_tinh": 50.0,
		"than_hon": than_hon,
		"khi_van": 50.0,
		"linh_khi": 50.0,
	}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 40.0, "kim": 40.0, "moc": 40.0, "thuy": 40.0, "tho": 40.0}
	c.capabilities = caps.duplicate()
	if ngu_thu > 0:
		c.skills["ngu_thu"] = {"level": ngu_thu, "xp": 0.0}
	db.put("people", c.to_dict())
	return c


func _add_beast(db: WorldDB, owner: Character, bid: String, family_id: String, realm: int,
		opts: Dictionary = {}) -> Dictionary:
	var gd: GameData = _data()
	var fdef: Dictionary = gd.file("creatures_linh_thu").get("beast_families", {}).get(family_id, {})
	var tags: Array = Array(opts.get("tags", fdef.get("tags", []))).duplicate()
	var el: String = str(opts.get("element", fdef.get("default_element", "kim")))
	var rec := {
		"id": bid,
		"name": str(opts.get("name", "Beast " + bid)),
		"alive": true,
		"is_beast": true,
		"owner_id": owner.id,
		"realm_index": realm,
		"stage": int(opts.get("stage", 0)),
		"loyalty": int(opts.get("loyalty", 100)),
		"family_id": family_id,
		"tags": tags,
		"combat": {"strikes": el},
		"is_natal": bool(opts.get("is_natal", false)),
		"bond_years": float(opts.get("bond_years", 0.0)),
		"injured_seasons": int(opts.get("injured_seasons", 0)),
		"injured_this_season": false,
		"active_in_combat": bool(opts.get("active_in_combat", true)),
		"age": 20.0,
		"tu_vi": 0.0,
	}
	db.put("people", rec)
	if not owner.beasts.has(bid):
		owner.beasts.append(bid)
	db.put("people", owner.to_dict())
	return rec


func _add_colony(owner: Character, cid: String, species_id: String, tier: int, count: int,
		deploy_count: int, opts: Dictionary = {}) -> Dictionary:
	var col := {
		"id": cid,
		"species_id": species_id,
		"tier": tier,
		"count": count,
		"mode": str(opts.get("mode", "maintain")),
		"deploy_count": deploy_count,
		"breed_target": 0,
		"diet_credit": 0.0,
		"stone_substitute": false,
		"sovereign": bool(opts.get("sovereign", false)),
		"evolve_insight_pp": 0.0,
		"dormant_seasons": int(opts.get("dormant_seasons", 0)),
		"prepaid_feed_lt": 0,
		"hatched_this_season": false,
		"evolved_this_season": false,
		"heirloom_locked": false,
	}
	owner.insect_colonies.append(col)
	return col


func _assert_near(actual: float, expected: float, tol: float, msg: String) -> void:
	assert_true(absf(actual - expected) <= tol, "%s (got %.6f, expected %.6f, tol %.6f)" % [msg, actual, expected, tol])


# ==============================================================================
# AC-1: Compilation, Cap #16/#17, Hölder Split, Anti-Exploit & RatingService
# ==============================================================================

func test_ac1_cap16_cap17_mutual_exclusivity_slots_and_max_companions() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()

	# 1. Taking both #16 and #17 is rejected by BeastKeeper & FighterCompiler (AC-EF-32).
	var c_both := _make_owner(db, "p_both", 1, 0, [16])
	var grant_chk: Dictionary = BeastKeeper.can_grant_capability(c_both, gd, 17)
	assert_false(bool(grant_chk.ok), "Cap #17 refused when #16 already held (AC-EF-32)")
	assert_eq(int(grant_chk.conflict_id), 16, "conflict_id names #16")
	c_both.capabilities.append(17)
	var errs_both: Array = []
	var prof_both: FighterProfile = FighterCompiler.compile(c_both, gd, db, StatSheet.build(c_both, gd, db, null), [], errs_both)
	assert_object(prof_both).is_null()
	assert_false(errs_both.is_empty(), "FighterCompiler rejects #16 + #17")

	# 2. Cap #16 emits 3 explicit mod actions (art dmg_more -0.15, basic dmg_more -0.15, cost_red -0.15).
	var c16 := _make_owner(db, "p_c16", 1, 0, [16])
	var bf16: Dictionary = FighterCompiler.character_build_file(c16, gd, db, StatSheet.build(c16, gd, db, null))
	var cap16_fx: Dictionary = {}
	for raw_e in Array(bf16.get("effects", [])):
		if raw_e is Dictionary and str((raw_e as Dictionary).get("id", "")) == "cap:16:closes":
			cap16_fx = raw_e as Dictionary
	assert_false(cap16_fx.is_empty(), "Cap #16 emits cap:16:closes inline Effect")
	assert_eq(str(cap16_fx.get("on", "")), "always", "Cap #16 closes trigger is always")
	assert_eq(Array(cap16_fx.get("do", [])).size(), 3, "Cap #16 closes has 3 explicit mod actions")
	var errs16: Array = []
	var prof16: FighterProfile = FighterCompiler.from_build_file(bf16, gd, [], errs16)
	assert_object(prof16).is_not_null()
	assert_true(errs16.is_empty(), "Cap #16 build compiles with 0 errors: %s" % str(errs16))

	# 3. Cap #17 bonus_slots = -1 slices typical fallback arts, keeps empty_art_slots == 0,
	#    and fatally rejects > max_art_slots and > max_companions (naming second companion).
	var c17 := _make_owner(db, "p_c17", 0, 0, [17])
	_add_beast(db, c17, "b_nat", "wolf_hound", 1, {"is_natal": true, "bond_years": 16.0, "stage": 0})
	var s17: StatSheet = StatSheet.build(c17, gd, db, null)
	assert_eq(int(roundf(s17.total("bonus_slots"))), -1, "StatSheet emits Cap #17 bonus_slots = -1")
	var bf17: Dictionary = FighterCompiler.character_build_file(c17, gd, db, s17)
	assert_eq(int(bf17.get("bonus_slots", 0)), -1, "build_file forwards bonus_slots = -1")
	assert_eq(int(bf17.get("max_companions", 0)), 1, "build_file emits max_companions = 1")
	assert_eq(Array(bf17.arts).size(), 2, "QR (3 slots) + bonus_slots(-1) slices typical kit to 2 arts")
	var bfc := BuildFileCompiler.new(gd)
	var counts17: Dictionary = bfc.build_counts(bf17)
	assert_eq(int(counts17.empty_art_slots), 0, "empty_art_slots is 0 under Cap #17 (no phantom slot for Bare Rack)")
	var errs17: Array = []
	var prof17: FighterProfile = FighterCompiler.from_build_file(bf17, gd, [], errs17)
	assert_object(prof17).is_not_null()
	assert_true(errs17.is_empty(), "Cap #17 sole Natal Beast compiles cleanly: %s" % str(errs17))

	# Fatal rejection when raw build exceeds max_art_slots
	var over_arts: Dictionary = bf17.duplicate(true)
	over_arts["arts"] = Array(over_arts.arts) + [Array(over_arts.arts)[0].duplicate(true)]
	var bfc_over := BuildFileCompiler.new(gd)
	var rec_over: Dictionary = bfc_over.compile(over_arts)
	assert_true(rec_over.is_empty(), "BuildFileCompiler rejects arts > max_art_slots fatally")
	assert_false(bfc_over.errors.is_empty(), "BuildFileCompiler records slots error")

	# Fatal rejection when > max_companions naming the second companion (mix of beast + swarm)
	_add_colony(c17, "col_second", "han_tam", 0, 50, 50)
	var bf17_two: Dictionary = FighterCompiler.character_build_file(c17, gd, db, s17)
	var bfc_two := BuildFileCompiler.new(gd)
	var rec_two: Dictionary = bfc_two.compile(bf17_two)
	assert_true(rec_two.is_empty(), "BuildFileCompiler rejects > max_companions fatally (AC-EF-62)")
	var joined_err: String = "\n".join(bfc_two.errors)
	assert_true(joined_err.contains("Hàn Tằm") or joined_err.contains("colony:col_second"),
		"Rejection names second companion: %s" % joined_err)

	# Auto-bench keeps Natal Beast and sets second colony deploy_count = 0 so Blind fights compile cleanly
	var ab: Dictionary = BeastKeeper.enforce_cap17_auto_bench(c17, gd, db)
	assert_eq(str(ab.kept_kind), "beast", "Cap #17 auto-bench keeps Natal Beast")
	assert_eq(str(ab.kept_id), "b_nat", "Cap #17 auto-bench keeps b_nat")
	assert_eq(int(c17.insect_colonies[0].deploy_count), 0, "Cap #17 auto-bench zeroes extra colony deploy_count")
	var errs17_after: Array = []
	var prof17_after: FighterProfile = FighterCompiler.compile(c17, gd, db, s17, [], errs17_after)
	assert_object(prof17_after).is_not_null()
	assert_true(errs17_after.is_empty(), "Post auto-bench Cap #17 compiles cleanly")


func test_ac1_plus_one_cap_dampened_hooks_anti_exploit_and_holder_split() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	var pre_a4_u: Array = [6.31, 15.85, 39.81, 100.0, 251.19]

	# 1. Max 1 simultaneous active +1 realm Spirit Beast; dampened +1 beast_hook_scale = sqrt(39.81/15.85) = 1.5848
	var fe_owner := _make_owner(db, "fe_p1", 1, 3, [], 4, 80.0)
	_add_beast(db, fe_owner, "b_plus_a", "spirit_steed", 2, {"stage": 2, "element": "phong", "is_natal": false})
	_add_beast(db, fe_owner, "b_plus_b", "cattle_turtle", 2, {"stage": 2, "element": "tho", "is_natal": true, "bond_years": 16.0})
	var s_fe: StatSheet = StatSheet.build(fe_owner, gd, db, null)
	var cc_fe: Dictionary = FighterCompiler.compile_companions(fe_owner, gd, db, s_fe)
	assert_eq(Array(cc_fe.active_beast_ids).size(), 1, "At most 1 simultaneous active +1 Spirit Beast compiles")
	assert_eq(str(cc_fe.active_beast_ids[0]), "b_plus_b", "Natal +1 beast prioritized over non-Natal +1 beast")
	# Saved active_in_combat flag on auto-benched beast is NEVER mutated
	assert_true(bool(db.get_record("people", "b_plus_a").active_in_combat), "Saved active_in_combat unchanged")
	# Check dampened +1 hook scale on b_plus_b (cattle_turtle shield 0.015 * 1.5848 = 0.0238)
	var expected_scale: float = sqrt(39.81 / 15.85)
	_assert_near(expected_scale, 1.5848, 1e-4, "dampened +1 beast_hook_scale")
	var found_shield: float = 0.0
	for raw_e in Array(cc_fe.effects):
		if str(raw_e.id) == "beast:b_plus_b:b":
			found_shield = float(raw_e.do[0].shield.body)
	_assert_near(found_shield, snappedf(0.015 * expected_scale, 0.0001), 1e-6, "+1 cattle_turtle shield uses dampened sqrt scale")

	# 2. Cap #17 sole swarm doubles c_swarm_base ONLY (payload_scale stays 1x)
	var cf_c17 := _make_owner(db, "cf_c17", 2, 0, [17], 4, 100.0)
	_add_colony(cf_c17, "c_sole", "thiet_khai", 2, 300, 300, {"sovereign": true})
	var m_c17: Dictionary = _Colonies.new(gd, db).evaluate_swarm_combat_metrics(cf_c17, StatSheet.build(cf_c17, gd, db, null))
	var row_sole: Dictionary = m_c17.by_id["c_sole"]
	_assert_near(float(row_sole.c_comp_base), 0.45 * 2.0 * 1.15, 1e-4, "Cap #17 sole swarm c_comp_base = 1.0350")
	_assert_near(float(row_sole.payload_scale), 1.15, 1e-4, "Cap #17 sole swarm payload_scale stays 1x (1.1500)")

	# 3. Anti-exploit DT master with 4 QR cattle_turtle beasts + 4 T0 N_eff=1 colonies
	var dt_owner := _make_owner(db, "dt_exp", 4, 0, [16], 9, 100.0)
	for i in 4:
		_add_beast(db, dt_owner, "qr_ox_%d" % i, "cattle_turtle", 0, {"stage": 0, "element": "tho"})
	_add_colony(dt_owner, "t0_1", "thiet_khai", 0, 10, 1)
	_add_colony(dt_owner, "t0_2", "han_tam", 0, 10, 1)
	_add_colony(dt_owner, "t0_3", "xich_diem", 0, 10, 1)
	_add_colony(dt_owner, "t0_4", "bich_doc", 0, 10, 1)
	var s_dt: StatSheet = StatSheet.build(dt_owner, gd, db, null)
	# Pre-A4 U[4]=251.19 reference check with Sprint 1 0.1 multi-beast DR ([1.0, 0.75, 0.55, 0.45]):
	# 4 QR beasts (2.75 * 0.01760 = 0.0484) + 4 T0 N=1 colonies (0.0093) = 0.0577 total c_comp_eff with +100% cp.
	var cc_dt_pre: Dictionary = FighterCompiler.compile_companions(dt_owner, gd, db, s_dt, {"u_table": pre_a4_u})
	var sum_c_pre: float = 0.0
	for comp in Array(cc_dt_pre.companions):
		sum_c_pre += float(comp.c) * 2.0   # +100% companion_power_pct multiplicative
	_assert_near(sum_c_pre, 0.0577, 2e-4, "Pre-A4 DT 4 QR beasts (with 0.1 DR) + 4 T0 N=1 colonies with +100% cp == 0.0577")
	var sum_shield_pre: float = 0.0
	var stack_fx_count: int = 0
	for raw_e in Array(cc_dt_pre.effects):
		for act in Array(raw_e.do):
			if act.has("shield"):
				sum_shield_pre += float(act.shield.body)
			if act.has("stacks"):
				stack_fx_count += 1
	_assert_near(sum_shield_pre, 0.0016, 1e-4, "Pre-A4 4 QR cattle_turtle shields == 0.16% H_max/3s")
	assert_eq(stack_fx_count, 0, "All sub-0.10 QR stacks skipped at compile time")
	# Live combat_engine.json U[4]=1758.33 (A4 Option B 7.0x): strictly smaller by exact U[4] ratio
	var u_live: Array = Array(gd.file("combat_engine").U)
	var a4_ratio: float = float(u_live[4]) / float(pre_a4_u[4])
	var cc_dt_live: Dictionary = FighterCompiler.compile_companions(dt_owner, gd, db, s_dt)
	var sum_c_live: float = 0.0
	for comp in Array(cc_dt_live.companions):
		sum_c_live += float(comp.c) * 2.0
	_assert_near(sum_c_live, sum_c_pre / a4_ratio, 1e-5, "Live U[4] DT anti-exploit scales cleanly by live U[4]")

	# 4. Share-weighted Hölder-conjugate split: conservation, monotonicity, tall-vs-wide, sub-N_deploy_min
	var m_base: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, [
		{"id": "c0", "species_id": "thiet_khai", "tier": 4, "n_eff": 1800, "sovereign": false, "pack_resonance": false}
	])
	var m_eq: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, [
		{"id": "c1", "species_id": "thiet_khai", "tier": 4, "n_eff": 900, "sovereign": false, "pack_resonance": false},
		{"id": "c2", "species_id": "han_tam", "tier": 4, "n_eff": 900, "sovereign": false, "pack_resonance": false},
	])
	var m_uneq2: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, [
		{"id": "c1", "species_id": "thiet_khai", "tier": 4, "n_eff": 1500, "sovereign": false, "pack_resonance": false},
		{"id": "c2", "species_id": "han_tam", "tier": 4, "n_eff": 300, "sovereign": false, "pack_resonance": false},
	])
	var m_uneq3: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, [
		{"id": "c1", "species_id": "thiet_khai", "tier": 4, "n_eff": 1000, "sovereign": false, "pack_resonance": false},
		{"id": "c2", "species_id": "han_tam", "tier": 4, "n_eff": 500, "sovereign": false, "pack_resonance": false},
		{"id": "c3", "species_id": "xich_diem", "tier": 4, "n_eff": 300, "sovereign": false, "pack_resonance": false},
	])
	_assert_near(float(m_eq.sum_c_comp_base) / float(m_base.sum_c_comp_base), 1.0, 1e-6, "Equal [900,900] conserves c_comp_base")
	_assert_near(float(m_uneq2.sum_c_comp_base) / float(m_base.sum_c_comp_base), 1.0, 1e-6, "Unequal [1500,300] conserves c_comp_base")
	_assert_near(float(m_uneq3.sum_c_comp_base) / float(m_base.sum_c_comp_base), 1.0, 1e-6, "Unequal [1000,500,300] conserves c_comp_base")
	_assert_near(float(m_uneq3.sum_payload_scale) / float(m_base.sum_payload_scale), 1.0, 1e-6, "Unequal [1000,500,300] conserves payload_scale")

	# Strict monotonicity: T2 N=600 alone -> + T0 N=20 brood (0.5736 -> 0.5738)
	var m_t2: Dictionary = _Colonies.compute_swarm_metrics(gd, 2, false, [
		{"id": "big", "species_id": "thiet_khai", "tier": 2, "n_eff": 600, "sovereign": false, "pack_resonance": false}
	])
	var m_t2_t0: Dictionary = _Colonies.compute_swarm_metrics(gd, 2, false, [
		{"id": "big", "species_id": "thiet_khai", "tier": 2, "n_eff": 600, "sovereign": false, "pack_resonance": false},
		{"id": "tiny", "species_id": "han_tam", "tier": 0, "n_eff": 20, "sovereign": false, "pack_resonance": false},
	])
	_assert_near(float(m_t2.sum_c_comp_base), 0.5736, 1e-4, "T2 N=600 alone == 0.5736")
	_assert_near(float(m_t2_t0.sum_c_comp_base), 0.5738, 1e-4, "T2 N=600 + T0 N=20 == 0.5738 (monotone)")
	assert_true(float(m_t2_t0.sum_c_comp_base) > float(m_t2.sum_c_comp_base), "Adding T0 brood raises combined c_comp_base")
	assert_true(float(m_t2_t0.sum_payload_scale) > float(m_t2.sum_payload_scale), "Adding T0 brood raises combined payload_scale")

	# 1 x 4,411 beats 6 x 180 by ~1.64x raw / ~1.82x DPS
	var m_tall: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, [
		{"id": "tall", "species_id": "thiet_khai", "tier": 4, "n_eff": 4411, "sovereign": false, "pack_resonance": false}
	])
	var wide_entries: Array = []
	for k in 6:
		wide_entries.append({"id": "w%d" % k, "species_id": "thiet_khai", "tier": 4, "n_eff": 180, "sovereign": false, "pack_resonance": false})
	var m_wide: Dictionary = _Colonies.compute_swarm_metrics(gd, 4, false, wide_entries)
	var raw_ratio: float = float(m_tall.sum_c_comp_base) / float(m_wide.sum_c_comp_base)
	var dps_tall: float = float(m_tall.by_id["tall"].c_comp_base) / float(m_tall.by_id["tall"].cd_swarm_base)
	var dps_wide: float = 0.0
	for r_w in Array(m_wide.rows):
		dps_wide += float(r_w.c_comp_base) / float(r_w.cd_swarm_base)
	_assert_near(raw_ratio, 1.64, 0.02, "1x4411 beats 6x180 by ~1.64x raw")
	_assert_near(dps_tall / dps_wide, 1.82, 0.02, "1x4411 beats 6x180 by ~1.82x DPS")

	# Sub-N_deploy_min zero payload without diluting other active colony
	var m_sub: Dictionary = _Colonies.compute_swarm_metrics(gd, 2, false, [
		{"id": "big", "species_id": "thiet_khai", "tier": 2, "n_eff": 600, "sovereign": false, "pack_resonance": false},
		{"id": "sub", "species_id": "han_tam", "tier": 2, "n_eff": 10, "sovereign": false, "pack_resonance": false},
	])
	assert_eq(float(m_sub.by_id["sub"].payload_scale), 0.0, "Sub-N_deploy_min colony has 0 payload_scale")
	_assert_near(float(m_sub.by_id["big"].payload_split_mult), 1.0, 1e-9, "Sub-N_deploy_min never dilutes active colony payload_split_mult")

	# 5. Symmetric realm-gated Pack Resonance (kim & phong with thiet_khai at r_b >= max(0, t-1), never r_b=0 with T2)
	var pr_owner := _make_owner(db, "pr_o", 2, 0, [], 3, 80.0)
	_add_colony(pr_owner, "c_pr", "thiet_khai", 2, 300, 300)
	var b_qr_wind: Dictionary = _add_beast(db, pr_owner, "b_qr_w", "crane_raptor", 0, {"element": "phong"})
	var ck = _Colonies.new(gd, db)
	assert_false(ck.has_pack_resonance(pr_owner, pr_owner.insect_colonies[0], [b_qr_wind]),
		"r_b = 0 beast does NOT trigger Pack Resonance for T2 colony (requires r_b >= 1)")
	var b_fe_wind: Dictionary = _add_beast(db, pr_owner, "b_fe_w", "crane_raptor", 1, {"element": "phong"})
	assert_true(ck.has_pack_resonance(pr_owner, pr_owner.insect_colonies[0], [b_fe_wind]),
		"r_b = 1 phong beast DOES trigger symmetric Pack Resonance with kim thiet_khai T2 colony")


func test_ac1_rating_service_sig_cast_assets_worker_and_no_power_shares() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()

	# Deprecated BeastKeeper.power_shares() removed
	assert_false(BeastKeeper.new(gd, db).has_method("power_shares"), "Deprecated BeastKeeper.power_shares() removed")

	# CAST_ASSET_FILES includes creatures_linh_thu & creatures_linh_trung
	assert_true("creatures_linh_thu" in RatingService.CAST_ASSET_FILES, "CAST_ASSET_FILES has creatures_linh_thu")
	assert_true("creatures_linh_trung" in RatingService.CAST_ASSET_FILES, "CAST_ASSET_FILES has creatures_linh_trung")

	# RatingService.build_sig() invalidates on every companion state mutation
	var c := _make_owner(db, "rs_p", 2, 1, [], 3, 80.0)
	var brec: Dictionary = _add_beast(db, c, "rs_b1", "wolf_hound", 2, {"stage": 1, "element": "kim", "loyalty": 90})
	_add_colony(c, "rs_c1", "thiet_khai", 2, 200, 150)
	db.put("people", c.to_dict())

	var rs := RatingService.new(gd, db)
	var base_sig: String = rs.build_sig(db.get_record("people", c.id))
	var mutations: Array = [
		func(): brec["loyalty"] = 85,
		func(): brec["injured_seasons"] = 2,
		func(): brec["is_natal"] = true,
		func(): brec["bond_years"] = 2.0,
		func(): brec["active_in_combat"] = false,
		func(): brec["combat"] = {"strikes": "bang"},
		func(): c.insect_colonies[0]["count"] = 210; db.put("people", c.to_dict()),
		func(): c.insect_colonies[0]["deploy_count"] = 100; db.put("people", c.to_dict()),
		func(): c.insect_colonies[0]["sovereign"] = true; db.put("people", c.to_dict()),
		func(): c.skills["ngu_thu"] = {"level": 4, "xp": 0.0}; db.put("people", c.to_dict()),
	]
	for idx in mutations.size():
		# Reset to clean baseline before each single-field mutation
		brec["loyalty"] = 90
		brec["injured_seasons"] = 0
		brec["is_natal"] = false
		brec["bond_years"] = 0.0
		brec["active_in_combat"] = true
		brec["combat"] = {"strikes": "kim"}
		c.insect_colonies[0]["count"] = 200
		c.insect_colonies[0]["deploy_count"] = 150
		c.insect_colonies[0]["sovereign"] = false
		c.skills["ngu_thu"] = {"level": 3, "xp": 0.0}
		db.put("people", c.to_dict())
		assert_eq(rs.build_sig(db.get_record("people", c.id)), base_sig, "Baseline sig matches before mutation %d" % idx)
		(mutations[idx] as Callable).call()
		var new_sig: String = rs.build_sig(db.get_record("people", c.id))
		assert_true(new_sig != base_sig, "RatingService.build_sig() invalidates on companion mutation #%d" % idx)

	# RatingWorker path: compile plain build_file dict with empty WorldDB (zero DB lookups)
	var sheet: StatSheet = StatSheet.build(c, gd, db, null)
	var plain_build: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet)
	var round_json: Dictionary = JSON.parse_string(JSON.stringify(plain_build))
	var w_errs: Array = []
	var worker_prof: FighterProfile = FighterCompiler.from_build_file(round_json, gd, [], w_errs)
	assert_object(worker_prof).is_not_null()
	assert_true(w_errs.is_empty(), "RatingWorker empty-WorldDB compile succeeded with 0 errors: %s" % str(w_errs))
	assert_eq(worker_prof.companions.size(), 2, "RatingWorker preserved both beast and swarm companions")


# ==============================================================================
# AC-2: 8 Beast Families + 8 Insect Species Parity, t36 Exact Fixture & < 50 ms
# ==============================================================================

func test_ac2_all_8_families_and_8_species_compile_run_and_bare_parity() -> void:
	var gd: GameData = _data()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var foe_prof: FighterProfile = FighterCompiler.from_data("typical", 2, gd)

	# Table of all 8 Beast Families (incl. Light spirit_bird & Ice/Metal wolf_hound)
	var beast_cases: Array = [
		{"fid": "crane_raptor", "el": "phong", "dtype": "force"},
		{"fid": "spirit_bird", "el": "moc", "dtype": "chaos"},
		{"fid": "spirit_bird", "el": "quang", "dtype": "light"},
		{"fid": "wolf_hound", "el": "kim", "dtype": "phys"},
		{"fid": "wolf_hound", "el": "bang", "dtype": "cold"},
		{"fid": "spirit_steed", "el": "phong", "dtype": "force"},
		{"fid": "sable_marten", "el": "bang", "dtype": "cold"},
		{"fid": "lynx_tiger", "el": "kim", "dtype": "phys"},
		{"fid": "cattle_turtle", "el": "tho", "dtype": "phys"},
		{"fid": "seal_aquatic", "el": "thuy", "dtype": "cold"},
	]
	for bc in beast_cases:
		var db := WorldDB.new()
		var c := _make_owner(db, "own_" + str(bc.fid) + "_" + str(bc.el), 2, 1, [], 4, 80.0)
		var bid: String = "b_%s_%s" % [str(bc.fid), str(bc.el)]
		_add_beast(db, c, bid, str(bc.fid), 2, {"stage": 1, "element": str(bc.el)})
		var errs: Array = []
		var prof: FighterProfile = FighterCompiler.compile(c, gd, db, StatSheet.build(c, gd, db, null), [], errs)
		assert_object(prof).is_not_null()
		assert_true(errs.is_empty(), "Beast %s (%s) compiled with 0 errors: %s" % [bc.fid, bc.el, str(errs)])
		assert_eq(prof.companions.size(), 1, "Beast %s compiled 1 companion" % bc.fid)
		assert_eq(str(prof.companions[0].dtype), str(bc.dtype), "Beast %s (%s) dtype == %s" % [bc.fid, bc.el, bc.dtype])
		assert_eq(str(prof.companions[0].comp_id), "beast:" + bid, "Beast %s comp_id" % bc.fid)
		# Run full (_fx == true) and verify comp_id in log_rows and latency < 50 ms
		var t0: int = Time.get_ticks_usec()
		var res: FightResult = Fight.new(prof, foe_prof, k, 2026, Fight.Order.FIXED, true).run()
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		assert_true(elapsed_ms < 50.0, "Beast %s fight resolved in %.2f ms (< 50 ms)" % [bc.fid, elapsed_ms])
		var saw_comp := false
		for row in res.log_rows:
			if row.kind == FightLogRow.Kind.HIT and row.hit_kind == Fight.KIND_COMPANION:
				assert_eq(str(row.art_id), "beast:" + bid, "Full fight stamps comp_id on companion hit")
				saw_comp = true
				break
		assert_true(saw_comp, "Beast %s landed at least one companion hit" % bc.fid)

	# Table of all 8 Insect Species
	var species_cases: Array = [
		{"sid": "thiet_khai", "dtype": "phys"},
		{"sid": "han_tam", "dtype": "cold"},
		{"sid": "huyet_sat", "dtype": "phys"},
		{"sid": "xich_diem", "dtype": "fire"},
		{"sid": "loi_cham", "dtype": "lightning"},
		{"sid": "thon_linh", "dtype": "force"},
		{"sid": "bich_doc", "dtype": "chaos"},
		{"sid": "u_anh", "dtype": "chaos"},
	]
	for sc in species_cases:
		var db := WorldDB.new()
		var c := _make_owner(db, "own_" + str(sc.sid), 2, 1, [], 4, 80.0)
		var cid: String = "col_" + str(sc.sid)
		_add_colony(c, cid, str(sc.sid), 2, 300, 300)
		db.put("people", c.to_dict())
		var errs: Array = []
		var prof: FighterProfile = FighterCompiler.compile(c, gd, db, StatSheet.build(c, gd, db, null), [], errs)
		assert_object(prof).is_not_null()
		assert_true(errs.is_empty(), "Insect %s compiled with 0 errors: %s" % [sc.sid, str(errs)])
		assert_eq(prof.companions.size(), 1, "Insect %s compiled 1 companion" % sc.sid)
		assert_eq(str(prof.companions[0].dtype), str(sc.dtype), "Insect %s dtype == %s" % [sc.sid, sc.dtype])
		assert_eq(str(prof.companions[0].comp_id), "colony:" + cid, "Insect %s comp_id" % sc.sid)
		var t0: int = Time.get_ticks_usec()
		var res: FightResult = Fight.new(prof, foe_prof, k, 2027, Fight.Order.FIXED, true).run()
		var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		assert_true(elapsed_ms < 50.0, "Insect %s fight resolved in %.2f ms (< 50 ms)" % [sc.sid, elapsed_ms])
		var saw_comp := false
		for row in res.log_rows:
			if row.kind == FightLogRow.Kind.HIT and row.hit_kind == Fight.KIND_COMPANION:
				assert_eq(str(row.art_id), "colony:" + cid, "Full fight stamps colony comp_id")
				saw_comp = true
				break
		assert_true(saw_comp, "Insect %s landed at least one companion hit" % sc.sid)

	# Bare fight (_fx == false) STILL stamps comp_id independent of _bare_ctx!
	var bare_a := FighterProfile.new()
	bare_a.id = "bare_a"
	bare_a.realm = 1
	bare_a.m = 4.0
	var bc_comp := FighterProfile.Companion.new()
	bc_comp.c = 0.5
	bc_comp.dtype = &"cold"
	bc_comp.cd = 1.0
	bc_comp.comp_id = &"beast:bare_wolf"
	bare_a.companions.append(bc_comp)
	var bare_b := FighterProfile.new()
	bare_b.id = "bare_b"
	bare_b.realm = 1
	bare_b.m = 3.0
	var bare_f := Fight.new(bare_a, bare_b, k, 99, Fight.Order.FIXED, true)
	var bare_res: FightResult = bare_f.run()
	var saw_bare_id := false
	for row in bare_res.log_rows:
		if row.kind == FightLogRow.Kind.HIT and row.hit_kind == Fight.KIND_COMPANION:
			assert_eq(str(row.art_id), "beast:bare_wolf", "Bare fight (_fx==false) stamps comp_id independent of _bare_ctx")
			assert_eq(str(row.to_array()[4]), "beast:bare_wolf", "FightLogRow.to_array() carries comp_id in bare fight")
			saw_bare_id = true
			break
	assert_true(saw_bare_id, "Bare fight recorded companion hit")


func test_ac2_no_heal_vs_cattle_turtle_shield_and_zero_hits_after_down() -> void:
	var gd: GameData = _data()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var db := WorldDB.new()
	var c := _make_owner(db, "no_heal_test", 2, 0, [], 4, 80.0)
	_add_beast(db, c, "b_light", "spirit_bird", 2, {"element": "quang"})
	_add_beast(db, c, "b_ox", "cattle_turtle", 2, {"element": "tho"})
	_add_colony(c, "c_hs", "huyet_sat", 2, 300, 300)
	db.put("people", c.to_dict())

	var prof_a: FighterProfile = FighterCompiler.compile(c, gd, db, StatSheet.build(c, gd, db, null))
	var prof_b: FighterProfile = FighterCompiler.from_data("typical", 2, gd)
	var f := FightProbeAdapter.create(prof_a, prof_b, k, 77, Fight.Order.FIXED, {}, true)
	assert_true(f != null, "FightProbeAdapter created")
	f.set_no_heal(true)
	f.set_hp(FightProbeAdapter.SIDE_A, f.get_hp_max(FightProbeAdapter.SIDE_A) * 0.5)
	f.set_body_bar(FightProbeAdapter.SIDE_A, 0.0)
	# Fire companion hits directly under no_heal = true
	f.set_t(2000)
	f.hit(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, 0.5, "fire", -1, str(Fight.KIND_COMPANION), false, ["beast:b_light"], false, "beast:b_light")
	f.hit(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, 0.5, "phys", -1, str(Fight.KIND_COMPANION), false, ["colony:c_hs"], false, "colony:c_hs")
	assert_eq(float(f.get_side_field(FightProbeAdapter.SIDE_A, "healed")), 0.0, "huyet_sat & Light spirit_bird obey no_heal == true")
	f.hit(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, 0.5, "phys", -1, str(Fight.KIND_COMPANION), false, ["beast:b_ox"], false, "beast:b_ox")
	assert_true(float(f.get_side_field(FightProbeAdapter.SIDE_A, "body_bar")) > 0.0, "cattle_turtle body_bar shield still applies under no_heal == true")

	# Zero companion hits fire after owner Down
	f.set_down(FightProbeAdapter.SIDE_A, true)
	var hp_b_before: float = f.get_hp(FightProbeAdapter.SIDE_B)
	f.set_t(10000)
	f.act(FightProbeAdapter.SIDE_A)
	assert_eq(f.get_hp(FightProbeAdapter.SIDE_B), hp_b_before, "0 companion hits fire after owner Down")


func test_ac2_shared_parity_fixture_t36_exact_match_and_budget() -> void:
	var gd: GameData = _data()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var path := "res://tests/parity/expected/t36_companions_parity_exact.json"
	assert_true(FileAccess.file_exists(path), "t36_companions_parity_exact.json expected snapshot exists")
	var exp: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(exp.a, "t36.a")
	var pb: FighterProfile = loader.from_sim_build(exp.b, "t36.b")
	assert_true(loader.errors.is_empty(), "t36 loader errors: %s" % str(loader.errors))

	var t0: int = Time.get_ticks_usec()
	var res: FightResult = Fight.new(pa, pb, k, int(exp.seed), Fight.Order.FIXED, true).run()
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(elapsed_ms < 50.0, "t36 full multi-companion fight resolved in %.2f ms (< 50 ms)" % elapsed_ms)

	assert_eq(res.win_code(), str(exp.result.win), "t36 winner matches Python")
	assert_eq(res.t_ms, int(exp.result.t_ms), "t36 duration t_ms matches Python")
	_assert_near(res.a_end.health, float(exp.result.A.hp), 1e-6, "t36 A end HP matches Python")
	_assert_near(res.b_end.health, float(exp.result.B.hp), 1e-6, "t36 B end HP matches Python")
	_assert_near(res.a_end.linh_luc, float(exp.result.A.qi), 1e-6, "t36 A end Qi matches Python")
	_assert_near(res.b_end.linh_luc, float(exp.result.B.qi), 1e-6, "t36 B end Qi matches Python")
	assert_eq(res.log_rows.size(), Array(exp.rows).size(), "t36 row count matches Python byte-for-byte")
	for i in mini(res.log_rows.size(), Array(exp.rows).size()):
		var got: Array = res.log_rows[i].to_array()
		var want: Array = exp.rows[i]
		assert_eq(got.size(), want.size(), "t36 row %d length" % i)
		for j in mini(got.size(), want.size()):
			if want[j] is float or want[j] is int:
				_assert_near(float(got[j]), float(want[j]), 1e-6, "t36 row %d col %d" % [i, j])
			else:
				assert_eq(str(got[j]), str(want[j]), "t36 row %d col %d" % [i, j])


# ==============================================================================
# AC-3: F6 Post-Fight Attrition/Injury, 4-State fled_side, FighterEnd.crossed & Tribulation
# ==============================================================================

func _make_result(winner: FightResult.Winner, ending: FightResult.Ending, fled_side: String = "none",
		a_crossed: bool = false, timed_out: bool = false) -> FightResult:
	var r := FightResult.new()
	r.winner = winner
	r.ending = ending
	r.fled_side = fled_side
	r.timed_out = timed_out
	r.a_end = FighterEnd.new()
	r.a_end.crossed = a_crossed
	r.b_end = FighterEnd.new()
	return r


func test_ac3_f6_outcomes_vitality_mitigation_tribulation_and_skips() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	var c := _make_owner(db, "f6_owner", 2, 0, [], 4, 80.0)
	_add_beast(db, c, "b_f6", "wolf_hound", 2, {"element": "kim"})
	_add_colony(c, "c_dep", "thiet_khai", 2, 200, 200)
	_add_colony(c, "c_res", "han_tam", 2, 200, 0)
	_add_colony(c, "c_one", "xich_diem", 2, 1, 1)
	db.put("people", c.to_dict())

	# Sheet with +60% companion_health_pct -> V_mit = 1 / 1.6 = 0.625
	var sheet := StatSheet.build(c, gd, db, null)
	sheet.add_mod("Vitality Test", "companion_health_pct", 60.0)
	var bk := BeastKeeper.new(gd, db)
	var n_eff_map := {"c_dep": 200, "c_res": 0, "c_one": 1}
	var base_ctx := {"owner_side": "a", "game_seed": 42, "fight_seed": 1001, "active_beast_ids": ["b_f6"], "n_eff_by_id": n_eff_map}

	# 1. Clean Victory, same-tick flee+KO (Ending.KNOCKOUT, fled_side="a"), opponent-only flee, and rating/practice/spar -> 0 attrition & 0 injury
	var r_clean := _make_result(FightResult.Winner.A, FightResult.Ending.KNOCKOUT, "none", false)
	var r_same_tick := _make_result(FightResult.Winner.A, FightResult.Ending.KNOCKOUT, "a", false)
	var r_foe_flee := _make_result(FightResult.Winner.DRAW, FightResult.Ending.FLIGHT, "b", false)
	for r_zero in [r_clean, r_same_tick, r_foe_flee]:
		var o0: Dictionary = bk.apply_post_fight_outcomes(c, sheet, r_zero, base_ctx)
		assert_eq(str(o0.outcome), "clean", "Clean / same-tick KO / foe-only flee classifies as clean")
		assert_true(bool(o0.skipped), "Skipped F6 attrition & injury")
		assert_eq(Array(o0.swarm_losses).size(), 0, "0 swarm losses")
		assert_eq(Array(o0.beast_rolls).size(), 0, "0 beast injury rolls")

	for skip_flag in ["is_rating", "is_practice", "is_spar"]:
		var sctx: Dictionary = base_ctx.duplicate()
		sctx[skip_flag] = true
		var r_loss := _make_result(FightResult.Winner.B, FightResult.Ending.KNOCKOUT, "none", true)
		var os: Dictionary = bk.apply_post_fight_outcomes(c, sheet, r_loss, sctx)
		assert_eq(str(os.outcome), "none", "%s skips F6 completely" % skip_flag)
		assert_eq(int(c.insect_colonies[0].count), 200, "No colony loss on %s" % skip_flag)

	# 2. Flee (fled_side == "a" and "both"): V_mit = 0.625 -> loss_rate = 0.125 -> loses 25 on deployed 200, 0 on undeployed & count=1, p_injure = 0.3125
	for fs in ["a", "both"]:
		c.insect_colonies[0]["count"] = 200
		c.insect_colonies[0]["deploy_count"] = 200
		c.insect_colonies[1]["count"] = 200
		c.insect_colonies[2]["count"] = 1
		db.get_record("people", "b_f6")["injured_seasons"] = 0
		var r_flee := _make_result(FightResult.Winner.DRAW, FightResult.Ending.FLIGHT, fs, false)
		var ofl: Dictionary = bk.apply_post_fight_outcomes(c, sheet, r_flee, base_ctx)
		assert_eq(str(ofl.outcome), "flee", "fled_side=%s -> flee" % fs)
		_assert_near(float(ofl.v_mit), 0.625, 1e-6, "V_mit == 0.625")
		_assert_near(float(ofl.p_injure), 0.3125, 1e-4, "flee p_injure == 0.3125")
		assert_eq(int(c.insect_colonies[0].count), 175, "Deployed 200 loses 25 -> 175 on flee (%s)" % fs)
		assert_eq(int(c.insect_colonies[0].deploy_count), 175, "deploy_count clamped to 175")
		assert_eq(int(c.insect_colonies[1].count), 200, "Undeployed colony loses 0")
		assert_eq(int(c.insect_colonies[2].count), 1, "count == 1 colony loses 0")
		assert_eq(str(ofl.beast_rolls[0].stream_key), "42:beast_injury:1001:b_f6", "Canonical beast_injury stream key")

	# 3. count = 5, N_eff = 1 on loss -> loses 1 (count -> 4); narrow_win (crossed=true) & draw_time
	c.insect_colonies[0]["count"] = 5
	c.insect_colonies[0]["deploy_count"] = 1
	var r_loss2 := _make_result(FightResult.Winner.B, FightResult.Ending.KNOCKOUT, "none", true)
	var loss_ctx: Dictionary = base_ctx.duplicate()
	loss_ctx["n_eff_by_id"] = {"c_dep": 1, "c_res": 0, "c_one": 1}
	bk.apply_post_fight_outcomes(c, sheet, r_loss2, loss_ctx)
	assert_eq(int(c.insect_colonies[0].count), 4, "count=5, N_eff=1 loses 1 on loss -> 4")

	var r_narrow := _make_result(FightResult.Winner.A, FightResult.Ending.KNOCKOUT, "none", true)
	assert_eq(CombatService.classify_companion_outcome(r_narrow, "a"), "narrow_win", "crossed=true KO win -> narrow_win")
	var r_time := _make_result(FightResult.Winner.DRAW, FightResult.Ending.DRAW, "none", false, true)
	assert_eq(CombatService.classify_companion_outcome(r_time, "a"), "draw_time", "timed_out -> draw_time")

	# 4. Negative companion_health_pct = -150 caps V_mit == 4.0, loss_rate <= 0.60, p_injure <= 0.90
	var rates_neg: Dictionary = CombatService.compute_f6_rates("loss", -150.0, gd.file("creatures_linh_thu"), gd.file("creatures_linh_trung"))
	_assert_near(float(rates_neg.v_mit), 4.0, 1e-6, "Negative companion_health_pct=-150 caps V_mit at 4.0")
	_assert_near(float(rates_neg.loss_rate), 0.60, 1e-6, "loss_rate capped at 0.60")
	_assert_near(float(rates_neg.p_injure), 0.90, 1e-6, "p_injure capped at 0.90")

	# 5. Multi-wave Heavenly Tribulation: single post-run F6 pass on tribulation stream, outer rng byte-identical
	var outer_rng := RandomNumberGenerator.new()
	outer_rng.seed = 987654
	var state_before: int = outer_rng.state
	c.insect_colonies[0]["count"] = 200
	c.insect_colonies[0]["deploy_count"] = 200
	var trib_out: Dictionary = bk.apply_tribulation_outcomes(c, sheet, true, {
		"game_seed": 42, "tribulation_id": "trib_cf_1",
		"active_beast_ids": ["b_f6"], "n_eff_by_id": {"c_dep": 200},
	})
	assert_eq(str(trib_out.outcome), "narrow_win", "Full Tribulation knockout survival -> narrow_win")
	assert_eq(str(trib_out.beast_rolls[0].stream_key), "42:tribulation_beast_injury:trib_cf_1:b_f6", "Canonical tribulation stream key")
	assert_eq(int(c.insect_colonies[0].count), 190, "Tribulation narrow_win loses 200 * 0.08 * 0.625 = 10 -> 190")
	assert_eq(outer_rng.state, state_before, "Outer world RNG state byte-identical (AC-TK-20)")


# ==============================================================================
# AC-4: Fight Prep Overrides, GameQuery.practice_fight(), FightLog & FightPlayback
# ==============================================================================

func test_ac4_fight_prep_game_query_fight_log_and_playback() -> void:
	var gd: GameData = _data()
	var db := WorldDB.new()
	var c := _make_owner(db, "prep_p", 2, 1, [16], 4, 40.0)
	_add_beast(db, c, "b_ice", "wolf_hound", 2, {"element": "bang", "name": "Băng Lang"})
	_add_colony(c, "c_live", "han_tam", 2, 200, 100, {"mode": "maintain"})
	_add_colony(c, "c_dorm", "u_anh", 2, 150, 0, {"mode": "dormant"})
	db.put("people", c.to_dict())
	var sheet: StatSheet = StatSheet.build(c, gd, db, null)

	# 1. Foreseen overrides apply without mutating saved defaults; waking dormant refuses; Blind ignores overrides
	var prep_ok := {"situation": "foreseen", "beast_active": {"b_ice": false}, "deploy_overrides": {"c_live": 180}}
	var cc_foreseen: Dictionary = FighterCompiler.compile_companions(c, gd, db, sheet, prep_ok)
	assert_eq(Array(cc_foreseen.active_beast_ids).size(), 0, "Foreseen override benched b_ice for this fight only")
	assert_eq(int(cc_foreseen.n_eff_by_id["c_live"]), 180, "Foreseen override deployed 180 insects")
	assert_true(bool(db.get_record("people", "b_ice").active_in_combat), "Saved beast active_in_combat untouched")
	assert_eq(int(c.insect_colonies[0].deploy_count), 100, "Saved deploy_count stays 100")

	var prep_dorm := {"situation": "foreseen", "deploy_overrides": {"c_dorm": 50}}
	var chk_dorm: Dictionary = FighterCompiler.validate_fight_prep(c, gd, db, prep_dorm)
	assert_false(bool(chk_dorm.ok), "Deploying dormant colony in Fight Prep refused")
	var dorm_errs: Array = []
	assert_object(FighterCompiler.compile(c, gd, db, sheet, [], dorm_errs, prep_dorm)).is_null()
	assert_false(dorm_errs.is_empty(), "FighterCompiler.compile refuses dormant Fight Prep override")

	var prep_blind := {"situation": "blind", "beast_active": {"b_ice": false}, "deploy_overrides": {"c_live": 10, "c_dorm": 50}}
	var chk_blind: Dictionary = FighterCompiler.validate_fight_prep(c, gd, db, prep_blind)
	assert_true(bool(chk_blind.ok) and bool(chk_blind.ignored), "Blind ignores all Fight Prep overrides")
	var cc_blind: Dictionary = FighterCompiler.compile_companions(c, gd, db, sheet, prep_blind)
	assert_eq(Array(cc_blind.active_beast_ids), ["b_ice"], "Blind uses saved active beast default")
	assert_eq(int(cc_blind.n_eff_by_id["c_live"]), 100, "Blind uses saved deploy_count = 100")

	# 2. FightLog: type_label, FILTER_GROUPS "companions" independent of "damage", overload_rows, summary separation
	assert_true("companions" in FightLog.FILTER_GROUPS, "FightLog.FILTER_GROUPS includes companions")
	var comps_of := {
		"A": [
			{"id": "beast:b_ice", "name": "Băng Lang", "kind": "beast", "dtype": "cold", "cd": 1.0, "count": 1},
			{"id": "colony:c_ua", "name": "U Ảnh Điệp", "kind": "swarm", "dtype": "chaos", "cd": 1.0, "count": 150},
		],
		"B": [],
	}
	var r_ice := {"kind": "hit", "t_ms": 1000, "side": "A", "other": "", "art": "beast:b_ice", "hit_kind": "companion", "values": [20.0, 15.0, 100.0, 50.0, 100.0, 50.0]}
	var r_ua := {"kind": "hit", "t_ms": 1000, "side": "A", "other": "", "art": "colony:c_ua", "hit_kind": "companion", "values": [18.0, 12.0, 88.0, 50.0, 100.0, 50.0]}
	var r_basic := {"kind": "hit", "t_ms": 1000, "side": "A", "other": "", "art": "basic", "hit_kind": "basic", "values": [10.0, 8.0, 80.0, 50.0, 100.0, 50.0]}
	assert_eq(FightLog.type_label(r_ice, {"A": [], "B": []}, comps_of), "cold", "FightLog.type_label resolves beast cold dtype")
	assert_eq(FightLog.type_label(r_ua, {"A": [], "B": []}, comps_of), "chaos", "FightLog.type_label resolves swarm chaos dtype")

	var opts_no_dmg: Dictionary = FightLog.default_options({})
	opts_no_dmg.groups["damage"] = false
	opts_no_dmg.groups["companions"] = true
	assert_true(FightLog.passes(r_ice, opts_no_dmg), "Companion hit passes when damage=false & companions=true")
	assert_false(FightLog.passes(r_basic, opts_no_dmg), "Basic hit hidden when damage=false")

	var opts_no_comp: Dictionary = FightLog.default_options({})
	opts_no_comp.groups["damage"] = true
	opts_no_comp.groups["companions"] = false
	assert_false(FightLog.passes(r_ice, opts_no_comp), "Companion hit hidden when companions=false & damage=true")
	assert_true(FightLog.passes(r_basic, opts_no_comp), "Basic hit passes when damage=true & companions=false")

	var ov_rows: Array = FightLog.overload_rows({"a": {"overload_notes": ["Swarm Overload: trimmed"]}, "b": {"overload_notes": []}})
	assert_eq(ov_rows.size(), 1, "overload_rows synthesizes UI-only t=0 row from side_info.overload_notes")
	assert_eq(int(ov_rows[0].t_ms), 0, "Overload row sits at t_ms = 0")
	assert_true(FightLog.passes(ov_rows[0], opts_no_dmg), "Overload row passes under companions=true")
	assert_false(FightLog.passes(ov_rows[0], opts_no_comp), "Overload row hidden under companions=false")

	var sum_entries: Array = FightLog.summary([r_ice, r_ua], FightLog.default_options({}))
	assert_eq(sum_entries.size(), 2, "Distinct comp_ids (beast:b_ice vs colony:c_ua) never merge in FightLog.summary()")

	# 3. FightPlayback: cooldowns, fires, and damage keyed by comp_id (never "basic")
	var fake_fight := {
		"rows": [r_ice, r_ua, r_basic],
		"a": {"arts": [], "companions": comps_of.A, "overload_notes": ["Swarm Overload: trimmed"]},
		"b": {"arts": [], "companions": [], "overload_notes": []},
	}
	var pb: FightPlayback = FightPlayback.from_fight(fake_fight)
	assert_true(pb.cooldowns["A"].has("beast:b_ice"), "FightPlayback registers beast cooldown by comp_id")
	assert_true(pb.cooldowns["A"].has("colony:c_ua"), "FightPlayback registers colony cooldown by comp_id")
	assert_eq(Array(pb.fires["A"]["beast:b_ice"]), [1000], "FightPlayback records beast fire timestamp by comp_id")
	assert_eq(Array(pb.fires["A"]["colony:c_ua"]), [1000], "FightPlayback records colony fire timestamp by comp_id")
	var st: Dictionary = pb.state_at(1500.0)
	_assert_near(float(st.sides["A"].arts["beast:b_ice"].dmg), 15.0, 1e-6, "FightPlayback tallies beast dmg by comp_id")
	_assert_near(float(st.sides["A"].arts["colony:c_ua"].dmg), 12.0, 1e-6, "FightPlayback tallies colony dmg by comp_id")
	_assert_near(float(st.sides["A"].arts["basic"].dmg), 8.0, 1e-6, "Basic dmg stays separate from companion dmg")

	# 4. Overload notes live in side_info.overload_notes, never in Fight.log_rows
	var ov_owner := _make_owner(db, "ov_p", 0, 0, [], 0, 5.0) # tiny B_swarm -> guaranteed overload
	_add_colony(ov_owner, "c_big", "thiet_khai", 0, 100, 100)
	var ov_cc: Dictionary = FighterCompiler.compile_companions(ov_owner, gd, db, StatSheet.build(ov_owner, gd, db, null))
	assert_false(Array(ov_cc.overload_notes).is_empty(), "Overloaded swarm populates overload_notes")
	var ov_prof: FighterProfile = FighterCompiler.compile(ov_owner, gd, db, StatSheet.build(ov_owner, gd, db, null))
	var ov_res: FightResult = Fight.new(ov_prof, FighterCompiler.from_data("typical", 0, gd), CombatConstants.from_game_data(gd), 55, Fight.Order.FIXED, true).run()
	for row in ov_res.log_rows:
		assert_true(str(row.art_id) != "overload", "Fight.log_rows never contains synthetic overload rows")


func test_ac4_game_query_practice_fight_populates_companions_and_overload_notes() -> void:
	var s := TestFixtures.cached_session(4242, {"name": "Beast Tester"}, _practice_gd())
	# Give player an active Ice Wolf beast and an overloaded Iron-Shell Beetle colony.
	_add_beast(s.db, s.player, "pf_wolf", "wolf_hound", s.player.realm_index, {"element": "bang", "name": "Hàn Lang"})
	_add_colony(s.player, "pf_col", "thiet_khai", s.player.realm_index, 500, 500, {"mode": "maintain"})
	s.db.put("people", s.player.to_dict())

	var npc_id: String = ""
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npc_id = str(p.id)
			break
	assert_true(npc_id != "", "Found living NPC opponent")

	var pf: Dictionary = GameQuery.practice_fight(s, npc_id)
	assert_true(bool(pf.get("ok", false)), "GameQuery.practice_fight succeeded: %s" % str(pf.get("reason", "")))
	assert_true(pf.a.has("companions"), "side_info.a exposes companions")
	assert_true(pf.a.has("overload_notes"), "side_info.a exposes overload_notes")
	assert_eq(Array(pf.a.companions).size(), 2, "side_info.a lists both compiled beast and swarm")
	assert_false(Array(pf.a.overload_notes).is_empty(), "side_info.a carries overload_notes on overloaded swarm")
	for row in Array(pf.rows):
		assert_true(str(row.get("kind", "")) != "overload", "Overload notes stay outside Fight.log_rows")
	# Practice fight never runs F6 attrition or beast injury
	assert_eq(int(s.player.insect_colonies[0].count), 500, "practice_fight causes 0 F6 swarm attrition")
	assert_eq(int(s.db.get_record("people", "pf_wolf").injured_seasons), 0, "practice_fight causes 0 F6 beast injury")
	# FightPlayback built from live practice_fight keys companion fires by comp_id
	var pb: FightPlayback = FightPlayback.from_fight(pf)
	assert_true(pb.cooldowns["A"].has("beast:pf_wolf"), "FightPlayback registered live beast cooldown")
	assert_true(pb.cooldowns["A"].has("colony:pf_col"), "FightPlayback registered live colony cooldown")
	s.shutdown()
