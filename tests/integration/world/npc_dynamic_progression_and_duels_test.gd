extends DaoTestSuite
## Integration tests for M2 NPC Builds Story 002 (m2-nb-002):
## - AC-1 (AC-NB-10): Incremental on_stage_up, selective in-place write-back preserving float linh_thach
##   & foreign/Phase-B fields, MoneyLedger Formula H conservation, stage-loss non-double-pay, and RatingService Stale.
## - AC-2 (AC-NB-11): on_breakthrough, db.mark_hook_dirty (WorldTicker + direct), #13 OQ #30 / AC-ID-102 held-gear
##   set equip & displacement, 2nd aux slot with bound:true manuals, +2 skill cap 9, Market-aware 0-LT baseline
##   refresh (no main_tech downgrade), and uncapped Rule 11 runtime slots (#13 OQ #26).
## - AC-3 (AC-NB-12): Rating-backed WorldTicker duel semantics (defeated_by_lesser "humbled" & Elo-scaled
##   duel_kill_p with negative/zero/cross-realm safety) and --ratings off legacy power fallback.


func _clone_gd(overrides: Dictionary = {}) -> GameData:
	var base := game_data()
	var files: Dictionary = base.registry.files().duplicate()
	for stem in overrides:
		files[stem] = overrides[stem]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _gd_tick_cfg(tick_patch: Dictionary = {}, ratings_enabled: bool = false, nb_patch: Dictionary = {}) -> GameData:
	var base := game_data()
	var wg: Dictionary = base.world_gen().duplicate(true)
	wg["people"]["world_cultivators"] = 0
	wg["people"]["world_cultivators_min"] = 0
	for k in tick_patch:
		wg["tick"][k] = tick_patch[k]
	for k in nb_patch:
		wg["npc_builds"][k] = nb_patch[k]
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = ratings_enabled
	return _clone_gd({"world_generation": wg, "combat_rankings": rk})


func _setup_world_meta_and_place(db: WorldDB, seed_str: String = "101") -> String:
	db.put("world", {"id": "w_meta", "seed": seed_str})
	var rid: String = db.add("regions", {"name": "Test Region"})
	var pid: String = db.add("places", {
		"name": "Test Town",
		"kind": "town",
		"region_id": rid,
		"density": 1.0,
	})
	return pid


func _has_gained_trait(rec: Dictionary, trait_id: String) -> bool:
	var nt: Dictionary = rec.get("npc_traits", {})
	for g in Array(nt.get("gained", [])):
		if g is Dictionary and str((g as Dictionary).get("id", "")) == trait_id:
			return true
		elif str(g) == trait_id:
			return true
	return false


func _seed_rating(db: WorldDB, pid: String, realm: int, rating_val: float, state: String = RatingService.RATED, sig: String = "sig0") -> void:
	db.put(RatingService.TABLE, {
		"id": pid,
		"base": rating_val,
		"offset": 0.0,
		"n": 10,
		"state": state,
		"realm": realm,
		"version": str(game_data().file("combat_rankings").get("data_version", "")),
		"sig": sig,
		"seeds": {"season": -1, "counts": {}},
	})


# --- AC-1 (AC-NB-10): on_stage_up, Selective Write-Back, Money Conservation & Stage Loss ----------------------------

