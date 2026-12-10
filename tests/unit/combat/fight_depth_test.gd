extends DaoTestSuite
## The world-depth engine features (world-depth plan Stage 5; Effects GDD rules 5, 6, 9b, 11 amended 2026-11-26),
## ported from tools/design/combat_sim/test_engine.py with the same names and numbers. Fighters are built like the
## sim's dummy() (the mechanism tests' helpers).

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


static func _probe(a: Dictionary, b: Dictionary, log_on: bool = false, fight_seed: int = 3,
		order: int = Fight.Order.FIXED) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(TestFixtures.game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert(loader.errors.is_empty(), "; ".join(loader.errors))
	var p := FightProbeAdapter.create(pa, pb, k, fight_seed, order, {}, log_on)
	assert(p != null, "FightProbeAdapter.create returned null")
	return p


static func _soak_counter() -> Dictionary:
	return {"id": "ws", "on": "ward_absorbed", "do": [{"counter": {"id": "soak", "add": 1}}]}


func test_ward_absorbed_fires_once_per_hit_and_never_for_a_tick() -> void:
	# test_engine.py t_ward_absorbed: a 300 ward shield soaks a 120 hit: one event; a tick raises none
	var k := CombatConstants.from_game_data(game_data())
	var size: float = 300.0 / (26.0 * k.u[0] * 1.053)
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0, "effects": [_soak_counter()],
			"counters": [{"id": "soak"}],
			"shields": [{"size": size, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}]}))
	f.set_shield_left(SB, 0, 300.0)
	f.defend(SA, SB, 120.0, "phys", -1, false)
	f.defend(SA, SB, 50.0, "fire", -1, true)
	assert_near(f.get_counter(SB, "soak"), 1.0, 1e-9, "one ward_absorbed for the hit, none for the tick")


func test_no_ward_raises_no_ward_absorbed() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0, "effects": [_soak_counter()],
			"counters": [{"id": "soak"}]}))
	f.defend(SA, SB, 120.0, "phys", -1, false)
	assert_near(f.get_counter(SB, "soak"), 0.0, 1e-9, "no ward, no event")


func test_stop_clock_moves_the_foes_timers_and_timer_resistance_shortens_it() -> void:
	# test_engine.py t_stop_clock: a 2 s stop moves the foe's art timer 2 s; timer_resist 25 makes it 1.5 s
	var stop := {"id": "s", "on": "fight_start", "do": [{"stop_clock": {"side": "foe", "seconds": 2.0}}]}
	var art := [{"name": "x", "c": 1.0, "cost": 0.05, "cd": 4.0}]
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [stop]}), M._dummy({}, art))
	var r0: int = f.get_art_ready(SB, 0)
	f.fire_event(SA, "fight_start", {})
	assert_eq(f.get_art_ready(SB, 0) - r0, 2000, "a 2 s stop")
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [stop]}), M._dummy({"timer_resist": 25.0}, art))
	var r1: int = g.get_art_ready(SB, 0)
	g.fire_event(SA, "fight_start", {})
	assert_eq(g.get_art_ready(SB, 0) - r1, 1500, "timer resistance 25 shortens it to 1.5 s")


func test_heal_restored_reports_the_overflow_lost_to_full_health() -> void:
	# test_engine.py t_heal_overflow: 10 missing, a 25 heal restores 10 and reports 15 overflow
	var count := {"id": "o", "on": "heal_restored", "scale": {"read": "event.overflow", "per": 1}, "do": [{"counter": {"id": "ov", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [count], "counters": [{"id": "ov"}]}), M._dummy())
	f.set_hp(SA, f.get_hp_max(SA) - 10.0)
	f.heal(SA, 25.0)
	assert_near(f.get_counter(SA, "ov"), 15.0, 1e-9, "overflow 15")


func test_a_counter_decays_by_its_share_each_pulse() -> void:
	# test_engine.py t_counter_decay_share: 50 with decay_share 0.1 is 45 after a pulse
	var f: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "store", "decay_share": 0.1}]}), M._dummy())
	f.set_counter(SA, "store", 50.0)
	f.pulse(SA)
	assert_near(f.get_counter(SA, "store"), 45.0, 1e-9, "45")


func test_batch_expired_and_healed_load_as_the_engine_events() -> void:
	# test_engine.py t_event_alias: combat_engine.json EVENT_ALIAS
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(M._dummy({"effects": [{"id": "w", "on": "batch_expired", "do": []},
			{"id": "h", "on": "healed", "do": []}]}), "a")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	var ons: Array = []
	for e in pa.effects:
		ons.append(e.on)
	assert_eq(ons, ["batch_ended", "heal_restored"])


# ---- slice 2a (2026-11-26): the Status Catalogue rows Off Guard, Bound, Charmed, Drunk, Sleep (test_engine.py) ----
static func _spec(id: String, extra: Dictionary = {}) -> StatusSpec:
	var s := StatusSpec.new()
	s.id = id
	s.extra = extra
	return s


static func _landed(f: FightProbeAdapter, n: int) -> int:
	var got: int = 0
	for _i in n:
		var hp: float = f.get_hp(SB)
		f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_ART))
		if f.get_hp(SB) < hp:
			got += 1
		f.set_hp(SB, f.get_hp_max(SB))
	return got


func test_off_guard_makes_every_hit_land_against_evade() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"evade": 0.4, "ward_pts": 0.0, "block": 0.0}))
	f.apply_status_spec(SA, SB, _spec("off_guard", {"dur": 2}))
	assert_eq(_landed(f, 40), 40, "Off Guard: every hit lands")
	assert_eq(f.get_status_until(SB, "off_guard"), f.get_t() + 2000)
	var g: FightProbeAdapter = _probe(M._dummy(), M._dummy({"evade": 0.4, "ward_pts": 0.0, "block": 0.0}))
	assert_bool(_landed(g, 40) < 40).is_true()


func test_bound_holds_and_a_recast_does_nothing() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	f.apply_status_spec(SA, SB, _spec("bound", {"dur": 2}))
	var u: int = f.get_status_until(SB, "bound")
	f.set_t(500)
	f.apply_status_spec(SA, SB, _spec("bound", {"dur": 2}))
	assert_near(f.get_status_stacks(SB, "bound"), 1.0, 1e-9)
	assert_eq(f.get_status_until(SB, "bound"), u)


func test_drunk_stacks_run_their_own_time_and_slow_timers() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f.apply_status_spec(SA, SB, _spec("drunk"))
	f.set_t(1000)
	f.apply_status_spec(SA, SB, _spec("drunk"))
	assert_near(f.get_status_stacks(SB, "drunk"), 2.0, 1e-9, "no stack cap")
	assert_near(f.slow(SB), 1.16, 1e-12, "8 % per stack")
	f.set_t(3000)
	f.pulse(SB)
	assert_near(f.get_status_stacks(SB, "drunk"), 1.0, 1e-9, "the first stack ends on its own time")
	f.set_t(4000)
	f.pulse(SB)
	assert_bool(f.has_status(SB, "drunk")).is_false()


func test_drunk_three_stacks_lose_aim_and_take_more_from_water() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	for _i in 3:
		f.apply_status_spec(SB, SA, _spec("drunk"))
	var got: int = _landed(f, 400)
	assert_bool(got >= 240 and got <= 320).override_failure_message("landed %d of 400" % got).is_true()
	var g: FightProbeAdapter = _probe(M._dummy({}, [{"name": "w", "c": 1.0, "cost": 0.05, "cd": 3.0, "element": "water"},
			{"name": "m", "c": 1.0, "cost": 0.05, "cd": 3.0, "element": "metal"}]), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	var lost: Array = []
	for step in 3:
		if step == 1:
			for _i in 3:
				g.apply_status_spec(SA, SB, _spec("drunk"))
		var hp: float = g.get_hp(SB)
		g.hit(SA, SB, 1.0, "phys", 1 if step == 2 else 0, str(Fight.KIND_ART))
		lost.append(hp - g.get_hp(SB))
		g.set_hp(SB, g.get_hp_max(SB))
	assert_near(float(lost[1]) / float(lost[0]), 1.10, 1e-9, "Water parts +10 %")
	assert_near(float(lost[2]) / float(lost[0]), 1.0, 1e-9, "other parts unchanged")


func test_charmed_holds_the_target_and_its_caster_until_the_charmer_strikes() -> void:
	var arts := [{"name": "cut", "c": 1.0, "cost": 0.01, "cd": 2.0}, {"name": "mend", "c": 0.0, "cost": 0.01, "cd": 2.0, "heal": 0.05}]
	var f: FightProbeAdapter = _probe(M._dummy({}, arts), M._dummy({}, arts))
	f.set_t(5000)
	f.set_art_ready(SA, 0, 5000)
	f.set_art_ready(SA, 1, 5000)
	f.set_art_ready(SB, 0, 5000)
	f.set_art_ready(SB, 1, 5000)
	f.apply_status_spec(SA, SB, _spec("charmed"))
	assert_eq(f.get_status_until(SB, "charmed"), 7000)
	f.act(SB)
	assert_eq(Array(f.get_side_field(SB, "fired")), [0, 0], "the target's arts all wait")
	f.act(SA)
	assert_eq(Array(f.get_side_field(SA, "fired")), [0, 1], "the charmer's damaging art waits, its heal fires")
	f.tick(SA, SB, 5.0, "fire", "burn")
	assert_near(f.get_status_stacks(SB, "charmed"), 1.0, 1e-9, "a tick does not end it")
	f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_COMPANION))
	assert_near(f.get_status_stacks(SB, "charmed"), 1.0, 1e-9, "a companion hit does not end it")
	f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_TRIGGER), true)
	assert_near(f.get_status_stacks(SB, "charmed"), 0.0, 1e-9, "the charmer's free hit ends it")
	assert_eq(int((f.get_side_field(SB, "lockouts") as Dictionary)["charmed"]), f.get_t() + 10000)
	f.act(SB)
	assert_eq(f.get_art_fired(SB, 0), 1, "freed, the target fires again")


func test_charmed_is_shortened_by_timer_resistance_and_the_delay_falloff() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"timer_resist": 50.0}))
	f.apply_status_spec(SA, SB, _spec("charmed"))
	assert_eq(f.get_status_until(SB, "charmed"), f.get_t() + 1000, "timer resistance 50")
	var delay := {"id": "d", "on": "fight_start", "do": [{"timer": {"side": "foe", "by": 0.2}}]}
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [delay]}), M._dummy({}, [{"name": "x", "c": 1.0, "cost": 0.05, "cd": 4.0}]))
	g.fire_event(SA, "fight_start", {})
	g.apply_status_spec(SA, SB, _spec("charmed"))
	assert_eq(g.get_status_until(SB, "charmed"), g.get_t() + 1000, "the falloff halves it after a delay")


func test_sleep_stops_the_clock_and_a_landed_hit_wakes_it_for_less() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0}, [{"name": "cut", "c": 1.0, "cost": 0.01, "cd": 2.0}]))
	f.set_t(5000)
	f.set_art_ready(SB, 0, 4000)
	f.set_basic_ready(SB, 5500)
	f.apply_status_spec(SA, SB, _spec("sleep"))
	assert_eq(f.get_art_ready(SB, 0), 8000, "a ready art waits too")
	assert_eq(f.get_basic_ready(SB), 8500)
	assert_eq(f.get_status_until(SB, "sleep"), 8000)
	f.act(SB)
	assert_eq(f.get_art_fired(SB, 0), 0, "asleep, nothing fires")
	f.tick(SA, SB, 5.0, "fire", "burn")
	assert_near(f.get_status_stacks(SB, "sleep"), 1.0, 1e-9, "a tick does not wake it")
	f.set_hp(SB, f.get_hp_max(SB))
	f.set_basic_ready(SA, f.get_t())
	f.act(SA)
	assert_near(f.get_hp(SB), f.get_hp_max(SB), 1e-9, "the caster is held: its basic attack does not hit")
	f.set_t(6000)
	f.set_basic_ready(SB, 9000)
	var hp0: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_COMPANION))
	var woke: float = hp0 - f.get_hp(SB)
	assert_near(f.get_status_stacks(SB, "sleep"), 0.0, 1e-9, "a companion hit wakes it")
	assert_eq(int((f.get_side_field(SB, "lockouts") as Dictionary)["sleep"]), 12000)
	assert_eq(f.get_art_ready(SB, 0), 6000, "the unused 2 s come back")
	assert_eq(f.get_basic_ready(SB), 9000, "a timer set during the sleep keeps its time")
	var hp1: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_COMPANION))
	assert_near(woke / (hp1 - f.get_hp(SB)), 0.8, 1e-9, "the waking hit deals 20 % less")


func test_sleep_ends_on_its_own_with_nothing_given_back() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({}, [{"name": "cut", "c": 1.0, "cost": 0.01, "cd": 2.0}]))
	f.apply_status_spec(SA, SB, _spec("sleep"))
	f.set_t(3000)
	f.pulse(SB)
	assert_bool(f.has_status(SB, "sleep")).is_false()


