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
const _HistoricalChartCanvas := preload("res://src/ui/widgets/historical_chart_canvas.gd")
const _QueryCommon := preload("res://src/gameplay/session/query_common.gd")
const _QueryGrandSim := preload("res://src/gameplay/session/query_grand_sim.gd")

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
	var s := GameSession.new(gd, null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		seed_v, {"start_mode": "observer"}, TestFixtures.cached_small_world(seed_v, false), "observer"
	)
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
		"res://src/ui/widgets/historical_chart_canvas.gd",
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
	var peek_btn: Button = strip.find_child("BtnSpotlightPeekToggle", true, false) as Button
	if peek_btn != null and peek_btn.visible:
		peek_btn.pressed.emit()
		await get_tree().process_frame

	var banned_vi := ["Nguyên Anh", "Đại viên mãn", "Kết Đan", "Trúc Cơ", "Hóa Thần", "Luyện Khí", "Hậu kỳ", "Trung kỳ", "Sơ kỳ"]
	var expected_en := {
		"p_sp_1": "Nascent Soul · Peak · Jade Peak",
		"p_sp_2": "Core Formation · Late · Azure Valley",
		"p_sp_3": "Foundation Est. · Mid · Pine Gate",
		"p_sp_4": "Deity Trans. · Early · Cloud Summit",
	}
	for pid in expected_en:
		var sub_lbl: Label = strip.find_child("SpotlightSubtitle_" + pid, true, false) as Label
		assert_true(sub_lbl != null, "subtitle label exists for %s" % pid)
		assert_eq(sub_lbl.text, str(expected_en[pid]), "EN spotlight subtitle formatted cleanly for %s" % pid)
		assert_eq(sub_lbl.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "subtitle uses ellipsis overrun")
		for vi_tok in banned_vi:
			assert_false(sub_lbl.text.contains(vi_tok), "EN spotlight subtitle must NEVER leak Vietnamese '%s' (got '%s')" % [vi_tok, sub_lbl.text])

	# Full unabbreviated label remains available via compact_en = false (used in hover tooltips)
	assert_eq(strip.format_realm_for_entry(entries[3], false), "Deity Transformation · Early", "unabbreviated EN label preserved for tooltip")

	# Verify Deity Transformation · Peak fits cleanly inside the wide card subtitle width without clipping the stage suffix
	var peak_entry := {"pid": "p_sp_peak", "name": "Thôi Khinh Hồng", "alive": true, "realm_index": 4, "stage": 3, "realm_label": "Hóa Thần Đại viên mãn", "place_name": "Cloud Summit"}
	var peak_realm_en: String = strip.format_realm_for_entry(peak_entry, true)
	assert_eq(peak_realm_en, "Deity Trans. · Peak", "Deity Transformation Peak compacts to Deity Trans. · Peak")
	strip.refresh([entries[0], entries[1], entries[2], peak_entry], "p_sp_peak")
	await get_tree().process_frame
	var peak_sub: Label = strip.find_child("SpotlightSubtitle_p_sp_peak", true, false) as Label
	assert_true(peak_sub != null, "peak subtitle label exists")
	assert_eq(peak_sub.text, "Deity Trans. · Peak · Cloud Summit", "card subtitle renders 'Deity Trans. · Peak · Cloud Summit'")
	var sub_font: Font = peak_sub.get_theme_font(&"font")
	if sub_font != null:
		var txt_w: float = sub_font.get_string_size(peak_realm_en, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		assert_true(txt_w <= 130.0, "Deity Trans. · Peak width (%.1f px) fits card subtitle slot cleanly" % txt_w)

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
			"ht_titan": "#B8142A",
			"na_titan": "#642CA9",
			"relic": "#F2D600",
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

	# 3. observer_mode.json exposes calm story auto-pause preset & story_filters
	var obs_cfg: Dictionary = _make_gd().observer_mode()
	var presets_d: Dictionary = obs_cfg.get("presets", {}) as Dictionary
	var story_p: Dictionary = presets_d.get("story", {}) as Dictionary
	var all_p: Dictionary = presets_d.get("everything", {}) as Dictionary
	assert_false(bool(story_p.get("world_catastrophe_or_cycle", true)), "observer_mode.json presets.story sets world_catastrophe_or_cycle = false")
	assert_true(bool(story_p.get("world_era_change", false)), "observer_mode.json presets.story keeps world_era_change = true")
	assert_true(bool(all_p.get("world_catastrophe_or_cycle", false)), "observer_mode.json presets.everything keeps world_catastrophe_or_cycle = true")
	var sf: Dictionary = obs_cfg.get("story_filters", {}) as Dictionary
	assert_true(bool(sf.get("major_catastrophes_only", false)), "observer_mode.json sets story_filters.major_catastrophes_only = true")
	assert_true(bool(sf.get("real_era_shifts_only", false)), "observer_mode.json sets story_filters.real_era_shifts_only = true")
	assert_eq(int(sf.get("min_pause_gap_seasons", 0)), 4, "observer_mode.json sets story_filters.min_pause_gap_seasons = 4")


func test_cycle6_all_9_named_realms_strictly_unique_colours_and_legend_entries_normal_and_cb() -> void:
	for cb_on in [false, true]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(220, 220)
		mv.set_accessibility(false, cb_on)
		add_child(mv)
		var places_9 := {}
		var legend_9 := []
		for i in range(1, 10):
			var sid: String = "sect_named_%d" % i
			var is_gp: bool = i <= 6
			var pk: String = "great_power" if is_gp else "sect_seat"
			var lbl: String = ("#%d Great Sect %d" % [i, i]) if is_gp else ("Named Realm %d" % i)
			places_9["pl_n_%d" % i] = {
				"ref_id": sid,
				"pin_kind": pk,
				"score": maxf(0.1, float(10 - i) / 9.0),
				"tint": Color("#4E7F2E"),
				"label": lbl,
				"tile": Vector2(20.0 + float((i - 1) % 3) * 80.0, 20.0 + float(int((i - 1) / 3)) * 80.0),
			}
			legend_9.append({
				"id": sid,
				"label": lbl,
				"pin_kind": pk,
				"color": Color("#4E7F2E"),
				"cb_color": Color("#4E7F2E"),
			})
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "places": places_9, "legend": legend_9})
		var sect_cols: Dictionary = mv.get_sect_realm_colours()
		var leg: Array = mv.get_strategic_lens_legend()
		assert_eq(sect_cols.size(), 9, "all 9 named realms assigned colours (cb=%s)" % str(cb_on))
		assert_eq(leg.size(), 9, "post-recolour legend retains all 9 named realms (cb=%s)" % str(cb_on))
		var uniq_hex: Dictionary = {}
		for i in range(1, 10):
			var sid: String = "sect_named_%d" % i
			assert_true(sect_cols.has(sid), "named realm %s present (cb=%s)" % [sid, str(cb_on)])
			uniq_hex[(sect_cols[sid] as Color).to_html(false).to_upper()] = true
		assert_eq(
			uniq_hex.size(),
			9,
			"ALL 9 named realms receive 9 strictly unique colours (cb=%s, got %s)" % [str(cb_on), str(uniq_hex.keys())]
		)
		for raw_le in leg:
			var le: Dictionary = raw_le as Dictionary
			var lsid: String = str(le.get("id", ""))
			assert_true(
				(le["color"] as Color).is_equal_approx(sect_cols[lsid] as Color),
				"legend swatch synced 1:1 with territory colour for %s (cb=%s)" % [lsid, str(cb_on)]
			)

	# Verify MapScreen bottom legend renders ALL 9 named realms cleanly at 1080p and 720p (even with drawer open)
	var s: GameSession = _make_observer_session(6601)
	var ms: Control = auto_free(_MapScreenScene.instantiate() as Control)
	ms._args = PackedStringArray(["--ratings-off", "--locale=en"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	await get_tree().process_frame
	await get_tree().process_frame

	var p9_dto := {"lens_id": "sect_realms", "places": {}, "legend": []}
	var names_9 := [
		"#1 Thiên Xu Tông", "#2 Băng Tâm Các", "#3 Lạc Hà Tông",
		"#4 Tùng Đào Cung", "#5 Thính Vũ Lâu", "#6 Phượng Minh Cung",
		"Thanh Vân Phái", "Thúy Vi Tông", "Cửu Thiều Cung",
	]
	for i in 9:
		var sid9: String = "s_c6_%d" % i
		var pk9: String = "great_power" if i < 6 else "sect_seat"
		(p9_dto["places"] as Dictionary)["pl_c6_%d" % i] = {
			"ref_id": sid9,
			"pin_kind": pk9,
			"score": float(9 - i) / 9.0,
			"tint": Color("#4A6B3E"),
			"label": names_9[i],
			"tile": Vector2(15.0 + float(i % 3) * 50.0, 15.0 + float(int(i / 3)) * 35.0),
		}
		(p9_dto["legend"] as Array).append({
			"id": sid9,
			"label": names_9[i],
			"pin_kind": pk9,
			"color": Color("#4A6B3E"),
			"cb_color": Color("#4A6B3E"),
		})
	ms._map._grid_size = Vector2i(160, 120)
	ms._map.set_strategic_lens_data(MapView.MODE_SECT_REALMS, p9_dto)
	ms._last_grand_sim_lens_legend = ms._map.get_strategic_lens_legend()

	for vp in [Vector2(1920.0, 1080.0), Vector2(1280.0, 720.0)]:
		ms.size = vp
		ms._observer_drawer_open = (vp.x < 1600.0)
		ms._update_mode_legend(MapView.MODE_SECT_REALMS)
		ms._layout_bottom_toolbar()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(ms._mode_legend.visible, "9-realm bottom legend visible at %s" % str(vp))
		var lbls9: Array = ms._mode_legend.find_children("LegendLabel_*", "Label", true, false)
		assert_eq(lbls9.size(), 9, "ALL 9 named realms rendered in bottom legend at %s" % str(vp))
		for raw_l9 in lbls9:
			var cl9: Label = raw_l9 as Label
			assert_true(cl9.visible, "%s visible at %s" % [cl9.name, str(vp)])
			assert_true(cl9.size.x >= 20.0, "%s width %.1f >= 20 px at %s" % [cl9.name, cl9.size.x, str(vp)])

	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)


func test_cycle6_character_window_header_resolves_painted_portrait_and_syncs_window_host() -> void:
	var loc := Loc.new()
	loc.set_locale("en")
	var host: WindowHost = auto_free(WindowHost.new())
	var cw: CharacterWindow = auto_free(_CharacterWindow.new())
	cw.loc = loc
	cw.observer_mode = true
	cw.sandbox_mode = true
	host.set_loc(loc)
	host.register(cw)
	add_child(host)

	var bio_dto := {
		"id": "p_c6_portrait_1",
		"name": "Đàm Tùng Lại",
		"alive": true,
		"is_player": false,
		"sex": "m",
		"realm_index": 3,
		"realm_label": "Nascent Soul · Peak",
		"age": 340.0,
		"lifespan": 500.0,
		"sect": "Thiên Xu Tông",
	}
	assert_true(host.open_view("character", bio_dto, "biography"), "WindowHost opened CharacterWindow")
	await get_tree().process_frame
	await get_tree().process_frame

	var resolved_tex: Texture2D = cw.get_header_portrait_texture()
	assert_true(resolved_tex != null, "CharacterWindow header resolved a painted portrait texture from DTO (zero WorldDB)")
	assert_true(resolved_tex != PlaceholderArt.texture(), "resolved portrait is real art, not PlaceholderArt")

	var win_icon: TextureRect = host.find_child("WindowIcon", true, false) as TextureRect
	assert_true(win_icon != null and win_icon.texture != null, "WindowHost title bar WindowIcon populated")
	var generic_silhouette: Texture2D = UiSymbols.tex("win_character")
	assert_true(
		win_icon.texture != generic_silhouette,
		"WindowHost title bar replaces generic win_character silhouette with subject's painted portrait"
	)


func test_cycle6_suppresses_duplicate_cooldown_toast_when_god_drawer_is_visible() -> void:
	var s: GameSession = _make_observer_session(6602)
	s.enable_sandbox_mode()
	var ms: Control = auto_free(_MapScreenScene.instantiate() as Control)
	ms._args = PackedStringArray(["--ratings-off", "--locale=en"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	await get_tree().process_frame
	await get_tree().process_frame

	# Seed a recent divine checkpoint so the next cinnabar op hits the 120s cooldown branch.
	var now_u: int = int(Time.get_unix_time_from_system())
	s.create_divine_checkpoint(ms._saves_dir(), "Drop Relic Lure", "drop_relic_lure", true, now_u - 5)
	ms._open_god_drawer(_GodModeDrawer.TAB_RULES_FORGE, "", "")
	await get_tree().process_frame
	assert_true(ms._god_drawer.visible, "GodModeDrawer is open and visible")

	var ran_cb: Array[bool] = [false]
	var toasts_before: int = ms._toast_stack.get_child_count()
	ms._run_with_optional_divine_checkpoint(true, false, "drop_relic_lure", func() -> void: ran_cb[0] = true)
	await get_tree().process_frame

	assert_true(ran_cb[0], "cooldown still lets follow-up decree run")
	assert_eq(
		ms._toast_stack.get_child_count(),
		toasts_before,
		"duplicate map-covering cooldown toast MUST be suppressed when GodModeDrawer is open"
	)
	var warn_banner: Control = ms._god_drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
	assert_true(warn_banner != null and warn_banner.visible, "GodModeDrawer amber cooldown banner IS shown cleanly")

	# When GodModeDrawer is hidden, cooldown warning toast SHOULD still surface cleanly
	ms._close_god_drawer()
	await get_tree().process_frame
	var ran_cb2: Array[bool] = [false]
	ms._run_with_optional_divine_checkpoint(true, false, "drop_relic_lure", func() -> void: ran_cb2[0] = true)
	await get_tree().process_frame
	assert_true(ran_cb2[0], "follow-up runs when drawer is closed")
	assert_true(ms._toast_stack.get_child_count() > toasts_before, "cooldown toast still displays when GodModeDrawer is hidden")

	# Clean up test checkpoint slot
	for raw_cp in s.list_divine_checkpoints():
		if raw_cp is Dictionary:
			var sn: String = str((raw_cp as Dictionary).get("slot_name", (raw_cp as Dictionary).get("slot", ""))).strip_edges()
			if sn != "":
				ms.delete_save_slot(ms._saves_dir(), sn)
	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)


func test_cycle6_character_finder_unifies_bordered_drama_pills_for_active_arcs_and_clashes() -> void:
	var loc := Loc.new()
	loc.set_locale("en")
	var cf: CharacterFinderWindow = auto_free(_CharacterFinderWindow.new())
	cf.setup(loc)
	cf.compact = false
	add_child(cf)

	cf.show_view({
		"observer_mode": true,
		"sandbox_mode": true,
		"total_count": 3,
		"total_pages": 1,
		"page": 0,
		"rows": [
			{
				"id": "p_cf_arc",
				"name": "Mạc Tiểu Điện",
				"alive": true,
				"realm_index": 1,
				"stage": 0,
				"sect_id": "s_tvl",
				"sect_name": "Thính Vũ Lâu",
				"age": 32.0,
				"lifespan": 200.0,
				"active_arc_label": "Relic Scramble (3/4)",
				"has_drama": true,
				"memory_count": 2,
			},
			{
				"id": "p_cf_clash",
				"name": "Cổ Hồng Phiến",
				"alive": true,
				"realm_index": 1,
				"stage": 3,
				"sect_id": "s_pmc",
				"sect_name": "Phượng Minh Cung",
				"age": 35.0,
				"lifespan": 200.0,
				"drama_label": "Recent Clash",
				"has_drama": true,
				"memory_count": 3,
			},
			{
				"id": "p_cf_none",
				"name": "Lâm Thanh",
				"alive": true,
				"realm_index": 2,
				"stage": 0,
				"sect_id": "",
				"sect_name": "",
				"age": 48.0,
				"lifespan": 500.0,
				"has_drama": false,
				"memory_count": 0,
			},
		],
	}, "", false)
	await get_tree().process_frame

	var arc_row: Control = cf.find_child("FinderRow_p_cf_arc", true, false) as Control
	var clash_row: Control = cf.find_child("FinderRow_p_cf_clash", true, false) as Control
	var none_row: Control = cf.find_child("FinderRow_p_cf_none", true, false) as Control
	assert_true(arc_row != null and clash_row != null and none_row != null, "all 3 finder rows rendered")
	assert_true(arc_row.find_child("DramaPill", true, false) != null, "active arc row ('Relic Scramble (3/4)') gets bordered DramaPill")
	assert_true(clash_row.find_child("DramaPill", true, false) != null, "secondary drama row ('Recent Clash') gets bordered DramaPill")
	assert_true(none_row.find_child("DramaPill", true, false) == null, "quiet row without drama does NOT get DramaPill")


func test_c6c_character_finder_actions_width_and_canonical_qi_refining() -> void:
	var loc := Loc.new()
	loc.set_locale("en")
	var cf: CharacterFinderWindow = auto_free(_CharacterFinderWindow.new())
	cf.setup(loc)
	cf.compact = false
	add_child(cf)

	assert_true(_CharacterFinderWindow.COL_W_ACTIONS_OBS >= 264.0, "Actions column widened >= 264 px to eliminate Watch/Locate/Intervene clipping")
	cf.show_view({
		"observer_mode": true,
		"sandbox_mode": true,
		"total_count": 1,
		"total_pages": 1,
		"page": 0,
		"rows": [
			{
				"id": "p_qi_0",
				"name": "Mạnh Tiểu Ca",
				"alive": true,
				"realm_index": 0,
				"stage": 3,
				"sect_id": "s_vhv",
				"sect_name": "Vạn Hác Viện",
				"age": 35.0,
				"lifespan": 120.0,
				"has_drama": false,
				"memory_count": 4,
			},
		],
	}, "", false)
	await get_tree().process_frame

	var row_q: Control = cf.find_child("FinderRow_p_qi_0", true, false) as Control
	assert_true(row_q != null, "Qi Refining row rendered")
	var r_lbl: Label = row_q.find_child("RealmLabel", true, false) as Label
	assert_true(r_lbl != null and r_lbl.text.contains("Qi Refining"), "realm_0 displays canonical 'Qi Refining' (got: %s)" % (r_lbl.text if r_lbl else "null"))
	assert_false(r_lbl.text.contains("Qi Condensation"), "realm_0 never displays drifted 'Qi Condensation'")
	var cf_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/en/character_finder.json")) as Dictionary
	var cf_recs: Dictionary = cf_json.get("records", {}) as Dictionary
	assert_eq(str((cf_recs.get("realm_0", {}) as Dictionary).get("text", "")), "Qi Refining", "character_finder.json realm_0 == 'Qi Refining'")
	assert_eq(str((cf_recs.get("realm_short_0", {}) as Dictionary).get("text", "")), "Qi Ref.", "character_finder.json realm_short_0 == 'Qi Ref.'")
	var w_btn: Button = row_q.find_child("WatchBtn_p_qi_0", true, false) as Button
	var l_btn: Button = row_q.find_child("LocateBtn_p_qi_0", true, false) as Button
	var i_btn: Button = row_q.find_child("InterveneBtn_p_qi_0", true, false) as Button
	assert_true(w_btn != null and w_btn.custom_minimum_size.x >= 80.0, "Watch button widened >= 80 px")
	assert_true(l_btn != null and l_btn.custom_minimum_size.x >= 80.0, "Locate button widened >= 80 px")
	assert_true(i_btn != null and i_btn.custom_minimum_size.x >= 96.0, "Intervene button widened >= 96 px")


func test_cycle7_stable_sect_colours_across_rank_permutations_and_minor_sects_swatch() -> void:
	for cb_on in [false, true]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(220, 220)
		mv.set_accessibility(false, cb_on)
		add_child(mv)

		var sect_ids_order_a := [
			"s_thien_xu", "s_bang_tam", "s_lac_ha", "s_tung_dao", "s_thinh_vu",
			"s_phuong_minh", "s_thanh_van", "s_thuy_vi", "s_cuu_thieu",
		]
		# Permuted ranks (e.g. Y1201 vs Y1380: s_thinh_vu drops #5 -> #2 -> #8)
		var sect_ids_order_b := [
			"s_cuu_thieu", "s_thinh_vu", "s_phuong_minh", "s_thanh_van", "s_bang_tam",
			"s_thuy_vi", "s_thien_xu", "s_lac_ha", "s_tung_dao",
		]

		var build_dto := func(order_arr: Array) -> Dictionary:
			var pl := {}
			var lg := []
			for i in order_arr.size():
				var sid: String = str(order_arr[i])
				var pk: String = "great_power" if i < 6 else "sect_seat"
				var lbl: String = ("#%d %s" % [i + 1, sid]) if i < 6 else sid
				pl["pl_%s" % sid] = {
					"ref_id": sid, "pin_kind": pk, "score": float(order_arr.size() - i),
					"tint": Color("#4A6B3E"), "label": lbl,
					"tile": Vector2(20.0 + float(i % 3) * 70.0, 20.0 + float(int(i / 3)) * 60.0),
				}
				lg.append({"id": sid, "label": lbl, "pin_kind": pk, "color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E")})
			# Add a 10th minor sect beyond the 9 named realms
			pl["pl_minor_10"] = {
				"ref_id": "s_minor_extra", "pin_kind": "", "score": 0.05,
				"tint": Color("#4A6B3E"), "label": "Minor Extra", "tile": Vector2(180.0, 180.0),
			}
			return {"lens_id": "sect_realms", "places": pl, "legend": lg}

		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, build_dto.call(sect_ids_order_a))
		var cols_a: Dictionary = mv.get_sect_realm_colours().duplicate()
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, build_dto.call(sect_ids_order_b))
		var cols_b: Dictionary = mv.get_sect_realm_colours().duplicate()

		for sid in sect_ids_order_a:
			assert_true(
				(cols_a[sid] as Color).is_equal_approx(cols_b[sid] as Color),
				"sect '%s' MUST keep identical colour across rank permutations (cb=%s: %s vs %s)"
				% [sid, str(cb_on), (cols_a[sid] as Color).to_html(false), (cols_b[sid] as Color).to_html(false)]
			)

		# Minor sect #10 receives neutral muted slate-parchment tint (never duplicates a Great Power's hue)
		var exp_minor: Color = _MapView._SECT_REALM_MINOR_COLOR_CB if cb_on else _MapView._SECT_REALM_MINOR_COLOR
		assert_true(
			(cols_b["s_minor_extra"] as Color).is_equal_approx(exp_minor),
			"minor sect beyond 9 receives neutral slate-parchment tint (cb=%s)" % str(cb_on)
		)


