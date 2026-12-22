extends DaoTestSuite
## Wave 1 Lane W1-D verification suite (2026-12-14 Gameplay & Game Feel Polish Campaign):
## - T1-06: temper_elevate Masterwork Art parity (G2->G3 rolls base-matched art; G3->G4 upgrades
##          part_common -> part_authored), base-matched art pools for all 32 artifact bases,
##          Mode-A Masterwork Art Re-Attunement, and T0-T2 Unbound fuel rate smoothing (0.58 vs 0.85).
## - T1-06: Zero dead `than_thuc_cost_pct` in dao_do_side_trees.json & dao.json, plus Named Item
##          not_run/lore_only audit helper (`ItemFactory.audit_item_effects` / `audit_all_named_not_run`).
## - T2-06: Zero `K` Way capstones left `not_run: true` in combat_effects.json; all 19 upgraded
##          capstones compile cleanly in EffectCompiler, Everything Carried Is Self-Made applies
##          sheet_from in StatSheet, and Heaven's Craftsmanship grants +1 forged grade in Refinery.
## - T2-06: Rolled artifact affixes expanded (10 -> 24, jewelry-capable offensive/sustain/companion
##          lines) with gentle tier scaling (1.0x at T0 -> 1.8x at T4, strictly below Named peaks).
## - P2-3 / P2-5: 3 Thien-tier (T3) Body manuals (EN/VI l10n), 19 upgraded Cluster Mastery options
##          (1 per group, conversions & enablers with 3-path StatSheet parity & tag propagation),
##          and LLM-reference cleanup in character_attributes.json.


func _assert_near(actual: float, expected: float, eps: float, msg: String) -> void:
	assert_true(
		absf(actual - expected) <= eps,
		"%s (actual=%.6f expected=%.6f eps=%.6f)" % [msg, actual, expected, eps]
	)


