extends DaoTestSuite
## M1 Artifact Refining Story 002 (m1-ar-002):
## F1 failure-divider success_chance & Breakdown, F2 asymptotic fuel_cut & Unbound vs. Personal fuel,
## Rule 4 earth_fire_furnace two-step pre-guards & MapWorks.build mixed elements,
## decoupled pre-flight refusals (4a)-(4g), and two-stage minimal-overshoot knapsack picker.
## Spec: design/gdd/artifact-refining.md (Rules 2-5, Formulas F1-F3, F8, AC-AR-01..AC-AR-05).


func _make_char(opts: Dictionary = {}) -> Character:
	var c := Character.new()
	c.id = str(opts.get("id", "p1"))
	c.name = str(opts.get("name", "Refiner"))
	c.realm_index = int(opts.get("realm_index", 1))
	c.linh_thach = int(opts.get("linh_thach", 100000))
	c.thien_phu = {"ngo_tinh": int(opts.get("ngo_tinh", 50)), "khi_van": int(opts.get("khi_van", 50))}
	c.linh_can = LinhCan.new()
	var elems: Dictionary = opts.get("elements", {})
	for e in elems:
		c.linh_can.elements[str(e)] = float(elems[e])
	var skill_lv: int = int(opts.get("luyen_khi", 0))
	c.skills = {"luyen_khi": {"level": skill_lv, "xp": 0.0}}
	c.home_id = str(opts.get("home_id", ""))
	c.location_id = str(opts.get("location_id", c.home_id))
	c.season_time_used = float(opts.get("season_time_used", 0.0))
	if opts.has("npc_traits"):
		c.npc_traits = (opts["npc_traits"] as Dictionary).duplicate(true)
	return c


func _add_mat(db: WorldDB, items: ItemFactory, owner_id: String, tpl: String, qty: int, id_override: String = "", origin_market: String = "") -> String:
	var rec: Dictionary = items.material(tpl, qty)
	rec["owner_id"] = owner_id
	if origin_market != "":
		rec["origin_market"] = origin_market
	if id_override != "":
		rec["id"] = id_override
		db.put("items", rec)
		return id_override
	return db.add("items", rec)


func _abode_place(place_id: String, owner_id: String, grade: int, furnace_lv: int, dormant: Array = [], state: String = "open", left_flag: bool = false) -> Dictionary:
	var layer1_owner := {}
	if furnace_lv >= 0:
		var entry := {"level": furnace_lv, "unpaid": 0, "element": ""}
		if left_flag:
			entry["left"] = true
		layer1_owner["earth_fire_furnace"] = entry
	var order: Array = ["w:earth_fire_furnace"] if furnace_lv > 0 else []
	return {
		"id": place_id,
		"name": "Home Abode",
		"kind": "abode",
		"owner_id": owner_id,
		"qi": {
			"shares": {},
			"layer1": {owner_id: layer1_owner},
			"abode": {
				"owner": owner_id,
				"grade": grade,
				"unpaid": 0,
				"pending": 0,
				"state": state,
				"order": order,
				"dormant": dormant.duplicate(),
			},
		},
	}


func _step_map(b: Breakdown) -> Dictionary:
	var out := {}
	for st in b.to_dict().steps:
		out[str(st.label)] = st
	return out


func _pinned_v3_grade_game_data() -> GameData:
	# Explicitly pins items_artifacts.grades to the GDD F2 worked-example table
	# (value_mult [1, 2, 4, 9, 20], power_mult [1.0, 1.3, 1.7, 2.2, 3.0], weight [40, 30, 18, 9, 3])
	# so the 4,635 LT / 1,666 LT worked-example assertion stays deterministic even if m1-mk-001
	# switches live items_artifacts.json to Option A [1, 1.35, 1.9, 2.8, 4.0].
	var base_gd := game_data()
	var reg := DataRegistry.new()
	for k in base_gd.registry.files():
		reg.set_file(str(k), base_gd.registry.get_file(str(k)).duplicate(true))
	var af: Dictionary = reg.get_file("items_artifacts")
	af["grades"] = [
		{"id": "pham", "name": "Phàm phẩm", "rank": 0, "affixes": 0, "power_mult": 1.0, "value_mult": 1.0, "weight": 40},
		{"id": "ha", "name": "Hạ phẩm", "rank": 1, "affixes": 1, "power_mult": 1.3, "value_mult": 2.0, "weight": 30},
		{"id": "trung", "name": "Trung phẩm", "rank": 2, "affixes": 2, "power_mult": 1.7, "value_mult": 4.0, "weight": 18},
		{"id": "thuong", "name": "Thượng phẩm", "rank": 3, "affixes": 3, "power_mult": 2.2, "value_mult": 9.0, "weight": 9},
		{"id": "cuc", "name": "Cực phẩm", "rank": 4, "affixes": 4, "power_mult": 3.0, "value_mult": 20.0, "weight": 3},
	]
	reg.set_file("items_artifacts", af)
	var gd := GameData.new()
	gd.setup(reg)
	gd.freeze()
	return gd


# --- AC-1: F1 failure-divider p_refine Breakdown, rho_bonus_pp, & boundary clamps --------------

