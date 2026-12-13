extends DaoTestSuite
## Wave A Lane A5 verification:
## - Debunkable false Discovery rumours, corroboration, discard (`Council P1-8`, `Codex GP07`)
## - Unified route-based Travel risk `1 - Π(1 - p_i)`, `season_time_used`, tile secrecy, `safe_roads` (`Codex GP02`, `Council P2-5`)
## - Evergreen World Cycles live wiring: secret realm relic validation, Grand Auctions, Beast Tides, Sect Tournaments (`Council P0-7`, `Codex GP16`, `Codex GP20`)
## - Distinct market stock profiles & rank-scaled stipend config (`Opus GP-10`, `Opus GP-08`)

const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")


func _make_minimal_evergreen_world(seed_str: String) -> WorldDB:
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": seed_str})
	db.put("world", {"id": SectPolitics.WARS, "wars": [], "next": 1})

	var r1: String = db.add("regions", {"name": "Bắc Lãnh", "continent_id": 1, "holder": ""})
	var r2: String = db.add("regions", {"name": "Nam Viêm", "continent_id": 2, "holder": ""})

	var p_hq1: String = db.add("places", {"name": "Thiên Xu Phong", "region_id": r1, "kind": "great_seat", "density": 2.4, "hidden": false})
	var p_hq2: String = db.add("places", {"name": "Thính Vũ Lâu", "region_id": r2, "kind": "great_seat", "density": 2.2, "hidden": false})
	var p_sr_open: String = db.add("places", {"name": "Thiết Mã Cảnh", "region_id": r1, "kind": "secret_realm", "famous": true, "density": 2.0, "hidden": false})
	var p_sr_other: String = db.add("places", {"name": "Phù Tang Cảnh", "region_id": r1, "kind": "secret_realm", "famous": true, "density": 2.1, "hidden": false})
	var p_mk1: String = db.add("places", {"name": "Lam Yên Thị", "region_id": r1, "kind": "market", "density": 1.5, "hidden": false})

	var s1: String = db.add("sects", {
		"name": "Thiên Xu Tông", "key": "thien_xu", "kind": "great", "status": "active",
		"alignment": "trung", "hq_place_id": p_hq1, "region_id": r1, "wars": [], "relation": {}, "attitude": {},
	})
	var s2: String = db.add("sects", {
		"name": "Thính Vũ Lâu", "key": "thinh_vu", "kind": "great", "status": "active",
		"alignment": "ma", "hq_place_id": p_hq2, "region_id": r2, "wars": [], "relation": {}, "attitude": {},
	})
	db.get_record("regions", r1)["holder"] = s1
	db.get_record("regions", r2)["holder"] = s2
	db.get_record("places", p_sr_open)["territory"] = s1
	db.get_record("places", p_sr_other)["territory"] = s1
	db.get_record("places", p_mk1)["territory"] = s1
	db.get_record("places", p_mk1)["holder"] = s1

	db.add("people", {
		"name": "Người Chơi", "alive": true, "is_player": true, "is_beast": false,
		"age": 22.0, "realm_index": 2, "stage": 1, "sect_id": s1, "location_id": p_hq1,
		"power": 3000.0, "linh_thach": 500, "thien_phu": {"khi_van": 80, "can_cot": 80},
	})
	for i in 3:
		db.add("people", {
			"name": "Thủ Lôi %d" % i, "alive": true, "is_player": false, "is_beast": false,
			"age": 26.0 + float(i), "realm_index": 2, "stage": 1,
			"sect_id": s1 if (i % 2) == 0 else s2,
			"location_id": p_hq1 if (i % 2) == 0 else p_hq2,
			"power": 1800.0 + float(i) * 200.0,
			"thien_phu": {"khi_van": 70, "can_cot": 70},
		})
	return db


