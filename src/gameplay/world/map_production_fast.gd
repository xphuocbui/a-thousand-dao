extends RefCounted
## WeakRef-guarded config caches and reusable native-dispatch helpers for [MapProduction].

const DATA_FILE := "map_resources"
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")

static var _cfg_wr: WeakRef = null
static var _cfg_frozen: bool = false
static var _cfg_dict: Dictionary = {}
static var _rare_kinds: Array = []

static var _herb_rw_wr: WeakRef = null
static var _herb_rw_frozen: bool = false
static var _herb_rw_dict: Dictionary = {}

static var _beast_ws_wr: WeakRef = null
static var _beast_ws_frozen: bool = false
static var _beast_ws_entry: Array = []

static var _site_split_wr: WeakRef = null
static var _site_split_frozen: bool = false
static var _site_split_dict: Dictionary = {}

static var _step_params: Dictionary = {
	"advance": true,
	"reg_pi_herb": PackedFloat64Array(),
	"reg_pi_ore": PackedFloat64Array(),
	"reg_pi_beast": PackedFloat64Array(),
	"reg_pi_spec": PackedFloat64Array(),
	"loc_pop": PackedFloat64Array(),
	"hs_reserve": PackedFloat64Array(),
	"hs_holder_state": PackedByteArray(),
	"hs_scar": PackedFloat64Array(),
	"hs_works_prod": PackedFloat64Array(),
	"hs_spoils": PackedInt32Array(),
	"site_reserve": PackedFloat64Array(),
	"site_holder_state": PackedByteArray(),
	"site_scar": PackedFloat64Array(),
	"site_works_prod": PackedFloat64Array(),
	"site_spoils": PackedInt32Array(),
}

static var _wb_params: Dictionary = {}


## Cached `gd.file("map_resources")` with `is_frozen()` fast path and `WeakRef` + `is_same` safety.
static func cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	if gd.is_frozen() and _cfg_frozen and _cfg_wr != null and is_same(_cfg_wr.get_ref(), gd):
		return _cfg_dict
	var d: Dictionary = gd.file(DATA_FILE)
	if gd.is_frozen():
		_cfg_wr = weakref(gd)
		_cfg_frozen = true
		_cfg_dict = d
		_rare_kinds = Array(d.get("rare_ground", {}).get("kinds", []))
	return d


## Cached `rare_ground.kinds` array for [param gd].
static func rare_kinds(gd: GameData) -> Array:
	if gd == null:
		return []
	if gd.is_frozen() and _cfg_frozen and _cfg_wr != null and is_same(_cfg_wr.get_ref(), gd):
		return _rare_kinds
	var d: Dictionary = cfg(gd)
	if gd.is_frozen() and _cfg_frozen and _cfg_wr != null and is_same(_cfg_wr.get_ref(), gd):
		return _rare_kinds
	return Array(d.get("rare_ground", {}).get("kinds", []))


## Cached herb rarity-weight lookup map `{herb_id: [normal_w, rare_w]}`.
static func herb_rw_map(gd: GameData) -> Dictionary:
	if gd.is_frozen() and _herb_rw_frozen and _herb_rw_wr != null and is_same(_herb_rw_wr.get_ref(), gd):
		return _herb_rw_dict
	var c: Dictionary = cfg(gd)
	var omega: float = float(c.get("rarity_weight", 0.5))
	var rare_min: int = int(c.get("rare_ground", {}).get("rarity_min", 99))
	var m: Dictionary = {}
	for h in gd.file("items_herbs").get("herbs", []):
		var rar: int = int(h.get("rarity", 1))
		var p_n: float = pow(omega, rar - 1)
		m[str(h.id)] = [p_n, 1.0 if rar >= rare_min else p_n]
	if gd.is_frozen():
		_herb_rw_wr = weakref(gd)
		_herb_rw_frozen = true
		_herb_rw_dict = m
	return m


