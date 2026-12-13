extends DaoTestSuite
## Story 006 (d1-great-projects): ProvinceWindow (P3 Works / P3 Places), AbodeScreen (A1b Monument /
## Phase-2 Own-Ground / Tu Linh Tran upkeep cut), and GameWindow.lock_badge() UI integration suite.
## Covers AC-GP-24, AC-GP-25, AC-PP-GP-01..08, AC-AB-GP-01..07, UX B1/B2/B3/B6/R5/R6/R7.

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 4906) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _make_loc(locale: String = "en") -> Loc:
	var cfg: Dictionary = {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n_config.json"))
	if raw is Dictionary:
		cfg = raw as Dictionary
	var l := Loc.new(cfg, TranslationDomain.new())
	l.set_locale(locale)
	return l


static func _find(root: Node, node_name: String) -> Node:
	return root.find_child(node_name, true, false)


static func _all_texts(root: Node) -> String:
	var out: PackedStringArray = []
	for c in root.find_children("*", "", true, false):
		if c is Label:
			out.append((c as Label).text)
		elif c is Button:
			out.append((c as Button).text)
		elif c is LinkButton:
			out.append((c as LinkButton).text)
		elif c is RichTextLabel:
			out.append((c as RichTextLabel).get_parsed_text())
	return "\n".join(out)


static func _assert_no_raw_lock_emoji_or_builtin_tooltips(root: Node) -> String:
	for c in root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if ctl.tooltip_text != "":
			return "Built-in tooltip_text on %s: %s" % [ctl.name, ctl.tooltip_text]
		if ctl is Label and (ctl as Label).text.contains("🔒"):
			return "Raw OS lock emoji on Label %s" % ctl.name
		if ctl is Button and (ctl as Button).text.contains("🔒"):
			return "Raw OS lock emoji on Button %s" % ctl.name
		if ctl is RichTextLabel and (ctl as RichTextLabel).get_parsed_text().contains("🔒"):
			return "Raw OS lock emoji on RichTextLabel %s" % ctl.name
	return ""


static func _base_province_view(extra: Dictionary = {}) -> Dictionary:
	var v := {
		"id": 39, "key": "prov_tu_dien", "region": 1, "kind": "settlement", "seat_kind": "city",
		"name": "Tử Điện", "name_han": "紫電", "gloss": "Purple Lightning", "lore": "Thunder-lit plateau city.",
		"region_name": "Tĩnh Lưu", "holder_name": "Lạc Hà Tông",
		"tiles": 110, "centre": [20, 20], "land": {"hills": 0.6, "grassland": 0.4},
		"river_tiles": 4, "road_tiles": 13, "coast": false, "elev_mean": 340.0, "elev_max": 680.0,
		"art_order": [-1],
		"place_ids": {"39": "pl_39"},
		"places": [
			{"id": 39, "place_id": "pl_39", "name": "Tử Điện Thành", "name_han": "紫電城", "kind": "city", "new": false,
				"gloss": "Purple Lightning City", "lore": "Ancient gathering formation capital."},
		],
		"stats": {
			"population": 14.2, "capacity": 18.0,
			"production": {"herb2": 420.0}, "own_output": {"herb2": 320.0},
			"main_good": "herb2", "secondary_goods": ["ore2"],
			"buildings": [
				{"kind": "road", "name": "Road", "level": 3, "state": "active"},
				{"kind": "road", "name": "Road", "level": 3, "state": "active"},
				{"kind": "market_hall", "name": "Market hall", "level": 2, "state": "active"},
				{"kind": "granary", "name": "Granary", "level": 2, "state": "active"},
				{"kind": "ward_post", "name": "Ward post", "level": 2, "state": "active"},
				{"kind": "inn", "name": "Inn", "level": 1, "state": "active"},
			],
			"slots": 6, "infrastructure": 880, "infra_old": 120, "usage": 720, "access": 0.92, "development": 19,
			"states": ["normal"], "modifiers": [],
		},
		"orders": [
			{"kind": "market_hall", "name": "Market hall", "level": 3, "cost": 800, "repair": false, "affordable": true},
		],
		"great_projects": [],
		"great_project_access": {},
	}
	v.merge(extra, true)
	return v


static func _gp_funding_record(extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"place_id": "pl_39", "continent_id": 39, "place_name": "Tử Điện Thành", "place_name_key": "place.39",
		"province_id": "v39", "kind": "tu_linh_dai_tran",
		"name": "Great Gathering Array", "name_key": "gp.kind.tu_linh_dai_tran.name",
		"name_han": "Tụ Linh Đại Trận", "name_han_key": "gp.kind.tu_linh_dai_tran.name_han",
		"maintenance": "upkept", "candidate_kinds": [],
		"holder_id": "sect_lac_ha", "holder_kind": "sect", "holder_name": "Lạc Hà Tông",
		"holder_label_key": "ui.abode.monument.holder_sect_seat",
		"is_own_sect_holder": true, "province_project_busy": false,
		"stage": 4, "max_stages": 5, "refinement": 0, "effective_stage": 4,
		"standing_state": "intact", "unpaid_seasons": 0, "ruin_seasons": 4, "damaged_stage": 0,
		"work_phase": "funding", "work_mode": "stage", "seasons_left": 6, "work_paused_unpaid": false,
		"target_cost": 72600, "pool_lt": 0, "rem_lt": 72600, "npc_alloc": 2611, "est_seasons_left": 28,
		"player_pledged_total": 0, "player_pledged_stage": 0, "is_patron": false,
		"patron_needed_lt": 10000, "patron_lt_abs": 10000, "patron_threshold_frac": 0.25,
		"min_pledge": 100, "max_pledge": 15000, "player_linh_thach": 15000, "player_st": 20.0,
		"gp_cp_per_lt": 0.5, "gp_st_lt_unit": 1000, "gp_st_cap_season": 10, "gp_st_raw_used": 0,
		"look_only_locked": false, "can_pledge": true, "pledge_refusal_reason": "",
		"can_start_work": false, "start_work_modes": [], "next_work": null, "start_work_refusal_reason": "",
		"lever_breakdowns": [
			{"label_key": "gp.lever.density_d2u", "value_text": "+0.48",
				"breakdown": {"total": 0.48, "steps": [{"op": "=", "label": "Base per stage", "value": 0.12, "after": 0.12}, {"op": "x", "label": "Stage 4", "value": 4.0, "after": 0.48}]}},
		],
		"perk_unlocked": false, "perk_status": "locked",
		"perk_name": "gp.kind.tu_linh_dai_tran.perk_name", "perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
		"perk_access_class": "active",
		"perk_breakdown": {"total": 2.10, "steps": [{"op": "=", "label": "Cap lift target", "value": 2.10, "after": 2.10}]},
		"upkeep_season": 1402, "upkeep_cash": 701, "upkeep_kind": 701,
		"upkeep_breakdown": {"total": 1402.0, "steps": [{"op": "=", "label": "Base cost", "value": 280400.0, "after": 280400.0}, {"op": "x", "label": "Upkeep 0.5%", "value": 0.005, "after": 1402.0}]},
		"setback_breakdown": {"total": 0.0, "steps": []},
		"stage_sprite_key": "tu_linh_dai_tran_39_4.png", "has_custom_stage_art": true, "far_map_emblem_active": false,
	}
	rec.merge(extra, true)
	return rec


func test_ac1_province_window_cards_dedicated_slot_stepper_readonly_and_esc() -> void:
	var l := _make_loc("en")
	# 1) Non-eligible province hides GreatProjectsSection at 0 px
	var w_empty: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_empty.loc = l
	add_child(w_empty)
	w_empty.show_view(_base_province_view({"great_projects": []}), "", false)
	assert_true(_find(w_empty, "GreatProjectsSection") == null, "Non-eligible province omits GreatProjectsSection (0 px)")

	# 2) Full 6/6 settlement with Year-0 landmark funding + performance < 50 ms
	var rec39 := _gp_funding_record()
	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.loc = l
	add_child(w)
	var t0: int = Time.get_ticks_usec()
	w.show_view(_base_province_view({"great_projects": [rec39]}), "", false)
	var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(dt_ms < 50.0, "ProvinceWindow builds in < 50 ms (got %.2f ms)" % dt_ms)

	var gp_sec: Control = _find(w, "GreatProjectsSection") as Control
	var bld_sec: Control = _find(w, "BuildingsSection") as Control
	var pv_sec: Control = _find(w, "ProvinceValuesSection") as Control
	assert_true(gp_sec != null and bld_sec != null and pv_sec != null, "All 3 EU4 Works Wing sections exist (Great Projects, Buildings, Province Values)")
	assert_true(gp_sec.get_index() < bld_sec.get_index() and bld_sec.get_index() < pv_sec.get_index(), "Great Projects -> Buildings -> Province Values stack top-to-bottom")

	# Verify EU4 side-by-side slide-out wing toggle & WindowHost dynamic width resize
	var host: WindowHost = auto_free(WindowHost.new())
	var w_host_pw := ProvinceWindow.new()
	w_host_pw.loc = l
	host.register(w_host_pw)
	add_child(host)
	host.open_view("provinces", _base_province_view({"great_projects": [rec39]}))
	assert_false(w_host_pw.is_works_wing_open(), "Works Wing starts collapsed on default open")
	var closed_anchor: float = host.anchor_right
	(_find(w_host_pw, "WorksWingToggle") as Button).pressed.emit()
	assert_true(w_host_pw.is_works_wing_open(), "Clicking hinged brass toggle opens EU4 Works Wing")
	assert_true(host.anchor_right > closed_anchor, "WindowHost expands anchor_right when Works Wing opens (%.3f > %.3f)" % [host.anchor_right, closed_anchor])
	assert_true(w_host_pw.desired_width_px(1280.0) >= 740.0 and w_host_pw.desired_width_px(1280.0) <= 800.0, "1280x720 open wing leaves ~500 px of visible map")
	assert_true(w_host_pw.desired_width_px(1920.0) >= 740.0 and w_host_pw.desired_width_px(1920.0) <= 800.0, "1920x1080 open wing stays inside 740-800 px")
	(_find(w_host_pw, "WorksWingToggle") as Button).pressed.emit()
	assert_false(w_host_pw.is_works_wing_open(), "Clicking hinged toggle again collapses Works Wing")
	assert_eq(host.anchor_right, closed_anchor, "WindowHost shrinks back to closed width")

	# Narrow viewport (< 900 px) stacks Works cleanly into single column without expanding horizontally
	var w_narrow: ProvinceWindow = auto_free(ProvinceWindow.new())
	w_narrow.loc = l
	w_narrow.layout_w = 800.0
	add_child(w_narrow)
	w_narrow.show_view(_base_province_view({"great_projects": [rec39]}), "works", false)
	assert_false(w_narrow.is_works_wing_open(), "Narrow viewport (< 900 px) keeps side wing stacked")
	assert_true(w_narrow.body.find_child("BuildingsGrid", true, false) != null, "Narrow viewport stacks BuildingsGrid inside body cleanly")

	# Verify unobstructed artwork invariant: ZERO text/boxes/medallions/buttons overlaid on Province Banner or Monument art
	var prov_banner: Control = _find(w, "Banner") as Control
	var prov_plate: Control = _find(w, "BannerPlate") as Control
	assert_true(prov_banner != null and prov_plate != null, "Province Banner and BannerPlate both exist")
	assert_false(prov_banner.is_ancestor_of(prov_plate), "Province BannerPlate sits ABOVE artwork, never overlaid on Banner")
	assert_true(prov_plate.get_index() < prov_banner.get_index(), "Province BannerPlate precedes unobstructed Banner")
	var gp_art_box: Control = _find(w, "GpBannerArtBox_pl_39") as Control
	assert_true(gp_art_box != null, "Great Project artwork sits in dedicated GpBannerArtBox")
	assert_eq(gp_art_box.find_children("*", "Label", true, false).size(), 0, "Zero Label overlays on Great Project artwork")
	assert_eq(gp_art_box.find_children("*", "Button", true, false).size(), 0, "Zero Button overlays on Great Project artwork")
	assert_eq(gp_art_box.find_children("*", "PanelContainer", true, false).size(), 0, "Zero PanelContainer overlays on Great Project artwork")

	# Verify stage-reactive banner lookup + circular stage medallions
	var art_rect: TextureRect = _find(w, "GpBannerArt_pl_39") as TextureRect
	assert_true(art_rect != null and art_rect.texture != null, "Stage-reactive Great Project banner texture loaded via ResourceLoader")
	var banner_path_ok: String = ProvinceWindow.great_project_banner_path("tu_linh_dai_tran", 4, "intact")
	assert_true(banner_path_ok.ends_with("tu_linh_dai_tran_s4.png") or banner_path_ok.ends_with("tu_linh_dai_tran.png"), "Banner path resolves stage art or fallback: %s" % banner_path_ok)
	var dmg_path_ok: String = ProvinceWindow.great_project_banner_path("thien_the", 3, "damaged")
	assert_true(dmg_path_ok.ends_with("thien_the_s2.png") or dmg_path_ok.ends_with("thien_the.png"), "Damaged banner uses stage-1 or fallback: %s" % dmg_path_ok)
	var meds: Control = _find(w, "GpStageMedallions_pl_39") as Control
	assert_true(meds != null and meds.get_child_count() == 5, "5 circular stage medallions rendered for 5-stage project")
	var med5: Control = _find(w, "GpStageMedallion_pl_39_5") as Control
	var med5_tip: Dictionary = Dictionary(med5.get_meta(TooltipLayer.META, {}))
	assert_true(str(med5_tip.get("title", "")).begins_with("5."), "Stage 5 medallion carries TooltipLayer breakdown")

	var works_txt: String = w.section_text("works")
	assert_true(works_txt.contains("Uses dedicated monument slot"), "Dedicated slot note shown")
	assert_true(works_txt.contains("Great Gathering Array (Tụ Linh Đại Trận)"), "EN + Hán-Việt title shown")
	assert_true(works_txt.contains("Stage 4 / 5") and works_txt.contains("●●●●○"), "Variable 5-stage pips shown")
	assert_true(works_txt.contains("Intact") and works_txt.contains("Funding Stage 5"), "Orthogonal standing + work pills shown")
	assert_true(works_txt.contains("NPC funding and construction ticks apply at next season"), "ADR-0008 D4 lag note shown")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(w), "", "Zero raw lock emoji or built-in tooltip_text")

	# Verify camera jump signal & scroll_to_works opens Works Wing automatically
	var jumps: Array = []
	w.great_project_camera_jump.connect(func(pid: String): jumps.append(pid))
	(_find(w, "GpCameraJump_pl_39") as Button).pressed.emit()
	assert_eq(jumps, ["pl_39"], "[⌖] emits great_project_camera_jump(place_id)")
	w.scroll_to_works("pl_39")
	assert_true(w.is_works_wing_open(), "scroll_to_works opens the EU4 Works Wing automatically")

	# 3) Inline Pledge Stepper: clamping, presets, live <= 16 ms preview (member vs non-member), Cancel-first confirm
	var got_actions: Array = []
	w.action_requested.connect(func(act: String, args: Array): got_actions.append([act, args]))
	(_find(w, "GpPledgeToggle_pl_39") as Button).pressed.emit()
	var spin: SpinBox = _find(w, "GpPledgeSpin_pl_39") as SpinBox
	assert_true(spin != null, "Inline Pledge Stepper expanded")
	assert_false(spin.get_line_edit().context_menu_enabled, "SpinBox LineEdit disables context menu for IME safety")
	assert_eq(int(spin.min_value), 100, "min_value clamped to 100")
	assert_eq(int(spin.max_value), 15000, "max_value clamped to player purse 15,000")

	var p0: int = Time.get_ticks_usec()
	(_find(w, "GpPresetMin_pl_39") as Button).pressed.emit()
	assert_eq(int(spin.value), 100, "[Min] sets 100")
	(_find(w, "GpPresetPatron_pl_39") as Button).pressed.emit()
	assert_eq(int(spin.value), 10000, "[Patron] sets 10,000")
	var preview_dt_ms: float = float(Time.get_ticks_usec() - p0) / 1000.0
	assert_true(preview_dt_ms <= 16.0, "Live pledge stepper preview updates in <= 16 ms (got %.2f ms)" % preview_dt_ms)
	assert_true((_find(w, "GpPreviewCp_pl_39") as Label).text.contains("+5,000"), "Member CP preview (+0.5/LT)")
	assert_true((_find(w, "GpPreviewSt_pl_39") as Label).text.contains("+8.0") and (_find(w, "GpPreviewSt_pl_39") as Label).text.contains("0/10"), "Standing preview (+8.0, 0/10 raw cap)")
	assert_true((_find(w, "GpPreviewPatron_pl_39") as Label).visible and (_find(w, "GpPreviewPatron_pl_39") as Label).text.contains("Grants Patron Status"), "Patron callout appears on threshold crossing")
	assert_true((_find(w, "GpPresetFinish_pl_39") as Button).disabled, "[Finish Stage] disabled when player_lt < rem_lt")
	(_find(w, "GpPreset25_pl_39") as Button).pressed.emit()
	assert_eq(int(spin.value), 15000, "[25%] clamps to player purse 15,000")

	# Reset to Patron 10,000 and arm Cancel-first Confirm in place
	(_find(w, "GpPresetPatron_pl_39") as Button).pressed.emit()
	(_find(w, "GpPledgeArm_pl_39") as Button).pressed.emit()
	assert_eq(got_actions, [], "Arming confirm emits zero actions")
	assert_eq(w.armed(), "pledge_great_project")
	var confirm_box: Control = _find(w, "ConfirmInPlace") as Control
	var cancel_btn: Button = confirm_box.find_child("Cancel", true, false) as Button
	var ok_btn: Button = confirm_box.find_child("Confirm", true, false) as Button
	assert_true(cancel_btn.get_index() < ok_btn.get_index(), "Cancel sits strictly LEFT of Confirm")
	await get_tree().process_frame
	assert_eq(w.get_viewport().gui_get_focus_owner(), cancel_btn, "Initial focus lands strictly on [Cancel]")

	# 6-step EscRouter unwind: SpinBox blur -> Tooltip -> Armed Confirm -> Collapsed Drawer -> Close Works Wing -> Close panel
	var tips: TooltipLayer = auto_free(TooltipLayer.new())
	add_child(tips)
	var spin_armed: SpinBox = _find(w, "GpPledgeSpin_pl_39") as SpinBox
	assert_true(spin_armed != null, "SpinBox stays mounted while Confirm in place is armed")
	spin_armed.get_line_edit().grab_focus()
	assert_true(w.handle_escape(tips), "Step 1: blurs focused SpinBox LineEdit")
	assert_eq(w.armed(), "pledge_great_project", "Step 1 leaves armed confirm intact")
	assert_true(w.handle_escape(tips), "Step 3: disarms armed Confirm in place")
	assert_eq(w.armed(), "", "Confirm disarmed")
	assert_true(w.has_open_drawer(), "Step 3 leaves inline stepper expanded")
	assert_true(w.handle_escape(tips), "Step 4: collapses inline Pledge Stepper")
	assert_false(w.has_open_drawer(), "Drawer collapsed")
	assert_true(w.is_works_wing_open(), "Step 4 leaves Works Wing open")
	assert_true(w.handle_escape(tips), "Step 5: closes EU4 Works Wing")
	assert_false(w.is_works_wing_open(), "Works Wing closed")
	assert_false(w.handle_escape(tips), "Step 6: returns false so host closes ProvinceWindow")

	# Re-open wing and commit confirmed pledge
	w.set_works_wing_open(true)
	(_find(w, "GpPledgeToggle_pl_39") as Button).pressed.emit()
	(_find(w, "GpPresetPatron_pl_39") as Button).pressed.emit()
	(_find(w, "GpPledgeArm_pl_39") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["pledge_great_project", ["pl_39", 10000]]], "Confirmed pledge emits canonical action")

	# 4) Non-member CP == 0 AND exact rem_lt = 50 < 100 clamp
	var rec_small := _gp_funding_record({
		"is_own_sect_holder": false, "rem_lt": 50, "pool_lt": 72550, "min_pledge": 50, "max_pledge": 50, "player_linh_thach": 500,
	})
	w.show_view(_base_province_view({"id": 40, "great_projects": [rec_small]}), "works", false)
	(_find(w, "GpPledgeToggle_pl_39") as Button).pressed.emit()
	var spin_s: SpinBox = _find(w, "GpPledgeSpin_pl_39") as SpinBox
	assert_eq(int(spin_s.min_value), 50, "rem_lt < 100 clamps min_value to exact 50")
	assert_eq(int(spin_s.max_value), 50, "rem_lt < 100 clamps max_value to exact 50")
	assert_true((_find(w, "GpPreviewCp_pl_39") as Label).text.contains("0 contribution (non-member)"), "Non-member CP explicitly 0")

	# 5) Ordinary [Fund] arms Cancel-first Confirm in place
	got_actions.clear()
	(_find(w, "Fund_market_hall") as Button).pressed.emit()
	assert_eq(got_actions, [], "[Fund] arms Confirm in place without immediate emit")
	assert_eq(w.armed(), "fund_building")
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["fund_building", ["v40", "market_hall"]]], "[Fund] emits on Confirm")

	# 6) UX B2 Option A: holder_kind == "player" strictly read-only + [Open Abode Monument ›]
	var rec_player := _gp_funding_record({
		"place_id": "pl_home", "holder_kind": "player", "holder_id": "player:p1", "is_patron": false,
		"can_pledge": false, "can_start_work": false, "tho_cut": 0.30,
	})
	w.show_view(_base_province_view({"id": 41, "great_projects": [rec_player]}), "works", false)
	assert_true(_find(w, "GpPledgeToggle_pl_home") == null, "holder_kind == player hides [Pledge]")
	assert_true(_find(w, "GpPatronTracker_pl_home") == null, "holder_kind == player hides Patron tracker")
	assert_true(_find(w, "GpHolderPace_pl_home") == null, "holder_kind == player hides NPC pace")
	var open_mon_btn: Button = _find(w, "GpOpenAbodeMonument_pl_home") as Button
	assert_true(open_mon_btn != null, "holder_kind == player shows [Open Abode Monument ›]")
	var mon_sig: Array = []
	var open_sig: Array = []
	w.open_abode_monument_requested.connect(func(): mon_sig.append(true))
	w.open_requested.connect(func(k: String, sub: String, sec: String): open_sig.append([k, sub, sec]))
	open_mon_btn.pressed.emit()
	assert_eq(mon_sig, [true], "Emits open_abode_monument_requested()")
	assert_eq(open_sig, [["abode", "", "monument"]], "Also emits open_requested('abode', '', 'monument')")

	# 7) Multi-project < 1/3 > cycling: Unpaid + Funding preservation, Damaged + Repair, Commission 3-arg start_great_project_work, Look-only LockBadge
	var rec_unpaid := _gp_funding_record({
		"place_id": "pl_unpaid", "standing_state": "unpaid", "unpaid_seasons": 2, "pool_lt": 25000, "rem_lt": 47600,
		"npc_alloc": 0, "work_phase": "funding",
	})
	var rec_dmg := _gp_funding_record({
		"place_id": "pl_dmg", "kind": "thien_the", "name": "Cloud Ladder", "name_key": "gp.kind.thien_the.name",
		"name_han": "Thiên Thê", "name_han_key": "gp.kind.thien_the.name_han", "maintenance": "permanent",
		"stage": 3, "max_stages": 4, "effective_stage": 2, "standing_state": "damaged", "damaged_stage": 3,
		"work_phase": "idle", "work_mode": "", "can_start_work": true,
		"start_work_modes": [{"work_mode": "repair", "target_step": 3, "target_cost": 18000, "seasons": 2, "cost_breakdown": {"total": 18000, "steps": []}, "ok": true, "reason_key": ""}],
	})
	var rec_unbuilt := _gp_funding_record({
		"place_id": "pl_unbuilt", "kind": "", "name": "", "name_key": "", "name_han": "", "name_han_key": "",
		"stage": 0, "max_stages": 0, "effective_stage": 0, "standing_state": "unbuilt", "work_phase": "idle", "work_mode": "",
		"can_start_work": true,
		"candidate_kinds": [{"kind": "tinh_that", "name_key": "gp.kind.tinh_that.name", "name_han_key": "gp.kind.tinh_that.name_han",
			"max_stages": 2, "maintenance": "permanent", "stage1_cost": 10000, "stage1_seasons": 2, "cost_breakdown": {"total": 10000, "steps": []},
			"perk_desc": "gp.kind.tinh_that.perk_desc"}],
		"start_work_modes": [{"work_mode": "stage", "target_step": 1, "target_cost": 10000, "seasons": 2, "cost_breakdown": {"total": 10000, "steps": []}, "ok": true, "reason_key": ""}],
	})
	w.show_view(_base_province_view({"id": 42, "great_projects": [rec_unpaid, rec_dmg, rec_unbuilt]}), "works", false)
	assert_eq((_find(w, "GpCycleLabel") as Label).text, "1/3", "Multi-project province renders < 1/3 > cycle control")
	var txt42_0: String = w.section_text("works")
	assert_true(txt42_0.contains("Unpaid (2/4)") and txt42_0.contains("25,000"), "Unpaid + Funding preserves visible pool_lt")

	# Cycle to 2/3 (Damaged) and verify cracked pip + damaged vignette + 3-arg repair emission
	(_find(w, "GpCycleNext") as Button).pressed.emit()
	assert_eq((_find(w, "GpCycleLabel") as Label).text, "2/3", "Cycled to project 2/3")
	var txt42_1: String = w.section_text("works")
	assert_true(txt42_1.contains("Damaged") and txt42_1.contains("●●◈○"), "Damaged renders cracked pip ◈ and Damaged pill")
	assert_true(_find(w, "GpDamagedVignette_pl_dmg") != null, "Damaged banner shows stormy/cracked vignette tint")
	got_actions.clear()
	(_find(w, "GpStartWork_pl_dmg") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["start_great_project_work", ["pl_dmg", "repair", "thien_the"]]], "Canonical 3-arg start_great_project_work for repair")

	# Cycle to 3/3 (Unbuilt) and verify 3-arg commission emission
	(_find(w, "GpCycleNext") as Button).pressed.emit()
	assert_eq((_find(w, "GpCycleLabel") as Label).text, "3/3", "Cycled to project 3/3")
	got_actions.clear()
	(_find(w, "GpCommissionToggle_pl_unbuilt") as Button).pressed.emit()
	(_find(w, "GpPickKind_tinh_that") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["start_great_project_work", ["pl_unbuilt", "stage", "tinh_that"]]], "Canonical 3-arg start_great_project_work for commission")

	# Look-only lock attaches themed LockBadge with zero raw OS emoji
	w.show_view(_base_province_view({"id": 43, "great_projects": [rec39]}), "works", true)
	var locked_pledge: Button = _find(w, "GpPledgeToggle_pl_39") as Button
	assert_true(locked_pledge.disabled, "Look-only lock disables [Pledge]")
	var lbadge: PanelContainer = locked_pledge.get_meta(&"lock_badge") as PanelContainer
	assert_true(lbadge != null and (lbadge.find_child("LockLabel", true, false) as Label).text == "Locked", "Themed GameWindow.lock_badge() attached")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(w), "", "Zero raw lock emoji under Look-only lock")


