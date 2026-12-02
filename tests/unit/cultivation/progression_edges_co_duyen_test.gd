extends DaoTestSuite
## Unit tests for Story m2-pe-004: Offline Cơ Duyên Grant-Time Tracking, Event Conditions &
## Q1 Three-Channel co_duyen_pct Wiring (design/gdd/progression-edges.md Rules 6-7, F3-F4,
## AC-PE-12, AC-PE-13, AC-PE-14, AC-PE-15, AC-PE-16, AC-PE-18, AC-PE-23).

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")

static var _cached_snaps: Dictionary = {}


func _session(edge: bool = true, perk: String = "tho_nguyen", seed_v: int = 4242, gd_override: GameData = null) -> GameSession:
	var gd: GameData = gd_override if gd_override != null else game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.tribulation_enabled = false
	if not _cached_snaps.has(seed_v):
		var base_gd := game_data()
		var llm0 := LlmService.new(base_gd)
		llm0.enabled = false
		var s0 := GameSession.new(base_gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.tribulation_enabled = false
		s0.new_game(seed_v, {
			"mode": "roll", "name": "Duyên", "gender": "male", "origin": "tan_tu",
			"edge": true, "perk": "tho_nguyen", "tribulation_enabled": false,
		})
		s0.pending_event = {}
		s0.pending_meta = {}
		_cached_snaps[seed_v] = s0.to_dict()
		s0.shutdown()
	s.load_dict(_cached_snaps[seed_v] as Dictionary)
	s.tribulation_enabled = false
	s.pending_event = {}
	s.pending_meta = {}
	if not edge:
		s.edge = false
		s.player.has_edge = false
		s.player.perks = []
		for it in s.db.items_of(s.player.id).duplicate():
			if str(it.get("kind", "")) == "talisman" and str(it.get("template", "")) == "pha_canh":
				s.db.remove("items", str(it.id))
		s.sync_player()
	elif perk != "tho_nguyen":
		s.player.perks = []
		if perk != "":
			ProgressionEdges.apply_birth(s.player, s.gd, perk)
		s.sync_player()
	return s


func _to_bottleneck(s: GameSession, realm_idx: int = 0) -> void:
	var c: Character = s.player
	c.realm_index = realm_idx
	c.level = int(Ladder.band(s.gd, realm_idx)[1])
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = CultivationRules.level_requirement(c, s.gd)
	s.sync_player()


func _count_player_co_duyen_logs(s: GameSession) -> int:
	var n: int = 0
	for e in s.db.events_of(s.player.id):
		if str(e.get("type", "")) == "player_co_duyen":
			n += 1
	return n


func _mutable_game_data_with_edges_override(patch_fn: Callable) -> GameData:
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var edges_doc: Dictionary = base.file("character_edges").duplicate(true)
	patch_fn.call(edges_doc)
	files_copy["character_edges"] = edges_doc
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	return gd


# ================================================================================================
# AC-1: Grant-Time co_duyen_used[r] Tracking, 2-Season Cooldown, co_duyen_ngo_dao, don_ngo, Clamps
# ================================================================================================

func test_ac1_offer_and_decline_keep_allowance_and_enforce_2_season_cooldown() -> void:
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	var tpl: Dictionary = s.templates.get_template("co_duyen_di_dan")
	assert_false(tpl.is_empty(), "co_duyen_di_dan template exists")
	assert_eq(int(tpl.get("cooldown_seasons", 0)), 2, "co_duyen_di_dan cooldown_seasons == 2")

	# Activate via EventEngine path: offer alone MUST NOT increment co_duyen_used[0] or log player_co_duyen.
	var ctx: Dictionary = s.event_context()
	var raw: Dictionary = s.templates.fill_template(tpl, ctx, "", s.rng)
	var norm: Dictionary = s.validator.normalize(raw, ctx, s.rng, str(raw.source), {"env": s.templates.env_from_ctx(ctx)})
	assert_true(bool(norm.ok), "co_duyen_di_dan normalizes cleanly")
	var now_s: int = s.season_index()
	_EventStore.mark_fired(s.db, "co_duyen_di_dan", s.player.id, now_s, false, false)
	s._activate_engine_event(norm.event)
	assert_eq(int(s.co_duyen_used.get(0, 0)), 0, "engine offer must not charge co_duyen_used[0]")
	assert_eq(_count_player_co_duyen_logs(s), 0, "engine offer must not log player_co_duyen")

	# Decline choice (index 1, effects: []): allowance stays 0 and 2-season cooldown blocks re-firing.
	var res: Dictionary = s.choose(1)
	assert_true(bool(res.ok), "decline succeeds")
	assert_eq(int(s.co_duyen_used.get(0, 0)), 0, "declining leaves co_duyen_used[0] == 0")
	assert_eq(_count_player_co_duyen_logs(s), 0, "declining logs 0 player_co_duyen events")
	assert_false(_EventStore.can_fire_pacing(s.db, s.gd, tpl, s.player.id, now_s, false), "cooldown blocks same season")
	assert_false(_EventStore.can_fire_pacing(s.db, s.gd, tpl, s.player.id, now_s + 1, false), "cooldown blocks +1 season")
	assert_true(_EventStore.can_fire_pacing(s.db, s.gd, tpl, s.player.id, now_s + 2, false), "cooldown clears after 2 seasons")


func test_ac1_accept_co_duyen_di_dan_grants_pill_and_charges_at_grant_time() -> void:
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	s.start_event("co_duyen_di_dan")
	assert_eq(int(s.co_duyen_used.get(0, 0)), 0, "legacy start_event offer does not charge co_duyen_used[0]")
	var pills_before: int = s.db.items_of(s.player.id).filter(func(i): return str(i.get("kind", "")) == "pill" and str(i.get("template", "")) == "truc_co_dan").size()
	var res: Dictionary = s.choose(0)
	assert_true(bool(res.ok), "accept choice succeeds")
	var pills_after: int = s.db.items_of(s.player.id).filter(func(i): return str(i.get("kind", "")) == "pill" and str(i.get("template", "")) == "truc_co_dan").size()
	assert_eq(pills_after, pills_before + 1, "received truc_co_dan")
	assert_eq(int(s.co_duyen_used.get(0, 0)), 1, "grant increments co_duyen_used[0] to 1")
	assert_eq(_count_player_co_duyen_logs(s), 1, "grant logs player_co_duyen exactly once")


func test_ac1_co_duyen_ngo_dao_charges_realm3_on_insight_flip_and_becomes_ineligible() -> void:
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	var eligible_ids := func() -> Array:
		return s.templates.eligible(s.event_context()).map(func(t): return str(t.id))
	assert_false(eligible_ids.call().has("co_duyen_ngo_dao"), "co_duyen_ngo_dao ineligible at realm 0")

	_to_bottleneck(s, 3)
	s.player.has_insight = false
	s.sync_player()
	assert_true(eligible_ids.call().has("co_duyen_ngo_dao"), "co_duyen_ngo_dao eligible at realm 3 without insight")

	# Offer + decline leaves has_insight false and co_duyen_used[3] == 0.
	s.start_event("co_duyen_ngo_dao")
	assert_eq(int(s.co_duyen_used.get(3, 0)), 0, "offer does not charge realm 3")
	s.choose(1)
	assert_false(s.player.has_insight, "decline does not grant insight")
	assert_eq(int(s.co_duyen_used.get(3, 0)), 0, "decline leaves co_duyen_used[3] == 0")

	# Offer + accept flips has_insight false -> true, increments co_duyen_used[3] to 1, and excludes template afterward.
	s.start_event("co_duyen_ngo_dao")
	var acc: Dictionary = s.choose(0)
	assert_true(bool(acc.ok), "accept co_duyen_ngo_dao succeeds")
	assert_true(s.player.has_insight, "co_duyen_ngo_dao flips has_insight to true")
	assert_eq(int(s.co_duyen_used.get(3, 0)), 1, "co_duyen_ngo_dao increments co_duyen_used[3] to 1")
	assert_eq(_count_player_co_duyen_logs(s), 1, "co_duyen_ngo_dao logs player_co_duyen once")
	assert_false(eligible_ids.call().has("co_duyen_ngo_dao"), "co_duyen_ngo_dao ineligible once has_insight == true")


func test_ac1_ordinary_don_ngo_retains_insight_and_never_charges_co_duyen_used() -> void:
	for edge_flag in [false, true]:
		var s := _session(edge_flag, "tho_nguyen", 4242)
		s.rng.seed = 4301
		_to_bottleneck(s, 3)
		s.player.has_insight = false
		s.player.thien_phu["ngo_tinh"] = 120
		s.player.thien_phu["khi_van"] = 100
		s.sync_player()

		var ctx: Dictionary = s.event_context()
		var tpl: Dictionary = s.templates.get_template("don_ngo")
		assert_false(tpl.is_empty(), "don_ngo template exists")
		var raw: Dictionary = s.templates.fill_template(tpl, ctx, "", s.rng)
		var norm: Dictionary = s.validator.normalize(raw, ctx, s.rng, str(raw.source), {"env": s.templates.env_from_ctx(ctx)})
		assert_true(bool(norm.ok), "don_ngo normalizes cleanly (edge=%s)" % str(edge_flag))
		var suc_fx: Array = Array(norm.event.choices[0].success.effects)
		assert_true(suc_fx.any(func(fx): return str(fx.get("type", "")) == "insight"),
			"EventValidator retains 'insight' on ordinary don_ngo (edge=%s)" % str(edge_flag))
		assert_false(bool(norm.event.get("requires_edge", false)), "don_ngo has requires_edge == false")

		# Execute until success (95% check chance, deterministic fixed seed finds success on first try).
		s._activate_engine_event(norm.event)
		var res: Dictionary = s.choose(0)
		assert_true(bool(res.ok), "don_ngo choice resolves")
		assert_true(s.player.has_insight, "don_ngo grants has_insight (edge=%s)" % str(edge_flag))
		assert_eq(int(s.co_duyen_used.get(3, 0)), 0, "ordinary don_ngo must NEVER increment co_duyen_used[3] (edge=%s)" % str(edge_flag))
		assert_eq(_count_player_co_duyen_logs(s), 0, "ordinary don_ngo logs 0 player_co_duyen (edge=%s)" % str(edge_flag))


func test_ac1_co_duyen_left_clamps_non_negative_and_zero_at_max_realm_or_edge_off() -> void:
	var s := _session(true, "tho_nguyen")
	s.co_duyen_used[0] = 99
	assert_eq(int(s.event_context().co_duyen_left), 0, "event_context clamps co_duyen_left to 0 when used=99")
	assert_eq(int(s._event_extras().co_duyen_left), 0, "_event_extras clamps co_duyen_left to 0 when used=99")

	s.co_duyen_used = {}
	s.player.realm_index = 4
	s.sync_player()
	assert_eq(ProgressionEdges.co_duyen_limit(s.gd, 4), 0, "co_duyen_limit(4) == 0")
	assert_eq(int(s.event_context().co_duyen_left), 0, "event_context co_duyen_left == 0 at realm 4")
	assert_eq(int(s._event_extras().co_duyen_left), 0, "_event_extras co_duyen_left == 0 at realm 4")

	var plain := _session(false)
	assert_eq(int(plain.event_context().co_duyen_left), 0, "edge == false yields co_duyen_left == 0")
	assert_eq(int(plain._event_extras().co_duyen_left), 0, "edge == false _event_extras co_duyen_left == 0")


# ================================================================================================
# AC-2: EventConditions (has_item template, needs_breakthrough_herb, talisman_used, has_insight),
#       Externalized plan_herb_age_search_cap, & EventValidator Warning Text
# ================================================================================================

func test_ac2_needs_breakthrough_herb_and_max_realm_safety() -> void:
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	# Remove any starting herbs so the player is missing truc_co_dan herbs.
	for it in s.db.items_of(s.player.id).duplicate():
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))

	var ctx0: Dictionary = s.event_context()
	var env0: Dictionary = s.templates.env_from_ctx(ctx0)
	assert_true(_EventConditions.evaluate({"type": "needs_breakthrough_herb", "value": true}, env0, s.gd, s.db),
		"missing herbs -> needs_breakthrough_herb == true")
	assert_true(s.templates.eligible(ctx0).any(func(t): return str(t.id) == "co_duyen_linh_duoc"),
		"co_duyen_linh_duoc eligible when herbs are missing")

	# Add 2 x hoang_tinh_sam (40y) only -> still missing >= 11 Fire companion herb value.
	for _k in 2:
		var h_main: Dictionary = s.items.herb("hoang_tinh_sam", 40.0)
		h_main["owner_id"] = s.player.id
		s.db.add("items", h_main)
	var ctx1: Dictionary = s.event_context()
	assert_true(_EventConditions.evaluate({"type": "needs_breakthrough_herb", "value": true}, s.templates.env_from_ctx(ctx1), s.gd, s.db),
		"still missing Fire companion herb -> needs_breakthrough_herb == true")

	# Add aged Fire companion herb with value >= 11 -> needs_breakthrough_herb becomes false & excludes co_duyen_linh_duoc.
	var fire_basic: String = Alchemy.basic_herb(s.gd, "hoa")
	var age_needed: float = float(s.gd.herb(fire_basic).get("mature_years", 1.0))
	while Alchemy.value_at(s.gd, fire_basic, age_needed) < 11.0 and age_needed < 500.0:
		age_needed += 1.0
	var h_comp: Dictionary = s.items.herb(fire_basic, age_needed)
	h_comp["owner_id"] = s.player.id
	s.db.add("items", h_comp)

	var ctx2: Dictionary = s.event_context()
	var env2: Dictionary = s.templates.env_from_ctx(ctx2)
	assert_false(_EventConditions.evaluate({"type": "needs_breakthrough_herb", "value": true}, env2, s.gd, s.db),
		"owning sufficient main + companion herbs -> needs_breakthrough_herb == false")
	assert_false(s.templates.eligible(ctx2).any(func(t): return str(t.id) == "co_duyen_linh_duoc"),
		"co_duyen_linh_duoc excluded when no breakthrough herbs are missing")

	# Edge case: r = 4 (max realm) returns false cleanly without out-of-bounds indexing.
	assert_false(_EventConditions.needs_breakthrough_herb(s.gd, s.db, s.player.id, 4),
		"needs_breakthrough_herb at max realm r=4 returns false safely")
	assert_false(_EventConditions.needs_breakthrough_herb(s.gd, s.db, s.player.id, -1),
		"needs_breakthrough_herb at r=-1 returns false safely")


