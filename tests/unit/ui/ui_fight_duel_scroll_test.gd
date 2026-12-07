extends DaoTestSuite
## Phase 1 FightScreen D2 Layout Refactor tests (design/ux/fight-screen.md):
## - Named VFX & UI anchor contract (vfx_anchors) and strict z-order hierarchy
## - Hidden-until-opened Parchment LogDrawer, hotkeys (L, M, Shift+L, Esc priority), auto-open on art filter
## - Dynamic HitBreakdownPanel positioning (z=20 above LogDrawer z=18, zero 720p clipping)
## - Post-fight ResultOverlayBanner inside Duel Scroll
## - Outer-mirrored 2-column Build Engine + Diagram: Off dynamic Duel Scroll expansion
## - Atmospheric Duel Scroll backdrop fallback chain (Tribulation storm -> Place painting -> Regional/neutral wash)
## - Responsive 1080p / 720p vertical bust portraits (200x250 / 145x180) & SidekickAnchor 0 px collapse
## - Bilingual EN / VI L10n key resolution


static func _row(kind: String, t_ms: int, side: String, art: String = "", values: Array = [], other: String = "") -> Dictionary:
	return {"kind": kind, "t_ms": t_ms, "side": side, "other": other, "art": art, "hit_kind": "", "values": values}


func _sample_fight(extra: Dictionary = {}) -> Dictionary:
	var f: Dictionary = {
		"winner": "A",
		"ending": "knockout",
		"seconds": 3.0,
		"a": {
			"name": "Vô Danh",
			"realm": "Kết Đan",
			"roots": "Hỏa",
			"arts": [
				{"id": "cut", "name": "Cleaving Cut", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "metal", "dtype": "phys"},
				{"id": "spark", "name": "Cinder Spark", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"diagram": {
				"name": "Long Serpent Line",
				"name_vi": "Trường Xà Trận",
				"idea": "Line",
				"share": 1.0,
				"nodes": [
					{"n": 1, "polarity": "+", "words": "a", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""},
					{"n": 2, "polarity": "-", "words": "b", "pos": [1.0, 0.0], "open": true, "unlock": 1, "slot": 1, "icon": ""},
				],
				"links": [],
				"figure": [],
			},
			"wards": [],
			"shields": [{"size": 120.0, "body": false}],
			"body_shield": 0.15,
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Doãn Ngọc Hành",
			"realm": "Kết Đan",
			"roots": "Thổ",
			"arts": [
				{"id": "stone", "name": "Stone Strike", "cd": 3.0, "cost": 15.0, "pool": "qi", "element": "earth", "dtype": "phys"},
			],
			"diagram": {
				"name": "Seven Stars",
				"name_vi": "Thất Tinh Trận",
				"idea": "Star",
				"share": 0.7,
				"nodes": [
					{"n": 1, "polarity": "+", "words": "a", "pos": [0.0, 0.0], "open": true, "unlock": 1, "slot": 0, "icon": ""},
				],
				"links": [],
				"figure": [],
			},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [200.0, 100.0]),
			_row("pulse", 0, "B", "", [180.0, 80.0]),
			_row("art", 1000, "A", "cut", [10.0, 200.0, 90.0]),
			_row("hit", 1000, "A", "cut", [80.0, 65.0, 115.0, 80.0, 200.0, 90.0]),
			_row("art", 2000, "A", "spark", [10.0, 200.0, 80.0]),
			_row("hit", 2000, "A", "spark", [130.0, 115.0, 0.0, 80.0, 200.0, 80.0]),
			_row("down", 3000, "B", "", []),
		],
	}
	for k in extra:
		f[k] = extra[k]
	return f


func _make_screen(vp: Vector2 = Vector2(1920, 1080)) -> FightScreen:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}))
	fs.size = vp
	add_child(fs)
	return fs


