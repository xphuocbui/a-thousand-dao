extends DaoTestSuite
## Combat status catalogue, ops, defence path hooks, STANDARD_TAGS, R13 life/combat readables,
## and FighterCompiler tags/life plumbing verified through the GDExtension FightCore + FightProbeAdapter boundary.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const NativePack := preload("res://src/gameplay/combat/fight/native/native_pack.gd")
const SA := FightProbeAdapter.SIDE_A
const SB := FightProbeAdapter.SIDE_B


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


func test_r24_tick_block_tick_evade_and_double_block() -> void:
	# tick_block percentage-point convention (0..100)
	var f0: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({"ward_pts": 0.0, "block": 50.0}))
	f0.apply_status_spec(SA, SB, _spec("bleed", {}, 5.0))
	var hp0: float = f0.get_hp(SB)
	f0.set_t(1000)
	f0.pulse(SB)
	var unblk: float = hp0 - f0.get_hp(SB)

	var f1: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({"ward_pts": 0.0, "block": 50.0, "effects": _fx({"tick_block": 100.0})}))
	f1.apply_status_spec(SA, SB, _spec("bleed", {}, 5.0))
	var hp1: float = f1.get_hp(SB)
	f1.set_t(1000)
	f1.pulse(SB)
	var full_blk: float = hp1 - f1.get_hp(SB)

	var f2: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({"ward_pts": 0.0, "block": 50.0, "effects": _fx({"tick_block": 50.0})}))
	f2.apply_status_spec(SA, SB, _spec("bleed", {}, 5.0))
	var hp2: float = f2.get_hp(SB)
	f2.set_t(1000)
	f2.pulse(SB)
	var half_blk: float = hp2 - f2.get_hp(SB)

	assert_true(unblk > half_blk and half_blk > full_blk and full_blk >= 0.0, "tick_block 0/50/100 monotonic")
	assert_near(unblk - half_blk, 0.5 * (unblk - full_blk), 1e-6, "tick_block 50 stops half of tick_block 100")

	# tick_evade: 0 -> never evades, 100 -> evades ~60% of ticks
	var ev_off: int = 0
	var f_off: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({"evade": 0.60, "ward_pts": 0.0, "block": 0.0}))
	for i in 40:
		f_off.apply_status_spec(SA, SB, _spec("bleed", {}, 2.0))
		f_off.set_hp(SB, f_off.get_hp_max(SB))
		f_off.set_t((i + 1) * 1000)
		f_off.pulse(SB)
		if f_off.get_hp(SB) == f_off.get_hp_max(SB):
			ev_off += 1

	var ev_on: int = 0
	var f_on: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"evade": 0.60, "ward_pts": 0.0, "block": 0.0, "effects": _fx({"tick_evade": 100.0}),
	}))
	for i in 40:
		f_on.apply_status_spec(SA, SB, _spec("bleed", {}, 2.0))
		f_on.set_hp(SB, f_on.get_hp_max(SB))
		f_on.set_t((i + 1) * 1000)
		f_on.pulse(SB)
		if f_on.get_hp(SB) == f_on.get_hp_max(SB):
			ev_on += 1
	assert_eq(ev_off, 0, "tick_evade=0 never evades ticks")
	assert_true(ev_on >= 12 and ev_on <= 36, "tick_evade=100 evades ~60%% of ticks (got %d)" % ev_on)

	# double_block: triggers strictly when blocked > 0.5 * av_before (Bronze Body)
	var fsb: FightProbeAdapter = _probe(M._dummy(), M._dummy({"ward_pts": 0.0, "block": 1000.0}))
	var hpsb: float = fsb.get_hp(SB)
	fsb.defend(SA, SB, 200.0, "phys", -1, false)
	var blk_once: float = 200.0 - (hpsb - fsb.get_hp(SB))

	var fdb: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 0.0, "block": 1000.0, "effects": _fx({"double_block": 1.0}),
	}))
	var hdb0: float = fdb.get_hp(SB)
	fdb.defend(SA, SB, 100.0, "phys", -1, false)
	var dealt_hi: float = hdb0 - fdb.get_hp(SB)
	var hdb1: float = fdb.get_hp(SB)
	fdb.defend(SA, SB, 200.0, "phys", -1, false)
	var dealt_lo: float = hdb1 - fdb.get_hp(SB)
	assert_true(blk_once > 50.0 and blk_once < 100.0, "single block sits between 50 and 100")
	assert_near(dealt_hi, 0.0, 1e-6, "double_block stops >50%% hit completely")
	assert_near(dealt_lo, 200.0 - blk_once, 1e-6, "double_block does not trigger on <=50%% hit")


