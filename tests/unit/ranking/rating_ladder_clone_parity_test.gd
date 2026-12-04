extends DaoTestSuite
## Regression tests for RatingLadder._clone_rung_profile() 6-field parity vs NativeLadder (Story 002):
## alt_arts, max_art_slots, tags, life, formation_standing, base_lifespan.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")


func after_test() -> void:
	FightBackend.reset_for_tests()


func test_clone_rung_profile_preserves_all_six_fields_and_isolates_mutations() -> void:
	var src := FighterProfile.new()
	src.id = "base"
	src.realm = 2
	src.n_body = 2.0
	src.n_qi = 2.0
	src.block = 20.0
	src.body_block = 10.0
	src.stage_mult = 1.15
	var alt := ArtDef.new()
	alt.id = &"alt_slash"
	alt.c = 1.8
	alt.cd = 2.5
	src.alt_arts = [alt]
	src.max_art_slots = 7
	src.tags = PackedStringArray(["sword", "formation"])
	src.life = {"wins": 12.0, "realm_age": 45.0}
	src.formation_standing = true
	src.base_lifespan = 320.0

	var cloned: FighterProfile = RatingLadder._clone_rung_profile(src, "base@4", 1.25)
	assert_eq(cloned.id, "base@4")
	assert_eq(cloned.max_art_slots, 7)
	assert_eq(cloned.alt_arts.size(), 1)
	assert_eq(cloned.alt_arts[0].id, &"alt_slash")
	assert_near(cloned.alt_arts[0].c, 1.8, 1e-9)
	assert_eq(Array(cloned.tags), ["sword", "formation"])
	assert_eq(cloned.life, {"wins": 12.0, "realm_age": 45.0})
	assert_true(cloned.formation_standing)
	assert_near(cloned.base_lifespan, 320.0, 1e-9)

	# Mutating cloned containers/entries must not alias src.
	cloned.tags.append("mutated")
	cloned.life["wins"] = 999.0
	cloned.alt_arts[0].c = 99.0
	assert_eq(Array(src.tags), ["sword", "formation"], "src.tags unaffected by cloned mutation")
	assert_near(float(src.life.get("wins", 0.0)), 12.0, 1e-9, "src.life unaffected by cloned mutation")
	assert_near(src.alt_arts[0].c, 1.8, 1e-9, "src.alt_arts entry unaffected by cloned mutation")


func test_clone_rung_profile_matches_native_scale_profile_rung_with_six_fields() -> void:
	assert_true(FightBackend.is_native_available())
	var core: Object = FightBackend.get_core()
	var k := CombatConstants.from_game_data(game_data())
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var loader := FighterProfileLoader.new(k)

	var alt_arts: Array = M._dummy({}, [
		{"name": "alt_strike", "c": 2.4, "cost": 0.01, "cd": 1.5, "dtype": "fire"},
	]).arts
	var base_build := M._dummy({
		"realm": 2,
		"max_art_slots": 6,
		"tags": ["sword"],
		"life": {"wins": 5.0},
		"formation_standing": true,
		"base_lifespan": 300.0,
		"alt_arts": alt_arts,
		"effects": [
			{
				"id": "six_field_check",
				"on": "fight_start",
				"if": [
					{"read": "own.has_tag.sword", "op": "==", "value": 1},
					{"read": "own.life.wins", "op": ">=", "value": 5},
					{"read": "own.field_up", "op": "==", "value": 1},
				],
				"do": [
					{"swap_loadout": {}},
					{"burn_life": {"share": 0.1}},
					{"mod": {"dmg_more": 0.25, "for": 20.0}},
				],
			},
			{
				"id": "copy_on_foe",
				"on": "foe_art_fired",
				"limit": {"per_fight": 1},
				"do": [{"copy_foe_art": {"dmg_mult": 0.75}}],
			},
		],
	}, [
		{"name": "base_poke", "c": 0.8, "cost": 0.01, "cd": 2.0},
	])
	var foe_build := M._dummy({"realm": 2}, [
		{"name": "foe_slash", "c": 1.1, "cost": 0.02, "cd": 2.0},
	])

	var base_prof: FighterProfile = loader.from_sim_build(base_build, "base_6")
	var foe_prof: FighterProfile = loader.from_sim_build(foe_build, "foe")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))

	var g: float = pow(2.0, 5.0 / 8.0)
	var base_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, base_prof)
	var foe_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, foe_prof)
	assert_true(bool(base_pack.get("ok", false)), str(base_pack.get("reason", "")))
	assert_true(bool(foe_pack.get("ok", false)), str(foe_pack.get("reason", "")))
	if not bool(base_pack.get("ok", false)) or not bool(foe_pack.get("ok", false)):
		return

	var native_scaled: RefCounted = core.call(&"scale_profile_rung", base_pack["handle"], g)
	assert_eq(str(native_scaled.call(&"get_error")), "")

	var gd_cloned: FighterProfile = RatingLadder._clone_rung_profile(base_prof, "base_6@5", g)
	var gd_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, gd_cloned)
	assert_true(bool(gd_pack.get("ok", false)), str(gd_pack.get("reason", "")))
	if not bool(gd_pack.get("ok", false)):
		return

	var raw_nat: Dictionary = core.call(&"run", native_scaled, foe_pack["handle"], nk, 4242, true, {}, false)
	var raw_gd: Dictionary = core.call(&"run", gd_pack["handle"], foe_pack["handle"], nk, 4242, true, {}, false)
	assert_eq(int(raw_gd["winner"]), int(raw_nat["winner"]))
	assert_eq(int(raw_gd["t_ms"]), int(raw_nat["t_ms"]))
	assert_eq(float(raw_gd["a_end"]["hp"]), float(raw_nat["a_end"]["hp"]))
	assert_eq(float(raw_gd["b_end"]["hp"]), float(raw_nat["b_end"]["hp"]))
	assert_near(float(raw_gd["life_costs"]["A"]), float(raw_nat["life_costs"]["A"]), 1e-9)
	assert_near(float(raw_gd["life_costs"]["A"]), 30.0, 1e-9)
