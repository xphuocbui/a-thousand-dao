extends DaoTestSuite
## Adversarial bounds, atomic bake/load, and thread-safety tests for `world_core` & `ContinentGrid` (Story 003).
## Never names native GDExtension classes as bare GDScript identifiers (ADR-0015 ClassDB-only rule).

const _ContinentGrid := preload("res://src/gameplay/world/continent_grid.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")

var _tmp_dir: String = ""
var _seq: int = 0


func before_test() -> void:
	_WorldSimBackend.force_gdscript = false
	_seq += 1
	_tmp_dir = "user://world_core_bounds_tmp_%d_%d" % [OS.get_process_id(), _seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_tmp_dir))


func after_test() -> void:
	_WorldSimBackend.force_gdscript = false
	if _tmp_dir != "":
		_remove_tree(ProjectSettings.globalize_path(_tmp_dir))
	_tmp_dir = ""


func _require_native() -> bool:
	assert_true(_WorldSimBackend.is_native_available(), "WorldSimBackend native must be available")
	return _WorldSimBackend.is_native_available()


static func _remove_tree(abs_dir: String) -> void:
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	for sub in DirAccess.get_directories_at(abs_dir):
		_remove_tree(abs_dir.path_join(sub))
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	DirAccess.remove_absolute(abs_dir)


func _base_money_params() -> Dictionary:
	return {
		"n_sects": 2,
		"n_regs": 1,
		"n_markets": 1,
		"purses": PackedFloat64Array([100.0]),
		"alive_mask": PackedByteArray([1]),
		"soa_rl": PackedInt32Array([0]),
		"soa_sect": PackedInt32Array([0]),
		"soa_s5": PackedInt32Array([1]),
		"soa_r5": PackedInt32Array([0]),
		"sect_pay_1": PackedFloat64Array([0.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0, 5.0]),
		"stip_cash": PackedFloat64Array([5.0, 10.0, 20.0, 40.0, 80.0]),
		"insolvent_left": PackedFloat64Array([50.0, 50.0]),
		"r5_mi": PackedInt32Array([0, 0, 0, 0, 0]),
		"r5_fidx": PackedInt32Array([0, 1, 2, 3, 4]),
		"r5_cost": PackedFloat64Array([10.0, 10.0, 10.0, 10.0, 10.0]),
		"r5_comm": PackedFloat64Array([2.0, 2.0, 2.0, 2.0, 2.0]),
		"r5_res": PackedFloat64Array([5.0, 5.0, 5.0, 5.0, 5.0]),
		"r5_cap": PackedFloat64Array([20.0, 20.0, 20.0, 20.0, 20.0]),
		"r5_inv_spt": PackedFloat64Array([0.05, 0.05, 0.05, 0.05, 0.05]),
		"r5_sspend": PackedFloat64Array([0.25, 0.25, 0.25, 0.25, 0.25]),
		"m_comm_left": PackedFloat64Array([1000.0]),
		"m_comm_paid": PackedFloat64Array([2.0]),
		"m_fill_n": PackedInt64Array([1, 0, 0, 0, 0]),
		"prov_max": 0.35,
		"s_spend": 0.25,
		"m_comm_abundant": true,
		"safe_fast_math": true,
		"compute_prov_sb": true,
	}


func _base_sect_params(n: int = 2, g_n: int = 1) -> Dictionary:
	var nn: int = n * n
	var gg: int = maxi(g_n, 0) * maxi(g_n, 0)
	var borders := PackedInt32Array()
	var fr := PackedFloat64Array()
	if g_n > 0:
		borders.resize(gg)
		borders.fill(0)
		fr.resize(gg)
		fr.fill(0.0)
	var att := PackedFloat64Array()
	att.resize(nn)
	att.fill(0.0)
	var rel := PackedByteArray()
	rel.resize(nn)
	rel.fill(0)
	var ones := PackedFloat64Array()
	ones.resize(n)
	ones.fill(1.0)
	var ac := PackedInt32Array()
	ac.resize(n)
	ac.fill(0)
	var gg_idx := PackedInt32Array()
	gg_idx.resize(n)
	gg_idx.fill(-1)
	return {
		"n": n,
		"g_n": g_n,
		"align_code": ac,
		"great_gidx": gg_idx,
		"align_factors": ones,
		"bias_all": ones,
		"bias_rivals": ones,
		"bias_opp": ones,
		"bias_from_right": ones,
		"spd_hostile": ones,
		"spd_friendly": ones,
		"bp_vals": ones,
		"pact_lines": PackedFloat64Array([50.0, 50.0]) if n == 2 else ones,
		"borders_mat": borders,
		"fr_mat": fr,
		"att_mat": att,
		"rel_mat": rel,
		"align_same": 30.0,
		"align_opposed": -30.0,
		"k_a": 0.2,
	}


func _base_geo_desc_2provs() -> Dictionary:
	return {
		"n_provs": 2,
		"n_settled": 1,
		"n_wild": 1,
		"n_regs": 1,
		"n_terrs": 0,
		"n_goods": 1,
		"n_cls": 1,
		"n_res": 0,
		"prov_is_settled": PackedByteArray([1, 0]),
		"seed_s": "seed_initial",
		"prov_ids": PackedStringArray(["p0", "p1"]),
		"gi_to_ci": PackedInt32Array([0]),
		"cls_kind": PackedInt32Array([0]),
		"set_pidx": PackedInt32Array([0]),
		"set_ridx": PackedInt32Array([0]),
		"set_base_slots": PackedInt32Array([1]),
		"set_land_infra": PackedFloat64Array([1.0]),
		"wild_pidx": PackedInt32Array([1]),
		"wild_ridx": PackedInt32Array([0]),
		"wild_base_slots": PackedInt32Array([1]),
	}


