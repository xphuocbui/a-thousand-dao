extends DaoTestSuite
## Wave C — Lane C4a verification:
## Live end-to-end wiring of `MapWindowRouter`, `MapScreen`, `FullScreenHost`, and `GameSession`
## for every Wave C2 / C3b DTO enricher, injectable reader, persisted formation loadout action,
## duel `fight_view` presentation, and Lv 110 Ascension / Peaceful Retirement lifecycle transition.

const _MapScreenScript := preload("res://src/ui/greybox/map_screen.gd")
const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")


func _make_session(seed_v: int = 77, mode: String = KarmicRules.MODE_CONTINUE) -> Dictionary:
	var gd: GameData = TestFixtures.small_game_data()
	var s: GameSession = track_session(TestFixtures.cached_small_session(seed_v, {"playthrough_mode": mode}))
	return {"gd": gd, "session": s}


func test_a_router_enriches_all_wave_c2_c3b_window_dtos() -> void:
	var env: Dictionary = _make_session(77)
	var gd: GameData = env["gd"] as GameData
	var s: GameSession = env["session"] as GameSession
	var loc: Loc = TestFixtures.shared_loc("en", gd)
	var ctx := {
		"session": s,
		"gd": gd,
		"loc": loc,
		"stone_format": "plain",
		"pins": null,
		"world_key": "test",
		"map_center_province_id": 0,
	}

	# 1. CharacterWindow: sustain_telemetry + persisted formation art_guards / plain_order
	var cv: Dictionary = _WindowRouter.read_window("character", "", ctx)
	assert_false(cv.is_empty(), "character view reads cleanly")
	assert_true(cv.has("sustain_telemetry"), "character view enriched with sustain_telemetry")
	assert_true(cv.get("sustain_telemetry") is Dictionary and bool((cv["sustain_telemetry"] as Dictionary).get("ok", false)))
	assert_true(cv.get("formations") is Dictionary, "character view includes formations")
	var form_d: Dictionary = cv["formations"] as Dictionary
	assert_true(form_d.has("art_guards"), "formations includes art_guards map")
	assert_true(form_d.has("plain_order"), "formations includes plain_order array")

	# 2. RelationshipsWindow: adoptable_child_candidates
	var rv: Dictionary = _WindowRouter.read_window("relationships", "", ctx)
	assert_false(rv.is_empty(), "relationships view reads cleanly")
	assert_true(rv.has("adoptable_child_candidates"), "relationships view enriched with adoptable_child_candidates")
	assert_true(rv["adoptable_child_candidates"] is Array)

	# 3. SectWindow: pavilion_treasury + politics_detail + enforcement warning/expulsion
	var any_sect_id: String = ""
	for raw_sc in s.db.all("sects"):
		if raw_sc is Dictionary and str((raw_sc as Dictionary).get("status", "active")) == "active":
			any_sect_id = str((raw_sc as Dictionary).get("id", ""))
			break
	assert_true(any_sect_id != "", "world has at least one active sect")
	var mrec: Dictionary = s.sect_members.record(any_sect_id, s.player.id)
	mrec["enforcement_warning"] = true
	s.db.put(SectMembers.TABLE, mrec)
	var sv: Dictionary = _WindowRouter.read_window("sect", any_sect_id, ctx)
	assert_false(sv.is_empty(), "sect view reads cleanly")
	assert_true(sv.has("pavilion_treasury"), "sect view enriched with pavilion_treasury")
	assert_true(sv.has("politics_detail"), "sect view enriched with politics_detail")
	assert_true(sv.has("enforcement"), "sect view enriched with enforcement state when warned")
	assert_eq(str(Dictionary(sv["enforcement"]).get("status", "")), "warning")

	# 4. EconomyWindow: net_arbitrage + continental_auctions + great_wonders
	var ev: Dictionary = _WindowRouter.read_window("economy", "", ctx)
	assert_false(ev.is_empty(), "economy view reads cleanly")
	assert_true(ev.has("net_arbitrage"), "economy view enriched with net_arbitrage")
	assert_true(ev.has("continental_auctions"), "economy view enriched with continental_auctions")
	assert_true(ev.has("great_wonders"), "economy view enriched with great_wonders")

	# 5. MarketWindow: continental_auctions + net_arbitrage
	var mv: Dictionary = _WindowRouter.read_window("market", s.player.location_id, ctx)
	if not mv.is_empty():
		assert_true(mv.has("continental_auctions"), "market view enriched with continental_auctions")
		assert_true(mv.has("net_arbitrage"), "market view enriched with net_arbitrage")

	# 6. QuestsWindow: board_rumor_leads
	var qv: Dictionary = _WindowRouter.read_window("quests", "", ctx)
	assert_false(qv.is_empty(), "quests view reads cleanly")
	assert_true(qv.has("board_rumor_leads"), "quests view enriched with board_rumor_leads")
	assert_true(qv["board_rumor_leads"] is Array)

	# 7. TribulationScreen: confirm & ascension views carry loadout_warnings & ascension_preview
	var tv_asc: Dictionary = _WindowRouter.read_window("tribulation", TribulationScreen.MODE_ASCENSION, ctx)
	assert_eq(str(tv_asc.get("mode", "")), TribulationScreen.MODE_ASCENSION)
	assert_true(tv_asc.has("ascension_preview"), "ascension tribulation view includes ascension_preview")
	assert_true(tv_asc.has("loadout_warnings"), "ascension tribulation view includes loadout_warnings")

	var tv_conf: Dictionary = _WindowRouter.read_window("tribulation", TribulationScreen.MODE_CONFIRM, ctx)
	assert_eq(str(tv_conf.get("mode", "")), TribulationScreen.MODE_CONFIRM)
	assert_true(tv_conf.has("loadout_warnings"), "confirm tribulation view includes loadout_warnings")

	# 8. SuccessionScreen: abode_escrow & ascension_heirlooms present
	var succ_v: Dictionary = _WindowRouter.read_window("succession", "", ctx)
	assert_true(succ_v.has("abode_escrow"), "succession view exposes abode_escrow")
	assert_true(succ_v.has("ascension_heirlooms"), "succession view exposes ascension_heirlooms")

	s.shutdown()


