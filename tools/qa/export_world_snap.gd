extends SceneTree
## Exports a real Seed-11 Y1200 5,000-cultivator world (`WorldBuilder.generate()`) into a
## self-contained `WCS1` binary snapshot (`reports/sim_cli_seed11_y1200.wcs1`) consumed by
## the standalone Godot-free C++17 `sim_cli` soak engine, including:
##   - 0x01 GEO_TOPO   (real 705 provinces, 1,536 places, herb/resource sites, Season-0 events/prod)
##   - 0x02 ECON       (real 11 markets, 20 regions, goods, classes, craft recipes, stocks)
##   - 0x03 PEOPLE     (real 5,000 living NPCs SoA, TalentPlace LUTs, PCG32 state)
##   - 0x04 MONEY      (real purses, stipends, r5 tables, market commons, mission payouts)
##   - 0x05 MISC       (real ~61 sects attitudes/relations + real loose-cultivator cave abodes)
##   - 0x06 AGENCY     (real 1,536-place travel matrix, travelers, eval_due SoA, coloc shortlists)
##   - 0x07 TREE       (real DaoDoTree CSR + real cultivator open nodes, scales, units, targets)
##   - 0x08 FIGHT_JSON (real fc::Constants, CombatLibrary, 5x673 LadderData, compiled cast builds, jobs)
##   - 0x09 GOLDEN     (Season-0 bit-exact FNV-1a-64 reference hashes computed by Godot native DLLs)
##
## Usage:
##   Godot_v4.7.1-stable_win64_console.exe --headless --quit --path . \
##       -s res://tools/qa/export_world_snap.gd -- \
##       --seed 11 --out reports/sim_cli_seed11_y1200.wcs1

const _ProvincesEvents := preload("res://src/gameplay/world/provinces_events.gd")
const _ProvincesSeason := preload("res://src/gameplay/world/provinces_season.gd")
const _WorldTickerS2 := preload("res://src/gameplay/world/world_ticker_s2.gd")
const _WorldTickerDemographics := preload("res://src/gameplay/world/world_ticker_demographics.gd")
const _NpcAgencyEngine := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _NpcColoc := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _NpcWorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const _S8FastCache := preload("res://src/gameplay/world/s8_fast_cache.gd")
const _TravelCostMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")

const FNV64_OFFSET: int = -3750763034362895579  # 0xcbf29ce484222325u in two's complement int64
const FNV64_PRIME: int = 1099511628211          # 0x100000001b3u

const SEC_GEO_TOPO: int = 0x01
const SEC_ECON: int = 0x02
const SEC_PEOPLE: int = 0x03
const SEC_MONEY: int = 0x04
const SEC_MISC: int = 0x05
const SEC_AGENCY: int = 0x06
const SEC_TREE: int = 0x07
const SEC_FIGHT_JSON: int = 0x08
const SEC_GOLDEN: int = 0x09


func _init() -> void:
	quit(_run(OS.get_cmdline_user_args()))


static func _arg(args: PackedStringArray, key: String, def: String) -> String:
	var i: int = args.find(key)
	if i >= 0 and i + 1 < args.size():
		return str(args[i + 1])
	return def


static func _resolve_path(raw: String) -> String:
	var p: String = ProjectSettings.globalize_path(raw.strip_edges())
	if not p.is_absolute_path():
		var d: DirAccess = DirAccess.open(".")
		if d != null:
			p = d.get_current_dir().path_join(p)
	return p


# --- Bit-exact FNV-1a-64 helpers matching native/sim_cli/sim_types.hpp ---------------------------

static func _fnv64_bytes(h: int, data: PackedByteArray) -> int:
	var cur: int = h
	for i in data.size():
		cur = (cur ^ data[i]) * FNV64_PRIME
	return cur


static func _fnv64_u8(h: int, v: int) -> int:
	return (h ^ (v & 0xFF)) * FNV64_PRIME


static func _fnv64_u32(h: int, v: int) -> int:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, v)
	return _fnv64_bytes(h, b)


static func _fnv64_i32(h: int, v: int) -> int:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_s32(0, v)
	return _fnv64_bytes(h, b)


static func _fnv64_i64(h: int, v: int) -> int:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_s64(0, v)
	return _fnv64_bytes(h, b)


static func _fnv64_f64(h: int, v: float) -> int:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_double(0, v)
	return _fnv64_bytes(h, b)


static func _fnv64_vec_u8(h: int, arr: PackedByteArray) -> int:
	var cur: int = _fnv64_u32(h, arr.size())
	return _fnv64_bytes(cur, arr)


static func _fnv64_vec_i32(h: int, arr: PackedInt32Array) -> int:
	var cur: int = _fnv64_u32(h, arr.size())
	if arr.size() > 0:
		cur = _fnv64_bytes(cur, arr.to_byte_array())
	return cur


static func _fnv64_vec_i64(h: int, arr: PackedInt64Array) -> int:
	var cur: int = _fnv64_u32(h, arr.size())
	if arr.size() > 0:
		cur = _fnv64_bytes(cur, arr.to_byte_array())
	return cur


static func _fnv64_vec_f32(h: int, arr: PackedFloat32Array) -> int:
	var cur: int = _fnv64_u32(h, arr.size())
	if arr.size() > 0:
		cur = _fnv64_bytes(cur, arr.to_byte_array())
	return cur


static func _fnv64_vec_f64(h: int, arr: PackedFloat64Array) -> int:
	var cur: int = _fnv64_u32(h, arr.size())
	if arr.size() > 0:
		cur = _fnv64_bytes(cur, arr.to_byte_array())
	return cur


# --- StreamPeerBuffer Little-Endian Binary Helpers -----------------------------------------------

static func _new_spb() -> StreamPeerBuffer:
	var spb := StreamPeerBuffer.new()
	spb.big_endian = false
	return spb


static func _put_vec_u8(spb: StreamPeerBuffer, arr: PackedByteArray) -> void:
	spb.put_u32(arr.size())
	if arr.size() > 0:
		spb.put_data(arr)


static func _put_vec_i32(spb: StreamPeerBuffer, arr: PackedInt32Array) -> void:
	spb.put_u32(arr.size())
	if arr.size() > 0:
		spb.put_data(arr.to_byte_array())


static func _put_vec_i64(spb: StreamPeerBuffer, arr: PackedInt64Array) -> void:
	spb.put_u32(arr.size())
	if arr.size() > 0:
		spb.put_data(arr.to_byte_array())


static func _put_vec_f32(spb: StreamPeerBuffer, arr: PackedFloat32Array) -> void:
	spb.put_u32(arr.size())
	if arr.size() > 0:
		spb.put_data(arr.to_byte_array())


static func _put_vec_f64(spb: StreamPeerBuffer, arr: PackedFloat64Array) -> void:
	spb.put_u32(arr.size())
	if arr.size() > 0:
		spb.put_data(arr.to_byte_array())


static func _put_str(spb: StreamPeerBuffer, s: String) -> void:
	var b: PackedByteArray = s.to_utf8_buffer()
	spb.put_u32(b.size())
	if b.size() > 0:
		spb.put_data(b)


static func _pack_string_table(strs: PackedStringArray) -> Dictionary:
	var bytes := PackedByteArray()
	var offs := PackedInt32Array()
	offs.resize(strs.size() + 1)
	for i in strs.size():
		offs[i] = bytes.size()
		bytes.append_array(strs[i].to_utf8_buffer())
	offs[strs.size()] = bytes.size()
	return {"bytes": bytes, "offs": offs}


static func _ensure_i32(v: Variant) -> PackedInt32Array:
	return v as PackedInt32Array if v is PackedInt32Array else PackedInt32Array()


static func _ensure_i64(v: Variant) -> PackedInt64Array:
	return v as PackedInt64Array if v is PackedInt64Array else PackedInt64Array()


static func _ensure_f64(v: Variant) -> PackedFloat64Array:
	return v as PackedFloat64Array if v is PackedFloat64Array else PackedFloat64Array()


static func _ensure_u8(v: Variant) -> PackedByteArray:
	return v as PackedByteArray if v is PackedByteArray else PackedByteArray()


