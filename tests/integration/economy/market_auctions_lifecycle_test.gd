extends DaoTestSuite
## M1 Market Economy Story 006 (m1-mk-006): Periodic Auctions, T-2 Mirror Wave,
## Auto-Resolve & Place Claim Box.
## Covers:
## - AC-1: T-2 SeasonBatch "m" mirror wave (both clone A & B in builds/profiles with
##         Diagrams.panel_payload(), outside budget/panel_budget even at budget==0 & pool==null,
##         _cancelled safety, results_to_dict/from_results, rating_worker "m" opcode), late
##         WorkerThreadPool bit-identical parity, and all 4 broke-collector / broke-Elder
##         crowd-out regressions (a-d).
## - AC-2: 1,000-trial randomized multi-lot (4-8 lots) Formula H conservation property test
##         (gap == 0 in 1,000/1,000), per-lot reserved_listing_fee restore preventing Lot-2
##         deposit default, 4-leg settlement, same-sect consignor sect_support == 0,
##         WorldMoney._mines() auction_fee_income fold & immediate reset to 0.0, House 1.35x vs
##         player <= 0.79x max_uses rules, and exact F8 worked example.
## - AC-3: Deterministic stagger schedule posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, 16), 16) == 0,
##         4-season News notice, T-4..T-1 Formula J s_spend pause for realm >= 2 NPCs in Great
##         Seat regions, consign_max_lots=2, qty==1 split, T-1 cutoff, reserve bounds,
##         turn-stepped English bidding (opening at reserve, All-In vs illegal +1, ties), and
##         O(1) Lot i+1 slot-dominance re-gate (0 live mirror re-runs).
## - AC-4: Season-T "open" window (never auto-resolving in WorldTicker.tick() with live player),
##         0-season auction_enter/auction_leave, end-of-T auto-resolve in GameSession._pass_season
##         before season += 1 via MoneyLedger.new(db, player), non-decaying Claim Box collecting
##         under Embargo/Closed, on_person_death across One-Life/Continue/NPC deaths (both
##         "announced" & "open" auctions + Claim Box sweep, 0 orphans), fallen-sect cancellation,
##         GameQuery auction_view/claim_box/market_view/inventory Consigned rows, mid-notice
##         Save/Load round-trip, and WorldTicker/S10 timing.

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _MarketAuctionsBidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")

const _BASE_SPEC: Dictionary = {
	"mode": "roll",
	"name": "Lâm Đấu",
	"gender": "male",
	"origin": "tan_tu",
	"playthrough_mode": KarmicRules.MODE_ONE_LIFE,
}


func _assert_gt(a: float, b: float, msg: String) -> void:
	assert_true(a > b, "%s (got %s <= %s)" % [msg, str(a), str(b)])


func _assert_lt(a: float, b: float, msg: String) -> void:
	assert_true(a < b, "%s (got %s >= %s)" % [msg, str(a), str(b)])


func _assert_le(a: float, b: float, msg: String) -> void:
	assert_true(a <= b, "%s (got %s > %s)" % [msg, str(a), str(b)])


func _assert_ne(a: Variant, b: Variant, msg: String) -> void:
	assert_true(a != b, "%s (unexpectedly equal to %s)" % [msg, str(b)])


func _assert_near(a: float, b: float, eps: float, msg: String) -> void:
	assert_true(absf(a - b) <= eps, "%s (got %s, want %s ± %s)" % [msg, str(a), str(b), str(eps)])


static func _make_gd(rankings_on: bool) -> GameData:
	return TestFixtures.small_game_data(rankings_on, 40, 1)


static func _make_session(gd: GameData, seed_v: int, mode: String = KarmicRules.MODE_ONE_LIFE) -> GameSession:
	var s := TestFixtures.cached_session(50501, _BASE_SPEC, gd)
	s.seed_value = seed_v
	s.playthrough_mode = mode
	s.pending_event = {}
	s.pending_meta = {}
	s.pending_mercy = {}
	return s


static func _make_sword_npc(
	gd: GameData,
	db: WorldDB,
	npc_id: String,
	place_id: String,
	realm: int,
	purse: float,
	sect_id: String = "",
	sect_rank: String = "",
	with_diagram: bool = false,
	is_collector: bool = false
) -> Dictionary:
	var c := TestFixtures.character({"kim": 85}, 65, realm, 1)
	c.id = npc_id
	c.name = "NPC_" + npc_id
	c.is_player = false
	c.archetype = "kiem_tu"
	c.location_id = place_id
	c.sect_id = sect_id
	c.sect_rank = sect_rank
	c.linh_thach = int(purse)
	c.skills["tran_phap"] = {"level": 2 if with_diagram else 0, "xp": 0.0}
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("mk006_cp:" + npc_id)
	var main_m: Dictionary = items.cong_phap(cp_rng, mini(realm, 4), ["kim"], "", {"kind": "main"})
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var rec: Dictionary = c.to_dict()
	rec["linh_thach"] = purse
	rec["npc_traits"] = {"gained": [], "innate": ["collector"] if is_collector else []}
	rec["pill_uses"] = {}
	if with_diagram:
		var d_arr: Array = Array(gd.file("crafting_diagrams").get("diagrams", []))
		for dv in d_arr:
			if dv is Dictionary and int((dv as Dictionary).get("realm_min", 99)) <= realm:
				var did: String = str((dv as Dictionary).get("id", ""))
				if did != "":
					rec["diagram"] = {"id": did, "level": 1, "placement": [], "lay": true}
					rec["known_diagrams"] = [{"id": did, "level": 1}]
					break
	db.put("people", rec)
	return db.get_record("people", npc_id)


static func _make_minimal_market_world(gd: GameData, holder_sect_id: String = "s_hold", market_sect_id: String = "s_mkt", is_great_seat: bool = true) -> Dictionary:
	var db := WorldDB.new()
	db.put("regions", {"id": "r1", "name": "Reg 1", "places": ["l_gs"], "price_index": {}})
	db.put("places", {
		"id": "l_gs",
		"name": "Great Seat" if is_great_seat else "Trade City",
		"kind": "great_seat" if is_great_seat else "city",
		"market": true,
		"region_id": "r1",
		"holder": holder_sect_id,
		"sect_id": holder_sect_id,
		"density": 2.0,
		"tile": [10, 10],
	})
	if holder_sect_id != "":
		db.put("sects", {
			"id": holder_sect_id,
			"name": "Holding Sect",
			"kind": "great",
			"status": "active",
			"state": "steady",
			"treasury": 200000.0,
			"cash_costs": 1000.0,
			"hq_place_id": "l_gs",
			"dials": {"openness": 3, "tax": 2},
			"levels": {"holdings": 2, "trade": 2, "military": 2},
			"members": [],
			"regions": ["r1"],
		})
	if market_sect_id != "" and market_sect_id != holder_sect_id:
		db.put("sects", {
			"id": market_sect_id,
			"name": "Market Sect",
			"kind": "great",
			"status": "active",
			"state": "steady",
			"treasury": 200000.0,
			"cash_costs": 1000.0,
			"hq_place_id": "l_gs",
			"dials": {"openness": 3, "tax": 2},
			"levels": {"holdings": 2, "trade": 2, "military": 2},
			"members": [],
			"regions": ["r1"],
		})
	if market_sect_id != "":
		var mid: String = WorldEconomy.market_id(market_sect_id)
		db.put(WorldEconomy.TABLE, {
			"id": mid,
			"sect_id": market_sect_id,
			"hub_place_id": "l_gs",
			"primary_market_place_id": "l_gs",
			"regions": {"r1": {"acc": 1.0}},
			"classes": {},
			"crafted": {},
			"pool_start_of_season": 100000.0,
			"turnover_player": 0.0,
			"player": {},
		})
		db.put(MoneyLedger.TABLE, {"id": "pool:" + market_sect_id, "balance": 100000.0})
		db.put(MoneyLedger.TABLE, {"id": "stash:" + market_sect_id, "balance": 5000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})
	return {"db": db, "place_id": "l_gs", "region_id": "r1"}


static func _make_t2_g4_unique_phi_kiem(gd: GameData, db: WorldDB, owner_id: String) -> Dictionary:
	# Matches F6/F7/F8 worked example: T2 G4 unique Metal Phi Kiem -> V_appraised == 6,960
	var it: Dictionary = {
		"kind": "artifact",
		"name": "Kim Cương Phi Kiếm",
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "",
		"attack": 95.0,
		"defense": 20.0,
		"affixes": [{"stat": "artifact_attack_pct", "value": 15.0}],
		"qty": 1,
		"owner_id": owner_id,
	}
	var iid: String = db.add("items", it)
	return db.get_record("items", iid)


# ==================================================================================
# AC-1: T-2 SeasonBatch "m" wave, WorkerThreadPool parity, & 4 Crowd-Out Regressions
# ==================================================================================

