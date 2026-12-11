extends DaoTestSuite
## Stage-1 World & Economy Polish Regression Suite (`MP-28`, `MP-29`, `MP-31` beasts & insects).
## Verifies:
## - MP-28: Combat Formation Diagram L2/L3 raise cost curve (`level - 2` exponent) & dampened `fuel_growth` (1.35).
## - MP-29: `SectPolitics` `ws == 0` truce termination, Candidate #9 (`inv_frac=0.6`, `reserve_mult=8`), and
##          Great-Seat T4 artifact / `beast_egg` / `cong_phap` auction liquidity with strict Formula H conservation.
## - MP-31: >= 6 (8) wild authored Spirit Beasts (`owner_id == ""`, imported portraits, `WorldBuilder` spawn) and
##          >= 4 (6) bilingual VI/EN Spirit Insect wild-swarm pulse encounters covering all 8 species.

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")


func test_mp28_diagram_raise_cost_scaling_and_dampened_fuel() -> void:
	var gd: GameData = game_data()
	var dcfg: Dictionary = Diagrams.cfg(gd)
	var budgets: Dictionary = gd.file("events_budgets").per_realm
	var realms := ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"]
	assert_near(float(dcfg.fuel.fuel_growth), 1.35, 1e-6, "fuel_growth dampened from 1.6 to 1.35")
	assert_near(float(dcfg.cost_growth), 1.8, 1e-6, "cost_growth calibrated to 1.8")

	for g in realms.size():
		var lt_max: float = float(budgets[realms[g]].linh_thach_max)
		var c2: int = Diagrams.raise_cost(gd, g, 2)
		var c3: int = Diagrams.raise_cost(gd, g, 3)
		assert_eq(c2, int(dcfg.cost_lt[g]), "grade %d L1->L2 uses 1.0x base cost_lt (no off-by-one exponent)" % g)
		assert_true(
			float(c2) <= lt_max * 1.05,
			"grade %d L1->L2 (%d LT) fits ~1.0x realm budget (%.0f LT)" % [g, c2, lt_max]
		)
		assert_eq(
			c3,
			int(round(float(dcfg.cost_lt[g]) * float(dcfg.cost_growth))),
			"grade %d L2->L3 uses cost_growth^1" % g
		)

	# Grade 3-4 per-fight lay fuel is meaningfully dampened vs old 1.6^2 / 1.6^4 curve.
	var g4_l3_fuel: int = Diagrams.fuel(gd, 4, 4, 3, 4)
	assert_true(g4_l3_fuel < 25000, "Grade 4 L3 lay fuel (%d) dampened well below old 30,720 LT" % g4_l3_fuel)


func test_mp29_sect_politics_ws_zero_truce_terminates_deadlock() -> void:
	var gd: GameData = game_data()
	var c: Dictionary = gd.file("sects_members").politics
	var db := WorldDB.new()
	for sid in ["s1", "s2"]:
		db.put(
			"sects",
			{
				"id": sid,
				"name": sid,
				"kind": "great",
				"status": "active",
				"alignment": "chinh" if sid == "s1" else "ma",
				"treasury": 100000.0,
				"levels": {"military": 4},
				"dials": {"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2},
				"attitude": {},
				"grudge": {},
				"relation": {"s2" if sid == "s1" else "s1": "war"},
				"truce": {},
				"wars": ["s2" if sid == "s1" else "s1"],
			}
		)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {"s1": 0.0, "s2": 0.0}})
	db.put("markets", {"id": "mk_s1", "sect_id": "s1", "pool": 0.0})
	db.put("markets", {"id": "mk_s2", "sect_id": "s2", "pool": 0.0})
	var lim: float = float(c.weariness_limit)
	var war := {
		"id": "war_zero_ws",
		"a": "s1",
		"d": "s2",
		"goal": {"kind": "vassal", "id": "v_stub", "name": "stub", "threshold": 30},
		"ws": 0,
		"w_a": lim + 5.0,
		"w_d": lim + 5.0,
		"seasons": 6,
		"began": [1200, 0],
	}
	db.put("world", {"id": SectPolitics.WARS, "wars": [war], "next": 2})
	var money := MoneyLedger.new(db)
	SectPolitics._begin(gd, db)
	# Equal zero strengths guarantee dws == 0 deterministically so ws stays 0 and truce fires on ws == 0.
	SectPolitics._resolve_wars(gd, db, money, {"s1": 0.0, "s2": 0.0}, 1202, 0, "ws_zero_seed")
	assert_true(
		Array(db.get_record("world", SectPolitics.WARS).wars).is_empty(),
		"ws == 0 stalemate war concludes instead of deadlocking forever"
	)
	assert_eq(str(db.get_record("sects", "s1").relation.get("s2", "")), "truce", "s1 relation transitioned to truce")
	assert_eq(str(db.get_record("sects", "s2").relation.get("s1", "")), "truce", "s2 relation transitioned to truce")


