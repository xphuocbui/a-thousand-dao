extends DaoTestSuite
## Integration tests for Story 014 AC-1 & AC-2:
## - AC-1: 100% Loc / LocaleFormat routing across TurnController, RosewoodTheme.make_element_chip(),
##   GameMenu.mode_badge(), WikiData, PerkPickerOverlay, WayGraphView, ToastStack,
##   LocaleFormat.format_breakdown_step() (cultivation_speed_pct), LocaleFormat.graded_z1()
##   (profile k suffix + short-array bounds guard), and MarketWindow hint counter reset.
## - AC-2: Unified InputGuards IME checks across DaoDoScreen, AuctionHouse, BarterWindow, and
##   MarketWindow (both ime_get_text() != "" and ime_get_selection().y > 0, zero direct
##   ime_get_text() calls outside input_guards.gd), plus live refresh_locale() coverage across all
##   18 remaining GameWindow subclasses + EconomyWindow, MarketWindow, DaoDoScreen, PlacesPanel,
##   and open _perk_picker / _mat_picker in MapScreen (< 50 ms, 0 WorldDB writes, 0 RNG draws,
##   0 orphan nodes).

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _AbodeScreen := preload("res://src/ui/windows/abode_screen.gd")
const _AuctionHouse := preload("res://src/ui/windows/auction_house.gd")
const _BarterWindow := preload("res://src/ui/windows/barter_window.gd")
const _BeastsWindow := preload("res://src/ui/windows/beasts_window.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _CodexWindow := preload("res://src/ui/windows/codex_window.gd")
const _EconomyWindow := preload("res://src/ui/windows/economy_window.gd")
const _InventoryWindow := preload("res://src/ui/windows/inventory_window.gd")
const _MarketWindow := preload("res://src/ui/windows/market_window.gd")
const _NewsWindow := preload("res://src/ui/windows/news_window.gd")
const _ProvinceWindow := preload("res://src/ui/windows/province_window.gd")
const _QuestsWindow := preload("res://src/ui/windows/quests_window.gd")
const _RankingsWindow := preload("res://src/ui/windows/rankings_window.gd")
const _RefiningWindow := preload("res://src/ui/windows/refining_window.gd")
const _RelationshipsWindow := preload("res://src/ui/windows/relationships_window.gd")
const _SectWindow := preload("res://src/ui/windows/sect_window.gd")
const _SuccessionScreen := preload("res://src/ui/windows/succession_screen.gd")
const _TalismanScreen := preload("res://src/ui/windows/talisman_screen.gd")
const _TribulationScreen := preload("res://src/ui/windows/tribulation_screen.gd")
const _WikiWindow := preload("res://src/ui/windows/wiki_window.gd")
const _PlacesPanel := preload("res://src/ui/windows/places_panel.gd")
const _PerkPicker := preload("res://src/ui/windows/perk_picker_overlay.gd")
const _MatPicker := preload("res://src/ui/windows/companion_material_picker.gd")

static var _gd_light: GameData = null

var _sessions: Array[GameSession] = []
var _orig_ts_locale: String = ""


class _FakeTurnSession:
	extends RefCounted
	var player := {"location_id": "here"}
	var pending: bool = false
	var travel_ok: bool = true

	func has_pending_event() -> bool:
		return pending

	func run(action: Callable) -> Dictionary:
		var r: Dictionary = action.call()
		r["events"] = []
		return r

	func cultivate(_n: int) -> Dictionary:
		return {"ok": true, "lines": []}

	func mission() -> Dictionary:
		return {"ok": false, "lines": []}

	func travel(_dest: String) -> Dictionary:
		return {"ok": travel_ok, "lines": []}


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
	InputGuards.clear_test_ime_preedit()
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions.clear()
	InputGuards.clear_test_ime_preedit()
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)


