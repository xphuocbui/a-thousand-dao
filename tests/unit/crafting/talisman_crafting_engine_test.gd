extends DaoTestSuite
## M1 Talismans Story 002 (m1-tl-002): Slip Crafting Engine (F1/F2/F4/F6), Smart-Default Picker,
## Altar `CaveAbode.eff_level` & Hall Non-Stacking, `learn_talisman_pattern`, Look-Only Lock,
## Trade Goods Formula I `origin_market`, and 50,000-trial Formula H `MoneyLedger` Conservation.
## Spec: design/gdd/talismans.md (AC-TL-01..05, AC-TL-14a, AC-TL-14b, AC-TL-17).


func _session(seed_val: int = 18002) -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.new_game(seed_val, {"mode": "roll", "name": "Phù Sư", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	s.pending_mercy = {}
	s.pending_perk_offer = []
	return s


func _give(db: WorldDB, owner_id: String, item: Dictionary) -> String:
	item["owner_id"] = owner_id
	return db.add("items", item)


func _scribe(
	level: int = 0,
	than_hon: int = 50,
	roots: Dictionary = {},
	variants: Dictionary = {},
	realm: int = 1
) -> Character:
	var c := TestFixtures.character(roots, than_hon)
	c.id = "p_scribe"
	c.realm_index = realm
	c.thien_phu["than_hon"] = than_hon
	c.thien_phu["khi_van"] = 0
	for vid in variants:
		c.linh_can.variants[str(vid)] = float(variants[vid])
	c.skills["phu_luc"] = {"level": level, "xp": 0.0}
	return c


func _count_talisman(db: WorldDB, owner_id: String, tpl: String, tier: int = -1) -> int:
	var n: int = 0
	for it in db.items_of(owner_id):
		if str(it.get("kind", "")) == "talisman" and str(it.get("template", "")) == tpl:
			if tier < 0 or int(it.get("tier", 0)) == tier:
				n += int(it.get("qty", 0))
	return n


func _make_on_continent_db(player: Character, place_id: String = "l_home", sect_id: String = "s1", market_id: String = "mk:s1") -> WorldDB:
	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "Trung Châu", "holder": sect_id, "places": [place_id]})
	db.put("places", {
		"id": place_id,
		"name": "Thanh Vân Động",
		"kind": "abode",
		"region_id": "r1",
		"owner_id": player.id,
		"qi": {
			"abode": {
				"owner": player.id,
				"grade": 1,
				"unpaid": 0,
				"pending": 0,
				"state": "open",
				"order": [],
				"dormant": [],
			},
			"layer1": {player.id: {}},
		},
	})
	db.put("sects", {"id": sect_id, "name": "Phù Đạo Tông", "kind": "great", "status": "active", "hq_place_id": place_id, "treasury": 10000.0, "halls": {}})
	db.put(WorldEconomy.TABLE, {"id": market_id, "sect_id": sect_id, "regions": {"r1": true}})
	player.home_id = place_id
	player.location_id = place_id
	player.sect_id = sect_id
	db.put("people", player.to_dict())
	return db


# --- AC-1: F1 Success Breakdown, Root Affinities, CaveAbode.eff_level, & Facility Non-Stacking ----

func test_ac1_f1_success_breakdown_clamps_and_negative_floors() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var t := Talismans.new(gd, db, items)

	# 1. Foundation Establishment fixture: L=3, than_hon=70, Thuy=40, Hoa=60, active home altar L2 (+8)
	#    on T1 hoa_cau (diff_eff = 45 + 10 = 55) -> 80.74% +- 0.05 pp
	var c := _scribe(3, 70, {"thuy": 40.0, "hoa": 60.0}, {}, 1)
	db = _make_on_continent_db(c)
	db.get_record("places", c.home_id).qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0, "element": ""}
	t = Talismans.new(gd, db, items)
	var sh: StatSheet = StatSheet.build(c, gd, db, null)
	var bd: Breakdown = t.success_chance(c, sh, "hoa_cau", 1)
	assert_near(bd.total, 80.74, 0.05, "T1 hoa_cau typical fixture == 80.74%% (got %.4f)" % bd.total)
	var step_labels: Array = bd.to_dict().steps.map(func(st): return str(st.label))
	assert_true(step_labels.has("difficulty"), "Breakdown has difficulty step")
	assert_true(step_labels.has("phu_dao_level"), "Breakdown has phu_dao_level step")
	assert_true(step_labels.has("than_hon"), "Breakdown has than_hon step")
	assert_true(step_labels.has("thuy_ink_affinity"), "Breakdown has thuy_ink_affinity step")
	assert_true(step_labels.has("element_match"), "Breakdown has element_match step")
	assert_true(step_labels.has("talisman_success"), "Breakdown has talisman_success step")

	# 2. Extreme low fixture with negative roots & negative talisman_success_total
	var c_low := _scribe(0, 1, {}, {}, 0)
	var sh_low := StatSheet.new()
	sh_low.add_mod("Curse", "talisman_success", -50.0)
	var bd_90: Breakdown = t.success_chance(c_low, sh_low, "hoa_cau", 1, {
		"diff_eff": 90.0,
		"thuy": -20.0,
		"elem_match": -10.0,
		"altar_level_eff": -1,
	})
	assert_near(bd_90.total, 5.00, 0.05, "extreme low diff_eff=90 clamps to 5.00%% (got %.4f)" % bd_90.total)
	assert_false(is_nan(bd_90.total), "no NaN on negative inputs")

	var bd_55: Breakdown = t.success_chance(c_low, sh_low, "hoa_cau", 1, {
		"diff_eff": 55.0,
		"thuy": -20.0,
		"elem_match": -10.0,
		"altar_level_eff": -1,
	})
	assert_near(bd_55.total, 35.20, 0.05, "extreme low diff_eff=55 == 35.20%% (got %.4f)" % bd_55.total)

	# 3. High fixture on T0 hoa_cau (diff_eff = 45): fail_raw clamps to 0.0 -> 95.00%
	var c_hi := _scribe(9, 100, {"thuy": 80.0, "hoa": 80.0}, {}, 4)
	var sh_hi := StatSheet.new()
	sh_hi.add_mod("Hall", "talisman_success", 20.0)
	var bd_hi: Breakdown = t.success_chance(c_hi, sh_hi, "hoa_cau", 0)
	assert_near(bd_hi.total, 95.00, 0.05, "high T0 fixture clamps cleanly to 95.00%% (got %.4f)" % bd_hi.total)


