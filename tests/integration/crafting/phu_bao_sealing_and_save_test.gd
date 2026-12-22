extends DaoTestSuite
## M1 Talismans Story 003 (m1-tl-003): Phù Bảo Stepped Sealing, Non-Cancelling `sealing_job`,
## `W1` Root Death Escrow Restoration, `Market.sell` Reserved Refusal, & `SAVE_VERSION = 3`
## Round-Trip / Orphan Sanitizer / Legacy Migration.
## Spec: design/gdd/talismans.md (Rule 5d, F5, States Table 1, AC-TL-12a, AC-TL-12b, AC-TL-18) + EPIC.md W1.

static var _cached_succ_seed: int = -1
static var _cached_fail_seed: int = -1
static var _clean_tick1_cache: Dictionary = {}


func after() -> void:
	_clean_tick1_cache.clear()
	super.after()


static func _gd_fast() -> GameData:
	return TestFixtures.small_game_data()


func _empty_session() -> GameSession:
	var gd := _gd_fast()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	return track_session(s)


func _session(seed_val: int = 18003, mode: String = "one_life") -> GameSession:
	var s := TestFixtures.cached_session(18003, {
		"mode": "roll", "name": "Phù Bảo Sư", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	}, _gd_fast())
	s.seed_value = seed_val
	s.rng.seed = seed_val
	s.playthrough_mode = mode
	s.pending_event = {}
	s.pending_mercy = {}
	s.pending_perk_offer = []
	return track_session(s)


func _fire_sword_art() -> Dictionary:
	return {
		"id": "fire_sword_direct",
		"name": "Xích Viêm Kiếm Quyết",
		"source": "art",
		"kind": "elem",
		"element": "hoa",
		"c_art": 3.5,
		"cost_share": 0.08,
		"cooldown": 4.0,
		"tags": ["hoa", "fire", "hit", "sword"],
	}


func _setup_t2_sealer(s: GameSession, start_lt: int = 10000, tp_pct: float = 20.0, with_calligrapher: bool = false) -> Dictionary:
	var c: Character = s.player
	c.realm_index = 2
	c.stage = 0
	c.level = 41
	c.level_peak = 41
	c.age = 40.0
	c.vitality = 1.0
	c.linh_thach = start_lt
	c.thien_phu["than_hon"] = 80
	c.thien_phu["khi_van"] = 0
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 70.0, "thuy": 50.0}
	c.skills["phu_luc"] = {"level": 6, "xp": 0.0}
	c.sealing_job = null
	c.sealing_exhaustion_seasons = 0
	c.known_talisman_patterns = ["phu_bao_t2"]
	c.npc_traits = {"personality": [], "calling": "", "fate": [], "gained": []}
	if with_calligrapher:
		c.npc_traits["calling"] = "calligrapher"
	c.quest_boons = []
	if tp_pct != 0.0:
		c.quest_boons.append({
			"quest_id": "test_tp_boon",
			"title": "Sealer Mastery Test Boon",
			"mods": [{"stat": "talisman_power_pct", "value": tp_pct}],
		})
	# Remove pre-existing player materials/herbs to keep inventory fixture exact.
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) in ["material", "herb", "talisman"]:
			s.db.remove("items", str(it.id))
	var mat_rec: Dictionary = s.items.material("huyen_hoang_thach", 30)
	mat_rec["owner_id"] = c.id
	var mat_id: String = s.db.add("items", mat_rec)
	var cat_rec: Dictionary = s.items.material("xich_dong", 1)
	cat_rec["owner_id"] = c.id
	var cat_id: String = s.db.add("items", cat_rec)
	s.sync_player()
	return {"mat_id": mat_id, "cat_id": cat_id, "art_def": _fire_sword_art()}


func _set_tp(s: GameSession, tp_pct: float) -> void:
	s.player.quest_boons = [{
		"quest_id": "test_tp_boon",
		"title": "Sealer Mastery Test Boon",
		"mods": [{"stat": "talisman_power_pct", "value": tp_pct}],
	}]
	s.sync_player()


func _find_seed_for_sealing_outcome(want_success: bool, with_calligrapher: bool) -> int:
	if want_success and not with_calligrapher and _cached_succ_seed >= 0:
		return _cached_succ_seed
	if (not want_success) and with_calligrapher and _cached_fail_seed >= 0:
		return _cached_fail_seed
	for cand in range(9000, 9100):
		var s := _session(cand)
		var fx: Dictionary = _setup_t2_sealer(s, 10000, 20.0, with_calligrapher)
		var b: Dictionary = s.multi_begin("seal_phu_bao", {
			"tier": 2,
			"sealed_art_id": "fire_sword_direct",
			"pattern_id": "phu_bao_t2",
			"art_def": fx.art_def,
		})
		if not bool(b.ok):
			continue
		s.multi_step()
		_set_tp(s, 40.0)
		var r2: Dictionary = s.multi_step()
		if bool(r2.get("done", false)) and bool(r2.get("success", false)) == want_success:
			if want_success and not with_calligrapher:
				_cached_succ_seed = cand
			elif (not want_success) and with_calligrapher:
				_cached_fail_seed = cand
			return cand
	return -1


func _non_fatal_event(place_id: String) -> Dictionary:
	return {
		"id": "test_sealing_pause_ev",
		"title": "Passing Traveller",
		"text": "A wandering cultivator nods respectfully outside your workshop.",
		"description": "A wandering cultivator nods respectfully outside your workshop.",
		"place_id": place_id,
		"source": "test_boundary",
		"choices": [{
			"label": "Acknowledge and return to work",
			"always": [],
			"check": {"type": "none"},
			"success": {"text": "You return to your brush calmly.", "effects": []},
			"failure": {"text": "You return to your brush calmly.", "effects": []},
		}],
	}


func _fatal_event(place_id: String) -> Dictionary:
	return {
		"id": "test_sealing_fatal_ev",
		"title": "Sudden Qi Backlash",
		"text": "A catastrophic tremor shatters the sealing chamber.",
		"description": "A catastrophic tremor shatters the sealing chamber.",
		"place_id": place_id,
		"source": "test_boundary_fatal",
		"choices": [{
			"label": "Endure the backlash",
			"always": [],
			"check": {"type": "none"},
			"success": {"text": "The backlash proves fatal.", "effects": [{"type": "khi_huyet_loss_pct", "amount": 200}]},
			"failure": {"text": "The backlash proves fatal.", "effects": [{"type": "khi_huyet_loss_pct", "amount": 200}]},
		}],
	}


func _make_living_heir(s: GameSession) -> String:
	var heir_id: String = s.db.add("people", {
		"name": "Lâm Kế Thừa",
		"gender": "male",
		"age": 22.0,
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 1,
		"stage": 0,
		"level": 15,
		"linh_thach": 500,
		"parent_id": s.player.id,
		"location_id": s.player.location_id,
		"sect_id": "",
		"traits": [],
		"thien_phu": {"than_hon": 50, "can_cot": 50, "ngo_tinh": 50, "khi_van": 50, "mi_luc": 50},
		"linh_can": {"elements": {"hoa": 60.0}, "variants": {}, "road": {}},
	})
	s.db.note_child(s.player.id, heir_id)
	return heir_id


func _count_material_qty(db: WorldDB, owner_id: String, tpl: String, only_unreserved: bool = false) -> int:
	var total: int = 0
	for it in db.items_of(owner_id):
		if str(it.get("kind", "")) == "material" and str(it.get("template", "")) == tpl:
			if only_unreserved and bool(it.get("reserved", false)):
				continue
			total += int(it.get("qty", 0))
	return total


## Returns a T2 sealing session that has completed Tick 1 cleanly (`seasons_remaining == 1`,
## not paused by an incidental queued world hook such as `on_secret_realm`), ready for Tick 2 assertions.
## Fails closed if Tick 1 errors, finishes early, or pauses for any non-event stop reason.
func _session_after_clean_tick1(start_seed: int, mode: String = "one_life", with_heir: bool = false) -> Dictionary:
	var cache_key: String = "%d|%s|%d" % [start_seed, mode, 1 if with_heir else 0]
	if not _clean_tick1_cache.has(cache_key):
		var built := false
		for cand in range(start_seed, start_seed + 64):
			var s := _session(cand, mode)
			var fx: Dictionary = _setup_t2_sealer(s, 10000, 20.0, false)
			var home_p: Dictionary = s.db.get_record("places", s.player.home_id)
			if home_p.has("qi") and home_p.qi is Dictionary:
				home_p.qi["abode"] = {}
				home_p.qi["layer1"] = {}
			var heir_id: String = ""
			var heir_lt_before: int = 0
			if with_heir:
				heir_id = _make_living_heir(s)
				heir_lt_before = int(s.db.get_record("people", heir_id).get("linh_thach", 0))
			var b: Dictionary = s.multi_begin("seal_phu_bao", {
				"tier": 2,
				"sealed_art_id": "fire_sword_direct",
				"pattern_id": "phu_bao_t2",
				"art_def": fx.art_def,
			})
			if not bool(b.get("ok", false)):
				return {"ok": false, "reason": "multi_begin failed: %s" % str(b)}
			var st1: Dictionary = s.multi_step()
			if not bool(st1.get("ok", false)) or bool(st1.get("done", false)):
				return {"ok": false, "reason": "Tick 1 unexpected result: %s" % str(st1)}
			if bool(st1.get("paused", false)):
				if str(st1.get("stop_reason", "")) == "blocking_event":
					continue
				return {"ok": false, "reason": "Tick 1 paused for non-event reason: %s" % str(st1)}
			_clean_tick1_cache[cache_key] = {
				"snap": s.to_dict(true),
				"fx": fx,
				"seed": cand,
				"heir_id": heir_id,
				"heir_lt_before": heir_lt_before,
			}
			built = true
			break
		if not built:
			return {"ok": false, "reason": "no uninterrupted Tick 1 seed found in [%d, %d)" % [start_seed, start_seed + 64]}
	var entry: Dictionary = _clean_tick1_cache[cache_key] as Dictionary
	var s_out: GameSession = _empty_session()
	var lr: Dictionary = s_out.load_dict(entry["snap"] as Dictionary, false, true)
	if not bool(lr.get("ok", false)):
		return {"ok": false, "reason": "load_dict failed on cached Tick 1: %s" % str(lr)}
	var cont: Dictionary = s_out.multi_continue()
	if not bool(cont.get("ok", false)):
		return {"ok": false, "reason": "multi_continue failed on cached Tick 1: %s" % str(cont)}
	return {
		"ok": true,
		"session": s_out,
		"fx": (entry["fx"] as Dictionary).duplicate(true),
		"seed": int(entry["seed"]),
		"heir_id": str(entry["heir_id"]),
		"heir_lt_before": int(entry["heir_lt_before"]),
	}


