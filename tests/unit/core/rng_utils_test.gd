extends DaoTestSuite
## Unit tests for System #2 Deterministic Simulation Core — RngUtils P0 hardening
## (design/gdd/deterministic-sim-core.md AC-SC-01..AC-SC-07, ADR-0002 Decisions 4 & 6).


func test_stable_hash_exact_vectors_including_long_input_ac_sc_01() -> void:
	assert_eq(RngUtils.stable_hash(""), 2166136261, "empty string")
	assert_eq(RngUtils.stable_hash("a"), 3826002220, "'a'")
	assert_eq(RngUtils.stable_hash("foobar"), 3214735720, "'foobar'")
	assert_eq(RngUtils.stable_hash("variant:thien_kiep"), 1474574704, "variant key")
	assert_eq(RngUtils.stable_hash("2:Kim"), 3311430612, "market par key")
	assert_eq(RngUtils.stable_hash("Tông môn"), 1665069007, "Vietnamese UTF-8")
	assert_eq(RngUtils.stable_hash("x".repeat(10000)), 1991985157, "long key pinned to 0x76BB4805")


func test_chance_short_circuits_with_zero_draws_on_degenerate_probs_ac_sc_05() -> void:
	var r := rng(4242)
	var before_state: int = r.state
	for p in [-0.5, 0.0, -0.0, NAN]:
		assert_false(RngUtils.chance(r, p), "chance(%s) is false" % str(p))
		assert_eq(r.state, before_state, "chance(%s) consumes 0 RNG draws" % str(p))
	for p in [1.0, 1.5, INF]:
		assert_true(RngUtils.chance(r, p), "chance(%s) is true" % str(p))
		assert_eq(r.state, before_state, "chance(%s) consumes 0 RNG draws" % str(p))


func test_chance_interior_probability_consumes_one_draw_strict_less_than_ac_sc_05() -> void:
	var r := rng(1337)
	var ref := rng(1337)
	var trues: int = 0
	for _i in 100:
		var got: bool = RngUtils.chance(r, 0.35)
		var expected: bool = ref.randf() < 0.35
		assert_eq(got, expected, "strict < comparison matches ref rng")
		assert_eq(r.state, ref.state, "exact 1 draw consumed")
		if got:
			trues += 1
	assert_true(trues > 10 and trues < 65, "interior probability fires reasonably (%d/100)" % trues)


func test_weighted_index_empty_non_positive_and_basic_distribution_ac_sc_02a() -> void:
	var r := rng(101)
	var st: int = r.state
	assert_eq(RngUtils.weighted_index(r, []), -1, "empty returns -1")
	assert_eq(r.state, st, "empty consumes 0 draws")
	assert_eq(RngUtils.weighted_index(r, [0.0, 0.0]), -1, "all zero returns -1")
	assert_eq(r.state, st, "all zero consumes 0 draws")
	assert_eq(RngUtils.weighted_index(r, [-2.0, -1.0]), -1, "all negative returns -1")
	assert_eq(r.state, st, "all negative consumes 0 draws")

	var ref := rng(101)
	for _i in 50:
		var idx: int = RngUtils.weighted_index(r, [50.0, 30.0, 20.0])
		var roll: float = ref.randf() * 100.0
		var exp_idx: int = 0 if roll < 50.0 else (1 if roll < 80.0 else 2)
		assert_eq(idx, exp_idx, "matches reference CDF")
		assert_eq(r.state, ref.state, "exact 1 draw consumed")

	for _i in 50:
		assert_eq(RngUtils.weighted_index(r, [-5.0, 10.0, -1.0]), 1, "mixed negatives always pick positive index")


