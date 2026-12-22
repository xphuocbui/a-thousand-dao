extends DaoTestSuite
## Phase 4 (Lane P4-C — Story S4.3) automated verification for:
## 1. 4 New Grand-Sim v2 Strategic Map Lenses in `MapView` (`sect_realms`, `live_dramas`,
##    `titans_relics`, `legacy_ruins`) via `GameQuery.map_lens_data(s, lens_id)` with
##    `pin_count > 0` on a live world, `reduced_motion` support, click-to-inspect emission,
##    and clean reset back to `terrain`.
## 2. Z4 `[Lenses]` Popover widget (`MapLensesPopover`) rendering all 10 lenses in EN, VI,
##    and `en_PSEUDO`, active burnished-wood highlight, `lens_selected` & `Esc` close,
##    Observer/Mortal 4-pinned helpers, verified disk icon paths, zero `WorldDB` refs,
##    and zero raw Unicode chrome glyphs (`R-1`, `R-2`, `R-3`, `ADR-0006`, `ADR-0010`).

const _MapView := preload("res://src/ui/map/map_view.gd")
const _MapLensesPopover := preload("res://src/ui/hud/map_lenses_popover.gd")
const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")

const BANNED_GLYPHS := ["◆", "◈", "✦", "●", "◇", "★", "▸"]


func _make_loc(locale_code: String) -> Loc:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("l10n_config") if gd != null else {}
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


func _make_live_observer_session(seed_val: int = 4403) -> GameSession:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.new_game_with_world(
		seed_val,
		{
			"start_mode": "observer",
			"playthrough_mode": "continue",
			"tribulation_enabled": false,
		},
		TestFixtures.cached_world(seed_val, gd),
		"observer"
	)
	var db: WorldDB = s.db
	var places_tbl: Dictionary = db.table_view("places")
	var pids: Array[String] = []
	for raw_pid in places_tbl.keys():
		pids.append(str(raw_pid))
	pids.sort()
	assert_true(pids.size() >= 6, "live observer world has >= 6 places")

	var sects_tbl: Dictionary = db.table_view("sects")
	var sids: Array[String] = []
	for raw_sid in sects_tbl.keys():
		sids.append(str(raw_sid))
	sids.sort()
	var sid_a: String = sids[0] if sids.size() >= 1 else "s_tv"
	var sid_b: String = sids[1] if sids.size() >= 2 else sid_a

	# Ensure Great Powers, Permanent Ruins ("ruined" + "scarred_landmark"), and Ancestral Dao Lineage exist.
	var w_led: Dictionary = db.get_record("world", _WorldLedgers.WORLD_ID)
	if w_led.is_empty():
		w_led = {"id": _WorldLedgers.WORLD_ID}
	var gp_d: Dictionary = w_led.get("great_powers", {}) as Dictionary if w_led.get("great_powers") is Dictionary else {}
	var gp_ranked: Array = gp_d.get("ranked", []) as Array if gp_d.get("ranked") is Array else []
	if gp_ranked.is_empty():
		gp_ranked = [
			{"sect_id": sid_a, "rank": 1, "power_score": 4800.0},
			{"sect_id": sid_b, "rank": 2, "power_score": 3200.0},
		]
		gp_d["ranked"] = gp_ranked
		w_led["great_powers"] = gp_d
	var ruins: Array = w_led.get("ruins", []) as Array if w_led.get("ruins") is Array else []
	if ruins.size() < 2:
		ruins.append({
			"id": "ruin_test_1",
			"place_id": pids[2],
			"kind": "sect_fall",
			"status": "ruined",
			"map_active": true,
			"source_sect_id": sid_a,
		})
		ruins.append({
			"id": "ruin_test_2",
			"place_id": pids[3],
			"kind": "mega_battle",
			"status": "scarred_landmark",
			"map_active": true,
		})
		w_led["ruins"] = ruins
	var lineages: Dictionary = (
		w_led.get("dao_lineages", {}) as Dictionary
		if w_led.get("dao_lineages") is Dictionary
		else {}
	)
	if lineages.is_empty():
		lineages["lin_test_1"] = {
			"id": "lin_test_1",
			"name": "Azure Sword Lineage",
			"sect_id": sid_a,
			"renown": 3,
		}
		w_led["dao_lineages"] = lineages
	db.put("world", w_led)

	# Ensure active emergent arc, active war front, and personal milestone exist for live_dramas.
	var arcs_rec: Dictionary = db.get_record("world", "w_npc_arcs")
	if arcs_rec.is_empty():
		arcs_rec = {"id": "w_npc_arcs", "active": [], "actor_claims": {}}
	var active_arcs: Array = arcs_rec.get("active", []) as Array if arcs_rec.get("active") is Array else []
	if active_arcs.is_empty():
		active_arcs.append({
			"arc_id": "arc_lens_test_1",
			"family": "prodigy_rivalry",
			"stage": 4,
			"place_id": pids[1],
			"roles": {},
			"title": "Peak Duel Climax",
		})
		arcs_rec["active"] = active_arcs
		db.put("world", arcs_rec)

	var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	if wars_rec.is_empty():
		wars_rec = {"id": SectPolitics.WARS, "wars": []}
	var wars_arr: Array = wars_rec.get("wars", []) as Array if wars_rec.get("wars") is Array else []
	if wars_arr.is_empty() and sid_a != sid_b:
		wars_arr.append({
			"id": "war_lens_test_1",
			"a": sid_a,
			"d": sid_b,
			"status": "active",
			"ended": false,
			"ws": 18,
			"seasons": 3,
		})
		wars_rec["wars"] = wars_arr
		db.put("world", wars_rec)

	# Ensure at least one Soul Formation titan, one Nascent Soul titan, and one unowned map relic lure exist.
	db.put("people", {
		"id": "npc_lens_ht_titan",
		"name": "Thanh Hư Lão Tổ",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 4,
		"stage": 1,
		"age": 620.0,
		"sect_id": sid_a,
		"location_id": pids[0],
		"agent": {
			"milestone": {
				"kind": "forge_signature_art_or_relic",
				"started_season": s.season_index(),
				"resolve_season": s.season_index() + 3,
				"place_id": pids[4],
			}
		},
	})
	db.put("people", {
		"id": "npc_lens_na_titan",
		"name": "Huyền Minh Chân Quân",
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 3,
		"stage": 2,
		"age": 310.0,
		"sect_id": sid_b,
		"location_id": pids[5],
	})
	db.put("items", {
		"id": "it_lens_lure_1",
		"kind": "artifact",
		"name": "Thiên Cơ Cổ Ấn",
		"named": "thien_co_co_an",
		"rarity": 6,
		"owner_id": "",
		"place_id": pids[4],
		"divine_touched": true,
	})
	s.state_revision += 1
	QueryGrandSim.clear_caches(s)
	return s


