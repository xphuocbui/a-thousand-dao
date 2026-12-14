extends DaoTestSuite
## M1 Artifact Refining Story 004 (m1-ar-004) — AC-4:
## Anti-arbitrage (bound ops resale == 0, Mode A Delta value == 0), telescoping parity
## (T2 Named + T2->T3 + T3->T4 == Direct T4 Named: 178,200 & 222,750 LT), affordability caps
## (T3 G3 Named < 40,000; T3->T4 Cuc < 300,000), Direct T4 Personal dominance over T2 Personal + T2->T4 Cuc
## across all 3 physically consistent fixtures (107,180 < 240,284; 100,657 < 208,402; 88,268 < 182,753),
## and exhaustive fine-grid Formula J ceiling (<= 1.50 at 0.60, <= 2.00 at 0.792, < 2.5 everywhere, < 2 s)
## with explicit interior cap-cliff points (avg_rarity = min_r + 0.4999, rgc = 9.9999 / 19.9999).
## Spec: design/gdd/artifact-refining.md (Rules 5-8, Formulas F2, F3, F5, F6, AC-AR-11).


var _cached_pinned_gd: GameData = null


func _pinned_v3_grade_game_data() -> GameData:
	if _cached_pinned_gd != null:
		return _cached_pinned_gd
	# Pins items_artifacts.grades to the GDD worked-example table [1, 2, 4, 9, 20] so exact
	# worked-example LT & Formula J peak assertions stay immune to future Option A compression
	# while live game_data() is ALSO verified independently.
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
	_cached_pinned_gd = gd
	return gd


func _make_char(id: String, realm: int, lv: int) -> Character:
	var c := Character.new()
	c.id = id
	c.name = "Inv"
	c.realm_index = realm
	c.linh_thach = 10000000
	c.thien_phu = {"ngo_tinh": 80, "khi_van": 50}
	c.linh_can = LinhCan.new()
	c.linh_can.elements["kim"] = 100.0
	c.skills = {"luyen_khi": {"level": lv, "xp": 0.0}}
	c.location_id = "mkt_seat"
	return c


func _find_success_seed(chance_pp: float) -> int:
	for s in range(1, 2000):
		var r := RandomNumberGenerator.new()
		r.seed = s
		if r.randf() * 100.0 < chance_pp:
			return s
	return 1


