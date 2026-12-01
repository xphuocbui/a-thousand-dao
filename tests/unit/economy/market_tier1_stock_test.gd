extends DaoTestSuite
## Unit & integration tests for M1 Market Economy Story 002 (m1-mk-002):
## Tier-1 settlement-tiered shelves, restock_raw breakthrough filter & primary_market_place_id hub floor,
## deterministic trigger points & off-continent fallback, and Rule 18 shelf_protected par manuals.
## Spec: design/gdd/market.md (Rules 3-5, Formula F3, AC-MK-01, AC-MK-02, AC-MK-05a, AC-MK-05b, AC-MK-05c, AC-MK-06).

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")

const ALL_7_KINDS: Array[String] = [
	"village",
	"town",
	"sect_hall",
	"minor_seat",
	"market",
	"city",
	"great_seat",
]

static var _small_gd_cache: GameData = null
static var _extra_pills_gd_cache: GameData = null


func _fresh_world() -> WorldDB:
	return TestFixtures.cached_world(7)


func _make_small_gd() -> GameData:
	if _small_gd_cache != null:
		return _small_gd_cache
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var cr: Dictionary = base.file("combat_rankings").duplicate(true)
	cr["enabled"] = false
	files_copy["combat_rankings"] = cr
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	_small_gd_cache = gd
	return gd


func _make_gd_with_extra_pills() -> GameData:
	if _extra_pills_gd_cache != null:
		return _extra_pills_gd_cache
	var base := game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var cr: Dictionary = base.file("combat_rankings").duplicate(true)
	cr["enabled"] = false
	files_copy["combat_rankings"] = cr
	var rec_file: Dictionary = base.file("items_recipes").duplicate(true)
	var recs: Array = Array(rec_file.get("recipes", [])).duplicate(true)
	recs.append_array([
		{
			"id": "fixture_repeatable_t2",
			"name": "Huyền Nguyên Đan (Fixture T2)",
			"ingredients": [{"element": "moc", "value": 40, "usual": "ngung_khi_thao"}],
			"difficulty": 65,
			"min_level": 4,
			"yield": 2,
			"xp": 90,
			"toxicity": 8,
			"price": 600,
			"effect": {"type": "tu_vi", "value": 600, "realm_scale": "ket_dan"},
		},
		{
			"id": "fixture_repeatable_t3",
			"name": "Thiên Linh Đan (Fixture T3)",
			"ingredients": [{"element": "moc", "value": 200, "usual": "ngung_khi_thao"}],
			"difficulty": 75,
			"min_level": 6,
			"yield": 2,
			"xp": 150,
			"toxicity": 10,
			"price": 4000,
			"effect": {"type": "tu_vi", "value": 3000, "realm_scale": "nguyen_anh"},
		},
		{
			"id": "fixture_repeatable_t4",
			"name": "Thái Thanh Đan (Fixture T4)",
			"ingredients": [{"element": "moc", "value": 1000, "usual": "ngung_khi_thao"}],
			"difficulty": 85,
			"min_level": 8,
			"yield": 2,
			"xp": 250,
			"toxicity": 12,
			"price": 20000,
			"effect": {"type": "tu_vi", "value": 15000, "realm_scale": "hoa_than"},
		},
	])
	rec_file["recipes"] = recs
	files_copy["items_recipes"] = rec_file
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	_extra_pills_gd_cache = gd
	return gd


# --- AC-1: restock_raw Breakthrough Filter, Primary-Hub Floor, & Unknown-Kind 1.0 Fallback ---

