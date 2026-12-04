extends DaoTestSuite
## Native FightCore GDExtension packing, native-only FightBackend contract, and FightProbeAdapter white-box suite
## (ADR-0015 Stage 1 cutover: native FightCore is the sole Godot combat runtime).
##
## Never names FightCore, NativeConstants, NativeProfile, or FightProbe as static GDScript type identifiers:
## all native access goes through FightBackend, NativeFightPack, FightProbeAdapter, and ClassDB so bare checkouts
## without a compiled DLL parse cleanly.

const EXPECTED_DIR := "res://tests/parity/expected/"
const M := preload("res://tests/unit/combat/fight_mechanisms_test.gd")
const ROW_TOL := 1e-6
const MATH_TOL := 1e-9


func after_test() -> void:
	FightBackend.reset_for_tests()


static func _constants() -> CombatConstants:
	return CombatConstants.from_game_data(TestFixtures.game_data())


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


func _require_native() -> bool:
	assert_bool(FightBackend.is_native_available()).override_failure_message(
			"Native FightCore GDExtension must be loaded (Stage 1 cutover)").is_true()
	return FightBackend.is_native_available()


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


# ==============================================================================
# 1. FightBackend native-only resolution, overrides, Fight facade, and lifecycle
# ==============================================================================

func test_fight_backend_resolution_overrides_and_effective_name() -> void:
	FightBackend.reset_for_tests()
	assert_eq(FightBackend.parse_kind("auto"), int(FightBackend.Kind.AUTO), "parse auto")
	assert_eq(FightBackend.parse_kind("  NATIVE "), int(FightBackend.Kind.NATIVE), "parse native trimmed")
	assert_eq(FightBackend.parse_kind("gdscript"), -1, "retired gdscript kind is rejected")
	assert_eq(FightBackend.parse_kind("invalid"), -1, "unknown kind returns -1")
	assert_eq(FightBackend.kind_name(FightBackend.Kind.AUTO), "auto", "kind_name AUTO")
	assert_eq(FightBackend.kind_name(FightBackend.Kind.NATIVE), "native", "kind_name NATIVE")

	var has_native: bool = _require_native()
	assert_eq(has_native, ClassDB.class_exists(&"FightCore"), "is_native_available matches ClassDB")
	assert_true(FightBackend.get_core() != null, "get_core returns native FightCore instance")

	FightBackend.set_override(int(FightBackend.Kind.NATIVE))
	assert_eq(int(FightBackend.resolved()), int(FightBackend.Kind.NATIVE), "override NATIVE")
	assert_eq(FightBackend.effective_name(), "native", "effective_name NATIVE")

	FightBackend.set_override(int(FightBackend.Kind.AUTO))
	assert_eq(int(FightBackend.resolved()), int(FightBackend.Kind.AUTO), "override AUTO")
	assert_eq(FightBackend.effective_name(), "native", "effective_name AUTO is always native")

	# Both AUTO and NATIVE execute on native FightCore, and the Fight thin facade delegates identically.
	var k := _constants()
	var pr := _load_pair(M._dummy({}, [{"name": "jab", "c": 1.0, "cost": 0.05, "cd": 2.0}]), M._dummy(), k, "auto")
	assert_eq(pr.size(), 2, "auto smoke profiles load")
	var pa: FighterProfile = pr[0] as FighterProfile
	var pb: FighterProfile = pr[1] as FighterProfile
	var auto_res: FightResult = FightBackend.run(pa, pb, k, 3, Fight.Order.FIXED, {}, false, int(FightBackend.Kind.AUTO))
	var nat_res: FightResult = FightBackend.run(pa, pb, k, 3, Fight.Order.FIXED, {}, false, int(FightBackend.Kind.NATIVE))
	assert_true(auto_res != null and nat_res != null, "AUTO and NATIVE both return FightResult")
	assert_eq(auto_res.win_code(), "A", "AUTO smoke fight winner A")
	assert_eq(nat_res.win_code(), "A", "NATIVE smoke fight winner A")
	assert_eq(auto_res.t_ms, nat_res.t_ms, "AUTO and NATIVE finish at identical t_ms")
	assert_near(auto_res.a_end.health, nat_res.a_end.health, ROW_TOL, "AUTO and NATIVE end HP identical")

	var facade := Fight.new(pa, pb, k, 3, Fight.Order.FIXED, true)
	var facade_res: FightResult = facade.run()
	assert_true(facade_res != null, "Fight facade returns FightResult")
	assert_eq(facade_res.t_ms, nat_res.t_ms, "Fight facade matches FightBackend.run")
	assert_eq(facade.log_rows().size(), facade_res.log_rows.size(), "Fight.log_rows() exposes last run's log")
	assert_true(facade.log_rows().size() > 0, "Fight facade logged rows when log_enabled=true")

	FightBackend.set_override(-1)
	FightBackend.reset_for_tests()
	var after_reset: FightBackend.Kind = FightBackend.resolved()
	assert_true(after_reset in [FightBackend.Kind.AUTO, FightBackend.Kind.NATIVE],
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
# 3. FightProbeAdapter white-box checks (direct native FightProbe assertions)
# ==============================================================================

func test_probe_m_and_reading() -> void:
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

	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "FightProbeAdapter created")

	# Always-on unfiltered, context-filtered, and stance mods via FightProbeAdapter.m().
	assert_near(p.m(FightProbeAdapter.SIDE_A, "dmg_more"), 0.15, MATH_TOL, "m(dmg_more) unfiltered == 0.15")
	assert_near(p.m(FightProbeAdapter.SIDE_A, "crit"), 12.0, MATH_TOL, "m(crit) unfiltered == 12.0")
	var fire_ctx := {"element": "fire", "dtype": "fire"}
	assert_near(p.m(FightProbeAdapter.SIDE_A, "dmg_more", fire_ctx), 0.40, MATH_TOL,
			"m(dmg_more) fire context == 0.40")
	assert_near(p.m(FightProbeAdapter.SIDE_A, "evade"), 8.0, MATH_TOL, "m(evade) from stance == 8.0")

	# fire_event banks held payload -> m(L5) reads +20 -> spend_banked clears it back to 0.
	p.fire_event(FightProbeAdapter.SIDE_A, "crit", {})
	assert_near(p.m(FightProbeAdapter.SIDE_A, "L5"), 20.0, MATH_TOL, "banked L5 == 20")
	p.spend_banked(FightProbeAdapter.SIDE_A, "art_fired", {})
	assert_near(p.m(FightProbeAdapter.SIDE_A, "L5"), 0.0, MATH_TOL, "spent banked L5 == 0")

	# Duel readings across composed, field_up, pressing, since_act, broken, wounded.
	p.set_t(3000)
	p.set_hp(FightProbeAdapter.SIDE_B, 0.2 * p.get_hp_max(FightProbeAdapter.SIDE_B))
	p.pulse(FightProbeAdapter.SIDE_B)
	assert_near(p.reading(FightProbeAdapter.SIDE_A, "field_up"), 1.0, MATH_TOL, "reading A.field_up == 1")
	assert_near(p.reading(FightProbeAdapter.SIDE_A, "since_act"), 3.0, MATH_TOL, "reading A.since_act == 3.0 s")
	assert_near(p.reading(FightProbeAdapter.SIDE_A, "broken"), 1.0, MATH_TOL, "reading A.broken == 1 (foe B crossed broken_threshold)")
	assert_near(p.reading(FightProbeAdapter.SIDE_B, "broken"), 0.0, MATH_TOL, "reading B.broken == 0 (foe A not broken)")
	assert_near(p.reading(FightProbeAdapter.SIDE_B, "wounded"), 1.0, MATH_TOL, "reading B.wounded == 1")
	assert_near(p.reading(FightProbeAdapter.SIDE_A, "pressing"), 0.0, MATH_TOL, "reading A.pressing == 0")
	assert_near(p.reading(FightProbeAdapter.SIDE_B, "foe_pressed"), 0.0, MATH_TOL, "reading B.foe_pressed == 0")


