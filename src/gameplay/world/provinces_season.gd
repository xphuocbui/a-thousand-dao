extends RefCounted
## Seasonal F1-F6 production, wilderness propagation, building effects, and infrastructure
## solver (`season`, native and GDScript paths) for [Provinces].

const _Geo := preload("res://src/gameplay/world/provinces_geo.gd")
const _Events := preload("res://src/gameplay/world/provinces_events.gd")

## One season (rule 13 steps 3 and 5 in shadow): F2 and F4 production per province from MapProduction's own values,
## F1 goods (fixed at the first season), F5 slots. Returns nothing; the records carry the contract.
static func season(gd: GameData, db: WorldDB, season_i: int = -1, year: int = 0, lazy_pv: bool = false) -> void:
	if db.count(_Geo.TABLE) == 0:
		return
	if season_i >= 0:
		_Events.events(gd, db, year, season_i, lazy_pv)   # Stage 7: modifiers age, new shocks strike
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			GreatProjects.season_step(gd, db, year, season_i)   # S6 step 1: sparse Great Projects tick (native & GDScript parity)
	if season_i == 0:
		_Events.yearly(gd, db)   # rule 13 step 2: population + region pop_units, once a year in Spring (Stage 5)
	elif season_i < 0:
		_Geo.region_pop(db)
	else:
		# Population only changes in Spring (season_i == 0); recompute only if any region lacks pop_units yet.
		var b_pop: Dictionary = _Geo.prov_meta_bundle(gd, db)
		if not bool(b_pop.get("pop_units_ready", false)):
			var need_pop: bool = false
			for r in b_pop.reg_recs:
				if not (r as Dictionary).has("pop_units"):
					need_pop = true
					break
			if need_pop:
				_Geo.region_pop(db)
			b_pop["pop_units_ready"] = true
	season_raw(gd, db, lazy_pv)
	ProvinceBuildings.tally_halls(gd, db, lazy_pv)   # Stage 4: the halls' totals for the hooks