# ---- slice 2b (2026-11-26): tick to heal (Bitter Medicine) and upkeep on a self-counter (test_engine.py) ----
func test_a_poison_tick_heals_instead_while_under_ten_stacks() -> void:
	var bitter := {"id": "bm", "on": "always", "if": [{"read": "own.debuff.wood", "op": "<", "value": 10}],
			"do": [{"mod": {"tick_to_heal": 50, "element": "wood"}}]}
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [bitter], "ward_pts": 0.0, "block": 0.0}))
	f.set_hp(SB, f.get_hp_max(SB) - 100.0)
	var got: float = f.tick(SA, SB, 40.0, "chaos", "wood")
	assert_near(got, 0.0, 1e-9, "deals nothing")
	assert_near(f.get_hp_max(SB) - f.get_hp(SB), 80.0, 1e-9, "heals half of it")
	var hp: float = f.get_hp(SB)
	f.tick(SA, SB, 40.0, "fire", "fire")
	assert_bool(f.get_hp(SB) < hp).override_failure_message("a Burn tick still hurts").is_true()
	f.add_stacks(SA, SB, "wood", 10.0, 30.0, false)
	hp = f.get_hp(SB)
	f.tick(SA, SB, 40.0, "chaos", "wood")
	assert_bool(f.get_hp(SB) < hp).override_failure_message("at 10 stacks it hurts").is_true()


func test_tick_to_heal_counts_as_healing_under_withering() -> void:
	var bitter := {"id": "bm", "on": "always", "do": [{"mod": {"tick_to_heal": 50, "element": "wood"}}]}
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [bitter]}))
	f.set_hp(SB, f.get_hp_max(SB) - 100.0)
	f.apply_status_spec(SA, SB, _spec("withering"))
	var hp: float = f.get_hp(SB)
	f.tick(SA, SB, 40.0, "chaos", "wood")
	assert_near(f.get_hp(SB) - hp, 10.0, 1e-9, "Withering halves the heal")


func test_upkeep_pays_each_stack_and_ends_the_unpaid() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "ward", "upkeep": {"pool": "qi", "per_stack": 0.1}}]}), M._dummy())
	f.set_counter(SA, "ward", 3.0)
	f.set_qi(SA, 0.35 * f.get_qi_max(SA))
	f.upkeep(SA, "ward")
	assert_near(f.get_counter(SA, "ward"), 3.0, 1e-9)
	assert_near(f.get_qi(SA), 0.05 * f.get_qi_max(SA), 1e-9)
	f.set_qi(SA, 0.25 * f.get_qi_max(SA))
	f.upkeep(SA, "ward")
	assert_near(f.get_counter(SA, "ward"), 2.0, 1e-9, "the third ends")


func test_upkeep_on_charges_drops_the_nearest_end_and_health_keeps_its_floor() -> void:
	var k := CombatConstants.from_game_data(game_data())
	var f: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "stele", "each_for": 9, "upkeep": {"pool": "qi", "per_stack": 0.1}}]}), M._dummy())
	f.set_t(1000)
	f.set_counter_times(SA, "stele", [5000, 3000, 4000])
	f.set_qi(SA, 0.15 * f.get_qi_max(SA))
	f.upkeep(SA, "stele")
	assert_eq(Array(f.get_counter_times(SA, "stele")), [5000])
	var g: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "blood", "upkeep": {"pool": "hp", "per_stack": 0.5}}]}), M._dummy())
	g.set_counter(SA, "blood", 3.0)
	g.upkeep(SA, "blood")
	assert_near(g.get_counter(SA, "blood"), 1.0, 1e-9)
	assert_bool(g.get_hp(SA) >= k.pay_keep_health).is_true()


# ---- slice 2c (2026-11-26): the extended last act (Effects rule 11, The Fifteenth Layer; test_engine.py) ----
static func _pine() -> Dictionary:
	return {"id": "pine", "on": "down", "do": [{"last_act_window": {"seconds": 6, "every": 1.0, "spend": "waves",
			"hits": [{"c": 0.4, "dtype": "phys"}, {"c": 0.4, "dtype": "cold"}]}}]}


func test_the_window_keeps_a_down_side_in_until_its_bank_runs_dry() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [_pine()], "counters": [{"id": "waves"}]}), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f.set_counter(SA, "waves", 3.0)
	f.set_t(10000)
	f.set_hp(SA, -5.0)
	f.defeat_check()
	assert_bool(bool(f.get_side_field(SA, "window_on")) and not bool(f.get_side_field(SA, "down"))).override_failure_message("the window opens").is_true()
	assert_near(f.hit(SB, SA, 1.0, "phys", -1, str(Fight.KIND_ART)), 0.0, 1e-9, "cannot be struck")
	f.heal(SA, 50.0)
	assert_near(f.get_hp(SA), -5.0, 1e-9, "cannot be healed")
	var hp: float = f.get_hp(SB)
	f.set_t(11000)
	f.act(SA)
	assert_bool(f.get_hp(SB) < hp).override_failure_message("a round of waves fires").is_true()
	assert_near(f.get_counter(SA, "waves"), 2.0, 1e-9)
	f.set_t(13000)
	f.act(SA)
	f.defeat_check()
	assert_bool(bool(f.get_side_field(SA, "down"))).override_failure_message("the bank runs dry: Down").is_true()


func test_the_foe_going_down_inside_the_window_is_a_draw() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [_pine()], "counters": [{"id": "waves"}]}), M._dummy())
	f.set_counter(SA, "waves", 9.0)
	f.set_hp(SA, -1.0)
	f.defeat_check()
	f.set_t(2000)
	f.set_hp(SB, -1.0)
	f.defeat_check()
	assert_bool(bool(f.get_side_field(SA, "down")) and bool(f.get_side_field(SB, "down"))).is_true()


func test_the_window_ends_on_time_and_a_refusal_comes_first() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [_pine()], "counters": [{"id": "waves"}]}), M._dummy())
	f.set_counter(SA, "waves", 99.0)
	f.set_hp(SA, -1.0)
	f.defeat_check()
	for tt in [1000, 2000, 3000, 4000, 5000, 6000, 7000]:
		f.set_t(tt)
		f.act(SA)
	f.defeat_check()
	assert_bool(bool(f.get_side_field(SA, "down"))).is_true()
	assert_near(f.get_counter(SA, "waves"), 93.0, 1e-9, "six rounds in 6 s")
	var refuse := {"id": "r", "on": "down", "do": [{"refuse_down": true}]}
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [refuse, _pine()], "counters": [{"id": "waves"}], "refusals": 1}), M._dummy())
	g.set_counter(SA, "waves", 3.0)
	g.set_hp(SA, -1.0)
	g.defeat_check()
	assert_bool(not bool(g.get_side_field(SA, "window_on")) and not bool(g.get_side_field(SA, "down")) and g.get_hp(SA) > 0.0).is_true()


# ---- slice E (2026-11-26): escape (Combat rule 10, Formulas I; test_engine.py t_escape) ----
static func _runner(e_art: float, fields: Dictionary = {}) -> Dictionary:
	return M._dummy(fields, [{"name": "run", "c": 0.0, "cost": 0.01, "cd": 4.0, "escape": e_art, "tags": ["escape", "movement"]}])


func test_an_escape_art_opens_one_channel_and_a_second_waits() -> void:
	var f: FightProbeAdapter = _probe(_runner(0.55), M._dummy())
	f.set_t(3000)
	f.set_art_ready(SA, 0, 3000)
	f.act(SA)
	assert_eq(int(f.get_side_field(SA, "channel_until")), 4000, "a 1 s channel")
	f.set_art_ready(SA, 0, 3000)
	f.act(SA)
	assert_eq(f.get_art_fired(SA, 0), 1, "a ready escape art waits while a channel is open")


func test_bound_fails_the_escape_with_no_draw_and_raises_escape_failed() -> void:
	var count := {"id": "c", "on": "escape_failed", "do": [{"counter": {"id": "failed", "add": 1}}]}
	var f: FightProbeAdapter = _probe(_runner(0.55, {"effects": [count], "counters": [{"id": "failed"}]}), M._dummy())
	f.set_t(3000)
	f.set_art_ready(SA, 0, 3000)
	f.act(SA)
	f.apply_status_spec(SB, SA, _spec("bound", {"dur": 2}))
	var state_before: int = f.get_rng_state()
	f.set_t(4000)
	f.escape_rolls()
	assert_bool(bool(f.get_side_field(SA, "fled"))).is_false()
	assert_eq(f.get_rng_state(), state_before, "no draw")
	assert_near(f.get_counter(SA, "failed"), 1.0, 1e-9, "escape_failed fired")


func test_a_side_at_zero_health_does_not_flee() -> void:
	var f: FightProbeAdapter = _probe(_runner(0.95), M._dummy())
	f.set_t(3000)
	f.set_art_ready(SA, 0, 3000)
	f.act(SA)
	f.set_hp(SA, 0.0)
	var state_before: int = f.get_rng_state()
	f.set_t(4000)
	f.escape_rolls()
	assert_bool(bool(f.get_side_field(SA, "fled"))).is_false()
	assert_eq(f.get_rng_state(), state_before, "no draw")


func test_a_near_certain_escape_ends_the_fight_in_flight() -> void:
	var fled: int = 0
	for seed in 10:
		var k := CombatConstants.from_game_data(game_data())
		var loader := FighterProfileLoader.new(k)
		var pa: FighterProfile = loader.from_sim_build(_runner(0.95), "a")
		var pb: FighterProfile = loader.from_sim_build(M._dummy(), "b")
		var r: FightResult = Fight.new(pa, pb, k, seed, Fight.Order.FIXED).run()
		if r.win_code() == "flight":
			fled += 1
	assert_bool(fled >= 8).override_failure_message("fled %d of 10 at p 0.95" % fled).is_true()


# ---- slice 3 (2026-11-26): qi_drained, the leech source, lost_last, charge hours (test_engine.py) ----
func test_a_drain_moves_linh_luc_and_reports_it() -> void:
	var drain := {"id": "d", "on": "hit_landed", "do": [{"burn_qi": {"share": 0.1, "of": "max", "to_self": 0.5}}]}
	var bank := {"id": "b", "on": "qi_drained", "scale": {"read": "event.amount", "per": 1}, "do": [{"counter": {"id": "catch", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [drain, bank], "counters": [{"id": "catch"}]}), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f.set_qi(SA, 0.5 * f.get_qi_max(SA))
	var q0: float = f.get_qi(SA)
	var b0: float = f.get_qi(SB)
	f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_ART))
	var moved: float = 0.1 * f.get_qi_max(SB)
	assert_near(f.get_qi(SB), b0 - moved, 1e-9)
	assert_near(f.get_qi(SA), q0 + moved / 2.0, 1e-9)
	assert_near(f.get_counter(SA, "catch"), floorf(moved / 2.0), 1e-9, "whole points banked")


