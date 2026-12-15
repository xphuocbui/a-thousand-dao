extends DaoTestSuite
## Story 2.0 domain mutators, LandQi centralized divine scaling, ADR-0006 UI DTO boundary,
## and repo-wide zero-unmigrated raw place-density lint test (AC-OG-13, AC-OG-21, AC-OG-22).

const _PlaceLandPlate = preload("res://src/ui/windows/place_land_plate.gd")
const _AliveLayer = preload("res://src/ui/map/alive_layer.gd")
const _TerminalViews = preload("res://src/debug_terminal/terminal_views.gd")


func _make_minimal_sect_world(gd: GameData) -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "2020", "year": 1200, "season": 0})
	db.put("regions", {"id": "r1", "name": "Bắc Vực", "places": ["pl_a", "pl_b", "pl_v"], "continent_id": 1})
	db.put(
		"places",
		{
			"id": "pl_a",
			"name": "Thiên Sơn",
			"type": "sect_seat",
			"kind": "sect_seat",
			"region_id": "r1",
			"sect_id": "s_a",
			"holder": "s_a",
			"density": 1.4,
			"danger": 1,
			"market": true,
			"bounties": false,
			"links": [],
			"tile": [10, 10],
			"qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}, "land_density": 1.4, "settled": false},
		}
	)
	db.put(
		"places",
		{
			"id": "pl_b",
			"name": "Huyền Cốc",
			"type": "sect_seat",
			"kind": "sect_seat",
			"region_id": "r1",
			"sect_id": "s_b",
			"holder": "s_b",
			"density": 1.3,
			"danger": 1,
			"market": false,
			"bounties": false,
			"links": [],
			"tile": [12, 10],
			"qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}, "land_density": 1.3, "settled": false},
		}
	)
	db.put(
		"places",
		{
			"id": "pl_v",
			"name": "Thanh Khê",
			"type": "sect_seat",
			"kind": "sect_seat",
			"region_id": "r1",
			"sect_id": "s_v",
			"holder": "s_v",
			"density": 1.1,
			"danger": 1,
			"market": false,
			"bounties": false,
			"links": [],
			"tile": [14, 10],
			"qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}, "land_density": 1.1, "settled": false},
		}
	)
	db.put(
		"sects",
		{
			"id": "s_a",
			"name": "Thiên Sơn Tông",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": "pl_a",
			"leader_id": "p_lead_a",
			"members": ["p_lead_a", "p_heir_a"],
			"levels": {"military": 4},
			"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
			"attitude": {"s_b": 0.0, "s_v": 40.0},
			"grudge": {},
			"relation": {"s_b": "peace", "s_v": "peace"},
			"truce": {},
			"wars": [],
		}
	)
	db.put(
		"sects",
		{
			"id": "s_b",
			"name": "Huyền Cốc Môn",
			"kind": "great",
			"status": "active",
			"alignment": "ma",
			"hq_place_id": "pl_b",
			"leader_id": "p_lead_b",
			"members": ["p_lead_b"],
			"levels": {"military": 4},
			"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
			"attitude": {"s_a": 0.0},
			"grudge": {},
			"relation": {"s_a": "peace"},
			"truce": {},
			"wars": [],
		}
	)
	db.put(
		"sects",
		{
			"id": "s_v",
			"name": "Thanh Khê Phái",
			"kind": "minor",
			"status": "active",
			"alignment": "chinh",
			"lord_id": "s_a",
			"loyalty": 65.0,
			"loyalty_state": "loyal",
			"hq_place_id": "pl_v",
			"leader_id": "p_lead_v",
			"members": ["p_lead_v"],
			"levels": {"military": 2},
			"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
			"attitude": {"s_a": 40.0},
			"grudge": {},
			"relation": {"s_a": "peace"},
			"truce": {},
			"wars": [],
		}
	)
	db.put(
		"people",
		{
			"id": "p_lead_a",
			"name": "Trần Trưởng Môn",
			"alive": true,
			"realm_index": 3,
			"stage": 1,
			"age": 180.0,
			"sect_id": "s_a",
			"sect_rank": "tong_chu",
			"location_id": "pl_a",
		}
	)
	db.put(
		"people",
		{
			"id": "p_heir_a",
			"name": "Lý Trưởng Lão",
			"alive": true,
			"realm_index": 3,
			"stage": 0,
			"age": 120.0,
			"sect_id": "s_a",
			"sect_rank": "truong_lao",
			"location_id": "pl_a",
		}
	)
	db.put(
		"people",
		{
			"id": "p_lead_b",
			"name": "Hắc Tông Chủ",
			"alive": true,
			"realm_index": 3,
			"stage": 1,
			"age": 190.0,
			"sect_id": "s_b",
			"sect_rank": "tong_chu",
			"location_id": "pl_b",
		}
	)
	db.put(
		"people",
		{
			"id": "p_lead_v",
			"name": "Thanh Khê Chủ",
			"alive": true,
			"realm_index": 2,
			"stage": 1,
			"age": 95.0,
			"sect_id": "s_v",
			"sect_rank": "tong_chu",
			"location_id": "pl_v",
		}
	)
	WorldLedgers.ensure(db)
	var _unused = gd
	return db


