extends DaoTestSuite
## Character Stats (design/gdd/character-stats.md): sheet stacking, ceilings, derived values,
## toxicity and heart demon, capabilities.


func _c(stat_value: int = 50) -> Character:
	return TestFixtures.character({"hoa": 50}, stat_value)


func _sheet(c: Character) -> StatSheet:
	return StatSheet.build(c, game_data(), null, null)


func test_herb_growth_follows_the_bonus_curve_on_positive_modifiers_only() -> void:
	# Character Stats rule 14, Formulas I (curves replaced the caps 2026-11-10): total = k ln(1 + sum+ / k) + sum-, k 10
	var c := _c()
	var sheet := _sheet(c)
	sheet.add_mod("a", "herb_growth_pct", 60.0)
	assert_near(sheet.total("herb_growth_pct"), 10.0 * log(7.0), 1e-6, "10 ln 7 = 19.46, not min(60, 10)")
	sheet.add_mod("b", "herb_growth_pct", -20.0)
	assert_near(sheet.total("herb_growth_pct"), 10.0 * log(7.0) - 20.0, 1e-6, "the penalty after the curve")
	assert_near(sheet.mult("herb_growth_pct"), 1.0 + (10.0 * log(7.0) - 20.0) / 100.0, 1e-9, "x 0.995")


func test_alchemy_success_has_no_cap() -> void:
	# Character Stats rule 14: alchemy_success is not capped; Alchemy divides the failure chance by it (F1)
	var sheet := _sheet(_c())
	sheet.add_mod("a", "alchemy_success", 2.0)
	sheet.add_mod("b", "alchemy_success", 2.0)
	sheet.add_mod("c", "alchemy_success", 3.0)
	assert_eq(sheet.total("alchemy_success"), 7.0, "2 + 2 + 3, no ceiling")


func test_pct_multiplier_floors_at_zero() -> void:
	var sheet := _sheet(_c())
	sheet.add_mod("a", "attack_pct", -150.0)
	assert_eq(sheet.mult("attack_pct"), 0.0, "never negative")


func test_modifiers_are_floored_to_their_grid() -> void:
	var sheet := _sheet(_c())
	sheet.add_mod("a", "attack_pct", 27.125)
	assert_eq(sheet.total("attack_pct"), 27.1, "0.1 grid")
	sheet.add_mod("b", "ngo_tinh", 0.29)
	assert_eq(sheet.total("ngo_tinh"), 0.29, "0.01 grid survives float error")


func test_effective_talent_clamps_and_grade_stays_base() -> void:
	var gd := game_data()
	var c := _c(5)
	var sheet := _sheet(c)
	sheet.add_mod("a", "mi_luc", -10.0)
	assert_eq(sheet.effective("mi_luc", c), 1.0, "floor")
	sheet.add_mod("b", "ngo_tinh", 200.0)
	assert_eq(sheet.effective("ngo_tinh", c), 150.0, "cap")
	assert_eq(gd.grade_name(float(c.base_stat("ngo_tinh"))), "Hạ", "grade from the base")


func test_derived_values_match_the_table() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 50}, 45, 2, 2)
	c.level = Ladder.stage_first_level(gd, 2, 2)
	var sheet := _sheet(c)
	assert_near(CharacterRules.than_thuc(c, gd, sheet).total, 45.0 * 10.0 * 1.8769, 0.01, "divine sense")
	assert_near(CharacterRules.khi_huyet_max(c, gd, sheet).total, 45.0 * 10.0 * 15.0 * 1.8769, 0.01, "vitality")
	assert_near(CharacterRules.linh_luc(c, gd, sheet).total, 6000.0 * 1.8769 * 0.5, 0.01, "no main method: 0.5")


func test_resist_factor_clamps_both_ways() -> void:
	var gd := game_data()
	assert_near(CharacterRules.resist_factor(gd, 20.0), 0.8, 1e-9, "20 %")
	assert_near(CharacterRules.resist_factor(gd, 95.0), 0.1, 1e-9, "floor")
	assert_near(CharacterRules.resist_factor(gd, -150.0), 2.0, 1e-9, "penalty stops at x2")


func test_penalty_raises_a_toxicity_gain() -> void:
	var gd := game_data()
	var c := _c()
	var sheet := _sheet(c)
	sheet.add_mod("a", "dan_doc_resist_pct", -50.0)
	assert_near(CharacterRules.add_dan_doc(c, gd, sheet, 10.0), 15.0, 1e-9, "x1.5")


