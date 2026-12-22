extends RefCounted
## Seasonal F1-F6 production, wilderness propagation, building effects, and infrastructure
## solver (`season`, native and GDScript paths) for [Provinces].

const _Geo := preload("res://src/gameplay/world/provinces_geo.gd")
const _Events := preload("res://src/gameplay/world/provinces_events.gd")

static var _cfg_wr: WeakRef = null
static var _cfg_frozen: bool = false
static var _cfg_dict: Dictionary = {}
static var _pv_params: Dictionary = {}


static func _cfg_for(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	if gd.is_frozen() and _cfg_frozen and _cfg_wr != null and is_same(_cfg_wr.get_ref(), gd):
		return _cfg_dict
	var d: Dictionary = _Geo.cfg(gd)
	if gd.is_frozen():
		_cfg_wr = weakref(gd)
		_cfg_frozen = true
		_cfg_dict = d
	return d


## One season (rule 13 steps 3 and 5 in shadow): F2 and F4 production per province from MapProduction's own values,
## F1 goods (fixed at the first season), F5 slots. Returns nothing; the records carry the contract.
static func season(gd: GameData, db: WorldDB, season_i: int = -1, year: int = 0, lazy_pv: bool = false) -> void:
	if db.count(_Geo.TABLE) == 0:
		return
	if season_i >= 0:
		_Events.events(gd, db, year, season_i, lazy_pv)
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			GreatProjects.season_step(gd, db, year, season_i)
	if season_i == 0:
		_Events.yearly(gd, db)
	elif season_i < 0:
		_Geo.region_pop(db)
	else:
		var b_pop: Dictionary = _Geo.prov_meta_bundle(gd, db)
		if not bool(b_pop.get("pop_units_ready", false)):
			for r in b_pop.reg_recs:
				if not (r as Dictionary).has("pop_units"):
					_Geo.region_pop(db)
					break
			b_pop["pop_units_ready"] = true
	season_raw(gd, db, lazy_pv)
	ProvinceBuildings.tally_halls(gd, db, lazy_pv)


static func _fill_region_war_and_dloc(db: WorldDB, bundle: Dictionary) -> bool:
	var n_regs: int = int(bundle.n_regs)
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var war_ridx: PackedByteArray = bundle.sc_war_ridx
	var dl_has: PackedByteArray = bundle.sc_dl_has
	var dl_herb: PackedFloat64Array = bundle.sc_dl_herb
	var dl_ore: PackedFloat64Array = bundle.sc_dl_ore
	var dl_beast: PackedFloat64Array = bundle.sc_dl_beast
	var dl_spec: PackedFloat64Array = bundle.sc_dl_spec
	bundle["sc_war_ridx"] = PackedByteArray()
	bundle["sc_dl_has"] = PackedByteArray()
	bundle["sc_dl_herb"] = PackedFloat64Array()
	bundle["sc_dl_ore"] = PackedFloat64Array()
	bundle["sc_dl_beast"] = PackedFloat64Array()
	bundle["sc_dl_spec"] = PackedFloat64Array()
	war_ridx.fill(0)
	dl_has.fill(0)
	var has_wars: bool = false
	var reg_recs: Array = bundle.reg_recs
	var use_direct: bool = reg_recs.size() == n_regs and db.count("regions") == n_regs
	var sects_tbl: Dictionary = db.table_view("sects")
	if use_direct:
		for i in reg_recs.size():
			var r: Dictionary = reg_recs[i]
			var hv: Variant = r.get("holder")
			if hv != null:
				var hs: String = hv if hv is String else str(hv)
				if not hs.is_empty():
					var sv: Variant = sects_tbl.get(hs)
					if sv is Dictionary:
						var wv_s: Variant = (sv as Dictionary).get("wars")
						if wv_s is Array and not (wv_s as Array).is_empty():
							war_ridx[i] = 1
							has_wars = true
			var need_v: Variant = r.get("d_loc")
			if need_v is Dictionary and not (need_v as Dictionary).is_empty():
				var need: Dictionary = need_v as Dictionary
				var inv_pu: float = 1.0 / maxf(float(r.get("pop_units", 0.0)), 1e-9)
				dl_has[i] = 1
				dl_herb[i] = inv_pu * float(need.get("herb", 0.0))
				dl_ore[i] = inv_pu * float(need.get("ore", 0.0))
				dl_beast[i] = inv_pu * float(need.get("beast", 0.0))
				dl_spec[i] = inv_pu * float(need.get("special", 0.0))
	else:
		var regs_tbl: Dictionary = db.table_view("regions")
		for rk in regs_tbl:
			var r: Dictionary = regs_tbl[rk]
			var ridx_v: Variant = rid_to_ridx.get(str(r.id))
			if ridx_v == null:
				continue
			var ridx: int = int(ridx_v)
			var hv: Variant = r.get("holder")
			if hv != null:
				var hs: String = hv if hv is String else str(hv)
				if not hs.is_empty():
					var sv: Variant = sects_tbl.get(hs)
					if sv is Dictionary:
						var wv_s: Variant = (sv as Dictionary).get("wars")
						if wv_s is Array and not (wv_s as Array).is_empty():
							war_ridx[ridx] = 1
							has_wars = true
			var need_v: Variant = r.get("d_loc")
			if need_v is Dictionary and not (need_v as Dictionary).is_empty():
				var need: Dictionary = need_v as Dictionary
				var inv_pu: float = 1.0 / maxf(float(r.get("pop_units", 0.0)), 1e-9)
				dl_has[ridx] = 1
				dl_herb[ridx] = inv_pu * float(need.get("herb", 0.0))
				dl_ore[ridx] = inv_pu * float(need.get("ore", 0.0))
				dl_beast[ridx] = inv_pu * float(need.get("beast", 0.0))
				dl_spec[ridx] = inv_pu * float(need.get("special", 0.0))
	bundle["sc_war_ridx"] = war_ridx
	bundle["sc_dl_has"] = dl_has
	bundle["sc_dl_herb"] = dl_herb
	bundle["sc_dl_ore"] = dl_ore
	bundle["sc_dl_beast"] = dl_beast
	bundle["sc_dl_spec"] = dl_spec
	return has_wars


static func _write_native_cls(
	cs: Dictionary,
	v: Dictionary,
	cls_flat: PackedFloat64Array,
	cbase: int,
	n_cls: int,
	cls_names: PackedStringArray,
	gfixed_val: int,
	skip_pv_dict: bool
) -> bool:
	if not skip_pv_dict or not bool(v.goods_fixed):
		var by_class: Dictionary = v.production_class as Dictionary
		by_class.clear()
		for ci in n_cls:
			var cv: float = cls_flat[cbase + ci]
			if cv != 0.0:
				by_class[cls_names[ci]] = cv
		v["potential"] = by_class
		if gfixed_val == 0:
			if not bool(v.goods_fixed):
				_Geo.fix_goods(cs, v, by_class)
			if bool(v.goods_fixed):
				return true
	elif bool(v.goods_fixed):
		return true
	return false


static func _drain_cls_to_dict(
	cls_buf: PackedFloat64Array, cls_names: PackedStringArray, n_cls: int, by_class: Dictionary
) -> void:
	by_class.clear()
	for ci in n_cls:
		var cv: float = cls_buf[ci]
		if cv != 0.0:
			by_class[cls_names[ci]] = cv


static func _apply_state(
	v_arr: Array,
	idx: int,
	v_loaded: bool,
	v: Dictionary,
	was_norm: int,
	under_c: bool,
	has_mods: bool,
	mods: Variant,
	in_war: bool
) -> int:
	if not under_c and not has_mods and not in_war:
		if was_norm == 0:
			if not v_loaded:
				v = v_arr[idx]
			v["states"] = ["normal"]
			return 1
		return was_norm
	var st: Array = []
	if under_c:
		st.append("under_connected")
	if has_mods and mods is Array:
		for m in mods as Array:
			if str((m as Dictionary).get("event", "")) != "":
				st.append("struck")
				break
	if in_war:
		st.append("war_touched")
	if st.is_empty():
		if was_norm == 0:
			if not v_loaded:
				v = v_arr[idx]
			v["states"] = ["normal"]
			return 1
		return was_norm
	if not v_loaded:
		v = v_arr[idx]
	v["states"] = st
	return 0


static func _kind_mult(ki: int, m0: float, m1: float, m2: float, m3: float) -> float:
	if ki == 0:
		return m0
	if ki == 1:
		return m1
	if ki == 2:
		return m2
	return m3 if ki == 3 else 1.0


## Applies Great Project `herb_out` flows onto a copy of [param base_flat] (and optional CSR index).
## Returns `{own_flat, own_nz_offsets, own_nz_gi, added_by_pidx}` without mutating the cached base arrays.
static func apply_gp_herb_overlay(
	gd: GameData,
	db: WorldDB,
	all_v: Array,
	vid_to_pidx: Dictionary,
	good_gi: Dictionary,
	n_goods: int,
	base_flat: PackedFloat64Array,
	base_off: PackedInt32Array,
	base_gi: PackedInt32Array,
	gp_herb_out: Dictionary
) -> Dictionary:
	var n_pv: int = all_v.size()
	var flat_copy: PackedFloat64Array = base_flat.duplicate()
	var added_by_pidx := {}
	for vid_k in gp_herb_out:
		var h_add: float = float(gp_herb_out[vid_k])
		if h_add <= 0.0 or not vid_to_pidx.has(vid_k):
			continue
		var pidx_h: int = int(vid_to_pidx[vid_k])
		var gi_h: int = _Geo.gp_herb_gi(gd, db, all_v[pidx_h], good_gi)
		if gi_h >= 0:
			flat_copy[pidx_h * n_goods + gi_h] += h_add
			added_by_pidx[pidx_h] = gi_h
	var new_off := PackedInt32Array()
	var new_gi := PackedInt32Array()
	if base_off.size() == n_pv + 1:
		var missing_pidx: Array[int] = []
		var missing_gi := {}
		for pidx_k in added_by_pidx:
			var pidx_m: int = int(pidx_k)
			var need_g: int = int(added_by_pidx[pidx_k])
			var seen_g: bool = false
			for k_c in range(base_off[pidx_m], base_off[pidx_m + 1]):
				if base_gi[k_c] == need_g:
					seen_g = true
					break
			if not seen_g:
				missing_pidx.append(pidx_m)
				missing_gi[pidx_m] = need_g
		if missing_pidx.is_empty():
			return {
				"own_flat": flat_copy,
				"own_nz_offsets": base_off,
				"own_nz_gi": base_gi,
				"added_by_pidx": added_by_pidx,
			}
		missing_pidx.sort()
		new_off.resize(n_pv + 1)
		new_off[0] = 0
		var gi_cursor: int = 0
		var miss_i: int = 0
		var miss_n: int = missing_pidx.size()
		var next_miss: int = missing_pidx[0]
		for pi_c in n_pv:
			var b1: int = base_off[pi_c + 1]
			if pi_c == next_miss:
				if b1 > gi_cursor:
					new_gi.append_array(base_gi.slice(gi_cursor, b1))
				new_gi.append(int(missing_gi[pi_c]))
				gi_cursor = b1
				miss_i += 1
				next_miss = missing_pidx[miss_i] if miss_i < miss_n else -1
			new_off[pi_c + 1] = b1 + miss_i
		if base_gi.size() > gi_cursor:
			new_gi.append_array(base_gi.slice(gi_cursor, base_gi.size()))
	return {
		"own_flat": flat_copy,
		"own_nz_offsets": new_off,
		"own_nz_gi": new_gi,
		"added_by_pidx": added_by_pidx,
	}


## Seasonal solver helper `season_native` for [Provinces].
static func season_native(
	gd: GameData,
	db: WorldDB,
	bundle: Dictionary,
	geo_bundle: Dictionary,
	of_d: Dictionary,
	use_mod_flags: bool,
	lazy_pv: bool
) -> bool:
	var geo: RefCounted = geo_bundle.geo
	var all_v: Array = bundle.all_v
	var n_pv: int = all_v.size()
	var n_settled: int = int(bundle.n_settled)
	var n_wild: int = int(bundle.n_wild)
	var n_regs: int = int(bundle.n_regs)
	var n_goods: int = int(geo_bundle.n_goods)
	var n_cls: int = int(geo_bundle.n_cls)
	var gi_to_good: PackedStringArray = geo_bundle.gi_to_good
	var cls_names: PackedStringArray = geo_bundle.cls_names
	var cs: Dictionary = _cfg_for(gd)
	_Geo.sync_bstats_packed(gd, db, bundle)
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_work: PackedByteArray = bundle.b_work
	var proj_done: Dictionary = ProvinceBuildings.proj_done_map(db)
	var all_proj_done: bool = proj_done.size() >= n_pv

	var pv_mod_has: PackedByteArray = bundle.pv_mod_has
	var pv_mod_struck: PackedByteArray = bundle.pv_mod_struck
	var pv_mod_prod_mult: PackedFloat64Array = bundle.pv_mod_prod_mult
	var pv_set_infra_mult: PackedFloat64Array = bundle.pv_set_infra_mult
	bundle["pv_mod_has"] = PackedByteArray()
	bundle["pv_mod_struck"] = PackedByteArray()
	bundle["pv_mod_prod_mult"] = PackedFloat64Array()
	bundle["pv_set_infra_mult"] = PackedFloat64Array()
	var pv_pidx_to_sidx: PackedInt32Array = bundle.pv_pidx_to_sidx
	var dirty_pidx: Array = bundle.pv_mod_dirty_pidx
	for dp_v in dirty_pidx:
		var dpi: int = int(dp_v)
		pv_mod_has[dpi] = 0
		pv_mod_struck[dpi] = 0
		var mb_z: int = dpi * 4
		pv_mod_prod_mult[mb_z] = 1.0
		pv_mod_prod_mult[mb_z + 1] = 1.0
		pv_mod_prod_mult[mb_z + 2] = 1.0
		pv_mod_prod_mult[mb_z + 3] = 1.0
		var dsi: int = pv_pidx_to_sidx[dpi]
		if dsi >= 0:
			pv_set_infra_mult[dsi] = 1.0
	dirty_pidx.clear()

	var sparse_mods: bool = use_mod_flags and bool(bundle.get("ev_native_seeded", false))
	var mod_iter: Array = (bundle.mod_active_list as Array) if sparse_mods else []
	var mod_n: int = mod_iter.size() if sparse_mods else n_pv
	for mi in mod_n:
		var pi: int = int(mod_iter[mi]) if sparse_mods else mi
		var v: Dictionary = all_v[pi]
		var mods_v: Variant = v.get("modifiers")
		if mods_v is Array and not (mods_v as Array).is_empty():
			var h_inc: float = 0.0
			var h_more: float = 1.0
			var o_inc: float = 0.0
			var o_more: float = 1.0
			var b_inc: float = 0.0
			var b_more: float = 1.0
			var s_inc: float = 0.0
			var s_more: float = 1.0
			var i_inc: float = 0.0
			var i_more: float = 1.0
			var struck: int = 0
			var si_m: int = pv_pidx_to_sidx[pi]
			for m in mods_v as Array:
				var md: Dictionary = m as Dictionary
				if struck == 0 and str(md.get("event", "")) != "":
					struck = 1
				var st_s: String = str(md.get("stat", ""))
				if st_s == "production":
					var sc_s: String = str(md.get("scope", ""))
					var is_more: bool = str(md.get("kind", "inc")) == "more"
					var mv: float = float(md.value)
					var mf: float = maxf(0.0, 1.0 + mv) if is_more else 0.0
					if sc_s == "":
						if is_more:
							h_more *= mf
							o_more *= mf
							b_more *= mf
							s_more *= mf
						else:
							h_inc += mv
							o_inc += mv
							b_inc += mv
							s_inc += mv
					elif sc_s == "herb":
						if is_more:
							h_more *= mf
						else:
							h_inc += mv
					elif sc_s == "ore":
						if is_more:
							o_more *= mf
						else:
							o_inc += mv
					elif sc_s == "beast":
						if is_more:
							b_more *= mf
						else:
							b_inc += mv
					elif sc_s == "special":
						if is_more:
							s_more *= mf
						else:
							s_inc += mv
				elif si_m >= 0 and st_s == "infra" and str(md.get("scope", "")) == "":
					var mvi: float = float(md.value)
					if str(md.get("kind", "inc")) == "more":
						i_more *= maxf(0.0, 1.0 + mvi)
					else:
						i_inc += mvi
			pv_mod_has[pi] = 1
			pv_mod_struck[pi] = struck
			var mb: int = pi * 4
			pv_mod_prod_mult[mb] = maxf(0.0, 1.0 + h_inc) * h_more
			pv_mod_prod_mult[mb + 1] = maxf(0.0, 1.0 + o_inc) * o_more
			pv_mod_prod_mult[mb + 2] = maxf(0.0, 1.0 + b_inc) * b_more
			pv_mod_prod_mult[mb + 3] = maxf(0.0, 1.0 + s_inc) * s_more
			if si_m >= 0:
				pv_set_infra_mult[si_m] = maxf(0.0, 1.0 + i_inc) * i_more
			dirty_pidx.append(pi)

	_fill_region_war_and_dloc(db, bundle)
	var set_v: Array = bundle.set_v
	var set_pop: PackedFloat64Array = bundle.pv_set_pop
	var set_inf_old: PackedFloat64Array = bundle.set_inf_old
	bundle["pv_set_pop"] = PackedFloat64Array()
	bundle["set_inf_old"] = PackedFloat64Array()
	var unset_inf_old: Array = []
	if bool(bundle.get("all_inf_old_set", false)):
		for si in n_settled:
			set_pop[si] = float((set_v[si] as Dictionary).population)
	else:
		for si in n_settled:
			var v: Dictionary = set_v[si]
			set_pop[si] = float(v.population)
			if set_inf_old[si] < 0.0:
				var io_v: float = float(v.get("infra_old", -1.0))
				if io_v < 0.0:
					unset_inf_old.append(si)
				else:
					set_inf_old[si] = io_v
		if unset_inf_old.is_empty():
			bundle["all_inf_old_set"] = true

	var pv_params: Dictionary = _pv_params
	pv_params.clear()
	pv_params["prov_mod_prod_mult"] = pv_mod_prod_mult
	pv_params["prov_mod_has"] = pv_mod_has
	pv_params["prov_mod_struck"] = pv_mod_struck
	pv_params["set_mod_infra_mult"] = pv_set_infra_mult
	pv_params["reg_war"] = bundle.sc_war_ridx
	pv_params["reg_dl_has"] = bundle.sc_dl_has
	pv_params["reg_dl_herb"] = bundle.sc_dl_herb
	pv_params["reg_dl_ore"] = bundle.sc_dl_ore
	pv_params["reg_dl_beast"] = bundle.sc_dl_beast
	pv_params["reg_dl_spec"] = bundle.sc_dl_spec
	pv_params["set_pop"] = set_pop
	pv_params["set_inf_old"] = set_inf_old
	pv_params["b_standing"] = b_standing
	pv_params["b_infra"] = b_infra
	var use_zero_copy: bool = (
		bool(of_d.get("native_geo_ready", false)) and int(of_d.get("geo_id", 0)) == geo.get_instance_id()
	)
	var gp_sig_cur: int = int(bundle.get("gp_sig", 0))
	var gp_herb_out: Dictionary
	var gp_herb_wr: Variant = bundle.get("gp_herb_gd_wr")
	if gp_sig_cur == 0:
		gp_herb_out = {}
	elif (
		gd.is_frozen()
		and int(bundle.get("gp_herb_sig", -1)) == gp_sig_cur
		and gp_herb_wr is WeakRef
		and is_same((gp_herb_wr as WeakRef).get_ref(), gd)
	):
		gp_herb_out = bundle.get("gp_herb_out", {}) as Dictionary
	else:
		gp_herb_out = GreatProjects.province_flow_maps(gd, db).herb_out
		if gd.is_frozen():
			bundle["gp_herb_sig"] = gp_sig_cur
			bundle["gp_herb_gd_wr"] = weakref(gd)
			bundle["gp_herb_out"] = gp_herb_out
	var gp_flat_copy := PackedFloat64Array()
	var gp_own_off := PackedInt32Array()
	var gp_own_gi := PackedInt32Array()
	var gp_added_by_pidx := {}
	if not gp_herb_out.is_empty():
		var use_own_csr: bool = bool(of_d.get("native_own_csr", false))
		var ov: Dictionary = apply_gp_herb_overlay(
			gd,
			db,
			all_v,
			bundle.vid_to_pidx,
			geo_bundle.good_gi,
			n_goods,
			of_d.flat as PackedFloat64Array,
			(of_d.own_nz_offsets as PackedInt32Array) if use_own_csr else PackedInt32Array(),
			(of_d.own_nz_gi as PackedInt32Array) if use_own_csr else PackedInt32Array(),
			gp_herb_out
		)
		gp_flat_copy = ov.own_flat
		gp_added_by_pidx = ov.added_by_pidx
		pv_params["own_flat"] = gp_flat_copy
		if use_own_csr:
			gp_own_off = ov.own_nz_offsets
			gp_own_gi = ov.own_nz_gi
			pv_params["own_nz_offsets"] = gp_own_off
			pv_params["own_nz_gi"] = gp_own_gi
	elif not use_zero_copy:
		pv_params["own_flat"] = of_d.flat
		if bool(of_d.get("native_own_csr", false)):
			pv_params["own_nz_offsets"] = of_d.own_nz_offsets
			pv_params["own_nz_gi"] = of_d.own_nz_gi

	var pv_res: Dictionary = _Geo._WorldSimBackend.step_provinces(geo, pv_params)
	pv_params.clear()
	bundle["pv_mod_has"] = pv_mod_has
	bundle["pv_mod_struck"] = pv_mod_struck
	bundle["pv_mod_prod_mult"] = pv_mod_prod_mult
	bundle["pv_set_infra_mult"] = pv_set_infra_mult
	bundle["pv_set_pop"] = set_pop
	if pv_res.is_empty():
		bundle["set_inf_old"] = set_inf_old
		return false
	var cls_flat: PackedFloat64Array = pv_res.cls_flat
	var prod_flat: PackedFloat64Array = pv_res.prod_flat
	var prod_used: PackedByteArray = pv_res.prod_used
	var prod_nz_off: PackedInt32Array = pv_res.prod_nz_offsets
	var prod_nz_gi: PackedInt32Array = pv_res.prod_nz_gi
	if not gp_added_by_pidx.is_empty():
		var patch_keys: Array[int] = []
		var patch_si := {}
		for pidx_k in gp_added_by_pidx:
			var pidx_h: int = int(pidx_k)
			var si_h: int = pv_pidx_to_sidx[pidx_h]
			if si_h >= 0 and prod_used[si_h] == 0:
				patch_si[si_h] = pidx_h
				patch_keys.append(si_h)
		if not patch_keys.is_empty():
			patch_keys.sort()
			var has_csr: bool = gp_own_off.size() == n_pv + 1
			var new_p_off := PackedInt32Array()
			new_p_off.resize(n_settled + 1)
			var new_p_gi := PackedInt32Array()
			new_p_off[0] = 0
			var prev_si: int = -1
			var cursor: int = 0
			var delta: int = 0
			for si_p in patch_keys:
				for j_u in range(prev_si + 1, si_p):
					new_p_off[j_u + 1] = prod_nz_off[j_u + 1] + delta
				var b0: int = prod_nz_off[si_p]
				if b0 > cursor:
					new_p_gi.append_array(prod_nz_gi.slice(cursor, b0))
				var pidx_h: int = int(patch_si[si_p])
				prod_used[si_p] = 1
				var s_own_b: int = pidx_h * n_goods
				var p_b: int = si_p * n_goods
				if has_csr:
					for k_c in range(gp_own_off[pidx_h], gp_own_off[pidx_h + 1]):
						var gi_c: int = gp_own_gi[k_c]
						var gv_c: float = gp_flat_copy[s_own_b + gi_c]
						if gv_c != 0.0:
							prod_flat[p_b + gi_c] = gv_c
							new_p_gi.append(gi_c)
				else:
					for gi_c in n_goods:
						var gv_c: float = gp_flat_copy[s_own_b + gi_c]
						if gv_c != 0.0:
							prod_flat[p_b + gi_c] = gv_c
							new_p_gi.append(gi_c)
				new_p_off[si_p + 1] = new_p_gi.size()
				cursor = prod_nz_off[si_p + 1]
				delta = new_p_gi.size() - cursor
				prev_si = si_p
			for j_u in range(prev_si + 1, n_settled):
				new_p_off[j_u + 1] = prod_nz_off[j_u + 1] + delta
			if prod_nz_gi.size() > cursor:
				new_p_gi.append_array(prod_nz_gi.slice(cursor, prod_nz_gi.size()))
			prod_nz_off = new_p_off
			prod_nz_gi = new_p_gi
	var set_ptot: PackedFloat64Array = pv_res.set_prod_total
	var set_usage: PackedFloat64Array = pv_res.set_usage
	var set_infra: PackedFloat64Array = pv_res.set_infra
	var out_inf_old: PackedFloat64Array = pv_res.set_inf_old
	var set_acc: PackedFloat64Array = pv_res.set_access
	var set_slots: PackedInt32Array = pv_res.set_slots
	var set_smask: PackedByteArray = pv_res.set_state_mask
	var wild_slots: PackedInt32Array = pv_res.wild_slots
	var wild_smask: PackedByteArray = pv_res.wild_state_mask

	for si_u in unset_inf_old:
		var si_i: int = int(si_u)
		var io_new: float = out_inf_old[si_i]
		(set_v[si_i] as Dictionary)["infra_old"] = io_new
		set_inf_old[si_i] = io_new
	bundle["set_inf_old"] = set_inf_old

	var skip_pv_dict: bool = lazy_pv
	if skip_pv_dict:
		of_d["prod_flat"] = prod_flat
		of_d["prod_used"] = prod_used
		of_d["prod_nz_offsets"] = prod_nz_off
		of_d["prod_nz_gi"] = prod_nz_gi
		of_d["cls_flat"] = cls_flat
		of_d["native_prod_csr"] = true
		of_d["dirty_cls"] = true

	var wild_v: Array = bundle.wild_v
	var wild_vid: PackedStringArray = bundle.wild_vid
	var wild_pidx: PackedInt32Array = bundle.wild_pidx
	var wild_prev_slots: PackedInt32Array = bundle.wild_prev_slots
	var wild_prev_norm: PackedByteArray = bundle.wild_prev_norm
	var wild_prev_smask: PackedByteArray = bundle.wild_prev_smask
	var wild_gfixed: PackedByteArray = bundle.wild_gfixed
	bundle["wild_prev_slots"] = PackedInt32Array()
	bundle["wild_prev_norm"] = PackedByteArray()
	bundle["wild_prev_smask"] = PackedByteArray()
	bundle["wild_gfixed"] = PackedByteArray()
	for wi in n_wild:
		var wpidx: int = wild_pidx[wi]
		var v: Dictionary
		var v_loaded: bool = false
		if not skip_pv_dict or wild_gfixed[wi] == 0:
			v = wild_v[wi]
			v_loaded = true
			if _write_native_cls(cs, v, cls_flat, wpidx * n_cls, n_cls, cls_names, wild_gfixed[wi], skip_pv_dict):
				wild_gfixed[wi] = 1
		var sm_w: int = wild_smask[wi]
		if wild_prev_smask[wi] != sm_w:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			v["states"] = _Geo.decode_state_mask(sm_w)
			wild_prev_smask[wi] = sm_w
			wild_prev_norm[wi] = 1 if sm_w == 0 else 0
		var new_slots_w: int = wild_slots[wi]
		if wild_prev_slots[wi] != new_slots_w:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			v["slots"] = new_slots_w
			wild_prev_slots[wi] = new_slots_w
		if b_work[wpidx] == 1 or (not all_proj_done and not proj_done.has(wild_vid[wi])):
			ProvinceBuildings.season(gd, db, v if v_loaded else wild_v[wi])
	bundle["wild_prev_slots"] = wild_prev_slots
	bundle["wild_prev_norm"] = wild_prev_norm
	bundle["wild_prev_smask"] = wild_prev_smask
	bundle["wild_gfixed"] = wild_gfixed

	var set_vid: PackedStringArray = bundle.set_vid
	var set_pidx: PackedInt32Array = bundle.set_pidx
	var set_prev_infra: PackedFloat64Array = bundle.set_prev_infra
	var set_prev_acc: PackedFloat64Array = bundle.set_prev_acc
	var set_prev_usage: PackedFloat64Array = bundle.set_prev_usage
	var set_prev_ptot: PackedFloat64Array = bundle.set_prev_ptot
	var set_prev_slots: PackedInt32Array = bundle.set_prev_slots
	var set_prev_norm: PackedByteArray = bundle.set_prev_norm
	var set_prev_smask: PackedByteArray = bundle.set_prev_smask
	var set_gfixed: PackedByteArray = bundle.set_gfixed
	bundle["set_prev_infra"] = PackedFloat64Array()
	bundle["set_prev_acc"] = PackedFloat64Array()
	bundle["set_prev_usage"] = PackedFloat64Array()
	bundle["set_prev_ptot"] = PackedFloat64Array()
	bundle["set_prev_slots"] = PackedInt32Array()
	bundle["set_prev_norm"] = PackedByteArray()
	bundle["set_prev_smask"] = PackedByteArray()
	bundle["set_gfixed"] = PackedByteArray()
	var under_acc: Dictionary = {}
	for si in n_settled:
		var spidx: int = set_pidx[si]
		var v: Dictionary
		var v_loaded: bool = false
		if not skip_pv_dict:
			v = set_v[si]
			v_loaded = true
			if prod_used[si] == 1:
				var pv_d := {}
				var pbase: int = si * n_goods
				for k in range(prod_nz_off[si], prod_nz_off[si + 1]):
					var gi: int = prod_nz_gi[k]
					var gv: float = prod_flat[pbase + gi]
					if gv != 0.0:
						pv_d[gi_to_good[gi]] = gv
				v["production_value"] = pv_d
			else:
				v["production_value"] = v.own_value
		if not skip_pv_dict or set_gfixed[si] == 0:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			if _write_native_cls(cs, v, cls_flat, spidx * n_cls, n_cls, cls_names, set_gfixed[si], skip_pv_dict):
				set_gfixed[si] = 1
		var v_tot: float = set_ptot[si]
		if set_prev_ptot[si] != v_tot:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["production_total"] = v_tot
			set_prev_ptot[si] = v_tot
		var inf_v: float = set_infra[si]
		if set_prev_infra[si] != inf_v:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["infra"] = inf_v
			set_prev_infra[si] = inf_v
		var usg_v: float = set_usage[si]
		if set_prev_usage[si] != usg_v:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["usage"] = usg_v
			set_prev_usage[si] = usg_v
		var acc_v: float = set_acc[si]
		if set_prev_acc[si] != acc_v:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["access"] = acc_v
			set_prev_acc[si] = acc_v
		if acc_v < 1.0:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			under_acc[set_vid[si]] = v
		var sm_s: int = set_smask[si]
		if set_prev_smask[si] != sm_s:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["states"] = _Geo.decode_state_mask(sm_s)
			set_prev_smask[si] = sm_s
			set_prev_norm[si] = 1 if sm_s == 0 else 0
		var new_slots_s: int = set_slots[si]
		if set_prev_slots[si] != new_slots_s:
			if not v_loaded:
				v = set_v[si]
				v_loaded = true
			v["slots"] = new_slots_s
			set_prev_slots[si] = new_slots_s
		if b_work[spidx] == 1 or (not all_proj_done and not proj_done.has(set_vid[si])):
			ProvinceBuildings.season(gd, db, v if v_loaded else set_v[si])
	bundle["set_prev_infra"] = set_prev_infra
	bundle["set_prev_acc"] = set_prev_acc
	bundle["set_prev_usage"] = set_prev_usage
	bundle["set_prev_ptot"] = set_prev_ptot
	bundle["set_prev_slots"] = set_prev_slots
	bundle["set_prev_norm"] = set_prev_norm
	bundle["set_prev_smask"] = set_prev_smask
	bundle["set_gfixed"] = set_gfixed

	var db_id: int = db.get_instance_id()
	_Geo.under_access[db_id] = under_acc
	var reg_nz_goods: Array = bundle.sc_reg_nz_goods
	var r_off: PackedInt32Array = pv_res.reg_nz_offsets
	var r_gi: PackedInt32Array = pv_res.reg_nz_gi
	for ri in n_regs:
		var rnz: Array = reg_nz_goods[ri]
		rnz.clear()
		for k in range(r_off[ri], r_off[ri + 1]):
			rnz.append(r_gi[k])
	_Geo.econ_cache[db_id] = {
		"rid_to_ridx": bundle.rid_to_ridx,
		"n_goods": n_goods,
		"n_cls": n_cls,
		"reg_acc_goods": pv_res.reg_acc_goods,
		"reg_nz_goods": reg_nz_goods,
		"reg_lost_c": pv_res.reg_lost_c,
		"reg_wsum": pv_res.reg_wsum,
		"reg_asum": pv_res.reg_asum,
	}
	return true


## Seasonal solver helper `season_raw` for [Provinces].
static func season_raw(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> void:
	var bundle: Dictionary = _Geo.prov_meta_bundle(gd, db)
	var use_mod_flags: bool = bool(bundle.get("mod_flags_valid", false))
	bundle["mod_flags_valid"] = false
	var mod_flags: PackedByteArray = bundle.mod_flags
	var n_settled: int = int(bundle.n_settled)
	var n_wild: int = int(bundle.n_wild)
	var db_id: int = db.get_instance_id()
	var gm_bundle: Dictionary = _Geo.good_meta_map(gd)
	var good_gi: Dictionary = gm_bundle.good_gi
	var gi_to_good: PackedStringArray = gm_bundle.gi_to_good
	var gi_to_ci: PackedInt32Array = gm_bundle.gi_to_ci
	var cls_names: PackedStringArray = gm_bundle.cls_names
	var cls_kind: PackedInt32Array = gm_bundle.cls_kind
	var n_cls: int = cls_names.size()
	var n_goods: int = gi_to_good.size()
	var of_v: Variant = _Geo.own_flat_cache.get(db_id)
	var has_flat: bool = (
		of_v is Dictionary
		and bool((of_v as Dictionary).get("ready", false))
		and int((of_v as Dictionary).n_goods) == n_goods
		and int((of_v as Dictionary).n_pv) == (bundle.all_v as Array).size()
	)
	if has_flat and _Geo._WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _Geo._WorldSimBackend.pack_world_geo_cached(gd, db)
		if (
			not geo_bundle.is_empty()
			and int(geo_bundle.n_provs) == (bundle.all_v as Array).size()
			and int(geo_bundle.n_goods) == n_goods
			and int(geo_bundle.n_cls) == n_cls
			and int(geo_bundle.n_regs) == int(bundle.n_regs)
		):
			var of_d: Dictionary = of_v as Dictionary
			var ran_native: bool = season_native(gd, db, bundle, geo_bundle, of_d, use_mod_flags, lazy_pv)
			of_d["ready"] = false
			of_d["native_geo_ready"] = false
			if ran_native:
				return
	if (
		of_v is Dictionary
		and bool((of_v as Dictionary).get("native_own_csr", false))
		and bool((of_v as Dictionary).get("dirty_dicts", false))
	):
		_Geo.flush_values(db)
	var use_flat: bool = has_flat and not bool((of_v as Dictionary).get("native_own_csr", false))
	var own_flat: PackedFloat64Array = (of_v as Dictionary).flat if use_flat else PackedFloat64Array()
	var own_nz: Array = (of_v as Dictionary).nz if use_flat else []
	var prod_flat: PackedFloat64Array = (of_v as Dictionary).prod_flat if use_flat else PackedFloat64Array()
	var prod_nz: Array = (of_v as Dictionary).prod_nz if use_flat else []
	var prod_used: PackedByteArray = (of_v as Dictionary).prod_used if use_flat else PackedByteArray()
	if use_flat:
		(of_v as Dictionary)["prod_flat"] = PackedFloat64Array()
		(of_v as Dictionary)["prod_used"] = PackedByteArray()
	if of_v is Dictionary:
		(of_v as Dictionary)["ready"] = false
		(of_v as Dictionary)["native_geo_ready"] = false
	var gp_herb_out_gd: Dictionary = (
		GreatProjects.province_flow_maps(gd, db).herb_out if db.count(GreatProjects.TABLE) > 0 else {}
	)
	if not gp_herb_out_gd.is_empty() and use_flat:
		own_flat = own_flat.duplicate()
		var new_nz: Array = own_nz.duplicate()
		var vid_to_pidx_gd: Dictionary = bundle.vid_to_pidx
		var vid_to_sidx_gd: Dictionary = bundle.vid_to_sidx
		var all_v_gd: Array = bundle.all_v
		for vid_k in gp_herb_out_gd:
			var h_add: float = float(gp_herb_out_gd[vid_k])
			if h_add <= 0.0 or not vid_to_pidx_gd.has(vid_k):
				continue
			var pidx_h: int = int(vid_to_pidx_gd[vid_k])
			var gi_h: int = _Geo.gp_herb_gi(gd, db, all_v_gd[pidx_h], good_gi)
			if gi_h >= 0:
				var slot_h: int = pidx_h * n_goods + gi_h
				var prev_h: float = own_flat[slot_h]
				own_flat[slot_h] = prev_h + h_add
				if prev_h == 0.0:
					var dup_l: Array = (new_nz[pidx_h] as Array).duplicate()
					if not dup_l.has(gi_h):
						dup_l.append(gi_h)
					new_nz[pidx_h] = dup_l
				if vid_to_sidx_gd.has(vid_k):
					var si_h: int = int(vid_to_sidx_gd[vid_k])
					var p_base_h: int = si_h * n_goods
					var pnz_h: Array = prod_nz[si_h]
					if prod_used[si_h] == 0:
						prod_used[si_h] = 1
						var s_own_base_h: int = pidx_h * n_goods
						for ogi_v in new_nz[pidx_h] as Array:
							var ogi: int = int(ogi_v)
							var ogv: float = own_flat[s_own_base_h + ogi]
							if ogv != 0.0:
								prod_flat[p_base_h + ogi] = ogv
								pnz_h.append(ogi)
					else:
						var p_slot_h: int = p_base_h + gi_h
						if prod_flat[p_slot_h] == 0.0 and not pnz_h.has(gi_h):
							pnz_h.append(gi_h)
						prod_flat[p_slot_h] += h_add
		own_nz = new_nz
	var skip_pv_dict: bool = lazy_pv and use_flat
	if skip_pv_dict:
		(of_v as Dictionary)["dirty_cls"] = true

	var gathered: Array = []
	if not skip_pv_dict:
		gathered.resize(n_settled)
	var set_v: Array = bundle.set_v
	var set_pidx: PackedInt32Array = bundle.set_pidx
	var wd_rows: Array = _Geo.wild_direct_rows(gd, db, bundle)
	if use_flat:
		for row in wd_rows:
			var wpidx_r: int = int(row[3])
			var nz_w: Array = own_nz[wpidx_r]
			if nz_w.is_empty():
				continue
			var wv: Dictionary = row[0]
			var w_has_mods: bool = (
				(mod_flags[wpidx_r] == 1)
				if use_mod_flags
				else (wv.get("modifiers") is Array and not (wv.get("modifiers") as Array).is_empty())
			)
			var wm0: float = 1.0
			var wm1: float = 1.0
			var wm2: float = 1.0
			var wm3: float = 1.0
			if w_has_mods:
				wm0 = _Geo.mult_of(wv, "production", "herb")
				wm1 = _Geo.mult_of(wv, "production", "ore")
				wm2 = _Geo.mult_of(wv, "production", "beast")
				wm3 = _Geo.mult_of(wv, "production", "special")
			var w_base: int = wpidx_r * n_goods
			var t_sidx: PackedInt32Array = row[1]
			var t_sh: PackedFloat64Array = row[2]
			for ti in t_sidx.size():
				var si_t: int = t_sidx[ti]
				var sh_t: float = t_sh[ti]
				var p_base_t: int = si_t * n_goods
				var pnz_t: Array = prod_nz[si_t]
				if prod_used[si_t] == 0:
					prod_used[si_t] = 1
					var s_pidx: int = set_pidx[si_t]
					var s_own_base: int = s_pidx * n_goods
					for ogi_v in own_nz[s_pidx] as Array:
						var ogi: int = int(ogi_v)
						var ogv: float = own_flat[s_own_base + ogi]
						if ogv != 0.0:
							prod_flat[p_base_t + ogi] = ogv
							pnz_t.append(ogi)
				var dest: Dictionary = {}
				if not skip_pv_dict:
					var d_g: Variant = gathered[si_t]
					if d_g == null:
						dest = ((set_v[si_t] as Dictionary).own_value as Dictionary).duplicate()
						gathered[si_t] = dest
					else:
						dest = d_g as Dictionary
				for gi_v in nz_w:
					var gi_i: int = int(gi_v)
					var gv_w: float = own_flat[w_base + gi_i]
					if w_has_mods:
						gv_w *= _kind_mult(cls_kind[gi_to_ci[gi_i]], wm0, wm1, wm2, wm3)
					var add_v: float = gv_w * sh_t
					if add_v == 0.0:
						continue
					var p_slot: int = p_base_t + gi_i
					if prod_flat[p_slot] == 0.0:
						pnz_t.append(gi_i)
					prod_flat[p_slot] += add_v
					if not skip_pv_dict:
						var gs: String = gi_to_good[gi_i]
						dest[gs] = float(dest.get(gs, 0.0)) + add_v
	else:
		for row in wd_rows:
			var wv: Dictionary = row[0]
			var ov: Dictionary = wv.own_value
			if ov.is_empty():
				continue
			var mv_w: Variant = wv.get("modifiers")
			var src_w: Dictionary = (
				ov if (not (mv_w is Array) or (mv_w as Array).is_empty()) else _Geo.modified(gd, wv, ov)
			)
			var t_sidx: PackedInt32Array = row[1]
			var t_sh: PackedFloat64Array = row[2]
			for ti in t_sidx.size():
				var si: int = t_sidx[ti]
				var sh: float = t_sh[ti]
				var d: Variant = gathered[si]
				var dest: Dictionary = (
					((set_v[si] as Dictionary).own_value as Dictionary).duplicate() if d == null else (d as Dictionary)
				)
				if d == null:
					gathered[si] = dest
				for g in src_w:
					dest[g] = float(dest.get(g, 0.0)) + float(src_w[g]) * sh

	var cs: Dictionary = _cfg_for(gd)
	var inv_slot_pop_step: float = 1.0 / maxf(float(cs.get("slot_pop_step", 8.0)), 1e-9)
	var start_acc_min: float = float(cs.get("access", {}).get("start_access_min", 0.5))
	var strained_acc: float = float(cs.get("events", {}).get("strained_access", 0.7))
	_Geo.sync_bstats_packed(gd, db, bundle)
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_work: PackedByteArray = bundle.b_work
	var proj_done: Dictionary = ProvinceBuildings.proj_done_map(db)
	var all_proj_done: bool = proj_done.size() >= (bundle.all_v as Array).size()
	var cls_buf: PackedFloat64Array = bundle.sc_cls_buf
	bundle["sc_cls_buf"] = PackedFloat64Array()
	if cls_buf.size() != n_cls:
		cls_buf.resize(n_cls)
		cls_buf.fill(0.0)
	var n_regs: int = int(bundle.n_regs)
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var has_wars: bool = _fill_region_war_and_dloc(db, bundle)
	var war_ridx: PackedByteArray = bundle.sc_war_ridx
	var dl_has: PackedByteArray = bundle.sc_dl_has
	var dl_herb: PackedFloat64Array = bundle.sc_dl_herb
	var dl_ore: PackedFloat64Array = bundle.sc_dl_ore
	var dl_beast: PackedFloat64Array = bundle.sc_dl_beast
	var dl_spec: PackedFloat64Array = bundle.sc_dl_spec

	var reg_acc_goods: PackedFloat64Array = bundle.sc_reg_acc_goods
	bundle["sc_reg_acc_goods"] = PackedFloat64Array()
	var reg_nz_goods: Array = bundle.sc_reg_nz_goods
	if int(bundle.sc_n_goods) != n_goods or reg_acc_goods.size() != n_regs * n_goods:
		reg_acc_goods.resize(n_regs * n_goods)
		reg_acc_goods.fill(0.0)
		for ri_z in n_regs:
			(reg_nz_goods[ri_z] as Array).clear()
		bundle["sc_n_goods"] = n_goods
	else:
		for ri_z in n_regs:
			var rnz_z: Array = reg_nz_goods[ri_z]
			if not rnz_z.is_empty():
				var rb_z: int = ri_z * n_goods
				for gi_z in rnz_z:
					reg_acc_goods[rb_z + int(gi_z)] = 0.0
				rnz_z.clear()
	var reg_lost_c: PackedFloat64Array = bundle.sc_reg_lost_c
	bundle["sc_reg_lost_c"] = PackedFloat64Array()
	if int(bundle.sc_n_cls) != n_cls or reg_lost_c.size() != n_regs * n_cls:
		reg_lost_c.resize(n_regs * n_cls)
		bundle["sc_n_cls"] = n_cls
	reg_lost_c.fill(0.0)
	var reg_wsum: PackedFloat64Array = bundle.sc_reg_wsum
	var reg_asum: PackedFloat64Array = bundle.sc_reg_asum
	bundle["sc_reg_wsum"] = PackedFloat64Array()
	bundle["sc_reg_asum"] = PackedFloat64Array()
	reg_wsum.fill(0.0)
	reg_asum.fill(0.0)
	var econ_cache_ok: bool = true
	var under_acc: Dictionary = {}

	# 1. Wilderness provinces
	var wild_v: Array = bundle.wild_v
	var wild_vid: PackedStringArray = bundle.wild_vid
	var wild_base: PackedInt32Array = bundle.wild_base
	var wild_ridx: PackedInt32Array = bundle.wild_ridx
	var wild_pidx: PackedInt32Array = bundle.wild_pidx
	var wild_prev_slots: PackedInt32Array = bundle.wild_prev_slots
	var wild_prev_norm: PackedByteArray = bundle.wild_prev_norm
	var wild_gfixed: PackedByteArray = bundle.wild_gfixed
	bundle["wild_prev_slots"] = PackedInt32Array()
	bundle["wild_prev_norm"] = PackedByteArray()
	bundle["wild_gfixed"] = PackedByteArray()
	for wi in n_wild:
		var wpidx: int = wild_pidx[wi]
		var standing: int = b_standing[wpidx]
		var any_pb_work: bool = b_work[wpidx] == 1
		var has_mods: bool
		var mods: Variant = null
		var v: Dictionary
		var v_loaded: bool = false
		if use_mod_flags:
			has_mods = mod_flags[wpidx] == 1
			if has_mods:
				v = wild_v[wi]
				v_loaded = true
				mods = v.get("modifiers")
		else:
			v = wild_v[wi]
			v_loaded = true
			mods = v.get("modifiers")
			has_mods = mods is Array and not (mods as Array).is_empty()
		if use_flat:
			var nz_w_l: Array = own_nz[wpidx]
			if not skip_pv_dict or (wild_gfixed[wi] == 0 and not nz_w_l.is_empty()):
				if not v_loaded:
					v = wild_v[wi]
					v_loaded = true
				if nz_w_l.is_empty():
					if not (v.production_class as Dictionary).is_empty():
						(v.production_class as Dictionary).clear()
						v["potential"] = v.production_class
					if wild_gfixed[wi] == 0:
						if not bool(v.goods_fixed):
							_Geo.fix_goods(cs, v, {})
						if bool(v.goods_fixed):
							wild_gfixed[wi] = 1
				elif not skip_pv_dict or not bool(v.goods_fixed):
					var w_base_l: int = wpidx * n_goods
					for gi_wv in nz_w_l:
						var gi_w: int = int(gi_wv)
						var gv_wl: float = own_flat[w_base_l + gi_w]
						if gv_wl != 0.0:
							cls_buf[gi_to_ci[gi_w]] += gv_wl
					var by_class_w: Dictionary = v.production_class as Dictionary
					_drain_cls_to_dict(cls_buf, cls_names, n_cls, by_class_w)
					cls_buf.fill(0.0)
					v["potential"] = by_class_w
					if wild_gfixed[wi] == 0:
						if not bool(v.goods_fixed):
							_Geo.fix_goods(cs, v, by_class_w)
						if bool(v.goods_fixed):
							wild_gfixed[wi] = 1
				elif bool(v.goods_fixed):
					wild_gfixed[wi] = 1
		else:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			var ov_v: Dictionary = v.own_value
			if ov_v.is_empty():
				if not (v.production_class as Dictionary).is_empty():
					v["production_class"] = {}
					v["potential"] = {}
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, {})
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
			else:
				for g in ov_v:
					var gv: float = float(ov_v[g])
					if gv == 0.0:
						continue
					var gi_v: Variant = good_gi.get(g)
					var gi: int
					if gi_v != null:
						gi = int(gi_v)
					else:
						gi = _Geo.register_good(gd, gm_bundle, str(g))
						gi_to_ci = gm_bundle.gi_to_ci
						cls_names = gm_bundle.cls_names
						cls_kind = gm_bundle.cls_kind
						if cls_names.size() > n_cls:
							n_cls = cls_names.size()
							cls_buf.resize(n_cls)
						econ_cache_ok = false
					cls_buf[gi_to_ci[gi]] += gv
				var by_class_w: Dictionary = v.production_class as Dictionary
				_drain_cls_to_dict(cls_buf, cls_names, n_cls, by_class_w)
				cls_buf.fill(0.0)
				v["potential"] = by_class_w
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
		var ridx: int = wild_ridx[wi]
		wild_prev_norm[wi] = _apply_state(
			wild_v,
			wi,
			v_loaded,
			v,
			wild_prev_norm[wi],
			false,
			has_mods,
			mods,
			has_wars and ridx >= 0 and war_ridx[ridx] == 1
		)
		var new_slots_w: int = maxi(wild_base[wi], standing)
		if wild_prev_slots[wi] != new_slots_w:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			v["slots"] = new_slots_w
			wild_prev_slots[wi] = new_slots_w
		if any_pb_work or (not all_proj_done and not proj_done.has(wild_vid[wi])):
			ProvinceBuildings.season(gd, db, v if v_loaded else wild_v[wi])
	bundle["wild_prev_slots"] = wild_prev_slots
	bundle["wild_prev_norm"] = wild_prev_norm
	bundle["wild_gfixed"] = wild_gfixed

	# 2. Settlement provinces
	var set_vid: PackedStringArray = bundle.set_vid
	var set_base: PackedInt32Array = bundle.set_base
	var set_land: PackedFloat64Array = bundle.set_land
	var set_ridx: PackedInt32Array = bundle.set_ridx
	var set_inf_old: PackedFloat64Array = bundle.set_inf_old
	var set_prev_infra: PackedFloat64Array = bundle.set_prev_infra
	var set_prev_acc: PackedFloat64Array = bundle.set_prev_acc
	var set_prev_usage: PackedFloat64Array = bundle.set_prev_usage
	var set_prev_ptot: PackedFloat64Array = bundle.set_prev_ptot
	var set_prev_slots: PackedInt32Array = bundle.set_prev_slots
	var set_prev_norm: PackedByteArray = bundle.set_prev_norm
	var set_gfixed: PackedByteArray = bundle.set_gfixed
	bundle["set_inf_old"] = PackedFloat64Array()
	bundle["set_prev_infra"] = PackedFloat64Array()
	bundle["set_prev_acc"] = PackedFloat64Array()
	bundle["set_prev_usage"] = PackedFloat64Array()
	bundle["set_prev_ptot"] = PackedFloat64Array()
	bundle["set_prev_slots"] = PackedInt32Array()
	bundle["set_prev_norm"] = PackedByteArray()
	bundle["set_gfixed"] = PackedByteArray()
	for si in n_settled:
		var v: Dictionary = set_v[si]
		var vid: String = set_vid[si]
		var ridx: int = set_ridx[si]
		var spidx: int = set_pidx[si]
		var standing: int = b_standing[spidx]
		var built_infra: float = b_infra[spidx]
		var any_pb_work: bool = b_work[spidx] == 1
		var mods: Variant = null
		var has_mods: bool = (mod_flags[spidx] == 1) if use_mod_flags else false
		if use_mod_flags:
			if has_mods:
				mods = v.get("modifiers")
		else:
			mods = v.get("modifiers")
			has_mods = mods is Array and not (mods as Array).is_empty()
		var prod: Dictionary
		if not skip_pv_dict:
			var gath: Variant = gathered[si]
			var base_prod: Dictionary = (v.own_value as Dictionary) if gath == null else (gath as Dictionary)
			if not gp_herb_out_gd.is_empty() and gp_herb_out_gd.has(vid) and float(gp_herb_out_gd[vid]) > 0.0:
				var gp_g: String = _Geo.gp_herb_good(gd, db, v)
				var overlay: Dictionary = base_prod.duplicate()
				overlay[gp_g] = float(overlay.get(gp_g, 0.0)) + float(gp_herb_out_gd[vid])
				base_prod = overlay
			prod = _Geo.modified(gd, v, base_prod) if has_mods else base_prod
			v["production_value"] = prod
		var rg_base: int = ridx * n_goods
		var do_econ: bool = econ_cache_ok and ridx >= 0
		var reg_nz_r: Array = reg_nz_goods[ridx] if do_econ else []
		var use_p_flat: bool = false
		if use_flat:
			use_p_flat = prod_used[si] == 1
			var sm0: float = 1.0
			var sm1: float = 1.0
			var sm2: float = 1.0
			var sm3: float = 1.0
			if has_mods:
				sm0 = _Geo.mult_of(v, "production", "herb")
				sm1 = _Geo.mult_of(v, "production", "ore")
				sm2 = _Geo.mult_of(v, "production", "beast")
				sm3 = _Geo.mult_of(v, "production", "special")
			var copy_own_to_prod: bool = has_mods and not use_p_flat
			if copy_own_to_prod:
				prod_used[si] = 1
				use_p_flat = true
			var src_nz: Array = (
				(own_nz[spidx] as Array) if (copy_own_to_prod or not use_p_flat) else (prod_nz[si] as Array)
			)
			var src_base: int = (spidx * n_goods) if (copy_own_to_prod or not use_p_flat) else (si * n_goods)
			var src_arr: PackedFloat64Array = own_flat if (copy_own_to_prod or not use_p_flat) else prod_flat
			var p_base_m: int = si * n_goods
			var pnz_m: Array = prod_nz[si]
			for gi_sv in src_nz:
				var gi: int = int(gi_sv)
				var ci_s: int = gi_to_ci[gi]
				var gv: float = src_arr[src_base + gi]
				if has_mods:
					gv *= _kind_mult(cls_kind[ci_s], sm0, sm1, sm2, sm3)
					prod_flat[p_base_m + gi] = gv
					if copy_own_to_prod:
						pnz_m.append(gi)
				if gv != 0.0:
					cls_buf[ci_s] += gv
					if do_econ:
						var rsl: int = rg_base + gi
						if reg_acc_goods[rsl] == 0.0:
							reg_nz_r.append(gi)
						reg_acc_goods[rsl] += gv
		else:
			for g in prod:
				var gv: float = float(prod[g])
				if gv == 0.0:
					continue
				var gi_v: Variant = good_gi.get(g)
				var gi: int
				if gi_v != null:
					gi = int(gi_v)
				else:
					gi = _Geo.register_good(gd, gm_bundle, str(g))
					gi_to_ci = gm_bundle.gi_to_ci
					cls_names = gm_bundle.cls_names
					cls_kind = gm_bundle.cls_kind
					if cls_names.size() > n_cls:
						n_cls = cls_names.size()
						cls_buf.resize(n_cls)
					econ_cache_ok = false
					do_econ = false
				cls_buf[gi_to_ci[gi]] += gv
				if do_econ:
					var rsl: int = rg_base + gi
					if reg_acc_goods[rsl] == 0.0:
						reg_nz_r.append(gi)
					reg_acc_goods[rsl] += gv
		var v_herb: float = 0.0
		var v_ore: float = 0.0
		var v_beast: float = 0.0
		var v_spec: float = 0.0
		var write_cls: bool = not (skip_pv_dict and set_gfixed[si] == 1)
		var by_class: Dictionary = (v.production_class as Dictionary) if write_cls else {}
		if write_cls:
			by_class.clear()
		for ci in n_cls:
			var cv: float = cls_buf[ci]
			if cv == 0.0:
				continue
			cls_buf[ci] = 0.0
			if write_cls:
				by_class[cls_names[ci]] = cv
			var ki: int = cls_kind[ci]
			if ki == 0:
				v_herb += cv
			elif ki == 1:
				v_ore += cv
			elif ki == 2:
				v_beast += cv
			elif ki == 3:
				v_spec += cv
		if write_cls:
			v["potential"] = by_class
			if set_gfixed[si] == 0:
				if not bool(v.goods_fixed):
					_Geo.fix_goods(cs, v, by_class)
				if bool(v.goods_fixed):
					set_gfixed[si] = 1
		var pop_v: float = float(v.population)
		var extra: int = int(floor(pop_v * inv_slot_pop_step))
		var land: float = set_land[si]
		var v_tot: float = v_herb + v_ore + v_beast + v_spec
		if set_prev_ptot[si] != v_tot:
			v["production_total"] = v_tot
			set_prev_ptot[si] = v_tot
		var usage: float = (
			(
				absf(v_herb - dl_herb[ridx] * pop_v)
				+ absf(v_ore - dl_ore[ridx] * pop_v)
				+ absf(v_beast - dl_beast[ridx] * pop_v)
				+ absf(v_spec - dl_spec[ridx] * pop_v)
			)
			if (ridx >= 0 and dl_has[ridx] == 1)
			else v_tot
		)
		var inf_old: float = set_inf_old[si]
		if inf_old < 0.0:
			inf_old = float(v.get("infra_old", -1.0))
			if inf_old < 0.0:
				inf_old = maxf(0.0, start_acc_min * v_tot - (land + built_infra))
				v["infra_old"] = inf_old
			set_inf_old[si] = inf_old
		var infra: float = (land + built_infra + inf_old) * (_Geo.mult_of(v, "infra", "") if has_mods else 1.0)
		var acc_v: float = 1.0 if usage <= infra else infra / usage
		if set_prev_infra[si] != infra:
			v["infra"] = infra
			set_prev_infra[si] = infra
		if set_prev_usage[si] != usage:
			v["usage"] = usage
			set_prev_usage[si] = usage
		if set_prev_acc[si] != acc_v:
			v["access"] = acc_v
			set_prev_acc[si] = acc_v
		if acc_v < 1.0:
			under_acc[vid] = v
		if do_econ:
			reg_wsum[ridx] += v_tot
			reg_asum[ridx] += v_tot * acc_v
			if acc_v < 1.0:
				var loss: float = 1.0 - acc_v
				var rc_base: int = ridx * n_cls
				if use_flat:
					var nz_sl: Array = (prod_nz[si] as Array) if use_p_flat else (own_nz[spidx] as Array)
					var s_base_l: int = (si * n_goods) if use_p_flat else (spidx * n_goods)
					var src_fl: PackedFloat64Array = prod_flat if use_p_flat else own_flat
					for gi_lv in nz_sl:
						var gi_l: int = int(gi_lv)
						var gv: float = src_fl[s_base_l + gi_l]
						if gv != 0.0:
							var dv: float = gv * loss
							reg_acc_goods[rg_base + gi_l] -= dv
							reg_lost_c[rc_base + gi_to_ci[gi_l]] += dv
				else:
					for g in prod:
						var gv: float = float(prod[g])
						if gv != 0.0:
							var gi_l: int = int(good_gi[g])
							var dv: float = gv * loss
							reg_acc_goods[rg_base + gi_l] -= dv
							reg_lost_c[rc_base + gi_to_ci[gi_l]] += dv
		set_prev_norm[si] = _apply_state(
			set_v,
			si,
			true,
			v,
			set_prev_norm[si],
			acc_v < strained_acc,
			has_mods,
			mods,
			has_wars and ridx >= 0 and war_ridx[ridx] == 1
		)
		var new_slots: int = maxi(set_base[si] + extra, standing)
		if set_prev_slots[si] != new_slots:
			v["slots"] = new_slots
			set_prev_slots[si] = new_slots
		if any_pb_work or (not all_proj_done and not proj_done.has(vid)):
			ProvinceBuildings.season(gd, db, v)

	bundle["set_inf_old"] = set_inf_old
	bundle["set_prev_infra"] = set_prev_infra
	bundle["set_prev_acc"] = set_prev_acc
	bundle["set_prev_usage"] = set_prev_usage
	bundle["set_prev_ptot"] = set_prev_ptot
	bundle["set_prev_slots"] = set_prev_slots
	bundle["set_prev_norm"] = set_prev_norm
	bundle["set_gfixed"] = set_gfixed
	bundle["sc_cls_buf"] = cls_buf
	bundle["sc_reg_acc_goods"] = reg_acc_goods
	bundle["sc_reg_lost_c"] = reg_lost_c
	bundle["sc_reg_wsum"] = reg_wsum
	bundle["sc_reg_asum"] = reg_asum
	if use_flat:
		(of_v as Dictionary)["prod_flat"] = prod_flat
		(of_v as Dictionary)["prod_used"] = prod_used

	_Geo.under_access[db_id] = under_acc
	if econ_cache_ok:
		_Geo.econ_cache[db_id] = {
			"rid_to_ridx": rid_to_ridx,
			"n_goods": n_goods,
			"n_cls": n_cls,
			"reg_acc_goods": reg_acc_goods,
			"reg_nz_goods": reg_nz_goods,
			"reg_lost_c": reg_lost_c,
			"reg_wsum": reg_wsum,
			"reg_asum": reg_asum,
		}
	else:
		_Geo.econ_cache.erase(db_id)