func test_a_leech_heal_carries_the_source_leech() -> void:
	var count := {"id": "l", "on": "heal_restored", "filter": {"source": "leech"}, "do": [{"counter": {"id": "leeched", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [count], "counters": [{"id": "leeched"}], "leech_hp": 0.2}), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f.set_hp(SA, f.get_hp_max(SA) * 0.5)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	f.heal(SA, 10.0)
	assert_near(f.get_counter(SA, "leeched"), 1.0, 1e-9)


func test_lost_last_sums_the_window_and_the_part_since_the_last_pulse() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	f.set_t(1000)
	f.pulse(SA)
	for row in [[2000, 30.0, 5.0], [3000, 20.0, 0.0], [4000, 10.0, 2.0]]:
		f.set_hp(SA, f.get_hp(SA) - float(row[1]))
		f.set_qi(SA, f.get_qi(SA) - float(row[2]))
		f.set_t(int(row[0]))
		f.pulse(SA)
	f.set_hp(SA, f.get_hp(SA) - 7.0)
	assert_near(f.lost_last(SA, "hp", 3000), 67.0, 1e-6)
	assert_near(f.lost_last(SA, "hp", 2000), 37.0, 1e-6)


func test_charge_hours_count_distinct_hours_and_this_hour() -> void:
	var lay := {"id": "lay", "on": "fight_start", "do": [{"counter": {"id": "ring", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [lay], "counters": [{"id": "ring", "each_for": 12}]}), M._dummy())
	for tt in [1000, 2000, 6000, 11000]:
		f.set_t(tt)
		f.fire_event(SA, "fight_start", {})
	f.set_t(11500)
	assert_near(f.charge_hours(SA, "ring", false), 3.0, 1e-9, "hours 0, 1, 2")
	assert_near(f.charge_hours(SA, "ring", true), 1.0, 1e-9, "one in the current hour")


func test_burning_a_pill_smokes_its_element_once_a_fight() -> void:
	# test_engine.py t_burn_pill: smoke only (user 2026-11-26)
	var burn := {"id": "p", "on": "fight_start", "do": [{"burn_pill": {}}]}
	var count := {"id": "c", "on": "pill_burned", "scale": {"read": "event.grade", "per": 1}, "do": [{"counter": {"id": "grade", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [burn, count], "counters": [{"id": "grade"}], "pill": {"element": "fire", "grade": 2}}), M._dummy())
	f.fire_event(SA, "fight_start", {})
	assert_near(f.count_debuffs(SB, "fire"), 8.0, 1e-9, "8 Fire stacks")
	assert_near(f.get_counter(SA, "grade"), 2.0, 1e-9, "pill_burned reports grade 2")
	f.fire_event(SA, "fight_start", {})
	assert_near(f.count_debuffs(SB, "fire"), 8.0, 1e-9, "one pill a fight")
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [burn], "pill": {"element": "water", "grade": 1, "fail": 1.0}}), M._dummy())
	g.fire_event(SA, "fight_start", {})
	assert_near(g.count_debuffs(SB, "ice"), 4.0, 1e-9, "a failed Water pill still smokes, as Ice")
	var h: FightProbeAdapter = _probe(M._dummy({"effects": [burn], "pill": {"count": 0}}), M._dummy())
	h.fire_event(SA, "fight_start", {})
	assert_bool(h.get_debuffs(SB).is_empty()).is_true()


# ---- slice 4 (2026-11-26): Light, companion tags, talisman stacks held fast (test_engine.py) ----
func test_a_light_hit_lands_and_light_resistance_cuts_it() -> void:
	var lost: Array = []
	for resist in [{}, {"light": 300.0}]:
		var f: FightProbeAdapter = _probe(M._dummy({}, [{"name": "dawn", "c": 1.0, "cost": 0.05, "cd": 3.0, "element": "light", "dtype": "light"}]),
				M._dummy({"ward_pts": 0.0, "block": 0.0, "resist": resist}))
		var hp: float = f.get_hp(SB)
		f.hit(SA, SB, 1.0, "light", 0, str(Fight.KIND_ART))
		lost.append(hp - f.get_hp(SB))
	assert_bool(float(lost[0]) > 0.0 and float(lost[1]) < float(lost[0])).override_failure_message(str(lost)).is_true()


func test_a_companions_tags_ride_on_its_hits() -> void:
	var count := {"id": "c", "on": "hit_landed", "filter": {"tags": ["crane"]}, "do": [{"counter": {"id": "crane_hits", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [count], "counters": [{"id": "crane_hits"}],
			"companions": [{"c": 0.3, "dtype": "phys", "cd": 1.0, "tags": ["crane", "bird"]}, {"c": 0.3, "dtype": "phys", "cd": 1.0}]}), M._dummy())
	f.set_t(1000)
	f.set_comp_ready(SA, 0, 1000)
	f.set_comp_ready(SA, 1, 1000)
	f.act(SA)
	assert_near(f.get_counter(SA, "crane_hits"), 1.0, 1e-9)


func test_talisman_stacks_hold_through_a_cleanse_while_the_caster_has_the_effect() -> void:
	var fast := {"id": "rain", "on": "always", "do": [{"mod": {"talisman_fast": 1}}]}
	var arts := [{"name": "ink", "c": 0.01, "cost": 0.05, "cd": 3.0, "element": "fire", "debuff": [3, 10.0], "tags": ["talisman"]},
			{"name": "palm", "c": 0.01, "cost": 0.05, "cd": 3.0, "element": "wood", "debuff": [2, 10.0]}]
	for has in [true, false]:
		var f: FightProbeAdapter = _probe(M._dummy({"effects": [fast] if has else []}, arts), M._dummy({"ward_pts": 0.0, "block": 0.0}))
		f.hit(SA, SB, 0.01, "phys", 0, str(Fight.KIND_ART))
		f.hit(SA, SB, 0.01, "phys", 1, str(Fight.KIND_ART))
		f.cleanse(SB, 10)
		assert_near(f.count_debuffs(SB, "fire"), 3.0 if has else 0.0, 1e-9, "talisman stacks with the Effect: %s" % str(has))
		assert_near(f.count_debuffs(SB, "wood"), 0.0, 1e-9)


# ---- slice 5 (2026-11-26): the duel readings (Combat rule 25, Formulas L, its Example; test_engine.py) ----
func test_composed_pressing_and_the_foe_pressed_follow_the_formulas_l_example() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	assert_near(f.reading(SA, "composed"), 0.0, 1e-9, "not Composed at the start")
	f.set_t(2000)
	assert_near(f.reading(SA, "composed"), 1.0, 1e-9, "Composed from 2 s")
	f.set_t_act(SA, 3100)
	f.set_t(4000)
	assert_near(f.reading(SA, "composed") + f.reading(SA, "pressing"), 0.0, 1e-9, "neither after a damaging art")
	assert_near(f.reading(SB, "foe_pressed"), 1.0, 1e-9)
	f.set_t(4100)
	assert_near(f.reading(SB, "foe_pressed"), 0.0, 1e-9)
	f.set_t(5600)
	assert_near(f.reading(SA, "composed_time"), 0.5, 1e-9)
	f.set_t_act(SA, 6000)
	f.set_t_move(SA, 6000)
	f.set_t(6999)
	assert_near(f.reading(SA, "pressing"), 1.0, 1e-9, "Pressing after the evade")
	f.set_t(7000)
	assert_near(f.reading(SA, "pressing"), 0.0, 1e-9)
	assert_near(f.reading(SA, "since_act"), 1.0, 1e-9)


func test_a_composed_stance_and_a_field_stance_read_at_once() -> void:
	var states := [{"id": "still", "tags": ["composed"], "mods": {}}, {"id": "mist", "tags": ["field"], "mods": {}}]
	var go_still := {"id": "s", "on": "fight_start", "do": [{"state": {"set": "still"}}]}
	var go_mist := {"id": "m", "on": "pulse", "do": [{"state": {"set": "mist"}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"states": states, "effects": [go_still, go_mist]}), M._dummy())
	f.set_t(1000)
	f.set_t_act(SA, 1000)
	f.fire_event(SA, "fight_start", {})
	f.set_t(1500)
	assert_near(f.reading(SA, "composed"), 1.0, 1e-9)
	assert_near(f.reading(SA, "composed_time"), 0.5, 1e-9)
	f.fire_event(SA, "pulse", {})
	assert_near(f.reading(SA, "field_up"), 1.0, 1e-9)


func test_broken_and_wounded_fire_once_on_the_crossing() -> void:
	var on_b := {"id": "b", "on": "broken", "do": [{"counter": {"id": "brk", "add": 1}}]}
	var on_w := {"id": "w", "on": "wounded", "do": [{"counter": {"id": "wnd", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [on_b], "counters": [{"id": "brk"}]}),
			M._dummy({"effects": [on_w], "counters": [{"id": "wnd"}], "ward_pts": 0.0, "block": 0.0}))
	f.set_hp(SB, 0.3 * f.get_hp_max(SB))
	f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_ART))
	assert_near(f.get_counter(SA, "brk"), 0.0, 1e-9, "above 25 %: nothing")
	f.set_hp(SB, 0.26 * f.get_hp_max(SB))
	f.hit(SA, SB, 2.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(f.get_counter(SA, "brk"), 1.0, 1e-9, "A has Broken B")
	assert_near(f.get_counter(SB, "wnd"), 1.0, 1e-9, "B is Wounded")
	assert_near(f.reading(SA, "broken") + f.reading(SB, "wounded"), 2.0, 1e-9)
	f.set_hp(SB, 0.1 * f.get_hp_max(SB))
	f.hit(SA, SB, 0.01, "phys", -1, str(Fight.KIND_ART))
	assert_near(f.get_counter(SA, "brk"), 1.0, 1e-9, "once a fight")


# ---- slice 6 (2026-11-26): item sets (Item Database rule 22, Formulas J; test_engine.py t_item_sets) ----
static func _set_ids(bfc: BuildFileCompiler, items: Array) -> Array:
	var d: Dictionary = bfc.compile({"name": "t", "realm": "luyen_khi", "layers": [0, 0, 0, 0, 0], "arts": [], "items": items})
	var out: Array = []
	for e in d.get("effects", []):
		if str(e.get("id", "")).begins_with("set:"):
			out.append(str(e.id))
	return out


func test_a_set_pays_its_modifiers_at_two_pieces_and_its_effect_at_the_full_set() -> void:
	var gd := game_data()
	var old: Dictionary = gd.file("items_sets")
	var names: Array = (gd.file("combat_library").items as Dictionary).keys()
	names.sort()
	var pieces: Array = names.slice(0, 3)
	gd.registry.set_file("items_sets", {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "trio", "name": "Trio",
			"pieces": pieces, "bonuses": [{"pieces": 2, "modifiers": [{"key": "attack_pct", "value": 10, "scope": []}]},
			{"pieces": 3, "effect": "Trio Whole", "record": {"id": "x", "on": "always", "do": [{"mod": {"block": 5}}]}}]}]})
	var bfc := BuildFileCompiler.new(gd)
	gd.registry.set_file("items_sets", old)
	assert_eq(_set_ids(bfc, pieces.slice(0, 1)), [], "one piece: nothing")
	assert_eq(_set_ids(bfc, pieces.slice(0, 2)), ["set:trio"], "two pieces: the modifiers only")
	assert_eq(_set_ids(bfc, pieces), ["set:trio", "set:trio:full"], "the full set: both")
	assert_eq(_set_ids(bfc, [pieces[0], pieces[0]]), [], "two records of one piece count once")


func test_a_full_set_naming_a_library_effect_runs_its_record() -> void:
	# ADR-0009 (2026-11-26): the world-depth set Effects live in combat_effects.json under their names (test_engine.py)
	var gd := game_data()
	var old: Dictionary = gd.file("items_sets")
	var names: Array = (gd.file("combat_library").items as Dictionary).keys()
	names.sort()
	var pieces: Array = names.slice(0, 2)
	gd.registry.set_file("items_sets", {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "duo", "name": "Duo",
			"pieces": pieces, "bonuses": [{"pieces": 2, "effect": "Rime Lock (Sương Tỏa)"}]}]})
	var bfc := BuildFileCompiler.new(gd)
	gd.registry.set_file("items_sets", old)
	var d: Dictionary = bfc.compile({"name": "t", "realm": "luyen_khi", "layers": [0, 0, 0, 0, 0], "arts": [], "items": pieces})
	var ids: Array = []
	for e in d.get("effects", []):
		ids.append(str(e.get("id", "")))
	assert_bool(ids.has("eff:Rime Lock")).override_failure_message(str(ids)).is_true()


# ---- slice 7 (2026-11-26): kept request tags read as tag.<name> (Combat rule 12, AC-CB-104) ----
func test_a_rule_reads_a_kept_request_tag() -> void:
	var trib := {"id": "t", "on": "always", "if": [{"read": "tag.tribulation", "op": ">=", "value": 1}], "do": [{"mod": {"block": 7}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [trib]}), M._dummy())
	assert_near(f.m(SA, "block"), 0.0, 1e-9, "no tag: nothing")
	f.set_tags(["tribulation"])
	assert_near(f.m(SA, "block"), 7.0, 1e-9, "tribulation kept: the rule sees it")


