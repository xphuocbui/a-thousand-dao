class_name Provinces
extends RefCounted

## Provinces as live world records (design/gdd/provinces.md; ADR-0008; production/plans/provinces-runtime.md Stage 1,
## "in shadow": the province contract is published beside the region one and nothing reads it yet).
## - [method build]: world generation makes the provinces table from the static shapes (world_provinces.json) and gives
##   every place a province_id (a place outside every listed province, such as a lake, takes the province of its
##   nearest land tile).
## - [method add_value]: MapProduction adds each place's season output (base value per good) to its province, in the
##   same loop that fills the region totals, so the two sum alike by construction.
## - [method season]: after MapProduction, before the economy (ADR-0008 decision 4): F2 passes wilderness output to the
##   settlement provinces of the same region by shared border, hop by hop within wild_hops; F4 production (places +
##   wilderness share; the building term is 0 until Stage 2, no modifiers until Stage 7); F1 goods fixed at the first
##   season; F5 slots. Population stays the settlements' start value until Stage 5 (F3).
## Knobs: assets/data/provinces.json.
##
## Usage:
## [codeblock]
## Provinces.build(gd, db)                       # WorldBuilder, after the places
## Provinces.season(gd, db)                      # WorldTicker, after MapProduction.season
## var v: Dictionary = Provinces.of_place(gd, db, place)
## [/codeblock]

const FILE := "provinces"
const TABLE := "provinces"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _MAX_OWN_FLAT_CACHE_ENTRIES: int = 16

static var _ids: PackedByteArray = PackedByteArray()
static var _ids_path: String = ""
static var _order: Dictionary = {}   # WorldDB instance id -> [wilderness records farthest first, with their targets]
static var _wild_direct: Dictionary = {} # WorldDB instance id -> [n_pv, [[wild_rec, [[settle_idx, total_share]]]]]
static var _prov_meta: Dictionary = {}   # db_id -> [count_provs, {all, settled, wild, vid_to_sidx, n_settled}]
static var _prov_hash_cache: Dictionary = {} # db_id -> [seed_s, n_pv, all_h: PackedInt64Array, set_h: PackedInt64Array]
static var _class: Dictionary = {}   # good id -> raw class (data: never changes in a run)
static var _good_meta: Dictionary = {} # gd_id -> {cls_names, cls_kind, good_cidx, cls_to_idx, good_cls, good_kind, good_gi, gi_to_good, gi_to_ci, good_ck}
static var _econ_cache: Dictionary = {} # db_id -> pre-aggregated region production/access snapshot for WorldEconomy._inputs
static var _under_access: Dictionary = {} # db_id -> {vid: v} settlement provinces with access < 1.0 (updated each _season)
static var _own_flat_cache: Dictionary = {} # db_id -> {n_pv, n_goods, flat: PackedFloat64Array, nz: Array[Array], ready: bool}
static var _ev_cfg_gd_id: int = 0
static var _ev_cfg_cache: Dictionary = {}
static var _ev_rng: RandomNumberGenerator = null


static func last_econ_cache(db: WorldDB) -> Dictionary:
	return _econ_cache.get(db.get_instance_id(), {})


static func under_access_map(db: WorldDB) -> Variant:
	return _under_access.get(db.get_instance_id(), null)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_order.erase(db_id)
	_wild_direct.erase(db_id)
	_prov_meta.erase(db_id)
	_prov_hash_cache.erase(db_id)
	_econ_cache.erase(db_id)
	_under_access.erase(db_id)
	_own_flat_cache.erase(db_id)


