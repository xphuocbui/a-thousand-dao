extends DaoTestSuite
## Unit & live-switch tests verifying Simplified Chinese (zh_CN) runtime wiring:
## - l10n_config.json enabled_locales includes "zh_CN" alongside "vi" and "en"
## - PlayerSettings dynamic locale options, persistence, and OS boot locale detection for zh_CN
## - GameMenu Settings language dropdown lists Tiếng Việt, English, and 简体中文 and switches live
## - Loc loads assets/l10n/ui/zh_CN.po directly (UI keys, msgctxt, nplurals=1)
## - Tier-2 overlays under assets/data/l10n/zh_CN/ resolve cleanly (ui_terms, cultivation_realms, events_stories)
## - Mounted MapScreen switches en -> zh_CN -> vi -> en cleanly with 0 RNG/session mutations and 0 orphan nodes

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")

static var _gd_light: GameData = null

var _tmp_dirs: Array[String] = []
var _sessions: Array[GameSession] = []
var _seq: int = 0
var _orig_ts_locale: String = ""


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd_light = gd
	return _gd_light


func before_test() -> void:
	_orig_ts_locale = TranslationServer.get_locale()
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	for d in _tmp_dirs:
		_rm_tree(d)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var rel: String = "user://test_zh_cn_loc_%d_%d_%d_%s" % [OS.get_process_id(), get_instance_id(), _seq, tag]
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


func test_zh_cn_tier1_po_tier2_overlays_and_round_trip() -> void:
	var gd: GameData = TestFixtures.game_data()
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)

	assert_eq(Array(loc.enabled_locales(false)), ["vi", "en", "zh_CN"], "enabled_locales includes zh_CN")

	# Switch to zh_CN and verify direct .po load (not OptimizedTranslation), UI strings, msgctxt, plurals
	assert_str(loc.set_locale("zh_CN")).is_equal("zh_CN")
	var tr_zh: Translation = loc.catalog_for("zh_CN")
	assert_true(tr_zh != null, "zh_CN.po loaded as Translation")
	assert_false(tr_zh is OptimizedTranslation, "zh_CN.po must not be OptimizedTranslation")

	assert_str(loc.t("ui.hud.box.stones")).is_equal("灵石")
	assert_str(loc.t("ui.menu.settings")).is_equal("设置")
	assert_str(loc.t("ui.settings.locale")).is_equal("语言")
	assert_str(loc.t("ui.hud.end_turn")).is_equal("结束本季")
	assert_str(loc.t("layer.label", {"n": 3}, "realm_layer")).is_equal("炼气第3层")
	assert_str(loc.t("layer.label", {"n": 3}, "tech_layer")).is_equal("功法层数 3")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "sect_rank")).is_equal("真传弟子")
	assert_str(loc.t("ui.sect.chan_truyen", {}, "item_provenance")).is_equal("真传秘籍")
	assert_int(loc.plural_index("zh_CN", 0)).is_equal(0)
	assert_int(loc.plural_index("zh_CN", 1)).is_equal(0)
	assert_int(loc.plural_index("zh_CN", 5)).is_equal(0)
	assert_str(loc.tn("ui.dao_do.point", "ui.dao_do.points", 5, {"n": 5})).is_equal("5点")

	# Tier-2 overlays under assets/data/l10n/zh_CN/
	var term_title: String = loc.resolve_data("ui_terms", "linh_thach", "title", {}, "vi")
	var term_summary: String = loc.resolve_data("ui_terms", "linh_thach", "summary", {}, "vi")
	assert_str(term_title).is_equal("灵石")
	assert_false(term_summary.is_empty() or term_summary.contains("[MISSING:"), "ui_terms summary resolved: %s" % term_summary)

	assert_str(loc.resolve_data("cultivation_realms", "luyen_khi", "name", {}, "vi")).is_equal("炼气")
	assert_str(loc.resolve_data("cultivation_realms", "truc_co", "name", {}, "vi")).is_equal("筑基")
	assert_str(loc.resolve_data("cultivation_realms", "ket_dan", "name", {}, "vi")).is_equal("结丹")
	assert_str(loc.resolve_data("cultivation_realms", "nguyen_anh", "name", {}, "vi")).is_equal("元婴")

	var story_name: String = loc.resolve_data("events_stories", "story_chronicle_lang_dao_03", "name", {}, "vi")
	assert_false(story_name.is_empty() or story_name.contains("[MISSING:"), "events_stories story_chronicle_lang_dao_03.name resolved: %s" % story_name)
	assert_str(story_name).contains("渔歌渡")
	assert_str(story_name).contains("税")

	# LocaleFormat zh_CN profile checks
	assert_str(loc.fmt.format_short_number(123000.0)).is_equal("12.3万")
	assert_str(loc.fmt.format_short_number(120000000.0)).is_equal("1.2亿")
	assert_str(loc.fmt.format_ordinal(1240)).is_equal("第1,240名")
	assert_str(loc.fmt.format_date(1204, 0, false)).is_equal("天元1204年·春")
	assert_str(loc.fmt.years_left_text(64.0, 200.0)).is_equal("136年")
	assert_str(loc.fmt.decompose_lt(1000000000.0, "graded_z1")).is_equal("1千极")

	# Clean round-trip back to en and vi
	assert_str(loc.set_locale("en")).is_equal("en")
	assert_str(loc.t("ui.hud.box.stones")).is_equal("Spirit Stones")
	assert_str(loc.resolve_data("cultivation_realms", "truc_co", "name", {}, "vi")).is_equal("Foundation Establishment")

	assert_str(loc.set_locale("vi")).is_equal("vi")
	assert_str(loc.t("ui.hud.box.stones")).is_equal("Linh thạch")
	assert_str(loc.resolve_data("cultivation_realms", "truc_co", "name", {}, "vi")).is_equal("Trúc Cơ")