func test_ac1_f1_failure_divider_breakdown_rho_bonus_and_bounds() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	# Foundation Establishment fixture: L=3, Kim=60, Hoa=40, comprehension=50,
	# forge_scarred (+4) + home earth_fire_furnace L2 (+8) -> rs_total=12, diff_eff=60 (Tier 1)
	db.put("places", _abode_place("home1", "p1", 2, 2))
	var c := _make_char({
		"id": "p1",
		"realm_index": 1,
		"luyen_khi": 3,
		"ngo_tinh": 50,
		"elements": {"kim": 60.0, "hoa": 40.0},
		"home_id": "home1",
		"location_id": "home1",
		"npc_traits": {"path": ["forge_scarred"]},
	})
	var sh := StatSheet.build(c, gd, db, null)
	assert_near(sh.total("refining_success"), 4.0, 1e-6, "forge_scarred grants +4 refining_success")
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 2, "active home L2 furnace")

	# Custom Forging at rho=1.0 and rho=2.0 -> 83.2143% (83.2% +- 0.1%), rho_bonus_pp == 0
	var b_fe := ref.success_chance(c, sh, 1, {"op": Refinery.OP_CUSTOM, "rho": 2.0})
	assert_near(b_fe.total, 83.2143, 0.1, "Foundation Establishment fixture == 83.2% +- 0.1%")
	assert_near(ref.success_prob(c, sh, 1, {"op": Refinery.OP_CUSTOM, "rho": 2.0}), 0.832143, 0.001, "p_refine probability == 0.8321")
	var steps := _step_map(b_fe)
	assert_true(steps.has("difficulty"), "Breakdown has unpolluted 'difficulty' step")
	assert_true(steps.has("khi_dao"), "Breakdown has unpolluted 'khi_dao' step")
	assert_true(steps.has("ngo_tinh"), "Breakdown has unpolluted 'ngo_tinh' step")
	assert_true(steps.has("kim_purity"), "Breakdown has unpolluted 'kim_purity' step")
	assert_true(steps.has("hoa_purity"), "Breakdown has unpolluted 'hoa_purity' step")
	assert_true(steps.has("refining_success"), "Breakdown has unpolluted 'refining_success' failure-divider step")
	assert_false(steps.has("rho_bonus"), "Custom Forging emits no rho_bonus even at rho=2.0")
	assert_near(float(steps["difficulty"].value), 40.0, 1e-6, "100 - 60 = 40")
	assert_near(float(steps["khi_dao"].value), 18.0, 1e-6, "3 * 6.0 = 18")
	assert_near(float(steps["ngo_tinh"].value), 5.0, 1e-6, "50 * 0.1 = 5")
	assert_near(float(steps["kim_purity"].value), 15.0, 1e-6, "60 * 0.25 = 15")
	assert_near(float(steps["hoa_purity"].value), 3.2, 1e-6, "40 * 0.08 = 3.2")
	assert_near(float(steps["refining_success"].value), 18.8 - 18.8 / 1.12, 1e-4, "failure-divider gain")

	# rho_bonus_pp == 0 on Custom & Mode A; +5.55 at rho=2.0 and +15.0 cap at rho=10.0 on Named/Tier Raise/Mode B
	assert_near(ref.rho_bonus_pp(Refinery.OP_CUSTOM, 2.0), 0.0, 1e-9, "Custom rho_bonus_pp == 0")
	assert_near(ref.rho_bonus_pp(Refinery.OP_TEMPER_A, 2.0), 0.0, 1e-9, "Mode A rho_bonus_pp == 0")
	for op in [Refinery.OP_NAMED, Refinery.OP_TIER_RAISE, Refinery.OP_COMMISSION, Refinery.OP_TEMPER_B]:
		assert_near(ref.rho_bonus_pp(op, 2.0), 5.5452, 0.05, "%s rho=2.0 -> +5.55 pp" % op)
		assert_near(ref.rho_bonus_pp(op, 10.0), 15.0, 1e-6, "%s rho=10.0 -> +15.0 pp cap" % op)
		var b_rho := ref.success_chance(c, sh, 1, {"op": op, "grade": 1, "rho": 2.0})
		var sm := _step_map(b_rho)
		assert_true(sm.has("rho_bonus"), "%s includes rho_bonus step at rho=2.0" % op)
		assert_near(float(sm["rho_bonus"].value), 5.5452, 0.05, "%s rho_bonus step value" % op)

	# Live minimum: L=0, Kim=0, Hoa=0, comprehension=1 (effective_talent_min=1), rs_total=-50
	var c_min := _make_char({"id": "pmin", "realm_index": 4, "luyen_khi": 0, "ngo_tinh": 1, "elements": {}})
	var sh_min := StatSheet.build(c_min, gd, db, null)
	sh_min.add_mod("Curse", "refining_success", -50.0)
	assert_near(sh_min.effective("ngo_tinh", c_min), 1.0, 1e-6, "live effective_talent_min == 1")
	assert_near(sh_min.total("refining_success"), -50.0, 1e-6, "negative refining_success == -50")

	var b_t4 := ref.success_chance(c_min, sh_min, 4, {"op": Refinery.OP_CUSTOM})
	assert_false(is_nan(b_t4.total), "negative rs_total never produces NaN")
	assert_near(b_t4.total, 10.1, 1e-5, "live min at diff_eff=90 -> 10.1% (divisor floored at 1.0)")
	assert_near(b_t4.total / 100.0, 0.101, 1e-6, "p_refine == 0.101")

	# Synthetic comprehension=0 yields 10.0% at diff_eff=90
	var b_syn := ref.success_chance_from_inputs(90.0, 0, 0.0, 0.0, 0.0, -50.0, 1.0, Refinery.OP_CUSTOM)
	assert_near(b_syn.total, 10.0, 1e-6, "synthetic comprehension=0 at diff_eff=90 -> 10.0%")

	# diff_eff=100 (Tier 4 Grade-2 Named Blueprint: 90 + 10 = 100) clamps cleanly to 5.0% (0.05)
	var b_floor := ref.success_chance(c_min, sh_min, 4, {"op": Refinery.OP_NAMED, "grade": 2, "rho": 1.0})
	assert_false(is_nan(b_floor.total), "floor clamp has no NaN")
	assert_near(b_floor.total, 5.0, 1e-6, "diff_eff=100 clamps to 5.0%")
	var floor_steps := _step_map(b_floor)
	assert_true(floor_steps.has("clamp"), "floor clamp recorded in structured Breakdown")
	assert_eq(str(floor_steps["clamp"].clamped_side), "floor", "clamped_side == floor")

	# High-skill (L=9, Kim=100, Hoa=50, comprehension=50, diff_eff=40) clamps cleanly to 95.0% (0.95)
	var c_hi := _make_char({"id": "phi", "realm_index": 4, "luyen_khi": 9, "ngo_tinh": 50, "elements": {"kim": 100.0, "hoa": 50.0}})
	var sh_hi := StatSheet.build(c_hi, gd, db, null)
	var b_ceil := ref.success_chance(c_hi, sh_hi, 0, {"op": Refinery.OP_CUSTOM})
	assert_false(is_nan(b_ceil.total), "ceil clamp has no NaN")
	assert_near(b_ceil.total, 95.0, 1e-6, "high-skill clamps to 95.0%")
	var ceil_steps := _step_map(b_ceil)
	assert_true(ceil_steps.has("clamp"), "ceil clamp recorded in structured Breakdown")
	assert_eq(str(ceil_steps["clamp"].clamped_side), "ceil", "clamped_side == ceil")