# --- AC-1: Multi-Season Escrow, Live Drawn Stats, Purse Math, & Sealing Exhaustion ---------------

func test_ac1_multi_season_sealing_escrow_live_drawn_stats_purse_math_and_exhaustion() -> void:
	# 1. Forced-success seed: verify T2/T3/T4 ink_pb exactness (ink_cut-exempt) and pure-peek non-mutation.
	var succ_seed: int = _find_seed_for_sealing_outcome(true, false)
	assert_true(succ_seed >= 0, "found deterministic forced-success seed")
	var s := _session(succ_seed)
	assert_eq(s.talismans.phu_bao_ink_cost(2), 7875, "T2 ink_pb == 7,875 LT")
	assert_eq(s.talismans.phu_bao_ink_cost(3), 45000, "T3 ink_pb == 45,000 LT")
	assert_eq(s.talismans.phu_bao_ink_cost(4), 270000, "T4 ink_pb == 270,000 LT")
	assert_eq(s.talismans.phu_bao_full_value(2), 6300, "T2 V_q0 == 6,300 LT")
	assert_eq(s.talismans.phu_bao_full_value(3), 36000, "T3 V_q0 == 36,000 LT")
	assert_eq(s.talismans.phu_bao_full_value(4), 216000, "T4 V_q0 == 216,000 LT")
	assert_eq(s.talismans.phu_bao_v_req(2), 1200, "T2 V_pb == 1,200 LT")
	assert_eq(s.talismans.phu_bao_v_req(3), 6400, "T3 V_pb == 6,400 LT")
	assert_eq(s.talismans.phu_bao_v_req(4), 36000, "T4 V_pb == 36,000 LT")
	assert_eq(s.talismans.phu_bao_seasons_for(2), 2, "T2 takes 2 seasons")
	assert_eq(s.talismans.phu_bao_seasons_for(3), 3, "T3 takes 3 seasons")
	assert_eq(s.talismans.phu_bao_seasons_for(4), 4, "T4 takes 4 seasons")

	# 2. Full T2 fixture with live tp mutation (+20 -> +40) between Tick 1 & Tick 2.
	var fx: Dictionary = _setup_t2_sealer(s, 10000, 20.0, false)

	# Pure-peek preview leaves to_dict() and rng.state identical.
	var snap_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state
	var pv: Dictionary = s.preview_seal_phu_bao({
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fx.art_def,
	})
	assert_true(bool(pv.ok), "preview_seal_phu_bao ok: %s" % str(pv.reason))
	assert_eq(int(pv.ink), 7875, "preview ink == 7,875")
	assert_eq(int(pv.sealed_l4_pts), 15, "start preview sealed_l4_pts at tp=+20 is 15")
	assert_eq(s.rng.state, rng_before, "pure-peek preview draws 0 RNG")
	assert_eq(TestFixtures.state_digest(s), snap_before, "pure-peek preview does not mutate session")

	var season_start: int = s.season_index()
	var money_before := MoneyLedger.new(s.db, s.player)
	money_before.open_season()

	var b: Dictionary = s.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fx.art_def,
	})
	assert_true(bool(b.ok), "multi_begin seal_phu_bao succeeded: %s" % str(b.reason))
	assert_eq(int(b.planned_seasons), 2, "planned_seasons == 2")
	assert_eq(s.player.linh_thach, 2125, "purse dropped 10,000 -> 2,125 LT")
	assert_true(s.player.sealing_job is Dictionary, "8-field sealing_job created")
	var job: Dictionary = s.player.sealing_job as Dictionary
	assert_eq(job.size(), 8, "sealing_job has exact 8 persisted fields")
	assert_eq(int(job.tier), 2, "job.tier == 2")
	assert_eq(str(job.sealed_art_id), "fire_sword_direct", "job.sealed_art_id")
	assert_eq(str(job.sealed_element), "hoa", "job.sealed_element == hoa")
	assert_eq(str(job.pattern_id), "phu_bao_t2", "job.pattern_id")
	assert_eq(int(job.seasons_remaining), 2, "job.seasons_remaining == 2")
	assert_eq(int(job.reserved_ink), 7875, "job.reserved_ink == 7,875")
	assert_false(bool(job.pending_resolution), "job.pending_resolution == false at start")
	assert_near(MoneyLedger.new(s.db, s.player).season_check().gap, 0.0, 1e-6, "escrow deduction preserves ΔM == 0, gap == 0")

	# Verify exact partial-stack split: 30-unit huyen_hoang_thach split into 10 free + 20 reserved.
	var free_mat: Dictionary = s.db.get_record("items", str(fx.mat_id))
	assert_eq(int(free_mat.get("qty", 0)), 10, "free stack keeps exact 10 units")
	assert_false(bool(free_mat.get("reserved", false)), "free stack remains unreserved")
	var found_split_20: bool = false
	for rid in Array(job.reserved_items):
		var rit: Dictionary = s.db.get_record("items", str(rid))
		assert_true(bool(rit.get("reserved", false)), "reserved_items record has reserved == true")
		assert_eq(str(rit.get("reserved_reason", "")), Talismans.RESERVED_REASON_SEALING, "reserved_reason == talisman_sealing")
		if str(rit.get("template", "")) == "huyen_hoang_thach":
			assert_eq(int(rit.get("qty", 0)), 20, "split material record has exact 20 units")
			found_split_20 = true
	assert_true(found_split_20, "20-unit split record found in sealing_job.reserved_items")

	# Step Tick 1; verify auto-upkeep cannot dip into reserved_ink even with minimal unescrowed purse.
	var r1: Dictionary = s.multi_step()
	assert_true(bool(r1.ok), "Tick 1 succeeded")
	assert_false(bool(r1.done), "Tick 1 not yet done")
	assert_eq(int((s.player.sealing_job as Dictionary).seasons_remaining), 1, "seasons_remaining == 1 after Tick 1")
	assert_false(bool((s.player.sealing_job as Dictionary).pending_resolution), "pending_resolution == false after Tick 1")
	assert_eq(int((s.player.sealing_job as Dictionary).reserved_ink), 7875, "reserved_ink immune to auto-upkeep")

	# Mutate talisman_power_pct from +20 -> +40 between Tick 1 and Tick 2!
	_set_tp(s, 40.0)
	var purse_pre_t2: int = s.player.linh_thach

	# Step Tick 2 to completion.
	var r2: Dictionary = s.multi_step()
	assert_true(bool(r2.ok), "Tick 2 succeeded")
	assert_true(bool(r2.done), "Tick 2 completed sealing")
	assert_true(bool(r2.success), "forced-success seed succeeded")
	assert_eq(s.season_index() - season_start, 2, "exact 2 seasons elapsed")
	assert_eq(s.player.sealing_job, null, "sealing_job cleared on Drawn")
	assert_eq(int(r2.sealed_l4_pts), 18, "Drawn read LIVE tp=+40 -> sealed_l4_pts == 18 (NOT 15)")
	assert_eq(int(r2.ink_net), 7875, "ink_net == 7,875 LT burned once")
	assert_eq(int(r2.xp_gain), 150, "T2 Phu Bao success XP == 150")
	assert_near(MoneyLedger.new(s.db, s.player).season_check().gap, 0.0, 1e-6, "Drawn burn_craft preserves gap == 0")
	# Purse equals purse_pre_t2 (since 7,875 restored then 7,875 burned; any season-2 upkeep on home is unaffected if home upkeep is 0).
	assert_eq(s.player.linh_thach, purse_pre_t2, "success leaves exact unescrowed purse balance")
	# Verify created Phù Bảo item fields.
	var pb_id: String = str(r2.item_id)
	assert_true(pb_id != "", "created Phù Bảo item id non-empty")
	var pb: Dictionary = s.db.get_record("items", pb_id)
	assert_true(bool(pb.get("is_phu_bao", false)), "is_phu_bao == true")
	assert_eq(int(pb.get("tier", 0)), 2, "pb.tier == 2")
	assert_eq(int(pb.get("rarity", 0)), 4, "pb.rarity == 4 (tier + 2)")
	assert_eq(int(pb.get("charges", 0)), 3, "pb.charges == 3")
	assert_eq(int(pb.get("max_charges", 0)), 3, "pb.max_charges == 3")
	assert_eq(int(pb.get("v_q0", 0)), 6300, "pb.v_q0 == 6,300")
	assert_eq(int(pb.get("sealed_l4_pts", 0)), 18, "pb.sealed_l4_pts == 18")
	assert_true(bool(pb.get("blind_auto_arm", false)), "pb.blind_auto_arm == true")
	assert_false(ItemFactory.is_stackable(pb), "Phù Bảo is strictly non-merging")

	# Verify Sealing Exhaustion = exact 4 full seasons on success & -30% cultivation_speed_pct.
	assert_eq(s.player.sealing_exhaustion_seasons, 4, "Sealing Exhaustion == 4 full seasons on success (not 3)")
	var sh_exh: StatSheet = s.sheet()
	var has_exh_mod: bool = false
	for src in sh_exh.sources("cultivation_speed_pct"):
		if str(src.get("source", "")).begins_with("Sealing Exhaustion"):
			assert_near(float(src.value), -30.0, 1e-4, "Sealing Exhaustion applies -30% cultivation_speed_pct")
			has_exh_mod = true
	assert_true(has_exh_mod, "Sealing Exhaustion modifier present in StatSheet")
	var sh_num: StatSheet = StatSheet.build_numeric(s.player, s.gd, s.db, s.tree)
	assert_near(sh_num.total("cultivation_speed_pct"), sh_exh.total("cultivation_speed_pct"), 1e-4, "build_numeric matches build for Sealing Exhaustion")

	# Refuses a second seal while Sealing Exhaustion > 0.
	var r_exh: Dictionary = s.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fx.art_def,
	})
	assert_false(bool(r_exh.ok), "second seal refused during Sealing Exhaustion")
	assert_eq(str(r_exh.code), "sealing_exhausted", "refusal code == sealing_exhausted")

	# Verify exhaustion counts down cleanly across 4 full seasons.
	for expected_after in [3, 2, 1, 0]:
		s.pending_event = {}
		s._pass_season("")
		assert_eq(s.player.sealing_exhaustion_seasons, expected_after, "Sealing Exhaustion ticks down cleanly to %d" % expected_after)

	# 3. Forced-fail seed with calligrapher: burns 3,938 LT once, leaves 6,062 LT, awards 75 XP, 2 full exhaustion seasons.
	var fail_seed: int = _find_seed_for_sealing_outcome(false, true)
	assert_true(fail_seed >= 0, "found deterministic forced-fail calligrapher seed")
	var sf := _session(fail_seed)
	var fxf: Dictionary = _setup_t2_sealer(sf, 10000, 20.0, true)
	# Ensure zero abode upkeep so purse math is exact 10,000 -> 2,125 -> 6,062.
	var home_p: Dictionary = sf.db.get_record("places", sf.player.home_id)
	if home_p.has("qi") and home_p.qi is Dictionary:
		home_p.qi["abode"] = {}
		home_p.qi["layer1"] = {}
	var bf: Dictionary = sf.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fxf.art_def,
	})
	assert_true(bool(bf.ok), "calligrapher fail fixture began")
	assert_eq(sf.player.linh_thach, 2125, "calligrapher start purse 10,000 -> 2,125")
	sf.multi_step()
	_set_tp(sf, 40.0)
	var rf2: Dictionary = sf.multi_step()
	assert_true(bool(rf2.ok) and bool(rf2.done), "calligrapher fail completed")
	assert_false(bool(rf2.success), "forced-fail seed failed")
	assert_eq(int(rf2.ink_fail_refund), 3937, "calligrapher fail refund == floor(0.5 * 7875) == 3,937")
	assert_eq(int(rf2.ink_net), 3938, "calligrapher fail burns 3,938 LT once")
	assert_eq(sf.player.linh_thach, 6062, "calligrapher fail leaves exact 6,062 LT in purse")
	assert_eq(int(rf2.xp_gain), 75, "calligrapher fail awards exact 75 XP")
	assert_eq(str(rf2.item_id), "", "no Phù Bảo created on fail")
	assert_eq(sf.player.sealing_exhaustion_seasons, 2, "Sealing Exhaustion == 2 full seasons on fail (not 1)")
	assert_near(MoneyLedger.new(sf.db, sf.player).season_check().gap, 0.0, 1e-6, "fail burn_craft preserves gap == 0")

	# 4. Edge case: auto-upkeep cannot dip into reserved_ink even when unescrowed purse is 0 LT.
	var su := _session(succ_seed)
	var fxu: Dictionary = _setup_t2_sealer(su, 7875, 20.0, false)
	var bu: Dictionary = su.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fxu.art_def,
	})
	assert_true(bool(bu.ok), "exact-ink sealing started with 0 unescrowed LT")
	assert_eq(su.player.linh_thach, 0, "unescrowed purse == 0 LT")
	su.multi_step()
	assert_eq(int((su.player.sealing_job as Dictionary).reserved_ink), 7875, "auto-upkeep did not touch reserved_ink")
	assert_true(su.player.linh_thach >= 0, "purse never goes negative")


