extends GdUnitTestSuite
## Story 005 integration tests: Great Projects (#49) near/far map overlays (Elements 36–37),
## holder_kind-aware Chronicle / Season Summary / News Banner / Z1a Alert routing, AccessKit
## LIVE_POLITE, audio cue hooks, PlacesPanel text parity, and Story 006 cross-story contract.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")

static var _gd_small: GameData = null
static var _grid_cached: ContinentGrid = null


static func _make_grid() -> ContinentGrid:
	if _grid_cached == null:
		_grid_cached = ContinentGrid.from_continent(_make_gd())
	return _grid_cached


static func _make_gd() -> GameData:
	if _gd_small == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.world_gen().duplicate(true)
		wg["people"]["world_cultivators"] = 80
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_small = GameData.new()
		_gd_small.setup(DataRegistry.from_files(files_copy))
	return _gd_small


static func _make_session(seed_val: int) -> GameSession:
	var use_gd: GameData = _make_gd()
	var s: GameSession = TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Han Li", "gender": "male", "origin": "tan_tu"},
		use_gd
	)
	if str(s.pending_blocker().get("kind", "none")) == "perk_pick":
		var sv: Dictionary = GameQuery.succession_view(s)
		var offers: Array = Array(sv.get("pending_perk_offer", []))
		if not offers.is_empty():
			s.commit_perk_pick(str(offers[0]))
	return s


func _mount_screen(seed_val: int = 7) -> Control:
	var s: GameSession = _make_session(seed_val)
	# Reveal all Year-0 Great Project sites in MapKnowledge so wild unheld Place 181
	# (Phụ Tinh Phong, peak in region 6) is discoverable alongside the 7 common-knowledge sites.
	if s.knowledge != null and s.db != null:
		for rec in s.db.all(GreatProjects.TABLE):
			if rec is Dictionary:
				var pid: String = str((rec as Dictionary).get("place_id", (rec as Dictionary).get("id", "")))
				if pid != "":
					s.knowledge.places[pid] = true
	var ms: Control = auto_free(_MapScreen.new())
	ms._args = PackedStringArray(["--ratings-off"])
	ms.gd = _make_gd()
	ms.session = s
	ms.size = Vector2(1280, 720)
	add_child(ms)
	ms._map.size = Vector2(1280, 720)
	var grid: ContinentGrid = _make_grid()
	if grid != null and grid.errors.is_empty():
		ms._update_map_safe_margins()
		ms._map.setup(grid, ms._greybox(), float(ms._bubble_cfg().get("region_zoom", 4.0)))
	ms._apply_accessibility(true, false)
	ms._map.zoom_fit()
	ms._refresh()
	return ms


static func _find_by_cid(items: Array, cid: int) -> Dictionary:
	for raw in items:
		if raw is Dictionary and int((raw as Dictionary).get("continent_id", -1)) == cid:
			return raw as Dictionary
	return {}


