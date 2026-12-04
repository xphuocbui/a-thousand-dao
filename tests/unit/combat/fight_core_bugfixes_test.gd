extends DaoTestSuite
## Regression & parity tests for Native FightCore C++ bugfixes:
## - BUG-0002: tal_shields UAF / iterator invalidation during EV_SHIELD_BROKEN
## - BUG-0003: dangling base_art & slot-loop corruption on swap_loadout / copy_foe_art
## - BUG-0011: Fight::move_own_debuffs preserving by_dtype and each (stack_timers) on merge
## - BUG-0019, BUG-0036, BUG-0037: NativeFightPack / FightBackend.compile_build_file C++ parity

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const NativePack := preload("res://src/gameplay/combat/fight/native/native_pack.gd")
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


static func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 3) -> FightProbeAdapter:
	var k := CombatConstants.load_file()
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert(p != null, "FightProbeAdapter.create returned null")
	return p


static func _native_probe_from_builds(gd: GameData, bf_a: Dictionary, bf_b: Dictionary) -> Object:
	var core: Object = FightBackend.get_core()
	var k := CombatConstants.from_game_data(gd)
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var errs_a: Array = []
	var errs_b: Array = []
	var na: RefCounted = FightBackend.compile_build_file(gd, bf_a, errs_a)
	var nb: RefCounted = FightBackend.compile_build_file(gd, bf_b, errs_b)
	assert(na != null and errs_a.is_empty(), "compile A failed: %s" % "; ".join(errs_a))
	assert(nb != null and errs_b.is_empty(), "compile B failed: %s" % "; ".join(errs_b))
	var probe_obj: Object = ClassDB.instantiate(&"FightProbe")
	assert(probe_obj != null, "FightProbe instantiate failed")
	var ok: bool = bool(probe_obj.call(&"create", na, nb, nk, 3, true, {}, false))
	assert(ok, "FightProbe.create failed")
	return probe_obj


static func _spec(id: String, extra: Dictionary = {}, stacks: float = 1.0, chance: float = 1.0) -> StatusSpec:
	var s := StatusSpec.new()
	s.id = id
	s.stacks = stacks
	s.chance = chance
	s.extra = extra
	return s


