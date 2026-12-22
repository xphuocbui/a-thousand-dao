extends DaoTestSuite
## Phase 3 (Lane P3-B — Story S3.2) UI Contract Suite:
## - `GodModeDrawer` Tab 6 (`Rules & Forge`) rendering, zero `WorldDB` ref (`ADR-0006`),
##   zero raw Unicode chrome (`R-2`), 4 Storyteller presets, 6 clamped dials, `bypass_caps` guard,
##   and all 5 Forge forms (`create_cultivator`, `drop_relic_lure`, `found_sect`, `bless_bloodline`,
##   `shatter_sect` with cinnabar `#84191B` irreversible confirm guard, `R-3`).
## - All 10 Story Seeds (5 original + 5 Grand-Sim v2) localized in EN and VI.
## - Map-Click Cursor Mode (`pick_on_map_requested("province" | "tile_drop" | "sect")`),
##   `36 px` Z1a `MapClickTargetBanner`, `Esc` (Rung-1) cancel without closing Drawer,
##   target resolution, and `expected_state_revision` preservation across mutations.
## - 100% EN/VI symmetry & `en_PSEUDO` resolution in `assets/data/l10n/{en,vi}/observer_mode.json`.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")

const _BANNED_UNICODE_CHROME: Array[String] = ["◆", "◈", "✦", "●", "◇", "★", "▸"]

static var _headless_gd_cached: GameData = null

var _shared_ms: Control = null
var _shared_session: GameSession = null


static func _make_gd() -> GameData:
	if _headless_gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_headless_gd_cached = gd
	return _headless_gd_cached


static func _key_ev(key: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.echo = false
	ev.keycode = key
	ev.physical_keycode = key
	return ev


static func _find_cinnabar_buttons(root: Node) -> Array[Button]:
	var out: Array[Button] = []
	for nd in root.find_children("*", "Button", true, false):
		var b: Button = nd as Button
		if b == null or not b.visible:
			continue
		var sb: StyleBox = b.get_theme_stylebox(&"normal")
		if sb is StyleBoxFlat:
			var col: Color = (sb as StyleBoxFlat).bg_color
			if col.is_equal_approx(Color("#84191B")):
				out.append(b)
	return out


func before() -> void:
	super.before()
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null, TestFixtures.tree())
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		23, {"start_mode": "observer"}, TestFixtures.cached_small_world(23, false), "observer"
	)
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	var sb_r: Dictionary = s.enable_sandbox_mode()
	assert_true(bool(sb_r.get("ok", false)), "sandbox mode enabled cleanly")
	_shared_session = s

	var ms: Control = _MapScreen.new()
	ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
	ms.gd = gd
	ms.session = s
	ms.open_title_on_boot = false
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	_shared_ms = ms


func before_test() -> void:
	super.before_test()
	if _shared_ms != null and is_instance_valid(_shared_ms):
		if _shared_ms.turn != null:
			_shared_ms.turn.stop_observer()
		_shared_ms.cancel_map_click_target_mode(false)
		_shared_ms._close_god_drawer()
		if _shared_ms._win != null:
			_shared_ms._win.close_panel()
		if _shared_ms._menu != null and _shared_ms._menu.visible:
			_shared_ms._menu.close_menu()
		if _shared_ms._season_pause_banner != null and _shared_ms._season_pause_banner.has_method(&"hide_banner"):
			_shared_ms._season_pause_banner.call(&"hide_banner")
		_shared_ms.loc.set_locale("en")
		_shared_ms.size = Vector2(1280, 720)
		_shared_ms._map.size = Vector2(1280, 720)
		_shared_ms._refresh()


func after() -> void:
	if _shared_ms != null and is_instance_valid(_shared_ms):
		var sdir: String = _shared_ms._saves_dir()
		for slot_n in SaveStore.new(sdir).list_slots():
			if str(slot_n).begins_with("divine_checkpoint_"):
				_MapScreen.delete_save_slot(sdir, str(slot_n))
		if _shared_ms.turn != null:
			_shared_ms.turn.cancel_and_join()
		_shared_ms._reap_shutdown_jobs(true)
		if _shared_ms.get_parent() != null:
			_shared_ms.get_parent().remove_child(_shared_ms)
		_shared_ms.free()
		_shared_ms = null
	if _shared_session != null:
		_shared_session.shutdown()
		_shared_session = null
	super.after()


func _ensure_booted() -> Control:
	if _shared_ms != null and not _shared_ms._boot_completed:
		for _i in 4:
			await get_tree().process_frame
	return _shared_ms


func test_god_mode_drawer_zero_worlddb_and_zero_raw_unicode_chrome() -> void:
	var drawer_src: String = FileAccess.get_file_as_string("res://src/ui/windows/god_mode_drawer.gd")
	assert_false(drawer_src.contains("WorldDB"), "ADR-0006: god_mode_drawer.gd must have ZERO WorldDB references")

	var ms: Control = await _ensure_booted()
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Tab 6 rules_forge opens cleanly")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	for fk in [
		"rf_storyteller",
		"rf_create_cultivator",
		"rf_drop_relic",
		"rf_found_sect",
		"rf_bless_bloodline",
		"rf_shatter_sect",
	]:
		drawer._fold_states[fk] = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame

	for btn_n in drawer.find_children("*", "Button", true, false):
		var b: Button = btn_n as Button
		for g in _BANNED_UNICODE_CHROME:
			assert_false(b.text.contains(g), "R-2: Button '%s' text '%s' must not contain raw glyph '%s'" % [b.name, b.text, g])
	for fc_n in drawer.find_children("*", "FoldableContainer", true, false):
		var fc: FoldableContainer = fc_n as FoldableContainer
		for g in _BANNED_UNICODE_CHROME:
			assert_false(fc.title.contains(g), "R-2: Foldable '%s' title '%s' must not contain raw glyph '%s'" % [fc.name, fc.title, g])


