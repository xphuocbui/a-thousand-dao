extends DaoTestSuite
## Unit & parity tests for shared C++17 engine hooks, prep/ground/loadout rules, and micro-hooks:
## - Sprint 3 Wave 1 hooks: compile_counts_and_life_bridge, stat_and_stack_inherit, overcap_and_flood_pool,
##   multi_stance_policy, incomplete_set_count, counter_reset_guard, damage_stagger, trigger_can_crit
## - Track C hooks: R4 (free_slots[kind]), R8 (prep_choices + situation gating),
##   R9 (dynamic ground_tag + carried_ground_shares), R30 (mid-fight loadout changes + reset_side isolation),
##   R35 (batch_grow / batch_decay_flat / batch_decay_share + merge_last guard), and R37 (5 micro-hooks)

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


func after_test() -> void:
	FightBackend.reset_for_tests()
	super.after_test()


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
	var k := CombatConstants.from_game_data(TestFixtures.game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert_true(p != null, "FightProbeAdapter.create returned null")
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


func _base_build_file(arts: Array, extra: Dictionary = {}) -> Dictionary:
	var bf := {
		"name": "sprint3_fighter",
		"realm": 1,
		"layers": [0.0, 0.0, 0.0, 0.0, 0.0],
		"n_body": 4.0,
		"n_qi": 2.0,
		"ward": {"ws_base": 0.0, "block": 0.0, "payload": 0.0},
		"arts": arts,
	}
	for k in extra:
		bf[k] = extra[k]
	return bf


func _compile_probe(bf_a: Dictionary, bf_b: Dictionary, fight_seed: int = 7) -> FightProbeAdapter:
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var rec_a: Dictionary = bfc.compile(bf_a)
	assert_true(bfc.errors.is_empty(), "compile A: %s" % "; ".join(bfc.errors))
	var rec_b: Dictionary = bfc.compile(bf_b)
	assert_true(bfc.errors.is_empty(), "compile B: %s" % "; ".join(bfc.errors))
	var k := CombatConstants.from_game_data(gd)
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(rec_a, "a")
	var pb: FighterProfile = loader.from_sim_build(rec_b, "b")
	assert_true(loader.errors.is_empty(), "load: %s" % "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert_true(p != null, "FightProbeAdapter.create returned null")
	return p


func _assert_native_compile_parity(bf_a: Dictionary, bf_b: Dictionary, fight_seed: int = 13) -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	assert_bool(nk != null).is_true()

	# Path 1: GDScript BuildFileCompiler -> FighterProfileLoader -> NativeFightPack.pack_profile
	var pa_gd: FighterProfile = FighterCompiler.from_build_file(bf_a, gd)
	var pb_gd: FighterProfile = FighterCompiler.from_build_file(bf_b, gd)
	assert_bool(pa_gd != null and pb_gd != null).is_true()
	var na_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, pa_gd)
	var nb_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, pb_gd)
	assert_bool(bool(na_gd.get("ok", false)) and bool(nb_gd.get("ok", false))).is_true()

	# Path 2: C++ FightCore.compile_build_file
	var na_cpp: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf_a)
	var nb_cpp: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf_b)
	assert_str(str(na_cpp.get("reason", ""))).is_empty()
	assert_str(str(nb_cpp.get("reason", ""))).is_empty()

	var r_gd: Dictionary = FightBackend.run_native_handles(na_gd["handle"], nb_gd["handle"], nk, fight_seed, Fight.Order.FIXED, {}, false)
	var r_cpp: Dictionary = FightBackend.run_native_handles(na_cpp["handle"], nb_cpp["handle"], nk, fight_seed, Fight.Order.FIXED, {}, false)
	assert_str(str(r_cpp.get("winner", ""))).is_equal(str(r_gd.get("winner", "")))
	assert_int(int(r_cpp.get("t_ms", -1))).is_equal(int(r_gd.get("t_ms", -2)))
	var a_hp_gd: float = float((r_gd.get("a_end", {}) as Dictionary).get("hp", 0.0))
	var a_hp_cpp: float = float((r_cpp.get("a_end", {}) as Dictionary).get("hp", 0.0))
	var b_hp_gd: float = float((r_gd.get("b_end", {}) as Dictionary).get("hp", 0.0))
	var b_hp_cpp: float = float((r_cpp.get("b_end", {}) as Dictionary).get("hp", 0.0))
	assert_float(absf(a_hp_cpp - a_hp_gd)).is_less_equal(1e-9)
	assert_float(absf(b_hp_cpp - b_hp_gd)).is_less_equal(1e-9)


# ==============================================================================
# Hook 1: compile_counts_and_life_bridge (C4, C9, C10, C17, D8)
# ==============================================================================

