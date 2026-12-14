extends DaoTestSuite
## Integration tests for Story m2-nb-004 (Phase B3 — AC-1 / AC-NB-19, AC-2 / AC-NB-19, AC-3 / AC-NB-20):
## - AC-1: Unified BuildGenerator.try_equip_acquired(pid, item_id, eval_ctx), Market g_eval > 0 && fit_raw >= 0 gate,
##         lowest-V_appraised unprotected displacement, non-Natal protected upgrade exception, never auto-breaking
##         active Natal bond for non-unique rolled piece, WorldBuilder._step_named_items Priority-1 Natal re-selection
##         preserving initial tenure, sync_natal_pause on base-slot artifact_slots removal, float linh_thach preservation.
## - AC-2: #30 Rule 9 trade/barter/consignment ban on c.equipped AND c.talisman_pouch (remaining lootable via
##         db.items_on_death), plus #20 Rule 18 shelf_protected par manual ban across all NPC paths.
## - AC-3: Author Ruling A1 Option A standalone c.is_beast compilation in FighterCompiler.character_build_file(),
##         canonical tags (never beast_tags), strictly existing BuildFileCompiler.KEYS (0 new keys), exact ngoc_dieu
##         numbers, injured 0.70 hook scaling, power_mult floor & realm clamp, all 21 authored beasts compiled cleanly
##         with 0 errors and < 50 ms headless FightBackend run.

const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")

static var _gd_zero_cult: GameData = null


func _cloned_gd(patch_fn: Callable = Callable()) -> GameData:
	var base := game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func _zero_cult_gd() -> GameData:
	if _gd_zero_cult == null:
		_gd_zero_cult = _cloned_gd(func(files: Dictionary) -> void:
			var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
			wg["people"]["world_cultivators"] = 0
			wg["people"]["world_cultivators_min"] = 0
			files["world_generation"] = wg
		)
	return _gd_zero_cult


func _make_npc(db: WorldDB, gd: GameData, label: String, realm: int = 2, age: float = 240.0, lt: float = 456.78) -> Dictionary:
	var c := TestFixtures.character({"kim": 75.0}, 60, realm, 0)
	c.is_player = false
	c.is_beast = false
	c.alive = true
	c.name = "Thử NPC %s" % label
	c.age = age
	var pid: String = db.add("people", {"alive": true, "is_beast": false, "is_player": false})
	c.id = pid
	var rec: Dictionary = c.to_dict()
	rec["linh_thach"] = lt
	rec["attitude"] = 45
	db.put("people", rec)
	return db.get_record("people", pid)


func _add_artifact(
	db: WorldDB,
	gd: GameData,
	owner_id: String,
	base_id: String,
	tier: int,
	grade: int,
	is_unique: bool = false,
	named_id: String = "",
	extra_affixes: Array = []
) -> String:
	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("nb004_art:%s:%s:%d:%d:%s:%d" % [owner_id, base_id, tier, grade, named_id, db.count("items")])
	var art: Dictionary = items.artifact(rng, tier, grade, "kim", base_id)
	art["owner_id"] = owner_id
	if is_unique:
		art["unique"] = true
	if named_id != "":
		art["named"] = named_id
	if not extra_affixes.is_empty():
		var aff: Array = Array(art.get("affixes", [])).duplicate(true)
		aff.append_array(extra_affixes)
		art["affixes"] = aff
	return db.add("items", art)


# ================================================================================================
# AC-1: Unified BuildGenerator.try_equip_acquired, Protected-Piece Displacement, & single_artifact
# ================================================================================================