# --- AC-2: Asymptotic fuel_cut, Unbound vs. Personal fuel, furnace pre-guards, MapWorks, seat --

func test_ac2_asymptotic_fuel_cut_and_unbound_vs_personal_fuel() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	# Refiner A (Kim=80, Hoa=0) vs. Refiner B (Kim=0, Hoa=80), Tier 1 Phi Kiem (L=2, avg_r=2.0, rho=1.0)
	var c_a := _make_char({"id": "ra", "realm_index": 1, "luyen_khi": 2, "ngo_tinh": 50, "elements": {"kim": 80.0}})
	var c_b := _make_char({"id": "rb", "realm_index": 1, "luyen_khi": 2, "ngo_tinh": 50, "elements": {"hoa": 80.0}})
	var sh_a := StatSheet.build(c_a, gd, db, null)
	var sh_b := StatSheet.build(c_b, gd, db, null)

	var b_a := ref.success_chance(c_a, sh_a, 1)
	var b_b := ref.success_chance(c_b, sh_b, 1)
	assert_near(float(_step_map(b_a)["kim_purity"].value), 20.0, 1e-6, "Refiner A Kim +20.0 pp")
	assert_near(float(_step_map(b_b)["hoa_purity"].value), 6.4, 1e-6, "Refiner B Hoa +6.4 pp")
	assert_true(b_a.total > b_b.total, "Primary Metal refiner has higher success than Fire refiner")

	var cut_a: float = ref.fuel_cut(c_a.linh_can.purity("hoa"), 0)
	var cut_b: float = ref.fuel_cut(c_b.linh_can.purity("hoa"), 0)
	assert_near(cut_a, 0.0, 1e-9, "Refiner A fuel_cut == 0.00%")
	assert_near(cut_b, 0.40 * (0.24 / 0.54), 0.0005, "Refiner B fuel_cut == 17.78% +- 0.05%")
	assert_true(ref.fuel_cost("phi_kiem", 1, c_b, sh_b) < ref.fuel_cost("phi_kiem", 1, c_a, sh_a), "Fire fuel cut lowers fuel cost")

	# Strict asymptotic ceiling < 0.40 even at extreme Hoa=1000, furnace=100
	var cut_extreme: float = ref.fuel_cut(1000.0, 100)
	assert_true(cut_extreme > 0.35 and cut_extreme < 0.40, "asymptotic fuel_cut %.5f strictly < 0.40" % cut_extreme)

	# Worked example (pinned [1, 2, 4, 9, 20] grade table — immune to future Option A table swap):
	# Tier 2 Phi Kiem: base_value=20, L=6, avg_r=3.0, rho=2.0, Hoa=60, home furnace L2 -> fc=17.78%, rgc=0, not forge_scarred
	var pinned_gd := _pinned_v3_grade_game_data()
	var pinned_db := WorldDB.new()
	pinned_db.put("places", _abode_place("home_t2", "p_t2", 3, 2))
	var pinned_ref := Refinery.new(pinned_gd, pinned_db, ItemFactory.new(pinned_gd))
	var c_t2 := _make_char({
		"id": "p_t2",
		"realm_index": 2,
		"luyen_khi": 6,
		"elements": {"hoa": 60.0},
		"home_id": "home_t2",
		"location_id": "home_t2",
	})
	var sh_t2 := StatSheet.build(c_t2, pinned_gd, pinned_db, null)
	var fuel_unbound_pinned: int = pinned_ref.fuel_cost("phi_kiem", 2, c_t2, sh_t2, {"bound": false, "avg_rarity": 3.0, "rho": 2.0})
	var fuel_personal_pinned: int = pinned_ref.fuel_cost("phi_kiem", 2, c_t2, sh_t2, {"bound": true, "avg_rarity": 3.0, "rho": 2.0})
	var pinned_cap: int = pinned_ref.grade_cap(2, 6, 3.0, 0.0)
	var pinned_s: float = pinned_ref.grade_heat(2, 2.0, 3.0, 0.0, 2)
	var pinned_ex: Dictionary = pinned_ref.expected_grade_mults(pinned_cap, pinned_s, false)
	var pinned_fc: float = pinned_ref.fuel_cut(60.0, 2)
	var expected_unbound_pinned: int = Refinery.ceil_pos(20.0 * 60.0 * float(pinned_ex.e_mult_pre_crit) * pinned_ref.unbound_fuel_rate(2) * (1.0 - pinned_fc))
	assert_near(pinned_ref.unbound_fuel_rate(2), 0.58, 1e-9, "Tier 2 smoothed Unbound fuel rate == 0.58")
	assert_eq(fuel_unbound_pinned, expected_unbound_pinned, "Tier 2 Phi Kiem Unbound fuel matches smoothed 0.58 rate (pinned [1,2,4,9,20])")
	assert_eq(fuel_personal_pinned, 1666, "Tier 2 Phi Kiem Personal Soul-Imprint fuel == 1,666 LT (pinned)")

	# Dynamic check against live game_data() verifying Refinery reads gd.artifacts_file()["grades"] dynamically
	db.put("places", _abode_place("home_t2_live", "p_t2", 3, 2))
	c_t2.home_id = "home_t2_live"
	c_t2.location_id = "home_t2_live"
	var sh_t2_live := StatSheet.build(c_t2, gd, db, null)
	var cap_live: int = ref.grade_cap(2, 6, 3.0, 0.0)
	var s_live: float = ref.grade_heat(2, 2.0, 3.0, 0.0, 2)
	var ex_live: Dictionary = ref.expected_grade_mults(cap_live, s_live, false)
	var fc_live: float = ref.fuel_cut(60.0, 2)
	var expected_unb_live: int = Refinery.ceil_pos(20.0 * 60.0 * float(ex_live.e_mult_pre_crit) * ref.unbound_fuel_rate(2) * (1.0 - fc_live))
	var expected_per_live: int = Refinery.ceil_pos(20.0 * 60.0 * float(ex_live.e_power_pre_crit) * float(ref.config().personal_fuel_rate) * (1.0 - fc_live))
	assert_eq(ref.fuel_cost("phi_kiem", 2, c_t2, sh_t2_live, {"bound": false, "avg_rarity": 3.0, "rho": 2.0}), expected_unb_live, "live dynamic Unbound fuel matches grade table")
	assert_eq(ref.fuel_cost("phi_kiem", 2, c_t2, sh_t2_live, {"bound": true, "avg_rarity": 3.0, "rho": 2.0}), expected_per_live, "live dynamic Personal fuel matches grade table")