# --- AC-2: Excluded-Art Whitelist, Market.sell Refusal, Final-Tick pending_resolution, & Cancel --

func test_ac2_excluded_art_whitelist_market_sell_pending_resolution_and_voluntary_cancel() -> void:
	var s := _session(18200)
	var fx: Dictionary = _setup_t2_sealer(s, 10000, 20.0, false)
	var season_0: int = s.season_index()
	var lt_0: int = s.player.linh_thach

	# 1. Every excluded art category is refused with 0 spend and 0 seasons.
	var excluded_arts: Array = [
		{"id": "ex_dot", "source": "art", "c_art": 1.2, "tags": ["moc", "over_time"]},
		{"id": "corpse_rot", "source": "art", "c_art": 1.0, "tags": ["am", "corpse_rot"], "standing": true},
		{"id": "qi_disruption", "source": "art", "c_art": 1.0, "tags": ["qi_disruption"], "standing": true},
		{"id": "ex_curse", "source": "art", "c_art": 0.0, "tags": ["curse"]},
		{"id": "ex_soul_primary", "source": "art", "c_art": 2.0, "soul_pct": 0.15, "tags": ["soul", "hit"]},
		{"id": "ex_soul_part", "source": "art", "c_art": 2.5, "soul_part": 0.25, "tags": ["hoa", "hit"]},
		{"id": "ex_basic", "source": "basic", "c_art": 1.0, "tags": ["basic", "hit"]},
		{"id": "ex_talisman", "source": "talisman", "c_art": 2.6, "tags": ["talisman", "hoa", "hit"]},
		{"id": "ex_artifact", "source": "artifact", "c_art": 2.5, "tags": ["artifact", "hit"]},
		{"id": "ex_formation", "source": "formation", "c_art": 2.5, "tags": ["formation", "hit"]},
		{"id": "ex_companion", "source": "companion", "c_art": 2.5, "tags": ["companion", "hit"]},
		{"id": "ex_escape", "source": "art", "c_art": 0.0, "escape": 0.55, "tags": ["escape"]},
		{"id": "ex_heal", "source": "art", "c_art": 0.0, "c_heal": 2.0, "tags": ["moc", "heal"]},
		{"id": "ex_ward", "source": "art", "c_art": 1.0, "is_ward": true, "tags": ["tho", "ward"]},
		{"id": "ex_suite", "source": "art", "c_art": 3.0, "suite": true, "tags": ["kim", "hit"]},
		{"id": "ex_second_pool", "source": "art", "c_art": 3.0, "pool": "than_thuc", "tags": ["hoa", "hit"]},
		{"id": "ex_body_cost", "source": "art", "c_art": 3.2, "body_cost_share": 0.10, "tags": ["hoa", "hit"]},
		{"id": "ex_hp_cost", "source": "art", "c_art": 3.2, "hp_cost": 0.05, "tags": ["hoa", "hit"]},
		{"id": "ex_self_sac", "source": "art", "c_art": 3.5, "tags": ["hoa", "hit"], "effects": [{"id": "burn_self", "on": "art_fired", "do": [{"self_hit": 0.2}]}]},
	]
	for bad_art in excluded_arts:
		var wl: Dictionary = Talismans.is_sealable_art(bad_art)
		assert_false(bool(wl.ok), "is_sealable_art refused '%s'" % str(bad_art.id))
		assert_true(str(wl.reason_key) != "", "reason_key populated for '%s'" % str(bad_art.id))
		var br: Dictionary = s.multi_begin("seal_phu_bao", {
			"tier": 2,
			"sealed_art_id": str(bad_art.id),
			"pattern_id": "phu_bao_t2",
			"art_def": bad_art,
		})
		assert_false(bool(br.ok), "multi_begin refused excluded art '%s'" % str(bad_art.id))
		assert_eq(int(br.get("seasons_spent", 0)), 0, "0 seasons on excluded art '%s'" % str(bad_art.id))
		assert_eq(s.player.linh_thach, lt_0, "0 spend on excluded art '%s'" % str(bad_art.id))
		assert_eq(s.player.sealing_job, null, "no sealing_job on excluded art '%s'" % str(bad_art.id))
	assert_eq(s.season_index(), season_0, "0 seasons elapsed across all excluded art checks")

	# Also check realm < CF, L < 5, missing pattern refusals.
	s.player.realm_index = 1
	assert_eq(str(s.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "art_def": fx.art_def}).code), "realm_too_low", "below CF refused")
	s.player.realm_index = 2
	s.player.skills["phu_luc"] = {"level": 4, "xp": 0.0}
	assert_eq(str(s.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "art_def": fx.art_def}).code), "skill_too_low", "below L5 refused")
	s.player.skills["phu_luc"] = {"level": 6, "xp": 0.0}
	s.player.known_talisman_patterns = []
	assert_eq(str(s.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "art_def": fx.art_def}).code), "pattern_required", "missing pattern refused")
	s.player.known_talisman_patterns = ["phu_bao_t2"]

	# 2. Market.sell refuses reserved: true 20-unit record while allowing sale of the 10 free units.
	# Ensure player stands at a market place.
	var mkt_place_id: String = s.player.location_id
	for p in s.db.all("places"):
		if bool(p.get("market", false)):
			mkt_place_id = str(p.id)
			break
	s.player.location_id = mkt_place_id
	var b_start: Dictionary = s.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fx.art_def,
	})
	assert_true(bool(b_start.ok), "started T2 sealing for market + boundary tests")
	var split_id: String = ""
	for rid in Array((s.player.sealing_job as Dictionary).reserved_items):
		if str(s.db.get_record("items", str(rid)).get("template", "")) == "huyen_hoang_thach":
			split_id = str(rid)
			break
	assert_true(split_id != "", "located reserved 20-unit split record")
	var sell_res: Dictionary = s.market.sell(s.player, s.sheet(), mkt_place_id, split_id)
	assert_false(bool(sell_res.ok), "Market.sell refuses reserved: true record")
	assert_eq(str(sell_res.get("code", "")), "reserved_item", "Market.sell refusal code == reserved_item")
	var sell_free: Dictionary = s.market.sell(s.player, s.sheet(), mkt_place_id, str(fx.mat_id))
	assert_true(bool(sell_free.ok), "Market.sell allows selling from free 10-unit stack: %s" % str(sell_free.get("message", "")))
	assert_eq(int(s.db.get_record("items", str(fx.mat_id)).get("qty", 0)), 9, "free stack decremented 10 -> 9")

	# 3. Intermediate boundary pause (Tick 1) + Continue -> resumes with seasons_remaining == 1.
	var st1: Dictionary = s.multi_step({"boundary_event": _non_fatal_event(s.player.location_id)})
	assert_true(bool(st1.ok) and bool(st1.paused) and not bool(st1.done), "Tick 1 paused on blocking event")
	assert_eq(str(st1.stop_reason), "blocking_event", "stop_reason == blocking_event")
	assert_eq(int((s.player.sealing_job as Dictionary).seasons_remaining), 1, "seasons_remaining == 1 on intermediate pause")
	assert_false(bool((s.player.sealing_job as Dictionary).pending_resolution), "pending_resolution == false on intermediate pause")
	# Refuses multi_continue while event still pending.
	assert_false(bool(s.multi_continue().ok), "multi_continue refused while event pending")
	assert_true(bool(s.choose(0).ok), "resolved intermediate blocking event")
	var cont1: Dictionary = s.multi_continue()
	assert_true(bool(cont1.ok) and not bool(cont1.done), "multi_continue resumed intermediate sealing")
	assert_eq(int(cont1.seasons_remaining), 1, "resumed with seasons_remaining == 1")
	assert_eq(int(cont1.seasons_spent), 0, "multi_continue spent 0 seasons")

	# 4. Final-tick boundary pause (Tick 2): seasons_remaining == 0, pending_resolution == true BEFORE triggers.
	var st2: Dictionary = s.multi_step({"boundary_event": _non_fatal_event(s.player.location_id)})
	assert_true(bool(st2.ok) and bool(st2.paused) and not bool(st2.done), "Tick 2 paused BEFORE Drawn on final-tick event")
	assert_eq(str(st2.stop_reason), "blocking_event", "final-tick stop_reason == blocking_event")
	assert_eq(int((s.player.sealing_job as Dictionary).seasons_remaining), 0, "seasons_remaining == 0 at final boundary")
	assert_true(bool((s.player.sealing_job as Dictionary).pending_resolution), "pending_resolution == true at final boundary")
	var season_at_pause: int = s.season_index()
	assert_eq(season_at_pause - season_0, 2, "2 total seasons elapsed upon final boundary pause")
	assert_true(bool(s.choose(0).ok), "resolved final-tick blocking event")

	# Continue on pending_resolution == true transitions directly to Drawn in 0 extra seasons!
	var cont2: Dictionary = s.multi_continue()
	assert_true(bool(cont2.ok) and bool(cont2.done), "Continue on pending_resolution == true resolved Drawn")
	assert_eq(int(cont2.seasons_spent), 0, "0 extra seasons on pending_resolution Continue")
	assert_eq(s.season_index(), season_at_pause, "clock unchanged (exact 2 total seasons elapsed)")
	assert_eq(s.player.sealing_job, null, "sealing_job cleared after Drawn")

	# 5. Voluntary cancel on pending_resolution == true (attached multi_end({cancel_sealing: true}))
	#    aborts BEFORE Drawn: restores 7,875 LT on both live & DB, re-merges 20 + 10 -> 30, 0 ink, 0 exhaustion.
	var sc_setup: Dictionary = _session_after_clean_tick1(18201)
	assert_true(bool(sc_setup.ok), "voluntary-cancel fixture completed Tick 1 cleanly: %s" % str(sc_setup.get("reason", "")))
	var sc: GameSession = sc_setup.session
	var sc_t2: Dictionary = sc.multi_step({"boundary_event": _non_fatal_event(sc.player.location_id)})
	assert_true(bool(sc_t2.ok) and bool(sc_t2.paused), "Tick 2 paused on boundary event")
	assert_true(bool((sc.player.sealing_job as Dictionary).pending_resolution), "paused at pending_resolution == true")
	var pb_count_before: int = sc.db.items_of(sc.player.id).filter(func(x): return bool(x.get("is_phu_bao", false))).size()
	var c_att: Dictionary = sc.multi_end({"cancel_sealing": true})
	assert_true(bool(c_att.ok), "attached cancel_sealing succeeded")
	assert_eq(int(c_att.restored_ink), 7875, "restored_ink == 7,875")
	assert_eq(sc.player.linh_thach, 10000, "live player.linh_thach restored to 10,000")
	assert_eq(int(sc.db.get_record("people", sc.player.id).get("linh_thach", 0)), 10000, "p_rec.linh_thach restored to 10,000")
	assert_eq(sc.player.sealing_job, null, "sealing_job cleared on cancel")
	assert_eq(sc.player.sealing_exhaustion_seasons, 0, "0 Sealing Exhaustion on cancel")
	assert_eq(_count_material_qty(sc.db, sc.player.id, "huyen_hoang_thach", true), 30, "20 + 10 re-merged into 30 unreserved units")
	var stack_count_after: int = sc.db.items_of(sc.player.id).filter(func(x): return str(x.get("template", "")) == "huyen_hoang_thach").size()
	assert_eq(stack_count_after, 1, "re-merged into a single stack by stack_key")
	var pb_count_after: int = sc.db.items_of(sc.player.id).filter(func(x): return bool(x.get("is_phu_bao", false))).size()
	assert_eq(pb_count_after, pb_count_before, "0 Phù Bảo produced when cancelling at pending_resolution == true")

	# 6. Detached post-reload cancel via cancel_sealing_job().
	var sd_setup: Dictionary = _session_after_clean_tick1(18202)
	assert_true(bool(sd_setup.ok), "detached-cancel fixture completed Tick 1 cleanly: %s" % str(sd_setup.get("reason", "")))
	var sd: GameSession = sd_setup.session
	var sd_t2: Dictionary = sd.multi_step({"boundary_event": _non_fatal_event(sd.player.location_id)})
	assert_true(bool(sd_t2.ok) and bool(sd_t2.paused), "detached-cancel Tick 2 paused on boundary event")
	var saved_json: String = JSON.stringify(sd.to_dict(), "", false, true)
	var sd_reloaded := _empty_session()
	assert_true(bool(sd_reloaded.load_dict(JSON.parse_string(saved_json)).ok), "reloaded paused sealing save")
	assert_true(sd_reloaded._multi_run.is_empty(), "_multi_run is detached post-reload")
	assert_true(sd_reloaded.player.sealing_job is Dictionary, "sealing_job persisted intact post-reload")
	var c_det: Dictionary = sd_reloaded.cancel_sealing_job()
	assert_true(bool(c_det.ok), "detached cancel_sealing_job succeeded")
	assert_eq(int(c_det.restored_ink), 7875, "detached cancel restored 7,875 LT")
	assert_eq(sd_reloaded.player.linh_thach, 10000, "detached cancel restored live purse to 10,000")
	assert_eq(int(sd_reloaded.db.get_record("people", sd_reloaded.player.id).get("linh_thach", 0)), 10000, "detached cancel restored DB purse to 10,000")
	assert_eq(sd_reloaded.player.sealing_job, null, "sealing_job cleared after detached cancel")
	assert_eq(_count_material_qty(sd_reloaded.db, sd_reloaded.player.id, "huyen_hoang_thach", true), 30, "detached cancel re-merged 20 + 10 -> 30")
	assert_eq(sd_reloaded.player.sealing_exhaustion_seasons, 0, "0 exhaustion after detached cancel")