static func _invert_id_map(id_to_idx: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	out.resize(id_to_idx.size())
	for k in id_to_idx:
		var idx: int = int(id_to_idx[k])
		if idx >= 0 and idx < out.size():
			out[idx] = str(k)
	return out


# --- Main Exporter Pipeline ----------------------------------------------------------------------

func _run(args: PackedStringArray) -> int:
	var t_all: int = Time.get_ticks_msec()
	var seed_val: int = int(_arg(args, "--seed", "11"))
	var out_rel: String = _arg(args, "--out", "reports/sim_cli_seed11_y1200.wcs1")
	var out_path: String = _resolve_path(out_rel)

	if not WorldSimBackend.is_native_available():
		push_error("export_world_snap: native world_core GDExtension is NOT available")
		return 1
	if not FightBackend.is_native_available():
		push_error("export_world_snap: native fight_core GDExtension is NOT available")
		return 1

	var gd: GameData = GameData.load_from(GameData.DEFAULT_DIR)
	if gd == null:
		push_error("export_world_snap: GameData.load_from returned null")
		return 1
	var tree: DaoDoTree = DaoDoTree.load_map(gd)
	if tree == null:
		push_error("export_world_snap: DaoDoTree.load_map returned null")
		return 1

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var wb := WorldBuilder.new(gd, tree)
	var db: WorldDB = wb.generate(rng, str(seed_val))
	if not wb.errors.is_empty():
		push_error("export_world_snap: WorldBuilder errors: %s" % str(wb.errors))
		return 1

	var year: int = wb.current_year
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var abs_s: int = year * spy
	var seed_s: String = str(seed_val)
	print(
		"export_world_snap: generated real Seed-%d Y%d world (living=%d, places=%d, provs=%d, regions=%d, sects=%d) in %d ms"
		% [
			seed_val,
			year,
			db.living_raw().size(),
			db.count("places"),
			db.count(Provinces.TABLE),
			db.count("regions"),
			db.count("sects"),
			Time.get_ticks_msec() - t_all,
		]
	)

	var golden := {}
	var sec_geo: PackedByteArray = _export_geo(gd, db, seed_s, abs_s, golden)
	if sec_geo.is_empty():
		return 1
	var econ_and_heads: Dictionary = _export_econ(gd, db, golden)
	var sec_econ: PackedByteArray = econ_and_heads.get("bytes", PackedByteArray())
	if sec_econ.is_empty():
		return 1
	var ppl_pack: Dictionary = _export_people(gd, db, rng, abs_s, golden)
	var sec_people: PackedByteArray = ppl_pack.get("bytes", PackedByteArray())
	if sec_people.is_empty():
		return 1
	var sec_money: PackedByteArray = _export_money(gd, db, ppl_pack, golden)
	if sec_money.is_empty():
		return 1
	var sec_misc: PackedByteArray = _export_misc(gd, db, seed_s, abs_s, golden)
	if sec_misc.is_empty():
		return 1
	var sec_agency: PackedByteArray = _export_agency(gd, db, seed_val, seed_s, abs_s, ppl_pack, golden)
	if sec_agency.is_empty():
		return 1
	var sec_tree: PackedByteArray = _export_tree(gd, db, tree, golden)
	if sec_tree.is_empty():
		return 1
	var sec_fight: PackedByteArray = _export_fight(gd, db, tree, seed_val, 0, golden)
	if sec_fight.is_empty():
		return 1
	var sec_golden: PackedByteArray = _pack_golden(golden)

	# Assemble WCS1 binary payload (all sections after the 32-byte header).
	var sections: Array = [
		[SEC_GEO_TOPO, sec_geo],
		[SEC_ECON, sec_econ],
		[SEC_PEOPLE, sec_people],
		[SEC_MONEY, sec_money],
		[SEC_MISC, sec_misc],
		[SEC_AGENCY, sec_agency],
		[SEC_TREE, sec_tree],
		[SEC_FIGHT_JSON, sec_fight],
		[SEC_GOLDEN, sec_golden],
	]
	var body := _new_spb()
	for pair in sections:
		var tag: int = int(pair[0])
		var payload: PackedByteArray = pair[1] as PackedByteArray
		body.put_u32(tag)
		body.put_u32(1)
		body.put_u64(payload.size())
		body.put_data(payload)
	var body_bytes: PackedByteArray = body.data_array
	var payload_fnv: int = _fnv64_bytes(FNV64_OFFSET, body_bytes)

	var hdr := _new_spb()
	hdr.put_data("WCS1".to_ascii_buffer())
	hdr.put_u32(1)                  # version
	hdr.put_u32(1)                  # flags: bit0 = HAS_GOLDEN
	hdr.put_u32(sections.size())    # n_sections
	hdr.put_u64(seed_val)
	hdr.put_64(payload_fnv)

	var out_dir: String = out_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(out_dir)
	var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		push_error("export_world_snap: cannot open %s for writing" % out_path)
		return 1
	f.store_buffer(hdr.data_array)
	f.store_buffer(body_bytes)
	f.close()

	var total_bytes: int = hdr.data_array.size() + body_bytes.size()
	print(
		"export_world_snap: WROTE %s (%.2f MB, %d sections, fnv64=0x%016x) in %d ms"
		% [out_path, float(total_bytes) / (1024.0 * 1024.0), sections.size(), payload_fnv, Time.get_ticks_msec() - t_all]
	)
	return 0


# --- Section 0x01: GEO_TOPO ----------------------------------------------------------------------

func _export_geo(gd: GameData, db: WorldDB, seed_s: String, abs_s: int, golden: Dictionary) -> PackedByteArray:
	var geo: RefCounted = WorldSimBackend.new_geo()
	if geo == null:
		push_error("export_world_snap: new_geo failed")
		return PackedByteArray()

	var p_bundle: Dictionary = Provinces._prov_meta_bundle(gd, db)
	var gm: Dictionary = Provinces._good_meta_map(gd)
	var mp_cfg: Dictionary = MapProduction._cfg(gd)
	var pv_cfg: Dictionary = Provinces.cfg(gd)

	var all_v: Array = p_bundle.all_v
	var all_vid: PackedStringArray = p_bundle.all_vid
	var all_is_set: PackedByteArray = p_bundle.all_is_set
	var set_v: Array = p_bundle.set_v
	var wild_v: Array = p_bundle.wild_v
	var vid_to_pidx: Dictionary = p_bundle.vid_to_pidx
	var reg_recs: Array = p_bundle.reg_recs
	var rid_to_ridx: Dictionary = p_bundle.rid_to_ridx

	var n_provs: int = all_v.size()
	var n_settled: int = set_v.size()
	var n_wild: int = wild_v.size()
	var n_regs: int = reg_recs.size()
	var gi_to_good: PackedStringArray = gm.gi_to_good
	var gi_to_ci: PackedInt32Array = gm.gi_to_ci
	var good_gi: Dictionary = gm.good_gi
	var cls_names: PackedStringArray = gm.cls_names
	var cls_kind: PackedInt32Array = gm.cls_kind
	var n_goods: int = gi_to_good.size()
	var n_cls: int = cls_names.size()

	var wd_rows: Array = Provinces._wild_direct_rows(gd, db, p_bundle)
	var wd_wpidx := PackedInt32Array()
	var wd_offsets := PackedInt32Array()
	var wd_sidx := PackedInt32Array()
	var wd_share := PackedFloat64Array()
	wd_wpidx.resize(wd_rows.size())
	wd_offsets.resize(wd_rows.size() + 1)
	for wi in wd_rows.size():
		var row: Array = wd_rows[wi] as Array
		wd_wpidx[wi] = int(row[3])
		wd_offsets[wi] = wd_sidx.size()
		var t_sidx: PackedInt32Array = row[1] as PackedInt32Array
		var t_sh: PackedFloat64Array = row[2] as PackedFloat64Array
		for ti in t_sidx.size():
			wd_sidx.append(t_sidx[ti])
			wd_share.append(t_sh[ti])
	wd_offsets[wd_rows.size()] = wd_sidx.size()

	var ss_total := PackedInt64Array()
	var ss_offsets := PackedInt32Array()
	var ss_weights := PackedInt64Array()
	var ss_gi := PackedInt32Array()
	var ss_ranks := PackedInt32Array()
	var beast_sg_idx: int = -1
	var res_to_sg: Dictionary = {}
	var beast_entry: Array = MapProduction._beast_ws_entry(gd)
	var beast_ws: Array = beast_entry[0] as Array
	var beast_tot: int = int(beast_entry[1])
	if beast_tot > 0 and not beast_ws.is_empty():
		beast_sg_idx = ss_total.size()
		ss_offsets.append(ss_weights.size())
		ss_total.append(beast_tot)
		var bkeys := PackedStringArray()
		for e in beast_ws:
			var bk: String = str((e as Array)[0])
			bkeys.append(bk)
			ss_weights.append(int((e as Array)[1]))
			ss_gi.append(int(good_gi.get(bk, -1)))
		for rk in WorldSimBackend.compute_lex_ranks(bkeys):
			ss_ranks.append(rk)
	var sp_raw: Dictionary = MapProduction._site_split_map(gd)
	for res_k in sp_raw:
		var spe: Array = sp_raw[res_k] as Array
		var stot: int = int(spe[1])
		if stot <= 0:
			continue
		var skeys: PackedStringArray = spe[2] as PackedStringArray
		var sweights: PackedInt64Array = spe[3] as PackedInt64Array
		res_to_sg[str(res_k)] = ss_total.size()
		ss_offsets.append(ss_weights.size())
		ss_total.append(stot)
		for k_i in skeys.size():
			ss_weights.append(sweights[k_i])
			ss_gi.append(int(good_gi.get(skeys[k_i], -1)))
		for rk in WorldSimBackend.compute_lex_ranks(skeys):
			ss_ranks.append(rk)
	ss_offsets.append(ss_weights.size())

	var rw_map: Dictionary = MapProduction._herb_rw_map(gd)
	var rare_kinds: Array = Array(mp_cfg.get("rare_ground", {}).get("kinds", []))
	var unit_vals: Dictionary = mp_cfg.unit_value
	var rec_rates: Dictionary = mp_cfg.recover_rate
	var so_cfg: Dictionary = mp_cfg.get("settlement_output", {})

	var loc_places: Array = []
	var loc_pidx := PackedInt32Array()
	var loc_ridx := PackedInt32Array()
	var loc_land_d := PackedFloat64Array()
	var loc_s_top := PackedFloat64Array()
	var loc_wsum := PackedFloat64Array()
	var loc_ore_gi := PackedInt32Array()
	var loc_split_total := PackedInt64Array()
	var loc_split_offsets := PackedInt32Array()
	var loc_split_weights := PackedInt64Array()
	var loc_split_gi := PackedInt32Array()
	var loc_split_ranks := PackedInt32Array()

	var hs_places: Array = []
	var hs_pidx := PackedInt32Array()
	var hs_ridx := PackedInt32Array()
	var hs_base_output := PackedFloat64Array()
	var hs_reserve_max := PackedFloat64Array()
	var hs_settle_w := PackedFloat64Array()
	var hs_split_total := PackedInt64Array()
	var hs_split_offsets := PackedInt32Array()
	var hs_split_weights := PackedInt64Array()
	var hs_split_gi := PackedInt32Array()
	var hs_split_ranks := PackedInt32Array()

	var site_places: Array = []
	var site_pidx := PackedInt32Array()
	var site_ridx := PackedInt32Array()
	var site_tidx := PackedInt32Array()
	var site_base_output := PackedFloat64Array()
	var site_reserve_max := PackedFloat64Array()
	var site_settle_w := PackedFloat64Array()
	var site_unit_val := PackedFloat64Array()
	var site_rec_rate := PackedFloat64Array()
	var site_sk_code := PackedInt32Array()
	var site_sres_gi := PackedInt32Array()
	var site_sres_idx := PackedInt32Array()
	var site_split_group := PackedInt32Array()
	var res_names := PackedStringArray()
	var res_to_idx: Dictionary = {}
	var terr_names := PackedStringArray()
	var terr_to_idx: Dictionary = {}

	for p in db.all("places"):
		var hl: bool = p.has("local")
		var hh: bool = p.has("herb_site")
		var hs: bool = p.has("site")
		if not (hl or hh or hs):
			continue
		var pv_r: Dictionary = Provinces.of_place(gd, db, p) if n_provs > 0 else {}
		var pidx_p: int = int(vid_to_pidx.get(str(pv_r.id), -1)) if not pv_r.is_empty() else -1
		var ridx_p: int = int(rid_to_ridx.get(str(p.get("region_id", "")), -1))
		var land_d: float = LandQi.effective_base_density(p, true)
		if hl:
			var loc_i: Dictionary = p.local
			loc_places.append(p)
			loc_pidx.append(pidx_p)
			loc_ridx.append(ridx_p)
			loc_land_d.append(land_d)
			loc_s_top.append(float(loc_i.get("s_top", 0.0)))
			loc_ore_gi.append(int(good_gi.get(str(loc_i.ore), -1)))
			loc_wsum.append(
				WorldSimBackend._pack_herb_split(
					loc_i.get("herbs", []), rw_map, 0, good_gi,
					loc_split_offsets, loc_split_weights, loc_split_gi, loc_split_ranks, loc_split_total
				)
			)
		if hh:
			var hsite: Dictionary = p.herb_site
			var hw: float = float(hsite.get("settle_w", -1.0))
			if hw < 0.0:
				hw = MapProduction.settle_weight(gd, db, p)
			hs_places.append(p)
			hs_pidx.append(pidx_p)
			hs_ridx.append(ridx_p)
			hs_base_output.append(float(hsite.base_output))
			hs_reserve_max.append(float(hsite.reserve_max))
			hs_settle_w.append(hw)
			WorldSimBackend._pack_herb_split(
				p.get("herb_grounds", []), rw_map, 1 if (str(p.get("kind", "")) in rare_kinds) else 0, good_gi,
				hs_split_offsets, hs_split_weights, hs_split_gi, hs_split_ranks, hs_split_total
			)
		if hs:
			var s_rec: Dictionary = p.site
			var sw: float = float(s_rec.get("settle_w", -1.0))
			if sw < 0.0:
				sw = MapProduction.settle_weight(gd, db, p)
			var sk_i: String = str(s_rec.kind)
			var sr_i: String = str(s_rec.resource)
			var sk_code: int = (
				0 if sk_i == "linh_thach" else (
					1 if sk_i == "ore" else (
						2 if sk_i == "beast" else (3 if sk_i == "special" else (4 if sk_i == "herb" else 5))
					)
				)
			)
			var sres_i: int = int(res_to_idx.get(sr_i, -1))
			if sres_i < 0:
				sres_i = res_names.size()
				res_to_idx[sr_i] = sres_i
				res_names.append(sr_i)
			var t_str: String = str(p.get("territory", ""))
			var tidx_p: int = -1
			if t_str != "":
				tidx_p = int(terr_to_idx.get(t_str, -1))
				if tidx_p < 0:
					tidx_p = terr_names.size()
					terr_to_idx[t_str] = tidx_p
					terr_names.append(t_str)
			var sg_i: int = (
				beast_sg_idx if (sk_code == 2 and beast_sg_idx >= 0) else (
					int(res_to_sg[sr_i]) if (sk_code != 0 and res_to_sg.has(sr_i)) else -1
				)
			)
			site_places.append(p)
			site_pidx.append(pidx_p)
			site_ridx.append(ridx_p)
			site_tidx.append(tidx_p)
			site_base_output.append(float(s_rec.base_output))
			site_reserve_max.append(float(s_rec.reserve_max))
			site_settle_w.append(sw)
			site_unit_val.append(float(unit_vals.get(sr_i, 1)))
			site_rec_rate.append(float(rec_rates.get(sk_i, 0.01)))
			site_sk_code.append(sk_code)
			site_sres_gi.append(int(good_gi.get(sr_i, -1)))
			site_sres_idx.append(sres_i)
			site_split_group.append(sg_i)
	loc_split_offsets.append(loc_split_weights.size())
	hs_split_offsets.append(hs_split_weights.size())

	var a_cfg: Dictionary = pv_cfg.get("access", {})
	var inv_slot_pop_step: float = 1.0 / maxf(float(pv_cfg.get("slot_pop_step", 8.0)), 1e-9)
	var start_access_min: float = float(a_cfg.get("start_access_min", 0.5))
	var strained_access: float = float(pv_cfg.get("events", {}).get("strained_access", 0.7))
	var h_s_val: float = float(so_cfg.get("h_s", 0.0))
	var o_s_val: float = float(so_cfg.get("o_s", 0.0))
	var d_el: float = float(mp_cfg.demand_elasticity)
	var d_min: float = float(mp_cfg.demand_min)
	var d_max: float = float(mp_cfg.demand_max)
	var r_floor: float = float(mp_cfg.reserve_floor)
	var sustain_f: float = float(mp_cfg.sustain_frac)
	var scar_max: float = float(mp_cfg.scar_max)
	var spoils_mult: float = float(mp_cfg.get("spoils_mult", 0.5))
	var ow_worked: float = float(mp_cfg.owner_w.worked)
	var ow_rested: float = float(mp_cfg.owner_w.rested)
	var ow_wild: float = float(mp_cfg.owner_w.wild)
	var herb_rec_rate: float = float(mp_cfg.recover_rate.herb)

	var desc := {
		"n_provs": n_provs, "n_settled": n_settled, "n_wild": n_wild,
		"n_regs": n_regs, "n_terrs": terr_names.size(), "n_goods": n_goods,
		"n_cls": n_cls, "n_res": res_names.size(),
		"gi_to_ci": gi_to_ci, "cls_kind": cls_kind, "prov_is_settled": all_is_set,
		"seed_s": seed_s, "prov_ids": all_vid,
		"set_pidx": p_bundle.set_pidx, "set_ridx": p_bundle.set_ridx,
		"set_base_slots": p_bundle.set_base, "set_land_infra": p_bundle.set_land,
		"wild_pidx": p_bundle.wild_pidx, "wild_ridx": p_bundle.wild_ridx, "wild_base_slots": p_bundle.wild_base,
		"wd_wpidx": wd_wpidx, "wd_offsets": wd_offsets, "wd_sidx": wd_sidx, "wd_share": wd_share,
		"inv_slot_pop_step": inv_slot_pop_step, "start_access_min": start_access_min, "strained_access": strained_access,
		"h_s_val": h_s_val, "o_s_val": o_s_val, "d_el": d_el, "d_min": d_min, "d_max": d_max,
		"r_floor": r_floor, "sustain_f": sustain_f, "scar_max": scar_max, "spoils_mult": spoils_mult,
		"ow_worked": ow_worked, "ow_rested": ow_rested, "ow_wild": ow_wild, "herb_rec_rate": herb_rec_rate,
		"loc_pidx": loc_pidx, "loc_ridx": loc_ridx, "loc_land_d": loc_land_d, "loc_s_top": loc_s_top,
		"loc_wsum": loc_wsum, "loc_ore_gi": loc_ore_gi, "loc_split_total": loc_split_total,
		"loc_split_offsets": loc_split_offsets, "loc_split_weights": loc_split_weights,
		"loc_split_gi": loc_split_gi, "loc_split_ranks": loc_split_ranks,
		"hs_pidx": hs_pidx, "hs_ridx": hs_ridx, "hs_base_output": hs_base_output,
		"hs_reserve_max": hs_reserve_max, "hs_settle_w": hs_settle_w, "hs_split_total": hs_split_total,
		"hs_split_offsets": hs_split_offsets, "hs_split_weights": hs_split_weights,
		"hs_split_gi": hs_split_gi, "hs_split_ranks": hs_split_ranks,
		"ss_total": ss_total, "ss_offsets": ss_offsets, "ss_weights": ss_weights, "ss_gi": ss_gi, "ss_ranks": ss_ranks,
		"site_pidx": site_pidx, "site_ridx": site_ridx, "site_tidx": site_tidx,
		"site_base_output": site_base_output, "site_reserve_max": site_reserve_max,
		"site_settle_w": site_settle_w, "site_unit_val": site_unit_val, "site_rec_rate": site_rec_rate,
		"site_sk_code": site_sk_code, "site_sres_gi": site_sres_gi, "site_sres_idx": site_sres_idx,
		"site_split_group": site_split_group,
	}
	if not bool(geo.call(&"bake", desc)):
		push_error("export_world_snap: NativeWorldGeo.bake failed: %s" % str(geo.call(&"get_error")))
		return PackedByteArray()

	var prov_hash_prefix := PackedInt32Array()
	prov_hash_prefix.resize(n_provs)
	for i in n_provs:
		var h32: int = RngUtils.stable_hash("%s|%s|" % [seed_s, all_vid[i]])
		# Store unsigned 32-bit bits in PackedInt32Array (reinterpreted as uint32_t in C++)
		prov_hash_prefix[i] = h32 - 4294967296 if h32 >= 2147483648 else h32
	var prov_ids_tbl: Dictionary = _pack_string_table(all_vid)

	# Season-0 events inputs & golden
	var evc: Dictionary = _ProvincesEvents._ev_cfg_bundle(gd)
	var n_ev: int = int(evc.n_ev_all)
	var ev_utf8: PackedByteArray = evc.ev_names_utf8
	var ev_off: PackedInt32Array = evc.ev_offsets
	var ev_chances: PackedFloat64Array = evc.ev_all_chances
	var ev_wild_mask: PackedByteArray = evc.ev_wild_mask
	var active_mod_flags := PackedByteArray()
	active_mod_flags.resize(n_provs)
	active_mod_flags.fill(0)
	var ev_hits: PackedInt32Array = WorldSimBackend.roll_province_events(
		geo, abs_s, active_mod_flags, ev_utf8, ev_off, ev_chances, ev_wild_mask
	)
	golden["geo_events_hash"] = _fnv64_vec_i32(FNV64_OFFSET, ev_hits)
	golden["n_ev_hits"] = ev_hits.size() >> 1

	# Season-0 MapProduction inputs & golden
	var reg_pi_herb := PackedFloat64Array()
	var reg_pi_ore := PackedFloat64Array()
	var reg_pi_beast := PackedFloat64Array()
	var reg_pi_spec := PackedFloat64Array()
	reg_pi_herb.resize(n_regs)
	reg_pi_ore.resize(n_regs)
	reg_pi_beast.resize(n_regs)
	reg_pi_spec.resize(n_regs)
	for ri in n_regs:
		var rpi_v: Variant = (reg_recs[ri] as Dictionary).get("price_index")
		var rpi: Dictionary = rpi_v as Dictionary if rpi_v is Dictionary else {}
		reg_pi_herb[ri] = float(rpi.get("herb", 1.0))
		reg_pi_ore[ri] = float(rpi.get("ore", 1.0))
		reg_pi_beast[ri] = float(rpi.get("beast", 1.0))
		reg_pi_spec[ri] = float(rpi.get("special", 1.0))

	var loc_pop := PackedFloat64Array()
	loc_pop.resize(loc_places.size())
	for i in loc_places.size():
		loc_pop[i] = float(((loc_places[i] as Dictionary).local as Dictionary).get("pop", 0.0))

	var hs_dicts: Array = []
	for p in hs_places:
		hs_dicts.append((p as Dictionary).herb_site)
	var site_dicts: Array = []
	for p in site_places:
		site_dicts.append((p as Dictionary).site)

	var hs_reserve := PackedFloat64Array()
	var hs_holder := PackedByteArray()
	var hs_scar := PackedFloat64Array()
	var hs_works := PackedFloat64Array()
	var hs_spoils := PackedInt32Array()
	MapProduction._pack_site_arrays(hs_places, hs_dicts, hs_reserve, hs_holder, hs_scar, hs_works, hs_spoils)

	var site_reserve := PackedFloat64Array()
	var site_holder := PackedByteArray()
	var site_scar := PackedFloat64Array()
	var site_works := PackedFloat64Array()
	var site_spoils := PackedInt32Array()
	MapProduction._pack_site_arrays(site_places, site_dicts, site_reserve, site_holder, site_scar, site_works, site_spoils)

	var mp_res: Dictionary = WorldSimBackend.step_map_production(geo, {
		"advance": true,
		"reg_pi_herb": reg_pi_herb, "reg_pi_ore": reg_pi_ore, "reg_pi_beast": reg_pi_beast, "reg_pi_spec": reg_pi_spec,
		"loc_pop": loc_pop,
		"hs_reserve": hs_reserve, "hs_holder_state": hs_holder, "hs_scar": hs_scar, "hs_works_prod": hs_works, "hs_spoils": hs_spoils,
		"site_reserve": site_reserve, "site_holder_state": site_holder, "site_scar": site_scar, "site_works_prod": site_works, "site_spoils": site_spoils,
	})
	var hp: int = FNV64_OFFSET
	hp = _fnv64_vec_f64(hp, mp_res.local_last_ore)
	hp = _fnv64_vec_f64(hp, mp_res.local_last_herb)
	hp = _fnv64_vec_f64(hp, mp_res.herb_last_output)
	hp = _fnv64_vec_f64(hp, mp_res.herb_reserve)
	hp = _fnv64_vec_f64(hp, mp_res.site_last_output)
	hp = _fnv64_vec_f64(hp, mp_res.site_reserve)
	hp = _fnv64_vec_i32(hp, mp_res.site_spoils)
	hp = _fnv64_vec_f64(hp, mp_res.own_flat)
	golden["geo_prod_hash"] = hp

	# Season-0 Provinces inputs & golden
	var prov_mod_prod_mult := PackedFloat64Array()
	prov_mod_prod_mult.resize(n_provs * 4)
	prov_mod_prod_mult.fill(1.0)
	var prov_mod_has := PackedByteArray()
	prov_mod_has.resize(n_provs)
	prov_mod_has.fill(0)
	var prov_mod_struck := PackedByteArray()
	prov_mod_struck.resize(n_provs)
	prov_mod_struck.fill(0)
	var set_mod_infra_mult := PackedFloat64Array()
	set_mod_infra_mult.resize(n_settled)
	set_mod_infra_mult.fill(1.0)
	var set_pop := PackedFloat64Array()
	set_pop.resize(n_settled)
	var set_inf_old := PackedFloat64Array()
	set_inf_old.resize(n_settled)
	for si in n_settled:
		var v: Dictionary = set_v[si]
		set_pop[si] = float(v.population)
		set_inf_old[si] = float(v.get("infra_old", float((p_bundle.set_land as PackedFloat64Array)[si])))
	var reg_war := PackedByteArray()
	reg_war.resize(n_regs)
	reg_war.fill(0)
	var reg_dl_has := PackedByteArray()
	reg_dl_has.resize(n_regs)
	reg_dl_has.fill(0)
	var reg_dl_herb := PackedFloat64Array()
	reg_dl_herb.resize(n_regs)
	reg_dl_herb.fill(0.0)
	var reg_dl_ore := PackedFloat64Array()
	reg_dl_ore.resize(n_regs)
	reg_dl_ore.fill(0.0)
	var reg_dl_beast := PackedFloat64Array()
	reg_dl_beast.resize(n_regs)
	reg_dl_beast.fill(0.0)
	var reg_dl_spec := PackedFloat64Array()
	reg_dl_spec.resize(n_regs)
	reg_dl_spec.fill(0.0)
	var b_standing := PackedInt32Array()
	b_standing.resize(n_provs)
	var b_infra := PackedFloat64Array()
	b_infra.resize(n_provs)
	for pi in n_provs:
		var v: Dictionary = all_v[pi]
		var st_cnt: int = 0
		var inf_sum: float = 0.0
		for b_v in Array(v.get("buildings", [])):
			if b_v is Dictionary and str((b_v as Dictionary).get("state", "standing")) == "standing":
				st_cnt += 1
				var bdef: Dictionary = ProvinceBuildings.kind(gd, str((b_v as Dictionary).get("kind", "")))
				inf_sum += float(bdef.get("infra", 0.0)) * float(int((b_v as Dictionary).get("level", 1)))
		b_standing[pi] = st_cnt
		b_infra[pi] = inf_sum

	var pv_res: Dictionary = WorldSimBackend.step_provinces(geo, {
		"own_flat": mp_res.own_flat,
		"own_nz_offsets": mp_res.own_nz_offsets,
		"own_nz_gi": mp_res.own_nz_gi,
		"prov_mod_prod_mult": prov_mod_prod_mult,
		"prov_mod_has": prov_mod_has,
		"prov_mod_struck": prov_mod_struck,
		"set_mod_infra_mult": set_mod_infra_mult,
		"reg_war": reg_war, "reg_dl_has": reg_dl_has,
		"reg_dl_herb": reg_dl_herb, "reg_dl_ore": reg_dl_ore, "reg_dl_beast": reg_dl_beast, "reg_dl_spec": reg_dl_spec,
		"set_pop": set_pop, "set_inf_old": set_inf_old,
		"b_standing": b_standing, "b_infra": b_infra,
	})
	var hv: int = FNV64_OFFSET
	hv = _fnv64_vec_f64(hv, pv_res.cls_flat)
	hv = _fnv64_vec_f64(hv, pv_res.prod_flat)
	hv = _fnv64_vec_u8(hv, pv_res.prod_used)
	hv = _fnv64_vec_f64(hv, pv_res.set_access)
	hv = _fnv64_vec_f64(hv, pv_res.set_infra)
	golden["geo_prov_hash"] = hv

	# Serialize SEC_GEO_TOPO
	var spb := _new_spb()
	spb.put_32(n_provs)
	spb.put_32(n_settled)
	spb.put_32(n_wild)
	spb.put_32(n_regs)
	spb.put_32(terr_names.size())
	spb.put_32(n_goods)
	spb.put_32(n_cls)
	spb.put_32(res_names.size())
	spb.put_32(wd_rows.size())
	spb.put_32(loc_places.size())
	spb.put_32(hs_places.size())
	spb.put_32(ss_total.size())
	spb.put_32(site_places.size())
	spb.put_32(n_ev)
	spb.put_64(abs_s)

	spb.put_double(inv_slot_pop_step)
	spb.put_double(start_access_min)
	spb.put_double(strained_access)
	spb.put_double(h_s_val)
	spb.put_double(o_s_val)
	spb.put_double(d_el)
	spb.put_double(d_min)
	spb.put_double(d_max)
	spb.put_double(r_floor)
	spb.put_double(sustain_f)
	spb.put_double(scar_max)
	spb.put_double(spoils_mult)
	spb.put_double(ow_worked)
	spb.put_double(ow_rested)
	spb.put_double(ow_wild)
	spb.put_double(herb_rec_rate)

	_put_vec_i32(spb, gi_to_ci)
	_put_vec_i32(spb, cls_kind)
	_put_vec_i32(spb, prov_hash_prefix)
	_put_vec_u8(spb, all_is_set)
	_put_vec_u8(spb, prov_ids_tbl.bytes)
	_put_vec_i32(spb, prov_ids_tbl.offs)
	_put_vec_i32(spb, p_bundle.set_pidx)
	_put_vec_i32(spb, p_bundle.set_ridx)
	_put_vec_i32(spb, p_bundle.set_base)
	_put_vec_f64(spb, p_bundle.set_land)
	_put_vec_i32(spb, p_bundle.wild_pidx)
	_put_vec_i32(spb, p_bundle.wild_ridx)
	_put_vec_i32(spb, p_bundle.wild_base)
	_put_vec_i32(spb, wd_wpidx)
	_put_vec_i32(spb, wd_offsets)
	_put_vec_i32(spb, wd_sidx)
	_put_vec_f64(spb, wd_share)
	_put_vec_i32(spb, loc_pidx)
	_put_vec_i32(spb, loc_ridx)
	_put_vec_i32(spb, loc_ore_gi)
	_put_vec_f64(spb, loc_land_d)
	_put_vec_f64(spb, loc_s_top)
	_put_vec_f64(spb, loc_wsum)
	_put_vec_i64(spb, loc_split_total)
	_put_vec_i32(spb, loc_split_offsets)
	_put_vec_i64(spb, loc_split_weights)
	_put_vec_i32(spb, loc_split_gi)
	_put_vec_i32(spb, loc_split_ranks)
	_put_vec_i32(spb, hs_pidx)
	_put_vec_i32(spb, hs_ridx)
	_put_vec_f64(spb, hs_base_output)
	_put_vec_f64(spb, hs_reserve_max)
	_put_vec_f64(spb, hs_settle_w)
	_put_vec_i64(spb, hs_split_total)
	_put_vec_i32(spb, hs_split_offsets)
	_put_vec_i64(spb, hs_split_weights)
	_put_vec_i32(spb, hs_split_gi)
	_put_vec_i32(spb, hs_split_ranks)
	_put_vec_i64(spb, ss_total)
	_put_vec_i32(spb, ss_offsets)
	_put_vec_i64(spb, ss_weights)
	_put_vec_i32(spb, ss_gi)
	_put_vec_i32(spb, ss_ranks)
	_put_vec_i32(spb, site_pidx)
	_put_vec_i32(spb, site_ridx)
	_put_vec_i32(spb, site_tidx)
	_put_vec_f64(spb, site_base_output)
	_put_vec_f64(spb, site_reserve_max)
	_put_vec_f64(spb, site_settle_w)
	_put_vec_f64(spb, site_unit_val)
	_put_vec_f64(spb, site_rec_rate)
	_put_vec_i32(spb, site_sk_code)
	_put_vec_i32(spb, site_sres_gi)
	_put_vec_i32(spb, site_sres_idx)
	_put_vec_i32(spb, site_split_group)
	_put_vec_u8(spb, ev_utf8)
	_put_vec_i32(spb, ev_off)
	_put_vec_f64(spb, ev_chances)
	_put_vec_u8(spb, ev_wild_mask)
	_put_vec_u8(spb, active_mod_flags)
	_put_vec_f64(spb, reg_pi_herb)
	_put_vec_f64(spb, reg_pi_ore)
	_put_vec_f64(spb, reg_pi_beast)
	_put_vec_f64(spb, reg_pi_spec)
	_put_vec_f64(spb, loc_pop)
	_put_vec_f64(spb, hs_reserve)
	_put_vec_u8(spb, hs_holder)
	_put_vec_f64(spb, hs_scar)
	_put_vec_f64(spb, hs_works)
	_put_vec_i32(spb, hs_spoils)
	_put_vec_f64(spb, site_reserve)
	_put_vec_u8(spb, site_holder)
	_put_vec_f64(spb, site_scar)
	_put_vec_f64(spb, site_works)
	_put_vec_i32(spb, site_spoils)
	_put_vec_f64(spb, prov_mod_prod_mult)
	_put_vec_u8(spb, prov_mod_has)
	_put_vec_u8(spb, prov_mod_struck)
	_put_vec_f64(spb, set_mod_infra_mult)
	_put_vec_f64(spb, set_inf_old)
	_put_vec_f64(spb, set_pop)
	_put_vec_u8(spb, reg_war)
	_put_vec_u8(spb, reg_dl_has)
	_put_vec_f64(spb, reg_dl_herb)
	_put_vec_f64(spb, reg_dl_ore)
	_put_vec_f64(spb, reg_dl_beast)
	_put_vec_f64(spb, reg_dl_spec)
	_put_vec_i32(spb, b_standing)
	_put_vec_f64(spb, b_infra)
	return spb.data_array


# --- Section 0x02: ECON --------------------------------------------------------------------------

func _export_econ(gd: GameData, db: WorldDB, golden: Dictionary) -> Dictionary:
	var cfg: Dictionary = gd.file("economy")
	var cls_cfg: Dictionary = cfg.classes
	var emeta: Dictionary = WorldEconomy._native_econ_meta(gd)
	var kind_list: PackedStringArray = emeta.kind_list
	var cls_list: PackedStringArray = emeta.cls_list
	var cls_kind: PackedInt32Array = emeta.cls_kind
	var good_list: PackedStringArray = emeta.good_list
	var good_to_gi: Dictionary = emeta.good_to_gi
	var good_cls: PackedInt32Array = emeta.good_cls
	var good_uval: PackedFloat64Array = emeta.good_uval
	var craft_meta: Dictionary = emeta.craft_meta

	var markets: Array = []
	for rec in db.all(WorldEconomy.TABLE):
		if rec.has("classes") and rec.has("regions"):
			markets.append(rec)
	markets.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var n_markets: int = markets.size()
	var n_cls: int = cls_list.size()
	var n_kinds: int = kind_list.size()
	var n_goods: int = good_list.size()

	var reg_ids: Array = []
	var reg_market_map := {}
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		for rid in (m.regions as Dictionary).keys():
			reg_ids.append(str(rid))
			reg_market_map[str(rid)] = mi
	reg_ids.sort()
	var n_regions: int = reg_ids.size()

	var k_dk: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.dk)
	var k_s_cap: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.s_cap)
	var k_bmix: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.bmix, true)
	var k_p_max: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.p_max)
	var k_p_maxeff: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.p_maxeff)
	var k_p_min: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.p_min)
	var k_c_ref: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.c_ref)
	var k_eps: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.eps)
	var k_delta: PackedFloat64Array = WorldEconomy._pack_kind_cfg(kind_list, cls_cfg.delta)

	var mc_sz: int = n_markets * n_cls
	var mg_sz: int = n_markets * n_goods
	var mc_p := PackedFloat64Array()
	var mc_cover := PackedFloat64Array()
	var mc_stock_sh := PackedFloat64Array()
	var mc_d_min := PackedFloat64Array()
	var mc_bs := PackedFloat64Array()
	var mc_d_scale := PackedFloat64Array()
	var mc_s_pre := PackedFloat64Array()
	var mc_s_sh := PackedFloat64Array()
	var mc_d := PackedFloat64Array()
	var mc_craft_in := PackedFloat64Array()
	var mc_imp := PackedFloat64Array()
	var mc_exp := PackedFloat64Array()
	var mc_x_tot := PackedFloat64Array()
	for a in [mc_p, mc_cover, mc_stock_sh, mc_d_min, mc_bs, mc_d_scale, mc_s_pre, mc_s_sh, mc_d, mc_craft_in, mc_imp, mc_exp, mc_x_tot]:
		a.resize(mc_sz)

	var mg_pool := PackedFloat64Array()
	var mg_own := PackedFloat64Array()
	var mg_imp_g := PackedFloat64Array()
	mg_pool.resize(mg_sz)
	mg_own.resize(mg_sz)
	mg_imp_g.resize(mg_sz)
	mg_pool.fill(0.0)
	mg_own.fill(0.0)
	mg_imp_g.fill(0.0)

	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var m_cls: Dictionary = m.classes
		var mc_base: int = mi * n_cls
		var mg_base: int = mi * n_goods
		for ci in n_cls:
			var cid: String = cls_list[ci]
			var c: Dictionary = m_cls[cid]
			var idx: int = mc_base + ci
			var s_v: float = maxf(float(c.get("s", 100.0)), float(c.d_min))
			var d_v: float = maxf(float(c.get("d", 100.0)), float(c.d_min))
			var st_v: float = float(c.stock_sh)
			mc_p[idx] = float(c.p)
			mc_cover[idx] = float(c.cover)
			mc_stock_sh[idx] = st_v
			mc_d_min[idx] = float(c.d_min)
			mc_bs[idx] = float(c.bs)
			mc_d_scale[idx] = float(c.d_scale)
			mc_s_pre[idx] = s_v
			mc_s_sh[idx] = s_v
			mc_d[idx] = d_v
			mc_craft_in[idx] = d_v * 0.12
			mc_imp[idx] = float(c.get("imp", 0.0))
			mc_exp[idx] = float(c.get("exp", 0.0))
			mc_x_tot[idx] = st_v + s_v
			var pool_d: Dictionary = c.get("pool", {})
			for g in pool_d:
				var gi_v: Variant = good_to_gi.get(g)
				if gi_v != null and good_cls[int(gi_v)] == ci:
					var pv: float = float(pool_d[g])
					mg_pool[mg_base + int(gi_v)] = pv
					mg_own[mg_base + int(gi_v)] = pv * 0.25

	var reg_market := PackedInt32Array()
	var reg_acc := PackedFloat64Array()
	var reg_val_rc := PackedFloat64Array()
	var reg_need_rk := PackedFloat64Array()
	var reg_has_trades := PackedByteArray()
	reg_market.resize(n_regions)
	reg_acc.resize(n_regions)
	reg_val_rc.resize(n_regions * n_cls)
	reg_need_rk.resize(n_regions * n_kinds)
	reg_has_trades.resize(n_regions)
	reg_has_trades.fill(0)
	for ri in n_regions:
		var rid: String = reg_ids[ri]
		var mi: int = int(reg_market_map[rid])
		var r_rec: Dictionary = db.get_record("regions", rid)
		var pop_r: float = maxf(10.0, float(r_rec.get("population", 100)))
		reg_market[ri] = mi
		reg_acc[ri] = 0.85
		for ci in n_cls:
			reg_val_rc[ri * n_cls + ci] = maxf(10.0, mc_s_pre[mi * n_cls + ci] / 4.0)
		for ki in n_kinds:
			reg_need_rk[ri * n_kinds + ki] = pop_r * 1.5

	# Crafted classes (real CraftEconomy metadata & starting market crafted tables)
	var cc_list: Array = craft_meta.get("cc_list", [])
	var n_cc: int = int(craft_meta.get("n_craft_classes", 0))
	var ck_names: PackedStringArray = craft_meta.get("ck_names", PackedStringArray())
	var n_ck: int = ck_names.size()
	var n_groups: int = int(craft_meta.get("n_groups", 0))
	var basket_arr: Array = cfg.demand.basket
	var tp_arr: Array = cfg.crafted.tp_by_realm
	var n_realms: int = basket_arr.size()
	var basket_p := PackedFloat64Array()
	basket_p.resize(n_realms)
	var tp_p := PackedInt32Array()
	tp_p.resize(n_realms)
	for rl in n_realms:
		basket_p[rl] = float(basket_arr[rl])
		tp_p[rl] = int(tp_arr[rl])

	var prev_wsh := PackedFloat64Array()
	var prev_wsh_pres := PackedByteArray()
	var prev_wsh_ne := PackedByteArray()
	prev_wsh.resize(n_goods)
	prev_wsh_pres.resize(n_goods)
	prev_wsh_ne.resize(n_cls)
	prev_wsh.fill(0.0)
	prev_wsh_pres.fill(0)
	prev_wsh_ne.fill(0)
	var prev_wsh_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_world_shares")
	for ci in n_cls:
		var wsh_rc: Variant = prev_wsh_rec.get(cls_list[ci])
		if wsh_rc is Dictionary and not (wsh_rc as Dictionary).is_empty():
			prev_wsh_ne[ci] = 1
			for g in wsh_rc as Dictionary:
				var gi_v: Variant = good_to_gi.get(g)
				if gi_v != null and good_cls[int(gi_v)] == ci:
					prev_wsh[int(gi_v)] = float((wsh_rc as Dictionary)[g])
					prev_wsh_pres[int(gi_v)] = 1

	var m_has_crafted := PackedByteArray()
	m_has_crafted.resize(n_markets)
	var m_heads := PackedInt32Array()
	var m_fill := PackedFloat64Array()
	var m_mil_spend := PackedFloat64Array()
	m_heads.resize(n_markets * n_realms)
	m_fill.resize(n_markets * n_realms)
	m_mil_spend.resize(n_markets)
	var mcc_sz: int = n_markets * n_cc
	var mcc_p := PackedFloat64Array()
	var mcc_cover := PackedFloat64Array()
	var mcc_stock := PackedFloat64Array()
	var mcc_d_min := PackedFloat64Array()
	var mcc_out := PackedFloat64Array()
	var mcc_plan := PackedFloat64Array()
	var mcc_plan_ref := PackedFloat64Array()
	var mcc_fill_now := PackedFloat64Array()
	for a in [mcc_p, mcc_cover, mcc_stock, mcc_d_min, mcc_out, mcc_plan, mcc_plan_ref, mcc_fill_now]:
		a.resize(mcc_sz)
		a.fill(0.0)

	# Count real living heads per market x realm
	var reg_to_mi := reg_market_map
	for p in db.living_raw():
		if bool(p.get("is_beast", false)):
			continue
		var pl: Dictionary = db.get_record("places", str(p.get("location_id", "")))
		var rid_p: String = str(pl.get("region_id", ""))
		if reg_to_mi.has(rid_p):
			var mi_p: int = int(reg_to_mi[rid_p])
			var rl_p: int = clampi(int(p.get("realm_index", 0)), 0, n_realms - 1)
			m_heads[mi_p * n_realms + rl_p] += 1

	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var mf: Array = m.get("fill", [])
		for rl in n_realms:
			m_fill[mi * n_realms + rl] = float(mf[rl]) if rl < mf.size() else 1.0
		m_mil_spend[mi] = 500.0
		var has_cr: bool = m.has("crafted") and m.crafted is Dictionary and not (m.crafted as Dictionary).is_empty() and n_cc > 0
		m_has_crafted[mi] = 1 if has_cr else 0
		if has_cr:
			var m_cr: Dictionary = m.crafted
			for cci in n_cc:
				var ccid: String = str(cc_list[cci])
				if m_cr.has(ccid):
					var cc: Dictionary = m_cr[ccid]
					var idx: int = mi * n_cc + cci
					mcc_p[idx] = float(cc.p)
					mcc_cover[idx] = float(cc.cover)
					mcc_stock[idx] = float(cc.stock)
					mcc_d_min[idx] = float(cc.d_min)
					mcc_out[idx] = float(cc.get("out", float(cc.plan)))
					mcc_plan[idx] = float(cc.plan)
					mcc_plan_ref[idx] = float(cc.plan_ref)
					mcc_fill_now[idx] = float(cc.get("fill_now", 1.0))

	var ck_p_max: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.p_max)
	var ck_p_maxeff: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.p_maxeff)
	var ck_p_min: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.p_min)
	var ck_c_ref: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.c_ref)
	var ck_eps: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.eps)
	var ck_delta: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.delta)
	var ck_dk: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.dk)
	var ck_s_cap: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cls_cfg.s_cap)
	var ck_mil_mix: PackedFloat64Array = WorldEconomy._pack_kind_cfg(ck_names, cfg.demand.mix.military, true)

	var econ_params := {
		"n_markets": n_markets, "n_regions": n_regions, "n_classes": n_cls, "n_kinds": n_kinds, "n_goods": n_goods,
		"cls_kind": cls_kind, "good_cls": good_cls, "good_uval": good_uval, "reg_market": reg_market,
		"k_dk": k_dk, "k_s_cap": k_s_cap, "k_bmix": k_bmix, "k_p_max": k_p_max, "k_p_maxeff": k_p_maxeff,
		"k_p_min": k_p_min, "k_c_ref": k_c_ref, "k_eps": k_eps, "k_delta": k_delta,
		"c_short": float(cfg.price.c_short), "p_alpha": float(cfg.price.alpha),
		"dust": float(cfg.goods.dust), "pl_mem": float(cfg.local.pl_mem), "loc_band": float(cfg.local.loc_band),
		"mc_p_old": mc_p, "mc_cover_old": mc_cover, "mc_stock_sh_old": mc_stock_sh,
		"mc_d_min": mc_d_min, "mc_bs": mc_bs, "mc_d_scale": mc_d_scale,
		"mc_s_pre": mc_s_pre, "mc_s_sh": mc_s_sh, "mc_d": mc_d, "mc_craft_in": mc_craft_in,
		"mc_imp": mc_imp, "mc_exp": mc_exp, "mc_x_tot": mc_x_tot,
		"mg_pool_old": mg_pool, "mg_own": mg_own, "mg_imp_g": mg_imp_g,
		"reg_acc": reg_acc, "reg_val_rc": reg_val_rc, "reg_need_rk": reg_need_rk, "reg_has_trades": reg_has_trades,
		"n_craft_classes": n_cc, "n_craft_kinds": n_ck, "n_groups": n_groups, "n_realms": n_realms,
		"prev_world_shares": prev_wsh, "prev_wsh_present": prev_wsh_pres, "prev_wsh_cls_nonempty": prev_wsh_ne,
		"sc_sigma": float(cfg.goods.sigma), "sc_eta": float(cfg.goods.eta), "sc_wmin": float(cfg.goods.wsh_min),
		"grp_offsets": craft_meta.grp_offsets, "grp_gi": craft_meta.grp_gi, "grp_inv_n": craft_meta.grp_inv_n,
		"cc_kind": craft_meta.cc_kind, "cc_tier": craft_meta.cc_tier, "cc_realm": craft_meta.cc_realm,
		"cc_rec_offsets": craft_meta.cc_rec_offsets, "rec_is_named": craft_meta.rec_is_named,
		"rec_share": craft_meta.rec_share, "rec_grp_idx": craft_meta.rec_grp_idx,
		"rec_ing_offsets": craft_meta.rec_ing_offsets, "rec_ing_gi": craft_meta.rec_ing_gi, "rec_ing_a": craft_meta.rec_ing_a,
		"ck_p_max": ck_p_max, "ck_p_maxeff": ck_p_maxeff, "ck_p_min": ck_p_min, "ck_c_ref": ck_c_ref,
		"ck_eps": ck_eps, "ck_delta": ck_delta, "ck_dk": ck_dk, "ck_s_cap": ck_s_cap, "ck_mil_mix": ck_mil_mix,
		"basket": basket_p, "tp_by_realm": tp_p,
		"bmix_pill": float(cls_cfg.bmix.get("pill", 0.0)),
		"goods_frac": float(cfg.demand.goods_frac), "player_cap": float(cfg.shop.player_cap),
		"cr_kappa": float(cfg.crafted.kappa), "cr_lambda": float(cfg.crafted.lambda),
		"cr_clo": float(cfg.crafted.c_lo), "cr_phip": float(cfg.crafted.phi_p),
		"cr_alphap": float(cfg.crafted.alpha_p), "cr_deltap": float(cfg.crafted.delta_p),
		"cr_fill_tol": float(cfg.crafted.fill_tol), "cr_rho_ref": float(cfg.crafted.get("rho_ref", 0.0)),
		"m_heads": m_heads, "m_fill": m_fill, "m_mil_spend": m_mil_spend, "m_has_crafted": m_has_crafted,
		"mcc_p_old": mcc_p, "mcc_cover_old": mcc_cover, "mcc_stock_old": mcc_stock, "mcc_d_min": mcc_d_min,
		"mcc_out": mcc_out, "mcc_plan_old": mcc_plan, "mcc_plan_ref_old": mcc_plan_ref, "mcc_fill_now": mcc_fill_now,
	}
	var ec_res: Dictionary = WorldSimBackend.step_economy_markets(econ_params)
	if ec_res.is_empty():
		push_error("export_world_snap: step_economy_markets failed")
		return {}
	var he: int = FNV64_OFFSET
	he = _fnv64_vec_f64(he, ec_res.mc_p_new)
	he = _fnv64_vec_f64(he, ec_res.mc_cover_new)
	he = _fnv64_vec_f64(he, ec_res.mc_stock_sh_new)
	he = _fnv64_vec_f64(he, ec_res.mg_pool_new)
	he = _fnv64_vec_f64(he, ec_res.world_shares_new)
	he = _fnv64_vec_f64(he, ec_res.get("mcc_p_new", PackedFloat64Array()))
	he = _fnv64_vec_f64(he, ec_res.get("mcc_stock_new", PackedFloat64Array()))
	golden["econ_hash"] = he

	var spb := _new_spb()
	spb.put_32(n_markets)
	spb.put_32(n_regions)
	spb.put_32(n_cls)
	spb.put_32(n_kinds)
	spb.put_32(n_goods)
	spb.put_32(n_cc)
	spb.put_32(n_ck)
	spb.put_32(n_groups)
	spb.put_32(n_realms)

	for dv in [
		float(cfg.price.c_short), float(cfg.price.alpha), float(cfg.goods.dust),
		float(cfg.local.pl_mem), float(cfg.local.loc_band),
		float(cfg.goods.sigma), float(cfg.goods.eta), float(cfg.goods.wsh_min),
		float(cls_cfg.bmix.get("pill", 0.0)), float(cfg.demand.goods_frac), float(cfg.shop.player_cap),
		float(cfg.crafted.kappa), float(cfg.crafted.lambda), float(cfg.crafted.c_lo),
		float(cfg.crafted.phi_p), float(cfg.crafted.alpha_p), float(cfg.crafted.delta_p),
		float(cfg.crafted.fill_tol), float(cfg.crafted.get("rho_ref", 0.0)),
	]:
		spb.put_double(dv)

	_put_vec_i32(spb, cls_kind)
	_put_vec_i32(spb, good_cls)
	_put_vec_f64(spb, good_uval)
	_put_vec_i32(spb, reg_market)
	_put_vec_f64(spb, k_dk)
	_put_vec_f64(spb, k_s_cap)
	_put_vec_f64(spb, k_bmix)
	_put_vec_f64(spb, k_p_max)
	_put_vec_f64(spb, k_p_maxeff)
	_put_vec_f64(spb, k_p_min)
	_put_vec_f64(spb, k_c_ref)
	_put_vec_f64(spb, k_eps)
	_put_vec_f64(spb, k_delta)
	_put_vec_f64(spb, mc_p)
	_put_vec_f64(spb, mc_cover)
	_put_vec_f64(spb, mc_stock_sh)
	_put_vec_f64(spb, mc_d_min)
	_put_vec_f64(spb, mc_bs)
	_put_vec_f64(spb, mc_d_scale)
	_put_vec_f64(spb, mc_s_pre)
	_put_vec_f64(spb, mc_s_sh)
	_put_vec_f64(spb, mc_d)
	_put_vec_f64(spb, mc_craft_in)
	_put_vec_f64(spb, mc_imp)
	_put_vec_f64(spb, mc_exp)
	_put_vec_f64(spb, mc_x_tot)
	_put_vec_f64(spb, mg_pool)
	_put_vec_f64(spb, mg_own)
	_put_vec_f64(spb, mg_imp_g)
	_put_vec_f64(spb, PackedFloat64Array())  # mg_sold
	_put_vec_f64(spb, PackedFloat64Array())  # mg_bought
	_put_vec_f64(spb, reg_acc)
	_put_vec_f64(spb, reg_val_rc)
	_put_vec_f64(spb, reg_need_rk)
	_put_vec_f64(spb, PackedFloat64Array())  # reg_trade_buy
	_put_vec_f64(spb, PackedFloat64Array())  # reg_trade_sell
	_put_vec_u8(spb, reg_has_trades)
	_put_vec_f64(spb, prev_wsh)
	_put_vec_u8(spb, prev_wsh_pres)
	_put_vec_u8(spb, prev_wsh_ne)
	_put_vec_i32(spb, craft_meta.grp_offsets)
	_put_vec_i32(spb, craft_meta.grp_gi)
	_put_vec_f64(spb, craft_meta.grp_inv_n)
	_put_vec_i32(spb, craft_meta.cc_kind)
	_put_vec_i32(spb, craft_meta.cc_tier)
	_put_vec_i32(spb, craft_meta.cc_realm)
	_put_vec_i32(spb, craft_meta.cc_rec_offsets)
	_put_vec_u8(spb, craft_meta.rec_is_named)
	_put_vec_f64(spb, craft_meta.rec_share)
	_put_vec_i32(spb, craft_meta.rec_grp_idx)
	_put_vec_i32(spb, craft_meta.rec_ing_offsets)
	_put_vec_i32(spb, craft_meta.rec_ing_gi)
	_put_vec_f64(spb, craft_meta.rec_ing_a)
	_put_vec_f64(spb, ck_p_max)
	_put_vec_f64(spb, ck_p_maxeff)
	_put_vec_f64(spb, ck_p_min)
	_put_vec_f64(spb, ck_c_ref)
	_put_vec_f64(spb, ck_eps)
	_put_vec_f64(spb, ck_delta)
	_put_vec_f64(spb, ck_dk)
	_put_vec_f64(spb, ck_s_cap)
	_put_vec_f64(spb, ck_mil_mix)
	_put_vec_f64(spb, basket_p)
	_put_vec_i32(spb, tp_p)
	_put_vec_i32(spb, m_heads)
	_put_vec_f64(spb, m_fill)
	_put_vec_f64(spb, m_mil_spend)
	_put_vec_u8(spb, m_has_crafted)
	_put_vec_f64(spb, mcc_p)
	_put_vec_f64(spb, mcc_cover)
	_put_vec_f64(spb, mcc_stock)
	_put_vec_f64(spb, mcc_d_min)
	_put_vec_f64(spb, mcc_out)
	_put_vec_f64(spb, mcc_plan)
	_put_vec_f64(spb, mcc_plan_ref)
	_put_vec_f64(spb, mcc_fill_now)
	_put_vec_f64(spb, PackedFloat64Array())  # mcc_pl_buy
	_put_vec_f64(spb, PackedFloat64Array())  # mcc_pl_sell
	return {"bytes": spb.data_array}