func test_ac1_try_equip_acquired_market_gate_protected_displacement_and_single_artifact() -> void:
	# Configure exact slots: extra_slots_by_realm[2] == 1, sense_step == 999 -> 1 extra slot at CF.
	# Inject a non-unique 2-piece test set ("test-2pc": robe + ring) to isolate set protection from unique.
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 1, 1, 1]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
		var sets_f: Dictionary = (files["items_sets"] as Dictionary).duplicate(true)
		var sets_arr: Array = Array(sets_f.get("sets", [])).duplicate(true)
		sets_arr.append({
			"id": "test-2pc",
			"name": "Test Two-Piece Set",
			"pieces": ["test-set-robe", "test-set-ring"],
			"bonuses": [{"pieces": 2, "modifiers": [{"key": "defense_pct", "value": 10.0, "scope": []}]}],
		})
		sets_f["sets"] = sets_arr
		files["items_sets"] = sets_f
	)
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var tree := TestFixtures.tree()
	var builds := BuildGenerator.new(gd, tree, db)

	var npc: Dictionary = _make_npc(db, gd, "swap_a", 2, 240.0, 456.78)
	var pid: String = str(npc.id)
	var natal_wep: String = _add_artifact(db, gd, pid, "phi_kiem", 2, 3, true, "test-natal-unique-sword")
	var set_robe: String = _add_artifact(db, gd, pid, "dao_bao", 1, 2, false, "test-set-robe")
	var set_ring: String = _add_artifact(db, gd, pid, "nhan", 1, 2, false, "test-set-ring")
	var rolled_armour: String = _add_artifact(db, gd, pid, "giap", 1, 1, false)
	npc["equipped"] = [natal_wep, set_robe, set_ring, rolled_armour]
	npc["equip_slots"] = {
		natal_wep: "weapon",
		set_robe: "armour",
		set_ring: "ring",
		rolled_armour: EquipSlots.EXTRA,
	}
	npc["natal_item_id"] = natal_wep
	npc["natal_base_seasons"] = 320
	npc["natal_anchor_season"] = 4800
	npc["natal_paused"] = false
	db.put("people", npc)

	# (a) Incoming Tier-2 armour (g_eval = +0.25, fit_raw = +0.40) -> displaces unprotected rolled_armour to surplus!
	var inc_t2_armour: String = _add_artifact(db, gd, pid, "giap", 2, 2, false)
	var res_a: Dictionary = builds.try_equip_acquired(pid, inc_t2_armour, {
		"source": "market", "g_eval": 0.25, "fit_raw": 0.40, "now_season": 4800,
	})
	assert_true(bool(res_a.ok) and bool(res_a.equipped), "AC-1(a): Tier-2 armour equips cleanly")
	assert_eq(str(res_a.displaced_id), rolled_armour, "AC-1(a): displaces unprotected rolled Tier-1 armour")
	var npc_a: Dictionary = db.get_record("people", pid)
	assert_true(Array(npc_a.equipped).has(inc_t2_armour), "AC-1(a): incoming Tier-2 armour is equipped")
	assert_true(Array(npc_a.equipped).has(natal_wep), "AC-1(a): Natal unique weapon remains equipped")
	assert_true(Array(npc_a.equipped).has(set_robe) and Array(npc_a.equipped).has(set_ring), "AC-1(a): active 2-piece set remains intact")
	assert_false(Array(npc_a.equipped).has(rolled_armour), "AC-1(a): displaced armour removed from equipped")
	assert_eq(str(db.get_record("items", rolled_armour).get("owner_id", "")), pid, "AC-1(a): displaced armour stays in unequipped surplus")
	assert_near(float(npc_a.get("linh_thach", 0.0)), 456.78, 1e-6, "AC-1(a): float linh_thach preserved verbatim")

	# (b) Off-element / gate-failing items (g_eval = -0.10, fit_raw = -0.20, boundary g_eval == 0.0) stay in surplus!
	var off_wep: String = _add_artifact(db, gd, pid, "phi_kiem", 2, 2, false)
	for bad_ctx in [
		{"source": "market", "g_eval": -0.10, "fit_raw": 0.40},
		{"source": "market", "g_eval": 0.25, "fit_raw": -0.20},
		{"source": "market", "g_eval": 0.0, "fit_raw": 0.40},
		{"g_eval": 0.0, "fit_raw": 0.50},
	]:
		var res_b: Dictionary = builds.try_equip_acquired(pid, off_wep, bad_ctx)
		assert_false(bool(res_b.equipped), "AC-1(b): gate-failing item stays in surplus (%s)" % str(bad_ctx))
		assert_eq(str(res_b.reason), "market_gate_failed", "AC-1(b): reason == market_gate_failed")
	assert_false(Array(db.get_record("people", pid).equipped).has(off_wep), "AC-1(b): off-build weapon not equipped")
	assert_eq(str(db.get_record("items", off_wep).get("owner_id", "")), pid, "AC-1(b): off-build weapon kept in surplus")

	# (c) Zero extra slots: ONLY non-Natal Tier-1 set_robe occupies "armour" -> same-tier non-unique refused;
	#     strictly higher tier (tier = 2) OR unique armour displaces the non-Natal set piece cleanly!
	var gd_zero_ex := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
		var sets_f: Dictionary = (files["items_sets"] as Dictionary).duplicate(true)
		var sets_arr: Array = Array(sets_f.get("sets", [])).duplicate(true)
		sets_arr.append({
			"id": "test-2pc",
			"name": "Test Two-Piece Set",
			"pieces": ["test-set-robe", "test-set-ring"],
			"bonuses": [{"pieces": 2, "modifiers": [{"key": "defense_pct", "value": 10.0, "scope": []}]}],
		})
		sets_f["sets"] = sets_arr
		files["items_sets"] = sets_f
	)
	var builds_z := BuildGenerator.new(gd_zero_ex, tree, db)
	var npc_c: Dictionary = _make_npc(db, gd_zero_ex, "swap_c", 3, 280.0, 222.50)
	var pid_c: String = str(npc_c.id)
	var nat_rolled_wep: String = _add_artifact(db, gd_zero_ex, pid_c, "phi_kiem", 2, 2, false)
	var set_robe_c: String = _add_artifact(db, gd_zero_ex, pid_c, "dao_bao", 1, 2, false, "test-set-robe")
	var set_ring_c: String = _add_artifact(db, gd_zero_ex, pid_c, "nhan", 1, 2, false, "test-set-ring")
	npc_c["equipped"] = [nat_rolled_wep, set_robe_c, set_ring_c]
	npc_c["equip_slots"] = {nat_rolled_wep: "weapon", set_robe_c: "armour", set_ring_c: "ring"}
	npc_c["natal_item_id"] = nat_rolled_wep
	npc_c["natal_base_seasons"] = 180
	npc_c["natal_anchor_season"] = 4800
	db.put("people", npc_c)

	var same_tier_arm: String = _add_artifact(db, gd_zero_ex, pid_c, "giap", 1, 3, false)
	var res_c0: Dictionary = builds_z.try_equip_acquired(pid_c, same_tier_arm, {"source": "market", "g_eval": 0.30, "fit_raw": 0.50})
	assert_false(bool(res_c0.equipped), "AC-1(c): same-tier non-unique does NOT displace active 2-piece set armour")

	var higher_tier_arm: String = _add_artifact(db, gd_zero_ex, pid_c, "giap", 2, 2, false)
	var res_c1: Dictionary = builds_z.try_equip_acquired(pid_c, higher_tier_arm, {"source": "market", "g_eval": 0.30, "fit_raw": 0.50})
	assert_true(bool(res_c1.equipped), "AC-1(c): strictly higher-tier (tier=2 > 1) armour displaces non-Natal set piece")
	assert_eq(str(res_c1.displaced_id), set_robe_c, "AC-1(c): displaced set_robe_c to surplus")
	assert_eq(str(db.get_record("items", set_robe_c).get("owner_id", "")), pid_c, "AC-1(c): displaced set piece stays owned in surplus")

	# Also verify unique armour displaces same-tier non-Natal set piece cleanly
	var npc_u: Dictionary = _make_npc(db, gd_zero_ex, "swap_u", 2, 240.0, 99.125)
	var pid_u: String = str(npc_u.id)
	var set_robe_u: String = _add_artifact(db, gd_zero_ex, pid_u, "dao_bao", 2, 2, false, "test-set-robe")
	var set_ring_u: String = _add_artifact(db, gd_zero_ex, pid_u, "nhan", 2, 2, false, "test-set-ring")
	npc_u["equipped"] = [set_robe_u, set_ring_u]
	npc_u["equip_slots"] = {set_robe_u: "armour", set_ring_u: "ring"}
	db.put("people", npc_u)
	var uniq_arm: String = _add_artifact(db, gd_zero_ex, pid_u, "giap", 2, 3, true, "test-unique-armour")
	var res_u: Dictionary = builds_z.try_equip_acquired(pid_u, uniq_arm, {"source": "event"})
	assert_true(bool(res_u.equipped) and str(res_u.displaced_id) == set_robe_u, "AC-1(c): unique armour displaces same-tier non-Natal set piece")

	# (d) Non-unique rolled Tier-3 weapon when ONLY active Natal weapon occupies weapon slots -> NEVER auto-breaks Natal!
	var rolled_t3_wep: String = _add_artifact(db, gd_zero_ex, pid_c, "phi_kiem", 3, 3, false)
	var res_d: Dictionary = builds_z.try_equip_acquired(pid_c, rolled_t3_wep, {"source": "market", "g_eval": 0.60, "fit_raw": 0.80})
	assert_false(bool(res_d.equipped), "AC-1(d): refuses to break active Natal bond for non-unique rolled Tier-3 weapon")
	var npc_d: Dictionary = db.get_record("people", pid_c)
	assert_eq(str(npc_d.get("natal_item_id", "")), nat_rolled_wep, "AC-1(d): natal_item_id intact")
	assert_true(Array(npc_d.equipped).has(nat_rolled_wep), "AC-1(d): Natal weapon remains equipped")
	assert_false(Array(npc_d.equipped).has(rolled_t3_wep), "AC-1(d): incoming rolled Tier-3 weapon stays in surplus")

	# (d2) single_artifact keystone caps extra slots at 1 even when extra_slots_by_realm == 3!
	var gd_sa := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 3, 3, 3]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
	)
	var builds_sa := BuildGenerator.new(gd_sa, tree, db)
	var npc_sa: Dictionary = _make_npc(db, gd_sa, "swap_sa", 2, 240.0, 333.33)
	var pid_sa: String = str(npc_sa.id)
	var base_sa_wep: String = _add_artifact(db, gd_sa, pid_sa, "phi_kiem", 2, 2, true, "sa-base-wep", [{"stat": "single_artifact", "value": 1.0}])
	var extra_sa_nat: String = _add_artifact(db, gd_sa, pid_sa, "phi_kiem", 2, 3, true, "sa-extra-nat")
	npc_sa["equipped"] = [base_sa_wep, extra_sa_nat]
	npc_sa["equip_slots"] = {base_sa_wep: "weapon", extra_sa_nat: EquipSlots.EXTRA}
	npc_sa["natal_item_id"] = extra_sa_nat
	npc_sa["natal_base_seasons"] = 100
	npc_sa["natal_anchor_season"] = 4800
	db.put("people", npc_sa)
	var inc_sa_wep: String = _add_artifact(db, gd_sa, pid_sa, "phi_kiem", 2, 2, false)
	var res_sa: Dictionary = builds_sa.try_equip_acquired(pid_sa, inc_sa_wep, {"source": "event"})
	assert_false(bool(res_sa.equipped), "AC-1(d2): single_artifact caps extra slots at 1 and refuses extra weapon when weapon+extra[0] are protected")
	assert_eq(Array(db.get_record("people", pid_sa).equipped).size(), 2, "AC-1(d2): still exactly 2 worn items under single_artifact")


