extends DaoTestSuite
## Tier 1 Item 3 Phase 2: Native C++17 direct build_file compiler parity suite.
##
## Verifies bit-identical combat parity (winner, ending, t_ms, a_end, b_end, and full combat log within 1e-12)
## between:
##   1. FightCore.compile_build_file(nk, nlib, build_file) -> NativeProfile
##   2. GDScript FighterCompiler.from_build_file(build_file, gd) + NativeFightPack.pack_profile()
##
## Also verifies:
##   - FightBackend.compile_build_file / run_native_handles / NativeProfile acceptance in run_pairs_batch,
##     run_panels_batch, and run_mirrors_batch.
##   - All 144 compile_cases.json cases (covering all 615 library arts & 661 named items), item sets, and
##     special combat_effects.json records (pool_more, stack_alias, no_ward, only_tag, count, diagram_always).
##   - Authored cast_builds, 50 generated NPCs across R0-R4, and diagram payloads (mod, adj_mod, gate, feeds,
##     talisman free slot, exhausted talisman, Phu Bao in formation).
##   - Strict error/refusal parity on malformed/invalid build_files.
##   - Zero leaked objects / cache hygiene across repeated compiles and GameData instances.
##
## ADR-0015 Decision 7: Never names FightCore, NativeConstants, NativeProfile, NativeLibrary, NativeLadder,
## or NativeBatchCancel as GDScript static type identifiers.

const COMPILE_CASES_PATH := "res://tests/parity/compile/compile_cases.json"
const TOL := 1e-12


func after_test() -> void:
	FightBackend.reset_for_tests()


static func _diff_val(a: Variant, b: Variant, path: String) -> String:
	if (a is float or a is int) and (b is float or b is int):
		var fa: float = float(a)
		var fb: float = float(b)
		if is_nan(fa) and is_nan(fb):
			return ""
		var d: float = absf(fa - fb)
		var scale: float = maxf(1.0, maxf(absf(fa), absf(fb)))
		if d > TOL * scale:
			return "%s: %.15g vs %.15g (diff=%.3e)" % [path, fa, fb, d]
		return ""
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a as Dictionary
		var db: Dictionary = b as Dictionary
		if da.size() != db.size():
			return "%s: dict size %d vs %d (a=%s b=%s)" % [path, da.size(), db.size(), str(da.keys()), str(db.keys())]
		for k in da:
			if not db.has(k):
				return "%s.%s: missing in rhs" % [path, str(k)]
			var sub: String = _diff_val(da[k], db[k], "%s.%s" % [path, str(k)])
			if sub != "":
				return sub
		return ""
	if a is Array and b is Array:
		var aa: Array = a as Array
		var ab: Array = b as Array
		if aa.size() != ab.size():
			return "%s: array size %d vs %d" % [path, aa.size(), ab.size()]
		for i in aa.size():
			var sub: String = _diff_val(aa[i], ab[i], "%s[%d]" % [path, i])
			if sub != "":
				return sub
		return ""
	if a == null and b == null:
		return ""
	if typeof(a) != typeof(b) or a != b:
		return "%s: %s (%d) vs %s (%d)" % [path, str(a), typeof(a), str(b), typeof(b)]
	return ""


static func _diff_raw_fight(got: Dictionary, want: Dictionary, label: String) -> String:
	var err_g: String = str(got.get("error", ""))
	var err_w: String = str(want.get("error", ""))
	if err_g != "" or err_w != "":
		return "%s: error got='%s' want='%s'" % [label, err_g, err_w]
	for field in ["winner", "ending", "t_ms", "a_end", "b_end", "log"]:
		var d: String = _diff_val(got.get(field), want.get(field), "%s.%s" % [label, field])
		if d != "":
			return d
	return ""