# --- Section 0x03: PEOPLE ------------------------------------------------------------------------

func _export_people(gd: GameData, db: WorldDB, rng: RandomNumberGenerator, abs_s: int, golden: Dictionary) -> Dictionary:
	var tp_ctx: Dictionary = TalentPlace.season_ctx(gd, db, {})
	db.ensure_people_soa({"gd": gd})
	var place_q_arr: PackedFloat64Array = TalentPlace.place_q_packed(gd, db, tp_ctx.q_cache)
	var sect_seat_q_arr: PackedFloat64Array = TalentPlace.sect_seat_q_packed(db, place_q_arr)

	var tp_params := {
		"curve_lut": tp_ctx.curve_lut,
		"sect_seat_q": sect_seat_q_arr,
		"place_q": place_q_arr,
		"r_count": int(tp_ctx.r_count),
		"gamma": float(tp_ctx.gamma),
		"m_lo": float(tp_ctx.m_lo),
		"m_hi": float(tp_ctx.m_hi),
	}
	db.fill_talent_place_soa_params(tp_params)
	var tp_res: Dictionary = WorldSimBackend.recompute_talent_place(tp_params)
	if tp_res.is_empty():
		push_error("export_world_snap: recompute_talent_place failed")
		return {}
	var htp: int = FNV64_OFFSET
	htp = _fnv64_f64(htp, float(tp_res.mean_raw))
	htp = _fnv64_f64(htp, float(tp_res.mean_s))
	htp = _fnv64_i32(htp, int(tp_res.n))
	golden["people_tp_hash"] = htp

	var demo := _WorldTickerDemographics.new(gd, db, null)
	var s2 := _WorldTickerS2.new(gd, db, null, demo)
	s2.ensure_s2_luts()

	var living_slots: PackedInt32Array = db.living_slots_view().duplicate()
	var n_slots: int = db.slot_records_view().size()
	var n_living: int = living_slots.size()
	var sect_ids: PackedStringArray = _invert_id_map(db.s2_sid_to_idx_view())
	var reg_ids: PackedStringArray = _invert_id_map(db.s2_reg_to_idx_view())
	var n_sects: int = sect_ids.size()
	var n_regs: int = reg_ids.size()
	var n_places: int = place_q_arr.size()
	var n_realms: int = s2.realm_lifespans.size()

	var sect_med_bonus := PackedFloat64Array()
	sect_med_bonus.resize(n_sects)
	for si in n_sects:
		var ch: int = ProvinceBuildings.sect_hall(db, sect_ids[si], "meditation_chamber")
		sect_med_bonus[si] = s2.pe_med_step * float(ch) if ch > 0 else 0.0

	var sim_cfg: Dictionary = gd.world_gen().get("simulation", {})
	var cr_cfg: Dictionary = gd.cultivation_rules()
	var season_years: float = 1.0 / maxf(1.0, float(cr_cfg.get("seasons_per_year", 4)))
	var stage_chance: float = float(sim_cfg.get("stage_up_chance_per_season", 0.03))
	var sc_by_r_raw: Array = Array(sim_cfg.get("stage_up_chance_by_realm", []))
	var stage_chance_by_realm := PackedFloat64Array()
	stage_chance_by_realm.resize(sc_by_r_raw.size())
	for i in sc_by_r_raw.size():
		stage_chance_by_realm[i] = float(sc_by_r_raw[i])
	var waning_share: float = float(gd.file(NpcTraits.FILE).get("waning_share", 0.10)) if gd.registry.has_file(NpcTraits.FILE) else 0.10
	var fated_bt_p: float = float(sim_cfg.get("fated_bt_chance_per_season", 0.05))
	var fam_min_age: float = float(gd.file("families").get("min_age", 34.0)) if gd.registry.has_file("families") else 34.0
	var econ_mult_by_slot := PackedFloat64Array()
	econ_mult_by_slot.resize(n_slots)
	econ_mult_by_slot.fill(-1.0)

	var rng_state_in: int = rng.state
	var mean_raw: float = float(tp_res.mean_raw)
	var mean_s: float = float(tp_res.mean_s)
	var s2_params := {
		"living_slots": living_slots,
		"econ_mult_by_slot": econ_mult_by_slot,
		"curve_lut": tp_ctx.curve_lut,
		"sect_seat_q": sect_seat_q_arr,
		"place_q": place_q_arr,
		"sect_med_bonus": sect_med_bonus,
		"realm_lifespans": s2.realm_lifespans,
		"beast_lifespans": s2.beast_lifespans,
		"realm_max_stages": s2.realm_max_stages,
		"pe_gate_lo": s2.pe_gate_lo,
		"pe_gate_hi": s2.pe_gate_hi,
		"pe_gate_pow": s2.pe_gate_pow,
		"rng_state": rng_state_in,
		"n_realms": n_realms,
		"n_sects": n_sects,
		"n_regs": n_regs,
		"season_years": season_years,
		"abs_season": abs_s,
		"stage_chance": stage_chance,
		"stage_chance_by_realm": stage_chance_by_realm,
		"waning_share": waning_share,
		"fated_bt_p": fated_bt_p,
		"lifespan_frac": s2.lifespan_frac,
		"tp_gamma": float(tp_ctx.gamma),
		"tp_inv_mean_raw": (1.0 / mean_raw) if mean_raw > 0.0 else 1.0,
		"tp_inv_mean_s": (1.0 / mean_s) if mean_s > 0.0 else 1.0,
		"tp_m_lo": float(tp_ctx.m_lo),
		"tp_m_hi": float(tp_ctx.m_hi),
		"tp_use_formula": true,
		"fam_min_age": fam_min_age,
		"start_idx": 0,
		"has_traits_file": gd.registry.has_file(NpcTraits.FILE),
		"track_families": true,
	}
	db.fill_people_tick_soa_params(s2_params)

	var s2_res: Dictionary = WorldSimBackend.step_s2_people_batch(s2_params)
	if s2_res.is_empty():
		push_error("export_world_snap: step_s2_people_batch failed")
		return {}

	var out_rng: int = int(s2_res.out_rng_state)
	var resume_idx: int = int(s2_res.resume_idx)
	var hs2: int = FNV64_OFFSET
	hs2 = _fnv64_vec_f64(hs2, s2_res.age)
	hs2 = _fnv64_vec_u8(hs2, s2_res.flags)
	hs2 = _fnv64_vec_i32(hs2, s2_res.realm)
	hs2 = _fnv64_vec_i32(hs2, s2_res.stage)
	hs2 = _fnv64_vec_i32(hs2, s2_res.stage_up_slots)
	hs2 = _fnv64_vec_i32(hs2, s2_res.breakthrough_slots)
	hs2 = _fnv64_vec_i32(hs2, s2_res.death_slots)
	hs2 = _fnv64_i64(hs2, out_rng)
	hs2 = _fnv64_i32(hs2, resume_idx)
	golden["people_s2_hash"] = hs2
	golden["people_rng_out"] = out_rng
	golden["n_stage_ups"] = (s2_res.stage_up_slots as PackedInt32Array).size()
	golden["n_breakthroughs"] = (s2_res.breakthrough_slots as PackedInt32Array).size()
	golden["n_deaths"] = (s2_res.death_slots as PackedInt32Array).size()

	var spb := _new_spb()
	spb.put_32(n_slots)
	spb.put_32(n_living)
	spb.put_32(n_realms)
	spb.put_32(n_sects)
	spb.put_32(n_places)
	spb.put_32(n_regs)
	spb.put_32(s2.pe_gate_lo.size())
	spb.put_32(int(tp_ctx.r_count))
	spb.put_32(abs_s)
	spb.put_64(rng_state_in)
	spb.put_double(season_years)
	spb.put_double(stage_chance)
	spb.put_double(waning_share)
	spb.put_double(fated_bt_p)
	spb.put_double(s2.lifespan_frac)
	spb.put_double(float(tp_ctx.gamma))
	spb.put_double(float(tp_ctx.m_lo))
	spb.put_double(float(tp_ctx.m_hi))
	spb.put_double(fam_min_age)
	spb.put_u8(1)
	spb.put_u8(1 if gd.registry.has_file(NpcTraits.FILE) else 0)
	spb.put_u8(1)

	_put_vec_i32(spb, living_slots)
	_put_vec_f64(spb, _ensure_f64(s2_params.get("age")))
	_put_vec_u8(spb, _ensure_u8(s2_params.get("flags")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("realm")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("stage")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("n_eff")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("sect_idx")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("place_idx")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("reg_idx")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("owner_slot")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("parent_slot")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("lifespan_bonus")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("perk_life_mult")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("min_trait_expire")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("tie_cult_pct")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("prov_sb_mult")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("bt_fate_realm")))
	_put_vec_u8(spb, _ensure_u8(s2_params.get("bt_fate_ok")))
	_put_vec_i32(spb, _ensure_i32(s2_params.get("authored_fate")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("edge_score_base")))
	_put_vec_f64(spb, _ensure_f64(s2_params.get("cap_p_step_add")))
	_put_vec_f64(spb, econ_mult_by_slot)
	_put_vec_f64(spb, tp_ctx.curve_lut)
	_put_vec_f64(spb, sect_seat_q_arr)
	_put_vec_f64(spb, place_q_arr)
	_put_vec_f64(spb, sect_med_bonus)
	_put_vec_f64(spb, s2.realm_lifespans)
	_put_vec_f64(spb, s2.beast_lifespans)
	_put_vec_i32(spb, s2.realm_max_stages)
	_put_vec_f64(spb, s2.pe_gate_lo)
	_put_vec_f64(spb, s2.pe_gate_hi)
	_put_vec_f64(spb, s2.pe_gate_pow)
	_put_vec_f64(spb, stage_chance_by_realm)

	return {
		"bytes": spb.data_array,
		"s2_res": s2_res,
		"s2_params": s2_params,
		"n_slots": n_slots,
		"n_living": n_living,
		"n_sects": n_sects,
		"n_regs": n_regs,
		"n_places": n_places,
		"n_realms": n_realms,
	}