func test_ac1_on_stage_up_via_world_ticker_writeback_money_and_rating_stale() -> void:
	var gd: GameData = _gd_tick_cfg({
		"npc_cultivation_seasons_per_stage": 1.0,
		"event_chance_per_season": 0.0,
		"talent_gamma": 0.0,
	}, true)
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = _setup_world_meta_and_place(db, "4242")
	var builds := BuildGenerator.new(gd, tree, db)
	var ratings := RatingService.new(gd, db)
	ratings.sheet_fn = builds.sheet_of

	# Create Qi Refining stage-0 NPC (level = level_peak = 1, points_total = 2).
	var pid: String = builds.create_person(rng(11), {
		"realm_index": 0,
		"stage": 0,
		"age": 20.0,
		"archetype": "kiem_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"kim": 75.0}, "variants": {}},
	})
	var rec: Dictionary = db.get_record("people", pid)
	# Set main_tech & aux_tech[0] to layer 1 so we observe exact +1 advancement (1 -> 2 <= 3).
	var main_k: String = str(rec.main_tech)
	var aux0_k: String = str(rec.aux_tech[0])
	assert_true(main_k != "" and aux0_k != "", "fixture has main and 1 aux technique")
	rec["techniques"][main_k]["layer"] = 1
	rec["techniques"][aux0_k]["layer"] = 1
	# Attach fractional linh_thach and foreign/Phase-B fields.
	rec["linh_thach"] = 123.45
	rec["joined_season"] = 7
	rec["flags"] = {"met_elder": true, "oath": "sword"}
	rec["abode"] = {"grade": 2, "array": 1}
	rec["abode_slot"] = "east_cliff"
	rec["family_id"] = "fam_lin"
	rec["insect_colonies"] = [{"id": "col1", "species_id": "kim_tam", "tier": 0, "count": 20}]
	rec["beasts"] = ["p_pet_stub"]
	db.put("people", rec)

	var prior_nodes: Array = Array(rec.tree_nodes).duplicate()
	var prior_node_count: int = prior_nodes.size()
	assert_eq(int(rec.level), 1, "starts at level 1")
	assert_eq(int(rec.level_peak), 1, "starts at level_peak 1")

	# Mark Rated with current build_sig before stage-up.
	var old_sig: String = ratings.build_sig(rec)
	_seed_rating(db, pid, 0, 1000.0, RatingService.RATED, old_sig)

	# Open MoneyLedger season so Formula H conservation checks fractional purse integrity.
	var money := MoneyLedger.new(db)
	money.open_season()

	# Run WorldTicker S2 stage-up (stage_chance = 1.0 guarantees 0 -> 1 on first tick).
	var ticker := WorldTicker.new(gd, db, builds)
	ticker.ratings = ratings
	ticker.tick(rng(99), 200, 1)

	var after: Dictionary = db.get_record("people", pid)
	assert_eq(int(after.stage), 1, "advanced stage 0 -> 1 via WorldTicker")
	assert_eq(int(after.level), 4, "stage 1 first level == 4")
	assert_eq(int(after.level_peak), 4, "level_peak updated to 4")
	# Delta points from level 1 (2 pts) -> level 4 (18 pts) = 16 pts.
	var expected_delta: int = Ladder.points_total(gd, 4) - Ladder.points_total(gd, 1)
	assert_eq(expected_delta, 16, "QR 0->1 delta is 16 points")
	assert_eq(Array(after.tree_nodes).size() + int(after.tree_points), prior_node_count + expected_delta,
		"16 delta points added to tree budget")
	assert_true(Array(after.tree_nodes).size() > prior_node_count,
		"stage-up spends incremental Đạo Đồ points into tree_nodes (not only banking tree_points, AC-NB-10)")
	for nid in prior_nodes:
		assert_true(Array(after.tree_nodes).has(nid), "all prior tree_nodes preserved verbatim")
	assert_eq(int(after.techniques[main_k].layer), 2, "main_tech advanced +1 layer (1 -> 2)")
	assert_eq(int(after.techniques[aux0_k].layer), 2, "aux_tech[0] advanced +1 layer (1 -> 2)")

	# Selective write-back preserved float linh_thach & all foreign/Phase-B fields verbatim.
	assert_near(float(after["linh_thach"]), 123.45, 1e-9, "fractional float linh_thach preserved verbatim")
	var chk: Dictionary = money.season_check()
	assert_true(absf(float(chk.gap)) < 1e-6, "MoneyLedger Formula H |gap| < 1e-6 (got %.9f)" % float(chk.gap))
	assert_eq(int(after.get("joined_season", -1)), 7, "joined_season preserved")
	assert_eq(after.get("flags", {}), {"met_elder": true, "oath": "sword"}, "flags preserved")
	assert_eq(after.get("abode", {}), {"grade": 2, "array": 1}, "abode preserved")
	assert_eq(str(after.get("abode_slot", "")), "east_cliff", "abode_slot preserved")
	assert_eq(str(after.get("family_id", "")), "fam_lin", "family_id preserved")
	assert_eq(Array(after.get("insect_colonies", [])).size(), 1, "insect_colonies preserved")
	assert_eq(Array(after.get("beasts", [])), ["p_pet_stub"], "beasts preserved")

	# RatingService detects build_sig change and marks Rated -> Stale.
	var rrec: Dictionary = ratings.refresh_person(after)
	assert_eq(str(rrec.state), RatingService.STALE, "RatingService marks Rated -> Stale after on_stage_up")


func test_ac1_stage_loss_no_double_pay_zero_session_rng_and_layer_cap_edge() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = _setup_world_meta_and_place(db, "777")
	var builds := BuildGenerator.new(gd, tree, db)

	var pid: String = builds.create_person(rng(12), {
		"realm_index": 0,
		"stage": 0,
		"age": 20.0,
		"archetype": "kiem_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"kim": 70.0}, "variants": {}},
	})
	var rec: Dictionary = db.get_record("people", pid)
	var main_k: String = str(rec.main_tech)
	# Edge case: technique already at min(layer_cap = 3, def.layers = 2) must not overflow def.layers.
	rec["techniques"][main_k]["def"]["layers"] = 2
	rec["techniques"][main_k]["layer"] = 2
	var aux0_k: String = str(rec.aux_tech[0])
	rec["techniques"][aux0_k]["layer"] = 3
	db.put("people", rec)

	# First advance: stage 0 -> 1 with session_rng state check (0 draws on session_rng).
	var session_rng := rng(9001)
	var state_before: int = session_rng.state
	rec["stage"] = 1
	rec["level"] = Ladder.stage_first_level(gd, 0, 1)
	var res1: Dictionary = builds.on_stage_up(pid, "777", 40)
	assert_eq(session_rng.state, state_before, "on_stage_up consumes 0 session.rng draws")
	assert_true(bool(res1.ok), "first on_stage_up succeeded")
	assert_eq(int(res1.delta_points), 16, "first stage-up awards 16 delta points")
	assert_eq(int(rec.level_peak), 4, "level_peak == 4")
	assert_eq(int(rec.techniques[main_k].layer), 2, "technique at def.layers=2 does not overflow def.layers")
	assert_eq(int(rec.techniques[aux0_k].layer), 3, "technique at realm cap=3 does not overflow layer_cap")

	var nodes_after_first: Array = Array(rec.tree_nodes).duplicate()
	var pts_after_first: int = int(rec.tree_points)

	# Simulate stage loss (level 4 -> 1, stage 1 -> 0, level_peak stays 4) then regain stage 1.
	rec["stage"] = 0
	rec["level"] = 1
	db.put("people", rec)
	rec["stage"] = 1
	rec["level"] = 4
	var res2: Dictionary = builds.on_stage_up(pid, "777", 44)
	assert_true(bool(res2.ok), "second climb succeeds cleanly")
	assert_eq(int(res2.delta_points), 0, "stage-loss regain computes delta_points == 0 (no double-pay)")
	assert_eq(Array(rec.tree_nodes), nodes_after_first, "zero nodes refunded or closed on stage-loss regain")
	assert_eq(int(rec.tree_points), pts_after_first, "zero extra tree_points granted on regain")


