extends DaoTestSuite
## Native FightCore GDExtension parity, packing, backend resolution, and FightProbeAdapter white-box suite
## (ADR-0015 Decisions 2, 6b, 7, 8 — Slice 5b).
##
## Never names FightCore, NativeConstants, NativeProfile, or FightProbe as static GDScript type identifiers:
## all native access goes through FightBackend, NativeFightPack, FightProbeAdapter, and ClassDB so bare checkouts
## without a compiled DLL parse and run cleanly.

const EXPECTED_DIR := "res://tests/parity/expected/"
const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const ROW_TOL := 1e-6
const MATH_TOL := 1e-9

const SLICE_1_FIXTURES := [
	"t1_hazards",
	"t2_wards_exact",
	"t3_stacks_exact",
	"t3_statuses_exact",
	"t3_soul_exact",
]

const SLICE_2_FIXTURES := [
	"t4_effects_exact_a",
	"t4_effects_exact_b",
	"t4_mechanics_exact",
	"t4_sealed_exact",
	"t4b_library_exact",
]

const SLICE_3_FIXTURES := [
	"t4b_mechanics_exact",
	"t7_fixes_exact",
	"t8_stage_exact",
	"t9_tree_exact_a",
	"t9_tree_exact_b",
]

const SLICE_4_FIXTURES := [
	"t5_steps_exact_1",
	"t5_steps_exact_2",
]

const SLICE_5_DEPTH_FIXTURES := [
	"t10_depth_exact",
	"t11_statuses_exact",
	"t12_upkeep_exact",
	"t13_window_draw_exact",
	"t14_window_ends_exact",
	"t18_pill_smoke_exact",
	"t22_move_exact",
	"t23_movements_exact",
	"t24_meter_exact",
	"t25_stance_ward_exact",
	"t34_curse_reflect_exact",
]

const SLICE_5_M1_FIXTURES := [
	"t36_companions_parity_exact",
	"t36_talismans_exact",
	"t37_phu_bao_exact",
]


func after_test() -> void:
	FightBackend.reset_for_tests()


static func _constants() -> CombatConstants:
	return CombatConstants.load_file()


static func _expected_files() -> Array:
	var out: Array = []
	for file in DirAccess.get_files_at(EXPECTED_DIR):
		if file.ends_with(".json"):
			out.append(file)
	out.sort()
	return out


