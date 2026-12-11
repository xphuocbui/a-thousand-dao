extends DaoTestSuite
## Static companion & economy data-lint gate for M1 Spirit Beasts Story 001 (m1-sb-001).
## Spec: design/gdd/spirit-beasts.md (Rules 1, 4, 6, 8, 9, 11; Formulas F1-F6; Appendix A; AC-SB-24a)
## & ADR-0012 (Data-Driven Config & Worker Snapshot Contract) & ADR-0001 (Combat Engine in Godot).


static var _frozen_gd_cache: GameData = null


static func _frozen_gd() -> GameData:
	if _frozen_gd_cache == null:
		_frozen_gd_cache = GameData.load_from("res://assets/data")
		_frozen_gd_cache.freeze()
	return _frozen_gd_cache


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


## Infers canonical beast family_id from an authored beast's tags using creatures_linh_thu.json v2 order.
static func infer_beast_family(beasts_cfg: Dictionary, tags: Array) -> String:
	var families: Dictionary = beasts_cfg.get("beast_families", {})
	var order: Array = Array(beasts_cfg.get("family_inference_order", families.keys()))
	for fid in order:
		var fkey: String = str(fid)
		var fdef: Dictionary = families.get(fkey, {})
		var match_tags: Array = Array(fdef.get("match_tags", []))
		for mt in match_tags:
			if tags.has(str(mt)):
				return fkey
	return ""


## Resolves Hán-Việt element key -> combat dtype via combat_engine.json (metal/earth -> phys).
static func resolve_element_dtype(ce: Dictionary, hv_element: String) -> String:
	var scope_el: Dictionary = ce.get("CHARACTER_MODS", {}).get("scope_element", {})
	if not scope_el.has(hv_element):
		return ""
	var eng_el: String = str(scope_el[hv_element])
	if eng_el == "metal" or eng_el == "earth":
		return "phys"
	var elem_type: Dictionary = ce.get("ELEM_TYPE", {})
	return str(elem_type.get(eng_el, ""))


## Validates a single inline companion Effect record against combat_engine.json & AC-SB-24a.
## Returns an Array of error strings (empty when valid).
static func lint_companion_effect(eff: Dictionary, ce: Dictionary, label: String) -> Array:
	var errs: Array = []
	var events: Array = Array(ce.get("EVENTS", []))
	var actions_vocab: Array = Array(ce.get("ACTIONS", []))
	var mod_keys: Array = Array(ce.get("MOD_KEYS", []))
	var buff_vocab: Dictionary = ce.get("BUFF", {})
	var debuff_vocab: Dictionary = ce.get("DEBUFF", {})
	var status_vocab: Dictionary = ce.get("STATUS", {})

	var on_ev: String = str(eff.get("on", ""))
	if not events.has(on_ev):
		errs.append("%s: unknown event '%s'" % [label, on_ev])

	var do_list: Array = Array(eff.get("do", []))
	if do_list.is_empty():
		errs.append("%s: empty 'do' array" % label)

	for i in do_list.size():
		var act_v: Variant = do_list[i]
		if not (act_v is Dictionary):
			errs.append("%s.do[%d]: action is not a Dictionary" % [label, i])
			continue
		var act: Dictionary = act_v
		if act.has("cooldown"):
			errs.append("%s.do[%d]: forbidden action-level 'cooldown' inside 'do'" % [label, i])
		for verb in act:
			var vs: String = str(verb)
			if not actions_vocab.has(vs):
				errs.append("%s.do[%d]: unknown action verb '%s'" % [label, i, vs])
				continue
			var payload: Variant = act[verb]
			if payload is Dictionary:
				var pd: Dictionary = payload
				if pd.has("cooldown"):
					errs.append("%s.do[%d].%s: forbidden action-level 'cooldown' inside 'do'" % [label, i, vs])
				if str(pd.get("target", "")) == "companion" or str(pd.get("side", "")) == "companion":
					errs.append("%s.do[%d].%s: companion cannot be targeted by effect payload" % [label, i, vs])
				match vs:
					"stacks":
						var side: String = str(pd.get("side", ""))
						if side != "own" and side != "foe":
							errs.append("%s.do[%d].stacks: missing or invalid 'side' ('%s')" % [label, i, side])
						var el: String = str(pd.get("el", ""))
						var kind: String = str(pd.get("kind", "buff" if side == "own" else "debuff"))
						if kind == "buff":
							if not buff_vocab.has(el):
								errs.append("%s.do[%d].stacks: illegal BUFF.%s (AC-EF-66)" % [label, i, el])
						elif kind == "debuff":
							if not debuff_vocab.has(el):
								errs.append("%s.do[%d].stacks: illegal DEBUFF.%s (AC-EF-66)" % [label, i, el])
						else:
							errs.append("%s.do[%d].stacks: invalid kind '%s'" % [label, i, kind])
					"burn_qi":
						if str(pd.get("of", "")) != "qi_max":
							errs.append("%s.do[%d].burn_qi: must specify 'of': 'qi_max' (AC-EF-87)" % [label, i])
						if pd.has("cap") or pd.has("max"):
							errs.append("%s.do[%d].burn_qi: forbidden internal cap (AC-EF-87)" % [label, i])
					"shield":
						if not (pd.has("body") or pd.has("refill")):
							errs.append("%s.do[%d].shield: must specify 'body' or 'refill'" % [label, i])
					"status":
						var sid: String = str(pd.get("id", ""))
						if not status_vocab.has(sid):
							errs.append("%s.do[%d].status: unknown status '%s'" % [label, i, sid])
					"mod":
						var reserved_mod_meta := ["for", "stack", "kind", "tags", "element", "dtype", "art_id", "group", "status"]
						for mk in pd:
							var mks: String = str(mk)
							if not (mks in reserved_mod_meta) and not mod_keys.has(mks):
								errs.append("%s.do[%d].mod: unknown MOD_KEYS token '%s'" % [label, i, mks])
					"heal":
						if str(pd.get("target", "")) == "companion" or str(pd.get("side", "")) == "companion":
							errs.append("%s.do[%d].heal: heal payload must never target companion" % [label, i])
	return errs