func _assert_build_parity(gd: GameData, core: Object, nk: RefCounted, k: CombatConstants,
		build_file: Dictionary, opp_handle: RefCounted, fight_seed: int, label: String,
		log_enabled: bool = true) -> void:
	var errs: Array = []
	var report: Array = []
	var prof_gd: FighterProfile = FighterCompiler.from_build_file(build_file, gd, report, errs)
	assert_true(prof_gd != null, "%s: GDScript from_build_file failed: %s" % [label, "; ".join(errs)])
	if prof_gd == null:
		return
	var packed_gd: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_gd)
	assert_true(bool(packed_gd.get("ok", false)), "%s: GDScript pack_profile failed: %s" % [label, str(packed_gd.get("reason", ""))])
	if not bool(packed_gd.get("ok", false)):
		return
	var strict_nat: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, build_file)
	assert_true(bool(strict_nat.get("ok", false)), "%s: native compile_build_file failed: %s" % [label, str(strict_nat.get("reason", ""))])
	if not bool(strict_nat.get("ok", false)):
		return
	var h_gd: RefCounted = packed_gd["handle"] as RefCounted
	var h_nat: RefCounted = strict_nat["handle"] as RefCounted
	var raw_gd: Dictionary = FightBackend.run_native_handles(h_gd, opp_handle, nk, fight_seed, Fight.Order.FIXED, {}, log_enabled)
	var raw_nat: Dictionary = FightBackend.run_native_handles(h_nat, opp_handle, nk, fight_seed, Fight.Order.FIXED, {}, log_enabled)
	var diff: String = _diff_raw_fight(raw_nat, raw_gd, label)
	assert_eq(diff, "", "%s: parity mismatch: %s" % [label, diff])


func _ref_handles(gd: GameData, core: Object, nk: RefCounted, k: CombatConstants) -> Dictionary:
	var out: Dictionary = {}
	for kind in ["typical", "top_end", "top_end_the_tu"]:
		var arr: Array = []
		for r in 5:
			var errs: Array = []
			var p: FighterProfile = FighterCompiler.from_data(kind, r, gd, errs)
			assert_true(p != null, "ref %s r%d loaded: %s" % [kind, r, "; ".join(errs)])
			var pk: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, p)
			assert_true(bool(pk.get("ok", false)), "ref %s r%d packed" % [kind, r])
			arr.append(pk["handle"])
		out[kind] = arr
	return out


# ==============================================================================
# 1. Reference fighters, FightBackend.compile_build_file, run_native_handles, and batch APIs
# ==============================================================================

func test_typical_builds_and_native_handles_and_batches() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	assert_true(core != null, "FightCore loaded")
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	assert_true(nk != null, "NativeConstants packed")
	var refs: Dictionary = _ref_handles(gd, core, nk, k)
	var lib: Dictionary = gd.file("combat_library")
	var typical_bfs: Array = lib.get("typical", [])
	assert_eq(typical_bfs.size(), 5, "5 typical compact build_files in combat_library.json")

	var nat_handles: Array = []
	var gd_profiles: Array = []
	for r in 5:
		var bf: Dictionary = typical_bfs[r] as Dictionary
		var h_nat: RefCounted = FightBackend.compile_build_file(gd, bf)
		assert_true(h_nat != null, "FightBackend.compile_build_file r%d ok" % r)
		assert_true(NativeFightPack.is_native_profile(h_nat), "is_native_profile true for compiled handle r%d" % r)
		nat_handles.append(h_nat)
		var errs: Array = []
		var prof: FighterProfile = FighterCompiler.from_build_file(bf, gd, [], errs)
		assert_true(prof != null, "GDScript typical r%d ok: %s" % [r, "; ".join(errs)])
		gd_profiles.append(prof)
		# Fight all 3 reference fighter archetypes at this realm (15 matchups total)
		for kind in ["typical", "top_end", "top_end_the_tu"]:
			var opp_h: RefCounted = refs[kind][r] as RefCounted
			_assert_build_parity(gd, core, nk, k, bf, opp_h, 1001 + r * 31, "typical_r%d_vs_%s" % [r, kind], true)

	# Verify run_pairs_batch accepts NativeProfile handles and matches FighterProfile results bit-identically
	var seeds := PackedInt64Array([11, 22, 33, 44, 55])
	var as_a := PackedByteArray([1, 0, 1, 0, 1])
	var b_gd: Array = [gd_profiles[0], gd_profiles[1], gd_profiles[2], gd_profiles[3], gd_profiles[4]]
	var b_nat: Array = [nat_handles[0], nat_handles[1], nat_handles[2], nat_handles[3], nat_handles[4]]
	var pairs_gd: PackedFloat64Array = FightBackend.run_pairs_batch(gd_profiles, b_gd, seeds, as_a, k, 2)
	var pairs_nat: PackedFloat64Array = FightBackend.run_pairs_batch(nat_handles, b_nat, seeds, as_a, k, 2)
	var pairs_mix: PackedFloat64Array = FightBackend.run_pairs_batch(nat_handles, b_gd, seeds, as_a, k, 2)
	assert_eq(pairs_nat, pairs_gd, "run_pairs_batch NativeProfile matches FighterProfile")
	assert_eq(pairs_mix, pairs_gd, "run_pairs_batch mixed NativeProfile/FighterProfile matches FighterProfile")

	# Verify run_mirrors_batch accepts NativeProfile handles and matches FighterProfile results bit-identically
	var swap := PackedByteArray([0, 1, 0, 1, 0])
	var mir_gd: Dictionary = FightBackend.run_mirrors_batch(gd_profiles, b_gd, seeds, swap, k, 2)
	var mir_nat: Dictionary = FightBackend.run_mirrors_batch(nat_handles, b_nat, seeds, swap, k, 2)
	assert_eq(_diff_val(mir_nat, mir_gd, "run_mirrors_batch"), "", "run_mirrors_batch NativeProfile matches FighterProfile")

	# Verify run_panels_batch accepts NativeProfile handles and matches FighterProfile results bit-identically
	var rs := RatingService.new(gd, WorldDB.new())
	var jobs_gd: Array = []
	var jobs_nat: Array = []
	for r in 3:
		jobs_gd.append({"profile": gd_profiles[r], "id": "p_%d" % r, "realm": r, "warm": false, "start_k": 0, "coarse": true, "counts": {}})
		jobs_nat.append({"profile": nat_handles[r], "id": "p_%d" % r, "realm": r, "warm": false, "start_k": 0, "coarse": true, "counts": {}})
	var pan_gd: Array = FightBackend.run_panels_batch(jobs_gd, rs.ladder, rs._knobs, 4242, 7, k, 2)
	var pan_nat: Array = FightBackend.run_panels_batch(jobs_nat, rs.ladder, rs._knobs, 4242, 7, k, 2)
	assert_eq(_diff_val(pan_nat, pan_gd, "run_panels_batch"), "", "run_panels_batch NativeProfile matches FighterProfile")