func test_ac2_has_item_matches_template_talisman_used_and_chi_diem_weight() -> void:
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	var chi_diem: Dictionary = s.templates.get_template("co_duyen_chi_diem")
	assert_false(chi_diem.is_empty(), "co_duyen_chi_diem template exists")
	assert_eq(float(chi_diem.get("weight", 0.0)), 15.0, "co_duyen_chi_diem base weight == 15")

	# Player starts with 2 x pha_canh talismans (stored via it.template == "pha_canh").
	var env_held: Dictionary = s.templates.env_from_ctx(s.event_context())
	assert_true(_EventConditions.evaluate({"type": "has_item", "value": "pha_canh"}, env_held, s.gd, s.db),
		"has_item matches it.template == 'pha_canh'")
	assert_near(_EventConditions.effective_weight(chi_diem, env_held, s.gd, s.db), 7.5, 1e-6,
		"holding pha_canh halves co_duyen_chi_diem weight 15 -> 7.5")

	# Remove all pha_canh talismans and leave talisman_used == false -> full base weight 15.0.
	for it in s.db.items_of(s.player.id).duplicate():
		if str(it.get("template", "")) == "pha_canh":
			s.db.remove("items", str(it.id))
	s.player.talisman_used = false
	var env_none: Dictionary = s.templates.env_from_ctx(s.event_context())
	assert_false(_EventConditions.evaluate({"type": "has_item", "value": "pha_canh"}, env_none, s.gd, s.db),
		"has_item false after removing pha_canh")
	assert_false(_EventConditions.evaluate({"type": "talisman_used", "value": true}, env_none, s.gd, s.db),
		"talisman_used false")
	assert_near(_EventConditions.effective_weight(chi_diem, env_none, s.gd, s.db), 15.0, 1e-6,
		"neither holding nor used pha_canh -> weight 15.0")

	# Set talisman_used == true (even without sync_player!) -> weight halves to 7.5.
	s.player.talisman_used = true
	var env_used: Dictionary = s.templates.env_from_ctx(s.event_context())
	assert_true(_EventConditions.evaluate({"type": "talisman_used", "value": true}, env_used, s.gd, s.db),
		"talisman_used evaluates true from live Character")
	assert_near(_EventConditions.effective_weight(chi_diem, env_used, s.gd, s.db), 7.5, 1e-6,
		"talisman_used == true halves co_duyen_chi_diem weight 15 -> 7.5")

	# Verify has_insight condition tracks live Character.has_insight.
	s.player.has_insight = false
	assert_true(_EventConditions.evaluate({"type": "has_insight", "value": false}, s.templates.env_from_ctx(s.event_context()), s.gd, s.db),
		"has_insight == false matches")
	s.player.has_insight = true
	assert_true(_EventConditions.evaluate({"type": "has_insight", "value": true}, s.templates.env_from_ctx(s.event_context()), s.gd, s.db),
		"has_insight == true matches")