## Returns the set of breakthrough main herb IDs from items_recipes.json (excluded from companion inputs).
static func _breakthrough_main_herb_set(gd: GameData) -> Dictionary:
	var out := {}
	var recipes: Array = Array(gd.file("items_recipes").get("recipes", []))
	for r in recipes:
		var rd: Dictionary = r
		if str(rd.get("pill_tag", "")) != "" or bool(rd.get("breakthrough", false)):
			var main_h: String = str(rd.get("main_herb", ""))
			if main_h != "":
				out[main_h] = true
			for ing in Array(rd.get("herbs", [])):
				if ing is Dictionary and bool((ing as Dictionary).get("main", false)):
					var hid: String = str((ing as Dictionary).get("id", (ing as Dictionary).get("herb", "")))
					if hid != "":
						out[hid] = true
	# Also include canonical breakthrough main herbs by rarity/recipe use (hoang_tinh_sam, kim_tuy_qua, anh_tam_lien, hoa_than_qua)
	for hid in ["hoang_tinh_sam", "kim_tuy_qua", "anh_tam_lien", "hoa_than_qua"]:
		out[hid] = true
	return out


func test_ac1_spirit_beast_v2_and_insect_catalogue_schemas() -> void:
	var gd := _frozen_gd()
	assert_true(gd.registry.errors.is_empty(), "DataRegistry loaded cleanly: %s" % str(gd.registry.errors))
	assert_true(gd.is_frozen(), "GameData frozen")
	assert_true(gd.registry.is_frozen(), "DataRegistry frozen")

	var touched := [
		"creatures_linh_thu",
		"creatures_linh_trung",
		"items_materials",
		"map_resources",
		"items_rarity",
		"map_works",
		"dao_do_capabilities",
		"events_budgets",
		"character_stat_labels",
		"ui_windows",
		"traits",
	]
	for stem in touched:
		var d: Dictionary = gd.file(stem)
		assert_false(d.is_empty(), "%s loaded" % stem)
		assert_eq(DataRegistry.validate_json_value(d, stem), "", "%s is pure JSON" % stem)
		var ro_errs := PackedStringArray()
		_assert_all_read_only(d, stem, ro_errs)
		assert_true(ro_errs.is_empty(), "%s recursively read-only: %s" % [stem, str(ro_errs)])

	# --- creatures_linh_thu.json v2 ---
	var bt: Dictionary = gd.file("creatures_linh_thu")
	assert_eq(int(bt.schema_version), 2, "creatures_linh_thu schema_version == 2")
	assert_eq(str(bt.skill), "ngu_thu", "skill == ngu_thu")
	assert_false(bt.has("feed_lt_by_realm"), "retired v1 key feed_lt_by_realm removed")
	assert_false(bt.has("power_share"), "retired v1 key power_share removed")
	assert_false(bt.has("xp_per_year_fed"), "retired v1 key xp_per_year_fed removed")

	assert_eq(_int_array(bt.feed_lt_by_season), [2, 10, 75, 500, 3750], "feed_lt_by_season")
	assert_near(float(bt.beast_base_share), 0.35, 1e-9, "beast_base_share")
	var loy: Dictionary = bt.loyalty
	assert_eq(int(loy.start), 80, "loyalty.start")
	assert_eq(int(loy.max), 100, "loyalty.max")
	assert_eq(int(loy.fed_gain), 2, "loyalty.fed_gain")
	assert_eq(int(loy.unfed_loss), 8, "loyalty.unfed_loss")
	assert_near(float(bt.xp_per_season_fed), 3.0, 1e-9, "xp_per_season_fed")
	assert_near(float(bt.xp_per_hatch_beast), 60.0, 1e-9, "xp_per_hatch_beast")
	assert_eq(_int_array(bt.xp_per_advance), [0, 80, 160, 320, 600], "xp_per_advance")
	assert_near(float(bt.stage_req), 100.0, 1e-9, "stage_req")
	assert_eq(int(bt.max_stage), 3, "max_stage")
	assert_near(float(bt.beast_base_tu_vi), 10.0, 1e-9, "beast_base_tu_vi")
	assert_eq(_int_array(bt.beast_lifespan), [150, 260, 650, 1400, 3000], "beast_lifespan")
	assert_near(float(bt.feed_cut_asym), 0.45, 1e-9, "feed_cut_asym")
	assert_near(float(bt.feed_cut_half), 0.45, 1e-9, "feed_cut_half")
	assert_near(float(bt.cross_realm_feed_mult), 2.0, 1e-9, "cross_realm_feed_mult")
	assert_near(float(bt.adv_fuel_frac), 0.35, 1e-9, "adv_fuel_frac")
	assert_eq(_float_array(bt.adv_base), [0.0, 0.55, 0.45, 0.35, 0.25], "adv_base")
	assert_eq(_int_array(bt.v_core), [0, 80, 240, 800, 2800], "v_core")
	assert_eq(_int_array(bt.min_rarity), [0, 2, 3, 4, 5], "min_rarity")
	var bi: Dictionary = bt.base_injure
	assert_near(float(bi.narrow_win), 0.25, 1e-9, "base_injure.narrow_win")
	assert_near(float(bi.draw_time), 0.35, 1e-9, "base_injure.draw_time")
	assert_near(float(bi.flee), 0.50, 1e-9, "base_injure.flee")
	assert_near(float(bi.loss), 0.75, 1e-9, "base_injure.loss")

	var fams: Dictionary = bt.beast_families
	var expected_fams := [
		"crane_raptor",
		"spirit_bird",
		"wolf_hound",
		"spirit_steed",
		"sable_marten",
		"lynx_tiger",
		"cattle_turtle",
		"seal_aquatic",
	]
	assert_eq(fams.size(), 8, "exactly 8 canonical beast_families")
	for fid in expected_fams:
		assert_true(fams.has(fid), "beast family %s exists" % fid)
		assert_true((fams[fid] as Dictionary).is_read_only(), "frozen nested family %s is read-only" % fid)

	# --- creatures_linh_trung.json v1 ---
	var lt: Dictionary = gd.file("creatures_linh_trung")
	assert_eq(int(lt.schema_version), 1, "creatures_linh_trung schema_version == 1")
	assert_eq(_float_array(lt.unit_load), [0.25, 0.5, 1.0, 2.0, 4.0], "unit_load")
	assert_eq(_int_array(lt.n_ref), [50, 120, 300, 750, 1800], "n_ref")
	assert_eq(_int_array(lt.n_deploy_min), [5, 12, 30, 75, 180], "n_deploy_min")
	assert_eq(_int_array(lt.feed_per_ref), [3, 15, 110, 750, 5500], "feed_per_ref")
	assert_eq(_int_array(lt.diet_val_per_ref), [12, 48, 190, 760, 3000], "diet_val_per_ref")
	assert_eq(_int_array(lt.evolve_min_count), [100, 250, 600, 1500], "evolve_min_count")
	assert_eq(_int_array(lt.v_evolve), [0, 100, 320, 1100, 3800], "v_evolve")
	assert_eq(_int_array(lt.min_rarity), [0, 2, 3, 4, 5], "insect min_rarity")
	assert_eq(_float_array(lt.evolve_base), [0.0, 0.65, 0.55, 0.45, 0.35], "evolve_base")
	assert_near(float(lt.g_breed_base), 0.16, 1e-9, "g_breed_base")
	assert_near(float(lt.c_swarm_base), 0.45, 1e-9, "c_swarm_base")
	assert_near(float(lt.s_n_exp), 0.35, 1e-9, "s_n_exp")
	assert_near(float(lt.swarm_budget_per_level), 0.12, 1e-9, "swarm_budget_per_level")
	assert_near(float(lt.cross_realm_load_mult), 3.0, 1e-9, "cross_realm_load_mult")
	assert_near(float(lt.sovereign_load_mult), 0.85, 1e-9, "sovereign_load_mult")
	assert_near(float(lt.stone_substitute_mult), 3.5, 1e-9, "stone_substitute_mult == 3.5")
	assert_near(float(lt.evolve_fuel_frac), 0.40, 1e-9, "evolve_fuel_frac")
	assert_near(float(lt.devour_ratio), 0.80, 1e-9, "devour_ratio")
	assert_eq(int(lt.devour_survivor_floor), 10, "devour_survivor_floor")
	var bl: Dictionary = lt.base_loss
	assert_near(float(bl.narrow_win), 0.08, 1e-9, "base_loss.narrow_win")
	assert_near(float(bl.draw_time), 0.12, 1e-9, "base_loss.draw_time")
	assert_near(float(bl.flee), 0.20, 1e-9, "base_loss.flee")
	assert_near(float(bl.loss), 0.30, 1e-9, "base_loss.loss")

	var species: Dictionary = lt.species
	var expected_species := [
		"thiet_khai",
		"han_tam",
		"huyet_sat",
		"xich_diem",
		"loi_cham",
		"thon_linh",
		"bich_doc",
		"u_anh",
	]
	assert_eq(species.size(), 8, "exactly 8 original insect species")
	for sid in expected_species:
		assert_true(species.has(sid), "insect species %s exists" % sid)
		assert_true((species[sid] as Dictionary).is_read_only(), "frozen nested species %s is read-only" % sid)