func test_vfx_anchors_contract_and_strict_z_order_hierarchy() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_sample_fight(), "Foreseen")
	await get_tree().process_frame

	var anchors: Dictionary = fs.vfx_anchors()
	var expected_names := {
		"vfx_stage": "VfxStage",
		"domain_backdrop": "DomainBackdropLayer",
		"portrait_a": "PortraitAnchorA",
		"portrait_b": "PortraitAnchorB",
		"ward_ring_a": "WardRingAnchorA",
		"ward_ring_b": "WardRingAnchorB",
		"sidekick_a": "SidekickAnchorA",
		"sidekick_b": "SidekickAnchorB",
		"ribbon_layer": "CalligraphyRibbonLayer",
		"cutin_layer": "Tier3CutInLayer",
		"link_overlay": "LinkOverlay",
		"float_overlay": "FloatNumOverlay",
	}
	for k in expected_names:
		assert_true(anchors.has(k), "vfx_anchors() contains key '%s'" % k)
		var ctrl: Control = anchors[k] as Control
		assert_true(ctrl != null and is_instance_valid(ctrl), "vfx_anchors()['%s'] is a valid Control" % k)
		assert_eq(ctrl.name, expected_names[k], "vfx_anchors()['%s'] matches exact node name" % k)

	# Strict z-order: FightPrepOverlay (25) > HitBreakdownPanel (20) > LogDrawer (18) > FloatNumOverlay (15)
	# > LinkOverlay (10) > ResultOverlayBanner (9) > Tier3CutInLayer (8) > CalligraphyRibbonLayer (7) > VfxStage (5) > DomainBackdropLayer (1)
	var prep: Control = fs.find_child("FightPrepOverlay", true, false) as Control
	var bd: Control = fs.hit_breakdown_panel()
	var drawer: Control = fs.find_child("LogDrawer", true, false) as Control
	var float_ov: Control = anchors["float_overlay"] as Control
	var link_ov: Control = anchors["link_overlay"] as Control
	var res_ov: Control = fs.find_child("ResultOverlayBanner", true, false) as Control
	var cutin: Control = anchors["cutin_layer"] as Control
	var ribbon: Control = anchors["ribbon_layer"] as Control
	var vfx: Control = anchors["vfx_stage"] as Control
	var domain: Control = anchors["domain_backdrop"] as Control

	assert_true(prep.z_index > bd.z_index, "FightPrepOverlay (%d) > HitBreakdownPanel (%d)" % [prep.z_index, bd.z_index])
	assert_true(bd.z_index > drawer.z_index, "HitBreakdownPanel (%d) > LogDrawer (%d)" % [bd.z_index, drawer.z_index])
	assert_true(drawer.z_index > float_ov.z_index, "LogDrawer (%d) > FloatNumOverlay (%d)" % [drawer.z_index, float_ov.z_index])
	assert_true(float_ov.z_index > link_ov.z_index, "FloatNumOverlay (%d) > LinkOverlay (%d)" % [float_ov.z_index, link_ov.z_index])
	assert_true(link_ov.z_index > res_ov.z_index, "LinkOverlay (%d) > ResultOverlayBanner (%d)" % [link_ov.z_index, res_ov.z_index])
	assert_true(res_ov.z_index > cutin.z_index, "ResultOverlayBanner (%d) > Tier3CutInLayer (%d)" % [res_ov.z_index, cutin.z_index])
	assert_true(cutin.z_index > ribbon.z_index, "Tier3CutInLayer (%d) > CalligraphyRibbonLayer (%d)" % [cutin.z_index, ribbon.z_index])
	assert_true(ribbon.z_index > vfx.z_index, "CalligraphyRibbonLayer (%d) > VfxStage (%d)" % [ribbon.z_index, vfx.z_index])
	assert_true(vfx.z_index > domain.z_index, "VfxStage (%d) > DomainBackdropLayer (%d)" % [vfx.z_index, domain.z_index])

	# Persistent anchor references survive Diagram toggle and refresh_locale
	fs.set_show_formation_diagram(false)
	fs.refresh_locale()
	fs.set_show_formation_diagram(true)
	var anchors_after: Dictionary = fs.vfx_anchors()
	for k in expected_names:
		assert_eq(anchors_after[k], anchors[k], "anchor '%s' stays persistent across rebuilds" % k)
		assert_true(is_instance_valid(anchors_after[k]), "anchor '%s' remains valid" % k)


func test_log_drawer_lifecycle_hotkeys_art_filter_auto_open_breakdown_and_result_banner() -> void:
	var fs: FightScreen = _make_screen(Vector2(1280, 720))
	fs.open_fight(_sample_fight(), "Foreseen")
	await get_tree().process_frame
	await get_tree().process_frame

	var drawer: Control = fs.find_child("LogDrawer", true, false) as Control
	var scrim: ColorRect = fs.find_child("LogDrawerScrim", true, false) as ColorRect
	var res_banner: PanelContainer = fs.find_child("ResultOverlayBanner", true, false) as PanelContainer
	var log_btn: Button = fs.log_drawer_button()

	# Hidden by default on open_fight
	assert_false(fs.is_log_open(), "LogDrawer starts closed on open_fight")
	assert_false(drawer.visible, "LogDrawer node is hidden initially")
	assert_false(res_banner.visible, "ResultOverlayBanner hidden mid-fight")
	assert_true(log_btn != null and log_btn.custom_minimum_size.y >= 32.0, "LogDrawerBtn in PlaybackStrip >= 32 px H")
	assert_true(log_btn.text.contains("(L)"), "LogDrawerBtn shows (L) hotkey cue: %s" % log_btn.text)

	# Button toggle opens and closes LogDrawer
	log_btn.toggled.emit(true)
	assert_true(fs.is_log_open() and drawer.visible, "LogDrawerBtn opens LogDrawer")
	log_btn.toggled.emit(false)
	assert_false(fs.is_log_open() or drawer.visible, "LogDrawerBtn closes LogDrawer")

	# Clicking outside (scrim) closes LogDrawer
	fs.set_log_open(true)
	var scrim_click := InputEventMouseButton.new()
	scrim_click.button_index = MOUSE_BUTTON_LEFT
	scrim_click.pressed = true
	scrim.gui_input.emit(scrim_click)
	assert_false(fs.is_log_open(), "Clicking LogDrawerScrim closes LogDrawer")

	# Smart auto-open when turning an art filter ON
	fs._seek(1200.0)
	fs.toggle_art_filter("A", "cut", "Cleaving Cut")
	assert_true(fs.is_log_open(), "Activating art filter auto-opens LogDrawer")
	fs.clear_art_filter()
	assert_true(fs.is_log_open(), "Clearing art filter keeps LogDrawer open for reading")

	# HitBreakdownPanel opens above LogDrawer (z=20 > z=18) and stays inside 720p viewport bounds
	fs.open_hit_breakdown(_row("hit", 1000, "A", "cut", [80.0, 65.0, 115.0, 80.0, 200.0, 90.0]))
	await get_tree().process_frame
	var bd: PanelContainer = fs.hit_breakdown_panel()
	assert_true(fs.is_hit_breakdown_open() and bd.visible, "HitBreakdownPanel opens above LogDrawer")
	assert_true(bd.z_index > drawer.z_index, "HitBreakdownPanel z_index > LogDrawer z_index")
	assert_true(bd.offset_top < 200.0, "HitBreakdownPanel dynamically positions above hardcoded 215px at 720p (got %.1f)" % bd.offset_top)
	assert_true(bd.global_position.y + bd.size.y <= 720.0, "HitBreakdownPanel does not clip bottom of 720p viewport")

	# Esc priority chain mid-fight: HitBreakdownPanel -> LogDrawer -> settings_requested
	var settings_count: Array[int] = [0]
	fs.settings_requested.connect(func(): settings_count[0] += 1)
	var ev_esc := InputEventKey.new()
	ev_esc.physical_keycode = KEY_ESCAPE
	ev_esc.pressed = true
	fs._input(ev_esc)
	assert_false(fs.is_hit_breakdown_open(), "1st Esc closes HitBreakdownPanel")
	assert_true(fs.is_log_open(), "LogDrawer remains open after 1st Esc")
	fs._input(ev_esc)
	assert_false(fs.is_log_open(), "2nd Esc closes LogDrawer")
	assert_eq(settings_count[0], 0, "settings_requested not emitted while closing LogDrawer")
	fs._input(ev_esc)
	assert_eq(settings_count[0], 1, "3rd Esc mid-fight emits settings_requested")

	# End of fight: ResultOverlayBanner appears inside Duel Scroll when LogDrawer is closed
	fs._skip()
	await get_tree().process_frame
	assert_true(fs.ended(), "fight is ended after _skip()")
	assert_true(res_banner.visible, "ResultOverlayBanner visible when ended() && !is_log_open()")
	assert_true(log_btn.text.begins_with("● "), "LogDrawerBtn shows end-of-fight indicator pip while drawer is closed")
	var open_log_btn: Button = res_banner.find_child("ResultOpenLogBtn", true, false) as Button
	var back_btn: Button = res_banner.find_child("ResultBackBtn", true, false) as Button
	assert_true(open_log_btn != null and back_btn != null, "ResultOverlayBanner has Open Fight Log and Back buttons")
	open_log_btn.pressed.emit()
	assert_true(fs.is_log_open(), "ResultOpenLogBtn opens LogDrawer")
	assert_false(res_banner.visible, "ResultOverlayBanner hides while LogDrawer is open")

	# Esc priority chain when ended: LogDrawer -> close_screen()
	var closed_count: Array[int] = [0]
	fs.closed.connect(func(): closed_count[0] += 1)
	fs._input(ev_esc)
	assert_false(fs.is_log_open(), "Esc closes LogDrawer first even when fight ended")
	assert_true(res_banner.visible, "ResultOverlayBanner reappears after closing LogDrawer")
	assert_eq(closed_count[0], 0, "Screen stays open until next Esc")
	fs._input(ev_esc)
	assert_eq(closed_count[0], 1, "Subsequent Esc when ended closes screen")


