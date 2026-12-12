extends DaoTestSuite
## Regression tests for Combat Belt Pill compilation & multi-slot anti-burst (FP-14 / FP-53):
## 1. 1-slot armed Combat Belt Pill compiles cleanly via FighterCompiler.compile() with zero errors
##    (no invalid `"once"` field; uses `"limit": {"per_fight": 1}`) and triggers in a real Fight.
## 2. Multi-slot (`free_slots.pill > 0`) stacked belt pills (both `heal_hp_pct` and `soul_shield_pct`)
##    compile cleanly with zero errors, grant soul protection (`body_stops_soul` + `soul_res`) on
##    extra `soul_shield_pct` slots, and never burst-burn multiple slots on the same pulse.


func _make_pill(db: WorldDB, owner_id: String, recipe_id: String, pill_name: String, qty: int = 3, quality: int = 1) -> String:
	return db.add(
		"items",
		{
			"kind": "pill",
			"template": recipe_id,
			"name": pill_name,
			"quality": quality,
			"qty": qty,
			"owner_id": owner_id,
			"reserved": false,
		}
	)


func _make_fighter(db: WorldDB, realm: int, root_elem: String, purity: float = 55.0) -> Character:
	var c := TestFixtures.character({root_elem: purity}, 50, realm)
	c.id = db.add("people", c.to_dict())
	return c


func _make_sturdy_foe(gd: GameData, db: WorldDB, realm: int, hp_bonus_pct: float = 150.0) -> FighterProfile:
	var foe := _make_fighter(db, realm, "kim", 60.0)
	var sh := StatSheet.build(foe, gd, db, null)
	sh.add_mod("test_foe_hp", "khi_huyet_pct", hp_bonus_pct)
	var errs: Array = []
	var prof: FighterProfile = FighterCompiler.compile(foe, gd, db, sh, [], errs)
	assert_true(prof != null and errs.is_empty(), "foe profile compiles cleanly: %s" % str(errs))
	return prof


func test_single_slot_belt_pills_compile_cleanly_and_trigger_in_real_fight() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := _make_fighter(db, 1, "hoa", 60.0)
	var sheet := StatSheet.build(c, gd, db, null)

	for spec in [
		["hoi_xuan_dan", "Hồi Xuân Đan"],
		["tu_khi_dan", "Tụ Khí Đan"],
		["thanh_doc_dan", "Thanh Độc Đan"],
		["tinh_tam_dan", "Tĩnh Tâm Đan"],
	]:
		var rid: String = str(spec[0])
		var iid: String = _make_pill(db, c.id, rid, str(spec[1]), 1, 1)
		var prep := {
			"situation": "foreseen",
			"combat_belt_pill": {"item_id": iid, "recipe_id": rid, "quality": 1},
		}
		var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], prep)
		var belt_effs: Array = Array(bf.get("effects", [])).filter(
			func(e): return e is Dictionary and str((e as Dictionary).get("id", "")).begins_with("combat_belt:")
		)
		assert_eq(belt_effs.size(), 1, "%s compiles 1 inline belt effect" % rid)
		var eff_d: Dictionary = belt_effs[0] as Dictionary
		assert_false(eff_d.has("once"), "%s omits invalid 'once' field" % rid)
		assert_eq(int(Dictionary(eff_d.get("limit", {})).get("per_fight", 0)), 1, "%s uses limit.per_fight=1" % rid)

		var errors: Array = []
		var prof: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errors, prep)
		assert_true(prof != null, "%s compiles non-null FighterProfile (errors=%s)" % [rid, str(errors)])
		assert_true(errors.is_empty(), "%s compiles with zero errors (got %s)" % [rid, str(errors)])

	# Execute a real fight with an armed Hồi Xuân Đan and verify the pill triggers once cleanly.
	var heal_iid: String = _make_pill(db, c.id, "hoi_xuan_dan", "Hồi Xuân Đan", 1, 1)
	var heal_prep := {
		"situation": "foreseen",
		"combat_belt_pill": {"item_id": heal_iid, "recipe_id": "hoi_xuan_dan", "quality": 1},
	}
	var errs_a: Array = []
	var pa: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs_a, heal_prep)
	assert_true(pa != null and errs_a.is_empty(), "single-slot profile compiled cleanly: %s" % str(errs_a))
	if pa == null:
		return
	var pb: FighterProfile = _make_sturdy_foe(gd, db, 1, 150.0)
	var fight := Fight.new(pa, pb, CombatConstants.from_game_data(gd), 42, Fight.Order.COIN, true)
	var res: FightResult = fight.run()
	assert_true(res.seconds > 0.0, "real fight advances and completes")
	var fired_rows: Array = []
	for row in res.log_rows:
		if row != null and row.side == "A" and str(row.art_id).begins_with("combat_belt:"):
			fired_rows.append(row)
	assert_eq(fired_rows.size(), 1, "1-slot belt pill triggers exactly once in a close multi-pulse fight (seconds=%.2f winner=%s)" % [res.seconds, res.winner])


