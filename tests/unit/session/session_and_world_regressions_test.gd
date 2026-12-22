extends DaoTestSuite
## Regression suite covering BUG-0004, BUG-0005, BUG-0006, BUG-0014, BUG-0015,
## BUG-0016, BUG-0017, BUG-0018, BUG-0034, BUG-0039, BUG-0040, BUG-0041, BUG-0051.


func _minimal_world_db(gd: GameData) -> WorldDB:
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"id": "reg_0", "name": "Reg 0", "holder": "sec_0"})
	db.add("places", {
		"id": "pl_0", "name": "Town 0", "kind": "town", "region_id": reg_id,
		"market": true, "sect_id": "sec_0", "holder": "sec_0", "tile": [10, 10],
		"qi": {"density": 1.0, "land_density": 1.0}, "links": [],
	})
	db.add("places", {
		"id": "pl_1", "name": "City 1", "kind": "city", "region_id": reg_id,
		"market": true, "sect_id": "sec_0", "holder": "sec_0", "tile": [12, 10],
		"qi": {"density": 1.0, "land_density": 1.0}, "links": [],
	})
	db.add("sects", {
		"id": "sec_0", "name": "Test Sect", "kind": "great", "status": "active",
		"hq_place_id": "pl_0", "region_id": reg_id, "leader_id": "", "members": [],
		"treasury": 5000.0, "levels": {"holdings": 1}, "wars": [], "attitude": {},
		"grudge": {}, "relation": {}, "truce": {}, "dials": {},
	})
	db.add(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("sec_0"), "sect_id": "sec_0", "place_id": "pl_1",
		"pool_start_of_season": 100000.0,
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:sec_0", "balance": 100000.0})
	db.put(MoneyLedger.TABLE, {"id": "stash:sec_0", "balance": 0.0})
	var _unused = gd
	return db


func _make_char(gd: GameData, cid: String, realm: int, is_pl: bool = false) -> Character:
	var c := Character.new()
	c.id = cid
	c.name = "Char_" + cid
	c.gender = "male"
	c.age = 20.0
	c.alive = true
	c.is_player = is_pl
	c.realm_index = realm
	c.stage = 0
	c.location_id = "pl_0"
	c.linh_can = LinhCan.from_dict({"elements": {"hoa": 60}, "variants": {}})
	for def in gd.thien_phu_defs():
		c.thien_phu[def.id] = 50
	return c


func test_bug0004_province_buildings_proj_sig_post_load_parity() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s1 := TestFixtures.cached_small_session(4242, {
		"mode": "roll", "name": "ProjSigParity", "gender": "male",
		"origin": "gia_toc", "playthrough_mode": "continue", "tribulation_enabled": false,
	})
	for _y in 6:
		if not s1.player.alive:
			break
		if s1.has_pending_event():
			s1.choose(0)
		if s1.has_pending_mercy():
			s1.choose_mercy(false)
		s1.closed_door(1)

	var snap: Dictionary = s1.to_dict(true)
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var load_res: Dictionary = s2.load_dict(snap, false)
	assert_true(bool(load_res.get("ok", false)), "load_dict ok")

	for _k in 3:
		if s1.has_pending_event():
			s1.choose(0)
		if s2.has_pending_event():
			s2.choose(0)
		s1.cultivate(1)
		s2.cultivate(1)

	var m1: float = MoneyLedger.new(s1.db, s1.player).money_in_world()
	var m2: float = MoneyLedger.new(s2.db, s2.player).money_in_world()
	assert_near(m1, m2, 1e-4, "post-load money_in_world parity")
	assert_near(s1.player.tu_vi, s2.player.tu_vi, 1e-4, "post-load player.tu_vi parity")
	for p1 in s1.db.all("places"):
		var pid: String = str(p1.id)
		var p2: Dictionary = s2.db.get_record("places", pid)
		assert_eq(p1.get("qi", {}).get("layer2", {}), p2.get("qi", {}).get("layer2", {}), "place %s qi.layer2 parity" % pid)

	s1.shutdown()
	s2.shutdown()


func test_bug0005_game_session_search_road_encounter_handles_array_tile() -> void:
	var s := cached_small_session(4242, {"mode": "roll", "name": "SearchTile", "gender": "male", "origin": "tan_tu"})
	var enc_lines: Array = s._road_encounter({"tile": [253.0, 249.0], "mode": "search", "danger": 3})
	assert_true(enc_lines is Array, "_road_encounter accepts Array tile cleanly")
	var place: Dictionary = s.db.get_record("places", s.player.location_id)
	place["danger"] = 3
	place["tile"] = [253.0, 249.0]
	s.db.put("places", place)
	if not s.pending_perk_offer.is_empty():
		s.choose_perk(0)
	if s.has_pending_event():
		s.choose(0)
	if s.has_pending_mercy():
		s.choose_mercy(false)
	if s.knowledge != null:
		var led: Dictionary = Discovery.ledger(s.db)
		var slot_id: String = str(led.keys()[0]) if not led.is_empty() else "bug0005_slot"
		s.knowledge.clues.append(
			{
				"id": "bug0005_clue",
				"slot": slot_id,
				"kind": "ruin",
				"region": str(place.get("region_id", "")),
				"quality": 0.7,
			}
		)
	var sr: Dictionary = s.search()
	assert_true(bool(sr.get("ok", false)), "GameSession.search() succeeds with Array tile on place: %s" % str(sr))
	s.shutdown()


func test_bug0006_people_soa_synced_on_in_game_mutations() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s := cached_small_session(4242, {"mode": "roll", "name": "SoaSync", "gender": "male", "origin": "gia_toc"})
	s.db.ensure_people_soa({"gd": gd})

	# 1. _clan_family parent move updates SoA place_idx
	assert_true(s.player.parent_id != "", "precondition: gia_toc player has parent_id")
	var par: Dictionary = s.db.peek_record("people", s.player.parent_id)
	var par_sl: int = int(s.db._person_slot.get(s.player.parent_id, -1))
	assert_true(par_sl >= 0, "precondition: parent has SoA slot")
	var expected_pidx: int = int(s.db._s2_ctx_place_to_idx.get(str(par.get("location_id", "")), -1))
	assert_eq(s.db._s2_place_idx[par_sl], expected_pidx, "parent SoA place_idx matches location_id")

	# 2. WorldMoney._desert updates SoA sect_idx
	var desert_share: float = float(gd.file("sects_members").economy.desert_share)
	var min_mems: int = int(ceil(1.0 / maxf(desert_share, 0.001)))
	var sec_id: String = ""
	var deserter_id: String = ""
	var mems: Array = []
	for sec in s.db.all("sects"):
		if str(sec.get("status", "")) != "active":
			continue
		var cand_id: String = str(sec.id)
		if sec_id == "" and str(sec.get("leader_id", "")) != "":
			sec_id = cand_id
		var cand_mems: Array = []
		for p in s.db.living_raw():
			if str(p.get("sect_id", "")) == cand_id and int(p.get("realm_index", 0)) == 0 and not p.has("cast_key") and not bool(p.get("is_player", false)):
				cand_mems.append(p)
		if cand_mems.size() >= min_mems and str(sec.get("leader_id", "")) != "":
			sec_id = cand_id
			mems = cand_mems
			break
	assert_true(sec_id != "", "precondition: active sect with leader exists")
	var sec_hq: String = str(s.db.get_record("sects", sec_id).get("hq_place_id", s.player.location_id))
	while mems.size() < min_mems:
		var mid: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": sec_hq})
		var mrec: Dictionary = s.db.get_record("people", mid)
		mrec["sect_id"] = sec_id
		mrec["sect_rank"] = "ngoai_mon"
		s.db.put("people", mrec)
		mems.append(mrec)
	s.db.ensure_people_soa({"gd": gd})
	assert_true(mems.size() >= min_mems, "precondition: enough R0 non-cast members for desertion")
	mems.sort_custom(func(a, b): return str(a.id) < str(b.id))
	deserter_id = str(mems[0].id)
	WorldMoney._desert(gd, s.db, mems)
	s.db.ensure_people_soa({})
	var d_sl: int = int(s.db._person_slot.get(deserter_id, -1))
	assert_true(d_sl >= 0, "deserter has SoA slot")
	assert_eq(s.db._s2_sect_idx[d_sl], -1, "WorldMoney._desert cleared _s2_sect_idx to -1")

	# 3. _succeed_leader updates SoA leader flags
	var srec: Dictionary = s.db.get_record("sects", sec_id)
	var old_lid: String = str(srec.get("leader_id", ""))
	assert_true(old_lid != "", "precondition: sect has an active leader")
	var cand_eid: String = s.builds.create_person(s.rng, {"realm_index": 2, "stage": 1, "age": 60.0, "location_id": sec_hq})
	var cand_erec: Dictionary = s.db.get_record("people", cand_eid)
	cand_erec["sect_id"] = sec_id
	cand_erec["sect_rank"] = "truong_lao"
	s.db.put("people", cand_erec)
	s.db.ensure_people_soa({"gd": gd})
	var old_lrec: Dictionary = s.db.get_record("people", old_lid)
	var old_sl: int = int(s.db._person_slot.get(old_lid, -1))
	assert_true(old_sl >= 0, "precondition: old leader has SoA slot")
	var heir_id: String = s.ticker._succeed_leader(old_lrec)
	assert_true(heir_id != "", "precondition: _succeed_leader selected an heir")
	s.db.ensure_people_soa({})
	var heir_sl: int = int(s.db._person_slot.get(heir_id, -1))
	assert_true(heir_sl >= 0, "precondition: heir has SoA slot")
	assert_eq(int(s.db._s2_flags[old_sl]) & WorldDB.S2_FLAG_IS_SECT_LEADER, 0, "old leader flag cleared")
	assert_true((int(s.db._s2_flags[heir_sl]) & WorldDB.S2_FLAG_IS_SECT_LEADER) != 0, "new leader flag set")

	# 4. _end_life marks player dead in SoA immediately
	var pl_sl: int = int(s.db._person_slot.get(s.player.id, -1))
	assert_true(pl_sl >= 0, "precondition: player has SoA slot")
	s._end_life("Test end life")
	assert_eq(int(s.db._s2_flags[pl_sl]) & WorldDB.S2_FLAG_ALIVE, 0, "_end_life clears S2_FLAG_ALIVE")
	s.shutdown()


func test_bug0014_inheritance_player_heir_conserves_money_and_survives_sync_player() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var player := _make_char(gd, "p_master", 1, true)
	player.linh_thach = 50
	db.add("people", player.to_dict())
	db.add("people", {
		"id": "npc_disc", "name": "Disciple", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "stage": 0, "age": 20.0, "location_id": "pl_0", "sect_id": "",
		"master_id": player.id, "linh_thach": 123.5, "equipped": [], "equip_slots": {},
	})
	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	ticker.player = player
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()

	var disc: Dictionary = db.get_record("people", "npc_disc")
	var heir: String = Inheritance.heir_of(db, gd, disc)
	assert_eq(heir, player.id, "player master selected as heir")
	ticker.npc_death(disc, 1, 0, "old_age", "old_age", "", "tick_death", {"a": "npc_disc", "realm": "Luyện Khí", "realm_index": 0})
	var chk: Dictionary = ledger.season_check()
	assert_near(float(chk.get("gap", 99.0)), 0.0, 1e-4, "Formula H conserved on player inheritance (including fractional remainder)")
	assert_eq(player.linh_thach, 173, "player.linh_thach received whole 123 inherited stones")
	# Simulate GameSession.sync_player()
	db.put("people", player.to_dict())
	assert_eq(int(db.get_record("people", player.id).get("linh_thach", -1)), 173, "inherited linh_thach survives sync_player()")


func test_bug0015_pavilion_pawned_item_returns_to_vault_on_cancel_and_unsold() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var c := _make_char(gd, "p_pawn", 2, true)
	c.location_id = "pl_1"
	c.linh_thach = 100
	db.add("people", c.to_dict())
	var items_f := ItemFactory.new(gd)
	var r := rng(77)
	var art: Dictionary = items_f.artifact(r, 2, 2)
	art["owner_id"] = c.id
	art["grade"] = 2
	var aid: String = db.add("items", art)
	var res: Dictionary = MarketPavilion.pawn_item(gd, db, c, "pl_1", aid, 1, {"confirm_all": true}, 0)
	assert_true(bool(res.get("ok", false)), "pawn_item succeeds")
	var pawned_rec: Dictionary = db.get_record("items", aid)
	assert_eq(str(pawned_rec.get("pavilion_source", "")), "pawned", "pawn_item tags pavilion_source as 'pawned'")

	# Cancel auction with newly tagged 'pawned' item
	db.set_owner(pawned_rec, MarketAuctions.auction_owner("auc_test"))
	pawned_rec["consigned"] = true
	pawned_rec["consignor_id"] = ""
	pawned_rec["consigned_auction_id"] = "auc_test"
	db.add("auctions", {
		"id": "auc_test", "place_id": "pl_1", "status": "open",
		"lots": [{"lot_id": "lot_0", "item_id": aid, "consignor_id": "", "reserved_listing_fee": 0}],
	})
	MarketAuctions.cancel_auction(db, "auc_test", null)
	assert_true(db.has_record("items", aid), "pawned item not deleted on cancel_auction")
	assert_eq(str(db.get_record("items", aid).get("owner_id", "")), MarketPavilion.vault_owner("pl_1"), "pawned item returned to vault")

	# Legacy 'pawn' tag backward compatibility
	var leg_art: Dictionary = items_f.artifact(r, 2, 2)
	leg_art["pavilion_source"] = "pawn"
	leg_art["consigned"] = true
	leg_art["consignor_id"] = ""
	leg_art["consigned_auction_id"] = "auc_leg"
	leg_art["owner_id"] = MarketAuctions.auction_owner("auc_leg")
	var lid: String = db.add("items", leg_art)
	db.add("auctions", {
		"id": "auc_leg", "place_id": "pl_1", "status": "open",
		"lots": [{"lot_id": "lot_0", "item_id": lid, "consignor_id": "", "reserved_listing_fee": 0}],
	})
	MarketAuctions.cancel_auction(db, "auc_leg", null)
	assert_true(db.has_record("items", lid), "legacy 'pawn' item preserved on cancel_auction")
	assert_eq(str(db.get_record("items", lid).get("owner_id", "")), MarketPavilion.vault_owner("pl_1"), "legacy 'pawn' item returned to vault")


func test_bug0016_continue_heirloom_retains_non_unique_named_artifact() -> void:
	var s := cached_small_session(4242, {"mode": "roll", "name": "Heirloom", "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"})
	var named_def: Dictionary = game_data().named_items()[0]
	var named_id: String = str(named_def.get("id", ""))
	var art: Dictionary = s.items.named_artifact(named_id, 0)
	art["owner_id"] = s.player.id
	art["unique"] = false
	art["bound"] = false
	art["grade"] = 1
	art["value"] = 1
	var aid: String = s.db.add("items", art)
	for k in 8:
		s.db.add("items", {
			"kind": "material", "template": "linh_thach_khoang", "name": "Mat%d" % k,
			"tier": 2, "value": 999999, "qty": 1, "owner_id": s.player.id,
		})
	var heir_id: String = s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "age": 20.0, "location_id": s.player.location_id})
	var hrec: Dictionary = s.db.get_record("people", heir_id)
	hrec["master_id"] = s.player.id
	s.db.put("people", hrec)
	s._end_life("test")
	s._settle_continue_heir_estate(s.player.id, heir_id)
	var art_after: Dictionary = s.db.get_record("items", aid)
	assert_eq(str(art_after.get("owner_id", "")), heir_id, "non-unique named artifact retained as heirloom by heir")
	s.shutdown()


