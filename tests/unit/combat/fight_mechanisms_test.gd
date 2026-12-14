extends DaoTestSuite
## Mechanism tests of the fight engine via FightProbeAdapter, slice 1 (ADR-0001 / ADR-0015: the sim's mechanism tests
## become GdUnit tests with the same names and numbers). Ported from tools/design/combat_sim/test_engine.py: slice 1
## t_split (R23), t_charges, t_hp_cost, t_ward_bill (AC-CD-84); slice 2 t_pieces (AC-CD-82), t_bypass (AC-CD-80),
## t_extra_wards (CD&H rules 5-8), t_convert. The others land with their slices. Fighters are built like the sim's
## dummy(): the sim's Build defaults (tests/parity/sim_defaults.json, written by parity_export.py), no crit, no arts.

const DEFAULTS_PATH := "res://tests/parity/sim_defaults.json"
const SIDE_A := FightProbeAdapter.SIDE_A
const SIDE_B := FightProbeAdapter.SIDE_B


static func _defaults() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
	return parsed if parsed is Dictionary else {}


## The sim's dummy(**kw): defaults, crit 0, no arts, then [param fields]; [param arts] are merged over the art
## defaults.
static func _dummy(fields: Dictionary = {}, arts: Array = []) -> Dictionary:
	var d: Dictionary = _defaults()
	var build: Dictionary = (d.build as Dictionary).duplicate(true)
	build.crit = 0.0
	build.merge(fields, true)
	var list: Array = []
	for a in arts:
		var art: Dictionary = (d.art as Dictionary).duplicate(true)
		art.merge(a, true)
		list.append(art)
	build.arts = list
	return build