func test_hook1_weapon_and_sword_counts_preserve_stances() -> void:
	if not _require_probe():
		return
	var strike := {"id": "slash", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "metal", "kind": "phys", "tags": ["sword"]}
	var stance_def := {"id": "still_blade", "start": true, "mods": {"L2": 10.0}}
	var one_sword_eff := {
		"id": "c4_one_sword",
		"on": "always",
		"if": [{"read": "own.sword_count", "op": "==", "value": 1}],
		"do": [{"mod": {"L2": 25.0}}],
	}
	var bf_1 := _base_build_file([strike], {
		"items": ["blade-mirror-trace-sword", "body-bone-cleaver"],
		"states": [stance_def],
		"effects": [one_sword_eff],
	})
	var bf_2 := _base_build_file([strike], {
		"items": ["blade-mirror-trace-sword", "blade-rain-calling-sword"],
		"states": [stance_def],
		"effects": [one_sword_eff],
	})
	var dummy := _base_build_file([strike])

	var p1 := _compile_probe(bf_1, dummy)
	assert_float(p1.eval_read(SA, {"side": 0, "key": "weapon_count", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(2.0, 1e-9)
	assert_float(p1.eval_read(SA, {"side": 0, "key": "sword_count", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(1.0, 1e-9)
	# Stance is NOT stripped and both stance (+10 L2) + one_sword (+25 L2) apply simultaneously
	assert_str(str(p1.get_side_state(SA).get("state", ""))).is_equal("still_blade")
	assert_float(p1.m(SA, "L2")).is_greater_equal(35.0 - 1e-6)

	var p2 := _compile_probe(bf_2, dummy)
	assert_float(p2.eval_read(SA, {"side": 0, "key": "sword_count", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(2.0, 1e-9)
	# With 2 swords, c4_one_sword does NOT apply; only stance (+10) plus item L2 lines apply
	assert_float(p1.m(SA, "L2") - p2.m(SA, "L2")).is_greater_equal(15.0)
	_assert_native_compile_parity(bf_1, dummy)


func test_hook1_active_art_count_excludes_rolled_arts() -> void:
	if not _require_probe():
		return
	var a1 := {"id": "a1", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "fire", "kind": "elem"}
	var a2 := {"id": "a2", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "fire", "kind": "elem"}
	var a3 := {"id": "a3", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "fire", "kind": "elem"}
	var r1 := {"id": "r1", "c_art": 0.8, "cost_share": 0.01, "cooldown": 1.5, "element": "fire", "kind": "phys", "is_common_rolled": true}
	var r2 := {"id": "r2", "c_art": 0.8, "cost_share": 0.01, "cooldown": 1.5, "element": "fire", "kind": "phys", "is_common_rolled": true}
	var c10_eff := {
		"id": "c10_steady",
		"on": "always",
		"if": [{"read": "own.active_art_count", "op": "<=", "value": 4}],
		"do": [{"mod": {"L2": 20.0}}],
	}
	var bf := _base_build_file([a1, a2, a3, r1, r2], {"realm": 3, "effects": [c10_eff]})
	var dummy := _base_build_file([a1], {"realm": 3})
	var p := _compile_probe(bf, dummy)
	assert_float(p.eval_read(SA, {"side": 0, "key": "active_art_count", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(3.0, 1e-9)
	assert_float(p.m(SA, "L2")).is_equal_approx(20.0, 1e-9)
	_assert_native_compile_parity(bf, dummy)


func test_hook1_art_speed_deficit_capped_and_non_recursive() -> void:
	if not _require_probe():
		return
	var strike := {"id": "heavy", "c_art": 1.5, "cost_share": 0.03, "cooldown": 4.0, "element": "earth", "kind": "phys"}
	var dummy := _base_build_file([strike])
	# Case 1: +10% art speed -> deficit 0.0
	var p_fast := _compile_probe(_base_build_file([strike], {"modifiers": [{"key": "art_speed_pct", "value": 10.0}]}), dummy)
	assert_float(p_fast.eval_read(SA, {"side": 0, "key": "art_speed_deficit", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(0.0, 1e-9)
	# Case 2: -25% art speed -> deficit 0.25
	var p_slow := _compile_probe(_base_build_file([strike], {"modifiers": [{"key": "art_speed_pct", "value": -25.0}]}), dummy)
	assert_float(p_slow.eval_read(SA, {"side": 0, "key": "art_speed_deficit", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(0.25, 1e-9)
	# Case 3: -80% art speed + self-referencing effect scaling off art_speed_deficit -> clamped at 0.40, zero recursion
	var bf_cap := _base_build_file([strike], {
		"modifiers": [{"key": "art_speed_pct", "value": -80.0}],
		"effects": [{
			"id": "c17_gravity",
			"on": "always",
			"scale": {"read": "own.art_speed_deficit", "per": 0.01, "floor": false},
			"do": [{"mod": {"L2": 1.0, "art_speed": -0.5}}],
		}],
	})
	var p_cap := _compile_probe(bf_cap, dummy)
	assert_float(p_cap.eval_read(SA, {"side": 0, "key": "art_speed_deficit", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(0.40, 1e-9)
	assert_float(p_cap.m(SA, "L2")).is_equal_approx(40.0, 1e-9)
	_assert_native_compile_parity(bf_cap, dummy)


func test_hook1_life_skill_bridge_character_and_build_file() -> void:
	if not _require_probe():
		return
	var gd := game_data()
	var db := WorldDB.new()
	var c := Character.new()
	c.id = "npc_life_bridge"
	c.name = "Luyện Đan Sư"
	c.realm_index = 1
	c.linh_can.elements = {"moc": 70.0}
	c.skills["dan_dao"] = {"level": 5}
	c.skills["luyen_khi"] = {"level": 3}
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	sheet.add_mod("test_boots", "travel_speed_pct", 30.0)
	var bf_char: Dictionary = FighterCompiler.character_build_file(c, gd, db, sheet)
	var life: Dictionary = bf_char.get("life", {})
	assert_float(float(life.get("skill.dan_dao", 0.0))).is_equal_approx(5.0, 1e-9)
	assert_float(float(life.get("skill.luyen_khi", 0.0))).is_equal_approx(3.0, 1e-9)
	assert_float(float(life.get("skill.travel_speed_pct", 0.0))).is_greater_equal(30.0 - 1e-6)

	# Standalone build file forwarding out_of_fight modifier into own.life.skill.travel_speed_pct
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "wind", "kind": "elem"}
	var bf_raw := _base_build_file([strike], {
		"modifiers": [{"key": "travel_speed_pct", "value": 24.0}, {"key": "pill_effect_pct", "value": 15.0}],
		"effects": [{
			"id": "d8_travel_bridge",
			"on": "always",
			"scale": {"read": "own.life.skill.travel_speed_pct", "per": 1.0, "floor": true},
			"do": [{"mod": {"evade": 0.25}}],
		}],
	})
	var dummy := _base_build_file([strike])
	var p := _compile_probe(bf_raw, dummy)
	assert_float(p.eval_read(SA, {"side": 0, "key": "life", "param": "skill.travel_speed_pct", "window_ms": 0, "what": ""})).is_equal_approx(24.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "life", "param": "skill.pill_effect_pct", "window_ms": 0, "what": ""})).is_equal_approx(15.0, 1e-9)
	assert_float(p.m(SA, "evade")).is_equal_approx(6.0, 1e-9)
	_assert_native_compile_parity(bf_raw, dummy)


# ==============================================================================
# Hook 2: stat_and_stack_inherit (C2, C13, C16)
# ==============================================================================

func test_hook2_c2_foe_debuff_as_own_buff_stack_alias_and_recursion_guard() -> void:
	if not _require_probe():
		return
	var strike := {"id": "rot", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "wood", "kind": "elem"}
	var c2_eff := {
		"id": "c2_petrified_heartwood",
		"on": "always",
		"do": [{"mod": {"foe_debuff_as_own_buff": 0.5}}],
	}
	# Mutual scaling on BOTH sides to prove recursion guard holds even under symmetric mirror!
	var read_eff := {
		"id": "c2_fire_scale",
		"on": "always",
		"scale": {"read": "own.stack.fire", "per": 1.0, "floor": true},
		"do": [{"mod": {"L2": 4.0}}],
	}
	var bf_a := _base_build_file([strike], {
		"stack_alias": {"wood": ["fire"]},
		"effects": [c2_eff, read_eff],
	})
	var bf_b := _base_build_file([strike], {
		"stack_alias": {"wood": ["fire"]},
		"effects": [c2_eff, read_eff],
	})
	var p := _compile_probe(bf_a, bf_b)
	p.add_stacks(SA, SB, "wood", 7.0, 10.0, false)
	# floor(0.5 * 7) = 3.0 wood buffs inherited from foe debuffs; stack_alias wood->fire makes own.stack.fire == 3.0!
	assert_float(p.eval_read(SA, {"side": 0, "key": "buff", "param": "wood", "window_ms": 0, "what": ""})).is_equal_approx(3.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "buff", "param": "fire", "window_ms": 0, "what": ""})).is_equal_approx(3.0, 1e-9)
	assert_float(p.m(SA, "L2")).is_equal_approx(12.0, 1e-9)
	# Also verify opponent reads 0 (no wood debuff on SA) and did not recurse
	assert_float(p.m(SB, "L2")).is_equal_approx(0.0, 1e-9)
	_assert_native_compile_parity(bf_a, bf_b)


func test_hook2_c13_companion_to_player_pct() -> void:
	if not _require_probe():
		return
	var fan_art := {"id": "fan_gust", "c_art": 1.5, "cost_share": 0.02, "cooldown": 2.0, "element": "ice", "kind": "elem", "tags": ["fan"]}
	var other_art := {"id": "plain_hit", "c_art": 1.5, "cost_share": 0.02, "cooldown": 2.0, "element": "fire", "kind": "elem", "tags": ["palm"]}
	var bf_base := _base_build_file([fan_art, other_art], {
		"modifiers": [{"key": "companion_power_pct", "value": 100.0}],
	})
	var bf_aid := _base_build_file([fan_art, other_art], {
		"modifiers": [{"key": "companion_power_pct", "value": 100.0}],
		"effects": [{
			"id": "c13_spiritual_aid",
			"on": "always",
			"do": [{"mod": {"companion_to_player_pct": 0.5, "tags": ["fan"]}}],
		}],
	})
	var dummy := _base_build_file([fan_art])
	var p_base := _compile_probe(bf_base, dummy)
	var p_aid := _compile_probe(bf_aid, dummy)
	var d_fan_base: float = p_base.hit(SA, SB, 1.5, "cold", 0, "art")
	var d_fan_aid: float = p_aid.hit(SA, SB, 1.5, "cold", 0, "art")
	# 100% companion_power * 0.5 share = 1.5x damage on [fan] art!
	assert_float(d_fan_aid / d_fan_base).is_equal_approx(1.5, 1e-6)
	# Unscoped [palm] art is completely unaffected
	var d_other_base: float = p_base.hit(SA, SB, 1.5, "fire", 1, "art")
	var d_other_aid: float = p_aid.hit(SA, SB, 1.5, "fire", 1, "art")
	assert_float(d_other_aid).is_equal_approx(d_other_base, 1e-6)
	_assert_native_compile_parity(bf_aid, dummy)


func test_hook2_c16_untaught_variant_extra() -> void:
	if not _require_probe():
		return
	var phys_art := {"id": "iron_cut", "c_art": 1.5, "cost_share": 0.02, "cooldown": 2.0, "element": "metal", "kind": "phys"}
	var thunder_art := {"id": "bolt", "c_art": 1.5, "cost_share": 0.02, "cooldown": 2.0, "element": "thunder", "kind": "elem"}
	var ice_art := {"id": "shard", "c_art": 1.5, "cost_share": 0.02, "cooldown": 2.0, "element": "ice", "kind": "elem"}
	var c16_eff := {
		"id": "c16_untaught_surge",
		"on": "always",
		"do": [{"mod": {"untaught_variant_extra": 0.30}}],
	}
	var bf_base := _base_build_file([phys_art], {"purity": {"ice": 60.0, "thunder": 90.0}})
	var bf_c16 := _base_build_file([phys_art], {"purity": {"ice": 60.0, "thunder": 90.0}, "effects": [c16_eff]})
	var bf_taught_all := _base_build_file([phys_art, thunder_art, ice_art], {"purity": {"ice": 60.0, "thunder": 90.0}, "effects": [c16_eff]})
	var dummy := _base_build_file([phys_art])

	var p_base := _compile_probe(bf_base, dummy)
	var p_c16 := _compile_probe(bf_c16, dummy)
	var p_taught := _compile_probe(bf_taught_all, dummy)

	assert_float(p_c16.eval_read(SA, {"side": 0, "key": "untaught_variant", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(1.0, 1e-9)
	assert_float(p_taught.eval_read(SA, {"side": 0, "key": "untaught_variant", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(0.0, 1e-9)

	var d_base: float = p_base.hit(SA, SB, 1.5, "phys", 0, "art")
	var d_c16: float = p_c16.hit(SA, SB, 1.5, "phys", 0, "art")
	var d_taught: float = p_taught.hit(SA, SB, 1.5, "phys", 0, "art")
	assert_float(d_c16 / d_base).is_equal_approx(1.30, 1e-6)
	assert_float(d_taught).is_equal_approx(d_base, 1e-6)
	_assert_native_compile_parity(bf_c16, dummy)


# ==============================================================================
# Hook 3: overcap_and_flood_pool (E1, C11/C12)
# ==============================================================================

func test_hook3_gain_qi_emits_overflow() -> void:
	if not _require_probe():
		return
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "water", "kind": "elem"}
	var bf := _base_build_file([strike], {
		"counters": [{"id": "ov_hits"}],
		"effects": [{
			"id": "e1_flood_listen",
			"on": "overflow",
			"do": [{"counter": {"id": "ov_hits", "add": 1}}],
		}],
	})
	var dummy := _base_build_file([strike])
	var p := _compile_probe(bf, dummy)
	# Fighter starts at full Qi (room == 0); gain_qi must emit EV_OVERFLOW!
	p.run_actions(SA, [{"verb": "gain_qi", "arg": {"share": 0.25}, "then": [], "otherwise": []}])
	assert_float(p.get_counter(SA, "ov_hits")).is_equal_approx(1.0, 1e-9)


func test_hook3_overcap_res_and_qi_max_bonus_pct_cap() -> void:
	if not _require_probe():
		return
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "water", "kind": "elem"}
	var bf_res := _base_build_file([strike], {
		"modifiers": [
			{"key": "resist_pct", "value": 380.0, "scope": ["fire"]},
			{"key": "resist_pct", "value": 320.0, "scope": ["cold"]},
			{"key": "resist_pct", "value": 100.0, "scope": ["physical"]},
			{"key": "linh_luc_pct", "value": 200.0},
		],
	})
	var bf_mod := _base_build_file([strike], {
		"modifiers": [{"key": "linh_luc_pct", "value": 60.0}],
	})
	var dummy := _base_build_file([strike])

	var p := _compile_probe(bf_res, dummy)
	assert_float(p.eval_read(SA, {"side": 0, "key": "overcap_res", "param": "fire", "window_ms": 0, "what": ""})).is_equal_approx(80.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "overcap_res", "param": "cold", "window_ms": 0, "what": ""})).is_equal_approx(20.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "overcap_res", "param": "phys", "window_ms": 0, "what": ""})).is_equal_approx(0.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "overcap_res", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(100.0, 1e-9)
	# +200% linh_luc_pct -> qi_max_bonus_pct strictly capped at 1.50
	assert_float(p.eval_read(SA, {"side": 0, "key": "qi_max_bonus_pct", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(1.50, 1e-9)

	var p_mod := _compile_probe(bf_mod, dummy)
	assert_float(p_mod.eval_read(SA, {"side": 0, "key": "qi_max_bonus_pct", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(0.60, 1e-9)
	_assert_native_compile_parity(bf_res, dummy)


# ==============================================================================
# Hook 4: multi_stance_policy (E5)
# ==============================================================================

func test_hook4_dual_stance_coexistence_and_legacy_mutually_exclusive() -> void:
	if not _require_probe():
		return
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "metal", "kind": "phys"}
	var bf := _base_build_file([strike], {
		"states": [
			{"id": "sword_a", "stance_group": "sword_form", "mods": {"L2": 15.0}},
			{"id": "sword_b", "stance_group": "sword_form", "mods": {"L2": 22.0}},
			{"id": "water_field", "stance_group": "field_stance", "tags": ["field"], "mods": {"L2": 10.0}},
			{"id": "legacy_one", "mods": {"L2": 5.0}},
			{"id": "legacy_two", "mods": {"L2": 7.0}},
			{"id": "explicit_co", "coexists_with": ["legacy_two"], "mods": {"L2": 3.0}},
		],
	})
	var dummy := _base_build_file([strike])
	var p := _compile_probe(bf, dummy)

	# Enter two stances in distinct stance_groups -> BOTH coexist and stack mods!
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "sword_a"}, "then": [], "otherwise": []}])
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "water_field"}, "then": [], "otherwise": []}])
	var st_both: Dictionary = p.get_side_state(SA)
	var active_both: Array = st_both.get("active_states", [])
	assert_int(active_both.size()).is_equal(2)
	assert_bool("sword_a" in active_both and "water_field" in active_both).is_true()
	assert_float(p.eval_read(SA, {"side": 0, "key": "state", "param": "sword_a", "window_ms": 0, "what": ""})).is_equal_approx(1.0, 1e-9)
	assert_float(p.eval_read(SA, {"side": 0, "key": "state", "param": "water_field", "window_ms": 0, "what": ""})).is_equal_approx(1.0, 1e-9)
	assert_float(p.m(SA, "L2")).is_equal_approx(25.0, 1e-9)

	# Enter sword_b (same group as sword_a) -> replaces sword_a ONLY, keeps water_field!
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "sword_b"}, "then": [], "otherwise": []}])
	var active_swapped: Array = p.get_side_state(SA).get("active_states", [])
	assert_int(active_swapped.size()).is_equal(2)
	assert_bool("sword_b" in active_swapped and "water_field" in active_swapped).is_true()
	assert_bool("sword_a" in active_swapped).is_false()
	assert_float(p.m(SA, "L2")).is_equal_approx(32.0, 1e-9)

	# Toggle sword_b off -> removes ONLY sword_b, water_field stays active!
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "sword_b", "toggle": true}, "then": [], "otherwise": []}])
	var active_after_toggle: Array = p.get_side_state(SA).get("active_states", [])
	assert_int(active_after_toggle.size()).is_equal(1)
	assert_str(str(active_after_toggle[0])).is_equal("water_field")
	assert_float(p.m(SA, "L2")).is_equal_approx(10.0, 1e-9)

	# Legacy states with no stance_group / no coexists_with remain strictly mutually exclusive
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "legacy_one"}, "then": [], "otherwise": []}])
	assert_int((p.get_side_state(SA).get("active_states", []) as Array).size()).is_equal(1)
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "legacy_two"}, "then": [], "otherwise": []}])
	var active_leg: Array = p.get_side_state(SA).get("active_states", [])
	assert_int(active_leg.size()).is_equal(1)
	assert_str(str(active_leg[0])).is_equal("legacy_two")

	# Explicit coexists_with allows coexistence with legacy_two
	p.run_actions(SA, [{"verb": "state", "arg": {"set": "explicit_co"}, "then": [], "otherwise": []}])
	var active_co: Array = p.get_side_state(SA).get("active_states", [])
	assert_int(active_co.size()).is_equal(2)
	assert_float(p.m(SA, "L2")).is_equal_approx(10.0, 1e-9)


