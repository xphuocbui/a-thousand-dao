extends DaoTestSuite
## Unit & live-switch tests verifying Simplified Chinese (zh_CN) runtime wiring:
## - l10n_config.json enabled_locales includes "zh_CN" alongside "vi" and "en"
## - PlayerSettings dynamic locale options, persistence, and OS boot locale detection for zh_CN
## - GameMenu Settings language dropdown lists Tiếng Việt, English, and 简体中文 and switches live
## - Loc loads assets/l10n/ui/zh_CN.po directly (UI keys, msgctxt, nplurals=1)
## - Tier-2 overlays under assets/data/l10n/zh_CN/ resolve cleanly (ui_terms, cultivation_realms, events_stories)
## - Mounted MapScreen switches en -> zh_CN -> vi -> en cleanly with 0 RNG/session mutations and 0 orphan nodes

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _ItemCardView := preload("res://src/ui/windows/item_card_view.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _CodexWindow := preload("res://src/ui/windows/codex_window.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _ProvinceWindow := preload("res://src/ui/windows/province_window.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")

var _orig_ts_locale: String = ""


func before_test() -> void:
	super()
	_orig_ts_locale = TranslationServer.get_locale()
	WikiData.clear_cache()


func after_test() -> void:
	WikiData.clear_cache()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)
	super()


func _make_loc() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _assert_clean_text(txt: String, label: String) -> void:
	assert_false(txt.strip_edges().is_empty(), "%s must not be empty" % label)
	assert_false(txt.contains("[MISSING:"), "%s must not contain [MISSING:]: %s" % [label, txt])
	assert_false(txt.contains("{"), "%s must not have unsubstituted placeholder: %s" % [label, txt])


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

	var tmp_dir: String = ProjectSettings.globalize_path(make_tmp_dir("settings_zh_cn"))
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
	var gd: GameData = TestFixtures.small_game_data()
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess: GameSession = track_session(TestFixtures.cached_small_session(
		91,
		{"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"},
		false,
		llm
	))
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

	var before_dict: String = TestFixtures.state_digest(sess)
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
	assert_str(TestFixtures.state_digest(sess)).is_equal(before_dict)

	ms._menu.close_menu()
	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	await get_tree().process_frame
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes after MapScreen en <-> zh_CN <-> vi live switch")


func test_bug0009_and_bug0030_catalog_keys_en_vs_vi() -> void:
	var loc: Loc = _make_loc()
	var sample_cases: Array[Dictionary] = [
		# BUG-0009 sample keys
		{"key": "ui.economy.title_world", "params": {}},
		{"key": "ui.economy.tab.goods", "params": {}},
		{"key": "ui.economy.tooltip.local_price", "params": {"mult": "1.2x", "price": "120", "scarcity": "Cao"}},
		{"key": "ui.economy.summary.markets_tip_fact", "params": {"markets": "5", "links": "8"}},
		# BUG-0030 shared/screen keys
		{"key": "ui.common.retry", "params": {}},
		{"key": "ui.common.yes", "params": {}},
		{"key": "ui.common.no", "params": {}},
		{"key": "ui.common.unknown", "params": {}},
		{"key": "ui.map.economy", "params": {}},
		{"key": "ui.map.mode_tip.terrain", "params": {}},
		{"key": "ui.map.not_in_greybox", "params": {}},
		{"key": "ui.map.not_in_game_screens", "params": {}},
		{"key": "ui.market.world_economy_summary", "params": {}},
		{"key": "ui.talisman.screen_title", "params": {}},
		{"key": "ui.talisman.tab_draw", "params": {}},
		{"key": "ui.talisman.tab_seal", "params": {}},
		{"key": "ui.talisman.seal.gate_realm", "params": {"mark": "✓", "realm": "Kết Đan"}},
		{"key": "ui.item_card.unique_effects", "params": {}},
		{"key": "ui.item_card.vs_equipped_slot", "params": {"slot": "Binh Khí", "name": "Thanh Kiếm"}},
		{"key": "ui.achievements.elig_line.normal", "params": {"status": "OK"}},
		{"key": "ui.achievements.root_tier.title", "params": {"n": 5}},
		{"key": "ui.codex.achievements_count", "params": {"earned": 4, "total": 20}},
		{"key": "ui.refining.window_title", "params": {}},
		{"key": "ui.refining.blocker.blueprint_unknown", "params": {}},
		{"key": "ui.refining.commit.btn_raise_tier", "params": {"fuel": "120"}},
	]
	for rec in sample_cases:
		var k: String = str(rec["key"])
		var p: Dictionary = Dictionary(rec["params"])
		loc.set_locale("en")
		var en_txt: String = loc.t(k, p)
		loc.set_locale("vi")
		var vi_txt: String = loc.t(k, p)
		_assert_clean_text(en_txt, "en:%s" % k)
		_assert_clean_text(vi_txt, "vi:%s" % k)
		assert_str(vi_txt).is_not_equal(en_txt)


