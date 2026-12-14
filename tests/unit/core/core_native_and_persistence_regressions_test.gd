extends DaoTestSuite
## Regression tests for BUG-0001, BUG-0012, BUG-0013, BUG-0044 (NativeWorldGeo / WorldSimCore),
## BUG-0032 (SaveStore.delete non-ASCII slots), and BUG-0033 (LlmClient IPv6 & malformed choices).

const _LlmClient := preload("res://src/core/llm/llm_client.gd")
const _SaveStore := preload("res://src/core/save/save_store.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

var _tmp_dir: String = ""
var _seq: int = 0


func before_test() -> void:
	super.before_test()
	_WorldSimBackend.force_gdscript = false
	_seq += 1
	_tmp_dir = "user://core_bugfix_unit_tmp_%d_%d" % [OS.get_process_id(), _seq]
	_remove_tree(ProjectSettings.globalize_path(_tmp_dir))


func _require_native() -> bool:
	assert_bool(_WorldSimBackend.is_native_available()).is_true()
	return _WorldSimBackend.is_native_available()


func after_test() -> void:
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""
	super.after_test()


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _base_geo_desc() -> Dictionary:
	return {
		"n_provs": 1,
		"n_settled": 1,
		"n_wild": 0,
		"n_regs": 1,
		"n_terrs": 0,
		"n_goods": 2,
		"n_cls": 2,
		"n_res": 0,
		"prov_is_settled": PackedByteArray([1]),
		"gi_to_ci": PackedInt32Array([0, 1]),
		"cls_kind": PackedInt32Array([0, 0]),
		"set_pidx": PackedInt32Array([0]),
		"set_ridx": PackedInt32Array([0]),
		"set_base_slots": PackedInt32Array([1]),
		"set_land_infra": PackedFloat64Array([1.0]),
	}


func _base_economy_params() -> Dictionary:
	return {
		"n_markets": 1,
		"n_regions": 1,
		"n_classes": 1,
		"n_kinds": 1,
		"n_goods": 1,
		"cls_kind": PackedInt32Array([0]),
		"good_cls": PackedInt32Array([0]),
		"good_uval": PackedFloat64Array([1.0]),
		"reg_market": PackedInt32Array([0]),
		"k_dk": PackedFloat64Array([0.1]),
		"k_s_cap": PackedFloat64Array([10.0]),
		"k_bmix": PackedFloat64Array([0.5]),
		"k_p_max": PackedFloat64Array([5.0]),
		"k_p_maxeff": PackedFloat64Array([5.0]),
		"k_p_min": PackedFloat64Array([0.2]),
		"k_c_ref": PackedFloat64Array([1.0]),
		"k_eps": PackedFloat64Array([0.5]),
		"k_delta": PackedFloat64Array([1.5]),
		"mc_p_old": PackedFloat64Array([1.0]),
		"mc_cover_old": PackedFloat64Array([1.0]),
		"mc_stock_sh_old": PackedFloat64Array([0.5]),
		"mc_d_min": PackedFloat64Array([0.1]),
		"mc_bs": PackedFloat64Array([1.0]),
		"mc_d_scale": PackedFloat64Array([1.0]),
		"mc_s_pre": PackedFloat64Array([1.0]),
		"mc_s_sh": PackedFloat64Array([1.0]),
		"mc_d": PackedFloat64Array([1.0]),
		"mc_craft_in": PackedFloat64Array([0.0]),
		"mc_imp": PackedFloat64Array([0.0]),
		"mc_exp": PackedFloat64Array([0.0]),
		"mc_x_tot": PackedFloat64Array([1.0]),
		"mg_pool_old": PackedFloat64Array([1.0]),
		"mg_own": PackedFloat64Array([1.0]),
		"reg_acc": PackedFloat64Array([1.0]),
		"reg_val_rc": PackedFloat64Array([1.0]),
		"reg_need_rk": PackedFloat64Array([1.0]),
	}


func test_bug_0001_native_world_geo_bake_negative_and_csr_bounds() -> void:
	if not _require_native():
		return
	var geo: RefCounted = _WorldSimBackend.new_geo()
	assert_object(geo).is_not_null()
	if geo == null:
		return

	# Negative n_provs must return false cleanly without std::length_error abort.
	assert_false(bool(geo.call(&"bake", {"n_provs": -1})), "bake rejects n_provs=-1")
	assert_false(str(geo.call(&"get_error")).is_empty(), "get_error populated on n_provs=-1")

	# Negative n_terrs and n_res must be rejected.
	var neg_terrs: Dictionary = _base_geo_desc()
	neg_terrs["n_terrs"] = -1
	assert_false(bool(geo.call(&"bake", neg_terrs)), "bake rejects n_terrs=-1")

	var neg_res: Dictionary = _base_geo_desc()
	neg_res["n_res"] = -1
	assert_false(bool(geo.call(&"bake", neg_res)), "bake rejects n_res=-1")

	# Mismatched loc_ridx / missing loc_split_offsets must be rejected.
	var bad_loc: Dictionary = _base_geo_desc()
	bad_loc["loc_pidx"] = PackedInt32Array([0])
	bad_loc["loc_ridx"] = PackedInt32Array()
	assert_false(bool(geo.call(&"bake", bad_loc)), "bake rejects mismatched loc_ridx")

	# Mismatched hs / site / wd CSR arrays must be rejected.
	var bad_hs: Dictionary = _base_geo_desc()
	bad_hs["hs_pidx"] = PackedInt32Array([0])
	bad_hs["hs_ridx"] = PackedInt32Array()
	assert_false(bool(geo.call(&"bake", bad_hs)), "bake rejects mismatched hs_ridx")

	var bad_site: Dictionary = _base_geo_desc()
	bad_site["site_pidx"] = PackedInt32Array([0])
	bad_site["site_ridx"] = PackedInt32Array()
	assert_false(bool(geo.call(&"bake", bad_site)), "bake rejects mismatched site_ridx")

	var bad_wd: Dictionary = _base_geo_desc()
	bad_wd["wd_wpidx"] = PackedInt32Array([0])
	bad_wd["wd_offsets"] = PackedInt32Array([0, 2])
	bad_wd["wd_sidx"] = PackedInt32Array([0])
	bad_wd["wd_share"] = PackedFloat64Array([1.0])
	assert_false(bool(geo.call(&"bake", bad_wd)), "bake rejects out-of-bounds wd_offsets")

	var bad_set_pidx: Dictionary = _base_geo_desc()
	bad_set_pidx["set_pidx"] = PackedInt32Array([99])
	assert_false(bool(geo.call(&"bake", bad_set_pidx)), "bake rejects out-of-bounds set_pidx")

	# Valid descriptor must still bake cleanly, and subsequent failed bake() calls must preserve
	# the previously baked topology and cached map production state.
	var valid_desc: Dictionary = _base_geo_desc()
	valid_desc["o_s_val"] = 1.0
	valid_desc["loc_pidx"] = PackedInt32Array([0])
	valid_desc["loc_ridx"] = PackedInt32Array([0])
	valid_desc["loc_land_d"] = PackedFloat64Array([1.0])
	valid_desc["loc_s_top"] = PackedFloat64Array([1000.0])
	valid_desc["loc_wsum"] = PackedFloat64Array([1.0])
	valid_desc["loc_ore_gi"] = PackedInt32Array([0])
	valid_desc["loc_split_total"] = PackedInt64Array([0])
	valid_desc["loc_split_offsets"] = PackedInt32Array([0, 0])
	valid_desc["loc_split_weights"] = PackedInt64Array()
	valid_desc["loc_split_gi"] = PackedInt32Array()
	valid_desc["loc_split_ranks"] = PackedInt32Array()
	assert_true(bool(geo.call(&"bake", valid_desc)), "valid descriptor bakes cleanly")

	var mp: Dictionary = geo.call(&"step_map_production", {
		"advance": false,
		"reg_pi_herb": PackedFloat64Array([1.0]),
		"reg_pi_ore": PackedFloat64Array([1.0]),
		"reg_pi_beast": PackedFloat64Array([1.0]),
		"reg_pi_spec": PackedFloat64Array([1.0]),
		"loc_pop": PackedFloat64Array([1.0]),
	})
	assert_eq(mp.get("own_nz_gi", PackedInt32Array()), PackedInt32Array([0]), "cached own_nz_gi populated")

	# Both early-fail (negative dim) and late-fail (set_pidx OOB) must leave prior topology + cache intact.
	assert_false(bool(geo.call(&"bake", {"n_provs": -1})), "subsequent failed bake (negative dim) returns false")
	assert_false(bool(geo.call(&"bake", bad_set_pidx)), "subsequent failed bake (bad set_pidx) returns false")
	var preserved_out: Dictionary = geo.call(&"step_provinces", {
		"set_pop": PackedFloat64Array([1.0]),
		"set_inf_old": PackedFloat64Array([1.0]),
		"b_standing": PackedInt32Array([0]),
		"b_infra": PackedFloat64Array([0.0]),
	})
	var preserved_acc: PackedFloat64Array = preserved_out.get("reg_acc_goods", PackedFloat64Array())
	assert_eq(preserved_acc.size(), 2, "failed bake() preserves previously baked topology")
	assert_true(preserved_acc[0] > 0.0, "failed bake() preserves cached map production state")


func test_bug_0012_step_provinces_ignores_stale_cached_own_nz_gi() -> void:
	if not _require_native():
		return
	var geo: RefCounted = _WorldSimBackend.new_geo()
	assert_object(geo).is_not_null()
	if geo == null:
		return

	var desc: Dictionary = _base_geo_desc()
	desc["o_s_val"] = 1.0
	desc["loc_pidx"] = PackedInt32Array([0])
	desc["loc_ridx"] = PackedInt32Array([0])
	desc["loc_land_d"] = PackedFloat64Array([1.0])
	desc["loc_s_top"] = PackedFloat64Array([1000.0])
	desc["loc_wsum"] = PackedFloat64Array([1.0])
	desc["loc_ore_gi"] = PackedInt32Array([0]) # populates cached_own_nz_gi = [0]
	desc["loc_split_total"] = PackedInt64Array([0])
	desc["loc_split_offsets"] = PackedInt32Array([0, 0])
	desc["loc_split_weights"] = PackedInt64Array()
	desc["loc_split_gi"] = PackedInt32Array()
	desc["loc_split_ranks"] = PackedInt32Array()
	assert_true(bool(geo.call(&"bake", desc)), "bake succeeds for step_provinces test")

	var mp: Dictionary = geo.call(&"step_map_production", {
		"advance": false,
		"reg_pi_herb": PackedFloat64Array([1.0]),
		"reg_pi_ore": PackedFloat64Array([1.0]),
		"reg_pi_beast": PackedFloat64Array([1.0]),
		"reg_pi_spec": PackedFloat64Array([1.0]),
		"loc_pop": PackedFloat64Array([1.0]),
	})
	assert_eq(mp.get("own_nz_gi", PackedInt32Array()), PackedInt32Array([0]), "cached_own_nz_gi starts at [0]")

	var base_p := {
		"own_flat": PackedFloat64Array([0.0, 50.0]),
		"own_nz_offsets": PackedInt32Array([0, 1]),
		"set_pop": PackedFloat64Array([1.0]),
		"set_inf_old": PackedFloat64Array([1.0]),
		"b_standing": PackedInt32Array([0]),
		"b_infra": PackedFloat64Array([0.0]),
	}
	var explicit_p: Dictionary = base_p.duplicate()
	explicit_p["own_nz_gi"] = PackedInt32Array([1])
	var out_exp: Dictionary = geo.call(&"step_provinces", explicit_p)

	var empty_gi_p: Dictionary = base_p.duplicate()
	empty_gi_p["own_nz_gi"] = PackedInt32Array()
	var out_dense: Dictionary = geo.call(&"step_provinces", empty_gi_p)

	var exp_acc: PackedFloat64Array = out_exp.get("reg_acc_goods", PackedFloat64Array())
	var dense_acc: PackedFloat64Array = out_dense.get("reg_acc_goods", PackedFloat64Array())
	assert_eq(exp_acc.size(), 2, "explicit reg_acc_goods has size 2")
	assert_eq(dense_acc.size(), 2, "dense fallback reg_acc_goods has size 2")
	assert_true(exp_acc[1] > 0.0, "good 1 receives positive production")
	assert_true(is_equal_approx(exp_acc[0], dense_acc[0]) and is_equal_approx(exp_acc[1], dense_acc[1]),
			"empty own_nz_gi falls back to dense own_flat instead of stale cached_own_nz_gi")
	assert_eq(out_dense.get("reg_nz_gi", PackedInt32Array()), out_exp.get("reg_nz_gi", PackedInt32Array()),
			"reg_nz_gi matches explicit [1]")


func test_bug_0013_step_economy_markets_validation_and_crafted_csr() -> void:
	if not _require_native():
		return
	var core: RefCounted = _WorldSimBackend.get_core()
	assert_object(core).is_not_null()
	if core == null:
		return

	# Negative n_regions must be rejected cleanly.
	var neg_r: Dictionary = _base_economy_params()
	neg_r["n_regions"] = -1
	assert_true((core.call(&"step_economy_markets", neg_r) as Dictionary).is_empty(),
			"step_economy_markets rejects n_regions=-1")

	# Truncated/omitted crafted arrays when n_craft_classes > 0 must NOT silently skip crafted markets.
	var skip_p: Dictionary = _base_economy_params()
	skip_p["n_craft_classes"] = 1
	skip_p["n_craft_kinds"] = 1
	assert_true((core.call(&"step_economy_markets", skip_p) as Dictionary).is_empty(),
			"step_economy_markets rejects omitted crafted arrays instead of silent skip")

	# Missing/unchecked grp_offsets or rec_* CSR arrays must be rejected instead of null-dereferencing.
	var bad_csr: Dictionary = _base_economy_params()
	bad_csr["n_craft_classes"] = 1
	bad_csr["n_craft_kinds"] = 1
	bad_csr["n_groups"] = 1
	bad_csr["n_realms"] = 1
	bad_csr["prev_world_shares"] = PackedFloat64Array([1.0])
	bad_csr["prev_wsh_present"] = PackedByteArray([1])
	bad_csr["prev_wsh_cls_nonempty"] = PackedByteArray([1])
	bad_csr["cc_kind"] = PackedInt32Array([0])
	bad_csr["cc_tier"] = PackedInt32Array([1])
	bad_csr["cc_realm"] = PackedInt32Array([0])
	bad_csr["cc_rec_offsets"] = PackedInt32Array([0, 1])
	bad_csr["ck_p_max"] = PackedFloat64Array([5.0])
	bad_csr["ck_p_maxeff"] = PackedFloat64Array([5.0])
	bad_csr["ck_p_min"] = PackedFloat64Array([0.2])
	bad_csr["ck_c_ref"] = PackedFloat64Array([1.0])
	bad_csr["ck_eps"] = PackedFloat64Array([0.5])
	bad_csr["ck_delta"] = PackedFloat64Array([1.5])
	bad_csr["ck_dk"] = PackedFloat64Array([0.1])
	bad_csr["ck_s_cap"] = PackedFloat64Array([10.0])
	bad_csr["ck_mil_mix"] = PackedFloat64Array([0.5])
	bad_csr["basket"] = PackedFloat64Array([1.0])
	bad_csr["tp_by_realm"] = PackedInt32Array([1])
	bad_csr["m_heads"] = PackedInt32Array([10])
	bad_csr["m_fill"] = PackedFloat64Array([1.0])
	bad_csr["m_mil_spend"] = PackedFloat64Array([1.0])
	bad_csr["mcc_p_old"] = PackedFloat64Array([1.0])
	bad_csr["mcc_cover_old"] = PackedFloat64Array([1.0])
	bad_csr["mcc_stock_old"] = PackedFloat64Array([0.5])
	bad_csr["mcc_d_min"] = PackedFloat64Array([0.1])
	bad_csr["mcc_out"] = PackedFloat64Array([1.0])
	bad_csr["mcc_plan_old"] = PackedFloat64Array([1.0])
	bad_csr["mcc_plan_ref_old"] = PackedFloat64Array([1.0])
	bad_csr["mcc_fill_now"] = PackedFloat64Array([1.0])
	# grp_offsets, grp_inv_n, rec_* intentionally omitted
	assert_true((core.call(&"step_economy_markets", bad_csr) as Dictionary).is_empty(),
			"step_economy_markets rejects omitted grp_offsets / rec_* CSR arrays")

	# Valid crafted payload succeeds and emits mcc_p_new.
	var ok_craft: Dictionary = bad_csr.duplicate()
	ok_craft["grp_offsets"] = PackedInt32Array([0, 1])
	ok_craft["grp_gi"] = PackedInt32Array([0])
	ok_craft["grp_inv_n"] = PackedFloat64Array([1.0])
	ok_craft["rec_is_named"] = PackedByteArray([1])
	ok_craft["rec_share"] = PackedFloat64Array([1.0])
	ok_craft["rec_grp_idx"] = PackedInt32Array([-1])
	ok_craft["rec_ing_offsets"] = PackedInt32Array([0, 1])
	ok_craft["rec_ing_gi"] = PackedInt32Array([0])
	ok_craft["rec_ing_a"] = PackedFloat64Array([1.0])
	var ok_res: Dictionary = core.call(&"step_economy_markets", ok_craft)
	assert_false(ok_res.is_empty(), "valid crafted step_economy_markets succeeds")
	assert_true(ok_res.has("mcc_p_new"), "valid crafted step_economy_markets emits mcc_p_new")


func test_bug_0044_step_s2_people_batch_validates_realm_lifespans() -> void:
	if not _require_native():
		return
	var core: RefCounted = _WorldSimBackend.get_core()
	assert_object(core).is_not_null()
	if core == null:
		return

	var short_lifespans := {
		"n_realms": 2,
		"realm_lifespans": PackedFloat64Array([100.0]), # shorter than n_realms = 2
		"beast_lifespans": PackedFloat64Array([100.0, 200.0]),
		"realm_max_stages": PackedInt32Array([3, 3]),
	}
	assert_true((core.call(&"step_s2_people_batch", short_lifespans) as Dictionary).is_empty(),
			"step_s2_people_batch rejects realm_lifespans.size() < n_realms")

	var empty_lifespans := {
		"realm_lifespans": PackedFloat64Array(),
		"beast_lifespans": PackedFloat64Array([100.0]),
		"realm_max_stages": PackedInt32Array([3]),
	}
	assert_true((core.call(&"step_s2_people_batch", empty_lifespans) as Dictionary).is_empty(),
			"step_s2_people_batch rejects empty realm_lifespans")

	var valid_s2 := {
		"n_realms": 2,
		"living_slots": PackedInt32Array([0]),
		"age": PackedFloat64Array([20.0]),
		"flags": PackedByteArray([1]),
		"realm": PackedInt32Array([0]),
		"stage": PackedInt32Array([0]),
		"realm_lifespans": PackedFloat64Array([100.0, 200.0]),
		"beast_lifespans": PackedFloat64Array([100.0, 200.0]),
		"realm_max_stages": PackedInt32Array([3, 3]),
	}
	var neg_sects: Dictionary = valid_s2.duplicate()
	neg_sects["n_sects"] = -1
	assert_true((core.call(&"step_s2_people_batch", neg_sects) as Dictionary).is_empty(),
			"step_s2_people_batch rejects n_sects=-1")

	var neg_regs: Dictionary = valid_s2.duplicate()
	neg_regs["n_regs"] = -1
	assert_true((core.call(&"step_s2_people_batch", neg_regs) as Dictionary).is_empty(),
			"step_s2_people_batch rejects n_regs=-1")

	var res: Dictionary = core.call(&"step_s2_people_batch", valid_s2)
	assert_false(res.is_empty(), "valid step_s2_people_batch succeeds")


func test_cr3_step_s2_empty_population_allocates_zero_aggregates_and_event_seed_guard() -> void:
	if not _require_native():
		return
	var core: RefCounted = _WorldSimBackend.get_core()
	assert_object(core).is_not_null()
	if core == null:
		return

	# Empty population (n_slots == 0) with valid non-zero n_regs / n_sects must still emit
	# zero-filled region/sect aggregate arrays sized to n_regs / n_sects.
	var empty_pop := {
		"n_realms": 2,
		"n_regs": 2,
		"n_sects": 2,
		"living_slots": PackedInt32Array(),
		"age": PackedFloat64Array(),
		"flags": PackedByteArray(),
		"realm": PackedInt32Array(),
		"stage": PackedInt32Array(),
		"realm_lifespans": PackedFloat64Array([100.0, 200.0]),
		"beast_lifespans": PackedFloat64Array([100.0, 200.0]),
		"realm_max_stages": PackedInt32Array([3, 3]),
	}
	var s2_res: Dictionary = core.call(&"step_s2_people_batch", empty_pop)
	assert_false(s2_res.is_empty(), "n_slots == 0 with valid n_regs/n_sects succeeds")
	var reg_pop: PackedInt32Array = s2_res.get("reg_pop_flat", PackedInt32Array())
	var reg_heads: PackedInt32Array = s2_res.get("reg_heads_flat", PackedInt32Array())
	var reg_np_heads: PackedInt32Array = s2_res.get("reg_np_heads_flat", PackedInt32Array())
	var sect_heads: PackedInt32Array = s2_res.get("sect_heads_flat", PackedInt32Array())
	assert_eq(reg_pop.size(), 2, "CR3-1: reg_pop_flat sized to n_regs=2 when n_slots==0")
	assert_eq(reg_heads.size(), 4, "CR3-1: reg_heads_flat sized to n_regs*n_realms=4 when n_slots==0")
	assert_eq(reg_np_heads.size(), 4, "CR3-1: reg_np_heads_flat sized to n_regs*n_realms=4 when n_slots==0")
	assert_eq(sect_heads.size(), 4, "CR3-1: sect_heads_flat sized to n_sects*n_realms=4 when n_slots==0")
	assert_eq(reg_pop[0], 0, "reg_pop_flat[0] is zero-filled")
	assert_eq(reg_pop[1], 0, "reg_pop_flat[1] is zero-filled")
	assert_eq((s2_res.get("age", PackedFloat64Array()) as PackedFloat64Array).size(), 0, "age remains empty")

	# NativeWorldGeo.set_event_seed with mismatched prov_ids size must be ignored so
	# roll_province_events stays safe without OOB reads and preserves prior seed hashes.
	var geo: RefCounted = _WorldSimBackend.new_geo()
	assert_object(geo).is_not_null()
	if geo == null:
		return
	var geo_desc := {
		"n_provs": 2,
		"n_settled": 2,
		"n_wild": 0,
		"n_regs": 1,
		"n_terrs": 0,
		"n_goods": 2,
		"n_cls": 2,
		"n_res": 0,
		"seed_s": "seed_ok",
		"prov_ids": PackedStringArray(["p0", "p1"]),
		"prov_is_settled": PackedByteArray([1, 1]),
		"gi_to_ci": PackedInt32Array([0, 1]),
		"cls_kind": PackedInt32Array([0, 0]),
		"set_pidx": PackedInt32Array([0, 1]),
		"set_ridx": PackedInt32Array([0, 0]),
		"set_base_slots": PackedInt32Array([1, 1]),
		"set_land_infra": PackedFloat64Array([1.0, 1.0]),
	}
	assert_true(bool(geo.call(&"bake", geo_desc)), "2-province geo bakes cleanly")

	var ev_names: PackedByteArray = "ev0".to_utf8_buffer()
	var ev_offsets := PackedInt32Array([0, ev_names.size()])
	var ev_wild := PackedByteArray([1])
	var active_flags := PackedByteArray([0, 0])
	var hits_before: PackedInt32Array = geo.call(
			&"roll_province_events", 42, active_flags, ev_names, ev_offsets, PackedFloat64Array([0.5]), ev_wild)

	# Mismatched shorter, empty, and longer prov_ids must not shrink/corrupt prov_hash_prefix.
	geo.call(&"set_event_seed", "bad_short", PackedStringArray(["p0"]))
	geo.call(&"set_event_seed", "bad_empty", PackedStringArray())
	geo.call(&"set_event_seed", "bad_long", PackedStringArray(["p0", "p1", "p2"]))

	var hits_after: PackedInt32Array = geo.call(
			&"roll_province_events", 42, active_flags, ev_names, ev_offsets, PackedFloat64Array([0.5]), ev_wild)
	assert_eq(hits_after, hits_before, "CR3-4: mismatched set_event_seed preserves existing prov_hash_prefix safely")

	var hits_all: PackedInt32Array = geo.call(
			&"roll_province_events", 42, active_flags, ev_names, ev_offsets, PackedFloat64Array([1.0]), ev_wild)
	assert_eq(hits_all, PackedInt32Array([0, 0, 1, 0]), "CR3-4: roll_province_events still rolls all 2 provinces safely")


func test_bug_0032_save_store_delete_supports_non_ascii_slots() -> void:
	var store := _SaveStore.new(_tmp_dir)
	assert_eq(store.write("save", {"protected": true}), OK, "write save.json guard fixture")

	# Non-ASCII-only slot name (e.g. CJK) writes, reads, and deletes cleanly.
	assert_eq(store.write("修仙", {"ok": 1}), OK, "write non-ASCII slot 修仙")
	var doc: Variant = store.read("修仙")
	assert_true(doc is Dictionary and int((doc as Dictionary).get("ok", 0)) == 1, "read non-ASCII slot 修仙")
	assert_eq(store.delete("修仙"), OK, "delete non-ASCII slot 修仙 returns OK")
	assert_false(FileAccess.file_exists(store.describe_path("修仙")), "non-ASCII save file removed from disk")
	assert_true(store.read("修仙") == null, "read returns null after delete")

	# Non-ASCII + whitespace/punctuation & orphaned .swap cleanup.
	assert_eq(store.write("  修仙!!  ", {"ok": 2}), OK, "write padded non-ASCII slot")
	var swap_path: String = store.describe_path("  修仙!!  ") + ".swap"
	var sf := FileAccess.open(swap_path, FileAccess.WRITE)
	sf.store_string("{\"ok\":0}")
	sf.close()
	assert_eq(store.delete("  修仙!!  "), OK, "delete padded non-ASCII slot removes json and swap")
	assert_false(FileAccess.file_exists(store.describe_path("  修仙!!  ")), "padded non-ASCII .json removed")
	assert_false(FileAccess.file_exists(swap_path), "padded non-ASCII .swap removed")

	# Degenerate stems remain rejected without touching save.json.
	for bad in ["", ".", "..", "   ", "!!!", String.chr(0x0301)]:
		assert_eq(store.delete(bad), ERR_INVALID_PARAMETER, "delete rejects degenerate <%s>" % bad)
	assert_true(store.read("save") is Dictionary, "save.json untouched by degenerate deletes")


func test_bug_0033_llm_client_ipv6_parse_url_and_choices_validation() -> void:
	var r_with_port: Dictionary = _LlmClient.parse_url("http://[::1]:11434/v1/chat/completions")
	assert_true(bool(r_with_port.get("ok", false)), "IPv6 URL with port parses ok")
	assert_false(bool(r_with_port.get("tls", true)), "http scheme sets tls=false")
	assert_eq(str(r_with_port.get("host", "")), "::1", "IPv6 host strips brackets")
	assert_eq(int(r_with_port.get("port", 0)), 11434, "IPv6 port parsed accurately")
	assert_eq(str(r_with_port.get("path", "")), "/v1/chat/completions", "IPv6 path preserved")

	var r_no_port: Dictionary = _LlmClient.parse_url("http://[::1]/v1")
	assert_true(bool(r_no_port.get("ok", false)), "IPv6 URL without port parses ok")
	assert_eq(str(r_no_port.get("host", "")), "::1", "IPv6 host without port strips brackets")
	assert_eq(int(r_no_port.get("port", 0)), 80, "http default port 80")
	assert_eq(str(r_no_port.get("path", "")), "/v1", "path preserved")

	var r_https_v6: Dictionary = _LlmClient.parse_url("https://[2001:db8::1]/api")
	assert_true(bool(r_https_v6.get("ok", false)), "https IPv6 URL parses ok")
	assert_true(bool(r_https_v6.get("tls", false)), "https sets tls=true")
	assert_eq(str(r_https_v6.get("host", "")), "2001:db8::1", "full IPv6 host preserved")
	assert_eq(int(r_https_v6.get("port", 0)), 443, "https default port 443")

	for bad_url in [
		"http://[::1/v1",
		"http://[]/v1",
		"http://[::1]:/v1",
		"http://[::1]:abc/v1",
		"http://[::1]:+11434/v1",
		"http://[::1]:0/v1",
		"http://[::1]:65536/v1",
		"http://127.0.0.1:+80/v1",
		"http://127.0.0.1:-80/v1",
		"http://::1/v1",
		"ftp://[::1]/v1",
	]:
		assert_false(bool(_LlmClient.parse_url(bad_url).get("ok", true)),
				"malformed URL rejected: %s" % bad_url)

	# Standard hostname / IPv4 URLs still parse identically.
	var r_std: Dictionary = _LlmClient.parse_url("https://api.deepseek.com")
	assert_true(bool(r_std.get("ok", false)), "standard https URL ok")
	assert_eq(str(r_std.get("host", "")), "api.deepseek.com", "standard host")
	assert_eq(int(r_std.get("port", 0)), 443, "standard port")

	var r_local: Dictionary = _LlmClient.parse_url("http://127.0.0.1:8080/v1")
	assert_true(bool(r_local.get("ok", false)), "IPv4 URL with port ok")
	assert_eq(str(r_local.get("host", "")), "127.0.0.1", "IPv4 host")
	assert_eq(int(r_local.get("port", 0)), 8080, "IPv4 port")

	# Malformed non-Dictionary choices[0] must return structured failure instead of crashing.
	for bad_body in ["{\"choices\":[null]}", "{\"choices\":[\"oops\"]}", "{\"choices\":[123]}"]:
		var parsed_bad: Dictionary = _LlmClient.parse_chat_response(200, bad_body)
		assert_false(bool(parsed_bad.get("ok", true)), "non-Dictionary choices[0] fails cleanly")
		assert_false(str(parsed_bad.get("error", "")).is_empty(), "failure includes error message")

	var parsed_ok: Dictionary = _LlmClient.parse_chat_response(200, "{\"choices\":[{\"message\":{\"content\":\"hi\"}}]}")
	assert_true(bool(parsed_ok.get("ok", false)), "valid choices[0] succeeds")
	assert_eq(str(parsed_ok.get("content", "")), "hi", "valid content extracted")


func test_llm_client_parse_chat_response_rejects_malformed_message_and_content() -> void:
	# Table-driven malformed choices / message / content schemas must fail closed (never coerce or return ok=true).
	var bad_cases: Array = [
		["empty_choices", "{\"choices\":[]}", "no choices"],
		["missing_choices", "{}", "no choices"],
		["non_array_choices", "{\"choices\":{}}", "no choices"],
		["missing_message", "{\"choices\":[{}]}", "malformed choice message"],
		["null_message", "{\"choices\":[{\"message\":null}]}", "malformed choice message"],
		["array_message", "{\"choices\":[{\"message\":[]}]}", "malformed choice message"],
		["string_message", "{\"choices\":[{\"message\":\"hi\"}]}", "malformed choice message"],
		["int_message", "{\"choices\":[{\"message\":42}]}", "malformed choice message"],
		["missing_content", "{\"choices\":[{\"message\":{}}]}", "malformed message content"],
		["null_content", "{\"choices\":[{\"message\":{\"content\":null}}]}", "malformed message content"],
		["int_content", "{\"choices\":[{\"message\":{\"content\":123}}]}", "malformed message content"],
		["bool_content", "{\"choices\":[{\"message\":{\"content\":true}}]}", "malformed message content"],
		["dict_content", "{\"choices\":[{\"message\":{\"content\":{\"text\":\"hi\"}}}]}", "malformed message content"],
		["array_content", "{\"choices\":[{\"message\":{\"content\":[\"hi\"]}}]}", "malformed message content"],
	]
	for entry in bad_cases:
		var lbl: String = str(entry[0])
		var body: String = str(entry[1])
		var expected_err: String = str(entry[2])
		var res: Dictionary = _LlmClient.parse_chat_response(200, body)
		assert_false(bool(res.get("ok", true)), "%s rejected" % lbl)
		assert_eq(str(res.get("content", "nonempty")), "", "%s returns empty content" % lbl)
		var err: String = str(res.get("error", ""))
		assert_true(err.contains(expected_err), "%s error '%s' contains '%s'" % [lbl, err, expected_err])

	# Valid String content (including empty string) continues to succeed cleanly.
	var empty_ok: Dictionary = _LlmClient.parse_chat_response(200, "{\"choices\":[{\"message\":{\"content\":\"\"}}]}")
	assert_true(bool(empty_ok.get("ok", false)), "valid empty string content succeeds")
	assert_eq(str(empty_ok.get("content", "x")), "", "valid empty string content preserved")
	assert_eq(str(empty_ok.get("error", "x")), "", "valid empty string content has empty error")

	var text_ok: Dictionary = _LlmClient.parse_chat_response(200, "{\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"Daoist greeting\"}}]}")
	assert_true(bool(text_ok.get("ok", false)), "valid assistant message succeeds")
	assert_eq(str(text_ok.get("content", "")), "Daoist greeting", "valid assistant content extracted")
	assert_eq(str(text_ok.get("error", "x")), "", "valid assistant message has empty error")