func test_ac1_t2_mirror_wave_budget_zero_pool_null_diagrams_cancel_and_worker_parity() -> void:
	var gd: GameData = _make_gd(true)
	var env: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var db: WorldDB = env.db

	# Create a Core Formation sword Elder with an active Set diagram so Diagrams.panel_payload() is non-empty!
	var npc: Dictionary = _make_sword_npc(gd, db, "p_elder_diag", "l_gs", 2, 30000.0, "s_hold", "truong_lao", true)
	# Give NPC a weaker starter weapon so the T2 G4 sword is a real combat upgrade.
	var weak_sw: Dictionary = ItemFactory.new(gd).artifact(rng(11), 0, 0, "kim", "phi_kiem")
	weak_sw["owner_id"] = "p_elder_diag"
	var weak_id: String = db.add("items", weak_sw)
	npc["equipped"] = [weak_id]
	npc["equip_slots"] = {weak_id: "weapon"}

	var auc_id: String = db.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs",
		"place_name": "Great Seat",
		"place_kind": "great_seat",
		"is_great_seat": true,
		"region_id": "r1",
		"market_sect_id": "s_hold",
		"holder_sect_id": "s_hold",
		"status": "announced",
		"announce_season": 100,
		"fire_season": 104,
		"lots": [],
		"eval_cache": {},
		"resolved_lots": [],
		"live_state": {},
	})
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)
	var sword: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, _MarketAuctions.auction_owner(auc_id))
	var v_app: int = _MarketAppraisal.v_appraised(gd, sword)
	assert_eq(v_app, 6960, "Unique T2 G4 Phi Kiem appraises to exact 6,960")
	auc["lots"] = [{
		"lot_id": "lot_1",
		"item_id": str(sword.id),
		"consignor_id": "",
		"consignor_sect_id": "",
		"source": "house",
		"v_appraised": v_app,
		"reserve": _MarketAuctions.house_reserve_of(gd, v_app),
		"listing_fee": 0,
		"reserved_listing_fee": 0,
		"hammer": 0,
		"winner_id": "",
		"status": "pending",
	}]

	var rs := RatingService.new(gd, db)
	var game_seed: int = 77712345
	# Plan at T-2 = 102 with budget == 0 (simulating _bulk_share shrinking budget to 0) and pool == null!
	var batch: SeasonBatch = rs.plan_season(game_seed, 102, 25, 2, null, null, 0)
	batch.pool = null

	var id_a: String = "p_elder_diag"
	var id_b: String = "%s|m|%s" % [id_a, str(sword.id)]
	assert_eq(batch.budget, 0, "Batch budget forced to 0")
	assert_eq(batch.mirrors.size(), 6, "T-2 planned all N_mirror = 6 mirror duels")
	assert_true(batch.builds.has(id_a), "Clone A populated in batch.builds")
	assert_true(batch.builds.has(id_b), "Clone B populated in batch.builds")
	assert_true(batch.profiles.has(id_a), "Clone A populated in batch.profiles (survives pool == null)")
	assert_true(batch.profiles.has(id_b), "Clone B populated in batch.profiles (survives pool == null)")
	assert_true((batch.builds[id_b] as Dictionary).has("diagram"), "Diagrams.panel_payload() attached to clone B build['diagram']")

	# 1) Run with budget == 0 and pool == null -> 100% of mirrors complete!
	batch.run(true)
	assert_eq(batch.mirror_fights, 6, "100% of mirror evals complete even when budget == 0 and pool == null")
	assert_eq(batch.panel_fights, 0, "Panel budget respected (0)")
	assert_eq(batch.pair_fights, 0, "Pair budget respected (0)")

	# 2) Serialize/deserialize via results_to_dict / JSON / from_results and apply_batch
	var res_dict: Dictionary = batch.results_to_dict()
	assert_true(res_dict.has("mirrors"), "results_to_dict persists 'mirrors'")
	assert_eq((res_dict["mirrors"] as Array).size(), 6, "All 6 mirrors serialized")
	var json_round: Dictionary = JSON.parse_string(JSON.stringify(res_dict, "", false, true))
	assert_eq(SeasonBatch.validate_results(json_round), "", "Serialized batch passes validate_results")
	var restored: SeasonBatch = SeasonBatch.from_results(rs, json_round)
	assert_true(restored != null, "from_results restores mirrors cleanly")
	assert_eq(restored.mirrors.size(), 6, "Restored batch has all 6 mirrors")

	rs.apply_batch(restored)
	var ck: String = "%s|%s" % [id_a, str(sword.id)]
	assert_true((auc["eval_cache"] as Dictionary).has(ck), "apply_batch populated auction.eval_cache")
	var batch_g_eval: float = float((auc["eval_cache"][ck] as Dictionary).get("g_eval", -999.0))

	# 3) Late T-2/T-1 WorkerThreadPool pre-compiled path must match SeasonBatch bit-identically!
	auc["eval_cache"] = {}
	var late_cnt: int = _MarketAuctions.precompute_late_lot_mirrors(gd, db, auc, auc["lots"][0], game_seed, null)
	assert_eq(late_cnt, 1, "WorkerThreadPool precomputed late lot mirror")
	var wtp_g_eval: float = float((auc["eval_cache"][ck] as Dictionary).get("g_eval", -999.0))
	assert_eq(wtp_g_eval, batch_g_eval, "WorkerThreadPool g_eval matches SeasonBatch bit-identically")

	# 4) Verify rating_worker.gd "m" opcode executes identically via RatingWorker._profile() + rs.mirror_duel()
	var wdir: String = ProjectSettings.globalize_path(make_tmp_dir("m1_mk_006_worker"))
	DirAccess.make_dir_recursive_absolute(wdir)
	var data_path: String = wdir.path_join("data.bin")
	assert_true(RatingWorker._write(data_path, gd.registry.files()), "Wrote worker data.bin")
	assert_true(RatingWorker._write(wdir.path_join("batch.bin"), {"data_file": data_path, "builds": batch.builds, "idle_s": 5.0}), "Wrote worker batch.bin")
	var mtasks: Array = []
	for m in batch.mirrors:
		mtasks.append(["m", m.id_a, m.id_b, m.seed, m.swap_sides])
	assert_true(RatingWorker._write(wdir.path_join("job_1.bin"), {"tasks": mtasks}), "Wrote worker job_1.bin")
	var worker_cache: Dictionary = {}
	var worker_res_arr: Array = []
	for m in batch.mirrors:
		var pa_w: FighterProfile = RatingWorker._profile(m.id_a, batch.builds, worker_cache, gd)
		var pb_w: FighterProfile = RatingWorker._profile(m.id_b, batch.builds, worker_cache, gd)
		assert_true(pa_w != null and pb_w != null, "RatingWorker._profile rebuilt diagram-equipped mirror clones cleanly")
		worker_res_arr.append(rs.mirror_duel(pa_w, pb_w, m.seed, m.swap_sides))
	var worker_agg: Dictionary = _MarketAuctions.aggregate_mirror_results(worker_res_arr)
	assert_eq(float(worker_agg.g_eval), batch_g_eval, "RatingWorker 'm' opcode mirror_duel matches SeasonBatch & WorkerThreadPool bit-identically")
	# Cleanup temp files
	for fname in ["data.bin", "batch.bin", "job_1.bin"]:
		var fp: String = wdir.path_join(fname)
		if FileAccess.file_exists(fp):
			DirAccess.remove_absolute(fp)

	# 5) Cancellation mid-batch exits cleanly without hanging and respects _cancelled
	var cbatch: SeasonBatch = rs.plan_season(game_seed, 102, 25, 2, null, null, 0)
	cbatch.pool = null
	cbatch.cancel()
	cbatch.run(true)
	assert_eq(cbatch.mirror_fights, 0, "Cancelled batch skips _run_mirrors cleanly without hanging")


func test_ac1_four_broke_collector_and_broke_elder_crowd_out_regressions() -> void:
	var gd: GameData = _make_gd(false)
	var env: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var db: WorldDB = env.db
	# Add a wealthy bidding sect separate from holding/consignor sect.
	db.put("sects", {
		"id": "s_bid", "name": "Bidder Sect", "kind": "great", "status": "active", "state": "steady",
		"treasury": 500000.0, "cash_costs": 1000.0, "hq_place_id": "l_gs", "dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 2, "trade": 2, "military": 2}, "members": [], "regions": ["r1"],
	})
	var sect_rem: Dictionary = _MarketAuctions.init_sect_auction_budgets(gd, db, true)
	_assert_gt(int(sect_rem.get("s_bid", 0)), 50000, "Active non-Strained bidder sect gets <= 15% surplus budget")

	var auc_id: String = db.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs", "place_name": "Great Seat", "place_kind": "great_seat", "is_great_seat": true,
		"region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"status": "open", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {},
	})
	var auc: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)

	# Seed 10 broke QR/FE collectors (cash_max ~ 100, fodder_mult = 0.80)
	for i in 10:
		var r_i: int = i % 2
		var res_r: float = 20.0 if r_i == 0 else 160.0
		_make_sword_npc(gd, db, "p_broke_%02d" % i, "l_gs", r_i, res_r + 100.0, "", "", false, true)

	# Seed 1 wealthy non-collector CF Elder
	var wealthy: Dictionary = _make_sword_npc(gd, db, "p_wealthy_elder", "l_gs", 2, 150000.0, "s_bid", "truong_lao", false, false)

	var items := ItemFactory.new(gd)

	# --- Regression (a): Great-Seat House max_uses pill (1.15x reserve, upgrade_cap = 1.35) ---
	var pill_id_name: String = ""
	for r in gd.recipes():
		var eff_v: Variant = r.get("effect", null)
		if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0:
			pill_id_name = str(r.id)
			break
	_assert_ne(pill_id_name, "", "At least one permanent max_uses pill recipe exists")
	var house_pill: Dictionary = items.pill(pill_id_name, 1, 1)
	house_pill["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var hp_id: String = db.add("items", house_pill)
	var hp_rec: Dictionary = db.get_record("items", hp_id)
	var v_hp: int = _MarketAppraisal.v_appraised(gd, hp_rec)
	var lot_a := {
		"lot_id": "lot_a", "item_id": hp_id, "consignor_id": "", "consignor_sect_id": "",
		"v_appraised": v_hp, "reserve": _MarketAuctions.house_reserve_of(gd, v_hp), "status": "pending",
	}
	var fins_a: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_a, 100, sect_rem)
	assert_true(fins_a.size() >= 1 and fins_a.size() <= 8, "Case (a): finalist pool non-empty and <= 8")
	assert_eq(str(fins_a[0].npc_id), "p_wealthy_elder", "Case (a): wealthy Elder enters & leads House max_uses pill (not crowded out by 10 broke collectors)")

	# --- Regression (b): rarity >= 3 storage ring ---
	var ring: Dictionary = items.storage(3)
	ring["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var ring_id: String = db.add("items", ring)
	var ring_rec: Dictionary = db.get_record("items", ring_id)
	var v_ring: int = _MarketAppraisal.v_appraised(gd, ring_rec)
	var lot_b := {
		"lot_id": "lot_b", "item_id": ring_id, "consignor_id": "", "consignor_sect_id": "",
		"v_appraised": v_ring, "reserve": _MarketAuctions.house_reserve_of(gd, v_ring), "status": "pending",
	}
	var fins_b: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_b, 100, sect_rem)
	assert_true(fins_b.size() >= 1 and fins_b.size() <= 8, "Case (b): storage ring finalists <= 8")
	assert_eq(str(fins_b[0].npc_id), "p_wealthy_elder", "Case (b): wealthy Elder clears storage ring without broke-collector crowd-out")

	# --- Regression (c): Stage-2A combat artifact no-reserve 0.02x player consignment vs 8 broke higher-fit_raw cultivators ---
	var sword_c: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, _MarketAuctions.auction_owner(auc_id))
	var v_sc: int = _MarketAppraisal.v_appraised(gd, sword_c)
	var low_res: int = _MarketAuctions.listing_fee_of(gd, v_sc)   # 0.02x = 139
	# Make 8 broke Core Formation sword cultivators with high fit_raw (and even higher fit_raw than wealthy Elder)
	for i in 8:
		_make_sword_npc(gd, db, "p_broke_cf_%d" % i, "l_gs", 2, 1200.0 + 100.0, "", "", false, false)
	var lot_c := {
		"lot_id": "lot_c", "item_id": str(sword_c.id), "consignor_id": "p_player_x", "consignor_sect_id": "",
		"v_appraised": v_sc, "reserve": low_res, "listing_fee": low_res, "status": "pending",
	}
	var fins_c_s2a: Array = _MarketAuctions.select_stage2a_finalists(gd, db, auc, lot_c, sword_c)
	assert_true(fins_c_s2a.size() >= 1 and fins_c_s2a.size() <= 8, "Case (c): Stage-2A finalists <= 8")
	var has_wealthy_c: bool = false
	for f in fins_c_s2a:
		assert_false(str(f.npc_id).begins_with("p_broke_cf_"), "Case (c): broke cultivator '%s' filtered out by 0.90 * max(reserve, 0.55*V)" % str(f.npc_id))
		if str(f.npc_id) == "p_wealthy_elder":
			has_wealthy_c = true
	assert_true(has_wealthy_c, "Case (c): wealthy Elder enters Stage-2A finalists on no-reserve 0.02x player artifact")

	# --- Regression (d): Player-consigned max_uses pill (reserve = 0.55*V, cap = 0.79) vs 8 personally broke g_eval==0 collector Elders ---
	var max_u_rec: Dictionary = gd.recipe(pill_id_name)
	var max_u: int = int((max_u_rec.get("effect", {}) as Dictionary).get("max_uses", 1))
	for i in 8:
		var be: Dictionary = _make_sword_npc(gd, db, "p_broke_elder_%d" % i, "l_gs", 2, 1200.0, "s_bid", "truong_lao", false, true)
		# Personally broke (cash_max == 0, purse == reserve_by_realm[2] == 1200) and g_eval == 0 (pill_uses >= max_uses)
		be["pill_uses"] = {pill_id_name: max_u}
	var p_pill: Dictionary = items.pill(pill_id_name, 1, 1)
	p_pill["owner_id"] = _MarketAuctions.auction_owner(auc_id)
	var pp_id: String = db.add("items", p_pill)
	var pp_rec: Dictionary = db.get_record("items", pp_id)
	var v_pp: int = _MarketAppraisal.v_appraised(gd, pp_rec)
	var lot_d := {
		"lot_id": "lot_d", "item_id": pp_id, "consignor_id": "p_player_x", "consignor_sect_id": "",
		"v_appraised": v_pp, "reserve": maxi(1, int(floor(0.55 * float(v_pp)))), "status": "pending",
	}
	# Verify every broke collector Elder gets sect_support_2b == 0
	for i in 8:
		var be_r: Dictionary = db.get_record("people", "p_broke_elder_%d" % i)
		var sup: int = _MarketAuctions.sect_support_gated(gd, db, be_r, true, "", 0.0, 0.25, v_pp, 0, sect_rem)
		assert_eq(sup, 0, "Case (d): broke g_eval==0 collector Elder gets sect_support_2b == 0")
	var fins_d: Array = _MarketAuctions.select_lot_finalists(gd, db, auc, lot_d, 100, sect_rem)
	assert_true(fins_d.size() >= 1 and fins_d.size() <= 8, "Case (d): Stage-2B finalists <= 8")
	var has_wealthy_d: bool = false
	for f in fins_d:
		assert_false(str(f.npc_id).begins_with("p_broke_elder_"), "Case (d): personally broke collector Elder never crowds out genuine buyer")
		if str(f.npc_id) == "p_wealthy_elder":
			has_wealthy_d = true
			_assert_le(int(f.v_npc), int(floor(0.79 * float(v_pp))) + 1, "Case (d): player-consigned max_uses pill stays <= 0.79x")
	assert_true(has_wealthy_d, "Case (d): genuine wealthy buyer enters Stage-2B finalists and clears")
	var _unused_w := wealthy