func test_item_card_and_talisman_screen_en_vs_vi() -> void:
	var loc: Loc = _make_loc()

	# ItemCardView static helpers accept loc_override cleanly
	loc.set_locale("en")
	var en_role: String = _ItemCardView.talisman_role_badge({"talisman_category": "slotted_combat", "slotted_in_combat": true}, {}, loc)
	var en_slot: String = _ItemCardView._slot_label("weapon", loc)
	var en_plate: PanelContainer = auto_free(_ItemCardView.make_natal_tile_badge(true, false, loc))

	loc.set_locale("vi")
	var vi_role: String = _ItemCardView.talisman_role_badge({"talisman_category": "slotted_combat", "slotted_in_combat": true}, {}, loc)
	var vi_slot: String = _ItemCardView._slot_label("weapon", loc)
	var vi_plate: PanelContainer = auto_free(_ItemCardView.make_natal_tile_badge(true, false, loc))

	_assert_clean_text(en_role, "en role")
	_assert_clean_text(vi_role, "vi role")
	assert_str(vi_role).is_not_equal(en_role)
	_assert_clean_text(en_slot, "en slot")
	_assert_clean_text(vi_slot, "vi slot")
	assert_str(vi_slot).is_not_equal(en_slot)
	assert_str(vi_plate.accessibility_name).is_not_equal(en_plate.accessibility_name)

	# TalismanScreen instance localization in vi vs en
	var ts = auto_free(_TalismanScreen.new())
	loc.set_locale("en")
	ts.loc = loc
	var en_chip: String = ts._category_chip_label("fight_prep")
	var en_pat: String = ts._pattern_chip_label("codex_only")
	var en_bd: Dictionary = _TalismanScreen.format_breakdown_steps({"steps": [{"op": "clamp", "after": 0.95}], "total": 0.95}, "", loc)

	loc.set_locale("vi")
	ts.loc = loc
	var vi_chip: String = ts._category_chip_label("fight_prep")
	var vi_pat: String = ts._pattern_chip_label("codex_only")
	var vi_bd: Dictionary = _TalismanScreen.format_breakdown_steps({"steps": [{"op": "clamp", "after": 0.95}], "total": 0.95}, "", loc)

	_assert_clean_text(en_chip, "en talisman chip")
	_assert_clean_text(vi_chip, "vi talisman chip")
	assert_str(vi_chip).is_not_equal(en_chip)
	assert_str(vi_pat).is_not_equal(en_pat)
	var en_joined: String = str(en_bd.get("title", "")) + "\n" + "\n".join(Array(en_bd.get("lines", [])))
	var vi_joined: String = str(vi_bd.get("title", "")) + "\n" + "\n".join(Array(vi_bd.get("lines", [])))
	assert_str(vi_joined).is_not_equal(en_joined)
	assert_false(vi_joined.contains("Breakdown"))


