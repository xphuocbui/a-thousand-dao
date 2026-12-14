extends DaoTestSuite
## Sects & Missions, the member's side (design/gdd/sects.md rules 19-22, 25; Formulas F10, F12, F13): standing,
## contribution, joining, promotion, leaving and desertion, and a sect mission's contribution and standing.


func _setup() -> Array:
	var gd := game_data()
	var db := WorldDB.new()
	var sm := SectMembers.new(gd, db)
	db.put("places", {"id": "l1", "name": "Seat", "region_id": "r1", "sect_id": "s1"})
	db.put("places", {"id": "l2", "name": "Town", "region_id": "r1", "sect_id": ""})
	var sect := {"id": "s1", "name": "Thanh Vân Tông", "hq_place_id": "l1", "region_id": "r1", "members": [], "status": "active"}
	db.put("sects", sect)
	var c := TestFixtures.character({"hoa": 50}, 50, 0, 0)
	c.id = "p1"
	c.location_id = "l1"
	return [gd, db, sm, sect, c]


func test_a_gain_is_smoothed_and_a_fall_is_full_f10() -> void:
	assert_near(SectMembers.standing_step(50.0, 3.0), 1.5, 1e-9, "the GDD example: +1.5 at St 50")
	assert_near(SectMembers.standing_step(0.0, 3.0), 3.0, 1e-9, "full gain at 0")
	assert_near(SectMembers.standing_step(-20.0, 3.0), 3.0, 1e-9, "a gain below 0 is taken in full")
	assert_near(SectMembers.standing_step(50.0, -5.0), -5.0, 1e-9, "a fall is taken in full")
	assert_near(SectMembers.standing_step(-98.0, -5.0), -2.0, 1e-9, "never below -100")
	assert_true(50.0 + SectMembers.standing_step(99.9, 3.0) <= 100.0, "and never above 100")


func test_a_loose_cultivator_joins_at_the_seat_when_the_sect_will_take_them_rule_20() -> void:
	var t: Array = _setup()
	var sm: SectMembers = t[2]
	var c: Character = t[4]
	assert_true(bool(sm.can_join(c, t[3]).ok), "at the seat, standing 0 against recruit line 0: %s" % str(sm.can_join(c, t[3]).reasons))
	c.location_id = "l2"
	assert_false(bool(sm.can_join(c, t[3]).ok), "only at its seat")
	c.location_id = "l1"
	sm.change_standing("s1", "p1", -10.0)
	assert_false(bool(sm.can_join(c, t[3]).ok), "standing below the recruit line refuses")
	sm.change_standing("s1", "p1", 10.0)
	sm.join(c, t[3])
	assert_eq([c.sect_id, c.sect_rank], ["s1", "ngoai_mon"], "joins as an outer disciple")
	assert_true((t[3].members as Array).has("p1"), "on the member list")
	assert_false(bool(sm.can_join(c, t[3]).ok), "a member cannot join again")


func test_promotion_needs_the_realm_the_contribution_and_the_standing_f13() -> void:
	var t: Array = _setup()
	var sm: SectMembers = t[2]
	var c: Character = t[4]
	sm.join(c, t[3])
	var r: Dictionary = sm.promote(c)
	assert_false(bool(r.ok), "Luyện Khí with no contribution")
	assert_true(str(r.lines).contains("realm") and str(r.lines).contains("contribution 0 of 400"), "says what is missing: %s" % str(r.lines))
	c.realm_index = 1
	sm.record("s1", "p1")["contribution"] = 450
	r = sm.promote(c)
	assert_true(bool(r.ok), "Trúc Cơ, 450 contribution, standing 0: inner disciple")
	assert_eq(c.sect_rank, "noi_mon", "inner disciple")
	assert_eq(sm.contribution("s1", "p1"), 50, "400 spent")
	c.realm_index = 2
	sm.record("s1", "p1")["contribution"] = 3000
	assert_false(bool(sm.promote(c).ok), "elder also needs standing 40")
	sm.record("s1", "p1")["standing"] = 40.0
	assert_true(bool(sm.promote(c).ok), "then elder")
	var head: Dictionary = sm.promotion_needs(c)
	assert_eq(head.rank, "tong_chu", "next is the head seat")
	assert_true(str(head.missing).contains("not reached by promotion"), "which promotion never reaches (rule 28)")


