extends DaoTestSuite
## Unit tests for System #2 Deterministic Simulation Core — Breakdown P0 hardening
## (design/gdd/deterministic-sim-core.md AC-SC-08..AC-SC-11b, AC-SC-10T, AC-SC-11T; ADR-0013 Decision 2).


func test_sequential_arithmetic_base_add_mul_ac_sc_08() -> void:
	var b := Breakdown.new("Tu luyện / mùa")
	b.base("Realm base", 10.0).mul("Linh căn curve", 0.6).add("Flat", 2.0)
	assert_near(b.total, 8.0, 1e-12, "running total is 8.0")
	assert_eq(b.steps.size(), 3, "three steps recorded")
	assert_eq(b.steps[0], {"label": "Realm base", "op": "=", "value": 10.0, "after": 10.0}, "base step")
	assert_eq(b.steps[1], {"label": "Linh căn curve", "op": "x", "value": 0.6, "after": 6.0}, "mul step")
	assert_eq(b.steps[2], {"label": "Flat", "op": "+", "value": 2.0, "after": 8.0}, "add step")


func test_add_pct_elision_compounding_and_structured_pct_metadata_ac_sc_09() -> void:
	var b := Breakdown.new("Rate")
	b.base("Base", 100.0)
	b.add_pct("Zero", 0.0)
	b.add_pct("Tiny", 1e-7)
	assert_eq(b.steps.size(), 1, "zero and near-zero pct elided")
	assert_near(b.total, 100.0, 1e-12, "total unchanged")

	b.add_pct("A", 20.0).add_pct("B", 20.0)
	assert_near(b.total, 144.0, 1e-9, "compounding +20% then +20% = 144")
	assert_eq(b.steps.size(), 3, "two pct steps appended")
	var d: Dictionary = b.to_dict()
	assert_eq(d.steps[1].label, "A", "step label is unpolluted")
	assert_eq(d.steps[1].op, "x", "add_pct keeps op='x'")
	assert_near(float(d.steps[1].pct), 20.0, 1e-9, "raw pct stored")
	assert_near(float(d.steps[1].value), 1.2, 1e-9, "factor value stored")

	var ls := b.lines()
	assert_true(ls[2].contains("A (+20.0%)"), "plain-text lines() formats pct suffix: %s" % ls[2])
	assert_true(ls[3].contains("B (+20.0%)"), "plain-text lines() formats second pct suffix: %s" % ls[3])


func test_clamp_to_baseline_noop_and_bounds_ac_sc_10() -> void:
	var interior := Breakdown.new().base("Base", 50.0).clamp_to(1.0, 100.0)
	assert_eq(interior.steps.size(), 1, "interior clamp records 0 steps")
	assert_near(interior.total, 50.0, 1e-12, "interior total unchanged")

	var at_lo := Breakdown.new().base("Edge", 1.0).clamp_to(1.0, 100.0)
	assert_eq(at_lo.steps.size(), 1, "exact floor records 0 steps")

	var at_hi := Breakdown.new().base("Cap", 100.0).clamp_to(1.0, 100.0)
	assert_eq(at_hi.steps.size(), 1, "exact ceiling records 0 steps")

	var neg := Breakdown.new().base("Neg", -5.0).clamp_to(1.0, 100.0)
	assert_near(neg.total, 1.0, 1e-12, "clamped up to floor")
	assert_eq(neg.steps.size(), 2, "one clamp step appended")
	assert_eq(neg.steps[1].clamped_side, "floor", "clamped_side is floor")

	var high := Breakdown.new().base("High", 140.5).clamp_to(1.0, 100.0)
	assert_near(high.total, 100.0, 1e-12, "clamped down to ceiling")
	assert_eq(high.steps.size(), 2, "one clamp step appended")
	assert_eq(high.steps[1].clamped_side, "ceil", "clamped_side is ceil")


