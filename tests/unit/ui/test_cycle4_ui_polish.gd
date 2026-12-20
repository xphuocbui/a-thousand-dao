extends DaoTestSuite
## Cycle 4 — Lane C4-A: UI, Observer Auto-Pause & God Mode Polish unit & contract tests.
##
## Verifies:
## 1. MapView post-graph-colour `get_strategic_lens_legend()` matches rendered territory colours
##    (`get_sect_realm_colours()`) 1:1, and MapScreen bottom legend swatches stay 1:1 synced.
## 2. Default `"story"` auto-pause preset filters routine non-lethal duels, routine milestones,
##    and routine major bonds while keeping lethal/upset/arc duels, breakthroughs, deaths,
##    `coloc_betrayal`, Great Sect falls/schisms, and era transitions (and `"everything"` still
##    fires on all watched events; `ADR-0002` watchlist invariance holds).
## 3. `GodModeDrawer` rollback dropdown auto-syncs to `_latest_checkpoint_meta` whenever a new
##    checkpoint is recorded or cooldown warning fires (while still preserving manual slot picks
##    across unchanged refreshes), and Shatter Sect confirm clarifies cooldown rollback state.
## 4. `CharacterWindow` Biography v2 merges dual-ambition panels into one unified Life Trajectory
##    card, and `CharacterFinderWindow` widens the Realm column with clean ellipsis + tooltip.
## 5. `ADR-0006`: Zero `WorldDB` references in all modified `src/ui/` files.

const _MapView := preload("res://src/ui/map/map_view.gd")
const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _MapScreenScene := preload("res://src/ui/greybox/map_screen.tscn")
const _MapLensesPopover := preload("res://src/ui/hud/map_lenses_popover.gd")
const _GodModeDrawer := preload("res://src/ui/windows/god_mode_drawer.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _CharacterFinderWindow := preload("res://src/ui/windows/character_finder_window.gd")
const _ObserverSpotlightStrip := preload("res://src/ui/hud/observer_spotlight_strip.gd")
const _GameMenu := preload("res://src/ui/windows/game_menu.gd")
const _LineageTreeCanvas := preload("res://src/ui/widgets/lineage_tree_canvas.gd")

static var _gd_cached: GameData = null


static func _make_gd() -> GameData:
	if _gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_gd_cached = gd
	return _gd_cached


func _make_observer_session(seed_v: int = 6401) -> GameSession:
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null)
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game(seed_v, {"start_mode": "observer"}, null, "observer")
	assert_true(bool(r.get("ok", false)), "observer session booted cleanly")
	return s


func _pick_two_living_npcs(s: GameSession) -> Array[String]:
	var tbl: Dictionary = s.db.table_view("people")
	var pids: Array[String] = []
	for k in tbl.keys():
		var p: Dictionary = tbl[k] as Dictionary
		if bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			pids.append(str(k))
	pids.sort()
	return pids


func test_sect_realms_post_graph_colour_legend_matches_rendered_territories_1_to_1() -> void:
	var mv: MapView = auto_free(_MapView.new())
	mv._grid_size = Vector2i(32, 32)
	add_child(mv)
	# Provide 4 neighbouring sect territories with intentionally colliding pre-recolour hues
	# so `_assign_distinct_sect_realm_colours()` MUST recolour them.
	var colliding_hue := Color("#6E7F4F")
	var dto := {
		"lens_id": "sect_realms",
		"places": {
			"pl_1": {"ref_id": "sect_alpha", "pin_kind": "great_power", "score": 95.0, "tint": colliding_hue, "label": "Alpha Sect", "tile": Vector2(10.0, 10.0)},
			"pl_2": {"ref_id": "sect_beta", "pin_kind": "great_power", "score": 88.0, "tint": colliding_hue, "label": "Beta Sect", "tile": Vector2(14.0, 10.0)},
			"pl_3": {"ref_id": "sect_gamma", "pin_kind": "great_power", "score": 82.0, "tint": colliding_hue, "label": "Gamma Sect", "tile": Vector2(10.0, 14.0)},
			"pl_4": {"ref_id": "sect_delta", "pin_kind": "great_power", "score": 76.0, "tint": colliding_hue, "label": "Delta Sect", "tile": Vector2(14.0, 14.0)},
		},
		"legend": [
			{"id": "sect_alpha", "label": "#1 Alpha Sect", "color": colliding_hue, "cb_color": colliding_hue},
			{"id": "sect_beta", "label": "#2 Beta Sect", "color": colliding_hue, "cb_color": colliding_hue},
			{"id": "sect_gamma", "label": "#3 Gamma Sect", "color": colliding_hue, "cb_color": colliding_hue},
			{"id": "sect_delta", "label": "#4 Delta Sect", "color": colliding_hue, "cb_color": colliding_hue},
		],
	}
	mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, dto)

	var sect_cols: Dictionary = mv.get_sect_realm_colours()
	var post_legend: Array = mv.get_strategic_lens_legend()
	assert_eq(sect_cols.size(), 4, "graph-colouring assigned colours for all 4 sects")
	assert_eq(post_legend.size(), 4, "post-recolour legend retains all 4 sect entries")

	var unique_hex: Dictionary = {}
	for raw_le in post_legend:
		var le: Dictionary = raw_le as Dictionary
		var sid: String = str(le.get("id", ""))
		assert_true(sect_cols.has(sid), "legend sect '%s' exists in rendered territory palette" % sid)
		var leg_col: Color = le.get("color", Color.TRANSPARENT) as Color
		var map_col: Color = sect_cols[sid] as Color
		assert_true(
			leg_col.is_equal_approx(map_col),
			"legend swatch %s matches rendered territory colour %s 1:1 for %s" % [leg_col.to_html(false), map_col.to_html(false), sid]
		)
		var cb_col: Color = le.get("cb_color", Color.TRANSPARENT) as Color
		assert_true(cb_col.is_equal_approx(map_col), "legend cb_color synced 1:1 for %s" % sid)
		unique_hex[leg_col.to_html(false)] = true
	assert_eq(unique_hex.size(), 4, "all 4 neighbouring sect realms received distinct cartographic hues")

	# Clearing back to terrain clears the cached post-graph-coloured legend cleanly
	mv.set_strategic_lens_data("terrain", {})
	assert_true(mv.get_strategic_lens_legend().is_empty(), "terrain lens clears strategic lens legend")