func _rng(seed_val: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	return r


func _make_refiner(opts: Dictionary = {}) -> Character:
	var c := Character.new()
	c.id = str(opts.get("id", "refiner_w1d"))
	c.name = str(opts.get("name", "Refiner"))
	c.birth_mode = "thien_dinh"
	c.realm_index = int(opts.get("realm_index", 3))
	c.linh_thach = int(opts.get("linh_thach", 5000000))
	c.thien_phu = {
		"ngo_tinh": int(opts.get("ngo_tinh", 60)),
		"khi_van": int(opts.get("khi_van", 50)),
	}
	c.linh_can = LinhCan.new()
	var elems: Dictionary = opts.get("elements", {"hoa": 60.0, "kim": 60.0})
	for e in elems:
		c.linh_can.elements[str(e)] = float(elems[e])
	c.linh_can.recompute_derived(game_data())
	c.skills = {"luyen_khi": {"level": int(opts.get("luyen_khi", 7)), "xp": 0.0}}
	c.home_id = str(opts.get("home_id", "abode_w1d"))
	c.location_id = c.home_id
	return c


func _setup_world_with_abode(c: Character, furnace_lv: int = 4) -> WorldDB:
	var db := WorldDB.new()
	db.put("places", {
		"id": c.home_id,
		"name": "Refining Abode",
		"kind": "abode",
		"owner_id": c.id,
		"market": true,
		"qi": {
			"shares": {},
			"layer1": {
				c.id: {
					"earth_fire_furnace": {"level": furnace_lv, "unpaid": 0, "element": ""},
				},
			},
			"abode": {
				"owner": c.id,
				"grade": 4,
				"unpaid": 0,
				"pending": 0,
				"state": "open",
				"order": ["w:earth_fire_furnace"],
				"dormant": [],
			},
		},
	})
	return db


func _add_material(db: WorldDB, items: ItemFactory, owner_id: String, tpl: String, qty: int) -> String:
	var rec: Dictionary = items.material(tpl, qty)
	rec["owner_id"] = owner_id
	return db.add("items", rec)


# --- 1. Base-Matched Masterwork Art Pools (all 32 artifact bases) ---------------------------------

func test_masterwork_art_pools_cover_all_32_bases_with_archetype_matching() -> void:
	var gd: GameData = game_data()
	var items := ItemFactory.new(gd)
	var bases: Array = Array(gd.file("items_artifacts").get("bases", []))
	assert_eq(bases.size(), 32, "expected 32 artifact bases")

	for raw_b in bases:
		var bdef: Dictionary = raw_b as Dictionary
		var bid: String = str(bdef.get("id", ""))
		if float(bdef.get("attack", 0.0)) <= 0.0 and float(bdef.get("defense", 0.0)) <= 0.0:
			continue
		for elem in ["kim", "moc", "thuy", "hoa", "tho"]:
			var pool3: Array = items.masterwork_art_pool(bid, elem, 3)
			var pool4: Array = items.masterwork_art_pool(bid, elem, 4)
			assert_true(pool3.size() >= 1, "base '%s' elem '%s' G3 pool non-empty" % [bid, elem])
			assert_true(pool4.size() >= 1, "base '%s' elem '%s' G4 pool non-empty" % [bid, elem])
			for art_id in pool4:
				assert_eq(
					items.art_source(str(art_id)),
					"part_authored",
					"G4 pool art '%s' for base '%s' must be part_authored" % [str(art_id), bid]
				)

	# Spot-check distinct weapon archetypes match their combat_library tags.
	var sword_pool: Array = items.masterwork_art_pool("phi_kiem", "hoa", 3)
	assert_true(sword_pool.size() >= 1, "phi_kiem fire G3 pool non-empty")
	for aid in sword_pool:
		assert_true(items.art_tags(str(aid)).has("sword"), "phi_kiem art '%s' has tag 'sword'" % str(aid))

	var bow_pool: Array = items.masterwork_art_pool("cung", "kim", 3)
	assert_true(bow_pool.size() >= 1, "cung metal G3 pool non-empty")
	for aid in bow_pool:
		var tags: Array = items.art_tags(str(aid))
		assert_true(tags.has("bow") or tags.has("pierce"), "cung art '%s' has bow/pierce tag" % str(aid))

	var staff_pool: Array = items.masterwork_art_pool("con", "tho", 3)
	assert_true(staff_pool.size() >= 1, "con earth G3 pool non-empty")
	for aid in staff_pool:
		assert_true(items.art_tags(str(aid)).has("staff"), "con art '%s' has tag 'staff'" % str(aid))

	var cam_pool: Array = items.masterwork_art_pool("cam", "thuy", 3)
	assert_true(cam_pool.size() >= 1, "cam water G3 pool non-empty")
	for aid in cam_pool:
		var tags: Array = items.art_tags(str(aid))
		assert_true(tags.has("song") or tags.has("echo"), "cam art '%s' has song/echo tag" % str(aid))

	var shield_pool: Array = items.masterwork_art_pool("thuan", "tho", 3)
	assert_true(shield_pool.size() >= 1, "thuan earth G3 pool non-empty")
	for aid in shield_pool:
		var tags: Array = items.art_tags(str(aid))
		assert_true(
			tags.has("ward") or tags.has("body") or tags.has("stance"),
			"thuan art '%s' has ward/body/stance tag" % str(aid)
		)


# --- 2. temper_elevate Masterwork Art Parity & Mode-A Re-Attunement & T0-T2 Fuel Smoothing --------

func test_temper_elevate_rolls_g3_masterwork_art_and_upgrades_g4_to_authored() -> void:
	var gd: GameData = game_data()
	var items := ItemFactory.new(gd)
	var c := _make_refiner({"realm_index": 3, "luyen_khi": 7})
	var db := _setup_world_with_abode(c, 4)
	var ref := Refinery.new(gd, db, items)
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())

	# Build a Grade 2 Tier 2 Phi Kiem (no masterwork art yet).
	var sword: Dictionary = items.artifact(_rng(101), 2, 2, "hoa", "phi_kiem")
	sword["owner_id"] = c.id
	sword["arts"] = []
	var item_id: String = db.add("items", sword)

	# Stock plenty of rarity-3 metal & fire materials for Tier 2 elevation.
	_add_material(db, items, c.id, "han_thiet", 200)
	_add_material(db, items, c.id, "dia_hoa_tinh", 200)

	# Elevate Grade 2 -> Grade 3: must roll a sword-tagged masterwork art.
	var res3: Dictionary = ref.temper_elevate(c, sheet, _rng(20261214), item_id, {"furnace_level_eff": 4})
	assert_true(bool(res3.ok), "G2->G3 temper_elevate succeeds: %s" % str(res3))
	assert_eq(int(res3.grade), 3, "elevated to grade 3")
	var after3: Dictionary = db.get_record("items", item_id)
	var arts3: Array = Array(after3.get("arts", []))
	assert_eq(arts3.size(), 1, "G2->G3 temper_elevate grants a masterwork art")
	var art3: String = str(arts3[0])
	assert_true(items.art_tags(art3).has("sword"), "G3 elevated phi_kiem art '%s' matches sword tag" % art3)
	assert_eq(str(res3.get("masterwork_art", "")), art3, "result returns masterwork_art")

	# Force a part_common sword art on Grade 3, then elevate Grade 3 -> Grade 4:
	# must upgrade part_common -> part_authored while keeping bound: true.
	var common_sword := ""
	for aid in items.masterwork_art_pool("phi_kiem", "hoa", 3):
		if items.art_source(str(aid)) == "part_common":
			common_sword = str(aid)
			break
	if common_sword != "":
		after3["arts"] = [common_sword]
		db.put("items", after3)
		var res4: Dictionary = ref.temper_elevate(c, sheet, _rng(20261215), item_id, {"furnace_level_eff": 4})
		assert_true(bool(res4.ok), "G3->G4 temper_elevate succeeds: %s" % str(res4))
		assert_eq(int(res4.grade), 4, "elevated to grade 4")
		var after4: Dictionary = db.get_record("items", item_id)
		var arts4: Array = Array(after4.get("arts", []))
		assert_eq(arts4.size(), 1, "G4 retains 1 masterwork art")
		assert_eq(
			items.art_source(str(arts4[0])),
			"part_authored",
			"G3->G4 upgrades part_common '%s' -> part_authored '%s'" % [common_sword, str(arts4[0])]
		)
		assert_true(bool(after4.get("bound", false)), "elevated gear remains bound")

	# 0/0 jewelry stays art-free even when elevated to Grade 3.
	var ring: Dictionary = items.artifact(_rng(102), 2, 2, "kim", "nhan")
	ring["owner_id"] = c.id
	var ring_id: String = db.add("items", ring)
	var res_r: Dictionary = ref.temper_elevate(c, sheet, _rng(20261216), ring_id, {"furnace_level_eff": 4})
	assert_true(bool(res_r.ok), "jewelry G2->G3 temper_elevate succeeds: %s" % str(res_r))
	assert_eq(Array(db.get_record("items", ring_id).get("arts", [])).size(), 0, "0/0 jewelry remains art-free")


