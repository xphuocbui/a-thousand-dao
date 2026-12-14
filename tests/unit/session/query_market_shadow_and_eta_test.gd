extends DaoTestSuite
## Wave 2 Lane W2-C unit test suite (`query_market.gd`, `query_economy.gd`, `query_great_projects.gd`):
## 1. EquipSlots.EXTRA comparison + 2-tier inline pills (`delta_power_pct`, `set_progress`,
##    `matched_arts_count`, `stage1_fit`, `wtp_mult`) in Market, Auction, and Barter (T1-04).
## 2. Auction Revival metadata (`specialty_categories`, `sealed_screen`, `returning_unsold`,
##    `returning_reserve_note`, `spite_bid`, Jump +15%/+30% & Proxy Max quotes) (T2-04, P3-3).
## 3. 3-indicator feasibility split (`travel_feasible`/`travel_seasons`, `admission_ok`/
##    `admission_blocker`, `window_ok`/`seasons_remaining`) for Continental Auctions &
##    Evergreen Tournaments (Codex P2-09).
## 4. Hắc Thị Shadow Desk pure-peek view (`shadow_desk_view`) at hubs 42, 35, 1064 including
##    embargo bypass & zero WorldDB/RNG mutation (T2-07, ADR-0006).
## 5. Market price interpretability (`cover`, `demand`, `supply`, `shortage`, `net_trade`,
##    `p_min`, `p_max`, `chronic_shortage`, `war_severed_links`), yearly Season 0 link reset fix
##    (`elapsed_seasons`, `market_initialized`), `realized_net_margin`, and
##    `needed_for_player_crafts` (T2-01, T2-05, Codex P3-03, P3-04).
## 6. Great Wonders `funding_eta_seasons`, `is_pinned_priority`, and `place_id` (T2-05, P2-4).

const _QueryMarket := preload("res://src/gameplay/session/query_market.gd")
const _QueryEconomy := preload("res://src/gameplay/session/query_economy.gd")
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")


static func _make_city_place(
	pid: String, pname: String, rid: String, sect_id: String, links: Array, cid: int = -1
) -> Dictionary:
	var rec := {
		"id": pid,
		"name": pname,
		"type": "thanh",
		"kind": "city",
		"region_id": rid,
		"density": 1.0,
		"danger": 1,
		"market": true,
		"bounties": true,
		"links": links,
		"sect_id": sect_id,
		"holder": sect_id,
	}
	if cid >= 0:
		rec["continent_id"] = cid
	return rec


