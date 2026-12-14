extends DaoTestSuite
## Wave 1 Lane W1-F verification for 2026-12-14 Gameplay & Game Feel Polish Campaign:
## - AudioCueRouter: 139/139 MapWindowRouter actions + 8 Wave-2 actions, Alchemy fail/crit branch,
##   equip/unequip & learn/formation_build cue fixes, seal_phu_bao pitch escalation & payoff,
##   seclusion pause/complete and minor_stage_up helpers.
## - NonCombatVfxFx: 4 milestone burst helpers with reduced_motion & 0-orphan cleanup.
## - ToastStack: 0.25s staggered deferred-flush trickle (no 0.0s eviction), warning severity
##   styling & 4.5s lifetime, and 2-line quiet-season summary support.
## - TurnController: structured line_meta / events quiet-season detection across non-English locales.
## - GameMenu & PlayerSettings: tong_mon default origin (tan_tu 1 click away), fight_auto_pace
##   persistence alongside fight_speed, and lives_completed onboarding hint defaults.


static func _find_node(root: Node, target_name: String) -> Node:
	if root.name == target_name:
		return root
	for ch in root.get_children():
		var hit: Node = _find_node(ch, target_name)
		if hit != null:
			return hit
	return null


static func _extract_router_actions() -> Array[String]:
	var src: String = FileAccess.get_file_as_string("res://src/ui/greybox/map_window_router.gd")
	var out: Array[String] = []
	var seen: Dictionary = {}
	var const_re := RegEx.new()
	const_re.compile("const _ACT_[A-Z0-9_]+ := \\[([\\s\\S]*?)\\]")
	var str_re := RegEx.new()
	str_re.compile("\"([^\"]+)\"")
	for m in const_re.search_all(src):
		for sm in str_re.search_all(m.get_string(1)):
			var act: String = sm.get_string(1)
			if not seen.has(act):
				seen[act] = true
				out.append(act)
	var match_idx: int = src.find("\tmatch action:")
	var end_idx: int = src.find("\t\t_:", match_idx)
	if match_idx >= 0 and end_idx > match_idx:
		for line in src.substr(match_idx, end_idx - match_idx).split("\n"):
			if line.begins_with("\t\t\""):
				for sm in str_re.search_all(line):
					var act: String = sm.get_string(1)
					if not seen.has(act):
						seen[act] = true
						out.append(act)
	out.sort()
	return out


func test_audio_cue_router_covers_all_139_window_router_and_wave2_actions_with_valid_cues() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config") as Dictionary
	var sfx_cues: Dictionary = (cfg.get("sfx", {}) as Dictionary).get("cues", {}) as Dictionary
	var ui_cues: Dictionary = (cfg.get("ui", {}) as Dictionary).get("cues", {}) as Dictionary

	var router_actions: Array[String] = _extract_router_actions()
	assert_true(
		router_actions.size() >= 150,
		"MapWindowRouter exposes dynamically extracted allowlisted session actions (got %d)" % router_actions.size()
	)

	var silent_actions: Array[String] = []
	var invalid_cues: Array[String] = []
	for act in router_actions:
		var payload: Dictionary = {"ok": true}
		if act == "auction_pass":
			payload["player_won"] = true
		var cues: Array[String] = AudioCueRouter.resolve_action_cues(act, payload)
		if cues.is_empty():
			silent_actions.append(act)
		for cid in cues:
			if not sfx_cues.has(cid) and not ui_cues.has(cid):
				invalid_cues.append("%s->%s" % [act, cid])

	assert_true(silent_actions.is_empty(), "Every MapWindowRouter action resolves a cue; silent: %s" % [silent_actions])
	assert_true(invalid_cues.is_empty(), "Every resolved cue exists in audio_config.json; invalid: %s" % [invalid_cues])

	var wave2_3_actions: Array[String] = [
		"meditate_heart_demon",
		"co_reside_dao_lu",
		"set_wonder_priority",
		"fence_shadow_item",
		"buy_shadow_lot",
		"track_set_rumor",
		"harvest_and_replant",
		"reattune_masterwork_art",
		"allocate_dao_do_plan",
		"attempt_breakthrough",
		"auction_jump_bid",
		"auction_proxy_bid",
		"call_sworn_sibling_help",
		"dispatch_disciple_errand",
		"feed_beast_core",
		"glimpse_dao_way",
		"pin_sovereign_priority",
		"reroll_dao_way",
		"scavenge_ruin",
		"use_sovereign_treasury_copay",
		"way_reroll_glimpse",
	]
	for w2 in wave2_3_actions:
		var cues: Array[String] = AudioCueRouter.resolve_action_cues(w2, {"ok": true})
		assert_false(cues.is_empty(), "Wave-2/3 action '%s' resolves a non-empty cue" % w2)
		for cid in cues:
			assert_true(
				sfx_cues.has(cid) or ui_cues.has(cid),
				"Wave-2/3 cue '%s' for '%s' exists in audio_config.json" % [cid, w2]
			)


