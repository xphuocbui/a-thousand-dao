extends DaoTestSuite
## Mechanism tests of the Effect interpreter via FightProbeAdapter (slices 4a, 4b), ported from
## tools/design/combat_sim/test_engine.py with the same numbers (ADR-0001 decision 4 / ADR-0015): t_delay_falloff,
## t_refusal_budget, t_cull, t_strip_steal, t_consume, t_held, t_trigger_budget, t_states, t_summon_echo, t_or_guard,
## t_cleanse_curses, t_since, t_reserved, t_refresh_and_hold, t_new_readables, t_scoped_art_reads,
## t_status_duration_and_resist, t_heal_taken, t_qi_on_crit, t_art_cost_health, t_pen_and_pierce, t_stack_grant,
## t_elem_type_scope. (t_unknown_action is covered by the loader refusal test in fight_mechanisms_test.gd.) Fighters
## are the sim's dummy(): its Build defaults, crit 0, no arts.

const DEFAULTS_PATH := "res://tests/parity/sim_defaults.json"
const SIDE_A := FightProbeAdapter.SIDE_A
const SIDE_B := FightProbeAdapter.SIDE_B


static func _k() -> CombatConstants:
	return CombatConstants.from_game_data(TestFixtures.game_data())


static func _dummy(fields: Dictionary = {}, arts: Array = []) -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DEFAULTS_PATH))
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


func _probe(a: Dictionary, b: Dictionary, fight_seed: int = 3) -> FightProbeAdapter:
	var k := _k()
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var p: FightProbeAdapter = FightProbeAdapter.create(pa, pb, k, fight_seed, Fight.Order.FIXED)
	assert_true(p != null, "FightProbeAdapter.create returned null (debug fight_core DLL missing?)")
	return p


## An "always" Effect holding these mods (the sim's _fx).
static func _fx(mods: Array) -> Array:
	var do_list: Array = []
	for mm in mods:
		do_list.append({"mod": mm})
	return [{"id": "t", "on": "always", "do": do_list}]


## Runs [param actions] for side [param side] as the sim's f.do(s, {"id", "on": "always"}, actions, 1.0, ev).
static func _do(p: FightProbeAdapter, side: int, actions: Array, ev: Dictionary = {}) -> void:
	p.run_actions(side, actions, ev)


static func _read(p: FightProbeAdapter, side: int, key: String) -> float:
	return p.eval_read(side, key)


static func _spec(fields: Dictionary) -> StatusSpec:
	var spec := StatusSpec.new()
	spec.id = str(fields.id)
	spec.stacks = float(fields.get("stacks", 1))
	for key in fields:
		if not (str(key) in ["id", "stacks", "chance"]):
			spec.extra[str(key)] = fields[key]
	return spec


static func _refuse(id: String) -> Dictionary:
	return {"id": id, "on": "down", "limit": {"per_fight": 1}, "do": [{"refuse_down": true}]}


func test_delay_falloff_halves_each_delay_and_timer_resistance_trims_it() -> void:
	# t_delay_falloff (AC-EF-71): three 1 s delays land 1 + 0.5 + 0.25 s; timer resistance 20 turns 1 s into 0.8 s.
	var p := _probe(_dummy(), _dummy({}, [{"name": "x", "c": 1.0, "cost": 0.05, "cd": 4.0}]))
	var base: int = p.get_art_ready(SIDE_B, 0)
	for i in 3:
		_do(p, SIDE_A, [{"timer": {"side": "foe", "by": 1.0}}])
	assert_eq(p.get_art_ready(SIDE_B, 0) - base, 1750, "AC-EF-71 delay falloff 1 + 0.5 + 0.25 s")
	var g := _probe(_dummy(), _dummy({"timer_resist": 20}, [{"name": "x", "c": 1.0, "cost": 0.05, "cd": 4.0}]))
	var base2: int = g.get_art_ready(SIDE_B, 0)
	_do(g, SIDE_A, [{"timer": {"side": "foe", "by": 1.0}}])
	assert_eq(g.get_art_ready(SIDE_B, 0) - base2, 800, "AC-EF-71 timer resistance 20 -> 0.8 s")