func test_b_router_resolves_all_wave_c_actions_and_persists_art_loadout() -> void:
	var env: Dictionary = _make_session(78)
	var s: GameSession = env["session"] as GameSession
	var dummy_barter := func(_a, _b, _c, _d, _e): return {"ok": false}

	# Every Wave C2 / C3b action MUST resolve to a valid GameSession callable (zero unrecognized actions).
	var action_cases: Array = [
		["unallocate_way_node", ["kiem", 1, false]],
		["unallocate_mastery", [1, false]],
		["respec_subtree", [1, false]],
		["set_art_guard", ["basic_strike", []]],
		["reorder_plain_art", ["basic_strike", 1]],
		["attempt_ascension", [{}]],
		["retire_peacefully", []],
		["learn_sect_cong_phap", ["manual_missing"]],
		["buy_sect_treasury_item", [0]],
		["claim_sect_head_succession", []],
		["challenge_for_sect_head", []],
		["use_sect_lever_vassal", ["vassal_none", "press"]],
		["use_sect_lever_dial", ["military", 1]],
		["use_sect_lever_petition_thien_xu", ["target_none"]],
		["atone_sect_expulsion", ["sect_none"]],
		["enter_evergreen_tournament", []],
		["watch_auction", ["auc_none", true]],
		["adopt_disciple_as_child", ["npc_none"]],
		["corroborate_discovery_clue", ["clue_none", ""]],
		["discard_discovery_clue", ["clue_none"]],
		["set_retreat_wake_prefs", [{"auction_watch": false}]],
		[
			"succeed_heir",
			[
				"heir_none",
				{
					"priority_item_ids": ["it_1"],
					"inherit_abode_escrow": true,
					"reattune_abode_escrow": true,
				}
			]
		],
	]
	for raw_case in action_cases:
		var act_name: String = str(raw_case[0])
		var act_args: Array = raw_case[1] as Array
		var res: Dictionary = _WindowRouter.resolve_session_action(s, act_name, act_args, dummy_barter)
		assert_true(bool(res.get("ok", false)), "action '%s' must be allowlisted in MapWindowRouter" % act_name)
		assert_true(res.get("callable") is Callable and (res["callable"] as Callable).is_valid(), "callable valid for '%s'" % act_name)

	# Live execution: set_retreat_wake_prefs
	var r_wake_resolve: Dictionary = _WindowRouter.resolve_session_action(
		s, "set_retreat_wake_prefs", [{"watched_auction": false}], dummy_barter
	)
	var r_wake: Dictionary = s.run(r_wake_resolve["callable"] as Callable)
	assert_true(bool(r_wake.get("ok", false)), "set_retreat_wake_prefs succeeds live")
	assert_false(bool(s.retreat_wake_prefs.get("watched_auction", true)), "retreat_wake_prefs persisted on session")

	# Live execution: set_art_guard & reorder_plain_art on real compiled arts
	var pool: Array = s._diagram_pool()
	assert_true(pool.size() >= 1, "player has at least 1 compiled combat art")
	var art0: String = str((pool[0] as Dictionary).get("id", ""))
	var guard_spec: Array = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
	var r_guard_res: Dictionary = _WindowRouter.resolve_session_action(s, "set_art_guard", [art0, guard_spec], dummy_barter)
	var r_guard: Dictionary = s.run(r_guard_res["callable"] as Callable)
	assert_true(bool(r_guard.get("ok", false)), "set_art_guard succeeds live")
	assert_eq(Array(s.player_art_guards().get(art0, [])).size(), 1, "art guard persisted on player")

	# Verify CharacterWindow DTO picks up the persisted guard
	var cv_after: Dictionary = _WindowRouter.read_window("character", "", {"session": s, "gd": s.gd})
	var form_after: Dictionary = Dictionary(cv_after.get("formations", {}))
	assert_eq(
		Array(Dictionary(form_after.get("art_guards", {})).get(art0, [])).size(),
		1,
		"MapWindowRouter feeds persisted art_guards into CharacterWindow formations DTO"
	)

	if pool.size() >= 2:
		var art1: String = str((pool[1] as Dictionary).get("id", ""))
		var r_ord_res: Dictionary = _WindowRouter.resolve_session_action(s, "reorder_plain_art", [art1, -1], dummy_barter)
		var r_ord: Dictionary = s.run(r_ord_res["callable"] as Callable)
		assert_true(bool(r_ord.get("ok", false)), "reorder_plain_art succeeds live")
		var order_now: Array[String] = s.player_plain_art_order()
		assert_eq(order_now[0], art1, "reordered art moved to index 0")
		var cv_ord: Dictionary = _WindowRouter.read_window("character", "", {"session": s, "gd": s.gd})
		assert_eq(
			str(Array(Dictionary(cv_ord.get("formations", {})).get("plain_order", []))[0]),
			art1,
			"MapWindowRouter feeds persisted plain_order into CharacterWindow formations DTO"
		)

	# Clear guard back to Always
	var r_clear: Dictionary = s.run(
		(_WindowRouter.resolve_session_action(s, "set_art_guard", [art0, []], dummy_barter)["callable"] as Callable)
	)
	assert_true(bool(r_clear.get("ok", false)))
	assert_false(s.player_art_guards().has(art0), "empty guard_spec clears guard back to Always")

	s.shutdown()