func test_audio_cue_router_alchemy_outcomes_mismatched_fixes_sealing_pitch_and_helpers() -> void:
	# 1. Dedicated Alchemy outcome branch (Opus P2-1)
	assert_eq(
		AudioCueRouter.resolve_action_cues("craft", {"ok": true, "success": false}),
		["sfx_refine_crack_fail"],
		"failed alchemy brew plays crack_fail and NEVER craft_pill"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("craft", {"ok": true, "success": true, "crit": false}),
		["craft_pill"],
		"normal alchemy success plays craft_pill"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("craft", {"ok": true, "success": true, "crit": true, "quality": 4}),
		["craft_pill", "achievement_unlock"],
		"alchemy crit layers achievement_unlock over craft_pill"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("craft", {"ok": true}),
		["craft_pill"],
		"legacy craft payload without explicit success defaults to craft_pill"
	)

	# 2. Mismatched cue fixes (Opus P2-2)
	assert_eq(AudioCueRouter.resolve_action_cues("equip", {"ok": true}), ["tab_switch"], "equip uses crisp UI cue")
	assert_eq(AudioCueRouter.resolve_action_cues("unequip", {"ok": true}), ["tab_switch"], "unequip uses crisp UI cue")
	for learn_act in ["learn", "learn_blueprint", "learn_sect_diagram", "learn_sect_cong_phap", "formation_build"]:
		assert_eq(
			AudioCueRouter.resolve_action_cues(learn_act, {"ok": true}),
			["sfx_way_unlock_guqin"],
			"scroll/formation action '%s' routes to sfx_way_unlock_guqin" % learn_act
		)

	# 3. seal_phu_bao pitch escalation & completion payoff (P2-4)
	var p0: float = AudioCueRouter.resolve_seal_step_pitch({"elapsed_seasons": 0, "planned_seasons": 3})
	var p1: float = AudioCueRouter.resolve_seal_step_pitch({"elapsed_seasons": 1, "planned_seasons": 3})
	var p2: float = AudioCueRouter.resolve_seal_step_pitch({"elapsed_seasons": 2, "planned_seasons": 3})
	var p3: float = AudioCueRouter.resolve_seal_step_pitch({"elapsed_seasons": 3, "planned_seasons": 3})
	assert_true(p0 < p1 and p1 < p2 and p2 < p3, "seal_phu_bao pitch escalates monotonically across steps")
	assert_near(p0, 0.96, 0.005, "seal step 0 starts at 0.96 pitch")
	assert_near(p3, 1.12, 0.005, "seal final step reaches 1.12 pitch")
	assert_eq(
		AudioCueRouter.resolve_action_cues("multi_step", {"ok": true, "done": true, "success": true}),
		["craft_talisman"],
		"completed seal_phu_bao success resolves craft_talisman payoff"
	)
	assert_eq(
		AudioCueRouter.resolve_action_cues("multi_step", {"ok": true, "done": true, "success": false}),
		["sfx_refine_crack_fail"],
		"ruptured seal_phu_bao failure resolves sfx_refine_crack_fail"
	)

	# 4. Event cue & live playback helpers for seclusion pause/complete + minor_stage_up + UI cue dispatch
	assert_eq(
		AudioCueRouter.resolve_event_cues([{"kind": "minor_stage_up", "stages": 1}]),
		["sfx_daodo_notable_unlock"],
		"minor_stage_up event resolves sfx_daodo_notable_unlock"
	)
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("audio_config") as Dictionary
	var cat := AudioCatalog.new(cfg)
	var router: AudioCueRouter = auto_free(AudioCueRouter.new())
	add_child(router)
	router.set_rng_seed(777)
	router.setup(cat, cfg)

	var sfx_played: Array[String] = []
	var ui_played: Array[String] = []
	router.sfx_cue_played.connect(func(cid: String): sfx_played.append(cid))
	router.ui_cue_played.connect(func(cid: String): ui_played.append(cid))

	router.on_action_result("equip", {"ok": true})
	var equip_pitch: float = router.last_played_pitch_scale()
	router.on_action_result("unequip", {"ok": true})
	var unequip_pitch: float = router.last_played_pitch_scale()
	assert_eq(ui_played, ["tab_switch", "tab_switch"], "equip/unequip dispatch via UI cue pool")
	assert_true(equip_pitch > unequip_pitch, "equip pitch is crisper/higher than unequip pitch")

	assert_true(router.play_seclusion_pause(), "play_seclusion_pause plays alert_warn")
	assert_true(router.play_seclusion_complete(), "play_seclusion_complete plays turn_settle")
	assert_true(router.play_minor_stage_up(), "play_minor_stage_up plays sfx_daodo_notable_unlock")
	assert_eq(ui_played[-1], "alert_warn", "seclusion pause emitted alert_warn on UI bus")
	assert_eq(sfx_played, ["turn_settle", "sfx_daodo_notable_unlock"], "seclusion complete & minor_stage_up emitted SFX")
	remove_child(router)


