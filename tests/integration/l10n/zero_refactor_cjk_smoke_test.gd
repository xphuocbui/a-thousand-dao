extends DaoTestSuite
## Integration smoke test for Story m3-l10n-006 AC-2 (AC-L10N-17):
## Zero-refactor zh_TW CJK pipeline readiness — registers "zh_TW" strictly through a test copy of
## l10n_config.json:enabled_locales alongside synthetic zh_TW .po + Tier-2 sidecar fixtures (zero
## edits to ui_windows.json or GDScript), verifying:
##   1. ui_windows.json:settings.locale carries no duplicated static options array (single SSOT);
##      PlayerSettings.set_value("locale", "zh_TW") passes _clamp() and persists across reload.
##   2. Proper nouns resolve from authored Traditional Chinese name_han fields across sects, places,
##      regions, and fixed-cast people via Tier-2 overlay with zero tofu in RosewoodTheme.
##   3. LocaleFormat emits "12.3萬" / "1.2億" (short_tiers), "第1,240名" ordinals, "春"/"夏"/"秋"/"冬"
##      seasons, "天元1204年·春", "136年", graded/plain spirit stones, and nplurals == 1.
##   4. DialogueVoice switches automatically to address_mode == "relational" using classical Chinese
##      address forms (前輩 / 晚輩 / 道友 / 師兄 / 師妹 / 師父 / 徒兒 / 本座) with 0 leftover tokens.
##   5. TextNorm.safe_slot_stem() disambiguates distinct CJK slot names ("林風" vs "張無忌", W9)
##      without colliding on "save".

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_l10n_006_zh_tw_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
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