static func _read_doc(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func _load_pair(a_build: Dictionary, b_build: Dictionary, k: CombatConstants, label: String = "pair") -> Array:
	var loader := FighterProfileLoader.new(k)
	var pa: FighterProfile = loader.from_sim_build(a_build, label + ".a")
	var pb: FighterProfile = loader.from_sim_build(b_build, label + ".b")
	if not loader.errors.is_empty():
		return []
	return [pa, pb]


static func _cli_requests_native() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg == "--fight-backend=native":
			return true
	return false


func _require_native() -> bool:
	if FightBackend.is_native_available():
		return true
	if _cli_requests_native():
		assert_bool(FightBackend.is_native_available()).override_failure_message(
				"--fight-backend=native is active but native GDExtension is not loaded").is_true()
	return false


func _require_probe() -> bool:
	if not _require_native():
		return false
	var core: Object = FightBackend.get_core()
	var is_dbg: bool = core != null and core.has_method(&"is_debug_build") and bool(core.call(&"is_debug_build"))
	if is_dbg:
		assert_bool(FightProbeAdapter.is_available()).override_failure_message(
				"DEBUG_ENABLED native DLL must register debug test probe").is_true()
	return FightProbeAdapter.is_available()


static func _spec(id: String, extra: Dictionary = {}, stacks: float = 1.0, chance: float = 1.0) -> StatusSpec:
	var sp := StatusSpec.new()
	sp.id = id
	sp.stacks = stacks
	sp.chance = chance
	sp.extra = extra
	return sp


static func _row_diff(got: Array, want: Array) -> String:
	if got.size() != want.size():
		return "row length %d vs %d: %s vs %s" % [got.size(), want.size(), str(got), str(want)]
	for j in want.size():
		var g: Variant = got[j]
		var w: Variant = want[j]
		if w is String or g is String:
			if str(g) != str(w):
				return "field %d '%s' vs '%s': %s vs %s" % [j, str(g), str(w), str(got), str(want)]
		elif absf(float(g) - float(w)) > ROW_TOL:
			return "field %d %.9f vs %.9f (diff %.3e): %s vs %s" % [
					j, float(g), float(w), absf(float(g) - float(w)), str(got), str(want)]
	return ""


static func _end_diff(side_name: String, nat: FighterEnd, gd: FighterEnd) -> String:
	if nat == null or gd == null:
		return "%s FighterEnd null mismatch" % side_name
	if nat.down != gd.down:
		return "%s down %s vs %s" % [side_name, str(nat.down), str(gd.down)]
	if nat.crossed != gd.crossed:
		return "%s crossed %s vs %s" % [side_name, str(nat.crossed), str(gd.crossed)]
	if Array(nat.fired) != Array(gd.fired):
		return "%s fired %s vs %s" % [side_name, str(nat.fired), str(gd.fired)]
	for pair in [
		["health", nat.health, gd.health],
		["health_max", nat.health_max, gd.health_max],
		["linh_luc", nat.linh_luc, gd.linh_luc],
		["linh_luc_base", nat.linh_luc_base, gd.linh_luc_base],
		["dealt", nat.dealt, gd.dealt],
		["spent", nat.spent, gd.spent],
		["fatigue", nat.fatigue, gd.fatigue],
		["healed", nat.healed, gd.healed],
		["ward_paid", nat.ward_paid, gd.ward_paid],
	]:
		if absf(float(pair[1]) - float(pair[2])) > ROW_TOL:
			return "%s %s %.9f vs %.9f" % [side_name, str(pair[0]), float(pair[1]), float(pair[2])]
	if nat.meters.size() != gd.meters.size():
		return "%s meters keys %s vs %s" % [side_name, str(nat.meters.keys()), str(gd.meters.keys())]
	for mid in gd.meters:
		if not nat.meters.has(mid) or absf(float(nat.meters[mid]) - float(gd.meters[mid])) > MATH_TOL:
			return "%s meter %s %s vs %s" % [side_name, str(mid), str(nat.meters.get(mid)), str(gd.meters[mid])]
	return ""


static func _result_diff(nat: FightResult, gd: FightResult) -> String:
	if nat == null or gd == null:
		return "FightResult null mismatch"
	if nat.winner != gd.winner:
		return "winner %d vs %d" % [int(nat.winner), int(gd.winner)]
	if nat.ending != gd.ending:
		return "ending %d vs %d" % [int(nat.ending), int(gd.ending)]
	if nat.timed_out != gd.timed_out:
		return "timed_out %s vs %s" % [str(nat.timed_out), str(gd.timed_out)]
	if nat.fled_side != gd.fled_side:
		return "fled_side '%s' vs '%s'" % [nat.fled_side, gd.fled_side]
	if nat.t_ms != gd.t_ms:
		return "t_ms %d vs %d" % [nat.t_ms, gd.t_ms]
	if nat.deciding_layer != gd.deciding_layer:
		return "deciding_layer %d vs %d" % [nat.deciding_layer, gd.deciding_layer]
	var da: String = _end_diff("A", nat.a_end, gd.a_end)
	if da != "":
		return da
	var db: String = _end_diff("B", nat.b_end, gd.b_end)
	if db != "":
		return db
	if not DaoTestSuite.same(nat.talisman_usages, gd.talisman_usages):
		return "talisman_usages %s vs %s" % [str(nat.talisman_usages), str(gd.talisman_usages)]
	if not DaoTestSuite.same(nat.phu_bao_charges_used, gd.phu_bao_charges_used):
		return "phu_bao_charges_used %s vs %s" % [str(nat.phu_bao_charges_used), str(gd.phu_bao_charges_used)]
	for side_key in ["A", "B"]:
		var nh: float = float(nat.blood_essence_hp_paid.get(side_key, 0.0))
		var gh: float = float(gd.blood_essence_hp_paid.get(side_key, 0.0))
		if absf(nh - gh) > ROW_TOL:
			return "blood_essence_hp_paid[%s] %.9f vs %.9f" % [side_key, nh, gh]
	if not DaoTestSuite.same(nat.talisman_non_fire_reasons, gd.talisman_non_fire_reasons):
		return "talisman_non_fire_reasons %s vs %s" % [
				str(nat.talisman_non_fire_reasons), str(gd.talisman_non_fire_reasons)]
	var n: int = mini(nat.log_rows.size(), gd.log_rows.size())
	for i in n:
		var rd: String = _row_diff(nat.log_rows[i].to_array(), gd.log_rows[i].to_array())
		if rd != "":
			return "log row %d: %s" % [i, rd]
	if nat.log_rows.size() != gd.log_rows.size():
		return "log row count %d vs %d" % [nat.log_rows.size(), gd.log_rows.size()]
	return ""


func _assert_paired_profiles(label: String, pa: FighterProfile, pb: FighterProfile, k: CombatConstants,
		fight_seed: int, order: int = Fight.Order.FIXED, setup: Dictionary = {}) -> void:
	var gd_res: FightResult = FightBackend.run(
			pa, pb, k, fight_seed, order, setup, true, int(FightBackend.Kind.GDSCRIPT))
	assert_true(gd_res != null, "%s: GDScript run returned FightResult" % label)
	var strict: Dictionary = FightBackend.run_native_strict(pa, pb, k, fight_seed, order, setup, true)
	assert_true(bool(strict.get("ok", false)), "%s: native strict failed: %s" % [label, str(strict.get("reason", ""))])
	if not bool(strict.get("ok", false)):
		return
	var nat_res: FightResult = strict["result"] as FightResult
	var diff: String = _result_diff(nat_res, gd_res)
	assert_eq(diff, "", "%s: native vs GDScript paired parity" % label)


func _assert_paired_fixture(fixture_name: String, order: int = Fight.Order.FIXED,
		seed_override: int = -1, setup: Dictionary = {}) -> void:
	var k := _constants()
	var doc := _read_doc(EXPECTED_DIR + fixture_name + ".json")
	assert_false(doc.is_empty(), "%s: expected fixture JSON exists" % fixture_name)
	var pr := _load_pair(doc.a, doc.b, k, fixture_name)
	assert_eq(pr.size(), 2, "%s: profiles load cleanly" % fixture_name)
	if pr.size() != 2:
		return
	var fight_seed: int = seed_override if seed_override >= 0 else int(doc.get("seed", 3))
	_assert_paired_profiles(fixture_name, pr[0] as FighterProfile, pr[1] as FighterProfile, k, fight_seed, order, setup)


# ==============================================================================
# 1. FightBackend resolution, overrides, fallback, and lifecycle
# ==============================================================================

func test_fight_backend_resolution_overrides_and_effective_name() -> void:
	FightBackend.reset_for_tests()
	assert_eq(FightBackend.parse_kind("auto"), int(FightBackend.Kind.AUTO), "parse auto")
	assert_eq(FightBackend.parse_kind("  NATIVE "), int(FightBackend.Kind.NATIVE), "parse native trimmed")
	assert_eq(FightBackend.parse_kind("gdscript"), int(FightBackend.Kind.GDSCRIPT), "parse gdscript")
	assert_eq(FightBackend.parse_kind("invalid"), -1, "unknown kind returns -1")
	assert_eq(FightBackend.kind_name(FightBackend.Kind.AUTO), "auto", "kind_name AUTO")
	assert_eq(FightBackend.kind_name(FightBackend.Kind.NATIVE), "native", "kind_name NATIVE")
	assert_eq(FightBackend.kind_name(FightBackend.Kind.GDSCRIPT), "gdscript", "kind_name GDSCRIPT")

	var has_native: bool = FightBackend.is_native_available()
	assert_eq(has_native, ClassDB.class_exists(&"FightCore"), "is_native_available matches ClassDB")
	if _cli_requests_native():
		assert_bool(has_native).override_failure_message(
				"--fight-backend=native requested but native DLL is unavailable").is_true()

	FightBackend.set_override(int(FightBackend.Kind.GDSCRIPT))
	assert_eq(int(FightBackend.resolved()), int(FightBackend.Kind.GDSCRIPT), "override GDSCRIPT")
	assert_eq(FightBackend.effective_name(), "gdscript", "effective_name GDSCRIPT")

	FightBackend.set_override(int(FightBackend.Kind.NATIVE))
	assert_eq(int(FightBackend.resolved()), int(FightBackend.Kind.NATIVE), "override NATIVE")
	assert_eq(FightBackend.effective_name(), "native", "effective_name NATIVE")

	FightBackend.set_override(int(FightBackend.Kind.AUTO))
	assert_eq(int(FightBackend.resolved()), int(FightBackend.Kind.AUTO), "override AUTO")
	assert_eq(FightBackend.effective_name(), "native" if has_native else "gdscript", "effective_name AUTO")

	# AUTO always succeeds via native (when DLL is loaded) or automatic GDScript fallback (bare checkout).
	var k := _constants()
	var pr := _load_pair(M._dummy({}, [{"name": "jab", "c": 1.0, "cost": 0.05, "cd": 2.0}]), M._dummy(), k, "auto")
	assert_eq(pr.size(), 2, "auto smoke profiles load")
	var auto_res: FightResult = FightBackend.run(
			pr[0] as FighterProfile, pr[1] as FighterProfile, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(auto_res != null, "AUTO backend returns a FightResult")
	assert_eq(auto_res.win_code(), "A", "AUTO smoke fight winner A")

	if not has_native:
		assert_true(FightBackend.get_core() == null, "get_core returns null without DLL")
		var strict_missing: Dictionary = FightBackend.run_native_strict(
				pr[0] as FighterProfile, pr[1] as FighterProfile, k, 3, Fight.Order.FIXED)
		assert_false(bool(strict_missing.get("ok", true)), "run_native_strict reports failure without DLL")

	FightBackend.set_override(-1)
	FightBackend.reset_for_tests()
	var after_reset: FightBackend.Kind = FightBackend.resolved()
	assert_true(after_reset in [FightBackend.Kind.AUTO, FightBackend.Kind.NATIVE, FightBackend.Kind.GDSCRIPT],
			"reset_for_tests restores valid resolved kind")


# ==============================================================================
# 2. All 62 parity fixtures pack cleanly via NativeFightPack + native pack_profile()
# ==============================================================================

func test_all_62_parity_fixtures_pack_cleanly_with_zero_refusals() -> void:
	var k := _constants()
	var files := _expected_files()
	assert_true(files.size() >= 62, "expected at least 62 parity fixtures, found %d" % files.size())

	var has_native: bool = _require_native()
	var core: Object = FightBackend.get_core() if has_native else null
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k) if has_native else null
	if has_native:
		assert_true(core != null, "native core instantiated")
		assert_true(nk != null, "pack_constants_cached succeeded")

	var refusals: Array[String] = []
	var packed_profiles: int = 0
	for file in files:
		var doc := _read_doc(EXPECTED_DIR + str(file))
		var loader := FighterProfileLoader.new(k)
		var pa: FighterProfile = loader.from_sim_build(doc.a, str(file) + ".a")
		var pb: FighterProfile = loader.from_sim_build(doc.b, str(file) + ".b")
		if not loader.errors.is_empty():
			refusals.append("%s loader: %s" % [str(file), "; ".join(loader.errors)])
			continue
		for pair in [["A", pa], ["B", pb]]:
			var side_label: String = "%s[%s]" % [str(file), str(pair[0])]
			var prof: FighterProfile = pair[1] as FighterProfile
			var pdict: Dictionary = NativeFightPack.profile_to_dict(k, prof)
			if pdict.has("refused"):
				refusals.append("%s NativeFightPack: %s" % [side_label, str(pdict["refused"])])
				continue
			if has_native and nk != null:
				var packed: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof)
				if not bool(packed.get("ok", false)):
					refusals.append("%s native pack_profile: %s" % [side_label, str(packed.get("reason", "unknown"))])
					continue
			packed_profiles += 1

	assert_eq(refusals.size(), 0, "0 pack refusals across all parity fixtures: %s" % "; ".join(refusals))
	assert_true(packed_profiles >= 124, "packed at least 124 fixture profiles, got %d" % packed_profiles)


