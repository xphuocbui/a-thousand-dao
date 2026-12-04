class_name WorldSimBackend
extends RefCounted
## ADR-0015 ClassDB-only GDScript adapter for the native C++17 [code]world_core[/code] GDExtension.
##
## Discovers [code]WorldSimCore[/code] and [code]NativeWorldGeo[/code] exclusively through
## [method ClassDB.class_exists] / [method ClassDB.instantiate] / [method Object.call] so a missing DLL
## or export without the GDExtension parses cleanly and falls back transparently to GDScript.
##
## Honors both [member force_gdscript] (for deterministic unit/parity testing) and the
## [code]WORLD_SIM_FORCE_GDSCRIPT=1[/code] environment variable.

const _MAX_GEO_CACHE_ENTRIES: int = 16
const _EXTENSION_PATH: String = "res://bin/world_core.gdextension"

## Runtime toggle for tests and benchmarking to force pure GDScript fallback.
static var force_gdscript: bool = false

static var _mutex: Mutex = Mutex.new()
static var _core: RefCounted = null
static var _geo_cache: Dictionary = {} # db_id -> Dictionary bundle
static var _load_attempted: bool = false
static var _warned_offthread_load: bool = false


static func _ensure_extension_loaded() -> void:
	if _mutex == null:
		return
	_mutex.lock()
	if ClassDB.class_exists(&"WorldSimCore") and ClassDB.class_exists(&"NativeWorldGeo") and ClassDB.class_exists(&"NativeDaoDoTree"):
		_load_attempted = true
		_mutex.unlock()
		return
	if _load_attempted:
		_mutex.unlock()
		return
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		if not _warned_offthread_load:
			_warned_offthread_load = true
			push_warning("WorldSimBackend: native world_core extension is not loaded; skipping off-thread GDExtensionManager.load_extension().")
		_mutex.unlock()
		return
	_load_attempted = true
	if FileAccess.file_exists(_EXTENSION_PATH) and not GDExtensionManager.is_extension_loaded(_EXTENSION_PATH):
		GDExtensionManager.load_extension(_EXTENSION_PATH)
	_mutex.unlock()


## Returns true when the native [code]world_core[/code] GDExtension classes are registered in [ClassDB]
## and GDScript fallback is not forced via [member force_gdscript] or [code]WORLD_SIM_FORCE_GDSCRIPT=1[/code].
static func is_native_available() -> bool:
	if force_gdscript:
		return false
	if OS.get_environment("WORLD_SIM_FORCE_GDSCRIPT") == "1":
		return false
	_ensure_extension_loaded()
	return ClassDB.class_exists(&"WorldSimCore") and ClassDB.class_exists(&"NativeWorldGeo")


## Lazily instantiates and returns the shared [code]WorldSimCore[/code] handle, or [code]null[/code] if unavailable.
static func get_core() -> RefCounted:
	if not is_native_available():
		return null
	_mutex.lock()
	if _core != null:
		var cached: RefCounted = _core
		_mutex.unlock()
		return cached
	if not ClassDB.class_exists(&"WorldSimCore"):
		_mutex.unlock()
		return null
	var inst: Object = ClassDB.instantiate(&"WorldSimCore")
	if inst is RefCounted:
		_core = inst as RefCounted
	var out: RefCounted = _core
	_mutex.unlock()
	return out


## Instantiates a fresh [code]NativeWorldGeo[/code] handle, or returns [code]null[/code] if unavailable.
static func new_geo() -> RefCounted:
	if not is_native_available():
		return null
	if not ClassDB.class_exists(&"NativeWorldGeo"):
		return null
	var inst: Object = ClassDB.instantiate(&"NativeWorldGeo")
	return inst as RefCounted if inst is RefCounted else null


## Clears cached native handles and baked geography bundles (for test isolation / leak checks).
static func clear_caches() -> void:
	_mutex.lock()
	_geo_cache.clear()
	_core = null
	_mutex.unlock()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	if _mutex != null:
		_mutex.lock()
		_geo_cache.erase(db_id)
		_mutex.unlock()
	else:
		_geo_cache.erase(db_id)