func test_mode_a_masterwork_art_reattunement_and_unbound_fuel_smoothing() -> void:
	var gd: GameData = game_data()
	var items := ItemFactory.new(gd)
	var c := _make_refiner({"realm_index": 3, "luyen_khi": 7})
	var db := _setup_world_with_abode(c, 4)
	var ref := Refinery.new(gd, db, items)
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())

	# Fuel rate smoothing: 0.58 for T0-T2 Unbound, 0.85 for T3-T4.
	_assert_near(ref.unbound_fuel_rate(0), 0.58, 1e-6, "T0 unbound fuel rate == 0.58")
	_assert_near(ref.unbound_fuel_rate(1), 0.58, 1e-6, "T1 unbound fuel rate == 0.58")
	_assert_near(ref.unbound_fuel_rate(2), 0.58, 1e-6, "T2 unbound fuel rate == 0.58")
	_assert_near(ref.unbound_fuel_rate(3), 0.85, 1e-6, "T3 unbound fuel rate == 0.85")
	_assert_near(ref.unbound_fuel_rate(4), 0.85, 1e-6, "T4 unbound fuel rate == 0.85")
	var f_t2: int = ref.custom_fuel_from_inputs("phi_kiem", 2, false, 5, 3.0, 1.0, 0.0, 0)
	var f_t2_old_equiv: int = roundi(float(f_t2) * (0.85 / 0.58))
	assert_true(f_t2 < f_t2_old_equiv, "T2 unbound fuel strictly lower than old 0.85 rate")

	# Prepare a bound Grade 3 Phi Kiem with an existing art, plus rarity-3 materials.
	var sword: Dictionary = items.artifact(_rng(201), 2, 3, "hoa", "phi_kiem")
	sword["owner_id"] = c.id
	sword["bound"] = true
	var sword_pool: Array = items.masterwork_art_pool("phi_kiem", "hoa", 3)
	assert_true(sword_pool.size() >= 2, "phi_kiem fire G3 pool has >= 2 arts for swap test")
	var start_art: String = str(sword_pool[0])
	sword["arts"] = [start_art]
	var sword_id: String = db.add("items", sword)
	var stored_sword: Dictionary = db.get_record("items", sword_id)
	var orig_affixes: Array = Array(stored_sword.get("affixes", [])).duplicate(true)
	var orig_value: int = int(stored_sword.get("value", 0))
	_add_material(db, items, c.id, "han_thiet", 200)
	_add_material(db, items, c.id, "dia_hoa_tinh", 200)

	var ck: Dictionary = ref.check_reattune_art(c, sword_id, sheet, {"furnace_level_eff": 4})
	assert_true(bool(ck.ok), "check_reattune_art passes for bound G3 sword: %s" % str(ck))
	assert_true(int(ck.fuel) > 0, "reattune charges positive fuel")

	var res: Dictionary = ref.reattune_masterwork_art(c, sheet, _rng(424242), sword_id, {"furnace_level_eff": 4})
	assert_true(bool(res.ok), "reattune_masterwork_art succeeds: %s" % str(res))
	var updated: Dictionary = db.get_record("items", sword_id)
	assert_eq(Array(updated.get("affixes", [])), orig_affixes, "reattune preserves affixes")
	assert_eq(int(updated.get("value", 0)), orig_value, "reattune preserves value")
	assert_true(bool(updated.get("bound", false)), "reattune preserves bound flag")
	var new_art: String = str(Array(updated.get("arts", []))[0])
	assert_true(items.art_tags(new_art).has("sword"), "reattuned phi_kiem art '%s' has sword tag" % new_art)
	assert_true(new_art != start_art, "reattune replaces old art when pool has >= 2 arts")

	# Refusals: Grade < 3 and 0/0 jewelry must be refused cleanly.
	var low_sword: Dictionary = items.artifact(_rng(202), 2, 2, "hoa", "phi_kiem")
	low_sword["owner_id"] = c.id
	var low_id: String = db.add("items", low_sword)
	var ck_low: Dictionary = ref.check_reattune_art(c, low_id, sheet)
	assert_false(bool(ck_low.ok), "G2 sword refused for reattune")
	assert_eq(str(ck_low.code), "grade_too_low", "G2 refusal code")

	var ring: Dictionary = items.artifact(_rng(203), 2, 3, "kim", "nhan")
	ring["owner_id"] = c.id
	var ring_id: String = db.add("items", ring)
	var ck_ring: Dictionary = ref.check_reattune_art(c, ring_id, sheet)
	assert_false(bool(ck_ring.ok), "0/0 jewelry refused for reattune")
	assert_eq(str(ck_ring.code), "zero_stat_jewellery", "jewelry refusal code")