func test_one_refusal_per_fight_unless_the_build_has_two() -> void:
	# t_refusal_budget (AC-EF-75).
	var p := _probe(_dummy({"effects": [_refuse("r1"), _refuse("r2")]}), _dummy())
	p.set_hp(SIDE_A, -5.0)
	p.defeat_check()
	var first: bool = (not bool(p.get_side_field(SIDE_A, "down"))) and p.get_hp(SIDE_A) == 1.0
	p.set_hp(SIDE_A, -5.0)
	p.defeat_check()
	assert_true(first and bool(p.get_side_field(SIDE_A, "down")), "AC-EF-75 one refusal per fight")
	var g := _probe(_dummy({"refusals": 2, "effects": [_refuse("r1"), _refuse("r2")]}), _dummy())
	g.set_hp(SIDE_A, -1.0)
	g.defeat_check()
	g.set_hp(SIDE_A, -1.0)
	g.defeat_check()
	var two: bool = not bool(g.get_side_field(SIDE_A, "down"))
	g.set_hp(SIDE_A, -1.0)
	g.defeat_check()
	assert_true(two and bool(g.get_side_field(SIDE_A, "down")), "AC-EF-75 'twice' capstone: two refusals")


func test_cull_is_refused_once_then_culls() -> void:
	# t_cull (AC-EF-76).
	var p := _probe(_dummy({"effects": [{"id": "cull", "on": "always", "do": [{"cull": 0.08}]}]}),
			_dummy({"effects": [_refuse("r")]}))
	p.set_hp(SIDE_B, 0.07 * p.get_hp_max(SIDE_B))
	p.defeat_check()
	var saved: bool = (not bool(p.get_side_field(SIDE_B, "down"))) and p.get_hp(SIDE_B) == 1.0
	p.defeat_check()
	assert_true(saved and bool(p.get_side_field(SIDE_B, "down")), "AC-EF-76 cull refused once, then culled")


func test_strip_takes_the_oldest_stacks_and_steal_keeps_them() -> void:
	# t_strip_steal (AC-EF-73): 3 of the foe's 6 Fire buff stacks, oldest batch first, stolen.
	var p := _probe(_dummy(), _dummy())
	p.add_stacks(SIDE_B, SIDE_B, "fire", 2.0, 5.0, true)
	p.add_stacks(SIDE_B, SIDE_B, "fire", 4.0, 9.0, true)
	_do(p, SIDE_A, [{"strip": {"n": 3, "el": "fire", "steal": true}}])
	assert_eq(p.count_buffs(SIDE_B, "fire"), 3.0, "the foe keeps 3")
	assert_eq(p.count_buffs(SIDE_A, "fire"), 3.0, "the striker gains 3")


func test_consume_takes_every_stack_it_finds() -> void:
	# t_consume (AC-EF-74): consume up to 10 Ice debuffs on the foe; it has 6.
	var p := _probe(_dummy(), _dummy())
	p.add_stacks(SIDE_A, SIDE_B, "ice", 6.0, 9.0, false)
	_do(p, SIDE_A, [{"consume": {"el": "ice", "side": "foe", "n": 10, "then": [{"gain_qi": {"share": 0.01}}]}}])
	assert_eq(p.count_debuffs(SIDE_B, "ice"), 0.0, "AC-EF-74 consume takes 6 of 6")


func test_held_payload_is_banked_then_spent() -> void:
	# t_held (AC-EF-79): a crit banks +20 L5 until an art fires.
	var p := _probe(_dummy({"effects": [{"id": "h", "on": "crit", "held": {"until": "art_fired"}, "do": [{"mod": {"L5": 20}}]}]}), _dummy())
	p.fire_event(SIDE_A, "crit", {})
	var banked: bool = int(p.get_side_field(SIDE_A, "banked_count")) == 1 and p.m(SIDE_A, "L5") == 20.0
	p.spend_banked(SIDE_A, "art_fired", {})
	assert_true(banked and int(p.get_side_field(SIDE_A, "banked_count")) == 0 and p.m(SIDE_A, "L5") == 0.0,
			"AC-EF-79 held payload banked, then spent")


