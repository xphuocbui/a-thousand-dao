extends DaoTestSuite
## Cultivation Techniques (design/gdd/cong-phap.md): speed, mastery, power, harmony, slots.


const MEAN := 45.0  # comprehension where comp_strength is 1 (Formulas F)


func _def(tier: int, kind: String, names: Array, bonuses: Array = []) -> Dictionary:
	var layers: Array = [6, 9, 12, 15]
	return {"tech_id": "t", "name": "T", "tier": tier, "tech_kind": kind, "names": names, "layers": layers[tier], "bonuses": bonuses, "abilities": [], "seal_clusters": [], "origin": "authored"}


func _give(c: Character, key: String, def: Dictionary, layer: int = 1) -> Dictionary:
	var d: Dictionary = def.duplicate(true)
	d["tech_id"] = key
	c.techniques[key] = {"def": d, "layer": layer, "mastery": 0.0, "seal_seasons": 0}
	return c.techniques[key]


func _in_realm(c: Character, realm_idx: int) -> Character:
	c.realm_index = realm_idx
	c.level = Ladder.band(game_data(), realm_idx)[0]
	return c


func test_speed_matches_the_worked_example() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"moc": 40, "hoa": 86}), 2)
	var e := _give(c, "a", _def(1, "main", ["moc", "hoa"]), 8)
	c.main_tech = "a"
	assert_near(CongPhap.speed_factor(c, gd).mult, 2.0 / 1.22 * 0.63 * 0.94, 1e-6, "CF layer 8: 0.97")
	c.realm_index = 3
	# Beyond its realm: cap 9, d = 1, x0.25 = 0.243, below crude 0.258.
	assert_near(CongPhap.tech_one(c, gd, e), 2.0 / 1.22 * 0.63 * 0.94 * 0.25, 1e-6, "beyond")
	var f: Dictionary = CongPhap.speed_factor(c, gd)
	assert_near(f.mult, 0.258, 1e-6, "crude floor")
	assert_true(str(f.label).contains("crude floor"), "the line says so")


func test_par_technique_at_match_half_gives_exactly_one() -> void:
	var gd := game_data()
	for r in 5:
		var c := _in_realm(TestFixtures.character({"hoa": 50}), r)
		var par: int = CongPhap.par_tier(gd, r)
		_give(c, "a", _def(par, "main", ["hoa"]), mini(3 * (r + 1), [6, 9, 12, 15][par]))
		c.main_tech = "a"
		assert_near(CongPhap.speed_factor(c, gd).mult, 1.0, 1e-6, "realm %d" % r)


func test_count_gain_divides_out_the_strongest_purity() -> void:
	var gd := game_data()
	var two := TestFixtures.character({"hoa": 50, "kim": 50})
	var five := TestFixtures.character({"hoa": 50, "kim": 50, "moc": 50, "tho": 50, "thuy": 50})
	assert_eq(CongPhap.count_gain(two, gd), 1.22, "two")
	assert_eq(CongPhap.count_gain(five, gd), 1.27, "five in QR")
	five.realm_index = 1
	assert_eq(CongPhap.count_gain(five, gd), 1.46, "five later")
	var wind := TestFixtures.character({"hoa": 50, "kim": 50})
	wind.linh_can.variants = {"phong": 50}
	assert_eq(CongPhap.count_gain(wind, gd), 1.22, "AC-LC-36: reads n_base")


func test_no_main_method_is_crude_with_low_power() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	assert_near(CongPhap.speed_factor(c, gd).mult, 0.18, 1e-6, "0.3 x 0.6")
	assert_eq(CongPhap.tech_power(c, gd, MEAN), 0.5, "no_tech_power")


func test_power_tracks_depth_in_the_technique() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	_give(c, "a", _def(2, "main", ["hoa"]), 9)
	c.main_tech = "a"
	assert_near(CongPhap.tech_power(c, gd, MEAN), 1.7 * (0.6 + 0.4 * 8.0 / 11.0), 1e-6, "layer 9 of 12: 1.51")


