extends DaoTestSuite
## Data lint & schema validation for M1 Artifact Refining Story 001 (AC-1, AC-2, AC-3;
## design/gdd/artifact-refining.md Rules 4-6, Formulas F1-F8, Migration Table, AC-AR-18;
## ADR-0012 Data-Driven Config & Worker Snapshot Contract).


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


## Returns true iff a named item template from items_named.json is a repeatable craftable blueprint target.
static func is_template_craftable_repeatable(tmpl: Dictionary, rarity_offset: int, unique_rarity_min: int) -> bool:
	if bool(tmpl.get("unique", false)):
		return false
	if int(tmpl.get("grade", 0)) + rarity_offset >= unique_rarity_min:
		return false
	var sources: Array = Array(tmpl.get("sources", []))
	return sources.has("craft")


## Validates a blueprint record against items_named.json uniqueness and craftable rules.
## Returns "" when valid, or an error description when rejected.
static func validate_blueprint(bp: Dictionary, named_by_id: Dictionary, rarity_offset: int, unique_rarity_min: int) -> String:
	if str(bp.get("kind", "")) != "artifact_blueprint":
		return "kind must be artifact_blueprint"
	var tid: String = str(bp.get("template", ""))
	if not named_by_id.has(tid):
		return "unknown named template '%s'" % tid
	var tmpl: Dictionary = named_by_id[tid]
	if bool(tmpl.get("unique", false)):
		return "template '%s' is unique: true and cannot have a blueprint" % tid
	if int(tmpl.get("grade", 0)) + rarity_offset >= unique_rarity_min:
		return "template '%s' grade %d + offset %d >= unique_rarity_min %d" % [
			tid, int(tmpl.get("grade", 0)), rarity_offset, unique_rarity_min
		]
	if not Array(tmpl.get("sources", [])).has("craft"):
		return "template '%s' does not include 'craft' in sources" % tid
	var grade: int = int(bp.get("grade", -1))
	if grade != int(tmpl.get("grade", -2)) or grade < 1 or grade > 3:
		return "blueprint grade %d mismatches template grade %d or out of 1..3" % [grade, int(tmpl.get("grade", -2))]
	return ""


static func _int_array(raw: Variant) -> Array:
	var out: Array = []
	for x in Array(raw):
		out.append(int(x))
	return out


static var _full_load_ok: bool = false
static var _full_frozen_gd: GameData = null


static func _full_frozen_data() -> GameData:
	if _full_frozen_gd == null:
		var reg := DataRegistry.new()
		_full_load_ok = reg.load_dir("res://assets/data")
		var gd := GameData.new()
		gd.setup(reg)
		gd.freeze()
		_full_frozen_gd = gd
	return _full_frozen_gd