# ==============================================================================
# 2. All 144 compile_cases.json (615 library arts + 661 named items), sets, and tree effects
# ==============================================================================

func test_all_144_compile_cases_and_sets_and_tree_effects() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var refs: Dictionary = _ref_handles(gd, core, nk, k)

	var f := FileAccess.open(COMPILE_CASES_PATH, FileAccess.READ)
	assert_true(f != null, "compile_cases.json readable")
	var parsed: Dictionary = JSON.parse_string(f.get_as_text())
	var cases: Array = parsed.get("cases", [])
	assert_true(cases.size() >= 140, "all compile_cases present (%d)" % cases.size())

	var seen_arts: Dictionary = {}
	var seen_items: Dictionary = {}
	for i in cases.size():
		var c: Dictionary = cases[i] as Dictionary
		var bf: Dictionary = c["input"] as Dictionary
		for a in bf.get("arts", []):
			if a is Dictionary and a.has("lib"):
				seen_arts[str(a["lib"])] = true
		for it in bf.get("items", []):
			seen_items[str(it)] = true
		var r: int = clampi(int(bf.get("realm", 0)), 0, 4)
		var opp_h: RefCounted = refs["typical"][r] as RefCounted
		_assert_build_parity(gd, core, nk, k, bf, opp_h, 5000 + i, "case_%s" % str(c.get("name", i)), true)

	var lib: Dictionary = gd.file("combat_library")
	assert_eq(seen_arts.size(), Dictionary(lib["arts"]).size(), "covered all %d library arts" % Dictionary(lib["arts"]).size())
	assert_eq(seen_items.size(), Dictionary(lib["items"]).size(), "covered all %d named items" % Dictionary(lib["items"]).size())

	# Exercise item sets from items_sets.json by equipping all pieces of sampled sets
	var sets_list: Array = gd.file("items_sets").get("sets", [])
	assert_true(sets_list.size() > 0, "items_sets loaded")
	var base_bf: Dictionary = (lib["typical"][2] as Dictionary).duplicate(true)
	var set_step: int = maxi(1, int(sets_list.size() / 20))
	for si in range(0, sets_list.size(), set_step):
		var s: Dictionary = sets_list[si] as Dictionary
		var sid: String = str(s.get("id", ""))
		var pieces: Array = Array(s.get("pieces", [])).duplicate()
		if pieces.is_empty():
			continue
		var bf_set: Dictionary = base_bf.duplicate(true)
		bf_set["name"] = "set_%s" % sid
		bf_set["realm"] = 4
		bf_set["bonus_slots"] = 6
		bf_set["items"] = pieces
		_assert_build_parity(gd, core, nk, k, bf_set, refs["typical"][4], 7000 + si, "set_%s" % sid, true)

	# Exercise special combat_effects.json records (pool_more, stack_alias, no_ward, only_tag, count, diagram_always, lines, static, not_run)
	var effects_dict: Dictionary = gd.file("combat_effects").get("effects", {})
	var special_ids: Array[String] = []
	for eid in effects_dict:
		var ev: Dictionary = effects_dict[eid] as Dictionary
		if ev.has("pool_more") or ev.has("stack_alias") or ev.has("no_ward") or ev.has("only_tag") \
				or ev.has("count") or ev.has("diagram_always") or ev.has("lines") or ev.has("static") \
				or ev.has("not_run"):
			special_ids.append(str(eid))
	assert_true(special_ids.size() >= 15, "found special combat_effects (%d)" % special_ids.size())
	# Test in chunks of 4 tree_effects per build_file
	for idx in range(0, special_ids.size(), 4):
		var bf_eff: Dictionary = base_bf.duplicate(true)
		bf_eff["name"] = "special_eff_%d" % idx
		var chunk: Array = []
		for j in range(idx, mini(idx + 4, special_ids.size())):
			chunk.append(special_ids[j])
		bf_eff["tree_effects"] = chunk
		bf_eff["counts"] = {"empty_extra_slots": 2, "carried_sword": 1, "root_elements": 3}
		_assert_build_parity(gd, core, nk, k, bf_eff, refs["typical"][2], 8000 + idx, "special_eff_%d" % idx, true)