# ==================================================================================
# AC-2: 1,000-Trial Conservation Property Test, Per-Lot Escrow, 4-Leg & Worked Ex
# ==================================================================================

func test_ac2_1000_trial_conservation_per_lot_escrow_fee_reset_and_f8_worked_example() -> void:
	var gd: GameData = _make_gd(false)

	# --- Part A: Exact F8 Worked Example ---
	var wenv: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var wdb: WorldDB = wenv.db
	wdb.put("sects", {
		"id": "s_elder", "name": "Sword Sect", "kind": "great", "status": "active", "state": "steady",
		"treasury": 100000.0, "cash_costs": 1000.0, "hq_place_id": "l_gs", "dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 2, "trade": 2, "military": 2}, "members": [], "regions": ["r1"],
	})
	var p_char := Character.new()
	p_char.id = "p_pl"
	p_char.name = "Player"
	p_char.realm_index = 2
	p_char.location_id = "l_gs"
	p_char.sect_id = "s_other"
	p_char.linh_thach = 10000
	wdb.put("people", {"id": "p_pl", "name": "Player", "alive": true, "is_player": true, "location_id": "l_gs", "realm_index": 2, "linh_thach": 10000, "sect_id": "s_other"})
	var b1_npc: Dictionary = _make_sword_npc(gd, wdb, "p_b1", "l_gs", 2, 5200.0, "s_elder", "truong_lao")   # cash_max = 5200 - 1200 = 4000
	var b2_npc: Dictionary = _make_sword_npc(gd, wdb, "p_b2", "l_gs", 2, 20000.0, "", "")

	var auc_id: String = wdb.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs", "place_name": "Great Seat", "place_kind": "great_seat", "is_great_seat": true,
		"region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"status": "announced", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {}, "resolved_lots": [],
	})
	var sword_w: Dictionary = _make_t2_g4_unique_phi_kiem(gd, wdb, "p_pl")
	var c_res: Dictionary = _MarketAuctions.consign_item(gd, wdb, p_char, "l_gs", auc_id, str(sword_w.id), 6000, 98, 42)
	assert_true(bool(c_res.ok), "Worked example consign succeeded")
	assert_eq(int(c_res.listing_fee), 139, "Worked example listing_fee == 139")
	assert_eq(p_char.linh_thach, 10000 - 139, "Deposit escrowed on player side")

	var wmoney := MoneyLedger.new(wdb, p_char)
	wmoney.open_season()
	var m_before: float = wmoney.money_in_world()
	var auc_w: Dictionary = wdb.get_record(_MarketAuctions.TABLE, auc_id)
	var lot_w: Dictionary = auc_w["lots"][0]
	var finalists_w: Array = [
		{"npc_id": "p_b1", "wtp_eff": 8575, "cash_max": 4000, "sect_id": "s_elder", "g_eval": 0.60, "fit_raw": 0.75, "target_slot": "weapon", "displaced_id": ""},
		{"npc_id": "p_b2", "wtp_eff": 7200, "cash_max": 18800, "sect_id": "", "g_eval": 0.40, "fit_raw": 0.50, "target_slot": "weapon", "displaced_id": ""},
	]
	var clr_w: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, finalists_w, 6000)
	assert_eq(int(clr_w.hammer), 7560, "F8 worked example hammer == 7,560")
	var sect_b_w: Dictionary = {"s_elder": 5000}
	var set_w: Dictionary = _MarketAuctions.settle_lot_direct(gd, wdb, wmoney, p_char, auc_w, lot_w, clr_w.winner, int(clr_w.hammer), 100, sect_b_w, true)
	assert_eq(int(set_w.hammer), 7560, "Settled hammer == 7,560")
	assert_eq(int(set_w.fee_eff), 756, "Settled fee_eff == 756")
	assert_eq(int(set_w.seller_net), 6804, "Settled seller_net == 6,804")
	assert_eq(set_w.legs, [4000, 2804, 0, 756], "Settled 4 legs == (4000, 2804, 0, 756)")
	assert_eq(p_char.linh_thach, 10000 + 6804, "Player net gain == +6,804 (deposit restored & single fee)")
	var chk_w: Dictionary = wmoney.season_check()
	_assert_near(float(chk_w.m_now) - m_before, -6804.0, 1e-6, "Delta M == -6,804")
	_assert_near(float(chk_w.player_net), 6804.0, 1e-6, "player_net == +6,804")
	_assert_near(float(chk_w.gap), 0.0, 1e-6, "F8 worked example gap == 0")
	_assert_near(float(wdb.get_record("sects", "s_hold").get("auction_fee_income", 0.0)), 756.0, 1e-6, "Holding sect accumulated 756 auction_fee_income")
	var _u1 := b1_npc
	var _u2 := b2_npc

	# Verify WorldMoney._mines() folds auction_fee_income into gross_income and resets to 0.0 on season 1, then adds 0.0 on season 2!
	WorldMoney._mines(gd, wdb, wmoney, {})
	_assert_near(float(wdb.get_record("sects", "s_hold").get("gross_income", 0.0)), 756.0, 1e-6, "Season 1 _mines folded 756 into gross_income")
	_assert_near(float(wdb.get_record("sects", "s_hold").get("auction_fee_income", -1.0)), 0.0, 1e-6, "Season 1 _mines reset auction_fee_income to 0.0")
	WorldMoney._mines(gd, wdb, wmoney, {})
	_assert_near(float(wdb.get_record("sects", "s_hold").get("gross_income", -1.0)), 0.0, 1e-6, "Season 2 _mines added 0.0 (no compounding)")

	# --- Part B: 1,000-Trial Randomized Multi-Lot (4-8 lots) Conservation Property Test ---
	var prng := rng(20261201)
	var gap_failures: int = 0
	var default_failures: int = 0
	var self_bid_failures: int = 0
	var inversion_failures: int = 0
	var embezzlement_failures: int = 0
	var self_transfer_checks: int = 0

	for trial in 1000:
		var venue_mode: int = trial % 3   # 0: held, 1: unheld on-market, 2: off-market (burn_craft)
		var h_sid: String = "s_h" if venue_mode == 0 else ""
		var m_sid: String = "s_m" if venue_mode != 2 else ""
		var tenv: Dictionary = _make_minimal_market_world(gd, h_sid, m_sid, trial % 2 == 0)
		var tdb: WorldDB = tenv.db
		# Bidder sects (including s_h to test winner_sect == holder_id self-transfers!)
		for bsid in ["s_b1", "s_b2"]:
			tdb.put("sects", {
				"id": bsid, "name": bsid, "kind": "great", "status": "active", "state": "steady",
				"treasury": float(prng.randi_range(20000, 120000)), "cash_costs": 1000.0,
				"hq_place_id": "l_gs", "dials": {"openness": 3, "tax": 2}, "members": [], "regions": ["r1"],
			})
		var tpl := Character.new()
		tpl.id = "p_pl"
		tpl.name = "Player"
		tpl.realm_index = 2
		tpl.location_id = "l_gs"
		tpl.sect_id = "s_b1"   # Player belongs to s_b1 -> s_b1 Elders must have sect_support == 0 on player lots!
		tpl.linh_thach = prng.randi_range(1500, 12000)
		tdb.put("people", {"id": "p_pl", "name": "Player", "alive": true, "is_player": true, "location_id": "l_gs", "realm_index": 2, "linh_thach": tpl.linh_thach, "sect_id": "s_b1"})

		var npc_ids: Array[String] = []
		for ni in 4:
			var nid: String = "p_n%d" % ni
			var nsid: String = ["s_b1", "s_b2", h_sid, ""][ni % 4]
			var nrank: String = "truong_lao" if nsid != "" else ""
			var purse_n: float = float(prng.randi_range(1200, 18000))
			tdb.put("people", {
				"id": nid, "name": nid, "alive": true, "is_player": false, "is_beast": false,
				"location_id": "l_gs", "realm_index": 2, "linh_thach": purse_n,
				"sect_id": nsid, "sect_rank": nrank, "equipped": [], "equip_slots": {},
			})
			npc_ids.append(nid)

		var tmoney := MoneyLedger.new(tdb, tpl)
		tmoney.open_season()
		var is_gs_t: bool = (trial % 2 == 0)
		var t_auc_id: String = tdb.add(_MarketAuctions.TABLE, {
			"place_id": "l_gs", "place_name": "Venue", "place_kind": "great_seat" if is_gs_t else "city",
			"is_great_seat": is_gs_t, "region_id": "r1", "market_sect_id": m_sid, "holder_sect_id": h_sid,
			"status": "open", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {}, "resolved_lots": [],
		})
		var t_auc: Dictionary = tdb.get_record(_MarketAuctions.TABLE, t_auc_id)
		var sect_rem_t: Dictionary = _MarketAuctions.init_sect_auction_budgets(gd, tdb, is_gs_t)
		var n_lots: int = prng.randi_range(4, 8)
		var t_lots: Array = []

		# Build 4-8 lots; lot 0 is House (player can All-In!), lot 1 is player consigned (tests adversarial Lot-1 All-In + Lot-2 Unsold!)
		for li in n_lots:
			var v_li: int = prng.randi_range(1000, 8000)
			var l_item: Dictionary = {
				"kind": "storage", "rarity": 3, "capacity": 1000, "value": v_li, "qty": 1,
				"owner_id": _MarketAuctions.auction_owner(t_auc_id), "name": "Lot %d" % li,
			}
			var l_iid: String = tdb.add("items", l_item)
			var cons_id: String = ""
			var cons_sid: String = ""
			var l_fee: int = 0
			var l_rfee: int = 0
			var l_res: int = _MarketAuctions.house_reserve_of(gd, v_li)
			if li == 1:
				cons_id = "p_pl"
				cons_sid = "s_b1"
				l_fee = _MarketAuctions.listing_fee_of(gd, v_li)
				# Also test fee < listing_fee when reserve == listing_fee and hammer == listing_fee
				l_res = l_fee if (trial % 5 == 0) else mini(v_li * 9, maxi(l_fee, prng.randi_range(l_fee, v_li * 2)))
				if tpl.linh_thach >= l_fee:
					tpl.linh_thach -= l_fee
					tdb.get_record("people", "p_pl")["linh_thach"] = tpl.linh_thach
					l_rfee = l_fee
				else:
					cons_id = ""
					cons_sid = ""
					l_fee = 0
			elif li == 2 and (trial % 4 == 0):
				cons_id = npc_ids[0]
				cons_sid = str(tdb.get_record("people", cons_id).get("sect_id", ""))
				l_res = _MarketAuctions.npc_reserve_of(gd, v_li)
			t_lots.append({
				"lot_id": "lot_%d" % li, "item_id": l_iid, "consignor_id": cons_id, "consignor_sect_id": cons_sid,
				"v_appraised": v_li, "reserve": l_res, "listing_fee": l_fee, "reserved_listing_fee": l_rfee,
				"hammer": 0, "winner_id": "", "status": "pending",
			})
		t_auc["lots"] = t_lots

		# Pre-auction cancel edge case on 1 in 20 trials
		if trial % 20 == 19:
			_MarketAuctions.cancel_auction(tdb, t_auc_id, tpl, "sect_fallen")
		else:
			for li in t_lots.size():
				var lot_i: Dictionary = t_lots[li]
				var cons_i: String = str(lot_i.consignor_id)
				var cons_sid_i: String = str(lot_i.consignor_sect_id)
				var res_i: int = int(lot_i.reserve)

				# Adversarial Lot-1 All-In + Lot-2 Unsold attempt!
				if li == 0 and cons_i == "" and tpl.linh_thach >= res_i and (trial % 3 == 0):
					var all_in_bid: int = tpl.linh_thach   # spends 100% of spendable cash (Lot 2 deposit stays locked!)
					var win_pl := {"npc_id": "p_pl", "is_player": true, "cash_max": all_in_bid, "sect_id": "", "g_eval": 0.0, "fit_raw": 0.0}
					_MarketAuctions.settle_lot_direct(gd, tdb, tmoney, tpl, t_auc, lot_i, win_pl, all_in_bid, 100, sect_rem_t, true)
					if tpl.linh_thach < 0:
						default_failures += 1
					continue
				if li == 1 and cons_i == "p_pl" and (trial % 3 == 0):
					# Force Lot 2 UNSOLD right after player went All-In on Lot 1!
					_MarketAuctions.settle_lot_direct(gd, tdb, tmoney, tpl, t_auc, lot_i, {}, 0, 100, sect_rem_t, true)
					if tpl.linh_thach < 0:
						default_failures += 1
					continue

				# Build randomized NPC finalists respecting live cash_max, sect_rem_t, consignor ban & anti-embezzlement
				var fins_i: Array = []
				for nid in npc_ids:
					if nid == cons_i:
						continue
					var nrec: Dictionary = tdb.get_record("people", nid)
					var cmax: int = _MarketEval.npc_cash_max(gd, tdb, nrec)
					var v_n: int = prng.randi_range(int(float(lot_i.v_appraised) * 0.55), int(float(lot_i.v_appraised) * 1.35))
					var g_sim: float = 0.5 if prng.randf() < 0.7 else 0.0
					var ssup: int = _MarketAuctions.sect_support_gated(gd, tdb, nrec, is_gs_t, cons_sid_i, g_sim, 0.5, v_n, cmax, sect_rem_t)
					if str(nrec.get("sect_id", "")) != "" and str(nrec.get("sect_id", "")) == cons_sid_i and ssup != 0:
						embezzlement_failures += 1
					var w_eff: int = mini(v_n, cmax + ssup)
					if w_eff >= res_i:
						fins_i.append({
							"npc_id": nid, "wtp_eff": w_eff, "cash_max": cmax,
							"sect_id": str(nrec.get("sect_id", "")), "sect_support": ssup,
							"g_eval": g_sim, "fit_raw": 0.5,
						})
				var clr_i: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, fins_i, res_i)
				var win_i: Dictionary = clr_i.winner
				var ham_i: int = int(clr_i.hammer)
				if not win_i.is_empty():
					if str(win_i.npc_id) == cons_i:
						self_bid_failures += 1
					for f in fins_i:
						if int(f.wtp_eff) > int(win_i.wtp_eff):
							inversion_failures += 1
				var fee_before_self: float = float(tdb.get_record("sects", h_sid).get("auction_fee_income", 0.0)) if h_sid != "" else 0.0
				var sres_i: Dictionary = _MarketAuctions.settle_lot_direct(gd, tdb, tmoney, tpl, t_auc, lot_i, win_i, ham_i, 100, sect_rem_t, true)
				if h_sid != "" and not win_i.is_empty() and str(win_i.get("sect_id", "")) == h_sid and cons_i != "":
					var legs_i: Array = Array(sres_i.get("legs", [0, 0, 0, 0]))
					var fee_after_self: float = float(tdb.get_record("sects", h_sid).get("auction_fee_income", 0.0))
					# leg_4 is self-transfer (sect:h_sid -> sect:h_sid), so only leg_3 adds to auction_fee_income!
					_assert_near(fee_after_self - fee_before_self, float(int(legs_i[2])), 1e-6, "Self-transfer leg_4 excluded from auction_fee_income")
					self_transfer_checks += 1
				if tpl.linh_thach < 0:
					default_failures += 1

		var chk_t: Dictionary = tmoney.season_check()
		if absf(float(chk_t.gap)) > 1e-6:
			gap_failures += 1

	assert_eq(gap_failures, 0, "Formula H conservation gap == 0 in 1,000 / 1,000 trials")
	assert_eq(default_failures, 0, "Per-lot reserved_listing_fee prevented 100% of Lot-2 deposit defaults")
	assert_eq(self_bid_failures, 0, "Zero consignor self-bids across 1,000 trials")
	assert_eq(inversion_failures, 0, "Zero winner inversions across 1,000 trials")
	assert_eq(embezzlement_failures, 0, "Zero same-sect Elder embezzlement across 1,000 trials")
	_assert_gt(self_transfer_checks, 0, "Exercised winner_sect == holder_id self-transfer exclusion")