func test_natural_heart_demon_decay_is_a_quarter() -> void:
	assert_eq(float(game_data().attributes().derived.tam_ma_natural_decay), 0.25, "changed from 0.5")


func test_deviation_chance_scales_with_qi_deviation_pct() -> void:
	var gd := game_data()
	var c := _c(30)
	c.tam_ma = 28.0
	var sheet := _sheet(c)
	assert_near(CultivationRules.backlash_chance(c, gd, sheet).total, 13.0, 1e-6, "28 - 15")
	sheet.add_mod("a", "qi_deviation_pct", 100.0)
	assert_near(CultivationRules.backlash_chance(c, gd, sheet).total, 26.0, 1e-6, "doubled")


func test_capability_four_penalty_is_strictly_below_thirty_percent() -> void:
	var c := _c()
	c.grant_capability(4)
	c.vitality = 0.05 + 0.25
	assert_eq(_sheet(c).total("attack_pct"), 0.0, "exactly 30 %")
	c.vitality = 0.29
	assert_eq(_sheet(c).total("attack_pct"), -20.0, "below 30 %")


func test_capability_four_adds_spiritual_power_after_the_pct_step() -> void:
	var gd := game_data()
	var c := _c()
	c.grant_capability(4)
	var sheet := _sheet(c)
	sheet.add_mod("a", "linh_luc_pct", 100.0)
	var kh: float = CharacterRules.khi_huyet_max(c, gd, sheet).total
	assert_near(CharacterRules.linh_luc(c, gd, sheet).total, 100.0 * 0.5 * 2.0 + 0.2 * kh, 0.01, "not multiplied")


func test_capability_twenty_five_turns_heart_demon_to_attack() -> void:
	var c := _c()
	c.grant_capability(25)
	c.tam_ma = 50.0
	assert_eq(_sheet(c).total("attack_pct"), 0.0, "exactly 50")
	c.tam_ma = 54.25
	var sheet := _sheet(c)
	assert_eq(sheet.total("attack_pct"), 27.1, "54.25 / 2, floored")
	assert_eq(sheet.total("qi_deviation_pct"), 100.0, "always doubles deviation")


func test_a_capability_granted_twice_is_held_once() -> void:
	var c := _c()
	c.grant_capability(9)
	c.grant_capability(9)
	assert_eq(c.capabilities.size(), 1, "duplicate ignored")


func test_saves_clamp_state_and_default_capabilities() -> void:
	var c := Character.from_dict({"dan_doc": 140.0, "tam_ma": -5.0})
	assert_eq(c.dan_doc, 100.0, "clamped high")
	assert_eq(c.tam_ma, 0.0, "clamped low")
	assert_eq(c.capabilities, [], "empty set")


func test_talent_gain_rounds_with_a_floor_of_one_ac06() -> void:
	assert_eq(PillEffects.talent_gain(5.0, 1.5), 8, "round(7.5)")
	assert_eq(PillEffects.talent_gain(2.0, 0.75), 2, "round(1.5)")
	assert_eq(PillEffects.talent_gain(2.0, 0.48), 1, "floor of one")
	assert_eq(PillEffects.talent_gain(2.0, 0.0), 1, "zero potency")


func test_a_talent_pill_at_full_toxicity_still_gives_one_and_spends_a_use() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _c(50)
	c.dan_doc = 100.0
	var id: String = db.add("items", {"owner_id": c.id, "kind": "pill", "template": "huyet_khi_dan", "name": "Huyết Khí Đan", "quality": 0, "qty": 1})
	var r: Dictionary = PillEffects.consume(c, gd, db, _sheet(c), id)
	assert_true(bool(r.ok), "taken")
	assert_eq(c.base_stat("can_cot"), 51, "minimum +1")
	assert_eq(int(c.pill_uses.get("huyet_khi_dan", 0)), 1, "one use spent")


func test_a_talent_pill_gain_stops_at_one_hundred_ac06() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	var c := _c(99)
	var id: String = db.add("items", {"owner_id": c.id, "kind": "pill", "template": "huyet_khi_dan", "name": "Huyết Khí Đan", "quality": 0, "qty": 1})
	PillEffects.consume(c, gd, db, _sheet(c), id)
	assert_eq(c.base_stat("can_cot"), 100, "clamped")