func test_harmony_is_directional_and_worst_wins() -> void:
	var gd := game_data()
	assert_eq(CongPhap.harmony(gd, ["moc"], ["thuy"]), 1.15, "main generates art")
	assert_eq(CongPhap.harmony(gd, ["thuy"], ["moc"]), 1.0, "art generates main")
	assert_eq(CongPhap.harmony(gd, ["moc"], ["moc"]), 1.0, "same element")
	assert_eq(CongPhap.harmony(gd, ["moc"], ["kim"]), 0.6, "main overcomes art")
	assert_eq(CongPhap.harmony(gd, ["kim"], ["moc"]), 0.6, "art overcomes main")
	assert_eq(CongPhap.harmony(gd, ["moc", "kim"], ["thuy"]), 1.0, "two arts, worst relation")
	assert_eq(CongPhap.harmony(gd, ["phong"], ["thuy"]), 1.0, "innate variant is neutral")
	assert_eq(CongPhap.harmony(gd, ["loi"], ["hoa"]), 0.6, "Thunder counts as Fire and Metal: Fire overcomes Metal")
	assert_eq(CongPhap.harmony(gd, ["moc"], []), 1.0, "no main method")


func test_light_main_counts_as_fire_for_harmony() -> void:
	var gd := game_data()
	assert_eq(CongPhap.harmony(gd, ["tho"], ["quang"]), 1.15, "AC-CP-22: Fire generates Earth")
	assert_eq(CongPhap.harmony(gd, ["kim"], ["quang"]), 0.6, "AC-CP-22: Fire overcomes Metal")


func test_bonus_matches_the_worked_example() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"moc": 70, "thuy": 50})
	_give(c, "art", _def(1, "secret", ["moc"], [{"stat": "attack_pct", "value": 12.0}]), 6)
	_give(c, "main", _def(0, "main", ["thuy"]), 1)
	c.main_tech = "main"
	c.aux_tech = ["art", ""]
	var lines: Array = CongPhap.bonus_lines(c, gd, 50.0, MEAN)
	var v: float = 0.0
	for l in lines:
		if l.stat == "attack_pct":
			v = l.value
	assert_near(v, 12.0 * 0.7375 * 1.2 * 1.15, 1e-6, "12.2 %")
	c.thien_phu["ngo_tinh"] = int(MEAN)
	assert_eq(StatSheet.build(c, gd, null, null).total("attack_pct"), 12.2, "stored on the grid")


func test_body_technique_scales_with_physique() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 50})
	_give(c, "b", _def(1, "body", [], [{"stat": "defense_pct", "value": 10.0}]), 9)
	c.aux_tech = ["b", ""]
	assert_near(CongPhap.bonus_lines(c, gd, 60.0, MEAN)[0].value, 10.0 * 1.1, 1e-6, "F = 1.1")
	assert_near(CongPhap.bonus_lines(c, gd, 150.0, MEAN)[0].value, 10.0 * 1.5, 1e-6, "F capped")


func test_layer_cost_uses_the_catchup_price_below_the_realm() -> void:
	var gd := game_data()
	var d := _def(2, "main", ["hoa"])
	assert_near(CongPhap.layer_cost(gd, d, 11, 3), 165.0 * 0.33 * 1.4, 1e-6, "76.2")
	assert_near(CongPhap.layer_cost(gd, d, 11, 4), 165.0 * 0.33 * 1.4 * 0.25, 1e-6, "19.06")


func test_mastery_gain_scales_with_comprehension_and_activity() -> void:
	var gd := game_data()
	assert_near(CongPhap.mastery_gain(gd, 45.0, true), 1.45, 1e-6, "cultivating")
	assert_near(CongPhap.mastery_gain(gd, 45.0, false), 0.725, 1e-6, "idle half rate")


func test_a_gated_layer_holds_mastery_at_its_cost() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	var e := _give(c, "a", _def(0, "main", ["hoa"]), 3)
	var cost: float = CongPhap.layer_cost(gd, e.def, 4, 0)
	CongPhap.add_mastery(c, gd, e, cost + 50.0)
	assert_eq(int(e.layer), 3, "layer 4 needs FE")
	assert_near(float(e.mastery), cost, 1e-6, "surplus lost")
	c.realm_index = 1
	CongPhap.add_mastery(c, gd, e, 0.0)
	assert_eq(int(e.layer), 4, "mastered in the required realm")


