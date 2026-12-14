extends DaoTestSuite
## Option B and Option A (user decision 2026-12-01; Combat rule 7 and Formulas F, Effects rule 9a, AC-EF-88): Burn and
## Poison deal one tick per applier and element each pulse, on the summed stacks of that applier's live batches, in the
## order of each group's first batch, with each group's stacks read when it ticks; a grant identical to the last batch
## in all but its stacks is stored with it, where nothing can tell the two apart. Ported from
## tools/design/combat_sim/test_engine.py t_dot_one_tick_per_applier and t_identical_grants_merge, same numbers.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const SIDE_A := FightProbeAdapter.SIDE_A
const SIDE_B := FightProbeAdapter.SIDE_B


static func _tick_dealt_counter() -> Dictionary:
	return {"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]}


static func _robe(cut: int) -> Dictionary:
	return {"id": "robe", "on": "tick_taken", "filter": {"element": "fire"}, "do": [{"cleanse": {"el": "wood", "n": cut}}]}


static func _tick_rows(p: FightProbeAdapter) -> Array:
	var out: Array = []
	for row in p.log_rows():
		if row.kind == FightLogRow.Kind.TICK:
			out.append([row.side, str(row.art_id), row.values[0]])
	return out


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


## One tick of 1 stack of [param el] from [param src] ("A" or "B") on B, for the per-stack reference amount.
func _one_tick(a_fx: Array, b_fx: Array, src: String, el: String) -> float:
	var p: FightProbeAdapter = _probe(M._dummy({"effects": a_fx, "counters": [{"id": "td"}]}), M._dummy({"effects": b_fx}), true)
	p.add_stacks(SIDE_A if src == "A" else SIDE_B, SIDE_B, el, 1.0, 6.0, false)
	p.set_t(1000)
	p.pulse(SIDE_B)
	return float(_tick_rows(p)[0][2])


func test_burn_ticks_once_per_applier_on_the_summed_stacks_ac_ef_88() -> void:
	var td := _tick_dealt_counter()
	var p: FightProbeAdapter = _probe(M._dummy({"effects": [td], "counters": [{"id": "td"}]}), M._dummy(), true)
	p.add_stacks(SIDE_A, SIDE_B, "fire", 2.0, 6.0, false)
	p.add_stacks(SIDE_B, SIDE_B, "fire", 4.0, 6.0, false)
	p.add_stacks(SIDE_A, SIDE_B, "fire", 3.0, 4.0, false)
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(3)
	p.set_t(1000)
	p.pulse(SIDE_B)
	var rows: Array = _tick_rows(p)
	assert_int(rows.size()).is_equal(2)
	assert_str(str(rows[0][0])).is_equal("A")
	assert_str(str(rows[1][0])).is_equal("B")
	var one_a: float = _one_tick([td], [], "A", "fire")
	var one_b: float = _one_tick([td], [], "B", "fire")
	assert_near(float(rows[0][2]), 5.0 * one_a, 1e-9 * float(rows[0][2]), "A's tick on 5 stacks")
	assert_near(float(rows[1][2]), 4.0 * one_b, 1e-9 * float(rows[1][2]), "B's tick on 4 stacks")
	assert_near(p.get_counter(SIDE_A, "td"), 1.0, 1e-9, "tick_dealt once for A")


func test_a_group_cleansed_by_an_earlier_tick_ticks_on_what_is_left() -> void:
	for pair in [[100, 0.0], [1, 2.0]]:
		var robe := _robe(int(pair[0]))
		var p: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [robe]}), true)
		p.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
		p.add_stacks(SIDE_A, SIDE_B, "wood", 3.0, 6.0, false)
		p.set_t(1000)
		p.pulse(SIDE_B)
		var woods: Array = []
		for r in _tick_rows(p):
			if str(r[1]) == "wood":
				woods.append(r)
		if float(pair[1]) == 0.0:
			assert_int(woods.size()).is_equal(0)
		else:
			assert_int(woods.size()).is_equal(1)
			var one_w: float = _one_tick([], [robe], "A", "wood")
			assert_near(float(woods[0][2]), 2.0 * one_w, 1e-9 * float(woods[0][2]), "read when the group ticks")


func test_identical_grants_are_stored_as_one_batch() -> void:
	var p: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	p.add_stacks(SIDE_A, SIDE_B, "ice", 1.0, 6.0, false)
	var one: float = p.dsum(SIDE_B, "cost_up")   # fills the cached sum
	p.add_stacks(SIDE_A, SIDE_B, "ice", 2.0, 6.0, false)
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(1)
	assert_near(float(p.get_debuff_batch(SIDE_B, 0)["n"]), 3.0, 1e-12)
	assert_near(p.dsum(SIDE_B, "cost_up"), 3.0 * one, 1e-12, "the cached sum is not stale after a merge")
	p.add_stacks(SIDE_A, SIDE_B, "ice", 1.0, 4.0, false)
	p.add_stacks(SIDE_A, SIDE_B, "wood", 1.0, 6.0, false)
	p.add_stacks(SIDE_A, SIDE_B, "ice", 1.0, 6.0, false)
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(4)   # another length or element stays apart; only the last is joined
	p.add_stacks(SIDE_A, SIDE_B, "ice", 0.5, 6.0, false)
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(5)   # fractional debuff stacks stay apart
	p.add_stacks(SIDE_A, SIDE_B, "ice", 1.0, 6.0, false, "talisman")
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(6)   # another mark stays apart
	p.add_stacks(SIDE_A, SIDE_A, "fire", 1.5, 6.0, true)
	p.add_stacks(SIDE_A, SIDE_A, "fire", 1.5, 6.0, true)
	assert_int(p.get_buff_count(SIDE_A)).is_equal(1)   # buffs join on any stacks
	assert_near(float(p.get_buff_batch(SIDE_A, 0)["n"]), 3.0, 1e-12)


func test_identical_grants_stay_apart_where_a_batch_count_is_read() -> void:
	var ended := {"id": "e", "on": "batch_ended", "do": []}
	var p: FightProbeAdapter = _probe(M._dummy({"effects": [ended]}), M._dummy())
	p.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	p.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	assert_int(p.get_debuff_count(SIDE_B)).is_equal(2)   # a batch_ended listener hears each batch
	var p2: FightProbeAdapter = _probe(M._dummy(), M._dummy({"effects": [ended]}))
	p2.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	p2.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	assert_int(p2.get_debuff_count(SIDE_B)).is_equal(2)   # so does the holder's: Move the Sickness makes the batches its own
	var g: FightProbeAdapter = _probe(M._dummy(), M._dummy({"cleanse_share": 0.5}))
	g.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	g.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	assert_int(g.get_debuff_count(SIDE_B)).is_equal(2)   # a cleanse share floors each batch
	var h: FightProbeAdapter = _probe(M._dummy(), M._dummy())
	h.set_protect_swap(SIDE_A, "fire", true)
	h.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	h.add_stacks(SIDE_A, SIDE_B, "fire", 1.0, 6.0, false)
	assert_int(h.get_debuff_count(SIDE_B)).is_equal(2)   # Embers Never Die takes buff stacks per batch