func test_cycle7_zero_truncated_legend_labels_with_drawer_open_and_hide_zero_pin_keys() -> void:
	var s: GameSession = _make_observer_session(6701)
	var ms: Control = auto_free(_MapScreenScene.instantiate() as Control)
	ms._args = PackedStringArray(["--ratings-off", "--locale=en"])
	ms.gd = _make_gd()
	ms.session = s
	ms.open_title_on_boot = false
	add_child(ms)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. 9 long named realms + GodModeDrawer open at BOTH 1080p and 720p -> ZERO ellipsized / truncated legend labels!
	var p9_dto := {"lens_id": "sect_realms", "places": {}, "legend": []}
	var long_names := [
		"#1 Thiên Xu Kiếm Tông", "#2 Băng Tâm Tiên Các", "#3 Lạc Hà Cổ Tông",
		"#4 Phượng Minh Thần Cung", "#5 Thính Vũ Lâu Đài", "#6 Hàm Nguyệt Trang",
		"Thanh Vân Đạo Phái", "Minh Long Thánh Cốc", "Cửu Thiều Huyền Cung",
	]
	for i in 9:
		var sid9: String = "s_c7_%d" % i
		var pk9: String = "great_power" if i < 6 else "sect_seat"
		(p9_dto["places"] as Dictionary)["pl_c7_%d" % i] = {
			"ref_id": sid9, "pin_kind": pk9, "score": float(9 - i) / 9.0,
			"tint": Color("#4A6B3E"), "label": long_names[i],
			"tile": Vector2(15.0 + float(i % 3) * 50.0, 15.0 + float(int(i / 3)) * 35.0),
		}
		(p9_dto["legend"] as Array).append({
			"id": sid9, "label": long_names[i], "pin_kind": pk9,
			"color": Color("#4A6B3E"), "cb_color": Color("#4A6B3E"),
		})
	ms._map._grid_size = Vector2i(160, 120)
	ms._map.set_strategic_lens_data(MapView.MODE_SECT_REALMS, p9_dto)
	ms._last_grand_sim_lens_legend = ms._map.get_strategic_lens_legend()

	for vp in [Vector2(1920.0, 1080.0), Vector2(1280.0, 720.0)]:
		ms.size = vp
		ms._observer_drawer_open = true
		ms._update_mode_legend(MapView.MODE_SECT_REALMS)
		ms._layout_bottom_toolbar()
		await get_tree().process_frame
		await get_tree().process_frame
		var lbls: Array = ms._mode_legend.find_children("LegendLabel_*", "Label", true, false)
		assert_eq(lbls.size(), 9, "all 9 legend labels rendered with drawer open at %s" % str(vp))
		for raw_l in lbls:
			var cl: Label = raw_l as Label
			assert_false(cl.clip_text, "legend label '%s' must NOT set clip_text at %s" % [cl.text, str(vp)])
			var lfont: Font = cl.get_theme_font(&"font")
			var lfsize: int = cl.get_theme_font_size(&"font_size")
			var nat_w: float = lfont.get_string_size(cl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lfsize).x if lfont != null else 0.0
			assert_true(
				nat_w <= cl.size.x + 2.0,
				"legend label '%s' untruncated (nat_w=%.1f <= size_x=%.1f) with drawer open at %s"
				% [cl.text, nat_w, cl.size.x, str(vp)]
			)

	# 2. On pin lenses (titans_relics), omit any legend category with 0 active pins!
	var tr_dto := {
		"lens_id": "titans_relics",
		"places": {
			"pl_ht": {"ref_id": "p_ht", "pin_kind": "ht_titan", "score": 1.0, "tint": Color("#C4451C"), "label": "HT Titan", "tile": Vector2(40.0, 40.0)},
			"pl_rel": {"ref_id": "it_rel", "pin_kind": "relic", "score": 0.65, "tint": Color("#D4A017"), "label": "Gold Relic", "tile": Vector2(100.0, 40.0)},
		},
		"legend": [
			{"id": "ht_titan", "label": "Deity Transformation Titan", "pin_kind": "ht_titan", "color": Color("#C4451C")},
			{"id": "na_titan", "label": "Nascent Soul", "pin_kind": "na_titan", "color": Color("#6E4898")},
			{"id": "relic", "label": "Legendary Relic", "pin_kind": "relic", "color": Color("#D4A017")},
			{"id": "relic_lure", "label": "Relic Lure", "pin_kind": "relic_lure", "color": Color("#0096A6")},
		],
	}
	ms._map.set_strategic_lens_data(MapView.MODE_TITANS_RELICS, tr_dto)
	ms._last_grand_sim_lens_legend = ms._map.get_strategic_lens_legend()
	ms._update_mode_legend(MapView.MODE_TITANS_RELICS)
	await get_tree().process_frame
	var tr_lbls: Array = ms._mode_legend.find_children("LegendLabel_*", "Label", true, false)
	assert_eq(tr_lbls.size(), 2, "titans_relics legend hides zero-pin categories (shows only ht_titan + relic)")

	if ms.turn != null:
		ms.turn.stop_observer()
		ms.turn.cancel_and_join()
	ms._reap_shutdown_jobs(true)