func test_sect_force_succession_with_heir_and_without_heir() -> void:
	var gd: GameData = game_data()
	var db: WorldDB = _make_minimal_sect_world(gd)

	# 1. Explicit eligible heir promotion emits `sect_succession` and updates leader_id + ranks.
	var res: Dictionary = SectPolitics.force_succession(db, gd, "s_a", "p_heir_a", 4, "divine_succession")
	assert_true(bool(res.get("ok", false)), "force_succession with eligible heir succeeds: %s" % str(res))
	var sa: Dictionary = db.get_record("sects", "s_a")
	assert_eq(str(sa.get("leader_id", "")), "p_heir_a", "sect leader_id updated to chosen successor")
	var heir: Dictionary = db.peek_record("people", "p_heir_a")
	assert_eq(str(heir.get("sect_rank", "")), "tong_chu", "chosen successor promoted to tong_chu")
	var old_lead: Dictionary = db.peek_record("people", "p_lead_a")
	assert_true(str(old_lead.get("sect_rank", "")) != "tong_chu", "previous living leader no longer holds tong_chu")
	var succ_events: Array = db.find("events", func(e): return str(e.get("type", "")) == "sect_succession")
	assert_true(succ_events.size() >= 1, "force_succession emits a sect_succession event")

	# 2. Without any eligible living heir (empty sect): regency/dissolution handled cleanly without crash.
	db.put(
		"sects",
		{
			"id": "s_empty",
			"name": "Cô Tông",
			"kind": "minor",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": "pl_v",
			"leader_id": "",
			"members": [],
			"levels": {"military": 1},
			"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
			"attitude": {},
			"grudge": {},
			"relation": {},
			"truce": {},
			"wars": [],
		}
	)
	var res_none: Dictionary = SectPolitics.force_succession(db, gd, "s_empty", "", 5, "divine_succession")
	assert_true(bool(res_none.get("ok", false)), "force_succession with no eligible heir resolves cleanly: %s" % str(res_none))
	var s_empty: Dictionary = db.get_record("sects", "s_empty")
	assert_eq(str(s_empty.get("leader_id", "")), "", "empty sect has no dangling leader_id")
	assert_true(
		str(s_empty.get("status", "")) == "fallen" or bool(s_empty.get("regency", false)) or str(s_empty.get("leader_id", "")) == "",
		"empty sect enters dissolution or regency cleanly"
	)


func test_sect_set_relation_war_peace_truce_and_ledger_sync() -> void:
	var gd: GameData = game_data()
	var db: WorldDB = _make_minimal_sect_world(gd)

	# 1. Declare war via set_relation facade -> syncs w_wars, sect.wars, sect.relation, and w_world_ledgers.wars.
	var r_war: Dictionary = SectPolitics.set_relation(db, gd, "s_a", "s_b", "war", 8, {"cause": "divine_war"})
	assert_true(bool(r_war.get("ok", false)), "set_relation('war') succeeds: %s" % str(r_war))
	var sa: Dictionary = db.get_record("sects", "s_a")
	var sb: Dictionary = db.get_record("sects", "s_b")
	assert_true(Array(sa.get("wars", [])).has("s_b"), "s_a.wars includes s_b")
	assert_true(Array(sb.get("wars", [])).has("s_a"), "s_b.wars includes s_a")
	assert_eq(str(Dictionary(sa.get("relation", {})).get("s_b", "")), "war", "s_a.relation[s_b] == war")
	assert_eq(str(Dictionary(sb.get("relation", {})).get("s_a", "")), "war", "s_b.relation[s_a] == war")
	var w_wars_open: Array = Array(db.get_record("world", SectPolitics.WARS).get("wars", []))
	assert_eq(w_wars_open.size(), 1, "world:w_wars holds 1 active war")
	var ledger_wars_open: Array = Array(WorldLedgers.ensure(db).get("wars", []))
	assert_true(ledger_wars_open.size() >= 1, "w_world_ledgers.wars recorded active war")

	# 2. Close war to truce -> clears w_wars & sect.wars, updates relation & truce, archives ledger war.
	var r_truce: Dictionary = SectPolitics.set_relation(db, gd, "s_a", "s_b", "truce", 12, {"truce_seasons": 16})
	assert_true(bool(r_truce.get("ok", false)), "set_relation('truce') from war succeeds: %s" % str(r_truce))
	sa = db.get_record("sects", "s_a")
	sb = db.get_record("sects", "s_b")
	assert_false(Array(sa.get("wars", [])).has("s_b"), "s_a.wars cleared after truce")
	assert_false(Array(sb.get("wars", [])).has("s_a"), "s_b.wars cleared after truce")
	assert_eq(str(Dictionary(sa.get("relation", {})).get("s_b", "")), "truce", "s_a.relation[s_b] == truce")
	assert_eq(str(Dictionary(sb.get("relation", {})).get("s_a", "")), "truce", "s_b.relation[s_a] == truce")
	var w_wars_closed: Array = Array(db.get_record("world", SectPolitics.WARS).get("wars", []))
	assert_true(w_wars_closed.is_empty(), "world:w_wars empty after war closed")

	# 3. Non-war relation update (truce -> peace -> pact) stays synchronized with zero war desync.
	var r_peace: Dictionary = SectPolitics.set_relation(db, gd, "s_a", "s_b", "peace", 16)
	assert_true(bool(r_peace.get("ok", false)), "set_relation('peace') succeeds: %s" % str(r_peace))
	assert_eq(str(Dictionary(db.get_record("sects", "s_a").get("relation", {})).get("s_b", "")), "peace")
	var r_pact: Dictionary = SectPolitics.set_relation(db, gd, "s_a", "s_b", "pact", 17)
	assert_true(bool(r_pact.get("ok", false)), "set_relation('pact') succeeds: %s" % str(r_pact))
	assert_eq(str(Dictionary(db.get_record("sects", "s_a").get("relation", {})).get("s_b", "")), "pact")
	assert_true(Array(db.get_record("sects", "s_a").get("wars", [])).is_empty(), "no war entries in pact")