static func _write_text(abs_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	assert(f != null, "failed to open %s" % abs_path)
	f.store_string(text)
	f.flush()
	f.close()


func _build_zh_tw_test_env(gd: GameData) -> Dictionary:
	var tmp: String = _make_tmp_dir("zh_tw_env")
	var cat_dir: String = tmp.path_join("po")
	var ov_root: String = tmp.path_join("overlays")
	var cfg_path: String = tmp.path_join("settings.cfg")

	# 1. Test copy of l10n_config.json adding "zh_TW" strictly to enabled_locales (zero GDScript / ui_windows.json edits)
	var cfg_copy: Dictionary = gd.file("l10n_config").duplicate(true)
	var enabled: Array = Array(cfg_copy.get("enabled_locales", ["vi", "en"])).duplicate()
	if not enabled.has("zh_TW"):
		enabled.append("zh_TW")
	cfg_copy["enabled_locales"] = enabled
	_write_text(tmp.path_join("l10n_config.json"), JSON.stringify(cfg_copy, "  "))

	# 2. Synthetic zh_TW Gettext .po catalog
	var po_text: String = """msgid ""
msgstr ""
"Language: zh_TW\\n"
"MIME-Version: 1.0\\n"
"Content-Type: text/plain; charset=UTF-8\\n"
"Plural-Forms: nplurals=1; plural=0;\\n"

msgid "ui.hud.end_turn"
msgstr "結束本季"

msgid "ui.hud.box.stones"
msgstr "靈石"

msgid "ui.dao_do.point"
msgid_plural "ui.dao_do.points"
msgstr[0] "{n} 點"

msgctxt "sect_rank"
msgid "ui.sect.chan_truyen"
msgstr "真傳弟子"

msgctxt "item_provenance"
msgid "ui.sect.chan_truyen"
msgstr "真傳秘籍"
"""
	_write_text(cat_dir.path_join("zh_TW.po"), po_text)

	# 3. Synthetic zh_TW Tier-2 overlays derived directly from authored Traditional name_han fields
	var wc: Dictionary = gd.file("world_continent")
	var wh: Dictionary = gd.file("world_history")
	var cont_records: Dictionary = {}
	for s in Array(wc.get("great_sects", [])) + Array(wc.get("minor_sects", [])):
		var sd: Dictionary = s as Dictionary
		var nh: String = str(sd.get("name_han", "")).strip_edges()
		if not nh.is_empty():
			cont_records["sect." + str(sd.get("key", ""))] = {"name": nh}
	for r in Array(wc.get("regions", [])):
		var rd: Dictionary = r as Dictionary
		var nh: String = str(rd.get("name_han", "")).strip_edges()
		if not nh.is_empty():
			cont_records["region.%d" % int(rd.get("id", 0))] = {"name": nh}
	_write_text(ov_root.path_join("zh_TW/world_continent.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "zh_TW",
		"domain": "world_continent",
		"records": cont_records,
	}))

	var hist_records: Dictionary = {}
	for p in Array(wh.get("people", [])):
		var pd: Dictionary = p as Dictionary
		var nh: String = str(pd.get("name_han", "")).strip_edges()
		if not nh.is_empty():
			hist_records["person." + str(pd.get("key", ""))] = {"name": nh}
	_write_text(ov_root.path_join("zh_TW/world_history.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "zh_TW",
		"domain": "world_history",
		"records": hist_records,
	}))

	_write_text(ov_root.path_join("zh_TW/cultivation_realms.json"), JSON.stringify({
		"schema_version": 1,
		"locale": "zh_TW",
		"domain": "cultivation_realms",
		"records": {
			"luyen_khi": {"name": "煉氣"},
			"truc_co": {"name": "築基"},
			"ket_dan": {"name": "結丹"},
			"nguyen_anh": {"name": "元嬰"},
			"hoa_than": {"name": "化神"},
		},
	}))

	# 4. Synthetic zh_TW npc_dialogue_lines.json with 12-row classical relational address_table
	var dialogue_doc: Dictionary = {
		"schema_version": 1,
		"locale": "zh_TW",
		"domain": "npc_dialogue_lines",
		"address_mode": "relational",
		"default_tokens": {
			"history": "靜修多年",
			"place": "此地",
			"sect": "散修",
			"you": "道友",
			"self": "在下",
			"vocative": "道友",
			"npc": "對方",
			"player": "修士",
			"realm": "煉氣",
			"rumour": "近來傳聞",
			"target": "那位道友",
			"item": "此物",
			"amount": "0",
			"lesson": "一段心得",
		},
		"fallback_empty": "{npc}微微點頭。",
		"address_table": {
			"hostile_or_haughty": {"you": "爾等", "self": "本座"},
			"master_to_disciple": {"you": "徒兒", "self": "為師"},
			"disciple_to_master": {"you": "師父", "self": "徒兒"},
			"dao_lu": {"you": "道侶", "self": "吾"},
			"ket_nghia_senior": {"you_m": "賢弟", "you_f": "賢妹", "self_m": "為兄", "self_f": "為姊"},
			"ket_nghia_junior": {"you_m": "兄長", "you_f": "姊姊", "self_m": "小弟", "self_f": "小妹"},
			"same_sect_senior": {"you_m": "師弟", "you_f": "師妹", "self_m": "師兄", "self_f": "師姊"},
			"same_sect_junior": {"you_m": "師兄", "you_f": "師姊", "self_m": "師弟", "self_f": "師妹"},
			"same_sect_peer": {"you": "同門", "self": "在下"},
			"senior": {"you": "小友", "self": "吾", "self_m_old": "老夫", "self_f_old": "老身", "self_high": "本座"},
			"junior": {"you": "前輩", "self": "晚輩"},
			"peer": {"you": "道友", "self": "在下"},
		},
		"records": {
			"default_tokens": {"target": "那位道友"},
			"fallback_empty": {"text": "{npc}微微點頭。"},
		},
		"lines": {
			"greet": {
				"accept": {
					"generic": ["{you}有禮，{self}久仰大名。"],
				},
			},
		},
	}
	_write_text(ov_root.path_join("zh_TW/npc_dialogue_lines.json"), JSON.stringify(dialogue_doc))

	return {
		"tmp": tmp,
		"cfg": cfg_copy,
		"cat_dir": cat_dir,
		"ov_root": ov_root,
		"settings_path": cfg_path,
		"dialogue_doc": dialogue_doc,
	}