func _valid_dao_do_desc() -> Dictionary:
	# Diamond graph: 100 -- 200 -- 400 and 100 -- 150 -- 400
	return {
		"node_count": 4,
		"area_count": 2,
		"stat_count": 3,
		"idx_to_id": PackedInt32Array([100, 200, 150, 400]),
		"adj_off": PackedInt32Array([0, 2, 4, 6, 8]),
		"adj_dst": PackedInt32Array([1, 2, 0, 3, 0, 3, 1, 2]),
		"node_flags": PackedByteArray([0, 0, 0, 0]),
		"node_mod_w": PackedFloat64Array([0.0, 10.0, 10.0, 5.0]),
		"node_area_idx": PackedInt32Array([0, 1, 1, 0]),
		"grant_off": PackedInt32Array([0, 0, 1, 1, 1]),
		"grant_val": PackedFloat64Array([0.0]),
		"mod_off": PackedInt32Array([0, 0, 1, 2, 3]),
		"mod_stat_idx": PackedInt32Array([0, 0, 1]),
		"mod_val": PackedFloat64Array([10.0, 5.0, 20.0]),
		"node_has_effect": PackedByteArray([0, 0, 1, 1]),
	}


static func _pack_grid_bytes(w: int, h: int, layers: Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array("DAOGRID1".to_ascii_buffer())
	var hdr := PackedByteArray()
	hdr.resize(6)
	hdr.encode_u16(0, w)
	hdr.encode_u16(2, h)
	hdr.encode_u16(4, layers.size())
	out.append_array(hdr)
	for l in layers:
		var tag_b: PackedByteArray = str(l.tag).to_ascii_buffer()
		while tag_b.size() < 4:
			tag_b.append(32)
		out.append_array(tag_b.slice(0, 4))
		var raw: PackedByteArray = l.raw
		var comp: PackedByteArray = raw.compress(FileAccess.COMPRESSION_DEFLATE) if raw.size() > 0 else PackedByteArray()
		var meta := PackedByteArray()
		meta.resize(10)
		meta.encode_u8(0, int(l.nb))
		meta.encode_u8(1, 1 if bool(l.get("signed", false)) else 0)
		meta.encode_u32(2, int(l.get("raw_len", raw.size())))
		meta.encode_u32(6, int(l.get("comp_len", comp.size())))
		out.append_array(meta)
		out.append_array(l.get("payload", comp))
	return out


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	assert_object(f).is_not_null()
	if f != null:
		f.store_buffer(bytes)
		f.close()


# --- AC-1: Adversarial indirect-index & null-buffer rejection ---

func test_ac1_step_money_npcs_adversarial_bounds_and_edge_cases() -> void:
	if not _require_native():
		return
	var core: RefCounted = _WorldSimBackend.get_core()
	assert_object(core).is_not_null()

	# Negative dimensions
	for neg_k in ["n_sects", "n_regs", "n_markets"]:
		var p_neg: Dictionary = _base_money_params()
		p_neg[neg_k] = -1
		assert_true(_WorldSimBackend.step_money_npcs(p_neg).is_empty(), "rejects %s=-1" % neg_k)

	# soa_s5[i] = -1 and >= sect_pay_1.size()
	var p_s5_neg: Dictionary = _base_money_params()
	p_s5_neg["soa_s5"] = PackedInt32Array([-1])
	assert_true(_WorldSimBackend.step_money_npcs(p_s5_neg).is_empty(), "rejects soa_s5=-1")

	var p_s5_hi: Dictionary = _base_money_params()
	p_s5_hi["soa_s5"] = PackedInt32Array([11]) # sect_pay_1 size is 11 (2*5+1)
	assert_true(_WorldSimBackend.step_money_npcs(p_s5_hi).is_empty(), "rejects soa_s5 >= sect_pay_1.size()")

	# soa_sect[i] = -1 with sp_v < 0.0 and soa_sect[i] = n_sects
	var p_insolv_neg: Dictionary = _base_money_params()
	var sp_ins := (p_insolv_neg["sect_pay_1"] as PackedFloat64Array).duplicate()
	sp_ins[1] = -1.0
	p_insolv_neg["sect_pay_1"] = sp_ins
	p_insolv_neg["soa_sect"] = PackedInt32Array([-1])
	assert_true(_WorldSimBackend.step_money_npcs(p_insolv_neg).is_empty(), "rejects soa_sect=-1 when sp_v < 0")

	var p_sect_hi: Dictionary = _base_money_params()
	p_sect_hi["soa_sect"] = PackedInt32Array([2]) # == n_sects
	assert_true(_WorldSimBackend.step_money_npcs(p_sect_hi).is_empty(), "rejects soa_sect == n_sects")

	# soa_rl[i] = 99 and -1
	var p_rl_hi: Dictionary = _base_money_params()
	p_rl_hi["soa_rl"] = PackedInt32Array([99])
	assert_true(_WorldSimBackend.step_money_npcs(p_rl_hi).is_empty(), "rejects soa_rl=99")

	var p_rl_neg: Dictionary = _base_money_params()
	p_rl_neg["soa_rl"] = PackedInt32Array([-1])
	assert_true(_WorldSimBackend.step_money_npcs(p_rl_neg).is_empty(), "rejects soa_rl=-1")

	# r5_mi[0] = n_markets and r5_fidx[0] = n_markets * 5
	var p_mi_hi: Dictionary = _base_money_params()
	p_mi_hi["r5_mi"] = PackedInt32Array([1, 0, 0, 0, 0]) # == n_markets
	assert_true(_WorldSimBackend.step_money_npcs(p_mi_hi).is_empty(), "rejects r5_mi == n_markets")

	var p_fidx_hi: Dictionary = _base_money_params()
	p_fidx_hi["r5_fidx"] = PackedInt32Array([5, 1, 2, 3, 4]) # == n_markets * 5
	assert_true(_WorldSimBackend.step_money_npcs(p_fidx_hi).is_empty(), "rejects r5_fidx == n_markets * 5")

	# Edge case: 0 NPCs / 0 sects / 0 markets succeeds cleanly
	var p_empty := {
		"n_sects": 0,
		"n_regs": 0,
		"n_markets": 0,
		"purses": PackedFloat64Array(),
		"alive_mask": PackedByteArray(),
		"soa_rl": PackedInt32Array(),
		"soa_sect": PackedInt32Array(),
		"soa_s5": PackedInt32Array(),
		"soa_r5": PackedInt32Array(),
		"sect_pay_1": PackedFloat64Array([0.0]),
		"stip_cash": PackedFloat64Array([5.0, 10.0, 20.0, 40.0, 80.0]),
		"insolvent_left": PackedFloat64Array(),
		"r5_mi": PackedInt32Array(),
		"r5_fidx": PackedInt32Array(),
		"r5_cost": PackedFloat64Array(),
		"r5_comm": PackedFloat64Array(),
		"r5_res": PackedFloat64Array(),
		"r5_cap": PackedFloat64Array(),
		"r5_inv_spt": PackedFloat64Array(),
		"r5_sspend": PackedFloat64Array(),
		"m_comm_left": PackedFloat64Array(),
		"m_comm_paid": PackedFloat64Array(),
		"m_fill_n": PackedInt64Array(),
	}
	var empty_res: Dictionary = _WorldSimBackend.step_money_npcs(p_empty)
	assert_false(empty_res.is_empty(), "0 NPCs / 0 sects / 0 markets succeeds cleanly")
	assert_eq((empty_res.get("purses", PackedFloat64Array()) as PackedFloat64Array).size(), 0, "0 NPCs returns empty purses")

	# Edge case: valid boundary indices (n_sects - 1 = 1, rl = 4, s5 = n_sects * 5 = 10, mi = n_markets - 1 = 0)
	var p_bound: Dictionary = _base_money_params()
	var sp_b := (p_bound["sect_pay_1"] as PackedFloat64Array).duplicate()
	sp_b[10] = -1.0
	p_bound["sect_pay_1"] = sp_b
	p_bound["soa_rl"] = PackedInt32Array([4])
	p_bound["soa_sect"] = PackedInt32Array([1])
	p_bound["soa_s5"] = PackedInt32Array([10])
	p_bound["soa_r5"] = PackedInt32Array([4])
	var bound_res: Dictionary = _WorldSimBackend.step_money_npcs(p_bound)
	assert_false(bound_res.is_empty(), "boundary indices (n_sects-1, rl=4, s5=n_sects*5, n_markets-1) succeed")
	assert_true((bound_res.get("insolvent_paid", PackedFloat64Array()) as PackedFloat64Array)[1] > 0.0, "insolvent_paid[n_sects-1] updated")


func test_ac1_step_sect_attitudes_and_set_event_seed_adversarial() -> void:
	if not _require_native():
		return

	# g_n = 0 with borders_mat=[] and great_gidx=[0, -1] must fail cleanly
	var p_gn0: Dictionary = _base_sect_params(2, 0)
	p_gn0["great_gidx"] = PackedInt32Array([0, -1])
	assert_true(_WorldSimBackend.step_sect_attitudes(p_gn0).is_empty(), "rejects great_gidx=0 when g_n=0")

	# g_n = 1 with great_gidx = [1, 0] (== g_n) must fail cleanly
	var p_gnhi: Dictionary = _base_sect_params(2, 1)
	p_gnhi["great_gidx"] = PackedInt32Array([1, 0])
	assert_true(_WorldSimBackend.step_sect_attitudes(p_gnhi).is_empty(), "rejects great_gidx == g_n")

	# g_n = -1 must fail cleanly
	var p_gnneg: Dictionary = _base_sect_params(2, -1)
	assert_true(_WorldSimBackend.step_sect_attitudes(p_gnneg).is_empty(), "rejects g_n = -1")

	# Valid boundary index g_n - 1 (= 0 for g_n = 1) succeeds cleanly
	var p_ok: Dictionary = _base_sect_params(2, 1)
	p_ok["great_gidx"] = PackedInt32Array([0, 0])
	p_ok["borders_mat"] = PackedInt32Array([1])
	assert_false(_WorldSimBackend.step_sect_attitudes(p_ok).is_empty(), "boundary great_gidx = g_n - 1 succeeds")

	# NativeWorldGeo.set_event_seed validation + no mutation on mismatch
	var geo: RefCounted = _WorldSimBackend.new_geo()
	assert_object(geo).is_not_null()
	assert_false(bool(geo.call(&"set_event_seed", "s", PackedStringArray(["p0"]))), "unbaked set_event_seed returns false")
	assert_false(str(geo.call(&"get_error")).is_empty(), "unbaked set_event_seed sets error")

	assert_true(bool(geo.call(&"bake", _base_geo_desc_2provs())), "bake 2-prov geo succeeds")
	var ev_names: PackedByteArray = "ev0".to_utf8_buffer()
	var ev_off := PackedInt32Array([0, ev_names.size()])
	var ev_ch := PackedFloat64Array([0.5])
	var ev_wild := PackedByteArray([1])
	var hits_before: PackedInt32Array = _WorldSimBackend.roll_province_events(geo, 7, PackedByteArray(), ev_names, ev_off, ev_ch, ev_wild)

	# Mismatched prov_ids size must return false and NOT mutate prov_hash_prefix
	assert_false(bool(geo.call(&"set_event_seed", "other_seed", PackedStringArray(["only_one"]))), "mismatched prov_ids returns false")
	var hits_after_bad: PackedInt32Array = _WorldSimBackend.roll_province_events(geo, 7, PackedByteArray(), ev_names, ev_off, ev_ch, ev_wild)
	assert_eq(hits_after_bad, hits_before, "mismatched set_event_seed preserves prior prov_hash_prefix")

	# Matching prov_ids returns true
	assert_true(bool(geo.call(&"set_event_seed", "seed_new", PackedStringArray(["p0", "p1"]))), "matching set_event_seed returns true")


# --- AC-2: Atomic NativeDaoDoTree::bake & ContinentGrid bounds/atomicity ---

func test_ac2_native_dao_do_tree_atomic_bake_preserves_prior_state() -> void:
	if not _require_native():
		return
	var nt: RefCounted = _WorldSimBackend.new_dao_do_tree()
	assert_object(nt).is_not_null()
	assert_true(_WorldSimBackend.dao_do_bake(nt, _valid_dao_do_desc()), "initial valid DaoDoTree bake succeeds")
	assert_eq(int(nt.call(&"get_node_count")), 4, "node_count == 4")

	var scales := PackedFloat64Array([1.0, 1.0])
	var units := PackedFloat64Array([1.0, 1.0, 1.0])
	var gold_path: PackedInt32Array = _WorldSimBackend.dao_do_path_to(nt, PackedInt32Array([100]), 400, 0, scales, 1.0, 1.0)
	var gold_mods: Dictionary = _WorldSimBackend.dao_do_sum_plain_mods(nt, PackedInt32Array([200, 150, 400]), scales, units)
	assert_eq(gold_path, PackedInt32Array([150, 400]), "golden path_to matches expected lowest-ID tie-break")

	# Malformed grant_off (out of range and non-monotonic) & mod_off (out of range and non-monotonic)
	var bad_grant_oob: Dictionary = _valid_dao_do_desc()
	bad_grant_oob["grant_off"] = PackedInt32Array([0, 0, 99, 99, 99])
	assert_false(_WorldSimBackend.dao_do_bake(nt, bad_grant_oob), "rejects out-of-range grant_off")

	var bad_grant_mono: Dictionary = _valid_dao_do_desc()
	bad_grant_mono["grant_off"] = PackedInt32Array([0, 1, 0, 1, 1])
	assert_false(_WorldSimBackend.dao_do_bake(nt, bad_grant_mono), "rejects non-monotonic grant_off")

	var bad_mod_oob: Dictionary = _valid_dao_do_desc()
	bad_mod_oob["mod_off"] = PackedInt32Array([0, 0, 1, 99, 99])
	assert_false(_WorldSimBackend.dao_do_bake(nt, bad_mod_oob), "rejects out-of-range mod_off")

	var bad_mod_mono: Dictionary = _valid_dao_do_desc()
	bad_mod_mono["mod_off"] = PackedInt32Array([0, 2, 1, 2, 3])
	assert_false(_WorldSimBackend.dao_do_bake(nt, bad_mod_mono), "rejects non-monotonic mod_off")

	# Prior baked tree & outputs remain 100% intact
	assert_eq(int(nt.call(&"get_node_count")), 4, "failed bake preserves node_count")
	assert_eq(_WorldSimBackend.dao_do_path_to(nt, PackedInt32Array([100]), 400, 0, scales, 1.0, 1.0), gold_path,
			"failed bake preserves path_to")
	assert_eq(_WorldSimBackend.dao_do_sum_plain_mods(nt, PackedInt32Array([200, 150, 400]), scales, units), gold_mods,
			"failed bake preserves sum_plain_mods")


func test_ac2_continent_grid_bounds_and_atomic_load_qi() -> void:
	# Build a valid 4x3 grid (12 bytes per u8 layer, 24 bytes per u16 layer)
	var w := 4
	var h := 3
	var n_tiles := w * h
	var u8_zero := PackedByteArray()
	u8_zero.resize(n_tiles)
	u8_zero.fill(0)
	var u8_main := u8_zero.duplicate()
	u8_main[0] = 5
	var u16_elev := PackedByteArray()
	u16_elev.resize(n_tiles * 2)
	u16_elev.encode_s16(0, 1234)

	var base_layers: Array = []
	for tag in ["BIO1", "BIO2", "BIO3", "SHR1", "SHR2", "SHR3", "FEAT", "ROAD", "REGN"]:
		base_layers.append({"tag": tag, "nb": 1, "raw": u8_zero})
	base_layers.append({"tag": "MAIN", "nb": 1, "raw": u8_main})
	for tag in ["TEMP", "RAIN"]:
		var u16_z := PackedByteArray()
		u16_z.resize(n_tiles * 2)
		base_layers.append({"tag": tag, "nb": 2, "raw": u16_z})
	base_layers.append({"tag": "ELEV", "nb": 2, "signed": true, "raw": u16_elev})

	var valid_grid_path: String = _tmp_dir.path_join("valid.grid")
	_write_bytes(valid_grid_path, _pack_grid_bytes(w, h, base_layers))
	var g := _ContinentGrid.load_file(valid_grid_path)
	assert_true(g.errors.is_empty(), "valid synthetic grid loads cleanly: %s" % str(g.errors))
	assert_eq([g.width, g.height], [4, 3], "grid dimensions 4x3")
	assert_eq(g.main_biome(0, 0), 5, "MAIN(0,0) == 5")
	assert_eq(g.elevation_m(0, 0), 1234, "ELEV(0,0) == 1234")

	# Truncated comp_len payload (at + comp_len > buf.size())
	var trunc_path: String = _tmp_dir.path_join("trunc.grid")
	var trunc_bytes: PackedByteArray = _pack_grid_bytes(w, h, [
		{"tag": "MAIN", "nb": 1, "raw": u8_main, "comp_len": 9999, "payload": PackedByteArray([1, 2])},
	])
	_write_bytes(trunc_path, trunc_bytes)
	var g_trunc := _ContinentGrid.load_file(trunc_path)
	assert_false(g_trunc.errors.is_empty(), "truncated comp_len rejected cleanly")

	# Corrupted zlib payload whose decompressed size != raw_len
	var corrupt_path: String = _tmp_dir.path_join("corrupt_zlib.grid")
	var corrupt_bytes: PackedByteArray = _pack_grid_bytes(w, h, [
		{"tag": "MAIN", "nb": 1, "raw": u8_main, "raw_len": n_tiles, "comp_len": 4, "payload": PackedByteArray([0xDE, 0xAD, 0xBE, 0xEF])},
	])
	_write_bytes(corrupt_path, corrupt_bytes)
	var g_corrupt := _ContinentGrid.load_file(corrupt_path)
	assert_false(g_corrupt.errors.is_empty(), "corrupted zlib payload rejected cleanly")

	# Mismatched raw_len / huge u32 comp_len
	var huge_path: String = _tmp_dir.path_join("huge_len.grid")
	var huge_bytes: PackedByteArray = _pack_grid_bytes(w, h, [
		{"tag": "MAIN", "nb": 1, "raw": u8_main, "raw_len": 0x7FFFFFFF, "comp_len": 0x7FFFFFFF, "payload": PackedByteArray([1])},
	])
	_write_bytes(huge_path, huge_bytes)
	var g_huge := _ContinentGrid.load_file(huge_path)
	assert_false(g_huge.errors.is_empty(), "oversized raw_len/comp_len rejected cleanly")

	# Atomic load_qi(): mismatched dimensions (5x3) & truncated qi file leave prior grid intact!
	var mismatch_qi_path: String = _tmp_dir.path_join("mismatch_qi.grid")
	var u8_5x3 := PackedByteArray()
	u8_5x3.resize(5 * 3)
	_write_bytes(mismatch_qi_path, _pack_grid_bytes(5, 3, [{"tag": "DEN1", "nb": 1, "raw": u8_5x3}]))
	assert_false(g.load_qi(mismatch_qi_path), "load_qi rejects 5x3 mismatch")
	assert_eq([g.width, g.height], [4, 3], "failed load_qi preserves width and height")
	assert_eq(g.main_biome(0, 0), 5, "failed load_qi preserves MAIN layer")
	assert_eq(g.elevation_m(0, 0), 1234, "failed load_qi preserves ELEV layer")
	assert_false(g.has_qi(), "failed load_qi does not mark qi loaded")
	assert_false(g.load_qi(trunc_path), "load_qi rejects truncated file atomically")
	assert_eq([g.width, g.height], [4, 3], "truncated load_qi preserves width and height")


# --- AC-3: Thread-safe WorldSimBackend & concurrent NativeDaoDoTree isolation ---

func test_ac3_concurrent_world_sim_backend_and_dao_do_tree_isolation() -> void:
	if not _require_native():
		return
	var nt: RefCounted = _WorldSimBackend.new_dao_do_tree()
	assert_object(nt).is_not_null()
	assert_true(_WorldSimBackend.dao_do_bake(nt, _valid_dao_do_desc()), "bake shared DaoDoTree")

	var scales := PackedFloat64Array([1.0, 1.0])
	var units := PackedFloat64Array([1.0, 1.0, 1.0])
	var gold_path: PackedInt32Array = _WorldSimBackend.dao_do_path_to(nt, PackedInt32Array([100]), 400, 0, scales, 1.0, 1.0)
	var gold_mods: Dictionary = _WorldSimBackend.dao_do_sum_plain_mods(nt, PackedInt32Array([200, 150, 400]), scales, units)
	var gold_money: Dictionary = _WorldSimBackend.step_money_npcs(_base_money_params())

	var results: Array = []
	var res_mtx := Mutex.new()
	var threads: Array[Thread] = []
	for t_i in 4:
		var th := Thread.new()
		threads.append(th)
		var start_err: int = th.start(func() -> void:
			var ok := true
			for _rep in 40:
				if not _WorldSimBackend.is_native_available():
					ok = false
					break
				if _WorldSimBackend.get_core() == null:
					ok = false
					break
				var p: PackedInt32Array = _WorldSimBackend.dao_do_path_to(nt, PackedInt32Array([100]), 400, 0, scales, 1.0, 1.0)
				if p != gold_path:
					ok = false
					break
				var m: Dictionary = _WorldSimBackend.dao_do_sum_plain_mods(nt, PackedInt32Array([200, 150, 400]), scales, units)
				if m != gold_mods:
					ok = false
					break
				var mon: Dictionary = _WorldSimBackend.step_money_npcs(_base_money_params())
				if mon.get("purses", PackedFloat64Array()) != gold_money.get("purses", PackedFloat64Array()):
					ok = false
					break
			res_mtx.lock()
			results.append(ok)
			res_mtx.unlock()
		)
		assert_eq(start_err, OK, "worker thread %d starts cleanly" % t_i)

	for th in threads:
		th.wait_to_finish()

	assert_eq(results.size(), 4, "all 4 worker threads finished")
	for ok in results:
		assert_true(bool(ok), "concurrent worker matched golden native outputs without races")

	# force_gdscript fallback remains functional
	_WorldSimBackend.force_gdscript = true
	assert_false(_WorldSimBackend.is_native_available(), "force_gdscript disables native")
	assert_false(_WorldSimBackend.is_native_dao_do_tree_available(), "force_gdscript disables NativeDaoDoTree")


func test_recompute_talent_place_native_gdscript_parity() -> void:
	if not _require_native():
		return
	var gd := game_data()
	var db := WorldDB.new()
	db.put("places", {"id": "pl_lo", "name": "Barren", "density": 0.02})
	db.put("places", {"id": "pl_mid", "name": "Town", "density": 1.25})
	db.put("places", {"id": "pl_hi", "name": "Peak", "density": 3.6})
	db.put("sects", {"id": "s_seat", "name": "Peak Sect", "hq_place_id": "pl_hi"})
	db.put("sects", {"id": "s_noseat", "name": "Nomad Sect", "hq_place_id": ""})

	# 5 eligible living non-beast non-player NPCs + 3 excluded (beast, player, dead).
	db.put("people", {
		"id": "p1", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 0, "stage": 0, "sect_id": "s_seat", "location_id": "pl_lo",
		"linh_can": {"elements": {"hoa": 80.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p2", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 1, "stage": 2, "sect_id": "s_noseat", "location_id": "pl_mid",
		"linh_can": {"elements": {"kim": 50.0, "moc": 50.0, "thuy": 50.0}, "variants": {"phong": 60.0}},
	})
	db.put("people", {
		"id": "p3", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 2, "stage": 3, "sect_id": "", "location_id": "pl_lo",
		"linh_can": {"elements": {"tho": 70.0, "hoa": 60.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p4", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 3, "stage": 1, "sect_id": "", "location_id": "pl_mid",
		"linh_can": {"elements": {"kim": 40.0, "moc": 40.0, "thuy": 40.0, "hoa": 40.0, "tho": 40.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p5", "alive": true, "is_beast": false, "is_player": false,
		"realm_index": 0, "stage": 1, "sect_id": "", "location_id": "pl_missing",
		"linh_can": {"elements": {"thuy": 75.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p_beast", "alive": true, "is_beast": true, "is_player": false,
		"realm_index": 2, "stage": 0, "sect_id": "", "location_id": "pl_hi",
		"linh_can": {"elements": {"hoa": 90.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p_player", "alive": true, "is_beast": false, "is_player": true,
		"realm_index": 1, "stage": 1, "sect_id": "s_seat", "location_id": "pl_hi",
		"linh_can": {"elements": {"kim": 90.0}, "variants": {}},
	})
	db.put("people", {
		"id": "p_dead", "alive": false, "is_beast": false, "is_player": false,
		"realm_index": 4, "stage": 3, "sect_id": "s_seat", "location_id": "pl_hi",
		"linh_can": {"elements": {"hoa": 95.0}, "variants": {}},
	})

	_WorldSimBackend.force_gdscript = true
	TalentPlace.evict_db_cache(db.get_instance_id())
	var res_gd: Dictionary = TalentPlace.recompute(gd, db, {})

	_WorldSimBackend.force_gdscript = false
	TalentPlace.evict_db_cache(db.get_instance_id())
	var res_nat: Dictionary = TalentPlace.recompute(gd, db, {})

	assert_eq(int(res_nat.get("n", -1)), 5, "recompute counts exactly 5 eligible NPCs")
	assert_eq(int(res_nat.get("n", -1)), int(res_gd.get("n", -2)), "native and GDScript n match")
	assert_near(float(res_nat.get("mean_raw", 0.0)), float(res_gd.get("mean_raw", 0.0)), 1e-12, "native and GDScript mean_raw parity")
	assert_near(float(res_nat.get("mean_s", 0.0)), float(res_gd.get("mean_s", 0.0)), 1e-12, "native and GDScript mean_s parity")

	# Direct kernel parity check for non-sqrt gamma (0.75) and zero gamma (0.0).
	var direct_params := {
		"living_slots": PackedInt32Array([0, 1, 2]),
		"flags": PackedByteArray([1, 1, 1 | 4]),
		"n_eff": PackedInt32Array([0, 0, 0]),
		"realm": PackedInt32Array([0, 0, 0]),
		"stage": PackedInt32Array([0, 0, 0]),
		"sect_idx": PackedInt32Array([0, -1, 0]),
		"place_idx": PackedInt32Array([0, 1, 0]),
		"curve_lut": PackedFloat64Array([1.0, 1.0, 1.0, 1.0]),
		"sect_seat_q": PackedFloat64Array([4.0]),
		"place_q": PackedFloat64Array([1.0, 0.05]),
		"r_count": 1,
		"gamma": 0.75,
		"m_lo": 0.5,
		"m_hi": 2.0,
	}
	var res_pow: Dictionary = _WorldSimBackend.recompute_talent_place(direct_params)
	var exp_mr: float = (4.0 + 0.1) * 0.5
	var exp_ms: float = (
		clampf(pow(4.0 / exp_mr, 0.75), 0.5, 2.0) + clampf(pow(0.1 / exp_mr, 0.75), 0.5, 2.0)
	) * 0.5
	assert_eq(int(res_pow.get("n", -1)), 2, "beast slot excluded")
	assert_near(float(res_pow.get("mean_raw", 0.0)), exp_mr, 1e-12, "non-sqrt gamma mean_raw exact")
	assert_near(float(res_pow.get("mean_s", 0.0)), exp_ms, 1e-12, "non-sqrt gamma mean_s exact")

	direct_params["gamma"] = 0.0
	var res_g0: Dictionary = _WorldSimBackend.recompute_talent_place(direct_params)
	assert_near(float(res_g0.get("mean_s", 0.0)), 1.0, 1e-12, "gamma=0 yields mean_s == 1.0")
	TalentPlace.evict_db_cache(db.get_instance_id())


func test_recompute_talent_place_step_trade_compose_and_step_cave_abode_bounds_safety() -> void:
	if not _require_native():
		return

	# 1. recompute_talent_place: empty params, invalid r_count, mismatched lengths, out-of-bounds indices.
	var tp_empty: Dictionary = _WorldSimBackend.recompute_talent_place({})
	assert_eq(int(tp_empty.get("n", -1)), 0, "empty params returns n=0")
	assert_near(float(tp_empty.get("mean_raw", 0.0)), 1.0, 1e-12, "empty params defaults mean_raw=1.0")
	assert_near(float(tp_empty.get("mean_s", 0.0)), 1.0, 1e-12, "empty params defaults mean_s=1.0")

	assert_true(_WorldSimBackend.recompute_talent_place({"r_count": 0}).is_empty(), "r_count=0 rejected cleanly")
	assert_true(_WorldSimBackend.recompute_talent_place({"r_count": -3}).is_empty(), "r_count=-3 rejected cleanly")
	assert_true(
		_WorldSimBackend.recompute_talent_place({
			"flags": PackedByteArray([1, 1]),
			"realm": PackedInt32Array([0]),
			"stage": PackedInt32Array([0, 0]),
			"r_count": 1,
		}).is_empty(),
		"short realm array rejected cleanly"
	)
	assert_true(
		_WorldSimBackend.recompute_talent_place({
			"flags": PackedByteArray([1, 1]),
			"realm": PackedInt32Array([0, 0]),
			"stage": PackedInt32Array([0]),
			"r_count": 1,
		}).is_empty(),
		"short stage array rejected cleanly"
	)

	var tp_oob: Dictionary = _WorldSimBackend.recompute_talent_place({
		"living_slots": PackedInt32Array([-5, 999, 0]),
		"flags": PackedByteArray([1]),
		"n_eff": PackedInt32Array([-99]),
		"realm": PackedInt32Array([999]),
		"stage": PackedInt32Array([-7]),
		"sect_idx": PackedInt32Array([999]),
		"place_idx": PackedInt32Array([-4]),
		"curve_lut": PackedFloat64Array(),
		"sect_seat_q": PackedFloat64Array(),
		"place_q": PackedFloat64Array(),
		"r_count": 2,
		"gamma": 0.5,
		"m_lo": 0.5,
		"m_hi": 2.0,
	})
	assert_eq(int(tp_oob.get("n", -1)), 1, "out-of-bounds living_slots skipped, valid slot clamped safely")
	assert_true(is_finite(float(tp_oob.get("mean_raw", NAN))), "clamped OOB mean_raw is finite")
	assert_true(is_finite(float(tp_oob.get("mean_s", NAN))), "clamped OOB mean_s is finite")

	# 2. step_trade_compose: empty arrays and mismatched lengths degrade safely without crashes.
	var empty_f := PackedFloat64Array()
	var tc_empty: Dictionary = _WorldSimBackend.step_trade_compose(
		empty_f, empty_f, empty_f, empty_f, empty_f, empty_f, 10.0, 5.0, 1e-6, true
	)
	assert_eq((tc_empty.get("pool", empty_f) as PackedFloat64Array).size(), 0, "empty trade_compose returns empty pool")
	assert_eq((tc_empty.get("ex", empty_f) as PackedFloat64Array).size(), 0, "empty trade_compose returns empty ex")
	assert_near(float(tc_empty.get("total", -1.0)), 0.0, 1e-12, "empty trade_compose total == 0")

	var tc_mismatch: Dictionary = _WorldSimBackend.step_trade_compose(
		PackedFloat64Array([10.0]),
		PackedFloat64Array([5.0, 2.0]),
		empty_f,
		PackedFloat64Array([1.0]),
		empty_f,
		PackedFloat64Array([1.0, 2.0, 3.0]),
		20.0,
		5.0,
		1e-6,
		false
	)
	var tc_pool: PackedFloat64Array = tc_mismatch.get("pool", empty_f)
	assert_eq(tc_pool.size(), 3, "mismatched lengths still return n=uval.size() pool entries safely")
	assert_eq((tc_mismatch.get("ex", empty_f) as PackedFloat64Array).size(), 0, "need_ex=false returns empty ex")
	for v in tc_pool:
		assert_true(is_finite(v) and v >= 0.0, "trade_compose output finite and non-negative")

	# 3. step_cave_abode: empty/mismatched params rejected cleanly; 0-NPC & OOB fields clamped safely.
	assert_true(_WorldSimBackend.step_cave_abode({}).is_empty(), "empty cave_abode params rejected cleanly")
	assert_true(
		_WorldSimBackend.step_cave_abode({
			"purses": PackedFloat64Array([100.0, 200.0]),
			"pid_offsets": PackedInt32Array([0, 1]),
			"grades": PackedInt32Array([1]),
			"unpaid": PackedInt32Array([0, 0]),
			"realms": PackedInt32Array([0, 0]),
			"budgets": PackedFloat64Array([10.0]),
			"top_g": PackedInt32Array([3]),
			"up_f": PackedFloat64Array([1.0]),
			"gc_f": PackedFloat64Array([0.0, 1.0, 2.0, 3.0, 4.0, 5.0]),
		}).is_empty(),
		"mismatched cave_abode grades/pid_offsets rejected cleanly"
	)
	assert_true(
		_WorldSimBackend.step_cave_abode({
			"purses": PackedFloat64Array([100.0]),
			"pid_offsets": PackedInt32Array([0, 0]),
			"grades": PackedInt32Array([1]),
			"unpaid": PackedInt32Array([0]),
			"realms": PackedInt32Array([0]),
			"budgets": PackedFloat64Array([10.0]),
			"top_g": PackedInt32Array([3]),
			"up_f": PackedFloat64Array([1.0]),
			"gc_f": PackedFloat64Array([0.0, 1.0]),
		}).is_empty(),
		"short gc_f (< 6) rejected cleanly"
	)

	var ca_zero: Dictionary = _WorldSimBackend.step_cave_abode({
		"seed_s": "s0",
		"pid_utf8": PackedByteArray(),
		"pid_offsets": PackedInt32Array([0]),
		"purses": PackedFloat64Array(),
		"grades": PackedInt32Array(),
		"unpaid": PackedInt32Array(),
		"realms": PackedInt32Array(),
		"tho_purities": PackedFloat64Array(),
		"budgets": PackedFloat64Array([10.0]),
		"top_g": PackedInt32Array([3]),
		"up_f": PackedFloat64Array([1.0]),
		"gc_f": PackedFloat64Array([0.0, 1.0, 2.0, 3.0, 4.0, 5.0]),
	})
	assert_false(ca_zero.is_empty(), "0-NPC cave_abode succeeds cleanly")
	assert_eq((ca_zero.get("purses", empty_f) as PackedFloat64Array).size(), 0, "0-NPC cave_abode returns empty purses")
	assert_near(float(ca_zero.get("total", -1.0)), 0.0, 1e-12, "0-NPC cave_abode total == 0")

	var ca_oob: Dictionary = _WorldSimBackend.step_cave_abode({
		"seed_s": "s_oob",
		"pid_utf8": "p0".to_utf8_buffer(),
		"pid_offsets": PackedInt32Array([-10, 9999, 1]),
		"purses": PackedFloat64Array([500.0, 50.0]),
		"grades": PackedInt32Array([-2, 99]),
		"unpaid": PackedInt32Array([0, 10]),
		"realms": PackedInt32Array([-5, 99]),
		"tho_purities": PackedFloat64Array(),
		"budgets": PackedFloat64Array([20.0, 50.0]),
		"top_g": PackedInt32Array([3, 5]),
		"up_f": PackedFloat64Array([0.5, 1.0]),
		"gc_f": PackedFloat64Array([0.0, 1.0, 2.0, 3.0, 4.0, 5.0]),
		"abs_season": 12,
		"fade": 4,
		"min_g": 3,
		"res_mult": 2.0,
		"raise_p": 1.0,
		"tho_cut_k": 0.004,
		"has_money": true,
	})
	assert_false(ca_oob.is_empty(), "OOB realms/grades/pid_offsets clamped safely without crash")
	var ca_purses: PackedFloat64Array = ca_oob.get("purses", empty_f)
	assert_eq(ca_purses.size(), 2, "clamped cave_abode returns 2 purses")
	assert_true(is_finite(ca_purses[0]) and ca_purses[0] >= 0.0, "clamped purse 0 finite and non-negative")
	assert_true(is_finite(ca_purses[1]) and ca_purses[1] >= 0.0, "clamped purse 1 finite and non-negative")