## Invalidates the cached [code]NativeWorldGeo[/code] bundle for [param db] when baked topology,
## site grades ([method ProvinceBuildings.grow_sites]), place territories ([method MapChange.transfer]),
## or place visibility change.
static func invalidate_geo_cache(db: WorldDB) -> void:
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	_mutex.lock()
	_geo_cache.erase(db_id)
	_mutex.unlock()


## Computes exact lexicographical integer ranks for [param keys] (identical to GDScript String `<`).
static func compute_lex_ranks(keys: PackedStringArray) -> PackedInt32Array:
	var n: int = keys.size()
	var ranks := PackedInt32Array()
	ranks.resize(n)
	if n == 0:
		return ranks
	var uniq: Array[String] = []
	for k in keys:
		if not uniq.has(k):
			uniq.append(k)
	uniq.sort()
	var rank_map: Dictionary = {}
	for i in uniq.size():
		rank_map[uniq[i]] = i
	for i in n:
		ranks[i] = int(rank_map[keys[i]])
	return ranks


## Returns a cached baked [code]NativeWorldGeo[/code] bundle for ([param gd], [param db]), baking once on first use.
static func pack_world_geo_cached(gd: GameData, db: WorldDB) -> Dictionary:
	if gd == null or db == null or not is_native_available():
		return {}
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var n_provs: int = db.count(Provinces.TABLE)
	var n_places: int = db.count("places")
	var n_regs: int = db.count("regions")
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))

	_mutex.lock()
	var hit: Variant = _geo_cache.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(db_id) and is_same(instance_from_id(db_id), db) \
				and int(hd.get("gd_id", -1)) == gd_id \
				and int(hd.get("n_provs", -1)) == n_provs \
				and int(hd.get("n_places", -1)) == n_places \
				and int(hd.get("n_regs", -1)) == n_regs \
				and str(hd.get("seed_s", "")) == seed_s:
			_mutex.unlock()
			return hd
	_mutex.unlock()

	var built: Dictionary = bake_world_geo(gd, db)
	if built.is_empty():
		return {}

	_mutex.lock()
	if _geo_cache.size() >= _MAX_GEO_CACHE_ENTRIES:
		_prune_dead_ids(_geo_cache)
	_geo_cache[db_id] = built
	_mutex.unlock()
	return built


