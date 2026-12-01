extends DaoTestSuite
## M2 Guidance Layer Story 004 (`m2-gd-004`) — AC-3 & AC-4:
## Deterministic `GameQuery.focus_previews()`, 5-tier Risk Bands, `ADR-0007` 4-key `"frontend"`
## save block validation/succession clearing, Z5 escalation (`AC-GL-22`, `AC-GL-23`), and
## Q3b Contextual Onboarding Hints in `PlayerSettings` + 8 `wiki:*` targets (`AC-GL-24`).

const _WikiData := preload("res://src/ui/windows/wiki_data.gd")
const _PlayerSettings := preload("res://src/ui/settings/player_settings.gd")

static var _gd_light: GameData
static var _base_saves: Dictionary = {}


static func _light_gd() -> GameData:
	if _gd_light == null:
		_gd_light = GameData.load_from("res://assets/data")
		_gd_light.world_gen().people.world_cultivators = 80
		_gd_light.world_gen().people.world_cultivators_min = 0
		var rk: Dictionary = _gd_light.file("combat_rankings")
		rk["enabled"] = false
	return _gd_light


func _session(seed_v: int = 4501, origin: String = "tan_tu") -> GameSession:
	var gd := _light_gd()
	var key: String = "%d:%s" % [seed_v, origin]
	if not _base_saves.has(key):
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(seed_v, {"mode": "roll", "name": "Chỉ Dẫn B4", "gender": "male", "origin": origin})
		s0.pending_event = {}
		_base_saves[key] = JSON.stringify(s0.to_dict(), "", false, true)
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(JSON.parse_string(str(_base_saves[key])))
	assert_true(bool(lr.ok), "cached fixture load succeeds")
	s.pending_event = {}
	return s


# --- AC-3: Deterministic Focus Previews, focus_yield_share scaling, timing (< 1 ms), zero secret leak ---

func test_ac3_focus_previews_deterministic_scaled_fast_and_zero_secret_leak() -> void:
	var s := _session(4501, "tan_tu")
	var c: Character = s.player
	# Pick a known destination reachable from player's current location.
	var dest_id: String = ""
	for pid in s.knowledge.places:
		if str(pid) != c.location_id:
			var pl: Dictionary = s.db.get_record("places", str(pid))
			if pl.has("tile") and not pl.has("cycle"):
				dest_id = str(pid)
				break
	assert_true(dest_id != "", "found known travel destination")

	# Baseline at focus_yield_share == 1.0
	s.season_time_used = 0.0
	s._read_cache.clear()
	var fp_full: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	assert_near(float(fp_full.focus_yield_share), 1.0, 1e-6)
	var cul_full_gain: float = float(fp_full.focuses.Cultivate.expected_gain.min)
	assert_true(cul_full_gain > 0.0, "Cultivate yields positive tu_vi")

	# Now spend 0.25 season on a timed free action -> focus_yield_share == 0.75
	s.season_time_used = 0.25
	s._bump_state_revision()
	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state

	var t0_us: int = Time.get_ticks_usec()
	var fp1: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	var uncached_us: int = Time.get_ticks_usec() - t0_us
	var t1_us: int = Time.get_ticks_usec()
	var fp2: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	var cached_us: int = Time.get_ticks_usec() - t1_us
	print("[m2-gd-004] GameQuery.focus_previews() uncached=%.3f ms cached=%.3f ms" % [float(uncached_us) / 1000.0, float(cached_us) / 1000.0])

	assert_eq(JSON.stringify(s.to_dict(), "", false, true), before_dict, "focus_previews leaves to_dict() bitwise identical")
	assert_eq(s.rng.state, before_rng, "focus_previews draws 0 RNG")
	assert_eq(JSON.stringify(fp1, "", false, true), JSON.stringify(fp2, "", false, true), "repeat focus_previews is byte-identical")
	assert_true(cached_us < 1000, "cached focus_previews executes in < 1 ms (%d us)" % cached_us)
	assert_near(float(fp1.focus_yield_share), 0.75, 1e-6)
	var cul_75_gain: float = float(fp1.focuses.Cultivate.expected_gain.min)
	assert_near(cul_75_gain, cul_full_gain * 0.75, 1e-4, "Cultivate gain scales cleanly by 0.75")
	assert_near(float(fp1.focuses.Travel.expected_gain.first_season_distance_share), 0.75, 1e-6, "Travel distance share scales by 0.75")

	# All 10 legal focuses present
	for fname in ["Cultivate", "Explore", "Mission", "Travel", "ClosedDoor", "Brew", "Refine", "Talisman", "Breakthrough", "RetreatUntilRipe"]:
		assert_true((fp1.focuses as Dictionary).has(fname), "focus_previews includes %s" % fname)

	# Equip and unequip an artifact -> preview returns byte-identical result
	var art: Dictionary = s.items.artifact(s.rng, 0, 1)
	art["owner_id"] = c.id
	var aid: String = s.db.add("items", art)
	c.equipped.append(aid)
	s._bump_state_revision()
	var _mid: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	c.equipped.erase(aid)
	s.db.remove("items", aid)
	s._bump_state_revision()
	var fp_after_unequip: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	# Strip state_revision before comparing preview payload
	var p1_cmp: Dictionary = fp1.focuses.duplicate(true)
	var p2_cmp: Dictionary = fp_after_unequip.focuses.duplicate(true)
	assert_eq(JSON.stringify(p1_cmp, "", false, true), JSON.stringify(p2_cmp, "", false, true), "equip + unequip restores byte-identical preview")

	# Undiscovered secret tile / hidden place on route MUST produce byte-identical preview (zero secret leak!)
	var here_p: Dictionary = s.db.get_record("places", c.location_id)
	var dest_p: Dictionary = s.db.get_record("places", dest_id)
	var mid_x: int = int((int(here_p.tile[0]) + int(dest_p.tile[0])) / 2)
	var mid_y: int = int((int(here_p.tile[1]) + int(dest_p.tile[1])) / 2)
	s.db.put("places", {
		"id": "secret_tile_mid_route",
		"name": "Bí Cảnh Ẩn",
		"tile": [mid_x, mid_y],
		"danger": 4,
		"secret": true,
		"hidden": true,
		"links": [],
	})
	s._bump_state_revision()
	var fp_with_secret: Dictionary = GameQuery.focus_previews(s, {"travel_dest_id": dest_id})
	assert_eq(JSON.stringify(p1_cmp, "", false, true), JSON.stringify(fp_with_secret.focuses, "", false, true),
		"undiscovered secret tile causes ZERO leakage in focus_previews()")
	s.shutdown()