func test_bug0017_quest_knockout_and_entity_killed_mark_dead_and_cleanup() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var pl := _make_char(gd, "p_qpl", 1, true)
	db.add("people", pl.to_dict())
	var adv := _make_char(gd, "p_adv", 1, false)
	adv.sect_id = "sec_0"
	adv.linh_thach = 40
	adv.natal_item_id = "it_nat"
	adv.beasts = ["b_1"]
	db.add("people", adv.to_dict())
	db.add("people", {"id": "p_succ", "name": "Succ", "alive": true, "is_player": false, "is_beast": false, "realm_index": 0, "stage": 1, "age": 25.0, "location_id": "pl_0", "sect_id": "sec_0", "sect_rank": "noi_mon"})
	db.add("people", {"id": "b_1", "name": "Wolf", "alive": true, "is_beast": true, "owner_id": "p_adv", "is_natal": true, "bond_years": 2.0, "location_id": "pl_0"})
	var srec: Dictionary = db.get_record("sects", "sec_0")
	srec["leader_id"] = "p_adv"
	db.put("sects", srec)
	db.add("items", {"id": "it_claim", "kind": "herb", "template": "ngung_khi_thao", "name": "Herb", "owner_id": MarketAuctions.claim_owner("pl_0", "p_adv"), "qty": 1})
	db.add("world", {"id": InteractionService.LOANS_REC, "items": [{"id": "loan_1", "lender_id": "p_adv", "borrower_id": "p_qpl", "amount": 50, "status": "open", "due_season": 10}]})

	var svc := QuestService.new(gd, db, builds)
	var adv_rec: Dictionary = db.get_record("people", "p_adv")
	svc._kill_adversary_at_knockout(pl, adv_rec, {"id": "q_1", "name": "Duel Quest", "place_id": "pl_0"}, 1200, 0)
	assert_false(db.living_raw().any(func(p): return str(p.id) == "p_adv"), "adversary removed from living_raw()")
	assert_eq(str(adv_rec.get("natal_item_id", "")), "", "adversary natal bond cleared")
	assert_eq(str(db.get_record("people", "b_1").get("owner_id", "")), "", "adversary beast released")
	assert_false(db.has_claim_items("p_adv"), "claim box swept before items_on_death")
	assert_eq(str(db.get_record("sects", "sec_0").get("leader_id", "")), "p_succ", "sect leader succeeded")
	var loan_after: Dictionary = Array(db.get_record("world", InteractionService.LOANS_REC).get("items", []))[0]
	assert_eq(str(loan_after.get("status", "")), "written_off", "open loan written off on adversary death")

	# Also verify on_entity_killed marks dead in WorldDB
	db.add("people", {"id": "p_ent", "name": "Ent", "alive": true, "is_player": false, "is_beast": false, "realm_index": 0, "location_id": "pl_0"})
	svc.on_entity_killed("p_ent", "p_qpl", 1200, 0, {"player": pl})
	assert_false(db.living_raw().any(func(p): return str(p.id) == "p_ent"), "on_entity_killed removes dead NPC from living_raw()")


