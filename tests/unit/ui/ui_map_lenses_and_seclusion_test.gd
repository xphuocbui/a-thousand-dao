extends DaoTestSuite
## Wave 3 Lane W3-A verification for 2026-12-14 Gameplay & Game Feel Polish Campaign:
## 1. First Steps elapsed_seasons < 12 gate, frontend block persistence, Settings mute keys (breakthrough / lifespan).
## 2. Ascension theme routing (ascension_beyond_mortal_dust), milestone VFX payoffs, pan_to_tile & KEY_HOME recenter.
## 3. Seclusion wake_detail intervention formatting, multi-pause digest deduplication, partial_season_lost < 25%
##    modal suppression (Council D4c), preflight coverage, and _format_action_result_line localization.
## 4. MapWindowRouter Wave-2 action resolution, burn_life 3rd arg, atomic allocate_dao_do_plan, and War Room 250ms debounce.
## 5. Strategic Map Lenses v2 (Diplo/War, Market severed trade links, Qi/Danger non-short-circuit fill+border),
##    AliveLayer Evergreen World Cycle pins (4 cycles), and MapView multi-waypoint Fastest vs Safest travel previews.

const _MapScreen := preload("res://src/ui/greybox/map_screen.gd")
const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")
const _MapView := preload("res://src/ui/map/map_view.gd")
const _AliveLayer := preload("res://src/ui/map/alive_layer.gd")
const _AdvisorFocus := preload("res://src/gameplay/session/advisor_focus.gd")

var _map_screens: Array[Control] = []


static func _collect_unparented_nodes(obj: Object, visited: Dictionary, out: Array[Node]) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var oid: int = obj.get_instance_id()
	if visited.has(oid):
		return
	visited[oid] = true
	for prop in obj.get_property_list():
		var v: Variant = obj.get(str(prop.name))
		if v is Node and is_instance_valid(v):
			var n := v as Node
			_collect_unparented_nodes(n, visited, out)
			if n.get_parent() == null:
				out.append(n)


func after_test() -> void:
	for ms in _map_screens:
		if is_instance_valid(ms):
			if ms.get_parent() != null:
				ms.get_parent().remove_child(ms)
			var visited: Dictionary = {}
			var orphans: Array[Node] = []
			_collect_unparented_nodes(ms, visited, orphans)
			for n in orphans:
				if is_instance_valid(n) and n != ms and n.get_parent() == null:
					n.free()
	_map_screens.clear()
	super()


func _make_map_screen() -> Control:
	var ms: Control = auto_free(_MapScreen.new())
	_map_screens.append(ms)
	return ms


func _make_session(seed_val: int = 4242) -> GameSession:
	var s: GameSession = TestFixtures.cached_small_session(
		seed_val,
		{
			"mode": "roll",
			"name": "Tester",
			"gender": "male",
			"origin": "tan_tu",
			"playthrough_mode": "continue",
			"tribulation_enabled": false,
		}
	)
	return s


func test_frontend_block_persists_first_steps_state_with_typed_guards() -> void:
	var parsed: Dictionary = _MapScreen.parse_frontend_block(
		{
			"outliner_pins": ["npc_1"],
			"once_per_bottleneck": true,
			"once_per_lifespan": false,
			"first_steps_dismissed": true,
			"first_steps_done": {"focus": true, "abode": true, "bad_val": "nope"},
		}
	)
	assert_true(bool(parsed.get("first_steps_dismissed", false)), "first_steps_dismissed round-trips")
	var done_d: Dictionary = Dictionary(parsed.get("first_steps_done", {}))
	assert_true(bool(done_d.get("focus", false)), "first_steps_done.focus preserved")
	assert_true(bool(done_d.get("abode", false)), "first_steps_done.abode preserved")
	assert_false(done_d.has("bad_val"), "non-bool first_steps_done entries are filtered out")

	var invalid_parsed: Dictionary = _MapScreen.parse_frontend_block({"first_steps_dismissed": "yes", "first_steps_done": []})
	assert_false(bool(invalid_parsed.get("first_steps_dismissed", true)), "invalid dismissed type defaults false")
	assert_true(Dictionary(invalid_parsed.get("first_steps_done", {})).is_empty(), "invalid done type defaults empty")


func test_first_steps_gate_uses_elapsed_seasons_and_mute_keys_match_game_menu() -> void:
	var s: GameSession = _make_session(4243)
	var clk: Dictionary = GameQuery.clock(s)
	assert_eq(int(clk.get("elapsed_seasons", -1)), 0, "fresh game starts at elapsed_seasons == 0 even at Year 1200")

	var ms: Control = _make_map_screen()
	ms.gd = game_data()
	ms.session = s
	ms.turn = TurnController.new(s)
	ms._first_steps_card = auto_free(PanelContainer.new())
	assert_true(ms._should_show_first_steps_card(), "First Steps shows at Year 1200 (elapsed_seasons == 0 < 12)")

	ms._first_steps_dismissed = true
	assert_false(ms._should_show_first_steps_card(), "First Steps hides when dismissed")
	ms._first_steps_dismissed = false

	# Verify Settings mute keys use 'breakthrough' and 'lifespan' (matching GameMenu.MUTABLE_ALERT_KINDS).
	var snap := {"age": 98.0, "lifespan": 100.0}
	ms._muted_alert_kinds = {"lifespan": true, "breakthrough": true}
	ms._evaluate_check_focus_escalation(snap, [])
	assert_true(ms.turn.check_focus_alert_id != "lifespan", "muting 'lifespan' suppresses lifespan escalation")
	assert_true(ms.turn.check_focus_alert_id != "bottleneck", "muting 'breakthrough' suppresses bottleneck escalation")

	ms._muted_alert_kinds = {}
	ms._evaluate_check_focus_escalation(snap, [])
	assert_eq(ms.turn.check_focus_alert_id, "lifespan", "unmuted 'lifespan' escalates near end of lifespan")
	s.shutdown()