func test_outer_mirrored_two_column_build_engine_and_diagram_off_duel_scroll_expansion() -> void:
	for vp in [Vector2(1920, 1080), Vector2(1280, 720)]:
		var fs: FightScreen = _make_screen(vp)
		fs.open_fight(_sample_fight(), "Foreseen")
		await get_tree().process_frame
		await get_tree().process_frame

		var duel: PanelContainer = fs.find_child("DuelScrollPanel", true, false) as PanelContainer
		var clash: Control = fs.find_child("ClashStageSpacer", true, false) as Control
		var engine_row: HBoxContainer = fs.find_child("BuildEngineRow", true, false) as HBoxContainer
		assert_eq(engine_row.get_child_count(), 2, "BuildEngineRow is a 2-column layout (not 3) at %s" % str(vp))

		# Outer-edge mirroring in Diagram: On
		var split_a: HBoxContainer = fs.find_child("BaySplitA", true, false) as HBoxContainer
		var split_b: HBoxContainer = fs.find_child("BaySplitB", true, false) as HBoxContainer
		assert_true(split_a != null and split_b != null, "Both bays use side-by-side BaySplit in Diagram: On")
		assert_eq(split_a.get_child(0).name, "FormationPaneA", "PlayerBay puts FormationBoard on outer left edge")
		assert_eq(split_a.get_child(1).name, "LowerTraysScroll", "PlayerBay puts LowerTraysScroll on inner right edge")
		assert_eq(split_b.get_child(0).name, "LowerTraysScroll", "FoeBay mirrors LowerTraysScroll on inner left edge")
		assert_eq(split_b.get_child(1).name, "FormationPaneB", "FoeBay mirrors FormationBoard on outer right edge")

		var duel_h_on: float = duel.size.y
		var min_clash_w: float = 790.0 if vp.x >= 1900.0 else 440.0
		assert_true(clash.size.x >= min_clash_w, "ClashStageSpacer wide open >= %.0f px at %s (got %.1f)" % [min_clash_w, str(vp), clash.size.x])
		var on_share: float = duel_h_on / vp.y
		assert_true(on_share >= 0.38 and on_share <= 0.48, "Diagram: On Duel Scroll vertical share ~41-45%% at %s (got %.1f%%)" % [str(vp), on_share * 100.0])

		# Verify 40px @1080p / 24px @720p DuelScroll outer horizontal inset + Option B Rectangular Portrait Ward Barrier Frame
		var duel_margins: MarginContainer = fs.find_child("DuelScrollMargins", true, false) as MarginContainer
		var expected_margin_h: int = 40 if vp.x >= 1900.0 else 24
		assert_eq(duel_margins.get_theme_constant("margin_left"), expected_margin_h, "DuelScroll left portrait inset == %d px at %s" % [expected_margin_h, str(vp)])
		assert_eq(duel_margins.get_theme_constant("margin_right"), expected_margin_h, "DuelScroll right portrait inset == %d px at %s" % [expected_margin_h, str(vp)])

		var anchors_vp: Dictionary = fs.vfx_anchors()
		var wr_a: Control = anchors_vp["ward_ring_a"] as Control
		var wr_b: Control = anchors_vp["ward_ring_b"] as Control
		var pa_rect: Rect2 = (anchors_vp["portrait_a"] as Control).get_global_rect()
		var pb_rect: Rect2 = (anchors_vp["portrait_b"] as Control).get_global_rect()
		var scrim_a_rect: Rect2 = (fs._cols["A"].unit_scrim as Control).get_global_rect()
		var scrim_b_rect: Rect2 = (fs._cols["B"].unit_scrim as Control).get_global_rect()
		var wra_rect: Rect2 = wr_a.get_global_rect()
		var wrb_rect: Rect2 = wr_b.get_global_rect()
		var expected_grow: float = 14.0 if vp.x >= 1900.0 else 10.0
		assert_true(wr_a.visible, "WardRingAnchorA visible when Side A has active shield at %s" % str(vp))
		assert_false(wr_b.visible, "WardRingAnchorB hidden when Side B has no active ward at %s" % str(vp))
		assert_eq(wr_a.z_index, 4, "WardRingAnchorA sits at z_index=4")
		assert_eq(wr_b.z_index, 4, "WardRingAnchorB sits at z_index=4")
		assert_true(expected_grow >= 10.0, "grow margin >= 10 px")
		# Symmetrical portrait wrapping: WardRingAnchorA/B centered on PortraitAnchorA/B with exact grow margin
		assert_near(wra_rect.get_center().x, pa_rect.get_center().x, 1.0, "WardRingAnchorA X-centered on PortraitAnchorA at %s" % str(vp))
		assert_near(wra_rect.get_center().y, pa_rect.get_center().y, 1.0, "WardRingAnchorA Y-centered on PortraitAnchorA at %s" % str(vp))
		assert_near(wra_rect.size.x, pa_rect.size.x + expected_grow * 2.0, 1.0, "WardRingAnchorA wraps PortraitAnchorA width + %.0f px each side at %s" % [expected_grow, str(vp)])
		assert_near(wra_rect.size.y, pa_rect.size.y + expected_grow * 2.0, 1.0, "WardRingAnchorA wraps PortraitAnchorA height + %.0f px each side at %s" % [expected_grow, str(vp)])
		assert_near(wrb_rect.get_center().x, pb_rect.get_center().x, 1.0, "WardRingAnchorB X-centered on PortraitAnchorB at %s" % str(vp))
		assert_near(wrb_rect.get_center().y, pb_rect.get_center().y, 1.0, "WardRingAnchorB Y-centered on PortraitAnchorB at %s" % str(vp))
		assert_near(wrb_rect.size.x, pb_rect.size.x + expected_grow * 2.0, 1.0, "WardRingAnchorB wraps PortraitAnchorB width + %.0f px each side at %s" % [expected_grow, str(vp)])
		assert_near(wrb_rect.size.y, pb_rect.size.y + expected_grow * 2.0, 1.0, "WardRingAnchorB wraps PortraitAnchorB height + %.0f px each side at %s" % [expected_grow, str(vp)])
		# Zero overlap on UnitInfoScrim A/B
		assert_false(wra_rect.intersects(scrim_a_rect), "WardRingAnchorA has zero overlap with UnitInfoScrim A at %s" % str(vp))
		assert_false(wrb_rect.intersects(scrim_b_rect), "WardRingAnchorB has zero overlap with UnitInfoScrim B at %s" % str(vp))

		# Toggle Diagram: Off -> straight-line CombatArtsSection + 0 px ClassicModeSpacer + dynamic Duel Scroll expansion
		fs.set_show_formation_diagram(false)
		await get_tree().process_frame
		await get_tree().process_frame
		var col_box_a: VBoxContainer = fs._cols["A"].box as VBoxContainer
		var spc_a: Control = col_box_a.find_child("ClassicModeSpacer", false, false) as Control
		var arts_sec_a: PanelContainer = col_box_a.find_child("CombatArtsSection", false, false) as PanelContainer
		assert_true(arts_sec_a != null, "Diagram: Off builds full-bay CombatArtsSection")
		assert_true(spc_a != null and spc_a.size.y <= 1.0, "ClassicModeSpacer collapses to 0 px in Diagram: Off (got %.1f)" % (spc_a.size.y if spc_a != null else -1.0))
		var duel_h_off: float = duel.size.y
		assert_true(duel_h_off > duel_h_on + 35.0, "DuelScrollPanel expands dynamically in Diagram: Off at %s (%.1f -> %.1f)" % [str(vp), duel_h_on, duel_h_off])