func test_ac2_plan_herb_honors_overridden_age_search_cap_and_validator_warning_text() -> void:
	# Override plan_herb_age_search_cap to 7.0 in a cloned GameData and verify EventResolver stops at 7.0.
	var custom_gd := _mutable_game_data_with_edges_override(func(doc: Dictionary) -> void:
		doc.player["plan_herb_age_search_cap"] = 7.0
	)
	var s := _session(true, "tho_nguyen", 4242, custom_gd)
	_to_bottleneck(s, 0)
	# Give the 2 main herbs so plan_herb hits the Fire companion element search loop (needs value 11, which normally exceeds 7y).
	for it in s.db.items_of(s.player.id).duplicate():
		if str(it.get("kind", "")) == "herb":
			s.db.remove("items", str(it.id))
	for _k in 2:
		var hm: Dictionary = s.items.herb("hoang_tinh_sam", 40.0)
		hm["owner_id"] = s.player.id
		s.db.add("items", hm)

	var ev := {
		"title": "Test Plan Herb",
		"text": "Body",
		"place_id": s.player.location_id,
		"source": "test:plan_herb",
		"requires_edge": true,
		"choices": [
			{"label": "Take", "check": {"type": "none"}, "always": [], "success": {"text": "Ok", "effects": [{"type": "plan_herb"}]}, "failure": {"text": "Ok", "effects": []}},
			{"label": "Leave", "check": {"type": "none"}, "always": [], "success": {"text": "Bye", "effects": []}, "failure": {"text": "Bye", "effects": []}},
		],
	}
	var r: Dictionary = s.resolver.resolve(s.player, s.sheet(), s.rng, ev, 0)
	assert_true(bool(r.get("co_duyen_granted", false)), "plan_herb sets co_duyen_granted == true")
	assert_eq(Array(r.items).size(), 1, "plan_herb granted 1 companion herb")
	var granted: Dictionary = s.db.get_record("items", str(r.items[0]))
	assert_near(float(granted.get("age", 0.0)), 7.0, 1e-6, "plan_herb stops at overridden plan_herb_age_search_cap (7.0)")

	# EventValidator warning text on disallowed co_duyen_effects.
	var plain := _session(false)
	var raw_bad := {
		"title": "Disallowed Gift",
		"text": "Should drop breakthrough_pill when edge is false.",
		"choices": [
			{"label": "Take", "check": {"type": "none"}, "always": [], "success": {"text": "Ok", "effects": [{"type": "breakthrough_pill"}]}},
			{"label": "Leave", "check": {"type": "none"}, "always": [], "success": {"text": "Bye", "effects": []}},
		],
	}
	var norm: Dictionary = plain.validator.normalize(raw_bad, plain.event_context(), plain.rng, "test:bad")
	assert_true(bool(norm.ok), "event normalizes with gift dropped")
	var warns: Array = Array(norm.warnings)
	assert_true(warns.any(func(w): return str(w).contains("is a cơ duyên gift (requires edge, bottleneck, and remaining realm allowance); dropped")),
		"validator emits updated realm-allowance warning: %s" % str(warns))
	assert_false(warns.any(func(w): return str(w).contains("once per realm")),
		"validator warning must never say 'once per realm': %s" % str(warns))


