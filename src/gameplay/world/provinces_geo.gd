extends RefCounted
## Province geometry, good/province metadata bundles, wild-hop routing, modifiers,
## access/infra calculation, and map-production cache staging for [Provinces].

const FILE := "provinces"
const TABLE := "provinces"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _MAX_OWN_FLAT_CACHE_ENTRIES: int = 16

static var _ids: PackedByteArray = PackedByteArray()
static var _ids_path: String = ""
static var order_cache: Dictionary = {}
static var wild_direct: Dictionary = {}
static var prov_meta: Dictionary = {}
static var prov_hash_cache: Dictionary = {}
static var good_meta: Dictionary = {}
static var econ_cache: Dictionary = {}
static var under_access: Dictionary = {}
static var own_flat_cache: Dictionary = {}


## Geometry/metadata helper `last_econ_cache` for [Provinces].
static func last_econ_cache(db: WorldDB) -> Dictionary:
	return econ_cache.get(db.get_instance_id(), {})


## Geometry/metadata helper `under_access_map` for [Provinces].
static func under_access_map(db: WorldDB) -> Variant:
	return under_access.get(db.get_instance_id(), null)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	order_cache.erase(db_id)
	wild_direct.erase(db_id)
	prov_meta.erase(db_id)
	prov_hash_cache.erase(db_id)
	econ_cache.erase(db_id)
	under_access.erase(db_id)
	own_flat_cache.erase(db_id)


static func _kind_code(k: String) -> int:
	return 0 if k == "herb" else (1 if k == "ore" else (2 if k == "beast" else (3 if k == "special" else -1)))


static func _reg_good(gm: Dictionary, gid_s: String, cls_s: String, ki: int) -> int:
	var cls_to_idx: Dictionary = gm.cls_to_idx
	if not cls_to_idx.has(cls_s):
		var cn: PackedStringArray = gm.cls_names
		var ck: PackedInt32Array = gm.cls_kind
		gm["cls_names"] = PackedStringArray()
		gm["cls_kind"] = PackedInt32Array()
		cls_to_idx[cls_s] = cn.size()
		cn.append(cls_s)
		ck.append(ki)
		gm["cls_names"] = cn
		gm["cls_kind"] = ck
	var ci: int = int(cls_to_idx[cls_s])
	var g2g: PackedStringArray = gm.gi_to_good
	var g2c: PackedInt32Array = gm.gi_to_ci
	gm["gi_to_good"] = PackedStringArray()
	gm["gi_to_ci"] = PackedInt32Array()
	var gi: int = g2g.size()
	g2g.append(gid_s)
	g2c.append(ci)
	gm["gi_to_good"] = g2g
	gm["gi_to_ci"] = g2c
	gm.good_gi[gid_s] = gi
	gm.good_cidx[gid_s] = ci
	gm.good_cls[gid_s] = cls_s
	gm.good_kind[gid_s] = ki
	gm.good_ck[gid_s] = [cls_s, ki, gi, ci]
	return gi