func test_extra_slot_comparison_and_inline_pills_for_ward_gear_auction_and_barter() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)
	db.put("regions", {"id": "r1", "name": "Hồ Nam", "places": ["p1"]})
	db.put("places", _make_city_place("p1", "Hồ Thành", "r1", "", []))

	var s: GameSession = TestFixtures.minimal_session(8201, db, gd)
	s.player.location_id = "p1"
	s.player.home_id = "p1"
	s.player.realm_index = 2
	s.player.linh_thach = 50000
	s.sync_player()

	# Equip a weak ward_gear item (fits ONLY EquipSlots.EXTRA, not weapon/armour/ring/necklace).
	var worn_ward := {
		"id": "it_ward_worn",
		"kind": "artifact",
		"name": "Cũ Hộ Ấn",
		"base": "an",
		"element": "",
		"roles": ["ward_gear"],
		"tier": 0,
		"grade": 0,
		"rarity": 1,
		"attack": 0.0,
		"defense": 10.0,
		"affixes": [],
		"owner_id": s.player.id,
	}
	db.put("items", worn_ward)
	s.player.equipped.append("it_ward_worn")
	s.player.equip_slots["it_ward_worn"] = EquipSlots.EXTRA

	# Find a real 2+ piece named set so we can verify set_progress ("1/N").
	var set_piece_a_id: String = ""
	var set_piece_b_id: String = ""
	var set_total: int = 0
	for raw_set in Array(gd.file("items_sets").get("sets", [])):
		if raw_set is Dictionary:
			var pieces: Array = Array((raw_set as Dictionary).get("pieces", []))
			if pieces.size() >= 2:
				set_piece_a_id = str(pieces[0])
				set_piece_b_id = str(pieces[1])
				set_total = pieces.size()
				break
	assert_true(set_piece_a_id != "" and set_piece_b_id != "", "catalogue provides a multi-piece named set")
	var set_worn := s.items.named_artifact(set_piece_a_id, 1)
	set_worn["id"] = "it_set_worn"
	set_worn["owner_id"] = s.player.id
	db.put("items", set_worn)
	s.player.equipped.append("it_set_worn")
	s.sync_player()

	# Stronger ward_gear candidate placed in Market stock, Auction lot, and NPC Barter surplus.
	var strong_ward_mkt := {
		"id": "it_ward_mkt",
		"kind": "artifact",
		"name": "Thượng Hộ Ấn (Chợ)",
		"base": "an",
		"element": "",
		"roles": ["ward_gear"],
		"tier": 2,
		"grade": 2,
		"rarity": 3,
		"attack": 0.0,
		"defense": 180.0,
		"affixes": [{"stat": "defense_pct", "value": 15.0, "scope": []}],
		"owner_id": "market:p1",
	}
	db.put("items", strong_ward_mkt)

	var strong_ward_auc := strong_ward_mkt.duplicate(true)
	strong_ward_auc["id"] = "it_ward_auc"
	strong_ward_auc["name"] = "Thượng Hộ Ấn (Đấu Giá)"
	strong_ward_auc["owner_id"] = "auction:auc_extra"
	db.put("items", strong_ward_auc)

	var set_lot_b := s.items.named_artifact(set_piece_b_id, 1)
	set_lot_b["id"] = "it_set_auc"
	set_lot_b["owner_id"] = "auction:auc_extra"
	db.put("items", set_lot_b)

	db.put(MarketAuctions.TABLE, {
		"id": "auc_extra",
		"place_id": "p1",
		"status": "announced",
		"announce_season": s.season_index(),
		"fire_season": s.season_index() + 2,
		"lots": [
			{"lot_id": "L1", "item_id": "it_ward_auc", "v_appraised": 600, "reserve": 540, "status": "pending"},
			{"lot_id": "L2", "item_id": "it_set_auc", "v_appraised": 900, "reserve": 810, "status": "pending"},
		],
	})

	# NPCs for Barter: one ordinary cultivator (usable_fit vs fodder), one collector (collector 0.80x).
	var npc_norm := {
		"id": "npc_norm",
		"name": "Lý Đạo Hữu",
		"alive": true,
		"location_id": "p1",
		"realm_index": 1,
		"attitude": 35,
		"linh_thach": 5000,
		"linh_can": {"elements": {"kim": 60}},
		"archetype": "kiem_tu",
		"equipped": [],
		"techniques": {},
	}
	var npc_coll := npc_norm.duplicate(true)
	npc_coll["id"] = "npc_coll"
	npc_coll["name"] = "Trần Sưu Tầm"
	npc_coll["realm_index"] = 0
	npc_coll["npc_traits"] = {"personality": ["collector"]}
	db.put("people", npc_norm)
	db.put("people", npc_coll)

	var strong_ward_npc := strong_ward_mkt.duplicate(true)
	strong_ward_npc["id"] = "it_ward_npc"
	strong_ward_npc["name"] = "Thượng Hộ Ấn (NPC)"
	strong_ward_npc["owner_id"] = "npc_norm"
	db.put("items", strong_ward_npc)

	# Player inventory items for Barter stage1_fit testing:
	# 1. Usable fitting Metal Tier-2 artifact for npc_norm (realm 1, kim root; grade 3 -> non-fungible).
	var p_fit_it := {
		"id": "it_p_fit",
		"kind": "artifact",
		"name": "Kim Kiếm Hợp Căn",
		"base": "phi_kiem",
		"element": "kim",
		"tier": 1,
		"grade": 3,
		"rarity": 3,
		"attack": 80.0,
		"defense": 10.0,
		"owner_id": s.player.id,
	}
	# 2. High-tier artifact unusable by realm-0 / realm-1 NPC (fodder for npc_norm, collector for npc_coll).
	var p_high_it := {
		"id": "it_p_high",
		"kind": "artifact",
		"name": "Cổ Bảo Quá Cảnh",
		"base": "phi_kiem",
		"element": "hoa",
		"tier": 4,
		"grade": 3,
		"rarity": 4,
		"attack": 300.0,
		"defense": 50.0,
		"owner_id": s.player.id,
	}
	# 3. Shelf-origin provenance-capped artifact (capped at 0.55x even for collector).
	var p_shelf_it := p_high_it.duplicate(true)
	p_shelf_it["id"] = "it_p_shelf"
	p_shelf_it["shelf_origin"] = true
	db.put("items", p_fit_it)
	db.put("items", p_high_it)
	db.put("items", p_shelf_it)

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state

	# Verify Market EXTRA comparison + inline pills.
	var mv: Dictionary = GameQuery.market_view(s, "p1")
	var mkt_row: Dictionary = {}
	for raw_b in Array(mv.get("buy", [])):
		if str((raw_b as Dictionary).get("id", "")) == "it_ward_mkt":
			mkt_row = raw_b as Dictionary
			break
	assert_false(mkt_row.is_empty(), "ward_gear item appears in market_view.buy")
	var m_cmp: Dictionary = Dictionary(Dictionary(mkt_row.get("card", {})).get("compare", {}))
	assert_eq(str(m_cmp.get("against_slot", "")), EquipSlots.EXTRA, "market ward_gear compares against EquipSlots.EXTRA")
	assert_true(float(mkt_row.get("delta_power_pct", 0.0)) > 0.0, "market stronger ward_gear reports positive delta_power_pct")

	# Verify Auction EXTRA comparison + inline pills (`delta_power_pct`, `set_progress`, `matched_arts_count`, `stage1_fit`, `wtp_mult`).
	var av: Dictionary = GameQuery.auction_view(s, "auc_extra")
	var auc_by_id: Dictionary = {}
	for raw_l in Array(av.get("lots", [])):
		auc_by_id[str((raw_l as Dictionary).get("item_id", ""))] = raw_l as Dictionary
	var lot_ward: Dictionary = auc_by_id["it_ward_auc"]
	var a_cmp: Dictionary = Dictionary(Dictionary(lot_ward.get("card", {})).get("compare", {}))
	assert_eq(str(a_cmp.get("against_slot", "")), EquipSlots.EXTRA, "auction ward_gear compares against EquipSlots.EXTRA")
	assert_true(float(lot_ward.get("delta_power_pct", 0.0)) > 0.0, "auction ward_gear reports positive delta_power_pct")
	assert_true(["usable_fit", "collector", "fodder"].has(str(lot_ward.get("stage1_fit", ""))), "auction lot exposes valid stage1_fit")
	assert_true(float(lot_ward.get("wtp_mult", 0.0)) > 0.0, "auction lot exposes canonical wtp_mult")
	assert_true(lot_ward.has("matched_arts_count"), "auction lot exposes matched_arts_count")

	var lot_set: Dictionary = auc_by_id["it_set_auc"]
	assert_eq(str(lot_set.get("set_progress", "")), "1/%d" % set_total, "auction set lot exposes exact set_progress")

	# Verify Barter EXTRA comparison + Stage-1 fit classification (`usable_fit` / `collector` / `fodder`) & canonical `wtp_mult`.
	var bv_norm: Dictionary = GameQuery.barter_view(s, "npc_norm")
	var npc_ward_row: Dictionary = {}
	for raw_ni in Array(bv_norm.get("npc_items", [])):
		if str((raw_ni as Dictionary).get("id", "")) == "it_ward_npc":
			npc_ward_row = raw_ni as Dictionary
			break
	assert_false(npc_ward_row.is_empty(), "NPC ward_gear appears in barter_view.npc_items")
	var b_cmp: Dictionary = Dictionary(Dictionary(npc_ward_row.get("card", {})).get("compare", {}))
	assert_eq(str(b_cmp.get("against_slot", "")), EquipSlots.EXTRA, "barter NPC ward_gear compares against EquipSlots.EXTRA")
	assert_true(float(npc_ward_row.get("delta_power_pct", 0.0)) > 0.0, "barter NPC ward_gear reports positive delta_power_pct")
	assert_near(float(npc_ward_row.get("wtp_mult", 0.0)), float(npc_ward_row.get("ask_mult", 1.25)), 1e-3, "barter NPC entry wtp_mult matches ask_mult")

	var p_norm_by_id: Dictionary = {}
	for raw_pi in Array(bv_norm.get("player_items", [])):
		p_norm_by_id[str((raw_pi as Dictionary).get("id", ""))] = raw_pi as Dictionary
	assert_eq(str((p_norm_by_id["it_p_fit"] as Dictionary).get("stage1_fit", "")), "usable_fit", "matching player item classified as usable_fit O(1)")
	assert_true(float((p_norm_by_id["it_p_fit"] as Dictionary).get("wtp_mult", 0.0)) > 0.55, "usable_fit item gets >0.55 canonical wtp_mult")
	assert_eq(str((p_norm_by_id["it_p_high"] as Dictionary).get("stage1_fit", "")), "fodder", "unusable item for non-collector classified as fodder O(1)")
	assert_near(float((p_norm_by_id["it_p_high"] as Dictionary).get("wtp_mult", 0.0)), 0.55, 1e-3, "fodder item canonical wtp_mult == 0.55")

	var bv_coll: Dictionary = GameQuery.barter_view(s, "npc_coll")
	var p_coll_by_id: Dictionary = {}
	for raw_pi in Array(bv_coll.get("player_items", [])):
		p_coll_by_id[str((raw_pi as Dictionary).get("id", ""))] = raw_pi as Dictionary
	assert_eq(str((p_coll_by_id["it_p_high"] as Dictionary).get("stage1_fit", "")), "collector", "unusable item for collector NPC classified as collector O(1)")
	assert_near(float((p_coll_by_id["it_p_high"] as Dictionary).get("wtp_mult", 0.0)), 0.80, 1e-3, "collector item canonical wtp_mult == 0.80")
	assert_near(float((p_coll_by_id["it_p_shelf"] as Dictionary).get("wtp_mult", 0.0)), 0.55, 1e-3, "shelf_origin provenance cap enforces wtp_mult == 0.55")

	assert_eq(TestFixtures.state_digest(s), d0, "market/auction/barter views leave state bit-identical (ADR-0006)")
	assert_eq(s.rng.state, r0, "market/auction/barter views draw 0 RNG")
	s.shutdown()