func test_ac2_furnace_pre_guards_map_works_mixed_and_seat_forge() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	# Edge case: home_id == "" returns 0 without indexing missing place records
	var c_homeless := _make_char({"id": "ph0", "home_id": "", "location_id": "some_city"})
	assert_eq(Refinery.furnace_level_eff(gd, db, c_homeless), 0, "empty home_id returns 0")

	# Active L2 at home
	db.put("places", _abode_place("home_l2", "p_f", 1, 2))
	var c := _make_char({"id": "p_f", "realm_index": 2, "home_id": "home_l2", "location_id": "home_l2"})
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 2, "at home active L2 -> 2")
	assert_near(float(2) * float(ref.config().furnace_success_per_level), 8.0, 1e-6, "L2 -> +8 rs")
	assert_near(ref.grade_heat(2, 1.0, 3.0, 0.0, 2) - 1.0, 0.16, 1e-6, "L2 -> +0.16 s")
	assert_near(ref.fuel_cut_raw(0.0, 2), 0.06, 1e-6, "L2 -> +0.06 fuel_cut_raw")

	# Uncapped L10 on Grade-1 abode (> free_level 3)
	db.put("places", _abode_place("home_l10", "p_f", 1, 10))
	c.home_id = "home_l10"
	c.location_id = "home_l10"
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 10, "Grade-1 abode L10 -> uncapped 10")
	assert_near(float(10) * float(ref.config().furnace_success_per_level), 40.0, 1e-6, "L10 -> +40 rs")
	assert_near(ref.grade_heat(2, 1.0, 3.0, 0.0, 10) - 1.0, 0.80, 1e-6, "L10 -> +0.80 s")
	assert_near(ref.fuel_cut_raw(0.0, 10), 0.30, 1e-6, "L10 -> +0.30 fuel_cut_raw")

	# Away from home (even with Capability #14 Portable Cave Abode!) -> 0
	c.location_id = "other_place"
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 0, "away from home -> 0")
	c.grant_capability(14)
	assert_true(c.has_capability(14), "Capability #14 granted")
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 0, "away from home with Cap #14 still -> 0")

	# left == true with EMPTY home_rec (abode state == "left") -> 0 (pre-guard stops before CaveAbode.eff_level!)
	db.put("places", _abode_place("home_left", "p_f", 1, 5, [], "left", true))
	c.home_id = "home_left"
	c.location_id = "home_left"
	assert_true(CaveAbode.home_rec(db.get_record("places", "home_left").qi, "p_f").is_empty(), "left abode has empty home_rec")
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 0, "left == true with empty home_rec -> 0")

	# level == 0 (Faded) -> 0
	db.put("places", _abode_place("home_faded", "p_f", 1, 0))
	c.home_id = "home_faded"
	c.location_id = "home_faded"
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 0, "level == 0 (Faded) -> 0")

	# Dormant -> 0
	db.put("places", _abode_place("home_dormant", "p_f", 1, 4, ["w:earth_fire_furnace"]))
	c.home_id = "home_dormant"
	c.location_id = "home_dormant"
	assert_eq(Refinery.furnace_level_eff(gd, db, c), 0, "Dormant -> 0")

	# MapWorks.build mixed ["hoa", "kim"] for earth_fire_furnace; refuses Water ("thuy")
	var build_db := WorldDB.new()
	var build_place := _abode_place("abode_build", "pb", 3, -1)
	build_db.put("places", build_place)
	var cb := _make_char({"id": "pb", "realm_index": 2, "linh_thach": 50000, "home_id": "abode_build", "location_id": "abode_build"})

	# Only Water material han_ngoc (R2, thuy) -> refused
	_add_mat(build_db, items, "pb", "han_ngoc", 5, "water_stack")
	var r_water: Dictionary = MapWorks.build(gd, build_db, cb, build_db.get_record("places", "abode_build"), "earth_fire_furnace")
	assert_false(bool(r_water.ok), "earth_fire_furnace refuses Water (thuy) materials")
	assert_eq(cb.linh_thach, 50000, "no stones spent on Water refusal")
	assert_eq(int(build_db.get_record("items", "water_stack").qty), 5, "han_ngoc untouched on refusal")

	# Level 1 with 1x xich_dong (hoa, R2) succeeds
	_add_mat(build_db, items, "pb", "xich_dong", 2, "hoa_stack")
	_add_mat(build_db, items, "pb", "huyen_thiet", 1, "kim_stack")
	var r_l1: Dictionary = MapWorks.build(gd, build_db, cb, build_db.get_record("places", "abode_build"), "earth_fire_furnace")
	assert_true(bool(r_l1.ok), "L1 earth_fire_furnace build succeeds: %s" % str(r_l1.lines))
	# Level 2 needs 2 units -> remaining 1x xich_dong (hoa) + 1x huyen_thiet (kim) mixed!
	var r_l2: Dictionary = MapWorks.build(gd, build_db, cb, build_db.get_record("places", "abode_build"), "earth_fire_furnace")
	assert_true(bool(r_l2.ok), "L2 earth_fire_furnace accepts mixed hoa+kim materials: %s" % str(r_l2.lines))
	assert_eq(Refinery.furnace_level_eff(gd, build_db, cb), 2, "built L2 furnace reads eff_level == 2")
	assert_eq(int(build_db.get_record("items", "water_stack").qty), 5, "han_ngoc still untouched")

	# Seat artifact_forge L2 contributes +6 refining_success ONCE via StatSheet (no duplicate bonus)
	var seat_db := WorldDB.new()
	seat_db.put("places", {"id": "seat1", "name": "Forge Sect Seat", "kind": "great_seat", "sect_id": "s1", "qi": {"shares": {}}})
	seat_db.put("sects", {"id": "s1", "name": "Kiếm Tông", "hq_place_id": "seat1", "halls": {"artifact_forge": 2}})
	var cs := _make_char({"id": "ps", "realm_index": 1, "luyen_khi": 3, "ngo_tinh": 50, "elements": {"kim": 40.0}, "location_id": "seat1"})
	cs.sect_id = "s1"
	var sh_seat := StatSheet.build(cs, gd, seat_db, null)
	assert_near(sh_seat.total("refining_success"), 6.0, 1e-6, "L2 artifact_forge seat adds +6 via StatSheet")
	var seat_ref := Refinery.new(gd, seat_db, items)
	var b_seat := seat_ref.success_chance(cs, sh_seat, 1)
	# Expected: p_base = 100 - 60 + 18 + 5 + 10 = 73.0; fail = 27.0; div = 1.06 -> 100 - 27/1.06 = 74.5283
	assert_near(b_seat.total, 100.0 - 27.0 / 1.06, 1e-4, "L2 artifact_forge contributes +6 once with zero duplicate bonus")