func test_trigger_hits_stay_within_the_budget_and_the_cap() -> void:
	# t_trigger_budget (Combat Formulas G): trigger damage <= trig_budget x direct damage, at most trig_cap firings.
	var trig := {"id": "t", "on": "hit_landed", "do": [{"free_hit": {"c": 0.8}}]}
	var p := _probe(_dummy({"effects": [trig], "M": 3.0}), _dummy({"ward_pts": 0.0, "block": 0.0}))
	p.set_direct_dmg(SIDE_A, 10.0)
	for i in 10:
		_do(p, SIDE_A, trig["do"])
	var trig_dmg: float = float(p.get_side_field(SIDE_A, "trig_dmg"))
	var trig_count: int = int(p.get_side_field(SIDE_A, "trig_count"))
	assert_true(trig_dmg <= 0.5 * 10.0 + 1e-6 and trig_count <= 6,
			"Formulas G budget and cap: dmg %.2f count %d" % [trig_dmg, trig_count])


func test_a_stance_applies_its_mods_and_suppresses_its_art() -> void:
	# t_states (R29).
	var p := _probe(_dummy({"states": [{"id": "storm", "mods": {"art_speed": 50}, "suppress": ["slow"]}]},
			[{"name": "slow", "c": 1.0, "cost": 0.02, "cd": 4.0}]), _dummy())
	_do(p, SIDE_A, [{"state": {"set": "storm"}}])
	p.set_t(p.get_art_ready(SIDE_A, 0))
	p.act(SIDE_A)
	assert_eq(p.m(SIDE_A, "art_speed"), 50.0, "the stance's mods apply")
	assert_eq(p.get_art_fired(SIDE_A, 0), 0, "the suppressed art does not fire")
	assert_eq(_read(p, SIDE_A, "own.state.storm"), 1.0, "the state is readable")


func test_a_summon_hits_for_its_duration_and_fire_art_echoes_the_last_art() -> void:
	# t_summon_echo: a 3 s summon on a 1 s cooldown hits twice; fire_art last at share 0.5 deals half a hit.
	var a_build := _dummy({}, [{"name": "pal", "c": 1.0, "cost": 0.02, "cd": 4.0}])
	var p := _probe(a_build, _dummy({"ward_pts": 0.0, "block": 0.0}))
	_do(p, SIDE_A, [{"summon": {"c": 0.5, "cd": 1.0, "for": 3}}])
	var hp0: float = p.get_hp(SIDE_B)
	for t in [1000, 2000, 3000, 4000]:
		p.set_t(t)
		p.set_basic_ready(SIDE_A, 1000000000)
		p.set_art_ready(SIDE_A, 0, 1000000000)
		p.act(SIDE_A)
	var unit: float = _k().u[0] * 0.5 * float(a_build["M"])
	assert_eq(snappedf((hp0 - p.get_hp(SIDE_B)) / unit, 0.001), 2.0, "the summon hits twice")
	p.set_last_art(SIDE_A, 0)
	var hp1: float = p.get_hp(SIDE_B)
	_do(p, SIDE_A, [{"fire_art": {"which": "last", "share": 0.5}}])
	assert_near(hp1 - p.get_hp(SIDE_B), unit, 1e-6, "fire_art echoes the last art at half")


func test_an_or_guard_holds_when_one_branch_does() -> void:
	# t_or_guard.
	var p := _probe(_dummy(), _dummy())
	var g: Array = [{"any": [{"read": "own.hp_share", "op": "<=", "value": 0.5},
		{"read": "time", "op": ">=", "value": 10}]}]
	var first: bool = p.holds(SIDE_A, g)
	p.set_t(10000)
	assert_true((not first) and p.holds(SIDE_A, g), "false, then true when one branch holds")


func test_cleanse_two_curses_leaves_one() -> void:
	# t_cleanse_curses.
	var p := _probe(_dummy(), _dummy())
	for sid in ["sundered", "exposed", "withering"]:
		p.apply_status_spec(SIDE_B, SIDE_A, _spec({"id": sid}))
	_do(p, SIDE_A, [{"cleanse": {"curses": 2}}])
	assert_eq(p.get_status_count(SIDE_A), 1, "cleanse 2 curses")