func test_ascension_theme_constant_and_milestone_vfx_payoffs() -> void:
	assert_eq(
		_MapScreen.ASCENSION_THEME_TRACK_ID,
		"ascension_beyond_mortal_dust",
		"Lv 110 Ascension climax routes to ascension_beyond_mortal_dust"
	)
	var ms: Control = _make_map_screen()
	ms.gd = game_data()
	var host: Control = auto_free(Control.new())
	add_child(host)
	host.size = Vector2(640, 480)
	ms._maybe_trigger_milestone_payoffs("end_season", {"ok": true, "events": [{"kind": "minor_stage_up"}]}, host)
	assert_true(
		host.find_child(NonCombatVfxFx.NAME_MINOR_STAGE_UP, true, false) != null,
		"minor_stage_up event spawns minor stage burst VFX"
	)
	ms._maybe_trigger_milestone_payoffs("claim_sect_head_succession", {"ok": true, "events": []}, host)
	assert_true(
		host.find_child(NonCombatVfxFx.NAME_SECT_HEAD_ACCESSION, true, false) != null,
		"claim_sect_head_succession spawns Sect Head accession burst VFX"
	)
	ms._maybe_trigger_milestone_payoffs("adopt_disciple_as_child", {"ok": true, "events": []}, host)
	assert_true(
		host.find_child(NonCombatVfxFx.NAME_FORMAL_ADOPTION, true, false) != null,
		"adopt_disciple_as_child spawns Formal Adoption burst VFX"
	)
	ms._maybe_trigger_milestone_payoffs("respec_subtree", {"ok": true, "events": []}, host)
	assert_true(
		host.find_child(NonCombatVfxFx.NAME_SUBTREE_RESPEC, true, false) != null,
		"respec_subtree spawns Subtree Respec burst VFX"
	)
	NonCombatVfxFx.cleanup_vfx_in(host)
	assert_eq(host.find_child(NonCombatVfxFx.NAME_MINOR_STAGE_UP, true, false), null, "cleanup leaves 0 VFX orphans")
	remove_child(host)


func test_seclusion_wake_detail_digest_dedup_and_minor_partial_preflight_suppression() -> void:
	var ms: Control = _make_map_screen()
	ms.gd = game_data()
	var wake_q: Dictionary = ms.format_seclusion_wake_detail(
		"quest_deadline", {"quest_id": "q_1", "quest_name": "Herb Gathering", "seasons_left": 2}
	)
	assert_false(str(wake_q.get("title", "")).contains("quest_deadline"), "wake title is human-readable, not raw snake_case")
	assert_true(str(wake_q.get("body", "")).contains("Herb Gathering"), "wake body includes quest name")
	assert_eq(str(wake_q.get("view_kind", "")), "quests", "quest wake routes View button to quests")

	var wake_a: Dictionary = ms.format_seclusion_wake_detail(
		"watched_auction", {"venue": "Jade Market", "place_id": "p_1", "seasons_until_open": 1}
	)
	assert_true(str(wake_a.get("body", "")).contains("Jade Market"), "auction wake includes venue")
	assert_eq(str(wake_a.get("view_kind", "")), "market", "auction wake routes View button to market")

	var wake_sr: Dictionary = ms.format_seclusion_wake_detail(
		"open_secret_realm", {"place_id": "sr_1", "place_name": "Phu Tang Canh"}
	)
	assert_eq(str(wake_sr.get("view_kind", "")), "place", "secret realm wake routes View to place")

	var wake_hd: Dictionary = ms.format_seclusion_wake_detail("heart_demon", {"desc": "Inner shadow surged."})
	assert_eq(str(wake_hd.get("view_kind", "")), "character", "heart demon wake routes View to character")

	var merged: Array = _MapScreen.merge_multi_digest_lines(
		["Season 1: +10 Tu Vi", "World event A"],
		["World event A", "Season 2: +12 Tu Vi", "World event A"]
	)
	assert_eq(merged.size(), 3, "duplicate lines across multi-pause digests are deduplicated")
	assert_eq(merged[0], "Season 1: +10 Tu Vi")
	assert_eq(merged[1], "World event A")
	assert_eq(merged[2], "Season 2: +12 Tu Vi")

	# Council D4c: partial_season_lost < 25% alone suppresses blocking modal.
	var minor_pf := {
		"has_errors": false,
		"threatened_quests": [],
		"watched_auctions": [],
		"upkeep_shortfall": false,
		"warnings": [{"code": "partial_season_lost", "severity": "warning", "time_used_pct": 18}],
	}
	assert_true(_MapScreen.is_minor_partial_season_only(minor_pf), "< 25% partial_season_lost alone suppresses modal")

	var major_pf := {
		"has_errors": false,
		"threatened_quests": [],
		"watched_auctions": [],
		"upkeep_shortfall": false,
		"warnings": [{"code": "partial_season_lost", "severity": "warning", "time_used_pct": 30}],
	}
	assert_false(_MapScreen.is_minor_partial_season_only(major_pf), ">= 25% partial_season_lost still shows modal")

	var mixed_pf := {
		"has_errors": false,
		"threatened_quests": [{"id": "q1"}],
		"watched_auctions": [],
		"upkeep_shortfall": false,
		"warnings": [{"code": "partial_season_lost", "severity": "warning", "time_used_pct": 10}],
	}
	assert_false(_MapScreen.is_minor_partial_season_only(mixed_pf), "quest conflict prevents modal suppression")


