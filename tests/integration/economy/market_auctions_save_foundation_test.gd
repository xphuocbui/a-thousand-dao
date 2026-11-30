extends DaoTestSuite
## M1 Market Economy Story 001 (m1-mk-001):
## - AC-1: 21st WorldDB table "auctions": "c", SAVE_VERSION = 3 additive migration & JSON-normalized
##         deep-equal round-trip, int coercion on auction fields, w_meta["par_manual_ids"],
##         and non-decaying custody prefixes ("claim:", "showcase:", "vault:", "auction:").
## - AC-2: Option A grade.value_mult [1.0, 1.35, 1.9, 2.8, 4.0], round_half_up(), _ItemSets.set_of(),
##         diagram_manual_base_value[grade], scaled/fixed talisman, all 10 Tier-2 kinds V_appraised,
##         same-base T0-T1 & cross-tier monotonicity, #16 Unbound/Bound forging parity,
##         and Unique T3 G4 Phi Kiem (46,400 / 53,360).
## - AC-3: 8-key Market.add_or_merge, non-stackable exclusions, atomic qty == 1 split_single_unit,
##         and all 7 market settlement kinds enabled in world_generation.json.
## - AC-4: 5,000-cultivator world save/load budget (<= 2.0 s p95, <= 25 MiB JSON) with 10 populated
##         "auctions" records, and _ItemSets.set_of() O(1) lookup (< 0.05 ms avg) on frozen GameData.
## Spec: design/gdd/market.md (Rules 9-10, Formula F6, AC-MK-08d, AC-MK-12a).


const _TMP_SAVE_ROOT := "user://tmp_m1_mk_001_saves"
const _ItemSets := preload("res://src/gameplay/items/item_sets.gd")
const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")