func test_observer_mode_l10n_en_vi_symmetry_and_pseudo_resolution() -> void:
	var en_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/en/observer_mode.json"))
	var vi_raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/vi/observer_mode.json"))
	assert_true(en_raw is Dictionary and vi_raw is Dictionary, "EN and VI observer_mode.json parse cleanly")
	var en_recs: Dictionary = Dictionary((en_raw as Dictionary).get("records", {}))
	var vi_recs: Dictionary = Dictionary((vi_raw as Dictionary).get("records", {}))
	assert_eq(en_recs.size(), vi_recs.size(), "EN and VI observer_mode.json have identical record counts")

	var printf_re := RegEx.new()
	printf_re.compile("(?<!%)%(?:[+\\-0]?\\d*(?:\\.\\d+)?[sdifxXo])")
	var tok_re := RegEx.new()
	tok_re.compile("\\{([A-Za-z0-9_]+)\\}")

	for rk in en_recs.keys():
		assert_true(vi_recs.has(rk), "VI observer_mode.json has symmetric record '%s'" % str(rk))
		var en_d: Dictionary = en_recs[rk] as Dictionary
		var vi_d: Dictionary = vi_recs[rk] as Dictionary
		assert_eq(en_d.size(), vi_d.size(), "Record '%s' has identical field count in EN and VI" % str(rk))
		for fk in en_d.keys():
			assert_true(vi_d.has(fk), "Record '%s' has symmetric field '%s' in VI" % [str(rk), str(fk)])
			var ev: String = str(en_d[fk]).strip_edges()
			var vv: String = str(vi_d[fk]).strip_edges()
			assert_true(ev != "", "EN '%s.%s' is non-empty" % [str(rk), str(fk)])
			assert_true(vv != "", "VI '%s.%s' is non-empty" % [str(rk), str(fk)])
			assert_true(printf_re.search(ev) == null, "EN '%s.%s' has zero printf specifiers" % [str(rk), str(fk)])
			assert_true(printf_re.search(vv) == null, "VI '%s.%s' has zero printf specifiers" % [str(rk), str(fk)])
			var en_toks: Array[String] = []
			for m in tok_re.search_all(ev):
				var t: String = m.get_string(1)
				if not en_toks.has(t):
					en_toks.append(t)
			var vi_toks: Array[String] = []
			for m in tok_re.search_all(vv):
				var t: String = m.get_string(1)
				if not vi_toks.has(t):
					vi_toks.append(t)
			en_toks.sort()
			vi_toks.sort()
			assert_eq(en_toks, vi_toks, "Token parity holds for '%s.%s'" % [str(rk), str(fk)])

	var required_ids: Array[String] = [
		"god_tab_rules_forge",
		"preset_standard",
		"preset_peaceful_dao",
		"preset_turbulent_jianghu",
		"preset_cataclysmic_chaos",
		"dial_mortality_mult",
		"dial_breakthrough_mult",
		"dial_qi_mult",
		"dial_war_mult",
		"dial_arc_tempo_mult",
		"dial_crisis_freq_mult",
		"god_bypass_caps",
		"divine_set_storyteller_rules",
		"divine_create_cultivator",
		"divine_drop_relic_lure",
		"divine_found_sect",
		"divine_shatter_sect",
		"divine_bless_bloodline",
		"spark_coalition",
		"rise_of_new_dynasty",
		"shatter_the_hegemon",
		"relic_bloodbath",
		"age_of_cataclysm",
		"map_pick_province",
		"map_pick_tile_drop",
		"map_pick_sect",
	]
	for rid in required_ids:
		assert_true(en_recs.has(rid) and vi_recs.has(rid), "Required S3.2 L10n key '%s' exists in EN and VI" % rid)

	# Verify Loc resolves EN, VI, and en_PSEUDO (+40% wrapper) cleanly
	var ms: Control = await _ensure_booted()
	ms.loc.set_locale("en")
	var tab_en: String = ms.loc.resolve_data("observer_mode", "god_tab_rules_forge", "name")
	assert_eq(tab_en, "Rules & Forge", "EN Tab 6 name resolves cleanly")
	ms.loc.set_locale("vi")
	var tab_vi: String = ms.loc.resolve_data("observer_mode", "god_tab_rules_forge", "name")
	assert_eq(tab_vi, "Quy Tắc & Tạo Thế", "VI Tab 6 name resolves cleanly")
	ms.loc.set_locale(Loc.PSEUDO_LOCALE)
	var tab_pseudo: String = ms.loc.resolve_data("observer_mode", "god_tab_rules_forge", "name")
	assert_true(tab_pseudo.begins_with("««") and tab_pseudo.ends_with("»»"), "en_PSEUDO applies ««...»» expansion")
	ms.loc.set_locale("en")


func test_tab_6_rules_forge_presets_clamped_dials_and_apply_payload() -> void:
	var ms: Control = await _ensure_booted()
	assert_true(ms.open_god_drawer_tab("rules_forge"), "select_tab('rules_forge') opens Tab 6")
	await get_tree().process_frame
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	assert_eq(drawer._tab_buttons.size(), 6, "GodModeDrawer renders all 6 tabs")
	assert_eq(drawer.active_tab_index(), _GodModeDrawer.TAB_RULES_FORGE, "Active tab is TAB_RULES_FORGE (5)")
	assert_true(drawer.size.x <= _GodModeDrawer.DRAWER_WIDTH + 0.5, "Drawer stays within 340 px width")

	# Verify all 4 Storyteller preset chips exist and apply expected dial values
	for pid in ["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"]:
		var pbtn: Button = drawer.find_child("BtnPreset_" + pid, true, false) as Button
		assert_true(pbtn != null, "Preset chip BtnPreset_%s exists" % pid)
		pbtn.pressed.emit()
		await get_tree().process_frame
		var st: Dictionary = drawer.get_storyteller_rules_state()
		assert_eq(str(st.get("preset", "")), pid, "Preset '%s' selected" % pid)
	var cat_st: Dictionary = drawer.get_storyteller_rules_state()
	assert_true(absf(float(cat_st.get("mortality_mult", 0.0)) - 1.75) <= 0.01, "Cataclysmic Chaos sets mortality_mult=1.75")
	assert_true(absf(float(cat_st.get("arc_tempo_mult", 0.0)) - 2.2) <= 0.01, "Cataclysmic Chaos sets arc_tempo_mult=2.2")

	# Verify strict dial clamping ([0.5, 2.0] for 4 dials; [0.5, 2.5] for arc_tempo & crisis_freq)
	assert_true(absf(drawer.set_storyteller_dial_value("mortality_mult", 0.1) - 0.5) <= 0.001, "mortality_mult clamps low to 0.5")
	assert_true(absf(drawer.set_storyteller_dial_value("mortality_mult", 9.9) - 2.0) <= 0.001, "mortality_mult clamps high to 2.0")
	assert_true(absf(drawer.set_storyteller_dial_value("breakthrough_mult", 3.5) - 2.0) <= 0.001, "breakthrough_mult clamps high to 2.0")
	assert_true(absf(drawer.set_storyteller_dial_value("qi_mult", 0.0) - 0.5) <= 0.001, "qi_mult clamps low to 0.5")
	assert_true(absf(drawer.set_storyteller_dial_value("war_mult", 4.0) - 2.0) <= 0.001, "war_mult clamps high to 2.0")
	assert_true(absf(drawer.set_storyteller_dial_value("arc_tempo_mult", 5.0) - 2.5) <= 0.001, "arc_tempo_mult clamps high to 2.5")
	assert_true(absf(drawer.set_storyteller_dial_value("crisis_freq_mult", 0.2) - 0.5) <= 0.001, "crisis_freq_mult clamps low to 0.5")
	assert_eq(str(drawer.get_storyteller_rules_state().get("preset", "")), "custom", "Manual dial tuning switches preset to 'custom'")

	# Capture op_requested emission without mutating MapScreen job loop
	var captured: Array[Dictionary] = []
	var spy := func(op: String, params: Dictionary, is_cin: bool) -> void:
		captured.append({"op": op, "params": params.duplicate(true), "is_cinnabar": is_cin})
	drawer.op_requested.disconnect(ms._on_god_drawer_op_requested)
	drawer.op_requested.connect(spy)

	# Normal apply (bypass_caps == false) dispatches immediately
	drawer._rules_bypass_caps = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	var btn_apply: Button = drawer.find_child("BtnApplyRules", true, false) as Button
	assert_true(btn_apply != null, "BtnApplyRules exists")
	btn_apply.pressed.emit()
	assert_eq(captured.size(), 1, "Apply Rules emitted set_storyteller_rules immediately when bypass_caps=false")
	assert_eq(str(captured[0]["op"]), "set_storyteller_rules", "Op ID is set_storyteller_rules")
	assert_false(bool(captured[0]["is_cinnabar"]), "set_storyteller_rules is NOT cinnabar")
	var p0: Dictionary = captured[0]["params"] as Dictionary
	for req_k in ["preset", "mortality_mult", "breakthrough_mult", "qi_mult", "war_mult", "arc_tempo_mult", "crisis_freq_mult", "bypass_caps", "expected_state_revision"]:
		assert_true(p0.has(req_k), "set_storyteller_rules payload includes '%s'" % req_k)
	assert_eq(int(p0["expected_state_revision"]), _shared_session.get_state_revision(), "Payload carries current expected_state_revision")

	# With bypass_caps == true, Apply Rules arms Cancel-first inline confirm before dispatching
	captured.clear()
	drawer._rules_bypass_caps = true
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	var btn_apply2: Button = drawer.find_child("BtnApplyRules", true, false) as Button
	btn_apply2.pressed.emit()
	await get_tree().process_frame
	assert_eq(captured.size(), 0, "bypass_caps=true requires confirmation before emitting")
	var conf_commit: Button = drawer.find_child("BtnConfirmCommit", true, false) as Button
	assert_true(conf_commit != null, "Inline confirmation rendered for bypass_caps")
	conf_commit.pressed.emit()
	assert_eq(captured.size(), 1, "Confirming bypass_caps emits set_storyteller_rules")
	assert_true(bool((captured[0]["params"] as Dictionary).get("bypass_caps", false)), "Payload carries bypass_caps=true")

	drawer.op_requested.disconnect(spy)
	drawer.op_requested.connect(ms._on_god_drawer_op_requested)