func test_non_combat_vfx_new_milestone_helpers_reduced_motion_and_zero_orphans() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var host := Control.new()
	host.size = Vector2(640, 480)
	add_child(host)

	var specs: Array = [
		["minor_stage_up", "milestone_minor_stage_up", Callable(NonCombatVfxFx, "play_minor_stage_up_burst")],
		[
			"sect_head_accession",
			"milestone_sect_head_accession",
			Callable(NonCombatVfxFx, "play_sect_head_accession_burst")
		],
		["formal_adoption", "milestone_formal_adoption", Callable(NonCombatVfxFx, "play_formal_adoption_burst")],
		["subtree_respec", "milestone_subtree_respec", Callable(NonCombatVfxFx, "play_subtree_respec_burst")],
	]
	for spec in specs:
		var label: String = str(spec[0])
		var expected_kind: String = str(spec[1])
		var fn: Callable = spec[2] as Callable

		var normal_vfx: Control = fn.call(host, false)
		assert_true(normal_vfx != null, "%s normal burst created" % label)
		assert_eq(normal_vfx.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s ignores mouse input" % label)
		assert_eq(str(normal_vfx.get_meta(NonCombatVfxFx.META_VFX_KIND, "")), expected_kind, "%s kind meta" % label)
		assert_false(bool(normal_vfx.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, true)), "%s reduced_motion=false" % label)

		var rm_vfx: Control = fn.call(host, true)
		assert_true(rm_vfx != null, "%s reduced_motion burst created" % label)
		assert_true(bool(rm_vfx.get_meta(NonCombatVfxFx.META_REDUCED_MOTION, false)), "%s reduced_motion=true" % label)
		assert_true(
			rm_vfx.get_node_or_null("FlipbookBurst") == null,
			"%s skips flipbook strobe under reduced_motion" % label
		)

	NonCombatVfxFx.cleanup_vfx_in(host)
	assert_eq(host.get_child_count(), 0, "cleanup_vfx_in removes every milestone burst cleanly")
	remove_child(host)
	host.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes after NonCombatVfxFx milestone tests")