func test_bug0018_sect_war_losses_full_death_cleanup() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var srec: Dictionary = db.get_record("sects", "sec_0")
	var leader := _make_char(gd, "p_lead", 1, false)
	leader.sect_id = "sec_0"
	leader.sect_rank = "tong_chu"
	leader.natal_item_id = "i_nat"
	leader.beasts = ["b_war"]
	db.add("people", leader.to_dict())
	db.add("people", {"id": "b_war", "name": "Eagle", "alive": true, "is_beast": true, "owner_id": "p_lead", "is_natal": true, "bond_years": 3.0, "location_id": "pl_0"})
	var heir := _make_char(gd, "p_heir", 2, false)
	heir.sect_id = "sec_0"
	heir.sect_rank = "truong_lao"
	db.add("people", heir.to_dict())
	srec["leader_id"] = "p_lead"
	db.put("sects", srec)
	db.add("items", {"id": "i_claim_w", "kind": "herb", "template": "ngung_khi_thao", "name": "ClaimHerb", "owner_id": MarketAuctions.claim_owner("pl_0", "p_lead"), "qty": 1})
	db.add("world", {"id": InteractionService.LOANS_REC, "items": [{"id": "loan_w", "lender_id": "p_lead", "borrower_id": "p_heir", "amount": 25, "status": "open", "due_season": 8}]})

	var money := MoneyLedger.new(db)
	money.open_season()
	var lrec: Dictionary = db.get_record("people", "p_lead")
	SectPolitics._war_losses(gd, db, money, srec, 1.0, 1200, 0, [lrec])
	SectPolitics._drop_fallen_items(db)

	assert_false(bool(lrec.get("alive", true)), "casualty marked dead")
	assert_eq(str(lrec.get("natal_item_id", "")), "", "casualty natal bond cleared")
	assert_eq(str(db.get_record("people", "b_war").get("owner_id", "")), "", "casualty beast released")
	assert_false(db.has_claim_items("p_lead"), "casualty claim box swept")
	assert_eq(str(db.get_record("sects", "sec_0").get("leader_id", "")), "p_heir", "sect leadership succeeded")
	var loan_w: Dictionary = Array(db.get_record("world", InteractionService.LOANS_REC).get("items", []))[0]
	assert_eq(str(loan_w.get("status", "")), "written_off", "casualty loan written off")


func test_bug0034_material_bag_excludes_reserved_consigned_destroyed() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := _make_char(gd, "p_mat", 0, true)
	db.add("people", c.to_dict())
	var mat_id: String = str(gd.materials()[0].id)
	var mat_rar: int = int(gd.material(mat_id).get("rarity", 1))
	db.add("items", {"id": "m_free", "kind": "material", "template": mat_id, "name": "Free", "qty": 2, "owner_id": c.id})
	db.add("items", {"id": "m_res", "kind": "material", "template": mat_id, "name": "Reserved", "qty": 5, "reserved": true, "owner_id": c.id})
	db.add("items", {"id": "m_con", "kind": "material", "template": mat_id, "name": "Consigned", "qty": 4, "consigned": true, "owner_id": c.id})
	db.add("items", {"id": "m_des", "kind": "material", "template": mat_id, "name": "Destroyed", "qty": 3, "destroyed_year": 1200, "owner_id": c.id})

	assert_eq(MaterialBag.count(c, gd, db, mat_rar), 2, "MaterialBag.count excludes reserved, consigned, and destroyed stacks")
	var spent: int = MaterialBag.spend(c, gd, db, mat_rar, 5)
	assert_eq(spent, 2, "MaterialBag.spend only consumes non-reserved free units")
	assert_eq(int(db.get_record("items", "m_res").get("qty", 0)), 5, "reserved stack untouched")
	assert_eq(int(db.get_record("items", "m_con").get("qty", 0)), 4, "consigned stack untouched")
	assert_eq(int(db.get_record("items", "m_des").get("qty", 0)), 3, "destroyed stack untouched")


func test_bug0039_multi_artifact_barter_no_double_slot_allocation() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var player := _make_char(gd, "p_barter", 2, true)
	player.linh_thach = 5000
	db.add("people", player.to_dict())
	var npc := _make_char(gd, "n_barter", 1, false)
	npc.attitude = 80
	npc.linh_thach = 5000.0
	db.add("people", npc.to_dict())

	var items_f := ItemFactory.new(gd)
	var r := rng(99)
	var sw1: Dictionary = items_f.artifact(r, 2, 2, "hoa")
	sw1["slot"] = "weapon"
	sw1["base_id"] = "sword"
	sw1["owner_id"] = player.id
	sw1["value"] = 500
	var id1: String = db.add("items", sw1)
	var sw2: Dictionary = items_f.artifact(r, 2, 2, "hoa")
	sw2["slot"] = "weapon"
	sw2["base_id"] = "sword"
	sw2["owner_id"] = player.id
	sw2["value"] = 500
	var id2: String = db.add("items", sw2)
	var n_art: Dictionary = items_f.artifact(r, 2, 2, "hoa")
	n_art["owner_id"] = npc.id
	n_art["value"] = 100
	var nid: String = db.add("items", n_art)

	var br: Dictionary = MarketBarter.commit_barter(gd, db, player, npc.id, [id1, id2], [nid], "player", 4000, 1200, 0, 99, true, builds)
	assert_true(bool(br.get("ok", false)), "multi-artifact barter commits ok: %s" % str(br.get("reason", "")))
	var npc_after: Dictionary = db.get_record("people", npc.id)
	var eslots: Dictionary = Dictionary(npc_after.get("equip_slots", {}))
	var weapon_count: int = 0
	for k in eslots:
		if str(eslots[k]) == "weapon":
			weapon_count += 1
	assert_true(weapon_count <= 1, "weapon base slot never double-allocated (got %d)" % weapon_count)


func test_bug0040_trade_curio_enforces_outbound_guards_and_natal_confirm() -> void:
	var s := cached_small_session(4242, {"mode": "roll", "name": "CurioGuard", "gender": "male", "origin": "tan_tu"})
	var npc := {}
	for p in s.db.living():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)) and str(p.get("location_id", "")) == s.player.location_id:
			npc = p
			break
	if npc.is_empty():
		npc = s.db.get_record("people", s.builds.create_person(s.rng, {"realm_index": 0, "stage": 0, "location_id": s.player.location_id}))
	npc["attitude"] = 80
	npc["met_player"] = true
	s.db.put("people", npc)
	var trait_id: String = ""
	var trait_kind: String = "personality"
	var kind_by_id: Dictionary = NpcTraits.catalogue(s.gd).kind
	for h in Array(s.gd.file(NpcTraits.FILE).get("verb_hooks", [])):
		if h is Dictionary and str((h as Dictionary).get("id", "")) == "trade_curio":
			trait_id = str((h as Dictionary).get("trait", ""))
			trait_kind = str(kind_by_id.get(trait_id, "lifestyle"))
			break
	assert_true(trait_id != "", "trade_curio trait hook found in npc_traits")
	s.player.npc_traits = {"personality": [], "calling": "", "fate": [], "gained": []}
	if trait_kind in ["personality", "fate", "path", "health"]:
		s.player.npc_traits[trait_kind] = [trait_id]
	else:
		s.player.npc_traits[trait_kind] = trait_id
	s.sync_player()

	for old_it in s.db.items_of(s.player.id):
		s.db.remove("items", str(old_it.get("id", "")))
	s.player.equipped.clear()
	var art_b: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa")
	art_b["owner_id"] = s.player.id; art_b["bound"] = true
	s.db.add("items", art_b)
	var art_q: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa")
	art_q["owner_id"] = s.player.id; art_q["quest_token"] = true
	s.db.add("items", art_q)
	var art_r: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa")
	art_r["owner_id"] = s.player.id; art_r["reserved"] = true
	s.db.add("items", art_r)
	var art_n: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa")
	art_n["owner_id"] = s.player.id
	var nid_item: String = s.db.add("items", art_n)
	s.player.natal_item_id = nid_item
	s.sync_player()

	assert_true(s.interactions._pick_curio(s.player, "").is_empty(), "_pick_curio excludes bound, quest_token, reserved, and natal_item_id")
	var opts: Array = s.interactions._verb_options("trade_curio", s.player, s.sheet(), npc, s.season_index(), s.knowledge)
	assert_true(opts.is_empty(), "_verb_options('trade_curio') excludes all guarded curios")

	if trait_id != "":
		var r_no_conf: Dictionary = s.interact(str(npc.id), "trade_curio", {"item_id": nid_item})
		assert_false(bool(r_no_conf.get("ok", false)), "trade_curio rejects natal_item_id without confirm_natal")
		assert_true(bool(r_no_conf.get("needs_confirm", false)), "trade_curio requests natal confirmation")
		assert_eq(s.player.natal_item_id, nid_item, "natal_item_id preserved on refusal")
		var r_conf: Dictionary = s.interact(str(npc.id), "trade_curio", {"item_id": nid_item, "confirm_natal": true})
		assert_true(bool(r_conf.get("ok", false)), "trade_curio succeeds with confirm_natal=true")
		assert_eq(s.player.natal_item_id, "", "natal_item_id severed after confirmed trade_curio")
	s.shutdown()