func test_ac2_materials_map_resources_works_capabilities_budgets_traits_and_ui() -> void:
	var gd := _frozen_gd()

	# --- items_materials.json & map_resources.json ---
	var mats: Array = gd.materials()
	var by_id := {}
	for m in mats:
		var mid: String = str(m.id)
		assert_false(by_id.has(mid), "no duplicate material id: %s" % mid)
		by_id[mid] = m
		assert_true(str(m.get("resource_kind", "")) in ["ore", "beast", "special"], "%s has valid resource_kind" % mid)
		assert_true(m.has("weight") and DataRegistry.is_json_int(m.weight) and int(m.weight) >= 1, "%s has positive integer weight" % mid)

	var mr: Dictionary = gd.file("map_resources")
	var uv: Dictionary = mr.unit_value
	var rk: Dictionary = mr.resource_kind
	var sp: Dictionary = mr.site_split

	var expected_r3_r4 := [
		{"id": "yeu_dan_kim", "rarity": 3, "val": 160, "rk": "beast", "el": "", "weight": 1},
		{"id": "yeu_hon_tinh", "rarity": 4, "val": 180, "rk": "beast", "el": "", "weight": 1},
		{"id": "huyen_bang_tinh", "rarity": 4, "val": 200, "rk": "special", "el": "thuy", "weight": 2},
		{"id": "thien_hoa_tinh", "rarity": 4, "val": 220, "rk": "special", "el": "hoa", "weight": 1},
		{"id": "hau_tho_tinh", "rarity": 4, "val": 190, "rk": "ore", "el": "tho", "weight": 5},
	]
	for spec in expected_r3_r4:
		var mid: String = str(spec.id)
		assert_true(by_id.has(mid), "%s present in items_materials.json" % mid)
		var row: Dictionary = by_id[mid]
		assert_eq(int(row.rarity), int(spec.rarity), "%s rarity" % mid)
		assert_eq(int(row.base_value), int(spec.val), "%s base_value" % mid)
		assert_eq(str(row.resource_kind), str(spec.rk), "%s resource_kind" % mid)
		assert_eq(str(row.element), str(spec.el), "%s element" % mid)
		assert_eq(int(row.weight), int(spec.weight), "%s integer cargo weight" % mid)
		assert_true(uv.has(mid), "%s in map_resources.unit_value" % mid)
		assert_eq(int(uv[mid]), int(spec.val), "%s unit_value matches base_value" % mid)
		assert_true(rk.has(mid), "%s in map_resources.resource_kind" % mid)
		assert_eq(str(rk[mid]), str(spec.rk), "%s map_resources.resource_kind matches" % mid)

	# Edge cases: ratified values & site_split preservation
	assert_eq(int(by_id["yeu_hon_tinh"].base_value), 180, "yeu_hon_tinh base_value == 180 (not 480)")
	assert_eq(int(uv["yeu_hon_tinh"]), 180, "yeu_hon_tinh unit_value == 180")
	assert_eq(int(by_id["thien_hoa_tinh"].base_value), 220, "thien_hoa_tinh ratified base_value == 220 (not 160)")
	assert_eq(int(uv["thien_hoa_tinh"]), 220, "thien_hoa_tinh ratified unit_value == 220")
	assert_eq(int(by_id["thien_hoa_tinh"].weight), 1, "thien_hoa_tinh ratified weight == 1")
	assert_true(Array(sp.get("linh_tuyen_thuy", [])).has("huyen_bang_tinh"), "site_split.linh_tuyen_thuy includes huyen_bang_tinh")
	assert_true(Array(sp.get("linh_tuyen_thuy", [])).has("thien_thuy_ngoc"), "site_split.linh_tuyen_thuy preserves m1-ar-001 thien_thuy_ngoc")
	assert_true(Array(sp.get("dia_hoa_tinh", [])).has("thien_hoa_tinh"), "site_split.dia_hoa_tinh includes thien_hoa_tinh")
	assert_true(Array(sp.get("huyen_hoang_thach", [])).has("hau_tho_tinh"), "site_split.huyen_hoang_thach includes hau_tho_tinh")

	# --- items_rarity.json ---
	var ir: Dictionary = gd.file("items_rarity")
	assert_eq(int(ir.kind_offset["beast_egg"]), 0, "items_rarity.kind_offset.beast_egg == 0")
	assert_eq(int(ir.kind_offset["insect_brood"]), 1, "items_rarity.kind_offset.insect_brood == 1")
	assert_eq(int(ir.kind_offset["artifact_blueprint"]), 2, "m1-ar-001 artifact_blueprint offset preserved")
	assert_eq(int(ir.kind_offset["talisman_pattern"]), 0, "m1-tl-001 talisman_pattern offset preserved")

	# --- map_works.json ---
	var works: Dictionary = gd.file("map_works").works
	assert_true(works.has("earth_fire_furnace"), "m1-ar-001 earth_fire_furnace preserved")
	assert_true(works.has("talisman_altar"), "m1-tl-001 talisman_altar preserved")
	var bp: Dictionary = works.get("beast_pen", {})
	assert_false(bp.is_empty(), "beast_pen registered in map_works.json")
	assert_eq(int(bp.layer), 1, "beast_pen.layer == 1")
	assert_eq(str(bp.kind), "upkept", "beast_pen.kind == upkept")
	assert_eq(int(bp.cost_lt), 250, "beast_pen.cost_lt == 250")
	assert_near(float(bp.cost_growth), 2.4, 1e-9, "beast_pen.cost_growth == 2.4")
	assert_eq(int(bp.upkeep), 4, "beast_pen.upkeep == 4")
	assert_eq(int(bp.fade_seasons), 4, "beast_pen.fade_seasons == 4")
	assert_eq(int(bp.seasons_per_level), 0, "beast_pen.seasons_per_level == 0")
	assert_eq(int(bp.materials_per_level), 1, "beast_pen.materials_per_level == 1")
	assert_eq(int(bp.rarity_min), 2, "beast_pen.rarity_min == 2")
	assert_eq(Array(bp.material_elements), ["moc"], "beast_pen.material_elements == ['moc']")
	assert_eq(Array(bp.material_resource_kinds), ["beast"], "beast_pen.material_resource_kinds == ['beast']")
	assert_false(Array(bp.material_elements).has("linh_thach_khoang"), "linh_thach_khoang absent from beast_pen elements")
	assert_false(Array(bp.material_resource_kinds).has("linh_thach_khoang"), "linh_thach_khoang absent from beast_pen resource_kinds")

	# --- dao_do_capabilities.json (#16, #17, and #13 preservation) ---
	var cap13: Dictionary = gd.capability(13)
	assert_near(float(cap13.params.get("talisman_keep_pct", 0.0)), 30.0, 1e-9, "m1-tl-001 Capability #13 preserved")
	var cap16: Dictionary = gd.capability(16)
	assert_eq(_int_array(cap16.get("mutually_exclusive_with", [])), [17], "Cap #16 mutually exclusive with #17")
	assert_eq(int(cap16.params.extra_beasts), 2, "Cap #16 extra_beasts == 2")
	assert_eq(int(cap16.params.loyalty_floor), 30, "Cap #16 loyalty_floor == 30")
	assert_eq(int(cap16.params.swarm_control_pct), 50, "Cap #16 swarm_control_pct == 50")
	assert_eq(int(cap16.params.extra_colony_slots), 1, "Cap #16 extra_colony_slots == 1")
	assert_near(float(cap16.params.closes_non_comp_dmg_more), -0.15, 1e-9, "Cap #16 closes_non_comp_dmg_more == -0.15")
	assert_eq(int(cap16.params.closes_art_cost_pct), 15, "Cap #16 closes_art_cost_pct == 15")

	var cap17: Dictionary = gd.capability(17)
	assert_eq(_int_array(cap17.get("mutually_exclusive_with", [])), [16], "Cap #17 mutually exclusive with #16")
	assert_near(float(cap17.params.share_mult), 2.0, 1e-9, "Cap #17 share_mult == 2.0")
	assert_near(float(cap17.params.natal_bonus_pct), 20.0, 1e-9, "Cap #17 natal_bonus_pct == 20.0")
	assert_eq(int(cap17.params.max_combat_companions), 1, "Cap #17 max_combat_companions == 1")
	assert_eq(int(cap17.params.bonus_slots), -1, "Cap #17 bonus_slots == -1")

	# --- events_budgets.json ---
	var eb: Dictionary = gd.file("events_budgets")
	assert_true(Array(eb.allowed_effect_types).has("beast_egg"), "events_budgets allowed_effect_types has beast_egg")
	assert_true(Array(eb.allowed_effect_types).has("insect_brood"), "events_budgets allowed_effect_types has insect_brood")
	assert_true(Array(eb.item_effect_types).has("beast_egg"), "events_budgets item_effect_types has beast_egg")
	assert_true(Array(eb.item_effect_types).has("insect_brood"), "events_budgets item_effect_types has insect_brood")
	assert_eq(int(eb.companion_drops_per_outcome_max), 1, "companion_drops_per_outcome_max == 1")
	var expected_realm_caps := {
		"luyen_khi": [2, 0],
		"truc_co": [3, 1],
		"ket_dan": [4, 2],
		"nguyen_anh": [5, 3],
		"hoa_than": [5, 4],
	}
	for rkey in expected_realm_caps:
		var pr: Dictionary = eb.per_realm[rkey]
		assert_eq(int(pr.beast_egg_rarity_max), int(expected_realm_caps[rkey][0]), "%s beast_egg_rarity_max" % rkey)
		assert_eq(int(pr.insect_brood_tier_max), int(expected_realm_caps[rkey][1]), "%s insect_brood_tier_max" % rkey)

	# --- character_stat_labels.json ---
	var labels: Dictionary = gd.file("character_stat_labels").labels
	assert_eq(str(labels["companion_health_pct"].name), "Companion Vitality / Endurance", "companion_health_pct relabeled")
	for k in ["companion_health_pct", "beast_slots", "swarm_control_pct", "bonus_slots", "taming_chance"]:
		assert_true(labels.has(k), "character_stat_labels registers %s" % k)
		assert_true(gd.stat_precision(k) > 0.0, "%s has valid precision > 0.0" % k)
	assert_near(gd.stat_precision("beast_slots"), 1.0, 1e-9, "beast_slots precision == 1")
	assert_near(gd.stat_precision("bonus_slots"), 1.0, 1e-9, "bonus_slots precision == 1")

	# --- ui_windows.json ---
	var uiw: Dictionary = gd.file("ui_windows")
	assert_near(float(uiw.widths.beasts), 0.62, 1e-9, "ui_windows.widths.beasts == 0.62")
	var ko: Array = uiw.inventory.kind_order
	var tal_i: int = -1
	var egg_i: int = -1
	var brood_i: int = -1
	var herb_i: int = -1
	for i in ko.size():
		var pair: Array = ko[i]
		match str(pair[0]):
			"talisman":
				tal_i = i
			"beast_egg":
				egg_i = i
				assert_eq(str(pair[1]), "Trứng Linh Thú", "beast_egg label")
			"insect_brood":
				brood_i = i
				assert_eq(str(pair[1]), "Trùng Noãn", "insect_brood label")
			"herb":
				herb_i = i
	assert_true(tal_i >= 0 and egg_i == tal_i + 1 and brood_i == egg_i + 1 and herb_i == brood_i + 1,
		"beast_egg and insect_brood placed cleanly between talisman and herb")

	# --- traits.json (beast_tamer opens craft:beasts) ---
	var traits_f: Dictionary = gd.file("traits")
	var found_bt: bool = false
	for cal in Array(traits_f.get("callings", [])):
		if str((cal as Dictionary).get("id", "")) == "beast_tamer":
			found_bt = true
			assert_true(Array((cal as Dictionary).get("opens", [])).has("craft:beasts"), "traits.beast_tamer.opens includes craft:beasts")
	assert_true(found_bt, "beast_tamer calling present in traits.json")
	assert_true(NpcTraits.opened_hooks(gd, {"id": "p_bt", "npc_traits": {"calling": "beast_tamer"}}).has("craft:beasts"),
		"NpcTraits.opened_hooks resolves craft:beasts for beast_tamer")
	assert_eq(NpcTraits.validate_catalogue(gd), [], "traits.json passes NpcTraits.validate_catalogue")