func test_ac2_province_places_active_perk_banner_all_7_f5_states_and_toggle() -> void:
	var l := _make_loc("en")
	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.loc = l
	add_child(w)
	var got_actions: Array = []
	w.action_requested.connect(func(act: String, args: Array): got_actions.append([act, args]))

	var cases: Array = [
		["free_member", 0, "Free — Member"],
		["free_patron", 0, "Free — Patron"],
		["free_unheld", 0, "Free — Unheld"],
		["free_honored", 0, "Free — Honored"],
		["outsider_fee", 675, "Outsider Fee: 675 stones"],
		["refused_closed", 0, "Refused — Closed"],
		["refused_hostile", 0, "Refused — Hostile / War"],
	]
	for idx in cases.size():
		var c: Array = cases[idx]
		var st_key: String = str(c[0])
		var fee_v: int = int(c[1])
		var want_txt: String = str(c[2])
		var acc := {
			"has_active_perk": true, "place_id": "pl_39", "kind": "tu_linh_dai_tran",
			"perk_name": "gp.kind.tu_linh_dai_tran.perk_name", "perk_desc": "gp.kind.tu_linh_dai_tran.perk_desc",
			"perk_cadence": "yearly_array", "standing_state": "intact", "perk_active": true,
			"access_status": st_key, "access_fee": fee_v, "holder_name": "Lạc Hà Tông",
			"fee_breakdown": {"total": float(fee_v), "steps": [{"op": "=", "label": "Base fee", "value": 15.0, "after": 15.0}, {"op": "x", "label": "Realm × Openness", "value": 45.0, "after": float(fee_v)}]},
			"perk_breakdown": {"total": 0.714, "steps": [{"op": "=", "label": "Upkeep mult", "value": 0.714, "after": 0.714}]},
			"pass_enabled": false, "auto_paused": st_key == "refused_hostile", "auto_pause_reason": "gp.refusal.hostile_or_war" if st_key == "refused_hostile" else "",
			"can_toggle": st_key in ["free_member", "free_patron", "free_unheld", "free_honored", "outsider_fee"],
			"toggle_refusal_reason": "gp.refusal.sect_closed" if st_key == "refused_closed" else ("gp.refusal.hostile_or_war" if st_key == "refused_hostile" else ""),
		}
		w.show_view(_base_province_view({"id": 100 + idx, "great_project_access": {"pl_39": acc}}), "", false)
		var ptxt: String = w.section_text("places")
		assert_true(ptxt.contains(want_txt), "Access state %s renders '%s' (got: %s)" % [st_key, want_txt, ptxt])
		assert_true(_find(w, "GpAutoPauseNote_pl_39") != null, "Inline zero-debt auto-pause disclosure always printed")
		if st_key == "outsider_fee":
			# Paid continuous pass arms Cancel-first Confirm in place before emitting
			got_actions.clear()
			(_find(w, "GpPassToggle_pl_39") as Button).pressed.emit()
			assert_eq(got_actions, [], "Paid pass arms Confirm in place")
			assert_eq(w.armed(), "toggle_great_project_access")
			(_find(w, "Confirm") as Button).pressed.emit()
			assert_eq(got_actions, [["toggle_great_project_access", ["pl_39", true]]], "Confirmed paid pass emits toggle_great_project_access")
		elif st_key == "refused_hostile":
			assert_true(_find(w, "GpAutoPauseBanner_pl_39") != null, "Amber auto-paused warning banner shown when auto_paused == true")

	# Passive landmark renders "Passive Landmark — Free for All" pill
	var passive_acc := {
		"has_active_perk": false, "place_id": "pl_39", "kind": "ho_thanh_dai_tran",
		"perk_name": "gp.kind.ho_thanh_dai_tran.perk_name", "perk_desc": "gp.kind.ho_thanh_dai_tran.perk_desc",
		"perk_cadence": "", "standing_state": "intact", "perk_active": true, "access_status": "free_unheld",
		"perk_breakdown": {"total": 1.0, "steps": []},
	}
	w.show_view(_base_province_view({"id": 120, "great_project_access": {"pl_39": passive_acc}}), "", false)
	assert_true(w.section_text("places").contains("Passive Landmark — Free for All"), "Passive landmark pill shown")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(w), "", "Zero raw lock emoji or built-in tooltip_text in Places")


