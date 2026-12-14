extends DaoTestSuite
## Data lint, schema, Continent 11 material sourcing, ItemFactory schemas, and
## StatSheet modifier / Capability #13 validation for M1 Talismans Story 001 (m1-tl-001).
## Spec: design/gdd/talismans.md (Core Rules 4, 6-8; Data Schema Contract; Formulas F1-F7;
## Boundary Checks; AC-TL-03b, AC-TL-04, AC-TL-06a, AC-TL-06b, AC-TL-07, AC-TL-14a, AC-TL-14b)
## & ADR-0012 / ADR-0013.

const _BASIC_COEF := 1.0
const _ART_COEF_PER_COST := 24.0
const _ART_COEF_PER_COOLDOWN := 0.25
const _SHIELD_PER_COST := 3.81
const _BETA_W := 1.0
const _EPS_0 := 3.05
const _ALPHA_CAST := 1.25
const _T_REF := 45.0

static var _frozen_gd: GameData = null


func _frozen_game_data() -> GameData:
	if _frozen_gd == null:
		var gd := GameData.load_from("res://assets/data")
		assert_true(gd.registry.errors.is_empty(), "DataRegistry loaded cleanly: %s" % str(gd.registry.errors))
		gd.file("combat_rankings")["enabled"] = false
		gd.freeze()
		_frozen_gd = gd
	return _frozen_gd


static func _assert_all_read_only(v: Variant, path: String, errors: PackedStringArray) -> void:
	if v is Dictionary:
		var d: Dictionary = v
		if not d.is_read_only():
			errors.append("%s (Dictionary) is not read-only" % path)
		for k in d:
			_assert_all_read_only(d[k], "%s.%s" % [path, str(k)], errors)
	elif v is Array:
		var a: Array = v
		if not a.is_read_only():
			errors.append("%s (Array) is not read-only" % path)
		for i in a.size():
			_assert_all_read_only(a[i], "%s[%d]" % [path, i], errors)


static func _int_array(raw: Variant) -> Array:
	var out: Array = []
	for x in Array(raw):
		out.append(int(x))
	return out


static func _float_array(raw: Variant) -> Array:
	var out: Array = []
	for x in Array(raw):
		out.append(float(x))
	return out


## Talisman Art Lint (design/gdd/talismans.md F3): validates cost_share == 0, body_cost_share == 0,
## cooldown in [2.0, 12.0], and c_art <= basic_coef * (1 + art_coef_per_cost * kappa_equiv)
## + art_coef_per_cooldown * (cooldown - 1). Returns "" on pass, error message on fail.
static func lint_talisman_art(art_spec: Dictionary, kappa_equiv: float) -> String:
	if absf(float(art_spec.get("cost_share", 0.0))) > 1e-9:
		return "cost_share must be 0"
	if absf(float(art_spec.get("body_cost_share", 0.0))) > 1e-9:
		return "body_cost_share must be 0"
	var cd: float = float(art_spec.get("cooldown", 0.0))
	if cd < 2.0 or cd > 12.0:
		return "cooldown %.2f outside [2.0, 12.0]" % cd
	var c_art: float = float(art_spec.get("c_art", 0.0))
	var limit: float = _BASIC_COEF * (1.0 + _ART_COEF_PER_COST * kappa_equiv) + _ART_COEF_PER_COOLDOWN * (cd - 1.0)
	if c_art > limit + 1e-9:
		return "c_art %.4f exceeds Talisman Art Lint %.4f at cd %.2f s" % [c_art, limit, cd]
	return ""


## Talisman Ward Lint (design/gdd/talismans.md F3, combat-defence.md Formulas B & F):
## validates sigma_equiv = s_tal / qi_units <= shield_per_cost * beta_w * kappa_equiv
## and V_w / C_w <= eps_0 * beta_w * alpha_cast at kappa_equiv. Returns "" on pass, error on fail.
static func lint_talisman_ward(art_spec: Dictionary, kappa_equiv: float, qi_units: float) -> String:
	if absf(float(art_spec.get("cost_share", 0.0))) > 1e-9:
		return "ward cost_share must be 0"
	var cd: float = float(art_spec.get("cooldown", 0.0))
	if cd < 2.0 or cd > 12.0:
		return "ward cooldown %.2f outside [2.0, 12.0]" % cd
	var s_tal: float = float(art_spec.get("s_tal", 0.0))
	var sigma_equiv: float = s_tal / maxf(1.0, qi_units)
	var sigma_max: float = _SHIELD_PER_COST * _BETA_W * kappa_equiv
	if sigma_equiv > sigma_max + 1e-9:
		return "sigma_equiv %.4f exceeds Formulas B bound %.4f" % [sigma_equiv, sigma_max]
	var casts: float = floor(_T_REF / cd)
	if casts <= 0.0:
		return "invalid cast count"
	var vw_over_cw: float = (casts * s_tal) / (casts * kappa_equiv * qi_units)
	var ratio_max: float = _EPS_0 * _BETA_W * _ALPHA_CAST
	if vw_over_cw > ratio_max + 1e-9:
		return "V_w/C_w %.4f exceeds Formulas F bound %.4f" % [vw_over_cw, ratio_max]
	return ""