func test_multi_slot_stacked_heal_pills_compile_and_stagger_across_pulses() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := _make_fighter(db, 1, "tho", 60.0)
	var sheet := StatSheet.build(c, gd, db, null)
	sheet.add_mod("test_pill_belt", "free_slots_pill", 2.0)

	var iid: String = _make_pill(db, c.id, "hoi_xuan_dan", "Hồi Xuân Đan", 3, 2)
	var prep := {
		"situation": "foreseen",
		"combat_belt_pill": {"item_id": iid, "recipe_id": "hoi_xuan_dan", "quality": 2},
	}
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], prep)
	var belt_effs: Array = Array(bf.get("effects", [])).filter(
		func(e): return e is Dictionary and str((e as Dictionary).get("id", "")).begins_with("combat_belt:")
	)
	assert_eq(belt_effs.size(), 3, "free_slots.pill=2 + 3 stock compiles 3 belt pill slots")
	for e_v in belt_effs:
		var ed: Dictionary = e_v as Dictionary
		assert_false(ed.has("once"), "multi-slot effect %s omits invalid 'once' field" % str(ed.get("id", "")))
		assert_eq(int(Dictionary(ed.get("limit", {})).get("per_fight", 0)), 1, "each slot has per_fight=1")
		var conds: Array = Array(ed.get("if", []))
		assert_true(
			conds.any(func(cd): return cd is Dictionary and str((cd as Dictionary).get("read", "")) == "tag.belt_pill_cd"),
			"multi-slot effect %s checks shared belt_pill_cd anti-burst gate" % str(ed.get("id", ""))
		)
		var acts: Array = Array(ed.get("do", []))
		assert_true(
			acts.any(func(a): return a is Dictionary and (a as Dictionary).has("ground_tag")),
			"multi-slot effect %s sets belt_pill_cd cooldown via ground_tag" % str(ed.get("id", ""))
		)

	var errs: Array = []
	var pa: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs, prep)
	assert_true(pa != null and errs.is_empty(), "multi-slot heal build compiles with zero errors: %s" % str(errs))
	if pa == null:
		return

	# Fight a sturdy same-realm opponent so HP crosses <= 40% repeatedly over multiple pulses.
	var pb: FighterProfile = _make_sturdy_foe(gd, db, 1, 200.0)
	var fight := Fight.new(pa, pb, CombatConstants.from_game_data(gd), 77, Fight.Order.COIN, true)
	var res: FightResult = fight.run()
	assert_true(res.seconds > 0.0, "multi-slot heal fight completes")

	var trigger_times: Array[int] = []
	var trigger_ids: Array[String] = []
	for row in res.log_rows:
		if row != null and row.side == "A" and str(row.art_id).begins_with("combat_belt:"):
			trigger_times.append(int(row.t_ms))
			trigger_ids.append(str(row.art_id))
	assert_true(trigger_times.size() >= 2, "at least 2 stacked heal slots fire across the fight (got %s)" % str(trigger_ids))
	for i in range(1, trigger_times.size()):
		assert_true(
			trigger_times[i] - trigger_times[i - 1] >= 3000,
			"stacked pills never burst-burn on same pulse (dt=%dms between %s and %s)"
			% [trigger_times[i] - trigger_times[i - 1], trigger_ids[i - 1], trigger_ids[i]]
		)


