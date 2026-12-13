extends DaoTestSuite
## M2 Guidance Layer Story 002 (m2-gd-002):
## Full Realms #8 Advisor.plant_plan(), Used(k) isolation, manual downgrade scorers, W2 gates,
## Atomic GameSession.apply_plant_plan(), and Stepped GameSession.retreat_until_ripe() (AC-GL-13, AC-GL-14, AC-TT-28).

static var _gd_light: GameData
static var _gd_rated: GameData


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base := game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 30
		wg["people"]["world_cultivators_min"] = 0
		if wg.has("world_builder") and wg["world_builder"].has("sect_capacity"):
			wg["world_builder"]["sect_capacity"]["cap_base"] = {"great": 6, "minor": 2}
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		files_copy["session"] = base.file("session").duplicate(true)
		_gd_light = GameData.new()
		_gd_light.setup(DataRegistry.from_files(files_copy))
	return _gd_light


static func _rated_gd() -> GameData:
	if _gd_rated == null:
		var base := _light_gd()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 60
		wg["people"]["world_cultivators_min"] = 0
		if wg.has("world_builder") and wg["world_builder"].has("sect_capacity"):
			wg["world_builder"]["sect_capacity"]["cap_base"] = {"great": 8, "minor": 3}
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = true
		rk["season_fight_budget"] = 120
		rk["worldgen_fight_budget"] = 60
		files_copy["combat_rankings"] = rk
		_gd_rated = GameData.new()
		_gd_rated.setup(DataRegistry.from_files(files_copy))
	return _gd_rated


func _session(seed_v: int = 7202, origin: String = "gia_toc", with_ratings: bool = false) -> GameSession:
	var s := TestFixtures.cached_session(seed_v, {"mode": "roll", "name": "Dược Sư", "gender": "male", "origin": origin}, _light_gd())
	if with_ratings:
		s.gd = _rated_gd()
		s._wire()
		s._start_ratings()
	s.pending_event = {}
	return s


func _clear_herbs(s: GameSession) -> void:
	for it in s.db.items_of(s.player.id):
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))


func _make_plain_home(s: GameSession) -> Dictionary:
	# Strip land qi / climate from home place so HerbFit.fit yields exact fit_growth = 1.0, plantable = true,
	# while keeping home market open and non-embargoed.
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	home["qi"] = {}
	home["market"] = true
	home["closed"] = false
	home["destroyed"] = false
	home.erase("destroyed_year")
	home["holder"] = ""
	home["sect_id"] = ""
	s.db.put("places", home)
	s.player.location_id = s.player.home_id
	return home


func _set_realm_fe_clean(s: GameSession) -> void:
	var c: Character = s.player
	c.realm_index = 1
	var band: Array = Ladder.band(s.gd, 1)
	c.level = int(band[0])
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = 0.0
	c.age = 106.0
	c.linh_can.elements = {"hoa": 40.0}   # Wood = 0, Earth = 0 -> h_wood = 1.0, base 3 plots
	c.linh_can.road.clear()
	c.linh_can.variants.clear()
	c.perks.clear()
	c.tree_nodes = [0]
	c.equipped.clear()
	c.formations.clear()
	c.tie_rows.clear()
	c.quest_boons.clear()
	c.interaction_buffs.clear()
	c.tribulation_buffs.clear()
	c.skills[Alchemy.SKILL] = {"level": 6, "xp": 0.0}
	c.linh_thach = 5000
	s.sync_player()


func _add_herb(s: GameSession, tpl: String, age_y: float, plot: int = -1) -> String:
	var h: Dictionary = s.items.herb(tpl, age_y)
	h["owner_id"] = s.player.id
	h["plot"] = plot
	return s.db.add("items", h)


# --- AC-1: Full Realms #8 Advisor.plant_plan(), Used(k), Manual Downgrade Scorers, Step 6 & W2 ---

func test_ac1_worked_f2_fixture_staggered_schedule_plus_one_plot_and_growth_step() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)

	# Worked F2 Foundation Establishment fixture (guidance-layer.md:374-379):
	# L_cap = 200, age = 106, W_rem = 93.75, n_plots = 3, h = 1.0, fit_growth = 1.0, p_brew = 0.64,
	# Y_climb_rem = 38, Y_refill = 3.4, recipe = 2 x kim_tuy_qua (42y) + 1 x xich_huyet_dang (18y).
	var f2_recipe := {
		"id": "ngung_nguyen_f2_worked",
		"name": "Ngưng Nguyên Đan (F2)",
		"min_level": 5,
		"ingredients": [
			{"herb": "kim_tuy_qua", "min_age": 42.0, "qty": 2},
			{"herb": "xich_huyet_dang", "min_age": 18.0, "qty": 1},
		],
	}
	var f2_opts := {
		"recipe": f2_recipe,
		"l_cap": 200.0,
		"age": 106.0,
		"n_plots": 3,
		"h": 1.0,
		"h_wood": 1.0,
		"sigma_pos": 0.0,
		"sigma_neg": 0.0,
		"fit_growth": 1.0,
		"y_climb_rem": 38.0,
		"y_refill": 3.4,
		"p_brew": 0.64,
	}

	var plan: Dictionary = Advisor.plant_plan(s, "", f2_opts)
	assert_eq(int(plan.b_remaining), 2, "worked F2: B_remaining == 2")
	assert_near(float(plan.p_none), 0.1296, 0.001, "worked F2: P_none == 0.36^2 ≈ 0.1296")
	assert_near(float(plan.t_1), 42.0, 1e-6, "worked F2: T_1 == 42.0")
	assert_eq(int(plan.plus_one_plot_b), 3, "worked F2: +1 plot lifts B_remaining to 3")
	assert_eq(int(plan.plus_one_plot_delta), 1, "worked F2: +1 plot delta == 1")
	assert_near(float(plan.next_growth_step_pct), 15.0, 1e-6, "worked F2: next_growth_step_pct == 15%% (ΔΣ⁺_raw = 14.1%%)")

	# Verify exact staggered K-K-C / K-C-K / C-K-K schedule across the 3 plots
	var queues: Array = plan.plot_queues
	assert_eq(queues.size(), 3, "3 plot queues")
	var k_id := "kim_tuy_qua"
	var c_id := "xich_huyet_dang"
	assert_eq(queues[0], [k_id, k_id, c_id], "plot 0: K-K-C")
	assert_eq(queues[1], [k_id, c_id, k_id], "plot 1: K-C-K")
	assert_eq(queues[2], [c_id, k_id, k_id], "plot 2: C-K-K")

	# Full-layout downgrade check: K-K-C on all 3 plots brews 0 < 2 -> fires warning
	var bad_layout: Dictionary = Advisor.evaluate_manual_layout(
		s,
		[[k_id, k_id, c_id], [k_id, k_id, c_id], [k_id, k_id, c_id]],
		"",
		f2_opts
	)
	assert_eq(int(bad_layout.b_manual), 0, "all K-K-C layout brews 0")
	assert_true(bool(bad_layout.downgrade), "all K-K-C triggers downgrade warning")
	assert_true(str(bad_layout.warning).contains("brews 0"), "warning names 0 vs 2: %s" % str(bad_layout.warning))

	# Optimal staggered layout produces B_manual == 2 (no false warning)
	var good_layout: Dictionary = Advisor.evaluate_manual_layout(s, queues, "", f2_opts)
	assert_eq(int(good_layout.b_manual), 2, "staggered layout brews 2")
	assert_false(bool(good_layout.downgrade), "staggered layout fires no downgrade warning")

	# Single-sow of a non-plan 60y herb on plot 0 at age = 106 -> B_manual == 1 < 2
	var non_plan_sow: Dictionary = Advisor.evaluate_manual_sow(
		s,
		0,
		"anh_tam_lien",
		"",
		f2_opts
	)
	assert_eq(int(non_plan_sow.b_manual), 1, "60y non-plan herb on plot 0 downgrades B_manual to 1")
	assert_true(bool(non_plan_sow.downgrade), "non-plan single-sow fires downgrade warning")

	# Wave-2 single-sow fixture (age = 148, W_rem = 51.75, 3K held, plots 0-1 growing K at 0y [42y left], plot 2 empty)
	_clear_herbs(s)
	for _i in 3:
		_add_herb(s, k_id, 42.0, -1)
	_add_herb(s, k_id, 0.0, 0)
	_add_herb(s, k_id, 0.0, 1)
	var w2_opts: Dictionary = f2_opts.duplicate(true)
	w2_opts["age"] = 148.0
	w2_opts["y_climb_rem"] = 0.0
	var w2_plan: Dictionary = Advisor.plant_plan(s, "", w2_opts)
	assert_eq(int(w2_plan.b_remaining), 2, "wave-2 optimal B_remaining == 2")
	var w2_bad_sow: Dictionary = Advisor.evaluate_manual_sow(s, 2, k_id, "", w2_opts)
	assert_eq(int(w2_bad_sow.b_manual), 0, "proposing 3rd K on plot 2 forces companions past 51.75y -> B_manual == 0")
	assert_true(bool(w2_bad_sow.downgrade), "wave-2 single-sow fires downgrade warning")

	# Empty target recipe boundary
	var empty_plan: Dictionary = Advisor.plant_plan(s, "nonexistent_recipe_xyz")
	assert_eq(int(empty_plan.b_remaining), 0)
	assert_true(is_inf(float(empty_plan.t_1)))
	assert_near(float(empty_plan.p_none), 1.0, 1e-9)

	# Backward-compatible Advisor.brew_plan() wrapper preserves b, years_first, p_brew
	var bp: Dictionary = Advisor.brew_plan(s)
	assert_true(bp.has("b") and bp.has("years_first") and bp.has("p_brew"), "brew_plan compat keys present")
	s.shutdown()