func test_ac1_schema_12_templates_and_freeze_integrity() -> void:
	var gd := _frozen_game_data()
	assert_true(gd.is_frozen(), "GameData frozen")
	assert_true(gd.registry.is_frozen(), "DataRegistry frozen")

	# Pure-JSON contract & recursive post-order read-only seal (ADR-0012)
	var touched := [
		"crafting_talismans",
		"map_works",
		"character_stat_labels",
		"dao_do_capabilities",
		"items_rarity",
		"items_materials",
		"map_resources",
	]
	for stem in touched:
		var d: Dictionary = gd.file(stem)
		assert_false(d.is_empty(), "%s loaded" % stem)
		assert_eq(DataRegistry.validate_json_value(d, stem), "", "%s is pure JSON" % stem)
		var ro_errs := PackedStringArray()
		_assert_all_read_only(d, stem, ro_errs)
		assert_true(ro_errs.is_empty(), "%s recursively read-only: %s" % [stem, str(ro_errs)])

	# Story 001 validate + recursive freeze guardrail (< 5 ms)
	var sub_reg := DataRegistry.new()
	for stem in touched:
		sub_reg.set_file(stem, gd.registry.get_file(stem).duplicate(true))
	var t0: int = Time.get_ticks_usec()
	var val_err: String = DataRegistry.validate_json_value(sub_reg.files(), "$")
	sub_reg.freeze()
	var freeze_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(val_err, "", "Story 001 config subset passes validate_json_value")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(freeze_ms < 5.0, "validate + recursive freeze %.3f ms < 5.0 ms" % freeze_ms)

	# crafting_talismans.json top-level F1-F7 & phu_bao schema
	var ct: Dictionary = gd.file("crafting_talismans")
	assert_true(int(ct.schema_version) >= 1 and DataRegistry.is_json_int(ct.schema_version), "valid schema_version >= 1")
	assert_eq(str(ct.skill), "phu_luc", "skill == phu_luc")

	# F1 keys
	assert_near(float(ct.skill_success_per_level), 6.0, 1e-9, "skill_success_per_level")
	assert_near(float(ct.than_hon_neutral), 50.0, 1e-9, "than_hon_neutral")
	assert_near(float(ct.than_hon_per_point), 0.2, 1e-9, "than_hon_per_point")
	assert_near(float(ct.thuy_success_per_purity), 0.0008, 1e-9, "thuy_success_per_purity")
	assert_near(float(ct.elem_match_per_purity), 0.0015, 1e-9, "elem_match_per_purity")
	assert_eq(int(ct.altar_success_per_level), 4, "altar_success_per_level")
	assert_eq(int(ct.tier_diff_step), 10, "tier_diff_step")
	assert_near(float(ct.min_success), 0.05, 1e-9, "min_success")
	assert_near(float(ct.max_success), 0.95, 1e-9, "max_success")
	assert_true(float(ct.min_success) > 0.0 and float(ct.min_success) < float(ct.max_success) and float(ct.max_success) < 1.0, "0 < min_success < max_success < 1")

	# F2 keys
	assert_near(float(ct.ink_frac), 0.625, 1e-9, "ink_frac")
	assert_near(float(ct.phu_bao_ink_frac), 1.25, 1e-9, "phu_bao_ink_frac")
	assert_near(float(ct.max_ink_cut), 0.50, 1e-9, "max_ink_cut")
	assert_near(float(ct.min_ink_mult), 0.50, 1e-9, "min_ink_mult")
	assert_near(float(ct.max_ink_cut), 1.0 - float(ct.min_ink_mult), 1e-9, "max_ink_cut == 1 - min_ink_mult")
	assert_near(float(ct.thuy_ink_cut_per_purity), 0.0025, 1e-9, "thuy_ink_cut_per_purity")
	assert_near(float(ct.altar_ink_cut_per_level), 0.03, 1e-9, "altar_ink_cut_per_level")
	assert_near(float(ct.calligrapher_fail_refund), 0.50, 1e-9, "calligrapher_fail_refund")
	assert_near(float(ct.altar_yield_k), 10.0, 1e-9, "altar_yield_k")
	assert_near(float(ct.crit_per_khi_van), 0.0015, 1e-9, "crit_per_khi_van")
	assert_near(float(ct.crit_cap), 0.50, 1e-9, "crit_cap")

	# Tier arrays
	assert_eq(_int_array(ct.V_mat_talisman), [10, 55, 300, 1600, 9000], "V_mat_talisman")
	assert_eq(_int_array(ct.min_rarity), [1, 2, 3, 4, 4], "min_rarity")
	assert_eq(_int_array(ct.talisman_value_scale), [1, 6, 35, 200, 1200], "talisman_value_scale")
	assert_eq(_int_array(ct.min_level_by_tier), [0, 2, 4, 6, 8], "min_level_by_tier")
	assert_eq(_int_array(ct.xp_base), [25, 50, 100, 180, 280], "xp_base")
	assert_eq(_int_array(ct.prep_base_pts), [12, 16, 20, 25, 30], "prep_base_pts")

	# F3 / F4 keys
	assert_near(float(ct.talisman_equiv_cost_share), 0.05, 1e-9, "talisman_equiv_cost_share")
	assert_eq(int(ct.talisman_power_floor_pct), -50, "talisman_power_floor_pct")
	assert_near(float(ct.cleanse_share_talisman), 0.50, 1e-9, "cleanse_share_talisman")
	assert_eq(int(ct.base_stock), 3, "base_stock")
	assert_near(float(ct.keep_half_k), 100.0, 1e-9, "keep_half_k")

	# F5 phu_bao block (all 29 keys)
	var pb: Dictionary = ct.phu_bao
	assert_true(pb.is_read_only(), "frozen child dict phu_bao is read-only")
	assert_eq(int(pb.min_realm), 2, "phu_bao.min_realm")
	assert_eq(int(pb.min_level), 5, "phu_bao.min_level")
	assert_eq(int(pb.charges), 3, "phu_bao.charges")
	assert_eq(int(pb.uses_per_fight), 1, "phu_bao.uses_per_fight")
	assert_near(float(pb.mat_mult), 4.0, 1e-9, "phu_bao.mat_mult")
	assert_eq(int(pb.base_value), 60, "phu_bao.base_value")
	assert_eq(int(pb.base_difficulty), 55, "phu_bao.base_difficulty")
	assert_eq(int(pb.diff_offset), 15, "phu_bao.diff_offset")
	assert_eq(_int_array(pb.seasons), [2, 3, 4], "phu_bao.seasons")
	assert_eq(_int_array(pb.exhaustion_seasons), [4, 2], "phu_bao.exhaustion_seasons")
	assert_eq(int(pb.exhaustion_cultivation_speed_pct), -30, "phu_bao.exhaustion_cultivation_speed_pct")
	assert_eq(_float_array(pb.base_M), [45.0, 62.0, 80.0], "phu_bao.base_M")
	assert_near(float(pb.c_pb_base), 2.8, 1e-9, "phu_bao.c_pb_base")
	assert_near(float(pb.c_pb_slope), 0.25, 1e-9, "phu_bao.c_pb_slope")
	assert_near(float(pb.c_pb_min), 3.0, 1e-9, "phu_bao.c_pb_min")
	assert_near(float(pb.c_pb_max), 4.5, 1e-9, "phu_bao.c_pb_max")
	assert_eq(int(pb.sealer_l4_per_level), 2, "phu_bao.sealer_l4_per_level")
	assert_near(float(pb.sealer_l4_per_tp), 0.25, 1e-9, "phu_bao.sealer_l4_per_tp")
	assert_eq(int(pb.sealer_l4_asym), 40, "phu_bao.sealer_l4_asym")
	assert_near(float(pb.sealer_l4_half_k), 28.0, 1e-9, "phu_bao.sealer_l4_half_k")
	assert_near(float(pb.ready_cd), 2.5, 1e-9, "phu_bao.ready_cd")
	assert_near(float(pb.windup_min), 0.5, 1e-9, "phu_bao.windup_min")
	assert_near(float(pb.windup_base), 0.5, 1e-9, "phu_bao.windup_base")
	assert_near(float(pb.windup_per_gap), 0.75, 1e-9, "phu_bao.windup_per_gap")
	assert_near(float(pb.qi_per_gap), 0.12, 1e-9, "phu_bao.qi_per_gap")
	assert_near(float(pb.qi_cap), 0.35, 1e-9, "phu_bao.qi_cap")
	assert_eq(int(pb.qi_mit_per_level), 10, "phu_bao.qi_mit_per_level")
	assert_near(float(pb.pb_blood_ratio), 0.50, 1e-9, "phu_bao.pb_blood_ratio")
	assert_eq(int(pb.default_loot_l4_pts), 15, "phu_bao.default_loot_l4_pts")

	# F6 / F7 & Pattern keys
	assert_near(float(ct.phu_bao_xp_mult), 1.5, 1e-9, "phu_bao_xp_mult")
	assert_near(float(ct.fail_xp_fraction), 0.5, 1e-9, "fail_xp_fraction")
	assert_eq(int(ct.xp_per_level), 100, "xp_per_level")
	assert_eq(int(ct.max_level), 9, "max_level")
	assert_eq(int(ct.than_hanh_event_bonus), 20, "than_hanh_event_bonus")
	assert_near(float(ct.than_hanh_e_art), 0.55, 1e-9, "than_hanh_e_art")
	assert_eq(int(ct.an_than_stealth_bonus), 25, "an_than_stealth_bonus")
	assert_near(float(ct.conceal_hazard_mult), 0.50, 1e-9, "conceal_hazard_mult")
	assert_eq(int(ct.conceal_max_seasons), 3, "conceal_max_seasons")
	assert_eq(int(ct.suc_dia_travel_speed_pct), 100, "suc_dia_travel_speed_pct")
	assert_near(float(ct.suc_dia_max_seasons), 2.0, 1e-9, "suc_dia_max_seasons")
	assert_eq(_int_array(ct.pattern_base_values_by_rarity), [150, 600, 2400, 9000], "pattern_base_values_by_rarity")
	assert_eq(_int_array(ct.phu_bao_pattern_values), [2400, 6000, 12000], "phu_bao_pattern_values")
	assert_eq(_int_array(ct.phu_bao_pattern_rarities), [4, 5, 6], "phu_bao_pattern_rarities")

	# All 12 starter templates
	var templates: Array = ct.talismans
	assert_eq(templates.size(), 12, "exactly 12 starter templates")
	var by_id := {}
	for t in templates:
		var tid: String = str(t.id)
		assert_false(by_id.has(tid), "unique template id %s" % tid)
		assert_true((t as Dictionary).is_read_only(), "frozen template %s is read-only" % tid)
		by_id[tid] = t

	var expected := [
		{"id": "hoa_cau", "cat": "slotted_combat", "use": "combat_art", "dual": false, "el": "hoa", "mode": "scaled", "ft": null, "shelved": true, "ml": 0, "pat": false, "diff": 45, "yb": 6, "ab": true, "bv": 4, "xp": null},
		{"id": "kim_cuong", "cat": "slotted_combat", "use": "combat_art", "dual": false, "el": "", "mode": "scaled", "ft": null, "shelved": true, "ml": 0, "pat": false, "diff": 45, "yb": 6, "ab": true, "bv": 4, "xp": null},
		{"id": "thanh_tam", "cat": "slotted_combat", "use": "combat_art", "dual": false, "el": "thuy", "mode": "scaled", "ft": null, "shelved": true, "ml": 1, "pat": false, "diff": 50, "yb": 6, "ab": true, "bv": 4, "xp": null},
		{"id": "liet_hoa_phu", "cat": "fight_prep", "use": "prep_offense", "dual": false, "el": "hoa", "mode": "scaled", "ft": null, "shelved": true, "ml": 0, "pat": false, "diff": 45, "yb": 3, "ab": true, "bv": 8, "xp": null},
		{"id": "canh_kim_phu", "cat": "fight_prep", "use": "prep_offense", "dual": false, "el": "kim", "mode": "scaled", "ft": null, "shelved": true, "ml": 0, "pat": false, "diff": 45, "yb": 3, "ab": true, "bv": 8, "xp": null},
		{"id": "doc_sat_phu", "cat": "fight_prep", "use": "prep_offense", "dual": false, "el": "moc", "mode": "scaled", "ft": null, "shelved": true, "ml": 1, "pat": false, "diff": 50, "yb": 3, "ab": true, "bv": 8, "xp": null},
		{"id": "thiet_cot_phu", "cat": "fight_prep", "use": "prep_defense", "dual": false, "el": "tho", "mode": "scaled", "ft": null, "shelved": true, "ml": 1, "pat": false, "diff": 50, "yb": 3, "ab": true, "bv": 8, "xp": null},
		{"id": "huyen_thuan_phu", "cat": "fight_prep", "use": "prep_defense", "dual": false, "el": "thuy", "mode": "scaled", "ft": null, "shelved": true, "ml": 1, "pat": false, "diff": 50, "yb": 3, "ab": true, "bv": 8, "xp": null},
		{"id": "than_hanh", "cat": "world_utility", "use": "evade", "dual": true, "el": "", "mode": "fixed", "ft": 1, "shelved": true, "ml": 1, "pat": false, "diff": 55, "yb": 3, "ab": true, "bv": 40, "xp": 35},
		{"id": "an_than", "cat": "world_utility", "use": "conceal", "dual": false, "el": "thuy", "mode": "fixed", "ft": 1, "shelved": true, "ml": 2, "pat": false, "diff": 55, "yb": 3, "ab": true, "bv": 42, "xp": 40},
		{"id": "suc_dia", "cat": "world_utility", "use": "travel", "dual": false, "el": "tho", "mode": "fixed", "ft": 2, "shelved": true, "ml": 4, "pat": true, "diff": 65, "yb": 3, "ab": true, "bv": 215, "xp": 85},
		{"id": "pha_canh", "cat": "breakthrough", "use": "breakthrough", "dual": false, "el": "", "mode": "fixed", "ft": 2, "shelved": false, "ml": 4, "pat": false, "diff": 70, "yb": 1, "ab": false, "bv": 300, "xp": 80},
	]
	for spec in expected:
		var tid: String = str(spec.id)
		assert_true(by_id.has(tid), "template %s present" % tid)
		var t: Dictionary = by_id[tid]
		assert_eq(str(t.category), str(spec.cat), "%s.category" % tid)
		assert_eq(str(t.use), str(spec.use), "%s.use" % tid)
		assert_eq(bool(t.dual_use_combat), bool(spec.dual), "%s.dual_use_combat" % tid)
		assert_eq(str(t.element), str(spec.el), "%s.element" % tid)
		assert_eq(str(t.tier_mode), str(spec.mode), "%s.tier_mode" % tid)
		if spec.ft == null:
			assert_true(t.fixed_tier == null, "%s.fixed_tier == null" % tid)
		else:
			assert_eq(int(t.fixed_tier), int(spec.ft), "%s.fixed_tier" % tid)
		assert_eq(bool(t.market_shelved), bool(spec.shelved), "%s.market_shelved" % tid)
		assert_eq(int(t.min_level), int(spec.ml), "%s.min_level" % tid)
		assert_eq(bool(t.requires_pattern), bool(spec.pat), "%s.requires_pattern" % tid)
		assert_eq(int(t.difficulty), int(spec.diff), "%s.difficulty" % tid)
		assert_eq(int(t.yield_base), int(spec.yb), "%s.yield_base" % tid)
		assert_eq(bool(t.allow_bonus_yield), bool(spec.ab), "%s.allow_bonus_yield" % tid)
		assert_eq(int(t.base_value), int(spec.bv), "%s.base_value" % tid)
		if spec.xp == null:
			assert_true(t.xp_override == null, "%s.xp_override == null" % tid)
		else:
			assert_eq(int(t.xp_override), int(spec.xp), "%s.xp_override" % tid)

	# Breakthrough locked contract preservation (CultivationRules.talisman_value)
	assert_near(CultivationRules.talisman_value(gd), 0.05, 1e-9, "pha_canh tau == 0.05")
	assert_false(bool(by_id["pha_canh"].market_shelved), "pha_canh is unshelved")


