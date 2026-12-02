extends DaoTestSuite
## Integration tests for Milestone 2 Progression Edges Story 003 (`m2-pe-003`):
## - AC-1: `roll_perk_choices(gd, rng, birth_mode)`, opt-in `defer_perk_pick` two-step birth flow,
##   unconditional `_guard()` lock across timed + zero-time + specialized actions, `pending_blocker()`
##   precedence (`life_over -> perk_pick -> event -> mercy -> none`), `TurnController` `"Choose Destiny Perk"`
##   label & gate, backwards-compatible default, and `edge == false` edge case.
## - AC-2: `GameSession.commit_perk()` direct validation & execution, rating refresh (`_sync_and_rate` +
##   `_start_ratings`), achievement parity (`newly_earned_achievements`), `SAVE_VERSION = 3` reload
##   safety (no reroll), double-commit refusal, and pre-mutation tampered-save rejection.
## - AC-3: Continue-mode `succeed_heir` & `succeed_rebirth` two-step `3 + perk_extra` offer/commit,
##   reload preservation, `unheld == 0` clean skip, `0` vs `2` starting Phá Cảnh Phù, and explicit
##   `opts.perk` alongside `defer_perk_pick: true` one-step bypass.
## - AC-4: `PE-B03` succession view fields (`perks`, `unheld_perks`, `total_perks`, `pending_perk_offer`)
##   and `GameQuery.character()` `fate` contract (`edge_on`, `gate_bonus_pp`, `co_duyen_left`,
##   `co_duyen_limit`) with pure-peek byte-identical state/RNG and deep-copy isolation.
##
## Spec: design/gdd/progression-edges.md (#11 Rules 4, 8d; F1; PE-B01..PE-B03; AC-PE-06..AC-PE-08).

static var _gd_small_off: GameData
static var _gd_small_on: GameData
var _sessions: Array[GameSession] = []


func before_test() -> void:
	_sessions = []


func after_test() -> void:
	for s in _sessions:
		if s != null:
			s.shutdown()
	_sessions = []


static func _small_gd(ratings_enabled: bool = false) -> GameData:
	if ratings_enabled:
		if _gd_small_on == null:
			var base := game_data()
			var files_copy: Dictionary = base.registry.files().duplicate()
			var wg: Dictionary = base.world_gen().duplicate(true)
			wg["people"]["world_cultivators"] = 80
			wg["people"]["world_cultivators_min"] = 0
			files_copy["world_generation"] = wg
			var rk: Dictionary = base.file("combat_rankings").duplicate(true)
			rk["enabled"] = true
			rk["season_fight_budget"] = 120
			rk["worldgen_fight_budget"] = 60
			files_copy["combat_rankings"] = rk
			_gd_small_on = GameData.new()
			_gd_small_on.setup(DataRegistry.from_files(files_copy))
		return _gd_small_on
	if _gd_small_off == null:
		var base := game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var wg: Dictionary = base.world_gen().duplicate(true)
		wg["people"]["world_cultivators"] = 80
		wg["people"]["world_cultivators_min"] = 0
		files_copy["world_generation"] = wg
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = false
		files_copy["combat_rankings"] = rk
		_gd_small_off = GameData.new()
		_gd_small_off.setup(DataRegistry.from_files(files_copy))
	return _gd_small_off


func _track(s: GameSession) -> GameSession:
	_sessions.append(s)
	return s


func _make_session(ratings_enabled: bool = false) -> GameSession:
	var gd: GameData = _small_gd(ratings_enabled)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := _track(GameSession.new(gd, llm, TestFixtures.tree()))
	s.ratings_background = false
	s.tribulation_enabled = false
	return s


func _cached(seed_v: int, spec: Dictionary, ratings_enabled: bool = false) -> GameSession:
	var s := _track(cached_session(seed_v, spec, _small_gd(ratings_enabled)))
	s.tribulation_enabled = false
	return s


static func _tamper_player_dead(saved_dict: Dictionary) -> Dictionary:
	var out: Dictionary = saved_dict.duplicate()
	var db_d: Dictionary = (saved_dict["db"] as Dictionary).duplicate()
	var tbls: Dictionary = (db_d["tables"] as Dictionary).duplicate()
	var ppl: Dictionary = (tbls["people"] as Dictionary).duplicate()
	var pid: String = str(saved_dict["player_id"])
	var prec: Dictionary = (ppl[pid] as Dictionary).duplicate()
	prec["alive"] = false
	ppl[pid] = prec
	tbls["people"] = ppl
	db_d["tables"] = tbls
	out["db"] = db_d
	return out


static func _state_json(s: GameSession) -> String:
	return JSON.stringify(s.to_dict(), "", false, true)