# --- Section 0x04: MONEY -------------------------------------------------------------------------

func _export_money(gd: GameData, db: WorldDB, ppl_pack: Dictionary, golden: Dictionary) -> PackedByteArray:
	var cfg: Dictionary = gd.file("economy")
	var m_cfg: Dictionary = cfg.money
	var s2_res: Dictionary = ppl_pack.s2_res
	var soa_slot: PackedInt32Array = s2_res.soa_slot
	var soa_rl: PackedInt32Array = s2_res.soa_rl
	var soa_sect: PackedInt32Array = s2_res.soa_sect
	var soa_s5: PackedInt32Array = s2_res.soa_s5
	var soa_r5: PackedInt32Array = s2_res.soa_r5
	var n_npc: int = soa_slot.size()
	var n_sects: int = int(ppl_pack.n_sects)
	var n_regs: int = int(ppl_pack.n_regs)
	var n_realms: int = int(ppl_pack.n_realms)

	var markets: Array = []
	for rec in db.all(WorldEconomy.TABLE):
		if rec.has("classes") and rec.has("regions"):
			markets.append(rec)
	markets.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var n_markets: int = markets.size()
	var reg_to_mi := {}
	for mi in n_markets:
		for rid in ((markets[mi] as Dictionary).regions as Dictionary).keys():
			reg_to_mi[str(rid)] = mi

	var slot_recs: Array = db.slot_records_view()
	var purses := PackedFloat64Array()
	purses.resize(n_npc)
	var alive_mask := PackedByteArray()
	alive_mask.resize(n_npc)
	for i in n_npc:
		var sl: int = soa_slot[i]
		var rec: Dictionary = slot_recs[sl]
		purses[i] = float(rec.get("linh_thach", 0.0))
		alive_mask[i] = 1 if bool(rec.get("alive", true)) else 0
	var purses_prev: PackedFloat64Array = purses.duplicate()

	var stip_arr: Array = m_cfg.get("stipend_by_realm", m_cfg.get("stipend", [3.0, 7.0, 16.0, 35.0, 80.0]))
	var stip_cash := PackedFloat64Array()
	stip_cash.resize(n_realms)
	for rl in n_realms:
		stip_cash[rl] = float(stip_arr[mini(rl, stip_arr.size() - 1)])

	var sect_pay_1 := PackedFloat64Array()
	sect_pay_1.resize(n_sects * n_realms + 1)
	sect_pay_1[0] = 0.0
	var miss_pay_s5 := PackedFloat64Array()
	miss_pay_s5.resize(n_sects * n_realms + 1)
	miss_pay_s5[0] = 0.0
	for si in n_sects:
		for rl in n_realms:
			sect_pay_1[si * n_realms + rl + 1] = stip_cash[rl]
			miss_pay_s5[si * n_realms + rl + 1] = stip_cash[rl] * 0.35
	var insolvent_left := PackedFloat64Array()
	insolvent_left.resize(n_sects)
	insolvent_left.fill(0.0)

	var basket_arr: Array = cfg.demand.basket
	var res_arr: Array = m_cfg.reserve_by_realm
	var rate_arr: Array = m_cfg.npc_rate_ref
	var spt_arr: Array = m_cfg.spt
	var absorb_cap: float = float(m_cfg.absorb_cap)
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var bmix: Dictionary = cfg.classes.bmix

	var reg_ids: PackedStringArray = _invert_id_map(db.s2_reg_to_idx_view())
	var n_r5: int = n_regs * n_realms
	var r5_mi := PackedInt32Array()
	var r5_fidx := PackedInt32Array()
	var r5_cost := PackedFloat64Array()
	var r5_comm := PackedFloat64Array()
	var r5_res := PackedFloat64Array()
	var r5_cap := PackedFloat64Array()
	var r5_inv_spt := PackedFloat64Array()
	var r5_sspend := PackedFloat64Array()
	r5_mi.resize(n_r5)
	r5_fidx.resize(n_r5)
	r5_cost.resize(n_r5)
	r5_comm.resize(n_r5)
	r5_res.resize(n_r5)
	r5_cap.resize(n_r5)
	r5_inv_spt.resize(n_r5)
	r5_sspend.resize(n_r5)
	for ri in n_regs:
		var rid: String = reg_ids[ri]
		var mi: int = int(reg_to_mi.get(rid, 0))
		var r_rec: Dictionary = db.get_record("regions", rid)
		var pi_r: Dictionary = r_rec.get("price_index", {})
		for rl in n_realms:
			var idx5: int = ri * n_realms + rl
			var b_v: float = float(basket_arr[mini(rl, basket_arr.size() - 1)])
			var p_idx: float = 0.0
			for bk in bmix:
				p_idx += float(bmix[bk]) * float(pi_r.get(bk, 1.0))
			var c_v: float = maxf(0.1, b_v * (p_idx if p_idx > 0.0 else 1.0))
			var rs_v: float = float(res_arr[mini(rl, res_arr.size() - 1)])
			var rt_v: float = float(rate_arr[mini(rl, rate_arr.size() - 1)])
			var sp_v: float = float(spt_arr[mini(rl, spt_arr.size() - 1)])
			r5_mi[idx5] = mi
			r5_fidx[idx5] = mi * n_realms + rl
			r5_cost[idx5] = c_v
			r5_comm[idx5] = c_v * 0.20
			r5_res[idx5] = rs_v
			r5_cap[idx5] = absorb_cap * rt_v * sp_v
			r5_inv_spt[idx5] = (1.0 / (sp_v * rt_v)) if rt_v > 0.0 else 0.0
			r5_sspend[idx5] = s_spend

	var m_comm_left := PackedFloat64Array()
	var m_comm_paid := PackedFloat64Array()
	var m_fill_n := PackedInt64Array()
	m_comm_left.resize(n_markets)
	m_comm_left.fill(250000.0)
	m_comm_paid.resize(n_markets)
	m_comm_paid.fill(0.0)
	m_fill_n.resize(n_markets * n_realms)
	m_fill_n.fill(0)
	for i in n_npc:
		var r5i: int = soa_r5[i]
		if r5i >= 0 and r5i < n_r5:
			m_fill_n[r5_fidx[r5i]] += 1
			m_comm_paid[r5_mi[r5i]] += r5_comm[r5i]

	var money_req := {
		"n_sects": n_sects, "n_regs": n_regs, "n_markets": n_markets, "n_realms": n_realms,
		"purses": purses, "alive_mask": alive_mask,
		"soa_rl": soa_rl, "soa_sect": soa_sect, "soa_s5": soa_s5, "soa_r5": soa_r5,
		"sect_pay_1": sect_pay_1, "stip_cash": stip_cash, "insolvent_left": insolvent_left,
		"r5_mi": r5_mi, "r5_fidx": r5_fidx, "r5_cost": r5_cost, "r5_comm": r5_comm,
		"r5_res": r5_res, "r5_cap": r5_cap, "r5_inv_spt": r5_inv_spt, "r5_sspend": r5_sspend,
		"m_comm_left": m_comm_left, "m_comm_paid": m_comm_paid, "m_fill_n": m_fill_n,
		"prov_max": prov_max, "s_spend": s_spend, "m_comm_abundant": true,
		"safe_fast_math": true, "compute_prov_sb": false,
	}
	var m_res: Dictionary = WorldSimBackend.step_money_npcs(money_req)
	if m_res.is_empty():
		push_error("export_world_snap: step_money_npcs failed")
		return PackedByteArray()
	var hmn: int = FNV64_OFFSET
	hmn = _fnv64_vec_f64(hmn, m_res.purses)
	hmn = _fnv64_vec_f64(hmn, m_res.soa_mult)
	hmn = _fnv64_vec_f64(hmn, m_res.m_turnover)
	hmn = _fnv64_f64(hmn, float(m_res.tot_basket))
	hmn = _fnv64_f64(hmn, float(m_res.tot_burned))
	golden["money_npc_hash"] = hmn

	var miss_res: Dictionary = WorldSimBackend.apply_mission_payouts_and_sum(
		m_res.purses, purses_prev, soa_s5, miss_pay_s5, alive_mask
	)
	var hmm: int = FNV64_OFFSET
	hmm = _fnv64_vec_f64(hmm, miss_res.purses)
	hmm = _fnv64_f64(hmm, float(miss_res.living_purse_sum))
	golden["money_miss_hash"] = hmm

	var spb := _new_spb()
	spb.put_32(n_npc)
	spb.put_32(n_sects)
	spb.put_32(n_regs)
	spb.put_32(n_markets)
	spb.put_32(n_realms)
	spb.put_double(prov_max)
	spb.put_double(s_spend)
	spb.put_u8(1)
	spb.put_u8(1)
	spb.put_u8(0)
	_put_vec_f64(spb, purses)
	_put_vec_f64(spb, purses_prev)
	_put_vec_u8(spb, alive_mask)
	_put_vec_i32(spb, soa_rl)
	_put_vec_i32(spb, soa_sect)
	_put_vec_i32(spb, soa_s5)
	_put_vec_i32(spb, soa_r5)
	_put_vec_f64(spb, sect_pay_1)
	_put_vec_f64(spb, stip_cash)
	_put_vec_f64(spb, insolvent_left)
	_put_vec_f64(spb, miss_pay_s5)
	_put_vec_i32(spb, r5_mi)
	_put_vec_i32(spb, r5_fidx)
	_put_vec_f64(spb, r5_cost)
	_put_vec_f64(spb, r5_comm)
	_put_vec_f64(spb, r5_res)
	_put_vec_f64(spb, r5_cap)
	_put_vec_f64(spb, r5_inv_spt)
	_put_vec_f64(spb, r5_sspend)
	_put_vec_f64(spb, m_comm_left)
	_put_vec_f64(spb, m_comm_paid)
	_put_vec_i64(spb, m_fill_n)
	return spb.data_array


