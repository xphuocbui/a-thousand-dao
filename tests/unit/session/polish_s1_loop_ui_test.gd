extends DaoTestSuite
## Stage-1 Loop & UI Polish unit tests (`MP-01`, `MP-02`, `MP-03`, `MP-11`, `MP-18`, `MP-32`, plus peer hooks).
## Deterministic: fixed seeds, zero external I/O, zero orphan UI nodes.

const _WindowRouter := preload("res://src/ui/greybox/map_window_router.gd")


func _fresh_session(seed_v: int = 7711, mode: String = KarmicRules.MODE_CONTINUE) -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(
		seed_v,
		{
			"mode": "roll",
			"name": "Lâm Thử",
			"gender": "male",
			"origin": "gia_toc",
			"playthrough_mode": mode,
		}
	)
	s.pending_event = {}
	s.pending_mercy = {}
	return s


func test_mp03_closed_door_multi_begin_step_stop_and_complete() -> void:
	var s := _fresh_session(7712)
	var bres: Dictionary = s.multi_begin("closed_door", {"years": 1})
	assert_true(bool(bres.get("ok", false)), "MP-03: multi_begin('closed_door') succeeds (no unsupported_kind)")
	assert_eq(str(bres.get("code", "")), "", "error code empty")
	assert_eq(str(bres.get("kind", "")), "closed_door", "kind is closed_door")
	assert_eq(int(bres.get("planned_seasons", 0)), 4, "1 year = 4 seasons planned")

	# Step 1 with player Stop latched -> pauses cleanly after season 1.
	s.multi_latch_stop()
	var s1: Dictionary = s.multi_step({})
	assert_true(bool(s1.get("ok", false)), "step 1 ok")
	assert_false(bool(s1.get("done", false)), "not done after 1/4 seasons")
	assert_true(bool(s1.get("paused", false)), "paused on player_stop")
	assert_eq(str(s1.get("stop_reason", "")), "player_stop", "stop_reason == player_stop")
	assert_eq(int(s1.get("elapsed_seasons", 0)), 1, "elapsed 1")

	# Resume and finish remaining 3 seasons (handling any boundary pause deterministically).
	var cont: Dictionary = s.multi_continue()
	assert_true(bool(cont.get("ok", false)), "multi_continue ok")
	var last_step: Dictionary = cont
	var guard: int = 0
	while not bool(last_step.get("done", false)) and guard < 12:
		guard += 1
		if bool(last_step.get("paused", false)):
			s.pending_event = {}
			s.pending_mercy = {}
			s.multi_continue()
		last_step = s.multi_step({})
	assert_true(bool(last_step.get("done", false)), "closed_door finishes cleanly")
	assert_true(int(last_step.get("elapsed_seasons", 0)) >= 4 or bool(s.life_over), "ran all 4 seasons")