func test_ac3_abode_screen_monument_states_away_grade_drop_move_and_tu_linh_cut() -> void:
	var l := _make_loc("en")
	var w: AbodeScreen = auto_free(AbodeScreen.new())
	w.loc = l
	add_child(w)
	var got_actions: Array = []
	w.action_requested.connect(func(act: String, args: Array): got_actions.append([act, args]))

	# 1) State 1A Locked: Residence
	var v_res := AbodeScreen.sample_view()
	v_res["kind"] = "residence"
	v_res["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "residence", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": false, "is_founded_sect_seat": false, "record": null, "candidate_kinds": [],
	}
	w.show_view(v_res, "", false)
	assert_true(_find(w, "Jump_monument") != null, "A1b [Monument] tab present")
	assert_true(w.section_keys().has("monument"), "monument registered in section_keys")
	assert_true(_find(w, "MonumentLockedResidence") != null, "State 1A residence lock note rendered")
	assert_true(_find(w, "MonumentCandidatePicker") == null, "Zero commission controls on residence")

	# 2) State 1B Locked: Grade 3 / Density 1.20 checklist + [Raise Grade] jump
	var v_chk := AbodeScreen.sample_view()
	v_chk["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "abode", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": false, "is_founded_sect_seat": false,
		"req": {"grade": 3, "grade_min": 4, "density": 1.20, "density_min": 1.50, "grade_ok": false, "density_ok": false, "raise_grade_enabled": true, "raise_grade_reason_key": ""},
		"record": null, "candidate_kinds": [],
	}
	w.show_view(v_chk, "", false)
	assert_true(_find(w, "MonumentChecklist") != null, "State 1B 2-row checklist rendered")
	assert_true((_find(w, "MonumentReqGrade") as Label).text.contains("3 / 4"), "Grade 3 / 4 row shown")
	assert_true((_find(w, "MonumentReqDensity") as Label).text.contains("1.20 / 1.50"), "Density 1.20 / 1.50 row shown")
	(_find(w, "MonumentRaiseGradeJump") as Button).pressed.emit()
	assert_true((_find(w, "Jump_home") as Button).button_pressed, "[Raise Grade] jumps to Home section")

	# 3) State 2 Unlocked Empty (5/5 full abode slots) -> commission_own_great_project + 4a/4b EscRouter
	var v_unlk := AbodeScreen.sample_view()
	v_unlk["grade"] = 4
	v_unlk["slots"] = 5
	v_unlk["used"] = 5
	v_unlk["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "abode", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": true, "is_founded_sect_seat": false, "tho_cut": 0.30,
		"province_project_busy": false, "record": null,
		"candidate_kinds": [{
			"kind": "tinh_that", "name_key": "gp.kind.tinh_that.name", "name_han_key": "gp.kind.tinh_that.name_han",
			"max_stages": 2, "maintenance": "permanent", "stage1_cost": 10000, "stage1_seasons": 2, "stage1_upkeep": 0,
			"cost_breakdown": {"total": 10000, "steps": [{"op": "=", "label": "Base Stage 1", "value": 10000, "after": 10000}]},
			"perk_name": "gp.kind.tinh_that.perk_name", "perk_desc": "gp.kind.tinh_that.perk_desc",
			"perk_breakdown": {"total": 1.0, "steps": []},
		}],
	}
	w.show_view(v_unlk, "", false)
	assert_true(_all_texts(w.body).contains("Uses dedicated monument slot"), "Dedicated slot note displayed")
	(_find(w, "MonumentCommission_tinh_that") as Button).pressed.emit()
	assert_eq(got_actions, [], "Commission arms Cancel-first Confirm in place")
	assert_eq(w.armed(), "commission_own_great_project")
	# Esc 4a disarms confirm WITHOUT collapsing picker; 4b collapses picker
	assert_true(w.handle_escape(), "4a: disarms confirm")
	assert_eq(w.armed(), "")
	assert_true(_find(w, "MonumentCandidatePicker") != null, "4a leaves candidate picker expanded")
	assert_true(w.handle_escape(), "4b: collapses candidate picker")
	assert_true(_find(w, "MonumentCandidatePicker") == null, "4b collapsed picker cleanly")
	# Re-expand and confirm commission
	(_find(w, "MonumentPickerToggle") as Button).pressed.emit()
	(_find(w, "MonumentCommission_tinh_that") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["commission_own_great_project", ["tinh_that"]]], "Emits commission_own_great_project exclusively on AbodeScreen")

	# Empty terrain state when 0 candidates match
	var v_empty_t := v_unlk.duplicate(true)
	(v_empty_t["great_project"] as Dictionary)["candidate_kinds"] = []
	w.show_view(v_empty_t, "", false)
	assert_true(_find(w, "MonumentEmptyTerrain") != null, "Empty terrain note shown when 0 candidate kinds match")

	# 4) State 3 Active: Earth-discounted dan_lo (338 LT), Grade-Drop Parity, canonical 3-arg start_great_project_work, Move warning merge, Tu Linh Tran cut
	var v_act := AbodeScreen.sample_view()
	v_act["grade"] = 3
	v_act["rent"] = [{"grade": 2, "rent": 20, "price": 320, "realm_ok": true, "realm_need": "", "slots": 3}]
	v_act["works"][1]["gp_upkeep_cut"] = {
		"active": true, "multiplier": 0.714, "refinement": 1, "access_kind": "outsider_pass",
		"access_status": "outsider_fee", "access_fee": 675, "toggle_eligible": true, "toggle_enabled": false,
		"auto_paused": true, "auto_paused_reason_key": "gp.refusal.insufficient_stones",
		"breakdown": {"total": 0.714, "steps": [{"op": "=", "label": "Base", "value": 1.0, "after": 1.0}, {"op": "x", "label": "Qi Spiral Convergence ×1/(1+0.20(1+1))", "value": 0.714, "after": 0.714}]},
	}
	v_act["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "abode", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": false, "is_founded_sect_seat": false,
		"grade_drop_parity_active": true, "tho_cut": 0.30, "province_project_busy": false,
		"record": _gp_funding_record({
			"place_id": "pl_fix", "kind": "dan_lo", "name": "Great Furnace", "name_key": "gp.kind.dan_lo.name",
			"name_han": "Đan Lô", "name_han_key": "gp.kind.dan_lo.name_han", "maintenance": "upkept",
			"holder_kind": "player", "holder_id": "player:p1", "stage": 3, "max_stages": 3, "effective_stage": 3,
			"standing_state": "intact", "work_phase": "idle", "work_mode": "", "upkeep_season": 338,
			"next_work": {"work_mode": "refinement", "target_step": 1, "target_cost": 45000, "seasons": 3, "cost_breakdown": {"total": 45000, "steps": []}, "ok": true, "reason_key": ""},
		}),
	}
	var t_ab0: int = Time.get_ticks_usec()
	w.show_view(v_act, "", false)
	var dt_ab_ms: float = float(Time.get_ticks_usec() - t_ab0) / 1000.0
	assert_true(dt_ab_ms < 50.0, "AbodeScreen builds in < 50 ms (got %.2f ms)" % dt_ab_ms)
	assert_true(_find(w, "MonumentBanner") != null, "AbodeScreen State 3 Active renders panoramic MonumentBanner")
	var ab_art_box: Control = _find(w, "MonumentBannerArtBox") as Control
	assert_true(ab_art_box != null, "AbodeScreen Monument art sits in dedicated unobstructed MonumentBannerArtBox")
	assert_eq(ab_art_box.find_children("*", "Label", true, false).size(), 0, "Zero Label overlays on Abode Monument artwork")
	assert_eq(ab_art_box.find_children("*", "Button", true, false).size(), 0, "Zero Button overlays on Abode Monument artwork")
	assert_eq(ab_art_box.find_children("*", "PanelContainer", true, false).size(), 0, "Zero PanelContainer overlays on Abode Monument artwork")
	var ab_art: TextureRect = _find(w, "MonumentBannerArt") as TextureRect
	assert_true(ab_art != null and ab_art.texture != null, "AbodeScreen MonumentBanner loads stage-reactive artwork via ResourceLoader")
	var ab_meds: Control = _find(w, "MonumentStageMedallions") as Control
	assert_true(ab_meds != null and ab_meds.get_child_count() == 3, "AbodeScreen renders 3 circular stage medallions for 3-stage dan_lo")
	assert_true(_find(w, "MonumentGradeDropBanner") != null, "Grade-Drop Parity banner rendered")
	assert_true((_find(w, "MonumentUpkeepLine") as Label).text.contains("338") and (_find(w, "MonumentUpkeepLine") as Label).text.contains("30%"), "Earth-discounted 338 LT (-30% Earth) upkeep shown")
	assert_true(_find(w, "TuLinhGpCutNote") != null and (_find(w, "TuLinhGpCutNote") as Label).text.contains("0.714"), "Tu Linh Tran ×0.714 cut rendered")
	assert_true(_find(w, "TuLinhAutoPauseNote") != null and _find(w, "TuLinhAutoPauseBanner") != null, "Inline zero-debt auto-pause disclosure + amber banner rendered")
	var tl_tip: Dictionary = Dictionary((_find(w, "TuLinhGpCutNote") as Control).get_meta(TooltipLayer.META, {}))
	assert_true(Array(tl_tip.get("lines", [])).size() >= 2, "Tu Linh Tran Breakdown tooltip populated from Breakdown.to_dict().steps")

	# Canonical 3-arg start_great_project_work on AbodeScreen
	got_actions.clear()
	(_find(w, "MonumentNextWorkBtn") as Button).pressed.emit()
	(_find(w, "Confirm") as Button).pressed.emit()
	assert_eq(got_actions, [["start_great_project_work", ["pl_fix", "refinement", "dan_lo"]]], "AbodeScreen emits canonical 3-arg start_great_project_work")

	# Move/Abandon multi-warning merge on take_residence
	var rent_btns: Array = w.body.find_children("*", "Button", true, false).filter(func(b): return (b as Button).text == "Rent")
	assert_true(rent_btns.size() >= 1)
	(rent_btns[0] as Button).pressed.emit()
	assert_true(_all_texts(w.body).contains("Permanent stages stay with this place; Upkept stages will pause and decay"), "Move/Abandon merges Monument warning into Confirm in place")
	w.cancel_inline()

	# Away / province_project_busy lock with themed LockBadge (zero raw OS emoji 🔒)
	var v_away := v_act.duplicate(true)
	v_away["here"] = false
	(v_away["great_project"] as Dictionary)["here"] = false
	(v_away["great_project"] as Dictionary)["away_locked"] = true
	w.show_view(v_away, "", false)
	var nw_away: Button = _find(w, "MonumentNextWorkBtn") as Button
	assert_true(nw_away.disabled and nw_away.get_meta(&"lock_badge", null) != null, "Away lock disables Monument action with themed LockBadge")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(w), "", "Zero raw lock emoji under Away lock")

	# {ok: false} inline [Retry] error banner recovery
	var v_err := AbodeScreen.sample_view()
	v_err["great_project"] = {"ok": false, "error": "read_failed"}
	var retried: Array = []
	w.monument_retry_requested.connect(func(): retried.append(true))
	w.show_view(v_err, "", false)
	assert_true(_find(w, "MonumentErrorBanner") != null, "Inline error banner shown on {ok: false}")
	(_find(w, "MonumentRetryBtn") as Button).pressed.emit()
	assert_eq(retried, [true], "[Retry] emits monument_retry_requested()")


