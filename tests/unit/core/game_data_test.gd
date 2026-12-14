extends DaoTestSuite
## Unit tests for GameData facade, accessor hardening, freeze(), real assets/data load,
## and terminal_main CLI override/fail-fast contracts (ADR-0012; AC-DC-06..14b, AC-DC-18, AC-DC-19).

const TerminalMain := preload("res://src/debug_terminal/terminal_main.gd")

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path("user://test_game_data_%d_%d_%d_%s" % [
		OS.get_process_id(), get_instance_id(), _seq, tag
	])
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_true(f != null, "failed to open temp file: " + path)
	if f == null:
		return
	f.store_string(text)
	f.close()


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


func test_real_assets_data_loads_all_files_with_valid_schema_version() -> void:
	var gd := GameData.load_from("res://assets/data")
	assert_true(gd.registry.errors.is_empty(), "res://assets/data loads with zero errors: %s" % "; ".join(gd.registry.errors))
	var json_files: int = 0
	for n in DirAccess.get_files_at("res://assets/data"):
		if n.ends_with(".json"):
			json_files += 1
	assert_true(json_files > 0, "assets/data has JSON files")
	assert_eq(gd.registry.files().size(), json_files, "loaded file count matches exact top-level *.json count (%d)" % json_files)
	assert_true(gd.registry.has_file("combat_effects"), "combat_effects.json loaded with schema_version")
	assert_true(gd.registry.has_file("ui_terms"), "ui_terms.json loaded with schema_version")
	for fid in gd.registry.files():
		var val: Variant = gd.registry.files()[fid]
		assert_true(val is Dictionary, "%s is Dictionary" % fid)
		var sv: Variant = (val as Dictionary).get("schema_version")
		assert_true(DataRegistry.is_json_int(sv) and int(sv) >= 1, "%s has valid schema_version" % fid)
	var k := CombatConstants.from_game_data(gd)
	assert_true(k.errors.is_empty(), "CombatConstants.from_game_data(gd) loads cleanly")


func test_load_from_short_circuits_setup_and_setup_null_is_safe() -> void:
	var dir: String = _make_tmp_dir("broken")
	_write_text(dir.path_join("items_herbs.json"), '{"schema_version": 1, "herbs": [{"id": "h1", "name": "H1"}]}')
	_write_text(dir.path_join("broken.json"), '{bad json')

	var gd := GameData.load_from(dir)
	assert_true(gd.registry != null, "registry bound even on failure")
	assert_false(gd.registry.errors.is_empty(), "errors populated")
	# setup() must have been short-circuited, so _herbs index was NOT built
	assert_eq(gd.herb("h1"), {}, "setup() short-circuited on load_dir() failure (AC-DC-08)")

	# setup(null) clears indexes safely without crashing
	gd.setup(null)
	assert_eq(gd.realm_index("anything"), -1, "setup(null) clears _realm_index")
	assert_eq(gd.file("anything"), {}, "file() safe when registry is null")


func test_setup_indexes_all_ten_collections_and_clears_realm_index_on_reload() -> void:
	var reg := DataRegistry.new()
	reg.set_file("cultivation_realms", {"realms": [
		{"id": "old_realm", "name": "Old", "stage_names": ["S0"]},
		{"id": "r1", "name": "R1", "stage_names": ["S0"]}
	]})
	reg.set_file("items_herbs", {"herbs": [{"id": "old_herb", "v": 1}]})
	reg.set_file("items_recipes", {"recipes": [{"id": "rec1", "v": 2}]})
	reg.set_file("items_materials", {"materials": [{"id": "mat1", "v": 3}]})
	reg.set_file("items_artifacts", {"bases": [{"id": "base1", "v": 4}]})
	reg.set_file("items_named", {"named": [{"id": "named1", "v": 5}]})
	reg.set_file("character_elements", {"variants": [{"id": "var1", "name": "V1"}]})
	reg.set_file("character_attributes", {"origins": [{"id": "orig1", "name": "O1"}]})
	reg.set_file("world_generation", {
		"archetypes": [{"id": "arch1", "v": 6}],
		"place_types": [{"id": "pt1", "v": 7}]
	})

	var gd := GameData.new()
	gd.setup(reg)
	assert_eq(gd.realm_index("old_realm"), 0, "realm_index known")
	assert_eq(gd.realm_index("r1"), 1, "realm_index 1")
	assert_eq(gd.realm_index("unknown"), -1, "realm_index unknown")
	assert_eq(gd.herb("old_herb")["v"], 1, "herb indexed")
	assert_eq(gd.herb("missing"), {}, "herb unknown")
	assert_eq(gd.recipe("rec1")["v"], 2, "recipe indexed")
	assert_eq(gd.material("mat1")["v"], 3, "material indexed")
	assert_eq(gd.artifact_base("base1")["v"], 4, "artifact_base indexed")
	assert_eq(gd.named_item("named1")["v"], 5, "named_item indexed")
	assert_eq(gd.variant("var1")["name"], "V1", "variant indexed")
	assert_eq(gd.origin("orig1")["name"], "O1", "origin indexed")
	assert_eq(gd.archetype("arch1")["v"], 6, "archetype indexed")
	assert_eq(gd.place_type("pt1")["v"], 7, "place_type indexed")

	# Replace realms and herbs and rerun setup() -> _realm_index must clear stale old_realm (AC-DC-14b)
	reg.set_file("cultivation_realms", {"realms": [{"id": "new_realm", "name": "New", "stage_names": ["S0"]}]})
	reg.set_file("items_herbs", {"herbs": [{"id": "new_herb", "v": 99}]})
	gd.setup(reg)
	assert_eq(gd.realm_index("old_realm"), -1, "stale old_realm cleared from _realm_index")
	assert_eq(gd.realm_index("new_realm"), 0, "new_realm indexed at 0")
	assert_eq(gd.herb("old_herb"), {}, "stale old_herb cleared")
	assert_eq(gd.herb("new_herb")["v"], 99, "new_herb indexed")