func test_backdrop_fallback_chain_tribulation_place_painting_and_regional_wash() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	var bg: TextureRect = fs.find_child("PlaceBackdropRect", true, false) as TextureRect
	assert_true(bg != null and bg.material is ShaderMaterial, "PlaceBackdropRect carries ShaderMaterial")
	var mat: ShaderMaterial = bg.material as ShaderMaterial

	# 1. Heavenly Tribulation overrides place_continent_id with Mode 1 storm shader
	fs.open_fight(_sample_fight({"is_tribulation": true, "place_continent_id": 1, "region_id": "south"}), "Heavenly Tribulation")
	assert_eq(fs.duel_backdrop_mode(), "tribulation", "is_tribulation activates Mode 1 storm shader")
	assert_true(bool(mat.get_shader_parameter("is_tribulation")), "shader uniform is_tribulation == true")
	assert_false(bool(mat.get_shader_parameter("use_texture")), "shader uniform use_texture == false in tribulation")
	fs.set_reduced_motion(true)
	assert_true(bool(mat.get_shader_parameter("reduced_motion")), "reduced_motion freezes storm drift")
	fs.set_reduced_motion(false)

	# 2. Named place painting (assets/art/places/1.webp exists) activates Mode 0 place painting
	fs.open_fight(_sample_fight({"is_tribulation": false, "place_continent_id": 1, "region_id": "east"}), "Foreseen")
	assert_eq(fs.duel_backdrop_mode(), "place", "valid place_continent_id activates Mode 0 place painting")
	assert_false(bool(mat.get_shader_parameter("is_tribulation")), "shader uniform is_tribulation == false")
	assert_true(bool(mat.get_shader_parameter("use_texture")), "shader uniform use_texture == true")
	assert_true(bg.texture != null and bg.texture.resource_path.ends_with("1.webp"), "loads assets/art/places/1.webp")

	# 3. Missing place painting falls back cleanly to Mode 2 regional ink wash (never PlaceholderArt stripes)
	fs.open_fight(_sample_fight({"is_tribulation": false, "place_continent_id": -1, "region_id": "north_ice"}), "Foreseen")
	assert_eq(fs.duel_backdrop_mode(), "wash", "unknown place_continent_id falls back to Mode 2 regional ink wash")
	assert_false(bool(mat.get_shader_parameter("is_tribulation")))
	assert_false(bool(mat.get_shader_parameter("use_texture")))
	assert_true(bg.texture != null, "1x1 white backing texture keeps shader active in wash mode")