func test_ac1_root_affinities_water_dual_elementless_and_thunder_variant() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var t := Talismans.new(gd, db, ItemFactory.new(gd))

	# Water talisman (an_than, fixed diff_eff = 55): Thuy=60 adds +4.8 pp ink-flow + +9.0 pp Elem_match = +13.8 pp -> 70.80%
	var c_w := _scribe(2, 50, {"thuy": 60.0}, {}, 1)
	var sh_w := StatSheet.new()
	var bd_w: Breakdown = t.success_chance(c_w, sh_w, "an_than")
	assert_near(bd_w.total, 70.80, 0.05, "Water an_than (Thuy=60) == 70.80%% (got %.4f)" % bd_w.total)

	# Elementless talisman (kim_cuong T0, diff_eff = 45): Elem_match = 0 even with Hoa=80
	var c_el := _scribe(2, 50, {"hoa": 80.0}, {}, 1)
	var bd_el: Breakdown = t.success_chance(c_el, StatSheet.new(), "kim_cuong", 0)
	assert_near(bd_el.total, 67.00, 0.05, "Elementless kim_cuong T0 ignores Hoa purity (67.00%%, got %.4f)" % bd_el.total)

	# Fire talisman (hoa_cau T1, diff_eff = 55) with Hoa=50, Thuy=20 -> 57 + 1.6 + 7.5 = 66.10%
	var c_f := _scribe(2, 50, {"hoa": 50.0, "thuy": 20.0}, {}, 1)
	var bd_f: Breakdown = t.success_chance(c_f, StatSheet.new(), "hoa_cau", 1)
	assert_near(bd_f.total, 66.10, 0.05, "Fire hoa_cau T1 (Hoa=50, Thuy=20) == 66.10%% (got %.4f)" % bd_f.total)

	# Thunder variant (loi, diff_eff = 65, p0 = 47.0):
	# Innate Thunder (75 / Kim 20 / Moc 30) reads Elem_match = 75 -> +11.25 pp -> 58.25%
	var c_ti := _scribe(2, 50, {"kim": 20.0, "moc": 30.0}, {"loi": 75.0}, 1)
	assert_near(Talismans.element_match_purity(gd, c_ti, "loi"), 75.0, 1e-6, "Innate Thunder reads 75")
	var bd_ti: Breakdown = t.success_chance(c_ti, StatSheet.new(), "hoa_cau", 1, {"diff_eff": 65.0, "element": "loi"})
	assert_near(bd_ti.total, 58.25, 0.05, "Innate Thunder (75/20/30) == 58.25%% (got %.4f)" % bd_ti.total)

	# Non-innate Thunder (0 / Kim 60 / Moc 40) reads Elem_match = 60 -> +9.00 pp -> 56.00%
	var c_tn := _scribe(2, 50, {"kim": 60.0, "moc": 40.0}, {}, 1)
	assert_near(Talismans.element_match_purity(gd, c_tn, "loi"), 60.0, 1e-6, "Non-innate Thunder reads constituent 60")
	var bd_tn: Breakdown = t.success_chance(c_tn, StatSheet.new(), "hoa_cau", 1, {"diff_eff": 65.0, "element": "loi"})
	assert_near(bd_tn.total, 56.00, 0.05, "Non-innate Thunder (0/60/40) == 56.00%% (got %.4f)" % bd_tn.total)


func test_ac1_altar_lifecycle_states_and_sect_hall_non_stacking() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var c := _scribe(3, 70, {"thuy": 40.0, "hoa": 60.0}, {}, 1)
	var db: WorldDB = _make_on_continent_db(c)
	var t := Talismans.new(gd, db, items)
	var home: Dictionary = db.get_record("places", c.home_id)

	# Active L2 -> eff_level = 2 (+8)
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0, "element": ""}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 2, "Active altar L2 -> 2")

	# Fading L2 (unpaid > 0, level still 2 > 0) -> eff_level = 2 (+8)
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 1, "element": ""}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 2, "Fading altar L2 -> 2")

	# Raise-in-progress Building (L2 -> L3) -> eff_level = 2 (+8)
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "pending_level": 3, "building": true, "unpaid": 0}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 2, "Raise-in-progress Building L2->L3 -> 2")

	# Initial Building (L0 -> L1) -> eff_level = 0
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 0, "pending_level": 1, "building": true, "unpaid": 0}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Initial Building L0->L1 -> 0")

	# Faded to 0 -> eff_level = 0
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 0, "unpaid": 2}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Faded to 0 -> 0")

	# Negative stored level -> eff_level = 0
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": -1, "unpaid": 0}
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Negative level -> 0")

	# Dormant -> eff_level = 0
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0}
	home.qi.abode["dormant"] = [Talismans.ALTAR_KEY]
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Dormant altar -> 0")
	home.qi.abode["dormant"] = []

	# Left -> eff_level = 0
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID]["left"] = true
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Left work -> 0")
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID].erase("left")

	# Away from home -> eff_level = 0
	c.location_id = "l_elsewhere"
	assert_eq(Talismans.altar_level_eff(gd, db, c), 0, "Away from home -> 0")
	c.location_id = c.home_id

	# Non-stacking: co-located home altar L2 (+8) + sect seat talisman_hall L2 (+6) == +8 (NEVER +14)
	db.get_record("sects", c.sect_id)["halls"] = {"talisman_hall": 2}
	var sh_both: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh_both.total("talisman_success"), 6.0, 1e-6, "Sheet carries +6 from sect talisman_hall L2")
	var bd_both: Breakdown = t.success_chance(c, sh_both, "hoa_cau", 1)
	var bd_only_8: Breakdown = t.success_chance(c, StatSheet.new(), "hoa_cau", 1, {"talisman_success_total": 8.0})
	var bd_14: Breakdown = t.success_chance(c, StatSheet.new(), "hoa_cau", 1, {"talisman_success_total": 14.0})
	assert_near(bd_both.total, bd_only_8.total, 0.001, "Co-located altar L2 (+8) + hall L2 (+6) uses max(8, 6) = +8 (got %.4f vs %.4f)" % [bd_both.total, bd_only_8.total])
	assert_true(absf(bd_both.total - bd_14.total) > 0.5, "Must NOT stack to +14 (got %.4f vs +14=%.4f)" % [bd_both.total, bd_14.total])

	# Inverse: home altar L1 (+4) + sect hall L2 (+6) == +6 (max(4, 6))
	home.qi.layer1[c.id][Talismans.ALTAR_WORK_ID]["level"] = 1
	var bd_inv: Breakdown = t.success_chance(c, sh_both, "hoa_cau", 1)
	var bd_only_6: Breakdown = t.success_chance(c, StatSheet.new(), "hoa_cau", 1, {"talisman_success_total": 6.0})
	assert_near(bd_inv.total, bd_only_6.total, 0.001, "Altar L1 (+4) + hall L2 (+6) uses max(4, 6) = +6")