func test_format_action_result_line_prefers_localized_text_key_and_params() -> void:
	var ms: Control = _make_map_screen()
	ms.gd = game_data()
	var line_fallback: String = ms._format_action_result_line(
		{"ok": true, "lines": ["Raw fallback line"]}, "default"
	)
	assert_eq(line_fallback, "Raw fallback line", "falls back to lines[0] when no text_key")

	var line_key: String = ms._format_action_result_line(
		{"ok": true, "text_key": "ui.map.the_season_ends", "params": {}, "lines": ["Raw English line"]}, "default"
	)
	assert_true(line_key != "Raw English line", "prefers localized text_key over raw English lines[0]")
	assert_true(line_key != "", "localized text_key produces non-empty text")


func test_window_router_resolves_burn_life_atomic_plan_and_all_wave2_actions() -> void:
	var s: GameSession = _make_session(4244)
	var dummy_cb := func(_a, _b, _c, _d, _e): return {"ok": true}

	# breakthrough + attempt_breakthrough with burn_life 3rd arg
	var r_bt: Dictionary = _WindowRouter.resolve_session_action(s, "breakthrough", [false, true, true], dummy_cb)
	assert_true(bool(r_bt.get("ok", false)), "breakthrough with burn_life 3rd arg resolves")
	var r_abt: Dictionary = _WindowRouter.resolve_session_action(s, "attempt_breakthrough", [false, null, true], dummy_cb)
	assert_true(bool(r_abt.get("ok", false)), "attempt_breakthrough alias resolves")

	var tb_view: Dictionary = _WindowRouter.build_tribulation_view(
		s, TribulationScreen.MODE_CONFIRM, null, [false, true, true], false
	)
	assert_true(bool(tb_view.get("burn_life", false)), "build_tribulation_view preserves burn_life from pending_bt_args[2]")

	# All Wave-2 session actions resolve cleanly with valid bound Callables
	var wave2_cases: Array = [
		["allocate_dao_do_plan", [[1, 2], {}]],
		["reattune_masterwork_art", ["item_1", {"art_id": "art_1"}]],
		["meditate_heart_demon", []],
		["co_reside_dao_lu", ["npc_1"]],
		["dispatch_disciple_errand", ["npc_1", "gather"]],
		["call_sworn_sibling_help", ["npc_1", {}]],
		["scavenge_ruin", ["place_1"]],
		["feed_beast_core", ["beast_1", "core_1", 2]],
		["pin_sovereign_priority", ["wonder_1", ""]],
		["use_sovereign_treasury_copay", ["wonder", 500, ""]],
		["fence_shadow_item", ["item_1", {}]],
		["buy_shadow_lot", ["lot_1", {}]],
		["auction_jump_bid", ["auc_1", 0.25]],
		["auction_proxy_bid", ["auc_1", 1000]],
		["track_set_rumor", ["set_1", {}]],
		["harvest_and_replant", [0]],
		["glimpse_dao_way", ["combat", ""]],
		["reroll_dao_way", ["cultivation"]],
		["way_reroll_glimpse", ["alchemy"]],
	]
	for entry in wave2_cases:
		var act_name: String = str(entry[0])
		var act_args: Array = entry[1] as Array
		var res: Dictionary = _WindowRouter.resolve_session_action(s, act_name, act_args, dummy_cb)
		assert_true(bool(res.get("ok", false)), "MapWindowRouter resolves Wave-2 action '%s'" % act_name)
		var cb: Variant = res.get("callable", null)
		assert_true(cb is Callable and (cb as Callable).is_valid(), "Callable for '%s' is valid on GameSession" % act_name)
	s.shutdown()