func test_ac1_restock_raw_breakthrough_filter_hub_floor_and_unknown_kind_fallback() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.file(WorldEconomy.FILE)
	assert_eq(int(cfg.shop.w_place["market"]), 3, "economy.json w_place['market'] == 3")

	var db := _fresh_world()
	MapProduction.season(gd, db, true)
	WorldEconomy.season(gd, db)
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var barred: Array = Market.breakthrough_main_herbs(gd)
	assert_eq(barred.size(), 4, "4 breakthrough main herbs")

	# Pick largest market (prefer lac_ha) with city + market settlements
	var target_m: Dictionary = {}
	var best_tot_w: float = -1.0
	var w_map: Dictionary = cfg.shop.w_place
	for m in db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:")):
		var sect: Dictionary = db.get_record("sects", str(m.sect_id))
		var tw: float = 0.0
		for p in db.all("places"):
			if bool(p.get("market", false)) and WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) == str(m.id):
				tw += float(w_map.get(str(p.get("kind", "")), 1.0))
		if str(sect.get("key", "")) == "lac_ha":
			target_m = m
			best_tot_w = tw
			break
		if tw > best_tot_w:
			target_m = m
			best_tot_w = tw
	assert_false(target_m.is_empty(), "found Continent-11 regional market")
	assert_true(str(target_m.get("primary_market_place_id", "")) != "", "WorldEconomy.build/_sync_regions persisted primary_market_place_id")

	var mid: String = str(target_m.id)
	var primary_id: String = str(target_m["primary_market_place_id"])
	var reg_id: String = str(target_m.regions.keys()[0])
	var reg_rec: Dictionary = db.get_record("regions", reg_id)
	# Ensure region has non-zero herb1 demand for _place_demand checks
	target_m.regions[reg_id]["d_r"]["herb1"] = 1000.0

	# Create controlled city, market (w=3), and synthetic unknown-kind "outpost" (w=1.0) in reg_id
	var city_id: String = db.add("places", {"name": "Test City", "kind": "city", "market": true, "region_id": reg_id, "tile": [50, 50]})
	var mkt_place_id: String = db.add("places", {"name": "Test Market", "kind": "market", "market": true, "region_id": reg_id, "tile": [51, 50]})
	var outpost_id: String = db.add("places", {"name": "Test Outpost", "kind": "outpost", "market": true, "region_id": reg_id, "tile": [52, 50]})
	var reg_places: Array = Array(reg_rec.get("places", []))
	reg_places.append_array([city_id, mkt_place_id, outpost_id])
	reg_rec["places"] = reg_places

	# Verify _place_demand uses w_place["market"] == 3 and unknown-kind "outpost" == 1.0 (never 0.0)
	var d_city: float = mkt._place_demand({"market": mid, "region": reg_id, "k": "herb1", "kind": "city"})
	var d_mkt: float = mkt._place_demand({"market": mid, "region": reg_id, "k": "herb1", "kind": "market"})
	var d_out: float = mkt._place_demand({"market": mid, "region": reg_id, "k": "herb1", "kind": "outpost"})
	assert_true(d_out > 1.0, "outpost _place_demand uses weight 1.0 (got %.3f)" % d_out)
	assert_near(d_city / d_out, 8.0, 1e-6, "city (w=8) / outpost (w=1.0) demand ratio == 8")
	assert_near(d_mkt / d_out, 3.0, 1e-6, "market (w=3) / outpost (w=1.0) demand ratio == 3")

	# Recompute tot_w including the 3 added test places
	var tot_w: float = 0.0
	for p in db.all("places"):
		if bool(p.get("market", false)) and WorldEconomy.market_of_region(db, db.get_record("regions", str(p.get("region_id", "")))) == mid:
			tot_w += float(w_map.get(str(p.get("kind", "")), 1.0))

	# --- Sub-case (a): High pool >= max(250, ceil(tot_w) + 1) * unit_value ---
	var mult_a: float = maxf(250.0, ceil(tot_w) + 1.0)
	var snap_a := {}
	for bh in barred:
		var bhs: String = str(bh)
		var bcid: String = WorldEconomy.class_of(gd, bhs)
		var v_bh: float = TradeGoods.unit_value(gd, bhs)
		target_m.classes[bcid].pool[bhs] = mult_a * v_bh
		snap_a[bhs] = target_m.classes[bcid].pool[bhs]
	var ctrl_cid: String = WorldEconomy.class_of(gd, "ngung_khi_thao")
	var v_ctrl: float = TradeGoods.unit_value(gd, "ngung_khi_thao")
	target_m.classes[ctrl_cid].pool["ngung_khi_thao"] = mult_a * v_ctrl
	snap_a["ngung_khi_thao"] = target_m.classes[ctrl_cid].pool["ngung_khi_thao"]

	for pid in [primary_id, mkt_place_id, city_id, outpost_id]:
		db.get_record("places", pid).erase("shelf_season")
		mkt.restock_raw(pid)
		var ctrl_count: int = 0
		var herb_counts := {}
		var mat_qtys := {}
		for it in mkt.stock(pid):
			var tpl: String = str(it.get("template", ""))
			assert_false(barred.has(tpl), "Sub-case (a): barred herb %s must never appear at %s" % [tpl, pid])
			if str(it.get("kind", "")) == "herb":
				herb_counts[tpl] = int(herb_counts.get(tpl, 0)) + 1
				if tpl == "ngung_khi_thao":
					ctrl_count += 1
			elif str(it.get("kind", "")) == "material":
				mat_qtys[tpl] = int(mat_qtys.get(tpl, 0)) + int(it.get("qty", 1))
		assert_true(ctrl_count >= 1, "Sub-case (a): positive-control ngung_khi_thao spawned >= 1 at %s" % pid)
		for hk in herb_counts:
			assert_true(int(herb_counts[hk]) <= int(cfg.shelf.herb_max), "herb %s capped at herb_max (%d)" % [hk, int(cfg.shelf.herb_max)])
		for mk in mat_qtys:
			assert_true(int(mat_qtys[mk]) <= int(cfg.shelf.material_max), "material %s capped at material_max (%d)" % [mk, int(cfg.shelf.material_max)])

	# Verify pool[g] completely unchanged after restock_raw
	for bh in barred:
		var bhs: String = str(bh)
		var bcid: String = WorldEconomy.class_of(gd, bhs)
		assert_near(float(target_m.classes[bcid].pool[bhs]), float(snap_a[bhs]), 1e-9, "pool[%s] unchanged by restock_raw" % bhs)
	assert_near(float(target_m.classes[ctrl_cid].pool["ngung_khi_thao"]), float(snap_a["ngung_khi_thao"]), 1e-9, "pool[ngung_khi_thao] unchanged")

	# --- Sub-case (b): pool[g] == unit_value with share * pool[g] < v (primary hub floor vs non-hub 0) ---
	var yeu_cid: String = WorldEconomy.class_of(gd, "yeu_hon_tinh")
	var v_yeu: float = TradeGoods.unit_value(gd, "yeu_hon_tinh")
	assert_near(v_yeu, 180.0, 1e-9, "yeu_hon_tinh unit_value == 180")
	target_m.classes[yeu_cid].pool["yeu_hon_tinh"] = v_yeu
	var hts_cid: String = WorldEconomy.class_of(gd, "hoang_tinh_sam")
	var v_hts: float = TradeGoods.unit_value(gd, "hoang_tinh_sam")
	target_m.classes[hts_cid].pool["hoang_tinh_sam"] = v_hts
	assert_true((float(w_map.get(str(db.get_record("places", primary_id).get("kind", "")), 1.0)) / tot_w) * v_yeu < v_yeu,
		"non-vacuous precondition: share * pool < unit_value at primary_id")

	for pid in [primary_id, city_id, outpost_id]:
		db.get_record("places", pid).erase("shelf_season")
		mkt.restock_raw(pid)
		var yeu_units: int = 0
		for it in mkt.stock(pid):
			assert_true(str(it.get("template", "")) != "hoang_tinh_sam", "Sub-case (b): hoang_tinh_sam filtered BEFORE primary-hub floor at %s" % pid)
			if str(it.get("template", "")) == "yeu_hon_tinh":
				yeu_units += int(it.get("qty", 1))
		if pid == primary_id:
			assert_eq(yeu_units, 1, "Sub-case (b): yeu_hon_tinh spawns 1 unit at primary_market_place_id")
		else:
			assert_eq(yeu_units, 0, "Sub-case (b): yeu_hon_tinh spawns 0 units at non-hub %s" % pid)

	# --- Edge cases: pool[g] == unit_value - 0.01 omitted even at primary hub; lazy resolution when absent ---
	target_m.classes[yeu_cid].pool["yeu_hon_tinh"] = v_yeu - 0.01
	target_m.erase("primary_market_place_id")
	db.get_record("places", primary_id).erase("shelf_season")
	mkt.restock_raw(primary_id)
	assert_eq(str(target_m.get("primary_market_place_id", "")), primary_id, "older save lacking primary_market_place_id resolves lazily")
	for it in mkt.stock(primary_id):
		assert_true(str(it.get("template", "")) != "yeu_hon_tinh", "pool == unit_value - 0.01 omitted even at primary_market_place_id")


