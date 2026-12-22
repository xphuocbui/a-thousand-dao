extends DaoTestSuite
## Story 006 (plus Story 005 CaveAbode.npc_season PackedByteArray COW fix):
## Verifies DaoWay slot_key_override hashing, TieTick deterministic eviction tie-breaking,
## WorldTicker S2 segment failure propagation, _settled_cache hidden invalidation, S4b_beasts status,
## WorldDB settled_season int coercion, inheritance_index omitted alive default & _inh_by_master cleanup,
## TalentPlace/CaveAbode/GreatProjects cache invalidation & keying, MapProduction lazy_pv herb breakdowns,
## LandQi.land_match_total_ctx linh_mach_cu parity, and CaveAbode.npc_season COW purse conservation.


func after_test() -> void:
	GreatProjects.reset_stage_manifest_cache()
	WorldSimBackend.force_gdscript = false
	super.after_test()


# --- AC-1: DaoWay slot_key_override & TieTick._evict_to_limit -----------------------------------

func test_ac1_dao_way_roll_glimpse_offer_hashes_custom_slot_key() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"kim": 90.0, "moc": 90.0, "hoa": 90.0, "thuy": 90.0, "tho": 90.0})
	c.id = "p_ac1"
	c.realm_index = 1
	c.stage = 0
	c.ways_unlocked = []
	c.way_glimpses_used = {}

	var base_default: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1")
	var explicit_realm: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "", "1")
	assert_eq(base_default.size(), 5, "default realm offer yields 5 Ways (MP-16)")
	assert_eq(base_default, explicit_realm, "empty slot_key_override matches canonical realm key")

	var av_offer: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "", DaoWay.AVATAR_GLIMPSE_KEY)
	var alpha_a: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "", "quest_alpha")
	var alpha_b: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "", "quest_alpha")
	var alpha_legacy_5: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, "quest_alpha")
	var beta_a: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "", "quest_beta")

	assert_eq(alpha_a, alpha_b, "custom slot_key_override is deterministic")
	assert_eq(alpha_a, alpha_legacy_5, "legacy 5-arg slot_key_override matches 7-arg signature")
	assert_true(alpha_a != base_default, "quest_alpha does not collapse to c.realm_index stream")
	assert_true(beta_a != base_default, "quest_beta does not collapse to c.realm_index stream")
	assert_true(alpha_a != beta_a, "distinct custom slot_key_override values produce distinct streams")
	assert_true(av_offer != base_default, "avatar slot stream stays distinct from realm stream")

	var themed_alpha: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "arms", "quest_alpha")
	var themed_beta: Array = DaoWay.roll_glimpse_offer(c, gd, "seed_ac1", 0, [], "arms", "quest_beta")
	assert_eq(themed_alpha.size(), 5, "themed offer returns 5 Ways (MP-16)")
	assert_true(themed_alpha != themed_beta, "themed category offers hash slot_k rather than c.realm_index")


func test_ac1_tie_tick_evict_to_limit_breaks_ties_deterministically_like_ties_room() -> void:
	var gd := game_data()
	var season: int = 100
	var lim: int = Ties.soft_limit(gd, WorldDB.new(), "p1")

	# Build two WorldDBs with identical excess soft ties inserted in opposite order.
	var db_fwd := WorldDB.new()
	var db_rev := WorldDB.new()
	for db_v in [db_fwd, db_rev]:
		var db: WorldDB = db_v as WorldDB
		Ties.set_now(db, season)
		db.put("people", {"id": "p1", "alive": true, "realm_index": 0, "sect_rank": "", "npc_traits": {"personality": [], "calling": "", "fate": [], "gained": []}})
		for i in range(2, lim + 6):
			db.put("people", {"id": "p%02d" % i, "alive": true, "realm_index": 0, "sect_rank": "", "npc_traits": {"personality": [], "calling": "", "fate": [], "gained": []}})

	# Edge case: empty / at-limit performs zero evictions.
	TieTick._evict_to_limit(gd, db_fwd, "p1", season)
	assert_eq(Ties.soft_only(db_fwd, "p1").size(), 0, "empty tie list performs zero evictions")

	for i in range(2, lim + 2):
		Ties.write_soft(gd, db_fwd, "p1", "p%02d" % i, "friend", 10, season - 5)
	TieTick._evict_to_limit(gd, db_fwd, "p1", season)
	assert_eq(Ties.soft_only(db_fwd, "p1").size(), lim, "at-limit tie list performs zero evictions")

	# Add excess ties in forward vs reverse order with identical (evict_s, _set_of).
	for i in range(lim + 2, lim + 6):
		Ties.write_soft(gd, db_fwd, "p1", "p%02d" % i, "friend", 10, season - 5, {"force": true})
	for i in range(lim + 5, 1, -1):
		Ties.write_soft(gd, db_rev, "p1", "p%02d" % i, "friend", 10, season - 5, {"force": true})

	# Verify Ties.room() expects lowest partner IDs evicted first.
	var room_evict: Variant = Ties.room(gd, db_fwd, "p1", 5000, season)
	assert_true(room_evict is Array and not (room_evict as Array).is_empty(), "Ties.room finds weakest partner IDs")
	var expected_first_evicted: String = Ties._other((room_evict as Array)[0] as Dictionary, "p1")

	TieTick._evict_to_limit(gd, db_fwd, "p1", season)
	TieTick._evict_to_limit(gd, db_rev, "p1", season)

	var kept_fwd: Array = Ties.soft_only(db_fwd, "p1").map(func(r): return Ties._other(r, "p1"))
	var kept_rev: Array = Ties.soft_only(db_rev, "p1").map(func(r): return Ties._other(r, "p1"))
	kept_fwd.sort()
	kept_rev.sort()
	assert_eq(kept_fwd.size(), lim, "evicts down to soft_limit")
	assert_eq(kept_fwd, kept_rev, "eviction outcome is independent of insertion order")
	assert_false(kept_fwd.has(expected_first_evicted), "lowest partner ID evicted first matching Ties.room()")


