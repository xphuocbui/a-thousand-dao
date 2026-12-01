extends DaoTestSuite
## M2 Guidance Layer Story 003 (m2-gd-003):
## Q4a Foreseen 24-trial off-thread fight odds (W6 opts, Alarm Array raw_sit Side A/B parity,
## Wilson bounds, _read_cache), Ambush/Blind Qualitative #44 Rating Bands (0 trial fights,
## non-spoiler W6 enemy talisman caution), and Q4b Dual Formation Diagram Presets
## (SAVE_VERSION = 3 migration, diagram_always, panel_payload/build_sig, Advisor alerts).

const _BackgroundCall := preload("res://src/ui/turn/background_call.gd")


class CountingCombatService:
	extends CombatService
	var calls: int = 0

	func _init(constants: CombatConstants) -> void:
		super._init(constants)

	func resolve(req: FightRequest) -> FightResult:
		calls += 1
		return super.resolve(req)


static var _gd_light: GameData
static var _base_save_json: String = ""


static func _light_gd() -> GameData:
	if _gd_light == null:
		_gd_light = GameData.load_from("res://assets/data")
		_gd_light.world_gen().people.world_cultivators = 60
		_gd_light.world_gen().people.world_cultivators_min = 0
		var rk: Dictionary = _gd_light.file("combat_rankings")
		rk["enabled"] = true
		rk["season_fight_budget"] = 120
		rk["worldgen_fight_budget"] = 40
	return _gd_light