func test_desertion_falls_forty_and_caps_at_minus_thirty_hostile_rule_22() -> void:
	var t: Array = _setup()
	var sm: SectMembers = t[2]
	var c: Character = t[4]
	sm.join(c, t[3])
	sm.record("s1", "p1")["standing"] = 20.0
	var r: Dictionary = sm.leave(c, true)
	assert_true(bool(r.ok), "deserted")
	assert_near(sm.standing("s1", "p1"), -30.0, 1e-9, "20 - 40 = -20, then at most -30")
	assert_true(sm.hostile("s1", "p1"), "hostile at the threshold")
	assert_eq(c.sect_id, "", "no longer a member")
	assert_false((t[3].members as Array).has("p1"), "off the member list")
	assert_false(bool(sm.can_join(c, t[3]).ok), "a hostile sect will not take them back")


func test_leaving_on_good_terms_keeps_standing() -> void:
	var t: Array = _setup()
	var sm: SectMembers = t[2]
	var c: Character = t[4]
	sm.join(c, t[3])
	sm.record("s1", "p1")["standing"] = 25.0
	sm.leave(c, false)
	assert_near(sm.standing("s1", "p1"), 25.0, 1e-9, "no fall")
	assert_eq(c.sect_id, "", "left")


func test_a_sect_mission_pays_contribution_and_standing_f12_f10() -> void:
	var t: Array = _setup()
	var sm: SectMembers = t[2]
	var c: Character = t[4]
	sm.join(c, t[3])
	var r: Dictionary = sm.mission_reward(c, 936)
	assert_eq(int(r.contribution), 234, "the GDD's example: 936 cash earns 234 contribution (c_share 0.25)")
	assert_near(float(r.standing), 3.0, 1e-9, "+3 standing at 0")
	sm.mission_reward(c, 10)
	assert_eq(sm.contribution("s1", "p1"), 234 + 3, "round(0.25 x 10) = 3 more")


func test_in_a_session_a_member_earns_contribution_on_sect_missions() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(91, {"mode": "roll", "name": "Đệ Tử", "gender": "male", "origin": "tan_tu"})
	var sect: Dictionary = s.db.find("sects", func(x): return x.status == "active")[0]
	for b in SectAdmission.base_elements_of(gd, sect):
		s.player.linh_can.elements[str(b)] = maxf(s.player.linh_can.purity(str(b)), 60.0)
	for v in SectAdmission.variants_of(gd, sect):
		s.player.linh_can.variants[str(v)] = maxf(s.player.linh_can.purity(str(v)), 60.0)
	s.player.location_id = sect.hq_place_id
	var j: Dictionary = s.join_sect()
	assert_true(bool(j.ok), "joined: %s" % str(j.lines))
	s.pending_event = {}
	var m: Dictionary = s.mission()
	assert_true(bool(m.ok), "mission ran: %s" % str(m.lines))
	assert_true(str(m.lines).contains("contribution"), "the result names the contribution: %s" % str(m.lines))
	assert_true(s.sect_members.contribution(sect.id, s.player.id) > 0, "contribution earned")
	assert_true(s.sect_members.standing(sect.id, s.player.id) > 0.0, "standing rose")
	var st: Dictionary = s.sect_status()
	assert_true(str(st.lines).contains(str(sect.name)), "the status names the sect: %s" % str(st.lines))
	s.shutdown()


func test_the_advisor_points_to_joining_and_to_a_promotion() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(92, {"mode": "roll", "name": "Đệ Tử", "gender": "male", "origin": "tan_tu"})
	var sect: Dictionary = s.db.find("sects", func(x): return x.status == "active")[0]
	for b in SectAdmission.base_elements_of(gd, sect):
		s.player.linh_can.elements[str(b)] = maxf(s.player.linh_can.purity(str(b)), 60.0)
	for v in SectAdmission.variants_of(gd, sect):
		s.player.linh_can.variants[str(v)] = maxf(s.player.linh_can.purity(str(v)), 60.0)
	s.player.location_id = sect.hq_place_id
	var ids: Array = Advisor.goals(s).map(func(g): return str(g.id))
	assert_true(ids.has("sect_join"), "a sect seated here suggests joining: %s" % str(ids))
	s.join_sect()
	assert_false(Advisor.goals(s).map(func(g): return str(g.id)).has("sect_join"), "not once a member")
	s.player.realm_index = 1
	s.sect_members.record(sect.id, s.player.id)["contribution"] = 400
	var g: Array = Advisor.goals(s).filter(func(x): return str(x.id) == "sect_promote")
	assert_eq(g.size(), 1, "a met gate suggests promotion")
	assert_eq(str(g[0].command), "promote", "with the command")
	s.shutdown()