# --- AC-2: Settlement-Tiered Yearly Shelves Across All 7 Kinds, Exclusions, & ADR-0002 Keyed RNG ---

func test_ac2_settlement_tiered_shelves_exclusions_and_keyed_rng() -> void:
	var gd := _make_gd_with_extra_pills()
	var mcfg: Dictionary = gd.session().market
	assert_false(mcfg.has("stock_breakthrough_pill_chance"), "legacy stock_breakthrough_pill_chance retired")
	assert_false(mcfg.has("stock_seed_types"), "legacy dead stock_seed_types retired")
	assert_eq(int(mcfg.common_gear_max_tier), 1, "common_gear_max_tier == 1")
	assert_eq(int(mcfg.common_gear_max_grade), 2, "common_gear_max_grade == 2")

	var expected_max_tier := {
		"village": 1,
		"town": 2,
		"sect_hall": 2,
		"minor_seat": 2,
		"market": 3,
		"city": 3,
		"great_seat": 4,
	}

	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var session_rng := RandomNumberGenerator.new()
	session_rng.seed = 424242

	var saw_t0_pill: bool = false
	var saw_scaled_tal: bool = false
	var saw_fixed_tal: bool = false
	var max_pill_tier_by_kind := {}
	var max_tal_tier_by_kind := {}
	var saw_city_pattern: bool = false
	var saw_city_egg: bool = false
	var saw_city_brood: bool = false
	var saw_town_storage: bool = false
	var saw_city_r2_storage: bool = false
	var saw_blueprint: bool = false
	var saw_diagram: bool = false

	for kind in ALL_7_KINDS:
		max_pill_tier_by_kind[kind] = -1
		max_tal_tier_by_kind[kind] = -1
		var max_c: int = int(expected_max_tier[kind])
		var pid: String = db.add("places", {"name": "Place_%s" % kind, "kind": kind, "market": true})

		for s_i in 50:
			var g_seed: int = 1000 + s_i * 17
			db.get_record("places", pid).erase("stock_year")
			var rng_state_before: int = session_rng.state
			mkt.ensure_stock(session_rng, pid, 300, 4, null, g_seed)
			assert_eq(session_rng.state, rng_state_before, "ADR-0002: ensure_stock must consume 0 draws from session.rng")

			for it in mkt.stock(pid):
				var ik: String = str(it.get("kind", ""))
				assert_true(ik != "seed", "herb seeds never spawn on stalls")
				assert_true(ik != "herb_seed", "herb seeds never spawn on stalls")
				assert_false(bool(it.get("is_beast", false)), "living beasts never spawn on stalls")
				assert_eq(str(it.get("named", "")), "", "named items never spawn on ordinary stalls")
				assert_false(bool(it.get("unique", false)), "unique items never spawn on ordinary stalls")

				if kind == "village":
					assert_false(ik in ["cong_phap", "artifact_blueprint", "diagram_manual", "talisman_pattern", "storage", "beast_egg", "insect_brood"],
						"village spawns 0 %s" % ik)
				elif kind in ["town", "sect_hall", "minor_seat"]:
					assert_false(ik in ["talisman_pattern", "beast_egg", "insect_brood"],
						"%s spawns 0 %s" % [kind, ik])

				match ik:
					"artifact":
						assert_true(int(it.get("tier", 99)) <= 1, "ordinary gear tier <= 1 at %s (got %d)" % [kind, int(it.get("tier", 99))])
						assert_true(int(it.get("grade", 99)) <= 2, "ordinary gear grade <= 2 at %s (got %d)" % [kind, int(it.get("grade", 99))])
						assert_false(_MarketAppraisal.is_non_fungible(gd, it), "ordinary gear is Tier-1 fungible")
					"pill":
						var rec: Dictionary = gd.recipe(str(it.get("template", "")))
						var eff: Dictionary = rec.get("effect", {}) as Dictionary
						assert_true(str(eff.get("type", "")) != "breakthrough", "breakthrough pills never spawn on stalls")
						assert_false(eff.has("max_uses"), "permanent max_uses pills never spawn on stalls: %s" % str(it.get("template", "")))
						var pt: int = clampi(CraftEconomy.tier_of(gd, float(rec.get("price", 1))) - 1, 0, 4)
						assert_true(pt <= max_c, "pill tier %d <= max_tier_consumable %d at %s" % [pt, max_c, kind])
						if pt == 0:
							saw_t0_pill = true
						max_pill_tier_by_kind[kind] = maxi(int(max_pill_tier_by_kind[kind]), pt)
					"talisman":
						var tid: String = str(it.get("template", ""))
						assert_true(tid != "pha_canh", "pha_canh never spawns on stalls")
						assert_true(tid != "suc_dia", "requires_pattern talisman suc_dia never spawns on stalls")
						assert_false(bool(it.get("is_phu_bao", false)), "Phù Bảo never spawns on stalls")
						var tt: int = int(it.get("tier", 99))
						assert_true(tt <= max_c, "talisman tier %d <= max_tier_consumable %d at %s" % [tt, max_c, kind])
						max_tal_tier_by_kind[kind] = maxi(int(max_tal_tier_by_kind[kind]), tt)
						var tdef: Dictionary = Talismans.def_of(gd, tid)
						if str(tdef.get("tier_mode", "scaled")) == "fixed":
							saw_fixed_tal = true
							assert_eq(tt, int(tdef.fixed_tier), "fixed talisman matches authored fixed_tier")
						else:
							saw_scaled_tal = true
					"cong_phap":
						assert_true(int(it.get("tier", 99)) <= 1, "ordinary cong_phap tier <= 1")
						assert_true(str(it.get("origin", "")) != "authored", "authored cong_phap never spawns on generic stalls")
					"artifact_blueprint":
						assert_eq(int(it.get("grade", -1)), 1, "only Grade-1 blueprints spawn on stalls (no Grade 2-3)")
						saw_blueprint = true
					"diagram_manual":
						assert_true(str(it.get("diagram_id", "")) != "truong_xa", "universal starter truong_xa excluded")
						assert_true(int(it.get("grade", 99)) <= 1, "diagram_manual grade <= 1")
						assert_true(items.value_of(it) >= 40, "diagram_manual value_of >= 40 (never 1)")
						saw_diagram = true
					"talisman_pattern":
						assert_false(bool(it.get("is_phu_bao_pattern", false)), "Phù Bảo patterns never spawn on ordinary stalls")
						var pr: int = int(it.get("rarity", 0))
						assert_true(pr >= 2 and pr <= 3, "ordinary talisman_pattern rarity in 2..3 (got %d)" % pr)
						if kind in ["market", "city", "great_seat"]:
							saw_city_pattern = true
					"storage":
						var sr: int = int(it.get("rarity", 99))
						assert_true(sr <= 2, "r >= 3 storage rings never spawn on ordinary stalls (got r=%d)" % sr)
						if kind in ["town", "sect_hall", "minor_seat"]:
							assert_eq(sr, 1, "%s storage pouch strictly r==1" % kind)
							saw_town_storage = true
						elif sr == 2:
							saw_city_r2_storage = true
					"beast_egg":
						assert_true(int(it.get("rarity", 99)) <= 2, "ordinary beast_egg rarity <= 2")
						assert_eq(int(it.get("realm_index", 99)), 0, "ordinary beast_egg is T0")
						saw_city_egg = true
					"insect_brood":
						assert_eq(int(it.get("tier", 99)), 0, "ordinary insect_brood is T0")
						saw_city_brood = true

	assert_true(saw_t0_pill, "CraftEconomy.tier_of - 1 yields T0 pills")
	assert_true(saw_scaled_tal, "scaled talismans appear on shelves")
	assert_true(saw_fixed_tal, "fixed talismans appear on shelves")
	assert_true(saw_blueprint, "Grade-1 artifact_blueprints appear")
	assert_true(saw_diagram, "starter grade <= 1 diagram_manuals appear")
	assert_true(saw_city_pattern, "rarity 2-3 talisman_patterns appear on market/city/great_seat")
	assert_true(saw_town_storage, "rarity 1 storage pouches appear on town/sect_hall/minor_seat")
	assert_true(saw_city_r2_storage, "rarity 2 storage bags appear on market/city/great_seat")
	assert_true(saw_city_egg, "starter T0 beast_eggs appear on market/city/great_seat")
	assert_true(saw_city_brood, "starter T0 insect_broods appear on market/city/great_seat")

	for kind in ALL_7_KINDS:
		var exp_max: int = int(expected_max_tier[kind])
		assert_eq(int(max_pill_tier_by_kind[kind]), exp_max, "%s reaches max pill tier %d across 50 seeds" % [kind, exp_max])
		assert_eq(int(max_tal_tier_by_kind[kind]), exp_max, "%s reaches max talisman tier %d across 50 seeds" % [kind, exp_max])

	# Determinism & distinctness of keyed stream mkt_stock:<game_seed>:<place_id>:<year>
	var db_a := WorldDB.new()
	var db_b := WorldDB.new()
	var db_c := WorldDB.new()
	var pa: String = db_a.add("places", {"name": "GS", "kind": "great_seat", "market": true})
	var pb: String = db_b.add("places", {"name": "GS", "kind": "great_seat", "market": true})
	var pc: String = db_c.add("places", {"name": "GS", "kind": "great_seat", "market": true})
	Market.new(gd, db_a, items).ensure_stock(null, pa, 305, 0, null, 777)
	Market.new(gd, db_b, items).ensure_stock(null, pb, 305, 0, null, 777)
	Market.new(gd, db_c, items).ensure_stock(null, pc, 305, 0, null, 888)
	var snap_a: String = JSON.stringify(db_a.items_of(Market.owner_of(pa)), "", false, true)
	var snap_b: String = JSON.stringify(db_b.items_of(Market.owner_of(pb)), "", false, true)
	var snap_c: String = JSON.stringify(db_c.items_of(Market.owner_of(pc)), "", false, true)
	assert_eq(snap_a, snap_b, "same (game_seed, place_id, year) produces bit-identical shelves")
	assert_true(snap_a != snap_c, "distinct game_seed produces distinct shelves")

	# Edge case: empty optional sub-pools (beast_egg / insect_brood / talisman_pattern) skip cleanly
	var base_empty := game_data()
	var empty_files: Dictionary = base_empty.registry.files().duplicate()
	var lt_empty: Dictionary = base_empty.file("creatures_linh_thu").duplicate(true)
	lt_empty["beast_families"] = {}
	empty_files["creatures_linh_thu"] = lt_empty
	var tr_empty: Dictionary = base_empty.file("creatures_linh_trung").duplicate(true)
	tr_empty["species"] = {}
	empty_files["creatures_linh_trung"] = tr_empty
	var ct_empty: Dictionary = base_empty.file("crafting_talismans").duplicate(true)
	var ct_tals: Array = []
	for td in Array(ct_empty.get("talismans", [])):
		if not bool((td as Dictionary).get("requires_pattern", false)):
			ct_tals.append((td as Dictionary).duplicate(true))
	ct_empty["talismans"] = ct_tals
	empty_files["crafting_talismans"] = ct_empty
	var gd_empty := GameData.new()
	gd_empty.setup(DataRegistry.from_files(empty_files))
	gd_empty.freeze()
	var db_empty := WorldDB.new()
	var pe: String = db_empty.add("places", {"name": "EmptyPoolGS", "kind": "great_seat", "market": true})
	Market.new(gd_empty, db_empty, ItemFactory.new(gd_empty)).ensure_stock(null, pe, 300, 0, null, 99)
	for it in db_empty.items_of(Market.owner_of(pe)):
		assert_false(str(it.get("kind", "")) in ["beast_egg", "insect_brood", "talisman_pattern"],
			"empty optional sub-pool skipped cleanly with 0 spawns")


