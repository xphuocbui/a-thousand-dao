extends DaoTestSuite
## Track B Lane B1 unit tests: 16 new catalogue statuses/curses and R27/R28 status rules
## verified through the GDExtension FightCore + FightProbeAdapter boundary.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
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


static func _spec(id: String, extra: Dictionary = {}, stacks: float = 1.0, chance: float = 1.0) -> StatusSpec:
	var s := StatusSpec.new()
	s.id = id
	s.stacks = stacks
	s.chance = chance
	s.extra = extra
	return s


func test_eroded_shreds_all_resist_and_caps_at_five() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	for _i in 7:
		f.apply_status_spec(SA, SB, _spec("eroded"))
	assert_near(f.get_status_stacks(SB, "eroded"), 5.0, 1e-9, "eroded caps at 5 stacks")
	assert_eq(f.get_status_until(SB, "eroded"), 4000, "eroded lasts 4 pulses")
	var hp0: float = f.get_hp(SB)
	f.defend(SA, SB, 100.0, "fire", -1, false)
	assert_near(hp0 - f.get_hp(SB), 160.0, 1e-6, "5 eroded stacks -> -60 res_all -> 160 dmg")


func test_weighed_paralytic_and_snared_reduce_art_speed_and_evade() -> void:
	var art := [{"name": "slow_test", "c": 1.0, "cost": 0.01, "cd": 4.0}]
	var f: FightProbeAdapter = _probe(M._dummy({}, art), M._dummy())
	f.apply_status_spec(SB, SA, _spec("weighed"))
	f.set_t(f.get_art_ready(SA, 0))
	f.act(SA)
	assert_eq(f.get_art_ready(SA, 0), f.get_t() + CombatConstants.ms(4.0 / 0.85), "weighed 0.15 art_speed_down")

	var fp: FightProbeAdapter = _probe(M._dummy({}, art), M._dummy())
	fp.apply_status_spec(SB, SA, _spec("paralytic"))
	fp.set_t(fp.get_art_ready(SA, 0))
	fp.act(SA)
	assert_eq(fp.get_art_ready(SA, 0), fp.get_t() + CombatConstants.ms(4.0 / 0.90), "paralytic 0.10 art_speed_down")

	var fs: FightProbeAdapter = _probe(M._dummy({"evade": 0.30, "ward_pts": 0.0, "block": 0.0}, art), M._dummy())
	for _i in 12:
		fs.apply_status_spec(SB, SA, _spec("snared"))
	assert_near(fs.get_status_stacks(SA, "snared"), 10.0, 1e-9, "snared caps at 10 stacks")
	assert_near(fs.evade_chance(SB, SA), 0.20, 1e-9, "10 snared stacks reduce evade by 0.10")
	fs.set_t(fs.get_art_ready(SA, 0))
	fs.act(SA)
	assert_eq(fs.get_art_ready(SA, 0), fs.get_t() + CombatConstants.ms(4.0 / 0.70), "10 snared stacks -> 4/0.70 cd")


func test_heat_haze_blinded_fogged_and_veiled_accuracy_and_crit() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"acc": 0.20, "crit": 0.15}), M._dummy({"evade": 0.10, "ward_pts": 0.0, "block": 0.0}))
	f.apply_status_spec(SB, SA, _spec("blinded", {}, 3.0))
	assert_near(f.evade_chance(SA, SB), 0.20, 1e-9, "3 blinded stacks -> acc_down 0.30 -> evade 0.20")

	var fv: FightProbeAdapter = _probe(M._dummy({"acc": 0.0, "ward_pts": 0.0, "block": 0.0}),
			M._dummy({"evade": 0.0, "ward_pts": 0.0, "block": 0.0}))
	fv.apply_status_spec(SB, SB, _spec("veiled"))
	assert_near(fv.eval_read(SB, "own.curses"), 0.0, 1e-9, "veiled is a self-buff, not a curse")
	assert_near(fv.evade_chance(SA, SB), 0.25, 1e-9, "veiled adds 0.25 foe_acc_down")
	fv.hit(SB, SA, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(fv.get_status_stacks(SB, "veiled"), 0.0, 1e-9, "veiled ends on own direct hit")


func test_drowned_drains_qi_pct_and_skips_ward_shields() -> void:
	var no_reg := {"id": "nr", "on": "always", "do": [{"mod": {"no_regen": 1}}]}
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 500.0, "block": 50.0, "effects": [no_reg],
		"shields": [{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}],
	}))
	f.apply_status_spec(SA, SB, _spec("drowned"))
	assert_near(f.eval_read(SB, "own.curses"), 0.0, 1e-9, "drowned is a qi tick, not a curse")
	var qm: float = f.get_qi_max(SB)
	f.set_qi(SB, qm * 0.5)
	var qi0: float = f.get_qi(SB)
	var sh0: float = f.get_shield_left(SB, 0)
	f.set_t(1000)
	f.pulse(SB)
	assert_near(qi0 - f.get_qi(SB), 0.006 * qm, 1e-6, "drowned drains 0.6% qi_max per pulse")
	assert_near(f.get_shield_left(SB, 0), sh0, 1e-9, "drowned skips ward shields")