func _session() -> GameSession:
	var gd := _light_gd()
	if _base_save_json == "":
		var llm0 := LlmService.new(gd)
		llm0.enabled = false
		var s0 := GameSession.new(gd, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(9043, {"mode": "roll", "name": "Hàn Lập Q4", "gender": "male", "origin": "tan_tu"})
		s0.pending_event = {}
		_base_save_json = JSON.stringify(s0.to_dict(), "", false, true)
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var lr: Dictionary = s.load_dict(JSON.parse_string(_base_save_json))
	assert_true(bool(lr.ok), "fixture session loaded cleanly")
	s.pending_event = {}
	return s


func _install_counter(s: GameSession) -> CountingCombatService:
	var svc := CountingCombatService.new(CombatConstants.from_game_data(s.gd))
	s.resolver._service = svc
	return svc


func _make_fe_rival(s: GameSession, rating_val: float = 21350.0, with_rating: bool = true) -> String:
	var eid: String = s.builds.create_person(s.rng, {
		"realm_index": 1,
		"stage": 1,
		"archetype": "kiem_tu",
		"location_id": s.player.location_id,
	})
	if with_rating:
		s.db.put(RatingService.TABLE, {
			"id": eid,
			"base": rating_val,
			"offset": 0.0,
			"n": 8,
			"state": RatingService.RATED,
			"realm": 1,
			"version": str(s.ratings.knob("data_version")),
			"sig": s.ratings.build_sig(s.db.get_record("people", eid)),
			"seeds": {"season": -1, "counts": {}},
		})
	else:
		s.db.remove(RatingService.TABLE, eid)
	return eid


func _set_player_fe(s: GameSession, rating_val: float = 21500.0) -> void:
	s.player.realm_index = 1
	s.player.stage = 1
	s.player.level = int(Ladder.band(s.gd, 1)[0])
	s.player.linh_thach = 5000
	s.sync_player()
	s.db.put(RatingService.TABLE, {
		"id": s.player.id,
		"base": rating_val,
		"offset": 0.0,
		"n": 8,
		"state": RatingService.RATED,
		"realm": 1,
		"version": str(s.ratings.knob("data_version")),
		"sig": s.ratings.build_sig(s.db.get_record("people", s.player.id)),
		"seeds": {"season": -1, "counts": {}},
	})


func _make_combat_event(ev_id: String, enemy_id: String, situation: String, ground_tags: Array = []) -> Dictionary:
	return {
		"id": ev_id,
		"title": "Quyết đấu %s" % situation,
		"text": "Gặp đối thủ.",
		"place_id": "",
		"npc_id": enemy_id,
		"choices": [
			{
				"label": "Ứng chiến",
				"check": {
					"type": "combat",
					"enemy": enemy_id,
					"situation": situation,
					"ground_tags": ground_tags.duplicate(),
				},
				"always": [],
				"success": {"text": "Thắng.", "effects": []},
				"failure": {"text": "Thua.", "effects": []},
			},
		],
	}


func _find_prep_talisman_template(gd: GameData, want_use: String) -> String:
	var tcfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	for tdef in Array(tcfg.get("talismans", [])):
		if tdef is Dictionary:
			var d: Dictionary = tdef as Dictionary
			if str(d.get("category", "")) == "fight_prep" and str(d.get("use", "")) == want_use:
				if str(Dictionary(d.get("fight_payload", {})).get("scope_gate", "")) == "":
					return str(d.get("id", ""))
	return ""


func _add_talisman(s: GameSession, owner_id: String, tpl_id: String, tier: int = 1, qty: int = 3) -> String:
	var it: Dictionary = s.items.talisman(tpl_id, qty)
	it["owner_id"] = owner_id
	it["tier"] = tier
	return s.db.add("items", it)


func _add_phu_bao(s: GameSession, owner_id: String) -> String:
	var it: Dictionary = {
		"kind": "talisman",
		"template": "phu_bao_test",
		"name": "Kiếm Quang Phù Bảo",
		"owner_id": owner_id,
		"is_phu_bao": true,
		"tier": 2,
		"charges": 3,
		"max_charges": 3,
		"sealed_art_id": "sword_slash",
		"sealed_element": "kim",
		"blind_auto_arm": false,
		"qty": 1,
	}
	return s.db.add("items", it)


# --- AC-1: Foreseen 24-trial off-thread odds, cache, W6 opts, Wilson bounds, Alarm Array Side A/B parity ---

func test_ac1_foreseen_24_trial_off_thread_cache_w6_opts_and_wilson_bounds() -> void:
	var s := _session()
	_set_player_fe(s, 21500.0)
	var enemy_id: String = _make_fe_rival(s, 21350.0, true)

	# Give player owned offense/defense prep talismans + a slotted Phù Bảo for W6 opts toggles
	var off_tpl: String = _find_prep_talisman_template(s.gd, "prep_offense")
	var def_tpl: String = _find_prep_talisman_template(s.gd, "prep_defense")
	assert_true(off_tpl != "", "catalogue has an offense fight_prep talisman")
	assert_true(def_tpl != "", "catalogue has a defense fight_prep talisman")
	var off_iid: String = _add_talisman(s, s.player.id, off_tpl, 1, 2)
	var def_iid: String = _add_talisman(s, s.player.id, def_tpl, 1, 2)
	var pb_iid: String = _add_phu_bao(s, s.player.id)
	s.player.slotted_phu_bao = {"item_id": pb_iid, "guard_spec": [], "blind_auto_arm": false, "free_slot": false}
	s.sync_player()

	var counter := _install_counter(s)
	var ev: Dictionary = _make_combat_event("ev_q4_foreseen", enemy_id, "foreseen")
	ev["place_id"] = s.player.location_id

	# 1. Event activation inside BackgroundCall turn job precomputes Foreseen 24-trial preview off-thread!
	var bg_turn := _BackgroundCall.new()
	assert_true(bg_turn.start(func() -> Dictionary:
		return s.run(func() -> Dictionary:
			s._activate_engine_event(ev)
			return {"ok": true, "lines": []})
	), "turn BackgroundCall started")
	var turn_res: Variant = bg_turn.finish()
	assert_true(turn_res is Dictionary and bool((turn_res as Dictionary).get("ok", false)), "turn BackgroundCall finished cleanly")
	assert_eq(counter.calls, 24, "turn BackgroundCall precomputed exactly 24 Foreseen trial fights off-thread")

	var dict_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	# 2. Main-thread read hits _read_cache -> 0 additional CombatService calls!
	var p1: Dictionary = Advisor.event_choice_preview(s, s.pending_event, 0)
	assert_eq(counter.calls, 24, "repeated read within same (state_revision, choice_key, preset_hash) hits _read_cache")
	assert_eq(str(p1.mode), "trial_fights")
	assert_eq(int(p1.samples), 24)
	assert_true(float(p1.chance) >= 0.0 and float(p1.chance) <= 1.0)
	var expected_ci: float = 0.0 if (int(p1.wins) == 0 or int(p1.wins) == 24) else clampf(1.96 * sqrt(float(p1.chance) * (1.0 - float(p1.chance)) / 24.0), 0.0, 0.50)
	assert_near(float(p1.ci_half_width), expected_ci, 1e-6, "CI_95 matches F3")
	assert_eq(int(p1.wilson_floor_pct), 4, "Wilson floor is 4% at N=24")
	assert_eq(int(p1.wilson_ceil_pct), 96, "Wilson ceiling is 96% at N=24")
	assert_eq(str(p1.display_key), "odds.foreseen.trial")

	# Mutating returned copy must not corrupt _read_cache
	p1["chance"] = -999.0
	var p1_again: Dictionary = Advisor.event_choice_preview(s, s.pending_event, 0)
	assert_true(float(p1_again.chance) >= 0.0, "_read_cache returns deep copies immune to caller mutation")
	assert_eq(counter.calls, 24, "deep-copy cache hit runs 0 trials")

	# 3. Toggling W6 Fight Preparation overrides via BackgroundCall changes preset_hash & recomputes deterministically!
	var ov_opts := {
		"prep_offense_id": off_iid,
		"prep_defense_id": def_iid,
		"phu_bao_armed": true,
	}
	var bg_prev := _BackgroundCall.new()
	assert_true(bg_prev.start(s.preview_event_choice_job(0, ov_opts)), "BackgroundCall preview job started")
	var p2: Dictionary = bg_prev.finish() as Dictionary
	assert_eq(counter.calls, 48, "changed W6 preset_hash missed stale cache and ran 24 fresh trials off-thread")
	assert_true(str(p2.preset_hash) != str(p1_again.preset_hash), "W6 overrides change preset_hash")
	assert_true(int(p2.seed_odds) != int(p1_again.seed_odds), "W6 overrides change keyed seed_odds")
	assert_eq(int(p2.samples), 24)

	# Repeated read with same W6 overrides hits _read_cache cleanly
	var p2_cached: Dictionary = Advisor.event_choice_preview(s, s.pending_event, 0, ov_opts)
	assert_eq(counter.calls, 48, "repeat read with identical W6 overrides hits _read_cache")
	assert_near(float(p2_cached.chance), float(p2.chance), 1e-9, "cached W6 preview matches off-thread result")

	# Bitwise-identical session.to_dict() and rng.state across all reads & off-thread preview jobs
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), dict_before, "to_dict() bitwise identical after Foreseen previews")
	assert_eq(s.rng.state, rng_before, "session.rng.state bitwise identical after Foreseen previews")

	# 4. Backward-compatible 5-arg EventResolver.fight_odds still works cleanly
	var foe_char := Character.from_dict(s.db.get_record("people", enemy_id).duplicate(true))
	var fo_5arg: Dictionary = s.resolver.fight_odds(s.player, s.sheet(), foe_char, FightRequest.Situation.FORESEEN, [])
	assert_true(bool(fo_5arg.ran) and int(fo_5arg.samples) == 24, "5-arg fight_odds backward compatibility preserved")

	# 5. F3 Wilson continuity & CI_95 edge cases (wins == 0 and wins == 24 -> CI_95 == 0.0, no NaN, <4% / >96%)
	var f_zero: Dictionary = EventResolver.format_trial_odds(0, 24)
	assert_false(is_nan(float(f_zero.ci_half_width)), "wins == 0 CI_95 is not NaN")
	assert_near(float(f_zero.ci_half_width), 0.0, 1e-9, "wins == 0 CI_95 == 0.0")
	assert_eq(str(f_zero.display_pct), "<4%", "wins == 0 displays <4%")
	var f_all: Dictionary = EventResolver.format_trial_odds(24, 24)
	assert_false(is_nan(float(f_all.ci_half_width)), "wins == 24 CI_95 is not NaN")
	assert_near(float(f_all.ci_half_width), 0.0, 1e-9, "wins == 24 CI_95 == 0.0")
	assert_eq(str(f_all.display_pct), ">96%", "wins == 24 displays >96%")
	var f_mid: Dictionary = EventResolver.format_trial_odds(12, 24)
	assert_near(float(f_mid.ci_half_width), 1.96 * sqrt(0.25 / 24.0), 1e-6, "wins == 12/24 CI_95 == 0.200")
	s.shutdown()


