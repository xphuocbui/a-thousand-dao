extends DaoTestSuite
## Unit tests for M2 Progression Edges Story 001 (m2-pe-001):
## Edges config hygiene, externalized knobs, offline cơ duyên event pool & guardrails,
## and bounds-safe ProgressionEdges helpers (design/gdd/progression-edges.md Rules 3, 6, 7, 9b/9d/9g;
## AC-PE-13, AC-PE-18, AC-PE-22, AC-PE-23; ADR-0012, ADR-0013).

const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")

static var _frozen_gd_cache: GameData = null


static func _frozen_gd() -> GameData:
	if _frozen_gd_cache == null:
		_frozen_gd_cache = GameData.load_from("res://assets/data")
		_frozen_gd_cache.freeze()
	return _frozen_gd_cache


static func _clone_edges_gd(patch_fn: Callable) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var ce: Dictionary = base.file("character_edges").duplicate(true)
	patch_fn.call(ce)
	files_copy["character_edges"] = ce
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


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


static func _str_array(raw: Variant) -> Array:
	var out: Array = []
	for x in Array(raw):
		out.append(str(x))
	return out


func _find_template(gd: GameData, tid: String) -> Dictionary:
	for t in Array(gd.file("events_templates").get("templates", [])):
		if t is Dictionary and str((t as Dictionary).get("id", "")) == tid:
			return t as Dictionary
	return {}