func test_cycle7_vowed_widower_surname_house_fallback_and_distinct_pop_chart_colours() -> void:
	# 1. QueryCommon: Male "Vowed Widower" vs Female "Vowed Widow"
	var loc_en := Loc.new()
	loc_en.set_locale("en")
	var male_world := {
		"people": {
			"p_m": {"id": "p_m", "name": "Lâm Phong", "sex": "M", "marital_status": "vowed_widow"},
			"p_m2": {"id": "p_m2", "name": "Trần Sơn", "gender": "male", "marital_status": "vowed_widow"},
			"p_f": {"id": "p_f", "name": "Tô Linh", "sex": "F", "marital_status": "vowed_widow"},
		},
		"ties": [],
	}
	assert_eq(_QueryCommon.social_status_label(male_world, "p_m", loc_en), "Vowed Widower", "sex='M' renders 'Vowed Widower'")
	assert_eq(_QueryCommon.social_status_label(male_world, "p_m2", loc_en), "Vowed Widower", "gender='male' renders 'Vowed Widower'")
	assert_eq(_QueryCommon.social_status_label(male_world, "p_f", loc_en), "Vowed Widow", "sex='F' renders 'Vowed Widow'")

	# 2. QueryGrandSim._localized_lineage_name uses {surname} for blood-lineage House fallback
	var lin_blood := {"id": "lin_b1", "kind": "blood", "name": ""}
	assert_eq(_QueryGrandSim._localized_lineage_name(lin_blood, "Lâm Thanh Phong", {}, false), "House of Lâm", "EN blood House uses founder surname")
	assert_eq(_QueryGrandSim._localized_lineage_name(lin_blood, "Lâm Thanh Phong", {}, true), "Gia Tộc Lâm", "VI blood House uses founder surname")

	# 3. HistoricalChartCanvas: strictly distinct non-duplicate realm colours & dual-axis pop_realms
	var chart: HistoricalChartCanvas = auto_free(_HistoricalChartCanvas.new())
	chart.size = Vector2(720.0, 300.0)
	add_child(chart)
	chart.set_ledger_data({
		"annual_series": {
			"years": [1201, 1210, 1220],
			"resolution_years": [1, 1, 1],
			"living_pop": [5000, 5200, 5400],
			"realm_counts": [
				[4100, 720, 150, 26, 4],
				[4250, 760, 160, 26, 4],
				[4400, 790, 175, 30, 5],
			],
		},
	}, loc_en)
	chart.set_mode(_HistoricalChartCanvas.MODE_POP_REALMS)
	await get_tree().process_frame

	var cols: Dictionary = chart.get_series_colors()
	assert_eq(cols.size(), 6, "pop_realms plots all 6 series")
	var uniq_hex: Dictionary = {}
	for sk in cols:
		uniq_hex[(cols[sk] as Color).to_html(false).to_upper()] = true
	assert_eq(uniq_hex.size(), 6, "every series in pop_realms has a strictly unique colour (zero duplicate oranges)")
	assert_true(bool(chart.get_series_y_span("realm_2").get("right_axis", false)), "Core Formation plots on right axis")
	assert_true(bool(chart.get_series_y_span("realm_3").get("right_axis", false)), "Nascent Soul plots on right axis")
	assert_true(bool(chart.get_series_y_span("realm_4").get("right_axis", false)), "Deity Transformation plots on right axis")
	assert_false(bool(chart.get_series_y_span("realm_0").get("right_axis", true)), "Qi Refining plots on left axis")
	assert_true(
		float(chart.get_series_y_span("realm_2").get("peak_height_ratio", 0.0)) >= 0.45,
		"Core Formation spans >= 45%% chart height on right axis (not squashed flat on X-axis)"
	)

	# 4. GodModeDrawer: when top Z1a map-click targeting banner is active, hide duplicate footer panel completely
	var drawer: GodModeDrawer = auto_free(_GodModeDrawer.new())
	drawer.setup(null, loc_en)
	add_child(drawer)
	await get_tree().process_frame
	drawer.set_map_click_target_active(true)
	assert_false(drawer._reply_panel != null and drawer._reply_panel.visible, "drawer hides duplicate footer strip while Z1a targeting banner is active")
	assert_false(drawer._reply_cancel_target_btn != null and drawer._reply_cancel_target_btn.visible, "drawer hides duplicate footer Cancel button while Z1a targeting banner is active")
	drawer.set_map_click_target_active(false)
	assert_true(drawer._reply_panel != null and drawer._reply_panel.visible, "drawer restores footer strip when targeting ends")
	assert_false(drawer._reply_cancel_target_btn.visible, "Cancel button stays hidden when targeting ends")


