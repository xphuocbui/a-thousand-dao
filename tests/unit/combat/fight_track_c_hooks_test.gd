extends DaoTestSuite
## Track C Lane C1 comprehensive GdUnit4 suite: verifies R4 (free_slots[kind]), R8 (prep_choices + situation gating),
## R9 (dynamic ground_tag + carried_ground_shares), R30 (mid-fight loadout changes + reset_side isolation),
## R35 (batch_grow / batch_decay_flat / batch_decay_share + merge_last guard), and R37 (5 micro-hooks)
## across BuildFileCompiler, FighterCompiler, FighterProfileLoader, NativeFightPack.compile_build_file,
## FightCore, and FightProbeAdapter.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const NativePack := preload("res://src/gameplay/combat/fight/native/native_pack.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


static func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 3) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(TestFixtures.game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert(p != null, "FightProbeAdapter.create returned null")
	return p


static func _fx(mod: Dictionary) -> Array:
	return [{"id": "m", "on": "always", "do": [{"mod": mod}]}]


static func _spec(id: String, extra: Dictionary = {}, stacks: float = 1.0, chance: float = 1.0) -> StatusSpec:
	var s := StatusSpec.new()
	s.id = id
	s.stacks = stacks
	s.chance = chance
	s.extra = extra
	return s


func test_r4_free_slots_compile_validation_and_native_parity() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf := {
		"name": "r4_ok",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"free_slots": {"pill": 1, "escape": 1},
		"arts": [
			{"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
			{"id": "a2", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
			{"id": "a3", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"},
			{"id": "p1", "c_art": 0.5, "cost_share": 0.02, "cooldown": 3.0, "element": "wood", "kind": "elem",
				"tags": ["pill"], "free_slot_kind": "pill"},
			{"id": "e1", "c_art": 0.0, "cost_share": 0.02, "cooldown": 4.0, "element": "wind", "kind": "elem",
				"escape": 0.5, "free_slot_kind": "escape"},
		],
	}
	var rec: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "R4 valid build compiles cleanly: %s" % "; ".join(bfc.errors))
	assert_eq((rec.arts as Array).size(), 5, "3 ordinary + 1 pill + 1 escape slotted")
	assert_eq(str(rec.arts[3].get("free_slot_kind", "")), "pill")
	assert_eq(str(rec.arts[4].get("free_slot_kind", "")), "escape")

	# Native C++ compiler parity
	var c_errs: Array = []
	var np: RefCounted = FightBackend.compile_build_file(gd, bf, c_errs)
	assert_true(np != null and c_errs.is_empty(), "C++ build_compiler compiles R4 build cleanly: %s" % "; ".join(c_errs))

	# Mismatch rejected in both GDScript and C++
	var bf_bad_tag: Dictionary = bf.duplicate(true)
	bf_bad_tag.arts = bf.arts.slice(0, 3) + [
		{"id": "wrong", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem",
			"tags": ["sword"], "free_slot_kind": "pill"},
	]
	assert_true(bfc.compile(bf_bad_tag).is_empty(), "GDScript rejects mismatched free_slot_kind")
	var bad_errs: Array = []
	var np_bad: RefCounted = FightBackend.compile_build_file(gd, bf_bad_tag, bad_errs)
	assert_true(np_bad == null and not bad_errs.is_empty(), "C++ rejects mismatched free_slot_kind")

	# Exceeding budget rejected
	var bf_over: Dictionary = bf.duplicate(true)
	bf_over["free_slots"] = {"pill": 0, "escape": 1}
	assert_true(bfc.compile(bf_over).is_empty(), "GDScript rejects exceeding free_slots[kind] budget")
	var over_errs: Array = []
	var np_over: RefCounted = FightBackend.compile_build_file(gd, bf_over, over_errs)
	assert_true(np_over == null and not over_errs.is_empty(), "C++ rejects exceeding free_slots[kind] budget")


func test_r8_prep_choices_situation_gating_and_foe_no_refusal() -> void:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf_foreseen := {
		"name": "r8_f",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"arts": [{"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"}],
		"prep_choices": {
			"_situation": "foreseen",
			"hoang_tuyen_depth": "deep",
			"thien_vows": ["no_retreat", "no_heal"],
			"thien_dao_rule": "no_refusal",
			"kiep_trials": 3,
		},
	}
	var rec_f: Dictionary = bfc.compile(bf_foreseen)
	assert_true(bfc.errors.is_empty(), "R8 foreseen compiles: %s" % "; ".join(bfc.errors))
	assert_near(float(rec_f.life.get("prep.hoang_tuyen_depth.deep", 0.0)), 1.0, 1e-9)
	assert_near(float(rec_f.life.get("prep.thien_vows.count", 0.0)), 2.0, 1e-9)
	assert_near(float(rec_f.life.get("prep.kiep_trials", 0.0)), 3.0, 1e-9)

	var bf_ambush: Dictionary = bf_foreseen.duplicate(true)
	bf_ambush.prep_choices["_situation"] = "ambush"
	var rec_a: Dictionary = bfc.compile(bf_ambush)
	assert_true(bfc.errors.is_empty(), "R8 ambush compiles: %s" % "; ".join(bfc.errors))
	assert_false(rec_a.get("life", {}).has("prep.thien_vows.count"), "ambush gates out foreseen-only thien_vows")
	assert_false(rec_a.get("life", {}).has("prep.kiep_trials"), "ambush gates out foreseen-only kiep_trials")
	assert_near(float(rec_a.life.get("prep.hoang_tuyen_depth.deep", 0.0)), 1.0, 1e-9, "ambush keeps hoang_tuyen_depth")

	var bf_blind: Dictionary = bf_foreseen.duplicate(true)
	bf_blind.prep_choices["_situation"] = "blind"
	var rec_b: Dictionary = bfc.compile(bf_blind)
	assert_true(bfc.errors.is_empty(), "R8 blind compiles: %s" % "; ".join(bfc.errors))
	assert_false(rec_b.get("life", {}).has("prep.hoang_tuyen_depth.deep"), "blind gates out foreseen/ambush depth")
	assert_false(rec_b.get("life", {}).has("prep.thien_dao_rule.no_refusal"), "blind gates out thien_dao_rule")

	# Runtime check: foe_no_refusal blocks Down refusal
	var refuse_fx := [{"id": "ref", "on": "down", "do": [{"refuse_down": {"hp_share": 0.25}}]}]
	var f: FightProbeAdapter = _probe(
		M._dummy({"effects": _fx({"foe_no_refusal": 1.0})}),
		M._dummy({"refusals": 1, "effects": refuse_fx}),
	)
	f.set_hp(SB, -10.0)
	f.defeat_check()
	assert_true(bool(f.get_side_field(SB, "down")), "MK_FOE_NO_REFUSAL blocks foe Down refusal")
	assert_true(f.get_hp(SB) < 0.0, "foe HP not restored by blocked refusal")


func test_r9_dynamic_ground_tag_expiry_and_carried_ground_scaling() -> void:
	var dom_fx := [{"id": "unfold", "on": "fight_start", "do": [{"ground_tag": {"tag": "domain", "for": 3.0, "cost_qi_share": 0.10}}]}]
	var f: FightProbeAdapter = _probe(M._dummy({"effects": dom_fx}), M._dummy())
	var q0: float = f.get_qi(SA)
	var qmax: float = f.get_qi_max(SA)
	f.fire_event(SA, "fight_start", {})
	assert_near(f.eval_read(SA, "tag.domain"), 1.0, 1e-9, "tag.domain active after ground_tag")
	assert_near(q0 - f.get_qi(SA), 0.10 * qmax, 1e-4, "ground_tag pays cost_qi_share")
	f.set_t(3000)
	f.pulse(SA)
	assert_near(f.eval_read(SA, "tag.domain"), 0.0, 1e-9, "tag.domain expires at 3000ms")

	# FighterCompiler carried_ground_shares scaling [1.0, 0.7, 0.5]
	var gd := game_data()
	var db := WorldDB.new()
	var c := Character.new()
	c.id = "c_ground"
	c.name = "GroundTest"
	c.realm_index = 1
	var tree := DaoDoTree.load_map(gd)
	var sheet := StatSheet.build(c, gd, db, tree)
	var bf_f: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], {"situation": "foreseen", "carried_l4_pts": 100.0})
	var bf_a: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], {"situation": "ambush", "carried_l4_pts": 100.0})
	var bf_b: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet, [], {"situation": "blind", "carried_l4_pts": 100.0})
	assert_near(float(bf_f.life.get("carried_ground_share", 0.0)), 1.0, 1e-9)
	assert_near(float(bf_a.life.get("carried_ground_share", 0.0)), 0.7, 1e-9)
	assert_near(float(bf_b.life.get("carried_ground_share", 0.0)), 0.5, 1e-9)
	assert_near(float(bf_f.layers[3]) - float(bf_a.layers[3]), 30.0, 1e-6, "foreseen vs ambush L4 delta = 30")
	assert_near(float(bf_a.layers[3]) - float(bf_b.layers[3]), 20.0, 1e-6, "ambush vs blind L4 delta = 20")


