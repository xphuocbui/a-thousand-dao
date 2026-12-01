extends DaoTestSuite
## Unit tests for Story m3-l10n-001 AC-2 (AC-L10N-05):
## - tools/l10n/sync_glossary.py --check
## - tools/l10n/lint_glossary.py clean repo pass (K_collision == 0)
## - Synthetic negative fixtures for EVERY collision rule C1..C10
## - Positive exemption checks (tu vi, Luyện khí phòng, Khởi Nguyên notable, Sealed Meridian)
## - Hard key-immutability failures on mutating combat_effects.json (474) or ui_hud.json effect_icons (168)

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_glossary_lint_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
	var abs_p: String = ProjectSettings.globalize_path(rel)
	DirAccess.make_dir_recursive_absolute(abs_p)
	_tmp_dirs.append(abs_p)
	return abs_p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for fname in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(fname))
	DirAccess.remove_absolute(dir_path)


static func _write_json(abs_path: String, payload: Variant) -> void:
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert(f != null, "failed to open %s" % abs_path)
	f.store_string(JSON.stringify(payload, "  "))
	f.flush()
	f.close()


func _run_python(args: Array[String]) -> Dictionary:
	var full_args: PackedStringArray = PackedStringArray(["-I"])
	for a in args:
		full_args.append(a)
	var out: Array = []
	var code: int = OS.execute("python", full_args, out, true)
	return {"code": code, "output": "\n".join(out)}


func _script_path(rel: String) -> String:
	return ProjectSettings.globalize_path("res://" + rel)


func test_sync_glossary_and_lint_glossary_pass_on_clean_repo() -> void:
	var sync_res: Dictionary = _run_python([_script_path("tools/l10n/sync_glossary.py"), "--check"])
	assert_eq(int(sync_res.code), 0, "sync_glossary.py --check passed:\n%s" % str(sync_res.output))

	var lint_res: Dictionary = _run_python([_script_path("tools/l10n/lint_glossary.py"), "--json"])
	assert_eq(int(lint_res.code), 0, "lint_glossary.py passed on clean repo:\n%s" % str(lint_res.output))
	var parsed: Variant = JSON.parse_string(str(lint_res.output))
	assert_true(parsed is Dictionary, "lint_glossary.py --json returns valid JSON object")
	assert_true(bool((parsed as Dictionary).get("ok", false)), "ok == true")
	assert_eq(int((parsed as Dictionary).get("k_collision", -1)), 0, "K_collision == 0 on clean repo")


func test_lint_glossary_honors_exemptions_and_valid_tu_vi() -> void:
	var tmp: String = _make_tmp_dir("exempt")
	var fx_path: String = tmp.path_join("positive_exemptions.json")
	_write_json(fx_path, {
		"entries": [
			{"key": "ui.stat.tu_vi", "text": "Tốc độ tu vi tăng 10%"},
			{"key": "building.lkp", "text": "Luyện khí phòng cấp 2"},
			{"key": "dao_do.notable.kn", "text": "Khởi Nguyên", "context": "dao_do_notable"},
			{"key": "status.sealed_meridian", "text": "Sealed Meridian blocks healing"},
			{"key": "ui.dev.sentinel", "text": "Fallback [MISSING:ui.demo.key]"},
			{"key": "ui.tech.layer", "text": "Tầng 3", "msgctxt": "tech_layer", "dual_context": true},
			{"key": "ui.sect.chan_truyen", "text": "Chân truyền đệ tử", "msgctxt": "sect_rank"},
			{"key": "ui.item.chan_truyen", "text": "Chân truyền bí tịch", "msgctxt": "item_provenance"},
			{"key": "ui.elem.fire", "text": "Fire (Hỏa)"},
		],
	})
	var res: Dictionary = _run_python([_script_path("tools/l10n/lint_glossary.py"), "--fixture", fx_path, "--json"])
	assert_eq(int(res.code), 0, "exemptions & valid entries pass cleanly:\n%s" % str(res.output))
	var parsed: Dictionary = JSON.parse_string(str(res.output))
	assert_eq(int(parsed.get("k_collision", -1)), 0, "K_collision == 0 for valid exemptions")