func test_auction_revival_metadata_spite_bid_and_jump_proxy_quotes() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)
	db.put("regions", {"id": "r_gv", "name": "Vật Hoa Vực", "places": ["p_gv"]})
	db.put("places", _make_city_place("p_gv", "Vật Hoa Thị", "r_gv", "", [], 41))

	var s: GameSession = TestFixtures.minimal_session(8202, db, gd)
	s.player.location_id = "p_gv"
	s.player.home_id = "p_gv"
	s.player.linh_thach = 3000
	s.sync_player()

	var it_ret := s.items.storage(3)
	it_ret["id"] = "it_ret_1"
	it_ret["owner_id"] = "auction:auc_rev"
	it_ret["auction_unsold_count"] = 1
	db.put("items", it_ret)
	var v_app: int = MarketAppraisal.v_appraised(gd, it_ret)
	var ret_res: int = MarketAuctions.returning_lot_reserve_of(gd, v_app, 1)

	db.put("people", {
		"id": "npc_rival",
		"name": "Huyết Thù Địch",
		"alive": true,
		"location_id": "p_gv",
		"realm_index": 2,
		"linh_thach": 5000,
	})

	db.put(MarketAuctions.TABLE, {
		"id": "auc_rev",
		"place_id": "p_gv",
		"place_name": "Vật Hoa Thị",
		"status": "open",
		"announce_season": s.season_index() - 4,
		"fire_season": s.season_index(),
		"specialty_categories": ["artifact", "phu_bao"],
		"sealed_screen": true,
		"lots": [
			{
				"lot_id": "lot_1",
				"item_id": "it_ret_1",
				"v_appraised": v_app,
				"reserve": ret_res,
				"returning_unsold": true,
				"unsold_count": 1,
				"status": "pending",
			}
		],
		"live_state": {
			"active": true,
			"lot_idx": 0,
			"leader_id": "npc_rival",
			"current_bid": 500,
			"proxy_max_bid": 0,
			"player_passed": false,
			"is_consignor_spectator": false,
			"bidders": [
				{"npc_id": "npc_rival", "name": "Huyết Thù Địch", "wtp_eff": 400, "cash_max": 3000, "has_player_feud": true}
			],
			"log": [
				{"bidder_id": s.player.id, "amount": 450, "spite_bid": false},
				{"bidder_id": "npc_rival", "amount": 500, "spite_bid": true},
			],
		},
	})

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state
	var av: Dictionary = GameQuery.auction_view(s, "auc_rev")
	assert_eq(TestFixtures.state_digest(s), d0, "auction_view leaves state bit-identical")
	assert_eq(s.rng.state, r0, "auction_view draws 0 RNG")

	assert_eq(Array(av.get("specialty_categories", [])), ["artifact", "phu_bao"], "specialty_categories exposed")
	assert_true(bool(av.get("sealed_screen", false)), "sealed_screen exposed")
	assert_true(bool(av.get("spite_bid", false)), "top-level spite_bid exposed")

	var lot0: Dictionary = Array(av.get("lots", []))[0] as Dictionary
	assert_true(bool(lot0.get("returning_unsold", false)), "returning_unsold flag exposed on lot")
	assert_true(str(lot0.get("returning_reserve_note", "")).contains("Returning unsold"), "returning_reserve_note populated")

	var ls: Dictionary = Dictionary(av.get("live_state", {}))
	assert_true(bool(ls.get("sealed_screen", false)), "live_state mirrors sealed_screen")
	assert_true(bool(ls.get("spite_bid", false)), "live_state spite_bid == true")
	assert_true(bool(ls.get("last_bid_is_spite", false)), "live_state last_bid_is_spite == true")
	assert_eq(int(ls.get("spite_bid_count", 0)), 1, "live_state spite_bid_count == 1")
	assert_true(bool(ls.get("has_feud_rival", false)), "live_state has_feud_rival == true")
	var rival_b: Dictionary = Array(ls.get("bidders", []))[0] as Dictionary
	assert_true(bool(rival_b.get("spite_bid", false)), "rival bidder marked spite_bid == true")
	assert_true(bool(rival_b.get("has_player_feud", false)), "rival bidder preserves has_player_feud")

	var bq: Dictionary = Dictionary(av.get("bid_quotes", {}))
	var exp_min: int = 500 + MarketAuctions.bid_step(gd, 500)
	var exp_j15: int = MarketAuctions.compute_jump_bid(gd, 500, ret_res, "npc_rival", 0.15)
	var exp_j30: int = MarketAuctions.compute_jump_bid(gd, 500, ret_res, "npc_rival", 0.30)
	assert_eq(int(bq.get("min_next_bid", 0)), exp_min, "exact min_next_bid quote")
	assert_eq(int(bq.get("jump_bid_15", 0)), exp_j15, "exact +15% jump_bid_15 quote")
	assert_eq(int(bq.get("jump_bid_30", 0)), exp_j30, "exact +30% jump_bid_30 quote")
	assert_true(bool(bq.get("can_jump_15", false)), "can_jump_15 == true when funded")
	assert_true(bool(bq.get("can_jump_30", false)), "can_jump_30 == true when funded")
	assert_eq(int(bq.get("proxy_min_bid", 0)), exp_min, "proxy_min_bid matches min_next_bid")
	assert_eq(int(bq.get("proxy_max_affordable", 0)), 3000, "proxy_max_affordable matches player stones")
	assert_true(bool(bq.get("can_set_proxy", false)), "can_set_proxy == true")
	s.shutdown()