# ================================================================================================
# AC-3: Q1 Channels 1 & 2 (pulse_chance, legacy fallback, player & lightweight NPC pulse weights)
# ================================================================================================

func test_ac3_channel1_engine_and_legacy_fallback_floor() -> void:
	# 1. EventEngine.pulse_chance directly at danger 1 (p_base + p_danger = 0.18), bottleneck, edge=true, left=1.
	var s := _session(true, "tho_nguyen")
	_to_bottleneck(s, 0)
	var p_d1 := {"danger": 1}

	var sh_0 := StatSheet.new()
	assert_near(s.event_engine.pulse_chance(s.player, sh_0, p_d1, 0.0, true, 1), 0.43, 1e-6, "engine cd=0 -> 0.43")
	var sh_100 := StatSheet.new()
	sh_100.add_mod("test", "co_duyen_pct", 100.0)
	assert_near(s.event_engine.pulse_chance(s.player, sh_100, p_d1, 0.0, true, 1), 0.68, 1e-6, "engine cd=+100 -> 0.68")
	var sh_neg := StatSheet.new()
	sh_neg.add_mod("test", "co_duyen_pct", -150.0)
	assert_near(s.event_engine.pulse_chance(s.player, sh_neg, p_d1, 0.0, true, 1), 0.18, 1e-6, "engine cd=-150 -> floored at 0.18")

	# 2. GameSession legacy fallback (event_engine == null) across co_duyen_pct in {0, +100, -150}.
	var neg_gd := _mutable_game_data_with_edges_override(func(doc: Dictionary) -> void:
		doc.perks.append({"id": "test_cursed_cd", "name": "Cursed", "desc": "test", "effects": [{"stat": "co_duyen_pct", "value": -150}]})
	)
	for case in [
		{"perk": "tho_nguyen", "gd": null, "expected": 0.43, "label": "legacy cd=0 -> 0.43"},
		{"perk": "thien_do_ky_duyen", "gd": null, "expected": 0.68, "label": "legacy cd=+100 -> 0.68"},
		{"perk": "test_cursed_cd", "gd": neg_gd, "expected": 0.18, "label": "legacy cd=-150 -> floored at 0.18"},
	]:
		var ls := _session(true, str(case.perk), 4242, case.gd)
		_to_bottleneck(ls, 0)
		ls.db.get_record("places", ls.player.location_id)["danger"] = 1
		ls.event_engine = null
		assert_near(ls._legacy_pulse_chance(0.0), float(case.expected), 1e-6, str(case.label))