func test_ac1_formula_j_bounds_quantized_buy_vs_draw_and_art_ward_lint() -> void:
	var gd := game_data()
	var ct: Dictionary = gd.file("crafting_talismans")
	var eco: Dictionary = gd.file("economy")
	var ce: Dictionary = gd.file("combat_engine")
	var v_mat: Array = ct.V_mat_talisman
	var scales: Array = ct.talisman_value_scale
	var ink_frac: float = float(ct.ink_frac)
	var min_ink_mult: float = float(ct.min_ink_mult)
	var bm_raw: float = float(eco.shop.bm_raw)
	var sr_fin: float = float(eco.shop.sr_fin)
	var sr_city: float = 0.792
	var kappa_equiv: float = float(ct.talisman_equiv_cost_share)
	var qi_units: float = float(ce.K.qi_units)

	assert_near(bm_raw, 1.10, 1e-9, "bm_raw == 1.10")
	assert_near(sr_fin, 0.60, 1e-9, "sr_fin == 0.60")
	assert_near(qi_units, 26.0, 1e-9, "qi_units == 26")

	# Formula J across all 12 starter templates
	var by_id := {}
	for t in ct.talismans:
		var tid: String = str(t.id)
		by_id[tid] = t
		var is_fixed: bool = str(t.tier_mode) == "fixed"
		var tiers: Array = [int(t.fixed_tier)] if is_fixed else [0, 1, 2, 3, 4]
		var yb: float = float(t.yield_base)
		var y_asym: float = yb + 2.5 if bool(t.allow_bonus_yield) else yb
		for tier in tiers:
			var uv: float = float(t.base_value) if is_fixed else floor(float(t.base_value) * float(scales[tier]) + 0.5)
			var vm: float = float(v_mat[tier])
			var ink_base: float = maxf(1.0, ceil(ink_frac * uv * yb - 1e-6))
			var ink_asym: float = maxf(1.0, ceil(ink_frac * uv * yb * min_ink_mult - 1e-6))
			var m_base: float = (sr_fin * uv * yb) / (bm_raw * vm + ink_base)
			var m_asym60: float = (sr_fin * uv * y_asym) / (bm_raw * vm + ink_asym)
			var m_asym792: float = (sr_city * uv * y_asym) / (bm_raw * vm + ink_asym)
			assert_true(m_base < 1.0, "%s T%d baseline Formula J %.5f < 1.0" % [tid, tier, m_base])
			if tid == "pha_canh":
				assert_true(m_asym60 <= 0.425, "pha_canh asymptote@0.60 %.5f <= 0.425" % m_asym60)
				assert_true(m_asym792 <= 0.561, "pha_canh asymptote@0.792 %.5f <= 0.561" % m_asym792)
			else:
				assert_true(m_asym60 < 2.0, "%s T%d asymptote@0.60 %.5f < 2.0" % [tid, tier, m_asym60])
				assert_true(m_asym792 < 2.5, "%s T%d asymptote@0.792 %.5f < 2.5" % [tid, tier, m_asym792])

	# Formula J for Phu Bao T2..T4 (ink_cut-exempt, no bonus yields)
	var pb: Dictionary = ct.phu_bao
	var pb_charges: float = float(pb.charges)
	var pb_ink_frac: float = float(ct.phu_bao_ink_frac)
	var pb_mat_mult: float = float(pb.mat_mult)
	for tier in [2, 3, 4]:
		var uv: float = floor(float(pb.base_value) * float(scales[tier]) + 0.5)
		var v_pb: float = float(v_mat[tier]) * pb_mat_mult
		var ink_pb: float = maxf(1.0, ceil(pb_ink_frac * uv * pb_charges - 1e-6))
		var m60: float = (sr_fin * uv * pb_charges) / (bm_raw * v_pb + ink_pb)
		var m792: float = (sr_city * uv * pb_charges) / (bm_raw * v_pb + ink_pb)
		assert_true(m60 <= 0.419, "Phu Bao T%d Formula J@0.60 %.5f <= 0.419" % [tier, m60])
		assert_true(m792 <= 0.553, "Phu Bao T%d Formula J@0.792 %.5f <= 0.553" % [tier, m792])

	# Quantized & nominal buy-vs-draw sanity for shelved fixed utilities (ps = 0.80)
	var xich_dong_v: float = float(gd.material("xich_dong").base_value)
	var han_ngoc_v: float = float(gd.material("han_ngoc").base_value)
	var huyen_hoang_v: float = float(gd.material("huyen_hoang_thach").base_value)
	var util_checks := [
		{"id": "than_hanh", "q_mat": 2.0 * xich_dong_v, "exp_q": 58.75, "buy": 60.0},
		{"id": "an_than", "q_mat": han_ngoc_v + xich_dong_v, "exp_q": 62.708333, "buy": 63.0},
		{"id": "suc_dia", "q_mat": 5.0 * huyen_hoang_v, "exp_q": 305.833333, "buy": 322.5},
	]
	for u in util_checks:
		var t: Dictionary = by_id[str(u.id)]
		var bv: float = float(t.base_value)
		var yb: float = float(t.yield_base)
		var vm_nom: float = float(v_mat[int(t.fixed_tier)])
		var ink_b: float = maxf(1.0, ceil(ink_frac * bv * yb - 1e-6))
		var dc_nom: float = (bm_raw * vm_nom + ink_b) / (yb * 0.80)
		var dc_q: float = (bm_raw * float(u.q_mat) + ink_b) / (yb * 0.80)
		assert_true(dc_nom <= 1.50 * bv + 1e-6, "%s nominal draw_cost(0.80)=%.2f <= %.1f" % [u.id, dc_nom, 1.50 * bv])
		assert_near(dc_q, float(u.exp_q), 0.05, "%s quantized draw_cost(0.80)" % u.id)
		assert_true(dc_q <= float(u.buy) + 1e-6, "%s quantized draw_cost(0.80)=%.2f <= %.1f" % [u.id, dc_q, float(u.buy)])

	# Talisman Art Lint (hoa_cau passes; mutated c_art = 2.71 fails cleanly)
	var hoa_art: Dictionary = by_id["hoa_cau"].art_spec
	assert_eq(lint_talisman_art(hoa_art, kappa_equiv), "", "hoa_cau passes Talisman Art Lint (2.60 <= 2.70)")
	var bad_hoa: Dictionary = hoa_art.duplicate(true)
	bad_hoa["c_art"] = 2.71
	assert_true(lint_talisman_art(bad_hoa, kappa_equiv) != "", "mutated hoa_cau c_art=2.71 at cd=3.0 fails lint cleanly")

	# Talisman Ward Lint (kim_cuong passes; mutated s_tal = 5.0 fails cleanly)
	var kc_art: Dictionary = by_id["kim_cuong"].art_spec
	assert_eq(lint_talisman_ward(kc_art, kappa_equiv, qi_units), "", "kim_cuong passes Talisman Ward Lint")
	assert_near(float(kc_art.s_tal) / qi_units, 0.1731, 0.0005, "kim_cuong sigma_equiv ~ 0.1731 <= 0.1905")
	assert_near(float(kc_art.s_tal) / (kappa_equiv * qi_units), 3.462, 0.005, "kim_cuong V_w/C_w ~ 3.462 <= 3.8125")
	var bad_kc: Dictionary = kc_art.duplicate(true)
	bad_kc["s_tal"] = 5.0
	assert_true(lint_talisman_ward(bad_kc, kappa_equiv, qi_units) != "", "mutated kim_cuong s_tal=5.0 fails lint cleanly")