# --- AC-2: WorldTicker S2 native failure propagation, _settled_cache hidden & S4b_beasts ----------

func test_ac2_world_ticker_s2_segment_failure_settled_hidden_and_s4b_trace() -> void:
	var gd := TestFixtures.small_game_data()
	var r := rng(4242)
	var db: WorldDB = TestFixtures.cached_small_world(4242)
	var start_year: int = int(gd.file(WorldBuilder.HISTORY_FILE).get("start_year", 1200))
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var ticker := WorldTicker.new(gd, db, builds)

	# 1. Segment 2+ native failure returns explicit error instead of silent ok: true truncation.
	ticker._ensure_s2_luts()
	ticker._ensure_geo_cache()
	db.ensure_person_slots()
	var tp_ctx: Dictionary = TalentPlace.season_ctx(gd, db, null)
	var seg_calls: Array[int] = [0]
	var mock_seg_fail := func(params: Dictionary) -> Dictionary:
		seg_calls[0] += 1
		if seg_calls[0] == 1:
			var slots_snap: PackedInt32Array = params.living_slots as PackedInt32Array
			var sub_slot := PackedInt32Array()
			var sub_rl := PackedInt32Array()
			var sub_s := PackedInt32Array()
			var sub_r := PackedInt32Array()
			var sub_s5 := PackedInt32Array()
			var sub_r5 := PackedInt32Array()
			if slots_snap.size() > 0:
				sub_slot.append(slots_snap[0])
				sub_rl.append(0)
				sub_s.append(-1)
				sub_r.append(0)
				sub_s5.append(0)
				sub_r5.append(0)
			var rh := PackedInt32Array(); rh.resize(int(params.n_regs) * 5)
			var rnh := PackedInt32Array(); rnh.resize(int(params.n_regs) * 5)
			var rp := PackedInt32Array(); rp.resize(int(params.n_regs))
			var sh := PackedInt32Array(); sh.resize(int(params.n_sects) * 5)
			return {
				"resume_idx": 1,
				"age": params.age,
				"flags": params.flags,
				"realm": params.realm,
				"stage": params.stage,
				"bt_fate_realm": params.bt_fate_realm,
				"bt_fate_ok": params.bt_fate_ok,
				"soa_slot": sub_slot,
				"soa_rl": sub_rl,
				"soa_sect": sub_s,
				"soa_reg": sub_r,
				"soa_s5": sub_s5,
				"soa_r5": sub_r5,
				"cultivators": sub_slot.size(),
				"loose_slots": PackedInt32Array(),
				"beast_slots": PackedInt32Array(),
				"fam_eligible_slots": PackedInt32Array(),
				"fam_child_slots": PackedInt32Array(),
				"fam_parent_slots": PackedInt32Array(),
				"death_slots": PackedInt32Array(),
				"beast_orphan_slots": PackedInt32Array(),
				"fade_slots": PackedInt32Array(),
				"waning_slots": PackedInt32Array(),
				"waning_lifespan": PackedFloat64Array(),
				"stage_up_slots": PackedInt32Array(),
				"breakthrough_slots": PackedInt32Array(),
				"new_bt_fate_slots": PackedInt32Array(),
				"new_bt_fate_realm": PackedInt32Array(),
				"new_bt_fate_ok": PackedByteArray(),
				"new_bt_fate_authored": PackedByteArray(),
				"reg_heads_flat": rh,
				"reg_np_heads_flat": rnh,
				"reg_pop_flat": rp,
				"sect_heads_flat": sh,
			}
		return {}

	var sc_arr := PackedFloat64Array([1.0 / 14.0])
	var fail_res: Dictionary = ticker._run_s2_people_native(
		r, start_year, 0, start_year * 4, 0.25, 1.0 / 14.0, sc_arr, 0.1, 0.05,
		tp_ctx, false, 0.5, 1.0, 1.0, 0.5, 2.0,
		tp_ctx.curve_lut as PackedFloat64Array, tp_ctx.q_cache as Dictionary, false, false, false,
		"4242", "", {}, [], null,
		ticker._geo_n_places, ticker._geo_n_sects, ticker._geo_n_regions,
		ticker._geo_sect_ids.size(), ticker._geo_reg_ids.size(), ticker._geo_sect_ids,
		false, [], PackedFloat64Array(), 0, db._person_slot,
		0.0, 34.0, null, mock_seg_fail
	)
	assert_eq(seg_calls[0], 2, "simulated segment 0 success then segment 1 failure")
	assert_false(bool(fail_res.get("ok", true)), "segment 2+ failure must never return ok: true")
	assert_eq(str(fail_res.get("error", "")), "s2_native_segment_failed", "explicit error code returned")
	assert_eq(int(fail_res.get("resume_idx", -1)), 1, "failed resume_idx propagated")

	# Segment 1 (seg_count == 0) empty return still fails cleanly.
	var seg0_fail: Dictionary = ticker._run_s2_people_native(
		r, start_year, 0, start_year * 4, 0.25, 1.0 / 14.0, sc_arr, 0.1, 0.05,
		tp_ctx, false, 0.5, 1.0, 1.0, 0.5, 2.0,
		tp_ctx.curve_lut as PackedFloat64Array, tp_ctx.q_cache as Dictionary, false, false, false,
		"4242", "", {}, [], null,
		ticker._geo_n_places, ticker._geo_n_sects, ticker._geo_n_regions,
		ticker._geo_sect_ids.size(), ticker._geo_reg_ids.size(), ticker._geo_sect_ids,
		false, [], PackedFloat64Array(), 0, db._person_slot,
		0.0, 34.0, null, func(_p: Dictionary) -> Dictionary: return {}
	)
	assert_false(bool(seg0_fail.get("ok", true)), "segment 0 failure returns ok: false")

	# 2. _settled_cache tracks hidden flips even at constant db.count("places").
	var settled_kinds: Array = Array(gd.world_gen().get("continent", {}).get("settled_kinds", []))
	var target_pl: Dictionary = {}
	for p in db.all("places"):
		if str(p.get("kind", "")) in settled_kinds and not bool(p.get("hidden", false)):
			target_pl = p
			break
	assert_false(target_pl.is_empty(), "found visible settled place")
	var target_pid: String = str(target_pl.id)
	var base_count: int = db.count("places")
	var s_vis: Dictionary = ticker._settled_places()
	assert_true((s_vis.places as Array).any(func(p): return str(p.id) == target_pid), "visible place in _settled_places")

	target_pl["hidden"] = true
	assert_eq(db.count("places"), base_count, "place count unchanged")
	var s_hid: Dictionary = ticker._settled_places()
	assert_false((s_hid.places as Array).any(func(p): return str(p.id) == target_pid), "hidden flip removes place from _settled_cache")

	target_pl["hidden"] = false
	var s_rev: Dictionary = ticker._settled_places()
	assert_true((s_rev.places as Array).any(func(p): return str(p.id) == target_pid), "unhide flip restores place to _settled_cache")

	# 3. S4b_beasts trace slot stays present between S4_admission and S5_duels per ADR-0014.
	var trace: Array = []
	ticker.trace_steps = trace
	ticker.tick(r, start_year, 0)
	ticker.trace_steps = null
	var i_s4: int = trace.find("S4_admission")
	var i_s4b: int = trace.find("S4b_beasts")
	var i_s5: int = trace.find("S5_duels")
	assert_true(i_s4 >= 0 and i_s4b == i_s4 + 1 and i_s5 == i_s4b + 1, "S4_admission -> S4b_beasts -> S5_duels order intact")