func test_one_season_can_master_several_layers() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"hoa": 60}), 1)
	var e := _give(c, "a", _def(0, "main", ["hoa"]), 1)
	CongPhap.add_mastery(c, gd, e, 40.0)
	assert_true(int(e.layer) >= 3, "layer %d" % int(e.layer))


func test_great_completion_stores_nothing() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"hoa": 60}), 1)
	var e := _give(c, "a", _def(0, "main", ["hoa"]), 6)
	CongPhap.add_mastery(c, gd, e, 100.0)
	assert_eq(float(e.mastery), 0.0, "no store")


func test_slots_refuse_wrong_kinds_and_duplicates() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	_give(c, "m", _def(0, "main", ["hoa"]))
	_give(c, "s", _def(0, "secret", ["hoa"]))
	_give(c, "x", _def(0, "main", ["kim"]))
	assert_true(CongPhap.set_slot(c, gd, "main", 0, "m").ok, "main fits")
	assert_false(CongPhap.set_slot(c, gd, "aux", 0, "m").ok, "a main method is not an art")
	assert_false(CongPhap.set_slot(c, gd, "main", 0, "s").ok, "an art is not a main method")
	assert_false(CongPhap.set_slot(c, gd, "main", 0, "x").ok, "root lacks Metal")
	assert_true(CongPhap.set_slot(c, gd, "aux", 0, "s").ok, "art fits")
	assert_false(CongPhap.set_slot(c, gd, "aux", 1, "s").ok, "same technique twice")
	assert_false(CongPhap.set_slot(c, gd, "second", 0, "m").ok, "no capability #6")


func test_moving_an_inert_second_method_to_main_empties_the_second_slot() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"hoa": 86, "moc": 40}), 1)
	c.grant_capability(6)
	var e := _give(c, "x", _def(0, "main", ["hoa"], [{"stat": "attack_pct", "value": 10.0}]), 5)
	assert_true(CongPhap.set_slot(c, gd, "second", 0, "x").ok, "into the #6 slot")
	assert_true(CongPhap.set_slot(c, gd, "main", 0, "x").ok, "AC-CP-30: moved to the main slot")
	assert_eq(c.main_tech, "x", "now the main method")
	assert_eq(c.second_tech, "", "rule 6: not in two slots")
	assert_eq(CongPhap.slotted(c), ["x"], "slotted once")
	assert_eq(CongPhap.bonus_lines(c, gd, 60.0, MEAN).size(), 1, "one bonus line")
	assert_near(CongPhap.speed_factor(c, gd).mult, CongPhap.tech_one(c, gd, e), 1e-6, "no second speed term")
	CongPhap.season_tick(c, gd, 45.0, true)
	assert_near(float(e.mastery), 1.45, 1e-6, "one season's mastery")


func test_a_second_method_cannot_replace_a_usable_main_method_while_in_its_slot() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"hoa": 86, "moc": 40}), 1)
	c.grant_capability(6)
	_give(c, "x", _def(0, "main", ["hoa"]), 6)
	_give(c, "y", _def(0, "main", ["moc"]), 6)
	c.main_tech = "y"
	c.second_tech = "x"
	assert_false(CongPhap.set_slot(c, gd, "main", 0, "x").ok, "rule 6: same technique in two slots")
	assert_eq(c.main_tech, "y", "main unchanged")
	assert_eq(c.second_tech, "x", "second unchanged")


func test_commons_stay_in_their_tiers_and_authored_fill_the_rest() -> void:
	var gd := game_data()
	var items := ItemFactory.new(gd)
	var r := rng(5)
	var common: Dictionary = items.cong_phap(r, 1)
	assert_eq(common.origin, "generated", "Profound common")
	assert_true(common.names.size() <= 2, "at most 2 elements")
	var earth: Dictionary = items.cong_phap(r, 2, ["hoa"])
	assert_eq(earth.origin, "authored", "Earth is authored")
	assert_true(earth.names.has("hoa"), "names the requested element")


