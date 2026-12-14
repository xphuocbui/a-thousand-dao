extends DaoTestSuite
## Story 003 (d1-great-projects): Formula F4 lever scaling, deterministic Rule 2 multi-project
## aggregation, structured Breakdown helpers, zero-arbitrage invariants, and all 10 Great Projects
## wired into their live host systems.
## Covers AC-GP-09, AC-GP-10, AC-GP-11, AC-GP-12, AC-GP-28.


func _make_base_world() -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "20261203"})
	db.put("sects", {
		"id": "s1",
		"name": "Thiên Xu Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": "l1",
		"region_id": "r1",
		"treasury": 100000.0,
		"dials": {"openness": 3},
		"levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4},
		"invested": {"holdings": 40000.0, "institutions": 40000.0, "military": 40000.0, "trade": 40000.0},
		"wars": [],
	})
	db.put("sects", {
		"id": "s2",
		"name": "Bắc Minh Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": "l4",
		"region_id": "r2",
		"treasury": 100000.0,
		"dials": {"openness": 3},
		"levels": {"holdings": 4, "institutions": 4, "military": 4, "trade": 4},
		"invested": {"holdings": 40000.0, "institutions": 40000.0, "military": 40000.0, "trade": 40000.0},
		"wars": [],
	})
	db.put("regions", {"id": "r1", "name": "Đông Vực", "holder": "s1", "places": ["l1", "l2", "l3"], "halls": {}, "price_index": {"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0}})
	db.put("regions", {"id": "r2", "name": "Tây Vực", "holder": "s2", "places": ["l4", "l5"], "halls": {}, "price_index": {"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0}})
	db.put("regions", {"id": "r3", "name": "Biên Cương", "holder": "s1", "places": ["l6", "l7"], "halls": {}, "price_index": {"herb": 1.0, "ore": 1.0, "beast": 1.0, "special": 1.0}})
	db.put(Provinces.TABLE, {
		"id": "v1", "name": "Đông Thành Phủ", "kind": "settlement", "region_id": "r1",
		"seat_place": "l1", "seat_kind": "great_seat", "places": ["l1", "l2", "l3"],
		"buildings": [], "modifiers": [], "own_value": {}, "production_value": {}, "production_class": {},
		"population": 10.0, "infra_old": 0.0, "road_tiles": 2, "river_tiles": 2, "goods_fixed": false,
	})
	db.put(Provinces.TABLE, {
		"id": "v2", "name": "Tây Hải Phủ", "kind": "settlement", "region_id": "r2",
		"seat_place": "l4", "seat_kind": "city", "places": ["l4", "l5"],
		"buildings": [], "modifiers": [], "own_value": {}, "production_value": {}, "production_class": {},
		"population": 8.0, "infra_old": 0.0, "road_tiles": 1, "river_tiles": 2, "goods_fixed": false,
	})
	db.put(Provinces.TABLE, {
		"id": "v3", "name": "Biên Trấn Phủ", "kind": "settlement", "region_id": "r3",
		"seat_place": "l6", "seat_kind": "town", "places": ["l6", "l7"],
		"buildings": [], "modifiers": [], "own_value": {}, "production_value": {}, "production_class": {},
		"population": 6.0, "infra_old": 0.0, "road_tiles": 1, "river_tiles": 0, "goods_fixed": false,
	})
	db.put(Provinces.TABLE, {
		"id": "v600", "name": "Phụ Tinh Lĩnh", "kind": "wilderness", "region_id": "r1",
		"pass_to": [], "dist": 1,
		"seat_place": "", "seat_kind": "", "places": ["l181"],
		"buildings": [], "modifiers": [], "own_value": {}, "production_value": {}, "production_class": {},
		"population": 0.0, "goods_fixed": false,
	})
	var base_qi := {
		"settled": true,
		"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0},
		"natural": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0},
		"variants": {},
		"temp": 20.0,
		"rain": 50.0,
		"land_density": 1.2,
	}
	db.put("places", {
		"id": "l1", "continent_id": 5, "name": "Thiên Xu Tông", "kind": "great_seat",
		"region_id": "r1", "province_id": "v1", "holder": "s1", "sect_id": "s1",
		"market": true, "density": 1.4, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l2", "continent_id": 39, "name": "Tử Điện Thành", "kind": "city",
		"region_id": "r1", "province_id": "v1", "holder": "s1",
		"market": true, "density": 1.5, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l3", "continent_id": 47, "name": "Đào Sa Thị", "kind": "market",
		"region_id": "r1", "province_id": "v1", "holder": "s1",
		"market": true, "density": 1.1, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l4", "continent_id": 34, "name": "Khai Dương Thành", "kind": "city",
		"region_id": "r2", "province_id": "v2", "holder": "s2", "sect_id": "s2",
		"market": true, "port": true, "density": 1.2, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l5", "continent_id": 145, "name": "Đào Khê Thôn", "kind": "village",
		"region_id": "r2", "province_id": "v2", "holder": "s2",
		"market": true, "density": 1.0, "temp_c": 18.0, "rain_mm": 1800.0, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l6", "continent_id": 33, "name": "Biên Thành", "kind": "town",
		"region_id": "r3", "province_id": "v3", "holder": "s1",
		"market": true, "density": 1.0, "qi": base_qi.duplicate(true),
	})
	db.put("places", {
		"id": "l7", "continent_id": 35, "name": "Biên Đồn", "kind": "town",
		"region_id": "r3", "province_id": "v3", "holder": "s1",
		"market": true, "density": 1.0, "qi": base_qi.duplicate(true),
	})
	var wild_qi: Dictionary = base_qi.duplicate(true)
	wild_qi["settled"] = false
	db.put("places", {
		"id": "l181", "continent_id": 181, "name": "Phụ Tinh Phong", "kind": "peak",
		"region_id": "r1", "province_id": "v600", "holder": "",
		"market": false, "density": 1.3, "qi": wild_qi,
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk_s1", "sect_id": "s1", "pool": 500000.0,
		"regions": {"r1": {"d": 10.0, "p_loc": {"herb1": 1.0, "pill1": 1.0, "artifact1": 1.0}, "d_r": {"herb1": 200.0, "pill1": 200.0, "artifact1": 200.0}}, "r3": {"d": 25.0, "p_loc": {}, "d_r": {}}},
		"classes": {"herb1": {"kind": "herb", "p": 1.0, "cover": 2.0, "d_min": 50.0, "d": 200.0, "s": 200.0, "stock": 100.0, "pool": {}}},
		"crafted": {"pill1": {"kind": "pill", "p": 1.0, "d": 200.0, "d_min": 50.0}, "artifact1": {"kind": "artifact", "p": 1.0, "d": 200.0, "d_min": 50.0}},
		"player": {"sold_at": {}, "bought_at": {}},
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk_s2", "sect_id": "s2", "pool": 500000.0,
		"regions": {"r2": {"d": 10.0, "p_loc": {"herb1": 1.0, "pill1": 1.0}, "d_r": {"herb1": 200.0, "pill1": 200.0}}},
		"classes": {"herb1": {"kind": "herb", "p": 1.0, "cover": 2.0, "d_min": 50.0, "d": 200.0, "s": 200.0, "stock": 100.0, "pool": {}}},
		"crafted": {"pill1": {"kind": "pill", "p": 1.0, "d": 200.0, "d_min": 50.0}},
		"player": {"sold_at": {}, "bought_at": {}},
	})
	return {"gd": gd, "db": db}


func _make_player(id: String = "p_test", sect_id: String = "s1", loc_id: String = "l1", realm: int = 1) -> Character:
	var c := Character.new()
	c.id = id
	c.name = "Tester"
	c.is_player = true
	c.sect_id = sect_id
	c.location_id = loc_id
	c.home_id = loc_id
	c.realm_index = realm
	c.linh_thach = 500000
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"moc": 70.0, "hoa": 70.0}
	c.thien_phu = {"ngo_tinh": 50, "dao_tam": 50, "mi_luc": 50, "khi_van": 50, "can_cot": 50, "than_hon": 50}
	return c


func _put_gp(db: WorldDB, place_id: String, prov_id: String, kind: String, stage: int, refinement: int = 0, standing_state: String = GreatProjects.STANDING_INTACT) -> Dictionary:
	var place: Dictionary = db.peek_record("places", place_id)
	var cid: int = int(place.get("continent_id", -1))
	var rec: Dictionary = GreatProjects.make_record(place_id, cid, prov_id, kind, stage, {
		"refinement": refinement,
		"standing_state": standing_state,
	})
	db.put(GreatProjects.TABLE, rec)
	return rec


# --- AC-1: F4 Canonical Scaling, Neutral/Damaged/Unpaid & Extreme Bounds (AC-GP-09) -----------

func test_f4_canonical_scaling_neutral_damaged_unpaid_and_extreme_bounds() -> void:
	var gd := game_data()

	# Pure F4 primitives
	assert_float(GreatProjects.l_eff(0.12, 0, 0)).is_equal_approx(0.0, 1e-12)
	assert_float(GreatProjects.l_eff(0.12, 5, 0)).is_equal_approx(0.60, 1e-12)
	assert_float(GreatProjects.l_eff(0.12, 5, 20)).is_equal_approx(0.12 * (5.0 + log(21.0)), 1e-12)

	for x in [0.0, 1.0, 5.0, 20.0, 1000.0]:
		var h: float = GreatProjects.h_red(x, 0.25)
		assert_true(h > 0.0 and h <= 1.0, "H_red strictly in (0, 1] at x=%s" % str(x))
		var dm: float = GreatProjects.d_miss(0.40, 0.25, x)
		assert_true(dm >= 0.40 and dm <= 1.0, "D_miss strictly in [p, 1] at x=%s" % str(x))
	for r in [0, 1, 5, 20, 1000]:
		var ac: float = GreatProjects.a_cap(true, r, 0.30, 0.5)
		assert_true(ac >= 0.0 and ac < 0.30, "A_cap strictly in [0, M_asym) at R=%d" % r)
	assert_float(GreatProjects.a_cap(false, 20, 0.30, 0.5)).is_equal_approx(0.0, 1e-12)

	# Verify every one of the 10 kinds at s=0, N_k(R=0), R=1, R=5, R=20, unpaid, damaged
	for kind in GreatProjects.kind_order(gd):
		var n_k: int = GreatProjects.stage_count(gd, kind)
		var rec_unbuilt: Dictionary = GreatProjects.make_record("l1", 1, "v1", kind, 0, {"standing_state": GreatProjects.STANDING_UNBUILT})
		assert_eq(GreatProjects.effective_stage(rec_unbuilt), 0)
		assert_false(GreatProjects.is_perk_active(gd, rec_unbuilt))
		assert_float(GreatProjects.eff_scale_e(gd, rec_unbuilt)).is_equal_approx(0.0, 1e-12)

		var rec_unpaid: Dictionary = GreatProjects.make_record("l1", 1, "v1", kind, n_k, {"refinement": 5, "standing_state": GreatProjects.STANDING_UNPAID})
		assert_eq(GreatProjects.effective_stage(rec_unpaid), 0, "%s unpaid -> effective_stage 0" % kind)
		assert_eq(GreatProjects.effective_refinement(gd, rec_unpaid), 0, "%s unpaid -> R_eff 0" % kind)
		assert_false(GreatProjects.is_perk_active(gd, rec_unpaid), "%s unpaid -> perk OFF" % kind)

		var rec_damaged: Dictionary = GreatProjects.make_record("l1", 1, "v1", kind, n_k, {"refinement": 5, "standing_state": GreatProjects.STANDING_DAMAGED})
		assert_eq(GreatProjects.effective_stage(rec_damaged), maxi(0, n_k - 1), "%s damaged -> stage-1" % kind)
		assert_eq(GreatProjects.effective_refinement(gd, rec_damaged), 0, "%s damaged -> R_eff 0" % kind)
		assert_false(GreatProjects.is_perk_active(gd, rec_damaged), "%s damaged -> perk OFF" % kind)

		for r in [0, 1, 5, 20]:
			var rec_ok: Dictionary = GreatProjects.make_record("l1", 1, "v1", kind, n_k, {"refinement": r, "standing_state": GreatProjects.STANDING_INTACT})
			assert_eq(GreatProjects.effective_stage(rec_ok), n_k)
			assert_eq(GreatProjects.effective_refinement(gd, rec_ok), r)
			assert_true(GreatProjects.is_perk_active(gd, rec_ok), "%s intact at N_k R=%d -> perk ON" % [kind, r])
			assert_float(GreatProjects.eff_scale_e(gd, rec_ok)).is_equal_approx(float(n_k) + log(1.0 + float(r)), 1e-12)

	# Extreme bounds at R = 20: settled_density_cap < 2.10, linh_dien < 1.10x, tinh_that < 3.0 pp
	assert_true(1.80 + GreatProjects.a_cap(true, 20, 0.30, 0.5) < 2.10, "tu_linh_dai_tran city cap < 2.10 at R=20")
	assert_true(1.0 + GreatProjects.a_cap(true, 20, 0.10, 0.5) < 1.10, "linh_dien Δage mult < 1.10 at R=20")
	assert_true(GreatProjects.a_cap(true, 20, 3.0, 0.5) < 3.0, "tinh_that q_extras < 3.0 pp at R=20")


# --- Project 1: tu_linh_dai_tran (LandQi, MapWorks, Formations) -------------------------------

func test_tu_linh_dai_tran_density_cap_and_layer1_upkeep() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c := _make_player("p1", "s1", "l2", 1)
	var place: Dictionary = db.get_record("places", "l2")

	# Baseline without monument
	var base_st: Dictionary = LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l2")
	assert_float(float(base_st.total)).is_equal_approx(1.5, 1e-6)

	# Complete tu_linh_dai_tran at Stage 5, R = 0 -> ΔD2u = 0.60, cap lifted by 0.30*(0.5/1.5) = 0.10 -> 1.90
	_put_gp(db, "l2", "v1", "tu_linh_dai_tran", 5, 0)
	var gp_st0: Dictionary = LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l2")
	assert_float(float(gp_st0.cap)).is_equal_approx(1.90, 1e-6)
	assert_float(float(gp_st0.total)).is_equal_approx(1.90, 1e-6) # 1.50 + 0.60 = 2.10 clamped to lifted cap 1.90
	assert_true(str(gp_st0.lines).contains("settled cap lifted"), "cap lift shown in stacked_density lines")

	# At R = 20, cap stays strictly < 2.10
	_put_gp(db, "l2", "v1", "tu_linh_dai_tran", 5, 20)
	var gp_st20: Dictionary = LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l2")
	assert_true(float(gp_st20.cap) > 2.05 and float(gp_st20.cap) < 2.10, "city cap < 2.10 at R=20 (got %.4f)" % float(gp_st20.cap))

	# Unpaid -> neutral
	_put_gp(db, "l2", "v1", "tu_linh_dai_tran", 5, 5, GreatProjects.STANDING_UNPAID)
	var gp_unpaid: Dictionary = LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l2")
	assert_float(float(gp_unpaid.total)).is_equal_approx(1.5, 1e-6)
	assert_float(float(gp_unpaid.cap)).is_equal_approx(1.80, 1e-6)

	# Layer-1 Tụ Linh Trận yearly upkeep cut (F5-gated, min 1 LT, other formations untouched)
	_put_gp(db, "l2", "v1", "tu_linh_dai_tran", 5, 4) # 1 / (1 + 0.20 * 5) = 0.50
	c.formations = {"tu_linh": 3, "thanh_moc": 2}
	c.skills["tran_phap"] = {"level": 5, "xp": 0.0}
	var form := Formations.new(gd, db)
	var base_tl_only: int = int(roundf(float(form.def("tu_linh").upkeep_lt_per_level) * 3.0))
	var base_other: int = int(roundf(float(form.def("thanh_moc").upkeep_lt_per_level) * 2.0))
	# Member (free F5 access): tu_linh gets x0.50, thanh_moc stays full
	var up_member: int = form.upkeep(c)
	assert_eq(up_member, base_other + maxi(1, GreatProjects.round_half_up(float(base_tl_only) * 0.5)), "member gets 0.50x on tu_linh only")

	# Paid outsider without toggle -> NO discount; with toggle -> gets discount
	var outsider := _make_player("p_out", "", "l2", 1)
	outsider.formations = {"tu_linh": 3}
	outsider.skills["tran_phap"] = {"level": 5, "xp": 0.0}
	assert_eq(form.upkeep(outsider), base_tl_only, "outsider without toggle pays full upkeep")
	outsider.gp_access_toggles["l2"] = 1
	assert_eq(form.upkeep(outsider), maxi(1, GreatProjects.round_half_up(float(base_tl_only) * 0.5)), "outsider with toggle gets 0.50x upkeep")

	# Extreme R = 1000 still respects min 1 LT
	_put_gp(db, "l2", "v1", "tu_linh_dai_tran", 5, 1000)
	c.formations = {"tu_linh": 1}
	assert_true(form.upkeep(c) >= 1, "tu_linh upkeep never drops below 1 LT")


# --- Project 2: linh_mach_cu (LandQi, HerbFit, MapProduction AC-GP-11) ------------------------

func test_linh_mach_cu_density_element_herb_fit_and_reserve_drain_excludes_linh_thach() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c := _make_player("p1", "s2", "l5", 1)
	c.linh_can.elements = {"moc": 80.0}
	var place: Dictionary = db.get_record("places", "l5")
	place["element"] = "moc"

	# Baseline density, land_match, herb_fit
	var base_d: float = float(LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l5").total)
	var base_m: float = LandQi.land_match(c, gd, place.qi, db, "l5").total
	var moc_herb: Dictionary = {}
	for h in gd.herbs():
		if str(h.get("element", "")) == "moc" and h.has("temp_ideal"):
			moc_herb = h
			break
	assert_false(moc_herb.is_empty(), "found moc herb template")
	var base_hf: float = float(HerbFit.fit(gd, moc_herb, place, db).fit)

	# Complete linh_mach_cu at Stage 3, R = 5 -> ΔD2p = 0.05*(3 + ln(6)), Δs_2 = 5*(3 + ln(6)), D_miss(fit, 0.25, 6), drain = 0.40
	_put_gp(db, "l5", "v2", "linh_mach_cu", 3, 5)
	var gp_d: float = float(LandQi.stacked_density(gd, c, place.qi, float(place.density), 0.0, 0.0, 0.0, db, "l5").total)
	var exp_d2p: float = 0.05 * (3.0 + log(6.0))
	assert_float(gp_d - base_d).is_equal_approx(exp_d2p, 1e-6)

	var gp_m: float = LandQi.land_match(c, gd, place.qi, db, "l5").total
	assert_true(gp_m > base_m + 0.05, "vein element share push increases moc land_match")

	var gp_hf: float = float(HerbFit.fit(gd, moc_herb, place, db).fit)
	var exp_fit: float = GreatProjects.d_miss(base_hf, 0.25, 6.0)
	assert_float(gp_hf).is_equal_approx(exp_fit, 1e-6)

	# AC-GP-11: reserve drain at R = 5 -> ore site drain x0.40, linh_thach site STRICTLY x1.00!
	assert_float(GreatProjects.reserve_drain_mult(gd, db, "v2", "ore")).is_equal_approx(0.40, 1e-9)
	assert_float(GreatProjects.reserve_drain_mult(gd, db, "v2", "herb")).is_equal_approx(0.40, 1e-9)
	assert_float(GreatProjects.reserve_drain_mult(gd, db, "v2", "linh_thach")).is_equal_approx(1.0, 1e-9)

	# Verify live MapProduction.season reserve step on both ore site and linh_thach site in v2
	var p_ore := {
		"id": "l_ore", "name": "Thiết Khoáng", "kind": "mine", "region_id": "r2", "province_id": "v2",
		"holder": "s2", "density": 1.2,
		"site": {"resource": "tinh_thiet", "kind": "ore", "grade": "mid", "base_output": 100.0, "reserve_max": 2000.0, "reserve": 1900.0, "worked": true, "settle_w": 1.0, "last_output": 0.0},
	}
	var p_lt := {
		"id": "l_lt", "name": "Linh Thạch Mạch", "kind": "spirit_vein", "region_id": "r2", "province_id": "v2",
		"holder": "s2", "density": 1.6,
		"site": {"resource": "linh_thach", "kind": "linh_thach", "grade": "mid", "base_output": 100.0, "reserve_max": 2000.0, "reserve": 1900.0, "worked": true, "settle_w": 1.0, "last_output": 0.0},
	}
	db.put("places", p_ore)
	db.put("places", p_lt)
	MapProduction.season(gd, db, false, true)
	var cfg_mp: Dictionary = gd.file(MapProduction.DATA_FILE)
	var sustain_f: float = float(cfg_mp.sustain_frac)
	var ore_out: float = float(db.get_record("places", "l_ore").site.last_output)
	var lt_out: float = float(db.get_record("places", "l_lt").site.last_output)
	assert_true(ore_out > sustain_f * 100.0, "ore site produces above sustain_frac so drain occurs")
	assert_true(lt_out > sustain_f * 100.0, "linh_thach site produces above sustain_frac so drain occurs")
	var exp_ore_res: float = snappedf(1900.0 - (ore_out - sustain_f * 100.0) * 0.40, 0.01)
	var exp_lt_res: float = snappedf(1900.0 - (lt_out - sustain_f * 100.0) * 1.00, 0.01)
	assert_float(float(db.get_record("places", "l_ore").site.reserve)).is_equal_approx(exp_ore_res, 0.02)
	assert_float(float(db.get_record("places", "l_lt").site.reserve)).is_equal_approx(exp_lt_res, 0.02)


# --- Project 3: linh_dien (Provinces out/cap_b/blight, HerbField direct Δage) -----------------

func test_linh_dien_province_herb_out_cap_b_blight_and_private_field_age() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c := _make_player("p1", "s2", "l5", 1)
	var sh := StatSheet.new()
	var items := ItemFactory.new(gd)
	var hf := HerbField.new(gd, db, items)

	# Complete linh_dien Stage 3, R = 1 -> herb_out = 150*(3+ln(2)), cap_b = 0.04*(3+ln(2)), blight = 1/(1+0.8)
	_put_gp(db, "l5", "v2", "linh_dien", 3, 1)
	var ph: Dictionary = GreatProjects.province_herb_out_and_cap(gd, db, "v2")
	var e1: float = 3.0 + log(2.0)
	assert_float(float(ph.herb_out)).is_equal_approx(150.0 * e1, 1e-6)
	assert_float(float(ph.cap_b)).is_equal_approx(0.04 * e1, 1e-6)
	assert_float(GreatProjects.province_shock_mult(gd, db, "v2", "blight")).is_equal_approx(1.0 / 1.80, 1e-9)

	# Live Provinces.season adds out[gp, herb] into production_value without mutating own_value cumulatively
	Provinces.season(gd, db)
	var pv2: Dictionary = db.get_record(Provinces.TABLE, "v2")
	var tot_herb_1: float = float(pv2.get("production_total", 0.0))
	assert_float(tot_herb_1).is_equal_approx(150.0 * e1, 1e-3)
	Provinces.season(gd, db)
	assert_float(float(db.get_record(Provinces.TABLE, "v2").get("production_total", 0.0))).is_equal_approx(tot_herb_1, 1e-3)

	# HerbField direct Δage * (1 + A_cap) (< 1.10x, NOT via hgp!)
	var h_rec: Dictionary = items.herb("ngung_khi_thao", 10.0)
	h_rec["owner_id"] = c.id
	h_rec["plot"] = 0
	var hid: String = db.add("items", h_rec)
	var age_before: float = float(db.get_record("items", hid).age)
	hf.grow(c, sh, 4)
	var delta_with_gp: float = float(db.get_record("items", hid).age) - age_before
	var exp_mult: float = 1.0 + GreatProjects.a_cap(true, 1, 0.10, 0.5) # 1 + 0.10*(1.0/2.0) = 1.05
	assert_true(exp_mult < 1.10, "linh_dien direct Δage multiplier < 1.10")
	# Compare against neutral (no GP)
	db.remove(GreatProjects.TABLE, "l5")
	db.get_record("items", hid)["age"] = 10.0
	hf.grow(c, sh, 4)
	var delta_no_gp: float = float(db.get_record("items", hid).age) - 10.0
	assert_float(delta_with_gp / delta_no_gp).is_equal_approx(exp_mult, 1e-6)


# --- Projects 4 & 6: thien_the & hai_de (Provinces infra, Travel, Water-Link tau) -------------

func test_thien_the_and_hai_de_infra_travel_and_water_link_tau() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# Put thien_the (Stage 4, R=0) at l6 and hai_de (Stage 4, R=2) at l4
	_put_gp(db, "l6", "v3", "thien_the", 4, 0)
	_put_gp(db, "l4", "v2", "hai_de", 4, 2)

	# Additive infra[gp] in v3 and v2
	assert_float(GreatProjects.province_infra_bonus(gd, db, "v3")).is_equal_approx(300.0 * 4.0, 1e-6)
	assert_float(GreatProjects.province_infra_bonus(gd, db, "v2")).is_equal_approx(400.0 * (4.0 + log(3.0)), 1e-6)

	# Travel.apply_great_project_steps: thien_the mountain c_t & hazard, hai_de sea speed & storm hazard
	var synth_steps: Array = [
		{"tile": Vector2i(1, 1), "mode": "wilderness", "dt": 0.40, "danger": 2, "hazard": 0.35, "biome": "high_mountain", "province_id": "v3"},
		{"tile": Vector2i(2, 1), "mode": "wilderness", "dt": 0.40, "danger": 2, "hazard": 0.35, "biome": "grassland", "province_id": "v3"},
		{"tile": Vector2i(3, 1), "mode": "sea", "dt": 0.50, "danger": 3, "hazard": 0.70, "biome": "sea", "province_id": "v2"},
	]
	var mod_steps: Array = Travel.apply_great_project_steps(gd, db, synth_steps, "ground", db.get_record("places", "l6"), db.get_record("places", "l4"))
	var exp_mtn_mult: float = GreatProjects.h_red(4.0, 0.15)
	var exp_tt_hz: float = GreatProjects.h_red(1.0, 0.30)
	var exp_hd_time: float = GreatProjects.h_red(4.0 + log(3.0), 0.12)
	var exp_hd_hz: float = GreatProjects.h_red(3.0, 0.35)
	assert_float(float(mod_steps[0].dt)).is_equal_approx(0.40 * exp_mtn_mult, 1e-6)
	assert_float(float(mod_steps[0].hazard)).is_equal_approx(0.35 * exp_tt_hz, 1e-6)
	assert_float(float(mod_steps[1].dt)).is_equal_approx(0.40, 1e-6) # grassland NOT cut by thien_the
	assert_float(float(mod_steps[1].hazard)).is_equal_approx(0.35 * exp_tt_hz, 1e-6) # province hazard still cut
	assert_float(float(mod_steps[2].dt)).is_equal_approx(0.50 * exp_hd_time, 1e-6)
	assert_float(float(mod_steps[2].hazard)).is_equal_approx(0.70 * exp_hd_hz, 1e-6)

	# Arrival leftover-season efficiency η_eff < 1.20
	var eta_dest: float = Travel.arrival_cultivation_efficiency(gd, db, "l6")
	var exp_eta: float = 1.0 + GreatProjects.a_cap(true, 0, 0.20, 0.5) # 1 + 0.20/3 = 1.06667
	assert_float(eta_dest).is_equal_approx(exp_eta, 1e-6)
	assert_true(eta_dest > 1.0 and eta_dest < 1.20)

	# Water-link tau multiplier across mk_s1 <-> mk_s2 with two hai_de endpoints takes MIN multiplier (AC-GP-28)
	_put_gp(db, "l2", "v1", "hai_de", 4, 0) # mk_s1 endpoint: 1/(1+0.25*1) = 0.80; mk_s2 endpoint R=2: 1/(1+0.25*3) = 4/7
	var link_tau_m: float = GreatProjects.water_link_tau_mult(gd, db, "mk_s1", "mk_s2")
	assert_float(link_tau_m).is_equal_approx(1.0 / 1.75, 1e-9)


# --- Project 5: thuong_hoi_quan Zero-Arbitrage Grid & Dp_eff (AC-GP-10) -----------------------

func test_thuong_hoi_quan_zero_arbitrage_full_grid_and_dp_eff() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var cfg_econ: Dictionary = gd.file(WorldEconomy.FILE)
	var pill_item: Dictionary = items.pill(str(gd.recipes()[0].id), 1, 1)
	pill_item["id"] = "it_arb_pill"
	var c := _make_player("p_arb", "s1", "l3", 2)
	c.thien_phu["mi_luc"] = 100 # max charm
	db.put(SectMembers.TABLE, {"id": "s1:p_arb", "standing": 100.0, "contribution": 0}) # max standing
	var sh := StatSheet.new()
	sh.add_mod("test_buy_disc", "buy_price_pct", -200.0) # drives combined factor below universal 0.84 floor
	sh.add_mod("test_sell_boost", "sell_price_pct", 200.0) # hits f_sell_ceil = 1.32

	var place_kinds: Array = ["great_seat", "city", "market", "town", "village"]
	var max_ratio: float = 0.0
	for r_tier in [0, 1, 3, 5, 20, 1000]:
		_put_gp(db, "l3", "v1", "thuong_hoi_quan", 4, r_tier)
		var vip: Dictionary = GreatProjects.market_vip_terms(gd, db, c, "l3")
		assert_true(bool(vip.active), "member gets VIP broker at R=%d" % r_tier)
		assert_true(float(vip.bm_eff) > 1.30 and float(vip.bm_eff) <= 1.50, "bm_eff strictly in (1.30, 1.50]")
		# Verify universal 0.84 floor holds across every (mg_buy, mg_sell) pair + #30 haggle_prices
		for pk_buy in place_kinds:
			db.get_record("places", "l3")["kind"] = pk_buy
			var bp: int = mkt.buy_price(c, sh, pill_item, "l3")
			var bfloor: int = EconomyRules.buy_price_floor_universal(cfg_econ, float(items.value_of(pill_item)), 1.0, pk_buy, 1.0)
			assert_true(bp >= bfloor, "R=%d %s buy %d >= universal floor %d" % [r_tier, pk_buy, bp, bfloor])
			var npc_tr: Dictionary = mkt.npc_trade_prices(c, sh, pill_item, "l3", true)
			assert_true(int(npc_tr.buy) >= bfloor, "R=%d %s haggled buy %d >= universal floor %d" % [r_tier, pk_buy, int(npc_tr.buy), bfloor])
			for pk_sell in place_kinds:
				var sp_ceil: int = EconomyRules.sell_price_ceil_universal(cfg_econ, float(items.value_of(pill_item)), 1.0, pk_sell, 1.0, 0.0, 1.0)
				var ratio: float = float(sp_ceil) / float(maxi(1, int(npc_tr.buy)))
				if ratio > max_ratio:
					max_ratio = ratio
				assert_true(ratio < 1.0, "Zero arbitrage at R=%d buy=%s(%d) sell=%s(%d) ratio=%.4f" % [r_tier, pk_buy, int(npc_tr.buy), pk_sell, sp_ceil, ratio])
	# For same-settlement margins (mg_buy == mg_sell), theoretical ceiling is 0.792 / 0.84 = 0.942857
	db.get_record("places", "l3")["kind"] = "market"
	var same_tr: Dictionary = mkt.npc_trade_prices(c, sh, pill_item, "l3", true)
	assert_true(float(same_tr.sell) / float(same_tr.buy) <= 0.943, "same-place max sell/buy <= 0.9429 (got %.4f)" % (float(same_tr.sell) / float(same_tr.buy)))

	# Verify Breakdown shows Guild Broker Exchange AND universal 0.84 floor clamp
	var bd: Breakdown = mkt.buy_price_breakdown(c, sh, pill_item, "l3")
	assert_true(str(bd.lines()).contains("Guild Broker Exchange"), "VIP Broker appears in buy_price_breakdown")
	assert_true(str(bd.lines()).contains("0.84"), "universal 0.84 floor appears in buy_price_breakdown")

	# Verify Dp_eff slippage relief: selling with VIP Broker active yields higher sell price under heavy q_sold
	_put_gp(db, "l3", "v1", "thuong_hoi_quan", 4, 3) # dp_mult = 1 + 0.35*4 = 2.40
	var mk1: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_s1")
	mk1["player"]["sold_at"]["l3"] = {"pill1": 500.0}
	var sh_zero := StatSheet.new()
	var sp_vip: int = mkt.sell_price(c, sh_zero, pill_item, "l3")
	var out_c := _make_player("p_out_mkt", "", "l3", 1)
	var sp_no_vip: int = mkt.sell_price(out_c, sh_zero, pill_item, "l3")
	assert_true(sp_vip > sp_no_vip, "VIP Broker Dp_eff=2.4x reduces slippage (%d > %d)" % [sp_vip, sp_no_vip])


# --- Project 9: dan_lo (CraftEconomy, Alchemy, Refinery AC-GP-09 & AC-GP-10) -----------------

func test_dan_lo_craft_ps_seat_divider_unbound_bounds_and_telescoping_parity() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var items := ItemFactory.new(gd)
	var alch := Alchemy.new(gd, db, items)
	var ref := Refinery.new(gd, db, items)
	var c := _make_player("p_craft", "s1", "l1", 4)
	c.linh_can.elements = {"hoa": 100.0, "kim": 100.0}
	c.skills["dan_dao"] = {"level": 5, "xp": 0.0}
	c.skills["khi_dao"] = {"level": 12, "xp": 0.0}
	var sh := StatSheet.new()

	# Regional CraftEconomy.ps_at: dan_lo Stage 3, R = 0 -> +4.5 hall equiv for pill/artifact, 0 for talisman
	_put_gp(db, "l1", "v1", "dan_lo", 3, 0)
	var mk1: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_s1")
	var ps_pill: float = CraftEconomy.ps_at(gd, db, mk1, "pill", 0.60)
	var exp_ps: float = 1.0 - (1.0 - 0.60) / (1.0 + 0.1 * 4.5)
	assert_float(ps_pill).is_equal_approx(exp_ps, 1e-6)
	assert_float(CraftEconomy.ps_at(gd, db, mk1, "talisman", 0.60)).is_equal_approx(0.60, 1e-9)

	# Alchemy: seat divider [5, 95], fuel_mult_gp on non-breakthrough only, ρ uplift, outsider per-use fee
	var norm_recipe: Dictionary = {}
	var bt_recipe: Dictionary = {}
	for r in gd.recipes():
		if Alchemy.is_breakthrough(r) and bt_recipe.is_empty():
			bt_recipe = r
		elif not Alchemy.is_breakthrough(r) and alch.fuel(r, null) >= 10 and norm_recipe.is_empty():
			norm_recipe = r
	var base_fuel_alch: int = alch.fuel(norm_recipe, null)
	var gp_fuel_alch: int = alch.fuel(norm_recipe, c)
	assert_true(gp_fuel_alch < base_fuel_alch and gp_fuel_alch >= 1, "dan_lo cuts non-breakthrough alchemy fuel (%d < %d)" % [gp_fuel_alch, base_fuel_alch])
	assert_eq(alch.fuel(bt_recipe, c), 0, "breakthrough pill fuel stays 0")

	var sc_alch: float = alch.success_chance(c, sh, norm_recipe).total
	assert_true(sc_alch >= 5.0 and sc_alch <= 95.0, "alchemy success stays strictly in [5, 95]")

	# Refinery AC-GP-10 at R = 20: Unbound fuel_cut < 0.40, Bound/Mode-A > 0.42x, EXACT telescoping parity!
	for r_tier in [0, 5, 20]:
		_put_gp(db, "l1", "v1", "dan_lo", 3, r_tier)
		var cb_unb: Dictionary = GreatProjects.seat_craft_bonus(gd, db, c, "l1", true)
		var cb_bnd: Dictionary = GreatProjects.seat_craft_bonus(gd, db, c, "l1", false)
		assert_float(float(cb_unb.fuel_mult_gp)).is_equal_approx(1.0, 1e-12)
		assert_true(float(cb_unb.unbound_fuel_cut_bonus) > 0.0 and float(cb_unb.unbound_fuel_cut_bonus) < 0.12)
		var fc_unb: float = ref.fuel_cut(100.0, 10, float(cb_unb.unbound_fuel_cut_bonus))
		assert_true(fc_unb < 0.40, "Unbound fuel_cut strictly < 0.40 at R=%d (got %.6f)" % [r_tier, fc_unb])

		var fm_gp: float = float(cb_bnd.fuel_mult_gp)
		assert_true(fm_gp > 0.70 and fm_gp <= 1.0, "bound fuel_mult_gp > 0.70 at R=%d" % r_tier)
		var fc_max: float = ref.fuel_cut(100.0, 10)
		assert_true(fm_gp * (1.0 - fc_max) > 0.42, "bound combined fuel mult > 0.42x (< 58%% off) at R=%d" % r_tier)

		# Exact telescoping parity: T2 Named + T2->T3 + T3->T4 == Direct T4 Named
		for base_id in ["phi_kiem", "an"]:
			var f_t2: int = ref.fuel_cost(base_id, 2, c, sh, {"op": Refinery.OP_NAMED, "grade": 3, "furnace_level_eff": 0})
			var f_23: int = ref.fuel_cost(base_id, 3, c, sh, {"op": Refinery.OP_TIER_RAISE, "from_tier": 2, "grade": 3, "furnace_level_eff": 0})
			var f_34: int = ref.fuel_cost(base_id, 4, c, sh, {"op": Refinery.OP_TIER_RAISE, "from_tier": 3, "grade": 3, "furnace_level_eff": 0})
			var f_t4: int = ref.fuel_cost(base_id, 4, c, sh, {"op": Refinery.OP_NAMED, "grade": 3, "furnace_level_eff": 0})
			assert_eq(f_t2 + f_23 + f_34, f_t4, "[%s R=%d] exact telescoping parity (%d + %d + %d == %d)" % [base_id, r_tier, f_t2, f_23, f_34, f_t4])

	# Verify grade_heat uplift respects grade_cap <= min(4, tier + 2)
	var gh_base: float = ref.grade_heat(1, 1.0, 2.0, 0.0, 0, 0.0)
	var gh_gp: float = ref.grade_heat(1, 1.0, 2.0, 0.0, 0, float(GreatProjects.seat_craft_bonus(gd, db, c, "l1", false).grade_heat_bonus))
	assert_true(gh_gp > gh_base and gh_gp < gh_base + 0.08, "grade_heat uplift in (0, 0.08)")
	assert_true(ref.grade_cap(1, 99, 5.0, 99.0) <= 3, "grade_cap strictly <= min(4, tier + 2)")

	# Verify outsider per-use fee transfer on dan_lo routes conserved via MoneyLedger -> sect:s1
	var out_c := _make_player("p_out_dl", "", "l1", 1)
	var s1_before: float = float(db.get_record("sects", "s1").treasury)
	var lt_before: int = out_c.linh_thach
	var fres: Dictionary = GreatProjects.charge_per_use_perk_fee(gd, db, out_c, "l1", "dan_lo", true)
	assert_true(bool(fres.ok) and int(fres.paid) > 0, "outsider charged per-use dan_lo fee")
	assert_eq(lt_before - out_c.linh_thach, int(fres.paid))
	assert_float(float(db.get_record("sects", "s1").treasury) - s1_before).is_equal_approx(float(fres.paid), 1e-6)


# --- Project 8: tang_kinh_cac (BuildGenerator, SectEconomy, CongPhap, Market) ----------------

func test_tang_kinh_cac_intake_institutions_study_hall_and_archive_shelves() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var s1: Dictionary = db.get_record("sects", "s1")

	var base_inst: float = SectEconomy.institutions_for_stock_and_board(gd, db, s1)
	var base_free: int = GreatProjects.free_level_from_institutions(GreatProjects.institutions_level(gd, db, s1))

	# Complete tang_kinh_cac Stage 3, R = 0 at l1
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 0)
	var sb: Dictionary = GreatProjects.sect_scripture_bonus(gd, db, "s1")
	assert_float(float(sb.intake_tier_bonus)).is_equal_approx(0.45, 1e-6)
	assert_float(float(sb.institutions_equiv)).is_equal_approx(3.0, 1e-6)
	assert_float(SectEconomy.institutions_for_stock_and_board(gd, db, s1)).is_equal_approx(base_inst + 3.0, 1e-6)
	# Must NOT alter construction free_level (no self-discount loop)
	assert_eq(GreatProjects.free_level_from_institutions(GreatProjects.institutions_level(gd, db, s1)), base_free)

	# Archive extra shelf slots: +1 at Stage 3 (R=0), +2 at R=4, hard-capped +2 at R=20
	assert_eq(GreatProjects.archive_extra_slots(gd, db, "l1"), 1)
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 4)
	assert_eq(GreatProjects.archive_extra_slots(gd, db, "l1"), 2)
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 20)
	assert_eq(GreatProjects.archive_extra_slots(gd, db, "l1"), 2)

	# Verify Market.ensure_stock adds exact +2 manual slots at R = 4 vs baseline
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 4)
	db.get_record("places", "l1").erase("stock_year")
	mkt.ensure_stock(rng, "l1", 1205, 0, null, 777)
	var cp_with_gp: int = mkt.stock("l1").filter(func(it): return str(it.get("kind", "")) == "cong_phap").size()
	db.remove(GreatProjects.TABLE, "l1")
	db.get_record("places", "l1").erase("stock_year")
	mkt.ensure_stock(rng, "l1", 1206, 0, null, 777)
	var cp_no_gp: int = mkt.stock("l1").filter(func(it): return str(it.get("kind", "")) == "cong_phap").size()
	assert_eq(cp_with_gp - cp_no_gp, 2, "tang_kinh_cac R=4 adds +2 manual shelf slots")

	# CongPhap Study Hall mastery multiplier (< 1.25x, F5-gated)
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 1) # A_cap(R=1, M=0.25, c=0.5) = 0.25 * 1.0/2.0 = 0.125 -> 1.125x
	var c := _make_player("p_study", "s1", "l1", 1)
	var man: Dictionary = items.cong_phap(rng, 0, ["moc"])
	CongPhap.learn(c, man)
	c.main_tech = str(man.tech_id)
	var m_before: float = float(c.techniques[c.main_tech].mastery)
	CongPhap.season_tick(c, gd, 50.0, true, db)
	var gain_gp: float = float(c.techniques[c.main_tech].mastery) - m_before
	var gain_base: float = CongPhap.mastery_gain(gd, 50.0, true, 1.0)
	if int(c.techniques[c.main_tech].layer) == 1:
		assert_float(gain_gp / gain_base).is_equal_approx(1.125, 1e-6)
	assert_true(float(GreatProjects.study_mastery_mult(gd, db, c, "l1").mult) < 1.25)


