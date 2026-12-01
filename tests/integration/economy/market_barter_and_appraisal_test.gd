extends DaoTestSuite

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketBarter := preload("res://src/gameplay/economy/market_barter.gd")
const _ItemSets := preload("res://src/gameplay/items/item_sets.gd")
const _BackgroundCall := preload("res://src/ui/turn/background_call.gd")

## Integration tests for M1 Market Economy Story 005 (`m1-mk-005`):
## - AC-1: 2-Stage Build-Upgrade Funnel (`fit_raw`, Stage-2A `N_mirror = 6` immutable mirror duels,
##   Stage-2B domain dispatch across all non-artifact Tier-2 kinds, smooth continuous `WTP_mult`,
##   `(fit_raw < 0, g_eval > 0)` fodder clamp with 0 equip, `collector` trait `0.80` fodder_mult,
##   `combat_rankings.enabled == false` proxy `clamp(fit_raw * 0.50, 0.0, 0.70)`, Stage-1 protection
##   of Natal/unique/set-completing pieces, and bit-identical live `WorldDB` NPC record purity).
## - AC-2: Direct NPC Barter gates (`att >= 10` non-unique / `att >= 30` named/unique), `#30` Rule 9
##   equipped-item refusal, `0`-cash NPC support (`V_npc >= 1`, `boot_max == 0`), bidirectional boot
##   via `MoneyLedger` (`gap == 0`, `npc_boot > floor(0.30 * V_npc_received)` refusal), `AC-TG-45`
##   cargo cap (`cargo_full`), `origin_market` preservation, `market_bought: true` on received
##   `cong_phap`, conditional NPC equip iff `g_eval > 0 and fit_raw >= 0`, outside-territory
##   *chân truyền* F16 leak arming, `_guard_mutating()` Look-only lock, and `_exec_trade` integration.
## - AC-3: 5-band anti-flip hierarchy (`0.55 < 1.15 < 1.215 < 1.25 < 1.80`), `V_npc_ask == ceil(1.25 * V - 1e-6)`,
##   `0.79` permanent `max_uses` pill cap on BOTH `if` and `else` branches even for `collector`,
##   `shelf_origin` & `market_bought` `0.55` caps, looted duplicate blueprint full value,
##   `auction_bought_s` `0.80` cap at delta 2 & uncap at delta 4, and stacked `qty = 3` `qty == 1` split.
## - AC-4: Pure `GameQuery.barter_view` & `GameQuery.appraise_barter` (`to_dict()` & `rng.state`
##   bit-identical), `BackgroundCall` off-thread execution & one-job guard, non-serialized
##   `GameSession._read_cache` `< 1 ms` cache hit & `state_revision` invalidation, and `< 50 ms`
##   per mirror fight headless latency budget.
##
## Spec: design/gdd/market.md (Rules 10 Ch. 2B, 11, Formula F7, AC-MK-13a, AC-MK-13b).


static var _gd_on_cache: GameData = null
static var _gd_off_cache: GameData = null
static var _base_save_json: String = ""


func _make_gd(rankings_on: bool) -> GameData:
	if rankings_on and _gd_on_cache != null:
		return _gd_on_cache
	if not rankings_on and _gd_off_cache != null:
		return _gd_off_cache
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var cr: Dictionary = base.file("combat_rankings").duplicate(true)
	cr["enabled"] = rankings_on
	files_copy["combat_rankings"] = cr
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	if rankings_on:
		_gd_on_cache = gd
	else:
		_gd_off_cache = gd
	return gd


func _make_session(rankings_on: bool = true, seed_v: int = 5055) -> GameSession:
	var gd := _make_gd(rankings_on)
	if _base_save_json == "":
		var gd_init := _make_gd(false)
		var llm0 := LlmService.new(gd_init)
		llm0.enabled = false
		var s0 := GameSession.new(gd_init, llm0, TestFixtures.tree())
		s0.ratings_background = false
		s0.new_game(5055, {"mode": "roll", "name": "Lâm Thương", "gender": "male", "origin": "tan_tu"})
		s0.pending_event = {}
		s0.pending_mercy = {}
		_base_save_json = JSON.stringify(s0.to_dict())
		s0.shutdown()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.load_dict(JSON.parse_string(_base_save_json))
	s.seed_value = seed_v
	s.pending_event = {}
	s.pending_mercy = {}
	return s


func _make_unique_t2_g4_metal_sword(owner_id: String, origin_mkt: String = "") -> Dictionary:
	var it := {
		"kind": "artifact",
		"name": "Thiên Trảm Phi Kiếm",
		"base": "phi_kiem",
		"tier": 2,
		"grade": 4,
		"element": "kim",
		"unique": true,
		"named": "blade-thousand-cut-sword",
		"attack": 650.0,
		"defense": 0.0,
		"affixes": [
			{"id": "liet", "stat": "artifact_attack_pct", "value": 28.0},
			{"id": "nguyen_to", "stat": "element_affinity_pct", "value": 22.0},
		],
		"qty": 1,
		"owner_id": owner_id,
	}
	if origin_mkt != "":
		it["origin_market"] = origin_mkt
	return it


func _make_sword_elder(
	gd: GameData,
	db: WorldDB,
	npc_id: String,
	place_id: String,
	attitude: int = 15,
	purse: float = 5200.0,
	extra: Dictionary = {}
) -> Dictionary:
	var c := TestFixtures.character({"kim": 85}, 65, 2, 1)
	c.id = npc_id
	c.name = "Kiếm Trưởng Lão %s" % npc_id
	c.is_player = false
	c.archetype = "kiem_tu"
	c.location_id = place_id
	c.linh_thach = int(purse)
	c.skills["luyen_khi"] = {"level": 6, "xp": 0.0}
	c.skills["tran_phap"] = {"level": 5, "xp": 0.0}
	c.skills["phu_luc"] = {"level": 6, "xp": 0.0}
	c.skills["ngu_thu"] = {"level": 3, "xp": 0.0}

	# Give a T1 Metal Sword main technique so elem_match == +1.0 and sword/weapon tags match.
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("test_cp:" + npc_id)
	var main_m: Dictionary = items.cong_phap(cp_rng, 1, ["kim"], "", {"kind": "main"})
	main_m["abilities"] = [{"id": "test_sword_cut", "tags": ["sword", "weapon", "physical"]}]
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)

	var rec: Dictionary = c.to_dict()
	rec["attitude"] = attitude
	rec["met_player"] = true
	rec["linh_thach"] = purse
	for k in extra:
		rec[k] = extra[k]
	db.put("people", rec)

	# Equip a modest T1 G0 Phi Kiem so the Unique T2 G4 Metal Phi Kiem is a decisive Stage-2A combat upgrade.
	var old_sw: Dictionary = {
		"kind": "artifact",
		"name": "Thiết Kiếm Cũ",
		"base": "phi_kiem",
		"tier": 1,
		"grade": 0,
		"element": "kim",
		"attack": 120.0,
		"defense": 0.0,
		"affixes": [],
		"qty": 1,
		"owner_id": npc_id,
	}
	var old_sw_id: String = db.add("items", old_sw)
	rec["equipped"] = [old_sw_id]
	rec["equip_slots"] = {old_sw_id: "weapon"}
	db.put("people", rec)
	return db.get_record("people", npc_id)