func test_bug0041_game_query_person_verbs_matches_outbound_and_offer_filters() -> void:
	var s := cached_small_session(4242, {"mode": "roll", "name": "QuerySync", "gender": "male", "origin": "tan_tu"})
	var npc_id: String = s.builds.create_person(s.rng, {"realm_index": 1, "stage": 0, "location_id": s.player.location_id})
	var npc: Dictionary = s.db.get_record("people", npc_id)
	npc["attitude"] = 80
	npc["met_player"] = true
	var pouch_herb := s.items.herb("ngung_khi_thao", 10.0)
	pouch_herb["owner_id"] = npc_id
	var pouch_id: String = s.db.add("items", pouch_herb)
	npc["talisman_pouch"] = [pouch_id]
	s.db.put("people", npc)

	var bound_art: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa")
	bound_art["owner_id"] = s.player.id
	bound_art["bound"] = true
	var bid: String = s.db.add("items", bound_art)

	var pv: Dictionary = GameQuery.person_verbs(s, npc_id)
	var gift_ids: Array = Array(pv.get("giftable_items", [])).map(func(x): return str(x.id))
	var sell_ids: Array = Array(pv.get("player_sellable", [])).map(func(x): return str(x.id))
	var shown_ids: Array = Array(Dictionary(pv.get("trade_preview", {})).get("shown", [])).map(func(x): return str(x.id))
	assert_false(gift_ids.has(bid), "bound item excluded from giftable_items")
	assert_false(sell_ids.has(bid), "bound item excluded from player_sellable")
	assert_false(shown_ids.has(pouch_id), "NPC talisman_pouch item excluded from trade_preview")
	s.shutdown()


func test_bug0051_character_natal_attuned_this_season_is_transient() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := _make_char(gd, "p_nat", 1, true)
	var art: Dictionary = ItemFactory.new(gd).artifact(rng(51), 1, 2, "hoa")
	art["owner_id"] = c.id
	var aid: String = db.add("items", art)
	c.equipped.append(aid)
	c.natal_item_id = aid
	c.natal_seasons = 0
	c.natal_attuned_this_season = true

	var d: Dictionary = c.to_dict()
	assert_false(d.has("natal_attuned_this_season"), "to_dict omits intentional transient natal_attuned_this_season")
	var restored := Character.from_dict(d)
	assert_false(restored.natal_attuned_this_season, "from_dict defaults transient natal_attuned_this_season to false")


func test_world_sim_backend_geo_cache_invalidates_on_site_and_map_mutations() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s := TestFixtures.cached_small_session(4242, {
		"mode": "roll", "name": "GeoCacheParity", "gender": "male",
		"origin": "tong_mon", "playthrough_mode": "one_life", "tribulation_enabled": false,
	})

	if WorldSimBackend.is_native_available():
		var cached_a: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, s.db)
		assert_false(cached_a.is_empty(), "pack_world_geo_cached returns geo bundle")
		var cached_b: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, s.db)
		assert_true(is_same(cached_a, cached_b), "repeated call hits _geo_cache")

		ProvinceBuildings.invalidate_sites(s.db)
		var cached_c: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, s.db)
		assert_false(is_same(cached_a, cached_c), "ProvinceBuildings.invalidate_sites invalidates WorldSimBackend geo cache")

		var sects: Array = s.db.all("sects")
		var target_place: Dictionary = {}
		var site_fallback: Dictionary = {}
		var terr_fallback: Dictionary = {}
		for pl in s.db.all("places"):
			if not (pl is Dictionary):
				continue
			var pd: Dictionary = pl as Dictionary
			if not pd.has("territory"):
				continue
			if terr_fallback.is_empty():
				terr_fallback = pd
			if pd.get("site") is Dictionary:
				if site_fallback.is_empty():
					site_fallback = pd
				if float((pd["site"] as Dictionary).get("base_output", 0.0)) > 0.0:
					target_place = pd
					break
		if target_place.is_empty():
			target_place = site_fallback if not site_fallback.is_empty() else terr_fallback
		if not target_place.is_empty() and sects.size() >= 2:
			var cur_t: String = str(target_place.get("territory", ""))
			var new_t: String = str(sects[0].id) if str(sects[0].id) != cur_t else str(sects[1].id)
			var transferred: bool = MapChange.transfer(s.db, str(target_place.id), new_t, 1200, 0, "test_transfer")
			assert_true(transferred, "MapChange.transfer ok")
			var cached_d: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, s.db)
			assert_true(is_same(cached_c, cached_d), "MapChange.transfer delta-patches cached NativeWorldGeo in place")
			var fresh_d: Dictionary = WorldSimBackend.bake_world_geo(gd, s.db)
			assert_false(fresh_d.is_empty(), "fresh bake_world_geo succeeds after MapChange.transfer")
			var cached_geo: RefCounted = cached_d["geo"] as RefCounted
			var fresh_geo: RefCounted = fresh_d["geo"] as RefCounted
			assert_eq(
				int(cached_geo.call(&"get_province_count")),
				int(fresh_geo.call(&"get_province_count")),
				"patched geo province count matches fresh bake"
			)
			assert_eq(
				cached_d["terr_names"] as PackedStringArray,
				cached_geo.call(&"get_territory_names") as PackedStringArray,
				"cached bundle terr_names stays synced with NativeWorldGeo"
			)
			var c_sites: Array = cached_d["site_places"] as Array
			var f_sites: Array = fresh_d["site_places"] as Array
			assert_eq(c_sites.size(), f_sites.size(), "patched site_places count matches fresh bake")
			var n_sites: int = c_sites.size()
			var n_regs: int = (cached_d["reg_recs"] as Array).size()
			var target_idx: int = -1
			var probe_res := PackedFloat64Array(); probe_res.resize(n_sites)
			var probe_hst := PackedByteArray(); probe_hst.resize(n_sites); probe_hst.fill(2)
			var probe_scar := PackedFloat64Array(); probe_scar.resize(n_sites); probe_scar.fill(1.0)
			var probe_w := PackedFloat64Array(); probe_w.resize(n_sites); probe_w.fill(1.0)
			var probe_wp := PackedFloat64Array(); probe_wp.resize(n_sites)
			var probe_sp := PackedInt32Array(); probe_sp.resize(n_sites); probe_sp.fill(0)
			var unit_pi := PackedFloat64Array(); unit_pi.resize(n_regs); unit_pi.fill(1.0)
			for si in n_sites:
				var sd: Dictionary = c_sites[si] as Dictionary
				assert_eq(str(sd.get("id", "")), str((f_sites[si] as Dictionary).get("id", "")), "site order matches fresh bake")
				var s_rec: Dictionary = sd.get("site", {}) as Dictionary
				probe_res[si] = maxf(1.0, float(s_rec.get("reserve_max", 100.0)))
				probe_wp[si] = 10.0 + float(si)
				if str(sd.get("id", "")) == str(target_place.id):
					target_idx = si
			var probe_params := {
				"advance": false,
				"reg_pi_herb": unit_pi, "reg_pi_ore": unit_pi, "reg_pi_beast": unit_pi, "reg_pi_spec": unit_pi,
				"site_reserve": probe_res, "site_holder_state": probe_hst, "site_scar": probe_scar,
				"site_works_prod": probe_wp, "site_spoils": probe_sp, "site_settle_w": probe_w,
			}
			var c_mp: Dictionary = WorldSimBackend.step_map_production(cached_geo, probe_params)
			var f_mp: Dictionary = WorldSimBackend.step_map_production(fresh_geo, probe_params)
			assert_eq(c_mp["site_last_output"], f_mp["site_last_output"], "patched site_last_output matches fresh bake")
			assert_eq(c_mp["reg_prod_res"], f_mp["reg_prod_res"], "patched reg_prod_res matches fresh bake")
			var extract_terr_map := func(bundle: Dictionary, mp_out: Dictionary) -> Dictionary:
				var tn: PackedStringArray = bundle["terr_names"] as PackedStringArray
				var rn: PackedStringArray = bundle["res_names"] as PackedStringArray
				var tpr: PackedFloat64Array = mp_out["terr_prod_res"] as PackedFloat64Array
				var n_r: int = rn.size()
				var out_map: Dictionary = {}
				for ti in tn.size():
					var row: Dictionary = {}
					var base: int = ti * n_r
					for rk in n_r:
						var v: float = tpr[base + rk]
						if v != 0.0:
							row[rn[rk]] = v
					if not row.is_empty():
						out_map[tn[ti]] = row
				return out_map
			assert_eq(
				extract_terr_map.call(cached_d, c_mp),
				extract_terr_map.call(fresh_d, f_mp),
				"patched territory production attribution is bit-identical to fresh bake"
			)
			if target_idx >= 0:
				var iso_wp := PackedFloat64Array(); iso_wp.resize(n_sites); iso_wp.fill(-1.0)
				iso_wp[target_idx] = 100.0
				probe_params["site_works_prod"] = iso_wp
				var c_iso: Dictionary = extract_terr_map.call(cached_d, WorldSimBackend.step_map_production(cached_geo, probe_params))
				var f_iso: Dictionary = extract_terr_map.call(fresh_d, WorldSimBackend.step_map_production(fresh_geo, probe_params))
				assert_eq(c_iso, f_iso, "single-site patched territory attribution matches fresh bake")
				if target_place.get("site") is Dictionary and float((target_place["site"] as Dictionary).get("base_output", 0.0)) > 0.0:
					assert_eq(c_iso.size(), 1, "transferred site attributes output to exactly one territory")
					assert_true(c_iso.has(new_t), "transferred site attributes output to new territory %s" % new_t)

	s.shutdown()