# ---- slice 8a (2026-11-26): the art-format words, part one (test_engine.py t_vocab_8a) ----
func test_a_burn_laid_on_yourself_ticks_on_you_and_raises_tick_taken() -> void:
	var burn := {"id": "vent", "on": "fight_start", "do": [{"stacks": {"el": "fire", "n": 10, "for": 6, "side": "own", "kind": "debuff"}}]}
	var count := {"id": "c", "on": "tick_taken", "do": [{"counter": {"id": "taken", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [burn, count], "counters": [{"id": "taken"}]}), M._dummy())
	f.fire_event(SA, "fight_start", {})
	assert_near(f.count_debuffs(SA, "fire"), 10.0, 1e-9)
	assert_bool(f.get_buffs(SA).is_empty()).is_true()
	f.set_t(1000)
	f.pulse(SA)
	assert_near(f.get_counter(SA, "taken"), 1.0, 1e-9, "tick_taken on the side it lands on")


func test_a_free_hit_that_passes_shields_reaches_health() -> void:
	var lost: Array = []
	for ps in [false, true]:
		var hit := {"id": "h", "on": "fight_start", "do": [{"free_hit": {"c": 1.0, "pass_shields": ps}}]}
		var f: FightProbeAdapter = _probe(M._dummy({"effects": [hit]}), M._dummy({"ward_pts": 0.0, "block": 0.0,
				"shields": [{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}]}))
		f.set_shield_left(SB, 0, 1e9)
		var hp: float = f.get_hp(SB)
		f.fire_event(SA, "fight_start", {})
		lost.append(hp - f.get_hp(SB))
	assert_bool(float(lost[0]) == 0.0 and float(lost[1]) > 0.0).override_failure_message(str(lost)).is_true()


func test_tech_layer_counted_curses_not_art_id_and_the_last_art_of_an_element() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"tech_layers": {"withered-branch": 9}}), M._dummy())
	var r := EffectDef.ReadDef.new()
	r.side = 0
	r.key = "tech_layer"
	r.param = "withered-branch"
	assert_near(f.eval_read(SA, r), 9.0, 1e-9, "own.tech_layer")
	assert_bool(f.matches({"not_art_id": "thorn"}, {"art_id": "thorn"})).is_false()
	assert_bool(f.matches({"not_art_id": "thorn"}, {"art_id": "x"})).is_true()
	var count := {"id": "bw", "on": "always", "do": [{"mod": {"counted_curse_per": 5, "element": "ice"}}]}
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [count]}), M._dummy())
	g.add_stacks(SA, SB, "ice", 12.0, 10.0, false)
	assert_eq(g.counted_curses(SA, SB), 2, "12 Ice stacks count as 2 curses")
	assert_eq(g.counted_curses(SB, SB), 0)
	var again := {"id": "x", "on": "fight_start", "do": [{"fire_art": {"which": "last", "filter": {"element": "metal"}, "share": 0.6}}]}
	var h: FightProbeAdapter = _probe(M._dummy({"effects": [again]}, [{"name": "metal-cut", "c": 1.0, "cost": 0.01, "cd": 2.0, "element": "metal"},
			{"name": "fire-cut", "c": 1.0, "cost": 0.01, "cd": 2.0, "element": "fire"}]), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	h.set_fire_log(SA, [[0, "metal-cut", [], ""], [1, "fire-cut", [], ""]])
	var hp: float = h.get_hp(SB)
	h.fire_event(SA, "fight_start", {})
	assert_bool(h.get_hp(SB) < hp).override_failure_message("the last Metal art fires again").is_true()


func test_root_gates_read_the_builds_purity() -> void:
	# requires.root_has / root_lacks (2026-11-26; Bronze Answers, Dawn Call; test_engine.py t_root_gates)
	assert_eq(BuildFileCompiler._root_gate({"root_lacks": "thunder"}, {"metal": 40.0}), "")
	assert_eq(BuildFileCompiler._root_gate({"root_lacks": "thunder"}, {"metal": 40.0, "thunder": 20.0}), "needs a root without thunder")
	assert_eq(BuildFileCompiler._root_gate({"root_has": "light"}, {"light": 30.0}), "")
	assert_eq(BuildFileCompiler._root_gate({"root_has": "light"}, {"fire": 30.0}), "needs a root with light")
	assert_eq(BuildFileCompiler._root_gate({}, {}), "")


func test_move_own_debuffs_pays_per_stack_and_stops_at_the_first_it_cannot_pay() -> void:
	# Move the Sickness (2026-11-26; test_engine.py t_move_own_debuffs)
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	f.add_stacks(SB, SA, "fire", 3.0, 8.0, false)
	f.set_t(1000)
	f.add_stacks(SB, SA, "wood", 4.0, 8.0, false)
	var sun := _spec("sundered")
	sun.stacks = 2.0   # a spec's stacks are its own field, not an extra
	f.apply_status_spec(SB, SA, sun)
	f.set_qi(SA, f.get_qi_max(SA))
	f.move_own_debuffs(SA, 0.005)
	assert_near(f.count_debuffs(SB, "fire") + f.count_debuffs(SB, "wood"), 7.0, 1e-9)
	assert_eq(int(f.get_debuff_batch(SB, 0)["src_idx"]), 0, "moved as A's own")
	assert_eq(int(f.get_debuff_batch(SB, 0)["until"]), 8000, "with the time it had left")
	assert_near(f.get_status_stacks(SB, "sundered"), 2.0, 1e-9)
	assert_bool(f.has_status(SA, "sundered")).is_false()
	assert_near(f.get_qi(SA), f.get_qi_max(SA) * (1.0 - 9 * 0.005), 1e-9)
	var g: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	g.add_stacks(SB, SA, "fire", 3.0, 8.0, false)
	g.set_t(1000)
	g.add_stacks(SB, SA, "wood", 4.0, 8.0, false)
	g.set_qi(SA, g.get_qi_max(SA) * 0.005 * 5)
	g.move_own_debuffs(SA, 0.005)
	assert_near(g.count_debuffs(SB, "wood"), 2.0, 1e-9, "stops partway through the Wood")
	assert_near(g.count_debuffs(SA, "wood"), 2.0, 1e-9)


func test_spending_or_setting_charges_removes_them() -> void:
	# regression (2026-11-26): a negative add or a set on an each_for counter did nothing (test_engine.py t_spend_charges)
	var spend := {"id": "sp", "on": "fight_start", "do": [{"counter": {"id": "seal", "add": -2}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "seal", "each_for": 10}], "effects": [spend]}), M._dummy())
	f.set_t(1000)
	f.set_counter_times(SA, "seal", [11000, 12000, 13000, 14000])
	f.fire_event(SA, "fight_start", {})
	assert_eq(Array(f.get_counter_times(SA, "seal")), [13000, 14000], "the 2 nearest their end go")
	var keep := {"id": "kp", "on": "fight_start", "do": [{"counter": {"id": "seal", "set": 1}}]}
	var g: FightProbeAdapter = _probe(M._dummy({"counters": [{"id": "seal", "each_for": 10}], "effects": [keep]}), M._dummy())
	g.set_t(1000)
	g.set_counter_times(SA, "seal", [11000, 12000, 13000])
	g.fire_event(SA, "fight_start", {})
	assert_eq(Array(g.get_counter_times(SA, "seal")), [13000], "set 1 keeps the newest")


func test_kept_meter_counts_without_a_draw_and_reports_its_end_value() -> void:
	# Playing Past the Break (2026-11-26; test_engine.py t_kept_meter): 0.6 + 0.3 fails, then succeeds and keeps 0.2
	var att := {"id": "eighth", "on": "fight_start", "do": [{"meter": {"id": "brk", "success": [{"gain_qi": {"share": 0.1}}],
		"failure": [{"stacks": {"el": "fire", "n": 1, "for": 5, "side": "own", "kind": "debuff"}}]}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [att], "meters": {"brk": {"start": 0.6, "p": 0.3}}}), M._dummy())
	f.fire_event(SA, "fight_start", {})
	assert_eq(int(f.get_meters(SA)["brk"]), 900, "a failed attempt keeps its count")
	assert_near(f.count_debuffs(SA, "fire"), 1.0, 1e-9, "the failure ran")
	f.fire_event(SA, "fight_start", {})
	assert_eq(int(f.get_meters(SA)["brk"]), 200, "at 1 it succeeds and 1 comes off")
	assert_near(float(f.get_end_meters(SA)["brk"]), 0.2, 1e-9, "the end reports the value for the life state")
	var g: FightProbeAdapter = _probe(M._dummy({"effects": [att]}), M._dummy())
	g.fire_event(SA, "fight_start", {})
	assert_bool(g.get_meters(SA).is_empty()).is_true()
	assert_near(g.count_debuffs(SA, "fire"), 0.0, 1e-9, "without the meter no attempt is made")


# ---- Stage 6, Băng Tâm Các (2026-11-26): W1-W4 (Effects GDD rules 5-6; test_engine.py, same names) ----
func test_stance_ward_grows_soaks_holds_and_releases() -> void:
	# test_engine.py t_stance_ward
	var grow := {"id": "g", "on": "fight_start", "do": [{"ward_grow": {"share": 0.10, "of": "hp"}}]}
	var refill := {"id": "r", "on": "pulse", "do": [{"ward_grow": {"share": 1.0, "of": "peak"}}]}
	var past := {"id": "p", "on": "kill", "do": [{"ward_grow": {"share": 0.5, "of": "peak", "past_peak": true}}]}
	var hold := {"id": "h", "on": "evaded", "do": [{"mod": {"ward_fixed": 1, "for": 3}}]}
	var rel := {"id": "x", "on": "art_fired", "do": [{"release_ward": {"dtype": "cold", "more_per_stack": 0.04, "consume": "ice"}}]}
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0,
			"effects": [_soak_counter(), grow, refill, past, hold, rel], "counters": [{"id": "soak"}]}))
	f.fire_event(SB, "fight_start", {})
	assert_near(f.get_sward(SB), 0.10 * f.get_hp_max(SB), 1e-6, "grow by a share of health")
	f.defend(SA, SB, 0.02 * f.get_hp_max(SB), "cold", -1, false)
	assert_bool(f.get_sward(SB) < 0.10 * f.get_hp_max(SB)).override_failure_message("the ward soaked").is_true()
	assert_near(f.get_counter(SB, "soak"), 1.0, 1e-9, "ward_absorbed raised")
	f.fire_event(SB, "pulse", {})
	assert_near(f.get_sward(SB), 0.10 * f.get_hp_max(SB), 1e-6, "a refill stops at the peak")
	f.fire_event(SB, "kill", {})
	assert_near(float(f.get_side_field(SB, "sward_peak")) / f.get_hp_max(SB), 0.15, 1e-6, "past_peak moves the peak")
	f.fire_event(SB, "evaded", {})
	var before: float = f.get_sward(SB)
	f.defend(SA, SB, 0.02 * f.get_hp_max(SB), "cold", -1, false)
	assert_near(f.get_sward(SB), before, 1e-9, "a held ward loses nothing")
	f.add_stacks(SB, SA, "ice", 4, 8.0, false)
	var hp_a: float = f.get_hp(SA)
	f.fire_event(SB, "art_fired", {})
	assert_near(f.get_sward(SB), 0.0, 1e-9, "the ward ends")
	assert_near(f.count_debuffs(SA, "ice"), 0.0, 1e-9, "the Ice is consumed")
	assert_bool(f.get_hp(SA) < hp_a).override_failure_message("the foe is hit").is_true()


func test_a_reflected_soul_art_hurts_only_its_caster() -> void:
	# test_engine.py t_soul_reflect
	var charge := {"id": "m", "on": "fight_start", "do": [{"mod": {"soul_reflect": 1}}]}
	var seen := {"id": "st", "on": "soul_taken", "do": [{"counter": {"id": "n", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({}, [{"name": "gaze", "c": 0.0, "cost": 0.03, "cd": 3.0, "soul_pct": 0.05}]),
			M._dummy({"effects": [charge, seen], "counters": [{"id": "n"}]}))
	f.fire_event(SB, "fight_start", {})
	var hp_a: float = f.get_hp(SA)
	var hp_b: float = f.get_hp(SB)
	f.soul_hit(SA, SB, 0)
	assert_near(f.get_hp(SB), hp_b, 1e-9, "no harm to the reflector")
	assert_bool(f.get_hp(SA) < hp_a).override_failure_message("the caster takes Cold").is_true()
	assert_near(f.get_counter(SB, "n"), 1.0, 1e-9, "soul_taken on the reflector")
	f.soul_hit(SA, SB, 0)
	assert_bool(f.get_hp(SB) < hp_b).override_failure_message("the charge is spent").is_true()
	assert_near(f.get_counter(SB, "n"), 2.0, 1e-9, "soul_taken again")


func test_a_reflected_curse_lands_on_its_caster_without_bouncing() -> void:
	# test_engine.py t_curse_reflect (A Fair Copy, 2026-11-28)
	var charge := {"id": "m", "on": "fight_start", "do": [{"mod": {"curse_reflect": 1}}]}
	var seen_a := {"id": "sa", "on": "status_applied", "do": [{"counter": {"id": "app", "add": 1}}]}
	var seen_b := {"id": "sb", "on": "status_applied", "do": [{"counter": {"id": "app", "add": 1}}]}
	var f: FightProbeAdapter = _probe(
			M._dummy({"effects": [seen_a], "counters": [{"id": "app"}]}),
			M._dummy({"effects": [charge, seen_b], "counters": [{"id": "app"}]}))
	f.fire_event(SB, "fight_start", {})
	var hb := _spec("heavy_breath")
	hb.extra["dur"] = 3
	f.apply_status_spec(SA, SB, hb)
	assert_false(f.has_status(SB, "heavy_breath"), "reflected curse does not land on reflector")
	assert_true(f.has_status(SA, "heavy_breath"), "reflected curse lands on caster")
	assert_eq(int((f.get_statuses(SA)["heavy_breath"] as Dictionary)["src_idx"]), 1, "src is reflector (B)")
	assert_near(f.get_counter(SB, "app"), 1.0, 1e-9, "status_applied fires on reflector")
	assert_near(f.get_counter(SA, "app"), 0.0, 1e-9, "status_applied does not fire on original caster")
	var su := _spec("sundered")
	su.extra["dur"] = 3
	f.apply_status_spec(SA, SB, su)
	assert_true(f.has_status(SB, "sundered"), "charge spent: second curse lands on B")
	assert_eq(int((f.get_statuses(SB)["sundered"] as Dictionary)["src_idx"]), 0, "second curse src is A")

	# Non-curse tick (bleed) and self-curse do not consume charge
	var g: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [charge]}))
	g.fire_event(SB, "fight_start", {})
	var bl := _spec("bleed")
	bl.stacks = 2
	g.apply_status_spec(SA, SB, bl)
	assert_true(g.has_status(SB, "bleed") and not g.has_status(SA, "bleed"), "tick lands normally on B")
	assert_eq(g.get_curse_charges(SB).size(), 1, "tick does not spend curse_reflect charge")
	g.apply_status_spec(SB, SB, su)
	assert_true(g.has_status(SB, "sundered"), "self-curse lands on B")
	assert_eq(g.get_curse_charges(SB).size(), 1, "self-curse does not spend curse_reflect charge")

	# Mutual curse_reflect does not bounce back; A keeps its charge
	var h: FightProbeAdapter = _probe(M._dummy({"effects": [charge]}), M._dummy({"effects": [charge]}))
	h.fire_event(SA, "fight_start", {})
	h.fire_event(SB, "fight_start", {})
	h.apply_status_spec(SA, SB, hb)
	assert_true(h.has_status(SA, "heavy_breath") and not h.has_status(SB, "heavy_breath"), "mutual reflect lands once on A")
	assert_eq([h.get_curse_charges(SB).size(), h.get_curse_charges(SA).size()], [0, 1], "B spends charge, A keeps charge")

	# Timed curse_reflect charge expires after `for` seconds
	var timed := {"id": "mt", "on": "fight_start", "do": [{"mod": {"curse_reflect": 1, "for": 2.0}}]}
	var tm: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [timed]}))
	tm.fire_event(SB, "fight_start", {})
	tm.set_t(2000)
	tm.apply_status_spec(SA, SB, su)
	assert_true(tm.has_status(SB, "sundered") and not tm.has_status(SA, "sundered"), "expired charge does not reflect")
	assert_eq(tm.get_curse_charges(SB).size(), 0, "expired charge pruned")