## Seasonal solver helper `season_native` for [Provinces].
static func season_native(
		gd: GameData,
		db: WorldDB,
		bundle: Dictionary,
		geo_bundle: Dictionary,
		of_d: Dictionary,
		use_mod_flags: bool,
		lazy_pv: bool) -> bool:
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

	var cs: Dictionary = _Geo.cfg(gd)
	_Geo.sync_bstats_packed(gd, db, bundle)
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_work: PackedByteArray = bundle.b_work
	var proj_done: Dictionary = ProvinceBuildings.proj_done_map(db)
	var all_proj_done: bool = proj_done.size() >= n_pv

	# Reset only previously-dirty modifier slots in O(active_mods).
	var pv_mod_has: PackedByteArray = bundle.pv_mod_has
	var pv_mod_struck: PackedByteArray = bundle.pv_mod_struck
	var pv_mod_prod_mult: PackedFloat64Array = bundle.pv_mod_prod_mult
	var pv_set_infra_mult: PackedFloat64Array = bundle.pv_set_infra_mult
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

	if use_mod_flags and bool(bundle.get("ev_native_seeded", false)):
		for pi_v in bundle.mod_active_list as Array:
			var pi: int = int(pi_v)
			var v: Dictionary = all_v[pi]
			var mods_v: Variant = v.get("modifiers")
			if mods_v is Array and not (mods_v as Array).is_empty():
				pv_mod_has[pi] = 1
				var mb: int = pi * 4
				pv_mod_prod_mult[mb] = _Geo.mult_of(v, "production", "herb")
				pv_mod_prod_mult[mb + 1] = _Geo.mult_of(v, "production", "ore")
				pv_mod_prod_mult[mb + 2] = _Geo.mult_of(v, "production", "beast")
				pv_mod_prod_mult[mb + 3] = _Geo.mult_of(v, "production", "special")
				for m in mods_v as Array:
					if str((m as Dictionary).get("event", "")) != "":
						pv_mod_struck[pi] = 1
						break
				var si_m: int = pv_pidx_to_sidx[pi]
				if si_m >= 0:
					pv_set_infra_mult[si_m] = _Geo.mult_of(v, "infra", "")
				dirty_pidx.append(pi)
	else:
		for pi in n_pv:
			var v: Dictionary = all_v[pi]
			var mods_v: Variant = v.get("modifiers")
			if mods_v is Array and not (mods_v as Array).is_empty():
				pv_mod_has[pi] = 1
				var mb: int = pi * 4
				pv_mod_prod_mult[mb] = _Geo.mult_of(v, "production", "herb")
				pv_mod_prod_mult[mb + 1] = _Geo.mult_of(v, "production", "ore")
				pv_mod_prod_mult[mb + 2] = _Geo.mult_of(v, "production", "beast")
				pv_mod_prod_mult[mb + 3] = _Geo.mult_of(v, "production", "special")
				for m in mods_v as Array:
					if str((m as Dictionary).get("event", "")) != "":
						pv_mod_struck[pi] = 1
						break
				var si_m: int = pv_pidx_to_sidx[pi]
				if si_m >= 0:
					pv_set_infra_mult[si_m] = _Geo.mult_of(v, "infra", "")
				dirty_pidx.append(pi)

	# Per-region war status and d_loc/pop_units (~40 regions).
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var war_ridx: PackedByteArray = bundle.sc_war_ridx
	var dl_has: PackedByteArray = bundle.sc_dl_has
	var dl_herb: PackedFloat64Array = bundle.sc_dl_herb
	var dl_ore: PackedFloat64Array = bundle.sc_dl_ore
	var dl_beast: PackedFloat64Array = bundle.sc_dl_beast
	var dl_spec: PackedFloat64Array = bundle.sc_dl_spec
	war_ridx.fill(0)
	dl_has.fill(0)
	var reg_recs: Array = bundle.reg_recs
	if reg_recs.size() == n_regs and db.count("regions") == n_regs:
		for ridx in n_regs:
			var r: Dictionary = reg_recs[ridx]
			var hs: String = str(r.get("holder", ""))
			if hs != "":
				var srec: Dictionary = db.get_record("sects", hs)
				if not srec.is_empty():
					var wv_s: Variant = srec.get("wars")
					if wv_s is Array and not (wv_s as Array).is_empty():
						war_ridx[ridx] = 1
			var need_v: Variant = r.get("d_loc")
			if need_v is Dictionary and not (need_v as Dictionary).is_empty():
				var need: Dictionary = need_v as Dictionary
				var inv_pu: float = 1.0 / maxf(float(r.get("pop_units", 0.0)), 1e-9)
				dl_has[ridx] = 1
				dl_herb[ridx] = inv_pu * float(need.get("herb", 0.0))
				dl_ore[ridx] = inv_pu * float(need.get("ore", 0.0))
				dl_beast[ridx] = inv_pu * float(need.get("beast", 0.0))
				dl_spec[ridx] = inv_pu * float(need.get("special", 0.0))
	else:
		for r in db.all("regions"):
			var ridx_v: Variant = rid_to_ridx.get(str(r.id))
			if ridx_v == null:
				continue
			var ridx: int = int(ridx_v)
			var hs: String = str(r.get("holder", ""))
			if hs != "":
				var srec: Dictionary = db.get_record("sects", hs)
				if not srec.is_empty():
					var wv_s: Variant = srec.get("wars")
					if wv_s is Array and not (wv_s as Array).is_empty():
						war_ridx[ridx] = 1
			var need_v: Variant = r.get("d_loc")
			if need_v is Dictionary and not (need_v as Dictionary).is_empty():
				var need: Dictionary = need_v as Dictionary
				var inv_pu: float = 1.0 / maxf(float(r.get("pop_units", 0.0)), 1e-9)
				dl_has[ridx] = 1
				dl_herb[ridx] = inv_pu * float(need.get("herb", 0.0))
				dl_ore[ridx] = inv_pu * float(need.get("ore", 0.0))
				dl_beast[ridx] = inv_pu * float(need.get("beast", 0.0))
				dl_spec[ridx] = inv_pu * float(need.get("special", 0.0))

	var set_v: Array = bundle.set_v
	var set_pop: PackedFloat64Array = bundle.pv_set_pop
	var set_inf_old: PackedFloat64Array = bundle.set_inf_old
	var unset_inf_old: Array = []
	for si in n_settled:
		var v: Dictionary = set_v[si]
		set_pop[si] = float(v.population)
		if set_inf_old[si] < 0.0:
			var io_v: float = float(v.get("infra_old", -1.0))
			if io_v < 0.0:
				unset_inf_old.append(si)
			else:
				set_inf_old[si] = io_v

	var pv_params := {
		"prov_mod_prod_mult": pv_mod_prod_mult,
		"prov_mod_has": pv_mod_has,
		"prov_mod_struck": pv_mod_struck,
		"set_mod_infra_mult": pv_set_infra_mult,
		"reg_war": war_ridx,
		"reg_dl_has": dl_has,
		"reg_dl_herb": dl_herb,
		"reg_dl_ore": dl_ore,
		"reg_dl_beast": dl_beast,
		"reg_dl_spec": dl_spec,
		"set_pop": set_pop,
		"set_inf_old": set_inf_old,
		"b_standing": b_standing,
		"b_infra": b_infra,
	}
	var use_zero_copy: bool = bool(of_d.get("native_geo_ready", false)) and int(of_d.get("geo_id", 0)) == geo.get_instance_id()
	var gp_herb_out: Dictionary = GreatProjects.province_flow_maps(gd, db).herb_out if db.count(GreatProjects.TABLE) > 0 else {}
	if not gp_herb_out.is_empty():
		# Inject `linh_dien` permanent `out[gp, herb]` into a scratch copy of `own_flat` so native & GDScript match identically.
		var flat_copy: PackedFloat64Array = (of_d.flat as PackedFloat64Array).duplicate()
		var good_gi_n: Dictionary = geo_bundle.good_gi
		var vid_to_pidx_n: Dictionary = bundle.vid_to_pidx
		var added_by_pidx := {}
		for vid_k in gp_herb_out.keys():
			var h_add: float = float(gp_herb_out[vid_k])
			if h_add <= 0.0 or not vid_to_pidx_n.has(vid_k):
				continue
			var pidx_h: int = int(vid_to_pidx_n[vid_k])
			var gi_h: int = _Geo.gp_herb_gi(gd, db, all_v[pidx_h], good_gi_n)
			if gi_h >= 0:
				flat_copy[pidx_h * n_goods + gi_h] += h_add
				added_by_pidx[pidx_h] = gi_h
		pv_params["own_flat"] = flat_copy
		if bool(of_d.get("native_own_csr", false)):
			var old_off: PackedInt32Array = of_d.own_nz_offsets
			var old_gi: PackedInt32Array = of_d.own_nz_gi
			var new_off := PackedInt32Array(); new_off.resize(n_pv + 1)
			var new_gi := PackedInt32Array()
			new_off[0] = 0
			for pi_c in n_pv:
				var o0: int = old_off[pi_c]
				var o1: int = old_off[pi_c + 1]
				var need_g: int = int(added_by_pidx.get(pi_c, -1))
				var seen_g: bool = need_g < 0
				for k_c in range(o0, o1):
					var g_c: int = old_gi[k_c]
					new_gi.append(g_c)
					if g_c == need_g:
						seen_g = true
				if not seen_g:
					new_gi.append(need_g)
				new_off[pi_c + 1] = new_gi.size()
			pv_params["own_nz_offsets"] = new_off
			pv_params["own_nz_gi"] = new_gi
	elif not use_zero_copy:
		pv_params["own_flat"] = of_d.flat
		if bool(of_d.get("native_own_csr", false)):
			pv_params["own_nz_offsets"] = of_d.own_nz_offsets
			pv_params["own_nz_gi"] = of_d.own_nz_gi

	var pv_res: Dictionary = _Geo._WorldSimBackend.step_provinces(geo, pv_params)
	if pv_res.is_empty():
		return false

	var cls_flat: PackedFloat64Array = pv_res.cls_flat
	var prod_flat: PackedFloat64Array = pv_res.prod_flat
	var prod_used: PackedByteArray = pv_res.prod_used
	var prod_nz_off: PackedInt32Array = pv_res.prod_nz_offsets
	var prod_nz_gi: PackedInt32Array = pv_res.prod_nz_gi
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

	var skip_pv_dict: bool = lazy_pv
	if skip_pv_dict:
		of_d["prod_flat"] = prod_flat
		of_d["prod_used"] = prod_used
		of_d["prod_nz_offsets"] = prod_nz_off
		of_d["prod_nz_gi"] = prod_nz_gi
		of_d["cls_flat"] = cls_flat
		of_d["native_prod_csr"] = true
		of_d["dirty_cls"] = true

	# 1. Wilderness provinces sparse write-back.
	var wild_v: Array = bundle.wild_v
	var wild_vid: PackedStringArray = bundle.wild_vid
	var wild_pidx: PackedInt32Array = bundle.wild_pidx
	var wild_prev_slots: PackedInt32Array = bundle.wild_prev_slots
	var wild_prev_norm: PackedByteArray = bundle.wild_prev_norm
	var wild_prev_smask: PackedByteArray = bundle.wild_prev_smask
	var wild_gfixed: PackedByteArray = bundle.wild_gfixed
	for wi in n_wild:
		var wpidx: int = wild_pidx[wi]
		var v: Dictionary
		var v_loaded: bool = false
		if not skip_pv_dict or wild_gfixed[wi] == 0:
			v = wild_v[wi]
			v_loaded = true
			var need_w_cls: bool = not skip_pv_dict or not bool(v.goods_fixed)
			if need_w_cls:
				var by_class_w: Dictionary = v.production_class as Dictionary
				by_class_w.clear()
				var cbase_w: int = wpidx * n_cls
				for ci in n_cls:
					var cv: float = cls_flat[cbase_w + ci]
					if cv != 0.0:
						by_class_w[cls_names[ci]] = cv
				v["potential"] = by_class_w
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
			elif bool(v.goods_fixed):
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
			if not v_loaded:
				v = wild_v[wi]
			ProvinceBuildings.season(gd, db, v)

	# 2. Settlement provinces sparse write-back.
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
				var po0: int = prod_nz_off[si]
				var po1: int = prod_nz_off[si + 1]
				for k in range(po0, po1):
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
			var need_s_cls: bool = not skip_pv_dict or not bool(v.goods_fixed)
			if need_s_cls:
				var by_class_s: Dictionary = v.production_class as Dictionary
				by_class_s.clear()
				var cbase_s: int = spidx * n_cls
				for ci in n_cls:
					var cv: float = cls_flat[cbase_s + ci]
					if cv != 0.0:
						by_class_s[cls_names[ci]] = cv
				v["potential"] = by_class_s
				if set_gfixed[si] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, by_class_s)
					if bool(v.goods_fixed):
						set_gfixed[si] = 1
			elif bool(v.goods_fixed):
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
			if not v_loaded:
				v = set_v[si]
			ProvinceBuildings.season(gd, db, v)

	var db_id: int = db.get_instance_id()
	_Geo.under_access[db_id] = under_acc
	var reg_nz_goods: Array = bundle.sc_reg_nz_goods
	var r_off: PackedInt32Array = pv_res.reg_nz_offsets
	var r_gi: PackedInt32Array = pv_res.reg_nz_gi
	for ri in n_regs:
		var rnz: Array = reg_nz_goods[ri]
		rnz.clear()
		var ro0: int = r_off[ri]
		var ro1: int = r_off[ri + 1]
		for k in range(ro0, ro1):
			rnz.append(r_gi[k])
	_Geo.econ_cache[db_id] = {
		"rid_to_ridx": rid_to_ridx,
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
	var has_flat: bool = of_v is Dictionary and bool((of_v as Dictionary).get("ready", false)) and int((of_v as Dictionary).n_goods) == n_goods and int((of_v as Dictionary).n_pv) == (bundle.all_v as Array).size()
	if has_flat and _Geo._WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _Geo._WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty() and int(geo_bundle.n_provs) == (bundle.all_v as Array).size() \
				and int(geo_bundle.n_goods) == n_goods and int(geo_bundle.n_cls) == n_cls \
				and int(geo_bundle.n_regs) == int(bundle.n_regs):
			var of_d: Dictionary = of_v as Dictionary
			var ran_native: bool = season_native(gd, db, bundle, geo_bundle, of_d, use_mod_flags, lazy_pv)
			of_d["ready"] = false
			of_d["native_geo_ready"] = false
			if ran_native:
				return
	if of_v is Dictionary and bool((of_v as Dictionary).get("native_own_csr", false)) and bool((of_v as Dictionary).get("dirty_dicts", false)):
		_Geo.flush_values(db)
	var use_flat: bool = has_flat and not bool((of_v as Dictionary).get("native_own_csr", false))
	var own_flat: PackedFloat64Array = (of_v as Dictionary).flat if use_flat else PackedFloat64Array()
	var own_nz: Array = (of_v as Dictionary).nz if use_flat else []
	var prod_flat: PackedFloat64Array = (of_v as Dictionary).prod_flat if use_flat else PackedFloat64Array()
	var prod_nz: Array = (of_v as Dictionary).prod_nz if use_flat else []
	var prod_used: PackedByteArray = (of_v as Dictionary).prod_used if use_flat else PackedByteArray()
	if of_v is Dictionary:
		(of_v as Dictionary)["ready"] = false
		(of_v as Dictionary)["native_geo_ready"] = false
	var gp_herb_out_gd: Dictionary = GreatProjects.province_flow_maps(gd, db).herb_out if db.count(GreatProjects.TABLE) > 0 else {}
	if not gp_herb_out_gd.is_empty() and use_flat:
		# Inject `linh_dien` permanent `out[gp, herb]` into scratch copy of `own_flat`/`own_nz` for exact parity with native.
		own_flat = own_flat.duplicate()
		var new_nz: Array = []
		new_nz.resize(own_nz.size())
		for pi_n in own_nz.size():
			new_nz[pi_n] = own_nz[pi_n]
		var vid_to_pidx_gd: Dictionary = bundle.vid_to_pidx
		var all_v_gd: Array = bundle.all_v
		for vid_k in gp_herb_out_gd.keys():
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
			var w_has_mods: bool
			var wm0: float = 1.0; var wm1: float = 1.0; var wm2: float = 1.0; var wm3: float = 1.0
			if use_mod_flags:
				w_has_mods = mod_flags[wpidx_r] == 1
				if w_has_mods:
					var wv: Dictionary = row[0]
					wm0 = _Geo.mult_of(wv, "production", "herb")
					wm1 = _Geo.mult_of(wv, "production", "ore")
					wm2 = _Geo.mult_of(wv, "production", "beast")
					wm3 = _Geo.mult_of(wv, "production", "special")
			else:
				var wv: Dictionary = row[0]
				var wmv: Variant = wv.get("modifiers")
				w_has_mods = wmv is Array and not (wmv as Array).is_empty()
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
				if skip_pv_dict:
					if w_has_mods:
						for gi_v in nz_w:
							var gi_i: int = int(gi_v)
							var ki_w: int = cls_kind[gi_to_ci[gi_i]]
							var add_v: float = own_flat[w_base + gi_i] * (wm0 if ki_w == 0 else (wm1 if ki_w == 1 else (wm2 if ki_w == 2 else (wm3 if ki_w == 3 else 1.0)))) * sh_t
							if add_v != 0.0:
								var p_slot: int = p_base_t + gi_i
								var prev_pf: float = prod_flat[p_slot]
								if prev_pf == 0.0:
									pnz_t.append(gi_i)
								prod_flat[p_slot] = prev_pf + add_v
					else:
						for gi_v in nz_w:
							var gi_i: int = int(gi_v)
							var add_v: float = own_flat[w_base + gi_i] * sh_t
							if add_v != 0.0:
								var p_slot: int = p_base_t + gi_i
								var prev_pf: float = prod_flat[p_slot]
								if prev_pf == 0.0:
									pnz_t.append(gi_i)
								prod_flat[p_slot] = prev_pf + add_v
				else:
					var d_g: Variant = gathered[si_t]
					var dest: Dictionary
					if d_g == null:
						dest = ((set_v[si_t] as Dictionary).own_value as Dictionary).duplicate()
						gathered[si_t] = dest
					else:
						dest = d_g as Dictionary
					for gi_v in nz_w:
						var gi_i: int = int(gi_v)
						var gv_w: float = own_flat[w_base + gi_i]
						if w_has_mods:
							var ki_w: int = cls_kind[gi_to_ci[gi_i]]
							gv_w *= (wm0 if ki_w == 0 else (wm1 if ki_w == 1 else (wm2 if ki_w == 2 else (wm3 if ki_w == 3 else 1.0))))
						var add_v: float = gv_w * sh_t
						if add_v == 0.0:
							continue
						var p_slot: int = p_base_t + gi_i
						var prev_pf: float = prod_flat[p_slot]
						if prev_pf == 0.0:
							pnz_t.append(gi_i)
						prod_flat[p_slot] = prev_pf + add_v
						var gs: String = gi_to_good[gi_i]
						dest[gs] = float(dest.get(gs, 0.0)) + add_v
	else:
		for row in wd_rows:
			var wv: Dictionary = row[0]
			var ov: Dictionary = wv.own_value
			if ov.is_empty():
				continue
			var mv_w: Variant = wv.get("modifiers")
			var src_w: Dictionary = ov if (not (mv_w is Array) or (mv_w as Array).is_empty()) else _Geo.modified(gd, wv, ov)
			var t_sidx: PackedInt32Array = row[1]
			var t_sh: PackedFloat64Array = row[2]
			var nt: int = t_sidx.size()
			if nt == 1:
				var si0: int = t_sidx[0]
				var sh0: float = t_sh[0]
				var d0: Variant = gathered[si0]
				if d0 == null:
					var dest0: Dictionary = ((set_v[si0] as Dictionary).own_value as Dictionary).duplicate()
					for g in src_w:
						dest0[g] = float(dest0.get(g, 0.0)) + float(src_w[g]) * sh0
					gathered[si0] = dest0
				else:
					var dest0: Dictionary = d0 as Dictionary
					for g in src_w:
						dest0[g] = float(dest0.get(g, 0.0)) + float(src_w[g]) * sh0
			else:
				for ti in nt:
					var si: int = t_sidx[ti]
					var sh: float = t_sh[ti]
					var d: Variant = gathered[si]
					if d == null:
						var dest: Dictionary = ((set_v[si] as Dictionary).own_value as Dictionary).duplicate()
						for g in src_w:
							dest[g] = float(dest.get(g, 0.0)) + float(src_w[g]) * sh
						gathered[si] = dest
					else:
						var dest: Dictionary = d as Dictionary
						for g in src_w:
							dest[g] = float(dest.get(g, 0.0)) + float(src_w[g]) * sh
	var cs: Dictionary = _Geo.cfg(gd)
	var inv_slot_pop_step: float = 1.0 / maxf(float(cs.get("slot_pop_step", 8.0)), 1e-9)
	var a_cfg: Dictionary = cs.get("access", {})
	var start_acc_min: float = float(a_cfg.get("start_access_min", 0.5))
	var strained_acc: float = float(cs.get("events", {}).get("strained_access", 0.7))
	_Geo.sync_bstats_packed(gd, db, bundle)
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_work: PackedByteArray = bundle.b_work
	var proj_done: Dictionary = ProvinceBuildings.proj_done_map(db)
	var all_proj_done: bool = proj_done.size() >= (bundle.all_v as Array).size()
	var cls_buf: PackedFloat64Array = bundle.sc_cls_buf
	if cls_buf.size() != n_cls:
		cls_buf.resize(n_cls)
		cls_buf.fill(0.0)
		bundle["sc_cls_buf"] = cls_buf
	# Precompute per-region war status and d_loc/pop_units as integer-indexed persistent PackedArrays
	var n_regs: int = int(bundle.n_regs)
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var war_ridx: PackedByteArray = bundle.sc_war_ridx
	var dl_has: PackedByteArray = bundle.sc_dl_has
	var dl_herb: PackedFloat64Array = bundle.sc_dl_herb
	var dl_ore: PackedFloat64Array = bundle.sc_dl_ore
	var dl_beast: PackedFloat64Array = bundle.sc_dl_beast
	var dl_spec: PackedFloat64Array = bundle.sc_dl_spec
	war_ridx.fill(0)
	dl_has.fill(0)
	var has_wars: bool = false
	var reg_recs: Array = bundle.reg_recs
	if reg_recs.size() == n_regs and db.count("regions") == n_regs:
		for ridx in n_regs:
			var r: Dictionary = reg_recs[ridx]
			var hs: String = str(r.get("holder", ""))
			if hs != "":
				var srec: Dictionary = db.get_record("sects", hs)
				if not srec.is_empty():
					var wv_s: Variant = srec.get("wars")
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
	else:
		for r in db.all("regions"):
			var ridx_v: Variant = rid_to_ridx.get(str(r.id))
			if ridx_v == null:
				continue
			var ridx: int = int(ridx_v)
			var hs: String = str(r.get("holder", ""))
			if hs != "":
				var srec: Dictionary = db.get_record("sects", hs)
				if not srec.is_empty():
					var wv_s: Variant = srec.get("wars")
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

	# 1-RMW pre-aggregated region economy snapshot (persistent scratch buffers cleared via nz lists)
	var reg_acc_goods: PackedFloat64Array = bundle.sc_reg_acc_goods
	var reg_nz_goods: Array = bundle.sc_reg_nz_goods
	if int(bundle.sc_n_goods) != n_goods or reg_acc_goods.size() != n_regs * n_goods:
		reg_acc_goods.resize(n_regs * n_goods)
		reg_acc_goods.fill(0.0)
		for ri_z in n_regs:
			(reg_nz_goods[ri_z] as Array).clear()
		bundle["sc_reg_acc_goods"] = reg_acc_goods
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
	if int(bundle.sc_n_cls) != n_cls or reg_lost_c.size() != n_regs * n_cls:
		reg_lost_c.resize(n_regs * n_cls)
		bundle["sc_reg_lost_c"] = reg_lost_c
		bundle["sc_n_cls"] = n_cls
	reg_lost_c.fill(0.0)
	var reg_wsum: PackedFloat64Array = bundle.sc_reg_wsum
	var reg_asum: PackedFloat64Array = bundle.sc_reg_asum
	reg_wsum.fill(0.0)
	reg_asum.fill(0.0)
	var econ_cache_ok: bool = true
	var under_acc: Dictionary = {}
	var fast8: bool = (n_cls == 8 and cls_kind[0] == 0 and cls_kind[1] == 0 and cls_kind[2] == 0 and cls_kind[3] == 1 and cls_kind[4] == 1 and cls_kind[5] == 2 and cls_kind[6] == 3 and cls_kind[7] == 3)
	var cn0: String = cls_names[0] if fast8 else ""
	var cn1: String = cls_names[1] if fast8 else ""
	var cn2: String = cls_names[2] if fast8 else ""
	var cn3: String = cls_names[3] if fast8 else ""
	var cn4: String = cls_names[4] if fast8 else ""
	var cn5: String = cls_names[5] if fast8 else ""
	var cn6: String = cls_names[6] if fast8 else ""
	var cn7: String = cls_names[7] if fast8 else ""

	# 1. Wilderness provinces (typed parallel arrays — zero untyped Variant unboxing)
	var wild_v: Array = bundle.wild_v
	var wild_vid: PackedStringArray = bundle.wild_vid
	var wild_base: PackedInt32Array = bundle.wild_base
	var wild_ridx: PackedInt32Array = bundle.wild_ridx
	var wild_pidx: PackedInt32Array = bundle.wild_pidx
	var wild_prev_slots: PackedInt32Array = bundle.wild_prev_slots
	var wild_prev_norm: PackedByteArray = bundle.wild_prev_norm
	var wild_gfixed: PackedByteArray = bundle.wild_gfixed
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
		if skip_pv_dict:
			if wild_gfixed[wi] == 0:
				var nz_w_l: Array = own_nz[wpidx]
				if not nz_w_l.is_empty():
					if not v_loaded:
						v = wild_v[wi]
						v_loaded = true
					if not bool(v.goods_fixed):
						var w_base_l: int = wpidx * n_goods
						for gi_wv in nz_w_l:
							var gi_w: int = int(gi_wv)
							var gv_wl: float = own_flat[w_base_l + gi_w]
							if gv_wl != 0.0:
								cls_buf[gi_to_ci[gi_w]] += gv_wl
						var by_class_w: Dictionary = v.production_class as Dictionary
						by_class_w.clear()
						if fast8:
							if cls_buf[0] != 0.0: by_class_w[cn0] = cls_buf[0]; cls_buf[0] = 0.0
							if cls_buf[1] != 0.0: by_class_w[cn1] = cls_buf[1]; cls_buf[1] = 0.0
							if cls_buf[2] != 0.0: by_class_w[cn2] = cls_buf[2]; cls_buf[2] = 0.0
							if cls_buf[3] != 0.0: by_class_w[cn3] = cls_buf[3]; cls_buf[3] = 0.0
							if cls_buf[4] != 0.0: by_class_w[cn4] = cls_buf[4]; cls_buf[4] = 0.0
							if cls_buf[5] != 0.0: by_class_w[cn5] = cls_buf[5]; cls_buf[5] = 0.0
							if cls_buf[6] != 0.0: by_class_w[cn6] = cls_buf[6]; cls_buf[6] = 0.0
							if cls_buf[7] != 0.0: by_class_w[cn7] = cls_buf[7]; cls_buf[7] = 0.0
						else:
							for ci in n_cls:
								var cv: float = cls_buf[ci]
								if cv != 0.0:
									cls_buf[ci] = 0.0
									by_class_w[cls_names[ci]] = cv
						v["potential"] = by_class_w
						_Geo.fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
		elif use_flat:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			var nz_w_l: Array = own_nz[wpidx]
			if nz_w_l.is_empty():
				if not (v.production_class as Dictionary).is_empty():
					(v.production_class as Dictionary).clear()
					v["potential"] = v.production_class
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, {})
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
			else:
				var w_base_l: int = wpidx * n_goods
				for gi_wv in nz_w_l:
					var gi_w: int = int(gi_wv)
					var gv_wl: float = own_flat[w_base_l + gi_w]
					if gv_wl != 0.0:
						cls_buf[gi_to_ci[gi_w]] += gv_wl
				var by_class_w: Dictionary = v.production_class as Dictionary
				by_class_w.clear()
				if fast8:
					if cls_buf[0] != 0.0: by_class_w[cn0] = cls_buf[0]; cls_buf[0] = 0.0
					if cls_buf[1] != 0.0: by_class_w[cn1] = cls_buf[1]; cls_buf[1] = 0.0
					if cls_buf[2] != 0.0: by_class_w[cn2] = cls_buf[2]; cls_buf[2] = 0.0
					if cls_buf[3] != 0.0: by_class_w[cn3] = cls_buf[3]; cls_buf[3] = 0.0
					if cls_buf[4] != 0.0: by_class_w[cn4] = cls_buf[4]; cls_buf[4] = 0.0
					if cls_buf[5] != 0.0: by_class_w[cn5] = cls_buf[5]; cls_buf[5] = 0.0
					if cls_buf[6] != 0.0: by_class_w[cn6] = cls_buf[6]; cls_buf[6] = 0.0
					if cls_buf[7] != 0.0: by_class_w[cn7] = cls_buf[7]; cls_buf[7] = 0.0
				else:
					for ci in n_cls:
						var cv: float = cls_buf[ci]
						if cv != 0.0:
							cls_buf[ci] = 0.0
							by_class_w[cls_names[ci]] = cv
				v["potential"] = by_class_w
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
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
							fast8 = false
						econ_cache_ok = false
					cls_buf[gi_to_ci[gi]] += gv
				var by_class_w: Dictionary = v.production_class as Dictionary
				by_class_w.clear()
				if fast8:
					if cls_buf[0] != 0.0: by_class_w[cn0] = cls_buf[0]; cls_buf[0] = 0.0
					if cls_buf[1] != 0.0: by_class_w[cn1] = cls_buf[1]; cls_buf[1] = 0.0
					if cls_buf[2] != 0.0: by_class_w[cn2] = cls_buf[2]; cls_buf[2] = 0.0
					if cls_buf[3] != 0.0: by_class_w[cn3] = cls_buf[3]; cls_buf[3] = 0.0
					if cls_buf[4] != 0.0: by_class_w[cn4] = cls_buf[4]; cls_buf[4] = 0.0
					if cls_buf[5] != 0.0: by_class_w[cn5] = cls_buf[5]; cls_buf[5] = 0.0
					if cls_buf[6] != 0.0: by_class_w[cn6] = cls_buf[6]; cls_buf[6] = 0.0
					if cls_buf[7] != 0.0: by_class_w[cn7] = cls_buf[7]; cls_buf[7] = 0.0
				else:
					for ci in n_cls:
						var cv: float = cls_buf[ci]
						if cv != 0.0:
							cls_buf[ci] = 0.0
							by_class_w[cls_names[ci]] = cv
				v["potential"] = by_class_w
				if wild_gfixed[wi] == 0:
					if not bool(v.goods_fixed):
						_Geo.fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
		var ridx: int = wild_ridx[wi]
		var in_war: bool = has_wars and ridx >= 0 and war_ridx[ridx] == 1
		if not has_mods and not in_war:
			if wild_prev_norm[wi] == 0:
				if not v_loaded:
					v = wild_v[wi]
					v_loaded = true
				v["states"] = ["normal"]
				wild_prev_norm[wi] = 1
		else:
			var st_w: Array = []
			if has_mods and mods is Array:
				for m in mods as Array:
					if str((m as Dictionary).get("event", "")) != "":
						st_w.append("struck")
						break
			if in_war:
				st_w.append("war_touched")
			if st_w.is_empty():
				if wild_prev_norm[wi] == 0:
					if not v_loaded:
						v = wild_v[wi]
						v_loaded = true
					v["states"] = ["normal"]
					wild_prev_norm[wi] = 1
			else:
				if not v_loaded:
					v = wild_v[wi]
					v_loaded = true
				v["states"] = st_w
				wild_prev_norm[wi] = 0
		var new_slots_w: int = maxi(wild_base[wi], standing)
		if wild_prev_slots[wi] != new_slots_w:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			v["slots"] = new_slots_w
			wild_prev_slots[wi] = new_slots_w
		if any_pb_work or (not all_proj_done and not proj_done.has(wild_vid[wi])):
			if not v_loaded:
				v = wild_v[wi]
			ProvinceBuildings.season(gd, db, v)

	# 2. Settlement provinces (typed parallel arrays — zero untyped Variant unboxing)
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
	for si in n_settled:
		var v: Dictionary = set_v[si]
		var vid: String = set_vid[si]
		var ridx: int = set_ridx[si]
		var spidx: int = set_pidx[si]
		var standing: int = b_standing[spidx]
		var built_infra: float = b_infra[spidx]
		var any_pb_work: bool = b_work[spidx] == 1
		var has_mods: bool
		var mods: Variant = null
		if use_mod_flags:
			has_mods = mod_flags[spidx] == 1
			if has_mods:
				mods = v.get("modifiers")
		else:
			mods = v.get("modifiers")
			has_mods = mods is Array and not (mods as Array).is_empty()
		var prod: Dictionary
		if not skip_pv_dict:
			var gath: Variant = gathered[si]
			var base_prod: Dictionary
			if gath == null:
				base_prod = v.own_value
			else:
				base_prod = gath as Dictionary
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
			if has_mods:
				var sm0: float = _Geo.mult_of(v, "production", "herb")
				var sm1: float = _Geo.mult_of(v, "production", "ore")
				var sm2: float = _Geo.mult_of(v, "production", "beast")
				var sm3: float = _Geo.mult_of(v, "production", "special")
				if not use_p_flat:
					prod_used[si] = 1
					use_p_flat = true
					var p_base_m: int = si * n_goods
					var pnz_m: Array = prod_nz[si]
					var s_own_m: int = spidx * n_goods
					for ogi_v in own_nz[spidx] as Array:
						var ogi: int = int(ogi_v)
						var ci_m: int = gi_to_ci[ogi]
						var ki_m: int = cls_kind[ci_m]
						var gv: float = own_flat[s_own_m + ogi] * (sm0 if ki_m == 0 else (sm1 if ki_m == 1 else (sm2 if ki_m == 2 else (sm3 if ki_m == 3 else 1.0))))
						prod_flat[p_base_m + ogi] = gv
						pnz_m.append(ogi)
						if gv != 0.0:
							cls_buf[ci_m] += gv
							if do_econ:
								var rsl: int = rg_base + ogi
								if reg_acc_goods[rsl] == 0.0:
									reg_nz_r.append(ogi)
								reg_acc_goods[rsl] += gv
				else:
					var p_base_m: int = si * n_goods
					var pnz_m: Array = prod_nz[si]
					for gi_sv in pnz_m:
						var gi: int = int(gi_sv)
						var ci_s: int = gi_to_ci[gi]
						var ki_s: int = cls_kind[ci_s]
						var gv: float = prod_flat[p_base_m + gi] * (sm0 if ki_s == 0 else (sm1 if ki_s == 1 else (sm2 if ki_s == 2 else (sm3 if ki_s == 3 else 1.0))))
						prod_flat[p_base_m + gi] = gv
						if gv != 0.0:
							cls_buf[ci_s] += gv
							if do_econ:
								var rsl: int = rg_base + gi
								if reg_acc_goods[rsl] == 0.0:
									reg_nz_r.append(gi)
								reg_acc_goods[rsl] += gv
			elif use_p_flat:
				var p_base_u: int = si * n_goods
				for gi_sv in prod_nz[si] as Array:
					var gi: int = int(gi_sv)
					var gv: float = prod_flat[p_base_u + gi]
					if gv != 0.0:
						cls_buf[gi_to_ci[gi]] += gv
						if do_econ:
							var rsl: int = rg_base + gi
							if reg_acc_goods[rsl] == 0.0:
								reg_nz_r.append(gi)
							reg_acc_goods[rsl] += gv
			else:
				var s_base: int = spidx * n_goods
				for gi_sv in own_nz[spidx] as Array:
					var gi: int = int(gi_sv)
					var gv: float = own_flat[s_base + gi]
					if gv != 0.0:
						cls_buf[gi_to_ci[gi]] += gv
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
						fast8 = false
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
		if skip_pv_dict and set_gfixed[si] == 1:
			if fast8:
				var c0: float = cls_buf[0]
				if c0 != 0.0: cls_buf[0] = 0.0; v_herb += c0
				var c1: float = cls_buf[1]
				if c1 != 0.0: cls_buf[1] = 0.0; v_herb += c1
				var c2: float = cls_buf[2]
				if c2 != 0.0: cls_buf[2] = 0.0; v_herb += c2
				var c3: float = cls_buf[3]
				if c3 != 0.0: cls_buf[3] = 0.0; v_ore += c3
				var c4: float = cls_buf[4]
				if c4 != 0.0: cls_buf[4] = 0.0; v_ore += c4
				var c5: float = cls_buf[5]
				if c5 != 0.0: cls_buf[5] = 0.0; v_beast += c5
				var c6: float = cls_buf[6]
				if c6 != 0.0: cls_buf[6] = 0.0; v_spec += c6
				var c7: float = cls_buf[7]
				if c7 != 0.0: cls_buf[7] = 0.0; v_spec += c7
			else:
				for ci in n_cls:
					var cv: float = cls_buf[ci]
					if cv != 0.0:
						cls_buf[ci] = 0.0
						var ki: int = cls_kind[ci]
						if ki == 0:
							v_herb += cv
						elif ki == 1:
							v_ore += cv
						elif ki == 2:
							v_beast += cv
						elif ki == 3:
							v_spec += cv
		else:
			var by_class: Dictionary = v.production_class as Dictionary
			by_class.clear()
			if fast8:
				var c0: float = cls_buf[0]
				if c0 != 0.0: cls_buf[0] = 0.0; by_class[cn0] = c0; v_herb += c0
				var c1: float = cls_buf[1]
				if c1 != 0.0: cls_buf[1] = 0.0; by_class[cn1] = c1; v_herb += c1
				var c2: float = cls_buf[2]
				if c2 != 0.0: cls_buf[2] = 0.0; by_class[cn2] = c2; v_herb += c2
				var c3: float = cls_buf[3]
				if c3 != 0.0: cls_buf[3] = 0.0; by_class[cn3] = c3; v_ore += c3
				var c4: float = cls_buf[4]
				if c4 != 0.0: cls_buf[4] = 0.0; by_class[cn4] = c4; v_ore += c4
				var c5: float = cls_buf[5]
				if c5 != 0.0: cls_buf[5] = 0.0; by_class[cn5] = c5; v_beast += c5
				var c6: float = cls_buf[6]
				if c6 != 0.0: cls_buf[6] = 0.0; by_class[cn6] = c6; v_spec += c6
				var c7: float = cls_buf[7]
				if c7 != 0.0: cls_buf[7] = 0.0; by_class[cn7] = c7; v_spec += c7
			else:
				for ci in n_cls:
					var cv: float = cls_buf[ci]
					if cv != 0.0:
						cls_buf[ci] = 0.0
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
		var usage: float
		if ridx >= 0 and dl_has[ridx] == 1:
			usage = absf(v_herb - dl_herb[ridx] * pop_v) + absf(v_ore - dl_ore[ridx] * pop_v) + absf(v_beast - dl_beast[ridx] * pop_v) + absf(v_spec - dl_spec[ridx] * pop_v)
		else:
			usage = v_tot
		var inf_old: float = set_inf_old[si]
		if inf_old < 0.0:
			inf_old = float(v.get("infra_old", -1.0))
			if inf_old < 0.0:
				inf_old = maxf(0.0, start_acc_min * v_tot - (land + built_infra))
				v["infra_old"] = inf_old
			set_inf_old[si] = inf_old
		var inf_mult: float = _Geo.mult_of(v, "infra", "") if has_mods else 1.0
		var infra: float = (land + built_infra + inf_old) * inf_mult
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
		var under_c: bool = acc_v < strained_acc
		var in_war_s: bool = has_wars and ridx >= 0 and war_ridx[ridx] == 1
		if not under_c and not has_mods and not in_war_s:
			if set_prev_norm[si] == 0:
				v["states"] = ["normal"]
				set_prev_norm[si] = 1
		else:
			var st_out: Array = []
			if under_c:
				st_out.append("under_connected")
			if has_mods and mods is Array:
				for m in mods as Array:
					if str((m as Dictionary).get("event", "")) != "":
						st_out.append("struck")
						break
			if in_war_s:
				st_out.append("war_touched")
			if st_out.is_empty():
				if set_prev_norm[si] == 0:
					v["states"] = ["normal"]
					set_prev_norm[si] = 1
			else:
				v["states"] = st_out
				set_prev_norm[si] = 0
		var new_slots: int = maxi(set_base[si] + extra, standing)
		if set_prev_slots[si] != new_slots:
			v["slots"] = new_slots
			set_prev_slots[si] = new_slots
		if any_pb_work or (not all_proj_done and not proj_done.has(vid)):
			ProvinceBuildings.season(gd, db, v)

	var _db_id_out: int = db_id
	_Geo.under_access[_db_id_out] = under_acc
	if econ_cache_ok:
		_Geo.econ_cache[_db_id_out] = {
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
		_Geo.econ_cache.erase(_db_id_out)