# --- AC-3: Decoupled single-gate pre-flight refusals (4a)-(4g) with zero mutation --------------

func _assert_refused_without_mutation(
	ref: Refinery,
	db: WorldDB,
	c: Character,
	sh: StatSheet,
	base_id: String,
	tier: int,
	opts: Dictionary,
	expected_code: String,
	label: String
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var state_before: int = rng.state
	var db_before: String = JSON.stringify(db.to_dict())
	var lt_before: int = c.linh_thach
	var skills_before: String = JSON.stringify(c.skills)
	var stu_before: float = c.season_time_used

	var ck: Dictionary = ref.check(c, base_id, tier, sh, opts)
	assert_false(bool(ck.ok), "%s: check() refused" % label)
	assert_eq(str(ck.get("code", "")), expected_code, "%s: refusal code == %s (got %s, reason=%s)" % [label, expected_code, str(ck.get("code", "")), str(ck.get("reason", ""))])
	assert_false(str(ck.get("reason", "")).is_empty(), "%s: explicit refusal reason present" % label)

	var r: Dictionary = ref.refine(c, sh, rng, base_id, tier, opts)
	assert_false(bool(r.ok), "%s: refine() refused" % label)
	assert_eq(JSON.stringify(db.to_dict()), db_before, "%s: WorldDB byte-identical" % label)
	assert_eq(c.linh_thach, lt_before, "%s: linh_thach unchanged" % label)
	assert_eq(JSON.stringify(c.skills), skills_before, "%s: skills unchanged" % label)
	assert_eq(c.season_time_used, stu_before, "%s: season_time_used unchanged" % label)
	assert_eq(rng.state, state_before, "%s: rng.state unchanged (0 draws)" % label)


func test_ac3_decoupled_preflight_refusals_and_zero_mutation() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)

	# Helper to build a fresh 100%-valid Tier 1 baseline setup
	var make_valid := func() -> Dictionary:
		var db := WorldDB.new()
		var c := _make_char({"id": "p1", "realm_index": 2, "luyen_khi": 4, "linh_thach": 50000, "season_time_used": 0.0})
		var m_r2: String = _add_mat(db, items, "p1", "huyen_thiet", 5, "m_r2")   # 5 * 35 = 175 >= 120 (T1)
		var m_r1: String = _add_mat(db, items, "p1", "tinh_thiet", 5, "m_r1")    # R1 (15 each)
		var m_ore: String = _add_mat(db, items, "p1", "linh_thach_khoang", 5, "m_ore")
		var sh := StatSheet.build(c, gd, db, null)
		var ref := Refinery.new(gd, db, items)
		return {"db": db, "c": c, "sh": sh, "ref": ref, "m_r2": m_r2, "m_r1": m_r1, "m_ore": m_ore}

	# Sanity check: baseline passes cleanly
	var base_ok: Dictionary = make_valid.call()
	assert_true(bool(base_ok.ref.check(base_ok.c, "phi_kiem", 1, base_ok.sh, {"materials": [{"id": "m_r2", "take": 4}]}).ok), "valid baseline passes")

	# (4a) tier > c.realm_index, tier < 0, tier > 4
	var s4a: Dictionary = make_valid.call()
	s4a.c.realm_index = 0
	_assert_refused_without_mutation(s4a.ref, s4a.db, s4a.c, s4a.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "take": 4}]}, "realm_too_low", "4a tier > realm")
	s4a.c.realm_index = 4
	_assert_refused_without_mutation(s4a.ref, s4a.db, s4a.c, s4a.sh, "phi_kiem", -1, {"materials": [{"id": "m_r2", "take": 4}]}, "invalid_tier", "4a tier < 0")
	_assert_refused_without_mutation(s4a.ref, s4a.db, s4a.c, s4a.sh, "phi_kiem", 5, {"materials": [{"id": "m_r2", "take": 4}]}, "invalid_tier", "4a tier > 4")

	# (4b) Khí Đạo L < max(0, min_level[tier] - 1): Tier 2 has min_level=4 -> stretch min 3
	var s4b: Dictionary = make_valid.call()
	_add_mat(s4b.db, items, "p1", "han_thiet", 10, "m_r3")
	s4b.c.skills = {"luyen_khi": {"level": 2, "xp": 0.0}}
	_assert_refused_without_mutation(s4b.ref, s4b.db, s4b.c, s4b.sh, "phi_kiem", 2, {"materials": [{"id": "m_r3", "take": 7}]}, "skill_too_low", "4b L=2 refused for T2 (stretch min 3)")
	s4b.c.skills = {"luyen_khi": {"level": 3, "xp": 0.0}}
	assert_true(bool(s4b.ref.check(s4b.c, "phi_kiem", 2, s4b.sh, {"materials": [{"id": "m_r3", "take": 7}]}).ok), "4b L=3 stretch attempt accepted for T2")

	# (4c) V_struct < V_req, including V_struct + V_cat >= V_req on Named/Tier Raise, and low-rarity in Custom/Tempering
	var s4c: Dictionary = make_valid.call()
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "take": 3}]}, "insufficient_materials", "4c V_struct=105 < 120")
	# Named Forging (T1 G1: V_req = ceil(120 * 1.2) = 144): V_struct = 3*35 = 105, V_cat = 5*15 = 75 -> 105+75=180 >= 144, still REFUSED!
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"op": Refinery.OP_NAMED, "grade": 1, "materials": [{"id": "m_r2", "take": 3}, {"id": "m_r1", "take": 5}]}, "insufficient_materials", "4c Named V_struct < V_req despite V_struct+V_cat >= V_req")
	# Tier Raise (T1: V_req = 120): V_struct = 105, V_cat = 75 -> still REFUSED!
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"op": Refinery.OP_TIER_RAISE, "materials": [{"id": "m_r2", "take": 3}, {"id": "m_r1", "take": 5}]}, "insufficient_materials", "4c Tier Raise V_struct < V_req despite V_cat")
	# Low-rarity material submitted in Custom Forging, Mode A, Mode B (V_cat = 0 enforced)
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"op": Refinery.OP_CUSTOM, "materials": [{"id": "m_r2", "take": 4}, {"id": "m_r1", "take": 1}]}, "low_rarity_material", "4c low-rarity refused in Custom Forging")
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"op": Refinery.OP_TEMPER_A, "materials": [{"id": "m_r2", "take": 2}, {"id": "m_r1", "take": 1}]}, "low_rarity_material", "4c low-rarity refused in Temper Mode A")
	_assert_refused_without_mutation(s4c.ref, s4c.db, s4c.c, s4c.sh, "phi_kiem", 1, {"op": Refinery.OP_TEMPER_B, "materials": [{"id": "m_r2", "take": 4}, {"id": "m_r1", "take": 1}]}, "low_rarity_material", "4c low-rarity refused in Temper Mode B")

	# (4d) linh_thach_khoang submitted
	var s4d: Dictionary = make_valid.call()
	_assert_refused_without_mutation(s4d.ref, s4d.db, s4d.c, s4d.sh, "phi_kiem", 0, {"materials": [{"id": "m_ore", "take": 4}]}, "forbidden_material", "4d linh_thach_khoang refused")

	# (4e) event_waiting, pending_mercy, season_time_used = 0.51 refused vs 0.50 accepted
	var s4e: Dictionary = make_valid.call()
	_assert_refused_without_mutation(s4e.ref, s4e.db, s4e.c, s4e.sh, "phi_kiem", 1, {"event_waiting": true, "materials": [{"id": "m_r2", "take": 4}]}, "event_waiting", "4e event_waiting refused")
	_assert_refused_without_mutation(s4e.ref, s4e.db, s4e.c, s4e.sh, "phi_kiem", 1, {"pending_mercy": true, "materials": [{"id": "m_r2", "take": 4}]}, "event_waiting", "4e pending_mercy refused")
	s4e.c.season_time_used = 0.51
	_assert_refused_without_mutation(s4e.ref, s4e.db, s4e.c, s4e.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "take": 4}]}, "insufficient_focus_time", "4e season_time_used=0.51 refused")
	s4e.c.season_time_used = 0.50
	assert_true(bool(s4e.ref.check(s4e.c, "phi_kiem", 1, s4e.sh, {"materials": [{"id": "m_r2", "take": 4}]}).ok), "4e season_time_used=0.50 accepted under Group 3")

	# (4f) qty_take <= 0, qty_take > stack.qty, duplicate item_id summing above stack.qty
	var s4f: Dictionary = make_valid.call()
	_assert_refused_without_mutation(s4f.ref, s4f.db, s4f.c, s4f.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "qty": 0}]}, "invalid_qty", "4f qty_take == 0 refused")
	_assert_refused_without_mutation(s4f.ref, s4f.db, s4f.c, s4f.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "qty": -2}]}, "invalid_qty", "4f qty_take < 0 refused")
	_assert_refused_without_mutation(s4f.ref, s4f.db, s4f.c, s4f.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "qty": 6}]}, "qty_exceeds_stack", "4f qty_take > stack.qty refused")
	_assert_refused_without_mutation(s4f.ref, s4f.db, s4f.c, s4f.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "qty": 3}, {"id": "m_r2", "qty": 3}]}, "qty_exceeds_stack", "4f duplicate item_id summing 6 > 5 refused")

	# (4g) c.linh_thach < fuel
	var s4g: Dictionary = make_valid.call()
	var ck_g: Dictionary = s4g.ref.check(s4g.c, "phi_kiem", 1, s4g.sh, {"materials": [{"id": "m_r2", "take": 4}]})
	assert_true(bool(ck_g.ok), "pre-check for fuel cost")
	s4g.c.linh_thach = int(ck_g.fuel) - 1
	_assert_refused_without_mutation(s4g.ref, s4g.db, s4g.c, s4g.sh, "phi_kiem", 1, {"materials": [{"id": "m_r2", "take": 4}]}, "insufficient_fuel", "4g linh_thach < fuel refused")