func test_r10_convert_least_resisted_and_deterministic_tie_break() -> void:
	var art_lr := [{"name": "adapt", "c": 1.0, "cost": 0.0, "cd": 2.0, "dtype": "phys",
		"convert": {"to": "least_resisted", "share": 1.0}}]
	var res_b := {"phys": 100.0, "fire": 50.0, "cold": -20.0, "lightning": 50.0, "force": 50.0, "chaos": 50.0, "light": 50.0}
	var f: FightProbeAdapter = _probe(M._dummy({"M": 1.0}, art_lr),
			M._dummy({"ward_pts": 0.0, "block": 0.0, "resist": res_b, "soul_res": -90.0}))
	var u_att: float = float(f.get_side_field(SA, "u_att"))
	var hp0: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	assert_near(hp0 - f.get_hp(SB), u_att * 1.20, 1e-6, "convert_to=least_resisted picks cold (-20) and skips soul (-90)")

	var art_plain := [{"name": "slash", "c": 1.0, "cost": 0.0, "cd": 2.0, "dtype": "phys"}]
	var flw: FightProbeAdapter = _probe(M._dummy({"M": 1.0, "effects": _fx({"convert_least_resisted": 1.0})}, art_plain),
			M._dummy({"ward_pts": 0.0, "block": 0.0, "resist": res_b, "soul_res": -90.0}))
	var hlw0: float = flw.get_hp(SB)
	flw.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	assert_near(hlw0 - flw.get_hp(SB), u_att * 1.20, 1e-6, "MK_CONVERT_LEAST_RESISTED picks cold (-20)")

	var res_tie := {"phys": 100.0, "fire": -10.0, "cold": -10.0, "lightning": 50.0, "force": 50.0, "chaos": 50.0, "light": 50.0}
	var ftie: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "effects": _fx({"pen": 20.0, "dtype": "fire"})}, art_lr),
		M._dummy({"ward_pts": 0.0, "block": 0.0, "resist": res_tie}))
	var htie0: float = ftie.get_hp(SB)
	ftie.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	assert_near(htie0 - ftie.get_hp(SB), u_att * 1.30, 1e-6, "deterministic tie-break picks fire over cold (DTYPES order)")


func test_r11_soul_part_x_soul_scaling_and_r32_per_art_lockout() -> void:
	var sp_art := [{"name": "sp", "c": 1.0, "cost": 0.0, "cd": 2.0, "dtype": "phys", "soul_part": 0.25}]
	var f0: FightProbeAdapter = _probe(M._dummy({"M": 1.0, "x_soul": 0.0}, sp_art),
			M._dummy({"ward_pts": 0.0, "block": 0.0, "soul_res": 0.0}))
	var u_att: float = float(f0.get_side_field(SA, "u_att"))
	var hp0: float = f0.get_hp(SB)
	f0.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	assert_near(hp0 - f0.get_hp(SB), u_att, 1e-6, "soul_part with x_soul=0 deals 1.00x")

	var f1: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "x_soul": 20.0, "effects": _fx({"x_soul": 30.0})}, sp_art),
		M._dummy({"ward_pts": 0.0, "block": 0.0, "soul_res": 0.0}))
	var hp1: float = f1.get_hp(SB)
	f1.hit(SA, SB, 1.0, "phys", 0, str(Fight.KIND_ART))
	assert_near(hp1 - f1.get_hp(SB), u_att * 1.125, 1e-6, "soul_part scales with x_soul + MK_X_SOUL (1.125x total)")

	# R32 soul_lockout_per_art
	var soul_arts := [
		{"name": "s1", "c": 0.0, "cost": 0.0, "cd": 1.0, "soul_pct": 0.03},
		{"name": "s2", "c": 0.0, "cost": 0.0, "cd": 1.0, "soul_pct": 0.03},
	]
	var fsl0: FightProbeAdapter = _probe(M._dummy({"divine_sense": 2.0}, soul_arts), M._dummy({"divine_sense": 1.0}))
	fsl0.set_art_ready(SA, 0, 1000)
	fsl0.set_art_ready(SA, 1, 1500)
	fsl0.set_basic_ready(SA, 99999)
	fsl0.set_t(1000)
	fsl0.act(SA)
	var mid0: float = fsl0.get_hp(SB)
	fsl0.set_t(1500)
	fsl0.act(SA)
	assert_near(fsl0.get_hp(SB), mid0, 1e-9, "default shared soul lockout blocks second soul art")

	var fsl1: FightProbeAdapter = _probe(
		M._dummy({"divine_sense": 2.0, "effects": _fx({"soul_lockout_per_art": 1.0})}, soul_arts),
		M._dummy({"divine_sense": 1.0}))
	fsl1.set_art_ready(SA, 0, 1000)
	fsl1.set_art_ready(SA, 1, 1500)
	fsl1.set_basic_ready(SA, 99999)
	fsl1.set_t(1000)
	fsl1.act(SA)
	var mid1: float = fsl1.get_hp(SB)
	fsl1.set_t(1500)
	fsl1.act(SA)
	assert_true(fsl1.get_hp(SB) < mid1, "soul_lockout_per_art allows second soul art to fire independently")
	var after2: float = fsl1.get_hp(SB)
	fsl1.set_art_ready(SA, 0, 1600)
	fsl1.set_art_ready(SA, 1, 99999)
	fsl1.set_t(1600)
	fsl1.act(SA)
	assert_near(fsl1.get_hp(SB), after2, 1e-9, "first soul art stays locked out within its own 1000ms lockout")