func test_json_float_roundtrip_preserves_capabilities_and_talisman_fields() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var pid: String = db.add("people", {
		"name": "CapNpc", "alive": true, "is_player": false, "realm_index": 2,
		"capabilities": [16, 3], "tree_nodes": [187, 775],
	})
	var json_text: String = JSON.stringify(db.to_dict())
	var parsed: Variant = JSON.parse_string(json_text)
	assert_true(parsed is Dictionary, "WorldDB JSON roundtrip parsed as Dictionary")
	var db2 := WorldDB.from_dict(parsed as Dictionary, false)
	var rec2: Dictionary = db2.get_record("people", pid)
	var caps2: Array = rec2.get("capabilities", [])
	assert_eq(typeof(caps2[0]), TYPE_INT, "WorldDB.from_dict normalizes capabilities elements to TYPE_INT")
	assert_true(caps2.has(16), "normalized capabilities supports exact .has(16)")
	var tn2: Array = rec2.get("tree_nodes", [])
	assert_eq(typeof(tn2[0]), TYPE_INT, "WorldDB.from_dict normalizes tree_nodes elements to TYPE_INT")

	# Raw float capability array must still work in companion auction eval & natal rate
	var raw_npc: Dictionary = {
		"realm_index": 2, "capabilities": [16.0], "beasts": ["b1", "b2"],
		"thien_phu": {"than_hon": 66.0}, "linh_can": {"elements": {"hoa": 74.0}},
	}
	var egg: Dictionary = {"kind": "beast_egg", "realm_index": 2, "element": "hoa", "tags": []}
	var ev: Dictionary = Market.evaluate_companion_offer(gd, null, raw_npc, egg)
	assert_true(bool(ev.get("eligible", false)), "float [16.0] capability grants extra beast slots in companion offer eval")

	var natal_s: int = Refinery.natal_seasons_eff({
		"natal_item_id": "i1", "natal_paused": false, "natal_base_seasons": 10,
		"natal_anchor_season": 100, "capabilities": [3.0],
	}, 105)
	assert_eq(natal_s, 20, "float [3.0] capability still grants 2x natal speed")

	# JSON TYPE_FLOAT numbers on Phu Bao / talismans must not wipe quality/rarity or overwrite stored value
	var item_db := WorldDB.new()
	var item_factory := ItemFactory.new(gd)
	var tid: String = item_db.add("items", {
		"kind": "talisman", "is_phu_bao": true, "template": "pb_t2", "tier": 2,
		"rarity": 1, "max_charges": 3, "charges": 2, "sealed_l4_pts": 15,
		"blind_auto_arm": true, "default_guard": "own_health_pct <= 50",
		"qty": 1, "quality": 2, "bound": false, "reserved": false, "origin_market": "",
		"v_q0": 6300, "value": 1800,
	})
	var item_json: Dictionary = JSON.parse_string(JSON.stringify(item_db.to_dict())) as Dictionary
	var item_db2 := WorldDB.from_dict(item_json, false)
	Talismans.migrate_legacy_talisman_items(gd, item_db2, item_factory)
	var migrated_it: Dictionary = item_db2.get_record("items", tid)
	assert_eq(int(migrated_it.get("quality", -1)), 2, "Phu Bao quality preserved across JSON float roundtrip")
	assert_eq(int(migrated_it.get("rarity", -1)), 1, "Phu Bao rarity preserved across JSON float roundtrip")
	assert_eq(int(migrated_it.get("value", -1)), 1800, "Phu Bao value preserved across JSON float roundtrip")
	assert_eq(typeof(migrated_it.get("value")), TYPE_INT, "Phu Bao value coerced back to TYPE_INT")


func test_cr2_new_game_wires_ticker_player_for_live_inheritance() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	var init_res: Dictionary = s.new_game(2091, {
		"mode": "roll", "name": "LiveHeir", "gender": "male",
		"origin": "tan_tu", "playthrough_mode": "one_life", "tribulation_enabled": false,
	})
	assert_true(bool(init_res.get("ok", false)), "new_game ok")
	assert_true(s.ticker != null, "ticker created")
	assert_true(is_same(s.ticker.player, s.player), "new_game wires ticker.player to newly created player")

	var lt_before: int = s.player.linh_thach
	var disc_id: String = s.db.add("people", {
		"name": "TestDisciple", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "stage": 0, "age": 20.0, "location_id": s.player.location_id,
		"sect_id": "", "master_id": s.player.id, "linh_thach": 85.0,
		"equipped": [], "equip_slots": {},
	})
	var disc: Dictionary = s.db.get_record("people", disc_id)
	s.ticker.npc_death(disc, s.year, s.season, "old_age", "old_age", "", "tick_death", {"a": disc_id, "realm": "Luyện Khí", "realm_index": 0})
	assert_eq(s.player.linh_thach, lt_before + 85, "live ticker.player receives inherited linh_thach without manual rewiring")
	s.shutdown()


func test_pf1_shutdown_evicts_all_db_caches() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s := TestFixtures.cached_small_session(4242, {
		"mode": "roll", "name": "EvictCheck", "gender": "male",
		"origin": "tong_mon", "playthrough_mode": "one_life", "tribulation_enabled": false,
	})
	if not s.pending_perk_offer.is_empty():
		s.choose_perk(0)
	if s.has_pending_event():
		s.choose(0)
	s.cultivate(1)

	var db_id: int = s.db.get_instance_id()
	# Populate any caches not guaranteed to be touched in a 1-season turn so eviction covers all owners.
	GreatProjects._pending_shocks[db_id] = [{"kind": "test"}]
	var any_place: Dictionary = s.db.all("places")[0] as Dictionary
	var any_prov: Dictionary = s.db.peek_record("provinces", str(any_place.get("province_id", "")))
	GreatProjects._eligible_kinds_cached(gd, s.db, any_place, any_prov)
	MarketAuctions._ensure_place_cache(s.db)
	MarketAuctions._ensure_active_auctions(s.db)
	var sample_npc: Dictionary = {}
	for p in s.db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			sample_npc = p
			break
	if not sample_npc.is_empty():
		MarketEval._npc_build_tags_cached(gd, s.db, sample_npc, null)
		var sm: Dictionary = MarketEval._slot_meta_for(gd, s.tree)
		MarketEval._get_fast_base_assign(gd, s.db, sample_npc, sm, {})
	SectPolitics._for_db = db_id
	SectPolitics._site_v_db = db_id
	SectPolitics._mat_db_id = db_id
	SectPolitics._in_season_db = db_id
	MapChange.season(s.db, s.year, s.season, str(s.seed_value))
	EventConditions.set_season_cast_cache(s.db, {"ck_evict_test": sample_npc})
	EventConditions._rebuild_db_cast_index(s.db, db_id, s.db.count("people"))

	s.shutdown()

	assert_false(WorldSimBackend._geo_cache.has(db_id), "WorldSimBackend._geo_cache evicted")
	assert_false(BuildGenerator._power_cache_by_db.has(db_id), "BuildGenerator._power_cache_by_db evicted")
	assert_false(WorldTicker._settled_cache.has(db_id), "WorldTicker._settled_cache evicted")
	assert_false(Provinces._order.has(db_id), "Provinces._order evicted")
	assert_false(Provinces._prov_meta.has(db_id), "Provinces._prov_meta evicted")
	assert_false(Provinces._econ_cache.has(db_id), "Provinces._econ_cache evicted")
	assert_false(Provinces._own_flat_cache.has(db_id), "Provinces._own_flat_cache evicted")
	assert_false(ProvinceBuildings._proj_sig.has(db_id), "ProvinceBuildings._proj_sig evicted")
	assert_false(ProvinceBuildings._provs_by_payer_cache.has(db_id), "ProvinceBuildings._provs_by_payer_cache evicted")
	assert_false(WorldEconomy._markets_cache.has(db_id), "WorldEconomy._markets_cache evicted")
	assert_false(WorldEconomy._place_region_cache.has(db_id), "WorldEconomy._place_region_cache evicted")
	assert_false(SectWorks._payer_prod_cache.has(db_id), "SectWorks._payer_prod_cache evicted")
	assert_false(TalentPlace._n_eff_cache.has(db_id), "TalentPlace._n_eff_cache evicted")
	assert_false(TalentPlace._n_eff_slots_cache.has(db_id), "TalentPlace._n_eff_slots_cache evicted")
	assert_false(TalentPlace._place_q_arr_world.has(db_id), "TalentPlace._place_q_arr_world evicted")
	assert_false(WorldMoney._mine_places_cache.has(db_id), "WorldMoney._mine_places_cache evicted")
	assert_false(WorldMoney._site_places_cache.has(db_id), "WorldMoney._site_places_cache evicted")
	assert_false(InteractionService._dirty_interaction_seeded.has(db_id), "InteractionService._dirty_interaction_seeded evicted")
	assert_false(MapProduction._prod_places_cache.has(db_id), "MapProduction._prod_places_cache evicted")
	assert_false(GreatProjects._pending_shocks.has(db_id), "GreatProjects._pending_shocks evicted")
	assert_false(GreatProjects._place_elig_cache.has(db_id), "GreatProjects._place_elig_cache evicted")
	assert_false(MarketAuctions._place_cache_db_id == db_id, "MarketAuctions place cache evicted")
	assert_false(MarketAuctions._active_auc_db_id == db_id, "MarketAuctions active-auction cache evicted")
	assert_false(MarketEval._npc_tags_by_db.has(db_id), "MarketEval._npc_tags_by_db evicted")
	assert_false(MarketEval._base_assign_by_db.has(db_id), "MarketEval._base_assign_by_db evicted")
	assert_false(SectPolitics._for_db == db_id, "SectPolitics._for_db evicted")
	assert_false(SectPolitics._site_v_db == db_id, "SectPolitics._site_v_db evicted")
	assert_false(SectPolitics._mat_db_id == db_id, "SectPolitics._mat_db_id evicted")
	assert_false(SectPolitics._in_season_db == db_id, "SectPolitics._in_season_db evicted")
	assert_false(MapChange._cycle_db_id == db_id, "MapChange._cycle_db_id evicted")
	assert_false(EventConditions._db_cast_season_db_id == db_id, "EventConditions._db_cast_season_db_id evicted")
	assert_false(EventConditions._db_cast_season_active, "EventConditions._db_cast_season_active cleared")
	assert_false(EventConditions._db_cast_cache_id == db_id, "EventConditions._db_cast_cache_id evicted")