# --- AC-3: Trigger Points, Post-Secret-Realm Ordering, Purity, & Off-Continent Fallback ---

func test_ac3_trigger_points_secret_realm_ordering_and_off_continent_fallback() -> void:
	var gd := _make_small_gd()
	var sess := TestFixtures.cached_session(202603, {
		"mode": "roll", "name": "Thương Khách", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "continue",
	}, gd)
	sess.pending_event = {}

	# 1. new_game trigger: starting place (if market) is stocked immediately on turn 1
	var start_place: Dictionary = sess.db.get_record("places", sess.player.location_id)
	assert_true(bool(start_place.get("market", false)), "tan_tu starting home is a market place")
	assert_true(start_place.has("stock_year"), "new_game stocked starting market immediately")
	assert_true(sess.market.stock(sess.player.location_id).size() > 0, "new_game shelf is non-empty")

	# 2. GameQuery read-only purity on an unstocked market (zero mutations, zero RNG draws)
	var unstocked_market_id: String = ""
	for p in sess.db.all("places"):
		if bool(p.get("market", false)) and str(p.id) != sess.player.location_id and not p.has("stock_year"):
			unstocked_market_id = str(p.id)
			break
	assert_true(unstocked_market_id != "", "found unstocked market for purity check")
	var snap_before: String = JSON.stringify(sess.to_dict(), "", false, true)
	var rng_before: int = sess.rng.state
	var q_items: Array = GameQuery.market_items(sess, unstocked_market_id)
	var q_lines: Array = GameQuery.market_lines(sess, unstocked_market_id)
	assert_eq(sess.rng.state, rng_before, "GameQuery market reads consume 0 RNG draws")
	assert_eq(JSON.stringify(sess.to_dict(), "", false, true), snap_before, "GameQuery market reads leave session byte-identical")
	assert_false(sess.db.get_record("places", unstocked_market_id).has("stock_year"), "GameQuery never calls ensure_stock")
	assert_true(q_items is Array and q_lines is Array, "GameQuery returns arrays")

	# 3. travel() trigger: travel to an unstocked linked market stocks it immediately
	var travel_dest: String = ""
	var cur_p: Dictionary = sess.db.get_record("places", sess.player.location_id)
	for lk in Array(cur_p.get("links", [])):
		var lid: String = str(lk.get("to", "")) if lk is Dictionary else str(lk)
		var lp: Dictionary = sess.db.get_record("places", lid)
		if bool(lp.get("market", false)) and not lp.has("stock_year"):
			travel_dest = lid
			break
	if travel_dest == "":
		travel_dest = unstocked_market_id
	var r_tr: Dictionary = sess.travel(travel_dest)
	sess.pending_event = {}
	assert_true(bool(r_tr.ok), "travel succeeded: %s" % str(r_tr.get("lines", [])))
	assert_true(sess.db.get_record("places", travel_dest).has("stock_year"), "travel() stocked destination market")
	assert_true(sess.market.stock(travel_dest).size() > 0, "travel() destination has items")

	# 4. teleport() trigger (market destination AND non-market edge case)
	var arr_places: Array = sess.db.find("places", func(p): return bool(p.get("array", false)) and bool(p.get("market", false)))
	assert_true(arr_places.size() >= 2, "at least 2 teleport-array markets exist")
	var arr_src: Dictionary = arr_places[0]
	var arr_dst: Dictionary = arr_places[1]
	sess.player.location_id = str(arr_src.id)
	sess.player.linh_thach = 50000
	sess.sync_player()
	arr_dst.erase("stock_year")
	for old in sess.market.stock(str(arr_dst.id)):
		if not bool(old.get("shelf_protected", false)):
			sess.db.remove("items", str(old.id))
	var r_tp: Dictionary = sess.teleport(str(arr_dst.id))
	sess.pending_event = {}
	assert_true(bool(r_tp.ok), "teleport() succeeded: %s" % str(r_tp.get("lines", [])))
	assert_true(arr_dst.has("stock_year"), "teleport() stocked destination market after updating location_id")
	assert_true(sess.market.stock(str(arr_dst.id)).size() > 0, "teleport() destination has stock")

	# Edge case: teleport() into a non-market place skips stocking cleanly
	var non_mkt_arr: String = sess.db.add("places", {
		"name": "Wild Array Peak", "kind": "peak", "market": false, "array": true,
		"region_id": str(arr_dst.get("region_id", "")), "tile": arr_dst.get("tile", [10, 10]),
	})
	var r_tp_nm: Dictionary = sess.teleport(non_mkt_arr)
	sess.pending_event = {}
	assert_true(bool(r_tp_nm.ok), "teleport() to non-market array succeeded")
	assert_false(sess.db.get_record("places", non_mkt_arr).has("stock_year"), "teleport() skips stocking non-market place")
	assert_eq(sess.market.stock(non_mkt_arr).size(), 0, "non-market place has 0 market stock")

	# 5. blink() trigger (Capability #21: market destination AND non-market edge case)
	if not sess.player.has_capability(21):
		sess.player.capabilities.append(21)
	var blink_mkt: String = ""
	for p in sess.db.all("places"):
		if bool(p.get("market", false)) and not p.has("stock_year"):
			blink_mkt = str(p.id)
			break
	assert_true(blink_mkt != "", "found unstocked market for blink()")
	sess.player.visited.append(blink_mkt)
	sess.player.blink_year = sess.year - 1
	var r_bl: Dictionary = sess.blink(blink_mkt)
	assert_true(bool(r_bl.ok), "blink() to market succeeded: %s" % str(r_bl.get("lines", [])))
	assert_true(sess.db.get_record("places", blink_mkt).has("stock_year"), "blink() stocked destination market immediately")
	assert_true(sess.market.stock(blink_mkt).size() > 0, "blink() market has stock")

	# Edge case: blink() to non-market place skips stocking cleanly
	var blink_nm: String = sess.db.add("places", {"name": "Wild Forest", "kind": "forest", "market": false, "region_id": str(arr_dst.get("region_id", ""))})
	sess.player.visited.append(blink_nm)
	sess.player.blink_year = sess.year - 1
	var r_bl_nm: Dictionary = sess.blink(blink_nm)
	assert_true(bool(r_bl_nm.ok), "blink() to non-market succeeded")
	assert_false(sess.db.get_record("places", blink_nm).has("stock_year"), "blink() skips stocking non-market place")

	# 6. _pass_season() trigger: refreshes raw pool views on new m.season AND stocks secret-realm ejection gate
	sess.player.location_id = blink_mkt
	sess.sync_player()
	var m_id_here: String = WorldEconomy.market_of_region(sess.db, sess.db.get_record("regions", str(sess.db.get_record("places", blink_mkt).get("region_id", ""))))
	var m_season_before: int = int(sess.db.get_record(WorldEconomy.TABLE, m_id_here).get("season", 0))
	sess._pass_season("cultivate")
	sess.pending_event = {}
	var m_season_after: int = int(sess.db.get_record(WorldEconomy.TABLE, m_id_here).get("season", 0))
	assert_eq(m_season_after, m_season_before + 1, "WorldEconomy advanced m.season")
	assert_eq(int(sess.db.get_record("places", blink_mkt).get("shelf_season", -1)), m_season_after,
		"_pass_season refreshed raw shelf_season to new m.season")

	# Secret-realm ejection -> market gate stocked immediately in _pass_season()
	var gate_mkt: String = ""
	for p in sess.db.all("places"):
		if bool(p.get("market", false)) and not p.has("stock_year"):
			gate_mkt = str(p.id)
			break
	assert_true(gate_mkt != "", "found unstocked market gate for secret-realm ejection test")
	var sr_id: String = sess.db.add("places", {
		"name": "Closing Test Realm",
		"kind": "secret_realm",
		"market": false,
		"open": true,
		"region_id": str(sess.db.get_record("places", gate_mkt).get("region_id", "")),
		"links": [{"to": gate_mkt}],
		"cycle": {"every_seasons": 120, "open_seasons": 0, "rumour_lead": 4},
	})
	sess.player.location_id = sr_id
	sess.sync_player()
	var saved_ev_engine := sess.event_engine
	sess.event_engine = null
	sess._pass_season("cultivate")
	sess.event_engine = saved_ev_engine
	sess.pending_event = {}
	assert_eq(sess.player.location_id, gate_mkt, "closing secret realm ejected player to market gate")
	assert_true(sess.db.get_record("places", gate_mkt).has("stock_year"),
		"_pass_season stocked market gate immediately AFTER _check_secret_realm_transitions()")
	assert_true(sess.market.stock(gate_mkt).size() > 0, "ejected market gate has non-empty stock")

	# 7. succeed_heir() trigger: heir standing at an unstocked market stocks it immediately
	var heir_mkt: String = ""
	for p in sess.db.all("places"):
		if bool(p.get("market", false)) and not p.has("stock_year"):
			heir_mkt = str(p.id)
			break
	assert_true(heir_mkt != "", "found unstocked market for succeed_heir()")
	var heir_char := TestFixtures.character({"moc": 50})
	heir_char.name = "Thừa Kế Nhân"
	heir_char.location_id = heir_mkt
	heir_char.home_id = heir_mkt
	var heir_d: Dictionary = heir_char.to_dict()
	heir_d["master_id"] = sess.player.id
	var heir_id: String = sess.db.add("people", heir_d)
	sess.karma = 100
	sess._end_life("Test death for heir succession")
	var r_heir: Dictionary = sess.succeed_heir(heir_id)
	assert_true(bool(r_heir.ok), "succeed_heir() succeeded: %s" % str(r_heir.get("lines", [])))
	assert_true(sess.db.get_record("places", heir_mkt).has("stock_year"), "succeed_heir() stocked heir's market immediately")
	assert_true(sess.market.stock(heir_mkt).size() > 0, "succeed_heir() market has stock")

	# 8. succeed_rebirth() trigger: reborn player's market stocked immediately
	sess.karma = 100
	sess._end_life("Test death for rebirth")
	var r_reb: Dictionary = sess.succeed_rebirth({"name": "Tái Sinh Giả", "origin": "tan_tu"})
	assert_true(bool(r_reb.ok), "succeed_rebirth() succeeded: %s" % str(r_reb.get("lines", [])))
	var reb_place: Dictionary = sess.db.get_record("places", sess.player.location_id)
	if bool(reb_place.get("market", false)):
		assert_true(reb_place.has("stock_year"), "succeed_rebirth() stocked reborn player's market immediately")
		assert_true(sess.market.stock(sess.player.location_id).size() > 0, "succeed_rebirth() market has stock")

	# 9. Off-continent fallback (db.count(WorldEconomy.TABLE) == 0)
	var off_db := WorldDB.new()
	assert_eq(off_db.count(WorldEconomy.TABLE), 0, "off-continent DB has 0 WorldEconomy records")
	var off_pid: String = off_db.add("places", {"name": "Off-Continent Town", "kind": "town", "market": true})
	var off_mkt := Market.new(gd, off_db, ItemFactory.new(gd))
	var barred: Array = Market.breakthrough_main_herbs(gd)
	off_mkt.ensure_stock(null, off_pid, 300, 0, null, 5150)
	var herb_n: int = 0
	var mat_n: int = 0
	for it in off_mkt.stock(off_pid):
		var ik: String = str(it.get("kind", ""))
		if ik == "herb":
			herb_n += 1
			var hdef: Dictionary = gd.herb(str(it.get("template", "")))
			assert_true(int(hdef.get("rarity", 99)) <= 4, "off-continent herb rarity <= 4")
			assert_false(barred.has(str(it.get("template", ""))), "off-continent spawns 0 breakthrough main herbs")
		elif ik == "material":
			mat_n += 1
			var mdef: Dictionary = gd.material(str(it.get("template", "")))
			assert_true(int(mdef.get("rarity", 99)) <= 2, "off-continent material rarity <= 2")
			var q: int = int(it.get("qty", 0))
			assert_true(q >= 1 and q <= 3, "off-continent material qty in [1, 3] (got %d)" % q)
	assert_eq(herb_n, 6, "off-continent fallback spawns 6 herbs")
	assert_eq(mat_n, 4, "off-continent fallback spawns 4 materials")