func test_sect_vassal_loyalty_bounds_and_force_rebellion() -> void:
	var gd: GameData = game_data()
	var db: WorldDB = _make_minimal_sect_world(gd)

	# Loyalty clamps strictly to [0.0, 100.0] and updates loyalty_state.
	var r_lo: Dictionary = SectPolitics.set_vassal_loyalty(db, gd, "s_v", -25.0, 4)
	assert_true(bool(r_lo.get("ok", false)), "set_vassal_loyalty(-25) succeeds")
	var sv: Dictionary = db.get_record("sects", "s_v")
	assert_near(float(sv.get("loyalty", -1.0)), 0.0, 1e-6, "negative loyalty clamped to 0.0")
	assert_eq(str(sv.get("loyalty_state", "")), "defiant", "loyalty 0 is defiant")

	var r_hi: Dictionary = SectPolitics.set_vassal_loyalty(db, gd, "s_v", 150.0, 5)
	assert_true(bool(r_hi.get("ok", false)), "set_vassal_loyalty(150) succeeds")
	sv = db.get_record("sects", "s_v")
	assert_near(float(sv.get("loyalty", -1.0)), 100.0, 1e-6, "excess loyalty clamped to 100.0")
	assert_eq(str(sv.get("loyalty_state", "")), "loyal", "loyalty 100 is loyal")

	var r_mid: Dictionary = SectPolitics.set_vassal_loyalty(db, gd, "s_v", 45.0, 6)
	assert_true(bool(r_mid.get("ok", false)), "set_vassal_loyalty(45) succeeds")
	sv = db.get_record("sects", "s_v")
	assert_near(float(sv.get("loyalty", -1.0)), 45.0, 1e-6, "mid loyalty stored verbatim")
	assert_eq(str(sv.get("loyalty_state", "")), "restless", "loyalty 45 is restless")

	# Force rebellion breaks into war against lord and emits shipped `vassal_rebellion`.
	var r_reb: Dictionary = SectPolitics.force_rebellion(db, gd, "s_v", 8)
	assert_true(bool(r_reb.get("ok", false)), "force_rebellion succeeds: %s" % str(r_reb))
	sv = db.get_record("sects", "s_v")
	var sa: Dictionary = db.get_record("sects", "s_a")
	assert_true(Array(sv.get("wars", [])).has("s_a"), "rebelling vassal at war with lord")
	assert_true(Array(sa.get("wars", [])).has("s_v"), "lord at war with rebelling vassal")
	var reb_events: Array = db.find("events", func(e): return str(e.get("type", "")) == "vassal_rebellion")
	assert_true(reb_events.size() >= 1, "force_rebellion emits shipped vassal_rebellion event")