func test_sect_colour_slots_immutable_when_splinters_replace_dropped_sects() -> void:
	var mv: MapView = auto_free(_MapView.new())
	mv._grid_size = Vector2i(32, 32)
	add_child(mv)
	mv.reset_sect_realm_colour_slots("seed_immut_test")

	# Wave 1 (Y1201): 9 original Great Sects s1..s9
	var p1 := {}
	var l1: Array = []
	for i in range(1, 10):
		var sid: String = "s%d" % i
		p1["pl_%d" % i] = {"ref_id": sid, "pin_kind": "great_power" if i <= 6 else "sect_seat", "score": float(100 - i), "tint": Color("#888888"), "label": "Sect %d" % i, "tile": Vector2(float(i * 3), 10.0)}
		l1.append({"id": sid, "label": "Sect %d" % i, "color": Color("#888888"), "cb_color": Color("#888888"), "pin_kind": "great_power" if i <= 6 else "sect_seat"})
	mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "seed_immut_test", "places": p1, "legend": l1})
	var cols_y1201: Dictionary = mv.get_sect_realm_colours()
	assert_eq(cols_y1201.size(), 9, "all 9 initial sects receive unique colours")
	var uniq1: Dictionary = {}
	for sid_k in cols_y1201:
		uniq1[(cols_y1201[sid_k] as Color).to_html(false).to_upper()] = true
	assert_eq(uniq1.size(), 9, "all 9 initial sect colours are strictly unique")

	# Wave 2 (Y1380): s4 and s7 drop out; newly promoted splinters s77 and s80 enter!
	var active_sids: Array[String] = ["s1", "s2", "s3", "s5", "s6", "s8", "s9", "s77", "s80"]
	var p2 := {}
	var l2: Array = []
	for idx in active_sids.size():
		var sid2: String = active_sids[idx]
		p2["pl_%d" % idx] = {"ref_id": sid2, "pin_kind": "great_power" if idx < 6 else "sect_seat", "score": float(100 - idx), "tint": Color("#888888"), "label": sid2, "tile": Vector2(float((idx + 1) * 3), 10.0)}
		l2.append({"id": sid2, "label": sid2, "color": Color("#888888"), "cb_color": Color("#888888"), "pin_kind": "great_power" if idx < 6 else "sect_seat"})
	mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "seed_immut_test", "places": p2, "legend": l2})
	var cols_y1380: Dictionary = mv.get_sect_realm_colours()
	assert_eq(cols_y1380.size(), 9, "all 9 Y1380 sects receive colours")
	var uniq2: Dictionary = {}
	for sid2_k in cols_y1380:
		uniq2[(cols_y1380[sid2_k] as Color).to_html(false).to_upper()] = true
	assert_eq(uniq2.size(), 9, "all 9 Y1380 sect colours remain strictly unique")
	for surv in ["s1", "s2", "s3", "s5", "s6", "s8", "s9"]:
		assert_eq(
			(cols_y1380[surv] as Color).to_html(false).to_upper(),
			(cols_y1201[surv] as Color).to_html(false).to_upper(),
			"surviving sect %s must keep 100%% identical RGB after s4/s7 replaced by s77/s80" % surv
		)

	# Cold-boot invariance: wipe BOTH instance & static slot caches and load [s1..s3, s5..s9, s77] straight
	# into a fresh MapView — all 8 surviving s1..s9 sects MUST keep 100% identical RGB!
	_MapView._gsl_world_sect_slot_cache.clear()
	var mv_cold: MapView = auto_free(_MapView.new())
	mv_cold._grid_size = Vector2i(32, 32)
	add_child(mv_cold)
	var cold_sids: Array[String] = ["s1", "s2", "s3", "s5", "s6", "s7", "s8", "s9", "s77"]
	var p_cold := {}
	var l_cold: Array = []
	for ci in cold_sids.size():
		var csid: String = cold_sids[ci]
		p_cold["plc_%d" % ci] = {"ref_id": csid, "pin_kind": "great_power" if ci < 6 else "sect_seat", "score": float(100 - ci), "tint": Color("#888888"), "label": csid, "tile": Vector2(float((ci + 1) * 3), 10.0)}
		l_cold.append({"id": csid, "label": csid, "color": Color("#888888"), "cb_color": Color("#888888"), "pin_kind": "great_power" if ci < 6 else "sect_seat"})
	mv_cold.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "seed_immut_test", "places": p_cold, "legend": l_cold})
	var cols_cold: Dictionary = mv_cold.get_sect_realm_colours()
	for surv_c in ["s1", "s2", "s3", "s5", "s6", "s7", "s8", "s9"]:
		assert_eq(
			(cols_cold[surv_c] as Color).to_html(false).to_upper(),
			(cols_y1201[surv_c] as Color).to_html(false).to_upper(),
			"cold-boot surviving sect %s keeps 100%% identical RGB even after static cache wipe" % surv_c
		)

	# Adjacent ΔE sanity check: helper computes positive CIE76 perceptual distance in both normal & CB palettes
	var de_norm: float = _MapView.perceptual_delta_e(_MapView._SECT_REALM_CARTO_PALETTE[0], _MapView._SECT_REALM_CARTO_PALETTE[1])
	var de_cb: float = _MapView.perceptual_delta_e(_MapView._SECT_REALM_CARTO_PALETTE_CB[0], _MapView._SECT_REALM_CARTO_PALETTE_CB[1])
	assert_true(de_norm >= 25.0, "normal palette adjacent pair ΔE >= 25 (got %.1f)" % de_norm)
	assert_true(de_cb >= 25.0, "CB palette adjacent pair ΔE >= 25 (got %.1f)" % de_cb)