func test_far_map_emblem_visibility_quiet_default_zoom_band_and_tooltip() -> void:
	var ms: Control = _mount_screen(7)
	var map_view: MapView = ms._map
	var items: Array = GameQuery.map_great_projects(ms.session)
	assert_int(items.size()).is_greater_equal(8)

	# All 10 canonical Great Project kinds resolve borderless Style-G woodblock symbols (gp_<kind>.png, zero kanji boxes).
	for kind in MapView.GP_CANONICAL_STAGE_CIDS.keys():
		var sym_tex: Texture2D = map_view.far_emblem_texture_for(str(kind))
		assert_object(sym_tex).is_not_null()

	# Year-0 intact Stage N_k landmarks (5, 21, 181) get far-map woodblock symbols; Stage 4/5 (39) does NOT.
	var gp5: Dictionary = _find_by_cid(items, 5)
	var gp21: Dictionary = _find_by_cid(items, 21)
	var gp181: Dictionary = _find_by_cid(items, 181)
	var gp39: Dictionary = _find_by_cid(items, 39)
	assert_bool(gp5.is_empty()).is_false()
	assert_bool(gp21.is_empty()).is_false()
	assert_bool(gp181.is_empty()).is_false()
	assert_bool(gp39.is_empty()).is_false()

	assert_object(map_view.far_emblem_control(str(gp5.place_id))).is_not_null()
	assert_object(map_view.far_emblem_control(str(gp21.place_id))).is_not_null()
	assert_object(map_view.far_emblem_control(str(gp181.place_id))).is_not_null()
	assert_object(map_view.far_emblem_control(str(gp39.place_id))).is_null()

	# Advance 39 to Stage 5/5 +2 Patron intact on session DB (restored at test end so cached_session stays clean).
	var pid39: String = str(gp39.place_id)
	var orig_rec39: Dictionary = ms.session.db.get_record(GreatProjects.TABLE, pid39).duplicate(true)
	var rec39: Dictionary = orig_rec39.duplicate(true)
	rec39["stage"] = 5
	rec39["refinement"] = 2
	rec39["standing_state"] = GreatProjects.STANDING_INTACT
	var patrons: Dictionary = Dictionary(rec39.get("patron_ids", {})).duplicate(true)
	patrons[ms.session.player.id] = true
	rec39["patron_ids"] = patrons
	ms.session.db.put(GreatProjects.TABLE, rec39)
	ms._refresh()
	var emb39: Control = map_view.far_emblem_control(pid39)
	assert_object(emb39).is_not_null()
	assert_float(emb39.custom_minimum_size.x).is_greater_equal(MapView.GP_MIN_HIT_LAYOUT_PX)
	assert_float(emb39.custom_minimum_size.y).is_greater_equal(MapView.GP_MIN_HIT_LAYOUT_PX)
	assert_str(emb39.tooltip_text).is_equal("")   # zero built-in tooltips (ADR-0005)

	# TooltipLayer card contains EN + Hán-Việt name, Stage 5/5 +2, holder, Patron, and Signature Perk.
	var tip39: Variant = emb39.get_meta(TooltipLayer.META, {})
	assert_bool(tip39 is Dictionary).is_true()
	var td: Dictionary = tip39 as Dictionary
	assert_str(str(td.get("title", ""))).contains("Tụ Linh Đại Trận")
	assert_str(str(td.get("fact", ""))).contains("5/5 +2")
	assert_str(str(td.get("fact", ""))).contains("Patron")
	assert_str(str(td.get("summary", ""))).is_not_empty()

	# Zoom band monotonic fade across 6.6..9.6 px/tile; interactive iff paper weight >= 0.5.
	map_view.zoom_fit()
	assert_float(map_view.emblem_fade_weight()).is_equal(1.0)
	assert_int(emb39.focus_mode).is_equal(Control.FOCUS_ALL)
	assert_int(emb39.mouse_filter).is_equal(Control.MOUSE_FILTER_STOP)

	# Keep Place 39 centered in the viewport while stepping through the zoom transition band.
	var t39: Array = Array(gp39.get("tile", []))
	if t39.size() >= 2:
		map_view._center = Vector2(float(t39[0]), float(t39[1])) + Vector2(0.5, 0.5)
	map_view._set_px(7.2)
	var w_mid_hi: float = map_view.emblem_fade_weight()
	assert_float(w_mid_hi).is_greater(0.5)
	assert_float(w_mid_hi).is_less(1.0)
	assert_int(emb39.focus_mode).is_equal(Control.FOCUS_ALL)

	map_view._set_px(8.8)
	var w_mid_lo: float = map_view.emblem_fade_weight()
	assert_float(w_mid_lo).is_less(0.5)
	assert_float(w_mid_lo).is_greater(0.0)
	assert_int(emb39.focus_mode).is_equal(Control.FOCUS_NONE)
	assert_int(emb39.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)

	map_view._set_px(12.0)
	assert_float(map_view.emblem_fade_weight()).is_equal(0.0)
	assert_bool(emb39.visible).is_false()

	# Gamepad Y on focused emblem opens TooltipLayer card without triggering open-land province click (UX R8).
	map_view.zoom_fit()
	emb39 = map_view.far_emblem_control(pid39)
	var prov_clicks: Array = []
	map_view.province_clicked.connect(func(pid_i: int): prov_clicks.append(pid_i))
	emb39.grab_focus()
	ms._on_map_tooltip_requested(emb39)
	assert_bool(ms._tips.is_open()).is_true()
	assert_int(prov_clicks.size()).is_equal(0)

	# Open-land V guard on focused emblem does not trigger province_clicked.
	var v_ev := InputEventKey.new()
	v_ev.pressed = true
	v_ev.physical_keycode = KEY_V
	map_view._on_gp_overlay_input(v_ev, emb39, pid39, map_view.great_project_for_place(pid39))
	assert_int(prov_clicks.size()).is_equal(0)

	# Click / Enter on emblem opens ProvinceWindow for that province.
	var clicked_emitted: Array = []
	map_view.great_project_emblem_clicked.connect(func(p_id: String, _gp: Dictionary): clicked_emitted.append(p_id))
	var enter_ev := InputEventKey.new()
	enter_ev.pressed = true
	enter_ev.keycode = KEY_ENTER
	map_view._on_gp_overlay_input(enter_ev, emb39, pid39, map_view.great_project_for_place(pid39))
	assert_int(clicked_emitted.size()).is_equal(1)
	assert_str(str(clicked_emitted[0])).is_equal(pid39)
	assert_bool(ms._win.visible).is_true()
	assert_str(ms._win.current_kind()).is_equal("provinces")

	# Standing state unpaid or damaged immediately hides far-map emblem.
	for bad_state in [GreatProjects.STANDING_UNPAID, GreatProjects.STANDING_DAMAGED]:
		var rec_bad: Dictionary = rec39.duplicate(true)
		rec_bad["standing_state"] = bad_state
		ms.session.db.put(GreatProjects.TABLE, rec_bad)
		ms._refresh()
		assert_object(map_view.far_emblem_control(pid39)).is_null()

	# Restore cached session record.
	ms.session.db.put(GreatProjects.TABLE, orig_rec39)
	ms._refresh()