func test_ac4_bound_ops_zero_resale_and_mode_a_zero_value_delta() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var market := Market.new(gd, db, items)

	db.put("places", {"id": "mkt_seat", "name": "Forge Market", "kind": "city", "market": true, "province_id": "prov_inv"})
	db.put(Provinces.TABLE, {
		"id": "prov_inv",
		"kind": "settlement",
		"seat_place": "mkt_seat",
		"places": ["mkt_seat"],
		"buildings": [{"id": 1, "kind": "artifact_forge", "level": 3, "target": 3, "state": "active", "left": 0, "unpaid": 0, "element": ""}],
	})
	db.add("people", {"name": "Master", "alive": true, "is_player": false, "realm_index": 3, "location_id": "mkt_seat"})

	var c := _make_char("p_inv", 3, 7)
	c.learn_blueprint_id("blade-whetted-ring")
	var sh := StatSheet.build(c, gd, db, null)

	var m_ht: String = db.add("items", items.material("han_thiet", 200))
	db.set_owner(db.get_record("items", m_ht), c.id)

	# 1) Personal Custom Forge -> bound == true, Market.sell refused (resale == 0)
	var ck_pc: Dictionary = ref.check(c, "phi_kiem", 2, sh, {"bound": true, "materials": [{"id": m_ht, "take": 8}]})
	var s_pc: int = _find_success_seed(ref.success_chance(c, sh, 2).total)
	var r_pc: Dictionary = ref.custom_forge(c, sh, _rng(s_pc), "phi_kiem", 2, {"bound": true, "materials": [{"id": m_ht, "take": 8}]})
	assert_true(bool(ck_pc.ok) and bool(r_pc.success), "Personal Custom Forge succeeded")
	assert_true(bool(db.get_record("items", str(r_pc.item_id)).get("bound", false)), "Personal Custom sets bound == true")
	assert_false(bool(market.sell(c, sh, "mkt_seat", str(r_pc.item_id)).ok), "Personal Custom resale refused (0 LT)")

	# 2) Named Forge -> bound == true, Market.sell refused (resale == 0)
	var s_nf: int = _find_success_seed(ref.success_chance(c, sh, 2, {"op": Refinery.OP_NAMED, "grade": 1}).total)
	var r_nf: Dictionary = ref.named_forge(c, sh, _rng(s_nf), "blade-whetted-ring", 2, {"materials": [{"id": m_ht, "take": 9}]})
	assert_true(bool(r_nf.ok) and bool(r_nf.success), "Named Forge succeeded")
	assert_true(bool(db.get_record("items", str(r_nf.item_id)).get("bound", false)), "Named Forge sets bound == true")
	assert_false(bool(market.sell(c, sh, "mkt_seat", str(r_nf.item_id)).ok), "Named Forge resale refused (0 LT)")

	# 3) Personal Tier Raise -> bound == true, Market.sell refused
	var sw1: Dictionary = items.artifact(_rng(10), 1, 2, "kim", "phi_kiem")
	sw1["owner_id"] = c.id
	var sw1_id: String = db.add("items", sw1)
	var ck_tr: Dictionary = ref.check_tier_raise(c, sw1_id, sh, {"materials": [{"id": m_ht, "take": 8}]})
	var r_tr: Dictionary = ref.tier_raise(c, sh, _rng(_find_success_seed(float(ck_tr.chance))), sw1_id, {"materials": [{"id": m_ht, "take": 8}]})
	assert_true(bool(r_tr.ok) and bool(r_tr.success), "Personal Tier Raise succeeded")
	assert_true(bool(db.get_record("items", sw1_id).get("bound", false)), "Personal Tier Raise sets bound == true")
	assert_false(bool(market.sell(c, sh, "mkt_seat", sw1_id).ok), "Personal Tier Raise resale refused")

	# 4) Master Commission Tier Raise -> bound == true, Market.sell refused
	var sw2: Dictionary = items.artifact(_rng(11), 1, 2, "kim", "phi_kiem")
	sw2["owner_id"] = c.id
	var sw2_id: String = db.add("items", sw2)
	var ck_cm: Dictionary = ref.check_commission(c, sw2_id, sh, {"materials": [{"id": m_ht, "take": 8}]})
	var r_cm: Dictionary = ref.commission_tier_raise(c, sh, _rng(_find_success_seed(float(ck_cm.chance))), sw2_id, {"materials": [{"id": m_ht, "take": 8}]})
	assert_true(bool(r_cm.ok) and bool(r_cm.success), "Master Commission succeeded")
	assert_true(bool(db.get_record("items", sw2_id).get("bound", false)), "Master Commission sets bound == true")
	assert_false(bool(market.sell(c, sh, "mkt_seat", sw2_id).ok), "Master Commission resale refused")

	# 5) Mode A Re-temper -> Delta value == 0 & unbound; Mode B -> bound == true & resale refused
	var sw3: Dictionary = items.artifact(_rng(12), 2, 2, "kim", "phi_kiem")
	sw3["owner_id"] = c.id
	var sw3_id: String = db.add("items", sw3)
	var v_before_a: int = int(sw3.value)
	var ck_ta: Dictionary = ref.check_temper(c, sw3_id, Refinery.OP_TEMPER_A, sh, {"materials": [{"id": m_ht, "take": 4}]})
	var r_ta: Dictionary = ref.temper_reroll(c, sh, _rng(_find_success_seed(float(ck_ta.chance))), sw3_id, {"materials": [{"id": m_ht, "take": 4}]})
	assert_true(bool(r_ta.ok) and bool(r_ta.success), "Mode A succeeded")
	assert_eq(int(db.get_record("items", sw3_id).value) - v_before_a, 0, "Mode A holds Delta value == 0")
	assert_false(bool(db.get_record("items", sw3_id).get("bound", false)), "Mode A leaves artifact unbound")

	var ck_tb: Dictionary = ref.check_temper(c, sw3_id, Refinery.OP_TEMPER_B, sh, {"materials": [{"id": m_ht, "take": 8}]})
	var r_tb: Dictionary = ref.temper_elevate(c, sh, _rng(_find_success_seed(float(ck_tb.chance))), sw3_id, {"materials": [{"id": m_ht, "take": 8}]})
	assert_true(bool(r_tb.ok) and bool(r_tb.success), "Mode B succeeded")
	assert_true(bool(db.get_record("items", sw3_id).get("bound", false)), "Mode B sets bound == true")
	assert_false(bool(market.sell(c, sh, "mkt_seat", sw3_id).ok), "Mode B resale refused")