func _make_map_view_for_session(s: GameSession) -> MapView:
	var gd: GameData = game_data()
	var mv: MapView = auto_free(_MapView.new())
	mv.size = Vector2(1280.0, 720.0)
	mv.loc = _make_loc("en")
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var places_list: Array = []
	var places_tbl: Dictionary = s.db.table_view("places")
	var pids: Array[String] = []
	for raw_pid in places_tbl.keys():
		pids.append(str(raw_pid))
	pids.sort()
	var idx: int = 0
	for pid in pids:
		var p: Dictionary = places_tbl[pid] as Dictionary
		var t_raw: Variant = p.get("tile", null)
		var tile_v := Vector2i((idx * 7 + 5) % maxi(4, grid.width - 4) + 2, ((idx * 11 + 5) % maxi(4, grid.height - 4)) + 2)
		if t_raw is Array and (t_raw as Array).size() >= 2:
			tile_v = Vector2i(int((t_raw as Array)[0]), int((t_raw as Array)[1]))
		elif t_raw is Vector2i:
			tile_v = t_raw as Vector2i
		places_list.append({
			"id": pid,
			"name": str(p.get("name", pid)),
			"tile": tile_v,
			"kind": str(p.get("kind", "town")),
			"rec": p.duplicate(true),
		})
		idx += 1
	var gb_cfg: Dictionary = gd.file("ui_hud").get("greybox", {})
	var lite_cfg := {
		"biome_colours": gb_cfg.get("biome_colours", {}),
		"map_zoom": gb_cfg.get("map_zoom", {}),
		"provinces_file": gb_cfg.get("provinces_file", ""),
		"province_ids_file": gb_cfg.get("province_ids_file", ""),
	}
	mv.setup(grid, lite_cfg, 4.0)
	mv.set_state(places_list, Vector2i(10, 10), pids[0], "")
	add_child(mv)
	return mv


func test_map_view_accepts_all_four_grand_sim_lenses_respects_reduced_motion_and_clears_to_terrain() -> void:
	var s: GameSession = _make_live_observer_session(4403)
	var mv: MapView = _make_map_view_for_session(s)

	assert_eq(_MapView.OBSERVER_DEFAULT_LENS, "sect_realms", "Observer Mode default lens is sect_realms")

	# 1. All 4 Grand-Sim v2 lenses load cleanly from GameQuery.map_lens_data with pin_count > 0.
	for lid in ["sect_realms", "live_dramas", "titans_relics", "legacy_ruins"]:
		var dto: Dictionary = GameQuery.map_lens_data(s, lid)
		assert_eq(str(dto.get("lens_id", "")), lid, "DTO lens_id matches %s" % lid)
		mv.set_strategic_lens_data(lid, dto)
		assert_eq(mv.get_active_strategic_lens(), lid, "active strategic lens reports %s" % lid)
		assert_true(_MapView.is_strategic_lens(lid), "%s recognized as strategic lens" % lid)
		assert_true(
			mv.get_strategic_lens_pin_count() > 0,
			"%s renders pin_count > 0 on a live world (got %d)" % [lid, mv.get_strategic_lens_pin_count()]
		)
		if lid == "sect_realms":
			assert_true(mv.province_mode_on(), "sect_realms bakes political tint texture")
		if lid == "legacy_ruins":
			var pins: Array[Dictionary] = mv.get_strategic_lens_pins()
			var saw_ruined: bool = false
			var saw_scarred: bool = false
			var saw_lineage: bool = false
			for pin in pins:
				if str(pin.get("pin_kind", "")) == "lineage_seat":
					saw_lineage = true
				elif str(pin.get("status", "")) == "scarred_landmark":
					saw_scarred = true
				elif str(pin.get("pin_kind", "")) == "ruin":
					saw_ruined = true
			assert_true(saw_ruined, "legacy_ruins tracks permanent ruined pins")
			assert_true(saw_scarred, "legacy_ruins distinguishes scarred_landmark pins")
			assert_true(saw_lineage, "legacy_ruins tracks ancestral lineage_seat pins")

	# 2. Reduced Motion disables pulsing rings on live_dramas without clearing pins.
	var drama_dto: Dictionary = GameQuery.map_lens_data(s, "live_dramas")
	mv.set_accessibility(false, false)
	mv.set_strategic_lens_data("live_dramas", drama_dto)
	var drama_pins_before: int = mv.get_strategic_lens_pin_count()
	assert_true(drama_pins_before > 0, "live_dramas has active hotspot pins")
	assert_true(mv.is_strategic_lens_pulsing(), "live_dramas pulses when reduced_motion is false")
	mv.set_accessibility(true, false)
	assert_false(mv.is_strategic_lens_pulsing(), "live_dramas becomes strictly static when reduced_motion is true")
	assert_eq(mv.get_strategic_lens_pin_count(), drama_pins_before, "reduced_motion preserves all pins")

	# 3. Click-to-inspect emits strategic_lens_pin_clicked when clicking a rendered pin.
	var clicked_payload: Array = []
	mv.strategic_lens_pin_clicked.connect(
		func(lid_c: String, pid_c: String, pkind_c: String, ref_c: String, pin_c: Dictionary) -> void:
			clicked_payload.append({
				"lens_id": lid_c,
				"place_id": pid_c,
				"pin_kind": pkind_c,
				"ref_id": ref_c,
				"pin": pin_c,
			})
	)
	var drama_pins: Array[Dictionary] = mv.get_strategic_lens_pins()
	var target_pin: Dictionary = {}
	for dp in drama_pins:
		if bool(dp.get("has_tile", false)):
			target_pin = dp
			break
	assert_false(target_pin.is_empty(), "live_dramas has a clickable pin with a valid tile")
	var click_local: Vector2 = mv.tile_to_local(target_pin["tile"] as Vector2i)
	var press_ev := InputEventMouseButton.new()
	press_ev.button_index = MOUSE_BUTTON_LEFT
	press_ev.pressed = true
	press_ev.position = click_local
	mv._gui_input(press_ev)
	var rel_ev := InputEventMouseButton.new()
	rel_ev.button_index = MOUSE_BUTTON_LEFT
	rel_ev.pressed = false
	rel_ev.position = click_local
	mv._gui_input(rel_ev)
	assert_eq(clicked_payload.size(), 1, "clicking a live_dramas pin emits strategic_lens_pin_clicked once")
	assert_eq(str(clicked_payload[0]["lens_id"]), "live_dramas", "clicked signal reports live_dramas")
	assert_eq(str(clicked_payload[0]["place_id"]), str(target_pin["place_id"]), "clicked signal reports target place_id")

	# 4. Switching back to terrain clears pins, tint, and pulse cleanly.
	mv.set_strategic_lens_data("terrain", {})
	assert_eq(mv.get_active_strategic_lens(), "terrain", "terrain resets active strategic lens to terrain")
	assert_eq(mv.province_mode(), "", "terrain resets MapView.province_mode() to empty string")
	assert_eq(mv.get_strategic_lens_pin_count(), 0, "terrain clears all cached strategic lens pins")
	assert_false(mv.province_mode_on(), "terrain clears province tint texture")
	assert_false(mv.is_strategic_lens_pulsing(), "terrain disables lens pulsing")

	remove_child(mv)
	s.shutdown()