func test_r6_untargetable_and_companion_sink() -> void:
	var f: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "effects": _fx({"untargetable": 1.0}),
	}))
	var hp0: float = f.get_hp(SB)
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(f.get_hp(SB), hp0, 1e-9, "untargetable drops first 2 hits within avoid_budget")
	assert_eq(int(f.get_side_field(SB, "avoided")), 2, "avoided incremented to 2")
	f.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_true(f.get_hp(SB) < hp0, "3rd hit lands once avoid_budget spent")

	var s_art := [{"name": "sp", "c": 0.0, "cost": 0.0, "cd": 1.0, "soul_pct": 0.05}]
	var fs: FightProbeAdapter = _probe(M._dummy({"divine_sense": 2.0}, s_art), M._dummy({
		"divine_sense": 1.0, "effects": _fx({"untargetable": 1.0}),
	}))
	var hps0: float = fs.get_hp(SB)
	fs.soul_hit(SA, SB, 0)
	assert_true(fs.get_hp(SB) < hps0, "soul hit bypasses untargetable")

	var comp := [{"c": 0.5, "cd": 2.0, "dtype": "phys"}]
	var fcs1: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "companions": comp, "effects": _fx({"companion_sink": 0.50}),
	}))
	var h1: float = fcs1.get_hp(SB)
	fcs1.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	var sunk: float = h1 - fcs1.get_hp(SB)

	var fcs0: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "effects": _fx({"companion_sink": 0.50}),
	}))
	var h0: float = fcs0.get_hp(SB)
	fcs0.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	var unsunk: float = h0 - fcs0.get_hp(SB)
	assert_near(sunk, 0.5 * unsunk, 1e-6, "companion_sink diverts 50%% with companion, 0%% without")
	assert_eq(int(fcs1.get_side_field(SB, "avoided")), 1, "companion_sink increments avoided")
	assert_eq(int(fcs0.get_side_field(SB, "avoided")), 0, "companion_sink without companion does not spend avoided")