func test_three_indicator_feasibility_split_for_auctions_and_tournaments() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	db.put("sects", {"id": "s_emb", "name": "Phong Tỏa Tông", "kind": "great", "status": "active", "dials": {"openness": 0}})
	db.put("sects", {"id": "s_host", "name": "Địch Ý Tông", "kind": "great", "status": "active", "dials": {"openness": 3}})
	db.put("sects", {"id": "s_open", "name": "Khai Phóng Tông", "kind": "great", "status": "active", "dials": {"openness": 3}})

	db.put("regions", {"id": "r_t", "name": "Trung Vực", "places": ["p_here", "p_emb", "p_host", "p_far", "p_iso"]})
	db.put("places", _make_city_place("p_here", "Bản Thành", "r_t", "s_open", [
		{"to": "p_emb", "seasons": 0.4},
		{"to": "p_host", "seasons": 0.4},
		{"to": "p_far", "seasons": 1.8},
	]))
	db.put("places", _make_city_place("p_emb", "Bế Thành", "r_t", "s_emb", [{"to": "p_here", "seasons": 0.4}]))
	db.put("places", _make_city_place("p_host", "Thù Thành", "r_t", "s_host", [{"to": "p_here", "seasons": 0.4}]))
	db.put("places", _make_city_place("p_far", "Viễn Thành", "r_t", "s_open", [{"to": "p_here", "seasons": 1.8}]))
	db.put("places", _make_city_place("p_iso", "Cô Đảo", "r_t", "s_open", []))

	var s: GameSession = TestFixtures.minimal_session(8203, db, gd)
	s.year = 1200
	s.season = 0
	s.season_time_used = 0.5
	s.player.location_id = "p_here"
	s.player.home_id = "p_here"
	s.sync_player()

	# Player is expelled from s_host.
	db.put(SectMembers.TABLE, {"id": "s_host:%s" % s.player.id, "standing": -10.0, "expelled_from_sect": true})
	db.put("people", {"id": "npc_champ", "name": "Đương Kim Quán Quân", "alive": true, "location_id": "p_host", "sect_id": "s_host", "realm_index": 2})

	var s_now: int = s.season_index()
	# 1. Embargoed venue, reachable in time.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_emb", "place_id": "p_emb", "holder_sect_id": "s_emb",
		"status": "announced", "announce_season": s_now, "fire_season": s_now + 2, "lots": [],
	})
	# 2. Expelled from host sect, reachable in time.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_exp", "place_id": "p_host", "holder_sect_id": "s_host",
		"status": "announced", "announce_season": s_now, "fire_season": s_now + 2, "lots": [],
	})
	# 3. Reachable & admissible, but travel (0.5 + 1.8 -> 3 seasons) exceeds window (1 season).
	db.put(MarketAuctions.TABLE, {
		"id": "auc_late", "place_id": "p_far", "holder_sect_id": "s_open",
		"status": "announced", "announce_season": s_now, "fire_season": s_now + 1, "lots": [],
	})
	# 4. Unreachable island, admissible.
	db.put(MarketAuctions.TABLE, {
		"id": "auc_iso", "place_id": "p_iso", "holder_sect_id": "s_open",
		"status": "announced", "announce_season": s_now, "fire_season": s_now + 3, "lots": [],
	})

	# Active Evergreen Tournament at p_host (expelled host, reachable in 0.4s, deadline s_now + 2).
	db.put("world", {
		"id": EvergreenWorldCycles.WORLD_STATE_ID,
		"cycles": {
			EvergreenWorldCycles.CYCLE_GRAND_GATHERING: {
				"open_tournament": {
					"status": "announced",
					"place_id": "p_host",
					"host_sect_id": "s_host",
					"incumbent_id": "npc_champ",
					"incumbent_name": "Đương Kim Quán Quân",
					"challenge_deadline_season": s_now + 2,
					"player_challenged": false,
				}
			}
		},
	})

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state
	var cal: Dictionary = GameQuery.continental_auctions_view(s)
	var trn_v: Dictionary = _QueryMarket.evergreen_tournament_view(s)
	assert_eq(TestFixtures.state_digest(s), d0, "feasibility queries leave state bit-identical")
	assert_eq(s.rng.state, r0, "feasibility queries draw 0 RNG")

	var by_id: Dictionary = {}
	for raw_a in Array(cal.get("auctions", [])):
		by_id[str((raw_a as Dictionary).id)] = raw_a as Dictionary

	var r_emb: Dictionary = by_id["auc_emb"]
	assert_true(bool(r_emb.travel_feasible), "embargoed auction is still travel_feasible")
	assert_true(bool(r_emb.window_ok), "embargoed auction window is still ok")
	assert_false(bool(r_emb.admission_ok), "embargoed auction admission_ok == false")
	assert_eq(str(r_emb.admission_blocker), "market_embargoed", "embargo blocker reported independently")

	var r_exp: Dictionary = by_id["auc_exp"]
	assert_true(bool(r_exp.travel_feasible) and bool(r_exp.window_ok), "expelled venue still travel/window feasible")
	assert_false(bool(r_exp.admission_ok), "expelled player admission_ok == false")
	assert_eq(str(r_exp.admission_blocker), "expelled", "expelled blocker reported independently")

	var r_late: Dictionary = by_id["auc_late"]
	assert_true(bool(r_late.travel_feasible), "late auction travel_feasible == true")
	assert_true(bool(r_late.admission_ok), "late auction admission_ok == true")
	assert_eq(str(r_late.admission_blocker), "", "late auction admission_blocker empty")
	assert_false(bool(r_late.window_ok), "late auction window_ok == false")
	assert_eq(int(r_late.seasons_remaining), 1, "late auction seasons_remaining == 1")

	var r_iso: Dictionary = by_id["auc_iso"]
	assert_false(bool(r_iso.travel_feasible), "isolated auction travel_feasible == false")
	assert_true(bool(r_iso.admission_ok), "isolated auction admission_ok == true")
	assert_false(bool(r_iso.window_ok), "isolated auction window_ok == false")

	# Verify Evergreen Tournament 3-indicator split (mirrored on cal.evergreen_tournament).
	assert_true(bool(trn_v.has_tournament), "evergreen tournament detected")
	assert_true(bool(trn_v.travel_feasible), "tournament travel_feasible == true")
	assert_near(float(trn_v.travel_seasons), 0.4, 0.02, "tournament travel_seasons == 0.4")
	assert_true(bool(trn_v.window_ok), "tournament window_ok == true (arrives season 1 < remaining 2)")
	assert_eq(int(trn_v.seasons_remaining), 2, "tournament seasons_remaining == 2")
	assert_false(bool(trn_v.admission_ok), "expelled tournament admission_ok == false")
	assert_eq(str(trn_v.admission_blocker), "expelled", "tournament admission_blocker == expelled")
	assert_eq(Dictionary(cal.get("evergreen_tournament", {})).get("admission_blocker", ""), "expelled", "continental_auctions_view embeds evergreen_tournament")

	# Tight tournament deadline: expires before arrival even when admissible.
	db.put(SectMembers.TABLE, {"id": "s_host:%s" % s.player.id, "standing": 20.0, "expelled_from_sect": false})
	db.put("world", {
		"id": EvergreenWorldCycles.WORLD_STATE_ID,
		"cycles": {
			EvergreenWorldCycles.CYCLE_GRAND_GATHERING: {
				"open_tournament": {
					"status": "announced",
					"place_id": "p_far",
					"host_sect_id": "s_open",
					"incumbent_id": "npc_champ",
					"challenge_deadline_season": s_now + 1,
					"player_challenged": false,
				}
			}
		},
	})
	var trn_tight: Dictionary = _QueryMarket.evergreen_tournament_view(s)
	assert_true(bool(trn_tight.travel_feasible), "tight tournament travel_feasible == true")
	assert_true(bool(trn_tight.admission_ok), "tight tournament admission_ok == true")
	assert_false(bool(trn_tight.window_ok), "tight tournament window_ok == false (window expires before arrival)")
	assert_eq(int(trn_tight.seasons_remaining), 1, "tight tournament seasons_remaining == 1")
	s.shutdown()