# ==============================================================================
# 3. Paired bit-identical native vs GDScript fights across Slices 1-5
# ==============================================================================

func test_paired_parity_slice1_core_and_option_ba_dots() -> void:
	if not _require_native():
		return
	for name in SLICE_1_FIXTURES:
		_assert_paired_fixture(name)

	# Option B+A DoTs paired fight (multi-batch Burn + Poison + tick_dealt counter + tick_taken cleanse),
	# verified in both FIXED order and seeded COIN order (PCG32 lockstep).
	var k := _constants()
	var a_fx := [
		{"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]},
	]
	var b_fx := [
		{"id": "robe", "on": "tick_taken", "filter": {"element": "fire"}, "do": [{"cleanse": {"el": "wood", "n": 1}}]},
	]
	var a_arts := [
		{"name": "ember-palm", "c": 0.6, "cost": 0.04, "cd": 1.5, "element": "fire", "dtype": "fire",
				"debuff": [2.0, 5.0]},
		{"name": "venom-dart", "c": 0.5, "cost": 0.04, "cd": 2.0, "element": "wood", "dtype": "chaos",
				"debuff": [3.0, 6.0]},
	]
	var b_arts := [
		{"name": "ash-lash", "c": 0.7, "cost": 0.04, "cd": 1.8, "element": "fire", "dtype": "fire",
				"debuff": [2.0, 4.0]},
	]
	var pr := _load_pair(
			M._dummy({"effects": a_fx, "counters": [{"id": "td"}]}, a_arts),
			M._dummy({"effects": b_fx}, b_arts), k, "option_ba")
	assert_eq(pr.size(), 2, "Option B+A paired profiles load")
	_assert_paired_profiles("option_ba_fixed", pr[0] as FighterProfile, pr[1] as FighterProfile, k, 17, Fight.Order.FIXED)
	_assert_paired_profiles("option_ba_coin", pr[0] as FighterProfile, pr[1] as FighterProfile, k, 29, Fight.Order.COIN)


func test_paired_parity_slice2_effects_banked_and_guards() -> void:
	if not _require_native():
		return
	for name in SLICE_2_FIXTURES:
		_assert_paired_fixture(name)


func test_paired_parity_slice3_stances_down_refusals_and_tree_mods() -> void:
	if not _require_native():
		return
	for name in SLICE_3_FIXTURES:
		_assert_paired_fixture(name)


func test_paired_parity_slice4_multistep_empower_and_feeds() -> void:
	if not _require_native():
		return
	for name in SLICE_4_FIXTURES:
		_assert_paired_fixture(name)


func test_paired_parity_slice5_depth_clock_reflections_movements_meters_and_pill() -> void:
	if not _require_native():
		return
	for name in SLICE_5_DEPTH_FIXTURES:
		_assert_paired_fixture(name)


func test_paired_parity_slice5_companions_talismans_phu_bao_and_seeded_chancy() -> void:
	if not _require_native():
		return
	for name in SLICE_5_M1_FIXTURES:
		_assert_paired_fixture(name)
	# Seeded COIN-order chancy fights verify PCG32 RNG lockstep across escape, steps, and talisman cleanse.
	_assert_paired_fixture("t5_chancy", Fight.Order.COIN, 5)
	_assert_paired_fixture("t15_escape_chancy", Fight.Order.COIN, 11)
	_assert_paired_fixture("t38_talisman_cleanse_chancy", Fight.Order.COIN, 7)


func test_paired_parity_setup_no_heal_tags_and_start_shares() -> void:
	if not _require_native():
		return
	_assert_paired_fixture("t1_hazards", Fight.Order.FIXED, 3, {
		"no_heal": true,
		"tags": ["duel", "arena"],
		"start_health_share": 0.65,
		"start_qi_share": 0.50,
	})


# ==============================================================================
# 4. FightProbeAdapter white-box checks matching GDScript Fight
# ==============================================================================

func test_probe_m_and_reading_match_gdscript() -> void:
	if not _require_probe():
		return
	var k := _constants()
	var a_fx := [
		{"id": "flat", "on": "always", "do": [{"mod": {"dmg_more": 0.15, "crit": 12.0}}]},
		{"id": "fire_only", "on": "always", "do": [{"mod": {"dmg_more": 0.25, "element": "fire", "dtype": "fire"}}]},
		{"id": "bank_l5", "on": "crit", "held": {"until": "art_fired"}, "do": [{"mod": {"L5": 20.0}}]},
	]
	var a_states := [
		{"id": "still", "start": true, "tags": ["composed", "field"], "mods": {"evade": 8.0}},
	]
	var a_arts := [{"name": "step_slash", "c": 1.0, "cost": 0.04, "cd": 2.0, "tags": ["movement"]}]
	var pr := _load_pair(
			M._dummy({"effects": a_fx, "states": a_states}, a_arts),
			M._dummy(), k, "probe_m_reading")
	assert_eq(pr.size(), 2, "probe m/reading profiles load")
	if pr.size() != 2:
		return
	var pa: FighterProfile = pr[0] as FighterProfile
	var pb: FighterProfile = pr[1] as FighterProfile

	var f := Fight.new(pa, pb, k, 3, Fight.Order.FIXED, false)
	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "FightProbeAdapter created")

	# Always-on unfiltered, context-filtered, and stance mods match GDScript Fight.m().
	assert_near(p.m(FightProbeAdapter.SIDE_A, "dmg_more"), f.m(f.a, "dmg_more", null), MATH_TOL, "m(dmg_more) unfiltered")
	var fire_ctx := {"element": "fire", "dtype": "fire"}
	assert_near(p.m(FightProbeAdapter.SIDE_A, "dmg_more", fire_ctx), f.m(f.a, "dmg_more", fire_ctx), MATH_TOL,
			"m(dmg_more) fire context")
	assert_near(p.m(FightProbeAdapter.SIDE_A, "evade"), f.m(f.a, "evade", null), MATH_TOL, "m(evade) from stance")

	# fire_event banks held payload -> m(L5) reads +20 -> spend_banked clears it back to 0.
	EffectRunner.fire(f, f.a, "crit", {})
	p.fire_event(FightProbeAdapter.SIDE_A, "crit", {})
	assert_near(p.m(FightProbeAdapter.SIDE_A, "L5"), f.m(f.a, "L5", null), MATH_TOL, "banked L5 read via m()")
	assert_near(p.m(FightProbeAdapter.SIDE_A, "L5"), 20.0, MATH_TOL, "banked L5 == 20")
	EffectRunner.spend_banked(f, f.a, "art_fired", {})
	p.spend_banked(FightProbeAdapter.SIDE_A, "art_fired", {})
	assert_near(p.m(FightProbeAdapter.SIDE_A, "L5"), f.m(f.a, "L5", null), MATH_TOL, "spent banked L5 == 0")

	# Duel readings match GDScript Fight.reading() across composed, field_up, pressing, since_act, broken, wounded.
	f.t = 3000
	p.set_t(3000)
	f.b.hp = 0.2 * f.b.hp_max
	p.set_hp(FightProbeAdapter.SIDE_B, 0.2 * p.get_hp_max(FightProbeAdapter.SIDE_B))
	f.pulse(f.b)
	p.pulse(FightProbeAdapter.SIDE_B)
	for rkey in ["composed", "composed_time", "pressing", "foe_pressed", "since_act", "field_up", "broken", "wounded"]:
		assert_near(p.reading(FightProbeAdapter.SIDE_A, rkey), f.reading(f.a, rkey), MATH_TOL, "reading A.%s" % rkey)
		assert_near(p.reading(FightProbeAdapter.SIDE_B, rkey), f.reading(f.b, rkey), MATH_TOL, "reading B.%s" % rkey)