func test_vitality_floor_has_one_copy_ac36() -> void:
	var gd := game_data()
	assert_false(gd.attributes().derived.has("vitality_floor"), "no copy in derived")
	assert_near(float(gd.breakthrough_rules().vitality_floor), 0.05, 1e-9, "owned by Realms")


func test_capability_two_adds_its_divine_sense_line_ac55() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 50}, 45, 2, 0)
	assert_near(CharacterRules.than_thuc(c, gd, _sheet(c)).total, 450.0, 1e-6, "without #2")
	c.grant_capability(2)
	assert_near(CharacterRules.than_thuc(c, gd, _sheet(c)).total, 540.0, 1e-6, "with #2")


func test_lifespan_pct_sources_stay_inside_the_bound_ac56() -> void:
	var gd := game_data()
	var total: float = 0.0
	var sources: Array = []
	for p in gd.file("character_edges").perks:
		for fx in p.effects:
			if str(fx.stat) == "lifespan_pct":
				total += float(fx.value)
				sources.append(str(p.id))
	# the drawn tree's keystones (v5): their lines are exact (rule 4). Its 158 small and notable lifespan lines are
	# not in this bound (reported to the user, 2026-11-19).
	for n in gd.file("dao_do_map").nodes:
		if str(n.kind) != "keystone":
			continue
		for m in n.get("mods", []):
			if str(m.stat) == "lifespan_pct":
				total += float(m.value)
				sources.append(str(n.name))
	assert_eq(sources.size(), 2, "a perk and one keystone (Sun That Never Sets)")
	assert_true(total <= 45.0, "bound +45")


# --- LinhCan, Character serialization & aliasing, CharacterRules ---

func test_linh_can_fmt_and_randf_one_oob_safety() -> void:
	assert_eq(LinhCan.fmt(29.999999), "30", "LinhCan.fmt rounds 29.999999 to 30")
	assert_eq(LinhCan.fmt(30.5), "30.5", "LinhCan.fmt keeps half-integer formatting")

	var gd: GameData = game_data()
	# Exact ScriptedRng flat sequence: 1 count draw, 5 swap draws with randf()==1.0, 5 normal draws, 7 variant draws
	var seq: Array = ["U", 0.99, "U", 1.0, "U", 1.0, "U", 1.0, "U", 1.0, "U", 1.0]
	for _i in 5:
		seq.append("N")
		seq.append(55.0)
	for _i in 7:
		seq.append("U")
		seq.append(0.99)
	var sr := ScriptedRng.new(seq)
	var lc: LinhCan = LinhCan.roll(gd, sr)
	assert_true(sr.done(), "LinhCan.roll draws consumed cleanly: %s" % sr.error)
	assert_eq(lc.base_count(), 5, "LinhCan.roll survives randf() == 1.0 without OOB crash")


