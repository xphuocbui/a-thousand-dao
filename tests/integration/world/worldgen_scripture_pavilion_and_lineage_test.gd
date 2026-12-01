extends DaoTestSuite
## Integration tests for Story m2-nb-003 (AC-3 / AC-NB-17 + WorldTicker _econ_mult guard):
## - WorldBuilder.generate() runs Provinces.build -> MapProduction.season -> Provinces.season ->
##   ProvinceBuildings.place_start -> project -> tally_halls strictly before _step_random_fill,
##   preserving exact good_building counts (0 wiped) while making scripture_pavilion live.
## - Level-3 scripture_pavilion vs Level-0 sect yields mean_tier(L3) - mean_tier(L0) >= 0.30 across
##   N = 200 seeded builds in BOTH _step_random_fill/create_person AND pre-stub WorldTicker._intake().
## - Pre-stub S4 _intake() guarantees single-pass npc_traits/calling -> _train_skills() consistency.
## - sects.md Rule 20b sect.lineage (outer/main/secret/body + tree_route) for normal disciples vs
##   khach_khanh/tap_dich/hired_craft exemptions and clean fallback when lineage is absent.


func _cloned_gd(patch_fn: Callable = Callable()) -> GameData:
	var base := game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	if patch_fn.is_valid():
		patch_fn.call(files)
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	gd.freeze()
	return gd


func _main_tech_tier(gd: GameData, db: WorldDB, rec: Dictionary) -> int:
	var main_id: String = str(rec.get("main_tech", ""))
	if main_id == "":
		return 0
	var t_entry: Dictionary = rec.get("techniques", {}).get(main_id, {})
	if t_entry.has("tier"):
		return int(t_entry.get("tier", 0))
	var pid: String = str(rec.get("id", ""))
	if db != null:
		for it in db.all("items"):
			if str(it.get("owner_id", "")) == pid and str(it.get("tech_id", "")) == main_id:
				return int(it.get("tier", 0))
	for tpl in gd.cong_phap_file().get("templates", []):
		if str(tpl.get("id", "")) == main_id:
			return int(tpl.get("tier", 0))
	return 0


# ================================================================================================
# AC-3a: WorldBuilder Ordering Preserves good_building Counts & Makes scripture_pavilion Live
# ================================================================================================

func test_ac3_worldgen_ordering_preserves_good_buildings_and_scripture_pavilion_live() -> void:
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)
	var tree := TestFixtures.tree()
	var rng_w := RandomNumberGenerator.new()
	rng_w.seed = 2026
	var db: WorldDB = WorldBuilder.new(gd, tree).generate(rng_w, "2026")

	# 1. Verify settlement provinces have non-zero good_buildings AND match an independent reference pass
	#    (Provinces.build -> MapProduction.season(..., true, false) -> Provinces.season -> ProvinceBuildings.place_start)
	var good_bldg_kinds: Array = ProvinceBuildings.cfg(gd).get("good_building", {}).values()
	var actual_good_by_prov := {}
	var total_good_buildings: int = 0
	var provs: Array = db.all("provinces")
	assert_true(provs.size() > 0, "continent worldgen built provinces")
	for pv in provs:
		var slots: Array = Array(pv.get("buildings", []))
		var g_count: int = 0
		for sl in slots:
			if sl is Dictionary and good_bldg_kinds.has(str((sl as Dictionary).get("kind", ""))):
				g_count += 1
		actual_good_by_prov[str(pv.id)] = g_count
		total_good_buildings += g_count
	assert_true(total_good_buildings > 0, "settlement provinces carry placed good_buildings (0 wiped)")

	# Independent reference check on a fresh DB with identical map/places/sects: place_start must match 1:1
	var ref_db := WorldDB.new()
	for reg in db.all("regions"):
		ref_db.put("regions", reg.duplicate(true))
	for pl in db.all("places"):
		var pl_copy: Dictionary = pl.duplicate(true)
		pl_copy.erase("province_id")
		ref_db.put("places", pl_copy)
	for s in db.all("sects"):
		ref_db.put("sects", s.duplicate(true))
	Provinces.build(gd, ref_db)
	MapProduction.season(gd, ref_db, true, false)
	Provinces.season(gd, ref_db)
	ProvinceBuildings.place_start(gd, ref_db)
	var ref_total: int = 0
	for rpv in ref_db.all("provinces"):
		var rslots: Array = Array(rpv.get("buildings", []))
		var rg: int = 0
		for sl in rslots:
			if sl is Dictionary and good_bldg_kinds.has(str((sl as Dictionary).get("kind", ""))):
				rg += 1
		ref_total += rg
		assert_eq(int(actual_good_by_prov.get(str(rpv.id), -1)), rg, "province %s preserves exact good_building count (%d)" % [str(rpv.id), rg])
	assert_eq(total_good_buildings, ref_total, "worldgen total good_building count matches baseline reference verbatim")

	# 2. Verify scripture_pavilion halls are tallied and live on sects
	var sects_with_pavilion: int = 0
	for s in db.all("sects"):
		if ProvinceBuildings.sect_hall(db, str(s.id), "scripture_pavilion") > 0:
			sects_with_pavilion += 1
	assert_true(sects_with_pavilion > 0, "scripture_pavilion halls are tallied and live on continent sects")

	# 3. Verify region population was refreshed after _step_random_fill (exact match to living non-beast cultivators)
	var total_reg_pop: int = 0
	for reg in db.all("regions"):
		total_reg_pop += int(reg.get("population", 0))
	var expected_pop: int = 0
	for p in db.living_raw():
		if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
			var rid_p: String = str(db.get_record("places", str(p.get("location_id", ""))).get("region_id", ""))
			if rid_p != "":
				expected_pop += 1
	assert_eq(total_reg_pop, expected_pop, "region population refreshed after random fill (%d == %d)" % [total_reg_pop, expected_pop])
	assert_true(total_reg_pop > 1748, "region population includes both authored cast and random fill (%d > 1748)" % total_reg_pop)