func _seed_auction_npc(
	db: WorldDB,
	nid: String,
	loc_id: String,
	realm_i: int,
	purse: float,
	sect_id: String,
	sect_rank: String,
	root_el: String = "kim"
) -> Dictionary:
	var rec := {
		"id": nid,
		"name": nid,
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": realm_i,
		"stage": 0,
		"level": 1,
		"location_id": loc_id,
		"linh_thach": purse,
		"sect_id": sect_id,
		"sect_rank": sect_rank,
		"archetype": "kiem_tu",
		"linh_can": {"elements": {root_el: 75.0}, "variants": {}},
		"thien_phu": {"than_hon": 60, "ngo_tinh": 60, "can_cot": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		"main_tech": "existing_t3",
		"techniques": {
			"existing_t3": {
				"layer": 3,
				"def": {"tech_id": "existing_t3", "tech_kind": "main", "tier": 3, "names": [root_el], "abilities": []}
			}
		},
		"equipped": [],
		"equip_slots": {},
		"skills": {},
		"beasts": [],
		"insect_colonies": [],
		"npc_traits": {},
	}
	db.put("people", rec)
	return db.get_record("people", nid)


func test_mp29_candidate9_and_t4_egg_cong_phap_auction_liquidity_conserved() -> void:
	var gd: GameData = game_data()
	var money_cfg: Dictionary = gd.file(WorldEconomy.FILE).money
	assert_near(float(money_cfg.inv_frac), 0.6, 1e-9, "Candidate #9 inv_frac == 0.6")
	assert_eq(int(money_cfg.reserve_mult), 8, "Candidate #9 reserve_mult == 8")

	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "Region 1", "places": ["l_gs"], "price_index": {}})
	db.put("regions", {"id": "r2", "name": "Region 2", "places": ["l_far"], "price_index": {}})
	db.put("places", {"id": "l_gs", "name": "Great Seat", "kind": "great_seat", "market": true, "region_id": "r1", "holder": "s_hold"})
	db.put("places", {"id": "l_far", "name": "Remote Peak", "kind": "city", "market": true, "region_id": "r2", "holder": "s_bid"})
	db.put("sects", {"id": "s_hold", "name": "Host Sect", "kind": "great", "status": "active", "state": "steady", "treasury": 200000.0, "cash_costs": 1000.0, "hq_place_id": "l_gs"})
	db.put("sects", {"id": "s_bid", "name": "Remote Great Sect", "kind": "great", "status": "active", "state": "steady", "treasury": 2000000.0, "cash_costs": 2000.0, "hq_place_id": "l_far"})
	db.put("sects", {"id": "s_cons", "name": "Consignor Sect", "kind": "great", "status": "active", "state": "steady", "treasury": 200000.0, "cash_costs": 1000.0, "hq_place_id": "l_gs"})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s_hold"), "sect_id": "s_hold", "pool": 50000.0, "regions": {"r1": {}}, "classes": {}, "crafted": {}, "player": {}})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id("s_bid"), "sect_id": "s_bid", "pool": 50000.0, "regions": {"r2": {}}, "classes": {}, "crafted": {}, "player": {}})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {"s_hold": 0.0, "s_bid": 0.0, "s_cons": 0.0}})

	# Seed remote Hoa Than (realm 4) & remote Nguyen Anh Sect Elder (realm 3) in r2,
	# plus local Ket Dan Sect Elder (realm 2, ngu_thu == 0) in r1, plus consignor in s_cons.
	_seed_auction_npc(db, "p_ht_far", "l_far", 4, 800000.0, "s_bid", "truong_lao", "kim")
	_seed_auction_npc(db, "p_na_far", "l_far", 3, 250000.0, "s_bid", "truong_lao", "kim")
	_seed_auction_npc(db, "p_kd_local", "l_gs", 2, 120000.0, "s_bid", "truong_lao", "moc")
	_seed_auction_npc(db, "p_consignor", "l_gs", 2, 20000.0, "s_cons", "noi_mon", "hoa")

	_MarketAuctions.clear_caches()
	var auc_id: String = db.add(
		_MarketAuctions.TABLE,
		{
			"place_id": "l_gs",
			"place_name": "Great Seat",
			"place_kind": "great_seat",
			"is_great_seat": true,
			"region_id": "r1",
			"market_sect_id": "s_hold",
			"holder_sect_id": "s_hold",
			"status": "open",
			"announce_season": 96,
			"fire_season": 100,
			"lots": [],
			"eval_cache": {},
		}
	)
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)
	var sect_rem: Dictionary = _MarketAuctions.init_sect_auction_budgets(gd, db, true)
	var items := ItemFactory.new(gd)
	var money := MoneyLedger.new(db)
	money.open_season()

	# (a) Great-Seat T4 artifact draws continent-wide Hoa Than & Nguyen Anh Sect Elders from r2.
	var t4_art: Dictionary = items.artifact(rng(901), 4, 3)
	t4_art["element"] = "kim"
	t4_art["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var t4_id: String = db.add("items", t4_art)
	var t4_rec: Dictionary = db.get_record("items", t4_id)
	var v_t4: int = _MarketAppraisal.v_appraised(gd, t4_rec)
	var lot_t4 := {
		"lot_id": "lot_t4",
		"item_id": t4_id,
		"consignor_id": "",
		"consignor_sect_id": "",
		"v_appraised": v_t4,
		"reserve": _MarketAuctions.house_reserve_of(gd, v_t4),
		"status": "pending",
	}
	var fins_t4: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_t4, 100, sect_rem)
	assert_true(fins_t4.size() >= 2, "Great-Seat T4 artifact draws >= 2 continent-wide high-realm finalists (got %d)" % fins_t4.size())
	var saw_ht := false
	var saw_na := false
	for f in fins_t4:
		if str(f.npc_id) == "p_ht_far":
			saw_ht = true
		elif str(f.npc_id) == "p_na_far":
			saw_na = true
			assert_near(float(f.g_eval), 0.0, 1e-9, "Realm-3 elder stores g_eval=0.0 so T4 heirloom is not illegally equipped")
	assert_true(saw_ht and saw_na, "Both remote Hoa Than and remote Nguyen Anh elder bid on Great-Seat T4 artifact")
	var clr_t4: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, fins_t4, int(lot_t4.reserve))
	assert_false(Dictionary(clr_t4.winner).is_empty(), "T4 artifact clears with a winner")
	_MarketAuctions.settle_lot_direct(gd, db, money, null, auc, lot_t4, clr_t4.winner, int(clr_t4.hammer), 100, sect_rem, false)

	# (b) Great-Seat rarity-3 beast_egg clears via Sect Elder Beast Hall gift valuation even with ngu_thu == 0.
	var egg: Dictionary = items.beast_egg("lynx_tiger", 3)
	egg["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var egg_id: String = db.add("items", egg)
	var v_egg: int = _MarketAppraisal.v_appraised(gd, db.get_record("items", egg_id))
	var lot_egg := {
		"lot_id": "lot_egg",
		"item_id": egg_id,
		"consignor_id": "",
		"consignor_sect_id": "",
		"v_appraised": v_egg,
		"reserve": _MarketAuctions.house_reserve_of(gd, v_egg),
		"status": "pending",
	}
	var fins_egg: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_egg, 100, sect_rem)
	assert_true(fins_egg.size() >= 1, "Rarity-3 beast_egg draws >= 1 Sect Elder finalist even with ngu_thu == 0")
	var clr_egg: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, fins_egg, int(lot_egg.reserve))
	_MarketAuctions.settle_lot_direct(gd, db, money, null, auc, lot_egg, clr_egg.winner, int(clr_egg.hammer), 100, sect_rem, false)

	# (c) NPC-consigned cong_phap clears via Sect Elder Scripture Pavilion gift valuation; market_bought stays clamped.
	var cp_item := {
		"kind": "cong_phap",
		"tech_id": "wild_flame_scripture",
		"tech_kind": "main",
		"tier": 2,
		"names": ["hoa"],
		"origin": "authored",
		"value": 3000,
		"qty": 1,
		"owner_id": _MarketAuctions.auction_owner(auc_id),
	}
	var cp_id: String = db.add("items", cp_item)
	var cp_rec: Dictionary = db.get_record("items", cp_id)
	var v_cp: int = _MarketAppraisal.v_appraised(gd, cp_rec)
	var lot_cp := {
		"lot_id": "lot_cp",
		"item_id": cp_id,
		"consignor_id": "p_consignor",
		"consignor_sect_id": "s_cons",
		"v_appraised": v_cp,
		"reserve": _MarketAuctions.npc_reserve_of(gd, v_cp),
		"status": "pending",
	}
	var fins_cp: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_cp, 100, sect_rem)
	assert_true(fins_cp.size() >= 1, "NPC-consigned cong_phap draws >= 1 Sect Elder finalist")
	var clr_cp: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, fins_cp, int(lot_cp.reserve))
	_MarketAuctions.settle_lot_direct(gd, db, money, null, auc, lot_cp, clr_cp.winner, int(clr_cp.hammer), 100, sect_rem, false)

	# Provenance anti-flip check: market_bought cong_phap must return 0.0 from sect_treasury_gift_g_eval.
	var mb_cp: Dictionary = cp_rec.duplicate(true)
	mb_cp["market_bought"] = true
	assert_near(
		_MarketEval.sect_treasury_gift_g_eval(gd, db, db.get_record("people", "p_kd_local"), mb_cp, 0.5, true, "s_cons"),
		0.0,
		1e-9,
		"market_bought cong_phap stays provenance-clamped (0.0 gift valuation)"
	)

	# Formula H conservation across all 3 auction settlements.
	assert_near(float(money.season_check().gap), 0.0, 1e-6, "Formula H conservation gap == 0.0 across T4/egg/cong_phap auctions")
	_MarketAuctions.clear_caches()