# ==============================================================================
# 3. Authored cast_builds, 50 generated NPCs across R0-R4, and Diagram payloads
# ==============================================================================

func test_authored_cast_builds_and_generated_npcs_and_diagrams() -> void:
	var gd := game_data()
	var tree := TestFixtures.tree()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var refs: Dictionary = _ref_handles(gd, core, nk, k)

	# Part A: 60 authored living cast members across realms
	var wh: Dictionary = gd.file("world_history")
	var cast_builds: Dictionary = wh.get("cast_builds", {})
	var year: int = int(wh.get("start_year", 1200))
	var db_cast := WorldDB.new()
	var items := ItemFactory.new(gd)
	var gen_cast := BuildGenerator.new(gd, tree, db_cast)
	var checked_cast: int = 0
	for p in wh.get("people", []):
		if not bool(p.get("alive", false)):
			continue
		var key: String = str(p.get("key", ""))
		var spec: Dictionary = cast_builds.get(key, {})
		if spec.is_empty():
			continue
		# Prefer richly authored builds (non-empty thien_phu) so we cover all 54+ authored builds
		if Dictionary(spec.get("thien_phu", {})).is_empty() and checked_cast >= 10:
			continue
		var pid: String = db_cast.add("people", {"name": str(p.get("name", key))})
		var c: Character = CastBuilds.make(gd, tree, db_cast, items, gen_cast, p, spec, pid, "", "", "", year, "101")
		var sheet := StatSheet.build(c, gd, db_cast, tree)
		var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db_cast, sheet)
		var r: int = clampi(int(bf.get("realm", 0)), 0, 4)
		_assert_build_parity(gd, core, nk, k, bf, refs["typical"][r], 9000 + checked_cast, "cast_%s" % key, true)
		checked_cast += 1
		if checked_cast >= 60:
			break
	assert_eq(checked_cast, 60, "verified 60 authored cast_builds")

	# Part B: 50 generated NPCs across R0-R4 (10 per realm, varied archetypes)
	var db_npc := WorldDB.new()
	var gen := BuildGenerator.new(gd, tree, db_npc)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201
	var archetypes: Array[String] = []
	for a_rec in gd.file("world_generation").get("archetypes", []):
		if a_rec is Dictionary and a_rec.has("id"):
			archetypes.append(str(a_rec["id"]))
	archetypes.sort()
	assert_true(archetypes.size() > 0, "archetypes loaded from world_generation")
	var npc_count: int = 0
	for r in 5:
		for j in 10:
			var arch: String = archetypes[(r * 10 + j) % archetypes.size()]
			var pid: String = gen.create_person(rng, {"realm_index": r, "stage": j % 4, "archetype": arch})
			var c: Character = Character.from_dict(db_npc.get_record("people", pid))
			var sheet := StatSheet.build(c, gd, db_npc, tree)
			var bf: Dictionary = FighterCompiler.character_build_file(c, gd, db_npc, sheet)
			_assert_build_parity(gd, core, nk, k, bf, refs["typical"][r], 10000 + npc_count, "npc_r%d_%d_%s" % [r, j, arch], true)
			npc_count += 1
	assert_eq(npc_count, 50, "verified 50 generated NPCs across R0-R4")

	# Part C: Diagram payloads (real diagrams + synthetic mod/adj_mod/gate/feed + talisman + Phu Bao + reserve overflow)
	var lib: Dictionary = gd.file("combat_library")
	var diag_base: Dictionary = (lib["typical"][2] as Dictionary).duplicate(true)
	diag_base["name"] = "diagram_fighter"
	diag_base["realm"] = 2
	diag_base["bonus_slots"] = 4
	# Add a talisman art (active), an exhausted talisman art (0 charges), and an armed Phu Bao
	var arts_with_tal: Array = Array(diag_base["arts"]).duplicate(true)
	arts_with_tal.append({
		"id": "tal_fire_bolt", "c_art": 2.4, "cost_share": 0.0, "cooldown": 3.0,
		"element": "fire", "tags": ["talisman", "quick"],
		"is_talisman": true, "charges": 2,
	})
	arts_with_tal.append({
		"id": "tal_free_slot", "c_art": 2.0, "cost_share": 0.0, "cooldown": 2.0,
		"element": "fire", "tags": ["talisman"],
		"is_talisman": true, "talisman_free_slot": true, "charges": 1,
	})
	diag_base["arts"] = arts_with_tal
	diag_base["phu_bao"] = {
		"id": "pb_test_seal", "c": 5.0, "m_pb": 120.0, "ready_cd": 4.0,
		"dtype": "fire", "element": "fire", "tags": ["phu_bao", "slow"],
		"charges": 1, "neg_dmg_mult": 1.0,
	}

	# C1: Real diagrams from crafting_diagrams.json (truong_xa, tam_tai, ngu_hanh)
	var all_diags: Array = gd.file("crafting_diagrams").get("diagrams", [])
	assert_true(all_diags.size() >= 3, "crafting_diagrams loaded")
	for di in mini(4, all_diags.size()):
		var drec: Dictionary = all_diags[di] as Dictionary
		var bf_real_diag: Dictionary = diag_base.duplicate(true)
		bf_real_diag["name"] = "diag_real_%s" % str(drec.get("id", di))
		var place: Array = ["quick", "main", "tal_fire_bolt", "__phu_bao__", "big"]
		place.resize(Array(drec.get("nodes", [])).size())
		bf_real_diag["diagram"] = {
			"record": drec,
			"placement": place,
			"level": 3,
			"slots": 8,
			"s": 1.25,
			"share": 1.0,
			"eff": 10.0,
		}
		_assert_build_parity(gd, core, nk, k, bf_real_diag, refs["typical"][2], 11000 + di, "diagram_real_%s" % str(drec.get("id", di)), true)

	# C2: Comprehensive synthetic diagram hitting mod (+/-), adj_mod, gate, feed on arts, talisman, and Phu Bao
	var synth_rec: Dictionary = {
		"id": "synth_full",
		"grade": 2,
		"reserve_share": 0.12,
		"max_level": 5,
		"nodes": [
			{"polarity": "+", "rule": {"type": "mod", "key": "art_speed_pct", "value": 15.0}},
			{"polarity": "-", "rule": {"type": "mod", "key": "art_cost_pct", "value": 20.0}},
			{"polarity": "+", "rule": {"type": "adj_mod", "tag": "quick", "key": "damage_pct", "value": 18.0}},
			{"polarity": "+", "rule": {"type": "gate", "cond": {"read": "own.hp_share", "op": ">", "value": 0.2}}},
			{"polarity": "-", "rule": {"type": "mod", "key": "damage_pct", "value": 20.0}},
		],
		"links": [
			{"kind": "adj", "a": 1, "b": 3},
			{"kind": "feed", "from": 1, "to": 2, "seconds": 0.6},
			{"kind": "adj", "a": 1, "b": 5},
		],
	}
	var bf_diag1: Dictionary = diag_base.duplicate(true)
	bf_diag1["name"] = "diagram_synth_full"
	bf_diag1["diagram"] = {
		"record": synth_rec,
		"placement": ["quick", "tal_fire_bolt", "main", "big", "__phu_bao__"],
		"level": 3,
		"slots": 8,
		"s": 1.30,
		"share": 1.0,
		"eff": 5.0,
	}
	_assert_build_parity(gd, core, nk, k, bf_diag1, refs["typical"][2], 11101, "diagram_synth_full", true)

	# C3: Phu Bao under gate + adj_mod + positive art_cost_pct
	var synth_pb: Dictionary = {
		"id": "synth_pb_gate",
		"grade": 2,
		"reserve_share": 0.10,
		"max_level": 5,
		"nodes": [
			{"polarity": "+", "rule": {"type": "mod", "key": "art_speed_pct", "value": 10.0}},
			{"polarity": "-", "rule": {"type": "adj_mod", "tag": "quick", "key": "art_cost_pct", "value": 25.0}},
			{"polarity": "+", "rule": {"type": "gate", "cond": {"read": "foe.hp_share", "op": "<=", "value": 0.95}}},
		],
		"links": [
			{"kind": "adj", "a": 1, "b": 2},
		],
	}
	var bf_diag_pb: Dictionary = diag_base.duplicate(true)
	bf_diag_pb["name"] = "diagram_pb_gate"
	bf_diag_pb["diagram"] = {
		"record": synth_pb,
		"placement": ["quick", "__phu_bao__", "main"],
		"level": 3,
		"slots": 8,
		"s": 1.20,
		"share": 0.75,
		"eff": 0.0,
	}
	_assert_build_parity(gd, core, nk, k, bf_diag_pb, refs["typical"][2], 11102, "diagram_pb_gate", true)

	# C4: Diagram exceeding reserve cap (must be ignored by both GDScript and C++ identically)
	var bf_diag_over: Dictionary = bf_diag1.duplicate(true)
	bf_diag_over["name"] = "diagram_reserve_overflow"
	bf_diag_over["reserved"] = 0.85
	_assert_build_parity(gd, core, nk, k, bf_diag_over, refs["typical"][2], 11103, "diagram_reserve_overflow", true)