func test_character_diagram_aliasing_coercion_and_rules_null_sheet() -> void:
	# 1. diagram setter deep-copies and isolates diagram_preset_foreseen
	var c := Character.new()
	c.is_player = true
	c.diagram = {"id": "bagua", "level": 2, "placement": ["a1"], "lay": true}
	c.diagram["level"] = 9
	c.diagram["placement"].append("a2")
	assert_eq(int(c.diagram_preset_foreseen.get("level", 0)), 2, "mutating c.diagram does not mutate diagram_preset_foreseen")
	assert_eq((c.diagram_preset_foreseen.get("placement", []) as Array).size(), 1, "deep-copied placement isolated")

	# Edge case: diagram set before is_player = true
	var c2 := Character.new()
	c2.diagram = {"id": "bagua", "level": 3, "placement": ["x1"], "lay": true}
	c2.is_player = true
	c2.diagram["level"] = 7
	assert_eq(int(c2.diagram_preset_foreseen.get("level", 0)), 3, "diagram set before is_player=true stays isolated")

	# 2. _as_int NaN/Inf and _as_bool string parsing
	var d_coercion := {"nan_i": NAN, "inf_i": INF, "b_false": "false", "b_zero": "0", "b_true": "true", "b_one": "1"}
	assert_eq(Character._as_int(d_coercion, "nan_i", 7), 7, "_as_int returns fallback on NAN")
	assert_eq(Character._as_int(d_coercion, "inf_i", 9), 9, "_as_int returns fallback on INF")
	assert_false(Character._as_bool(d_coercion, "b_false", true), "_as_bool('false') == false")
	assert_false(Character._as_bool(d_coercion, "b_zero", true), "_as_bool('0') == false")
	assert_true(Character._as_bool(d_coercion, "b_true", false), "_as_bool('true') == true")
	assert_true(Character._as_bool(d_coercion, "b_one", false), "_as_bool('1') == true")

	# 3. from_dict casts techniques[k].seal_seasons, def.tier, def.layers, and bt_fate.realm to TYPE_INT
	var rec := {
		"id": "p_json",
		"name": "JSON Test",
		"techniques": {
			"t1": {
				"layer": 2.0,
				"mastery": 10.0,
				"seal_seasons": 3.0,
				"def": {"tech_id": "t1", "name": "T1", "tier": 2.0, "layers": 12.0},
			}
		},
		"bt_fate": {"realm": 3.0, "will": true},
	}
	var loaded: Character = Character.from_dict(rec)
	assert_eq(typeof(loaded.techniques["t1"]["seal_seasons"]), TYPE_INT, "seal_seasons cast to int")
	assert_eq(typeof(loaded.techniques["t1"]["def"]["tier"]), TYPE_INT, "def.tier cast to int")
	assert_eq(typeof(loaded.techniques["t1"]["def"]["layers"]), TYPE_INT, "def.layers cast to int")
	assert_eq(typeof(loaded.bt_fate["realm"]), TYPE_INT, "bt_fate.realm cast to int")

	# 4. CharacterRules null sheet safety
	var gd: GameData = game_data()
	var dd: float = CharacterRules.add_dan_doc(loaded, gd, null, 5.0)
	var tm: float = CharacterRules.add_tam_ma(loaded, gd, null, 5.0)
	assert_near(dd, 5.0, 1e-6, "add_dan_doc handles null sheet")
	assert_near(tm, 5.0, 1e-6, "add_tam_ma handles null sheet")


# --- NpcTraits update_waning natal sync & concurrent roll safety ---

func test_npc_traits_update_waning_syncs_natal_on_eviction_and_thread_safety() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var npc := TestFixtures.character({"hoa": 70.0}, 55, 2, 0)
	npc.is_player = false
	npc.id = "npc_wane_natal"
	npc.npc_traits = {"health": ["blind", "old_wound"]}
	var art_id: String = db.add("items", {
		"kind": "artifact", "name": "Extra Ring", "base": "nhan", "element": "hoa",
		"grade": 2, "tier": 2, "attack": 10.0, "defense": 10.0, "owner_id": npc.id, "value": 100,
	})
	npc.equipped = [art_id]
	npc.equip_slots = {art_id: EquipSlots.EXTRA}
	npc.natal_item_id = art_id
	npc.natal_paused = false
	var p_rec: Dictionary = npc.to_dict()
	db.put("people", p_rec)

	# Evicting hs[0] ("blind", +6% than_thuc_pct) calls _maybe_sync_natal cleanly
	var changed: bool = NpcTraits.update_waning(gd, p_rec, 95.0, 100.0, db, 10)
	assert_true(changed, "update_waning adds waning_years and evicts hs[0]")
	assert_false((p_rec["npc_traits"]["health"] as Array).has("blind"), "hs[0] evicted")
	assert_true((p_rec["npc_traits"]["health"] as Array).has("waning_years"), "waning_years appended")

	# Concurrent threads exercising _ensure_hash_constants + upbringing_cache
	var threads: Array = []
	for ti in 4:
		var th := Thread.new()
		var idx: int = ti
		th.start(func() -> int:
			var count_ok: int = 0
			for si in 12:
				var rolled: Dictionary = NpcTraits.roll(gd, "%d:t_%d_%d" % [idx * 100 + si, idx, si], "tan_tu", false, [], {}, {"birthplace_kind": "wild", "family_kind": "cultivating"})
				if rolled.has("upbringing"):
					count_ok += 1
			return count_ok
		)
		threads.append(th)
	for th in threads:
		var res: int = (th as Thread).wait_to_finish()
		assert_eq(res, 12, "concurrent NpcTraits.roll completed all iterations")