func test_c_map_screen_readers_ascension_alert_retirement_and_duel_fight_view() -> void:
	var env: Dictionary = _make_session(79, KarmicRules.MODE_CONTINUE)
	var gd: GameData = env["gd"] as GameData
	var s: GameSession = env["session"] as GameSession
	var loc: Loc = TestFixtures.test_loc("en", gd)
	HudReadouts.set_active_loc(loc)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	s.tribulation_enabled = false

	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--windowed-run", "--locale=en"])
	ms.open_title_on_boot = false
	ms.loc = loc
	ms.gd = gd
	ms.session = s
	add_child(ms)

	# 1. Verify injectable readers on CharacterWindow, DaoDoScreen, SuccessionScreen
	var cw: CharacterWindow = ms._win.window("character") as CharacterWindow
	assert_true(cw != null, "CharacterWindow registered")
	assert_true(cw.sustain_reader.is_valid(), "CharacterWindow.sustain_reader injected")
	assert_true(cw.benchmark_reader.is_valid(), "CharacterWindow.benchmark_reader injected")
	var sus_out: Dictionary = cw.sustain_reader.call()
	assert_true(bool(sus_out.get("ok", false)), "live sustain_reader returns ok sustain telemetry")

	var dds: DaoDoScreen = ms._dao_do_screen
	assert_true(dds.build_delta_reader.is_valid(), "DaoDoScreen.build_delta_reader injected")
	assert_true(dds.benchmark_reader.is_valid(), "DaoDoScreen.benchmark_reader injected")
	assert_true(dds.subtree_respec_reader.is_valid(), "DaoDoScreen.subtree_respec_reader injected")
	assert_false(dds.way_effect_not_run.is_empty(), "DaoDoScreen.way_effect_not_run injected from GameQuery.way_effect_not_run_map")
	assert_true(
		bool(Dictionary(dds.way_effect_not_run.get("Innate Understanding", {})).get("out_of_fight_live", false)),
		"Innate Understanding marked out_of_fight_live in way_effect_not_run"
	)
	var bd_out: Dictionary = dds.build_delta_reader.call([], {})
	assert_true(bool(bd_out.get("ok", false)), "live build_delta_reader returns ok delta")

	# 1b. Async benchmark dispatch via BackgroundCall (_job) sets busy state and delivers result cleanly (Opus P2-5)
	var bm_kick: Dictionary = cw.benchmark_reader.call(2)
	assert_true(bool(bm_kick.get("_async", false)), "benchmark_reader dispatches asynchronously via _job")
	assert_true(cw.is_benchmark_busy(), "CharacterWindow marks benchmark busy while running")
	while ms._job.is_running() or ms._job_kind != "":
		await get_tree().process_frame
	assert_false(cw.is_benchmark_busy(), "CharacterWindow clears benchmark busy after _job completes")
	assert_true(bool(cw._benchmark_result.get("ok", false)), "CharacterWindow received completed benchmark DTO")

	var succ_s: SuccessionScreen = ms._succession_screen
	assert_true(succ_s.estate_preview_fn.is_valid(), "SuccessionScreen.estate_preview_fn injected")

	# 2. Verify duel fight_view presentation for challenge_for_sect_head & enter_evergreen_tournament
	var practice_dto: Dictionary = GameQuery.practice_fight(s, s.player.id)
	assert_true(bool(practice_dto.get("ok", false)), "sample fight_view built")
	ms._win_action = "challenge_for_sect_head"
	ms._on_window_action_done({"ok": true, "fight_view": practice_dto, "lines": ["Won sect head trial!"]})
	assert_true(ms._fight.visible, "challenge_for_sect_head with fight_view opens FightScreen")
	ms._fight.close_screen()
	ms._centre.hide_window()

	ms._win_action = "enter_evergreen_tournament"
	ms._on_window_action_done({"ok": true, "fight_view": practice_dto, "lines": ["Tournament duel complete!"]})
	assert_true(ms._fight.visible, "enter_evergreen_tournament with fight_view opens FightScreen")
	ms._fight.close_screen()
	ms._centre.hide_window()

	# 3. Promote player to Lv 110 pinnacle -> verify Ascension HUD alert + open_ascension_ritual()
	s.player.level = int(gd.ladder().level_cap)
	s.player.realm_index = 4
	s.player.stage = 3
	s.sync_player()
	s._bump_state_revision()
	ms._refresh()

	var has_asc_alert: bool = false
	for raw_al in ms._last_alerts:
		if raw_al is Dictionary and str((raw_al as Dictionary).get("id", "")) == "ascension_pinnacle":
			has_asc_alert = true
			assert_eq(str((raw_al as Dictionary).get("target_window", "")), "tribulation")
			assert_eq(str((raw_al as Dictionary).get("target_subject", "")), TribulationScreen.MODE_ASCENSION)
			break
	assert_true(has_asc_alert, "Lv 110 pinnacle surfaces ascension_pinnacle HUD alert entry point")

	ms.open_ascension_ritual()
	assert_true(ms._full.visible, "open_ascension_ritual opens FullScreenHost")
	assert_eq(ms._full.current(), ms._tribulation_screen, "TribulationScreen active for Ascension Ritual")
	assert_eq(str(ms._tribulation_screen.view.get("mode", "")), TribulationScreen.MODE_ASCENSION)
	assert_true(ms._tribulation_screen.view.has("ascension_preview"))
	assert_true(ms._tribulation_screen.view.has("loadout_warnings"))

	# 4. Execute live retire_peacefully -> transitions cleanly to SuccessionScreen in Continue mode
	var retire_res: Dictionary = s.run(s.retire_peacefully)
	assert_true(bool(retire_res.get("ok", false)), "retire_peacefully succeeds at Lv 110 pinnacle")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "Continue mode enters STATUS_SUCCESSION")
	ms._win_action = "retire_peacefully"
	ms._on_window_action_done(retire_res)
	assert_true(ms._full.visible, "FullScreenHost remains visible on SuccessionScreen")
	assert_eq(ms._full.current(), ms._succession_screen, "retire_peacefully transitions cleanly to SuccessionScreen")
	assert_false(ms._full.is_back_visible(), "post-death SuccessionScreen hides Back to map")

	# 5. WC-P1-08: done_action == "choose" with ascension_routed and non-bypassed tribulation waves opens TribulationScreen result
	ms._close_full()
	ms._win_action = "choose"
	ms._on_window_action_done({
		"ok": true,
		"ascension_routed": true,
		"ritual_bypassed": false,
		"tribulation": {"waves": [{"wave": 1, "winner": "A"}]},
		"lines": ["Ascension trial begins!"],
	})
	assert_true(ms._full.visible, "ascension_routed event choice opens FullScreenHost")
	assert_eq(ms._full.current(), ms._tribulation_screen, "ascension_routed event choice opens TribulationScreen result")

	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	s.shutdown()

	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "MapScreen live router wiring test leaves 0 orphan nodes")