func test_ac1_alarm_array_raw_sit_side_a_foreseen_side_b_ambush_parity() -> void:
	var s := _session()
	_set_player_fe(s, 21500.0)
	s.player.location_id = s.player.home_id
	s.player.formations["canh_gioi_tran"] = 1
	s.sync_player()

	# Create enemy with an active combat diagram so Side B share (0.7 in AMBUSH vs 1.0 in FORESEEN) is observable
	var enemy_id: String = _make_fe_rival(s, 21350.0, true)
	var enemy_rec: Dictionary = s.db.get_record("people", enemy_id)
	var diag_id: String = str(Diagrams.cfg(s.gd).starter)
	enemy_rec["diagram"] = {"id": diag_id, "level": 1, "placement": [], "lay": true}
	enemy_rec["linh_thach"] = 5000
	s.db.put("people", enemy_rec)

	# Note: NO retired "own_abode" ground tag passed — active canh_gioi_tran at player.home_id steps Side A up!
	var ev_ambush: Dictionary = _make_combat_event("ev_alarm_ambush", enemy_id, "ambush", [])
	ev_ambush["place_id"] = s.player.home_id
	s.pending_event = ev_ambush
	var counter := _install_counter(s)

	var prev: Dictionary = Advisor.event_choice_preview(s, ev_ambush, 0)
	assert_eq(str(prev.mode), "trial_fights", "Alarm Array steps AMBUSH -> FORESEEN so 24 trials run")
	assert_eq(counter.calls, 24, "24 Foreseen trials executed")
	assert_true(bool(prev.alarm_stepped), "alarm_stepped == true")
	assert_eq(int(prev.sit_a), FightRequest.Situation.FORESEEN, "Side A compiled at FORESEEN")
	assert_eq(int(prev.sit_b), FightRequest.Situation.AMBUSH, "Enemy Side B stayed strictly at raw_sit AMBUSH")
	assert_true(bool(prev.preset_a.laid), "Player Side A laid Foreseen preset (100% share)")
	assert_near(float(prev.preset_a.share), 1.0, 1e-6, "Player Side A share == 1.0")
	assert_true(bool(prev.preset_b.applied), "Enemy Side B diagram compiled")
	assert_false(bool(prev.preset_b.laid), "Enemy Side B NOT laid under AMBUSH")
	assert_near(float(prev.preset_b.share), 0.7, 1e-6, "Enemy Side B compiled at 0.7x AMBUSH carried share")

	# Verify exact parity against real EventResolver.fight_check resolution!
	var foe_char := Character.from_dict(s.db.get_record("people", enemy_id).duplicate(true))
	var real_r: Dictionary = s.resolver.fight_check(s.player, s.sheet(), foe_char, s.rng, FightRequest.Situation.AMBUSH, [])
	assert_true(bool(real_r.ran), "real fight_check ran")
	assert_eq(int(s.resolver.last_fight_request.situation_a), int(prev.sit_a), "Side A situation parity")
	assert_eq(int(s.resolver.last_fight_request.situation_b), int(prev.sit_b), "Side B situation parity")
	assert_near(float(s.resolver.last_fight_request.diagram_b.share), float(prev.preset_b.share), 1e-6, "Enemy Side B diagram share parity (0.7x)")
	assert_eq(bool(s.resolver.last_fight_request.diagram_b.laid), bool(prev.preset_b.laid), "Enemy Side B laid parity (false)")

	# Edge case: BLIND at own abode with active Alarm Array steps BLIND -> AMBUSH (still 0 trial fights!)
	var ev_blind: Dictionary = _make_combat_event("ev_alarm_blind", enemy_id, "blind", [])
	ev_blind["place_id"] = s.player.home_id
	var calls_before_blind: int = counter.calls
	var prev_blind: Dictionary = Advisor.event_choice_preview(s, ev_blind, 0)
	assert_eq(counter.calls, calls_before_blind, "BLIND stepped to AMBUSH still runs 0 trial fights")
	assert_true(bool(prev_blind.alarm_stepped), "BLIND at home with Alarm Array sets alarm_stepped == true")
	assert_eq(int(prev_blind.sit_a), FightRequest.Situation.AMBUSH, "Side A stepped BLIND -> AMBUSH")
	assert_eq(int(prev_blind.sit_b), FightRequest.Situation.BLIND, "Side B stayed BLIND")
	assert_eq(str(prev_blind.mode), "qualitative_band")
	assert_near(float(prev_blind.chance), -1.0, 1e-6, "stepped AMBUSH hides % (chance == -1.0)")

	# Edge case: dormant canh_gioi_tran (CaveAbode.eff_level == 0) must NOT step up!
	var home_p: Dictionary = s.db.get_record("places", s.player.home_id)
	var qi: Dictionary = Dictionary(home_p.get("qi", {}))
	var hrec: Dictionary = CaveAbode.home_rec(qi, s.player.id)
	var dorm: Array = Array(hrec.get("dormant", [])).duplicate()
	dorm.append("f:canh_gioi_tran")
	hrec["dormant"] = dorm
	s.db.put("places", home_p)
	s._bump_state_revision()
	var calls_before_dormant: int = counter.calls
	var prev_dormant: Dictionary = Advisor.event_choice_preview(s, ev_ambush, 0)
	assert_eq(counter.calls, calls_before_dormant, "dormant Alarm Array runs 0 trial fights on AMBUSH")
	assert_false(bool(prev_dormant.alarm_stepped), "dormant Alarm Array does not step up")
	assert_eq(int(prev_dormant.sit_a), FightRequest.Situation.AMBUSH)
	assert_eq(str(prev_dormant.mode), "qualitative_band")
	s.shutdown()