func test_shadow_desk_view_pure_peek_at_hubs_and_embargo_bypass() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	db.put("sects", {"id": "s_tv", "key": "thinh_vu", "name": "Thính Vũ Lâu", "kind": "great", "status": "active", "dials": {"openness": 0}})
	db.put("sects", {"id": "s_bt", "key": "bang_tam", "name": "Băng Tâm Các", "kind": "great", "status": "active", "dials": {"openness": 2}})
	db.put("sects", {"id": "s_tw", "key": "thuy_vi", "name": "Thúy Vi Tông", "kind": "great", "status": "active", "dials": {"openness": 2}})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_tv", "balance": 20000.0})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_bt", "balance": 20000.0})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_tw", "balance": 20000.0})

	db.put("regions", {"id": "r_bm", "name": "Hắc Thị Vực", "holder": "s_tv", "places": ["p_42", "p_35", "p_1064", "p_plain"]})
	db.put("places", _make_city_place("p_42", "Thu Trì Thành", "r_bm", "s_tv", [], 42))
	db.put("places", _make_city_place("p_35", "Trường Vân Thành", "r_bm", "s_bt", [], 35))
	db.put("places", _make_city_place("p_1064", "Phù Kiều Trấn", "r_bm", "s_tw", [], 1064))
	db.put("places", _make_city_place("p_plain", "Thường Trấn", "r_bm", "s_bt", [], 999))

	var s: GameSession = TestFixtures.minimal_session(8204, db, gd)
	s.year = 1200
	s.season = 1
	s.player.location_id = "p_42"
	s.player.home_id = "p_42"
	s.player.linh_thach = 50000
	s.sync_player()

	var art_rng := RandomNumberGenerator.new()
	art_rng.seed = 20261214
	var hot_art := s.items.artifact(art_rng, 2, 2)
	hot_art["id"] = "it_hot_1"
	hot_art["owner_id"] = s.player.id
	hot_art["sect_owner_id"] = "s_tv"
	db.put("items", hot_art)

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state

	# Hub 42 under Sect Embargo (openness == 0), shadow lots NOT yet materialized in s.db.
	var sd42: Dictionary = _QueryMarket.shadow_desk_view(s, "p_42")
	assert_eq(TestFixtures.state_digest(s), d0, "shadow_desk_view leaves WorldDB bit-identical even on cold shadow_season (ADR-0006)")
	assert_eq(s.rng.state, r0, "shadow_desk_view draws 0 RNG")
	assert_true(bool(sd42.ok) and bool(sd42.has_shadow_desk), "hub 42 shadow desk active")
	assert_true(bool(sd42.embargo_bypassed), "hub 42 reports embargo_bypassed == true under openness == 0")
	assert_eq(str(sd42.hub_id), "da_vu_hac_thi", "hub 42 resolves Dạ Vũ Hắc Thị")
	assert_true(Array(sd42.showcase_lots).size() >= 2, "hub 42 exposes 2-3 illicit showcase lots")
	var first_lot: Dictionary = Array(sd42.showcase_lots)[0] as Dictionary
	assert_true(str(first_lot.get("lot_id", "")).begins_with("shadow_"), "showcase lot carries canonical lot_id")
	assert_true(int(first_lot.get("price", 0)) > 0 and float(first_lot.get("scandal_risk", 0.0)) > 0.0, "showcase lot carries price & scandal_risk")
	assert_false(Dictionary(first_lot.get("card", {})).is_empty(), "showcase lot carries ItemCard")

	var f_cands: Array = Array(sd42.fence_candidates)
	assert_true(f_cands.size() >= 1, "fence_candidates populated for player item")
	var fc0: Dictionary = f_cands[0] as Dictionary
	assert_eq(str(fc0.id), "it_hot_1", "hot artifact listed in fence_candidates")
	assert_true(bool(fc0.ok) and int(fc0.capped_offer) > 0, "fence candidate carries valid offer")
	assert_true(bool(fc0.is_forbidden), "sect_owner_id marks fence candidate is_forbidden")

	# Hubs 35 & 1064 active; non-hub cleanly inactive.
	var sd35: Dictionary = _QueryMarket.shadow_desk_view(s, "p_35")
	assert_true(bool(sd35.ok) and str(sd35.hub_id) == "da_boi_hac_thi", "hub 35 resolves Dạ Bôi Hắc Thị")
	var sd1064: Dictionary = _QueryMarket.shadow_desk_view(s, "p_1064")
	assert_true(bool(sd1064.ok) and str(sd1064.hub_id) == "vu_dang_hac_thi", "hub 1064 resolves Vụ Đăng Hắc Thị")
	var sd_plain: Dictionary = _QueryMarket.shadow_desk_view(s, "p_plain")
	assert_false(bool(sd_plain.has_shadow_desk) or bool(sd_plain.ok), "non-hub returns has_shadow_desk == false")

	# market_view embeds shadow_desk cleanly without mutating state.
	var mv42: Dictionary = GameQuery.market_view(s, "p_42")
	assert_eq(str(Dictionary(mv42.get("shadow_desk", {})).get("hub_id", "")), "da_vu_hac_thi", "market_view embeds shadow_desk")
	assert_eq(TestFixtures.state_digest(s), d0, "all shadow_desk reads leave WorldDB bit-identical")
	s.shutdown()