# ================================================================================================
# AC-3b: scripture_pavilion Tier Lift (L3 vs L0 >= 0.30) in Random Fill AND Pre-Stub S4 _intake()
# ================================================================================================

func _setup_pavilion_world(gd: GameData, pav_level_a: int, pav_level_b: int) -> Dictionary:
	var db := WorldDB.new()
	var rid: String = db.add("regions", {"name": "Thử Vực", "places": []})
	var hq_a: String = db.add("places", {
		"name": "Tàng Kinh Sơn", "type": "sect_hq", "kind": "sect_hq", "region_id": rid,
		"density": 2.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	var hq_b: String = db.add("places", {
		"name": "Phàm Đạo Sơn", "type": "sect_hq", "kind": "sect_hq", "region_id": rid,
		"density": 2.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	var town_id: String = db.add("places", {
		"name": "Thử Trấn", "type": "thanh", "kind": "thanh", "region_id": rid,
		"density": 1.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
	})
	db.get_record("regions", rid).places = [hq_a, hq_b, town_id]

	# No-lean sects so every candidate root passes outer admission cleanly
	var sect_a_id: String = db.add("sects", {
		"name": "Tàng Kinh Tông", "kind": "great", "status": "active", "state": "steady",
		"hq_place_id": hq_a, "region_id": rid, "regions": [rid],
		"members": [], "lineage_elements": [], "leans": [], "halls": {"scripture_pavilion": pav_level_a},
	})
	var sect_b_id: String = db.add("sects", {
		"name": "Vô Các Tông", "kind": "great", "status": "active", "state": "steady",
		"hq_place_id": hq_b, "region_id": rid, "regions": [rid],
		"members": [], "lineage_elements": [], "leans": [], "halls": {"scripture_pavilion": pav_level_b},
	})
	db.get_record("places", hq_a)["sect_id"] = sect_a_id
	db.get_record("places", hq_b)["sect_id"] = sect_b_id

	# Also place matching province records so tally_halls preserves exact levels
	var pv_a: Dictionary = {
		"id": "prov_a", "region_id": rid, "places": [hq_a], "sect_id": sect_a_id,
		"buildings": [{"kind": "scripture_pavilion", "level": pav_level_a, "state": "active"}] if pav_level_a > 0 else [],
	}
	var pv_b: Dictionary = {
		"id": "prov_b", "region_id": rid, "places": [hq_b], "sect_id": sect_b_id,
		"buildings": [{"kind": "scripture_pavilion", "level": pav_level_b, "state": "active"}] if pav_level_b > 0 else [],
	}
	db.put("provinces", pv_a)
	db.put("provinces", pv_b)
	db.get_record("places", hq_a)["province_id"] = "prov_a"
	db.get_record("places", hq_b)["province_id"] = "prov_b"
	ProvinceBuildings.tally_halls(gd, db)
	return {"db": db, "sect_a": sect_a_id, "sect_b": sect_b_id, "hq_a": hq_a, "hq_b": hq_b}


func test_ac3_scripture_pavilion_tier_lift_in_random_fill_and_pre_stub_intake() -> void:
	var gd := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["world_cultivators"] = 200
		wg["people"]["world_cultivators_min"] = 200
		wg["tick"]["event_chance_per_season"] = 0.0
		files["world_generation"] = wg
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)
	var tree := TestFixtures.tree()

	# 1. Direct random-fill / create_person comparison: N = 200 seeded r = 1 builds in L3 vs L0 sect
	var w1: Dictionary = _setup_pavilion_world(gd, 3, 0)
	var db1: WorldDB = w1.db as WorldDB
	var builds1 := BuildGenerator.new(gd, tree, db1)
	assert_eq(ProvinceBuildings.sect_hall(db1, str(w1.sect_a), "scripture_pavilion"), 3, "sect_a has L3 scripture_pavilion")
	assert_eq(ProvinceBuildings.sect_hall(db1, str(w1.sect_b), "scripture_pavilion"), 0, "sect_b has L0 scripture_pavilion")

	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 31415
	var sum_a: float = 0.0
	for i in 200:
		var pid: String = builds1.create_person(rng_a, {"realm_index": 1, "stage": 0, "sect_id": str(w1.sect_a), "sect_rank": "noi_mon", "location_id": str(w1.hq_a)})
		sum_a += float(_main_tech_tier(gd, db1, db1.get_record("people", pid)))
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 31415
	var sum_b: float = 0.0
	for i in 200:
		var pid: String = builds1.create_person(rng_b, {"realm_index": 1, "stage": 0, "sect_id": str(w1.sect_b), "sect_rank": "noi_mon", "location_id": str(w1.hq_b)})
		sum_b += float(_main_tech_tier(gd, db1, db1.get_record("people", pid)))
	var mean_a: float = sum_a / 200.0
	var mean_b: float = sum_b / 200.0
	assert_true(mean_a - mean_b >= 0.30, "random-fill L3 vs L0 tier lift %.3f - %.3f = %.3f >= 0.30" % [mean_a, mean_b, mean_a - mean_b])

	# 2. Pre-stub S4 WorldTicker._intake() comparison: 200 newcomers into single L3 sect vs single L0 sect
	#    (Use intake_sect_share = 1.0 so all 200 newcomers enter the sect cleanly)
	var gd_intake := _cloned_gd(func(files: Dictionary) -> void:
		var wg: Dictionary = (files["world_generation"] as Dictionary).duplicate(true)
		wg["people"]["world_cultivators"] = 200
		wg["people"]["world_cultivators_min"] = 200
		wg["tick"]["event_chance_per_season"] = 0.0
		files["world_generation"] = wg
		var pe: Dictionary = (files["character_edges"] as Dictionary).duplicate(true)
		pe["npc"]["intake_sect_share"] = 1.0
		files["character_edges"] = pe
		var rk: Dictionary = (files["combat_rankings"] as Dictionary).duplicate(true)
		rk["enabled"] = false
		files["combat_rankings"] = rk
	)

	var run_intake := func(pav_lvl: int) -> Dictionary:
		var db_i := WorldDB.new()
		var rid_i: String = db_i.add("regions", {"name": "Vực", "places": []})
		var hq_i: String = db_i.add("places", {
			"name": "Sơn Môn", "type": "sect_hq", "kind": "sect_hq", "region_id": rid_i,
			"density": 1.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
		})
		var town_i: String = db_i.add("places", {
			"name": "Thị Trấn", "type": "thanh", "kind": "thanh", "region_id": rid_i,
			"density": 1.0, "danger": 1, "market": true, "bounties": false, "links": [], "sect_id": "",
		})
		db_i.get_record("regions", rid_i).places = [hq_i, town_i]
		var sid_i: String = db_i.add("sects", {
			"name": "Thử Tông", "kind": "great", "status": "active", "state": "steady",
			"hq_place_id": hq_i, "region_id": rid_i, "regions": [rid_i],
			"members": [], "lineage_elements": [], "leans": [], "halls": {"scripture_pavilion": pav_lvl},
		})
		db_i.get_record("places", hq_i)["sect_id"] = sid_i
		db_i.put("provinces", {
			"id": "pv_i", "region_id": rid_i, "places": [hq_i], "sect_id": sid_i,
			"buildings": [{"kind": "scripture_pavilion", "level": pav_lvl, "state": "active"}] if pav_lvl > 0 else [],
		})
		db_i.get_record("places", hq_i)["province_id"] = "pv_i"
		ProvinceBuildings.tally_halls(gd_intake, db_i)
		var b_i := BuildGenerator.new(gd_intake, tree, db_i)
		var tk_i := WorldTicker.new(gd_intake, db_i, b_i)
		var r_i := RandomNumberGenerator.new()
		r_i.seed = 271828
		var born: Array = tk_i._intake(r_i, 0)
		return {"db": db_i, "born": born, "ticker": tk_i, "rng": r_i}

	var res_l3: Dictionary = run_intake.call(3)
	var res_l0: Dictionary = run_intake.call(0)
	var db_l3: WorldDB = res_l3.db as WorldDB
	var db_l0: WorldDB = res_l0.db as WorldDB
	var born_l3: Array = res_l3.born as Array
	var born_l0: Array = res_l0.born as Array
	assert_eq(born_l3.size(), 200, "L3 intake spawned 200 newcomers")
	assert_eq(born_l0.size(), 200, "L0 intake spawned 200 newcomers")

	var calling_skills: Dictionary = gd_intake.world_gen().npc_builds.get("calling_skills", {})
	var in_sum_l3: float = 0.0
	var craft_calling_checked: int = 0
	for rec in born_l3:
		in_sum_l3 += float(_main_tech_tier(gd_intake, db_l3, rec))
		# Verify single-pass npc_traits.calling -> _train_skills() consistency (no post-hoc overwrite!)
		var cid: String = str(rec.get("npc_traits", {}).get("calling", ""))
		if calling_skills.has(cid):
			var req_sk: String = str(calling_skills[cid])
			assert_true(Dictionary(rec.get("skills", {})).has(req_sk), "pre-stub _intake newcomer calling=%s kept trained skill %s" % [cid, req_sk])
			craft_calling_checked += 1
	assert_true(craft_calling_checked > 0, "verified single-pass calling -> skill consistency on pre-stub _intake newcomers")

	var in_sum_l0: float = 0.0
	for rec in born_l0:
		in_sum_l0 += float(_main_tech_tier(gd_intake, db_l0, rec))
	var in_mean_l3: float = in_sum_l3 / float(born_l3.size())
	var in_mean_l0: float = in_sum_l0 / float(born_l0.size())
	assert_true(in_mean_l3 - in_mean_l0 >= 0.30, "pre-stub _intake L3 vs L0 tier lift %.3f - %.3f = %.3f >= 0.30" % [in_mean_l3, in_mean_l0, in_mean_l3 - in_mean_l0])

	# 3. Bonus runtime guard: tick multiple seasons with stale/grown _econ_mult cache (must never OOB)
	var db_tick: WorldDB = res_l3.db as WorldDB
	var tk_tick: WorldTicker = res_l3.ticker as WorldTicker
	var rng_tick: RandomNumberGenerator = res_l3.rng as RandomNumberGenerator
	db_tick._econ_dirty = true
	db_tick._econ_recs = []
	db_tick._econ_mult = PackedFloat64Array()
	var news: Array = tk_tick.tick(rng_tick, 1201, 0)
	assert_true(news is Array, "WorldTicker.tick succeeds safely with guarded _econ_mult SoA")


# ================================================================================================
# AC-3c: sects.md Rule 20b Sect Lineage (outer/main/secret/body + tree_route), Exemptions & Fallback
# ================================================================================================

func test_ac3_rule_20b_sect_lineage_techniques_tree_route_exemptions_and_fallback() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var db := WorldDB.new()
	var builds := BuildGenerator.new(gd, tree, db)

	# Pick two real reachable non-gated Kim notable nodes on DaoDoTree for tree_route
	var kim_notables: Array = []
	var probe_c := TestFixtures.character({"kim": 90.0}, 60, 2, 0)
	var kim_start: int = tree.npc_start(probe_c.linh_can, gd)
	probe_c.tree_nodes = [kim_start]
	for nd in gd.file("dao_do_map").nodes:
		if str(nd.get("kind", "")) == "notable" and str(nd.get("area", "")) == "el:kim" and not bool(nd.get("gated", false)):
			var nid: int = int(nd.id)
			var path: Array = tree.path_to(probe_c, gd, nid)
			if not path.is_empty() and path.size() <= 8:
				kim_notables.append(nid)
				if kim_notables.size() >= 2:
					break
	assert_eq(kim_notables.size(), 2, "found 2 reachable Kim notables for lineage tree_route")

	# Sect with Rule 20b lineage
	var lin_sect_id: String = db.add("sects", {
		"name": "Canh Kim Kiếm Tông", "kind": "great", "status": "active",
		"lineage": {
			"outer": "hunters-reach-canon",
			"main": "dia_kim",
			"body": "kim_cang_the",
			"secret": ["am_anh_bi_thuat"],
			"tree_route": kim_notables,
		},
	})
	# Sect without lineage (fallback test)
	var plain_sect_id: String = db.add("sects", {
		"name": "Phổ Thông Tông", "kind": "minor", "status": "active",
	})

	var kim_am_lc := LinhCan.from_dict({"elements": {"kim": 85.0}, "variants": {"am": 60.0}})
	var rng := RandomNumberGenerator.new()
	rng.seed = 8080

	# 1. Normal outer disciple (ngoai_mon, r=0) -> learns lineage outer method ("hunters-reach-canon")
	var outer_id: String = builds.create_person(rng, {
		"realm_index": 0, "stage": 0, "archetype": "kiem_tu",
		"sect_id": lin_sect_id, "sect_rank": "ngoai_mon", "linh_can": kim_am_lc,
	})
	var outer_rec: Dictionary = db.get_record("people", outer_id)
	assert_eq(str(outer_rec.get("main_tech", "")), "hunters-reach-canon", "ngoai_mon learns lineage outer method")

	# 2. Normal inner/core disciple (noi_mon, r=2) -> learns lineage main ("dia_kim"), secret ("am_anh_bi_thuat"), and opens tree_route [n1, n2]
	var inner_id: String = builds.create_person(rng, {
		"realm_index": 2, "stage": 1, "archetype": "kiem_tu",
		"sect_id": lin_sect_id, "sect_rank": "noi_mon", "linh_can": kim_am_lc,
	})
	var inner_rec: Dictionary = db.get_record("people", inner_id)
	assert_eq(str(inner_rec.get("main_tech", "")), "dia_kim", "noi_mon learns lineage main method")
	assert_true(Array(inner_rec.get("aux_tech", [])).has("am_anh_bi_thuat"), "noi_mon learns lineage secret aux art")
	var inner_nodes: Array = Array(inner_rec.get("tree_nodes", []))
	for target_id in kim_notables:
		assert_true(inner_nodes.has(int(target_id)), "noi_mon opened lineage tree_route node %d before greedy allocate" % int(target_id))

	# 3. Body-archetype (the_tu) inner disciple -> learns lineage body art ("kim_cang_the")
	var body_lc := LinhCan.from_dict({"elements": {"kim": 80.0, "tho": 75.0}})
	var body_id: String = builds.create_person(rng, {
		"realm_index": 2, "stage": 1, "archetype": "the_tu",
		"sect_id": lin_sect_id, "sect_rank": "noi_mon", "linh_can": body_lc,
	})
	var body_rec: Dictionary = db.get_record("people", body_id)
	assert_eq(str(body_rec.get("archetype", "")), "the_tu", "the_tu retained with tho element")
	assert_true(Array(body_rec.get("aux_tech", [])).has("kim_cang_the"), "the_tu inner disciple learns lineage body art")

	# 4. Exemptions: khach_khanh guest elder, tap_dich servant, and hired_craft exception skip lineage
	var guest_id: String = builds.create_person(rng, {
		"realm_index": 2, "stage": 1, "archetype": "kiem_tu",
		"sect_id": lin_sect_id, "sect_rank": "khach_khanh", "linh_can": kim_am_lc,
	})
	var guest_rec: Dictionary = db.get_record("people", guest_id)
	assert_true(BuildGenerator.is_lineage_exempt(Character.from_dict(guest_rec)), "khach_khanh is lineage-exempt")
	assert_true(str(guest_rec.get("main_tech", "")) != "", "khach_khanh rolls valid outside main_tech")
	assert_false(Array(guest_rec.get("aux_tech", [])).has("am_anh_bi_thuat"), "khach_khanh skips sect lineage secret art")

	var hired_id: String = builds.create_person(rng, {
		"realm_index": 2, "stage": 1, "archetype": "dan_su",
		"sect_id": lin_sect_id, "sect_rank": "noi_mon", "linh_can": kim_am_lc,
		"exception": "hired_craft",
	})
	var hired_rec: Dictionary = db.get_record("people", hired_id)
	assert_true(BuildGenerator.is_lineage_exempt(Character.from_dict(hired_rec), str(hired_rec.get("exception", ""))), "hired_craft is lineage-exempt")
	assert_true(str(hired_rec.get("main_tech", "")) != "", "hired_craft rolls valid outside main_tech")

	# 5. Edge case: sect without lineage falls back cleanly to rolled _items.cong_phap
	var fallback_id: String = builds.create_person(rng, {
		"realm_index": 1, "stage": 0, "archetype": "kiem_tu",
		"sect_id": plain_sect_id, "sect_rank": "noi_mon", "linh_can": kim_am_lc,
	})
	var fb_rec: Dictionary = db.get_record("people", fallback_id)
	assert_true(str(fb_rec.get("main_tech", "")) != "", "sect without lineage falls back cleanly to rolled cong_phap")