func test_evergreen_force_cycle_year_1200_fires_settles_and_expires_while_natural_gated() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var db: WorldDB = TestFixtures.cached_small_world(7)
	var regions: Array = db.all("regions")
	assert_true(not regions.is_empty(), "cached world has regions")
	var rid: String = str(regions[0].get("id", ""))

	# Before forcing anything at Year 1200 (< 1250), natural tick_season stays gated and logs 0 events.
	var natural_1200: Array = EvergreenWorldCycles.tick_season(db, gd, 1200, 0, "7")
	assert_true(natural_1200.is_empty(), "natural evergreen triggers stay gated before Year 1250")

	# Force a beast_tide cycle at Year 1200 (abs_season = 0, strictly before Year 1250).
	var forced: Dictionary = EvergreenWorldCycles.force_cycle(
		db, gd, EvergreenWorldCycles.CYCLE_BEAST_TIDE, rid, 0, {"duration_seasons": 4}
	)
	assert_true(bool(forced.get("ok", false)), "force_cycle succeeds at Year 1200: %s" % str(forced))
	var st_after_force: Dictionary = db.get_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
	assert_false(st_after_force.is_empty(), "force_cycle persists w_evergreen_cycles state")
	var active_before: Array = Array(st_after_force.get("active_cycles", []))
	assert_true(active_before.size() >= 1, "forced cycle registered in active_cycles")

	# Ticking at Year 1200..1202 (still < 1250) processes active forced cycles and prunes once expired
	# without firing unrelated natural cycles.
	for step_s in range(1, 10):
		var y: int = 1200 + int(step_s / 4)
		var s: int = step_s % 4
		EvergreenWorldCycles.tick_season(db, gd, y, s, "7")

	var st_after_expiry: Dictionary = db.get_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
	var active_after: Array = Array(st_after_expiry.get("active_cycles", []))
	assert_true(active_after.is_empty(), "Year-1200 forced cycle expired and pruned cleanly before Year 1250")
	# Unrelated natural cycles did not trigger before Year 1250.
	var cycles_map: Dictionary = Dictionary(st_after_expiry.get("cycles", {}))
	var pw_state: Dictionary = Dictionary(cycles_map.get(EvergreenWorldCycles.CYCLE_PRODIGY_WAVE, {}))
	assert_eq(int(pw_state.get("count", 0)), 0, "natural prodigy_wave did not fire before Year 1250")


func test_land_qi_effective_base_density_scaling_scar_and_reset() -> void:
	var gd: GameData = game_data()

	# 1. {0.0 -> 0.0} even at 5.0x; {1.2 -> 0.30 / 6.0}; clamping at [0.25, 5.0].
	var p_zero := {"id": "p0", "density": 0.0, "qi_mult_divine": 5.0}
	assert_near(LandQi.effective_base_density(p_zero), 0.0, 1e-6, "0.0 base stays 0.0 even under 5.0x")

	var p_blessed := {"id": "p1", "density": 1.2, "qi_mult_divine": 5.0}
	assert_near(LandQi.effective_base_density(p_blessed), 6.0, 1e-6, "1.2 * 5.0 == 6.0")

	var p_cursed := {"id": "p2", "density": 1.2, "qi_mult_divine": 0.25}
	assert_near(LandQi.effective_base_density(p_cursed), 0.30, 1e-6, "1.2 * 0.25 == 0.30")

	assert_near(LandQi.divine_mult({"qi_mult_divine": 0.01}), 0.25, 1e-6, "divine_mult clamps floor 0.25")
	assert_near(LandQi.divine_mult({"qi_mult_divine": 99.0}), 5.0, 1e-6, "divine_mult clamps ceil 5.0")
	assert_near(LandQi.divine_mult({"density": 1.2}), 1.0, 1e-6, "absent qi_mult_divine defaults to 1.0")

	# 2. prefer_land_density precedence.
	var p_dual := {"id": "p3", "density": 1.2, "qi": {"land_density": 1.5}, "qi_mult_divine": 2.0}
	assert_near(LandQi.effective_base_density(p_dual, false), 2.4, 1e-6, "prefer_land_density=false uses place.density")
	assert_near(LandQi.effective_base_density(p_dual, true), 3.0, 1e-6, "prefer_land_density=true uses qi.land_density")

	# 3. Absolute override semantics (3x -> 3x stays 3x, never 9x) and [Reset to 1.0x] erases qi_mult_divine.
	var p_abs := {"id": "p4", "density": 1.2}
	p_abs["qi_mult_divine"] = 3.0
	assert_near(LandQi.effective_base_density(p_abs), 3.6, 1e-6, "first 3.0x -> 3.6")
	p_abs["qi_mult_divine"] = 3.0
	assert_near(LandQi.effective_base_density(p_abs), 3.6, 1e-6, "re-applying 3.0x stays 3.6 (absolute, not 9x)")
	p_abs.erase("qi_mult_divine")
	assert_false(p_abs.has("qi_mult_divine"), "reset erases qi_mult_divine")
	assert_near(LandQi.effective_base_density(p_abs), 1.2, 1e-6, "reset restores exact natural 1.2")

	# 4. MapChange.scar() composes multiplicatively with qi_mult_divine.
	var db := WorldDB.new()
	db.put(
		"places",
		{
			"id": "p_scar",
			"name": "Sơn Cốc",
			"density": 1.2,
			"qi_mult_divine": 3.0,
			"qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}},
		}
	)
	assert_near(LandQi.effective_base_density(db.peek_record("places", "p_scar")), 3.6, 1e-6, "pre-scar 1.2 * 3.0")
	var scarred: bool = MapChange.scar(db, "p_scar", -0.2, {}, 1201, 0, "test_scar", gd)
	assert_true(scarred, "MapChange.scar applied cleanly")
	var after_scar: Dictionary = db.peek_record("places", "p_scar")
	assert_near(float(after_scar.get("density", 0.0)), 1.0, 1e-6, "natural base scarred from 1.2 -> 1.0")
	assert_near(LandQi.effective_base_density(after_scar), 3.0, 1e-6, "scar composes multiplicatively: 1.0 * 3.0 == 3.0")