func test_war_room_debounce_interval_and_alive_layer_evergreen_pins() -> void:
	assert_eq(_MapScreen.WAR_ROOM_ODDS_DEBOUNCE_SEC, 0.25, "War Room debounce is 250ms")

	var al: Control = auto_free(_AliveLayer.new())
	al.set_world_state_markers(
		[
			{"kind": "grand_auction", "tile": Vector2(10, 10), "id": "ev_auc"},
			{"kind": "beast_tide", "tile": Vector2(20, 20), "id": "ev_bt"},
			{"kind": "secret_realm", "tile": Vector2(30, 30), "id": "ev_sr"},
			{"kind": "sect_tournament", "tile": Vector2(40, 40), "id": "ev_trn"},
			{"kind": "sect_war", "tile": Vector2(50, 50), "id": "war_1"},
			{"kind": "great_project", "tile": Vector2(60, 60), "id": "gp_1"},
			{"kind": "calamity", "tile": Vector2(70, 70), "id": "cal_1"},
			{"kind": "unknown_kind", "tile": Vector2(80, 80), "id": "bad"},
		]
	)
	assert_eq(al.world_state_marker_count(), 7, "AliveLayer accepts all 4 Evergreen cycle kinds + 3 legacy kinds")
	assert_eq(al.world_state_marker_count("grand_auction"), 1, "grand_auction pin counted")
	assert_eq(al.world_state_marker_count("beast_tide"), 1, "beast_tide pin counted")
	assert_eq(al.world_state_marker_count("secret_realm"), 1, "secret_realm pin counted")
	assert_eq(al.world_state_marker_count("sect_tournament"), 1, "sect_tournament pin counted")


func test_map_view_waypoint_travel_preview_and_strategic_lens_v2_overlays() -> void:
	var mv: Control = auto_free(_MapView.new())
	assert_false(mv.has_active_travel_route(), "no active travel route before preview")

	mv.set_travel_route_preview(
		"dest_1",
		[Vector2i(10, 10), Vector2i(15, 12), Vector2i(20, 14)],
		[Vector2i(10, 10), Vector2i(12, 18), Vector2i(20, 14)],
		[{"tile": Vector2i(15, 12), "danger": 4, "hazard": 1.1}],
		true
	)
	assert_true(mv.has_active_travel_route(), "waypoint preview activates travel route")
	var pv: Dictionary = mv.travel_route_preview()
	assert_eq(str(pv.get("dest_id", "")), "dest_1")
	assert_eq(Array(pv.get("fastest", [])).size(), 3, "fastest waypoints stored")
	assert_eq(Array(pv.get("safest", [])).size(), 3, "safest waypoints stored")
	assert_eq(Array(pv.get("hazards", [])).size(), 1, "hazard waypoints stored")
	assert_true(bool(pv.get("safe_roads_active", false)), "safe_roads_active flag stored")

	mv.clear_travel_route_preview()
	assert_false(mv.has_active_travel_route(), "clearing waypoint preview disables active route")

	# Strategic lens trade links + province danger borders
	var links := [{"from_tile": Vector2i(10, 10), "to_tile": Vector2i(30, 30), "severed": true}]
	var borders := {1: Color(0.85, 0.2, 0.15, 0.9)}
	mv.set_strategic_lens(_MapView.MODE_MARKET_AUCTIONS, {}, [], {}, links, borders)
	assert_eq(mv.lens_trade_links().size(), 1, "Market lens stores war-severed trade links")
	assert_eq(mv.lens_province_borders().size(), 1, "Strategic lens stores per-province accent/danger borders")

	mv.set_strategic_lens(_MapView.MODE_TERRAIN)
	assert_true(mv.lens_trade_links().is_empty(), "Clearing to terrain clears trade links")
	assert_true(mv.lens_province_borders().is_empty(), "Clearing to terrain clears province borders")


func test_qi_danger_lens_does_not_short_circuit_fill_on_high_danger() -> void:
	var s: GameSession = _make_session(4245)
	var ms: Control = _make_map_screen()
	ms.gd = game_data()
	ms.session = s
	var fake_provs := [
		{"id": 101, "name": "Poor Safe", "region": 0, "stats": {"qi_density": 0.75, "danger": 1}, "places": []},
		{"id": 102, "name": "Rich Dangerous", "region": 0, "stats": {"qi_density": 2.20, "danger": 4}, "places": []},
		{"id": 103, "name": "Poor Dangerous", "region": 0, "stats": {"qi_density": 0.75, "danger": 4}, "places": []},
	]
	var qd: Dictionary = ms._build_qi_danger_lens(fake_provs, false)
	var cols: Dictionary = Dictionary(qd.get("colours", {}))
	var bds: Dictionary = Dictionary(qd.get("borders", {}))
	assert_true(bds.has(102) and bds.has(103), "High-danger provinces receive danger border highlights")
	assert_false(bds.has(101), "Safe province has no danger border")
	var c_rich_d: Color = cols[102] as Color
	var c_poor_d: Color = cols[103] as Color
	assert_true(c_rich_d != c_poor_d, "Qi richness fill differs between rich and poor provinces even at danger >= 4 (no short-circuit)")
	assert_true(c_rich_d.g > c_poor_d.g or c_rich_d.a > c_poor_d.a, "Rich dangerous province retains richer Qi fill encoding")
	s.shutdown()