func test_ac1_step_named_items_natal_reselection_and_sync_natal_pause() -> void:
	# (e) WorldBuilder._step_named_items._equip_held routes via try_equip_acquired and re-runs Rule 7 Natal selection
	#     so worldgen unique piece takes Priority 1 while preserving natal_base_seasons / natal_anchor_season!
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 1, 1, 1]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
	)
	var db := WorldDB.new()
	Ties.set_now(db, 4800)
	var tree := TestFixtures.tree()
	var wb := WorldBuilder.new(gd, tree)
	wb._db = db
	wb._builds = BuildGenerator.new(gd, tree, db)

	var cf_npc: Dictionary = _make_npc(db, gd, "named_recipient", 2, 280.0, 314.15)
	var pid: String = str(cf_npc.id)
	var old_rolled: String = _add_artifact(db, gd, pid, "phi_kiem", 2, 2, false)
	cf_npc["equipped"] = [old_rolled]
	cf_npc["equip_slots"] = {old_rolled: "weapon"}
	cf_npc["natal_item_id"] = old_rolled
	cf_npc["natal_base_seasons"] = 400
	cf_npc["natal_anchor_season"] = 4800
	cf_npc["natal_paused"] = false
	db.put("people", cf_npc)

	var worldgen_uniq: String = _add_artifact(db, gd, pid, "phi_kiem", 2, 3, true, "wg-unique-blade")
	wb._equip_held(db.get_record("people", pid), worldgen_uniq)

	var after_named: Dictionary = db.get_record("people", pid)
	assert_true(Array(after_named.equipped).has(worldgen_uniq), "AC-1(e): _step_named_items._equip_held equips worldgen unique")
	assert_eq(str(after_named.get("natal_item_id", "")), worldgen_uniq, "AC-1(e): Rule 7 re-selection gives unique Priority 1")
	assert_eq(int(after_named.get("natal_base_seasons", -1)), 400, "AC-1(e): preserves initial natal_base_seasons == 400")
	assert_eq(int(after_named.get("natal_anchor_season", -1)), 4800, "AC-1(e): preserves initial natal_anchor_season == 4800")
	assert_near(float(after_named.get("linh_thach", 0.0)), 314.15, 1e-6, "AC-1(e): preserves float linh_thach")

	# (f) Displacing base-slot armour with +1 artifact_slots drops extra_limit 1 -> 0 and triggers sync_natal_pause!
	var gd_pause := _cloned_gd(func(files: Dictionary) -> void:
		var art_f: Dictionary = (files["items_artifacts"] as Dictionary).duplicate(true)
		art_f["equip"]["extra_slots_by_realm"] = [0, 0, 0, 0, 0]
		art_f["equip"]["artifact_slot_sense_step"] = 999.0
		files["items_artifacts"] = art_f
	)
	var builds_p := BuildGenerator.new(gd_pause, tree, db)
	var p_npc: Dictionary = _make_npc(db, gd_pause, "pause_npc", 2, 280.0, 777.25)
	var pid_p: String = str(p_npc.id)
	var base_wep: String = _add_artifact(db, gd_pause, pid_p, "phi_kiem", 2, 1, false)
	var slot_armour: String = _add_artifact(db, gd_pause, pid_p, "giap", 1, 1, false, "", [{"stat": "artifact_slots", "value": 1}])
	var extra_natal: String = _add_artifact(db, gd_pause, pid_p, "phi_kiem", 2, 3, true, "extra-natal-blade")
	p_npc["equipped"] = [base_wep, slot_armour, extra_natal]
	p_npc["equip_slots"] = {base_wep: "weapon", slot_armour: "armour", extra_natal: EquipSlots.EXTRA}
	p_npc["natal_item_id"] = extra_natal
	p_npc["natal_base_seasons"] = 400
	p_npc["natal_anchor_season"] = 4800
	p_npc["natal_paused"] = false
	db.put("people", p_npc)

	# Verify extra_natal is currently slotted (extra_limit == 1 from slot_armour)
	var sh_pre := StatSheet.build(Character.from_dict(p_npc), gd_pause, db, tree)
	var asgn_pre: Dictionary = EquipSlots.assign(Character.from_dict(p_npc), gd_pause, db, sh_pre)
	assert_eq(int(asgn_pre.limit), 1, "AC-1(f): pre-swap extra_limit == 1 from base-slot +1 artifact_slots armour")
	assert_true(Array(asgn_pre.extra).has(extra_natal), "AC-1(f): Natal weapon active in extra slot pre-swap")

	# Displace base-slot slot_armour with a Tier-2 armour lacking artifact_slots at now_season = 4840
	Ties.set_now(db, 4840)
	var new_armour: String = _add_artifact(db, gd_pause, pid_p, "giap", 2, 2, false)
	var res_p: Dictionary = builds_p.try_equip_acquired(pid_p, new_armour, {
		"source": "market", "g_eval": 0.30, "fit_raw": 0.40, "now_season": 4840,
	})
	assert_true(bool(res_p.equipped), "AC-1(f): Tier-2 armour displaces Tier-1 +artifact_slots base armour")
	assert_eq(str(res_p.displaced_id), slot_armour, "AC-1(f): slot_armour displaced to surplus")
	assert_true(bool(res_p.natal_pause_synced), "AC-1(f): sync_natal_pause flipped pause state")
	var p_after: Dictionary = db.get_record("people", pid_p)
	assert_true(bool(p_after.get("natal_paused", false)), "AC-1(f): natal_paused == true after losing +1 artifact_slots")
	assert_eq(int(p_after.get("natal_base_seasons", -1)), 440, "AC-1(f): banked 400 + 40 == 440 seasons before pausing")
	assert_eq(int(p_after.get("natal_anchor_season", 0)), -1, "AC-1(f): natal_anchor_season reset to -1 while paused")
	assert_near(float(p_after.get("linh_thach", 0.0)), 777.25, 1e-6, "AC-1(f): float linh_thach preserved verbatim across swap+pause")