func test_story_autopause_filters_routine_duels_bonds_milestones_and_keeps_high_stakes() -> void:
	var s: GameSession = _make_observer_session(6402)
	var pids: Array[String] = _pick_two_living_npcs(s)
	assert_true(pids.size() >= 2, "at least two living NPCs present")
	var pid_low: String = pids[0]
	var pid_high: String = pids[1]

	# Give pid_low realm_index 1 and pid_high realm_index 3 to test upset-victory detection cleanly
	var p_low: Dictionary = s.db.get_record("people", pid_low)
	p_low["realm_index"] = 1
	s.db.put("people", p_low)
	var p_high: Dictionary = s.db.get_record("people", pid_high)
	p_high["realm_index"] = 3
	s.db.put("people", p_high)

	assert_true(bool(s.observer_set_watch("npc", pid_low, true, 2).get("ok", false)))
	assert_true(bool(s.observer_set_watch("npc", pid_high, true, 2).get("ok", false)))

	# 1. Routine non-lethal coloc_duel (higher realm wins, not lethal, not upset) -> SKIPPED in story, FIRES in everything
	var ev_routine_coloc := {
		"id": "ev_c4_routine_coloc",
		"type": "coloc_duel",
		"year": s.year,
		"season": s.season,
		"people": [pid_high, pid_low],
		"data": {"a": pid_high, "b": pid_low, "winner": pid_high, "loser": pid_low, "lethal": false, "upset": false},
	}
	var ap_rc_story: Dictionary = s._collect_observer_auto_pause([ev_routine_coloc], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_rc_story.get("pause_triggered", true)), "routine non-lethal coloc_duel must NOT pause under story preset")
	var ap_rc_all: Dictionary = s._collect_observer_auto_pause([ev_routine_coloc], {"preset": "everything"}, {}, s.season_index())
	assert_true(bool(ap_rc_all.get("pause_triggered", false)), "routine non-lethal coloc_duel STILL pauses under everything preset")

	# 2. Routine non-lethal tick_duel (higher realm wins) -> SKIPPED in story, FIRES in everything
	var ev_routine_tick := {
		"id": "ev_c4_routine_tick",
		"type": "tick_duel",
		"year": s.year,
		"season": s.season,
		"people": [pid_high, pid_low],
		"data": {"refs": {"a": pid_high, "b": pid_low, "winner": pid_high}},
	}
	var ap_rt_story: Dictionary = s._collect_observer_auto_pause([ev_routine_tick], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_rt_story.get("pause_triggered", true)), "routine non-lethal tick_duel must NOT pause under story preset")
	var ap_rt_all: Dictionary = s._collect_observer_auto_pause([ev_routine_tick], {"preset": "everything"}, {}, s.season_index())
	assert_true(bool(ap_rt_all.get("pause_triggered", false)), "routine non-lethal tick_duel STILL pauses under everything preset")

	# 3. Upset victory against a higher realm (even without explicit upset flag!) -> PAUSES in story
	var ev_upset_inferred := {
		"id": "ev_c4_upset_duel",
		"type": "tick_duel",
		"year": s.year,
		"season": s.season,
		"people": [pid_low, pid_high],
		"data": {"refs": {"a": pid_low, "b": pid_high, "winner": pid_low}},
	}
	var ap_up_story: Dictionary = s._collect_observer_auto_pause([ev_upset_inferred], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_up_story.get("pause_triggered", false)), "upset victory against higher realm MUST pause under story preset")

	# 4. Lethal coloc_duel -> PAUSES in story
	var ev_lethal_coloc := {
		"id": "ev_c4_lethal_coloc",
		"type": "coloc_duel",
		"year": s.year,
		"season": s.season,
		"people": [pid_high, pid_low],
		"data": {"a": pid_high, "b": pid_low, "winner": pid_high, "loser": pid_low, "lethal": true, "upset": false},
	}
	var ap_lc_story: Dictionary = s._collect_observer_auto_pause([ev_lethal_coloc], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_lc_story.get("pause_triggered", false)), "lethal coloc_duel MUST pause under story preset")

	# 5. Arc-climax duel -> PAUSES in story
	var ev_arc_duel := {
		"id": "ev_c4_arc_duel",
		"type": "arc_duel",
		"year": s.year,
		"season": s.season,
		"people": [pid_low, pid_high],
		"data": {"arc_id": "arc_c4_test", "has_duel": true, "lethal": false, "a": pid_low, "b": pid_high},
	}
	var ap_ad_story: Dictionary = s._collect_observer_auto_pause([ev_arc_duel], {"preset": "story"}, {}, s.season_index())
	assert_true(bool(ap_ad_story.get("pause_triggered", false)), "arc_duel MUST pause under story preset")

	# 6. Routine watched_npc_major_bond -> SKIPPED in story, FIRES in everything
	var ev_bond := {
		"id": "ev_c4_bond",
		"type": "tie_formed",
		"year": s.year,
		"season": s.season,
		"people": [pid_low, pid_high],
		"data": {"tie_kind": "ket_nghia"},
	}
	var ap_bond_story: Dictionary = s._collect_observer_auto_pause([ev_bond], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_bond_story.get("pause_triggered", true)), "routine major bond must NOT pause under story preset")
	var ap_bond_all: Dictionary = s._collect_observer_auto_pause([ev_bond], {"preset": "everything"}, {}, s.season_index())
	assert_true(bool(ap_bond_all.get("pause_triggered", false)), "major bond STILL pauses under everything preset")

	# 7. Routine milestone (`seclusion_trial`) -> SKIPPED in story, FIRES in everything;
	#    Legendary climax milestone (`forge_signature_art_or_relic`, succeeded) -> PAUSES in story
	var ev_routine_ms := {
		"id": "ev_c4_routine_ms",
		"type": "milestone_outcome",
		"year": s.year,
		"season": s.season,
		"people": [pid_low],
		"data": {"kind": "seclusion_trial", "outcome": "succeeded"},
	}
	var ap_rms_story: Dictionary = s._collect_observer_auto_pause([ev_routine_ms], {"preset": "story"}, {}, s.season_index())
	assert_false(bool(ap_rms_story.get("pause_triggered", true)), "routine milestone must NOT pause under story preset")
	var ap_rms_all: Dictionary = s._collect_observer_auto_pause([ev_routine_ms], {"preset": "everything"}, {}, s.season_index())
	assert_true(bool(ap_rms_all.get("pause_triggered", false)), "routine milestone STILL pauses under everything preset")

	# 8. Breakthrough, coloc_betrayal, Great Sect schism, and Age transition -> PAUSE in story
	var high_signal_events := [
		{"id": "ev_c4_bt", "type": "tick_breakthrough", "year": s.year, "season": s.season, "people": [pid_low], "data": {"realm_index": 2}},
		{"id": "ev_c4_betray", "type": "npc_agency", "year": s.year, "season": s.season, "people": [pid_low, pid_high], "data": {"kind": "coloc_betrayal", "outcome": "betrayal"}},
		{"id": "ev_c4_schism", "type": "great_power_shift", "year": s.year, "season": s.season, "people": [], "sects": ["s_a"], "data": {"sect_id": "s_a", "kind": "sect_schism"}},
		{"id": "ev_c4_era", "type": "dynamic_era_shift", "year": s.year, "season": s.season, "people": [], "data": {"era_id": "era_blood_strife"}},
	]
	for hs_ev in high_signal_events:
		var ap_hs: Dictionary = s._collect_observer_auto_pause([hs_ev], {"preset": "story"}, {}, s.season_index())
		assert_true(bool(ap_hs.get("pause_triggered", false)), "high-signal event '%s' MUST pause under story preset" % str(hs_ev["id"]))