func test_r3_r25_body_stops_shield_floor_and_no_wear() -> void:
	var fbc: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "body_shield": 0.5, "effects": _fx({"body_stops_chaos": 0.80}),
	}))
	var hp0: float = fbc.get_hp(SB)
	var bb0: float = float(fbc.get_side_field(SB, "body_bar"))
	fbc.defend(SA, SB, 100.0, "chaos", -1, false)
	assert_near(bb0 - float(fbc.get_side_field(SB, "body_bar")), 50.0, 1e-6, "body_stops_chaos capped at 0.50")
	assert_near(hp0 - fbc.get_hp(SB), 50.0, 1e-6, "remaining 50 chaos reaches HP")

	var s_art := [{"name": "sp", "c": 0.0, "cost": 0.0, "cd": 1.0, "soul_pct": 0.05}]
	var fbs: FightProbeAdapter = _probe(M._dummy({"divine_sense": 2.0}, s_art), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "divine_sense": 1.0, "body_shield": 0.5,
		"effects": _fx({"body_stops_soul": 0.80}),
	}))
	var hbs0: float = fbs.get_hp(SB)
	var bbs0: float = float(fbs.get_side_field(SB, "body_bar"))
	fbs.defend(SA, SB, 100.0, "soul", -1, true)
	assert_near(bbs0 - float(fbs.get_side_field(SB, "body_bar")), 30.0, 1e-6, "body_stops_soul capped at 0.30 on soul tick")
	assert_near(hbs0 - fbs.get_hp(SB), 70.0, 1e-6, "70 soul tick reaches HP")
	var hbs1: float = fbs.get_hp(SB)
	var bbs1: float = float(fbs.get_side_field(SB, "body_bar"))
	fbs.soul_hit(SA, SB, 0)
	var sh_body: float = bbs1 - float(fbs.get_side_field(SB, "body_bar"))
	var sh_hp: float = hbs1 - fbs.get_hp(SB)
	assert_near(sh_body / (sh_body + sh_hp), 0.30, 1e-6, "body_stops_soul capped at 0.30 on soul_hit")

	# shield_floor (Eternal Glacier)
	var sh_def := [{"size": 0.10, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}]
	var fsf: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "body_shield": 0.10, "shields": sh_def,
		"effects": _fx({"shield_floor": 0.25}),
	}))
	var wmax: float = fsf.get_shield_left(SB, 0)
	var bmax: float = float(fsf.get_side_field(SB, "body_bar"))
	fsf.defend(SA, SB, wmax + bmax + 10.0, "phys", -1, false)
	var hsf_mid: float = fsf.get_hp(SB)
	fsf.defend(SA, SB, 100.0, "phys", -1, false)
	assert_near(fsf.get_shield_left(SB, 0), 0.0, 1e-9, "ward shield stays at 0")
	assert_near(float(fsf.get_side_field(SB, "body_bar")), 0.0, 1e-9, "body shield stays at 0")
	assert_near(hsf_mid - fsf.get_hp(SB), 56.25, 1e-5, "shield_floor 0.25 stops 25%% on ward + 25%% on body -> 56.25 to HP")

	# shield_no_wear (Diamond Body)
	var fnw: FightProbeAdapter = _probe(M._dummy(), M._dummy({
		"ward_pts": 0.0, "block": 0.0,
		"shields": [{"size": 0.50, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0}],
		"effects": _fx({"shield_no_wear": 1.0, "dtype": "fire"}),
	}))
	var nw_sh0: float = fnw.get_shield_left(SB, 0)
	var nw_hp0: float = fnw.get_hp(SB)
	fnw.defend(SA, SB, 50.0, "fire", -1, false)
	assert_near(fnw.get_shield_left(SB, 0), nw_sh0, 1e-9, "fire hit does not wear shield under shield_no_wear[fire]")
	assert_near(fnw.get_hp(SB), nw_hp0, 1e-9, "fire hit fully absorbed")
	fnw.defend(SA, SB, 50.0, "phys", -1, false)
	assert_near(nw_sh0 - fnw.get_shield_left(SB, 0), 50.0, 1e-6, "phys hit wears shield normally")


func test_r26_sweep_wards_and_r7_growing_counter_drain() -> void:
	var two_sh := [
		{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0},
		{"size": 1.0, "body": false, "standing": true, "stops": {}, "pieces": 1, "floor": 0.0},
	]
	var fsw: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "effects": _fx({"sweep_wards": 0.25})}),
		M._dummy({"ward_pts": 0.0, "block": 0.0, "shields": two_sh}))
	var s0: float = fsw.get_shield_left(SB, 0)
	var s1: float = fsw.get_shield_left(SB, 1)
	var u_att: float = float(fsw.get_side_field(SA, "u_att"))
	fsw.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(s0 - fsw.get_shield_left(SB, 0), 1.25 * u_att, 1e-5, "sweep_wards hits first ward + normal path (1.25x)")
	assert_near(s1 - fsw.get_shield_left(SB, 1), 0.25 * u_att, 1e-5, "sweep_wards hits second ward (0.25x)")

	var drain_act := [{"counter": {"side": "foe", "tag": "growing", "add": -1}}]
	var fgr: FightProbeAdapter = _probe(
		M._dummy(),
		M._dummy({"counters": [
			{"id": "rage", "cap": 10, "growing": true},
			{"id": "focus", "cap": 10, "growing": true},
			{"id": "static", "cap": 10, "growing": false},
		]}))
	fgr.set_counter(SB, "rage", 4.0)
	fgr.set_counter(SB, "focus", 3.0)
	fgr.set_counter(SB, "static", 5.0)
	fgr.run_actions(SA, drain_act)
	assert_near(fgr.get_counter(SB, "rage"), 3.0, 1e-9, "growing counter rage decremented")
	assert_near(fgr.get_counter(SB, "focus"), 2.0, 1e-9, "growing counter focus decremented")
	assert_near(fgr.get_counter(SB, "static"), 5.0, 1e-9, "non-growing counter untouched")


