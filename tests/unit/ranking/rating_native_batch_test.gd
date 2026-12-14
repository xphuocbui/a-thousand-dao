extends DaoTestSuite
## Tier 1 Item 1: Native C++17 std::thread batching verification suite.
##
## Covers all 6 required test categories:
## 1. FNV-1a 32-bit UTF-8 hash parity (ASCII, Vietnamese diacritics, emoji, long keys, panel seed parity).
## 2. NativeLadder + scale_profile_rung parity vs GDScript PanelSearch across all 5 realms & negative/positive rungs.
## 3. Negative-rung floor edge case ([-3, -2] / [-4, -1] -> floor(-2.5) == -3, never C++ integer division -2).
## 4. Thread-count invariance across threads = 1, 2, 4, 8, 16 for pairs, mirrors, and panels (Case A/B/C).
## 5. Side::reset() workspace reuse hygiene (heavy Effect/summon/status/Phu Bao fights followed by clean fights).
## 6. Edge cases: empty inputs, single inputs, pre-seeded counts, cooperative cancellation, invalid handles.
##
## Never names FightCore, NativeLadder, NativeBatchCancel, NativeConstants, or NativeProfile as GDScript type
## identifiers (ADR-0015 Decision 7).

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const EXPECTED_DIR := "res://tests/parity/expected/"


func after_test() -> void:
	FightBackend.reset_for_tests()
	super()


func _rs() -> RatingService:
	return RatingService.new(game_data(), WorldDB.new())


static func _assert_panel_equal(test_suite: Object, got_res: Dictionary, got_counts: Dictionary,
		want_res: Dictionary, want_counts: Dictionary, label: String) -> void:
	test_suite.assert_eq(float(got_res.get("base", -999999.0)), float(want_res.get("base", -888888.0)),
			"%s: base exact" % label)
	test_suite.assert_eq(int(got_res.get("fights", -1)), int(want_res.get("fights", -2)),
			"%s: fights exact" % label)
	test_suite.assert_eq(got_res.get("probes", []), want_res.get("probes", []),
			"%s: probes exact" % label)
	test_suite.assert_eq(got_counts, want_counts, "%s: counts exact" % label)


# ==============================================================================
# 1. FNV-1a UTF-8 parity
# ==============================================================================

func test_fnv1a_utf8_parity_and_vietnamese_fighter_id_panel() -> void:
	var core: Object = FightBackend.get_core()
	assert_true(core != null, "FightCore loaded")
	var samples: Array[String] = [
		"",
		"a",
		"rankp:0:0:p1:0:0",
		"rankp:42:3:p1:1:-256",
		"rankp:-1234567890123:999:thoi_khinh_hong:4:256",
		"Thôi Khinh Hồng",
		"Luyện Khí Trúc Cơ Kết Đan Nguyên Anh Hóa Thần",
		"rankp:7:1201:người_chơi_đặc_biệt:2:-3",
		"rankp:99:17:tiểu_tiên_nữ_⚔_🔥:3:15",
		"long_" + "đạo_đồ_".repeat(64) + "_end",
	]
	for s in samples:
		var native_h: int = int(core.call(&"stable_hash_probe", s))
		var gd_h: int = RngUtils.stable_hash(s)
		assert_eq(native_h, gd_h, "FNV-1a UTF-8 exact match for '%s'" % s)

	# End-to-end panel with multi-byte UTF-8 fighter ID must match RatingService.panel_core bit-for-bit.
	var rs := _rs()
	var fid := "Thôi_Khinh_Hồng_⚔"
	var prof: FighterProfile = rs.ladder.rung_profile(2, 11)
	var gd_counts: Dictionary = {}
	var want: Dictionary = rs.panel_core(prof, 2, fid, false, 0, false, gd_counts, 777, 19)
	var out: Array = FightBackend.run_panels_batch(
		[{"profile": prof, "id": fid, "realm": 2, "warm": false, "start_k": 0, "coarse": false, "counts": {}}],
		rs.ladder, rs._knobs, 777, 19, rs._k, 4
	)
	assert_eq(out.size(), 1, "single panel returned")
	var item: Dictionary = out[0] as Dictionary
	_assert_panel_equal(self, item["result"], item["counts"], want, gd_counts, "UTF-8 fid panel")


# ==============================================================================
# 2. NativeLadder + scale_profile_rung parity across all 5 realms & +/- rungs
# ==============================================================================

