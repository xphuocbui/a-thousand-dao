extends DaoTestSuite
## Regression tests for Story 002 (Native Fight Core memory safety, loop guards & GDScript parity):
## - V_FIRE_ART value copy preventing UAF on re-entrant swap_loadout / copy_foe_art
## - V_LAST_ACT_WINDOW rejecting every <= 0.0 (and ms(every) == 0) at pack time
## - Fight::act() refreshing stance suppress mid-loop after V_STATE
## - Pre-swap talisman usage ledger across swap_loadout (and clean Side::reset() across fights)
## - FightLogRow.Kind.FEED to_array() + NativeFightUnpack round-trip
## - CombatConstants.REQUIRED_K enforcing avoid_budget
## - BuildFileCompiler._max_art_slots() bounds guard on empty/missing slots_by_realm
## - FighterProfileLoader.from_sim_build() accepting formation_standing & base_lifespan

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


func after_test() -> void:
	FightBackend.reset_for_tests()


func _require_probe() -> bool:
	assert_bool(FightBackend.is_native_available()).is_true()
	if not FightBackend.is_native_available():
		return false
	var core: Object = FightBackend.get_core()
	var is_dbg: bool = core != null and core.has_method(&"is_debug_build") and bool(core.call(&"is_debug_build"))
	if is_dbg:
		assert_bool(FightProbeAdapter.is_available()).is_true()
	return FightProbeAdapter.is_available()


func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 3) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert(p != null, "FightProbeAdapter.create returned null")
	return p


func test_v_fire_art_reentrant_swap_loadout_no_uaf() -> void:
	if not _require_probe():
		return
	var alt_bolt := {
		"name": "triggered_bolt",
		"c": 1.5,
		"cost": 0.0,
		"cd": 10.0,
		"element": "fire",
		"dtype": "fire",
		"debuff": [2.0, 5.0],
		"statuses": [{"id": "bleed", "stacks": 1, "dur": 4.0}],
	}
	var alt_only: Array = M._dummy({}, [
		{"name": "alt_fallback", "c": 0.5, "cost": 0.0, "cd": 3.0},
	]).arts
	var main_arts: Array = M._dummy({}, [
		alt_bolt,
		{"name": "opener", "c": 0.1, "cost": 0.0, "cd": 1.0},
	]).arts
	# Start in alt_arts so s.arts() == s.live_arts; V_FIRE_ART fires alt_bolt, whose hit triggers swap_loadout
	# back to main_arts (clearing s.live_arts mid-Fight::hit()!). fa_copy must keep debuff & bleed intact.
	var a := M._dummy({
		"effects": [
			{
				"id": "enter_alt",
				"on": "fight_start",
				"do": [
					{"swap_loadout": {}},
					{"fire_art": {"which": "triggered_bolt", "share": 1.0}},
				],
			},
			{
				"id": "swap_on_hit",
				"on": "hit_landed",
				"limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}],
			},
		],
		"alt_arts": main_arts,
	}, alt_only)
	var b := M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0})

	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var res: FightResult = FightBackend.run(pa, pb, k, 7, Fight.Order.FIXED, {}, true)
	assert_true(res != null, "FightBackend.run returned non-null result")
	if res == null:
		return

	var saw_fire_debuff := false
	var saw_bleed := false
	for row in res.log_rows:
		if row.kind == FightLogRow.Kind.STACKS and row.side == "A" and row.other == "B" and row.art_id == &"fire":
			saw_fire_debuff = true
		if row.kind == FightLogRow.Kind.STATUS and row.side == "A" and row.other == "B" and row.art_id == &"bleed":
			saw_bleed = true
	assert_true(saw_fire_debuff, "V_FIRE_ART after re-entrant swap_loadout still applied fire debuff stacks")
	assert_true(saw_bleed, "V_FIRE_ART after re-entrant swap_loadout still applied bleed status")