func test_the_player_is_never_made_head_by_succession_rule_28() -> void:
	# Regression (night 2026-11-15): with promotion the player can be the strongest elder, and the world tick's
	# succession picked them as head with no choice of theirs. Rule 28: the player stands for an open seat by choice.
	var gd := game_data()
	var db := WorldDB.new()
	db.put("sects", {"id": "s1", "name": "Thanh Vân Tông", "leader_id": "p1", "members": ["p1", "p2", "p3"], "status": "active"})
	db.put("people", {"id": "p1", "alive": false, "sect_id": "s1", "sect_rank": "tong_chu", "realm_index": 3, "stage": 0})
	db.put("people", {"id": "p2", "alive": true, "sect_id": "s1", "sect_rank": "truong_lao", "realm_index": 3, "stage": 3, "is_player": true})
	db.put("people", {"id": "p3", "alive": true, "sect_id": "s1", "sect_rank": "truong_lao", "realm_index": 2, "stage": 0})
	assert_eq(Inheritance.sect_successor(db, gd, db.get_record("people", "p1")), "p3", "the NPC elder, though the player is stronger")
	db.get_record("people", "p3")["alive"] = false
	assert_eq(Inheritance.sect_successor(db, gd, db.get_record("people", "p1")), "", "no NPC left: no successor, never the player")


func test_sect_members_recruit_line_live_dials_and_fallback() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var sm := SectMembers.new(gd, db)
	var cfg: Dictionary = sm.config()
	var per_dial: float = float(cfg.recruit_line_per_dial)
	var def_dial: float = float(cfg.default_dials.recruitment)
	var expected_default: float = float(cfg.recruit_line_base) - per_dial * def_dial

	var line_0: float = sm.recruit_line({"id": "s0", "dials": {"recruitment": 0}})
	var line_4: float = sm.recruit_line({"id": "s4", "dials": {"recruitment": 4}})
	assert_near(line_0 - line_4, 4.0 * per_dial, 1e-6, "recruit_line differs by 4 * recruit_line_per_dial between dial 0 and 4")
	assert_near(sm.recruit_line({}), expected_default, 1e-6, "empty sect falls back to default_dials.recruitment")
	assert_near(sm.recruit_line({"id": "s_nodial"}), expected_default, 1e-6, "sect missing dials falls back to default_dials.recruitment")


func test_sect_members_mission_reward_guards_empty_sect_id() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var sm := SectMembers.new(gd, db)
	var c := TestFixtures.character({"hoa": 50}, 50, 0, 0)
	c.id = "p_loose"
	c.sect_id = ""

	var rw: Dictionary = sm.mission_reward(c, 500)
	assert_eq(int(rw.get("contribution", -1)), 0, "sectless mission_reward returns 0 contribution")
	assert_near(float(rw.get("standing", -1.0)), 0.0, 1e-9, "sectless mission_reward returns 0.0 standing")
	assert_false(db.has_record(SectMembers.TABLE, ":p_loose"), "no bogus ':p_loose' standing record created")


func test_interaction_rules_player_has_spare_item_excludes_bound_reserved_consigned() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var c := TestFixtures.character({"kim": 50}, 50, 1, 0)
	c.id = "p_gift"

	var eq: Dictionary = items.herb("ngung_khi_thao", 5.0)
	eq["owner_id"] = c.id
	var eq_id: String = db.add("items", eq)
	c.equipped = [eq_id]

	var planted_h: Dictionary = items.herb("ngung_khi_thao", 5.0)
	planted_h["owner_id"] = c.id
	planted_h["plot"] = 0
	db.add("items", planted_h)

	for flag in ["bound", "reserved", "consigned"]:
		var it: Dictionary = items.pill("tu_khi_dan", 0, 1)
		it["owner_id"] = c.id
		it[flag] = true
		db.add("items", it)

	assert_false(InteractionRules._player_has_spare_item(gd, db, c, 1), "bound/reserved/consigned/equipped/planted items are not giftable spare items")

	var spare: Dictionary = items.pill("tu_khi_dan", 0, 1)
	spare["owner_id"] = c.id
	db.add("items", spare)
	assert_true(InteractionRules._player_has_spare_item(gd, db, c, 1), "unbound, unreserved, unconsigned spare item returns true")