func test_mp31_wild_authored_spirit_beasts_and_insect_swarm_encounters() -> void:
	var gd: GameData = game_data()
	var wh: Dictionary = gd.file("world_history")
	var beasts: Array = Array(wh.get("beasts", []))
	var wild_beasts: Array = []
	var has_kd := false
	var has_na := false
	var icon_cache: Dictionary = {}
	for raw_b in beasts:
		var b: Dictionary = raw_b as Dictionary
		if str(b.get("owner_id", "")) == "":
			wild_beasts.append(b)
			var r_str: String = str(b.get("realm", ""))
			if r_str == "ket_dan":
				has_kd = true
			elif r_str == "nguyen_anh":
				has_na = true
			var pp: String = GameQuery.beast_portrait_path(b, icon_cache)
			assert_true(pp != "" and ResourceLoader.exists(pp), "wild beast '%s' resolves to imported portrait (%s)" % [str(b.key), pp])
	assert_true(wild_beasts.size() >= 6, "at least 6 wild authored Spirit Beasts seeded (got %d)" % wild_beasts.size())
	assert_true(has_kd and has_na, "wild authored Spirit Beasts span Ket Dan and Nguyen Anh realms")

	# Verify WorldBuilder._step_beasts() instantiates all wild authored beasts with owner_id == "" and portrait_path.
	var db: WorldDB = TestFixtures.cached_world(7)
	var spawned_wild: int = 0
	for b in wild_beasts:
		var bkey: String = str(b.key)
		var matches: Array = db.find("people", func(p): return str(p.get("cast_key", "")) == bkey)
		assert_eq(matches.size(), 1, "wild beast '%s' spawned once in WorldDB" % bkey)
		var rec: Dictionary = matches[0] as Dictionary
		assert_true(bool(rec.get("is_beast", false)) and bool(rec.get("alive", false)), "wild beast '%s' is living beast" % bkey)
		assert_eq(str(rec.get("owner_id", "x")), "", "wild beast '%s' has owner_id == ''" % bkey)
		assert_false(bool(rec.get("active_in_combat", true)), "wild beast '%s' is not active_in_combat" % bkey)
		assert_true(GameQuery.beast_portrait_path(rec, icon_cache) != "", "spawned wild beast '%s' resolves portrait" % bkey)
		spawned_wild += 1
	assert_eq(spawned_wild, wild_beasts.size(), "all wild authored beasts verified in WorldDB")

	# Verify >= 4 Spirit Insect wild-swarm pulse encounters cover all 8 species & validate cleanly in VI and EN.
	var templates: Array = Array(gd.file("events_templates").get("templates", []))
	var insect_species: Dictionary = Dictionary(gd.file("creatures_linh_trung").get("species", {}))
	var vi_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/vi/events_templates.json"))
	var en_doc: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/l10n/en/events_templates.json"))
	var vi_recs: Dictionary = Dictionary((vi_doc as Dictionary).get("records", {}))
	var en_recs: Dictionary = Dictionary((en_doc as Dictionary).get("records", {}))
	var insect_events: int = 0
	var covered_species: Dictionary = {}
	for raw_t in templates:
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		if not tid.begins_with("ev_insect_swarm_"):
			continue
		insect_events += 1
		var errs: Array = []
		var warns: Array = []
		EventDataValidator.validate_event_record(t, "events_templates", gd, errs, warns)
		assert_true(errs.is_empty(), "insect event '%s' passes EventDataValidator (%s)" % [tid, str(errs)])
		assert_true(vi_recs.has(tid) and en_recs.has(tid), "insect event '%s' has both VI and EN l10n overlays" % tid)
		for ch in Array(t.get("choices", [])):
			for fx in Array(Dictionary(ch.get("success", {})).get("effects", [])):
				if str(fx.get("type", "")) == "insect_brood":
					covered_species[str(fx.get("species_id", ""))] = true
	assert_true(insect_events >= 4, "at least 4 Spirit Insect wild-swarm encounters seeded (got %d)" % insect_events)
	for sid in insect_species.keys():
		assert_true(covered_species.has(str(sid)), "Spirit Insect species '%s' reachable via wild swarm pulse" % str(sid))