func test_god_mode_drawer_rollback_dropdown_syncs_with_latest_checkpoint_and_shatter_cooldown_copy() -> void:
	var s: GameSession = _make_observer_session(6403)
	s.enable_sandbox_mode()
	var drawer: GodModeDrawer = auto_free(_GodModeDrawer.new())
	var loc := Loc.new()
	loc.set_locale("en")
	drawer.setup(loc, s)
	add_child(drawer)
	await get_tree().process_frame

	var opt: OptionButton = drawer.get_checkpoint_selector()
	assert_true(opt != null, "checkpoint selector OptionButton exists")

	# Step 1: Initial Slot 1 ("Bless Bloodline")
	var cp1 := {
		"slot": 1,
		"slot_name": "divine_checkpoint_6403_1",
		"year": s.year,
		"season": s.season,
		"decree_label": "Bless Bloodline",
		"unix": int(Time.get_unix_time_from_system()) - 300,
		"state_hash": "hash_1",
	}
	drawer.set_checkpoints([cp1])
	assert_eq(drawer.get_selected_checkpoint_slot(), 1, "initial single checkpoint selects slot 1")

	# Step 2: New Slot 2 ("Drop Relic Lure") recorded -> dropdown MUST auto-sync to Slot 2 (NOT stay stuck on Slot 1!)
	var cp2 := {
		"slot": 2,
		"slot_name": "divine_checkpoint_6403_2",
		"year": s.year,
		"season": s.season,
		"decree_label": "Drop Relic Lure",
		"unix": int(Time.get_unix_time_from_system()) - 10,
		"state_hash": "hash_2",
	}
	drawer.set_checkpoints([cp2, cp1])
	assert_eq(drawer.get_selected_checkpoint_slot(), 2, "new checkpoint auto-syncs dropdown to latest slot 2")
	assert_true(opt.visible and opt.selected >= 0, "dropdown visible and has valid selection")
	assert_true(
		opt.get_item_text(opt.selected).contains("Drop Relic Lure"),
		"dropdown label matches latest checkpoint: %s" % opt.get_item_text(opt.selected)
	)

	# Step 3: User manually selects Slot 1 -> unchanged refresh preserves manual pick
	assert_true(drawer.select_checkpoint_slot(1), "manual select_checkpoint_slot(1) succeeds")
	assert_eq(drawer.get_selected_checkpoint_slot(), 1)
	drawer.set_checkpoints([cp2, cp1])
	assert_eq(drawer.get_selected_checkpoint_slot(), 1, "unchanged checkpoint list preserves manual slot 1 pick")

	# Step 4: Cooldown warning fires advertising cp2 -> dropdown MUST re-sync to cp2 so banner & dropdown agree!
	drawer.set_checkpoint_cooldown_warning("Cooldown active", cp2, 120)
	assert_eq(drawer.get_selected_checkpoint_slot(), 2, "cooldown warning auto-syncs dropdown to advertised active checkpoint")
	assert_true(
		opt.get_item_text(opt.selected).contains("Drop Relic Lure"),
		"dropdown matches cooldown banner decree: %s" % opt.get_item_text(opt.selected)
	)
	var warn_lbl: Label = drawer.find_child("CheckpointCooldownWarnLabel", true, false) as Label
	assert_true(warn_lbl != null and warn_lbl.text.contains("Drop Relic Lure"), "amber cooldown banner cites Drop Relic Lure")

	# Step 5: Shatter Great Sect confirmation dialog during 120s cooldown clarifies last saved checkpoint
	drawer.select_tab(_GodModeDrawer.TAB_RULES_FORGE)
	drawer._fold_states["rf_shatter_sect"] = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	var btn_arm_shatter: Button = drawer.find_child("BtnArmShatterSect", true, false) as Button
	if btn_arm_shatter != null and not btn_arm_shatter.disabled:
		btn_arm_shatter.pressed.emit()
		await get_tree().process_frame
		var conf_box: Control = drawer.find_child("InlineConfirm_rf_shatter_sect", true, false) as Control
		assert_true(conf_box != null and conf_box.visible, "Shatter Sect confirmation armed")
		var joined_conf: String = ""
		for lnd in conf_box.find_children("*", "Label", true, false):
			joined_conf += " | " + (lnd as Label).text
		assert_true(
			joined_conf.contains("Drop Relic Lure") and joined_conf.contains("Year %d" % s.year),
			"Shatter confirm during cooldown explicitly cites last saved checkpoint: %s" % joined_conf
		)


func test_biography_v2_unifies_dual_ambition_and_finder_widens_realm_column() -> void:
	var loc := Loc.new()
	loc.set_locale("en")
	var cw: CharacterWindow = auto_free(_CharacterWindow.new())
	cw.loc = loc
	cw.observer_mode = true
	cw.sandbox_mode = true
	add_child(cw)

	cw._bio_v2_cached_data = {
		"found": true,
		"person_id": "p_c4_uni",
		"active_milestone": {
			"active": true,
			"visible": true,
			"kind": "forge_signature_art_or_relic",
			"label": "Forge Azure Sword",
			"progress": 2,
			"duration": 4,
			"intent_text": "Gathering spirit ore at Jade Peak.",
		},
		"memories": [],
		"lineage_tree": {},
	}
	var char_view := {
		"id": "p_c4_uni",
		"name": "Lâm Thanh",
		"alive": true,
		"is_player": false,
		"realm_index": 2,
		"realm_label": "Golden Core Early",
		"sect_name": "Azure Cloud Sect",
		"agency_readout": {
			"visible": true,
			"tier": 0,
			"prominence_key": "ui.char.prominence.tier_0",
			"goal_label": "Attend Jade Auction",
			"goal_desc": "Seeking rare spirit herbs.",
			"travel": {"active": false},
		},
		"location_name": "Jade Peak",
	}
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame

	# Unified card: AmbitionV2Strip is a borderless VBoxContainer INSIDE AmbitionRouteInset (NOT two separate PanelContainers!)
	var inset: Control = cw.find_child("AmbitionRouteInset", true, false) as Control
	var strip: Control = cw.find_child("AmbitionV2Strip", true, false) as Control
	assert_true(inset != null and strip != null, "unified Life Trajectory card renders both AmbitionRouteInset and AmbitionV2Strip")
	assert_true(inset.is_ancestor_of(strip), "AmbitionV2Strip sits inside unified AmbitionRouteInset (no duplicate box)")
	assert_false(strip is PanelContainer, "inner AmbitionV2Strip is borderless when merged into unified card")

	var hdr_lbl: Label = inset.find_child("AmbitionHeaderLabel", true, false) as Label
	var ms_lbl: Label = inset.find_child("AmbitionV2Label", true, false) as Label
	var sub_hdr: Label = inset.find_child("AmbitionGoalSubHeader", true, false) as Label
	var rule_nd: Node = inset.find_child("LifeTrajectoryRule", true, false)
	assert_true(hdr_lbl != null and hdr_lbl.text == "Life Trajectory", "unified header says Life Trajectory: %s" % (hdr_lbl.text if hdr_lbl else "null"))
	assert_true(ms_lbl != null and ms_lbl.text.contains("Life Milestone:") and ms_lbl.text.contains("2/4"), "sub-row 1 labelled Life Milestone: %s" % (ms_lbl.text if ms_lbl else "null"))
	assert_true(sub_hdr != null and sub_hdr.text.contains("Active Goal & Route"), "sub-row 2 labelled Active Goal & Route: %s" % (sub_hdr.text if sub_hdr else "null"))
	assert_true(rule_nd != null, "hairline divider separates Life Milestone from Active Goal & Route")

	# CharacterFinderWindow Realm column width >= 210 px (218 px)
	assert_true(_CharacterFinderWindow.COL_W_REALM >= 210.0, "Realm column widened to prevent Foundation Establishment clipping")