func test_codex_character_province_and_refining_localization() -> void:
	var loc: Loc = _make_loc()

	# CodexWindow
	var codex = auto_free(_CodexWindow.new())
	loc.set_locale("en")
	codex.loc = loc
	var en_elig: String = codex._ui_text("ui.achievements.elig.eligible")
	loc.set_locale("vi")
	codex.loc = loc
	var vi_elig: String = codex._ui_text("ui.achievements.elig.eligible")
	_assert_clean_text(en_elig, "en codex")
	_assert_clean_text(vi_elig, "vi codex")
	assert_str(vi_elig).is_not_equal(en_elig)

	# CharacterWindow: archetypes, tie_kinds, guard reads & guard spec
	var cw = auto_free(_CharacterWindow.new())
	var raw_archetypes: Array[String] = ["kiem_tu", "dan_su", "the_tu", "tran_su", "linh_thuc_su", "phap_tu", "tan_tu"]
	var raw_ties: Array[String] = ["kin", "master", "disciple", "ket_nghia", "dao_lu", "companion", "friend", "rival", "debt", "enmity", "feud"]
	var spec: Array = [
		{"read": "own.hp_share", "op": "<=", "value": 0.50},
		{"read": "fight.time", "op": ">=", "value": 4.0},
	]
	for arch in raw_archetypes:
		loc.set_locale("en")
		cw.loc = loc
		var en_a: String = cw._localize_archetype(arch)
		loc.set_locale("vi")
		cw.loc = loc
		var vi_a: String = cw._localize_archetype(arch)
		assert_false(en_a == arch or vi_a == arch, "archetype %s must not stay raw token" % arch)
		assert_str(vi_a).is_not_equal(en_a)
	for tk in raw_ties:
		loc.set_locale("en")
		cw.loc = loc
		var en_t: String = cw._localize_tie_kind(tk)
		loc.set_locale("vi")
		cw.loc = loc
		var vi_t: String = cw._localize_tie_kind(tk)
		assert_false(en_t == tk or vi_t == tk, "tie_kind %s must not stay raw token" % tk)
		assert_str(vi_t).is_not_equal(en_t)

	loc.set_locale("en")
	cw.loc = loc
	var en_guard_lbl: String = cw._guard_read_label("fight.time", "Fight Time (s)")
	var en_spec: String = _CharacterWindow.format_guard_spec(spec, "AND", loc)
	loc.set_locale("vi")
	cw.loc = loc
	var vi_guard_lbl: String = cw._guard_read_label("fight.time", "Fight Time (s)")
	var vi_spec: String = _CharacterWindow.format_guard_spec(spec, "AND", loc)
	assert_str(vi_guard_lbl).is_not_equal(en_guard_lbl)
	assert_str(vi_spec).is_not_equal(en_spec)
	assert_false(vi_spec.contains(" AND "))
	assert_true(vi_spec.contains("VÀ"))

	# ProvinceWindow static helpers
	loc.set_locale("en")
	var en_sec: String = _ProvinceWindow._section_label("works", loc)
	var en_kind: String = _ProvinceWindow._kind_label("great_seat", loc)
	var en_good: String = _ProvinceWindow.good_name("herb2", loc)
	loc.set_locale("vi")
	var vi_sec: String = _ProvinceWindow._section_label("works", loc)
	var vi_kind: String = _ProvinceWindow._kind_label("great_seat", loc)
	var vi_good: String = _ProvinceWindow.good_name("herb2", loc)
	assert_str(vi_sec).is_not_equal(en_sec)
	assert_str(vi_kind).is_not_equal(en_kind)
	assert_str(vi_good).is_not_equal(en_good)

	# RefiningWindow natal tenure & grade/rarity
	var rw = auto_free(_RefiningWindow.new())
	loc.set_locale("en")
	rw.loc = loc
	var en_ten: String = _RefiningWindow.format_natal_tenure(14, loc)
	var en_rar: String = rw._rarity_word(2)
	loc.set_locale("vi")
	rw.loc = loc
	var vi_ten: String = _RefiningWindow.format_natal_tenure(14, loc)
	var vi_rar: String = rw._rarity_word(2)
	assert_str(en_ten).is_equal("3 years, 2 seasons")
	assert_str(vi_ten).is_equal("3 năm, 2 mùa")
	assert_str(vi_rar).is_not_equal(en_rar)