func test_ac1_used_k_isolation_fit_growth_and_unrolled_step6_and_zero_boundaries() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)

	var simple_recipe := {
		"id": "syn_used_k",
		"name": "Test Used(k)",
		"min_level": 1,
		"ingredients": [
			{"herb": "kim_tuy_qua", "min_age": 42.0, "qty": 2},
		],
	}

	# (c1) Untouched 80y non-plan herb on plot 2 with B_held == 1 -> C_{1,live} == 0.0 (NOT 80.0!)
	_add_herb(s, "kim_tuy_qua", 45.0, -1)
	_add_herb(s, "kim_tuy_qua", 45.0, -1)
	_add_herb(s, "van_nien_moc_linh", 20.0, 2)   # 80y remaining non-plan herb on plot 2
	var p_held: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 200.0, "age": 100.0, "n_plots": 3, "h": 1.0, "fit_growth": 1.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.5,
	})
	assert_near(float(p_held.c_values[0]), 0.0, 1e-6, "untouched 80y non-plan plot 2 leaves C_{1,live} == 0.0 when B_held == 1")
	assert_near(float(p_held.t_1), 0.0, 1e-6)

	# (c2) Untouched 80y non-plan herb on plot 2 while plots 0-1 cover k=1 in 10y -> C_{1,live} == 10.0 (NOT 80.0!)
	_clear_herbs(s)
	_add_herb(s, "kim_tuy_qua", 32.0, 0)   # 10y left
	_add_herb(s, "kim_tuy_qua", 32.0, 1)   # 10y left
	_add_herb(s, "van_nien_moc_linh", 20.0, 2)   # 80y left non-plan
	var p_10y: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 200.0, "age": 100.0, "n_plots": 3, "h": 1.0, "fit_growth": 1.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.5,
	})
	assert_near(float(p_10y.c_values[0]), 10.0, 1e-6, "untouched non-plan plot 2 leaves C_{1,live} == 10.0")
	assert_near(float(p_10y.t_1), 10.0, 1e-6)

	# (c3) fit_growth = 0.5 doubles T_1 (42y -> 84y); fit_growth = 0.0 excludes planting
	_clear_herbs(s)
	var p_half: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 250.0, "age": 100.0, "n_plots": 3, "h": 1.0, "fit_growth": 0.5, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.5,
	})
	assert_near(float(p_half.t_1), 84.0, 1e-6, "fit_growth = 0.5 doubles 42y -> 84y")
	var p_zero_fit: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 250.0, "age": 100.0, "n_plots": 3, "h": 1.0, "fit_growth": 0.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.5,
	})
	assert_eq(int(p_zero_fit.b_remaining), 0, "fit_growth = 0.0 excludes planting -> B_remaining == 0")
	assert_true(Array(p_zero_fit.unplantable_herbs).has("kim_tuy_qua"), "kim_tuy_qua recorded as unplantable")
	assert_true(Array(p_zero_fit.recommended_steps).is_empty(), "zero recommended_steps when unplantable")

	# (d) Exact unrolled F2 Step 6 fixtures (AC-GL-13d)
	var s6_w0: Dictionary = Advisor.compute_next_growth_step([42.0], 0, 0.0, 0.0, 3.65, 1.0, 0.0, 0.0, 10.0)
	assert_true(is_inf(float(s6_w0.next_growth_step_pct)), "W_avail = 0 -> INF with zero divide-by-zero")

	var s6_c2: Dictionary = Advisor.compute_next_growth_step([90.0, 110.0], 1, 93.75, 38.0, 10.25, 1.0, 0.0, 0.0, 10.0)
	assert_true(bool(s6_c2.ok), "C_1 = 90, C_2 = 110 is finite (not falsely attempt-time capped)")
	assert_near(float(s6_c2.h_need), 110.0 / 93.75, 1e-4, "h_need ≈ 1.1733")

	var s6_c1_binds: Dictionary = Advisor.compute_next_growth_step([90.0, 92.0], 1, 93.75, 38.0, 10.25, 1.0, 0.0, 0.0, 10.0)
	assert_true(bool(s6_c1_binds.ok), "C_1 = 90, C_2 = 92 is finite")
	assert_near(float(s6_c1_binds.h_need), 90.0 / 83.5, 1e-4, "earlier brew j=1 binds: h_need ≈ 1.0778")

	var s6_overflow: Dictionary = Advisor.compute_next_growth_step([42.0], 0, 0.25, 0.0, 3.65, 1.0, 0.0, 0.0, 10.0)
	assert_true(is_inf(float(s6_overflow.next_growth_step_pct)), "W_avail = 0.25, C_1 = 42 (u = 1670 > 20) -> INF without exp() overflow")
	assert_eq(str(s6_overflow.reason), "unreachable_via_growth")

	# (e) h == 0.0 and n_plots == 0 with B_held == 0 vs B_held == 1 (AC-GL-14a, c)
	_clear_herbs(s)
	var p_h0_b0: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 200.0, "age": 100.0, "n_plots": 3, "h": 0.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.6,
	})
	assert_eq(int(p_h0_b0.b_remaining), 0)
	assert_true(is_inf(float(p_h0_b0.years_first)))
	assert_near(float(p_h0_b0.p_none), 1.0, 1e-9)
	assert_true(bool(p_h0_b0.zero_growth))

	_add_herb(s, "kim_tuy_qua", 45.0, -1)
	_add_herb(s, "kim_tuy_qua", 45.0, -1)
	var p_h0_b1: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 200.0, "age": 100.0, "n_plots": 3, "h": 0.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.6,
	})
	assert_eq(int(p_h0_b1.b_remaining), 1, "h == 0 with B_held == 1 returns b_remaining == 1")
	assert_near(float(p_h0_b1.t_1), 0.0, 1e-9)
	assert_near(float(p_h0_b1.years_first), 0.0, 1e-9)
	assert_true(bool(p_h0_b1.zero_growth))

	var p_n0_b1: Dictionary = Advisor.plant_plan(s, "", {
		"recipe": simple_recipe, "l_cap": 200.0, "age": 100.0, "n_plots": 0, "h": 1.0, "y_climb_rem": 0.0, "y_refill": 3.0, "p_brew": 0.6,
	})
	assert_eq(int(p_n0_b1.b_remaining), 1, "n_plots == 0 with B_held == 1 returns b_remaining == 1")
	assert_near(float(p_n0_b1.t_1), 0.0, 1e-9)
	assert_true(int(p_n0_b1.plus_one_plot_b) >= 2, "plus_one_plot_b evaluates at 1 plot when n_plots == 0 and h > 0")

	# (f) W2 gates: seed rarity > seed_rarity_by_realm[realm] & closed/embargoed home market block plant_seed
	_clear_herbs(s)
	s.player.realm_index = 0   # QR: seed_rarity_by_realm[0] == 3; kim_tuy_qua has rarity 4!
	s.player.level = int(Ladder.band(s.gd, 0)[1])
	s.player.level_peak = s.player.level
	s.player.stage = Ladder.stage_of_level(s.gd, s.player.level)
	s.player.tu_vi = Ladder.bar_cost(s.gd, 0)
	s.player.age = 20.0
	s.sync_player()
	var p_rarity_blocked: Dictionary = Advisor.plant_plan(s, "ngung_nguyen_dan")
	assert_true(int(p_rarity_blocked.b_remaining) >= 1, "QR at bottleneck age 20 has room for >= 1 ngung_nguyen_dan")
	assert_true(bool(p_rarity_blocked.w2_blocked), "W2: rarity-4 kim_tuy_qua blocked at QR (max rarity 3)")
	assert_eq(str(p_rarity_blocked.w2_block_reason), "seed_rarity_blocked")
	assert_false(Array(p_rarity_blocked.recommended_steps).any(func(st): return str(st.op) == "plant_seed" and str(st.target_id) == "kim_tuy_qua"),
		"W2: ineligible seed never emitted in recommended_steps")

	s.player.realm_index = 1   # FE: rarity 4 allowed, now close the home market!
	s.player.level = int(Ladder.band(s.gd, 1)[1])
	s.player.level_peak = s.player.level
	s.player.stage = Ladder.stage_of_level(s.gd, s.player.level)
	s.player.tu_vi = Ladder.bar_cost(s.gd, 1)
	s.player.age = 80.0
	s.sync_player()
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	home["closed"] = true
	s.db.put("places", home)
	var p_closed_mkt: Dictionary = Advisor.plant_plan(s, "ngung_nguyen_dan")
	assert_true(int(p_closed_mkt.b_remaining) >= 1, "FE at bottleneck age 80 has room for >= 1 ngung_nguyen_dan")
	assert_true(bool(p_closed_mkt.w2_blocked), "W2: closed home market blocks plant_seed")
	assert_false(bool(p_closed_mkt.home_market_open))
	assert_false(Array(p_closed_mkt.recommended_steps).any(func(st): return str(st.op) == "plant_seed"),
		"W2: closed home market emits zero plant_seed steps")

	# Hostile-sect embargo (openness = 0, player not a member) also blocks W2
	home["closed"] = false
	var any_sect: Dictionary = s.db.all("sects")[0]
	var orig_open: int = int(any_sect.get("dials", {}).get("openness", 2))
	any_sect["dials"]["openness"] = 0
	s.db.put("sects", any_sect)
	home["holder"] = str(any_sect.id)
	s.db.put("places", home)
	s.player.sect_id = ""
	var p_embargo: Dictionary = Advisor.plant_plan(s, "ngung_nguyen_dan")
	assert_true(bool(p_embargo.w2_blocked), "W2: embargoed home market blocks plant_seed")
	assert_eq(str(p_embargo.w2_block_reason), "market_embargoed")
	assert_false(Array(p_embargo.recommended_steps).any(func(st): return str(st.op) == "plant_seed"))
	any_sect["dials"]["openness"] = orig_open
	s.db.put("sects", any_sect)
	s.shutdown()