# --- Project 10: tinh_that (MapChange, CaveAbode, CultivationRules AC-GP-12) -----------------

func test_tinh_that_scar_max_grade_and_breakthrough_pavilion() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# Complete unheld wild Sanctuary at Place 181 (Stage 2, R = 0)
	_put_gp(db, "l181", "v600", "tinh_that", 2, 0)

	# 1. Battle-scar density loss cut by 1 / (1 + 0.40 * 2) = 1 / 1.80
	var d_before: float = float(db.get_record("places", "l181").density)
	MapChange.scar(db, "l181", -0.36, {}, 1205, 0, "battle", gd)
	var d_after: float = float(db.get_record("places", "l181").density)
	assert_float(d_before - d_after).is_equal_approx(0.36 / 1.80, 1e-6)

	# 2. max_grade lift (+1 at Stage 1, +2 at Stage 2, capped 5, honoring grade_realm_min)
	db.get_record("places", "l5")["kind"] = "village"
	var base_mg: int = int(MapWorks.cfg(gd).max_grade.get("village", 1))
	_put_gp(db, "l5", "v2", "tinh_that", 1, 0)
	assert_eq(CaveAbode.effective_max_grade(gd, db, "l5"), mini(5, base_mg + 1))
	_put_gp(db, "l5", "v2", "tinh_that", 2, 0)
	assert_eq(CaveAbode.effective_max_grade(gd, db, "l5"), mini(5, base_mg + 2))
	# Realm 0 still respects grade_realm_min even when max_grade is lifted
	var allowed_r0: int = CaveAbode.max_allowed_grade_for_realm(gd, db, "l5", 0)
	var req_next: int = int(MapWorks.cfg(gd).grade_realm_min.get(str(allowed_r0 + 1), 0))
	if allowed_r0 < CaveAbode.effective_max_grade(gd, db, "l5"):
		assert_true(req_next > 0, "grade_realm_min still gates higher grades")

	# 3. AC-GP-12: Breakthrough Pavilion at unheld Place 181 (free!) at R = 0:
	#    +1.00 pp into q_extras, clamping 9.5 + 1.0 -> 10.0 pp with clamp line in Breakdown, backlash x0.80!
	var bt_realm: int = 0
	for ri in range(gd.realms().size() - 1):
		var nxt: Dictionary = gd.realm(ri + 1)
		if nxt.get("entry_requirement") != null:
			bt_realm = ri
			break
	var c := _make_player("p_bt", "", "l181", bt_realm) # outsider, unheld Place 181 -> fee == 0!
	c.thien_phu["ngo_tinh"] = 0
	c.thien_phu["dao_tam"] = 0
	c.tam_ma = 50.0
	var bt_info: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, c, "l181")
	assert_true(bool(bt_info.active))
	assert_eq(int(bt_info.fee), 0, "wild unheld Place 181 is free (0 LT)")
	assert_float(float(bt_info.q_extras_pp)).is_equal_approx(1.0, 1e-6)
	assert_float(float(bt_info.backlash_mult)).is_equal_approx(0.80, 1e-6)

	var sh := StatSheet.new()
	sh.add_mod("event_bt", "breakthrough_chance", 9.5, StatSheet.KIND_QUEST_BOON) # 9.5 pp existing q_extras
	var bd_no_gp: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, 0, false, null, "l181")
	var bd_gp: Breakdown = CultivationRules.breakthrough_chance(c, gd, sh, 0, false, db, "l181")
	# Without GP: raw q_extras = 9.575 pp -> C^1 soft-knee curve above 6.0 pp;
	# With GP (+1.0 pp): raw q_extras = 10.575 pp -> soft-knee gain strictly < +1.0 pp + overflow backlash mitigation!
	var br_rules: Dictionary = gd.breakthrough_rules()
	var ceil_pp: float = float(br_rules.q_extras_ceiling_pp)
	var base_q_pp: float = 9.5 + (sh.effective("ngo_tinh", c) * float(br_rules.ngo_tinh_bonus_per_point) + sh.effective("dao_tam", c) * float(br_rules.dao_tam_bonus_per_point)) * 100.0
	var exp_net: float = (CultivationRules.soft_knee_extras_pp(base_q_pp + 1.0, ceil_pp) - CultivationRules.soft_knee_extras_pp(base_q_pp, ceil_pp)) / 100.0
	assert_float(bd_gp.total - bd_no_gp.total).is_equal_approx(exp_net, 1e-6)
	assert_true(str(bd_gp.lines()).contains("q extras soft-knee"), "soft-knee curve printed in breakdown")

	# Backlash chance & failure_tam_ma_gain multiplied by x0.80 (and overflow backlash mitigation on failed pill attempt)
	var bl_base: float = CultivationRules.backlash_chance(c, gd, sh, null, "l181").total
	var bl_gp: float = CultivationRules.backlash_chance(c, gd, sh, db, "l181").total
	assert_float(bl_gp / bl_base).is_equal_approx(0.80, 1e-6)

	var rng_fail := RandomNumberGenerator.new()
	rng_fail.seed = 42
	c.tam_ma = 0.0
	var res_fail: Dictionary = CultivationRules.resolve_attempt(c, gd, sh, rng_fail, 0.0, true, false, db, "l181")
	var ov_mult: float = 1.0 - CultivationRules.overflow_backlash_mitigation(maxf(0.0, (base_q_pp + 1.0) - ceil_pp))
	var exp_tm: float = float(gd.breakthrough_rules().failure_tam_ma_gain) * 0.80 * ov_mult
	assert_float(float(res_fail.tam_ma_gained)).is_equal_approx(exp_tm, 1e-6)

	# Sect-held tinh_that charges outsider per-use fee -> sect treasury
	c.location_id = "l5"
	var bt_held: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, c, "l5")
	assert_true(bool(bt_held.active) and int(bt_held.fee) > 0, "sect-held tinh_that charges outsider fee")