# ==============================================================================
# Hook 5: incomplete_set_count (C5 + D5)
# ==============================================================================

func test_hook5_incomplete_sets_cap_and_disable_full_set() -> void:
	if not _require_probe():
		return
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "ice", "kind": "elem"}
	# Wear 1 piece each from 4 distinct sets -> incomplete_sets capped at 3!
	var bf_inc := _base_build_file([strike], {
		"items": [
			"bt-ice-knot-needle",
			"bt-glazed-frost-sword",
			"bt-fisher-sword",
			"bt-frost-lotus-banner",
		],
		"effects": [{
			"id": "c5_shard_scale",
			"on": "always",
			"scale": {"read": "own.incomplete_sets", "per": 1.0, "floor": true},
			"do": [{"mod": {"L2": 10.0}}],
		}],
	})
	var dummy := _base_build_file([strike])
	var p_inc := _compile_probe(bf_inc, dummy)
	assert_float(p_inc.eval_read(SA, {"side": 0, "key": "incomplete_sets", "param": "", "window_ms": 0, "what": ""})).is_equal_approx(3.0, 1e-9)
	_assert_native_compile_parity(bf_inc, dummy)

	# Full 3/3 bt-clear-glaze WITHOUT vs WITH disable_full_set:
	# 2-piece bonus (+4% crit) remains; 3-piece full-set bonus ("Every Fifth a Star") is stripped!
	var gd := game_data()
	var bfc := BuildFileCompiler.new(gd)
	var bf_full := _base_build_file([strike], {
		"items": ["bt-glazed-frost-sword", "bt-frost-star-ring", "bt-ink-frost-robe"],
	})
	var bf_disabled := _base_build_file([strike], {
		"items": ["bt-glazed-frost-sword", "bt-frost-star-ring", "bt-ink-frost-robe"],
		"effects": [{"id": "c5_keeper", "on": "always", "do": [{"mod": {"disable_full_set": 1.0}}]}],
	})
	var rec_full: Dictionary = bfc.compile(bf_full)
	var rec_dis: Dictionary = bfc.compile(bf_disabled)
	var has_set2_full := false
	var has_set2_dis := false
	var has_fifth_full := false
	var has_fifth_dis := false
	for ef in rec_full.get("effects", []):
		var eid: String = str((ef as Dictionary).get("id", ""))
		if eid == "set:bt-clear-glaze":
			has_set2_full = true
		if eid.begins_with("eff:Every Fifth a Star"):
			has_fifth_full = true
	for ef in rec_dis.get("effects", []):
		var eid: String = str((ef as Dictionary).get("id", ""))
		if eid == "set:bt-clear-glaze":
			has_set2_dis = true
		if eid.begins_with("eff:Every Fifth a Star"):
			has_fifth_dis = true
	assert_bool(has_set2_full and has_set2_dis).is_true()
	assert_bool(has_fifth_full).is_true()
	assert_bool(has_fifth_dis).is_false()
	_assert_native_compile_parity(bf_disabled, dummy)