# --- AC-2: Read-Only Plan Payload & Atomic GameSession.apply_plant_plan() (W2) ---

func test_ac2_pure_peek_and_atomic_apply_plant_plan_success_and_failures() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	s.player.realm_index = 0
	s.player.age = 20.0
	s.player.linh_thach = 500
	s.player.skills[Alchemy.SKILL] = {"level": 2, "xp": 0.0}
	# Plot 0 holds a ripe plan herb (hoang_tinh_sam >= 40y); plots 1-2 empty
	var ripe_id: String = _add_herb(s, "hoang_tinh_sam", 42.0, 0)
	s.sync_player()

	# 1. Pure-peek verification: Advisor.plant_plan(s) leaves to_dict() and rng.state bitwise identical
	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state
	var plan: Dictionary = Advisor.plant_plan(s, "truc_co_dan")
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_dict, "Advisor.plant_plan leaves to_dict() bitwise identical")
	assert_eq(s.rng.state, before_rng, "Advisor.plant_plan leaves rng.state bitwise identical")
	assert_true(bool(plan.can_apply_now), "at-home open market -> can_apply_now == true")
	assert_true(int(plan.seed_cost_lt) > 0, "seed_cost_lt > 0 for empty plots")
	var steps: Array = plan.recommended_steps
	assert_true(steps.any(func(st): return str(st.op) == "harvest" and int(st.plot) == 0), "plan harvests ripe plot 0")
	assert_true(steps.filter(func(st): return str(st.op) == "plant_seed").size() >= 2, "plan emits >= 2 seed steps")

	# Failure fixture 1: Insufficient stones for 2nd seed -> atomic refusal (0 plot mutations, 0 stone deductions!)
	var first_seed_price: int = int((steps.filter(func(st): return str(st.op) == "plant_seed")[0] as Dictionary).cost_lt)
	s.player.linh_thach = maxi(first_seed_price, int(plan.seed_cost_lt) - 1)
	s.sync_player()
	var rev_f1: int = s.state_revision
	var lt_f1: int = s.player.linh_thach
	var r_f1: Dictionary = s.apply_plant_plan("truc_co_dan")
	assert_false(bool(r_f1.ok), "insufficient stones for 2nd seed refuses atomically")
	assert_eq(str(r_f1.reason), "insufficient_linh_thach")
	assert_eq(s.player.linh_thach, lt_f1, "0 stones deducted on atomic failure")
	assert_eq(int(s.db.get_record("items", ripe_id).get("plot", -1)), 0, "plot 0 NOT harvested on atomic failure")
	assert_eq(s.field.planted(s.player).size(), 1, "no partial seeds planted")
	assert_eq(s.state_revision, rev_f1, "state_revision untouched on failure")

	# Failure fixture 2: Closed home market -> atomic refusal (0 plot mutations, 0 stone deductions!)
	s.player.linh_thach = 500
	s.sync_player()
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	home["closed"] = true
	s.db.put("places", home)
	var rev_f2: int = s.state_revision
	var r_f2: Dictionary = s.apply_plant_plan("truc_co_dan")
	assert_false(bool(r_f2.ok), "closed home market refuses atomically")
	assert_eq(str(r_f2.reason), "market_closed")
	assert_eq(s.player.linh_thach, 500, "0 stones deducted on closed market")
	assert_eq(int(s.db.get_record("items", ripe_id).get("plot", -1)), 0, "plot 0 NOT harvested on closed market")
	assert_eq(s.state_revision, rev_f2, "state_revision untouched on closed market")
	home["closed"] = false
	s.db.put("places", home)

	# Failure fixture 3: Active blocking event -> atomic refusal via _guard_mutating()
	s.pending_event = {"id": "ev_block", "title": "Chặn", "text": "", "choices": [{"label": "A", "check": {"type": "none"}}]}
	var rev_f3: int = s.state_revision
	var r_f3: Dictionary = s.apply_plant_plan("truc_co_dan")
	assert_false(bool(r_f3.ok), "blocking event refuses apply_plant_plan")
	assert_eq(str(r_f3.reason), "event_waiting")
	assert_eq(s.player.linh_thach, 500, "0 stones deducted while event waits")
	assert_eq(int(s.db.get_record("items", ripe_id).get("plot", -1)), 0, "plot 0 untouched while event waits")
	assert_eq(s.state_revision, rev_f3, "state_revision untouched while event waits")
	s.pending_event = {}

	# Edge case: Away from home fails without Cap #14, succeeds with Cap #14
	var away_id: String = ""
	for pl in s.db.all("places"):
		if str(pl.id) != s.player.home_id:
			away_id = str(pl.id)
			break
	s.player.location_id = away_id
	var r_away: Dictionary = s.apply_plant_plan("truc_co_dan")
	assert_false(bool(r_away.ok), "away from home without Cap #14 fails")
	assert_eq(str(r_away.reason), "not_at_home")
	assert_eq(s.player.linh_thach, 500)

	# Valid fixture (with Cap #14 remotely, open home market): succeeds atomically!
	s.player.grant_capability(14)
	var rev_ok: int = s.state_revision
	var r_ok: Dictionary = s.apply_plant_plan("truc_co_dan")
	assert_true(bool(r_ok.ok), "apply_plant_plan succeeds with Cap #14 remotely: %s" % str(r_ok))
	assert_eq(int(r_ok.seed_cost_lt), int(plan.seed_cost_lt), "exact seed_cost_lt deducted")
	assert_eq(s.player.linh_thach, 500 - int(plan.seed_cost_lt), "linh_thach reduced by exact seed_cost_lt")
	assert_eq(int(s.db.get_record("items", ripe_id).get("plot", -1)), -1, "ripe plan herb harvested into bag")
	assert_true(s.field.planted(s.player).size() >= 2, "plots planted per recommended_steps")
	assert_true(s.state_revision > rev_ok, "state_revision bumped on success")
	s.shutdown()