func test_adr0002_watchlist_invariance_under_retuned_story_preset() -> void:
	var s_unwatched: GameSession = _make_observer_session(6405)
	var s_watched: GameSession = _make_observer_session(6405)
	var pids: Array[String] = _pick_two_living_npcs(s_watched)
	for i in mini(4, pids.size()):
		assert_true(bool(s_watched.observer_set_watch("npc", pids[i], true, 2).get("ok", false)))
	for _step in 4:
		s_unwatched.observer_step("1x", {"preset": "story"}, {})
		s_watched.observer_step("1x", {"preset": "story"}, {})
	# Compare core world simulation tables (people, places, sects, items, events) excluding UI-only w_observer_state.
	var d_unw: Dictionary = s_unwatched.to_dict(false)
	var d_wat: Dictionary = s_watched.to_dict(false)
	for tbl_k in ["people", "places", "sects", "items"]:
		assert_eq(
			JSON.stringify(d_unw.get(tbl_k, {})),
			JSON.stringify(d_wat.get(tbl_k, {})),
			"ADR-0002: table '%s' is bit-identical regardless of watched NPCs" % tbl_k
		)


func test_adr0006_zero_worlddb_references_in_modified_ui_files() -> void:
	var ui_files := [
		"res://src/ui/greybox/map_screen.gd",
		"res://src/ui/map/map_view.gd",
		"res://src/ui/hud/map_lenses_popover.gd",
		"res://src/ui/hud/observer_spotlight_strip.gd",
		"res://src/ui/windows/god_mode_drawer.gd",
		"res://src/ui/windows/character_window.gd",
		"res://src/ui/windows/character_finder_window.gd",
		"res://src/ui/windows/game_menu.gd",
		"res://src/ui/widgets/lineage_tree_canvas.gd",
	]
	for p in ui_files:
		var src: String = FileAccess.get_file_as_string(p)
		assert_true(src != "", "read %s" % p)
		var code_hits: Array[String] = []
		var line_no: int = 0
		for raw_ln in src.split("\n"):
			line_no += 1
			var trimmed: String = raw_ln.strip_edges()
			if trimmed.begins_with("#"):
				continue
			var hash_idx: int = trimmed.find("#")
			var code_part: String = trimmed.substr(0, hash_idx) if hash_idx >= 0 else trimmed
			if code_part.contains("WorldDB"):
				code_hits.append("%s:%d" % [p, line_no])
		assert_true(code_hits.is_empty(), "ADR-0006: zero WorldDB code references in %s (found: %s)" % [p, str(code_hits)])


func test_observer_spotlight_strip_en_realm_formatting_and_no_vi_leak() -> void:
	var loc := Loc.new()
	loc.set_locale("en")
	var strip: ObserverSpotlightStrip = auto_free(_ObserverSpotlightStrip.new())
	strip.setup(loc)
	add_child(strip)

	# Simulate raw GameSession / GameQuery entries that still carry Vietnamese realm_label strings
	var entries := [
		{"pid": "p_sp_1", "name": "Nhiếp Tần Sa", "alive": true, "realm_index": 3, "realm_label": "Nguyên Anh Đại viên mãn", "place_name": "Jade Peak"},
		{"pid": "p_sp_2", "name": "Dụ Tĩnh Lưu", "alive": true, "realm_index": 2, "realm_label": "Kết Đan Hậu kỳ", "place_name": "Azure Valley"},
		{"pid": "p_sp_3", "name": "Đàm Tùng Lại", "alive": true, "realm_index": 1, "stage": 1, "realm_label": "Trúc Cơ Trung kỳ", "place_name": "Pine Gate"},
		{"pid": "p_sp_4", "name": "Lý Khê Thư", "alive": true, "realm_index": 4, "stage": 0, "realm_label": "Hóa Thần Sơ kỳ", "place_name": "Cloud Summit"},
	]
	strip.refresh(entries, "p_sp_1")
	await get_tree().process_frame

	var banned_vi := ["Nguyên Anh", "Đại viên mãn", "Kết Đan", "Trúc Cơ", "Hóa Thần", "Luyện Khí", "Hậu kỳ", "Trung kỳ", "Sơ kỳ"]
	var expected_en := {
		"p_sp_1": "Nascent Soul · Peak",
		"p_sp_2": "Core Formation · Late",
		"p_sp_3": "Foundation Establishment · Mid",
		"p_sp_4": "Deity Transformation · Early",
	}
	for pid in expected_en:
		var sub_lbl: Label = strip.find_child("SpotlightSubtitle_" + pid, true, false) as Label
		assert_true(sub_lbl != null, "subtitle label exists for %s" % pid)
		assert_eq(sub_lbl.text, str(expected_en[pid]), "EN spotlight subtitle formatted cleanly for %s" % pid)
		assert_eq(sub_lbl.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "subtitle uses ellipsis overrun")
		for vi_tok in banned_vi:
			assert_false(sub_lbl.text.contains(vi_tok), "EN spotlight subtitle must NEVER leak Vietnamese '%s' (got '%s')" % [vi_tok, sub_lbl.text])

	# Switching locale to VI renders proper Vietnamese realm subtitles
	loc.set_locale("vi")
	await get_tree().process_frame
	var sub_vi_1: Label = strip.find_child("SpotlightSubtitle_p_sp_1", true, false) as Label
	assert_true(sub_vi_1 != null and sub_vi_1.text.contains("Nguyên Anh") and sub_vi_1.text.contains("Đại viên mãn"), "VI spotlight subtitle keeps proper Vietnamese: %s" % (sub_vi_1.text if sub_vi_1 else "null"))