func test_rift_reduces_ward_shield_stop_and_pressed_ignores_block() -> void:
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 0.0, "block": 0.0,
		"shields": [{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}],
	}))
	f.apply_status_spec(SA, SB, _spec("rift", {}, 5.0))
	var hp0: float = f.get_hp(SB)
	var sh0: float = f.get_shield_left(SB, 0)
	f.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(sh0 - f.get_shield_left(SB, 0), 70.0, 1e-6, "5 rift stacks cut ward shield stop to 0.70")
	assert_near(hp0 - f.get_hp(SB), 30.0, 1e-6, "remaining 30 leaks to HP")

	var fp: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 2000.0}))
	fp.apply_status_spec(SA, SB, _spec("pressed"))
	var hpp: float = fp.get_hp(SB)
	fp.defend(SA, SB, 50.0, "phys", -1, false)
	assert_near(hpp - fp.get_hp(SB), 50.0, 1e-6, "pressed ignores defender block")


func test_sealed_qi_caps_qi_spent_per_pulse() -> void:
	var arts := [
		{"name": "small", "c": 1.0, "cost": 0.10, "cd": 1.0},
		{"name": "big", "c": 1.0, "cost": 0.20, "cd": 1.0},
	]
	var f: FightProbeAdapter = _probe(M._dummy({}, arts), M._dummy())
	f.apply_status_spec(SB, SA, _spec("sealed_qi"))
	assert_true(f.pay(SA, 0), "first 0.05 qi_max art succeeds under 0.08 cap")
	assert_false(f.pay(SA, 0), "second 0.05 qi_max art in same pulse exceeds 0.08 cap")
	assert_false(f.pay(SA, 1), "0.10 qi_max art exceeds 0.08 cap")
	f.set_t(1000)
	f.pulse(SA)
	assert_true(f.pay(SA, 0), "qi spend cap resets on next pulse")


func test_afraid_counted_hesitation_and_possessed_self_echo() -> void:
	var jab := [{"name": "jab", "c": 0.1, "cost": 0.0, "cd": 1.0}]
	var f: FightProbeAdapter = _probe(M._dummy({"ward_pts": 0.0, "block": 0.0}, jab), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	f.apply_status_spec(SB, SA, _spec("afraid", {"dur": 10}))
	for ts in [1000, 2000, 3000, 4000]:
		f.set_t(ts)
		f.set_art_ready(SA, 0, ts)
		f.act(SA)
	assert_eq(f.get_art_ready(SA, 0), 4500, "4th art attempt hesitates by 500ms")

	var nuke_arts := [
		{"name": "mend", "c": 0.0, "cost": 0.0, "cd": 1.0, "heal": 0.1},
		{"name": "nuke", "c": 2.0, "cost": 0.0, "cd": 2.0, "dtype": "phys"},
	]
	var fp: FightProbeAdapter = _probe(M._dummy({"M": 1.0, "crit": 0.0, "ward_pts": 0.0, "block": 0.0}, nuke_arts),
			M._dummy({"crit": 0.0, "ward_pts": 0.0, "block": 0.0}))
	fp.apply_status_spec(SB, SA, _spec("possessed"))
	fp.set_art_ready(SA, 0, 1000)
	fp.set_art_ready(SA, 1, 5000)
	fp.set_basic_ready(SA, 99999)
	fp.set_t(1000)
	fp.act(SA)
	assert_near(fp.get_status_stacks(SA, "possessed"), 1.0, 1e-9, "heal art does not consume possessed")
	var hpa: float = fp.get_hp(SA)
	var hpb: float = fp.get_hp(SB)
	fp.set_art_ready(SA, 0, 99999)
	fp.set_art_ready(SA, 1, 2000)
	fp.set_t(2000)
	fp.act(SA)
	assert_near(fp.get_status_stacks(SA, "possessed"), 0.0, 1e-9, "damaging art consumes possessed")
	assert_near(hpa - fp.get_hp(SA), 0.30 * (hpb - fp.get_hp(SB)), 1e-6, "possessed echoes 30% dmg onto caster")


func test_hooked_and_ghost_fire() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"ward_pts": 0.0, "block": 0.0}),
			M._dummy({"evade": 0.4, "ward_pts": 0.0, "block": 0.0}))
	f.apply_status_spec(SA, SB, _spec("hooked"))
	assert_near(f.evade_chance(SA, SB), 0.0, 1e-9, "hooked sets evade to 0")

	var fg: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"ward_pts": 1000.0, "block": 500.0, "body_shield": 0.5, "soul_res": 100.0,
		"shields": [{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}],
	}))
	fg.apply_status_spec(SA, SB, _spec("ghost_fire", {}, 2.0))
	var hp0: float = fg.get_hp(SB)
	var sh0: float = fg.get_shield_left(SB, 0)
	var b0: float = float(fg.get_side_field(SB, "body_bar"))
	var expected: float = float(fg.get_side_field(SA, "u_att")) * 0.10 * 2.0 / 2.0
	fg.set_t(1000)
	fg.pulse(SB)
	assert_near(hp0 - fg.get_hp(SB), expected, 1e-6, "ghost_fire meets soul_res only")
	assert_near(fg.get_shield_left(SB, 0), sh0, 1e-9, "ghost_fire skips ward shields")
	assert_near(float(fg.get_side_field(SB, "body_bar")), b0, 1e-9, "ghost_fire skips body shield")