func test_setup_malformed_and_duplicate_ids_retain_first_entry() -> void:
	var reg := DataRegistry.new()
	reg.set_file("cultivation_realms", {"realms": [
		"not_a_dict",
		{"name": "missing_id"},
		{"id": "dup", "name": "First", "v": 1},
		{"id": "dup", "name": "Second", "v": 2}
	]})
	reg.set_file("items_herbs", {"herbs": [
		123,
		{"name": "no_id"},
		{"id": "dup", "v": 1},
		{"id": "dup", "v": 2}
	]})
	var gd := GameData.new()
	gd.setup(reg)
	assert_eq(gd.realm_index("dup"), 2, "first dup realm index retained (index 2; AC-DC-18)")
	assert_eq(gd.herb("dup")["v"], 1, "first dup herb retained (v == 1; AC-DC-18)")


func test_clamped_accessors_empty_arrays_and_missing_key_guards() -> void:
	# Part 1: Clamping with >= 2 entries (AC-DC-07)
	var reg := DataRegistry.new()
	reg.set_file("cultivation_realms", {"realms": [
		{"id": "r0", "name": "R0", "stage_names": ["Early", "Late"]},
		{"id": "r1", "name": "R1", "stage_names": ["Low", "High"]}
	]})
	reg.set_file("items_artifacts", {
		"grades": [{"id": "g0"}, {"id": "g1"}],
		"tiers": [{"id": "t0"}, {"id": "t1"}]
	})
	reg.set_file("items_cong_phap", {"tiers": [{"id": "c0", "rank": 0}, {"id": "c1", "rank": 1}]})
	var gd := GameData.new()
	gd.setup(reg)
	assert_eq(gd.realm(-5)["id"], "r0", "realm negative clamps to 0")
	assert_eq(gd.realm(99)["id"], "r1", "realm oversized clamps to last")
	assert_eq(gd.realm_label(-5, -2), "R0 Early", "realm_label negative clamps")
	assert_eq(gd.realm_label(99, 99), "R1 High", "realm_label oversized clamps")
	assert_eq(gd.artifact_grade(-5)["id"], "g0", "artifact_grade negative clamps")
	assert_eq(gd.artifact_grade(99)["id"], "g1", "artifact_grade oversized clamps")
	assert_eq(gd.artifact_tier(-5)["id"], "t0", "artifact_tier negative clamps")
	assert_eq(gd.artifact_tier(99)["id"], "t1", "artifact_tier oversized clamps")
	assert_eq(gd.cong_phap_tier(-5)["id"], "c0", "cong_phap_tier negative clamps")
	assert_eq(gd.cong_phap_tier(99)["id"], "c1", "cong_phap_tier oversized clamps")

	# Part 2: Empty arrays & missing files (AC-DC-08a)
	var empty_reg := DataRegistry.new()
	empty_reg.set_file("cultivation_realms", {"realms": []})
	empty_reg.set_file("items_artifacts", {"grades": [], "tiers": []})
	empty_reg.set_file("items_cong_phap", {"tiers": []})
	empty_reg.set_file("events_budgets", {"per_realm": {}})
	var gd_empty := GameData.new()
	gd_empty.setup(empty_reg)
	for i in [-1, 0, 5]:
		assert_eq(gd_empty.realm(i), {}, "empty realm(%d) returns {}" % i)
		assert_eq(gd_empty.stage_count(i), 0, "empty stage_count(%d) returns 0" % i)
		assert_eq(gd_empty.realm_budget(i), {}, "empty realm_budget(%d) returns {}" % i)
		assert_eq(gd_empty.artifact_grade(i), {}, "empty artifact_grade(%d) returns {}" % i)
		assert_eq(gd_empty.artifact_tier(i), {}, "empty artifact_tier(%d) returns {}" % i)
		assert_eq(gd_empty.cong_phap_tier(i), {}, "empty cong_phap_tier(%d) returns {}" % i)
		for s in [-1, 0, 5]:
			assert_eq(gd_empty.realm_label(i, s), "", "empty realm_label(%d,%d) returns ''" % [i, s])

	# Part 3: Records omitting expected keys + explicit JSON null values (AC-DC-08b)
	var partial_reg := DataRegistry.new()
	partial_reg.set_file("cultivation_realms", {"realms": [{"extra": 1}]})
	partial_reg.set_file("character_attributes", {"grade_bands": [{}], "thien_phu": [{}]})
	partial_reg.set_file("character_elements", {"elements": {"hoa": {}}, "variants": [{}]})
	partial_reg.set_file("character_stat_labels", {"labels": null, "precision_overrides": null, "precision_by_unit": null})
	partial_reg.set_file("items_treasures", {"treasures": [{}]})
	partial_reg.set_file("items_cong_phap", {"tiers": [{}], "templates": [{}]})
	partial_reg.set_file("dao_do_capabilities", {"capabilities": [{}]})
	partial_reg.set_file("events_budgets", {"per_realm": null})
	var gd_part := GameData.new()
	gd_part.setup(partial_reg)
	assert_eq(gd_part.realm(0), {"extra": 1}, "partial realm returned safely")
	assert_eq(gd_part.realm_index_by_name("Anything"), -1, "realm_index_by_name missing name")
	assert_eq(gd_part.stage_count(0), 0, "stage_count missing stage_names")
	assert_eq(gd_part.realm_label(0, 0), "", "realm_label missing name/stage_names")
	assert_eq(gd_part.grade_name(50.0), "", "grade_name missing max/name")
	assert_eq(gd_part.treasure("x"), {}, "treasure missing id")
	assert_eq(gd_part.stat_name("x"), "x", "stat_name missing id/name and null labels")
	assert_eq(gd_part.element_name("hoa"), "hoa", "element_name missing name")
	assert_eq(gd_part.element_label("hoa"), "hoa", "element_label missing name/name_en")
	assert_eq(gd_part.cong_phap_tier_rank("hoang"), -1, "cong_phap_tier_rank missing id/rank")
	assert_eq(gd_part.capability(1), {}, "capability missing id")
	assert_eq(gd_part.tech_template("t1"), {}, "tech_template missing id")
	assert_eq(gd_part.realm_budget(0), {}, "realm_budget missing id/null per_realm")


