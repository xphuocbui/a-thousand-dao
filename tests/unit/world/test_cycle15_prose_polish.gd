extends DaoTestSuite
## Cycle 15 Lane C15-4 regression suite: World History & Cast Bio prose polish.
##
## Covers:
## 1. P2-4a: `strip_vi_item_paren_if_en` & `localize_item_name_clean` eliminate
##    `"Flag of the Ecliptic (Hoàng Đạo Kỳ)"` VI parenthetical leaks in EN bios.
## 2. P2-4b: `align_sect_named_artifacts_en` keeps EN/VI sect entity parity when
##    named artifacts embed a sect name in VI (e.g. `Băng Tâm Các Sương Ấn`).
## 3. P2-5a: Zero `"crisp ... crisp"` duplicate adjectives and zero
##    `"victory over ... fell into hand"` across `duel_win` memories & JSON banks.
## 4. P2-5b & Bonus #7: Concrete arc-climax wording, non-weather opener ratio `>= 25%`,
##    expanded `tick_death` / `seclusion_insight` / `holy_pilgrimage` / `ruin_pilgrimage`
##    / `grand_concoction` / `sect_phrases.inline` pools, EN/VI scene parity across
##    headline kinds, and strict EN<->VI `prose_composer.json` schema/key parity.

const _QCL10n := preload("res://src/gameplay/session/query_chronicle_l10n.gd")
const _ProseComposer := preload("res://src/gameplay/world/prose_composer.gd")

const _EN_JSON_PATH := "res://assets/data/l10n/en/prose_composer.json"
const _VI_JSON_PATH := "res://assets/data/l10n/vi/prose_composer.json"
const _VI_DIACRITICS := "ăâđêôơưĂÂĐÊÔƠƯàáạảãầấậẩẫằắặẳẵèéẹẻẽềếệểễìíịỉĩòóọỏõồốộổỗờớợởỡùúụủũừứựửữỳýỵỷỹÀÁẠẢÃẦẤẬẨẪẰẮẶẲẴÈÉẸẺẼỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕỒỐỘỔỖỜỚỢỞỠÙÚỤỦŨỪỨỰỬỮỲÝỴỶỸ"


static func _loc_for(code: String) -> Loc:
	var cfg := {"enabled_locales": ["vi", "en"], "default_fallback_locale": code, "strict_missing_markers": true}
	var loc := Loc.new(cfg, TranslationDomain.new())
	loc.set_locale(code)
	return loc