func test_multi_slot_soul_shield_pills_grant_soul_protection_and_do_not_burst_burn() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var c := _make_fighter(db, 1, "thuy", 60.0)
	var sheet := StatSheet.build(c, gd, db, null)
	sheet.add_mod("test_soul_belt", "free_slots_pill", 1.0)

	var iid: String = _make_pill(db, c.id, "tinh_tam_dan", "Tĩnh Tâm Đan", 2, 1)
	var prep := {
		"situation": "foreseen",
		"combat_belt_pills": [
			{"item_id": iid, "recipe_id": "tinh_tam_dan", "quality": 1},
			{"item_id": iid, "recipe_id": "tinh_tam_dan", "quality": 1},
		],
	}
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], prep)
	var belt_effs: Array = Array(bf.get("effects", [])).filter(
		func(e): return e is Dictionary and str((e as Dictionary).get("id", "")).begins_with("combat_belt:")
	)
	assert_eq(belt_effs.size(), 2, "2 stacked soul_shield_pct slots compiled")
	var slot0: Dictionary = belt_effs[0] as Dictionary
	var slot0_acts: Array = Array(slot0.get("do", []))
	var slot0_has_shield := false
	var slot0_has_soul_mod := false
	for a0_v in slot0_acts:
		if not (a0_v is Dictionary):
			continue
		var a0d: Dictionary = a0_v as Dictionary
		if a0d.has("shield"):
			slot0_has_shield = true
		if a0d.has("mod") and a0d["mod"] is Dictionary:
			var m0d: Dictionary = a0d["mod"] as Dictionary
			if float(m0d.get("body_stops_soul", 0.0)) > 0.0 and float(m0d.get("soul_res", 0.0)) > 0.0:
				slot0_has_soul_mod = true
	assert_true(slot0_has_shield, "slot 0 soul_shield_pct grants body shield (unified with slots 2..N)")
	assert_true(slot0_has_soul_mod, "slot 0 soul_shield_pct grants soul protection mod (unified with slots 2..N)")
	var slot1: Dictionary = belt_effs[1] as Dictionary
	var slot1_conds: Array = Array(slot1.get("if", []))
	assert_true(
		slot1_conds.any(func(cd): return cd is Dictionary and str((cd as Dictionary).get("read", "")) == "own.body_shield_share"),
		"slot 1 soul_shield_pct gates on own.body_shield_share so it waits until prior shield wears down"
	)
	var slot1_acts: Array = Array(slot1.get("do", []))
	var has_shield := false
	var has_soul_mod := false
	for a_v in slot1_acts:
		if not (a_v is Dictionary):
			continue
		var ad: Dictionary = a_v as Dictionary
		if ad.has("shield"):
			has_shield = true
		if ad.has("mod") and ad["mod"] is Dictionary:
			var md: Dictionary = ad["mod"] as Dictionary
			if float(md.get("body_stops_soul", 0.0)) > 0.0 and float(md.get("soul_res", 0.0)) > 0.0:
				has_soul_mod = true
	assert_true(has_shield, "slot 1 soul_shield_pct grants body shield")
	assert_true(has_soul_mod, "slot 1 soul_shield_pct grants soul protection (body_stops_soul + soul_res)")

	var errs: Array = []
	var pa: FighterProfile = FighterCompiler.compile(c, gd, db, sheet, [], errs, prep)
	assert_true(pa != null and errs.is_empty(), "multi-slot soul_shield build compiles with zero errors: %s" % str(errs))
	if pa == null:
		return

	var pb: FighterProfile = _make_sturdy_foe(gd, db, 1, 200.0)
	var fight := Fight.new(pa, pb, CombatConstants.from_game_data(gd), 91, Fight.Order.COIN, true)
	var res: FightResult = fight.run()
	assert_true(res.seconds > 0.0, "multi-slot soul_shield fight completes")

	var trigger_times: Array[int] = []
	var trigger_ids: Array[String] = []
	for row in res.log_rows:
		if row != null and row.side == "A" and str(row.art_id).begins_with("combat_belt:"):
			trigger_times.append(int(row.t_ms))
			trigger_ids.append(str(row.art_id))
	assert_true(trigger_times.size() >= 1, "at least 1 soul_shield_pct belt pill triggers (got %s)" % str(trigger_ids))
	for i in range(1, trigger_times.size()):
		assert_true(
			trigger_times[i] - trigger_times[i - 1] >= 3000,
			"stacked soul_shield pills never burst-burn on same pulse (dt=%dms between %s and %s)"
			% [trigger_times[i] - trigger_times[i - 1], trigger_ids[i - 1], trigger_ids[i]]
		)