# ================================================================================================
# AC-2: #30 Rule 9 Trade/Consignment Protection & #20 Rule 18 shelf_protected NPC Ban
# ================================================================================================

func test_ac2_rule9_trade_consignment_protection_and_rule18_shelf_protected_ban() -> void:
	var gd := game_data()
	var session := TestFixtures.cached_session(404, {"mode": "roll", "name": "Đạo Hữu Thử", "gender": "male", "origin": "tan_tu"})
	var db: WorldDB = session.db
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var pl_id: String = session.player.location_id
	session.player.linh_thach = 50000

	# Create Friendly CF NPC at player's location with equipped gear, talisman_pouch items, and surplus items
	var npc: Dictionary = _make_npc(db, gd, "merchant_rule9", 2, 220.0, 5000.0)
	var npc_id: String = str(npc.id)
	npc["location_id"] = pl_id
	npc["met_player"] = true
	npc["attitude"] = 45   # Friendly: unlocks both non-unique and named/unique barter

	var eq_art_id: String = _add_artifact(db, gd, npc_id, "phi_kiem", 2, 2, false)
	var pouch_tal: Dictionary = items.talisman("hoa_cau", 2, 1)
	pouch_tal["owner_id"] = npc_id
	var pouch_tal_id: String = db.add("items", pouch_tal)
	var pouch_pb: Dictionary = items.phu_bao(2, "hoa_cau", "hoa", 15, "", {"name": "Liệt Hỏa Phù Bảo"})
	pouch_pb["owner_id"] = npc_id
	var pouch_pb_id: String = db.add("items", pouch_pb)

	var surplus_t1: Dictionary = items.herb("ngung_khi_thao", 10.0)
	surplus_t1["owner_id"] = npc_id
	var surplus_t1_id: String = db.add("items", surplus_t1)
	var surplus_t2_id: String = _add_artifact(db, gd, npc_id, "giap", 2, 2, false)

	npc["equipped"] = [eq_art_id]
	npc["equip_slots"] = {eq_art_id: "weapon"}
	npc["talisman_pouch"] = [pouch_tal_id, {"item_id": pouch_pb_id, "slot": 1}]
	db.put("people", npc)

	# 1. InteractionService filtered trade & barter offers: 0 equipped, 0 talisman_pouch items!
	var svc: InteractionService = session.interactions
	var offers: Dictionary = svc.npc_trade_and_barter_offers(npc)
	var trade_ids: Array[String] = []
	for it in Array(offers.trade.shown):
		trade_ids.append(str((it as Dictionary).id))
	for lk in Array(offers.trade.locked):
		trade_ids.append(str((lk as Dictionary).item.id))
	var barter_ids: Array[String] = []
	for e in Array(offers.barter.offered):
		barter_ids.append(str((e as Dictionary).id))
	for e in Array(offers.barter.locked):
		barter_ids.append(str((e as Dictionary).id))

	assert_false(trade_ids.has(eq_art_id), "AC-2: equipped artifact absent from Tier-1 trade offer")
	assert_false(trade_ids.has(pouch_tal_id), "AC-2: normal talisman_pouch item absent from Tier-1 trade offer")
	assert_false(trade_ids.has(pouch_pb_id), "AC-2: Phù Bảo talisman_pouch item absent from Tier-1 trade offer")
	assert_true(trade_ids.has(surplus_t1_id), "AC-2: unequipped Tier-1 surplus present in trade offer")

	assert_false(barter_ids.has(eq_art_id), "AC-2: equipped artifact absent from Tier-2 Barter offer")
	assert_false(barter_ids.has(pouch_tal_id), "AC-2: normal talisman_pouch item absent from Tier-2 Barter offer")
	assert_false(barter_ids.has(pouch_pb_id), "AC-2: Phù Bảo talisman_pouch item absent from Tier-2 Barter offer")
	assert_true(barter_ids.has(surplus_t2_id), "AC-2: unequipped Tier-2 surplus present in Barter offer")

	# 2. Auction consignment candidates: 0 equipped, 0 talisman_pouch; only unequipped Tier-2 surplus!
	var consign_cands: Array = Market.npc_auction_consignment_candidates(gd, db, npc)
	var consign_ids: Array[String] = []
	for cit in consign_cands:
		consign_ids.append(str((cit as Dictionary).id))
	assert_false(consign_ids.has(eq_art_id), "AC-2: equipped artifact excluded from NPC auction consignment")
	assert_false(consign_ids.has(pouch_tal_id), "AC-2: talisman_pouch talisman excluded from NPC auction consignment")
	assert_false(consign_ids.has(pouch_pb_id), "AC-2: talisman_pouch Phù Bảo excluded from NPC auction consignment")
	assert_true(consign_ids.has(surplus_t2_id), "AC-2: unequipped Tier-2 surplus eligible for auction consignment")

	# InteractionValidator audit passes on clean offers and catches violations on protected items
	assert_true(InteractionValidator.validate_npc_offer_list(npc, consign_cands).is_empty(), "AC-2: InteractionValidator reports 0 violations on clean candidates")
	assert_false(InteractionValidator.validate_npc_offer_list(npc, [db.get_record("items", eq_art_id)]).is_empty(), "AC-2: InteractionValidator flags equipped item")
	assert_false(InteractionValidator.validate_npc_offer_list(npc, [db.get_record("items", pouch_pb_id)]).is_empty(), "AC-2: InteractionValidator flags talisman_pouch item")

	# Direct interaction attempts targeting pouch/equipped items fail cleanly
	var buy_pouch: Dictionary = svc.execute(session, npc_id, "trade", {"trade_action": "buy", "item_id": pouch_tal_id})
	assert_false(bool(buy_pouch.ok), "AC-2: buying talisman_pouch item via trade refused")
	assert_eq(str(buy_pouch.get("reason", "")), "npc_equipped_item", "AC-2: buy pouch refusal code == npc_equipped_item")
	var barter_pouch: Dictionary = svc.execute(session, npc_id, "trade", {"trade_action": "barter", "player_ids": [], "npc_ids": [pouch_pb_id]})
	assert_false(bool(barter_pouch.ok), "AC-2: bartering talisman_pouch Phù Bảo refused")
	assert_eq(str(barter_pouch.get("reason", "")), "npc_equipped_item", "AC-2: barter pouch refusal code == npc_equipped_item")

	# 3. #20 Rule 18 shelf_protected: true par manual banned across EVERY NPC path!
	var par_shelf: Dictionary = items.cong_phap(DaoTestSuite.rng(413), 2, ["hoa"])
	par_shelf["shelf_protected"] = true
	par_shelf["owner_id"] = Market.owner_of(pl_id)
	var par_shelf_id: String = db.add("items", par_shelf)
	var par_shelf_rec: Dictionary = db.get_record("items", par_shelf_id)

	assert_true(Market.is_npc_trade_banned(par_shelf_rec), "AC-2: Market.is_npc_trade_banned == true on shelf_protected")
	assert_false(Market.can_npc_acquire(par_shelf_rec), "AC-2: Market.can_npc_acquire == false on shelf_protected")
	var npc_char := Character.from_dict(npc)
	npc_char.location_id = pl_id
	var sh_npc := StatSheet.build(npc_char, gd, db, session.tree)
	var buy_par: Dictionary = mkt.buy_bulk(npc_char, sh_npc, pl_id, par_shelf_id, 1)
	assert_false(bool(buy_par.ok), "AC-2: NPC Market.buy_bulk refuses shelf_protected par manual")
	assert_eq(str(buy_par.get("reason", "")), "npc_trade_banned", "AC-2: buy_bulk refusal reason == npc_trade_banned")
	var s1_par: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, par_shelf_rec, session.builds)
	assert_false(bool(s1_par.eligible), "AC-2: MarketEval refuses shelf_protected par manual")
	assert_eq(str(s1_par.reason), "npc_trade_banned", "AC-2: MarketEval refusal reason == npc_trade_banned")

	# Try gifting, selling, bartering, and equipping a shelf_protected item onto NPC
	var par_p: Dictionary = items.cong_phap(DaoTestSuite.rng(432), 2, ["kim"])
	par_p["shelf_protected"] = true
	par_p["owner_id"] = session.player.id
	var par_p_id: String = db.add("items", par_p)
	var gift_par: Dictionary = svc.execute(session, npc_id, "gift", {"item_id": par_p_id})
	assert_false(bool(gift_par.ok), "AC-2: gifting shelf_protected manual to NPC refused")
	assert_eq(str(gift_par.get("reason", "")), "npc_trade_banned", "AC-2: gift refusal == npc_trade_banned")
	var barter_par: Dictionary = svc.execute(session, npc_id, "trade", {"trade_action": "barter", "player_ids": [par_p_id], "npc_ids": [surplus_t2_id]})
	assert_false(bool(barter_par.ok), "AC-2: bartering shelf_protected manual to NPC refused")
	assert_eq(str(barter_par.get("reason", "")), "npc_trade_banned", "AC-2: barter refusal == npc_trade_banned")

	var par_art: Dictionary = items.artifact(DaoTestSuite.rng(443), 2, 2, "kim", "phi_kiem")
	par_art["shelf_protected"] = true
	par_art["owner_id"] = npc_id
	var par_art_id: String = db.add("items", par_art)
	var eq_par: Dictionary = session.builds.try_equip_acquired(npc_id, par_art_id, {"source": "loot"})
	assert_false(bool(eq_par.ok) or bool(eq_par.equipped), "AC-2: try_equip_acquired refuses shelf_protected item")
	assert_eq(str(eq_par.reason), "shelf_protected", "AC-2: try_equip_acquired refusal == shelf_protected")
	var par_in_consign: bool = false
	for x in Market.npc_auction_consignment_candidates(gd, db, npc):
		if str((x as Dictionary).id) == par_art_id:
			par_in_consign = true
			break
	assert_false(par_in_consign, "AC-2: shelf_protected excluded from consignment")

	# 4. Death edge case: equipped & talisman_pouch items remain lootable via db.items_on_death!
	var killer_id: String = session.player.id
	var moved_death: Array = db.items_on_death(npc_id, pl_id, killer_id)
	assert_true(moved_death.has(eq_art_id), "AC-2 death: equipped artifact lootable via db.items_on_death")
	assert_true(moved_death.has(pouch_tal_id), "AC-2 death: normal talisman_pouch item lootable via db.items_on_death")
	assert_true(moved_death.has(pouch_pb_id), "AC-2 death: Phù Bảo talisman_pouch item lootable via db.items_on_death")
	assert_eq(str(db.get_record("items", eq_art_id).owner_id), killer_id, "AC-2 death: equipped item transferred to killer")
	assert_eq(str(db.get_record("items", pouch_tal_id).owner_id), killer_id, "AC-2 death: pouch talisman transferred to killer")
	assert_eq(str(db.get_record("items", pouch_pb_id).owner_id), killer_id, "AC-2 death: pouch Phù Bảo transferred to killer")
	session.shutdown()