func test_cong_phap_tier_rank_returns_minus_one_for_unknown() -> void:
	var reg := DataRegistry.new()
	reg.set_file("items_cong_phap", {"tiers": [
		{"id": "hoang", "rank": 0},
		{"id": "huyen", "rank": 1}
	]})
	var gd := GameData.new()
	gd.setup(reg)
	assert_eq(gd.cong_phap_tier_rank("hoang"), 0, "hoang is rank 0")
	assert_eq(gd.cong_phap_tier_rank("huyen"), 1, "huyen is rank 1")
	assert_eq(gd.cong_phap_tier_rank("nonexistent"), -1, "unknown returns -1 (AC-DC-19)")


func test_stat_precision_priority_and_positive_guard() -> void:
	var reg_a := DataRegistry.new()
	reg_a.set_file("character_stat_labels", {
		"precision_overrides": {"a": 1, "bad_zero": 0, "bad_neg": -0.5, "bad_str": "x"},
		"precision_by_unit": {"pct": 0.1, "flat": 0.5, "bad_unit": 0.0},
		"labels": {"a": {"unit": "pct"}, "b": {"unit": "pct"}, "c": {}, "d": {"unit": "custom"}, "e": {"unit": "bad_unit"}}
	})
	var gd_a := GameData.new()
	gd_a.setup(reg_a)
	assert_eq(gd_a.stat_precision("a"), 1.0, "override beats unit")
	assert_eq(gd_a.stat_precision("b"), 0.1, "unit pct")
	assert_eq(gd_a.stat_precision("c"), 0.5, "missing unit defaults to flat")
	assert_eq(gd_a.stat_precision("d"), 0.01, "unmapped unit falls back to 0.01")
	assert_eq(gd_a.stat_precision("bad_zero"), 0.01, "zero override falls back to 0.01")
	assert_eq(gd_a.stat_precision("bad_neg"), 0.01, "negative override falls back to 0.01")
	assert_eq(gd_a.stat_precision("bad_str"), 0.01, "non-numeric override falls back to 0.01")
	assert_eq(gd_a.stat_precision("e"), 0.01, "zero unit precision falls back to 0.01")

	var reg_b := DataRegistry.new()
	reg_b.set_file("character_stat_labels", {"precision_overrides": {}, "precision_by_unit": {"pct": 0.1}, "labels": {}})
	var gd_b := GameData.new()
	gd_b.setup(reg_b)
	assert_eq(gd_b.stat_precision("z"), 0.01, "missing flat unit falls back to 0.01")