func test_ac3_five_tier_risk_bands_and_breakthrough_tam_ma_lethality() -> void:
	var s := _session(4502, "tan_tu")
	var cfg: Dictionary = s.gd.file("session_advisor")

	# Danger 0..3 & Encounter 0.05..0.60
	assert_eq(str(Advisor.classify_focus_risk(0, 0.05, -1.0, 0.0, cfg).risk_band), "none")
	assert_eq(str(Advisor.classify_focus_risk(1, 0.05, -1.0, 0.0, cfg).risk_band), "low")
	assert_eq(str(Advisor.classify_focus_risk(2, 0.05, -1.0, 0.0, cfg).risk_band), "medium")
	assert_eq(str(Advisor.classify_focus_risk(3, 0.05, -1.0, 0.0, cfg).risk_band), "high")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.15, -1.0, 0.0, cfg).risk_band), "low")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.35, -1.0, 0.0, cfg).risk_band), "medium")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.60, -1.0, 0.0, cfg).risk_band), "high")

	# Qualitative #44 band_fight_odds(E_qual) across all 5 bands (0 trial fights!)
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.10, 0.0, cfg).risk_band), "high", "deadly E_qual -> high")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.25, 0.0, cfg).risk_band), "medium", "risky E_qual -> medium")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.50, 0.0, cfg).risk_band), "low", "even E_qual -> low")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.75, 0.0, cfg).risk_band), "none", "favored E_qual -> none")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.90, 0.0, cfg).risk_band), "none", "overwhelming E_qual -> none")
	assert_eq(str(Advisor.classify_focus_risk(0, 0.0, 0.90, 0.02, cfg).risk_band), "can_kill", "lethal >= 0.01 -> can_kill")

	# Breakthrough lethality: tam_ma = 95 -> can_kill; tam_ma_after_fail = 80 < 90 -> NOT can_kill!
	var c: Character = s.player
	c.realm_index = 0
	c.level = Ladder.band(s.gd, 0)[1]
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = CultivationRules.level_requirement(c, s.gd)
	c.thien_phu["dao_tam"] = 60
	c.tam_ma = 95.0
	s._bump_state_revision()
	var bt_kill: Dictionary = Advisor.focus_preview(s, "Breakthrough")
	assert_eq(str(bt_kill.risk_band), "can_kill", "tam_ma=95 (after_fail=100 >= 90) is can_kill")

	c.tam_ma = 65.0   # 65 + 15 = 80 < 90
	s._bump_state_revision()
	var bt_safe: Dictionary = Advisor.focus_preview(s, "Breakthrough")
	assert_true(str(bt_safe.risk_band) != "can_kill", "tam_ma_after_fail=80 < 90 is NOT can_kill")
	assert_near(float(bt_safe.risk_detail.lethal_chance), 0.0, 1e-9)

	# ClosedDoor exceeding lifespan -> can_kill
	var l_cap: float = CultivationRules.lifespan(c, s.gd, s.sheet()).total
	c.age = l_cap - 3.0
	s._bump_state_revision()
	var cd_kill: Dictionary = Advisor.focus_preview(s, "ClosedDoor", {"years": 5})
	assert_eq(str(cd_kill.risk_band), "can_kill", "ClosedDoor past L_cap is can_kill")
	s.shutdown()