func test_ac4_telescoping_parity_affordability_caps_and_personal_dominance() -> void:
	# Verify on BOTH pinned [1, 2, 4, 9, 20] AND live game_data()
	for entry in [["pinned", _pinned_v3_grade_game_data()], ["live", game_data()]]:
		var label: String = str(entry[0])
		var gd: GameData = entry[1]
		var ref := Refinery.new(gd, WorldDB.new(), ItemFactory.new(gd))

		# (b) Exact telescoping parity at fc = 0 (Grade 3 power_mult = 2.2)
		var fk_t2: int = ref.named_fuel_from_inputs("phi_kiem", 2, 3, 0.0, 0)
		var fk_23: int = ref.tier_raise_fuel_from_inputs("phi_kiem", 2, 3, 0.0, 0)
		var fk_34: int = ref.tier_raise_fuel_from_inputs("phi_kiem", 3, 3, 0.0, 0)
		var fk_t4: int = ref.named_fuel_from_inputs("phi_kiem", 4, 3, 0.0, 0)
		assert_eq(fk_t2, 3564, "[%s] phi_kiem T2 G3 Named == 3,564" % label)
		assert_eq(fk_23, 20196, "[%s] phi_kiem T2->T3 G3 == 20,196" % label)
		assert_eq(fk_34, 154440, "[%s] phi_kiem T3->T4 G3 == 154,440" % label)
		assert_eq(fk_t4, 178200, "[%s] phi_kiem Direct T4 G3 Named == 178,200" % label)
		assert_eq(fk_t2 + fk_23 + fk_34, fk_t4, "[%s] phi_kiem exact telescoping parity == 178,200" % label)

		var an_t2: int = ref.named_fuel_from_inputs("an", 2, 3, 0.0, 0)
		var an_23: int = ref.tier_raise_fuel_from_inputs("an", 2, 3, 0.0, 0)
		var an_34: int = ref.tier_raise_fuel_from_inputs("an", 3, 3, 0.0, 0)
		var an_t4: int = ref.named_fuel_from_inputs("an", 4, 3, 0.0, 0)
		assert_eq(an_t2, 4455, "[%s] an (base=25) T2 G3 Named == 4,455" % label)
		assert_eq(an_23, 25245, "[%s] an T2->T3 G3 == 25,245" % label)
		assert_eq(an_34, 193050, "[%s] an T3->T4 G3 == 193,050" % label)
		assert_eq(an_t4, 222750, "[%s] an Direct T4 G3 Named == 222,750" % label)
		assert_eq(an_t2 + an_23 + an_34, an_t4, "[%s] an exact telescoping parity == 222,750" % label)

		# Affordability caps: Direct T3 G3 Named < 40,000 NA cap; T3->T4 Cuc < 300,000 DT cap
		var fk_t3_g3: int = ref.named_fuel_from_inputs("phi_kiem", 3, 3, 0.0, 0)
		var an_t3_g3: int = ref.named_fuel_from_inputs("an", 3, 3, 0.0, 0)
		assert_eq(fk_t3_g3, 23760, "[%s] phi_kiem T3 G3 Named == 23,760" % label)
		assert_eq(an_t3_g3, 29700, "[%s] an T3 G3 Named == 29,700" % label)
		assert_true(fk_t3_g3 < 40000 and an_t3_g3 < 40000, "[%s] Direct T3 G3 Named < 40,000 NA cap" % label)

		var fk_cuc_34: int = ref.tier_raise_fuel_from_inputs("phi_kiem", 3, 4, 0.0, 0)
		var an_cuc_34: int = ref.tier_raise_fuel_from_inputs("an", 3, 4, 0.0, 0)
		assert_eq(fk_cuc_34, 210600, "[%s] phi_kiem T3->T4 Cuc == 210,600" % label)
		assert_eq(an_cuc_34, 263250, "[%s] an T3->T4 Cuc == 263,250" % label)
		assert_true(fk_cuc_34 < 300000 and an_cuc_34 < 300000, "[%s] T3->T4 Cuc < 300,000 DT cap" % label)

		# (c) Direct T4 Personal Custom Forge vs. T2 Personal + T2->T4 Cuc across all 3 fixtures:
		#     base = "phi_kiem" (20), L = 9, avg_rarity = min_rarity, rho = 2.0, rgc = 10, forge_scarred = true
		var fixtures := [
			{"name": "L0/Hoa0", "furn": 0, "hoa": 0.0, "exp_direct": 107180, "exp_chain": 240284},
			{"name": "L5/Hoa0", "furn": 5, "hoa": 0.0, "exp_direct": 100657, "exp_chain": 208402},
			{"name": "L5/Hoa100", "furn": 5, "hoa": 100.0, "exp_direct": 88268, "exp_chain": 182753},
		]
		var cfg: Dictionary = ref.config()
		for fx in fixtures:
			var furn: int = int(fx.furn)
			var hoa: float = float(fx.hoa)
			var direct_t4: int = ref.custom_fuel_from_inputs("phi_kiem", 4, true, 9, float(cfg.min_rarity[4]), 2.0, hoa, furn, 10.0, true)
			var t2_pers: int = ref.custom_fuel_from_inputs("phi_kiem", 2, true, 9, float(cfg.min_rarity[2]), 2.0, hoa, furn, 10.0, true)
			var tr_23: int = ref.tier_raise_fuel_from_inputs("phi_kiem", 2, 4, hoa, furn)
			var tr_34: int = ref.tier_raise_fuel_from_inputs("phi_kiem", 3, 4, hoa, furn)
			var chain_total: int = t2_pers + tr_23 + tr_34
			assert_eq(direct_t4, int(fx.exp_direct), "[%s %s] Direct T4 Personal == %d" % [label, fx.name, int(fx.exp_direct)])
			assert_eq(chain_total, int(fx.exp_chain), "[%s %s] T2 Personal + T2->T4 Cuc == %d" % [label, fx.name, int(fx.exp_chain)])
			assert_true(direct_t4 < chain_total, "[%s %s] Direct T4 Personal (%d) < Chain (%d)" % [label, fx.name, direct_t4, chain_total])


