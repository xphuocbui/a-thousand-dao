class_name ProvinceBuildings
extends RefCounted

## Province buildings (design/gdd/provinces.md rules 7-10 and States; province-building-catalogue.md):
## catalogue, lifecycle, projection onto places, hall tallies, and D3-ordered upkeep billing.

const FILE := "province_buildings"
const BY := "province"
const PRIORITY := ["production", "logistics", "society", "cultivation"]
## Great Projects upkeep priority index in `SectWorks.upkeep` (strictly after `PRIORITY` indices 0..3; R2 note #3).
const GREAT_PROJECT_PRIORITY: int = 4

static var _proj_sig: Dictionary = {}
static var _bills_cache: Dictionary = {}
static var _prov_bills_cache: Dictionary = {}
static var _bills_totals_cache: Dictionary = {}
static var _bills_dirty_payers: Dictionary = {}
static var _provs_by_payer_cache: Dictionary = {}
static var _site_vals_cache: Dictionary = {}
static var _bldg_stats_cache: Dictionary = {}
static var _bstats_ver: Dictionary = {}
static var _payer_bstats_ver: Dictionary = {}
static var _vid_bstats_ver: Dictionary = {}
static var _halls_clean: Dictionary = {}
static var _hall_provs_cache: Dictionary = {}
static var _kind_meta_cache: Dictionary = {}
static var _EMPTY_ARR: Array = []


static func _sub_dict(map: Dictionary, db_id: int) -> Dictionary:
	var sub: Variant = map.get(db_id)
	if sub == null:
		sub = {}
		map[db_id] = sub
	return sub as Dictionary


static func _bump_sub(map: Dictionary, db_id: int, key: String) -> void:
	if key == "":
		return
	var sub: Dictionary = _sub_dict(map, db_id)
	sub[key] = int(sub.get(key, 0)) + 1


static func _clear_building_caches(db_id: int, clear_provs: bool) -> void:
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	_bldg_stats_cache.erase(db_id)
	if clear_provs:
		_provs_by_payer_cache.erase(db_id)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	_payer_bstats_ver.erase(db_id)
	_vid_bstats_ver.erase(db_id)
	_halls_clean.erase(db_id)
	_hall_provs_cache.erase(db_id)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_proj_sig.erase(db_id)
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	_provs_by_payer_cache.erase(db_id)
	_site_vals_cache.erase(db_id)
	_bldg_stats_cache.erase(db_id)
	_bstats_ver.erase(db_id)
	_payer_bstats_ver.erase(db_id)
	_vid_bstats_ver.erase(db_id)
	_halls_clean.erase(db_id)
	_hall_provs_cache.erase(db_id)


## Returns the monotonic building-stats version counter for [param db].
static func bstats_version(db: WorldDB) -> int:
	return int(_bstats_ver.get(db.get_instance_id(), 0))


## Returns the monotonic building-stats version counter for [param payer_id] in [param db].
static func payer_bstats_version(db: WorldDB, payer_id: String) -> int:
	var sub: Variant = _payer_bstats_ver.get(db.get_instance_id())
	return int((sub as Dictionary).get(payer_id, 0)) if sub is Dictionary else 0


## Returns the per-province building-stats version map for [param db].
static func vid_bstats_version_map(db: WorldDB) -> Dictionary:
	return _sub_dict(_vid_bstats_ver, db.get_instance_id())