func test_land_qi_settled_cap_blessing_and_precommit_reset_preview() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var qi_settled := {
		"settled": true,
		"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0},
		"variants": {},
		"land_density": 1.2,
	}
	db.put("places", {"id": "p_set", "name": "Thanh Thành", "density": 1.2, "qi_mult_divine": 5.0, "qi": qi_settled})

	# 1. Under 5.0x blessing, settled cap (1.8) lifts to maxf(1.8, 6.0) = 6.0.
	var p: Dictionary = db.peek_record("places", "p_set")
	var d4_eff: float = LandQi.effective_base_density(p)
	var st_blessed: Dictionary = LandQi.stacked_density(
		gd, null, qi_settled, d4_eff, 0.0, 0.0, 0.0, db, "p_set", LandQi.divine_mult(p)
	)
	assert_near(float(st_blessed.get("cap", 0.0)), 6.0, 1e-6, "settled cap lifted to d4_eff = 6.0 under 5.0x")
	assert_near(float(st_blessed.get("total", 0.0)), 6.0, 1e-6, "settled total reaches 6.0 under 5.0x")

	# 2. Pre-commit [Reset to 1.0x] preview while db STILL holds qi_mult_divine = 5.0:
	# passing explicit qi_mult_divine = 1.0 MUST NOT fall back to db's 5.0, even on natural base_d > 1.8!
	db.put("places", {"id": "p_rich_set", "name": "Đế Đô", "density": 2.0, "qi_mult_divine": 5.0, "qi": qi_settled})
	var st_preview_reset: Dictionary = LandQi.stacked_density(
		gd, null, qi_settled, 2.0, 0.0, 0.0, 0.0, db, "p_rich_set", 1.0
	)
	assert_near(float(st_preview_reset.get("cap", 0.0)), 1.8, 1e-6, "explicit 1.0 preview restores exact 1.8 cap despite db=5.0")
	assert_near(float(st_preview_reset.get("total", 0.0)), 1.8, 1e-6, "explicit 1.0 preview caps 2.0 natural base to 1.8")

	# 3. Omitting qi_mult_divine (-1.0 default) auto-resolves 5.0 from db.
	var st_auto: Dictionary = LandQi.stacked_density(gd, null, qi_settled, 6.0, 0.0, 0.0, 0.0, db, "p_set")
	assert_near(float(st_auto.get("cap", 0.0)), 6.0, 1e-6, "omitted qi_mult_divine auto-resolves from db")

	# 4. Actual reset (erasing qi_mult_divine) restores exact 1.8 cap.
	var p_reset: Dictionary = db.get_record("places", "p_rich_set")
	p_reset.erase("qi_mult_divine")
	db.put("places", p_reset)
	var st_after_reset: Dictionary = LandQi.stacked_density(
		gd, null, qi_settled, LandQi.effective_base_density(p_reset), 0.0, 0.0, 0.0, db, "p_rich_set", LandQi.divine_mult(p_reset)
	)
	assert_near(float(st_after_reset.get("cap", 0.0)), 1.8, 1e-6, "erasing qi_mult_divine restores exact 1.8 cap")