func test_ac3_channel2_effective_weight_player_and_non_pulse_isolation() -> void:
	var gd := game_data()
	var tagged_pulse := {"id": "p_cd", "kind": "pulse", "weight": 10, "tags": ["co_duyen"]}
	var untagged_pulse := {"id": "p_plain", "kind": "pulse", "weight": 10, "tags": []}
	var hook_cd := {"id": "h_cd", "kind": "hook", "hook": "on_arrive", "weight": 10, "tags": ["co_duyen"]}
	var story_cd := {"id": "s_cd", "kind": "story", "weight": 10, "tags": ["co_duyen"]}

	for row in [
		{"cd": 0.0, "tagged": 10.0, "label": "cd=0"},
		{"cd": 100.0, "tagged": 20.0, "label": "cd=+100 (away from bottleneck)"},
		{"cd": -150.0, "tagged": 1.0, "label": "cd=-150 clamped at f_lo=0.1"},
		{"cd": 1500.0, "tagged": 100.0, "label": "cd=+1500 clamped at f_hi=10.0"},
	]:
		var env := {"root": {"at_bottleneck": false}, "co_duyen_pct": float(row.cd), "extra": {"at_bottleneck": false}}
		assert_near(_EventConditions.effective_weight(tagged_pulse, env, gd, null), float(row.tagged), 1e-6, "tagged pulse %s" % str(row.label))
		assert_near(_EventConditions.effective_weight(untagged_pulse, env, gd, null), 10.0, 1e-6, "untagged pulse stays 10.0 at %s" % str(row.label))
		assert_near(_EventConditions.effective_weight(hook_cd, env, gd, null), 10.0, 1e-6, "hook with co_duyen tag stays 10.0 at %s" % str(row.label))
		assert_near(_EventConditions.effective_weight(story_cd, env, gd, null), 10.0, 1e-6, "story with co_duyen tag stays 10.0 at %s" % str(row.label))

	# Verify EventContext.build() -> EventTemplateSource.env_from_ctx() forwards co_duyen_pct == 100.0 for thien_do_ky_duyen.
	var s := _session(true, "thien_do_ky_duyen")
	var ctx: Dictionary = s.event_context()
	assert_near(float(ctx.get("co_duyen_pct", 0.0)), 100.0, 1e-6, "EventContext.build populates co_duyen_pct == 100.0")
	var env_p: Dictionary = s.templates.env_from_ctx(ctx)
	assert_near(float(env_p.get("co_duyen_pct", 0.0)), 100.0, 1e-6, "env_from_ctx forwards co_duyen_pct == 100.0")
	assert_near(_EventConditions.effective_weight(tagged_pulse, env_p, s.gd, s.db), 20.0, 1e-6, "live player env scales tagged pulse to 20.0 away from bottleneck")