# --- Section 0x05: MISC (SectAttitudes + CaveAbode) ----------------------------------------------

func _export_misc(gd: GameData, db: WorldDB, seed_s: String, abs_s: int, golden: Dictionary) -> PackedByteArray:
	var c: Dictionary = SectPolitics._cfg(gd)
	var sects: Array = SectPolitics._active(db)
	var n: int = sects.size()
	SectPolitics._begin(gd, db)
	var v: Dictionary = SectPolitics._extract_sect_vecs(gd, db, sects, true)
	var ids: PackedStringArray = v.ids
	var s_atts: Array = v.s_atts
	var s_rels: Array = v.s_rels
	var g_n: int = SectPolitics._great_n
	var borders_mat: PackedInt32Array = SectPolitics._borders_mat
	var fr_mat: PackedFloat64Array = SectPolitics._fr_mat

	var nn: int = n * n
	var att_mat := PackedFloat64Array()
	var rel_mat := PackedByteArray()
	var grudge_mat := PackedFloat64Array()
	var truce_mat := PackedInt32Array()
	att_mat.resize(nn)
	rel_mat.resize(nn)
	grudge_mat.resize(nn)
	truce_mat.resize(nn)
	att_mat.fill(0.0)
	rel_mat.fill(0)
	grudge_mat.fill(0.0)
	truce_mat.fill(0)
	var id_to_idx := {}
	for i in n:
		id_to_idx[ids[i]] = i
	for i in n:
		var s: Dictionary = sects[i]
		var s_att: Dictionary = s_atts[i]
		var s_rel: Dictionary = s_rels[i]
		for j in n:
			if j == i:
				continue
			var oid: String = ids[j]
			var sl: int = i * n + j
			att_mat[sl] = float(s_att.get(oid, 0.0))
			rel_mat[sl] = int(SectPolitics._REL_CODE.get(s_rel.get(oid, "peace"), 0))
		var sg_v: Variant = s.get("grudge")
		if sg_v is Dictionary:
			for oid in sg_v as Dictionary:
				if id_to_idx.has(oid):
					grudge_mat[i * n + int(id_to_idx[oid])] = float((sg_v as Dictionary)[oid])
		var st_v: Variant = s.get("truce")
		if st_v is Dictionary:
			for oid in st_v as Dictionary:
				if id_to_idx.has(oid):
					truce_mat[i * n + int(id_to_idx[oid])] = int((st_v as Dictionary)[oid])

	var align_same: float = float(c.align_same)
	var align_opposed: float = float(c.align_opposed)
	var p_k: float = float(c.p_k)
	var b_k: float = float(c.b_k)
	var k_a: float = float(c.k_a)
	var pact_drop: float = float(c.pact_line) - float(c.pact_hysteresis)
	var feud_line: float = float(c.feud_line)
	var feud_end: float = float(c.feud_end)
	var grudge_fade: float = float(c.grudge_fade)

	var sa_res: Dictionary = WorldSimBackend.step_sect_attitudes({
		"n": n, "g_n": g_n,
		"align_code": v.align_code, "great_gidx": v.great_gidx, "align_factors": v.align_factors,
		"bias_all": v.bias_all, "bias_rivals": v.bias_rivals, "bias_opp": v.bias_opp,
		"bias_from_right": v.bias_from_right, "spd_hostile": v.spd_hostile, "spd_friendly": v.spd_friendly,
		"bp_vals": v.bp_vals, "pact_lines": v.pact_lines,
		"borders_mat": borders_mat, "fr_mat": fr_mat,
		"att_mat": att_mat, "rel_mat": rel_mat, "grudge_mat": grudge_mat, "truce_mat": truce_mat,
		"align_same": align_same, "align_opposed": align_opposed, "p_k": p_k, "b_k": b_k, "k_a": k_a,
		"pact_drop": pact_drop, "feud_line": feud_line, "feud_end": feud_end, "grudge_fade": grudge_fade,
		"is_spring": true,
	})
	if sa_res.is_empty():
		push_error("export_world_snap: step_sect_attitudes failed")
		return PackedByteArray()
	var hsa: int = FNV64_OFFSET
	hsa = _fnv64_vec_f64(hsa, sa_res.att_mat)
	hsa = _fnv64_vec_i32(hsa, sa_res.trans_i)
	hsa = _fnv64_vec_i32(hsa, sa_res.trans_j)
	hsa = _fnv64_vec_u8(hsa, sa_res.trans_new_rel)
	golden["misc_sect_hash"] = hsa

	# CaveAbode (real loose cultivators)
	var ncfg: Dictionary = CaveAbode._npc_season_cfg(gd)
	var ca_pids := PackedStringArray()
	var ca_purses := PackedFloat64Array()
	var ca_grades := PackedInt32Array()
	var ca_unpaid := PackedInt32Array()
	var ca_realms := PackedInt32Array()
	var ca_tho := PackedFloat64Array()
	for p_v in db.living_raw():
		var p: Dictionary = p_v as Dictionary
		if not bool(p.get("alive", true)):
			continue
		if str(p.get("sect_id", "")) != "":
			continue
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		ca_pids.append(str(p.id))
		ca_purses.append(float(p.get("linh_thach", 0.0)))
		ca_grades.append(int(p.get("abode_grade", 1)))
		ca_unpaid.append(int(p.get("abode_unpaid", 0)))
		ca_realms.append(int(p.get("realm_index", 0)))
		ca_tho.append(CaveAbode._npc_tho(p))
	var ca_tbl: Dictionary = _pack_string_table(ca_pids)
	var ca_res: Dictionary = WorldSimBackend.step_cave_abode({
		"seed_s": seed_s, "abs_season": abs_s,
		"pid_utf8": ca_tbl.bytes, "pid_offsets": ca_tbl.offs,
		"purses": ca_purses, "grades": ca_grades, "unpaid": ca_unpaid,
		"realms": ca_realms, "tho_purities": ca_tho,
		"budgets": ncfg.budgets, "top_g": ncfg.top_g, "up_f": ncfg.up_f, "gc_f": ncfg.gc_f,
		"fade": int(ncfg.fade), "min_g": int(ncfg.min_g), "res_mult": float(ncfg.res_mult),
		"raise_p": float(ncfg.raise_p), "tho_cut_k": float(ncfg.tho_cut_k), "has_money": true,
	})
	if ca_res.is_empty():
		push_error("export_world_snap: step_cave_abode failed")
		return PackedByteArray()
	var hca: int = FNV64_OFFSET
	hca = _fnv64_vec_f64(hca, ca_res.purses)
	hca = _fnv64_vec_i32(hca, ca_res.grades)
	hca = _fnv64_vec_i32(hca, ca_res.unpaid)
	hca = _fnv64_f64(hca, float(ca_res.total))
	golden["misc_abode_hash"] = hca

	var spb := _new_spb()
	spb.put_32(n)
	spb.put_32(g_n)
	for dv in [align_same, align_opposed, p_k, b_k, k_a, pact_drop, feud_line, feud_end, grudge_fade]:
		spb.put_double(dv)
	spb.put_u8(1)
	_put_vec_i32(spb, v.align_code)
	_put_vec_i32(spb, v.great_gidx)
	_put_vec_f64(spb, v.align_factors)
	_put_vec_f64(spb, v.bias_all)
	_put_vec_f64(spb, v.bias_rivals)
	_put_vec_f64(spb, v.bias_opp)
	_put_vec_f64(spb, v.bias_from_right)
	_put_vec_f64(spb, v.spd_hostile)
	_put_vec_f64(spb, v.spd_friendly)
	_put_vec_f64(spb, v.bp_vals)
	_put_vec_f64(spb, v.pact_lines)
	_put_vec_i32(spb, borders_mat)
	_put_vec_f64(spb, fr_mat)
	_put_vec_f64(spb, att_mat)
	_put_vec_u8(spb, rel_mat)
	_put_vec_f64(spb, grudge_mat)
	_put_vec_i32(spb, truce_mat)

	spb.put_32(ca_pids.size())
	spb.put_32(int(ncfg.n_rl))
	spb.put_32(int(ncfg.fade))
	spb.put_32(int(ncfg.min_g))
	spb.put_64(abs_s)
	spb.put_double(float(ncfg.res_mult))
	spb.put_double(float(ncfg.raise_p))
	spb.put_double(float(ncfg.tho_cut_k))
	spb.put_u8(1)
	_put_str(spb, seed_s)
	_put_vec_u8(spb, ca_tbl.bytes)
	_put_vec_i32(spb, ca_tbl.offs)
	_put_vec_f64(spb, ca_purses)
	_put_vec_i32(spb, ca_grades)
	_put_vec_i32(spb, ca_unpaid)
	_put_vec_i32(spb, ca_realms)
	_put_vec_f64(spb, ca_tho)
	_put_vec_f64(spb, ncfg.budgets)
	_put_vec_i32(spb, ncfg.top_g)
	_put_vec_f64(spb, ncfg.up_f)
	_put_vec_f64(spb, ncfg.gc_f)
	return spb.data_array