func test_probe_add_stacks_option_a_merge_and_option_b_pulse_tick() -> void:
	if not _require_probe():
		return
	var k := _constants()

	# Part 1: Option A merge & guards via FightProbeAdapter.
	var pr_a := _load_pair(M._dummy(), M._dummy(), k, "opt_a")
	var pa := FightProbeAdapter.create(pr_a[0] as FighterProfile, pr_a[1] as FighterProfile, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(pa != null and pa.is_valid(), "probe created for Option A")

	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 1.0, 6.0, false)
	var one_nat: float = pa.dsum(FightProbeAdapter.SIDE_B, "cost_up")
	assert_true(one_nat > 0.0, "initial dsum(cost_up) > 0")

	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 2.0, 6.0, false)
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), 1, "identical debuff batches merge")
	assert_near(float((pa.get_debuffs(FightProbeAdapter.SIDE_B)[0] as Dictionary)["n"]), 3.0, MATH_TOL, "merged stacks == 3")
	assert_true(pa.dsum(FightProbeAdapter.SIDE_B, "cost_up") > one_nat, "dsum increased after merge")

	# Fractional debuff and marked debuff do not merge; protect_swap blocks merge; fractional buffs merge.
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 0.5, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 1.0, 6.0, false, "talisman")
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), 3, "fractional and marked debuffs stay unmerged (3 batches)")

	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_A, "fire", 1.5, 6.0, true)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_A, "fire", 1.5, 6.0, true)
	assert_eq(pa.get_buffs(FightProbeAdapter.SIDE_A).size(), 1, "buff batches merge on fractional stacks")
	assert_near(float((pa.get_buffs(FightProbeAdapter.SIDE_A)[0] as Dictionary)["n"]), 3.0, MATH_TOL, "merged buff stacks == 3")

	pa.set_protect_swap(FightProbeAdapter.SIDE_A, "fire", true)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 1.0, 6.0, false)
	pa.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 1.0, 6.0, false)
	assert_eq(pa.get_debuffs(FightProbeAdapter.SIDE_B).size(), 5, "protect_swap blocks debuff merge (3 ice + 2 fire)")

	# Part 2: Option B merged pulse tick (one tick per applier & element, summed stacks).
	var td_fx := [{"id": "td", "on": "tick_dealt", "do": [{"counter": {"id": "td", "add": 1}}]}]
	var pr_b := _load_pair(M._dummy({"effects": td_fx, "counters": [{"id": "td"}]}), M._dummy(), k, "opt_b")
	var pb := FightProbeAdapter.create(pr_b[0] as FighterProfile, pr_b[1] as FighterProfile, k, 3, Fight.Order.FIXED, {}, true)
	assert_true(pb != null and pb.is_valid(), "probe created for Option B")

	pb.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 2.0, 6.0, false)
	pb.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_B, "fire", 4.0, 6.0, false)
	pb.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "fire", 3.0, 4.0, false)
	assert_eq(pb.get_debuffs(FightProbeAdapter.SIDE_B).size(), 3, "3 distinct Burn batches before pulse")

	var hp_before: float = pb.get_hp(FightProbeAdapter.SIDE_B)
	pb.set_t(1000)
	pb.pulse(FightProbeAdapter.SIDE_B)

	var nat_ticks: Array = []
	for row in pb.log_rows():
		if row.kind == FightLogRow.Kind.TICK:
			nat_ticks.append(row.to_array())
	assert_eq(nat_ticks.size(), 2, "Option B: exactly 2 merged Burn ticks (A on 5, B on 4)")
	assert_eq(str((nat_ticks[0] as Array)[2]), "A", "Option B first tick belongs to applier A")
	assert_eq(str((nat_ticks[1] as Array)[2]), "B", "Option B second tick belongs to applier B")
	assert_near(pb.get_counter(FightProbeAdapter.SIDE_A, "td"), 1.0, MATH_TOL,
			"Option B tick_dealt counter == 1")
	assert_true(pb.get_hp(FightProbeAdapter.SIDE_B) < hp_before, "Option B Burn ticks damaged defender B")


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

	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "probe created for Slice 5 white-box checks")

	# fire_event triggers ward_grow, decoy, soul_reflect, curse_reflect, summon, and meter.
	p.fire_event(FightProbeAdapter.SIDE_A, "fight_start", {})

	var expected_sward: float = 0.10 * p.get_hp_max(FightProbeAdapter.SIDE_A)
	assert_near(p.get_sward(FightProbeAdapter.SIDE_A), expected_sward, ROW_TOL, "get_sward == 10% hp_max")
	assert_eq(p.get_decoys(FightProbeAdapter.SIDE_A), 2, "get_decoys == 2")
	assert_eq(p.get_soul_charges(FightProbeAdapter.SIDE_A).size(), 1, "get_soul_charges count == 1")
	assert_eq(p.get_curse_charges(FightProbeAdapter.SIDE_A).size(), 1, "get_curse_charges count == 1")
	assert_eq(p.get_summons(FightProbeAdapter.SIDE_A).size(), 1, "get_summons count == 1")
	assert_eq(int(p.get_meters(FightProbeAdapter.SIDE_A).get("brk", -1)), 900, "get_meters permille == 900")

	# Counters, counter_times, charge_hours, upkeep, fire_log, counted_curses, lost_last.
	p.set_counter(FightProbeAdapter.SIDE_A, "plain_c", 7.0)
	assert_near(p.get_counter(FightProbeAdapter.SIDE_A, "plain_c"), 7.0, MATH_TOL, "set/get_counter plain")

	p.set_t(1000)
	p.set_counter_times(FightProbeAdapter.SIDE_A, "stele", [11000, 16000, 17000])
	assert_eq(Array(p.get_counter_times(FightProbeAdapter.SIDE_A, "stele")), [11000, 16000, 17000],
			"set/get_counter_times round-trip")
	assert_true(p.charge_hours(FightProbeAdapter.SIDE_A, "stele", false) >= 1.0, "charge_hours distinct >= 1")
	assert_true(p.charge_hours(FightProbeAdapter.SIDE_A, "stele", true) >= 1.0, "charge_hours this_hour >= 1")

	p.set_qi(FightProbeAdapter.SIDE_A, 0.15 * p.get_qi_max(FightProbeAdapter.SIDE_A))
	p.upkeep(FightProbeAdapter.SIDE_A, "stele")
	assert_eq(Array(p.get_counter_times(FightProbeAdapter.SIDE_A, "stele")), [17000],
			"upkeep drops nearest-end charges when qi only covers 1 stack")

	# fire_log round-trip via GDScript array layout.
	var fl_entries := [[100, "metal-cut", ["sword"], "g1"], [500, "fire-cut", [], ""]]
	p.set_fire_log(FightProbeAdapter.SIDE_A, fl_entries)
	var fl_got: Array = p.get_fire_log(FightProbeAdapter.SIDE_A)
	assert_eq(fl_got.size(), 2, "get_fire_log count == 2")
	assert_eq(str((fl_got[0] as Dictionary)["art_id"]), "metal-cut", "fire_log[0].art_id")
	assert_eq(str((fl_got[0] as Dictionary)["group"]), "g1", "fire_log[0].group")

	# Statuses + counted_curses + lost_last + get_side_state snapshot.
	p.add_stacks(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, "ice", 12.0, 8.0, false)
	assert_eq(p.counted_curses(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B), 2,
			"counted_curses floor(12/5) == 2")

	var sil := _spec("silence", {"dur": 3.0, "tag": "sword"})
	var drk := _spec("drunk")
	p.apply_status_spec(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, sil)
	p.apply_status_spec(FightProbeAdapter.SIDE_A, FightProbeAdapter.SIDE_B, drk)

	var sts: Dictionary = p.get_statuses(FightProbeAdapter.SIDE_B)
	assert_true(sts.has("silence") and sts.has("drunk"), "get_statuses contains silence and drunk")
	assert_eq(str((sts["silence"] as Dictionary)["tag"]), "sword", "silence tag preserved")
	assert_near(float((sts["drunk"] as Dictionary)["stacks"]), 1.0, MATH_TOL, "drunk stacks == 1")

	# lost_last after pulsing once to establish loss_prev, then taking HP damage.
	p.pulse(FightProbeAdapter.SIDE_B)
	p.set_hp(FightProbeAdapter.SIDE_B, p.get_hp(FightProbeAdapter.SIDE_B) - 40.0)
	assert_near(p.lost_last(FightProbeAdapter.SIDE_B, "hp", 5000), 40.0, ROW_TOL,
			"lost_last(hp, 5000) == 40.0")

	var snap: Dictionary = p.get_side_state(FightProbeAdapter.SIDE_A)
	assert_eq(int(snap["decoys"]), 2, "get_side_state includes decoys")
	assert_near(float(snap["sward"]), expected_sward, ROW_TOL, "get_side_state includes sward")
	assert_true(snap.has("meters") and snap.has("counters") and snap.has("summons"),
			"get_side_state includes Slice 2-5 keys")