func test_settings_dropdown_persistence_and_boot_detection_for_zh_cn() -> void:
	var gd: GameData = TestFixtures.game_data()
	var wcfg: Dictionary = gd.file("ui_windows")
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	var enabled: Array = Array(loc.enabled_locales(false))

	assert_str(PlayerSettings.detect_boot_locale(enabled, "zh_CN")).is_equal("zh_CN")
	assert_str(PlayerSettings.detect_boot_locale(enabled, "zh-Hans")).is_equal("zh_CN")
	assert_str(PlayerSettings.detect_boot_locale(enabled, "zh")).is_equal("zh_CN")
	assert_str(PlayerSettings.detect_boot_locale(enabled, "vi_VN")).is_equal("vi")
	assert_str(PlayerSettings.detect_boot_locale(enabled, "en_US")).is_equal("en")

	var tmp_dir: String = _make_tmp_dir("settings_zh_cn")
	var cfg_path: String = tmp_dir.path_join("settings.cfg")
	var ps := PlayerSettings.new(wcfg.get("settings", {}), cfg_path)
	ps.set_options("locale", enabled)

	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var menu := GameMenu.new()
	menu.loc = loc
	menu.settings = ps
	add_child(menu)
	menu.open_menu("settings")

	var opt: OptionButton = menu.find_child("Option_locale", true, false) as OptionButton
	assert_true(opt != null, "Settings page renders Option_locale dropdown")
	var item_labels: Array[String] = []
	for i in opt.item_count:
		item_labels.append(opt.get_item_text(i))
	assert_eq(item_labels, ["Tiếng Việt", "English", "简体中文 (Beta)"], "Language dropdown shows all 3 enabled locales in native script")

	# Selecting 简体中文 writes zh_CN to PlayerSettings and persists across reload
	opt.select(2)
	opt.item_selected.emit(2)
	assert_str(str(ps.value("locale"))).is_equal("zh_CN")
	loc.set_locale(str(ps.value("locale")))
	menu.refresh_locale()
	assert_str(menu._title.text).is_equal("设置")

	var ps_reloaded := PlayerSettings.new(wcfg.get("settings", {}), cfg_path)
	ps_reloaded.set_options("locale", enabled)
	assert_str(str(ps_reloaded.value("locale"))).is_equal("zh_CN")

	remove_child(menu)
	menu.free()
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes after GameMenu zh_CN settings switch")


func test_mounted_map_screen_live_switch_en_zh_cn_vi_zero_mutations_and_orphans() -> void:
	var gd: GameData = _light_gd()
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess: GameSession = TestFixtures.cached_session(
		91,
		{"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"},
		gd,
		llm
	)
	_sessions.append(sess)
	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--demo"])
	ms.gd = gd
	ms.session = sess
	ms._llm = llm
	add_child(ms)
	await get_tree().process_frame

	ms._settings.set_value("locale", "en")
	await get_tree().process_frame
	assert_str(ms.loc_service().active_locale()).is_equal("en")

	var before_dict: String = JSON.stringify(sess.to_dict(), "", false, true)
	var before_rng: int = int(sess.rng.state)

	# Open GameMenu Settings and switch live to zh_CN
	ms._menu.open_menu("settings")
	ms._settings.set_value("locale", "zh_CN")
	assert_str(ms.loc_service().active_locale()).is_equal("zh_CN")
	assert_str(TranslationServer.get_locale()).is_equal("zh_CN")
	assert_str(llm.language).is_equal("zh_CN")
	assert_str(ms._stones.resource_name).is_equal("灵石")
	assert_true(ms._stones.accessibility_name.contains("灵石"), "ResourceBox a11y localized in zh_CN: %s" % ms._stones.accessibility_name)
	assert_str(ms._menu._title.text).is_equal("设置")

	var opt_zh: OptionButton = ms._menu.find_child("Option_locale", true, false) as OptionButton
	assert_true(opt_zh != null and opt_zh.get_item_text(opt_zh.selected) == "简体中文 (Beta)", "Option_locale reflects 简体中文 (Beta)")

	var wiki_zh: Dictionary = WikiData.view(gd, "linh_thach", ms.loc_service())
	assert_str(WikiData.cached_locale()).is_equal("zh_CN")
	assert_str(str(wiki_zh.get("title", ""))).is_equal("灵石")

	# Switch live to vi and back to en
	ms._settings.set_value("locale", "vi")
	assert_str(ms.loc_service().active_locale()).is_equal("vi")
	assert_str(ms._stones.resource_name).is_equal("Linh thạch")
	assert_str(WikiData.cached_locale()).is_equal("")

	ms._settings.set_value("locale", "en")
	assert_str(ms.loc_service().active_locale()).is_equal("en")
	assert_str(ms._stones.resource_name).is_equal("Spirit Stones")

	assert_int(int(sess.rng.state)).is_equal(before_rng)
	assert_str(JSON.stringify(sess.to_dict(), "", false, true)).is_equal(before_dict)

	ms._menu.close_menu()
	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes after MapScreen en <-> zh_CN <-> vi live switch")