func test_r30_swap_loadout_remove_art_copy_foe_art_and_reset_side() -> void:
	# 1) swap_loadout on Down refusal (Luân Hồi)
	var swap_fx := [{"id": "ref_swap", "on": "down", "do": [
		{"refuse_down": {"hp_share": 0.50}},
		{"swap_loadout": {"min_cd": 1.0}},
	]}]
	var life2_art: Dictionary = M._dummy({}, [{"name": "life2", "c": 2.0, "cost": 0.02, "cd": 3.0}]).arts[0]
	var a_swap: Dictionary = M._dummy({"refusals": 1, "effects": swap_fx,
		"alt_arts": [life2_art]},
		[{"name": "life1", "c": 1.0, "cost": 0.02, "cd": 2.0}])
	var f_sw: FightProbeAdapter = _probe(a_swap, M._dummy())
	f_sw.set_hp(SA, -5.0)
	f_sw.set_t(2000)
	f_sw.defeat_check()
	assert_false(bool(f_sw.get_side_field(SA, "down")), "refused down survived")
	assert_true(bool(f_sw.get_side_field(SA, "using_alt_loadout")), "using_alt_loadout toggled true")
	var sw_ids: PackedStringArray = f_sw.get_side_field(SA, "art_ids")
	assert_eq(sw_ids.size(), 1)
	assert_eq(sw_ids[0], "life2", "swapped to alt_arts life2")

	# 2) remove_art (Kỳ sacrifice: requires cd >= min_cd, default 6.0s)
	var rem_fx := [{"id": "sac", "on": "fight_start", "do": [{"remove_art": {"slot": 0, "refund_qi_share": 0.20}}]}]
	var f_rm: FightProbeAdapter = _probe(
		M._dummy({"effects": rem_fx}, [
			{"name": "sac_art", "c": 1.0, "cost": 0.02, "cd": 6.0},
			{"name": "keep_art", "c": 1.0, "cost": 0.02, "cd": 2.0},
		]),
		M._dummy(),
	)
	f_rm.set_qi(SA, 0.5 * f_rm.get_qi_max(SA))
	var q0: float = f_rm.get_qi(SA)
	f_rm.fire_event(SA, "fight_start", {})
	var rem_arr: PackedInt32Array = f_rm.get_side_field(SA, "art_removed")
	assert_eq(rem_arr[0], 1, "slot 0 marked removed")
	assert_near(f_rm.get_qi(SA) - q0, 0.20 * f_rm.get_qi_max(SA), 1e-4, "remove_art refunded 20%% qi")
	f_rm.set_art_ready(SA, 0, 1000)
	f_rm.set_art_ready(SA, 1, 1000)
	f_rm.set_basic_ready(SA, 99999)
	f_rm.set_t(1000)
	f_rm.act(SA)
	var fired_rm: PackedInt32Array = f_rm.get_side_field(SA, "fired")
	assert_eq(fired_rm[0], 0, "removed slot 0 did not fire")
	assert_eq(fired_rm[1], 1, "remaining slot 1 fired")

	# 3) foe_art_fired + copy_foe_art + FightResult.last_seen_foe_art_id + repeated run isolation
	var copy_fx := [{"id": "steal", "on": "foe_art_fired", "limit": {"per_fight": 1},
		"do": [{"copy_foe_art": {"dmg_mult": 0.75, "half_first_cd": true}}]}]
	var a_cp: Dictionary = M._dummy({"max_art_slots": 3, "effects": copy_fx},
		[{"name": "own_slash", "c": 1.0, "cost": 0.02, "cd": 4.0}])
	var b_cp: Dictionary = M._dummy({}, [{"name": "foe_comet", "c": 2.0, "cost": 0.02, "cd": 2.0, "element": "fire", "dtype": "elem"}])
	var f_cp: FightProbeAdapter = _probe(a_cp, b_cp)
	f_cp.set_art_ready(SB, 0, 1000)
	f_cp.set_basic_ready(SB, 99999)
	f_cp.set_t(1000)
	f_cp.act(SB)
	var cp_ids: PackedStringArray = f_cp.get_side_field(SA, "art_ids")
	assert_eq(cp_ids.size(), 2, "copied foe art into empty slot")
	assert_eq(cp_ids[1], "foe_comet", "copied art id matches foe_comet")
	assert_eq(str(f_cp.get_side_field(SA, "last_seen_foe_art_id")), "foe_comet")

	# Full Fight.run + reset_side determinism check
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a_cp, "a_cp")
	var pb: FighterProfile = loader.from_sim_build(b_cp, "b_cp")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var r1: FightResult = Fight.new(pa, pb, k, 7, Fight.Order.FIXED, false).run()
	var r2: FightResult = Fight.new(pa, pb, k, 7, Fight.Order.FIXED, false).run()
	assert_eq(str(r1.last_seen_foe_art_id.get("A", "")), "foe_comet", "FightResult carries last_seen_foe_art_id")
	assert_eq(r1.t_ms, r2.t_ms, "repeated fights have identical t_ms (reset_side clean)")
	assert_eq(r1.winner, r2.winner)