func test_toast_stack_staggered_deferred_trickle_warning_styling_and_two_line_summary() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var stack := ToastStack.new()
	add_child(stack)

	# 1. 5 deferred post-fight toasts trickle staggered by 0.25s without 0.0s eviction
	stack.set_deferred_mode(true)
	for i in range(1, 6):
		stack.push_achievement({"id": "post_%d" % i, "name": "Post Fight %d" % i, "desc": "Desc %d" % i})
	assert_eq(stack.deferred_count(), 5, "all 5 deferred toasts queued")
	assert_eq(stack.visible_count(), 0, "0 visible while deferred")

	stack.set_deferred_mode(false)
	assert_eq(stack.visible_count(), 1, "first overflow toast appears immediately on resume")
	assert_eq(stack.deferred_count(), 4, "4 remaining toasts wait in trickle queue (zero 0.0s eviction)")

	stack.tick(0.10)
	assert_eq(stack.visible_count(), 1, "no second toast before 0.25s trickle interval")
	stack.tick(0.15)
	assert_eq(stack.visible_count(), 2, "second toast trickles in at 0.25s")
	stack.tick(0.25)
	assert_eq(stack.visible_count(), 3, "third toast trickles in at 0.50s (caps at MAX_TOASTS=3)")
	assert_eq(stack.deferred_count(), 2, "4th and 5th toasts wait cleanly while 3 slots are full")

	# Advance until toast #1 expires (elapsed >= 3.0s -> total 3.05s from start; currently at 0.50s)
	stack.tick(2.55)
	assert_eq(stack.visible_count(), 3, "toast #4 fills the slot opened when toast #1 expired")
	assert_eq(stack.deferred_count(), 1, "toast #5 still waiting in queue")
	var mid_ids: Array[String] = []
	for r in stack.visible_records():
		mid_ids.append(str(Dictionary(r.get("params", {})).get("id", "")))
	assert_true(mid_ids.has("post_4"), "toast #4 now visible")

	# 0.25s later toast #2 expires -> toast #5 appears
	stack.tick(0.25)
	assert_eq(stack.deferred_count(), 0, "toast #5 drained from queue cleanly")
	var late_ids: Array[String] = []
	for r in stack.visible_records():
		late_ids.append(str(Dictionary(r.get("params", {})).get("id", "")))
	assert_true(late_ids.has("post_5"), "toast #5 now visible")

	# 2. Warning toast styling (cinnabar/amber border + "Warning" eyebrow + 4.5s lifetime)
	stack.clear_all()
	stack.push_toast({"kind": "warning", "text": "Heart Demon rising during retreat!"})
	stack.push_toast({"text": "Routine notice."})
	assert_eq(stack.visible_count(), 2, "warning + notice visible")
	var warn_card: PanelContainer = stack.get_child(1) as PanelContainer
	var warn_eyebrow: Label = _find_node(warn_card, "ToastEyebrow") as Label
	assert_true(warn_eyebrow != null, "warning card has ToastEyebrow")
	assert_eq(warn_eyebrow.text, "Warning", "warning eyebrow falls back cleanly to 'Warning' without [MISSING:]")
	var warn_sb: StyleBoxFlat = warn_card.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_eq(warn_sb.border_color, ToastStack.COLOR_WARNING_BORDER, "warning border uses cinnabar/amber accent")

	stack.tick(3.2)
	assert_eq(stack.visible_count(), 1, "3.0s notice expired while 4.5s warning stays visible")
	stack.tick(1.4)
	assert_eq(stack.visible_count(), 0, "4.5s warning dismissed cleanly at 4.6s")

	# 3. Clean 2-line quiet-season summary toast
	stack.push_quiet_season_summary(["Cultivated +120 Tu Vi", "Spirit Herb matured in Plot 1"])
	assert_eq(stack.visible_count(), 1, "2-line quiet-season toast visible")
	var q_card: PanelContainer = stack.get_child(0) as PanelContainer
	assert_true(_find_node(q_card, "ToastMessage") != null, "headline line rendered")
	assert_true(_find_node(q_card, "ToastDesc") != null, "second summary line rendered without dropping")

	stack.clear_all()
	remove_child(stack)
	stack.free()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	assert_eq(orphans_after - orphans_before, 0, "Zero orphan nodes after ToastStack tests")


func test_turn_controller_structured_quiet_season_detection_non_english_safe() -> void:
	# Routine non-English turn with plain line_meta -> quiet == true
	var quiet_vi := {
		"ok": true,
		"lines": ["Tu luyện bình an, tăng 120 Tu Vi."],
		"line_meta": [{"kind": "plain"}],
		"events": [],
	}
	assert_true(
		TurnController.is_quiet_season_result(quiet_vi, false, false),
		"Plain non-English routine turn classified as quiet"
	)

	# Every structured line_meta kind MUST classify as NOT quiet even with pure Chinese/Vietnamese text
	for mk in ["warning", "wound", "lifespan", "breakthrough", "minor_stage_up", "death"]:
		var res_meta := {
			"ok": true,
			"lines": ["修炼期间发生异变"],
			"line_meta": [{"kind": mk}],
			"events": [],
		}
		assert_false(
			TurnController.is_quiet_season_result(res_meta, false, false),
			"Structured line_meta kind '%s' prevents quiet-season classification in non-English locale" % mk
		)

	# Structured minor_stage_up event prevents quiet-season classification
	var res_ev := {
		"ok": true,
		"lines": ["Tu luyện tiến bộ thần tốc"],
		"line_meta": [{"kind": "plain"}],
		"events": [{"kind": "minor_stage_up", "stages": 1, "points": 13}],
	}
	assert_false(
		TurnController.is_quiet_season_result(res_ev, false, false),
		"Structured minor_stage_up event is NOT classified as quiet"
	)

	# Legacy substring safety net still catches un-annotated English lines
	var legacy_warn := {
		"ok": true,
		"lines": ["Warning: Spirit vein depleted."],
		"events": [],
	}
	assert_false(
		TurnController.is_quiet_season_result(legacy_warn, false, false),
		"Legacy substring safety net still detects un-annotated warnings"
	)