func test_wave4a_map_screen_binds_all_wave3_window_readers_and_signals() -> void:
	var s: GameSession = _make_session(4246)
	var ms: Control = _MapScreen.new()
	ms.gd = game_data()
	ms.session = s
	add_child(ms)

	# 1. CharacterWindow breakthrough_quote_reader
	var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
	assert_true(cw != null and cw.breakthrough_quote_reader.is_valid(), "CharacterWindow.breakthrough_quote_reader wired")
	var cw_q: Variant = cw.breakthrough_quote_reader.call({})
	assert_true(cw_q is Dictionary, "CharacterWindow.breakthrough_quote_reader returns Dictionary")

	# 2. TribulationScreen breakthrough_quote_reader
	assert_true(ms._tribulation_screen.breakthrough_quote_reader.is_valid(), "TribulationScreen.breakthrough_quote_reader wired")
	var tb_q: Variant = ms._tribulation_screen.breakthrough_quote_reader.call({})
	assert_true(tb_q is Dictionary, "TribulationScreen.breakthrough_quote_reader returns Dictionary")

	# 3. DaoDoScreen build_delta_change_reader + atomic allocate_dao_do_plan result routing
	assert_true(ms._dao_do_screen.build_delta_change_reader.is_valid(), "DaoDoScreen.build_delta_change_reader wired")
	var dd_d: Variant = ms._dao_do_screen.build_delta_change_reader.call({})
	assert_true(dd_d is Dictionary, "DaoDoScreen.build_delta_change_reader returns Dictionary")
	ms._win_action = "allocate_dao_do_plan"
	ms._on_window_action_done({"ok": false, "reason": "insufficient_points", "lines": ["Insufficient Dao points."]})
	assert_true(
		ms._dao_do_screen.plan_error_text().contains("insufficient_points"),
		"allocate_dao_do_plan failure routes into DaoDoScreen.show_plan_apply_result()"
	)

	# 4. BeastsWindow synergy_feed_reader
	var sf_reader: Variant = ms._beasts_win.get("synergy_feed_reader")
	assert_true(sf_reader is Callable and (sf_reader as Callable).is_valid(), "BeastsWindow.synergy_feed_reader wired")
	var sf_v: Variant = (sf_reader as Callable).call()
	assert_true(sf_v is Dictionary and bool((sf_v as Dictionary).get("ok", false)), "BeastsWindow.synergy_feed_reader returns ok view")

	# 5. RefiningWindow build_delta_reader & reattune_quote_reader
	assert_true(ms._refining_screen.build_delta_reader.is_valid(), "RefiningWindow.build_delta_reader wired")
	assert_true(ms._refining_screen.reattune_quote_reader.is_valid(), "RefiningWindow.reattune_quote_reader wired")
	var rf_d: Variant = ms._refining_screen.build_delta_reader.call({})
	assert_true(rf_d is Dictionary, "RefiningWindow.build_delta_reader returns Dictionary")
	var rf_q: Variant = ms._refining_screen.reattune_quote_reader.call("", {})
	assert_true(rf_q is Dictionary, "RefiningWindow.reattune_quote_reader returns Dictionary")

	# 6. AbodeScreen dual_furnace_quote_reader & abode_extras_reader
	assert_true(ms._abode_screen.dual_furnace_quote_reader.is_valid(), "AbodeScreen.dual_furnace_quote_reader wired")
	assert_true(ms._abode_screen.abode_extras_reader.is_valid(), "AbodeScreen.abode_extras_reader wired")
	var ab_df: Variant = ms._abode_screen.dual_furnace_quote_reader.call("tu_khi_dan", "", 1)
	assert_true(ab_df is Dictionary, "AbodeScreen.dual_furnace_quote_reader returns Dictionary")
	var ab_ex: Variant = ms._abode_screen.abode_extras_reader.call()
	assert_true(ab_ex is Dictionary, "AbodeScreen.abode_extras_reader returns Dictionary")

	# 7. SectWindow tong_chu_steering_reader
	var sw: SectWindow = ms._win.window("sect") as SectWindow
	assert_true(sw != null and sw.tong_chu_steering_reader.is_valid(), "SectWindow.tong_chu_steering_reader wired")
	var sw_v: Variant = sw.tong_chu_steering_reader.call()
	assert_true(sw_v is Dictionary and bool((sw_v as Dictionary).get("ok", false)), "SectWindow.tong_chu_steering_reader returns ok view")

	# 8. RankingsWindow sect_hegemony_reader
	var rw: RankingsWindow = ms._win.window("rankings") as RankingsWindow
	assert_true(rw != null and rw.sect_hegemony_reader.is_valid(), "RankingsWindow.sect_hegemony_reader wired")
	var rw_v: Variant = rw.sect_hegemony_reader.call()
	assert_true(rw_v is Dictionary and bool((rw_v as Dictionary).get("ok", false)), "RankingsWindow.sect_hegemony_reader returns ok view")

	# 9. RelationshipsWindow giang_ho_social_reader
	var relw: RelationshipsWindow = ms._win.window("relationships") as RelationshipsWindow
	assert_true(relw != null and relw.giang_ho_social_reader.is_valid(), "RelationshipsWindow.giang_ho_social_reader wired")
	var rel_v: Variant = relw.giang_ho_social_reader.call("")
	assert_true(rel_v is Dictionary and bool((rel_v as Dictionary).get("ok", false)), "RelationshipsWindow.giang_ho_social_reader returns ok view")

	# 10. PlacesPanel discovery clues + held sets for rumor + session_action_requested signal
	ms._sync_places_discovery_clues()
	assert_true(
		ms._places.get_signal_connection_list(&"session_action_requested").size() >= 1,
		"PlacesPanel.session_action_requested connected to MapScreen"
	)

	# 11. MarketWindow _read_window enriches econ_view disruption data & shadow_desk
	var mv: Dictionary = ms._read_window("market", "")
	assert_true(mv.get("shadow_desk", null) is Dictionary, "MarketWindow view carries shadow_desk dictionary")

	# 12. NewsWindow strategic_cta_requested connected and routes open_war_lens cleanly
	var nw: GameWindow = ms._win.window("news")
	assert_true(nw != null, "NewsWindow registered in MapScreen")
	assert_true(
		nw.is_connected(&"strategic_cta_requested", Callable(ms, "_on_news_strategic_cta")),
		"NewsWindow.strategic_cta_requested connected to MapScreen._on_news_strategic_cta"
	)
	nw.emit_signal(&"strategic_cta_requested", "open_war_lens", {})
	assert_eq(ms._map.province_mode(), _MapView.MODE_DIPLO_WAR, "NewsWindow open_war_lens CTA switches MapScreen to War lens")

	# 13. WayGlimpseModal reroll_with_focus_requested & glimpse_requested connected
	assert_true(
		ms._way_glimpse_modal.is_connected(&"reroll_with_focus_requested", Callable(ms, "_on_way_glimpse_reroll_requested")),
		"WayGlimpseModal.reroll_with_focus_requested connected to MapScreen"
	)
	assert_true(
		ms._way_glimpse_modal.is_connected(&"glimpse_requested", Callable(ms, "_on_way_glimpse_requested")),
		"WayGlimpseModal.glimpse_requested connected to MapScreen"
	)

	# Free the mounted MapScreen directly (all children are parented after _ready) so after_test sees 0 orphans.
	remove_child(ms)
	_map_screens.erase(ms)
	ms.free()
	s.shutdown()