func test_r35_batch_grow_decay_and_merge_last_guard() -> void:
	var grow_fx := [{"id": "grow", "on": "always", "do": [{"mod": {"batch_grow": 1.0, "element": "wood"}}]}]
	var f_gr: FightProbeAdapter = _probe(M._dummy({"effects": grow_fx}), M._dummy())
	f_gr.set_t(0)
	f_gr.add_stacks(SA, SB, "wood", 5.0, 8.0, false)
	f_gr.set_t(1000)
	f_gr.add_stacks(SA, SB, "wood", 5.0, 8.0, false)
	var dbs: Array = f_gr.get_side_field(SB, "debuffs")
	assert_eq(dbs.size(), 2, "merge_last guarded when MK_BATCH_GROW active")
	f_gr.set_t(2000)
	f_gr.pulse(SB)
	var dbs2: Array = f_gr.get_side_field(SB, "debuffs")
	assert_near(float(dbs2[0].n), 6.0, 1e-9, "batch 0 (>=5) grew +1 at t=2000")
	assert_near(float(dbs2[1].n), 5.0, 1e-9, "batch 1 not due until t=3000")

	var decay_fx := [
		{"id": "dec", "on": "always", "do": [{"mod": {"batch_decay_flat": 1.0, "element": "wood"}}]},
		{"id": "on_fade", "on": "batch_ended", "filter": {"kind": "buff", "element": "wood"},
			"do": [{"counter": {"id": "faded", "add": 1}}]},
	]
	var f_dc: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "faded"}], "effects": decay_fx}), M._dummy())
	f_dc.set_t(0)
	f_dc.add_stacks(SA, SA, "wood", 2.0, 2.0, true)
	f_dc.set_t(2000)
	f_dc.pulse(SA)
	assert_near(f_dc.eval_read(SA, "own.buff.wood"), 1.0, 1e-9, "faded 2 -> 1 at expiry pulse")
	f_dc.set_t(3000)
	f_dc.pulse(SA)
	assert_near(f_dc.eval_read(SA, "own.buff.wood"), 0.0, 1e-9, "faded 1 -> 0 at second pulse")
	assert_near(f_dc.eval_read(SA, "own.counter.faded"), 2.0, 1e-9, "batch_ended fired for each fade step")

	var share_fx := [{"id": "dsh", "on": "always", "do": [{"mod": {"batch_decay_share": 0.5, "element": "wood"}}]}]
	var f_sh: FightProbeAdapter = _probe(M._dummy({"effects": share_fx}), M._dummy())
	f_sh.set_t(0)
	f_sh.add_stacks(SA, SA, "wood", 4.0, 2.0, true)
	f_sh.set_t(2000)
	f_sh.pulse(SA)
	assert_near(f_sh.eval_read(SA, "own.buff.wood"), 2.0, 1e-9, "batch_decay_share 50%%: 4 -> 2")
	f_sh.set_t(3000)
	f_sh.pulse(SA)
	assert_near(f_sh.eval_read(SA, "own.buff.wood"), 1.0, 1e-9, "batch_decay_share 50%%: 2 -> 1")
	f_sh.set_t(4000)
	f_sh.pulse(SA)
	assert_near(f_sh.eval_read(SA, "own.buff.wood"), 0.0, 1e-9, "batch_decay_share 50%%: 1 -> 0")