func test_ac3_channel2_lightweight_npc_co_duyen_pct_and_single_npc_event() -> void:
	var s := _session(false)
	var npc_lucky := {
		"id": "npc_lucky_t3",
		"name": "Hữu Duyên",
		"alive": true,
		"realm_index": 0,
		"stage": 0,
		"location_id": s.player.location_id,
		"sect_id": "",
		"thien_phu": {"khi_van": 50},
		"npc_traits": {"talent": [{"id": "lucky", "tier": 3}]},
		"perks": [],
	}
	var npc_unlucky := {
		"id": "npc_unlucky_t3",
		"name": "Bạc Phúc",
		"alive": true,
		"realm_index": 0,
		"stage": 0,
		"location_id": s.player.location_id,
		"sect_id": "",
		"thien_phu": {"khi_van": 50},
		"npc_traits": {"talent": [{"id": "unlucky", "tier": 3}]},
		"perks": [],
	}
	var npc_blessed := npc_lucky.duplicate(true)
	npc_blessed["perks"] = ["thien_do_ky_duyen"]

	assert_near(EventEngine.npc_co_duyen_pct(s.gd, npc_lucky), 14.0, 1e-6, "lucky T3 NPC -> +14.0 co_duyen_pct")
	assert_near(EventEngine.npc_co_duyen_pct(s.gd, npc_unlucky), -12.0, 1e-6, "unlucky T3 NPC -> -12.0 co_duyen_pct")
	assert_near(EventEngine.npc_co_duyen_pct(s.gd, npc_blessed), 114.0, 1e-6, "lucky T3 + thien_do_ky_duyen -> +114.0 co_duyen_pct")

	# Verify _run_single_npc_event wires npc_co_duyen_pct into env -> effective_weight cleanly.
	s.db.put("people", npc_lucky)
	var npc_cd_tpl := {
		"id": "test_npc_cd_pulse",
		"kind": "pulse",
		"npc_capable": true,
		"weight": 10,
		"tags": ["co_duyen"],
		"place_kinds": ["any"],
		"title": "Cơ duyên NPC",
		"text": "Nội dung.",
		"log": "{root} gặp duyên.",
		"choices": [
			{"label": "Nhận", "check": {"type": "none"}, "always": [], "success": {"text": "Xong.", "effects": []}},
			{"label": "Bỏ", "check": {"type": "none"}, "always": [], "success": {"text": "Xong.", "effects": []}},
		],
	}
	var npc_res: Dictionary = s.event_engine._run_single_npc_event(npc_lucky, [npc_cd_tpl], s.year, s.season, s.season_index(), 4242, s.player.id)
	assert_true(bool(npc_res.get("ok", false)), "_run_single_npc_event resolves cleanly with lightweight NPC co_duyen_pct")