func _make_alchemist_elder(
	gd: GameData,
	db: WorldDB,
	npc_id: String,
	place_id: String,
	attitude: int = 15,
	purse: float = 5200.0,
	extra: Dictionary = {}
) -> Dictionary:
	var c := TestFixtures.character({"hoa": 80, "moc": 75}, 60, 2, 1)
	c.id = npc_id
	c.name = "Đan Trưởng Lão %s" % npc_id
	c.is_player = false
	c.archetype = "tan_tu"
	c.location_id = place_id
	c.linh_thach = int(purse)
	var items := ItemFactory.new(gd)
	var cp_rng := RandomNumberGenerator.new()
	cp_rng.seed = RngUtils.stable_hash("test_alch_cp:" + npc_id)
	var main_m: Dictionary = items.cong_phap(cp_rng, 1, ["hoa"], "", {"kind": "main"})
	main_m["abilities"] = [{"id": "test_flame_palm", "tags": ["fire", "alchemy"]}]
	CongPhap.learn(c, main_m)
	c.main_tech = str(main_m.tech_id)
	var rec: Dictionary = c.to_dict()
	rec["attitude"] = attitude
	rec["met_player"] = true
	rec["linh_thach"] = purse
	for k in extra:
		rec[k] = extra[k]
	db.put("people", rec)
	return db.get_record("people", npc_id)


# --- AC-1: 2-Stage Build-Upgrade Funnel (`fit_raw`, Stage-2A, Stage-2B, smooth WTP_mult, purity) ---

func test_ac1_stage1_stage2a_mirror_duels_continuity_collector_proxy_and_purity() -> void:
	var gd_on := _make_gd(true)
	var gd_off := _make_gd(false)
	var db := WorldDB.new()
	var builds_on := BuildGenerator.new(gd_on, TestFixtures.tree(), db)
	var builds_off := BuildGenerator.new(gd_off, TestFixtures.tree(), db)

	db.put("places", {"id": "pl_arena", "name": "Kiếm Thành", "kind": "great_seat", "market": true, "tile": [10, 10]})
	var sword_elder: Dictionary = _make_sword_elder(gd_on, db, "npc_sword", "pl_arena", 20, 5200.0)
	var alch_elder: Dictionary = _make_alchemist_elder(gd_on, db, "npc_alch", "pl_arena", 20, 5200.0)

	var sword_id: String = db.add("items", _make_unique_t2_g4_metal_sword("p_player"))
	var sword: Dictionary = db.get_record("items", sword_id)
	assert_eq(_MarketAppraisal.v_appraised(gd_on, sword), 6960, "Unique T2 G4 Phi Kiếm V_appraised == 6,960")

	# Snapshot live WorldDB NPC records before evaluation to prove bit-identical clone purity.
	var sword_npc_before: String = JSON.stringify(db.get_record("people", "npc_sword"))
	var alch_npc_before: String = JSON.stringify(db.get_record("people", "npc_alch"))

	# Evaluate Sword Elder across two distinct game_seed values with N_mirror = 6.
	var ev_s1: Dictionary = _MarketEval.evaluate_item(gd_on, db, sword_elder, sword, "barter", 40, 101, "p_player", builds_on)
	var ev_s2: Dictionary = _MarketEval.evaluate_item(gd_on, db, sword_elder, sword, "barter", 40, 202, "p_player", builds_on)
	var ev_alch: Dictionary = _MarketEval.evaluate_item(gd_on, db, alch_elder, sword, "barter", 40, 101, "p_player", builds_on)

	# Clone purity: live WorldDB NPC records bit-identical before/after!
	assert_eq(JSON.stringify(db.get_record("people", "npc_sword")), sword_npc_before, "Sword Elder WorldDB record bit-identical after Stage-2A")
	assert_eq(JSON.stringify(db.get_record("people", "npc_alch")), alch_npc_before, "Alchemist Elder WorldDB record bit-identical after Stage-1")

	# Sword Elder: fit_raw > 0, N_mirror == 6, g_eval > 0, WTP_mult in (0.55, 1.15], will_equip == true.
	assert_true(bool(ev_s1.eligible), "Sword Elder passes Stage 1 for Unique T2 G4 Metal Phi Kiếm")
	assert_true(float(ev_s1.fit_raw) >= 0.70, "Sword Elder fit_raw strong (got %.3f)" % float(ev_s1.fit_raw))
	assert_eq(int(ev_s1.mirror.n_mirror), 6, "Stage-2A runs exact N_mirror = 6 duels")
	assert_false(bool(ev_s1.mirror.used_proxy), "Stage-2A uses real mirror duels when combat_rankings.enabled == true")
	assert_true(float(ev_s1.g_eval) > 0.0, "Sword Elder gains positive g_eval from Unique T2 G4 Phi Kiếm (got %.3f)" % float(ev_s1.g_eval))
	assert_true(float(ev_s1.wtp_mult) > 0.55 and float(ev_s1.wtp_mult) <= 1.15 + 1e-9, "Sword Elder Barter WTP_mult in (0.55, 1.15]")
	assert_true(bool(ev_s1.will_equip), "Sword Elder equips won upgrade artifact")
	assert_eq(int(ev_s2.mirror.n_mirror), 6, "Second seed also runs N_mirror = 6 duels")
	assert_true(float(ev_s2.g_eval) > 0.0, "Second seed still detects decisive upgrade")

	# Determinism: repeating same game_seed gives bit-identical g_eval and v_npc.
	var ev_s1_repeat: Dictionary = _MarketEval.evaluate_item(gd_on, db, sword_elder, sword, "barter", 40, 101, "p_player", builds_on)
	assert_eq(float(ev_s1_repeat.g_eval), float(ev_s1.g_eval), "ADR-0002 keyed RNG produces identical g_eval on replay")
	assert_eq(int(ev_s1_repeat.v_npc), int(ev_s1.v_npc), "ADR-0002 keyed RNG produces identical V_npc on replay")

	# Alchemist Elder: fit_raw == -0.35, fodder_mult == 0.55, will_equip == false (0 equip).
	assert_false(bool(ev_alch.eligible), "Alchemist Elder dropped by Stage 1")
	assert_near(float(ev_alch.fit_raw), -0.35, 1e-6, "Alchemist Elder fit_raw == -0.35")
	assert_near(float(ev_alch.wtp_mult), 0.55, 1e-6, "Alchemist Elder yields fodder_mult == 0.55")
	assert_false(bool(ev_alch.will_equip), "Alchemist Elder never equips off-build sword")

	# Proxy when combat_rankings.enabled == false: exact clamp(fit_raw * 0.50, 0.0, 0.70).
	var ev_proxy: Dictionary = _MarketEval.evaluate_item(gd_off, db, sword_elder, sword, "barter", 40, 101, "p_player", builds_off)
	assert_true(bool(ev_proxy.mirror.used_proxy), "combat_rankings.enabled == false falls back to Stage-1 proxy")
	assert_near(float(ev_proxy.g_eval), clampf(float(ev_proxy.fit_raw) * 0.50, 0.0, 0.70), 1e-6, "Proxy matches clamp(fit_raw * 0.50, 0.0, 0.70)")

	# Smooth continuity at g_eval == 0 (zero cliff) + edge case (fit_raw = -0.10, g_eval = +0.50).
	var w_zero: Dictionary = _MarketEval.compute_wtp(gd_on, db, sword_elder, sword, "barter", 40, 0.0, 0.75, "p_player")
	var w_eps: Dictionary = _MarketEval.compute_wtp(gd_on, db, sword_elder, sword, "barter", 40, 0.0001, 0.75, "p_player")
	assert_near(float(w_zero.wtp_mult), 0.55, 1e-6, "WTP_mult at g_eval == 0 equals fodder_mult 0.55")
	assert_true(absf(float(w_eps.wtp_mult) - float(w_zero.wtp_mult)) < 0.001, "WTP_mult strictly continuous at g_eval = 0 (no cliff)")
	var w_neg_fit: Dictionary = _MarketEval.compute_wtp(gd_on, db, sword_elder, sword, "barter", 40, 0.50, -0.10, "p_player")
	assert_near(float(w_neg_fit.wtp_mult), 0.55, 1e-6, "(fit_raw = -0.10, g_eval = +0.50) stays at fodder_mult")
	assert_false(bool(w_neg_fit.will_equip), "(fit_raw = -0.10, g_eval = +0.50) yields 0 equip")

	# Collector trait raises fodder_mult to 0.80.
	var coll_npc: Dictionary = _make_alchemist_elder(gd_on, db, "npc_collector", "pl_arena", 20, 5200.0, {
		"npc_traits": {"personality": ["collector"], "calling": "", "fate": [], "gained": []},
	})
	var ev_coll: Dictionary = _MarketEval.evaluate_item(gd_on, db, coll_npc, sword, "barter", 40, 101, "p_player", builds_on)
	assert_true(bool(ev_coll.collector_or_heir_fit), "NpcTraits.held detects collector trait")
	assert_near(float(ev_coll.fodder_mult), 0.80, 1e-6, "Collector trait raises fodder_mult to 0.80")
	assert_near(float(ev_coll.wtp_mult), 0.80, 1e-6, "Collector off-build sword receives 0.80x")

	# Stage-1 slot-swap protects equipped Natal, unique, and set-completing gear when all slots are full.
	var prot_npc: Dictionary = _make_sword_elder(gd_on, db, "npc_protected", "pl_arena", 20, 5200.0)
	# Set single_artifact or fill weapon + all extra slots with protected T2 pieces (Natal, unique, set-completing).
	var clone_p := Character.from_dict(prot_npc)
	var sh_p: StatSheet = builds_on.sheet_of(clone_p)
	var cap_extra: int = EquipSlots.extra_limit(clone_p, gd_on, sh_p)
	var eq_list: Array = []
	var slot_map: Dictionary = {}
	# Slot 1 (weapon): Natal T2 G2 sword
	var nat_sw_id: String = db.add("items", {
		"kind": "artifact", "name": "Bản Mệnh Kiếm", "base": "phi_kiem", "tier": 2, "grade": 2,
		"element": "kim", "attack": 220.0, "defense": 0.0, "affixes": [], "qty": 1, "owner_id": "npc_protected",
	})
	eq_list.append(nat_sw_id)
	slot_map[nat_sw_id] = "weapon"
	prot_npc["natal_item_id"] = nat_sw_id
	# Fill all extra slots with unique & set-completing pieces so no unprotected compatible slot remains.
	var sets_arr: Array = Array(gd_on.file("items_sets").get("sets", []))
	var set_pieces: Array = Array((sets_arr[0] as Dictionary).get("pieces", [])) if not sets_arr.is_empty() else []
	for ei in range(cap_extra):
		var p_item: Dictionary
		if ei < 2 and set_pieces.size() >= 2:
			var sp_id: String = str(set_pieces[ei])
			var sp_def: Dictionary = gd_on.named_item(sp_id)
			p_item = {
				"kind": "artifact", "name": str(sp_def.get("name", sp_id)), "named": sp_id,
				"base": str(sp_def.get("base", "ho_lo")), "tier": 2, "grade": int(sp_def.get("grade", 2)),
				"element": str(sp_def.get("element", "kim")), "unique": false,
				"attack": 200.0, "defense": 50.0, "affixes": [], "qty": 1, "owner_id": "npc_protected",
			}
		else:
			p_item = {
				"kind": "artifact", "name": "Độc Nhất Bảo %d" % ei, "base": "phi_kiem", "tier": 2, "grade": 3,
				"element": "kim", "unique": true, "attack": 250.0, "defense": 0.0, "affixes": [], "qty": 1, "owner_id": "npc_protected",
			}
		var pid_e: String = db.add("items", p_item)
		eq_list.append(pid_e)
		slot_map[pid_e] = EquipSlots.EXTRA
	prot_npc["equipped"] = eq_list
	prot_npc["equip_slots"] = slot_map
	db.put("people", prot_npc)

	# A non-unique T2 G3 sword cannot displace protected T2 Natal/unique/set slots!
	var non_uniq_t2_id: String = db.add("items", {
		"kind": "artifact", "name": "Thượng Phẩm Phi Kiếm", "base": "phi_kiem", "tier": 2, "grade": 3,
		"element": "kim", "unique": false, "attack": 320.0, "defense": 0.0, "affixes": [], "qty": 1, "owner_id": "p_player",
	})
	var s1_prot: Dictionary = _MarketEval.stage1_usability_and_fit(gd_on, db, prot_npc, db.get_record("items", non_uniq_t2_id), builds_on)
	assert_false(bool(s1_prot.eligible), "Stage-1 protects Natal/unique/set-completing pieces from same-tier non-unique swap")
	assert_eq(str(s1_prot.reason), "protected_slots", "Protected slots refusal reason recorded")
	# Whereas a Unique T2 G4 sword CAN challenge protected slots (unique == true).
	var s1_uniq_ok: Dictionary = _MarketEval.stage1_usability_and_fit(gd_on, db, prot_npc, sword, builds_on)
	assert_true(bool(s1_uniq_ok.eligible), "Unique candidate is allowed to challenge protected slots")


