extends DaoTestSuite
## Integration verification suite for Expansion 2 (Player-Facing Đạo World Content):
## 1. Full organic pulse (`ev_dao_glimpse_natural_pulse`) -> `pending_way_glimpse` -> `way_pick_glimpse()`.
## 2. Full Way trials (`ev_dao_trial_kiem` open & `ev_dao_trial_hoa` purity-gated):
##    - Glimpse choice pins target Way as Card #1;
##    - After unlocking, resonance choice appears and grants budgeted `+1 tree_point`;
##    - Below Fire purity 30, glimpse choice hides cleanly and unconditional fallback choices
##      (`dao_slip` & cautious exit) remain playable.
## 3. `dao_slip` end-to-end: granted by trial -> `MarketAppraisal.is_non_fungible == true` ->
##    refused & kept at Qi Refining or when realm glimpse spent -> opens themed
##    `pending_way_glimpse` when eligible with Card #1 pinned -> consumes for once-per-Way
##    resonance `+1 tree_point` if Way already held, then `tu_vi` on duplicate slip, persisting
##    across `SAVE_VERSION = 3` save/load.
## 4. Full 2-stage lineage story (`story_dao_lineage_arms`) stage 1 -> stage 2 resolution with
##    `preferred_category` glimpse.

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _MarketAppraisal = preload("res://src/gameplay/economy/market_appraisal.gd")

const _UNRELATED_ON_ARRIVE_STORIES: Array[String] = [
	"story_chronicle_lang_dao_03",
	"story_chronicle_suong_tung_02",
	"story_chronicle_thai_chi_04",
	"story_chronicle_clans_09",
]

static var _gd_light: GameData


static func _light_gd() -> GameData:
	if _gd_light == null:
		var base: GameData = TestFixtures.game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.file("world_generation").duplicate(true)
		wg["people"]["world_cultivators"] = 12
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd_light = gd
	return _gd_light


func _make_session(seed_v: int = 4201) -> GameSession:
	var gd: GameData = _light_gd()
	var s: GameSession = TestFixtures.cached_session(
		4201,
		{"mode": "roll", "name": "Lâm Tầm Đạo", "gender": "male", "origin": "tan_tu"},
		gd
	)
	assert_true(s != null and s.player != null, "cached_session created")
	s.seed_value = seed_v
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	s.pending_way_glimpse = {}
	s.player.realm_index = 1
	s.player.stage = 0
	s.player.level = int(Ladder.band(gd, 1)[0])
	s.player.tu_vi = 0.0
	s.player.tam_ma = 15.0
	s.player.tree_points = 10
	s.player.ways_unlocked = []
	s.player.way_nodes_open = {}
	s.player.way_glimpses_used = {}
	s.player.avatar_way_id = ""
	s.player.thien_phu = {
		"ngo_tinh": 95,
		"can_cot": 95,
		"than_hon": 95,
		"khi_van": 95,
		"dao_tam": 95,
		"mi_luc": 95,
	}
	s.player.linh_can.elements = {"kim": 40.0, "moc": 40.0, "hoa": 40.0}
	s.player.linh_can.variants.clear()
	s.player.linh_can.road.clear()
	s.sync_player()
	return s


static func _suppress_unrelated_on_arrive_stories(db: WorldDB) -> void:
	for sid in _UNRELATED_ON_ARRIVE_STORIES:
		if not _EventStore.has_world_story_started(db, sid):
			_EventStore.add_story(db, {
				"story_id": sid,
				"name": sid,
				"root_id": "npc_world_stub",
				"status": "done",
				"is_quest": false,
				"started_season": 0,
			})


static func _ensure_place(db: WorldDB, region_id: String, place_kind: String, place_name: String) -> String:
	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var pl: Dictionary = raw_p as Dictionary
		if str(pl.get("kind", "")) != place_kind:
			continue
		var rid: String = str(pl.get("region_id", ""))
		if rid == region_id:
			return str(pl.get("id", ""))
		if rid != "":
			var rrec: Dictionary = db.get_record("regions", rid)
			if str(rrec.get("continent_id", "")) == region_id:
				return str(pl.get("id", ""))
	return db.add("places", {
		"name": place_name,
		"type": "son",
		"kind": place_kind,
		"region_id": region_id,
		"danger": 2,
		"density": 1.0,
		"links": [],
		"qi": {"density": 1.0, "shares": {}},
	})


static func _seed_guaranteed_pass(rng_obj: RandomNumberGenerator, start_seed: int = 500) -> void:
	var candidate: int = start_seed
	for _i in 1000:
		var probe := RandomNumberGenerator.new()
		probe.seed = candidate
		if probe.randf() < 0.04:
			rng_obj.seed = candidate
			return
		candidate += 1
	rng_obj.seed = start_seed