func test_responsive_portraits_unit_scrim_and_sidekick_zero_px_collapse() -> void:
	# 0 companions: SidekickAnchor collapses to 0 px; portraits size to 200x250 @1080p and 145x180 @720p
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_sample_fight(), "Foreseen")
	await get_tree().process_frame
	await get_tree().process_frame

	var anchors: Dictionary = fs.vfx_anchors()
	var sk_a: Control = anchors["sidekick_a"] as Control
	var sk_b: Control = anchors["sidekick_b"] as Control
	assert_false(sk_a.visible, "SidekickAnchorA hidden when 0 companions")
	assert_false(sk_b.visible, "SidekickAnchorB hidden when 0 companions")
	assert_eq(sk_a.size, Vector2.ZERO, "SidekickAnchorA collapses to 0 px when 0 companions")

	var pw_a: Control = fs._cols["A"].portrait_wrap as Control
	var scrim_a: PanelContainer = fs._cols["A"].unit_scrim as PanelContainer
	assert_near(pw_a.size.x, 200.0, 1.0, "1080p portrait width == 200")
	assert_near(pw_a.size.y, 250.0, 1.0, "1080p portrait height == 250")
	assert_true(scrim_a != null, "UnitInfoScrim exists behind UnitInfoVBox")
	var scrim_sb: StyleBoxFlat = scrim_a.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(scrim_sb != null and scrim_sb.bg_color.a >= 0.70, "UnitInfoScrim uses translucent dark rosewood backing")

	# Resize dynamically to 1280x720 -> portrait snaps cleanly to 145x180
	fs.size = Vector2(1280, 720)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_near(pw_a.size.x, 145.0, 1.0, "720p portrait width == 145")
	assert_near(pw_a.size.y, 180.0, 1.0, "720p portrait height == 180")

	# With 4 companions: SidekickAnchorA shows 3 emblems + '+1' overflow pip (28x28 @720p, 36x36 @1080p)
	var comps: Array = []
	for ci in 4:
		comps.append({"id": "beast_%d" % ci, "name": "Linh Thú %d" % ci, "kind": "beast", "dtype": "fire", "interval": 2.0, "count": 12 if ci == 0 else 1})
	var f_comp: Dictionary = _sample_fight()
	f_comp.a["companions"] = comps
	fs.size = Vector2(1920, 1080)
	fs.open_fight(f_comp, "Foreseen")
	await get_tree().process_frame
	assert_true(sk_a.visible, "SidekickAnchorA visible when companions present")
	assert_true(sk_a.find_child("SidekickEmblem_A_0", true, false) != null, "Sidekick emblem 0 created")
	assert_true(sk_a.find_child("SidekickOverflow_A", true, false) != null, "Sidekick +1 overflow pip created for 4 companions")
	var emb0: Control = sk_a.find_child("SidekickEmblem_A_0", true, false) as Control
	assert_eq(emb0.custom_minimum_size, Vector2(36, 36), "1080p sidekick emblem == 36x36")
	fs.size = Vector2(1280, 720)
	await get_tree().process_frame
	assert_eq(emb0.custom_minimum_size, Vector2(28, 28), "720p sidekick emblem == 28x28")


func test_bilingual_en_vi_l10n_keys_resolve_cleanly() -> void:
	var keys := [
		"ui.fight.open_log",
		"ui.fight.close_log",
		"ui.fight.open_log_tip",
		"ui.fight.open_fight_log_l",
		"ui.fight.duel_scroll_a11y",
		"ui.fight.ward_mandala_active",
		"ui.fight.ward_shattered",
		"ui.fight.sidekick_emblems",
		"ui.fight.domain_takeover_a11y",
	]
	var gd: GameData = game_data()
	var l10n_cfg: Dictionary = gd.file("localization")
	for locale in ["en", "vi"]:
		var loc := Loc.new(l10n_cfg, TranslationDomain.new())
		loc.set_locale(locale)
		for k in keys:
			var resolved: String = loc.t(k, {"p0": "120", "caster": "Vô Danh", "art": "Cửu Tiêu Lôi Vực"})
			assert_true(resolved != "" and resolved != k and not resolved.begins_with("⟦"), "Key '%s' resolves cleanly in locale '%s' (got '%s')" % [k, locale, resolved])