func test_false_rumour_auto_debunks_and_corroborate_and_discard() -> void:
	var s := TestFixtures.cached_session(4242, {"mode": "roll", "name": "Thám", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	var led: Dictionary = Discovery.ledger(s.db)
	var region_id: String = ""
	var true_slot: String = ""
	var false_slot: String = ""
	for k in led:
		var roll: Dictionary = led[k] as Dictionary
		if str(roll.get("family", "")) != "slot" or not roll.has("place_id"):
			continue
		var pl_reg: String = str(s.db.get_record("places", str(roll.get("place_id", ""))).get("region_id", ""))
		if pl_reg == "":
			continue
		if region_id == "":
			region_id = pl_reg
			true_slot = str(k)
		elif pl_reg != region_id and false_slot == "":
			false_slot = str(k)
			break
	assert_true(false_slot != "" and true_slot != "", "found both a true and false slot for region")

	# 1. False clue auto-debunks within 4 failed seasons (cumulative_coverage >= 0.85).
	s.knowledge.clues = [{
		"id": "clue_false_1", "slot": false_slot, "kind": "rumour",
		"region": region_id, "quality": 0.75, "false": true,
	}]
	var rng := RandomNumberGenerator.new()
	rng.seed = 999
	var debunked_at: int = -1
	for step in range(1, 6):
		var res: Dictionary = Discovery.search(s.gd, s.db, s.knowledge, rng, s.player, 50.0, 1.0, region_id, s.year, s.season)
		assert_true(bool(res.get("shown_conditional", false)), "search result marks shown_conditional")
		if not Array(res.get("debunked", [])).is_empty():
			debunked_at = step
			break
	assert_true(debunked_at >= 3 and debunked_at <= 4, "false clue auto-debunks in 3-4 seasons (got %d)" % debunked_at)
	assert_true(bool(s.knowledge.clues[0].get("debunked", false)), "clue record marked debunked")
	assert_true(float(s.knowledge.clues[0].get("cumulative_coverage", 0.0)) >= 0.85, "cumulative coverage reached >= 0.85")
	assert_eq(int(s.knowledge.clues[0].get("searches_done", 0)), debunked_at, "searches_done persisted accurately")
	assert_false(Discovery.has_searchable_clues_in_region(s.db, s.knowledge, region_id), "has_searchable_clues_in_region skips debunked clues")

	# 2. True clue never falsely auto-debunks even after 4 failed seasons.
	s.knowledge.clues = [{
		"id": "clue_true_1", "slot": true_slot, "kind": "rumour",
		"region": region_id, "quality": 0.5, "false": false,
	}]
	for _step in 4:
		var r_fail := RandomNumberGenerator.new()
		r_fail.seed = 99
		Discovery.search(s.gd, s.db, s.knowledge, r_fail, s.player, 5.0, 1.0, region_id, s.year, s.season)
	assert_false(bool(s.knowledge.clues[0].get("debunked", false)), "true clue is never falsely debunked")

	# 3. Corroborate false clue via neutral local contact (conserved MoneyLedger transfer) & true clue via friendly contact.
	var contact_id: String = ""
	for raw_p in s.db.living():
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			var pl_reg: String = str(s.db.peek_record("places", str(p.get("location_id", ""))).get("region_id", ""))
			if pl_reg == region_id:
				contact_id = str(p.id)
				break
	assert_true(contact_id != "", "found local regional contact")
	var npc_rec: Dictionary = s.db.get_record("people", contact_id)
	npc_rec["attitude"] = 5
	s.db.put("people", npc_rec)
	s.player.linh_thach = 50
	s.sync_player()
	var ledger := MoneyLedger.new(s.db, s.player)
	ledger.open_season()

	s.knowledge.clues = [
		{"id": "c_f", "slot": false_slot, "kind": "rumour", "region": region_id, "quality": 0.7, "false": true},
		{"id": "c_t", "slot": true_slot, "kind": "rumour", "region": region_id, "quality": 0.7, "false": false},
	]
	var cor_f: Dictionary = Discovery.corroborate_clue(s.db, s, "c_f", contact_id)
	assert_true(bool(cor_f.ok), "corroborate false clue ok: %s" % str(cor_f))
	assert_eq(str(cor_f.verdict), "contradicted", "false clue contradicted")
	assert_true(bool(cor_f.debunked), "false clue marked debunked")
	assert_eq(int(cor_f.lt_spent), Discovery.CORROBORATE_LT_COST, "neutral contact charges small LT fee")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.01, "MoneyLedger conserved on corroboration")

	# Friendly contact corroborates true clue as a favor (0 LT), boosts quality clamped to <= 1.0, and rejects repeat/verified.
	npc_rec["attitude"] = 45
	s.db.put("people", npc_rec)
	assert_true(Discovery.has_searchable_clues_in_region(s.db, s.knowledge, region_id), "active unfound clue is searchable")
	var cor_t: Dictionary = Discovery.corroborate_clue(s.db, s, "c_t", contact_id)
	assert_true(bool(cor_t.ok), "corroborate true clue ok")
	assert_eq(str(cor_t.verdict), "verified", "true clue verified")
	assert_true(bool(cor_t.favor_used), "friendly contact uses favor")
	assert_eq(int(cor_t.lt_spent), 0, "friendly contact costs 0 LT")
	assert_true(float(s.knowledge.clues[1].quality) > 0.7 and float(s.knowledge.clues[1].quality) <= 1.0, "verified clue gains quality bonus clamped to 1.0")
	assert_true(Array(s.knowledge.clues[1].get("corroborated_by_ids", [])).has(contact_id), "corroborated_by_ids records witness")
	var cor_dup: Dictionary = Discovery.corroborate_clue(s.db, s, "c_t", contact_id)
	assert_false(bool(cor_dup.ok), "already-verified clue rejects repeat corroboration")
	assert_eq(str(cor_dup.reason), "already_verified")

	# 4. Discard removes clue cleanly.
	var disc: Dictionary = Discovery.discard_clue(s, "c_f")
	assert_true(bool(disc.ok) and bool(disc.removed), "discard removes clue")
	assert_eq(s.knowledge.clues.size(), 1, "one clue remains after discard")


func test_unified_travel_risk_compound_middle_stretch_time_used_and_safe_roads() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	# Graph:
	#   A --(wilderness, danger 1, 0.5s)--> M_DANGER --(wilderness, danger 4, 1.0s)--> B  (fast: 1.5s, dangerous middle!)
	#   A --(road, danger 1, 1.0s)--> M_SAFE --(road, danger 1, 1.0s)--> B               (safe: 2.0s, low hazard!)
	db.add("places", {"id": "pA", "name": "Start", "danger": 1, "links": []})
	db.add("places", {"id": "pM_bad", "name": "Deadly Gorge", "danger": 4, "links": []})
	db.add("places", {"id": "pM_safe", "name": "King Road", "danger": 1, "links": []})
	db.add("places", {"id": "pB", "name": "Goal", "danger": 1, "links": []})
	db.get_record("places", "pA").links.append({"to": "pM_bad", "seasons": 0.5, "mode": "wilderness", "danger": 1})
	db.get_record("places", "pM_bad").links.append({"to": "pB", "seasons": 1.0, "mode": "wilderness", "danger": 4})
	db.get_record("places", "pA").links.append({"to": "pM_safe", "seasons": 1.0, "mode": "road", "danger": 1})
	db.get_record("places", "pM_safe").links.append({"to": "pB", "seasons": 1.0, "mode": "road", "danger": 1})

	var player := Character.new()
	player.id = "c_travel"
	player.location_id = "pA"
	player.realm_index = 1

	# 1. Fastest route goes through dangerous middle stretch (pM_bad) with exact 1 - Π(1 - p_i).
	var fast: Dictionary = Travel.estimate_journey_risk(db, player, "pA", "pB", "ground", {}, gd, null, null, 0.0)
	assert_true(bool(fast.ok), "fastest risk ok: %s" % str(fast))
	assert_eq(int(fast.max_known_danger), 4, "catches dangerous middle stretch even though endpoints are danger 1")
	var hz: Array = gd.file(Travel.RULES_FILE).hazard_per_season
	# Stretch 1: 0.5s @ d1 (0.15) + 0.5s @ d4 (1.2) = 0.675 -> p1 = 1 - exp(-0.675)
	# Stretch 2: 0.5s @ d4 (1.2) = 0.60 -> p2 = 1 - exp(-0.60)
	var p1: float = 1.0 - exp(-(0.5 * float(hz[0]) + 0.5 * float(hz[3])))
	var p2: float = 1.0 - exp(-(0.5 * float(hz[3])))
	var expected_compound: float = 1.0 - (1.0 - p1) * (1.0 - p2)
	assert_near(float(fast.journey_risk), expected_compound, 0.0001, "exact compound 1 - Π(1 - p_i) across real stretches")
	assert_eq(int(fast.arrival_seasons), 2, "1.5s trip with 0.0 season_time_used takes 2 seasons")

	# 2. season_time_used shifts arrival rounding when trip spills past whole season.
	var late: Dictionary = Travel.estimate_journey_risk(db, player, "pA", "pB", "ground", {}, gd, null, null, 0.6)
	assert_eq(int(late.arrival_seasons), 3, "1.5s trip with 0.6 season_time_used spills into 3rd season (2.1 total)")
	assert_near(float(late.arrival_last_share), 0.1, 0.001, "arrival_last_share = 0.1")

	# 3. Concealment talisman (what_if) lowers journey_risk via Formula F7 0.5x on stretches <= 3.
	var concealed: Dictionary = Travel.estimate_journey_risk(
		db, player, "pA", "pB", "ground", {"use_an_than": true, "what_if": true}, gd
	)
	assert_true(bool(concealed.ok), "concealed estimate ok")
	assert_true(float(concealed.journey_risk) < float(fast.journey_risk), "an_than reduces compound risk")

	# 4. Safe Roads posture chooses pA -> pM_safe -> pB (slower 2.0s, much lower risk!).
	var safe: Dictionary = Travel.estimate_journey_risk(
		db, player, "pA", "pB", "ground", {"safe_roads": true}, gd
	)
	assert_true(bool(safe.ok), "safe_roads estimate ok")
	assert_true(bool(safe.safe_roads), "safe_roads flag echoed")
	assert_near(float(safe.seasons), 2.0, 0.001, "safe_roads takes the 2.0s road detour")
	assert_true(float(safe.journey_risk) < float(fast.journey_risk) * 0.35, "safe_roads drastically lowers encounter risk")

	# 5. Live Travel.plan() keeps link-graph stretches empty (RNG parity) and refuses _skip_talisman_ownership_check bypass.
	var live_link: Dictionary = Travel.plan(gd, db, player, null, "pB", "ground", {})
	assert_true(bool(live_link.ok))
	assert_eq(Array(live_link.get("stretches", [])), [], "live link-graph Travel.plan leaves stretches empty for RNG parity")
	var bypass_try: Dictionary = Travel.plan(
		gd, db, player, null, "pB", "ground", {"use_an_than": true, "_skip_talisman_ownership_check": true}
	)
	assert_false(bool(bypass_try.ok), "live Travel.plan refuses _skip_talisman_ownership_check bypass")
	assert_eq(str(bypass_try.code), "none_held")

	# 6. Hidden destination secrecy respected when MapKnowledge is provided.
	db.add("places", {"id": "pHidden", "name": "Secret", "danger": 4, "hidden": true, "links": []})
	db.get_record("places", "pA").links.append({"to": "pHidden", "seasons": 0.5, "mode": "wilderness", "danger": 4})
	var k := MapKnowledge.new()
	k.places["pA"] = true
	var hidden_res: Dictionary = Travel.estimate_journey_risk(db, player, "pA", "pHidden", "ground", {}, gd, null, k)
	assert_false(bool(hidden_res.ok), "unknown hidden destination refused")
	assert_eq(str(hidden_res.code), "unknown_destination", "refusal code is unknown_destination")


func test_evergreen_secret_realm_relic_site_validation_and_live_cycles() -> void:
	var gd := game_data()
	var seed_s := "lane_a5_sr_test"
	var db: WorldDB = _make_minimal_evergreen_world(seed_s)

	# Place the ONLY lost relic at p_sr_other (NOT at p_sr_open), and make p_sr_other hidden!
	var p_sr_open: Dictionary = db.find("places", func(p): return str(p.name) == "Thiết Mã Cảnh")[0]
	var p_sr_other: Dictionary = db.find("places", func(p): return str(p.name) == "Phù Tang Cảnh")[0]
	p_sr_other["hidden"] = true
	db.put("places", p_sr_other)
	var it_id: String = db.add("items", {
		"name": "Phù Tang Chi", "named_id": "phu_tang_chi", "legendary": true,
		"owner_id": str(p_sr_other.id), "lost": true, "tier": 4,
	})
	db.mark_lost(db.get_record("items", it_id), true)

	var sr_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_SECRET_REALM, 1250)
	var logged: Array = _EvergreenWorldCycles.tick_season(db, gd, sr_year, 0, seed_s)
	assert_false(logged.is_empty(), "secret realm cycle fired")
	var sr_ev: Dictionary = {}
	for eid in logged:
		var ev: Dictionary = db.get_record("events", str(eid))
		if str(ev.get("type", "")) == "evergreen_secret_realm":
			sr_ev = ev
			break
	assert_false(sr_ev.is_empty(), "evergreen_secret_realm event logged")
	var tp: Dictionary = Dictionary(Dictionary(sr_ev.get("data", {})).get("text_params", {}))
	assert_eq(str(tp.get("site_id", "")), str(p_sr_open.id), "selected accessible open site (skipped hidden p_sr_other)")
	assert_false(bool(tp.get("relic_local", true)), "did NOT falsely claim another site's relic is local")
	assert_eq(str(tp.get("relic", "")), "", "local relic field empty when owner_id != site_id")
	assert_eq(str(tp.get("relic_scope", "")), "regional_rumor", "framed as traceable regional_rumor")
	assert_eq(str(tp.get("relic_rumor", "")), "Phù Tang Chi", "named regional rumor relic")

	var abs_s: int = MapChange.abs_season(sr_year, 0, gd)
	var active: Array = _EvergreenWorldCycles.get_active_cycles(db, abs_s, _EvergreenWorldCycles.CYCLE_SECRET_REALM)
	assert_eq(active.size(), 1, "get_active_cycles exposes live secret realm entry")
	assert_true(_EvergreenWorldCycles.get_active_cycles(db, abs_s + 20, _EvergreenWorldCycles.CYCLE_SECRET_REALM).is_empty(), "expired cycles filtered out")


