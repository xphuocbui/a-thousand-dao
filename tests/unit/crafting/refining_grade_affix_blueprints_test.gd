extends DaoTestSuite
## M1 Artifact Refining Story 003 (m1-ar-003):
## AC-1: F3 grade_cap, refine_grade_chance, forge_scarred clamp (+ grade_cap == 0 guard),
##       Khí vận crit (including Tier 0 cap & grade 4 clamp), F8 XP overflow/L9 clamp, ADR-0002 determinism.
## AC-2: F4 >= 25% affix weight bias, elementless/Wind/exclude_roles, 50/50 tie-break,
##       variant convergence, and Chaos 20%/20%/60% edge case.
## AC-3: artifact_blueprint rarity (3/4/5) & 8-key stacking, 0-season learn_blueprint
##       (event_waiting vs <50% focus, duplicate, removed template, CodexStore),
##       blueprint_min_tier, is_unique/non-craft refusal, and Bind-on-Forge Named Forging (1 RNG draw).
## AC-4: Decoupled rarity >= 1 element catalyst validator on Named Forging & Tier Raising
##       without padding V_struct, rho, avg_rarity, or Formula I origin_market (0 RNG draws, < 1 ms).
## Spec: design/gdd/artifact-refining.md (Rules 2, 5, 6, 10, 11, Formulas F3, F4, F8, AC-AR-06..09, AC-AR-14).


func _make_char(opts: Dictionary = {}) -> Character:
	var c := Character.new()
	c.id = str(opts.get("id", "p1"))
	c.name = str(opts.get("name", "Refiner"))
	c.birth_mode = str(opts.get("birth_mode", "thien_dinh"))
	c.realm_index = int(opts.get("realm_index", 2))
	c.linh_thach = int(opts.get("linh_thach", 500000))
	c.thien_phu = {
		"ngo_tinh": int(opts.get("ngo_tinh", 50)),
		"khi_van": int(opts.get("khi_van", 50)),
	}
	c.linh_can = LinhCan.new()
	var elems: Dictionary = opts.get("elements", {})
	for e in elems:
		c.linh_can.elements[str(e)] = float(elems[e])
	var vars: Dictionary = opts.get("variants", {})
	for v in vars:
		c.linh_can.variants[str(v)] = float(vars[v])
	var skill_lv: int = int(opts.get("luyen_khi", 4))
	c.skills = {"luyen_khi": {"level": skill_lv, "xp": float(opts.get("luyen_khi_xp", 0.0))}}
	c.home_id = str(opts.get("home_id", ""))
	c.location_id = str(opts.get("location_id", c.home_id))
	c.season_time_used = float(opts.get("season_time_used", 0.0))
	if opts.has("npc_traits"):
		c.npc_traits = (opts["npc_traits"] as Dictionary).duplicate(true)
	if opts.has("known_blueprints"):
		c.known_blueprints = Array(opts["known_blueprints"]).duplicate()
	return c


func _add_mat(
	db: WorldDB,
	items: ItemFactory,
	owner_id: String,
	tpl: String,
	qty: int,
	id_override: String = "",
	origin_market: String = ""
) -> String:
	var rec: Dictionary = items.material(tpl, qty)
	rec["owner_id"] = owner_id
	if origin_market != "":
		rec["origin_market"] = origin_market
	if id_override != "":
		rec["id"] = id_override
		db.put("items", rec)
		return id_override
	return db.add("items", rec)


# --- AC-1: F3 grade_cap, refine_grade_chance, forge_scarred, crit, F8 XP, ADR-0002 determinism ---