func test_map_lenses_popover_renders_ten_lenses_in_en_vi_pseudo_and_handles_selection_and_esc() -> void:
	var pop: PanelContainer = auto_free(_MapLensesPopover.new())
	add_child(pop)

	# 1. Verify pinned lens helpers (4 pinned in Observer & Mortal -> Z4 <= 480 px at 720p).
	var obs_pinned: Array[String] = _MapLensesPopover.get_pinned_lenses(true)
	assert_eq(obs_pinned, ["sect_realms", "live_dramas", "titans_relics", "terrain"], "Observer pins exact 4 lenses")
	var mortal_pinned: Array[String] = _MapLensesPopover.get_pinned_lenses(false)
	assert_eq(mortal_pinned, ["terrain", "development", "goods", "diplomatic_war"], "Mortal pins exact 4 lenses")
	assert_eq(_MapLensesPopover.get_popover_only_lenses(true).size(), 6, "Observer popover holds remaining 6 lenses")
	assert_eq(pop.get_lens_count(), 10, "Popover renders all 10 strategic map lenses")

	# 2. Verify Shift+1..0 hotkey mapping covers all 10 lenses cleanly.
	var expected_hk := [
		[KEY_1, "sect_realms"],
		[KEY_2, "live_dramas"],
		[KEY_3, "titans_relics"],
		[KEY_4, "terrain"],
		[KEY_5, "legacy_ruins"],
		[KEY_6, "development"],
		[KEY_7, "goods"],
		[KEY_8, "diplomatic_war"],
		[KEY_9, "market_auctions"],
		[KEY_0, "qi_danger"],
	]
	for pair in expected_hk:
		assert_eq(
			_MapLensesPopover.lens_for_shift_keycode(int(pair[0]) as Key),
			str(pair[1]),
			"Shift hotkey maps cleanly to %s" % str(pair[1])
		)

	# 3. Verify EN, VI, and en_PSEUDO rendering across all 10 lenses (zero [MISSING:]).
	var loc_en: Loc = _make_loc("en")
	pop.set_loc(loc_en)
	var en_names: Dictionary = {}
	for lid in _MapLensesPopover.get_all_lens_ids():
		var lbl: String = pop.get_lens_label(lid)
		assert_false(lbl.is_empty(), "EN label non-empty for %s" % lid)
		assert_false(lbl.contains("[MISSING:"), "EN label has no missing sentinel for %s" % lid)
		en_names[lid] = lbl

	var loc_vi: Loc = _make_loc("vi")
	pop.set_loc(loc_vi)
	for lid in _MapLensesPopover.get_all_lens_ids():
		var vi_lbl: String = pop.get_lens_label(lid)
		assert_false(vi_lbl.is_empty(), "VI label non-empty for %s" % lid)
		assert_false(vi_lbl.contains("[MISSING:"), "VI label has no missing sentinel for %s" % lid)
		assert_true(vi_lbl != str(en_names[lid]), "VI label differs from EN label for %s (%s vs %s)" % [lid, vi_lbl, en_names[lid]])

	var loc_pseudo: Loc = _make_loc(Loc.PSEUDO_LOCALE)
	pop.set_loc(loc_pseudo)
	for lid in _MapLensesPopover.get_all_lens_ids():
		var ps_lbl: String = pop.get_lens_label(lid)
		assert_true(ps_lbl.begins_with("««") and ps_lbl.ends_with("»»"), "en_PSEUDO wraps %s label: %s" % [lid, ps_lbl])
		assert_false(ps_lbl.contains("[MISSING:"), "en_PSEUDO label has no missing sentinel for %s" % lid)

	# 4. Active highlight uses burnished-wood fill & gilt border (`R-3`).
	pop.set_loc(loc_en)
	pop.set_active_lens("titans_relics")
	assert_eq(pop.get_active_lens(), "titans_relics", "active lens updates to titans_relics")
	var active_btn: Button = pop.get_lens_button("titans_relics")
	var inactive_btn: Button = pop.get_lens_button("terrain")
	assert_true(active_btn != null and active_btn.button_pressed, "active lens button is pressed")
	assert_true(inactive_btn != null and not inactive_btn.button_pressed, "inactive lens button is unpressed")
	var active_sb: StyleBoxFlat = active_btn.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(active_sb != null, "active lens button has StyleBoxFlat override")
	assert_true(active_sb.bg_color.is_equal_approx(_MapLensesPopover.BURNISHED_ACTIVE), "active lens uses burnished wood fill")
	assert_true(active_sb.border_color.is_equal_approx(_MapLensesPopover.GILT_HIGHLIGHT), "active lens uses gilt border")

	# 5. Clicking a lens emits lens_selected and closes popover cleanly.
	var selected_log: Array[String] = []
	var closed_count: Array[int] = [0]
	pop.lens_selected.connect(func(lid_s: String) -> void: selected_log.append(lid_s))
	pop.closed.connect(func() -> void: closed_count[0] += 1)

	pop.open_popover(Rect2(500.0, 650.0, 64.0, 40.0), Vector2(1280.0, 720.0))
	assert_true(pop.visible, "open_popover makes popover visible")
	assert_true(pop.position.x >= 16.0 and pop.position.y >= 16.0, "popover clamps inside 720p left/top edge margins")
	assert_true(
		pop.position.x + pop.size.x <= 1280.0 - 16.0 + 0.5 and pop.position.y + pop.size.y <= 720.0 - 16.0 + 0.5,
		"popover clamps inside 720p right/bottom edge margins (pos=%s size=%s)" % [str(pop.position), str(pop.size)]
	)

	var legacy_btn: Button = pop.get_lens_button("legacy_ruins")
	legacy_btn.pressed.emit()
	assert_eq(selected_log, ["legacy_ruins"], "clicking legacy_ruins emits lens_selected('legacy_ruins')")
	assert_false(pop.visible, "selecting a lens closes the popover cleanly")
	assert_eq(closed_count[0], 1, "closed signal emitted once on selection")

	# 6. Esc key closes an open popover cleanly without emitting lens_selected.
	pop.open_popover(Rect2(500.0, 650.0, 64.0, 40.0), Vector2(1280.0, 720.0))
	assert_true(pop.visible, "popover re-opens cleanly")
	var esc_ev := InputEventKey.new()
	esc_ev.physical_keycode = KEY_ESCAPE
	esc_ev.keycode = KEY_ESCAPE
	esc_ev.pressed = true
	assert_true(pop.handle_key_event(esc_ev), "Esc key is consumed while popover is visible")
	assert_false(pop.visible, "Esc closes the popover cleanly")
	assert_eq(selected_log.size(), 1, "Esc does not emit lens_selected")
	assert_eq(closed_count[0], 2, "closed signal emitted on Esc close")

	remove_child(pop)