static func _kind_meta(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var hit: Variant = _kind_meta_cache.get(gid)
	if hit is Dictionary:
		return hit as Dictionary
	var c: Dictionary = cfg(gd)
	var kinds: Dictionary = c.get("kinds", {})
	var infra_map := {}
	var cap_map := {}
	var upkept_map := {}
	var up_meta := {}
	var hall_kinds := {}
	var live_map := {}
	var live_proj_kinds := {}
	var live_site_kinds := {}
	for k in kinds:
		var ks: String = str(k)
		var kd: Dictionary = kinds[k]
		var iv: float = float(kd.get("infra", 0.0))
		if iv > 0.0:
			infra_map[ks] = iv
		var cv: float = float(kd.get("cap_b", 0.0))
		if cv != 0.0:
			cap_map[ks] = cv
		var is_up: bool = str(kd.get("kind", "")) == "upkept"
		if is_up:
			upkept_map[ks] = true
		if bool(kd.get("live", false)):
			live_map[ks] = true
			if is_up:
				up_meta[ks] = [
					PRIORITY.find(str(kd.get("group", ""))),
					kd.has("upkeep_site_frac"),
					float(kd.get("upkeep_site_frac", 0.0)),
					float(kd.get("upkeep", 0.0)),
					str(kd.get("acts", "province")),
					kd.get("sites", [])
				]
			var acts_s: String = str(kd.get("acts", "province"))
			var work_s: String = str(kd.get("work", ""))
			if work_s != "":
				live_proj_kinds[ks] = [work_s, bool(kd.get("element", false)), acts_s, kd.get("sites", [])]
			if acts_s == "sites":
				var seen_s := {}
				var uniq_s: Array = []
				for sk in kd.get("sites", []):
					var sks: String = str(sk)
					if not seen_s.has(sks):
						seen_s[sks] = true
						uniq_s.append(sks)
				live_site_kinds[ks] = uniq_s
			if kd.has("value_per_member"):
				hall_kinds[ks] = is_up
	var skip_kinds_map := {}
	for sk in c.get("growth_skip_kinds", []):
		skip_kinds_map[str(sk)] = true
	var out := {
		"kinds": kinds,
		"infra_map": infra_map,
		"cap_map": cap_map,
		"upkept_map": upkept_map,
		"up_meta": up_meta,
		"hall_kinds": hall_kinds,
		"live_map": live_map,
		"live_proj_kinds": live_proj_kinds,
		"live_site_kinds": live_site_kinds,
		"ruin_seasons": int(c.get("ruin_seasons", 4)),
		"growth_skip_kinds": skip_kinds_map,
		"growth_step_levels": c.get("growth_step_levels", {}),
	}
	_kind_meta_cache[gid] = out
	return out


static func _compute_prov_stat(v: Dictionary, km: Dictionary) -> Array:
	var infra_map: Dictionary = km.infra_map
	var cap_map: Dictionary = km.cap_map
	var upkept_map: Dictionary = km.upkept_map
	var standing: int = 0
	var built_infra: float = 0.0
	var capb: float = 0.0
	var any_pb_work: bool = false
	var settled: bool = str(v.kind) == "settlement"
	for b in v.get("buildings", []):
		var bst: String = str(b.get("state", ""))
		if bst != "cancelled":
			standing += 1
		if bst == "building" or bst == "unpaid" or int(b.get("unpaid", 0)) > 0:
			any_pb_work = true
		if bst != "ruined" and bst != "cancelled":
			var bk: String = str(b.kind)
			if not (bst == "unpaid" and upkept_map.has(bk)):
				var lv: float = float(b.get("level", 0))
				if lv > 0.0 and settled:
					var inf_v: Variant = infra_map.get(bk)
					if inf_v != null:
						built_infra += float(inf_v) * lv
					var cap_v: Variant = cap_map.get(bk)
					if cap_v != null:
						capb += float(cap_v) * lv
	return [standing, built_infra, capb, any_pb_work]


## Incrementally updates cached stats and marks the affected payer's bills dirty in O(1).
static func on_province_buildings_changed(gd: GameData, db: WorldDB, v: Dictionary, maybe_hall: bool = true) -> void:
	var db_id: int = db.get_instance_id()
	var km: Dictionary = _kind_meta(gd)
	var vid: String = str(v.id)
	var bstats: Variant = _bldg_stats_cache.get(db_id)
	if bstats is Dictionary:
		(bstats as Dictionary)[vid] = _compute_prov_stat(v, km)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	_bump_sub(_vid_bstats_ver, db_id, vid)
	var payer_id: String = payer(db, v)
	_bump_sub(_payer_bstats_ver, db_id, payer_id)
	var pb_v: Variant = _prov_bills_cache.get(db_id)
	if pb_v is Dictionary:
		(pb_v as Dictionary).erase(vid)
	if _bills_totals_cache.has(db_id) and payer_id != "":
		_sub_dict(_bills_dirty_payers, db_id)[payer_id] = true
		var bc_v: Variant = _bills_cache.get(db_id)
		if bc_v is Dictionary:
			(bc_v as Dictionary).erase(payer_id)
	if maybe_hall:
		var hall_kinds: Dictionary = km.hall_kinds
		var has_hall_now: bool = false
		for b in v.get("buildings", []):
			if hall_kinds.has(str(b.kind)):
				has_hall_now = true
				break
		var hp_v: Variant = _hall_provs_cache.get(db_id)
		if hp_v is Array:
			var hp_arr: Array = hp_v as Array
			var was_in_hp: bool = hp_arr.has(v)
			if has_hall_now and not was_in_hp:
				hp_arr.append(v)
			if has_hall_now or was_in_hp:
				_halls_clean.erase(db_id)
		else:
			_halls_clean.erase(db_id)


## Invalidates the projection fast-path cache for province [param vid] in [param db] when buildings are ordered/mutated.
static func invalidate_proj(db: WorldDB, vid: String) -> void:
	var cache: Variant = _proj_sig.get(db.get_instance_id())
	if cache is Dictionary:
		(cache as Dictionary).erase(vid)


## Dirty-cache invalidation hook invoked by [GreatProjects] whenever a monument changes stage, refinement,
## standing state, or holder (`ADR-0008`, `ADR-0014`).
static func on_great_project_changed(
	gd: GameData, db: WorldDB, province_id: String, is_hall_gp: bool = false, invalidate_all_bills: bool = false
) -> void:
	if db == null:
		return
	if province_id != "":
		invalidate_proj(db, province_id)
		var v: Dictionary = db.peek_record(Provinces.TABLE, province_id)
		if not v.is_empty() and gd != null:
			on_province_buildings_changed(gd, db, v, is_hall_gp)
	if invalidate_all_bills:
		invalidate_bills(db)


## Invalidates bills, building stats, halls, and ownership caches (when holders/sects change).
static func invalidate_bills(db: WorldDB) -> void:
	_clear_building_caches(db.get_instance_id(), true)
	SectWorks.invalidate_cache(db)


## Invalidates only building-dependent caches (bills, stats, halls), keeping site values and payer ownership warm.
static func invalidate_building_only(db: WorldDB) -> void:
	_clear_building_caches(db.get_instance_id(), false)
	SectWorks.invalidate_prod_cands(db)


## Invalidates site base values and bills when a site grade changes.
static func invalidate_sites(db: WorldDB, invalidate_geo: bool = true) -> void:
	var db_id: int = db.get_instance_id()
	_site_vals_cache.erase(db_id)
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	SectPolitics.invalidate_site_v(db)
	SectWorks.invalidate_cache(db)
	if invalidate_geo:
		WorldSimBackend.invalidate_geo_cache(db)
	else:
		db.bump_places_version()


## Returns the per-world projected-province map so callers can fast-skip idle provinces in O(1).
static func proj_done_map(db: WorldDB) -> Dictionary:
	return _sub_dict(_proj_sig, db.get_instance_id())


## Returns cached per-province site base values `{vid: [site_val_all, {pkind: val}]}` (rebuilt only if site grades change).
static func cached_site_vals(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _site_vals_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var out: Dictionary = {}
	for v in db.all(Provinces.TABLE):
		var by_pk: Dictionary = {}
		var total: float = 0.0
		for plid in v.places:
			var p: Dictionary = db.get_record("places", str(plid))
			if p.has("site") and p.has("qi"):
				var sv: float = (
					float(p.site.get("base_output", 0.0)) * float(units.get(str(p.site.get("resource", "")), 1))
				)
				total += sv
				var pk: String = str(p.get("kind", ""))
				by_pk[pk] = float(by_pk.get(pk, 0.0)) + sv
		out[str(v.id)] = [total, by_pk]
	_site_vals_cache[db_id] = out
	return out


## Returns cached `{sect_id: [province records]}` (rebuilt only when region/sect ownership changes).
static func cached_provs_by_payer(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _provs_by_payer_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var out: Dictionary = provinces_by_payer(db)
	_provs_by_payer_cache[db_id] = out
	return out


## Returns cached `{vid: [standing, built_infra, capb, any_pb_work]}` for provinces that have buildings.
static func cached_bldg_stats(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _bldg_stats_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var km: Dictionary = _kind_meta(gd)
	var out: Dictionary = {}
	for v in db.all(Provinces.TABLE):
		if not (v.get("buildings", []) as Array).is_empty():
			out[str(v.id)] = _compute_prov_stat(v, km)
	_bldg_stats_cache[db_id] = out
	return out


static func _build_bills_for_prov(v: Dictionary, site_vals: Dictionary, up_meta: Dictionary) -> Array:
	var bs: Array = v.get("buildings", [])
	if bs.is_empty():
		return [[], 0.0, false]
	var sv_e: Array = site_vals.get(str(v.id), [0.0, {}])
	var site_val_all: float = float(sv_e[0])
	var site_val_by_pkind: Dictionary = sv_e[1] as Dictionary
	var rows: Array = []
	var due: float = 0.0
	var any_u: bool = false
	for b in bs:
		var meta_v: Variant = up_meta.get(str(b.kind))
		if meta_v == null:
			continue
		var st: String = str(b.state)
		var lv_i: int = int(b.get("level", 0))
		if st == "ruined" or st == "cancelled" or lv_i <= 0:
			continue
		var meta: Array = meta_v as Array
		var lv: float = float(lv_i)
		var u: float = float(meta[3]) * lv
		if bool(meta[1]):
			var val: float = site_val_all if meta[4] == "all_sites" else 0.0
			if meta[4] == "sites":
				for sk in meta[5]:
					val += float(site_val_by_pkind.get(str(sk), 0.0))
			if val > 0.0:
				u = float(meta[2]) * val * lv
		if u > 0.0:
			rows.append([v, b, u, int(meta[0])])
			due += u
			if not any_u and int(b.get("unpaid", 0)) > 0:
				any_u = true
	return [rows, due, any_u]


static func _prov_bill_entry(
	v: Dictionary, prov_bills: Dictionary, site_vals: Dictionary, up_meta: Dictionary
) -> Array:
	var vid: String = str(v.id)
	var entry: Variant = prov_bills.get(vid)
	if entry == null:
		entry = _build_bills_for_prov(v, site_vals, up_meta)
		prov_bills[vid] = entry
	return entry as Array


static func _payer_total_from_provs(
	plist: Array, prov_bills: Dictionary, site_vals: Dictionary, up_meta: Dictionary
) -> Array:
	var due: float = 0.0
	var any_u: bool = false
	for v in plist:
		var ea: Array = _prov_bill_entry(v, prov_bills, site_vals, up_meta)
		due += float(ea[1])
		if not any_u and bool(ea[2]):
			any_u = true
	return [due, any_u]


## Returns sorted D3-ordered bill rows for ONE payer [param payer_id] (built lazily from per-province bill cache).
static func payer_bill_rows(gd: GameData, db: WorldDB, payer_id: String) -> Array:
	var db_id: int = db.get_instance_id()
	var bc: Dictionary = _sub_dict(_bills_cache, db_id)
	var hit: Variant = bc.get(payer_id)
	if hit is Array:
		return hit as Array
	var plist: Array = cached_provs_by_payer(db).get(payer_id, _EMPTY_ARR)
	if plist.is_empty():
		return []
	var site_vals: Dictionary = cached_site_vals(gd, db)
	var up_meta: Dictionary = _kind_meta(gd).up_meta
	var prov_bills: Dictionary = _sub_dict(_prov_bills_cache, db_id)
	var rows: Array = []
	for v in plist:
		var pr: Array = _prov_bill_entry(v, prov_bills, site_vals, up_meta)[0] as Array
		if not pr.is_empty():
			rows.append_array(pr)
	if rows.size() > 1:
		rows.sort_custom(
			func(a: Array, b: Array) -> bool:
				var ga: int = int(a[3])
				var gb: int = int(b[3])
				return ga < gb or (ga == gb and str(a[1].id) < str(b[1].id))
		)
	bc[payer_id] = rows
	return rows


## Returns cached `{totals, provs, site_vals}` for [param db], updating only dirty payers in O(provs_of_payer) with zero sorting.
static func cached_world_totals(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var provs: Dictionary = cached_provs_by_payer(db)
	var site_vals: Dictionary = cached_site_vals(gd, db)
	var prov_bills: Dictionary = _sub_dict(_prov_bills_cache, db_id)
	var hit_totals: Variant = _bills_totals_cache.get(db_id)
	var totals_map: Dictionary
	if hit_totals is Dictionary:
		totals_map = hit_totals as Dictionary
		var dirty_v: Variant = _bills_dirty_payers.get(db_id)
		if dirty_v is Dictionary and not (dirty_v as Dictionary).is_empty():
			var up_meta: Dictionary = _kind_meta(gd).up_meta
			for pid in dirty_v as Dictionary:
				var tot_a: Array = _payer_total_from_provs(provs.get(pid, _EMPTY_ARR), prov_bills, site_vals, up_meta)
				if float(tot_a[0]) <= 0.0 and not bool(tot_a[1]):
					totals_map.erase(pid)
				else:
					totals_map[pid] = tot_a
			(dirty_v as Dictionary).clear()
	else:
		var up_meta: Dictionary = _kind_meta(gd).up_meta
		totals_map = {}
		for pid in provs:
			var tot_a: Array = _payer_total_from_provs(provs[pid] as Array, prov_bills, site_vals, up_meta)
			if float(tot_a[0]) > 0.0 or bool(tot_a[1]):
				totals_map[pid] = tot_a
		_bills_totals_cache[db_id] = totals_map
		_bills_dirty_payers.erase(db_id)
	return {"totals": totals_map, "provs": provs, "site_vals": site_vals}


## Returns cached `{bills, totals, provs, site_vals}` for [param db], lazily flushing only dirty payers.
static func cached_world_bills(gd: GameData, db: WorldDB) -> Dictionary:
	var base: Dictionary = cached_world_totals(gd, db)
	var bills_map: Dictionary = {}
	for pid in base.totals:
		var rows: Array = payer_bill_rows(gd, db, str(pid))
		if not rows.is_empty():
			bills_map[pid] = rows
	return {"bills": bills_map, "totals": base.totals, "provs": base.provs, "site_vals": base.site_vals}


## Returns the parsed `province_buildings.json` configuration dictionary.
static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


## Returns the building kind definition for [param k], or `{}` if absent.
static func kind(gd: GameData, k: String) -> Dictionary:
	return cfg(gd).get("kinds", {}).get(k, {})


## The level a building counts at (F4's effective level): its built level while active (or while upgrading); 0 while a
## first build, ruined, or an upkept building unpaid; a permanent building keeps its gain while unpaid.
static func effective(gd: GameData, b: Dictionary) -> int:
	var st: String = str(b.get("state", "active"))
	if st == "ruined" or st == "cancelled":
		return 0
	if st == "unpaid" and str(kind(gd, str(b.kind)).get("kind", "")) == "upkept":
		return 0
	return int(b.get("level", 0))


## Seasons a level takes to build: permanent kinds seasons x level, upkept 1 + floor(level / 3).
static func build_seasons(gd: GameData, k: String, level: int) -> int:
	var kd: Dictionary = kind(gd, k)
	return maxi(1, int(kd.get("seasons", 1)) * level) if str(kd.get("kind", "")) == "permanent" else 1 + level / 3


## The linh thach a level costs: cost_lt x growth^(L-1), x track_surcharge per level above [param free_level] (>= 0).
static func cost(gd: GameData, k: String, level: int, free_level: int = -1) -> int:
	var kd: Dictionary = kind(gd, k)
	var sur: float = (
		pow(float(MapWorks.cfg(gd).get("track_surcharge", 2.0)), float(maxi(0, level - free_level)))
		if free_level >= 0
		else 1.0
	)
	return int(round(float(kd.get("cost_lt", 0)) * pow(float(kd.get("growth", 2.0)), float(level - 1)) * sur))


## The places building kind [param k] acts on in province [param v] (rule 8, "Where a building acts").
static func acting_places(gd: GameData, db: WorldDB, v: Dictionary, k: String) -> Array:
	var kd: Dictionary = kind(gd, k)
	var acts: String = str(kd.get("acts", "province"))
	if acts == "seat":
		var seat: Dictionary = db.get_record("places", str(v.get("seat_place", "")))
		return [] if seat.is_empty() or not seat.has("qi") else [seat]
	var out: Array = []
	if acts == "sites" or acts == "all_sites":
		var kinds: Array = kd.get("sites", [])
		for pid in v.places:
			var p: Dictionary = db.get_record("places", str(pid))
			if p.has("site") and p.has("qi") and (acts == "all_sites" or kinds.has(str(p.get("kind", "")))):
				out.append(p)
	return out


## Who pays and orders province [param v]'s buildings (rule 9): a sect seated at its seat place, else region holder.
static func payer(db: WorldDB, v: Dictionary) -> String:
	var seat: Dictionary = db.get_record("places", str(v.get("seat_place", "")))
	if (
		not seat.is_empty()
		and str(seat.get("kind", "")) in ["minor_seat", "great_seat"]
		and str(seat.get("sect_id", "")) != ""
	):
		var s: Dictionary = db.get_record("sects", str(seat.sect_id))
		if not s.is_empty() and str(s.get("status", "")) == "active":
			return str(s.id)
	return str(db.get_record("regions", str(v.get("region_id", ""))).get("holder", ""))


## A new building record of kind [param k] (active at [param level], or building toward it when [param build]).
static func make(
	v: Dictionary, k: String, level: int, build: bool = false, seasons: int = 1, element: String = ""
) -> Dictionary:
	var n: int = int(v.get("next_building", 1))
	v["next_building"] = n + 1
	return {
		"id": "%s_b%d" % [str(v.id), n],
		"kind": k,
		"level": 0 if build else level,
		"target": level,
		"state": "building" if build else "active",
		"left": seasons if build else 0,
		"unpaid": 0,
		"element": element
	}


## Rule 10 at world generation: places starting buildings per seat kind, main good, landing, mines, and sect lore.
static func place_start(gd: GameData, db: WorldDB) -> void:
	var c: Dictionary = cfg(gd)
	if not bool(c.get("start_enabled", true)):
		return
	var lore := {}
	var seat_of := {}
	for h in gd.file("world_history").get("sects", []):
		lore[str(h.get("key", ""))] = h
	for s in db.all("sects"):
		var sp: Dictionary = db.get_record("places", str(s.get("hq_place_id", "")))
		if not sp.is_empty():
			var pv: String = str(sp.get("province_id", ""))
			if not seat_of.has(pv):
				seat_of[pv] = []
			seat_of[pv].append(str(s.id))
	for v in db.all(Provinces.TABLE):
		var list: Array = []
		var water: bool = (
			bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) >= int(c.get("landing_river_tiles", 6))
		)
		if str(v.kind) == "settlement":
			for e in c.get("start", {}).get(str(v.seat_kind), []):
				list.append(str(e[0]))
			var good: String = str(v.get("main_good", ""))
			for gk in c.get("good_building", {}):
				if good.begins_with(str(gk)):
					list.append(str(c.good_building[gk]))
			if str(v.seat_kind) in c.get("landing_seats", []) and water:
				list.append("landing")
		else:
			for pid in v.places:
				if str(db.get_record("places", str(pid)).get("kind", "")) == "mine":
					list.append("mine_works")
					break
		var payer_id: String = payer(db, v)
		var sect: Dictionary = db.get_record("sects", payer_id) if payer_id != "" else {}
		var at_seat: bool = seat_of.has(str(v.id)) and Array(seat_of[str(v.id)]).has(payer_id)
		if not sect.is_empty():
			var h: Dictionary = lore.get(str(sect.get("key", "")), {})
			if at_seat:
				var sk: String = str(c.get("lore_specialty", {}).get(str(h.get("specialty", "")), ""))
				if sk != "" and not list.has(sk):
					list.append(sk)
				var craft: String = str(h.get("craft", "")).to_lower()
				for kw in c.get("lore_craft", []):
					var k: String = str(kw[1])
					if craft.contains(str(kw[0]).to_lower()) and not list.has(k) and (k != "landing" or water):
						list.append(k)
			for k in c.get("sect_extra", {}).get(str(sect.get("key", "")), {}).get("held_provinces", []):
				if not list.has(str(k)):
					list.append(str(k))
		var bs: Array = v.get("buildings", [])
		for k in list:
			bs.append(make(v, k, start_level(gd, sect, str(k), at_seat)))
		v["buildings"] = bs
	_proj_sig.erase(db.get_instance_id())
	invalidate_bills(db)


## A starting building's level: max(1, round(payer sect's authored level x per_track_level)) x away_factor outside seat; 1 unheld.
static func start_level(gd: GameData, sect: Dictionary, k: String, at_seat: bool) -> int:
	var sl: Dictionary = cfg(gd).get("start_level", {})
	if sect.is_empty() or Array(sl.get("flat_groups", [])).has(str(kind(gd, k).get("group", ""))):
		return 1
	var t: float = float(sect.get("levels", {}).get(str(kind(gd, k).get("track", "holdings")), 0))
	return maxi(
		1,
		int(round(t * float(sl.get("per_track_level", 0.34)) * (1.0 if at_seat else float(sl.get("away_factor", 0.5)))))
	)


## Rule 13 step 1 and projection: advances build timers and unpaid/ruin states, then projects live buildings onto places.
static func season(gd: GameData, db: WorldDB, v: Dictionary) -> void:
	var bs: Array = v.get("buildings", _EMPTY_ARR)
	var cache: Dictionary = _sub_dict(_proj_sig, db.get_instance_id())
	var vid_v: Variant = v["id"]
	var vid: String = vid_v if vid_v is String else str(vid_v)
	var cached_sig: Variant = cache.get(vid)
	var km: Dictionary = _kind_meta(gd)
	var upkept_map: Dictionary = km.upkept_map
	var hall_kinds: Dictionary = km.hall_kinds
	var ruin: int = int(km.ruin_seasons)
	var any_active_work: bool = false
	var state_changed: bool = false
	var hall_changed: bool = false
	for b in bs:
		var st_v: Variant = b.state
		var st: String = st_v if st_v is String else str(st_v)
		if st == "building":
			any_active_work = true
			var left_n: int = int(b.get("left", 1)) - 1
			b["left"] = left_n
			if left_n <= 0:
				var bk_v: Variant = b.kind
				var bk: String = bk_v if bk_v is String else str(bk_v)
				b["level"] = int(b.target)
				b["state"] = "active"
				b["unpaid"] = 0
				state_changed = true
				if hall_kinds.has(bk):
					hall_changed = true
		elif st == "active" or st == "unpaid":
			var unp: int = int(b.get("unpaid", 0))
			if st == "unpaid" or unp > 0:
				any_active_work = true
				var bk_v2: Variant = b.kind
				var bk2: String = bk_v2 if bk_v2 is String else str(bk_v2)
				var new_st: String = (
					"ruined" if (unp >= ruin and upkept_map.has(bk2)) else ("unpaid" if unp > 0 else "active")
				)
				if new_st != st:
					b["state"] = new_st
					state_changed = true
					if hall_kinds.has(bk2):
						hall_changed = true
	if cached_sig != null and not state_changed:
		return
	if cached_sig == null and not any_active_work and not state_changed and bs.is_empty():
		grow_sites(gd, db, v, km)
		_project_impl(gd, db, v, km, hall_changed, "")
		return
	var sig: String = _live_proj_sig_km(km, v)
	if cached_sig is String and (cached_sig as String) == sig:
		if state_changed:
			on_province_buildings_changed(gd, db, v, hall_changed)
		return
	grow_sites(gd, db, v, km)
	_project_impl(gd, db, v, km, hall_changed, sig)


static func _live_proj_sig(gd: GameData, v: Dictionary) -> String:
	return _live_proj_sig_km(_kind_meta(gd), v)


static func _live_proj_sig_km(km: Dictionary, v: Dictionary) -> String:
	var live_map: Dictionary = km.live_map
	var upkept_map: Dictionary = km.upkept_map
	var first_part: String = ""
	var sig_parts: Array = []
	for b in v.get("buildings", _EMPTY_ARR):
		var bk_v: Variant = b.kind
		var bk2: String = bk_v if bk_v is String else str(bk_v)
		if live_map.has(bk2):
			var st_v: Variant = b.state
			var st2: String = st_v if st_v is String else str(st_v)
			var eff: int = (
				0
				if (st2 == "ruined" or st2 == "cancelled" or (st2 == "unpaid" and upkept_map.has(bk2)))
				else int(b.get("level", 0))
			)
			if eff > 0:
				var part: String = "%s:%d:%s" % [bk2, eff, str(b.get("element", ""))]
				if first_part.is_empty():
					first_part = part
				elif sig_parts.is_empty():
					sig_parts = [first_part, part]
				else:
					sig_parts.append(part)
	return first_part if sig_parts.is_empty() else "|".join(sig_parts)


## Stage 3, site growth: a site that started at grade minor scales up with matching production building levels up to density cap.
static func grow_sites(gd: GameData, db: WorldDB, v: Dictionary, km_opt: Variant = null) -> void:
	var km: Dictionary = km_opt as Dictionary if km_opt is Dictionary else _kind_meta(gd)
	var skip_kinds: Dictionary = km.growth_skip_kinds
	var eligible: Variant = null
	for pid in v.places:
		var p: Dictionary = db.peek_record("places", pid if pid is String else str(pid))
		if not p.has("site") or str(p.get("site_grade", "")) != "minor":
			continue
		if skip_kinds.has(str(p.site.get("kind", ""))):
			continue
		if eligible == null:
			eligible = [p]
		else:
			(eligible as Array).append(p)
	if eligible == null:
		return
	var mp: Dictionary = gd.file(MapProduction.DATA_FILE)
	var order: Array = ["minor", "small", "medium", "large"]
	var upkept_map: Dictionary = km.upkept_map
	var live_site_kinds: Dictionary = km.live_site_kinds
	var step_levels: Dictionary = km.growth_step_levels
	var levels_by_pk := {}
	for b in v.get("buildings", _EMPTY_ARR):
		var bk_v: Variant = b.kind
		var bk: String = bk_v if bk_v is String else str(bk_v)
		var sk_arr_v: Variant = live_site_kinds.get(bk)
		if sk_arr_v == null:
			continue
		var st_v: Variant = b.state
		var st: String = st_v if st_v is String else str(st_v)
		var eff: int = (
			0
			if (st == "ruined" or st == "cancelled" or (st == "unpaid" and upkept_map.has(bk)))
			else int(b.get("level", 0))
		)
		if eff <= 0:
			continue
		for sk in sk_arr_v as Array:
			levels_by_pk[sk] = int(levels_by_pk.get(sk, 0)) + eff
	var g_pids := PackedStringArray()
	var g_bo := PackedFloat64Array()
	var g_rm := PackedFloat64Array()
	for p_v in eligible as Array:
		var p: Dictionary = p_v as Dictionary
		var land: float = LandQi.effective_base_density(p, true)
		var cap: String = "small"
		for g in mp.grade_by_density:
			if land >= float(g[0]):
				cap = str(g[1])
				break
		var p_lv: int = int(levels_by_pk.get(str(p.get("kind", "")), 0)) if p.has("qi") else 0
		var per: int = maxi(1, int(step_levels.get(str(p.site.get("kind", "")), 1)))
		var grade: String = str(order[mini(maxi(0, p_lv - 1) / per, order.find(cap))])
		if grade == str(p.site.get("grade", "")):
			continue
		var frac: float = float(p.site.reserve) / maxf(float(p.site.reserve_max), 1e-9)
		var base: float = (
			float(mp.site_grade_value[grade])
			* float(mp.kind_value_mult[str(p.site.kind)])
			/ maxf(1.0, float(mp.unit_value.get(str(p.site.resource), 1)))
		)
		p.site["grade"] = grade
		p.site["base_output"] = snappedf(base, 0.01)
		p.site["reserve_max"] = snappedf(float(mp.reserve_seasons) * base, 0.01)
		p.site["reserve"] = snappedf(frac * float(p.site.reserve_max), 0.01)
		g_pids.append(str(p.get("id", "")))
		g_bo.append(float(p.site["base_output"]))
		g_rm.append(float(p.site["reserve_max"]))
	if not g_pids.is_empty():
		var patched: bool = WorldSimBackend.patch_geo_site_grades(
			db, {"site_place_ids": g_pids, "site_base_output": g_bo, "site_reserve_max": g_rm}, gd
		)
		invalidate_sites(db, not patched)


## Writes [param v]'s live buildings as works (by "province") at the places they act on and refreshes works_prod.
static func project(gd: GameData, db: WorldDB, v: Dictionary) -> void:
	_project_impl(gd, db, v, _kind_meta(gd), false, null)


static func _project_impl(
	gd: GameData, db: WorldDB, v: Dictionary, km: Dictionary, hall_changed: bool, sig_opt: Variant
) -> void:
	var touched := {}
	var seat_id: String = str(v.get("seat_place", ""))
	var seat_place: Dictionary = {}
	var seat_found: bool = false
	var qi_site_places: Variant = null
	for pid in v.places:
		var pid_s: String = pid if pid is String else str(pid)
		var p: Dictionary = db.peek_record("places", pid_s)
		if pid_s == seat_id and seat_id != "":
			seat_place = p
			seat_found = true
		var has_qi: bool = p.has("qi")
		if has_qi:
			var qi_d: Dictionary = p.qi
			if qi_d.has("layer2"):
				var l2: Dictionary = qi_d.layer2
				var erase_keys: Variant = null
				for key in l2:
					if str(l2[key].get("by", "")) == BY:
						if erase_keys == null:
							erase_keys = [key]
						else:
							(erase_keys as Array).append(key)
				if erase_keys != null:
					for key in erase_keys as Array:
						l2.erase(key)
					touched[str(p.id)] = p
			if p.has("site"):
				if qi_site_places == null:
					qi_site_places = [p]
				else:
					(qi_site_places as Array).append(p)
	var live_proj_kinds: Dictionary = km.live_proj_kinds
	var upkept_map: Dictionary = km.upkept_map
	for b in v.get("buildings", _EMPTY_ARR):
		var bk_v: Variant = b.kind
		var bk: String = bk_v if bk_v is String else str(bk_v)
		var pmeta_v: Variant = live_proj_kinds.get(bk)
		if pmeta_v == null:
			continue
		var st_v: Variant = b.state
		var st: String = st_v if st_v is String else str(st_v)
		var lv: int = (
			0
			if (st == "ruined" or st == "cancelled" or (st == "unpaid" and upkept_map.has(bk)))
			else int(b.get("level", 0))
		)
		if lv <= 0:
			continue
		var pmeta: Array = pmeta_v as Array
		var elem_s: String = str(b.get("element", ""))
		var key: String = str(pmeta[0]) + ((":" + elem_s) if bool(pmeta[1]) else "")
		var acts: String = str(pmeta[2])
		var targets: Array = _EMPTY_ARR
		if acts == "seat":
			if not seat_found and seat_id != "":
				seat_place = db.peek_record("places", seat_id)
				seat_found = true
			if not seat_place.is_empty() and seat_place.has("qi"):
				targets = [seat_place]
		elif (acts == "sites" or acts == "all_sites") and qi_site_places != null:
			if acts == "all_sites":
				targets = qi_site_places as Array
			else:
				var skinds: Array = pmeta[3] as Array
				var filt: Variant = null
				for sp_v in qi_site_places as Array:
					var sp: Dictionary = sp_v as Dictionary
					if skinds.has(str(sp.get("kind", ""))):
						if filt == null:
							filt = [sp]
						else:
							(filt as Array).append(sp)
				if filt != null:
					targets = filt as Array
		for p_v in targets:
			var p: Dictionary = p_v as Dictionary
			if not p.qi.has("layer2"):
				p.qi["layer2"] = {}
			var e: Dictionary = p.qi.layer2.get(key, {"level": 0, "unpaid": 0, "element": elem_s, "by": BY})
			if str(e.get("by", "")) != BY:
				continue
			e["level"] = int(e.level) + lv
			p.qi.layer2[key] = e
			touched[str(p.id)] = p
	for pid in touched:
		var p: Dictionary = touched[pid]
		if p.has("site"):
			p.site["works_prod"] = MapWorks.production_gain(gd, p.qi)
		TalentPlace.invalidate_place_q(db, str(pid))
	on_province_buildings_changed(gd, db, v, hall_changed)
	var final_sig: String = sig_opt as String if sig_opt is String else _live_proj_sig_km(km, v)
	_sub_dict(_proj_sig, db.get_instance_id())[str(v.id)] = final_sig


static func _halls_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k in a:
		if not b.has(k) or int(a[k]) != int(b[k]):
			return false
	return true


## Stage 4: each season's hall totals: sect["halls"] and region["halls"] for every kind with a value_per_member hook.
## Preserves existing dict references on unchanged sects/regions to avoid churning RatingService ephemeral caches.
static func tally_halls(gd: GameData, db: WorldDB, skip_if_clean: bool = false) -> void:
	var db_id: int = db.get_instance_id()
	if skip_if_clean and _halls_clean.has(db_id):
		return
	var hall_kinds: Dictionary = _kind_meta(gd).hall_kinds
	var all_sects: Array = db.all("sects")
	var all_regions: Array = db.all("regions")
	var seat_of := {}
	for s in all_sects:
		if str(s.get("status", "")) == "active":
			var hq: String = str(s.get("hq_place_id", ""))
			if hq != "":
				seat_of[hq] = str(s.id)
	var next_sect_halls := {}
	var next_reg_halls := {}
	if not hall_kinds.is_empty():
		var hp_v: Variant = _hall_provs_cache.get(db_id) if skip_if_clean else null
		var hall_provs: Array
		if hp_v is Array:
			hall_provs = hp_v as Array
		else:
			hall_provs = []
			for v in db.all(Provinces.TABLE):
				for b in v.get("buildings", []):
					if hall_kinds.has(str(b.kind)):
						hall_provs.append(v)
						break
			_hall_provs_cache[db_id] = hall_provs
		for v in hall_provs:
			var here_sid: String = ""
			for pid in v.places:
				var sc_v: Variant = seat_of.get(str(pid))
				if sc_v != null:
					here_sid = str(sc_v)
			var rid: String = str(v.get("region_id", ""))
			for b in v.get("buildings", []):
				var bk: String = str(b.kind)
				var is_upkept: Variant = hall_kinds.get(bk)
				if is_upkept == null:
					continue
				var st: String = str(b.get("state", "active"))
				var lv: int = int(b.get("level", 0))
				if st == "ruined" or st == "cancelled" or (st == "unpaid" and bool(is_upkept)) or lv <= 0:
					continue
				if here_sid != "":
					var sh_v: Variant = next_sect_halls.get(here_sid)
					if sh_v == null:
						sh_v = {}
						next_sect_halls[here_sid] = sh_v
					var sh: Dictionary = sh_v as Dictionary
					sh[bk] = int(sh.get(bk, 0)) + lv
				if rid != "":
					var rh_v: Variant = next_reg_halls.get(rid)
					if rh_v == null:
						rh_v = {}
						next_reg_halls[rid] = rh_v
					var rh: Dictionary = rh_v as Dictionary
					rh[bk] = int(rh.get(bk, 0)) + lv
	for s in all_sects:
		var sid: String = str(s.id)
		var nh_v: Variant = next_sect_halls.get(sid)
		var old_v: Variant = s.get("halls", null)
		if nh_v == null:
			if not (old_v is Dictionary) or not (old_v as Dictionary).is_empty():
				s["halls"] = {}
		else:
			var nh: Dictionary = nh_v as Dictionary
			if not (old_v is Dictionary) or not _halls_equal(old_v as Dictionary, nh):
				s["halls"] = nh
	for r in all_regions:
		var rid: String = str(r.id)
		var nrh_v: Variant = next_reg_halls.get(rid)
		var old_rv: Variant = r.get("halls", null)
		if nrh_v == null:
			if not (old_rv is Dictionary) or not (old_rv as Dictionary).is_empty():
				r["halls"] = {}
		else:
			var nrh: Dictionary = nrh_v as Dictionary
			if not (old_rv is Dictionary) or not _halls_equal(old_rv as Dictionary, nrh):
				r["halls"] = nrh
	_halls_clean[db_id] = true


## Hall levels of [param kind] at sect [param sect_id]'s seat this season (0 with no sect or none built).
static func sect_hall(db: WorldDB, sect_id: String, k: String) -> int:
	if sect_id == "" or not db.has_record("sects", sect_id):
		return 0
	return int(db.get_record("sects", sect_id).get("halls", {}).get(k, 0))


## A building's upkeep this season: upkeep x level, or upkeep_site_frac x acting sites' base value x level.
static func upkeep_of(gd: GameData, db: WorldDB, v: Dictionary, b: Dictionary) -> float:
	var kd: Dictionary = kind(gd, str(b.kind))
	if (
		not bool(kd.get("live", false))
		or str(kd.get("kind", "")) != "upkept"
		or str(b.state) in ["ruined", "cancelled"]
		or int(b.get("level", 0)) <= 0
	):
		return 0.0
	var lv: float = float(b.level)
	if kd.has("upkeep_site_frac"):
		var val: float = 0.0
		var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
		for p in acting_places(gd, db, v, str(b.kind)):
			val += float(p.site.get("base_output", 0.0)) * float(units.get(str(p.site.get("resource", "")), 1))
		if val > 0.0:
			return float(kd.upkeep_site_frac) * val * lv
	return float(kd.get("upkeep", 0.0)) * lv


## All provinces grouped by payer sect id in one pass: {sect_id: [province records]}.
static func provinces_by_payer(db: WorldDB) -> Dictionary:
	var active_sects := {}
	var reg_holder := {}
	var out: Dictionary = {}
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			active_sects[str(s.id)] = true
	for r in db.all("regions"):
		reg_holder[str(r.id)] = str(r.get("holder", ""))
	for v in db.all(Provinces.TABLE):
		var pid: String = _payer_fast(db, v, active_sects, reg_holder)
		if pid == "":
			continue
		var list: Variant = out.get(pid)
		if list == null:
			out[pid] = [v]
		else:
			(list as Array).append(v)
	return out


static func _payer_fast(db: WorldDB, v: Dictionary, active_sects: Dictionary, reg_holder: Dictionary) -> String:
	var spid: String = str(v.get("seat_place", ""))
	if spid != "":
		var seat: Dictionary = db.get_record("places", spid)
		var sk: String = str(seat.get("kind", ""))
		if sk == "minor_seat" or sk == "great_seat":
			var ssid: String = str(seat.get("sect_id", ""))
			if ssid != "" and active_sects.has(ssid):
				return ssid
	return str(reg_holder.get(str(v.get("region_id", "")), ""))


## Returns cached `{payer_id: bill_rows}` for [param db], optionally filling [param out_provs_by_payer].
static func bills_by_payer(gd: GameData, db: WorldDB, out_provs_by_payer: Variant = null) -> Dictionary:
	var entry: Dictionary = cached_world_bills(gd, db)
	if out_provs_by_payer is Dictionary:
		var dest: Dictionary = out_provs_by_payer as Dictionary
		for k in entry.provs:
			dest[k] = entry.provs[k]
	return entry.bills as Dictionary


## Returns cached `{sect_id: [due_total: float, any_unpaid: bool]}` aligned with `bills_by_payer`.
static func bills_totals_by_payer(gd: GameData, db: WorldDB) -> Dictionary:
	return cached_world_bills(gd, db).totals as Dictionary


## The buildings [param sect] pays for: [[province, building, upkeep]], in D3's order.
static func bills(gd: GameData, db: WorldDB, sect: Dictionary) -> Array:
	var out: Array = []
	for v in db.all(Provinces.TABLE):
		if payer(db, v) != str(sect.id):
			continue
		for b in v.get("buildings", []):
			var u: float = upkeep_of(gd, db, v, b)
			if u > 0.0:
				out.append([v, b, u])
	out.sort_custom(
		func(a, b):
			var ga: int = PRIORITY.find(str(kind(gd, str(a[1].kind)).get("group", "")))
			var gb: int = PRIORITY.find(str(kind(gd, str(b[1].kind)).get("group", "")))
			return ga < gb or (ga == gb and str(a[1].id) < str(b[1].id))
	)
	return out


## Marks [param sect]'s bills paid in D3's order for [param frac] (0-1) of the total; the rest count an unpaid season.
static func settle(gd: GameData, db: WorldDB, sect: Dictionary, frac: float) -> void:
	settle_rows(bills(gd, db, sect), frac)


## Settles precomputed D3-ordered bill [param rows] for [param frac] (0-1).
static func settle_rows(
	rows: Array, frac: float, db: WorldDB = null, gd: GameData = null, payer_id: String = ""
) -> void:
	var due: float = 0.0
	for row in rows:
		due += float(row[2])
	var left: float = clampf(frac, 0.0, 1.0) * due + 1e-6
	var toggled_provs := {}
	var any_unpaid_after: bool = false
	for row in rows:
		var b: Dictionary = row[1]
		var prev: int = int(b.get("unpaid", 0))
		if left >= float(row[2]):
			left -= float(row[2])
			b["unpaid"] = 0
			if prev > 0:
				toggled_provs[str(row[0].id)] = row[0]
		else:
			b["unpaid"] = prev + 1
			any_unpaid_after = true
			left = 0.0
			if prev == 0:
				toggled_provs[str(row[0].id)] = row[0]
	if db == null:
		return
	var db_id: int = db.get_instance_id()
	if payer_id != "":
		var tm_v: Variant = _bills_totals_cache.get(db_id)
		if tm_v is Dictionary and (tm_v as Dictionary).has(payer_id):
			((tm_v as Dictionary)[payer_id] as Array)[1] = any_unpaid_after
	if toggled_provs.is_empty():
		return
	var pb_v: Variant = _prov_bills_cache.get(db_id)
	if pb_v is Dictionary:
		for vid in toggled_provs:
			(pb_v as Dictionary).erase(vid)
	var bstats: Variant = _bldg_stats_cache.get(db_id)
	if bstats is Dictionary and gd != null:
		var km: Dictionary = _kind_meta(gd)
		for vid in toggled_provs:
			(bstats as Dictionary)[vid] = _compute_prov_stat(toggled_provs[vid] as Dictionary, km)
	else:
		_bldg_stats_cache.erase(db_id)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	for t_vid in toggled_provs:
		_bump_sub(_vid_bstats_ver, db_id, str(t_vid))
	if payer_id != "":
		_bump_sub(_payer_bstats_ver, db_id, payer_id)
	else:
		_payer_bstats_ver.erase(db_id)