func test_mp02_alchemy_field_queries_router_and_brew_telemetry() -> void:
	var s := _fresh_session(7713)
	var abv: Dictionary = GameQuery.abode(s)
	assert_true(abv.has("alchemy_brew_count"), "SJ-06/MP-02: GameQuery.abode() exports alchemy_brew_count")
	assert_true(abv.has("alchemy_brew_completed"), "SJ-06/MP-02: GameQuery.abode() exports alchemy_brew_completed")
	assert_true(abv.has("alchemy_brew_crit"), "SJ-06/MP-02: GameQuery.abode() exports alchemy_brew_crit")
	assert_eq(int(abv.get("alchemy_brew_count", -1)), 0, "starts at 0 brews")

	var av: Dictionary = GameQuery.alchemy_view(s)
	assert_true(int(av.get("total_count", 0)) >= 34, "GameQuery.alchemy_view() exposes all 34 recipes")
	var fp: Dictionary = GameQuery.field_plots(s)
	assert_true(int(fp.get("plot_count", 0)) >= 1, "GameQuery.field_plots() reports active plots")
	assert_true(Array(fp.get("seed_catalog", [])).size() >= 5, "seed catalog includes basic herbs")

	# Router allowlists craft, plant, harvest.
	var noop := Callable()
	assert_true(bool(_WindowRouter.resolve_session_action(s, "craft", ["tu_khi_dan", ""], noop).get("ok", false)), "router allows craft")
	assert_true(bool(_WindowRouter.resolve_session_action(s, "plant", ["ngung_khi_thao"], noop).get("ok", false)), "router allows plant")
	assert_true(bool(_WindowRouter.resolve_session_action(s, "harvest", [-1], noop).get("ok", false)), "router allows harvest")

	# Craft a pill with abundant herbs and guaranteed skill/stones -> brew telemetry increments and pill_brewed emits.
	s.player.linh_thach = 5000
	s.player.skills[Alchemy.SKILL] = {"level": 5, "xp": 0.0}
	for _i in 6:
		var h: Dictionary = s.items.herb("ngung_khi_thao", 50.0)
		h["owner_id"] = s.player.id
		h["plot"] = -1
		s.db.add("items", h)
	var crafted_ok: bool = false
	for _attempt in 5:
		var cres: Dictionary = s.run(s.craft.bind("tu_khi_dan", ""))
		if bool(cres.get("ok", false)) and bool(cres.get("success", false)):
			crafted_ok = true
			var evs: Array = Array(cres.get("events", []))
			var has_brew_ev: bool = evs.any(func(e): return e is Dictionary and str((e as Dictionary).get("kind", "")) == "pill_brewed")
			assert_true(has_brew_ev, "craft() emits pill_brewed event for craft_pill SFX")
			break
		for _j in 4:
			var h2: Dictionary = s.items.herb("ngung_khi_thao", 50.0)
			h2["owner_id"] = s.player.id
			h2["plot"] = -1
			s.db.add("items", h2)
	assert_true(crafted_ok, "pill brew succeeded within 5 tries")
	var abv_after: Dictionary = GameQuery.abode(s)
	assert_true(int(abv_after.get("alchemy_brew_count", 0)) >= 1, "GameQuery.abode() alchemy_brew_count incremented")


func test_mp11_quiet_season_classification_settings_and_cooldown() -> void:
	var gd := game_data()
	var sdefs: Dictionary = Dictionary(gd.file("ui_windows").get("settings", {}))
	assert_true(sdefs.has("quiet_season_mode"), "ui_windows.json defines quiet_season_mode")
	var ps := PlayerSettings.new(sdefs, "")
	assert_eq(str(ps.value("quiet_season_mode")), "toast", "default quiet_season_mode is toast")
	ps.set_value("quiet_season_mode", "modal")
	assert_eq(str(ps.value("quiet_season_mode")), "modal", "quiet_season_mode toggles to modal")
	ps.set_value("quiet_season_mode", "invalid")
	assert_eq(str(ps.value("quiet_season_mode")), "toast", "invalid quiet_season_mode clamps back to toast")

	var tc := TurnController.new(null)
	tc.arm_cooldown()
	assert_near(tc.end_turn_cooldown_left, 0.25, 0.001, "MP-11 default cooldown trimmed to 0.25 s")

	var quiet_res := {"ok": true, "bottleneck": false, "lines": ["Tu luyện 1 season(s): +24 tu vi."], "events": []}
	assert_true(TurnController.is_quiet_season_result(quiet_res, false, false, "", 0), "routine cultivate is quiet")
	assert_false(TurnController.is_quiet_season_result(quiet_res, true, false, "", 0), "pending blocker is notable")
	assert_false(TurnController.is_quiet_season_result(quiet_res, false, true, "", 0), "GP event is notable")
	assert_false(TurnController.is_quiet_season_result(quiet_res, false, false, "Arrived", 0), "fallback note is notable")
	assert_false(TurnController.is_quiet_season_result(quiet_res, false, false, "", 1), "earned achievement is notable")
	var bn_res := {"ok": true, "bottleneck": true, "lines": ["Bình cảnh!"], "events": []}
	assert_false(TurnController.is_quiet_season_result(bn_res, false, false, "", 0), "bottleneck turn is notable")