# --- 3. Zero Dead `than_thuc_cost_pct` & Named Item `not_run` Audit Helper ------------------------

func test_zero_dead_than_thuc_cost_pct_and_named_item_audit() -> void:
	var gd: GameData = game_data()

	# Check dao_do_side_trees.json has zero than_thuc_cost_pct.
	var side_raw: Dictionary = gd.file("dao_do_side_trees")
	var templates: Dictionary = side_raw.get("templates", {}) as Dictionary
	var blade_apex_stats: Array = []
	var vessel_g2_stats: Array = []
	for tid in templates:
		var tree_d: Dictionary = templates[tid] as Dictionary
		for raw_n in Array(tree_d.get("nodes", [])):
			var nd: Dictionary = raw_n as Dictionary
			var nid: String = str(nd.get("id", ""))
			for raw_m in Array(nd.get("mods", [])):
				var m: Dictionary = raw_m as Dictionary
				var st: String = str(m.get("stat", ""))
				assert_true(st != "than_thuc_cost_pct", "side_tree %s:%s clean" % [tid, nid])
				if tid == "item_blade" and nid == "apex":
					blade_apex_stats.append(st)
				if tid == "item_vessel" and nid == "grace_2":
					vessel_g2_stats.append(st)
	assert_true(blade_apex_stats.has("art_cost_pct"), "item_blade:apex grants art_cost_pct")
	assert_true(vessel_g2_stats.has("than_thuc_pct"), "item_vessel:grace_2 grants than_thuc_pct")

	# Check dao.json has zero than_thuc_cost_pct in theme_stats or mods_pack.
	for raw_w in Array(gd.file("dao").get("ways", [])):
		var w: Dictionary = raw_w as Dictionary
		var wid: String = str(w.get("id", ""))
		assert_false(Array(w.get("theme_stats", [])).has("than_thuc_cost_pct"), "way '%s' theme_stats clean" % wid)
		assert_false(str(w.get("mods_pack", "")).contains("than_thuc_cost_pct"), "way '%s' mods_pack clean" % wid)

	# Named Item audit helper classifies lore_only vs not_run cleanly.
	var flagged: Array = ItemFactory.audit_all_named_not_run(gd)
	assert_true(flagged.size() >= 2, "audit_all_named_not_run finds flagged named items")
	var found_not_run: Array = []
	for entry in flagged:
		var d: Dictionary = entry as Dictionary
		for eff in Array(d.get("not_run", [])):
			found_not_run.append(str(eff))
	assert_true(found_not_run.has("The Dipper Guides"), "flags The Dipper Guides as not_run")
	assert_true(found_not_run.has("Compass Sense"), "flags Compass Sense as not_run")


# --- 4. All 19 `K` Way Capstones Live, Compile Cleanly & Wire Gameplay Hooks ----------------------