func test_economy_view_interpretability_yearly_reset_net_margin_and_player_crafts() -> void:
	var gd: GameData = game_data()
	var uval_map: Dictionary = TradeGoods.unit_value_map(gd)
	var cls_ore: String = WorldEconomy.class_of(gd, "tinh_thiet")
	var cls_beast: String = WorldEconomy.class_of(gd, "yeu_dan")
	var u_ore: float = float(uval_map.get("tinh_thiet", 15.0))
	var u_beast: float = float(uval_map.get("yeu_dan", 40.0))

	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	db.put("sects", {"id": "s_cheap", "name": "Liêm Tông", "kind": "great", "status": "active", "dials": {"openness": 4}, "levels": {"trade": 2}, "wars": ["s_war"]})
	db.put("sects", {"id": "s_rich", "name": "Phú Tông", "kind": "great", "status": "active", "dials": {"openness": 4}, "levels": {"trade": 2}, "wars": []})
	db.put("sects", {"id": "s_war", "name": "Chiến Tông", "kind": "great", "status": "active", "dials": {"openness": 4}, "levels": {"trade": 2}, "wars": ["s_cheap"]})

	db.put("regions", {"id": "r_cheap", "name": "Liêm Vực", "holder": "s_cheap", "places": ["p_cheap"], "price_index": {cls_ore: 0.6, cls_beast: 1.0, "herb1": 2.0}})
	db.put("regions", {"id": "r_rich", "name": "Phú Vực", "holder": "s_rich", "places": ["p_rich"], "price_index": {cls_ore: 1.8, cls_beast: 1.15, "herb1": 1.0}})
	db.put("regions", {"id": "r_war", "name": "Chiến Vực", "holder": "s_war", "places": ["p_war"], "price_index": {cls_ore: 1.0, cls_beast: 1.0, "herb1": 1.0}})

	db.put("places", _make_city_place("p_cheap", "Liêm Thành", "r_cheap", "s_cheap", [{"to": "p_rich", "seasons": 1.0}, {"to": "p_war", "seasons": 1.0}]))
	db.put("places", _make_city_place("p_rich", "Phú Thành", "r_rich", "s_rich", [{"to": "p_cheap", "seasons": 1.0}]))
	db.put("places", _make_city_place("p_war", "Chiến Thành", "r_war", "s_war", [{"to": "p_cheap", "seasons": 1.0}]))

	var mid_cheap: String = WorldEconomy.market_id("s_cheap")
	var mid_rich: String = WorldEconomy.market_id("s_rich")
	var mid_war: String = WorldEconomy.market_id("s_war")

	db.put(WorldEconomy.TABLE, {
		"id": mid_cheap,
		"sect_id": "s_cheap",
		"hub_place_id": "p_cheap",
		"primary_market_place_id": "p_cheap",
		"pool": 20000.0,
		"season": 0,
		"shortage_streaks": {"herb1": 4, cls_ore: 0},
		"active_shortages": ["herb1"],
		"regions": {"r_cheap": {"d_r": {cls_ore: 200.0, cls_beast: 200.0, "herb1": 120.0}}},
		"classes": {
			"herb1": {"kind": "herb", "p": 2.0, "cover": 0.45, "d": 120.0, "s": 60.0, "short": 30.0, "imp": 18.0, "exp": 5.0, "pool": {}},
			cls_ore: {"kind": "ore", "p": 0.6, "cover": 3.2, "d": 100.0, "s": 220.0, "short": 0.0, "imp": 0.0, "exp": 45.0, "pool": {"tinh_thiet": u_ore * 12.0}},
			cls_beast: {"kind": "beast", "p": 1.0, "cover": 1.5, "d": 100.0, "s": 100.0, "short": 0.0, "imp": 0.0, "exp": 0.0, "pool": {"yeu_dan": u_beast * 10.0}},
		},
	})
	db.put(WorldEconomy.TABLE, {
		"id": mid_rich,
		"sect_id": "s_rich",
		"hub_place_id": "p_rich",
		"primary_market_place_id": "p_rich",
		"pool": 20000.0,
		"season": 0,
		"regions": {"r_rich": {"d_r": {cls_ore: 250.0, cls_beast: 250.0, "herb1": 100.0}}},
		"classes": {
			"herb1": {"kind": "herb", "p": 1.0, "cover": 1.5, "d": 100.0, "s": 100.0, "short": 0.0, "imp": 0.0, "exp": 0.0, "pool": {}},
			cls_ore: {"kind": "ore", "p": 1.8, "cover": 0.6, "d": 250.0, "s": 80.0, "short": 40.0, "imp": 20.0, "exp": 0.0, "pool": {}},
			cls_beast: {"kind": "beast", "p": 1.15, "cover": 1.2, "d": 250.0, "s": 200.0, "short": 0.0, "imp": 0.0, "exp": 0.0, "pool": {}},
		},
	})
	db.put(WorldEconomy.TABLE, {
		"id": mid_war,
		"sect_id": "s_war",
		"hub_place_id": "p_war",
		"primary_market_place_id": "p_war",
		"pool": 10000.0,
		"season": 0,
		"regions": {"r_war": {"d_r": {cls_ore: 100.0}}},
		"classes": {
			cls_ore: {"kind": "ore", "p": 1.0, "cover": 1.5, "d": 100.0, "s": 100.0, "short": 0.0, "imp": 0.0, "exp": 0.0, "pool": {}},
		},
	})
	db.put(WorldEconomy.TABLE, {
		"id": "mk_links",
		"links": [
			{"a": mid_cheap, "b": mid_rich, "d": 10.0, "array": false, "flow_ab": 0.0, "flow_ba": 0.0},
			{"a": mid_cheap, "b": mid_war, "d": 10.0, "array": false, "flow_ab": 0.0, "flow_ba": 0.0},
		],
	})

	var s: GameSession = TestFixtures.minimal_session(8205, db, gd)
	s.year = 1200
	s.season = 0
	s.player.location_id = "p_cheap"
	s.player.home_id = "p_cheap"
	s.player.linh_thach = 10000
	s.player.skills.clear()
	s.player.known_blueprints.clear()
	s.player.known_talisman_patterns.clear()
	s.sync_player()

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state
	var ev0: Dictionary = _QueryEconomy.economy_view(s)
	assert_eq(TestFixtures.state_digest(s), d0, "economy_view leaves state bit-identical (ADR-0006)")
	assert_eq(s.rng.state, r0, "economy_view draws 0 RNG")

	# Turn 0: elapsed_seasons == 0, market_initialized == false.
	assert_eq(int(ev0.get("elapsed_seasons", -1)), 0, "turn 0 elapsed_seasons == 0")
	assert_false(bool(ev0.get("market_initialized", true)), "turn 0 market_initialized == false")

	# Yearly Season 0 Reset Fix (Codex P3-03): Year 1201 Season 0 MUST have market_initialized == true!
	s.year = 1201
	s.season = 0
	var ev_y2s0: Dictionary = _QueryEconomy.economy_view(s)
	assert_eq(int(ev_y2s0.get("season", -1)), 0, "Year 1201 Season 0 still reports season == 0")
	assert_true(int(ev_y2s0.get("elapsed_seasons", 0)) >= 4, "Year 1201 Season 0 reports elapsed_seasons >= 4")
	assert_true(bool(ev_y2s0.get("market_initialized", false)), "Year 1201 Season 0 keeps market_initialized == true")

	# Verify class-price DTO enrichment & war_severed_links on market & classes.
	var mk_cheap: Dictionary = {}
	for raw_m in Array(ev_y2s0.get("markets", [])):
		if str((raw_m as Dictionary).market_id) == mid_cheap:
			mk_cheap = raw_m as Dictionary
			break
	assert_false(mk_cheap.is_empty(), "cheap market present")
	assert_true(typeof(Dictionary(mk_cheap.class_prices)["herb1"]) == TYPE_FLOAT, "class_prices stays float map for backwards compatibility")
	var cd_herb1: Dictionary = Dictionary(Dictionary(mk_cheap.class_details)["herb1"])
	assert_near(float(cd_herb1.cover), 0.45, 1e-3, "class_details exposes cover")
	assert_near(float(cd_herb1.demand), 120.0, 0.1, "class_details exposes demand")
	assert_near(float(cd_herb1.supply), 60.0, 0.1, "class_details exposes supply")
	assert_near(float(cd_herb1.shortage), 30.0, 0.1, "class_details exposes shortage")
	assert_near(float(cd_herb1.net_trade), 13.0, 0.1, "class_details exposes net_trade (imp - exp = 18 - 5 = 13)")
	assert_true(float(cd_herb1.p_min) > 0.0 and float(cd_herb1.p_max) > float(cd_herb1.p_min), "class_details exposes p_min & p_max")
	assert_true(bool(cd_herb1.chronic_shortage), "class_details flags chronic_shortage from shortage_streak_seasons")
	assert_eq(int(cd_herb1.war_severed_links), 1, "class_details exposes war_severed_links count == 1")
	assert_eq(Array(mk_cheap.war_severed_links).size(), 1, "market exposes war_severed_links array")
	assert_eq(str((Array(mk_cheap.war_severed_links)[0] as Dictionary).other_market_id), mid_war, "war-severed partner identified")

	var cls_herb1: Dictionary = {}
	for raw_c in Array(ev_y2s0.get("classes", [])):
		if str((raw_c as Dictionary).id) == "herb1":
			cls_herb1 = raw_c as Dictionary
			break
	assert_true(bool(cls_herb1.chronic_shortage), "classes[] mirrors player market chronic_shortage")
	assert_near(float(cls_herb1.net_trade), 13.0, 0.1, "classes[] mirrors player market net_trade")

	# Verify realized_net_margin (wide spread tinh_thiet > 0; fake gross spread yeu_dan == 0).
	var goods_by_id: Dictionary = {}
	for raw_g in Array(ev_y2s0.get("goods", [])):
		goods_by_id[str((raw_g as Dictionary).id)] = raw_g as Dictionary
	var g_ore: Dictionary = goods_by_id["tinh_thiet"]
	var g_beast: Dictionary = goods_by_id["yeu_dan"]
	assert_true(float(g_ore.realized_net_margin) > 0.0 and bool(g_ore.realized_net_profitable), "profitable ore route reports positive realized_net_margin")
	assert_near(float(g_beast.realized_net_margin), 0.0, 1e-6, "fake 15% gross spread eaten by spreads/tariffs reports realized_net_margin == 0.0")
	assert_false(bool(g_beast.realized_net_profitable), "fake spread reports realized_net_profitable == false")

	# Verify needed_for_player_crafts: false with no craft skills/patterns, then true when unlocked.
	assert_false(bool((goods_by_id["ngung_khi_thao"] as Dictionary).needed_for_player_crafts), "herb not needed before dan_dao unlocked")
	assert_false(bool(g_ore.needed_for_player_crafts), "ore not needed before refining/talisman unlocked")

	s.player.skills[Alchemy.SKILL] = {"level": 1, "xp": 0}
	s.player.known_talisman_patterns.append("hoa_cau")
	var ev_craft: Dictionary = _QueryEconomy.economy_view(s)
	var craft_goods: Dictionary = {}
	for raw_g in Array(ev_craft.get("goods", [])):
		craft_goods[str((raw_g as Dictionary).id)] = raw_g as Dictionary
	assert_true(bool((craft_goods["ngung_khi_thao"] as Dictionary).needed_for_player_crafts), "tu_khi_dan main/usual herb flagged needed_for_player_crafts with dan_dao=1")
	var any_fire_mat_needed: bool = false
	for raw_m in gd.materials():
		if raw_m is Dictionary and str((raw_m as Dictionary).get("element", "")) == "hoa":
			var mid_m: String = str((raw_m as Dictionary).get("id", ""))
			if craft_goods.has(mid_m) and bool((craft_goods[mid_m] as Dictionary).needed_for_player_crafts):
				any_fire_mat_needed = true
				break
	assert_true(any_fire_mat_needed, "known Fire talisman pattern flags Fire crafting materials as needed_for_player_crafts")
	s.shutdown()