## AC-1: character_edges.json dead-key removal, externalized knobs, Q1 copy, and Q4 config verification.
func test_ac1_character_edges_hygiene_knobs_q1_copy_and_q4_locks() -> void:
	var gd := _frozen_gd()
	assert_true(gd.registry.errors.is_empty(), "DataRegistry loaded cleanly: %s" % str(gd.registry.errors))
	assert_true(gd.is_frozen() and gd.registry.is_frozen(), "GameData & DataRegistry frozen")

	# Edge case: pure JSON validation & recursive post-order read-only freeze across all touched files
	for stem in ["character_edges", "events_budgets", "events_templates", "world_generation", "dao_do_capabilities"]:
		var doc: Dictionary = gd.file(stem)
		assert_false(doc.is_empty(), "%s loaded" % stem)
		assert_true(DataRegistry.is_json_int(doc.get("schema_version", 0)) and int(doc.get("schema_version", 0)) >= 1,
			"%s has valid integer schema_version >= 1" % stem)
		assert_eq(DataRegistry.validate_json_value(doc, stem), "", "%s passes validate_json_value()" % stem)
		var ro_errs := PackedStringArray()
		_assert_all_read_only(doc, stem, ro_errs)
		assert_true(ro_errs.is_empty(), "%s recursively read-only: %s" % [stem, str(ro_errs)])

	# character_edges.json checks
	var ce: Dictionary = gd.file("character_edges")
	var doc_text: String = str(ce.get("_doc", "")).to_lower()
	assert_true(doc_text.contains("intake_sect_share") and doc_text.contains("legacy") and doc_text.contains("non-continent"),
		"_doc documents intake_sect_share as legacy non-continent fallback")

	# All 8 stable perk IDs verbatim
	var expected_perks := [
		"dao_cot",
		"bat_diet_dao_tam",
		"to_truyen_linh_dien",
		"co_ngoc_tan_hon",
		"thien_do_ky_duyen",
		"dan_tam",
		"tho_nguyen",
		"linh_can_thuan_tinh",
	]
	var perks: Array = Array(ce.get("perks", []))
	assert_eq(perks.size(), 8, "exactly 8 stable destiny perks")
	var actual_perk_ids: Array = []
	var thien_do_desc: String = ""
	for p in perks:
		var pd: Dictionary = p as Dictionary
		var pid: String = str(pd.get("id", ""))
		actual_perk_ids.append(pid)
		if pid == "thien_do_ky_duyen":
			thien_do_desc = str(pd.get("desc", "")).to_lower()
	assert_eq(actual_perk_ids, expected_perks, "8 stable perk IDs preserved verbatim")

	# Q1 copy check on thien_do_ky_duyen.desc
	assert_true(thien_do_desc.contains("bottleneck") and thien_do_desc.contains("frequency"),
		"thien_do_ky_duyen.desc mentions bottleneck frequency: %s" % thien_do_desc)
	assert_true(thien_do_desc.contains("event") and thien_do_desc.contains("weight"),
		"thien_do_ky_duyen.desc mentions fortuitous event draw weight: %s" % thien_do_desc)
	assert_true(thien_do_desc.contains("secret") and thien_do_desc.contains("discovery"),
		"thien_do_ky_duyen.desc mentions hidden secret discovery: %s" % thien_do_desc)

	# Player section: length-4 co_duyen_per_realm + externalized knobs
	var player_cfg: Dictionary = ce.player
	assert_eq(_int_array(player_cfg.co_duyen_per_realm), [3, 3, 2, 2], "player.co_duyen_per_realm == [3, 3, 2, 2]")
	assert_near(float(player_cfg.safe_failure_tam_ma_mult), 0.5, 1e-9, "player.safe_failure_tam_ma_mult == 0.5")
	assert_near(float(player_cfg.plan_herb_age_search_cap), 500.0, 1e-9, "player.plan_herb_age_search_cap == 500.0")

	# Top-level co_duyen Q1 discovery knobs
	assert_true(ce.has("co_duyen"), "top-level co_duyen block present")
	var cd_cfg: Dictionary = ce.co_duyen
	assert_near(float(cd_cfg.discovery_scale), 0.5, 1e-9, "co_duyen.discovery_scale == 0.5")
	assert_near(float(cd_cfg.discovery_mult_max), 2.0, 1e-9, "co_duyen.discovery_mult_max == 2.0")
	assert_near(float(cd_cfg.detect_chance_cap), 0.99, 1e-9, "co_duyen.detect_chance_cap == 0.99")

	# Dead NPC keys removed, calibrated gate_steps preserved verbatim
	var npc_cfg: Dictionary = ce.npc
	assert_false(npc_cfg.has("base_step"), "dead key npc.base_step removed")
	assert_false(npc_cfg.has("max_step"), "dead key npc.max_step removed")
	assert_false(npc_cfg.has("intake_rank_shares"), "dead key npc.intake_rank_shares removed")
	assert_near(float(npc_cfg.intake_sect_share), 0.9, 1e-9, "legacy npc.intake_sect_share preserved")

	var gate_steps: Array = Array(npc_cfg.gate_steps)
	assert_eq(gate_steps.size(), 4, "4 calibrated npc.gate_steps rows")
	var expected_bases := [0.123, 0.078, 0.059, 0.032]
	var expected_maxes := [0.70, 0.70, 0.30, 0.20]
	for g in 4:
		var row: Dictionary = gate_steps[g] as Dictionary
		assert_near(float(row.base), expected_bases[g], 1e-9, "gate %d base verbatim" % g)
		assert_near(float(row.max), expected_maxes[g], 1e-9, "gate %d max verbatim" % g)
		assert_eq(int(row.edge_power), 6, "gate %d edge_power == 6" % g)

	# Q4 locks: world_generation.json rich_family_upbringings (+ M1 market preservation)
	var wg: Dictionary = gd.file("world_generation")
	assert_eq(_str_array(wg.npc_builds.get("rich_family_upbringings", [])), ["clan_heir", "mortal_noble"],
		"world_generation.npc_builds.rich_family_upbringings == ['clan_heir', 'mortal_noble']")
	var c_kinds: Dictionary = wg.continent.kinds
	for sk in ["city", "town", "sect_hall", "market", "village", "great_seat", "minor_seat"]:
		assert_true(bool(c_kinds[sk].get("market", false)), "M1 settlement kind '%s' preserves market: true" % sk)

	# Q4 locks: dao_do_capabilities.json Cap #6/#22/#23 p_step_add
	assert_eq(str(gd.capability(6).npc_effect.type), "p_step_add", "Cap #6 npc_effect type == p_step_add")
	assert_near(float(gd.capability(6).npc_effect.value), 0.03, 1e-9, "Cap #6 p_step_add == 0.03")
	assert_eq(str(gd.capability(22).npc_effect.type), "p_step_add", "Cap #22 npc_effect type == p_step_add")
	assert_near(float(gd.capability(22).npc_effect.value), 0.05, 1e-9, "Cap #22 p_step_add == 0.05")
	assert_eq(str(gd.capability(23).npc_effect.type), "p_step_add", "Cap #23 npc_effect type == p_step_add")
	assert_near(float(gd.capability(23).npc_effect.value), 0.05, 1e-9, "Cap #23 p_step_add == 0.05")