func test_zero_refactor_zh_tw_settings_clamp_and_catalog_loading() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows")
	var locale_spec: Dictionary = Dictionary(Dictionary(wcfg.get("settings", {})).get("locale", {}))
	assert_false(locale_spec.has("options"), "ui_windows.json:settings.locale must not duplicate enabled_locales options")

	var env: Dictionary = _build_zh_tw_test_env(gd)
	var loc := Loc.new(env["cfg"], TranslationDomain.new(), env["cat_dir"], env["ov_root"], gd)
	var enabled: PackedStringArray = loc.enabled_locales()
	assert_true(enabled.has("zh_TW"), "test l10n_config enables zh_TW without GDScript changes")

	# PlayerSettings accepts "zh_TW" strictly from injected l10n_config.enabled_locales
	var ps := PlayerSettings.new(wcfg.get("settings", {}), env["settings_path"])
	ps.set_options("locale", Array(enabled))
	var chosen: Variant = ps.set_value("locale", "zh_TW")
	assert_str(str(chosen)).is_equal("zh_TW")
	assert_str(str(ps.value("locale"))).is_equal("zh_TW")
	assert_str(PlayerSettings.detect_boot_locale(Array(enabled), "zh_TW")).is_equal("zh_TW")

	# Reload from disk and verify "zh_TW" persists across restart without clamping back to "en"
	var ps2 := PlayerSettings.new(wcfg.get("settings", {}), env["settings_path"])
	ps2.set_options("locale", Array(enabled))
	assert_str(str(ps2.value("locale"))).is_equal("zh_TW")

	# Switch Loc to zh_TW and verify synthetic .po catalog + msgctxt + nplurals=1
	assert_str(loc.set_locale("zh_TW")).is_equal("zh_TW")
	assert_str(loc.t("ui.hud.end_turn")).is_equal("結束本季")
	assert_str(loc.t("ui.hud.box.stones")).is_equal("靈石")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "sect_rank")).is_equal("真傳弟子")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "item_provenance")).is_equal("真傳秘籍")
	assert_int(loc.plural_index("zh_TW", 0)).is_equal(0)
	assert_int(loc.plural_index("zh_TW", 1)).is_equal(0)
	assert_int(loc.plural_index("zh_TW", 5)).is_equal(0)
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 5, {"n": 5})).is_equal("5 點")


func test_zero_refactor_zh_tw_name_han_proper_nouns_and_locale_format() -> void:
	var gd: GameData = game_data()
	var env: Dictionary = _build_zh_tw_test_env(gd)
	var loc := Loc.new(env["cfg"], TranslationDomain.new(), env["cat_dir"], env["ov_root"], gd)
	loc.set_locale("zh_TW")

	# Proper nouns resolve directly from authored Traditional name_han entries
	assert_str(loc.resolve_data("world_continent", "sect.lac_ha", "name", {}, "vi")).is_equal("落霞宗")
	assert_str(loc.resolve_data("world_continent", "sect.thien_xu", "name", {}, "vi")).is_equal("天樞宗")
	assert_str(loc.resolve_data("world_continent", "region.1", "name", {}, "vi")).is_equal("冷月林")
	assert_str(loc.resolve_data("world_history", "person.doan_ngoc_hanh", "name", {}, "vi")).is_equal("尹玉衡")

	# Verify LocaleFormat zh_TW short_tiers, ordinals, seasons, calendar, lifespan, spirit stones
	assert_str(loc.fmt.format_short_number(123000.0)).is_equal("12.3萬")
	assert_str(loc.fmt.format_short_number(120000000.0)).is_equal("1.2億")
	assert_str(loc.fmt.format_short_number(99999.0)).is_equal("99,999")
	assert_str(loc.fmt.format_ordinal(1240)).is_equal("第1,240名")
	assert_str(loc.fmt.format_ordinal(1)).is_equal("第1名")
	assert_str(loc.fmt.format_ordinal(0)).is_equal("—")
	assert_str(loc.fmt.season_name(0)).is_equal("春")
	assert_str(loc.fmt.season_name(1)).is_equal("夏")
	assert_str(loc.fmt.season_name(2)).is_equal("秋")
	assert_str(loc.fmt.season_name(3)).is_equal("冬")
	assert_str(loc.fmt.format_date(1204, 0)).is_equal("天元1204年·春")
	assert_str(loc.fmt.years_left_text(64.0, 200.0)).is_equal("136年")
	assert_str(loc.fmt.decompose_lt(1240.0, "plain")).is_equal("1,240 靈石")
	assert_str(loc.fmt.decompose_lt(125.0, "graded")).is_equal("1 中 25 下")