func test_great_wonders_funding_eta_and_pinned_priority() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)

	db.put("sects", {
		"id": "s_gp",
		"name": "Kỳ Quan Tông",
		"kind": "great",
		"status": "active",
		"treasury": 40000.0,
		"income_last": 4000.0,
		"pinned_wonder_id": "p_pin",
	})
	db.put("regions", {"id": "r_gp", "name": "Kỳ Vực", "holder": "s_gp", "places": ["p_pin", "p_bld", "p_idle"]})
	db.put(Provinces.TABLE, {"id": "v1", "region_id": "r_gp", "kind": "settlement", "seat_place": "p_pin", "places": ["p_pin", "p_bld", "p_idle"]})
	db.put("places", _make_city_place("p_pin", "Kỳ Thành", "r_gp", "s_gp", [], 201))
	db.put("places", _make_city_place("p_bld", "Kiến Thành", "r_gp", "s_gp", [], 202))
	db.put("places", _make_city_place("p_idle", "Tĩnh Thành", "r_gp", "s_gp", [], 203))
	db.get_record("places", "p_pin")["province_id"] = "v1"
	db.get_record("places", "p_bld")["province_id"] = "v1"
	db.get_record("places", "p_idle")["province_id"] = "v1"

	var s: GameSession = TestFixtures.minimal_session(8206, db, gd)
	s.player.location_id = "p_pin"
	s.player.home_id = "p_pin"
	s.player.sect_id = "s_gp"
	s.knowledge = MapKnowledge.new()
	s.knowledge.places["p_pin"] = true
	s.knowledge.places["p_bld"] = true
	s.knowledge.places["p_idle"] = true
	s.sync_player()

	db.put(GreatProjects.TABLE, {
		"id": "p_pin",
		"place_id": "p_pin",
		"province_id": "v1",
		"continent_id": 201,
		"kind": "linh_mach_cu",
		"stage": 1,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_FUNDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"pool_lt": 7500,
		"target_cost": 20000,
	})
	db.put(GreatProjects.TABLE, {
		"id": "p_bld",
		"place_id": "p_bld",
		"province_id": "v1",
		"continent_id": 202,
		"kind": "tu_linh_dai_tran",
		"stage": 1,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_BUILDING,
		"work_mode": GreatProjects.MODE_STAGE,
		"seasons_left": 3,
		"pool_lt": 10000,
		"target_cost": 10000,
	})
	db.put(GreatProjects.TABLE, {
		"id": "p_idle",
		"place_id": "p_idle",
		"province_id": "v1",
		"continent_id": 203,
		"kind": "thien_the",
		"stage": 2,
		"standing_state": GreatProjects.STANDING_INTACT,
		"work_phase": GreatProjects.PHASE_IDLE,
		"work_mode": GreatProjects.MODE_NONE,
	})

	var d0: String = TestFixtures.state_digest(s)
	var r0: int = s.rng.state
	var ledger: Dictionary = _QueryGreatProjects.great_wonders_ledger(s)
	var prov_list: Array = _QueryGreatProjects.province_great_projects(s, "v1")
	var map_list: Array = _QueryGreatProjects.map_great_projects(s)
	assert_eq(TestFixtures.state_digest(s), d0, "great project queries leave state bit-identical (ADR-0006)")
	assert_eq(s.rng.state, r0, "great project queries draw 0 RNG")

	assert_eq(str(ledger.get("pinned_wonder_id", "")), "p_pin", "ledger exposes player sect pinned_wonder_id")
	var by_pid: Dictionary = {}
	for raw_w in Array(ledger.wonders):
		by_pid[str((raw_w as Dictionary).place_id)] = raw_w as Dictionary

	var w_pin: Dictionary = by_pid["p_pin"]
	var exp_alloc: int = GreatProjects.estimate_npc_allocation(gd, db, db.peek_record(GreatProjects.TABLE, "p_pin"), "s_gp")
	var exp_eta: int = int(ceil(12500.0 / float(exp_alloc)))
	assert_true(exp_alloc > 0, "funding sect has positive projected npc_alloc")
	assert_eq(str(w_pin.place_id), "p_pin", "place_id present for Locate on Map / Inspect")
	assert_eq(int(w_pin.funding_eta_seasons), exp_eta, "funding_eta_seasons matches ceil(rem_lt / npc_alloc)")
	assert_eq(int(w_pin.projected_annual_investment), exp_alloc * 4, "projected_annual_investment == npc_alloc * 4")
	assert_true(bool(w_pin.is_pinned_priority), "pinned wonder marked is_pinned_priority == true")

	var w_bld: Dictionary = by_pid["p_bld"]
	assert_eq(int(w_bld.funding_eta_seasons), 0, "building phase has funding_eta_seasons == 0")
	assert_false(bool(w_bld.is_pinned_priority), "non-pinned wonder marked is_pinned_priority == false")

	var w_idle: Dictionary = by_pid["p_idle"]
	assert_eq(int(w_idle.funding_eta_seasons), -1, "idle phase has funding_eta_seasons == -1")
	assert_false(bool(w_idle.is_pinned_priority), "idle non-pinned wonder marked is_pinned_priority == false")

	# Verify province_great_projects and map_great_projects parity for p_pin.
	var found_prov_pin: Dictionary = {}
	for pr_w in prov_list:
		if str((pr_w as Dictionary).place_id) == "p_pin":
			found_prov_pin = pr_w as Dictionary
			break
	assert_eq(int(found_prov_pin.funding_eta_seasons), exp_eta, "province_great_projects parity on funding_eta_seasons")
	assert_true(bool(found_prov_pin.is_pinned_priority), "province_great_projects parity on is_pinned_priority")

	var found_map_pin: Dictionary = {}
	for mp_w in map_list:
		if str((mp_w as Dictionary).place_id) == "p_pin":
			found_map_pin = mp_w as Dictionary
			break
	assert_eq(int(found_map_pin.funding_eta_seasons), exp_eta, "map_great_projects parity on funding_eta_seasons")
	assert_true(bool(found_map_pin.is_pinned_priority), "map_great_projects parity on is_pinned_priority")
	s.shutdown()