func test_r37_five_micro_hooks() -> void:
	# 1) snap_cd_to_pulse (Vũ: snap to nearest pulse within tol share)
	var f_sn: FightProbeAdapter = _probe(
		M._dummy({"effects": _fx({"snap_cd_to_pulse": 0.05})}, [
			{"name": "rain_in", "c": 1.0, "cost": 0.02, "cd": 2.08},
			{"name": "rain_out", "c": 1.0, "cost": 0.02, "cd": 2.25},
		]),
		M._dummy(),
	)
	f_sn.set_art_ready(SA, 0, 1000)
	f_sn.set_art_ready(SA, 1, 99999)
	f_sn.set_basic_ready(SA, 99999)
	f_sn.set_t(1000)
	f_sn.act(SA)
	var rdy0: int = f_sn.get_art_ready(SA, 0)
	f_sn.set_art_ready(SA, 0, 99999)
	f_sn.set_art_ready(SA, 1, 1000)
	f_sn.act(SA)
	var rdy1: int = f_sn.get_art_ready(SA, 1)
	assert_eq(rdy0, 3000, "snap_cd_to_pulse snaps 2.08s within 5%% tol to 2.0s (ready=3000)")
	assert_eq(rdy1, 3250, "snap_cd_to_pulse leaves 2.25s outside 5%% tol unsnapped (ready=3250)")

	# 2) cost_over_pulse (Huyết)
	var f_cp: FightProbeAdapter = _probe(
		M._dummy({"effects": _fx({"cost_over_pulse": 1.0})}, [{"name": "blood", "c": 1.0, "cost": 0.0, "cd": 2.0, "hp_cost": 0.10}]),
		M._dummy(),
	)
	var hp0: float = f_cp.get_hp(SA)
	f_cp.set_art_ready(SA, 0, 1000)
	f_cp.set_basic_ready(SA, 99999)
	f_cp.set_t(1000)
	f_cp.act(SA)
	assert_near(f_cp.get_hp(SA), hp0, 1e-6, "cost_over_pulse defers hp_cost at act()")
	f_cp.set_t(2000)
	f_cp.pulse(SA)
	assert_near(hp0 - f_cp.get_hp(SA), 0.10 * f_cp.get_hp_max(SA), 1e-4, "deferred hp_cost drained on next pulse")

	# 3) body_as_L3 (Thể) & 4) unscoped_to_scope + chosen_tag (Si) via BuildFileCompiler
	var gd := game_data()
	var eff_dict: Dictionary = gd.file("combat_effects").get("effects", {})
	eff_dict["_TestBodyAsL3"] = {"body_as_L3": true}
	eff_dict["_TestSingleObsession"] = {"unscoped_to_scope": 0.5}
	var bfc := BuildFileCompiler.new(gd)
	var rec_bal3: Dictionary = bfc.compile({
		"name": "bal3", "realm": 2, "layers": [0, 0, 0, 0, 0],
		"ward": {"layers": [40, 0, 20, 10]},
		"body": {"resistance": 20.0, "layers": [0, 0, 0, 0]},
		"arts": [{"id": "fist", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys"}],
		"tree_effects": ["_TestBodyAsL3"],
	})
	var rec_si: Dictionary = bfc.compile({
		"name": "si", "realm": 0, "layers": [0, 0, 0, 0, 0],
		"chosen_tag": "sword",
		"effects": [{"id": "raw_l2", "on": "always", "do": [{"mod": {"L2": 40.0}}]}],
		"arts": [
			{"id": "sw", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys", "tags": ["sword"]},
			{"id": "pl", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "", "kind": "phys", "tags": ["palm"]},
		],
		"tree_effects": ["_TestSingleObsession"],
	})
	eff_dict.erase("_TestBodyAsL3")
	eff_dict.erase("_TestSingleObsession")

	assert_near(float(rec_bal3.M), 1.70, 1e-6, "body_as_L3 floors empty-gear L3 to 70 at realm 2")
	assert_near(float(rec_bal3.bs_mult), 1.70, 1e-6, "body_as_L3 floors body L3 to 70 at realm 2")

	rec_si["crit"] = 0.0
	var f_si: FightProbeAdapter = _probe(rec_si, M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0}))
	var shp0: float = f_si.get_hp(SB)
	f_si.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	var dmg_sw: float = shp0 - f_si.get_hp(SB)
	var shp1: float = f_si.get_hp(SB)
	f_si.hit(SA, SB, 1.0, "phys", 1, str(Fight.KIND_ART))
	var dmg_pl: float = shp1 - f_si.get_hp(SB)
	assert_near(dmg_sw / dmg_pl, 1.20, 1e-5, "unscoped_to_scope gives sword +20 L2 and palm +0 L2")

	# 5) leech_on_ticks (Ma)
	var f_lt0: FightProbeAdapter = _probe(M._dummy({"M": 1.0, "leech_hp": 0.20}), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f_lt0.set_hp(SA, 0.5 * f_lt0.get_hp_max(SA))
	var ahp0: float = f_lt0.get_hp(SA)
	f_lt0.apply_status_spec(SA, SB, _spec("bleed", {}, 5.0))
	f_lt0.set_t(1000)
	f_lt0.pulse(SB)
	assert_near(f_lt0.get_hp(SA) - ahp0, 0.0, 1e-6, "no tick leech without MK_LEECH_ON_TICKS")

	var f_lt1: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "leech_hp": 0.20, "effects": _fx({"leech_on_ticks": 1.0})}),
		M._dummy({"ward_pts": 0.0, "block": 0.0}),
	)
	f_lt1.set_hp(SA, 0.5 * f_lt1.get_hp_max(SA))
	var ahp1: float = f_lt1.get_hp(SA)
	var bhp1: float = f_lt1.get_hp(SB)
	f_lt1.apply_status_spec(SA, SB, _spec("bleed", {}, 5.0))
	f_lt1.set_t(1000)
	f_lt1.pulse(SB)
	var tick_dmg: float = bhp1 - f_lt1.get_hp(SB)
	assert_true(tick_dmg > 0.0, "bleed tick dealt damage")
	assert_near(f_lt1.get_hp(SA) - ahp1, 0.20 * tick_dmg, 1e-4, "MK_LEECH_ON_TICKS heals 20%% of tick dmg")