func test_r28_immunities_and_per_hit_hp_cap() -> void:
	var fcap: FightProbeAdapter = _probe(M._dummy({"M": 50.0}), M._dummy({
		"ward_pts": 0.0, "block": 0.0,
		"effects": [
			{"id": "u1", "on": "always", "do": [{"mod": {"max_hit_hp_share": 0.25}}]},
			{"id": "u2", "on": "always", "do": [{"mod": {"max_hit_hp_share": -0.10}}]},
		],
	}))
	var hp0: float = fcap.get_hp(SB)
	fcap.hit(SA, SB, 10.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(hp0 - fcap.get_hp(SB), 0.15 * fcap.get_hp_max(SB), 1e-5, "max_hit_hp_share clamps hit to 15%% hp_max")

	var fid0: FightProbeAdapter = _probe(M._dummy({"M": 1.0}), M._dummy({
		"ward_pts": 0.0, "block": 0.0, "effects": _fx({"dampen_taken": 40.0}),
	}))
	var u_att: float = float(fid0.get_side_field(SA, "u_att"))
	var hd0: float = fid0.get_hp(SB)
	fid0.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	var fid1: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "effects": _fx({"ignore_dampen": 1.0})}),
		M._dummy({"ward_pts": 0.0, "block": 0.0, "effects": _fx({"dampen_taken": 40.0})}))
	var hd1: float = fid1.get_hp(SB)
	fid1.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(hd0 - fid0.get_hp(SB), u_att / 1.40, 1e-5, "dampen_taken=40 divides by 1.40")
	assert_near(hd1 - fid1.get_hp(SB), u_att, 1e-5, "ignore_dampen bypasses dampen_taken")

	var fim: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "crit": 1.0,
			"counters": [{"id": "hl_c", "cap": 10}, {"id": "cr_c", "cap": 10}],
			"effects": [
				{"id": "hl", "on": "hit_landed", "do": [{"counter": {"id": "hl_c", "add": 1}}]},
				{"id": "cr", "on": "crit", "do": [{"counter": {"id": "cr_c", "add": 1}}]},
			]}),
		M._dummy({"ward_pts": 0.0, "block": 0.0,
			"counters": [{"id": "wh_c", "cap": 10}],
			"effects": [
				{"id": "im", "on": "always", "do": [{"mod": {"immune_foe_on_hit": 1.0}}]},
				{"id": "wh", "on": "was_hit", "do": [{"counter": {"id": "wh_c", "add": 1}}]},
			]}))
	fim.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(fim.get_counter(SA, "hl_c"), 0.0, 1e-9, "immune_foe_on_hit suppresses attacker hit_landed")
	assert_near(fim.get_counter(SA, "cr_c"), 0.0, 1e-9, "immune_foe_on_hit suppresses attacker crit")
	assert_near(fim.get_counter(SB, "wh_c"), 1.0, 1e-9, "defender was_hit still fires")