# --- AC-3: W1 Root Death-Cleanup Hook Ordering Before _settle_player_purse & items_on_death ------

func test_ac3_w1_death_cleanup_hook_all_three_paths_and_heirless_and_continue_mode() -> void:
	# Path (a): Mid-season death (old-age on Tick 1) with living estate heir.
	var s_a := _session(18301, "one_life")
	var fx_a: Dictionary = _setup_t2_sealer(s_a, 10000, 20.0, false)
	var home_a: Dictionary = s_a.db.get_record("places", s_a.player.home_id)
	if home_a.has("qi") and home_a.qi is Dictionary:
		home_a.qi["abode"] = {}
		home_a.qi["layer1"] = {}
	var heir_a: String = _make_living_heir(s_a)
	var heir_lt_before_a: int = int(s_a.db.get_record("people", heir_a).get("linh_thach", 0))
	s_a.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "pattern_id": "phu_bao_t2", "art_def": fx_a.art_def})
	# Set player age right at lifespan - 0.1 so Tick 1 kills via old age.
	var ls_a: float = CultivationRules.lifespan(s_a.player, s_a.gd, s_a.sheet()).total
	s_a.player.age = ls_a - 0.1
	var step_a: Dictionary = s_a.multi_step()
	assert_true(bool(step_a.done) and str(step_a.stop_reason) == "death", "Path (a): Tick 1 ended in death")
	assert_true(s_a.life_over and not s_a.player.alive, "Path (a): player is dead")
	assert_eq(s_a.player.sealing_job, null, "Path (a): sealing_job cleared before settlement")
	assert_eq(s_a.player.sealing_exhaustion_seasons, 0, "Path (a): 0 Sealing Exhaustion")
	var books_a: Dictionary = MoneyLedger.new(s_a.db, s_a.player).books()
	assert_true(float(Dictionary(books_a.get("moved", {})).get("inheritance", 0.0)) >= 10000.0 - 1e-6, "Path (a): inheritance ledger includes full 10,000 LT (2,125 + 7,875 restored)")
	assert_near(float(books_a.get("player_net", 0.0)), -10000.0, 1e-6, "Path (a): player_net == -10,000 LT exact")
	assert_true(int(s_a.db.get_record("people", heir_a).get("linh_thach", 0)) - heir_lt_before_a > 9000, "Path (a): heir purse reflects full 10,000 LT inheritance minus own seasonal upkeep")
	assert_eq(_count_material_qty(s_a.db, heir_a, "huyen_hoang_thach", true), 30, "Path (a): heir received re-merged 30 unreserved units before items_on_death")
	assert_near(MoneyLedger.new(s_a.db, s_a.player).season_check().gap, 0.0, 1e-6, "Path (a): Formula H gap == 0")

	# Path (b): Final-tick boundary death (old-age on Tick 2 — Cancelled BEFORE Drawn).
	var sb_setup: Dictionary = _session_after_clean_tick1(18302, "one_life", true)
	assert_true(bool(sb_setup.ok), "Path (b): completed Tick 1 cleanly: %s" % str(sb_setup.get("reason", "")))
	var s_b: GameSession = sb_setup.session
	var heir_b: String = str(sb_setup.heir_id)
	var heir_lt_before_b: int = int(sb_setup.heir_lt_before)
	var ls_b: float = CultivationRules.lifespan(s_b.player, s_b.gd, s_b.sheet()).total
	s_b.player.age = ls_b - 0.1
	var step_b: Dictionary = s_b.multi_step()
	assert_true(bool(step_b.done) and str(step_b.stop_reason) == "death", "Path (b): final Tick 2 ended in death before Drawn")
	assert_eq(s_b.player.sealing_job, null, "Path (b): sealing_job cleared")
	assert_eq(s_b.player.sealing_exhaustion_seasons, 0, "Path (b): 0 exhaustion")
	var books_b: Dictionary = MoneyLedger.new(s_b.db, s_b.player).books()
	assert_true(float(Dictionary(books_b.get("moved", {})).get("inheritance", 0.0)) >= 10000.0 - 1e-6, "Path (b): inheritance ledger includes full 10,000 LT")
	assert_near(float(books_b.get("player_net", 0.0)), -10000.0, 1e-6, "Path (b): player_net == -10,000 LT exact")
	assert_true(int(s_b.db.get_record("people", heir_b).get("linh_thach", 0)) - heir_lt_before_b > 9000, "Path (b): heir purse reflects full 10,000 LT inheritance minus own seasonal upkeep")
	assert_eq(_count_material_qty(s_b.db, heir_b, "huyen_hoang_thach", true), 30, "Path (b): heir received 30 unreserved units")
	var heir_pbs_b: Array = s_b.db.items_of(heir_b).filter(func(x): return bool(x.get("is_phu_bao", false)))
	assert_eq(heir_pbs_b.size(), 0, "Path (b): 0 Phù Bảo produced when dying on final tick")
	assert_near(MoneyLedger.new(s_b.db, s_b.player).season_check().gap, 0.0, 1e-6, "Path (b): Formula H gap == 0")

	# Path (c): Death inside blocking event choose() while paused at pending_resolution == true.
	var sc_setup_c: Dictionary = _session_after_clean_tick1(18303, "one_life", true)
	assert_true(bool(sc_setup_c.ok), "Path (c): completed Tick 1 cleanly: %s" % str(sc_setup_c.get("reason", "")))
	var s_c: GameSession = sc_setup_c.session
	var heir_c: String = str(sc_setup_c.heir_id)
	var st_c2: Dictionary = s_c.multi_step({"boundary_event": _fatal_event(s_c.player.location_id)})
	assert_true(bool(st_c2.paused) and bool((s_c.player.sealing_job as Dictionary).pending_resolution), "Path (c): paused on fatal event at pending_resolution == true")
	s_c.db.sync_purse(heir_c)
	var heir_lt_before_c: int = int(s_c.db.get_record("people", heir_c).get("linh_thach", 0))
	var ch_c: Dictionary = s_c.choose(0)
	assert_true(bool(ch_c.ok), "Path (c): fatal choose() resolved")
	assert_true(s_c.life_over and not s_c.player.alive, "Path (c): player died inside choose()")
	assert_eq(s_c.player.sealing_job, null, "Path (c): sealing_job cancelled by W1 hook")
	assert_eq(s_c.player.sealing_exhaustion_seasons, 0, "Path (c): 0 exhaustion")
	s_c.db.sync_purse(heir_c)
	assert_eq(int(s_c.db.get_record("people", heir_c).get("linh_thach", 0)) - heir_lt_before_c, 10000, "Path (c): heir received exact full 10,000 LT inside choose()")
	assert_eq(_count_material_qty(s_c.db, heir_c, "huyen_hoang_thach", true), 30, "Path (c): heir received 30 unreserved units")
	assert_near(MoneyLedger.new(s_c.db, s_c.player).season_check().gap, 0.0, 1e-6, "Path (c): Formula H gap == 0")

	# Edge case (d): Death with NO estate heir (heirless / commons settlement) preserves gap == 0 and 0 leaked ink.
	var s_d := _session(18304, "one_life")
	var fx_d: Dictionary = _setup_t2_sealer(s_d, 10000, 20.0, false)
	var home_d: Dictionary = s_d.db.get_record("places", s_d.player.home_id)
	if home_d.has("qi") and home_d.qi is Dictionary:
		home_d.qi["abode"] = {}
		home_d.qi["layer1"] = {}
	s_d.player.sect_id = ""
	s_d.sync_player()
	s_d.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "pattern_id": "phu_bao_t2", "art_def": fx_d.art_def})
	MoneyLedger.new(s_d.db, s_d.player).open_season()
	s_d._end_life("Heirless sealing death")
	var chk_d: Dictionary = MoneyLedger.new(s_d.db, s_d.player).season_check()
	assert_near(float(chk_d.gap), 0.0, 1e-6, "Heirless death: Formula H gap == 0")
	assert_eq(s_d.player.linh_thach, 0, "Heirless death: player purse fully settled")
	assert_eq(s_d.player.sealing_job, null, "Heirless death: sealing_job == null")
	# Player net change reflects the full 10,000 LT settled (0 leaked reserved_ink).
	assert_near(float(chk_d.player_net), -10000.0, 1e-6, "Heirless death: full 10,000 LT accounted through MoneyLedger (0 leaked)")
	assert_eq(_count_material_qty(s_d.db, s_d.player.location_id, "huyen_hoang_thach", true), 30, "Heirless death: 30 unreserved units Lost at location")

	# Edge case (e): Continue-mode death (killer_id == "", estate held for succession).
	var s_e := _session(18305, "continue")
	var fx_e: Dictionary = _setup_t2_sealer(s_e, 10000, 20.0, false)
	s_e.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "pattern_id": "phu_bao_t2", "art_def": fx_e.art_def})
	s_e._end_life("Continue mode natural death")
	assert_eq(s_e.player.linh_thach, 10000, "Continue mode: live player.linh_thach holds full 10,000 LT")
	assert_eq(int(s_e.db.get_record("people", s_e.player.id).get("linh_thach", 0)), 10000, "Continue mode: p_rec.linh_thach holds full 10,000 LT")
	assert_eq(s_e.player.sealing_job, null, "Continue mode: sealing_job == null")
	assert_eq(s_e.db.get_record("people", s_e.player.id).get("sealing_job", "ERR"), null, "Continue mode: p_rec.sealing_job == null")
	assert_eq(_count_material_qty(s_e.db, s_e.player.id, "huyen_hoang_thach", true), 30, "Continue mode: re-merged 30 unreserved units held for heir")