func test_a_granted_decoy_takes_the_hit_and_raises_decoy_struck() -> void:
	# test_engine.py t_decoy_struck
	var grant := {"id": "g", "on": "art_fired", "do": [{"decoy": {"n": 1}}]}
	var struck := {"id": "d", "on": "decoy_struck", "do": [{"stacks": {"el": "ice", "n": 2, "for": 8, "side": "foe"}}]}
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [grant, struck]}))
	f.fire_event(SB, "art_fired", {})
	var hp_b: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "cold", -1, str(Fight.KIND_BASIC))
	assert_near(f.get_hp(SB), hp_b, 1e-9, "the decoy takes the hit")
	assert_eq(f.get_decoys(SB), 0, "the decoy is spent")
	assert_near(f.count_debuffs(SA, "ice"), 2.0, 1e-9, "2 Ice stacks on the striker")


func test_live_stack_dur_doubles_ice_while_the_ward_holds() -> void:
	# test_engine.py t_live_stack_dur
	var md := {"id": "md", "on": "always", "if": [{"read": "own.ward_share", "op": ">", "value": 0}],
		"do": [{"mod": {"stack_dur": 100, "element": "ice", "kind": "debuff"}}]}
	var grow := {"id": "g", "on": "fight_start", "do": [{"ward_grow": {"share": 0.1, "of": "hp"}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [md, grow]}), M._dummy())
	f.add_stacks(SA, SB, "ice", 1, 4.0, false)
	var plain: int = int((f.get_debuffs(SB)[-1] as Dictionary)["until"]) - f.get_t()
	f.fire_event(SA, "fight_start", {})
	f.add_stacks(SA, SB, "ice", 1, 4.0, false)
	assert_eq(int((f.get_debuffs(SB)[-1] as Dictionary)["until"]) - f.get_t(), 2 * plain, "Ice laid while the ward holds lasts twice as long")
	f.add_stacks(SA, SB, "fire", 1, 4.0, false)
	assert_eq(int((f.get_debuffs(SB)[-1] as Dictionary)["until"]) - f.get_t(), plain, "another element keeps its time")


# ---- Stage 6 b01 (2026-11-27): curse_fast, heal_overflow, technique-effects, carried-meter, partial-set Effects ----
func test_curse_fast_holds_curses_through_cleanse_until_expiry() -> void:
	# test_engine.py t_curse_fast
	var fast := {"id": "ss", "on": "always", "if": [{"read": "foe.debuff.earth", "op": ">=", "value": 1}],
		"do": [{"mod": {"curse_fast": 1}}]}
	var cl_one := {"id": "c1", "on": "fight_start", "do": [{"cleanse": {"status": "heavy_breath"}}]}
	var cl_all := {"id": "c2", "on": "kill", "do": [{"cleanse": {"curses": 2}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [fast]}), M._dummy({"effects": [cl_one, cl_all]}))
	f.add_stacks(SA, SB, "earth", 1.0, 10.0, false)
	var hb := _spec("heavy_breath")
	hb.extra["dur"] = 3
	f.apply_status_spec(SA, SB, hb)
	f.clear_debuffs(SB)
	var su := _spec("sundered")
	su.extra["dur"] = 3
	f.apply_status_spec(SA, SB, su)
	f.fire_event(SB, "fight_start", {})
	assert_bool(f.has_status(SB, "heavy_breath")).override_failure_message("named cleanse skips fast curse").is_true()
	f.fire_event(SB, "kill", {})
	assert_bool(f.has_status(SB, "heavy_breath")).override_failure_message("curses cleanse keeps fast curse").is_true()
	assert_bool(f.has_status(SB, "sundered")).override_failure_message("curses cleanse removes non-fast curse").is_false()
	f.set_t(3000)
	f.pulse(SB)
	assert_bool(f.has_status(SB, "heavy_breath")).override_failure_message("fast curse expires on time").is_false()