# --- AC-2: Ambush/Blind qualitative #44 rating bands & W6 non-spoiler enemy talisman caution ---

func test_ac2_ambush_blind_qualitative_bands_zero_trials_and_w6_enemy_caution() -> void:
	var s := _session()
	var cp_cfg: Dictionary = Dictionary(s.gd.file("session_advisor").get("combat_preview", {}))
	assert_near(float(cp_cfg.get("ambush_elo_shift", 0.0)), -120.0, 1e-6, "data-driven ambush_elo_shift == -120")
	assert_near(float(cp_cfg.get("blind_elo_shift", 0.0)), -200.0, 1e-6, "data-driven blind_elo_shift == -200")
	assert_eq(Array(cp_cfg.get("combat_bands", [])).size(), 4, "data-driven combat_bands has 4 cutoffs")

	# Move player away from home so no abode Alarm Array interferes
	var away_id: String = ""
	for pl in s.db.all("places"):
		if str(pl.id) != s.player.home_id:
			away_id = str(pl.id)
			break
	assert_true(away_id != "", "world has an away location")
	s.player.location_id = away_id
	_set_player_fe(s, 21500.0)

	var rival_id: String = _make_fe_rival(s, 21350.0, true)
	var equal_id: String = _make_fe_rival(s, 21500.0, true)
	var unrated_id: String = _make_fe_rival(s, 0.0, false)
	var extreme_id: String = _make_fe_rival(s, 41500.0, true)

	var counter := _install_counter(s)
	var dict_before: String = JSON.stringify(s.to_dict(), "", false, true)
	var rng_before: int = s.rng.state

	# (a) Ambush away from home: R_p = 21,500, R_e = 21,350 -> ΔR_eff = +30 -> E = 0.543 -> "even", chance == -1.0
	var ev_a: Dictionary = _make_combat_event("ev_ac2_ambush", rival_id, "ambush")
	var prev_a: Dictionary = Advisor.event_choice_preview(s, ev_a, 0)
	assert_eq(counter.calls, 0, "(a) Ambush runs 0 trial fights")
	assert_eq(str(prev_a.mode), "qualitative_band")
	assert_eq(str(prev_a.band_key), "even", "(a) ΔR_eff = +30 -> even")
	assert_near(float(prev_a.chance), -1.0, 1e-6, "(a) player-facing chance == -1.0")
	assert_near(float(prev_a.fight_odds.chance), -1.0, 1e-6, "(a) fight_odds.chance == -1.0")
	assert_near(float(prev_a.estimated_win_hint), 1.0 / (1.0 + pow(10.0, -30.0 / 400.0)), 1e-4)
	assert_false(str(prev_a.text).contains("%"), "(a) Ambush text never exposes %")

	# (b) Blind equal rival: R_p = R_e = 21,500 -> ΔR_eff = -200 -> E = 0.240 -> "risky", chance == -1.0
	var ev_b: Dictionary = _make_combat_event("ev_ac2_blind", equal_id, "blind")
	var prev_b: Dictionary = Advisor.event_choice_preview(s, ev_b, 0)
	assert_eq(counter.calls, 0, "(b) Blind runs 0 trial fights")
	assert_eq(str(prev_b.mode), "qualitative_band")
	assert_eq(str(prev_b.band_key), "risky", "(b) ΔR_eff = -200 -> risky")
	assert_near(float(prev_b.chance), -1.0, 1e-6, "(b) player-facing chance == -1.0")
	assert_near(float(prev_b.estimated_win_hint), 1.0 / (1.0 + pow(10.0, 200.0 / 400.0)), 1e-4)
	assert_false(str(prev_b.text).contains("%"), "(b) Blind text never exposes %")

	# (c) Unrated enemy falls back cleanly to combat_rankings.json:anchors[realm] with 0 DB writes
	assert_true(s.db.get_record(RatingService.TABLE, unrated_id).is_empty(), "precondition: unrated enemy has no rating row")
	var ev_c: Dictionary = _make_combat_event("ev_ac2_unrated", unrated_id, "ambush")
	var prev_c: Dictionary = Advisor.event_choice_preview(s, ev_c, 0)
	assert_eq(counter.calls, 0, "(c) Unrated Ambush runs 0 trial fights")
	assert_true(s.db.get_record(RatingService.TABLE, unrated_id).is_empty(), "(c) preview never calls RatingService.ensure() or writes DB")
	var anchor_fe: float = float(Array(s.gd.file("combat_rankings").anchors)[1])
	var expected_e_unrated: float = 1.0 / (1.0 + pow(10.0, -((21500.0 - anchor_fe) - 120.0) / 400.0))
	assert_near(float(prev_c.estimated_win_hint), expected_e_unrated, 1e-4, "(c) unrated enemy uses calibrated realm anchor A_1")
	assert_near(float(prev_c.chance), -1.0, 1e-6)

	# Extreme ΔR_eff = -20,000 clamps exponent cleanly to "deadly" with zero overflow/NaN
	var ev_ext: Dictionary = _make_combat_event("ev_ac2_extreme", extreme_id, "ambush")
	var prev_ext: Dictionary = Advisor.event_choice_preview(s, ev_ext, 0)
	assert_eq(counter.calls, 0, "extreme Ambush runs 0 trial fights")
	assert_eq(str(prev_ext.band_key), "deadly", "ΔR_eff = -20,120 -> deadly")
	assert_false(is_nan(float(prev_ext.estimated_win_hint)) or is_inf(float(prev_ext.estimated_win_hint)), "no NaN/Inf overflow")

	# (d) fight_engine.enabled == false -> 0 trial fights, qualitative_band
	var files_copy: Dictionary = s.gd.registry.files().duplicate()
	var cr_copy: Dictionary = s.gd.combat().duplicate(true)
	cr_copy["fight_engine"]["enabled"] = false
	files_copy["combat_rules"] = cr_copy
	var gd_off := GameData.new()
	gd_off.setup(DataRegistry.from_files(files_copy))
	var old_gd: GameData = s.gd
	s.gd = gd_off
	s._wire()
	var counter_off := _install_counter(s)
	var ev_d: Dictionary = _make_combat_event("ev_ac2_fe_off", rival_id, "ambush")
	var prev_d: Dictionary = Advisor.event_choice_preview(s, ev_d, 0)
	assert_eq(counter_off.calls, 0, "(d) fight_engine off runs 0 trial fights")
	assert_eq(str(prev_d.mode), "qualitative_band")
	assert_near(float(prev_d.chance), -1.0, 1e-6)
	s.gd = old_gd
	s._wire()
	counter = _install_counter(s)

	# Verify 0 DB writes & 0 RNG draws across cases (a)-(d)
	assert_eq(JSON.stringify(s.to_dict(), "", false, true), dict_before, "Ambush/Blind previews leave to_dict() bitwise identical")
	assert_eq(s.rng.state, rng_before, "Ambush/Blind previews draw 0 session.rng values")

	# (e) Non-spoiler W6 enemy talisman caution: clean enemy vs Phù Bảo vs talisman_pouch
	assert_false(bool(prev_a.enemy_talisman_caution), "clean enemy does not trigger enemy_talisman_caution")
	assert_eq(str(prev_a.enemy_caution_key), "", "clean enemy has empty enemy_caution_key")

	# Enemy carrying a known Phù Bảo
	var foe_pb_id: String = _make_fe_rival(s, 21350.0, true)
	var foe_pb_item: String = _add_phu_bao(s, foe_pb_id)
	var foe_pb_rec: Dictionary = s.db.get_record("people", foe_pb_id)
	foe_pb_rec["slotted_phu_bao"] = {"item_id": foe_pb_item, "guard_spec": [], "blind_auto_arm": true, "free_slot": false}
	s.db.put("people", foe_pb_rec)
	var ev_pb: Dictionary = _make_combat_event("ev_ac2_foe_pb", foe_pb_id, "ambush")
	var prev_pb: Dictionary = Advisor.event_choice_preview(s, ev_pb, 0)
	assert_eq(counter.calls, 0, "Phù Bảo enemy Ambush runs 0 trial fights")
	assert_true(bool(prev_pb.enemy_talisman_caution), "enemy with Phù Bảo triggers enemy_talisman_caution == true")
	assert_eq(str(prev_pb.enemy_caution_key), "odds.caution.enemy_talisman")
	assert_true(bool(prev_pb.fight_odds.enemy_talisman_caution))
	assert_false(str(prev_pb.text).contains("3"), "caution never discloses exact Phù Bảo charges")
	assert_false(str(prev_pb.text).contains("%"), "caution never exposes trial win rate %")

	# Enemy carrying a non-empty talisman_pouch / slotted_talismans
	var foe_pouch_id: String = _make_fe_rival(s, 21350.0, true)
	var foe_pouch_rec: Dictionary = s.db.get_record("people", foe_pouch_id)
	foe_pouch_rec["talisman_pouch"] = [{"template": "hoa_cau_phu", "tier": 1}]
	s.db.put("people", foe_pouch_rec)
	var ev_pouch: Dictionary = _make_combat_event("ev_ac2_foe_pouch", foe_pouch_id, "blind")
	var prev_pouch: Dictionary = Advisor.event_choice_preview(s, ev_pouch, 0)
	assert_eq(counter.calls, 0, "talisman_pouch enemy Blind runs 0 trial fights")
	assert_true(bool(prev_pouch.enemy_talisman_caution), "enemy with non-empty talisman_pouch triggers caution")
	assert_eq(str(prev_pouch.enemy_caution_key), "odds.caution.enemy_talisman")
	s.shutdown()