func test_mp18_world_actions_router_blink_abode_preview_and_context_icons() -> void:
	var s := _fresh_session(7714)
	var noop := Callable()
	for spec in [
		["teleport", ["p1"]],
		["blink", ["p1"]],
		["search", []],
		["open_abode", [10, 10]],
		["set_combat_belt_pill", [{}]],
		["tree_unallocate", [1, false]],
		["side_tree_unallocate", ["t1", "n1", false]],
		["way_reroll_glimpse", []],
	]:
		var r: Dictionary = _WindowRouter.resolve_session_action(s, str(spec[0]), Array(spec[1]), noop)
		assert_true(bool(r.get("ok", false)), "MapWindowRouter allowlists '%s'" % str(spec[0]))

	var rng_before: int = s.rng.state
	var bl: Dictionary = GameQuery.blink_status(s, s.player.location_id)
	assert_false(bool(bl.get("can_blink", true)), "cannot blink without capability #21")
	var oa: Dictionary = GameQuery.open_abode_preview(s, 10, 10)
	assert_true(oa.has("cost") and oa.has("ok"), "open_abode_preview returns structured dict")
	assert_eq(s.rng.state, rng_before, "read-only MP-18 queries do not advance RNG")

	for k in ["travel", "teleport", "blink", "open_abode", "search"]:
		assert_true(MapContextMenu.ACTION_ICONS.has(k), "MapContextMenu.ACTION_ICONS has '%s'" % k)


func test_mp32_karma_codex_mercy_consequences_and_vitals_quick_heal() -> void:
	var s := _fresh_session(7715, KarmicRules.MODE_CONTINUE)
	assert_eq(int(KarmicRules.config(s.gd).get("known_per_karma", 0)), 6, "MP-32 eased known_per_karma to 6")
	s.k_new_this_life = 12
	var cx: Dictionary = GameQuery.codex_view(s)
	assert_eq(str(cx.get("playthrough_mode", "")), KarmicRules.MODE_CONTINUE, "codex_view exports playthrough_mode")
	assert_eq(int(cx.get("known_per_karma", 0)), 6, "codex_view exports known_per_karma == 6")
	assert_eq(int(cx.get("accrued_karma_this_life", -1)), 2, "12 newly known / 6 = +2 live accrued karma")

	# Mercy consequences query
	var foe_id: String = ""
	for p in s.db.all("people"):
		if str(p.id) != s.player.id and bool(p.get("alive", false)) and str(p.get("sect_id", "")) != "":
			foe_id = str(p.id)
			break
	assert_true(foe_id != "", "found sect NPC foe")
	s.pending_event = {}
	s.pending_mercy = {"target_id": foe_id, "title": "Định đoạt sinh tử"}
	var mv: Dictionary = GameQuery.pending_event(s)
	var mc: Dictionary = Dictionary(mv.get("mercy_consequences", {}))
	assert_true(bool(mc.get("kill_feud_risk", false)), "sect NPC triggers kill_feud_risk == true")
	assert_true(str(mc.get("target_sect_name", "")) != "", "mercy_consequences includes target_sect_name")
	s.pending_mercy = {}

	# Vitals recovery estimate & quick-heal pill shortcut
	s.player.vitality = 0.55
	s.player.dan_doc = 20.0
	var heal_pill: Dictionary = s.items.pill("hoi_xuan_dan", 0, 1)
	heal_pill["owner_id"] = s.player.id
	s.db.add("items", heal_pill)
	var cleanse_pill: Dictionary = s.items.pill("thanh_doc_dan", 0, 1)
	cleanse_pill["owner_id"] = s.player.id
	s.db.add("items", cleanse_pill)
	var cv: Dictionary = GameQuery.character(s)
	var vit_rec: int = 0
	var dd_rec: int = 0
	for st in Array(cv.get("vitals", [])):
		if str(st.get("key", "")) == "vitality":
			vit_rec = int(st.get("recovery_seasons", 0))
		elif str(st.get("key", "")) == "dan_doc":
			dd_rec = int(st.get("recovery_seasons", 0))
	assert_true(vit_rec >= 1, "injured vitality reports positive recovery_seasons")
	assert_true(dd_rec >= 1, "dan_doc > 0 reports positive recovery_seasons")
	var qp: Array = Array(cv.get("quick_heal_pills", []))
	assert_true(qp.size() >= 2, "quick_heal_pills surfaces both healing and cleanse pills")