# ================================================================================================
# AC-4: Q1 Channel 3 Travel & Map Discovery Multiplier, Monotonicity, Identity, False-Clue Parity
# ================================================================================================

func test_ac4_discovery_effective_detect_monotonicity_identity_and_bounds() -> void:
	var gd := game_data()

	# (1) DS = 135, H = 300 (p_detect = 0.310345): 0 and -50 stay 0.310345; +100 -> 0.465517.
	assert_near(Discovery.effective_detect(gd, 135.0, 300.0, 0.0), 0.310345, 1e-6, "DS=135,H=300 cd=0")
	assert_near(Discovery.effective_detect(gd, 135.0, 300.0, -50.0), 0.310345, 1e-6, "DS=135,H=300 cd=-50 floored at 1.0x")
	assert_near(Discovery.effective_detect(gd, 135.0, 300.0, 100.0), 0.465517, 1e-6, "DS=135,H=300 cd=+100 -> 1.5x")

	# (2) DS = 6525, H = 200 (p_detect = 0.970260 < 0.99): +400 clamps to 0.99 < 1.0.
	var p_cap_case: float = Discovery.effective_detect(gd, 6525.0, 200.0, 400.0)
	assert_near(p_cap_case, 0.99, 1e-6, "DS=6525,H=200 cd=+400 clamps to 0.99")
	assert_true(p_cap_case < 1.0, "boosted detection strictly < 1.0")

	# (3) DS = 6525, H = 50 (p_detect = 0.992395 > 0.99): 0, +1, +400 ALL yield exact 0.992395 < 1.0 (monotone, never drops to 0.99).
	var p_hi_0: float = Discovery.effective_detect(gd, 6525.0, 50.0, 0.0)
	var p_hi_1: float = Discovery.effective_detect(gd, 6525.0, 50.0, 1.0)
	var p_hi_400: float = Discovery.effective_detect(gd, 6525.0, 50.0, 400.0)
	assert_near(p_hi_0, 0.992395, 1e-6, "DS=6525,H=50 cd=0 exact identity")
	assert_near(p_hi_1, 0.992395, 1e-6, "DS=6525,H=50 cd=+1 never drops to 0.99")
	assert_near(p_hi_400, 0.992395, 1e-6, "DS=6525,H=50 cd=+400 never drops to 0.99")
	assert_true(p_hi_0 <= p_hi_1 and p_hi_1 <= p_hi_400 and p_hi_400 < 1.0, "monotone non-decreasing and strictly < 1.0")

	# (4) DS = 0 yields 0.0 across all co_duyen_pct values.
	assert_eq(Discovery.effective_detect(gd, 0.0, 300.0, 0.0), 0.0, "DS=0 cd=0 -> 0.0")
	assert_eq(Discovery.effective_detect(gd, 0.0, 300.0, 100.0), 0.0, "DS=0 cd=+100 -> 0.0")
	assert_eq(Discovery.effective_detect(gd, 0.0, 300.0, 400.0), 0.0, "DS=0 cd=+400 -> 0.0")

	# (5) Default 0-arg omission on search_chance matches explicit co_duyen_pct = 0.0 bit-for-bit,
	#     and +100 matches Formula F with p_detect_eff = 0.465517.
	var slip := {"kind": "jade_slip", "quality": 1.0}
	var sc_omit: float = Discovery.search_chance(gd, slip, 135.0, 300.0, 1.0, 0, 1.0)
	var sc_zero: float = Discovery.search_chance(gd, slip, 135.0, 300.0, 1.0, 0, 1.0, 0.0)
	assert_eq(sc_omit, sc_zero, "omitting co_duyen_pct matches 0.0 bit-for-bit")
	var sc_100: float = Discovery.search_chance(gd, slip, 135.0, 300.0, 1.0, 0, 1.0, 100.0)
	var expected_100: float = 1.0 - exp(-1.0 * 18.0 * float(2 * MapKnowledge.sight_radius(gd, 135.0) + 1) * (135.0 / 435.0 * 1.5) / 400.0)
	assert_near(sc_100, expected_100, 1e-6, "search_chance(+100) uses boosted p_detect_eff")
	assert_true(sc_100 > sc_zero, "search_chance(+100) strictly exceeds search_chance(0)")