func test_hook5_d5_one_piece_fractured_set_bonus_activates() -> void:
	if not _require_probe():
		return
	# Verify BuildFileCompiler + C++ pack_library support explicit pieces: 1 set bonuses (D5)
	var gd := game_data()
	var custom_sets := {
		"constants": {"set_bonus_min_pieces": 2},
		"sets": [{
			"id": "d5-fractured-test",
			"pieces": ["bt-glazed-frost-sword", "bt-frost-star-ring"],
			"bonuses": [
				{"pieces": 1, "modifiers": [{"key": "damage_more", "value": 12.0, "scope": []}]},
				{"pieces": 2, "modifiers": [{"key": "damage_more", "value": 30.0, "scope": []}]},
			],
		}],
	}
	var bfc := BuildFileCompiler.new(gd)
	bfc._sets = custom_sets
	var strike := {"id": "poke", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "ice", "kind": "elem"}
	var rec: Dictionary = bfc.compile(_base_build_file([strike], {"items": ["bt-glazed-frost-sword"]}))
	assert_bool(bfc.errors.is_empty()).is_true()
	var found_d5 := false
	for ef in rec.get("effects", []):
		if str((ef as Dictionary).get("id", "")) == "set:d5-fractured-test":
			found_d5 = true
			break
	assert_bool(found_d5).is_true()
	assert_int(int(rec.get("incomplete_sets", 0))).is_equal(1)

	# Verify C++ pack_library + compile_build_file also activates pieces: 1 identically!
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var payload := {
		"combat_library": gd.file("combat_library"),
		"combat_effects": gd.file("combat_effects"),
		"items_sets": custom_sets,
		"combat_engine": gd.file("combat_engine"),
		"node_cost_min_pct": -50.0,
	}
	var nlib: RefCounted = core.call(&"pack_library", nk, payload)
	assert_str(str(nlib.call(&"get_error"))).is_empty()
	var bf_d5 := _base_build_file([strike], {"items": ["bt-glazed-frost-sword"]})
	var np_cpp: RefCounted = core.call(&"compile_build_file", nk, nlib, bf_d5)
	assert_str(str(np_cpp.call(&"get_error"))).is_empty()
	var loader := FighterProfileLoader.new(k)
	var p_gd: FighterProfile = loader.from_sim_build(rec, "d5")
	var np_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, p_gd)
	var dummy_np: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, _base_build_file([strike]))
	var r_gd: Dictionary = FightBackend.run_native_handles(np_gd["handle"], dummy_np["handle"], nk, 9, Fight.Order.FIXED, {}, false)
	var r_cpp: Dictionary = FightBackend.run_native_handles(np_cpp, dummy_np["handle"], nk, 9, Fight.Order.FIXED, {}, false)
	var b_hp_gd: float = float((r_gd.get("b_end", {}) as Dictionary).get("hp", 0.0))
	var b_hp_cpp: float = float((r_cpp.get("b_end", {}) as Dictionary).get("hp", 0.0))
	assert_float(absf(b_hp_cpp - b_hp_gd)).is_less_equal(1e-9)