func test_scale_profile_rung_and_native_ladder_parity_all_realms() -> void:
	var rs := _rs()
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, rs._k)
	assert_true(core != null and nk != null, "native core and constants ready")

	# Verify scale_profile_rung produces bit-identical combat results vs RatingLadder.rung_profile(r, k)
	# across all 5 realms and negative, zero, and positive rungs.
	var test_rungs: Array[int] = [-64, -17, -3, -1, 0, 1, 16, 64]
	for r in 5:
		var base_p: FighterProfile = rs.ladder.rung_profile(r, 0)
		var base_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, rs._k, base_p)
		assert_true(bool(base_pack.get("ok", false)), "base typical realm %d packed" % r)
		var base_handle: RefCounted = base_pack["handle"]
		for k_rung in test_rungs:
			var g: float = pow(2.0, float(k_rung) / (2.0 * float(rs.ladder.rung_div)))
			var scaled_handle: RefCounted = core.call(&"scale_profile_rung", base_handle, g)
			assert_eq(str(scaled_handle.call(&"get_error")), "", "scale_profile_rung r=%d k=%d no error" % [r, k_rung])
			var gd_rung: FighterProfile = rs.ladder.rung_profile(r, k_rung)
			var gd_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, rs._k, gd_rung)
			var raw_scaled: Dictionary = core.call(&"run", base_handle, scaled_handle, nk, 1000 + r * 100 + k_rung, false, {}, false)
			var raw_gd: Dictionary = core.call(&"run", base_handle, gd_pack["handle"], nk, 1000 + r * 100 + k_rung, false, {}, false)
			assert_eq(int(raw_scaled["winner"]), int(raw_gd["winner"]), "scaled vs gd rung winner r=%d k=%d" % [r, k_rung])
			assert_eq(int(raw_scaled["t_ms"]), int(raw_gd["t_ms"]), "scaled vs gd rung t_ms r=%d k=%d" % [r, k_rung])
			assert_eq(float(raw_scaled["a_end"]["hp"]), float(raw_gd["a_end"]["hp"]), "scaled vs gd rung a_hp r=%d k=%d" % [r, k_rung])
			assert_eq(float(raw_scaled["b_end"]["hp"]), float(raw_gd["b_end"]["hp"]), "scaled vs gd rung b_hp r=%d k=%d" % [r, k_rung])

	# Full NativeLadder panel parity across all 5 realms (negative, neutral, positive rungs; cold, warm, coarse).
	var jobs: Array = []
	var want_results: Array = []
	var want_counts: Array = []
	var specs: Array = [
		[0, -24, false, 0, false, "r0_neg_cold"],
		[0, 18, true, 12, false, "r0_pos_warm"],
		[1, -15, false, 0, true, "r1_neg_coarse"],
		[1, 30, true, 24, false, "r1_pos_warm"],
		[2, -8, true, -12, false, "r2_neg_warm"],
		[2, 0, false, 0, false, "r2_zero_cold"],
		[3, 22, true, 16, false, "r3_pos_warm"],
		[4, -10, true, -4, false, "r4_neg_warm"],
	]
	for sp in specs:
		var r: int = int(sp[0])
		var target_k: int = int(sp[1])
		var warm: bool = bool(sp[2])
		var start_k: int = int(sp[3])
		var coarse: bool = bool(sp[4])
		var fid: String = str(sp[5])
		var prof: FighterProfile = rs.ladder.rung_profile(r, target_k)
		var c_gd: Dictionary = {}
		var w: Dictionary = rs.panel_core(prof, r, fid, warm, start_k, coarse, c_gd, 42, 7)
		want_results.append(w)
		want_counts.append(c_gd)
		jobs.append({
			"profile": prof,
			"id": fid,
			"realm": r,
			"warm": warm,
			"start_k": start_k,
			"coarse": coarse,
			"counts": {},
		})

	var native_out: Array = FightBackend.run_panels_batch(jobs, rs.ladder, rs._knobs, 42, 7, rs._k, 4)
	assert_eq(native_out.size(), specs.size(), "all 8 multi-realm panels returned")
	for i in specs.size():
		var item: Dictionary = native_out[i] as Dictionary
		_assert_panel_equal(self, item["result"], item["counts"], want_results[i], want_counts[i], str(specs[i][5]))


# ==============================================================================
# 3. Negative-rung floor edge case ([-3, -2] / [-4, -1] -> floor(-2.5) == -3)
# ==============================================================================

