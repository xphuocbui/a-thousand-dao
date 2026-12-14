extends DaoTestSuite
## Comprehensive Act X (Elixirs, Arrays & Heavenly Treasures) unit coverage:
## - Live catalogue counts & invariants (28 herbs, 35 pills, 12 abode arrays, 14 treasures)
## - PillEffects wave-3 handlers: `element_purity` & `dual_cleanse` + ItemCard summaries
## - TreasureEffects wave-3 handlers (all 7) + `max_uses` in `c.pill_uses` + anti-loop guard
## - Cave Abode Formations: all 9 live StatSheet levers, negative `qi_deviation_pct`,
##   `always` vs `home`, GameQuery.abode() unbuilt array catalogue & AbodeScreen dispatch
## - Auction House `"treasure"` category & pools
## - 100% VI/EN L10n (`name`, `desc`, `lore`) across all 88 entries + ItemCardView/WikiData lore


func _make_loc() -> Loc:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	return Loc.new(cfg, TranslationDomain.new(), "", "res://assets/data/l10n", gd)


func test_act10_catalogue_counts_and_invariants() -> void:
	var gd: GameData = game_data()
	var herbs: Array = gd.herbs()
	var recipes: Array = gd.recipes()
	var formations: Array = Array(gd.file("crafting_formations").get("formations", []))
	var treasures: Array = Array(gd.file("items_treasures").get("treasures", []))

	assert_eq(herbs.size(), 28, "items_herbs.json has 28 herbs (11 base + 17 Act X)")
	assert_eq(recipes.size(), 35, "items_recipes.json has 35 pill recipes (12 base + 22 Act X + 1 tay_mach_dan)")
	assert_eq(formations.size(), 12, "crafting_formations.json has 12 abode arrays (3 base + 9 Act X)")
	assert_eq(treasures.size(), 14, "items_treasures.json has 14 heavenly treasures (3 base + 11 Act X)")

	# Exact 5 canonical basic herbs preserved; every new herb has >= 2 elements and >= 1 base element
	var base_els: Array = gd.element_cycle()
	var basic_count: int = 0
	var r1_count: int = 0
	for raw_h in herbs:
		var h: Dictionary = raw_h as Dictionary
		if ItemFactory.is_basic_herb(h):
			basic_count += 1
		else:
			var hels: Array = ItemFactory.herb_elements(h)
			assert_true(hels.size() >= 2, "non-basic herb %s has >= 2 elements" % str(h.id))
			var has_base: bool = false
			for e in hels:
				if base_els.has(str(e)):
					has_base = true
					break
			assert_true(has_base, "herb %s pairs at least one base element for Formula G" % str(h.id))
		if int(h.get("rarity", 0)) == 1:
			r1_count += 1
	assert_eq(basic_count, 5, "exact 5 canonical basic herbs preserved")
	assert_eq(r1_count, 3, "zero new R1 herbs added (preserves MapProduction settlement cap)")

	# Breakthrough main herbs locked at 4; repeatable pills populate all 5 Market #20 tiers
	assert_eq(Market.breakthrough_main_herbs(gd).size(), 4, "breakthrough_main_herbs stays strictly at 4")
	var tier_hits := [0, 0, 0, 0, 0]
	for raw_r in recipes:
		var r: Dictionary = raw_r as Dictionary
		var fx: Dictionary = Dictionary(r.get("effect", {}))
		if str(fx.get("type", "")) == "breakthrough" or int(fx.get("max_uses", 0)) > 0:
			continue
		var ti: int = clampi(CraftEconomy.tier_of(gd, float(r.get("price", 0.0))) - 1, 0, 4)
		tier_hits[ti] = int(tier_hits[ti]) + 1
	for ti in 5:
		assert_true(int(tier_hits[ti]) >= 1, "Market #20 repeatable pill tier %d has >= 1 recipe" % (ti + 1))

	# Economy auction weights & event budget treasure hooks
	var wmap: Dictionary = Dictionary(gd.file("economy").get("auction", {}).get("house_category_weights", {}))
	assert_eq(int(wmap.get("artifact", 0)), 34, "auction artifact weight preserved at 34")
	assert_eq(int(wmap.get("treasure", 0)), 4, "auction treasure weight enabled at 4")
	var w_sum: int = 0
	for k in wmap.keys():
		w_sum += int(wmap[k])
	assert_eq(w_sum, 100, "auction house_category_weights sums to 100")

	var eb: Dictionary = Dictionary(gd.file("events_budgets").get("per_realm", {}))
	assert_true(Array(eb.get("luyen_khi", {}).get("treasures", [])).is_empty(), "luyen_khi drops no heavenly treasures")
	var seen_tr := {}
	for rk in ["truc_co", "ket_dan", "nguyen_anh", "hoa_than"]:
		for tid in Array(eb.get(rk, {}).get("treasures", [])):
			seen_tr[str(tid)] = true
	for raw_t in treasures:
		var tid: String = str((raw_t as Dictionary).get("id", ""))
		if tid == "dao_an":
			assert_false(seen_tr.has(tid), "retired dao_an excluded from event budgets")
		else:
			assert_true(seen_tr.has(tid), "treasure %s registered in events_budgets.json" % tid)


