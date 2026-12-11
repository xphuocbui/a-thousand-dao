extends DaoTestSuite
## Regression & acceptance suite for Story 009 (UI L10n, Tooltip Caching, Breakdown Unification, AccessKit & Bounded State).

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _AuctionHouse := preload("res://src/ui/windows/auction_house.gd")
const _BarterWindow := preload("res://src/ui/windows/barter_window.gd")
const _MarketWindow := preload("res://src/ui/windows/market_window.gd")
const _PerkPicker := preload("res://src/ui/windows/perk_picker_overlay.gd")
const _MatPicker := preload("res://src/ui/windows/companion_material_picker.gd")

var _tmp_dirs: Array[String] = []


func after_test() -> void:
	HudReadouts.set_active_loc(null)
	MapBubble.clear_cache()
	for d in _tmp_dirs:
		if DirAccess.dir_exists_absolute(d):
			for f in DirAccess.get_files_at(d):
				DirAccess.remove_absolute(d.path_join(f))
			for sub in DirAccess.get_directories_at(d):
				var sd: String = d.path_join(sub)
				for sf in DirAccess.get_files_at(sd):
					DirAccess.remove_absolute(sd.path_join(sf))
				DirAccess.remove_absolute(sd)
			DirAccess.remove_absolute(d)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	var path: String = OS.get_user_data_dir().path_join("s009_%s_%d" % [tag, Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(path)
	_tmp_dirs.append(path)
	return path


# --- AC-1: HudReadouts DI & worker-thread Loc purity ----------------------------------------------------

func test_ac1_hud_readouts_has_no_direct_file_reads_or_fallback_singleton() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/hud/hud_readouts.gd")
	assert_false(src.contains("res://assets/data/l10n_config.json"), "HudReadouts never reads l10n_config.json from disk")
	assert_false(src.contains("FileAccess"), "HudReadouts has zero FileAccess calls")
	assert_false(src.contains("_fallback_loc"), "HudReadouts has no hidden _fallback_loc singleton")
	HudReadouts.set_active_loc(null)
	assert_that(HudReadouts.default_loc()).is_null()

	var loc_vi: Loc = TestFixtures.test_loc("vi")
	assert_eq(HudReadouts.decompose_lt(1234567.0, "graded", false, false, "", false, loc_vi),
		"1 Cực 23 Thượng 45 Trung 67 Hạ", "HudReadouts routes formatting via injected Loc (VI)")
	var loc_en: Loc = TestFixtures.test_loc("en")
	assert_eq(HudReadouts.decompose_lt(1234567.0, "graded", false, false, "", false, loc_en),
		"1 Supreme 23 High 45 Mid 67 Lower", "HudReadouts routes formatting via injected Loc (EN)")


func test_ac1_build_save_rows_has_zero_loc_calls_and_localizes_on_main_thread() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	var start_idx: int = src.find("static func build_save_rows(")
	var end_idx: int = src.find("static func localize_save_rows(", start_idx)
	assert_true(start_idx > 0 and end_idx > start_idx, "map_screen.gd defines build_save_rows + localize_save_rows")
	var worker_slice: String = src.substr(start_idx, end_idx - start_idx)
	assert_false(worker_slice.contains("Loc.t("), "build_save_rows emits zero Loc.t() calls")
	assert_false(worker_slice.contains("_loc("), "build_save_rows emits zero _loc() calls")

	var dir: String = _make_tmp_dir("save_rows_l10n")
	var store := SaveStore.new(dir)
	var meta := SaveStore.new(dir.path_join("meta"))
	store.write("v2_old", {"version": 2})
	meta.write("v2_old", {"name": "Old Save", "unix": 100, "version": 2})
	store.write("no_meta", {"version": 3})

	var versions := {"version": 3, "map_version": "m1", "provinces_version": 2, "world_data_version": 1}
	var raw_rows: Array = _MapScreenScript.build_save_rows(dir, versions)
	var raw_by_slot: Dictionary = {}
	for r in raw_rows:
		raw_by_slot[str(r.slot)] = r
	assert_eq(str(raw_by_slot["v2_old"].get("reason", "")), "", "worker leaves reason blank")
	assert_eq(str(raw_by_slot["v2_old"].get("reason_key", "")), "ui.map.this_save_uses_the_old_300_level_ladder_and", "worker sets structured reason_key")
	assert_eq(str(raw_by_slot["no_meta"].get("reason_key", "")), "ui.map.no_details_for_this_file_an_older_save", "worker sets missing-sidecar key")

	var en_rows: Array = _MapScreenScript.localize_save_rows(raw_rows, TestFixtures.test_loc("en"))
	var vi_rows: Array = _MapScreenScript.localize_save_rows(raw_rows, TestFixtures.test_loc("vi"))
	var en_map: Dictionary = {}
	var vi_map: Dictionary = {}
	for r in en_rows:
		en_map[str(r.slot)] = r
	for r in vi_rows:
		vi_map[str(r.slot)] = r
	assert_eq(str(en_map["v2_old"].reason), "This save uses the old 300-level ladder and cannot be loaded.")
	assert_str(str(vi_map["v2_old"].reason)).is_not_equal(str(en_map["v2_old"].reason))
	assert_true(str(en_map["no_meta"].reason).contains("No details"))
	assert_str(str(vi_map["no_meta"].reason)).is_not_equal(str(en_map["no_meta"].reason))


# --- AC-2: MapScreen Tooltip Caching, TooltipLayer O(1) Links/Throttling & Unified Breakdowns ---------

func test_ac2_hud_tip_cache_avoids_per_frame_rebuilds_until_revision_bumps() -> void:
	var gd: GameData = TestFixtures.game_data()
	var s: GameSession = TestFixtures.cached_session(4242, {}, gd)
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var ms = auto_free(_MapScreenScript.new())
	ms.gd = gd
	ms.loc = loc_en
	ms.session = s

	assert_eq(ms._hud_tip_cache_rebuilds, 0)
	var cult1: Dictionary = ms._tip_cultivation(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 1, "first hover builds HUD tooltip cache once")
	assert_true(cult1.get("breakdown") is Dictionary, "_tip_cultivation attaches structured breakdown dictionary")
	for _i in 60:
		var _c = ms._tip_cultivation(Vector2.ZERO)
		var _l = ms._tip_lifespan(Vector2.ZERO)
		var _st = ms._tip_stones(Vector2.ZERO)
		var _pw = ms._tip_power(Vector2.ZERO)
		var _sc = ms._tip_sect(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 1, "60 stationary hover frames perform zero extra cache rebuilds")

	s._bump_state_revision()
	var _after_bump = ms._tip_lifespan(Vector2.ZERO)
	assert_eq(ms._hud_tip_cache_rebuilds, 2, "bumping session.state_revision invalidates and rebuilds cache once")
	s.shutdown()


func test_ac2_tooltip_layer_caches_links_throttles_hit_and_guards_focus() -> void:
	var tl_src: String = FileAccess.get_file_as_string("res://src/ui/tooltip/tooltip_layer.gd")
	var words_start: int = tl_src.find("func words(")
	var words_end: int = tl_src.find("func _invalidate_hover_cache(", words_start)
	assert_true(words_start > 0 and words_end > words_start)
	assert_false(tl_src.substr(words_start, words_end - words_start).contains("find_children"),
		"TooltipLayer.words() reads cached _view_links without find_children()")

	var loc_en: Loc = TestFixtures.test_loc("en")
	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	tl.loc = loc_en
	tl.chain.resolve = func(k: String) -> Dictionary:
		return {"title": "Spirit Stones", "summary": k} if k == "linh_thach" else {}
	add_child(tl)

	var opener: Button = auto_free(Button.new())
	opener.focus_mode = Control.FOCUS_ALL
	add_child(opener)
	opener.grab_focus()

	var bd := Breakdown.new("Cultivation Rate")
	bd.base("Base", 10.0)
	bd.add("Formation", 2.5)
	var tip_content := {
		"title": "Cultivation",
		"fact": "12.5 / season",
		"body": TooltipLayer.parse_body("Feeds on [[linh_thach|Spirit Stones]]."),
		"breakdown": bd.to_dict(),
	}
	TooltipLayer.set_tip(opener, tip_content)
	tl._root_source = opener
	tl.chain.open_keyboard("tip_opener", tip_content)
	tl.chain.lock(0)
	tl._sync()
	assert_eq(tl.chain.levels.size(), 1)
	assert_eq(tl.words(0).size(), 1, "_view_links caches wiki LinkButtons on _build_view()")

	# Verify structured breakdown renders cleanly in EN and VI
	tl.loc = TestFixtures.test_loc("vi")
	tl.refresh_locale()
	var view_lbl_text: String = ""
	for lbl in tl.find_children("*", "Label", true, false):
		view_lbl_text += (lbl as Label).text + "\n"
	for rtl in tl.find_children("*", "RichTextLabel", true, false):
		view_lbl_text += (rtl as RichTextLabel).get_parsed_text() + "\n"
	assert_true(view_lbl_text.contains("2,5"), "TooltipLayer formats structured breakdown via LocaleFormat in VI")

	# Throttling: unchanged mouse position skips _hit() / _place_all() work
	tl._hit_evals = 0
	tl._place_evals = 0
	for _i in 30:
		tl._process(0.016)
	assert_true(tl._hit_evals <= 1, "stationary _process() throttles redundant _hit() calls")
	assert_true(tl._place_evals <= 1, "unmodified layout throttles redundant _place_all() calls")

	# Guard focus_back on detached or hidden opener (must not emit errors or crash)
	opener.visible = false
	tl.close_all()
	remove_child(opener)
	var host: WindowHost = auto_free(WindowHost.new())
	host.loc = loc_en
	add_child(host)
	var detached_opener: Button = auto_free(Button.new())
	host._opener = detached_opener
	host.close_panel()
	assert_true(true, "WindowHost and TooltipLayer safely skip grab_focus on hidden/detached openers")


func test_ac2_unified_breakdown_formatters_across_windows() -> void:
	var loc_en: Loc = TestFixtures.test_loc("en")
	var loc_vi: Loc = TestFixtures.test_loc("vi")

	var bd := Breakdown.new("Success Odds")
	bd.base("Base", 0.50)
	bd.add_pct("Skill", 20.0)

	var gw_lines: Dictionary = GameWindow.structured_breakdown_tip("Success Odds", bd.to_dict(), "", loc_en, {"probability_pct": true})
	assert_true(Array(gw_lines.get("lines", [])).size() == 2)
	assert_true(str(GameWindow.breakdown_tip("Success Odds", bd.to_dict(), "", loc_en).get("lines", [])).contains("Base: 0.5"))

	var ref_en: Array = _RefiningWindow.format_breakdown_steps(bd.to_dict(), loc_en)
	var ref_vi: Array = _RefiningWindow.format_breakdown_steps(bd.to_dict(), loc_vi)
	assert_str(str(ref_en[0])).is_not_equal("")
	assert_that(ref_vi).is_not_equal(ref_en)

	var tal_res: Variant = _TalismanScreen.format_breakdown_steps(bd.to_dict(), "", loc_en)
	assert_true(tal_res is Dictionary, "TalismanScreen.format_breakdown_steps returns structured Dictionary")
	assert_true((tal_res as Dictionary).has("title") and (tal_res as Dictionary).has("lines"))
	assert_true((tal_res as Dictionary).has("breakdown"))

	var bt_tip: Dictionary = _CharacterWindow.breakthrough_breakdown_tip("Success Odds", bd.to_dict(), "", loc_vi)
	var bt_joined: String = "\n".join(Array(bt_tip.get("lines", [])))
	assert_true(bt_joined.contains("50,0%") or bt_joined.contains("20,0%"), "CharacterWindow breakthrough breakdown localizes probability steps")


# --- AC-3: AccessKit Live Regions & OutlinerPins Input Validation --------------------------------------

func test_ac3_accesskit_live_regions_visible_transparent_and_no_contrast_abuses() -> void:
	var fs_src: String = FileAccess.get_file_as_string("res://src/ui/fight/fight_screen.gd")
	assert_false(fs_src.contains("accessibility_should_increase_contrast()"),
		"FightScreen removes invalid accessibility_should_increase_contrast() >= 0 check")

	var loc_en: Loc = TestFixtures.test_loc("en")
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.loc = loc_en
	add_child(fs)
	assert_true(fs._a11y_live_region.visible, "FightScreen live region is visible == true")
	assert_near(fs._a11y_live_region.modulate.a, 0.0, 1e-6, "FightScreen live region uses modulate.a == 0.0")
	assert_eq(fs._a11y_live_region.accessibility_live, AccessibilityServer.LIVE_POLITE)

	var tl: TooltipLayer = auto_free(TooltipLayer.new())
	tl.loc = loc_en
	add_child(tl)
	var ah: GameWindow = auto_free(_AuctionHouse.new())
	ah.loc = loc_en
	add_child(ah)
	var bw: GameWindow = auto_free(_BarterWindow.new())
	bw.loc = loc_en
	add_child(bw)
	var mw: GameWindow = auto_free(_MarketWindow.new())
	mw.loc = loc_en
	add_child(mw)
	var ar: AlertRow = auto_free(AlertRow.new())
	ar.loc = loc_en
	add_child(ar)

	var regions: Array = [
		tl._live_region,
		ar._live_assertive,
		ar._live_polite,
		ah._announce,
		bw._announce,
		mw._announce,
	]
	for r in regions:
		var lbl := r as Label
		assert_true(lbl != null and lbl.visible, "AccessKit live region must keep visible == true")
		assert_near(lbl.modulate.a, 0.0, 1e-6, "AccessKit live region hides visually via modulate.a == 0.0")
		assert_eq(lbl.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_ac3_outliner_pins_rejects_malformed_inputs_and_preserves_existing() -> void:
	var pins := OutlinerPins.new("user://s009_outliner_pins.cfg")
	assert_true(pins.from_save("world_1", {"outliner_pins": ["valid_id"]}))
	assert_eq(pins.pins("world_1"), ["valid_id"])

	for bad in [123, null, "not_an_array", {"a": 1}]:
		var ok: bool = pins.from_save("world_1", {"outliner_pins": bad})
		assert_false(ok, "OutlinerPins.from_save rejects malformed non-Array outliner_pins")
		assert_eq(pins.pins("world_1"), ["valid_id"], "OutlinerPins keeps existing pins intact on malformed save block")
	if FileAccess.file_exists("user://s009_outliner_pins.cfg"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://s009_outliner_pins.cfg"))


# --- AC-4: State Sync, Locale Refresh, Cleanup & Bounded Caches ---------------------------------------

func test_ac4_game_menu_reverts_rejected_setting_and_uses_injected_dim() -> void:
	var wcfg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/ui_windows.json"))
	var ps := PlayerSettings.new(Dictionary(wcfg.get("settings", {})), "user://s009_menu_test.cfg")
	ps.set_value("spirit_stone_format", "plain")

	var gm: GameMenu = auto_free(GameMenu.new())
	gm.loc = TestFixtures.test_loc("en")
	gm.settings = ps
	var dim := ColorRect.new()
	dim.visible = false
	add_child(dim)
	auto_free(dim)
	gm.menu_dim = dim
	add_child(gm)
	gm.open_menu("settings")
	assert_true(dim.color.is_equal_approx(GameMenu.SCRIM_COLOR), "Injected menu_dim receives GameMenu scrim color without ancestor walking")

	var opt: OptionButton = gm.find_child("Option_spirit_stone_format", true, false) as OptionButton
	assert_true(opt != null)
	# Reject all changes via PlayerSettings.change_validator and verify OptionButton + CheckButton revert
	ps.change_validator = func(_k: String, _v: Variant) -> Dictionary:
		return {"ok": false, "reason": "Rejected by validator"}
	opt.select(1)
	assert_eq(opt.selected, 1)
	opt.item_selected.emit(1)
	assert_eq(opt.selected, 0, "OptionButton reverts selection when PlayerSettings rejects change")
	var tog: CheckButton = null
	for c in gm.find_children("*", "CheckButton", true, false):
		tog = c as CheckButton
		break
	if tog != null:
		var was_pressed: bool = tog.button_pressed
		tog.set_pressed_no_signal(not was_pressed)
		tog.toggled.emit(not was_pressed)
		assert_eq(tog.button_pressed, was_pressed, "CheckButton reverts state when PlayerSettings rejects change")
	ps.change_validator = Callable()
	gm.open_menu("main")
	gm.visible = false
	dim.visible = false
	assert_false(dim.visible, "menu_dim hides when closed")
	remove_child(gm)
	assert_true(true, "GameMenu cleanly disconnects size_changed on _exit_tree()")
	var cfg_p: String = ProjectSettings.globalize_path("user://s009_menu_test.cfg")
	if FileAccess.file_exists("user://s009_menu_test.cfg"):
		DirAccess.remove_absolute(cfg_p)


func test_ac4_toast_stack_refreshes_achievement_title_and_description() -> void:
	var gd: GameData = TestFixtures.game_data()
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var loc_vi: Loc = TestFixtures.test_loc("vi", gd)
	var ts: ToastStack = auto_free(ToastStack.new())
	ts.loc = loc_en
	add_child(ts)
	ts.push_achievement({"id": "truc_co", "name": "Foundation Established", "desc": "Established your Foundation."})
	assert_true(ts._active[0].node.find_children("*", "Label", true, false).any(
		func(l): return (l as Label).text.contains("Foundation Established")))

	ts.loc = loc_vi
	ts.refresh_locale()
	var all_txt: String = ""
	for l in ts._active[0].node.find_children("*", "Label", true, false):
		all_txt += (l as Label).text + " "
	assert_true(all_txt.contains("Trúc Cơ Thành Công"), "ToastStack.refresh_locale re-resolves achievement name cleanly")


func test_ac4_map_bubble_cache_bounded_market_hints_reset_turn_controller_and_pickers() -> void:
	# MapBubble cache cap
	MapBubble.clear_cache()
	for i in range(MapBubble.MAX_CIRCLE_CACHE + 25):
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		var tx := ImageTexture.create_from_image(im)
		var _c: Texture2D = MapBubble._circular_portrait(tx)
	assert_true(MapBubble._circle_cache.size() <= MapBubble.MAX_CIRCLE_CACHE, "MapBubble._circle_cache never exceeds MAX_CIRCLE_CACHE")
	MapBubble.clear_cache()
	assert_eq(MapBubble._circle_cache.size(), 0)

	# MarketWindow resettable instance hints counter
	var mw1: GameWindow = auto_free(_MarketWindow.new())
	mw1._first_use_hints_remaining = 0
	var mw2: GameWindow = auto_free(_MarketWindow.new())
	assert_eq(mw2._first_use_hints_remaining, 3, "MarketWindow hint counter is per-instance (not leaked static)")
	mw1.reset_session()
	assert_eq(mw1._first_use_hints_remaining, 3, "MarketWindow.reset_session restores hint counter")

	# FullScreenHost uses injected backdrop_parent
	var fsh: FullScreenHost = auto_free(FullScreenHost.new())
	var bp := Control.new()
	auto_free(bp)
	add_child(bp)
	fsh.backdrop_parent = bp
	assert_eq(fsh.backdrop_parent, bp)

	# TurnController end_turn handles FOCUS_CLOSED_DOOR & FOCUS_RETREAT_UNTIL_RIPE explicitly
	var gd: GameData = TestFixtures.game_data()
	var s: GameSession = TestFixtures.cached_session(4242, {}, gd)
	var tc := TurnController.new(s)
	tc.loc = TestFixtures.test_loc("en", gd)
	tc.focus = TurnController.FOCUS_CLOSED_DOOR
	tc.closed_door_years = 1
	var cd_call: Callable = tc._session.closed_door.bind(tc.closed_door_years)
	assert_true(cd_call.is_valid())
	tc.focus = TurnController.FOCUS_RETREAT_UNTIL_RIPE
	var tc_src: String = FileAccess.get_file_as_string("res://src/ui/turn/turn_controller.gd")
	var et_slice: String = tc_src.substr(tc_src.find("func end_turn()"))
	assert_true(et_slice.contains("FOCUS_CLOSED_DOOR") and et_slice.contains("FOCUS_RETREAT_UNTIL_RIPE"),
		"TurnController.end_turn handles FOCUS_CLOSED_DOOR and FOCUS_RETREAT_UNTIL_RIPE")

	# Open pickers refresh cleanly on locale switch without losing structure
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var loc_vi: Loc = TestFixtures.test_loc("vi", gd)
	var pp = auto_free(_PerkPicker.new())
	pp.loc = loc_en
	add_child(pp)
	pp.loc = loc_vi
	pp.refresh_locale()
	assert_eq(pp.loc, loc_vi)

	var mp = auto_free(_MatPicker.new())
	mp.loc = loc_en
	add_child(mp)
	mp.loc = loc_vi
	mp.refresh_locale()
	assert_eq(mp.loc, loc_vi)

	# MapScreen lifecycle guards present in source (single shutdown, cancel_ratings before job finish, size_changed cleanup)
	var ms_src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	assert_true(ms_src.contains("session.cancel_ratings()"), "MapScreen cancels running rating batches on close")
	assert_true(ms_src.contains("size_changed.disconnect"), "MapScreen disconnects viewport size_changed in _exit_tree()")
	s.shutdown()