func test_ac4_fine_grid_formula_j_ceiling_under_2s() -> void:
	# Exhaustive fine-grid Formula J scan on BOTH pinned [1, 2, 4, 9, 20] AND live game_data().
	# Must hold expected margin <= 1.50 at sr_fin=0.60 (peak <= 1.48 on pinned),
	# <= 2.00 at sr_fin=0.792 (peak <= 1.96 on pinned, < 2.5 everywhere), and complete in < 2 s!
	var t0_usec: int = Time.get_ticks_usec()

	var pinned_peak: Dictionary = _scan_formula_j_fine_grid(_pinned_v3_grade_game_data())
	assert_true(float(pinned_peak.max_60) <= 1.50, "pinned Formula J @ 0.60 peak %.4f <= 1.50" % float(pinned_peak.max_60))
	assert_true(float(pinned_peak.max_60) <= 1.48, "pinned Formula J @ 0.60 peak %.4f <= 1.48" % float(pinned_peak.max_60))
	assert_true(float(pinned_peak.max_792) <= 2.00, "pinned Formula J @ 0.792 peak %.4f <= 2.00" % float(pinned_peak.max_792))
	assert_true(float(pinned_peak.max_792) <= 1.96, "pinned Formula J @ 0.792 peak %.4f <= 1.96" % float(pinned_peak.max_792))
	assert_true(float(pinned_peak.max_792) < 2.50, "pinned Formula J @ 0.792 strictly < 2.5")

	var live_peak: Dictionary = _scan_formula_j_fine_grid(game_data())
	assert_true(float(live_peak.max_60) <= 1.50, "live Formula J @ 0.60 peak %.4f <= 1.50" % float(live_peak.max_60))
	assert_true(float(live_peak.max_792) <= 2.00, "live Formula J @ 0.792 peak %.4f <= 2.00" % float(live_peak.max_792))
	assert_true(float(live_peak.max_792) < 2.50, "live Formula J @ 0.792 strictly < 2.5")

	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 2000.0, "fine-grid Formula J scans completed in %.1f ms (< 2000 ms)" % elapsed_ms)

	# Cross-check peak Formula J corner (T3, base=25, L=5, avg_r=4.0, rgc=9.9999, rho=1.0, furn=20, Hoa=100, p_crit=0.50, p_succ=0.95)
	# directly against Refinery public evaluators so inline scan cannot drift.
	var p_gd := _pinned_v3_grade_game_data()
	var p_ref := Refinery.new(p_gd, WorldDB.new(), ItemFactory.new(p_gd))
	var cap_c: int = p_ref.grade_cap(3, 5, 4.0, 9.9999)
	assert_eq(cap_c, 3, "interior cliff rgc=9.9999 keeps grade_cap == 3")
	var heat_c: float = p_ref.grade_heat(3, 1.0, 4.0, 9.9999, 20)
	var fuel_c: int = p_ref.custom_fuel_from_inputs("an", 3, false, 5, 4.0, 1.0, 100.0, 20, 9.9999, false)
	var ev_c: float = p_ref.expected_custom_value_post_crit("an", 3, cap_c, heat_c, 0.50, false)
	var denom_c: float = 1.10 * float(p_ref.config().v_mat[3]) + float(fuel_c)
	var m60_c: float = (0.60 * ev_c * 0.95) / denom_c
	var m792_c: float = (0.792 * ev_c * 0.95) / denom_c
	assert_near(m60_c, 1.4789, 0.002, "peak corner via public evaluators == 1.4789 @ 0.60")
	assert_near(m792_c, 1.9522, 0.002, "peak corner via public evaluators == 1.9522 @ 0.792")
	assert_true(float(pinned_peak.max_60) >= m60_c - 1e-6, "fine-grid scan reached peak corner @ 0.60")
	assert_true(float(pinned_peak.max_792) >= m792_c - 1e-6, "fine-grid scan reached peak corner @ 0.792")