# --- Section 0x06: AGENCY ------------------------------------------------------------------------

func _export_agency(
	gd: GameData, db: WorldDB, seed_val: int, seed_s: String, abs_s: int, ppl_pack: Dictionary, golden: Dictionary
) -> PackedByteArray:
	# 1. Build real TravelMatrix inputs from continent routes & places (exact match to NpcTravelCostMatrix)
	var cont: Dictionary = gd.file(ContinentData.DATA_FILE)
	var travel: Dictionary = gd.file("travel_rules")
	var mat_obj: _TravelCostMatrix = _TravelCostMatrix.get_or_build(gd, db)
	var n_places: int = mat_obj.place_ids.size()
	var n_hubs: int = mat_obj.hub_to_place.size()

	var edge_a := PackedInt32Array()
	var edge_b := PackedInt32Array()
	var edge_w := PackedFloat32Array()
	for raw_rt in Array(cont.get("routes", [])):
		if not (raw_rt is Dictionary):
			continue
		var rt: Dictionary = raw_rt as Dictionary
		var a_idx: int = int(mat_obj._continent_id_to_idx.get(int(rt.get("a", -1)), -1))
		var b_idx: int = int(mat_obj._continent_id_to_idx.get(int(rt.get("b", -1)), -1))
		if a_idx < 0 or b_idx < 0 or a_idx == b_idx:
			continue
		var w: float = ContinentData.trip_seasons(rt, travel)
		if w < 0.0 or is_nan(w) or is_inf(w):
			continue
		edge_a.append(a_idx)
		edge_b.append(b_idx)
		edge_w.append(w)

	var deg := PackedInt32Array()
	deg.resize(n_hubs)
	deg.fill(0)
	for ei in edge_a.size():
		deg[mat_obj.place_to_hub[edge_a[ei]]] += 1
		deg[mat_obj.place_to_hub[edge_b[ei]]] += 1
	var adj_head := PackedInt32Array()
	adj_head.resize(n_hubs + 1)
	var acc: int = 0
	for h in n_hubs:
		adj_head[h] = acc
		acc += deg[h]
	adj_head[n_hubs] = acc
	var adj_to := PackedInt32Array()
	var adj_w := PackedFloat32Array()
	adj_to.resize(acc)
	adj_w.resize(acc)
	var cursor := PackedInt32Array()
	cursor.resize(n_hubs)
	for h in n_hubs:
		cursor[h] = adj_head[h]
	for ei in edge_a.size():
		var ha: int = mat_obj.place_to_hub[edge_a[ei]]
		var hb: int = mat_obj.place_to_hub[edge_b[ei]]
		var w: float = edge_w[ei]
		adj_to[cursor[ha]] = hb
		adj_w[cursor[ha]] = w
		cursor[ha] += 1
		adj_to[cursor[hb]] = ha
		adj_w[cursor[hb]] = w
		cursor[hb] += 1

	var mat_key := "sim_cli_export_%d" % seed_val
	var tm_res: Dictionary = WorldSimBackend.build_travel_cost_matrix({
		"cache_key": mat_key,
		"n_places": n_places, "n_hubs": n_hubs,
		"adj_head": adj_head, "adj_to": adj_to, "adj_w": adj_w,
		"place_pos_x": mat_obj.place_pos_x, "place_pos_y": mat_obj.place_pos_y,
		"is_hub": mat_obj.is_hub, "place_to_hub": mat_obj.place_to_hub, "hub_to_place": mat_obj.hub_to_place,
		"wild_speed": mat_obj._wild_speed, "flight_speeds": mat_obj._flight_speeds,
	})
	if tm_res.is_empty():
		push_error("export_world_snap: build_travel_cost_matrix failed")
		return PackedByteArray()
	var htm: int = FNV64_OFFSET
	htm = _fnv64_vec_f32(htm, tm_res.hub_cost_matrix)
	htm = _fnv64_vec_i32(htm, tm_res.hub_next_hop)
	htm = _fnv64_vec_i32(htm, tm_res.feeder_hub_idx)
	htm = _fnv64_vec_f32(htm, tm_res.feeder_cost)
	htm = _fnv64_vec_i32(htm, tm_res.x_sorted_idx)
	golden["agency_travel_mat_hash"] = htm

	# 2. Deterministic active traveler wave across real places (256 travelers, all 5 realms)
	var n_trav: int = 256
	var tr_o := PackedInt32Array()
	var tr_d := PackedInt32Array()
	var tr_realm := PackedInt32Array()
	var tr_elapsed := PackedInt32Array()
	var tr_total := PackedInt32Array()
	tr_o.resize(n_trav)
	tr_d.resize(n_trav)
	tr_realm.resize(n_trav)
	tr_elapsed.resize(n_trav)
	tr_total.resize(n_trav)
	for i in n_trav:
		tr_o[i] = (i * 11) % n_places
		tr_d[i] = (i * 37 + 19) % n_places
		tr_realm[i] = i % 5
		tr_total[i] = 4 + (i % 9)
		tr_elapsed[i] = i % tr_total[i]
	var tr_steps: PackedInt32Array = WorldSimBackend.agency_step_travelers_batch(
		mat_key, tr_o, tr_d, tr_realm, tr_elapsed, tr_total
	)
	golden["agency_travel_step_hash"] = _fnv64_vec_i32(FNV64_OFFSET, tr_steps)

	# 3. Agency EvalDue + Coloc on real 5,000-NPC WorldDB SoA
	var cfg: Dictionary = _NpcAgencyEngine._resolve_cfg(gd, {})
	var compiled: Dictionary = _NpcAgencyEngine._compile_ambitions_for_season(cfg)
	var sr_set: Dictionary = compiled["senior_rank_set"] as Dictionary
	var ra_map: Dictionary = compiled["rank_aliases"] as Dictionary
	db.ensure_agency_soa(gd, compiled, sr_set, ra_map, str(compiled["cfg_sig"]))
	var soa: Dictionary = db.agency_soa_view()
	var snap: Dictionary = _NpcWorldPull.build_snapshot(db, gd, abs_s)
	var sf: Dictionary = _NpcAgencyEngine._compile_snap_fast(snap)
	var tier_ctx: Dictionary = _NpcAgencyEngine.build_tier_context(db, gd, abs_s, cfg, {}, true)
	var pslot: Dictionary = db.person_slots_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()
	var reg_to_idx: Dictionary = db.s2_reg_to_idx_view()
	var n_s2_places: int = int(ppl_pack.n_places)
	var n_sects: int = int(ppl_pack.n_sects)
	var n_regs: int = int(ppl_pack.n_regs)
	var n_slots: int = int(ppl_pack.n_slots)
	var n_living: int = int(ppl_pack.n_living)
	var n_ambs: int = (compiled["base_weights"] as PackedFloat64Array).size()

	var packed_pl: Dictionary = _NpcWorldPull.get_packed_place_arrays(snap, place_to_idx, n_s2_places)
	var cached_pull: Dictionary = _S8FastCache.agency_cached_pull_arrays(
		db, place_to_idx, sid_to_idx, reg_to_idx, n_s2_places, n_sects, n_regs, snap, sf, abs_s
	)
	var sect_hq_pidx := PackedInt32Array()
	sect_hq_pidx.resize(n_sects)
	sect_hq_pidx.fill(-1)
	var sect_hq_map: Dictionary = snap.get("_sect_hq", {}) as Dictionary
	for sk in sect_hq_map:
		var si_v: Variant = sid_to_idx.get(sk, null)
		var pi_v: Variant = place_to_idx.get(sect_hq_map[sk], null)
		if si_v != null and pi_v != null:
			sect_hq_pidx[int(si_v)] = int(pi_v)

	var cadences: Dictionary = cfg.get("tier_cadence", _NpcAgencyEngine.DEFAULT_CADENCES)
	var cad_0: int = maxi(1, int(cadences.get("0", cadences.get(0, 1))))
	var cad_1: int = maxi(1, int(cadences.get("1", cadences.get(1, 3))))
	var cad_2: int = maxi(1, int(cadences.get("2", cadences.get(2, 10))))
	var demote_idle: int = maxi(1, int(cfg.get("demote_idle_seasons", 80)))
	var reveal_att: int = int(tier_ctx.get("reveal_att", 30))
	var goal_seed_prefix_hash: int = RngUtils.stable_hash("agency:%s:%d:" % [seed_s, abs_s])
	var coloc_seed_prefix_hash: int = RngUtils.stable_hash("coloc:%s:%d:" % [seed_s, abs_s])

	var active_arc_slots: PackedInt32Array = _NpcAgencyEngine._pack_pid_set_to_slots(tier_ctx.get("active_arc_pids", {}), pslot)
	var active_prodigy_slots: PackedInt32Array = _NpcAgencyEngine._pack_pid_set_to_slots(tier_ctx.get("active_prodigy_pids", {}), pslot)
	var top50_slots: PackedInt32Array = _NpcAgencyEngine._pack_pid_set_to_slots(tier_ctx.get("top50_rating_pids", {}), pslot)
	var relic_holder_slots: PackedInt32Array = _NpcAgencyEngine._pack_pid_set_to_slots(tier_ctx.get("unique_relic_holders", {}), pslot)
	var featured_cast_mask: PackedByteArray = PackedByteArray()
	var n_cast_keys: int = 0
	var fcm_v: Variant = tier_ctx.get("featured_cast_mask", null)
	if fcm_v is PackedByteArray:
		featured_cast_mask = fcm_v as PackedByteArray
		n_cast_keys = featured_cast_mask.size()

	var world_has_flags: int = 0
	var flag_names: Array = [
		"has_hq", "has_aucs", "has_srs", "has_relics", "has_trns", "has_mkts",
		"has_sects", "has_hubs", "has_war_regions", "has_war_any", "has_crisis_regions", "has_crisis_any",
	]
	for fi in flag_names.size():
		if bool(sf.get(flag_names[fi], false)):
			world_has_flags |= (1 << fi)

	var ae_params := {
		"living_slots": soa["living_slots"],
		"s2_flags": soa["s2_flags"],
		"s2_realm": soa["s2_realm"],
		"s2_stage": soa["s2_stage"],
		"s2_sect_idx": soa["s2_sect_idx"],
		"s2_place_idx": soa["s2_place_idx"],
		"s2_reg_idx": soa["s2_reg_idx"],
		"ag_phase_id": soa["ag_phase_id"],
		"ag_pid_lex_rank": soa["ag_pid_lex_rank"],
		"ag_pid_bytes": soa["ag_pid_bytes"],
		"ag_pid_offsets": soa["ag_pid_offsets"],
		"ag_person_flags": soa["ag_person_flags"],
		"ag_attitude": soa["ag_attitude"],
		"ag_cast_key_idx": soa["ag_cast_key_idx"],
		"ag_agent_flags": soa["ag_agent_flags"],
		"ag_sticky_tier": soa["ag_sticky_tier"],
		"ag_promoted_season": soa["ag_promoted_season"],
		"ag_last_notable": soa["ag_last_notable"],
		"ag_amb_expires": soa["ag_amb_expires"],
		"ag_trait_sums": soa["ag_trait_sums"],
		"ag_cd_until": soa["ag_cd_until"],
		"traveling_slots": PackedInt32Array(),
		"claimed_slots": PackedInt32Array(),
		"active_arc_slots": active_arc_slots,
		"active_prodigy_slots": active_prodigy_slots,
		"top50_slots": top50_slots,
		"relic_holder_slots": relic_holder_slots,
		"strong_tie_slots": PackedInt32Array(),
		"mortal_tie_slots": PackedInt32Array(),
		"mortal_reloc_slots": PackedInt32Array(),
		"tie_mask_slots": PackedInt32Array(),
		"tie_mask_vals": PackedInt32Array(),
		"featured_cast_mask": featured_cast_mask,
		"place_qi": packed_pl["place_qi"],
		"place_danger": packed_pl["place_danger"],
		"place_pull_flags": cached_pull["place_pull_flags"],
		"reg_pull_flags": cached_pull["reg_pull_flags"],
		"sect_has_war_front": cached_pull["sect_has_war_front"],
		"has_hq": bool(sf.get("has_hq", false)),
		"has_aucs": bool(sf.get("has_aucs", false)),
		"has_srs": bool(sf.get("has_srs", false)),
		"has_relics": bool(sf.get("has_relics", false)),
		"has_trns": bool(sf.get("has_trns", false)),
		"has_mkts": bool(sf.get("has_mkts", false)),
		"has_sects": bool(sf.get("has_sects", false)),
		"has_hubs": bool(sf.get("has_hubs", false)),
		"has_war_regions": bool(sf.get("has_war_regions", false)),
		"has_war_any": bool(sf.get("has_war_any", false)),
		"has_crisis_regions": bool(sf.get("has_crisis_regions", false)),
		"has_crisis_any": bool(sf.get("has_crisis_any", false)),
		"median_qi": float(sf.get("median_qi", 1.0)),
		"top_qi_85": float(sf.get("top_qi_85", 0.85)),
		"sr_base_pull": float(sf.get("sr_base_pull", 0.0)),
		"relic_base_pull": float(sf.get("relic_base_pull", 0.0)),
		"base_weights": compiled["base_weights"],
		"realm_mins": compiled["realm_mins"],
		"realm_maxs": compiled["realm_maxs"],
		"requires_travel": compiled["requires_travel"],
		"is_reloc": compiled["is_reloc"],
		"tg0": compiled["tg0"],
		"tg1": compiled["tg1"],
		"tg2": compiled["tg2"],
		"goal_kinds": compiled["goal_kinds"],
		"sect_hq_pidx": sect_hq_pidx,
		"tb_min": float(compiled["tb_min"]), "tb_max": float(compiled["tb_max"]),
		"tp_min": float(compiled["tp_min"]), "tp_max": float(compiled["tp_max"]),
		"wp_min": float(compiled["wp_min"]), "wp_max": float(compiled["wp_max"]),
		"abs_season": abs_s, "cad_0": cad_0, "cad_1": cad_1, "cad_2": cad_2,
		"demote_idle": demote_idle, "is_embodied": false, "reveal_att": reveal_att,
		"goal_seed_prefix_hash": goal_seed_prefix_hash,
	}
	var ae_res: Dictionary = WorldSimBackend.agency_eval_due_batch(ae_params)
	if ae_res.is_empty():
		push_error("export_world_snap: agency_eval_due_batch failed")
		return PackedByteArray()
	var hae: int = FNV64_OFFSET
	hae = _fnv64_i32(hae, int(ae_res.eval_count))
	hae = _fnv64_vec_i32(hae, ae_res.due_slots)
	hae = _fnv64_vec_i32(hae, ae_res.due_chosen_idx)
	hae = _fnv64_vec_i64(hae, ae_res.due_rng_state)
	golden["agency_eval_hash"] = hae
	golden["n_eval_due"] = int(ae_res.eval_count)

	# 4. Agency Coloc shortlists + trigger rolls
	var coloc_ties: Dictionary = db.ensure_agency_coloc_tie_arrays()
	var slot_tie_static_mask: PackedByteArray = db.ensure_agency_slot_tie_static_mask()
	var base_hook_probs := PackedFloat64Array([0.0, 0.35, 0.18, 0.10, 0.30, 0.25, 0.12, 0.12, 0.32])
	var arr_slots := PackedInt32Array()
	var arr_place_idx := PackedInt32Array()
	var arr_hook_code := PackedByteArray()
	var arr_ref_slot := PackedInt32Array()
	var liv_s: PackedInt32Array = soa["living_slots"]
	var pl_s: PackedInt32Array = soa["s2_place_idx"]
	for k in mini(32, liv_s.size()):
		var sl_a: int = liv_s[(k * 29) % liv_s.size()]
		arr_slots.append(sl_a)
		arr_place_idx.append(maxi(0, pl_s[sl_a]))
		arr_hook_code.append(1 + (k % 8))
		arr_ref_slot.append(-1)

	var max_shortlist: int = 16
	var max_pairs_per_actor: int = 3
	var max_per_place: int = 3
	var crowd_ref: float = 6.0
	var prob_min: float = 0.02
	var prob_max: float = 0.90
	var ac_res: Dictionary = WorldSimBackend.agency_build_coloc_shortlists({
		"max_shortlist": max_shortlist,
		"max_pairs_per_actor": max_pairs_per_actor,
		"living_slots": soa["living_slots"],
		"s2_flags": soa["s2_flags"],
		"s2_place_idx": soa["s2_place_idx"],
		"s2_sect_idx": soa["s2_sect_idx"],
		"s2_realm": soa["s2_realm"],
		"ag_pid_lex_rank": soa["ag_pid_lex_rank"],
		"ag_pid_bytes": soa["ag_pid_bytes"],
		"ag_pid_offsets": soa["ag_pid_offsets"],
		"ag_person_flags": soa["ag_person_flags"],
		"ag_agent_flags": soa["ag_agent_flags"],
		"ag_tier": soa["ag_tier"],
		"ag_sticky_tier": soa["ag_sticky_tier"],
		"ag_resident_hook": soa["ag_resident_hook"],
		"place_lex_rank": soa["place_lex_rank"],
		"sect_lex_rank": soa["sect_lex_rank"],
		"claimed_slots": PackedInt32Array(),
		"active_arc_slots": active_arc_slots,
		"feud_slots": PackedInt32Array(),
		"slot_tie_static_mask": slot_tie_static_mask,
		"arr_slots": arr_slots, "arr_place_idx": arr_place_idx,
		"arr_hook_code": arr_hook_code, "arr_ref_slot": arr_ref_slot,
		"war_sect_a": PackedInt32Array(), "war_sect_b": PackedInt32Array(),
		"tie_a_slot": coloc_ties["a_slot"], "tie_b_slot": coloc_ties["b_slot"],
		"tie_hook_code": coloc_ties["hook_code"], "tie_is_feud": coloc_ties["is_feud"],
		"eval_triggers": true,
		"coloc_seed_prefix_hash": coloc_seed_prefix_hash,
		"base_hook_probs": base_hook_probs,
		"crowd_ref": crowd_ref, "prob_min": prob_min, "prob_max": prob_max, "max_per_place": max_per_place,
	})
	if ac_res.is_empty():
		push_error("export_world_snap: agency_build_coloc_shortlists failed")
		return PackedByteArray()
	var hac: int = FNV64_OFFSET
	hac = _fnv64_i32(hac, int(ac_res.get("pairs_evaluated", 0)))
	hac = _fnv64_vec_i32(hac, _ensure_i32(ac_res.get("trig_place_idx")))
	hac = _fnv64_vec_i32(hac, _ensure_i32(ac_res.get("trig_a_slot")))
	hac = _fnv64_vec_i32(hac, _ensure_i32(ac_res.get("trig_b_slot")))
	hac = _fnv64_vec_u8(hac, _ensure_u8(ac_res.get("trig_hook_code")))
	hac = _fnv64_vec_i64(hac, _ensure_i64(ac_res.get("trig_rng_state")))
	golden["agency_coloc_hash"] = hac
	golden["n_coloc_trigs"] = _ensure_i32(ac_res.get("trig_a_slot")).size()

	# Serialize SEC_AGENCY
	var spb := _new_spb()
	spb.put_32(n_places)
	spb.put_32(n_hubs)
	spb.put_double(mat_obj._wild_speed)
	var fs: PackedFloat32Array = mat_obj._flight_speeds
	for i in 5:
		spb.put_float(fs[i] if i < fs.size() else 0.0)
	_put_vec_i32(spb, adj_head)
	_put_vec_i32(spb, adj_to)
	_put_vec_f32(spb, adj_w)
	_put_vec_f32(spb, mat_obj.place_pos_x)
	_put_vec_f32(spb, mat_obj.place_pos_y)
	_put_vec_u8(spb, mat_obj.is_hub)
	_put_vec_i32(spb, mat_obj.place_to_hub)
	_put_vec_i32(spb, mat_obj.hub_to_place)
	_put_vec_i32(spb, tr_o)
	_put_vec_i32(spb, tr_d)
	_put_vec_i32(spb, tr_realm)
	_put_vec_i32(spb, tr_elapsed)
	_put_vec_i32(spb, tr_total)

	spb.put_32(n_slots)
	spb.put_32(n_living)
	spb.put_32(n_regs)
	spb.put_32(n_sects)
	spb.put_32(n_ambs)
	spb.put_32(n_cast_keys)
	spb.put_32(abs_s)
	spb.put_32(cad_0)
	spb.put_32(cad_1)
	spb.put_32(cad_2)
	spb.put_32(demote_idle)
	spb.put_32(reveal_att)
	spb.put_u8(0)  # is_embodied
	spb.put_u32(goal_seed_prefix_hash)
	spb.put_u32(coloc_seed_prefix_hash)
	_put_str(spb, seed_s)
	for dv in [
		float(sf.get("median_qi", 1.0)), float(sf.get("top_qi_85", 0.85)),
		float(sf.get("sr_base_pull", 0.0)), float(sf.get("relic_base_pull", 0.0)),
		float(compiled["tb_min"]), float(compiled["tb_max"]),
		float(compiled["tp_min"]), float(compiled["tp_max"]),
		float(compiled["wp_min"]), float(compiled["wp_max"]),
	]:
		spb.put_double(dv)
	spb.put_u32(world_has_flags)

	_put_vec_i32(spb, soa["ag_phase_id"])
	_put_vec_i32(spb, soa["ag_pid_lex_rank"])
	_put_vec_u8(spb, soa["ag_pid_bytes"])
	_put_vec_i32(spb, soa["ag_pid_offsets"])
	_put_vec_i32(spb, soa["ag_person_flags"])
	_put_vec_i32(spb, soa["ag_attitude"])
	_put_vec_i32(spb, soa["ag_cast_key_idx"])
	_put_vec_u8(spb, soa["ag_agent_flags"])
	_put_vec_u8(spb, soa["ag_sticky_tier"])
	_put_vec_u8(spb, soa["ag_tier"])
	_put_vec_u8(spb, soa["ag_resident_hook"])
	_put_vec_i32(spb, soa["ag_promoted_season"])
	_put_vec_i32(spb, soa["ag_last_notable"])
	_put_vec_i32(spb, soa["ag_amb_expires"])
	_put_vec_f64(spb, soa["ag_trait_sums"])
	_put_vec_i32(spb, soa["ag_cd_until"])
	_put_vec_i32(spb, PackedInt32Array())  # traveling_slots
	_put_vec_i32(spb, PackedInt32Array())  # claimed_slots
	_put_vec_i32(spb, active_arc_slots)
	_put_vec_i32(spb, active_prodigy_slots)
	_put_vec_i32(spb, top50_slots)
	_put_vec_i32(spb, relic_holder_slots)
	_put_vec_i32(spb, PackedInt32Array())  # strong_tie_slots
	_put_vec_i32(spb, PackedInt32Array())  # mortal_tie_slots
	_put_vec_i32(spb, PackedInt32Array())  # mortal_reloc_slots
	_put_vec_i32(spb, PackedInt32Array())  # tie_mask_slots
	_put_vec_i32(spb, PackedInt32Array())  # tie_mask_vals
	_put_vec_u8(spb, featured_cast_mask)
	_put_vec_f64(spb, packed_pl["place_qi"])
	_put_vec_i32(spb, packed_pl["place_danger"])
	_put_vec_u8(spb, cached_pull["place_pull_flags"])
	_put_vec_u8(spb, cached_pull["reg_pull_flags"])
	_put_vec_u8(spb, cached_pull["sect_has_war_front"])
	_put_vec_f64(spb, compiled["base_weights"])
	_put_vec_i32(spb, compiled["realm_mins"])
	_put_vec_i32(spb, compiled["realm_maxs"])
	_put_vec_u8(spb, compiled["requires_travel"])
	_put_vec_u8(spb, compiled["is_reloc"])
	_put_vec_f64(spb, compiled["tg0"])
	_put_vec_f64(spb, compiled["tg1"])
	_put_vec_f64(spb, compiled["tg2"])
	_put_vec_i32(spb, compiled["goal_kinds"])
	_put_vec_i32(spb, sect_hq_pidx)

	spb.put_32(max_shortlist)
	spb.put_32(max_pairs_per_actor)
	spb.put_32(max_per_place)
	spb.put_double(crowd_ref)
	spb.put_double(prob_min)
	spb.put_double(prob_max)
	_put_vec_i32(spb, soa["place_lex_rank"])
	_put_vec_i32(spb, soa["sect_lex_rank"])
	_put_vec_i32(spb, PackedInt32Array())  # feud_slots
	_put_vec_i32(spb, arr_slots)
	_put_vec_i32(spb, arr_place_idx)
	_put_vec_u8(spb, arr_hook_code)
	_put_vec_i32(spb, arr_ref_slot)
	_put_vec_i32(spb, PackedInt32Array())  # war_sect_a
	_put_vec_i32(spb, PackedInt32Array())  # war_sect_b
	_put_vec_i32(spb, coloc_ties["a_slot"])
	_put_vec_i32(spb, coloc_ties["b_slot"])
	_put_vec_u8(spb, coloc_ties["hook_code"])
	_put_vec_u8(spb, coloc_ties["is_feud"])
	_put_vec_u8(spb, slot_tie_static_mask)
	_put_vec_f64(spb, base_hook_probs)
	return spb.data_array