func test_verified_icons_on_disk_l10n_symmetry_and_zero_banned_glyphs_or_worlddb() -> void:
	# 1. Every icon referenced by MapLensesPopover and MapView Grand-Sim lenses exists on disk.
	var icon_paths: Array[String] = [
		_MapLensesPopover.ICON_POPOVER_BTN,
		_MapView._GSL_ICON_GREAT_POWER_1,
		_MapView._GSL_ICON_GREAT_POWER_2,
		_MapView._GSL_ICON_GREAT_POWER_3,
		_MapView._GSL_ICON_GREAT_POWER,
		_MapView._GSL_ICON_SECT_SEAT,
		_MapView._GSL_ICON_ARC,
		_MapView._GSL_ICON_ARC_CLIMAX,
		_MapView._GSL_ICON_WAR,
		_MapView._GSL_ICON_MILESTONE,
		_MapView._GSL_ICON_HT_TITAN,
		_MapView._GSL_ICON_NA_TITAN,
		_MapView._GSL_ICON_RELIC,
		_MapView._GSL_ICON_RUIN,
		_MapView._GSL_ICON_SCARRED,
		_MapView._GSL_ICON_LINEAGE,
	]
	for spec in _MapLensesPopover.get_all_lens_specs():
		icon_paths.append(str(spec["icon"]))
	for p in icon_paths:
		assert_true(FileAccess.file_exists(p), "verified icon texture exists on disk: %s" % p)

	# 2. Zero WorldDB references & zero raw Unicode chrome glyphs in MapLensesPopover.
	var pop_src: String = FileAccess.get_file_as_string("res://src/ui/hud/map_lenses_popover.gd")
	assert_false(pop_src.contains("WorldDB"), "map_lenses_popover.gd has zero WorldDB references")
	for g in BANNED_GLYPHS:
		assert_false(pop_src.contains(g), "map_lenses_popover.gd has zero raw Unicode glyph '%s'" % g)

	var mv_src: String = FileAccess.get_file_as_string("res://src/ui/map/map_view.gd")
	assert_false(mv_src.contains("WorldDB"), "map_view.gd has zero WorldDB references")

	# 3. 100% EN/VI symmetry & zero banned Unicode glyphs in assets/data/l10n/{en,vi}/map_lenses_v2.json.
	var en_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/en/map_lenses_v2.json")
	var vi_raw: String = FileAccess.get_file_as_string("res://assets/data/l10n/vi/map_lenses_v2.json")
	for g in BANNED_GLYPHS:
		assert_false(en_raw.contains(g), "en/map_lenses_v2.json has zero raw Unicode glyph '%s'" % g)
		assert_false(vi_raw.contains(g), "vi/map_lenses_v2.json has zero raw Unicode glyph '%s'" % g)

	var en_doc: Dictionary = JSON.parse_string(en_raw) as Dictionary
	var vi_doc: Dictionary = JSON.parse_string(vi_raw) as Dictionary
	var en_recs: Dictionary = en_doc.get("records", {}) as Dictionary
	var vi_recs: Dictionary = vi_doc.get("records", {}) as Dictionary
	var en_keys: Array = en_recs.keys()
	var vi_keys: Array = vi_recs.keys()
	en_keys.sort()
	vi_keys.sort()
	assert_eq(en_keys, vi_keys, "EN and VI map_lenses_v2.json record keys are 100% symmetric")
	for rk in en_keys:
		var ef: Array = (en_recs[rk] as Dictionary).keys()
		var vf: Array = (vi_recs[rk] as Dictionary).keys()
		ef.sort()
		vf.sort()
		assert_eq(ef, vf, "EN and VI fields match for record '%s'" % str(rk))

	# 4. Zero "Soul Formation" terminology drift in map_lenses_v2.json and all 12 legend keys present.
	assert_false(en_raw.contains("Soul Formation"), "en/map_lenses_v2.json uses Deity Transformation, never Soul Formation")
	assert_false(vi_raw.contains("Soul Formation"), "vi/map_lenses_v2.json never contains Soul Formation")
	var req_legend_keys := [
		"ui.map_lens.legend.active_arc",
		"ui.map_lens.legend.active_milestone",
		"ui.map_lens.legend.duel_hotspot",
		"ui.map_lens.legend.soul_formation_titan",
		"ui.map_lens.legend.nascent_soul",
		"ui.map_lens.legend.legendary_relic",
		"ui.map_lens.legend.relic_lure",
		"ui.map_lens.legend.permanent_ruin",
		"ui.map_lens.legend.scarred_landmark",
		"ui.map_lens.legend.lineage_seat",
		"ui.map_lens.legend.great_power",
		"ui.map_lens.legend.sect_territory",
	]
	for lk in req_legend_keys:
		assert_true(en_recs.has(lk), "EN map_lenses_v2.json contains %s" % lk)
		assert_true(vi_recs.has(lk), "VI map_lenses_v2.json contains %s" % lk)