# ==============================================================================
# Hook 6: counter_reset_guard (C7)
# ==============================================================================

func test_hook6_c7_protect_counter_blocks_musical_sequence_reset() -> void:
	if not _require_probe():
		return
	var non_song := {"id": "palm_push", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "wood", "kind": "phys", "tags": ["palm"]}
	var reset_eff := {
		"id": "remnant-broken",
		"on": "art_fired",
		"filter": {"not_tags": ["song"]},
		"do": [{"counter": {"id": "remnant_movement", "set": 0}}],
	}
	var bf_normal := _base_build_file([non_song], {
		"counters": [{"id": "remnant_movement"}],
		"effects": [reset_eff],
	})
	var bf_guarded := _base_build_file([non_song], {
		"counters": [{"id": "remnant_movement"}],
		"effects": [
			reset_eff,
			{"id": "c7_unbroken_cadence", "on": "always", "do": [{"mod": {"protect_counter": 1.0}}]},
		],
	})
	var dummy := _base_build_file([non_song])

	var p_norm := _compile_probe(bf_normal, dummy)
	p_norm.set_counter(SA, "remnant_movement", 3.0)
	p_norm.fire_event(SA, "art_fired", {"art_id": "palm_push", "tags": ["palm"]})
	assert_float(p_norm.get_counter(SA, "remnant_movement")).is_equal_approx(0.0, 1e-9)

	var p_guard := _compile_probe(bf_guarded, dummy)
	p_guard.set_counter(SA, "remnant_movement", 3.0)
	p_guard.fire_event(SA, "art_fired", {"art_id": "palm_push", "tags": ["palm"]})
	assert_float(p_guard.get_counter(SA, "remnant_movement")).is_equal_approx(3.0, 1e-9)
	_assert_native_compile_parity(bf_guarded, dummy)