static func _distinct_count(arr: Array) -> int:
	var seen: Dictionary = {}
	for x in arr:
		seen[str(x)] = true
	return seen.size()


func _talisman_qty(s: GameSession, tpl: String) -> int:
	return Talismans.owned_talisman_qty(s.db, s.player.id, tpl)


func _make_disciple_heir(s: GameSession, realm_idx: int, perks_list: Array) -> String:
	var hid: String = s.builds.create_person(s.rng, {
		"realm_index": realm_idx,
		"stage": 0,
		"age": 22.0,
		"location_id": s.player.location_id,
	})
	var hrec: Dictionary = s.db.get_record("people", hid)
	hrec["master_id"] = s.player.id
	hrec["perks"] = perks_list.duplicate(true)
	hrec["has_edge"] = false
	s.db.put("people", hrec)
	return hid


# ==============================================================================
# AC-1: roll_perk_choices, defer_perk_pick, unconditional _guard(), TurnController, default
# ==============================================================================

func test_ac1_roll_perk_choices_modes_defer_guard_turn_controller_and_default() -> void:
	var gd: GameData = _small_gd(false)
	var all_ids: Array = ProgressionEdges.perks(gd).map(func(p): return str(p.id))
	assert_eq(all_ids.size(), 8, "catalogue has 8 destiny perks")

	# Direct ProgressionEdges.roll_perk_choices contract: 3 distinct for thien_dinh, all 8 (0 RNG draws) for tu_dinh.
	var r1 := rng(101)
	var fated_roll: Array = ProgressionEdges.roll_perk_choices(gd, r1, "thien_dinh")
	assert_eq(fated_roll.size(), 3, "thien_dinh rolls 3 perks")
	assert_eq(_distinct_count(fated_roll), 3, "thien_dinh perks are distinct")

	var r2 := rng(202)
	var r2_state_before: int = r2.state
	var self_made_roll: Array = ProgressionEdges.roll_perk_choices(gd, r2, "tu_dinh")
	assert_eq(self_made_roll, all_ids, "tu_dinh returns all 8 perk IDs in stable catalogue order")
	assert_eq(r2.state, r2_state_before, "tu_dinh consumes 0 RNG draws")

	# (a) Fated birth with defer_perk_pick: true.
	var s_fated := _make_session(false)
	var res_f: Dictionary = s_fated.new_game(4242, {
		"mode": "roll",
		"name": "Lâm Thiên",
		"gender": "male",
		"origin": "tan_tu",
		"edge": true,
		"birth_mode": "thien_dinh",
		"defer_perk_pick": true,
	})
	assert_true(bool(res_f.ok), "deferred fated new_game succeeds")
	assert_eq(s_fated.pending_perk_offer.size(), 3, "fated defer populates 3 offers")
	assert_eq(_distinct_count(s_fated.pending_perk_offer), 3, "fated offers are distinct")
	assert_eq(s_fated.pending_perk_context, "birth", "context is birth")
	assert_eq(s_fated.player.perks, [], "player.perks remains empty while waiting")

	# (b) Self-made birth with defer_perk_pick: true.
	var s_self := _make_session(false)
	var res_s: Dictionary = s_self.new_game(4242, {
		"mode": "custom",
		"name": "Lâm Tự",
		"gender": "female",
		"origin": "tan_tu",
		"thien_phu": {"ngo_tinh": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50},
		"purities": {"hoa": 60},
		"variants": [],
		"edge": true,
		"birth_mode": "tu_dinh",
		"defer_perk_pick": true,
	})
	assert_true(bool(res_s.ok), "deferred self-made new_game succeeds")
	assert_eq(s_self.pending_perk_offer, all_ids, "tu_dinh defer populates all 8 perks")
	assert_eq(s_self.pending_perk_context, "birth", "self-made context is birth")
	assert_eq(s_self.player.perks, [], "self-made player.perks remains empty while waiting")

	# Unconditional _guard() lock: BOTH timed (_guard(true)) and zero-time (_guard(false) + specialized) actions refuse.
	var snap_before: String = _state_json(s_fated)
	var rng_before: int = s_fated.rng.state
	var other_place: String = ""
	for p in s_fated.db.all("places"):
		if str(p.id) != s_fated.player.location_id:
			other_place = str(p.id)
			break
	var frontier: Array = s_fated.tree.frontier(s_fated.player, s_fated.gd)
	var node_id: int = int(frontier[0]) if not frontier.is_empty() else 1

	var blocked_calls := {
		"cultivate": s_fated.cultivate(1),
		"explore": s_fated.explore(),
		"travel": s_fated.travel(other_place),
		"breakthrough": s_fated.breakthrough(),
		"tree_allocate": s_fated.tree_allocate(node_id, false),
		"plant": s_fated.plant("missing_herb"),
		"equip": s_fated.equip("missing_item"),
		"use_item": s_fated.use_item("missing_item"),
		"buy": s_fated.buy("missing_item"),
		"refine_guard": s_fated._guard_refining_event(),
		"talisman_guard_0": s_fated._guard_talisman_action(false),
		"talisman_guard_1": s_fated._guard_talisman_action(true),
		"companion_guard_0": s_fated._guard_companion_action(false),
		"companion_guard_1": s_fated._guard_companion_action(true),
		"draw_talisman": s_fated.draw_talisman({"template_id": "hoa_cau"}),
		"toggle_utility": s_fated.toggle_utility_talisman({"context": "breakthrough", "template_id": "pha_canh", "on": false}),
		"fight_prep": s_fated.set_fight_prep_talisman({"kind": "offense_prep", "template_id": "hoa_cau"}),
		"phu_bao_latch": s_fated.set_phu_bao_safety_latch(true),
	}
	for label in blocked_calls:
		var out: Dictionary = blocked_calls[label]
		assert_false(bool(out.get("ok", true)), "%s refused while perk pick pending" % label)
		assert_eq(str(out.get("reason", "")), "perk_pick_waiting", "%s reason == perk_pick_waiting" % label)
		assert_eq(Array(out.get("lines", [])), ["Choose your Destiny Perk (Thiên mệnh) first."], "%s exact refusal line" % label)

	# Read-only GameQuery inspection remains open with zero mutation.
	var ch_view: Dictionary = GameQuery.character(s_fated)
	var pl_view: Dictionary = GameQuery.player(s_fated)
	var sv_view: Dictionary = GameQuery.succession_view(s_fated)
	assert_eq(str(ch_view.get("id", "")), s_fated.player.id, "GameQuery.character works while perk pick waits")
	assert_eq(str(pl_view.get("name", "")), "Lâm Thiên", "GameQuery.player works while perk pick waits")
	assert_eq(Array(sv_view.get("pending_perk_offer", [])), s_fated.pending_perk_offer, "GameQuery.succession_view exposes pending_perk_offer")
	assert_eq(_state_json(s_fated), snap_before, "blocked actions and GameQuery reads caused 0 state mutation")
	assert_eq(s_fated.rng.state, rng_before, "blocked actions and GameQuery reads caused 0 RNG draws")

	# TurnController routing and pending_blocker() strict precedence: life_over -> perk_pick -> event -> mercy -> none.
	var tc := TurnController.new(s_fated)
	assert_eq(str(s_fated.pending_blocker().kind), "perk_pick", "pending_blocker reports perk_pick")
	assert_eq(tc.button_label(), "Choose Destiny Perk", "TurnController.button_label returns 'Choose Destiny Perk'")
	var g_tc: Dictionary = tc.gate()
	assert_false(bool(g_tc.ok), "TurnController.gate blocks End Turn while perk_pick pending")
	assert_eq(str(g_tc.blocker), "perk_pick", "TurnController.gate blocker == perk_pick")

	# Precedence test: perk_pick beats event & mercy; life_over beats perk_pick.
	s_fated.pending_event = {"id": "ev_prec", "title": "Storm", "choices": []}
	s_fated.pending_mercy = {"title": "Mercy", "target_id": "p2"}
	assert_eq(str(s_fated.pending_blocker().kind), "perk_pick", "perk_pick outranks event and mercy")
	s_fated.life_over = true
	assert_eq(str(s_fated.pending_blocker().kind), "life_over", "life_over outranks perk_pick")
	s_fated.life_over = false
	s_fated.pending_event = {}
	s_fated.pending_mercy = {}

	# (c) Backwards-compatible default (defer_perk_pick omitted) applies 1 perk immediately.
	var s_def := _cached(4242, {"mode": "roll", "name": "Mặc Định", "gender": "male", "origin": "tan_tu", "edge": true})
	assert_eq(s_def.player.perks.size(), 1, "default defer_perk_pick=false applies 1 perk immediately")
	assert_eq(s_def.pending_perk_offer, [], "default pending_perk_offer == []")
	assert_eq(s_def.pending_perk_context, "", "default pending_perk_context == ''")

	# Explicit valid spec.perk alongside defer_perk_pick: true also applies immediately in one step.
	var s_explicit := _cached(4242, {
		"mode": "roll", "name": "Chỉ Định", "gender": "male", "origin": "tan_tu",
		"edge": true, "perk": "dao_cot", "defer_perk_pick": true,
	})
	assert_eq(s_explicit.player.perks, ["dao_cot"], "explicit valid spec.perk applies immediately")
	assert_eq(s_explicit.pending_perk_offer, [], "explicit perk leaves pending_perk_offer empty")

	# Edge case: edge == false with defer_perk_pick: true leaves both pending_perk_offer and player.perks empty.
	var s_plain := _cached(4242, {
		"mode": "roll", "name": "Phàm Nhân", "gender": "male", "origin": "tan_tu",
		"edge": false, "defer_perk_pick": true,
	})
	assert_eq(s_plain.pending_perk_offer, [], "edge=false leaves pending_perk_offer empty")
	assert_eq(s_plain.pending_perk_context, "", "edge=false leaves pending_perk_context empty")
	assert_eq(s_plain.player.perks, [], "edge=false leaves player.perks empty")