func test_ac1_stage2b_all_non_artifact_tier2_kinds_and_schema_gates() -> void:
	var gd := _make_gd(false)
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	db.put("places", {"id": "pl_s2b", "name": "Thánh Địa", "kind": "great_seat", "market": true, "tile": [10, 10]})
	var npc: Dictionary = _make_sword_elder(gd, db, "npc_s2b", "pl_s2b", 35, 10000.0)

	# 1. cong_phap with cp.names == [] (Body / element-free authored manual): elem_match == 0.0 (NOT -0.70!)
	var body_manual: Dictionary = {
		"kind": "cong_phap",
		"name": "Bất Hoại Kim Thân Quyết",
		"tech_id": "test_body_t2",
		"tier": 2,
		"tech_kind": "body",
		"names": [],
		"origin": "authored",
		"value": 1500,
		"qty": 1,
		"owner_id": "p_player",
	}
	assert_true(_MarketAppraisal.is_non_fungible(gd, body_manual), "Authored Body manual is Tier-2")
	var s1_body: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, body_manual, builds)
	assert_near(float(s1_body.elem_match), 0.0, 1e-6, "cp.names == [] Body manual scores elem_match == 0.0")
	assert_true(bool(s1_body.eligible), "Body manual passes Stage 1")
	var g_body: float = _MarketEval.eval_stage2b(gd, db, npc, body_manual, float(s1_body.fit_raw), builds)
	assert_true(g_body > 0.0, "Unknown higher-tier Body manual scores g_eval > 0 (got %.3f)" % g_body)

	# 2. diagram_manual (grade >= 2): checks tran_phap skill_min and unlock <= 1 open nodes vs npc_slot_count + fit(d)
	var diag_list: Array = Array(gd.file("crafting_diagrams").get("diagrams", []))
	var g2_diag: Dictionary = {}
	for dv in diag_list:
		if dv is Dictionary and int((dv as Dictionary).get("grade", 0)) >= 2 and int((dv as Dictionary).get("realm_min", 99)) <= 2:
			g2_diag = dv as Dictionary
			break
	assert_false(g2_diag.is_empty(), "Catalogue contains a grade >= 2 diagram with realm_min <= 2")
	var dm_item: Dictionary = items.diagram_manual(str(g2_diag.id))
	var npc_no_tran: Dictionary = npc.duplicate(true)
	npc_no_tran["skills"]["tran_phap"] = {"level": 0, "xp": 0.0}
	if int(g2_diag.get("skill_min", 0)) > 0:
		assert_eq(_MarketEval.eval_stage2b(gd, db, npc_no_tran, dm_item, 0.5, builds), 0.0, "diagram_manual rejected when tran_phap < skill_min")
	# High tran_phap passes skill check cleanly (g_eval in [0, 1]).
	var npc_hi_tran: Dictionary = npc.duplicate(true)
	npc_hi_tran["skills"]["tran_phap"] = {"level": 9, "xp": 0.0}
	var g_dm: float = _MarketEval.eval_stage2b(gd, db, npc_hi_tran, dm_item, 0.5, builds)
	assert_true(g_dm >= 0.0 and g_dm <= 1.0, "diagram_manual Stage-2B returns normalized fit delta in [0, 1]")
	# Over-slot diagram check: synthetic NPC at realm 0 (3 slots) vs a diagram with >3 L1 open nodes.
	var big_diag_id: String = ""
	for dv in diag_list:
		if dv is Dictionary:
			var l1_n: int = 0
			for nv in Array((dv as Dictionary).get("nodes", [])):
				if nv is Dictionary and int((nv as Dictionary).get("unlock", 1)) <= 1:
					l1_n += 1
			if l1_n >= 4:
				big_diag_id = str((dv as Dictionary).get("id", ""))
				break
	if big_diag_id != "":
		var npc_r0: Dictionary = npc_hi_tran.duplicate(true)
		npc_r0["realm_index"] = 0
		var big_dm: Dictionary = items.diagram_manual(big_diag_id)
		assert_eq(_MarketEval.eval_stage2b(gd, db, npc_r0, big_dm, 0.5, builds), 0.0, "diagram_manual rejected when open_l1_nodes > npc_slot_count")

	# 3. artifact_blueprint (grade >= 2): checks blueprint_min_tier[grade] <= r + 1 and luyen_khi min_level
	var bp_id: String = ""
	for n_v in Array(gd.file("items_named").get("named", [])):
		if n_v is Dictionary and int((n_v as Dictionary).get("grade", 0)) == 2 and items.is_craftable_named(str((n_v as Dictionary).get("id", ""))):
			bp_id = str((n_v as Dictionary).get("id", ""))
			break
	assert_true(bp_id != "", "Found craftable Grade-2 named artifact for blueprint test")
	var bp_item: Dictionary = items.artifact_blueprint(bp_id, 1)
	var g_bp: float = _MarketEval.eval_stage2b(gd, db, npc, bp_item, 0.5, builds)
	assert_true(g_bp > 0.0, "Skilled refiner NPC evaluates unknown Grade-2 blueprint with g_eval > 0")
	var npc_low_lk: Dictionary = npc.duplicate(true)
	npc_low_lk["skills"]["luyen_khi"] = {"level": 0, "xp": 0.0}
	assert_eq(_MarketEval.eval_stage2b(gd, db, npc_low_lk, bp_item, 0.5, builds), 0.0, "Blueprint rejected when luyen_khi < blueprint_min_level")

	# 4. talisman_pattern (normal + Phù Bảo pattern)
	var pb_pat: Dictionary = items.talisman_pattern("phu_bao_t2", 2, true)
	var g_pb_pat: float = _MarketEval.eval_stage2b(gd, db, npc, pb_pat, 0.5, builds)
	assert_true(g_pb_pat > 0.0, "Qualified phu_luc NPC values unknown Phù Bảo pattern > 0")
	var npc_low_pl: Dictionary = npc.duplicate(true)
	npc_low_pl["skills"]["phu_luc"] = {"level": 1, "xp": 0.0}
	assert_eq(_MarketEval.eval_stage2b(gd, db, npc_low_pl, pb_pat, 0.5, builds), 0.0, "Phù Bảo pattern rejected when phu_luc < max(5, min_level_by_tier)")

	# 5. Phù Bảo (r <= tier <= r + 2, elem_match >= 0.0 even on off-element)
	var pb_item: Dictionary = items.phu_bao(3, "hoa_cau", "hoa", 15, "p_player")
	var s1_pb: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, pb_item, builds)
	assert_true(float(s1_pb.elem_match) >= 0.0, "Phù Bảo clamps elem_match >= 0.0 even for off-element sealed art")
	assert_true(bool(s1_pb.eligible), "T3 Phù Bảo passes Stage-1 for R2 NPC (r <= tier <= r + 2)")
	var g_pb: float = _MarketEval.eval_stage2b(gd, db, npc, pb_item, float(s1_pb.fit_raw), builds)
	assert_true(g_pb > 0.0, "Active Phù Bảo evaluates g_eval > 0 (got %.3f)" % g_pb)
	var pb_too_low: Dictionary = items.phu_bao(1, "hoa_cau", "hoa", 15, "p_player")
	pb_too_low["tier"] = 1
	assert_eq(_MarketEval.eval_stage2b(gd, db, npc, pb_too_low, 0.5, builds), 0.0, "Phù Bảo with tier < npc.realm_index returns 0.0")

	# 6. storage ring (capacity gain -> 0.65, no gain -> 0.0)
	var ring_r3: Dictionary = items.storage(3)
	assert_near(_MarketEval.eval_stage2b(gd, db, npc, ring_r3, 0.25, builds), 0.65, 1e-6, "Storage ring exceeding NPC capacity returns 0.65")
	var existing_r4: Dictionary = items.storage(4)
	existing_r4["owner_id"] = "npc_s2b"
	db.add("items", existing_r4)
	assert_eq(_MarketEval.eval_stage2b(gd, db, npc, ring_r3, 0.25, builds), 0.0, "Storage ring with no capacity gain returns 0.0")

	# 7. beast_egg (egg.realm_index <= r & free slot & ngu_thu > 0)
	var fams: Dictionary = gd.file("creatures_linh_thu").get("beast_families", {}) as Dictionary
	var fam_keys: Array = fams.keys()
	fam_keys.sort()
	var egg_r3: Dictionary = items.beast_egg(str(fam_keys[0]), 3, {"element": "kim"})
	var ev_egg: Dictionary = _MarketEval.evaluate_item(gd, db, npc, egg_r3, "barter", 40, 101, "p_player", builds)
	assert_true(bool(ev_egg.eligible), "R3 beast egg passes Stage 1 for R2 ngu_thu NPC")
	assert_true(float(ev_egg.g_eval) > 0.0, "beast_egg Stage-2B yields g_eval > 0 with companion tags (got %.3f)" % float(ev_egg.g_eval))

	# 8. insect_brood (tier <= r, free slot, AND duplicate species_id returns g_eval == 0.0!)
	var sp_map: Dictionary = gd.file("creatures_linh_trung").get("species", {}) as Dictionary
	var sp_keys: Array = sp_map.keys()
	sp_keys.sort()
	var sp_id: String = str(sp_keys[0])
	var brood_t1: Dictionary = items.insect_brood(sp_id, 1, {"element": "kim"})
	var ev_brood_ok: Dictionary = _MarketEval.evaluate_item(gd, db, npc, brood_t1, "barter", 40, 101, "p_player", builds)
	assert_true(float(ev_brood_ok.g_eval) > 0.0, "Non-duplicate insect_brood returns g_eval > 0")
	var npc_dup_sp: Dictionary = npc.duplicate(true)
	npc_dup_sp["insect_colonies"] = [{"id": "col_1", "species_id": sp_id, "tier": 1, "count": 50}]
	var ev_brood_dup: Dictionary = _MarketEval.evaluate_item(gd, db, npc_dup_sp, brood_t1, "barter", 40, 101, "p_player", builds)
	assert_false(bool(ev_brood_dup.eligible), "Duplicate-species insect_brood fails Stage-1 1-per-species ban")
	assert_eq(float(ev_brood_dup.g_eval), 0.0, "Duplicate-species insect_brood returns exact g_eval == 0.0")

	# 9. max_uses pill (tay_tuy_dan) & rarity >= 3 treasure (linh_can_qua)
	var pill_ttd: Dictionary = items.pill("tay_tuy_dan", 0, 1)
	assert_near(_MarketEval.eval_stage2b(gd, db, npc, pill_ttd, 0.25, builds), 0.65, 1e-6, "Unused tay_tuy_dan returns 0.65")
	var npc_used_ttd: Dictionary = npc.duplicate(true)
	npc_used_ttd["pill_uses"] = {"tay_tuy_dan": 3}
	assert_eq(_MarketEval.eval_stage2b(gd, db, npc_used_ttd, pill_ttd, 0.25, builds), 0.0, "Maxed-out tay_tuy_dan returns 0.0")

	var fruit: Dictionary = items.treasure("linh_can_qua")
	fruit["element"] = "hoa"   # off-element for Metal Sword Elder -> still clamped >= 0.0!
	var s1_tr: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, fruit, builds)
	assert_true(float(s1_tr.elem_match) >= 0.0, "Treasure clamps elem_match >= 0.0")
	assert_near(_MarketEval.eval_stage2b(gd, db, npc, fruit, float(s1_tr.fit_raw), builds), 0.65, 1e-6, "Rarity >= 3 treasure returns 0.65")