func test_probe_add_stacks_option_a_merge_and_option_b_pulse_tick() -> void:
	if not _require_probe():
		return
	var k := _constants()

	# Part 1: Option A merge & guards via FightProbeAdapter vs GDScript Fight.
	var pr_a := _load_pair(M._dummy(), M._dummy(), k, "opt_a")
	var fa := Fight.new(pr_a[0] as FighterProfile, pr_a[1] as FighterProfile, k, 3, Fight.Order.FIXED, false)
	var pa := FightProbeAdapter.create(pr_a[0] as FighterProfile, pr_a[1] as FighterProfile, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(pa != null and pa.is_valid(), "probe created for Option A")

	fa.add_stacks(fa.a, fa.b, "ice", 1.0, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 1.0, 6.0, false)
	var one_gd: float = fa.b.dsum("cost_up")
	var one_nat: float = pa.dsum(FightProbeAdapter.SIDE_B, "cost_up")
	assert_near(one_nat, one_gd, MATH_TOL, "initial dsum(cost_up)")

	fa.add_stacks(fa.a, fa.b, "ice", 2.0, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 2.0, 6.0, false)
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), 1, "identical debuff batches merge")
	assert_near(float((pa.get_debuffs(FightProbeAdapter.SIDE_B)[0] as Dictionary)["n"]), 3.0, MATH_TOL, "merged stacks == 3")
	assert_near(pa.dsum(FightProbeAdapter.SIDE_B, "cost_up"), fa.b.dsum("cost_up"), MATH_TOL, "dsum updated after merge")

	# Fractional debuff and marked debuff do not merge; protect_swap blocks merge; fractional buffs merge.
	fa.add_stacks(fa.a, fa.b, "ice", 0.5, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 0.5, 6.0, false)
	fa.add_stacks(fa.a, fa.b, "ice", 1.0, 6.0, false, "talisman")
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 1.0, 6.0, false, "talisman")
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), fa.b.debuffs.size(), "debuff batch count matches GDScript")

	fa.add_stacks(fa.a, fa.a, "fire", 1.5, 6.0, true)
	fa.add_stacks(fa.a, fa.a, "fire", 1.5, 6.0, true)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_A, "fire", 1.5, 6.0, true)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_A, "fire", 1.5, 6.0, true)
	assert_eq(pa.get_buffs(FightProbeAdapter.SIDE_A).size(), 1, "buff batches merge on fractional stacks")
	assert_near(float((pa.get_buffs(FightProbeAdapter.SIDE_A)[0] as Dictionary)["n"]), 3.0, MATH_TOL, "merged buff stacks == 3")

	fa.a.protect["fire"] = {"for_first": null, "swap_buff": true}
	pa.set_protect_swap(FightProbeAdapter.SIDE_A, "fire", true)
	fa.add_stacks(fa.a, fa.b, "fire", 1.0, 6.0, false)
	fa.add_stacks(fa.a, fa.b, "fire", 1.0, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 1.0, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 1.0, 6.0, false)
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), fa.b.debuffs.size(), "protect_swap blocks debuff merge")

	# Part 2: Option B merged pulse tick (one tick per applier & element, summed stacks).
	var td_fx := [{"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]}]
	var pr_b := _load_pair(M._dummy({"effects": td_fx, "counters": [{"id": "td"}]}), M._dummy(), k, "opt_b")
	var fb := Fight.new(pr_b[0] as FighterProfile, pr_b[1] as FighterProfile, k, 3, Fight.Order.FIXED, true)
	var pb := FightProbeAdapter.create(pr_b[0] as FighterProfile, pr_b[1] as FighterProfile, k, 3, Fight.Order.FIXED, {}, true)
	assert_true(pb != null and pb.is_valid(), "probe created for Option B")

	fb.add_stacks(fb.a, fb.b, "fire", 2.0, 6.0, false)
	fb.add_stacks(fb.b, fb.b, "fire", 4.0, 6.0, false)
	fb.add_stacks(fb.a, fb.b, "fire", 3.0, 4.0, false)
	pb.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 2.0, 6.0, false)
	pb.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_B, "fire", 4.0, 6.0, false)
	pb.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 3.0, 4.0, false)
	assert_eq(pb.get_debuffs(FightProbeAdapter.SIDE_B).size(), 3, "3 distinct Burn batches before pulse")

	fb.t = 1000
	pb.set_t(1000)
	fb.pulse(fb.b)
	pb.pulse(FightProbeAdapter.SIDE_B)

	var gd_ticks: Array = []
	for row in fb.log_rows():
		if row.kind == FightLogRow.Kind.TICK:
			gd_ticks.append(row.to_array())
	var nat_ticks: Array = []
	for row in pb.log_rows():
		if row.kind == FightLogRow.Kind.TICK:
			nat_ticks.append(row.to_array())
	assert_eq(nat_ticks.size(), 2, "Option B: exactly 2 merged Burn ticks (A on 5, B on 4)")
	assert_eq(nat_ticks.size(), gd_ticks.size(), "Option B tick row count matches GDScript")
	for i in nat_ticks.size():
		assert_eq(_row_diff(nat_ticks[i] as Array, gd_ticks[i] as Array), "", "Option B tick row %d matches GDScript" % i)
	assert_near(pb.get_counter(FightProbeAdapter.SIDE_A, "td"), float(fb.a.counters["td"]), MATH_TOL,
			"Option B tick_dealt counter == 1")
	assert_near(pb.get_hp(FightProbeAdapter.SIDE_B), fb.b.hp, ROW_TOL, "Option B defender HP matches GDScript")