func test_canonical_shared_palette_and_colourblind_relic_variants_in_map_view() -> void:
	var mv: MapView = auto_free(_MapView.new())
	var checks := [
		[_MapView.MODE_LIVE_DRAMAS, "arc", "", "#7B3FA0", "#CC79A7"],
		[_MapView.MODE_LIVE_DRAMAS, "war", "", "#C42B23", "#D55E00"],
		[_MapView.MODE_LIVE_DRAMAS, "milestone", "", "#1D6FA5", "#0072B2"],
		[_MapView.MODE_LIVE_DRAMAS, "duel_hotspot", "", "#D48A1E", "#E69F00"],
		[_MapView.MODE_TITANS_RELICS, "ht_titan", "", "#C4451C", "#B8142A"],
		[_MapView.MODE_TITANS_RELICS, "na_titan", "", "#6E4898", "#642CA9"],
		[_MapView.MODE_TITANS_RELICS, "relic", "", "#D4A017", "#F2D600"],
		[_MapView.MODE_TITANS_RELICS, "relic_lure", "", "#0096A6", "#56B4E9"],
		[_MapView.MODE_LEGACY_RUINS, "ruin", "ruined", "#84191B", "#D55E00"],
		[_MapView.MODE_LEGACY_RUINS, "ruin", "scarred_landmark", "#8E6B3E", "#F0E442"],
		[_MapView.MODE_LEGACY_RUINS, "lineage_seat", "", "#247BA0", "#56B4E9"],
	]
	for row in checks:
		var lens_id: String = str(row[0])
		var pk: String = str(row[1])
		var st_s: String = str(row[2])
		var exp_norm := Color(str(row[3]))
		var exp_cb := Color(str(row[4]))
		var spec_n: Dictionary = mv._gsl_pin_visual_spec(lens_id, pk, st_s, exp_norm, 0.85, "Test", 1, false)
		var spec_c: Dictionary = mv._gsl_pin_visual_spec(lens_id, pk, st_s, exp_cb, 0.85, "Test", 1, true)
		var rn: Color = spec_n["ring"] as Color
		var rc: Color = spec_c["ring"] as Color
		assert_true(
			is_equal_approx(rn.r, exp_norm.r) and is_equal_approx(rn.g, exp_norm.g) and is_equal_approx(rn.b, exp_norm.b),
			"%s/%s normal ring matches %s (got #%s)" % [lens_id, pk, str(row[3]), rn.to_html(false)]
		)
		assert_true(
			is_equal_approx(rc.r, exp_cb.r) and is_equal_approx(rc.g, exp_cb.g) and is_equal_approx(rc.b, exp_cb.b),
			"%s/%s colorblind ring matches %s (got #%s)" % [lens_id, pk, str(row[4]), rc.to_html(false)]
		)

	# Verify MapLensesPopover fallback titans_relics swatches match the exact 4-way palette (normal + CB).
	var pop: Control = auto_free(_MapLensesPopover.new())
	pop.setup(_make_loc("en"))
	for cb_flag in [false, true]:
		pop.set_colourblind(cb_flag)
		var exp_pal: Dictionary = _MapView.titans_relics_palette(cb_flag)
		var sws: Array[Dictionary] = pop._default_swatches_for("titans_relics")
		assert_eq(sws.size(), 4, "popover titans_relics fallback exposes all 4 entries (cb=%s)" % str(cb_flag))
		for sw in sws:
			var eid: String = str(sw.get("id", ""))
			assert_true(exp_pal.has(eid), "popover titans_relics swatch id '%s' is canonical" % eid)
			assert_true(
				(sw["color"] as Color).is_equal_approx(exp_pal[eid] as Color),
				"popover titans_relics '%s' colour matches canonical palette (cb=%s)" % [eid, str(cb_flag)]
			)

	# Verify QueryGrandSim emits distinct pin_kind == "relic_lure" with exact color_hex/tint for dropped lures.
	var s: GameSession = _make_live_observer_session(4415)
	s.enable_sandbox_mode()
	var places_list: Array = GameQuery.known_places(s)
	assert_false(places_list.is_empty(), "live session has known places")
	var lure_pl: String = str((places_list[0] as Dictionary).get("id", ""))
	var drop_r: Dictionary = s.god_mode_op("drop_relic_lure", {"place_id": lure_pl, "tier": 2, "element": "kim"})
	assert_true(bool(drop_r.get("ok", false)), "drop_relic_lure succeeded")
	var dto_norm: Dictionary = GameQuery.map_lens_data(s, "titans_relics", {"colorblind": false})
	var dto_cb: Dictionary = GameQuery.map_lens_data(s, "titans_relics", {"colorblind": true})
	var found_lure_norm: bool = false
	for raw_p in (dto_norm.get("places", {}) as Dictionary).values():
		var pd: Dictionary = raw_p as Dictionary
		if str(pd.get("pin_kind", "")) == "relic_lure":
			found_lure_norm = true
			assert_eq(str(pd.get("color_hex", "")), "#0096A6", "relic_lure normal color_hex == #0096A6")
			assert_true((pd["tint"] as Color).is_equal_approx(Color("#0096A6")), "relic_lure normal tint == #0096A6")
	assert_true(found_lure_norm, "QueryGrandSim emits distinct pin_kind == 'relic_lure' for dropped Relic Lure")
	var found_lure_cb: bool = false
	for raw_pc in (dto_cb.get("places", {}) as Dictionary).values():
		var pdc: Dictionary = raw_pc as Dictionary
		if str(pdc.get("pin_kind", "")) == "relic_lure":
			found_lure_cb = true
			assert_eq(str(pdc.get("color_hex", "")), "#56B4E9", "relic_lure CB color_hex == #56B4E9")
			assert_true((pdc["tint"] as Color).is_equal_approx(Color("#56B4E9")), "relic_lure CB tint == #56B4E9")
	assert_true(found_lure_cb, "QueryGrandSim emits distinct colour-blind 'relic_lure' pin")