func test_clamp_to_high_magnitude_fixed_epsilon_and_structured_metadata_ac_sc_10t() -> void:
	# High-magnitude clamp >= 10^5 must NOT be silently elided by relative is_equal_approx
	var high := Breakdown.new("Power").base("High", 1000005.0).clamp_to(0.0, 1000000.0)
	assert_near(high.total, 1000000.0, 1e-9, "clamped to 1,000,000")
	var hd: Dictionary = high.to_dict()
	assert_eq(hd.steps.size(), 2, "high-magnitude 5-point clamp step recorded")
	var hs: Dictionary = hd.steps[-1]
	assert_eq(hs.op, "clamp", "op is clamp")
	assert_eq(hs.label, "clamp", "label is unpolluted 'clamp'")
	assert_eq(float(hs.lo), 0.0, "lo metadata")
	assert_eq(float(hs.hi), 1000000.0, "hi metadata")
	assert_eq(hs.bound_kind, "range", "finite range bound_kind")
	assert_eq(hs.clamped_side, "ceil", "clamped_side is ceil")

	# Floor-only one-sided INF clamp
	var neg := Breakdown.new("Rate").base("Neg", -2.0).clamp_to(0.0, INF)
	assert_near(neg.total, 0.0, 1e-12, "clamped to 0.0")
	var ns: Dictionary = neg.to_dict().steps[-1]
	assert_eq(ns.label, "clamp", "unpolluted default label")
	assert_eq(float(ns.lo), 0.0, "floor lo")
	assert_true(is_inf(float(ns.hi)) and float(ns.hi) > 0.0, "floor hi is +INF")
	assert_eq(ns.bound_kind, "floor", "bound_kind is floor")
	assert_eq(ns.clamped_side, "floor", "clamped_side is floor")

	# Ceiling-only one-sided -INF clamp with custom label
	var over := Breakdown.new("Cap").base("Over", 250.0).clamp_to(-INF, 100.0, "Realm cap")
	assert_near(over.total, 100.0, 1e-12, "clamped to 100.0")
	var os: Dictionary = over.to_dict().steps[-1]
	assert_eq(os.label, "Realm cap", "custom label preserved")
	assert_true(is_inf(float(os.lo)) and float(os.lo) < 0.0, "ceil lo is -INF")
	assert_eq(float(os.hi), 100.0, "ceil hi")
	assert_eq(os.bound_kind, "ceil", "bound_kind is ceil")
	assert_eq(os.clamped_side, "ceil", "clamped_side is ceil")

	# Explicit bound_kind override parameter
	var custom_bk := Breakdown.new().base("Over", 20.0).clamp_to(0.0, 10.0, "Cap", "soft_cap")
	assert_eq(custom_bk.to_dict().steps[-1].bound_kind, "soft_cap", "explicit bound_kind preserved")


func test_clamp_to_hoisted_guard_leaves_total_unmutated_on_nan_inverted_degenerate_inf_ac_sc_10t() -> void:
	# NAN total
	var bad := Breakdown.new().base("Bad", NAN).clamp_to(1.0, 100.0)
	assert_true(is_nan(bad.total), "NAN total remains NAN")
	assert_eq(bad.steps.size(), 1, "0 clamp steps appended on NAN total")

	# NAN bounds
	var nan_lo := Breakdown.new().base("Ok", 5.0).clamp_to(NAN, 10.0)
	assert_eq(nan_lo.total, 5.0, "NAN lo leaves total unmutated")
	assert_eq(nan_lo.steps.size(), 1, "0 clamp steps on NAN lo")

	var nan_hi := Breakdown.new().base("Ok", 5.0).clamp_to(0.0, NAN)
	assert_eq(nan_hi.total, 5.0, "NAN hi leaves total unmutated")
	assert_eq(nan_hi.steps.size(), 1, "0 clamp steps on NAN hi")

	# Inverted bounds lo > hi
	var inv := Breakdown.new().base("Ok", 5.0).clamp_to(10.0, 1.0)
	assert_eq(inv.total, 5.0, "inverted lo > hi leaves total unmutated")
	assert_eq(inv.steps.size(), 1, "0 clamp steps on inverted bounds")

	# Degenerate [+INF, +INF] and [-INF, -INF]
	var pos_inf := Breakdown.new().base("Ok", 5.0).clamp_to(INF, INF)
	assert_eq(pos_inf.total, 5.0, "[INF, INF] leaves total unmutated")
	assert_eq(pos_inf.steps.size(), 1, "0 clamp steps on [INF, INF]")

	var neg_inf := Breakdown.new().base("Ok", 5.0).clamp_to(-INF, -INF)
	assert_eq(neg_inf.total, 5.0, "[-INF, -INF] leaves total unmutated")
	assert_eq(neg_inf.steps.size(), 1, "0 clamp steps on [-INF, -INF]")


func test_negative_zero_normalization() -> void:
	var b := Breakdown.new().base("NegZero", -0.0)
	assert_true(1.0 / b.total > 0.0, "base(-0.0) normalizes total to +0.0")
	assert_true(1.0 / float(b.steps[0].value) > 0.0, "step value normalized to +0.0")

	var b2 := Breakdown.new().base("Pos", 5.0).mul("NegZero", -0.0)
	assert_true(1.0 / b2.total > 0.0, "mul(-0.0) normalizes total to +0.0")

	var b3 := Breakdown.new().base("Neg", -5.0).clamp_to(-0.0, 10.0)
	assert_true(1.0 / b3.total > 0.0, "clamp_to(-0.0, 10.0) normalizes total to +0.0")
	assert_true(1.0 / float(b3.steps[1].lo) > 0.0, "clamp step lo normalized to +0.0")