## Cached beast split weight entry `[ws_array, total_weight]`.
static func beast_ws_entry(gd: GameData) -> Array:
	if gd.is_frozen() and _beast_ws_frozen and _beast_ws_wr != null and is_same(_beast_ws_wr.get_ref(), gd):
		return _beast_ws_entry
	var c: Dictionary = cfg(gd)
	var rk: Dictionary = c.get("resource_kind", {})
	var grounds: Array = []
	for g in rk:
		if str(rk[g]) == "beast" and not gd.material(str(g)).is_empty():
			grounds.append(str(g))
	grounds.sort()
	var omega: float = float(c.get("rarity_weight", 0.5))
	var ws: Array = []
	var total: int = 0
	for g in grounds:
		var w: int = int(round(pow(omega, int(gd.material(g).get("rarity", 1)) - 1) * 1000000.0))
		ws.append([g, w])
		total += w
	var entry: Array = [ws, total]
	if gd.is_frozen():
		_beast_ws_wr = weakref(gd)
		_beast_ws_frozen = true
		_beast_ws_entry = entry
	return entry


## Cached multi-rarity `site_split` map `{res_key: [ws, total, keys, weights]}`.
static func site_split_map(gd: GameData) -> Dictionary:
	if gd.is_frozen() and _site_split_frozen and _site_split_wr != null and is_same(_site_split_wr.get_ref(), gd):
		return _site_split_dict
	var c: Dictionary = cfg(gd)
	var raw: Variant = c.get("site_split", {})
	var out: Dictionary = {}
	if raw is Dictionary:
		var omega: float = float(c.get("rarity_weight", 0.5))
		for res_key in raw as Dictionary:
			var arr_v: Variant = (raw as Dictionary)[res_key]
			if not (arr_v is Array):
				continue
			var goods: Array = []
			for g in arr_v as Array:
				var gs: String = str(g)
				if not gd.material(gs).is_empty() and not goods.has(gs):
					goods.append(gs)
			if goods.size() < 2:
				continue
			goods.sort()
			var ws: Array = []
			var keys := PackedStringArray()
			var weights := PackedInt64Array()
			var total: int = 0
			for g in goods:
				var gs: String = str(g)
				var w: int = int(round(pow(omega, int(gd.material(gs).get("rarity", 1)) - 1) * 1000000.0))
				ws.append([gs, w])
				keys.append(gs)
				weights.append(w)
				total += w
			if total > 0:
				out[str(res_key)] = [ws, total, keys, weights]
	if gd.is_frozen():
		_site_split_wr = weakref(gd)
		_site_split_frozen = true
		_site_split_dict = out
	return out