func test_cr3_fight_screen_rules_non_fire_blind_badge_natal_tn_and_succession_en_vs_vi() -> void:
	var loc: Loc = _make_loc()

	# 1. FightScreen rule tooltips, blind badge, non-fire reasons, and filter tooltips in EN vs VI
	var fs: FightScreen = auto_free(FightScreen.new())
	var ce_rules: Dictionary = GameQuery.combat_engine_rules(game_data())
	fs.configure({"engine_rules": ce_rules})

	loc.set_locale("en")
	fs.loc = loc
	fs.refresh_locale()
	var en_blind: String = fs._blind_badge_text()
	var en_fire_b: Dictionary = fs._stack_chip("A", "fire", {"n": 3.0, "until": 5000.0}, true)
	var en_fire_d: Dictionary = fs._stack_chip("B", "fire", {"n": 2.0, "until": 5000.0}, false)
	var en_bleed: Dictionary = fs._status_chip("bleed", {"stacks": 2.0, "until": 4000.0})
	var en_silence: Dictionary = fs._status_chip("silence", {"stacks": 1.0, "until": 3000.0})
	var en_sundered: Dictionary = fs._status_chip("sundered", {"stacks": 2.0, "until": 4000.0})
	var en_filter_tip: String = str((fs._filter_buttons["damage"] as Control).get_meta(TooltipLayer.META, ""))

	loc.set_locale("vi")
	fs.loc = loc
	fs.refresh_locale()
	var vi_blind: String = fs._blind_badge_text()
	var vi_fire_b: Dictionary = fs._stack_chip("A", "fire", {"n": 3.0, "until": 5000.0}, true)
	var vi_fire_d: Dictionary = fs._stack_chip("B", "fire", {"n": 2.0, "until": 5000.0}, false)
	var vi_bleed: Dictionary = fs._status_chip("bleed", {"stacks": 2.0, "until": 4000.0})
	var vi_silence: Dictionary = fs._status_chip("silence", {"stacks": 1.0, "until": 3000.0})
	var vi_sundered: Dictionary = fs._status_chip("sundered", {"stacks": 2.0, "until": 4000.0})
	var vi_filter_tip: String = str((fs._filter_buttons["damage"] as Control).get_meta(TooltipLayer.META, ""))

	assert_str(en_blind).is_equal("Blind · Prep OFF")
	assert_int(vi_blind.length()).is_less_equal(24)
	_assert_clean_text(vi_blind, "vi blind badge")
	assert_str(vi_blind).is_not_equal(en_blind)
	_assert_clean_text(en_filter_tip, "en filter tip")
	_assert_clean_text(vi_filter_tip, "vi filter tip")
	assert_false(en_filter_tip.contains("{kind}"))
	assert_false(vi_filter_tip.contains("{kind}"))

	for pair in [
		[str(en_fire_b["tip"]["summary"]), str(vi_fire_b["tip"]["summary"]), "fire buff summary"],
		[str(en_fire_b["tip"]["lines"][0]), str(vi_fire_b["tip"]["lines"][0]), "fire buff total"],
		[str(en_fire_d["tip"]["summary"]), str(vi_fire_d["tip"]["summary"]), "fire debuff summary"],
		[str(en_bleed["tip"]["summary"]), str(vi_bleed["tip"]["summary"]), "bleed summary"],
		[str(en_silence["tip"]["summary"]), str(vi_silence["tip"]["summary"]), "silence summary"],
		[str(en_sundered["tip"]["summary"]), str(vi_sundered["tip"]["summary"]), "sundered summary"],
		[str(en_bleed["tip"]["lines"][0]), str(vi_bleed["tip"]["lines"][0]), "bleed rule lines"],
	]:
		_assert_clean_text(str(pair[0]), "en " + str(pair[2]))
		_assert_clean_text(str(pair[1]), "vi " + str(pair[2]))
		assert_str(str(pair[1])).is_not_equal(str(pair[0]))

	for code in FightScreen.NON_FIRE_REASON_LABELS.keys():
		loc.set_locale("en")
		var en_r: String = fs._non_fire_reason_label(str(code))
		loc.set_locale("vi")
		var vi_r: String = fs._non_fire_reason_label(str(code))
		assert_str(en_r).is_equal(str(FightScreen.NON_FIRE_REASON_LABELS[code]))
		_assert_clean_text(vi_r, "vi non_fire " + str(code))
		assert_str(vi_r).is_not_equal(en_r)

	# 2. RefiningWindow.format_natal_tenure singular vs plural via Loc.tn
	loc.set_locale("en")
	assert_str(_RefiningWindow.format_natal_tenure(5, loc)).is_equal("1 year, 1 season")
	assert_str(_RefiningWindow.format_natal_tenure(14, loc)).is_equal("3 years, 2 seasons")
	loc.set_locale("vi")
	assert_str(_RefiningWindow.format_natal_tenure(5, loc)).is_equal("1 năm, 1 mùa")
	assert_str(_RefiningWindow.format_natal_tenure(14, loc)).is_equal("3 năm, 2 mùa")

	# 3. TalismanScreen.format_breakdown_steps supports Breakdown.to_dict() ops (=, +, x with pct, clamp)
	var bd := Breakdown.new("Draw chance")
	bd.base("Base", 0.50)
	bd.add("Workshop", 0.15)
	bd.add_pct("Skill", 20.0)
	bd.clamp_to(0.0, 0.70)
	loc.set_locale("en")
	var bd_en: Dictionary = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc)
	var bd_en_joined: String = str(bd_en.get("title", "")) + "\n" + "\n".join(Array(bd_en.get("lines", [])))
	assert_true(bd_en_joined.contains("Base: 0.5"))
	assert_true(bd_en_joined.contains("Workshop: +0.15"))
	assert_true(bd_en_joined.contains("+20.0%"))
	loc.set_locale("vi")
	var bd_vi: Dictionary = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc)
	var bd_vi_joined: String = str(bd_vi.get("title", "")) + "\n" + "\n".join(Array(bd_vi.get("lines", [])))
	assert_true(bd_vi_joined.contains("Base: 0,5"))
	assert_true(bd_vi_joined.contains("Workshop: +0,15"))
	assert_true(bd_vi_joined.contains("+20,0%"))

	# 4. SuccessionScreen free origin badge & accessibility_name EN vs VI
	var succ: SuccessionScreen = auto_free(SuccessionScreen.new())
	var succ_view := {
		"dead_name": "Elder",
		"playthrough_mode": "continue",
		"origins": [{"id": "tan_tu", "name": "Loose Cultivator", "desc": "Wandering path."}],
		"heirs": [],
		"can_confirm": true,
		"can_end": true,
	}
	loc.set_locale("en")
	succ.loc = loc
	succ.show_view(succ_view, "", false)
	var en_ob := succ.find_child("Origin_tan_tu", true, false) as Button
	assert_object(en_ob).is_not_null()
	assert_true(en_ob.text.contains("[Free]"))
	assert_true(en_ob.accessibility_name.contains("free origin"))

	loc.set_locale("vi")
	succ.loc = loc
	succ.show_view(succ_view, "", false)
	var vi_ob := succ.find_child("Origin_tan_tu", true, false) as Button
	assert_object(vi_ob).is_not_null()
	assert_true(vi_ob.text.contains("[Miễn phí]"))
	assert_true(vi_ob.accessibility_name.contains("xuất thân miễn phí"))