func test_weighted_index_trailing_zero_leading_zero_and_non_finite_guards_ac_sc_03() -> void:
	# Trailing 0-weight fallback at u = 1.0 and IEEE-754 float64 sum remainder at u = 1 - 2^-53
	assert_eq(RngUtils._weighted_index_from_unit(1.0, [10.0, 0.0]), 0, "u=1.0 never picks trailing zero")
	assert_eq(RngUtils._weighted_index_from_unit(1.0, [5.0, 0.0, -3.0]), 0, "u=1.0 returns last positive index")
	var u_near_one: float = 1.0 - pow(2.0, -53)
	assert_eq(RngUtils._weighted_index_from_unit(u_near_one, [0.1, 0.2, 0.3, 0.0]), 2, "float64 remainder returns 2, never trailing 0")
	assert_eq(RngUtils._weighted_index_from_unit(1.0, [0.1, 0.2, 0.3, 0.0]), 2, "u=1.0 returns 2, never trailing 0")

	# Leading 0-weight never picked at u = 0.0
	assert_eq(RngUtils._weighted_index_from_unit(0.0, [0.0, 5.0]), 1, "u=0.0 skips leading zero")
	assert_eq(RngUtils._weighted_index_from_unit(0.0, [0.0, -2.0, 3.0, 0.0]), 2, "u=0.0 skips leading zeros and negatives")

	# Non-finite weights & total overflow return -1 with 0 RNG draws (pre-maxf finite guard)
	var r := rng(9001)
	var before: int = r.state
	var bad_cases: Array = [
		[1e308, 1e308],
		[INF, 10.0],
		[-INF, 10.0],
		[NAN, 1.0],
		[NAN, 1000.0, 0.0],
	]
	for weights in bad_cases:
		assert_eq(RngUtils.weighted_index(r, weights), -1, "invalid weights %s return -1" % str(weights))
		assert_eq(r.state, before, "invalid weights %s consume 0 draws" % str(weights))
		assert_eq(RngUtils._weighted_index_from_unit(0.5, weights), -1, "unit seam rejects %s" % str(weights))


func test_weighted_pick_defaults_custom_key_and_guards_ac_sc_02b() -> void:
	var r := rng(77)
	var st: int = r.state
	assert_eq(RngUtils.weighted_pick(r, []), null, "empty returns null")
	assert_eq(r.state, st, "empty consumes 0 draws")
	assert_eq(RngUtils.weighted_pick(r, [{"id": "a", "weight": 0.0}]), null, "zero returns null")
	assert_eq(r.state, st, "zero consumes 0 draws")
	assert_eq(RngUtils.weighted_pick(r, [{"id": "bad", "weight": null}]), null, "null weight returns null safely")
	assert_eq(r.state, st, "null weight consumes 0 draws")

	# Fixed seed list of 200 seeds: default weight 1.0 vs explicit weight 1.0
	var default_hits: int = 0
	for s in 200:
		var pick: Dictionary = RngUtils.weighted_pick(rng(1000 + s), [{"id": "explicit", "weight": 1.0}, {"id": "default"}])
		if str(pick.id) == "default":
			default_hits += 1
	assert_true(default_hits >= 75 and default_hits <= 125, "default weight 1.0 balanced (%d/200)" % default_hits)

	# Custom key "prio"
	var high_hits: int = 0
	for s in 200:
		var r1 := rng(2000 + s)
		var r2 := rng(2000 + s)
		var items := [{"id": "low", "prio": 1.0}, {"id": "high", "prio": 9.0}]
		var picked: Dictionary = RngUtils.weighted_pick(r1, items, "prio")
		var exp_i: int = RngUtils.weighted_index(r2, [1.0, 9.0])
		assert_eq(picked.id, items[exp_i].id, "custom key matches weighted_index")
		if str(picked.id) == "high":
			high_hits += 1
	assert_true(high_hits > 140, "high priority chosen strictly more often (%d/200)" % high_hits)