func test_heal_overflow_fires_on_full_hp_and_partial_overshoot_without_waking_heal_restored() -> void:
	# test_engine.py t_heal_overflow
	var rest := {"id": "r", "on": "heal_restored", "do": [{"counter": {"id": "restored", "add": 1}}]}
	var over := {"id": "o", "on": "heal_overflow", "scale": {"read": "event.share", "per": 0.05, "floor": false},
		"do": [{"counter": {"id": "ov", "add": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy({"effects": [rest, over], "counters": [{"id": "restored"}, {"id": "ov"}]}), M._dummy())
	f.set_hp(SA, f.get_hp_max(SA))
	f.heal(SA, 0.10 * f.get_hp_max(SA), "regen")
	assert_near(f.get_counter(SA, "restored"), 0.0, 1e-9, "full HP does not fire heal_restored")
	assert_near(f.get_counter(SA, "ov"), 2.0, 1e-6, "full HP fires heal_overflow with share")
	f.set_hp(SA, 0.95 * f.get_hp_max(SA))
	f.heal(SA, 0.10 * f.get_hp_max(SA))
	assert_near(f.get_counter(SA, "restored"), 1.0, 1e-9, "partial overshoot fires heal_restored")
	assert_near(f.get_counter(SA, "ov"), 3.0, 1e-6, "partial overshoot fires heal_overflow for excess")
	f.set_hp(SA, 0.50 * f.get_hp_max(SA))
	f.heal(SA, 0.10 * f.get_hp_max(SA))
	assert_near(f.get_counter(SA, "restored"), 2.0, 1e-9, "under-cap heal fires heal_restored")
	assert_near(f.get_counter(SA, "ov"), 3.0, 1e-6, "under-cap heal does not fire heal_overflow")


func test_technique_effects_attach_by_unlock_layer_and_merge_counters() -> void:
	# test_engine.py t_technique_effects
	var gd := game_data()
	var old_eff: Dictionary = gd.file("combat_effects")
	var patched: Dictionary = old_eff.duplicate(true)
	patched.effects["_T Passive Art"] = {
		"counters": [{"id": "_t_p_cnt"}],
		"records": [{"id": "eff:_T Passive Art", "on": "pulse", "do": [{"counter": {"id": "_t_p_cnt", "add": 1}}]}],
	}
	gd.registry.set_file("combat_effects", patched)
	var db := WorldDB.new()
	var c := TestFixtures.character({"tho": 60}, 50, 1)
	var manual := {"tech_id": "_t_passive_canon", "name": "Test Canon", "tier": 2, "tech_kind": "main",
		"names": ["tho"], "layers": 12, "bonuses": [], "passives": [], "abilities": [],
		"effects": [{"name": "_T Passive Art (Thử)", "unlock_layer": 4, "passive_art": true}],
		"seal_clusters": [], "origin": "authored"}
	CongPhap.learn(c, manual)
	c.main_tech = "_t_passive_canon"
	c.techniques["_t_passive_canon"].layer = 3
	var d3: Dictionary = FighterCompiler.character_build_file(c, gd, db, StatSheet.build(c, gd, db, null))
	assert_false(d3.has("tech_effects"), "below unlock_layer: no tech_effects")
	c.techniques["_t_passive_canon"].layer = 4
	var d4: Dictionary = FighterCompiler.character_build_file(c, gd, db, StatSheet.build(c, gd, db, null))
	assert_eq(d4.get("tech_layers", {}).get("_t_passive_canon", 0), 4, "tech_layers carries layer 4")
	var p: FighterProfile = FighterCompiler.compile(c, gd, db, StatSheet.build(c, gd, db, null))
	gd.registry.set_file("combat_effects", old_eff)
	assert_true(p != null, "compiles")
	assert_true(p.effects.any(func(e): return e.id == "eff:_T Passive Art"), "technique Effect attached at layer 4")
	assert_true(p.counter_def.has("_t_p_cnt"), "technique Effect counter merged")


func test_carried_meter_seeds_playing_past_the_break_and_persists_on_character() -> void:
	# test_engine.py t_carried_meter
	var gd := game_data()
	var old_eff: Dictionary = gd.file("combat_effects")
	var patched: Dictionary = old_eff.duplicate(true)
	patched.effects["Playing Past the Break"] = {
		"records": [{"id": "eff:Playing Past the Break", "on": "fight_start",
			"do": [{"meter": {"id": "playing_past_the_break", "success": [{"gain_qi": {"share": 0.1}}], "failure": []}}]}],
	}
	gd.registry.set_file("combat_effects", patched)
	var db := WorldDB.new()
	var c := TestFixtures.character({"hoa": 60}, 50, 1)
	c.thien_phu["than_hon"] = 80
	c.thien_phu["khi_van"] = 40
	c.fight_meters["playing_past_the_break"] = 0.7
	var roundtrip := Character.from_dict(c.to_dict())
	assert_near(float(roundtrip.fight_meters.get("playing_past_the_break", -1.0)), 0.7, 1e-9, "fight_meters round-trips")
	var manual := {"tech_id": "shao-remnant-score", "name": "Shao", "tier": 2, "tech_kind": "secret",
		"names": ["hoa"], "layers": 12, "bonuses": [], "passives": [], "abilities": [],
		"effects": [{"name": "Playing Past the Break", "unlock_layer": 1}],
		"seal_clusters": [], "origin": "authored"}
	CongPhap.learn(roundtrip, manual)
	roundtrip.aux_tech[0] = "shao-remnant-score"
	var d: Dictionary = FighterCompiler.character_build_file(roundtrip, gd, db, StatSheet.build(roundtrip, gd, db, null))
	var m: Dictionary = d.get("meters", {}).get("playing_past_the_break", {})
	assert_near(float(m.get("start", -1.0)), 0.7, 1e-9, "saved start value seeded")
	assert_near(float(m.get("p", -1.0)), 0.3, 1e-9, "p = (than_hon + khi_van) / 400")
	var p: FighterProfile = FighterCompiler.compile(roundtrip, gd, db, StatSheet.build(roundtrip, gd, db, null))
	gd.registry.set_file("combat_effects", old_eff)
	var f := FightProbeAdapter.create(p, FighterCompiler.from_data("typical", 1, gd), CombatConstants.from_game_data(gd), 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	f.fire_event(SA, "fight_start", {})
	roundtrip.save_fight_meters(f.get_end_meters(SA))
	assert_near(float(roundtrip.fight_meters.get("playing_past_the_break", -1.0)), 0.0, 1e-9, "0.7 + 0.3 succeeds and persists 0.0")


func test_partial_set_bonus_runs_its_effect_at_its_piece_threshold() -> void:
	# test_engine.py t_partial_set_effect (tung_dao td-cold-ford-charge 2pc Hold the Quay on a 3pc set)
	var gd := game_data()
	var old: Dictionary = gd.file("items_sets")
	var names: Array = (gd.file("combat_library").items as Dictionary).keys()
	names.sort()
	var pieces: Array = names.slice(0, 3)
	gd.registry.set_file("items_sets", {"constants": {"set_bonus_min_pieces": 2}, "sets": [{"id": "charge", "name": "Charge",
			"pieces": pieces, "bonuses": [{"pieces": 2, "modifiers": [{"key": "attack_pct", "value": 8, "scope": []}],
				"effect": "Rime Lock (Sương Tỏa)"},
			{"pieces": 3, "effect": "Full Charge", "record": {"id": "x", "on": "always", "do": [{"mod": {"block": 5}}]}}]}]})
	var bfc := BuildFileCompiler.new(gd)
	gd.registry.set_file("items_sets", old)
	var d2: Dictionary = bfc.compile({"name": "t", "realm": "luyen_khi", "layers": [0, 0, 0, 0, 0], "arts": [], "items": pieces.slice(0, 2)})
	var ids2: Array = d2.get("effects", []).map(func(e): return str(e.get("id", "")))
	assert_true(ids2.has("set:charge") and ids2.has("eff:Rime Lock") and not ids2.has("set:charge:full"),
			"2 of 3 pieces run 2pc modifiers and 2pc Effect only: %s" % str(ids2))
	var d3: Dictionary = bfc.compile({"name": "t", "realm": "luyen_khi", "layers": [0, 0, 0, 0, 0], "arts": [], "items": pieces})
	var ids3: Array = d3.get("effects", []).map(func(e): return str(e.get("id", "")))
	assert_true(ids3.has("set:charge") and ids3.has("eff:Rime Lock") and ids3.has("set:charge:full"),
			"3 of 3 pieces run both Effects: %s" % str(ids3))


func test_foe_counter_compiles_without_own_counter_warning_and_triggers() -> void:
	# test_engine.py t_foe_counter_read_and_write (Stage 6 b04 van_hac)
	var k := CombatConstants.from_game_data(game_data())
	var loader := FighterProfileLoader.new(k)
	var add_res := {"id": "add-res", "on": "pulse", "do": [{"counter": {"id": "resonance", "side": "foe", "add": 1}}]}
	var fire_res := {"id": "fire-res", "on": "pulse",
		"if": [{"read": "foe.counter.resonance", "op": ">=", "value": 2}],
		"do": [{"counter": {"id": "triggered", "add": 1}}]}
	var d_a: Dictionary = M._dummy({"effects": [add_res, fire_res], "counters": [{"id": "triggered"}]})
	var p_a: FighterProfile = loader.from_sim_build(d_a, "foe_counter_a")
	assert_true(loader.errors.is_empty(), "no errors: %s" % "; ".join(loader.errors))
	assert_true(loader.warnings.is_empty(), "foe.counter.* does not warn about own counters: %s" % "; ".join(loader.warnings))
	var f := FightProbeAdapter.create(p_a, loader.from_sim_build(M._dummy(), "foe_counter_b"), k, 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	f.pulse(SA)
	assert_near(f.get_counter(SB, "resonance"), 1.0, 1e-9, "resonance 1 after 1st pulse")
	assert_near(f.get_counter(SA, "triggered"), 0.0, 1e-9, "not triggered at 1")
	f.pulse(SA)
	assert_near(f.get_counter(SB, "resonance"), 2.0, 1e-9, "resonance 2 after 2nd pulse")
	assert_near(f.get_counter(SA, "triggered"), 1.0, 1e-9, "triggered at 2")


func test_bleed_and_bow_scopes_compile_and_apply_to_matching_tags_only() -> void:
	# test_engine.py t_lint_bleed_and_bow_scopes (Stage 6 b05 da_quang & tuan_tung)
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	var loader := FighterProfileLoader.new(k)
	var inp := {
		"name": "b05_scopes", "realm": 1, "layers": [0, 0, 0, 0, 0],
		"arts": [
			{"id": "bow-shot", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "", "kind": "phys", "tags": ["physical", "bow"]},
			{"id": "sabre-bleed", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "fire", "kind": "elem", "tags": ["fire", "sabre", "bleed"]},
			{"id": "plain-cut", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "", "kind": "phys", "tags": ["physical"]},
		],
		"modifiers": [
			{"key": "attack_pct", "value": 25.0, "scope": ["bow"]},
			{"key": "crit_damage_pct", "value": 20.0, "scope": ["bow"]},
			{"key": "status_duration_pct", "value": 50.0, "scope": ["bleed"]},
			{"key": "attack_pct", "value": 10.0, "scope": ["bleed"]},
		],
	}
	var rec: Dictionary = bfc.compile(inp)
	assert_true(bfc.errors.is_empty(), "compiles: %s" % "; ".join(bfc.errors))
	assert_true(bfc.unmodelled.is_empty(), "no unmodelled lines: %s" % "; ".join(bfc.unmodelled))
	var p: FighterProfile = loader.from_sim_build(rec, "b05_scopes")
	assert_true(p != null and loader.errors.is_empty(), "loads: %s" % "; ".join(loader.errors))
	var f := FightProbeAdapter.create(p, FighterCompiler.from_data("typical", 1, gd), k, 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	assert_near(f.m(SA, "L1", p.arts[0].ctx), 25.0, 1e-9, "bow scope matches bow art")
	assert_near(f.m(SA, "crit_mult", p.arts[0].ctx), 20.0, 1e-9, "bow scope crit_mult matches bow art")
	assert_near(f.m(SA, "L1", p.arts[1].ctx), 10.0, 1e-9, "bleed scope matches bleed art")
	assert_near(f.m(SA, "L1", p.arts[2].ctx), 0.0, 1e-9, "neither scope leaks to plain art")
	var bleed_spec := StatusSpec.new()
	bleed_spec.id = "bleed"
	bleed_spec.stacks = 1.0
	f.apply_status_spec(SA, SB, bleed_spec)
	assert_eq(f.get_status_until(SB, "bleed"), 6000, "status_duration_pct [bleed] extends 4s bleed to 6s")


func test_song_scope_compiles_and_applies_to_matching_tags_only() -> void:
	# test_engine.py t_lint_song_scope (Stage 6 b06 hermits-sages & demonic)
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	var loader := FighterProfileLoader.new(k)
	var inp := {
		"name": "b06_song_scope", "realm": 1, "layers": [0, 0, 0, 0, 0],
		"arts": [
			{"id": "flute-tune", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "wind", "kind": "elem", "tags": ["wind", "song"]},
			{"id": "bell-soul", "c_art": 0.0, "soul_pct": 0.03, "cost_share": 0.03, "cooldown": 4.0, "element": "metal", "kind": "elem", "tags": ["soul", "song", "bell"]},
			{"id": "plain-cut", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "wind", "kind": "elem", "tags": ["wind"]},
		],
		"modifiers": [
			{"key": "attack_pct", "value": 14.0, "scope": ["song"]},
			{"key": "art_speed_pct", "value": 8.0, "scope": ["song"]},
		],
	}
	var rec: Dictionary = bfc.compile(inp)
	assert_true(bfc.errors.is_empty(), "compiles: %s" % "; ".join(bfc.errors))
	assert_true(bfc.unmodelled.is_empty(), "no unmodelled lines: %s" % "; ".join(bfc.unmodelled))
	var p: FighterProfile = loader.from_sim_build(rec, "b06_song_scope")
	assert_true(p != null and loader.errors.is_empty(), "loads: %s" % "; ".join(loader.errors))
	var f := FightProbeAdapter.create(p, FighterCompiler.from_data("typical", 1, gd), k, 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	assert_near(f.m(SA, "L1", p.arts[0].ctx), 14.0, 1e-9, "song scope L1 matches song art")
	assert_near(f.m(SA, "art_speed", p.arts[0].ctx), 8.0, 1e-9, "song scope art_speed matches song art")
	assert_near(f.m(SA, "art_speed", p.arts[1].ctx), 8.0, 1e-9, "song scope art_speed matches soul+song art")
	assert_near(f.m(SA, "L1", p.arts[2].ctx), 0.0, 1e-9, "song scope L1 does not leak to non-song art")
	assert_near(f.m(SA, "art_speed", p.arts[2].ctx), 0.0, 1e-9, "song scope art_speed does not leak to non-song art")


# ---- Stage 6 Step 1: curse_effect_pct, cast_ward_duration_pct, companion_power_pct, companion_speed_pct (summon), [art] ----
static func _step1_fx(mods: Array) -> Array:
	var actions: Array = []
	for m in mods:
		actions.append({"mod": m})
	return [{"id": "t", "on": "always", "do": actions}]


func _try_probe(a: Dictionary, b: Dictionary) -> FightProbeAdapter:
	var k := CombatConstants.from_game_data(game_data())
	assert_true(k.errors.is_empty(), "; ".join(k.errors))
	if not k.errors.is_empty():
		return null
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a, "a")
	var pb: FighterProfile = loader.from_sim_build(b, "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	if pa == null or pb == null or not loader.errors.is_empty():
		return null
	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED)
	assert_true(p != null, "FightProbeAdapter created")
	return p


func test_curse_effect_pct_scales_curses_with_bounds() -> void:
	var k := CombatConstants.from_game_data(game_data())
	# Sundered (-150 -> -180 at +20%) and Exposed (-100 -> -120 at +20%)
	var f := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}])}),
			M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 100.0}))
	if f == null:
		return
	f.apply_status_spec(SA, SB, _spec("sundered"))
	var got_sun: float = f.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(got_sun, 280.0, 1e-6, "curse_effect 20: sundered -150 -> -180 (280 from 100)")
	f.apply_status_spec(SA, SB, _spec("exposed"))
	var got_both: float = f.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(got_both, 400.0, 1e-6, "curse_effect 20: sundered+exposed -> -300 (400 from 100)")

	# Stagnation (1 -> 1.2/stack at +20%)
	var g := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}])}), M._dummy())
	if g == null:
		return
	g.set_qi(SB, 0.0)
	g.apply_status_spec(SA, SB, _spec("stagnation"))
	g.pulse(SB)
	var base_regen: float = g.get_qi_max(SB) * k.regen_base
	assert_near(g.get_qi(SB), base_regen / 1.012, 1e-6, "curse_effect 20: stagnation 1 -> 1.2 pct per stack")

	# Heavy Breath (+25% -> +30% at 1 stack, capped at curse_cost_raise_max = +50% at 2 stacks)
	var art_d := {"name": "x", "c": 1.0, "cost": 0.1, "cd": 3.0}
	var h := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}])}), M._dummy({}, [art_d]))
	if h == null:
		return
	var base_cost: float = 0.1 * k.cost_scale * h.get_qi_base(SB)
	h.apply_status_spec(SA, SB, _spec("heavy_breath"))
	var q0: float = h.get_qi(SB)
	h.pay(SB, 0)
	assert_near(q0 - h.get_qi(SB), base_cost * 1.30, 1e-6, "curse_effect 20: heavy_breath 1 stack +30 pct")
	h.apply_status_spec(SA, SB, _spec("heavy_breath"))
	h.set_qi(SB, q0)
	h.pay(SB, 0)
	assert_near(q0 - h.get_qi(SB), base_cost * 1.50, 1e-6, "curse_effect 20: heavy_breath 2 stacks stays capped at +50 pct")

	# Withering (-50% stays clamped at -50% at +20%, scales to -30% at -40%)
	var wp := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}])}), M._dummy({"n_body": 100.0}))
	if wp == null:
		return
	wp.apply_status_spec(SA, SB, _spec("withering"))
	wp.set_hp(SB, wp.get_hp_max(SB) / 2.0)
	var hp_p0: float = wp.get_hp(SB)
	wp.heal(SB, 100.0)
	assert_near(wp.get_hp(SB) - hp_p0, 50.0, 1e-6, "curse_effect 20: withering stays clamped at -50 pct")

	var wn := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": -40}])}), M._dummy({"n_body": 100.0}))
	if wn == null:
		return
	wn.apply_status_spec(SA, SB, _spec("withering"))
	wn.set_hp(SB, wn.get_hp_max(SB) / 2.0)
	var hp_n0: float = wn.get_hp(SB)
	wn.heal(SB, 100.0)
	assert_near(wn.get_hp(SB) - hp_n0, 70.0, 1e-6, "curse_effect -40: withering scales to -30 pct")

	# Leaking Ward (+50% stays capped at +50% at +20%, scales to +30% at -40%)
	var lwp := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}])}),
			M._dummy({"ward_pts": 100.0, "block": 0.0, "evade": 0.0, "drain": 1.0}))
	if lwp == null:
		return
	lwp.apply_status_spec(SA, SB, _spec("leaking_ward"))
	var qlp0: float = lwp.get_qi(SB)
	lwp.defend(SA, SB, 100.0, "phys", -1, false)
	var base_bill: float = 50.0 * 1.0 * k.drain_scale / 1.0 / float(lwp.get_side_field(SB, "g"))
	assert_near(qlp0 - lwp.get_qi(SB), base_bill * 1.5, 1e-6, "curse_effect 20: leaking_ward stays capped at +50 pct")

	var lwn := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": -40}])}),
			M._dummy({"ward_pts": 100.0, "block": 0.0, "evade": 0.0, "drain": 1.0}))
	if lwn == null:
		return
	lwn.apply_status_spec(SA, SB, _spec("leaking_ward"))
	var qln0: float = lwn.get_qi(SB)
	lwn.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(qln0 - lwn.get_qi(SB), base_bill * 1.3, 1e-6, "curse_effect -40: leaking_ward scales to +30 pct")

	# Slackened Soul (-15 -> -18) and Slowed Time (6% -> 7.2%)
	var ss := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": 20}]), "divine_sense": 100.0},
			[{"name": "s", "c": 0.0, "cost": 0.05, "cd": 3.0, "soul_pct": 0.05}]),
			M._dummy({"divine_sense": 100.0}))
	if ss == null:
		return
	ss.apply_status_spec(SA, SB, _spec("slackened_soul"))
	ss.apply_status_spec(SA, SB, _spec("slowed_time"))
	assert_near(ss.slow(SB), 1.072, 1e-9, "curse_effect 20: slowed_time 0.06 -> 0.072")
	var sh0: float = ss.get_hp(SB)
	ss.soul_hit(SA, SB, 0)
	var exp_lh: float = 0.05 * pow(1.18, k.soul_beta) * ss.get_hp_max(SB)
	assert_near(sh0 - ss.get_hp(SB), exp_lh, 1e-6, "curse_effect 20: slackened_soul -15 -> -18 in soul_hit")

	# Negative multiplier floor at 0.0
	var nf := _try_probe(M._dummy({"effects": _step1_fx([{"curse_effect": -150}])}),
			M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 100.0}, [art_d]))
	if nf == null:
		return
	nf.apply_status_spec(SA, SB, _spec("sundered"))
	nf.apply_status_spec(SA, SB, _spec("stagnation"))
	nf.apply_status_spec(SA, SB, _spec("heavy_breath"))
	var got_zero: float = nf.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(got_zero, 100.0, 1e-6, "curse_effect -150: sundered multiplier clamps to 0.0")
	nf.set_qi(SB, 0.0)
	nf.pulse(SB)
	assert_near(nf.get_qi(SB), nf.get_qi_max(SB) * k.regen_base, 1e-6, "curse_effect -150: stagnation clamps to 0.0")
	var nq0: float = nf.get_qi_max(SB)
	nf.set_qi(SB, nq0)
	nf.pay(SB, 0)
	assert_near(nq0 - nf.get_qi(SB), 0.1 * k.cost_scale * nf.get_qi_base(SB), 1e-6, "curse_effect -150: heavy_breath clamps to 0.0")