func _probe(a: Dictionary, b: Dictionary, log_on: bool = false, fight_seed: int = 3,
		order: int = Fight.Order.FIXED) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(TestFixtures.game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var p: FightProbeAdapter = FightProbeAdapter.create(pa, pb, k, fight_seed, order, {}, log_on)
	assert_true(p != null, "FightProbeAdapter.create returned null (debug fight_core DLL missing?)")
	return p


func test_split_art_lands_three_sub_hits() -> void:
	# test_engine.py t_split (R23): an art with split [0.4, 0.4, 0.4] lands three sub-hits.
	var p := _probe(_dummy({}, [{"name": "rain", "c": 1.2, "cost": 0.05, "cd": 2.0, "split": [0.4, 0.4, 0.4]}]),
			_dummy(), true)
	p.set_t(p.get_art_ready(SIDE_A, 0))
	p.act(SIDE_A)
	var art_hits := 0
	for row in p.log_rows():
		if row.kind == FightLogRow.Kind.HIT and row.side == "A" and row.art_id == &"rain":
			art_hits += 1
	assert_eq(art_hits, 3, "R23 split hit: 3 sub-hits")


func test_charges_refire_after_cooldown_min_then_wait_the_full_cooldown() -> void:
	# test_engine.py t_charges: two charges; the second firing comes after cooldown_min (500 ms), then the full 4 s.
	var p := _probe(_dummy({}, [{"name": "twin", "c": 1.0, "cost": 0.02, "cd": 4.0, "charges": 2}]), _dummy())
	p.set_t(p.get_art_ready(SIDE_A, 0))
	p.act(SIDE_A)
	var second: int = p.get_art_ready(SIDE_A, 0) - p.get_t()
	p.set_t(p.get_art_ready(SIDE_A, 0))
	p.act(SIDE_A)
	assert_eq(second, 500, "second firing after cooldown_min")
	assert_eq(p.get_art_ready(SIDE_A, 0) - p.get_t(), 4000, "then the full cooldown")
	assert_eq(p.get_art_fired(SIDE_A, 0), 2, "fired twice")


func test_art_paid_in_health_costs_its_share_of_health_max() -> void:
	# test_engine.py t_hp_cost: hp_cost 0.1 takes 10 % of health_max on firing.
	var p := _probe(_dummy({}, [{"name": "blood", "c": 1.0, "cost": 0.04, "cd": 3.0, "hp_cost": 0.1}]), _dummy())
	p.set_t(p.get_art_ready(SIDE_A, 0))
	var hp0: float = p.get_hp(SIDE_A)
	p.act(SIDE_A)
	assert_near(hp0 - p.get_hp(SIDE_A), 0.1 * p.get_hp_max(SIDE_A), 1e-6, "art paid in health: 10 % of health_max")


func test_ward_bill_pct_30_raises_the_bill_by_a_third() -> void:
	# test_engine.py t_ward_bill (AC-CD-84): the attacker's ward_bill_pct 30 makes the defender's bill x1.3.
	var p1 := _probe(_dummy({"ward_bill_pct": 30}), _dummy())
	var q0: float = p1.get_qi(SIDE_B)
	p1.defend(SIDE_A, SIDE_B, 100.0, "phys")
	var bill: float = q0 - p1.get_qi(SIDE_B)
	var p2 := _probe(_dummy(), _dummy())
	var q1: float = p2.get_qi(SIDE_B)
	p2.defend(SIDE_A, SIDE_B, 100.0, "phys")
	assert_near(bill / (q1 - p2.get_qi(SIDE_B)), 1.3, 1e-6, "AC-CD-84 ward_bill_pct 30 -> bill x1.3")


func test_log_off_builds_no_rows() -> void:
	# ADR-0001: a FightLogRow is built only when the log is on.
	var r: FightResult = _probe(_dummy({}, [{"name": "jab", "c": 1.0}]), _dummy()).run()
	assert_eq(r.log_rows.size(), 0, "no rows with the log off")


func test_loader_refuses_an_unported_or_unknown_field_by_name() -> void:
	var k := CombatConstants.from_game_data(game_data())
	var cases := [
		[_dummy({"effects": [{"id": "x", "on": "crit", "do": [{"teleport_foe": {}}]}]}), "teleport_foe"],
		[_dummy({"effects": [{"id": "x", "on": "teleported", "do": []}]}), "teleported"],
		[_dummy({"effects": [{"id": "x", "on": "always", "do": [{"mod": {"luck": 5}}]}]}), "luck"],
		[_dummy({"effects": [{"id": "x", "on": "crit", "if": [{"read": "own.mood"}], "do": []}]}), "own.mood"],
		[_dummy({"effects": [{"id": "x", "on": "crit", "do": [{"state": {"set": "nowhere"}}]}]}), "nowhere"],
		[_dummy({"states": [{"id": "stance", "mods": {"luck": 3}}]}), "luck"],
		[_dummy({"teleport": 1.0}), "teleport"],
		[_dummy({}, [{"name": "guarded", "guards": [{"read": "own.hp"}]}]), "guards"],
		[_dummy({}, [{"name": "seal", "statuses": [{"id": "no_such_status"}]}]), "no_such_status"],
		[_dummy({}, [{"name": "dream", "pool": "dream_pool"}]), "pool"],
		[_dummy({}, [{"name": "deep-soul", "soul_part": 0.5}]), "Soul part"],
	]
	for c in cases:
		var loader := FighterProfileLoader.new(k)
		var p: FighterProfile = loader.from_sim_build(c[0], "case")
		assert_true(p == null, "%s is refused" % c[1])
		assert_true("; ".join(loader.errors).contains(c[1]), "the error names %s: %s" % [c[1], "; ".join(loader.errors)])


func test_loader_refuses_a_record_missing_a_field() -> void:
	var d := _dummy()
	d.erase("ward_pts")
	var loader := FighterProfileLoader.new(CombatConstants.from_game_data(game_data()))
	assert_true(loader.from_sim_build(d, "case") == null, "refused")
	assert_true("; ".join(loader.errors).contains("ward_pts"), "names ward_pts")


# --- slice 2: the defence path and wards ---------------------------------------------------------------------------

func test_shield_piece_soaks_one_piece_and_the_rest_moves_on() -> void:
	# test_engine.py t_pieces (AC-CD-82): a 300 bar in 3 pieces meets a 250 hit; one piece soaks 100, 150 moves on.
	var k := CombatConstants.from_game_data(game_data())
	var size: float = 300.0 / (26.0 * k.u[0] * 1.053)
	var p := _probe(_dummy(), _dummy({"ward_pts": 0.0, "block": 0.0,
			"shields": [{"size": size, "body": false, "standing": true, "stops": {}, "pieces": 3, "floor": 0.0}]}))
	p.set_shield_left(SIDE_B, 0, 300.0)
	var hp0: float = p.get_hp(SIDE_B)
	p.defend(SIDE_A, SIDE_B, 250.0, "phys")
	assert_near(hp0 - p.get_hp(SIDE_B), 150.0, 1e-6, "AC-CD-82 one piece soaks 100, 150 moves on")


func test_bypass_is_capped_at_half() -> void:
	# test_engine.py t_bypass (AC-CD-80): bypass 0.6 is capped at 0.5, so half of a 100 hit passes a large shield.
	var p := _probe(_dummy({}, [{"name": "b", "bypass": 0.6}]), _dummy({"ward_pts": 0.0, "block": 0.0,
			"shields": [{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}]}))
	var hp0: float = p.get_hp(SIDE_B)
	p.defend(SIDE_A, SIDE_B, 100.0, "phys", 0)
	assert_near(hp0 - p.get_hp(SIDE_B), 50.0, 1e-6, "AC-CD-80 bypass capped at 50 %")


func test_converted_part_meets_its_own_resistance() -> void:
	# test_engine.py t_convert: 40 % of a Physical hit becomes Fire and meets Fire resistance 100 (halved).
	var a_build := _dummy({}, [{"name": "spark", "c": 2.0, "convert": {"to": "fire", "share": 0.4}}])
	var p := _probe(a_build, _dummy({"ward_pts": 0.0, "block": 0.0, "resist": {"fire": 100.0}}))
	var hp0: float = p.get_hp(SIDE_B)
	p.hit(SIDE_A, SIDE_B, 2.0, "phys", 0, "art")
	var d: float = CombatConstants.from_game_data(game_data()).u[0] * 2.0 * float(a_build["M"])
	assert_near(hp0 - p.get_hp(SIDE_B), d * 0.6 + d * 0.4 / 2.0, 1e-6, "60 % Physical full, 40 % Fire at /2")


func test_per_hit_ward_pays_once_per_hit_and_meets_only_its_types() -> void:
	# test_engine.py t_extra_wards, per-hit part (CD&H rule 6).
	var p := _probe(_dummy(), _dummy({"ward_pts": 0.0,
			"wards": [{"id": "veil", "model": "per_hit", "payload": {"fire": 200.0}, "cost": 0.02}]}))
	var q0: float = p.get_qi(SIDE_B)
	var met: Dictionary = p.extra_wards(SIDE_B, "fire", 1)
	assert_true(int(met["count"]) == 1 and absf(q0 - p.get_qi(SIDE_B) - 0.02 * p.get_qi_max(SIDE_B)) < 1e-9,
			"meets a Fire hit and pays its fee")
	var q1: float = p.get_qi(SIDE_B)
	assert_true(int(p.extra_wards(SIDE_B, "fire", 1)["count"]) == 1 and p.get_qi(SIDE_B) == q1,
			"a second part of the same hit pays no second fee")
	assert_eq(int(p.extra_wards(SIDE_B, "phys", 1)["count"]), 0, "meets no Physical part")
	var q2: float = p.get_qi(SIDE_B)
	assert_true(int(p.extra_wards(SIDE_B, "fire", 2)["count"]) == 1
			and absf(q2 - p.get_qi(SIDE_B) - 0.02 * p.get_qi_max(SIDE_B)) < 1e-9,
			"the next hit or tick pays one fee and is met")


func test_cast_ward_is_up_for_its_window_then_down() -> void:
	# test_engine.py t_extra_wards, cast part (CD&H rule 7).
	var p := _probe(_dummy(), _dummy({"wards": [{"id": "shell", "model": "cast", "payload": {"phys": 70.0}, "cost": 0.03,
			"cooldown": 5.0, "up": 2.0}]}))
	assert_eq(int(p.extra_wards(SIDE_B, "phys", 1)["count"]), 0, "down before it is cast")
	p.cast_wards(SIDE_B)
	var up: int = int(p.extra_wards(SIDE_B, "phys", 2)["count"])
	p.set_t(p.get_t() + 2500)
	p.cast_wards(SIDE_B)
	assert_eq(up, 1, "up for its window")
	assert_eq(int(p.extra_wards(SIDE_B, "phys", 3)["count"]), 0, "then down until its cooldown")


func test_cast_shield_bar_lasts_its_window() -> void:
	# test_engine.py t_extra_wards, cast shield part.
	var p := _probe(_dummy(), _dummy({"wards": [{"id": "gold", "model": "cast", "payload": {}, "shield": 0.1,
			"cost": 0.02, "cooldown": 4.0, "up": 3.0}]}))
	var n0: int = p.get_shield_count(SIDE_B)
	p.cast_wards(SIDE_B)
	var n1: int = p.get_shield_count(SIDE_B)
	assert_true(n1 == n0 + 1 and absf(p.get_shield_left(SIDE_B, n1 - 1) - 0.1 * p.get_qi_base(SIDE_B)) < 1e-9,
			"casting adds a bar of 0.1 x qi_base")
	p.set_t(p.get_t() + 3500)
	p.cast_wards(SIDE_B)
	assert_eq(p.get_shield_count(SIDE_B), n0, "the bar is gone when the window ends")


func test_reserved_ward_holds_with_no_linh_luc() -> void:
	# test_engine.py t_extra_wards, reserved part (CD&H rule 8).
	var p := _probe(_dummy(), _dummy({"wards": [{"id": "lake", "model": "reserved", "payload": {"all": 50.0}}]}))
	p.set_qi(SIDE_B, 0.0)
	assert_eq(int(p.extra_wards(SIDE_B, "phys", 1)["count"]), 1, "up even with no linh lực left")


func test_evade_and_crit_chances_stop_at_their_caps() -> void:
	# Combat Formulas I: evade within 0 and evade_cap (0.4), crit within crit_cap (1.0); accuracy lowers evade.
	var k := CombatConstants.from_game_data(game_data())
	var p := _probe(_dummy({"crit": 1.5, "acc": 0.1}), _dummy({"evade": 0.9}))
	assert_near(p.evade_chance(SIDE_A, SIDE_B), k.evade_cap, 1e-12, "evade 0.9 - acc 0.1 caps at evade_cap")
	assert_near(p.crit_chance(SIDE_A, SIDE_B), k.crit_cap, 1e-12, "crit 1.5 caps at crit_cap")
	var g := _probe(_dummy({"acc": 0.5}), _dummy({"evade": 0.2}))
	assert_near(g.evade_chance(SIDE_A, SIDE_B), 0.0, 1e-12, "accuracy above evade floors at 0")
	var w := _probe(_dummy(), _dummy({"evade": 0.1, "wards": [{"id": "fog", "model": "reserved", "payload": {}, "evade": 8.0}]}))
	assert_near(w.evade_chance(SIDE_A, SIDE_B), 0.18, 1e-12, "a reserved evade ward adds its points")


# --- slice 3: element stacks, statuses, curses, soul ----------------------------------------------------------------

static func _spec(fields: Dictionary) -> StatusSpec:
	var spec := StatusSpec.new()
	spec.id = str(fields.id)
	spec.stacks = int(fields.get("stacks", 1))
	spec.chance = float(fields.get("chance", 1.0))
	for key in fields:
		if not (str(key) in ["id", "stacks", "chance"]):
			spec.extra[str(key)] = fields[key]
	return spec


func test_slowed_time_five_stacks_slow_by_thirty_percent() -> void:
	# test_engine.py t_slowed_time (AC-EF-72): six applications cap at 5 stacks, x1.30.
	var p := _probe(_dummy(), _dummy())
	for i in 6:
		p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "slowed_time"}))
	assert_near(p.slow(SIDE_B), 1.30, 1e-9, "Slowed Time 5 stacks -> x1.30")
	assert_eq(int(p.get_status_stacks(SIDE_B, "slowed_time")), 5, "capped at 5 stacks")