# ==============================================================================
# AC-2: commit_perk(), rating refresh, achievement parity, & SAVE_VERSION = 3 reload safety
# ==============================================================================

func test_ac2_commit_perk_ratings_achievements_reload_safety_and_tampered_refusal() -> void:
	var s := _cached(5151, {
		"mode": "roll", "name": "Hồ Điệp", "gender": "female", "origin": "tan_tu",
		"edge": true, "birth_mode": "thien_dinh", "defer_perk_pick": true,
	}, true)
	assert_eq(s.pending_perk_offer.size(), 3, "precondition: 3 offered birth perks")
	var offer0: Array = s.pending_perk_offer.duplicate(true)
	var chosen: String = str(offer0[1])

	# Pick an unoffered valid perk id to test unoffered rejection.
	var unoffered: String = ""
	for p in ProgressionEdges.perks(s.gd):
		var pid: String = str(p.id)
		if not offer0.has(pid):
			unoffered = pid
			break
	assert_true(unoffered != "", "found an unoffered valid perk id")

	# (1) Save via to_dict() JSON round-trip and reload into a fresh session: exact offer restored, zero reroll.
	var saved_dict: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict(), "", false, true))
	assert_eq(int(saved_dict.get("version", 0)), GameSession.SAVE_VERSION, "SAVE_VERSION == 3")
	var loaded := _make_session(true)
	var lr: Dictionary = loaded.load_dict(saved_dict)
	assert_true(bool(lr.ok), "reload while perk pick pending succeeds: %s" % str(lr.lines))
	assert_eq(loaded.pending_perk_offer, offer0, "reload restores exact same pending_perk_offer (zero reroll)")
	assert_eq(loaded.pending_perk_context, "birth", "reload restores pending_perk_context == 'birth'")
	assert_eq(loaded.player.perks, [], "player.perks still empty after reload")
	assert_eq(str(loaded.pending_blocker().kind), "perk_pick", "blocker remains perk_pick after reload")

	# (2) Invalid and unoffered commits return ok == false with zero mutation.
	var before_bad: String = _state_json(loaded)
	var r_bad1: Dictionary = loaded.commit_perk("invalid_id")
	var r_bad2: Dictionary = loaded.commit_perk(unoffered)
	var r_bad3: Dictionary = loaded.commit_perk("")
	assert_false(bool(r_bad1.ok), "invalid_id refused")
	assert_false(bool(r_bad2.ok), "unoffered perk refused")
	assert_false(bool(r_bad3.ok), "empty perk id refused")
	assert_eq(loaded.pending_perk_offer, offer0, "pending_perk_offer intact after invalid commits")
	assert_eq(loaded.player.perks, [], "player.perks untouched after invalid commits")
	assert_eq(_state_json(loaded), before_bad, "invalid commits caused 0 state mutation")

	# (3) Valid commit_perk(p1) applies p1, clears offer, refreshes ratings, checks achievements, unlocks actions.
	# Trigger an achievement condition (e.g. dan_dao level 6 -> dan_su) to verify _check_achievements() parity.
	loaded.player.skills["dan_dao"] = {"level": 6, "xp": 0.0}
	var commit_res: Dictionary = loaded.commit_perk(chosen)
	assert_true(bool(commit_res.ok), "commit_perk(p1) succeeds: %s" % str(commit_res))
	assert_eq(str(commit_res.get("perk_id", "")), chosen, "result echoes committed perk_id")
	assert_true(commit_res.has("newly_earned_achievements") and commit_res["newly_earned_achievements"] is Array, "result carries newly_earned_achievements Array")
	var earned_ids: Array = Array(commit_res["newly_earned_achievements"]).map(func(a): return str(a.get("id", "")))
	assert_true(earned_ids.has("dan_su"), "commit_perk invokes _check_achievements() parity")
	assert_true(Array(commit_res.get("lines", [])).size() > 0, "commit_perk returns descriptive lines")

	assert_eq(loaded.player.perks, [chosen], "chosen perk p1 applied")
	assert_eq(loaded.pending_perk_offer, [], "pending_perk_offer cleared")
	assert_eq(loaded.pending_perk_context, "", "pending_perk_context cleared")
	assert_eq(str(loaded.pending_blocker().kind), "none", "pending_blocker unlocked to none")
	var rec_rate: Dictionary = loaded.db.get_record(RatingService.TABLE, loaded.player.id)
	assert_eq(str(rec_rate.get("state", "")), RatingService.RATED, "ratings refreshed after commit_perk")
	assert_eq(str(rec_rate.get("sig", "")), loaded.ratings.build_sig(loaded.db.get_record("people", loaded.player.id)), "rating sig matches committed perk build")

	var tc := TurnController.new(loaded)
	assert_true(bool(tc.gate().ok), "TurnController.gate unlocked after commit_perk")

	# Edge case: calling commit_perk(p1) a second time after clearing returns ok == false cleanly.
	var before_dup: String = _state_json(loaded)
	var dup_res: Dictionary = loaded.commit_perk(chosen)
	assert_false(bool(dup_res.ok), "second commit_perk after clearing returns ok == false")
	assert_eq(_state_json(loaded), before_dup, "second commit_perk causes 0 state mutation")

	# (4) Tampered saves with non-empty pending_perk_offer + life_over/ended refused pre-mutation.
	var target := _cached(9001, {"mode": "roll", "name": "Bảo Toàn", "gender": "male", "origin": "tan_tu"})
	var target_before: String = _state_json(target)

	var t_life_over: Dictionary = saved_dict.duplicate()
	t_life_over["life_over"] = true
	t_life_over["playthrough_status"] = KarmicRules.STATUS_ACTIVE
	t_life_over["pending_perk_offer"] = [chosen]
	assert_false(bool(target.load_dict(t_life_over).ok), "non-empty offer + life_over=true refused")
	assert_eq(_state_json(target), target_before, "target session unmutated after life_over tamper")

	var t_ended: Dictionary = _tamper_player_dead(saved_dict)
	t_ended["life_over"] = true
	t_ended["playthrough_status"] = KarmicRules.STATUS_ENDED
	t_ended["pending_perk_offer"] = [chosen]
	assert_false(bool(target.load_dict(t_ended).ok), "non-empty offer + playthrough_status=ended refused")
	assert_eq(_state_json(target), target_before, "target session unmutated after ended tamper")

	var t_succ: Dictionary = _tamper_player_dead(saved_dict)
	t_succ["life_over"] = true
	t_succ["playthrough_mode"] = KarmicRules.MODE_CONTINUE
	t_succ["playthrough_status"] = KarmicRules.STATUS_SUCCESSION
	t_succ["pending_perk_offer"] = [chosen]
	assert_false(bool(target.load_dict(t_succ).ok), "non-empty offer + playthrough_status=succession refused")
	assert_eq(_state_json(target), target_before, "target session unmutated after succession tamper")