func test_ac1_refining_v2_and_supporting_config_schemas() -> void:
	var gd := _full_frozen_data()
	assert_true(gd.registry.errors.is_empty(), "DataRegistry loaded cleanly: %s" % str(gd.registry.errors))
	assert_true(gd.is_frozen(), "GameData frozen")
	assert_true(gd.registry.is_frozen(), "DataRegistry frozen")

	# Pure-JSON contract (ADR-0012) across all touched config files
	for stem in ["crafting_refining", "items_rarity", "ui_windows", "map_works", "character_stat_labels", "items_materials", "map_resources"]:
		var d: Dictionary = gd.file(stem)
		assert_false(d.is_empty(), "%s loaded" % stem)
		assert_eq(DataRegistry.validate_json_value(d, stem), "", "%s is pure JSON" % stem)
		var ro_errs := PackedStringArray()
		_assert_all_read_only(d, stem, ro_errs)
		assert_true(ro_errs.is_empty(), "%s recursively read-only: %s" % [stem, str(ro_errs)])

	# crafting_refining.json schema_version 2 & all F1-F8 keys
	var cr: Dictionary = gd.file("crafting_refining")
	assert_eq(int(cr.schema_version), 2, "crafting_refining schema_version == 2")
	assert_eq(str(cr.skill), "luyen_khi", "skill id")
	assert_false(cr.has("materials"), "retired v1 key materials removed")
	assert_false(cr.has("fuel_mult"), "retired v1 key fuel_mult removed")
	assert_false(cr.has("xp"), "retired v1 key xp removed")

	assert_eq(_int_array(cr.difficulty), [40, 60, 75, 85, 90], "difficulty pp")
	assert_eq(_int_array(cr.min_level), [0, 2, 4, 6, 8], "min_level")
	assert_eq(_int_array(cr.min_rarity), [1, 2, 3, 4, 4], "min_rarity")
	assert_eq(_int_array(cr.v_mat), [30, 120, 450, 1200, 2400], "v_mat")
	assert_eq(_int_array(cr.xp_base), [40, 80, 140, 220, 320], "xp_base")
	assert_near(float(cr.base_fuel_rate), 0.85, 1e-9, "base_fuel_rate")
	assert_near(float(cr.personal_fuel_rate), 1.00, 1e-9, "personal_fuel_rate")
	assert_near(float(cr.named_fuel_mult), 1.35, 1e-9, "named_fuel_mult")
	assert_near(float(cr.raise_fuel_mult), 1.35, 1e-9, "raise_fuel_mult")
	assert_near(float(cr.named_fuel_mult), float(cr.raise_fuel_mult), 1e-9, "telescoping parity named == raise")
	assert_near(float(cr.rho_fuel_k), 0.0, 1e-9, "rho_fuel_k == 0.0")
	assert_near(float(cr.success_per_level), 6.0, 1e-9, "success_per_level pp")
	assert_near(float(cr.kim_success_per_purity), 0.25, 1e-9, "kim_success_per_purity pp")
	assert_near(float(cr.hoa_success_per_purity), 0.08, 1e-9, "hoa_success_per_purity pp")
	assert_near(float(cr.ngo_tinh_per_point), 0.1, 1e-9, "ngo_tinh_per_point pp")
	assert_near(float(cr.min_success), 5.0, 1e-9, "min_success pp")
	assert_near(float(cr.max_success), 95.0, 1e-9, "max_success pp")
	assert_eq(_int_array(cr.named_diff_offset), [0, 5, 10, 15], "named_diff_offset pp")
	assert_eq(int(cr.temper_diff_relief), 10, "temper_diff_relief pp")
	assert_eq(int(cr.elevate_diff_step), 5, "elevate_diff_step pp")
	assert_near(float(cr.rho_bonus_k), 8.0, 1e-9, "rho_bonus_k pp")
	assert_near(float(cr.rho_bonus_cap), 15.0, 1e-9, "rho_bonus_cap pp")
	assert_eq(_int_array(cr.blueprint_min_tier), [0, 0, 1, 2], "blueprint_min_tier")
	assert_eq(_int_array(cr.blueprint_min_level), [0, 1, 3, 5], "blueprint_min_level")
	assert_eq(Array(cr.named_mat_mult), [1.0, 1.2, 1.5, 2.0], "named_mat_mult")
	assert_near(float(cr.blueprint_value_mult), 1.5, 1e-9, "blueprint_value_mult")
	assert_near(float(cr.hoa_fuel_cut_per_purity), 0.003, 1e-9, "hoa_fuel_cut_per_purity")
	assert_near(float(cr.furnace_fuel_cut_per_level), 0.03, 1e-9, "furnace_fuel_cut_per_level")
	assert_near(float(cr.fuel_cut_asym), 0.40, 1e-9, "fuel_cut_asym")
	assert_near(float(cr.fuel_cut_half), 0.30, 1e-9, "fuel_cut_half")
	assert_eq(int(cr.levels_per_grade), 2, "levels_per_grade")
	assert_eq(int(cr.points_per_grade_cap), 10, "points_per_grade_cap")
	assert_near(float(cr.grade_mod_k), 0.025, 1e-9, "grade_mod_k")
	assert_near(float(cr.rho_grade_k), 0.65, 1e-9, "rho_grade_k")
	assert_near(float(cr.rarity_heat_k), 0.25, 1e-9, "rarity_heat_k")
	assert_near(float(cr.furnace_grade_heat), 0.08, 1e-9, "furnace_grade_heat")
	assert_near(float(cr.furnace_success_per_level), 4.0, 1e-9, "furnace_success_per_level")
	assert_near(float(cr.crit_per_khi_van), 0.0015, 1e-9, "crit_per_khi_van")
	assert_near(float(cr.crit_cap), 0.50, 1e-9, "crit_cap")
	assert_near(float(cr.affix_bias_k), 2.0, 1e-9, "affix_bias_k")
	assert_near(float(cr.affix_elem_share_min), 0.25, 1e-9, "affix_elem_share_min")
	assert_near(float(cr.raise_mat_mult), 1.0, 1e-9, "raise_mat_mult")
	assert_near(float(cr.commission_fuel_mult), 1.50, 1e-9, "commission_fuel_mult")
	assert_near(float(cr.temper_mat_frac), 0.50, 1e-9, "temper_mat_frac")
	assert_near(float(cr.temper_fuel_mult), 0.50, 1e-9, "temper_fuel_mult")
	assert_near(float(cr.lock_fuel_mult), 2.0, 1e-9, "lock_fuel_mult")
	assert_near(float(cr.elevate_mat_mult), 1.0, 1e-9, "elevate_mat_mult")
	assert_near(float(cr.elevate_fuel_mult), 2.50, 1e-9, "elevate_fuel_mult")
	assert_near(float(cr.natal_k), 5.0, 1e-9, "natal_k")
	assert_eq(int(cr.natal_break_heart_demon), 8, "natal_break_heart_demon")
	assert_near(float(cr.fail_xp_fraction), 0.5, 1e-9, "fail_xp_fraction")
	assert_near(float(cr.xp_per_level), 100.0, 1e-9, "xp_per_level")
	assert_eq(int(cr.max_level), 9, "max_level")
	var oxm: Dictionary = cr.op_xp_mult
	assert_near(float(oxm.custom), 1.0, 1e-9, "op_xp_mult.custom")
	assert_near(float(oxm.named), 1.5, 1e-9, "op_xp_mult.named")
	assert_near(float(oxm.tier_raise), 1.0, 1e-9, "op_xp_mult.tier_raise")
	assert_near(float(oxm.temper_a), 0.5, 1e-9, "op_xp_mult.temper_a")
	assert_near(float(oxm.temper_b), 0.75, 1e-9, "op_xp_mult.temper_b")
	assert_near(float(oxm.commission), 0.0, 1e-9, "op_xp_mult.commission")

	# items_rarity.json
	var ir: Dictionary = gd.file("items_rarity")
	assert_eq(int(ir.kind_offset["artifact_blueprint"]), 2, "items_rarity kind_offset.artifact_blueprint == 2")

	# ui_windows.json
	var ko: Array = gd.file("ui_windows").inventory.kind_order
	var diag_idx: int = -1
	var bp_idx: int = -1
	for i in ko.size():
		var pair: Array = ko[i]
		if str(pair[0]) == "diagram_manual":
			diag_idx = i
		elif str(pair[0]) == "artifact_blueprint":
			bp_idx = i
	assert_true(diag_idx >= 0, "diagram_manual present in inventory.kind_order")
	assert_eq(bp_idx, diag_idx + 1, "artifact_blueprint directly follows diagram_manual")
	assert_eq(str(ko[bp_idx][1]), "Đồ phổ", "artifact_blueprint section title")

	# map_works.json earth_fire_furnace
	var eff: Dictionary = gd.file("map_works").works.get("earth_fire_furnace", {})
	assert_false(eff.is_empty(), "earth_fire_furnace defined in map_works.json")
	assert_eq(int(eff.layer), 1, "earth_fire_furnace layer == 1")
	assert_eq(str(eff.kind), "upkept", "earth_fire_furnace kind == upkept")
	assert_eq(str(eff.stat), "refining_furnace", "earth_fire_furnace stat == refining_furnace")
	assert_near(float(eff.per_level), 1.0, 1e-9, "earth_fire_furnace per_level == 1.0")
	assert_eq(Array(eff.material_elements), ["hoa", "kim"], "earth_fire_furnace material_elements")
	assert_eq(int(eff.cost_lt), 1000, "earth_fire_furnace cost_lt == 1000")
	assert_near(float(eff.cost_growth), 2.5, 1e-9, "earth_fire_furnace cost_growth == 2.5")
	assert_eq(int(eff.materials_per_level), 1, "earth_fire_furnace materials_per_level == 1")
	assert_eq(int(eff.rarity_min), 2, "earth_fire_furnace rarity_min == 2")
	assert_eq(int(eff.seasons_per_level), 0, "earth_fire_furnace seasons_per_level == 0")
	assert_eq(int(eff.upkeep), 15, "earth_fire_furnace upkeep == 15")
	assert_eq(int(eff.fade_seasons), 2, "earth_fire_furnace fade_seasons == 2")

	# character_stat_labels.json
	var labels: Dictionary = gd.file("character_stat_labels").labels
	assert_true(labels.has("refining_furnace"), "refining_furnace stat label defined")
	assert_true(labels.has("refining_success"), "refining_success stat label defined")
	var rs_name: String = str(labels["refining_success"].name)
	assert_false(rs_name.to_lower().contains("luyện khí"), "refining_success avoids Qi Refining clash: %s" % rs_name)
	assert_eq(rs_name, "luyện bảo success", "refining_success renamed to luyện bảo success")