# --- AC-4: Two-stage minimal-overshoot knapsack auto-fill, stack split, & < 1 ms budget --------

func test_ac4_knapsack_pinned_fixture_tiebreak_and_200_item_perf() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var c := _make_char({"id": "pk", "realm_index": 4, "luyen_khi": 9, "linh_thach": 500000})
	var sh := StatSheet.build(c, gd, db, null)

	# Pinned fixture (inserted out of order to verify sorting!):
	_add_mat(db, items, "pk", "tu_kim_sa", 1, "mat_r4", "mkt_a")
	_add_mat(db, items, "pk", "tinh_thiet", 4, "mat_b", "mkt_b")
	_add_mat(db, items, "pk", "han_ngoc", 1, "mat_r2", "mkt_a")
	_add_mat(db, items, "pk", "tinh_thiet", 1, "mat_a", "mkt_a")

	var db_before: String = JSON.stringify(db.to_dict())
	var pick: Dictionary = ref.pick_materials(c, 0)
	assert_eq(JSON.stringify(db.to_dict()), db_before, "pick_materials is pure (zero WorldDB writes)")
	assert_true(bool(pick.ok), "pinned fixture picked")
	assert_eq(int(pick.v_struct), 30, "V_struct == 30")
	assert_eq(int(pick.overshoot), 0, "0 overshoot")
	assert_eq(int(pick.max_rarity), 1, "lowest max rarity tier drawn (R1)")
	assert_eq(Array(pick.units).size(), 2, "2 stacks selected")
	assert_eq(str(pick.units[0].id), "mat_a", "exhausts mat_a (mkt_a) first")
	assert_eq(int(pick.units[0].take), 1, "takes 1 from mat_a")
	assert_eq(str(pick.units[1].id), "mat_b", "draws remainder from mat_b (mkt_b)")
	assert_eq(int(pick.units[1].take), 1, "takes 1 from mat_b")

	# Commit via refine() -> mat_a removed from WorldDB, mat_b decremented to 3, han_ngoc & tu_kim_sa untouched
	var expected_fuel: int = int(ref.check(c, "phi_kiem", 0, sh).fuel)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var r: Dictionary = ref.refine(c, sh, rng, "phi_kiem", 0)
	assert_true(bool(r.ok), "pinned fixture commit ok")
	assert_eq(c.linh_thach, 500000 - expected_fuel, "exact fuel burned")
	assert_false(db.has_record("items", "mat_a"), "mat_a completely removed from WorldDB")
	assert_eq(int(db.get_record("items", "mat_b").qty), 3, "mat_b decremented to qty == 3")
	assert_eq(int(db.get_record("items", "mat_r2").qty), 1, "han_ngoc untouched")
	assert_eq(int(db.get_record("items", "mat_r4").qty), 1, "tu_kim_sa untouched")

	# Edge case: deterministic lexicographical (rarity, base_value, template_id) tie-break
	var db_tie := WorldDB.new()
	var ref_tie := Refinery.new(gd, db_tie, items)
	var c_tie := _make_char({"id": "ptie", "realm_index": 2, "luyen_khi": 4})
	# huyen_thiet (R2, V=35) vs han_ngoc (R2, V=35): insert huyen_thiet FIRST, han_ngoc must win ("han_ngoc" < "huyen_thiet")
	_add_mat(db_tie, items, "ptie", "huyen_thiet", 2, "t_huyen", "mkt_a")
	_add_mat(db_tie, items, "ptie", "han_ngoc", 2, "t_han", "mkt_b")
	var pick_tie: Dictionary = ref_tie.pick_materials(c_tie, 1, 35, 2)
	assert_true(bool(pick_tie.ok), "tie pick ok")
	assert_eq(int(pick_tie.v_struct), 35, "exact V_req=35")
	assert_eq(str(pick_tie.units[0].id), "t_han", "lexicographical template_id tie-break picks han_ngoc over huyen_thiet")

	# Minimal overshoot beats naive greedy: R1 yeu_cot(10)x1 + yeu_thu_bi(12)x2 + tinh_thiet(15)x1 for V_req=34
	# Exact 34 (10 + 12 + 12, overshoot 0) beats 15 + 12 + 10 = 37 (overshoot 3)
	var db_min := WorldDB.new()
	var ref_min := Refinery.new(gd, db_min, items)
	var c_min := _make_char({"id": "pmin2", "realm_index": 0, "luyen_khi": 0})
	_add_mat(db_min, items, "pmin2", "tinh_thiet", 1, "s_15")
	_add_mat(db_min, items, "pmin2", "yeu_thu_bi", 2, "s_12")
	_add_mat(db_min, items, "pmin2", "yeu_cot", 1, "s_10")
	var pick_min: Dictionary = ref_min.pick_materials(c_min, 0, 34, 1)
	assert_true(bool(pick_min.ok), "minimal-overshoot pick ok")
	assert_eq(int(pick_min.v_struct), 34, "exact 34 achieved (10 + 12 + 12)")
	assert_eq(int(pick_min.overshoot), 0, "0 overshoot beats greedy")

	# 200-item stress inventory performance budget (< 1 ms for pick_materials + check preview)
	var db_perf := WorldDB.new()
	var ref_perf := Refinery.new(gd, db_perf, items)
	var c_perf := _make_char({"id": "p200", "realm_index": 4, "luyen_khi": 9, "linh_thach": 5000000})
	var sh_perf := StatSheet.build(c_perf, gd, db_perf, null)
	var pool_tpls := [
		"tinh_thiet", "yeu_cot", "yeu_thu_bi", "linh_tuyen_thuy",
		"xich_dong", "han_ngoc", "huyen_thiet", "yeu_dan",
		"linh_moc_tam", "huyen_hoang_thach", "han_thiet", "huyen_bang_thach", "yeu_vuong_cot", "dia_hoa_tinh",
		"loi_kich_moc", "cuu_u_hoang_thach", "thien_thuy_ngoc", "hoa_hinh_yeu_dan", "tu_kim_sa", "thien_hoa_tinh",
	]
	for i in 200:
		var tpl: String = str(pool_tpls[i % pool_tpls.size()])
		_add_mat(db_perf, items, "p200", tpl, 3, "stress_%03d" % i, "mkt_%02d" % (i % 10))

	# Warm up WorldDB owner index and preview/knapsack paths once per tier, then take
	# min of 20 warm timed runs (~20ms total, spanning >1 Windows scheduler quantum) to
	# eliminate OS scheduling / SMT jitter under --jobs 10.
	for tier: int in [0, 4]:
		var warm_p: Dictionary = ref_perf.pick_materials(c_perf, tier)
		var _warm_ck: Dictionary = ref_perf.check(c_perf, "phi_kiem", tier, sh_perf, {"materials": warm_p.units})
		var _warm_sc: Breakdown = ref_perf.success_chance(c_perf, sh_perf, tier)

		var best_ms: float = INF
		var p_t: Dictionary = {}
		var ck_t: Dictionary = {}
		var sc_t: Breakdown = null
		for _run in 20:
			var t_usec: int = Time.get_ticks_usec()
			p_t = ref_perf.pick_materials(c_perf, tier)
			ck_t = ref_perf.check(c_perf, "phi_kiem", tier, sh_perf, {"materials": p_t.units})
			sc_t = ref_perf.success_chance(c_perf, sh_perf, tier)
			var elapsed_ms: float = float(Time.get_ticks_usec() - t_usec) / 1000.0
			if elapsed_ms < best_ms:
				best_ms = elapsed_ms
		assert_true(bool(p_t.ok) and bool(ck_t.ok) and sc_t.total > 0.0, "200-item T%d preview ok" % tier)
		if OS.get_environment("DAO_PERF_GATES") == "1":
			assert_true(best_ms < 1.0, "200-item T%d knapsack + preview (best of 20 warm) %.3f ms < 1.0 ms" % [tier, best_ms])