# --- AC-3: Multi-Project Aggregation & F8 Defense Seat vs Non-Seat (AC-GP-28) -----------------

func test_multi_project_aggregation_and_f8_defense_seat_vs_non_seat() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# Two completed ho_thanh_dai_tran (R=0 and R=2) in seat region r1 AND in non-seat border region r3
	_put_gp(db, "l1", "v1", "ho_thanh_dai_tran", 4, 0)
	_put_gp(db, "l2", "v1", "ho_thanh_dai_tran", 4, 2)
	_put_gp(db, "l6", "v3", "ho_thanh_dai_tran", 4, 0)
	_put_gp(db, "l7", "v3", "ho_thanh_dai_tran", 4, 2)

	var s1: Dictionary = db.get_record("sects", "s1")
	var w_seat := {"id": "w1", "a": "s2", "d": "s1", "goal": {"kind": "region", "id": "r1", "threshold": 50}}
	var w_border := {"id": "w2", "a": "s2", "d": "s1", "goal": {"kind": "region", "id": "r3", "threshold": 50}}
	# A_cap(R=2, M=0.08, c=0.5) = 0.08 * (1.5 / 2.5) = 0.048 -> MAX yields 1.248 (seat) / 1.048 (non-seat)
	assert_float(SectPolitics.war_defense_mult(gd, db, w_seat, s1)).is_equal_approx(1.248, 1e-9)
	assert_float(SectPolitics.war_defense_mult(gd, db, w_border, s1)).is_equal_approx(1.048, 1e-9)

	# Province shock mitigation & setback mitigation take MIN multiplier (never multiplied!)
	var exp_shock_min: float = GreatProjects.h_red(4.0 + log(3.0), 0.25)
	assert_float(GreatProjects.province_shock_mult(gd, db, "v1", "raid")).is_equal_approx(exp_shock_min, 1e-9)
	assert_float(GreatProjects.ward_factor_in_province(gd, db, "v1")).is_equal_approx(1.0 / (1.0 + 0.50 * 3.0), 1e-9)

	# Province additive Military safe_v equiv SUMS across distinct places in v1
	var exp_mil_sum: float = 0.5 * 4.0 + 0.5 * (4.0 + log(3.0))
	assert_float(GreatProjects.province_military_safe_equiv(gd, db, "v1")).is_equal_approx(exp_mil_sum, 1e-9)

	# Two completed tang_kinh_cac in one sect -> MAX (never summed!)
	_put_gp(db, "l1", "v1", "tang_kinh_cac", 3, 0)
	_put_gp(db, "l6", "v3", "tang_kinh_cac", 3, 3)
	var sb_max: Dictionary = GreatProjects.sect_scripture_bonus(gd, db, "s1")
	assert_float(float(sb_max.intake_tier_bonus)).is_equal_approx(0.15 * (3.0 + log(4.0)), 1e-9)
	assert_float(float(sb_max.institutions_equiv)).is_equal_approx(1.0 * (3.0 + log(4.0)), 1e-9)

	# Two completed dan_lo in one region -> CraftEconomy.ps_at takes MAX (never summed!)
	_put_gp(db, "l1", "v1", "dan_lo", 3, 0)
	_put_gp(db, "l2", "v1", "dan_lo", 3, 4)
	assert_float(GreatProjects.region_craft_ps_equiv(gd, db, "r1")).is_equal_approx(1.5 * (3.0 + log(5.0)), 1e-9)

	# Additive infra[gp] SUMS across distinct places in v1 (l1 thien_the + l2 thuong_hoi_quan + l3 hai_de)
	_put_gp(db, "l1", "v1", "thien_the", 4, 0)
	_put_gp(db, "l2", "v1", "thuong_hoi_quan", 4, 0)
	_put_gp(db, "l3", "v1", "hai_de", 4, 0)
	assert_float(GreatProjects.province_infra_bonus(gd, db, "v1")).is_equal_approx(300.0 * 4.0 + 350.0 * 4.0 + 400.0 * 4.0, 1e-6)