# --- AC-4: SAVE_VERSION = 3 Round-Trip, Non-Cancelling to_dict(), Orphan Sanitizer, & Legacy Migration

func test_ac4_save_version_3_roundtrip_orphan_sanitizer_and_legacy_migration() -> void:
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION remains 3 (never bumped to 4)")

	# (a) Paused mid-sealing (seasons_remaining == 1, pending_resolution == false) + 2/3-charge Phù Bảo
	#     + known_talisman_patterns + Level 2 talisman_altar.
	var succ_seed: int = _find_seed_for_sealing_outcome(true, false)
	var s1 := _session(succ_seed)
	var fx1: Dictionary = _setup_t2_sealer(s1, 10000, 20.0, false)
	s1.player.learn_talisman_pattern_id("suc_dia")
	var pb_2_of_3: Dictionary = s1.items.phu_bao(2, "fire_sword_direct", "hoa", 18, s1.player.id, {
		"charges": 2, "owner_id": s1.player.id, "blind_auto_arm": true,
	})
	var pb_existing_id: String = s1.db.add("items", pb_2_of_3)
	var hp1: Dictionary = s1.db.get_record("places", s1.player.home_id)
	if not hp1.has("qi") or not (hp1.qi is Dictionary):
		hp1["qi"] = {}
	if not hp1.qi.has("layer1") or not (hp1.qi.layer1 is Dictionary):
		hp1.qi["layer1"] = {}
	hp1.qi.layer1[s1.player.id] = {Talismans.ALTAR_WORK_ID: {"level": 2, "unpaid": 0, "element": ""}}

	s1.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "pattern_id": "phu_bao_t2", "art_def": fx1.art_def})
	var t1: Dictionary = s1.multi_step({"boundary_event": _non_fatal_event(s1.player.location_id)})
	assert_true(bool(t1.paused), "paused at Tick 1 boundary")
	var live_job_before: Dictionary = (s1.player.sealing_job as Dictionary).duplicate(true)
	var rng_state_before: int = s1.rng.state

	var save1: Dictionary = s1.to_dict()
	assert_eq(int(save1.version), 3, "save1 version == 3")
	assert_eq(s1.rng.state, rng_state_before, "to_dict() does not mutate rng.state")
	assert_eq(s1.player.sealing_job, live_job_before, "to_dict() / multi_end() does NOT cancel or mutate live sealing_job")
	assert_eq(s1._bulk_left, -1, "to_dict() releases transient _bulk_left")
	assert_true(s1._multi_run.is_empty(), "to_dict() releases transient _multi_run")

	var raw_json1: String = JSON.stringify(save1, "", false, true)
	var s1_loaded := _empty_session()
	var lr1: Dictionary = s1_loaded.load_dict(JSON.parse_string(raw_json1))
	assert_true(bool(lr1.ok), "load_dict(a) succeeded: %s" % str(lr1.lines))
	assert_eq(s1_loaded.player.sealing_job, live_job_before, "all 8 sealing_job fields preserved identically")
	assert_true(s1_loaded.player.has_talisman_pattern("phu_bao_t2") and s1_loaded.player.has_talisman_pattern("suc_dia"), "known_talisman_patterns preserved")
	var loaded_pb: Dictionary = s1_loaded.db.get_record("items", pb_existing_id)
	assert_eq(int(loaded_pb.get("charges", 0)), 2, "2/3 Phù Bảo charges preserved")
	assert_eq(int(loaded_pb.get("sealed_l4_pts", 0)), 18, "2/3 Phù Bảo sealed_l4_pts preserved")
	assert_true(bool(loaded_pb.get("blind_auto_arm", false)), "2/3 Phù Bảo blind_auto_arm preserved")
	assert_eq(int(s1_loaded.db.get_record("places", s1_loaded.player.home_id).qi.layer1[s1_loaded.player.id][Talismans.ALTAR_WORK_ID].level), 2, "Level 2 talisman_altar preserved")

	# Post-reload: answer event, multi_continue(), step Tick 2 to finish cleanly.
	assert_true(bool(s1_loaded.choose(0).ok), "resolved reloaded blocking event")
	var rc1: Dictionary = s1_loaded.multi_continue()
	assert_true(bool(rc1.ok) and not bool(rc1.done), "post-reload multi_continue re-attached sealing_job")
	assert_eq(int(rc1.seasons_remaining), 1, "post-reload seasons_remaining == 1")
	var rs2: Dictionary = s1_loaded.multi_step()
	assert_true(bool(rs2.ok) and bool(rs2.done), "post-reload Tick 2 completed sealing cleanly")
	assert_true(s1_loaded.player.sealing_exhaustion_seasons > 0, "Sealing Exhaustion persisted after completion")

	# Verify Sealing Exhaustion survives save/reload identically.
	var exh_before: int = s1_loaded.player.sealing_exhaustion_seasons
	var raw_exh_json: String = JSON.stringify(s1_loaded.to_dict(), "", false, true)
	var s_exh_loaded := _empty_session()
	assert_true(bool(s_exh_loaded.load_dict(JSON.parse_string(raw_exh_json)).ok), "reloaded save with Sealing Exhaustion")
	assert_eq(s_exh_loaded.player.sealing_exhaustion_seasons, exh_before, "Sealing Exhaustion seasons preserved identically")

	# (b) Final-boundary paused save/reload (seasons_remaining == 0, pending_resolution == true).
	var s2 := _session(succ_seed)
	var fx2: Dictionary = _setup_t2_sealer(s2, 10000, 20.0, false)
	s2.multi_begin("seal_phu_bao", {"tier": 2, "sealed_art_id": "fire_sword_direct", "pattern_id": "phu_bao_t2", "art_def": fx2.art_def})
	s2.multi_step()
	var s2_t2: Dictionary = s2.multi_step({"boundary_event": _non_fatal_event(s2.player.location_id)})
	assert_true(bool(s2_t2.paused) and bool((s2.player.sealing_job as Dictionary).pending_resolution), "(b) paused at final boundary")
	var raw_json2: String = JSON.stringify(s2.to_dict(), "", false, true)
	var s2_loaded := _empty_session()
	assert_true(bool(s2_loaded.load_dict(JSON.parse_string(raw_json2)).ok), "load_dict(b) succeeded")
	assert_eq(int((s2_loaded.player.sealing_job as Dictionary).seasons_remaining), 0, "(b) seasons_remaining == 0 preserved")
	assert_true(bool((s2_loaded.player.sealing_job as Dictionary).pending_resolution), "(b) pending_resolution == true preserved")
	var s2_clock_before: int = s2_loaded.season_index()
	assert_true(bool(s2_loaded.choose(0).ok), "(b) resolved final-boundary event post-reload")
	var s2_fin: Dictionary = s2_loaded.multi_continue()
	assert_true(bool(s2_fin.ok) and bool(s2_fin.done), "(b) post-reload Continue resolved Drawn")
	assert_eq(int(s2_fin.seasons_spent), 0, "(b) 0 extra seasons spent")
	assert_eq(s2_loaded.season_index(), s2_clock_before, "(b) clock did not advance")

	# (c) Load-time orphan sanitizer: sealing_job == null alongside stray reserved: true item + stray reserved_ink = 500.
	var s3 := _session(18403)
	_setup_t2_sealer(s3, 1000, 0.0, false)
	# Replace 30-unit stack with 10 free + 20 stray reserved item.
	for it in s3.db.items_of(s3.player.id):
		if str(it.get("template", "")) == "huyen_hoang_thach":
			s3.db.remove("items", str(it.id))
	var free10: Dictionary = s3.items.material("huyen_hoang_thach", 10)
	free10["owner_id"] = s3.player.id
	s3.db.add("items", free10)
	var stray20: Dictionary = s3.items.material("huyen_hoang_thach", 20)
	stray20["owner_id"] = s3.player.id
	stray20["reserved"] = true
	stray20["reserved_reason"] = Talismans.RESERVED_REASON_SEALING
	s3.db.add("items", stray20)
	var corrupt_dump: Dictionary = JSON.parse_string(JSON.stringify(s3.to_dict(), "", false, true))
	corrupt_dump["db"]["tables"]["people"][s3.player.id]["sealing_job"] = null
	corrupt_dump["db"]["tables"]["people"][s3.player.id]["reserved_ink"] = 500
	var s3_loaded := _empty_session()
	var lr3: Dictionary = s3_loaded.load_dict(corrupt_dump)
	assert_true(bool(lr3.ok), "(c) load_dict succeeded with orphan sanitizer")
	assert_eq(s3_loaded.player.linh_thach, 1500, "(c) orphan sanitizer restored 500 LT to player.linh_thach (1000 -> 1500)")
	assert_eq(int(s3_loaded.db.get_record("people", s3_loaded.player.id).get("linh_thach", 0)), 1500, "(c) orphan sanitizer restored 500 LT to p_rec.linh_thach")
	assert_eq(_count_material_qty(s3_loaded.db, s3_loaded.player.id, "huyen_hoang_thach", true), 30, "(c) stray reserved item unflagged and re-merged (10 + 20 -> 30)")
	assert_near(MoneyLedger.new(s3_loaded.db, s3_loaded.player).season_check().gap, 0.0, 1e-6, "(c) Formula H gap == 0 after orphan sanitization")
	# Idempotency: second save/load changes nothing and adds no extra LT.
	var s3_again := _empty_session()
	assert_true(bool(s3_again.load_dict(JSON.parse_string(JSON.stringify(s3_loaded.to_dict(), "", false, true))).ok), "(c) idempotent second load ok")
	assert_eq(s3_again.player.linh_thach, 1500, "(c) idempotent reload keeps exact 1500 LT")

	# (d) Legacy pre-redesign SAVE_VERSION = 3 save lacking new keys and holding legacy talisman stacks.
	var s4 := _session(18404)
	var legacy_dump: Dictionary = JSON.parse_string(JSON.stringify(s4.to_dict(), "", false, true))
	var p_leg: Dictionary = legacy_dump["db"]["tables"]["people"][s4.player.id]
	p_leg.erase("known_talisman_patterns")
	p_leg.erase("sealing_job")
	p_leg.erase("sealing_exhaustion_seasons")
	var items_tbl: Dictionary = legacy_dump["db"]["tables"]["items"]
	# Inject legacy stacks without `tier`/`bound`/`reserved`/`origin_market` and looted Phù Bảo without `blind_auto_arm`.
	items_tbl["i_leg_hoa"] = {"id": "i_leg_hoa", "kind": "talisman", "template": "hoa_cau", "name": "Hỏa Cầu Phù", "qty": 4, "owner_id": s4.player.id}
	items_tbl["i_leg_kim"] = {"id": "i_leg_kim", "kind": "talisman", "template": "kim_cuong", "name": "Kim Cương Phù", "qty": 3, "owner_id": s4.player.id}
	items_tbl["i_leg_th"] = {"id": "i_leg_th", "kind": "talisman", "template": "than_hanh", "name": "Thần Hành Phù", "qty": 2, "owner_id": s4.player.id}
	items_tbl["i_leg_pc"] = {"id": "i_leg_pc", "kind": "talisman", "template": "pha_canh", "name": "Phá Cảnh Phù", "qty": 1, "owner_id": s4.player.id}
	items_tbl["i_leg_pb"] = {
		"id": "i_leg_pb", "kind": "talisman", "is_phu_bao": true, "template": "phu_bao",
		"name": "Ancient Elder Seal", "tier": 2, "charges": 3, "max_charges": 3,
		"sealed_art_id": "fire_sword_direct", "sealed_element": "hoa", "owner_id": s4.player.id,
	}
	var s4_loaded := _empty_session()
	var lr4: Dictionary = s4_loaded.load_dict(legacy_dump)
	assert_true(bool(lr4.ok), "(d) legacy pre-redesign SAVE_VERSION = 3 save loaded cleanly: %s" % str(lr4.lines))
	assert_eq(s4_loaded.player.known_talisman_patterns.size(), 0, "(d) missing known_talisman_patterns defaults to []")
	assert_eq(s4_loaded.player.sealing_job, null, "(d) missing sealing_job defaults to null")
	assert_eq(s4_loaded.player.sealing_exhaustion_seasons, 0, "(d) missing sealing_exhaustion_seasons defaults to 0")
	var m_hoa: Dictionary = s4_loaded.db.get_record("items", "i_leg_hoa")
	var m_kim: Dictionary = s4_loaded.db.get_record("items", "i_leg_kim")
	var m_th: Dictionary = s4_loaded.db.get_record("items", "i_leg_th")
	var m_pc: Dictionary = s4_loaded.db.get_record("items", "i_leg_pc")
	var m_pb: Dictionary = s4_loaded.db.get_record("items", "i_leg_pb")
	assert_eq(int(m_hoa.tier), 0, "(d) hoa_cau migrates to tier 0")
	assert_eq(int(m_hoa.qty), 4, "(d) hoa_cau preserves owned_qty == 4")
	assert_eq(int(m_kim.tier), 0, "(d) kim_cuong migrates to tier 0")
	assert_eq(int(m_kim.qty), 3, "(d) kim_cuong preserves owned_qty == 3")
	assert_eq(int(m_th.tier), 1, "(d) than_hanh migrates to fixed tier 1")
	assert_eq(int(m_th.qty), 2, "(d) than_hanh preserves owned_qty == 2")
	assert_eq(int(m_pc.tier), 2, "(d) pha_canh migrates to fixed tier 2")
	assert_eq(int(m_pc.qty), 1, "(d) pha_canh preserves owned_qty == 1")
	assert_true(bool(m_pb.get("blind_auto_arm", false)), "(d) migrated/looted Phù Bảo defaults blind_auto_arm == true")
	assert_eq(int(m_pb.get("rarity", 0)), 4, "(d) migrated Phù Bảo sets rarity == tier + 2 (4)")