## AC-2: events_budgets.json and events_templates.json offline cơ duyên pool & authoring guardrails.
func test_ac2_events_budgets_and_templates_co_duyen_pool_and_guardrails() -> void:
	var gd := _frozen_gd()

	# Full EventDataValidator pass with 0 errors and 0 warnings
	var val_res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(val_res.ok), "EventDataValidator passes cleanly: %s" % str(val_res.errors))
	assert_eq(val_res.errors, [], "0 EventDataValidator errors")
	assert_eq(val_res.warnings, [], "0 EventDataValidator warnings: %s" % str(val_res.warnings))

	# events_budgets.json checks (+ M1 companion drop preservation)
	var eb: Dictionary = gd.file("events_budgets")
	var cd_fx: Array = _str_array(eb.co_duyen_effects)
	assert_eq(cd_fx, ["breakthrough_pill", "plan_herb", "talisman:pha_canh"],
		"co_duyen_effects stays strictly ['breakthrough_pill', 'plan_herb', 'talisman:pha_canh']")
	assert_false(cd_fx.has("insight"), "co_duyen_effects must NOT include 'insight'")
	var allowed_conds: Array = _str_array(eb.allowed_conditions)
	for req_c in ["needs_breakthrough_herb", "talisman_used", "has_insight"]:
		assert_true(allowed_conds.has(req_c), "allowed_conditions registers '%s'" % req_c)
	assert_true(_str_array(eb.allowed_effect_types).has("beast_egg"), "M1 beast_egg preserved")
	assert_true(_str_array(eb.allowed_effect_types).has("insect_brood"), "M1 insect_brood preserved")
	assert_eq(int(eb.companion_drops_per_outcome_max), 1, "M1 companion_drops_per_outcome_max preserved")

	# 4 bottleneck requires_edge templates
	var expected_weights := {
		"co_duyen_di_dan": 45,
		"co_duyen_linh_duoc": 40,
		"co_duyen_chi_diem": 15,
		"co_duyen_ngo_dao": 50,
	}
	for tid in expected_weights:
		var t: Dictionary = _find_template(gd, tid)
		assert_false(t.is_empty(), "bottleneck template '%s' exists" % tid)
		assert_eq(str(t.get("kind", "")), "pulse", "%s kind == pulse" % tid)
		assert_true(bool(t.get("requires_edge", false)), "%s requires_edge == true" % tid)
		assert_true(bool(t.get("requires_bottleneck", false)), "%s requires_bottleneck == true" % tid)
		assert_eq(int(t.get("weight", 0)), int(expected_weights[tid]), "%s weight == %d" % [tid, int(expected_weights[tid])])
		assert_eq(int(t.get("cooldown_seasons", -1)), 2, "%s cooldown_seasons == 2" % tid)
		assert_eq(_str_array(t.get("tags", [])), ["co_duyen"], "%s tags == ['co_duyen']" % tid)
		assert_true(t.get("text") is Array and (t.get("text") as Array).size() >= 3,
			"%s carries authored biome/origin text variants" % tid)

	# co_duyen_linh_duoc missing-herb condition gate
	var t_herb: Dictionary = _find_template(gd, "co_duyen_linh_duoc")
	var herb_cond: Dictionary = t_herb.get("conditions", {})
	assert_eq(str(herb_cond.get("type", "")), "needs_breakthrough_herb", "co_duyen_linh_duoc gated by needs_breakthrough_herb")
	assert_true(bool(herb_cond.get("value", false)), "needs_breakthrough_herb value == true")

	# co_duyen_ngo_dao DT insight template gates & choices
	var t_ngo: Dictionary = _find_template(gd, "co_duyen_ngo_dao")
	var ngo_cond: Dictionary = t_ngo.get("conditions", {})
	assert_eq(str(ngo_cond.get("type", "")), "all", "co_duyen_ngo_dao uses compound 'all' condition")
	var ngo_items: Array = Array(ngo_cond.get("items", []))
	var has_rmin := false
	var has_rmax := false
	var has_no_ins := false
	for item in ngo_items:
		var idict: Dictionary = item as Dictionary
		match str(idict.get("type", "")):
			"realm_min":
				has_rmin = (int(idict.get("value", -1)) == 3)
			"realm_max":
				has_rmax = (int(idict.get("value", -1)) == 3)
			"has_insight":
				has_no_ins = (bool(idict.get("value", true)) == false)
	assert_true(has_rmin and has_rmax and has_no_ins,
		"co_duyen_ngo_dao gates on realm_min==3, realm_max==3, and has_insight==false")
	var ngo_choices: Array = Array(t_ngo.get("choices", []))
	assert_eq(ngo_choices.size(), 2, "co_duyen_ngo_dao has accept + decline free-exit choices")
	var grants_insight: bool = Array(ngo_choices[0].success.effects).any(func(fx): return str(fx.get("type", "")) == "insight")
	assert_true(grants_insight, "co_duyen_ngo_dao accept choice grants 'insight'")
	assert_eq(Array(ngo_choices[1].success.effects), [], "co_duyen_ngo_dao decline choice is a free exit")

	# Edge case: co_duyen_chi_diem weight_mods applies 0.5 factor when holding pha_canh or talisman_used == true
	var t_chi: Dictionary = _find_template(gd, "co_duyen_chi_diem")
	var wmods: Array = Array(t_chi.get("weight_mods", []))
	assert_eq(wmods.size(), 1, "co_duyen_chi_diem has 1 weight_mods entry")
	var wm0: Dictionary = wmods[0] as Dictionary
	assert_near(float(wm0.get("factor", 0.0)), 0.5, 1e-9, "co_duyen_chi_diem weight_mods factor == 0.5")
	var wm_cond: Dictionary = wm0.get("conditions", {})
	assert_eq(str(wm_cond.get("type", "")), "any", "co_duyen_chi_diem weight_mods uses 'any'")
	var wm_items: Array = Array(wm_cond.get("items", []))
	var checks_pha_canh: bool = wm_items.any(func(it): return str(it.get("type", "")) == "has_item" and str(it.get("value", "")) == "pha_canh")
	var checks_talisman_used: bool = wm_items.any(func(it): return str(it.get("type", "")) == "talisman_used" and bool(it.get("value", false)) == true)
	assert_true(checks_pha_canh and checks_talisman_used,
		"co_duyen_chi_diem weight_mods checks has_item('pha_canh') OR talisman_used == true")

	var db := WorldDB.new()
	var pid: String = db.add("people", {"name": "Thử", "alive": true, "realm_index": 0, "stage": 0})
	var env := {"root": db.get_record("people", pid), "other": {}, "place": {}, "sect": {}, "now_season": 1, "extra": {}}
	assert_near(_EventConditions.effective_weight(t_chi, env, gd, db), 15.0, 1e-6,
		"co_duyen_chi_diem weighs 15.0 without pha_canh")
	db.add("items", {"owner_id": pid, "kind": "talisman", "talisman": "pha_canh", "template": "pha_canh", "qty": 1})
	assert_near(_EventConditions.effective_weight(t_chi, env, gd, db), 7.5, 1e-6,
		"co_duyen_chi_diem applies 0.5x weight_mods (15 -> 7.5) when holding pha_canh")

	# Authoring guardrail audit on EVERY non-bottleneck template carrying "co_duyen" tag
	var non_bn_tagged: Array = []
	for t in Array(gd.file("events_templates").get("templates", [])):
		if not (t is Dictionary):
			continue
		var td: Dictionary = t as Dictionary
		if not _str_array(td.get("tags", [])).has("co_duyen"):
			continue
		if bool(td.get("requires_bottleneck", false)):
			continue
		var tid: String = str(td.get("id", ""))
		non_bn_tagged.append(tid)
		assert_eq(str(td.get("kind", "")), "pulse", "non-bottleneck co_duyen template '%s' must be kind == pulse" % tid)
		assert_true(float(td.get("weight", 999)) <= 5.0,
			"non-bottleneck co_duyen template '%s' weight (%s) must be <= 5" % [tid, str(td.get("weight", 999))])
		assert_true(int(td.get("cooldown_seasons", 0)) >= 8,
			"non-bottleneck co_duyen template '%s' cooldown_seasons (%s) must be >= 8" % [tid, str(td.get("cooldown_seasons", 0))])
	assert_true(non_bn_tagged.has("co_dong_phu"), "co_dong_phu is tagged 'co_duyen': %s" % str(non_bn_tagged))
	assert_true(non_bn_tagged.size() >= 1, "at least 1 non-bottleneck opportunity pulse tagged 'co_duyen'")