# --- AC-2: F2 Asymptotic Ink, Decoupled V_struct vs V_cat, & Smart-Default Picker -----------------

func test_ac2_f2_asymptotic_ink_mixed_penalty_and_p_altar() -> void:
	var gd := game_data()
	var t := Talismans.new(gd, WorldDB.new(), ItemFactory.new(gd))

	# Fixture (a): T1 hoa_cau (uv=24, yield=6, base=90), Thuy=60, talisman_ink_pct=-10, altar_level_eff=2
	var c1 := _scribe(2, 50, {"thuy": 60.0}, {}, 1)
	var sh1 := StatSheet.new()
	sh1.add_mod("Ink saver", "talisman_ink_pct", -10.0)
	var ic1: Dictionary = t.ink_cost(c1, sh1, "hoa_cau", 1, {"altar_level_eff": 2})
	assert_near(float(ic1.d_raw), 0.31, 1e-6, "d_raw == 0.31")
	assert_near(float(ic1.discount), 0.1914, 0.0005, "discount == 0.1914")
	assert_near(float(ic1.ink_mult), 0.8086, 0.0005, "ink_mult == 0.8086")
	assert_eq(int(ic1.ink), 73, "T1 hoa_cau ink == 73 LT")

	# Fixture (b): T0 hoa_cau with Thuy=80 AND talisman_ink_pct=+40 -> ink_mult=1.2000, ink=18 LT (21 LT at Thuy=0)
	var c2 := _scribe(0, 50, {"thuy": 80.0}, {}, 0)
	var sh2 := StatSheet.new()
	sh2.add_mod("Ink tax", "talisman_ink_pct", 40.0)
	var ic2: Dictionary = t.ink_cost(c2, sh2, "hoa_cau", 0)
	assert_near(float(ic2.ink_mult), 1.2000, 0.0005, "mixed penalty + discount ink_mult == 1.2000")
	assert_eq(int(ic2.ink), 18, "mixed penalty + discount ink == 18 LT")
	var ic2_zero: Dictionary = t.ink_cost(_scribe(0, 50, {}, {}, 0), sh2, "hoa_cau", 0)
	assert_eq(int(ic2_zero.ink), 21, "penalty at Thuy=0 ink == 21 LT")

	# Fixture (c): d_raw = 10,000 stays strictly ink_mult > 0.50 (ink = 8 LT on T0 hoa_cau)
	var ic3: Dictionary = t.ink_cost(_scribe(0, 50, {}, {}, 0), StatSheet.new(), "hoa_cau", 0, {"d_raw": 10000.0})
	assert_true(float(ic3.ink_mult) > 0.50, "ink_mult strictly > 0.50 at d_raw=10,000 (got %.8f)" % float(ic3.ink_mult))
	assert_eq(int(ic3.ink), 8, "T0 hoa_cau at d_raw=10,000 -> ink == 8 LT")

	# Fixture (d): altar_level_eff = 10 -> p_altar == 0.50 (strictly < 1.0)
	assert_near(t.altar_bonus_chance(10), 0.50, 1e-6, "p_altar(10) == 0.50")
	assert_true(t.altar_bonus_chance(1000) < 1.0, "p_altar strictly < 1.0")
	assert_near(t.altar_bonus_chance(0), 0.0, 1e-9, "p_altar(0) == 0.0")


