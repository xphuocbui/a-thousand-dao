extends DaoTestSuite
## Phù lục: baseline drawing flow, evade check utility, and non-auto-consumption of v2 slotted
## combat art talismans (design/gdd/talismans.md #18).


func _session() -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.new_game(4242, {"mode": "roll", "name": "Phù", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	return s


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
	_give(s, s.items.material("xich_dong", 5))
	s.player.linh_thach = 500
	var expected_ink: int = s.talismans.ink("hoa_cau", 0, s.player, s.sheet())
	var season_before: int = s.season_index()
	var r: Dictionary = s.draw_talisman("hoa_cau")
	assert_true(r.ok, "drew: %s" % str(r.lines))
	assert_eq(s.player.linh_thach, 500 - int(r.ink_net), "net ink paid")
	assert_true(int(r.ink) == expected_ink, "pre-flight ink matches F2 readout")
	assert_eq(s.season_index(), season_before + 1, "one season")
	assert_true(_count(s, "hoa_cau") >= int(d.yield_base) or not bool(r.success), "talismans on success")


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