func test_act10_pill_element_purity_and_dual_cleanse() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"moc": 60.0, "kim": 50.0}, 55, 2, 0)
	c.id = db.add("people", c.to_dict())
	var sheet := StatSheet.build(c, gd, db, null)

	# 1) element_purity: rejects missing element root (keeps pill)
	var no_root_id: String = db.add("items", {
		"kind": "pill", "template": "xich_diem_tinh_can_dan", "name": "Xích Diễm Tịnh Căn Đan",
		"owner_id": c.id, "quality": 0, "qty": 1
	})
	var r_miss: Dictionary = PillEffects.consume(c, gd, db, sheet, no_root_id)
	assert_false(bool(r_miss.get("ok", true)), "element_purity refuses when target root is absent")
	assert_false(db.get_record("items", no_root_id).is_empty(), "refused element_purity pill is kept")

	# 2) element_purity: raises matching root, emits changes, enforces max_uses (2)
	var kim_pill_id: String = db.add("items", {
		"kind": "pill", "template": "canh_kim_tinh_can_dan", "name": "Canh Kim Tịnh Căn Đan",
		"owner_id": c.id, "quality": 0, "qty": 3
	})
	var card_ep: Dictionary = ItemCard.build(gd, db.get_record("items", kim_pill_id))
	assert_eq(str(card_ep.header.get("template", "")), "canh_kim_tinh_can_dan", "ItemCard header exposes template")
	var eff_text_ep: String = ""
	for p in Array(card_ep.get("properties", [])):
		if str((p as Dictionary).get("label", "")) == "Effect":
			eff_text_ep = str((p as Dictionary).get("value", ""))
	assert_true(eff_text_ep.contains("purity"), "ItemCard summarizes element_purity effect: %s" % eff_text_ep)

	var before_k: float = c.linh_can.purity("kim")
	var r1: Dictionary = PillEffects.consume(c, gd, db, sheet, kim_pill_id)
	assert_true(bool(r1.get("ok", false)), "1st element_purity succeeds")
	assert_true(c.linh_can.purity("kim") > before_k, "kim purity raised")
	assert_eq(Array(r1.get("changes", [])).size(), 1, "element_purity records root change")
	var r2: Dictionary = PillEffects.consume(c, gd, db, sheet, kim_pill_id)
	assert_true(bool(r2.get("ok", false)), "2nd element_purity succeeds (max_uses=2)")
	var r3: Dictionary = PillEffects.consume(c, gd, db, sheet, kim_pill_id)
	assert_false(bool(r3.get("ok", true)), "3rd element_purity blocked by max_uses=2")

	# 3) element_purity: rejects when target root is already >= 100
	var c_max := TestFixtures.character({"kim": 100.0}, 55, 2, 0)
	c_max.id = db.add("people", c_max.to_dict())
	var sh_max := StatSheet.build(c_max, gd, db, null)
	var max_pill_id: String = db.add("items", {
		"kind": "pill", "template": "canh_kim_tinh_can_dan", "name": "Canh Kim Tịnh Căn Đan",
		"owner_id": c_max.id, "quality": 0, "qty": 1
	})
	var r_at_max: Dictionary = PillEffects.consume(c_max, gd, db, sh_max, max_pill_id)
	assert_false(bool(r_at_max.get("ok", true)), "element_purity refuses when root already at 100")

	# 4) dual_cleanse: refuses when both clear; washes both dan_doc and tam_ma with cleanse floor at high dan_doc
	var dc_id: String = db.add("items", {
		"kind": "pill", "template": "thanh_hu_tinh_tran_dan", "name": "Thanh Hư Tịnh Trần Đan",
		"owner_id": c.id, "quality": 0, "qty": 2
	})
	var card_dc: Dictionary = ItemCard.build(gd, db.get_record("items", dc_id))
	var eff_text_dc: String = ""
	for p in Array(card_dc.get("properties", [])):
		if str((p as Dictionary).get("label", "")) == "Effect":
			eff_text_dc = str((p as Dictionary).get("value", ""))
	assert_true(
		eff_text_dc.contains("đan độc") and eff_text_dc.contains("tâm ma"),
		"ItemCard summarizes dual_cleanse effect: %s" % eff_text_dc
	)
	c.dan_doc = 0.0
	c.tam_ma = 0.0
	var r_dc_clear: Dictionary = PillEffects.consume(c, gd, db, sheet, dc_id)
	assert_false(bool(r_dc_clear.get("ok", true)), "dual_cleanse refuses when both dan_doc and tam_ma are 0")
	c.dan_doc = 95.0
	c.tam_ma = 50.0
	var r_dc_ok: Dictionary = PillEffects.consume(c, gd, db, sheet, dc_id)
	assert_true(bool(r_dc_ok.get("ok", false)), "dual_cleanse succeeds at high dan_doc (cleanse_potency_floor)")
	assert_true(c.dan_doc < 95.0, "dual_cleanse lowered dan_doc")
	assert_true(c.tam_ma < 50.0, "dual_cleanse lowered tam_ma")