func test_map_screen_passes_colorblind_key_to_map_lens_data() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_screen.gd")
	assert_true(src != "", "read map_screen.gd")
	var call_idx: int = src.find("GameQuery.map_lens_data(")
	assert_true(call_idx >= 0, "found GameQuery.map_lens_data call in map_screen.gd")
	var snippet: String = src.substr(call_idx, 240)
	assert_true(snippet.contains("\"colorblind\""), "map_screen.gd passes 'colorblind' key to GameQuery.map_lens_data: %s" % snippet)
	assert_false(snippet.contains("\"colourblind\""), "map_screen.gd must NOT pass misspelled 'colourblind' key to GameQuery.map_lens_data")


func test_god_mode_drawer_live_cooldown_countdown_and_non_overlapping_bounds() -> void:
	var s: GameSession = _make_observer_session(6407)
	s.enable_sandbox_mode()
	var loc := Loc.new()
	loc.set_locale("en")
	var drawer: GodModeDrawer = auto_free(_GodModeDrawer.new())
	drawer.setup(s, loc)
	add_child(drawer)
	await get_tree().process_frame

	var now_u: int = int(Time.get_unix_time_from_system())
	var cp_recent := {
		"slot": 2,
		"slot_name": "divine_checkpoint_6407_2",
		"year": s.year,
		"season": s.season,
		"decree_label": "Drop Relic Lure (Long Title Verification)",
		"unix": now_u - 36,
		"state_hash": "hash_cd_live",
	}
	var cp_older := {
		"slot": 1,
		"slot_name": "divine_checkpoint_6407_1",
		"year": s.year,
		"season": s.season,
		"decree_label": "Bless Bloodline",
		"unix": now_u - 300,
		"state_hash": "hash_cd_old",
	}
	drawer.set_checkpoints([cp_recent, cp_older])
	drawer.set_checkpoint_cooldown_warning("Cooldown active", cp_recent, 120)
	await get_tree().process_frame

	# 1. Live remaining seconds (~84s) instead of static 120s
	var rem_live: int = drawer.get_checkpoint_cooldown_remaining_sec(now_u)
	assert_eq(rem_live, 84, "live remaining cooldown equals 120 - 36 = 84s")
	var warn_lbl: Label = drawer.find_child("CheckpointCooldownWarnLabel", true, false) as Label
	assert_true(warn_lbl != null and warn_lbl.visible, "cooldown warning label visible")
	assert_true(
		warn_lbl.text.contains("Next auto-checkpoint in ") and not warn_lbl.text.contains("120s"),
		"cooldown banner shows live remaining seconds instead of static 120s: %s" % warn_lbl.text
	)

	# 2. Graceful 0s / expired fallback
	var cp_expired := cp_recent.duplicate(true)
	cp_expired["unix"] = now_u - 150
	drawer.set_checkpoint_cooldown_warning("Cooldown active", cp_expired, 120)
	await get_tree().process_frame
	assert_eq(drawer.get_checkpoint_cooldown_remaining_sec(now_u), 0, "expired cooldown reports 0s remaining")
	assert_true(warn_lbl.text.contains("Auto-checkpoint ready"), "expired cooldown falls back gracefully: %s" % warn_lbl.text)

	# 3. Non-overlapping bounds check at both 1080p and 720p (drawer min width <= DRAWER_WIDTH & right edge < Z2 left edge)
	drawer.select_tab(_GodModeDrawer.TAB_RULES_FORGE)
	await get_tree().process_frame
	var min_w: float = drawer.get_combined_minimum_size().x
	assert_true(
		min_w <= _GodModeDrawer.DRAWER_WIDTH + 0.5,
		"GodModeDrawer min width (%.1f) must not exceed DRAWER_WIDTH (%.1f) with long checkpoint dropdown items"
		% [min_w, _GodModeDrawer.DRAWER_WIDTH]
	)
	for vp in [Vector2(1920.0, 1080.0), Vector2(1280.0, 720.0)]:
		var layout: Dictionary = _MapScreen.compute_observer_layout_rects(
			vp, {"mode": "OBSERVER_GOD", "drawer_open": true, "z6_open": false, "banner_open": false}
		)
		var d_rect: Rect2 = layout["drawer"] as Rect2
		var z2_rect: Rect2 = layout["z2"] as Rect2
		assert_true(
			d_rect.end.x <= z2_rect.position.x - 4.0,
			"GodModeDrawer right edge (%.1f) stays strictly left of Z2 nav (%.1f) at %s"
			% [d_rect.end.x, z2_rect.position.x, str(vp)]
		)
		assert_false(d_rect.intersects(z2_rect), "GodModeDrawer and Z2 nav have zero intersection at %s" % str(vp))

	# 4. CharacterFinderWindow rebalanced column widths prevent Age/Span & Memories ellipsis
	assert_true(_CharacterFinderWindow.COL_W_AGE >= 74.0, "Age/Span column widened >= 74 px to fit 520/1,000")
	assert_true(_CharacterFinderWindow.COL_W_MEMORIES >= 68.0, "Memories column widened >= 68 px to fit header")


func test_game_menu_observer_storyteller_preset_picker_and_startup_spec() -> void:
	var m: GameMenu = auto_free(_GameMenu.new())
	m.settings = PlayerSettings.new({}, "")
	var loc := Loc.new()
	loc.set_locale("en")
	m.loc = loc
	add_child(m)

	m.open_menu("new_game")
	m.set_start_mode("observer")
	await get_tree().process_frame

	assert_eq(m.selected_storyteller_preset(), "standard", "default Observer Storyteller preset is 'standard'")
	var opt: OptionButton = m.find_child("ObserverStorytellerPreset", true, false) as OptionButton
	assert_true(opt != null, "Observer New Game exposes ObserverStorytellerPreset OptionButton")
	assert_eq(opt.item_count, 4, "Storyteller preset picker offers all 4 presets")

	var found_ids: Array[String] = []
	for i in opt.item_count:
		found_ids.append(str(opt.get_item_metadata(i)))
	assert_eq(
		found_ids,
		["standard", "peaceful_dao", "turbulent_jianghu", "cataclysmic_chaos"],
		"preset picker metadata covers all 4 canonical Storyteller presets"
	)

	# Selecting Turbulent Jianghu emits storyteller_preset == "turbulent_jianghu"
	m.set_storyteller_preset("turbulent_jianghu")
	await get_tree().process_frame
	assert_eq(m.selected_storyteller_preset(), "turbulent_jianghu")
	var specs: Array = []
	m.new_game_requested.connect(func(spec: Dictionary): specs.append(spec))
	var start_btn: Button = m.find_child("StartNewGame", true, false) as Button
	assert_true(start_btn != null, "StartNewGame button present")
	start_btn.pressed.emit()
	assert_eq(specs.size(), 1, "StartNewGame emits Observer spec")
	assert_eq(str(specs[0].get("start_mode", "")), "observer")
	assert_eq(str(specs[0].get("storyteller_preset", "")), "turbulent_jianghu", "Observer spec passes selected storyteller_preset")