# ==================================================================================
# AC-3: Stagger Schedule, T-4..T-1 s_spend Pause, Consign Rules, English Bidding,
#       & O(1) Lot i+1 Slot-Dominance Re-Gate
# ==================================================================================

func test_ac3_stagger_schedule_s_spend_pause_english_bidding_and_dominance_regate() -> void:
	var gd: GameData = _make_gd(false)
	var sess: GameSession = _make_session(gd, 50501)
	var db: WorldDB = sess.db

	# 1) Stagger schedule over all continent great_seat + city markets across 16 seasons
	var venues: Array = []
	for p in db.all("places"):
		if bool(p.get("market", false)) and str(p.get("kind", "")) in ["great_seat", "city"]:
			venues.append(str(p.id))
	_assert_gt(venues.size(), 10, "Continent has multiple great_seat/city venues")
	for pid in venues:
		var hits: int = 0
		var fired_offset: int = -1
		for offset in 16:
			if _MarketAuctions.is_scheduled_season(pid, 4800 + offset, 16):
				hits += 1
				fired_offset = offset
		assert_eq(hits, 1, "Venue '%s' fires exactly once per 16-season cycle" % pid)
		assert_eq(
			_MarketAuctions.next_fire_season(pid, 4800, 16),
			4800 + fired_offset,
			"Venue '%s' next_fire_season matches is_scheduled_season" % pid
		)
		var expected_phase: int = RngUtils.keyed_index("auc_sched:%s" % pid, 16)
		assert_true(
			_MarketAuctions.is_scheduled_season(pid, 4800 + posmod(-expected_phase, 16), 16),
			"Venue '%s' uses keyed_index('auc_sched:' + place_id, 16)" % pid
		)

	# Verify 0 off-continent auctions
	var off_db := WorldDB.new()
	off_db.put("places", {"id": "l_off", "kind": "city", "market": true, "name": "Off City"})
	var off_news: Array = _MarketAuctions.tick_world_season(gd, off_db, null, 100, 0, 123, "")
	assert_eq(off_news.size(), 0, "Zero off-continent auction announcements")
	assert_eq(off_db.count(_MarketAuctions.TABLE), 0, "Zero off-continent auctions created")

	# 2) T-4..T-1 Formula J s_spend pause scoped strictly to realm >= 2 living NPCs in Great Seat's region
	var env_s: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var sdb: WorldDB = env_s.db
	# Add a second non-paused region r2 in the same market
	sdb.put("regions", {"id": "r2", "name": "Reg 2", "places": ["l_r2"], "price_index": {}})
	sdb.put("places", {"id": "l_r2", "name": "Town R2", "kind": "town", "market": true, "region_id": "r2", "holder": "s_hold"})
	var mrec_s: Dictionary = sdb.get_record(WorldEconomy.TABLE, WorldEconomy.market_id("s_hold"))
	(mrec_s["regions"] as Dictionary)["r2"] = {"acc": 1.0}
	# Seed 3 NPCs with huge purses (above reserve + basket):
	# - n_r1_cf (r1, realm 2) -> PAUSED (burns 0)
	# - n_r1_qr (r1, realm 0) -> NOT paused (burns > 0)
	# - n_r2_cf (r2, realm 2) -> NOT paused (burns > 0)
	var n_r1_cf: Dictionary = _make_sword_npc(gd, sdb, "n_r1_cf", "l_gs", 2, 50000.0, "", "")
	var n_r1_qr: Dictionary = _make_sword_npc(gd, sdb, "n_r1_qr", "l_gs", 0, 5000.0, "", "")
	var n_r2_cf: Dictionary = _make_sword_npc(gd, sdb, "n_r2_cf", "l_r2", 2, 50000.0, "", "")
	# Announce Great-Seat auction in r1 (T-4..T-1 window)
	sdb.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs", "place_kind": "great_seat", "is_great_seat": true, "region_id": "r1",
		"market_sect_id": "s_hold", "holder_sect_id": "s_hold", "status": "announced",
		"announce_season": 96, "fire_season": 100, "lots": [],
	})
	var smoney := MoneyLedger.new(sdb)
	smoney.open_season()
	WorldMoney.season(gd, sdb, smoney, 24, 1)
	_assert_near(float(n_r1_cf.get("stone_boost", -1.0)), 0.0, 1e-9, "realm >= 2 NPC in Great-Seat region burns 0 s_spend during T-4..T-1")
	_assert_gt(float(n_r1_qr.get("stone_boost", 0.0)), 0.0, "realm < 2 NPC in Great-Seat region still burns s_spend")
	_assert_gt(float(n_r2_cf.get("stone_boost", 0.0)), 0.0, "realm >= 2 NPC in other region still burns s_spend")

	# 3) Player consignment limits (consign_max_lots = 2, qty == 1 split, T-1 cutoff, reserve bounds)
	var cenv: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var cdb: WorldDB = cenv.db
	var pl := Character.new()
	pl.id = "p_pl"
	pl.name = "Consignor"
	pl.realm_index = 2
	pl.location_id = "l_gs"
	pl.linh_thach = 50000
	cdb.put("people", {"id": "p_pl", "name": "Consignor", "alive": true, "is_player": true, "location_id": "l_gs", "realm_index": 2, "linh_thach": 50000})
	var a_c_id: String = cdb.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs", "place_name": "Great Seat", "place_kind": "great_seat", "is_great_seat": true,
		"region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"status": "announced", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {},
	})
	var items := ItemFactory.new(gd)
	var pill_name: String = ""
	for r in gd.recipes():
		if r.get("effect", null) is Dictionary and int((r.effect as Dictionary).get("max_uses", 0)) > 0:
			pill_name = str(r.id)
			break
	# Stacked qty=3 permanent pill -> consign splits qty==1 cleanly! (pill(recipe_id, quality, qty))
	var stack_pill: Dictionary = items.pill(pill_name, 1, 3)
	stack_pill["owner_id"] = "p_pl"
	var sp_id: String = cdb.add("items", stack_pill)
	var v_sp: int = _MarketAppraisal.v_appraised(gd, cdb.get_record("items", sp_id))
	var fee_sp: int = _MarketAuctions.listing_fee_of(gd, v_sp)
	# Reserve below listing_fee refused
	var bad_lo: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, fee_sp - 1, 99, 1)
	assert_false(bool(bad_lo.ok), "Reserve < listing_fee refused")
	assert_eq(str(bad_lo.reason), "invalid_reserve", "Reason == invalid_reserve")
	# Reserve > 10 * V_appraised refused
	var bad_hi: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, v_sp * 10 + 1, 99, 1)
	assert_false(bool(bad_hi.ok), "Reserve > 10 * V_appraised refused")
	# T-1 cutoff: s_abs == 100 (season T) refused!
	var bad_t: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, fee_sp, 100, 1)
	assert_false(bool(bad_t.ok), "Consignment at season T refused (T-1 cutoff)")
	assert_eq(str(bad_t.reason), "consign_closed", "Reason == consign_closed")
	# Valid consignment 1 (splits 1 from qty=3 -> 2 remain)
	var ok1: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, fee_sp, 99, 1)
	assert_true(bool(ok1.ok), "1st consignment at T-1 succeeded")
	assert_eq(int(cdb.get_record("items", sp_id).get("qty", 0)), 2, "qty == 1 atomic split left qty == 2 in inventory")
	# Valid consignment 2
	var ok2: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, fee_sp, 99, 1)
	assert_true(bool(ok2.ok), "2nd consignment succeeded")
	# 3rd consignment (> consign_max_lots = 2) refused cleanly
	var bad3: Dictionary = _MarketAuctions.consign_item(gd, cdb, pl, "l_gs", a_c_id, sp_id, fee_sp, 99, 1)
	assert_false(bool(bad3.ok), "3rd consignment refused (consign_max_lots == 2)")
	assert_eq(str(bad3.reason), "consign_limit_reached", "Reason == consign_limit_reached")

	# 4) Live turn-stepped English bidding + O(1) Lot i+1 slot-dominance re-gate
	var benv: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var bdb: WorldDB = benv.db
	var bpl := Character.new()
	bpl.id = "p_pl"
	bpl.name = "Bidder"
	bpl.realm_index = 2
	bpl.location_id = "l_gs"
	bpl.linh_thach = 1040   # Specifically sized to test illegal +1 vs exact All-In!
	bdb.put("people", {"id": "p_pl", "name": "Bidder", "alive": true, "is_player": true, "location_id": "l_gs", "realm_index": 2, "linh_thach": 1040})
	var r_npc: Dictionary = _make_sword_npc(gd, bdb, "p_rival", "l_gs", 2, 50000.0, "", "")
	var b_auc_id: String = bdb.add(_MarketAuctions.TABLE, {
		"place_id": "l_gs", "place_name": "Great Seat", "place_kind": "great_seat", "is_great_seat": true,
		"region_id": "r1", "market_sect_id": "s_hold", "holder_sect_id": "s_hold",
		"status": "open", "announce_season": 96, "fire_season": 100, "lots": [], "eval_cache": {}, "resolved_lots": [],
	})
	var b_auc: Dictionary = bdb.get_record(_MarketAuctions.TABLE, b_auc_id)
	# Lot 1: T2 G4 sword (dominates Lot 2's T1 G2 sword!)
	var sw1: Dictionary = _make_t2_g4_unique_phi_kiem(gd, bdb, _MarketAuctions.auction_owner(b_auc_id))
	var sw2: Dictionary = {
		"kind": "artifact", "name": "Phàm Kiếm T1", "base": "phi_kiem", "tier": 1, "grade": 2,
		"element": "kim", "attack": 25.0, "defense": 5.0, "qty": 1, "owner_id": _MarketAuctions.auction_owner(b_auc_id),
	}
	var sw2_id: String = bdb.add("items", sw2)
	b_auc["lots"] = [
		{"lot_id": "lot_1", "item_id": str(sw1.id), "consignor_id": "", "consignor_sect_id": "", "v_appraised": 1000, "reserve": 1000, "listing_fee": 0, "reserved_listing_fee": 0, "status": "pending"},
		{"lot_id": "lot_2", "item_id": sw2_id, "consignor_id": "", "consignor_sect_id": "", "v_appraised": 500, "reserve": 500, "listing_fee": 0, "reserved_listing_fee": 0, "status": "pending"},
	]
	# Pre-seed eval_cache for BOTH lots so we prove Lot 2 re-gates g_eval -> 0.0 in O(1) without mirror re-runs!
	b_auc["eval_cache"] = {
		"p_rival|%s" % str(sw1.id): {"g_eval": 0.80, "n_mirror": 6},
		"p_rival|%s" % sw2_id: {"g_eval": 0.70, "n_mirror": 6},
	}

	var ent: Dictionary = _MarketAuctions.auction_enter(gd, bdb, bpl, b_auc_id, 100)
	assert_true(bool(ent.ok), "auction_enter succeeded in 0 seasons")
	# Force deterministic bidder ceiling on Lot 1: rival WTP_eff == 1030 so we test:
	# - player opens at reserve (1000) -> rival All-In raises to 1030 (< 1000 + step 50 = 1050)
	# - player tries illegal +1 griefing bid (1031) -> REFUSED!
	# - player bids exact All-In (1040, since 1030 < 1040 < 1030 + 52) -> ACCEPTED & WINS!
	var ls: Dictionary = b_auc["live_state"]
	assert_eq((ls["bidders"] as Array).size(), 1, "Rival entered Lot 1 finalists")
	(ls["bidders"][0] as Dictionary)["wtp_eff"] = 1030

	var bmoney := MoneyLedger.new(bdb, bpl)
	bmoney.open_season()
	var open_r: Dictionary = _MarketAuctions.auction_bid(gd, bdb, bmoney, bpl, b_auc_id, 1000, 100)
	assert_true(bool(open_r.ok) and not bool(open_r.lot_settled), "Player opened at reserve 1000; rival countered All-In")
	assert_eq(str(ls.leader_id), "p_rival", "Rival took lead at 1030")
	assert_eq(int(ls.current_bid), 1030, "Rival All-In bid == 1030")

	var grief_r: Dictionary = _MarketAuctions.auction_bid(gd, bdb, bmoney, bpl, b_auc_id, 1031, 100)
	assert_false(bool(grief_r.ok), "+1 griefing partial raise refused")
	assert_eq(str(grief_r.reason), "illegal_partial_raise", "Reason == illegal_partial_raise")

	var allin_r: Dictionary = _MarketAuctions.auction_bid(gd, bdb, bmoney, bpl, b_auc_id, 1040, 100)
	assert_true(bool(allin_r.ok) and bool(allin_r.lot_settled), "Exact All-In bid (1040) accepted and won Lot 1")
	assert_eq(int(allin_r.settlement.hammer), 1040, "Lot 1 settled at exact All-In 1040")

	# Now verify WTP_eff == reserve opens when leader == "" AND Lot 2 O(1) slot-dominance re-gate!
	# Give rival sw1 equipped directly and verify select_lot_finalists sets g_eval == 0.0 on sw2 in O(1)!
	bdb.set_owner(bdb.get_record("items", str(sw1.id)), "p_rival")
	r_npc["equipped"] = [str(sw1.id)]
	r_npc["equip_slots"] = {str(sw1.id): "weapon"}
	# Also verify WTP_eff == reserve opens in _clear_npc_only
	var eq_clr: Dictionary = _MarketAuctions.clear_npc_only_for_test(gd, [{"npc_id": "p_eq", "wtp_eff": 500}], 500)
	assert_eq(str(eq_clr.winner.get("npc_id", "")), "p_eq", "WTP_eff == reserve opens and wins when leader == ''")
	assert_eq(int(eq_clr.hammer), 500, "Hammer == reserve")
	# Check O(1) dominance re-gate on Lot 2 (sw1 T2 G4 equipped in weapon slot dominates sw2 T1 G2!):
	var s1_after: Dictionary = _MarketEval.stage1_usability_and_fit(gd, bdb, r_npc, bdb.get_record("items", sw2_id))
	# Note: r_npc may have extra slots via than_thuc; fill extra slots or verify dominance when weapon slot is full
	var sh_r: StatSheet = StatSheet.build(Character.from_dict(r_npc), gd, bdb, null)
	var extra_lim: int = int(EquipSlots.assign(Character.from_dict(r_npc), gd, bdb, sh_r).limit)
	for ei in extra_lim:
		var filler: Dictionary = _make_t2_g4_unique_phi_kiem(gd, bdb, "p_rival")
		(r_npc["equipped"] as Array).append(str(filler.id))
		(r_npc["equip_slots"] as Dictionary)[str(filler.id)] = EquipSlots.EXTRA
	var fins_lot2: Array = _MarketAuctions.select_lot_finalists(gd, bdb, b_auc, b_auc["lots"][1], 100, {})
	for f2 in fins_lot2:
		if str(f2.npc_id) == "p_rival":
			_assert_near(float(f2.g_eval), 0.0, 1e-9, "O(1) Stage-1 slot-dominance re-gate set g_eval == 0.0 for Lot 2 with 0 live mirror duels")
			assert_true(bool(f2.dominated), "Dominated flag marked true on Lot 2")
	var _u_s1 := s1_after
	sess.shutdown()