func test_act10_all_seven_treasure_handlers_and_caps() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var items := ItemFactory.new(gd)

	# 1) variant_catalyst (derived `bang` + innate `hu_khong`)
	var c_no_thuy := TestFixtures.character({"hoa": 60.0}, 55, 2, 0)
	c_no_thuy.id = db.add("people", c_no_thuy.to_dict())
	var ice_rec := items.treasure("han_bang_linh_phach")
	ice_rec["owner_id"] = c_no_thuy.id
	var ice_id1: String = db.add("items", ice_rec)
	var r_ice_refuse: Dictionary = TreasureEffects.use(c_no_thuy, gd, db, rng(10), ice_id1)
	assert_false(bool(r_ice_refuse.get("ok", true)), "derived variant_catalyst refuses without required parent root")
	assert_eq(str(r_ice_refuse.get("reason", "")), "requirement_unmet")

	var c_thuy := TestFixtures.character({"thuy": 55.0}, 55, 2, 0)
	c_thuy.id = db.add("people", c_thuy.to_dict())
	var ice_rec2 := items.treasure("han_bang_linh_phach")
	ice_rec2["owner_id"] = c_thuy.id
	ice_rec2["qty"] = 2
	var ice_id2: String = db.add("items", ice_rec2)
	var r_ice_ok: Dictionary = TreasureEffects.use(c_thuy, gd, db, rng(11), ice_id2)
	assert_true(bool(r_ice_ok.get("ok", false)), "derived variant_catalyst awakens bang when thuy owned")
	assert_true(c_thuy.linh_can.variants.has("bang"), "bang variant root awakened")
	assert_eq(int(c_thuy.pill_uses.get("han_bang_linh_phach", 0)), 1, "treasure usage recorded in c.pill_uses")
	var r_ice_cap: Dictionary = TreasureEffects.use(c_thuy, gd, db, rng(12), ice_id2)
	assert_false(bool(r_ice_cap.get("ok", true)), "max_uses=1 blocks second han_bang_linh_phach")
	assert_eq(str(r_ice_cap.get("reason", "")), "max_uses_reached")

	# Already-owned derived variant deepens weakest parent
	var c_has_bang := TestFixtures.character({"thuy": 50.0}, 55, 2, 0)
	c_has_bang.linh_can.variants["bang"] = 50.0
	c_has_bang.id = db.add("people", c_has_bang.to_dict())
	var ice_rec3 := items.treasure("han_bang_linh_phach")
	ice_rec3["owner_id"] = c_has_bang.id
	var ice_id3: String = db.add("items", ice_rec3)
	var r_ice_deep: Dictionary = TreasureEffects.use(c_has_bang, gd, db, rng(13), ice_id3)
	assert_true(bool(r_ice_deep.get("ok", false)), "already-owned derived variant deepens parent")
	assert_true(c_has_bang.linh_can.purity("thuy") > 50.0, "parent thuy purity raised")

	# Innate `hu_khong` respects void_max_elements
	var c_five := TestFixtures.character({"kim": 40.0, "moc": 40.0, "thuy": 40.0, "hoa": 40.0, "tho": 40.0}, 55, 3, 0)
	c_five.id = db.add("people", c_five.to_dict())
	var void_rec1 := items.treasure("thai_hu_khong_tinh")
	void_rec1["owner_id"] = c_five.id
	var void_id1: String = db.add("items", void_rec1)
	var r_void_refuse: Dictionary = TreasureEffects.use(c_five, gd, db, rng(14), void_id1)
	assert_false(bool(r_void_refuse.get("ok", true)), "hu_khong refuses 5-root character above void_max_elements")

	var c_one := TestFixtures.character({"kim": 60.0}, 55, 3, 0)
	c_one.id = db.add("people", c_one.to_dict())
	var void_rec2 := items.treasure("thai_hu_khong_tinh")
	void_rec2["owner_id"] = c_one.id
	var void_id2: String = db.add("items", void_rec2)
	var r_void_ok: Dictionary = TreasureEffects.use(c_one, gd, db, rng(15), void_id2)
	assert_true(bool(r_void_ok.get("ok", false)), "hu_khong awakens on 1-root character")
	assert_true(c_one.linh_can.variants.has("hu_khong"), "hu_khong variant awakened")

	# 2) targeted_purity (cap: 100 vs cap: -1)
	var c_tp := TestFixtures.character({"kim": 92.0, "moc": 50.0}, 55, 2, 0)
	c_tp.id = db.add("people", c_tp.to_dict())
	var dew_rec := items.treasure("ngu_sac_linh_lo")
	dew_rec["owner_id"] = c_tp.id
	var dew_id: String = db.add("items", dew_rec)
	var r_tp_prompt: Dictionary = TreasureEffects.use(c_tp, gd, db, rng(16), dew_id, "")
	assert_true(bool(r_tp_prompt.get("needs_element", false)), "multi-root targeted_purity prompts needs_element")
	assert_eq(str(r_tp_prompt.get("preview_kind", "")), "targeted_purity")
	var tp_lines: Array = TreasureEffects.preview_lines(
		c_tp, gd, Array(r_tp_prompt.options), dew_id, "targeted_purity", Dictionary(r_tp_prompt.preview_fx)
	)
	assert_eq(tp_lines.size(), Array(r_tp_prompt.options).size() + 1, "targeted_purity preview has header + options")
	var r_tp_ok: Dictionary = TreasureEffects.use(c_tp, gd, db, rng(17), dew_id, "kim")
	assert_true(bool(r_tp_ok.get("ok", false)), "ngu_sac_linh_lo refines chosen kim root")
	assert_near(c_tp.linh_can.purity("kim"), 100.0, 1e-6, "ngu_sac_linh_lo respects cap=100")

	var lotus_rec := items.treasure("thai_at_tinh_can_lien")
	lotus_rec["owner_id"] = c_tp.id
	var lotus_id: String = db.add("items", lotus_rec)
	var r_lotus_ok: Dictionary = TreasureEffects.use(c_tp, gd, db, rng(18), lotus_id, "kim")
	assert_true(bool(r_lotus_ok.get("ok", false)), "thai_at_tinh_can_lien (cap=-1) refines past 100")
	assert_true(c_tp.linh_can.purity("kim") > 100.0, "cap=-1 raises purity above 100")

	# 3) cleanse_tolerance (capped-recipe-only decrement + anti-loop + no-op refusal!)
	var c_ct_noop := TestFixtures.character({"thuy": 50.0}, 55, 2, 0)
	c_ct_noop.dan_doc = 0.0
	c_ct_noop.tam_ma = 0.0
	c_ct_noop.pill_uses = {"tu_khi_dan": 5, "ngo_dao_co_tra": 1}
	c_ct_noop.id = db.add("people", c_ct_noop.to_dict())
	var sp_noop_rec := items.treasure("tay_tran_linh_tuyen")
	sp_noop_rec["owner_id"] = c_ct_noop.id
	var sp_noop_id: String = db.add("items", sp_noop_rec)
	var r_ct_noop: Dictionary = TreasureEffects.use(c_ct_noop, gd, db, rng(190), sp_noop_id)
	assert_false(
		bool(r_ct_noop.get("ok", true)),
		"cleanse_tolerance refuses when dan_doc=0, tam_ma=0, and pill_uses holds only repeatable pills"
	)
	assert_eq(str(r_ct_noop.get("reason", "")), "nothing_to_cleanse")
	assert_false(db.get_record("items", sp_noop_id).is_empty(), "refused tay_tran_linh_tuyen is not consumed")
	assert_eq(int(c_ct_noop.pill_uses.get("tu_khi_dan", -1)), 5, "repeatable pill_uses untouched on refusal")
	assert_eq(int(c_ct_noop.pill_uses.get("tay_tran_linh_tuyen", 0)), 0, "refused treasure does not record own use")

	var c_ct := TestFixtures.character({"thuy": 50.0}, 55, 2, 0)
	c_ct.dan_doc = 70.0
	c_ct.tam_ma = 40.0
	c_ct.pill_uses = {"khai_ngo_dan": 2, "tu_khi_dan": 4, "ngo_dao_co_tra": 1}
	c_ct.id = db.add("people", c_ct.to_dict())
	var sp_rec := items.treasure("tay_tran_linh_tuyen")
	sp_rec["owner_id"] = c_ct.id
	sp_rec["qty"] = 2
	var sp_id: String = db.add("items", sp_rec)
	var r_ct_ok: Dictionary = TreasureEffects.use(c_ct, gd, db, rng(19), sp_id)
	assert_true(bool(r_ct_ok.get("ok", false)), "tay_tran_linh_tuyen succeeds")
	assert_near(c_ct.dan_doc, 0.0, 1e-6, "clears dan_doc to 0")
	assert_true(c_ct.tam_ma < 40.0, "lowers tam_ma")
	assert_eq(int(c_ct.pill_uses.get("khai_ngo_dan", -1)), 1, "decrements capped recipe pill_uses 2 -> 1")
	assert_eq(int(c_ct.pill_uses.get("tu_khi_dan", -1)), 4, "NEVER decrements repeatable (max_uses==0) pill_uses")
	assert_eq(int(c_ct.pill_uses.get("ngo_dao_co_tra", -1)), 1, "NEVER decrements treasure uses (anti-loop)")
	assert_eq(int(c_ct.pill_uses.get("tay_tran_linh_tuyen", -1)), 1, "records own use=1")
	var r_ct_cap: Dictionary = TreasureEffects.use(c_ct, gd, db, rng(20), sp_id)
	assert_false(bool(r_ct_cap.get("ok", true)), "cannot chain second tay_tran_linh_tuyen")

	# 4) dao_tea
	var c_tea := TestFixtures.character({"moc": 50.0}, 50, 2, 0)
	c_tea.tam_ma = 30.0
	c_tea.tree_points = 0
	var ngo_before: int = c_tea.base_stat("ngo_tinh")
	c_tea.id = db.add("people", c_tea.to_dict())
	var tea_rec := items.treasure("ngo_dao_co_tra")
	tea_rec["owner_id"] = c_tea.id
	var tea_id: String = db.add("items", tea_rec)
	var r_tea: Dictionary = TreasureEffects.use(c_tea, gd, db, rng(21), tea_id)
	assert_true(bool(r_tea.get("ok", false)), "ngo_dao_co_tra succeeds")
	assert_true(c_tea.tree_points >= 1, "grants Dao Do tree point")
	assert_true(c_tea.base_stat("ngo_tinh") > ngo_before, "raises ngo_tinh")
	assert_true(c_tea.tam_ma < 30.0, "calms tam_ma")

	# 5) abode_vein_core (refuses rented/settled rooms; succeeds on owned cave abode + invalidates TalentPlace cache)
	var c_av := TestFixtures.character({"tho": 60.0}, 55, 2, 0)
	c_av.id = db.add("people", c_av.to_dict())
	var rented_id: String = db.add("places", {
		"name": "Rented Town Room", "kind": "city", "density": 1.0,
		"qi": {
			"settled": true,
			"base": {"kim": 20, "moc": 20, "thuy": 20, "hoa": 20, "tho": 20},
			"residences": {c_av.id: {"grade": 1, "settled": true}},
			"layer3": []
		}
	})
	c_av.home_id = rented_id
	c_av.location_id = rented_id
	var core_rec := items.treasure("dia_mach_linh_tam")
	core_rec["owner_id"] = c_av.id
	var core_id: String = db.add("items", core_rec)
	assert_false(
		CaveAbode.is_abode(CaveAbode.home_rec(db.get_record("places", rented_id).qi, c_av.id)),
		"rented/settled residence is not an owned cave abode"
	)
	var r_av_rented: Dictionary = TreasureEffects.use(c_av, gd, db, rng(219), core_id, "hoa")
	assert_false(bool(r_av_rented.get("ok", true)), "abode_vein_core refuses on rented/settled residence")
	assert_eq(str(r_av_rented.get("reason", "")), "not_an_abode")
	assert_false(db.get_record("items", core_id).is_empty(), "refused dia_mach_linh_tam is kept")
	assert_eq(int(c_av.pill_uses.get("dia_mach_linh_tam", 0)), 0, "refused dia_mach_linh_tam does not record use")

	var home_id: String = db.add("places", {
		"name": "Test Abode", "kind": "wild", "density": 1.0,
		"qi": {
			"base": {"kim": 20, "moc": 20, "thuy": 20, "hoa": 20, "tho": 20},
			"abode": {"owner": c_av.id, "state": "open", "grade": 1, "slots": 2, "order": [], "dormant": []},
			"layer3": []
		}
	})
	assert_true(
		CaveAbode.is_abode(CaveAbode.home_rec(db.get_record("places", home_id).qi, c_av.id)),
		"owned cave abode satisfies CaveAbode.is_abode"
	)
	c_av.home_id = home_id
	c_av.location_id = "elsewhere"
	var r_av_away: Dictionary = TreasureEffects.use(c_av, gd, db, rng(22), core_id, "hoa")
	assert_false(bool(r_av_away.get("ok", true)), "abode_vein_core refuses while away from home")
	c_av.location_id = home_id
	var r_av_prompt: Dictionary = TreasureEffects.use(c_av, gd, db, rng(23), core_id, "")
	assert_true(bool(r_av_prompt.get("needs_element", false)), "abode_vein_core prompts base element")
	assert_eq(str(r_av_prompt.get("preview_kind", "")), "abode_vein_core")
	var av_lines: Array = TreasureEffects.preview_lines(
		c_av, gd, Array(r_av_prompt.options), core_id, "abode_vein_core", Dictionary(r_av_prompt.preview_fx)
	)
	assert_eq(av_lines.size(), 6, "abode_vein_core preview has header + 5 base elements")
	var q_cache: Dictionary = {}
	db.ensure_people_soa({"gd": gd})
	var q_idx: int = int(db.s2_place_to_idx_view().get(home_id, -1))
	assert_true(q_idx >= 0, "home_id registered in s2_place_to_idx_view")
	var q_packed_before: float = TalentPlace.place_q_packed(gd, db, q_cache)[q_idx]
	var d_before: float = float(LandQi.stacked_density(gd, c_av, db.get_record("places", home_id).qi, 1.0, 0.0).total)
	var r_av_ok: Dictionary = TreasureEffects.use(c_av, gd, db, rng(24), core_id, "hoa")
	assert_true(bool(r_av_ok.get("ok", false)), "abode_vein_core anchors at owned cave abode")
	var l3_after: Array = Array(db.get_record("places", home_id).qi.get("layer3", []))
	assert_eq(l3_after.size(), 1, "appends permanent layer3 vein entry")
	var d_after: float = float(LandQi.stacked_density(gd, c_av, db.get_record("places", home_id).qi, 1.0, 0.0).total)
	assert_true(d_after > d_before, "layer3 vein entry immediately raises LandQi.stacked_density")
	var q_packed_after: float = TalentPlace.place_q_packed(gd, db, q_cache)[q_idx]
	assert_true(
		q_packed_after > q_packed_before,
		"TalentPlace.place_q_packed immediately reflects anchored layer3 vein (invalidate_place_q fired)"
	)
	assert_near(q_packed_after, d_after, 1e-6, "place_q_packed matches updated stacked density")
	TalentPlace.evict_db_cache(db.get_instance_id())

	# 6) soul_longevity (`bat_tu_thanh_moc_tam` + `cuu_chuyen_dinh_hon_chau`)
	var c_sl := TestFixtures.character({"moc": 60.0}, 50, 3, 0)
	c_sl.vitality = 0.20
	c_sl.tam_ma = 45.0
	var th_before: int = c_sl.base_stat("than_hon")
	c_sl.id = db.add("people", c_sl.to_dict())
	var wood_rec := items.treasure("bat_tu_thanh_moc_tam")
	wood_rec["owner_id"] = c_sl.id
	var wood_id: String = db.add("items", wood_rec)
	var r_wood: Dictionary = TreasureEffects.use(c_sl, gd, db, rng(25), wood_id)
	assert_true(bool(r_wood.get("ok", false)), "bat_tu_thanh_moc_tam succeeds")
	assert_true(c_sl.lifespan_bonus > 0.0, "grants lifespan bonus")
	assert_near(c_sl.vitality, 1.0, 1e-6, "restores vitality to 100%")
	var pearl_rec := items.treasure("cuu_chuyen_dinh_hon_chau")
	pearl_rec["owner_id"] = c_sl.id
	var pearl_id: String = db.add("items", pearl_rec)
	var r_pearl: Dictionary = TreasureEffects.use(c_sl, gd, db, rng(26), pearl_id)
	assert_true(bool(r_pearl.get("ok", false)), "cuu_chuyen_dinh_hon_chau succeeds")
	assert_true(c_sl.base_stat("than_hon") > th_before, "raises than_hon")
	assert_true(c_sl.tam_ma < 45.0, "reduces tam_ma")

	# 7) craft_catalyst (`thien_cong_dao_tinh`)
	var c_cc := TestFixtures.character({"hoa": 60.0}, 55, 2, 0)
	c_cc.id = db.add("people", c_cc.to_dict())
	var cc_rec := items.treasure("thien_cong_dao_tinh")
	cc_rec["owner_id"] = c_cc.id
	var cc_id: String = db.add("items", cc_rec)
	var sh_before := StatSheet.build(c_cc, gd, db, null)
	var ref_before: float = sh_before.total("refining_success")
	var r_cc: Dictionary = TreasureEffects.use(c_cc, gd, db, rng(27), cc_id, "", {"abs_season": 40})
	assert_true(bool(r_cc.get("ok", false)), "thien_cong_dao_tinh succeeds")
	assert_true(c_cc.skill_level("luyen_khi") >= 1, "grants luyen_khi skill XP/levels")
	assert_eq(c_cc.interaction_buffs.size(), 1, "appends timed interaction_buff")
	assert_true(int(c_cc.interaction_buffs[0].expires_season) > 40, "buff expires after abs_season")
	var sh_after := StatSheet.build(c_cc, gd, db, null)
	assert_true(sh_after.total("refining_success") > ref_before, "timed craft_catalyst buff applies on StatSheet")