func test_every_authored_template_fits_its_tier() -> void:
	var gd := game_data()
	var cfg: Dictionary = gd.cong_phap_file()
	for t in cfg.templates:
		var tier: Dictionary = gd.cong_phap_tier(int(t.tier))
		assert_eq(int(t.layers), int(tier.layers), "%s layers" % t.id)
		var budget: float = 0.0
		for b in t.bonuses:
			var row: Array = cfg.bonus_pool.filter(func(p): return p.stat == b.stat)
			assert_false(row.is_empty(), "%s has a pool row for %s" % [t.id, b.stat])
			var size: float = float(b.value) / float(row[0].max)
			assert_true(size <= float(cfg.bonus_single_cap), "%s single cap" % t.id)
			budget += size
		assert_true(budget <= float(tier.bonus_budget), "%s budget %.2f" % [t.id, budget])
		if str(t.tech_kind) == "body":
			assert_true(t.names.is_empty(), "%s body names empty" % t.id)
		elif t.names.is_empty():
			assert_eq(str(t.origin), "authored", "%s element-free must be authored" % t.id)
			var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
			for ab in t.abilities:
				assert_eq(str(lib_arts.get(str(ab.ability_id), {}).get("element", "")), "", "%s ability %s element-free" % [t.id, ab.ability_id])


func test_comp_strength_is_centred_on_the_average_ac_cp_51() -> void:
	var gd := game_data()
	assert_near(CongPhap.comp_strength(gd, 1.0), 0.78, 1e-6, "lowest")
	assert_near(CongPhap.comp_strength(gd, MEAN), 1.0, 1e-6, "average changes nothing")
	assert_near(CongPhap.comp_strength(gd, 100.0), 1.275, 1e-6, "high")
	assert_near(CongPhap.comp_strength(gd, 150.0), 1.525, 1e-6, "clamp")


func test_comprehension_multiplies_technique_power_ac_cp_52() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	_give(c, "a", _def(2, "main", ["hoa"]), 9)
	c.main_tech = "a"
	var base: float = 1.7 * (0.6 + 0.4 * 8.0 / 11.0)
	assert_near(CongPhap.tech_power(c, gd, 100.0), base * 1.275, 1e-6, "Earth layer 9 at 100")
	assert_near(CongPhap.tech_power(c, gd, 1.0), base * 0.78, 1e-6, "Earth layer 9 at 1")


func test_a_method_never_gives_less_power_than_no_method_ac_cp_53() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	assert_eq(CongPhap.tech_power(c, gd, 150.0), 0.5, "no method ignores comprehension")
	_give(c, "a", _def(0, "main", ["hoa"]), 1)
	c.main_tech = "a"
	assert_eq(CongPhap.tech_power(c, gd, 1.0), 0.5, "0.468 floored to no_tech_power")


func test_comprehension_multiplies_every_kind_of_bonus_ac_cp_54() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"moc": 70, "thuy": 50})
	_give(c, "art", _def(1, "secret", ["moc"], [{"stat": "attack_pct", "value": 12.0}]), 6)
	_give(c, "b", _def(1, "body", [], [{"stat": "defense_pct", "value": 10.0}]), 9)
	_give(c, "main", _def(0, "main", ["thuy"], [{"stat": "linh_luc_pct", "value": 8.0}]), 6)
	c.main_tech = "main"
	c.aux_tech = ["art", "b"]
	var at_mean: Array = CongPhap.bonus_lines(c, gd, 150.0, MEAN)
	var at_100: Array = CongPhap.bonus_lines(c, gd, 150.0, 100.0)
	assert_eq(at_mean.size(), 3, "main, secret and body")
	var at_1: Array = CongPhap.bonus_lines(c, gd, 150.0, 1.0)
	for i in at_mean.size():
		var body: bool = at_mean[i].stat == "defense_pct"
		assert_near(at_100[i].value, at_mean[i].value * (1.1375 if body else 1.275), 1e-6, "high: %s" % at_mean[i].stat)
		assert_near(at_1[i].value, at_mean[i].value * (0.89 if body else 0.78), 1e-6, "low: %s" % at_mean[i].stat)