func test_curse_durations_clamp_to_one_to_five_pulses() -> void:
	# test_engine.py t_curse_clamp (AC-EF-77).
	var p := _probe(_dummy(), _dummy())
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "sundered", "dur": 6}))
	assert_eq(p.get_status_until(SIDE_B, "sundered"), 5000, "a 6-pulse curse lasts 5")
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "exposed", "dur": 0.4}))
	assert_eq(p.get_status_until(SIDE_B, "exposed"), 1000, "a 0.4-pulse curse lasts 1")


func test_a_fourth_curse_finds_no_slot() -> void:
	# test_engine.py t_curse_slots: 3 curse slots.
	var p := _probe(_dummy(), _dummy())
	for sid in ["sundered", "exposed", "withering", "heavy_breath"]:
		p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": sid}))
	assert_false(p.has_status(SIDE_B, "heavy_breath"), "the fourth curse is refused")
	assert_eq(p.get_status_count(SIDE_B), 3, "three curses held")


func test_a_one_pulse_batch_lasts_the_minimum_two() -> void:
	# test_engine.py t_granted_min_batch (AC-EF-78).
	var p := _probe(_dummy(), _dummy())
	p.add_stacks(SIDE_A, SIDE_B, "fire", 3.0, 1.0, false)
	assert_eq(int(p.get_debuff_batch(SIDE_B, 0)["until"]), 2000, "a 1-pulse batch lasts 2")