# --- AC-3: WorldDB settled_season int coercion, inheritance_index alive & _inh_by_master --------

func test_ac3_world_db_auction_int_inheritance_alive_and_tie_remove() -> void:
	# 1. "settled_season" coerced back to TYPE_INT after JSON round-trip.
	var db := WorldDB.new()
	db.put("auctions", {
		"id": "auc_1", "status": "settled", "fire_season": 10, "settled_season": 42,
		"lots": [{"item_id": "i1", "settled_season": 42}],
	})
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(db.to_dict()))
	var restored := WorldDB.from_dict(parsed)
	var auc_r: Dictionary = restored.get_record("auctions", "auc_1")
	assert_eq(typeof(auc_r["settled_season"]), TYPE_INT, "auction settled_season restored as TYPE_INT")
	assert_eq(auc_r["settled_season"], 42, "auction settled_season value preserved")
	assert_eq(typeof((auc_r["lots"] as Array)[0]["settled_season"]), TYPE_INT, "lot settled_season restored as TYPE_INT")

	# 2. Omitted "alive" defaults to true in cold inheritance_index, matching incremental put.
	var db_cold := WorldDB.new()
	db_cold.put("people", {"id": "p_m", "name": "Master"})
	db_cold.put("people", {"id": "p_d", "name": "Disciple", "master_id": "p_m"})
	var cold_ix: Dictionary = db_cold.inheritance_index()
	assert_true((cold_ix.by_master as Dictionary).has("p_m"), "cold inheritance_index includes person omitting alive")
	assert_eq((cold_ix.by_master["p_m"] as Array).size(), 1, "cold index has 1 disciple")

	var db_inc := WorldDB.new()
	db_inc.inheritance_index()
	db_inc.put("people", {"id": "p_m", "name": "Master"})
	db_inc.put("people", {"id": "p_d", "name": "Disciple", "master_id": "p_m"})
	assert_eq((db_inc.inheritance_index().by_master["p_m"] as Array).size(), 1, "incremental index matches cold build")

	# 3. Removing a su_do tie via db.remove("ties", tid) clears _inh_by_master cleanly.
	var db_tie := WorldDB.new()
	db_tie.put("people", {"id": "p1", "alive": true, "name": "p1"})
	db_tie.put("people", {"id": "p2", "alive": true, "name": "p2", "master_id": "p1"})
	db_tie.put("people", {"id": "p3", "alive": true, "name": "p3", "master_id": "p1"})
	db_tie.put("people", {"id": "p4", "alive": true, "name": "p4"})
	db_tie.add("ties", {"id": "t_sd1", "a": "p1", "b": "p2", "pin": {"su_do": "p1"}})
	db_tie.add("ties", {"id": "t_sd2", "a": "p1", "b": "p3", "pin": {"su_do": "p1"}})
	db_tie.add("ties", {"id": "t_kin", "a": "p1", "b": "p4", "pin": {"kin": true}})
	var inh: Dictionary = db_tie.inheritance_index()
	assert_eq((inh.by_master.get("p1", []) as Array).size(), 2, "two disciples indexed under master p1")

	db_tie.remove("ties", "t_kin")
	assert_eq((db_tie._inh_by_master.get("p1", []) as Array).size(), 2, "removing non-su_do tie preserves _inh_by_master")

	db_tie.remove("ties", "t_sd1")
	var rem_disciples: Array = db_tie._inh_by_master.get("p1", [])
	assert_eq(rem_disciples.size(), 1, "removing one su_do tie drops only that disciple")
	assert_eq(str((rem_disciples[0] as Dictionary).id), "p3", "remaining disciple is p3")

	db_tie.remove("ties", "t_sd2")
	assert_false(db_tie._inh_by_master.has("p1"), "removing last disciple leaves no empty orphan bucket")