func test_ac1_f3_grade_cap_heat_forge_scarred_crit_xp_overflow_and_determinism() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	# Tier 2 (min_rarity = 3), avg_rarity = 3.0, rgc = 0, no furnace:
	# L = 4 -> grade_cap == 3; rgc = +10 -> grade_cap == 4 and s += 0.25; rgc = -10 -> floored at 0 (cap 3, +0 heat)
	assert_eq(ref.grade_cap(2, 4, 3.0, 0.0), 3, "T2 L=4 avg_r=3.0 rgc=0 -> grade_cap == 3")
	assert_eq(ref.grade_cap(2, 4, 3.0, 10.0), 4, "T2 L=4 rgc=+10 -> grade_cap == 4")
	assert_eq(ref.grade_cap(2, 4, 3.0, -10.0), 3, "T2 L=4 rgc=-10 -> floors at 0, grade_cap == 3")
	var s_base: float = ref.grade_heat(2, 1.0, 3.0, 0.0, 0)
	assert_near(s_base, 1.0, 1e-9, "baseline s == 1.0")
	assert_near(ref.grade_heat(2, 1.0, 3.0, 10.0, 0) - s_base, 0.25, 1e-9, "rgc=+10 adds +0.25 heat")
	assert_near(ref.grade_heat(2, 1.0, 3.0, -10.0, 0) - s_base, 0.0, 1e-9, "rgc=-10 adds +0.0 heat")

	# Smoothed avg_rarity: 3.95 and 4.0 both yield grade_cap == 4 at T2, L=4
	assert_eq(ref.grade_cap(2, 4, 3.95, 0.0), 4, "T2 L=4 avg_r=3.95 -> grade_cap == 4 (no 3.95 cliff)")
	assert_eq(ref.grade_cap(2, 4, 4.0, 0.0), 4, "T2 L=4 avg_r=4.0 -> grade_cap == 4")

	# T2 L=6: grade_cap == 4; rho = 1.0 -> P_raw == [40, 30, 18, 9, 3]%
	assert_eq(ref.grade_cap(2, 6, 3.0, 0.0), 4, "T2 L=6 -> grade_cap == 4")
	var p_base: PackedFloat64Array = ref.grade_probs_pre_crit(4, 1.0, false)
	assert_eq(p_base.size(), 5, "5 grades 0..4")
	assert_near(p_base[0], 0.40, 1e-6, "P_raw(0) == 40%")
	assert_near(p_base[1], 0.30, 1e-6, "P_raw(1) == 30%")
	assert_near(p_base[2], 0.18, 1e-6, "P_raw(2) == 18%")
	assert_near(p_base[3], 0.09, 1e-6, "P_raw(3) == 9%")
	assert_near(p_base[4], 0.03, 1e-6, "P_raw(4) == 3%")

	# T2 L=6, rho = 2.0 -> s == 1.4505 +- 0.001, Cuc == 8.2% +- 0.2%
	var s_rho2: float = ref.grade_heat(2, 2.0, 3.0, 0.0, 0)
	assert_near(s_rho2, 1.4505, 0.001, "rho=2.0 -> s == 1.4505 +- 0.001")
	var p_rho2: PackedFloat64Array = ref.grade_probs_pre_crit(4, s_rho2, false)
	assert_near(p_rho2[4], 0.082, 0.002, "rho=2.0 -> Cuc == 8.2% +- 0.2%")

	# forge_scarred clamp-upward at s = 1.4505 -> [0.0%, 51.5%, 23.4%, 16.9%, 8.2%] (Cuc unchanged!)
	var p_scarred: PackedFloat64Array = ref.grade_probs_pre_crit(4, s_rho2, true)
	assert_near(p_scarred[0], 0.0, 1e-9, "forge_scarred P(0) == 0.0%")
	assert_near(p_scarred[1], 0.515, 0.002, "forge_scarred P(1) == 51.5%")
	assert_near(p_scarred[2], 0.234, 0.002, "forge_scarred P(2) == 23.4%")
	assert_near(p_scarred[3], 0.169, 0.002, "forge_scarred P(3) == 16.9%")
	assert_near(p_scarred[4], 0.082, 0.002, "forge_scarred P(4) == 8.2% (not inflated)")
	assert_near(p_scarred[4], p_rho2[4], 1e-9, "forge_scarred preserves exact P(Cuc)")

	# Safe forge_scarred clamp when synthetic override sets grade_cap == 0
	var p_cap0: PackedFloat64Array = ref.grade_probs_pre_crit(0, s_rho2, true)
	assert_eq(p_cap0.size(), 1, "cap 0 has 1 grade bucket")
	assert_near(p_cap0[0], 1.0, 1e-9, "cap 0 with forge_scarred safely keeps P(0) == 1.0")
	var rng_cap0 := RandomNumberGenerator.new()
	rng_cap0.seed = 42
	var roll_cap0: Dictionary = ref.roll_custom_grade(rng_cap0, 0, s_rho2, 0.0, true)
	assert_eq(int(roll_cap0.grade_pre_crit), 0, "roll_custom_grade clamps forge_scarred safely to 0 when cap == 0")
	assert_eq(int(roll_cap0.grade), 0, "final grade == 0 without crit")

	# Tier 0 max-stat refiner (L=9, avg_r=4.0, rgc=20): grade_cap == 2 (Trung), crits reach at most 3 (Thuong), never 4
	assert_eq(ref.grade_cap(0, 9, 4.0, 20.0), 2, "Tier 0 clamps grade_cap at 2 (Trung)")
	var c_kv := _make_char({"id": "pkv", "realm_index": 4, "luyen_khi": 9, "khi_van": 100})
	var sh_kv := StatSheet.build(c_kv, gd, db, null)
	sh_kv.add_mod("Fortune", "khi_van", 100.0)   # effective clamps at 150 -> 22.5%
	assert_near(sh_kv.effective("khi_van", c_kv), 150.0, 1e-6, "live effective khi_van cap == 150")
	assert_near(ref.crit_chance(c_kv, sh_kv), 0.225, 1e-9, "live p_crit cap == 22.5%")
	assert_near(ref.crit_chance(c_kv, sh_kv, {"khi_van": 500.0}), 0.50, 1e-9, "defensive crit_cap == 0.50")

	var saw_t0_crit_to_3: bool = false
	for seed_v in range(1, 120):
		var r_t0 := RandomNumberGenerator.new()
		r_t0.seed = seed_v
		var gr: Dictionary = ref.roll_custom_grade(r_t0, 2, 2.5, 0.50, false)
		assert_true(int(gr.grade_pre_crit) <= 2, "Tier 0 grade_pre_crit <= 2")
		assert_true(int(gr.grade) <= 3, "Tier 0 crit reaches at most 3 (never 4)")
		if bool(gr.crit) and int(gr.grade_pre_crit) == 2 and int(gr.grade) == 3:
			saw_t0_crit_to_3 = true
	assert_true(saw_t0_crit_to_3, "Tier 0 crit advances 2 -> 3 cleanly")

	# Edge case: crit on grade_pre_crit == 4 clamps cleanly at 4 (never 5)
	var saw_g4_crit_clamp: bool = false
	for seed_v in range(1, 200):
		var r_g4 := RandomNumberGenerator.new()
		r_g4.seed = seed_v
		var gr4: Dictionary = ref.roll_custom_grade(r_g4, 4, 3.0, 0.50, false)
		assert_true(int(gr4.grade) <= 4, "crit on grade 4 never exceeds 4")
		if bool(gr4.crit) and int(gr4.grade_pre_crit) == 4:
			assert_eq(int(gr4.grade), 4, "grade_pre_crit == 4 + crit clamps cleanly at 4")
			saw_g4_crit_clamp = true
	assert_true(saw_g4_crit_clamp, "verified crit on grade_pre_crit == 4 clamps at 4")

	# F8 XP overflow: L=0 + 350 XP -> L=2, xp=50; L=9 + 500 XP -> L=9, xp=0
	var c_xp := _make_char({"id": "pxp", "luyen_khi": 0, "luyen_khi_xp": 0.0})
	var lv_gain: int = c_xp.add_skill_xp("luyen_khi", 350.0, 100.0, 9)
	assert_eq(lv_gain, 2, "L=0 + 350 XP gains 2 levels")
	assert_eq(c_xp.skill_level("luyen_khi"), 2, "L=0 + 350 XP reaches L=2")
	assert_near(float(c_xp.skills["luyen_khi"].xp), 50.0, 1e-9, "50 XP remains after 100 + 200")
	c_xp.skills["luyen_khi"] = {"level": 9, "xp": 0.0}
	var lv_cap: int = c_xp.add_skill_xp("luyen_khi", 500.0, 100.0, 9)
	assert_eq(lv_cap, 0, "L=9 gains 0 levels")
	assert_eq(c_xp.skill_level("luyen_khi"), 9, "stays at L=9")
	assert_near(float(c_xp.skills["luyen_khi"].xp), 0.0, 1e-9, "surplus XP clamped to 0 at L=9")

	# ADR-0002 determinism & exact draw order across fixed seed list [101, 202, 303]
	for seed_v in [101, 202, 303]:
		var run_once := func() -> Dictionary:
			var db_i := WorldDB.new()
			var ref_i := Refinery.new(gd, db_i, items)
			var ci := _make_char({
				"id": "p_det",
				"realm_index": 2,
				"luyen_khi": 6,
				"ngo_tinh": 80,
				"khi_van": 80,
				"elements": {"kim": 80.0, "hoa": 40.0},
				"linh_thach": 500000,
			})
			_add_mat(db_i, items, "p_det", "han_thiet", 10, "m_det", "mkt_a")
			var shi := StatSheet.build(ci, gd, db_i, null)
			var rng_i := RandomNumberGenerator.new()
			rng_i.seed = seed_v
			var res: Dictionary = ref_i.custom_forge(ci, shi, rng_i, "phi_kiem", 2, {"materials": [{"id": "m_det", "take": 8}]})
			var art: Dictionary = db_i.get_record("items", str(res.item_id)) if bool(res.success) else {}
			return {"res": res, "art": art, "rng_state": rng_i.state}

		var r1: Dictionary = run_once.call()
		var r2: Dictionary = run_once.call()
		assert_true(bool(r1.res.ok) and bool(r2.res.ok), "seed %d forge ok" % seed_v)
		assert_eq(JSON.stringify(r1.art), JSON.stringify(r2.art), "seed %d produces byte-identical artifact" % seed_v)
		assert_eq(int(r1.rng_state), int(r2.rng_state), "seed %d consumes identical RNG draws" % seed_v)

		# Verify exact ADR-0002 draw count against a shadow RNG
		var shadow := RandomNumberGenerator.new()
		shadow.seed = seed_v
		shadow.randf()   # roll_success
		if bool(r1.res.success):
			shadow.randf()   # roll_grade
			shadow.randf()   # roll_crit
			for _k in Array(r1.art.get("affixes", [])).size():
				shadow.randf()   # roll_affix_id
				shadow.randf()   # roll_affix_val (randf_range uses 1 draw)
		assert_eq(int(r1.rng_state), shadow.state, "seed %d matches exact ADR-0002 draw count" % seed_v)