func test_crossing_the_line_turns_a_heal_into_damage() -> void:
	# test_engine.py t_crossing (AC-CD-83): Withering halves a 40 heal, and Crossing the Line lands it as 20 damage.
	var p := _probe(_dummy(), _dummy())
	p.set_hp(SIDE_B, p.get_hp_max(SIDE_B) - 100.0)
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "withering", "crossing": true}))
	var hp0: float = p.get_hp(SIDE_B)
	p.heal(SIDE_B, 40.0)
	assert_near(hp0 - p.get_hp(SIDE_B), 20.0, 1e-6, "40 heal -> 20 damage")


func test_added_soul_part_meets_soul_resistance_only() -> void:
	# test_engine.py t_soul_part (AC-CB-90): 30 % of the hit meets soul resistance 50 (/1.5) and nothing else.
	var a_build := _dummy({}, [{"name": "s", "c": 2.0, "soul_part": 0.3}])
	var p := _probe(a_build, _dummy({"ward_pts": 0.0, "block": 0.0, "soul_res": 50.0}))
	var hp0: float = p.get_hp(SIDE_B)
	p.hit(SIDE_A, SIDE_B, 2.0, "phys", 0, "art")
	var d: float = CombatConstants.from_game_data(game_data()).u[0] * 2.0 * float(a_build["M"])
	assert_near(hp0 - p.get_hp(SIDE_B), d * 0.7 + d * 0.3 / 1.5, 1e-6, "added Soul part meets soul resistance only")