func test_slow_motion_05x_speed_button_hotkeys_and_playback_pacing() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	fs.open_fight(_sample_fight(), "Foreseen")
	await get_tree().process_frame

	var btn_05: Button = fs.find_child("SpeedBtn_05x", true, false) as Button
	var btn_1: Button = fs.find_child("SpeedBtn_1x", true, false) as Button
	var btn_2: Button = fs.find_child("SpeedBtn_2x", true, false) as Button
	var btn_4: Button = fs.find_child("SpeedBtn_4x", true, false) as Button
	assert_true(btn_05 != null and btn_1 != null and btn_2 != null and btn_4 != null, "PlaybackStrip mounts 0.5x, 1x, 2x, 4x speed buttons")
	assert_eq(btn_05.text, "0.5×", "SpeedBtn_05x displays '0.5×'")
	assert_eq(btn_1.text, "1×", "SpeedBtn_1x displays '1×'")
	assert_eq(btn_2.text, "2×", "SpeedBtn_2x displays '2×'")
	assert_eq(btn_4.text, "4×", "SpeedBtn_4x displays '4×'")

	# Default speed remains 1.0x (1x selected on open)
	assert_near(fs._speed, 1.0, 0.001, "FightScreen defaults to 1.0x playback speed")
	assert_true(btn_1.button_pressed and not btn_05.button_pressed, "1x speed button selected by default")

	# Pressing KEY_1 switches cleanly to 0.5x slow-motion and propagates to VFX & SFX layers
	var ev1 := InputEventKey.new()
	ev1.physical_keycode = KEY_1
	ev1.pressed = true
	fs._input(ev1)
	assert_near(fs._speed, 0.5, 0.001, "KEY_1 activates 0.5x slow-motion speed")
	assert_true(btn_05.button_pressed and not btn_1.button_pressed, "SpeedBtn_05x highlighted when 0.5x active")
	assert_near(fs.sfx_mixer().speed_multiplier(), 0.5, 0.001, "0.5x propagates to CombatSfxMixer")

	# 0.5x playback steps timeline at half real-time speed
	fs._seek(0.0)
	fs._toggle()
	fs._process(0.4)  # 400 ms real time * 0.5 = 200 ms fight time
	assert_near(fs._t, 200.0, 1.0, "0.5x playback advances fight clock at 0.5x real time (got %.1f ms)" % fs._t)
	fs._toggle()

	# KEY_2 -> 1x, KEY_3 -> 2x, KEY_4 -> 4x
	for spec in [[KEY_2, 1.0, btn_1], [KEY_3, 2.0, btn_2], [KEY_4, 4.0, btn_4]]:
		var ev := InputEventKey.new()
		ev.physical_keycode = int(spec[0])
		ev.pressed = true
		fs._input(ev)
		assert_near(fs._speed, float(spec[1]), 0.001, "hotkey selects %.1fx speed" % float(spec[1]))
		assert_true((spec[2] as Button).button_pressed, "hotkey highlights matching speed button for %.1fx" % float(spec[1]))


func test_green_floating_heal_popups_from_art_hp_deltas_and_colourblind_remap() -> void:
	var fs: FightScreen = _make_screen(Vector2(1920, 1080))
	var heal_fight := {
		"winner": "A",
		"ending": "practice",
		"seconds": 5.0,
		"a": {
			"name": "Healer A",
			"realm": "Hóa Thần",
			"roots": "Mộc",
			"arts": [
				{"id": "apricot-second-spring", "name": "Apricot Second Spring", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "wood", "dtype": "phys"},
				{"id": "bend-not-break", "name": "Bend, Not Break", "cd": 2.0, "cost": 10.0, "pool": "qi", "element": "water", "dtype": "phys"},
			],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Dummy B",
			"realm": "Hóa Thần",
			"roots": "Mộc",
			"arts": [],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 200.0]),
			_row("pulse", 0, "B", "", [1000.0, 200.0]),
			_row("art", 1000, "A", "apricot-second-spring", [10.0, 920.0, 190.0]),
			_row("art", 2400, "A", "bend-not-break", [10.0, 1270.0, 180.0]),
			_row("pulse", 5000, "A", "", [1270.0, 200.0]),
		],
	}
	fs.open_fight(heal_fight, "Heal Float Test")
	await get_tree().process_frame

	# At t = 1100 ms: +420 green popup on Side A from art HP delta (500 -> 920)
	fs._seek(1100.0)
	var items_1: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return bool(x.is_heal))
	assert_eq(items_1.size(), 1, "art HP recovery emits 1 floating heal popup at t=1100")
	assert_eq(str(items_1[0].side), "A", "heal popup floats over Side A")
	assert_eq(str(items_1[0].text), "+420", "heal popup displays exact '+420' text")
	assert_eq((items_1[0].color as Color).to_html(false), Color("#5EE37B").to_html(false), "normal mode heal popup uses #5EE37B jade-green")
	assert_true(float(items_1[0].dy) < 0.0, "heal popup rises smoothly upward")

	# Colourblind mode switches heal popup to Okabe-Ito sky-blue #56B4E9
	fs.set_colourblind(true)
	var items_cb: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return bool(x.is_heal))
	assert_eq(items_cb.size(), 1, "colourblind mode keeps heal popup active")
	assert_eq((items_cb[0].color as Color).to_html(false), Color("#56B4E9").to_html(false), "colourblind mode heal popup uses #56B4E9")
	fs.set_colourblind(false)

	# Scrubbing forward to t = 2500 ms shows the second heal (+350 from 920 -> 1270)
	fs._seek(2500.0)
	var items_2: Array[Dictionary] = fs.compute_float_numbers().filter(func(x): return bool(x.is_heal))
	assert_eq(items_2.size(), 1, "second self_heal emits +350 popup at t=2500")
	assert_eq(str(items_2[0].text), "+350", "second heal popup shows '+350'")

	# Scrubbing back to t = 0 shows 0 heal popups
	fs._seek(0.0)
	assert_eq(fs.compute_float_numbers().size(), 0, "scrubbing back to t=0 clears heal popups cleanly")