# ================================================================================================
# AC-3: Option A Standalone c.is_beast Compilation, All 21 Authored Beasts, & GDScript/Python Parity
# ================================================================================================

func test_ac3_option_a_standalone_beast_compile_all_21_beasts_and_parity() -> void:
	var gd := _zero_cult_gd()
	var db: WorldDB = TestFixtures.cached_world(2026, gd)

	var allowed_keys := {}
	for k in BuildFileCompiler.KEYS:
		allowed_keys[str(k)] = true

	var beasts: Array = []
	var ngoc_rec: Dictionary = {}
	for rec in db.all("people"):
		if bool(rec.get("is_beast", false)) and bool(rec.get("alive", false)):
			beasts.append(rec)
			if str(rec.get("cast_key", "")) == "ngoc_dieu":
				ngoc_rec = rec
	assert_eq(beasts.size(), 44, "AC-3: all 44 authored living Spirit Beasts instantiated by WorldBuilder._step_beasts")
	assert_false(ngoc_rec.is_empty(), "AC-3: ngoc_dieu present in WorldDB")

	# Verify canonical tags (NEVER beast_tags) and compile all 36 beasts cleanly with exact Python fight.py parity (<= 1e-4)
	var py_ref: Dictionary = {
		"tieu_loan": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 1.732051, "wp": 472.344014, "arts": 2, "eff": 1},
		"que_tuoc": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"mac_vu": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.570327, "wp": 448.024634, "arts": 2, "eff": 1},
		"quy_thuoc": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"ngoc_dieu": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 7.745967, "wp": 506.596662, "arts": 2, "eff": 2},
		"han_tich": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 2},
		"han_vu": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 1},
		"bat_phi": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 0.836660, "wp": 448.024634, "arts": 2, "eff": 1},
		"thanh_dien": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 10.611974, "wp": 506.596662, "arts": 2, "eff": 1},
		"tiem_anh": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"bat_phe": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 2},
		"dap_van": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 7.745967, "wp": 506.596662, "arts": 2, "eff": 1},
		"hong_tong": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 1.732051, "wp": 472.344014, "arts": 2, "eff": 1},
		"xich_quan": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 1},
		"tieu_vi": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 1},
		"ngu_cau": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"ngan_ti": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.570327, "wp": 448.024634, "arts": 2, "eff": 2},
		"lao_hoang": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 1.732051, "wp": 472.344014, "arts": 2, "eff": 2},
		"lang_nhi": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 2},
		"tiem_nhi": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.570327, "wp": 448.024634, "arts": 2, "eff": 2},
		"thuong_muc": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"van_tin_tuoc": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"tuyet_truong_lang": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 2},
		"ngoc_ham_hac": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"nhai_dien_ung": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.570327, "wp": 448.024634, "arts": 2, "eff": 1},
		"nguyet_ly": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 2},
		"ngan_lan_ngu": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 2},
		"nam_hai_au": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"thanh_man_dieu": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.146224, "wp": 448.024634, "arts": 2, "eff": 2},
		"thuy_lan_hac": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 3.250886, "wp": 472.344014, "arts": 2, "eff": 1},
		"lam_vu_tuoc": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 1},
		"cuu_tieu_hac": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 3.250886, "wp": 472.344014, "arts": 2, "eff": 1},
		"thanh_thao_cau": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 2.151348, "wp": 448.024634, "arts": 2, "eff": 1},
		"truy_van_ky": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 3.250886, "wp": 472.344014, "arts": 2, "eff": 1},
		"sa_diem_linh_mieu": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 1.732051, "wp": 472.344014, "arts": 2, "eff": 1},
		"suong_ngai_nga": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.146224, "wp": 448.024634, "arts": 2, "eff": 1},
		# MP-31 wild authored Spirit Beasts (8)
		"bach_ho_vuong": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 10.611974, "wp": 506.596662, "arts": 2, "eff": 1},
		"han_suong_lang": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 3.250886, "wp": 472.344014, "arts": 2, "eff": 2},
		"thanh_phong_bang": {"M": 7.370570, "nb": 34.415068, "nq": 1.053000, "sm": 31.622777, "wp": 556.605528, "arts": 2, "eff": 1},
		"xich_diem_loan": {"M": 7.370570, "nb": 34.415068, "nq": 1.053000, "sm": 43.323204, "wp": 556.605528, "arts": 2, "eff": 1},
		"huyen_bang_quy": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 14.538405, "wp": 506.596662, "arts": 2, "eff": 2},
		"thuong_hai_giao": {"M": 5.480424, "nb": 8.429936, "nq": 1.053000, "sm": 7.745967, "wp": 506.596662, "arts": 2, "eff": 2},
		"loi_van_ky": {"M": 4.190324, "nb": 1.884991, "nq": 1.053000, "sm": 2.372910, "wp": 472.344014, "arts": 2, "eff": 1},
		"bich_lam_dieu": {"M": 3.273253, "nb": 0.910537, "nq": 1.053000, "sm": 1.570327, "wp": 448.024634, "arts": 2, "eff": 2},
	}
	var lib: Dictionary = gd.file(FighterCompiler.LIBRARY_FILE)
	var typical: Array = lib.get("typical", [])

	for brec in beasts:
		var bkey: String = str(brec.get("cast_key", brec.id))
		assert_true(brec.has("tags") and brec["tags"] is Array and not (brec["tags"] as Array).is_empty(),
			"AC-3 (%s): canonical tags written by _step_beasts" % bkey)
		assert_false(brec.has("beast_tags"), "AC-3 (%s): legacy beast_tags absent" % bkey)

		var bc := Character.from_dict(brec)
		var report: Array = []
		var bf: Dictionary = FighterCompiler.character_build_file(bc, gd, db, null, report)
		# Strictly existing BuildFileCompiler.KEYS (0 new keys)
		for bk in bf.keys():
			assert_true(allowed_keys.has(str(bk)), "AC-3 (%s): key '%s' in BuildFileCompiler.KEYS" % [bkey, str(bk)])
		for line in report:
			assert_false(str(line).contains("fights with the typical kit"),
				"AC-3 (%s): report must not contain 'fights with the typical kit'" % bkey)

		# Compile through BuildFileCompiler + FighterProfileLoader
		var bfc := BuildFileCompiler.new(gd)
		var compiled: Dictionary = bfc.compile(bf)
		assert_true(bfc.errors.is_empty(), "AC-3 (%s): BuildFileCompiler 0 errors (%s)" % [bkey, str(bfc.errors)])
		assert_false(compiled.is_empty(), "AC-3 (%s): BuildFileCompiler returns compiled dict" % bkey)

		var errs: Array = []
		var fp: FighterProfile = FighterCompiler.from_build_file(bf, gd, [], errs)
		assert_true(errs.is_empty() and fp != null, "AC-3 (%s): FighterProfileLoader succeeds (%s)" % [bkey, str(errs)])

		# Verify Option A exact numbers matching Python fight.py within 1e-4 across all 21 authored beasts
		assert_true(py_ref.has(bkey), "AC-3 (%s): present in Python fight.py reference table" % bkey)
		var pref: Dictionary = py_ref[bkey] as Dictionary
		assert_near(fp.m, float(pref.M), 1e-4, "AC-3 (%s): fp.m matches Python fight.py" % bkey)
		assert_near(fp.stage_mult, float(pref.sm), 1e-4, "AC-3 (%s): fp.stage_mult matches Python fight.py" % bkey)
		assert_near(fp.n_body, float(pref.nb), 1e-4, "AC-3 (%s): fp.n_body matches Python fight.py" % bkey)
		assert_near(fp.n_qi, float(pref.nq), 1e-4, "AC-3 (%s): fp.n_qi matches Python fight.py" % bkey)
		assert_near(fp.ward_pts, float(pref.wp), 1e-4, "AC-3 (%s): fp.ward_pts matches Python fight.py" % bkey)
		assert_eq(fp.arts.size(), int(pref.arts), "AC-3 (%s): fp.arts.size() matches Python fight.py" % bkey)
		assert_eq(fp.effects.size(), int(pref.eff), "AC-3 (%s): fp.effects.size() matches Python fight.py" % bkey)
		var r_c: int = clampi(bc.realm_index, 0, typical.size() - 1)
		var base_r: Dictionary = typical[r_c] as Dictionary
		var m_expected: float = sqrt(maxf(0.01, FighterCompiler.beast_power_mult(gd, bc.realm_index, 1.1)))
		assert_near(fp.stage_mult, Ladder.stage_mult(gd, bc.stage) * m_expected, 1e-4, "AC-3 (%s): stage_mult == Ladder*sqrt(power_mult[r])" % bkey)
		assert_near(fp.n_body, float(base_r.n_body) * m_expected, 1e-4, "AC-3 (%s): n_body == typical.n_body*sqrt(power_mult[r])" % bkey)

	# Exact ngoc_dieu verification
	assert_eq(Array(ngoc_rec.get("tags", [])), ["sable", "companion"], "AC-3 ngoc_dieu: canonical tags == [sable, companion]")
	var c_ngoc := Character.from_dict(ngoc_rec)
	var rep_ngoc: Array = []
	var bf_ngoc: Dictionary = FighterCompiler.character_build_file(c_ngoc, gd, db, null, rep_ngoc)
	var pm_kd: float = FighterCompiler.beast_power_mult(gd, c_ngoc.realm_index, 1.1)
	var m_kd: float = sqrt(maxf(0.01, pm_kd))
	assert_near(float(bf_ngoc.stage_mult), m_kd, 1e-4, "AC-3 ngoc_dieu: stage_mult == sqrt(power_mult_by_realm[2]) +/- 1e-4")
	assert_near(float(bf_ngoc.n_body), 1.0883 * m_kd, 1e-4, "AC-3 ngoc_dieu: n_body == 1.0883*sqrt(power_mult_by_realm[2]) +/- 1e-4")
	assert_near(float(bf_ngoc.stage_mult) * (float(bf_ngoc.n_body) / 1.0883), pm_kd, 1e-3, "AC-3 ngoc_dieu: net scaling == pm_kd (NOT pm_kd^2)")
	assert_near(float(bf_ngoc.n_qi), 1.053, 1e-6, "AC-3 ngoc_dieu: n_qi == 1.053")
	assert_near(float(bf_ngoc.ward.ws_base), 47.9, 1e-6, "AC-3 ngoc_dieu: ward.ws_base == 47.9")
	assert_eq(bf_ngoc.purity, {"water": 40.0, "ice": 52.0}, "AC-3 ngoc_dieu: purity == {water: 40.0, ice: 52.0}")
	assert_eq(Array(bf_ngoc.arts).size(), 2, "AC-3 ngoc_dieu: 2 creature-native strike arts")
	var a0: Dictionary = bf_ngoc.arts[0] as Dictionary
	var a1: Dictionary = bf_ngoc.arts[1] as Dictionary
	assert_eq(str(a0.id), "beast_quick", "AC-3 ngoc_dieu: arts[0].id == beast_quick")
	assert_near(float(a0.c_art), 1.773, 1e-6, "AC-3 ngoc_dieu: beast_quick c_art == 1.773")
	assert_near(float(a0.cooldown), 2.0, 1e-6, "AC-3 ngoc_dieu: beast_quick cd == 2.0")
	assert_eq(str(a0.element), "ice", "AC-3 ngoc_dieu: beast_quick element == ice")
	assert_eq(str(a0.kind), "elem", "AC-3 ngoc_dieu: beast_quick kind == elem")
	assert_true(Array(a0.tags).has("beast:" + c_ngoc.id), "AC-3 ngoc_dieu: tags contains beast:<id>")
	assert_true(Array(a0.tags).has("creature") and Array(a0.tags).has("sable_marten"), "AC-3 ngoc_dieu: tags contains creature & family")
	assert_eq(str(a1.id), "beast_heavy", "AC-3 ngoc_dieu: arts[1].id == beast_heavy")
	assert_near(float(a1.c_art), 2.655, 1e-6, "AC-3 ngoc_dieu: beast_heavy c_art == 2.655")
	assert_near(float(a1.cooldown), 4.0, 1e-6, "AC-3 ngoc_dieu: beast_heavy cd == 4.0")
	assert_eq(Array(bf_ngoc.effects).size(), 2, "AC-3 ngoc_dieu: sable_marten inline Effects A + B")
	assert_eq(bf_ngoc.effects[0].filter, {"tags": ["beast:" + c_ngoc.id]}, "AC-3 ngoc_dieu: Effect A filter matches beast:<id>")
	assert_near(float(bf_ngoc.effects[0].do[0].stacks.n), 1.0, 1e-6, "AC-3 ngoc_dieu healthy: Effect A stacks.n == 1.0")
	assert_near(float(bf_ngoc.effects[1].do[0].gain_qi.share), 0.005, 1e-6, "AC-3 ngoc_dieu healthy: Effect B gain_qi == 0.005")

	# Headless fight smoke (< 50 ms) via FightBackend
	var fp_ngoc: FighterProfile = FighterCompiler.compile(c_ngoc, gd, db, null)
	var fp_typ: FighterProfile = FighterCompiler.from_data("typical", 2, gd)
	assert_true(fp_ngoc != null and fp_typ != null, "AC-3 ngoc_dieu: profiles compiled for headless fight")
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var t0: int = Time.get_ticks_usec()
	var fres: FightResult = FightBackend.run(fp_ngoc, fp_typ, k, 42)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(fres != null and fres.seconds > 0.0, "AC-3 ngoc_dieu: headless fight resolved cleanly")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(elapsed_ms < 50.0, "AC-3 ngoc_dieu: headless fight %.2f ms < 50 ms guardrail" % elapsed_ms)

	# Injured beast fixture (injured_seasons = 2) -> Effect hook scaled by 0.70!
	ngoc_rec["injured_seasons"] = 2
	db.put("people", ngoc_rec)
	var bf_inj: Dictionary = FighterCompiler.character_build_file(c_ngoc, gd, db, null)
	assert_near(float(bf_inj.effects[0].do[0].stacks.n), 0.70, 1e-6, "AC-3 injured: Effect A scaled by 0.70")
	assert_near(float(bf_inj.effects[1].do[0].gain_qi.share), 0.0035, 1e-6, "AC-3 injured: Effect B gain_qi scaled by 0.70 (0.0035)")
	ngoc_rec["injured_seasons"] = 0
	db.put("people", ngoc_rec)

	# Edge case: negative/zero beast.power_mult floored at 0.01 -> m_beast == 0.1 (scalar fallback when power_mult_by_realm absent), and realm clamps to 0..4
	var gd_neg := _cloned_gd(func(files: Dictionary) -> void:
		var cr: Dictionary = (files["combat_rules"] as Dictionary).duplicate(true)
		cr["beast"].erase("power_mult_by_realm")
		cr["beast"]["power_mult"] = -5.0
		files["combat_rules"] = cr
	)
	var c_edge := Character.from_dict(ngoc_rec)
	c_edge.realm_index = 9
	var rep_edge: Array = []
	var bf_edge: Dictionary = FighterCompiler.character_build_file(c_edge, gd_neg, db, null, rep_edge)
	assert_eq(int(bf_edge.realm), 4, "AC-3 edge: realm 9 clamps to 4")
	assert_near(float(bf_edge.stage_mult), 0.1, 1e-6, "AC-3 edge: power_mult=-5.0 floors at sqrt(0.01) == 0.1")
	assert_near(float(bf_edge.n_body), float(typical[4].n_body) * 0.1, 1e-5, "AC-3 edge: n_body scaled by floored m_beast=0.1")

	# Edge case: legacy beast_tags (without canonical tags) is NOT read by FighterCompiler
	var legacy_id: String = db.add("people", {
		"name": "Legacy Beast", "alive": true, "is_beast": true, "realm_index": 1, "stage": 0,
		"beast_tags": ["sable"], "linh_can": {"elements": {"thuy": 50.0}},
	})
	var c_leg := Character.from_dict(db.get_record("people", legacy_id))
	var bf_leg: Dictionary = FighterCompiler.character_build_file(c_leg, gd, db, null)
	assert_false(Array(bf_leg.arts[0].tags).has("sable_marten"), "AC-3 edge: FighterCompiler ignores legacy beast_tags (reads canonical tags only)")
