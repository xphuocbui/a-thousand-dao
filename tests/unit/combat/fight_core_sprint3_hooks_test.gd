extends DaoTestSuite
## Unit & parity tests for Sprint 3 Wave 1 — 8 shared C++17 engine hooks:
## 1. compile_counts_and_life_bridge (C4, C9, C10, C17, D8)
## 2. stat_and_stack_inherit (C2 recursion guard + stack_alias, C13 companion_to_player_pct, C16 untaught_variant_extra)
## 3. overcap_and_flood_pool (E1 V_GAIN_QI EV_OVERFLOW, overcap_res, C11 qi_max_bonus_pct cap)
## 4. multi_stance_policy (E5 coexisting stances via stance_group / coexists_with, legacy exclusive preserved)
## 5. incomplete_set_count (C5/D5 pieces:1 fractured set bonus, incomplete_sets cap 3, disable_full_set)
## 6. counter_reset_guard (C7 protect_counter preserves remnant_movement / shao_movement across non-[song] arts)
## 7. damage_stagger (C14 damage_stagger_pct 35% deflected into 4.0s stagger_pool drained smoothly across 4 pulses)
## 8. trigger_can_crit (C21 trigger_can_crit enables crits on free_hit and return_damage + fires EV_CRIT)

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
	assert(bfc.errors.is_empty(), "compile A: %s" % "; ".join(bfc.errors))
	var rec_b: Dictionary = bfc.compile(bf_b)
	assert(bfc.errors.is_empty(), "compile B: %s" % "; ".join(bfc.errors))
	var k := CombatConstants.from_game_data(gd)
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(rec_a, "a")
	var pb: FighterProfile = loader.from_sim_build(rec_b, "b")
	assert(loader.errors.is_empty(), "load: %s" % "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert(p != null, "FightProbeAdapter.create returned null")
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