func test_stagnation_hundred_stacks_halve_regeneration() -> void:
	# test_engine.py t_stagnation.
	var p := _probe(_dummy(), _dummy())
	p.set_qi(SIDE_B, 0.0)
	p.pulse(SIDE_B)
	var r0: float = p.get_qi(SIDE_B)
	var g := _probe(_dummy(), _dummy())
	for i in 100:
		g.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "stagnation"}))
	g.set_qi(SIDE_B, 0.0)
	g.pulse(SIDE_B)
	assert_near(g.get_qi(SIDE_B) / r0, 0.5, 1e-6, "Stagnation 100 stacks halves regeneration")


func test_stack_effect_scales_only_its_element_and_kind() -> void:
	# test_engine.py t_stack_effect (modifiers.md stack_effect_pct, Effects rule 9a).
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var plain: FighterProfile = loader.from_sim_build(_dummy(), "plain")
	var fire_db: FighterProfile = loader.from_sim_build(_dummy({"stack_eff": {"fire|debuff": 100.0}}), "fire")
	var base: float = StackMath.stack_power(k, plain, "fire", "debuff")
	assert_near(StackMath.stack_power(k, fire_db, "fire", "debuff"), 2.0 * base, 1e-9, "100 [fire, debuff] doubles Fire debuff stacks")
	assert_near(StackMath.stack_power(k, fire_db, "fire", "buff"), base, 1e-9, "leaves Fire buffs alone")
	assert_near(StackMath.stack_power(k, fire_db, "water", "debuff"), base, 1e-9, "leaves other elements alone")
	var mixed: FighterProfile = loader.from_sim_build(_dummy({"stack_eff": {"*|*": 50.0, "fire|*": 10.0}}), "mixed")
	assert_near(StackMath.stack_power(k, mixed, "fire", "buff"), 1.6 * base, 1e-9, "unscoped and element-only lines add up (+60 %)")


func test_stack_duration_lengthens_only_its_element_and_kind() -> void:
	# test_engine.py t_stack_duration (modifiers.md stack_duration_pct).
	var p := _probe(_dummy({"stack_dur": {"fire|debuff": 50.0}}), _dummy())
	p.add_stacks(SIDE_A, SIDE_B, "fire", 2.0, 6.0, false)
	p.add_stacks(SIDE_A, SIDE_A, "fire", 2.0, 6.0, true)
	assert_eq(int(p.get_debuff_batch(SIDE_B, p.get_debuff_count(SIDE_B) - 1)["until"]) - p.get_t(), 9000,
			"a 6 s Burn batch lasts 9 s")
	assert_eq(int(p.get_buff_batch(SIDE_A, p.get_buff_count(SIDE_A) - 1)["until"]) - p.get_t(), 6000,
			"a Fire buff batch keeps 6 s")


# --- slice 4a: the Effect interpreter ------------------------------------------------------------------------------

func test_every_library_effect_compiles() -> void:
	# ADR-0001 decision 3: assets/data/combat_effects.json is read by both engines. From slice 4b every library
	# Effect compiles (4a compiled 44 and refused 10 by name as later).
	var k := CombatConstants.from_game_data(game_data())
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/combat_effects.json")).effects
	var ok := 0
	var later: Array = []
	var other: Array = []
	for name in lib:
		var c := EffectCompiler.new(k)
		var counters := {}
		for cdef in lib[name].get("counters", []):
			counters[str(cdef.id)] = cdef
		for rec in lib[name].get("records", []):
			var r: Dictionary = (rec as Dictionary).duplicate(true)
			r.erase("fixed")   # a library marker for closings (the build compilers drop it), not an Effect field
			c.compile(r, name, counters)
		if c.errors.is_empty():
			ok += 1
		elif "; ".join(c.errors).contains("not ported yet"):
			later.append(name)
		else:
			other.append("%s: %s" % [name, "; ".join(c.errors)])
	assert_eq(other, [], "no library Effect fails for any reason but a later slice")
	assert_eq(ok, lib.size(), "every library Effect compiles (54 item Effects from slice 4b, the Đạo Đồ's 55 since 2026-11-20)")
	var depth := 0   # world-depth Effects (source "world-depth:<key>" or "authored", ADR-0009) grow with each Stage 6 pass
	var the_way := 0 # M3 The Way Effects (source "The Way", design/gdd/dao.md)
	for name in lib:
		var src: String = str(lib[name].get("source", ""))
		if src.begins_with("world-depth:") or src == "authored":
			depth += 1
		elif src == "The Way":
			the_way += 1
	assert_true(the_way >= 1714, "The Way shipped at least 1714 Effects (got %d)" % the_way)
	assert_eq(lib.size() - depth - the_way, 200, "54 item Effects, 15 Sprint 2A ward/reserve Effects, 39 Sprint 2C Effects, 16 Sprint 3 D5/D8 Effects, 70 Đạo Đồ Effects, and 6 authored signature Effects, besides world-depth and The Way ones")
	assert_eq(later.size(), 0, "none waits for a later slice: %s" % str(later))