static func _json_norm_eq(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a as Dictionary
		var db_d: Dictionary = b as Dictionary
		if da.size() != db_d.size():
			return false
		for k in da:
			if not db_d.has(k) or not _json_norm_eq(da[k], db_d[k]):
				return false
		return true
	if a is Array and b is Array:
		var aa: Array = a as Array
		var ab: Array = b as Array
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _json_norm_eq(aa[i], ab[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		var fa: float = float(a)
		var fb: float = float(b)
		if is_nan(fa) or is_nan(fb):
			return false
		return absf(fa - fb) <= 1e-12 * maxf(1.0, absf(fa))
	return a == b


func _make_small_gd() -> GameData:
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	return gd


func _make_5k_gd() -> GameData:
	var base := GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	gd.freeze()
	return gd


func _make_char(id: String = "p_test", realm: int = 2) -> Character:
	var c := Character.new()
	c.id = id
	c.name = "Thử Nhân"
	c.realm_index = realm
	c.linh_thach = 500000
	c.linh_can = LinhCan.new()
	c.linh_can.elements["kim"] = 70.0
	return c


# --- AC-1: 21st WorldDB Table "auctions": "c", SAVE_VERSION = 3, & Non-Decay Prefixes -----------

func test_ac1_worlddb_auctions_table_save_v3_roundtrip_and_non_decay_prefixes() -> void:
	# 1) Table registration: 21 tables, "auctions" -> "c" (no collision with "event_stories" -> "a")
	assert_eq(WorldDB.TABLES.size(), 21, "WorldDB has 21 tables including auctions")
	assert_eq(str(WorldDB.TABLES.get("auctions", "")), "c", "auctions table uses prefix 'c'")
	assert_eq(str(WorldDB.TABLES.get("event_stories", "")), "a", "event_stories retains prefix 'a'")
	assert_eq(GameSession.SAVE_VERSION, 3, "SAVE_VERSION remains 3 (additive migration, ADR-0011)")
	var seen_prefixes: Dictionary = {}
	for t in WorldDB.TABLES:
		var pref: String = str(WorldDB.TABLES[t])
		assert_false(seen_prefixes.has(pref), "unique table prefix '%s' for '%s'" % [pref, t])
		seen_prefixes[pref] = t

	# 2) Build a live session, populate auctions, w_meta["par_manual_ids"], and prefixed custody items
	var gd := _make_small_gd()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var sess := GameSession.new(gd, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(912345678901234, {
		"mode": "roll", "name": "Hàn Thử", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	})
	sess.pending_event = {}

	var db: WorldDB = sess.db
	var items := ItemFactory.new(gd)

	# Populate w_meta["par_manual_ids"]
	var w_meta: Dictionary = db.get_record("world", "w_meta")
	w_meta["par_manual_ids"] = {"2:kim": "i_par_1", "3:hoa": "i_par_2", "4:thuy": "i_par_3"}

	# Add two auction records: one with full eval_cache & non-zero fees, one with empty eval_cache & fee == 0
	var auc1_id: String = db.add("auctions", {
		"place_id": "lac_ha",
		"status": "announced",
		"fire_season": 4816,
		"announce_season": 4812,
		"reserve": 6000,
		"reserved_listing_fee": 139,
		"hammer": 7560,
		"eval_cache": {
			"p10|i99": {"g_eval": 0.625, "wins_b": 5, "wins_a": 1},
		},
		"lots": [
			{
				"item_id": "i_lot_1",
				"consignor_id": sess.player.id,
				"reserve": 6000,
				"reserved_listing_fee": 139,
				"hammer": 7560,
				"v_appraised": 6960,
			},
			{
				"item_id": "i_lot_2",
				"consignor_id": "",
				"reserve": 1380,
				"reserved_listing_fee": 0,
				"hammer": 0,
				"v_appraised": 1200,
			},
		],
	})
	var auc2_id: String = db.add("auctions", {
		"place_id": "thien_xu_seat",
		"status": "open",
		"fire_season": 4820,
		"reserve": 1200,
		"reserved_listing_fee": 0,
		"hammer": 0,
		"eval_cache": {},
		"lots": [],
	})
	assert_eq(auc1_id, "c1", "first auction gets canonical id c1")
	assert_eq(auc2_id, "c2", "second auction gets canonical id c2")
	assert_eq(db.table_of("c1"), "auctions", "table_of('c1') resolves to auctions")

	# Add custody items owned by "claim:", "showcase:", "vault:", "auction:"
	var claim_owner: String = "claim:lac_ha:%s" % sess.player.id
	var it_claim: Dictionary = items.artifact(rng(11), 0, 1, "kim", "phi_kiem")
	it_claim["owner_id"] = claim_owner
	var id_claim: String = db.add("items", it_claim)

	var it_show: Dictionary = items.artifact(rng(12), 0, 1, "hoa", "phien")
	it_show["owner_id"] = "showcase:lac_ha"
	var id_show: String = db.add("items", it_show)

	var it_vault: Dictionary = items.artifact(rng(13), 0, 1, "thuy", "chuong")
	it_vault["owner_id"] = "vault:lac_ha"
	var id_vault: String = db.add("items", it_vault)

	var it_auc: Dictionary = items.artifact(rng(14), 0, 1, "tho", "thuan")
	it_auc["owner_id"] = "auction:%s" % auc1_id
	var id_auc: String = db.add("items", it_auc)

	# 3) Save via SaveStore (JSON.stringify full_precision = true) and reload into a fresh GameSession
	var store := SaveStore.new(_TMP_SAVE_ROOT)
	var snap_before: Dictionary = sess.to_dict()
	assert_eq(int(snap_before.version), 3, "serialized save version == 3")
	assert_eq(str(snap_before.seed), "912345678901234", "64-bit game_seed serialized as string")
	assert_eq(store.write("mk001_full", snap_before), OK, "SaveStore.write succeeded")

	var parsed: Variant = store.read("mk001_full")
	assert_true(parsed is Dictionary, "SaveStore.read returned Dictionary")

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var sess2 := GameSession.new(gd, llm2, TestFixtures.tree())
	sess2.ratings_background = false
	var lr: Dictionary = sess2.load_dict(parsed)
	assert_true(bool(lr.ok), "21-table v3 load_dict succeeded: %s" % str(lr.get("lines", [])))
	assert_eq(sess2.seed_value, 912345678901234, "64-bit seed_value preserved")

	# Verify integer fields normalized back to exact TYPE_INT after JSON.parse()
	var loaded_c1: Dictionary = sess2.db.get_record("auctions", auc1_id)
	assert_eq(typeof(loaded_c1["fire_season"]), TYPE_INT, "c1.fire_season coerced back to int")
	assert_eq(typeof(loaded_c1["reserve"]), TYPE_INT, "c1.reserve coerced back to int")
	assert_eq(typeof(loaded_c1["reserved_listing_fee"]), TYPE_INT, "c1.reserved_listing_fee coerced back to int")
	assert_eq(typeof(loaded_c1["hammer"]), TYPE_INT, "c1.hammer coerced back to int")
	assert_eq(int(loaded_c1["fire_season"]), 4816, "c1.fire_season value exact")
	assert_eq(int(loaded_c1["reserved_listing_fee"]), 139, "c1.reserved_listing_fee value exact")
	assert_eq(int(loaded_c1["hammer"]), 7560, "c1.hammer value exact")
	var lot0: Dictionary = loaded_c1["lots"][0]
	var lot1: Dictionary = loaded_c1["lots"][1]
	assert_eq(typeof(lot0["reserve"]), TYPE_INT, "lot0.reserve coerced back to int")
	assert_eq(typeof(lot0["reserved_listing_fee"]), TYPE_INT, "lot0.reserved_listing_fee coerced back to int")
	assert_eq(typeof(lot0["hammer"]), TYPE_INT, "lot0.hammer coerced back to int")
	assert_eq(typeof(lot1["reserved_listing_fee"]), TYPE_INT, "lot1.reserved_listing_fee == 0 coerced back to int")
	assert_eq(int(lot1["reserved_listing_fee"]), 0, "lot1.reserved_listing_fee == 0 exact")
	var loaded_c2: Dictionary = sess2.db.get_record("auctions", auc2_id)
	assert_eq(loaded_c2["eval_cache"], {}, "empty eval_cache round-tripped cleanly")

	# Verify w_meta["par_manual_ids"] & prefixed owner buckets round-trip deep-equal
	assert_true(_json_norm_eq(sess2.db.to_dict(), db.to_dict()), "21-table WorldDB round-trips JSON-normalized deep-equal")
	assert_eq(sess2.db.get_record("world", "w_meta").get("par_manual_ids", {}), w_meta["par_manual_ids"], "par_manual_ids preserved")
	assert_eq(sess2.db.items_of(claim_owner).size(), 1, "claim: owner index rebuilt")
	assert_eq(sess2.db.items_of("showcase:lac_ha").size(), 1, "showcase: owner index rebuilt")
	assert_eq(sess2.db.items_of("vault:lac_ha").size(), 1, "vault: owner index rebuilt")
	assert_eq(sess2.db.items_of("auction:%s" % auc1_id).size(), 1, "auction: owner index rebuilt")

	# 4) Legacy 20-table SAVE_VERSION = 3 save without "auctions" loads cleanly via additive migration
	var legacy_v3: Dictionary = JSON.parse_string(JSON.stringify(snap_before, "", false, true))
	(legacy_v3["db"]["tables"] as Dictionary).erase("auctions")
	(legacy_v3["db"]["next_id"] as Dictionary).erase("auctions")
	var llm3 := LlmService.new(gd)
	llm3.enabled = false
	var sess3 := GameSession.new(gd, llm3, TestFixtures.tree())
	sess3.ratings_background = false
	var lr_leg: Dictionary = sess3.load_dict(legacy_v3)
	assert_true(bool(lr_leg.ok), "legacy 20-table SAVE_VERSION=3 loads cleanly: %s" % str(lr_leg.get("lines", [])))
	assert_eq(sess3.db.count("auctions"), 0, "legacy load initializes empty auctions table")
	var first_new_auc: String = sess3.db.add("auctions", {"place_id": "lac_ha", "fire_season": 4840})
	assert_eq(first_new_auc, "c1", "legacy load initializes auctions next_id counter to 1 -> c1")

	# 5) Retired SAVE_VERSION = 2 still refused
	var retired_v2: Dictionary = JSON.parse_string(JSON.stringify(snap_before, "", false, true))
	retired_v2["version"] = 2
	var lr_v2: Dictionary = sess3.load_dict(retired_v2)
	assert_false(bool(lr_v2.ok), "retired SAVE_VERSION = 2 still refused")

	# 6) ItemRarity.decay_lost across 20 seasons & > 30 years NEVER decays claim:/showcase:/vault:/auction:
	var decay_db := WorldDB.new()
	var protected_ids: Array[String] = []
	for owner_pref in ["claim:lac_ha:p1", "showcase:lac_ha", "vault:lac_ha", "auction:c1", "market:lac_ha"]:
		var rec: Dictionary = items.artifact(rng(31), 0, 1, "kim", "phi_kiem")
		rec["owner_id"] = owner_pref
		rec["lost"] = true
		rec["lost_since"] = 0
		protected_ids.append(decay_db.add("items", rec))
	var bare_rec: Dictionary = items.artifact(rng(32), 0, 1, "kim", "phi_kiem")
	bare_rec["owner_id"] = "l1"
	bare_rec["lost"] = true
	bare_rec["lost_since"] = 0
	var bare_id: String = decay_db.add("items", bare_rec)

	for step_y in range(1, 50):
		ItemRarity.decay_lost(gd, decay_db, step_y)
	for pid_item in protected_ids:
		assert_true(decay_db.has_record("items", pid_item), "protected owner item %s never decays" % pid_item)
	assert_false(decay_db.has_record("items", bare_id), "positive control: bare place lost item decays normally")

	store.delete("mk001_full")
	sess.shutdown()
	sess2.shutdown()
	sess3.shutdown()


# --- AC-2: Option A grade.value_mult, round_half_up(), _ItemSets.set_of(), V_appraised & #16 Parity ---

func test_ac2_option_a_grade_mult_round_half_up_item_sets_and_v_appraised_monotonicity() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var ref := Refinery.new(gd, WorldDB.new(), items)

	# 1) Verify Option A grade.value_mult in live items_artifacts.json
	var grades: Array = gd.artifacts_file().get("grades", [])
	assert_eq(grades.size(), 5, "5 artifact grades")
	var expected_mults: Array[float] = [1.0, 1.35, 1.9, 2.8, 4.0]
	for g in 5:
		assert_near(float(grades[g].value_mult), expected_mults[g], 1e-9, "Option A grade %d value_mult" % g)

	# 2) Verify round_half_up() on half-integer cases & rolled/named artifacts
	assert_eq(ItemFactory.round_half_up(2.5), 3, "round_half_up(2.5) == 3")
	assert_eq(ItemFactory.round_half_up(3.5), 4, "round_half_up(3.5) == 4")
	assert_eq(ItemFactory.round_half_up(28.5), 29, "round_half_up(28.5) == 29")
	var nhan_t0_g2: Dictionary = items.artifact(rng(5), 0, 2, "none", "nhan")  # 15 * 1.9 * 1 = 28.5 -> 29
	assert_eq(int(nhan_t0_g2.value), 29, "nhan T0 G2 uses round_half_up -> 29")
	assert_eq(_MarketAppraisal.v_appraised(gd, nhan_t0_g2), 29, "rolled artifact V_appraised == ItemFactory.value")
	var an_t0_g1: Dictionary = items.artifact(rng(6), 0, 1, "none", "an")      # 25 * 1.35 * 1 = 33.75 -> 34
	assert_eq(int(an_t0_g1.value), 34, "an T0 G1 uses round_half_up -> 34")

	# 3) _ItemSets.set_of(gd, named_id) reverse index
	assert_eq(_ItemSets.set_of(gd, "bt-jade-vessel"), "bt-regalia", "known set piece resolves to its set id")
	assert_eq(_ItemSets.set_of(gd, "bt-clear-heart-mirror"), "bt-regalia", "other piece in same set resolves cleanly")
	assert_eq(_ItemSets.set_of(gd, "unknown-nonexistent-piece-xyz"), "", "unknown named_id returns ''")
	assert_eq(_ItemSets.set_of(gd, ""), "", "empty named_id returns ''")

	# 4) diagram_manual_base_value[grade] = [40, 200, 1200, 6000, 30000]
	var expected_dm: Array[int] = [40, 200, 1200, 6000, 30000]
	for g in 5:
		assert_eq(items.diagram_manual_base_value(g), expected_dm[g], "diagram_manual_base_value[%d]" % g)
		assert_eq(items.value_of({"kind": "diagram_manual", "grade": g}), expected_dm[g], "diagram_manual value_of grade %d" % g)
	var dm_starter: Dictionary = items.diagram_manual("truong_xa")  # grade 0
	assert_eq(int(dm_starter.get("value", 0)), 40, "diagram_manual grade 0 stamps value == 40 (never 1)")
	assert_eq(items.value_of(dm_starter), 40, "value_of(diagram_manual grade 0) == 40")

	# 5) Scaled and fixed talismans
	var tal_scaled_t2: Dictionary = items.talisman("hoa_cau", 2, 2)
	assert_eq(int(tal_scaled_t2.tier), 2, "scaled talisman takes explicit tier 2")
	assert_eq(items.value_of(tal_scaled_t2), 140, "hoa_cau T2 unit value == 4 * 35 == 140")
	var tal_fixed: Dictionary = items.talisman("pha_canh", 1, 0)
	assert_eq(int(tal_fixed.tier), 2, "fixed-tier pha_canh resolves fixed_tier == 2")
	assert_eq(items.value_of(tal_fixed), 300, "pha_canh unit value == 300")

	# 6) Unique T3 G4 Phi Kiem (base = 20, affixes == []): 46,400 no-set / 53,360 with set
	var uniq_no_set := {
		"kind": "artifact", "base": "phi_kiem", "tier": 3, "grade": 4,
		"unique": true, "named": "synthetic_non_set_unique", "affixes": [],
	}
	assert_eq(_MarketAppraisal.v_appraised(gd, uniq_no_set), 46400, "Unique T3 G4 Phi Kiem without set == 46,400")
	assert_true(_MarketAppraisal.is_non_fungible(gd, uniq_no_set), "Unique T3 G4 Phi Kiem is non-fungible")

	var uniq_with_set := {
		"kind": "artifact", "base": "phi_kiem", "tier": 3, "grade": 4,
		"unique": true, "named": "bt-jade-vessel", "affixes": [],
	}
	assert_eq(_MarketAppraisal.v_appraised(gd, uniq_with_set), 53360, "Unique T3 G4 Phi Kiem with set == 53,360")

	# 7) All 10 Tier-2 kinds return valid positive integers & is_non_fungible == true
	var pb_t2: Dictionary = items.phu_bao(2, "test_art", "kim")
	var bp_g2: Dictionary = items.artifact_blueprint("blade-ice-moonrime-sword", 1)
	if bp_g2.is_empty():
		for nt in gd.named_items():
			if int(nt.get("grade", 0)) == 2 and items.is_craftable_named(str(nt.id)):
				bp_g2 = items.artifact_blueprint(str(nt.id), 1)
				break
	assert_false(bp_g2.is_empty(), "found craftable G2 artifact_blueprint fixture")
	var cp_t2: Dictionary = items.cong_phap(rng(21), 2, ["kim"])
	var dm_g2 := {"kind": "diagram_manual", "diagram_id": "test_diag", "grade": 2, "qty": 1, "value": 1200}
	var pat_r4: Dictionary = items.talisman_pattern("suc_dia", 3, false, {"rarity": 4})
	var stor_r3: Dictionary = items.storage(3)
	var egg_r3 := {"kind": "beast_egg", "template": "egg_r3", "rarity": 3, "realm_index": 1, "value": 2200, "qty": 1}
	var brood_t1 := {"kind": "insect_brood", "template": "thiet_khai", "species_id": "thiet_khai", "tier": 1, "value": 500, "qty": 1}
	var pill_perm: Dictionary = items.pill("tay_tuy_dan", 0, 1)
	var treas_lcq: Dictionary = items.treasure("linh_can_qua")

	var tier2_samples: Array = [
		["artifact", uniq_no_set],
		["is_phu_bao", pb_t2],
		["artifact_blueprint_g2", bp_g2],
		["cong_phap_t2", cp_t2],
		["diagram_manual_g2", dm_g2],
		["talisman_pattern_r4", pat_r4],
		["storage_r3", stor_r3],
		["beast_egg_r3", egg_r3],
		["insect_brood_t1", brood_t1],
		["max_uses_pill", pill_perm],
		["treasure_r5", treas_lcq],
	]
	for entry in tier2_samples:
		var lbl: String = str(entry[0])
		var sample: Dictionary = entry[1]
		assert_true(_MarketAppraisal.is_non_fungible(gd, sample), "Tier-2 kind '%s' classified non-fungible" % lbl)
		assert_true(_MarketAppraisal.v_appraised(gd, sample) >= 1, "Tier-2 kind '%s' V_appraised >= 1" % lbl)

	# Verify beast_egg / insect_brood / storage fallback valuation when "value" key is omitted
	assert_eq(items.value_of({"kind": "beast_egg", "rarity": 3}), 2200, "beast_egg fallback uses creatures_linh_thu.json")
	assert_eq(items.value_of({"kind": "insect_brood", "tier": 1}), 500, "insect_brood fallback uses creatures_linh_trung.json")
	assert_eq(items.value_of({"kind": "storage", "rarity": 3}), 1200, "storage fallback uses economy.json")
	assert_false(_MarketAppraisal.is_non_fungible(gd, items.storage(2)), "rarity 2 storage bag stays Tier-1")
	assert_false(_MarketAppraisal.is_non_fungible(gd, items.pill("tu_khi_dan", 0, 1)), "repeatable pill stays Tier-1")

	# 8) Monotonicity across ALL 22 bases x T0-T1 & cross-tier (p_loc = 1.0, sf = 1.0)
	var bases: Array = gd.artifacts_file().get("bases", [])
	assert_eq(bases.size(), 22, "22 artifact bases")
	for raw_b in bases:
		var b: Dictionary = raw_b as Dictionary
		var bid: String = str(b.id)
		for ti in [0, 1]:
			var g2_rec := {"kind": "artifact", "base": bid, "tier": ti, "grade": 2, "affixes": []}
			var g3_rec := {"kind": "artifact", "base": bid, "tier": ti, "grade": 3, "affixes": []}
			var v_g2: int = _MarketAppraisal.v_appraised(gd, g2_rec)
			var max_mod_sell_g2: int = maxi(1, int(floor(float(v_g2) * 0.792 + 1e-6)))
			var std_buy_g2: int = maxi(1, int(ceil(float(v_g2) * 1.50 - 1e-6)))
			var pawn_g3: int = _MarketAppraisal.pawn_offer_raw(gd, g3_rec)
			var show_g3: int = _MarketAppraisal.showcase_buy_price(gd, g3_rec)
			assert_true(pawn_g3 >= max_mod_sell_g2, "%s T%d: G3 Pawn (%d) >= max-mod G2 Sell (%d)" % [bid, ti, pawn_g3, max_mod_sell_g2])
			assert_true(show_g3 > std_buy_g2, "%s T%d: G3 Showcase (%d) > std G2 Buy (%d)" % [bid, ti, show_g3, std_buy_g2])
		for ti in range(4):
			var v_g4: int = _MarketAppraisal.v_appraised(gd, {"kind": "artifact", "base": bid, "tier": ti, "grade": 4, "affixes": []})
			var v_next_g0: int = _MarketAppraisal.v_appraised(gd, {"kind": "artifact", "base": bid, "tier": ti + 1, "grade": 0, "affixes": []})
			assert_true(v_g4 < v_next_g0, "%s: T%d G4 (%d) < T%d G0 (%d)" % [bid, ti, v_g4, ti + 1, v_next_g0])

	# 9) #16 Forging Parity:
	# (a) Unbound Custom Forging E[Pawn EV] < attempt_cost across all 25 (tier x grade_cap) x 22 bases
	#     under pinned #16 params: rho = 1.0, fc = 0.24 (<= 0.24 worst case), p_crit = 0.225, p_succ = 0.95
	var ref_cfg: Dictionary = ref.config()
	var p_succ: float = float(ref_cfg.max_success) / 100.0
	var p_crit: float = 0.225
	var fc_pinned: float = 0.24
	for raw_b in bases:
		var bid: String = str((raw_b as Dictionary).id)
		var bv: float = float((raw_b as Dictionary).base_value)
		for ti in range(5):
			var v_mat: float = float(ref_cfg.v_mat[ti])
			var t_scale: float = float(gd.artifact_tier(ti).value_scale)
			var max_cap: int = mini(4, ti + 2)
			for cap in range(max_cap + 1):
				var ex: Dictionary = ref.expected_grade_mults(cap, 1.0, false)
				var probs: PackedFloat64Array = ex.probs
				var fuel: int = Refinery.ceil_pos(bv * t_scale * float(ex.e_mult_pre_crit) * float(ref_cfg.base_fuel_rate) * (1.0 - fc_pinned))
				var attempt_cost: float = float(Refinery.ceil_pos(1.10 * v_mat) + fuel)
				var ev_pawn_on_succ: float = 0.0
				for g in probs.size():
					var g_c: int = mini(4, g + 1)
					var p_g: int = _MarketAppraisal.pawn_offer_raw(gd, {"kind": "artifact", "base": bid, "tier": ti, "grade": g, "affixes": []})
					var p_gc: int = _MarketAppraisal.pawn_offer_raw(gd, {"kind": "artifact", "base": bid, "tier": ti, "grade": g_c, "affixes": []})
					ev_pawn_on_succ += probs[g] * ((1.0 - p_crit) * float(p_g) + p_crit * float(p_gc))
				var ev_pawn: float = p_succ * ev_pawn_on_succ
				assert_true(ev_pawn < attempt_cost, "%s T%d cap%d: E[Pawn EV]=%.2f < cost=%.2f" % [bid, ti, cap, ev_pawn, attempt_cost])

	# (b) 1.80x Showcase strictly > single-attempt fc = 0 Bound Named Forging cost on all auto-spawnable T2-T3 G2 templates
	for raw_b in bases:
		var bid: String = str((raw_b as Dictionary).id)
		for ti in [2, 3]:
			var v_req: int = Refinery.ceil_pos(float(ref_cfg.v_mat[ti]) * float(ref_cfg.named_mat_mult[2]))
			var fuel_named: int = ref.named_fuel_from_inputs(bid, ti, 2, 0.0, 0)
			var bound_named_cost: int = fuel_named + Refinery.ceil_pos(1.10 * float(v_req))
			var show_price: int = _MarketAppraisal.showcase_buy_price(gd, {"kind": "artifact", "base": bid, "tier": ti, "grade": 2, "affixes": []})
			assert_true(show_price > bound_named_cost, "%s T%d G2: Showcase (%d) > Bound Named cost (%d)" % [bid, ti, show_price, bound_named_cost])


# --- AC-3: 8-Key add_or_merge, Tier-2 qty == 1 Splitting, & 7-Kind Market Enablement ------------

func test_ac3_eight_key_add_or_merge_tier2_split_and_seven_kind_markets() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var c := _make_char("p_merge", 2)

	# 1) Stackables merge ONLY when all 8 keys (kind, template, quality, tier, grade, bound, reserved, origin_market) match
	var base_pill := {
		"kind": "pill", "template": "tu_khi_dan", "name": "Tụ Khí Đan",
		"quality": 1, "tier": 0, "grade": 0, "bound": false, "reserved": false,
		"origin_market": "mk:a", "qty": 2, "owner_id": c.id,
	}
	var id_base: String = mkt.add_or_merge(c, base_pill.duplicate(true))
	var id_same: String = mkt.add_or_merge(c, base_pill.duplicate(true))
	assert_eq(id_same, id_base, "identical 8-key stackables merge")
	assert_eq(int(db.get_record("items", id_base).qty), 4, "merged qty == 4")

	# Differ on each of the 8 keys individually -> must NOT merge
	var diffs: Array = [
		["kind", {"kind": "material", "template": "tu_khi_dan"}],
		["template", {"template": "hoang_long_dan"}],
		["quality", {"quality": 2}],
		["tier", {"tier": 1}],
		["grade", {"grade": 1}],
		["bound", {"bound": true}],
		["reserved", {"reserved": true}],
		["origin_market", {"origin_market": "mk:b"}],
	]
	for entry in diffs:
		var field: String = str(entry[0])
		var patch: Dictionary = entry[1]
		var variant: Dictionary = base_pill.duplicate(true)
		for k in patch:
			variant[k] = patch[k]
		var new_id: String = mkt.add_or_merge(c, variant)
		assert_true(new_id != id_base, "differing on key '%s' does NOT merge" % field)

	# Missing "template" key defaults safely to "" without crashing
	var no_tpl_a := {"kind": "material", "name": "Loose", "qty": 1, "owner_id": c.id}
	var no_tpl_b := {"kind": "material", "name": "Loose", "qty": 2, "owner_id": c.id}
	var id_nt_a: String = mkt.add_or_merge(c, no_tpl_a)
	var id_nt_b: String = mkt.add_or_merge(c, no_tpl_b)
	assert_eq(id_nt_b, id_nt_a, "missing template defaults safely to '' and merges identically")
	assert_eq(int(db.get_record("items", id_nt_a).qty), 3, "missing-template merged qty == 3")

	# 2) Non-stackable kinds NEVER merge in add_or_merge
	var non_stack_samples: Array = [
		["is_phu_bao", items.phu_bao(2, "art_a", "kim", -1, "", {"owner_id": c.id})],
		["artifact", items.artifact(rng(41), 1, 2, "kim", "phi_kiem")],
		["herb", items.herb("ngung_khi_thao", 5.0)],
		["cong_phap", items.cong_phap(rng(42), 1, ["kim"])],
		["diagram_manual", items.diagram_manual("truong_xa")],
		["talisman_pattern", items.talisman_pattern("suc_dia", 2, false)],
		["storage", items.storage(3)],
		["beast_egg", {"kind": "beast_egg", "template": "egg_1", "rarity": 3, "value": 2200, "qty": 1}],
		["insect_brood", {"kind": "insect_brood", "template": "thiet_khai", "tier": 1, "value": 500, "qty": 1}],
		["treasure", items.treasure("linh_can_qua")],
	]
	for entry in non_stack_samples:
		var lbl: String = str(entry[0])
		var tpl_rec: Dictionary = entry[1]
		assert_true(ItemFactory.stack_key(tpl_rec).is_empty(), "non-stackable '%s' has empty stack_key" % lbl)
		var id1: String = mkt.add_or_merge(c, tpl_rec.duplicate(true))
		var id2: String = mkt.add_or_merge(c, tpl_rec.duplicate(true))
		assert_true(id1 != id2, "non-stackable '%s' never merges in add_or_merge" % lbl)

	# 3) Atomic qty == 1 splitting via _MarketAppraisal.split_single_unit(db, item)
	var pill_stack: Dictionary = items.pill("tay_tuy_dan", 1, 3)
	pill_stack["owner_id"] = c.id
	var pill_stack_id: String = db.add("items", pill_stack)
	var count_before_split: int = db.count("items")
	var split_pill: Dictionary = _MarketAppraisal.split_single_unit(db, db.get_record("items", pill_stack_id))
	assert_eq(db.count("items"), count_before_split + 1, "splitting qty=3 pill adds exactly 1 DB item")
	assert_eq(int(split_pill.qty), 1, "split pill has qty == 1")
	assert_true(str(split_pill.id) != pill_stack_id, "split pill gets fresh item id")
	assert_eq(int(db.get_record("items", pill_stack_id).qty), 2, "source pill stack decremented to qty == 2")
	assert_eq(str(split_pill.owner_id), c.id, "split pill keeps owner_id")

	# Calling split_single_unit on qty == 1 returns existing item with zero duplicates
	var count_before_noop: int = db.count("items")
	var same_pill: Dictionary = _MarketAppraisal.split_single_unit(db, split_pill)
	assert_eq(db.count("items"), count_before_noop, "qty == 1 split creates no duplicate record")
	assert_eq(str(same_pill.id), str(split_pill.id), "qty == 1 split returns existing item")

	# Repeat for grade >= 2 artifact_blueprint with qty = 3
	var bp_tpl_id: String = ""
	for nt in gd.named_items():
		if int(nt.get("grade", 0)) == 2 and items.is_craftable_named(str(nt.id)):
			bp_tpl_id = str(nt.id)
			break
	assert_true(bp_tpl_id != "", "found G2 craftable blueprint template")
	var bp_stack: Dictionary = items.artifact_blueprint(bp_tpl_id, 3, {"owner_id": c.id})
	var bp_stack_id: String = db.add("items", bp_stack)
	var split_bp: Dictionary = _MarketAppraisal.split_single_unit(db, db.get_record("items", bp_stack_id))
	assert_eq(int(split_bp.qty), 1, "split G2 blueprint has qty == 1")
	assert_true(str(split_bp.id) != bp_stack_id, "split G2 blueprint has new id")
	assert_eq(int(db.get_record("items", bp_stack_id).qty), 2, "source G2 blueprint left with qty == 2")

	# 4) All 7 market settlement kinds enabled in assets/data/world_generation.json
	var kinds_cfg: Dictionary = gd.file("world_generation").get("continent", {}).get("kinds", {})
	var market_kinds: Array[String] = ["village", "town", "sect_hall", "minor_seat", "market", "city", "great_seat"]
	for mk_kind in market_kinds:
		assert_true(kinds_cfg.has(mk_kind), "world_generation.continent.kinds has '%s'" % mk_kind)
		assert_true(bool(kinds_cfg[mk_kind].get("market", false)), "settlement kind '%s' has market == true" % mk_kind)
	for wild_kind in ["peak", "gorge", "lake", "forest", "ruin", "mine", "beast_lair"]:
		assert_false(bool(kinds_cfg[wild_kind].get("market", false)), "wild kind '%s' keeps market == false" % wild_kind)


# --- AC-4: 5,000-Cultivator Save/Load Budget & _ItemSets.set_of() O(1) Benchmark -----------------

func test_ac4_five_thousand_cultivator_save_load_budget_and_item_sets_perf() -> void:
	# 1) _ItemSets.set_of() on frozen GameData: < 0.05 ms avg over 1,000 lookups, zero frozen errors
	var gd_5k := _make_5k_gd()
	assert_true(gd_5k.is_frozen(), "5k GameData is frozen (ADR-0012)")
	_ItemSets.clear_cache()

	# Prime reverse index once, then benchmark 1,000 lookups
	assert_eq(_ItemSets.set_of(gd_5k, "bt-jade-vessel"), "bt-regalia", "prime lookup on frozen GameData succeeds")
	var sample_ids: Array[String] = [
		"bt-jade-vessel", "bt-pavilion-frost-seal", "bt-clear-heart-mirror",
		"lh-tu-dien", "lh-thanh-suong", "unknown-piece-1", "unknown-piece-2", "",
	]
	var t_sets_0: int = Time.get_ticks_usec()
	for i in 1000:
		var sid: String = _ItemSets.set_of(gd_5k, sample_ids[i % sample_ids.size()])
		if i % sample_ids.size() == 0:
			assert_eq(sid, "bt-regalia", "cached frozen lookup exact")
	var sets_avg_ms: float = float(Time.get_ticks_usec() - t_sets_0) / 1000.0 / 1000.0
	assert_true(sets_avg_ms < 0.05, "_ItemSets.set_of() avg %.5f ms (< 0.05 ms)" % sets_avg_ms)

	# 2) Generate full 5,000-cultivator world and populate 10 "auctions" records
	var llm := LlmService.new(gd_5k)
	llm.enabled = false
	var sess := GameSession.new(gd_5k, llm, TestFixtures.tree())
	sess.ratings_background = false
	sess.new_game(50001, {
		"mode": "roll", "name": "Tiên Thử", "gender": "male", "origin": "tan_tu",
		"playthrough_mode": "one_life",
	})
	sess.pending_event = {}

	var living_count: int = sess.db.living().size()
	assert_true(living_count >= 5000, "full world has >= 5,000 living cultivators (got %d)" % living_count)

	for k in 10:
		var lots: Array = []
		for j in 5:
			lots.append({
				"item_id": "i_bench_%d_%d" % [k, j],
				"consignor_id": "" if j % 2 == 0 else sess.player.id,
				"reserve": 2000 + j * 500,
				"reserved_listing_fee": 0 if j % 2 == 0 else 40 + j * 10,
				"hammer": 2400 + j * 600,
				"v_appraised": 2200 + j * 550,
			})
		sess.db.add("auctions", {
			"place_id": "bench_place_%d" % k,
			"status": "announced" if k < 7 else "open",
			"fire_season": 4816 + k,
			"reserve": 2000 + k * 100,
			"reserved_listing_fee": 40 + k * 5,
			"hammer": 0,
			"eval_cache": {"p1|i1": {"g_eval": 0.45, "wins_b": 4, "wins_a": 2}},
			"lots": lots,
		})
	assert_eq(sess.db.count("auctions"), 10, "10 populated auctions records")

	# 3) Measure save (to_dict + SaveStore.write) and load (SaveStore.read + load_dict) off-thread
	var store := SaveStore.new(_TMP_SAVE_ROOT)
	var save_result: Dictionary = {}
	var save_thread := Thread.new()
	var t_save_0: int = Time.get_ticks_usec()
	save_thread.start(func() -> void:
		var doc: Dictionary = sess.to_dict()
		save_result["err"] = store.write("mk001_5k", doc)
	)
	save_thread.wait_to_finish()
	var save_s: float = float(Time.get_ticks_usec() - t_save_0) / 1_000_000.0

	assert_eq(int(save_result.get("err", ERR_BUG)), OK, "5k SaveStore.write succeeded")
	var saved_f := FileAccess.open(store.describe_path("mk001_5k"), FileAccess.READ)
	var saved_bytes: int = saved_f.get_length() if saved_f != null else 0
	if saved_f != null:
		saved_f.close()
	var size_mib: float = float(saved_bytes) / (1024.0 * 1024.0)
	assert_true(saved_bytes > 0 and size_mib <= 25.0, "5k JSON snapshot %.2f MiB <= 25.0 MiB" % size_mib)
	assert_true(save_s <= 2.0, "5k save elapsed %.3f s <= 2.0 s" % save_s)

	var llm2 := LlmService.new(gd_5k)
	llm2.enabled = false
	var sess2 := GameSession.new(gd_5k, llm2, TestFixtures.tree())
	sess2.ratings_background = false
	var load_result: Dictionary = {}
	var load_thread := Thread.new()
	var t_load_0: int = Time.get_ticks_usec()
	load_thread.start(func() -> void:
		var doc: Variant = store.read("mk001_5k")
		load_result["res"] = sess2.load_dict(doc)
	)
	load_thread.wait_to_finish()
	var load_s: float = float(Time.get_ticks_usec() - t_load_0) / 1_000_000.0

	var lr: Dictionary = load_result.get("res", {})
	assert_true(bool(lr.get("ok", false)), "5k off-thread load_dict succeeded: %s" % str(lr.get("lines", [])))
	assert_true(load_s <= 2.0, "5k load elapsed %.3f s <= 2.0 s" % load_s)
	assert_eq(sess2.db.count("auctions"), 10, "all 10 auctions survived 5k round-trip")
	assert_eq(typeof(sess2.db.get_record("auctions", "c1")["fire_season"]), TYPE_INT, "5k auction fire_season coerced to int")
	print("[AC-4 BENCH] living=%d json=%.2f MiB save=%.3fs load=%.3fs item_sets_avg=%.5fms" % [
		living_count, size_mib, save_s, load_s, sets_avg_ms,
	])

	store.delete("mk001_5k")
	sess.shutdown()
	sess2.shutdown()