func test_near_map_stage_art_canonical_fallback_zero_pills_and_reduced_motion() -> void:
	var ms: Control = _mount_screen(7)
	var map_view: MapView = ms._map
	var items: Array = GameQuery.map_great_projects(ms.session)

	# All 8/8 Year-0 landmarks resolve valid non-null stage sprite textures via ResourceLoader.
	for cid in [5, 39, 21, 12, 34, 33, 47, 181]:
		var rec: Dictionary = _find_by_cid(items, cid)
		assert_bool(rec.is_empty()).is_false()
		assert_bool(bool(rec.get("has_custom_stage_art", false))).is_true()
		var tex: Texture2D = map_view.stage_sprite_texture_for(str(rec.place_id))
		assert_object(tex).is_not_null()

	# Find three distinct non-example known places for canonical fallback, damaged step-down, and Stage-0 base checks.
	var known: Array = GameQuery.known_places(ms.session)
	var gp_ids: Dictionary = {}
	for raw in items:
		gp_ids[str((raw as Dictionary).get("place_id", ""))] = true
	var non_ex_places: Array = []
	for p in known:
		if not gp_ids.has(str(p.id)) and p.has("tile"):
			non_ex_places.append(p)
			if non_ex_places.size() >= 3:
				break
	assert_int(non_ex_places.size()).is_greater_equal(3)

	var fixture: Array = items.duplicate(true)
	var non_ex_built: Dictionary = non_ex_places[0]
	var non_ex_dmg: Dictionary = non_ex_places[1]
	var non_ex_unbuilt: Dictionary = non_ex_places[2]
	var non_ex_pid: String = str(non_ex_built.id)
	var non_ex_dmg_pid: String = str(non_ex_dmg.id)
	var non_ex_unbuilt_pid: String = str(non_ex_unbuilt.id)

	fixture.append({
		"place_id": non_ex_pid,
		"continent_id": int(non_ex_built.get("continent_id", -1)),
		"province_id": str(non_ex_built.get("province_id", "")),
		"place_name": str(non_ex_built.get("name", non_ex_pid)),
		"kind": "linh_dien",
		"name": "Spirit Field Terraces",
		"name_key": "gp.kind.linh_dien.name",
		"name_han": "Linh Điền",
		"name_han_key": "gp.kind.linh_dien.name_han",
		"stage": 2,
		"max_stages": 3,
		"refinement": 0,
		"effective_stage": 2,
		"standing_state": "intact",
		"work_phase": "idle",
		"work_mode": "none",
		"seasons_left": 0,
		"unpaid_seasons": 0,
		"holder_id": "",
		"holder_kind": "sect",
		"holder_name": "",
		"is_patron": false,
		"stage_sprite_key": "",
		"has_custom_stage_art": false,
		"far_map_emblem_active": false,
		"show_far_emblem": false,
		"perk_name": "gp.kind.linh_dien.perk_name",
		"perk_desc": "gp.kind.linh_dien.perk_desc",
		"tile": Array(non_ex_built.tile).duplicate(),
		"size_tiles": 0.0,
	})
	fixture.append({
		"place_id": non_ex_dmg_pid,
		"continent_id": int(non_ex_dmg.get("continent_id", -1)),
		"province_id": str(non_ex_dmg.get("province_id", "")),
		"place_name": str(non_ex_dmg.get("name", non_ex_dmg_pid)),
		"kind": "ho_thanh_dai_tran",
		"name": "Warding Wall",
		"name_key": "gp.kind.ho_thanh_dai_tran.name",
		"name_han": "Hộ Thành Đại Trận",
		"name_han_key": "gp.kind.ho_thanh_dai_tran.name_han",
		"stage": 2,
		"max_stages": 4,
		"refinement": 0,
		"effective_stage": 1,
		"standing_state": "damaged",
		"work_phase": "idle",
		"work_mode": "none",
		"seasons_left": 0,
		"unpaid_seasons": 0,
		"holder_id": "",
		"holder_kind": "sect",
		"holder_name": "",
		"is_patron": false,
		"stage_sprite_key": "",
		"has_custom_stage_art": false,
		"far_map_emblem_active": false,
		"show_far_emblem": false,
		"perk_name": "gp.kind.ho_thanh_dai_tran.perk_name",
		"perk_desc": "gp.kind.ho_thanh_dai_tran.perk_desc",
		"tile": Array(non_ex_dmg.tile).duplicate(),
		"size_tiles": 0.0,
	})
	fixture.append({
		"place_id": non_ex_unbuilt_pid,
		"continent_id": int(non_ex_unbuilt.get("continent_id", -1)),
		"province_id": str(non_ex_unbuilt.get("province_id", "")),
		"place_name": str(non_ex_unbuilt.get("name", non_ex_unbuilt_pid)),
		"kind": "linh_mach_cu",
		"name": "Spirit Conduit",
		"name_key": "gp.kind.linh_mach_cu.name",
		"name_han": "Linh Mạch Cừ",
		"name_han_key": "gp.kind.linh_mach_cu.name_han",
		"stage": 0,
		"max_stages": 3,
		"refinement": 0,
		"effective_stage": 0,
		"standing_state": "unbuilt",
		"work_phase": "funding",
		"work_mode": "stage",
		"seasons_left": 0,
		"unpaid_seasons": 0,
		"holder_id": "",
		"holder_kind": "sect",
		"holder_name": "",
		"is_patron": false,
		"stage_sprite_key": "",
		"has_custom_stage_art": false,
		"far_map_emblem_active": false,
		"show_far_emblem": false,
		"perk_name": "gp.kind.linh_mach_cu.perk_name",
		"perk_desc": "gp.kind.linh_mach_cu.perk_desc",
		"tile": Array(non_ex_unbuilt.tile).duplicate(),
		"size_tiles": 0.0,
	})

	# Set building (3s), unpaid (2/4), damaged, and funding states on Year-0 example places.
	var pid12: String = str(_find_by_cid(fixture, 12).place_id)
	var pid47: String = str(_find_by_cid(fixture, 47).place_id)
	var pid34: String = str(_find_by_cid(fixture, 34).place_id)
	var pid33: String = str(_find_by_cid(fixture, 33).place_id)
	for i in fixture.size():
		var d: Dictionary = fixture[i] as Dictionary
		var p_id: String = str(d.get("place_id", ""))
		if p_id == pid12:
			d["work_phase"] = "building"
			d["seasons_left"] = 3
		elif p_id == pid47:
			d["standing_state"] = "unpaid"
			d["unpaid_seasons"] = 2
		elif p_id == pid34:
			d["standing_state"] = "damaged"
			d["stage_sprite_key"] = "hai_de_34_1.png"   # stepped down to stage - 1
		elif p_id == pid33:
			d["work_phase"] = "funding"
		fixture[i] = d

	map_view._set_px(12.0)
	map_view.set_great_projects(fixture)

	# Non-example built place resolves canonical painted diorama miniature (linh_dien_4_2.png) seamlessly via ResourceLoader.
	assert_str(map_view.stage_sprite_key_for(non_ex_pid)).is_equal("linh_dien_4_2.png")
	assert_object(map_view.stage_sprite_texture_for(non_ex_pid)).is_not_null()

	# Non-example damaged Stage 2/4 steps down to canonical stage-1 diorama miniature (ho_thanh_dai_tran_5_1.png).
	assert_str(map_view.stage_sprite_key_for(non_ex_dmg_pid)).is_equal("ho_thanh_dai_tran_5_1.png")
	assert_object(map_view.stage_sprite_texture_for(non_ex_dmg_pid)).is_not_null()

	# Stage 0 / unbuilt reverts cleanly to base place sprite (null stage texture).
	assert_str(map_view.stage_sprite_key_for(non_ex_unbuilt_pid)).is_equal("")
	assert_object(map_view.stage_sprite_texture_for(non_ex_unbuilt_pid)).is_null()

	# Year-0 unpaid keeps built sprite (subtle dimmed modulate); Year-0 damaged renders stepped-down stage-1 sprite.
	assert_object(map_view.stage_sprite_texture_for(pid47)).is_not_null()
	assert_object(map_view.stage_sprite_texture_for(pid34)).is_not_null()

	# ZERO floating white/parchment rectangular pills (Stage X/N, ||!, 3s, hammer/cracked-stone) on the near diorama map!
	for check_pid in [non_ex_pid, non_ex_dmg_pid, non_ex_unbuilt_pid, pid12, pid47, pid34, pid33]:
		assert_object(map_view.near_pill_control(check_pid)).is_null()
	for child in map_view._gp_layer.get_children():
		var c: Control = child as Control
		assert_str(c.name).not_contains("Pill")
		assert_bool(c.visible).is_false()   # far-map woodblock symbols are fully faded out at 12.0 px/tile

	# Place hover tooltips remain enriched with full Stage S/N, Building, Unpaid, and Damaged status.
	var tip_non_ex: Dictionary = map_view.great_project_tooltip_for(non_ex_pid)
	assert_str(str(tip_non_ex.get("fact", ""))).contains("2/3")

	var tip_build: Dictionary = map_view.great_project_tooltip_for(pid12)
	assert_str(" ".join(Array(tip_build.get("lines", [])))).contains("3")

	var tip_unpaid: Dictionary = map_view.great_project_tooltip_for(pid47)
	assert_str(" ".join(Array(tip_unpaid.get("lines", [])))).contains("2/4")

	var tip_damaged: Dictionary = map_view.great_project_tooltip_for(pid34)
	assert_str(" ".join(Array(tip_damaged.get("lines", [])))).is_not_empty()

	# Reduced Motion compliance: 0 active monument tweens & 1-frame camera jump snap.
	map_view.set_accessibility(true, false)
	assert_int(map_view.active_monument_tween_count()).is_equal(0)
	map_view.zoom_fit()
	assert_bool(map_view.jump_to_place(pid12, 12.0)).is_true()
	assert_bool(map_view.is_moving()).is_false()
	assert_bool(map_view.last_jump_was_instant()).is_true()
	assert_float(map_view.tile_scale()).is_greater_equal(11.9)