func test_tab_6_forge_forms_payloads_and_shatter_sect_cinnabar_guard() -> void:
	var ms: Control = await _ensure_booted()
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Tab 6 opens")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	for fk in [
		"rf_storyteller",
		"rf_create_cultivator",
		"rf_drop_relic",
		"rf_found_sect",
		"rf_bless_bloodline",
		"rf_shatter_sect",
	]:
		drawer._fold_states[fk] = false
	drawer._forge_cult_name = "Lâm Thanh"
	drawer._forge_sect_name = "Thiên Kiếm Tông"
	drawer._rebuild_active_tab()
	await get_tree().process_frame

	# R-3: ZERO cinnabar buttons visible before arming Shatter Sect
	assert_eq(_find_cinnabar_buttons(drawer).size(), 0, "R-3: zero cinnabar CTAs visible before arming irreversible shatter_sect")

	var captured: Array[Dictionary] = []
	var spy := func(op: String, params: Dictionary, is_cin: bool) -> void:
		captured.append({"op": op, "params": params.duplicate(true), "is_cinnabar": is_cin})
	drawer.op_requested.disconnect(ms._on_god_drawer_op_requested)
	drawer.op_requested.connect(spy)

	# 1. Create Cultivator
	var btn_cult: Button = drawer.find_child("BtnForgeCultivator", true, false) as Button
	assert_true(btn_cult != null and not btn_cult.disabled, "BtnForgeCultivator ready")
	btn_cult.pressed.emit()
	assert_eq(str(captured.back()["op"]), "create_cultivator", "create_cultivator op emitted")
	var cp: Dictionary = captured.back()["params"] as Dictionary
	for k in ["name", "realm_index", "element", "sect_id", "place_id", "purse_lt", "traits", "expected_state_revision"]:
		assert_true(cp.has(k), "create_cultivator payload has '%s'" % k)
	assert_eq(str(cp["name"]), "Lâm Thanh", "create_cultivator carries entered name")

	# 2. Drop Relic Lure
	var btn_rel: Button = drawer.find_child("BtnDropRelicLure", true, false) as Button
	assert_true(btn_rel != null and not btn_rel.disabled, "BtnDropRelicLure ready")
	btn_rel.pressed.emit()
	assert_eq(str(captured.back()["op"]), "drop_relic_lure", "drop_relic_lure op emitted")
	var rp: Dictionary = captured.back()["params"] as Dictionary
	for k in ["place_id", "tier", "element", "expected_state_revision"]:
		assert_true(rp.has(k), "drop_relic_lure payload has '%s'" % k)

	# 3. Found Sect
	var btn_fs: Button = drawer.find_child("BtnFoundSect", true, false) as Button
	assert_true(btn_fs != null and not btn_fs.disabled, "BtnFoundSect ready")
	btn_fs.pressed.emit()
	assert_eq(str(captured.back()["op"]), "found_sect", "found_sect op emitted")
	var fp: Dictionary = captured.back()["params"] as Dictionary
	for k in ["name", "place_id", "founder_id", "alignment", "treasury_lt", "expected_state_revision"]:
		assert_true(fp.has(k), "found_sect payload has '%s'" % k)
	assert_eq(str(fp["name"]), "Thiên Kiếm Tông", "found_sect carries entered sect name")
	assert_eq(str(fp["alignment"]), "chinh", "P1-5: found_sect emits canonical alignment 'chinh'")

	# 4. Bless Bloodline
	var btn_bl: Button = drawer.find_child("BtnBlessBloodline", true, false) as Button
	assert_true(btn_bl != null and not btn_bl.disabled, "BtnBlessBloodline ready")
	btn_bl.pressed.emit()
	assert_eq(str(captured.back()["op"]), "bless_bloodline", "bless_bloodline op emitted")
	var bp: Dictionary = captured.back()["params"] as Dictionary
	for k in ["lineage_id", "person_id", "expected_state_revision"]:
		assert_true(bp.has(k), "bless_bloodline payload has '%s'" % k)

	# 5. Shatter Sect: arm -> verify <= 1 cinnabar button -> cancel -> arm -> confirm (is_cinnabar == true)
	var pre_count: int = captured.size()
	var btn_arm: Button = drawer.find_child("BtnArmShatterSect", true, false) as Button
	assert_true(btn_arm != null and not btn_arm.disabled, "BtnArmShatterSect ready")
	btn_arm.pressed.emit()
	await get_tree().process_frame
	assert_eq(captured.size(), pre_count, "Arming shatter_sect does not immediately emit op")
	var cin_btns: Array[Button] = _find_cinnabar_buttons(drawer)
	assert_eq(cin_btns.size(), 1, "R-3: exactly 1 cinnabar #84191B CTA visible when shatter_sect confirm is armed")

	var btn_cancel: Button = drawer.find_child("BtnConfirmCancel", true, false) as Button
	assert_true(btn_cancel != null, "Cancel-first confirm button rendered")
	btn_cancel.pressed.emit()
	await get_tree().process_frame
	assert_eq(captured.size(), pre_count, "Cancel aborts shatter_sect with zero emission")
	assert_eq(_find_cinnabar_buttons(drawer).size(), 0, "Cinnabar button cleared after Cancel")

	var btn_arm2: Button = drawer.find_child("BtnArmShatterSect", true, false) as Button
	btn_arm2.pressed.emit()
	await get_tree().process_frame
	var btn_commit: Button = drawer.find_child("BtnConfirmCommit", true, false) as Button
	assert_true(btn_commit != null, "Cinnabar commit button rendered")
	btn_commit.pressed.emit()
	assert_eq(captured.size(), pre_count + 1, "Confirming shatter_sect emits op")
	assert_eq(str(captured.back()["op"]), "shatter_sect", "Op ID is shatter_sect")
	assert_true(bool(captured.back()["is_cinnabar"]), "shatter_sect emitted with is_cinnabar=true")
	var sp: Dictionary = captured.back()["params"] as Dictionary
	for k in ["sect_id", "conqueror_sect_id", "expected_state_revision"]:
		assert_true(sp.has(k), "shatter_sect payload has '%s'" % k)

	drawer.op_requested.disconnect(spy)
	drawer.op_requested.connect(ms._on_god_drawer_op_requested)