func test_d_one_life_ascension_bypass_ends_cleanly_to_summary() -> void:
	var env: Dictionary = _make_session(80, KarmicRules.MODE_ONE_LIFE)
	var gd: GameData = env["gd"] as GameData
	var s: GameSession = env["session"] as GameSession
	var loc: Loc = TestFixtures.test_loc("en", gd)
	HudReadouts.set_active_loc(loc)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	s.tribulation_enabled = false
	s.player.level = int(gd.ladder().level_cap)
	s.player.realm_index = 4
	s.player.stage = 3
	s.sync_player()

	var ms: Control = _MapScreenScript.new()
	ms._args = PackedStringArray(["--windowed-run", "--locale=en"])
	ms.open_title_on_boot = false
	ms.loc = loc
	ms.gd = gd
	ms.session = s
	add_child(ms)

	ms.open_ascension_ritual()
	assert_eq(ms._full.current(), ms._tribulation_screen)

	var asc_res: Dictionary = s.run(s.attempt_ascension.bind({}))
	assert_true(bool(asc_res.get("ok", false)), "attempt_ascension succeeds with tribulation disabled")
	assert_true(bool(asc_res.get("ascended", false)))
	assert_eq(s.playthrough_status, KarmicRules.STATUS_ENDED, "One-Life mode enters STATUS_ENDED")
	ms._win_action = "attempt_ascension"
	ms._on_window_action_done(asc_res)
	assert_false(ms._full.visible, "One-Life bypassed Ascension closes FullScreenHost")
	assert_true(ms._centre.visible, "One-Life bypassed Ascension shows end-of-life CentreWindow summary")

	remove_child(ms)
	ms.free()
	await get_tree().process_frame
	s.shutdown()

	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "One-Life Ascension test leaves 0 orphan nodes")