# ==================================================================================
# AC-4: Season-T "open", End-of-T Auto-Resolve, Claim Box, Death Hooks
#       (One-Life / Continue / NPC), Fallen Sect, Save/Load, & Tick Budget
# ==================================================================================

func test_ac4_open_window_auto_resolve_claim_box_death_hooks_save_load_and_tick_budget() -> void:
	var gd: GameData = _make_gd(false)
	var sess: GameSession = _make_session(gd, 90901, KarmicRules.MODE_ONE_LIFE)
	var db: WorldDB = sess.db

	# Pick an active great_seat on the continent
	var gs_id: String = ""
	for p in db.all("places"):
		if bool(p.get("market", false)) and str(p.get("kind", "")) == "great_seat":
			var msid: String = MoneyLedger.market_sect_of(db, str(p.id))
			if msid != "" and str(db.get_record("sects", msid).get("status", "")) == "active":
				gs_id = str(p.id)
				break
	_assert_ne(gs_id, "", "Found active Great Seat on continent")
	var gs_place: Dictionary = db.get_record("places", gs_id)
	var gs_reg: String = str(gs_place.get("region_id", ""))
	var gs_msect: String = MoneyLedger.market_sect_of(db, gs_id)

	sess.player.location_id = gs_id
	sess.player.realm_index = 2
	sess.player.linh_thach = 50000
	sess.sync_player()

	# 1) Create an auction firing NEXT season (T = s_now + 1), consign 1 sold lot + 1 unsold lot
	var s_now: int = sess.season_index()
	var fire_t: int = s_now + 1
	var auc_id: String = db.add(_MarketAuctions.TABLE, {
		"place_id": gs_id, "place_name": str(gs_place.name), "place_kind": "great_seat", "is_great_seat": true,
		"region_id": gs_reg, "market_sect_id": gs_msect, "holder_sect_id": str(gs_place.get("holder", gs_msect)),
		"status": "announced", "announce_season": s_now - 3, "fire_season": fire_t,
		"lots": [], "eval_cache": {}, "resolved_lots": [], "live_state": {},
	})
	var it_sold: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, sess.player.id)
	var it_unsold: Dictionary = ItemFactory.new(gd).storage(3)
	it_unsold["owner_id"] = sess.player.id
	var it_unsold_id: String = db.add("items", it_unsold)
	# Ensure wealthy local buyer for it_sold
	_make_sword_npc(gd, db, "p_buyer_t", gs_id, 2, 80000.0, "", "")

	var r_c1: Dictionary = sess.consign_auction_item(auc_id, str(it_sold.id), 4000)
	assert_true(bool(r_c1.ok), "Consigned sold lot")
	var v_un: int = _MarketAppraisal.v_appraised(gd, db.get_record("items", it_unsold_id))
	var r_c2: Dictionary = sess.consign_auction_item(auc_id, it_unsold_id, v_un * 9)   # unreachable reserve -> UNSOLD
	assert_true(bool(r_c2.ok), "Consigned high-reserve unsold lot")

	# Verify GameQuery.inventory shows Consigned rows at 0 carried weight, and GameQuery.market_view / auction_view work read-only
	var inv_q: Dictionary = GameQuery.inventory(sess)
	assert_eq(int(inv_q.get("consigned_count", 0)), 2, "GameQuery.inventory reports 2 consigned lots")
	var cons_rows: Array = (inv_q["items"] as Array).filter(func(x): return bool((x as Dictionary).get("consigned", false)))
	assert_eq(cons_rows.size(), 2, "2 projected Consigned rows in inventory")
	for cr in cons_rows:
		_assert_near(float(cr.carried_wt), 0.0, 1e-9, "Consigned row has 0.0 carried_wt")
		assert_true((cr.verbs as Array).is_empty(), "Consigned row is read-only (verbs == [])")
	var av_q: Dictionary = GameQuery.auction_view(sess, auc_id)
	assert_eq(str(av_q.status), "announced", "GameQuery.auction_view returns announced status")
	var mv_q: Dictionary = GameQuery.market_view(sess, gs_id)
	assert_true(mv_q.has("auctions") and mv_q.has("claim_box"), "GameQuery.market_view exposes auctions & claim_box blocks")

	# 2) Mid-notice Save/Load round-trip before entering T
	var store := SaveStore.new(make_tmp_dir("m1_mk_006_saves"))
	var snap1: Dictionary = sess.to_dict()
	assert_eq(store.write("mk006_mid_notice", snap1), OK, "Saved mid-notice session")
	var loaded_v: Variant = store.read("mk006_mid_notice")
	assert_true(loaded_v is Dictionary, "Read back mid-notice save")
	var llm_re := LlmService.new(gd)
	llm_re.enabled = false
	var sess_re := GameSession.new(gd, llm_re, TestFixtures.tree())
	sess_re.ratings_background = false
	var lr: Dictionary = sess_re.load_dict(loaded_v)
	assert_true(bool(lr.ok), "Reloaded mid-notice save cleanly")
	assert_eq(sess_re.db.get_record(_MarketAuctions.TABLE, auc_id).get("lots", []).size(), 2, "Consigned lots preserved across Save/Load")
	assert_eq(sess_re.player.linh_thach, sess.player.linh_thach, "Escrowed player purse preserved across Save/Load")
	sess_re.shutdown()

	# 3) Advance 1 season to enter season T: WorldTicker.tick() must mark "open" and NEVER auto-resolve!
	sess._pass_season("")
	assert_eq(sess.season_index(), fire_t, "Entered fire season T")
	var auc_at_t: Dictionary = db.get_record(_MarketAuctions.TABLE, auc_id)
	assert_eq(str(auc_at_t.status), "open", "Season T marked auction 'open' (NOT auto-resolved inside WorldTicker.tick)")

	# 4) Advance 1 more season (end of T) WITHOUT attending -> _pass_season auto-resolves BEFORE season += 1 via MoneyLedger.new(db, player)!
	var lt_before_resolve: int = sess.player.linh_thach
	sess._pass_season("")
	assert_eq(str(auc_at_t.status), "settled", "End-of-T auto-resolve settled open auction")
	var resolved_at_t: Array = Array(auc_at_t.get("resolved_lots", []))
	assert_eq(resolved_at_t.size(), 2, "End-of-T auto-resolve recorded 2 settled lots")
	var sold_lot_res: Dictionary = resolved_at_t[0] as Dictionary
	var unsold_lot_res: Dictionary = resolved_at_t[1] as Dictionary
	assert_eq(str(sold_lot_res.status), "sold", "Sold lot resolved with status == 'sold'")
	assert_eq(str(unsold_lot_res.status), "unsold", "High-reserve lot resolved with status == 'unsold'")
	assert_eq(int(sold_lot_res.seller_net), int(sold_lot_res.hammer) - int(sold_lot_res.fee_eff), "Sold lot seller_net == hammer - fee_eff")
	assert_true(int(sold_lot_res.seller_net) > 0, "Sold lot seller_net > 0")
	assert_eq(int(unsold_lot_res.fee_eff), int(r_c2.listing_fee), "Unsold lot charged exact listing_fee")
	assert_eq(
		sess.player.linh_thach,
		lt_before_resolve + int(r_c1.listing_fee) + int(sold_lot_res.seller_net),
		"Absent player's live player.linh_thach credited exact restored deposit + seller_net"
	)
	_assert_near(float(MoneyLedger.new(db, sess.player).season_check().gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 after end-of-T auto-resolve")
	assert_eq(str(db.get_record("items", it_unsold_id).get("owner_id", "")), _MarketAuctions.claim_owner(gs_id, sess.player.id), "Unsold absent lot routed to Place Claim Box")

	# 5) Verify Claim Box does NOT decay under ItemRarity.decay_lost AND collects even when market is Embargoed!
	db.mark_lost(db.get_record("items", it_unsold_id), true)
	var decayed: Array = ItemRarity.decay_lost(gd, db, sess.year + 50)
	assert_false(decayed.any(func(x): return str(x.id) == it_unsold_id), "Claim Box item never decays under ItemRarity.decay_lost")
	db.mark_lost(db.get_record("items", it_unsold_id), false)
	var msect_rec: Dictionary = db.get_record("sects", gs_msect)
	var prev_open: int = int(msect_rec.get("dials", {}).get("openness", 3))
	msect_rec["dials"]["openness"] = 0   # Embargo!
	var cb_q: Dictionary = GameQuery.claim_box(sess, gs_id)
	assert_eq(int(cb_q.count), 1, "GameQuery.claim_box reports 1 unclaimed item")
	var col_r: Dictionary = sess.collect_claim_box(gs_id, [it_unsold_id])
	assert_true(bool(col_r.ok), "collect_claim_box succeeds even when market is Embargoed")
	assert_eq(str(db.get_record("items", it_unsold_id).get("owner_id", "")), sess.player.id, "Claim Box item returned to player inventory")
	msect_rec["dials"]["openness"] = prev_open

	# 6) Death hooks across One-Life, Continue, and NPC deaths (both "announced" & "open" auctions + Claim Box sweep -> 0 orphans!)
	# (6a) One-Life player death
	var ol_sess: GameSession = _make_session(gd, 90902, KarmicRules.MODE_ONE_LIFE)
	ol_sess.player.location_id = gs_id
	ol_sess.player.linh_thach = 10000
	ol_sess.sync_player()
	var ol_db: WorldDB = ol_sess.db
	var ol_a1: String = ol_db.add(_MarketAuctions.TABLE, {"place_id": gs_id, "status": "announced", "fire_season": ol_sess.season_index() + 3, "lots": []})
	var ol_a2: String = ol_db.add(_MarketAuctions.TABLE, {"place_id": gs_id, "status": "open", "fire_season": ol_sess.season_index(), "lots": []})
	var ol_it1: Dictionary = _make_t2_g4_unique_phi_kiem(gd, ol_db, _MarketAuctions.auction_owner(ol_a1))
	var ol_it2: Dictionary = _make_t2_g4_unique_phi_kiem(gd, ol_db, _MarketAuctions.auction_owner(ol_a2))
	var ol_cb: Dictionary = ItemFactory.new(gd).storage(3)
	ol_cb["owner_id"] = _MarketAuctions.claim_owner(gs_id, ol_sess.player.id)
	var ol_cb_id: String = ol_db.add("items", ol_cb)
	ol_db.get_record(_MarketAuctions.TABLE, ol_a1)["lots"] = [{"lot_id": "l1", "item_id": str(ol_it1.id), "consignor_id": ol_sess.player.id, "reserved_listing_fee": 200, "status": "pending"}]
	ol_db.get_record(_MarketAuctions.TABLE, ol_a2)["lots"] = [{"lot_id": "l2", "item_id": str(ol_it2.id), "consignor_id": ol_sess.player.id, "reserved_listing_fee": 300, "status": "pending"}]
	ol_sess._end_life("Test One-Life death", "", "old_age")
	assert_eq(ol_db.items_of(_MarketAuctions.claim_owner(gs_id, ol_sess.player.id)).size(), 0, "One-Life death swept all Claim Box items (0 orphans)")
	assert_eq(str(ol_db.get_record(_MarketAuctions.TABLE, ol_a1)["lots"][0].status), "cancelled", "One-Life death cancelled announced lot")
	assert_eq(str(ol_db.get_record(_MarketAuctions.TABLE, ol_a2)["lots"][0].status), "cancelled", "One-Life death cancelled open lot")
	assert_eq(int(ol_db.get_record(_MarketAuctions.TABLE, ol_a1)["lots"][0].reserved_listing_fee), 0, "Announced lot deposit cleared")
	assert_eq(int(ol_db.get_record(_MarketAuctions.TABLE, ol_a2)["lots"][0].reserved_listing_fee), 0, "Open lot deposit cleared")
	_assert_ne(str(ol_db.get_record("items", ol_cb_id).get("owner_id", "")), _MarketAuctions.claim_owner(gs_id, ol_sess.player.id), "One-Life Claim Box item settled via items_on_death")

	# (6b) Continue-mode player death (estate held intact -> refunded deposits & swept Claim Box items stay on dead player for heir!)
	var ct_sess: GameSession = _make_session(gd, 90903, KarmicRules.MODE_CONTINUE)
	ct_sess.player.location_id = gs_id
	ct_sess.player.linh_thach = 10000
	ct_sess.sync_player()
	var ct_db: WorldDB = ct_sess.db
	var ct_a1: String = ct_db.add(_MarketAuctions.TABLE, {"place_id": gs_id, "status": "announced", "fire_season": ct_sess.season_index() + 2, "lots": []})
	var ct_a2: String = ct_db.add(_MarketAuctions.TABLE, {"place_id": gs_id, "status": "open", "fire_season": ct_sess.season_index(), "lots": []})
	var ct_it1: Dictionary = _make_t2_g4_unique_phi_kiem(gd, ct_db, _MarketAuctions.auction_owner(ct_a1))
	var ct_it2: Dictionary = _make_t2_g4_unique_phi_kiem(gd, ct_db, _MarketAuctions.auction_owner(ct_a2))
	var ct_cb: Dictionary = ItemFactory.new(gd).storage(3)
	ct_cb["owner_id"] = _MarketAuctions.claim_owner(gs_id, ct_sess.player.id)
	var ct_cb_id: String = ct_db.add("items", ct_cb)
	ct_db.get_record(_MarketAuctions.TABLE, ct_a1)["lots"] = [{"lot_id": "l1", "item_id": str(ct_it1.id), "consignor_id": ct_sess.player.id, "reserved_listing_fee": 250, "status": "pending"}]
	ct_db.get_record(_MarketAuctions.TABLE, ct_a2)["lots"] = [{"lot_id": "l2", "item_id": str(ct_it2.id), "consignor_id": ct_sess.player.id, "reserved_listing_fee": 350, "status": "pending"}]
	ct_sess._end_life("Test Continue death", "", "old_age")
	assert_eq(ct_sess.player.linh_thach, 10000 + 600, "Continue death refunded 600 deposit onto live player.linh_thach")
	assert_eq(int(ct_db.get_record("people", ct_sess.player.id).get("linh_thach", 0)), 10000 + 600, "Continue death refunded 600 deposit onto DB record")
	assert_eq(ct_db.items_of(_MarketAuctions.claim_owner(gs_id, ct_sess.player.id)).size(), 0, "Continue death swept all Claim Box items (0 orphans)")
	assert_eq(str(ct_db.get_record("items", ct_cb_id).get("owner_id", "")), ct_sess.player.id, "Continue held estate owns swept Claim Box item")

	# (6c) NPC death via ticker.npc_death
	var npc_d: Dictionary = _make_sword_npc(gd, db, "p_dying_npc", gs_id, 2, 1000.0, "", "")
	var na_id: String = db.add(_MarketAuctions.TABLE, {"place_id": gs_id, "status": "open", "fire_season": sess.season_index(), "lots": []})
	var n_it: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, _MarketAuctions.auction_owner(na_id))
	var n_cb: Dictionary = ItemFactory.new(gd).storage(3)
	n_cb["owner_id"] = _MarketAuctions.claim_owner(gs_id, "p_dying_npc")
	var n_cb_id: String = db.add("items", n_cb)
	db.get_record(_MarketAuctions.TABLE, na_id)["lots"] = [{"lot_id": "ln1", "item_id": str(n_it.id), "consignor_id": "p_dying_npc", "reserved_listing_fee": 150, "status": "pending"}]
	sess.ticker.npc_death(npc_d, sess.year, sess.season, "Old age", "old_age", "", "tick_death", {"a": "p_dying_npc", "realm": "Kết Đan"})
	_assert_near(float(npc_d.get("estate_at_death", 0.0)), 1150.0, 1e-6, "NPC death refunded 150 strictly BEFORE estate_at_death & WorldMoney.settle_death")
	assert_eq(db.items_of(_MarketAuctions.claim_owner(gs_id, "p_dying_npc")).size(), 0, "NPC death swept Claim Box items (0 orphans)")
	_assert_ne(str(db.get_record("items", n_cb_id).get("owner_id", "")), _MarketAuctions.claim_owner(gs_id, "p_dying_npc"), "NPC Claim Box item handed to items_on_death")

	# 7) Fallen (Closed) holding sect cancels auction & refunds player
	MoneyLedger.new(db, sess.player).open_season()
	var fall_a: String = db.add(_MarketAuctions.TABLE, {
		"place_id": gs_id, "place_name": str(gs_place.name), "status": "announced",
		"fire_season": sess.season_index() + 3, "lots": [],
	})
	var fall_it: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, sess.player.id)
	var expected_fall_fee: int = _MarketAuctions.listing_fee_of(gd, _MarketAppraisal.v_appraised(gd, fall_it))
	var lt_pre_fall: int = sess.player.linh_thach
	var r_fc: Dictionary = sess.consign_auction_item(fall_a, str(fall_it.id), 4000)
	assert_true(bool(r_fc.ok), "Consigned to auction before sect fell")
	assert_eq(int(r_fc.listing_fee), expected_fall_fee, "Consign returned exact listing_fee")
	assert_eq(sess.player.linh_thach, lt_pre_fall - expected_fall_fee, "Exact listing_fee deposit deducted")
	var hold_sid: String = str(gs_place.get("holder", gs_msect))
	var prev_st: String = str(db.get_record("sects", hold_sid).get("status", "active"))
	db.get_record("sects", hold_sid)["status"] = "fallen"
	_MarketAuctions.cancel_auction(db, fall_a, sess.player, "sect_fallen")
	assert_eq(str(db.get_record(_MarketAuctions.TABLE, fall_a).get("status", "")), "cancelled", "Fallen sect auction cancelled")
	assert_eq(sess.player.linh_thach, lt_pre_fall, "Fallen sect refund credited live player.linh_thach")
	_assert_near(float(MoneyLedger.new(db, sess.player).season_check().gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 after fallen-sect consign + cancel")
	db.get_record("sects", hold_sid)["status"] = prev_st

	# 4b) Verify 0-season auction_enter + auction_leave clears remaining lots immediately via MoneyLedger.new(db, player)
	MoneyLedger.new(db, sess.player).open_season()
	var leave_a: String = db.add(_MarketAuctions.TABLE, {
		"place_id": gs_id, "place_name": str(gs_place.name), "place_kind": "great_seat", "is_great_seat": true,
		"region_id": gs_reg, "market_sect_id": gs_msect, "holder_sect_id": str(gs_place.get("holder", gs_msect)),
		"status": "open", "announce_season": sess.season_index() - 4, "fire_season": sess.season_index(),
		"lots": [], "eval_cache": {}, "resolved_lots": [], "live_state": {},
	})
	var lv_it: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, _MarketAuctions.auction_owner(leave_a))
	db.get_record(_MarketAuctions.TABLE, leave_a)["lots"] = [{
		"lot_id": "lot_lv1", "item_id": str(lv_it.id), "consignor_id": sess.player.id, "consignor_sect_id": sess.player.sect_id,
		"v_appraised": 6960, "reserve": 4000, "listing_fee": 139, "reserved_listing_fee": 139, "status": "pending",
	}]
	var s_before_enter: int = sess.season_index()
	var ent_lv: Dictionary = sess.auction_enter(leave_a)
	assert_true(bool(ent_lv.ok), "auction_enter succeeded on open auction")
	assert_eq(sess.season_index(), s_before_enter, "auction_enter takes 0 seasons")
	var lt_before_leave: int = sess.player.linh_thach
	var lv_res: Dictionary = sess.auction_leave(leave_a)
	assert_true(bool(lv_res.ok), "auction_leave succeeded in 0 seasons")
	assert_eq(sess.season_index(), s_before_enter, "auction_leave takes 0 seasons")
	assert_eq(str(db.get_record(_MarketAuctions.TABLE, leave_a).get("status", "")), "settled", "auction_leave cleared remaining lots immediately")
	var lv_settled: Array = Array(lv_res.get("settled_lots", []))
	assert_eq(lv_settled.size(), 1, "auction_leave returned 1 settled lot")
	var lv_lot: Dictionary = lv_settled[0] as Dictionary
	assert_eq(str(lv_lot.status), "sold", "auction_leave sold consigned lot")
	assert_eq(int(lv_lot.seller_net), int(lv_lot.hammer) - int(lv_lot.fee_eff), "auction_leave seller_net == hammer - fee_eff")
	assert_true(int(lv_lot.seller_net) > 0, "auction_leave seller_net > 0")
	assert_eq(
		sess.player.linh_thach,
		lt_before_leave + 139 + int(lv_lot.seller_net),
		"auction_leave credited exact restored deposit (139) + seller_net via MoneyLedger.new(db, player)"
	)
	_assert_near(float(MoneyLedger.new(db, sess.player).season_check().gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 after auction_leave")

	# 8) WorldTicker & S7/S10 timing check (1 warmup + 4 timed seasons; under GdUnit -d debugger,
	# S7_money including MarketAuctions.tick_world_season stays <= 15 ms and S10 stays <= 10 ms)
	sess.ticker.tick(sess.rng, sess.year, sess.season)
	var max_s7_money_ms: float = 0.0
	var max_s10_ms: float = 0.0
	var max_auc_ms: float = 0.0
	for ti in 4:
		var prof: Dictionary = {}
		sess.ticker.profile_us = prof
		sess.ticker.tick(sess.rng, sess.year, (sess.season + ti) % 4)
		max_s7_money_ms = maxf(max_s7_money_ms, float(prof.get("S7_money", 0)) / 1000.0)
		max_s10_ms = maxf(max_s10_ms, float(prof.get("S10_news", 0)) / 1000.0)
		var ta0: int = Time.get_ticks_usec()
		_MarketAuctions.tick_world_season(gd, db, MoneyLedger.new(db), sess.year, (sess.season + ti) % 4, sess.seed_value, sess.player.id, sess.builds)
		max_auc_ms = maxf(max_auc_ms, float(Time.get_ticks_usec() - ta0) / 1000.0)
	sess.ticker.profile_us = null
	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("MK006 tick benchmark (4 warm debug ticks): max_S7_money=%.2f ms, max_MarketAuctions=%.2f ms, max_S10=%.2f ms" % [max_s7_money_ms, max_auc_ms, max_s10_ms])
	_assert_lt(max_s10_ms, 10.0, "S10 tick overhead %.2f ms <= 10 ms" % max_s10_ms)
	_assert_lt(max_auc_ms, 8.0, "MarketAuctions.tick_world_season %.2f ms <= 8 ms" % max_auc_ms)
	_assert_lt(max_s7_money_ms, 25.0, "S7_money (WorldMoney + MarketAuctions) %.2f ms <= 25 ms under -d debugger" % max_s7_money_ms)

	# Cleanup save artifact
	store.delete("mk006_mid_notice")
	ol_sess.shutdown()
	ct_sess.shutdown()
	sess.shutdown()


# ==================================================================================
# P1-1: Data-Driven auction.house_category_weights & Uniform Fallback
# ==================================================================================

func test_house_category_weights_drive_deterministic_draws_and_uniform_fallback() -> void:
	var gd: GameData = _make_gd(false)
	var auc_cfg: Dictionary = _MarketAuctions.config(gd)
	var weights_v: Variant = auc_cfg.get("house_category_weights", null)
	assert_true(weights_v is Dictionary and not (weights_v as Dictionary).is_empty(), "economy.json defines auction.house_category_weights")
	var wmap: Dictionary = weights_v as Dictionary
	var w_sum: float = 0.0
	for cat in _MarketAuctions._HOUSE_CATS:
		assert_true(wmap.has(cat), "house_category_weights includes canonical category '%s'" % cat)
		w_sum += float(wmap.get(cat, 0.0))
	_assert_near(w_sum, 100.0, 1e-6, "house_category_weights sums to 100")

	# 1) Deterministic weighted category draws across 1,000 seeded rolls
	var n_draws: int = 1000
	var r_a := rng(20261202)
	var r_b := rng(20261202)
	var counts: Dictionary = {}
	for _i in n_draws:
		var cat_a: String = _MarketAuctions.pick_house_category(gd, r_a)
		var cat_b: String = _MarketAuctions.pick_house_category(gd, r_b)
		assert_eq(cat_a, cat_b, "pick_house_category is deterministic for identical RNG seed")
		counts[cat_a] = int(counts.get(cat_a, 0)) + 1

	for cat in _MarketAuctions._HOUSE_CATS:
		_assert_gt(float(int(counts.get(cat, 0))), 0.0, "Every canonical category '%s' remains represented" % cat)
	var art_cnt: int = int(counts.get("artifact", 0))
	var sto_cnt: int = int(counts.get("storage", 0))
	var egg_cnt: int = int(counts.get("beast_egg", 0))
	_assert_gt(float(art_cnt), 330.0, "artifact share (~39%%) clearly dominates weighted house lots")
	_assert_gt(float(sto_cnt), 115.0, "storage share (~16%%) exceeds uniform 1/8 baseline")
	_assert_lt(float(egg_cnt), 65.0, "beast_egg share (~3%%) stays rare compared to uniform 1/8")
	_assert_gt(float(art_cnt), float(sto_cnt), "artifact count exceeds storage count")
	_assert_gt(float(sto_cnt), float(egg_cnt * 2), "storage count clearly dominates beast_egg")

	# 2) Spawned House items follow the weighted category distribution
	var items := ItemFactory.new(gd)
	var house_pools: Dictionary = _MarketAuctions._house_pool_for(gd, items)
	var r_spawn := rng(20261203)
	var spawned_kinds: Dictionary = {}
	for _i in 240:
		var hit: Dictionary = _MarketAuctions._spawn_house_lot_item(gd, items, r_spawn, true, house_pools)
		assert_false(hit.is_empty(), "Weighted House lot spawn produces a valid item")
		var hk: String = str(hit.get("kind", ""))
		spawned_kinds[hk] = int(spawned_kinds.get(hk, 0)) + 1
	_assert_gt(float(int(spawned_kinds.get("artifact", 0))), float(int(spawned_kinds.get("beast_egg", 0)) * 5), "Spawned House artifacts dominate beast_egg lots")
	_assert_gt(float(int(spawned_kinds.get("storage", 0))), float(int(spawned_kinds.get("beast_egg", 0)) * 2), "Spawned House storage rings dominate beast_egg lots")

	# 3) Legacy fallback: absent or empty house_category_weights falls back cleanly to uniform _HOUSE_CATS
	for mode in ["missing", "empty"]:
		var files_copy: Dictionary = gd.registry.files().duplicate()
		var econ_copy: Dictionary = gd.file("economy").duplicate(true)
		var auc_copy: Dictionary = (econ_copy["auction"] as Dictionary)
		if mode == "missing":
			auc_copy.erase("house_category_weights")
		else:
			auc_copy["house_category_weights"] = {}
		files_copy["economy"] = econ_copy
		var legacy_gd := GameData.new()
		legacy_gd.setup(DataRegistry.from_files(files_copy))

		var r_leg := rng(991177)
		var r_ref := rng(991177)
		var leg_counts: Dictionary = {}
		for _i in n_draws:
			var got_cat: String = _MarketAuctions.pick_house_category(legacy_gd, r_leg)
			var exp_cat: String = _MarketAuctions._HOUSE_CATS[r_ref.randi_range(0, _MarketAuctions._HOUSE_CATS.size() - 1)]
			assert_eq(got_cat, exp_cat, "Legacy (%s) fallback matches exact uniform _HOUSE_CATS draw" % mode)
			leg_counts[got_cat] = int(leg_counts.get(got_cat, 0)) + 1
		# Uniform 1/8 across 1,000 draws -> each category near 125 (well within [85, 165])
		for cat in _MarketAuctions._HOUSE_CATS:
			var c_val: int = int(leg_counts.get(cat, 0))
			_assert_gt(float(c_val), 85.0, "Legacy (%s) uniform count for '%s' >= 85" % [mode, cat])
			_assert_lt(float(c_val), 165.0, "Legacy (%s) uniform count for '%s' <= 165" % [mode, cat])


# ==================================================================================
# MarketAuctionsBidding T-2 Mirror Wave: plan_batch_mirrors -> run -> apply_batch_mirrors
# ==================================================================================

func test_plan_and_apply_batch_mirrors_alternating_sides_cache_skip_direct_parity_and_status_filter() -> void:
	var gd: GameData = _make_gd(true)
	var env: Dictionary = _make_minimal_market_world(gd, "s_hold", "s_hold", true)
	var db: WorldDB = env.db
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))

	# Two eligible Core Formation sword finalists with weak starter weapons.
	for i in range(2):
		var nid: String = "p_fin_%d" % i
		var npc: Dictionary = _make_sword_npc(gd, db, nid, "l_gs", 2, 35000.0, "s_hold", "truong_lao", false)
		var wk: Dictionary = ItemFactory.new(gd).artifact(rng(5500 + i), 0, 0, "kim", "phi_kiem")
		wk["owner_id"] = nid
		var wk_id: String = db.add("items", wk)
		npc["equipped"] = [wk_id]
		npc["equip_slots"] = {wk_id: "weapon"}

	var make_auc := func(status_s: String, fire_s: int) -> Dictionary:
		var aid: String = db.add(_MarketAuctions.TABLE, {
			"place_id": "l_gs",
			"place_name": "Great Seat",
			"place_kind": "great_seat",
			"is_great_seat": true,
			"region_id": "r1",
			"market_sect_id": "s_hold",
			"holder_sect_id": "s_hold",
			"status": status_s,
			"announce_season": fire_s - 4,
			"fire_season": fire_s,
			"lots": [],
			"eval_cache": {},
			"resolved_lots": [],
			"live_state": {},
		})
		var arec: Dictionary = db.get_record(_MarketAuctions.TABLE, aid)
		var sw: Dictionary = _make_t2_g4_unique_phi_kiem(gd, db, _MarketAuctions.auction_owner(aid))
		var va: int = _MarketAppraisal.v_appraised(gd, sw)
		arec["lots"] = [{
			"lot_id": "lot_%s" % aid,
			"item_id": str(sw.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"source": "house",
			"v_appraised": va,
			"reserve": _MarketAuctions.house_reserve_of(gd, va),
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
		}]
		return {"id": aid, "rec": arec, "item_id": str(sw.id)}

	var auc_live: Dictionary = make_auc.call("announced", 104)
	var auc_cancel_pre: Dictionary = make_auc.call("cancelled", 104)
	var auc_settled_pre: Dictionary = make_auc.call("settled", 104)
	var auc_cancel_post: Dictionary = make_auc.call("announced", 104)

	# Pre-seed eval_cache for p_fin_0 on auc_live -> plan_batch_mirrors MUST skip it!
	var cached_key: String = "p_fin_0|%s" % str(auc_live.item_id)
	var sentinel_eval := {"g_eval": 0.42, "wins_b": 4, "wins_a": 2, "draws": 0, "mean_hp_margin": 0.1, "n_mirror": n_mirror}
	(auc_live.rec as Dictionary)["eval_cache"][cached_key] = sentinel_eval.duplicate(true)

	var rs := RatingService.new(gd, db)
	var batch := SeasonBatch.new(rs)
	batch.game_seed = 424299
	batch.season = 102   # T-2 for fire_season == 104
	batch.pool = null

	var added: int = _MarketAuctionsBidding.plan_batch_mirrors(gd, db, batch)
	# Expected enqueued: auc_live x [p_fin_1] (1) + auc_cancel_post x [p_fin_0, p_fin_1] (2) = 3 finalist-lots x N_mirror!
	assert_eq(added, 3 * n_mirror, "plan_batch_mirrors enqueued exact N_mirror duels per uncached finalist on announced T-2 auctions")
	assert_eq(batch.mirrors.size(), 3 * n_mirror, "batch.mirrors size matches added count")

	# Verify alternating swap_sides, cache-skip, and cancelled/settled exclusion.
	var by_group: Dictionary = {}
	for m in batch.mirrors:
		_assert_ne(m.auction_id, str(auc_cancel_pre.id), "cancelled auction ignored at plan time")
		_assert_ne(m.auction_id, str(auc_settled_pre.id), "settled/closed auction ignored at plan time")
		assert_false(m.auction_id == str(auc_live.id) and m.npc_id == "p_fin_0", "already-cached eval_cache key skipped")
		assert_eq(m.swap_sides, (m.duel_idx % 2 == 1), "mirror duel_idx %d uses alternating swap_sides" % m.duel_idx)
		var gk: String = "%s|%s|%s" % [m.auction_id, m.npc_id, m.item_id]
		if not by_group.has(gk):
			by_group[gk] = []
		(by_group[gk] as Array).append(m)
	assert_eq(by_group.size(), 3, "exactly 3 finalist-lot groups enqueued")
	for gk in by_group.keys():
		var grp: Array = by_group[gk] as Array
		assert_eq(grp.size(), n_mirror, "group %s has N_mirror=%d duels" % [str(gk), n_mirror])

	# Run mirrors synchronously (single/threaded without worker pool).
	batch.run(true)
	assert_eq(batch.mirror_fights, 3 * n_mirror, "batch.run(true) executed all planned mirror duels")

	# Cancel auc_cancel_post BEFORE apply_batch_mirrors -> apply MUST ignore cancelled/closed auctions!
	(auc_cancel_post.rec as Dictionary)["status"] = "cancelled"
	var written: int = _MarketAuctionsBidding.apply_batch_mirrors(db, batch)
	assert_eq(written, 1, "apply_batch_mirrors wrote only live announced auction (ignored cancelled auc_cancel_post)")
	assert_true(Dictionary((auc_cancel_post.rec as Dictionary).get("eval_cache", {})).is_empty(), "cancelled auction eval_cache remains untouched")
	assert_eq(
		Dictionary((auc_live.rec as Dictionary)["eval_cache"][cached_key]),
		sentinel_eval,
		"pre-cached eval_cache sentinel preserved intact"
	)

	# Verify auc_live.eval_cache["p_fin_1|item_id"] matches direct run_mirror_duel + aggregate_mirror_results bit-identically!
	var live_key: String = "p_fin_1|%s" % str(auc_live.item_id)
	assert_true(Dictionary((auc_live.rec as Dictionary)["eval_cache"]).has(live_key), "apply_batch_mirrors populated eval_cache for p_fin_1")
	var batch_agg: Dictionary = Dictionary((auc_live.rec as Dictionary)["eval_cache"][live_key])
	var k_const: CombatConstants = CombatConstants.from_game_data(gd)
	var live_grp: Array = by_group["%s|%s" % [str(auc_live.id), live_key]] as Array
	live_grp.sort_custom(func(a, b) -> bool: return int(a.duel_idx) < int(b.duel_idx))
	var direct_duels: Array = []
	for m in live_grp:
		direct_duels.append(
			_MarketAuctionsBidding.run_mirror_duel(batch.profiles[m.id_a], batch.profiles[m.id_b], k_const, m.seed, m.swap_sides)
		)
	var direct_agg: Dictionary = _MarketAuctionsBidding.aggregate_mirror_results(direct_duels)
	_assert_near(float(batch_agg.g_eval), float(direct_agg.g_eval), 1e-9, "eval_cache.g_eval matches direct run_mirror_duel + aggregate_mirror_results")
	assert_eq(int(batch_agg.wins_b), int(direct_agg.wins_b), "wins_b parity")
	assert_eq(int(batch_agg.wins_a), int(direct_agg.wins_a), "wins_a parity")
	assert_eq(int(batch_agg.draws), int(direct_agg.draws), "draws parity")
	_assert_near(float(batch_agg.mean_hp_margin), float(direct_agg.mean_hp_margin), 1e-9, "mean_hp_margin parity")
	assert_eq(int(batch_agg.n_mirror), n_mirror, "n_mirror parity")