func test_ac2_materials_continent11_supply_and_talisman_altar() -> void:
	var gd := game_data()
	var ct: Dictionary = gd.file("crafting_talismans")
	var mr: Dictionary = gd.file("map_resources")
	var uv: Dictionary = mr.unit_value

	# All 8 R2-R4 prerequisite materials present with valid rarity/element/value
	var prereq_ids := [
		{"id": "yeu_dan", "rarity": 2, "element": "", "val": 40},
		{"id": "han_ngoc", "rarity": 2, "element": "thuy", "val": 35},
		{"id": "xich_dong", "rarity": 2, "element": "hoa", "val": 30},
		{"id": "linh_moc_tam", "rarity": 3, "element": "moc", "val": 50},
		{"id": "huyen_hoang_thach", "rarity": 3, "element": "tho", "val": 60},
		{"id": "dia_hoa_tinh", "rarity": 3, "element": "hoa", "val": 80},
		{"id": "loi_kich_moc", "rarity": 4, "element": "moc", "val": 120},
		{"id": "tu_kim_sa", "rarity": 4, "element": "kim", "val": 180},
	]
	for spec in prereq_ids:
		var mid: String = str(spec.id)
		var m: Dictionary = gd.material(mid)
		assert_false(m.is_empty(), "%s exists in items_materials.json" % mid)
		assert_eq(int(m.rarity), int(spec.rarity), "%s rarity" % mid)
		assert_eq(str(m.element), str(spec.element), "%s element" % mid)
		assert_eq(int(m.base_value), int(spec.val), "%s base_value" % mid)
		assert_true(uv.has(mid), "%s in map_resources.unit_value" % mid)
		assert_eq(int(uv[mid]), int(spec.val), "%s unit_value matches base_value" % mid)

	# Edge case: linh_thach_khoang excluded from craft material groups; all 5 elements craftable across Tiers 0..4
	var g1: Dictionary = CraftEconomy._group(gd, 1)
	assert_false(Array(g1.goods).has("linh_thach_khoang"), "linh_thach_khoang excluded from structural substrate eligibility")
	var min_rarity: Array = ct.min_rarity
	for tier in min_rarity.size():
		var req_r: int = int(min_rarity[tier])
		var has_struct: bool = false
		for m in gd.materials():
			if str(m.id) == "linh_thach_khoang":
				continue
			if int(m.get("rarity", 1)) >= req_r:
				has_struct = true
				break
		assert_true(has_struct, "Tier %d has qualifying non-ore structural substrate (rarity >= %d)" % [tier, req_r])
		for el in ["kim", "moc", "thuy", "hoa", "tho"]:
			var has_elem_input: bool = false
			for m in gd.materials():
				if str(m.id) == "linh_thach_khoang":
					continue
				if str(m.get("element", "")) == el:
					has_elem_input = true
					break
			assert_true(has_elem_input, "Tier %d element %s has matching non-ore material substrate/catalyst" % [tier, el])

	# Continent 11 regional own-supply S_own > 0 for every one of the 8 R2-R4 materials
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var db: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(rng, "7")
	MapProduction.season(gd, db, true)
	var s_own := {}
	for reg in db.all("regions"):
		var pv: Dictionary = reg.get("production_value", {})
		for g in pv:
			s_own[str(g)] = float(s_own.get(str(g), 0.0)) + float(pv[g])
	for spec in prereq_ids:
		var mid: String = str(spec.id)
		assert_true(float(s_own.get(mid, 0.0)) > 0.0, "Continent 11 S_own > 0 for %s (got %.1f)" % [mid, float(s_own.get(mid, 0.0))])

	# map_works.json talisman_altar exact contract
	var ta: Dictionary = gd.file("map_works").works.get("talisman_altar", {})
	assert_false(ta.is_empty(), "talisman_altar registered in map_works.json")
	assert_eq(int(ta.layer), 1, "talisman_altar.layer == 1")
	assert_eq(str(ta.kind), "upkept", "talisman_altar.kind == upkept")
	assert_eq(str(ta.stat), "talisman_altar", "talisman_altar.stat == talisman_altar")
	assert_near(float(ta.per_level), 1.0, 1e-9, "talisman_altar.per_level == 1.0")
	assert_eq(int(ta.cost_lt), 800, "talisman_altar.cost_lt == 800")
	assert_near(float(ta.cost_growth), 2.4, 1e-9, "talisman_altar.cost_growth == 2.4")
	assert_eq(int(ta.materials_per_level), 1, "talisman_altar.materials_per_level == 1")
	assert_eq(int(ta.rarity_min), 2, "talisman_altar.rarity_min == 2")
	assert_eq(Array(ta.material_elements), ["thuy", "moc"], "talisman_altar.material_elements")
	assert_eq(int(ta.seasons_per_level), 0, "talisman_altar.seasons_per_level == 0")
	assert_eq(int(ta.upkeep), 12, "talisman_altar.upkeep == 12")
	assert_eq(int(ta.fade_seasons), 2, "talisman_altar.fade_seasons == 2")