func test_since_reads_never_then_the_seconds_since_the_art() -> void:
	# t_since. The fight engine keeps the fire log only for sides whose Effects or guards can read it, so A gets
	# an Effect that reads since (the sim keeps it always; the reads agree either way).
	var g := _probe(_dummy({"effects": [{"id": "z", "on": "always", "if": [{"read": "own.since.a1", "op": ">=", "value": 0}], "do": []}]},
			[{"name": "a1", "c": 0.5, "cost": 0.02, "cd": 2.0}]), _dummy())
	var never: float = _read(g, SIDE_A, "own.since.a1")
	g.set_t(g.get_art_ready(SIDE_A, 0))
	g.set_basic_ready(SIDE_A, 1000000000)
	g.act(SIDE_A)
	g.set_t(g.get_t() + 1500)
	assert_true(never >= 1e8, "never fired: %s" % never)
	assert_near(_read(g, SIDE_A, "own.since.a1"), 1.5, 1e-9, "1.5 s after it fired")


func test_reserved_linh_luc_caps_the_start_and_gains() -> void:
	# t_reserved (Combat Defence & Healing rule 10).
	var p := _probe(_dummy({"reserved": 0.25}), _dummy())
	assert_near(p.get_qi(SIDE_A), 0.75 * p.get_qi_base(SIDE_A), 1e-9, "the fight starts at 75 %")
	_do(p, SIDE_A, [{"gain_qi": {"share": 1.0}}])
	assert_true(absf(p.get_qi(SIDE_A) - p.get_qi_use(SIDE_A)) < 1e-9 and p.get_qi_use(SIDE_A) < p.get_qi_max(SIDE_A),
			"gains stop at the usable maximum")
	var g := _probe(_dummy({"reserved": 0.95}), _dummy())
	assert_near(g.get_qi(SIDE_A), 0.1 * g.get_qi_base(SIDE_A), 1e-9, "reserved above reserve_cap 0.9 is held at 0.9")


func test_refresh_restarts_my_batches_and_hold_keeps_them() -> void:
	# t_refresh_and_hold (Fan the Pyre, Verdict Stands).
	var p := _probe(_dummy(), _dummy())
	p.add_stacks(SIDE_A, SIDE_B, "fire", 3.0, 6.0, false)
	p.add_stacks(SIDE_B, SIDE_B, "fire", 3.0, 6.0, false)
	p.set_t(p.get_t() + 4000)
	_do(p, SIDE_A, [{"refresh": {"el": "fire"}}])
	assert_eq(int(p.get_debuff_batch(SIDE_B, 0)["until"]), 10000, "my Burn batch restarts its 6 s at t = 4 s")
	assert_eq(int(p.get_debuff_batch(SIDE_B, 1)["until"]), 6000, "another side's batch is left alone")
	_do(p, SIDE_A, [{"refresh": {"el": "fire", "hold": true}}])
	assert_eq(int(p.get_debuff_batch(SIDE_B, 0)["until"]), -1, "hold: my batch never ends")


func test_curses_readable_and_foe_ward_paid_refills() -> void:
	# t_new_readables (Weight of Names, Water Table).
	var p := _probe(_dummy({"effects": [{"id": "wt", "on": "foe_ward_paid", "do": [{"gain_qi": {"of": "amount", "share": 0.3}}]}]}), _dummy())
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "withering", "stacks": 1}))
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "sundered", "stacks": 2}))
	assert_eq(_read(p, SIDE_A, "foe.curses"), 2.0, "foe.curses counts curse statuses")
	p.set_qi(SIDE_A, 0.0)
	p.defend(SIDE_A, SIDE_B, 50.0, "phys")
	var ward_paid: float = float(p.get_side_field(SIDE_B, "ward_paid"))
	assert_true(ward_paid > 0.0 and absf(p.get_qi(SIDE_A) - 0.3 * ward_paid) < 1e-9,
			"the bill raises foe_ward_paid: %s %s" % [ward_paid, p.get_qi(SIDE_A)])