func test_lint_glossary_catches_every_rule_c1_through_c10_on_negative_fixtures() -> void:
	var tmp: String = _make_tmp_dir("c1_c10")
	var cases := [
		["C1", {"text": "luyện khí success +5%"}],
		["C2", {"text": "Requires Kim Đan realm or higher."}],
		["C3", {"text": "Open the Kinh Mạch Đồ to spend points."}],
		["C4", {"text": "Reset nodes back to Khởi Nguyên root."}],
		["C5", {"text": "Explore the ancient secret realm."}],
		["C6", {"key": "ui.tech.layer", "text": "Tầng 3", "msgctxt": "", "dual_context": true}],
		["C7", {"key": "event.co_duyen.title", "text": "Lucky Encounter (kỳ ngộ)"}],
		["C8", {"key": "ui.sect.chan_truyen", "text": "Chân truyền đệ tử", "msgctxt": ""}],
		["C9", {"text": "Restores huyet and linh luc across canh gioi and tho nguyen"}],
		["C10", {"text": "Affinity: Fire [Hỏa]"}],
	]

	for row in cases:
		var expected_rule: String = str(row[0])
		var payload: Dictionary = row[1]
		var fx_path: String = tmp.path_join("neg_%s.json" % expected_rule.to_lower())
		_write_json(fx_path, payload)
		var res: Dictionary = _run_python([_script_path("tools/l10n/lint_glossary.py"), "--fixture", fx_path, "--json"])
		assert_true(int(res.code) != 0, "fixture %s must fail non-zero" % expected_rule)
		var parsed: Dictionary = JSON.parse_string(str(res.output))
		var found_rules: Array = []
		for v in Array(parsed.get("violations", [])):
			if v is Dictionary:
				found_rules.append(str((v as Dictionary).get("rule", "")))
		assert_true(found_rules.has(expected_rule),
			"fixture %s must report exact rule ID (got %s)" % [expected_rule, str(found_rules)])

	# C9 individual token verification: huyet, linh luc, canh gioi, tho nguyen all fail C9 independently
	for bad_tok in ["huyet", "linh luc", "canh gioi", "tho nguyen"]:
		var fx_tok: String = tmp.path_join("neg_c9_%s.json" % bad_tok.replace(" ", "_"))
		_write_json(fx_tok, {"text": "Stat: " + bad_tok})
		var tok_res: Dictionary = _run_python([_script_path("tools/l10n/lint_glossary.py"), "--fixture", fx_tok, "--json"])
		assert_true(int(tok_res.code) != 0, "C9 rejects unaccented '%s'" % bad_tok)
		var tok_parsed: Dictionary = JSON.parse_string(str(tok_res.output))
		var tok_rules: Array = Array(tok_parsed.get("violations", [])).map(func(v): return str((v as Dictionary).get("rule", "")))
		assert_true(tok_rules.has("C9"), "C9 reported for '%s' (got %s)" % [bad_tok, str(tok_rules)])


func test_lint_glossary_enforces_combat_effects_and_effect_icons_key_immutability() -> void:
	var tmp: String = _make_tmp_dir("immut")

	# 1. Mutate a single key in a temp copy of combat_effects.json
	var ce_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/combat_effects.json"))
	var effects: Dictionary = ce_raw["effects"]
	var first_key: String = str(effects.keys()[0])
	var saved_val: Variant = effects[first_key]
	effects.erase(first_key)
	effects[first_key + " (VI)"] = saved_val
	var bad_ce_path: String = tmp.path_join("combat_effects_mutated.json")
	_write_json(bad_ce_path, ce_raw)

	var ce_res: Dictionary = _run_python([
		_script_path("tools/l10n/lint_glossary.py"),
		"--combat-effects", bad_ce_path,
		"--json",
	])
	assert_true(int(ce_res.code) != 0, "mutated combat_effects.json key triggers hard failure")
	var ce_parsed: Dictionary = JSON.parse_string(str(ce_res.output))
	var ce_rules: Array = Array(ce_parsed.get("violations", [])).map(func(v): return str((v as Dictionary).get("rule", "")))
	assert_true(ce_rules.has("KEY_IMMUTABILITY"), "KEY_IMMUTABILITY reported for combat_effects.json")

	# 2. Mutate a single key in a temp copy of ui_hud.json:fight_screen.effect_icons
	var hud_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/ui_hud.json"))
	var icons: Dictionary = hud_raw["fight_screen"]["effect_icons"]
	var icon_key: String = ""
	for k in icons.keys():
		if not str(k).begins_with("_"):
			icon_key = str(k)
			break
	assert_true(icon_key != "", "found non-doc effect_icons key")
	var icon_val: Variant = icons[icon_key]
	icons.erase(icon_key)
	icons[icon_key + "_renamed"] = icon_val
	var bad_hud_path: String = tmp.path_join("ui_hud_mutated.json")
	_write_json(bad_hud_path, hud_raw)

	var hud_res: Dictionary = _run_python([
		_script_path("tools/l10n/lint_glossary.py"),
		"--ui-hud", bad_hud_path,
		"--json",
	])
	assert_true(int(hud_res.code) != 0, "mutated effect_icons key triggers hard failure")
	var hud_parsed: Dictionary = JSON.parse_string(str(hud_res.output))
	var hud_rules: Array = Array(hud_parsed.get("violations", [])).map(func(v): return str((v as Dictionary).get("rule", "")))
	assert_true(hud_rules.has("KEY_IMMUTABILITY"), "KEY_IMMUTABILITY reported for ui_hud.json effect_icons")