func test_story_seeds_renders_all_10_seeds_localized_en_and_vi() -> void:
	var ms: Control = await _ensure_booted()
	assert_true(ms.open_god_drawer_tab("weave"), "Weave tab opens")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	drawer._fold_states["weave_seeds"] = false

	var expected_seeds: Array[String] = [
		"anoint_underdog",
		"spark_great_war",
		"awaken_rival_prodigies",
		"ancient_relic_awakening",
		"heavenly_tribulation_storm",
		"spark_coalition",
		"rise_of_new_dynasty",
		"shatter_the_hegemon",
		"relic_bloodbath",
		"age_of_cataclysm",
	]
	assert_eq(drawer._catalog_story_seeds.size(), 10, "All 10 Story Seeds loaded into drawer catalog")

	for loc_code in ["en", "vi"]:
		ms.loc.set_locale(loc_code)
		drawer._rebuild_active_tab()
		await get_tree().process_frame
		for sid in expected_seeds:
			var card: Control = drawer.find_child("Seed_" + sid, true, false) as Control
			assert_true(card != null, "Story Seed card 'Seed_%s' rendered in locale '%s'" % [sid, loc_code])
			var btn: Button = drawer.find_child("BtnSeed_" + sid, true, false) as Button
			assert_true(btn != null, "Story Seed button 'BtnSeed_%s' rendered in locale '%s'" % [sid, loc_code])
			var lbls: Array[Node] = card.find_children("*", "Label", true, false)
			assert_true(lbls.size() >= 2, "Story Seed '%s' renders localized title + description in '%s'" % [sid, loc_code])
			var title_txt: String = (lbls[0] as Label).text.strip_edges()
			assert_true(title_txt != "" and not title_txt.contains("ui.god."), "Story Seed '%s' title localized in '%s': %s" % [sid, loc_code, title_txt])
	ms.loc.set_locale("en")


func test_map_click_cursor_mode_z1a_pill_esc_cancel_target_selection_and_revision_guard() -> void:
	var ms: Control = await _ensure_booted()
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Tab 6 opens")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	for fk in ["rf_create_cultivator", "rf_drop_relic", "rf_found_sect", "rf_shatter_sect"]:
		drawer._fold_states[fk] = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame

	# 1. Trigger province pick mode via Tab 6 button -> Z1a 36 px banner appears with 0 overlap at 720p & 1080p
	var btn_pick_prov: Button = drawer.find_child("BtnPickMapForgeCultPlace", true, false) as Button
	assert_true(btn_pick_prov != null, "BtnPickMapForgeCultPlace exists")
	btn_pick_prov.pressed.emit()
	await get_tree().process_frame
	assert_true(ms.is_map_click_target_mode_active(), "Map-click cursor mode activated for province")
	var banner: Control = ms.get_map_click_target_banner()
	assert_true(banner != null and banner.is_visible_in_tree(), "Z1a MapClickTargetBanner visible")
	for res_sz in [Vector2(1280, 720), Vector2(1920, 1080)]:
		ms.size = res_sz
		ms._map.size = res_sz
		ms._layout_observer_hud()
		await get_tree().process_frame
		var br: Rect2 = banner.get_global_rect()
		assert_true(absf(br.size.y - 36.0) <= 2.0, "Z1a pill height is ~36 px at %s (got %.1f)" % [str(res_sz), br.size.y])
		var dr: Rect2 = drawer.get_global_rect()
		assert_false(br.intersects(dr, false), "Z1a pill does not overlap GodModeDrawer at %s" % str(res_sz))
		if ms._z1 != null and ms._z1.visible:
			assert_false(br.intersects(ms._z1.get_global_rect(), false), "Z1a pill does not overlap Z1 at %s" % str(res_sz))
		assert_true(dr.position.x - 16.0 >= 300.0, ">= 300 px unobstructed map corridor at %s" % str(res_sz))

	# 2. Pure Esc ladder priority + live Esc cancels cursor mode without closing GodModeDrawer
	assert_eq(
		_MapScreen.pick_observer_escape_action({"map_click_target_active": true, "drawer_open": true}),
		"cancel_map_pick",
		"Rung-1 Esc selects cancel_map_pick ahead of close_drawer"
	)
	ms._unhandled_key_input(_key_ev(KEY_ESCAPE))
	await get_tree().process_frame
	assert_false(ms.is_map_click_target_mode_active(), "Esc cancelled map-click cursor mode")
	assert_false(banner.is_visible_in_tree(), "Esc dismissed Z1a MapClickTargetBanner")
	assert_true(drawer.is_visible_in_tree(), "Esc did NOT close GodModeDrawer")

	# 3. Pick valid targets for province, tile_drop, and sect -> verify target resolution & revision guard
	var places: Array = GameQuery.known_places(_shared_session)
	assert_true(places.size() >= 2, "At least 2 known places exist")
	var p0: Dictionary = places[0] as Dictionary
	var p1: Dictionary = places[1] as Dictionary
	var p0_id: String = str(p0.get("id", ""))
	var p1_id: String = str(p1.get("id", ""))

	# Find a sect-controlled place via GameQuery.map_lens_data("sect_realms")
	var sect_place_id: String = ""
	var expected_sect_id: String = ""
	var s_lens: Dictionary = GameQuery.map_lens_data(_shared_session, "sect_realms")
	var sl_places: Variant = s_lens.get("places", null)
	if sl_places is Dictionary:
		for raw_plk in (sl_places as Dictionary).keys():
			var pe: Variant = (sl_places as Dictionary)[raw_plk]
			if pe is Dictionary and str((pe as Dictionary).get("ref_id", "")) != "":
				sect_place_id = str(raw_plk)
				expected_sect_id = str((pe as Dictionary).get("ref_id", ""))
				break

	# 3a. Province pick for Create Cultivator
	var rev_at_pick: int = _shared_session.get_state_revision()
	btn_pick_prov = drawer.find_child("BtnPickMapForgeCultPlace", true, false) as Button
	btn_pick_prov.pressed.emit()
	await get_tree().process_frame
	ms._on_place_clicked(p0_id)
	await get_tree().process_frame
	assert_false(ms.is_map_click_target_mode_active(), "Province map click exits cursor mode")
	assert_false(banner.is_visible_in_tree(), "Banner dismissed after province map click")
	var picked_prov: Dictionary = drawer.get_picked_map_target("cult_place")
	assert_eq(str(picked_prov.get("id", "")), p0_id, "Create Cultivator received clicked province ID")
	assert_eq(int(picked_prov.get("expected_state_revision", -1)), rev_at_pick, "Captured revision matches pick-time revision")

	# 3b. Tile-drop pick for Drop Relic Lure + verify stale revision is preserved if world mutates after pick
	var btn_pick_tile: Button = drawer.find_child("BtnPickMapForgeRelicTile", true, false) as Button
	assert_true(btn_pick_tile != null, "BtnPickMapForgeRelicTile exists")
	btn_pick_tile.pressed.emit()
	await get_tree().process_frame
	assert_true(ms.is_map_click_target_mode_active(), "tile_drop cursor mode active")
	ms._on_place_clicked(p1_id)
	await get_tree().process_frame
	assert_false(ms.is_map_click_target_mode_active(), "tile_drop click exits cursor mode")
	assert_eq(str(drawer.get_picked_map_target("tile_drop").get("id", "")), p1_id, "Drop Relic Lure received clicked site ID")

	# Advance world state to bump state_revision AFTER pick; emitted payload must keep captured stale revision!
	_shared_session.observer_step("1x", {}, {})
	var rev_after_step: int = _shared_session.get_state_revision()
	assert_true(rev_after_step > rev_at_pick, "World step bumped state_revision (%d -> %d)" % [rev_at_pick, rev_after_step])

	var captured: Array[Dictionary] = []
	var spy := func(op: String, params: Dictionary, is_cin: bool) -> void:
		captured.append({"op": op, "params": params.duplicate(true), "is_cinnabar": is_cin})
	drawer.op_requested.disconnect(ms._on_god_drawer_op_requested)
	drawer.op_requested.connect(spy)
	var btn_drop: Button = drawer.find_child("BtnDropRelicLure", true, false) as Button
	btn_drop.pressed.emit()
	assert_eq(captured.size(), 1, "BtnDropRelicLure emitted op")
	assert_eq(
		int((captured[0]["params"] as Dictionary).get("expected_state_revision", -1)),
		rev_at_pick,
		"Map-picked op preserves pick-time expected_state_revision (%d) even after world mutated to %d" % [rev_at_pick, rev_after_step]
	)
	drawer.op_requested.disconnect(spy)
	drawer.op_requested.connect(ms._on_god_drawer_op_requested)

	# 3c. Sect pick for Shatter Sect
	if sect_place_id != "" and expected_sect_id != "":
		var btn_pick_sect: Button = drawer.find_child("BtnPickMapForgeShatterSect", true, false) as Button
		assert_true(btn_pick_sect != null, "BtnPickMapForgeShatterSect exists")
		btn_pick_sect.pressed.emit()
		await get_tree().process_frame
		assert_true(ms.is_map_click_target_mode_active(), "sect cursor mode active")
		ms._on_place_clicked(sect_place_id)
		await get_tree().process_frame
		assert_false(ms.is_map_click_target_mode_active(), "sect click exits cursor mode")
		assert_eq(str(drawer.get_picked_map_target("sect").get("id", "")), expected_sect_id, "Shatter Sect resolved owning sect ID from clicked province")