func test_v_fire_art_reentrant_copy_foe_art_no_uaf() -> void:
	if not _require_probe():
		return
	var triggered_bolt := {
		"name": "triggered_bolt",
		"c": 1.2,
		"cost": 0.0,
		"cd": 10.0,
		"element": "water",
		"dtype": "cold",
		"debuff": [3.0, 6.0],
		"statuses": [{"id": "sundered", "stacks": 1, "dur": 4.0}],
	}
	var alt_arts: Array = M._dummy({}, [
		triggered_bolt,
		{"name": "alt_opener", "c": 0.2, "cost": 0.0, "cd": 2.0},
	]).arts
	var a := M._dummy({
		"max_art_slots": 8,
		"effects": [
			{
				"id": "enter_alt",
				"on": "fight_start",
				"do": [
					{"swap_loadout": {}},
					{"fire_art": {"which": "triggered_bolt", "share": 1.0}},
				],
			},
			{
				"id": "copy_on_hit",
				"on": "hit_landed",
				"limit": {"per_fight": 1},
				"do": [{"copy_foe_art": {"dmg_mult": 1.0}}],
			},
		],
		"alt_arts": alt_arts,
	}, [
		{"name": "main_filler", "c": 0.2, "cost": 0.0, "cd": 2.0},
	])
	var b := M._dummy(
		{"ward_pts": 0.0, "block": 0.0, "evade": 0.0},
		[{"name": "foe_bolt", "c": 0.5, "cost": 0.0, "cd": 1.0}]
	)
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var res: FightResult = FightBackend.run(pa, pb, k, 11, Fight.Order.FIXED, {}, true)
	assert_true(res != null, "FightBackend.run returned non-null result")
	if res == null:
		return
	var saw_water := false
	var saw_sundered := false
	for row in res.log_rows:
		if row.kind == FightLogRow.Kind.STACKS and row.side == "A" and row.other == "B" and row.art_id == &"water":
			saw_water = true
		if row.kind == FightLogRow.Kind.STATUS and row.side == "A" and row.other == "B" and row.art_id == &"sundered":
			saw_sundered = true
	assert_true(saw_water, "V_FIRE_ART after re-entrant copy_foe_art still applied water debuff stacks")
	assert_true(saw_sundered, "V_FIRE_ART after re-entrant copy_foe_art still applied sundered status")


func test_v_last_act_window_rejects_nonpositive_every() -> void:
	assert_true(FightBackend.is_native_available())
	var core: Object = FightBackend.get_core()
	var k := CombatConstants.from_game_data(game_data())
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var loader := FighterProfileLoader.new(k)
	for bad_every in [0.0, -1.0, 0.0001]:
		var build := M._dummy({
			"effects": [
				{
					"id": "bad_window",
					"on": "fight_start",
					"do": [{
						"last_act_window": {
							"seconds": 2.0,
							"every": bad_every,
							"hits": [{"c": 1.0, "dtype": "phys"}],
						},
					}],
				},
			],
		})
		var prof: FighterProfile = loader.from_sim_build(build, "bad_win_%s" % str(bad_every))
		assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
		var packed: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof)
		assert_false(bool(packed.get("ok", true)), "every=%s must fail pack validation" % str(bad_every))
		assert_true(str(packed.get("reason", "")).find("every") >= 0,
				"pack error mentions every for %s (got: %s)" % [str(bad_every), str(packed.get("reason", ""))])


func test_fight_act_refreshes_stance_suppress_in_same_tick() -> void:
	if not _require_probe():
		return
	var a := M._dummy({
		"states": [
			{"id": "open", "start": true, "mods": {}, "suppress": []},
			{"id": "locked", "start": false, "mods": {}, "suppress": ["suppressed_follow"]},
		],
		"effects": [
			{
				"id": "switch_on_opener",
				"on": "art_fired",
				"filter": {"art_id": "opener"},
				"do": [{"state": {"set": "locked"}}],
			},
		],
	}, [
		{"name": "opener", "c": 1.0, "cost": 0.0, "cd": 2.0},
		{"name": "suppressed_follow", "c": 1.0, "cost": 0.0, "cd": 2.0},
	])
	var p := _probe(a, M._dummy())
	p.set_t(5000)
	p.set_art_ready(SA, 0, 5000)
	p.set_art_ready(SA, 1, 5000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)

	var fired: PackedInt32Array = p.get_side_field(SA, "fired")
	assert_eq(fired[0], 1, "opener art fired")
	assert_eq(fired[1], 0, "suppressed_follow was suppressed in the same act() tick after V_STATE")