func test_pick_range_f_normal_clamped_and_shuffled_ac_sc_04_06_07() -> void:
	var r := rng(42)
	var st: int = r.state
	assert_eq(RngUtils.pick(r, []), null, "pick empty returns null")
	assert_eq(r.state, st, "pick empty consumes 0 draws")

	var ref := rng(42)
	var items := ["a", "b", "c", "d"]
	for _i in 20:
		assert_eq(RngUtils.pick(r, items), items[ref.randi_range(0, 3)], "pick matches ref")
		assert_eq(r.state, ref.state, "pick state matches ref")

	# range_f
	for bounds in [[-10.0, -2.0], [0.0, 5.0], [3.5, 3.5]]:
		for _i in 20:
			var v: float = RngUtils.range_f(r, bounds)
			var exp_v: float = ref.randf_range(float(bounds[0]), float(bounds[1]))
			assert_eq(v, exp_v, "range_f matches ref")
			assert_true(v >= float(bounds[0]) and v <= float(bounds[1]), "range_f in bounds")
			assert_eq(r.state, ref.state, "range_f state matches ref")

	# normal_clamped
	for _i in 50:
		var n1: float = RngUtils.normal_clamped(r, 50.0, 15.0, 1.0, 100.0)
		assert_true(n1 >= 1.0 and n1 <= 100.0, "normal_clamped in [1, 100]")
		assert_eq(RngUtils.normal_clamped(r, 120.0, 0.0, 1.0, 100.0), 100.0, "sd=0 clamps mean to hi")
		assert_eq(RngUtils.normal_clamped(r, 50.0, 10.0, 25.0, 25.0), 25.0, "collapsed interval returns 25")

	# shuffled
	var rs := rng(42)
	var src := [1, 2, 3, 4, 5]
	var out: Array = RngUtils.shuffled(rs, src)
	assert_eq(src, [1, 2, 3, 4, 5], "input not mutated")
	assert_true(out != [1, 2, 3, 4, 5], "seed 42 produces a non-identity permutation")
	var sorted_out := out.duplicate()
	sorted_out.sort()
	assert_eq(sorted_out, src, "same multiset")
	assert_eq(RngUtils.shuffled(rng(42), src), out, "reproducible from seed 42")
	var st_empty: int = rs.state
	assert_eq(RngUtils.shuffled(rs, []), [], "empty shuffled")
	assert_eq(RngUtils.shuffled(rs, [99]), [99], "singleton shuffled")
	assert_eq(rs.state, st_empty, "0 and 1 element shuffled consume 0 draws")


func test_keyed_rng_and_keyed_index_eliminate_modulo_bias() -> void:
	assert_eq(RngUtils.keyed_index("any", 0), -1, "count 0 returns -1")
	assert_eq(RngUtils.keyed_index("any", -5), -1, "negative count returns -1")
	assert_eq(RngUtils.keyed_index("any", 1), 0, "count 1 returns 0")

	# Determinism and keyed_rng equivalence
	for k in ["slot:42:a", "slot:42:b", "choice:7:ev1:p1:12"]:
		var r1: RandomNumberGenerator = RngUtils.keyed_rng(k)
		var r2: RandomNumberGenerator = RngUtils.keyed_rng(k)
		assert_eq(r1.seed, RngUtils.stable_hash(k), "keyed_rng seeds via stable_hash")
		assert_eq(r1.randi(), r2.randi(), "keyed_rng is reproducible")
		assert_eq(RngUtils.keyed_index(k, 17), RngUtils.keyed_rng(k).randi_range(0, 16), "keyed_index matches keyed_rng")

	# Even-modulus parity test: keys with identical LSB parity still yield both 0 and 1 under keyed_index(k, 2)
	# (Under direct stable_hash(k) % 2, keys differing only in high bytes or even-diff bytes have biased bit 0.)
	var c0: int = 0
	var c1: int = 0
	for i in 100:
		# All keys have even ASCII code on last char ("a0", "a2", ..., or two-char even step) -> same bit-0 parity!
		var idx: int = RngUtils.keyed_index("parity_test:%d" % (i * 2), 2)
		assert_true(idx == 0 or idx == 1, "index in [0, 1]")
		if idx == 0:
			c0 += 1
		else:
			c1 += 1
	assert_true(c0 >= 30 and c1 >= 30, "keyed_index(k, 2) has balanced spread even on equal-parity keys (%d / %d)" % [c0, c1])