func test_titans_relics_pin_clustering_reduces_129_pins_prioritizes_tiers_and_builds_cluster_tooltip() -> void:
	var gd: GameData = game_data()
	var mv: MapView = auto_free(_MapView.new())
	mv.size = Vector2(1280.0, 720.0)
	mv.loc = _make_loc("en")
	var grid: ContinentGrid = ContinentGrid.from_continent(gd)
	var gb_cfg: Dictionary = gd.file("ui_hud").get("greybox", {})
	mv.setup(grid, {
		"biome_colours": gb_cfg.get("biome_colours", {}),
		"map_zoom": gb_cfg.get("map_zoom", {}),
		"provinces_file": "",
		"province_ids_file": "",
	}, 4.0)
	add_child(mv)

	# Synthesize 129 overlapping titans & relics distributed across the 540x360 continent
	var places_dto: Dictionary = {}
	for i in 129:
		var tx: int = 30 + (i % 13) * 37 + (i % 3) * 4
		var ty: int = 30 + int(i / 13) * 30 + (i % 5) * 3
		var pk: String = "na_titan"
		var sc: float = 0.75
		var lbl: String = "Nascent Elder %d" % i
		if i == 0:
			pk = "ht_titan"
			sc = 1.0
			lbl = "Deity Patriarch Alpha"
		elif i == 1:
			# Place right next to HT titan #0 to verify HT > Legendary Relic > Relic Lure > Nascent Soul
			tx = 32
			ty = 32
			pk = "legendary_relic"
			sc = 0.70
			lbl = "Celestial Blade"
		elif i == 2:
			tx = 34
			ty = 31
			pk = "relic_lure"
			sc = 0.90
			lbl = "Ancient Seal Lure"
		elif i == 3:
			tx = 33
			ty = 34
			pk = "na_titan"
			sc = 0.75
			lbl = "Nearby Nascent Elder"
		elif i % 17 == 0:
			pk = "legendary_relic"
			sc = 0.70
			lbl = "Relic %d" % i
		elif i % 11 == 0:
			pk = "relic_lure"
			sc = 0.90
			lbl = "Lure %d" % i
		places_dto["pl_syn_%03d" % i] = {
			"tint": "#D48A1E" if pk == "ht_titan" else "#6E4898",
			"score": sc,
			"pin_kind": pk,
			"ref_id": "ref_%d" % i,
			"label": lbl,
			"count": 1,
			"tile": [tx, ty],
		}

	mv.set_strategic_lens_data("titans_relics", {"lens_id": "titans_relics", "places": places_dto})
	var clustered: Array[Dictionary] = mv.get_strategic_lens_pins()
	assert_true(
		clustered.size() >= 12 and clustered.size() <= 55,
		"129 overlapping titans_relics pins cluster cleanly into <= 55 markers (got %d)" % clustered.size()
	)

	# Verify priority order: Deity Transformation rep wins over adjacent Legendary Relic / Relic Lure / Nascent Soul
	var ht_cluster: Dictionary = {}
	for cp in clustered:
		if str(cp.get("pin_kind", "")) == "ht_titan":
			ht_cluster = cp
			break
	assert_false(ht_cluster.is_empty(), "Deity Transformation pin preserved as top-priority cluster representative")
	assert_eq(str(ht_cluster.get("label", "")), "Deity Patriarch Alpha")
	assert_true(int(ht_cluster.get("cluster_size", 1)) >= 4, "adjacent pins merged into HT cluster (got %d)" % int(ht_cluster.get("cluster_size", 1)))
	assert_true(str(ht_cluster.get("badge", "")).begins_with("+"), "clustered pin displays +N badge (got '%s')" % str(ht_cluster.get("badge", "")))

	# Verify hover tooltip lists clustered members
	var tip: Dictionary = mv._lens_pin_hover_tooltip(ht_cluster)
	var tip_joined: String = "\n".join(Array(tip.get("lines", [])))
	assert_true(tip_joined.contains("Celestial Blade"), "cluster hover tooltip lists merged Legendary Relic")
	assert_true(tip_joined.contains("Ancient Seal Lure"), "cluster hover tooltip lists merged Relic Lure")
	assert_true(tip_joined.contains("+"), "cluster hover tooltip includes cluster summary")

	# Verify cluster priority ordering directly: HT > Relic Lure > Nascent Soul > Legendary Relic
	var p_ht: int = _MapView._gsl_pin_cluster_priority("titans_relics", "ht_titan", "", 1.0)
	var p_lure: int = _MapView._gsl_pin_cluster_priority("titans_relics", "relic_lure", "", 0.90)
	var p_na: int = _MapView._gsl_pin_cluster_priority("titans_relics", "na_titan", "", 0.75)
	var p_leg: int = _MapView._gsl_pin_cluster_priority("titans_relics", "legendary_relic", "", 0.65)
	assert_true(
		p_ht > p_lure and p_lure > p_na and p_na > p_leg,
		"cluster priority strictly HT > Relic Lure > Nascent Soul > Legendary Relic"
	)

	remove_child(mv)