func test_talisman_usages_preserved_across_swap_loadout() -> void:
	assert_true(FightBackend.is_native_available())
	var tal_art := {
		"name": "tal_hoa_cau",
		"c": 1.2,
		"cost": 0.0,
		"cd": 1.0,
		"element": "fire",
		"dtype": "fire",
		"is_talisman": true,
		"talisman_tier": 1,
		"talisman_stock": 3,
		"talisman_template": "hoa_cau",
		"talisman_free_slot": true,
	}
	var alt_arts: Array = M._dummy({}, [
		{"name": "alt_blade", "c": 1.0, "cost": 0.0, "cd": 1.0},
	]).arts

	# Single swap: talisman fires once before swap_loadout removes it from active s.arts().
	var a_single := M._dummy({
		"effects": [
			{
				"id": "swap_after_tal",
				"on": "art_fired",
				"filter": {"art_id": "tal_hoa_cau"},
				"limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}],
			},
		],
		"alt_arts": alt_arts,
	}, [tal_art])
	var b := M._dummy({"n_body": 20.0})
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa1: FighterProfile = loader.from_sim_build(a_single, "a1")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var res1: FightResult = FightBackend.run(pa1, pb, k, 13, Fight.Order.FIXED, {}, false)
	var u1: Array = res1.talisman_usages.get("A", [])
	assert_eq(u1.size(), 1, "pre-swap talisman usage preserved when active loadout has no talisman")
	assert_eq(str(u1[0].get("art_id", "")), "tal_hoa_cau")
	assert_eq(int(u1[0].get("fired", 0)), 1)
	assert_eq(int(u1[0].get("stock_start", -1)), 3)
	assert_eq(int(u1[0].get("stock_left", -1)), 2)

	# Multi-swap: fire before swap 1 -> swap to alt -> swap back on alt_blade -> fire again -> total 2, stock_left 1.
	var a_multi := M._dummy({
		"effects": [
			{
				"id": "swap_out",
				"on": "art_fired",
				"filter": {"art_id": "tal_hoa_cau"},
				"limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}],
			},
			{
				"id": "swap_back",
				"on": "art_fired",
				"filter": {"art_id": "alt_blade"},
				"limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}],
			},
		],
		"alt_arts": alt_arts,
	}, [tal_art])
	var pa2: FighterProfile = loader.from_sim_build(a_multi, "a2")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var res2: FightResult = FightBackend.run(pa2, pb, k, 13, Fight.Order.FIXED, {}, false)
	var u2: Array = res2.talisman_usages.get("A", [])
	assert_eq(u2.size(), 1, "multi-swap merges into single slot record")
	assert_true(int(u2[0].get("fired", 0)) >= 2, "multi-swap accumulated pre-swap + post-swap-back fires (got %d)" % int(u2[0].get("fired", 0)))
	assert_eq(int(u2[0].get("stock_left", -1)), maxi(0, 3 - int(u2[0].get("fired", 0))))

	# Second run of a_single must not leak or double-count across Fight workspace resets.
	var res1_repeat: FightResult = FightBackend.run(pa1, pb, k, 13, Fight.Order.FIXED, {}, false)
	var u1_rep: Array = res1_repeat.talisman_usages.get("A", [])
	assert_eq(u1_rep.size(), 1)
	assert_eq(int(u1_rep[0].get("fired", 0)), 1, "Side::reset() prevents double-counting across fights")
	assert_eq(int(u1_rep[0].get("stock_left", -1)), 2)


func test_fight_log_row_kind_feed_to_array_and_roundtrip() -> void:
	var row := FightLogRow.new()
	row.kind = FightLogRow.Kind.FEED
	row.t_ms = 2500
	row.side = "A"
	row.art_id = &"slash_b"
	row.values = PackedFloat64Array([0.0, 1.0, 500.0])
	var arr: Array = row.to_array()
	assert_eq(arr, ["feed", 2500, "A", "slash_b", 0.0, 1.0, 500.0])
	var unpacked: FightLogRow = NativeFightUnpack.to_log_row(arr)
	assert_true(unpacked != null, "NativeFightUnpack.to_log_row returned non-null row")
	if unpacked == null:
		return
	assert_eq(unpacked.kind, FightLogRow.Kind.FEED)
	assert_eq(unpacked.t_ms, 2500)
	assert_eq(unpacked.side, "A")
	assert_eq(unpacked.art_id, &"slash_b")
	assert_eq(unpacked.to_array(), arr)


func test_combat_constants_missing_avoid_budget_records_error() -> void:
	var raw: Dictionary = (game_data().file("combat_engine") as Dictionary).duplicate(true)
	(raw["K"] as Dictionary).erase("avoid_budget")
	var k := CombatConstants.from_dict(raw)
	assert_false(k.errors.is_empty(), "missing avoid_budget records a validation error")
	assert_true("\n".join(k.errors).find("avoid_budget") >= 0)


func test_build_file_compiler_max_art_slots_empty_slots_by_realm() -> void:
	var bfc := BuildFileCompiler.new(game_data())
	bfc._c = {}
	assert_eq(bfc._max_art_slots({}, 2), 0, "empty _c returns 0 without OOB")
	bfc._c = {"slots_by_realm": []}
	assert_eq(bfc._max_art_slots({"bonus_slots": 2}, 99), 0, "empty slots_by_realm returns 0 without OOB")


func test_fighter_profile_loader_accepts_formation_standing_and_base_lifespan() -> void:
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var b := M._dummy({"formation_standing": true, "base_lifespan": 240.0})
	var p: FighterProfile = loader.from_sim_build(b, "form_life")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	assert_true(p != null, "from_sim_build returned non-null FighterProfile")
	if p == null:
		return
	assert_true(p.formation_standing)
	assert_near(p.base_lifespan, 240.0, 1e-9)