func test_fmt_fixed_epsilon_symmetric_zero_and_lines_sign_rules_ac_sc_11a_11t() -> void:
	# Fixed epsilon 1e-6 (no relative-epsilon .01 drop at >= 500)
	assert_eq(Breakdown.fmt(500.004), "500.00", "500.004 preserves decimals")
	assert_eq(Breakdown.fmt(999.009), "999.01", "999.009 preserves decimals")
	assert_eq(Breakdown.fmt(1234.56), "1235", ">= 1000 rounds to integer")
	assert_eq(Breakdown.fmt(999.0), "999", "exact integer")
	assert_eq(Breakdown.fmt(6.72), "6.72", "two decimals")
	assert_eq(Breakdown.fmt(-15.0), "-15", "negative integer")

	# Symmetric zero normalization (zero -0.00 artifact)
	assert_eq(Breakdown.fmt(-0.001), "0.00", "-0.001 normalizes to 0.00")
	assert_eq(Breakdown.fmt(0.001), "0.00", "+0.001 formats as 0.00")
	assert_eq(Breakdown.fmt(-1e-6), "0", "-1e-6 normalizes to 0")
	assert_eq(Breakdown.fmt(1e-6), "0", "+1e-6 formats as 0")
	assert_eq(Breakdown.fmt(-0.0), "0", "-0.0 formats as 0")

	# Non-finite guards
	assert_eq(Breakdown.fmt(NAN), "nan", "NAN")
	assert_eq(Breakdown.fmt(INF), "inf", "+INF")
	assert_eq(Breakdown.fmt(-INF), "-inf", "-INF")

	# Percent mode
	assert_eq(Breakdown.fmt(0.04, true), "+0.04%", "sub-0.05% uses 2 decimals")
	assert_eq(Breakdown.fmt(-0.04, true), "-0.04%", "negative sub-0.05% uses 2 decimals")
	assert_eq(Breakdown.fmt(20.0, true), "+20.0%", ">= 0.05% uses 1 decimal")
	assert_eq(Breakdown.fmt(-12.5, true), "-12.5%", "negative >= 0.05% uses 1 decimal")

	# Backward-compatible _fmt alias
	assert_eq(Breakdown._fmt(500.004), "500.00", "_fmt delegates to fmt")

	# lines() op == "+" explicit sign rules & blank label omits header
	var b := Breakdown.new()
	b.base("Base", 10.0)
	b.add("Tiny", -1e-6)
	b.add("Tiny2", -0.001)
	b.add("Neg", -15.0)
	b.add("TinyNeg", -0.006)
	b.add_pct("Micro", 0.04)
	var ls := b.lines()
	assert_eq(ls.size(), 6, "blank label omits header line")
	assert_true(ls[1].contains("+0  ->"), "add(-1e-6) prints explicit +0: %s" % ls[1])
	assert_true(ls[2].contains("+0.00  ->"), "add(-0.001) prints explicit +0.00: %s" % ls[2])
	assert_true(ls[3].contains("-15  ->") and not ls[3].contains("+-15"), "add(-15) prints -15: %s" % ls[3])
	assert_true(ls[4].contains("-0.01  ->"), "add(-0.006) prints -0.01: %s" % ls[4])
	assert_true(ls[5].contains("Micro (+0.04%)"), "add_pct(0.04) renders (+0.04%%): %s" % ls[5])
	var micro_step: Dictionary = b.to_dict().steps[5]
	assert_eq(micro_step.label, "Micro", "add_pct step label stays unpolluted")
	assert_eq(micro_step.op, "x", "add_pct op stays 'x'")
	assert_near(float(micro_step.pct), 0.04, 1e-9, "add_pct raw pct preserved")

	# NAN add emits "nan", never "-nan"
	var bn := Breakdown.new().base("Base", 1.0).add("Nan", NAN)
	var lsn := bn.lines()
	assert_true(lsn[1].contains(" nan  ->") and not lsn[1].contains("-nan") and not lsn[1].contains("+nan"),
		"add(NAN) emits signless nan: %s" % lsn[1])


func test_to_dict_deep_copy_isolation_ac_sc_11b() -> void:
	var b := Breakdown.new("Stat").base("Base", 10.0).clamp_to(20.0, INF)
	var d: Dictionary = b.to_dict()
	d.steps[0]["label"] = "mutated"
	d.steps[1]["bound_kind"] = "mutated"
	assert_eq(b.steps[0].label, "Base", "mutating to_dict() steps does not mutate source step 0")
	assert_eq(b.steps[1].bound_kind, "floor", "mutating to_dict() steps does not mutate source step 1")