# --- Section 0x07: TREE (DaoDoTree) --------------------------------------------------------------

func _export_tree(gd: GameData, db: WorldDB, tree: DaoDoTree, golden: Dictionary) -> PackedByteArray:
	var nt: RefCounted = tree._get_native_tree()
	if nt == null:
		push_error("export_world_snap: DaoDoTree._get_native_tree() returned null")
		return PackedByteArray()

	var node_count: int = tree._node_count
	var area_count: int = tree._area_defs.size()
	var stat_count: int = tree._plain_stat_names.size()

	# Pick a real Seed-11 cast cultivator with LinhCan + open DaoDo nodes
	var open_nodes := PackedInt32Array()
	var area_scales := PackedFloat64Array()
	area_scales.resize(area_count)
	area_scales.fill(1.0)
	for p in db.living_raw():
		if bool(p.get("is_beast", false)):
			continue
		var dd_v: Variant = p.get("dao_do", null)
		if dd_v is Dictionary and (dd_v as Dictionary).get("open", []) is Array and ((dd_v as Dictionary).open as Array).size() >= 10:
			for nid in (dd_v as Dictionary).open as Array:
				open_nodes.append(int(nid))
			if p.has("linh_can") and p.linh_can is Dictionary:
				var lc := LinhCan.from_dict(p.linh_can)
				area_scales = tree._compute_area_scales(lc, gd, false)
			break
	if open_nodes.is_empty():
		for i in mini(16, node_count):
			open_nodes.append(tree._idx_to_id[i])

	var targets := PackedInt32Array()
	var step: int = maxi(1, node_count / 10)
	for k in 8:
		var idx: int = mini(node_count - 1, (k + 1) * step)
		targets.append(tree._idx_to_id[idx])

	var units: PackedFloat64Array = tree._units_for_plain_stats(gd, {})
	if units.size() != stat_count:
		units.resize(stat_count)
		units.fill(100.0)
	var block_mask: int = 0
	var road_purity: float = 1.0
	var purity_price: float = 1.0

	var htp: int = FNV64_OFFSET
	var total_len: int = 0
	for tgt in targets:
		var p_out: PackedInt32Array = WorldSimBackend.dao_do_path_to(
			nt, open_nodes, tgt, block_mask, area_scales, road_purity, purity_price
		)
		total_len += p_out.size()
		htp = _fnv64_vec_i32(htp, p_out)
	golden["tree_path_hash"] = htp
	golden["n_tree_path_len"] = total_len

	var m_res: Dictionary = WorldSimBackend.dao_do_sum_plain_mods(nt, open_nodes, area_scales, units)
	var htm: int = FNV64_OFFSET
	htm = _fnv64_vec_i64(htm, _ensure_i64(m_res.get("q_sums")))
	htm = _fnv64_vec_i32(htm, _ensure_i32(m_res.get("effect_node_ids")))
	golden["tree_mods_hash"] = htm

	var spb := _new_spb()
	spb.put_32(node_count)
	spb.put_32(area_count)
	spb.put_32(stat_count)
	spb.put_u32(block_mask)
	spb.put_double(road_purity)
	spb.put_double(purity_price)
	_put_vec_i32(spb, tree._idx_to_id)
	_put_vec_i32(spb, tree._adj_off)
	_put_vec_i32(spb, tree._adj_dst)
	_put_vec_u8(spb, tree._node_flags)
	_put_vec_f64(spb, tree._node_mod_w)
	_put_vec_i32(spb, tree._node_area_idx)
	_put_vec_i32(spb, tree._grant_off)
	_put_vec_f64(spb, tree._grant_val)
	_put_vec_i32(spb, tree._mod_off)
	_put_vec_i32(spb, tree._mod_stat_idx)
	_put_vec_f64(spb, tree._mod_val)
	_put_vec_u8(spb, tree._node_has_effect)
	_put_vec_f64(spb, area_scales)
	_put_vec_f64(spb, units)
	_put_vec_i32(spb, open_nodes)
	_put_vec_i32(spb, targets)
	return spb.data_array