# ==============================================================================
# 4. Strict Error / Refusal Parity
# ==============================================================================

func test_error_and_refusal_parity() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var base: Dictionary = (gd.file("combat_library")["typical"][1] as Dictionary).duplicate(true)

	var bad_cases: Array = []

	var b_art: Dictionary = base.duplicate(true)
	b_art["arts"] = [{"lib": "no-such-art-xyz"}]
	bad_cases.append({"label": "unknown_art", "bf": b_art})

	var b_item: Dictionary = base.duplicate(true)
	b_item["items"] = ["no-such-item-xyz"]
	bad_cases.append({"label": "unknown_item", "bf": b_item})

	var b_field: Dictionary = base.duplicate(true)
	b_field["keystones"] = {"k_art": 0.1}
	bad_cases.append({"label": "unknown_field_keystones", "bf": b_field})

	var b_realm_hi: Dictionary = base.duplicate(true)
	b_realm_hi["realm"] = 5
	bad_cases.append({"label": "realm_out_of_range_5", "bf": b_realm_hi})

	var b_realm_lo: Dictionary = base.duplicate(true)
	b_realm_lo["realm"] = -1
	bad_cases.append({"label": "realm_out_of_range_neg1", "bf": b_realm_lo})

	var b_no_layers: Dictionary = base.duplicate(true)
	b_no_layers.erase("layers")
	bad_cases.append({"label": "missing_layers", "bf": b_no_layers})

	var b_eff_mod: Dictionary = base.duplicate(true)
	b_eff_mod["effects"] = [{"id": "bad_m", "on": "always", "do": [{"verb": "mod", "key": "no_such_mod_key", "value": 10}]}]
	bad_cases.append({"label": "unknown_effect_mod_key", "bf": b_eff_mod})

	var b_eff_state: Dictionary = base.duplicate(true)
	b_eff_state["effects"] = [{"id": "bad_st", "on": "fight_start", "do": [{"verb": "state", "set": "undefined_state_xyz"}]}]
	bad_cases.append({"label": "undefined_state_in_effect", "bf": b_eff_state})

	var b_ward: Dictionary = base.duplicate(true)
	b_ward["ward_model"] = "not_drain"
	bad_cases.append({"label": "bad_ward_model", "bf": b_ward})

	var b_purity: Dictionary = base.duplicate(true)
	b_purity["purity"] = {"unknown_el": 0.5}
	bad_cases.append({"label": "unknown_purity_element", "bf": b_purity})

	var b_slots: Dictionary = base.duplicate(true)
	b_slots["realm"] = 0
	b_slots["arts"] = [
		{"lib": "iron-cut"},
		{"lib": "red-petal-burst"},
		{"lib": "crane-wing-slash"},
		{"lib": "river-push"},
		{"lib": "stone-brace"},
		{"lib": "spark-dart"},
	]
	bad_cases.append({"label": "art_slot_overflow", "bf": b_slots})

	var b_comp: Dictionary = base.duplicate(true)
	b_comp["max_companions"] = 1
	b_comp["companions"] = [
		{"id": "c1", "c": 0.3, "interval": 2.0, "type": "physical"},
		{"id": "c2", "c": 0.3, "interval": 2.0, "type": "physical"},
	]
	bad_cases.append({"label": "companion_cap_overflow", "bf": b_comp})

	var b_eff_event: Dictionary = base.duplicate(true)
	b_eff_event["effects"] = [{"id": "bad_ev", "on": "no_such_event", "do": [{"verb": "heal", "amount": 10}]}]
	bad_cases.append({"label": "unknown_effect_event", "bf": b_eff_event})

	var b_eff_verb: Dictionary = base.duplicate(true)
	b_eff_verb["effects"] = [{"id": "bad_v", "on": "fight_start", "do": [{"verb": "no_such_verb"}]}]
	bad_cases.append({"label": "unknown_effect_verb", "bf": b_eff_verb})

	for bc in bad_cases:
		var lbl: String = str(bc["label"])
		var bf: Dictionary = bc["bf"] as Dictionary
		var errs: Array = []
		var prof: FighterProfile = FighterCompiler.from_build_file(bf, gd, [], errs)
		var nat: Dictionary = NativeFightPack.compile_build_file_strict(core, nk, gd, bf)
		assert_true(prof == null and not errs.is_empty(), "%s: GDScript must refuse (got prof=%s errs=%s)" % [lbl, str(prof), str(errs)])
		assert_false(bool(nat.get("ok", true)), "%s: native compile_build_file must refuse" % lbl)
		assert_true(str(nat.get("reason", "")) != "", "%s: native refusal must carry non-empty reason" % lbl)