func test_evergreen_grand_auction_beast_tide_and_tournament_challenge() -> void:
	var gd := game_data()
	var seed_s := "lane_a5_live_wiring_42"
	var db: WorldDB = _make_minimal_evergreen_world(seed_s)
	var player_rec: Dictionary = db.get_record("people", db.player_id())
	var player := Character.from_dict(player_rec)
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()

	# 1. Grand Auction injects a real announced auction & lots into MarketAuctions with 0 MoneyLedger leak.
	var ga_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, 1250)
	var ga_logged: Array = []
	for s_i in 4:
		ga_logged.append_array(_EvergreenWorldCycles.tick_season(db, gd, ga_year, s_i, seed_s))
	assert_true(db.all(MarketAuctions.TABLE).size() >= 1, "Grand Auction created real announced MarketAuctions record")
	var auc: Dictionary = db.all(MarketAuctions.TABLE)[0] as Dictionary
	assert_true(bool(auc.get("evergreen_grand_auction", false)), "auction tagged evergreen_grand_auction")
	assert_true(Array(auc.get("lots", [])).size() >= 1, "announced auction contains real lots")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "Grand Auction injection leaks zero MoneyLedger")

	# 2. Beast Tide applies timed hazard & defense-quest tag to region.
	var bt_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_BEAST_TIDE, 1250)
	_EvergreenWorldCycles.tick_season(db, gd, bt_year, 0, seed_s)
	var bt_abs: int = MapChange.abs_season(bt_year, 0, gd)
	var bt_cycles: Array = _EvergreenWorldCycles.get_active_cycles(db, bt_abs, _EvergreenWorldCycles.CYCLE_BEAST_TIDE)
	assert_eq(bt_cycles.size(), 1, "Beast Tide registered in active_cycles")
	var bt_reg: String = str((bt_cycles[0] as Dictionary).get("region_id", ""))
	var bt_mod: Dictionary = _EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, bt_abs)
	assert_true(bool(bt_mod.active), "Beast Tide modifier active for targeted region")
	assert_true(float(bt_mod.hazard_mult) > 1.0, "Beast Tide increases regional hazard_mult")
	assert_true(str(bt_mod.defense_quest_tag) != "", "Beast Tide stamps defense_quest_tag")
	assert_false(bool(_EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, -1).active), "current_abs_season < 0 never treats timed tide as permanent")
	assert_false(bool(_EvergreenWorldCycles.beast_tide_modifiers_for_region(db, bt_reg, int(bt_mod.expires_season)).active), "expired Beast Tide is strictly inactive")

	# 3. Second Grand Gathering is a Sect Tournament with open challenge window -> player opts in & wins nonlethally!
	var trn_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, ga_year)
	_EvergreenWorldCycles.tick_season(db, gd, trn_year, 0, seed_s)
	var trn_abs: int = MapChange.abs_season(trn_year, 0, gd)
	var check_far: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_true(str(check_far.incumbent_id) != "", "tournament announces incumbent champion")
	player.location_id = str(check_far.place_id)
	# Hostile standing in "standing" table blocks tournament entry
	var host_sid: String = str(check_far.host_sect_id)
	db.put(SectMembers.TABLE, {"id": "%s:%s" % [host_sid, player.id], "sect": host_sid, "person": player.id, "standing": -40.0, "contribution": 0})
	var check_hostile: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_false(bool(check_hostile.ok), "hostile standing in standing table blocks tournament entry")
	assert_eq(str(check_hostile.reason), "hostile_to_host_sect")
	db.put(SectMembers.TABLE, {"id": "%s:%s" % [host_sid, player.id], "sect": host_sid, "person": player.id, "standing": 10.0, "contribution": 0})

	var check_here: Dictionary = _EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs)
	assert_true(bool(check_here.ok), "eligible player at host venue can enter tournament: %s" % str(check_here))
	# Missing/invalid fight_result is rejected WITHOUT closing the tournament window
	var bad_res: Dictionary = _EvergreenWorldCycles.resolve_player_tournament_challenge(db, gd, player, trn_year, 1, null)
	assert_false(bool(bad_res.ok), "null fight_result rejected (no power lottery fallback)")
	assert_true(bool(_EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs).ok), "window remains open after invalid input")
	# Native FightCore result dict ({win: true}) settles cleanly and awards durable renown + host standing
	var res_win: Dictionary = _EvergreenWorldCycles.resolve_player_tournament_challenge(
		db, gd, player, trn_year, 1, {"win": true}
	)
	assert_true(bool(res_win.ok) and bool(res_win.player_won), "player wins optional tournament challenge via {win: true}")
	assert_true(bool(res_win.nonlethal), "tournament challenge is strictly nonlethal")
	assert_true(int(player.interaction_flags.get("tournament_renown", 0)) >= 35, "durable tournament renown recorded on player")
	assert_true(bool(player.player_milestones.get("evergreen_tournament_champion", false)), "champion milestone recorded on player")
	assert_true(bool(db.get_record("people", str(check_here.incumbent_id)).get("alive", false)), "incumbent survives nonlethal challenge")
	assert_false(bool(_EvergreenWorldCycles.can_enter_tournament(db, player, trn_abs + 1).ok), "settled tournament cannot be re-entered")

	# 4. Autonomous fallback settlement when player does NOT intervene.
	var ga2_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, trn_year)
	for s_i in 4:
		_EvergreenWorldCycles.tick_season(db, gd, ga2_year, s_i, seed_s)
	var trn2_year: int = _EvergreenWorldCycles.next_cycle_year(seed_s, _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, ga2_year)
	_EvergreenWorldCycles.tick_season(db, gd, trn2_year, 0, seed_s)
	assert_true(str(_EvergreenWorldCycles.can_enter_tournament(db, player, MapChange.abs_season(trn2_year, 0, gd)).incumbent_id) != "", "second tournament opens challenge window")
	var settled_ids: Array = _EvergreenWorldCycles.tick_season(db, gd, trn2_year + 1, 0, seed_s)
	assert_true(settled_ids.any(func(eid): return str(db.get_record("events", str(eid)).get("type", "")) == "evergreen_sect_tournament_settled"), "autonomous settlement fires cleanly when window expires")