func test_cast_ward_duration_pct_scales_and_stays_below_cooldown() -> void:
	var ward := [{"id": "shell", "model": "cast", "payload": {"phys": 70.0}, "cost": 0.0, "cooldown": 5.0, "up": 2.0}]
	var f1 := _try_probe(M._dummy({"wards": ward, "effects": _step1_fx([{"cast_ward_dur": 50}])}), M._dummy())
	if f1 == null:
		return
	f1.cast_wards(SA)
	var xw1: Dictionary = (f1.get_side_field(SA, "xwards") as Array)[0] as Dictionary
	assert_true(bool(xw1["up"]) and int(xw1["until"]) == 3000 and int(xw1["ready"]) == 5000,
			"cast_ward_duration_pct +50: 2.0s -> 3000ms")

	var f2 := _try_probe(M._dummy({"wards": ward, "effects": _step1_fx([{"cast_ward_dur": 200}])}), M._dummy())
	if f2 == null:
		return
	f2.cast_wards(SA)
	var xw2: Dictionary = (f2.get_side_field(SA, "xwards") as Array)[0] as Dictionary
	assert_true(int(xw2["until"]) == 4999 and int(xw2["ready"]) == 5000,
			"cast_ward_duration_pct +200: clamped strictly below cooldown (4999ms)")

	var f3 := _try_probe(M._dummy({"wards": ward, "effects": _step1_fx([{"cast_ward_dur": -150}])}), M._dummy())
	if f3 == null:
		return
	f3.cast_wards(SA)
	var xw3: Dictionary = (f3.get_side_field(SA, "xwards") as Array)[0] as Dictionary
	assert_eq(int(xw3["until"]), 0, "cast_ward_duration_pct -150: floored at 0ms")


func test_companion_power_and_speed_on_companions_and_summons() -> void:
	var comp := [{"c": 0.4, "dtype": "phys", "cd": 2.0}]
	var target := M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 100.0})
	var k := CombatConstants.from_game_data(game_data())
	var unit: float = k.u[0] * 3.273

	var f1 := _try_probe(M._dummy({"companions": comp, "effects": _step1_fx([{"companion_power": 25}, {"companion_speed": 400}])}), target)
	if f1 == null:
		return
	f1.set_basic_ready(SA, 1000000000)
	assert_eq(int((f1.get_side_field(SA, "comp_ready") as PackedInt64Array)[0]), 500, "companion initial timer reads companion_speed (clamped at 500ms)")
	f1.set_t(500)
	f1.act(SA)
	assert_near(f1.get_hp_max(SB) - f1.get_hp(SB), unit * 0.50, 1e-6, "companion_power +25% multiplicative: 0.4 -> 0.50")
	assert_eq(int((f1.get_side_field(SA, "comp_ready") as PackedInt64Array)[0]), 1000, "companion_speed 400 clamps at cooldown_min 500ms")

	var f2 := _try_probe(M._dummy({"companions": [{"c": 0.8, "dtype": "phys", "cd": 2.0}], "effects": _step1_fx([{"companion_power": 80}])}), target)
	if f2 == null:
		return
	f2.set_basic_ready(SA, 1000000000)
	f2.set_t(2000)
	f2.act(SA)
	assert_near(f2.get_hp_max(SB) - f2.get_hp(SB), unit * 1.44, 1e-6, "companion_power uncapped multiplicative (0.8 * 1.80 = 1.44)")

	var f3 := _try_probe(M._dummy({"companions": comp, "effects": _step1_fx([{"companion_power": -200}, {"companion_speed": -150}])}), target)
	if f3 == null:
		return
	f3.set_basic_ready(SA, 1000000000)
	assert_eq(int((f3.get_side_field(SA, "comp_ready") as PackedInt64Array)[0]), 200000, "companion_speed -150 clamps cs at 0.01 (200000ms)")
	f3.set_t(200000)
	f3.act(SA)
	assert_near(f3.get_hp_max(SB) - f3.get_hp(SB), 0.0, 1e-9, "companion_power -200 floored at 0.0")

	var s_call := {"id": "call", "on": "fight_start", "do": [{"summon": {"c": 0.4, "dtype": "phys", "cd": 2.0, "for": 5.0}}]}
	var f4 := _try_probe(M._dummy({"effects": _step1_fx([{"companion_power": 25}, {"companion_speed": 100}]) + [s_call]}), target)
	if f4 == null:
		return
	f4.set_basic_ready(SA, 1000000000)
	f4.fire_event(SA, "fight_start", {})
	assert_eq(int((f4.get_summons(SA)[0] as Dictionary)["next_ms"]), 1000, "summon initial timer reads companion_speed (2.0s / 2 = 1000ms)")
	f4.set_t(1000)
	f4.act(SA)
	assert_near(f4.get_hp_max(SB) - f4.get_hp(SB), unit * 0.50, 1e-6, "summon hit reads multiplicative companion_power (0.50)")
	assert_eq(int((f4.get_summons(SA)[0] as Dictionary)["next_ms"]), 2000, "summon reschedules at 2000ms")

	var f5 := _try_probe(M._dummy({"effects": _step1_fx([{"companion_speed": 400}]) + [s_call]}), target)
	if f5 == null:
		return
	f5.set_basic_ready(SA, 1000000000)
	f5.fire_event(SA, "fight_start", {})
	assert_eq(int((f5.get_summons(SA)[0] as Dictionary)["next_ms"]), 500, "summon interval clamps at cooldown_min 500ms")


func test_attack_pct_art_scope_matches_art_not_basic_or_companion() -> void:
	var k := CombatConstants.from_game_data(game_data())
	assert_true(k.errors.is_empty(), "; ".join(k.errors))
	if not k.errors.is_empty():
		return
	var art_d := {"name": "slash", "c": 1.0, "cost": 0.0, "cd": 3.0, "tags": ["sword"]}
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(
		M._dummy({"companions": [{"c": 1.0, "dtype": "phys", "cd": 2.0, "tags": ["bird"]}],
				"effects": _step1_fx([{"L1": 50, "tags": ["art"]}])}, [art_d]), "a")
	var pb: FighterProfile = loader.from_sim_build(
		M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 100.0}), "b")
	assert_true(loader.errors.is_empty(), "; ".join(loader.errors))
	if pa == null or pb == null or not loader.errors.is_empty():
		return
	var f := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	if f == null:
		return
	var art_o: ArtDef = pa.arts[0]
	assert_near(f.m(SA, "L1", art_o.ctx), 50.0, 1e-9, "tags=['art'] matches art_ctx")
	assert_false(f.matches({"not_tags": ["art"]}, art_o.ctx), "not_tags=['art'] excludes art_ctx")
	assert_true(f.matches({"not_tags": ["art"]}, {"kind": "basic", "tags": ["basic"]}), "not_tags=['art'] allows basic")

	var hp0: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	var dmg_art: float = hp0 - f.get_hp(SB)
	f.set_hp(SB, hp0)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_BASIC))
	var dmg_basic: float = hp0 - f.get_hp(SB)
	f.set_hp(SB, hp0)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_COMPANION), false, ["bird"])
	var dmg_comp: float = hp0 - f.get_hp(SB)
	f.set_hp(SB, hp0)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_TRIGGER), true)
	var dmg_trig: float = hp0 - f.get_hp(SB)

	var unit: float = k.u[0] * pa.m
	assert_near(dmg_art, unit * 1.5, 1e-6, "attack_pct [art] +50 scales art hit to 1.5x")
	assert_near(dmg_basic, unit, 1e-6, "attack_pct [art] leaves basic hit at 1.0x")
	assert_near(dmg_comp, unit, 1e-6, "attack_pct [art] leaves companion hit at 1.0x")
	assert_near(dmg_trig, unit, 1e-6, "attack_pct [art] leaves trigger hit at 1.0x")