# --- AC-4: Rule 18 shelf_protected: true 15 Par Manuals, Sanitizer Immunity, NPC Ban, Relocation, & Budget ---

func test_ac4_rule18_shelf_protected_par_manuals_relocation_and_budget() -> void:
	var gd := _make_small_gd()

	# 1. Verify 5 newly generated worlds place all 15 single-element par manuals with shelf_protected: true, reserved: false
	for seed_v in [11, 22, 33, 44, 55]:
		var r := RandomNumberGenerator.new()
		r.seed = seed_v
		var wdb: WorldDB = WorldBuilder.new(gd, TestFixtures.tree()).generate(r, str(seed_v))
		var w_meta: Dictionary = wdb.get_record("world", "w_meta")
		var par_ids: Dictionary = w_meta.get("par_manual_ids", {}) as Dictionary
		assert_eq(par_ids.size(), 15, "seed %d: w_meta['par_manual_ids'] tracks all 15 par manuals" % seed_v)
		for rl in range(2, gd.realms().size()):
			for el in gd.element_cycle():
				var key: String = "%d:%s" % [rl, str(el)]
				assert_true(par_ids.has(key), "seed %d: missing key %s" % [seed_v, key])
				var rec: Dictionary = wdb.get_record("items", str(par_ids[key]))
				assert_false(rec.is_empty(), "seed %d: record exists for %s" % [seed_v, key])
				assert_true(bool(rec.get("shelf_protected", false)), "seed %d: %s has shelf_protected == true" % [seed_v, key])
				assert_false(bool(rec.get("reserved", false)), "seed %d: %s has reserved == false (never collides with sealing_job)" % [seed_v, key])
				assert_true(Market.is_npc_trade_banned(rec), "NPC trade banned on shelf_protected manual")
				assert_false(Market.can_npc_acquire(rec), "NPC cannot acquire shelf_protected manual")
				var owner_s: String = str(rec.get("owner_id", ""))
				assert_true(owner_s.begins_with("market:"), "placed on a market shelf")
				var seat: Dictionary = wdb.get_record("places", owner_s.substr(7))
				assert_eq(str(seat.get("kind", "")), "great_seat", "placed at a great_seat")

	# 2. Live session Save/Load cycle (sealing_job == null) + simulated orphan reserved sanitizer + yearly ensure_stock
	var sess := TestFixtures.cached_session(202603, {
		"mode": "roll", "name": "Thương Khách", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "continue",
	}, gd)
	sess.pending_event = {}

	var saved: Dictionary = JSON.parse_string(JSON.stringify(sess.to_dict(), "", false, true))
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess2 := GameSession.new(gd, llm, TestFixtures.tree())
	sess2.ratings_background = false
	var lr: Dictionary = sess2.load_dict(saved)
	assert_true(bool(lr.ok), "Save/Load round-trip succeeded")
	sess.shutdown()

	# Simulate talismans.md sealing_job == null orphan reserved sanitizer: clears any reserved == true item
	for it in sess2.db.all("items"):
		if bool(it.get("reserved", false)):
			it["reserved"] = false

	var par_ids_2: Dictionary = sess2.db.get_record("world", "w_meta").get("par_manual_ids", {}) as Dictionary
	assert_eq(par_ids_2.size(), 15, "all 15 par_manual_ids survived Save/Load")
	for key in par_ids_2:
		var rec: Dictionary = sess2.db.get_record("items", str(par_ids_2[key]))
		assert_true(bool(rec.get("shelf_protected", false)), "%s survived sealing_job == null sanitizer" % key)
		assert_false(bool(rec.get("reserved", false)), "%s remains reserved == false" % key)
		# Trigger yearly ensure_stock on its seat -> manual survives!
		var seat_id: String = str(rec.owner_id).substr(7)
		sess2.market.ensure_stock(sess2.rng, seat_id, sess2.year + 10, 0, sess2.player.linh_can, sess2.seed_value)
		assert_true(sess2.db.has_record("items", str(par_ids_2[key])), "%s survived yearly ensure_stock" % key)
		assert_true(bool(sess2.db.get_record("items", str(par_ids_2[key])).get("shelf_protected", false)),
			"%s kept shelf_protected after yearly ensure_stock" % key)

	# 3. Unbought purchase uses Tier-1 F1 P_buy, clears shelf_protected, stamps shelf_origin + market_bought
	var buy_key: String = "2:kim"
	var buy_id: String = str(par_ids_2[buy_key])
	var buy_rec: Dictionary = sess2.db.get_record("items", buy_id)
	var buy_seat_id: String = str(buy_rec.owner_id).substr(7)
	var sh2: StatSheet = sess2.sheet()
	var expected_price: int = sess2.market.buy_price(sess2.player, sh2, buy_rec, buy_seat_id)
	sess2.player.linh_thach = expected_price + 5000
	var r_buy: Dictionary = sess2.market.buy(sess2.player, sh2, buy_seat_id, buy_id)
	assert_true(bool(r_buy.ok), "unbought Rule 18 manual purchased on Tier-1 Buy: %s" % str(r_buy.get("message", "")))
	assert_eq(sess2.player.linh_thach, 5000, "charged exact Tier-1 buy_price")
	var owned_manual: Dictionary = sess2.db.get_record("items", str(r_buy.item_id))
	assert_eq(str(owned_manual.owner_id), sess2.player.id, "manual owned by player")
	assert_false(bool(owned_manual.get("shelf_protected", false)), "shelf_protected cleared on purchase")
	assert_true(bool(owned_manual.get("shelf_origin", false)), "shelf_origin stamped true on purchase")
	assert_true(bool(owned_manual.get("market_bought", false)), "market_bought stamped true on purchase")

	# 4. Heirless death leaving manual Lost at a bare place does NOT duplicate on seasonal check
	sess2.db.set_owner(owned_manual, buy_seat_id)   # bare place_id = Lost on ground
	var count_before_lost_check: int = sess2.db.count("items")
	sess2.market.check_par_manuals_season(sess2.year, sess2.season, sess2.player.sect_id, "")
	assert_eq(str(sess2.db.get_record("world", "w_meta").par_manual_ids[buy_key]), buy_id,
		"Lost non-destroyed par manual is NOT duplicated")
	assert_eq(sess2.db.count("items"), count_before_lost_check, "no duplicate item spawned for Lost copy")

	# 5. destroyed_year marking spawns exactly 1 replacement
	owned_manual["destroyed_year"] = sess2.year
	var rep_news: Array = sess2.market.check_par_manuals_season(sess2.year, sess2.season, sess2.player.sect_id, "")
	var new_buy_id: String = str(sess2.db.get_record("world", "w_meta").par_manual_ids[buy_key])
	assert_true(new_buy_id != buy_id, "destroyed_year triggered replacement spawn")
	var rep_rec: Dictionary = sess2.db.get_record("items", new_buy_id)
	assert_true(bool(rep_rec.get("shelf_protected", false)), "replacement carries shelf_protected: true")
	assert_false(bool(rep_rec.get("reserved", false)), "replacement carries reserved: false")
	assert_true(rep_news.size() >= 1, "replacement logged a News chronicle line")

	# 6. Embargoed seat relocates unbought manual via db.set_owner() with News chronicle line
	var reloc_key: String = "3:hoa"
	var reloc_id: String = str(sess2.db.get_record("world", "w_meta").par_manual_ids[reloc_key])
	var reloc_rec: Dictionary = sess2.db.get_record("items", reloc_id)
	var old_seat_id: String = str(reloc_rec.owner_id).substr(7)
	var old_seat: Dictionary = sess2.db.get_record("places", old_seat_id)
	var old_sect_id: String = str(old_seat.get("sect_id", old_seat.get("holder", "")))
	assert_true(old_sect_id != "", "great seat has a holding sect")
	var old_sect: Dictionary = sess2.db.get_record("sects", old_sect_id)
	if not old_sect.has("dials"):
		old_sect["dials"] = {}
	old_sect["dials"]["openness"] = 0   # Embargoed to outsider player
	var start_reg: String = str(sess2.db.get_record("places", sess2.player.home_id).get("region_id", ""))
	var reloc_news: Array = sess2.market.check_par_manuals_season(sess2.year, sess2.season, "", start_reg)
	var new_owner: String = str(sess2.db.get_record("items", reloc_id).get("owner_id", ""))
	assert_true(new_owner.begins_with("market:"), "relocated to a market owner")
	var new_place_id: String = new_owner.substr(7)
	assert_true(new_place_id != old_seat_id, "Embargoed seat relocated manual away from %s" % old_seat_id)
	assert_true(sess2.market.is_market_open_to_player(new_place_id, ""), "relocation destination is an Open market")
	assert_true(sess2.db.items_of(new_owner).any(func(x): return str(x.id) == reloc_id), "relocation updated WorldDB owner index via set_owner")
	assert_true(reloc_news.size() >= 1, "relocation logged a News chronicle event")
	var found_news: bool = false
	for eid in reloc_news:
		var ev: Dictionary = sess2.db.get_record("events", str(eid))
		if bool(ev.get("news", false)) and str(ev.get("place", "")) == new_place_id:
			var dest_name: String = str(sess2.db.get_record("places", new_place_id).get("name", ""))
			assert_true(str(ev.get("text", "")).contains(dest_name), "News chronicle line names destination Open market")
			found_news = true
			break
	assert_true(found_news, "relocation emitted a non-blocking News chronicle line naming destination")

	# 7. Edge case: ALL seats/markets in starting province Embargoed -> falls back cleanly to nearest continental Open market
	var start_reg_rec: Dictionary = sess2.db.get_record("regions", start_reg)
	var start_holder_id: String = str(start_reg_rec.get("holder", ""))
	if start_holder_id != "":
		var hs: Dictionary = sess2.db.get_record("sects", start_holder_id)
		if not hs.has("dials"):
			hs["dials"] = {}
		hs["dials"]["openness"] = 0
	for p in sess2.db.all("places"):
		if str(p.get("region_id", "")) == start_reg:
			for sk in ["holder", "sect_id"]:
				var sid_p: String = str(p.get(sk, ""))
				if sid_p != "" and sess2.db.has_record("sects", sid_p):
					var sp: Dictionary = sess2.db.get_record("sects", sid_p)
					if not sp.has("dials"):
						sp["dials"] = {}
					sp["dials"]["openness"] = 0
	var edge_key: String = "4:thuy"
	var edge_id: String = str(sess2.db.get_record("world", "w_meta").par_manual_ids[edge_key])
	var edge_rec: Dictionary = sess2.db.get_record("items", edge_id)
	sess2.db.set_owner(edge_rec, Market.owner_of(sess2.player.home_id))
	var edge_news: Array = sess2.market.check_par_manuals_season(sess2.year, sess2.season, "", start_reg)
	var edge_dest: String = str(sess2.db.get_record("items", edge_id).get("owner_id", "")).substr(7)
	assert_true(str(sess2.db.get_record("places", edge_dest).get("region_id", "")) != start_reg,
		"all-starting-province-Embargoed fell back to continental Open market outside starting province")
	assert_true(sess2.market.is_market_open_to_player(edge_dest, ""), "continental fallback is Open")
	assert_true(edge_news.size() >= 1, "continental fallback logged News chronicle line")

	# 8. Performance budget: O(15) check_par_manuals_season + restock_raw < 0.5 ms per market place
	var full_db := _fresh_world()
	var full_gd := game_data()
	MapProduction.season(full_gd, full_db, true)
	WorldEconomy.season(full_gd, full_db)
	var full_mkt := Market.new(full_gd, full_db, ItemFactory.new(full_gd))
	var sample_places: Array = []
	for m in full_db.find(WorldEconomy.TABLE, func(x): return str(x.id).begins_with("mk:")):
		sample_places.append(str(m.get("primary_market_place_id", "")))
	full_mkt.check_par_manuals_season(300, 0, "", "")
	for pid in sample_places:
		full_mkt.restock_raw(pid)
	var t0: int = Time.get_ticks_usec()
	var iters: int = 10
	for i in iters:
		full_mkt.check_par_manuals_season(300 + i, i % 4, "", "")
		for pid in sample_places:
			full_db.get_record("places", pid).erase("shelf_season")
			full_mkt.restock_raw(pid)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var per_place_ms: float = elapsed_ms / float(iters * maxi(1, sample_places.size()))
	print("Story 002 AC-4 benchmark: par check + restock_raw = %.3f ms/place (total %.2f ms over %d places x %d iters)" % [
		per_place_ms, elapsed_ms, sample_places.size(), iters
	])
	assert_true(per_place_ms < 0.5, "Rule 18 check + restock_raw %.3f ms/place < 0.5 ms budget" % per_place_ms)