func test_mp01_combat_choice_inspection_and_prep_context() -> void:
	var s := _fresh_session(7716)
	var foe_id: String = ""
	for p in s.db.all("people"):
		if str(p.id) != s.player.id and bool(p.get("alive", false)):
			foe_id = str(p.id)
			break
	s.pending_event = {
		"title": "Test Duel",
		"text": "A rival blocks the mountain trail.",
		"choices": [
			{"label": "Stand and fight", "check": {"type": "combat", "enemy": foe_id, "situation": "foreseen"}},
			{"label": "Ambush blind", "check": {"type": "combat", "enemy": foe_id, "situation": "blind"}},
			{"label": "Step aside", "check": {"type": "none"}},
		],
	}
	var ci_foreseen: Dictionary = GameQuery.inspect_event_combat_choice(s, 0)
	assert_true(bool(ci_foreseen.get("is_combat", false)), "choice 0 is combat")
	assert_false(bool(ci_foreseen.get("skip_prep", true)), "foreseen duel opens FightPrepOverlay")
	var ci_blind: Dictionary = GameQuery.inspect_event_combat_choice(s, 1)
	assert_true(bool(ci_blind.get("is_combat", false)), "choice 1 is combat")
	assert_true(bool(ci_blind.get("skip_prep", false)), "blind duel auto-skips FightPrepOverlay")
	var ci_peace: Dictionary = GameQuery.inspect_event_combat_choice(s, 2)
	assert_false(bool(ci_peace.get("is_combat", true)), "choice 2 is non-combat")

	var prep: Dictionary = GameQuery.fight_prep_context(s, 0)
	assert_eq(str(prep.get("situation", "")), "foreseen", "prep context carries situation")
	assert_true(prep.has("held_belt_pills"), "prep context includes held_belt_pills")
	assert_true(prep.has("fight_prep"), "prep context includes fight_prep")

	# Combat Belt Pill arm/clear via GameSession.set_combat_belt_pill
	var pill_rec: Dictionary = s.items.pill("hoi_xuan_dan", 0, 1)
	pill_rec["owner_id"] = s.player.id
	var pill_id: String = s.db.add("items", pill_rec)
	var arm_res: Dictionary = s.set_combat_belt_pill({"item_id": pill_id, "recipe_id": "hoi_xuan_dan", "quality": 0, "on": true})
	assert_true(bool(arm_res.get("ok", false)), "arming combat belt pill succeeds")
	assert_eq(str(Dictionary(s._effective_fight_prep("foreseen").get("combat_belt_pill", {})).get("item_id", "")), pill_id, "armed pill flows into _effective_fight_prep")
	var clr_res: Dictionary = s.set_combat_belt_pill({"on": false})
	assert_true(bool(clr_res.get("ok", false)), "clearing combat belt pill succeeds")
	assert_true(Dictionary(s._effective_fight_prep("foreseen").get("combat_belt_pill", {})).is_empty(), "cleared belt pill is empty")