func test_all_k_way_capstones_live_and_compile_cleanly() -> void:
	var gd: GameData = game_data()
	var ways: Array = Array(gd.file("dao").get("ways", []))
	var effects_raw: Dictionary = gd.file("combat_effects").get("effects", {}) as Dictionary
	var k := CombatConstants.from_game_data(gd)
	var ec := EffectCompiler.new(k)

	var upgraded_19 := [
		"Every Pill Is Perfect",
		"Lineage Blessing",
		"Cultivated among Mortals",
		"Every Bond a Root",
		"Bloodline Sovereign",
		"Heaven's Gambler",
		"Living Arsenal",
		"Everything Carried Is Self-Made",
		"Heaven's Craftsmanship",
		"Hands Stained with Ink",
		"Heaven's Secret",
		"Rewrite Fate",
		"The Avatar Walks",
		"The Student Surpasses You",
		"Ask and Be Answered",
		"The Faith Never Fades",
		"Wondrous Hand",
		"Wanderer of Heaven and Earth",
		"Carefree Immortal",
	]

	# Global invariant: ZERO K-node capstones across all 301 Ways remain not_run: true.
	var dead_capstones: Array = []
	var checked_k_count: int = 0
	for raw_w in ways:
		var w_raw: Dictionary = raw_w as Dictionary
		var wid: String = str(w_raw.get("id", ""))
		for nd_raw in DaoWay.way_nodes(gd, wid):
			var nd: Dictionary = nd_raw as Dictionary
			if str(nd.get("effect_tier", "")) != "keystone":
				continue
			var eff_id: String = str(nd.get("effect", ""))
			if eff_id == "":
				continue
			checked_k_count += 1
			var entry: Dictionary = effects_raw.get(eff_id, {}) as Dictionary
			if bool(entry.get("not_run", false)):
				dead_capstones.append("%s -> %s" % [wid, eff_id])
	assert_true(checked_k_count >= 250, "verified >= 250 K-node capstones (checked %d)" % checked_k_count)
	assert_eq(dead_capstones, [], "ZERO K Way capstones may remain not_run: true")

	# Every one of the 19 upgraded capstones must have live records that compile with 0 errors.
	for eid in upgraded_19:
		assert_true(effects_raw.has(eid), "combat_effects has '%s'" % eid)
		var entry: Dictionary = effects_raw[eid] as Dictionary
		assert_false(bool(entry.get("not_run", false)), "'%s' is not not_run" % eid)
		var recs: Array = Array(entry.get("records", []))
		assert_true(recs.size() >= 1, "'%s' has >= 1 live FightCore record" % eid)
		var err0: int = ec.errors.size()
		var counters: Dictionary = {}
		for r in recs:
			var rd: Dictionary = r as Dictionary
			for act in Array(rd.get("do", [])):
				var ad: Dictionary = act as Dictionary
				if ad.has("counter") and ad["counter"] is Dictionary:
					var cid: String = str((ad["counter"] as Dictionary).get("id", ""))
					if cid != "":
						counters[cid] = true
		for r in recs:
			# Match BuildFileCompiler: strip authoring-only `fixed` marker before EffectCompiler.compile().
			var r_copy: Dictionary = (r as Dictionary).duplicate(true)
			r_copy.erase("fixed")
			var compiled: EffectDef = ec.compile(r_copy, eid, counters)
			assert_true(compiled != null, "'%s' record compiles cleanly" % eid)
		assert_eq(ec.errors.size(), err0, "'%s' compiled with 0 errors: %s" % [eid, str(ec.errors.slice(err0))])

	# Verify sheet_from on Everything Carried Is Self-Made grants live StatSheet attack_pct
	# proportional to artifact_power_pct (factor 0.25).
	var ky_k_id: int = -1
	var ky_art_node: int = -1
	for nd_raw in DaoWay.way_nodes(gd, "ky_craft"):
		var nd: Dictionary = nd_raw as Dictionary
		if str(nd.get("effect", "")) == "Everything Carried Is Self-Made":
			ky_k_id = int(nd.get("id", -1))
		elif ky_art_node < 0:
			for m_raw in Array(nd.get("mods", [])):
				if str((m_raw as Dictionary).get("stat", "")) == "artifact_power_pct":
					ky_art_node = int(nd.get("id", -1))
					break
	assert_true(ky_k_id >= 0, "found ky_craft Everything Carried Is Self-Made capstone node id")
	assert_true(ky_art_node >= 0, "found ky_craft artifact_power_pct node id")
	var c_base := _make_refiner({"id": "ky_base", "realm_index": 3, "luyen_khi": 7})
	c_base.ways_unlocked = ["ky_craft"]
	c_base.way_nodes_open = {"ky_craft": [ky_art_node]}
	var c_ky := _make_refiner({"id": "ky_cap", "realm_index": 3, "luyen_khi": 7})
	c_ky.ways_unlocked = ["ky_craft"]
	c_ky.way_nodes_open = {"ky_craft": [ky_art_node, ky_k_id]}
	var db_ky := WorldDB.new()
	var sh_base := StatSheet.build(c_base, gd, db_ky, TestFixtures.tree())
	var sh_with := StatSheet.build(c_ky, gd, db_ky, TestFixtures.tree())
	assert_true(sh_base.total("artifact_power_pct") > 0.0, "base has positive artifact_power_pct")
	var self_made_sheet_val: float = 0.0
	for ln in sh_with.sources("attack_pct"):
		if str(ln.source) == "The Way: Everything Carried Is Self-Made":
			self_made_sheet_val += float(ln.value)
	_assert_near(
		self_made_sheet_val,
		sh_with.total("artifact_power_pct") * 0.25,
		0.1,
		"Everything Carried Is Self-Made applies live sheet_from attack_pct = 0.25 * artifact_power_pct"
	)

	# Verify Heaven's Craftsmanship (+1 forged grade, hosted in ky_craft) in Refinery.refine().
	var hc_k_id: int = -1
	for nd_raw in DaoWay.way_nodes(gd, "ky_craft"):
		var nd: Dictionary = nd_raw as Dictionary
		if str(nd.get("effect", "")) == "Heaven's Craftsmanship":
			hc_k_id = int(nd.get("id", -1))
			break
	assert_true(hc_k_id >= 0, "found ky_craft Heaven's Craftsmanship capstone node id")
	var c_plain := _make_refiner({"id": "c_plain", "realm_index": 2, "luyen_khi": 5})
	var c_craft := _make_refiner({"id": "c_craft", "realm_index": 2, "luyen_khi": 5})
	c_craft.ways_unlocked = ["ky_craft"]
	c_craft.way_nodes_open = {"ky_craft": [hc_k_id]}
	var db_p := _setup_world_with_abode(c_plain, 3)
	var db_c := _setup_world_with_abode(c_craft, 3)
	var items := ItemFactory.new(gd)
	_add_material(db_p, items, c_plain.id, "han_thiet", 100)
	_add_material(db_c, items, c_craft.id, "han_thiet", 100)
	var ref_p := Refinery.new(gd, db_p, items)
	var ref_c := Refinery.new(gd, db_c, items)
	var sh_p := StatSheet.build(c_plain, gd, db_p, TestFixtures.tree())
	var sh_c := StatSheet.build(c_craft, gd, db_c, TestFixtures.tree())
	var out_p: Dictionary = ref_p.refine(c_plain, sh_p, _rng(987654), "phi_kiem", 1, {"bound": false, "furnace_level_eff": 3})
	var out_c: Dictionary = ref_c.refine(c_craft, sh_c, _rng(987654), "phi_kiem", 1, {"bound": false, "furnace_level_eff": 3})
	assert_true(bool(out_p.ok) and bool(out_c.ok), "both refine runs succeed")
	var g_p: int = int(db_p.get_record("items", str(out_p.item_id)).get("grade", 0))
	var g_c: int = int(db_c.get_record("items", str(out_c.item_id)).get("grade", 0))
	assert_eq(g_c, mini(g_p + 1, 4), "Heaven's Craftsmanship elevates forged grade by +1 (clamped at 4)")