# --- AC-4: Cache invalidation, keying, lazy_pv breakdowns & LandQi linh_mach_cu parity -----------

func test_ac4_talent_place_season_ctx_and_mutation_invalidations() -> void:
	var gd := TestFixtures.small_game_data()
	var db: WorldDB = TestFixtures.cached_small_world(4242)
	var db_id: int = db.get_instance_id()

	# 1. TalentPlace.season_ctx honors caller q_cache when non-null, and uses world cache when null.
	var custom_q := {}
	var ctx_custom: Dictionary = TalentPlace.season_ctx(gd, db, custom_q)
	assert_true(is_same(ctx_custom.q_cache, custom_q), "non-null q_cache is honored directly")
	TalentPlace.recompute(gd, db, custom_q, null, ctx_custom)
	assert_false(custom_q.is_empty(), "custom q_cache is populated by recompute")

	var ctx_world: Dictionary = TalentPlace.season_ctx(gd, db, null)
	assert_true(is_same(ctx_world.q_cache, TalentPlace._place_q_world[db_id]), "null q_cache uses _place_q_world[db_id]")

	# Warm _place_q_world and _place_q_arr_world.
	db.ensure_people_soa({"gd": gd})
	TalentPlace.place_q_packed(gd, db, ctx_world.q_cache as Dictionary)
	assert_true(TalentPlace._place_q_arr_world.has(db_id), "_place_q_arr_world warmed")

	# 2. MapWorks.build & MapWorks.upkeep fade invalidate place_q and sync works_prod.
	var held_place: Dictionary = {}
	var holder_char: Character = null
	for p in db.all("places"):
		if p.has("qi") and str(p.get("holder", "")) != "":
			var sid: String = str(p.holder)
			var sect: Dictionary = db.get_record("sects", sid)
			var lid: String = str(sect.get("leader_id", ""))
			if lid != "" and db.has_record("people", lid):
				var lrec: Dictionary = db.get_record("people", lid)
				if bool(lrec.get("alive", true)):
					held_place = p
					holder_char = Character.from_dict(lrec)
					holder_char.sect_id = sid
					holder_char.sect_rank = "tong_chu"
					break
	assert_false(held_place.is_empty(), "found held place for MapWorks test")
	var hpid: String = str(held_place.id)
	TalentPlace._place_q_world[db_id][hpid] = 999.0
	holder_char.linh_thach = 1000000
	holder_char.location_id = hpid
	for mat_el in ["kim", "moc", "thuy", "hoa", "tho"]:
		db.add("items", {"owner_id": holder_char.id, "kind": "material", "template": "tinh_thiet", "qty": 50, "rarity": 3, "element": mat_el, "resource_kind": "ore"})
	var build_res: Dictionary = MapWorks.build(gd, db, holder_char, held_place, "spirit_grove")
	assert_true(bool(build_res.get("ok", false)), "MapWorks.build succeeds: %s" % str(build_res.get("lines", [])))
	assert_false((TalentPlace._place_q_world[db_id] as Dictionary).has(hpid), "MapWorks.build invalidates place_q")

	# Test upkeep fade invalidates place_q and updates site.works_prod.
	if not held_place.has("site"):
		held_place["site"] = {"resource": "tinh_thiet", "kind": "ore", "base_output": 100.0, "reserve": 1000.0, "reserve_max": 1000.0, "worked": true, "works_prod": 0.0}
	if not held_place.qi.has("layer2"):
		held_place.qi["layer2"] = {}
	held_place.qi.layer2["worked_mine"] = {"level": 2, "unpaid": 1, "element": ""}
	held_place.site["works_prod"] = MapWorks.production_gain(gd, held_place.qi)
	var prod_before_fade: float = float(held_place.site["works_prod"])
	TalentPlace._place_q_world[db_id][hpid] = 888.0
	holder_char.linh_thach = 0
	MapWorks.upkeep(gd, db, holder_char)
	assert_false((TalentPlace._place_q_world[db_id] as Dictionary).has(hpid), "MapWorks.upkeep fade invalidates place_q")
	assert_true(float(held_place.site["works_prod"]) < prod_before_fade, "MapWorks.upkeep fade updates place.site.works_prod")

	# 3. MapChange.scar invalidates place_q.
	TalentPlace._place_q_world[db_id][hpid] = 777.0
	MapChange.scar(db, hpid, -0.1, {"hoa": 10.0}, 1, 0, "test")
	assert_false((TalentPlace._place_q_world[db_id] as Dictionary).has(hpid), "MapChange.scar invalidates place_q")

	# 4. Discovery.discover layer-3 activation invalidates place_q.
	var bl_place: Dictionary = {}
	for p in db.all("places"):
		if str(p.get("kind", "")) == "blessed_land":
			bl_place = p
			break
	if not bl_place.is_empty():
		var bl_id: String = str(bl_place.id)
		var slot_id: String = "slot_test_l3"
		var w_meta: Dictionary = db.get_record("world", "w_meta")
		if not w_meta.has("ledger"):
			w_meta["ledger"] = {}
		w_meta.ledger[slot_id] = {"place_id": bl_id, "kind": "blessed_small"}
		var target_l3: Dictionary = db.all("places")[0]
		var target_l3_id: String = str(target_l3.id)
		if not target_l3.has("qi"):
			target_l3["qi"] = {}
		target_l3.qi["layer3"] = [{"slot": slot_id, "name": "Test L3", "active": false, "push": {"hoa": 20.0}}]
		TalentPlace._place_q_world[db_id][target_l3_id] = 666.0
		var mk := MapKnowledge.new()
		Discovery.discover(gd, db, mk, holder_char, slot_id, 1, 0, "test")
		assert_false((TalentPlace._place_q_world[db_id] as Dictionary).has(target_l3_id), "Discovery.discover L3 activation invalidates place_q")

	# 5. CaveAbode._npc_ruin invalidates place_q and bumps places_version on reuse;
	#    geo_cache stays live with fresh-bake parity for non-producing ruins and invalidates when old_had_prod.
	var gd2 := TestFixtures.clone_game_data([], gd)
	var g1: ContinentGrid = CaveAbode._grid_for(gd)
	var g2: ContinentGrid = CaveAbode._grid_for(gd2)
	assert_false(is_same(g1, g2), "CaveAbode._grid_for keys separately per GameData instance")

	# Seed ruin_cap existing ruins to force reuse branch in _npc_ruin().
	var cap: int = int(CaveAbode.cfg(gd).get("ruin_cap", 40))
	var seed_place: Dictionary = db.find("places", func(p): return p.has("tile") and str(p.get("region_id", "")) != "")[0]
	var first_ruin_id: String = ""
	var second_ruin_id: String = ""
	for ri in cap:
		var rid: String = db.add("places", {
			"name": "Ruin %d" % ri, "kind": "abode", "npc_ruin": true, "ruin_season": ri,
			"region_id": str(seed_place.region_id), "tile": [0, 0],
			"qi": {"abode": {"state": "ruin", "grade": 3}},
		})
		if ri == 0:
			first_ruin_id = rid
		elif ri == 1:
			second_ruin_id = rid
	var cached_before: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, db)
	if WorldSimBackend.is_native_available():
		assert_true(WorldSimBackend._geo_cache.has(db_id), "geo_cache warmed before _npc_ruin")
	var places_ver_before: int = db.places_version()
	var geo_places_ver_before: int = db.geo_places_version()
	TalentPlace._place_q_world[db_id][first_ruin_id] = 555.0
	var dead_hermit := {"id": "p_hermit_ruin", "name": "Ẩn Sĩ", "location_id": str(seed_place.id)}
	var reused_id: String = CaveAbode._npc_ruin(gd, db, dead_hermit, 4, 999)
	assert_eq(reused_id, first_ruin_id, "oldest ruin reused at ruin_cap")
	assert_false((TalentPlace._place_q_world[db_id] as Dictionary).has(reused_id), "_npc_ruin reuse invalidates place_q")
	assert_eq(db.places_version(), places_ver_before + 1, "_npc_ruin non-prod reuse bumps places_version")
	assert_eq(db.geo_places_version(), geo_places_ver_before, "_npc_ruin non-prod reuse keeps geo_places_version unchanged")
	if WorldSimBackend.is_native_available():
		assert_true(WorldSimBackend._geo_cache.has(db_id), "_npc_ruin non-prod reuse preserves live geo_cache")
		var cached_after: Dictionary = WorldSimBackend.pack_world_geo_cached(gd, db)
		var fresh_after: Dictionary = WorldSimBackend.bake_world_geo(gd, db)
		assert_true(is_same(cached_before, cached_after), "_npc_ruin non-prod reuse returns cached geo bundle")
		assert_eq(
			int((cached_after["geo"] as RefCounted).call(&"get_province_count")),
			int((fresh_after["geo"] as RefCounted).call(&"get_province_count")),
			"retained geo_cache province count matches fresh bake after non-prod ruin reuse"
		)
		assert_eq(
			cached_after["terr_names"] as PackedStringArray,
			fresh_after["terr_names"] as PackedStringArray,
			"retained geo_cache terr_names matches fresh bake after non-prod ruin reuse"
		)
		assert_eq((cached_after["site_places"] as Array).size(), (fresh_after["site_places"] as Array).size(), "retained geo_cache site count matches fresh bake")
		assert_eq((cached_after["hs_places"] as Array).size(), (fresh_after["hs_places"] as Array).size(), "retained geo_cache herb_site count matches fresh bake")
		assert_eq((cached_after["loc_places"] as Array).size(), (fresh_after["loc_places"] as Array).size(), "retained geo_cache local count matches fresh bake")

	# Reusing a ruin that carries a producing-place key (old_had_prod == true) must still invalidate geo_cache.
	if cap >= 2 and second_ruin_id != "" and WorldSimBackend.is_native_available():
		var ruin2: Dictionary = db.peek_record("places", second_ruin_id)
		ruin2["local"] = {"ore": "", "s_top": 0.0, "herbs": []}
		WorldSimBackend.pack_world_geo_cached(gd, db)
		assert_true(WorldSimBackend._geo_cache.has(db_id), "geo_cache warmed before prod-tagged ruin reuse")
		var dead_hermit_2 := {"id": "p_hermit_ruin_2", "name": "Ẩn Sĩ II", "location_id": str(seed_place.id)}
		var reused_id_2: String = CaveAbode._npc_ruin(gd, db, dead_hermit_2, 4, 1000)
		assert_eq(reused_id_2, second_ruin_id, "second oldest ruin reused when tagged with local")
		assert_false(WorldSimBackend._geo_cache.has(db_id), "_npc_ruin reuse with old_had_prod invalidates WorldSimBackend geo_cache")