func test_lane_r4_ui_regressions() -> void:
	var s: GameSession = _make_session(4250)
	var ms: Control = _MapScreen.new()
	ms.gd = game_data()
	ms.session = s
	add_child(ms)

	# 1. Swarm P0-8: failed breakthrough (ok=true, success=false) must NOT trigger Golden Dao-Lotus VFX.
	NonCombatVfxFx.cleanup_vfx_in(ms)
	ms._maybe_trigger_breakthrough_stinger("breakthrough", {"ok": true, "success": false, "events": []})
	assert_eq(
		ms.find_child("NonCombatVfxMapBreakthrough", true, false),
		null,
		"failed breakthrough does not spawn Golden Dao-Lotus VFX"
	)
	ms._maybe_trigger_breakthrough_stinger("breakthrough", {"ok": true, "success": true, "events": []})
	assert_true(
		ms.find_child("NonCombatVfxMapBreakthrough", true, false) != null,
		"successful breakthrough spawns Golden Dao-Lotus VFX"
	)
	NonCombatVfxFx.cleanup_vfx_in(ms)

	# 2. Swarm P0-7: Climax War Room prep context marks pure_arena=true, exclude_consumables=true, lay=false.
	var rival_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 1, "age": 24.0, "location_id": s.player.location_id})
	var trn_ctx: Dictionary = ms._build_fight_prep_context(-1, "foreseen", {}, rival_id, "tournament", true)
	assert_true(bool(trn_ctx.get("pure_arena", false)), "tournament War Room context sets pure_arena=true")
	assert_true(bool(trn_ctx.get("exclude_consumables", false)), "tournament War Room context sets exclude_consumables=true")
	assert_false(bool(trn_ctx.get("lay", true)), "tournament War Room context sets lay=false")

	# 3. Codex NEW-P1-01: _on_fight_prep_confirmed never clears _prep_toggle_queue when busy.
	ms._pending_prep_action = {"kind": "verb", "person_id": rival_id, "verb_id": "spar", "enemy_id": rival_id}
	ms._prep_toggle_queue.clear()
	ms._prep_toggle_queue.append({"action": "set_phu_bao_safety_latch", "params": true})
	# Simulate confirm while a job is not running — should pop and drain queued edit rather than discarding it.
	ms._on_fight_prep_confirmed()
	assert_false(ms._pending_confirmed_prep_action.is_empty(), "deferred confirm waits until queued edits finish draining")
	ms._pending_confirmed_prep_action.clear()
	ms._prep_toggle_queue.clear()

	# 4. Codex Partial P2-05 + Swarm Q3b: wake_detail normalization + Meditate Now CTA on heart_demon pause.
	var wake_q2: Dictionary = ms.format_seclusion_wake_detail("quest_deadline", {"quest_id": "q_norm", "seasons_until_deadline": 3})
	assert_true(str(wake_q2.get("body", "")).contains("3"), "seasons_until_deadline normalized for quest_deadline")
	var wake_u2: Dictionary = ms.format_seclusion_wake_detail("upkeep_shortfall", {"due_lt": 500, "have_lt": 200})
	assert_true(str(wake_u2.get("body", "")).contains("500"), "due_lt normalized to projected_lt")
	assert_true(str(wake_u2.get("body", "")).contains("300"), "shortfall_lt computed from due_lt - have_lt")
	ms._multi_active = true
	ms._multi_paused = true
	ms._multi_stop_reason = "heart_demon"
	ms._refresh_multi_strip()
	assert_true(
		ms._multi_intervention_meditate_btn != null and ms._multi_intervention_meditate_btn.visible,
		"Z5MultiInterventionMeditateBtn visible on heart_demon wake"
	)
	ms._multi_stop_reason = "upkeep_shortfall"
	ms._refresh_multi_strip()
	assert_false(
		ms._multi_intervention_meditate_btn.visible,
		"Z5MultiInterventionMeditateBtn hidden for non-heart_demon wakes"
	)
	ms._multi_active = false
	ms._multi_paused = false
	ms._refresh_multi_strip()

	# 5. Swarm P1-11 & P2-4: _build_hint_ui_context emits Wave AC keys and AdvisorFocus scrubs HerbFit.
	var hctx: Dictionary = ms._build_hint_ui_context()
	for req_k in ["war_room_open", "autopsy_open", "map_lenses_available", "seclusion_panel_open", "partial_season_used", "abode_herb_fit_low"]:
		assert_true(hctx.has(req_k), "_build_hint_ui_context emits '%s'" % req_k)
	for raw_h in _AdvisorFocus.WAVE_AC_ONBOARDING_HINTS:
		assert_false(str((raw_h as Dictionary).get("text", "")).contains("HerbFit"), "HerbFit jargon scrubbed from AdvisorFocus")

	remove_child(ms)
	_map_screens.erase(ms)
	ms.free()
	s.shutdown()