func test_lineage_tree_canvas_respects_stored_sex_and_produces_varied_portraits() -> void:
	var tree: LineageTreeCanvas = auto_free(_LineageTreeCanvas.new())
	tree.size = Vector2(760.0, 360.0)
	add_child(tree)

	var loc := Loc.new()
	loc.set_locale("en")

	# 12-member lineage tree sharing the same sect & realm tier with explicit stored sex!
	var children := [
		{"id": "p_ch_1", "name": "Lâm Nhất", "alive": true, "sex": "m", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_ch_2", "name": "Lâm Nhị", "alive": true, "sex": "m", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_ch_3", "name": "Lâm Tam", "alive": true, "sex": "f", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_ch_4", "name": "Lâm Tứ", "alive": true, "sex": "f", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
	]
	var disciples := [
		{"id": "p_di_1", "name": "Trần Sơn", "alive": true, "sex": "m", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_di_2", "name": "Trần Phong", "alive": true, "sex": "f", "realm_index": 1, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
	]
	var grandchildren := [
		{"id": "p_gc_1", "name": "Lâm Vân", "alive": true, "sex": "f", "realm_index": 0, "parent_id": "p_ch_1", "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_gc_2", "name": "Lâm Hà", "alive": true, "sex": "f", "realm_index": 0, "parent_id": "p_ch_2", "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_gc_3", "name": "Lâm Huy", "alive": true, "sex": "m", "realm_index": 0, "parent_id": "p_ch_3", "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		{"id": "p_gc_4", "name": "Lâm Vũ", "alive": true, "sex": "m", "realm_index": 0, "parent_id": "p_ch_4", "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
	]
	var dto := {
		"subject": {"id": "p_subj", "name": "Hình Trọng Sơn", "alive": true, "sex": "m", "realm_index": 2, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
		"blood": {
			"grandparents": [],
			"parents": [],
			"children": children,
			"grandchildren": grandchildren,
		},
		"su_mon": {
			"grandmasters": [],
			"masters": [
				{"id": "p_mst_1", "name": "Trầm Tịch Dương", "alive": false, "sex": "m", "realm_index": 3, "sect_id": "minor_s1", "sect_name": "Vũ Linh Đường"},
			],
			"disciples": disciples,
			"granddisciples": [],
		},
	}

	tree.set_lineage_tree(dto, loc)
	await get_tree().process_frame

	var descs: Array = tree.get_node_descriptors()
	assert_eq(descs.size(), 12, "all 12 lineage members rendered")

	var expected_sex := {
		"p_subj": "m", "p_mst_1": "m",
		"p_ch_1": "m", "p_ch_2": "m", "p_ch_3": "f", "p_ch_4": "f",
		"p_di_1": "m", "p_di_2": "f",
		"p_gc_1": "f", "p_gc_2": "f", "p_gc_3": "m", "p_gc_4": "m",
	}
	var unique_portraits: Dictionary = {}
	for raw_d in descs:
		var dd: Dictionary = raw_d as Dictionary
		var nid: String = str(dd.get("id", ""))
		var pkey: String = str(dd.get("portrait_key", ""))
		var exp_s: String = str(expected_sex.get(nid, ""))
		assert_true(bool(dd.get("has_real_portrait", false)), "node %s has a real portrait" % nid)
		assert_eq(str(dd.get("sex", "")), exp_s, "node %s respects stored sex '%s'" % [nid, exp_s])
		assert_true(
			pkey.begins_with("type/%s_" % exp_s),
			"node %s portrait key '%s' matches stored sex '%s'" % [nid, pkey, exp_s]
		)
		unique_portraits[pkey] = true

	assert_true(
		unique_portraits.size() >= 4,
		"12-member lineage tree must show >= 4 distinct portraits (got %d: %s)" % [unique_portraits.size(), str(unique_portraits.keys())]
	)


func test_cycle5_bottom_legend_labels_visible_width_and_all_6_powers_at_720p_and_1080p() -> void:
	var s: GameSession = _make_observer_session(6501)
	var ms: Control = auto_free(_MapScreenScene.instantiate() as Control)
	ms._args = PackedStringArray(["--ratings-off", "--locale=en"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	await get_tree().process_frame
	await get_tree().process_frame

	var dto_6gp := {
		"lens_id": "sect_realms",
		"places": {
			"pl_1": {"ref_id": "gp_1", "pin_kind": "great_power", "score": 1.0, "tint": Color("#4A6B3E"), "label": "#1 Thiên Xu Tông", "tile": Vector2(10.0, 10.0)},
			"pl_2": {"ref_id": "gp_2", "pin_kind": "great_power", "score": 0.83, "tint": Color("#4A6B3E"), "label": "#2 Lạc Hà Cung", "tile": Vector2(60.0, 10.0)},
			"pl_3": {"ref_id": "gp_3", "pin_kind": "great_power", "score": 0.67, "tint": Color("#4A6B3E"), "label": "#3 Thính Vũ Các", "tile": Vector2(110.0, 10.0)},
			"pl_4": {"ref_id": "gp_4", "pin_kind": "great_power", "score": 0.50, "tint": Color("#4A6B3E"), "label": "#4 Bách Thảo Cốc", "tile": Vector2(10.0, 60.0)},
			"pl_5": {"ref_id": "gp_5", "pin_kind": "great_power", "score": 0.33, "tint": Color("#4A6B3E"), "label": "#5 Tùng Đào Kiếm Phái", "tile": Vector2(60.0, 60.0)},
			"pl_6": {"ref_id": "gp_6", "pin_kind": "great_power", "score": 0.17, "tint": Color("#4A6B3E"), "label": "#6 Cửu Thiều Cung", "tile": Vector2(110.0, 60.0)},
		},
		"legend": [
			{"id": "gp_1", "label": "#1 Thiên Xu Tông", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "gp_2", "label": "#2 Lạc Hà Cung", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "gp_3", "label": "#3 Thính Vũ Các", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "gp_4", "label": "#4 Bách Thảo Cốc", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "gp_5", "label": "#5 Tùng Đào Kiếm Phái", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
			{"id": "gp_6", "label": "#6 Cửu Thiều Cung", "pin_kind": "great_power", "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")},
		],
	}
	ms._map._grid_size = Vector2i(140, 100)
	ms._map.set_strategic_lens_data(MapView.MODE_SECT_REALMS, dto_6gp)
	ms._last_grand_sim_lens_legend = ms._map.get_strategic_lens_legend()

	for vp in [Vector2(1920.0, 1080.0), Vector2(1280.0, 720.0)]:
		ms.size = vp
		ms._update_mode_legend(MapView.MODE_SECT_REALMS)
		ms._layout_bottom_toolbar()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(ms._mode_legend.visible, "bottom legend visible at %s" % str(vp))
		var lbl_nodes: Array = ms._mode_legend.find_children("LegendLabel_*", "Label", true, false)
		assert_eq(lbl_nodes.size(), 6, "ALL 6 Great Powers rendered in bottom legend at %s" % str(vp))
		for raw_ln in lbl_nodes:
			var cl: Label = raw_ln as Label
			assert_true(cl.visible, "%s visible at %s" % [cl.name, str(vp)])
			assert_true(
				cl.size.x >= 20.0,
				"%s ('%s') width %.1f >= 20.0 px (never collapsed to 0 px) at %s" % [cl.name, cl.text, cl.size.x, str(vp)]
			)

	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)


func test_cycle5_sect_realms_6_great_powers_strictly_unique_colours_normal_and_cb() -> void:
	for cb_on in [false, true]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(200, 200)
		mv.set_accessibility(false, cb_on)
		add_child(mv)
		# Place 6 Great Powers far apart (non-adjacent!) plus 3 minor sect HQs with score 0.5
		# that previously outranked GP #5 (0.333) and GP #6 (0.167).
		var dto := {
			"lens_id": "sect_realms",
			"places": {
				"pl_gp1": {"ref_id": "gp_1", "pin_kind": "great_power", "score": 1.00, "tint": Color("#4E7F2E"), "label": "#1 GP1", "tile": Vector2(10.0, 10.0)},
				"pl_gp2": {"ref_id": "gp_2", "pin_kind": "great_power", "score": 0.83, "tint": Color("#4E7F2E"), "label": "#2 GP2", "tile": Vector2(180.0, 10.0)},
				"pl_gp3": {"ref_id": "gp_3", "pin_kind": "great_power", "score": 0.67, "tint": Color("#4E7F2E"), "label": "#3 GP3", "tile": Vector2(10.0, 180.0)},
				"pl_gp4": {"ref_id": "gp_4", "pin_kind": "great_power", "score": 0.50, "tint": Color("#4E7F2E"), "label": "#4 GP4", "tile": Vector2(180.0, 180.0)},
				"pl_gp5": {"ref_id": "gp_5", "pin_kind": "great_power", "score": 0.33, "tint": Color("#4E7F2E"), "label": "#5 GP5", "tile": Vector2(95.0, 10.0)},
				"pl_gp6": {"ref_id": "gp_6", "pin_kind": "great_power", "score": 0.17, "tint": Color("#4E7F2E"), "label": "#6 GP6", "tile": Vector2(95.0, 180.0)},
				"pl_m1": {"ref_id": "minor_1", "pin_kind": "sect_seat", "score": 0.50, "tint": Color("#4E7F2E"), "label": "Minor 1", "tile": Vector2(95.0, 95.0)},
				"pl_m2": {"ref_id": "minor_2", "pin_kind": "sect_seat", "score": 0.50, "tint": Color("#4E7F2E"), "label": "Minor 2", "tile": Vector2(140.0, 95.0)},
				"pl_m3": {"ref_id": "minor_3", "pin_kind": "sect_seat", "score": 0.50, "tint": Color("#4E7F2E"), "label": "Minor 3", "tile": Vector2(50.0, 95.0)},
			},
			"legend": [
				{"id": "gp_1", "label": "#1 GP1", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
				{"id": "gp_2", "label": "#2 GP2", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
				{"id": "gp_3", "label": "#3 GP3", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
				{"id": "gp_4", "label": "#4 GP4", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
				{"id": "gp_5", "label": "#5 GP5", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
				{"id": "gp_6", "label": "#6 GP6", "pin_kind": "great_power", "color": Color("#4E7F2E"), "cb_color": Color("#4E7F2E")},
			],
		}
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, dto)
		var sect_cols: Dictionary = mv.get_sect_realm_colours()
		var leg: Array = mv.get_strategic_lens_legend()
		var gp_hexes: Dictionary = {}
		for i in range(1, 7):
			var sid: String = "gp_%d" % i
			assert_true(sect_cols.has(sid), "Great Power %s assigned colour (cb=%s)" % [sid, str(cb_on)])
			var hex: String = (sect_cols[sid] as Color).to_html(false).to_upper()
			gp_hexes[hex] = true
		assert_eq(
			gp_hexes.size(),
			6,
			"all 6 Great Powers receive 6 strictly unique colours even when non-adjacent (cb=%s, got %s)"
			% [str(cb_on), str(gp_hexes.keys())]
		)
		for raw_le in leg:
			var le: Dictionary = raw_le as Dictionary
			var lsid: String = str(le.get("id", ""))
			assert_true(
				(le["color"] as Color).is_equal_approx(sect_cols[lsid] as Color),
				"_gsl_final_legend synced 1:1 with _gsl_sect_colours for %s (cb=%s)" % [lsid, str(cb_on)]
			)


func test_cycle5_titans_relics_unified_4_way_palette_across_query_map_and_popover() -> void:
	var s: GameSession = _make_observer_session(6502)
	s.enable_sandbox_mode()
	var places: Array = GameQuery.known_places(s)
	assert_false(places.is_empty())
	var lure_place: String = str((places[0] as Dictionary).get("id", ""))
	assert_true(bool(s.god_mode_op("drop_relic_lure", {"place_id": lure_place, "tier": 2, "element": "hoa"}).get("ok", false)))

	var mv: MapView = auto_free(_MapView.new())
	var pop: Control = auto_free(_MapLensesPopover.new())
	var loc := Loc.new()
	loc.set_locale("en")
	pop.setup(loc)

	var expected := {
		false: {
			"ht_titan": "#C4451C",
			"na_titan": "#6E4898",
			"relic": "#D4A017",
			"relic_lure": "#0096A6",
		},
		true: {
			"ht_titan": "#D55E00",
			"na_titan": "#CC79A7",
			"relic": "#E69F00",
			"relic_lure": "#56B4E9",
		},
	}

	for cb_on in [false, true]:
		pop.set_colourblind(cb_on)
		var exp_map: Dictionary = expected[cb_on] as Dictionary
		var q_dto: Dictionary = GameQuery.map_lens_data(s, "titans_relics", {"colorblind": cb_on})
		var q_leg: Array = Array(q_dto.get("legend", []))
		assert_eq(q_leg.size(), 4, "QueryGrandSim titans_relics legend has 4 canonical entries (cb=%s)" % str(cb_on))
		for raw_qe in q_leg:
			var qe: Dictionary = raw_qe as Dictionary
			var qid: String = str(qe.get("id", ""))
			assert_true(exp_map.has(qid), "QueryGrandSim legend id '%s' in canonical 4-way set" % qid)
			var exp_c := Color(str(exp_map[qid]))
			assert_true((qe["color"] as Color).is_equal_approx(exp_c), "Query legend '%s' matches %s (cb=%s)" % [qid, str(exp_map[qid]), str(cb_on)])
			var pin_spec: Dictionary = mv._gsl_pin_visual_spec(MapView.MODE_TITANS_RELICS, qid, "", exp_c, 0.9, "T", 1, cb_on)
			var ring_c: Color = pin_spec["ring"] as Color
			assert_true(
				is_equal_approx(ring_c.r, exp_c.r) and is_equal_approx(ring_c.g, exp_c.g) and is_equal_approx(ring_c.b, exp_c.b),
				"MapView ring '%s' matches %s (cb=%s)" % [qid, str(exp_map[qid]), str(cb_on)]
			)
		var pop_sws: Array[Dictionary] = pop._default_swatches_for("titans_relics")
		assert_eq(pop_sws.size(), 4, "MapLensesPopover fallback has all 4 titans_relics entries (cb=%s)" % str(cb_on))
		for psw in pop_sws:
			var pid_k: String = str(psw.get("id", ""))
			var exp_c2 := Color(str(exp_map[pid_k]))
			assert_true((psw["color"] as Color).is_equal_approx(exp_c2), "Popover '%s' matches %s (cb=%s)" % [pid_k, str(exp_map[pid_k]), str(cb_on)])

		# Verify dropped lure pin_kind == "relic_lure" with exact color_hex
		var saw_lure: bool = false
		for raw_pl in (q_dto.get("places", {}) as Dictionary).values():
			var pl_d: Dictionary = raw_pl as Dictionary
			if str(pl_d.get("pin_kind", "")) == "relic_lure":
				saw_lure = true
				assert_eq(str(pl_d.get("color_hex", "")), str(exp_map["relic_lure"]), "relic_lure pin color_hex matches (cb=%s)" % str(cb_on))
		assert_true(saw_lure, "active Relic Lure emitted as pin_kind == 'relic_lure' (cb=%s)" % str(cb_on))


func test_cycle5_hides_empty_active_goal_route_and_fixes_4gen_lineage_heading() -> void:
	var loc := Loc.new()
	loc.set_locale("vi")
	var cw: CharacterWindow = auto_free(_CharacterWindow.new())
	cw.loc = loc
	cw.observer_mode = true
	cw.sandbox_mode = true
	add_child(cw)

	# 4-generation tree + active milestone + agency_readout with EMPTY goal AND EMPTY route/location
	cw._bio_v2_cached_data = {
		"found": true,
		"person_id": "p_c5_empty",
		"active_milestone": {
			"active": true,
			"visible": true,
			"kind": "found_branch_clan",
			"label": "Found Branch Clan",
			"progress": 1,
			"duration": 4,
			"intent_text": "",
		},
		"memories": [],
		"lineage_tree": {
			"subject": {"id": "p_c5_empty", "name": "Hàn Lập", "alive": true, "sex": "m", "realm_index": 3},
			"blood": {
				"grandparents": [{"id": "p_gp", "name": "Hàn Tổ", "alive": false, "sex": "m", "realm_index": 2}],
				"parents": [{"id": "p_pa", "name": "Hàn Phụ", "alive": false, "sex": "m", "realm_index": 2}],
				"children": [{"id": "p_ch", "name": "Hàn Tử", "alive": true, "sex": "m", "realm_index": 1}],
				"grandchildren": [{"id": "p_gc", "name": "Hàn Tôn", "alive": true, "sex": "f", "realm_index": 0}],
			},
			"su_mon": {},
		},
	}
	var char_view := {
		"id": "p_c5_empty",
		"name": "Hàn Lập",
		"alive": true,
		"is_player": false,
		"realm_index": 3,
		"realm_label": "Nguyên Anh Sơ kỳ",
		"sect_name": "Thanh Vân Tông",
		"agency_readout": {
			"visible": true,
			"tier": 0,
			"prominence_key": "ui.char.prominence.tier_0",
			"goal_label": "",
			"goal_desc": "",
			"travel": {"active": false},
		},
	}
	cw._bio_lineage_expanded = true
	cw._bio_lineage_user_toggled = true
	cw.show_view(char_view, "", false)
	cw.open_tab("biography")
	await get_tree().process_frame

	# 1. Empty Active Goal & Route header, sub-row, and rule MUST be hidden cleanly!
	assert_true(cw.find_child("AmbitionRouteInset", true, false) != null, "Life Trajectory card still renders for active milestone")
	assert_true(cw.find_child("AmbitionGoalSubHeader", true, false) == null, "empty Active Goal & Route header hidden")
	assert_true(cw.find_child("AmbitionGoalSubRow", true, false) == null, "empty Active Goal & Route sub-row hidden")
	assert_true(cw.find_child("LifeTrajectoryRule", true, false) == null, "divider above empty goal/route hidden")

	# 2. 4-generation lineage heading uses accurate VI label (never "TAM ĐẠI" / "Tam Đại")
	var lin_inset: Control = cw.find_child("LineageTreeInset", true, false) as Control
	assert_true(lin_inset != null, "LineageTreeInset rendered")
	var lin_texts: PackedStringArray = PackedStringArray()
	for nd_l in lin_inset.find_children("*", "Label", true, false):
		lin_texts.append((nd_l as Label).text)
	var joined_vi: String = " | ".join(lin_texts)
	assert_false(joined_vi.to_upper().contains("TAM ĐẠI"), "4-gen VI lineage heading must NOT say TAM ĐẠI (got: %s)" % joined_vi)
	assert_true(joined_vi.contains("Gia Phả") or joined_vi.to_upper().contains("GIA PHẢ"), "VI lineage heading uses Gia Phả & Sư Đồ Truyền Thừa (got: %s)" % joined_vi)

	# 3. observer_mode.json exposes major_catastrophes_only under story_filters
	var obs_cfg: Dictionary = _make_gd().observer_mode()
	var sf: Dictionary = obs_cfg.get("story_filters", {}) as Dictionary
	assert_true(bool(sf.get("major_catastrophes_only", false)), "observer_mode.json sets story_filters.major_catastrophes_only = true")