func test_ac4_great_projects_density_cache_manifest_di_lazy_pv_and_land_qi_parity() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("world", {"id": "w_meta", "seed": "20261204"})
	db.put("sects", {"id": "s1", "name": "S1", "kind": "great", "status": "active", "hq_place_id": "l1", "region_id": "r1"})
	db.put("regions", {"id": "r1", "name": "R1", "holder": "s1", "places": ["l1", "l2"]})
	db.put(Provinces.TABLE, {"id": "v1", "name": "V1", "kind": "settlement", "region_id": "r1", "seat_place": "l1", "places": ["l1", "l2"]})
	db.put("places", {
		"id": "l1", "continent_id": 5, "name": "Seat", "kind": "great_seat",
		"region_id": "r1", "province_id": "v1", "holder": "s1", "sect_id": "s1",
		"density": 1.4, "qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}},
	})
	# Synthetic peak whose ONLY eligibility for tinh_that is place_density_min (0.65).
	var peak := {
		"id": "l2", "continent_id": 99999, "name": "Peak", "kind": "peak",
		"region_id": "r1", "province_id": "v1", "holder": "s1",
		"density": 0.90, "elevation_km": 0.5, "famous": false,
		"qi": {"shares": {"moc": 20.0, "hoa": 20.0, "tho": 20.0, "kim": 20.0, "thuy": 20.0}, "variants": {}},
	}
	db.put("places", peak)
	var prov: Dictionary = db.get_record(Provinces.TABLE, "v1")

	# 1. Dynamic place_density_min re-evaluation after MapChange.scar.
	var elig_before: Array[String] = GreatProjects._eligible_kinds_cached(gd, db, peak, prov)
	assert_true(elig_before.has("tinh_that"), "peak with density 0.90 is eligible for tinh_that")
	MapChange.scar(db, "l2", -0.50, {}, 1, 0, "test_scar")
	assert_true(float(peak.density) < 0.65, "scar dropped peak density below 0.65")
	var elig_after: Array[String] = GreatProjects._eligible_kinds_cached(gd, db, peak, prov)
	assert_false(elig_after.has("tinh_that"), "scarred peak below place_density_min is no longer eligible")

	# 2. Injectable STAGE_MANIFEST_PATH loader seam without touching disk.
	var loader_calls: Array[String] = []
	var custom_loader := func(path: String) -> String:
		loader_calls.append(path)
		return JSON.stringify({"stages": [{"place": 999, "kind": "tinh_that", "stage": 1, "file": "virtual_stage_1.png", "tile": [12, 34], "size_tiles": 2.0}]})
	GreatProjects.set_stage_manifest_loader(custom_loader, "virtual://stages/manifest.json")
	var m_entry: Dictionary = GreatProjects.stage_manifest_entry(999, "tinh_that", 1)
	assert_eq(loader_calls, ["virtual://stages/manifest.json"], "injectable manifest path used without FileAccess")
	assert_eq(str(m_entry.get("file", "")), "virtual_stage_1.png", "injected manifest payload parsed")
	assert_eq(m_entry.get("tile", []), [12, 34], "injected manifest tile preserved")
	GreatProjects.reset_stage_manifest_cache()

	# 3. LandQi.land_match_total_ctx linh_mach_cu parity.
	db.put(GreatProjects.TABLE, {
		"id": "l1", "place_id": "l1", "kind": "linh_mach_cu", "province_id": "v1",
		"continent_id": 5, "founder_sect_id": "s1", "standing_state": GreatProjects.STANDING_INTACT,
		"stage": 3, "refinement": 4, "work_phase": GreatProjects.PHASE_IDLE,
		"vein_element": "hoa",
	})
	var c := TestFixtures.character({"hoa": 100.0})
	var mctx: Dictionary = LandQi.prepare_match_context(c, gd)
	var qi1: Dictionary = db.get_record("places", "l1").qi
	var m_bd: float = float(LandQi.land_match(c, gd, qi1, db, "l1").total)
	var m_tot: float = LandQi.land_match_total(c, gd, qi1, db, "l1")
	var m_ctx: float = LandQi.land_match_total_ctx(mctx, c, gd, qi1, db, "l1")
	assert_near(m_ctx, m_tot, 1e-12, "land_match_total_ctx matches land_match_total with linh_mach_cu")
	assert_near(m_ctx, m_bd, 1e-12, "land_match_total_ctx matches land_match.total with linh_mach_cu")
	var m_ctx_no_db: float = LandQi.land_match_total_ctx(mctx, c, gd, qi1)
	assert_true(m_ctx > m_ctx_no_db, "linh_mach_cu raises land_match_total_ctx when db & place_id provided")

	# 4. MapProduction._season_native lazy_pv == true keeps local.last_herbs & herb_site.by_good synced.
	var gd_mp := TestFixtures.small_game_data()
	var db_nat: WorldDB = TestFixtures.cached_small_world(4242)
	var db_gd: WorldDB = TestFixtures.cached_small_world(4242)
	var prev_force: bool = WorldSimBackend.force_gdscript
	WorldSimBackend.force_gdscript = false
	MapProduction.season(gd_mp, db_nat, true, false, null, true)
	WorldSimBackend.force_gdscript = true
	MapProduction.season(gd_mp, db_gd, true, false, null, false)
	WorldSimBackend.force_gdscript = prev_force
	for p_nat in db_nat.all("places"):
		var pid: String = str(p_nat.id)
		var p_gd: Dictionary = db_gd.get_record("places", pid)
		if p_nat.has("local"):
			assert_eq(p_nat.local.get("last_herbs", {}), p_gd.local.get("last_herbs", {}), "lazy_pv last_herbs matches GDScript at %s" % pid)
		if p_nat.has("herb_site"):
			assert_eq(p_nat.herb_site.get("by_good", {}), p_gd.herb_site.get("by_good", {}), "lazy_pv by_good matches GDScript at %s" % pid)