func test_formatting_helpers_and_linear_lookups() -> void:
	var reg := DataRegistry.new()
	reg.set_file("character_attributes", {
		"thien_phu": [{"id": "ngo_tinh", "name": "Ngộ tính"}],
		"grade_bands": [
			{"name": "Hạ", "max": 30},
			{"name": "Trung", "max": 60},
			{"name": "Thiên", "max": 100}
		]
	})
	reg.set_file("character_stat_labels", {"labels": {
		"ngo_tinh": {"name": "wrong_fallback", "unit": "flat"},
		"safe_failure": {"name": "Safe failure", "unit": "flag"},
		"cultivation_speed_pct": {"name": "tu luyện speed", "unit": "pct"},
		"lifespan_years": {"name": "thọ nguyên", "unit": "years"},
		"custom_stat": {"name": "Custom", "unit": "weird"}
	}})
	reg.set_file("character_elements", {
		"elements": {"hoa": {"name": "Hỏa", "name_en": "Fire"}},
		"variants": [{"id": "bang", "name": "Băng", "name_en": "Ice"}]
	})
	reg.set_file("cultivation_realms", {"realms": [{"id": "truc_co", "name": "Trúc Cơ"}]})
	reg.set_file("items_treasures", {"treasures": [{"id": "linh_qua", "power": 5}]})
	reg.set_file("dao_do_capabilities", {"capabilities": [{"id": 7.0, "name": "Thai Tức"}]})

	var gd := GameData.new()
	gd.setup(reg)

	assert_eq(gd.stat_name("ngo_tinh"), "Ngộ tính", "thien_phu beats labels")
	assert_eq(gd.stat_name("cultivation_speed_pct"), "tu luyện speed", "stat_name from labels")
	assert_eq(gd.stat_name("unknown_key"), "unknown_key", "stat_name raw fallback")
	assert_eq(gd.format_mod("safe_failure", 1.0), "Safe failure", "flag format")
	assert_eq(gd.format_mod("lifespan_years", 20.0), "+20 years thọ nguyên", "years format")
	assert_eq(gd.format_mod("cultivation_speed_pct", 0.0), "+0% tu luyện speed", "zero pct")
	assert_eq(gd.format_mod("cultivation_speed_pct", 1.25), "+1.3% tu luyện speed", "half away from zero")
	assert_eq(gd.format_mod("cultivation_speed_pct", -1.26), "-1.3% tu luyện speed", "negative pct")
	assert_eq(gd.format_mod("ngo_tinh", 0.05), "+0.05 Ngộ tính", "small positive flat")
	assert_eq(gd.format_mod("ngo_tinh", -0.05), "-0.05 Ngộ tính", "small negative flat")
	assert_eq(gd.format_mod("custom_stat", 3.0), "+3 Custom", "unknown unit flat fallback")

	assert_eq(gd.grade_name(1.0), "Hạ", "grade 1")
	assert_eq(gd.grade_name(30.0), "Hạ", "grade 30")
	assert_eq(gd.grade_name(30.1), "Trung", "grade 30.1")
	assert_eq(gd.grade_name(100.0), "Thiên", "grade 100")
	assert_eq(gd.grade_name(120.0), "Thiên", "grade 120")
	assert_eq(gd.grade_name(NAN), "", "grade NAN returns empty string")

	assert_eq(gd.element_name("hoa"), "Hỏa", "base element name")
	assert_eq(gd.element_name("bang"), "Băng", "variant element name")
	assert_eq(gd.element_name("unknown"), "unknown", "unknown element name")
	assert_eq(gd.element_label("hoa"), "Fire [Hỏa]", "base element label")
	assert_eq(gd.element_label("bang"), "Ice [Băng]", "variant element label")
	assert_eq(gd.element_label("unknown"), "unknown", "unknown element label")

	assert_eq(gd.realm_index_by_name("Trúc Cơ"), 0, "realm_index_by_name known")
	assert_eq(gd.realm_index_by_name("None"), -1, "realm_index_by_name unknown")
	assert_eq(gd.treasure("linh_qua")["power"], 5, "treasure known")
	assert_eq(gd.treasure("none"), {}, "treasure unknown")
	assert_eq(gd.capability(7)["name"], "Thai Tức", "capability float id 7.0 matched as int 7")
	assert_eq(gd.capability(99), {}, "capability unknown")