# --- Breakdown Parity & Conquest Holder-Changed Handler ---------------------------------------

func test_all_ten_kinds_breakdown_parity_across_stage1_max_refined_and_damaged() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var place_l1: Dictionary = db.get_record("places", "l1")
	place_l1["element"] = "moc"
	var prov_v1: Dictionary = db.get_record(Provinces.TABLE, "v1")
	prov_v1["buildings"] = [ProvinceBuildings.make(prov_v1, "warding_wall", 2)]
	var member := _make_player("p_mem_bd", "s1", "l1", 2)
	var outsider := _make_player("p_out_bd", "", "l1", 2)
	db.put(SectMembers.TABLE, {"id": "s1:p_out_bd", "standing": 20.0, "contribution": 0})

	var kinds: Array[String] = GreatProjects.kind_order(gd)
	assert_eq(kinds.size(), 10, "all 10 Great Project kinds covered")

	for kind in kinds:
		var n_k: int = GreatProjects.stage_count(gd, kind)
		var states: Array = [
			{"label": "stage1", "stage": 1, "refinement": 0, "standing": GreatProjects.STANDING_INTACT},
			{"label": "max_stage", "stage": n_k, "refinement": 0, "standing": GreatProjects.STANDING_INTACT},
			{"label": "refined", "stage": n_k, "refinement": 3, "standing": GreatProjects.STANDING_INTACT},
			{"label": "damaged", "stage": n_k, "refinement": 3, "standing": GreatProjects.STANDING_DAMAGED},
		]
		for cfg_s in states:
			var tag: String = "%s[%s]" % [kind, str(cfg_s.label)]
			var st: int = int(cfg_s.stage)
			var rf: int = int(cfg_s.refinement)
			var ss: String = str(cfg_s.standing)
			db.remove(GreatProjects.TABLE, "l1")
			var rec: Dictionary = _put_gp(db, "l1", "v1", kind, st, rf, ss)

			# 1. lever_breakdowns_for parity against live perk getters
			var levers: Array[Dictionary] = GreatProjects.lever_breakdowns_for(gd, db, place_l1, rec)
			assert_false(levers.is_empty(), "%s returns non-empty lever breakdowns" % tag)
			var by_id := {}
			for lv in levers:
				by_id[str(lv.id)] = float(lv.value)
				assert_float(float(Dictionary(lv.breakdown).get("total", -999.0))).is_equal_approx(float(lv.value), 1e-6)
			match kind:
				"tu_linh_dai_tran":
					assert_float(float(by_id["density_d2u"])).is_equal_approx(float(GreatProjects.place_density_bonus(gd, db, "l1").d2u), 1e-6)
				"linh_mach_cu":
					assert_float(float(by_id["density_d2p"])).is_equal_approx(float(GreatProjects.place_density_bonus(gd, db, "l1").d2p), 1e-6)
					assert_float(float(by_id["vein_element_push"])).is_equal_approx(float(GreatProjects.place_element_push(gd, db, "l1").push), 1e-6)
				"linh_dien":
					var ph: Dictionary = GreatProjects.province_herb_out_and_cap(gd, db, "v1")
					assert_float(float(by_id["herb_out"])).is_equal_approx(float(ph.herb_out), 1e-6)
					assert_float(float(by_id["cap_b"])).is_equal_approx(float(ph.cap_b), 1e-6)
				"thien_the":
					assert_float(float(by_id["infra"])).is_equal_approx(GreatProjects.province_infra_bonus(gd, db, "v1"), 1e-6)
					assert_float(float(by_id["terrain_cost"])).is_equal_approx(GreatProjects.travel_terrain_mult(gd, db, "v1", "high_mountain"), 1e-6)
				"thuong_hoi_quan":
					assert_float(float(by_id["infra"])).is_equal_approx(GreatProjects.province_infra_bonus(gd, db, "v1"), 1e-6)
					assert_float(float(by_id["trade_equiv"])).is_equal_approx(GreatProjects.region_trade_equiv(gd, db, "r1"), 1e-6)
				"hai_de":
					assert_float(float(by_id["infra"])).is_equal_approx(GreatProjects.province_infra_bonus(gd, db, "v1"), 1e-6)
					assert_float(float(by_id["port_speed"])).is_equal_approx(float(GreatProjects.port_route_mult(gd, db, "v1").time_mult), 1e-6)
				"ho_thanh_dai_tran":
					assert_float(float(by_id["shock_reduction"])).is_equal_approx(GreatProjects.province_shock_mult(gd, db, "v1", "raid"), 1e-6)
					assert_float(float(by_id["military_equiv"])).is_equal_approx(GreatProjects.province_military_safe_equiv(gd, db, "v1"), 1e-6)
				"tang_kinh_cac":
					var sb: Dictionary = GreatProjects.sect_scripture_bonus(gd, db, "s1")
					assert_float(float(by_id["intake_tier_roll"])).is_equal_approx(float(sb.intake_tier_bonus), 1e-6)
					assert_float(float(by_id["institutions_equiv"])).is_equal_approx(float(sb.institutions_equiv), 1e-6)
				"dan_lo":
					assert_float(float(by_id["craft_ps_hall_equiv"])).is_equal_approx(GreatProjects.region_craft_ps_equiv(gd, db, "r1"), 1e-6)
					var cb_dl: Dictionary = GreatProjects.seat_craft_bonus(gd, db, member, "l1")
					assert_true(bool(cb_dl.active), "%s seat_craft_bonus active for member" % tag)
					assert_float(float(by_id["seat_craft_divider"])).is_equal_approx(float(cb_dl.craft_divider_pts), 1e-6)
				"tinh_that":
					assert_float(float(by_id["scar_reduction"])).is_equal_approx(GreatProjects.scar_mult(gd, db, "l1"), 1e-6)
					assert_float(float(by_id["max_grade_lift"])).is_equal_approx(float(GreatProjects.max_grade_lift(gd, db, "l1").lift), 1e-6)

			# 2. repair_cost_breakdown parity against GreatProjects.repair_cost
			var rc_bd: Dictionary = GreatProjects.repair_cost_breakdown(gd, kind, st, 2)
			assert_float(float(rc_bd.total)).is_equal_approx(float(GreatProjects.repair_cost(gd, kind, st, 2)), 1e-6)

			# 3. fee_breakdown_for parity against GreatProjects.access_check (outsider + member)
			var chk_out: Dictionary = GreatProjects.access_check(gd, db, outsider, "l1")
			var fb_out: Dictionary = GreatProjects.fee_breakdown_for(gd, outsider, kind, chk_out)
			assert_float(float(fb_out.total)).is_equal_approx(float(chk_out.fee), 1e-6)
			var chk_mem: Dictionary = GreatProjects.access_check(gd, db, member, "l1")
			var fb_mem: Dictionary = GreatProjects.fee_breakdown_for(gd, member, kind, chk_mem)
			assert_float(float(fb_mem.total)).is_equal_approx(float(chk_mem.fee), 1e-6)

			# 4. setback_breakdown_for parity against GreatProjects.setback_prob across causes
			var wall_lv: int = GreatProjects.wall_level_in_province(gd, prov_v1)
			var ward_f: float = GreatProjects.ward_factor_in_province(gd, db, "v1")
			for cause in ["beast_tide", "war_raid", "conquest"]:
				var exp_p: float = GreatProjects.setback_prob(gd, cause, wall_lv, ward_f)
				var sb_bd: Dictionary = GreatProjects.setback_breakdown_for(gd, db, "v1", cause)
				assert_float(float(sb_bd.total)).is_equal_approx(exp_p, 1e-6)