func test_ac2_item_factory_talisman_pattern_phu_bao_and_stack_keys() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var market := Market.new(gd, db, items)
	var c := TestFixtures.character({"hoa": 60})
	c.id = "p_tl_items"

	# Normal tiered talisman stacks + canonical 8-key stack_key & merging
	var h1: Dictionary = items.talisman("hoa_cau", 3, 2, "mkt_a", false, false)
	var h2: Dictionary = items.talisman("hoa_cau", 2, 2, "mkt_a", false, false)
	var h_diff_mkt: Dictionary = items.talisman("hoa_cau", 1, 2, "mkt_b", false, false)
	var h_bound: Dictionary = items.talisman("hoa_cau", 1, 2, "mkt_a", true, false)
	h1["owner_id"] = c.id
	h2["owner_id"] = c.id
	h_diff_mkt["owner_id"] = c.id
	h_bound["owner_id"] = c.id

	assert_eq(int(h1.tier), 2, "hoa_cau T2 tier == 2")
	assert_eq(int(h1.quality), 0, "talisman quality == 0")
	assert_eq(items.value_of(h1), 140, "hoa_cau T2 value == 4 * 35 == 140")
	assert_eq(ItemRarity.of(gd, h1), 3, "normal T2 talisman rarity == 3")
	assert_eq(ItemFactory.stack_key(h1), ItemFactory.stack_key(h2), "matching hoa_cau stacks share identical stack_key")
	assert_true(ItemFactory.can_stack(h1, h2), "matching hoa_cau stacks can_stack")
	assert_true(ItemFactory.stack_key(h1) != ItemFactory.stack_key(h_diff_mkt), "different origin_market -> distinct stack_key")
	assert_true(ItemFactory.stack_key(h1) != ItemFactory.stack_key(h_bound), "different bound -> distinct stack_key")

	var id_h1: String = market.add_or_merge(c, h1)
	var id_h2: String = market.add_or_merge(c, h2)
	var id_hm: String = market.add_or_merge(c, h_diff_mkt)
	var id_hb: String = market.add_or_merge(c, h_bound)
	assert_eq(id_h1, id_h2, "matching normal talisman stacks merge in Market.add_or_merge")
	assert_eq(int(db.get_record("items", id_h1).qty), 5, "merged qty == 5")
	assert_true(id_h1 != id_hm and id_h1 != id_hb, "distinct origin_market or bound do not merge")

	# Fixed-tier talisman defaults to authored fixed_tier
	var pc: Dictionary = items.talisman("pha_canh", 1)
	assert_eq(int(pc.tier), 2, "pha_canh fixed_tier == 2")
	assert_eq(items.value_of(pc), 300, "pha_canh value == 300")
	assert_eq(ItemRarity.of(gd, pc), 3, "pha_canh T2 rarity == 3")

	# Non-stacking talisman_pattern (qty == 1, rarity in [2..6], Phu Bao rarity = tier + 2)
	var pat_sd: Dictionary = items.talisman_pattern("suc_dia", 2, false, {"owner_id": c.id})
	assert_eq(str(pat_sd.kind), "talisman_pattern", "kind == talisman_pattern")
	assert_eq(str(pat_sd.template_id), "suc_dia", "template_id == suc_dia")
	assert_eq(int(pat_sd.tier_hint), 2, "tier_hint == 2")
	assert_false(bool(pat_sd.is_phu_bao_pattern), "not phu_bao pattern")
	assert_eq(int(pat_sd.qty), 1, "talisman_pattern enforces qty == 1")
	assert_eq(int(pat_sd.rarity), 3, "suc_dia pattern rarity == 3")
	assert_eq(items.value_of(pat_sd), 600, "rarity 3 standard pattern value == 600")
	assert_eq(ItemRarity.of(gd, pat_sd), 3, "ItemRarity.of(pat_sd) == 3")
	assert_true(ItemFactory.stack_key(pat_sd).is_empty(), "talisman_pattern has no mergeable stack_key")
	assert_true(items.describe(pat_sd).contains("Phù Lục Đồ"), "describe(talisman_pattern)")

	# Clamp edge cases on standard pattern rarity
	var pat_lo: Dictionary = items.talisman_pattern("suc_dia", 0, false, {"rarity": 1})
	var pat_hi: Dictionary = items.talisman_pattern("suc_dia", 4, false, {"rarity": 99})
	assert_eq(int(pat_lo.rarity), 2, "talisman_pattern rarity clamps low to 2")
	assert_eq(int(pat_hi.rarity), 6, "talisman_pattern rarity clamps high to 6")

	# Phu Bao patterns T2..T4: rarity = tier + 2 (4, 5, 6), values 2400 / 6000 / 12000
	var pb_pat_expected := {2: [4, 2400], 3: [5, 6000], 4: [6, 12000]}
	for t in [2, 3, 4]:
		var pbp: Dictionary = items.talisman_pattern("phu_bao_t%d" % t, t, true)
		assert_true(bool(pbp.is_phu_bao_pattern), "T%d is_phu_bao_pattern" % t)
		assert_eq(int(pbp.qty), 1, "T%d Phu Bao pattern qty == 1" % t)
		assert_eq(int(pbp.rarity), int(pb_pat_expected[t][0]), "T%d Phu Bao pattern rarity == tier + 2" % t)
		assert_eq(ItemRarity.of(gd, pbp), int(pb_pat_expected[t][0]), "ItemRarity.of(Phu Bao pattern T%d)" % t)
		assert_eq(items.value_of(pbp), int(pb_pat_expected[t][1]), "T%d Phu Bao pattern value" % t)

	# Non-merging is_phu_bao: true instances
	var pb1: Dictionary = items.phu_bao(2, "fire_sword", "hoa", 18, c.id, {"owner_id": c.id, "origin_market": "mkt_a"})
	var pb2: Dictionary = items.phu_bao(2, "fire_sword", "hoa", 18, c.id, {"owner_id": c.id, "origin_market": "mkt_a"})
	assert_eq(str(pb1.kind), "talisman", "Phu Bao kind == talisman")
	assert_true(bool(pb1.is_phu_bao), "is_phu_bao == true")
	assert_eq(int(pb1.rarity), 4, "T2 Phu Bao rarity == tier + 2 == 4")
	assert_eq(ItemRarity.of(gd, pb1), 4, "ItemRarity.of(T2 Phu Bao) == 4")
	assert_eq(int(pb1.charges), 3, "charges == 3")
	assert_eq(int(pb1.max_charges), 3, "max_charges == 3")
	assert_eq(str(pb1.sealed_art_id), "fire_sword", "sealed_art_id")
	assert_eq(str(pb1.sealed_element), "hoa", "sealed_element")
	assert_eq(int(pb1.sealed_l4_pts), 18, "sealed_l4_pts")
	assert_eq(str(pb1.maker_id), c.id, "maker_id")
	assert_true(bool(pb1.blind_auto_arm), "blind_auto_arm defaults true")
	assert_eq(items.value_of(pb1), 6300, "T2 Phu Bao full value == 6300")
	pb1["charges"] = 2
	assert_eq(items.value_of(pb1), 4200, "T2 Phu Bao 2/3 charge value == 4200 (AC-TL-13)")
	pb1["charges"] = 3
	assert_true(items.describe(pb1).contains("Phù Bảo T2, 3/3"), "describe(phu_bao)")

	# Two identical is_phu_bao instances NEVER share a mergeable stack_key or merge in Market.add_or_merge
	assert_true(ItemFactory.stack_key(pb1).is_empty(), "pb1 has empty (non-mergeable) stack_key")
	assert_true(ItemFactory.stack_key(pb2).is_empty(), "pb2 has empty (non-mergeable) stack_key")
	assert_false(ItemFactory.can_stack(pb1, pb2), "two identical Phu Bao never can_stack")
	var id_pb1: String = market.add_or_merge(c, pb1)
	var id_pb2: String = market.add_or_merge(c, pb2)
	assert_true(id_pb1 != id_pb2, "two identical Phu Bao stay distinct records in WorldDB")

	# T3 & T4 Phu Bao rarity & full values
	var pb3: Dictionary = items.phu_bao(3, "thunder_lance", "loi")
	var pb4: Dictionary = items.phu_bao(4, "void_blade", "kim")
	assert_eq(ItemRarity.of(gd, pb3), 5, "T3 Phu Bao rarity == 5")
	assert_eq(items.value_of(pb3), 36000, "T3 Phu Bao full value == 36000")
	assert_eq(ItemRarity.of(gd, pb4), 6, "T4 Phu Bao rarity == 6")
	assert_eq(items.value_of(pb4), 216000, "T4 Phu Bao full value == 216000")