func test_cr3_off_thread_cache_eviction_queue_and_main_thread_flush() -> void:
	var fake_db_id: int = 987654321
	GreatProjects._pending_shocks[fake_db_id] = [{"kind": "off_thread_test"}]
	SectPolitics._for_db = fake_db_id
	MapChange._cycle_db_id = fake_db_id
	EventConditions._db_cast_season_db_id = fake_db_id
	EventConditions._db_cast_season_map = {"ck": {"id": "p1"}}
	EventConditions._db_cast_season_active = true
	EventConditions._db_cast_cache_id = fake_db_id
	EventConditions._db_cast_people_count = 1
	EventConditions._db_cast_pid_by_key = {"ck": "p1"}

	var worker := Thread.new()
	worker.start(func() -> void:
		GameSession._evict_db_caches(fake_db_id)
		GameSession.enqueue_cache_eviction(fake_db_id)
		GameSession.flush_pending_cache_evictions()
	)
	worker.wait_to_finish()

	assert_true(GreatProjects._pending_shocks.has(fake_db_id), "off-thread eviction deferred until main-thread flush")
	assert_eq(SectPolitics._for_db, fake_db_id, "SectPolitics cache untouched off-thread")
	assert_eq(MapChange._cycle_db_id, fake_db_id, "MapChange cache untouched off-thread")
	assert_eq(EventConditions._db_cast_cache_id, fake_db_id, "EventConditions cache untouched off-thread")

	GameQuery.flush_pending_cache_evictions()

	assert_false(GreatProjects._pending_shocks.has(fake_db_id), "GreatProjects cache evicted on main-thread flush")
	assert_false(SectPolitics._for_db == fake_db_id, "SectPolitics cache evicted on main-thread flush")
	assert_false(MapChange._cycle_db_id == fake_db_id, "MapChange cache evicted on main-thread flush")
	assert_false(EventConditions._db_cast_season_db_id == fake_db_id, "EventConditions season cache evicted on main-thread flush")
	assert_false(EventConditions._db_cast_season_active, "EventConditions season active cleared on main-thread flush")
	assert_false(EventConditions._db_cast_cache_id == fake_db_id, "EventConditions cast index evicted on main-thread flush")


func test_pf1_market_eval_collector_or_heir_fit_no_soa_dirty() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var master := _make_char(gd, "npc_m", 2, false)
	var disc := _make_char(gd, "npc_d", 1, false)
	db.add("people", master.to_dict())
	db.add("people", disc.to_dict())
	db.add("ties", {
		"id": "t_md", "a": master.id, "b": disc.id,
		"pin": {"su_do": master.id},
	})
	var art: Dictionary = ItemFactory.new(gd).artifact(rng(101), 1, 2, "hoa")
	art["owner_id"] = "pl_0"
	db.add("items", art)

	db.ensure_people_soa({"gd": gd})
	var disc_sl: int = int(db._person_slot.get(disc.id, -1))
	assert_true(disc_sl >= 0, "disciple has SoA slot")
	assert_eq(db._s2_dirty[disc_sl], 0, "disciple starts clean in SoA")
	assert_true(db._s2_dirty_queue.is_empty(), "SoA dirty queue starts empty")

	var mrec: Dictionary = db.peek_record("people", master.id)
	var fit: bool = MarketEval.is_collector_or_heir_fit(gd, db, mrec, art, null, null, null, builds)
	assert_true(fit, "master qualifies via living disciple fit")
	assert_eq(db._s2_dirty[disc_sl], 0, "is_collector_or_heir_fit does not dirty disciple SoA slot")
	assert_true(db._s2_dirty_queue.is_empty(), "is_collector_or_heir_fit leaves SoA dirty queue empty")


func test_cr2_settle_death_fractional_player_heir_remainder_split() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var player := _make_char(gd, "p_heir", 1, true)
	player.linh_thach = 50
	db.add("people", player.to_dict())
	var dead_id: String = db.add("people", {
		"id": "npc_frac", "name": "FracNpc", "alive": true, "is_player": false, "is_beast": false,
		"realm_index": 0, "stage": 0, "age": 20.0, "location_id": "pl_0", "sect_id": "",
		"master_id": player.id, "linh_thach": 100.8, "equipped": [], "equip_slots": {},
	})
	var ledger := MoneyLedger.new(db, player)
	ledger.open_season()
	var dead: Dictionary = db.get_record("people", dead_id)

	WorldMoney.settle_death(gd, db, ledger, dead, player.id)

	var lost_frac: float = float(gd.file(WorldEconomy.FILE).money.lost_frac)
	assert_eq(player.linh_thach, 150, "player receives exact whole 100 stones")
	assert_near(float(dead.get("linh_thach", -1.0)), 0.0, 1e-6, "dead NPC purse fully drained")
	var expected_stash: float = 0.8 * (1.0 - lost_frac)
	assert_near(ledger.balance("stash:sec_0"), expected_stash, 1e-5, "stash receives (1 - lost_frac) of 0.8 fractional remainder, not 0")
	var chk: Dictionary = ledger.season_check()
	assert_near(float(chk.get("gap", 99.0)), 0.0, 1e-5, "Formula H conserved on fractional player-heir remainder")


func test_cr2_world_db_normalizes_way_nodes_open_floats() -> void:
	var db := WorldDB.new()
	var pid: String = db.add("people", {
		"name": "WayNpc", "alive": true, "is_player": false, "realm_index": 2,
		"way_nodes_open": {"kiem": [1, 4, 9], "hoa": [2]},
	})
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(db.to_dict())) as Dictionary
	var db2 := WorldDB.from_dict(parsed, false)
	var rec2: Dictionary = db2.get_record("people", pid)
	var wno: Dictionary = rec2.get("way_nodes_open", {})
	var kiem_arr: Array = wno.get("kiem", [])
	assert_eq(kiem_arr.size(), 3, "way_nodes_open.kiem preserved")
	assert_eq(typeof(kiem_arr[0]), TYPE_INT, "way_nodes_open.kiem[0] normalized to TYPE_INT")
	assert_eq(typeof(kiem_arr[2]), TYPE_INT, "way_nodes_open.kiem[2] normalized to TYPE_INT")
	assert_true(kiem_arr.has(4), "normalized way_nodes_open supports exact .has(4)")