# ==============================================================================
# AC-3: Continue-mode heir & rebirth two-step 3 + perk_extra & unheld == 0 skip
# ==============================================================================

func test_ac3_continue_heir_and_rebirth_two_step_perk_extra_and_unheld_zero() -> void:
	var s := _cached(6161, {
		"mode": "roll", "name": "Tổ Sư", "gender": "male", "origin": "tan_tu",
		"edge": true, "playthrough_mode": KarmicRules.MODE_CONTINUE,
	})
	var heir_one_perk: String = _make_disciple_heir(s, 0, ["dao_cot"])
	var all_perk_ids: Array = ProgressionEdges.perks(s.gd).map(func(p): return str(p.id))
	var heir_all_perks: String = _make_disciple_heir(s, 0, all_perk_ids)
	var heir_explicit: String = _make_disciple_heir(s, 0, ["dao_cot"])

	s.karma = 5
	s._end_life("Old age", "", "old_age")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "Continue mode enters succession")
	var succ_snap: Dictionary = s.to_dict()

	# 1. Heir with ["dao_cot"] (unheld == 7) + perk_extra: 2 + defer_perk_pick: true -> 5 distinct unheld offers.
	var s_heir := _make_session(false)
	assert_true(bool(s_heir.load_dict(succ_snap).ok))
	var hr: Dictionary = s_heir.succeed_heir(heir_one_perk, {"perk_extra": 2, "defer_perk_pick": true})
	assert_true(bool(hr.ok), "deferred succeed_heir succeeds: %s" % str(hr))
	assert_eq(s_heir.pending_perk_offer.size(), 5, "heir receives 3 + 2 = 5 perk offers")
	assert_eq(_distinct_count(s_heir.pending_perk_offer), 5, "all 5 heir offers are distinct")
	assert_false(s_heir.pending_perk_offer.has("dao_cot"), "heir offer excludes already-held 'dao_cot'")
	assert_eq(s_heir.pending_perk_context, "heir", "pending_perk_context == 'heir'")
	assert_eq(s_heir.player.perks, ["dao_cot"], "heir still holds only 'dao_cot' before commit_perk")
	assert_eq(_talisman_qty(s_heir, "pha_canh"), 0, "heir receives 0 starting Phá Cảnh Phù")

	# Reload preserves exact 5 heir offers, and commit_perk(offered[3]) grants offered[3] (not offered[0]).
	var heir_offer: Array = s_heir.pending_perk_offer.duplicate(true)
	var heir_pick: String = str(heir_offer[3])
	var heir_save: Dictionary = JSON.parse_string(JSON.stringify(s_heir.to_dict(), "", false, true))
	var s_heir_re := _make_session(false)
	assert_true(bool(s_heir_re.load_dict(heir_save).ok), "heir pending-pick save reloads")
	assert_eq(s_heir_re.pending_perk_offer, heir_offer, "reload preserves exact 5 heir offers")
	assert_eq(s_heir_re.pending_perk_context, "heir", "reload preserves context == 'heir'")
	var hc: Dictionary = s_heir_re.commit_perk(heir_pick)
	assert_true(bool(hc.ok), "commit_perk(offered[3]) succeeds")
	assert_true(s_heir_re.player.perks.has("dao_cot") and s_heir_re.player.perks.has(heir_pick), "heir now holds dao_cot + offered[3]")
	assert_false(s_heir_re.player.perks.has(str(heir_offer[0])), "offered[0] was NOT silently applied")
	assert_eq(s_heir_re.pending_perk_offer, [], "heir pending_perk_offer cleared")

	# 2. Rebirth with perk_extra: 3 + defer_perk_pick: true -> 6 distinct offers + 2 starting Phá Cảnh Phù.
	var s_reb := _make_session(false)
	assert_true(bool(s_reb.load_dict(succ_snap).ok))
	var rr: Dictionary = s_reb.succeed_rebirth({
		"name": "Tái Sinh Giả", "origin": "tan_tu", "perk_extra": 3, "defer_perk_pick": true,
	})
	assert_true(bool(rr.ok), "deferred succeed_rebirth succeeds: %s" % str(rr))
	assert_eq(s_reb.pending_perk_offer.size(), 6, "rebirth receives 3 + 3 = 6 perk offers")
	assert_eq(_distinct_count(s_reb.pending_perk_offer), 6, "all 6 rebirth offers are distinct")
	assert_eq(s_reb.pending_perk_context, "rebirth", "pending_perk_context == 'rebirth'")
	assert_eq(s_reb.player.perks, [], "reborn perks empty before commit_perk")
	assert_eq(_talisman_qty(s_reb, "pha_canh"), 2, "reborn receives 2 starting Phá Cảnh Phù")

	var reb_offer: Array = s_reb.pending_perk_offer.duplicate(true)
	var reb_pick: String = str(reb_offer[4])
	var reb_save: Dictionary = JSON.parse_string(JSON.stringify(s_reb.to_dict(), "", false, true))
	var s_reb_re := _make_session(false)
	assert_true(bool(s_reb_re.load_dict(reb_save).ok), "rebirth pending-pick save reloads")
	assert_eq(s_reb_re.pending_perk_offer, reb_offer, "reload preserves exact 6 rebirth offers")
	assert_eq(s_reb_re.pending_perk_context, "rebirth", "reload preserves context == 'rebirth'")
	assert_true(bool(s_reb_re.commit_perk(reb_pick).ok), "commit_perk(offered[4]) succeeds on rebirth")
	assert_eq(s_reb_re.player.perks, [reb_pick], "reborn received exact chosen perk offered[4]")

	# 3. Synthetic 8-perk heir (unheld == 0) skips picking cleanly with pending_perk_offer == [].
	var s_full := _make_session(false)
	assert_true(bool(s_full.load_dict(succ_snap).ok))
	var fr: Dictionary = s_full.succeed_heir(heir_all_perks, {"defer_perk_pick": true})
	assert_true(bool(fr.ok), "8-perk heir succession succeeds: %s" % str(fr))
	assert_eq(s_full.pending_perk_offer, [], "unheld == 0 skips picking cleanly")
	assert_eq(s_full.pending_perk_context, "", "unheld == 0 leaves context empty")
	assert_eq(str(s_full.pending_blocker().kind), "none", "unheld == 0 leaves actions unlocked")

	# 4. Edge case: passing explicit opts.perk alongside defer_perk_pick: true applies immediately in one step.
	var s_exp := _make_session(false)
	assert_true(bool(s_exp.load_dict(succ_snap).ok))
	var er: Dictionary = s_exp.succeed_heir(heir_explicit, {"perk": "tho_nguyen", "defer_perk_pick": true})
	assert_true(bool(er.ok), "explicit opts.perk + defer_perk_pick succeeds: %s" % str(er))
	assert_eq(s_exp.pending_perk_offer, [], "explicit opts.perk bypasses deferred offer")
	assert_eq(s_exp.pending_perk_context, "", "explicit opts.perk leaves context empty")
	assert_true(s_exp.player.perks.has("tho_nguyen"), "explicit opts.perk applied immediately")