## Builds and bakes a fresh [code]NativeWorldGeo[/code] handle and metadata bundle from ([param gd], [param db]).
static func bake_world_geo(gd: GameData, db: WorldDB) -> Dictionary:
	if gd == null or db == null:
		return {}
	var geo: RefCounted = new_geo()
	if geo == null:
		return {}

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

	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))

	# F2 contracted wilderness -> settlement CSR.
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

	# Shared site split groups (index 0 = beast split if total > 0, followed by site_split resources).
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
		for rk in compute_lex_ranks(bkeys):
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
		for rk in compute_lex_ranks(skeys):
			ss_ranks.append(rk)
	ss_offsets.append(ss_weights.size())

	# Producing places: local, herb_site, site.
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
		var rid_p: String = str(p.get("region_id", ""))
		var ridx_p: int = int(rid_to_ridx.get(rid_p, -1))
		var land_d: float = float(p.get("qi", {}).get("land_density", p.get("density", 1.0)))

		if hl:
			var loc_i: Dictionary = p.local
			loc_places.append(p)
			loc_pidx.append(pidx_p)
			loc_ridx.append(ridx_p)
			loc_land_d.append(land_d)
			loc_s_top.append(float(loc_i.get("s_top", 0.0)))
			loc_ore_gi.append(int(good_gi.get(str(loc_i.ore), -1)))
			loc_split_offsets.append(loc_split_weights.size())
			var wsum: float = 0.0
			var tot_w: int = 0
			var wk := PackedStringArray()
			for g in loc_i.get("herbs", []):
				var hid: String = str(g.herb)
				var rw_e: Variant = rw_map.get(hid)
				var rw: float = float((rw_e as Array)[0]) if rw_e != null else 1.0
				var fit_v: float = float(g.fit)
				wsum += fit_v * rw
				var wi: int = int(round(fit_v * rw * 1000000.0))
				wk.append(hid)
				loc_split_weights.append(wi)
				loc_split_gi.append(int(good_gi.get(hid, -1)))
				tot_w += wi
			for rk in compute_lex_ranks(wk):
				loc_split_ranks.append(rk)
			loc_wsum.append(wsum)
			loc_split_total.append(tot_w)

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
			hs_split_offsets.append(hs_split_weights.size())
			var blessed: bool = str(p.get("kind", "")) in rare_kinds
			var rw_idx: int = 1 if blessed else 0
			var tot2: int = 0
			var wk2 := PackedStringArray()
			for g in p.get("herb_grounds", []):
				var hid2: String = str(g.herb)
				var rw_e2: Variant = rw_map.get(hid2)
				var rw2: float = float((rw_e2 as Array)[rw_idx]) if rw_e2 != null else 1.0
				var wi2: int = int(round(float(g.fit) * rw2 * 1000000.0))
				wk2.append(hid2)
				hs_split_weights.append(wi2)
				hs_split_gi.append(int(good_gi.get(hid2, -1)))
				tot2 += wi2
			for rk in compute_lex_ranks(wk2):
				hs_split_ranks.append(rk)
			hs_split_total.append(tot2)

		if hs:
			var s_rec: Dictionary = p.site
			var sw: float = float(s_rec.get("settle_w", -1.0))
			if sw < 0.0:
				sw = MapProduction.settle_weight(gd, db, p)
			var sk_i: String = str(s_rec.kind)
			var sr_i: String = str(s_rec.resource)
			var sk_code: int = 0 if sk_i == "linh_thach" else (1 if sk_i == "ore" else (2 if sk_i == "beast" else (3 if sk_i == "special" else (4 if sk_i == "herb" else 5))))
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
			var sg_i: int = -1
			if sk_code == 2 and beast_sg_idx >= 0:
				sg_i = beast_sg_idx
			elif sk_code != 0 and res_to_sg.has(sr_i):
				sg_i = int(res_to_sg[sr_i])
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
	var desc := {
		"n_provs": n_provs,
		"n_settled": n_settled,
		"n_wild": n_wild,
		"n_regs": n_regs,
		"n_terrs": terr_names.size(),
		"n_goods": n_goods,
		"n_cls": n_cls,
		"n_res": res_names.size(),
		"gi_to_ci": gi_to_ci,
		"cls_kind": cls_kind,
		"prov_is_settled": all_is_set,
		"seed_s": seed_s,
		"prov_ids": all_vid,
		"set_pidx": p_bundle.set_pidx,
		"set_ridx": p_bundle.set_ridx,
		"set_base_slots": p_bundle.set_base,
		"set_land_infra": p_bundle.set_land,
		"wild_pidx": p_bundle.wild_pidx,
		"wild_ridx": p_bundle.wild_ridx,
		"wild_base_slots": p_bundle.wild_base,
		"wd_wpidx": wd_wpidx,
		"wd_offsets": wd_offsets,
		"wd_sidx": wd_sidx,
		"wd_share": wd_share,
		"inv_slot_pop_step": 1.0 / maxf(float(pv_cfg.get("slot_pop_step", 8.0)), 1e-9),
		"start_access_min": float(a_cfg.get("start_access_min", 0.5)),
		"strained_access": float(pv_cfg.get("events", {}).get("strained_access", 0.7)),
		"h_s_val": float(so_cfg.get("h_s", 0.0)),
		"o_s_val": float(so_cfg.get("o_s", 0.0)),
		"d_el": float(mp_cfg.demand_elasticity),
		"d_min": float(mp_cfg.demand_min),
		"d_max": float(mp_cfg.demand_max),
		"r_floor": float(mp_cfg.reserve_floor),
		"sustain_f": float(mp_cfg.sustain_frac),
		"scar_max": float(mp_cfg.scar_max),
		"spoils_mult": float(mp_cfg.get("spoils_mult", 0.5)),
		"ow_worked": float(mp_cfg.owner_w.worked),
		"ow_rested": float(mp_cfg.owner_w.rested),
		"ow_wild": float(mp_cfg.owner_w.wild),
		"herb_rec_rate": float(mp_cfg.recover_rate.herb),
		"loc_pidx": loc_pidx,
		"loc_ridx": loc_ridx,
		"loc_land_d": loc_land_d,
		"loc_s_top": loc_s_top,
		"loc_wsum": loc_wsum,
		"loc_ore_gi": loc_ore_gi,
		"loc_split_total": loc_split_total,
		"loc_split_offsets": loc_split_offsets,
		"loc_split_weights": loc_split_weights,
		"loc_split_gi": loc_split_gi,
		"loc_split_ranks": loc_split_ranks,
		"hs_pidx": hs_pidx,
		"hs_ridx": hs_ridx,
		"hs_base_output": hs_base_output,
		"hs_reserve_max": hs_reserve_max,
		"hs_settle_w": hs_settle_w,
		"hs_split_total": hs_split_total,
		"hs_split_offsets": hs_split_offsets,
		"hs_split_weights": hs_split_weights,
		"hs_split_gi": hs_split_gi,
		"hs_split_ranks": hs_split_ranks,
		"ss_total": ss_total,
		"ss_offsets": ss_offsets,
		"ss_weights": ss_weights,
		"ss_gi": ss_gi,
		"ss_ranks": ss_ranks,
		"site_pidx": site_pidx,
		"site_ridx": site_ridx,
		"site_tidx": site_tidx,
		"site_base_output": site_base_output,
		"site_reserve_max": site_reserve_max,
		"site_settle_w": site_settle_w,
		"site_unit_val": site_unit_val,
		"site_rec_rate": site_rec_rate,
		"site_sk_code": site_sk_code,
		"site_sres_gi": site_sres_gi,
		"site_sres_idx": site_sres_idx,
		"site_split_group": site_split_group,
	}

	var ok: bool = bool(geo.call(&"bake", desc))
	if not ok:
		push_error("WorldSimBackend: NativeWorldGeo.bake failed: %s" % str(geo.call(&"get_error")))
		return {}

	return {
		"geo": geo,
		"gd_id": gd.get_instance_id(),
		"n_provs": n_provs,
		"n_places": db.count("places"),
		"n_regs": n_regs,
		"n_settled": n_settled,
		"n_wild": n_wild,
		"n_goods": n_goods,
		"n_cls": n_cls,
		"seed_s": seed_s,
		"all_v": all_v,
		"all_vid": all_vid,
		"set_v": set_v,
		"wild_v": wild_v,
		"reg_recs": reg_recs,
		"rid_to_ridx": rid_to_ridx,
		"vid_to_pidx": vid_to_pidx,
		"gi_to_good": gi_to_good,
		"good_gi": good_gi,
		"cls_names": cls_names,
		"res_names": res_names,
		"terr_names": terr_names,
		"loc_places": loc_places,
		"hs_places": hs_places,
		"site_places": site_places,
	}