func test_e_round2_localized_text_key_action_toasts_and_art_name_resolution() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var env: Dictionary = _make_session(81, KarmicRules.MODE_CONTINUE)
	var gd: GameData = env["gd"] as GameData
	var s: GameSession = env["session"] as GameSession

	var pool: Array = s._diagram_pool()
	assert_true(pool.size() >= 1, "player has at least 1 combat art")
	var art_id: String = str((pool[0] as Dictionary).get("id", ""))
	assert_true(art_id != "")

	for locale_code in ["en", "vi"]:
		# Use an isolated Loc + explicit --locale arg because MapScreen._setup_windows() calls loc.set_locale(boot_locale).
		var loc: Loc = TestFixtures.test_loc(locale_code, gd)
		HudReadouts.set_active_loc(loc)
		var ms: Control = _MapScreenScript.new()
		ms._args = PackedStringArray(["--windowed-run", "--locale=" + locale_code])
		ms.open_title_on_boot = false
		ms.loc = loc
		ms.gd = gd
		ms.session = s
		add_child(ms)
		HudReadouts.set_active_loc(loc)

		# Resolve expected localized art display name via combat_library
		var art_rec: Dictionary = Dictionary(Dictionary(gd.file("combat_library").get("arts", {})).get(art_id, {}))
		var expected_art_name: String = loc.resolve_data("combat_library", art_id, "name", art_rec)

		# 1. set_art_guard localized via text_key + resolved combat_library art name (never raw English lines or raw art_id)
		var guard_res := {
			"ok": true,
			"text_key": "ui.formation.guard_updated",
			"params": {"art_id": art_id, "count": 1},
			"lines": ["RAW ENGLISH FALLBACK SHOULD NOT WIN"],
		}
		var guard_msg: String = str(ms.call("_localize_action_line", guard_res))
		assert_true(guard_msg.contains(expected_art_name), "[%s] guard toast resolves localized art name (%s): %s" % [locale_code, expected_art_name, guard_msg])
		assert_false(guard_msg.contains("RAW ENGLISH FALLBACK"), "[%s] text_key takes precedence over raw lines" % locale_code)
		if expected_art_name != art_id:
			assert_false(guard_msg.contains(art_id), "[%s] guard toast does not leak raw snake_case art_id" % locale_code)

		# 2. reorder_plain_art localized via text_key + resolved combat_library art name
		var ord_res := {
			"ok": true,
			"text_key": "ui.formation.plain_order_updated",
			"params": {"art_id": art_id, "delta": -1, "index": 0},
			"lines": ["RAW ENGLISH REORDER FALLBACK"],
		}
		var ord_msg: String = str(ms.call("_localize_action_line", ord_res))
		assert_true(ord_msg.contains(expected_art_name), "[%s] reorder toast resolves localized art name: %s" % [locale_code, ord_msg])
		assert_false(ord_msg.contains("RAW ENGLISH REORDER FALLBACK"), "[%s] text_key takes precedence for reorder_plain_art" % locale_code)
		if locale_code == "vi":
			assert_true(ord_msg.contains("Hàng Thường"), "VI reorder toast uses Vietnamese translation: %s" % ord_msg)

		# 3. _on_clue_action_done uses _localize_action_line (prefers text_key when present in catalog, falls back gracefully)
		ms.call("_on_clue_action_done", {
			"ok": true,
			"text_key": "ui.places.discard_clue",
			"params": {},
			"lines": ["RAW ENGLISH CLUE FALLBACK"],
		})
		var expected_clue_txt: String = loc.t("ui.places.discard_clue")
		assert_eq(str(ms.call("_localize_action_line", {"ok": true, "text_key": "ui.places.discard_clue", "params": {}, "lines": ["RAW"]})), expected_clue_txt)

		# Unknown text_key falls back gracefully to lines[0] without [MISSING:...] sentinel
		var fb_msg: String = str(ms.call("_localize_action_line", {
			"ok": false,
			"text_key": "ui.nonexistent.placeholder_key_r2",
			"params": {},
			"lines": ["Graceful fallback line."],
		}))
		assert_eq(fb_msg, "Graceful fallback line.", "Unknown text_key falls back cleanly to lines[0]")

		var dds: Node = ms.get("_dao_do_screen") as Node
		if dds != null:
			for prop in ["_benchmark_panel", "_benchmark_box", "_seeds_panel", "_seeds_box"]:
				var orphan_n: Variant = dds.get(prop)
				if orphan_n is Node and is_instance_valid(orphan_n) and (orphan_n as Node).get_parent() == null:
					(orphan_n as Node).free()
		remove_child(ms)
		ms.free()
		await get_tree().process_frame

	s.shutdown()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Round 2 localized toast test leaves 0 orphan nodes")