func test_negative_rung_floor_bisection_matches_gdscript_exactly() -> void:
	var rs := _rs()
	# Craft a warm search starting at start_k = -5 with warm_step = 4 so the bracket lands on negative rungs
	# whose odd sums (e.g. (-5 + -2)/2.0 = -3.5 -> -4, (-4 + -1)/2.0 = -2.5 -> -3, (-3 + -2)/2.0 = -2.5 -> -3)
	# would diverge if C++ used integer division instead of floor((last_win + last_loss) / 2.0).
	var custom_knobs: Dictionary = rs._knobs.duplicate(true)
	custom_knobs["warm_step"] = 4
	custom_knobs["probe_fights"] = 4
	var orig_knobs: Dictionary = rs._knobs
	rs._knobs = custom_knobs

	var jobs: Array = []
	var wants: Array = []
	var want_cs: Array = []
	var saw_neg_odd_bisect := false
	for idx in 6:
		var fighter_k: int = -6 + idx   # -6, -5, -4, -3, -2, -1
		var start_k: int = -5 if idx % 2 == 0 else -4
		var prof: FighterProfile = rs.ladder.rung_profile(0, fighter_k)
		var fid := "neg_floor_%d" % idx
		var c_gd: Dictionary = {}
		var w: Dictionary = rs.panel_core(prof, 0, fid, true, start_k, false, c_gd, 2026, 3)
		for pr in Array(w.get("probes", [])):
			if int(pr[0]) == -3 or int(pr[0]) == -2:
				saw_neg_odd_bisect = true
		wants.append(w)
		want_cs.append(c_gd)
		jobs.append({
			"profile": prof,
			"id": fid,
			"realm": 0,
			"warm": true,
			"start_k": start_k,
			"coarse": false,
			"counts": {},
		})

	rs._knobs = orig_knobs
	assert_true(saw_neg_odd_bisect, "test cases actually probed negative rungs -3/-2")

	for n_threads in [1, 4, 8]:
		var got: Array = FightBackend.run_panels_batch(jobs, rs.ladder, custom_knobs, 2026, 3, rs._k, n_threads)
		assert_eq(got.size(), jobs.size(), "neg-floor batch size (threads=%d)" % n_threads)
		for i in jobs.size():
			var item: Dictionary = got[i] as Dictionary
			_assert_panel_equal(self, item["result"], item["counts"], wants[i], want_cs[i],
					"neg-floor[%d] threads=%d" % [i, n_threads])


# ==============================================================================
# 4. Thread-count invariance (threads = 1, 2, 4, 8, 16)
# ==============================================================================

func test_thread_count_invariance_pairs_mirrors_and_panels() -> void:
	var rs := _rs()
	var thread_counts: Array[int] = [1, 2, 4, 8, 16]

	# --- 4a. Pairs batch (48 fights, mixing as_a = 1 and as_a = 0) ---
	var pair_a: Array = []
	var pair_b: Array = []
	var pair_seeds := PackedInt64Array()
	var pair_as_a := PackedByteArray()
	var ref_scores := PackedFloat64Array()
	for i in 48:
		var r: int = i % 3
		var pa: FighterProfile = rs.ladder.rung_profile(r, (i % 7) - 3)
		var pb: FighterProfile = rs.ladder.rung_profile(r, ((i * 3) % 7) - 3)
		var sd: int = 50000 + i * 17
		var side_a: bool = (i % 2 == 0)
		pair_a.append(pa)
		pair_b.append(pb)
		pair_seeds.append(sd)
		pair_as_a.append(1 if side_a else 0)
		ref_scores.append(rs.fight_score(pa, pb, sd, side_a))

	for t in thread_counts:
		var got_s: PackedFloat64Array = FightBackend.run_pairs_batch(pair_a, pair_b, pair_seeds, pair_as_a, rs._k, t)
		assert_eq(got_s, ref_scores, "run_pairs_batch bit-identical at threads=%d" % t)

	# --- 4b. Mirrors batch (32 duels, mixing swap_sides = 0 and 1) ---
	var mir_a: Array = []
	var mir_b: Array = []
	var mir_seeds := PackedInt64Array()
	var mir_swaps := PackedByteArray()
	var ref_mirrors: Array = []
	for i in 32:
		var r: int = i % 3
		var pa: FighterProfile = rs.ladder.rung_profile(r, (i % 5) - 2)
		var pb: FighterProfile = rs.ladder.rung_profile(r, ((i + 2) % 5) - 2)
		var sd: int = 90000 + i * 13
		var sw: bool = (i % 2 == 1)
		mir_a.append(pa)
		mir_b.append(pb)
		mir_seeds.append(sd)
		mir_swaps.append(1 if sw else 0)
		ref_mirrors.append(_MarketAuctions.run_mirror_duel(pa, pb, rs._k, sd, sw))

	for t in thread_counts:
		var got_m: Dictionary = FightBackend.run_mirrors_batch(mir_a, mir_b, mir_seeds, mir_swaps, rs._k, t)
		var wcs: PackedByteArray = got_m["win_codes"]
		var ahp: PackedFloat64Array = got_m["a_hp_frac"]
		var bhp: PackedFloat64Array = got_m["b_hp_frac"]
		assert_eq(wcs.size(), 32, "mirrors count at threads=%d" % t)
		for i in 32:
			var wc_str: String = "A" if wcs[i] == 0 else ("B" if wcs[i] == 1 else "D")
			var ref_row: Array = ref_mirrors[i] as Array
			assert_eq(wc_str, str(ref_row[0]), "mirror[%d] win_code threads=%d" % [i, t])
			assert_eq(ahp[i], float(ref_row[1]), "mirror[%d] a_hp_frac threads=%d" % [i, t])
			assert_eq(bhp[i], float(ref_row[2]), "mirror[%d] b_hp_frac threads=%d" % [i, t])

	# --- 4c. Panels batch: single (Case C), small wave of 3 (Case B/C boundary), large wave of 20 (Case B) ---
	var all_jobs: Array = []
	for i in 20:
		var r: int = i % 3
		var prof: FighterProfile = rs.ladder.rung_profile(r, (i % 9) - 4)
		all_jobs.append({
			"profile": prof,
			"id": "inv_p%d" % i,
			"realm": r,
			"warm": (i % 2 == 1),
			"start_k": ((i % 5) - 2) * 4 if (i % 2 == 1) else 0,
			"coarse": (i % 3 == 0),
			"counts": {},
		})

	for slice_len in [1, 3, 20]:
		var sub_jobs: Array = all_jobs.slice(0, slice_len)
		var base_1t: Array = FightBackend.run_panels_batch(sub_jobs, rs.ladder, rs._knobs, 31415, 9, rs._k, 1)
		assert_eq(base_1t.size(), slice_len, "1T panels slice=%d" % slice_len)
		for t in [2, 4, 8, 16]:
			var got_t: Array = FightBackend.run_panels_batch(sub_jobs, rs.ladder, rs._knobs, 31415, 9, rs._k, t)
			assert_eq(got_t.size(), slice_len, "panels slice=%d threads=%d" % [slice_len, t])
			for i in slice_len:
				var ref_item: Dictionary = base_1t[i] as Dictionary
				var cur_item: Dictionary = got_t[i] as Dictionary
				_assert_panel_equal(self, cur_item["result"], cur_item["counts"],
						ref_item["result"], ref_item["counts"], "slice=%d[%d] threads=%d" % [slice_len, i, t])