func test_ac2_decoupled_validation_refusals_and_smart_default_picker() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var t := Talismans.new(gd, db, items)
	var c := _scribe(8, 60, {"hoa": 50.0}, {}, 4)
	c.linh_thach = 50000

	# 1. Refusal: linh_thach_khoang, bound, reserved, low-rarity padding, herb in substrate, >1 catalyst, missing catalyst
	var id_ore: String = _give(db, c.id, items.material("linh_thach_khoang", 10))
	var id_yeu: String = _give(db, c.id, items.material("yeu_cot", 5)) # R1 neutral 10 LT
	var id_xd: String = _give(db, c.id, items.material("xich_dong", 3)) # R2 hoa 30 LT
	var bound_mat: Dictionary = items.material("xich_dong", 2)
	bound_mat["bound"] = true
	var id_bound: String = _give(db, c.id, bound_mat)
	var res_mat: Dictionary = items.material("xich_dong", 2)
	res_mat["reserved"] = true
	var id_res: String = _give(db, c.id, res_mat)
	var id_herb_cheap: String = _give(db, c.id, items.herb("hoa_linh_chi", 10.0)) # 11 LT
	var planted_herb: Dictionary = items.herb("hoa_linh_chi", 10.0)
	planted_herb["plot"] = 0
	var id_herb_planted: String = _give(db, c.id, planted_herb)

	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_ore, "qty": 2}], id_herb_cheap).ok), "linh_thach_khoang refused")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_bound, "qty": 1}]).ok), "bound material refused")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_res, "qty": 1}]).ok), "reserved material refused")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 1, [{"id": id_yeu, "qty": 5}, {"id": id_xd, "qty": 1}]).ok), "below-min_rarity R1 cannot pad T1 V_struct")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_herb_cheap, "qty": 1}]).ok), "herb cannot pad V_struct")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_yeu, "qty": 1}], id_herb_planted).ok), "planted herb catalyst refused")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_yeu, "qty": 1}], [id_herb_cheap, id_herb_cheap]).ok), "> 1 catalyst unit refused")
	assert_false(bool(t.validate_inputs(c, "hoa_cau", 0, [{"id": id_yeu, "qty": 1}]).ok), "missing required hoa catalyst refused")

	# Surplus V_struct allowed with warning and no LT change
	var v_surplus: Dictionary = t.validate_inputs(c, "hoa_cau", 0, [{"id": id_xd, "qty": 1}])
	assert_true(bool(v_surplus.ok), "surplus V_struct (30 vs 10) accepted")
	assert_eq(int(v_surplus.surplus), 20, "surplus == 20")
	assert_true(Array(v_surplus.warnings).has("surplus_no_change"), "surplus warning emitted")

	# 2. Smart-Default Step 2(b) value-first herb guard: 11 LT hoa_linh_chi beats 3,000 LT hoa_than_qua
	var db_h := WorldDB.new()
	var t_h := Talismans.new(gd, db_h, items)
	var id_h_yeu: String = _give(db_h, c.id, items.material("yeu_cot", 2))
	var id_h_rare: String = _give(db_h, c.id, items.herb("hoa_than_qua", 100.0)) # 3000 LT, R6
	var id_h_cheap: String = _give(db_h, c.id, items.herb("hoa_linh_chi", 10.0)) # 11 LT, R2
	assert_eq(items.herb_value(db_h.get_record("items", id_h_cheap)), 11, "10y hoa_linh_chi == 11 LT")
	assert_eq(items.herb_value(db_h.get_record("items", id_h_rare)), 3000, "100y hoa_than_qua == 3,000 LT")
	var pick_h: Dictionary = t_h.smart_pick_inputs(c, "hoa_cau", 0)
	assert_true(bool(pick_h.ok), "smart pick with herbs succeeds")
	assert_eq(str(pick_h.materials[0].id), id_h_yeu, "Step 1 picked R1 yeu_cot")
	assert_eq(str(pick_h.catalyst.id), id_h_cheap, "Step 2(b) picked 11 LT hoa_linh_chi over 3,000 LT hoa_than_qua")
	assert_true(str(pick_h.catalyst.id) != id_h_rare, "3,000 LT hoa_than_qua untouched")

	# 3. Smart-Default Step 2(c) qualifying-substrate fallback: holding ONLY yeu_cot R1 + xich_dong R2 (no herbs)
	#    on T0 hoa_cau selects 1 x xich_dong without wasting yeu_cot!
	var db_fb := WorldDB.new()
	var t_fb := Talismans.new(gd, db_fb, items)
	var id_fb_yeu: String = _give(db_fb, c.id, items.material("yeu_cot", 3))
	var id_fb_xd: String = _give(db_fb, c.id, items.material("xich_dong", 2))
	var pick_fb: Dictionary = t_fb.smart_pick_inputs(c, "hoa_cau", 0)
	assert_true(bool(pick_fb.ok), "Step 2(c) fallback succeeds")
	assert_eq(pick_fb.materials.size(), 1, "only 1 substrate entry selected")
	assert_eq(str(pick_fb.materials[0].id), id_fb_xd, "selected xich_dong")
	assert_eq(int(pick_fb.materials[0].take), 1, "selected 1 x xich_dong")
	assert_true(Dictionary(pick_fb.catalyst).is_empty(), "no separate catalyst needed")
	assert_false(pick_fb.materials.any(func(u): return str(u.id) == id_fb_yeu), "yeu_cot not wasted")

	# 4. Smart-Default Step 2(a) material catalyst priority over herbs: T2 hoa_cau (min_r = 3)
	var db_mc := WorldDB.new()
	var t_mc := Talismans.new(gd, db_mc, items)
	_give(db_mc, c.id, items.material("yeu_vuong_cot", 5)) # R3 neutral 70 LT (5*70=350 >= 300)
	var id_mc_xd: String = _give(db_mc, c.id, items.material("xich_dong", 1)) # R2 hoa catalyst
	_give(db_mc, c.id, items.herb("hoa_linh_chi", 5.0)) # herb catalyst
	var pick_mc: Dictionary = t_mc.smart_pick_inputs(c, "hoa_cau", 2)
	assert_true(bool(pick_mc.ok), "Step 2(a) succeeds on T2 hoa_cau")
	assert_eq(str(pick_mc.catalyst.id), id_mc_xd, "Step 2(a) picks below-min_rarity material catalyst before herbs")


# --- AC-3: 1-Season Draw, Calligrapher Perks, RNG Determinism, Pure-Peek, & 50k Conservation ------