func test_cultivation_rate_remote_place_and_local_callers_divine_qi() -> void:
	var s: GameSession = _fresh_session_for_land_qi()
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var here_id: String = str(c.location_id)
	var here: Dictionary = s.db.get_record("places", here_id)

	# Pick a remote settled place (different from here_id) to verify remote-place forwarding.
	var dest_id: String = ""
	for pl in s.db.all("places"):
		var pid: String = str(pl.get("id", ""))
		if pid != "" and pid != here_id and bool(Dictionary(pl.get("qi", {})).get("settled", false)):
			dest_id = pid
			break
	assert_true(dest_id != "", "found a remote settled place for dest cultivation preview")
	var dest: Dictionary = s.db.get_record("places", dest_id)
	var dest_nat: float = float(dest.get("density", 1.0))

	var rate_dest_base: float = (
		CultivationRules
		. rate_per_season(c, s.gd, s.db, sh, LandQi.effective_base_density(dest), false, dest.get("qi", {}), dest_id, 1.0)
		. total
	)
	dest["qi_mult_divine"] = 5.0
	s.db.put("places", dest)
	var rate_dest_blessed: float = (
		CultivationRules
		. rate_per_season(
			c, s.gd, s.db, sh, LandQi.effective_base_density(dest), false, dest.get("qi", {}), dest_id, LandQi.divine_mult(dest)
		)
		. total
	)
	assert_true(
		rate_dest_blessed > rate_dest_base * 1.5,
		"remote dest 5.0x blessing raises rate_per_season via place_id_override (%.2f -> %.2f, nat %.2f)"
		% [rate_dest_base, rate_dest_blessed, dest_nat]
	)
	dest.erase("qi_mult_divine")
	s.db.put("places", dest)

	# Local callers: GameQuery.breakdown("rate"), Advisor.progress(), GameSession.local_density() / place_density().
	var rate_local_before: float = float(GameQuery.breakdown(s, "rate").get("total", 0.0))
	var adv_before: float = float(Advisor.progress(s).get("rate", 0.0))
	var loc_d_before: float = s.local_density(sh)
	assert_near(rate_local_before, adv_before, 1e-4, "Advisor.progress and GameQuery.breakdown agree before blessing")

	here["qi_mult_divine"] = 4.0
	s.db.put("places", here)
	s.state_revision += 1
	var rate_local_after: float = float(GameQuery.breakdown(s, "rate").get("total", 0.0))
	var adv_after: float = float(Advisor.progress(s).get("rate", 0.0))
	var loc_d_after: float = s.local_density(sh)
	var pl_d_after: float = s.place_density(here_id)
	assert_true(rate_local_after > rate_local_before * 1.5, "GameQuery.breakdown('rate') reflects 4.0x blessing")
	assert_near(rate_local_after, adv_after, 1e-4, "Advisor.progress matches blessed GameQuery.breakdown")
	assert_true(loc_d_after > loc_d_before * 1.5, "GameSession.local_density reflects 4.0x blessing")
	assert_near(loc_d_after, pl_d_after, 1e-4, "GameSession.place_density matches local_density")

	here.erase("qi_mult_divine")
	s.db.put("places", here)
	s.state_revision += 1
	assert_near(float(GameQuery.breakdown(s, "rate").get("total", 0.0)), rate_local_before, 1e-4, "reset restores exact rate")
	s.shutdown()


func test_talent_place_floor_and_cache_invalidation_with_world_sim_backend() -> void:
	var gd: GameData = TestFixtures.small_game_data()
	var db: WorldDB = TestFixtures.cached_small_world(7)
	var places: Array = db.all("places")
	assert_true(not places.is_empty(), "cached world has places")
	var target: Dictionary = {}
	for p in places:
		if float(p.get("density", 0.0)) >= 0.8 and not Dictionary(p.get("qi", {})).is_empty():
			target = p
			break
	assert_false(target.is_empty(), "found place with density >= 0.8")
	var pid: String = str(target.get("id", ""))
	var probe_person := {"id": "p_probe_q", "location_id": pid, "sect_id": "", "realm_index": 0, "stage": 0, "linh_can": {"elements": {"moc": 50.0}, "variants": {}}}

	# Populate packed cache and direct cache before blessing.
	var _packed_before: PackedFloat64Array = TalentPlace.place_q_packed(gd, db, {})
	var q_before: float = TalentPlace.place_q(gd, db, probe_person, {})
	target["qi_mult_divine"] = 5.0
	db.put("places", target)
	TalentPlace.invalidate_place_q(db, pid)
	WorldSimBackend.invalidate_geo_bundle_cache(db)
	var q_blessed: float = TalentPlace.place_q(gd, db, probe_person, {})
	var packed_after: PackedFloat64Array = TalentPlace.place_q_packed(gd, db, {})
	var p_idx_map: Dictionary = db.s2_place_to_idx_view()
	assert_true(
		q_blessed > q_before * 1.5,
		"TalentPlace.place_q reflects 5.0x blessing after invalidation (%.3f -> %.3f)" % [q_before, q_blessed]
	)
	if p_idx_map.has(pid):
		var p_idx: int = int(p_idx_map[pid])
		assert_near(
			packed_after[p_idx],
			q_blessed,
			1e-4,
			"TalentPlace.place_q_packed reflects 5.0x blessing after invalidate_place_q"
		)

	# Floor invariant: TalentPlace.raw retains max(q_i, 0.1) even on a 0.0-density place.
	db.put("places", {"id": "p_barren_floor", "name": "Hoang Địa", "density": 0.0, "qi_mult_divine": 0.25, "qi": {}})
	TalentPlace.invalidate_place_q(db, "p_barren_floor")
	var barren_person := {"id": "p_barren", "location_id": "p_barren_floor", "sect_id": "", "realm_index": 0, "stage": 0, "linh_can": {"elements": {"moc": 50.0}, "variants": {}}}
	var rf_barren: float = TalentPlace.root_factor(gd, barren_person)
	assert_near(
		TalentPlace.raw(gd, db, barren_person, {}),
		rf_barren * 0.1,
		1e-6,
		"TalentPlace.raw retains max(q_i, 0.1) floor on stacked q_i"
	)

	target.erase("qi_mult_divine")
	db.put("places", target)
	TalentPlace.invalidate_place_q(db, pid)
	WorldSimBackend.invalidate_geo_bundle_cache(db)
	assert_near(TalentPlace.place_q(gd, db, probe_person, {}), q_before, 1e-5, "TalentPlace.place_q restored on reset")


