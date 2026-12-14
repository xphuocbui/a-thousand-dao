extends DaoTestSuite
## Wave 1 Lane W1-E verification: Living World — Evergreen Cycles payoffs, Discovery local probabilistic
## corroboration & Set Rumor Tracking, NPC Trait Vitality & War Memory, `tong_chu` Sovereign Steering,
## Giang Ho Social Core, Loan Exploit Fix, Story Re-Hooking, Ancient Ruin Loot & Beast Core-Feeding.

const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")
const _QuestGenerator := preload("res://src/gameplay/quests/quest_generator.gd")
const _QuestService := preload("res://src/gameplay/quests/quest_service.gd")
const _WorldTickerDemographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")


func _make_minimal_world(seed_s: String = "w1e_test") -> Dictionary:
	var gd := game_data()
	var db := WorldDB.new()
	var r1: String = db.add("regions", {"name": "Bắc Châu", "continent_id": 1, "holder": "", "places": []})
	var r2: String = db.add("regions", {"name": "Nam Châu", "continent_id": 2, "holder": "", "places": []})
	var p1: String = db.add(
		"places",
		{
			"name": "Thanh Vân Thành",
			"type": "thanh",
			"kind": "city",
			"region_id": r1,
			"holder": "",
			"bounties": true,
			"market": true,
			"tile": [10, 10],
			"links": [],
			"density": 1.2,
			"danger": 1,
		}
	)
	var p2: String = db.add(
		"places",
		{
			"name": "Nam Hải Phường Thị",
			"type": "phuong_thi",
			"kind": "black_market",
			"region_id": r2,
			"holder": "",
			"bounties": true,
			"market": true,
			"tile": [25, 25],
			"links": [],
			"density": 1.1,
			"danger": 2,
		}
	)
	var reg1: Dictionary = db.get_record("regions", r1)
	reg1["places"] = [p1]
	db.put("regions", reg1)
	var reg2: Dictionary = db.get_record("regions", r2)
	reg2["places"] = [p2]
	db.put("regions", reg2)

	var s_host: String = db.add(
		"sects",
		{
			"name": "Phượng Minh Tông",
			"kind": "great",
			"status": "active",
			"region_id": r1,
			"hq_place_id": p1,
			"treasury": 5000.0,
			"members": [],
			"wars": [],
			"relation": {},
			"attitude": {},
			"grudge": {},
			"truce": {},
			"dials": {"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 3, "recruitment": 2},
			"levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2},
			"s0": 100.0,
			"state": "steady",
		}
	)
	var s_vassal: String = db.add(
		"sects",
		{
			"name": "Hàn Sơn Phái",
			"kind": "minor",
			"status": "active",
			"region_id": r1,
			"hq_place_id": p1,
			"lord_id": s_host,
			"loyalty": 30.0,
			"loyalty_state": "restless",
			"treasury": 800.0,
			"members": [],
		}
	)
	reg1["holder"] = s_host
	db.put("regions", reg1)
	var pl1: Dictionary = db.get_record("places", p1)
	pl1["holder"] = s_host
	db.put("places", pl1)

	var p_char := Character.new()
	p_char.id = "p_player"
	p_char.name = "Lý Thanh"
	p_char.realm_index = 2
	p_char.stage = 1
	p_char.age = 32.0
	p_char.location_id = p1
	p_char.home_id = p1
	p_char.sect_id = s_host
	p_char.sect_rank = "noi_mon"
	p_char.linh_thach = 1500
	p_char.thien_phu["ngo_tinh"] = 65
	var p_dict: Dictionary = p_char.to_dict()
	p_dict["id"] = p_char.id
	p_dict["is_player"] = true
	p_dict["alive"] = true
	db.put("people", p_dict)

	var inc_id: String = db.add(
		"people",
		{
			"name": "Trần Hạo",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 2,
			"stage": 2,
			"age": 48.0,
			"power": 300.0,
			"sect_id": s_host,
			"sect_rank": "truong_lao",
			"location_id": p1,
			"attitude": 40,
			"linh_thach": 600.0,
			"thien_phu": {"khi_van": 55, "ngo_tinh": 50},
		}
	)
	var host_rec: Dictionary = db.get_record("sects", s_host)
	host_rec["leader_id"] = inc_id
	host_rec["members"] = [inc_id, p_char.id]
	db.put("sects", host_rec)
	db.put("world", {"id": "w_meta", "ledger": {}, "seed": seed_s})
	db.put("world", {"id": SectPolitics.WARS, "next": 1, "wars": []})

	return {
		"gd": gd,
		"db": db,
		"player": p_char,
		"r1": r1,
		"r2": r2,
		"p1": p1,
		"p2": p2,
		"s_host": s_host,
		"s_vassal": s_vassal,
		"inc_id": inc_id,
	}


func test_evergreen_beast_tide_sign_fix_defense_bounty_and_tournament_payoffs() -> void:
	var w: Dictionary = _make_minimal_world("w1e_evergreen_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var r1: String = w.r1
	var p1: String = w.p1
	var s_host: String = w.s_host
	var s_vassal: String = w.s_vassal

	# 1. Beast Tide loyalty shock applies real penalty despite `-4.0` in world_generation.json.
	var loy_before: float = float(db.get_record("sects", s_vassal).get("loyalty", 30.0))
	var bt_year: int = _EvergreenWorldCycles.next_cycle_year("w1e_evergreen_01", _EvergreenWorldCycles.CYCLE_BEAST_TIDE, 1250)
	_EvergreenWorldCycles.tick_season(db, gd, bt_year, 0, "w1e_evergreen_01")
	var loy_after: float = float(db.get_record("sects", s_vassal).get("loyalty", 30.0))
	assert_near(loy_after, loy_before - 4.0, 0.01, "Beast Tide applies abs(-4.0) = 4.0 vassal loyalty penalty")

	# 2. Active evergreen_defense_quest_region_<rid> spawns timed Beast Tide Defense Bounty via QuestGenerator.
	var bt_abs: int = MapChange.abs_season(bt_year, 0, gd)
	var gen := _QuestGenerator.new(gd, db)
	var sheet := StatSheet.build(player, gd, db, null)
	var offer: Dictionary = gen.generate_offer(player, sheet, "board", "", p1, 42, bt_abs, 0)
	assert_true(bool(offer.get("ok", false)), "board offer generated during active Beast Tide: %s" % str(offer))
	var q: Dictionary = Dictionary(offer.get("quest", {}))
	assert_true(bool(q.get("evergreen_defense_quest", false)), "generated board quest is Beast Tide Defense Bounty")
	assert_eq(str(q.get("crisis_region_id", "")), r1, "defense bounty targets stricken region")

	# Completing defense bounty trims crisis expires_season and grants bonus sect standing + contribution.
	var old_exp: int = int(Dictionary(db.get_record("regions", r1).get("crisis_pressure", {})).get("expires_season", -1))
	var qsvc := _QuestService.new(gd, db)
	q["player_id"] = player.id
	q["state"] = "active"
	qsvc.put_quest(q)
	var sm := SectMembers.new(gd, db)
	var cp_before: int = sm.contribution(s_host, player.id)
	var end_res: Dictionary = qsvc._end_quest(player, q, "completed", bt_year, bt_abs, {})
	assert_true(bool(end_res.get("ok", false)), "defense bounty completes cleanly")
	var new_exp: int = int(Dictionary(db.get_record("regions", r1).get("crisis_pressure", {})).get("expires_season", -1))
	assert_eq(new_exp, old_exp - 1, "completing Beast Tide Defense Bounty trims crisis duration by 1 season")
	assert_eq(sm.contribution(s_host, player.id), cp_before + 35, "defense bounty grants +35 sect contribution")

	# 3. Tournament champion resolution pays tangible standing, contribution, conserved LT, relic, reputation & readable summary.
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()
	var trn_year: int = _EvergreenWorldCycles.next_cycle_year("w1e_evergreen_01", _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, 1250)
	# First grand gathering is auction; second is tournament.
	for s_i in 4:
		_EvergreenWorldCycles.tick_season(db, gd, trn_year, s_i, "w1e_evergreen_01")
	var trn2_year: int = _EvergreenWorldCycles.next_cycle_year("w1e_evergreen_01", _EvergreenWorldCycles.CYCLE_GRAND_GATHERING, trn_year)
	_EvergreenWorldCycles.tick_season(db, gd, trn2_year, 0, "w1e_evergreen_01")
	var lt_before: int = player.linh_thach
	var trn_res: Dictionary = _EvergreenWorldCycles.resolve_player_tournament_challenge(db, gd, player, trn2_year, 1, {"win": true})
	assert_true(bool(trn_res.get("ok", false)) and bool(trn_res.get("player_won", false)), "tournament win settled")
	assert_true(int(trn_res.get("host_contrib_gained", 0)) >= 80, "tournament win pays sect contribution")
	assert_true(int(trn_res.get("prize_lt_gained", 0)) > 0, "tournament win pays conserved treasury prize purse")
	assert_eq(player.linh_thach, lt_before + int(trn_res.prize_lt_gained), "player purse increased by exact prize")
	assert_true(str(trn_res.get("prize_relic_id", "")) != "", "tournament win grants commemorative champion relic")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "tournament prize strictly conserves MoneyLedger")
	var champ_sum: Dictionary = _EvergreenWorldCycles.tournament_champion_summary(db, player.id)
	assert_true(bool(champ_sum.is_champion), "tournament_champion_summary exposes champion flag")
	assert_eq(int(champ_sum.wins), 1, "tournament_champion_summary tracks win count")
	assert_true(int(champ_sum.renown) >= 35, "tournament_champion_summary exposes renown")
	assert_true(float(db.get_record("people", player.id).get("reputation", 0.0)) >= 35.0, "reputation increased on people record")


func test_discovery_corroborate_locality_probabilistic_certainty_and_set_rumors() -> void:
	var w: Dictionary = _make_minimal_world("w1e_disc_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var r1: String = w.r1
	var r2: String = w.r2
	var p1: String = w.p1
	var p2: String = w.p2

	# Register hidden slot in region r2; player is in p1 (region r1).
	db.put("world", {"id": "w_meta", "ledger": {"slot_r2": {"family": "slot", "kind": "ruin", "place_id": p2}}})
	var mk := MapKnowledge.new()
	mk.clues = [{"id": "clue_r2", "slot": "slot_r2", "kind": "rumour", "region": r2, "quality": 0.6, "false": false}]

	# 1. Cross-continent contact standing at player's starting town (p1 in r1) MUST be rejected for a clue in r2!
	var res_far: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2", w.inc_id, mk, {"gd": gd})
	assert_false(bool(res_far.ok), "cross-continent starting-town witness rejected")
	assert_eq(str(res_far.reason), "contact_not_local")

	# 2. Local witnesses in r2: single non-pinned witness is probabilistic (62-85%) and spends 0.15 season.
	var w1_id: String = db.add("people", {"name": "Lưu Địa", "alive": true, "is_beast": false, "is_player": false, "location_id": p2, "attitude": 10, "linh_thach": 100.0})
	var w2_id: String = db.add("people", {"name": "Chu Sơn", "alive": true, "is_beast": false, "is_player": false, "location_id": p2, "attitude": 35, "linh_thach": 100.0})
	var acc: Dictionary = Discovery.corroborate_accuracy(db, player, db.get_record("people", w1_id), gd.session().get("discovery", {}))
	assert_true(float(acc.p_acc) >= 0.62 and float(acc.p_acc) <= 0.85, "single-witness accuracy in [0.62, 0.85]")
	assert_false(bool(acc.is_certain_tie), "unpinned witness is not certain tie")

	# Force a bad roll (0.99 >= p_acc) on witness #1 -> wrong tentative read, spends 0.15 season.
	player.season_time_used = 0.0
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()
	var c1: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2", w1_id, mk, {"gd": gd, "roll_override": 0.99})
	assert_true(bool(c1.ok), "first local witness succeeded")
	assert_false(bool(c1.certain), "single non-pinned witness is NOT certain")
	assert_eq(str(c1.verdict), "contradicted", "wrong probabilistic roll reports contradicted tentatively")
	assert_near(float(c1.season_cost), 0.15, 1e-6, "corroboration costs 0.15 season")
	assert_near(player.season_time_used, 0.15, 1e-6, "season_time_used incremented by 0.15")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "corroboration fee conserves MoneyLedger")

	# Second distinct local witness overrides tentative error to 100% ground truth!
	var c2: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2", w2_id, mk, {"gd": gd, "roll_override": 0.99})
	assert_true(bool(c2.ok) and bool(c2.certain), "2nd distinct local witness achieves 100% certainty")
	assert_eq(str(c2.verdict), "verified", "2nd witness restores exact ground truth")
	assert_false(bool(c2.debunked), "true clue is un-debunked by certain verification")

	# Pinned ket_nghia local witness reaches 100% certainty in 1 check!
	mk.clues.append({"id": "clue_r2_pin", "slot": "slot_r2", "kind": "rumour", "region": r2, "quality": 0.6, "false": true})
	var pin_w: String = db.add("people", {"name": "Huynh Đệ", "alive": true, "is_beast": false, "is_player": false, "location_id": p2, "attitude": 60, "linh_thach": 100.0})
	Ties.add_pinned(gd, db, player.id, pin_w, "ket_nghia", 0)
	var c_pin: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2_pin", pin_w, mk, {"gd": gd, "roll_override": 0.99})
	assert_true(bool(c_pin.ok) and bool(c_pin.certain), "1 pinned ket_nghia witness achieves 100% certainty")
	assert_eq(str(c_pin.verdict), "contradicted", "pinned witness reports ground truth even on high roll")

	# 3. Set Rumor Tracking: requires >= 1 held piece, points to holder region / auction / Hắc Thị (no GPS teleport).
	var sets_arr: Array = Array(gd.file("items_sets").get("sets", []))
	assert_false(sets_arr.is_empty(), "items_sets loaded")
	var sample_set: Dictionary = sets_arr[0] as Dictionary
	var sid: String = str(sample_set.id)
	var pieces: Array = Array(sample_set.pieces)
	assert_true(pieces.size() >= 2, "sample set has >= 2 pieces")
	var no_piece: Dictionary = Discovery.inquire_set_rumor(gd, db, player, sid, mk)
	assert_false(bool(no_piece.ok), "set rumor rejected when player holds 0 pieces")
	assert_eq(str(no_piece.reason), "no_set_piece_held")

	# Give player piece 0 and place piece 1 on an NPC in r2.
	db.add("items", {"kind": "artifact", "name": str(pieces[0]), "named_id": str(pieces[0]), "owner_id": player.id})
	db.add("items", {"kind": "artifact", "name": str(pieces[1]), "named_id": str(pieces[1]), "owner_id": w1_id})
	var held_sets: Array = Discovery.player_held_sets(gd, db, player.id)
	assert_eq(held_sets.size(), 1, "player_held_sets detects incomplete held set")
	ledger.open_season()
	var rum: Dictionary = Discovery.inquire_set_rumor(gd, db, player, sid, mk)
	assert_true(bool(rum.ok), "set rumor inquiry succeeded: %s" % str(rum))
	assert_eq(str(rum.lead_kind), "holder_region", "traces living holder to their region")
	assert_eq(str(rum.region_id), r2, "points to holder's region r2 (no GPS teleport)")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "set rumor fee conserves MoneyLedger")