func test_review_fixes_persistence_queries_notices_and_belt_validation() -> void:
	var s := _fresh_session(7717, KarmicRules.MODE_CONTINUE)

	# 1. P0 #3: pending_way_glimpse.rerolls_used survives save/load round-trip and rejects negative values.
	var offer0: Array = DaoWay.roll_glimpse_offer(s.player, s.gd, str(s.seed_value), 0, [], "", "0", s.db)
	assert_true(offer0.size() >= 1, "rolled valid initial Way Glimpse offer")
	s.pending_way_glimpse = {
		"realm": 0,
		"offer": offer0,
		"source_event": "test_review",
		"slot_key": "0",
		"rerolls_used": 0,
	}
	var rr1: Dictionary = s.way_reroll_glimpse()
	assert_true(bool(rr1.get("ok", false)), "first Way Glimpse reroll succeeds")
	assert_eq(int(s.pending_way_glimpse.get("rerolls_used", 0)), 1, "rerolls_used incremented to 1")
	var saved: Dictionary = s.to_dict()
	var s_loaded := _fresh_session(7718, KarmicRules.MODE_CONTINUE)
	var lres: Dictionary = s_loaded.load_dict(saved)
	assert_true(bool(lres.get("ok", false)), "load_dict succeeds with rerolls_used=1")
	assert_eq(int(s_loaded.pending_way_glimpse.get("rerolls_used", 0)), 1, "rerolls_used=1 preserved across save/load")
	var rr2: Dictionary = s_loaded.way_reroll_glimpse()
	assert_false(bool(rr2.get("ok", true)), "second Way Glimpse reroll blocked after save/load")
	assert_eq(str(rr2.get("reason", "")), "reroll_exhausted", "reroll_exhausted returned after reload")

	var bad_saved: Dictionary = saved.duplicate(true)
	(bad_saved["pending_way_glimpse"] as Dictionary)["rerolls_used"] = -1
	var bad_lres: Dictionary = s_loaded.load_dict(bad_saved)
	assert_false(bool(bad_lres.get("ok", true)), "negative rerolls_used rejected by SessionPersistence")

	# 2. P1 #4: Recovery seasons match gd.attributes().derived & reserved/zero-qty items filtered.
	s.pending_way_glimpse = {}
	s.player.vitality = 0.55
	s.player.tam_ma = 1.0
	var derived_cfg: Dictionary = Dictionary(s.gd.attributes().get("derived", {}))
	var exp_vit_s: int = int(ceil((1.0 - 0.55) / float(derived_cfg.get("injury_recovery_frac_per_season", 0.25))))
	var exp_tm_s: int = int(ceil(1.0 / float(derived_cfg.get("tam_ma_natural_decay", 0.25))))
	var res_pill: Dictionary = s.items.pill("hoi_xuan_dan", 0, 1)
	res_pill["owner_id"] = s.player.id
	res_pill["reserved"] = true
	var res_pill_id: String = s.db.add("items", res_pill)
	var zero_pill: Dictionary = s.items.pill("thanh_doc_dan", 0, 0)
	zero_pill["owner_id"] = s.player.id
	zero_pill["qty"] = 0
	var zero_pill_id: String = s.db.add("items", zero_pill)
	var res_herb: Dictionary = s.items.herb("ngung_khi_thao", 10.0)
	res_herb["owner_id"] = s.player.id
	res_herb["plot"] = -1
	res_herb["reserved"] = true
	var res_herb_id: String = s.db.add("items", res_herb)
	var zero_herb: Dictionary = s.items.herb("ngung_khi_thao", 10.0)
	zero_herb["owner_id"] = s.player.id
	zero_herb["plot"] = -1
	zero_herb["qty"] = 0
	var zero_herb_id: String = s.db.add("items", zero_herb)
	var cv: Dictionary = GameQuery.character(s)
	var got_vit_s: int = -1
	var got_tm_s: int = -1
	for st in Array(cv.get("vitals", [])):
		if str(st.get("key", "")) == "vitality":
			got_vit_s = int(st.get("recovery_seasons", -1))
		elif str(st.get("key", "")) == "backlash":
			got_tm_s = int(st.get("recovery_seasons", -1))
	assert_eq(got_vit_s, exp_vit_s, "vitality recovery_seasons uses gd.attributes().derived.injury_recovery_frac_per_season")
	assert_eq(got_tm_s, exp_tm_s, "tam_ma recovery_seasons uses gd.attributes().derived.tam_ma_natural_decay")
	var qp_ids: Array = Array(cv.get("quick_heal_pills", [])).map(func(x): return str((x as Dictionary).get("item_id", "")))
	assert_false(res_pill_id in qp_ids, "reserved pill excluded from quick_heal_pills")
	assert_false(zero_pill_id in qp_ids, "zero-qty pill excluded from quick_heal_pills")
	var bh_ids: Array = Array(GameQuery.field_plots(s).get("bag_herbs", [])).map(
		func(x): return str((x as Dictionary).get("item_id", ""))
	)
	assert_false(res_herb_id in bh_ids, "reserved herb excluded from field_plots.bag_herbs")
	assert_false(zero_herb_id in bh_ids, "zero-qty herb excluded from field_plots.bag_herbs")

	# 3. P1 #5: _news_line_meta tags notices as 'notice' and quiet-season classifier treats them as notable.
	var nmeta: Array = s._news_line_meta([], 3, ["  Formation upkeep: 4 linh thạch."])
	assert_eq(nmeta.size(), 1, "notice meta has 1 entry")
	assert_eq(str((nmeta[0] as Dictionary).get("kind", "")), "notice", "_news_line_meta tags notices as 'notice'")
	var notice_turn := {
		"ok": true,
		"bottleneck": false,
		"lines": ["Tu luyện 1 season(s): +20 tu vi.", "  Formation upkeep: 4 linh thạch."],
		"line_meta": nmeta,
		"events": [],
	}
	assert_false(
		TurnController.is_quiet_season_result(notice_turn, false, false, "", 0),
		"notice-bearing season is NOT classified as quiet"
	)

	# 4. P1 #6: set_combat_belt_pill rejects reserved/zero-qty/non-belt pills, uses rec.template, and spares tribulation_prep.
	var r_res_belt: Dictionary = s.set_combat_belt_pill({"item_id": res_pill_id, "on": true})
	assert_false(bool(r_res_belt.get("ok", true)), "reserved pill rejected for combat belt")
	var r_zero_belt: Dictionary = s.set_combat_belt_pill({"item_id": zero_pill_id, "on": true})
	assert_false(bool(r_zero_belt.get("ok", true)), "zero-qty pill rejected for combat belt")
	var non_belt_pill: Dictionary = s.items.pill("truc_co_dan", 0, 1)
	non_belt_pill["owner_id"] = s.player.id
	var non_belt_id: String = s.db.add("items", non_belt_pill)
	var r_nb: Dictionary = s.set_combat_belt_pill({"item_id": non_belt_id, "recipe_id": "hoi_xuan_dan", "on": true})
	assert_false(bool(r_nb.get("ok", true)), "non-belt pill rejected even with spoofed recipe_id")
	var good_pill: Dictionary = s.items.pill("hoi_xuan_dan", 2, 1)
	good_pill["owner_id"] = s.player.id
	var good_id: String = s.db.add("items", good_pill)
	var r_ok: Dictionary = s.set_combat_belt_pill({"item_id": good_id, "recipe_id": "spoofed_id", "on": true})
	assert_true(bool(r_ok.get("ok", false)), "valid belt pill arms cleanly")
	assert_eq(
		str(Dictionary(s._fight_prep_talismans.get("combat_belt_pill", {})).get("recipe_id", "")),
		"hoi_xuan_dan",
		"recipe_id always derived from rec.template"
	)
	assert_false(s.tribulation_prep.has("combat_belt_pill"), "set_combat_belt_pill does not write unused tribulation_prep key")
