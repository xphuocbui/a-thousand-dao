extends DaoTestSuite
## Phù lục: baseline drawing flow, evade check utility, and non-auto-consumption of v2 slotted
## combat art talismans (design/gdd/talismans.md #18).


func _session() -> GameSession:
	var s := track_session(cached_small_session(4242, {"mode": "roll", "name": "Phù", "gender": "male", "origin": "tan_tu"}))
	s.pending_event = {}
	return s


func _rng_for_outcome(p_draw: float, want_success: bool) -> RandomNumberGenerator:
	for seed_v in range(1, 500):
		var probe: RandomNumberGenerator = DaoTestSuite.rng(seed_v)
		var roll: float = probe.randf()
		if (want_success and roll < p_draw) or ((not want_success) and roll >= p_draw):
			return DaoTestSuite.rng(seed_v)
	return DaoTestSuite.rng(1)


func _give(s: GameSession, item: Dictionary) -> String:
	item["owner_id"] = s.player.id
	return s.db.add("items", item)


func _count(s: GameSession, template: String) -> int:
	var n: int = 0
	for it in s.db.items_of(s.player.id):
		if it.kind == "talisman" and it.template == template:
			n += int(it.qty)
	return n


func _event(s: GameSession, check: Dictionary) -> Dictionary:
	return {"title": "Thử", "text": "", "npc_id": str(check.get("enemy", "")), "place_id": s.player.location_id, "choices": [
		{"label": "A", "check": check, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}},
		{"label": "B", "check": {"type": "none"}, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}},
	]}


func test_drawing_spends_ink_and_materials_and_passes_a_season() -> void:
	var s := _session()
	var d: Dictionary = s.talismans.def("hoa_cau")
	_give(s, s.items.material("xich_dong", 15))
	s.player.linh_thach = 500
	var expected_ink: int = s.talismans.ink("hoa_cau", 0, s.player, s.sheet())

	# 1. Deterministic success via seeded RandomNumberGenerator yields >= yield_base talismans
	var pv_ok: Dictionary = s.talismans.preview_draw(s.player, s.sheet(), "hoa_cau", 0)
	assert_true(bool(pv_ok.ok) and float(pv_ok.p_draw) > 0.0 and float(pv_ok.p_draw) < 1.0, "preview ok with interior p_draw: %s" % str(pv_ok))
	var r_ok: Dictionary = s.talismans.draw(s.player, s.sheet(), _rng_for_outcome(float(pv_ok.p_draw), true), "hoa_cau", 0)
	assert_true(bool(r_ok.ok) and bool(r_ok.success), "deterministic draw succeeds: %s" % str(r_ok))
	assert_true(_count(s, "hoa_cau") >= int(d.yield_base), "successful draw yields >= yield_base talismans")

	# 2. Deterministic failure via seeded RandomNumberGenerator consumes ink/materials and grants 0 talismans
	var count_before_fail: int = _count(s, "hoa_cau")
	var cash_before_fail: int = s.player.linh_thach
	var pv_fail: Dictionary = s.talismans.preview_draw(s.player, s.sheet(), "hoa_cau", 0)
	assert_true(bool(pv_fail.ok) and float(pv_fail.p_draw) < 1.0, "preview ok before failure draw: %s" % str(pv_fail))
	var r_fail: Dictionary = s.talismans.draw(s.player, s.sheet(), _rng_for_outcome(float(pv_fail.p_draw), false), "hoa_cau", 0)
	assert_true(bool(r_fail.ok), "failed draw action still returns ok=true")
	assert_false(bool(r_fail.success), "high roll produces deterministic draw failure")
	assert_eq(_count(s, "hoa_cau"), count_before_fail, "failed draw adds 0 talismans")
	assert_eq(s.player.linh_thach, cash_before_fail - int(r_fail.ink_net), "failed draw still deducts net ink")

	# 3. Session draw_talisman spends ink, matches F2 readout, and advances exactly 1 season
	s.player.linh_thach = 500
	var count_before_sess: int = _count(s, "hoa_cau")
	var season_before: int = s.season_index()
	var r: Dictionary = s.draw_talisman("hoa_cau")
	assert_true(r.ok, "drew: %s" % str(r.lines))
	assert_eq(s.player.linh_thach, 500 - int(r.ink_net), "net ink paid")
	assert_eq(int(r.ink), expected_ink, "pre-flight ink matches F2 readout")
	assert_eq(s.season_index(), season_before + 1, "one season")
	var expected_delta: int = int(r.qty) if bool(r.success) else 0
	assert_eq(_count(s, "hoa_cau") - count_before_sess, expected_delta, "inventory delta matches reported yield")


func test_slotted_combat_talismans_are_not_auto_consumed_by_legacy_event_hook() -> void:
	var s := _session()
	_give(s, s.items.talisman("hoa_cau", 2, 0))
	_give(s, s.items.talisman("kim_cuong", 1, 0))
	var sh: StatSheet = s.sheet()
	var used: Array = Talismans.apply_for_check(s.player, s.gd, s.db, sh, "combat", false, true, s.rng)
	assert_true(used.is_empty(), "v2 slotted combat_art talismans are not auto-consumed by legacy apply_for_check")
	assert_eq(_count(s, "hoa_cau"), 2, "hoa_cau stack preserved for combat pouch")
	assert_eq(_count(s, "kim_cuong"), 1, "kim_cuong stack preserved for combat pouch")


func test_evade_checks_use_than_hanh_only_when_opted_in_and_other_checks_refuse() -> void:
	var s := _session()
	_give(s, s.items.talisman("than_hanh", 2))
	# Plain non-evade stat check: toggle refused and never consumed.
	s.pending_event = _event(s, {"type": "stat", "stat": "ngo_tinh", "difficulty": 50.0})
	s.pending_meta = {"source": "template"}
	var bad_tog: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "than_hanh", "choice_index": 0, "on": true})
	assert_false(bool(bad_tog.ok), "plain stat check refuses than_hanh toggle")
	s.choose(0)
	assert_eq(_count(s, "than_hanh"), 2, "not used on a plain check")
	# Evade check with opt-in OFF by default: not auto-consumed.
	s.pending_event = _event(s, {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true})
	s.pending_meta = {"source": "template"}
	s.choose(0)
	assert_eq(_count(s, "than_hanh"), 2, "OFF by default: never auto-consumed on evade check")
	# Evade check with explicit opt-in toggle ON (allowed in-context under pending_event): consumed.
	s.pending_event = _event(s, {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true})
	s.pending_meta = {"source": "template"}
	var ok_tog: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "than_hanh", "choice_index": 0, "on": true})
	assert_true(bool(ok_tog.ok), "evade check allows in-context than_hanh toggle")
	s.choose(0)
	assert_eq(_count(s, "than_hanh"), 1, "consumed when explicitly opted in on fleeing")