func test_npc_trait_vitality_seed_permanence_grieving_guard_and_world_sources() -> void:
	var w: Dictionary = _make_minimal_world("w1e_traits_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# 1. Authored seed traits get expires == -1 (permanent) and survive fade() 200 seasons later.
	var sage: Dictionary = db.get_record("people", w.inc_id)
	NpcTraits.grant_authored(gd, sage, ["Renowned", "Scarred"], 0)
	var gained: Array = Array(Dictionary(sage.get("npc_traits", {})).get("gained", []))
	assert_eq(gained.size(), 2, "authored gained traits granted")
	assert_eq(int((gained[0] as Dictionary).get("expires", 0)), -1, "authored seed trait is permanent (expires = -1)")
	NpcTraits.fade(sage, 200, gd, db)
	assert_eq(Array(Dictionary(sage.get("npc_traits", {})).get("gained", [])).size(), 2, "authored seed traits survive 200 seasons")

	# 2. `grieving` does NOT evict live non-grieving notable traits, falling back to coping trait instead.
	var npc_v: Dictionary = {"id": "p_notable", "alive": true, "npc_traits": {"personality": [], "gained": [], "coping": {}}}
	NpcTraits.grant(gd, npc_v, "renowned", 10)
	NpcTraits.grant(gd, npc_v, "scarred", 10)
	var gr_res: String = NpcTraits.grant(gd, npc_v, "grieving", 12)
	var ids_after: Array = Array(npc_v.npc_traits.gained).map(func(e): return str(e.id))
	assert_true(ids_after.has("renowned") and ids_after.has("scarred"), "grieving never evicts live notable traits")
	assert_false(ids_after.has("grieving"), "grieving skipped eviction")
	assert_eq(gr_res, "coping_fallback", "grieving fell back to coping trait")

	# 3. Duel death gives victim's close tie `grudge` targeted at the killer.
	var killer_id: String = db.add("people", {"name": "Ác Kiếm", "alive": true, "is_beast": false, "is_player": false, "location_id": w.p1, "realm_index": 2, "linh_thach": 50.0})
	var victim_id: String = db.add("people", {"name": "Lâm Nhược", "alive": true, "is_beast": false, "is_player": false, "location_id": w.p1, "realm_index": 1, "linh_thach": 50.0})
	var friend_id: String = db.add("people", {"name": "Lâm Hữu", "alive": true, "is_beast": false, "is_player": false, "location_id": w.p1, "realm_index": 1, "linh_thach": 50.0})
	var tie_r: Dictionary = Ties.add_pinned(gd, db, victim_id, friend_id, "ket_nghia", 0, true)
	assert_true(bool(tie_r.ok), "ket_nghia tie created")
	var demo := _WorldTickerDemographics.new(gd, db, null)
	demo.npc_death(db.get_record("people", victim_id), 1205, 0, "Tử trận", "duel", killer_id, "tick_duel_kill", {"a": killer_id, "b": victim_id, "place": w.p1})
	var f_rec: Dictionary = db.get_record("people", friend_id)
	var f_gained: Array = Array(Dictionary(f_rec.get("npc_traits", {})).get("gained", []))
	var has_grudge_at_killer: bool = f_gained.any(func(e): return str(e.get("id", "")) == "grudge" and str(e.get("target", "")) == killer_id)
	assert_true(has_grudge_at_killer, "duel death grants victim's close tie `grudge` targeted at killer")

	# 4. War casualties give surviving combatants `scarred`.
	var combatants: Array = []
	for i in 5:
		var cid: String = db.add("people", {"name": "Đệ Tử %d" % i, "alive": true, "is_beast": false, "is_player": false, "sect_id": w.s_host, "location_id": w.p1, "realm_index": 0, "linh_thach": 20.0})
		combatants.append(db.get_record("people", cid))
	var money := MoneyLedger.new(db, w.player)
	SectPolitics._war_losses(gd, db, money, db.get_record("sects", w.s_host), 0.25, 1205, 1, combatants)
	var any_scarred: bool = false
	for rec in combatants:
		var cur: Dictionary = db.get_record("people", str(rec.id))
		if bool(cur.get("alive", false)):
			var cg: Array = Array(Dictionary(cur.get("npc_traits", {})).get("gained", []))
			if cg.any(func(e): return str(e.get("id", "")) == "scarred"):
				any_scarred = true
	assert_true(any_scarred, "war casualties grant surviving combatants `scarred`")


func test_war_memory_escalation_and_tong_chu_sovereign_steering() -> void:
	var w: Dictionary = _make_minimal_world("w1e_pol_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var s_host: String = w.s_host

	# 1. `tong_chu` rank_stone_mult is 1.0 (not 1.5!).
	player.sect_rank = "tong_chu"
	var costs: Dictionary = SectPolitics.diplomacy_costs(gd, SectPolitics.DIPLOMACY_ACTION_TRUCE, player)
	assert_near(float(costs.rank_stone_mult), 1.0, 1e-6, "tong_chu rank_stone_mult fixed to 1.0")

	# 2. Sovereign Wonder / SectWorks Priority Pin (head-only).
	player.sect_rank = "noi_mon"
	var pin_denied: Dictionary = SectPolitics.pin_sovereign_priority(gd, db, player, "wonder", "gp_1")
	assert_false(bool(pin_denied.ok), "non-head cannot pin sovereign priority")
	assert_eq(str(pin_denied.reason), "requires_tong_chu")

	player.sect_rank = "tong_chu"
	var pin_ok: Dictionary = SectPolitics.pin_sovereign_priority(gd, db, player, "wonder", "gp_great_spire", 1205, 0)
	assert_true(bool(pin_ok.ok), "tong_chu pins Wonder priority")
	assert_eq(str(SectPolitics.get_sovereign_priority(db, s_host).pinned_wonder_id), "gp_great_spire")
	var pin_work: Dictionary = SectPolitics.pin_sovereign_priority(gd, db, player, "work", "military", 1205, 1)
	assert_true(bool(pin_work.ok), "tong_chu pins SectWorks priority")
	assert_eq(str(SectPolitics.get_sovereign_priority(db, s_host).pinned_work_key), "military")

	# 3. Conserved Treasury Co-Pay (<= 1/year, >= 25% solvency floor, 0 MoneyLedger gap).
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()
	var cp_res: Dictionary = SectPolitics.execute_sovereign_treasury_copay(gd, db, player, "pool:%s" % s_host, 400, "test_lever", 20)
	assert_true(bool(cp_res.ok), "tong_chu treasury co-pay executes cleanly: %s" % str(cp_res))
	assert_eq(int(cp_res.copay_lt), 200, "treasury co-pays 50% (200 LT)")
	assert_eq(int(cp_res.player_lt), 200, "player pays remaining 50% (200 LT)")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "treasury co-pay strictly conserves MoneyLedger")
	# Cooldown blocks second co-pay within 4 seasons (<= 1/year).
	var cp_cd: Dictionary = SectPolitics.execute_sovereign_treasury_copay(gd, db, player, "pool:%s" % s_host, 400, "test_lever", 22)
	assert_false(bool(cp_cd.ok), "second co-pay within same year blocked")
	assert_eq(str(cp_cd.reason), "copay_on_cooldown")
	# Solvency floor (>= 25% of baseline) blocks overdrawing a depleted treasury.
	var srec: Dictionary = db.get_record("sects", s_host)
	srec["treasury"] = 1000.0
	srec["treasury_baseline"] = 5000.0
	db.put("sects", srec)
	var q_floor: Dictionary = SectPolitics.sovereign_treasury_copay_quote(gd, db, player, 400, 30)
	assert_false(bool(q_floor.eligible), "treasury below 25% solvency floor cannot co-pay")
	assert_eq(str(q_floor.reason), "treasury_below_solvency_floor")

	# 4. Per-pair war memory (`war_count`, `truce_count`, `war_ordinal`, cold-peace drift).
	var s_rival: String = db.add(
		"sects",
		{
			"name": "Thính Vũ Môn",
			"kind": "great",
			"status": "active",
			"region_id": w.r2,
			"hq_place_id": w.p2,
			"treasury": 4000.0,
			"members": [],
			"wars": [],
			"relation": {s_host: "feud"},
			"attitude": {s_host: -60.0},
			"grudge": {s_host: -20.0},
			"truce": {},
			"dials": {"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 3, "recruitment": 2},
			"levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2},
			"s0": 100.0,
			"state": "steady",
		}
	)
	var sh_rec: Dictionary = db.get_record("sects", s_host)
	sh_rec.relation[s_rival] = "feud"
	sh_rec.attitude[s_rival] = -60.0
	db.put("sects", sh_rec)
	var wars_rec: Dictionary = db.get_record("world", SectPolitics.WARS)
	var war1: Dictionary = SectPolitics._open_war(wars_rec, sh_rec, db.get_record("sects", s_rival), {"kind": "site", "id": w.p2, "name": "Site", "threshold": 30}, 1210, 0)
	assert_eq(int(war1.war_ordinal), 1, "first war has ordinal 1")
	SectPolitics._conclude(gd, db, ledger, war1, sh_rec, db.get_record("sects", s_rival), "truce", 1211, 0)
	var mem1: Dictionary = SectPolitics.pair_war_memory(db, s_host, s_rival)
	assert_eq(int(mem1.war_count), 1, "pair_war_memory tracks war_count == 1")
	assert_eq(int(mem1.truce_count), 1, "pair_war_memory tracks truce_count == 1 after weariness truce")
	assert_true(float(sh_rec.attitude[s_rival]) > -60.0, "weariness truce drifts attitude toward cold peace")
	var war2: Dictionary = SectPolitics._open_war(wars_rec, sh_rec, db.get_record("sects", s_rival), {"kind": "vassal", "id": w.s_vassal, "name": "Vassal", "threshold": 48}, 1220, 0)
	assert_eq(int(war2.war_ordinal), 2, "second war between same pair has war_ordinal == 2")

	# 5. Thien Xu petition readiness exposes `outmatched` (`sk / so < 1.15`) warning flag.
	var s_keeper: String = db.add(
		"sects",
		{
			"name": "Thiên Xu Tông",
			"kind": "great",
			"doctrine": "compact_keeper",
			"status": "active",
			"region_id": w.r1,
			"hq_place_id": w.p1,
			"treasury": 5000.0,
			"members": [],
			"wars": [],
			"relation": {},
			"attitude": {},
			"grudge": {},
			"truce": {},
			"dials": {"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 2, "recruitment": 2},
			"levels": {"holdings": 1, "institutions": 1, "military": 1, "trade": 1},
			"s0": 50.0,
			"state": "steady",
		}
	)
	assert_true(s_keeper != "", "keeper created")
	var rd: Dictionary = SectPolitics.thien_xu_petition_readiness(gd, db, s_rival)
	assert_true(bool(rd.ok), "thien_xu_petition_readiness succeeds")
	assert_true(rd.has("outmatched") and rd.has("strength_ratio") and rd.has("warning_flag"), "exposes outmatched warning fields")


func test_jianghu_social_core_loan_fix_ruins_beast_cores_and_stories() -> void:
	var w: Dictionary = _make_minimal_world("w1e_social_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var p1: String = w.p1
	var p2: String = w.p2
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()

	# 1. `dao_lu` Co-Reside relocates spouse & activates +8% co-location tie_rows.
	var sp_id: String = db.add("people", {"name": "Tô Thanh", "alive": true, "is_beast": false, "is_player": false, "age": 28.0, "realm_index": 2, "location_id": p2, "home_id": p2, "attitude": 80, "linh_thach": 200.0})
	Ties.pin_dao_lu(gd, db, player.id, sp_id, 0, true)
	var co_res: Dictionary = Ties.co_reside_dao_lu(gd, db, player, sp_id, p1)
	assert_true(bool(co_res.ok) and bool(co_res.co_located), "dao_lu Co-Reside succeeds")
	assert_eq(str(db.get_record("people", sp_id).location_id), p1, "spouse relocated to player's abode")
	var p_rows: Array = Array(db.get_record("people", player.id).get("tie_rows", []))
	assert_true(p_rows.any(func(r): return str(r.get("source", "")) == "dao_lu" and is_equal_approx(float(r.get("value", 0.0)), 8.0)), "+8% dao_lu co-location aura active")

	# 2. `su_do` Breakthrough Protector mitigates backlash ONLY (0% breakthrough probability drift).
	var disc_id: String = db.add("people", {"name": "Tiểu Minh", "alive": true, "is_beast": false, "is_player": false, "age": 20.0, "realm_index": 1, "location_id": p1, "attitude": 70, "linh_thach": 50.0, "tu_vi": 100.0})
	Ties.set_master(gd, db, disc_id, player.id, 0)
	var prot: Dictionary = Ties.apply_protector_backlash_mitigation(db, player, 100.0, 20.0, disc_id)
	assert_true(bool(prot.active), "Breakthrough Protector active when co-located")
	assert_near(float(prot.breakthrough_chance_delta), 0.0, 1e-9, "Standing Ruling #3: 0% breakthrough probability drift")
	assert_near(float(prot.tu_vi_loss), 70.0, 0.01, "Protector mitigates tu_vi backlash by 30%")
	assert_near(float(prot.tam_ma_gain), 14.0, 0.01, "Protector mitigates tam_ma backlash by 30%")

	# 3. `Ties.dispatch_disciple_errand` conserves MoneyLedger and grants item + disciple tu_vi.
	ledger.open_season()
	var err_res: Dictionary = Ties.dispatch_disciple_errand(gd, db, player, disc_id, rng(7), 10)
	assert_true(bool(err_res.ok), "disciple errand succeeded: %s" % str(err_res))
	assert_true(str(err_res.reward_item_id) != "", "disciple returned with item")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "disciple errand conserves MoneyLedger")

	# 4. Traveling `companion` guard & `Ties.call_sworn_sibling_help`.
	var comp_id: String = db.add("people", {"name": "Hàn Kiếm", "alive": true, "is_beast": false, "is_player": false, "age": 30.0, "realm_index": 2, "location_id": p1, "attitude": 70, "linh_thach": 400.0})
	Ties.add_pinned(gd, db, player.id, comp_id, "companion", 0)
	Ties.add_pinned(gd, db, player.id, comp_id, "ket_nghia", 0)
	var cg: Dictionary = Ties.companion_travel_guard(db, player.id)
	assert_true(bool(cg.active) and float(cg.hazard_mult) < 1.0, "companion travel guard reduces travel ambush hazard")
	ledger.open_season()
	var help_res: Dictionary = Ties.call_sworn_sibling_help(gd, db, player, comp_id, rng(9), 10, {"roll_override": 0.01})
	assert_true(bool(help_res.ok) and bool(help_res.answered) and bool(help_res.favour_set), "sworn sibling answered help call and set favour")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "sworn sibling aid conserves MoneyLedger")

	# 5. Regional `feud` vendetta ambush respects proximity, cooldown, and Alarm Array protection.
	var foe_id: String = db.add("people", {"name": "Huyết Đao", "alive": true, "is_beast": false, "is_player": false, "age": 40.0, "realm_index": 2, "location_id": p1, "attitude": -90, "linh_thach": 100.0})
	Ties.set_feud(gd, db, foe_id, player.id, 0, {"cause": {"kind": "test"}})
	var pl1_rec: Dictionary = db.get_record("places", p1)
	pl1_rec["qi"] = {"layer1": {"canh_gioi_tran": {"active": true, "level": 1}}}
	db.put("places", pl1_rec)
	var amb: Dictionary = Ties.evaluate_feud_vendetta_ambush(gd, db, player, p1, rng(3), 10, {"roll_override": 0.01})
	assert_true(bool(amb.triggered), "regional feud vendetta triggers")
	assert_true(bool(amb.alarm_protected) and bool(amb.detected_early), "Alarm Array grants early ambush detection")
	var amb_cd: Dictionary = Ties.evaluate_feud_vendetta_ambush(gd, db, player, p1, rng(3), 12, {"roll_override": 0.01})
	assert_false(bool(amb_cd.triggered), "feud vendetta respects 8-season cooldown")

	# 6. Ancient `_npc_ruin` populates `ruin_cache` & `scavenge_ruin` yields aged herbs + Jade Slip once.
	var ruin_pl: String = db.add(
		"places",
		{
			"name": "Phế động phủ của Cổ Tu",
			"type": "dong_phu",
			"kind": "abode",
			"region_id": w.r1,
			"npc_ruin": true,
			"ruin_season": 0,
			"ruin_cache": CaveAbode._build_npc_ruin_cache(gd, {"id": "p_old", "name": "Cổ Tu", "realm_index": 2}, 2, {"shares": {"moc": 0.8}}, 0),
		}
	)
	var tv_before: float = player.tu_vi
	var scav: Dictionary = CaveAbode.scavenge_ruin(gd, db, player, ruin_pl, 40, rng(11))
	assert_true(bool(scav.ok), "scavenge_ruin succeeds")
	assert_true(Array(scav.items_found).size() >= 2, "ruin yields aged herbs + relic material")
	assert_true(player.tu_vi > tv_before, "Kết Đan+ ruin Jade Slip grants tu_vi")
	var scav2: Dictionary = CaveAbode.scavenge_ruin(gd, db, player, ruin_pl, 44, rng(11))
	assert_false(bool(scav2.ok) and str(scav2.reason) != "already_scavenged", "ruin cannot be scavenged twice")

	# 7. Beast core feeding credits prepaid seasons + loyalty and skips cash deduction on player_season.
	var b_id: String = db.add(
		"people",
		{
			"name": "Hỏa Hồ",
			"is_beast": true,
			"alive": true,
			"owner_id": player.id,
			"realm_index": 1,
			"stage": 0,
			"age": 12.0,
			"loyalty": 50,
			"linh_can": {"elements": {"hoa": 80}},
			"beast_family": "fox",
		}
	)
	player.beasts.append(b_id)
	var core_id: String = db.add(
		"items",
		{
			"kind": "material",
			"template": "yeu_dan_kim",
			"name": "Yêu Đan",
			"qty": 2,
			"value": 30,
			"owner_id": player.id,
		}
	)
	var bk := BeastKeeper.new(gd, db)
	var f_res: Dictionary = bk.feed_beast_core(player, b_id, core_id, 1)
	assert_true(bool(f_res.ok), "feed_beast_core succeeded: %s" % str(f_res))
	assert_true(int(f_res.seasons_credited) >= 1, "monster core credited prepaid feed seasons")
	assert_eq(int(f_res.loyalty), 55, "monster core feeding granted +5 loyalty")
	var lt_pre_season: int = player.linh_thach
	bk.player_season(player, StatSheet.build(player, gd, db, null))
	assert_eq(player.linh_thach, lt_pre_season, "prepaid beast skipped seasonal Spirit Stone deduction")

	# 8. Loan exploit fix: cap concurrent active loans at 2, block same-lender stacking, and require min hold before early-repay attitude gain.
	var s := TestFixtures.cached_session(5511, {"mode": "roll", "name": "Hàn Minh", "gender": "male", "origin": "tan_tu"}, TestFixtures.small_game_data(false))
	s.pending_event = {}
	s.player.linh_thach = 2000
	s.sync_player()
	var lenders: Array = []
	for i in 3:
		var lid: String = s.db.add(
			"people",
			{
				"name": "Phú Hào %d" % i,
				"alive": true,
				"is_beast": false,
				"is_player": false,
				"realm_index": 1,
				"location_id": s.player.location_id,
				"attitude": 75,
				"met_player": true,
				"linh_thach": 800.0,
			}
		)
		lenders.append(lid)
	var l1: Dictionary = s.interact(str(lenders[0]), "help", {"sub": "loan", "amount": 100})
	assert_true(bool(l1.ok) and bool(l1.accepted), "1st loan accepted")
	var l1_dup: Dictionary = s.interact(str(lenders[0]), "help", {"sub": "loan", "amount": 50})
	assert_false(bool(l1_dup.get("accepted", false)), "duplicate loan from same lender blocked")
	var l2: Dictionary = s.interact(str(lenders[1]), "help", {"sub": "loan", "amount": 100})
	assert_true(bool(l2.ok) and bool(l2.accepted), "2nd concurrent loan accepted")
	var l3: Dictionary = s.interact(str(lenders[2]), "help", {"sub": "loan", "amount": 100})
	assert_false(bool(l3.get("accepted", false)), "3rd concurrent loan blocked by active_loan_cap")
	assert_eq(str(l3.get("reason", "")), "active_loan_cap")
	# Same-season borrow + immediate repay yields 0 attitude gain (closes attitude-farm exploit).
	var att_pre_same: int = int(s.db.get_record("people", str(lenders[0])).get("attitude", 0))
	var rep_same: Dictionary = s.interact(str(lenders[0]), "repay")
	assert_true(bool(rep_same.ok) and bool(rep_same.accepted), "same-season repay accepted")
	assert_eq(int(s.db.get_record("people", str(lenders[0])).get("attitude", 0)), att_pre_same, "same-season repay grants 0 attitude")
	s.shutdown()

	# 9. Re-hooked stories in events_stories.json cover secondary hooks cleanly.
	var stories: Array = Array(gd.file("events_stories").get("stories", []))
	var sec_count: int = 0
	for raw_st in stories:
		if raw_st is Dictionary:
			var sec_v: Variant = Dictionary((raw_st as Dictionary).get("start", {})).get("secondary_hooks", null)
			if sec_v is Array and not (sec_v as Array).is_empty():
				sec_count += 1
	assert_true(sec_count >= 50, "re-hooked >= 25 additional stories (total with secondary_hooks: %d)" % sec_count)


func test_r1_discovery_doubtful_season_cap_and_real_named_set_rumor() -> void:
	var w: Dictionary = _make_minimal_world("r1_disc_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var r2: String = w.r2
	var p2: String = w.p2

	db.put("world", {"id": "w_meta", "ledger": {"slot_r2": {"family": "slot", "kind": "ruin", "place_id": p2}}})
	var mk := MapKnowledge.new()
	mk.clues = [{"id": "clue_r2", "slot": "slot_r2", "kind": "rumour", "region": r2, "quality": 0.6, "false": false}]

	var w1_id: String = db.add("people", {"name": "Lưu Địa", "alive": true, "is_beast": false, "is_player": false, "location_id": p2, "attitude": 10, "linh_thach": 100.0})
	# 1. Default enforce_season_cap rejects corroboration when remaining season time < 0.15!
	player.season_time_used = 0.90
	var cap_res: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2", w1_id, mk, {"gd": gd, "roll_override": 0.99})
	assert_false(bool(cap_res.ok), "corroboration refuses when remaining season time < 0.15")
	assert_eq(str(cap_res.reason), "insufficient_season_time")
	assert_near(player.season_time_used, 0.90, 1e-6, "season_time_used unchanged on refusal")

	# 2. Uncertain 1-witness contradicted roll (`corroborated_doubtful`) NEVER sets clue.debunked = true!
	player.season_time_used = 0.0
	var c1: Dictionary = Discovery.corroborate_clue(db, player, "clue_r2", w1_id, mk, {"gd": gd, "roll_override": 0.99})
	assert_true(bool(c1.ok) and not bool(c1.certain), "uncertain 1st witness succeeded")
	assert_eq(str(c1.verdict), "contradicted")
	assert_false(bool(c1.debunked), "uncertain doubtful result must NOT mark clue debunked")
	assert_false(bool((mk.clues[0] as Dictionary).get("debunked", false)), "clue record remains un-debunked on doubtful read")

	# 3. Real ItemFactory.named_artifact() (`named` key) works in player_held_sets & auction lot item_id lookup + localized name!
	var sets_arr: Array = Array(gd.file("items_sets").get("sets", []))
	var sample_set: Dictionary = sets_arr[0] as Dictionary
	var sid: String = str(sample_set.id)
	var pieces: Array = Array(sample_set.pieces)
	var factory := ItemFactory.new(gd)
	var real_p0: Dictionary = factory.named_artifact(str(pieces[0]), 2, db, 1205)
	assert_eq(str(real_p0.get("named", "")), str(pieces[0]), "real named artifact uses 'named' field")
	real_p0["owner_id"] = player.id
	db.add("items", real_p0)
	var held: Array = Discovery.player_held_sets(gd, db, player.id)
	assert_eq(held.size(), 1, "player_held_sets recognizes real named artifacts via 'named' key")

	var real_p1: Dictionary = factory.named_artifact(str(pieces[1]), 2, db, 1205)
	var p1_disp_name: String = str(real_p1.get("name", ""))
	real_p1["owner_id"] = "auction:auc_set_1"
	var lot_item_id: String = db.add("items", real_p1)
	db.put(MarketAuctions.TABLE, {
		"id": "auc_set_1",
		"status": "announced",
		"place_id": p2,
		"evergreen_grand_auction": true,
		"lots": [{"lot_id": "lot_1", "item_id": lot_item_id}],
	})
	var rum: Dictionary = Discovery.inquire_set_rumor(gd, db, player, sid, mk, {"free": true})
	assert_true(bool(rum.ok), "set rumor succeeded for real named artifact: %s" % str(rum))
	assert_eq(str(rum.lead_kind), "grand_auction", "resolved auction lot via db.peek_record('items', lot.item_id)")
	assert_eq(str(rum.auction_id), "auc_set_1")
	assert_true(str(rum.line).contains(p1_disp_name), "set rumor line uses localized piece name '%s': %s" % [p1_disp_name, str(rum.line)])
	assert_false(str(rum.line).contains(str(pieces[1])), "set rumor line does NOT leak raw piece_id '%s'" % str(pieces[1]))


func test_r1_sect_works_pinned_work_key_prioritizes_construction_and_savings() -> void:
	var w: Dictionary = _make_minimal_world("r1_works_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var s_host: String = w.s_host
	var p1: String = w.p1
	var r1: String = w.r1
	var prov_id: String = db.add("provinces", {
		"region_id": r1, "name": "Thanh Vân Quận", "kind": "settlement", "holder": s_host,
		"places": [p1], "slots": 6, "access": 0.6, "river_tiles": 2, "coast": false, "buildings": [],
	})
	var pl1: Dictionary = db.get_record("places", p1)
	pl1["province_id"] = prov_id
	pl1["site"] = {"base_output": 80.0, "resource": "herb"}
	pl1["qi"] = {"density": 1.2}
	db.put("places", pl1)
	var sect: Dictionary = db.get_record("sects", s_host)
	sect["levels"] = {"holdings": 3, "institutions": 3, "military": 3, "trade": 3}
	var all_cands: Array = SectWorks.candidates(gd, db, sect, 40)
	assert_true(all_cands.size() >= 2, "at least 2 buildable SectWorks candidates exist")
	# Pick a LOWER-ranked candidate and pin it via pinned_work_key!
	var pinned_cand: Dictionary = all_cands[all_cands.size() - 1] as Dictionary
	var pinned_kind: String = str(pinned_cand.kind)
	var pinned_cost: float = float(pinned_cand.cost)
	sect["pinned_work_key"] = pinned_kind
	sect["works_saving"] = 0.0

	# 1. When budget < pinned_cost (within save_seasons_max), SectWorks saves instead of building an unpinned candidate!
	var half_budget: float = maxf(1.0, pinned_cost * 0.6)
	var spent_save: float = SectWorks.build_best(gd, db, sect, half_budget, 1210, 0, 40)
	assert_near(spent_save, half_budget, 1e-4, "saves budget toward pinned work when unaffordable")
	assert_near(float(sect.get("works_saving", 0.0)), half_budget, 1e-4, "works_saving accumulated for pinned work")
	assert_eq(Array(db.get_record("provinces", prov_id).get("buildings", [])).size(), 0, "did not build unpinned work while saving for pin")

	# 2. Once budget + saved >= pinned_cost, SectWorks builds the pinned work FIRST!
	SectWorks.build_best(gd, db, sect, half_budget, 1210, 1, 40)
	var bldgs: Array = Array(db.get_record("provinces", prov_id).get("buildings", []))
	assert_false(bldgs.is_empty(), "pinned work constructed once affordable")
	assert_eq(str((bldgs[0] as Dictionary).get("kind", "")), pinned_kind, "pinned_work_key built first ahead of higher-scoring candidates")


func test_r1_inline_copay_war_ordinal_hegemony_delta_traits_and_l10n() -> void:
	var w: Dictionary = _make_minimal_world("r1_pol_01")
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var player: Character = w.player
	var s_host: String = w.s_host
	var s_rival: String = db.add("sects", {
		"name": "Huyền Âm Tông", "kind": "great", "status": "active", "region_id": w.r2, "hq_place_id": w.p2,
		"treasury": 2000.0, "members": [], "wars": [], "relation": {s_host: "peace"},
		"attitude": {s_host: 10.0}, "grudge": {}, "truce": {},
		"dials": {"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 2, "recruitment": 2},
		"levels": {"holdings": 1, "institutions": 1, "military": 1, "trade": 1}, "s0": 60.0, "state": "steady",
	})
	var sh: Dictionary = db.get_record("sects", s_host)
	sh["relation"] = {s_rival: "peace"}
	sh["attitude"] = {s_rival: 10.0}
	db.put("sects", sh)
	db.put(MoneyLedger.TABLE, {"id": "pool:%s" % s_host, "balance": 10000.0})
	db.put(WorldEconomy.TABLE, {"id": WorldEconomy.market_id(s_host), "sect_id": s_host})

	# 1. Inline use_treasury_copay on send_pact_envoy splits actual destination payment 50/50 with 0 ledger gap!
	player.sect_rank = "tong_chu"
	player.linh_thach = 1000
	var sm := SectMembers.new(gd, db)
	var mrec: Dictionary = sm.record(s_host, player.id)
	mrec["contribution"] = 2000
	db.put(SectMembers.TABLE, mrec)
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()
	var tr_host_before: float = float(db.get_record("sects", s_host).treasury)
	var tr_rival_before: float = float(db.get_record("sects", s_rival).treasury)
	var pl_before: int = player.linh_thach
	var env_r: Dictionary = SectPolitics.send_pact_envoy(gd, db, sm, player, s_rival, 1210, 0, true)
	assert_true(bool(env_r.ok) and bool(env_r.copay_used), "send_pact_envoy executed with inline treasury co-pay: %s" % str(env_r))
	assert_eq(int(env_r.copay_lt) + int(env_r.player_stone_paid), int(env_r.stone_cost), "copay + personal == exact total stone_cost")
	assert_near(tr_host_before - float(db.get_record("sects", s_host).treasury), float(env_r.copay_lt), 0.01, "sect treasury paid exact co-pay half")
	assert_eq(pl_before - player.linh_thach, int(env_r.player_stone_paid), "player paid exact personal half")
	assert_near(float(db.get_record("sects", s_rival).treasury) - tr_rival_before, float(env_r.stone_cost), 0.01, "destination sect received full stone_cost")
	assert_near(float(ledger.reconcile().gap), 0.0, 0.001, "inline diplomacy co-pay strictly conserves MoneyLedger")

	# 2. active_wars_for exposes war_ordinal & war_ordinal_label; hegemony rank snapshots prev_hegemony_rank!
	var wrec: Dictionary = db.get_record("world", SectPolitics.WARS)
	SectPolitics._open_war(wrec, db.get_record("sects", s_host), db.get_record("sects", s_rival), {"kind": "site", "id": w.p2, "name": "Site", "threshold": 30}, 1210, 1)
	var aw: Array = SectPolitics.active_wars_for(db, s_host)
	assert_eq(aw.size(), 1)
	assert_eq(int((aw[0] as Dictionary).get("war_ordinal", 0)), 1, "active_wars_for exposes war_ordinal")
	assert_eq(str((aw[0] as Dictionary).get("war_ordinal_label", "")), "First", "active_wars_for exposes war_ordinal_label")

	# Hegemony rank snapshot on season transitions (Codex NEW-P3-02: first snapshot keeps prev_hegemony_rank == 0):
	SectPolitics._snapshot_hegemony_ranks(gd, db, [db.get_record("sects", s_host), db.get_record("sects", s_rival)], {s_host: 200.0, s_rival: 100.0}, 100)
	assert_eq(int(db.get_record("sects", s_host).get("hegemony_rank", 0)), 1)
	assert_eq(int(db.get_record("sects", s_host).get("prev_hegemony_rank", -1)), 0, "first hegemony snapshot preserves prev_hegemony_rank == 0")
	assert_eq(int(db.get_record("sects", s_rival).get("hegemony_rank", 0)), 2)
	assert_eq(int(db.get_record("sects", s_rival).get("prev_hegemony_rank", -1)), 0, "first hegemony snapshot preserves prev_hegemony_rank == 0 for rival")
	# Rival overtakes host next season -> prev_hegemony_rank records prior rank!
	SectPolitics._snapshot_hegemony_ranks(gd, db, [db.get_record("sects", s_host), db.get_record("sects", s_rival)], {s_host: 100.0, s_rival: 300.0}, 101)
	assert_eq(int(db.get_record("sects", s_rival).get("prev_hegemony_rank", 0)), 2, "prev_hegemony_rank preserves prior rank 2")
	assert_eq(int(db.get_record("sects", s_rival).get("hegemony_rank", 0)), 1, "new hegemony_rank is 1 (delta +1)")

	# 3. Runtime CastLifeEngine trait grant expires (NOT permanent -1), while refreshing authored permanent trait keeps expires == -1!
	var npc_rt: Dictionary = db.get_record("people", w.inc_id)
	npc_rt["npc_traits"] = {"personality": [], "gained": [], "coping": {}}
	var granted_rt: bool = CastLifeEngine._apply_grant_traits(db, gd, npc_rt, ["renowned"], 10)
	assert_true(granted_rt, "runtime scenario trait granted via NpcTraits.grant")
	var rt_gained: Array = Array((npc_rt.npc_traits as Dictionary).gained)
	assert_true(int((rt_gained[0] as Dictionary).get("expires", -1)) > 10, "runtime scenario trait has finite expiration (not -1)")

	var npc_auth: Dictionary = {"id": "p_auth_ref", "alive": true, "npc_traits": {"personality": [], "gained": [], "coping": {}}}
	NpcTraits.grant_authored(gd, npc_auth, ["renowned"], 0)
	assert_eq(int((npc_auth.npc_traits.gained[0] as Dictionary).get("expires", 0)), -1, "authored trait starts permanent")
	var ref_r: String = NpcTraits.grant(gd, npc_auth, "renowned", 50)
	assert_eq(ref_r, "refreshed")
	assert_eq(int((npc_auth.npc_traits.gained[0] as Dictionary).get("expires", 0)), -1, "refreshing authored trait NEVER wipes permanence (-1)")

	# Opus N3: incoming opposite trait MUST NOT overwrite a permanent seeded/authored trait!
	var npc_opp: Dictionary = {"id": "p_auth_opp", "alive": true, "npc_traits": {"personality": [], "gained": [], "coping": {}}}
	NpcTraits.grant_authored(gd, npc_opp, ["battle_hardened"], 0)
	var opp_res: String = NpcTraits.grant(gd, npc_opp, "shaken", 50)
	assert_eq(opp_res, "refused", "shaken cannot overwrite permanent authored battle_hardened")
	assert_eq(str((npc_opp.npc_traits.gained[0] as Dictionary).get("id", "")), "battle_hardened")

	# 4. Opus N4: Ties.errand_tuning reads disciple_errand block from sects_members.json.
	var derr: Dictionary = Ties.errand_tuning(gd)
	assert_eq(int(derr.get("errand_cooldown_seasons", 0)), 2)
	assert_near(float(derr.get("errand_herb_chance", 0.0)), 0.6, 1e-6)
	assert_eq(int(derr.get("errand_herb_age_min", 0)), 10)
	assert_eq(int(derr.get("errand_herb_age_max", 0)), 40)
	assert_near(float(derr.get("errand_tu_vi_budget_mult", 0.0)), 0.25, 1e-6)

	# 5. F-P1-2: Unified Treasury Co-Pay lets tong_chu holding ONLY 50% personal stones rally war banner
	# with zero self-payment exploit and |gap| == 0.
	var rally_costs: Dictionary = SectPolitics.diplomacy_costs(gd, SectPolitics.DIPLOMACY_ACTION_RALLY, player)
	var rally_total: int = int(rally_costs.stone_cost)
	var half_share: int = int(ceil(float(rally_total) * 0.5))
	player.linh_thach = half_share
	var s_host_rec: Dictionary = db.get_record("sects", s_host)
	s_host_rec["sovereign_copay_next_season"] = -1
	s_host_rec["treasury"] = 8000.0
	s_host_rec["treasury_baseline"] = 8000.0
	db.put("sects", s_host_rec)
	var acts_cp: Array = SectPolitics.player_diplomacy_actions(gd, db, sm, player, s_host, 1212, 0)
	var rally_act: Dictionary = {}
	for ra in acts_cp:
		if str((ra as Dictionary).get("id", "")) == SectPolitics.DIPLOMACY_ACTION_RALLY:
			rally_act = ra as Dictionary
	assert_false(rally_act.is_empty(), "player_diplomacy_actions includes rally_war_banner")
	assert_false(bool(rally_act.get("ok", true)), "without co-pay, 50% stones is insufficient")
	assert_true(bool(rally_act.get("ok_with_copay", false)), "with co-pay, 50% stones is sufficient (ok_with_copay == true)")
	assert_eq(int(rally_act.get("player_share_with_copay", -1)) + int(rally_act.get("treasury_share_with_copay", -1)), rally_total)
	var led2 := MoneyLedger.new(db, player)
	led2.open_season()
	var tr_before_r: float = float(db.get_record("sects", s_host).treasury)
	var rally_res: Dictionary = SectPolitics.rally_war_banner(gd, db, sm, player, s_rival, 1212, 0, true)
	assert_true(bool(rally_res.ok) and bool(rally_res.copay_used), "rally_war_banner succeeds at 50% stones with co-pay: %s" % str(rally_res))
	assert_true(int(rally_res.copay_lt) > 0, "sect treasury genuinely paid co-pay half (no self-payment exploit)")
	assert_near(tr_before_r - float(db.get_record("sects", s_host).treasury), float(rally_res.copay_lt), 0.01, "sect treasury decreased by copay_lt")
	assert_near(float(led2.reconcile().gap), 0.0, 0.001, "self-sect co-pay strictly conserves MoneyLedger (gap == 0)")

	# 6. Codex NEW-P2-09: defensive preset does NOT force detected_early, and commit_cooldown=false defers cooldown.
	player.thien_phu["than_hon"] = 50
	player.interaction_flags.erase("feud_ambush_cooldown_until")
	var feuder_id: String = db.add("people", {"name": "Huyết Sát", "alive": true, "location_id": w.p1, "realm_index": 2})
	db.put("ties", {"id": "tie_feud_test", "a": player.id, "b": feuder_id, "feud": {feuder_id: 1}})
	var pl1_clean: Dictionary = db.get_record("places", w.p1)
	pl1_clean.erase("qi")
	db.put("places", pl1_clean)
	var amb_def: Dictionary = Ties.evaluate_feud_vendetta_ambush(
		gd, db, player, w.p1, rng(17), 40, {"ambush_preset": "defensive", "roll_override": 0.01, "commit_cooldown": false}
	)
	assert_true(bool(amb_def.triggered), "feud ambush triggers with defensive preset")
	assert_false(bool(amb_def.detected_early), "defensive preset alone MUST NOT force detected_early == true")
	assert_false(bool(amb_def.cooldown_committed), "commit_cooldown=false defers cooldown commit")
	assert_false(player.interaction_flags.has("feud_ambush_cooldown_until"), "cooldown flag absent until explicit commit")
	Ties.commit_vendetta_ambush_cooldown(player, 40)
	assert_eq(int(player.interaction_flags.get("feud_ambush_cooldown_until", 0)), 48, "explicit commit sets 8-season cooldown")