func test_game_query_dto_projection_and_ui_dto_boundary_no_double_multiply() -> void:
	var s: GameSession = _fresh_session_for_land_qi()
	var pid: String = str(s.player.location_id)
	var p: Dictionary = s.db.get_record("places", pid)
	var nat_base: float = float(p.get("density", 1.0))
	p["qi_mult_divine"] = 5.0
	s.db.put("places", p)
	s.state_revision += 1

	# 1. GameQuery.known_places() projects natural density_base, effective density, and qi_mult_divine.
	var kp_hit: Dictionary = {}
	for kp in GameQuery.known_places(s):
		if str(kp.get("id", "")) == pid:
			kp_hit = kp
			break
	assert_false(kp_hit.is_empty(), "known_places contains player's location")
	assert_near(float(kp_hit.get("density_base", -1.0)), nat_base, 1e-5, "known_places projects natural density_base")
	assert_near(float(kp_hit.get("density", -1.0)), nat_base * 5.0, 1e-5, "known_places projects effective density")
	assert_near(float(kp_hit.get("qi_mult_divine", -1.0)), 5.0, 1e-5, "known_places projects qi_mult_divine")

	# 2. AliveLayer._extract_place_density reads pre-projected dto["density"] directly without re-multiplying!
	assert_near(
		_AliveLayer._extract_place_density({"id": pid, "rec": kp_hit}),
		nat_base * 5.0,
		1e-5,
		"AliveLayer reads projected density once (never 25x double-multiply)"
	)

	# 3. GameQuery.place_land_details() in Mortal Play & Detached Observer Mode (s.player == null).
	var ld_mortal: Dictionary = GameQuery.place_land_details(s, pid)
	assert_near(float(ld_mortal.get("density_base", -1.0)), nat_base, 1e-5, "place_land_details projects natural density_base")
	assert_near(float(ld_mortal.get("density", -1.0)), nat_base * 5.0, 1e-5, "place_land_details projects blessed density")
	assert_near(float(ld_mortal.get("qi_mult_divine", -1.0)), 5.0, 1e-5, "place_land_details projects qi_mult_divine")
	var bd_mortal: Dictionary = Dictionary(ld_mortal.get("density_breakdown", {}))
	assert_near(float(bd_mortal.get("base", -1.0)), nat_base, 1e-5, "density_breakdown.base stays natural")
	assert_true(float(bd_mortal.get("total", 0.0)) >= nat_base * 5.0 - 1e-4, "density_breakdown.total reflects 5.0x")
	assert_true(
		Array(bd_mortal.get("lines", [])).any(func(l): return str(l).to_lower().contains("divine")),
		"density_breakdown.lines includes explicit divine multiplier line"
	)

	# Detached Observer Mode check (s.player == null): density_breakdown MUST still be populated!
	var saved_player: Character = s.player
	s.player = null
	var ld_obs: Dictionary = GameQuery.place_land_details(s, pid)
	var bd_obs: Dictionary = Dictionary(ld_obs.get("density_breakdown", {}))
	assert_false(bd_obs.is_empty(), "Observer Mode (player == null) still populates density_breakdown")
	assert_near(float(bd_obs.get("base", -1.0)), nat_base, 1e-5, "Observer density_breakdown.base stays natural")
	assert_true(float(bd_obs.get("total", 0.0)) >= nat_base * 5.0 - 1e-4, "Observer density_breakdown.total reflects 5.0x")
	assert_true(
		Array(bd_obs.get("lines", [])).any(func(l): return str(l).to_lower().contains("divine")),
		"Observer density_breakdown.lines includes explicit divine multiplier line"
	)
	s.player = saved_player

	# 4. PlaceLandPlate.normalize_place_land preserves natural density_base vs density_eff,
	#    and guards density_breakdown["base"] from overwriting explicit place["density_base"].
	var plate_payload := {
		"id": pid,
		"density_base": nat_base,
		"density": nat_base * 5.0,
		"qi_mult_divine": 5.0,
		"density_breakdown": {
			"base": nat_base * 5.0,  # intentionally polluted base to verify guard!
			"total": nat_base * 5.0,
			"lines": ["divine qi x5.00"],
		},
	}
	var norm: Dictionary = _PlaceLandPlate.normalize_place_land(plate_payload)
	assert_near(float(norm.get("density_base", -1.0)), nat_base, 1e-5, "PlaceLandPlate preserves natural density_base")
	assert_near(float(norm.get("density_eff", -1.0)), nat_base * 5.0, 1e-5, "PlaceLandPlate preserves blessed density_eff")
	assert_near(float(norm.get("qi_mult_divine", -1.0)), 5.0, 1e-5, "PlaceLandPlate carries qi_mult_divine")
	s.shutdown()