static func _good_meta_map(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var m: Variant = _good_meta.get(gid)
	if m != null:
		return m as Dictionary
	var cls_names := PackedStringArray()
	var cls_kind := PackedInt32Array()
	var cls_to_idx := {}
	for cid in WorldEconomy.class_ids(gd):
		var cs: String = str(cid)
		cls_to_idx[cs] = cls_names.size()
		cls_names.append(cs)
		var gk: String = WorldEconomy.kind_of_class(cs)
		cls_kind.append(0 if gk == "herb" else (1 if gk == "ore" else (2 if gk == "beast" else (3 if gk == "special" else -1))))
	var good_cidx := {}
	var good_cls := {}
	var good_kind := {}
	var good_gi := {}
	var good_ck := {}
	var gi_to_good := PackedStringArray()
	var gi_to_ci := PackedInt32Array()
	for h in gd.file("items_herbs").get("herbs", []):
		var hid: String = str(h.id)
		if good_gi.has(hid):
			continue
		var hc: String = WorldEconomy.class_of(gd, hid)
		if not cls_to_idx.has(hc):
			cls_to_idx[hc] = cls_names.size()
			cls_names.append(hc)
			cls_kind.append(0)
		var hci: int = int(cls_to_idx[hc])
		var hgi: int = gi_to_good.size()
		good_gi[hid] = hgi
		gi_to_good.append(hid)
		gi_to_ci.append(hci)
		good_cidx[hid] = hci
		good_cls[hid] = hc
		good_kind[hid] = 0
		good_ck[hid] = [hc, 0, hgi, hci]
	for mat in gd.materials():
		var mid: String = str(mat.id)
		if not good_gi.has(mid):
			var mc: String = WorldEconomy.class_of(gd, mid)
			var mk: String = WorldEconomy.kind_of(gd, mid)
			var mki: int = 0 if mk == "herb" else (1 if mk == "ore" else (2 if mk == "beast" else (3 if mk == "special" else -1)))
			if not cls_to_idx.has(mc):
				cls_to_idx[mc] = cls_names.size()
				cls_names.append(mc)
				cls_kind.append(mki)
			var mci: int = int(cls_to_idx[mc])
			var mgi: int = gi_to_good.size()
			good_gi[mid] = mgi
			gi_to_good.append(mid)
			gi_to_ci.append(mci)
			good_cidx[mid] = mci
			good_cls[mid] = mc
			good_kind[mid] = mki
			good_ck[mid] = [mc, mki, mgi, mci]
	var out := {
		"cls_names": cls_names,
		"cls_kind": cls_kind,
		"good_cidx": good_cidx,
		"cls_to_idx": cls_to_idx,
		"good_cls": good_cls,
		"good_kind": good_kind,
		"good_gi": good_gi,
		"gi_to_good": gi_to_good,
		"gi_to_ci": gi_to_ci,
		"good_ck": good_ck,
	}
	_good_meta[gid] = out
	return out


static func _register_good(gd: GameData, gm_bundle: Dictionary, g_s: String) -> int:
	var good_gi: Dictionary = gm_bundle.good_gi
	var hit: Variant = good_gi.get(g_s)
	if hit != null:
		return int(hit)
	var mc: String = WorldEconomy.class_of(gd, g_s)
	var mk: String = WorldEconomy.kind_of(gd, g_s)
	var mki: int = 0 if mk == "herb" else (1 if mk == "ore" else (2 if mk == "beast" else (3 if mk == "special" else -1)))
	var cls_to_idx: Dictionary = gm_bundle.cls_to_idx
	var cls_names: PackedStringArray = gm_bundle.cls_names
	var cls_kind: PackedInt32Array = gm_bundle.cls_kind
	if not cls_to_idx.has(mc):
		cls_to_idx[mc] = cls_names.size()
		cls_names.append(mc)
		cls_kind.append(mki)
		gm_bundle["cls_names"] = cls_names
		gm_bundle["cls_kind"] = cls_kind
	var mci: int = int(cls_to_idx[mc])
	var gi_to_good: PackedStringArray = gm_bundle.gi_to_good
	var gi_to_ci: PackedInt32Array = gm_bundle.gi_to_ci
	var mgi: int = gi_to_good.size()
	gi_to_good.append(g_s)
	gi_to_ci.append(mci)
	gm_bundle["gi_to_good"] = gi_to_good
	gm_bundle["gi_to_ci"] = gi_to_ci
	good_gi[g_s] = mgi
	gm_bundle.good_cidx[g_s] = mci
	gm_bundle.good_cls[g_s] = mc
	gm_bundle.good_kind[g_s] = mki
	gm_bundle.good_ck[g_s] = [mc, mki, mgi, mci]
	return mgi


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
	for r in db.all("regions"):
		region_of[int(r.get("continent_id", -1))] = str(r.id)
	var place_of := {}
	for p in db.all("places"):
		if p.has("continent_id"):
			place_of[int(p.continent_id)] = p
	var key_to := {}
	for s in shapes:
		key_to[str(s.key)] = rid(int(s.id))
	for s in shapes:
		var v: String = rid(int(s.id))
		var places: Array = []
		for q in s.get("places", []):
			if not q.has("id"):
				continue
			var p: Dictionary = place_of.get(int(q.id), {})
			if p.is_empty():
				continue
			p["province_id"] = v
			places.append(str(p.id))
		var seat: Dictionary = place_of.get(int(s.seat_place), {}) if s.get("seat_place") != null else {}
		var nb: Array = []
		for n in s.get("neighbours", []):
			if key_to.has(str(n.province)):
				nb.append({"province": key_to[str(n.province)], "border": int(n.get("border_tiles", 1))})
		db.add(TABLE, {"id": v, "key": str(s.key), "name": str(s.get("name", "")), "region_id": str(region_of.get(int(s.region), "")),
			"kind": str(s.kind), "seat_kind": str(s.get("seat_kind", "")) if s.get("seat_kind") != null else "",
			"seat_place": str(seat.get("id", "")), "places": places, "neighbours": nb,
			"population": 0.0, "own_value": {}, "production_value": {}, "production_class": {}, "potential": {},
			"main_good": "", "secondary_goods": [], "goods_fixed": false, "slots": 0, "buildings": [], "modifiers": [],
			"dist": -1, "pass_to": [], "coast": bool(s.get("coast", false)), "river_tiles": int(s.get("river_tiles", 0)),
			"road_tiles": int(s.get("road_tiles", 0)), "next_building": 1, "access": 1.0, "infra": 0.0, "usage": 0.0,
			"infra_old": -1.0})
	for p in db.all("places"):   # the lakes and any place no shape lists
		if str(p.get("province_id", "")) == "":
			of_place(gd, db, p)
	_follow_province_regions(gd, db)
	for v in db.all(TABLE):   # F3's start: the settlements' population (Travel & Map H2), fixed until Stage 5
		var pop: float = 0.0
		for pid in v.places:
			pop += float(db.get_record("places", str(pid)).get("local", {}).get("pop", 0.0))
		v["population"] = pop
		v["p0"] = pop
		v["capacity"] = pop
	_wild_hops(gd, db)


# The places in a province of another region join that region (user decision 2026-11-24: the 15 border places follow
# their province); a place its old region's holder held passes to the new region's holder.
static func _follow_province_regions(gd: GameData, db: WorldDB) -> void:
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


# F2's routes, fixed by the land: each province's hops from the nearest settlement province of its region (breadth first
# over shared borders) and, for a wilderness province within wild_hops, its shares to the neighbours one hop nearer,
# by border length.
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


## MapProduction's hook: adds [param value] of good [param good] produced at [param place] to its province's own value
## this season (a place with no province adds nothing here; it still counts in its region).
static func add_value(gd: GameData, db: WorldDB, place: Dictionary, good: String, value: float) -> void:
	var v: Dictionary = of_place(gd, db, place)
	if v.is_empty():
		return
	v.own_value[good] = float(v.own_value.get(good, 0.0)) + value
	var of_v: Variant = _own_flat_cache.get(db.get_instance_id())
	if of_v is Dictionary:
		var of_d: Dictionary = of_v as Dictionary
		of_d["ready"] = false
		of_d["native_geo_ready"] = false


## Clears every province's own value before MapProduction's season fills it.
static func clear_values(db: WorldDB) -> void:
	for v in db.all(TABLE):
		v["own_value"] = {}
	var of_v: Variant = _own_flat_cache.get(db.get_instance_id())
	if of_v is Dictionary:
		var of_d: Dictionary = of_v as Dictionary
		of_d["ready"] = false
		of_d["native_geo_ready"] = false


## Commits native `NativeWorldGeo.step_map_production` outputs into Provinces' flat cache,
## materializing `own_value` dicts immediately when `lazy_pv` is false.
static func commit_native_map_production(gd: GameData, db: WorldDB, geo_bundle: Dictionary, mp_res: Dictionary, lazy_pv: bool = false) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var bundle: Dictionary = _prov_meta_bundle(gd, db)
	var gm: Dictionary = _good_meta_map(gd)
	var all_v: Array = bundle.all_v
	var n_pv: int = all_v.size()
	var n_set: int = int(bundle.n_settled)
	var n_goods: int = int(geo_bundle.n_goods)
	var own_flat: PackedFloat64Array = mp_res.own_flat
	var own_nz_off: PackedInt32Array = mp_res.own_nz_offsets
	var own_nz_gi: PackedInt32Array = mp_res.own_nz_gi
	var gi_to_good: PackedStringArray = geo_bundle.gi_to_good
	if not lazy_pv:
		for pidx in n_pv:
			var v: Dictionary = all_v[pidx]
			var o0: int = own_nz_off[pidx]
			var o1: int = own_nz_off[pidx + 1]
			if o0 >= o1:
				v["own_value"] = {}
			else:
				var ov := {}
				var base: int = pidx * n_goods
				for k in range(o0, o1):
					var gi: int = own_nz_gi[k]
					var gv: float = own_flat[base + gi]
					if gv != 0.0:
						ov[gi_to_good[gi]] = gv
				v["own_value"] = ov
	if _own_flat_cache.size() >= _MAX_OWN_FLAT_CACHE_ENTRIES and not _own_flat_cache.has(db_id):
		var dead: Array = []
		for k in _own_flat_cache:
			if not is_instance_id_valid(int(k)):
				dead.append(k)
		for k in dead:
			_own_flat_cache.erase(k)
		if _own_flat_cache.size() >= _MAX_OWN_FLAT_CACHE_ENTRIES:
			_own_flat_cache.clear()
	var d := {
		"n_pv": n_pv,
		"n_set": n_set,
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
	_own_flat_cache[db_id] = d
	return d


## Fast MapProduction hook: clears own_value and resets sparse integer-indexed province buffers in O(active_goods).
## When [param lazy_pv] is true (WorldTicker path), skips allocating 705 empty own_value dicts; call [method flush_values]
## before serializing or inspecting raw province good dicts.
static func begin_map_production(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var bundle: Dictionary = _prov_meta_bundle(gd, db)
	var gm: Dictionary = _good_meta_map(gd)
	var all_v: Array = bundle.all_v
	var n_pv: int = all_v.size()
	var n_set: int = int(bundle.n_settled)
	var n_goods: int = (gm.gi_to_good as PackedStringArray).size()
	var entry: Variant = _own_flat_cache.get(db_id)
	var d: Dictionary
	if entry is Dictionary and not bool((entry as Dictionary).get("native_own_csr", false)) and int((entry as Dictionary).n_pv) == n_pv and int((entry as Dictionary).n_goods) == n_goods and int((entry as Dictionary).n_set) == n_set:
		d = entry as Dictionary
		var flat: PackedFloat64Array = d.flat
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
		var p_used: PackedByteArray = d.prod_used
		var p_flat: PackedFloat64Array = d.prod_flat
		var p_nz: Array = d.prod_nz
		for si in n_set:
			if p_used[si] == 1:
				var pnz: Array = p_nz[si]
				var pbase: int = si * n_goods
				for gi in pnz:
					p_flat[pbase + int(gi)] = 0.0
				pnz.clear()
				p_used[si] = 0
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
		_own_flat_cache[db_id] = d
	d["ready"] = true
	d["native_geo_ready"] = false
	d["dirty_dicts"] = lazy_pv
	d["dirty_cls"] = false
	return d


## Materializes lazy `own_value`, `production_value`, `production_class`, and `potential` dicts from packed flat buffers before saving or UI queries.
static func flush_values(db: WorldDB) -> void:
	var of_v: Variant = _own_flat_cache.get(db.get_instance_id())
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
	var is_own_csr: bool = bool(d.get("native_own_csr", false))
	var is_prod_csr: bool = bool(d.get("native_prod_csr", false))
	if need_dicts:
		if is_own_csr:
			var own_off: PackedInt32Array = d.own_nz_offsets
			var own_gi: PackedInt32Array = d.own_nz_gi
			for pidx in n_pv:
				var v: Dictionary = all_v[pidx]
				var o0: int = own_off[pidx]
				var o1: int = own_off[pidx + 1]
				if o0 >= o1:
					v["own_value"] = {}
				else:
					var ov := {}
					var base: int = pidx * n_goods
					for k in range(o0, o1):
						var gi: int = own_gi[k]
						var gv: float = flat[base + gi]
						if gv != 0.0:
							ov[gi_to_good[gi]] = gv
					v["own_value"] = ov
		else:
			var nz: Array = d.nz
			for pidx in n_pv:
				var v: Dictionary = all_v[pidx]
				var nzp: Array = nz[pidx]
				if nzp.is_empty():
					v["own_value"] = {}
				else:
					var ov := {}
					var base: int = pidx * n_goods
					for gi_v in nzp:
						var gi: int = int(gi_v)
						var gv: float = flat[base + gi]
						if gv != 0.0:
							ov[gi_to_good[gi]] = gv
					v["own_value"] = ov
		if d.has("prod_used") and d.has("prod_flat"):
			var p_used: PackedByteArray = d.prod_used
			var p_flat: PackedFloat64Array = d.prod_flat
			if is_prod_csr:
				var p_off: PackedInt32Array = d.prod_nz_offsets
				var p_gi: PackedInt32Array = d.prod_nz_gi
				for si in n_set:
					var v: Dictionary = set_v[si]
					if p_used[si] == 1:
						var pv := {}
						var pbase: int = si * n_goods
						var po0: int = p_off[si]
						var po1: int = p_off[si + 1]
						for k in range(po0, po1):
							var gi: int = p_gi[k]
							var gv: float = p_flat[pbase + gi]
							if gv != 0.0:
								pv[gi_to_good[gi]] = gv
						v["production_value"] = pv
					else:
						v["production_value"] = v.own_value
			else:
				var p_nz: Array = d.prod_nz
				for si in n_set:
					var v: Dictionary = set_v[si]
					if p_used[si] == 1:
						var pv := {}
						var pnz: Array = p_nz[si]
						var pbase: int = si * n_goods
						for gi_v in pnz:
							var gi: int = int(gi_v)
							var gv: float = p_flat[pbase + gi]
							if gv != 0.0:
								pv[gi_to_good[gi]] = gv
						v["production_value"] = pv
					else:
						v["production_value"] = v.own_value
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
				var nzw: Array = nz[wpidx]
				var by_c: Dictionary = v.production_class as Dictionary
				by_c.clear()
				if not nzw.is_empty():
					var wbase: int = wpidx * n_goods
					for gi_v in nzw:
						var gi: int = int(gi_v)
						var gv: float = flat[wbase + gi]
						if gv != 0.0:
							f_cls[gi_to_ci[gi]] += gv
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
				if p_used[si] == 1:
					var pnz: Array = p_nz[si]
					var pbase: int = si * n_goods
					for gi_v in pnz:
						var gi: int = int(gi_v)
						var gv: float = p_flat[pbase + gi]
						if gv != 0.0:
							f_cls[gi_to_ci[gi]] += gv
				else:
					var spidx: int = set_pidx[si]
					var nzs: Array = nz[spidx]
					var sbase: int = spidx * n_goods
					for gi_v in nzs:
						var gi: int = int(gi_v)
						var gv: float = flat[sbase + gi]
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


## One season (rule 13 steps 3 and 5 in shadow): F2 and F4 production per province from MapProduction's own values,
## F1 goods (fixed at the first season), F5 slots. Returns nothing; the records carry the contract.
static func season(gd: GameData, db: WorldDB, season_i: int = -1, year: int = 0, lazy_pv: bool = false) -> void:
	if db.count(TABLE) == 0:
		return
	if season_i >= 0:
		events(gd, db, year, season_i, lazy_pv)   # Stage 7: modifiers age, new shocks strike
		if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			GreatProjects.season_step(gd, db, year, season_i)   # S6 step 1: sparse Great Projects tick (native & GDScript parity)
	if season_i == 0:
		yearly(gd, db)   # rule 13 step 2: population + region pop_units, once a year in Spring (Stage 5)
	elif season_i < 0:
		region_pop(db)
	else:
		# Population only changes in Spring (season_i == 0); recompute only if any region lacks pop_units yet.
		var b_pop: Dictionary = _prov_meta_bundle(gd, db)
		if not bool(b_pop.get("pop_units_ready", false)):
			var need_pop: bool = false
			for r in b_pop.reg_recs:
				if not (r as Dictionary).has("pop_units"):
					need_pop = true
					break
			if need_pop:
				region_pop(db)
			b_pop["pop_units_ready"] = true
	_season(gd, db, lazy_pv)
	ProvinceBuildings.tally_halls(gd, db, lazy_pv)   # Stage 4: the halls' totals for the hooks


static func _prov_meta_bundle(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pv: int = db.count(TABLE)
	var hit: Variant = _prov_meta.get(db_id)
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
		var v_rid: String = str(v.get("region_id", ""))
		var ridx: int = int(rid_to_ridx.get(v_rid, -1))
		var sk: String = str(v.get("seat_kind", ""))
		var base_s: int = int(base_slots_map.get(sk, 0)) if settled else wild_slots_v
		var land_inf: float = (float(infra0_map.get(sk, 100.0)) + i_road * float(v.get("road_tiles", 0)) + i_river * float(mini(int(v.get("river_tiles", 0)), river_cap))) if settled else 0.0
		all_v.append(v)
		all_vid.append(vid)
		all_is_set.append(1 if settled else 0)
		all_rows.append([v, vid, settled])
		if settled:
			var sidx: int = set_v.size()
			vid_to_sidx[vid] = sidx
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
	var set_inf_old := PackedFloat64Array(); set_inf_old.resize(n_set); set_inf_old.fill(-1.0)
	var set_prev_infra := PackedFloat64Array(); set_prev_infra.resize(n_set); set_prev_infra.fill(-1.0)
	var set_prev_acc := PackedFloat64Array(); set_prev_acc.resize(n_set); set_prev_acc.fill(-1.0)
	var set_prev_usage := PackedFloat64Array(); set_prev_usage.resize(n_set); set_prev_usage.fill(-1.0)
	var set_prev_ptot := PackedFloat64Array(); set_prev_ptot.resize(n_set); set_prev_ptot.fill(-1.0)
	var set_prev_slots := PackedInt32Array(); set_prev_slots.resize(n_set); set_prev_slots.fill(-1)
	var set_prev_norm := PackedByteArray(); set_prev_norm.resize(n_set)
	var set_prev_smask := PackedByteArray(); set_prev_smask.resize(n_set); set_prev_smask.fill(255)
	var set_gfixed := PackedByteArray(); set_gfixed.resize(n_set)
	var wild_prev_slots := PackedInt32Array(); wild_prev_slots.resize(n_wild); wild_prev_slots.fill(-1)
	var wild_prev_norm := PackedByteArray(); wild_prev_norm.resize(n_wild)
	var wild_prev_smask := PackedByteArray(); wild_prev_smask.resize(n_wild); wild_prev_smask.fill(255)
	var wild_gfixed := PackedByteArray(); wild_gfixed.resize(n_wild)
	var mod_flags := PackedByteArray()
	mod_flags.resize(n_all_b)
	var ev_active_mask := PackedByteArray()
	ev_active_mask.resize(n_all_b)
	var pv_pidx_to_sidx := PackedInt32Array()
	pv_pidx_to_sidx.resize(n_all_b)
	pv_pidx_to_sidx.fill(-1)
	for si_map in n_set:
		pv_pidx_to_sidx[set_pidx[si_map]] = si_map
	var pv_mod_has := PackedByteArray(); pv_mod_has.resize(n_all_b)
	var pv_mod_struck := PackedByteArray(); pv_mod_struck.resize(n_all_b)
	var pv_mod_prod_mult := PackedFloat64Array(); pv_mod_prod_mult.resize(n_all_b * 4); pv_mod_prod_mult.fill(1.0)
	var pv_set_infra_mult := PackedFloat64Array(); pv_set_infra_mult.resize(n_set); pv_set_infra_mult.fill(1.0)
	var pv_set_pop := PackedFloat64Array(); pv_set_pop.resize(n_set)
	var b_standing := PackedInt32Array()
	var b_infra := PackedFloat64Array()
	var b_capb := PackedFloat64Array()
	var b_work := PackedByteArray()
	b_standing.resize(n_all_b)
	b_infra.resize(n_all_b)
	b_capb.resize(n_all_b)
	b_work.resize(n_all_b)
	var n_regs_b: int = reg_ids.size()
	var sc_war_ridx := PackedByteArray(); sc_war_ridx.resize(n_regs_b)
	var sc_dl_has := PackedByteArray(); sc_dl_has.resize(n_regs_b)
	var sc_dl_herb := PackedFloat64Array(); sc_dl_herb.resize(n_regs_b)
	var sc_dl_ore := PackedFloat64Array(); sc_dl_ore.resize(n_regs_b)
	var sc_dl_beast := PackedFloat64Array(); sc_dl_beast.resize(n_regs_b)
	var sc_dl_spec := PackedFloat64Array(); sc_dl_spec.resize(n_regs_b)
	var sc_reg_wsum := PackedFloat64Array(); sc_reg_wsum.resize(n_regs_b)
	var sc_reg_asum := PackedFloat64Array(); sc_reg_asum.resize(n_regs_b)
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
		"set_inf_old": set_inf_old,
		"set_prev_infra": set_prev_infra,
		"set_prev_acc": set_prev_acc,
		"set_prev_usage": set_prev_usage,
		"set_prev_ptot": set_prev_ptot,
		"set_prev_slots": set_prev_slots,
		"set_prev_norm": set_prev_norm,
		"set_prev_smask": set_prev_smask,
		"set_gfixed": set_gfixed,
		"wild_v": wild_v,
		"wild_vid": wild_vid,
		"wild_base": wild_base,
		"wild_ridx": wild_ridx,
		"wild_pidx": wild_pidx,
		"wild_prev_slots": wild_prev_slots,
		"wild_prev_norm": wild_prev_norm,
		"wild_prev_smask": wild_prev_smask,
		"wild_gfixed": wild_gfixed,
		"vid_to_sidx": vid_to_sidx,
		"vid_to_pidx": vid_to_pidx,
		"n_settled": n_set,
		"n_wild": n_wild,
		"reg_ids": reg_ids,
		"reg_recs": reg_recs,
		"rid_to_ridx": rid_to_ridx,
		"n_regs": n_regs_b,
		"pop_units_ready": false,
		"mod_flags": mod_flags,
		"ev_active_mask": ev_active_mask,
		"mod_active_list": [],
		"ev_native_seeded": false,
		"pv_pidx_to_sidx": pv_pidx_to_sidx,
		"pv_mod_has": pv_mod_has,
		"pv_mod_struck": pv_mod_struck,
		"pv_mod_prod_mult": pv_mod_prod_mult,
		"pv_set_infra_mult": pv_set_infra_mult,
		"pv_mod_dirty_pidx": [],
		"pv_set_pop": pv_set_pop,
		"mod_flags_valid": false,
		"mod_flags_seeded": false,
		"last_ev_abs": -999999,
		"b_ver": -1,
		"b_standing": b_standing,
		"b_infra": b_infra,
		"b_capb": b_capb,
		"b_work": b_work,
		"sc_cls_buf": PackedFloat64Array(),
		"sc_war_ridx": sc_war_ridx,
		"sc_dl_has": sc_dl_has,
		"sc_dl_herb": sc_dl_herb,
		"sc_dl_ore": sc_dl_ore,
		"sc_dl_beast": sc_dl_beast,
		"sc_dl_spec": sc_dl_spec,
		"sc_reg_acc_goods": PackedFloat64Array(),
		"sc_reg_nz_goods": sc_reg_nz_goods,
		"sc_reg_lost_c": PackedFloat64Array(),
		"sc_reg_wsum": sc_reg_wsum,
		"sc_reg_asum": sc_reg_asum,
		"sc_n_goods": 0,
		"sc_n_cls": 0,
	}
	_prov_meta[db_id] = [n_pv, bundle]
	return bundle


static func _sync_bstats_packed(gd: GameData, db: WorldDB, bundle: Dictionary) -> void:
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
	var all_vid: PackedStringArray = bundle.all_vid
	var b_standing: PackedInt32Array = bundle.b_standing
	var b_infra: PackedFloat64Array = bundle.b_infra
	var b_capb: PackedFloat64Array = bundle.b_capb
	var b_work: PackedByteArray = bundle.b_work
	var has_b: bool = not bstats_map.is_empty()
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
	bundle["b_ver"] = ver
	bundle["gp_sig"] = gp_sig


static func _gp_herb_good(gd: GameData, db: WorldDB, v: Dictionary) -> String:
	for raw_pid in Array(v.get("places", [])):
		var pl: Dictionary = db.peek_record("places", str(raw_pid))
		var loc_v: Variant = pl.get("local", null)
		if loc_v is Dictionary:
			var hs_v: Variant = (loc_v as Dictionary).get("herbs", null)
			if hs_v is Array and not (hs_v as Array).is_empty():
				var first_h: String = str(((hs_v as Array)[0] as Dictionary).get("herb", ""))
				if first_h != "":
					return first_h
	var herbs: Array = gd.herbs()
	if not herbs.is_empty():
		return str((herbs[0] as Dictionary).get("id", "ngung_khi_thao"))
	return "ngung_khi_thao"


static func _gp_herb_gi(gd: GameData, db: WorldDB, v: Dictionary, good_gi: Dictionary) -> int:
	var gname: String = _gp_herb_good(gd, db, v)
	if good_gi.has(gname):
		return int(good_gi[gname])
	if good_gi.has("ngung_khi_thao"):
		return int(good_gi["ngung_khi_thao"])
	for k in good_gi.keys():
		if WorldEconomy.kind_of(gd, str(k)) == "herb":
			return int(good_gi[k])
	return -1


static func _decode_state_mask(sm: int) -> Array:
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


static func _season_native(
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

	var cs: Dictionary = cfg(gd)
	_sync_bstats_packed(gd, db, bundle)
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
				pv_mod_prod_mult[mb] = mult_of(v, "production", "herb")
				pv_mod_prod_mult[mb + 1] = mult_of(v, "production", "ore")
				pv_mod_prod_mult[mb + 2] = mult_of(v, "production", "beast")
				pv_mod_prod_mult[mb + 3] = mult_of(v, "production", "special")
				for m in mods_v as Array:
					if str((m as Dictionary).get("event", "")) != "":
						pv_mod_struck[pi] = 1
						break
				var si_m: int = pv_pidx_to_sidx[pi]
				if si_m >= 0:
					pv_set_infra_mult[si_m] = mult_of(v, "infra", "")
				dirty_pidx.append(pi)
	else:
		for pi in n_pv:
			var v: Dictionary = all_v[pi]
			var mods_v: Variant = v.get("modifiers")
			if mods_v is Array and not (mods_v as Array).is_empty():
				pv_mod_has[pi] = 1
				var mb: int = pi * 4
				pv_mod_prod_mult[mb] = mult_of(v, "production", "herb")
				pv_mod_prod_mult[mb + 1] = mult_of(v, "production", "ore")
				pv_mod_prod_mult[mb + 2] = mult_of(v, "production", "beast")
				pv_mod_prod_mult[mb + 3] = mult_of(v, "production", "special")
				for m in mods_v as Array:
					if str((m as Dictionary).get("event", "")) != "":
						pv_mod_struck[pi] = 1
						break
				var si_m: int = pv_pidx_to_sidx[pi]
				if si_m >= 0:
					pv_set_infra_mult[si_m] = mult_of(v, "infra", "")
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
			var gi_h: int = _gp_herb_gi(gd, db, all_v[pidx_h], good_gi_n)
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

	var pv_res: Dictionary = _WorldSimBackend.step_provinces(geo, pv_params)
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
						_fix_goods(cs, v, by_class_w)
					if bool(v.goods_fixed):
						wild_gfixed[wi] = 1
			elif bool(v.goods_fixed):
				wild_gfixed[wi] = 1
		var sm_w: int = wild_smask[wi]
		if wild_prev_smask[wi] != sm_w:
			if not v_loaded:
				v = wild_v[wi]
				v_loaded = true
			v["states"] = _decode_state_mask(sm_w)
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
						_fix_goods(cs, v, by_class_s)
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
			v["states"] = _decode_state_mask(sm_s)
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
	_under_access[db_id] = under_acc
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
	_econ_cache[db_id] = {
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


static func _season(gd: GameData, db: WorldDB, lazy_pv: bool = false) -> void:
	var bundle: Dictionary = _prov_meta_bundle(gd, db)
	var use_mod_flags: bool = bool(bundle.get("mod_flags_valid", false))
	bundle["mod_flags_valid"] = false
	var mod_flags: PackedByteArray = bundle.mod_flags
	var n_settled: int = int(bundle.n_settled)
	var n_wild: int = int(bundle.n_wild)
	var db_id: int = db.get_instance_id()
	var gm_bundle: Dictionary = _good_meta_map(gd)
	var good_gi: Dictionary = gm_bundle.good_gi
	var gi_to_good: PackedStringArray = gm_bundle.gi_to_good
	var gi_to_ci: PackedInt32Array = gm_bundle.gi_to_ci
	var cls_names: PackedStringArray = gm_bundle.cls_names
	var cls_kind: PackedInt32Array = gm_bundle.cls_kind
	var n_cls: int = cls_names.size()
	var n_goods: int = gi_to_good.size()
	var of_v: Variant = _own_flat_cache.get(db_id)
	var has_flat: bool = of_v is Dictionary and bool((of_v as Dictionary).get("ready", false)) and int((of_v as Dictionary).n_goods) == n_goods and int((of_v as Dictionary).n_pv) == (bundle.all_v as Array).size()
	if has_flat and _WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty() and int(geo_bundle.n_provs) == (bundle.all_v as Array).size() \
				and int(geo_bundle.n_goods) == n_goods and int(geo_bundle.n_cls) == n_cls \
				and int(geo_bundle.n_regs) == int(bundle.n_regs):
			var of_d: Dictionary = of_v as Dictionary
			var ran_native: bool = _season_native(gd, db, bundle, geo_bundle, of_d, use_mod_flags, lazy_pv)
			of_d["ready"] = false
			of_d["native_geo_ready"] = false
			if ran_native:
				return
	if of_v is Dictionary and bool((of_v as Dictionary).get("native_own_csr", false)) and bool((of_v as Dictionary).get("dirty_dicts", false)):
		flush_values(db)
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
			var gi_h: int = _gp_herb_gi(gd, db, all_v_gd[pidx_h], good_gi)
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
	var wd_rows: Array = _wild_direct_rows(gd, db, bundle)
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
					wm0 = mult_of(wv, "production", "herb")
					wm1 = mult_of(wv, "production", "ore")
					wm2 = mult_of(wv, "production", "beast")
					wm3 = mult_of(wv, "production", "special")
			else:
				var wv: Dictionary = row[0]
				var wmv: Variant = wv.get("modifiers")
				w_has_mods = wmv is Array and not (wmv as Array).is_empty()
				if w_has_mods:
					wm0 = mult_of(wv, "production", "herb")
					wm1 = mult_of(wv, "production", "ore")
					wm2 = mult_of(wv, "production", "beast")
					wm3 = mult_of(wv, "production", "special")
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
			var src_w: Dictionary = ov if (not (mv_w is Array) or (mv_w as Array).is_empty()) else modified(gd, wv, ov)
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
	var cs: Dictionary = cfg(gd)
	var inv_slot_pop_step: float = 1.0 / maxf(float(cs.get("slot_pop_step", 8.0)), 1e-9)
	var a_cfg: Dictionary = cs.get("access", {})
	var start_acc_min: float = float(a_cfg.get("start_access_min", 0.5))
	var strained_acc: float = float(cs.get("events", {}).get("strained_access", 0.7))
	_sync_bstats_packed(gd, db, bundle)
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
						_fix_goods(cs, v, by_class_w)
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
						_fix_goods(cs, v, {})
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
						_fix_goods(cs, v, by_class_w)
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
						_fix_goods(cs, v, {})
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
						gi = _register_good(gd, gm_bundle, str(g))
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
						_fix_goods(cs, v, by_class_w)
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
				var gp_g: String = _gp_herb_good(gd, db, v)
				var overlay: Dictionary = base_prod.duplicate()
				overlay[gp_g] = float(overlay.get(gp_g, 0.0)) + float(gp_herb_out_gd[vid])
				base_prod = overlay
			prod = modified(gd, v, base_prod) if has_mods else base_prod
			v["production_value"] = prod
		var rg_base: int = ridx * n_goods
		var do_econ: bool = econ_cache_ok and ridx >= 0
		var reg_nz_r: Array = reg_nz_goods[ridx] if do_econ else []
		var use_p_flat: bool = false
		if use_flat:
			use_p_flat = prod_used[si] == 1
			if has_mods:
				var sm0: float = mult_of(v, "production", "herb")
				var sm1: float = mult_of(v, "production", "ore")
				var sm2: float = mult_of(v, "production", "beast")
				var sm3: float = mult_of(v, "production", "special")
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
					gi = _register_good(gd, gm_bundle, str(g))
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
					_fix_goods(cs, v, by_class)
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
		var inf_mult: float = mult_of(v, "infra", "") if has_mods else 1.0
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
	_under_access[_db_id_out] = under_acc
	if econ_cache_ok:
		_econ_cache[_db_id_out] = {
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
		_econ_cache.erase(_db_id_out)


# Precomputed linear contraction of F2's fixed wilderness DAG -> direct [[wild_rec, [[settle_idx, share]]]].
static func _wild_direct_rows(gd: GameData, db: WorldDB, bundle: Dictionary = {}) -> Array:
	var key: int = db.get_instance_id()
	var n_pv: int = db.count(TABLE)
	var hit: Variant = _wild_direct.get(key)
	if hit is Array and int((hit as Array)[0]) == n_pv:
		return (hit as Array)[1] as Array
	if bundle.is_empty():
		bundle = _prov_meta_bundle(gd, db)
	var vid_to_sidx: Dictionary = bundle.vid_to_sidx
	var vid_to_pidx: Dictionary = bundle.vid_to_pidx
	var ordered: Array = _wild_order(db)   # farthest first
	var shares_of := {}   # wild_id -> {settle_id: float}
	for i in range(ordered.size() - 1, -1, -1):
		var row: Array = ordered[i]
		var wid: String = str(row[0].id)
		var sh_map := {}
		for t in row[1]:   # [to_id, share, is_settlement]
			var to_id: String = str(t[0])
			var sh: float = float(t[1])
			if bool(t[2]):
				sh_map[to_id] = float(sh_map.get(to_id, 0.0)) + sh
			else:
				var sub: Variant = shares_of.get(to_id)
				if sub is Dictionary:
					for sid in sub as Dictionary:
						sh_map[sid] = float(sh_map.get(sid, 0.0)) + sh * float((sub as Dictionary)[sid])
		shares_of[wid] = sh_map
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
	_wild_direct[key] = [n_pv, out]
	return out


# F2's fixed routes, farthest wilderness first: [[record, [[to id, share, to is a settlement]]]], cached per world.
static func _wild_order(db: WorldDB) -> Array:
	var key: int = db.get_instance_id()
	if _order.has(key):
		return _order[key]
	var wild: Array = db.all(TABLE).filter(func(v): return str(v.kind) != "settlement" and not Array(v.pass_to).is_empty())
	wild.sort_custom(func(a, b): return int(a.dist) > int(b.dist) or (int(a.dist) == int(b.dist) and str(a.id) < str(b.id)))
	var rows: Array = []
	for v in wild:
		rows.append([v, Array(v.pass_to).map(func(t): return [str(t.province), float(t.share), str(db.get_record(TABLE, str(t.province)).get("kind", "")) == "settlement"])])
	_order[key] = rows
	return rows


static func _class_of(gd: GameData, good: String) -> String:
	if not _class.has(good):
		_class[good] = WorldEconomy.class_of(gd, good)
	return str(_class[good])


## F3, once a year (Stage 5): each settlement province's population moves toward its capacity while fed and safe, falls
## in famine and war, and stays within [pop_floor P0, max(C, P (1 - f_fam))]; its settlements' workforce follows P / P0.
static func yearly(gd: GameData, db: WorldDB) -> void:
	var c: Dictionary = cfg(gd).get("population", {})
	var cap0: float = float(c.get("cap0", 0.2))
	var fam: float = float(c.get("famine_cover", 0.6))
	var f_fam: float = float(c.get("f_fam", 0.2))
	var g_rate: float = float(c.get("g", 0.03))
	var f_war: float = float(c.get("f_war", 0.05))
	var pop_floor: float = float(c.get("pop_floor", 0.3))
	var fam_denom: float = maxf(fam, 1e-9)
	# Precompute per-region staple cover and war status once across ~40 regions
	var cover_by_market := {}
	for m in db.all(WorldEconomy.TABLE):
		var mid: String = str(m.id)
		if mid == "mk_links":
			continue
		var sum_c: float = 0.0
		var n_c: int = 0
		var cls: Dictionary = m.get("classes", {})
		for k in cls:
			var ks: String = str(k)
			if ks == "herb1" or ks == "beast1":
				sum_c += float(cls[k].get("cover", 1.0))
				n_c += 1
		cover_by_market[mid] = sum_c / float(n_c) if n_c > 0 else 1.0
	var bundle: Dictionary = _prov_meta_bundle(gd, db)
	_sync_bstats_packed(gd, db, bundle)
	var b_capb: PackedFloat64Array = bundle.b_capb
	var n_regs: int = int(bundle.n_regs)
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var cover_by_ridx := PackedFloat64Array()
	var war_ridx := PackedByteArray()
	var reg_pop := PackedFloat64Array()
	cover_by_ridx.resize(n_regs)
	war_ridx.resize(n_regs)
	reg_pop.resize(n_regs)
	for ri in n_regs:
		cover_by_ridx[ri] = 1.0
	var reg_recs_by_ridx: Array = []
	reg_recs_by_ridx.resize(n_regs)
	for r in db.all("regions"):
		var ridx_v: Variant = rid_to_ridx.get(str(r.id))
		if ridx_v == null:
			continue
		var ridx: int = int(ridx_v)
		reg_recs_by_ridx[ridx] = r
		var mid: String = WorldEconomy.market_of_region(db, r)
		cover_by_ridx[ridx] = float(cover_by_market.get(mid, 1.0)) if mid != "" else 1.0
		var hs: String = str(r.get("holder", ""))
		if hs != "":
			var srec: Dictionary = db.get_record("sects", hs)
			if not srec.is_empty():
				var wv_s: Variant = srec.get("wars")
				if wv_s is Array and not (wv_s as Array).is_empty():
					war_ridx[ridx] = 1
	var set_v: Array = bundle.set_v
	var set_ridx: PackedInt32Array = bundle.set_ridx
	var set_pidx: PackedInt32Array = bundle.set_pidx
	var set_places: Array = bundle.set_places
	for si in int(bundle.n_settled):
		var v: Dictionary = set_v[si]
		var ridx: int = set_ridx[si]
		var p0: float = float(v.get("p0", v.population))
		var p: float = float(v.population)
		var capb: float = b_capb[set_pidx[si]]
		var mods_v: Variant = v.get("modifiers")
		var has_mods: bool = mods_v is Array and not (mods_v as Array).is_empty()
		var cap_mul: float = mult_of(v, "capacity", "") if has_mods else 1.0
		var cap: float = p0 * (1.0 + cap0 + capb) * cap_mul
		var cover: float = cover_by_ridx[ridx] if ridx >= 0 else 1.0
		var fed: bool = cover >= fam
		var has_tide: bool = false
		if has_mods:
			for m in mods_v as Array:
				if str((m as Dictionary).get("event", "")) == "beast_tide":
					has_tide = true
					break
		var safe: bool = (ridx < 0 or war_ridx[ridx] == 0) and not has_tide
		var np: float = p
		if not fed:
			np = p * (1.0 - f_fam * (1.0 - cover / fam_denom))
		elif safe:
			np = p + g_rate * p * (1.0 - p / cap) if cap > 0.0 else 0.0
		if not safe:
			np *= 1.0 - f_war
		np = clampf(np, pop_floor * p0, maxf(cap, p * (1.0 - f_fam)))
		v["population"] = np
		v["capacity"] = cap
		if ridx >= 0:
			reg_pop[ridx] += np
		var ratio: float = np / p0 if p0 > 0.0 else 1.0
		for pl in set_places[si] as Array:   # the workforce of its settlements (Travel & Map H2's P, which output and W_set read)
			var loc_v: Variant = (pl as Dictionary).get("local")
			if loc_v is Dictionary:
				var loc: Dictionary = loc_v as Dictionary
				var pop0_v: Variant = loc.get("pop0")
				var pop0_f: float
				if pop0_v != null:
					pop0_f = float(pop0_v)
				else:
					pop0_f = float(loc.get("pop", 0.0))
					loc["pop0"] = pop0_f
				loc["pop"] = snappedf(pop0_f * ratio, 0.001)
	for ri in n_regs:
		var r_rec: Variant = reg_recs_by_ridx[ri]
		if r_rec is Dictionary:
			(r_rec as Dictionary)["pop_units"] = reg_pop[ri]
	bundle["pop_units_ready"] = true
	WorldEconomy.invalidate_wset(db)
	SectWorks.invalidate_prod_cands(db)


# F3's cover_st: the mean cover of the band-1 staple herb and beast classes (herb1, beast1) in the province's market
# (Regional Economy E, spirit-beasts.md Rule 6 / AC-SB-24b), 1.0 (fed) when it has no market or no such class.
static func _staple_cover(db: WorldDB, v: Dictionary) -> float:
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


# F3's safe: the holder of the province's region is at no war (Sects' war state, read at the yearly step).
static func _at_war(db: WorldDB, v: Dictionary) -> bool:
	var s: Dictionary = db.get_record("sects", str(db.get_record("regions", str(v.get("region_id", ""))).get("holder", "")))
	return not s.is_empty() and not Array(s.get("wars", [])).is_empty()


## F6 (Stage 6): infrastructure from the land (infra0 by seat, road tiles, a river up to river_cap), the old roads and
## porters (infra_old, fixed at the first season to lift a province to start_access_min against its usage then) and
## its logistics buildings at their effective level; usage = the sum over raw kinds of |production - D_loc| in base
## value (D_loc: its share by population of its region's own demand last season, 0 before the first economy tick);
## access = 1 if usage <= infra, else infra / usage. Writes v.infra, v.usage, v.access.
static func _access(gd: GameData, db: WorldDB, v: Dictionary, prod: Dictionary) -> void:
	var a: Dictionary = cfg(gd).get("access", {})
	var land: float = float(a.get("infra0", {}).get(str(v.seat_kind), 100.0)) + float(a.get("i_road", 40.0)) * float(v.get("road_tiles", 0)) \
		+ float(a.get("i_river", 25.0)) * float(mini(int(v.get("river_tiles", 0)), int(a.get("river_cap", 20))))
	var built: float = 0.0
	for b in v.get("buildings", []):
		built += float(ProvinceBuildings.kind(gd, str(b.kind)).get("infra", 0.0)) * float(ProvinceBuildings.effective(gd, b))
	if db.count(GreatProjects.TABLE) > 0:
		built += GreatProjects.province_infra_bonus(gd, db, str(v.get("id", "")))
	var by_kind := {}
	for g in prod:
		var k: String = WorldEconomy.kind_of(gd, str(g))
		by_kind[k] = float(by_kind.get(k, 0.0)) + float(prod[g])
	var reg: Dictionary = db.get_record("regions", str(v.get("region_id", "")))
	var need: Dictionary = reg.get("d_loc", {})
	var share: float = float(v.get("population", 0.0)) / maxf(float(reg.get("pop_units", 0.0)), 1e-9) if not need.is_empty() else 0.0
	var usage: float = 0.0
	var kinds := {}
	for k in by_kind:
		kinds[k] = true
	for k in need:
		kinds[k] = true
	for k in kinds:
		if not str(k) in a.get("raw_kinds", ["herb", "ore", "beast", "special"]):
			continue
		usage += absf(float(by_kind.get(k, 0.0)) - float(need.get(k, 0.0)) * share)
	if float(v.get("infra_old", -1.0)) < 0.0:   # fixed once: the start floor against the whole production then
		var u0: float = 0.0
		for k in by_kind:
			u0 += float(by_kind[k])
		v["infra_old"] = maxf(0.0, float(a.get("start_access_min", 0.5)) * u0 - (land + built))
	var infra: float = (land + built + float(v.infra_old)) * mult_of(v, "infra", "")   # rule 12: infrastructure modifiers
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
	var pm: Variant = _prov_meta.get(db.get_instance_id())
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


## The province states (States table): any of under_connected (access below strained_access), struck (an event
## modifier active), war_touched (its holder at war); normal when none holds.
static func states(gd: GameData, db: WorldDB, v: Dictionary) -> Array:
	var out: Array = []
	if str(v.kind) == "settlement" and float(v.get("access", 1.0)) < float(cfg(gd).get("events", {}).get("strained_access", 0.7)):
		out.append("under_connected")
	for m in v.get("modifiers", []):
		if str(m.get("event", "")) != "":
			out.append("struck")
			break
	if _at_war(db, v):
		out.append("war_touched")
	return out if not out.is_empty() else ["normal"]


## Stage 7, each season: modifiers count down and expire; then each province may be struck, from a stream keyed on the
## world seed, the province and the season (deterministic): a blight (herb production inc -0.7), a raid (all production
## inc -0.3, softened by its warding walls) or a beast tide (no growth that year, F3, and a chance to ruin a building
## that walls lower), each for its seasons, as a modifier with a source line and a news event.
static func _fnv_bytes_fast(h: int, bytes: PackedByteArray) -> int:
	var n: int = bytes.size()
	var i: int = 0
	while i + 4 <= n:
		h = ((h ^ bytes[i]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 1]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 2]) * 16777619) & 0xFFFFFFFF
		h = ((h ^ bytes[i + 3]) * 16777619) & 0xFFFFFFFF
		i += 4
	while i < n:
		h = ((h ^ bytes[i]) * 16777619) & 0xFFFFFFFF
		i += 1
	return h


static func _ev_cfg_bundle(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if _ev_cfg_gd_id == gid and is_instance_id_valid(_ev_cfg_gd_id) and is_same(instance_from_id(_ev_cfg_gd_id), gd):
		return _ev_cfg_cache
	var ec: Dictionary = cfg(gd).get("events", {})
	var log_ev: bool = bool(ec.get("log", true))
	var ev_kinds: Dictionary = ec.get("kinds", {})
	var ev_all: Array = []
	var ev_all_names := PackedStringArray()
	var ev_all_chances := PackedFloat64Array()
	var ev_all_bytes: Array = []
	var ev_all_lens := PackedInt32Array()
	var ev_any_idx := PackedInt32Array()
	var ev_names_utf8 := PackedByteArray()
	var ev_offsets := PackedInt32Array()
	var ev_wild_mask := PackedByteArray()
	var ev_name_to_idx: Dictionary = {}
	for ev in ev_kinds:
		var e: Dictionary = ev_kinds[ev]
		var ev_s_k: String = str(ev)
		var ev_bytes: PackedByteArray = ev_s_k.to_utf8_buffer()
		var is_set_ev: bool = str(e.get("where", "any")) == "settlement"
		var idx_e: int = ev_all.size()
		ev_all.append([
			ev_s_k,
			is_set_ev,
			float(e.get("chance", 0.0)),
			float(e.get("wall_soften", 0.0)),
			float(e.get("value", 0.0)),
			str(e.get("stat", "production")),
			str(e.get("scope", "")),
			int(e.get("seasons", 1)),
			str(e.get("source", ev)),
			float(e.get("ruin_chance", 0.0)),
			str(e.get("news", "%s: %s.")),
		])
		ev_all_names.append(ev_s_k)
		ev_all_chances.append(float(e.get("chance", 0.0)))
		ev_all_bytes.append(ev_bytes)
		ev_all_lens.append(ev_bytes.size())
		ev_offsets.append(ev_names_utf8.size())
		ev_names_utf8.append_array(ev_bytes)
		ev_wild_mask.append(0 if is_set_ev else 1)
		ev_name_to_idx[ev_s_k] = idx_e
		if not is_set_ev:
			ev_any_idx.append(idx_e)
	ev_offsets.append(ev_names_utf8.size())
	var n_ev_all: int = ev_all.size()
	var fast3: bool = n_ev_all == 3 and ev_all_lens[0] == 6 and ev_all_lens[1] == 4 and ev_all_lens[2] == 10 and not bool(ev_all[0][1]) and bool(ev_all[1][1]) and bool(ev_all[2][1])
	var e0_b := PackedInt32Array()
	var e1_b := PackedInt32Array()
	var e2_b := PackedInt32Array()
	if fast3:
		var eb0: PackedByteArray = ev_all_bytes[0]
		e0_b = PackedInt32Array([eb0[0], eb0[1], eb0[2], eb0[3], eb0[4], eb0[5]])
		var eb1: PackedByteArray = ev_all_bytes[1]
		e1_b = PackedInt32Array([eb1[0], eb1[1], eb1[2], eb1[3]])
		var eb2: PackedByteArray = ev_all_bytes[2]
		e2_b = PackedInt32Array([eb2[0], eb2[1], eb2[2], eb2[3], eb2[4], eb2[5], eb2[6], eb2[7], eb2[8], eb2[9]])
	_ev_cfg_cache = {
		"log_ev": log_ev,
		"ev_all": ev_all,
		"ev_all_names": ev_all_names,
		"ev_all_chances": ev_all_chances,
		"ev_all_bytes": ev_all_bytes,
		"ev_any_idx": ev_any_idx,
		"ev_names_utf8": ev_names_utf8,
		"ev_offsets": ev_offsets,
		"ev_wild_mask": ev_wild_mask,
		"ev_name_to_idx": ev_name_to_idx,
		"n_ev_all": n_ev_all,
		"n_ev_any": ev_any_idx.size(),
		"fast3": fast3,
		"e0_b": e0_b,
		"e1_b": e1_b,
		"e2_b": e2_b,
	}
	_ev_cfg_gd_id = gid
	return _ev_cfg_cache


static func _apply_event_hits(
		gd: GameData,
		db: WorldDB,
		year: int,
		season_i: int,
		abs_s: int,
		seed_s: String,
		evc: Dictionary,
		bundle: Dictionary,
		ev_rng: RandomNumberGenerator,
		hits_i: PackedInt32Array,
		hits_e: PackedInt32Array,
		track_native_masks: bool) -> void:
	var log_ev: bool = bool(evc.log_ev)
	var ev_all: Array = evc.ev_all
	var ev_all_names: PackedStringArray = evc.ev_all_names
	var all_v: Array = bundle.all_v
	var all_vid: PackedStringArray = bundle.all_vid
	var mod_flags: PackedByteArray = bundle.mod_flags
	var ev_active_mask: PackedByteArray = bundle.ev_active_mask
	var mod_active_list: Array = bundle.mod_active_list
	for k in hits_i.size():
		var hi: int = hits_i[k]
		var ei: int = hits_e[k]
		var v: Dictionary = all_v[hi]
		var vid: String = all_vid[hi]
		var ev_s: String = ev_all_names[ei]
		var mods: Array = v.get("modifiers", []) as Array
		var dup: bool = false
		for m in mods:
			if str((m as Dictionary).get("event", "")) == ev_s:
				dup = true
				break
		if dup:
			continue
		var row: Array = ev_all[ei]
		var walls: int = 0
		var bv_e: Variant = v.get("buildings")
		if bv_e is Array:
			for b in bv_e as Array:
				if str((b as Dictionary).kind) == "warding_wall":
					walls += ProvinceBuildings.effective(gd, b as Dictionary)
		var soften: float = 1.0 / (1.0 + float(row[3]) * float(walls))
		if db.count(GreatProjects.TABLE) > 0:
			soften *= GreatProjects.province_shock_mult(gd, db, vid, ev_s)
		var val: float = float(row[4]) * soften
		mods.append({"stat": row[5], "scope": row[6], "kind": "inc",
			"value": val, "seasons": int(row[7]), "event": ev_s, "source": row[8]})
		v["modifiers"] = mods
		if track_native_masks:
			if mod_flags[hi] == 0:
				mod_active_list.append(hi)
			if ei < 8:
				ev_active_mask[hi] = ev_active_mask[hi] | (1 << ei)
		mod_flags[hi] = 1
		var ruin_ch: float = float(row[9])
		if ruin_ch > 0.0:   # a tide may wreck a building; walls lower the chance
			ev_rng.seed = RngUtils.stable_hash("%s|%s|%d|%s|ruin" % [seed_s, vid, abs_s, ev_s])
			var r2: float = ev_rng.randf()
			if r2 < ruin_ch * soften:
				var live: Array = []
				if bv_e is Array:
					for b in bv_e as Array:
						if str((b as Dictionary).state) == "active" and str((b as Dictionary).kind) != "warding_wall":
							live.append(b)
				if not live.is_empty():
					var ruined_b: Dictionary = live[RngUtils.keyed_index("%s|%s|%d|pick" % [seed_s, vid, abs_s], live.size())]
					ruined_b["state"] = "ruined"
					ProvinceBuildings.invalidate_proj(db, vid)
					ProvinceBuildings.on_province_buildings_changed(gd, db, v, ProvinceBuildings.kind(gd, str(ruined_b.kind)).has("value_per_member"))
		if log_ev:
			db.log_event(year, season_i, "province_" + ev_s, str(row[10]) % [str(v.get("name", vid)), row[8]], [], [], [])
		if ev_s == "beast_tide":
			GreatProjects.enqueue_shock(db, vid, "beast_tide")
		elif ev_s == "raid":
			GreatProjects.enqueue_shock(db, vid, "war_raid")


static func events(gd: GameData, db: WorldDB, year: int, season_i: int, trusted_mod_flags: bool = false) -> void:
	var evc: Dictionary = _ev_cfg_bundle(gd)
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))
	var abs_s: int = year * 4 + season_i
	var ev_all: Array = evc.ev_all
	var ev_all_names: PackedStringArray = evc.ev_all_names
	var ev_all_chances: PackedFloat64Array = evc.ev_all_chances
	var ev_all_bytes: Array = evc.ev_all_bytes
	var ev_any_idx: PackedInt32Array = evc.ev_any_idx
	var n_ev_all: int = int(evc.n_ev_all)
	var n_ev_any: int = int(evc.n_ev_any)
	if _ev_rng == null:
		_ev_rng = RandomNumberGenerator.new()
	var ev_rng: RandomNumberGenerator = _ev_rng
	var db_id: int = db.get_instance_id()
	var n_pv: int = db.count(TABLE)
	var bundle: Dictionary = _prov_meta_bundle(gd, db)
	var all_v: Array = bundle.all_v
	var all_vid: PackedStringArray = bundle.all_vid
	var all_is_set: PackedByteArray = bundle.all_is_set
	var n_all: int = all_v.size()
	var mod_flags: PackedByteArray = bundle.mod_flags
	var skip_clean_mods: bool = trusted_mod_flags and bool(bundle.get("mod_flags_seeded", false)) and int(bundle.get("last_ev_abs", -999999)) + 1 == abs_s

	# Native C++17 fast path via NativeWorldGeo.roll_province_events (bit-identical FNV-1a + PCG32).
	if n_all > 0 and n_ev_all > 0 and n_ev_all <= 8 and _WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty() and int(geo_bundle.n_provs) == n_all:
			var ev_active_mask: PackedByteArray = bundle.ev_active_mask
			var mod_active_list: Array = bundle.mod_active_list
			var ev_name_to_idx: Dictionary = evc.ev_name_to_idx
			var use_sparse_aging: bool = skip_clean_mods and bool(bundle.get("ev_native_seeded", false))
			if use_sparse_aging:
				var next_active: Array = []
				for pi_v in mod_active_list:
					var i: int = int(pi_v)
					var v: Dictionary = all_v[i]
					var mods_v: Variant = v.get("modifiers")
					var mask: int = 0
					var has_mods_e: bool = false
					if mods_v is Array and not (mods_v as Array).is_empty():
						var keep: Array = []
						for m in mods_v as Array:
							var md: Dictionary = m as Dictionary
							var ms: int = int(md.get("seasons", -1))
							if ms < 0:
								keep.append(md)
								var eiv: Variant = ev_name_to_idx.get(str(md.get("event", "")))
								if eiv != null:
									mask |= (1 << int(eiv))
							elif ms > 1:
								md["seasons"] = ms - 1
								keep.append(md)
								var eiv2: Variant = ev_name_to_idx.get(str(md.get("event", "")))
								if eiv2 != null:
									mask |= (1 << int(eiv2))
						v["modifiers"] = keep
						has_mods_e = not keep.is_empty()
					ev_active_mask[i] = mask
					mod_flags[i] = 1 if has_mods_e else 0
					if has_mods_e:
						next_active.append(i)
				bundle["mod_active_list"] = next_active
			else:
				ev_active_mask.fill(0)
				mod_active_list.clear()
				for i in n_all:
					var v: Dictionary = all_v[i]
					var mods_v: Variant = v.get("modifiers")
					var mask: int = 0
					var has_mods_e: bool = false
					if mods_v is Array and not (mods_v as Array).is_empty():
						var keep: Array = []
						for m in mods_v as Array:
							var md: Dictionary = m as Dictionary
							var ms: int = int(md.get("seasons", -1))
							if ms < 0:
								keep.append(md)
								var eiv: Variant = ev_name_to_idx.get(str(md.get("event", "")))
								if eiv != null:
									mask |= (1 << int(eiv))
							elif ms > 1:
								md["seasons"] = ms - 1
								keep.append(md)
								var eiv2: Variant = ev_name_to_idx.get(str(md.get("event", "")))
								if eiv2 != null:
									mask |= (1 << int(eiv2))
						v["modifiers"] = keep
						has_mods_e = not keep.is_empty()
					ev_active_mask[i] = mask
					mod_flags[i] = 1 if has_mods_e else 0
					if has_mods_e:
						mod_active_list.append(i)
			var native_hits: PackedInt32Array = _WorldSimBackend.roll_province_events(
				geo_bundle.geo, abs_s, ev_active_mask, evc.ev_names_utf8, evc.ev_offsets, ev_all_chances, evc.ev_wild_mask
			)
			var n_hits: int = native_hits.size() >> 1
			if n_hits > 0:
				var hi_arr := PackedInt32Array()
				var he_arr := PackedInt32Array()
				hi_arr.resize(n_hits)
				he_arr.resize(n_hits)
				for k in n_hits:
					hi_arr[k] = native_hits[k * 2]
					he_arr[k] = native_hits[k * 2 + 1]
				_apply_event_hits(gd, db, year, season_i, abs_s, seed_s, evc, bundle, ev_rng, hi_arr, he_arr, true)
			bundle["mod_flags_valid"] = true
			bundle["mod_flags_seeded"] = true
			bundle["ev_native_seeded"] = true
			bundle["last_ev_abs"] = abs_s
			return

	bundle["ev_native_seeded"] = false
	var ph_entry: Variant = _prov_hash_cache.get(db_id)
	var prov_h_arr: PackedInt64Array
	if ph_entry is Array and str((ph_entry as Array)[0]) == seed_s and int((ph_entry as Array)[1]) == n_pv:
		prov_h_arr = (ph_entry as Array)[2] as PackedInt64Array
	else:
		var h_seed_pipe: int = RngUtils.stable_hash(seed_s + "|")
		prov_h_arr = PackedInt64Array()
		prov_h_arr.resize(n_all)
		for i in n_all:
			prov_h_arr[i] = RngUtils.stable_hash_continue(h_seed_pipe, all_vid[i] + "|")
		_prov_hash_cache[db_id] = [seed_s, n_pv, prov_h_arr]
	var s_abs_bytes: PackedByteArray = ("%d|" % abs_s).to_utf8_buffer()
	var s_len: int = s_abs_bytes.size()
	var sb0: int = s_abs_bytes[0] if s_len > 0 else 0
	var sb1: int = s_abs_bytes[1] if s_len > 1 else 0
	var sb2: int = s_abs_bytes[2] if s_len > 2 else 0
	var sb3: int = s_abs_bytes[3] if s_len > 3 else 0
	var sb4: int = s_abs_bytes[4] if s_len > 4 else 0
	var sb5: int = s_abs_bytes[5] if s_len > 5 else 0
	# Fast literal-byte path when standard 3 province events (blight/raid/beast_tide or any 6/4/10-byte set) are active
	var fast3: bool = bool(evc.fast3)
	var e0_b0: int = 0; var e0_b1: int = 0; var e0_b2: int = 0; var e0_b3: int = 0; var e0_b4: int = 0; var e0_b5: int = 0
	var e1_b0: int = 0; var e1_b1: int = 0; var e1_b2: int = 0; var e1_b3: int = 0
	var e2_b0: int = 0; var e2_b1: int = 0; var e2_b2: int = 0; var e2_b3: int = 0; var e2_b4: int = 0
	var e2_b5: int = 0; var e2_b6: int = 0; var e2_b7: int = 0; var e2_b8: int = 0; var e2_b9: int = 0
	var e0_ch: float = 0.0; var e1_ch: float = 0.0; var e2_ch: float = 0.0
	if fast3:
		var eb0: PackedInt32Array = evc.e0_b
		e0_b0 = eb0[0]; e0_b1 = eb0[1]; e0_b2 = eb0[2]; e0_b3 = eb0[3]; e0_b4 = eb0[4]; e0_b5 = eb0[5]
		var eb1: PackedInt32Array = evc.e1_b
		e1_b0 = eb1[0]; e1_b1 = eb1[1]; e1_b2 = eb1[2]; e1_b3 = eb1[3]
		var eb2: PackedInt32Array = evc.e2_b
		e2_b0 = eb2[0]; e2_b1 = eb2[1]; e2_b2 = eb2[2]; e2_b3 = eb2[3]; e2_b4 = eb2[4]
		e2_b5 = eb2[5]; e2_b6 = eb2[6]; e2_b7 = eb2[7]; e2_b8 = eb2[8]; e2_b9 = eb2[9]
		e0_ch = ev_all_chances[0]; e1_ch = ev_all_chances[1]; e2_ch = ev_all_chances[2]
	var hits_i := PackedInt32Array()
	var hits_e := PackedInt32Array()
	for i in n_all:
		var is_set: bool = all_is_set[i] == 1
		var has_mods_e: bool = false
		if not skip_clean_mods or mod_flags[i] == 1:
			var v: Dictionary = all_v[i]
			var mods_v: Variant = v.get("modifiers")
			if mods_v is Array and not (mods_v as Array).is_empty():
				var keep: Array = []
				for m in mods_v as Array:
					var md: Dictionary = m as Dictionary
					var ms: int = int(md.get("seasons", -1))
					if ms < 0:
						keep.append(md)   # lasting (a building or the land)
					elif ms > 1:
						md["seasons"] = ms - 1
						keep.append(md)
				v["modifiers"] = keep
				has_mods_e = not keep.is_empty()
			mod_flags[i] = 1 if has_mods_e else 0
		var h_prov: int = prov_h_arr[i]
		if s_len == 5:
			h_prov = ((((((((((h_prov ^ sb0) * 16777619) & 0xFFFFFFFF) ^ sb1) * 16777619) & 0xFFFFFFFF) ^ sb2) * 16777619) & 0xFFFFFFFF) ^ sb3) * 16777619
			h_prov = ((h_prov & 0xFFFFFFFF) ^ sb4) * 16777619 & 0xFFFFFFFF
		elif s_len == 4:
			h_prov = ((((((((h_prov ^ sb0) * 16777619) & 0xFFFFFFFF) ^ sb1) * 16777619) & 0xFFFFFFFF) ^ sb2) * 16777619) & 0xFFFFFFFF
			h_prov = ((h_prov ^ sb3) * 16777619) & 0xFFFFFFFF
		elif s_len == 6:
			h_prov = ((((((((h_prov ^ sb0) * 16777619) & 0xFFFFFFFF) ^ sb1) * 16777619) & 0xFFFFFFFF) ^ sb2) * 16777619) & 0xFFFFFFFF
			h_prov = ((((((((h_prov ^ sb3) * 16777619) & 0xFFFFFFFF) ^ sb4) * 16777619) & 0xFFFFFFFF) ^ sb5) * 16777619) & 0xFFFFFFFF
		else:
			h_prov = _fnv_bytes_fast(h_prov, s_abs_bytes)
		if fast3 and not has_mods_e:
			var h0: int = ((((((((h_prov ^ e0_b0) * 16777619) & 0xFFFFFFFF) ^ e0_b1) * 16777619) & 0xFFFFFFFF) ^ e0_b2) * 16777619) & 0xFFFFFFFF
			h0 = ((((((((h0 ^ e0_b3) * 16777619) & 0xFFFFFFFF) ^ e0_b4) * 16777619) & 0xFFFFFFFF) ^ e0_b5) * 16777619) & 0xFFFFFFFF
			ev_rng.seed = h0
			if ev_rng.randf() < e0_ch:
				hits_i.append(i)
				hits_e.append(0)
			if is_set:
				var h1: int = ((((((((h_prov ^ e1_b0) * 16777619) & 0xFFFFFFFF) ^ e1_b1) * 16777619) & 0xFFFFFFFF) ^ e1_b2) * 16777619) & 0xFFFFFFFF
				h1 = ((h1 ^ e1_b3) * 16777619) & 0xFFFFFFFF
				ev_rng.seed = h1
				if ev_rng.randf() < e1_ch:
					hits_i.append(i)
					hits_e.append(1)
				var h2: int = ((((((((h_prov ^ e2_b0) * 16777619) & 0xFFFFFFFF) ^ e2_b1) * 16777619) & 0xFFFFFFFF) ^ e2_b2) * 16777619) & 0xFFFFFFFF
				h2 = ((((((((h2 ^ e2_b3) * 16777619) & 0xFFFFFFFF) ^ e2_b4) * 16777619) & 0xFFFFFFFF) ^ e2_b5) * 16777619) & 0xFFFFFFFF
				h2 = ((((((((h2 ^ e2_b6) * 16777619) & 0xFFFFFFFF) ^ e2_b7) * 16777619) & 0xFFFFFFFF) ^ e2_b8) * 16777619) & 0xFFFFFFFF
				h2 = ((h2 ^ e2_b9) * 16777619) & 0xFFFFFFFF
				ev_rng.seed = h2
				if ev_rng.randf() < e2_ch:
					hits_i.append(i)
					hits_e.append(2)
		else:
			var v_m: Dictionary = all_v[i] if has_mods_e else {}
			var n_chk: int = n_ev_all if is_set else n_ev_any
			for ei_k in n_chk:
				var ei: int = ei_k if is_set else ev_any_idx[ei_k]
				if has_mods_e:
					var ev_s: String = ev_all_names[ei]
					var already: bool = false
					for m in v_m.modifiers as Array:
						if str((m as Dictionary).get("event", "")) == ev_s:
							already = true
							break
					if already:
						continue
				var h_ev: int = _fnv_bytes_fast(h_prov, ev_all_bytes[ei] as PackedByteArray)
				ev_rng.seed = h_ev
				if ev_rng.randf() < ev_all_chances[ei]:
					hits_i.append(i)
					hits_e.append(ei)
	if not hits_i.is_empty():
		_apply_event_hits(gd, db, year, season_i, abs_s, seed_s, evc, bundle, ev_rng, hits_i, hits_e, false)
	bundle["mod_flags_valid"] = true
	bundle["mod_flags_seeded"] = true
	bundle["last_ev_abs"] = abs_s


# F1's goods: the main good is the class with the largest value, up to two secondary goods at secondary_share of it.
static func _fix_goods(cs: Dictionary, v: Dictionary, by_class: Dictionary) -> void:
	var rows: Array = []
	for k in by_class:
		rows.append([str(k), float(by_class[k])])
	rows.sort_custom(func(a, b): return float(a[1]) > float(b[1]) or (float(a[1]) == float(b[1]) and str(a[0]) < str(b[0])))
	if rows.is_empty() or float(rows[0][1]) <= 0.0:
		return
	v["main_good"] = str(rows[0][0])
	var sec: Array = []
	for i in range(1, mini(3, rows.size())):
		if float(rows[i][1]) >= float(cs.get("secondary_share", 0.35)) * float(rows[0][1]):
			sec.append(str(rows[i][0]))
	v["secondary_goods"] = sec
	v["goods_fixed"] = true