func test_onboarding_tong_mon_default_and_player_settings_fight_auto_pace_and_lives_completed() -> void:
	var gd: GameData = game_data()
	var wcfg: Dictionary = gd.file("ui_windows") as Dictionary
	var sdefs: Dictionary = Dictionary(wcfg.get("settings", {}))

	# 1. GameMenu defaults origin to tong_mon, with tan_tu 1 click away
	var m: GameMenu = auto_free(GameMenu.new())
	m.configure(wcfg)
	m.loc = TestFixtures.test_loc("en", gd)
	m.settings = PlayerSettings.new(sdefs, "")
	add_child(m)
	m.show_page("new_game")

	assert_eq(m.selected_origin(), "tong_mon", "New Game pre-selects tong_mon as default origin (Council D6a)")
	var specs: Array = []
	m.new_game_requested.connect(func(spec: Dictionary): specs.append(spec))
	(_find_node(m, "StartNewGame") as Button).pressed.emit()
	assert_eq(specs.size(), 1, "default New Game spec emitted")
	assert_eq(str(specs[0].get("origin", "")), "tong_mon", "default New Game spec emits origin == 'tong_mon'")

	var tan_tu_btn: Button = _find_node(m, "NewOrigin_tan_tu") as Button
	assert_true(tan_tu_btn != null, "tan_tu origin remains 1 click away")
	tan_tu_btn.pressed.emit()
	assert_eq(m.selected_origin(), "tan_tu", "clicking NewOrigin_tan_tu switches origin to tan_tu")
	(_find_node(m, "StartNewGame") as Button).pressed.emit()
	assert_eq(str(specs[1].get("origin", "")), "tan_tu", "tan_tu selection emits origin == 'tan_tu'")
	remove_child(m)

	# 2. PlayerSettings fight_auto_pace persists cleanly alongside fight_speed
	var tmp_dir: String = ProjectSettings.globalize_path(make_tmp_dir("w1f_settings"))
	var cfg_path: String = tmp_dir.path_join("settings.cfg")
	var ps := PlayerSettings.new(sdefs, cfg_path)
	assert_true(ps.keys().has("fight_auto_pace"), "PlayerSettings registers fight_auto_pace alongside fight_speed")
	var default_ap: bool = bool(ps.value("fight_auto_pace"))
	assert_eq(
		default_ap,
		bool(Dictionary(sdefs.get("fight_auto_pace", {"default": true})).get("default", true)),
		"fight_auto_pace reads schema default cleanly"
	)
	assert_near(float(ps.value("fight_speed")), 1.0, 0.001, "fight_speed defaults to 1.0")

	var toggled_ap: bool = not default_ap
	ps.set_value("fight_auto_pace", toggled_ap)
	ps.set_value("fight_speed", 2.0)
	var reloaded := PlayerSettings.new(sdefs, cfg_path)
	assert_eq(bool(reloaded.value("fight_auto_pace")), toggled_ap, "fight_auto_pace persists across reload")
	assert_near(float(reloaded.value("fight_speed")), 2.0, 0.001, "fight_speed persists alongside fight_auto_pace")

	# 3. lives_completed onboarding hint gating
	assert_true(reloaded.hints_enabled(0), "Life 1 (lives_completed == 0) enables onboarding hints by default")
	assert_false(reloaded.hints_enabled(1), "Life 2 (lives_completed == 1) disables onboarding hints by default")
	assert_false(reloaded.hints_enabled(4), "Life 5 (lives_completed == 4) disables onboarding hints by default")
	reloaded.set_new_player_hints(true)
	assert_true(reloaded.hints_enabled(2), "Explicit user override keeps hints enabled on Life 2+")