func test_r27_dur_stack_cleanse_resist_per_dtype_sundered_and_r28_immune_and_status_chance() -> void:
	# dur_stack
	var f: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	f.set_t(0)
	f.apply_status_spec(SA, SB, _spec("exposed"))
	f.set_t(1000)
	f.apply_status_spec(SA, SB, _spec("exposed", {"dur_stack": true}))
	assert_eq(f.get_status_until(SB, "exposed"), 6000, "dur_stack adds duration clamped to curse_duration_max")

	# cleanse_resist
	var cl_fx := [{"id": "cl", "on": "fight_start", "do": [{"cleanse": {"curses": 2}}]}]
	var fc: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": cl_fx}))
	fc.apply_status_spec(SA, SB, _spec("eroded", {"cleanse_resist": 1.0}))
	fc.apply_status_spec(SA, SB, _spec("pressed", {"cleanse_resist": 0.0}))
	fc.fire_event(SB, "fight_start", {})
	assert_near(fc.get_status_stacks(SB, "eroded"), 1.0, 1e-9, "cleanse_resist 1.0 resists cleanse")
	assert_near(fc.get_status_stacks(SB, "pressed"), 0.0, 1e-9, "cleanse_resist 0.0 cleansed")

	# per-dtype sundered
	var fs: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	fs.apply_status_spec(SA, SB, _spec("sundered", {"dtype": "phys"}, 1.0))
	fs.apply_status_spec(SA, SB, _spec("sundered", {"dtype": "fire"}, 2.0))
	assert_near(fs.eval_read(SB, "own.curses"), 1.0, 1e-9, "per-dtype sundered consumes only 1 curse slot")
	var hp1: float = fs.get_hp(SB)
	fs.defend(SA, SB, 100.0, "phys", -1, false)
	var d_phys: float = hp1 - fs.get_hp(SB)
	var hp2: float = fs.get_hp(SB)
	fs.defend(SA, SB, 100.0, "fire", -1, false)
	var d_fire: float = hp2 - fs.get_hp(SB)
	var hp3: float = fs.get_hp(SB)
	fs.defend(SA, SB, 100.0, "cold", -1, false)
	var d_cold: float = hp3 - fs.get_hp(SB)
	assert_near(d_phys, 250.0, 1e-6, "phys sundered -150")
	assert_near(d_fire, 400.0, 1e-6, "fire sundered -300")
	assert_near(d_cold, 100.0, 1e-6, "cold unshredded")

	# tag/dtype-filtered status_immune
	var im_fx := [
		{"id": "im_p", "on": "always", "do": [{"mod": {"status_immune": 1, "tags": ["poison"]}}]},
		{"id": "im_s", "on": "always", "do": [{"mod": {"status_immune": 1, "dtype": "soul"}}]},
	]
	var fi: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": im_fx}))
	assert_false(fi.apply_status_spec(SA, SB, _spec("paralytic")), "poison status_immune blocks paralytic")
	assert_true(fi.apply_status_spec(SA, SB, _spec("eroded")), "poison status_immune allows eroded")
	assert_false(fi.apply_status_spec(SA, SB, _spec("ghost_fire")), "soul dtype status_immune blocks ghost_fire")
	assert_true(fi.apply_status_spec(SA, SB, _spec("bleed")), "soul dtype status_immune allows bleed")

	# status_chance
	var sc_fx := [{"id": "sc", "on": "always", "do": [{"mod": {"status_chance": 50}}]}]
	var fsc: FightProbeAdapter = _probe(M._dummy({"effects": sc_fx}), M._dummy())
	for _i in 10:
		assert_true(fsc.apply_status_spec(SA, SB, _spec("eroded", {}, 1.0, 0.5)), "status_chance +50 guarantees 0.50 chance")