func test_probe_side_state_statuses_counters_and_slice5_accessors() -> void:
	if not _require_probe():
		return
	var k := _constants()
	var a_fx := [
		{"id": "bw", "on": "always", "do": [{"mod": {"counted_curse_per": 5, "element": "ice"}}]},
		{"id": "wg", "on": "fight_start", "do": [
			{"ward_grow": {"share": 0.10, "of": "hp"}},
			{"decoy": {"n": 2}},
			{"mod": {"soul_reflect": 1, "for": 5.0}},
			{"mod": {"curse_reflect": 1, "for": 4.0}},
			{"summon": {"c": 0.4, "dtype": "phys", "cd": 2.0, "for": 5.0}},
			{"meter": {"id": "brk", "success": [{"gain_qi": {"share": 0.1}}], "failure": []}},
		]},
	]
	var a_counters := [
		{"id": "plain_c"},
		{"id": "stele", "each_for": 10.0, "upkeep": {"pool": "qi", "per_stack": 0.1}},
	]
	var a_build := M._dummy({
		"effects": a_fx,
		"counters": a_counters,
		"meters": {"brk": {"start": 0.6, "p": 0.3}},
	})
	var pr := _load_pair(a_build, M._dummy(), k, "probe_s5")
	assert_eq(pr.size(), 2, "probe Slice 5 profiles load")
	var pa: FighterProfile = pr[0] as FighterProfile
	var pb: FighterProfile = pr[1] as FighterProfile

	var f := Fight.new(pa, pb, k, 3, Fight.Order.FIXED, false)
	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "probe created for Slice 5 white-box checks")

	# fire_event triggers ward_grow, decoy, soul_reflect, curse_reflect, summon, and meter.
	EffectRunner.fire(f, f.a, "fight_start", {})
	p.fire_event(FightProbeAdapter.SIDE_A, "fight_start", {})

	assert_near(p.get_sward(FightProbeAdapter.SIDE_A), f.a.sward, ROW_TOL, "get_sward matches GDScript")
	assert_eq(p.get_decoys(FightProbeAdapter.SIDE_A), f.a.decoys, "get_decoys == 2")
	assert_eq(p.get_soul_charges(FightProbeAdapter.SIDE_A).size(), f.a.soul_charges.size(), "get_soul_charges count")
	assert_eq(p.get_curse_charges(FightProbeAdapter.SIDE_A).size(), f.a.curse_charges.size(), "get_curse_charges count")
	assert_eq(p.get_summons(FightProbeAdapter.SIDE_A).size(), f.a.summons.size(), "get_summons count")
	assert_eq(int(p.get_meters(FightProbeAdapter.SIDE_A).get("brk", -1)), int(f.a.meters["brk"]), "get_meters permille == 900")

	# Counters, counter_times, charge_hours, upkeep, fire_log, counted_curses, lost_last.
	f.a.counters["plain_c"] = 7.0
	p.set_counter(FightProbeAdapter.SIDE_A, "plain_c", 7.0)
	assert_near(p.get_counter(FightProbeAdapter.SIDE_A, "plain_c"), 7.0, MATH_TOL, "set/get_counter plain")

	f.t = 1000
	p.set_t(1000)
	f.a.counter_times["stele"] = [11000, 16000, 17000]
	p.set_counter_times(FightProbeAdapter.SIDE_A, "stele", [11000, 16000, 17000])
	assert_eq(Array(p.get_counter_times(FightProbeAdapter.SIDE_A, "stele")), [11000, 16000, 17000],
			"set/get_counter_times round-trip")
	assert_near(p.charge_hours(FightProbeAdapter.SIDE_A, "stele", false), f.charge_hours(f.a, "stele", false),
			MATH_TOL, "charge_hours distinct")
	assert_near(p.charge_hours(FightProbeAdapter.SIDE_A, "stele", true), f.charge_hours(f.a, "stele", true),
			MATH_TOL, "charge_hours this_hour")

	f.a.qi = 0.15 * f.a.qi_max()
	p.set_qi(FightProbeAdapter.SIDE_A, 0.15 * p.get_qi_max(FightProbeAdapter.SIDE_A))
	f.upkeep(f.a, "stele", f.a.p.counter_def["stele"].upkeep)
	p.upkeep(FightProbeAdapter.SIDE_A, "stele")
	assert_eq(Array(p.get_counter_times(FightProbeAdapter.SIDE_A, "stele")), f.a.counter_times["stele"],
			"upkeep drops nearest-end charges identically")

	# fire_log round-trip via GDScript array layout.
	var fl_entries := [[100, "metal-cut", ["sword"], "g1"], [500, "fire-cut", [], ""]]
	f.a.fire_log = fl_entries.duplicate(true)
	p.set_fire_log(FightProbeAdapter.SIDE_A, fl_entries)
	var fl_got: Array = p.get_fire_log(FightProbeAdapter.SIDE_A)
	assert_eq(fl_got.size(), 2, "get_fire_log count == 2")
	assert_eq(str((fl_got[0] as Dictionary)["art_id"]), "metal-cut", "fire_log[0].art_id")
	assert_eq(str((fl_got[0] as Dictionary)["group"]), "g1", "fire_log[0].group")

	# Statuses + counted_curses + lost_last + get_side_state snapshot.
	f.add_stacks(f.a, f.b, "ice", 12.0, 8.0, false)
	p.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 12.0, 8.0, false)
	assert_eq(p.counted_curses(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B), f.counted_curses(f.a, f.b),
			"counted_curses matches GDScript (floor(12/5) == 2)")

	var sil := _spec("silence", {"dur": 3.0, "tag": "sword"})
	var drk := _spec("drunk")
	f.apply_status(f.a, f.b, sil)
	f.apply_status(f.a, f.b, drk)
	p.apply_status_spec(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, sil)
	p.apply_status_spec(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, drk)

	var sts: Dictionary = p.get_statuses(FightProbeAdapter.SIDE_B)
	assert_true(sts.has("silence") and sts.has("drunk"), "get_statuses contains silence and drunk")
	assert_eq(str((sts["silence"] as Dictionary)["tag"]), "sword", "silence tag preserved")
	assert_near(float((sts["drunk"] as Dictionary)["stacks"]), f.b.st("drunk"), MATH_TOL, "drunk stacks match")

	# lost_last after pulsing once to establish loss_prev, then taking HP damage.
	f.pulse(f.b)
	p.pulse(FightProbeAdapter.SIDE_B)
	f.b.hp -= 40.0
	p.set_hp(FightProbeAdapter.SIDE_B, p.get_hp(FightProbeAdapter.SIDE_B) - 40.0)
	assert_near(p.lost_last(FightProbeAdapter.SIDE_B, "hp", 5000), f.lost_last(f.b, "hp", 5000), ROW_TOL,
			"lost_last(hp, 5000) matches GDScript")

	var snap: Dictionary = p.get_side_state(FightProbeAdapter.SIDE_A)
	assert_eq(int(snap["decoys"]), f.a.decoys, "get_side_state includes decoys")
	assert_near(float(snap["sward"]), f.a.sward, ROW_TOL, "get_side_state includes sward")
	assert_true(snap.has("meters") and snap.has("counters") and snap.has("summons"),
			"get_side_state includes Slice 2-5 keys")