func test_sealed_meridian_locks_the_sealed_fighters_own_layer() -> void:
	# Status Catalogue (effects.md): Sealed Meridian, a layer lock on the sealed fighter: one named layer counts as 1.0.
	# Fixed 2026-11-14 in both engines (it read the attacker's foe and cancelled out). A has layers and no mods.
	var k := CombatConstants.from_game_data(game_data())
	var b_build := _dummy()
	var p := _probe(_dummy({"layers": [90, 70, 50, 30, 20], "M": 4.2}), b_build)
	var before: float = p.layers_m(SIDE_A)
	p.apply_status_spec(SIDE_B, SIDE_A, _spec({"id": "sealed_meridian", "layer": 1}))
	var after: float = p.layers_m(SIDE_A)
	assert_near(before, 4.2, 1e-12, "no seal: the fighter's M")
	assert_near(after, 4.2 / (1.0 + minf(70.0, k.layer_caps[1]) / 100.0), 1e-9, "L2 sealed: its 70 points count as nothing")
	assert_near(p.layers_m(SIDE_B), float(b_build["M"]), 1e-12, "the sealer's own M is untouched")


# --- slice 5: multi-step arts and empowers -------------------------------------------------------------------------

func test_multistep_art_walks_its_forms_and_returns_to_the_first() -> void:
	# test_engine.py t_multistep: step 2 needs 3 Fire debuff stacks on the foe and consumes them (x2); step 3 needs a
	# red-sun art fired within 2 s (x4); then back to the first form.
	var art := {"name": "three-forms", "c": 1.0, "cost": 0.02, "cd": 2.0, "element": "fire", "tags": ["palm"],
		"group": "red-sun", "steps": [
			{"unlock": [{"read": "foe.debuff.fire", "op": ">=", "value": 3}],
			 "pay": [{"consume": {"el": "fire", "side": "foe", "n": 3}}], "c_mult": 2.0},
			{"unlock": [{"read": "own.fired_within.2.group.red-sun", "op": ">=", "value": 1}], "c_mult": 4.0}]}
	var a_build := _dummy({}, [art])
	var p := _probe(a_build, _dummy({"ward_pts": 0.0, "block": 0.0}))
	var unit: float = CombatConstants.from_game_data(game_data()).u[0] * float(a_build["M"])
	var dealt: Array = []
	for row in [[2000, 0], [4000, 3], [6000, 0], [8000, 0]]:
		p.set_t(row[0])
		if row[1] > 0:
			p.add_stacks(SIDE_A, SIDE_B, "fire", float(row[1]), 99.0, false)
		p.set_art_ready(SIDE_A, 0, row[0])
		p.set_basic_ready(SIDE_A, 1000000000)
		var hp0: float = p.get_hp(SIDE_B)
		p.act(SIDE_A)
		dealt.append(snappedf((hp0 - p.get_hp(SIDE_B)) / unit, 0.001))
	assert_eq(dealt, [1.0, 2.0, 4.0, 1.0], "forms 1 -> 2 (consumes 3) -> 3 (group fired) -> back to 1")
	assert_eq(p.count_debuffs(SIDE_B, "fire"), 0.0, "step 2 consumed the Fire stacks")


func test_empower_triples_the_strike_when_the_foe_is_dry() -> void:
	# test_engine.py t_empower: x3 when the foe's linh luc is at or below 10 %.
	var art := {"name": "dry-strike", "c": 1.0, "cost": 0.02, "cd": 2.0,
		"empower": [{"if": [{"read": "foe.qi_share", "op": "<=", "value": 0.1}], "c_mult": 3.0}]}
	var a_build := _dummy({}, [art])
	var p := _probe(a_build, _dummy({"ward_pts": 0.0, "block": 0.0}))
	var unit: float = CombatConstants.from_game_data(game_data()).u[0] * float(a_build["M"])
	var out: Array = []
	for share in [1.0, 0.05]:
		p.set_qi(SIDE_B, share * p.get_qi_max(SIDE_B))
		var now_t: int = 2000 * (out.size() + 1)
		p.set_t(now_t)
		p.set_art_ready(SIDE_A, 0, now_t)
		p.set_basic_ready(SIDE_A, 1000000000)
		var hp0: float = p.get_hp(SIDE_B)
		p.act(SIDE_A)
		out.append(snappedf((hp0 - p.get_hp(SIDE_B)) / unit, 0.001))
	assert_eq(out, [1.0, 3.0], "x3 when the foe's linh luc is dry")