func test_on_holder_changed_conquest_preserves_player_pledge_clears_npc_work_dedups_shocks_and_invalidates_bills() -> void:
	var w := _make_base_world()
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# Two funding Great Projects in the same province v1 (region r1): l1 player-pledged, l2 NPC-only.
	var rec_pledged: Dictionary = GreatProjects.make_record("l1", 5, "v1", "tu_linh_dai_tran", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"pool_lt": 6000,
		"target_cost": 20000,
		"player_pledged_stage": 2,
	})
	rec_pledged["pending_npc_alloc"] = 1500
	var rec_npc_only: Dictionary = GreatProjects.make_record("l2", 39, "v1", "thuong_hoi_quan", 1, {
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"pool_lt": 4500,
		"target_cost": 15000,
		"player_pledged_stage": 0,
	})
	rec_npc_only["pending_npc_alloc"] = 1200
	db.put(GreatProjects.TABLE, rec_pledged)
	db.put(GreatProjects.TABLE, rec_npc_only)

	GreatProjects._pending_shocks.erase(db.get_instance_id())
	ProvinceBuildings._bills_cache[db.get_instance_id()] = {"warm": true}
	ProvinceBuildings.proj_done_map(db)["v1"] = "warm_proj"
	var bver_before: int = ProvinceBuildings.bstats_version(db)

	var affected: Array = GreatProjects.on_holder_changed(gd, db, "r1", "s1", "s2", true, 1212, 1)
	assert_eq(affected.size(), 2, "both funding projects in r1 reported as affected")
	assert_true(affected.has("l1") and affected.has("l2"))

	# Player-pledged work order is preserved (with pending_npc_alloc cleared).
	var p1: Dictionary = db.get_record(GreatProjects.TABLE, "l1")
	assert_eq(str(p1.get("work_phase", "")), GreatProjects.PHASE_FUNDING, "player-pledged work_phase preserved")
	assert_eq(str(p1.get("work_mode", "")), GreatProjects.MODE_STAGE, "player-pledged work_mode preserved")
	assert_eq(int(p1.get("pool_lt", 0)), 6000, "player-pledged pool_lt preserved")
	assert_eq(int(p1.get("target_cost", 0)), 20000, "player-pledged target_cost preserved")
	assert_eq(int(p1.get("player_pledged_stage", 0)), 2, "player_pledged_stage preserved")
	assert_false(p1.has("pending_npc_alloc"), "pending_npc_alloc cleared on holder change")

	# NPC-only work order is cleared cleanly.
	var p2: Dictionary = db.get_record(GreatProjects.TABLE, "l2")
	assert_eq(str(p2.get("work_phase", "")), GreatProjects.PHASE_IDLE, "NPC-only work_phase reset to idle")
	assert_eq(str(p2.get("work_mode", "")), GreatProjects.MODE_NONE, "NPC-only work_mode cleared")
	assert_eq(int(p2.get("pool_lt", 0)), 0, "NPC-only pool_lt cleared")
	assert_eq(int(p2.get("target_cost", 0)), 0, "NPC-only target_cost cleared")
	assert_false(p2.has("pending_npc_alloc"), "NPC-only pending_npc_alloc cleared")

	# Deduplicated 1 conquest shock per province despite 2 affected projects in v1.
	var shocks: Array = Array(GreatProjects._pending_shocks.get(db.get_instance_id(), []))
	assert_eq(shocks.size(), 1, "exactly 1 conquest shock enqueued for province v1")
	assert_eq(str((shocks[0] as Dictionary).get("province_id", "")), "v1")
	assert_eq(str((shocks[0] as Dictionary).get("cause", "")), "conquest")

	# Province projections and bills invalidated.
	assert_false(ProvinceBuildings._bills_cache.has(db.get_instance_id()), "ProvinceBuildings bills cache invalidated")
	assert_false(ProvinceBuildings.proj_done_map(db).has("v1"), "ProvinceBuildings projection cache invalidated for v1")
	assert_true(ProvinceBuildings.bstats_version(db) > bver_before, "ProvinceBuildings bstats version bumped")
