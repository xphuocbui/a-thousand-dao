extends DaoTestSuite
## Story 005 AC-3: SectMembers.recruit_line() live dial & empty sect_id guard,
## SectEconomy negative treasury clamp, and InteractionRules._player_has_spare_item()
## bound/reserved/consigned exclusions.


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


func test_sect_economy_negative_treasury_clamped_in_upkeep() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var inv := {}
	for tr in SectEconomy.TRACKS:
		inv[tr] = SectEconomy.total_cost(gd, tr, 4.0)
	var s_neg := {"id": "s_neg", "kind": "minor", "status": "active", "treasury": -500.0, "invested": inv.duplicate()}
	var s_pos := {"id": "s_pos", "kind": "minor", "status": "active", "treasury": 10000.0, "invested": inv.duplicate()}
	db.put("sects", s_neg)
	db.put("sects", s_pos)
	var money := MoneyLedger.new(db)

	var out: Dictionary = SectEconomy.season(gd, db, money)
	assert_near(float(s_neg.get("cash_costs", -1.0)), 0.0, 1e-9, "negative treasury sect cash_costs clamped to 0.0")
	assert_near(float(s_neg.get("treasury", 0.0)), -500.0, 1e-9, "negative treasury not mutated")
	assert_near(float(out.get("upkeep_cash", 0.0)), float(s_pos.get("cash_costs", -1.0)), 1e-9, "upkeep_total not under-reported by negative tr_bal")
	assert_true(float(out.get("upkeep_cash", 0.0)) > 0.0, "positive sect upkeep still booked")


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