# --- AC-2: F4 >= 25% affix bias, elementless/Wind/exclude_roles, tie-break, variant convergence --

func test_ac2_f4_affix_bias_elementless_wind_tie_break_convergence_and_exclude_roles() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	var c := _make_char({
		"id": "pf4",
		"realm_index": 2,
		"luyen_khi": 6,
		"elements": {"kim": 60.0, "hoa": 60.0, "thuy": 60.0, "tho": 60.0, "moc": 60.0},
		"variants": {"loi": 60.0, "am": 60.0, "hon_don": 60.0, "bang": 60.0, "quang": 60.0, "phong": 60.0},
	})
	var sh := StatSheet.build(c, gd, db, null)

	# 1) Tier 0 Phi Kiem with 100% tinh_thiet (Metal ore) -> element="kim", liet=60, thiet_bich=30, nguyen_to=45
	var m_tt := _add_mat(db, items, "pf4", "tinh_thiet", 20, "m_tt")
	var ck_metal: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_tt, "take": 2}]})
	assert_true(bool(ck_metal.ok), "T0 Metal check ok")
	assert_eq(str(ck_metal.element), "kim", "100% tinh_thiet sets element='kim'")
	var wm: Dictionary = ck_metal.affix_weights
	assert_near(float(wm["liet"]), 60.0, 1e-6, "Metal triples liet (20 -> 60)")
	assert_near(float(wm["thiet_bich"]), 30.0, 1e-6, "Metal triples thiet_bich (10 -> 30)")
	assert_near(float(wm["nguyen_to"]), 45.0, 1e-6, "Metal triples nguyen_to (15 -> 45)")
	assert_near(float(wm["kien"]), 20.0, 1e-6, "unmatched kien stays 1.0x (20)")

	# 2) Tier 1 Phi Kiem with 100% yeu_dan (resource_kind == "beast") -> element="", nguyen_to excluded (0), ho_than=36, liet=60, kien=60
	assert_eq(ref.material_resource_kind("yeu_dan"), "beast", "yeu_dan reads live resource_kind == beast")
	var m_yd := _add_mat(db, items, "pf4", "yeu_dan", 10, "m_yd")
	var ck_beast: Dictionary = ref.check(c, "phi_kiem", 1, sh, {"materials": [{"id": m_yd, "take": 3}]})
	assert_true(bool(ck_beast.ok), "T1 Beast check ok")
	assert_eq(str(ck_beast.element), "", "100% yeu_dan sets element=''")
	var wb: Dictionary = ck_beast.affix_weights
	assert_near(float(wb["nguyen_to"]), 0.0, 1e-9, "elementless excludes nguyen_to before rolling")
	assert_near(float(wb["ho_than"]), 36.0, 1e-6, "beast triples ho_than (12 -> 36)")
	assert_near(float(wb["liet"]), 60.0, 1e-6, "beast triples liet (20 -> 60)")
	assert_near(float(wb["kien"]), 60.0, 1e-6, "beast triples kien (20 -> 60)")

	# Verify forged elementless beast artifact never rolls nguyen_to and never wastes an affix slot
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 77
	var art_b: Dictionary = items.artifact(rng_b, 1, 3, "none", "phi_kiem", "", wb)
	assert_eq(str(art_b.element), "", "beast sword is elementless")
	assert_eq(Array(art_b.affixes).size(), 3, "grade 3 rolls all 3 affix slots with no wasted slot")
	for af in art_b.affixes:
		assert_true(str(af.id) != "nguyen_to", "elementless beast sword never rolls nguyen_to")

	# 3) Splash test: 11 x tinh_thiet (165, 82.5%) + 1 x han_ngoc (35, 17.5% < 25%) -> 0 Water bias
	var m_hn := _add_mat(db, items, "pf4", "han_ngoc", 10, "m_hn")
	var ck_splash: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_tt, "take": 11}, {"id": m_hn, "take": 1}]})
	assert_true(bool(ck_splash.ok), "splash check ok")
	assert_eq(int(ck_splash.v_struct), 200, "V_struct == 165 + 35 == 200")
	assert_eq(str(ck_splash.element), "kim", "Metal wins at 82.5%")
	var ws: Dictionary = ck_splash.affix_weights
	assert_near(float(ws["kien"]), 20.0, 1e-6, "17.5% Water splash adds 0 bias to kien")
	assert_near(float(ws["linh"]), 12.0, 1e-6, "17.5% Water splash adds 0 bias to linh")
	assert_near(float(ws["tinh_tam"]), 8.0, 1e-6, "17.5% Water splash adds 0 bias to tinh_tam")
	assert_near(float(ws["liet"]), 20.0 * (1.0 + 2.0 * 0.825), 1e-6, "82.5% Metal biases liet")

	# 4) 50%/50% Metal/Fire tie: 2 x tinh_thiet (30) + 1 x xich_dong (30)
	var m_xd := _add_mat(db, items, "pf4", "xich_dong", 10, "m_xd")
	var tie_mats := [{"id": m_tt, "take": 2}, {"id": m_xd, "take": 1}]
	var ck_tie_headless: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": tie_mats})
	assert_true(bool(ck_tie_headless.ok), "50/50 tie check ok")
	assert_eq(str(ck_tie_headless.element), "kim", "headless 50/50 Metal/Fire tie selects kim (kim->moc->thuy->hoa->tho)")
	var ck_tie_hoa: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": tie_mats, "tie_break_elem": "hoa"})
	assert_eq(str(ck_tie_hoa.element), "hoa", "player tie_break_elem='hoa' overrides tie to hoa")

	# 5) Variant convergence opt-ins: loi, am, bang, quang, phong
	var ck_loi: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": tie_mats, "variant_elem": "loi"})
	assert_true(bool(ck_loi.ok), "Thunder convergence ok at 50% Kim / 50% Hoa")
	assert_eq(str(ck_loi.element), "loi", "Thunder convergence sets element='loi'")
	assert_near(float(ck_loi.affix_weights["nguyen_to"]), 45.0, 1e-6, "Thunder nguyen_to matches 100% Fire+Metal -> 45")

	var m_hh := _add_mat(db, items, "pf4", "huyen_hoang_thach", 10, "m_hh")   # Earth (60)
	var ck_am: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_hh, "take": 1}, {"id": m_hn, "take": 2}], "variant_elem": "am"})
	assert_true(bool(ck_am.ok) and str(ck_am.element) == "am", "Darkness convergence (Earth >= 25% & Water >= 25%) sets am")

	var ck_bang: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_hn, "take": 2}], "variant_elem": "bang"})
	assert_true(bool(ck_bang.ok) and str(ck_bang.element) == "bang", "Ice convergence (Water >= 50%) sets bang")

	var ck_quang: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_xd, "take": 2}], "variant_elem": "quang"})
	assert_true(bool(ck_quang.ok) and str(ck_quang.element) == "quang", "Light convergence (Fire >= 50%) sets quang")

	# Innate Wind (phong) with 100% tinh_thiet -> element="phong", nguyen_to eligible at 1.0x (15.0, match_share=0.0)
	var ck_phong: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": [{"id": m_tt, "take": 2}], "variant_elem": "phong"})
	assert_true(bool(ck_phong.ok), "Wind convergence ok with any qualifying mats")
	assert_eq(str(ck_phong.element), "phong", "Wind convergence sets element='phong'")
	assert_near(float(ck_phong.affix_weights["nguyen_to"]), 15.0, 1e-6, "Wind nguyen_to stays eligible at 1.0x base weight 15")
	assert_near(float(ck_phong.affix_weights["liet"]), 60.0, 1e-6, "100% tinh_thiet still biases liet to 60")

	# Refusal when character does not hold variant root
	var c_no_var := _make_char({"id": "pnov", "realm_index": 2, "luyen_khi": 4})
	_add_mat(db, items, "pnov", "tinh_thiet", 4, "m_nv_tt")
	_add_mat(db, items, "pnov", "xich_dong", 2, "m_nv_xd")
	var ck_no_var: Dictionary = ref.check(c_no_var, "phi_kiem", 0, StatSheet.build(c_no_var, gd, db, null), {
		"materials": [{"id": "m_nv_tt", "take": 2}, {"id": "m_nv_xd", "take": 1}],
		"variant_elem": "loi",
	})
	assert_false(bool(ck_no_var.ok), "cannot converge loi without loi variant root")
	assert_eq(str(ck_no_var.code), "invalid_variant_convergence", "refusal code == invalid_variant_convergence")

	# 6) exclude_roles: forged nhan & ngoc_boi keep liet == 0 and kien == 0 even with Metal/Earth ore
	for jbase in ["nhan", "ngoc_boi"]:
		var ck_ring: Dictionary = ref.check(c, jbase, 0, sh, {"materials": [{"id": m_tt, "take": 2}]})
		assert_true(bool(ck_ring.ok), "%s check ok" % jbase)
		assert_near(float(ck_ring.affix_weights["liet"]), 0.0, 1e-9, "%s keeps liet == 0" % jbase)
		assert_near(float(ck_ring.affix_weights["kien"]), 0.0, 1e-9, "%s keeps kien == 0" % jbase)
		var r_j := RandomNumberGenerator.new()
		r_j.seed = 55
		var art_j: Dictionary = items.artifact(r_j, 0, 4, "kim", jbase, "", ck_ring.affix_weights)
		for af in art_j.affixes:
			assert_false(str(af.id) in ["liet", "kien"], "%s never rolls liet or kien" % jbase)

	# 7) Edge case: Chaos (hon_don) 20%/20%/60% blend (60 Kim + 60 Hoa + 180 Tho = 300)
	var chaos_mats := [{"id": m_tt, "take": 4}, {"id": m_xd, "take": 2}, {"id": m_hh, "take": 3}]
	var ck_chaos: Dictionary = ref.check(c, "phi_kiem", 0, sh, {"materials": chaos_mats, "variant_elem": "hon_don"})
	assert_true(bool(ck_chaos.ok), "Chaos 20%/20%/60% qualifies for hon_don convergence")
	assert_eq(str(ck_chaos.element), "hon_don", "element == hon_don")
	var wc: Dictionary = ck_chaos.affix_weights
	# Only 60% Tho individual row activates (1 + 2*0.6 = 2.2x); 20% Kim & 20% Hoa do NOT activate
	assert_near(float(wc["liet"]), 20.0, 1e-6, "20% Kim + 20% Hoa stay below 25% -> liet stays 1.0x (20)")
	assert_near(float(wc["linh"]), 12.0, 1e-6, "20% Hoa stays below 25% -> linh stays 1.0x (12)")
	assert_near(float(wc["kien"]), 20.0 * 2.2, 1e-6, "60% Tho activates kien -> 2.2x (44)")
	assert_near(float(wc["thiet_bich"]), 10.0 * 2.2, 1e-6, "60% Tho activates thiet_bich -> 2.2x (22)")
	assert_near(float(wc["ho_than"]), 12.0 * 2.2, 1e-6, "60% Tho activates ho_than -> 2.2x (26.4)")
	assert_near(float(wc["nguyen_to"]), 45.0, 1e-6, "Chaos nguyen_to sums all 100% constituent elements -> 3.0x (45)")