# ==============================================================================
# 5. Side::reset() workspace reuse hygiene
# ==============================================================================

func test_side_reset_workspace_reuse_hygiene_after_heavy_fights() -> void:
	var rs := _rs()
	var k: CombatConstants = rs._k
	var loader := FighterProfileLoader.new(k)

	# Load heavy parity fixtures with Effects, summons, statuses, wards, shields, and Phu Bao / talismans.
	var heavy_pairs: Array = []
	for fname in DirAccess.get_files_at(EXPECTED_DIR):
		if not fname.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(EXPECTED_DIR + fname))
		if not (parsed is Dictionary):
			continue
		var doc: Dictionary = parsed as Dictionary
		if not doc.has("a") or not doc.has("b"):
			continue
		var pa: FighterProfile = loader.from_sim_build(doc["a"] as Dictionary, fname + ".a")
		var pb: FighterProfile = loader.from_sim_build(doc["b"] as Dictionary, fname + ".b")
		if pa != null and pb != null and (not pa.effects.is_empty() or not pb.effects.is_empty() or not pa.phu_bao.is_empty() or not pb.phu_bao.is_empty()):
			heavy_pairs.append([pa, pb, int(doc.get("seed", 1))])
		if heavy_pairs.size() >= 12:
			break
	assert_true(heavy_pairs.size() >= 4, "loaded heavy Effect/status/Phu Bao parity pairs (%d)" % heavy_pairs.size())

	# Build a single-threaded batch (threads = 1, guaranteeing ONE reused fc::Fight workspace) that alternates
	# heavy fights and clean fights, and verify every fight's mirror result (winner + exact hp_fracs) is
	# 100% bit-identical to a fresh single-fight FightBackend.run().
	var a_list: Array = []
	var b_list: Array = []
	var seeds := PackedInt64Array()
	var swaps := PackedByteArray()
	var fresh_ref: Array = []

	for idx in heavy_pairs.size():
		var hp_pair: Array = heavy_pairs[idx] as Array
		var h_a: FighterProfile = hp_pair[0] as FighterProfile
		var h_b: FighterProfile = hp_pair[1] as FighterProfile
		var h_seed: int = int(hp_pair[2])
		a_list.append(h_a)
		b_list.append(h_b)
		seeds.append(h_seed)
		swaps.append(0)
		fresh_ref.append(_MarketAuctions.run_mirror_duel(h_a, h_b, k, h_seed, false))

		# Immediately follow with a clean fight on the exact same reused fc::Fight workspace.
		var clean_a: FighterProfile = rs.ladder.rung_profile(idx % 3, (idx % 5) - 2)
		var clean_b: FighterProfile = rs.ladder.rung_profile(idx % 3, ((idx + 1) % 5) - 2)
		var clean_seed: int = 77000 + idx
		a_list.append(clean_a)
		b_list.append(clean_b)
		seeds.append(clean_seed)
		swaps.append(idx % 2)
		fresh_ref.append(_MarketAuctions.run_mirror_duel(clean_a, clean_b, k, clean_seed, (idx % 2) == 1))

	var reused: Dictionary = FightBackend.run_mirrors_batch(a_list, b_list, seeds, swaps, k, 1)
	var wcs: PackedByteArray = reused["win_codes"]
	var ahp: PackedFloat64Array = reused["a_hp_frac"]
	var bhp: PackedFloat64Array = reused["b_hp_frac"]
	assert_eq(wcs.size(), fresh_ref.size(), "all interleaved heavy+clean fights ran")
	for i in fresh_ref.size():
		var wc_str: String = "A" if wcs[i] == 0 else ("B" if wcs[i] == 1 else "D")
		var ref_row: Array = fresh_ref[i] as Array
		assert_eq(wc_str, str(ref_row[0]), "reused workspace[%d] win_code exact" % i)
		assert_eq(ahp[i], float(ref_row[1]), "reused workspace[%d] a_hp_frac exact" % i)
		assert_eq(bhp[i], float(ref_row[2]), "reused workspace[%d] b_hp_frac exact" % i)