func test_probe_move_own_debuffs_matches_gdscript() -> void:
	if not _require_probe():
		return
	var k := _constants()
	var pr := _load_pair(M._dummy(), M._dummy(), k, "probe_move_debuffs")
	var pa: FighterProfile = pr[0] as FighterProfile
	var pb: FighterProfile = pr[1] as FighterProfile

	var f := Fight.new(pa, pb, k, 3, Fight.Order.FIXED, false)
	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "probe created for move_own_debuffs")

	f.add_stacks(f.b, f.a, "fire", 3.0, 6.0, false)
	f.add_stacks(f.b, f.a, "wood", 2.0, 5.0, false)
	var w_spec := _spec("withering", {"dur": 4.0})
	f.apply_status(f.b, f.a, w_spec)

	p.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "fire", 3.0, 6.0, false)
	p.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "wood", 2.0, 5.0, false)
	p.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, w_spec)

	f.move_own_debuffs(f.a, 0.05)
	p.move_own_debuffs(FightProbeAdapter.SIDE_A, 0.05)

	assert_near(p.get_qi(FightProbeAdapter.SIDE_A), f.a.qi, ROW_TOL, "A remaining qi matches GDScript")
	assert_eq(p.get_debuffs(FightProbeAdapter.SIDE_A).size(), f.a.debuffs.size(), "A debuffs moved off")
	assert_eq(p.get_statuses(FightProbeAdapter.SIDE_A).size(), f.a.statuses.size(), "A statuses moved off")

	var nat_b_debuffs: Array = p.get_debuffs(FightProbeAdapter.SIDE_B)
	assert_eq(nat_b_debuffs.size(), f.b.debuffs.size(), "B received exact debuff batch count")
	for i in nat_b_debuffs.size():
		var nb: Dictionary = nat_b_debuffs[i] as Dictionary
		var gb: FighterState.StackBatch = f.b.debuffs[i]
		assert_eq(str(nb["el"]), gb.el, "transferred debuff[%d] element" % i)
		assert_near(float(nb["n"]), gb.n, MATH_TOL, "transferred debuff[%d] stacks" % i)
		assert_eq(int(nb["src_idx"]), gb.src_idx, "transferred debuff[%d] src_idx" % i)

	var nat_b_sts: Dictionary = p.get_statuses(FightProbeAdapter.SIDE_B)
	assert_true(nat_b_sts.has("withering"), "withering transferred onto B")
	assert_near(float((nat_b_sts["withering"] as Dictionary)["stacks"]), f.b.st("withering"), MATH_TOL,
			"transferred withering stacks match GDScript")