func test_ac4_discovery_search_false_clue_parity_and_check_path_boost() -> void:
	var s := _session(true, "thien_do_ky_duyen")
	var region: String = str(s.db.get_record("places", s.player.location_id).region_id)
	var slot: String = ""
	var secret_slot: String = ""
	var secret_tile: Vector2i = Vector2i.ZERO
	for k in Discovery.ledger(s.db):
		var roll: Dictionary = Discovery.ledger(s.db)[k]
		if slot == "" and str(roll.get("family", "")) == "slot":
			slot = str(k)
		if secret_slot == "" and roll.has("tile") and not roll.has("place_id"):
			secret_slot = str(k)
			secret_tile = Vector2i(int(roll.tile[0]), int(roll.tile[1]))
	assert_true(slot != "", "found a hidden slot in ledger")

	# False-clue parity under +100 co_duyen_pct: shown percentage matches real clue identically, and exceeds 0.0 display.
	var lines_by_flag := {}
	for is_false in [true, false]:
		s.knowledge.clues = [{"slot": slot, "kind": "rumour", "region": region, "quality": 0.8, "false": is_false}]
		var r := RandomNumberGenerator.new()
		r.seed = 99
		var res: Dictionary = Discovery.search(s.gd, s.db, s.knowledge, r, s.player, 50.0, 1.0, region, s.year, s.season, 100.0)
		lines_by_flag[is_false] = res.lines
	assert_eq(lines_by_flag[true], lines_by_flag[false], "false clue displays exact same boosted percentage as real clue under +100 co_duyen_pct")

	var r0 := RandomNumberGenerator.new()
	r0.seed = 99
	s.knowledge.clues = [{"slot": slot, "kind": "rumour", "region": region, "quality": 0.8, "false": true}]
	var res_zero: Dictionary = Discovery.search(s.gd, s.db, s.knowledge, r0, s.player, 50.0, 1.0, region, s.year, s.season, 0.0)
	assert_true(lines_by_flag[true] != res_zero.lines, "boosted +100 shown percentage differs from unboosted 0.0 shown percentage")

	# check_path: 0 draws at DS = 0.0 (ADR-0002), and +100 co_duyen_pct lifts find rate over fixed seeds.
	if secret_slot != "":
		var r_zero_ds := RandomNumberGenerator.new()
		r_zero_ds.seed = 12345
		var state_before: int = r_zero_ds.state
		s.knowledge.found.erase(secret_slot)
		Discovery.check_path(s.gd, s.db, s.knowledge, r_zero_ds, s.player, 0.0, [secret_tile], false, s.year, s.season, 100.0)
		assert_eq(r_zero_ds.state, state_before, "check_path consumes 0 RNG draws when DS == 0.0 (p == 0.0)")

		var hits_0: int = 0
		var hits_100: int = 0
		for seed_i in 100:
			var r_a := RandomNumberGenerator.new()
			r_a.seed = 1000 + seed_i
			s.knowledge.found.erase(secret_slot)
			var la: Array = Discovery.check_path(s.gd, s.db, s.knowledge, r_a, s.player, 135.0, [secret_tile], false, s.year, s.season, 0.0)
			if not la.is_empty():
				hits_0 += 1
			var r_b := RandomNumberGenerator.new()
			r_b.seed = 1000 + seed_i
			s.knowledge.found.erase(secret_slot)
			var lb: Array = Discovery.check_path(s.gd, s.db, s.knowledge, r_b, s.player, 135.0, [secret_tile], false, s.year, s.season, 100.0)
			if not lb.is_empty():
				hits_100 += 1
		assert_true(hits_100 > hits_0, "check_path finds more secrets at +100 co_duyen_pct (%d vs %d)" % [hits_100, hits_0])