# ==============================================================================
# 6. Empty, single, pre-seeded counts, cooperative cancel, invalid handle safety
# ==============================================================================

func test_empty_single_preseeded_counts_cancellation_and_invalid_handles() -> void:
	var rs := _rs()
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, rs._k)
	var p0: FighterProfile = rs.ladder.rung_profile(0, 0)
	var p1: FighterProfile = rs.ladder.rung_profile(0, 4)

	# --- 6a. Empty inputs ---
	assert_eq(FightBackend.run_pairs_batch([], [], PackedInt64Array(), PackedByteArray(), rs._k, 4).size(), 0,
			"empty pairs returns empty")
	assert_eq(FightBackend.run_panels_batch([], rs.ladder, rs._knobs, 1, 1, rs._k, 4).size(), 0,
			"empty panels returns empty")
	var empty_m: Dictionary = FightBackend.run_mirrors_batch([], [], PackedInt64Array(), PackedByteArray(), rs._k, 4)
	assert_eq((empty_m["win_codes"] as PackedByteArray).size(), 0, "empty mirrors returns empty win_codes")

	# --- 6b. Single inputs ---
	var one_pair: PackedFloat64Array = FightBackend.run_pairs_batch([p0], [p1], PackedInt64Array([123]), PackedByteArray([1]), rs._k, 4)
	assert_eq(one_pair.size(), 1, "single pair size 1")
	assert_eq(one_pair[0], rs.fight_score(p0, p1, 123, true), "single pair matches fight_score")

	var one_mir: Dictionary = FightBackend.run_mirrors_batch([p0], [p1], PackedInt64Array([456]), PackedByteArray([1]), rs._k, 4)
	var one_mir_ref: Array = _MarketAuctions.run_mirror_duel(p0, p1, rs._k, 456, true)
	var one_wc: String = "A" if one_mir["win_codes"][0] == 0 else ("B" if one_mir["win_codes"][0] == 1 else "D")
	assert_eq([one_wc, one_mir["a_hp_frac"][0], one_mir["b_hp_frac"][0]], one_mir_ref, "single mirror matches run_mirror_duel")

	# --- 6c. Pre-seeded counts (untouched rung keys preserved + probed rung keys continued) ---
	var seed_counts := {"0": 12, "-99": 7, "64": 3}
	var gd_counts: Dictionary = seed_counts.duplicate()
	var want_p: Dictionary = rs.panel_core(p1, 0, "preseeded_p", false, 0, false, gd_counts, 55, 4)
	var got_p_arr: Array = FightBackend.run_panels_batch(
		[{"profile": p1, "id": "preseeded_p", "realm": 0, "warm": false, "start_k": 0, "coarse": false, "counts": seed_counts}],
		rs.ladder, rs._knobs, 55, 4, rs._k, 4
	)
	assert_eq(got_p_arr.size(), 1, "preseeded panel returned")
	var got_p: Dictionary = got_p_arr[0] as Dictionary
	_assert_panel_equal(self, got_p["result"], got_p["counts"], want_p, gd_counts, "preseeded counts")
	assert_eq(int((got_p["counts"] as Dictionary).get("-99", -1)), 7, "untouched preseeded rung key preserved")

	# --- 6d. Cooperative cancellation (pre-cancelled, reset, and SeasonBatch cancel) ---
	var tok: RefCounted = FightBackend.make_batch_cancel()
	assert_true(tok != null, "make_batch_cancel returns NativeBatchCancel")
	assert_false(bool(tok.call(&"is_cancelled")), "starts not cancelled")
	tok.call(&"cancel")
	assert_true(bool(tok.call(&"is_cancelled")), "is_cancelled true after cancel()")

	var c_pairs: PackedFloat64Array = FightBackend.run_pairs_batch(
		[p0, p1], [p1, p0], PackedInt64Array([1, 2]), PackedByteArray([1, 1]), rs._k, 4, tok
	)
	assert_eq(c_pairs, PackedFloat64Array([-1.0, -1.0]), "pre-cancelled pairs stay -1.0")

	var c_mir: Dictionary = FightBackend.run_mirrors_batch(
		[p0, p1], [p1, p0], PackedInt64Array([1, 2]), PackedByteArray([0, 1]), rs._k, 4, tok
	)
	assert_eq(c_mir["win_codes"], PackedByteArray([255, 255]), "pre-cancelled mirrors stay 255")

	var c_pan: Array = FightBackend.run_panels_batch(
		[{"profile": p0, "id": "c1", "realm": 0, "warm": false, "start_k": 0, "coarse": true, "counts": {}}],
		rs.ladder, rs._knobs, 1, 1, rs._k, 4, tok
	)
	assert_eq(c_pan.size(), 1, "pre-cancelled panel returns slot")
	assert_true((c_pan[0] as Dictionary).is_empty(), "pre-cancelled panel entry is empty dict")

	# reset() restores normal execution
	tok.call(&"reset")
	assert_false(bool(tok.call(&"is_cancelled")), "reset clears cancellation")
	var after_reset: PackedFloat64Array = FightBackend.run_pairs_batch(
		[p0], [p1], PackedInt64Array([123]), PackedByteArray([1]), rs._k, 4, tok
	)
	assert_eq(after_reset[0], one_pair[0], "pairs run normally after cancel.reset()")

	# SeasonBatch.cancel() before run() leaves results empty
	var sb := SeasonBatch.new(rs)
	sb.game_seed = 7
	sb.season = 1
	sb.budget = 200
	sb.panel_budget = 100
	var pj := SeasonBatch.PanelJob.new()
	pj.id = "cancel_me"
	pj.realm = 0
	pj.profile = p0
	pj.max_fights = 32
	sb.panels.append(pj)
	sb.cancel()
	sb.run(true)
	assert_true(pj.result.is_empty(), "SeasonBatch.cancel() prevents panel execution")

	# Mid-flight cancellation from another thread stops a large pair batch cleanly without crash or deadlock.
	var big_a: Array = []
	var big_b: Array = []
	var big_seeds := PackedInt64Array()
	var big_as_a := PackedByteArray()
	var p_r4: FighterProfile = rs.ladder.rung_profile(4, 0)
	const MID_N := 8000
	big_a.resize(MID_N)
	big_b.resize(MID_N)
	big_seeds.resize(MID_N)
	big_as_a.resize(MID_N)
	for i in MID_N:
		big_a[i] = p_r4
		big_b[i] = p_r4
		big_seeds[i] = 80000 + i
		big_as_a[i] = 1
	var mid_tok: RefCounted = FightBackend.make_batch_cancel()
	var stopper := Thread.new()
	stopper.start(func() -> void:
		OS.delay_msec(2)
		mid_tok.call(&"cancel")
	)
	var mid_scores: PackedFloat64Array = FightBackend.run_pairs_batch(big_a, big_b, big_seeds, big_as_a, rs._k, 2, mid_tok)
	stopper.wait_to_finish()
	assert_eq(mid_scores.size(), MID_N, "mid-flight cancelled pairs returns full array length")
	var skipped_count := 0
	for sc in mid_scores:
		assert_true(sc == -1.0 or sc == 0.0 or sc == 0.5 or sc == 1.0, "every slot is valid score or -1.0")
		if sc < 0.0:
			skipped_count += 1
	assert_true(skipped_count > 0, "mid-flight cancel skipped remaining fights (%d/%d skipped)" % [skipped_count, MID_N])

	# --- 6e. Invalid handle & bounds safety (ADR-0015: return empty cleanly without crashing) ---
	var bad_scale: RefCounted = core.call(&"scale_profile_rung", null, 1.5)
	assert_true(str(bad_scale.call(&"get_error")) != "", "scale_profile_rung(null) reports error")
	var bad_lad: RefCounted = core.call(&"pack_ladder", null, [], [], 4, 1)
	assert_true(str(bad_lad.call(&"get_error")) != "", "pack_ladder(null) reports error")
	var bad_pairs: PackedFloat64Array = core.call(&"run_pairs_batch", null, [], PackedInt32Array([0]),
			PackedInt32Array([0]), PackedInt64Array([1]), PackedByteArray([1]), 2, null)
	assert_eq(bad_pairs.size(), 0, "run_pairs_batch(null k) returns empty")
	var bad_len_pairs: PackedFloat64Array = core.call(&"run_pairs_batch", nk, [], PackedInt32Array([0, 1]),
			PackedInt32Array([0]), PackedInt64Array([1]), PackedByteArray([1]), 2, null)
	assert_eq(bad_len_pairs.size(), 0, "run_pairs_batch(mismatched lengths) returns empty")
	var bad_panels: Array = core.call(&"run_panels_batch", nk, null, [{}], rs._knobs, 1, 1, 2, null)
	assert_eq(bad_panels.size(), 0, "run_panels_batch(null ladder) returns empty")
	var bad_mirrors: Dictionary = core.call(&"run_mirrors_batch", null, [], PackedInt32Array([0]),
			PackedInt32Array([0]), PackedInt64Array([1]), PackedByteArray([0]), 2, null)
	assert_true(bad_mirrors.is_empty(), "run_mirrors_batch(null k) returns empty")