## Validates [param geo_bundle] for native MapProduction and caches record arrays & `mp_pack_params`.
## Defers `build_native_herb_splits` until the GDScript writeback fallback actually needs it.
static func prepare_native_geo_meta(gd: GameData, geo_bundle: Dictionary) -> bool:
	if geo_bundle.has("mp_native_ok"):
		return bool(geo_bundle["mp_native_ok"])
	var good_gi: Dictionary = geo_bundle.good_gi
	var loc_places: Array = geo_bundle.loc_places
	var hs_places: Array = geo_bundle.hs_places
	var site_places: Array = geo_bundle.site_places
	var sp_raw: Dictionary = site_split_map(gd)
	var beast_tot: int = int(beast_ws_entry(gd)[1])
	var ok: bool = int(geo_bundle.n_provs) > 0 and int(geo_bundle.n_goods) > 0
	var loc_dicts: Array = []
	loc_dicts.resize(loc_places.size())
	var hs_dicts: Array = []
	hs_dicts.resize(hs_places.size())
	var site_dicts: Array = []
	site_dicts.resize(site_places.size())
	for i in loc_places.size():
		var loc: Dictionary = (loc_places[i] as Dictionary).local
		loc_dicts[i] = loc
		if not good_gi.has(str(loc.ore)):
			ok = false
			break
		for g in loc.get("herbs", []):
			if not good_gi.has(str((g as Dictionary).herb)):
				ok = false
				break
		if not ok:
			break
	if ok:
		for i in hs_places.size():
			var p: Dictionary = hs_places[i]
			hs_dicts[i] = p.herb_site
			for g in p.get("herb_grounds", []):
				if not good_gi.has(str((g as Dictionary).herb)):
					ok = false
					break
			if not ok:
				break
	if ok:
		for i in site_places.size():
			var s: Dictionary = (site_places[i] as Dictionary).site
			site_dicts[i] = s
			var sk: String = str(s.kind)
			if sk != "linh_thach" and sk != "ore" and sk != "beast" and sk != "special" and sk != "herb":
				ok = false
				break
			if sk != "linh_thach":
				var sr: String = str(s.resource)
				if not ((sk == "beast" and beast_tot > 0) or sp_raw.has(sr)) and not good_gi.has(sr):
					ok = false
					break
	geo_bundle["mp_native_ok"] = ok
	if ok:
		geo_bundle["mp_loc_dicts"] = loc_dicts
		geo_bundle["mp_hs_dicts"] = hs_dicts
		geo_bundle["mp_site_dicts"] = site_dicts
		geo_bundle["mp_pack_params"] = {
			"reg_recs": geo_bundle.reg_recs,
			"loc_dicts": loc_dicts,
			"hs_places": hs_places,
			"hs_dicts": hs_dicts,
			"site_places": site_places,
			"site_dicts": site_dicts,
		}
	return ok


## Lazily builds `mp_loc_splits` and `mp_hs_splits` on [param geo_bundle] for fallback writeback only.
static func ensure_native_herb_splits(gd: GameData, geo_bundle: Dictionary) -> void:
	if geo_bundle.has("mp_loc_splits") and geo_bundle.has("mp_hs_splits"):
		return
	_FastHelpers.build_native_herb_splits(geo_bundle, herb_rw_map(gd), rare_kinds(gd))


## Populates and returns the reusable `step_map_production` parameter Dictionary.
static func fill_step_params(
	advance: bool,
	pi_herb: PackedFloat64Array,
	pi_ore: PackedFloat64Array,
	pi_beast: PackedFloat64Array,
	pi_spec: PackedFloat64Array,
	loc_pop: PackedFloat64Array,
	hs_res: PackedFloat64Array,
	hs_hol: PackedByteArray,
	hs_scar: PackedFloat64Array,
	hs_wp: PackedFloat64Array,
	hs_sp: PackedInt32Array,
	s_res: PackedFloat64Array,
	s_hol: PackedByteArray,
	s_scar: PackedFloat64Array,
	s_wp: PackedFloat64Array,
	s_sp: PackedInt32Array
) -> Dictionary:
	var p: Dictionary = _step_params
	p["advance"] = advance
	p["reg_pi_herb"] = pi_herb
	p["reg_pi_ore"] = pi_ore
	p["reg_pi_beast"] = pi_beast
	p["reg_pi_spec"] = pi_spec
	p["loc_pop"] = loc_pop
	p["hs_reserve"] = hs_res
	p["hs_holder_state"] = hs_hol
	p["hs_scar"] = hs_scar
	p["hs_works_prod"] = hs_wp
	p["hs_spoils"] = hs_sp
	p["site_reserve"] = s_res
	p["site_holder_state"] = s_hol
	p["site_scar"] = s_scar
	p["site_works_prod"] = s_wp
	p["site_spoils"] = s_sp
	return p


## Returns the reusable `commit_map_production_writeback` parameter Dictionary.
static func acquire_wb_params() -> Dictionary:
	return _wb_params


## Releases all per-WorldDB references from the reusable writeback parameter Dictionary.
static func release_wb_params() -> void:
	_wb_params.clear()