static func _find_choice_with_effect(ev: Dictionary, effect_type: String, extra_key: String = "", extra_val: String = "") -> int:
	var choices: Array = Array(ev.get("choices", []))
	for ci in choices.size():
		var ch: Dictionary = choices[ci] as Dictionary
		for fx_v in Array(Dictionary(ch.get("success", {})).get("effects", [])):
			if not (fx_v is Dictionary):
				continue
			var fx: Dictionary = fx_v as Dictionary
			if str(fx.get("type", "")) != effect_type:
				continue
			if extra_key == "":
				return ci
			if str(fx.get(extra_key, "")) == extra_val:
				return ci
	return -1


static func _find_cautious_exit_choice(ev: Dictionary) -> int:
	var choices: Array = Array(ev.get("choices", []))
	for ci in choices.size():
		var ch: Dictionary = choices[ci] as Dictionary
		var chk: Dictionary = Dictionary(ch.get("check", {}))
		if str(chk.get("type", "none")) == "none":
			return ci
	return -1


static func _find_player_dao_slips(db: WorldDB, player_id: String, way_id: String = "") -> Array:
	var out: Array = []
	for raw_it in db.all("items"):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("owner_id", "")) != player_id:
			continue
		if str(it.get("kind", "")) != "treasure" or str(it.get("template", "")) != "dao_slip":
			continue
		if way_id != "" and str(it.get("way_id", "")) != way_id:
			continue
		out.append(it)
	return out


# ==============================================================================
# 1. Organic Natural Pulse (`ev_dao_glimpse_natural_pulse`) -> Glimpse -> Pick
# ==============================================================================

func test_organic_natural_pulse_to_pending_way_glimpse_and_pick() -> void:
	var s: GameSession = _make_session(5101)
	var gd: GameData = s.gd
	var pulse_tpl: Dictionary = s.event_engine._templates.get_template("ev_dao_glimpse_natural_pulse")
	assert_false(pulse_tpl.is_empty(), "ev_dao_glimpse_natural_pulse loaded by EventTemplateSource")

	# 1. Blocked at Qi Refining (realm_index = 0)
	s.player.realm_index = 0
	s.sync_player()
	var ctx_qr: Dictionary = s.event_context()
	var env_qr: Dictionary = s.event_engine._templates.env_from_ctx(ctx_qr)
	assert_false(s.event_engine._templates.is_template_eligible(pulse_tpl, ctx_qr, env_qr),
		"ev_dao_glimpse_natural_pulse ineligible at Qi Refining (realm 0)")

	# 2. Eligible at Foundation Establishment (realm_index = 1)
	s.player.realm_index = 1
	s.sync_player()
	var ctx_fe: Dictionary = s.event_context()
	var env_fe: Dictionary = s.event_engine._templates.env_from_ctx(ctx_fe)
	assert_true(s.event_engine._templates.is_template_eligible(pulse_tpl, ctx_fe, env_fe),
		"ev_dao_glimpse_natural_pulse eligible at Foundation Establishment with fresh glimpse")

	var expected_offer: Array = DaoWay.roll_glimpse_offer(s.player, gd, str(s.seed_value))
	assert_eq(expected_offer.size(), 5, "Expected plain offer has 5 distinct Ways (MP-16)")

	# Materialize & resolve organic pulse through GameSession
	var banner: Array = s.start_event("ev_dao_glimpse_natural_pulse")
	assert_true(not banner.is_empty() and s.has_pending_event(), "start_event('ev_dao_glimpse_natural_pulse') opens event")
	assert_eq(str(s.pending_event.get("template_id", "")), "ev_dao_glimpse_natural_pulse")
	var glimpse_idx: int = _find_choice_with_effect(s.pending_event, "dao_glimpse")
	assert_eq(glimpse_idx, 0, "Choice 0 carries dao_glimpse effect")

	var rng_before: int = s.rng.state
	var ch_res: Dictionary = s.choose(glimpse_idx)
	assert_true(bool(ch_res.get("ok", false)), "choose(0) succeeds on ev_dao_glimpse_natural_pulse")
	assert_eq(s.rng.state, rng_before, "Organic pulse dao_glimpse choice draws 0 from session.rng")
	assert_true(s.has_pending_way_glimpse(), "pending_way_glimpse opened by organic pulse")
	assert_eq(str(s.pending_blocker().get("kind", "")), "way_glimpse", "pending_blocker reports 'way_glimpse'")
	assert_eq(Array(s.pending_way_glimpse.get("offer", [])), expected_offer, "Pulse offer matches DaoWay.roll_glimpse_offer")

	# 3. Pick Card #1 via way_pick_glimpse() -> unlocks Way & consumes realm 1 allowance
	var pick_id: String = str(expected_offer[0])
	var pick_res: Dictionary = s.way_pick_glimpse(pick_id)
	assert_true(bool(pick_res.get("ok", false)), "way_pick_glimpse succeeded for '%s'" % pick_id)
	assert_false(s.has_pending_way_glimpse(), "pending_way_glimpse cleared after pick")
	assert_true(s.player.ways_unlocked.has(pick_id), "Picked Way added to ways_unlocked")
	assert_eq(Array(s.player.way_nodes_open.get(pick_id, [])), [0], "Start node [0] opened free")
	assert_true(bool(s.player.way_glimpses_used.get("1", false)), "Realm 1 glimpse marked used")

	# 4. Pulse is now ineligible for the remainder of realm 1
	var ctx_after: Dictionary = s.event_context()
	var env_after: Dictionary = s.event_engine._templates.env_from_ctx(ctx_after)
	assert_false(s.event_engine._templates.is_template_eligible(pulse_tpl, ctx_after, env_after),
		"ev_dao_glimpse_natural_pulse ineligible once realm 1 glimpse is spent")

	s.shutdown()