func test_ac3_five_modifier_keys_capability_13_and_stat_sheet_perf() -> void:
	var gd := _frozen_game_data()
	var labels: Dictionary = gd.file("character_stat_labels").labels
	var five_keys := [
		"talisman_power_pct",
		"talisman_keep_pct",
		"talisman_stock",
		"talisman_ink_pct",
		"talisman_success",
	]
	for k in five_keys:
		assert_true(labels.has(k), "character_stat_labels registers %s" % k)
		assert_false(bool(labels[k].get("fight_only", false)), "%s is not fight_only" % k)
		assert_true(gd.stat_precision(k) > 0.0, "%s has valid stat_precision > 0.0 (got %.4f)" % [k, gd.stat_precision(k)])

	# Capability #13 params
	var cap13: Dictionary = gd.capability(13)
	assert_false(cap13.is_empty(), "Capability #13 exists")
	assert_near(float(cap13.params.get("talisman_keep_pct", 0.0)), 30.0, 1e-9, "Capability #13 grants +30 talisman_keep_pct")

	# Baseline character WITHOUT Capability #13 -> 0.0 talisman_keep_pct
	var c_plain := TestFixtures.character({"thuy": 60, "hoa": 50})
	var sh_plain: StatSheet = StatSheet.build(c_plain, gd, null, null)
	assert_near(sh_plain.total("talisman_keep_pct"), 0.0, 1e-9, "baseline without Capability #13 has 0.0 talisman_keep_pct")

	# Character WITH Capability #13 + sect talisman_hall + mock modifiers for all 5 keys
	var db := WorldDB.new()
	var hq_id: String = db.add("places", {"name": "Phù Đạo Tông", "kind": "great_seat"})
	var sect_id: String = db.add("sects", {"name": "Phù Đạo Tông", "hq_place_id": hq_id, "halls": {"talisman_hall": 2}})
	var c := TestFixtures.character({"thuy": 60, "hoa": 50})
	c.id = "p_cap13"
	c.sect_id = sect_id
	c.location_id = hq_id
	c.grant_capability(13)

	var sh: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh.total("talisman_keep_pct"), 30.0, 1e-9, "Capability #13 adds +30.0 talisman_keep_pct")
	var keep_bd: Breakdown = sh.explain("talisman_keep_pct")
	assert_near(keep_bd.total, 30.0, 1e-9, "Breakdown total == 30.0")
	var keep_steps: Array = keep_bd.to_dict().steps
	assert_true(keep_steps.any(func(s): return str(s.label).contains("Phù Lục Bất Tận") and absf(float(s.value) - 30.0) < 1e-6),
		"Breakdown contains itemized Capability #13 line: %s" % str(keep_steps))

	# talisman_hall feeds talisman_success in Phase 6 (+3 * 2 = +6), and signed values stay unclamped
	assert_near(sh.total("talisman_success"), 6.0, 1e-9, "talisman_hall L2 feeds +6.0 talisman_success")
	sh.add_mod("Mock curse", "talisman_success", -56.0)
	assert_near(sh.total("talisman_success"), -50.0, 1e-9, "talisman_success remains signed/unclamped (-50.0)")

	# Negative & positive talisman_ink_pct round-trip with exact precision without clamping
	sh.add_mod("Ink discount", "talisman_ink_pct", -12.25)
	assert_near(sh.total("talisman_ink_pct"), -12.25, 1e-9, "negative talisman_ink_pct round-trips exactly")
	sh.add_mod("Ink penalty", "talisman_ink_pct", 52.25)
	assert_near(sh.total("talisman_ink_pct"), 40.0, 1e-9, "positive talisman_ink_pct round-trips without clamping")

	# talisman_power_pct & talisman_stock aggregate cleanly
	sh.add_mod("Mock power", "talisman_power_pct", 45.25)
	sh.add_mod("Mock stock", "talisman_stock", 2.0)
	assert_near(sh.total("talisman_power_pct"), 45.25, 1e-9, "talisman_power_pct aggregates with 0.01 grid")
	assert_near(sh.total("talisman_stock"), 2.0, 1e-9, "talisman_stock aggregates on integer grid")

	# Frozen GameData remained untouched
	assert_true(gd.is_frozen(), "GameData remains frozen after StatSheet.build")

	# Performance guardrail: StatSheet.build() < 0.5 ms average over 100 calls
	# Warm up once, then time 100 builds
	var _warm: StatSheet = StatSheet.build(c, gd, db, null)
	var t0: int = Time.get_ticks_usec()
	for _i in 100:
		var _s: StatSheet = StatSheet.build(c, gd, db, null)
	var avg_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / 100.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(avg_ms < 0.5, "StatSheet.build() average %.4f ms < 0.5 ms over 100 calls" % avg_ms)