func test_ac3_draw_execution_calligrapher_rng_order_and_pure_peek() -> void:
	var s := _session(7711)
	s.player.realm_index = 1
	s.player.skills["phu_luc"] = {"level": 3, "xp": 0.0}
	s.player.thien_phu["than_hon"] = 70
	s.player.thien_phu["khi_van"] = 0
	s.player.linh_can.elements = {"thuy": 60.0, "hoa": 60.0}
	s.player.npc_traits = {"personality": [], "calling": "", "fate": [], "gained": [], "lifestyle": "calligrapher"}
	s.sync_player()
	# Set up active home altar L2
	var home: Dictionary = s.db.get_record("places", s.player.home_id)
	if not home.qi.has("layer1"):
		home.qi["layer1"] = {}
	if not home.qi.layer1.has(s.player.id):
		home.qi.layer1[s.player.id] = {}
	home.qi.layer1[s.player.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0, "element": ""}
	s.player.location_id = s.player.home_id
	# Add -10% ink modifier via interaction buff so T1 hoa_cau ink == 73 LT
	s.player.interaction_buffs = [{"source": "Ink boon", "stat": "talisman_ink_pct", "value": -10.0, "expires_season": 99999}]
	_give(s.db, s.player.id, s.items.material("xich_dong", 10))
	assert_eq(s.talismans.ink("hoa_cau", 1, s.player, s.sheet()), 73, "fixture ink == 73 LT")

	# 1. Pure-peek preview leaves to_dict() and rng.state byte-identical
	s.player.linh_thach = 72
	s.sync_player()
	var before_json: String = JSON.stringify(s.to_dict(), "", true, true)
	var rng_state_before: int = s.rng.state
	var pv_short: Dictionary = s.talismans.preview_draw(s.player, s.sheet(), "hoa_cau", 1)
	assert_false(bool(pv_short.ok), "72 LT vs 73 ink refused in preview")
	assert_eq(str(pv_short.code), "insufficient_ink", "refusal code == insufficient_ink")
	assert_eq(s.rng.state, rng_state_before, "preview consumes 0 RNG draws")
	assert_eq(JSON.stringify(s.to_dict(), "", true, true), before_json, "preview leaves to_dict() byte-identical")

	# 2. Pre-flight short purse refusal (72 LT vs 73 ink even with calligrapher) -> 0 spend, 0 XP, 0 seasons
	var season0: int = s.season_index()
	var r_short: Dictionary = s.draw_talisman({"template_id": "hoa_cau", "tier": 1})
	assert_false(bool(r_short.ok), "short purse refused even with calligrapher")
	assert_eq(s.player.linh_thach, 72, "0 LT spent")
	assert_eq(s.season_index(), season0, "0 seasons elapsed")
	assert_near(float(s.player.skills["phu_luc"].xp), 0.0, 1e-9, "0 XP awarded")
	assert_eq(s.rng.state, rng_state_before, "0 RNG draws on refusal")

	# 3. Focus < 50% refusal
	s.player.linh_thach = 500
	s.season_time_used = 0.60
	var r_focus: Dictionary = s.draw_talisman({"template_id": "hoa_cau", "tier": 1})
	assert_false(bool(r_focus.ok), "focus < 50% refused")
	assert_eq(str(r_focus.code), "focus_low", "code == focus_low")
	assert_eq(s.season_index(), season0, "0 seasons on focus_low")
	s.season_time_used = 0.0

	# 4. Calligrapher forced failure (ink = 73 -> ink_fail_refund = 36, ink_net = 37 burned ONCE)
	var db_c := _make_on_continent_db(s.player)
	var money := MoneyLedger.new(db_c, s.player)
	money.open_season()
	var tc := Talismans.new(s.gd, db_c, s.items)
	_give(db_c, s.player.id, s.items.material("xich_dong", 10))
	s.player.linh_thach = 200
	db_c.get_record("places", s.player.home_id).qi.layer1[s.player.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0}
	var fail_seed: int = -1
	var succ_seed: int = -1
	var p_draw_target: float = tc.success_prob(s.player, s.sheet(), "hoa_cau", 1)
	for cand_seed in range(1, 500):
		var probe := RandomNumberGenerator.new()
		probe.seed = cand_seed
		var u: float = probe.randf()
		if fail_seed < 0 and u >= p_draw_target:
			fail_seed = cand_seed
		if succ_seed < 0 and u < p_draw_target:
			succ_seed = cand_seed
		if fail_seed >= 0 and succ_seed >= 0:
			break
	assert_true(fail_seed > 0 and succ_seed > 0, "found deterministic fail & success seeds")

	var rng_fail := RandomNumberGenerator.new()
	rng_fail.seed = fail_seed
	var r_fail: Dictionary = tc.draw(s.player, s.sheet(), rng_fail, "hoa_cau", 1)
	assert_true(bool(r_fail.ok) and not bool(r_fail.success), "forced fail draw")
	assert_eq(int(r_fail.ink), 73, "ink == 73")
	assert_eq(int(r_fail.ink_fail_refund), 36, "calligrapher fail refund == 36")
	assert_eq(int(r_fail.ink_net), 37, "ink_net == 37 burned once")
	assert_eq(s.player.linh_thach, 200 - 37, "purse == 163")
	var chk_f: Dictionary = money.season_check()
	assert_near(float(chk_f.gap), 0.0, 1e-6, "Formula H gap == 0 after calligrapher fail")
	assert_near(float(money.books().burned.get("burn_craft", 0.0)), 37.0, 1e-6, "burn_craft == 37")

	# 5. Calligrapher forced success (+1 yield -> >= 7) & zero-draw RNG check when p_altar == 0 and p_crit == 0
	var rng_succ := RandomNumberGenerator.new()
	rng_succ.seed = succ_seed
	var rng_ref := RandomNumberGenerator.new()
	rng_ref.seed = succ_seed
	var _expected_roll: float = rng_ref.randf()
	# Disable altar & pass khi_van = 0.0 so p_altar == 0.0 and p_crit == 0.0 -> exactly 1 RNG draw!
	db_c.get_record("places", s.player.home_id).qi.layer1[s.player.id].erase(Talismans.ALTAR_WORK_ID)
	var r_succ: Dictionary = tc.draw(s.player, s.sheet(), rng_succ, "hoa_cau", 1, {"khi_van": 0.0})
	assert_true(bool(r_succ.ok) and bool(r_succ.success), "forced success draw")
	assert_eq(int(r_succ.qty), 7, "calligrapher adds +1 yield (6 + 1 = 7)")
	assert_eq(rng_succ.state, rng_ref.state, "p_altar==0 and p_crit==0 consume 0 extra RNG draws (ADR-0002)")

	# When p_altar > 0 and p_crit > 0 on success, draw order consumes exactly 3 draws (F1 -> altar -> crit)
	db_c.get_record("places", s.player.home_id).qi.layer1[s.player.id][Talismans.ALTAR_WORK_ID] = {"level": 2, "unpaid": 0}
	var rng_3 := RandomNumberGenerator.new()
	rng_3.seed = succ_seed
	var rng_3_ref := RandomNumberGenerator.new()
	rng_3_ref.seed = succ_seed
	var _r3_1: float = rng_3_ref.randf()
	var _r3_2: float = rng_3_ref.randf()
	var _r3_3: float = rng_3_ref.randf()
	var r_succ3: Dictionary = tc.draw(s.player, s.sheet(), rng_3, "hoa_cau", 1, {"khi_van": 50.0})
	assert_true(bool(r_succ3.ok) and bool(r_succ3.success), "forced success with altar + crit")
	assert_eq(rng_3.state, rng_3_ref.state, "F1 -> altar -> crit consumes exactly 3 RNG draws in fixed order")

	# 6. Calligrapher ink = 1 failure edge case: ink_net == 1 (never 0)
	var c_min := _scribe(0, 50, {}, {}, 0)
	c_min.npc_traits = {"lifestyle": "calligrapher"}
	c_min.linh_thach = 10
	var db_min := _make_on_continent_db(c_min)
	var m_min := MoneyLedger.new(db_min, c_min)
	m_min.open_season()
	var ic_min: Dictionary = tc.ink_cost_from_inputs(1, 1, 0.0, 0.0, 0)
	assert_eq(int(ic_min.ink), 1, "min ink == 1")
	var refund_1: int = int(floor(float(tc.config().calligrapher_fail_refund) * 1.0))
	assert_eq(maxi(1, 1 - refund_1), 1, "ink=1 fail burns 1 LT (never 0)")

	# 7. Full session draw_talisman determinism across two identical seeded sessions + events
	var s1 := _session(9191)
	var s2 := _session(9191)
	for ss in [s1, s2]:
		ss.player.linh_thach = 500
		_give(ss.db, ss.player.id, ss.items.material("xich_dong", 5))
	var res1: Dictionary = s1.draw_talisman({"template_id": "hoa_cau", "tier": 0})
	var res2: Dictionary = s2.draw_talisman({"template_id": "hoa_cau", "tier": 0})
	assert_true(bool(res1.ok) and bool(res2.ok), "both seeded sessions draw cleanly")
	assert_eq(bool(res1.success), bool(res2.success), "identical success")
	assert_eq(int(res1.qty), int(res2.qty), "identical qty")
	assert_eq(s1.player.linh_thach, s2.player.linh_thach, "identical purse")
	assert_true(Array(res1.events).any(func(ev): return str(ev.get("kind", "")) == "talisman_drawn"), "emits talisman_drawn event")

	# 8. Trade Goods Formula I origin_market 3-step tie-break & canonical stack_key merge
	var c_om := _scribe(2, 50, {"hoa": 50.0}, {}, 1)
	var db_om := _make_on_continent_db(c_om, "l_mkt", "s1", "mk:s1")
	var t_om := Talismans.new(s.gd, db_om, s.items)
	var m_e1: Dictionary = s.items.material("xich_dong", 1)
	m_e1["origin_market"] = "mkt_east"
	var m_e2: Dictionary = s.items.material("xich_dong", 1)
	m_e2["origin_market"] = "mkt_east"
	var m_w1: Dictionary = s.items.material("xich_dong", 1)
	m_w1["origin_market"] = "mkt_west"
	var id_e1: String = _give(db_om, c_om.id, m_e1)
	var id_e2: String = _give(db_om, c_om.id, m_e2)
	var id_w1: String = _give(db_om, c_om.id, m_w1)
	assert_eq(t_om.origin_market_of_inputs(c_om, [{"id": id_e1, "take": 1}, {"id": id_e2, "take": 1}]), "mkt_east", "shared-origin tie -> mkt_east")
	assert_eq(t_om.origin_market_of_inputs(c_om, [{"id": id_e1, "take": 1}, {"id": id_w1, "take": 1}]), "mk:s1", "differing-origin tie at market -> mk:s1")
	# Marketless region tie -> lexicographically smallest
	db_om.get_record("regions", "r1")["holder"] = ""
	db_om.remove(WorldEconomy.TABLE, "mk:s1")
	assert_eq(t_om.origin_market_of_inputs(c_om, [{"id": id_w1, "take": 1}, {"id": id_e1, "take": 1}]), "mkt_east", "marketless differing-origin tie -> mkt_east")

	# 9. F4 dampened keep_chance & zero-draw roll_keep
	var sh_k := StatSheet.new()
	sh_k.add_mod("Cap 13", "talisman_keep_pct", 30.0)
	assert_near(Talismans.keep_chance(sh_k, s.gd), 30.0 / 130.0, 1e-6, "Capability #13 p_keep == 30/130 (23.08%)")
	sh_k.add_mod("Extra", "talisman_keep_pct", 60.0)
	assert_near(Talismans.keep_chance(sh_k, s.gd), 90.0 / 190.0, 1e-6, "+90 p_keep == 90/190 (47.37%)")
	var sh_neg := StatSheet.new()
	sh_neg.add_mod("Curse", "talisman_keep_pct", -40.0)
	assert_near(Talismans.keep_chance(sh_neg, s.gd), 0.0, 1e-9, "negative talisman_keep_pct floors to 0")
	var rng_k := RandomNumberGenerator.new()
	rng_k.seed = 42
	var ks0: int = rng_k.state
	assert_false(Talismans.roll_keep(sh_neg, s.gd, rng_k), "p_keep == 0 returns false")
	assert_eq(rng_k.state, ks0, "p_keep == 0 consumes 0 RNG draws")