func test_step1_passive_mods_and_out_of_fight_compile() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	var loader := FighterProfileLoader.new(k)
	var inp := {
		"name": "step1_mods", "realm": 1, "layers": [0, 0, 0, 0, 0],
		"modifiers": [
			{"key": "curse_effect_pct", "value": 20.0},
			{"key": "cast_ward_duration_pct", "value": 50.0},
			{"key": "companion_power_pct", "value": 10.0},
			{"key": "companion_speed_pct", "value": 15.0},
			{"key": "escape_pct", "value": 12.0},
			{"key": "attack_pct", "value": 8.0, "scope": ["art"]},
			{"key": "breakthrough_chance", "value": 5.0},
			{"key": "dao_tam", "value": 2.0},
			{"key": "can_cot", "value": 3.0},
			{"key": "pill_effect_pct", "value": 10.0},
			{"key": "artifact_attack_pct", "value": 10.0},
			{"key": "artifact_defense_pct", "value": 10.0},
			{"key": "element_affinity_pct", "value": 10.0},
			{"key": "artifact_power_pct", "value": 10.0},
			{"key": "bonus_slots", "value": 1.0},
		],
	}
	var rec: Dictionary = bfc.compile(inp)
	assert_true(bfc.errors.is_empty(), "compiles: %s" % "; ".join(bfc.errors))
	assert_true(bfc.unmodelled.is_empty(), "no unmodelled lines: %s" % "; ".join(bfc.unmodelled))
	var p: FighterProfile = loader.from_sim_build(rec, "step1_mods")
	assert_true(p != null and loader.errors.is_empty(), "loads: %s" % "; ".join(loader.errors))
	if p == null or not loader.errors.is_empty():
		return
	var f := FightProbeAdapter.create(p, FighterCompiler.from_data("typical", 1, gd), k, 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	assert_near(f.m(SA, "curse_effect"), 20.0, 1e-9, "curse_effect passive mod")
	assert_near(f.m(SA, "cast_ward_dur"), 50.0, 1e-9, "cast_ward_dur passive mod")
	assert_near(f.m(SA, "companion_power"), 10.0, 1e-9, "companion_power passive mod")
	assert_near(f.m(SA, "companion_speed"), 15.0, 1e-9, "companion_speed passive mod")
	assert_near(f.m(SA, "escape"), 12.0, 1e-9, "escape passive mod")
	assert_near(f.m(SA, "L1", {"kind": "art", "tags": []}), 8.0, 1e-9, "L1 [art] passive mod")


# ---- Darkness (am / dark) Shadow Erosion (2026-11-28) ----
func test_darkness_erosion_buff_evade_cap_and_strip() -> void:
	# test_engine.py t_darkness_erosion_buff
	var k := CombatConstants.from_game_data(game_data())
	var f0: FightProbeAdapter = _probe(M._dummy({"acc": 0.0}), M._dummy({"evade": 0.05, "purity": {"dark": 0.0}}))
	f0.add_stacks(SB, SB, "dark", 10.0, 10.0, true)
	assert_near(f0.bsum(SB, "evade"), 0.085, 1e-9, "10 dark buff stacks at purity 0 -> +0.085 evade")
	assert_near(f0.evade_chance(SA, SB), 0.135, 1e-9, "evade_chance adds bsum('evade')")

	var f1: FightProbeAdapter = _probe(M._dummy({"acc": 0.0}), M._dummy({"evade": 0.05, "purity": {"dark": 50.0}}))
	f1.add_stacks(SB, SB, "dark", 10.0, 10.0, true)
	assert_near(f1.bsum(SB, "evade"), 0.0935, 1e-9, "10 dark buff stacks at purity 50 -> +0.0935 evade")
	assert_near(f1.evade_chance(SA, SB), 0.1435, 1e-9, "evade_chance reflects purity scaling")

	var f2: FightProbeAdapter = _probe(M._dummy({"acc": 0.0}), M._dummy({"evade": 0.0}))
	f2.add_stacks(SB, SB, "dark", 100.0, 10.0, true)
	assert_near(f2.evade_chance(SA, SB), k.evade_cap, 1e-9, "100 dark buff stacks clamp at evade_cap 0.40")

	var f_no: FightProbeAdapter = _probe(M._dummy({"acc": 0.0}), M._dummy({"evade": 0.0, "effects": _step1_fx([{"no_evade": 1}])}))
	f_no.add_stacks(SB, SB, "dark", 100.0, 10.0, true)
	assert_near(f_no.evade_chance(SA, SB), 0.0, 1e-9, "no_evade forces 0.0 despite 100 dark buff stacks")

	var st_eff := {"id": "st", "on": "fight_start", "do": [{"strip": {"n": 4}}]}
	var f3: FightProbeAdapter = _probe(M._dummy({"effects": [st_eff]}), M._dummy())
	f3.add_stacks(SB, SB, "dark", 6.0, 10.0, true)
	f3.add_stacks(SB, SB, "fire", 2.0, 10.0, true)
	f3.fire_event(SA, "fight_start", {})
	assert_near(f3.count_buffs(SB, "dark"), 2.0, 1e-9, "strip removes 4 from largest pile (dark 6 -> 2)")
	assert_near(f3.count_buffs(SB, "fire"), 2.0, 1e-9, "smaller fire buff pile untouched")


func test_darkness_erosion_chaos_soul_taken_all_paths() -> void:
	# test_engine.py t_darkness_erosion_chaos_soul_taken
	var target := M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 200.0, "n_qi": 200.0})
	var arts: Array = [
		{"name": "dark_bolt", "c": 1.0, "cost": 0.0, "cd": 3.0, "element": "dark", "dtype": "elem"},
		{"name": "fire_bolt", "c": 1.0, "cost": 0.0, "cd": 3.0, "element": "fire", "dtype": "elem"},
		{"name": "split_blade", "c": 1.0, "cost": 0.0, "cd": 3.0, "element": "", "dtype": "phys",
			"soul_part": 0.25, "convert": {"to": "chaos", "share": 0.5}},
		{"name": "soul_spike", "c": 0.0, "cost": 0.0, "cd": 3.0, "element": "dark", "dtype": "soul", "soul_pct": 0.08},
	]
	var f0: FightProbeAdapter = _probe(M._dummy({}, arts), target)
	var f1: FightProbeAdapter = _probe(M._dummy({}, arts), target)
	f1.add_stacks(SA, SB, "dark", 10.0, 10.0, false)
	var mult := 1.34

	# 1. Direct chaos hit
	var d0: float = f0.defend(SA, SB, 100.0, "chaos", -1, false)
	var d1: float = f1.defend(SA, SB, 100.0, "chaos", -1, false)
	assert_near(d1, d0 * mult, 1e-9, "direct chaos hit amplified x1.34")

	# 2. dark elem art (ELEM_TYPE.dark == chaos)
	d0 = f0.defend(SA, SB, 100.0, "elem", 0, false)
	d1 = f1.defend(SA, SB, 100.0, "elem", 0, false)
	assert_near(d1, d0 * mult, 1e-9, "dark elem art amplified x1.34")

	# 3. Plain phys and fire elem art unchanged
	var p0: float = f0.defend(SA, SB, 100.0, "phys", -1, false)
	var p1: float = f1.defend(SA, SB, 100.0, "phys", -1, false)
	var fe0: float = f0.defend(SA, SB, 100.0, "elem", 1, false)
	var fe1: float = f1.defend(SA, SB, 100.0, "elem", 1, false)
	assert_near(p1, p0, 1e-9, "phys hit unchanged by dark debuff")
	assert_near(fe1, fe0, 1e-9, "fire elem hit unchanged by dark debuff")

	# 4. Poison Chaos tick amplified
	var t0: float = f0.tick(SA, SB, 50.0, "chaos", "wood")
	var t1: float = f1.tick(SA, SB, 50.0, "chaos", "wood")
	assert_near(t1, t0 * mult, 1e-9, "chaos tick (poison) amplified x1.34")

	# 5. Direct soul hit
	var s0: float = f0.defend(SA, SB, 40.0, "soul", -1, false)
	var s1: float = f1.defend(SA, SB, 40.0, "soul", -1, false)
	assert_near(s1, s0 * mult, 1e-9, "direct soul hit amplified x1.34")

	# 6. split_blade: phys x1.0, converted-chaos & soul_part x1.34
	f0.set_hp(SB, f0.get_hp_max(SB))
	f1.set_hp(SB, f1.get_hp_max(SB))
	var h0: float = f0.hit(SA, SB, 1.0, "phys", 2, str(Fight.KIND_ART))
	var h1: float = f1.hit(SA, SB, 1.0, "phys", 2, str(Fight.KIND_ART))
	assert_near(h1, h0 * 1.2125, 1e-6, "split_blade: phys x1.0, chaos & soul_part x1.34")

	# 7. Pure soul_hit: lh and lq amplified x1.34
	f0.set_hp(SB, f0.get_hp_max(SB))
	f0.set_qi(SB, f0.get_qi_use(SB))
	f1.set_hp(SB, f1.get_hp_max(SB))
	f1.set_qi(SB, f1.get_qi_use(SB))
	var qi0_before: float = f0.get_qi(SB)
	var qi1_before: float = f1.get_qi(SB)
	var sh0: float = f0.soul_hit(SA, SB, 3)
	var sh1: float = f1.soul_hit(SA, SB, 3)
	assert_near(sh1, sh0 * mult, 1e-6, "soul_hit lh amplified x1.34")
	assert_near(qi1_before - f1.get_qi(SB), (qi0_before - f0.get_qi(SB)) * mult, 1e-6, "soul_hit lq amplified x1.34")

	# 8. Reflected soul_hit sends unamplified damage back to attacker
	var sr_eff := {"id": "sr", "on": "fight_start", "do": [{"mod": {"soul_reflect": 1}}]}
	var fr0: FightProbeAdapter = _probe(M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 200.0}, [arts[3]]),
			M._dummy({"effects": [sr_eff]}))
	var fr1: FightProbeAdapter = _probe(M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 200.0}, [arts[3]]),
			M._dummy({"effects": [sr_eff]}))
	fr0.fire_event(SB, "fight_start", {})
	fr1.fire_event(SB, "fight_start", {})
	fr1.add_stacks(SA, SB, "dark", 10.0, 10.0, false)
	var hp_a0: float = fr0.get_hp(SA)
	var hp_a1: float = fr1.get_hp(SA)
	fr0.soul_hit(SA, SB, 0)
	fr1.soul_hit(SA, SB, 0)
	assert_near(hp_a1 - fr1.get_hp(SA), hp_a0 - fr0.get_hp(SA), 1e-9, "reflected soul_hit sends unamplified damage back")
	assert_true(hp_a1 - fr1.get_hp(SA) > 0.0, "reflected soul_hit dealt Cold damage to attacker")


func test_darkness_erosion_heal_taken_down_and_non_inversion() -> void:
	# test_engine.py t_darkness_erosion_heal_taken_down
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"n_body": 20.0}))
	f.add_stacks(SA, SB, "dark", 10.0, 10.0, false)
	f.set_hp(SB, 100.0)
	f.heal(SB, 150.0, "art")
	assert_near(f.get_hp(SB), 200.0, 1e-9, "10 dark debuffs divide art heal by 1.50 (150 -> 100)")
	f.set_hp(SB, 100.0)
	f.heal(SB, 150.0, "regen")
	assert_near(f.get_hp(SB), 200.0, 1e-9, "10 dark debuffs divide regen heal by 1.50")
	f.set_hp(SB, 100.0)
	f.heal(SB, 150.0, "leech")
	assert_near(f.get_hp(SB), 200.0, 1e-9, "10 dark debuffs divide leech heal by 1.50")
	f.set_hp(SB, 100.0)
	f.heal(SB, 150.0, "art", true)
	assert_near(f.get_hp(SB), 250.0, 1e-9, "ignore_taken=true bypasses heal_taken_down")

	var f2: FightProbeAdapter = _probe(M._dummy(), M._dummy({"n_body": 20.0}))
	f2.add_stacks(SA, SB, "dark", 500.0, 10.0, false)
	f2.set_hp(SB, 100.0)
	f2.heal(SB, 260.0)
	assert_near(f2.get_hp(SB) - 100.0, 10.0, 1e-9, "500 dark debuffs divide heal by 26.0 (strictly positive)")

	var f3: FightProbeAdapter = _probe(M._dummy(), M._dummy({"n_body": 20.0, "effects": _step1_fx([{"heal_taken": -50}])}))
	f3.add_stacks(SA, SB, "dark", 10.0, 10.0, false)
	var wi := _spec("withering")
	wi.extra["dur"] = 4
	f3.apply_status_spec(SA, SB, wi)
	f3.set_hp(SB, 100.0)
	f3.heal(SB, 120.0)
	assert_near(f3.get_hp(SB) - 100.0, 20.0, 1e-9, "composes with heal_taken -50% and withering -50% (120 -> 20)")


func test_darkness_am_scope_and_the_banner_is_raised() -> void:
	# test_engine.py t_darkness_am_scope_and_banner
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	var loader := FighterProfileLoader.new(k)
	var inp := {
		"name": "am_scope_test", "realm": 1, "layers": [0, 0, 0, 0, 0],
		"modifiers": [{"key": "attack_pct", "value": 14.0, "scope": ["am"]}],
		"arts": [
			{"id": "dark_bolt", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "dark", "kind": "elem"},
			{"id": "fire_bolt", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "fire", "kind": "elem"},
			{"id": "plain_cut", "c_art": 1.0, "cost_share": 0.03, "cooldown": 3.0, "element": "", "kind": "phys"},
		],
	}
	var rec: Dictionary = bfc.compile(inp)
	assert_true(bfc.errors.is_empty(), "compiles: %s" % "; ".join(bfc.errors))
	assert_true(bfc.unmodelled.is_empty(), "no unmodelled: %s" % "; ".join(bfc.unmodelled))
	var p: FighterProfile = loader.from_sim_build(rec, "am_scope_test")
	assert_true(p != null and loader.errors.is_empty(), "loads: %s" % "; ".join(loader.errors))
	if p == null or not loader.errors.is_empty():
		return
	var f := FightProbeAdapter.create(p, FighterCompiler.from_data("typical", 1, gd), k, 1, Fight.Order.FIXED)
	assert_true(f != null, "FightProbeAdapter created")
	assert_near(f.m(SA, "L1", p.arts[0].ctx), 14.0, 1e-9, "attack_pct [am] boosts element=dark art")
	assert_near(f.m(SA, "L1", p.arts[1].ctx), 0.0, 1e-9, "attack_pct [am] ignores element=fire art")
	assert_near(f.m(SA, "L1", p.arts[2].ctx), 0.0, 1e-9, "attack_pct [am] ignores element='' art")

	# The Banner Is Raised active in combat_effects.json
	var effs: Dictionary = gd.file("combat_effects").get("effects", {})
	assert_true(effs.has("The Banner Is Raised"), "The Banner Is Raised in combat_effects.json")
	var banner: Dictionary = effs["The Banner Is Raised"]
	assert_false(banner.has("not_run"), "The Banner Is Raised is active (no not_run)")
	var fb: FightProbeAdapter = _probe(
		M._dummy({"effects": banner.records}, [{"name": "plain_cut", "c": 0.5, "cost": 0.0, "cd": 3.0}]),
		M._dummy({"ward_pts": 0.0, "block": 0.0, "evade": 0.0, "body_pts": 0.0, "n_body": 200.0, "cleanse_share": 0.25}))
	fb.hit(SA, SB, 0.5, "phys", 0, str(Fight.KIND_ART))
	fb.hit(SA, SB, 0.5, "phys", -1, str(Fight.KIND_BASIC))
	assert_near(fb.count_debuffs(SB, "dark"), 0.0, 1e-9, "The Banner Is Raised ignores art and basic hits")
	fb.hit(SA, SB, 0.4, "phys", -1, str(Fight.KIND_COMPANION))
	fb.hit(SA, SB, 0.4, "phys", -1, str(Fight.KIND_COMPANION))
	fb.hit(SA, SB, 0.4, "phys", -1, str(Fight.KIND_COMPANION))
	assert_near(fb.count_debuffs(SB, "dark"), 2.0, 1e-9, "companion hits lay dark stacks capped at per_pulse=2")
	fb.set_t(1000)
	fb.pulse(SB)
	assert_near(fb.count_debuffs(SB, "dark"), 1.5, 1e-9, "cleanse_share=0.25 thins dark debuff stacks (2.0 -> 1.5)")

	var cons_eff := {"id": "cons", "on": "fight_start", "do": [{"consume": {"el": "dark", "side": "foe", "kind": "debuff", "n": 10}}]}
	var fc: FightProbeAdapter = _probe(M._dummy({"effects": [cons_eff]}), M._dummy())
	fc.add_stacks(SA, SB, "dark", 3.0, 8.0, false)
	fc.fire_event(SA, "fight_start", {})
	assert_near(fc.count_debuffs(SB, "dark"), 0.0, 1e-9, "consume clears dark debuffs on foe")