func test_distinct_market_place_profiles_and_rank_scaled_stipend_config() -> void:
	var gd := game_data()
	var sess: Dictionary = gd.session()
	var by_kind: Dictionary = Dictionary(Dictionary(sess.get("market", {})).get("by_place_kind", {}))
	var kinds := ["village", "town", "sect_hall", "minor_seat", "market", "city", "great_seat"]
	var serialized := {}
	for k in kinds:
		assert_true(by_kind.has(k), "market profile exists for %s" % k)
		var sig: String = JSON.stringify(by_kind[k], "", true, true)
		assert_false(serialized.has(sig), "place_kind '%s' has a distinct profile (duplicates '%s')" % [k, str(serialized.get(sig, ""))])
		serialized[sig] = k
	assert_true(float(by_kind["sect_hall"].diagram_manual_chance) > float(by_kind["town"].diagram_manual_chance), "sect_hall leans diagrams")
	assert_true(int(by_kind["sect_hall"].talismans) > int(by_kind["town"].talismans) and int(by_kind["sect_hall"].cong_phap) > int(by_kind["town"].cong_phap), "sect_hall leans talismans & manuals")
	assert_true(float(by_kind["minor_seat"].storage_chance) > float(by_kind["sect_hall"].storage_chance), "minor_seat leans storage")
	assert_true(int(by_kind["minor_seat"].pills) > int(by_kind["sect_hall"].pills), "minor_seat leans pills")
	assert_true(float(by_kind["city"].artifact_blueprint_chance) > float(by_kind["market"].artifact_blueprint_chance), "city leans blueprints")
	assert_true(float(by_kind["city"].beast_egg_chance) > float(by_kind["market"].beast_egg_chance), "city leans beast eggs")
	assert_true(int(by_kind["market"].pills) > int(by_kind["city"].pills), "market leans consumables")

	var sect_cfg: Dictionary = Dictionary(sess.get("sect", {}))
	var rank_mult: Dictionary = Dictionary(sect_cfg.get("stipend_rank_mult", {}))
	var rank_contrib: Dictionary = Dictionary(sect_cfg.get("stipend_contribution_per_year_by_rank", {}))
	assert_near(float(rank_mult.get("ngoai_mon", 0.0)), 1.0, 0.001, "ngoai_mon rank_mult preserves backwards-compatible 1.0x default")
	assert_true(float(rank_mult.get("truong_lao", 0.0)) > float(rank_mult.get("noi_mon", 0.0)), "higher sect ranks scale stipend")
	assert_true(int(rank_contrib.get("truong_lao", 0)) > int(rank_contrib.get("ngoai_mon", 0)), "rank-scaled annual contribution configured")