func test_ac4_mid_save_locale_hotswitch_en_vi_pseudo_and_static_gates() -> void:
	var l := _make_loc("en")
	var pw: ProvinceWindow = auto_free(ProvinceWindow.new())
	pw.loc = l
	pw.compact = true
	pw.size = Vector2(756, 720)
	add_child(pw)
	pw.show_view(_base_province_view({"great_projects": [_gp_funding_record()]}), "works", false)

	var ab: AbodeScreen = auto_free(AbodeScreen.new())
	ab.loc = l
	ab.compact = true
	ab.size = Vector2(1280, 720)
	add_child(ab)
	var v_ab := AbodeScreen.sample_view()
	v_ab["great_project"] = {
		"ok": true, "has_home": true, "home_kind": "abode", "here": true, "away_locked": false,
		"look_only_locked": false, "unlocked": true, "grade_drop_parity_active": true, "tho_cut": 0.30,
		"record": _gp_funding_record({"place_id": "pl_fix", "holder_kind": "player", "holder_id": "player:p1", "can_pledge": true, "upkeep_season": 338}),
	}
	ab.show_view(v_ab, "", false)

	# Switch en -> vi -> en_PSEUDO mid-save and verify zero raw keys & zero horizontal scroll
	for loc_code in ["vi", "en_PSEUDO", "en"]:
		l.set_locale(loc_code)
		pw.refresh_locale()
		ab.refresh_locale()
		await get_tree().process_frame
		var p_txt: String = _all_texts(pw)
		var a_txt: String = _all_texts(ab)
		assert_false(p_txt.contains("[MISSING:"), "ProvinceWindow zero missing loc keys in %s" % loc_code)
		assert_false(a_txt.contains("[MISSING:"), "AbodeScreen zero missing loc keys in %s" % loc_code)
		assert_false(p_txt.contains("ui.province.gp."), "ProvinceWindow zero raw keys in %s" % loc_code)
		assert_false(a_txt.contains("ui.abode.monument."), "AbodeScreen zero raw keys in %s" % loc_code)
		if loc_code == "en_PSEUDO":
			assert_true(p_txt.contains("««") and a_txt.contains("««"), "en_PSEUDO +40% markers active")
			assert_eq(pw.scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "ProvinceWindow enforces zero horizontal scroll in en_PSEUDO")
			var wing_scroll: ScrollContainer = _find(pw, "WorksWingScroll") as ScrollContainer
			assert_true(wing_scroll != null and wing_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "ProvinceWindow Works Wing enforces zero horizontal scroll in en_PSEUDO")
			assert_eq(ab.scroll.horizontal_scroll_mode, ScrollContainer.SCROLL_MODE_SHOW_NEVER, "AbodeScreen enforces zero horizontal scroll in en_PSEUDO")

	# Static scan across owned UI files (non-comment code): zero raw lock emoji, zero Breakdown.lines()/fmt(), zero FileAccess/WorldDB/bare tr()
	for path in [
		"res://src/ui/windows/province_window.gd",
		"res://src/ui/windows/abode_screen.gd",
		"res://src/ui/windows/game_window.gd",
	]:
		var src_lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		var code_only: PackedStringArray = []
		for raw_ln in src_lines:
			var trimmed: String = raw_ln.strip_edges()
			if trimmed.begins_with("#"):
				continue
			code_only.append(raw_ln.split("#")[0])
		var code: String = "\n".join(code_only)
		assert_false(code.contains("🔒"), "%s must contain zero raw OS emoji 🔒" % path)
		assert_false(code.contains("Breakdown.lines("), "%s must never call Breakdown.lines()" % path)
		assert_false(code.contains("Breakdown.fmt(") or code.contains("Breakdown._fmt("), "%s must never call Breakdown.fmt()" % path)
		assert_false(code.contains("FileAccess"), "%s must never call FileAccess" % path)
		assert_false(code.contains("WorldDB"), "%s must never reference WorldDB" % path)
		assert_false(code.contains("TooltipLayer.busy ="), "%s must never assign TooltipLayer.busy" % path)