# ==============================================================================
# Hook 7: damage_stagger (C14)
# ==============================================================================

func test_hook7_c14_damage_stagger_35pct_drains_over_4_pulses() -> void:
	if not _require_probe():
		return
	var strike := {"id": "heavy_blow", "c_art": 2.0, "cost_share": 0.02, "cooldown": 2.0, "element": "metal", "kind": "phys"}
	var bf_att := _base_build_file([strike])
	var bf_dfn_plain := _base_build_file([strike])
	var bf_dfn_stag := _base_build_file([strike], {
		"effects": [{"id": "c14_petrification", "on": "always", "do": [{"mod": {"damage_stagger_pct": 0.35}}]}],
	})

	var p_plain := _compile_probe(bf_att, bf_dfn_plain)
	var hp0_plain: float = float(p_plain.get_side_state(SB).get("hp", 0.0))
	var d_plain: float = p_plain.hit(SA, SB, 2.0, "phys", 0, "art")
	var loss_plain: float = hp0_plain - float(p_plain.get_side_state(SB).get("hp", 0.0))
	assert_float(loss_plain).is_equal_approx(d_plain, 1e-6)

	var p_stag := _compile_probe(bf_att, bf_dfn_stag)
	var hp0_stag: float = float(p_stag.get_side_state(SB).get("hp", 0.0))
	var d_imm: float = p_stag.hit(SA, SB, 2.0, "phys", 0, "art")
	var st_after_hit: Dictionary = p_stag.get_side_state(SB)
	var imm_loss: float = hp0_stag - float(st_after_hit.get("hp", 0.0))
	var pool_after_hit: float = float(st_after_hit.get("stagger_pool", 0.0))
	assert_float(d_imm).is_equal_approx(d_plain * 0.65, 1e-6)
	assert_float(imm_loss).is_equal_approx(d_plain * 0.65, 1e-6)
	assert_float(pool_after_hit).is_equal_approx(d_plain * 0.35, 1e-6)

	# Drain across 4 pulses: each pulse takes exactly 1/4 of staggered damage!
	var prev_hp: float = float(st_after_hit.get("hp", 0.0))
	for pulse_i in 4:
		p_stag.set_t((pulse_i + 1) * 1000)
		p_stag.pulse(SB)
		var cur_st: Dictionary = p_stag.get_side_state(SB)
		var cur_hp: float = float(cur_st.get("hp", 0.0))
		assert_float(prev_hp - cur_hp).is_equal_approx(d_plain * 0.35 * 0.25, 1e-6)
		prev_hp = cur_hp
	assert_float(float(p_stag.get_side_state(SB).get("stagger_pool", 0.0))).is_equal_approx(0.0, 1e-9)
	assert_float(hp0_stag - prev_hp).is_equal_approx(d_plain, 1e-5)
	_assert_native_compile_parity(bf_att, bf_dfn_stag)