func test_cycle8_vi_music_titles_zero_lt_and_map_lens_legend_parity() -> void:
	# 1. Every music track in audio_config.json has a non-empty Vietnamese title_vi
	var af := FileAccess.open("res://assets/data/audio_config.json", FileAccess.READ)
	assert_true(af != null, "audio_config.json readable")
	var adata: Dictionary = JSON.parse_string(af.get_as_text()) as Dictionary
	var tracks: Array = Array((adata.get("music", {}) as Dictionary).get("tracks", []))
	assert_true(tracks.size() > 0, "music tracks array non-empty")
	for raw_t in tracks:
		var td: Dictionary = raw_t as Dictionary
		assert_true(str(td.get("title_vi", "")).strip_edges() != "", "track '%s' has non-empty title_vi" % str(td.get("id", "")))

	# 2. map_lenses_v2.json legend copy matches live pin/swatch colours in EN & VI
	var ef := FileAccess.open("res://assets/data/l10n/en/map_lenses_v2.json", FileAccess.READ)
	var vf := FileAccess.open("res://assets/data/l10n/vi/map_lenses_v2.json", FileAccess.READ)
	var en_lenses: Dictionary = (JSON.parse_string(ef.get_as_text()) as Dictionary).get("records", {}) as Dictionary
	var vi_lenses: Dictionary = (JSON.parse_string(vf.get_as_text()) as Dictionary).get("records", {}) as Dictionary
	var en_drama_leg: String = str((en_lenses["lens_live_dramas"] as Dictionary)["legend"]).to_lower()
	var vi_drama_leg: String = str((vi_lenses["lens_live_dramas"] as Dictionary)["legend"]).to_lower()
	assert_true(en_drama_leg.contains("amethyst") and not en_drama_leg.contains("cinnabar"), "EN live_dramas legend cites Amethyst (not Cinnabar)")
	assert_true(vi_drama_leg.contains("tử ngọc") and not vi_drama_leg.contains("chu sa"), "VI live_dramas legend cites tử ngọc (not chu sa)")
	var en_titans_leg: String = str((en_lenses["lens_titans_relics"] as Dictionary)["legend"]).to_lower()
	var vi_titans_leg: String = str((vi_lenses["lens_titans_relics"] as Dictionary)["legend"]).to_lower()
	for w_en in ["vermilion", "amethyst", "gold", "teal"]:
		assert_true(en_titans_leg.contains(w_en), "EN titans_relics legend cites %s" % w_en)
	for w_vi in ["chu sa", "tử ngọc", "ánh kim", "lam ngọc"]:
		assert_true(vi_titans_leg.contains(w_vi), "VI titans_relics legend cites %s" % w_vi)

	# 3. character_finder.json replaces 'Loose' with 'Rogue Cultivator'
	var cf_f := FileAccess.open("res://assets/data/l10n/en/character_finder.json", FileAccess.READ)
	var cf_recs: Dictionary = (JSON.parse_string(cf_f.get_as_text()) as Dictionary).get("records", {}) as Dictionary
	assert_eq(str((cf_recs["loose_sect"] as Dictionary)["text"]), "Rogue Cultivator", "EN loose_sect reads Rogue Cultivator")

	# 4. Zero banned 'LT' abbreviation in ui.god.* entries across en.po & vi.po
	var lt_re := RegEx.new()
	lt_re.compile("\\bLT\\b")
	for po_path in ["res://assets/l10n/ui/en.po", "res://assets/l10n/ui/vi.po"]:
		var pf := FileAccess.open(po_path, FileAccess.READ)
		assert_true(pf != null, "%s readable" % po_path)
		var lines: PackedStringArray = pf.get_as_text().split("\n")
		var cur_id: String = ""
		for ln in lines:
			if ln.begins_with("msgid \""):
				cur_id = ln.substr(7, ln.length() - 8)
			elif ln.begins_with("msgstr \"") and cur_id.begins_with("ui.god."):
				var msgstr_v: String = ln.substr(8, ln.length() - 9)
				assert_true(lt_re.search(msgstr_v) == null, "%s key '%s' must not contain banned 'LT': %s" % [po_path, cur_id, msgstr_v])