func test_step_field_neither_engine_runs_is_refused() -> void:
	# A key the sim's override() ignores is refused by name. A step's hp_cost runs since 2026-11-14 (step_health);
	# an empower's does not, and a step's cooldown never did.
	var loader := FighterProfileLoader.new(CombatConstants.from_game_data(game_data()))
	var d := _dummy({}, [{"name": "pricey", "c": 1.0, "steps": [{"unlock": [], "c_mult": 2.0, "cooldown": 1.0}]}])
	assert_true(loader.from_sim_build(d, "case") == null, "refused")
	assert_true("; ".join(loader.errors).contains("cooldown"), "names cooldown")
	loader.errors = []
	var e := _dummy({}, [{"name": "pricey", "c": 1.0, "empower": [{"if": [], "c_mult": 2.0, "hp_cost": 0.05}]}])
	assert_true(loader.from_sim_build(e, "case") == null, "an empower's hp_cost is refused")
	assert_true("; ".join(loader.errors).contains("hp_cost"), "names hp_cost")
	loader.errors = []
	var ok := _dummy({}, [{"name": "pricey", "c": 1.0, "steps": [{"unlock": [], "c_mult": 2.0, "hp_cost": 0.05}]}])
	assert_true(loader.from_sim_build(ok, "case") != null, "a step's hp_cost loads: %s" % "; ".join(loader.errors))


func test_an_empowered_arts_hit_still_carries_its_technique() -> void:
	# regression (2026-11-26, Twin Plums; test_engine.py t_hit_carries_group): an empowered art's hits kept no group,
	# so a hit_landed filter on the technique missed them.
	var eff := {"id": "g", "on": "hit_landed", "filter": {"group": "snow-plum-sword"}, "do": [{"counter": {"id": "n", "add": 1}}]}
	var art := {"name": "cut", "c": 1.0, "cost": 0.02, "cd": 2.0, "group": "snow-plum-sword",
		"empower": [{"if": [{"read": "foe.qi_share", "op": "<=", "value": 1.0}], "c_mult": 2.0}]}
	var p := _probe(_dummy({"effects": [eff], "counters": [{"id": "n"}]}, [art]), _dummy({"ward_pts": 0.0, "block": 0.0}))
	p.set_t(p.get_art_ready(SIDE_A, 0))
	p.set_basic_ready(SIDE_A, 1000000000)
	p.act(SIDE_A)
	assert_eq(int(p.get_counter(SIDE_A, "n")), 1, "the empowered hit matched its technique")


func test_art_override_apply_all_fields_cycle_breaker_and_non_mutating_statuses() -> void:
	assert_eq(ArtOverride.FIELDS.size(), 14, "ArtOverride.FIELDS covers all 14 override keys")
	var base := ArtDef.new()
	base.id = &"red-palm"
	base.c = 1.0
	base.element = &"fire"
	base.extra_elements_s = ["metal"]
	base.dtype = &"phys"
	base.group = "red-sun"
	base.tags = [&"palm"]
	base.tags_s = ["palm"]
	var base_st := _spec({"id": "burn", "stacks": 1})
	base.statuses = [base_st]
	base.steps = [ArtOverride.StepDef.new()]
	base.empower = [ArtOverride.EmpowerDef.new()]

	var ov_st := _spec({"id": "sundered", "stacks": 1})
	var ov_statuses: Array[StatusSpec] = [ov_st]
	var added_st := _spec({"id": "exposed", "stacks": 1})
	var ov := ArtOverride.new()
	ov.keys = [
		"c_art",
		"statuses",
		"buff",
		"debuff",
		"split",
		"convert",
		"bypass",
		"c_heal",
		"qi_restore",
		"cleanse",
		"soul_part",
		"dtype",
		"tags",
	]
	ov.values = {
		"c_art": 2.0,
		"statuses": ov_statuses,
		"buff": [3.0, 6.0],
		"debuff": [2.0, null],
		"split": [0.4, 0.6],
		"convert": {"to": "fire", "share": 0.25},
		"bypass": 0.3,
		"c_heal": 1.25,
		"qi_restore": 0.15,
		"cleanse": 2,
		"soul_part": 0.2,
		"dtype": "fire",
		"tags": ["sword", "burst"],
	}
	ov.has_c_mult = true
	ov.c_mult = 1.5
	ov.add_statuses = [added_st]

	var applied: ArtDef = ov.apply(base)
	assert_true(applied.steps.is_empty(), "ADR-0001 cycle breaker clears steps on applied copy")
	assert_true(applied.empower.is_empty(), "ADR-0001 cycle breaker clears empower on applied copy")
	assert_eq(base.steps.size(), 1, "base art keeps its original steps")
	assert_eq(base.empower.size(), 1, "base art keeps its original empower")
	assert_near(applied.c, 3.0, 1e-9, "c_art (2.0) then c_mult (1.5) == 3.0")
	assert_near(applied.buff_n, 3.0, 1e-9, "buff count applied")
	assert_near(applied.buff_dur, 6.0, 1e-9, "buff duration applied")
	assert_near(applied.debuff_n, 2.0, 1e-9, "debuff count applied")
	assert_near(applied.debuff_dur, -1.0, 1e-9, "null debuff duration defaults to -1.0")
	assert_eq(applied.split.size(), 2, "split array copied")
	assert_near(applied.split[0], 0.4, 1e-9, "split[0]")
	assert_near(applied.split[1], 0.6, 1e-9, "split[1]")
	assert_near(applied.convert_share, 0.25, 1e-9, "convert share applied")
	assert_eq(applied.convert_to, &"fire", "convert target applied")
	assert_near(applied.bypass, 0.3, 1e-9, "bypass applied")
	assert_near(applied.heal, 1.25, 1e-9, "c_heal mapped to heal")
	assert_near(applied.qi_restore, 0.15, 1e-9, "qi_restore applied")
	assert_eq(applied.cleanse, 2, "cleanse applied")
	assert_near(applied.soul_part, 0.2, 1e-9, "soul_part applied")
	assert_eq(applied.dtype, &"fire", "dtype applied")
	assert_eq(applied.tags, [&"sword", &"burst"], "tags StringNames applied")
	assert_eq(applied.tags_s, ["sword", "burst"], "tags_s strings applied")
	assert_eq(applied.statuses.size(), 2, "statuses + add_statuses combined")
	assert_eq(ov_statuses.size(), 1, "add_statuses duplicates statuses without mutating override source array")
	assert_eq(base.statuses.size(), 1, "base statuses untouched")
	assert_eq(str(applied.ctx.get("dtype", "")), "fire", "ctx.dtype rebuilt")
	assert_eq(str(applied.ctx.get("element", "")), "fire", "ctx.element preserved")
	assert_eq(str(applied.ctx.get("art_id", "")), "red-palm", "ctx.art_id preserved")
	assert_eq(str(applied.ctx.get("group", "")), "red-sun", "ctx.group preserved")
	assert_eq(applied.ctx.get("tags", []), ["sword", "burst"], "ctx.tags rebuilt")
	assert_eq(applied.ctx.get("extra_elements", []), ["metal"], "ctx.extra_elements preserved when non-empty")

	# Legacy "kind" alias for dtype + zero-share convert clears convert_to + empty extra_elements omitted from ctx.
	var base2 := ArtDef.new()
	base2.id = &"plain-cut"
	base2.dtype = &"phys"
	base2.convert_to = &"fire"
	base2.convert_share = 0.5
	var ov_legacy := ArtOverride.new()
	ov_legacy.keys = ["kind", "convert"]
	ov_legacy.values = {"kind": "chaos", "convert": {"to": "water", "share": 0.0}}
	var applied2: ArtDef = ov_legacy.apply(base2)
	assert_eq(applied2.dtype, &"chaos", "legacy kind alias sets dtype")
	assert_eq(str(applied2.ctx.get("dtype", "")), "chaos", "legacy kind alias updates ctx.dtype")
	assert_near(applied2.convert_share, 0.0, 1e-9, "zero convert share clears share")
	assert_eq(applied2.convert_to, &"", "zero convert share clears convert_to")
	assert_false(applied2.ctx.has("extra_elements"), "ctx omits extra_elements when empty")