func _scan_formula_j_fine_grid(gd: GameData) -> Dictionary:
	var ref := Refinery.new(gd, WorldDB.new(), ItemFactory.new(gd))
	var cfg: Dictionary = ref.config()
	var grades: Array = gd.artifacts_file().get("grades", [])
	var max_g: int = maxi(0, grades.size() - 1)
	var base_rate: float = float(cfg.base_fuel_rate)
	var p_succ: float = float(cfg.max_success) / 100.0   # optimistic 0.95
	var p_crit: float = float(cfg.crit_cap)              # defensive 0.50
	var hoa: float = 100.0

	var g_weights := PackedFloat64Array()
	var g_vm := PackedFloat64Array()
	var g_vm_post := PackedFloat64Array()
	g_weights.resize(grades.size())
	g_vm.resize(grades.size())
	g_vm_post.resize(grades.size())
	for g in grades.size():
		g_weights[g] = float(grades[g].get("weight", 0.0))
		g_vm[g] = float(grades[g].get("value_mult", 1.0))
		var vm_crit: float = float(grades[mini(max_g, g + 1)].get("value_mult", 1.0))
		g_vm_post[g] = (1.0 - p_crit) * g_vm[g] + p_crit * vm_crit

	# Unique base_value spectrum across all 22 bases (12..25, explicitly including 12, 15, 18, 20, 22, 25)
	var base_vals := PackedFloat64Array([12.0, 15.0, 18.0, 20.0, 22.0, 25.0])
	# Continuous refine_grade_chance including explicit interior cap-cliff points 9.9999 & 19.9999
	var rgc_grid := PackedFloat64Array([0.0, 5.0, 9.9999, 10.0, 15.0, 19.9999, 20.0])
	var rho_grid := PackedFloat64Array([1.0, 1.25, 1.5, 2.0, 3.0, 4.0])
	var furn_grid := PackedInt32Array([0, 2, 5, 10, 20])
	var fc_by_furn := PackedFloat64Array()
	fc_by_furn.resize(furn_grid.size())
	for fi in furn_grid.size():
		fc_by_furn[fi] = ref.fuel_cut(hoa, furn_grid[fi])

	var max_60: float = 0.0
	var max_792: float = 0.0
	var samples: int = 0

	for t in range(5):
		var min_r: float = float(cfg.min_rarity[t])
		var v_mat_t: float = float(cfg.v_mat[t])
		var t_scale: float = float(gd.artifact_tier(t).get("value_scale", 1.0))
		var min_lv: int = maxi(0, int(cfg.min_level[t]) - 1)

		# Continuous avg_rarity including interior cap-cliff points min_r + 0.4999, + 1.4999, + 2.4999
		var avg_r_list: Array[float] = [min_r]
		var r_cur: float = min_r
		while r_cur < 4.0 - 1e-6:
			var cliff: float = r_cur + 0.4999
			if cliff < 4.0:
				avg_r_list.append(cliff)
			var half_pt: float = r_cur + 0.5
			if half_pt < 4.0:
				avg_r_list.append(half_pt)
			r_cur += 1.0
		if avg_r_list[-1] < 4.0 - 1e-6:
			avg_r_list.append(4.0)

		for l_val in range(min_lv, 10):
			for avg_r in avg_r_list:
				for rgc in rgc_grid:
					var cap: int = ref.grade_cap(t, l_val, avg_r, rgc)
					var n_g: int = cap + 1
					for rho in rho_grid:
						var v_struct: float = rho * v_mat_t
						var mat_cost: float = 1.10 * v_struct
						for fi in furn_grid.size():
							var furn: int = furn_grid[fi]
							var one_minus_fc: float = 1.0 - fc_by_furn[fi]
							var s: float = ref.grade_heat(t, rho, avg_r, rgc, furn)
							var w_sum: float = 0.0
							var ws0: float = g_weights[0]
							var ws1: float = g_weights[1] * s if n_g >= 2 else 0.0
							var ws2: float = g_weights[2] * s * s if n_g >= 3 else 0.0
							var ws3: float = g_weights[3] * s * s * s if n_g >= 4 else 0.0
							var ws4: float = g_weights[4] * s * s * s * s if n_g >= 5 else 0.0
							w_sum = ws0 + ws1 + ws2 + ws3 + ws4
							var inv_w: float = 1.0 / maxf(w_sum, 1e-12)
							var p0: float = ws0 * inv_w
							var p1: float = ws1 * inv_w
							var p2: float = ws2 * inv_w
							var p3: float = ws3 * inv_w
							var p4: float = ws4 * inv_w

							for sc_i in 2:
								var q0: float = p0
								var q1: float = p1
								if sc_i == 1 and n_g >= 2:
									q1 += q0
									q0 = 0.0
								var e_pre: float = q0 * g_vm[0] + q1 * g_vm[1] + p2 * g_vm[2] + p3 * g_vm[3] + p4 * g_vm[4]
								var e_post: float = q0 * g_vm_post[0] + q1 * g_vm_post[1] + p2 * g_vm_post[2] + p3 * g_vm_post[3] + p4 * g_vm_post[4]

								for bv in base_vals:
									var v_tier: float = bv * t_scale
									var fuel_u: float = float(Refinery.ceil_pos(v_tier * e_pre * base_rate * one_minus_fc))
									var e_v_out: float = v_tier * e_post
									var denom: float = mat_cost + fuel_u
									var m60: float = (0.60 * e_v_out * p_succ) / denom
									var m792: float = (0.792 * e_v_out * p_succ) / denom
									if m60 > max_60:
										max_60 = m60
									if m792 > max_792:
										max_792 = m792
									samples += 1

	return {"max_60": max_60, "max_792": max_792, "samples": samples}


func _rng(seed_val: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	return r