func test_lane_r2_travel_split_expiring_windows_and_shortage_ceiling_projection() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1200 * 4)
	db.put("sects", {"id": "s_open", "name": "Khai Phóng Tông", "kind": "great", "status": "active", "dials": {"openness": 3}})
	db.put("regions", {"id": "r_t", "name": "Trung Vực", "places": ["p_here", "p_near"]})
	db.put("places", _make_city_place("p_here", "Bản Thành", "r_t", "s_open", [{"to": "p_near", "seasons": 0.4}]))
	db.put("places", _make_city_place("p_near", "Lân Thành", "r_t", "s_open", [{"to": "p_here", "seasons": 0.4}]))
	db.put("people", {"id": "npc_ch", "name": "Quán Quân", "alive": true, "location_id": "p_near", "sect_id": "s_open", "realm_index": 2})

	var s: GameSession = TestFixtures.minimal_session(8299, db, gd)
	s.year = 1200
	s.season = 0
	s.season_time_used = 0.0
	s.player.location_id = "p_here"
	s.player.home_id = "p_here"
	s.sync_player()
	var s_now: int = s.season_index()

	# Codex Partial P2-09: nonlocal travel uses Travel.split (min 1 season), so an open auction ending this
	# season (fire_season == s_now) or a tournament with seasons_remaining == 1 must have window_ok == false!
	db.put(MarketAuctions.TABLE, {
		"id": "auc_open_near", "place_id": "p_near", "holder_sect_id": "s_open",
		"status": "open", "announce_season": s_now - 1, "fire_season": s_now, "lots": [],
	})
	db.put("world", {
		"id": EvergreenWorldCycles.WORLD_STATE_ID,
		"cycles": {
			EvergreenWorldCycles.CYCLE_GRAND_GATHERING: {
				"open_tournament": {
					"status": "announced",
					"place_id": "p_near",
					"host_sect_id": "s_open",
					"incumbent_id": "npc_ch",
					"incumbent_name": "Quán Quân",
					"challenge_deadline_season": s_now + 1,
					"player_challenged": false,
				}
			}
		},
	})
	var cal: Dictionary = GameQuery.continental_auctions_view(s)
	var auc_row: Dictionary = {}
	for raw_a in Array(cal.get("auctions", [])):
		if str((raw_a as Dictionary).get("id", "")) == "auc_open_near":
			auc_row = raw_a as Dictionary
			break
	assert_eq(int(auc_row.get("arrival_seasons", 0)), 1, "nonlocal 0.4s trip takes >= 1 season via Travel.split")
	assert_false(bool(auc_row.get("window_ok", true)), "open auction ending this season is NOT reachable from another place")

	var trn_v: Dictionary = _QueryMarket.evergreen_tournament_view(s)
	assert_eq(int(trn_v.get("arrival_seasons", 0)), 1, "tournament nonlocal 0.4s trip takes >= 1 season via Travel.split")
	assert_false(bool(trn_v.get("window_ok", true)), "tournament expiring in 1 season is NOT reachable from another place")

	# Codex Partial P3-04: query_economy exposes p_max_effective and shortage_ceiling_active when cover < c_short.
	db.put(WorldEconomy.TABLE, {
		"id": "mk:short",
		"name": "Thiếu Hụt Thị",
		"season": s_now,
		"regions": {"r_t": {"acc": 1.0}},
		"classes": {
			"herb_low": {"kind": "herb", "p": 2.4, "cover": 0.1, "d": 100.0, "s": 20.0, "short": 80.0, "imp": 0.0, "exp": 0.0, "pool": {}},
			"ore_low": {"kind": "ore", "p": 1.0, "cover": 2.0, "d": 50.0, "s": 50.0, "short": 0.0, "imp": 0.0, "exp": 0.0, "pool": {}},
		},
	})
	var ev: Dictionary = _QueryEconomy.economy_view(s)
	var m_det: Dictionary = {}
	for raw_m in Array(ev.get("markets", [])):
		if raw_m is Dictionary and str((raw_m as Dictionary).get("market_id", "")) == "mk:short":
			m_det = Dictionary((raw_m as Dictionary).get("class_details", {}))
			break
	var herb_d: Dictionary = Dictionary(m_det.get("herb_low", {}))
	var ore_d: Dictionary = Dictionary(m_det.get("ore_low", {}))
	assert_true(bool(herb_d.get("shortage_ceiling_active", false)), "low cover activates shortage ceiling")
	assert_true(float(herb_d.get("p_max_effective", 0.0)) > float(herb_d.get("p_max", 0.0)), "p_max_effective exceeds normal p_max under shortage")
	assert_false(bool(ore_d.get("shortage_ceiling_active", true)), "healthy cover keeps shortage_ceiling_active == false")
	assert_near(float(ore_d.get("p_max_effective", 0.0)), float(ore_d.get("p_max", 0.0)), 0.001, "healthy cover uses normal p_max")
	s.shutdown()


func test_f_p1_6_heat_purity_showcase_risk_fence_cap_and_chronicle_l10n() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 1205 * 4)
	db.put("world", {"id": "w_meta", "year": 1205, "season": 1})
	db.put("sects", {"id": "s_tv", "key": "thinh_vu", "name": "Thính Vũ Lâu", "kind": "great", "status": "active", "dials": {"openness": 2}})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_tv", "balance": 20000.0})
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("s_tv"),
		"sect_id": "s_tv",
		"pool_start_of_season": 20000.0,
		"player": {"fence_paid_season": 5000},  # 25% cap reached!
		"classes": {},
		"crafted": {},
	})
	db.put("regions", {"id": "r_bm", "name": "Hắc Thị Vực", "holder": "s_tv", "places": ["p_42"]})
	db.put("places", _make_city_place("p_42", "Thu Trì Thành", "r_bm", "s_tv", [], 42))

	var s: GameSession = TestFixtures.minimal_session(8211, db, gd)
	s.year = 1205
	s.season = 1
	s.player.location_id = "p_42"
	s.player.home_id = "p_42"
	s.player.linh_thach = 50000
	s.sync_player()

	# Seed heat = 4 at year 1203 -> at year 1205 effective decayed heat is 2 (4 - 2*1),
	# WITHOUT mutating WorldDB during read-only shadow_desk_view / fence_quote (ADR-0006)!
	var p_rec: Dictionary = db.get_record("people", s.player.id)
	p_rec["thien_xu_heat"] = 4
	p_rec["thien_xu_heat_last_decay_year"] = 1203
	db.put("people", p_rec)

	var art_rng := RandomNumberGenerator.new()
	art_rng.seed = 20261215
	var hot_art := s.items.artifact(art_rng, 2, 2)
	hot_art["id"] = "it_cap_1"
	hot_art["owner_id"] = s.player.id
	hot_art["sect_owner_id"] = "s_tv"
	db.put("items", hot_art)

	var digest_before: String = TestFixtures.state_digest(s)
	var sd: Dictionary = _QueryMarket.shadow_desk_view(s, "p_42")
	assert_eq(TestFixtures.state_digest(s), digest_before, "shadow_desk_view with elapsed heat decay is strictly ADR-0006 pure")
	assert_eq(int(db.peek_record("people", s.player.id).get("thien_xu_heat", -1)), 4, "stored thien_xu_heat untouched by pure read")
	assert_eq(int(sd.get("player_thien_xu_heat", -1)), 2, "shadow_desk_view displays effective decayed heat (4 - 2 = 2)")
	var base_r: float = float(sd.get("base_scandal_risk", 0.0))
	var eff_r: float = float(sd.get("scandal_risk", 0.0))
	assert_near(eff_r - base_r, 0.10, 1e-5, "scandal_risk reflects +0.05 * 2 decayed heat")
	var lots: Array = Array(sd.get("showcase_lots", []))
	assert_true(lots.size() >= 2, "showcase lots populated")
	assert_near(float((lots[0] as Dictionary).get("scandal_risk", 0.0)), eff_r, 1e-5, "showcase lot scandal_risk matches heat-adjusted risk")

	# Swarm P2-1: fence_season_cap candidate remains visible disabled instead of silently disappearing!
	var fcs: Array = Array(sd.get("fence_candidates", []))
	assert_eq(fcs.size(), 1, "fence_season_cap item remains visible in fence_candidates")
	assert_false(bool((fcs[0] as Dictionary).get("ok", true)), "capped fence candidate is marked ok == false")
	assert_eq(str((fcs[0] as Dictionary).get("reason", "")), "fence_season_cap", "capped fence candidate exposes fence_season_cap reason")

	# Opus N2: Loc._enrich_chronicle_params resolves class_key, hub_id/hub_name_vi, and LocaleFormat price.
	var loc_vi := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc_vi.set_locale("vi")
	var enr_vi: Dictionary = loc_vi._enrich_chronicle_params(
		{
			"class_key": "ui.economy.class.pill3",
			"class": "Tier 3 Pill",
			"hub_id": "da_vu_hac_thi",
			"hub_name_en": "Night-Rain Black Market",
			"hub_name_vi": "Dạ Vũ Hắc Thị",
			"hub": "Night-Rain Black Market",
			"price": "1.80",
		},
		Callable()
	)
	assert_eq(str(enr_vi.get("hub", "")), "Dạ Vũ Hắc Thị", "VI chronicle resolves hub_name_vi")
	assert_eq(str(enr_vi.get("price", "")), loc_vi.fmt.format_decimal(1.80, 2), "VI chronicle formats price via LocaleFormat")
	if loc_vi.has_key("ui.economy.class.pill3"):
		assert_eq(str(enr_vi.get("class", "")), loc_vi.t("ui.economy.class.pill3"), "VI chronicle resolves class_key via tr()")
	s.shutdown()