# ==============================================================================
# 7. Adversarial bounds & invalid knobs safety (FightCore C++ contract)
# ==============================================================================

func test_fight_core_adversarial_bounds_and_invalid_knobs_fail_safely() -> void:
	var rs := _rs()
	var core: Object = FightBackend.get_core()
	assert_true(core != null, "FightCore loaded")
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, rs._k)
	assert_true(nk != null, "constants packed")

	var p0_pack: Dictionary = NativeFightPack.pack_profile_cached(core, nk, rs._k, rs.ladder.rung_profile(0, 0))
	assert_true(bool(p0_pack.get("ok", false)), "base profile packed")
	var p0: RefCounted = p0_pack["handle"]
	var bad_prof: RefCounted = core.call(&"scale_profile_rung", null, 1.0)
	assert_true(str(bad_prof.call(&"get_error")) != "", "broken profile handle has non-empty error")

	# Compact valid 1-realm ladder (k_min = -2, k_max = 2, rung_div = 1) for panel probes.
	var lad_row := PackedFloat64Array([900.0, 950.0, 1000.0, 1050.0, 1100.0])
	var lad: RefCounted = core.call(&"pack_ladder", nk, [p0], [lad_row], 2, 1, -2)
	assert_eq(str(lad.call(&"get_error")), "", "compact valid ladder packs cleanly")
	assert_eq(int(lad.call(&"get_realm_count")), 1, "compact ladder realm_count == 1")
	assert_eq(int(lad.call(&"get_k_min")), -2, "compact ladder k_min == -2")
	assert_eq(int(lad.call(&"get_k_max")), 2, "compact ladder k_max == 2")

	# --- 7a. scale_profile_rung with g = 0.0 / -1.0 / NAN / INF / -INF and broken profile ---
	for bad_g in [0.0, -1.0, NAN, INF, -INF]:
		var scaled: RefCounted = core.call(&"scale_profile_rung", p0, bad_g)
		assert_true(scaled != null, "scale_profile_rung(g=%s) returns handle" % str(bad_g))
		assert_true(str(scaled.call(&"get_error")) != "",
				"scale_profile_rung(g=%s) reports error" % str(bad_g))
	var scaled_broken: RefCounted = core.call(&"scale_profile_rung", bad_prof, 1.5)
	assert_true(str(scaled_broken.call(&"get_error")) != "",
			"scale_profile_rung(broken profile) reports error")

	# --- 7b. pack_ladder with k_min > k_max, rung_div <= 0, and malformed arrays ---
	var lad_k_inv: RefCounted = core.call(&"pack_ladder", nk, [p0], [PackedFloat64Array([1000.0])], 1, 1, 5)
	assert_true(str(lad_k_inv.call(&"get_error")) != "", "pack_ladder(k_min=5 > k_max=1) reports error")

	var lad_neg_kmax: RefCounted = core.call(&"pack_ladder", nk, [p0], [PackedFloat64Array([1000.0])], -2, 1)
	assert_true(str(lad_neg_kmax.call(&"get_error")) != "",
			"pack_ladder(default k_min=-k_max > k_max) reports error")

	for bad_div in [0, 0.0, -2]:
		var lad_div: RefCounted = core.call(&"pack_ladder", nk, [p0], [PackedFloat64Array([1000.0])], 0, bad_div, 0)
		assert_true(str(lad_div.call(&"get_error")) != "",
				"pack_ladder(rung_div=%s) reports error" % str(bad_div))

	var lad_row_len: RefCounted = core.call(&"pack_ladder", nk, [p0], [PackedFloat64Array([950.0, 1000.0])], 2, 1, -2)
	assert_true(str(lad_row_len.call(&"get_error")) != "", "pack_ladder(row size mismatch) reports error")

	var lad_bad_row: RefCounted = core.call(&"pack_ladder", nk, [p0], ["not_an_array"], 0, 1, 0)
	assert_true(str(lad_bad_row.call(&"get_error")) != "", "pack_ladder(non-array ladder row) reports error")

	var lad_bad_prof: RefCounted = core.call(&"pack_ladder", nk, [bad_prof], [PackedFloat64Array([1000.0])], 0, 1, 0)
	assert_true(str(lad_bad_prof.call(&"get_error")) != "", "pack_ladder(broken typical profile) reports error")

	var lad_mismatch: RefCounted = core.call(&"pack_ladder", nk, [p0], [lad_row, lad_row], 2, 1, -2)
	assert_true(str(lad_mismatch.call(&"get_error")) != "", "pack_ladder(realm count mismatch) reports error")

	# --- 7c. run_pairs_batch negative & >= n_prof indices and invalid profile entries ---
	var one_seed := PackedInt64Array([101])
	var one_flag := PackedByteArray([1])
	var oob_pairs: Array = [
		[[p0], PackedInt32Array([-1]), PackedInt32Array([0]), "a_idx=-1"],
		[[p0], PackedInt32Array([0]), PackedInt32Array([-1]), "b_idx=-1"],
		[[p0], PackedInt32Array([1]), PackedInt32Array([0]), "a_idx==n_prof"],
		[[p0], PackedInt32Array([0]), PackedInt32Array([99]), "b_idx>=n_prof"],
		[[], PackedInt32Array([0]), PackedInt32Array([0]), "empty profiles with idx=0"],
		[[bad_prof], PackedInt32Array([0]), PackedInt32Array([0]), "broken profile entry"],
		[["not_a_profile"], PackedInt32Array([0]), PackedInt32Array([0]), "non-object profile entry"],
	]
	for spec in oob_pairs:
		var got_p: PackedFloat64Array = core.call(
				&"run_pairs_batch", nk, spec[0], spec[1], spec[2], one_seed, one_flag, 2, null)
		assert_eq(got_p.size(), 0, "run_pairs_batch(%s) returns empty" % str(spec[3]))

	# --- 7d. run_mirrors_batch negative & >= n_prof indices, length mismatch, invalid profile ---
	for spec in oob_pairs:
		var got_m: Dictionary = core.call(
				&"run_mirrors_batch", nk, spec[0], spec[1], spec[2], one_seed, one_flag, 2, null)
		assert_true(got_m.is_empty(), "run_mirrors_batch(%s) returns empty dict" % str(spec[3]))

	var mis_m: Dictionary = core.call(
			&"run_mirrors_batch", nk, [p0], PackedInt32Array([0, 0]), PackedInt32Array([0]), one_seed, one_flag, 2, null)
	assert_true(mis_m.is_empty(), "run_mirrors_batch(length mismatch) returns empty dict")

	# --- 7e. run_panels_batch out-of-range realm/start_k, invalid knobs, non-Dict jobs ---
	var base_knobs: Dictionary = {
		"warm_step": 1,
		"cold_step": 1,
		"probe_fights": 2,
		"coarse_probe_fights": 2,
		"coarse_bracket": 1,
		"prior_games": 1.0,
	}
	var valid_job: Dictionary = {
		"profile": p0,
		"id": "adv_ok",
		"realm": 0,
		"warm": false,
		"start_k": 0,
		"coarse": true,
		"counts": {},
	}
	var baseline: Array = core.call(&"run_panels_batch", nk, lad, [valid_job], base_knobs, 11, 1, 1, null)
	assert_eq(baseline.size(), 1, "baseline valid panel job succeeds")
	assert_false((baseline[0] as Dictionary).is_empty(), "baseline panel entry populated")

	for bad_realm in [-1, 1, 99]:
		var j: Dictionary = valid_job.duplicate()
		j["realm"] = bad_realm
		var res: Array = core.call(&"run_panels_batch", nk, lad, [j], base_knobs, 11, 1, 1, null)
		assert_eq(res.size(), 0, "run_panels_batch(realm=%d) returns empty" % bad_realm)

	for bad_k in [-3, -99, 3, 99]:
		var j: Dictionary = valid_job.duplicate()
		j["start_k"] = bad_k
		var res: Array = core.call(&"run_panels_batch", nk, lad, [j], base_knobs, 11, 1, 1, null)
		assert_eq(res.size(), 0, "run_panels_batch(start_k=%d) returns empty" % bad_k)

	for bad_knob_key in ["warm_step", "cold_step", "probe_fights", "coarse_probe_fights", "coarse_bracket"]:
		var kb: Dictionary = base_knobs.duplicate()
		kb[bad_knob_key] = 0
		var res: Array = core.call(&"run_panels_batch", nk, lad, [valid_job], kb, 11, 1, 1, null)
		assert_eq(res.size(), 0, "run_panels_batch(%s=0) returns empty" % bad_knob_key)
		kb[bad_knob_key] = -1
		var res_neg: Array = core.call(&"run_panels_batch", nk, lad, [valid_job], kb, 11, 1, 1, null)
		assert_eq(res_neg.size(), 0, "run_panels_batch(%s=-1) returns empty" % bad_knob_key)

	for bad_entry in ["not_a_dict", 42, null, []]:
		var res: Array = core.call(&"run_panels_batch", nk, lad, [bad_entry], base_knobs, 11, 1, 1, null)
		assert_eq(res.size(), 0, "run_panels_batch(non-Dict job %s) returns empty" % str(bad_entry))

	var bad_prof_job: Dictionary = valid_job.duplicate()
	bad_prof_job["profile"] = bad_prof
	assert_eq((core.call(&"run_panels_batch", nk, lad, [bad_prof_job], base_knobs, 11, 1, 1, null) as Array).size(),
			0, "run_panels_batch(broken profile in job) returns empty")
	assert_eq((core.call(&"run_panels_batch", nk, lad_k_inv, [valid_job], base_knobs, 11, 1, 1, null) as Array).size(),
			0, "run_panels_batch(broken ladder handle) returns empty")