func test_mp31_wild_authored_beast_encounter_binding() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	db.put("regions", {"id": "r_north", "name": "North", "places": ["pl_lair", "pl_forest", "pl_pass"]})
	db.put("regions", {"id": "r_south", "name": "South", "places": ["pl_south"]})
	db.put("places", {"id": "pl_lair", "name": "Tiger Lair", "kind": "beast_lair", "region_id": "r_north"})
	db.put("places", {"id": "pl_forest", "name": "Frost Wood", "kind": "forest", "region_id": "r_north"})
	db.put("places", {"id": "pl_pass", "name": "North Pass", "kind": "gorge", "region_id": "r_north"})
	db.put("places", {"id": "pl_south", "name": "South Marsh", "kind": "swamp", "region_id": "r_south"})
	db.put("people", {"id": "p_player", "name": "Player", "alive": true, "is_player": true, "is_beast": false, "realm_index": 2, "location_id": "pl_lair"})
	db.put("people", {"id": "p_npc", "name": "Wanderer", "alive": true, "is_player": false, "is_beast": false, "realm_index": 2, "location_id": "pl_lair"})
	db.put(
		"people",
		{
			"id": "p_wild_tiger",
			"name": "Bạch Hổ Vương",
			"cast_key": "bach_ho_vuong",
			"alive": true,
			"is_beast": true,
			"owner_id": "",
			"realm_index": 2,
			"location_id": "pl_lair",
			"created_by": "cast",
		}
	)
	db.put(
		"people",
		{
			"id": "p_wild_wolf",
			"name": "Hàn Sương Lang",
			"cast_key": "han_suong_lang",
			"alive": true,
			"is_beast": true,
			"owner_id": "",
			"realm_index": 1,
			"location_id": "pl_forest",
			"created_by": "cast",
		}
	)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var src := EventTemplateSource.new(gd, db, builds)

	# 1. Exact-place priority for player encounter.
	var ctx_lair := {"year": 100, "season": 1, "player": {"id": "p_player", "realm_index": 2}, "place": {"id": "pl_lair"}}
	var res_exact: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_lair, rng(101))
	assert_eq(res_exact, "p_wild_tiger", "player at wild beast's exact place encounters that authored wild beast")

	# 2. Same-region fallback when player is at another place in the same region within +-1 realm.
	var ctx_pass := {"year": 100, "season": 1, "player": {"id": "p_player", "realm_index": 2}, "place": {"id": "pl_pass"}}
	var res_region: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_pass, rng(102))
	assert_true(
		res_region == "p_wild_tiger" or res_region == "p_wild_wolf",
		"player in same region within +-1 realm binds a living wild authored beast (got %s)" % res_region
	)

	# 3. Out-of-realm tolerance falls back to procedural event beast.
	var ctx_high := {"year": 100, "season": 1, "player": {"id": "p_player", "realm_index": 4}, "place": {"id": "pl_lair"}}
	var res_high: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_high, rng(103))
	assert_true(res_high != "p_wild_tiger" and res_high != "p_wild_wolf", "out-of-realm player does not bind low-realm wild beast")
	assert_eq(str(db.peek_record("people", res_high).get("created_by", "")), "event", "out-of-realm fallback creates procedural event beast")

	# 4. NPC encounter never consumes unique wild authored beasts.
	var ctx_npc := {"year": 100, "season": 1, "player": {"id": "p_npc", "realm_index": 2}, "place": {"id": "pl_lair"}}
	var res_npc: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_npc, rng(104))
	assert_true(res_npc != "p_wild_tiger" and res_npc != "p_wild_wolf", "NPC encounter falls back to procedural beast instead of stealing authored wild beast")
	assert_eq(str(db.peek_record("people", res_npc).get("created_by", "")), "event", "NPC encounter fallback creates procedural event beast")

	# 5. Cross-region isolation falls back to procedural event beast.
	var ctx_south := {"year": 100, "season": 1, "player": {"id": "p_player", "realm_index": 2}, "place": {"id": "pl_south"}}
	var res_south: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_south, rng(105))
	assert_true(res_south != "p_wild_tiger" and res_south != "p_wild_wolf", "player in region without wild beasts falls back to procedural beast")
	assert_eq(str(db.peek_record("people", res_south).get("created_by", "")), "event", "cross-region fallback creates procedural event beast")

	# 6. Once tamed (owner_id != ""), the beast is no longer selected as a wild encounter.
	var tamed_tiger: Dictionary = db.get_record("people", "p_wild_tiger")
	tamed_tiger["owner_id"] = "p_player"
	db.put("people", tamed_tiger)
	var ctx_after_tame := {"year": 100, "season": 1, "player": {"id": "p_player", "realm_index": 3}, "place": {"id": "pl_lair"}}
	var res_after_tame: String = src._bind_npc({"mode": "beast", "realm_offset": 0}, ctx_after_tame, rng(106))
	assert_true(res_after_tame != "p_wild_tiger" and res_after_tame != "p_wild_wolf", "tamed beast is excluded from wild encounters")
	assert_eq(str(db.peek_record("people", res_after_tame).get("created_by", "")), "event", "post-tame fallback creates procedural event beast")

	# 7. Real cached_world(7) integration: player at bach_ho_vuong's spawned home binds bach_ho_vuong.
	var wdb: WorldDB = TestFixtures.cached_world(7)
	var found: Array = wdb.find("people", func(p): return str(p.get("cast_key", "")) == "bach_ho_vuong")
	assert_eq(found.size(), 1, "bach_ho_vuong exists in cached_world(7)")
	var bhv: Dictionary = found[0] as Dictionary
	var w_builds := BuildGenerator.new(gd, TestFixtures.tree(), wdb)
	var w_src := EventTemplateSource.new(gd, wdb, w_builds)
	var w_ctx := {
		"year": 100,
		"season": 1,
		"player": {"id": "synthetic_player", "realm_index": int(bhv.get("realm_index", 2))},
		"place": {"id": str(bhv.get("location_id", ""))},
	}
	var res_world: String = w_src._bind_npc({"mode": "beast", "realm_offset": 0}, w_ctx, rng(107))
	assert_eq(res_world, str(bhv.get("id", "")), "real worldgen player at bach_ho_vuong's home binds bach_ho_vuong")