# --- Story 005 CaveAbode.npc_season PackedByteArray COW write-loss fix ---------------------------

func test_story005_cave_abode_npc_season_clears_dirty_purse_flags_both_paths() -> void:
	var gd := TestFixtures.small_game_data()
	var db_base: WorldDB = TestFixtures.cached_small_world(4242)
	# Ensure at least one loose NPC with a dirty purse and enough linh_thach to pay upkeep.
	var loose_id: String = ""
	for p in db_base.living():
		if str(p.get("sect_id", "")) == "" and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			loose_id = str(p.id)
			p["abode_grade"] = 2
			p["abode_unpaid"] = 0
			p["linh_thach"] = 5000.0
			break
	if loose_id == "":
		loose_id = db_base.add("people", {
			"name": "Tán Tu", "alive": true, "sect_id": "", "is_player": false, "is_beast": false,
			"realm_index": 0, "stage": 0, "abode_grade": 2, "abode_unpaid": 0, "linh_thach": 5000.0,
			"linh_can": {"elements": {"tho": 40.0}, "variants": {}, "road": {}},
		})
	var dump: Dictionary = db_base.to_dict(false)
	var prev_force: bool = WorldSimBackend.force_gdscript
	for use_gdscript in [false, true]:
		WorldSimBackend.force_gdscript = use_gdscript
		var db := WorldDB.from_dict(dump, true, true)
		db.ensure_person_slots()
		var sl: int = int(db._person_slot[loose_id])
		# Simulate deferred dirty purse update prior to CaveAbode.npc_season().
		var pbuf: PackedFloat64Array = db._purse_buf
		var pdirty: PackedByteArray = db._purse_dirty
		pbuf[sl] = 5000.0
		pdirty[sl] = 1
		db._purse_buf = pbuf
		db._purse_dirty = pdirty
		db._any_purse_dirty = true
		db.get_record("people", loose_id)["linh_thach"] = 1234.0   # stale dict value prior to dirty flush

		var money := MoneyLedger.new(db)
		money.open_season()
		var burned: float = CaveAbode.npc_season(gd, db, money, "8181", 10)
		assert_true(burned > 0.0, "loose NPC abode upkeep burned (gdscript=%s)" % str(use_gdscript))
		assert_eq(db._purse_dirty[sl], 0, "db._purse_dirty cleared without COW write-loss (gdscript=%s)" % str(use_gdscript))
		var lt_after: float = float(db.get_record("people", loose_id)["linh_thach"])
		db.flush_all_purses()
		assert_near(float(db.get_record("people", loose_id)["linh_thach"]), lt_after, 1e-6, "flush_all_purses does not restore burned stones (gdscript=%s)" % str(use_gdscript))
		var chk: Dictionary = money.season_check()
		assert_near(float(chk.gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 (gdscript=%s)" % str(use_gdscript))
	WorldSimBackend.force_gdscript = prev_force