func test_act10_formations_statsheet_and_abode_screen_array_catalogue() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var home_id: String = db.add("places", {
		"name": "Array Peak", "kind": "wild", "density": 1.0,
		"qi": {
			"base": {"kim": 20, "moc": 20, "thuy": 20, "hoa": 20, "tho": 20},
			"abode": {"owner": "p_arr", "grade": 5, "slots": 6, "order": [], "dormant": []}
		}
	})
	var c := TestFixtures.character({"tho": 50.0}, 55, 2, 0)
	c.id = "p_arr"
	c.home_id = home_id
	c.location_id = home_id
	c.formations = {
		"dia_hoa_dan": 2,
		"linh_cham_bao": 2,
		"thanh_mac_phu": 2,
		"tinh_tam_tran": 2,
		"thanh_tuyen_tran": 2,
		"an_vu_tran": 2,
		"ngu_thu_vien": 2,
		"dan_van_tran": 2,
		"ngu_hanh_dinh": 2,
	}
	var sh_home := StatSheet.build(c, gd, db, null)
	assert_true(sh_home.total("alchemy_success") > 0.0, "dia_hoa_dan adds alchemy_success at home")
	assert_true(sh_home.total("refining_success") > 0.0, "linh_cham_bao adds refining_success at home")
	assert_true(sh_home.total("talisman_success") > 0.0, "thanh_mac_phu adds talisman_success at home")
	assert_true(sh_home.total("tam_ma_resist_pct") > 0.0, "tinh_tam_tran adds tam_ma_resist_pct at home")
	assert_true(sh_home.total("dan_doc_decay") > 0.0, "thanh_tuyen_tran adds dan_doc_decay at home")
	assert_true(sh_home.total("stealth") > 0.0, "an_vu_tran adds stealth at home")
	assert_true(sh_home.total("companion_power_pct") > 0.0, "ngu_thu_vien adds companion_power_pct at home")
	assert_true(sh_home.total("pill_effect_pct") > 0.0, "dan_van_tran adds pill_effect_pct at home")
	assert_true(sh_home.total("qi_deviation_pct") < 0.0, "ngu_hanh_dinh reduces qi_deviation_pct negatively")

	# Away from home: ngu_thu_vien persists (always), home-only arrays drop to 0
	c.location_id = "away_place"
	var sh_away := StatSheet.build(c, gd, db, null)
	assert_true(sh_away.total("companion_power_pct") > 0.0, "ngu_thu_vien persists while travelling (always)")
	assert_near(sh_away.total("alchemy_success"), 0.0, 1e-6, "home-only alchemy array inactive away from home")
	assert_near(sh_away.total("qi_deviation_pct"), 0.0, 1e-6, "home-only qi_deviation array inactive away from home")

	# AbodeScreen dispatches `formation_build` for catalogue entries with kind == "array"
	var ab: AbodeScreen = auto_free(AbodeScreen.new()) as AbodeScreen
	add_child(ab)
	var v: Dictionary = AbodeScreen.sample_view()
	v["catalogue"] = [
		{
			"id": "dia_hoa_dan",
			"name": "Địa Hỏa Tụ Đan Trận",
			"desc": "Earth-fire hearth array.",
			"applies": "home",
			"stat": "alchemy_success",
			"per_level": 8.0,
			"gain": "+8 alchemy_success",
			"next_cost": {"lt": 160, "materials": 1, "seasons": 1},
			"upkeep": 12,
			"upkeep_unit": "year",
			"kind": "array",
			"max": 3,
			"free_level": 3,
			"ok": true,
			"reason": "",
			"share": false,
		}
	]
	var emitted: Array = []
	ab.action_requested.connect(func(act: String, args: Array): emitted.append([act, args]))
	ab.show_view(v, "", false)
	var build_btn: Button = ab.find_child("Build_dia_hoa_dan", true, false) as Button
	assert_true(build_btn != null, "AbodeScreen renders Build button for unbuilt array")
	build_btn.pressed.emit()
	var confirm_btn: Button = ab.find_child("Confirm", true, false) as Button
	assert_true(confirm_btn != null, "AbodeScreen arms confirmation for array build")
	confirm_btn.pressed.emit()
	assert_eq(emitted, [["formation_build", ["dia_hoa_dan"]]], "AbodeScreen dispatches formation_build")