# --- AC-3: Q4b dual diagram presets, SAVE_VERSION = 3 migration, diagram_always, panel_payload/build_sig, alerts ---

func test_ac3_dual_diagram_presets_save_migration_diagram_always_rating_and_alerts() -> void:
	var s := _session()
	# Set Core Formation (5 slots) with Trận Pháp skill 4 so grade-2 L3 5-node diagrams fit cleanly
	s.player.realm_index = 2
	s.player.stage = 0
	s.player.level = int(Ladder.band(s.gd, 2)[0])
	s.player.skills["tran_phap"] = {"level": 4, "xp": 0.0}
	s.player.linh_thach = 1000

	# Find two distinct catalogue diagrams: Diagram A (grade 2, 5 open nodes at L3 -> 288 LT fuel) and Diagram B (starter/small)
	var diag_a_id: String = ""
	for d in Array(Diagrams.cfg(s.gd).get("diagrams", [])):
		if int(d.get("grade", -1)) == 2 and Diagrams.open_count(d, 3) == 5 and int(d.get("max_level", 1)) >= 3:
			diag_a_id = str(d.id)
			break
	if diag_a_id == "":
		# Fallback to any grade-2 catalogue diagram that fits 5 slots
		for d in Array(Diagrams.cfg(s.gd).get("diagrams", [])):
			if int(d.get("grade", -1)) == 2 and Diagrams.open_count(d, 1) <= 5:
				diag_a_id = str(d.id)
				break
	assert_true(diag_a_id != "", "catalogue has a grade-2 diagram for Diagram A")
	var diag_b_id: String = str(Diagrams.cfg(s.gd).starter)
	assert_true(diag_b_id != "" and diag_b_id != diag_a_id, "distinct Diagram B starter")

	# Learn Diagram A and raise to level 3
	assert_true(bool(s.learn_diagram(diag_a_id).ok), "learned Diagram A")
	for kd in s.player.known_diagrams:
		if str(kd.id) == diag_a_id:
			kd["level"] = 3
	# Set Diagram A (lay: true) as Foreseen preset and Diagram B (lay: false) as Ambush preset
	assert_true(bool(s.set_diagram_preset("foreseen", diag_a_id, true).ok), "set Foreseen preset to Diagram A")
	assert_true(bool(s.set_diagram_preset("ambush", diag_b_id).ok), "set Ambush preset to Diagram B")
	assert_eq(str(s.player.diagram_preset_foreseen.get("id", "")), diag_a_id)
	assert_true(bool(s.player.diagram_preset_foreseen.get("lay", false)))
	assert_eq(str(s.player.diagram_preset_ambush.get("id", "")), diag_b_id)
	assert_false(bool(s.player.diagram_preset_ambush.get("lay", true)), "ambush preset always forces lay == false")
	assert_false(bool(s.set_diagram_preset_lay("ambush", true).ok), "ambush preset refuses lay == true")

	var rec_a: Dictionary = Diagrams.record_of(s.gd, diag_a_id)
	var leff_a: int = Diagrams.level_eff(s.gd, 3, 4, false, int(rec_a.get("max_level", 99)))
	var expected_fuel_a: int = Diagrams.fuel(s.gd, Diagrams.open_count(rec_a, leff_a), int(rec_a.grade), leff_a, 2)

	# 1. Compile FORESEEN -> Diagram A laid (100% share, expected_fuel_a); AMBUSH/BLIND -> Diagram B carried (0 LT, 0.7x/0.5x)
	var sh: StatSheet = s.sheet()
	var p_f: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh)
	var due_f: Array = []
	var info_f: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_f, sh, FightRequest.Situation.FORESEEN, 5, due_f)
	assert_true(bool(info_f.applied))
	assert_eq(str(info_f.id), diag_a_id, "FORESEEN compiles Diagram A")
	assert_true(bool(info_f.laid), "FORESEEN lays Diagram A")
	assert_near(float(info_f.share), 1.0, 1e-6)
	assert_eq(int(info_f.fuel), expected_fuel_a)

	var p_a: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh)
	var due_a: Array = []
	var info_a: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_a, sh, FightRequest.Situation.AMBUSH, 5, due_a)
	assert_true(bool(info_a.applied))
	assert_eq(str(info_a.id), diag_b_id, "AMBUSH compiles Diagram B")
	assert_false(bool(info_a.laid), "AMBUSH never lays without diagram_always")
	assert_near(float(info_a.share), 0.7, 1e-6, "AMBUSH share == 0.7")
	assert_eq(int(info_a.fuel), 0, "AMBUSH burns 0 LT")

	var p_bl: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh)
	var info_bl: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_bl, sh, FightRequest.Situation.BLIND, 5, [])
	assert_true(bool(info_bl.applied))
	assert_eq(str(info_bl.id), diag_b_id, "BLIND compiles Diagram B")
	assert_false(bool(info_bl.laid))
	assert_near(float(info_bl.share), 0.5, 1e-6, "BLIND share == 0.5")
	assert_eq(int(info_bl.fuel), 0)

	# 2. diagram_always holder (formations.md Rule 9) selects Diagram A at 100% in AMBUSH & BLIND when fuel is affordable!
	var p_da: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh)
	p_da.diagram_always = true
	var info_da: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_da, sh, FightRequest.Situation.AMBUSH, 5, [])
	assert_eq(str(info_da.id), diag_a_id, "diagram_always selects diagram_preset_foreseen (Diagram A) in AMBUSH")
	assert_true(bool(info_da.laid), "diagram_always lays Diagram A when fuel affordable")
	assert_near(float(info_da.share), 1.0, 1e-6, "diagram_always runs at 100% share")
	assert_eq(int(info_da.fuel), expected_fuel_a)

	# When fuel is short for diagram_always, still selects Diagram A carried at 0.7x / 0 LT
	s.player.linh_thach = maxi(0, expected_fuel_a - 10)
	var p_da_low: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, sh)
	p_da_low.diagram_always = true
	var info_da_low: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_da_low, sh, FightRequest.Situation.AMBUSH, 5, [])
	assert_eq(str(info_da_low.id), diag_a_id, "diagram_always still selects Diagram A when fuel short")
	assert_false(bool(info_da_low.laid))
	assert_near(float(info_da_low.share), 0.7, 1e-6)
	assert_eq(int(info_da_low.fuel), 0)
	s.player.linh_thach = 1000

	# 3. Diagrams.panel_payload() and RatingService.build_sig(p) track diagram_preset_foreseen for player (c.diagram for NPCs)
	var pay: Dictionary = Diagrams.panel_payload(s.gd, s.player, sh)
	assert_eq(str(pay.get("record", {}).get("id", "")), diag_a_id, "panel_payload tracks diagram_preset_foreseen")
	var sig_before: String = s.ratings.build_sig(s.db.get_record("people", s.player.id))
	# Editing ambush preset does NOT invalidate build_sig
	assert_true(bool(s.set_diagram_preset("ambush", "").ok))
	var sig_after_ambush: String = s.ratings.build_sig(s.db.get_record("people", s.player.id))
	assert_eq(sig_after_ambush, sig_before, "editing diagram_preset_ambush does not invalidate player build_sig")
	# Editing foreseen preset DOES invalidate build_sig
	assert_true(bool(s.set_diagram_preset("foreseen", diag_b_id, true).ok))
	var sig_after_foreseen: String = s.ratings.build_sig(s.db.get_record("people", s.player.id))
	assert_true(sig_after_foreseen != sig_before, "editing diagram_preset_foreseen invalidates player build_sig")
	# NPC keeps c.diagram in panel_payload and build_sig
	var npc_id: String = _make_fe_rival(s, 21350.0, true)
	var npc_rec: Dictionary = s.db.get_record("people", npc_id)
	npc_rec["diagram"] = {"id": diag_b_id, "level": 1, "placement": [], "lay": true}
	npc_rec["diagram_preset_foreseen"] = {"id": diag_a_id, "level": 1, "placement": [], "lay": true}
	s.db.put("people", npc_rec)
	var npc_char := Character.from_dict(npc_rec)
	assert_eq(str(Diagrams.panel_payload(s.gd, npc_char, s.builds.sheet_of(npc_char)).get("record", {}).get("id", "")), diag_b_id, "NPC panel_payload keeps c.diagram")
	var npc_sig_1: String = s.ratings.build_sig(npc_rec)
	npc_rec["diagram_preset_foreseen"] = {}
	assert_eq(s.ratings.build_sig(npc_rec), npc_sig_1, "NPC build_sig ignores diagram_preset_foreseen and tracks c.diagram")

	# Restore Diagram A (foreseen, lay: true) & Diagram B (ambush, lay: false) for save/load & alert tests
	assert_true(bool(s.set_diagram_preset("foreseen", diag_a_id, true).ok))
	assert_true(bool(s.set_diagram_preset("ambush", diag_b_id).ok))

	# 4. SAVE_VERSION = 3 round-trip & legacy single-c.diagram save migration
	var saved: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict(), "", false, true))
	assert_eq(int(saved.version), GameSession.SAVE_VERSION, "SAVE_VERSION remains 3")
	var lr_rt: Dictionary = s.load_dict(saved)
	assert_true(bool(lr_rt.ok), "dual-preset save round-trips cleanly")
	assert_eq(str(s.player.diagram_preset_foreseen.get("id", "")), diag_a_id)
	assert_true(bool(s.player.diagram_preset_foreseen.get("lay", false)))
	assert_eq(str(s.player.diagram_preset_ambush.get("id", "")), diag_b_id)
	assert_false(bool(s.player.diagram_preset_ambush.get("lay", true)))

	# Legacy single-c.diagram save migration: erase both new keys and keep only `diagram` with `lay: true`
	var legacy: Dictionary = saved.duplicate(true)
	var p_leg: Dictionary = legacy.db.tables.people[s.player.id]
	p_leg.erase("diagram_preset_foreseen")
	p_leg.erase("diagram_preset_ambush")
	p_leg["diagram"] = {"id": diag_b_id, "level": 1, "placement": [], "lay": true}
	var lr_leg: Dictionary = s.load_dict(legacy)
	assert_true(bool(lr_leg.ok), "legacy single-diagram SAVE_VERSION=3 save loads cleanly")
	assert_eq(str(s.player.diagram_preset_foreseen.get("id", "")), diag_b_id, "legacy c.diagram migrates into foreseen preset")
	assert_true(bool(s.player.diagram_preset_foreseen.get("lay", false)), "foreseen preserves lay: true")
	assert_eq(str(s.player.diagram_preset_ambush.get("id", "")), diag_b_id, "legacy c.diagram migrates into ambush preset")
	assert_false(bool(s.player.diagram_preset_ambush.get("lay", true)), "migrated ambush preset forces lay: false")

	# 5. Advisor preset alerts: formation_preset_fuel_short, formation_preset_unset, formation_preset_invalid
	assert_true(bool(s.set_diagram_preset("foreseen", diag_a_id, true).ok))
	assert_true(bool(s.set_diagram_preset("ambush", diag_b_id).ok))
	s.player.linh_thach = maxi(0, expected_fuel_a - 1)
	var alerts_fuel: Array = Advisor.alerts(s)
	assert_true(alerts_fuel.any(func(a): return str(a.id) == "formation_preset_fuel_short"), "low stones emits formation_preset_fuel_short")
	s.player.linh_thach = expected_fuel_a + 100
	var alerts_ok: Array = Advisor.alerts(s)
	assert_false(alerts_ok.any(func(a): return str(a.id) == "formation_preset_fuel_short"), "sufficient stones clears formation_preset_fuel_short")

	# Unset ambush preset -> emits formation_preset_unset
	assert_true(bool(s.set_diagram_preset("ambush", "").ok))
	var alerts_unset: Array = Advisor.alerts(s)
	assert_true(alerts_unset.any(func(a): return str(a.id) == "formation_preset_unset"), "empty ambush preset with legal known diagrams emits formation_preset_unset")

	# Over-slot / unlearned / sold preset -> emits formation_preset_invalid AND falls back safely to default line
	s.player.diagram_preset_foreseen = {
		"id": diag_a_id,
		"level": 3,
		"placement": [],
		"lay": true,
		"item_id": "sold_crafted_diagram_missing",
	}
	var alerts_sold: Array = Advisor.alerts(s)
	assert_true(alerts_sold.any(func(a): return str(a.id) == "formation_preset_invalid"), "sold crafted preset emits formation_preset_invalid")
	var p_sold: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	var info_sold: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_sold, s.sheet(), FightRequest.Situation.FORESEEN, 5, [])
	assert_false(bool(info_sold.applied), "sold preset falls back cleanly to #17 default line with zero crash")

	# Unlearning taught diagram -> falls back cleanly to #17 default line + emits formation_preset_invalid
	s.player.diagram_preset_foreseen = {"id": diag_a_id, "level": 3, "placement": [], "lay": true}
	s.player.known_diagrams = s.player.known_diagrams.filter(func(k): return str(k.id) != diag_a_id)
	var alerts_unlearned: Array = Advisor.alerts(s)
	assert_true(alerts_unlearned.any(func(a): return str(a.id) == "formation_preset_invalid"), "unlearned preset emits formation_preset_invalid")
	var p_unl: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	var info_unl: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_unl, s.sheet(), FightRequest.Situation.FORESEEN, 5, [])
	assert_false(bool(info_unl.applied), "unlearned preset falls back cleanly to #17 default line")

	# Over-slot preset (5-node diagram in realm 0 with 3 slots) -> emits formation_preset_invalid & falls back to default line
	s.player.known_diagrams.append({"id": diag_a_id, "level": 3})
	s.player.realm_index = 0
	var alerts_slots: Array = Advisor.alerts(s)
	assert_true(alerts_slots.any(func(a): return str(a.id) == "formation_preset_invalid"), "over-slot preset emits formation_preset_invalid")
	var p_sl: FighterProfile = FighterCompiler.compile(s.player, s.gd, s.db, s.sheet())
	var info_sl: Dictionary = Diagrams.compile_for_info(s.gd, s.db, s.player, p_sl, s.sheet(), FightRequest.Situation.FORESEEN, 3, [])
	assert_false(bool(info_sl.applied), "over-slot preset falls back cleanly to #17 default line")
	s.shutdown()