func test_r2_data_driven_tuning_knobs_and_sects_treasury_sync() -> void:
	var gd := game_data()
	# 1. sects_members.json treasury_catalog matches sect_economy.gd (0.85 / 0.95)
	var sm_cfg: Dictionary = gd.file("sects_members")
	var tcat: Dictionary = Dictionary(Dictionary(sm_cfg.get("economy", {})).get("treasury_catalog", {}))
	assert_near(float(tcat.get("stone_share", 0.0)), 0.85, 1e-6, "sects_members.json stone_share synced to 0.85")
	assert_near(float(tcat.get("raw_stone_share", 0.0)), 0.95, 1e-6, "sects_members.json raw_stone_share synced to 0.95")

	# 2. session_actions.json discovery, families, and events tuning knobs
	var sess: Dictionary = gd.session()
	var dcfg: Dictionary = Dictionary(sess.get("discovery", {}))
	assert_eq(int(dcfg.get("corroborate_lt_cost", -1)), 5, "discovery.corroborate_lt_cost == 5")
	assert_eq(int(dcfg.get("corroborate_friendly_threshold", -1)), 30, "discovery.corroborate_friendly_threshold == 30")
	assert_eq(int(dcfg.get("corroborate_hostile_threshold", 0)), -30, "discovery.corroborate_hostile_threshold == -30")
	assert_near(float(dcfg.get("debunk_coverage_threshold", 0.0)), 0.85, 1e-6, "discovery.debunk_coverage_threshold == 0.85")
	assert_near(float(dcfg.get("min_coverage_per_search", 0.0)), 0.40, 1e-6, "discovery.min_coverage_per_search == 0.40")
	assert_near(float(dcfg.get("max_coverage_per_search", 0.0)), 0.54, 1e-6, "discovery.max_coverage_per_search == 0.54")
	var fcfg: Dictionary = Dictionary(sess.get("families", {}))
	assert_near(float(fcfg.get("player_child_min_age_gap", 0.0)), 12.0, 1e-6, "families.player_child_min_age_gap == 12.0")
	assert_near(Families.player_child_min_age_gap(gd), 12.0, 1e-6, "Families.player_child_min_age_gap reads 12.0")
	var ecfg: Dictionary = Dictionary(sess.get("events", {}))
	assert_near(float(ecfg.get("realm_matched_pulse_weight_mult", 0.0)), 3.0, 1e-6, "events.realm_matched_pulse_weight_mult == 3.0")

	# 3. dao_do_side_trees.json subtree respec concave curve coefficients match DaoDoTree defaults
	var st_cfg: Dictionary = gd.file(SideTree.DATA_FILE)
	assert_near(float(st_cfg.get("respec_subtree_log_scale", 0.0)), 3.6, 1e-6, "respec_subtree_log_scale == 3.6")
	assert_near(float(st_cfg.get("respec_subtree_log_div", 0.0)), 4.0, 1e-6, "respec_subtree_log_div == 4.0")
	assert_near(float(st_cfg.get("respec_subtree_linear_tail", 0.0)), 0.05, 1e-6, "respec_subtree_linear_tail == 0.05")
	assert_eq(int(st_cfg.get("respec_subtree_pill_knee", 0)), 12, "respec_subtree_pill_knee == 12")
	assert_near(float(st_cfg.get("respec_subtree_pill_log_div", 0.0)), 6.0, 1e-6, "respec_subtree_pill_log_div == 6.0")
	var dummy_c := Character.new()
	dummy_c.realm_index = 1
	assert_eq(
		DaoDoTree.subtree_respec_cost_lt(dummy_c, 25, gd),
		DaoDoTree.subtree_respec_cost_lt(dummy_c, 25, null),
		"subtree_respec_cost_lt with gd matches default formula identically"
	)
	assert_eq(
		DaoDoTree.subtree_respec_pill_cost(25, gd),
		DaoDoTree.subtree_respec_pill_cost(25, null),
		"subtree_respec_pill_cost with gd matches default formula identically"
	)