# ==============================================================================
# 2. Way Trials (`ev_dao_trial_kiem` open & `ev_dao_trial_hoa` purity-gated)
# ==============================================================================

func test_way_trials_kiem_open_and_hoa_purity_gated_glimpse_resonance_and_fallbacks() -> void:
	# --- Part A: Open Way trial `ev_dao_trial_kiem` (glimpse pins Card #1 -> unlock -> resonance +1 tree_point) ---
	var s_k1: GameSession = _make_session(5201)
	var pl_r3: String = _ensure_place(s_k1.db, "3", "peak", "Kiếm Đạo Thử Phong")
	s_k1.player.location_id = pl_r3
	s_k1.sync_player()

	var hr_k1: Dictionary = s_k1.event_engine.raise_hook("on_fight_end", s_k1.player, s_k1.sheet(), s_k1.rng, s_k1._event_extras({
		"template_id": "ev_dao_trial_kiem",
		"chance_override": 1.0,
	}))
	assert_true(bool(hr_k1.get("ok", false)) and bool(hr_k1.get("fired", false)), "on_fight_end fires ev_dao_trial_kiem")
	var ev_k1: Dictionary = Dictionary(hr_k1.get("event", {}))
	assert_eq(str(ev_k1.get("template_id", "")), "ev_dao_trial_kiem")
	assert_eq(Array(ev_k1.get("choices", [])).size(), 3, "Pre-unlock kiem trial shows 3 choices (glimpse, slip, exit)")
	var k1_glimpse_idx: int = _find_choice_with_effect(ev_k1, "dao_glimpse")
	var k1_res_idx: int = _find_choice_with_effect(ev_k1, "tree_point")
	assert_true(k1_glimpse_idx >= 0, "Glimpse choice visible before unlocking kiem")
	assert_eq(k1_res_idx, -1, "Resonance choice hidden before unlocking kiem")

	s_k1._activate_engine_event(ev_k1, {"hook": "on_fight_end"})
	_seed_guaranteed_pass(s_k1.rng, 601)
	var ch_k1: Dictionary = s_k1.choose(k1_glimpse_idx)
	assert_true(bool(ch_k1.get("ok", false)), "Kiem trial glimpse choice resolves cleanly")
	assert_true(s_k1.has_pending_way_glimpse(), "Kiem trial opens pending_way_glimpse")
	var k1_offer: Array = Array(s_k1.pending_way_glimpse.get("offer", []))
	assert_eq(k1_offer.size(), 5, "Kiem trial glimpse offers 5 distinct Ways (MP-16)")
	assert_eq(str(k1_offer[0]), "kiem", "Kiem trial pins 'kiem' as Card #1")

	var pick_k: Dictionary = s_k1.way_pick_glimpse("kiem")
	assert_true(bool(pick_k.get("ok", false)), "Picking 'kiem' from trial glimpse succeeds")
	assert_true(s_k1.player.ways_unlocked.has("kiem"), "'kiem' now unlocked")

	# Verify immediately on s_k1 that filling ev_dao_trial_kiem now hides glimpse and exposes resonance
	var tpl_kiem: Dictionary = s_k1.event_engine._templates.get_template("ev_dao_trial_kiem")
	var ev_k1_post: Dictionary = s_k1.event_engine._templates.fill_template(tpl_kiem, s_k1.event_context(), "", s_k1.rng)
	assert_eq(_find_choice_with_effect(ev_k1_post, "dao_glimpse"), -1, "Glimpse choice hides after unlocking kiem")
	assert_true(_find_choice_with_effect(ev_k1_post, "tree_point") >= 0, "Resonance choice appears after unlocking kiem")
	s_k1.shutdown()

	# Authentic post-unlock resonance run on ev_dao_trial_kiem via raise_hook -> choose -> +1 tree_point
	var s_k2: GameSession = _make_session(5202)
	s_k2.player.location_id = _ensure_place(s_k2.db, "3", "peak", "Kiếm Đạo Thử Phong")
	s_k2.player.stage = s_k2.gd.stage_count(1) - 1
	s_k2.player.level = int(Ladder.band(s_k2.gd, 1)[1])
	s_k2.player.tu_vi = Ladder.bar_cost(s_k2.gd, 1)
	s_k2.player.ways_unlocked = ["kiem"]
	s_k2.player.way_nodes_open = {"kiem": [0]}
	s_k2.player.way_glimpses_used = {"1": true}
	var tp_before_k: int = s_k2.player.tree_points
	s_k2.sync_player()

	var hr_k2: Dictionary = s_k2.event_engine.raise_hook("on_fight_end", s_k2.player, s_k2.sheet(), s_k2.rng, s_k2._event_extras({
		"template_id": "ev_dao_trial_kiem",
		"chance_override": 1.0,
	}))
	assert_true(bool(hr_k2.get("ok", false)) and bool(hr_k2.get("fired", false)), "Post-unlock kiem trial fires via hook")
	var ev_k2: Dictionary = Dictionary(hr_k2.get("event", {}))
	var k2_res_idx: int = _find_choice_with_effect(ev_k2, "tree_point")
	assert_eq(_find_choice_with_effect(ev_k2, "dao_glimpse"), -1, "Glimpse choice hidden when kiem already held")
	assert_true(k2_res_idx >= 0, "Resonance choice visible when kiem already held")

	s_k2._activate_engine_event(ev_k2, {"hook": "on_fight_end"})
	_seed_guaranteed_pass(s_k2.rng, 602)
	var ch_k2: Dictionary = s_k2.choose(k2_res_idx)
	assert_true(bool(ch_k2.get("ok", false)), "Kiem resonance choice resolves cleanly")
	assert_eq(s_k2.player.tree_points, tp_before_k + 1, "Kiem resonance choice grants budgeted +1 tree_point")
	s_k2.shutdown()

	# --- Part B1: Purity-gated `ev_dao_trial_hoa` BELOW Fire purity 30 (glimpse hidden, 2 fallbacks playable) ---
	var s_h_low: GameSession = _make_session(5203)
	_suppress_unrelated_on_arrive_stories(s_h_low.db)
	s_h_low.player.location_id = _ensure_place(s_h_low.db, "2", "peak", "Phần Thiên Thử Phong")
	s_h_low.player.linh_can.elements = {"hoa": 29.0, "moc": 40.0}
	s_h_low.sync_player()

	var hr_h_low: Dictionary = s_h_low.event_engine.raise_hook("on_arrive", s_h_low.player, s_h_low.sheet(), s_h_low.rng, s_h_low._event_extras({
		"template_id": "ev_dao_trial_hoa",
		"chance_override": 1.0,
	}))
	assert_true(bool(hr_h_low.get("ok", false)) and bool(hr_h_low.get("fired", false)), "on_arrive fires ev_dao_trial_hoa below purity 30")
	var ev_h_low: Dictionary = Dictionary(hr_h_low.get("event", {}))
	assert_eq(str(ev_h_low.get("template_id", "")), "ev_dao_trial_hoa")
	assert_eq(Array(ev_h_low.get("choices", [])).size(), 2, "Below Fire purity 30: only 2 unconditional fallback choices remain")
	assert_eq(_find_choice_with_effect(ev_h_low, "dao_glimpse"), -1, "Glimpse choice hidden cleanly below Fire purity 30")
	assert_eq(_find_choice_with_effect(ev_h_low, "tree_point"), -1, "Resonance choice hidden when hoa not held")
	var h_low_slip_idx: int = _find_choice_with_effect(ev_h_low, "treasure", "treasure", "dao_slip")
	var h_low_exit_idx: int = _find_cautious_exit_choice(ev_h_low)
	assert_true(h_low_slip_idx >= 0, "Unconditional dao_slip fallback choice remains playable")
	assert_true(h_low_exit_idx >= 0, "Unconditional cautious exit fallback choice remains playable")

	# Play cautious exit fallback cleanly
	s_h_low._activate_engine_event(ev_h_low, {"hook": "on_arrive"})
	var tv_before_exit: float = s_h_low.player.tu_vi
	var ch_h_low: Dictionary = s_h_low.choose(h_low_exit_idx)
	assert_true(bool(ch_h_low.get("ok", false)), "Cautious exit fallback resolves cleanly")
	assert_false(s_h_low.has_pending_way_glimpse(), "Cautious exit does not open glimpse")
	assert_true(s_h_low.player.tu_vi > tv_before_exit, "Cautious exit grants modest tu_vi")
	s_h_low.shutdown()

	# Also verify the dao_slip fallback choice is playable below Fire purity 30 and yields a hoa dao_slip
	var s_h_slip: GameSession = _make_session(5204)
	_suppress_unrelated_on_arrive_stories(s_h_slip.db)
	s_h_slip.player.location_id = _ensure_place(s_h_slip.db, "2", "peak", "Phần Thiên Thử Phong")
	s_h_slip.player.linh_can.elements = {"hoa": 29.0, "moc": 40.0}
	s_h_slip.sync_player()
	var hr_h_slip: Dictionary = s_h_slip.event_engine.raise_hook("on_arrive", s_h_slip.player, s_h_slip.sheet(), s_h_slip.rng, s_h_slip._event_extras({
		"template_id": "ev_dao_trial_hoa",
		"chance_override": 1.0,
	}))
	var ev_h_slip: Dictionary = Dictionary(hr_h_slip.get("event", {}))
	var slip_fb_idx: int = _find_choice_with_effect(ev_h_slip, "treasure", "treasure", "dao_slip")
	assert_true(slip_fb_idx >= 0, "dao_slip fallback present below Fire purity 30")
	s_h_slip._activate_engine_event(ev_h_slip, {"hook": "on_arrive"})
	_seed_guaranteed_pass(s_h_slip.rng, 604)
	assert_true(bool(s_h_slip.choose(slip_fb_idx).get("ok", false)), "dao_slip fallback choice resolves cleanly")
	assert_eq(_find_player_dao_slips(s_h_slip.db, s_h_slip.player.id, "hoa").size(), 1,
		"dao_slip fallback grants Fire-attuned dao_slip even below Fire purity 30")
	s_h_slip.shutdown()

	# --- Part B2: `ev_dao_trial_hoa` AT Fire purity 30 (glimpse pins 'hoa' Card #1 -> unlock) ---
	var s_h_met: GameSession = _make_session(5205)
	_suppress_unrelated_on_arrive_stories(s_h_met.db)
	s_h_met.player.location_id = _ensure_place(s_h_met.db, "2", "peak", "Phần Thiên Thử Phong")
	s_h_met.player.linh_can.elements = {"hoa": 30.0, "moc": 40.0}
	s_h_met.sync_player()

	var hr_h_met: Dictionary = s_h_met.event_engine.raise_hook("on_arrive", s_h_met.player, s_h_met.sheet(), s_h_met.rng, s_h_met._event_extras({
		"template_id": "ev_dao_trial_hoa",
		"chance_override": 1.0,
	}))
	assert_true(bool(hr_h_met.get("ok", false)) and bool(hr_h_met.get("fired", false)), "ev_dao_trial_hoa fires at Fire purity 30")
	var ev_h_met: Dictionary = Dictionary(hr_h_met.get("event", {}))
	assert_eq(Array(ev_h_met.get("choices", [])).size(), 3, "At Fire purity 30: glimpse + slip + exit visible")
	var h_glimpse_idx: int = _find_choice_with_effect(ev_h_met, "dao_glimpse")
	assert_true(h_glimpse_idx >= 0, "Fire glimpse choice visible at purity 30")
	s_h_met._activate_engine_event(ev_h_met, {"hook": "on_arrive"})
	_seed_guaranteed_pass(s_h_met.rng, 605)
	assert_true(bool(s_h_met.choose(h_glimpse_idx).get("ok", false)), "Fire glimpse choice resolves cleanly")
	assert_true(s_h_met.has_pending_way_glimpse(), "Fire trial opens pending_way_glimpse")
	assert_eq(str(Array(s_h_met.pending_way_glimpse.get("offer", []))[0]), "hoa", "Fire trial pins 'hoa' as Card #1")
	assert_true(bool(s_h_met.way_pick_glimpse("hoa").get("ok", false)), "Picking 'hoa' unlocks Fire Way")
	assert_true(s_h_met.player.ways_unlocked.has("hoa"))
	s_h_met.shutdown()

	# --- Part B3: `ev_dao_trial_hoa` AFTER unlocking 'hoa' (resonance +1 tree_point) ---
	var s_h_res: GameSession = _make_session(5206)
	_suppress_unrelated_on_arrive_stories(s_h_res.db)
	s_h_res.player.location_id = _ensure_place(s_h_res.db, "2", "peak", "Phần Thiên Thử Phong")
	s_h_res.player.stage = s_h_res.gd.stage_count(1) - 1
	s_h_res.player.level = int(Ladder.band(s_h_res.gd, 1)[1])
	s_h_res.player.tu_vi = Ladder.bar_cost(s_h_res.gd, 1)
	s_h_res.player.linh_can.elements = {"hoa": 30.0, "moc": 40.0}
	s_h_res.player.ways_unlocked = ["hoa"]
	s_h_res.player.way_nodes_open = {"hoa": [0]}
	s_h_res.player.way_glimpses_used = {"1": true}
	var tp_before_h: int = s_h_res.player.tree_points
	s_h_res.sync_player()

	var hr_h_res: Dictionary = s_h_res.event_engine.raise_hook("on_arrive", s_h_res.player, s_h_res.sheet(), s_h_res.rng, s_h_res._event_extras({
		"template_id": "ev_dao_trial_hoa",
		"chance_override": 1.0,
	}))
	var ev_h_res: Dictionary = Dictionary(hr_h_res.get("event", {}))
	assert_eq(_find_choice_with_effect(ev_h_res, "dao_glimpse"), -1, "Fire glimpse hidden once 'hoa' held")
	var h_res_idx: int = _find_choice_with_effect(ev_h_res, "tree_point")
	assert_true(h_res_idx >= 0, "Fire resonance choice visible once 'hoa' held")
	s_h_res._activate_engine_event(ev_h_res, {"hook": "on_arrive"})
	_seed_guaranteed_pass(s_h_res.rng, 606)
	assert_true(bool(s_h_res.choose(h_res_idx).get("ok", false)), "Fire resonance choice resolves cleanly")
	assert_eq(s_h_res.player.tree_points, tp_before_h + 1, "Fire resonance grants budgeted +1 tree_point")
	s_h_res.shutdown()