func test_act10_auction_treasure_lots_and_bilingual_lore_coverage() -> void:
	var gd: GameData = game_data()
	var items := ItemFactory.new(gd)
	var pools: Dictionary = MarketAuctions._Pool.house_pool_for(gd, items)
	assert_true(Array(pools.get("treasures_city", [])).size() >= 6, "city auction treasure pool populated")
	assert_true(Array(pools.get("treasures_gs", [])).size() >= 11, "great_seat auction treasure pool populated")
	assert_false(Array(pools.get("treasures_gs", [])).has("dao_an"), "dao_an excluded from auction treasure pool")
	assert_false(Array(pools.get("treasures_gs", [])).has("dao_slip"), "dao_slip excluded from auction treasure pool")

	var tr_draws: int = 0
	var r_auc := rng(20261206)
	for _i in 600:
		if MarketAuctions.pick_house_category(gd, r_auc) == "treasure":
			tr_draws += 1
	assert_true(tr_draws > 5, "auction pick_house_category draws treasure lots (got %d/600)" % tr_draws)

	# 100% VI & EN name, desc, lore coverage across all 88 records
	var loc: Loc = _make_loc()
	var domains := [
		["items_herbs", gd.herbs()],
		["items_recipes", gd.recipes()],
		["crafting_formations", Array(gd.file("crafting_formations").get("formations", []))],
		["items_treasures", Array(gd.file("items_treasures").get("treasures", []))],
	]
	for locale in ["vi", "en"]:
		loc.set_locale(str(locale))
		for dom_pair in domains:
			var dom: String = str(dom_pair[0])
			var recs: Array = Array(dom_pair[1])
			for raw_rec in recs:
				var rid: String = str((raw_rec as Dictionary).get("id", ""))
				assert_true(
					loc.resolve_optional_data(dom, rid, "name") != "",
					"%s/%s:%s has non-empty name" % [locale, dom, rid]
				)
				assert_true(
					loc.resolve_optional_data(dom, rid, "desc") != "",
					"%s/%s:%s has non-empty desc" % [locale, dom, rid]
				)
				assert_true(
					loc.resolve_optional_data(dom, rid, "lore") != "",
					"%s/%s:%s has non-empty lore" % [locale, dom, rid]
				)

	# ItemCardView + WikiData resolve Act X lore cleanly in VI & EN
	loc.set_locale("en")
	var herb_card: Dictionary = ItemCard.build(gd, items.herb("han_suong_lien", 50.0))
	assert_true(
		ItemCardView.resolve_card_lore(herb_card, loc) != "",
		"ItemCardView.resolve_card_lore resolves Act X herb lore"
	)
	var pill_card: Dictionary = ItemCard.build(gd, items.pill("ngoc_tuy_dan", 2, 1))
	assert_true(
		ItemCardView.resolve_card_lore(pill_card, loc) != "",
		"ItemCardView.resolve_card_lore resolves Act X pill lore"
	)
	var tr_card: Dictionary = ItemCard.build(gd, items.treasure("ngo_dao_co_tra"))
	assert_true(
		ItemCardView.resolve_card_lore(tr_card, loc) != "",
		"ItemCardView.resolve_card_lore resolves Act X treasure lore"
	)
	var wiki_tr: Dictionary = WikiData.view(gd, "item:treasure_ngo_dao_co_tra", loc)
	assert_true(str(wiki_tr.get("lore", "")) != "", "WikiData exposes lore on Act X treasure")
	assert_true(not Array(wiki_tr.get("body", [])).is_empty(), "WikiData appends lore to body")
