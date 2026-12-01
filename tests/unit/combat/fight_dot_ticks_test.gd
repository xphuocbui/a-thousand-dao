extends DaoTestSuite
## Option B and Option A (user decision 2026-12-01; Combat rule 7 and Formulas F, Effects rule 9a, AC-EF-88): Burn and
## Poison deal one tick per applier and element each pulse, on the summed stacks of that applier's live batches, in the
## order of each group's first batch, with each group's stacks read when it ticks; a grant identical to the last batch
## in all but its stacks is stored with it, where nothing can tell the two apart. Ported from
## tools/design/combat_sim/test_engine.py t_dot_one_tick_per_applier and t_identical_grants_merge, same numbers.

const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")


static func _tick_dealt_counter() -> Dictionary:
	return {"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]}


static func _robe(cut: int) -> Dictionary:
	return {"id": "robe", "on": "tick_taken", "filter": {"element": "fire"}, "do": [{"cleanse": {"el": "wood", "n": cut}}]}


static func _tick_rows(f: Fight) -> Array:
	var out: Array = []
	for row in f.log_rows():
		if row.kind == FightLogRow.Kind.TICK:
			out.append([row.side, str(row.art_id), row.values[0]])
	return out


## One tick of 1 stack of [param el] from [param src] ("A" or "B") on B, for the per-stack reference amount.
static func _one_tick(a_fx: Array, b_fx: Array, src: String, el: String) -> float:
	var f: Fight = M._fight(M._dummy({"effects": a_fx, "counters": [{"id": "td"}]}), M._dummy({"effects": b_fx}), true)
	f.add_stacks(f.a if src == "A" else f.b, f.b, el, 1.0, 6.0, false)
	f.t = 1000
	f.pulse(f.b)
	return float(_tick_rows(f)[0][2])


func test_burn_ticks_once_per_applier_on_the_summed_stacks_ac_ef_88() -> void:
	var td := _tick_dealt_counter()
	var f: Fight = M._fight(M._dummy({"effects": [td], "counters": [{"id": "td"}]}), M._dummy(), true)
	f.add_stacks(f.a, f.b, "fire", 2.0, 6.0, false)
	f.add_stacks(f.b, f.b, "fire", 4.0, 6.0, false)
	f.add_stacks(f.a, f.b, "fire", 3.0, 4.0, false)
	assert_int(f.b.debuffs.size()).is_equal(3)
	f.t = 1000
	f.pulse(f.b)
	var rows: Array = _tick_rows(f)
	assert_int(rows.size()).is_equal(2)
	assert_str(str(rows[0][0])).is_equal("A")
	assert_str(str(rows[1][0])).is_equal("B")
	var one_a: float = _one_tick([td], [], "A", "fire")
	var one_b: float = _one_tick([td], [], "B", "fire")
	assert_near(float(rows[0][2]), 5.0 * one_a, 1e-9 * float(rows[0][2]), "A's tick on 5 stacks")
	assert_near(float(rows[1][2]), 4.0 * one_b, 1e-9 * float(rows[1][2]), "B's tick on 4 stacks")
	assert_near(float(f.a.counters["td"]), 1.0, 1e-9, "tick_dealt once for A")


func test_a_group_cleansed_by_an_earlier_tick_ticks_on_what_is_left() -> void:
	for pair in [[100, 0.0], [1, 2.0]]:
		var robe := _robe(int(pair[0]))
		var f: Fight = M._fight(M._dummy(), M._dummy({"effects": [robe]}), true)
		f.add_stacks(f.a, f.b, "fire", 1.0, 6.0, false)
		f.add_stacks(f.a, f.b, "wood", 3.0, 6.0, false)
		f.t = 1000
		f.pulse(f.b)
		var woods: Array = []
		for r in _tick_rows(f):
			if str(r[1]) == "wood":
				woods.append(r)
		if float(pair[1]) == 0.0:
			assert_int(woods.size()).is_equal(0)
		else:
			assert_int(woods.size()).is_equal(1)
			var one_w: float = _one_tick([], [robe], "A", "wood")
			assert_near(float(woods[0][2]), 2.0 * one_w, 1e-9 * float(woods[0][2]), "read when the group ticks")


func test_identical_grants_are_stored_as_one_batch() -> void:
	var f: Fight = M._fight(M._dummy(), M._dummy())
	f.add_stacks(f.a, f.b, "ice", 1.0, 6.0, false)
	var one: float = f.b.dsum("cost_up")   # fills the cached sum
	f.add_stacks(f.a, f.b, "ice", 2.0, 6.0, false)
	assert_int(f.b.debuffs.size()).is_equal(1)
	assert_near(f.b.debuffs[0].n, 3.0, 1e-12)
	assert_near(f.b.dsum("cost_up"), 3.0 * one, 1e-12, "the cached sum is not stale after a merge")
	f.add_stacks(f.a, f.b, "ice", 1.0, 4.0, false)
	f.add_stacks(f.a, f.b, "wood", 1.0, 6.0, false)
	f.add_stacks(f.a, f.b, "ice", 1.0, 6.0, false)
	assert_int(f.b.debuffs.size()).is_equal(4)   # another length or element stays apart; only the last is joined
	f.add_stacks(f.a, f.b, "ice", 0.5, 6.0, false)
	assert_int(f.b.debuffs.size()).is_equal(5)   # fractional debuff stacks stay apart
	f.add_stacks(f.a, f.b, "ice", 1.0, 6.0, false, "talisman")
	assert_int(f.b.debuffs.size()).is_equal(6)   # another mark stays apart
	f.add_stacks(f.a, f.a, "fire", 1.5, 6.0, true)
	f.add_stacks(f.a, f.a, "fire", 1.5, 6.0, true)
	assert_int(f.a.buffs.size()).is_equal(1)   # buffs join on any stacks
	assert_near(f.a.buffs[0].n, 3.0, 1e-12)


func test_identical_grants_stay_apart_where_a_batch_count_is_read() -> void:
	var ended := {"id": "e", "on": "batch_ended", "do": []}
	var f: Fight = M._fight(M._dummy({"effects": [ended]}), M._dummy())
	f.add_stacks(f.a, f.b, "fire", 1.0, 6.0, false)
	f.add_stacks(f.a, f.b, "fire", 1.0, 6.0, false)
	assert_int(f.b.debuffs.size()).is_equal(2)   # a batch_ended listener hears each batch
	var f2: Fight = M._fight(M._dummy(), M._dummy({"effects": [ended]}))
	f2.add_stacks(f2.a, f2.b, "fire", 1.0, 6.0, false)
	f2.add_stacks(f2.a, f2.b, "fire", 1.0, 6.0, false)
	assert_int(f2.b.debuffs.size()).is_equal(2)   # so does the holder's: Move the Sickness makes the batches its own
	var g: Fight = M._fight(M._dummy(), M._dummy({"cleanse_share": 0.5}))
	g.add_stacks(g.a, g.b, "fire", 1.0, 6.0, false)
	g.add_stacks(g.a, g.b, "fire", 1.0, 6.0, false)
	assert_int(g.b.debuffs.size()).is_equal(2)   # a cleanse share floors each batch
	var h: Fight = M._fight(M._dummy(), M._dummy())
	h.a.protect["fire"] = {"for_first": null, "swap_buff": true}
	h.add_stacks(h.a, h.b, "fire", 1.0, 6.0, false)
	h.add_stacks(h.a, h.b, "fire", 1.0, 6.0, false)
	assert_int(h.b.debuffs.size()).is_equal(2)   # Embers Never Die takes buff stacks per batch