# --- AC-3: Stepped GameSession.retreat_until_ripe() (AC-TT-28) ---

func test_ac3_all_six_zero_season_preflight_refusals() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	var start_si: int = s.season_index()
	var start_age: float = s.player.age

	# 1. at_max_realm (only when recipe_id == ""; explicit recipe_id NOT blocked by at_max_realm!)
	s.player.realm_index = s.gd.realms().size() - 1
	s.player.skills[Alchemy.SKILL] = {"level": 8, "xp": 0.0}
	s.player.linh_thach = 100000
	var r_max: Dictionary = s.retreat_until_ripe("")
	assert_false(bool(r_max.ok))
	assert_eq(str(r_max.code), "at_max_realm", "blank recipe_id at max realm -> at_max_realm")
	assert_eq(s.season_index(), start_si, "0 seasons passed")
	# Explicit recipe_id at max realm does NOT fail with at_max_realm (fails with missing_non_growing_prereq since no herbs planted)
	var r_max_exp: Dictionary = s.retreat_until_ripe("dien_tho_dan")
	assert_false(bool(r_max_exp.ok))
	assert_eq(str(r_max_exp.code), "missing_non_growing_prereq", "explicit recipe_id at max realm bypasses at_max_realm")

	# Reset to Core Formation (realm_index = 2)
	s.player.realm_index = 2
	s.player.age = 80.0
	s.player.skills[Alchemy.SKILL] = {"level": 6, "xp": 0.0}

	# 2. unsafe_location (wilderness and cycling secret realm)
	s.db.put("places", {"id": "wild_test_p", "name": "Hoang Dã", "type": "hoang_da", "kind": "wild", "density": 1.0, "danger": 2, "market": false, "bounties": false, "links": []})
	s.player.location_id = "wild_test_p"
	var r_unsafe: Dictionary = s.retreat_until_ripe("truc_co_dan")
	assert_false(bool(r_unsafe.ok))
	assert_eq(str(r_unsafe.code), "unsafe_location")
	s.player.location_id = s.player.home_id

	# 3. insufficient_focus_time (season_time_used > 0.50 refuses; == 0.50 passes focus gate)
	s.season_time_used = 0.60
	var r_focus: Dictionary = s.retreat_until_ripe("truc_co_dan")
	assert_false(bool(r_focus.ok))
	assert_eq(str(r_focus.code), "insufficient_focus_time")
	s.season_time_used = 0.0

	# 4. missing_non_growing_prereq: (a) low dan_dao, (b) unaffordable fuel, (c) zero aging herbs
	s.player.skills[Alchemy.SKILL] = {"level": 0, "xp": 0.0}
	var r_low_skill: Dictionary = s.retreat_until_ripe("ngung_nguyen_dan")
	assert_false(bool(r_low_skill.ok))
	assert_eq(str(r_low_skill.code), "missing_non_growing_prereq")
	s.player.skills[Alchemy.SKILL] = {"level": 7, "xp": 0.0}
	s.player.linh_thach = 0
	var r_low_fuel: Dictionary = s.retreat_until_ripe("hoang_long_dan")
	assert_false(bool(r_low_fuel.ok))
	assert_eq(str(r_low_fuel.code), "missing_non_growing_prereq", "unaffordable non-breakthrough fuel refused")
	s.player.linh_thach = 10000
	var r_no_herbs: Dictionary = s.retreat_until_ripe("truc_co_dan")
	assert_false(bool(r_no_herbs.ok))
	assert_eq(str(r_no_herbs.code), "missing_non_growing_prereq", "no planted/aging herbs refused")

	# 5. already_ripe (scoped strictly to virtual pool; owning a prior pill does NOT trigger already_ripe!)
	_add_herb(s, "hoang_tinh_sam", 40.0, 0)
	_add_herb(s, "hoang_tinh_sam", 40.0, 1)
	_add_herb(s, "hoa_linh_chi", 5.0, 2)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	var r_ripe: Dictionary = s.retreat_until_ripe("truc_co_dan")
	assert_false(bool(r_ripe.ok))
	assert_eq(str(r_ripe.code), "already_ripe")

	# Holding a prior breakthrough pill while growing a backup recipe does NOT trigger already_ripe!
	_clear_herbs(s)
	s.alchemy.add_pills(s.player, "truc_co_dan", 1, 1)
	_add_herb(s, "hoang_tinh_sam", 39.0, 0)
	_add_herb(s, "hoang_tinh_sam", 39.0, 1)
	_add_herb(s, "hoa_linh_chi", 5.0, 2)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	var pv_backup: Dictionary = s.preview_retreat_until_ripe("truc_co_dan")
	assert_true(bool(pv_backup.ok), "prior held pill never blocks backup retreat_until_ripe")

	# 6. zero_herb_growth (via -500% herb_growth_pct debuff -> h == 0.0 regardless of perks/origin bonuses)
	s.player.interaction_buffs.append({"stat": "herb_growth_pct", "value": -500.0, "expires_season": s.season_index() + 40, "source": "curse"})
	var r_zero_h: Dictionary = s.retreat_until_ripe("truc_co_dan")
	assert_false(bool(r_zero_h.ok))
	assert_eq(str(r_zero_h.code), "zero_herb_growth")
	s.player.interaction_buffs.clear()

	assert_eq(s.season_index(), start_si, "all 6 pre-flight refusals spent 0 seasons")
	assert_near(s.player.age, 80.0, 1e-6, "0 aging on refusals")
	s.shutdown()