static func _load_json(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _has_vi_diacritic(s: String) -> bool:
	for i in s.length():
		if _VI_DIACRITICS.contains(s.substr(i, 1)):
			return true
	return false


static func _extract_slots(s: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.new()
	re.compile("\\{[a-z_]+\\}")
	for m in re.search_all(s):
		var tok: String = m.get_string()
		if not out.has(tok):
			out.append(tok)
	out.sort()
	return out


func _check_tree_parity(eo: Variant, vo: Variant, path: String, errs: Array[String]) -> void:
	if typeof(eo) != typeof(vo):
		errs.append("TYPE %s: %d vs %d" % [path, typeof(eo), typeof(vo)])
		return
	if eo is Dictionary:
		var ed: Dictionary = eo as Dictionary
		var vd: Dictionary = vo as Dictionary
		if ed.size() != vd.size():
			errs.append("DICT_SIZE %s: %d vs %d" % [path, ed.size(), vd.size()])
			return
		for k in ed:
			if not vd.has(k):
				errs.append("MISSING_VI_KEY %s.%s" % [path, str(k)])
				continue
			_check_tree_parity(ed[k], vd[k], "%s.%s" % [path, str(k)], errs)
	elif eo is Array:
		var ea: Array = eo as Array
		var va: Array = vo as Array
		if ea.size() != va.size():
			errs.append("ARRAY_LEN %s: %d vs %d" % [path, ea.size(), va.size()])
			return
		for i in ea.size():
			_check_tree_parity(ea[i], va[i], "%s[%d]" % [path, i], errs)
	elif eo is String:
		var es: String = eo as String
		var vs: String = vo as String
		if _extract_slots(es) != _extract_slots(vs):
			errs.append("SLOTS %s: %s vs %s" % [path, str(_extract_slots(es)), str(_extract_slots(vs))])


func test_p2_4a_strip_vi_item_paren_in_en_and_preserve_vi() -> void:
	var raw_item: String = "Flag of the Ecliptic (Hoàng Đạo Kỳ)"
	var stripped: String = _QCL10n.strip_vi_item_paren_if_en(raw_item, true)
	assert_eq(stripped, "Flag of the Ecliptic")
	assert_false(_has_vi_diacritic(stripped), "EN item name must contain zero VI diacritics")

	var raw_line: String = "The legendary artifact Flag of the Ecliptic (Hoàng Đạo Kỳ) passed from Tô Tinh Nghi to Thẩm Bắc Thần."
	var clean_line: String = _QCL10n.strip_vi_item_paren_if_en(raw_line, true)
	assert_eq(clean_line, "The legendary artifact Flag of the Ecliptic passed from Tô Tinh Nghi to Thẩm Bắc Thần.")
	assert_false(clean_line.contains("Hoàng Đạo Kỳ"), "Fallback artifact line must strip VI parenthetical in EN")
	assert_eq(_QCL10n.strip_vi_item_paren_if_en(raw_item, false), raw_item, "VI text must remain untouched")

	var clean_via_helper: String = _QCL10n.localize_item_name_clean(raw_item, null, "en")
	assert_eq(clean_via_helper, "Flag of the Ecliptic")
	assert_false(_has_vi_diacritic(clean_via_helper))


func test_p2_4b_align_sect_named_artifacts_en_parity() -> void:
	var db := WorldDB.new()
	db.put("sects", {"id": "s_bt", "name": "Băng Tâm Các"})
	db.put("sects", {"id": "s_nm", "name": "Nhã Môn"})

	var ev_bt := {"id": "e244618", "sects": ["s_bt"]}
	var en_in: String = "Sở Ngọc Hồ and Giang Khải settled possession of Frost Seal of the Pavilion in a stark final contest."
	var en_out: String = _QCL10n.align_sect_named_artifacts_en(en_in, ev_bt, db, true)
	assert_true(en_out.contains("Băng Tâm Các"), "EN must keep proper sect name Băng Tâm Các when event references it")
	assert_false(en_out.contains("of the Pavilion"))

	var ev_other := {"id": "e_other", "sects": []}
	assert_eq(
		_QCL10n.align_sect_named_artifacts_en(en_in, ev_other, db, true),
		en_in,
		"Events that do not reference Băng Tâm Các must stay unchanged"
	)

	var ev_nm := {"id": "e_nm", "sects": ["s_nm"]}
	var en_fan: String = _QCL10n.align_sect_named_artifacts_en("She seized Fan of the Gracious Door.", ev_nm, db, true)
	assert_eq(en_fan, "She seized Fan of Nhã Môn.")
	assert_eq(_QCL10n.align_sect_named_artifacts_en(en_in, ev_bt, db, false), en_in, "VI must remain untouched")


func test_p2_4b_headline_en_vi_scene_parity_across_kinds() -> void:
	var loc_en: Loc = _loc_for("en")
	var loc_vi: Loc = _loc_for("vi")

	var cases := [
		["arc_climax", {"actor": "Hoa Triêu Dương", "target": "Khâu Sương", "family": "relic_scramble", "stage": 4, "item": "Gold-Sand Sword"}],
		["artifact_chronicle", {"actor": "Sử Phương", "target": "Phương Đoạn Vũ", "item": "Contract Seal of the Valley", "outcome": "looted"}],
		["coloc_duel", {"actor": "Mạnh Dạ Vũ", "target": "Tuyên Khuê", "outcome": "lethal", "lethal": true}],
		["sect_succession", {"actor": "Thượng Quan Hoành", "sect": "Chân Kim Các", "kind": "succession"}],
		["sect_schism", {"sect": "Lạc Hà Tông", "other_sect": "Chân Đỉnh Cốc", "kind": "schism"}],
		["war_declared", {"sect": "Tùng Đào Cung", "other_sect": "Lạc Hà Tông"}],
		["war_ended", {"sect": "Thính Vũ Lâu", "other_sect": "Thiên Xu Tông", "outcome": "truce"}],
		["ruin_formed", {"place": "Vẫn Tinh Khoáng"}],
		["lineage_founded", {"actor": "Bách Lý Huyền", "lineage": "Bách Lý", "kind": "blood"}],
		["great_power_shift", {"sect": "Tinh Hỏa Môn", "kind": "tier_up"}],
		["dynamic_era_shift", {"era": "waning_qi"}],
		["milestone_outcome", {"actor": "Văn Tang Chỉ", "kind": "seclusion_trial", "outcome": "seclusion_insight"}],
	]
	for idx in cases.size():
		var pair: Array = cases[idx] as Array
		var cid: String = str(pair[0])
		var slots: Dictionary = pair[1] as Dictionary
		var eid: String = "c15_parity_%s_%d" % [cid, idx]
		var en_res: Dictionary = _ProseComposer.compose_debug_indices(loc_en, cid, slots, eid, "en", {})
		var vi_res: Dictionary = _ProseComposer.compose_debug_indices(loc_vi, cid, slots, eid, "vi", {})
		var en_ids: Dictionary = en_res.get("template_ids", {}) as Dictionary
		var vi_ids: Dictionary = vi_res.get("template_ids", {}) as Dictionary
		assert_false(str(en_res.get("text", "")).is_empty(), "%s EN empty" % cid)
		assert_false(str(vi_res.get("text", "")).is_empty(), "%s VI empty" % cid)
		for tid_key in ["comp_id", "echo_try", "grammar_idx", "opener_idx", "frame_bank_idx", "core_idx", "coda_idx", "coda_lead_idx", "inflect_idx", "cause_idx", "loc_rel_idx", "sect_rel_idx", "coda_direction"]:
			assert_eq(en_ids.get(tid_key, -999), vi_ids.get(tid_key, -998), "%s EN/VI %s mismatch" % [cid, tid_key])


func test_p2_5a_no_crisp_duplicate_or_fell_into_hand_memory_bugs() -> void:
	var en_rec: Dictionary = _load_json(_EN_JSON_PATH)["records"] as Dictionary
	var duel_cores: Array = en_rec["cores_memory_entry"]["duel_win"] as Array
	var duel_infl: Array = en_rec["inflections_memory"]["duel_win"] as Array
	for c_v in duel_cores:
		var cs: String = str(c_v).to_lower()
		assert_false(cs.contains("fell into hand"), "Memory core must not say 'fell into hand': %s" % cs)
		assert_false(cs.contains("crisp"), "duel_win memory core must not repeat 'crisp': %s" % cs)
		for i_v in duel_infl:
			var combined: String = "%s, %s" % [cs, str(i_v).to_lower()]
			assert_true(combined.count("crisp") <= 1, "Duplicate 'crisp' in duel_win memory: %s" % combined)
			assert_true(combined.count("sharp") <= 1, "Duplicate 'sharp' in duel_win memory: %s" % combined)

	var loss_cores: Array = en_rec["cores_memory_entry"]["duel_loss"] as Array
	var loss_infl: Array = en_rec["inflections_memory"]["duel_loss"] as Array
	for lc_v in loss_cores:
		for li_v in loss_infl:
			var combined_l: String = "%s, %s" % [str(lc_v).to_lower(), str(li_v).to_lower()]
			assert_true(combined_l.count("bitter") <= 1, "Duplicate 'bitter' in duel_loss memory: %s" % combined_l)

	var en_raw: String = FileAccess.get_file_as_string(_EN_JSON_PATH).to_lower()
	assert_false(en_raw.contains("fell into hand"))
	assert_false(en_raw.contains("crisp"))


func test_p2_5b_concrete_arc_climaxes_and_non_weather_opener_ratio() -> void:
	var en_rec: Dictionary = _load_json(_EN_JSON_PATH)["records"] as Dictionary
	var def4: Array = en_rec["cores_arc_stage"]["default.4"] as Array
	var banned_vague := [
		"closed a memorable personal chapter",
		"closed a contested chapter",
		"closed a defining chapter",
		"sealed the outcome of seasons of struggle",
		"settled an arduous karmic thread",
		"resonant final verdict",
		"personal saga",
		"karmic entanglement",
	]
	for line_v in def4:
		var low: String = str(line_v).to_lower()
		for bv in banned_vague:
			assert_false(low.contains(bv), "Vague arc climax phrase '%s' left in: %s" % [bv, low])

	var grammars: Dictionary = en_rec["grammars"] as Dictionary
	for gk in grammars:
		var arr: Array = grammars[gk] as Array
		var direct_n: int = 0
		var non_frame_n: int = 0
		for pat_v in arr:
			var ps: String = str(pat_v)
			if ps.begins_with("{core}"):
				direct_n += 1
			if not ps.begins_with("{frame}"):
				non_frame_n += 1
		assert_true(direct_n >= 2, "grammars.%s must have >= 2 direct {core}-first variants (got %d)" % [str(gk), direct_n])
		var nf_ratio: float = float(non_frame_n) / float(maxi(1, arr.size()))
		assert_true(nf_ratio >= 0.30, "grammars.%s non-frame opener ratio %.2f < 0.30" % [str(gk), nf_ratio])

	var fbs: Array = en_rec["frame_banks"] as Array
	var total_w: int = 0
	var non_weather_w: int = 0
	var priv_total_w: int = 0
	var priv_non_weather_w: int = 0
	for bi in fbs.size():
		var bd: Dictionary = fbs[bi] as Dictionary
		var w: int = int(bd.get("weight", 1))
		var is_non_weather: bool = bi in [0, 5, 7, 12, 13, 14]
		total_w += w
		if is_non_weather:
			non_weather_w += w
		if bi != 0 and not bool(bd.get("exterior_rumor", false)):
			priv_total_w += w
			if is_non_weather:
				priv_non_weather_w += w
	assert_true(float(non_weather_w) / float(maxi(1, total_w)) >= 0.50, "Overall frame_banks non-weather weight should be >= 50%")
	assert_true(float(priv_non_weather_w) / float(maxi(1, priv_total_w)) >= 0.40, "Private frame_banks non-weather weight should be >= 40%")


func test_bonus7_expanded_pools_and_strict_json_schema_parity() -> void:
	var en_doc: Dictionary = _load_json(_EN_JSON_PATH)
	var vi_doc: Dictionary = _load_json(_VI_JSON_PATH)
	assert_eq(int(en_doc.get("schema_version", -1)), 1)
	assert_eq(int(vi_doc.get("schema_version", -1)), 1)
	assert_eq(str(en_doc.get("domain", "")), "prose_composer")
	assert_eq(str(vi_doc.get("domain", "")), "prose_composer")

	var errs: Array[String] = []
	_check_tree_parity(en_doc["records"], vi_doc["records"], "records", errs)
	assert_eq(errs.size(), 0, "EN/VI prose_composer.json parity errors: %s" % str(errs))

	var en_rec: Dictionary = en_doc["records"] as Dictionary
	assert_true((en_rec["sect_phrases"]["inline"] as Array).size() >= 32, "sect_phrases.inline must be >= 32")
	assert_true((en_rec["cores_milestone_outcome"]["seclusion_insight"] as Array).size() >= 90, "seclusion_insight must be >= 90")
	assert_true((en_rec["cores_milestone_outcome"]["holy_pilgrimage"] as Array).size() >= 50, "holy_pilgrimage must be >= 50")
	assert_true((en_rec["cores_milestone_outcome"]["ruin_pilgrimage"] as Array).size() >= 50, "ruin_pilgrimage must be >= 50")
	assert_true((en_rec["cores_milestone_outcome"]["grand_concoction"] as Array).size() >= 40, "grand_concoction must be >= 40")

	assert_eq(_QCL10n._DEATH_EN.size(), _QCL10n._DEATH_VI.size(), "_DEATH_EN/_DEATH_VI length parity")
	assert_true(_QCL10n._DEATH_EN.size() >= 50, "_DEATH_EN must be expanded to >= 50 variants")
	for d_line in _QCL10n._DEATH_EN:
		assert_false(_has_vi_diacritic(d_line), "_DEATH_EN leaked VI diacritic: %s" % d_line)