# --- 5. Rolled Artifact Affix Expansion (10 -> 24) & Gentle Tier Scaling --------------------------

func test_rolled_affix_expansion_and_gentle_tier_scaling() -> void:
	var gd: GameData = game_data()
	var items := ItemFactory.new(gd)
	var afx: Array = Array(gd.file("items_artifacts").get("affixes", []))
	assert_eq(afx.size(), 24, "rolled artifact affixes expanded from 10 to 24")

	# Jewelry (nhan / ngoc_boi) must have offensive, sustain, and companion lines available.
	var ring_roles: Array = Array(gd.artifact_base("nhan").get("roles", []))
	var ring_affixes: Array = []
	for raw_a in afx:
		var a: Dictionary = raw_a as Dictionary
		var ex: Array = Array(a.get("exclude_roles", []))
		var excluded := false
		for r in ring_roles:
			if ex.has(r):
				excluded = true
				break
		if not excluded:
			ring_affixes.append(str(a.get("id", "")))
	assert_true(ring_affixes.size() >= 20, "ring has >= 20 rolled affixes (got %d)" % ring_affixes.size())
	assert_true(ring_affixes.has("cuong_cong"), "ring can roll offensive attack_pct (cuong_cong)")
	assert_true(ring_affixes.has("chi_mang"), "ring can roll crit_pct (chi_mang)")
	assert_true(ring_affixes.has("hoi_huyet"), "ring can roll leech_health_pct (hoi_huyet)")
	assert_true(ring_affixes.has("ngu_thu"), "ring can roll companion_damage_pct (ngu_thu)")

	# Gentle tier scaling: 1.0 at T0 -> 1.8 at T4.
	_assert_near(items.affix_tier_scale(0), 1.0, 1e-6, "T0 affix scale == 1.0")
	_assert_near(items.affix_tier_scale(1), 1.15, 1e-6, "T1 affix scale == 1.15")
	_assert_near(items.affix_tier_scale(2), 1.35, 1e-6, "T2 affix scale == 1.35")
	_assert_near(items.affix_tier_scale(3), 1.55, 1e-6, "T3 affix scale == 1.55")
	_assert_near(items.affix_tier_scale(4), 1.8, 1e-6, "T4 affix scale == 1.8")

	# Verify T4 rolled cuong_cong (base [2.0, 6.0] * 1.8 = [3.6, 10.8]) scales cleanly above T0 max
	# while remaining strictly below Named Item offensive peaks (>= 20% attack_pct).
	var rolled_t0: Array = items.roll_weighted_affixes(_rng(1111), "nhan", "kim", 1, {"cuong_cong": 1.0}, 0)
	var rolled_t4: Array = items.roll_weighted_affixes(_rng(1111), "nhan", "kim", 1, {"cuong_cong": 1.0}, 4)
	assert_eq(rolled_t0.size(), 1, "T0 rolled 1 affix")
	assert_eq(rolled_t4.size(), 1, "T4 rolled 1 affix")
	var v0: float = float((rolled_t0[0] as Dictionary).get("value", 0.0))
	var v4: float = float((rolled_t4[0] as Dictionary).get("value", 0.0))
	_assert_near(v4, snappedf(v0 * 1.8, 0.1), 0.15, "T4 affix value scales ~1.8x over T0")
	assert_true(v4 <= 11.0, "T4 rolled attack_pct stays strictly below Named/Set peaks")