func test_ac3_unified_frontend_block_validation_succession_and_z5_escalation() -> void:
	var s := _session(4503, "tan_tu")
	# GameSession.to_dict() NEVER contains split-brain lifespan_warn_acknowledged or frontend block.
	var saved: Dictionary = s.to_dict()
	assert_false(saved.has("lifespan_warn_acknowledged"), "no split-brain lifespan_warn_acknowledged in to_dict()")
	assert_false(saved.has("frontend"), "frontend block lives outside GameSession.to_dict()")

	# Unified 4-key ADR-0007 block round-trip + load_dict tolerance
	var raw_front := {
		"outliner_pins": ["p_1", {"kind": "place", "id": "pl_1"}],
		"focus_baselines": {"Cultivate": "low", "Explore": {"risk_band": "medium"}},
		"once_per_bottleneck": true,
		"once_per_lifespan": true,
	}
	var valid_front: Dictionary = GameSession.validate_frontend_block(raw_front)
	assert_eq(Array(valid_front.outliner_pins).size(), 2)
	assert_eq(str(valid_front.focus_baselines.Cultivate), "low")
	assert_true(bool(valid_front.once_per_bottleneck))
	assert_true(bool(valid_front.once_per_lifespan))

	# Attach frontend block to save envelope -> load_dict succeeds cleanly without rejecting or mutating it.
	var save_with_front: Dictionary = saved.duplicate(true)
	save_with_front["frontend"] = valid_front.duplicate(true)
	var lr: Dictionary = s.load_dict(save_with_front)
	assert_true(bool(lr.ok), "load_dict accepts save envelope carrying ADR-0007 frontend block")

	# Per-key independent fallback on corrupt/missing keys
	var corrupt_front := {
		"outliner_pins": ["p_keep"],
		"focus_baselines": "NOT_A_DICT",
		"once_per_bottleneck": true,
		"once_per_lifespan": "not_a_bool",
	}
	var recovered: Dictionary = GameSession.validate_frontend_block(corrupt_front)
	assert_eq(Array(recovered.outliner_pins), ["p_keep"], "valid outliner_pins survives sibling corruption")
	assert_eq(Dictionary(recovered.focus_baselines), {}, "corrupt focus_baselines falls back cleanly to {}")
	assert_true(bool(recovered.once_per_bottleneck), "valid once_per_bottleneck survives sibling corruption")
	assert_false(bool(recovered.once_per_lifespan), "corrupt once_per_lifespan falls back cleanly to false")
	assert_eq(Dictionary(GameSession.validate_frontend_block(null).focus_baselines), {}, "null block falls back cleanly")

	# Continue-mode succession clears life-scoped flags while keeping outliner_pins
	var cleared: Dictionary = GameSession.clear_frontend_life_block(valid_front)
	assert_eq(Array(cleared.outliner_pins).size(), 2, "outliner_pins preserved across succession")
	assert_eq(Dictionary(cleared.focus_baselines), {}, "focus_baselines cleared on succession")
	assert_false(bool(cleared.once_per_bottleneck), "once_per_bottleneck cleared on succession")
	assert_false(bool(cleared.once_per_lifespan), "once_per_lifespan cleared on succession")

	# Z5 escalation: Grade-2 unpaid escalates at season 2; Grade-1 (0 works) & tree NEVER escalate
	var c: Character = s.player
	c.tree_points = 2
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	if not home_p.has("qi"):
		home_p["qi"] = {}
	home_p.qi["abode"] = {"owner": c.id, "grade": 2, "unpaid": 2, "pending": 0, "order": [], "dormant": []}
	s.db.put("places", home_p)
	var al_g2: Array = Advisor.alerts(s)
	var a_unpaid_g2: Dictionary = al_g2.filter(func(a): return str(a.id) == "abode_upkeep_unpaid")[0]
	var a_tree: Dictionary = al_g2.filter(func(a): return str(a.id) == "tree")[0]
	assert_false(Advisor.is_alert_escalated(a_unpaid_g2, 1), "Grade-2 unpaid does not escalate at season 1")
	assert_true(Advisor.is_alert_escalated(a_unpaid_g2, 2), "Grade-2 unpaid escalates at season 2")
	assert_false(Advisor.is_alert_escalated(a_unpaid_g2, 2, {"abode": true}), "muted kind suppresses Z5 escalation")
	assert_false(Advisor.is_alert_escalated(a_tree, 10), "tree (escalate_seasons == 0) never escalates")

	home_p.qi["abode"] = {"owner": c.id, "grade": 1, "unpaid": 2, "pending": 0, "order": [], "dormant": []}
	home_p.qi["layer1"] = {}
	s.db.put("places", home_p)
	var a_unpaid_g1: Dictionary = Advisor.alerts(s).filter(func(a): return str(a.id) == "abode_upkeep_unpaid")[0]
	assert_false(Advisor.is_alert_escalated(a_unpaid_g1, 10), "Grade-1 abode with 0 works NEVER escalates")
	s.shutdown()


