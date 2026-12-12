extends DaoTestSuite
## Regression test for MarketWindow.collect_common_t1_surplus() (Council P1 #3):
## Verifies safe T1 surplus bulk-sell preserves T1 combat pills (including armed Combat Belt pills)
## and T1 refining materials, while still collecting ordinary unequipped common T1 surplus items.

const _MarketWindow = preload("res://src/ui/windows/market_window.gd")


func test_collect_common_t1_surplus_preserves_t1_combat_pills_and_refining_materials() -> void:
	var view := {
		"place_id": "pl_market_test",
		"on_continent": true,
		"pool_balance": 5000.0,
		"sell": [
			{
				"id": "pill_hoi_xuan",
				"kind": "pill",
				"tier": 1,
				"rarity": 1,
				"price": 12,
				"qty": 3,
				"outbound_ok": true,
				"armed_combat_belt": true,
				"reserved": true,
				"item": {"id": "pill_hoi_xuan", "kind": "pill", "template": "hoi_xuan_dan", "quality": 1},
			},
			{
				"id": "pill_tu_khi",
				"kind": "pill",
				"tier": 1,
				"rarity": 1,
				"price": 10,
				"qty": 2,
				"outbound_ok": true,
				"item": {"id": "pill_tu_khi", "kind": "pill", "template": "tu_khi_dan", "quality": 0},
			},
			{
				"id": "pill_thanh_doc",
				"kind": "pill",
				"tier": 1,
				"rarity": 1,
				"price": 10,
				"qty": 2,
				"outbound_ok": true,
				"item": {"id": "pill_thanh_doc", "kind": "pill", "template": "thanh_doc_dan", "quality": 0},
			},
			{
				"id": "pill_tinh_tam",
				"kind": "pill",
				"tier": 1,
				"rarity": 1,
				"price": 14,
				"qty": 1,
				"outbound_ok": true,
				"item": {"id": "pill_tinh_tam", "kind": "pill", "template": "tinh_tam_dan", "quality": 1},
			},
			{
				"id": "mat_iron_ore",
				"kind": "material",
				"tier": 1,
				"rarity": 1,
				"price": 8,
				"qty": 5,
				"outbound_ok": true,
				"item": {"id": "mat_iron_ore", "kind": "material", "template": "tinh_thiet"},
			},
			{
				"id": "junk_armed_flag_only",
				"kind": "artifact",
				"tier": 1,
				"rarity": 1,
				"price": 15,
				"qty": 1,
				"outbound_ok": true,
				"armed_combat_belt": true,
				"item": {"id": "junk_armed_flag_only", "kind": "artifact"},
			},
			{
				"id": "common_t1_surplus_blade",
				"kind": "artifact",
				"tier": 1,
				"rarity": 1,
				"price": 20,
				"qty": 2,
				"outbound_ok": true,
				"item": {"id": "common_t1_surplus_blade", "kind": "artifact", "base": "kiem"},
			},
		],
	}
	var out: Dictionary = _MarketWindow.collect_common_t1_surplus(view)
	var sold_ids: Array[String] = []
	for entry in Array(out.get("items", [])):
		sold_ids.append(str((entry as Dictionary).get("id", "")))
	assert_false(sold_ids.has("pill_hoi_xuan"), "Armed T1 Hồi Xuân Đan combat pill must be preserved")
	assert_false(sold_ids.has("pill_tu_khi"), "Ordinary T1 Tụ Khí Đan combat pill must be preserved")
	assert_false(sold_ids.has("pill_thanh_doc"), "Ordinary T1 Thanh Độc Đan combat pill must be preserved")
	assert_false(sold_ids.has("pill_tinh_tam"), "Ordinary T1 Tĩnh Tâm Đan combat pill must be preserved")
	assert_false(sold_ids.has("mat_iron_ore"), "T1 refining material must be preserved")
	assert_false(sold_ids.has("junk_armed_flag_only"), "Item stamped armed_combat_belt must be preserved")
	assert_eq(sold_ids, ["common_t1_surplus_blade"], "Only ordinary common T1 surplus artifact should be collected")
	assert_eq(int(out.get("unit_count", 0)), 2, "Surplus unit count matches ordinary T1 artifact qty")
	assert_eq(int(out.get("est_lt", 0)), 40, "Surplus estimate matches ordinary T1 artifact value")


func test_query_market_stamps_armed_combat_belt_pills_and_surplus_preserves_them() -> void:
	var base: GameData = game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	var s := GameSession.new(gd, null)
	s.new_game(42, {"origin": "tan_tu", "name": "BeltMarketTester"})
	var market_place_id: String = s.player.location_id
	for pl in s.db.all("places"):
		if pl is Dictionary and bool((pl as Dictionary).get("market", false)):
			market_place_id = str((pl as Dictionary).get("id", market_place_id))
			break
	s.player.location_id = market_place_id
	var pill_id: String = s.db.add(
		"items",
		{
			"kind": "pill",
			"template": "hoi_xuan_dan",
			"name": "Hồi Xuân Đan",
			"quality": 1,
			"tier": 1,
			"rarity": 1,
			"qty": 2,
			"owner_id": s.player.id,
			"reserved": false,
		}
	)
	var mat_id: String = s.db.add(
		"items",
		{
			"kind": "material",
			"template": "linh_thiet",
			"name": "Linh Thiết",
			"tier": 1,
			"rarity": 1,
			"qty": 3,
			"owner_id": s.player.id,
			"reserved": false,
		}
	)
	var arm_res: Dictionary = s.set_combat_belt_pill({"pills": [{"item_id": pill_id, "recipe_id": "hoi_xuan_dan", "quality": 1}]})
	assert_true(bool(arm_res.get("ok", false)), "Arming combat belt pill succeeds: %s" % str(arm_res))
	var fp_ctx: Dictionary = GameQuery.fight_prep_context(s)
	assert_true(int(fp_ctx.get("combat_belt_slot_cap", 0)) >= 1, "fight_prep_context exposes combat_belt_slot_cap >= 1")
	assert_eq(Array(fp_ctx.get("combat_belt_pills", [])).size(), 1, "fight_prep_context exposes armed combat_belt_pills array")
	var mview: Dictionary = GameQuery.market_view(s, market_place_id)
	var saw_pill := false
	for raw_row in Array(mview.get("sell", [])):
		if raw_row is Dictionary and str((raw_row as Dictionary).get("id", "")) == pill_id:
			saw_pill = true
			assert_true(bool((raw_row as Dictionary).get("armed_combat_belt", false)), "Armed belt pill stamped armed_combat_belt=true in market view")
			assert_true(bool((raw_row as Dictionary).get("reserved", false)), "Armed belt pill stamped reserved=true in market view")
	assert_true(saw_pill, "Armed combat belt pill appears in market sell list for verification")
	var surplus: Dictionary = _MarketWindow.collect_common_t1_surplus(mview)
	for entry in Array(surplus.get("items", [])):
		var eid: String = str((entry as Dictionary).get("id", ""))
		assert_false(eid == pill_id, "Armed combat belt pill never collected by T1 surplus sell")
		assert_false(eid == mat_id, "T1 refining material never collected by T1 surplus sell")