func _wait_map_jobs_idle(ms: Control, max_ms: int = 20000) -> bool:
	var deadline: int = Time.get_ticks_msec() + max_ms
	var frames: int = 0
	while Time.get_ticks_msec() < deadline or frames < 10:
		await get_tree().process_frame
		frames += 1
		if not ms._is_any_job_busy() and not ms._pending_checkpoint_followup.is_valid():
			return true
		if frames >= 3:
			OS.delay_msec(5)
	return false


func test_p1_2_all_10_story_seeds_end_to_end_forward_reverse_and_occupied_refusal() -> void:
	var all_seeds: Array[String] = [
		"anoint_underdog",
		"spark_great_war",
		"awaken_rival_prodigies",
		"ancient_relic_awakening",
		"heavenly_tribulation_storm",
		"spark_coalition",
		"rise_of_new_dynasty",
		"shatter_the_hegemon",
		"relic_bloodbath",
		"age_of_cataclysm",
	]
	var rev_seeds: Array[String] = all_seeds.duplicate()
	rev_seeds.reverse()

	var orders: Array = [
		{"tag": "catalog_order", "seed_v": 4101, "list": all_seeds},
		{"tag": "reverse_order", "seed_v": 4102, "list": rev_seeds},
	]
	var gd: GameData = _make_gd()
	for ord_v in orders:
		var ord: Dictionary = ord_v as Dictionary
		var tag: String = str(ord["tag"])
		var s := GameSession.new(gd, null, TestFixtures.tree())
		s.ratings_background = false
		var seed_v: int = int(ord["seed_v"])
		var nr: Dictionary = s.new_game_with_world(
			seed_v, {"start_mode": "observer"}, TestFixtures.cached_small_world(seed_v, false), "observer"
		)
		assert_true(bool(nr.get("ok", false)), "%s: session booted" % tag)
		assert_true(bool(s.enable_sandbox_mode().get("ok", false)), "%s: sandbox enabled" % tag)

		var ms: Control = _MapScreen.new()
		ms._args = PackedStringArray(["--ratings-off", "--windowed-run"])
		ms.gd = gd
		ms.session = s
		ms.open_title_on_boot = false
		ms.size = Vector2(1280, 720)
		add_child(ms)
		ms._map.size = Vector2(1280, 720)
		for _f in 4:
			await get_tree().process_frame

		assert_true(ms.open_god_drawer_tab("weave"), "%s: weave tab opened" % tag)
		var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
		drawer._fold_states["weave_seeds"] = false
		drawer.refresh_from_session(s)
		await get_tree().process_frame

		# P1-8: Check Spark Coalition & Rise of New Dynasty preview copy before firing!
		var sc_card: Control = drawer.find_child("Seed_spark_coalition", true, false) as Control
		assert_true(sc_card != null, "%s: Seed_spark_coalition card exists" % tag)
		var sc_pv: Dictionary = s.story_seed_preview("spark_coalition")
		var sc_bind: Dictionary = sc_pv.get("bindings", {}) as Dictionary
		var heg_dto: Dictionary = GameQuery.sect(s, str(sc_bind.get("$hegemon_sect", "")), 0)
		var coal_a_dto: Dictionary = GameQuery.sect(s, str(sc_bind.get("$coalition_sect_a", "")), 0)
		var heg_name: String = str(Dictionary(heg_dto.get("sect", {})).get("name", ""))
		var coal_a_name: String = str(Dictionary(coal_a_dto.get("sect", {})).get("name", ""))
		assert_true(heg_name != "" and coal_a_name != "", "%s: resolved non-empty hegemon & coalition rival names" % tag)
		var sc_txt_all: String = ""
		for nd in sc_card.find_children("*", "Label", true, false):
			sc_txt_all += " " + (nd as Label).text
		assert_true(
			sc_txt_all.find(coal_a_name) >= 0 and sc_txt_all.find(heg_name) > sc_txt_all.find(coal_a_name),
			"P1-8 (%s): Spark Coalition preview names coalition rival '%s' rallying against hegemon '%s' (got: %s)" % [tag, coal_a_name, heg_name, sc_txt_all]
		)

		var rd_card: Control = drawer.find_child("Seed_rise_of_new_dynasty", true, false) as Control
		assert_true(rd_card != null, "%s: Seed_rise_of_new_dynasty card exists" % tag)
		var rd_pv: Dictionary = s.story_seed_preview("rise_of_new_dynasty")
		var rd_bind: Dictionary = rd_pv.get("bindings", {}) as Dictionary
		var primary_npc_name: String = str(GameQuery.person(s, str(rd_bind.get("$primary_npc", ""))).get("name", ""))
		var rd_txt_all: String = ""
		for nd2 in rd_card.find_children("*", "Label", true, false):
			rd_txt_all += " " + (nd2 as Label).text
		assert_false(
			primary_npc_name != "" and rd_txt_all.contains(primary_npc_name),
			"P1-8 (%s): Rise of New Dynasty must NOT name unrelated primary_npc '%s' as founder (got: %s)" % [tag, primary_npc_name, rd_txt_all]
		)

		# Execute all 10 seeds through GodModeDrawer -> MapScreen -> GameSession.run_story_seed()!
		for sid_seed in ord["list"] as Array:
			drawer.refresh_from_session(s)
			await get_tree().process_frame
			var sbtn: Button = drawer.find_child("BtnSeed_" + str(sid_seed), true, false) as Button
			assert_true(sbtn != null and not sbtn.disabled, "%s: BtnSeed_%s ready and enabled" % [tag, str(sid_seed)])
			sbtn.pressed.emit()
			await get_tree().process_frame
			var conf: Node = drawer.find_child("InlineConfirm_story_seed_" + str(sid_seed), true, false)
			assert_true(conf != null, "%s: inline confirm armed for '%s'" % [tag, str(sid_seed)])
			(conf.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
			assert_true(await _wait_map_jobs_idle(ms), "%s: seed '%s' finished cleanly" % [tag, str(sid_seed)])
			assert_false(
				drawer._reply_is_error,
				"%s: seed '%s' succeeded with zero error reply (reply='%s')" % [tag, str(sid_seed), drawer._reply_lbl.text]
			)

		# Occupied-place refusal with ZERO partial mint!
		var occupied_hq: String = ""
		for raw_sec in s.db.table_view("sects").values():
			if raw_sec is Dictionary and str((raw_sec as Dictionary).get("status", "active")) != "fallen":
				var hq_c: String = str((raw_sec as Dictionary).get("hq_place_id", "")).strip_edges()
				if hq_c != "":
					occupied_hq = hq_c
					break
		assert_true(occupied_hq != "", "%s: found occupied sect HQ" % tag)
		var ml := MoneyLedger.new(s.db, s.player)
		var m_before_refuse: float = ml.money_in_world()
		var god_cnt_before: int = int(s.observer_state().get("god_created_count", 0))
		drawer.set_story_seed_overrides("rise_of_new_dynasty", {"frontier_place": occupied_hq})
		await get_tree().process_frame
		var btn_occ: Button = drawer.find_child("BtnSeed_rise_of_new_dynasty", true, false) as Button
		assert_true(btn_occ != null and btn_occ.disabled, "P1-2 (%s): occupied frontier_place disables Rise of New Dynasty card" % tag)
		var lbl_occ: Label = drawer.find_child("LblSeedDisabled_rise_of_new_dynasty", true, false) as Label
		assert_true(lbl_occ != null and lbl_occ.text.strip_edges() != "", "P1-2 (%s): disabled card displays localized reason" % tag)
		assert_false(lbl_occ.text.contains(occupied_hq), "P1-10 (%s): disabled reason must not leak raw place ID '%s' (got '%s')" % [tag, occupied_hq, lbl_occ.text])
		var run_refuse: Dictionary = s.run_story_seed("rise_of_new_dynasty", {"frontier_place": occupied_hq})
		assert_false(bool(run_refuse.get("ok", true)), "P1-2 (%s): run_story_seed refuses occupied place" % tag)
		assert_eq(str(run_refuse.get("reason", "")), "place_occupied_by_sect")
		assert_eq(int(run_refuse.get("completed", -1)), 0, "P1-2 (%s): ZERO steps executed on refusal" % tag)
		assert_near(ml.money_in_world(), m_before_refuse, 1e-6, "P1-2 (%s): ZERO partial Spirit Stones minted on refusal" % tag)
		assert_eq(int(s.observer_state().get("god_created_count", -1)), god_cnt_before, "P1-2 (%s): ZERO cultivator forged on refusal" % tag)

		if ms.turn != null:
			ms.turn.stop_observer()
			ms.turn.cancel_and_join()
		ms._reap_shutdown_jobs(true)
		if ms.get_parent() != null:
			ms.get_parent().remove_child(ms)
		ms.free()
		s.shutdown()


func test_p1_4_p1_7_p1_10_p2_live_rules_sync_live_caps_localized_errors_and_revision_resets() -> void:
	var ms: Control = await _ensure_booted()
	var s: GameSession = _shared_session
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer

	# P1-4: Activate cataclysmic_chaos + bypass_caps=true in session BEFORE opening Tab 6 -> drawer loads live rules!
	assert_true(
		bool(s.god_mode_op("set_storyteller_rules", {"preset": "cataclysmic_chaos", "bypass_caps": true}).get("ok", false)),
		"session set cataclysmic_chaos + bypass_caps=true"
	)
	drawer.reset_session()
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Tab 6 opens")
	await get_tree().process_frame
	var st_live: Dictionary = drawer.get_storyteller_rules_state()
	assert_eq(str(st_live.get("preset", "")), "cataclysmic_chaos", "P1-4: Tab 6 loads live 'cataclysmic_chaos' preset from session")
	assert_true(bool(st_live.get("bypass_caps", false)), "P1-4: Tab 6 loads live bypass_caps=true from session")
	assert_near(float(st_live.get("mortality_mult", 0.0)), 1.75, 0.01, "P1-4: Tab 6 loads live mortality_mult=1.75")
	var chk_bp: CheckBox = drawer.find_child("ChkBypassCaps", true, false) as CheckBox
	assert_true(chk_bp != null and chk_bp.button_pressed, "P1-4: ChkBypassCaps checkbox reflects live bypass_caps=true")

	# Re-sync when state_revision changes externally while _rules_dirty == false!
	assert_true(
		bool(s.god_mode_op("set_storyteller_rules", {"preset": "peaceful_dao", "bypass_caps": false}).get("ok", false)),
		"session updated to peaceful_dao"
	)
	drawer.refresh_from_session(s)
	await get_tree().process_frame
	assert_eq(str(drawer.get_storyteller_rules_state().get("preset", "")), "peaceful_dao", "P1-4: Tab 6 re-syncs on state_revision change while clean")
	assert_false(bool(drawer.get_storyteller_rules_state().get("bypass_caps", true)), "P1-4: bypass_caps re-synced to false")

	# P1-7: Live cap counters show exact live forged cultivator & unowned map relic counts!
	var pl_id: String = str((GameQuery.known_places(s)[0] as Dictionary).get("id", ""))
	var pre_cults: int = int(s.observer_state().get("god_created_count", 0))
	var pre_relics: int = int(GameQuery.god_mode_preview(s, "drop_relic_lure", {"place_id": pl_id}).get("before", 0))
	for _ci in 3:
		assert_true(bool(s.god_mode_op("create_cultivator", {"place_id": pl_id}).get("ok", false)), "forge cultivator for P1-7")
	for _ri in 2:
		assert_true(bool(s.god_mode_op("drop_relic_lure", {"place_id": pl_id}).get("ok", false)), "drop relic for P1-7")
	drawer._fold_states["rf_create_cultivator"] = false
	drawer._fold_states["rf_drop_relic"] = false
	drawer.refresh_from_session(s)
	await get_tree().process_frame
	var lbl_cc: Label = drawer.find_child("LblForgeCultCap", true, false) as Label
	var lbl_rc: Label = drawer.find_child("LblForgeRelicCap", true, false) as Label
	assert_true(lbl_cc != null and lbl_cc.text.contains("%d / 32" % (pre_cults + 3)), "P1-7: LblForgeCultCap displays live '%d / 32' (got '%s')" % [pre_cults + 3, lbl_cc.text if lbl_cc != null else ""])
	assert_true(lbl_rc != null and lbl_rc.text.contains("%d / 64" % (pre_relics + 2)), "P1-7: LblForgeRelicCap displays live '%d / 64' (got '%s')" % [pre_relics + 2, lbl_rc.text if lbl_rc != null else ""])

	# P1-10: EVERY new error code resolves to a non-empty localized string in BOTH EN and VI with ZERO raw IDs!
	var sample_place_id: String = pl_id
	var sample_sect_id: String = str((Array(GameQuery.sect_hegemony_rankings(s).get("rows", []))[0] as Dictionary).get("id", ""))
	var sample_npc_id: String = str((GameQuery.god_mode_picker_candidates(s, "npc", "", 1)[0] as Dictionary).get("id", ""))
	var err_cases: Array[Dictionary] = [
		{"reason": "god_created_cap_exceeded", "max_god_created_cultivators": 32},
		{"reason": "relic_lure_cap_exceeded", "max_unowned_map_relics": 64},
		{"reason": "place_occupied_by_sect", "place_id": sample_place_id, "existing_sect_id": sample_sect_id},
		{"reason": "founder_already_sect_leader", "founder_id": sample_npc_id, "sect_id": sample_sect_id},
		{"reason": "player_cannot_found_sect"},
		{"reason": "place_ruined", "place_id": sample_place_id},
		{"reason": "dao_lineage_cap_exceeded", "max_lineages": 128},
		{"reason": "last_active_market", "sect_id": sample_sect_id},
		{"reason": "invalid_alignment", "alignment": "bogus"},
		{"reason": "no_matching_relic_element", "element": "bogus"},
		{"reason": "stale_target"},
		{"reason": "invalid_preset"},
		{"reason": "invalid_dial_value"},
		{"reason": "great_sect_cap_exceeded"},
	]
	for loc_code in ["en", "vi"]:
		ms.loc.set_locale(loc_code)
		for ec in err_cases:
			var rcode: String = str(ec["reason"])
			var d_txt: String = drawer._format_preview_error(ec)
			var m_txt: String = ms._localize_god_error(ec, "")
			for pair_lbl in [["drawer", d_txt], ["map_screen", m_txt]]:
				var src_n: String = str(pair_lbl[0])
				var txt: String = str(pair_lbl[1]).strip_edges()
				assert_true(txt != "", "P1-10 (%s/%s): '%s' resolves non-empty" % [loc_code, src_n, rcode])
				assert_false(txt.contains("{"), "P1-10 (%s/%s): '%s' has zero unexpanded placeholders: %s" % [loc_code, src_n, rcode, txt])
				assert_true(txt != rcode.replace("_", " ").capitalize(), "P1-10 (%s/%s): '%s' must not fall back to raw capitalized slug" % [loc_code, src_n, rcode])
				if ec.has("place_id"):
					assert_false(txt.contains(sample_place_id), "P1-10 (%s/%s): '%s' must not leak raw place ID '%s': %s" % [loc_code, src_n, rcode, sample_place_id, txt])
				if ec.has("existing_sect_id") or ec.has("sect_id"):
					assert_false(txt.contains(sample_sect_id), "P1-10 (%s/%s): '%s' must not leak raw sect ID '%s': %s" % [loc_code, src_n, rcode, sample_sect_id, txt])
				if ec.has("founder_id"):
					assert_false(txt.contains(sample_npc_id), "P1-10 (%s/%s): '%s' must not leak raw person ID '%s': %s" % [loc_code, src_n, rcode, sample_npc_id, txt])
	ms.loc.set_locale("en")

	# P2: Second forge at the same map-picked place succeeds cleanly after first forge clears _map_pick_rev_by_slot!
	drawer.set_picked_map_target("province", pl_id, "", s.get_state_revision())
	await get_tree().process_frame
	(drawer.find_child("BtnForgeCultivator", true, false) as Button).pressed.emit()
	assert_true(await _wait_map_jobs_idle(ms), "P2: first forge at picked place completed")
	assert_false(drawer._reply_is_error, "P2: first forge succeeded (reply='%s')" % drawer._reply_lbl.text)
	(drawer.find_child("BtnForgeCultivator", true, false) as Button).pressed.emit()
	assert_true(await _wait_map_jobs_idle(ms), "P2: second forge at same picked place completed")
	assert_false(drawer._reply_is_error, "P2: second forge at same picked place succeeded without stale_target (reply='%s')" % drawer._reply_lbl.text)

	# P2: shatter_sect captures revision when armed (mutating world before final commit yields stale_target revision)!
	drawer._fold_states["rf_shatter_sect"] = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	var rev_at_arm: int = s.get_state_revision()
	(drawer.find_child("BtnArmShatterSect", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	s.observer_step("1x", {}, {})
	assert_true(s.get_state_revision() > rev_at_arm, "P2: world step bumped revision after arming shatter_sect")
	var sh_cap: Array[Dictionary] = []
	var sh_spy := func(op: String, params: Dictionary, is_cin: bool) -> void:
		sh_cap.append({"op": op, "params": params.duplicate(true), "is_cinnabar": is_cin})
	drawer.op_requested.disconnect(ms._on_god_drawer_op_requested)
	drawer.op_requested.connect(sh_spy)
	(drawer.find_child("BtnConfirmCommit", true, false) as Button).pressed.emit()
	assert_eq(sh_cap.size(), 1, "P2: shatter confirm emitted")
	assert_eq(int((sh_cap[0]["params"] as Dictionary).get("expected_state_revision", -1)), rev_at_arm, "P2: shatter_sect preserved arm-time expected_state_revision")
	drawer.op_requested.disconnect(sh_spy)
	drawer.op_requested.connect(ms._on_god_drawer_op_requested)


func test_rollback_button_requires_armed_confirmation_with_years_lost_and_uses_real_icon() -> void:
	var ms: Control = await _ensure_booted()
	var s: GameSession = _shared_session
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Rules & Forge opens cleanly")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	var rb_btn: Button = drawer.get_rollback_button()
	var br_btn: Button = drawer.find_child("BtnBranchSave", true, false) as Button
	assert_true(rb_btn != null and br_btn != null, "rollback and branch-save buttons exist")

	# 1. ZERO magenta placeholder icon on BtnRollbackDecree or BtnBranchSave!
	assert_true(rb_btn.icon != null and rb_btn.icon != PlaceholderArt.texture(), "BtnRollbackDecree uses a real verified icon (never PlaceholderArt)")
	assert_true(br_btn.icon != null and br_btn.icon != PlaceholderArt.texture(), "BtnBranchSave uses a real verified icon (never PlaceholderArt)")
	var drawer_src: String = FileAccess.get_file_as_string("res://src/ui/windows/god_mode_drawer.gd")
	assert_false(drawer_src.contains("badge_branch_save"), "god_mode_drawer.gd contains zero references to missing badge_branch_save")

	# 2. Wire a checkpoint 14 years earlier than current session year
	var cp_yr: int = s.year - 14
	var cp_meta := {
		"slot": "divine_checkpoint_23_a1b2c3d4_1",
		"path": "user://saves/divine_checkpoint_23_a1b2c3d4_1.json",
		"year": cp_yr,
		"season": s.season,
		"decree_label": "Drop Relic Lure",
		"reason": "drop_relic_lure",
		"state_hash": s.compute_state_hash(),
	}
	drawer.set_latest_checkpoint(cp_meta)
	await get_tree().process_frame
	assert_false(rb_btn.disabled, "rollback button enabled with active checkpoint")

	# 3. Spy on rollback_checkpoint_requested (disconnect real MapScreen handler temporarily)
	var emitted := [0]
	var rb_spy := func() -> void: emitted[0] += 1
	drawer.rollback_checkpoint_requested.disconnect(ms._on_god_drawer_rollback_checkpoint_requested)
	drawer.rollback_checkpoint_requested.connect(rb_spy)

	# First click arms Cancel-first confirmation showing years lost — MUST NOT emit yet!
	rb_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(emitted[0], 0, "first click on BtnRollbackDecree MUST NOT emit rollback_checkpoint_requested immediately")
	assert_true(drawer.is_rollback_confirm_armed(), "rollback confirmation is armed after first click")

	var confirm_box: Control = drawer.find_child("InlineConfirm_rollback_checkpoint", true, false) as Control
	assert_true(confirm_box != null and confirm_box.visible, "Cancel-first InlineConfirm_rollback_checkpoint is visible")
	var all_lbl_texts: Array[String] = []
	for lbl_nd in confirm_box.find_children("*", "Label", true, false):
		all_lbl_texts.append((lbl_nd as Label).text)
	var joined_txt: String = " | ".join(all_lbl_texts)
	assert_true(
		joined_txt.contains("14 yr") and joined_txt.contains("Y%d" % cp_yr) and joined_txt.contains("Drop Relic Lure"),
		"armed confirmation explicitly states years lost, checkpoint year, and decree: %s" % joined_txt
	)

	# Verify Cancel-first button ordering
	var cancel_btn: Button = confirm_box.find_child("BtnConfirmCancel", true, false) as Button
	var commit_btn: Button = confirm_box.find_child("BtnConfirmCommit", true, false) as Button
	assert_true(cancel_btn != null and commit_btn != null, "Cancel and Confirm buttons exist")
	assert_true(cancel_btn.get_index() < commit_btn.get_index(), "Cancel button precedes Confirm button (Cancel-first)")

	# Clicking Cancel disarms cleanly without emitting
	cancel_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(emitted[0], 0, "clicking Cancel does not emit rollback_checkpoint_requested")
	assert_false(drawer.is_rollback_confirm_armed(), "clicking Cancel disarms rollback confirmation")

	# Re-arming and clicking Confirm emits rollback_checkpoint_requested exactly once!
	rb_btn.pressed.emit()
	await get_tree().process_frame
	var confirm_box2: Control = drawer.find_child("InlineConfirm_rollback_checkpoint", true, false) as Control
	var commit_btn2: Button = confirm_box2.find_child("BtnConfirmCommit", true, false) as Button
	commit_btn2.pressed.emit()
	await get_tree().process_frame
	assert_eq(emitted[0], 1, "second click on Confirm emits rollback_checkpoint_requested exactly once")
	assert_false(drawer.is_rollback_confirm_armed(), "confirmation disarms after commit")

	drawer.rollback_checkpoint_requested.disconnect(rb_spy)
	drawer.rollback_checkpoint_requested.connect(ms._on_god_drawer_rollback_checkpoint_requested)


func test_three_slot_checkpoint_picker_dropdown_arms_selected_slot_and_emits_slot() -> void:
	var ms: Control = await _ensure_booted()
	var s: GameSession = _shared_session
	assert_true(ms.open_god_drawer_tab("rules_forge"), "Rules & Forge opens cleanly")
	var drawer: _GodModeDrawer = ms._god_drawer as _GodModeDrawer
	var sel_opt: OptionButton = drawer.get_checkpoint_selector()
	var rb_btn: Button = drawer.get_rollback_button()
	assert_true(sel_opt != null and rb_btn != null, "checkpoint selector dropdown and rollback button exist")

	# With only 1 checkpoint, selector dropdown stays hidden and button shows inline metadata
	drawer.set_checkpoints([
		{"slot": 1, "slot_name": "divine_checkpoint_23_abc_1", "year": s.year - 2, "season": s.season, "decree_label": "Grant Stones", "state_hash": "a"},
	])
	await get_tree().process_frame
	assert_false(sel_opt.visible, "checkpoint selector stays hidden when <= 1 checkpoint exists")

	# With 3 checkpoints, selector dropdown becomes visible beside [Rollback] showing all 3 slots
	drawer.set_checkpoints([
		{"slot": 3, "slot_name": "divine_checkpoint_23_abc_3", "year": s.year - 2, "season": s.season, "decree_label": "Drop Relic Lure", "state_hash": "c"},
		{"slot": 2, "slot_name": "divine_checkpoint_23_abc_2", "year": s.year - 8, "season": s.season, "decree_label": "Shift Land Qi", "state_hash": "b"},
		{"slot": 1, "slot_name": "divine_checkpoint_23_abc_1", "year": s.year - 15, "season": s.season, "decree_label": "Shatter Sect", "state_hash": "a"},
	])
	await get_tree().process_frame
	assert_true(sel_opt.visible, "checkpoint selector becomes visible when > 1 checkpoint exists")
	assert_eq(sel_opt.item_count, 3, "checkpoint selector lists all 3 stored rollback points")
	assert_true(sel_opt.get_item_text(0).contains("Drop Relic Lure"), "newest item shows decree: %s" % sel_opt.get_item_text(0))
	assert_true(sel_opt.get_item_text(1).contains("Shift Land Qi"), "slot 2 item shows decree: %s" % sel_opt.get_item_text(1))
	assert_true(sel_opt.get_item_text(2).contains("Shatter Sect"), "slot 1 item shows decree: %s" % sel_opt.get_item_text(2))

	# Select slot 1 (15 years earlier) and verify Cancel-first confirmation states 15 yr & emits slot 1
	assert_true(drawer.select_checkpoint_slot(1), "select_checkpoint_slot(1) succeeds")
	assert_eq(drawer.get_selected_checkpoint_slot(), 1)

	var emitted_slots: Array[int] = []
	var slot_spy := func(sl: int) -> void: emitted_slots.append(sl)
	var rb_noop := func() -> void: pass
	drawer.rollback_checkpoint_requested.disconnect(ms._on_god_drawer_rollback_checkpoint_requested)
	drawer.rollback_checkpoint_requested.connect(rb_noop)
	drawer.rollback_checkpoint_slot_requested.connect(slot_spy)

	rb_btn.pressed.emit()
	await get_tree().process_frame
	var confirm_box: Control = drawer.find_child("InlineConfirm_rollback_checkpoint", true, false) as Control
	assert_true(confirm_box != null and confirm_box.visible, "Cancel-first confirmation armed for selected slot 1")
	var joined: String = ""
	for l_nd in confirm_box.find_children("*", "Label", true, false):
		joined += " | " + (l_nd as Label).text
	assert_true(joined.contains("15 yr") and joined.contains("Shatter Sect"), "confirmation cites exact years lost & decree for slot 1: %s" % joined)

	var commit_btn: Button = confirm_box.find_child("BtnConfirmCommit", true, false) as Button
	commit_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(emitted_slots, [1], "confirm emits rollback_checkpoint_slot_requested(1)")

	# Busy lock disables selector dropdown cleanly
	drawer.set_busy(true)
	assert_true(sel_opt.disabled, "checkpoint selector disables while busy")
	drawer.set_busy(false)
	assert_false(sel_opt.disabled, "checkpoint selector re-enables when idle")

	drawer.rollback_checkpoint_slot_requested.disconnect(slot_spy)
	drawer.rollback_checkpoint_requested.disconnect(rb_noop)
	drawer.rollback_checkpoint_requested.connect(ms._on_god_drawer_rollback_checkpoint_requested)