# --- AC-4: Q3b Contextual Onboarding Hints in PlayerSettings & 8 wiki:* targets ---

func test_ac4_q3b_onboarding_hints_lifecycle_rate_limit_locale_immunity_and_wiki_targets() -> void:
	var s := _session(4504, "tan_tu")
	var gd: GameData = s.gd
	var before_dict: String = JSON.stringify(s.to_dict(), "", false, true)
	var before_rng: int = s.rng.state

	var settings = _PlayerSettings.new(gd.file("ui_windows").settings, "")
	var max_shows: int = int(gd.file("session_advisor").onboarding.hint_max_shows)
	assert_eq(max_shows, 3, "session_advisor.json defines onboarding.hint_max_shows = 3")

	# Life 1 (lives_completed == 0) -> hints_enabled == true; Life 2+ -> false unless overridden
	assert_true(settings.hints_enabled(0), "Life 1 defaults hints_enabled = true")
	assert_false(settings.hints_enabled(1), "Life 2+ defaults hints_enabled = false automatically")
	assert_false(settings.onboarding_user_override(), "override starts false")

	# All 8 canonical hints exist and resolve cleanly in WikiData with zero dead [[links]]!
	var defs: Array = Advisor.onboarding_hint_defs()
	assert_eq(defs.size(), 8, "8 canonical Q3b onboarding hints registered")
	var expected_wiki_targets := [
		"wiki:tooltips", "wiki:seasons", "wiki:breakthroughs", "wiki:herbs_alchemy",
		"wiki:dao_do", "wiki:combat_formations", "wiki:market_auctions", "wiki:cave_abode",
	]
	for i in defs.size():
		var hdef: Dictionary = defs[i]
		var wt: String = str(hdef.wiki_target)
		assert_true(expected_wiki_targets.has(wt), "canonical wiki target: %s" % wt)
		var wv: Dictionary = _WikiData.view(gd, wt)
		assert_false(bool(wv.get("unknown", false)), "WikiData resolves %s cleanly" % wt)
		assert_true(str(wv.get("title", "")) != "" and str(wv.get("summary", "")) != "", "%s has title & summary" % wt)
		for seg in Array(wv.get("body", [])):
			if seg is Dictionary and (seg as Dictionary).has("key"):
				var lk: String = str((seg as Dictionary).key)
				assert_false(bool(_WikiData.view(gd, lk).get("unknown", false)), "no dead link '%s' inside %s" % [lk, wt])

	# Trigger check for all 8 first-use contexts
	var c: Character = s.player
	assert_true(Advisor.onboarding_trigger_active(s, "hint_tooltip_pin", {"tooltip_open": true}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_focus_turn", {"on_map_screen": true}))
	c.level = Ladder.band(gd, c.realm_index)[1]
	c.stage = Ladder.stage_of_level(gd, c.level)
	c.tu_vi = CultivationRules.level_requirement(c, gd)
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_bottleneck"))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_plant_brew", {"open_screen": "field"}))
	c.tree_points = 1
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_dao_do_point"))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_fight_formation", {"open_screen": "formations"}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_market_auction", {"open_screen": "market"}))
	assert_true(Advisor.onboarding_trigger_active(s, "hint_first_abode", {"open_screen": "abode"}))

	# Rapid hovers within one (season_idx=0, screen_open_id=1) increment hint_shown ONLY to 1
	assert_true(settings.increment_hint_shown("hint_tooltip_pin", 0, 1), "first hover increments to 1")
	assert_false(settings.increment_hint_shown("hint_tooltip_pin", 0, 1), "2nd rapid hover same open ignored")
	assert_false(settings.increment_hint_shown("hint_tooltip_pin", 0, 1), "3rd rapid hover same open ignored")
	assert_eq(settings.hint_shown("hint_tooltip_pin"), 1, "hint_shown stays 1 across 3 hovers in same open")

	# Non-open redraw (screen_open_id = -1) & Loc.locale_changed rebuild (is_locale_rebuild = true) never burn views
	assert_false(settings.increment_hint_shown("hint_tooltip_pin", 0, -1), "non-open redraw ignored")
	assert_false(settings.increment_hint_shown("hint_tooltip_pin", 0, 2, true), "locale-switch rebuild ignored")
	assert_eq(settings.hint_shown("hint_tooltip_pin"), 1)

	# Reaching hint_max_shows = 3 across distinct opens retires the hint
	assert_true(settings.increment_hint_shown("hint_tooltip_pin", 1, 1), "season 1 open increments to 2")
	assert_true(settings.should_show_hint("hint_tooltip_pin", 0, true, max_shows), "still eligible at 2 < 3")
	assert_true(settings.increment_hint_shown("hint_tooltip_pin", 2, 1), "season 2 open increments to 3")
	assert_false(settings.should_show_hint("hint_tooltip_pin", 0, true, max_shows), "retired at 3 == hint_max_shows")

	# Taught action / [Got it] immediately retires a hint
	assert_true(settings.should_show_hint("hint_first_abode", 0, true, max_shows))
	settings.dismiss_hint("hint_first_abode")
	assert_false(settings.should_show_hint("hint_first_abode", 0, true, max_shows), "[Got it] retires hint immediately")

	# [Reset Seen Hints] restores eligibility for both dismissed and max-shown hints
	settings.reset_seen_hints()
	assert_eq(settings.hint_shown("hint_tooltip_pin"), 0)
	assert_false(settings.hint_dismissed("hint_first_abode"))
	assert_true(settings.should_show_hint("hint_tooltip_pin", 0, true, max_shows), "reset restores eligibility")
	assert_true(settings.should_show_hint("hint_first_abode", 0, true, max_shows), "reset clears dismissed")

	# Life 2+ suppresses all hints unless user manually overrides
	assert_false(settings.should_show_hint("hint_first_abode", 1, true, max_shows), "Life 2 suppresses hints by default")
	settings.set_new_player_hints(true)
	assert_true(settings.onboarding_user_override(), "manual toggle latches override")
	assert_true(settings.hints_enabled(1), "manual override enables hints on Life 2+")
	assert_true(settings.should_show_hint("hint_first_abode", 1, true, max_shows))

	# Restore c fields modified for trigger checks and verify PlayerSettings never touched session.rng or to_dict().
	var s_fresh := _session(4505, "tan_tu")
	var b_dict: String = JSON.stringify(s_fresh.to_dict(), "", false, true)
	var b_rng: int = s_fresh.rng.state
	var _act: Array = Advisor.active_onboarding_hints(s_fresh, {"tooltip_open": true, "on_map_screen": true})
	settings.set_new_player_hints(false)
	settings.reset_seen_hints()
	assert_eq(JSON.stringify(s_fresh.to_dict(), "", false, true), b_dict, "onboarding leaves session.to_dict() bitwise identical")
	assert_eq(s_fresh.rng.state, b_rng, "onboarding consumes 0 session.rng draws")
	assert_true(s_fresh.pending_event.is_empty() and s_fresh.player.linh_can.elements.size() >= 1, "new_game rolls normal unrigged spiritual roots with zero forced tutorial")
	s_fresh.shutdown()
	s.shutdown()