func test_art_scoped_speed_and_cost_reach_only_their_art() -> void:
	# t_scoped_art_reads.
	var fx := [{"id": "fast-fire", "on": "always", "do": [{"mod": {"art_speed": 100, "element": "fire"}},
		{"mod": {"cost_red": 0.5, "element": "fire"}}]}]
	var p := _probe(_dummy({"effects": fx}, [{"name": "fire", "c": 1.0, "cost": 0.05, "cd": 4.0, "element": "fire"},
			{"name": "other", "c": 1.0, "cost": 0.05, "cd": 4.0}]), _dummy())
	# MP-15 (SB-06 Phase 1): fastest active art (Fire, 2000 ms after +100% speed) opens at 0.45x CD (900 ms).
	assert_eq(Array(p.get_side_field(SIDE_A, "ready")), [900, 4000], "a Fire-scoped art speed halves only the Fire art's opening")
	p.set_qi(SIDE_A, p.get_qi_max(SIDE_A))
	var q0: float = p.get_qi(SIDE_A)
	p.pay(SIDE_A, 0)
	var paid_fire: float = q0 - p.get_qi(SIDE_A)
	p.set_qi(SIDE_A, q0)
	p.pay(SIDE_A, 1)
	var paid_other: float = q0 - p.get_qi(SIDE_A)
	assert_near(paid_fire, 0.5 * paid_other, 1e-9, "a Fire-scoped cost reduction halves only the Fire art's cost")


func test_status_duration_raises_curses_and_resistance_rolls_against_them() -> void:
	# t_status_duration_and_resist (modifiers.md; Combat Formulas F).
	var p := _probe(_dummy({"effects": _fx([{"status_dur": 50, "tags": ["curse"]}])}), _dummy())
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "sundered", "dur": 2}))
	assert_eq(p.get_status_until(SIDE_B, "sundered"), 3000, "status_duration_pct 50 on curses: 2 pulses -> 3")
	p.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "withering", "dur": 4}))
	assert_eq(p.get_status_until(SIDE_B, "withering"), 5000, "the curse clamp still holds after the raise")
	var landed := 0
	for s in 400:
		var g := _probe(_dummy(), _dummy({"effects": _fx([{"status_resist": 60}])}), s)
		g.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "sundered"}))
		if g.has_status(SIDE_B, "sundered"):
			landed += 1
	var share_l: float = landed / 400.0
	assert_true(share_l > 0.33 and share_l < 0.47, "resist 60: a sure status lands about 40 percent: %s" % share_l)
	var h := _probe(_dummy(), _dummy({"effects": _fx([{"status_resist": 200}])}))
	var hits := 0
	for s in 2000:
		h.set_rng_seed(s)
		h.clear_statuses(SIDE_B)
		h.apply_status_spec(SIDE_A, SIDE_B, _spec({"id": "sundered"}))
		if h.has_status(SIDE_B, "sundered"):
			hits += 1
	var share_h: float = hits / 2000.0
	assert_true(share_h > 0.03 and share_h < 0.07, "resistance above 100 leaves the 5 percent floor: %s" % share_h)


func test_healing_taken_scales_heals_and_is_floored() -> void:
	# t_heal_taken (Combat Defence & Healing E).
	var p := _probe(_dummy({"effects": _fx([{"heal_taken": 50}])}), _dummy())
	p.set_hp(SIDE_A, p.get_hp_max(SIDE_A) / 2.0)
	var h0: float = p.get_hp(SIDE_A)
	p.heal(SIDE_A, 10.0)
	assert_near(p.get_hp(SIDE_A) - h0, 15.0, 1e-9, "healing_taken_pct 50: 10 restores 15")
	var g := _probe(_dummy({"effects": _fx([{"heal_taken": -90}])}), _dummy())
	g.set_hp(SIDE_A, g.get_hp_max(SIDE_A) / 2.0)
	var h1: float = g.get_hp(SIDE_A)
	g.heal(SIDE_A, 10.0)
	assert_near(g.get_hp(SIDE_A) - h1, 5.0, 1e-9, "healing taken never falls below -50 percent")


func test_a_crit_restores_linh_luc_on_crit() -> void:
	# t_qi_on_crit (modifiers.md linh_luc_on_crit_pct).
	var p := _probe(_dummy({"crit": 1.0, "effects": _fx([{"qi_on_crit": 2.0}])}, [{"name": "x", "c": 1.0}]), _dummy())
	p.set_qi(SIDE_A, 0.0)
	p.hit(SIDE_A, SIDE_B, 1.0, "phys", 0, "art")
	assert_near(p.get_qi(SIDE_A), 0.02 * p.get_qi_max(SIDE_A), 1e-9, "a crit restores 2 percent of maximum")