# --- AC-5: GameQuery.sealing_job() Live Schema Parity & GameQuery.talisman_pouch() Cache Invalidation

func _minimal_sealer_session(seed_val: int, tier: int) -> Dictionary:
	var s: GameSession = track_session(TestFixtures.minimal_session(seed_val, null, _gd_fast()))
	var c: Character = s.player
	c.realm_index = maxi(2, tier)
	c.stage = 0
	c.level = 41 if tier <= 2 else 61
	c.level_peak = c.level
	c.age = 40.0
	c.vitality = 1.0
	c.linh_thach = 10000 if tier <= 2 else 60000
	c.thien_phu["than_hon"] = 80
	c.thien_phu["khi_van"] = 0
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 70.0, "thuy": 50.0}
	c.skills["phu_luc"] = {"level": 6 if tier <= 2 else 8, "xp": 0.0}
	c.sealing_job = null
	c.sealing_exhaustion_seasons = 0
	c.known_talisman_patterns = ["phu_bao_t2", "phu_bao_t3", "phu_bao_t4"]
	var home_p: Dictionary = s.db.get_record("places", c.home_id)
	if not home_p.is_empty():
		home_p["qi"] = {"abode": {}, "layer1": {}}
	for it in s.db.items_of(c.id):
		if str(it.get("kind", "")) in ["material", "herb", "talisman"]:
			s.db.remove("items", str(it.id))
	if tier <= 2:
		var mat2: Dictionary = s.items.material("huyen_hoang_thach", 30)
		mat2["owner_id"] = c.id
		s.db.add("items", mat2)
		var cat2: Dictionary = s.items.material("xich_dong", 1)
		cat2["owner_id"] = c.id
		s.db.add("items", cat2)
	else:
		var mat3: Dictionary = s.items.material("tu_kim_sa", 40)
		mat3["owner_id"] = c.id
		s.db.add("items", mat3)
		var cat3: Dictionary = s.items.material("thien_hoa_tinh", 10)
		cat3["owner_id"] = c.id
		s.db.add("items", cat3)
	s.sync_player()
	return {"session": s, "art_def": _fire_sword_art()}