# --- AC-3: artifact_blueprint rarity, stacking, 0-season learn_blueprint, & Named Forging --------

func test_ac3_artifact_blueprint_rarity_stacking_learn_and_named_forge() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)
	var market := Market.new(gd, db, items)

	# ItemRarity.of for artifact_blueprint Grades 1/2/3 -> 3/4/5 (kind_offset == 2)
	assert_eq(ItemRarity.of(gd, {"kind": "artifact_blueprint", "template": "blade-whetted-ring", "grade": 1}), 3, "G1 blueprint rarity == 3")
	assert_eq(ItemRarity.of(gd, {"kind": "artifact_blueprint", "template": "thunder-forked-light-sword", "grade": 2}), 4, "G2 blueprint rarity == 4")
	assert_eq(ItemRarity.of(gd, {"kind": "artifact_blueprint", "template": "blade-rain-calling-sword", "grade": 3}), 5, "G3 blueprint rarity == 5")

	# ItemFactory.artifact_blueprint construction, valuation, 8-key stack_key, & refusal of unique/G4/non-craft
	var bp1: Dictionary = items.artifact_blueprint("blade-whetted-ring", 1, {"origin_market": "mkt_a"})
	assert_false(bp1.is_empty(), "valid repeatable craftable blueprint created")
	assert_eq(str(bp1.kind), "artifact_blueprint", "kind == artifact_blueprint")
	assert_eq(str(bp1.template), "blade-whetted-ring", "template == named_id")
	assert_eq(int(bp1.grade), 1, "grade == 1")
	assert_eq(int(bp1.qty), 1, "qty == 1")
	assert_false(bool(bp1.bound), "default unbound")
	assert_false(bool(bp1.reserved), "default unreserved")
	assert_true(bp1.has("owner_id"), "has owner_id field")
	# value = ceil((15 * 1.0 * 2.0 * 1.5) - 1e-6) = 45 (dynamic against grade.value_mult)
	var expected_bp_val: int = Refinery.ceil_pos(15.0 * float(gd.artifact_tier(0).value_scale) * float(gd.artifact_grade(1).value_mult) * 1.5)
	assert_eq(int(bp1.value), expected_bp_val, "blueprint value matches formula")
	assert_eq(items.value_of(bp1), expected_bp_val, "ItemFactory.value_of delegates to blueprint_value")

	assert_true(items.artifact_blueprint("bt-fisher-sword").is_empty(), "unique: true template refused for blueprint")
	assert_true(items.artifact_blueprint("blade-unbroken-edge-ring").is_empty(), "grade 4 template refused for blueprint")
	assert_true(items.artifact_blueprint("blade-sword-nest-flag").is_empty(), "non-'craft' template refused for blueprint")
	assert_true(items.artifact_blueprint("does-not-exist").is_empty(), "unknown template refused for blueprint")

	# 8-key add_or_merge stacking
	var c := _make_char({
		"id": "p_bp",
		"realm_index": 2,
		"luyen_khi": 6,
		"ngo_tinh": 80,
		"khi_van": 150,
		"elements": {"kim": 80.0},
		"linh_thach": 500000,
		"season_time_used": 0.75,
	})
	var s_bp_a1: Dictionary = items.artifact_blueprint("blade-whetted-ring", 1, {"owner_id": c.id, "origin_market": "mkt_a"})
	var s_bp_a2: Dictionary = items.artifact_blueprint("blade-whetted-ring", 1, {"owner_id": c.id, "origin_market": "mkt_a"})
	var s_bp_b: Dictionary = items.artifact_blueprint("blade-whetted-ring", 1, {"owner_id": c.id, "origin_market": "mkt_b"})
	var id_a1: String = market.add_or_merge(c, s_bp_a1)
	var id_a2: String = market.add_or_merge(c, s_bp_a2)
	var id_b: String = market.add_or_merge(c, s_bp_b)
	assert_eq(id_a1, id_a2, "matching 8-key blueprints stack together")
	assert_eq(int(db.get_record("items", id_a1).qty), 2, "stacked qty == 2")
	assert_true(id_a1 != id_b, "different origin_market does not merge under 8-key stack key")

	# learn_blueprint: refused under event_waiting / pending_mercy
	var store := CodexStore.new("")
	var r_ev: Dictionary = ref.learn_blueprint(c, id_a1, {"event_waiting": true, "codex_store": store})
	assert_false(bool(r_ev.ok), "learn_blueprint refused under event_waiting")
	assert_eq(str(r_ev.code), "event_waiting", "refusal code == event_waiting")
	assert_eq(int(db.get_record("items", id_a1).qty), 2, "blueprint unconsumed under event_waiting")
	assert_false(c.has_blueprint("blade-whetted-ring"), "not learned under event_waiting")
	assert_false(store.has_blueprint("blade-whetted-ring"), "CodexStore untouched under event_waiting")

	var r_mercy: Dictionary = ref.learn_blueprint(c, id_a1, {"pending_mercy": true, "codex_store": store})
	assert_false(bool(r_mercy.ok), "learn_blueprint refused under pending_mercy")
	assert_eq(str(r_mercy.code), "event_waiting", "pending_mercy refusal code == event_waiting")

	# learn_blueprint: succeeds in 0 seasons even at season_time_used = 0.75 (< 50% focus!)
	assert_near(c.season_time_used, 0.75, 1e-9, "pre-condition season_time_used == 0.75")
	var r_learn: Dictionary = ref.learn_blueprint(c, id_a1, {"codex_store": store, "year": 1205})
	assert_true(bool(r_learn.ok), "learn_blueprint succeeds at season_time_used=0.75: %s" % str(r_learn))
	assert_eq(int(r_learn.seasons), 0, "consumes 0 seasons")
	assert_near(c.season_time_used, 0.75, 1e-9, "season_time_used untouched")
	assert_true(c.has_blueprint("blade-whetted-ring"), "added to c.known_blueprints")
	assert_true(store.has_blueprint("blade-whetted-ring"), "recorded in profile CodexStore")
	assert_eq(int(db.get_record("items", id_a1).qty), 1, "1 copy consumed from stack of 2")

	# Duplicate blueprint refused WITHOUT consuming it
	var r_dup: Dictionary = ref.learn_blueprint(c, id_a1, {"codex_store": store})
	assert_false(bool(r_dup.ok), "duplicate blueprint refused")
	assert_eq(str(r_dup.code), "already_known", "refusal code == already_known")
	assert_eq(int(db.get_record("items", id_a1).qty), 1, "duplicate copy NOT consumed")

	# Removed-template blueprint degrades to value == 1 and refuses learn
	var old_bp_id: String = db.add("items", {
		"kind": "artifact_blueprint",
		"name": "Lost Blueprint",
		"template": "removed-legacy-template-xyz",
		"grade": 2,
		"qty": 1,
		"value": 999,
		"bound": false,
		"reserved": false,
		"owner_id": c.id,
	})
	assert_eq(items.value_of(db.get_record("items", old_bp_id)), 1, "removed template value_of degrades to 1")
	var r_rem: Dictionary = ref.learn_blueprint(c, old_bp_id, {"codex_store": store})
	assert_false(bool(r_rem.ok), "removed template learn refused")
	assert_eq(str(r_rem.code), "removed_template", "refusal code == removed_template")
	assert_eq(int(db.get_record("items", old_bp_id).value), 1, "stored value degraded to 1")
	assert_true(db.has_record("items", old_bp_id), "removed template item retained for holding/selling")

	# Character.known_blueprints serialization round-trip + additive legacy default []
	var c_dict: Dictionary = c.to_dict()
	assert_eq(Character.validate_dict(c_dict), "", "Character.validate_dict accepts known_blueprints")
	var c_copy := Character.from_dict(c_dict)
	assert_true(c_copy.has_blueprint("blade-whetted-ring"), "known_blueprints survives to_dict/from_dict")
	var legacy_dict: Dictionary = c_dict.duplicate(true)
	legacy_dict.erase("known_blueprints")
	var c_legacy := Character.from_dict(legacy_dict)
	assert_eq(c_legacy.known_blueprints, [], "legacy save without known_blueprints defaults to []")

	# Named Forging gates: unknown blueprint, blueprint_min_tier, unique/G4/non-craft refusal
	c.season_time_used = 0.0
	var sh := StatSheet.build(c, gd, db, null)
	var m_r2 := _add_mat(db, items, c.id, "huyen_thiet", 20, "m_nf_r2", "mkt_iron")
	var m_r3 := _add_mat(db, items, c.id, "han_thiet", 20, "m_nf_r3", "mkt_cold")

	# Unknown blueprint refused
	var ck_unk: Dictionary = ref.check_named(c, "body-bone-cleaver", 1, sh, {"materials": [{"id": m_r2, "take": 5}]})
	assert_false(bool(ck_unk.ok) and str(ck_unk.code) != "unknown_blueprint", "unknown blueprint refused")
	assert_eq(str(ck_unk.code), "unknown_blueprint", "refusal code == unknown_blueprint")

	# Grade-3 blueprint refused at Tier 0 and Tier 1 (blueprint_min_tier[3] == 2), accepted at Tier 2
	c.learn_blueprint_id("blade-rain-calling-sword")
	var ck_g3_t0: Dictionary = ref.check_named(c, "blade-rain-calling-sword", 0, sh, {"materials": [{"id": m_r3, "take": 10}]})
	assert_false(bool(ck_g3_t0.ok), "G3 blueprint refused at Tier 0")
	assert_eq(str(ck_g3_t0.code), "tier_below_blueprint_min", "T0 refusal code == tier_below_blueprint_min")
	var ck_g3_t1: Dictionary = ref.check_named(c, "blade-rain-calling-sword", 1, sh, {"materials": [{"id": m_r3, "take": 10}]})
	assert_false(bool(ck_g3_t1.ok), "G3 blueprint refused at Tier 1")
	assert_eq(str(ck_g3_t1.code), "tier_below_blueprint_min", "T1 refusal code == tier_below_blueprint_min")
	var ck_g3_t2: Dictionary = ref.check_named(c, "blade-rain-calling-sword", 2, sh, {"materials": [{"id": m_r3, "take": 14}]})
	assert_true(bool(ck_g3_t2.ok), "G3 blueprint accepted at Tier 2: %s" % str(ck_g3_t2))

	# Unique, Grade-4, and non-"craft" templates refused even if forced into known_blueprints
	for bad_tpl in ["bt-fisher-sword", "blade-unbroken-edge-ring", "blade-sword-nest-flag"]:
		c.learn_blueprint_id(bad_tpl)
		var ck_bad: Dictionary = ref.check_named(c, bad_tpl, 2, sh, {"materials": [{"id": m_r3, "take": 15}]})
		assert_false(bool(ck_bad.ok), "%s refused by check_named" % bad_tpl)
		assert_eq(str(ck_bad.code), "not_craftable", "%s refusal code == not_craftable" % bad_tpl)

	# blade-whetted-ring at Tier 1: V_req = ceil(120 * 1.2) = 144, fuel_named = 211 LT (fc = 0, rho_fuel_k = 0.0)
	# 5 x huyen_thiet (35) = 175 >= 144 (rho = 175/144 > 1.0)
	var ck_ring: Dictionary = ref.check_named(c, "blade-whetted-ring", 1, sh, {"materials": [{"id": m_r2, "take": 5}]})
	assert_true(bool(ck_ring.ok), "blade-whetted-ring T1 check ok: %s" % str(ck_ring))
	assert_eq(int(ck_ring.v_req), 144, "V_req == ceil(120 * 1.2) == 144")
	assert_eq(int(ck_ring.fuel), 211, "fuel_named == ceil(15 * 8 * 1.3 * 1.35 - 1e-6) == 211 LT")
	# Surplus rho = 2.0 still charges 211 LT (rho_fuel_k == 0.0)
	var ck_ring_surplus: Dictionary = ref.check_named(c, "blade-whetted-ring", 1, sh, {"materials": [{"id": m_r2, "take": 10}]})
	assert_eq(int(ck_ring_surplus.fuel), 211, "surplus rho keeps fuel_named == 211 LT (rho_fuel_k == 0.0)")

	# Execute named_forge on a guaranteed-success seed and verify strictly 1 RNG draw & Bind-on-Forge
	var lt_before: int = c.linh_thach
	var success_seed: int = -1
	for s_try in range(1, 100):
		var probe := RandomNumberGenerator.new()
		probe.seed = s_try
		if probe.randf() * 100.0 < 50.0:
			success_seed = s_try
			break
	assert_true(success_seed > 0, "found guaranteed-success seed")

	var rng_nf := RandomNumberGenerator.new()
	rng_nf.seed = success_seed
	var shadow_nf := RandomNumberGenerator.new()
	shadow_nf.seed = success_seed
	shadow_nf.randf()   # strictly 1 draw!

	var r_nf: Dictionary = ref.named_forge(c, sh, rng_nf, "blade-whetted-ring", 1, {"materials": [{"id": m_r2, "take": 5}]})
	assert_true(bool(r_nf.ok) and bool(r_nf.success), "blade-whetted-ring named_forge succeeded")
	assert_eq(c.linh_thach, lt_before - 211, "exact 211 LT burned")
	assert_eq(rng_nf.state, shadow_nf.state, "named_forge consumes strictly 1 RNG draw (khi_van crit disabled)")
	var forged_ring: Dictionary = db.get_record("items", str(r_nf.item_id))
	assert_eq(str(forged_ring.get("named", "")), "blade-whetted-ring", "spawned named_artifact blade-whetted-ring")
	assert_eq(int(forged_ring.get("tier", -1)), 1, "tier == 1")
	assert_eq(int(forged_ring.get("grade", -1)), 1, "grade == 1 (crit never bumped grade)")
	assert_true(bool(forged_ring.get("bound", false)), "Bind-on-Forge sets bound == true")
	assert_eq(str(forged_ring.get("maker_id", "")), c.id, "maker_id == c.id")
	assert_eq(str(forged_ring.get("origin_market", "")), "mkt_iron", "Formula I origin_market inherited from V_struct")