func test_zero_refactor_zh_tw_dialogue_relational_mode_and_w9_cjk_slot_stems() -> void:
	var gd: GameData = game_data()
	var env: Dictionary = _build_zh_tw_test_env(gd)
	var loc := Loc.new(env["cfg"], TranslationDomain.new(), env["cat_dir"], env["ov_root"], gd)
	loc.set_locale("zh_TW")

	var opts: Dictionary = loc.dialogue_locale_opts()
	assert_str(str(opts.get("address_mode", ""))).is_equal("relational")

	var db := WorldDB.new()
	var player := {"id": "p_player", "name": "林風", "sex": "M", "realm_index": 1, "age": 25.0, "sect_id": "lac_ha", "sect_rank": "inner"}
	var junior_npc := {"id": "n_jr", "name": "蘇婉", "sex": "F", "realm_index": 0, "age": 18.0, "sect_id": "other", "npc_traits": {"personality": ["courteous"]}}
	var peer_npc := {"id": "n_peer", "name": "顧長青", "sex": "M", "realm_index": 1, "age": 30.0, "sect_id": "other", "npc_traits": {"personality": ["courteous"]}}
	var senior_npc := {"id": "n_sr", "name": "尹玉衡", "sex": "M", "realm_index": 3, "age": 240.0, "sect_id": "thien_xu", "npc_traits": {"personality": ["courteous"]}}

	# Junior NPC addressing higher-realm player -> 前輩 / 晚輩
	var forms_jr: Dictionary = DialogueVoice.address_forms(gd, db, junior_npc, player, "neutral", "courteous", "junior", env["dialogue_doc"], opts)
	assert_str(str(forms_jr.get("address_mode", ""))).is_equal("relational")
	assert_str(str(forms_jr.get("you", ""))).is_equal("前輩")
	assert_str(str(forms_jr.get("self", ""))).is_equal("晚輩")

	# Peer NPC addressing player -> 道友 / 在下
	var forms_peer: Dictionary = DialogueVoice.address_forms(gd, db, peer_npc, player, "neutral", "courteous", "peer", env["dialogue_doc"], opts)
	assert_str(str(forms_peer.get("you", ""))).is_equal("道友")
	assert_str(str(forms_peer.get("self", ""))).is_equal("在下")

	# High-realm senior NPC addressing player -> 小友 / 本座
	var forms_sr: Dictionary = DialogueVoice.address_forms(gd, db, senior_npc, player, "neutral", "courteous", "senior", env["dialogue_doc"], opts)
	assert_str(str(forms_sr.get("you", ""))).is_equal("小友")
	assert_str(str(forms_sr.get("self", ""))).is_equal("本座")

	# Full pick_line() under zh_TW renders classical relational prose with 0 leftover tokens
	var line_jr: Dictionary = DialogueVoice.pick_line(gd, db, junior_npc, player, "greet", "accept", {}, 42, 0, env["dialogue_doc"], opts)
	assert_str(str(line_jr.get("text", ""))).contains("前輩").contains("晚輩")
	assert_false(str(line_jr.get("text", "")).contains("{"), "zero leftover tokens in zh_TW dialogue")

	var line_peer: Dictionary = DialogueVoice.pick_line(gd, db, peer_npc, player, "greet", "accept", {}, 42, 0, env["dialogue_doc"], opts)
	assert_str(str(line_peer.get("text", ""))).contains("道友").contains("在下")
	assert_false(str(line_peer.get("text", "")).contains("{"), "zero leftover tokens in zh_TW peer dialogue")

	# W9: TextNorm.safe_slot_stem() disambiguates distinct CJK slot names without colliding on "save"
	var stem_a: String = TextNorm.safe_slot_stem("林風")
	var stem_b: String = TextNorm.safe_slot_stem("張無忌")
	var stem_a2: String = TextNorm.safe_slot_stem("林風")
	assert_str(stem_a).is_not_equal("save")
	assert_str(stem_b).is_not_equal("save")
	assert_str(stem_a).is_not_equal(stem_b)
	assert_str(stem_a).is_equal(stem_a2)
	assert_true(stem_a.begins_with("save_") and stem_a.length() <= 64, "CJK stem_a format valid: %s" % stem_a)
	assert_true(stem_b.begins_with("save_") and stem_b.length() <= 64, "CJK stem_b format valid: %s" % stem_b)