func _step_and_unblock(s: GameSession, opts: Dictionary = {}) -> Dictionary:
	var r: Dictionary = s.multi_step(opts)
	if bool(r.get("paused", false)) and opts.is_empty():
		if s.has_pending_event():
			s.choose(0)
		if s.player.sealing_job is Dictionary and not bool((s.player.sealing_job as Dictionary).get("pending_resolution", false)):
			s.multi_continue()
	return r


func test_query_sealing_job_live_schema_t2_and_t3_progression_and_pending_resolution() -> void:
	# 1. Tier 2 (2 seasons): tick 0 -> tick 1 -> final tick pending_resolution == true
	var fx2: Dictionary = _minimal_sealer_session(18501, 2)
	var s2: GameSession = fx2.session
	assert_eq(GameQuery.sealing_job(s2), null, "T2: sealing_job query is null when idle")
	var b2: Dictionary = s2.multi_begin("seal_phu_bao", {
		"tier": 2,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t2",
		"art_def": fx2.art_def,
	})
	assert_ok(b2, "T2: multi_begin seal_phu_bao")

	var q2_0: Variant = GameQuery.sealing_job(s2)
	assert_true(q2_0 is Dictionary, "T2 tick 0: sealing_job snapshot is Dictionary")
	var j2_0: Dictionary = q2_0 as Dictionary
	assert_eq(int(j2_0.get("total_seasons", -1)), 2, "T2 tick 0: total_seasons == 2")
	assert_eq(int(j2_0.get("elapsed_seasons", -1)), 0, "T2 tick 0: elapsed_seasons == 0")
	assert_eq(int(j2_0.get("remaining_seasons", -1)), 2, "T2 tick 0: remaining_seasons == 2")
	assert_eq(int(j2_0.get("current_season_num", -1)), 1, "T2 tick 0: current_season_num == 1")
	assert_true(bool(j2_0.get("can_continue", false)), "T2 tick 0: can_continue == true")
	assert_false(bool(j2_0.get("pending_resolution", true)), "T2 tick 0: pending_resolution == false")
	var det2_0: Array = Array(j2_0.get("reserved_item_details", []))
	assert_true(det2_0.size() >= 1, "T2 tick 0: reserved_item_details populated")
	assert_true(str((det2_0[0] as Dictionary).get("id", "")) != "", "T2 tick 0: reserved_item_details[0].id non-empty")
	assert_true(int((det2_0[0] as Dictionary).get("qty", 0)) >= 1, "T2 tick 0: reserved_item_details[0].qty >= 1")
	# Warm GameQuery.talismans cache at tick 0
	var root2_0: Dictionary = GameQuery.talismans(s2)
	assert_eq(int(Dictionary(root2_0.get("sealing_job", {})).get("elapsed_seasons", -1)), 0, "T2 tick 0: talismans() cached elapsed == 0")

	var st2_1: Dictionary = _step_and_unblock(s2)
	assert_ok(st2_1, "T2 tick 1: multi_step")
	assert_false(bool(st2_1.get("done", true)), "T2 tick 1: not done yet")
	var j2_1: Dictionary = GameQuery.sealing_job(s2) as Dictionary
	assert_eq(int(j2_1.get("total_seasons", -1)), 2, "T2 tick 1: total_seasons == 2")
	assert_eq(int(j2_1.get("elapsed_seasons", -1)), 1, "T2 tick 1: elapsed_seasons == 1")
	assert_eq(int(j2_1.get("remaining_seasons", -1)), 1, "T2 tick 1: remaining_seasons == 1")
	assert_eq(int(j2_1.get("current_season_num", -1)), 2, "T2 tick 1: current_season_num == 2")
	assert_true(bool(j2_1.get("can_continue", false)), "T2 tick 1: can_continue == true")
	assert_false(bool(j2_1.get("pending_resolution", true)), "T2 tick 1: pending_resolution == false")
	assert_true(Array(j2_1.get("reserved_item_details", [])).size() >= 1, "T2 tick 1: reserved_item_details intact")
	var root2_1: Dictionary = GameQuery.talismans(s2)
	assert_eq(int(Dictionary(root2_1.get("sealing_job", {})).get("elapsed_seasons", -1)), 1, "T2 tick 1: talismans() cache refreshed elapsed == 1")

	var st2_2: Dictionary = s2.multi_step({"boundary_event": _non_fatal_event(s2.player.location_id)})
	assert_ok(st2_2, "T2 tick 2: paused at final boundary")
	assert_true(bool(st2_2.get("paused", false)), "T2 tick 2: paused before Drawn")
	assert_ok(s2.choose(0), "T2 tick 2: resolve boundary event so pending_blocker == none")
	var j2_2: Dictionary = GameQuery.sealing_job(s2) as Dictionary
	assert_eq(int(j2_2.get("total_seasons", -1)), 2, "T2 pending_resolution: total_seasons == 2")
	assert_eq(int(j2_2.get("elapsed_seasons", -1)), 2, "T2 pending_resolution: elapsed_seasons == 2")
	assert_eq(int(j2_2.get("remaining_seasons", -1)), 0, "T2 pending_resolution: remaining_seasons == 0")
	assert_eq(int(j2_2.get("current_season_num", -1)), 2, "T2 pending_resolution: current_season_num == 2")
	assert_true(bool(j2_2.get("pending_resolution", false)), "T2 pending_resolution: pending_resolution == true")
	assert_false(bool(j2_2.get("can_continue", true)), "T2 pending_resolution: can_continue == false even when unblocked")
	assert_true(Array(j2_2.get("reserved_item_details", [])).size() >= 1, "T2 pending_resolution: reserved_item_details intact")

	# 2. Tier 3 (3 seasons): tick 0 -> tick 1 -> tick 2 -> final tick pending_resolution == true
	var fx3: Dictionary = _minimal_sealer_session(18502, 3)
	var s3: GameSession = fx3.session
	var b3: Dictionary = s3.multi_begin("seal_phu_bao", {
		"tier": 3,
		"sealed_art_id": "fire_sword_direct",
		"pattern_id": "phu_bao_t3",
		"art_def": fx3.art_def,
	})
	assert_ok(b3, "T3: multi_begin seal_phu_bao")

	var j3_0: Dictionary = GameQuery.sealing_job(s3) as Dictionary
	assert_eq(int(j3_0.get("total_seasons", -1)), 3, "T3 tick 0: total_seasons == 3")
	assert_eq(int(j3_0.get("elapsed_seasons", -1)), 0, "T3 tick 0: elapsed_seasons == 0")
	assert_eq(int(j3_0.get("remaining_seasons", -1)), 3, "T3 tick 0: remaining_seasons == 3")
	assert_eq(int(j3_0.get("current_season_num", -1)), 1, "T3 tick 0: current_season_num == 1")
	assert_true(bool(j3_0.get("can_continue", false)), "T3 tick 0: can_continue == true")
	assert_false(bool(j3_0.get("pending_resolution", true)), "T3 tick 0: pending_resolution == false")
	assert_true(Array(j3_0.get("reserved_item_details", [])).size() >= 1, "T3 tick 0: reserved_item_details populated")

	assert_ok(_step_and_unblock(s3), "T3 tick 1: multi_step")
	var j3_1: Dictionary = GameQuery.sealing_job(s3) as Dictionary
	assert_eq(int(j3_1.get("total_seasons", -1)), 3, "T3 tick 1: total_seasons == 3")
	assert_eq(int(j3_1.get("elapsed_seasons", -1)), 1, "T3 tick 1: elapsed_seasons == 1")
	assert_eq(int(j3_1.get("remaining_seasons", -1)), 2, "T3 tick 1: remaining_seasons == 2")
	assert_eq(int(j3_1.get("current_season_num", -1)), 2, "T3 tick 1: current_season_num == 2")
	assert_true(bool(j3_1.get("can_continue", false)), "T3 tick 1: can_continue == true")
	assert_false(bool(j3_1.get("pending_resolution", true)), "T3 tick 1: pending_resolution == false")
	assert_true(Array(j3_1.get("reserved_item_details", [])).size() >= 1, "T3 tick 1: reserved_item_details intact")

	assert_ok(_step_and_unblock(s3), "T3 tick 2: multi_step")
	var j3_2: Dictionary = GameQuery.sealing_job(s3) as Dictionary
	assert_eq(int(j3_2.get("total_seasons", -1)), 3, "T3 tick 2: total_seasons == 3")
	assert_eq(int(j3_2.get("elapsed_seasons", -1)), 2, "T3 tick 2: elapsed_seasons == 2")
	assert_eq(int(j3_2.get("remaining_seasons", -1)), 1, "T3 tick 2: remaining_seasons == 1")
	assert_eq(int(j3_2.get("current_season_num", -1)), 3, "T3 tick 2: current_season_num == 3")
	assert_true(bool(j3_2.get("can_continue", false)), "T3 tick 2: can_continue == true")
	assert_false(bool(j3_2.get("pending_resolution", true)), "T3 tick 2: pending_resolution == false")

	var st3_3: Dictionary = s3.multi_step({"boundary_event": _non_fatal_event(s3.player.location_id)})
	assert_ok(st3_3, "T3 tick 3: paused at final boundary")
	assert_ok(s3.choose(0), "T3 tick 3: resolve boundary event so pending_blocker == none")
	var j3_3: Dictionary = GameQuery.sealing_job(s3) as Dictionary
	assert_eq(int(j3_3.get("total_seasons", -1)), 3, "T3 pending_resolution: total_seasons == 3")
	assert_eq(int(j3_3.get("elapsed_seasons", -1)), 3, "T3 pending_resolution: elapsed_seasons == 3")
	assert_eq(int(j3_3.get("remaining_seasons", -1)), 0, "T3 pending_resolution: remaining_seasons == 0")
	assert_eq(int(j3_3.get("current_season_num", -1)), 3, "T3 pending_resolution: current_season_num == 3")
	assert_true(bool(j3_3.get("pending_resolution", false)), "T3 pending_resolution: pending_resolution == true")
	assert_false(bool(j3_3.get("can_continue", true)), "T3 pending_resolution: can_continue == false")
	assert_true(Array(j3_3.get("reserved_item_details", [])).size() >= 1, "T3 pending_resolution: reserved_item_details intact")

	# Direct mutation of sealing_job without state_revision bump still invalidates talismans() cache.
	var cached_before: Dictionary = GameQuery.talismans(s3)
	assert_eq(int(Dictionary(cached_before.get("sealing_job", {})).get("remaining_seasons", -1)), 0, "cache primed at remaining == 0")
	(s3.player.sealing_job as Dictionary)["seasons_remaining"] = 1
	(s3.player.sealing_job as Dictionary)["pending_resolution"] = false
	var cached_after: Dictionary = GameQuery.talismans(s3)
	assert_eq(int(Dictionary(cached_after.get("sealing_job", {})).get("remaining_seasons", -1)), 1, "_talisman_cache_key invalidates on seasons_remaining/pending_resolution change")