func test_sect_realms_assigns_distinct_cartographic_colours_to_neighbouring_great_powers() -> void:
	var s: GameSession = _make_live_observer_session(4409)
	var mv: MapView = _make_map_view_for_session(s)

	# Synthesize 4 adjacent neighbouring Great Powers placed close together so graph-colouring runs
	var dto := {
		"lens_id": "sect_realms",
		"places": {
			"pl_gp_1": {"tint": "#4A6B3E", "score": 1.0, "pin_kind": "great_power", "ref_id": "s_thien_xu", "label": "#1 Thiên Xu", "count": 1, "tile": [60, 60]},
			"pl_gp_2": {"tint": "#3E6B4F", "score": 0.85, "pin_kind": "great_power", "ref_id": "s_thinh_vu", "label": "#2 Thính Vũ", "count": 1, "tile": [74, 60]},
			"pl_gp_3": {"tint": "#007B5F", "score": 0.70, "pin_kind": "great_power", "ref_id": "s_bach_thao", "label": "#3 Bách Thảo", "count": 1, "tile": [60, 74]},
			"pl_gp_4": {"tint": "#6B5A32", "score": 0.55, "pin_kind": "great_power", "ref_id": "s_thuy_vi", "label": "#4 Thúy Vi", "count": 1, "tile": [74, 74]},
		},
		"legend": [
			{"id": "s_thien_xu", "label": "#1 Thiên Xu", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "s_thinh_vu", "label": "#2 Thính Vũ", "color": Color("#3E6B4F"), "cb_color": Color("#3E6B4F")},
			{"id": "s_bach_thao", "label": "#3 Bách Thảo", "color": Color("#007B5F"), "cb_color": Color("#007B5F")},
			{"id": "s_thuy_vi", "label": "#4 Thúy Vi", "color": Color("#6B5A32"), "cb_color": Color("#6B5A32")},
		],
	}
	mv.set_strategic_lens_data("sect_realms", dto)
	var cols: Dictionary = mv.get_sect_realm_colours()
	assert_eq(cols.size(), 4, "all 4 neighbouring Great Powers receive graph-coloured territory hues")

	var sids := ["s_thien_xu", "s_thinh_vu", "s_bach_thao", "s_thuy_vi"]
	for i in sids.size():
		for j in range(i + 1, sids.size()):
			var ca: Color = cols[sids[i]] as Color
			var cb: Color = cols[sids[j]] as Color
			var dh_raw: float = absf(ca.h - cb.h)
			var dh: float = minf(dh_raw, 1.0 - dh_raw)
			assert_false(ca.is_equal_approx(cb), "neighbouring sects %s and %s have distinct colours" % [sids[i], sids[j]])
			assert_true(
				dh >= 0.08,
				"neighbouring sects %s (#%s) and %s (#%s) have well-separated hues (dh=%.3f)"
				% [sids[i], ca.to_html(false), sids[j], cb.to_html(false), dh]
			)

	# Verify legend swatches synced with resolved graph-coloured territory palette
	var leg: Array = mv.get_strategic_lens_legend()
	for le in leg:
		var ld: Dictionary = le as Dictionary
		var lid: String = str(ld.get("id", ""))
		if cols.has(lid):
			assert_true((ld["color"] as Color).is_equal_approx(cols[lid] as Color), "legend swatch for %s matches map territory colour" % lid)

	remove_child(mv)
	s.shutdown()


func test_sect_realms_reserves_strictly_unique_colours_for_all_9_named_realms_normal_and_cb() -> void:
	for cb_on in [false, true]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(200, 200)
		mv.set_accessibility(false, cb_on)
		add_child(mv)
		var places_d := {}
		var legend_arr := []
		for i in range(1, 10):
			var sid: String = "s_realm_%d" % i
			var pk: String = "great_power" if i <= 6 else "sect_seat"
			var lbl: String = ("#%d Realm %d" % [i, i]) if i <= 6 else ("Outer Sect %d" % i)
			places_d["pl_r_%d" % i] = {
				"tint": "#4A6B3E",
				"score": maxf(0.1, float(10 - i) / 9.0),
				"pin_kind": pk,
				"ref_id": sid,
				"label": lbl,
				"count": 1,
				"tile": [20 + ((i - 1) % 3) * 65, 20 + int((i - 1) / 3) * 65],
			}
			legend_arr.append({
				"id": sid,
				"label": lbl,
				"pin_kind": pk,
				"color": Color("#4A6B3E"),
				"cb_color": Color("#4A6B3E"),
			})
		mv.set_strategic_lens_data("sect_realms", {"lens_id": "sect_realms", "places": places_d, "legend": legend_arr})
		var cols: Dictionary = mv.get_sect_realm_colours()
		var hex_set: Dictionary = {}
		for i in range(1, 10):
			var sid: String = "s_realm_%d" % i
			assert_true(cols.has(sid), "realm %s coloured (cb=%s)" % [sid, str(cb_on)])
			hex_set[(cols[sid] as Color).to_html(false).to_upper()] = true
		assert_eq(hex_set.size(), 9, "all 9 named realms receive 9 strictly unique colours (cb=%s)" % str(cb_on))
		remove_child(mv)