func test_stack_math_four_wildcard_tiers_and_bidirectional_water_ice_share() -> void:
	var table := {
		"fire|debuff": 10.0,
		"fire|*": 20.0,
		"*|debuff": 30.0,
		"*|*": 40.0,
		"water|debuff": 99.0,
		"fire|buff": 88.0,
	}
	assert_near(StackMath.stack_pct(table, "fire", "debuff"), 100.0, 1e-9, "all 4 wildcard tiers sum for fire|debuff")
	assert_near(StackMath.stack_pct(table, "earth", "debuff"), 70.0, 1e-9, "*|debuff + *|* sum for unlisted element")
	assert_near(StackMath.stack_pct(table, "earth", "buff"), 40.0, 1e-9, "*|* only for unlisted element and kind")
	assert_near(StackMath.stack_pct({}, "fire", "debuff"), 0.0, 1e-9, "empty table returns 0")

	var k := CombatConstants.from_game_data(game_data())
	assert_true(k.water_ice_share > 0.0, "water_ice_share constant is positive")
	var p := FighterProfile.new()
	p.purity = {"water": 50.0, "ice": 40.0, "fire": 30.0}
	p.stack_eff = {"water|buff": 25.0, "*|*": 15.0}

	var exp_water_pur: float = 50.0 + k.water_ice_share * 40.0
	var exp_ice_pur: float = 40.0 + k.water_ice_share * 50.0
	var exp_water_pow: float = (1.0 + k.purity_stack_power * exp_water_pur) * 1.40
	var exp_ice_pow: float = (1.0 + k.purity_stack_power * exp_ice_pur) * 1.15
	assert_near(StackMath.stack_power(k, p, "water", "buff"), exp_water_pow, 1e-9, "water shares ice purity and sums water|buff + *|*")
	assert_near(StackMath.stack_power(k, p, "ice", "debuff"), exp_ice_pow, 1e-9, "ice shares water purity bidirectionally")
	assert_true(
		StackMath.stack_power(k, p, "ice", "debuff") > (1.0 + k.purity_stack_power * 40.0) * 1.15,
		"bidirectional water share strictly raises ice stack power"
	)