func test_query_talisman_pouch_slotted_phu_bao_and_armed_cache_invalidation() -> void:
	var s: GameSession = track_session(TestFixtures.minimal_session(18503, null, _gd_fast()))
	s.player.realm_index = 2
	s.player.skills["phu_luc"] = {"level": 6, "xp": 0.0}
	var pb_rec: Dictionary = s.items.phu_bao(2, "fire_sword_direct", "hoa", 15, s.player.id, {
		"charges": 3, "owner_id": s.player.id, "blind_auto_arm": true,
	})
	var pb_id: String = s.db.add("items", pb_rec)
	s.sync_player()

	assert_ok(s.slot_talisman({"is_phu_bao": true, "item_id": pb_id}), "slot Phù Bảo succeeds")

	var p0: Dictionary = GameQuery.talisman_pouch(s)
	var sp0: Dictionary = Dictionary(p0.get("slotted_phu_bao", {}))
	assert_eq(str(sp0.get("item_id", "")), pb_id, "pouch reports slotted Phù Bảo item_id")
	assert_eq(int(sp0.get("charges", 0)), 3, "pouch reports slotted Phù Bảo charges == 3")
	assert_eq(int(p0.get("run_pb_charges", 0)), 3, "pouch reports run_pb_charges == 3")
	assert_false(bool(sp0.get("safety_latch_armed", true)), "pouch starts with safety_latch_armed == false")
	assert_false(bool(Dictionary(p0.get("fight_prep", {})).get("phu_bao_armed", true)), "fight_prep.phu_bao_armed == false initially")

	# Toggle via public session API
	assert_ok(s.set_phu_bao_safety_latch(true), "arm Phù Bảo safety latch")
	var p1: Dictionary = GameQuery.talisman_pouch(s)
	var sp1: Dictionary = Dictionary(p1.get("slotted_phu_bao", {}))
	assert_true(bool(sp1.get("safety_latch_armed", false)), "pouch reflects safety_latch_armed == true after arming")
	assert_true(bool(Dictionary(p1.get("fight_prep", {})).get("phu_bao_armed", false)), "fight_prep.phu_bao_armed == true after arming")

	# Direct toggle without bumping state_revision must still invalidate _talisman_cache_key
	var rev_before: int = s.state_revision
	s._fight_prep_talismans["phu_bao_armed"] = false
	assert_eq(s.state_revision, rev_before, "state_revision unchanged on direct toggle")
	var p2: Dictionary = GameQuery.talisman_pouch(s)
	assert_false(bool(Dictionary(p2.get("slotted_phu_bao", {})).get("safety_latch_armed", true)), "cache invalidated on direct phu_bao_armed -> false")
	assert_false(bool(Dictionary(p2.get("fight_prep", {})).get("phu_bao_armed", true)), "fight_prep.phu_bao_armed updated to false")

	s._fight_prep_talismans["phu_bao_armed"] = true
	var p3: Dictionary = GameQuery.talisman_pouch(s)
	assert_true(bool(Dictionary(p3.get("slotted_phu_bao", {})).get("safety_latch_armed", false)), "cache invalidated on direct phu_bao_armed -> true")
	assert_true(bool(Dictionary(p3.get("fight_prep", {})).get("phu_bao_armed", false)), "fight_prep.phu_bao_armed updated to true")