# --- AC-4: Decoupled rarity >= 1 catalyst validator without padding V_struct or origin_market ----

func test_ac4_decoupled_catalyst_validator_without_padding_vstruct_or_origin() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, db, items)

	var c := _make_char({
		"id": "p_cat",
		"realm_index": 4,
		"luyen_khi": 9,
		"ngo_tinh": 80,
		"elements": {"kim": 60.0},
		"linh_thach": 5000000,
		"known_blueprints": ["thunder-forked-light-sword"],
	})
	var sh := StatSheet.build(c, gd, db, null)

	# Tier 4 (min_rarity = 4) Thunder (loi) blueprint: thunder-forked-light-sword (G2, V_req = ceil(2400 * 1.5) = 3600)
	# V_struct met by 30 x loi_kich_moc (R4, moc, base_value = 120, V_struct = 3600, origin_market = "mkt_a")
	var m_lkm := _add_mat(db, items, c.id, "loi_kich_moc", 40, "m_lkm", "mkt_a")
	var m_hn := _add_mat(db, items, c.id, "han_ngoc", 5, "m_cat_water", "mkt_w")           # R2 Water
	var m_tt := _add_mat(db, items, c.id, "tinh_thiet", 300, "m_cat_metal", "mkt_cat")     # R1 Metal (huge stack to test V_cat > V_struct exclusion!)
	var m_xd := _add_mat(db, items, c.id, "xich_dong", 5, "m_cat_fire", "mkt_cat2")        # R2 Fire

	# 1) Adding only R2 Water han_ngoc -> REFUSED for both Named Forging & Tier Raising
	var ck_water_nf: Dictionary = ref.check_named(c, "thunder-forked-light-sword", 4, sh, {
		"materials": [{"id": m_lkm, "take": 30}, {"id": m_hn, "take": 1}],
	})
	assert_false(bool(ck_water_nf.ok), "Thunder blueprint refuses R2 Water catalyst")
	assert_eq(str(ck_water_nf.code), "missing_element_catalyst", "refusal code == missing_element_catalyst")

	var tr_water: Dictionary = ref.validate_operation_materials(c, Refinery.OP_TIER_RAISE, 4, [
		{"id": m_lkm, "take": 20}, {"id": m_hn, "take": 1},
	], "loi")
	assert_false(bool(tr_water.ok), "T3->T4 Thunder Tier Raise refuses R2 Water catalyst")
	assert_eq(str(tr_water.code), "missing_element_catalyst", "Tier Raise refusal code == missing_element_catalyst")

	# 2) Adding 1 x tinh_thiet (R1 Metal, origin_market="mkt_cat") -> ACCEPTED; catalyst never pads V_struct, rho, avg_rarity, or origin_market
	var ck_metal_nf: Dictionary = ref.check_named(c, "thunder-forked-light-sword", 4, sh, {
		"materials": [{"id": m_lkm, "take": 30}, {"id": m_tt, "take": 1}],
	})
	assert_true(bool(ck_metal_nf.ok), "Thunder T4 blueprint accepts R1 Metal catalyst: %s" % str(ck_metal_nf))
	assert_eq(int(ck_metal_nf.v_struct), 3600, "V_struct excludes R1 catalyst")
	assert_eq(int(ck_metal_nf.v_cat), 15, "V_cat tracks catalyst separately")
	assert_near(float(ck_metal_nf.rho), 1.0, 1e-9, "rho == 1.0 excludes R1 catalyst")
	assert_near(float(ck_metal_nf.avg_rarity), 4.0, 1e-9, "avg_rarity == 4.0 excludes R1 catalyst")
	assert_eq(str(ck_metal_nf.origin_market), "mkt_a", "Formula I origin_market excludes catalyst")

	# Even when catalyst value (300 * 15 = 4500) exceeds V_struct (3600), Formula I still returns "mkt_a"
	var ck_big_cat: Dictionary = ref.check_named(c, "thunder-forked-light-sword", 4, sh, {
		"materials": [{"id": m_lkm, "take": 30}, {"id": m_tt, "take": 300}],
	})
	assert_true(bool(ck_big_cat.ok), "large catalyst still accepted")
	assert_eq(int(ck_big_cat.v_struct), 3600, "V_struct still excludes huge catalyst")
	assert_eq(int(ck_big_cat.v_cat), 4500, "V_cat == 4500")
	assert_eq(str(ck_big_cat.origin_market), "mkt_a", "Formula I ignores V_cat even when V_cat > V_struct")

	# 3) Adding 1 x xich_dong (R2 Fire) -> ACCEPTED for both Named Forging & Tier Raising
	var ck_fire_nf: Dictionary = ref.check_named(c, "thunder-forked-light-sword", 4, sh, {
		"materials": [{"id": m_lkm, "take": 30}, {"id": m_xd, "take": 1}],
	})
	assert_true(bool(ck_fire_nf.ok), "Thunder T4 blueprint accepts R2 Fire catalyst")
	assert_eq(int(ck_fire_nf.v_struct), 3600, "V_struct excludes R2 Fire catalyst")
	assert_near(float(ck_fire_nf.avg_rarity), 4.0, 1e-9, "avg_rarity excludes R2 Fire catalyst")
	assert_eq(str(ck_fire_nf.origin_market), "mkt_a", "origin_market excludes R2 Fire catalyst")

	var tr_metal: Dictionary = ref.validate_operation_materials(c, Refinery.OP_TIER_RAISE, 4, [
		{"id": m_lkm, "take": 20}, {"id": m_tt, "take": 1},
	], "loi")
	assert_true(bool(tr_metal.ok), "T3->T4 Thunder Tier Raise accepts R1 Metal catalyst")
	assert_eq(int(tr_metal.v_struct), 2400, "Tier Raise V_struct == 2400")
	assert_eq(str(tr_metal.origin_market), "mkt_a", "Tier Raise origin_market == mkt_a")

	# 4) Formula I tie-break rules: shared origin -> that origin; different origins -> current market; no market -> lowest lexicographically
	var m_t1 := _add_mat(db, items, c.id, "loi_kich_moc", 10, "m_tie1", "mkt_a")
	var m_t2 := _add_mat(db, items, c.id, "loi_kich_moc", 10, "m_tie2", "mkt_b")
	var m_t3 := _add_mat(db, items, c.id, "loi_kich_moc", 10, "m_tie3", "mkt_a")
	assert_eq(
		ref.origin_market_of_structural(c, [{"id": m_t1, "take": 10}, {"id": m_t3, "take": 10}], 4, "mkt_c"),
		"mkt_a",
		"shared max-value structural origin wins over local market"
	)
	assert_eq(
		ref.origin_market_of_structural(c, [{"id": m_t1, "take": 10}, {"id": m_t2, "take": 10}], 4, "mkt_c"),
		"mkt_c",
		"different max-value structural origins fall back to crafter's current market"
	)
	assert_eq(
		ref.origin_market_of_structural(c, [{"id": m_t2, "take": 10}, {"id": m_t1, "take": 10}], 4, ""),
		"mkt_a",
		"different origins with no local market pick lowest origin_market lexicographically"
	)

	# 5) Edge case: submitting the same R1 catalyst in Custom Forging or Affix Tempering is REFUSED (V_cat = 0)
	var ck_custom_cat: Dictionary = ref.check(c, "phi_kiem", 4, sh, {
		"op": Refinery.OP_CUSTOM,
		"materials": [{"id": m_lkm, "take": 20}, {"id": m_tt, "take": 1}],
	})
	assert_false(bool(ck_custom_cat.ok), "Custom Forging refuses R1 catalyst at Tier 4 (V_cat = 0)")
	assert_eq(str(ck_custom_cat.code), "low_rarity_material", "Custom Forging refusal code == low_rarity_material")

	var ck_temper_cat: Dictionary = ref.validate_operation_materials(c, Refinery.OP_TEMPER_A, 4, [
		{"id": m_lkm, "take": 10}, {"id": m_tt, "take": 1},
	])
	assert_false(bool(ck_temper_cat.ok), "Affix Tempering refuses R1 catalyst at Tier 4")
	assert_eq(str(ck_temper_cat.code), "low_rarity_material", "Tempering refusal code == low_rarity_material")

	# 6) Preview purity & < 1 ms latency budget
	var db_before: String = JSON.stringify(db.to_dict())
	var t0_usec: int = Time.get_ticks_usec()
	var _p1: Dictionary = ref.check_named(c, "thunder-forked-light-sword", 4, sh, {"materials": [{"id": m_lkm, "take": 30}, {"id": m_tt, "take": 1}]})
	var _p2: Dictionary = ref.check(c, "phi_kiem", 4, sh, {"materials": [{"id": m_lkm, "take": 20}]})
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	assert_eq(JSON.stringify(db.to_dict()), db_before, "preview calls leave WorldDB byte-identical")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 1.0, "preview calls completed in %.3f ms < 1.0 ms" % elapsed_ms)