func test_cycle8c_finder_zero_horiz_overflow_and_music_widget_vi_title() -> void:
	# 1. MusicPlayerWidget resolves Vietnamese title_vi directly regardless of signal connection order
	var loc_vi := Loc.new()
	loc_vi.set_locale("vi")
	var mpw: MusicPlayerWidget = auto_free(MusicPlayerWidget.new())
	mpw.configure(null, null, loc_vi)
	mpw.set_localized_title_maps(
		{"two_swords_at_dusk": "Song Kiếm Hoàng Hôn"},
		{"two swords at dusk": "Song Kiếm Hoàng Hôn"}
	)
	mpw._on_track_started({"id": "two_swords_at_dusk", "title": "Two Swords at Dusk", "pool": "map_peace_solo"})
	assert_eq(mpw.current_track_title(), "Song Kiếm Hoàng Hôn", "MusicPlayerWidget displays VI title_vi directly on _on_track_started")

	# 2. CharacterFinderWindow wide table fits inside 0.70 * 1920 = 1344 px host width (scroll ~1292 px) with zero horizontal overflow
	var loc_en := Loc.new()
	loc_en.set_locale("en")
	var cf: CharacterFinderWindow = auto_free(_CharacterFinderWindow.new())
	cf.setup(loc_en)
	cf.compact = false
	var host: Control = auto_free(Control.new()) as Control
	host.size = Vector2(1292.0, 720.0)
	add_child(host)
	cf.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(cf)
	cf.size = Vector2(1292.0, 720.0)
	cf.show_view({
		"observer_mode": true,
		"sandbox_mode": true,
		"total_count": 1,
		"total_pages": 1,
		"page": 0,
		"rows": [
			{
				"id": "p_ov_0",
				"name": "Vương Thanh Lam",
				"alive": true,
				"realm_index": 1,
				"stage": 2,
				"sect_id": "s_hnt",
				"sect_name": "Hàm Nguyệt Trang",
				"age": 41.0,
				"lifespan": 200.0,
				"has_drama": true,
				"active_milestone_label": "Grand Alchemy Concoction (1/4)",
				"memory_count": 9,
			},
		],
	}, "", false)
	await get_tree().process_frame
	await get_tree().process_frame
	var sc: ScrollContainer = null
	for nd_sc in cf.find_children("*", "ScrollContainer", true, false):
		sc = nd_sc as ScrollContainer
		break
	var row_ov: Control = cf.find_child("FinderRow_p_ov_0", true, false) as Control
	assert_true(row_ov != null and sc != null, "CharacterFinderWindow row and ScrollContainer mounted")
	var hbar: HScrollBar = sc.get_h_scroll_bar()
	var row_min_w: float = row_ov.get_combined_minimum_size().x
	var target_scroll_w: float = maxf(sc.size.x, 1292.0 - 24.0)
	assert_true(
		row_min_w <= target_scroll_w,
		"CharacterFinderWindow row min_w (%.1f) <= scroll width (%.1f) at 0.70*1920 — zero horizontal overflow!" % [row_min_w, target_scroll_w]
	)
	assert_true(
		row_ov.size.x <= sc.size.x + 1.0 or sc.size.x < 1000.0,
		"rendered row width (%.1f) fits within scroll container (%.1f)" % [row_ov.size.x, sc.size.x]
	)
	assert_true(hbar == null or not hbar.visible or hbar.max_value <= hbar.page + 1.0, "no horizontal scroll needed at 1920x1080 wide mode")