func test_ac3_bottleneck_retreat_with_cap12_cap7_warmup_and_zero_auto_harvest() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)
	# Core Formation bottleneck (realm_index = 2, great perfection, full bar)
	var c: Character = s.player
	c.realm_index = 2
	var band: Array = Ladder.band(s.gd, 2)
	c.level = int(band[1])
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = Ladder.bar_cost(s.gd, 2)
	c.age = 120.0
	c.skills[Alchemy.SKILL] = {"level": 7, "xp": 0.0}
	c.grant_capability(7)    # 0.75x closed-door aging starting Season 2
	c.grant_capability(12)   # 0.5x unplanted bag aging
	assert_true(CultivationRules.at_bottleneck(c, s.gd), "precondition: at Core Formation bottleneck")

	# Recipe: truc_co_dan (2 x hoang_tinh_sam >= 40y + hoa >= 11).
	# Plot 0: hoang_tinh_sam at 39.0y (needs 1.0y = 4 seasons at h=1.0).
	# Bag (Cap #12 @ 0.5x): hoang_tinh_sam at 39.5y (needs 0.5y / 0.5 = 1.0y = 4 seasons!).
	# Plot 1: hoa_linh_chi at 4.0y (1.0y -> 5.0y, val 10) + bag hoa_linh_chi at 0.5y -> reaches >= 1.0y (val 2) -> total >= 12 >= 11!
	var p0_id: String = _add_herb(s, "hoang_tinh_sam", 39.0, 0)
	var bag_main_id: String = _add_herb(s, "hoang_tinh_sam", 39.5, -1)
	var p1_id: String = _add_herb(s, "hoa_linh_chi", 4.0, 1)
	_add_herb(s, "hoa_linh_chi", 1.0, -1)   # val 2 (at 1.0y), combined with plot 1 (val 10 at 5.0y) >= 11
	s.sync_player()

	var pv: Dictionary = GameQuery.preview(s, "retreat_until_ripe", {"recipe_id": "truc_co_dan"})
	assert_true(bool(pv.ok), "preview succeeds: %s" % str(pv))
	assert_eq(str(pv.target_mode), "recipe_ripe")
	assert_eq(int(pv.projected_seasons_total), 4, "exact 4 seasons projected with planted + Cap #12 bag herb")

	# Drive via multi_begin / multi_step and verify Season-1 warm-up (1.0x aging) vs Season 2+ (Cap #7 0.75x)
	var beg: Dictionary = s.multi_begin("retreat_until_ripe", {"recipe_id": "truc_co_dan"})
	assert_true(bool(beg.ok), "multi_begin succeeded")
	var age0: float = c.age
	var st1: Dictionary = s.multi_step()
	assert_true(bool(st1.ok) and not bool(st1.done), "season 1 did not stop on already-at-bottleneck")
	assert_near(c.age - age0, 0.25, 1e-6, "Season-1 warm-up ages 1.0x (0.25y) even with Cap #7")
	if bool(st1.get("paused", false)) and str(st1.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st1 = s.multi_continue()

	var age1: float = c.age
	var st2: Dictionary = s.multi_step()
	assert_true(bool(st2.ok) and not bool(st2.done))
	assert_near(c.age - age1, 0.25 * 0.75, 1e-6, "Season 2+ applies Cap #7 0.75x aging (0.1875y)")
	if bool(st2.get("paused", false)) and str(st2.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st2 = s.multi_continue()

	var st3: Dictionary = s.multi_step()
	assert_true(bool(st3.ok) and not bool(st3.done))
	if bool(st3.get("paused", false)) and str(st3.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st3 = s.multi_continue()

	var st4: Dictionary = s.multi_step()
	if bool(st4.get("paused", false)) and str(st4.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st4 = s.multi_continue()
	assert_true(bool(st4.ok) and bool(st4.done), "completes at exact season K = 4")
	assert_eq(str(st4.stop_reason), "done")
	assert_eq(str(st4.done_reason), "recipe_ripe")
	assert_eq(int(st4.elapsed_seasons), 4)
	assert_true(st4.digest is Dictionary and not Array((st4.digest as Dictionary).get("lines", [])).is_empty(), "seclusion digest emitted")
	# Zero auto-harvest check: planted herbs stay in their plots!
	assert_eq(int(s.db.get_record("items", p0_id).get("plot", -1)), 0, "plot 0 NOT auto-harvested")
	assert_eq(int(s.db.get_record("items", p1_id).get("plot", -1)), 1, "plot 1 NOT auto-harvested")
	assert_true(float(s.db.get_record("items", bag_main_id).get("age", 0.0)) >= 40.0 - 1e-6, "Cap #12 bag herb reached 40y")
	s.shutdown()


func test_ac3_batch_ripe_3_plot_4_herb_hoa_anh_dan() -> void:
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)
	var c: Character = s.player
	c.realm_index = 2   # Core Formation -> Hóa Anh Đan (4 x anh_tam_lien >= 60y + hoa >= 11)
	c.age = 120.0
	c.skills[Alchemy.SKILL] = {"level": 7, "xp": 0.0}
	# 3 plots hold 3 anh_tam_lien at 58.0y (needs 2.0y = 8 seasons) + companion already held
	var p0: String = _add_herb(s, "anh_tam_lien", 58.0, 0)
	var p1: String = _add_herb(s, "anh_tam_lien", 58.0, 1)
	var p2: String = _add_herb(s, "anh_tam_lien", 58.0, 2)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	s.sync_player()

	var pv: Dictionary = s.preview_retreat_until_ripe("hoa_anh_dan")
	assert_true(bool(pv.ok), "3-plot / 4-herb preview enters batch_ripe: %s" % str(pv))
	assert_eq(str(pv.target_mode), "batch_ripe")
	assert_eq(int(pv.projected_seasons_total), 8)
	assert_true(str(pv.batch_note).contains("3/4"), "batch note explains 3/4 wave: %s" % str(pv.batch_note))

	var res: Dictionary = s.retreat_until_ripe("hoa_anh_dan", {"keep_paused": true})
	var b_guard: int = 0
	while bool(res.get("paused", false)) and b_guard < 16:
		b_guard += 1
		var sr: String = str(res.get("stop_reason", ""))
		if sr == "blocking_event":
			if s.has_pending_event():
				s.choose(0)
			if s.has_pending_mercy():
				s.choose_mercy(false)
		elif sr == "done":
			break
		var c_res: Dictionary = s.multi_continue()
		if bool(c_res.get("done", false)):
			res = c_res
			break
		while not bool(res.get("done", false)) and b_guard < 40:
			b_guard += 1
			res = s.multi_step()
			if bool(res.get("paused", false)) or bool(res.get("done", false)):
				break
	assert_true(bool(res.get("ok", false)) and bool(res.get("done", false)), "batch_ripe finished: %s" % str(res))
	assert_eq(str(res.get("stop_reason", "")), "done")
	assert_eq(str(res.get("done_reason", "")), "batch_ripe", "wakes on batch_ripe instead of burning 200 seasons")
	assert_eq(int(res.get("elapsed_seasons", 0)), 8)
	# Zero auto-harvest
	assert_eq(int(s.db.get_record("items", p0).get("plot", -1)), 0)
	assert_eq(int(s.db.get_record("items", p1).get("plot", -1)), 1)
	assert_eq(int(s.db.get_record("items", p2).get("plot", -1)), 2)
	s.shutdown()


func test_ac3_chunking_k_240_cap_reached_and_continue_no_warmup_retrigger() -> void:
	# Part A: Exact production cap_seasons = 200, K = 240 preview, Season-1/2 warm-up transition,
	# Season 200 cap_reached boundary, multi_continue() Chunk 2 (40 seasons), Season 201 no warm-up re-trigger,
	# and Season 240 recipe_ripe completion.
	var s := _session()
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)
	var c: Character = s.player
	c.realm_index = 2   # Core Formation bottleneck (L_cap = 500 -> plenty of lifespan for 60y!)
	var cf_band: Array = Ladder.band(s.gd, 2)
	c.level = int(cf_band[1])
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = Ladder.bar_cost(s.gd, 2)
	c.age = 100.0
	c.skills[Alchemy.SKILL] = {"level": 7, "xp": 0.0}
	c.grant_capability(7)   # 0.75x closed-door aging
	# Give 4 active plots via Earth purity 25 (+1 plot -> 4 plots)
	c.linh_can.elements = {"tho": 25.0}
	# 4 planted anh_tam_lien at 0.0y -> 60y = 240 seasons at h = 1.0, fit_growth = 1.0
	var p_ids: Array = []
	for p in 4:
		p_ids.append(_add_herb(s, "anh_tam_lien", 0.0, p))
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	s.sync_player()

	var pv: Dictionary = s.preview_retreat_until_ripe("hoa_anh_dan")
	assert_true(bool(pv.ok), "K=240 preview ok")
	assert_eq(int(pv.projected_seasons_total), 240, "projected_seasons_total == 240")
	assert_eq(int(pv.invocation_seasons), 200, "invocation_seasons capped at 200")
	assert_eq(int(pv.cap_seasons), 200, "cap_seasons == 200")
	assert_true(str(pv.chunk_note) != "", "chunk note populated for K > 200")

	var beg: Dictionary = s.multi_begin("retreat_until_ripe", {"recipe_id": "hoa_anh_dan", "lifespan_warn_acknowledged": true})
	assert_true(bool(beg.ok))
	assert_eq(int(beg.planned_seasons), 200)
	var age0: float = c.age
	var st1: Dictionary = s.multi_step()
	assert_true(bool(st1.ok))
	assert_near(c.age - age0, 0.25, 1e-6, "Season 1 warm-up ages 1.0x even with Cap #7")
	if bool(st1.get("paused", false)):
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		s.multi_continue()
	var age1: float = c.age
	var st2: Dictionary = s.multi_step()
	assert_true(bool(st2.ok))
	assert_near(c.age - age1, 0.25 * 0.75, 1e-6, "Season 2 applies Cap #7 0.75x aging")
	if bool(st2.get("paused", false)):
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		s.multi_continue()

	# Advance directly to Season 199 boundary (herbs at 49.75y) and step Season 200 live into cap_reached.
	s._multi_run["elapsed_seasons"] = 199
	s._multi_run["chunk_elapsed"] = 199
	for pid in p_ids:
		var rec: Dictionary = s.db.get_record("items", str(pid))
		rec["age"] = 49.75
		s.db.put("items", rec)
	var st200: Dictionary = s.multi_step()
	if bool(st200.get("paused", false)) and str(st200.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st200 = s.multi_continue()
	assert_eq(str(st200.get("stop_reason", "")), "done", "Chunk 1 stops with stop_reason == done at 200: %s" % str(st200))
	assert_eq(str(st200.get("done_reason", "")), "cap_reached", "Chunk 1 stops at 200 with done_reason == cap_reached")
	assert_eq(int(st200.get("elapsed_seasons", 0)), 200, "Chunk 1 ran 200 seasons")

	# Continue for Chunk 2: Season 201 MUST NOT re-trigger Season-1 warm-up (Cap #7 0.75x aging stays active!)
	var cont: Dictionary = s.multi_continue()
	assert_true(bool(cont.ok))
	assert_eq(int(cont.planned_seasons), 240, "Chunk 2 plans remaining 40 seasons (cumulative 240)")
	var age_before_201: float = c.age
	var st201: Dictionary = s.multi_step()
	assert_true(bool(st201.ok))
	assert_near(c.age - age_before_201, 0.25 * 0.75, 1e-6, "Season 201 keeps Cap #7 0.75x aging (no Season-1 warm-up re-trigger)")
	if bool(st201.get("paused", false)):
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		s.multi_continue()

	# Advance to Season 239 boundary (herbs at 59.75y) and step Season 240 live into recipe_ripe.
	s._multi_run["elapsed_seasons"] = 239
	s._multi_run["chunk_elapsed"] = 39
	for pid in p_ids:
		var rec2: Dictionary = s.db.get_record("items", str(pid))
		rec2["age"] = 59.75
		s.db.put("items", rec2)
	var st240: Dictionary = s.multi_step()
	if bool(st240.get("paused", false)) and str(st240.get("stop_reason", "")) == "blocking_event":
		if s.has_pending_event(): s.choose(0)
		if s.has_pending_mercy(): s.choose_mercy(false)
		st240 = s.multi_continue()
	assert_true(bool(st240.get("done", false)), "Chunk 2 finishes cleanly at 240: %s" % str(st240))
	assert_eq(str(st240.get("stop_reason", "")), "done")
	assert_eq(str(st240.get("done_reason", "")), "recipe_ripe")
	assert_eq(int(st240.get("elapsed_seasons", 0)), 240, "exact total 240 seasons across Chunk 1 + Chunk 2")
	s.shutdown()

	# Part B: Untouched end-to-end 2-chunk live loop (zero fast-forward) with cap_seasons = 4, K = 6.
	var s2 := _session()
	_clear_herbs(s2)
	_make_plain_home(s2)
	_set_realm_fe_clean(s2)
	var orig_max_y: int = int(s2.gd.session().closed_door.max_years)
	s2.gd.session().closed_door["max_years"] = 1   # cap_seasons = 4
	var c2: Character = s2.player
	c2.realm_index = 2
	c2.level = int(cf_band[1])
	c2.level_peak = c2.level
	c2.stage = Ladder.stage_of_level(s2.gd, c2.level)
	c2.tu_vi = Ladder.bar_cost(s2.gd, 2)
	c2.age = 100.0
	c2.skills[Alchemy.SKILL] = {"level": 7, "xp": 0.0}
	c2.grant_capability(7)
	c2.linh_can.elements = {"tho": 25.0}
	for p in 4:
		_add_herb(s2, "anh_tam_lien", 58.5, p)   # 1.5y = 6 seasons -> Chunk 1 (4) + Chunk 2 (2)
	_add_herb(s2, "hoa_linh_chi", 5.0, -1)
	_add_herb(s2, "hoa_linh_chi", 5.0, -1)
	s2.sync_player()

	var beg2: Dictionary = s2.multi_begin("retreat_until_ripe", {"recipe_id": "hoa_anh_dan", "lifespan_warn_acknowledged": true})
	assert_true(bool(beg2.ok) and int(beg2.projected_seasons_total) == 6 and int(beg2.invocation_seasons) == 4)
	var r2: Dictionary = {}
	for _k in 10:
		r2 = s2.multi_step()
		if bool(r2.get("paused", false)) and str(r2.get("stop_reason", "")) != "done":
			if s2.has_pending_event(): s2.choose(0)
			if s2.has_pending_mercy(): s2.choose_mercy(false)
			var cr: Dictionary = s2.multi_continue()
			if bool(cr.get("done", false)) or str(cr.get("done_reason", "")) == "cap_reached":
				r2 = cr
				break
		elif bool(r2.get("paused", false)) or bool(r2.get("done", false)):
			break
	assert_eq(str(r2.get("done_reason", "")), "cap_reached", "untouched Chunk 1 stops at cap_seasons = 4")
	assert_eq(int(r2.get("elapsed_seasons", 0)), 4)
	assert_true(bool(s2.multi_continue().ok))
	var a_pre5: float = c2.age
	var st5: Dictionary = s2.multi_step()
	assert_near(c2.age - a_pre5, 0.25 * 0.75, 1e-6, "untouched Season 5 keeps Cap #7 0.75x aging")
	var rf: Dictionary = st5
	for _k2 in 6:
		if bool(rf.get("done", false)):
			break
		if bool(rf.get("paused", false)):
			if s2.has_pending_event(): s2.choose(0)
			if s2.has_pending_mercy(): s2.choose_mercy(false)
			rf = s2.multi_continue()
			if bool(rf.get("done", false)):
				break
		rf = s2.multi_step()
	assert_true(bool(rf.get("done", false)) and str(rf.get("done_reason", "")) == "recipe_ripe")
	assert_eq(int(rf.get("elapsed_seasons", 0)), 6, "untouched 2-chunk retreat completes at exact K = 6")
	s2.gd.session().closed_door["max_years"] = orig_max_y
	s2.shutdown()


func test_ac3_mid_retreat_debuff_formula_i_rating_budget_and_boundary_stops_and_terminal() -> void:
	# Part A: Mid-retreat growth debuff overshoot preserves Formula I rating budget <= season_fight_budget (120)
	var s := _session(7202, "gia_toc", true)
	_clear_herbs(s)
	_make_plain_home(s)
	_set_realm_fe_clean(s)
	s.player.realm_index = 0
	s.player.age = 20.0
	s.player.skills[Alchemy.SKILL] = {"level": 2, "xp": 0.0}
	# 2 hoang_tinh_sam at 39.0y (4 seasons at h = 1.0) + companion ready
	_add_herb(s, "hoang_tinh_sam", 39.0, 0)
	_add_herb(s, "hoang_tinh_sam", 39.0, 1)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	_add_herb(s, "hoa_linh_chi", 5.0, -1)
	s.sync_player()

	var budget_cap: int = int(s.ratings.knob("season_fight_budget"))
	assert_eq(budget_cap, 120, "rated fixture season_fight_budget == 120")
	var beg: Dictionary = s.multi_begin("retreat_until_ripe", {"recipe_id": "truc_co_dan"})
	assert_true(bool(beg.ok))
	assert_eq(int(beg.planned_seasons), 4)

	var total_internal_budget: int = 0
	var st: Dictionary = {}
	for step_i in range(1, 24):
		if step_i == 2:
			# Apply mid-retreat -50% herb_growth_pct debuff -> extends ripening past initial planned_seasons = 4!
			s.player.interaction_buffs.append({"stat": "herb_growth_pct", "value": -50.0, "expires_season": s.season_index() + 20, "source": "debuff"})
		st = s.multi_step()
		if bool(st.get("paused", false)) and str(st.get("stop_reason", "")) == "blocking_event":
			if s.has_pending_event():
				s.choose(0)
			if s.has_pending_mercy():
				s.choose_mercy(false)
			st = s.multi_continue()
			if bool(st.get("done", false)):
				break
			continue
		if not bool(st.get("done", false)) and s._rating_batch != null:
			total_internal_budget += maxi(0, int(s._rating_batch.budget))
		if bool(st.get("done", false)):
			break
	assert_true(bool(st.get("done", false)) and str(st.get("done_reason", "")) == "recipe_ripe", "mid-retreat debuff still finishes on recipe_ripe: got %s" % str(st))
	assert_true(int(st.elapsed_seasons) > 4, "mid-retreat debuff extended ripening beyond initial 4 seasons (%d)" % int(st.elapsed_seasons))
	assert_true(total_internal_budget <= budget_cap, "Formula I internal budgets %d <= season_fight_budget %d" % [total_internal_budget, budget_cap])
	# After completion, idle _rating_batch was replanned at full budget (-1 / budget_cap)
	assert_true(s._rating_batch != null and int(s._rating_batch.budget) == budget_cap, "post-completion idle rating batch replanned at full budget")
	s.shutdown()

	# Part B: Boundary blocking_event & lifespan_warning pause cleanly without losing ripeness progress
	var sb := _session(7202, "tan_tu", false)
	_clear_herbs(sb)
	_make_plain_home(sb)
	_set_realm_fe_clean(sb)
	sb.player.realm_index = 0
	sb.player.skills[Alchemy.SKILL] = {"level": 2, "xp": 0.0}
	var ls_cap: float = CultivationRules.lifespan(sb.player, sb.gd, sb.sheet()).total
	sb.player.age = ls_cap * 0.90 - 0.10   # crosses <= 10% remaining lifespan on Season 1!
	var h0_id: String = _add_herb(sb, "hoang_tinh_sam", 39.25, 0)
	_add_herb(sb, "hoang_tinh_sam", 39.25, 1)
	_add_herb(sb, "hoa_linh_chi", 5.0, -1)
	_add_herb(sb, "hoa_linh_chi", 5.0, -1)
	sb.sync_player()

	var beg_ls: Dictionary = sb.multi_begin("retreat_until_ripe", {"recipe_id": "truc_co_dan", "lifespan_warn_acknowledged": false})
	assert_true(bool(beg_ls.ok))
	var st_ls1: Dictionary = sb.multi_step()
	assert_true(bool(st_ls1.paused), "paused on lifespan_warning crossing")
	assert_eq(str(st_ls1.stop_reason), "lifespan_warning")
	assert_true(bool(st_ls1.lifespan_warn_triggered), "lifespan_warn_triggered emitted for #37 frontend")
	var age_after_1: float = float(sb.db.get_record("items", h0_id).get("age", 0.0))
	assert_near(age_after_1, 39.5, 1e-6, "ripeness progress preserved across pause")

	# Resume via multi_continue (latched -> does not loop on lifespan_warning!)
	assert_true(bool(sb.multi_continue().ok))
	# Inject a non-fatal blocking event at season 2 boundary
	var syn_ev := {"id": "ev_retreat_pause", "title": "Khách thăm", "text": "", "choices": [{"label": "Tiếp", "check": {"type": "none"}, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}}]}
	var st_ev: Dictionary = sb.multi_step({"boundary_event": syn_ev})
	assert_true(bool(st_ev.paused) and str(st_ev.stop_reason) == "blocking_event")
	assert_true(bool(sb.choose(0).ok), "resolve blocking event")
	assert_true(bool(sb.multi_continue().ok))
	var st_end: Dictionary = sb.multi_step()
	assert_true(bool(st_end.done) and str(st_end.done_reason) == "recipe_ripe", "finishes at exact season 3 after pauses")

	# Part C: Early-abort multi_end cancels/finishes starved _rating_batch and replans at full budget
	var sc := _session(7202, "gia_toc", true)
	_clear_herbs(sc)
	_make_plain_home(sc)
	_set_realm_fe_clean(sc)
	sc.player.realm_index = 0
	sc.player.age = 20.0
	sc.player.skills[Alchemy.SKILL] = {"level": 2, "xp": 0.0}
	_add_herb(sc, "hoang_tinh_sam", 35.0, 0)
	_add_herb(sc, "hoang_tinh_sam", 35.0, 1)
	_add_herb(sc, "hoa_linh_chi", 5.0, -1)
	_add_herb(sc, "hoa_linh_chi", 5.0, -1)
	sc.sync_player()
	var beg_c: Dictionary = sc.multi_begin("retreat_until_ripe", {"recipe_id": "truc_co_dan"})
	assert_true(bool(beg_c.ok), "Part C multi_begin ok")
	var st_stop: Dictionary = sc.multi_step({"player_stop": true})
	assert_true(bool(st_stop.paused) and str(st_stop.stop_reason) == "player_stop")
	assert_true(sc._rating_batch != null and int(sc._rating_batch.budget) < budget_cap, "mid-run batch had split budget")
	sc.multi_end({"replan_ratings": true})
	assert_true(sc._rating_batch != null and int(sc._rating_batch.budget) == budget_cap, "multi_end early-abort replanned at full budget")
	sc.shutdown()

	# Part D: Debug Terminal command support (plant_plan, apply_plan, retreat preview, retreat)
	_clear_herbs(sb)
	sb.player.age = 20.0
	_add_herb(sb, "hoang_tinh_sam", 39.75, 0)
	_add_herb(sb, "hoang_tinh_sam", 39.75, 1)
	_add_herb(sb, "hoa_linh_chi", 5.0, -1)
	_add_herb(sb, "hoa_linh_chi", 5.0, -1)
	sb.sync_player()
	var io := TerminalIO.new()
	io.color = false
	io.capture = true
	var app := TerminalApp.new(sb.gd, sb.llm, io)
	app.session = sb
	app.show_menu = false
	app.execute("plant_plan truc_co_dan")
	assert_true(Array(io.captured).any(func(l): return str(l).contains("Plant Plan")), "Debug Terminal plant_plan prints plan")
	io.captured = PackedStringArray()
	app.execute("retreat preview truc_co_dan")
	assert_true(Array(io.captured).any(func(l): return str(l).contains("Retreat preview")), "Debug Terminal retreat preview works")
	io.captured = PackedStringArray()
	app.execute("retreat truc_co_dan")
	assert_true(Array(io.captured).any(func(l): return str(l).contains("Retreat finished") or str(l).contains("Retreat paused")), "Debug Terminal retreat command runs")
	sb.shutdown()