func test_probe_move_own_debuffs() -> void:
	if not _require_probe():
		return
	var k := _constants()
	var pr := _load_pair(M._dummy(), M._dummy(), k, "probe_move_debuffs")
	var pa: FighterProfile = pr[0] as FighterProfile
	var pb: FighterProfile = pr[1] as FighterProfile

	var p := FightProbeAdapter.create(pa, pb, k, 3, Fight.Order.FIXED, {}, false)
	assert_true(p != null and p.is_valid(), "probe created for move_own_debuffs")

	p.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "fire", 3.0, 6.0, false)
	p.add_stacks(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, "wood", 2.0, 5.0, false)
	var w_spec := _spec("withering", {"dur": 4.0})
	p.apply_status_spec(FightProbeAdapter.SIDE_B, FightProbeAdapter.SIDE_A, w_spec)

	var qi_before: float = p.get_qi(FightProbeAdapter.SIDE_A)
	p.move_own_debuffs(FightProbeAdapter.SIDE_A, 0.05)

	assert_true(p.get_qi(FightProbeAdapter.SIDE_A) < qi_before, "A paid qi fee for move_own_debuffs")
	assert_eq(p.get_debuffs(FightProbeAdapter.SIDE_A).size(), 0, "A debuffs moved off")
	assert_eq(p.get_statuses(FightProbeAdapter.SIDE_A).size(), 0, "A statuses moved off")

	var nat_b_debuffs: Array = p.get_debuffs(FightProbeAdapter.SIDE_B)
	assert_eq(nat_b_debuffs.size(), 2, "B received 2 transferred debuff batches")
	var nb0: Dictionary = nat_b_debuffs[0] as Dictionary
	var nb1: Dictionary = nat_b_debuffs[1] as Dictionary
	assert_eq(str(nb0["el"]), "fire", "transferred debuff[0] element == fire")
	assert_near(float(nb0["n"]), 3.0, MATH_TOL, "transferred debuff[0] stacks == 3")
	assert_eq(str(nb1["el"]), "wood", "transferred debuff[1] element == wood")
	assert_near(float(nb1["n"]), 2.0, MATH_TOL, "transferred debuff[1] stacks == 2")

	var nat_b_sts: Dictionary = p.get_statuses(FightProbeAdapter.SIDE_B)
	assert_true(nat_b_sts.has("withering"), "withering transferred onto B")
	assert_near(float((nat_b_sts["withering"] as Dictionary)["stacks"]), 1.0, MATH_TOL,
			"transferred withering stacks == 1")