func test_the_sheet_and_power_read_effective_comprehension_ac_cp_55() -> void:
	var gd := game_data()
	var c := TestFixtures.character({"hoa": 60})
	_give(c, "a", _def(2, "main", ["hoa"], [{"stat": "attack_pct", "value": 10.0}]), 12)
	c.main_tech = "a"
	c.thien_phu["ngo_tinh"] = int(MEAN)
	var mean_sheet: StatSheet = StatSheet.build(c, gd, null, null)
	var mean_qi: float = CharacterRules.linh_luc(c, gd, mean_sheet).total
	var mean_attack: float = mean_sheet.total("attack_pct")
	var mean_power: float = CombatPower.compute(c, gd, null, mean_sheet).offense
	c.thien_phu["ngo_tinh"] = 100
	var high_sheet: StatSheet = StatSheet.build(c, gd, null, null)
	assert_true(high_sheet.total("attack_pct") > mean_attack, "bonus rises")
	assert_true(CombatPower.compute(c, gd, null, high_sheet).offense > mean_power, "duel offense rises")
	var qi: Breakdown = CharacterRules.linh_luc(c, gd, high_sheet)
	var ratio: float = qi.total / mean_qi
	var pct_ratio: float = high_sheet.mult("linh_luc_pct") / mean_sheet.mult("linh_luc_pct")
	assert_near(ratio, 1.275 * pct_ratio, 1e-6, "linh luc carries the whole factor")


func test_element_free_main_and_secret_are_usable_and_scale_with_strongest_root() -> void:
	var gd := game_data()
	var c := _in_realm(TestFixtures.character({"moc": 40, "hoa": 86}), 1)
	var main_def := _def(1, "main", [], [{"stat": "defense_pct", "value": 10.0}])
	var secret_def := _def(1, "secret", [], [{"stat": "than_thuc_pct", "value": 8.0}])
	var body_def := _def(1, "body", [], [{"stat": "khi_huyet_pct", "value": 10.0}])
	assert_true(CongPhap.usable(c, main_def), "element-free main is usable by any root")
	assert_true(CongPhap.usable(c, secret_def), "element-free secret is usable by any root")
	assert_near(CongPhap.avg_purity(c, main_def), 86.0, 1e-6, "element-free main uses strongest_element purity")
	assert_near(CongPhap.avg_purity(c, secret_def), 86.0, 1e-6, "element-free secret uses strongest_element purity")
	assert_eq(CongPhap.avg_purity(c, body_def), 0.0, "body technique avg_purity stays 0.0")
	var e := _give(c, "m", main_def, 6)
	_give(c, "s", secret_def, 9)
	c.main_tech = "m"
	c.aux_tech = ["s", ""]
	assert_near(CongPhap.tech_one(c, gd, e), 2.0 / 1.22 * 1.15 * 0.86, 1e-6, "element-free main speed uses strongest_element purity")
	assert_near(CongPhap.speed_factor(c, gd).mult, CongPhap.tech_one(c, gd, e), 1e-6, "speed_factor uses element-free main")
	assert_eq(CongPhap.harmony(gd, [], []), 1.0, "element-free secret under element-free main is neutral")
	assert_eq(CongPhap.harmony(gd, [], ["hoa"]), 1.0, "element-free secret under elemental main is neutral")
	assert_eq(CongPhap.harmony(gd, ["moc"], []), 1.0, "elemental secret under element-free main is neutral")
	var lines: Array = CongPhap.bonus_lines(c, gd, 60.0, MEAN)
	assert_eq(lines.size(), 2, "both element-free techniques grant bonuses")
	assert_near(lines[0].value, 10.0 * (0.3 + 0.7 * 5.0 / 8.0) * (0.5 + 0.86), 1e-6, "element-free main bonus uses strongest purity")
	assert_near(lines[1].value, 8.0 * 1.0 * (0.5 + 0.86) * 1.0, 1e-6, "element-free secret bonus uses strongest purity and neutral harmony")