# ==============================================================================
# 3. `dao_slip` End-to-End: Trial -> Appraisal -> Gates -> Glimpse -> Resonance -> Save v3
# ==============================================================================

func test_dao_slip_end_to_end_trial_appraisal_gates_glimpse_resonance_and_save_v3_roundtrip() -> void:
	var s: GameSession = _make_session(5301)
	var gd: GameData = s.gd
	s.player.location_id = _ensure_place(s.db, "3", "peak", "Kiếm Đạo Thử Phong")
	s.sync_player()

	# 1. Granted by Way trial (`ev_dao_trial_kiem`)
	var hr: Dictionary = s.event_engine.raise_hook("on_fight_end", s.player, s.sheet(), s.rng, s._event_extras({
		"template_id": "ev_dao_trial_kiem",
		"chance_override": 1.0,
	}))
	assert_true(bool(hr.get("ok", false)) and bool(hr.get("fired", false)), "ev_dao_trial_kiem fires")
	var ev: Dictionary = Dictionary(hr.get("event", {}))
	var slip_choice_idx: int = _find_choice_with_effect(ev, "treasure", "treasure", "dao_slip")
	assert_true(slip_choice_idx >= 0, "ev_dao_trial_kiem offers dao_slip choice")
	s._activate_engine_event(ev, {"hook": "on_fight_end"})
	_seed_guaranteed_pass(s.rng, 701)
	var ch_slip: Dictionary = s.choose(slip_choice_idx)
	assert_true(bool(ch_slip.get("ok", false)), "Trial dao_slip choice resolved")

	var slips: Array = _find_player_dao_slips(s.db, s.player.id, "kiem")
	assert_eq(slips.size(), 1, "Player received exactly 1 kiem-attuned dao_slip from trial")
	var slip_rec: Dictionary = slips[0] as Dictionary
	var slip_id: String = str(slip_rec.get("id", ""))
	assert_eq(str(slip_rec.get("way_id", "")), "kiem", "dao_slip preserves way_id='kiem'")
	assert_true(s.items.describe(slip_rec).contains("Kiếm Đạo"), "ItemFactory.describe names Kiếm Đạo on slip")

	# 2. MarketAppraisal classifies dao_slip as Tier-2 non-fungible
	assert_true(_MarketAppraisal.is_non_fungible(gd, slip_rec), "MarketAppraisal.is_non_fungible(dao_slip) == true")

	# 3. Refused & kept at Qi Refining (realm_index = 0)
	s.player.realm_index = 0
	s.sync_player()
	var r_qr: Dictionary = s.use_item(slip_id)
	assert_false(bool(r_qr.get("ok", true)), "dao_slip refused at Qi Refining")
	assert_eq(str(r_qr.get("reason", "")), "realm_too_low", "Refusal reason is realm_too_low")
	assert_false(s.has_pending_way_glimpse(), "No pending_way_glimpse opened on refusal")
	assert_true(s.db.has_record("items", slip_id), "Refused dao_slip kept in inventory at Qi Refining")

	# 4. Refused & kept when realm glimpse is already spent
	s.player.realm_index = 1
	s.player.way_glimpses_used = {"1": true}
	s.sync_player()
	var r_spent: Dictionary = s.use_item(slip_id)
	assert_false(bool(r_spent.get("ok", true)), "dao_slip refused when realm glimpse is spent")
	assert_eq(str(r_spent.get("reason", "")), "glimpse_already_used", "Refusal reason is glimpse_already_used")
	assert_false(s.has_pending_way_glimpse(), "No pending_way_glimpse opened when realm glimpse spent")
	assert_true(s.db.has_record("items", slip_id), "Refused dao_slip kept in inventory when realm glimpse spent")

	# 5. Eligible at realm 2 (fresh glimpse): opens themed pending_way_glimpse with Card #1 pinned, 0 session.rng draws
	s.player.realm_index = 2
	s.player.level = int(Ladder.band(gd, 2)[0])
	s.sync_player()
	var rng_before_slip: int = s.rng.state
	var r_open: Dictionary = s.use_item(slip_id)
	assert_true(bool(r_open.get("ok", false)), "Eligible dao_slip use succeeds")
	assert_eq(s.rng.state, rng_before_slip, "dao_slip glimpse draws 0 from session.rng")
	assert_false(s.db.has_record("items", slip_id), "Used dao_slip consumed")
	assert_true(s.has_pending_way_glimpse(), "dao_slip opens pending_way_glimpse")
	assert_eq(str(s.pending_way_glimpse.get("source_event", "")), "dao_slip:kiem")
	var slip_offer: Array = Array(s.pending_way_glimpse.get("offer", []))
	assert_eq(slip_offer.size(), 5, "Themed dao_slip offer has 5 distinct Ways (MP-16)")
	assert_eq(str(slip_offer[0]), "kiem", "Themed dao_slip pins 'kiem' as Card #1")

	# Pick 'kiem' -> unlocks Way and spends realm 2 glimpse
	assert_true(bool(s.way_pick_glimpse("kiem").get("ok", false)), "way_pick_glimpse('kiem') succeeds")
	assert_true(s.player.ways_unlocked.has("kiem"), "'kiem' unlocked via dao_slip")
	assert_true(bool(s.player.way_glimpses_used.get("2", false)), "Realm 2 glimpse marked spent")

	# 6. Already holds 'kiem': 2nd kiem slip consumes for once-per-Way resonance (+1 tree_point)
	var slip2_id: String = s.db.add("items", s.items.treasure("dao_slip", {"way_id": "kiem", "owner_id": s.player.id}))
	var tp_pre_res: int = s.player.tree_points
	var r_res1: Dictionary = s.use_item(slip2_id)
	assert_true(bool(r_res1.get("ok", false)), "First resonance dao_slip succeeds")
	assert_eq(str(r_res1.get("dao_slip_mode", "")), "resonance_first", "First resonance mode is resonance_first")
	assert_eq(int(r_res1.get("tree_points", 0)), 1, "First resonance reports +1 tree_point")
	assert_eq(s.player.tree_points, tp_pre_res + 1, "Player tree_points incremented by +1")
	assert_false(s.db.has_record("items", slip2_id), "First resonance dao_slip consumed")
	assert_true(_EventStore.has_flag(s.db, s.player.id, "dao_slip_res:kiem", 0), "Persistent dao_slip_res:kiem flag recorded")

	# Also keep an unused 3rd kiem slip in inventory across SAVE_VERSION = 3 save/load to prove both item + flag persistence
	var slip3_id: String = s.db.add("items", s.items.treasure("dao_slip", {"way_id": "kiem", "owner_id": s.player.id}))
	s.player.stage = gd.stage_count(2) - 1
	s.player.level = int(Ladder.band(gd, 2)[1])
	s.player.tu_vi = 0.0
	s.player.tam_ma = 20.0
	s.sync_player()

	# 7. Save & reload via SAVE_VERSION = 3 JSON round-trip
	var save_dict: Dictionary = s.to_dict()
	assert_eq(int(save_dict.get("version", 0)), GameSession.SAVE_VERSION, "Save uses GameSession.SAVE_VERSION")
	assert_eq(int(save_dict.get("version", 0)), 3, "SAVE_VERSION remains 3")
	var json_str: String = JSON.stringify(save_dict, "", false, true)
	var parsed: Variant = JSON.parse_string(json_str)
	assert_true(parsed is Dictionary, "Save JSON parses cleanly")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var load_res: Dictionary = s2.load_dict(parsed as Dictionary)
	assert_true(bool(load_res.get("ok", false)), "SAVE_VERSION = 3 save loads cleanly: %s" % str(load_res))
	assert_true(_EventStore.has_flag(s2.db, s2.player.id, "dao_slip_res:kiem", 0),
		"dao_slip_res:kiem resonance flag persists across SAVE_VERSION = 3 save/load")
	assert_true(s2.db.has_record("items", slip3_id), "Unused dao_slip persists in inventory across save/load")
	assert_eq(str(s2.db.get_record("items", slip3_id).get("way_id", "")), "kiem",
		"dao_slip way_id persists across save/load")

	# 8. Duplicate kiem slip after reload grants tu_vi (NOT a second +1 tree_point!) + tam_ma relief
	var tp_pre_dup: int = s2.player.tree_points
	var tv_pre_dup: float = s2.player.tu_vi
	var tm_pre_dup: float = s2.player.tam_ma
	var expected_tv: float = TreasureEffects.DAO_SLIP_REPEAT_TU_VI_FRAC * CultivationRules.stage_cost(s2.player, gd)

	var r_res2: Dictionary = s2.use_item(slip3_id)
	assert_true(bool(r_res2.get("ok", false)), "Duplicate resonance dao_slip succeeds after reload")
	assert_eq(str(r_res2.get("dao_slip_mode", "")), "resonance_repeat", "Duplicate slip uses resonance_repeat mode")
	assert_false(r_res2.has("tree_points"), "Duplicate slip returns no direct resonance tree_points")
	assert_eq(s2.player.tree_points, tp_pre_dup, "Duplicate slip does NOT grant a 2nd tree_point after save/load")
	assert_near(float(r_res2.get("tu_vi", 0.0)), expected_tv, 0.05, "Duplicate slip grants 0.15 * stage_cost tu_vi")
	assert_true(s2.player.tu_vi > tv_pre_dup, "Player tu_vi increased on duplicate slip")
	assert_near(s2.player.tam_ma, tm_pre_dup - 5.0, 0.05, "Duplicate slip relieves 5 tam_ma")
	assert_false(s2.db.has_record("items", slip3_id), "Duplicate dao_slip consumed")

	s.shutdown()
	s2.shutdown()