# --- Section 0x08: FIGHT_JSON --------------------------------------------------------------------

func _export_fight(
	gd: GameData, db: WorldDB, tree: DaoDoTree, seed_val: int, season_idx: int, golden: Dictionary
) -> PackedByteArray:
	var core: Object = FightBackend.get_core()
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var ladder: RatingLadder = RatingLadder.from_game_data(gd)
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k)
	var nlib: RefCounted = NativeFightPack.pack_library_cached(core, nk, gd)
	if nk == null or nlib == null:
		push_error("export_world_snap: pack_constants / pack_library failed")
		return PackedByteArray()

	var n_realms: int = ladder.realm_count()
	var typ_dicts: Array = []
	var lad_rows: Array = []
	for r in n_realms:
		var base_p: FighterProfile = ladder.rung_profile(r, 0)
		typ_dicts.append(NativeFightPack.profile_to_dict(k, base_p))
		var row_arr: Array = []
		for v in ladder.ladder(r):
			row_arr.append(float(v))
		lad_rows.append(row_arr)

	var diag_d: Dictionary = gd.file("crafting_diagrams") if gd.registry.has_file("crafting_diagrams") else {}
	var lib_payload := {
		"combat_library": gd.file("combat_library"),
		"combat_effects": gd.file("combat_effects"),
		"items_sets": gd.file("items_sets"),
		"combat_engine": gd.file("combat_engine"),
		"node_cost_min_pct": float(diag_d.get("node_cost_min_pct", -50.0)),
	}

	var kdata: Dictionary = ladder.data
	var knobs := {
		"warm_step": int(kdata.get("warm_step", 16)),
		"cold_step": int(kdata.get("cold_step", 64)),
		"probe_fights": int(kdata.get("probe_fights", 8)),
		"coarse_probe_fights": int(kdata.get("coarse_probe_fights", 4)),
		"coarse_bracket": int(kdata.get("coarse_bracket", 32)),
		"prior_games": float(kdata.get("prior_games", 1.0)),
	}

	# Select up to 30 real Seed-11 living cast cultivators balanced across realms 0..4
	var by_realm: Array = [[], [], [], [], []]
	for p in db.living_raw():
		if bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		if not p.has("cast_key"):
			continue
		var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
		(by_realm[rl] as Array).append(p)
	for rl in 5:
		(by_realm[rl] as Array).sort_custom(func(a, b): return str(a.id) < str(b.id))

	var cast_fighters: Array = []
	var cast_handles: Array = []
	var cast_realms: Array = []
	var cast_ids: Array = []
	var per_realm_cap: Array = [8, 8, 6, 5, 3]
	for rl in 5:
		var added: int = 0
		for p in by_realm[rl] as Array:
			if added >= int(per_realm_cap[rl]):
				break
			var ch := Character.from_dict(p)
			var sh: StatSheet = StatSheet.build_combat(ch, gd, db, tree)
			var bf: Dictionary = FighterCompiler.character_build_file(
				ch, gd, db, sh, [], {"for_ranking": true}, tree
			)
			var pay: Dictionary = Diagrams.panel_payload(gd, ch, sh)
			if not pay.is_empty():
				bf["diagram"] = pay
			var np_var: Variant = core.call(&"compile_build_file", nk, nlib, bf)
			if not (np_var is RefCounted):
				continue
			var np: RefCounted = np_var as RefCounted
			if str(np.call(&"get_error")) != "":
				continue
			cast_fighters.append({"id": str(p.id), "realm": rl, "build_file": bf})
			cast_handles.append(np)
			cast_realms.append(rl)
			cast_ids.append(str(p.id))
			added += 1

	var n_cast: int = cast_handles.size()
	if n_cast < 4:
		push_error("export_world_snap: too few compiled cast fighters (%d)" % n_cast)
		return PackedByteArray()

	# Build real pair jobs (32 fights), mirror jobs (8 fights), and panel jobs (5 panels spanning realms 0..4)
	var pair_a_idx: Array = []
	var pair_b_idx: Array = []
	var pair_seeds: Array = []
	var pair_as_a: Array = []
	var n_pairs: int = 32
	for i in n_pairs:
		var ai: int = i % n_cast
		var bi: int = (i + 1 + (i / n_cast)) % n_cast
		if bi == ai:
			bi = (bi + 1) % n_cast
		var sd: int = RngUtils.stable_hash("rankf:%d:%d:%s:%s:%d" % [seed_val, season_idx, cast_ids[ai], cast_ids[bi], i])
		var asa: int = (i & 1)
		pair_a_idx.append(ai)
		pair_b_idx.append(bi)
		pair_seeds.append(sd)
		pair_as_a.append(asa)

	var mir_a_idx: Array = []
	var mir_b_idx: Array = []
	var mir_seeds: Array = []
	var mir_swap: Array = []
	var n_mirrors: int = 8
	for i in n_mirrors:
		var ai: int = (i * 3) % n_cast
		var bi: int = (ai + 2) % n_cast
		var sd: int = RngUtils.stable_hash("mirror:%d:%d:%d" % [seed_val, season_idx, i])
		var sw: int = (i & 1)
		mir_a_idx.append(ai)
		mir_b_idx.append(bi)
		mir_seeds.append(sd)
		mir_swap.append(sw)

	# Pick 1 representative real cast fighter per realm (up to 5 panels)
	var panel_jobs_json: Array = []
	var seen_realm := {}
	for i in n_cast:
		var rl: int = int(cast_realms[i])
		if seen_realm.has(rl):
			continue
		seen_realm[rl] = true
		panel_jobs_json.append({
			"prof_idx": i, "id": cast_ids[i], "realm": rl,
			"warm": (rl % 2 == 1), "start_k": 0, "coarse": (rl == 0 or rl == 2),
		})

	var bundle := {
		"game_seed": seed_val,
		"season": season_idx,
		"constants": NativeFightPack.constants_to_dict(k),
		"library": lib_payload,
		"ladder": {
			"k_min": ladder.k_min,
			"k_max": ladder.k_max,
			"rung_div": ladder.rung_div,
			"ladders": lad_rows,
			"typical_profiles": typ_dicts,
		},
		"knobs": knobs,
		"cast_fighters": cast_fighters,
		"pair_jobs": {"a_idx": pair_a_idx, "b_idx": pair_b_idx, "seeds": pair_seeds, "as_a": pair_as_a},
		"mirror_jobs": {"a_idx": mir_a_idx, "b_idx": mir_b_idx, "seeds": mir_seeds, "swap_sides": mir_swap},
		"panel_jobs": panel_jobs_json,
	}
	var bundle_json: String = JSON.stringify(bundle)

	# Compute Godot golden reference hashes from the EXACT serialized JSON payload so both
	# Godot's FightCore DLL and sim_cli's mini_json parser consume bit-identical inputs.
	var rt: Dictionary = JSON.parse_string(bundle_json) as Dictionary
	var nk_rt: RefCounted = core.call(&"pack_constants", rt["constants"]) as RefCounted
	var nlib_rt: RefCounted = core.call(&"pack_library", nk_rt, rt["library"]) as RefCounted
	var rt_cast_handles: Array = []
	for cf_v in rt["cast_fighters"] as Array:
		var cf: Dictionary = cf_v as Dictionary
		var np_rt: RefCounted = core.call(&"compile_build_file", nk_rt, nlib_rt, cf["build_file"]) as RefCounted
		rt_cast_handles.append(np_rt)
	var rt_lad: Dictionary = rt["ladder"] as Dictionary
	var rt_typ_handles: Array = []
	for tp_v in rt_lad["typical_profiles"] as Array:
		rt_typ_handles.append(core.call(&"pack_profile", nk_rt, tp_v as Dictionary))
	var rt_lad_rows: Array = []
	for row_v in rt_lad["ladders"] as Array:
		var pf := PackedFloat64Array()
		for rv in row_v as Array:
			pf.append(float(rv))
		rt_lad_rows.append(pf)
	var nl_rt: RefCounted = core.call(
		&"pack_ladder", nk_rt, rt_typ_handles, rt_lad_rows,
		int(rt_lad["k_max"]), int(rt_lad["rung_div"]), int(rt_lad["k_min"])
	) as RefCounted

	var pair_a_p := PackedInt32Array(pair_a_idx)
	var pair_b_p := PackedInt32Array(pair_b_idx)
	var pair_seeds_p := PackedInt64Array(pair_seeds)
	var pair_as_a_p := PackedByteArray(pair_as_a)
	var pair_scores: PackedFloat64Array = core.call(
		&"run_pairs_batch", nk_rt, rt_cast_handles, pair_a_p, pair_b_p, pair_seeds_p, pair_as_a_p, 1, null
	) as PackedFloat64Array
	golden["fight_pairs_hash"] = _fnv64_vec_f64(FNV64_OFFSET, pair_scores)
	golden["n_fight_pairs"] = pair_scores.size()

	var mir_a_p := PackedInt32Array(mir_a_idx)
	var mir_b_p := PackedInt32Array(mir_b_idx)
	var mir_seeds_p := PackedInt64Array(mir_seeds)
	var mir_swap_p := PackedByteArray(mir_swap)
	var mir_res: Dictionary = core.call(
		&"run_mirrors_batch", nk_rt, rt_cast_handles, mir_a_p, mir_b_p, mir_seeds_p, mir_swap_p, 1, null
	) as Dictionary
	var mir_win: PackedByteArray = mir_res.win_codes
	var mir_ahp: PackedFloat64Array = mir_res.a_hp_frac
	var mir_bhp: PackedFloat64Array = mir_res.b_hp_frac
	var hm: int = _fnv64_u32(FNV64_OFFSET, mir_win.size())
	for i in mir_win.size():
		hm = _fnv64_u8(hm, mir_win[i])
		hm = _fnv64_f64(hm, mir_ahp[i])
		hm = _fnv64_f64(hm, mir_bhp[i])
	golden["fight_mirrors_hash"] = hm
	golden["n_fight_mirrors"] = mir_win.size()

	var rt_panel_jobs: Array = []
	for pj_v in panel_jobs_json:
		var pj: Dictionary = pj_v as Dictionary
		rt_panel_jobs.append({
			"profile": rt_cast_handles[int(pj["prof_idx"])],
			"id": str(pj["id"]),
			"realm": int(pj["realm"]),
			"warm": bool(pj["warm"]),
			"start_k": int(pj["start_k"]),
			"coarse": bool(pj["coarse"]),
			"counts": {},
		})
	var pan_out: Array = core.call(
		&"run_panels_batch", nk_rt, nl_rt, rt_panel_jobs, knobs, seed_val, season_idx, 1, null
	) as Array
	var hpan: int = _fnv64_u32(FNV64_OFFSET, pan_out.size())
	var tot_pf: int = 0
	for item_v in pan_out:
		var item: Dictionary = item_v as Dictionary
		var res_d: Dictionary = item.get("result", {}) as Dictionary
		var comp: int = 1 if not res_d.is_empty() else 0
		var base_v: float = float(res_d.get("base", 0.0))
		var f_cnt: int = int(res_d.get("fights", 0))
		tot_pf += f_cnt
		hpan = _fnv64_u8(hpan, comp)
		hpan = _fnv64_f64(hpan, base_v)
		hpan = _fnv64_i32(hpan, f_cnt)
		var probes: Array = res_d.get("probes", []) as Array
		hpan = _fnv64_u32(hpan, probes.size())
		for pr_v in probes:
			if pr_v is Array:
				var pr_a: Array = pr_v as Array
				hpan = _fnv64_i32(hpan, int(pr_a[0]))
				hpan = _fnv64_i32(hpan, int(pr_a[1]))
				hpan = _fnv64_f64(hpan, float(pr_a[2]))
			elif pr_v is Dictionary:
				var pr_d: Dictionary = pr_v as Dictionary
				hpan = _fnv64_i32(hpan, int(pr_d.get("k", 0)))
				hpan = _fnv64_i32(hpan, int(pr_d.get("fights", 0)))
				hpan = _fnv64_f64(hpan, float(pr_d.get("score", 0.0)))
	golden["fight_panels_hash"] = hpan
	golden["n_fight_panels"] = pan_out.size()
	golden["total_panel_fights"] = tot_pf

	return bundle_json.to_utf8_buffer()


# --- Section 0x09: GOLDEN ------------------------------------------------------------------------

func _pack_golden(g: Dictionary) -> PackedByteArray:
	var spb := _new_spb()
	for k in [
		"geo_events_hash", "geo_prod_hash", "geo_prov_hash",
		"econ_hash", "people_tp_hash", "people_s2_hash", "people_rng_out",
		"money_npc_hash", "money_miss_hash", "misc_sect_hash", "misc_abode_hash",
		"agency_travel_mat_hash", "agency_travel_step_hash", "agency_eval_hash", "agency_coloc_hash",
		"tree_path_hash", "tree_mods_hash",
		"fight_pairs_hash", "fight_mirrors_hash", "fight_panels_hash",
		"n_ev_hits", "n_stage_ups", "n_breakthroughs", "n_deaths",
		"n_eval_due", "n_coloc_trigs", "n_tree_path_len",
		"n_fight_pairs", "n_fight_mirrors", "n_fight_panels", "total_panel_fights",
	]:
		spb.put_64(int(g.get(k, 0)))
	return spb.data_array