# --- 6. 3 Thien-Tier Body Manuals, 19 Upgraded Cluster Masteries & Jargon Cleanup -----------------

func test_thien_body_manuals_cluster_masteries_and_jargon_cleanup() -> void:
	var gd: GameData = game_data()

	# 3 Thien-tier (T3) Body manuals exist, load cleanly, and have valid budgets & 12 arts.
	var cp_list: Array = Array(gd.file("items_cong_phap").get("templates", []))
	var t3_body_by_id: Dictionary = {}
	for raw_cp in cp_list:
		var cp: Dictionary = raw_cp as Dictionary
		if int(cp.get("tier", -1)) == 3 and str(cp.get("tech_kind", "")) == "body":
			t3_body_by_id[str(cp.get("id", ""))] = cp
	assert_eq(t3_body_by_id.size(), 3, "exactly 3 Thien-tier (T3) Body manuals authored")
	for expected_id in ["thien_the_bat_diet", "thien_the_pha_thien", "thien_the_vo_cuc"]:
		assert_true(t3_body_by_id.has(expected_id), "T3 body manual '%s' present" % expected_id)
		var cp: Dictionary = t3_body_by_id[expected_id] as Dictionary
		assert_eq(int(cp.get("layers", 0)), 15, "'%s' has 15 layers" % expected_id)
		assert_eq(Array(cp.get("abilities", [])).size(), 4, "'%s' has 4 combat abilities" % expected_id)

	# All 19 Cluster Mastery groups have an upgraded mechanical option (conversion / enabler / mechanic).
	var expected_upgraded := {
		"fire_offense": "fire_haste_ignition",
		"water_ice": "water_tide_flow",
		"wood_wind": "wood_gale_stride",
		"earth_weight": "earth_crushing_weight",
		"metal_blade": "metal_forge_craft",
		"variant_chaos": "variant_dark_chaos",
		"crit_precision": "crit_spirit_return",
		"art_tempo": "tempo_basic_flow",
		"penetration": "pen_ward_crusher",
		"ailment_curse": "ailment_curse_tempo",
		"vitality_regen": "vitality_blood_leech",
		"linh_luc_flow": "linhluc_siphon",
		"guard_ward": "guard_ward_mastery",
		"evasion_shadow": "evasion_horizon_stride",
		"soul_mind": "soul_spirit_lance",
		"companion": "companion_swarm_command",
		"formation_alchemy": "craft_talisman_arsenal",
		"cult_breakthrough": "cult_spirit_garden",
		"cult_talents": "talent_five_harmony",
	}
	assert_eq(expected_upgraded.size(), 19, "19 mastery groups covered")
	var t: DaoDoTree = TestFixtures.tree()
	for gid in expected_upgraded:
		var opt_id: String = str(expected_upgraded[gid])
		var opt: Dictionary = DaoDoMastery.option(gd, opt_id)
		assert_false(opt.is_empty(), "upgraded option '%s' exists in group '%s'" % [opt_id, gid])
		assert_eq(DaoDoMastery.option_group(gd, opt_id), gid, "option '%s' belongs to '%s'" % [opt_id, gid])
		assert_true(Array(opt.get("mods", [])).size() >= 1, "upgraded option '%s' has mods" % opt_id)

	# Verify physical->cold conversion mastery (water_tide_flow) compiles onto StatSheet.
	var c := TestFixtures.character({"bang": 85.0}, 55, 4, 0)
	c.linh_can.recompute_derived(gd)
	var water_cid: int = -1
	for cid in DaoDoMastery.non_keystone_clusters(t):
		if DaoDoMastery.cluster_group(t, cid) == "water_ice":
			water_cid = cid
			break
	assert_true(water_cid >= 0, "found water_ice cluster on v5 map")
	c.tree_nodes = DaoDoMastery.cluster_nodes(t, water_cid).duplicate()
	c.dao_do_masteries = {water_cid: "water_tide_flow"}
	var sh_cold := StatSheet.build(c, gd, WorldDB.new(), t)
	var conv_cold: float = 0.0
	for ln in sh_cold.scoped_lines():
		if str(ln.stat) == "convert_pct" and Array(ln.scope).has("physical>cold"):
			conv_cold += float(ln.value)
	_assert_near(
		conv_cold,
		25.0,
		1e-6,
		"water_tide_flow grants 25% physical>cold conversion on StatSheet"
	)

	# P2-5: character_attributes.json must not contain LLM-invented jargon.
	var khi_van_desc := ""
	for raw_attr in Array(gd.file("character_attributes").get("thien_phu", [])):
		var attr: Dictionary = raw_attr as Dictionary
		if str(attr.get("id", "")) == "khi_van":
			khi_van_desc = str(attr.get("desc", ""))
			break
	assert_true(khi_van_desc != "", "found khi_van attribute description")
	assert_false(khi_van_desc.to_lower().contains("llm"), "khi_van desc has no LLM jargon: '%s'" % khi_van_desc)

	# Swarm P1-7: metal_blade/metal_forge_craft must use live "attack_pct" (not dead "artifact_attack_pct").
	var mfc: Dictionary = DaoDoMastery.option(gd, "metal_forge_craft")
	assert_false(mfc.is_empty(), "metal_forge_craft exists")
	var mfc_stats: Array = []
	for rm in Array(mfc.get("mods", [])):
		mfc_stats.append(str((rm as Dictionary).get("stat", "")))
	assert_true(mfc_stats.has("attack_pct"), "metal_forge_craft grants attack_pct")
	assert_false(mfc_stats.has("artifact_attack_pct"), "metal_forge_craft does not use dead artifact_attack_pct")

	# Codex NEW-P2-02: Wanderer of Heaven and Earth & Heaven's Secret opening haste uses on="always" (pre-open()).
	var ce_fx: Dictionary = gd.file("combat_effects").get("effects", {}) as Dictionary
	for eff_n in ["Wanderer of Heaven and Earth", "Heaven's Secret"]:
		var recs: Array = Array(Dictionary(ce_fx.get(eff_n, {})).get("records", []))
		var found_open: bool = false
		for rr in recs:
			var rrd: Dictionary = rr as Dictionary
			for act in Array(rrd.get("do", [])):
				if act is Dictionary and Dictionary((act as Dictionary).get("mod", {})).has("opening_haste"):
					found_open = true
					assert_eq(str(rrd.get("on", "")), "always", "'%s' opening_haste uses on='always'" % eff_n)
		assert_true(found_open, "'%s' has opening_haste record" % eff_n)

	# Swarm P1-6 + Codex NEW-P2-03: dao.json col 5 (closes) matches combat_effects.json Closes: on upgraded K capstones.
	var upgraded_k := [
		"Every Pill Is Perfect", "Lineage Blessing", "Cultivated among Mortals",
		"Every Bond a Root", "Bloodline Sovereign", "Heaven's Gambler",
		"Living Arsenal", "Everything Carried Is Self-Made", "Heaven's Craftsmanship",
		"Hands Stained with Ink", "Heaven's Secret", "Rewrite Fate",
		"The Avatar Walks", "The Student Surpasses You", "Ask and Be Answered",
		"The Faith Never Fades", "Wondrous Hand", "Wanderer of Heaven and Earth",
		"Carefree Immortal",
	]
	for raw_w in Array(gd.file("dao").get("ways", [])):
		var w: Dictionary = raw_w as Dictionary
		for line in str(w.get("nodes_pack", "")).split("\n"):
			var cols: PackedStringArray = line.split("\t")
			if cols.size() >= 6 and upgraded_k.has(cols[2]):
				var ce_rule: String = str(Dictionary(ce_fx.get(cols[2], {})).get("rule", ""))
				if ce_rule.contains("Closes:"):
					var ce_cl: String = ce_rule.split("Closes:", true, 1)[1].strip_edges().trim_suffix(".")
					var dao_cl: String = cols[5].strip_edges().trim_suffix(".")
					assert_eq(dao_cl.to_lower(), ce_cl.to_lower(), "dao.json closes matches combat_effects for '%s'" % cols[2])