func test_ac3_static_companion_and_economy_data_lint_ac_sb_24a() -> void:
	var gd := _frozen_gd()

	var ce: Dictionary = gd.file("combat_engine")
	var effects_file: Dictionary = gd.file("combat_effects")
	var bt: Dictionary = gd.file("creatures_linh_thu")
	var lt: Dictionary = gd.file("creatures_linh_trung")
	var wh: Dictionary = gd.file("world_history")

	var scope_el: Dictionary = ce.CHARACTER_MODS.scope_element
	var dtypes_valid := {}
	for dt in ce.CHARACTER_MODS.scope_dtype.values():
		dtypes_valid[str(dt)] = true
	var buff_vocab: Dictionary = ce.BUFF
	var debuff_vocab: Dictionary = ce.DEBUFF

	# 1. Validate element_stack_map (AC-EF-66: no BUFF.ice, DEBUFF.water, BUFF/DEBUFF.light)
	var esm: Dictionary = bt.element_stack_map
	for eng_el in esm:
		var m: Dictionary = esm[eng_el]
		if m.buff != null:
			assert_true(buff_vocab.has(str(m.buff)), "element_stack_map[%s].buff '%s' in BUFF" % [eng_el, str(m.buff)])
		if m.debuff != null:
			assert_true(debuff_vocab.has(str(m.debuff)), "element_stack_map[%s].debuff '%s' in DEBUFF" % [eng_el, str(m.debuff)])
	assert_eq(esm["water"].buff, "water", "water maps to BUFF.water")
	assert_eq(esm["water"].debuff, "ice", "water maps to DEBUFF.ice")
	assert_eq(esm["ice"].buff, "water", "ice maps to BUFF.water")
	assert_eq(esm["ice"].debuff, "ice", "ice maps to DEBUFF.ice")
	assert_true(esm["light"].buff == null, "light has no BUFF.light")
	assert_eq(esm["light"].debuff, "fire", "light maps to DEBUFF.fire")

	# 2. Validate ALL 8 Beast Families (elements, dtypes, and every inline hook branch)
	var fams: Dictionary = bt.beast_families
	for fid in fams:
		var fdef: Dictionary = fams[fid]
		var def_el: String = str(fdef.default_element)
		var def_dt: String = str(fdef.default_dtype)
		assert_true(scope_el.has(def_el), "family %s default_element '%s' in scope_element" % [fid, def_el])
		assert_true(dtypes_valid.has(def_dt), "family %s default_dtype '%s' in DTYPES" % [fid, def_dt])
		var hooks_map: Dictionary = fdef.hooks
		assert_true(hooks_map.has("default"), "family %s defines default hook" % fid)
		for branch_k in hooks_map:
			var arr: Array = Array(hooks_map[branch_k])
			assert_false(arr.is_empty(), "family %s hook branch %s non-empty" % [fid, branch_k])
			for idx in arr.size():
				var errs: Array = lint_companion_effect(arr[idx], ce, "beast_family.%s.%s[%d]" % [fid, branch_k, idx])
				assert_eq(errs, [], "family hook lint clean: %s" % str(errs))

	# Explicit edge-case checks from QA Test Cases (Light spirit_bird, Ice wolf_hound, seal_aquatic)
	var light_sb: Array = Array(fams["spirit_bird"].hooks["quang"])
	assert_eq(light_sb.size(), 2, "Light spirit_bird splits into Effect A (DEBUFF.fire) + Effect B (2.0s heal)")
	assert_eq(str(light_sb[0].do[0].stacks.el), "fire", "Light spirit_bird Effect A uses DEBUFF.fire")
	assert_eq(str(light_sb[0].do[0].stacks.side), "foe", "Light spirit_bird Effect A side == foe")
	assert_near(float(light_sb[1].limit.cooldown), 2.0, 1e-9, "Light spirit_bird Effect B cooldown == 2.0 s on limit")
	assert_eq(str(light_sb[1].do[0].heal.of), "health_max", "Light spirit_bird Effect B heals of health_max")

	var seal_hooks: Array = Array(fams["seal_aquatic"].hooks["default"])
	assert_eq(str(seal_hooks[0].do[0].stacks.el), "water", "seal_aquatic uses BUFF.water")
	assert_eq(str(seal_hooks[0].do[1].stacks.el), "ice", "seal_aquatic uses DEBUFF.ice")
	assert_near(float(seal_hooks[1].limit.cooldown), 3.0, 1e-9, "seal_aquatic Effect B cooldown == 3.0 s on limit")

	var ice_wolf: Array = Array(fams["wolf_hound"].hooks["bang"])
	assert_eq(str(ice_wolf[0].do[0].stacks.el), "ice", "Ice wolf_hound uses DEBUFF.ice")
	assert_eq(str(ice_wolf[1].do[0].status.id), "slowed_time", "Ice wolf_hound uses STATUS.slowed_time")

	# 3. Validate ALL 8 Spirit Insect Species (elements, dtypes, inline hooks, diet allowlists, T1-T4 advancement)
	var bt_herbs: Dictionary = _breakthrough_main_herb_set(gd)
	var min_r_insect: Array = _int_array(lt.min_rarity)
	var species_map: Dictionary = lt.species
	var mat_offset: int = int(gd.file("items_rarity").kind_offset["material"])
	var herb_offset: int = int(gd.file("items_rarity").kind_offset["herb"])

	for sid in species_map:
		var sdef: Dictionary = species_map[sid]
		var sel: String = str(sdef.element)
		var sdt: String = str(sdef.dtype)
		assert_true(scope_el.has(sel), "species %s element '%s' in scope_element" % [sid, sel])
		assert_true(dtypes_valid.has(sdt), "species %s dtype '%s' in DTYPES" % [sid, sdt])
		var hooks_arr: Array = Array(sdef.hooks)
		assert_false(hooks_arr.is_empty(), "species %s has inline hooks" % sid)
		for idx in hooks_arr.size():
			var errs: Array = lint_companion_effect(hooks_arr[idx], ce, "insect.%s[%d]" % [sid, idx])
			assert_eq(errs, [], "species hook lint clean: %s" % str(errs))

		var diet: Dictionary = sdef.diet
		var diet_mats: Array = Array(diet.get("materials", []))
		var diet_herb_els: Array = Array(diet.get("herb_elements", []))
		assert_false(diet_mats.has("linh_thach_khoang"), "%s diet excludes linh_thach_khoang" % sid)
		for mid in diet_mats:
			assert_false(gd.material(str(mid)).is_empty(), "%s diet material '%s' exists" % [sid, str(mid)])

		# Verify >= 1 legal non-breakthrough evolution input at ItemRarity.of >= min_rarity[t] for T1..T4
		for t in range(1, 5):
			var req_r: int = int(min_r_insect[t])
			var has_legal: bool = false
			for mid in diet_mats:
				var m: Dictionary = gd.material(str(mid))
				if str(m.id) == "linh_thach_khoang":
					continue
				if int(m.rarity) + mat_offset >= req_r:
					has_legal = true
					break
			if not has_legal and not diet_herb_els.is_empty():
				for h in Array(gd.file("items_herbs").get("herbs", [])):
					var hd: Dictionary = h
					if bt_herbs.has(str(hd.id)):
						continue
					var h_els: Array = Array(hd.get("elements", [str(hd.get("element", ""))]))
					var matched_el: bool = false
					for de in diet_herb_els:
						if h_els.has(str(de)):
							matched_el = true
							break
					if matched_el and int(hd.rarity) + herb_offset >= req_r:
						has_legal = true
						break
			assert_true(has_legal, "insect %s T%d has >= 1 legal non-breakthrough evolution input (ItemRarity >= %d)" % [sid, t, req_r])

	# Explicit han_tam check: uses DEBUFF.ice, never DEBUFF.water
	assert_eq(str(species_map["han_tam"].hooks[0].do[0].stacks.el), "ice", "han_tam uses DEBUFF.ice")

	# 4. Validate ALL 44 authored beasts in world_history.json (36 bonded + 8 wild; family inference, dtype, FE-DT legal inputs)
	var authored_beasts: Array = Array(wh.get("beasts", []))
	assert_eq(authored_beasts.size(), 44, "world_history.json contains 44 authored beasts (36 bonded + 8 wild)")
	var expected_beast_families := {
		"tieu_loan": "spirit_bird",
		"que_tuoc": "spirit_bird",
		"mac_vu": "spirit_bird",
		"quy_thuoc": "spirit_bird",
		"ngoc_dieu": "sable_marten",
		"han_tich": "wolf_hound",
		"han_vu": "crane_raptor",
		"bat_phi": "crane_raptor",
		"thanh_dien": "crane_raptor",
		"tiem_anh": "lynx_tiger",
		"bat_phe": "wolf_hound",
		"dap_van": "spirit_steed",
		"hong_tong": "spirit_steed",
		"xich_quan": "spirit_bird",
		"tieu_vi": "spirit_bird",
		"ngu_cau": "spirit_bird",
		"ngan_ti": "sable_marten",
		"lao_hoang": "cattle_turtle",
		"lang_nhi": "seal_aquatic",
		"tiem_nhi": "seal_aquatic",
		"thuong_muc": "crane_raptor",
		# Sprint 2A D3 bonded Spirit Beasts (15)
		"van_tin_tuoc": "spirit_bird",
		"tuyet_truong_lang": "wolf_hound",
		"ngoc_ham_hac": "crane_raptor",
		"nhai_dien_ung": "crane_raptor",
		"nguyet_ly": "seal_aquatic",
		"ngan_lan_ngu": "seal_aquatic",
		"nam_hai_au": "spirit_bird",
		"thanh_man_dieu": "sable_marten",
		"thuy_lan_hac": "crane_raptor",
		"lam_vu_tuoc": "spirit_bird",
		"cuu_tieu_hac": "crane_raptor",
		"thanh_thao_cau": "spirit_steed",
		"truy_van_ky": "spirit_steed",
		"sa_diem_linh_mieu": "lynx_tiger",
		"suong_ngai_nga": "spirit_bird",
		# MP-31 wild authored Spirit Beasts (8)
		"bach_ho_vuong": "lynx_tiger",
		"han_suong_lang": "wolf_hound",
		"thanh_phong_bang": "crane_raptor",
		"xich_diem_loan": "spirit_bird",
		"huyen_bang_quy": "cattle_turtle",
		"thuong_hai_giao": "seal_aquatic",
		"loi_van_ky": "spirit_steed",
		"bich_lam_dieu": "sable_marten",
	}
	var var_const: Dictionary = bt.variant_constituents
	var min_r_beast: Array = _int_array(bt.min_rarity)

	for b in authored_beasts:
		var bd: Dictionary = b
		var bkey: String = str(bd.key)
		var btags: Array = Array(bd.get("tags", []))
		var inferred: String = infer_beast_family(bt, btags)
		assert_eq(inferred, str(expected_beast_families.get(bkey, "")), "authored beast %s maps to canonical family %s" % [bkey, str(expected_beast_families.get(bkey, ""))])
		var strikes: String = str(bd.get("combat", {}).get("strikes", ""))
		assert_true(scope_el.has(strikes), "authored beast %s strikes '%s' in scope_element" % [bkey, strikes])
		var dt: String = resolve_element_dtype(ce, strikes)
		assert_true(dtypes_valid.has(dt), "authored beast %s resolves valid dtype '%s'" % [bkey, dt])

		# Legal advancement elements: strikes (or variant constituents) + root base elements
		var allowed_els := {}
		if var_const.has(strikes):
			for cel in Array(var_const[strikes]):
				allowed_els[str(cel)] = true
		else:
			allowed_els[strikes] = true
		for rel in Dictionary(bd.get("root", {}).get("elements", {})).keys():
			allowed_els[str(rel)] = true

		# Verify FE..DT (target_r = 1..4): >= 1 beast catalyst AND >= 1 matching-element non-breakthrough structural input
		for target_r in range(1, 5):
			var req_r: int = int(min_r_beast[target_r])
			var has_catalyst: bool = false
			var has_struct: bool = false
			for m in gd.materials():
				var md: Dictionary = m
				if str(md.id) == "linh_thach_khoang":
					continue
				var ir_val: int = int(md.rarity) + mat_offset
				if ir_val < req_r:
					continue
				if str(md.resource_kind) == "beast":
					has_catalyst = true
					has_struct = true
				if allowed_els.has(str(md.element)):
					has_struct = true
			if not has_struct:
				for h in Array(gd.file("items_herbs").get("herbs", [])):
					var hd: Dictionary = h
					if bt_herbs.has(str(hd.id)):
						continue
					if int(hd.rarity) + herb_offset < req_r:
						continue
					var h_els: Array = Array(hd.get("elements", [str(hd.get("element", ""))]))
					for he in h_els:
						if allowed_els.has(str(he)):
							has_struct = true
							break
			assert_true(has_catalyst and has_struct, "authored beast %s target_r=%d has legal beast catalyst & structural input (ItemRarity >= %d)" % [bkey, target_r, req_r])

	# 5. Audit combat_effects.json: zero companion-filtered Effects target a companion with body/heal payloads
	var all_effs: Dictionary = effects_file.get("effects", {})
	for ename in all_effs:
		var ed: Dictionary = all_effs[ename]
		for rec in Array(ed.get("records", [])):
			if not (rec is Dictionary):
				continue
			var rd: Dictionary = rec
			var flt: Dictionary = rd.get("filter", {})
			if str(flt.get("kind", "")) == "companion":
				for act in Array(rd.get("do", [])):
					if not (act is Dictionary):
						continue
					var ad: Dictionary = act
					for verb in ad:
						var p: Variant = ad[verb]
						if p is Dictionary:
							var pd: Dictionary = p
							assert_true(str(pd.get("target", "")) != "companion" and str(pd.get("side", "")) != "companion",
								"combat_effects '%s' companion record must not target companion with %s" % [ename, str(verb)])

	# 6. Negative synthetic lint tests (proving AC-SB-24a linter catches every forbidden pattern)
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "ice", "n": 1, "for": 4, "side": "own", "kind": "buff"}}]}, ce, "bad_buff_ice").is_empty(),
		"lint rejects BUFF.ice")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "water", "n": 1, "for": 4, "side": "foe", "kind": "debuff"}}]}, ce, "bad_debuff_water").is_empty(),
		"lint rejects DEBUFF.water")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "light", "n": 1, "for": 4, "side": "foe", "kind": "debuff"}}]}, ce, "bad_debuff_light").is_empty(),
		"lint rejects DEBUFF.light")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"stacks": {"el": "fire", "n": 1, "for": 4, "kind": "debuff"}}]}, ce, "bad_missing_side").is_empty(),
		"lint rejects stacks missing side")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"heal": {"of": "health_max", "share": 0.01, "cooldown": 2.0}}]}, ce, "bad_action_cd").is_empty(),
		"lint rejects action-level cooldown inside do")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"burn_qi": {"share": 0.01}}]}, ce, "bad_burn_qi_of").is_empty(),
		"lint rejects burn_qi without of: qi_max")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"burn_qi": {"of": "qi_max", "share": 0.01, "cap": 50}}]}, ce, "bad_burn_qi_cap").is_empty(),
		"lint rejects burn_qi with internal cap")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"shield": {"share": 0.02}}]}, ce, "bad_shield_key").is_empty(),
		"lint rejects shield without body or refill")
	assert_false(lint_companion_effect({"on": "hit_landed", "limit": {"per_pulse": 1}, "do": [{"heal": {"of": "health_max", "share": 0.01, "target": "companion"}}]}, ce, "bad_comp_heal").is_empty(),
		"lint rejects companion-targeted heal")