func test_ac5_live_gamequery_dto_mounts_cleanly_in_province_and_abode_with_pure_peek() -> void:
	var s := _session(4907)
	var before_json: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state
	var p39: Dictionary = {}
	for p_v in s.db.all("places"):
		if p_v is Dictionary and int((p_v as Dictionary).get("continent_id", -1)) == 39:
			p39 = p_v as Dictionary
			break
	assert_false(p39.is_empty(), "Year-0 Place 39 exists")
	var pid39: String = str(p39["id"])
	var vid39: String = str(p39.get("province_id", ""))
	var prov_num: int = int(vid39.substr(1)) if vid39.begins_with("v") else 39

	var pv: Dictionary = GameQuery.province(s, prov_num)
	pv["great_projects"] = GameQuery.province_great_projects(s, vid39)
	pv["great_project_access"] = {pid39: GameQuery.great_project_access(s, pid39)}

	var ab_v: Dictionary = GameQuery.abode(s)
	ab_v["great_project"] = GameQuery.abode_great_project(s)

	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_json, "Pure-peek GameQuery leaves session.to_dict() identical")
	assert_eq(s.rng.state, before_rng, "Pure-peek GameQuery leaves session.rng unchanged")

	var l := _make_loc("en")
	var pw: ProvinceWindow = auto_free(ProvinceWindow.new())
	pw.loc = l
	add_child(pw)
	pw.show_view(pv, "", false)
	assert_true(_find(pw, "GreatProjectsSection") != null, "Live Year-0 Place 39 mounts GreatProjectsSection")
	assert_true(pw.section_text("works").contains("Tụ Linh Đại Trận"), "Live Year-0 Place 39 renders Hán-Việt title")

	var ab: AbodeScreen = auto_free(AbodeScreen.new())
	ab.loc = l
	add_child(ab)
	ab.show_view(ab_v, "", false)
	if bool(ab_v.get("has_home", false)):
		assert_true(_find(ab, "Jump_monument") != null, "Live Abode mounts Monument section jump")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(pw), "", "Zero raw lock emoji / built-in tooltips on live ProvinceWindow")
	assert_eq(_assert_no_raw_lock_emoji_or_builtin_tooltips(ab), "", "Zero raw lock emoji / built-in tooltips on live AbodeScreen")
	s.shutdown()