static func _collect_gd_files(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_collect_gd_files(dir.path_join(d), out)


func _assert_pseudo_clean(txt: String, label: String) -> void:
	assert_false(txt.strip_edges().is_empty(), "%s must not be empty" % label)
	assert_false(txt.contains("[MISSING:"), "%s must not have [MISSING:] sentinel: %s" % [label, txt])
	assert_true(txt.contains("««") and txt.contains("»»"), "%s must carry pseudo markers: %s" % [label, txt])


func _make_loc(code: String) -> Loc:
	var gd: GameData = TestFixtures.game_data()
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc.set_locale(code)
	return loc


# --- AC-1: 100% Loc / LocaleFormat routing & graded_z1 bounds safety -----------------------------

func test_ac1_turn_controller_element_chip_and_mode_badge_routing() -> void:
	var loc_en: Loc = _make_loc("en")
	var loc_vi: Loc = _make_loc("vi")
	var loc_ps: Loc = _make_loc(Loc.PSEUDO_LOCALE)

	# 1. TurnController reminders, travel, yield, closed door, fallback across en / vi / en_PSEUDO
	var s := _FakeTurnSession.new()
	var tc := TurnController.new(s, loc_en)
	tc.reminder_alerts = [{"text": "Herb ready"}]
	tc.set_focus_yield(60)
	tc.choose_travel("p1", "Lac Ha")
	var tip_en: Dictionary = tc.reminder_tooltip()
	var lbl_en: String = tc.button_label()
	assert_true(str(tip_en.title).contains("Reminders (1)"), "EN reminder title: %s" % str(tip_en.title))
	assert_true(lbl_en.contains("Travel to Lac Ha") and lbl_en.contains("60%"), "EN travel + yield: %s" % lbl_en)

	tc.loc = loc_vi
	var tip_vi: Dictionary = tc.reminder_tooltip()
	var lbl_vi: String = tc.button_label()
	assert_true(str(tip_vi.title) != str(tip_en.title), "VI reminder title differs from EN")
	assert_true(lbl_vi != lbl_en and not lbl_vi.contains("[MISSING:"), "VI travel label localized: %s" % lbl_vi)

	tc.loc = loc_ps
	var tip_ps: Dictionary = tc.reminder_tooltip()
	_assert_pseudo_clean(str(tip_ps.title), "TurnController reminder title")
	_assert_pseudo_clean(str(tip_ps.fact), "TurnController reminder fact")
	_assert_pseudo_clean(tc.button_label(), "TurnController button_label")
	s.travel_ok = false
	tc.after_turn(tc.end_turn(), "here")
	_assert_pseudo_clean(tc.fallback_note, "TurnController travel fallback_note")

	# 2. RosewoodTheme.make_element_chip() with injected Loc vs null fallback
	var chip_en: HBoxContainer = auto_free(RosewoodTheme.make_element_chip("hoa", true, "72%", false, loc_en))
	var chip_vi: HBoxContainer = auto_free(RosewoodTheme.make_element_chip("hoa", true, "72%", false, loc_vi))
	var chip_ps: HBoxContainer = auto_free(RosewoodTheme.make_element_chip("hoa", true, "72%", false, loc_ps))
	var chip_null: HBoxContainer = auto_free(RosewoodTheme.make_element_chip("hoa", true, "72%", false, null))
	var word_en: Label = chip_en.find_child("ElementWord", false, false) as Label
	var word_vi: Label = chip_vi.find_child("ElementWord", false, false) as Label
	var word_ps: Label = chip_ps.find_child("ElementWord", false, false) as Label
	var word_null: Label = chip_null.find_child("ElementWord", false, false) as Label
	assert_true(word_en != null and word_en.text.begins_with("Fire"), "EN element chip label: %s" % word_en.text)
	assert_true(word_vi != null and word_vi.text.begins_with("Hỏa"), "VI element chip label: %s" % word_vi.text)
	assert_true(word_ps != null, "Pseudo element chip label present")
	_assert_pseudo_clean(word_ps.text, "ElementWord pseudo")
	_assert_pseudo_clean(chip_ps.accessibility_name, "ElementChip pseudo a11y")
	assert_true(word_null != null and word_null.text.contains("72%"), "Null Loc fallback works safely")

	# 3. GameMenu.mode_badge() across en / vi / en_PSEUDO
	var row_cont := {"playthrough_mode": KarmicRules.MODE_CONTINUE, "playthrough_status": KarmicRules.STATUS_SUCCESSION}
	var row_one := {"playthrough_mode": KarmicRules.MODE_ONE_LIFE, "playthrough_status": KarmicRules.STATUS_ENDED}
	var mb_en: String = GameMenu.mode_badge(row_cont, loc_en)
	var mb_vi: String = GameMenu.mode_badge(row_cont, loc_vi)
	var mb_ps: String = GameMenu.mode_badge(row_one, loc_ps)
	assert_true(mb_en.contains("Succession") and not mb_en.contains("[MISSING:"), "EN mode_badge: %s" % mb_en)
	assert_true(mb_vi != mb_en and not mb_vi.contains("[MISSING:"), "VI mode_badge: %s" % mb_vi)
	_assert_pseudo_clean(mb_ps, "GameMenu.mode_badge pseudo")


func test_ac1_wiki_perk_way_breakdown_toast_graded_z1_and_market_hints() -> void:
	var gd: GameData = TestFixtures.game_data()
	var loc_en: Loc = _make_loc("en")
	var loc_vi: Loc = _make_loc("vi")
	var loc_ps: Loc = _make_loc(Loc.PSEUDO_LOCALE)

	# 1. WikiData formation, trait, element, realm across en / vi / en_PSEUDO
	var f_en: Dictionary = WikiData.view(gd, "formation:tam_tai", loc_en)
	var f_vi: Dictionary = WikiData.view(gd, "formation:tam_tai", loc_vi)
	var f_ps: Dictionary = WikiData.view(gd, "formation:tam_tai", loc_ps)
	assert_eq(str(f_en.category), "Formation")
	assert_true(str(f_vi.category) != str(f_en.category), "VI wiki formation category differs from EN")
	_assert_pseudo_clean(str(f_ps.category), "WikiData formation category pseudo")
	assert_true(Array(f_ps.facts).size() > 0)
	_assert_pseudo_clean(str(Array(f_ps.facts)[0]), "WikiData formation fact[0] pseudo")

	var tr_id: String = str(gd.file("traits").personality[0].id)
	var t_ps: Dictionary = WikiData.view(gd, "trait:" + tr_id, loc_ps)
	assert_true(Array(t_ps.facts).size() > 0)
	_assert_pseudo_clean(str(Array(t_ps.facts)[0]), "WikiData trait fact[0] pseudo")

	# 2. PerkPickerOverlay.build_offer_view() with purity_all & notes
	var pv_en: Dictionary = _PerkPicker.build_offer_view(gd, ["linh_can_thuan_tinh"], "birth", "thien_dinh", false, {}, loc_en)
	var pv_vi: Dictionary = _PerkPicker.build_offer_view(gd, ["linh_can_thuan_tinh"], "birth", "thien_dinh", false, {}, loc_vi)
	var pv_ps: Dictionary = _PerkPicker.build_offer_view(gd, ["linh_can_thuan_tinh"], "birth", "thien_dinh", false, {}, loc_ps)
	var fx_en: String = " ".join(PackedStringArray(pv_en.perks[0].effects))
	var fx_vi: String = " ".join(PackedStringArray(pv_vi.perks[0].effects))
	var fx_ps: String = " ".join(PackedStringArray(pv_ps.perks[0].effects))
	assert_true(fx_en.contains("Spiritual Roots") and not fx_en.contains("[MISSING:"), "EN perk purity line: %s" % fx_en)
	assert_true(fx_vi != fx_en and not fx_vi.contains("[MISSING:"), "VI perk purity line: %s" % fx_vi)
	_assert_pseudo_clean(fx_ps, "PerkPickerOverlay effects pseudo")
	_assert_pseudo_clean(str(pv_ps.perks[0].notes[0]), "PerkPickerOverlay note pseudo")

	# 3. WayGraphView._format_marginal_line() & LocaleFormat.format_breakdown_step() (cultivation_speed_pct)
	var wgv: WayGraphView = auto_free(WayGraphView.new())
	wgv.loc = loc_vi
	var mg_vi: String = wgv._format_marginal_line({"stat": "cultivation_speed_pct", "raw": 12.5, "marginal": 6.25, "curved": true, "above_cap": false})
	assert_true(mg_vi.contains("Tốc độ tu luyện") and mg_vi.contains("12,5"), "WayGraphView marginal VI: %s" % mg_vi)
	wgv.loc = loc_ps
	var mg_ps: String = wgv._format_marginal_line({"stat": "cultivation_speed_pct", "raw": 12.5, "marginal": 6.25, "curved": true, "above_cap": false})
	_assert_pseudo_clean(mg_ps, "WayGraphView marginal pseudo")

	var bd_step_en: Dictionary = loc_en.fmt.format_breakdown_step({"op": "add_pct", "label": "cultivation_speed_pct", "value": 15.0, "after": 23.0})
	var bd_step_vi: Dictionary = loc_vi.fmt.format_breakdown_step({"op": "add_pct", "label": "cultivation_speed_pct", "value": 15.0, "after": 23.0})
	assert_true(str(bd_step_en.text).contains("Cultivation speed"), "EN breakdown localizes cultivation_speed_pct: %s" % str(bd_step_en.text))
	assert_true(str(bd_step_vi.text).contains("Tốc độ tu luyện"), "VI breakdown localizes cultivation_speed_pct: %s" % str(bd_step_vi.text))
	assert_false(str(bd_step_en.text).contains("cultivation_speed_pct"), "Raw stat key never leaks into EN breakdown")

	# 4. ToastStack: achievement id meta + name/desc re-resolution + single-pass _ui_text + [MISSING:]
	var ts: ToastStack = auto_free(ToastStack.new())
	ts.loc = loc_en
	add_child(ts)
	ts.push_achievement({"id": "truc_co", "name": "Foundation Established", "desc": "Fallback EN"})
	var card_en: Node = ts._active[0].node
	assert_eq(str(card_en.get_meta(&"achievement_id", "")), "truc_co", "Toast card stores achievement_id meta")
	var desc_en_lbl: Label = card_en.find_child("ToastDesc", true, false) as Label
	assert_true(desc_en_lbl != null, "ToastDesc exists in EN")
	var desc_en_txt: String = desc_en_lbl.text

	ts.loc = loc_vi
	ts.refresh_locale()
	var card_vi: Node = ts._active[0].node
	var title_vi_lbl: Label = card_vi.find_child("ToastMessage", true, false) as Label
	var desc_vi_lbl: Label = card_vi.find_child("ToastDesc", true, false) as Label
	assert_true(title_vi_lbl != null and title_vi_lbl.text.contains("Trúc Cơ Thành Công"), "ToastStack refreshes achievement name in VI")
	assert_true(desc_vi_lbl != null and desc_vi_lbl.text != desc_en_txt, "ToastStack refreshes achievement desc in VI")
	# Single-pass substitution & missing key preservation
	var single_pass: String = ts._ui_text("toast.generic", {"text": "{missing_token}"})
	assert_eq(single_pass, "{missing_token}", "ToastStack _ui_text uses single-pass token substitution")
	var missing_sentinel: String = ts._ui_text("ui.nonexistent.key_xyz")
	assert_eq(missing_sentinel, "[MISSING:ui.nonexistent.key_xyz]", "ToastStack _ui_text preserves [MISSING:]")

	# 5. LocaleFormat.graded_z1() profile k suffix (en/vi/zh_CN) + short array (< 4) bounds safety
	var loc_zh := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	assert_eq(loc_zh.set_locale("zh_CN"), "zh_CN")
	assert_eq(loc_en.fmt.decompose_lt(1000000000.0, "graded_z1"), "1kS")
	assert_eq(loc_vi.fmt.decompose_lt(1000000000.0, "graded_z1"), "1kC")
	assert_eq(loc_zh.fmt.decompose_lt(1000000000.0, "graded_z1"), "1千极")

	var short_cfg := {
		"default_fallback_locale": "en",
		"enabled_locales": ["en"],
		"locale_profiles": {
			"en": {
				"sep_thou": ",",
				"sep_dec": ".",
				"lt_units_z1": ["A", "B"],
				"lt_units_full": ["One"],
			}
		}
	}
	var short_fmt := LocaleFormat.new(short_cfg)
	assert_eq(short_fmt.decompose_lt(1000000000.0, "graded_z1"), "1kS", "Short lt_units_z1 (< 4) safely falls back without OOB")
	assert_eq(short_fmt.decompose_lt(1234567.0, "graded"), "1 Supreme 23 High 45 Mid 67 Lower", "Short lt_units_full (< 4) safely falls back without OOB")

	# 6. MarketWindow _first_use_hints_remaining per-instance & reset_session()
	var mw1: GameWindow = auto_free(_MarketWindow.new())
	var mw2: GameWindow = auto_free(_MarketWindow.new())
	mw1._first_use_hints_remaining = 0
	assert_eq(mw2._first_use_hints_remaining, 3, "MarketWindow hint counter is per-instance")
	mw1.reset_session()
	assert_eq(mw1._first_use_hints_remaining, 3, "MarketWindow.reset_session() restores hint counter")


# --- AC-2: Unified InputGuards IME & Complete GameWindow.refresh_locale() Coverage ----------------

func test_ac2_no_adhoc_ime_or_deprecated_gd_calls_and_ime_selection_guard() -> void:
	var ui_files: Array[String] = []
	_collect_gd_files("res://src/ui", ui_files)
	var ime_hits: Array[String] = []
	var gd_hits: Array[String] = []
	var gd_re := RegEx.new()
	gd_re.compile("\\bgd\\.(?:realm_label|format_mod|element_name)\\s*\\(")

	for path in ui_files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var raw: String = lines[i]
			var code: String = raw.split("#")[0]
			if path != "res://src/ui/input/input_guards.gd" and code.contains("ime_get_text("):
				ime_hits.append("%s:%d" % [path, i + 1])
			if gd_re.search(code) != null:
				gd_hits.append("%s:%d" % [path, i + 1])

	assert_true(ime_hits.is_empty(), "Zero direct ime_get_text() calls outside input_guards.gd:\n" + "\n".join(ime_hits))
	assert_true(gd_hits.is_empty(), "Zero deprecated gd.realm_label/format_mod/element_name calls in src/ui:\n" + "\n".join(gd_hits))

	# Test both ime_get_text() != "" AND ime_get_selection().y > 0 with empty text
	var dds: DaoDoScreen = auto_free(DaoDoScreen.new())
	dds.loc = _make_loc("en")
	add_child(dds)
	dds.show_view({"points": 3, "open": [], "frontier": []}, DaoDoScreen.TAB_DAO_DO, false)

	for hook in [
		{"text": "a", "sel": Vector2i.ZERO, "label": "non-empty preedit"},
		{"text": "", "sel": Vector2i(0, 2), "label": "empty text with ime_get_selection().y > 0"},
	]:
		InputGuards.set_test_ime_preedit(str(hook.text), hook.sel as Vector2i)
		assert_true(DaoDoScreen.is_ime_active(), "DaoDoScreen IME active (%s)" % str(hook.label))
		assert_true(_AuctionHouse.is_text_input_active(null), "AuctionHouse IME active (%s)" % str(hook.label))
		assert_true(_BarterWindow.is_text_input_active(null), "BarterWindow IME active (%s)" % str(hook.label))
		assert_true(_MarketWindow.is_text_input_active(null), "MarketWindow IME active (%s)" % str(hook.label))

		# M hotkey in DaoDoScreen must NOT toggle mastery mode while IME is composing
		var m_ev := InputEventKey.new()
		m_ev.physical_keycode = KEY_M
		m_ev.keycode = KEY_M
		m_ev.pressed = true
		m_ev.echo = false
		dds._unhandled_input(m_ev)
		assert_false(dds._mastery_mode, "DaoDoScreen M hotkey suppressed during IME (%s)" % str(hook.label))

		# cancel_inline() cancels IME composition cleanly
		assert_true(dds.cancel_inline(), "DaoDoScreen.cancel_inline() cancels IME (%s)" % str(hook.label))
		assert_false(InputGuards.is_ime_composing(), "IME cleared after cancel_inline() (%s)" % str(hook.label))


func test_ac2_all_game_window_subclasses_implement_refresh_locale_and_live_switch_under_50ms() -> void:
	var gd: GameData = _light_gd()
	var loc_en: Loc = _make_loc("en")
	var loc_vi: Loc = _make_loc("vi")
	var loc_ps: Loc = _make_loc(Loc.PSEUDO_LOCALE)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	# Verify every one of the 18 + 2 GameWindow subclasses + DaoDoScreen + PlacesPanel overrides/exposes refresh_locale()
	var window_scripts: Array = [
		_AbodeScreen, _AuctionHouse, _BarterWindow, _BeastsWindow, _CharacterWindow,
		_CodexWindow, _EconomyWindow, _InventoryWindow, _MarketWindow, _NewsWindow,
		_ProvinceWindow, _QuestsWindow, _RankingsWindow, _RefiningWindow,
		_RelationshipsWindow, _SectWindow, _SuccessionScreen, _TalismanScreen,
		_TribulationScreen, _WikiWindow, DaoDoScreen, _PlacesPanel,
	]
	for scr in window_scripts:
		var inst: Control = scr.new()
		assert_true(inst.has_method(&"refresh_locale"), "%s defines refresh_locale()" % str(scr.resource_path))
		inst.set("loc", loc_en)
		add_child(inst)
		inst.call("refresh_locale")
		inst.set("loc", loc_vi)
		inst.call("refresh_locale")
		inst.set("loc", loc_ps)
		inst.call("refresh_locale")
		remove_child(inst)
		inst.free()

	# Also verify MapScreen live switch < 50 ms with open _perk_picker & _mat_picker, 0 WorldDB writes, 0 RNG draws
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess: GameSession = TestFixtures.cached_session(77, {"mode": "roll", "name": "Lâm Phong", "gender": "male", "origin": "tan_tu"}, gd, llm)
	_sessions.append(sess)
	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--demo", "--dev-locales"])
	ms.gd = gd
	ms.session = sess
	ms._llm = llm
	add_child(ms)
	await get_tree().process_frame

	ms._settings.set_value("locale", "en")
	await get_tree().process_frame

	# Open both _perk_picker and _mat_picker to verify MapScreen._on_locale_changed refreshes them
	var pview: Dictionary = _PerkPicker.sample_view("birth_fated", gd, ms.loc_service())
	ms._perk_picker.open_picker(pview, null)
	ms._mat_picker.open_picker(_BeastsWindow.sample_material_picker_view("beast"), {"name": "Hawk"}, null)

	var before_dict: String = TestFixtures.state_digest(sess)
	var before_rng: int = int(sess.rng.state)

	# Warmup switch to vi, then measure en <-> vi <-> en_PSEUDO
	ms._settings.set_value("locale", "vi")
	ms._settings.set_value("locale", "en")
	var t0: int = Time.get_ticks_usec()
	ms._settings.set_value("locale", "vi")
	var switch_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(switch_ms < 50.0, "Live locale switch took %.2f ms (< 50.0 ms)" % switch_ms)

	ms._settings.set_value("locale", Loc.PSEUDO_LOCALE)
	assert_true(ms._perk_picker.visible and ms._mat_picker.visible, "Pickers remain open across live switch")
	_assert_pseudo_clean(ms._mat_picker.cancel_button().text, "MatPicker cancel button after live switch")

	assert_eq(int(sess.rng.state), before_rng, "0 session.rng draws during live locale switch")
	assert_eq(TestFixtures.state_digest(sess), before_dict, "0 WorldDB/GameSession writes during live locale switch")

	ms._perk_picker.close_picker()
	ms._mat_picker.close_picker(false)
	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	await get_tree().process_frame

	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes left after all window + MapScreen refresh_locale tests")