func test_lane_f2_war_room_queue_drain_pure_arena_router_hints_and_locale() -> void:
	var s: GameSession = _make_session(4260)
	var ms: Control = _MapScreen.new()
	ms.gd = game_data()
	ms.session = s
	add_child(ms)

	# 1. F-P1-1 / Codex NEW-P1-01: ordinary prep actions (belt pill / talisman) clear _fight_prep_edits_in_flight,
	# drain _prep_toggle_queue BEFORE deferred confirmation, preserve pure_arena, and re-enable Begin Fight!
	var rival_id: String = s.builds.create_person(
		s.rng, {"realm_index": 0, "stage": 1, "age": 24.0, "location_id": s.player.location_id}
	)
	var trn_ctx: Dictionary = ms._build_fight_prep_context(-1, "foreseen", {}, rival_id, "tournament", true)
	# Swarm P3-1 / Codex R5-P3-01: formation_presets Array entries normalized with fuel=0, fuel_cost=0, affordable=true, lay=false.
	var fps_arr: Variant = trn_ctx.get("formation_presets", null)
	assert_true(fps_arr is Array, "pure-arena formation_presets remains an Array")
	for raw_fp in Array(fps_arr):
		if raw_fp is Dictionary:
			var fp_i: Dictionary = raw_fp as Dictionary
			assert_eq(int(fp_i.get("fuel", -1)), 0, "pure-arena preset fuel normalized to 0")
			assert_eq(int(fp_i.get("fuel_cost", -1)), 0, "pure-arena preset fuel_cost normalized to 0")
			assert_true(bool(fp_i.get("affordable", false)), "pure-arena preset affordable normalized to true")
			assert_false(bool(fp_i.get("lay", true)), "pure-arena preset lay normalized to false")

	ms._pending_prep_action = {
		"kind": "enter_evergreen_tournament",
		"dispatch_action": "enter_evergreen_tournament",
		"enemy_id": rival_id,
		"situation": "foreseen",
		"encounter_kind": "tournament",
		"pure_arena": true,
		"args": [],
	}
	ms._fight.open_fight_prep(trn_ctx)
	ms._fight_prep_edits_in_flight = true
	ms._sync_fight_prep_pending_edits()
	assert_true(ms._fight.is_prep_pending_edits(), "Begin Fight disabled while ordinary prep edit is in flight")
	# Simulate an ordinary prep completion (set_combat_belt_pill) via _on_window_action_done with empty queue.
	ms._win_action = "set_combat_belt_pill"
	ms._on_window_action_done({"ok": true, "lines": ["Belt pill updated."]})
	assert_false(ms._fight_prep_edits_in_flight, "ordinary prep completion clears _fight_prep_edits_in_flight")
	assert_false(ms._fight.is_prep_pending_edits(), "Begin Fight re-enabled once ordinary prep completes")
	assert_true(ms._prep_odds_pending_pure_arena, "pure_arena preserved across ordinary prep odds refresh")

	# Simulate queued ordinary prep toggle + refusal clearing cleanly.
	ms._fight_prep_edits_in_flight = true
	ms._sync_fight_prep_pending_edits()
	ms._prep_toggle_queue.clear()
	ms._prep_toggle_queue.append({"action": "set_fight_prep_talisman", "params": {"slot": "offense", "item_id": ""}})
	ms._pending_confirmed_prep_action = ms._pending_prep_action.duplicate(true)
	ms._win_action = "set_phu_bao_safety_latch"
	ms._on_window_action_done({"ok": false, "lines": ["Refused"]})
	assert_true(ms._prep_toggle_queue.is_empty(), "queued talisman toggle popped before deferred confirm")
	assert_false(ms._pending_confirmed_prep_action.is_empty(), "deferred confirm waits until queued talisman toggle completes")
	# Wait for background job from queued toggle if started, then clear cleanly.
	if ms._job.is_running():
		ms._job.finish()
		ms._job_kind = ""
	ms._pending_confirmed_prep_action.clear()
	ms._pending_fight_prep_cancel = {"kind": "action", "act": {}}
	ms._win_action = "set_fight_prep_talisman"
	ms._on_window_action_done({"ok": true, "lines": []})
	assert_false(ms._fight_prep_edits_in_flight, "cancellation clears _fight_prep_edits_in_flight")
	assert_false(ms._fight.is_prep_pending_edits(), "cancellation clears prep_pending_edits")
	ms._pending_fight_prep_cancel.clear()
	ms._fight.close_fight_prep()
	ms._fight.visible = false
	ms._pending_prep_action.clear()

	# 2. F-P1-2: MapWindowRouter unpacks trailing use_treasury_copay dict/bool for all 3 strategic levers.
	var dummy_cb := func(_a, _b, _c, _d, _e): return {"ok": true}
	var rv1: Dictionary = _WindowRouter.resolve_session_action(s, "use_sect_lever_vassal", ["v1", "soothe", {"use_treasury_copay": true}], dummy_cb)
	assert_true(bool(rv1.get("ok", false)), "use_sect_lever_vassal resolves with trailing copay dict")
	var rv1_args: Array = (rv1["callable"] as Callable).get_bound_arguments()
	assert_eq(rv1_args, ["v1", "soothe", true], "use_sect_lever_vassal unpacks use_treasury_copay=true")

	var rv2: Dictionary = _WindowRouter.resolve_session_action(s, "use_sect_lever_dial", ["tax", 1, {"use_treasury_copay": true}], dummy_cb)
	assert_true(bool(rv2.get("ok", false)), "use_sect_lever_dial resolves with trailing copay dict")
	assert_eq((rv2["callable"] as Callable).get_bound_arguments(), ["tax", 1, true], "use_sect_lever_dial unpacks use_treasury_copay=true")

	var rv3: Dictionary = _WindowRouter.resolve_session_action(s, "use_sect_lever_petition_thien_xu", ["s_bad", true], dummy_cb)
	assert_true(bool(rv3.get("ok", false)), "use_sect_lever_petition_thien_xu resolves with trailing bool")
	assert_eq((rv3["callable"] as Callable).get_bound_arguments(), ["s_bad", true], "use_sect_lever_petition_thien_xu unpacks trailing bool")

	var rv3_def: Dictionary = _WindowRouter.resolve_session_action(s, "use_sect_lever_petition_thien_xu", ["s_bad"], dummy_cb)
	assert_eq((rv3_def["callable"] as Callable).get_bound_arguments(), ["s_bad", false], "omitted trailing copay defaults to false")

	# 3. Swarm P3-4: hint_seclusion_wake_toggles is exempt when _comparison (and _dim) are visible.
	ms._comparison.visible = true
	ms._dim.visible = true
	assert_false(
		ms._is_hint_banner_suppressed("hint_seclusion_wake_toggles"),
		"hint_seclusion_wake_toggles allowed while _comparison is visible"
	)
	assert_true(
		ms._is_hint_banner_suppressed("hint_map_lenses"),
		"unrelated hints remain suppressed while _comparison is visible"
	)
	ms._comparison.visible = false
	ms._dim.visible = false

	# 4. Swarm P3-5: _sync_hud_chrome_locale refreshes intervention card buttons cleanly.
	ms._multi_intervention_view_btn.text = "__stale__"
	ms._multi_intervention_meditate_btn.text = "__stale__"
	ms._sync_hud_chrome_locale()
	assert_true(ms._multi_intervention_view_btn.text != "__stale__", "_sync_hud_chrome_locale refreshes _multi_intervention_view_btn")
	assert_true(ms._multi_intervention_meditate_btn.text != "__stale__", "_sync_hud_chrome_locale refreshes _multi_intervention_meditate_btn")

	# 5. Swarm P3-6: upkeep_shortfall wake detail never emits raw 'LT' fallback abbreviation.
	var wake_u: Dictionary = ms.format_seclusion_wake_detail("upkeep_shortfall", {"due_lt": 250, "have_lt": 100})
	assert_false(str(wake_u.get("body", "")).contains(" LT"), "upkeep_shortfall wake body omits raw 'LT' abbreviation")

	remove_child(ms)
	_map_screens.erase(ms)
	ms.free()
	s.shutdown()