func test_rule8_usable_if_at_least_one_named_element_owned_ac_cp_07() -> void:
	var gd := game_data()
	var dual_def := _def(1, "main", ["kim", "loi"], [{"stat": "attack_pct", "value": 10.0}])
	var body_def := _def(1, "body", [])
	var free_def := _def(1, "main", [])

	# (a) [kim] root CAN use a [kim, loi] technique, and avg_purity == purity("kim").
	var kim_only := _in_realm(TestFixtures.character({"kim": 68}), 1)
	assert_true(CongPhap.usable(kim_only, dual_def), "[kim] root can use [kim, loi]")
	assert_near(CongPhap.avg_purity(kim_only, dual_def), 68.0, 1e-6, "[kim] avg_purity equals purity(kim)")
	var e_kim := _give(kim_only, "kl", dual_def, 6)
	assert_true(CongPhap.set_slot(kim_only, gd, "main", 0, "kl").ok, "[kim] can slot [kim, loi]")
	assert_near(CongPhap.tech_one(kim_only, gd, e_kim), 2.0 * 1.15 * 0.68, 1e-6, "[kim] tech_one reads purity(kim)")

	# (b) [moc] root CANNOT use a [kim, loi] technique (usable == false, avg_purity == 0.0).
	var moc_only := _in_realm(TestFixtures.character({"moc": 75}), 1)
	assert_false(CongPhap.usable(moc_only, dual_def), "[moc] root cannot use [kim, loi]")
	assert_eq(CongPhap.avg_purity(moc_only, dual_def), 0.0, "[moc] avg_purity on [kim, loi] is 0.0")
	_give(moc_only, "kl", dual_def, 1)
	assert_false(CongPhap.set_slot(moc_only, gd, "main", 0, "kl").ok, "[moc] cannot slot [kim, loi]")
	# Road purity on an unowned id does not grant ownership for Rule 8 usability or avg_purity.
	moc_only.linh_can.add_road_purity(gd, "kim", 15.0)
	assert_false(CongPhap.usable(moc_only, dual_def), "unowned road purity does not satisfy Rule 8")
	assert_eq(CongPhap.avg_purity(moc_only, dual_def), 0.0, "unowned road purity excluded from avg_purity")

	# (c) names == [] and body remain always usable.
	assert_true(CongPhap.usable(moc_only, free_def), "names == [] is always usable")
	assert_true(CongPhap.usable(moc_only, body_def), "body is always usable")
	assert_near(CongPhap.avg_purity(moc_only, free_def), 75.0, 1e-6, "element-free main reads strongest purity")
	assert_eq(CongPhap.avg_purity(moc_only, body_def), 0.0, "body avg_purity stays 0.0")

	# (d) Dual-root [kim, loi] averages both owned purities on a [kim, loi] technique.
	var dual_root := _in_realm(TestFixtures.character({"kim": 64, "hoa": 100}), 1)
	dual_root.linh_can.variants = {"loi": 80.0}
	dual_root.linh_can.recompute_derived(gd)
	assert_true(CongPhap.usable(dual_root, dual_def), "[kim, loi] root can use [kim, loi]")
	assert_near(CongPhap.avg_purity(dual_root, dual_def), 72.0, 1e-6, "[kim, loi] averages both owned purities: (64 + 80) / 2")


func _unfrozen_clone() -> GameData:
	var base: GameData = game_data()
	var files: Dictionary = {}
	for k in base.registry.files().keys():
		files[str(k)] = base.registry.files()[k]
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files))
	return gd


func test_cong_phap_multi_file_cache_invalidation() -> void:
	var gd: GameData = _unfrozen_clone()
	var _c0: Dictionary = CongPhap._cfg(gd)
	var el_copy: Dictionary = (gd.elements_file() as Dictionary).duplicate(true)
	el_copy["cycle"] = ["hoa", "tho", "kim", "thuy", "moc"]
	gd.registry.set_file("character_elements", el_copy)
	gd.setup(gd.registry)
	var c1: Dictionary = CongPhap._cfg(gd)
	var hidx: Dictionary = c1["harmony_idx"] as Dictionary
	assert_eq(Array(hidx["hoa"]), [0], "CongPhap cache invalidates on secondary character_elements replacement")
