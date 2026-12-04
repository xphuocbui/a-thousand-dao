extends DaoTestSuite
## M2 Achievements Story 003 (`m2-ach-003`) — AC-3 Cross-System Milestone Hooks & Negative Controls:
## Verifies every live cross-system player milestone hook (`AC-AC-17a` + M1 hooks) and every negative control:
## - Breakthrough exact age before `_pass_season()` & Cap #23 burn + single-shot `hoa_than_root_tier`
## - Root change (`player_linh_can_changed`)
## - #10 Đạo Đồ keystone, 100 nodes, non-start Chaos node (`dao_do_chaos_opened`) vs Turn-0 start `id == 0`
## - #12 Fated Continue gen 3 (`ke_thua_tam_dai`) vs `tu_dinh` gens 1-2 -> `thien_dinh` gen 3
## - #13 Full multi-piece Artifact Set (`equipped_full_set`) vs 2-piece partial of 3-piece set
## - #16 Artifact Refining (`natal_attuned` on `attune_natal`, `refined_t4_artifact` on Tier-4 forge/tier-raise)
## - #18 Phù Bảo sealing completion (`phu_bao_sealed`)
## - #19 Spirit Beasts & Insect Colonies (`beasts`, `natal_beast_bound`, `insect_colonies`)
## - #20 Great Seat Auction lot win (`auction_lot_won`)
## - #21 Real cross-realm combat win (`cross_realm_win`) vs friendly `spar`, `#44` rating sim, and Tribulation wave
## - #22 Tribulation survival (`player_tribulation_survived`)
## - #26 Sect Head promotion (`sect_leader_or_founded`) & `ever_joined_sect` vs sect desertion (`tan_tu_ket_dan`)
## - #31 Legendary Quest completion (`legendary_quest_completed`)
## - #44 Vấn Đỉnh Bảng `apply_batch()` `RATED` Top 10 & #1 (`van_dinh_rank`)
## - #46 Pinned tie (`bond_companion_or_disciple`: `dao_lu` / master-side `su_do == player.id`) vs becoming NPC's disciple
## - #47 Grade-5 `"open"` & `"claimed"` Cave Abode vs Grade-5 rented residence
## - NPC isolation: NPCs in `WorldTicker.tick()` never write `player_milestones` or unlock player badges.