func test_lingering_self_buff_and_stance_status_chips_and_sword_halo() -> void:
	var gd: GameData = game_data()
	var hud: Dictionary = gd.file("ui_hud")
	var built: Dictionary = RosewoodTheme.build(hud.get("theme", {}))
	var fs: FightScreen = auto_free(FightScreen.new())
	fs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	fs.apply_theme(built.theme, "", "")
	fs.configure(hud.get("fight_screen", {}), gd)
	fs.size = Vector2(1920, 1080)
	add_child(fs)

	var fight := {
		"winner": "A",
		"ending": "practice",
		"seconds": 30.0,
		"a": {
			"name": "Cultivator A",
			"realm": "Hóa Thần",
			"roots": "Mộc",
			"arts": [
				{"id": "apricot-second-spring", "name": "Apricot Second Spring", "cd": 6.0, "cost": 10.0, "pool": "qi", "element": "wood", "dtype": "phys"},
				{"id": "bark-mantle", "name": "Bark Mantle", "cd": 5.0, "cost": 10.0, "pool": "qi", "element": "wood", "dtype": "phys"},
				{"id": "bank-the-kiln-stance", "name": "Bank the Kiln Stance", "cd": 8.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"},
				{"id": "bark-closes", "name": "Bark Closes", "cd": 8.0, "cost": 10.0, "pool": "qi", "element": "wood", "dtype": "phys"},
				{"id": "crucible-guard", "name": "Crucible Guard", "cd": 8.0, "cost": 10.0, "pool": "qi", "element": "earth", "dtype": "phys"},
				{"id": "bind-the-flame", "name": "Bind the Flame", "cd": 8.0, "cost": 10.0, "pool": "qi", "element": "fire", "dtype": "fire"},
			],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"b": {
			"name": "Dummy B",
			"realm": "Hóa Thần",
			"roots": "Thổ",
			"arts": [],
			"diagram": {},
			"wards": [],
			"shields": [],
			"body_shield": 0.0,
			"companions": [],
			"effect_info": {},
		},
		"rows": [
			_row("pulse", 0, "A", "", [500.0, 200.0]),
			_row("pulse", 0, "B", "", [500.0, 200.0]),
			# HoT heal (5.0s -> active 800..5800ms)
			_row("art", 800, "A", "apricot-second-spring", [10.0, 620.0, 190.0]),
			# Pure self_buff cast (bark-mantle = 10.0s -> active 1000..11000ms) with ZERO "stacks" rows emitted!
			_row("art", 1000, "A", "bark-mantle", [10.0, 620.0, 180.0]),
			# Held/toggleable self_stance cast (bank-the-kiln-stance = -1.0 -> "Held" until toggled off at 13000ms)
			_row("art", 2000, "A", "bank-the-kiln-stance", [10.0, 620.0, 170.0]),
			# Toggling same held stance off at 13000ms
			_row("art", 13000, "A", "bank-the-kiln-stance", [10.0, 620.0, 160.0]),
			# Timed stance bark-closes (4.0s -> active 15000..19000ms)
			_row("art", 15000, "A", "bark-closes", [10.0, 620.0, 150.0]),
			# Timed stance crucible-guard (5.0s -> active 20000..25000ms) + Held self_buff bind-the-flame (-1.0)
			_row("art", 20000, "A", "crucible-guard", [10.0, 620.0, 140.0]),
			_row("art", 20200, "A", "bind-the-flame", [10.0, 620.0, 130.0]),
			_row("pulse", 30000, "A", "", [620.0, 200.0]),
		],
	}
	fs.open_fight(fight, "Lingering Status Chips Test")
	await get_tree().process_frame

	var status_flow_a: Control = fs._cols["A"].status as Control
	var back_a: Control = fs.vfx_layer().back_rig_host("A")
	var find_chip := func(key_name: String) -> FightChip:
		for ch in status_flow_a.get_children():
			if ch is FightChip and str(ch.get_meta("key", "")) == key_name:
				return ch as FightChip
		return null

	# 1. At t = 1500 ms: apricot-second-spring HoT (4.3s left) + bark-mantle self_buff (9.5s left) active simultaneously!
	fs._seek(1500.0)
	var sum_buff_hot: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	assert_true(float(sum_buff_hot["buff"]) >= 0.65, "self_buff without stacks drives buff_strength >= 0.65 (got %.2f)" % float(sum_buff_hot["buff"]))
	assert_true(float(sum_buff_hot["regen"]) > 0.0, "active HoT drives regen persistent VFX > 0.0 (got %.2f)" % float(sum_buff_hot["regen"]))
	var fan_a: Control = back_a.find_child("SwordIntentFan_A", false, false) as Control
	assert_true(fan_a != null, "self_buff without stacks mounts Floating Spirit Swords Halo (SwordIntentFan_A)")
	var vis_blades: int = 0
	for ch in fan_a.get_children():
		if ch is CanvasItem and (ch as CanvasItem).visible:
			vis_blades += 1
	assert_eq(vis_blades, 5, "self_buff mounts full 5-Sword Halo")

	var hot_chip: FightChip = find_chip.call("lingering_hot:A:apricot-second-spring")
	assert_true(hot_chip != null, "Status tray shows live lingering_hot:A:apricot-second-spring FightChip")
	assert_true(hot_chip.icon != null, "lingering_hot chip carries non-null painted art icon")
	assert_eq(hot_chip.polarity, "buff", "lingering_hot chip uses buff polarity")
	assert_eq(hot_chip.count, "4.3s", "lingering_hot chip displays exact 4.3s countdown (got '%s')" % hot_chip.count)

	var buff_chip: FightChip = find_chip.call("lingering_buff:A:bark-mantle")
	assert_true(buff_chip != null, "Status tray shows live lingering_buff:A:bark-mantle FightChip")
	assert_true(buff_chip.icon != null, "lingering_buff chip carries non-null painted art icon")
	assert_eq(buff_chip.polarity, "buff", "lingering_buff chip uses buff polarity")
	assert_eq(buff_chip.count, "9.5s", "lingering_buff chip displays exact 9.5s data-driven countdown (got '%s')" % buff_chip.count)

	# 2. At t = 3500 ms: HoT + bark-mantle + HELD bank-the-kiln-stance all live simultaneously!
	fs._seek(3500.0)
	var held_stance_chip: FightChip = find_chip.call("lingering_stance:A:bank-the-kiln-stance")
	assert_true(held_stance_chip != null, "Status tray shows live lingering_stance:A:bank-the-kiln-stance FightChip")
	assert_true(held_stance_chip.icon != null, "lingering_stance chip carries non-null painted art icon")
	assert_eq(held_stance_chip.polarity, "buff", "lingering_stance chip uses buff polarity")
	assert_eq(held_stance_chip.count, "Held", "Held stance chip displays 'Held' instead of fake countdown (got '%s')" % held_stance_chip.count)
	assert_true(find_chip.call("lingering_buff:A:bark-mantle") != null, "Status tray keeps lingering_buff chip alive alongside stance chip")
	assert_true(find_chip.call("lingering_hot:A:apricot-second-spring") != null, "Status tray keeps lingering_hot chip alive alongside stance chip")

	# 3. At t = 11500 ms: apricot-second-spring (expired 5800ms) & bark-mantle (expired 11000ms) gone, HELD stance still active!
	fs._seek(11500.0)
	var sum_post_buff: Dictionary = fs.vfx_layer().persistent_effect_summary("A")
	assert_near(float(sum_post_buff["buff"]), 0.0, 0.001, "bark-mantle buff expires cleanly past its 10s window")
	assert_near(float(sum_post_buff["regen"]), 0.0, 0.001, "apricot-second-spring HoT expires cleanly past its 5s window")
	assert_true(bool(sum_post_buff["stance"]), "bank-the-kiln-stance Held stance remains active without timing out")
	assert_true(find_chip.call("lingering_buff:A:bark-mantle") == null, "Expired lingering_buff chip disappears cleanly")
	assert_true(find_chip.call("lingering_hot:A:apricot-second-spring") == null, "Expired lingering_hot chip disappears cleanly")
	var held_still: FightChip = find_chip.call("lingering_stance:A:bank-the-kiln-stance")
	assert_true(held_still != null and held_still.count == "Held", "Held stance chip persists at t=11.5s")

	# 4. At t = 13500 ms: recasting bank-the-kiln-stance at 13000 ms toggles it OFF cleanly!
	fs._seek(13500.0)
	assert_false(bool(fs.vfx_layer().persistent_effect_summary("A")["stance"]), "Recasting toggleable stance turns it off")
	assert_true(find_chip.call("lingering_stance:A:bank-the-kiln-stance") == null, "Toggled-off stance chip disappears cleanly")

	# 5. Timed stance bark-closes (4.0s at 15000ms -> "4.0s" at 15000ms, expired at 19500ms)
	fs._seek(15000.0)
	var bark_chip: FightChip = find_chip.call("lingering_stance:A:bark-closes")
	assert_true(bark_chip != null, "Timed stance bark-closes appears in Status tray")
	assert_eq(bark_chip.count, "4.0s", "bark-closes shows exact 4.0s duration at cast time")
	fs._seek(19500.0)
	assert_true(find_chip.call("lingering_stance:A:bark-closes") == null, "bark-closes expires cleanly past 4.0s")

	# 6. Timed stance crucible-guard (5.0s at 20000ms -> "5.0s") + Held buff bind-the-flame ("Held" at 20500ms)
	fs._seek(20000.0)
	var cruc_chip: FightChip = find_chip.call("lingering_stance:A:crucible-guard")
	assert_true(cruc_chip != null and cruc_chip.count == "5.0s", "crucible-guard shows exact 5.0s duration at cast time")
	fs._seek(20500.0)
	var held_buff_chip: FightChip = find_chip.call("lingering_buff:A:bind-the-flame")
	assert_true(held_buff_chip != null and held_buff_chip.count == "Held", "Persistent self_buff bind-the-flame displays 'Held'")
	fs._seek(25500.0)
	assert_true(find_chip.call("lingering_stance:A:crucible-guard") == null, "crucible-guard expires cleanly past 5.0s")
	assert_true(find_chip.call("lingering_buff:A:bind-the-flame") != null, "Held self_buff remains active past 25.5s")

	# 7. Scrubbing back to t = 500 ms clears all chips and lingering visuals cleanly
	fs._seek(500.0)
	assert_eq(status_flow_a.get_child_count(), 0, "Scrubbing before casts clears lingering chips cleanly")
	assert_eq(int(fs.vfx_layer().persistent_effect_summary("A")["node_count"]), 0, "Scrubbing before casts leaves 0 lingering VFX nodes")