func test_chronicle_events_locale_switch_live_polite_banner_alerts_audio_and_holder_kind_routing() -> void:
	var ms: Control = _mount_screen(7)
	var items: Array = GameQuery.map_great_projects(ms.session)
	var gp39: Dictionary = _find_by_cid(items, 39)
	var pid39: String = str(gp39.place_id)
	var prov39: String = str(gp39.province_id)

	var all_events: Array = []
	for ev_type in [
		"great_project_founded",
		"great_project_stage",
		"great_project_completed",
		"great_project_refined",
		"great_project_setback",
		"great_project_repaired",
		"great_project_decayed",
	]:
		all_events.append({
			"type": ev_type,
			"text_key": "history." + ev_type,
			"text_params": {
				"place_id": pid39,
				"place_name": str(gp39.place_name),
				"province_id": prov39,
				"kind": "tu_linh_dai_tran",
				"project_name": "Great Gathering Array",
				"holder_kind": "sect",
				"stage": 5,
				"max_stages": 5,
				"refinement": 2,
				"is_patron": true,
			},
		})

	# Render all 7 Chronicle keys cleanly across mid-save locale switch en -> vi -> en (zero raw keys).
	for locale_code in ["en", "vi", "en"]:
		ms.loc_service().set_locale(locale_code)
		for ev in all_events:
			var rendered: String = ms.loc_service().render_chronicle(ev)
			assert_str(rendered).is_not_empty()
			assert_str(rendered).not_contains("history.great_project_")
			assert_str(rendered).not_contains("[MISSING:")
			assert_str(rendered).not_contains("{project_name}")
			assert_str(rendered).not_contains("{place_name}")

	# Ingest events -> verify audio cues, AccessKit LIVE_POLITE, Z1a alert, and 4.5s hover-pausable banner.
	ms.clear_last_gp_sfx_cues()
	ms.ingest_great_project_events(all_events)
	var cues: Array[String] = ms.last_gp_sfx_cues()
	assert_bool(cues.has("sfx_gp_stage_complete")).is_true()
	assert_bool(cues.has("sfx_gp_setback")).is_true()

	assert_int(ms.a11y_live_region().accessibility_live).is_equal(AccessibilityServer.LIVE_POLITE)
	assert_int(ms.gp_banner_label().accessibility_live).is_equal(AccessibilityServer.LIVE_POLITE)
	assert_str(ms.a11y_live_region().text).is_not_empty()

	# Z1a alert contains non-blocking Great Project alerts.
	assert_bool(ms._alert_row.visible).is_true()
	var alert_ids: Array[String] = ms._alert_row.visible_alert_ids()
	var has_gp_alert: bool = alert_ids.any(func(id_s: String): return id_s.begins_with("gp:"))
	assert_bool(has_gp_alert).is_true()

	# 4.5 s hover-pausable news banner pauses on hover and advances when unhovered.
	assert_bool(ms.gp_banner_visible()).is_true()
	ms.set_gp_banner_hovered(true)
	ms.tick_gp_banner(10.0)
	assert_bool(ms.gp_banner_visible()).is_true()
	ms.set_gp_banner_hovered(false)
	ms.tick_gp_banner(4.6)
	# Second queued banner (setback) now visible, then expires after another 4.6s.
	assert_bool(ms.gp_banner_visible()).is_true()
	ms.tick_gp_banner(4.6)
	assert_bool(ms.gp_banner_visible()).is_false()

	# holder_kind == "sect" -> glides camera + opens ProvinceWindow at P3 Works.
	var route_sect: String = ms.jump_to_great_project({
		"place_id": pid39,
		"province_id": prov39,
		"holder_kind": "sect",
	})
	assert_str(route_sect).is_equal("province")
	assert_bool(ms._win.visible).is_true()
	assert_str(ms._win.current_kind()).is_equal("provinces")

	# holder_kind == "player" -> opens AbodeScreen scrolled to Monument (UX B4).
	var route_player: String = ms.jump_to_great_project({
		"place_id": str(GameQuery.player(ms.session).get("home_id", "")),
		"holder_kind": "player",
	})
	assert_str(route_player).is_equal("abode")
	assert_bool(ms._full.visible).is_true()
	assert_bool(ms._full.current() is AbodeScreen).is_true()


