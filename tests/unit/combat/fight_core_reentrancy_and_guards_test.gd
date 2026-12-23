extends DaoTestSuite
## Regression & parity tests for Native FightCore C++ reentrancy, memory safety, loop guards & GDScript parity:
## - BUG-0002: tal_shields UAF / iterator invalidation during EV_SHIELD_BROKEN
## - BUG-0003: dangling base_art & slot-loop corruption on swap_loadout / copy_foe_art
## - BUG-0011: Fight::move_own_debuffs preserving by_dtype and each (stack_timers) on merge
## - BUG-0019, BUG-0036, BUG-0037: NativeFightPack / FightBackend.compile_build_file C++ parity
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
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED, {}, false)
	assert_true(p != null, "FightProbeAdapter.create returned null")
	return p


func _native_probe_from_builds(gd: GameData, bf_a: Dictionary, bf_b: Dictionary) -> Object:
	var core: Object = FightBackend.get_core()
	var k := CombatConstants.from_game_data(gd)
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var errs_a: Array = []
	var errs_b: Array = []
	var na: RefCounted = FightBackend.compile_build_file(gd, bf_a, errs_a)
	var nb: RefCounted = FightBackend.compile_build_file(gd, bf_b, errs_b)
	assert_true(na != null and errs_a.is_empty(), "compile A failed: %s" % "; ".join(errs_a))
	assert_true(nb != null and errs_b.is_empty(), "compile B failed: %s" % "; ".join(errs_b))
	var probe_obj: Object = ClassDB.instantiate(&"FightProbe")
	assert_true(probe_obj != null, "FightProbe instantiate failed")
	var ok: bool = bool(probe_obj.call(&"create", na, nb, nk, 3, true, {}, false))
	assert_true(ok, "FightProbe.create failed")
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