func test_cycle9_cb_palette_deut_prot_contrast_cross_seed_s1_s9_and_badge_zorder() -> void:
	# 1. ALL 36 pairs in _SECT_REALM_CARTO_PALETTE_CB achieve simulated deuteranopia & protanopia ΔE >= 22
	var cb_pal: Array[Color] = _MapView._SECT_REALM_CARTO_PALETTE_CB
	assert_eq(cb_pal.size(), 9, "CB cartographic palette defines all 9 realm slots")
	for i in cb_pal.size():
		for j in range(i + 1, cb_pal.size()):
			var d_norm: float = _MapView.perceptual_delta_e(cb_pal[i], cb_pal[j])
			var d_deut: float = _MapView.perceptual_delta_e(
				_MapView.simulate_cvd(cb_pal[i], "deuteranopia"),
				_MapView.simulate_cvd(cb_pal[j], "deuteranopia")
			)
			var d_prot: float = _MapView.perceptual_delta_e(
				_MapView.simulate_cvd(cb_pal[i], "protanopia"),
				_MapView.simulate_cvd(cb_pal[j], "protanopia")
			)
			assert_true(
				d_norm >= 22.0 and d_deut >= 22.0 and d_prot >= 22.0,
				"CB palette pair (%d,%d) %s vs %s must satisfy ΔE>=22 (norm=%.1f deut=%.1f prot=%.1f)"
				% [i, j, cb_pal[i].to_html(false), cb_pal[j].to_html(false), d_norm, d_deut, d_prot]
			)

	# 2. Fixed canonical s1..s9 signature colours remain 100% IDENTICAL across DIFFERENT world seeds
	#    (e.g. p3 seed 23 == p4 seed 11), while s10+ splinters occupy vacated slots.
	_MapView._gsl_world_sect_slot_cache.clear()
	var mv_s11: MapView = auto_free(_MapView.new())
	var mv_s23: MapView = auto_free(_MapView.new())
	mv_s11._grid_size = Vector2i(100, 100)
	mv_s23._grid_size = Vector2i(100, 100)
	add_child(mv_s11)
	add_child(mv_s23)
	var base_p := {}
	var base_l: Array = []
	for k in range(1, 10):
		var sid_k: String = "s%d" % k
		base_p["pl_%d" % k] = {"ref_id": sid_k, "pin_kind": "great_power" if k <= 6 else "sect_seat", "score": float(10 - k), "tint": Color("#888888"), "label": sid_k, "tile": Vector2(float(k * 9), 40.0)}
		base_l.append({"id": sid_k, "label": sid_k, "pin_kind": "great_power" if k <= 6 else "sect_seat", "color": Color("#888888"), "cb_color": Color("#888888")})
	mv_s11.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "11:observer", "places": base_p.duplicate(true), "legend": base_l.duplicate(true)})
	mv_s23.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "23:observer", "places": base_p.duplicate(true), "legend": base_l.duplicate(true)})
	var cols_11: Dictionary = mv_s11.get_sect_realm_colours()
	var cols_23: Dictionary = mv_s23.get_sect_realm_colours()
	for k2 in range(1, 10):
		var sk: String = "s%d" % k2
		assert_eq(
			(cols_11[sk] as Color).to_html(false).to_upper(),
			(cols_23[sk] as Color).to_html(false).to_upper(),
			"canonical sect %s keeps identical colour across seeds 11 and 23" % sk
		)

	# 3. Legacy Ruins `+N` cluster badge radial offset keeps count_occluded_cluster_badges() == 0
	#    even when pins sit right on top of a great_seat sprite and sect realm label!
	var mv_r: MapView = auto_free(_MapView.new())
	mv_r.size = Vector2(1280.0, 720.0)
	mv_r._grid_size = Vector2i(100, 100)
	mv_r._region_font = mv_r.get_theme_default_font()
	mv_r._realms = [{"name": "Tùng Đào Cung", "centre": Vector2(50.0, 50.0), "width_tiles": 34.0}]
	mv_r.set_state(
		[{"id": "pl_seat_1", "name": "Tùng Đào", "tile": Vector2i(50, 50), "kind": "great_seat"}],
		Vector2i(10, 10),
		"pl_seat_1",
		""
	)
	add_child(mv_r)
	mv_r.set_strategic_lens_data(MapView.MODE_LEGACY_RUINS, {
		"lens_id": "legacy_ruins",
		"places": {
			"pl_seat_1": {"ref_id": "ruin_a", "pin_kind": "ruin", "status": "ruined", "score": 0.9, "tint": Color("#84191B"), "label": "Seat Ruin", "count": 4, "tile": [50, 50]},
			"pl_near": {"ref_id": "ruin_b", "pin_kind": "ruin", "status": "scarred_landmark", "score": 0.7, "tint": Color("#8E6B3E"), "label": "Near Ruin", "count": 3, "tile": [51, 50]},
		},
	})
	await get_tree().process_frame
	assert_eq(
		int(mv_r.call(&"count_occluded_cluster_badges")),
		0,
		"radial offset ensures 0 occluded +N cluster badges over seat sprite & sect label"
	)