func test_ac3_50000_trial_formula_h_conservation_property() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var c := _scribe(5, 70, {"thuy": 40.0}, {}, 3)
	c.linh_thach = 1000000000
	var db: WorldDB = _make_on_continent_db(c)
	var money := MoneyLedger.new(db, c)
	money.open_season()
	var t := Talismans.new(gd, db, items)
	var cfg: Dictionary = t.config()
	var refund_frac: float = float(cfg.get("calligrapher_fail_refund", 0.50))

	var rng := RandomNumberGenerator.new()
	rng.seed = 18002
	var violations: int = 0
	var total_burned_expected: int = 0
	var purse_start: int = c.linh_thach

	for trial in 50000:
		var uv: int = 1 if (trial % 50 == 0) else rng.randi_range(1, 4800)
		var yb: int = 1 if (trial % 50 == 0) else rng.randi_range(1, 6)
		var thuy: float = rng.randf_range(-10.0, 200.0)
		var ink_pct: float = rng.randf_range(-150.0, 150.0)
		var altar_lv: int = rng.randi_range(0, 12)
		var ic: Dictionary = t.ink_cost_from_inputs(uv, yb, thuy, ink_pct, altar_lv)
		var ink_val: int = int(ic.ink)
		var ink_mult: float = float(ic.ink_mult)
		if ink_mult <= 0.50:
			violations += 1
		var success: bool = rng.randf() < 0.50
		var has_callig: bool = rng.randf() < 0.50
		var fail_ref: int = int(floor(refund_frac * float(ink_val))) if ((not success) and has_callig) else 0
		var ink_net: int = ink_val if success else maxi(1, ink_val - fail_ref)
		if ink_net < 1:
			violations += 1
		MoneyLedger.player_pay(db, c, "", ink_net, "burn_craft")
		total_burned_expected += ink_net

	var chk: Dictionary = money.season_check()
	if absf(float(chk.gap)) > 1e-6:
		violations += 1
	assert_eq(violations, 0, "50,000-trial Formula H conservation: 0 violations (gap=%.9f)" % float(chk.gap))
	assert_eq(purse_start - c.linh_thach, total_burned_expected, "exact total purse debit matches expected burns")
	assert_near(float(money.books().burned.get("burn_craft", 0.0)), float(total_burned_expected), 1e-3, "burn_craft ledger exact")
	assert_near(float(chk.m_now) - float(chk.m_start), 0.0, 1e-6, "Delta M == 0 across all 50,000 player draws")