# --- AC-2: Direct NPC Barter Gates, Bidirectional Boot, #30 Rule 9, 0-Cash NPC, Cargo, F16 ---

func test_ac2_barter_gates_rule9_zero_cash_bidirectional_boot_cargo_equip_and_f16() -> void:
	var s: GameSession = _make_session(false, 6061)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var place_id: String = c.location_id
	c.realm_index = 2
	c.linh_thach = 50000
	s.sync_player()

	# Add a foreign sect for outside-territory chân truyền F16 leak test.
	db.put("sects", {
		"id": "s_foreign_leak",
		"name": "Huyền Kiếm Tông",
		"kind": "great",
		"status": "active",
		"hq_place_id": "pl_far_away",
		"treasury": 40000.0,
		"levels": {"military": 4},
		"dials": {"openness": 2},
	})
	db.put("places", {"id": "pl_far_away", "name": "Huyền Kiếm Sơn", "kind": "great_seat", "market": true, "holder": "s_foreign_leak", "tile": [99, 99]})

	# Co-located NPCs: neutral (att = 5), warm 0-cash (att = 15, purse = 0), warm rich (att = 15, purse = 5200 -> cash_max = 4000), friendly (att = 35, purse = 5200).
	var npc_neut: Dictionary = _make_sword_elder(gd, db, "npc_neut", place_id, 5, 5200.0)
	var npc_zero: Dictionary = _make_sword_elder(gd, db, "npc_zero", place_id, 15, 0.0)
	var npc_warm: Dictionary = _make_sword_elder(gd, db, "npc_warm", place_id, 15, 5200.0)
	var npc_frnd: Dictionary = _make_sword_elder(gd, db, "npc_frnd", place_id, 35, 5200.0)
	var npc_alch: Dictionary = _make_alchemist_elder(gd, db, "npc_alch_b", place_id, 20, 5200.0)

	# Give npc_warm an unequipped non-unique T2 G2 sword AND an unequipped unique T2 G4 sword.
	var warm_nonuniq_id: String = db.add("items", {
		"kind": "artifact", "name": "Huyền Thiết Kiếm", "base": "phi_kiem", "tier": 2, "grade": 2,
		"element": "kim", "unique": false, "attack": 220.0, "defense": 0.0, "affixes": [],
		"qty": 1, "owner_id": "npc_warm", "origin_market": "mk:orig_warm",
	})
	var warm_uniq_id: String = db.add("items", _make_unique_t2_g4_metal_sword("npc_warm", "mk:orig_uniq"))
	var warm_eq_id: String = str(Array(npc_warm.equipped)[0])

	# Give npc_zero an unequipped non-unique T2 cong_phap manual (V_appraised = 1500, ask = 1875).
	var zero_cp_id: String = db.add("items", {
		"kind": "cong_phap", "name": "Thanh Phong Kiếm Quyết", "tech_id": "cp_zero_t2",
		"tier": 2, "tech_kind": "main", "names": ["kim"], "origin": "authored",
		"value": 1500, "qty": 1, "owner_id": "npc_zero", "origin_market": "mk:zero_orig",
	})

	# Give npc_frnd an unequipped unique T2 G4 sword.
	var frnd_uniq_id: String = db.add("items", _make_unique_t2_g4_metal_sword("npc_frnd", "mk:frnd_orig"))

	# Give player trade items (with origin_market).
	var pl_sw1_id: String = db.add("items", _make_unique_t2_g4_metal_sword(c.id, "mk:pl_orig_1"))
	var pl_sw2_id: String = db.add("items", _make_unique_t2_g4_metal_sword(c.id, "mk:pl_orig_2"))
	var pl_sw3_id: String = db.add("items", _make_unique_t2_g4_metal_sword(c.id, "mk:pl_orig_3"))
	var pl_sw4_id: String = db.add("items", _make_unique_t2_g4_metal_sword(c.id, "mk:pl_orig_4"))
	var pl_forb_id: String = db.add("items", {
		"kind": "cong_phap", "name": "Huyền Kiếm Chân Truyền", "tech_id": "cp_forb_barter",
		"tier": 2, "tech_kind": "main", "names": ["kim"], "origin": "authored",
		"sect_owner_id": "s_foreign_leak", "value": 1500, "qty": 1, "owner_id": c.id,
	})

	# Open MoneyLedger season books AFTER spawning test NPCs so Formula H tracks exact delta.
	var ledger := MoneyLedger.new(db, c)
	ledger.open_season()

	# 1. Neutral NPC (att = 5) refuses Tier-2 Barter.
	var r_neut: Dictionary = s.commit_barter("npc_neut", [pl_sw1_id], [], "", 0, true)
	assert_false(bool(r_neut.ok), "Neutral NPC (att = 5) refuses Tier-2 Barter")
	assert_eq(str(r_neut.reason), "attitude_too_low", "Neutral refusal reason is attitude_too_low")

	# 2. Warm NPC (att = 15): Rule 9 refuses equipped item; unique locked; non-unique open.
	var bv_warm: Dictionary = GameQuery.barter_view(s, "npc_warm")
	var offered_ids: Array = Array(bv_warm.npc_items).map(func(x): return str(x.id))
	var locked_ids: Array = Array(bv_warm.npc_locked).map(func(x): return str(x.id))
	assert_false(offered_ids.has(warm_eq_id), "#30 Rule 9: equipped NPC item absent from barter_view.npc_items")
	assert_true(offered_ids.has(warm_nonuniq_id), "Warm NPC offers unequipped non-unique Tier-2 item")
	assert_true(locked_ids.has(warm_uniq_id), "Warm NPC locks unique Tier-2 item behind Friendly (att >= 30)")
	var r_eq: Dictionary = s.commit_barter("npc_warm", [pl_sw1_id], [warm_eq_id], "", 0, true)
	assert_false(bool(r_eq.ok), "#30 Rule 9: committing equipped NPC item is refused")
	assert_eq(str(r_eq.reason), "npc_equipped_item", "Equipped NPC item refusal code is npc_equipped_item")
	var r_uniq_locked: Dictionary = s.commit_barter("npc_warm", [pl_sw1_id], [warm_uniq_id], "player_to_npc", 5000, true)
	assert_false(bool(r_uniq_locked.ok), "Warm NPC refuses unique item barter")
	assert_eq(str(r_uniq_locked.reason), "attitude_too_low", "Warm unique refusal code is attitude_too_low")

	# 3. 0-cash NPC (cash_max == 0): evaluates V_npc >= 1, npc_boot_max == 0, accepts pure item-for-item swap,
	#    preserves origin_market, stamps market_bought: true on received cong_phap, and equips won sword!
	var ap_zero: Dictionary = GameQuery.appraise_barter(s, "npc_zero", [pl_sw1_id], [zero_cp_id])
	assert_true(bool(ap_zero.valid), "0-cash NPC pure swap appraisal valid")
	assert_eq(int(ap_zero.cash_max), 0, "0-cash NPC has cash_max == 0")
	assert_eq(int(ap_zero.npc_boot_max), 0, "0-cash NPC caps npc_boot_max at 0")
	assert_true(int(ap_zero.v_npc_received) >= 1, "0-cash NPC still evaluates V_npc >= 1")
	assert_true(bool(ap_zero.will_accept_no_boot), "0-cash NPC accepts favorable pure item-for-item swap")
	var r_zero: Dictionary = s.commit_barter("npc_zero", [pl_sw1_id], [zero_cp_id], "", 0, true)
	assert_true(bool(r_zero.ok), "0-cash NPC pure item-for-item swap succeeds")
	assert_eq(str(db.get_record("items", pl_sw1_id).get("origin_market", "")), "mk:pl_orig_1", "origin_market preserved on player -> NPC bartered item")
	assert_eq(str(db.get_record("items", zero_cp_id).get("origin_market", "")), "mk:zero_orig", "origin_market preserved on NPC -> player bartered item")
	assert_true(bool(db.get_record("items", zero_cp_id).get("market_bought", false)), "Received cong_phap stamped market_bought: true")
	assert_true(Array(db.get_record("people", "npc_zero").get("equipped", [])).has(pl_sw1_id), "Sword Elder equips won upgrade artifact (g_eval > 0 and fit_raw >= 0)")

	# 4. Bidirectional boot:
	#    (a) npc_boot exceeding 30% cap refused atomically;
	#    (b) valid npc_boot (npc_to_player) settles via MoneyLedger (gap == 0);
	#    (c) valid player_boot (player_to_npc) on Friendly unique item settles via MoneyLedger (gap == 0).
	var ap_warm: Dictionary = GameQuery.appraise_barter(s, "npc_warm", [pl_sw2_id], [warm_nonuniq_id])
	var share_cap: int = int(floor(0.30 * float(int(ap_warm.v_npc_received))))
	assert_eq(int(ap_warm.npc_boot_share_cap), share_cap, "npc_boot_share_cap == floor(0.30 * V_npc_received)")
	var r_over_boot: Dictionary = s.commit_barter("npc_warm", [pl_sw2_id], [warm_nonuniq_id], "npc_to_player", share_cap + 1, true)
	assert_false(bool(r_over_boot.ok), "npc_boot > floor(0.30 * V_npc_received) refused")
	assert_eq(str(r_over_boot.reason), "npc_boot_exceeds_cap", "Refusal code is npc_boot_exceeds_cap")
	assert_eq(str(db.get_record("items", pl_sw2_id).get("owner_id", "")), c.id, "Failed over-boot leaves player item untouched")

	var ok_npc_boot: int = mini(int(ap_warm.npc_boot_max), maxi(1, int(ap_warm.v_npc_received) - int(ap_warm.v_npc_ask_total)))
	var pl_lt_before: int = c.linh_thach
	var r_nboot: Dictionary = s.commit_barter("npc_warm", [pl_sw2_id], [warm_nonuniq_id], "npc_to_player", ok_npc_boot, true)
	assert_true(bool(r_nboot.ok), "Valid npc_boot barter commits cleanly")
	assert_eq(c.linh_thach, pl_lt_before + ok_npc_boot, "Player purse increased by exact npc_boot")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H gap == 0 after npc_boot barter")

	# Friendly NPC (att = 35): barter unique item with player_boot (player_to_npc) via InteractionService._exec_trade!
	var ap_frnd: Dictionary = GameQuery.appraise_barter(s, "npc_frnd", [pl_sw3_id], [frnd_uniq_id])
	assert_true(bool(ap_frnd.valid), "Friendly NPC opens unique Tier-2 barter")
	var need_pboot: int = maxi(1, int(ap_frnd.v_npc_ask_total) - int(ap_frnd.v_npc_received))
	var pl_lt_before2: int = c.linh_thach
	var r_pboot: Dictionary = s.interact("npc_frnd", "trade", {
		"trade_action": "barter",
		"player_ids": [pl_sw3_id],
		"npc_ids": [frnd_uniq_id],
		"boot_dir": "player_to_npc",
		"boot_amt": need_pboot,
		"confirmed": true,
	})
	assert_true(bool(r_pboot.ok) and bool(r_pboot.accepted), "Friendly unique barter with player_boot succeeds through InteractionService._exec_trade")
	assert_eq(c.linh_thach, pl_lt_before2 - need_pboot, "Player purse decreased by exact player_boot")
	assert_eq(str(db.get_record("items", frnd_uniq_id).get("owner_id", "")), c.id, "Player received Friendly NPC's unique treasure")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H gap == 0 after player_boot barter")

	# 5. Alchemist Elder receiving off-build Metal Sword does NOT equip it (g_eval <= 0 / fit_raw < 0).
	var r_alch: Dictionary = s.commit_barter("npc_alch_b", [pl_sw4_id], [], "", 0, true)
	assert_true(bool(r_alch.ok), "Alchemist Elder accepts off-build sword barter")
	assert_false(Array(db.get_record("people", "npc_alch_b").get("equipped", [])).has(pl_sw4_id), "Alchemist Elder does NOT equip off-build sword")

	# 6. Outside-territory chân truyền Barter arms F16 leak discovery (channel == "barter").
	var r_forb: Dictionary = s.commit_barter("npc_warm", [pl_forb_id], [], "", 0, true)
	assert_true(bool(r_forb.ok), "Outside-territory chân truyền Barter commits when confirmed")
	assert_true(bool(r_forb.leak_armed), "F16 leak armed on outside-territory chân truyền Barter")
	var active_leaks: Array = _MarketPavilion.active_manual_leaks(db)
	var found_barter_leak: bool = false
	for lk in active_leaks:
		if str(lk.get("channel", "")) == "barter" and str(lk.get("item_id", "")) == pl_forb_id and str(lk.get("holder_id", "")) == "npc_warm":
			found_barter_leak = true
			break
	assert_true(found_barter_leak, "Active F16 leak record stores channel='barter' and holder_id='npc_warm'")

	# 7. Over-cargo Barter returns cargo_full atomically.
	var heavy_npc_id: String = db.add("items", {
		"kind": "artifact", "name": "Trọng Thiết Đỉnh", "base": "an", "tier": 2, "grade": 2,
		"element": "tho", "attack": 200.0, "defense": 100.0, "affixes": [], "weight": 9999,
		"qty": 1, "owner_id": "npc_warm",
	})
	var r_cargo: Dictionary = s.commit_barter("npc_warm", [], [heavy_npc_id], "player_to_npc", 20000, true)
	assert_false(bool(r_cargo.ok), "Over-cargo Barter refused atomically")
	assert_eq(str(r_cargo.reason), "cargo_full", "Over-cargo refusal code is cargo_full")
	assert_eq(str(db.get_record("items", heavy_npc_id).get("owner_id", "")), "npc_warm", "Over-cargo item stays with NPC")

	# 8. Look-only lock: pending event blocks commit_barter with reason == "event_waiting".
	s.pending_event = {"id": "ev_block", "title": "Blocking Modal"}
	var r_lock: Dictionary = s.commit_barter("npc_warm", [], [heavy_npc_id], "player_to_npc", 20000, true)
	assert_false(bool(r_lock.ok), "commit_barter blocked while modal event pending")
	assert_eq(str(r_lock.reason), "event_waiting", "Look-only refusal code is event_waiting")
	s.pending_event = {}

	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "Formula H exact conservation across entire AC-2 suite")
	s.shutdown()