## Dispatches [code]NativeWorldGeo.roll_province_events[/code].
static func roll_province_events(
		geo: RefCounted,
		abs_s: int,
		active_mod_flags: PackedByteArray,
		ev_names_utf8: PackedByteArray,
		ev_offsets: PackedInt32Array,
		ev_chances: PackedFloat64Array,
		ev_wild_mask: PackedByteArray) -> PackedInt32Array:
	if geo == null or not is_native_available():
		return PackedInt32Array()
	var res: Variant = geo.call(&"roll_province_events", abs_s, active_mod_flags, ev_names_utf8, ev_offsets, ev_chances, ev_wild_mask)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]NativeWorldGeo.step_map_production[/code].
static func step_map_production(geo: RefCounted, params: Dictionary) -> Dictionary:
	if geo == null or not is_native_available():
		return {}
	var res: Variant = geo.call(&"step_map_production", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]NativeWorldGeo.step_provinces[/code].
static func step_provinces(geo: RefCounted, params: Dictionary) -> Dictionary:
	if geo == null or not is_native_available():
		return {}
	var res: Variant = geo.call(&"step_provinces", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_money_npcs[/code].
static func step_money_npcs(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"step_money_npcs", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.apply_mission_payouts_and_sum[/code].
static func apply_mission_payouts_and_sum(
		purses: PackedFloat64Array,
		old_purses: PackedFloat64Array,
		soa_s5: PackedInt32Array,
		miss_pay_s5: PackedFloat64Array,
		alive_mask: PackedByteArray) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"apply_mission_payouts_and_sum", purses, old_purses, soa_s5, miss_pay_s5, alive_mask)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.sum_living_purses[/code].
static func sum_living_purses(purses: PackedFloat64Array, alive_mask: PackedByteArray = PackedByteArray()) -> float:
	var core: RefCounted = get_core()
	if core == null:
		return NAN
	return float(core.call(&"sum_living_purses", purses, alive_mask))


## Dispatches [code]WorldSimCore.step_economy_markets[/code].
static func step_economy_markets(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"step_economy_markets", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_trade_compose[/code].
static func step_trade_compose(
		pool_in: PackedFloat64Array,
		own_in: PackedFloat64Array,
		imp_in: PackedFloat64Array,
		sold_in: PackedFloat64Array,
		bought_in: PackedFloat64Array,
		uval_in: PackedFloat64Array,
		draw: float,
		exports: float,
		dust: float,
		need_ex: bool = true) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"step_trade_compose", pool_in, own_in, imp_in, sold_in, bought_in, uval_in, draw, exports, dust, need_ex)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_sect_attitudes[/code].
static func step_sect_attitudes(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"step_sect_attitudes", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_cave_abode[/code].
static func step_cave_abode(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null:
		return {}
	var res: Variant = core.call(&"step_cave_abode", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.step_s2_people_batch[/code] (Tier 2C Kernel 5).
static func step_s2_people_batch(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"step_s2_people_batch"):
		return {}
	var res: Variant = core.call(&"step_s2_people_batch", params)
	return res as Dictionary if res is Dictionary else {}


## Dispatches [code]WorldSimCore.recompute_talent_place[/code] (Tier 2C Kernel 6).
static func recompute_talent_place(params: Dictionary) -> Dictionary:
	var core: RefCounted = get_core()
	if core == null or not core.has_method(&"recompute_talent_place"):
		return {}
	var res: Variant = core.call(&"recompute_talent_place", params)
	return res as Dictionary if res is Dictionary else {}


## Returns true when [code]NativeDaoDoTree[/code] is registered in [ClassDB] and GDScript fallback is not forced.
static func is_native_dao_do_tree_available() -> bool:
	if force_gdscript:
		return false
	if OS.get_environment("WORLD_SIM_FORCE_GDSCRIPT") == "1":
		return false
	_ensure_extension_loaded()
	return ClassDB.class_exists(&"NativeDaoDoTree")


## Instantiates a fresh [code]NativeDaoDoTree[/code] handle via ClassDB, or returns [code]null[/code] if unavailable.
static func new_dao_do_tree() -> RefCounted:
	if not is_native_dao_do_tree_available():
		return null
	var inst: Object = ClassDB.instantiate(&"NativeDaoDoTree")
	return inst as RefCounted if inst is RefCounted else null


## Bakes static CSR arrays into a [code]NativeDaoDoTree[/code] handle.
static func dao_do_bake(native_tree: RefCounted, desc: Dictionary) -> bool:
	if native_tree == null or not is_native_dao_do_tree_available():
		return false
	return bool(native_tree.call(&"bake", desc))


## Dispatches [code]NativeDaoDoTree.path_to[/code] (Tier 2C Kernel 7A).
static func dao_do_path_to(
		native_tree: RefCounted,
		open_nodes: PackedInt32Array,
		target_id: int,
		block_mask: int,
		area_scales: PackedFloat64Array,
		road_purity: float,
		purity_price: float) -> PackedInt32Array:
	if native_tree == null or not is_native_dao_do_tree_available():
		return PackedInt32Array()
	var res: Variant = native_tree.call(&"path_to", open_nodes, target_id, block_mask, area_scales, road_purity, purity_price)
	return res as PackedInt32Array if res is PackedInt32Array else PackedInt32Array()


## Dispatches [code]NativeDaoDoTree.sum_plain_mods[/code] (Tier 2C Kernel 7A).
static func dao_do_sum_plain_mods(
		native_tree: RefCounted,
		open_nodes: PackedInt32Array,
		area_scales: PackedFloat64Array,
		units_by_stat_idx: PackedFloat64Array) -> Dictionary:
	if native_tree == null or not is_native_dao_do_tree_available():
		return {}
	var res: Variant = native_tree.call(&"sum_plain_mods", open_nodes, area_scales, units_by_stat_idx)
	return res as Dictionary if res is Dictionary else {}


static func _prune_dead_ids(cache: Dictionary) -> void:
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= _MAX_GEO_CACHE_ENTRIES:
		cache.clear()