func test_bug_0003_main_loadout_copy_foe_art_updates_cd_charges_fired_and_continues_slots() -> void:
	if not _require_probe():
		return
	var foe_build := M._dummy({}, [
		{"name": "foe_bolt", "c": 1.5, "cost": 0.01, "cd": 2.0, "element": "fire", "dtype": "elem"},
	])

	# (a1) Main-loadout copy_foe_art during shape() (EV_STEP_UNLOCKED): arts_ptr moves &p.arts -> &live_arts
	# without a loadout swap. Slot 0 must still advance step, decrement charges, go on cooldown, increment fired,
	# and slot 1 must still fire in the same act() call.
	var step_art := {
		"name": "main_step", "c": 1.0, "cost": 0.01, "cd": 2.0, "charges": 2,
		"steps": [
			{"unlock": [], "c_mult": 1.5},
			{"unlock": [], "c_mult": 2.0},
		],
	}
	var a_shape := M._dummy({
		"max_art_slots": 4,
		"effects": [
			{"id": "copy_on_step", "on": "step_unlocked", "limit": {"per_fight": 1},
				"do": [{"copy_foe_art": {"dmg_mult": 1.0}}]},
		],
	}, [
		step_art,
		{"name": "main_follow", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p := _probe(a_shape, foe_build)
	p.set_t(1000)
	p.set_art_ready(SB, 0, 1000)
	p.set_basic_ready(SB, 99999)
	p.act(SB)

	p.set_t(5000)
	p.set_art_ready(SA, 0, 5000)
	p.set_art_ready(SA, 1, 5000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)

	assert_false(bool(p.get_side_field(SA, "using_alt_loadout")), "SA remains on main loadout")
	var ids: PackedStringArray = p.get_side_field(SA, "art_ids")
	assert_eq(ids.size(), 3, "copy_foe_art appended foe_bolt onto main loadout live_arts")
	assert_eq(ids[2], "foe_bolt")
	var fired: PackedInt32Array = p.get_side_field(SA, "fired")
	var charges: PackedInt32Array = p.get_side_field(SA, "charges")
	var ready: PackedInt64Array = p.get_side_field(SA, "ready")
	var step: PackedInt32Array = p.get_side_field(SA, "step")
	assert_eq(fired[0], 1, "main-loadout copy_foe_art in shape() still increments slot 0 fired")
	assert_eq(charges[0], 1, "main-loadout copy_foe_art in shape() still decrements slot 0 charges")
	assert_true(ready[0] > 5000, "main-loadout copy_foe_art in shape() still puts slot 0 on cooldown")
	assert_eq(step[0], 1, "main-loadout copy_foe_art in shape() still advances slot 0 step")
	assert_eq(fired[1], 1, "main-loadout copy_foe_art in shape() does not abort remaining slot 1")
	assert_true(ready[1] > 5000, "slot 1 went on cooldown after firing")
	assert_eq(fired[2], 0, "newly copied slot 2 starts cooling and does not fire immediately")

	# (a2) Main-loadout copy_foe_art during EV_ART_FIRED must not break remaining slot 1.
	var a_fired := M._dummy({
		"max_art_slots": 4,
		"effects": [
			{"id": "copy_on_fire", "on": "art_fired", "limit": {"per_fight": 1},
				"do": [{"copy_foe_art": {"dmg_mult": 1.0}}]},
		],
	}, [
		{"name": "main_0", "c": 1.0, "cost": 0.01, "cd": 2.0},
		{"name": "main_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p2 := _probe(a_fired, foe_build)
	p2.set_t(1000)
	p2.set_art_ready(SB, 0, 1000)
	p2.set_basic_ready(SB, 99999)
	p2.act(SB)

	p2.set_t(5000)
	p2.set_art_ready(SA, 0, 5000)
	p2.set_art_ready(SA, 1, 5000)
	p2.set_basic_ready(SA, 99999)
	p2.act(SA)
	var ids2: PackedStringArray = p2.get_side_field(SA, "art_ids")
	var fired2: PackedInt32Array = p2.get_side_field(SA, "fired")
	assert_eq(ids2.size(), 3, "copy_foe_art appended foe_bolt during EV_ART_FIRED")
	assert_eq(ids2[2], "foe_bolt")
	assert_eq(fired2[0], 1, "slot 0 fired")
	assert_eq(fired2[1], 1, "main-loadout copy_foe_art during EV_ART_FIRED does not skip slot 1")
	assert_eq(fired2[2], 0, "copied slot 2 not fired in same tick")


func test_bug_0003_double_swap_loadout_aba_caught() -> void:
	if not _require_probe():
		return
	# Double swap_loadout (main -> alt -> main) during shape() returns arts_ptr == &p.arts and
	# using_alt_loadout == false (ABA). Generation counter must still detect the swap so the freshly-swapped
	# loadout's charges/ready/fired are not clobbered and remaining slots are not fired.
	var step_art := {
		"name": "aba_step", "c": 1.0, "cost": 0.01, "cd": 2.0, "charges": 2,
		"steps": [
			{"unlock": [], "c_mult": 2.0},
		],
	}
	var alt_pair: Array = M._dummy({}, [
		{"name": "alt_0", "c": 1.0, "cost": 0.01, "cd": 2.0},
		{"name": "alt_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	]).arts
	var a_aba := M._dummy({
		"effects": [
			{"id": "aba_swap", "on": "step_unlocked", "limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}, {"swap_loadout": {}}]},
		],
		"alt_arts": alt_pair,
	}, [
		step_art,
		{"name": "main_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p := _probe(a_aba, M._dummy())
	p.set_t(5000)
	p.set_art_ready(SA, 0, 5000)
	p.set_art_ready(SA, 1, 5000)
	p.set_basic_ready(SA, 99999)
	p.act(SA)

	assert_false(bool(p.get_side_field(SA, "using_alt_loadout")), "double swap_loadout returned to main loadout (ABA)")
	var fired: PackedInt32Array = p.get_side_field(SA, "fired")
	var charges: PackedInt32Array = p.get_side_field(SA, "charges")
	var ready: PackedInt64Array = p.get_side_field(SA, "ready")
	assert_eq(fired[0], 0, "ABA swap caught: freshly swapped slot 0 fired not clobbered")
	assert_eq(fired[1], 0, "ABA swap caught: slot loop broke before slot 1")
	assert_eq(charges[0], 2, "ABA swap caught: freshly swapped slot 0 charges preserved at 2")
	assert_true(ready[0] >= 6500, "ABA swap caught: slot 0 kept full post-swap cooldown instead of cooldown_min")


func test_bug_0003_pay_foe_cost_extra_live_arts_mutation_no_uaf() -> void:
	if not _require_probe():
		return
	var alt_step := {
		"name": "alt_step", "c": 1.0, "cost": 0.05, "cd": 2.0,
		"steps": [
			{"unlock": [], "c_mult": 2.0},
		],
		"movements": [
			{"n": 1, "do": [{"counter": {"id": "mov_cnt", "add": 1}}]},
		],
		"movement_counter": "mov_cnt",
	}
	var resolved_alt_0: Dictionary = M._dummy({}, [{"name": "alt_pad", "c": 1.0, "cost": 0.01, "cd": 2.0}]).arts[0]
	var resolved_alt_step: Dictionary = M._dummy({}, [alt_step]).arts[0]

	# (c1) SA is on live_arts (2-slot alt loadout), fires slot 1. pay() emits EV_FOE_COST_EXTRA ->
	# SB free_hit -> SA EV_WAS_HIT -> swap_loadout back to 1-slot main loadout (clearing live_arts and
	# shrinking slot count below slot_idx=1). base_art must remain valid (no UAF) and shape() must not OOB.
	var a_swap := M._dummy({
		"evade": 0.0,
		"counters": [{"id": "mov_cnt"}],
		"effects": [
			{"id": "enter_alt", "on": "fight_start", "do": [{"swap_loadout": {}}]},
			{"id": "swap_on_hit", "on": "was_hit", "limit": {"per_fight": 1}, "do": [{"swap_loadout": {}}]},
		],
		"alt_arts": [resolved_alt_0, resolved_alt_step],
	}, [{"name": "main_only", "c": 1.0, "cost": 0.01, "cd": 2.0}])
	var b_extra := M._dummy({
		"effects": [
			{"id": "extra_hit", "on": "foe_cost_extra", "limit": {"per_fight": 1},
				"do": [{"free_hit": {"c": 0.5, "dtype": "phys"}}]},
		],
	}, [{"name": "foe_bolt", "c": 1.5, "cost": 0.01, "cd": 2.0, "element": "fire", "dtype": "elem"}])
	var p1 := _probe(a_swap, b_extra)
	p1.set_t(1000)
	p1.fire_event(SA, "fight_start", {})
	assert_true(bool(p1.get_side_field(SA, "using_alt_loadout")), "SA entered 2-slot alt loadout (live_arts)")
	p1.add_stacks(SB, SA, "ice", 2.0, 20.0, false)
	p1.set_side_field(SB, "direct_dmg", 1000.0)

	p1.set_t(5000)
	p1.set_art_ready(SA, 0, 99999)
	p1.set_art_ready(SA, 1, 5000)
	p1.set_basic_ready(SA, 99999)
	p1.act(SA)
	assert_false(bool(p1.get_side_field(SA, "using_alt_loadout")), "EV_FOE_COST_EXTRA triggered swap_loadout during pay()")
	assert_near(p1.get_counter(SA, "mov_cnt"), 1.0, 1e-9, "movement executed cleanly from pre-pay base_art copy")
	var fired1: PackedInt32Array = p1.get_side_field(SA, "fired")
	assert_eq(fired1.size(), 1, "swapped back to 1-slot main loadout")
	assert_eq(fired1[0], 0, "new main loadout slot 0 untouched after swap during pay()")

	# (c2) SA is on live_arts (alt loadout), pay() -> EV_FOE_COST_EXTRA -> SB free_hit -> SA EV_WAS_HIT ->
	# copy_foe_art (reallocating live_arts). base_art must remain valid with zero UAF.
	var a_copy := M._dummy({
		"evade": 0.0,
		"max_art_slots": 4,
		"counters": [{"id": "mov_cnt"}],
		"effects": [
			{"id": "enter_alt", "on": "fight_start", "do": [{"swap_loadout": {}}]},
			{"id": "copy_on_hit", "on": "was_hit", "limit": {"per_fight": 1},
				"do": [{"copy_foe_art": {"dmg_mult": 1.0}}]},
		],
		"alt_arts": [resolved_alt_step],
	}, [{"name": "main_only", "c": 1.0, "cost": 0.01, "cd": 2.0}])
	var p2 := _probe(a_copy, b_extra)
	p2.set_t(1000)
	p2.set_side_last_art(SB, 0)
	p2.fire_event(SA, "fight_start", {})
	assert_true(bool(p2.get_side_field(SA, "using_alt_loadout")), "SA entered alt loadout (live_arts)")
	p2.add_stacks(SB, SA, "ice", 2.0, 20.0, false)
	p2.set_side_field(SB, "direct_dmg", 1000.0)

	p2.set_t(5000)
	p2.set_art_ready(SA, 0, 5000)
	p2.set_basic_ready(SA, 99999)
	p2.act(SA)
	var ids2: PackedStringArray = p2.get_side_field(SA, "art_ids")
	assert_eq(ids2.size(), 2, "EV_FOE_COST_EXTRA -> copy_foe_art reallocated live_arts during pay()")
	assert_eq(ids2[1], "foe_bolt")
	assert_near(p2.get_counter(SA, "mov_cnt"), 1.0, 1e-9, "movement executed cleanly after live_arts reallocation in pay()")
	var fired2: PackedInt32Array = p2.get_side_field(SA, "fired")
	assert_eq(fired2[0], 1, "slot 0 fired count incremented after copy_foe_art during pay()")


func test_bug_0003_post_step_swap_loadout_preserves_reset_last_art() -> void:
	if not _require_probe():
		return
	var alt_pair: Array = M._dummy({}, [
		{"name": "alt_0", "c": 1.0, "cost": 0.01, "cd": 2.0},
		{"name": "alt_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	]).arts

	# 1) Main-loadout art whose heal post-step fires EV_HEAL_RESTORED -> swap_loadout must not
	#    overwrite s.last_art (reset to -1 by swap_loadout) with the old loadout slot index.
	var a_heal := M._dummy({
		"effects": [
			{"id": "swap_on_heal", "on": "heal_restored", "limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}]},
		],
		"alt_arts": alt_pair,
	}, [
		{"name": "heal_swap_art", "c": 0.0, "cost": 0.01, "cd": 2.0, "heal": 0.5},
		{"name": "main_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p1 := _probe(a_heal, M._dummy())
	p1.set_hp(SA, p1.get_hp_max(SA) * 0.5)
	p1.set_t(5000)
	p1.set_art_ready(SA, 0, 5000)
	p1.set_art_ready(SA, 1, 5000)
	p1.set_basic_ready(SA, 99999)
	p1.act(SA)
	assert_true(bool(p1.get_side_field(SA, "using_alt_loadout")),
			"BUG-0003: heal_restored triggered swap_loadout during art post-step")
	assert_eq(int(p1.get_side_field(SA, "last_art")), -1,
			"BUG-0003: last_art stays -1 after heal post-step swap_loadout")
	var fired1: PackedInt32Array = p1.get_side_field(SA, "fired")
	assert_eq(fired1.size(), 2)
	assert_eq(fired1[0], 0, "new alt loadout slot 0 not fired")
	assert_eq(fired1[1], 0, "new alt loadout slot 1 not fired in same pulse")

	# 2) Main-loadout art whose add_stacks (buff) post-step fires EV_BUFF_GAINED -> swap_loadout
	#    must likewise keep s.last_art == -1.
	var a_buff := M._dummy({
		"effects": [
			{"id": "swap_on_buff", "on": "buff_gained", "limit": {"per_fight": 1},
				"do": [{"swap_loadout": {}}]},
		],
		"alt_arts": alt_pair,
	}, [
		{"name": "buff_swap_art", "c": 0.0, "cost": 0.01, "cd": 2.0, "element": "fire", "buff": [1.0, 10.0]},
		{"name": "main_1", "c": 1.0, "cost": 0.01, "cd": 2.0},
	])
	var p2 := _probe(a_buff, M._dummy())
	p2.set_t(5000)
	p2.set_art_ready(SA, 0, 5000)
	p2.set_art_ready(SA, 1, 5000)
	p2.set_basic_ready(SA, 99999)
	p2.act(SA)
	assert_true(bool(p2.get_side_field(SA, "using_alt_loadout")),
			"BUG-0003: buff_gained triggered swap_loadout during art post-step")
	assert_eq(int(p2.get_side_field(SA, "last_art")), -1,
			"BUG-0003: last_art stays -1 after add_stacks post-step swap_loadout")
	var fired2_alt: PackedInt32Array = p2.get_side_field(SA, "fired")
	assert_eq(fired2_alt.size(), 2)
	assert_eq(fired2_alt[0], 0, "new alt loadout slot 0 not fired")
	assert_eq(fired2_alt[1], 0, "new alt loadout slot 1 not fired in same pulse")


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


func test_concurrent_compile_build_file_shared_frozen_diagram_safe() -> void:
	var gd: GameData = game_data()
	if not gd.is_frozen():
		gd = GameData.load_from(GameData.DEFAULT_DIR)
		gd.freeze()
	var core: Object = FightBackend.get_core()
	assert_true(core != null, "FightCore must be available")
	if core == null:
		return
	var kc := CombatConstants.from_game_data(gd)
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, kc)
	var nlib: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd)
	var diags: Array = Array(gd.file("crafting_diagrams").get("diagrams", []))
	assert_false(diags.is_empty(), "crafting_diagrams.json must contain diagrams")
	if diags.is_empty():
		return
	var base_bf := {
		"name": "thread_safe_diag", "realm": 0, "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
		"n_body": 1.0, "n_qi": 1.0, "arts": [], "items": [], "modifiers": [],
		"purity": 1.0, "effects": [], "counters": [], "states": [], "unmodelled": [],
		"wards": [], "reserved": 0.0,
	}
	var err_box: Array = []
	var err_mtx := Mutex.new()
	var threads: Array[Thread] = []
	for ti in range(4):
		var t := Thread.new()
		t.start(func() -> void:
			for it in range(500):
				var bf: Dictionary = base_bf.duplicate(false)
				bf["diagram"] = {
					"record": diags[(it + ti * 7) % diags.size()],
					"placement": [], "level": 1, "slots": 7,
					"s": 1.0, "share": 1.0, "laid": true, "eff": 0.0,
				}
				var np: RefCounted = core.call(&"compile_build_file", nk, nlib, bf)
				if np == null or str(np.call(&"get_error")) != "":
					err_mtx.lock()
					err_box.append("t=%d it=%d err=%s" % [ti, it, str(np.call(&"get_error")) if np != null else "null"])
					err_mtx.unlock()
					return
		)
		threads.append(t)
	for t in threads:
		t.wait_to_finish()
	assert_true(err_box.is_empty(), "; ".join(err_box))