func test_r29_r33_r15d_state_override_l5_escape_and_layer_clip() -> void:
	# R29 StateDef.override_element
	var wood_art := [{"name": "leaf", "c": 1.0, "cost": 0.0, "cd": 2.0, "element": "wood", "dtype": "phys"}]
	var foe: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0,
			"states": [{"id": "fire_phase", "start": true, "override_element": "fire"}],
			"effects": [
				{"id": "m_fire", "on": "always", "do": [{"mod": {"L1": 50.0, "element": "fire"}}]},
				{"id": "m_wood", "on": "always", "do": [{"mod": {"L1": 100.0, "element": "wood"}}]},
			]}, wood_art),
		M._dummy({"ward_pts": 0.0, "block": 0.0}))
	var u_att: float = float(foe.get_side_field(SA, "u_att"))
	foe.set_art_ready(SA, 0, 1000)
	foe.set_basic_ready(SA, 99999)
	var hoe0: float = foe.get_hp(SB)
	foe.set_t(1000)
	foe.act(SA)
	assert_near(hoe0 - foe.get_hp(SB), 1.50 * u_att, 1e-5, "override_element swaps wood->fire for matching mods")

	# R29 no_conditional_l5
	var fnc: FightProbeAdapter = _probe(M._dummy({"M": 1.0, "effects": [
		{"id": "flat_l5", "on": "always", "do": [{"mod": {"L5": 20.0}}]},
		{"id": "cond_l5", "on": "always", "if": [{"read": "own.hp_share", "op": ">", "value": 0.5}],
			"do": [{"mod": {"L5": 30.0}}]},
		{"id": "no_cond", "on": "always", "do": [{"mod": {"no_conditional_l5": 1.0}}]},
	]}), M._dummy({"ward_pts": 0.0, "block": 0.0}))
	var hnc0: float = fnc.get_hp(SB)
	fnc.hit(SA, SB, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(hnc0 - fnc.get_hp(SB), 1.20 * u_att, 1e-5, "no_conditional_l5 preserves flat L5 (+20), suppresses cond L5 (+30)")

	# R33 escape_instant + escape_sure
	var esc_art := [{"name": "flee", "c": 0.0, "cost": 0.0, "cd": 2.0, "escape": 0.01}]
	var fes: FightProbeAdapter = _probe(
		M._dummy({"effects": _fx({"escape_instant": 1.0, "escape_sure": 1.0})}, esc_art),
		M._dummy({"effects": _fx({"lock": 0.90})}))
	fes.set_art_ready(SA, 0, 1000)
	fes.set_basic_ready(SA, 99999)
	fes.set_t(1000)
	fes.act(SA)
	assert_eq(int(fes.get_side_field(SA, "channel_until")), 1000, "escape_instant sets 0ms channel")
	fes.escape_rolls()
	assert_true(bool(fes.get_side_field(SA, "fled")), "escape_sure succeeds despite lock")

	var feb: FightProbeAdapter = _probe(
		M._dummy({"effects": _fx({"escape_instant": 1.0, "escape_sure": 1.0})}, esc_art),
		M._dummy())
	feb.apply_status_spec(SB, SA, _spec("bound"))
	feb.set_art_ready(SA, 0, 1000)
	feb.set_basic_ready(SA, 99999)
	feb.set_t(1000)
	feb.act(SA)
	feb.escape_rolls()
	assert_false(bool(feb.get_side_field(SA, "fled")), "Bound (no_flee) still blocks escape_sure")

	# R15d layer readables + foe_layer_clip
	var flc: FightProbeAdapter = _probe(
		M._dummy({"M": 1.0, "ward_pts": 0.0, "block": 0.0, "effects": _fx({"L2": 20.0, "foe_layer_clip": 1.1})}),
		M._dummy({"M": 1.0, "ward_pts": 0.0, "block": 0.0, "effects": _fx({"L2": 100.0})}))
	assert_near(flc.eval_read(SA, "own.layer.L2"), 20.0, 1e-6, "own.layer.L2 reads 20")
	assert_near(flc.eval_read(SA, "foe.layer.L2"), 100.0, 1e-6, "foe.layer.L2 reads 100")
	var hlc0: float = flc.get_hp(SA)
	flc.hit(SB, SA, 1.0, "phys", -1, str(Fight.KIND_ART))
	assert_near(hlc0 - flc.get_hp(SA), 1.22 * u_att, 1e-5, "foe_layer_clip 1.1 clips foe L2 from 100 to 22 (1.22x)")


func test_b3b_standard_tags_r13_readables_and_fighter_compiler() -> void:
	# STANDARD_TAGS includes all 8 new canonical tags
	for tg in ["saber", "spear", "feint", "forbidden", "demonic", "ghost", "undead", "creature"]:
		assert_true(NativePack.STANDARD_TAGS.has(tg), "NativePack.STANDARD_TAGS contains '%s'" % tg)

	# has_tag, life.*, divine_sense_lead (including ts_spent)
	var ts_art := [{"name": "ts_spend", "c": 0.0, "cost": 0.50, "cd": 2.0, "soul_pct": 0.01, "pool": "than_thuc"}]
	var f: FightProbeAdapter = _probe(
		M._dummy({"divine_sense": 0.8, "tags": ["demonic", "saber"],
			"life": {"dao_tam": 85.0, "dan_doc": 12.0, "age_years": 120.0, "soul_charges": 6.0}}, ts_art),
		M._dummy({"divine_sense": 0.4, "tags": ["creature", "ghost"], "life": {"dao_tam": 40.0}}))
	assert_near(f.eval_read(SA, "own.has_tag.demonic"), 1.0, 1e-9, "own.has_tag.demonic == 1")
	assert_near(f.eval_read(SA, "own.has_tag.ghost"), 0.0, 1e-9, "own.has_tag.ghost == 0")
	assert_near(f.eval_read(SA, "foe.has_tag.creature"), 1.0, 1e-9, "foe.has_tag.creature == 1")
	assert_near(f.eval_read(SA, "own.life.dao_tam"), 85.0, 1e-9, "own.life.dao_tam == 85")
	assert_near(f.eval_read(SA, "own.life.soul_charges"), 6.0, 1e-9, "own.life.soul_charges == 6")
	assert_near(f.eval_read(SA, "own.life.missing_stat"), 0.0, 1e-9, "absent life key defaults to 0")
	assert_near(f.eval_read(SA, "foe.life.dao_tam"), 40.0, 1e-9, "foe.life.dao_tam == 40")
	assert_near(f.eval_read(SA, "own.divine_sense_lead"), 1.0, 1e-9, "own.divine_sense_lead == 0.8/0.4 - 1 == 1.0")
	assert_near(f.eval_read(SA, "foe.divine_sense_lead"), -0.5, 1e-9, "foe.divine_sense_lead == 0.4/0.8 - 1 == -0.5")
	f.set_art_ready(SA, 0, 1000)
	f.set_basic_ready(SA, 99999)
	f.set_t(1000)
	f.act(SA)
	assert_near(f.eval_read(SA, "own.divine_sense_lead"), 0.5, 1e-9, "divine_sense_lead updates live after ts_spent (0.5)")

	# FighterCompiler -> BuildFileCompiler -> NativePack -> FightProbeAdapter end-to-end tags & life
	var gd := game_data()
	var db := WorldDB.new()
	var c := TestFixtures.character({"kim": 75.0}, 60, 1, 0)
	c.age = 145.0
	c.dan_doc = 18.5
	c.npc_traits = {"path": "demonic_path", "form": "ghost"}
	var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db, StatSheet.build(c, gd, db, null))
	assert_true(Array(bf.get("tags", [])).has("demonic"), "FighterCompiler maps demonic_path -> demonic tag")
	assert_true(Array(bf.get("tags", [])).has("ghost"), "FighterCompiler maps ghost -> ghost tag")
	var life: Dictionary = Dictionary(bf.get("life", {}))
	assert_near(float(life.get("age_years", 0.0)), 145.0, 1e-6, "FighterCompiler populates life.age_years")
	assert_near(float(life.get("dan_doc", 0.0)), 18.5, 1e-6, "FighterCompiler populates life.dan_doc")
	assert_true(life.has("dao_tam"), "FighterCompiler populates life.dao_tam")

	var k := CombatConstants.from_game_data(gd)
	var bfc := BuildFileCompiler.new(gd)
	var sim_a: Dictionary = bfc.compile(bf)
	assert_true(bfc.errors.is_empty(), "BuildFileCompiler compiles character build with tags+life cleanly: %s" % "; ".join(bfc.errors))
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(sim_a, "a")
	assert_true(loader.errors.is_empty(), "FighterProfileLoader loads compiled build cleanly: %s" % "; ".join(loader.errors))
	var pb: FighterProfile = loader.from_sim_build(M._dummy(), "b")
	var fe2e: FightProbeAdapter = FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_near(fe2e.eval_read(SA, "own.has_tag.demonic"), 1.0, 1e-9, "end-to-end FighterCompiler tag demonic readable")
	assert_near(fe2e.eval_read(SA, "own.has_tag.ghost"), 1.0, 1e-9, "end-to-end FighterCompiler tag ghost readable")
	assert_near(fe2e.eval_read(SA, "own.life.age_years"), 145.0, 1e-6, "end-to-end FighterCompiler life.age_years readable")
	assert_near(fe2e.eval_read(SA, "own.life.dan_doc"), 18.5, 1e-6, "end-to-end FighterCompiler life.dan_doc readable")