## Geometry/metadata helper `good_meta_map` for [Provinces].
static func good_meta_map(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var m: Variant = good_meta.get(gid)
	if m != null:
		return m as Dictionary
	var cls_names := PackedStringArray()
	var cls_kind := PackedInt32Array()
	var cls_to_idx := {}
	for cid in WorldEconomy.class_ids(gd):
		var cs: String = str(cid)
		cls_to_idx[cs] = cls_names.size()
		cls_names.append(cs)
		cls_kind.append(_kind_code(WorldEconomy.kind_of_class(cs)))
	var out := {
		"cls_names": cls_names,
		"cls_kind": cls_kind,
		"good_cidx": {},
		"cls_to_idx": cls_to_idx,
		"good_cls": {},
		"good_kind": {},
		"good_gi": {},
		"gi_to_good": PackedStringArray(),
		"gi_to_ci": PackedInt32Array(),
		"good_ck": {},
	}
	for h in gd.file("items_herbs").get("herbs", []):
		var hid: String = str(h.id)
		if not out.good_gi.has(hid):
			_reg_good(out, hid, WorldEconomy.class_of(gd, hid), 0)
	for mat in gd.materials():
		var mid: String = str(mat.id)
		if not out.good_gi.has(mid):
			_reg_good(out, mid, WorldEconomy.class_of(gd, mid), _kind_code(WorldEconomy.kind_of(gd, mid)))
	good_meta[gid] = out
	return out


## Geometry/metadata helper `register_good` for [Provinces].
static func register_good(gd: GameData, gm_bundle: Dictionary, g_s: String) -> int:
	var hit: Variant = gm_bundle.good_gi.get(g_s)
	if hit != null:
		return int(hit)
	return _reg_good(gm_bundle, g_s, WorldEconomy.class_of(gd, g_s), _kind_code(WorldEconomy.kind_of(gd, g_s)))


## Geometry/metadata helper `cfg` for [Provinces].
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


## The record id of continent province [param n].
static func rid(n: int) -> String:
	return "v%d" % n


## The province id at tile [param t] from the province raster, "" over water or off the grid.
static func id_at_tile(gd: GameData, t: Vector2i) -> String:
	var path: String = str(cfg(gd).get("province_ids_file", ""))
	if _ids_path != path:
		_ids_path = path
		_ids = FileAccess.get_file_as_bytes(path) if path != "" and FileAccess.file_exists(path) else PackedByteArray()
	var size: Array = gd.file(ContinentData.DATA_FILE).get("grid", [540, 360])
	var w: int = int(size[0])
	var h: int = int(size[1])
	if t.x < 0 or t.y < 0 or t.x >= w or t.y >= h or _ids.size() < w * h * 2:
		return ""
	var n: int = _ids.decode_u16((t.y * w + t.x) * 2)
	return rid(n) if n > 0 else ""


## The province of a place on water: the nearest land tile's province within lake_search_radius (rings outward, the
## lowest province id on a tie), "" if none.
static func nearest_land(gd: GameData, t: Vector2i) -> String:
	var here: String = id_at_tile(gd, t)
	if here != "":
		return here
	for r in range(1, int(cfg(gd).get("lake_search_radius", 12)) + 1):
		var best: int = 0
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var v: String = id_at_tile(gd, t + Vector2i(dx, dy))
				if v != "":
					var n: int = v.substr(1).to_int()
					if best == 0 or n < best:
						best = n
		if best > 0:
			return rid(best)
	return ""


## The province record of [param place] (its province_id, found and stored from its tile when missing), {} if none.
static func of_place(gd: GameData, db: WorldDB, place: Dictionary) -> Dictionary:
	var v: String = str(place.get("province_id", ""))
	if v == "" and place.has("tile"):
		v = nearest_land(gd, Vector2i(int(place.tile[0]), int(place.tile[1])))
		place["province_id"] = v
	return db.get_record(TABLE, v) if v != "" else {}


## World generation: the provinces table from the shapes, every place's province_id, each province's wilderness hops
## (F2) and its start population (the settlements' P, Travel & Map H2). Call after the places and settlements exist.
static func build(gd: GameData, db: WorldDB) -> void:
	var shapes: Array = gd.file(str(cfg(gd).get("shape_file", "world_provinces"))).get("provinces", [])
	if shapes.is_empty():
		return
	var region_of := {}
	var place_of := {}
	var key_to := {}
	for r in db.all("regions"):
		region_of[int(r.get("continent_id", -1))] = str(r.id)
	for p in db.all("places"):
		if p.has("continent_id"):
			place_of[int(p.continent_id)] = p
	for s in shapes:
		key_to[str(s.key)] = rid(int(s.id))
	for s in shapes:
		var v: String = rid(int(s.id))
		var places: Array = []
		for q in s.get("places", []):
			if not q.has("id"):
				continue
			var p: Dictionary = place_of.get(int(q.id), {})
			if not p.is_empty():
				p["province_id"] = v
				places.append(str(p.id))
		var seat: Dictionary = place_of.get(int(s.seat_place), {}) if s.get("seat_place") != null else {}
		var nb: Array = []
		for n in s.get("neighbours", []):
			if key_to.has(str(n.province)):
				nb.append({"province": key_to[str(n.province)], "border": int(n.get("border_tiles", 1))})
		db.add(
			TABLE,
			{
				"id": v,
				"key": str(s.key),
				"name": str(s.get("name", "")),
				"region_id": str(region_of.get(int(s.region), "")),
				"kind": str(s.kind),
				"seat_kind": str(s.get("seat_kind", "")) if s.get("seat_kind") != null else "",
				"seat_place": str(seat.get("id", "")),
				"places": places,
				"neighbours": nb,
				"population": 0.0,
				"own_value": {},
				"production_value": {},
				"production_class": {},
				"potential": {},
				"main_good": "",
				"secondary_goods": [],
				"goods_fixed": false,
				"slots": 0,
				"buildings": [],
				"modifiers": [],
				"dist": -1,
				"pass_to": [],
				"coast": bool(s.get("coast", false)),
				"river_tiles": int(s.get("river_tiles", 0)),
				"road_tiles": int(s.get("road_tiles", 0)),
				"next_building": 1,
				"access": 1.0,
				"infra": 0.0,
				"usage": 0.0,
				"infra_old": -1.0
			}
		)
	for p in db.all("places"):
		if str(p.get("province_id", "")) == "":
			of_place(gd, db, p)
	_follow_province_regions(gd, db)
	for v in db.all(TABLE):
		var pop: float = 0.0
		for pid in v.places:
			pop += float(db.get_record("places", str(pid)).get("local", {}).get("pop", 0.0))
		v["population"] = pop
		v["p0"] = pop
		v["capacity"] = pop
	_wild_hops(gd, db)


static func _follow_province_regions(_gd: GameData, db: WorldDB) -> void:
	for p in db.all("places"):
		var v: Dictionary = db.get_record(TABLE, str(p.get("province_id", "")))
		if v.is_empty() or str(v.region_id) == "" or str(v.region_id) == str(p.get("region_id", "")):
			continue
		var old: Dictionary = db.get_record("regions", str(p.get("region_id", "")))
		var new: Dictionary = db.get_record("regions", str(v.region_id))
		if not old.is_empty():
			old.places.erase(str(p.id))
			if str(p.get("holder", "")) != "" and str(p.get("holder", "")) == str(old.get("holder", "")):
				p["holder"] = str(new.get("holder", ""))
		if not Array(new.places).has(str(p.id)):
			new.places.append(str(p.id))
		p["region_id"] = str(v.region_id)


static func _wild_hops(gd: GameData, db: WorldDB) -> void:
	var frontier: Array = []
	for v in db.all(TABLE):
		if str(v.kind) == "settlement":
			v["dist"] = 0
			frontier.append(v)
	while not frontier.is_empty():
		var nxt: Array = []
		for v in frontier:
			for n in v.neighbours:
				var u: Dictionary = db.get_record(TABLE, str(n.province))
				if not u.is_empty() and int(u.dist) < 0 and str(u.region_id) == str(v.region_id):
					u["dist"] = int(v.dist) + 1
					nxt.append(u)
		frontier = nxt
	var hops: int = int(cfg(gd).get("wild_hops", 6))
	for v in db.all(TABLE):
		if str(v.kind) == "settlement" or int(v.dist) < 1 or int(v.dist) > hops:
			continue
		var near: Array = []
		var tot: float = 0.0
		for n in v.neighbours:
			var u: Dictionary = db.get_record(TABLE, str(n.province))
			if not u.is_empty() and int(u.dist) == int(v.dist) - 1 and str(u.region_id) == str(v.region_id):
				near.append([str(u.id), float(n.border)])
				tot += float(n.border)
		v["pass_to"] = near.map(func(x): return {"province": x[0], "share": float(x[1]) / maxf(tot, 1.0)})


static func _invalidate_flat(db: WorldDB) -> void:
	var of_v: Variant = own_flat_cache.get(db.get_instance_id())
	if of_v is Dictionary:
		(of_v as Dictionary)["ready"] = false
		(of_v as Dictionary)["native_geo_ready"] = false


## MapProduction's hook: adds [param value] of good [param good] produced at [param place] to its province's own value
## this season (a place with no province adds nothing here; it still counts in its region).
static func add_value(gd: GameData, db: WorldDB, place: Dictionary, good: String, value: float) -> void:
	var v: Dictionary = of_place(gd, db, place)
	if v.is_empty():
		return
	v.own_value[good] = float(v.own_value.get(good, 0.0)) + value
	_invalidate_flat(db)


## Clears every province's own value before MapProduction's season fills it.
static func clear_values(db: WorldDB) -> void:
	for v in db.all(TABLE):
		v["own_value"] = {}
	_invalidate_flat(db)


static func _csr_to_dict(
	flat: PackedFloat64Array,
	base: int,
	off: PackedInt32Array,
	gi_arr: PackedInt32Array,
	idx: int,
	gi_to_good: PackedStringArray
) -> Dictionary:
	var o0: int = off[idx]
	var o1: int = off[idx + 1]
	if o0 >= o1:
		return {}
	var out := {}
	for k in range(o0, o1):
		var gi: int = gi_arr[k]
		var gv: float = flat[base + gi]
		if gv != 0.0:
			out[gi_to_good[gi]] = gv
	return out


static func _nz_to_dict(
	flat: PackedFloat64Array, base: int, nz_list: Array, gi_to_good: PackedStringArray
) -> Dictionary:
	if nz_list.is_empty():
		return {}
	var out := {}
	for gi_v in nz_list:
		var gi: int = int(gi_v)
		var gv: float = flat[base + gi]
		if gv != 0.0:
			out[gi_to_good[gi]] = gv
	return out


## Commits native `NativeWorldGeo.step_map_production` outputs into Provinces' flat cache,
## materializing `own_value` dicts immediately when `lazy_pv` is false.
static func commit_native_map_production(
	gd: GameData, db: WorldDB, geo_bundle: Dictionary, mp_res: Dictionary, lazy_pv: bool = false
) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var bundle: Dictionary = prov_meta_bundle(gd, db)
	var gm: Dictionary = good_meta_map(gd)
	var all_v: Array = bundle.all_v
	var n_pv: int = all_v.size()
	var n_goods: int = int(geo_bundle.n_goods)
	var own_flat: PackedFloat64Array = mp_res.own_flat
	var own_nz_off: PackedInt32Array = mp_res.own_nz_offsets
	var own_nz_gi: PackedInt32Array = mp_res.own_nz_gi
	var gi_to_good: PackedStringArray = geo_bundle.gi_to_good
	if not lazy_pv:
		for pidx in n_pv:
			(all_v[pidx] as Dictionary)["own_value"] = _csr_to_dict(
				own_flat, pidx * n_goods, own_nz_off, own_nz_gi, pidx, gi_to_good
			)
	if own_flat_cache.size() >= _MAX_OWN_FLAT_CACHE_ENTRIES and not own_flat_cache.has(db_id):
		var dead: Array = []
		for k in own_flat_cache:
			if not is_instance_id_valid(int(k)):
				dead.append(k)
		for k in dead:
			own_flat_cache.erase(k)
		if own_flat_cache.size() >= _MAX_OWN_FLAT_CACHE_ENTRIES:
			own_flat_cache.clear()
	var d := {
		"n_pv": n_pv,
		"n_set": int(bundle.n_settled),
		"n_wild": int(bundle.n_wild),
		"n_goods": n_goods,
		"flat": own_flat,
		"own_nz_offsets": own_nz_off,
		"own_nz_gi": own_nz_gi,
		"native_own_csr": true,
		"native_prod_csr": false,
		"native_geo_ready": true,
		"geo_id": (geo_bundle.geo as RefCounted).get_instance_id(),
		"all_v": all_v,
		"set_v": bundle.set_v,
		"set_pidx": bundle.set_pidx,
		"wild_v": bundle.wild_v,
		"wild_pidx": bundle.wild_pidx,
		"gi_to_good": gi_to_good,
		"gi_to_ci": gm.gi_to_ci,
		"cls_names": gm.cls_names,
		"vid_to_pidx": bundle.vid_to_pidx,
		"good_gi": gm.good_gi,
		"ready": true,
		"dirty_dicts": lazy_pv,
		"dirty_cls": false,
	}
	own_flat_cache[db_id] = d
	return d


## Fast MapProduction hook: clears own_value and resets sparse integer-indexed province buffers in O(active_goods).
## When [param lazy_pv] is true (WorldTicker path), skips allocating 705 empty own_value dicts; call [method flush_values]
## before serializing or inspecting raw province good dicts.
static func begin_map_production(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var bundle: Dictionary = prov_meta_bundle(gd, db)
	var gm: Dictionary = good_meta_map(gd)
	var all_v: Array = bundle.all_v
	var n_pv: int = all_v.size()
	var n_set: int = int(bundle.n_settled)
	var n_goods: int = (gm.gi_to_good as PackedStringArray).size()
	var entry: Variant = own_flat_cache.get(db_id)
	var d: Dictionary
	if (
		entry is Dictionary
		and not bool((entry as Dictionary).get("native_own_csr", false))
		and int((entry as Dictionary).n_pv) == n_pv
		and int((entry as Dictionary).n_goods) == n_goods
		and int((entry as Dictionary).n_set) == n_set
	):
		d = entry as Dictionary
		var flat: PackedFloat64Array = d.flat
		d["flat"] = PackedFloat64Array()
		var nz: Array = d.nz
		for pidx in n_pv:
			var nzp: Array = nz[pidx]
			if not nzp.is_empty():
				var base: int = pidx * n_goods
				for gi in nzp:
					flat[base + int(gi)] = 0.0
				nzp.clear()
			if not lazy_pv:
				(all_v[pidx] as Dictionary)["own_value"] = {}
		d["flat"] = flat
		var p_used: PackedByteArray = d.prod_used
		var p_flat: PackedFloat64Array = d.prod_flat
		d["prod_used"] = PackedByteArray()
		d["prod_flat"] = PackedFloat64Array()
		var p_nz: Array = d.prod_nz
		for si in n_set:
			if p_used[si] == 1:
				var pnz: Array = p_nz[si]
				var pbase: int = si * n_goods
				for gi in pnz:
					p_flat[pbase + int(gi)] = 0.0
				pnz.clear()
				p_used[si] = 0
		d["prod_used"] = p_used
		d["prod_flat"] = p_flat
	else:
		var flat := PackedFloat64Array()
		flat.resize(n_pv * n_goods)
		var nz: Array = []
		nz.resize(n_pv)
		for pidx in n_pv:
			nz[pidx] = []
			if not lazy_pv:
				(all_v[pidx] as Dictionary)["own_value"] = {}
		var p_flat := PackedFloat64Array()
		p_flat.resize(n_set * n_goods)
		var p_nz: Array = []
		p_nz.resize(n_set)
		for si in n_set:
			p_nz[si] = []
		var p_used := PackedByteArray()
		p_used.resize(n_set)
		d = {
			"n_pv": n_pv,
			"n_set": n_set,
			"n_wild": int(bundle.n_wild),
			"n_goods": n_goods,
			"flat": flat,
			"nz": nz,
			"prod_flat": p_flat,
			"prod_nz": p_nz,
			"prod_used": p_used,
			"native_own_csr": false,
			"native_prod_csr": false,
			"native_geo_ready": false,
			"all_v": all_v,
			"set_v": bundle.set_v,
			"set_pidx": bundle.set_pidx,
			"wild_v": bundle.wild_v,
			"wild_pidx": bundle.wild_pidx,
			"gi_to_good": gm.gi_to_good,
			"gi_to_ci": gm.gi_to_ci,
			"cls_names": gm.cls_names,
			"vid_to_pidx": bundle.vid_to_pidx,
			"good_gi": gm.good_gi,
			"ready": true,
			"dirty_dicts": false,
			"dirty_cls": false,
		}
		own_flat_cache[db_id] = d
	d["ready"] = true
	d["native_geo_ready"] = false
	d["dirty_dicts"] = lazy_pv
	d["dirty_cls"] = false
	return d


## Materializes lazy `own_value`, `production_value`, `production_class`, and `potential` dicts from packed flat buffers before saving or UI queries.
static func flush_values(db: WorldDB) -> void:
	MapProduction.flush_lazy_herbs(db)
	var of_v: Variant = own_flat_cache.get(db.get_instance_id())
	if not (of_v is Dictionary):
		return
	var d: Dictionary = of_v as Dictionary
	var need_dicts: bool = bool(d.get("dirty_dicts", false))
	var need_cls: bool = bool(d.get("dirty_cls", false))
	if not need_dicts and not need_cls:
		return
	var n_pv: int = int(d.n_pv)
	var n_set: int = int(d.n_set)
	var n_wild: int = int(d.n_wild)
	var n_goods: int = int(d.n_goods)
	var flat: PackedFloat64Array = d.flat
	var all_v: Array = d.all_v
	var set_v: Array = d.set_v
	var set_pidx: PackedInt32Array = d.set_pidx
	var wild_v: Array = d.wild_v
	var wild_pidx: PackedInt32Array = d.wild_pidx
	var gi_to_good: PackedStringArray = d.gi_to_good
	var gi_to_ci: PackedInt32Array = d.gi_to_ci
	var cls_names: PackedStringArray = d.cls_names
	var n_cls: int = cls_names.size()
	if need_dicts:
		if bool(d.get("native_own_csr", false)):
			var own_off: PackedInt32Array = d.own_nz_offsets
			var own_gi: PackedInt32Array = d.own_nz_gi
			for pidx in n_pv:
				(all_v[pidx] as Dictionary)["own_value"] = _csr_to_dict(
					flat, pidx * n_goods, own_off, own_gi, pidx, gi_to_good
				)
		else:
			var nz: Array = d.nz
			for pidx in n_pv:
				(all_v[pidx] as Dictionary)["own_value"] = _nz_to_dict(flat, pidx * n_goods, nz[pidx], gi_to_good)
		if d.has("prod_used") and d.has("prod_flat"):
			var p_used: PackedByteArray = d.prod_used
			var p_flat: PackedFloat64Array = d.prod_flat
			if bool(d.get("native_prod_csr", false)):
				var p_off: PackedInt32Array = d.prod_nz_offsets
				var p_gi: PackedInt32Array = d.prod_nz_gi
				for si in n_set:
					var v: Dictionary = set_v[si]
					v["production_value"] = (
						_csr_to_dict(p_flat, si * n_goods, p_off, p_gi, si, gi_to_good)
						if p_used[si] == 1
						else v.own_value
					)
			else:
				var p_nz: Array = d.prod_nz
				for si in n_set:
					var v: Dictionary = set_v[si]
					v["production_value"] = (
						_nz_to_dict(p_flat, si * n_goods, p_nz[si], gi_to_good) if p_used[si] == 1 else v.own_value
					)
	if need_cls:
		var cls_flat_v: Variant = d.get("cls_flat", null)
		if cls_flat_v is PackedFloat64Array and (cls_flat_v as PackedFloat64Array).size() == n_pv * n_cls:
			var cls_flat: PackedFloat64Array = cls_flat_v as PackedFloat64Array
			for pidx in n_pv:
				var v: Dictionary = all_v[pidx]
				var by_c: Dictionary = v.production_class as Dictionary
				by_c.clear()
				var cbase: int = pidx * n_cls
				for ci in n_cls:
					var cv: float = cls_flat[cbase + ci]
					if cv != 0.0:
						by_c[cls_names[ci]] = cv
				v["potential"] = by_c
		else:
			var nz: Array = d.nz
			var p_flat: PackedFloat64Array = d.prod_flat
			var p_nz: Array = d.prod_nz
			var p_used: PackedByteArray = d.prod_used
			var f_cls := PackedFloat64Array()
			f_cls.resize(n_cls)
			for wi in n_wild:
				var v: Dictionary = wild_v[wi]
				var wpidx: int = wild_pidx[wi]
				var by_c: Dictionary = v.production_class as Dictionary
				by_c.clear()
				var wbase: int = wpidx * n_goods
				for gi_v in nz[wpidx]:
					var gi: int = int(gi_v)
					var gv: float = flat[wbase + gi]
					if gv != 0.0:
						f_cls[gi_to_ci[gi]] += gv
				# Inline drain: passing f_cls into a helper triggers COW and drops clears.
				for ci in n_cls:
					var cv: float = f_cls[ci]
					if cv != 0.0:
						f_cls[ci] = 0.0
						by_c[cls_names[ci]] = cv
				v["potential"] = by_c
			for si in n_set:
				var v: Dictionary = set_v[si]
				var by_c: Dictionary = v.production_class as Dictionary
				by_c.clear()
				var use_p: bool = p_used[si] == 1
				var src_arr: PackedFloat64Array = p_flat if use_p else flat
				var src_nz: Array = p_nz[si] if use_p else nz[set_pidx[si]]
				var sbase: int = (si if use_p else set_pidx[si]) * n_goods
				for gi_v in src_nz:
					var gi: int = int(gi_v)
					var gv: float = src_arr[sbase + gi]
					if gv != 0.0:
						f_cls[gi_to_ci[gi]] += gv
				for ci in n_cls:
					var cv: float = f_cls[ci]
					if cv != 0.0:
						f_cls[ci] = 0.0
						by_c[cls_names[ci]] = cv
				v["potential"] = by_c
	d["dirty_dicts"] = false
	d["dirty_cls"] = false


static func _pf64(n: int, v: float = 0.0) -> PackedFloat64Array:
	var a := PackedFloat64Array()
	a.resize(n)
	if v != 0.0:
		a.fill(v)
	return a


static func _pi32(n: int, v: int = 0) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(n)
	if v != 0:
		a.fill(v)
	return a


static func _pb(n: int, v: int = 0) -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(n)
	if v != 0:
		a.fill(v)
	return a


## Geometry/metadata helper `prov_meta_bundle` for [Provinces].
static func prov_meta_bundle(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pv: int = db.count(TABLE)
	var hit: Variant = prov_meta.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pv:
		return (hit as Array)[1] as Dictionary
	var cs: Dictionary = cfg(gd)
	var base_slots_map: Dictionary = cs.get("base_slots", {})
	var wild_slots_v: int = int(cs.get("wild_slots", 1))
	var a_cfg: Dictionary = cs.get("access", {})
	var infra0_map: Dictionary = a_cfg.get("infra0", {})
	var i_road: float = float(a_cfg.get("i_road", 40.0))
	var i_river: float = float(a_cfg.get("i_river", 25.0))
	var river_cap: int = int(a_cfg.get("river_cap", 20))
	var reg_ids := PackedStringArray()
	var reg_recs: Array = []
	var rid_to_ridx: Dictionary = {}
	for r_rec in db.all("regions"):
		var r_s: String = str(r_rec.id)
		rid_to_ridx[r_s] = reg_ids.size()
		reg_ids.append(r_s)
		reg_recs.append(r_rec)
	var all_rows: Array = []
	var all_v: Array = []
	var all_vid := PackedStringArray()
	var all_is_set := PackedByteArray()
	var set_v: Array = []
	var set_vid := PackedStringArray()
	var set_base := PackedInt32Array()
	var set_land := PackedFloat64Array()
	var set_ridx := PackedInt32Array()
	var set_pidx := PackedInt32Array()
	var set_places: Array = []
	var wild_v: Array = []
	var wild_vid := PackedStringArray()
	var wild_base := PackedInt32Array()
	var wild_ridx := PackedInt32Array()
	var wild_pidx := PackedInt32Array()
	var vid_to_sidx: Dictionary = {}
	var vid_to_pidx: Dictionary = {}
	var pidx: int = 0
	for v in db.all(TABLE):
		var settled: bool = str(v.kind) == "settlement"
		var vid: String = str(v.id)
		vid_to_pidx[vid] = pidx
		var ridx: int = int(rid_to_ridx.get(str(v.get("region_id", "")), -1))
		var sk: String = str(v.get("seat_kind", ""))
		var base_s: int = int(base_slots_map.get(sk, 0)) if settled else wild_slots_v
		var land_inf: float = (
			(
				float(infra0_map.get(sk, 100.0))
				+ i_road * float(v.get("road_tiles", 0))
				+ i_river * float(mini(int(v.get("river_tiles", 0)), river_cap))
			)
			if settled
			else 0.0
		)
		all_v.append(v)
		all_vid.append(vid)
		all_is_set.append(1 if settled else 0)
		all_rows.append([v, vid, settled])
		if settled:
			vid_to_sidx[vid] = set_v.size()
			var place_recs: Array = []
			for pid in v.get("places", []):
				var pl_r: Dictionary = db.get_record("places", str(pid))
				if not pl_r.is_empty():
					place_recs.append(pl_r)
			set_v.append(v)
			set_vid.append(vid)
			set_base.append(base_s)
			set_land.append(land_inf)
			set_ridx.append(ridx)
			set_pidx.append(pidx)
			set_places.append(place_recs)
		else:
			wild_v.append(v)
			wild_vid.append(vid)
			wild_base.append(base_s)
			wild_ridx.append(ridx)
			wild_pidx.append(pidx)
		pidx += 1
	var n_set: int = set_v.size()
	var n_wild: int = wild_v.size()
	var n_all_b: int = all_v.size()
	var n_regs_b: int = reg_ids.size()
	var pv_pidx_to_sidx := _pi32(n_all_b, -1)
	for si_map in n_set:
		pv_pidx_to_sidx[set_pidx[si_map]] = si_map
	var sc_reg_nz_goods: Array = []
	sc_reg_nz_goods.resize(n_regs_b)
	for ri_b in n_regs_b:
		sc_reg_nz_goods[ri_b] = []
	var bundle := {
		"all": all_rows,
		"all_v": all_v,
		"all_vid": all_vid,
		"all_is_set": all_is_set,
		"set_v": set_v,
		"set_vid": set_vid,
		"set_base": set_base,
		"set_land": set_land,
		"set_ridx": set_ridx,
		"set_pidx": set_pidx,
		"set_places": set_places,
		"set_inf_old": _pf64(n_set, -1.0),
		"set_prev_infra": _pf64(n_set, -1.0),
		"set_prev_acc": _pf64(n_set, -1.0),
		"set_prev_usage": _pf64(n_set, -1.0),
		"set_prev_ptot": _pf64(n_set, -1.0),
		"set_prev_slots": _pi32(n_set, -1),
		"set_prev_norm": _pb(n_set),
		"set_prev_smask": _pb(n_set, 255),
		"set_gfixed": _pb(n_set),
		"wild_v": wild_v,
		"wild_vid": wild_vid,
		"wild_base": wild_base,
		"wild_ridx": wild_ridx,
		"wild_pidx": wild_pidx,
		"wild_prev_slots": _pi32(n_wild, -1),
		"wild_prev_norm": _pb(n_wild),
		"wild_prev_smask": _pb(n_wild, 255),
		"wild_gfixed": _pb(n_wild),
		"vid_to_sidx": vid_to_sidx,
		"vid_to_pidx": vid_to_pidx,
		"n_settled": n_set,
		"n_wild": n_wild,
		"reg_ids": reg_ids,
		"reg_recs": reg_recs,
		"rid_to_ridx": rid_to_ridx,
		"n_regs": n_regs_b,
		"pop_units_ready": false,
		"mod_flags": _pb(n_all_b),
		"ev_active_mask": _pb(n_all_b),
		"mod_active_list": [],
		"ev_native_seeded": false,
		"pv_pidx_to_sidx": pv_pidx_to_sidx,
		"pv_mod_has": _pb(n_all_b),
		"pv_mod_struck": _pb(n_all_b),
		"pv_mod_prod_mult": _pf64(n_all_b * 4, 1.0),
		"pv_set_infra_mult": _pf64(n_set, 1.0),
		"pv_mod_dirty_pidx": [],
		"pv_set_pop": _pf64(n_set),
		"mod_flags_valid": false,
		"mod_flags_seeded": false,
		"last_ev_abs": -999999,
		"b_ver": -1,
		"b_standing": _pi32(n_all_b),
		"b_infra": _pf64(n_all_b),
		"b_capb": _pf64(n_all_b),
		"b_work": _pb(n_all_b),
		"sc_cls_buf": PackedFloat64Array(),
		"sc_war_ridx": _pb(n_regs_b),
		"sc_dl_has": _pb(n_regs_b),
		"sc_dl_herb": _pf64(n_regs_b),
		"sc_dl_ore": _pf64(n_regs_b),
		"sc_dl_beast": _pf64(n_regs_b),
		"sc_dl_spec": _pf64(n_regs_b),
		"sc_reg_acc_goods": PackedFloat64Array(),
		"sc_reg_nz_goods": sc_reg_nz_goods,
		"sc_reg_lost_c": PackedFloat64Array(),
		"sc_reg_wsum": _pf64(n_regs_b),
		"sc_reg_asum": _pf64(n_regs_b),
		"sc_n_goods": 0,
		"sc_n_cls": 0,
	}
	prov_meta[db_id] = [n_pv, bundle]
	return bundle


## Geometry/metadata helper `sync_bstats_packed` for [Provinces].
static func sync_bstats_packed(gd: GameData, db: WorldDB, bundle: Dictionary) -> void:
	var ver: int = ProvinceBuildings.bstats_version(db)
	var gp_sig: int = GreatProjects.state_signature(db)
	if int(bundle.b_ver) == ver and int(bundle.get("gp_sig", -1)) == gp_sig:
		return
	var bstats_map: Dictionary = ProvinceBuildings.cached_bldg_stats(gd, db)
	var gp_flows: Dictionary = GreatProjects.province_flow_maps(gd, db) if gp_sig != 0 else {}
	var gp_infra: Dictionary = gp_flows.get("infra", {}) if not gp_flows.is_empty() else {}
	var gp_capb: Dictionary = gp_flows.get("cap_b", {}) if not gp_flows.is_empty() else {}
	var has_gp_inf: bool = not gp_infra.is_empty()
	var has_gp_cap: bool = not gp_capb.is_empty()
	var has_b: bool = not bstats_map.is_empty()
	var all_vid: PackedStringArray = bundle.all_vid
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_capb: PackedFloat64Array = bundle.b_capb
	var b_work: PackedByteArray = bundle.b_work
	bundle["b_standing"] = PackedInt32Array()
	bundle["b_infra"] = PackedFloat64Array()
	bundle["b_capb"] = PackedFloat64Array()
	bundle["b_work"] = PackedByteArray()
	for i in all_vid.size():
		var vid_s: String = all_vid[i]
		var st: Variant = bstats_map.get(vid_s) if has_b else null
		if st != null:
			var sa: Array = st as Array
			b_standing[i] = int(sa[0])
			b_infra[i] = float(sa[1])
			b_capb[i] = float(sa[2])
			b_work[i] = 1 if bool(sa[3]) else 0
		else:
			b_standing[i] = 0
			b_infra[i] = 0.0
			b_capb[i] = 0.0
			b_work[i] = 0
		if has_gp_inf and gp_infra.has(vid_s):
			b_infra[i] += float(gp_infra[vid_s])
		if has_gp_cap and gp_capb.has(vid_s):
			b_capb[i] += float(gp_capb[vid_s])
	bundle["b_standing"] = b_standing
	bundle["b_infra"] = b_infra
	bundle["b_capb"] = b_capb
	bundle["b_work"] = b_work
	bundle["b_ver"] = ver
	bundle["gp_sig"] = gp_sig


## Geometry/metadata helper `gp_herb_good` for [Provinces].
static func gp_herb_good(gd: GameData, db: WorldDB, v: Dictionary) -> String:
	for raw_pid in Array(v.get("places", [])):
		var loc_v: Variant = db.peek_record("places", str(raw_pid)).get("local", null)
		if loc_v is Dictionary:
			var hs_v: Variant = (loc_v as Dictionary).get("herbs", null)
			if hs_v is Array and not (hs_v as Array).is_empty():
				var first_h: String = str(((hs_v as Array)[0] as Dictionary).get("herb", ""))
				if first_h != "":
					return first_h
	var herbs: Array = gd.herbs()
	return str((herbs[0] as Dictionary).get("id", "ngung_khi_thao")) if not herbs.is_empty() else "ngung_khi_thao"


## Geometry/metadata helper `gp_herb_gi` for [Provinces].
static func gp_herb_gi(gd: GameData, db: WorldDB, v: Dictionary, good_gi: Dictionary) -> int:
	var gname: String = gp_herb_good(gd, db, v)
	if good_gi.has(gname):
		return int(good_gi[gname])
	if good_gi.has("ngung_khi_thao"):
		return int(good_gi["ngung_khi_thao"])
	for k in good_gi.keys():
		if WorldEconomy.kind_of(gd, str(k)) == "herb":
			return int(good_gi[k])
	return -1


## Geometry/metadata helper `decode_state_mask` for [Provinces].
static func decode_state_mask(sm: int) -> Array:
	if sm == 0:
		return ["normal"]
	var out: Array = []
	if (sm & 1) != 0:
		out.append("under_connected")
	if (sm & 2) != 0:
		out.append("struck")
	if (sm & 4) != 0:
		out.append("war_touched")
	return out


## Geometry/metadata helper `wild_direct_rows` for [Provinces].
static func wild_direct_rows(gd: GameData, db: WorldDB, bundle: Dictionary = {}) -> Array:
	var key: int = db.get_instance_id()
	var n_pv: int = db.count(TABLE)
	var hit: Variant = wild_direct.get(key)
	if hit is Array and int((hit as Array)[0]) == n_pv:
		return (hit as Array)[1] as Array
	if bundle.is_empty():
		bundle = prov_meta_bundle(gd, db)
	var vid_to_sidx: Dictionary = bundle.vid_to_sidx
	var vid_to_pidx: Dictionary = bundle.vid_to_pidx
	var ordered: Array = _wild_order(db)
	var shares_of := {}
	for i in range(ordered.size() - 1, -1, -1):
		var row: Array = ordered[i]
		var sh_map := {}
		for t in row[1]:
			var to_id: String = str(t[0])
			var sh: float = float(t[1])
			if bool(t[2]):
				sh_map[to_id] = float(sh_map.get(to_id, 0.0)) + sh
			else:
				var sub: Variant = shares_of.get(to_id)
				if sub is Dictionary:
					for sid in sub as Dictionary:
						sh_map[sid] = float(sh_map.get(sid, 0.0)) + sh * float((sub as Dictionary)[sid])
		shares_of[str(row[0].id)] = sh_map
	var out: Array = []
	for row in ordered:
		var wid: String = str(row[0].id)
		var sh_map: Dictionary = shares_of.get(wid, {})
		if sh_map.is_empty():
			continue
		var t_sidx := PackedInt32Array()
		var t_sh := PackedFloat64Array()
		for sid in sh_map:
			var sidx_v: Variant = vid_to_sidx.get(str(sid))
			if sidx_v != null:
				t_sidx.append(int(sidx_v))
				t_sh.append(float(sh_map[sid]))
		if not t_sidx.is_empty():
			out.append([row[0], t_sidx, t_sh, int(vid_to_pidx.get(wid, 0))])
	wild_direct[key] = [n_pv, out]
	return out


static func _wild_order(db: WorldDB) -> Array:
	var key: int = db.get_instance_id()
	if order_cache.has(key):
		return order_cache[key]
	var wild: Array = db.all(TABLE).filter(
		func(v): return str(v.kind) != "settlement" and not Array(v.pass_to).is_empty()
	)
	wild.sort_custom(
		func(a, b): return int(a.dist) > int(b.dist) or (int(a.dist) == int(b.dist) and str(a.id) < str(b.id))
	)
	var rows: Array = []
	for v in wild:
		rows.append(
			[
				v,
				Array(v.pass_to).map(
					func(t):
						return [
							str(t.province),
							float(t.share),
							str(db.get_record(TABLE, str(t.province)).get("kind", "")) == "settlement"
						])
			]
		)
	order_cache[key] = rows
	return rows


## Geometry/metadata helper `staple_cover` for [Provinces].
static func staple_cover(db: WorldDB, v: Dictionary) -> float:
	var mid: String = WorldEconomy.market_of_region(db, db.get_record("regions", str(v.get("region_id", ""))))
	var m: Dictionary = db.get_record(WorldEconomy.TABLE, mid) if mid != "" else {}
	var sum: float = 0.0
	var n: int = 0
	for k in m.get("classes", {}):
		var ks: String = str(k)
		if ks == "herb1" or ks == "beast1":
			sum += float(m.classes[k].get("cover", 1.0))
			n += 1
	return sum / float(n) if n > 0 else 1.0


static func _at_war(db: WorldDB, v: Dictionary) -> bool:
	var s: Dictionary = db.get_record(
		"sects", str(db.get_record("regions", str(v.get("region_id", ""))).get("holder", ""))
	)
	return not s.is_empty() and not Array(s.get("wars", [])).is_empty()


## F6 (Stage 6): computes infrastructure, usage, and access on [param v]. Writes v.infra, v.usage, v.access.
static func access(gd: GameData, db: WorldDB, v: Dictionary, prod: Dictionary) -> void:
	var a: Dictionary = cfg(gd).get("access", {})
	var land: float = (
		float(a.get("infra0", {}).get(str(v.seat_kind), 100.0))
		+ float(a.get("i_road", 40.0)) * float(v.get("road_tiles", 0))
		+ float(a.get("i_river", 25.0)) * float(mini(int(v.get("river_tiles", 0)), int(a.get("river_cap", 20))))
	)
	var built: float = 0.0
	for b in v.get("buildings", []):
		built += (
			float(ProvinceBuildings.kind(gd, str(b.kind)).get("infra", 0.0)) * float(ProvinceBuildings.effective(gd, b))
		)
	if db.count(GreatProjects.TABLE) > 0:
		built += GreatProjects.province_infra_bonus(gd, db, str(v.get("id", "")))
	var by_kind := {}
	for g in prod:
		var k: String = WorldEconomy.kind_of(gd, str(g))
		by_kind[k] = float(by_kind.get(k, 0.0)) + float(prod[g])
	var reg: Dictionary = db.get_record("regions", str(v.get("region_id", "")))
	var need: Dictionary = reg.get("d_loc", {})
	var share: float = (
		float(v.get("population", 0.0)) / maxf(float(reg.get("pop_units", 0.0)), 1e-9) if not need.is_empty() else 0.0
	)
	var usage: float = 0.0
	var kinds := {}
	for k in by_kind:
		kinds[k] = true
	for k in need:
		kinds[k] = true
	var raw_kinds: Array = a.get("raw_kinds", ["herb", "ore", "beast", "special"])
	for k in kinds:
		if str(k) in raw_kinds:
			usage += absf(float(by_kind.get(k, 0.0)) - float(need.get(k, 0.0)) * share)
	if float(v.get("infra_old", -1.0)) < 0.0:
		var u0: float = 0.0
		for k in by_kind:
			u0 += float(by_kind[k])
		v["infra_old"] = maxf(0.0, float(a.get("start_access_min", 0.5)) * u0 - (land + built))
	var infra: float = (land + built + float(v.infra_old)) * mult_of(v, "infra", "")
	v["infra"] = infra
	v["usage"] = usage
	v["access"] = 1.0 if usage <= infra else infra / usage


## Before the economy reads them: each region's settlement population units (for D_loc shares), once a season.
static func region_pop(db: WorldDB) -> void:
	for r in db.all("regions"):
		r["pop_units"] = 0.0
	for v in db.all(TABLE):
		if str(v.kind) == "settlement":
			var r: Dictionary = db.get_record("regions", str(v.get("region_id", "")))
			if not r.is_empty():
				r["pop_units"] = float(r.pop_units) + float(v.get("population", 0.0))
	var pm: Variant = prov_meta.get(db.get_instance_id())
	if pm is Array:
		((pm as Array)[1] as Dictionary)["pop_units_ready"] = true


## Rule 12: the factor of province [param v]'s modifiers on [param stat] for good kind [param scope] ("" for any):
## max(0, 1 + sum of inc) x prod of max(0, 1 + more). A modifier with no scope applies to every kind.
static func mult_of(v: Dictionary, stat: String, scope: String) -> float:
	var inc: float = 0.0
	var more: float = 1.0
	for m in v.get("modifiers", []):
		if str(m.get("stat", "")) != stat:
			continue
		if str(m.get("scope", "")) != "" and str(m.get("scope", "")) != scope:
			continue
		if str(m.get("kind", "inc")) == "more":
			more *= maxf(0.0, 1.0 + float(m.value))
		else:
			inc += float(m.value)
	return maxf(0.0, 1.0 + inc) * more


## F4's modifiers on a production dict ({good: value}): each good by its kind's production factor.
static func modified(gd: GameData, v: Dictionary, prod: Dictionary) -> Dictionary:
	if Array(v.get("modifiers", [])).is_empty():
		return Dictionary(prod).duplicate()
	var out := {}
	for g in prod:
		out[g] = float(prod[g]) * mult_of(v, "production", WorldEconomy.kind_of(gd, str(g)))
	return out


## Whether an event modifier of [param event] is active on [param v].
static func has_event(v: Dictionary, event: String) -> bool:
	for m in v.get("modifiers", []):
		if str(m.get("event", "")) == event:
			return true
	return false


## The province states (States table): any of under_connected, struck, war_touched; normal when none holds.
static func states(gd: GameData, db: WorldDB, v: Dictionary) -> Array:
	var out: Array = []
	if (
		str(v.kind) == "settlement"
		and float(v.get("access", 1.0)) < float(cfg(gd).get("events", {}).get("strained_access", 0.7))
	):
		out.append("under_connected")
	for m in v.get("modifiers", []):
		if str(m.get("event", "")) != "":
			out.append("struck")
			break
	if _at_war(db, v):
		out.append("war_touched")
	return out if not out.is_empty() else ["normal"]


## Geometry/metadata helper `fix_goods` for [Provinces].
static func fix_goods(cs: Dictionary, v: Dictionary, by_class: Dictionary) -> void:
	var rows: Array = []
	for k in by_class:
		rows.append([str(k), float(by_class[k])])
	rows.sort_custom(
		func(a, b): return float(a[1]) > float(b[1]) or (float(a[1]) == float(b[1]) and str(a[0]) < str(b[0]))
	)
	if rows.is_empty() or float(rows[0][1]) <= 0.0:
		return
	v["main_good"] = str(rows[0][0])
	var sec: Array = []
	var share: float = float(cs.get("secondary_share", 0.35)) * float(rows[0][1])
	for i in range(1, mini(3, rows.size())):
		if float(rows[i][1]) >= share:
			sec.append(str(rows[i][0]))
	v["secondary_goods"] = sec
	v["goods_fixed"] = true