## AC-3: Bounds-safe co_duyen_limit() and zero-span / inverted-span / empty-elements npc_edge_score() guard.
func test_ac3_bounds_safe_co_duyen_limit_and_npc_edge_score_guards() -> void:
	var gd := _frozen_gd()

	# Bounds-safe co_duyen_limit() for r in {-1, 0, 1, 2, 3, 4, 99}
	var cases := [
		[-1, 0],
		[0, 3],
		[1, 3],
		[2, 2],
		[3, 2],
		[4, 0],
		[99, 0],
	]
	for pair in cases:
		var r: int = int(pair[0])
		var want: int = int(pair[1])
		assert_eq(ProgressionEdges.co_duyen_limit(gd, r), want,
			"co_duyen_limit(gd, %d) == %d" % [r, want])

	# Sanity check: normal strong_root (60..90) yields expected positive score for purity 80
	var root_rec := {"linh_can": {"elements": {"hoa": 80}, "variants": {}}, "sect_rank": "", "background": "", "perks": []}
	var normal_bd: Breakdown = ProgressionEdges.npc_edge_score(root_rec, gd)
	assert_near(normal_bd.total, ((80.0 - 60.0) / 30.0) * 0.35, 1e-6, "normal strong_root purity 80 score intact")

	# Edge case: empty elements returns e_root == 0.0 cleanly
	var empty_rec := {"linh_can": {"elements": {}, "variants": {}}, "sect_rank": "", "background": "", "perks": []}
	var empty_bd: Breakdown = ProgressionEdges.npc_edge_score(empty_rec, gd)
	assert_near(empty_bd.total, 0.0, 1e-9, "empty elements returns 0.0 cleanly")
	assert_false(is_nan(empty_bd.total) or is_inf(empty_bd.total), "empty elements finite")

	# Zero-span fixture: purity_from = 75, purity_to = 75 -> e_root == 0.0, no INF/NAN
	var gd_zero := _clone_edges_gd(func(ce: Dictionary) -> void:
		ce["npc"]["strong_root"]["purity_from"] = 75
		ce["npc"]["strong_root"]["purity_to"] = 75
	)
	var zero_bd: Breakdown = ProgressionEdges.npc_edge_score(root_rec, gd_zero)
	assert_false(is_nan(zero_bd.total) or is_inf(zero_bd.total), "zero-span strong_root has no INF/NAN")
	assert_near(zero_bd.total, 0.0, 1e-9, "zero-span strong_root returns e_root == 0.0")

	# Inverted-span fixture: purity_from = 80, purity_to = 60 -> e_root == 0.0, no INF/NAN
	var gd_inv := _clone_edges_gd(func(ce: Dictionary) -> void:
		ce["npc"]["strong_root"]["purity_from"] = 80
		ce["npc"]["strong_root"]["purity_to"] = 60
	)
	var inv_bd: Breakdown = ProgressionEdges.npc_edge_score(root_rec, gd_inv)
	assert_false(is_nan(inv_bd.total) or is_inf(inv_bd.total), "inverted-span strong_root has no INF/NAN")
	assert_near(inv_bd.total, 0.0, 1e-9, "inverted-span strong_root returns e_root == 0.0")