func test_game_data_freeze_seals_registry_and_all_ten_indexes() -> void:
	var reg := DataRegistry.new()
	reg.set_file("cultivation_realms", {"realms": [{"id": "r0", "name": "R0", "stage_names": ["S0"]}]})
	reg.set_file("items_herbs", {"herbs": [{"id": "h0", "tags": ["a"]}]})
	var gd := GameData.new()
	gd.setup(reg)
	assert_false(gd.is_frozen(), "not frozen initially")
	gd.freeze()
	assert_true(gd.is_frozen(), "gd frozen")
	assert_true(gd.registry.is_frozen(), "registry frozen")
	assert_true((gd.herb("h0")["tags"] as Array).is_read_only(), "nested array inside indexed record frozen")
	for idx in [gd._realm_index, gd._herbs, gd._recipes, gd._materials, gd._artifact_bases,
			gd._named_items, gd._variants, gd._origins, gd._archetypes, gd._place_types]:
		assert_true((idx as Dictionary).is_read_only(), "index dictionary is read-only")


func test_terminal_main_apply_override_and_fail_fast_exit_codes() -> void:
	var reg := DataRegistry.new()
	reg.set_file("combat_rules", {"fight_engine": {"enabled": true, "mode": "full", "limit": 10}})
	var gd := GameData.new()
	gd.setup(reg)

	assert_eq(TerminalMain.apply_override(gd, "combat_rules.fight_engine.enabled=false"), "", "valid bool override")
	assert_eq(gd.combat()["fight_engine"]["enabled"], false, "override applied in memory")
	assert_eq(TerminalMain.apply_override(gd, "combat_rules.fight_engine.mode=fast"), "", "bare word allowed for string key")
	assert_eq(gd.combat()["fight_engine"]["mode"], "fast", "string override applied")
	assert_eq(TerminalMain.apply_override(gd, "combat_rules.fight_engine.limit=25"), "", "numeric override allowed")
	assert_eq(int(gd.combat()["fight_engine"]["limit"]), 25, "numeric override applied")

	# Rejections
	assert_true(TerminalMain.apply_override(gd, "combat_rules.fight_engine.enabled=flase") != "", "typo bool string rejected")
	assert_true(TerminalMain.apply_override(gd, "bad_syntax") != "", "bad syntax rejected")
	assert_true(TerminalMain.apply_override(gd, "no_such_file.k=1") != "", "unknown file rejected without warning")
	assert_true(TerminalMain.apply_override(gd, "combat_rules.fight_engine.missing=1") != "", "unknown nested key rejected")

	gd.freeze()
	assert_true(TerminalMain.apply_override(gd, "combat_rules.fight_engine.enabled=true") != "", "frozen GameData rejects override")

	# Fail-fast exit code 1 on broken --data-dir and trailing --set
	var bad_dir: String = _make_tmp_dir("term_bad")
	_write_text(bad_dir.path_join("ui_hud.json"), "{broken")
	assert_eq(TerminalMain.run(PackedStringArray(["--data-dir", bad_dir])), 1, "broken --data-dir exits 1")
	assert_eq(TerminalMain.run(PackedStringArray(["--data-dir"])), 1, "trailing --data-dir exits 1")
	assert_eq(TerminalMain.run(PackedStringArray(["--set"])), 1, "trailing --set exits 1")