# ==============================================================================
# 5. Cache Hygiene and Zero Leaked Objects
# ==============================================================================

func test_no_leaked_objects_and_library_cache_hygiene() -> void:
	var gd := game_data()
	var k := CombatConstants.from_game_data(gd)
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var nlib1: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd)
	var nlib2: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd)
	assert_true(nlib1 != null, "pack_library_cached returned handle")
	assert_true(is_same(nlib1, nlib2), "pack_library_cached hits cache on same GameData")
	assert_eq(str((nlib1 as Object).call(&"get_error")), "", "NativeLibrary has no error")

	# Fresh GameData instance gets its own NativeLibrary entry
	var gd2 := GameData.new()
	gd2.setup(DataRegistry.from_files(gd.registry.files()))
	var nlib3: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd2)
	assert_true(nlib3 != null and not is_same(nlib1, nlib3), "fresh GameData gets distinct NativeLibrary handle")

	# Repeated compiles + clear_caches leave zero orphan nodes
	var bf: Dictionary = gd.file("combat_library")["typical"][2] as Dictionary
	for _i in 20:
		var h: RefCounted = FightBackend.compile_build_file(gd, bf)
		assert_true(h != null, "repeated compile ok")
	NativeFightPack.prune_caches()
	FightBackend.reset_for_tests()
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), 0, "zero orphan nodes")