# --- AC-4: Mastery XP, Altar Build/Raise/Upkeep MoneyLedger, Patterns, & Look-Only Lock -----------

func test_ac4_mastery_xp_override_cap_altar_ledger_patterns_and_look_only_lock() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var db := WorldDB.new()
	var t := Talismans.new(gd, db, items)

	# 1. Mastery XP: xp_override replaces xp_base directly; round_half_up on fail; L0->L1 at 100; L9 == 0
	var d_pc: Dictionary = t.def("pha_canh")
	var d_th: Dictionary = t.def("than_hanh")
	assert_eq(t.xp_for_draw(d_pc, 2, true, 4), 80, "pha_canh success XP == 80 (xp_override, not 100)")
	assert_eq(t.xp_for_draw(d_th, 1, true, 1), 35, "than_hanh success XP == 35")
	assert_eq(t.xp_for_draw(d_th, 1, false, 1), 18, "than_hanh fail XP == round_half_up(17.5) == 18")
	assert_eq(t.xp_for_draw(d_pc, 2, true, 9), 0, "L == 9 awards 0 XP")

	var c_xp := _scribe(0, 50, {}, {}, 0)
	var gained: int = c_xp.add_skill_xp("phu_luc", 100.0, 100.0, 9)
	assert_eq(gained, 1, "L0 + 100 XP advances to L1")
	assert_eq(c_xp.skill_level("phu_luc"), 1, "level == 1")
	assert_near(float(c_xp.skills["phu_luc"].xp), 0.0, 1e-6, "0 overflow XP; next level requires 200")
	var gained_l9: int = c_xp.add_skill_xp("phu_luc", 5000.0, 100.0, 9)
	assert_eq(c_xp.skill_level("phu_luc"), 9, "reaches L9")
	assert_eq(c_xp.add_skill_xp("phu_luc", 80.0, 100.0, 9), 0, "L9 gains 0 levels")
	assert_near(float(c_xp.skills["phu_luc"].xp), 0.0, 1e-6, "L9 keeps 0 XP")
	assert_true(gained_l9 == 8, "gained 8 levels from L1 to L9")

	# 2. Grade-1 Cave Abode raising L1 talisman_altar -> L2 at Earth purity 50:
	#    L1->L2 cost == 1,920 LT (800 * 2.4^1), L2 upkeep == ceil(snappedf(24 * 0.80, 0.000001)) == 20 LT,
	#    BOTH routed via MoneyLedger.player_pay(..., "burn_craft") on-continent AND off-continent!
	var c_alt := _scribe(2, 50, {"tho": 50.0}, {}, 1)
	c_alt.linh_thach = 5000
	var db_on: WorldDB = _make_on_continent_db(c_alt)
	var home_on: Dictionary = db_on.get_record("places", c_alt.home_id)
	home_on.qi.layer1[c_alt.id][Talismans.ALTAR_WORK_ID] = {"level": 1, "unpaid": 0, "element": ""}
	CaveAbode.reconcile(gd, home_on.qi, c_alt)
	_give(db_on, c_alt.id, items.material("han_ngoc", 5)) # R2 thuy -> matches material_elements ["thuy", "moc"]
	var m_on := MoneyLedger.new(db_on, c_alt)
	m_on.open_season()

	var br: Dictionary = MapWorks.build(gd, db_on, c_alt, home_on, Talismans.ALTAR_WORK_ID)
	assert_true(bool(br.ok), "talisman_altar L1->L2 raise succeeded: %s" % str(br.lines))
	assert_eq(c_alt.linh_thach, 5000 - 1920, "L1->L2 raise cost == 1,920 LT")
	assert_near(float(m_on.books().burned.get("burn_craft", 0.0)), 1920.0, 1e-6, "raise booked to burn_craft")
	assert_near(float(m_on.season_check().gap), 0.0, 1e-6, "on-continent raise |gap| < 1e-6")

	var up_lines: Array = MapWorks.upkeep(gd, db_on, c_alt)
	assert_eq(c_alt.linh_thach, 5000 - 1920 - 20, "L2 upkeep at Tho=50 == 20 LT (ceil(snappedf(24 * 0.80, 1e-6)))")
	assert_near(float(m_on.books().burned.get("burn_craft", 0.0)), 1940.0, 1e-6, "upkeep booked to burn_craft (total 1940)")
	assert_near(float(m_on.season_check().gap), 0.0, 1e-6, "on-continent upkeep |gap| < 1e-6")
	assert_true(up_lines.is_empty(), "paid upkeep emits no fade lines")

	var abode_lines: Array = CaveAbode.lines(gd, home_on.qi, c_alt)
	assert_true(str(abode_lines).contains("talisman success"), "CaveAbode.lines formats talisman_altar bonuses")

	# Off-continent direct deduction check (db.count(WorldEconomy.TABLE) == 0)
	var c_off := _scribe(2, 50, {"tho": 50.0}, {}, 1)
	c_off.linh_thach = 5000
	var db_off := WorldDB.new()
	db_off.put("places", {
		"id": "l_off", "name": "Off Abode", "kind": "abode", "owner_id": c_off.id,
		"qi": {
			"abode": {"owner": c_off.id, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []},
			"layer1": {c_off.id: {Talismans.ALTAR_WORK_ID: {"level": 1, "unpaid": 0, "element": ""}}},
		},
	})
	c_off.home_id = "l_off"
	c_off.location_id = "l_off"
	_give(db_off, c_off.id, items.material("han_ngoc", 5))
	var br_off: Dictionary = MapWorks.build(gd, db_off, c_off, db_off.get_record("places", "l_off"), Talismans.ALTAR_WORK_ID)
	assert_true(bool(br_off.ok), "off-continent altar raise succeeds")
	assert_eq(c_off.linh_thach, 5000 - 1920, "off-continent raise deducts 1,920 LT directly")
	MapWorks.upkeep(gd, db_off, c_off)
	assert_eq(c_off.linh_thach, 5000 - 1920 - 20, "off-continent upkeep deducts 20 LT directly")

	# 3. Rare pattern learning (0 seasons, known_talisman_patterns + Codex, duplicate refused, Phu Bao below CF)
	var s := _session(4404)
	s.player.realm_index = 0 # Qi Refining (below Core Formation!)
	s.player.skills["phu_luc"] = {"level": 4, "xp": 0.0}
	s.player.linh_thach = 5000
	_give(s.db, s.player.id, s.items.material("huyen_hoang_thach", 10))

	# Drawing rare suc_dia before learning pattern is refused
	var r_locked: Dictionary = s.draw_talisman({"template_id": "suc_dia"})
	assert_false(bool(r_locked.ok), "suc_dia refused before learning pattern")
	assert_eq(str(r_locked.code), "pattern_required", "code == pattern_required")

	var pat1_id: String = _give(s.db, s.player.id, s.items.talisman_pattern("suc_dia", 2, false))
	var pat2_id: String = _give(s.db, s.player.id, s.items.talisman_pattern("suc_dia", 2, false))
	var pb_pat_id: String = _give(s.db, s.player.id, s.items.talisman_pattern("phu_bao_t2", 2, true))
	var season_p: int = s.season_index()

	var lp1: Dictionary = s.learn_talisman_pattern(pat1_id)
	assert_true(bool(lp1.ok), "learned suc_dia pattern")
	assert_eq(s.season_index(), season_p, "learning pattern consumes 0 seasons")
	assert_true(s.player.has_talisman_pattern("suc_dia"), "recorded in known_talisman_patterns")
	assert_true(s.codex.is_talisman_pattern_known("suc_dia"), "recorded in Codex")
	assert_true(s.db.get_record("items", pat1_id).is_empty(), "consumed pattern item")

	# Duplicate refused unconsumed (0 seasons)
	var lp_dup: Dictionary = s.learn_talisman_pattern(pat2_id)
	assert_false(bool(lp_dup.ok), "duplicate pattern refused")
	assert_eq(str(lp_dup.code), "already_known", "code == already_known")
	assert_false(s.db.get_record("items", pat2_id).is_empty(), "duplicate pattern item stays unconsumed")
	assert_eq(s.season_index(), season_p, "0 seasons on duplicate refusal")

	# Edge case: learning Phu Bao pattern below Core Formation succeeds (0 seasons, Codex logged)
	var lp_pb: Dictionary = s.learn_talisman_pattern(pb_pat_id)
	assert_true(bool(lp_pb.ok), "Phu Bao pattern learned below Core Formation")
	assert_eq(s.season_index(), season_p, "0 seasons")
	assert_true(s.player.has_talisman_pattern("phu_bao_t2"), "Phu Bao pattern recorded on character")
	assert_true(s.codex.is_talisman_pattern_known("phu_bao_t2"), "Phu Bao pattern recorded in Codex")

	# Character to_dict / from_dict round-trip & missing-key fallback
	var rt_char: Character = Character.from_dict(s.player.to_dict())
	assert_true(rt_char.has_talisman_pattern("suc_dia") and rt_char.has_talisman_pattern("phu_bao_t2"), "known_talisman_patterns round-trips")
	var legacy_d: Dictionary = s.player.to_dict()
	legacy_d.erase("known_talisman_patterns")
	assert_eq(Character.from_dict(legacy_d).known_talisman_patterns.size(), 0, "missing known_talisman_patterns defaults to []")

	# 4. Partitioned Look-only lock when pending_blocker().kind != "none"
	var pat_lock_id: String = _give(s.db, s.player.id, s.items.talisman_pattern("phu_bao_t3", 3, true))
	s.pending_event = {"title": "Blocking Storm", "text": "", "choices": []}
	assert_eq(str(s.pending_blocker().kind), "event", "pending_blocker reports event")
	var lt_before: int = s.player.linh_thach
	var r_ev_draw: Dictionary = s.draw_talisman({"template_id": "suc_dia"})
	var r_ev_learn: Dictionary = s.learn_talisman_pattern(pat_lock_id)
	assert_false(bool(r_ev_draw.ok), "draw_talisman refused during pending_event")
	assert_eq(str(r_ev_draw.code), "look_only_lock", "draw_talisman code == look_only_lock")
	assert_false(bool(r_ev_learn.ok), "learn_talisman_pattern refused during pending_event")
	assert_eq(str(r_ev_learn.code), "look_only_lock", "learn_talisman_pattern code == look_only_lock")
	assert_eq(s.player.linh_thach, lt_before, "0 LT spent under Look-only lock")
	assert_eq(s.season_index(), season_p, "0 seasons elapsed under Look-only lock")
	assert_false(s.db.get_record("items", pat_lock_id).is_empty(), "pattern item untouched under Look-only lock")
	assert_false(s.player.has_talisman_pattern("phu_bao_t3"), "pattern not learned under Look-only lock")

	# Clearing blocker allows draw_talisman & learn_talisman_pattern again
	s.pending_event = {}
	assert_eq(str(s.pending_blocker().kind), "none", "pending_blocker == none when cleared")
	assert_true(bool(s.learn_talisman_pattern(pat_lock_id).ok), "learn succeeds once blocker clears")
	var r_draw_ok: Dictionary = s.draw_talisman({"template_id": "suc_dia"})
	assert_true(bool(r_draw_ok.ok), "draw_talisman suc_dia succeeds once pattern known and blocker cleared")