func test_cycle10_god_mode_rollback_warning_clear_en_l10n_and_shatter_sect_visibility() -> void:
	var s: GameSession = _make_observer_session(10011)
	s.enable_sandbox_mode()
	var loc := Loc.new()
	loc.set_locale("en")
	var drawer: GodModeDrawer = auto_free(_GodModeDrawer.new())
	drawer.setup(s, loc)
	drawer.custom_minimum_size = Vector2(_GodModeDrawer.DRAWER_WIDTH, 980.0)
	drawer.size = Vector2(_GodModeDrawer.DRAWER_WIDTH, 980.0)
	add_child(drawer)
	await get_tree().process_frame

	# 1. Post-rollback stale amber warning banner MUST hide cleanly when checkpoints empty or cleared
	var cp1 := {
		"slot": 1,
		"slot_name": "divine_checkpoint_10011_1",
		"year": s.year,
		"season": s.season,
		"decree_label": "Bless Bloodline",
		"unix": int(Time.get_unix_time_from_system()) - 10,
		"state_hash": "hash_c10",
	}
	drawer.set_checkpoints([cp1])
	drawer.set_checkpoint_cooldown_warning(
		"Rollback will also undo",
		cp1,
		120,
		{"will_also_undo_decree": "Bless Bloodline", "earliest_undone_year": s.year, "remaining_seasons": 4}
	)
	await get_tree().process_frame
	var warn_banner: Control = drawer.find_child("CheckpointCooldownWarnBanner", true, false) as Control
	assert_true(warn_banner != null and warn_banner.visible, "warning banner visible while active checkpoint & multi-decree warn set")
	# Simulate post-rollback empty checkpoint list (mirrors p4-11b)
	drawer.set_checkpoints([])
	await get_tree().process_frame
	assert_false(warn_banner.visible, "stale amber warning banner MUST hide immediately when checkpoints become empty post-rollback")
	assert_true(drawer.get_rollback_button().disabled, "rollback button disabled when no checkpoint remains")
	# Calling set_checkpoint_cooldown_warning with empty message + empty meta also keeps banner hidden
	drawer.set_checkpoint_cooldown_warning("", {}, 0, {})
	await get_tree().process_frame
	assert_false(warn_banner.visible, "explicit clear keeps cooldown banner hidden")
	# Stale multi-decree warning with no checkpoint & 0s cooldown stays hidden
	drawer.set_checkpoint_cooldown_warning("stale", {}, 0, {"will_also_undo_decree": "Bless Bloodline"})
	await get_tree().process_frame
	assert_false(warn_banner.visible, "multi-decree warning without active checkpoint or cooldown MUST stay hidden")

	# 2. Zero hardcoded VI realm/stage/lineage strings inside EN God Mode tabs
	var banned_vi := ["Luyện Khí", "Trúc Cơ", "Kết Đan", "Nguyên Anh", "Hóa Thần", "Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn", "Nhất Mạch"]
	drawer.select_tab(_GodModeDrawer.TAB_RULES_FORGE)
	drawer._fold_states["rf_create_cultivator"] = false
	drawer._fold_states["rf_drop_relic"] = false
	drawer._fold_states["rf_bless_bloodline"] = false
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	var opt_cult_realm: OptionButton = drawer.find_child("OptForgeCultRealm", true, false) as OptionButton
	assert_true(opt_cult_realm != null and opt_cult_realm.item_count == 5, "Create Cultivator exposes 5 realm options")
	var expected_en_realms := ["Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation"]
	for ri in 5:
		var rt: String = opt_cult_realm.get_item_text(ri)
		assert_eq(rt, expected_en_realms[ri], "EN Create Cultivator realm[%d] localized cleanly" % ri)
		for vi_tok in banned_vi:
			assert_false(rt.contains(vi_tok), "EN realm option must never leak '%s'" % vi_tok)

	var opt_relic_tier: OptionButton = drawer.find_child("OptForgeRelicTier", true, false) as OptionButton
	assert_true(opt_relic_tier != null and opt_relic_tier.item_count == 4, "Drop Relic Lure exposes 4 tier options")
	assert_eq(opt_relic_tier.get_item_text(1), "Tier 2 · Earth-grade (Địa)", "EN Tier 2 clarified as Earth-grade (Địa)")

	assert_eq(drawer._localized_realm_label("Hóa Thần Trung kỳ"), "Deity Transformation · Mid", "EN Incarnate formats Hóa Thần Trung kỳ cleanly")
	assert_eq(drawer._localized_lineage_label("Đàm Tùng Lại Nhất Mạch"), "Đàm Tùng Lại Inheritance", "EN Bless Bloodline strips Nhất Mạch -> Inheritance")
	assert_eq(drawer._localized_lineage_label("Đàm Tùng Lại Dao Lineage"), "Đàm Tùng Lại Inheritance", "EN lineage suffix standardized to Inheritance")

	# Switch to VI and confirm VI stays authentic Vietnamese
	loc.set_locale("vi")
	await get_tree().process_frame
	assert_eq(drawer._localized_realm_label("Hóa Thần Trung kỳ", 4, 1), "Hóa Thần Trung kỳ", "VI realm+stage preserved")
	assert_eq(drawer._localized_lineage_label("Đàm Tùng Lại Nhất Mạch"), "Đàm Tùng Lại Nhất Mạch", "VI Nhất Mạch preserved")
	assert_true(loc.t("ui.god.ripples_search").length() <= 28, "VI ripples search placeholder shortened for 720p (got '%s')" % loc.t("ui.god.ripples_search"))
	assert_false(loc.t("history.divine_drop_relic_lure").contains("({item})"), "VI drop_relic_lure avoids nested (({item}))")
	loc.set_locale("en")
	await get_tree().process_frame
	assert_false(loc.t("history.divine_drop_relic_lure").contains("({item})"), "EN drop_relic_lure avoids nested (({item}))")

	# 3. Compact Rules & Forge layout keeps collapsed `> Shatter Sect` 100% unclipped inside 1080p drawer with banner visible
	drawer._fold_states["rf_storyteller"] = false
	drawer._fold_states["rf_create_cultivator"] = true
	drawer._fold_states["rf_drop_relic"] = true
	drawer._fold_states["rf_found_sect"] = true
	drawer._fold_states["rf_bless_bloodline"] = true
	drawer._fold_states["rf_shatter_sect"] = true
	drawer.set_checkpoints([cp1])
	drawer.set_checkpoint_cooldown_warning("warn", cp1, 120, {"will_also_undo_decree": "Bless Bloodline", "earliest_undone_year": s.year, "remaining_seasons": 4})
	drawer._rebuild_active_tab()
	await get_tree().process_frame
	await get_tree().process_frame
	var min_w: float = drawer.get_combined_minimum_size().x
	assert_true(min_w <= _GodModeDrawer.DRAWER_WIDTH + 0.5, "single-row dials keep drawer min_w (%.1f) <= %.1f" % [min_w, _GodModeDrawer.DRAWER_WIDTH])
	var scroll_c: ScrollContainer = drawer.find_child("DrawerBodyScroll", true, false) as ScrollContainer
	var fold_shatter: Control = drawer.find_child("Fold_rf_shatter_sect", true, false) as Control
	assert_true(scroll_c != null and fold_shatter != null, "scroll container and Fold_rf_shatter_sect exist")
	var sh_bot: float = fold_shatter.position.y + fold_shatter.size.y
	assert_true(
		sh_bot <= scroll_c.size.y + 1.0,
		"collapsed Fold_rf_shatter_sect bottom (%.1f) fits unclipped inside 1080p scroll viewport (%.1f)" % [sh_bot, scroll_c.size.y]
	)