func test_places_panel_text_parity_and_cross_story_contract() -> void:
	var ms: Control = _mount_screen(7)
	var items: Array = GameQuery.map_great_projects(ms.session)
	var gp5: Dictionary = _find_by_cid(items, 5)
	var pid5: String = str(gp5.place_id)

	# PlacesPanel exposes each known place's Great Project summary and jump button in text (AC-HUD-GP-06).
	ms._toggle_places(ms._places_button)
	assert_bool(ms._places.visible).is_true()
	var row5: Control = ms._places.row_of(pid5)
	assert_object(row5).is_not_null()
	assert_str(row5.accessibility_name).contains("Stage")
	var jmp5: Button = ms._places.gp_jump_button(pid5)
	assert_object(jmp5).is_not_null()
	assert_str(jmp5.tooltip_text).is_equal("")
	jmp5.pressed.emit()
	assert_bool(ms._win.visible).is_true()
	assert_str(ms._win.current_kind()).is_equal("provinces")

	# Locked Cross-Story Contract with Story 006: abode & provinces view enrichment in MapScreen._read_window.
	var abv: Dictionary = ms._read_window("abode", "")
	assert_bool(abv.has("great_project")).is_true()
	assert_bool(abv["great_project"] is Dictionary).is_true()

	var prov_num: int = _MapScreen._parse_province_num(gp5.get("province_id", ""))
	var pv: Dictionary = ms._read_window("provinces", str(prov_num))
	assert_bool(pv.has("great_projects")).is_true()
	assert_bool(pv.has("great_project_access")).is_true()
	var pv_gps: Array = Array(pv.get("great_projects", []))
	assert_bool(pv_gps.is_empty()).is_false()
	assert_bool(Dictionary(pv.get("great_project_access", {})).has(pid5)).is_true()

	# Pledge SFX hook triggers on successful pledge_great_project completion.
	ms.clear_last_gp_sfx_cues()
	ms._win_action = "pledge_great_project"
	ms._on_window_action_done({"ok": true, "lines": ["Pledged 100 LT."], "events": []})
	assert_bool(ms.last_gp_sfx_cues().has("sfx_gp_pledge")).is_true()

	# open_requested("abode", "", "monument") handoff opens AbodeScreen.
	ms._on_unknown_window("abode", "", "monument")
	assert_bool(ms._full.visible).is_true()
	assert_bool(ms._full.current() is AbodeScreen).is_true()