static func _srgb_to_lin_c(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


static func _cvd_lab(c: Color, is_prot: bool) -> Vector3:
	var lr: float = _srgb_to_lin_c(c.r)
	var lg: float = _srgb_to_lin_c(c.g)
	var lb: float = _srgb_to_lin_c(c.b)
	var sr: float
	var sg: float
	var sb: float
	if is_prot:
		sr = clampf(0.152286 * lr + 1.052583 * lg - 0.204868 * lb, 0.0, 1.0)
		sg = clampf(0.114503 * lr + 0.786281 * lg + 0.099216 * lb, 0.0, 1.0)
		sb = clampf(-0.003882 * lr - 0.048116 * lg + 1.051998 * lb, 0.0, 1.0)
	else:
		sr = clampf(0.367322 * lr + 0.860646 * lg - 0.227968 * lb, 0.0, 1.0)
		sg = clampf(0.280085 * lr + 0.672501 * lg + 0.047413 * lb, 0.0, 1.0)
		sb = clampf(-0.011820 * lr + 0.042940 * lg + 0.968881 * lb, 0.0, 1.0)
	var x: float = (sr * 0.4124564 + sg * 0.3575761 + sb * 0.1804375) / 0.95047
	var y: float = (sr * 0.2126729 + sg * 0.7151522 + sb * 0.0721750)
	var z: float = (sr * 0.0193339 + sg * 0.1191920 + sb * 0.9503041) / 1.08883
	var fx: float = pow(x, 1.0 / 3.0) if x > 0.008856 else 7.787 * x + 16.0 / 116.0
	var fy: float = pow(y, 1.0 / 3.0) if y > 0.008856 else 7.787 * y + 16.0 / 116.0
	var fz: float = pow(z, 1.0 / 3.0) if z > 0.008856 else 7.787 * z + 16.0 / 116.0
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


func test_c10_cb_hue_separation_de_ge_26_and_sect_labels_above_icons() -> void:
	# 1. Titans & Relics CB palette: ALL pairs achieve dE76 >= 26 under both deuteranopia and protanopia.
	var tr_cb: Dictionary = _MapView.titans_relics_palette(true)
	var tr_keys: Array = tr_cb.keys()
	for i in tr_keys.size():
		for j in range(i + 1, tr_keys.size()):
			var ka: String = str(tr_keys[i])
			var kb: String = str(tr_keys[j])
			var ca: Color = tr_cb[ka] as Color
			var cb: Color = tr_cb[kb] as Color
			var d_deut: float = _cvd_lab(ca, false).distance_to(_cvd_lab(cb, false))
			var d_prot: float = _cvd_lab(ca, true).distance_to(_cvd_lab(cb, true))
			assert_true(d_deut >= 26.0, "Titans CB deut dE(%s,%s)=%.1f >= 26" % [ka, kb, d_deut])
			assert_true(d_prot >= 26.0, "Titans CB prot dE(%s,%s)=%.1f >= 26" % [ka, kb, d_prot])

	# 2. Sect Realms CB palette: all 36 raw pairs >= 26 AND s2 (Tung Dao) vs s5 (Bang Tam) >= 26 even blended on parchment.
	var sr_cb: Array = _MapView._SECT_REALM_CARTO_PALETTE_CB
	for i in sr_cb.size():
		for j in range(i + 1, sr_cb.size()):
			var c1: Color = sr_cb[i] as Color
			var c2: Color = sr_cb[j] as Color
			var rd: float = _cvd_lab(c1, false).distance_to(_cvd_lab(c2, false))
			var rp: float = _cvd_lab(c1, true).distance_to(_cvd_lab(c2, true))
			assert_true(rd >= 26.0, "Sect Realms CB raw deut dE(s%d,s%d)=%.1f >= 26" % [i + 1, j + 1, rd])
			assert_true(rp >= 26.0, "Sect Realms CB raw prot dE(s%d,s%d)=%.1f >= 26" % [i + 1, j + 1, rp])
	var parch := Color("#E5D9BD")
	var s2_b: Color = parch.lerp(sr_cb[1] as Color, 0.50)
	var s5_b: Color = parch.lerp(sr_cb[4] as Color, 0.50)
	assert_true(_cvd_lab(s2_b, false).distance_to(_cvd_lab(s5_b, false)) >= 26.0, "s2 vs s5 parchment-blended deut dE >= 26")
	assert_true(_cvd_lab(s2_b, true).distance_to(_cvd_lab(s5_b, true)) >= 26.0, "s2 vs s5 parchment-blended prot dE >= 26")

	# 3. Sect-name labels render strictly above place/city/pavilion icons (`count_occluded_sect_labels() == 0`).
	var mv: MapView = auto_free(_MapView.new())
	mv.size = Vector2(1280.0, 720.0)
	mv._sect_labels_drawn_above_icons = true
	mv._drawn_sect_label_rects = [Rect2(100.0, 100.0, 120.0, 24.0)]
	mv._drawn_place_icon_rects = [Rect2(120.0, 102.0, 32.0, 32.0)]
	assert_eq(mv.count_occluded_sect_labels(), 0, "sect labels drawn above place icons report 0 occluded")