# ==============================================================================
# 4. Full 2-Stage Lineage Story (`story_dao_lineage_arms`) -> `preferred_category` Glimpse
# ==============================================================================

func test_lineage_story_arms_two_stage_resolution_with_preferred_category_glimpse() -> void:
	var s: GameSession = _make_session(5401)
	var gd: GameData = s.gd
	_suppress_unrelated_on_arrive_stories(s.db)
	s.player.location_id = _ensure_place(s.db, "3", "peak", "Cổ Binh Thử Phong")
	s.sync_player()

	# Stage 1: on_arrive hook starts `story_dao_lineage_arms` and materializes `st_dao_lineage_arms_1`
	var hr1: Dictionary = s.event_engine.raise_hook("on_arrive", s.player, s.sheet(), s.rng, s._event_extras({
		"chance_override": 1.0,
	}))
	assert_true(bool(hr1.get("ok", false)) and bool(hr1.get("fired", false)), "on_arrive starts story_dao_lineage_arms")
	assert_eq(str(hr1.get("story_started", "")), "story_dao_lineage_arms", "Started exact story_dao_lineage_arms")
	var ev1: Dictionary = Dictionary(hr1.get("event", {}))
	assert_eq(str(ev1.get("template_id", "")), "st_dao_lineage_arms_1", "Materialized stage 1 st_dao_lineage_arms_1")
	var sinst: String = str(ev1.get("story_instance_id", ""))
	assert_false(sinst.is_empty(), "Stage 1 carries story_instance_id")

	# Resolve Stage 1 Choice 1 (unconditional observe: var_add resonance +1, story_stage s2_sanctum)
	s._activate_engine_event(ev1, {"hook": "on_arrive"})
	var ch1: Dictionary = s.choose(1)
	assert_true(bool(ch1.get("ok", false)), "Stage 1 choice resolves cleanly")
	var srec_mid: Dictionary = _EventStore.get_story(s.db, sinst)
	assert_eq(str(srec_mid.get("status", "")), "active", "Story stays active after stage 1")
	assert_eq(str(srec_mid.get("stage", "")), "s2_sanctum", "Story advanced to stage s2_sanctum")
	assert_eq(_EventStore.get_var(s.db, sinst, "resonance"), 1, "Story variable resonance incremented to 1")

	# Stage 2: advance to next season so on_season_start enqueues `st_dao_lineage_arms_2`
	s.season += 1
	if s.season >= 4:
		s.season = 0
		s.year += 1
	s.event_engine.on_season_start(s.player, s.sheet(), s.rng, s.year, s.season, s._event_extras())
	var ev2: Dictionary = s.event_engine.drain_queue(s.player, s.sheet(), s.rng, s.year, s.season, s._event_extras())
	assert_false(ev2.is_empty(), "Stage 2 dequeued cleanly after season heartbeat")
	assert_eq(str(ev2.get("template_id", "")), "st_dao_lineage_arms_2", "Materialized stage 2 st_dao_lineage_arms_2")
	assert_eq(str(ev2.get("story_instance_id", "")), sinst, "Stage 2 bound to same story instance")

	var cat_glimpse_idx: int = _find_choice_with_effect(ev2, "dao_glimpse", "preferred_category", "arms")
	assert_true(cat_glimpse_idx >= 0, "Stage 2 exposes preferred_category='arms' dao_glimpse choice")

	s._activate_engine_event(ev2, {"story": "story_dao_lineage_arms"})
	_seed_guaranteed_pass(s.rng, 801)
	var ch2: Dictionary = s.choose(cat_glimpse_idx)
	assert_true(bool(ch2.get("ok", false)), "Stage 2 preferred_category glimpse resolves cleanly")
	assert_true(s.has_pending_way_glimpse(), "Stage 2 opens pending_way_glimpse")

	var offer: Array = Array(s.pending_way_glimpse.get("offer", []))
	assert_eq(offer.size(), 6, "Stage 2 offer_bonus=1 yields 6 offered Ways (base 5 + 1; MP-16)")
	for wid in offer:
		assert_eq(str(DaoWay.way(gd, str(wid)).get("category", "")), "arms",
			"Lineage arms glimpse offered card '%s' belongs to category 'arms'" % str(wid))

	# Story auto-closed as 'done' on end stage
	var srec_done: Dictionary = _EventStore.get_story(s.db, sinst)
	assert_eq(str(srec_done.get("status", "")), "done", "2-stage lineage story closed with status='done'")

	# Pick Card #1 from the arms glimpse
	var chosen_arms_way: String = str(offer[0])
	var pick_res: Dictionary = s.way_pick_glimpse(chosen_arms_way)
	assert_true(bool(pick_res.get("ok", false)), "Picking '%s' from lineage arms glimpse succeeds" % chosen_arms_way)
	assert_true(s.player.ways_unlocked.has(chosen_arms_way), "Unlocked chosen 'arms' Way")
	assert_eq(Array(s.player.way_nodes_open.get(chosen_arms_way, [])), [0], "Start node [0] opened")
	assert_true(bool(s.player.way_glimpses_used.get("1", false)), "Realm 1 glimpse marked used")

	s.shutdown()