func test_pf1_s11_prunes_old_settled_auctions_respecting_claims() -> void:
	var gd: GameData = game_data()
	var db := _minimal_world_db(gd)
	var ticker := WorldTicker.new(gd, db, BuildGenerator.new(gd, TestFixtures.tree(), db))
	db.add("auctions", {"id": "c_old_settled", "place_id": "pl_0", "status": "settled", "fire_season": 10, "settled_season": 10, "lots": []})
	db.add("auctions", {"id": "c_recent_settled", "place_id": "pl_0", "status": "settled", "fire_season": 15, "settled_season": 15, "lots": []})
	db.add("auctions", {"id": "c_old_cancelled", "place_id": "pl_0", "status": "cancelled", "fire_season": 10, "lots": []})
	db.add("auctions", {"id": "c_old_claimed", "place_id": "pl_1", "status": "settled", "fire_season": 10, "settled_season": 10, "lots": []})
	db.add("auctions", {"id": "c_active_open", "place_id": "pl_0", "status": "open", "fire_season": 10, "lots": []})
	db.add("items", {"id": "i_claim_hold", "kind": "artifact", "owner_id": MarketAuctions.claim_owner("pl_1", "p_test")})

	var pruned: int = ticker._prune_old_auctions(20)
	assert_eq(pruned, 2, "pruned exact 2 old unclaimed settled/cancelled auctions")
	assert_false(db.has_record("auctions", "c_old_settled"), "old settled auction pruned")
	assert_false(db.has_record("auctions", "c_old_cancelled"), "old cancelled auction pruned")
	assert_true(db.has_record("auctions", "c_recent_settled"), "recent settled auction within 8-season window kept")
	assert_true(db.has_record("auctions", "c_old_claimed"), "old auction at venue with pending Claim Box item kept")
	assert_true(db.has_record("auctions", "c_active_open"), "active open auction kept")


func _setup_tinh_that_outsider_session(seed_v: int, realm_index: int, level_override: int = -1) -> GameSession:
	var gd: GameData = game_data()
	var db: WorldDB = _minimal_world_db(gd)
	db.put(Provinces.TABLE, {
		"id": "prov_0", "name": "Test Province", "kind": "settlement", "region_id": "reg_0",
		"seat_place": "pl_0", "seat_kind": "town", "places": ["pl_0", "pl_1"],
		"buildings": [], "modifiers": [], "own_value": {}, "production_value": {}, "production_class": {},
		"population": 5.0, "infra_old": 0.0, "road_tiles": 1, "river_tiles": 0, "goods_fixed": false,
	})
	db.get_record("places", "pl_0")["province_id"] = "prov_0"
	db.get_record("places", "pl_0")["market"] = false
	db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id("sec_0"))["classes"] = {}
	var st_max: int = maxi(1, GreatProjects.stage_count(gd, "tinh_that"))
	var gp_rec: Dictionary = GreatProjects.make_record(
		"pl_0", 901, "prov_0", "tinh_that", st_max,
		{"standing_state": GreatProjects.STANDING_INTACT, "refinement": 1}
	)
	db.put(GreatProjects.TABLE, gp_rec)
	var s: GameSession = track_session(TestFixtures.minimal_session(seed_v, db, gd))
	s.player.sect_id = ""
	s.player.location_id = "pl_0"
	s.player.home_id = "pl_0"
	s.player.realm_index = realm_index
	var r_def: Dictionary = gd.realm(realm_index)
	s.player.stage = int(r_def.get("stages", 3)) - 1
	s.player.level = level_override if level_override > 0 else int(Ladder.band(gd, realm_index)[1])
	s.player.level_peak = s.player.level
	s.player.tu_vi = CultivationRules.level_requirement(s.player, gd) + 10.0
	s.player.vitality = 1.0
	s.sync_player()
	return s


func _give_breakthrough_pill(s: GameSession, next_realm_idx: int) -> Dictionary:
	var nxt: Dictionary = s.gd.realm(next_realm_idx)
	var tag: String = str(nxt.entry_requirement.item_tag)
	var rec: Dictionary = Advisor.recipe_for_tag(s.gd, tag)
	var pill_id: String = s.db.add("items", {
		"name": str(rec.get("name", "Test Breakthrough Pill")),
		"kind": "pill",
		"template": str(rec.get("id", "")),
		"tags": [tag],
		"quality": 2,
		"qty": 1,
		"owner_id": s.player.id,
	})
	return s.db.get_record("items", pill_id)


func _make_ascension_mock_fight(standing_log: Array) -> Callable:
	return func(req: FightRequest) -> FightResult:
		standing_log.append(bool(req.a.formation_standing))
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		fr.seconds = 5.0
		fr.a_end = FighterEnd.new()
		fr.a_end.health = 1000.0
		fr.a_end.health_max = 1000.0
		fr.a_end.linh_luc = 1000.0
		fr.a_end.linh_luc_base = 1000.0
		return fr


func test_gp_tinh_that_breakthrough_fee_gating_and_ledger_conservation() -> void:
	var gd: GameData = game_data()

	# 1. Unaffordable purse (< outsider fee): preview & action both exclude tinh_that bonus, charge 0, conserve ledger.
	var s_poor: GameSession = _setup_tinh_that_outsider_session(7312, 0)
	s_poor.tribulation_enabled = false
	var pill_poor: Dictionary = _give_breakthrough_pill(s_poor, 1)
	var gp_info: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, s_poor.db, s_poor.player, "pl_0")
	assert_true(bool(gp_info.active), "tinh_that pavilion is active at sect-held pl_0")
	var fee: int = int(gp_info.fee)
	assert_true(fee > 0, "outsider incurs a positive tinh_that per-use fee")
	var base_chance: float = CultivationRules.breakthrough_chance(
		s_poor.player, gd, s_poor.sheet(), int(pill_poor.quality), false, null, "pl_0"
	).total
	var gp_chance: float = CultivationRules.breakthrough_chance(
		s_poor.player, gd, s_poor.sheet(), int(pill_poor.quality), false, s_poor.db, "pl_0"
	).total
	assert_true(gp_chance > base_chance, "tinh_that lifts breakthrough chance when active")

	s_poor.player.linh_thach = fee - 1
	s_poor.sync_player()
	var led_poor := MoneyLedger.new(s_poor.db, s_poor.player)
	led_poor.open_season()
	var prev_poor: Dictionary = s_poor.breakthrough_preview()
	assert_false(bool(prev_poor.get("gp_pavilion_active", true)), "preview disables tinh_that when purse < fee")
	assert_eq(int(prev_poor.get("gp_fee", -1)), 0, "preview reports gp_fee == 0 when unaffordable")
	assert_near(float(prev_poor.get("chance", -1.0)), base_chance, 1e-6, "preview excludes tinh_that bonus when unaffordable")

	var res_poor: Dictionary = s_poor.breakthrough(false, false, false)
	assert_true(bool(res_poor.get("ok", false)), "unaffordable breakthrough still resolves without GP pavilion")
	assert_false(bool(res_poor.get("gp_pavilion_used", true)), "action does not grant GP pavilion when purse < fee")
	assert_eq(int(res_poor.get("gp_fee_paid", -1)), 0, "gp_fee_paid == 0 when unaffordable")
	assert_near(float(res_poor.get("chance", -1.0)), base_chance, 1e-6, "zero free GP perk leakage when purse < fee")
	assert_eq(s_poor.player.linh_thach, fee - 1, "unaffordable purse is untouched")
	assert_near(float(led_poor.season_check().gap), 0.0, 1e-5, "MoneyLedger conservation gap == 0 (unaffordable breakthrough)")

	# 2. Affordable purse (>= outsider fee): preview & action apply tinh_that bonus, deduct exact fee, credit sect treasury.
	var s_aff: GameSession = _setup_tinh_that_outsider_session(7312, 0)
	s_aff.tribulation_enabled = false
	_give_breakthrough_pill(s_aff, 1)
	var start_lt: int = fee + 250
	s_aff.player.linh_thach = start_lt
	s_aff.sync_player()
	var led_aff := MoneyLedger.new(s_aff.db, s_aff.player)
	led_aff.open_season()
	var prev_aff: Dictionary = s_aff.breakthrough_preview()
	assert_true(bool(prev_aff.get("gp_pavilion_active", false)), "preview enables tinh_that when purse >= fee")
	assert_eq(int(prev_aff.get("gp_fee", -1)), fee, "preview reports exact outsider fee")
	assert_near(float(prev_aff.get("chance", -1.0)), gp_chance, 1e-6, "preview includes tinh_that bonus when affordable")

	var res_aff: Dictionary = s_aff.breakthrough(false, false, false)
	assert_true(bool(res_aff.get("ok", false)), "affordable breakthrough succeeds")
	assert_true(bool(res_aff.get("gp_pavilion_used", false)), "action applies GP pavilion when fee paid")
	assert_eq(int(res_aff.get("gp_fee_paid", -1)), fee, "gp_fee_paid equals exact outsider fee")
	assert_near(float(res_aff.get("chance", -1.0)), gp_chance, 1e-6, "action applies exact tinh_that breakthrough bonus")
	assert_eq(start_lt - s_aff.player.linh_thach, fee, "exact purse delta == exact GP fee paid")
	var treas_delta: float = (
		float(s_aff.db.get_record("sects", "sec_0").treasury)
		- float(s_poor.db.get_record("sects", "sec_0").treasury)
	)
	assert_near(treas_delta, float(fee), 1e-4, "sect treasury delta vs unaffordable twin equals exact GP fee")
	assert_near(float(led_aff.season_check().gap), 0.0, 1e-5, "MoneyLedger conservation gap == 0 (affordable breakthrough)")

	# 3. Failed payment guard (unresolvable holder slot): charge_per_use_perk_fee returns ok=false -> GP bonus revoked!
	var s_bad: GameSession = _setup_tinh_that_outsider_session(7312, 0)
	s_bad.tribulation_enabled = false
	_give_breakthrough_pill(s_bad, 1)
	s_bad.db.get_record("places", "pl_0")["holder"] = "sec_missing"
	s_bad.db.get_record("places", "pl_0")["sect_id"] = "sec_missing"
	s_bad.db.get_record("regions", "reg_0")["holder"] = "sec_missing"
	s_bad.player.linh_thach = fee + 500
	s_bad.sync_player()
	var led_bad := MoneyLedger.new(s_bad.db, s_bad.player)
	led_bad.open_season()
	var res_bad: Dictionary = s_bad.breakthrough(false, false, false)
	assert_true(bool(res_bad.get("ok", false)), "breakthrough resolves safely when GP fee transfer fails")
	assert_false(bool(res_bad.get("gp_pavilion_used", true)), "failed GP charge revokes tinh_that bonus")
	assert_eq(int(res_bad.get("gp_fee_paid", -1)), 0, "failed GP charge reports gp_fee_paid == 0")
	assert_near(float(res_bad.get("chance", -1.0)), base_chance, 1e-6, "zero free GP perk when charge_per_use_perk_fee fails")
	assert_eq(s_bad.player.linh_thach, fee + 500, "purse untouched when GP fee transfer fails")
	assert_near(float(led_bad.season_check().gap), 0.0, 1e-5, "MoneyLedger conservation gap == 0 on failed GP transfer")