func test_all_caller_surfaces_reflect_divine_qi_and_reset_cleanly() -> void:
	var s: GameSession = _fresh_session_for_land_qi()
	var pid: String = str(s.player.location_id)
	var p: Dictionary = s.db.get_record("places", pid)
	var nat_base: float = float(p.get("density", 1.0))

	p["qi_mult_divine"] = 3.0
	s.db.put("places", p)
	s.state_revision += 1

	var expected_str: String = "%.2f" % (nat_base * 3.0)
	var q_lines: String = "\n".join(PackedStringArray(GameQuery.place_lines(s, pid)))
	assert_true(q_lines.contains(expected_str), "GameQuery.place_lines reflects 3.0x (%s)" % expected_str)

	var tv_stat: String = "\n".join(PackedStringArray(_TerminalViews.stat_block(s, p)))
	assert_true(tv_stat.contains(expected_str), "TerminalViews.stat_block reflects 3.0x (%s)" % expected_str)

	var tv_inspect: String = "\n".join(PackedStringArray(_TerminalViews.show(s, pid)))
	assert_true(tv_inspect.contains(expected_str), "TerminalViews.show('places') reflects 3.0x (%s)" % expected_str)

	var lens: Dictionary = GameQuery.qi_danger_lens(s)
	var lens_hit: Dictionary = {}
	for lp in Array(lens.get("places", [])):
		if str(lp.get("id", "")) == pid:
			lens_hit = lp
			break
	assert_false(lens_hit.is_empty(), "qi_danger_lens includes player location")
	assert_near(float(lens_hit.get("density", -1.0)), nat_base * 3.0, 1e-5, "qi_danger_lens reflects 3.0x density")

	p.erase("qi_mult_divine")
	s.db.put("places", p)
	s.state_revision += 1
	var lens_reset: Dictionary = GameQuery.qi_danger_lens(s)
	for lp in Array(lens_reset.get("places", [])):
		if str(lp.get("id", "")) == pid:
			assert_near(float(lp.get("density", -1.0)), nat_base, 1e-5, "qi_danger_lens resets cleanly to 1.0x")
			break
	s.shutdown()


func test_repo_wide_zero_unmigrated_raw_place_density_reads() -> void:
	var roots: Array[String] = ["res://src/gameplay", "res://src/debug_terminal"]
	var files: Array[String] = []
	for root in roots:
		_collect_gd_files(root, files)
	assert_true(files.size() > 30, "scanned gameplay + debug_terminal gd scripts (%d files)" % files.size())

	# Matches raw place density reads: .get("density", ...), ["density"], .density on place-like identifiers,
	# or .get("land_density", ...) / ["land_density"].
	var raw_re := RegEx.new()
	raw_re.compile(
		"(?:\\b(?:p|pl|place|places|here|here_p|dest|to|rec|spl|loc|pd|cur_place)\\s*(?:\\.get\\(\\s*\"density\"|\\[\\s*\"density\"\\s*\\]|\\.density\\b))|\\.get\\(\\s*\"land_density\"|\\[\\s*\"land_density\"\\s*\\]|places\"\\s*,\\s*[^\\)]+\\)\\s*\\.get\\(\\s*\"density\""
	)

	var allowed_files: Array[String] = [
		"res://src/gameplay/world/land_qi.gd",
		"res://src/gameplay/world/world_builder.gd",
		"res://src/gameplay/world/world_generator.gd",
		"res://src/gameplay/world/map_change.gd",
	]

	var violations: Array[String] = []
	for path in files:
		if allowed_files.has(path):
			continue
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for idx in lines.size():
			var raw_line: String = lines[idx]
			var stripped: String = raw_line.strip_edges()
			if stripped.begins_with("#"):
				continue
			var code: String = raw_line.split("#")[0]
			if raw_re.search(code) == null:
				continue
			# Allow explicit natural `density_base` DTO projection lines in game_query.gd.
			if path == "res://src/gameplay/session/game_query.gd" and code.contains("var density_base:"):
				continue
			violations.append("%s:%d: %s" % [path, idx + 1, stripped])

	assert_true(
		violations.is_empty(),
		"Found unmigrated raw place density reads (must route via LandQi.effective_base_density):\n"
		+ "\n".join(violations)
	)


func _fresh_session_for_land_qi() -> GameSession:
	return TestFixtures.cached_small_session(7)


static func _collect_gd_files(dir_path: String, out: Array[String]) -> void:
	var d: DirAccess = DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	while true:
		var name: String = d.get_next()
		if name == "":
			break
		if name.begins_with("."):
			continue
		var full: String = dir_path.path_join(name)
		if d.current_is_dir():
			_collect_gd_files(full, out)
		elif name.ends_with(".gd"):
			out.append(full)
	d.list_dir_end()