func test_art_cost_health_splits_the_cost() -> void:
	# t_art_cost_health (Combat E).
	var art := {"name": "x", "c": 1.0, "cost": 0.05, "cd": 4.0}
	var p := _probe(_dummy({}, [art]), _dummy())
	p.set_qi(SIDE_A, p.get_qi_max(SIDE_A))
	var q0: float = p.get_qi(SIDE_A)
	p.pay(SIDE_A, 0)
	var full: float = q0 - p.get_qi(SIDE_A)
	var g := _probe(_dummy({"effects": _fx([{"art_cost_hp": 100}])}, [art]), _dummy())
	g.set_qi(SIDE_A, g.get_qi_max(SIDE_A))
	var q1: float = g.get_qi(SIDE_A)
	var h1: float = g.get_hp(SIDE_A)
	g.pay(SIDE_A, 0)
	assert_near(q1 - g.get_qi(SIDE_A), full / 2.0, 1e-9, "linh luc pays half")
	assert_near(h1 - g.get_hp(SIDE_A), full / 2.0, 1e-9, "health pays the other half point for point")


func test_pierce_and_penetration_by_final_type() -> void:
	# t_pen_and_pierce (AC-CB-44, AC-CD-13).
	var r0 := _probe(_dummy({"realm": 0}), _dummy({"realm": 2}))
	assert_near(r0.supp(SIDE_A, SIDE_B, 0.5), 0.875, 1e-9, "AC-CB-44 supp(2, 0.5) = 0.875")
	var r4 := _probe(_dummy({"realm": 0}), _dummy({"realm": 4}))
	assert_near(r4.supp(SIDE_A, SIDE_B, 0.9), 1.0 - 0.75 * 0.25, 1e-9, "pierce 90 stops at P 0.75")
	var r3 := _probe(_dummy({"realm": 3}), _dummy({"realm": 1}))
	assert_eq(r3.supp(SIDE_A, SIDE_B, 0.0), 1.0, "an actor above its target has supp 1")
	var got := {}
	for pen in [0, 30]:
		var p := _probe(_dummy({"effects": _fx([{"pen": pen, "dtype": "fire"}])}), _dummy({"resist": {"fire": 448.0, "cold": 448.0}}))
		p.set_qi(SIDE_B, 0.0)
		for dt in ["fire", "cold"]:
			p.set_hp(SIDE_B, p.get_hp_max(SIDE_B))
			got["%d %s" % [pen, dt]] = p.defend(SIDE_A, SIDE_B, 100.0, dt)
	var b_def := _dummy()
	var blk: float = _k().block_unit[0] * float(b_def["block"])
	var body: float = float(b_def["body_pts"]) * float(b_def["bs_mult"])
	assert_near(got["30 fire"], 100.0 / (1.0 + (418.0 + body) / 100.0) - blk, 1e-6, "Fire-scoped penetration 30: 448 -> 418")
	assert_near(got["30 cold"], got["0 cold"], 1e-9, "a Cold part is unchanged")
	assert_near(got["0 cold"], 100.0 / (1.0 + (448.0 + body) / 100.0) - blk, 1e-6, "and meets its full resistance")


func test_stack_grant_adds_to_its_element_only() -> void:
	# t_stack_grant (Effects rule 9a).
	var p := _probe(_dummy({"effects": _fx([{"stack_grant": 1, "element": "fire", "kind": "debuff"}])}), _dummy())
	p.add_stacks(SIDE_A, SIDE_B, "fire", 2.0, 6.0, false)
	p.add_stacks(SIDE_A, SIDE_B, "water", 2.0, 6.0, false)
	assert_eq([float(p.get_debuff_batch(SIDE_B, 0)["n"]), float(p.get_debuff_batch(SIDE_B, 1)["n"])],
			[3.0, 2.0], "Fire debuffs 2 -> 3, Water unchanged")


func test_an_elem_art_meets_its_elements_type_filters() -> void:
	# t_elem_type_scope.
	var p := _probe(_dummy(), _dummy())
	assert_true(p.matches({"dtype": "fire"}, {"dtype": "elem", "element": "fire"}), "Fire filter, Fire elem art")
	assert_true(p.matches({"dtype": "lightning"}, {"dtype": "elem", "element": "thunder"}), "Lightning filter, Thunder elem art")
	assert_false(p.matches({"dtype": "fire"}, {"dtype": "elem", "element": "water"}), "Fire filter, Water elem art")
	assert_false(p.matches({"dtype": "phys"}, {"dtype": "elem", "element": "metal"}), "Physical filter, elem art")