func test_gp_tinh_that_ascension_fee_diagram_reservation_and_ledger_conservation() -> void:
	var gd: GameData = game_data()
	var top_realm: int = gd.realms().size() - 1
	var cap_lv: int = int(gd.ladder().level_cap)
	var diagram_rec: Dictionary = {
		"id": "fx_asc_ring",
		"grade": 2,
		"nodes": [
			{"polarity": "+", "rule": {"type": "mod", "key": "art_speed_pct", "value": 10.0}, "node_score": 1.0},
			{"polarity": "+", "rule": {"type": "mod", "key": "art_speed_pct", "value": 10.0}, "node_score": 1.0},
			{"polarity": "+", "rule": {"type": "mod", "key": "art_speed_pct", "value": 10.0}, "node_score": 1.0},
		],
		"links": [],
		"reserve_share": 0.12,
	}
	var equip_diagram := func(s: GameSession) -> int:
		var item_id: String = s.db.add("items", {
			"name": "Ascension Ring",
			"kind": "diagram",
			"diagram_id": "fx_asc_ring",
			"grade": 2,
			"owner_id": s.player.id,
		})
		s.player.skills["tran_phap"] = {"level": 3, "xp": 0.0}
		s.player.diagram = {
			"id": "fx_asc_ring",
			"item_id": item_id,
			"record": diagram_rec.duplicate(true),
			"level": 3,
			"placement": [],
			"lay": true,
		}
		s.player.diagram_preset_foreseen = s.player.diagram.duplicate(true)
		s.sync_player()
		return Diagrams.fuel(gd, Diagrams.open_count(diagram_rec, 3), 2, 3, top_realm)

	# Probe live outsider fee & diagram lay fuel at Lv 110 pinnacle.
	var s_probe: GameSession = _setup_tinh_that_outsider_session(8038, top_realm, cap_lv)
	var gp_info: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, s_probe.db, s_probe.player, "pl_0")
	var fee: int = int(gp_info.fee)
	var fuel: int = int(equip_diagram.call(s_probe))
	assert_true(bool(gp_info.active) and fee > 0, "pinnacle outsider incurs positive tinh_that fee")
	assert_true(fuel > 0, "laid ascension diagram incurs positive fuel cost")

	# Subcase A: purse < fee and purse < fuel -> neither GP sanctuary nor laid diagram applies; delta == 0.
	var s_poor: GameSession = _setup_tinh_that_outsider_session(8038, top_realm, cap_lv)
	s_poor.tribulation_enabled = true
	s_poor.playthrough_mode = KarmicRules.MODE_CONTINUE
	equip_diagram.call(s_poor)
	var poor_lt: int = mini(fee, fuel) - 1
	s_poor.player.linh_thach = maxi(0, poor_lt)
	s_poor.sync_player()
	var led_poor := MoneyLedger.new(s_poor.db, s_poor.player)
	led_poor.open_season()
	var treas_poor_0: float = float(s_poor.db.get_record("sects", "sec_0").treasury)
	var standing_poor: Array = []
	s_poor.tribulation_fight_fn = _make_ascension_mock_fight(standing_poor)
	var r_poor: Dictionary = s_poor.attempt_ascension()
	assert_true(bool(r_poor.get("ok", false)), "unaffordable Ascension completes")
	assert_near(float(r_poor.get("sanctuary_prep_mult", 0.0)), 1.0, 1e-6, "unaffordable purse gets zero GP sanctuary bonus")
	assert_eq(int(r_poor.get("gp_fee_paid", -1)), 0, "unaffordable purse reports gp_fee_paid == 0")
	assert_false(standing_poor.has(true), "unaffordable purse does not lay diagram for free")
	assert_eq(s_poor.player.linh_thach, maxi(0, poor_lt), "unaffordable purse delta == 0")
	assert_near(float(s_poor.db.get_record("sects", "sec_0").treasury), treas_poor_0, 1e-6, "sect treasury untouched when unaffordable")
	assert_near(float(led_poor.season_check().gap), 0.0, 1e-5, "MoneyLedger gap == 0 (unaffordable Ascension)")

	# Subcase B: fee <= purse < fee + fuel -> GP sanctuary applies & pays fee, diagram is NOT laid (no double-spend).
	var s_split: GameSession = _setup_tinh_that_outsider_session(8038, top_realm, cap_lv)
	s_split.tribulation_enabled = true
	s_split.playthrough_mode = KarmicRules.MODE_CONTINUE
	equip_diagram.call(s_split)
	var split_lt: int = fee + fuel - 1
	s_split.player.linh_thach = split_lt
	s_split.sync_player()
	var led_split := MoneyLedger.new(s_split.db, s_split.player)
	led_split.open_season()
	var treas_split_0: float = float(s_split.db.get_record("sects", "sec_0").treasury)
	var standing_split: Array = []
	s_split.tribulation_fight_fn = _make_ascension_mock_fight(standing_split)
	var r_split: Dictionary = s_split.attempt_ascension()
	assert_true(bool(r_split.get("ok", false)), "split-budget Ascension completes")
	assert_true(float(r_split.get("sanctuary_prep_mult", 1.0)) > 1.0, "sanctuary perk applies when purse >= fee")
	assert_eq(int(r_split.get("gp_fee_paid", -1)), fee, "gp_fee_paid == exact outsider fee")
	assert_false(standing_split.has(true), "diagram falls back to carried instead of double-spending reserved sanctuary fee")
	assert_eq(split_lt - s_split.player.linh_thach, fee, "exact purse delta == fee only (zero unpaid diagram fuel)")
	assert_near(float(s_split.db.get_record("sects", "sec_0").treasury) - treas_split_0, float(fee), 1e-4, "sect treasury receives exact fee")
	assert_near(float(led_split.season_check().gap), 0.0, 1e-5, "MoneyLedger gap == 0 (split-budget Ascension)")

	# Subcase C: purse >= fee + fuel -> BOTH GP sanctuary AND laid diagram apply; exact delta == fee + fuel.
	var s_full: GameSession = _setup_tinh_that_outsider_session(8038, top_realm, cap_lv)
	s_full.tribulation_enabled = true
	s_full.playthrough_mode = KarmicRules.MODE_CONTINUE
	equip_diagram.call(s_full)
	var full_lt: int = fee + fuel + 500
	s_full.player.linh_thach = full_lt
	s_full.sync_player()
	var led_full := MoneyLedger.new(s_full.db, s_full.player)
	led_full.open_season()
	var treas_full_0: float = float(s_full.db.get_record("sects", "sec_0").treasury)
	var standing_full: Array = []
	s_full.tribulation_fight_fn = _make_ascension_mock_fight(standing_full)
	var r_full: Dictionary = s_full.attempt_ascension()
	assert_true(bool(r_full.get("ok", false)), "full-budget Ascension completes")
	assert_true(float(r_full.get("sanctuary_prep_mult", 1.0)) > 1.0, "sanctuary perk applies when purse >= fee + fuel")
	assert_eq(int(r_full.get("gp_fee_paid", -1)), fee, "gp_fee_paid == exact outsider fee")
	assert_true(standing_full.size() > 0 and not standing_full.has(false), "diagram lays on every wave when purse >= fee + fuel")
	assert_eq(full_lt - s_full.player.linh_thach, fee + fuel, "exact purse delta == fee + diagram fuel")
	assert_near(float(s_full.db.get_record("sects", "sec_0").treasury) - treas_full_0, float(fee), 1e-4, "sect treasury receives exact fee")
	assert_near(float(led_full.season_check().gap), 0.0, 1e-5, "MoneyLedger gap == 0 (full-budget Ascension)")