func test_per_life_keyed_streams_embed_game_seed_and_avoid_leading_zero_bugs() -> void:
	var gd := game_data()

	# 1. NpcTraits.pick_choice embeds game_seed and never picks a leading 0-weight choice
	var honest := {"id": "p_honest", "npc_traits": {"personality": ["honest"], "calling": "", "fate": [], "gained": []}}
	var choices_zero_first := [
		{"base": 1.0, "tags": ["deceitful"]},  # weight 0.0 for honest
		{"base": 1.0, "tags": ["cautious"]},   # positive weight
	]
	for s in 50:
		assert_eq(NpcTraits.pick_choice(gd, honest, choices_zero_first, "ev_lie", s, 42), 1,
			"leading 0-weight choice never picked (season %d)" % s)

	var p := {"id": "p_var", "npc_traits": {"personality": ["wrathful"], "calling": "", "fate": [], "gained": []}}
	var multi := [
		{"base": 1.0, "tags": ["aggressive"]},
		{"base": 1.0, "tags": ["cautious"]},
		{"base": 1.0, "tags": ["merciful"]},
	]
	var same_a: int = NpcTraits.pick_choice(gd, p, multi, "ev_duel", 10, 42)
	var same_b: int = NpcTraits.pick_choice(gd, p, multi, "ev_duel", 10, 42)
	assert_eq(same_a, same_b, "pick_choice deterministic for same game_seed")
	var diverged: bool = false
	for gs in range(43, 120):
		if NpcTraits.pick_choice(gd, p, multi, "ev_duel", 10, gs) != same_a:
			diverged = true
			break
	assert_true(diverged, "pick_choice diverges across different game_seed values")

	# 2. QuestService._stage_reward_rng embeds game_seed
	var db1 := WorldDB.new()
	db1.put("world", {"id": "w_meta", "seed": 42})
	var db2 := WorldDB.new()
	db2.put("world", {"id": "w_meta", "seed": 43})
	var qs1 := QuestService.new(gd, db1)
	var qs2 := QuestService.new(gd, db2)
	var q := {"id": "q_100"}
	assert_true(qs1._stage_reward_rng(q, 0).seed != qs2._stage_reward_rng(q, 0).seed,
		"QuestService._stage_reward_rng seed differs when w_meta.seed differs")
	assert_true(qs1._stage_reward_rng({"id": "q_100", "game_seed": 100}, 0).seed != qs1._stage_reward_rng({"id": "q_100", "game_seed": 101}, 0).seed,
		"QuestService._stage_reward_rng seed differs when quest.game_seed differs")

	# 3. EventResolver._game_seed() reads rating_clock / w_meta.seed
	var er1 := EventResolver.new(gd, db1, null, ItemFactory.new(gd))
	var er2 := EventResolver.new(gd, db2, null, ItemFactory.new(gd))
	assert_eq(er1._game_seed(), "42", "EventResolver reads w_meta.seed")
	assert_eq(er2._game_seed(), "43", "EventResolver distinguishes w_meta.seed")
	er1.rating_clock = func() -> Array: return [777, 10]
	assert_eq(er1._game_seed(), "777", "EventResolver prefers rating_clock game_seed")

	# 4. Diagrams.manual_pick uses RngUtils.weighted_index and produces valid deterministic picks
	var d1: String = Diagrams.manual_pick(gd, rng(55), 2)
	var d2: String = Diagrams.manual_pick(gd, rng(55), 2)
	assert_true(d1 != "" and d1 == d2, "Diagrams.manual_pick deterministic for fixed seed")


func test_stable_hash_matches_the_fnv1a_test_vectors() -> void:
	# boundary values: the exact numbers are the point (ADR-0002 decision 4)
	assert_eq(RngUtils.stable_hash(""), 2166136261, "empty string is the offset basis")
	assert_eq(RngUtils.stable_hash("a"), 3826002220, "'a' is 0xe40c292c")
	assert_eq(RngUtils.stable_hash("foobar"), 3214735720, "'foobar' is 0xbf9cf968")


func test_stable_hash_pins_game_keys_including_vietnamese_text() -> void:
	assert_eq(RngUtils.stable_hash("variant:thien_kiep"), 1474574704, "a map variant key")
	assert_eq(RngUtils.stable_hash("2:Kim"), 3311430612, "a market par key")
	assert_eq(RngUtils.stable_hash("Tông môn"), 1665069007, "UTF-8 bytes, not code points")


func test_stable_hash_stays_in_32_bits_for_long_keys() -> void:
	var h: int = RngUtils.stable_hash("x".repeat(10000))
	assert_true(h >= 0 and h <= 0xFFFFFFFF, "in range: %d" % h)