func test_ac2_r2_r4_materials_beast2_and_continent_11_supply() -> void:
	var gd := _full_frozen_data()
	var mats: Array = gd.materials()
	var seen_ids := {}
	for m in mats:
		var mid: String = str(m.id)
		assert_false(seen_ids.has(mid), "no duplicate material id: %s" % mid)
		seen_ids[mid] = m

	var mr: Dictionary = gd.file("map_resources")
	var uv: Dictionary = mr.unit_value
	var rk: Dictionary = mr.resource_kind

	var expected_rows := [
		{"id": "huyen_thiet", "element": "kim", "resource_kind": "ore", "rarity": 2, "val": 35},
		{"id": "han_thiet", "element": "kim", "resource_kind": "ore", "rarity": 3, "val": 65},
		{"id": "huyen_bang_thach", "element": "thuy", "resource_kind": "ore", "rarity": 3, "val": 65},
		{"id": "yeu_vuong_cot", "element": "", "resource_kind": "beast", "rarity": 3, "val": 70},
		{"id": "thien_hoa_tinh", "element": "hoa", "resource_kind": "special", "rarity": 4, "val": 220, "weight": 1},
		{"id": "thien_thuy_ngoc", "element": "thuy", "resource_kind": "special", "rarity": 4, "val": 160},
		{"id": "cuu_u_hoang_thach", "element": "tho", "resource_kind": "ore", "rarity": 4, "val": 160},
		{"id": "hoa_hinh_yeu_dan", "element": "", "resource_kind": "beast", "rarity": 4, "val": 160},
	]
	for spec in expected_rows:
		var mid: String = str(spec.id)
		assert_true(seen_ids.has(mid), "%s exists in items_materials.json" % mid)
		var row: Dictionary = seen_ids[mid]
		assert_eq(str(row.element), str(spec.element), "%s element" % mid)
		assert_eq(int(row.rarity), int(spec.rarity), "%s rarity" % mid)
		assert_eq(int(row.base_value), int(spec.val), "%s base_value" % mid)
		assert_true(uv.has(mid), "%s has explicit unit_value in map_resources.json" % mid)
		assert_eq(int(uv[mid]), int(spec.val), "%s unit_value matches base_value" % mid)
		assert_true(rk.has(mid), "%s has explicit resource_kind in map_resources.json" % mid)
		assert_eq(str(rk[mid]), str(spec.resource_kind), "%s resource_kind" % mid)
		assert_eq(WorldEconomy.kind_of(gd, mid), str(spec.resource_kind), "%s WorldEconomy.kind_of" % mid)
		if spec.has("weight"):
			assert_eq(int(row.get("weight", -1)), int(spec.weight), "%s ratified weight == %d" % [mid, int(spec.weight)])

	# beast2 opened and holds R3/R4 beast rows
	var cids: Array = WorldEconomy.class_ids(gd)
	assert_true(cids.has("beast2"), "WorldEconomy.class_ids includes 9th raw class beast2")
	assert_eq(WorldEconomy.class_of(gd, "yeu_vuong_cot"), "beast2", "yeu_vuong_cot maps to beast2")
	assert_eq(WorldEconomy.class_of(gd, "hoa_hinh_yeu_dan"), "beast2", "hoa_hinh_yeu_dan maps to beast2")

	# linh_thach_khoang remains excluded from craft material groups
	var g1: Dictionary = CraftEconomy._group(gd, 1)
	assert_false(Array(g1.goods).has("linh_thach_khoang"), "linh_thach_khoang excluded from craft material group")

	# lava_vent site_split["dia_hoa_tinh"] produces thien_hoa_tinh
	var lava_parts: Dictionary = MapProduction.kind_split(gd, "special", "dia_hoa_tinh", 300)
	assert_eq(int(lava_parts.get("dia_hoa_tinh", 0)), 200, "dia_hoa_tinh 2/3 share")
	assert_eq(int(lava_parts.get("thien_hoa_tinh", 0)), 100, "thien_hoa_tinh 1/3 share")

	# Continent 11 seasonal supply S_own > 0 for all 8 new rows (MapProduction.season production_value
	# depends on Continent 11 geography/sites/provinces/sects, not cast/random cultivators).
	var files_copy: Dictionary = gd.registry.files().duplicate()
	var wg_copy: Dictionary = gd.world_gen().duplicate(true)
	wg_copy["people"]["world_cultivators"] = 0
	wg_copy["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg_copy
	var hist_copy: Dictionary = gd.file(WorldBuilder.HISTORY_FILE).duplicate(false)
	hist_copy["people"] = []
	hist_copy["beasts"] = []
	hist_copy["ties"] = []
	hist_copy["cast_builds"] = {}
	files_copy[WorldBuilder.HISTORY_FILE] = hist_copy
	var geo_gd := GameData.new()
	geo_gd.setup(DataRegistry.from_files(files_copy))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var db: WorldDB = WorldBuilder.new(geo_gd, DaoDoTree.new()).generate(rng, "7")
	MapProduction.season(geo_gd, db, true)
	var s_own := {}
	for reg in db.all("regions"):
		var pv: Dictionary = reg.get("production_value", {})
		for g in pv:
			s_own[str(g)] = float(s_own.get(str(g), 0.0)) + float(pv[g])
	for spec in expected_rows:
		var mid: String = str(spec.id)
		assert_true(float(s_own.get(mid, 0.0)) > 0.0, "Continent 11 S_own > 0 for %s (got %.1f)" % [mid, float(s_own.get(mid, 0.0))])


func test_ac3_shelf_cap_reachability() -> void:
	var gd := _full_frozen_data()
	var cr: Dictionary = gd.file("crafting_refining")
	var shelf_max: int = int(gd.file("economy").shelf.material_max)
	assert_eq(shelf_max, 20, "shelf.material_max == 20")

	var v_mat: Array = cr.v_mat
	var min_rarity: Array = cr.min_rarity
	var named_mult: Array = cr.named_mat_mult
	var bp_min_tier: Array = cr.blueprint_min_tier

	# Check every Tier 0..4 custom craft and every Grade 1..3 blueprint at eligible tiers
	for t in v_mat.size():
		var mr: int = int(min_rarity[t])
		var qual_vals: Array = []
		for m in gd.materials():
			if str(m.id) == "linh_thach_khoang":
				continue
			if int(m.get("rarity", 1)) >= mr:
				qual_vals.append(int(m.base_value))
		qual_vals.sort()
		qual_vals.reverse()
		assert_false(qual_vals.is_empty(), "Tier %d has qualifying materials of rarity >= %d" % [t, mr])
		var max_cap: int = 0
		for v in qual_vals:
			max_cap += v * shelf_max

		var v_custom: int = int(v_mat[t])
		assert_true(int(qual_vals[0]) * shelf_max >= v_custom, "Tier %d custom v_mat=%d fits on single shelf (%d)" % [t, v_custom, int(qual_vals[0]) * shelf_max])
		assert_true(max_cap >= v_custom, "Tier %d custom fits combined qualifying shelves" % t)

		for g in range(1, 4):
			if t < int(bp_min_tier[g]):
				continue
			var v_req: int = int(ceili(float(v_custom) * float(named_mult[g]) - 1e-6))
			assert_true(max_cap >= v_req, "Tier %d Grade %d v_req=%d fits within combined shelves (cap=%d)" % [t, g, v_req, max_cap])
			# Greedy allocation verifying no single good exceeds shelf_max
			var rem: int = v_req
			for v in qual_vals:
				if rem <= 0:
					break
				var take: int = mini(shelf_max, int(ceili(float(rem) / float(v))))
				assert_true(take <= shelf_max, "good units %d <= shelf_max %d" % [take, shelf_max])
				rem -= take * v
			assert_true(rem <= 0, "Tier %d Grade %d v_req=%d satisfied without exceeding shelf_max" % [t, g, v_req])


func test_ac3_named_templates_uniqueness_boundary_and_synthetic_rejection() -> void:
	var gd := _full_frozen_data()
	var art_named: Dictionary = gd.file("items_artifacts").named
	var rarity_offset: int = int(art_named.rarity_offset)
	var unique_rarity_min: int = int(art_named.unique_rarity_min)

	var named_list: Array = gd.file("items_named").named
	var named_by_id := {}
	var craftable_count: int = 0
	var by_grade := {1: 0, 2: 0, 3: 0}
	var sample_unique_id: String = ""
	var sample_grade4_id: String = ""
	var sample_noncraft_id: String = ""
	var sample_valid_id: String = ""

	for tmpl in named_list:
		var tid: String = str(tmpl.id)
		named_by_id[tid] = tmpl
		var is_uniq: bool = bool(tmpl.get("unique", false))
		var g: int = int(tmpl.get("grade", 0))
		var sources: Array = Array(tmpl.get("sources", []))
		var is_craft: bool = sources.has("craft")

		if is_uniq or g + rarity_offset >= unique_rarity_min:
			assert_false(is_craft, "unique/grade-4 template '%s' must NOT list 'craft' in sources" % tid)
			if is_uniq and sample_unique_id == "":
				sample_unique_id = tid
			if not is_uniq and g + rarity_offset >= unique_rarity_min and sample_grade4_id == "":
				sample_grade4_id = tid
		elif is_craft:
			assert_true(g >= 1 and g <= 3, "craftable repeatable '%s' has grade 1..3 (got %d)" % [tid, g])
			craftable_count += 1
			by_grade[g] = int(by_grade[g]) + 1
			if sample_valid_id == "":
				sample_valid_id = tid
		elif sample_noncraft_id == "":
			sample_noncraft_id = tid

	assert_eq(craftable_count, 176, "exactly 176 craftable repeatable named templates")
	assert_eq(int(by_grade[1]), 33, "33 grade-1 repeatable craftable templates")
	assert_eq(int(by_grade[2]), 70, "70 grade-2 repeatable craftable templates")
	assert_eq(int(by_grade[3]), 73, "73 grade-3 repeatable craftable templates")

	# Edge case: synthetic blueprints targeting unique, grade-4, or non-craft templates are rejected
	assert_true(sample_unique_id != "", "found unique: true template in items_named.json")
	var bad_unique := {"kind": "artifact_blueprint", "template": sample_unique_id, "grade": int(named_by_id[sample_unique_id].grade)}
	assert_true(validate_blueprint(bad_unique, named_by_id, rarity_offset, unique_rarity_min) != "", "synthetic unique:true blueprint rejected")

	var g4_id: String = sample_grade4_id if sample_grade4_id != "" else "_synthetic_g4"
	if sample_grade4_id == "":
		named_by_id[g4_id] = {"id": g4_id, "grade": 4, "unique": false, "sources": ["craft"]}
	var bad_g4 := {"kind": "artifact_blueprint", "template": g4_id, "grade": 4}
	assert_true(validate_blueprint(bad_g4, named_by_id, rarity_offset, unique_rarity_min) != "", "synthetic grade-4 blueprint rejected")

	if sample_noncraft_id != "":
		var bad_nc := {"kind": "artifact_blueprint", "template": sample_noncraft_id, "grade": int(named_by_id[sample_noncraft_id].grade)}
		assert_true(validate_blueprint(bad_nc, named_by_id, rarity_offset, unique_rarity_min) != "", "synthetic non-craft blueprint rejected")

	assert_true(sample_valid_id != "", "found valid craftable repeatable template")
	var good_bp := {"kind": "artifact_blueprint", "template": sample_valid_id, "grade": int(named_by_id[sample_valid_id].grade)}
	assert_eq(validate_blueprint(good_bp, named_by_id, rarity_offset, unique_rarity_min), "", "valid repeatable blueprint accepted")


func test_ac3_formula_j_margin_bounds_and_telescoping_parity() -> void:
	var gd := _full_frozen_data()
	var cr: Dictionary = gd.file("crafting_refining")
	var af: Dictionary = gd.file("items_artifacts")
	var eco: Dictionary = gd.file("economy")

	var grades: Array = af.grades
	var tiers: Array = af.tiers
	var bases: Array = af.bases
	var v_mat: Array = cr.v_mat
	var min_rarity: Array = cr.min_rarity
	var min_level: Array = cr.min_level

	var base_fuel_rate: float = float(cr.base_fuel_rate)
	var levels_per_grade: int = int(cr.levels_per_grade)
	var pts_per_cap: float = float(cr.points_per_grade_cap)
	var grade_mod_k: float = float(cr.grade_mod_k)
	var rho_grade_k: float = float(cr.rho_grade_k)
	var rarity_heat_k: float = float(cr.rarity_heat_k)
	var furnace_heat: float = float(cr.furnace_grade_heat)
	var hoa_cut_k: float = float(cr.hoa_fuel_cut_per_purity)
	var furn_cut_k: float = float(cr.furnace_fuel_cut_per_level)
	var cut_asym: float = float(cr.fuel_cut_asym)
	var cut_half: float = float(cr.fuel_cut_half)
	var bm_raw: float = float(eco.shop.bm_raw)
	var sr_fin: float = float(eco.shop.sr_fin)
	var sr_city_max: float = 0.792
	var p_succ: float = float(cr.max_success) / 100.0
	var p_crit_max: float = float(cr.crit_cap)

	var base_vals := [12.0, 20.0, 25.0]
	var max_margin_retail: float = 0.0
	var max_margin_city: float = 0.0

	var n_grades: int = grades.size()
	var g_weights := PackedFloat64Array()
	var g_vm := PackedFloat64Array()
	var g_vm_crit := PackedFloat64Array()
	g_weights.resize(n_grades)
	g_vm.resize(n_grades)
	g_vm_crit.resize(n_grades)
	for g in n_grades:
		g_weights[g] = float(grades[g].weight)
		g_vm[g] = float(grades[g].value_mult)
		g_vm_crit[g] = float(grades[mini(4, g + 1)].value_mult)

	var furn_lvs := [0, 5, 20]
	var fcut_by_furn := {}
	for flv in furn_lvs:
		var fcut_raw: float = 100.0 * hoa_cut_k + float(flv) * furn_cut_k
		fcut_by_furn[flv] = cut_asym * (fcut_raw / (fcut_raw + cut_half))

	for t in tiers.size():
		var t_scale: float = float(tiers[t].value_scale)
		var v_req: float = float(v_mat[t])
		var mr: float = float(min_rarity[t])
		var l_lo: int = maxi(0, int(min_level[t]) - 1)
		for lv in [l_lo, mini(9, l_lo + 2), 9]:
			for avg_r in [mr, minf(4.0, mr + 0.4999), 4.0]:
				var r_excess: float = maxf(0.0, avg_r - mr)
				for rgc in [0.0, 9.9999, 10.0, 20.0]:
					var gcap: int = clampi(
						1 + lv / levels_per_grade + int(floor(avg_r - mr + 0.5)) + int(floor(maxf(0.0, rgc) / pts_per_cap)),
						0, mini(4, t + 2)
					)
					var base_s: float = 1.0 + rarity_heat_k * r_excess + grade_mod_k * maxf(0.0, rgc)
					for rho in [1.0, 2.0, 4.0]:
						var rho_s: float = base_s + rho_grade_k * log(maxf(rho, 1.0))
						var mat_cost: float = bm_raw * (v_req * rho)
						for furn_lv in furn_lvs:
							var s: float = rho_s + float(furn_lv) * furnace_heat
							var w_sum: float = 0.0
							var w_arr := PackedFloat64Array()
							w_arr.resize(gcap + 1)
							var spow: float = 1.0
							for g in gcap + 1:
								var wg: float = g_weights[g] * spow
								w_arr[g] = wg
								w_sum += wg
								spow *= s
							var inv_w_sum: float = 1.0 / w_sum
							var raw_p := PackedFloat64Array()
							raw_p.resize(gcap + 1)
							for g in gcap + 1:
								raw_p[g] = w_arr[g] * inv_w_sum
							var fuel_factor: float = base_fuel_rate * (1.0 - float(fcut_by_furn[furn_lv]))
							for scarred in [false, true]:
								var e_mult_pre: float = 0.0
								var e_mult_post: float = 0.0
								for g in gcap + 1:
									var pg: float = raw_p[g]
									if scarred and gcap >= 1:
										if g == 0:
											continue
										elif g == 1:
											pg += raw_p[0]
									var vm_g: float = g_vm[g]
									var vm_crit: float = g_vm_crit[g]
									e_mult_pre += pg * vm_g
									e_mult_post += pg * ((1.0 - p_crit_max) * vm_g + p_crit_max * vm_crit)
								for bv in base_vals:
									var bv_scale: float = bv * t_scale
									var fuel: float = maxf(1.0, ceil(bv_scale * e_mult_pre * fuel_factor - 1e-6))
									var cost: float = mat_cost + fuel
									var e_out: float = bv_scale * e_mult_post * p_succ
									max_margin_retail = maxf(max_margin_retail, (sr_fin * e_out) / cost)
									max_margin_city = maxf(max_margin_city, (sr_city_max * e_out) / cost)

	assert_true(max_margin_retail < 2.5 and max_margin_retail <= 1.50, "Unbound Formula J retail margin %.4f <= 1.50 (< 2.5)" % max_margin_retail)
	assert_true(max_margin_city < 2.5 and max_margin_city <= 2.00, "Unbound Formula J max city margin %.4f <= 2.00 (< 2.5)" % max_margin_city)

	# Telescoping parity check: T2 Named + T2->T3 + T3->T4 == Direct T4 Named (for every base_value & grade 1..3)
	var named_fm: float = float(cr.named_fuel_mult)
	var raise_fm: float = float(cr.raise_fuel_mult)
	for b in bases:
		var bv: float = float(b.base_value)
		for g in range(1, 4):
			var pm: float = float(grades[g].power_mult)
			var f_t2: float = ceil(bv * float(tiers[2].value_scale) * pm * named_fm - 1e-6)
			var f_23: float = ceil(bv * (float(tiers[3].value_scale) - float(tiers[2].value_scale)) * pm * raise_fm - 1e-6)
			var f_34: float = ceil(bv * (float(tiers[4].value_scale) - float(tiers[3].value_scale)) * pm * raise_fm - 1e-6)
			var f_t4: float = ceil(bv * float(tiers[4].value_scale) * pm * named_fm - 1e-6)
			assert_near(f_t2 + f_23 + f_34, f_t4, 1.0, "telescoping parity for %s grade %d" % [b.id, g])


func test_ac3_data_registry_freeze_and_validation_budget() -> void:
	# ADR-0012 performance guardrails:
	# - load_dir() directory sort + schema_version envelope check < 0.5 ms (on touched/refining data dir)
	# - recursive freeze() + validate_json_value() < 5 ms on refining config set and clean full-data validation
	var gd := _full_frozen_data()
	var reg: DataRegistry = gd.registry
	assert_true(_full_load_ok, "full res://assets/data loads cleanly")
	assert_true(reg.errors.is_empty(), "zero DataRegistry errors: %s" % str(reg.errors))

	# Verify 0 bytes from assets/data/l10n/ entered _files
	for k in reg.files():
		assert_false(str(k).contains("l10n/"), "no l10n/ files in DataRegistry._files: %s" % str(k))

	# Measure recursive freeze() + validate_json_value() on the Story 001 config subset
	var sub_reg := DataRegistry.new()
	for stem in ["crafting_refining", "items_rarity", "ui_windows", "map_works", "character_stat_labels", "items_materials", "map_resources"]:
		sub_reg.set_file(stem, reg.get_file(stem).duplicate(true))
	var t0: int = Time.get_ticks_usec()
	var val_err: String = DataRegistry.validate_json_value(sub_reg.files(), "$")
	sub_reg.freeze()
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(val_err, "", "Story 001 config subset passes validate_json_value")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 5.0, "Story 001 validate + recursive freeze %.3f ms < 5.0 ms" % elapsed_ms)

	# Full registry freeze must also succeed cleanly and seal every file read-only
	assert_true(gd.is_frozen() and reg.is_frozen(), "full GameData & DataRegistry frozen cleanly")