func test_bug_0002_tal_shields_reentrant_shield_broken_no_uaf() -> void:
	if not _require_probe():
		return
	# Defender holds two active talisman shields and an on:shield_broken effect that re-enters defend()
	# via self_hit and counts broken events. Both shields break cleanly without UAF/iterator invalidation.
	var dfn_fx := [
		{
			"id": "sb_reenter",
			"on": "shield_broken",
			"do": [
				{"counter": {"id": "broken_cnt", "add": 1}},
				{"self_hit": {"c": 1.0, "dtype": "phys"}},
			],
		},
	]
	var dfn_arts := [
		{"name": "tal_w1", "c": 0.0, "cost": 0.0, "cd": 2.0, "is_talisman": true, "talisman_ward_s": 10.0, "talisman_ward_dur": 10.0},
		{"name": "tal_w2", "c": 0.0, "cost": 0.0, "cd": 2.0, "is_talisman": true, "talisman_ward_s": 10.0, "talisman_ward_dur": 10.0},
	]
	var dfn := M._dummy({
		"ward_pts": 0.0, "block": 0.0, "evade": 0.0,
		"counters": [{"id": "broken_cnt"}],
		"effects": dfn_fx,
	}, dfn_arts)
	var att := M._dummy({"M": 1.0, "crit": 0.0})
	var p := _probe(att, dfn)
	p.set_t(1000)
	p.set_art_ready(SB, 0, 1000)
	p.set_art_ready(SB, 1, 1000)
	p.set_basic_ready(SB, 99999)
	p.act(SB)

	# Direct hit breaks both 10.0 shields and triggers re-entrant EV_SHIELD_BROKEN callbacks.
	p.hit(SA, SB, 50.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(p.get_counter(SB, "broken_cnt"), 2.0, 1e-9, "BUG-0002: both broken talisman shields fired EV_SHIELD_BROKEN")
	assert_false(bool(p.get_side_field(SB, "down")), "defender survived re-entrant shield_broken test")

	# Also verify MK_SWEEP_WARDS path breaks talisman shields cleanly with re-entrant shield_broken.
	var att_sweep := M._dummy({
		"M": 1.0, "crit": 0.0,
		"effects": [{"id": "sw", "on": "always", "do": [{"mod": {"sweep_wards": 50.0}}]}],
	})
	var p2 := _probe(att_sweep, dfn)
	p2.set_t(1000)
	p2.set_art_ready(SB, 0, 1000)
	p2.set_art_ready(SB, 1, 1000)
	p2.set_basic_ready(SB, 99999)
	p2.act(SB)
	p2.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(p2.get_counter(SB, "broken_cnt"), 2.0, 1e-9, "BUG-0002: sweep_wards broke both talisman shields cleanly")


func test_bug_0003_live_arts_shape_and_swap_loadout_slot_loop_safe() -> void:
	if not _require_probe():
		return
	# 1) Fighter enters live_arts (via swap_loadout into alt_arts), fires a stepped+movement art whose
	#    EV_STEP_UNLOCKED triggers copy_foe_art (reallocating live_arts). Must not UAF base_art.
	var step_art := {
		"name": "step_blade", "c": 1.0, "cost": 0.01, "cd": 2.0,
		"steps": [
			{"unlock": [], "c_mult": 2.0},
		],
		"movements": [
			{"n": 1, "do": [{"counter": {"id": "mov_cnt", "add": 1}}]},
		],
		"movement_counter": "mov_cnt",
	}
	var a_fx := [
		{"id": "enter_alt", "on": "fight_start", "do": [{"swap_loadout": {}}]},
		{"id": "copy_on_step", "on": "step_unlocked", "limit": {"per_fight": 1},
			"do": [{"copy_foe_art": {"dmg_mult": 1.0}}]},
	]
	var resolved_step_art: Dictionary = M._dummy({}, [step_art]).arts[0]
	var a_build := M._dummy({
		"max_art_slots": 4,
		"counters": [{"id": "mov_cnt"}],
		"effects": a_fx,
		"alt_arts": [resolved_step_art],
	}, [{"name": "base_jab", "c": 1.0, "cost": 0.01, "cd": 2.0}])
	var b_build := M._dummy({}, [{"name": "foe_bolt", "c": 1.5, "cost": 0.01, "cd": 2.0, "element": "fire", "dtype": "elem"}])
	var p := _probe(a_build, b_build)

	# Foe fires slot 0 so last_art is valid for copy_foe_art, and SA enters alt_arts (live_arts).
	p.set_t(1000)
	p.set_art_ready(SB, 0, 1000)
	p.set_basic_ready(SB, 99999)
	p.act(SB)
	p.fire_event(SA, "fight_start", {})
	assert_true(bool(p.get_side_field(SA, "using_alt_loadout")), "SA switched to alt_arts (live_arts)")

	# Fire slot 0 of live_arts: triggers shape() -> EV_STEP_UNLOCKED -> copy_foe_art(), then movements.
	p.set_t(5000)
	p.set_art_ready(SA, 0, 5000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)
	var ids: PackedStringArray = p.get_side_field(SA, "art_ids")
	assert_eq(ids.size(), 2, "BUG-0003: copy_foe_art appended foe_bolt during live_arts shape()")
	assert_eq(ids[1], "foe_bolt")
	assert_near(p.get_counter(SA, "mov_cnt"), 1.0, 1e-9, "BUG-0003: movement action executed cleanly after live_arts reallocation")

	# 2) swap_loadout during EV_ART_FIRED on slot 0 must exit Fight::act slot loop instead of firing slot 1 of new loadout.
	var swap_on_fire := [
		{"id": "swap_fire", "on": "art_fired", "limit": {"per_fight": 1}, "do": [{"swap_loadout": {}}]},
	]
	var alt_pair: Array = M._dummy({}, [
		{"name": "alt_0", "c": 1.0, "cost": 0.01, "cd": 2.0},
		{"name": "alt_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	]).arts
	var a2 := M._dummy({"effects": swap_on_fire, "alt_arts": alt_pair}, [
		{"name": "main_0", "c": 1.0, "cost": 0.01, "cd": 2.0},
		{"name": "main_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p2 := _probe(a2, M._dummy())
	p2.set_t(5000)
	p2.set_art_ready(SA, 0, 5000)
	p2.set_art_ready(SA, 1, 5000)
	p2.set_basic_ready(SA, 99999)
	p2.act(SA)
	assert_true(bool(p2.get_side_field(SA, "using_alt_loadout")), "swapped to alt loadout on slot 0 art_fired")
	var fired2: PackedInt32Array = p2.get_side_field(SA, "fired")
	assert_eq(fired2.size(), 2)
	assert_eq(fired2[0], 0, "BUG-0003: new loadout slot 0 not fired")
	assert_eq(fired2[1], 0, "BUG-0003: new loadout slot 1 not fired in same pulse after swap")


func test_bug_0011_move_own_debuffs_preserves_by_dtype_and_each_on_merge() -> void:
	if not _require_probe():
		return
	# 1) by_dtype (sundered): A has 2 phys, B has 1 elem -> after move + pulse, B retains 3.0 stacks.
	var p := _probe(M._dummy(), M._dummy())
	p.set_t(0)
	assert_true(p.apply_status_spec(SB, SA, _spec("sundered", {"dtype": "phys"}, 2.0)))
	assert_true(p.apply_status_spec(SA, SB, _spec("sundered", {"dtype": "elem"}, 1.0)))
	p.move_own_debuffs(SA, 0.001)
	var st_before: Dictionary = p.get_statuses(SB)
	assert_near(float(st_before.get("sundered", {}).get("stacks", 0.0)), 3.0, 1e-9, "sundered merged to 3.0 before pulse")
	p.set_t(1000)
	p.pulse(SB)
	var st_after: Dictionary = p.get_statuses(SB)
	assert_near(float(st_after.get("sundered", {}).get("stacks", 0.0)), 3.0, 1e-9, "BUG-0011: sundered stays 3.0 after pulse")

	# 2) stack_timers / each (drunk): A has 2.0, B has 1.0 -> after move + pulse, B retains 3.0 stacks.
	var p2 := _probe(M._dummy(), M._dummy())
	p2.set_t(0)
	assert_true(p2.apply_status_spec(SB, SA, _spec("drunk", {}, 2.0)))
	assert_true(p2.apply_status_spec(SA, SB, _spec("drunk", {}, 1.0)))
	p2.move_own_debuffs(SA, 0.001)
	var st2_before: Dictionary = p2.get_statuses(SB)
	assert_near(float(st2_before.get("drunk", {}).get("stacks", 0.0)), 3.0, 1e-9, "drunk merged to 3.0 before pulse")
	p2.set_t(1000)
	p2.pulse(SB)
	var st2_after: Dictionary = p2.get_statuses(SB)
	assert_near(float(st2_after.get("drunk", {}).get("stacks", 0.0)), 3.0, 1e-9, "BUG-0011: drunk stays 3.0 after pulse")


func test_bug_0019_cpp_compile_prep_choices_array_and_ky_go_clamp() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var base_art := {"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"}
	var bf := {
		"name": "bug0019_cpp",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"arts": [base_art],
		"prep_choices": {
			"_situation": "foreseen",
			"kiep_trials": ["half_qi", "seventy_hp"],
			"thien_dao_rule": ["no_refusal"],
			"ky_go_sacrifice": 5,
		},
	}
	var bf_auto := {
		"name": "bug0019_auto",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"arts": [base_art],
		"prep_choices": {
			"_situation": "foreseen",
			"ky_go_sacrifice": -1,
		},
	}
	var p: Object = _native_probe_from_builds(gd, bf, bf_auto)
	# kiep_trials ["half_qi", "seventy_hp"] -> +16.0 L2
	assert_near(float(p.call(&"m", SA, "L2", {})), 16.0, 1e-9, "BUG-0019 C++: Array kiep_trials grants +8 L2 per trial")
	# thien_dao_rule ["no_refusal"] -> foe_no_refusal == 1.0
	assert_near(float(p.call(&"m", SA, "foe_no_refusal", {})), 1.0, 1e-9, "BUG-0019 C++: Array thien_dao_rule grants foe_no_refusal")
	# life keys for kiep_trials, thien_dao_rule, and ky_go_sacrifice in [-1, 15]
	var k := CombatConstants.from_game_data(gd)
	var ec := EffectCompiler.new(k)
	var r_kiep: Dictionary = NativeFightPack._pack_read(ec._read("own.life.prep.kiep_trials", "probe", {}))
	var r_rule: Dictionary = NativeFightPack._pack_read(ec._read("own.life.prep.thien_dao_rule", "probe", {}))
	var r_sac: Dictionary = NativeFightPack._pack_read(ec._read("own.life.prep.ky_go_sacrifice", "probe", {}))
	assert_near(float(p.call(&"eval_read", SA, r_kiep, {})), 2.0, 1e-9)
	assert_near(float(p.call(&"eval_read", SA, r_rule, {})), 1.0, 1e-9)
	assert_near(float(p.call(&"eval_read", SA, r_sac, {})), 5.0, 1e-9, "BUG-0019 C++: ky_go_sacrifice=5 preserved")
	assert_near(float(p.call(&"eval_read", SB, r_sac, {})), -1.0, 1e-9, "BUG-0019 C++: ky_go_sacrifice=-1 preserved")


func test_bug_0036_cpp_compile_realm_oob_and_empty_art_slots() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var base_art := {"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"}
	for bad_realm in [-1, 5]:
		var errs_oob: Array = []
		var np_oob: RefCounted = FightBackend.compile_build_file(gd, {
			"name": "bad_r", "realm": bad_realm, "layers": [0, 0, 0, 0, 0],
			"arts": [base_art], "tree_effects": ["Bare Rack"],
		}, errs_oob)
		assert_true(np_oob == null and not errs_oob.is_empty(), "BUG-0036 C++: rejects realm %d cleanly" % bad_realm)

	# Realm 0 has 3 slots. 1 ordinary art + 1 talisman_free_slot art => 2 empty_art_slots.
	# Bare Rack grants L5 +5 per empty_art_slot (kind=companion) -> L5 +10.0 on companion ctx.
	var bf_free := {
		"name": "bug0036_free",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"arts": [
			base_art,
			{"id": "tal_free", "c_art": 0.0, "cost_share": 0.0, "cooldown": 2.0, "element": "fire", "kind": "elem",
				"is_talisman": true, "talisman_free_slot": true},
		],
		"tree_effects": ["Bare Rack"],
	}
	var p: Object = _native_probe_from_builds(gd, bf_free, {
		"name": "dum", "realm": 0, "layers": [0, 0, 0, 0, 0], "arts": [base_art],
	})
	assert_near(float(p.call(&"m", SA, "L5", {"kind": "companion"})), 10.0, 1e-9,
		"BUG-0036 C++: empty_art_slots ignores talisman_free_slot (2 empty slots -> +10 L5)")


func test_bug_0037_cpp_compile_no_ward_reserved_and_ward_eff_floor() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var base_art := {"id": "a1", "c_art": 1.0, "cost_share": 0.03, "cooldown": 2.0, "element": "fire", "kind": "elem"}

	# 1) no_ward=true with reserved=0.80 and extra reserved ward 0.30 (reserved_cap=0.90):
	#    reserved must remain 0.80 (qi_max = 0.20 * qi_base), not 0.60.
	var bf_nw := {
		"name": "bug0037_nw",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"n_qi": 10.0,
		"reserved": 0.80,
		"no_ward": true,
		"wards": [
			{"id": "xw_res", "fields": {"model": "reserved", "payload": {"all": 1.0}, "reserve": 0.30}},
		],
		"arts": [base_art],
	}
	var bf_plain := {
		"name": "bug0037_plain",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"n_qi": 10.0,
		"reserved": 0.80,
		"arts": [base_art],
	}
	var p_nw: Object = _native_probe_from_builds(gd, bf_nw, bf_plain)
	var st_nw: Dictionary = p_nw.call(&"get_side_state", SA) as Dictionary
	var st_pl: Dictionary = p_nw.call(&"get_side_state", SB) as Dictionary
	var qm_nw: float = float(st_nw.get("qi_max", 0.0))
	var qm_pl: float = float(st_pl.get("qi_max", 0.0))
	assert_near(qm_nw, qm_pl, 1e-6, "BUG-0037 C++: no_ward reserved=0.80 not reduced by post-cap xres subtraction")

	# 2) we <= -100.0 must be floored at ws_floor (0.1) so drain/cost/reserve stay finite.
	var bf_we := {
		"name": "bug0037_we",
		"realm": 0,
		"layers": [0, 0, 0, 0, 0],
		"ward": {"ws_base": 0.0, "we": -120.0},
		"wards": [
			{"id": "xw_d", "fields": {"model": "drain", "payload": {"all": 1.0}, "drain_base": 0.328, "cost": 1.0}},
		],
		"arts": [base_art],
	}
	var p_we: Object = _native_probe_from_builds(gd, bf_we, bf_plain)
	var res_we: Dictionary = p_we.call(&"run") as Dictionary
	assert_false(res_we.has("error") and str(res_we.get("error", "")) != "", "BUG-0037 C++: we=-120 compiles and runs without NaN/Inf")
	var st_we: Dictionary = p_we.call(&"get_side_state", SA) as Dictionary
	var qi_we: float = float(st_we.get("qi", 0.0))
	assert_false(is_nan(qi_we) or is_inf(qi_we), "BUG-0037 C++: qi stays finite")