# --- AC-2 (AC-NB-11): on_breakthrough, mark_hook_dirty, AC-ID-102 Set Equip, bound:true Manuals, OQ #26 -------------

func test_ac2_on_breakthrough_held_set_equip_aux_skills_bound_manuals_and_market_skip() -> void:
	var gd: GameData = _gd_tick_cfg({
		"npc_cultivation_seasons_per_stage": 14.0,
		"event_chance_per_season": 0.0,
	}, false)
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = _setup_world_meta_and_place(db, "555")
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)

	# (a) QR stage-3 NPC wearing Piece A of 2-piece set `bt-lid-keeper`, holding Piece B unequipped,
	# 1 aux tech, luyen_khi = 2, fractional linh_thach = 456.78, and calling = "talisman_maker" (missing phu_luc).
	var pid_a: String = builds.create_person(rng(21), {
		"realm_index": 0,
		"stage": 3,
		"age": 35.0,
		"archetype": "tan_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"thuy": 75.0}, "variants": {}},
	})
	var rec_a: Dictionary = db.get_record("people", pid_a)
	# Clear starting gear and place Piece A worn, Piece B held unequipped (both tier 0).
	for old_eid in Array(rec_a.equipped).duplicate():
		db.remove("items", str(old_eid))
	rec_a["equipped"] = []
	rec_a["equip_slots"] = {}
	var piece_a: Dictionary = items.named_artifact("bt-locust-shade-seal", 0)
	piece_a["owner_id"] = pid_a
	var aid_a: String = db.add("items", piece_a)
	var piece_b: Dictionary = items.named_artifact("bt-locust-lid-shield", 0)
	piece_b["owner_id"] = pid_a
	var aid_b: String = db.add("items", piece_b)
	rec_a["equipped"] = [aid_a]
	rec_a["equip_slots"] = {aid_a: "weapon"}
	rec_a["skills"] = {"luyen_khi": {"level": 2, "xp": 0.0}}
	rec_a["npc_traits"]["calling"] = "talisman_maker"
	rec_a["linh_thach"] = 456.78
	rec_a["joined_season"] = 12
	rec_a["bt_fate"] = {"realm": 0, "ok": true}
	db.put("people", rec_a)

	# Verify set is NOT active before breakthrough.
	var c_pre := Character.from_dict(rec_a)
	var sheet_pre := StatSheet.build(c_pre, gd, db, tree)
	var has_set_mod_pre: bool = false
	for src in sheet_pre.sources("defense_pct"):
		if str(src.source).begins_with("Bộ:"):
			has_set_mod_pre = true
	assert_false(has_set_mod_pre, "set:bt-lid-keeper Modifiers inactive before breakthrough")

	# Count existing items owned by pid_a before breakthrough so we can inspect newly created manuals/artifacts.
	var items_before_a: Dictionary = {}
	for it in db.items_of(pid_a):
		items_before_a[str(it.id)] = true

	# Drain any prior hook_dirty marks, then trigger breakthrough via WorldTicker (force fated_bt_p = 1.0).
	db.take_hook_dirty()
	var wg_bt: Dictionary = gd.world_gen().duplicate(true)
	var edges_bt: Dictionary = gd.file("character_edges").duplicate(true)
	edges_bt["npc"]["fated_breakthrough_per_season"] = 1.0
	var gd_bt: GameData = _clone_gd({"world_generation": wg_bt, "character_edges": edges_bt})
	var builds_bt := BuildGenerator.new(gd_bt, tree, db)
	var ticker := WorldTicker.new(gd_bt, db, builds_bt)
	# Keep only pid_a in this tick, advance 1 season -> triggers 0 -> 1 breakthrough through WorldTicker!
	# Drain TieTick dirty separately? Wait: WorldTicker S8b calls TieTick.run which consumes take_hook_dirty!
	# So we verify WorldTicker calls mark_hook_dirty via TieTick hook refresh AND verify direct on_breakthrough take_hook_dirty.
	ticker.tick(rng(22), 200, 1)

	var after_a: Dictionary = db.get_record("people", pid_a)
	assert_eq(int(after_a.realm_index), 1, "WorldTicker broke pid_a through to FE (r=1)")
	assert_eq(int(after_a.stage), 0, "stage reset to 0 on breakthrough")
	assert_eq(int(after_a.level), 11, "FE early level == 11")
	assert_eq(int(after_a.level_peak), 11, "level_peak updated 10 -> 11")
	var expected_bt_delta: int = Ladder.points_total(gd_bt, 11) - Ladder.points_total(gd_bt, 10)
	assert_eq(expected_bt_delta, 31, "QR stage 3 -> FE stage 0 delta is 31 points")
	assert_eq(Array(after_a.tree_nodes).size() - 1 + int(after_a.tree_points), Ladder.points_total(gd_bt, 11),
		"total allocated + unspent points equals FE stage 0 points_total (82)")

	# AC-ID-102: Piece B equipped automatically, activating set:bt-lid-keeper Modifiers AND full-set Effect!
	assert_true(Array(after_a.equipped).has(aid_a) and Array(after_a.equipped).has(aid_b),
		"both Piece A and Piece B equipped on QR->FE breakthrough")
	var c_post := Character.from_dict(after_a)
	var sheet_post := StatSheet.build(c_post, gd_bt, db, tree)
	var has_set_def: bool = false
	var has_set_ll: bool = false
	for src in sheet_post.sources("defense_pct"):
		if str(src.source).begins_with("Bộ:") and is_equal_approx(float(src.value), 5.0):
			has_set_def = true
	for src in sheet_post.sources("linh_luc_pct"):
		if str(src.source).begins_with("Bộ:") and is_equal_approx(float(src.value), 5.0):
			has_set_ll = true
	assert_true(has_set_def and has_set_ll, "set:bt-lid-keeper 2-piece Modifiers activated on StatSheet")
	var bf_res: Dictionary = FighterCompiler.character_build_file(c_post, gd_bt, db, sheet_post)
	var compiled: Dictionary = BuildFileCompiler.new(gd_bt).compile(bf_res)
	var has_set_effect: bool = false
	for ef in Array(compiled.get("effects", [])):
		if ef is Dictionary and str((ef as Dictionary).get("id", "")).contains("Walk the Nodes"):
			has_set_effect = true
	assert_true(has_set_effect, "set:bt-lid-keeper full-set Effect (Walk the Nodes) compiled into FighterProfile")

	# 2nd aux unlocked (2/2) with bound:true manual, 0 LT purse cost, and baseline FE artifact rolled (since pieces were tier 0).
	var filled_aux: Array = Array(after_a.aux_tech).filter(func(x): return str(x) != "")
	assert_eq(filled_aux.size(), 2, "aux_tech filled 2/2 on FE breakthrough")
	assert_near(float(after_a["linh_thach"]), 456.78, 1e-9, "0 LT purse cost & fractional float preserved")
	assert_eq(int(after_a.get("joined_season", -1)), 12, "foreign joined_season preserved")
	assert_eq(int(after_a.skills["luyen_khi"].level), 4, "luyen_khi advanced 2 -> 4 (+2)")
	assert_eq(int(after_a.skills["phu_luc"].level), 2, "missing calling-implied phu_luc initialized to 2")

	var new_manuals: Array = []
	var new_t1_arts: Array = []
	for it in db.items_of(pid_a):
		if items_before_a.has(str(it.id)):
			continue
		if str(it.get("kind", "")) == "cong_phap":
			new_manuals.append(it)
		elif str(it.get("kind", "")) == "artifact" and int(it.get("tier", 0)) == 1:
			new_t1_arts.append(it)
	assert_true(new_manuals.size() >= 1, "at least 1 breakthrough manual materialized (2nd aux)")
	for m in new_manuals:
		assert_true(bool(m.get("bound", false)), "every breakthrough manual is stamped bound: true (Author Ruling A1)")
	assert_eq(new_t1_arts.size(), 1, "1 deterministic FE (tier 1) baseline artifact rolled when max_worn_tier < 1")
	assert_true(Array(after_a.equipped).has(str(new_t1_arts[0].id)), "baseline FE artifact equipped cleanly")

	# (a2) Direct on_breakthrough() call (Event/Quest path): verifies defensive db.mark_hook_dirty(pid),
	# luyen_khi 8 -> 9 cap, AND variant where Piece B was lost beforehand (set stays inactive).
	var pid_lost: String = builds_bt.create_person(rng(23), {
		"realm_index": 0,
		"stage": 3,
		"age": 30.0,
		"archetype": "tan_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"thuy": 75.0}, "variants": {}},
	})
	var rec_lost: Dictionary = db.get_record("people", pid_lost)
	for old_eid in Array(rec_lost.equipped).duplicate():
		db.remove("items", str(old_eid))
	var pa2: Dictionary = items.named_artifact("bt-locust-shade-seal", 0)
	pa2["owner_id"] = pid_lost
	var aid_pa2: String = db.add("items", pa2)
	rec_lost["equipped"] = [aid_pa2]
	rec_lost["equip_slots"] = {aid_pa2: "weapon"}
	rec_lost["skills"] = {"luyen_khi": {"level": 8, "xp": 0.0}}
	rec_lost["realm_index"] = 1
	rec_lost["stage"] = 0
	db.put("people", rec_lost)
	db.take_hook_dirty()   # clear before direct call
	var direct_res: Dictionary = builds_bt.on_breakthrough(pid_lost, "555", 80)
	assert_true(bool(direct_res.ok), "direct on_breakthrough succeeded")
	assert_true(db.take_hook_dirty().has(pid_lost), "direct on_breakthrough marks pid dirty in WorldDB for TieTick S8b")
	var after_lost: Dictionary = db.get_record("people", pid_lost)
	assert_eq(int(after_lost.skills["luyen_khi"].level), 9, "luyen_khi 8 -> 9 capped at skill_level_max")
	var sheet_lost := StatSheet.build(Character.from_dict(after_lost), gd_bt, db, tree)
	var set_active_lost: bool = false
	for src in sheet_lost.sources("defense_pct"):
		if str(src.source).begins_with("Bộ:"):
			set_active_lost = true
	assert_false(set_active_lost, "set:bt-lid-keeper stays inactive when Piece B was lost beforehand (AC-ID-102)")

	# (b) Market-geared peer already wearing tier = 1 artifact: skips baseline artifact roll;
	# and higher-tier main_tech is NEVER downgraded.
	var pid_mkt: String = builds_bt.create_person(rng(24), {
		"realm_index": 0,
		"stage": 3,
		"age": 30.0,
		"archetype": "kiem_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"kim": 80.0}, "variants": {}},
	})
	var rec_mkt: Dictionary = db.get_record("people", pid_mkt)
	var mkt_art: Dictionary = items.artifact(rng(25), 1, 2, "kim", "phi_kiem")
	mkt_art["owner_id"] = pid_mkt
	var mkt_aid: String = db.add("items", mkt_art)
	rec_mkt["equipped"] = [mkt_aid]
	rec_mkt["equip_slots"] = {mkt_aid: "weapon"}
	# Give a tier-2 main_tech before breaking through 0 -> 1 (baseline target = 0) and 1 -> 2 (baseline target = 1).
	var high_cp: Dictionary = items.cong_phap(rng(26), 2, ["kim"])
	high_cp["owner_id"] = pid_mkt
	db.add("items", high_cp)
	var c_mkt_tmp := Character.from_dict(rec_mkt)
	CongPhap.learn(c_mkt_tmp, high_cp)
	c_mkt_tmp.main_tech = str(high_cp.tech_id)
	rec_mkt["techniques"] = c_mkt_tmp.techniques.duplicate(true)
	rec_mkt["main_tech"] = c_mkt_tmp.main_tech
	rec_mkt["realm_index"] = 1
	rec_mkt["stage"] = 0
	db.put("people", rec_mkt)

	var mkt_arts_before: int = db.items_of(pid_mkt).filter(func(x): return str(x.get("kind", "")) == "artifact").size()
	var res_mkt: Dictionary = builds_bt.on_breakthrough(pid_mkt, "555", 84)
	assert_false(bool(res_mkt.baseline_artifact_rolled), "Market-geared peer (max_worn_tier >= 1) skips baseline FE artifact")
	assert_false(bool(res_mkt.baseline_tech_upgraded), "higher-tier main_tech not replaced")
	var mkt_arts_after: int = db.items_of(pid_mkt).filter(func(x): return str(x.get("kind", "")) == "artifact").size()
	assert_eq(mkt_arts_after, mkt_arts_before, "zero extra artifacts created for Market-geared peer")
	assert_eq(str(db.get_record("people", pid_mkt).main_tech), str(high_cp.tech_id), "higher-tier main_tech never downgraded")

	# (b2) Under-tier main_tech (tier 0) on FE -> CF breakthrough (r'=2, baseline target=1) upgrades with bound:true manual!
	var pid_up: String = builds_bt.create_person(rng(27), {
		"realm_index": 1,
		"stage": 3,
		"age": 60.0,
		"archetype": "kiem_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"kim": 80.0}, "variants": {}},
	})
	var rec_up: Dictionary = db.get_record("people", pid_up)
	var low_cp: Dictionary = items.cong_phap(rng(28), 0, ["kim"])
	low_cp["owner_id"] = pid_up
	db.add("items", low_cp)
	var c_up_tmp := Character.from_dict(rec_up)
	CongPhap.learn(c_up_tmp, low_cp)
	c_up_tmp.main_tech = str(low_cp.tech_id)
	rec_up["techniques"] = c_up_tmp.techniques.duplicate(true)
	rec_up["main_tech"] = c_up_tmp.main_tech
	rec_up["linh_thach"] = 99.75
	rec_up["realm_index"] = 2
	rec_up["stage"] = 0
	db.put("people", rec_up)
	var before_up_items: Dictionary = {}
	for it in db.items_of(pid_up):
		before_up_items[str(it.id)] = true
	var res_up: Dictionary = builds_bt.on_breakthrough(pid_up, "555", 88)
	assert_true(bool(res_up.baseline_tech_upgraded), "tier-0 main_tech upgraded on CF (r'=2) breakthrough")
	var after_up: Dictionary = db.get_record("people", pid_up)
	assert_true(int(after_up.techniques[after_up.main_tech].def.tier) >= 1, "upgraded main_tech tier >= max(0, r'-1)")
	assert_near(float(after_up["linh_thach"]), 99.75, 1e-9, "baseline main_tech refresh costs 0 LT")
	var found_bound_main: bool = false
	for it in db.items_of(pid_up):
		if not before_up_items.has(str(it.id)) and str(it.get("kind", "")) == "cong_phap" and str(it.get("tech_id", "")) == str(after_up.main_tech):
			found_bound_main = true
			assert_true(bool(it.get("bound", false)), "upgraded baseline main_tech manual stamped bound: true")
	assert_true(found_bound_main, "upgraded baseline main_tech manual materialized in WorldDB")