# ==============================================================================
# AC-4: PE-B03 succession view fields & GameQuery.character() fate pure-peek contract
# ==============================================================================

func test_ac4_succession_views_and_game_query_character_fate_pure_peek() -> void:
	var s := _cached(7171, {
		"mode": "roll", "name": "Thiên Vận", "gender": "male", "origin": "tan_tu",
		"edge": true, "playthrough_mode": KarmicRules.MODE_CONTINUE, "defer_perk_pick": true,
	})
	var heir_id: String = _make_disciple_heir(s, 0, ["dao_cot"])
	var npc_id: String = heir_id

	# Check GameQuery.character() fate contract across QR (r=0, used=1), FE/CF/NS, DT (r=4), NPC, and edge=false.
	s.co_duyen_used = {0: 1}
	var state_before_char: String = _state_json(s)
	var rng_before_char: int = s.rng.state

	var qr_char: Dictionary = GameQuery.character(s)
	assert_eq(_state_json(s), state_before_char, "GameQuery.character(player) is pure-peek")
	assert_eq(s.rng.state, rng_before_char, "GameQuery.character(player) consumes 0 RNG draws")
	var qr_fate: Dictionary = Dictionary(qr_char.get("fate", {}))
	assert_true(bool(qr_fate.get("edge_on", false)), "QR protagonist edge_on == true")
	assert_near(float(qr_fate.get("gate_bonus_pp", -1.0)), 18.0, 1e-6, "QR protagonist gate_bonus_pp == 18.0")
	assert_eq(int(qr_fate.get("co_duyen_left", -1)), 2, "QR protagonist co_duyen_left == 2")
	assert_eq(int(qr_fate.get("co_duyen_limit", -1)), 3, "QR protagonist co_duyen_limit == 3")

	# Check NPC target emits edge_on == false and all zeros.
	var npc_char: Dictionary = GameQuery.character(s, npc_id)
	assert_eq(_state_json(s), state_before_char, "GameQuery.character(npc) is pure-peek")
	assert_eq(s.rng.state, rng_before_char, "GameQuery.character(npc) consumes 0 RNG draws")
	var npc_fate: Dictionary = Dictionary(npc_char.get("fate", {}))
	assert_false(bool(npc_fate.get("edge_on", true)), "NPC edge_on == false")
	assert_near(float(npc_fate.get("gate_bonus_pp", -1.0)), 0.0, 1e-6, "NPC gate_bonus_pp == 0.0")
	assert_eq(int(npc_fate.get("co_duyen_left", -1)), 0, "NPC co_duyen_left == 0")
	assert_eq(int(npc_fate.get("co_duyen_limit", -1)), 0, "NPC co_duyen_limit == 0")

	# Mutating returned GameQuery.character() fate does not mutate session or WorldDB.
	qr_fate["edge_on"] = false
	qr_fate["gate_bonus_pp"] = 999.0
	(qr_fate["perks"] as Array).append({"id": "tampered"})
	assert_eq(_state_json(s), state_before_char, "mutating returned fate never mutates session")

	# Active pending_perk_offer isolation through succession_view.
	var sv_active: Dictionary = GameQuery.succession_view(s)
	assert_eq(_state_json(s), state_before_char, "GameQuery.succession_view is pure-peek")
	assert_eq(s.rng.state, rng_before_char, "GameQuery.succession_view consumes 0 RNG draws")
	assert_eq(int(sv_active.get("total_perks", 0)), 8, "root succession_view total_perks == 8")
	assert_eq(int(sv_active.get("unheld_perks", 0)), 8, "root succession_view unheld_perks == 8")
	assert_eq(Array(sv_active.get("pending_perk_offer", [])), s.pending_perk_offer, "root succession_view exposes pending_perk_offer")
	(sv_active["pending_perk_offer"] as Array).append("mutated_id")
	assert_false(s.pending_perk_offer.has("mutated_id"), "mutating returned pending_perk_offer never mutates session")

	# Check DT protagonist (r == 4): edge_on == true, gate_bonus_pp == 0.0, co_duyen_left == 0, co_duyen_limit == 0.
	s.player.realm_index = 4
	s.player.level = int(Ladder.band(s.gd, 4)[0])
	s.player.stage = Ladder.stage_of_level(s.gd, s.player.level)
	s.sync_player()
	var dt_before: String = _state_json(s)
	var dt_fate: Dictionary = Dictionary(GameQuery.character(s).get("fate", {}))
	assert_eq(_state_json(s), dt_before, "DT GameQuery.character is pure-peek")
	assert_true(bool(dt_fate.get("edge_on", false)), "DT protagonist edge_on == true")
	assert_near(float(dt_fate.get("gate_bonus_pp", -1.0)), 0.0, 1e-6, "DT protagonist gate_bonus_pp == 0.0")
	assert_eq(int(dt_fate.get("co_duyen_left", -1)), 0, "DT protagonist co_duyen_left == 0")
	assert_eq(int(dt_fate.get("co_duyen_limit", -1)), 0, "DT protagonist co_duyen_limit == 0")

	# Check edge == false protagonist emits edge_on == false and all zeros.
	var s_off := _cached(7171, {"mode": "roll", "name": "Vô Mệnh", "gender": "male", "origin": "tan_tu", "edge": false})
	var off_before: String = _state_json(s_off)
	var off_fate: Dictionary = Dictionary(GameQuery.character(s_off).get("fate", {}))
	assert_eq(_state_json(s_off), off_before, "edge=false GameQuery.character is pure-peek")
	assert_false(bool(off_fate.get("edge_on", true)), "edge=false edge_on == false")
	assert_near(float(off_fate.get("gate_bonus_pp", -1.0)), 0.0, 1e-6, "edge=false gate_bonus_pp == 0.0")
	assert_eq(int(off_fate.get("co_duyen_left", -1)), 0, "edge=false co_duyen_left == 0")
	assert_eq(int(off_fate.get("co_duyen_limit", -1)), 0, "edge=false co_duyen_limit == 0")

	# Continue-mode death with heir holding ["dao_cot"]: verify KarmicRules.heir_candidates,
	# GameSession.succession_options, and GameQuery.succession_view + deep-copy isolation.
	s.karma = 5
	s._end_life("Old age", "", "old_age")
	var death_before: String = _state_json(s)
	var death_rng_before: int = s.rng.state

	var cands: Array = KarmicRules.heir_candidates(s.gd, s.db, s.player.id, "", s.karma, s._last_death_disciples)
	var opts: Dictionary = s.succession_options()
	var view: Dictionary = GameQuery.succession_view(s)

	assert_eq(_state_json(s), death_before, "succession reads are byte-identical pure-peek")
	assert_eq(s.rng.state, death_rng_before, "succession reads consume 0 RNG draws")

	assert_eq(cands.size(), 1, "one eligible heir candidate")
	assert_eq(Array(cands[0].get("perks", [])), ["dao_cot"], "heir_candidates emits perks == ['dao_cot']")
	assert_eq(int(cands[0].get("unheld_perks", -1)), 7, "heir_candidates emits unheld_perks == 7")

	assert_eq(int(opts.get("total_perks", 0)), 8, "succession_options total_perks == 8")
	assert_eq(int(opts.get("unheld_perks", 0)), 8, "succession_options unheld_perks == 8")
	assert_eq(Array(opts.get("pending_perk_offer", ["x"])), [], "succession_options pending_perk_offer == [] on death")

	assert_eq(int(view.get("total_perks", 0)), 8, "succession_view total_perks == 8")
	assert_eq(int(view.get("unheld_perks", 0)), 8, "succession_view unheld_perks == 8")
	assert_eq(Array(view.get("pending_perk_offer", ["x"])), [], "succession_view pending_perk_offer == [] on death")
	var vh0: Dictionary = Array(view.get("heirs", []))[0]
	assert_eq(Array(vh0.get("perks", [])), ["dao_cot"], "succession_view heir row emits perks == ['dao_cot']")
	assert_eq(int(vh0.get("unheld_perks", -1)), 7, "succession_view heir row emits unheld_perks == 7")

	# Deep-copy isolation: mutating returned heir perks must not touch WorldDB.
	(vh0["perks"] as Array).append("tho_nguyen")
	assert_eq(Array(s.db.get_record("people", heir_id).get("perks", [])), ["dao_cot"], "mutating succession_view heir perks leaves WorldDB untouched")