func test_ac3_data_registry_load_validate_and_freeze_budget() -> void:
	var reg := DataRegistry.new()
	assert_true(reg.load_dir("res://assets/data"), "DataRegistry.load_dir succeeds")
	assert_true(reg.errors.is_empty(), "zero DataRegistry load errors: %s" % str(reg.errors))

	# Verify 0 bytes from assets/data/l10n/ entered _files (ADR-0012); top-level l10n_config.json SSOT is expected (m3-l10n-001).
	for k in reg.files():
		var ks: String = str(k)
		assert_false(ks.contains("l10n/"), "no assets/data/l10n/ overlay in DataRegistry._files: %s" % ks)
		assert_false(ks.contains("l10n") and ks != "l10n_config", "no unexpected l10n file in DataRegistry._files: %s" % ks)

	# Measure Story 001 companion/economy config validate_json_value() + recursive freeze() (< 5 ms)
	var sub_reg := DataRegistry.new()
	var subset := [
		"creatures_linh_thu",
		"creatures_linh_trung",
		"items_materials",
		"map_resources",
		"items_rarity",
		"map_works",
		"dao_do_capabilities",
		"events_budgets",
		"character_stat_labels",
		"ui_windows",
	]
	for stem in subset:
		sub_reg.set_file(stem, reg.get_file(stem).duplicate(true))
	var t0: int = Time.get_ticks_usec()
	var val_err: String = DataRegistry.validate_json_value(sub_reg.files(), "$")
	sub_reg.freeze()
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(val_err, "", "Story 001 config subset passes validate_json_value")
	assert_true(elapsed_ms < 5.0, "Story 001 validate + recursive freeze %.3f ms < 5.0 ms" % elapsed_ms)

	# Full registry freeze must also succeed cleanly
	var gd := GameData.new()
	gd.setup(reg)
	gd.freeze()
	assert_true(gd.is_frozen() and reg.is_frozen(), "full GameData & DataRegistry frozen cleanly")