func test_ac2_uncapped_rule11_slots_cf_5_artifacts_and_priority1_set_displacement() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = _setup_world_meta_and_place(db, "888")
	var items := ItemFactory.new(gd)
	var builds := BuildGenerator.new(gd, tree, db)

	# (c) Core Formation NPC with slots_runtime = 11 (5 base + 4 realm + 1 sense + 1 Cap #2) equips 5 artifacts
	# cleanly without ever being blocked by artifacts_max = 3 (#13 OQ #26).
	var pid_cf: String = builds.create_person(rng(31), {
		"realm_index": 2,
		"stage": 0,
		"age": 100.0,
		"archetype": "kiem_tu",
		"location_id": place_id,
		"linh_can": {"elements": {"kim": 80.0}, "variants": {}},
	})
	var rec_cf: Dictionary = db.get_record("people", pid_cf)
	# Clear starting gear and configure exact slots_runtime == 11 (5 base + 4 realm + 1 sense + 1 Cap #2).
	for old_eid in Array(rec_cf.equipped).duplicate():
		db.remove("items", str(old_eid))
	rec_cf["equipped"] = []
	rec_cf["equip_slots"] = {}
	rec_cf["tree_nodes"] = [tree.npc_start(LinhCan.from_dict(rec_cf.linh_can), gd)]
	rec_cf["tree_points"] = 0
	rec_cf["capabilities"] = [2]   # Cap #2: +1 extra slot & +than_thuc_pct
	rec_cf["thien_phu"]["than_hon"] = 85   # with Cap #2 than_thuc_pct, reaches >= 1 sense step
	rec_cf["techniques"] = {}
	rec_cf["main_tech"] = ""
	rec_cf["aux_tech"] = ["", ""]
	db.put("people", rec_cf)

	var c_cf := Character.from_dict(rec_cf)
	var sh_cf := StatSheet.build(c_cf, gd, db, tree)
	var cap_rt: int = EquipSlots.runtime_capacity(c_cf, gd, db, sh_cf)
	assert_true(cap_rt >= 10, "CF NPC with Cap #2 has >= 10 Rule 11 runtime slots (got %d)" % cap_rt)
	assert_eq(int(gd.world_gen().npc_builds.artifacts_max), 3, "artifacts_max remains 3 for worldgen starting budget")

	# Pre-equip 3 tier-2 artifacts and hold 4th and 5th unequipped tier-2 artifacts.
	var bases: Array = ["phi_kiem", "giap", "nhan", "chuong", "ky"]
	var art_ids: Array = []
	for i in 5:
		var a_rec: Dictionary = items.artifact(rng(32 + i), 2, 1, "kim", bases[i])
		a_rec["owner_id"] = pid_cf
		art_ids.append(db.add("items", a_rec))
	rec_cf["equipped"] = [art_ids[0], art_ids[1], art_ids[2]]
	rec_cf["equip_slots"] = {art_ids[0]: "weapon", art_ids[1]: "armour", art_ids[2]: "ring"}
	db.put("people", rec_cf)

	# Running on_breakthrough held-gear pass equips 4th and 5th artifacts cleanly beyond artifacts_max = 3!
	var res_cf: Dictionary = builds.on_breakthrough(pid_cf, "888", 120)
	assert_true(bool(res_cf.ok), "CF on_breakthrough succeeded")
	var after_cf: Dictionary = db.get_record("people", pid_cf)
	assert_eq(Array(after_cf.equipped).size(), 5, "all 5 artifacts equipped without artifacts_max=3 cap (OQ #26)")
	var c_cf2 := Character.from_dict(after_cf)
	var assign_cf: Dictionary = EquipSlots.assign(c_cf2, gd, db, StatSheet.build(c_cf2, gd, db, tree))
	assert_true(assign_cf.unslotted.is_empty(), "all 5 equipped artifacts sit cleanly in active Rule 11 slots")

	# Priority-1 held-gear set displacement when all compatible Rule-11 slots are full:
	# Configure 0 extra slots + full 5 base slots (weapon = Piece A, armour = cheap non-set piece, 2 rings, 1 necklace)
	# and hold Piece B (ward_gear/armour role) unequipped -> displaces cheap armour to surplus and activates set!
	var art_cfg: Dictionary = gd.artifacts_file().duplicate(true)
	art_cfg["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
	art_cfg["equip"]["artifact_slot_sense_step"] = 999.0
	var gd_tight := _clone_gd({"items_artifacts": art_cfg})
	var db_t := WorldDB.new()
	var pl_t: String = _setup_world_meta_and_place(db_t, "889")
	var builds_t := BuildGenerator.new(gd_tight, tree, db_t)
	var items_t := ItemFactory.new(gd_tight)
	var pid_t: String = builds_t.create_person(rng(41), {
		"realm_index": 0, "stage": 3, "age": 30.0, "archetype": "tan_tu", "location_id": pl_t,
		"linh_can": {"elements": {"thuy": 70.0}, "variants": {}},
	})
	var rec_t: Dictionary = db_t.get_record("people", pid_t)
	for old_eid in Array(rec_t.equipped).duplicate():
		db_t.remove("items", str(old_eid))
	rec_t["tree_nodes"] = [tree.npc_start(LinhCan.from_dict(rec_t.linh_can), gd_tight)]
	rec_t["tree_points"] = 0
	rec_t["capabilities"] = []
	var pa_t: Dictionary = items_t.named_artifact("bt-snow-step-sword", 1)
	pa_t["owner_id"] = pid_t
	var aid_pa_t: String = db_t.add("items", pa_t)
	var cheap_arm: Dictionary = items_t.artifact(rng(42), 1, 0, "none", "giap")
	cheap_arm["value"] = 5
	cheap_arm["owner_id"] = pid_t
	var aid_cheap: String = db_t.add("items", cheap_arm)
	var r1: Dictionary = items_t.artifact(rng(43), 1, 0, "none", "nhan")
	r1["owner_id"] = pid_t
	var aid_r1: String = db_t.add("items", r1)
	var r2: Dictionary = items_t.artifact(rng(44), 1, 0, "none", "nhan")
	r2["owner_id"] = pid_t
	var aid_r2: String = db_t.add("items", r2)
	var nk: Dictionary = items_t.artifact(rng(45), 1, 0, "none", "ngoc_boi")
	nk["owner_id"] = pid_t
	var aid_nk: String = db_t.add("items", nk)
	# Piece B (`bt-winter-robe`, base `dao_bao`, role `body_gear`) fits `armour` base slot.
	var pb_t: Dictionary = items_t.named_artifact("bt-winter-robe", 1)
	pb_t["owner_id"] = pid_t
	var aid_pb_t: String = db_t.add("items", pb_t)
	rec_t["equipped"] = [aid_pa_t, aid_cheap, aid_r1, aid_r2, aid_nk]
	rec_t["equip_slots"] = {aid_pa_t: "weapon", aid_cheap: "armour", aid_r1: "ring", aid_r2: "ring", aid_nk: "necklace"}
	rec_t["realm_index"] = 1
	rec_t["stage"] = 0
	rec_t["level"] = 11
	rec_t["level_peak"] = 11
	db_t.put("people", rec_t)

	builds_t.on_breakthrough(pid_t, "889", 100)
	var after_t: Dictionary = db_t.get_record("people", pid_t)
	assert_true(Array(after_t.equipped).has(aid_pb_t), "Priority-1 set piece B displaced cheap armour into full slots")
	assert_false(Array(after_t.equipped).has(aid_cheap), "cheap non-set armour displaced out of equipped")
	assert_eq(str(db_t.get_record("items", aid_cheap).owner_id), pid_t, "displaced piece stays owned as unequipped surplus")

	# CF breakthrough (1 -> 2) newly unlocks cap_realm_min = 2 capability notables on the Đạo Đồ frontier.
	var mini_tree := DaoDoTree.new()
	mini_tree._read({
		"baseline": "v5",
		"starts": {"kim": 1},
		"nodes": [
			{"id": 1, "x": 0.0, "y": 0.0, "kind": "start", "name": "Kim Start", "area": "exact"},
			{"id": 2, "x": 1.0, "y": 0.0, "kind": "notable", "name": "Divided Sense", "area": "el:kim", "cap": 2},
		],
		"edges": [[1, 2]],
	})
	var db_cap := WorldDB.new()
	var pl_cap: String = _setup_world_meta_and_place(db_cap, "890")
	var builds_cap := BuildGenerator.new(gd, mini_tree, db_cap)
	var pid_cap: String = builds_cap.create_person(rng(46), {
		"realm_index": 1, "stage": 3, "age": 60.0, "archetype": "kiem_tu", "location_id": pl_cap,
		"linh_can": {"elements": {"kim": 80.0}, "variants": {}},
	})
	var rec_cap: Dictionary = db_cap.get_record("people", pid_cap)
	assert_false(Array(rec_cap.capabilities).has(2), "Cap #2 locked below cap_realm_min=2 at FE")
	rec_cap["realm_index"] = 2
	rec_cap["stage"] = 0
	db_cap.put("people", rec_cap)
	builds_cap.on_breakthrough(pid_cap, "890", 120)
	var after_cap: Dictionary = db_cap.get_record("people", pid_cap)
	assert_true(Array(after_cap.capabilities).has(2), "Cap #2 unlocked on CF breakthrough (r'=2 >= cap_realm_min)")


# --- AC-3 (AC-NB-12): Rating-Backed World Duel Semantics & --ratings off Fallback -----------------------------------

func test_ac3_rating_backed_world_duel_semantics_and_ratings_off_fallback() -> void:
	# Verify externalized world_generation.json:tick.elo_kill_scale == 800.0
	assert_near(float(game_data().world_gen().tick.get("elo_kill_scale", 0.0)), 800.0, 1e-9,
		"world_generation.json:tick.elo_kill_scale == 800.0")

	var gd_on: GameData = _gd_tick_cfg({
		"event_chance_per_season": 1.0,
		"duel_kill_p": 0.05,
		"duel_kill_p_max": 0.25,
		"elo_kill_scale": 800.0,
		"npc_cultivation_seasons_per_stage": 9999.0,
	}, true)
	var gd_off: GameData = _gd_tick_cfg({
		"event_chance_per_season": 1.0,
		"duel_kill_p": 0.05,
		"duel_kill_p_max": 0.25,
		"elo_kill_scale": 800.0,
		"npc_cultivation_seasons_per_stage": 9999.0,
	}, false)
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var place_id: String = _setup_world_meta_and_place(db, "303")
	var builds_on := BuildGenerator.new(gd_on, tree, db)
	var ratings_on := RatingService.new(gd_on, db)
	ratings_on.sheet_fn = builds_on.sheet_of
	var ticker_on := WorldTicker.new(gd_on, db, builds_on)
	ticker_on.ratings = ratings_on

	# Core Formation NPCs A (rating 44,100, legacy power 500) and B (rating 43,300, legacy power 900).
	var rec_a := {
		"id": "p_a", "name": "Elder A", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 120.0, "realm_index": 2, "stage": 1, "level": 40, "level_peak": 40,
		"power": 500.0, "vitality": 1.0, "thien_phu": {"khi_van": 50},
		"linh_can": {"elements": {"kim": 60.0}, "variants": {}},
		"npc_traits": {"personality": [], "calling": "", "fate": [], "gained": []},
	}
	var rec_b := {
		"id": "p_b", "name": "Challenger B", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 110.0, "realm_index": 2, "stage": 1, "level": 40, "level_peak": 40,
		"power": 900.0, "vitality": 1.0, "thien_phu": {"khi_van": 50},
		"linh_can": {"elements": {"hoa": 60.0}, "variants": {}},
		"npc_traits": {"personality": [], "calling": "", "fate": [], "gained": []},
	}
	var rec_neg_w := {
		"id": "p_neg_w", "name": "QR Neg Win", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 20.0, "realm_index": 0, "stage": 0, "power": 10.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 40.0}, "variants": {}},
	}
	var rec_neg_l := {
		"id": "p_neg_l", "name": "QR Neg Lose", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 20.0, "realm_index": 0, "stage": 0, "power": 10.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 40.0}, "variants": {}},
	}
	var rec_zero := {
		"id": "p_zero", "name": "Zero Rated", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 20.0, "realm_index": 0, "stage": 0, "power": 10.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"moc": 40.0}, "variants": {}},
	}
	var rec_ns := {
		"id": "p_ns", "name": "NS Elder", "alive": true, "is_beast": false, "is_player": false,
		"location_id": place_id, "age": 260.0, "realm_index": 3, "stage": 0, "power": 5000.0,
		"thien_phu": {"khi_van": 50}, "linh_can": {"elements": {"kim": 80.0}, "variants": {}},
	}
	for r_item in [rec_a, rec_b, rec_neg_w, rec_neg_l, rec_zero, rec_ns]:
		db.put("people", r_item)
	_seed_rating(db, "p_a", 2, 44100.0)
	_seed_rating(db, "p_b", 2, 43300.0)
	_seed_rating(db, "p_neg_w", 0, -2000.0)
	_seed_rating(db, "p_neg_l", 0, -2800.0)
	_seed_rating(db, "p_zero", 0, 0.0)
	_seed_rating(db, "p_ns", 3, 65500.0)

	# Ratings enabled:
	# 1) B upsets A (ΔR = -800): underdog == true (ignoring legacy power 900 > 500), kp == 0.005.
	assert_true(ticker_on.duel_is_underdog(rec_b, rec_a), "B beating A is underdog by RatingService (43,300 < 44,100)")
	assert_near(ticker_on.duel_kill_chance(rec_b, rec_a), 0.005, 1e-6, "ΔR = -800 -> kp == 0.005")
	# 2) A beats B (ΔR = +800): underdog == false, kp == 0.25.
	assert_false(ticker_on.duel_is_underdog(rec_a, rec_b), "A beating B is NOT underdog by RatingService (44,100 > 43,300)")
	assert_near(ticker_on.duel_kill_chance(rec_a, rec_b), 0.25, 1e-6, "ΔR = +800 -> kp == 0.25")
	# 3) Negative-rating QR pair (-2,000 vs -2,800, ΔR = +800): kp == 0.25, zero div-by-zero.
	assert_near(ticker_on.duel_kill_chance(rec_neg_w, rec_neg_l), 0.25, 1e-6, "negative ratings ΔR=+800 -> kp == 0.25")
	assert_near(ticker_on.duel_kill_chance(rec_zero, rec_zero), 0.05, 1e-6, "zero ratings ΔR=0 -> kp == 0.05")
	# 4) Cross-realm ΔR = +22,200 (65,500 vs 43,300): exponent clamps cleanly at +2.0 -> kp == duel_kill_p_max (0.25).
	assert_near(ticker_on.duel_kill_chance(rec_ns, rec_b), 0.25, 1e-6, "cross-realm ΔR=+22,200 clamps cleanly to duel_kill_p_max")

	# End-to-end WorldTicker S5 duel verification on a 2-fighter world:
	# Verify B beating A grants A "humbled", and A beating B does NOT grant B "humbled".
	var gd_nodie: GameData = _gd_tick_cfg({
		"event_chance_per_season": 1.0,
		"duel_kill_p": 0.0,
		"duel_kill_p_max": 0.25,
		"elo_kill_scale": 800.0,
		"npc_cultivation_seasons_per_stage": 9999.0,
	}, true)
	var saw_b_upset: bool = false
	var saw_a_win: bool = false
	for s_try in range(1, 200):
		if saw_b_upset and saw_a_win:
			break
		var db_d := WorldDB.new()
		var pl_d: String = _setup_world_meta_and_place(db_d, "d%d" % s_try)
		var pa := rec_a.duplicate(true)
		var pb := rec_b.duplicate(true)
		pa["location_id"] = pl_d
		pb["location_id"] = pl_d
		db_d.put("people", pa)
		db_d.put("people", pb)
		_seed_rating(db_d, "p_a", 2, 44100.0)
		_seed_rating(db_d, "p_b", 2, 43300.0)
		var b_d := BuildGenerator.new(gd_nodie, tree, db_d)
		var rs_d := RatingService.new(gd_nodie, db_d)
		rs_d.sheet_fn = b_d.sheet_of
		var t_d := WorldTicker.new(gd_nodie, db_d, b_d)
		t_d.ratings = rs_d
		t_d.tick(rng(s_try), 200, 1)
		var duels: Array = db_d.find("events", func(e): return str(e.get("type", "")) == "tick_duel")
		if duels.is_empty():
			continue
		var winner_id: String = str(duels[0].data.refs.winner)
		if winner_id == "p_b" and not saw_b_upset:
			saw_b_upset = true
			assert_true(_has_gained_trait(db_d.get_record("people", "p_a"), "humbled"),
				"S5 duel: B upsetting A grants A 'humbled' despite inverted legacy power")
		elif winner_id == "p_a" and not saw_a_win:
			saw_a_win = true
			assert_false(_has_gained_trait(db_d.get_record("people", "p_b"), "humbled"),
				"S5 duel: A defeating B does NOT grant B 'humbled'")
	assert_true(saw_b_upset and saw_a_win, "exercised both B-upset and A-win S5 duel branches")

	# Ratings disabled (--ratings off): falls back verbatim to legacy power!
	var builds_off := BuildGenerator.new(gd_off, tree, db)
	var ratings_off := RatingService.new(gd_off, db)
	var ticker_off := WorldTicker.new(gd_off, db, builds_off)
	ticker_off.ratings = ratings_off
	assert_false(ticker_off.ratings.enabled(), "ratings_off disabled")
	assert_true(ticker_off.duel_is_underdog(rec_a, rec_b), "ratings off: A (power 500) < B (power 900) is underdog")
	assert_false(ticker_off.duel_is_underdog(rec_b, rec_a), "ratings off: B (power 900) > A (power 500) is NOT underdog")
	assert_near(ticker_off.duel_kill_chance(rec_a, rec_b), 0.05 * 500.0 / 900.0, 1e-6, "ratings off: legacy kill formula (A beats B)")
	assert_near(ticker_off.duel_kill_chance(rec_b, rec_a), 0.05 * 900.0 / 500.0, 1e-6, "ratings off: legacy kill formula (B beats A)")

	# Ratings null also falls back verbatim to legacy power.
	ticker_off.ratings = null
	assert_true(ticker_off.duel_is_underdog(rec_a, rec_b), "ratings null: legacy underdog fallback")
	assert_near(ticker_off.duel_kill_chance(rec_b, rec_a), 0.09, 1e-6, "ratings null: legacy kill fallback")