# ==============================================================================
# Hook 8: trigger_can_crit (C21)
# ==============================================================================

func test_hook8_c21_trigger_can_crit_free_hit_and_return_damage() -> void:
	if not _require_probe():
		return
	var strike := {"id": "chime", "c_art": 1.0, "cost_share": 0.02, "cooldown": 2.0, "element": "metal", "kind": "phys"}
	var crit_counter_eff := {
		"id": "count_crits",
		"on": "crit",
		"do": [{"counter": {"id": "crits", "add": 1}}],
	}
	var bf_no := _base_build_file([strike], {
		"counters": [{"id": "crits"}],
		"modifiers": [{"key": "crit_chance_pct", "value": 100.0}, {"key": "crit_damage_pct", "value": 30.0}],
		"effects": [crit_counter_eff],
	})
	var bf_yes := _base_build_file([strike], {
		"counters": [{"id": "crits"}],
		"modifiers": [{"key": "crit_chance_pct", "value": 100.0}, {"key": "crit_damage_pct", "value": 30.0}],
		"effects": [
			crit_counter_eff,
			{"id": "c21_unstruck_bronze", "on": "always", "do": [{"mod": {"trigger_can_crit": 1.0}}]},
		],
	})
	var dummy := _base_build_file([strike])

	var p_no := _compile_probe(bf_no, dummy)
	var p_yes := _compile_probe(bf_yes, dummy)

	# 1. Triggered free_hit (HK_TRIGGER, trig=true)
	var d_fh_no: float = p_no.hit(SA, SB, 1.0, "phys", -1, "trigger", true)
	var d_fh_yes: float = p_yes.hit(SA, SB, 1.0, "phys", -1, "trigger", true)
	# Default crit_mult = 1.7 + 0.30 = 2.0x!
	assert_float(d_fh_yes / d_fh_no).is_equal_approx(2.0, 1e-6)
	assert_float(p_no.get_counter(SA, "crits")).is_equal_approx(0.0, 1e-9)
	assert_float(p_yes.get_counter(SA, "crits")).is_equal_approx(1.0, 1e-9)

	# 2. Triggered return_damage
	var hp_no_0: float = float(p_no.get_side_state(SB).get("hp", 0.0))
	var hp_yes_0: float = float(p_yes.get_side_state(SB).get("hp", 0.0))
	p_no.run_actions(SA, [{"verb": "return_damage", "arg": {"share": 0.5, "dtype": "phys"}, "then": [], "otherwise": []}], {"amount": 200.0})
	p_yes.run_actions(SA, [{"verb": "return_damage", "arg": {"share": 0.5, "dtype": "phys"}, "then": [], "otherwise": []}], {"amount": 200.0})
	var ret_no: float = hp_no_0 - float(p_no.get_side_state(SB).get("hp", 0.0))
	var ret_yes: float = hp_yes_0 - float(p_yes.get_side_state(SB).get("hp", 0.0))
	assert_float(ret_yes / ret_no).is_equal_approx(2.0, 1e-6)
	assert_float(p_no.get_counter(SA, "crits")).is_equal_approx(0.0, 1e-9)
	assert_float(p_yes.get_counter(SA, "crits")).is_equal_approx(2.0, 1e-9)
	_assert_native_compile_parity(bf_yes, dummy)


# ==============================================================================
# Track C: R4, R8, R9, R30, R35, R37 hooks & prep
# ==============================================================================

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
	var tree := TestFixtures.tree()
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
	var gd := TestFixtures.mutable_game_data({
		"combat_effects": {
			"effects": {
				"_TestBodyAsL3": {"body_as_L3": true},
				"_TestSingleObsession": {"unscoped_to_scope": 0.5},
			}
		}
	})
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