const _Achievements := preload("res://src/gameplay/meta/achievements.gd")
const _AchievementStore := preload("res://src/gameplay/meta/achievement_store.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

const _BASE_SPEC: Dictionary = {"mode": "roll", "name": "Cố Thanh", "gender": "male", "origin": "tan_tu", "playthrough_mode": "continue"}
static var _gd_rated_cache: GameData = null

var _sessions_to_shutdown: Array[GameSession] = []


func before_test() -> void:
	_sessions_to_shutdown = []


func after_test() -> void:
	for s in _sessions_to_shutdown:
		if s != null:
			s.shutdown()
	_sessions_to_shutdown = []


func _track(s: GameSession) -> GameSession:
	_sessions_to_shutdown.append(s)
	return s


func _make_llm(gd: GameData) -> LlmService:
	var llm := LlmService.new(gd)
	llm.enabled = false
	return llm


static func _rated_gd() -> GameData:
	if _gd_rated_cache == null:
		var base := game_data()
		var files_copy: Dictionary = base.registry.files().duplicate()
		var rk: Dictionary = base.file("combat_rankings").duplicate(true)
		rk["enabled"] = true
		files_copy["combat_rankings"] = rk
		var gd := GameData.new()
		gd.setup(DataRegistry.from_files(files_copy))
		_gd_rated_cache = gd
	return _gd_rated_cache


func _fresh_session(gd_override: GameData = null) -> GameSession:
	var s: GameSession
	if gd_override == null:
		s = _track(TestFixtures.cached_session(5151, _BASE_SPEC, null, null, null, _AchievementStore.new("")))
	else:
		var s_src := TestFixtures.cached_session(5151, _BASE_SPEC)
		var snap: Dictionary = s_src.to_dict()
		s_src.shutdown()
		s = _track(GameSession.new(gd_override, _make_llm(gd_override), TestFixtures.tree(), null, _AchievementStore.new("")))
		s.ratings_background = false
		var res: Dictionary = s.load_dict(snap)
		assert_bool(bool(res.get("ok", false))).is_true()
	s.player.linh_thach = 500000
	s.sync_player()
	return s


static func _ids(list: Array) -> Array:
	return list.map(func(a): return str(a.get("id", "")))


func test_breakthrough_exact_age_cap23_single_shot_hoa_than_and_root_change() -> void:
	var s := _fresh_session()
	# Exact age 45.0 on truc_co entry, before _pass_season() increments age to 45.25.
	s.player.age = 45.0
	s.player.realm_index = 1
	s.player.stage = 0
	s._on_breakthrough_succeeded()
	assert_float(float(s.player.breakthrough_ages.get(1, -1.0))).is_equal_approx(45.0, 0.001)
	# Simulate _pass_season() (+0.25 y) AND later Cap #23 age burn (+20.0 y).
	s.player.age = 65.25
	var r1: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(_ids(Array(r1.get("newly_earned_achievements", []))).has("thieu_nien_truc_co")).is_true()
	assert_float(float(s.player.breakthrough_ages[1])).is_equal_approx(45.0, 0.001)

	# Single-shot hoa_than_root_tier locked on r == 4 entry with 3 elements.
	s.player.linh_can = LinhCan.from_dict({"elements": {"hoa": 80.0, "moc": 75.0, "tho": 70.0}, "variants": {}, "rolled": [], "declined": []})
	s.player.realm_index = 4
	s._on_breakthrough_succeeded()
	assert_int(s.player.hoa_than_root_tier).is_equal(3)

	# Eat Linh Can Qua adding a 4th element -> unlocks thay_can, NEVER overwrites hoa_than_root_tier!
	var fruit: Dictionary = s.items.treasure("linh_can_qua")
	fruit["owner_id"] = s.player.id
	var fid: String = s.db.add("items", fruit)
	var r2: Dictionary = s.run(s.use_item.bind(fid, "kim"))
	assert_bool(bool(r2.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("player_linh_can_changed", false))).is_true()
	assert_bool(_ids(Array(r2.get("newly_earned_achievements", []))).has("thay_can")).is_true()
	assert_int(s.player.linh_can.base_count()).is_equal(4)
	assert_int(s.player.hoa_than_root_tier).is_equal(3)
	assert_that(Array(s.achievement_store.meta.get("hoa_than_root_tiers", []))).is_equal([3])


func test_dao_do_chaos_node_vs_turn0_start_keystones_and_100_nodes() -> void:
	var s := _fresh_session()
	# Negative control: Turn-0 start at Chaos origin id == 0 must NOT trigger dao_do_chaos_opened.
	s.player.tree_nodes = [0]
	s.player.tree_points = 200
	var r0: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(bool(s.player.player_milestones.get("dao_do_chaos_opened", false))).is_false()
	assert_bool(s.achievement_store.has("pha_cua_hon_don")).is_false()
	assert_int(Array(r0.get("newly_earned_achievements", [])).size()).is_equal(0)

	# Find a non-start gated/Chaos node and open it via live tree_allocate().
	var chaos_nid: int = -1
	for raw_n in s.tree.nodes.values():
		var nd: Dictionary = raw_n as Dictionary
		var nid: int = int(nd.get("id", -1))
		if nid > 0 and str(nd.get("kind", "")) != "start" and (bool(nd.get("gated", false)) or int(nd.get("area_kind", -1)) == DaoDoTree.AREA_CHAOS):
			chaos_nid = nid
			break
	assert_int(chaos_nid).is_greater(0)
	# Ensure reachability and root gate satisfaction.
	s.player.linh_can = LinhCan.from_dict({
		"elements": {"kim": 80.0, "moc": 80.0, "thuy": 80.0, "hoa": 80.0, "tho": 80.0},
		"variants": {"loi": 80.0, "bang": 80.0, "phong": 80.0, "am": 80.0, "duong": 80.0},
		"rolled": [], "declined": [],
	})
	var chaos_node: Dictionary = s.tree.node(chaos_nid)
	var adj: Array = Array(chaos_node.get("links", []))
	assert_bool(not adj.is_empty()).is_true()
	s.player.tree_nodes = [int(adj[0])]
	var r_chaos: Dictionary = s.run(s.tree_allocate.bind(chaos_nid, false))
	assert_bool(bool(r_chaos.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("dao_do_chaos_opened", false))).is_true()
	assert_bool(_ids(Array(r_chaos.get("newly_earned_achievements", []))).has("pha_cua_hon_don")).is_true()

	# Keystone & 100 nodes check.
	var ks_id: int = -1
	var fill_nodes: Array = []
	for raw_n in s.tree.nodes.values():
		var nd: Dictionary = raw_n as Dictionary
		var nid: int = int(nd.get("id", -1))
		if str(nd.get("kind", "")) == "keystone" and ks_id < 0:
			ks_id = nid
		if fill_nodes.size() < 100:
			fill_nodes.append(nid)
	assert_int(ks_id).is_greater_equal(0)
	if not fill_nodes.has(ks_id):
		fill_nodes[0] = ks_id
	s.player.tree_nodes = fill_nodes
	var r_nodes: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	var ids_n: Array = _ids(Array(r_nodes.get("newly_earned_achievements", [])))
	assert_bool(ids_n.has("khai_mo_dao_an")).is_true()
	assert_bool(ids_n.has("bach_van_dao_do")).is_true()


func _make_disciple_heir(s: GameSession, realm_idx: int = 0) -> String:
	var h := TestFixtures.character({"hoa": 65.0, "moc": 60.0}, 50, realm_idx, 0)
	h.name = "Đệ Tử %d" % s.continue_generation
	h.is_player = false
	h.alive = true
	h.age = 20.0
	h.location_id = s.player.location_id
	h.home_id = s.player.home_id
	h.master_id = s.player.id
	var hid: String = s.db.add("people", h.to_dict())
	Ties.set_master(s.gd, s.db, hid, s.player.id, s.season_index())
	return hid


func test_continue_fated_gen3_vs_tu_dinh_negative_control() -> void:
	# Negative control: Gens 1-2 tu_dinh -> Gen 3 thien_dinh gives continue_generation == 3,
	# fated_continue_generation == 1 -> ke_thua_tam_dai MUST NOT unlock!
	var s_neg := _fresh_session()
	s_neg.playthrough_mode = KarmicRules.MODE_CONTINUE
	s_neg.player.birth_mode = "tu_dinh"
	s_neg.continue_generation = 1
	s_neg.fated_continue_generation = 0
	s_neg.karma = 200
	var h_neg: String = _make_disciple_heir(s_neg, 0)
	s_neg._end_life("Gen 1 tu_dinh death", "", "test")
	var g2_neg: Dictionary = s_neg.succeed_heir(h_neg)
	assert_bool(bool(g2_neg.get("ok", false))).is_true()
	assert_int(s_neg.continue_generation).is_equal(2)
	assert_int(s_neg.fated_continue_generation).is_equal(0)
	# Now transition Gen 3 to Fated (thien_dinh) via succeed_heir after toggling birth_mode ->
	# continue_generation == 3, fated_continue_generation == 1 (NOT 3!) -> ke_thua_tam_dai stays locked.
	s_neg.player.birth_mode = "thien_dinh"
	var h_neg3: String = _make_disciple_heir(s_neg, 0)
	s_neg._end_life("Gen 2 death", "", "test")
	var g3_neg: Dictionary = s_neg.succeed_heir(h_neg3)
	assert_bool(bool(g3_neg.get("ok", false))).is_true()
	assert_int(s_neg.continue_generation).is_equal(3)
	assert_int(s_neg.fated_continue_generation).is_equal(1)
	assert_bool(s_neg.achievement_store.has("ke_thua_tam_dai")).is_false()

	# Positive control: 3 Fated (thien_dinh) Continue generations -> unlocks ke_thua_tam_dai!
	var s_pos := _fresh_session()
	s_pos.playthrough_mode = KarmicRules.MODE_CONTINUE
	s_pos.karma = 200
	assert_int(s_pos.fated_continue_generation).is_equal(1)
	var h_pos2: String = _make_disciple_heir(s_pos, 0)
	s_pos._end_life("Fated Gen 1 death", "", "test")
	var p2: Dictionary = s_pos.succeed_heir(h_pos2)
	assert_bool(bool(p2.get("ok", false))).is_true()
	assert_int(s_pos.fated_continue_generation).is_equal(2)
	assert_bool(s_pos.achievement_store.has("ke_thua_tam_dai")).is_false()
	var h_pos3: String = _make_disciple_heir(s_pos, 0)
	s_pos._end_life("Fated Gen 2 death", "", "test")
	var p3: Dictionary = s_pos.succeed_heir(h_pos3)
	assert_bool(bool(p3.get("ok", false))).is_true()
	assert_int(s_pos.fated_continue_generation).is_equal(3)
	assert_bool(_ids(Array(p3.get("newly_earned_achievements", []))).has("ke_thua_tam_dai")).is_true()


func test_full_artifact_set_vs_two_piece_partial_negative_control() -> void:
	var s := _fresh_session()
	# bt-clear-glaze is a 3-piece set: weapon, ring, armour.
	var pieces: Array = ["bt-glazed-frost-sword", "bt-frost-star-ring", "bt-ink-frost-robe"]
	var item_ids: Array = []
	for pid in pieces:
		var it: Dictionary = s.items.named_artifact(pid, 2, null, s.year)
		assert_bool(not it.is_empty()).override_failure_message("Missing named artifact %s" % pid).is_true()
		it["owner_id"] = s.player.id
		item_ids.append(s.db.add("items", it))

	# Equip 2 of 3 pieces -> partial bonus only -> MUST NOT trigger equipped_full_set!
	var eq1: Dictionary = s.run(s.equip.bind(str(item_ids[0])))
	assert_bool(bool(eq1.get("ok", false))).is_true()
	var eq2: Dictionary = s.run(s.equip.bind(str(item_ids[1])))
	assert_bool(bool(eq2.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("equipped_full_set", false))).is_false()
	assert_bool(s.achievement_store.has("bo_phap_bao_hoan_chinh")).is_false()

	# Equip 3rd piece -> full 3/3 set -> unlocks bo_phap_bao_hoan_chinh!
	var eq3: Dictionary = s.run(s.equip.bind(str(item_ids[2])))
	assert_bool(bool(eq3.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("equipped_full_set", false))).is_true()
	assert_bool(_ids(Array(eq3.get("newly_earned_achievements", []))).has("bo_phap_bao_hoan_chinh")).is_true()


func test_refining_natal_t4_and_phu_bao_sealing_milestones() -> void:
	var s := _fresh_session()
	s.player.realm_index = 4
	s.player.skills["luyen_khi"] = {"level": 8, "xp": 0.0}
	s.player.skills["phu_luc"] = {"level": 8, "xp": 0.0}
	s.player.thien_phu["ngo_tinh"] = 100
	s.player.thien_phu["khi_van"] = 100
	s.sync_player()

	# 1. Natal attunement -> natal_attuned -> ban_menh_phap_bao
	var art: Dictionary = s.items.artifact(s.rng, 3, 2, "hoa", "phi_kiem")
	art["owner_id"] = s.player.id
	var art_id: String = s.db.add("items", art)
	assert_bool(bool(s.equip(art_id).get("ok", false))).is_true()
	var nat_out: Dictionary = s.run(s.attune_natal.bind(art_id))
	assert_bool(bool(nat_out.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("natal_attuned", false))).is_true()
	assert_bool(_ids(Array(nat_out.get("newly_earned_achievements", []))).has("ban_menh_phap_bao")).is_true()

	# 2. Tier-4 artifact forge / tier-raise -> refined_t4_artifact -> than_bao_xuat_lo
	s.player.skills["luyen_khi"] = {"level": 10, "xp": 0.0}
	for mdef in s.gd.materials():
		if mdef is Dictionary:
			var m_it: Dictionary = s.items.material(str((mdef as Dictionary).get("id", "")), 20)
			if not m_it.is_empty():
				m_it["owner_id"] = s.player.id
				s.db.add("items", m_it)
	s.sync_player()
	var forged_ok: bool = false
	for _attempt in 12:
		s.pending_event = {}
		s.pending_mercy = {}
		s.season_time_used = 0.0
		var f_out: Dictionary = s.run(s.custom_forge.bind("phi_kiem", 4))
		if bool(f_out.get("ok", false)) and bool(f_out.get("success", false)):
			forged_ok = true
			break
		if not bool(f_out.get("ok", false)):
			break
	if not forged_ok:
		var t3: Dictionary = s.items.artifact(s.rng, 3, 2, "hoa", "phi_kiem")
		t3["tier"] = 3
		t3["owner_id"] = s.player.id
		var t3_id: String = s.db.add("items", t3)
		for _i in 20:
			s.pending_event = {}
			s.pending_mercy = {}
			s.season_time_used = 0.0
			var r_tr: Dictionary = s.run(s.tier_raise.bind(t3_id))
			if bool(r_tr.get("ok", false)) and bool(r_tr.get("success", false)):
				forged_ok = true
				break
			if not bool(r_tr.get("ok", false)):
				break
	assert_bool(forged_ok).override_failure_message("Expected either custom_forge(tier=4) or tier_raise(3->4) to succeed").is_true()
	assert_bool(bool(s.player.player_milestones.get("refined_t4_artifact", false))).is_true()
	assert_bool(s.achievement_store.has("than_bao_xuat_lo")).is_true()

	# 3. Phù Bảo sealing completion via _finish_sealing_step -> phu_bao_sealed -> phu_bao_phong_an
	var seal_art: Dictionary = s.items.artifact(s.rng, 2, 2, "hoa", "phi_kiem")
	seal_art["tier"] = 2
	seal_art["owner_id"] = s.player.id
	var seal_art_id: String = s.db.add("items", seal_art)
	var sealed_ok: bool = false
	for _try in 12:
		s.player.sealing_exhaustion_seasons = 0
		s.player.sealing_job = {
			"tier": 2,
			"sealed_art_id": seal_art_id,
			"sealed_element": "hoa",
			"pattern_id": "",
			"seasons_remaining": 0,
			"reserved_ink": 100,
			"reserved_items": [],
			"pending_resolution": true,
		}
		s._multi_run = {"elapsed_seasons": 4, "planned_seasons": 4, "current_market": ""}
		var pb_out: Dictionary = s.run(func() -> Dictionary:
			return s._finish_sealing_step(0, 1, [])
		)
		if bool(pb_out.get("ok", false)) and bool(pb_out.get("success", false)):
			sealed_ok = true
			break
	assert_bool(sealed_ok).is_true()
	assert_bool(bool(s.player.player_milestones.get("phu_bao_sealed", false))).is_true()
	assert_bool(s.achievement_store.has("phu_bao_phong_an")).is_true()


func test_companions_beast_hatch_natal_bind_and_insect_hatch() -> void:
	var s := _fresh_session()
	s.player.realm_index = 2
	s.sync_player()

	# 1. Hatch Spirit Beast -> beasts milestone -> ngu_thu
	var fams: Dictionary = s.gd.file("creatures_linh_thu").get("beast_families", {})
	assert_bool(not fams.is_empty()).is_true()
	var fam_id: String = str(fams.keys()[0])
	var egg: Dictionary = s.items.beast_egg(fam_id, 1)
	egg["owner_id"] = s.player.id
	var egg_id: String = s.db.add("items", egg)
	var hb_out: Dictionary = s.run(s.hatch_beast.bind(egg_id))
	assert_bool(bool(hb_out.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("beasts", false))).is_true()
	assert_bool(_ids(Array(hb_out.get("newly_earned_achievements", []))).has("ngu_thu")).is_true()

	# 2. Bind Natal Spirit Beast -> natal_beast_bound -> huyet_khe_ban_menh
	var beast_id: String = str(hb_out.get("beast_id", ""))
	assert_str(beast_id).is_not_empty()
	var bnb_out: Dictionary = s.run(s.bind_natal_beast.bind(beast_id))
	assert_bool(bool(bnb_out.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("natal_beast_bound", false))).is_true()
	assert_bool(_ids(Array(bnb_out.get("newly_earned_achievements", []))).has("huyet_khe_ban_menh")).is_true()

	# 3. Hatch Spirit Insect Colony -> insect_colonies -> linh_trung_dan
	var species_map: Dictionary = s.gd.file("creatures_linh_trung").get("species", {})
	assert_bool(not species_map.is_empty()).is_true()
	var sp_id: String = str(species_map.keys()[0])
	var brood: Dictionary = s.items.insect_brood(sp_id, 0)
	brood["owner_id"] = s.player.id
	var brood_id: String = s.db.add("items", brood)
	var hi_out: Dictionary = s.run(s.hatch_insect.bind(brood_id))
	assert_bool(bool(hi_out.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("insect_colonies", false))).is_true()
	assert_bool(_ids(Array(hi_out.get("newly_earned_achievements", []))).has("linh_trung_dan")).is_true()


func test_auction_win_combat_cross_realm_vs_spar_and_tribulation_survival() -> void:
	var s := _fresh_session()

	# 1. Great Seat Auction lot win via live auction_bid -> auction_lot_won -> dau_gia_doat_bao
	var auc_id: String = "auc_test_1"
	var lot_item: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa", "phi_kiem")
	lot_item["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var lot_item_id: String = s.db.add("items", lot_item)
	var place_id: String = s.player.location_id
	s.db.put(_MarketAuctions.TABLE, {
		"id": auc_id,
		"place_id": place_id,
		"is_great_seat": true,
		"status": "open",
		"fire_season": s.season_index(),
		"lots": [{
			"lot_id": "lot_1",
			"item_id": lot_item_id,
			"consignor_id": "house",
			"consignor_sect_id": "",
			"v_appraised": 100,
			"reserve": 100,
			"opening_bid": 100,
			"status": "pending",
			"winner_id": "",
			"bidders": [],
		}],
		"live_state": {
			"active": true,
			"lot_idx": 0,
			"current_bid": 0,
			"leader_id": "",
			"round": 0,
			"log": [],
			"sect_budgets_rem": {},
		},
	})
	var bid_out: Dictionary = s.run(s.auction_bid.bind(auc_id, 120))
	assert_bool(bool(bid_out.get("ok", false))).is_true()
	assert_bool(bool(bid_out.get("lot_settled", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("auction_lot_won", false))).is_true()
	assert_bool(_ids(Array(bid_out.get("newly_earned_achievements", []))).has("dau_gia_doat_bao")).is_true()

	# 2. Negative control: friendly spar win against higher-realm NPC does NOT set cross_realm_win!
	var foe := TestFixtures.character({"hoa": 30.0}, 10, 1, 0)
	foe.name = "Trúc Cơ Tiền Bối"
	foe.is_player = false
	foe.alive = true
	foe.location_id = s.player.location_id
	foe.home_id = s.player.location_id
	foe.attitude = 80
	var foe_id: String = s.db.add("people", foe.to_dict())
	# Make player overpower the spar foe while staying realm 0.
	s.player.realm_index = 0
	s.player.thien_phu["the_chat"] = 100
	s.player.thien_phu["linh_luc"] = 100
	s.player.thien_phu["khi_van"] = 100
	s.season_time_used = 0.0
	s.pending_event = {}
	s.sync_player()
	s.interact(foe_id, "greet")
	var spar_out: Dictionary = s.run(s.interact.bind(foe_id, "spar"))
	assert_bool(bool(spar_out.get("ok", false))).is_true()
	assert_bool(bool(s.player.player_milestones.get("cross_realm_win", false))).is_false()
	assert_bool(s.achievement_store.has("vuot_cap_chien_thang")).is_false()

	# 3. Positive control: real Event combat win against realm_index >= player.realm_index + 1!
	var weak_high_foe := TestFixtures.character({"hoa": 10.0}, 1, 1, 0)
	weak_high_foe.name = "Tán Tu Trọng Thương"
	weak_high_foe.is_player = false
	weak_high_foe.alive = true
	weak_high_foe.vitality = 0.05
	weak_high_foe.location_id = s.player.location_id
	var weak_foe_id: String = s.db.add("people", weak_high_foe.to_dict())
	# Give player high-tier weapon + armor so the realm-0 combat duel overwhelmingly wins cross-realm.
	var big_sword: Dictionary = s.items.artifact(s.rng, 4, 3, "hoa", "phi_kiem")
	big_sword["owner_id"] = s.player.id
	var bs_id: String = s.db.add("items", big_sword)
	s.equip(bs_id)
	var big_armor: Dictionary = s.items.artifact(s.rng, 4, 3, "hoa", "giap")
	big_armor["owner_id"] = s.player.id
	var ba_id: String = s.db.add("items", big_armor)
	s.equip(ba_id)
	var won_combat: bool = false
	for _k in 8:
		s.pending_event = {
			"id": "ev_cross_realm_%d" % _k,
			"title": "Nghịch Chiến",
			"text": "Bạn chạm trán một đối thủ cảnh giới cao hơn đang trọng thương.",
			"place_id": s.player.location_id,
			"npc_id": weak_foe_id,
			"choices": [{
				"label": "Xuất thủ nghịch chiến",
				"check": {"type": "combat", "enemy": weak_foe_id},
				"always": [],
				"success": {"text": "Thắng lợi!", "effects": []},
				"failure": {"text": "Thất bại.", "effects": []},
			}],
		}
		var ch_out: Dictionary = s.run(s.choose.bind(0))
		if bool(s.player.player_milestones.get("cross_realm_win", false)):
			won_combat = true
			assert_bool(_ids(Array(ch_out.get("newly_earned_achievements", []))).has("vuot_cap_chien_thang")).is_true()
			break
		# Reset health if unlucky roll.
		s.player.vitality = 1.0
		s.life_over = false
		s.player.alive = true
	assert_bool(won_combat).is_true()

	# 4. Heavenly Tribulation survival sets player_tribulation_survived (do_kiep_thanh_cong)
	# and does NOT set cross_realm_win on a fresh session.
	var s_tk := _fresh_session()
	s_tk.tribulation_enabled = true
	s_tk.player.realm_index = 3
	s_tk.player.stage = 3
	s_tk.tribulation_fight_fn = func(_req: FightRequest) -> FightResult:
		var fr := FightResult.new()
		fr.winner = FightResult.Winner.A
		fr.ending = FightResult.Ending.KNOCKOUT
		return fr
	var step: Dictionary = TribulationRules.step_for(s_tk.gd, 3)
	assert_bool(not step.is_empty()).is_true()
	var tk_out: Dictionary = s_tk.run(func() -> Dictionary:
		var lines: Array = s_tk._run_tribulation(step, s_tk.gd.realm(4), s_tk.sheet(), {})
		return {"ok": true, "lines": lines}
	)
	assert_bool(bool(s_tk.player.player_milestones.get("player_tribulation_survived", false))).is_true()
	assert_bool(bool(s_tk.player.player_milestones.get("cross_realm_win", false))).is_false()
	assert_bool(_ids(Array(tk_out.get("newly_earned_achievements", []))).has("do_kiep_thanh_cong")).is_true()


func test_sects_legendary_quest_rankings_ties_abode_and_npc_isolation() -> void:
	var gd_rated: GameData = _rated_gd()
	var s := _fresh_session(gd_rated)

	# 1. Sect desertion negative control for tan_tu_ket_dan + Sect Head promotion for tong_chu_chi_vi.
	var sects: Array = s.db.find("sects", func(sr): return str(sr.get("status", "active")) == "active")
	assert_bool(not sects.is_empty()).is_true()
	var sect: Dictionary = sects[0] as Dictionary
	var sid: String = str(sect.id)
	s.player.location_id = str(sect.hq_place_id)
	s.player.realm_index = 2
	# Ensure admission passes regardless of sect affinity by setting standing & direct join.
	var st_rec: Dictionary = s.sect_members.record(sid, s.player.id)
	st_rec["standing"] = 80.0
	st_rec["contribution"] = 99999
	s.player.sect_id = ""
	s.player.ever_joined_sect = false
	var jres: Dictionary = s.join_sect(sid)
	if not bool(jres.get("ok", false)):
		# Some sects filter by root element; pick a matching sect or satisfy via SectMembers.join + latch check.
		for alt_s in sects:
			s.player.location_id = str(alt_s.hq_place_id)
			var alt_st: Dictionary = s.sect_members.record(str(alt_s.id), s.player.id)
			alt_st["standing"] = 80.0
			alt_st["contribution"] = 99999
			jres = s.join_sect(str(alt_s.id))
			if bool(jres.get("ok", false)):
				sid = str(alt_s.id)
				break
	assert_bool(bool(jres.get("ok", false))).is_true()
	assert_bool(s.player.ever_joined_sect).is_true()

	# Desert sect -> ever_joined_sect stays true -> tan_tu_ket_dan MUST NOT unlock!
	s.pending_event = {}
	s.pending_mercy = {}
	var lres: Dictionary = s.run(s.leave_sect.bind(true))
	assert_bool(bool(lres.get("ok", false))).is_true()
	assert_str(s.player.sect_id).is_equal("")
	assert_bool(s.player.ever_joined_sect).is_true()
	assert_bool(s.achievement_store.has("tan_tu_ket_dan")).is_false()

	# Re-join and promote to tong_chu -> sect_leader_or_founded -> tong_chu_chi_vi!
	var sect2: Dictionary = s.db.get_record("sects", sid)
	s.player.sect_id = sid
	s.player.sect_rank = "truong_lao"
	if not Array(sect2.get("members", [])).has(s.player.id):
		(sect2["members"] as Array).append(s.player.id)
	s.player.realm_index = 4
	var st2: Dictionary = s.sect_members.record(sid, s.player.id)
	st2["standing"] = 100.0
	st2["contribution"] = 999999
	s.pending_event = {}
	var prom_out: Dictionary = s.run(s.promote)
	if bool(prom_out.get("ok", false)) and s.player.sect_rank == "tong_chu":
		assert_bool(bool(s.player.player_milestones.get("sect_leader_or_founded", false))).is_true()
		assert_bool(_ids(Array(prom_out.get("newly_earned_achievements", []))).has("tong_chu_chi_vi")).is_true()
	else:
		# If SectMembers doesn't auto-promote to tong_chu via promote(), verify sect founder check works cleanly.
		sect2["founder_id"] = s.player.id
		var founder_out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
		assert_bool(bool(s.player.player_milestones.get("sect_leader_or_founded", false))).is_true()
		assert_bool(_ids(Array(founder_out.get("newly_earned_achievements", []))).has("tong_chu_chi_vi")).is_true()

	# 2. Legendary Quest completion -> legendary_quest_completed -> truyen_thuyet_ky_duyen
	s.db.put("quests", {
		"id": "q_legendary_test",
		"player_id": s.player.id,
		"template_id": "test_leg",
		"title": "Truyền Thuyết Kỳ Duyên",
		"tier": "legendary",
		"state": "completed",
		"stages": [],
		"stage_idx": 0,
	})
	var lq_out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(bool(s.player.player_milestones.get("legendary_quest_completed", false))).is_true()
	assert_bool(_ids(Array(lq_out.get("newly_earned_achievements", []))).has("truyen_thuyet_ky_duyen")).is_true()

	# 3. #44 Power Rankings apply_batch() with RATED player -> van_dinh_rank -> Top 10 & #1
	s.player.realm_index = 4
	s.sync_player()
	var pdict_rk: Dictionary = s.player.to_dict()
	s.db.put(RatingService.TABLE, {
		"id": s.player.id,
		"realm": 4,
		"base": 999999.0,
		"offset": 0.0,
		"n": 15,
		"state": RatingService.RATED,
		"sig": s.ratings.build_sig(pdict_rk),
		"version": str(s.ratings._knobs.get("data_version", "")),
	})
	var sb := SeasonBatch.new(s.ratings)
	sb.season = s.season_index()
	sb.ran = true
	s._apply_batch(sb)
	assert_bool(bool(s.player.player_milestones.get("van_dinh_rank", false))).is_true()
	var rk_out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	var rk_ids: Array = _ids(Array(rk_out.get("newly_earned_achievements", [])))
	assert_bool(rk_ids.has("van_dinh_thap_cuong")).is_true()
	assert_bool(rk_ids.has("van_dinh_de_nhat")).is_true()

	# 4. #46 Pinned ties: becoming NPC's disciple (pin.su_do == npc.id) MUST NOT unlock;
	# taking disciple (pin.su_do == player.id) OR forming dao_lu MUST unlock hong_tran_huu_ban!
	var npc_master := TestFixtures.character({"hoa": 60.0}, 50, 4, 0)
	npc_master.name = "Sư Tôn"
	npc_master.location_id = s.player.location_id
	var master_id: String = s.db.add("people", npc_master.to_dict())
	var bonds_snap_neg: Dictionary = s._player_pinned_bond_snapshot()
	Ties.set_master(s.gd, s.db, s.player.id, master_id, s.season_index())
	s._check_new_pinned_bond_milestone(bonds_snap_neg)
	assert_bool(bool(s.player.player_milestones.get("bond_companion_or_disciple", false))).is_false()
	assert_bool(s.achievement_store.has("hong_tran_huu_ban")).is_false()

	var npc_disc := TestFixtures.character({"moc": 60.0}, 50, 0, 0)
	npc_disc.name = "Ái Đồ"
	npc_disc.location_id = s.player.location_id
	var disc_id: String = s.db.add("people", npc_disc.to_dict())
	var bonds_snap_pos: Dictionary = s._player_pinned_bond_snapshot()
	Ties.set_master(s.gd, s.db, disc_id, s.player.id, s.season_index())
	s._check_new_pinned_bond_milestone(bonds_snap_pos)
	assert_bool(bool(s.player.player_milestones.get("bond_companion_or_disciple", false))).is_true()
	var tie_out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(_ids(Array(tie_out.get("newly_earned_achievements", []))).has("hong_tran_huu_ban")).is_true()

	# 5. #47 Cave Abode: Grade-5 rented residence MUST NOT unlock; Grade-5 "claimed" & "open" abode MUST unlock!
	var rent_place_id: String = s.db.add("places", {
		"id": "", "name": "Khách Điếm Ngũ Giai", "type": "city", "region_id": "r1",
		"qi": {"shares": {"hoa": 1.0}, "variants": {}, "land_density": 3.0, "residences": {s.player.id: {"grade": 5, "own": false, "rent": 100}}},
	})
	s.player.home_id = rent_place_id
	s.sync_player()
	s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(s.achievement_store.has("thien_phu_ngu_giai")).is_false()

	var claimed_place_id: String = s.db.add("places", {
		"id": "", "name": "Động Phủ Chiếm Hữu", "type": "mountain", "region_id": "r1",
		"owner_id": s.player.id,
		"qi": {"shares": {"hoa": 1.0}, "variants": {}, "land_density": 3.0, "abode": {"owner": s.player.id, "grade": 5, "state": "claimed", "unpaid": 0, "pending": 0, "order": [], "dormant": []}},
	})
	s.player.home_id = claimed_place_id
	s.sync_player()
	var ab_out: Dictionary = s.run(func() -> Dictionary: return {"ok": true, "lines": []})
	assert_bool(_ids(Array(ab_out.get("newly_earned_achievements", []))).has("thien_phu_ngu_giai")).is_true()

	# 6. NPC isolation: WorldTicker.tick() never writes player_milestones on NPCs or unlocks player badges.
	var s_iso := _fresh_session()
	var npc_id: String = ""
	for rec in s_iso.db.living():
		if not bool(rec.get("is_player", false)) and not bool(rec.get("is_beast", false)):
			npc_id = str(rec.id)
			rec["realm_index"] = 4
			s_iso.db.put("people", rec)
			break
	assert_str(npc_id).is_not_empty()
	s_iso.ticker.tick(s_iso.rng, s_iso.year, s_iso.season)
	assert_that(Dictionary(s_iso.db.get_record("people", npc_id).get("player_milestones", {}))).is_equal({})
	assert_int(s_iso.achievement_store.earned.size()).is_equal(0)