# --- AC-3: 5-Band Anti-Flip Hierarchy, 0.79 max_uses Cap on Both Branches, Provenance Caps, Qty Split ---

func test_ac3_five_band_hierarchy_max_uses_079_cap_provenance_caps_and_stack_split() -> void:
	var s: GameSession = _make_session(false, 7071)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var items := ItemFactory.new(gd)
	var c: Character = s.player
	c.realm_index = 2
	c.linh_thach = 50000
	s.sync_player()

	# 1. Verify strict monotone 5-band anti-flip hierarchy from economy.json.
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var auc_cfg: Dictionary = gd.file(WorldEconomy.FILE).get("auction", {}) as Dictionary
	var pawn_rate: float = float(app_cfg.get("pawn_rate", 0.55))
	var barter_bid_cap: float = float(app_cfg.get("barter_bid_cap", 1.15))
	var auction_net_cap: float = float(app_cfg.get("auction_bid_cap", 1.35)) * (1.0 - float(auc_cfg.get("house_fee", 0.10)))
	var ask_mult: float = float(app_cfg.get("ask_mult", 1.25))
	var showcase_markup: float = float(app_cfg.get("showcase_markup", 1.80))
	assert_true(pawn_rate < barter_bid_cap, "Band 1 Pawn (0.55) < Band 2 Barter Bid (1.15)")
	assert_true(barter_bid_cap < auction_net_cap, "Band 2 Barter Bid (1.15) < Band 3 Auction Net (1.215)")
	assert_true(auction_net_cap < ask_mult, "Band 3 Auction Net (1.215) < Band 4 Barter Ask (1.25)")
	assert_true(ask_mult < showcase_markup, "Band 4 Barter Ask (1.25) < Band 5 Showcase (1.80)")

	var collector_npc: Dictionary = _make_sword_elder(gd, db, "npc_coll_ac3", c.location_id, 35, 10000.0, {
		"npc_traits": {"personality": ["collector"], "calling": "", "fate": [], "gained": []},
	})

	# Verify exact V_npc_ask == ceil(1.25 * V_appraised - 1e-6).
	var t2_sw: Dictionary = _make_unique_t2_g4_metal_sword(c.id)
	var ask_info: Dictionary = _MarketEval.npc_surplus_ask(gd, t2_sw)
	var v_app_sw: int = _MarketAppraisal.v_appraised(gd, t2_sw)
	assert_eq(int(ask_info.v_ask), int(ceil(1.25 * float(v_app_sw) - 1e-6)), "V_npc_ask == ceil(1.25 * V_appraised - 1e-6)")

	# 2. Permanent max_uses pill (tay_tuy_dan): 0.79 cap on BOTH `if` and `else` branches even for collector!
	var ttd: Dictionary = items.pill("tay_tuy_dan", 0, 3)
	ttd["owner_id"] = c.id
	var ttd_id: String = db.add("items", ttd)
	var ttd_rec: Dictionary = db.get_record("items", ttd_id)

	# `if` branch: g_eval == 0.65 (unused), collector NPC -> Barter & player-consigned Auction clamp <= 0.79!
	var w_ttd_if_barter: Dictionary = _MarketEval.evaluate_item(gd, db, collector_npc, ttd_rec, "barter", 40, 101, c.id, s.builds)
	assert_near(float(w_ttd_if_barter.g_eval), 0.65, 1e-6, "Unused tay_tuy_dan takes if-branch (g_eval == 0.65)")
	assert_near(float(w_ttd_if_barter.fodder_mult), 0.80, 1e-6, "Collector fodder_mult is 0.80")
	assert_true(float(w_ttd_if_barter.wtp_mult) <= 0.79 + 1e-9, "Barter max_uses pill if-branch clamps <= 0.79 even for collector")
	assert_near(float(w_ttd_if_barter.wtp_mult), 0.79, 1e-6, "Barter max_uses pill if-branch equals exact 0.79")

	var w_ttd_if_pconsign: Dictionary = _MarketEval.compute_wtp(gd, db, collector_npc, ttd_rec, "auction", 40, 0.65, 0.25, c.id)
	assert_near(float(w_ttd_if_pconsign.wtp_mult), 0.79, 1e-6, "Player-consigned Auction max_uses pill clamps to 0.79")

	# `else` branch: g_eval == 0.0 (max_uses reached), collector NPC -> STILL clamps to 0.79 (NOT 0.80)!
	var coll_maxed: Dictionary = collector_npc.duplicate(true)
	coll_maxed["pill_uses"] = {"tay_tuy_dan": 3}
	var w_ttd_else_barter: Dictionary = _MarketEval.evaluate_item(gd, db, coll_maxed, ttd_rec, "barter", 40, 101, c.id, s.builds)
	assert_eq(float(w_ttd_else_barter.g_eval), 0.0, "Maxed tay_tuy_dan takes else-branch (g_eval == 0.0)")
	assert_near(float(w_ttd_else_barter.wtp_mult), 0.79, 1e-6, "Else-branch max_uses pill clamps collector 0.80 -> 0.79!")

	# House Auction lot (`consignor_id == ""`): allows upgrade_cap == 1.35 (CD Ruling Option a).
	var w_ttd_house: Dictionary = _MarketEval.compute_wtp(gd, db, collector_npc, ttd_rec, "auction", 40, 0.65, 0.25, "")
	assert_true(float(w_ttd_house.wtp_mult) > 1.15 and float(w_ttd_house.wtp_mult) <= 1.35 + 1e-9, "House Great-Seat max_uses Auction lot allows upgrade_cap = 1.35")

	# 3. Provenance caps: shelf_origin blueprint (0.55) vs looted duplicate blueprint (full value);
	#    market_bought cong_phap (0.55); auction_bought_s delta 2 (0.80) vs delta 4 (uncapped).
	var bp_tpl: String = ""
	for n_v in Array(gd.file("items_named").get("named", [])):
		if n_v is Dictionary and int((n_v as Dictionary).get("grade", 0)) == 2 and items.is_craftable_named(str((n_v as Dictionary).get("id", ""))):
			bp_tpl = str((n_v as Dictionary).get("id", ""))
			break
	var bp_shelf: Dictionary = items.artifact_blueprint(bp_tpl, 1)
	bp_shelf["shelf_origin"] = true
	var bp_looted: Dictionary = items.artifact_blueprint(bp_tpl, 1)
	var w_bp_shelf: Dictionary = _MarketEval.evaluate_item(gd, db, collector_npc, bp_shelf, "barter", 40, 101, c.id, s.builds)
	var w_bp_looted: Dictionary = _MarketEval.evaluate_item(gd, db, collector_npc, bp_looted, "barter", 40, 101, c.id, s.builds)
	assert_near(float(w_bp_shelf.wtp_mult), 0.55, 1e-6, "shelf_origin: true blueprint clamps WTP_mult == 0.55")
	assert_true(float(w_bp_looted.wtp_mult) > 0.80, "Looted duplicate blueprint keeps full valuation (got %.3f)" % float(w_bp_looted.wtp_mult))

	var cp_mb: Dictionary = {
		"kind": "cong_phap", "name": "Huyền Kim Kiếm Điển", "tech_id": "cp_mb_t2",
		"tier": 2, "tech_kind": "main", "names": ["kim"], "origin": "authored",
		"market_bought": true, "value": 1500, "qty": 1, "owner_id": c.id,
	}
	var w_cp_mb: Dictionary = _MarketEval.evaluate_item(gd, db, collector_npc, cp_mb, "barter", 40, 101, c.id, s.builds)
	assert_near(float(w_cp_mb.wtp_mult), 0.55, 1e-6, "market_bought: true cong_phap clamps WTP_mult == 0.55")

	var sw_auc: Dictionary = _make_unique_t2_g4_metal_sword(c.id)
	sw_auc["auction_bought_s"] = 38
	var w_auc_d2: Dictionary = _MarketEval.compute_wtp(gd, db, collector_npc, sw_auc, "barter", 40, 0.70, 0.75, c.id)
	var w_auc_d4: Dictionary = _MarketEval.compute_wtp(gd, db, collector_npc, sw_auc, "barter", 42, 0.70, 0.75, c.id)
	assert_near(float(w_auc_d2.wtp_mult), 0.80, 1e-6, "auction_bought_s at delta 2 clamps Barter WTP_mult <= 0.80")
	assert_true(float(w_auc_d4.wtp_mult) > 0.80, "auction_bought_s at delta 4 uncaps cleanly (got %.3f)" % float(w_auc_d4.wtp_mult))

	# 4. Edge case: Stacked qty = 3 tay_tuy_dan splits qty == 1 cleanly on commit_barter!
	var r_split: Dictionary = s.commit_barter("npc_coll_ac3", [ttd_id], [], "", 0, true)
	assert_true(bool(r_split.ok), "Stacked qty=3 max_uses pill barters cleanly")
	assert_eq(int(db.get_record("items", ttd_id).get("qty", 0)), 2, "Player retains qty == 2 on source stack after qty == 1 split")
	var given_id: String = str(Array(r_split.given_ids)[0])
	assert_true(given_id != ttd_id, "Split unit received fresh item id")
	assert_eq(int(db.get_record("items", given_id).get("qty", 0)), 1, "Transferred split unit has exact qty == 1")
	assert_eq(str(db.get_record("items", given_id).get("owner_id", "")), "npc_coll_ac3", "Transferred split unit owned by NPC")

	s.shutdown()


# --- AC-4: Pure GameQuery.appraise_barter, BackgroundCall One-Job Guard, _read_cache, Performance ---

func test_ac4_pure_appraise_barter_background_call_read_cache_and_perf() -> void:
	var s: GameSession = _make_session(true, 8081)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	c.realm_index = 2
	c.linh_thach = 20000
	s.sync_player()

	_make_sword_elder(gd, db, "npc_bg_sword", c.location_id, 15, 5200.0)
	var sw_id: String = db.add("items", _make_unique_t2_g4_metal_sword(c.id))
	var npc_surplus_id: String = db.add("items", {
		"kind": "artifact", "name": "Thanh Đồng Kiếm", "base": "phi_kiem", "tier": 2, "grade": 2,
		"element": "kim", "unique": false, "attack": 220.0, "defense": 0.0, "affixes": [],
		"qty": 1, "owner_id": "npc_bg_sword",
	})

	# Snapshot session state & rng BEFORE any GameQuery calls.
	var snap_before: Dictionary = s.to_dict()
	var json_before: String = JSON.stringify(snap_before)
	var rng_state_before: int = s.rng.state
	assert_false(snap_before.has("_read_cache"), "_read_cache is absent from GameSession.to_dict()")

	# Pure barter_view check.
	var bv: Dictionary = GameQuery.barter_view(s, "npc_bg_sword")
	assert_true(bool(bv.ok), "GameQuery.barter_view returns ok")
	assert_eq(JSON.stringify(s.to_dict()), json_before, "GameQuery.barter_view leaves to_dict() bit-identical")
	assert_eq(s.rng.state, rng_state_before, "GameQuery.barter_view leaves session.rng.state bit-identical")

	# Call #1 via BackgroundCall (real N_mirror = 6 mirror duels off-thread) + one-job guard test!
	var bg := _BackgroundCall.new()
	var started_first: bool = bg.start(func() -> Dictionary:
		return GameQuery.appraise_barter(s, "npc_bg_sword", [sw_id], [npc_surplus_id])
	)
	assert_true(started_first, "BackgroundCall starts first appraisal job")
	var started_concurrent: bool = bg.start(func() -> Dictionary:
		return {"should_not_run": true}
	)
	assert_false(started_concurrent, "ADR-0006 one-job guard rejects concurrent BackgroundCall while appraisal runs")

	var t_wait0: int = Time.get_ticks_usec()
	while not bg.is_done():
		OS.delay_msec(1)
	var call1_ms: float = float(Time.get_ticks_usec() - t_wait0) / 1000.0
	var res1: Dictionary = bg.finish() as Dictionary

	assert_true(bool(res1.valid), "First BackgroundCall appraisal succeeds")
	assert_false(bool(res1.get("from_cache", true)), "First call is a cache miss")
	assert_eq(int(res1.get("mirror_fights_run", 0)), 6, "First call executes 6 mirror duels off-thread")
	assert_true(float(res1.get("max_fight_ms", 999.0)) < 50.0, "Each mirror fight resolves < 50 ms headless (max %.2f ms)" % float(res1.get("max_fight_ms", 0.0)))
	assert_true(res1.player_items.size() == 1 and (res1.player_items[0] as Dictionary).has("breakdown"), "Structured Breakdown payload present")

	# Pure-peek check after Call #1: to_dict() and rng.state bit-identical, _read_cache absent from to_dict().
	var snap_after1: Dictionary = s.to_dict()
	assert_false(snap_after1.has("_read_cache"), "_read_cache still absent from to_dict() after caching")
	assert_eq(JSON.stringify(snap_after1), json_before, "to_dict() bit-identical after BackgroundCall appraisal")
	assert_eq(s.rng.state, rng_state_before, "session.rng.state bit-identical after BackgroundCall appraisal")

	# Call #2 via BackgroundCall: must hit s._read_cache in < 1 ms (measured inside the callable & end-to-end)!
	var hit_elapsed := [0.0]
	assert_true(bg.start(func() -> Dictionary:
		var t0: int = Time.get_ticks_usec()
		var r: Dictionary = GameQuery.appraise_barter(s, "npc_bg_sword", [sw_id], [npc_surplus_id])
		hit_elapsed[0] = float(Time.get_ticks_usec() - t0) / 1000.0
		return r
	))
	var res2: Dictionary = bg.finish() as Dictionary
	assert_true(bool(res2.get("from_cache", false)), "Second call hits s._read_cache")
	assert_eq(int(res2.get("mirror_fights_run", -1)), 0, "Cache hit runs 0 mirror fights")
	assert_true(float(hit_elapsed[0]) < 1.0, "Second call hits s._read_cache in < 1 ms (measured %.3f ms)" % float(hit_elapsed[0]))
	assert_eq(int(res2.v_npc_received), int(res1.v_npc_received), "Cached V_npc matches Call #1")

	# Mutating returned deep copy does NOT poison s._read_cache.
	res2["v_npc_received"] = -999
	var res2_check: Dictionary = GameQuery.appraise_barter(s, "npc_bg_sword", [sw_id], [npc_surplus_id])
	assert_eq(int(res2_check.v_npc_received), int(res1.v_npc_received), "GameQuery returns deep copies (cache unpolluted)")

	# Incrementing state_revision invalidates s._read_cache cleanly!
	s.state_revision += 1
	assert_true(bg.start(func() -> Dictionary:
		return GameQuery.appraise_barter(s, "npc_bg_sword", [sw_id], [npc_surplus_id])
	))
	var res3: Dictionary = bg.finish() as Dictionary
	assert_false(bool(res3.get("from_cache", true)), "state_revision bump invalidates s._read_cache")
	assert_eq(int(res3.get("mirror_fights_run", 0)), 6, "Post-invalidation call re-runs 6 mirror duels")
	assert_eq(int(res3.v_npc_received), int(res1.v_npc_received), "Re-evaluated V_npc is deterministic")

	print("[Story 005 Perf] Call #1 (6 mirror duels off-thread): %.2f ms (max single fight: %.2f ms); Call #2 (_read_cache hit): %.3f ms" % [
		call1_ms, float(res1.get("max_fight_ms", 0.0)), float(hit_elapsed[0])
	])
	s.shutdown()
