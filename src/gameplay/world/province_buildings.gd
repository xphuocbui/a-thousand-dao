class_name ProvinceBuildings
extends RefCounted

## Province buildings (design/gdd/provinces.md rules 7-10 and States; design/quick-specs/province-building-catalogue.md;
## provinces-runtime Stage 2). One catalogue (assets/data/province_buildings.json); the province record holds each
## building: {id, kind, level (built), target, state, left (build seasons), unpaid, element}. States: building (a first
## build or an upgrade; an upgrade keeps counting at the built level), active, unpaid (an upkept building counts 0, a
## permanent one keeps its gain), ruined (after ruin_seasons unpaid: counts 0 until repaired). The record of truth is the
## province: [method project] writes each building's effective level as a Travel & Map work (by "province") at the
## places it acts on, so Formula B, match and Formula H's G_f read it unchanged; a place's own works (a player's abode)
## are left alone. Kinds with live false are placed for slots but not billed, ordered or projected until their stage.
##
## Usage:
## [codeblock]
## ProvinceBuildings.place_start(gd, db)          # WorldBuilder, after the first province season (goods known)
## ProvinceBuildings.season(gd, db, v)            # Provinces.season: advance, then project
## var paid := ProvinceBuildings.pay(gd, db, sect, money)   # WorldMoney (SectWorks.upkeep): upkeep by priority
## [/codeblock]

const FILE := "province_buildings"
const BY := "province"
const PRIORITY := ["production", "logistics", "society", "cultivation"]   # D3 (user, 2026-11-24): production first
## Great Projects upkeep priority index in `SectWorks.upkeep` (strictly after `PRIORITY` indices 0..3; R2 note #3).
const GREAT_PROJECT_PRIORITY: int = 4
static var _proj_sig: Dictionary = {}            # db_id -> {province_id -> signature of projected live buildings}
static var _bills_cache: Dictionary = {}         # db_id -> {sect_id: [[v, b, u, prio]]} (built lazily when needed)
static var _prov_bills_cache: Dictionary = {}    # db_id -> {vid: [rows, due_f, any_u]}
static var _bills_totals_cache: Dictionary = {}  # db_id -> {sect_id: [due_total: float, any_unpaid: bool]}
static var _bills_dirty_payers: Dictionary = {}  # db_id -> {sect_id: true}
static var _provs_by_payer_cache: Dictionary = {} # db_id -> {sect_id: [v]}
static var _site_vals_cache: Dictionary = {}     # db_id -> {vid: [site_val_all, site_val_by_pkind]}
static var _bldg_stats_cache: Dictionary = {}    # db_id -> {vid: [standing, built_infra, capb, any_pb_work]}
static var _bstats_ver: Dictionary = {}          # db_id -> int (bumped whenever any province's building stats change)
static var _payer_bstats_ver: Dictionary = {}    # db_id -> {payer_id: int}
static var _vid_bstats_ver: Dictionary = {}      # db_id -> {vid: int}
static var _halls_clean: Dictionary = {}         # db_id -> true when sect/region halls are up to date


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


static func bstats_version(db: WorldDB) -> int:
	return int(_bstats_ver.get(db.get_instance_id(), 0))


static func payer_bstats_version(db: WorldDB, payer_id: String) -> int:
	var sub: Variant = _payer_bstats_ver.get(db.get_instance_id())
	return int((sub as Dictionary).get(payer_id, 0)) if sub is Dictionary else 0


static func vid_bstats_version_map(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var sub: Variant = _vid_bstats_ver.get(db_id)
	if sub == null:
		sub = {}
		_vid_bstats_ver[db_id] = sub
	return sub as Dictionary


static func _bump_vid_bstats(db_id: int, vid: String) -> void:
	var sub: Variant = _vid_bstats_ver.get(db_id)
	if sub == null:
		sub = {}
		_vid_bstats_ver[db_id] = sub
	(sub as Dictionary)[vid] = int((sub as Dictionary).get(vid, 0)) + 1


static func _bump_payer_bstats(db_id: int, payer_id: String) -> void:
	if payer_id == "":
		return
	var sub: Variant = _payer_bstats_ver.get(db_id)
	if sub == null:
		sub = {}
		_payer_bstats_ver[db_id] = sub
	(sub as Dictionary)[payer_id] = int((sub as Dictionary).get(payer_id, 0)) + 1
static var _hall_provs_cache: Dictionary = {}    # db_id -> [v] provinces that contain at least one hall kind
static var _kind_meta_cache: Dictionary = {}     # gd_id -> {infra_map, cap_map, upkept_map, up_meta, hall_kinds}


static func _kind_meta(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var hit: Variant = _kind_meta_cache.get(gid)
	if hit is Dictionary:
		return hit as Dictionary
	var kinds: Dictionary = cfg(gd).get("kinds", {})
	var infra_map := {}
	var cap_map := {}
	var upkept_map := {}
	var up_meta := {}
	var hall_kinds := {}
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
			if is_up:
				up_meta[ks] = [
					PRIORITY.find(str(kd.get("group", ""))),
					kd.has("upkeep_site_frac"),
					float(kd.get("upkeep_site_frac", 0.0)),
					float(kd.get("upkeep", 0.0)),
					str(kd.get("acts", "province")),
					kd.get("sites", []),
				]
			if kd.has("value_per_member"):
				hall_kinds[ks] = is_up
	var out := {"infra_map": infra_map, "cap_map": cap_map, "upkept_map": upkept_map, "up_meta": up_meta, "hall_kinds": hall_kinds}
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


## Incrementally updates cached stats and marks the affected payer's bills dirty in O(1),
## instead of eagerly rebuilding and sorting 100-province bill tables on every building change.
static func on_province_buildings_changed(gd: GameData, db: WorldDB, v: Dictionary, maybe_hall: bool = true) -> void:
	var db_id: int = db.get_instance_id()
	var km: Dictionary = _kind_meta(gd)
	var vid: String = str(v.id)
	var bstats: Variant = _bldg_stats_cache.get(db_id)
	if bstats is Dictionary:
		(bstats as Dictionary)[vid] = _compute_prov_stat(v, km)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	_bump_vid_bstats(db_id, vid)
	var payer_id: String = payer(db, v)
	_bump_payer_bstats(db_id, payer_id)
	var pb_v: Variant = _prov_bills_cache.get(db_id)
	if pb_v is Dictionary:
		(pb_v as Dictionary).erase(vid)
	if _bills_totals_cache.has(db_id) and payer_id != "":
		var dp: Variant = _bills_dirty_payers.get(db_id)
		if dp == null:
			dp = {}
			_bills_dirty_payers[db_id] = dp
		(dp as Dictionary)[payer_id] = true
		var bc_v: Variant = _bills_cache.get(db_id)
		if bc_v is Dictionary:
			(bc_v as Dictionary).erase(payer_id)
	if maybe_hall:
		_halls_clean.erase(db_id)
		var hp_v: Variant = _hall_provs_cache.get(db_id)
		if hp_v is Array:
			var hp_arr: Array = hp_v as Array
			if not hp_arr.has(v):
				var hall_kinds: Dictionary = km.hall_kinds
				for b in v.get("buildings", []):
					if hall_kinds.has(str(b.kind)):
						hp_arr.append(v)
						break


## Invalidates the projection fast-path cache for province [param vid] in [param db] when buildings are ordered/mutated.
static func invalidate_proj(db: WorldDB, vid: String) -> void:
	var cache: Variant = _proj_sig.get(db.get_instance_id())
	if cache is Dictionary:
		(cache as Dictionary).erase(vid)


## Dirty-cache invalidation hook invoked by [GreatProjects] whenever a monument changes stage, refinement,
## standing state, or holder (`ADR-0008`, `ADR-0014`).
static func on_great_project_changed(gd: GameData, db: WorldDB, province_id: String, is_hall_gp: bool = false, invalidate_all_bills: bool = false) -> void:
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
	var db_id: int = db.get_instance_id()
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	_provs_by_payer_cache.erase(db_id)
	_bldg_stats_cache.erase(db_id)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	_payer_bstats_ver.erase(db_id)
	_vid_bstats_ver.erase(db_id)
	_halls_clean.erase(db_id)
	_hall_provs_cache.erase(db_id)
	SectWorks.invalidate_cache(db)


## Invalidates only building-dependent caches (bills, stats, halls), keeping site values and payer ownership warm.
static func invalidate_building_only(db: WorldDB) -> void:
	var db_id: int = db.get_instance_id()
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	_bldg_stats_cache.erase(db_id)
	_bstats_ver[db_id] = int(_bstats_ver.get(db_id, 0)) + 1
	_payer_bstats_ver.erase(db_id)
	_vid_bstats_ver.erase(db_id)
	_halls_clean.erase(db_id)
	_hall_provs_cache.erase(db_id)
	SectWorks.invalidate_prod_cands(db)


## Invalidates site base values and bills when a site grade changes.
static func invalidate_sites(db: WorldDB) -> void:
	var db_id: int = db.get_instance_id()
	_site_vals_cache.erase(db_id)
	_bills_cache.erase(db_id)
	_prov_bills_cache.erase(db_id)
	_bills_totals_cache.erase(db_id)
	_bills_dirty_payers.erase(db_id)
	SectPolitics.invalidate_site_v(db)
	SectWorks.invalidate_cache(db)
	WorldSimBackend.invalidate_geo_cache(db)


## Returns the per-world projected-province map so callers can fast-skip idle provinces in O(1).
static func proj_done_map(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var cache: Variant = _proj_sig.get(db_id)
	if cache == null:
		cache = {}
		_proj_sig[db_id] = cache
	return cache as Dictionary


## Returns cached per-province site base values `{vid: [site_val_all, {pkind: val}]}` (rebuilt only if site grades change).
static func cached_site_vals(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _site_vals_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var out: Dictionary = {}
	for v in db.all(Provinces.TABLE):
		var site_val_by_pkind: Dictionary = {}
		var site_val_all: float = 0.0
		for plid in v.places:
			var p: Dictionary = db.get_record("places", str(plid))
			if p.has("site") and p.has("qi"):
				var sv: float = float(p.site.get("base_output", 0.0)) * float(units.get(str(p.site.get("resource", "")), 1))
				site_val_all += sv
				var pk: String = str(p.get("kind", ""))
				site_val_by_pkind[pk] = float(site_val_by_pkind.get(pk, 0.0)) + sv
		out[str(v.id)] = [site_val_all, site_val_by_pkind]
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
		var bk: String = str(b.kind)
		var meta_v: Variant = up_meta.get(bk)
		if meta_v == null:
			continue
		var st: String = str(b.state)
		if st == "ruined" or st == "cancelled":
			continue
		var lv_i: int = int(b.get("level", 0))
		if lv_i <= 0:
			continue
		var meta: Array = meta_v as Array
		var lv: float = float(lv_i)
		var u: float = 0.0
		if bool(meta[1]):
			var val: float = 0.0
			var acts: String = meta[4]
			if acts == "all_sites":
				val = site_val_all
			elif acts == "sites":
				for sk in meta[5]:
					val += float(site_val_by_pkind.get(str(sk), 0.0))
			u = float(meta[2]) * val * lv if val > 0.0 else float(meta[3]) * lv
		else:
			u = float(meta[3]) * lv
		if u > 0.0:
			rows.append([v, b, u, int(meta[0])])
			due += u
			if not any_u and int(b.get("unpaid", 0)) > 0:
				any_u = true
	return [rows, due, any_u]


static func _payer_total_from_provs(plist: Array, prov_bills: Dictionary, site_vals: Dictionary, up_meta: Dictionary) -> Array:
	var due: float = 0.0
	var any_u: bool = false
	for v in plist:
		var vid: String = str(v.id)
		var entry: Variant = prov_bills.get(vid)
		if entry == null:
			entry = _build_bills_for_prov(v, site_vals, up_meta)
			prov_bills[vid] = entry
		var ea: Array = entry as Array
		due += float(ea[1])
		if not any_u and bool(ea[2]):
			any_u = true
	return [due, any_u]


## Returns sorted D3-ordered bill rows for ONE payer [param payer_id] (built lazily from per-province bill cache).
static func payer_bill_rows(gd: GameData, db: WorldDB, payer_id: String) -> Array:
	var db_id: int = db.get_instance_id()
	var bc_v: Variant = _bills_cache.get(db_id)
	var bc: Dictionary
	if bc_v is Dictionary:
		bc = bc_v as Dictionary
		var hit: Variant = bc.get(payer_id)
		if hit is Array:
			return hit as Array
	else:
		bc = {}
		_bills_cache[db_id] = bc
	var provs: Dictionary = cached_provs_by_payer(db)
	var plist: Array = provs.get(payer_id, [])
	if plist.is_empty():
		return []
	var site_vals: Dictionary = cached_site_vals(gd, db)
	var up_meta: Dictionary = _kind_meta(gd).up_meta
	var prov_bills: Dictionary = _prov_bills_cache.get(db_id, {})
	if not _prov_bills_cache.has(db_id):
		_prov_bills_cache[db_id] = prov_bills
	var rows: Array = []
	for v in plist:
		var vid: String = str(v.id)
		var entry: Variant = prov_bills.get(vid)
		if entry == null:
			entry = _build_bills_for_prov(v, site_vals, up_meta)
			prov_bills[vid] = entry
		var pr: Array = (entry as Array)[0] as Array
		if not pr.is_empty():
			rows.append_array(pr)
	if rows.size() > 1:
		rows.sort_custom(func(a: Array, b: Array) -> bool:
			var ga: int = int(a[3])
			var gb: int = int(b[3])
			return ga < gb or (ga == gb and str(a[1].id) < str(b[1].id)))
	bc[payer_id] = rows
	return rows


## Returns cached `{totals, provs, site_vals}` for [param db], updating only dirty payers in O(provs_of_payer) with zero sorting.
static func cached_world_totals(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var provs: Dictionary = cached_provs_by_payer(db)
	var site_vals: Dictionary = cached_site_vals(gd, db)
	var prov_bills: Dictionary = _prov_bills_cache.get(db_id, {})
	if not _prov_bills_cache.has(db_id):
		_prov_bills_cache[db_id] = prov_bills
	var hit_totals: Variant = _bills_totals_cache.get(db_id)
	var totals_map: Dictionary
	if hit_totals is Dictionary:
		totals_map = hit_totals as Dictionary
		var dirty_v: Variant = _bills_dirty_payers.get(db_id)
		if dirty_v is Dictionary and not (dirty_v as Dictionary).is_empty():
			var up_meta: Dictionary = _kind_meta(gd).up_meta
			for pid in (dirty_v as Dictionary):
				var plist: Array = provs.get(pid, [])
				var tot_a: Array = _payer_total_from_provs(plist, prov_bills, site_vals, up_meta)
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
	var totals_map: Dictionary = base.totals
	var bills_map: Dictionary = {}
	for pid in totals_map:
		var rows: Array = payer_bill_rows(gd, db, str(pid))
		if not rows.is_empty():
			bills_map[pid] = rows
	return {"bills": bills_map, "totals": totals_map, "provs": base.provs, "site_vals": base.site_vals}


static func cfg(gd: GameData) -> Dictionary:
	return gd.file(FILE)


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
	if str(kd.get("kind", "")) == "permanent":
		return maxi(1, int(kd.get("seasons", 1)) * level)
	return 1 + level / 3


## The linh thach a level costs: cost_lt x growth^(L-1), x track_surcharge per level above [param free_level] (>= 0).
static func cost(gd: GameData, k: String, level: int, free_level: int = -1) -> int:
	var kd: Dictionary = kind(gd, k)
	var sur: float = pow(float(MapWorks.cfg(gd).get("track_surcharge", 2.0)), float(maxi(0, level - free_level))) if free_level >= 0 else 1.0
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


## Who pays and orders province [param v]'s buildings (rule 9): a sect seated at its seat place (the local lord; a
## great seat there makes the great sect the payer, rule 2a, 2026-11-25/26), else the holder of its region; "" when
## nobody holds it.
static func payer(db: WorldDB, v: Dictionary) -> String:
	var seat: Dictionary = db.get_record("places", str(v.get("seat_place", "")))
	if not seat.is_empty() and str(seat.get("kind", "")) in ["minor_seat", "great_seat"] and str(seat.get("sect_id", "")) != "":
		var s: Dictionary = db.get_record("sects", str(seat.sect_id))
		if not s.is_empty() and str(s.get("status", "")) == "active":
			return str(s.id)
	return str(db.get_record("regions", str(v.get("region_id", ""))).get("holder", ""))


## A new building record of kind [param k] (active at [param level], or building toward it when [param build]).
static func make(v: Dictionary, k: String, level: int, build: bool = false, seasons: int = 1, element: String = "") -> Dictionary:
	var n: int = int(v.get("next_building", 1))
	v["next_building"] = n + 1
	return {"id": "%s_b%d" % [str(v.id), n], "kind": k, "level": 0 if build else level, "target": level,
		"state": "building" if build else "active", "left": seasons if build else 0, "unpaid": 0, "element": element}


## Rule 10 at world generation: each settlement province's buildings by seat kind, its main good's production building,
## a landing for a town, market or city on a coast or a river, and a wilderness province's mine works when it has a mine;
## then the lore (user request 2026-11-24): each building's level follows its payer sect's authored level in the kind's
## track (start_level), each sect's seat province gains the halls of its specialty and craft (lore_specialty,
## lore_craft), and sect_extra adds authored extras. All active. Off when start_enabled is false.
static func place_start(gd: GameData, db: WorldDB) -> void:
	var c: Dictionary = cfg(gd)
	if not bool(c.get("start_enabled", true)):
		return
	var lore := {}   # sect key -> its world_history record (specialty, craft)
	for h in gd.file("world_history").get("sects", []):
		lore[str(h.get("key", ""))] = h
	# province id -> the ids of the sects seated in it (rule 2a: a great seat and a minor seat may share one province)
	var seat_of := {}
	for s in db.all("sects"):
		var sp: Dictionary = db.get_record("places", str(s.get("hq_place_id", "")))
		if not sp.is_empty():
			var pv: String = str(sp.get("province_id", ""))
			if not seat_of.has(pv):
				seat_of[pv] = []
			seat_of[pv].append(str(s.id))
	for v in db.all(Provinces.TABLE):
		var list: Array = []
		var water: bool = bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) >= int(c.get("landing_river_tiles", 6))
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


## A starting building's level (user request 2026-11-24): max(1, round(the payer sect's authored level in the kind's
## track x per_track_level)), x away_factor outside its seat province; 1 on unheld land.
static func start_level(gd: GameData, sect: Dictionary, k: String, at_seat: bool) -> int:
	var sl: Dictionary = cfg(gd).get("start_level", {})
	if sect.is_empty() or Array(sl.get("flat_groups", [])).has(str(kind(gd, k).get("group", ""))):
		return 1   # unheld land, and production (flat_groups: the economy's calibrated start)
	var t: float = float(sect.get("levels", {}).get(str(kind(gd, k).get("track", "holdings")), 0))
	var lv: float = t * float(sl.get("per_track_level", 0.34)) * (1.0 if at_seat else float(sl.get("away_factor", 0.5)))
	return maxi(1, int(round(lv)))


## Rule 13 step 1 and the projection: build seasons count down (a finished level turns active), unpaid upkept
## buildings show as unpaid and turn ruined after ruin_seasons, then every live building's effective level is written to
## the places it acts on.
static func season(gd: GameData, db: WorldDB, v: Dictionary) -> void:
	var bs: Array = v.get("buildings", [])
	var db_id: int = db.get_instance_id()
	var cache: Variant = _proj_sig.get(db_id)
	if cache == null:
		cache = {}
		_proj_sig[db_id] = cache
	var vid: String = str(v.id)
	var cached_sig: Variant = (cache as Dictionary).get(vid)
	if cached_sig != null:
		var any_active_work: bool = false
		for b in bs:
			var st0: String = str(b.state)
			if st0 == "building" or st0 == "unpaid" or int(b.get("unpaid", 0)) > 0:
				any_active_work = true
				break
		if not any_active_work:
			return
	var c: Dictionary = cfg(gd)
	var kinds: Dictionary = c.get("kinds", {})
	var km: Dictionary = _kind_meta(gd)
	var upkept_map: Dictionary = km.upkept_map
	var hall_kinds: Dictionary = km.hall_kinds
	var ruin: int = int(c.get("ruin_seasons", 4))
	var state_changed: bool = false
	var hall_changed: bool = false
	for b in bs:
		var st: String = str(b.state)
		var bk: String = str(b.kind)
		if st == "building":
			var left_n: int = int(b.get("left", 1)) - 1
			b["left"] = left_n
			if left_n <= 0:
				b["level"] = int(b.target)
				b["state"] = "active"
				b["unpaid"] = 0
				state_changed = true
				if hall_kinds.has(bk):
					hall_changed = true
		elif st == "active" or st == "unpaid":
			var unp: int = int(b.get("unpaid", 0))
			var new_st: String = st
			if unp >= ruin and upkept_map.has(bk):
				new_st = "ruined"
			elif unp > 0:
				new_st = "unpaid"
			else:
				new_st = "active"
			if new_st != st:
				b["state"] = new_st
				state_changed = true
				if hall_kinds.has(bk):
					hall_changed = true
	if state_changed:
		on_province_buildings_changed(gd, db, v, hall_changed)
	elif cached_sig != null:
		return
	var sig: String = _live_proj_sig(gd, v)
	if cached_sig is String and (cached_sig as String) == sig:
		return
	grow_sites(gd, db, v)
	project(gd, db, v)
	(cache as Dictionary)[vid] = sig


static func _live_proj_sig(gd: GameData, v: Dictionary) -> String:
	var c: Dictionary = cfg(gd)
	var kinds: Dictionary = c.get("kinds", {})
	var upkept_map: Dictionary = _kind_meta(gd).upkept_map
	var sig_parts := PackedStringArray()
	for b in v.get("buildings", []):
		var st2: String = str(b.state)
		var bk2: String = str(b.kind)
		var kd2: Dictionary = kinds.get(bk2, {})
		if bool(kd2.get("live", false)):
			var eff: int = 0
			if st2 != "ruined" and st2 != "cancelled" and not (st2 == "unpaid" and upkept_map.has(bk2)):
				eff = int(b.get("level", 0))
			if eff > 0:
				sig_parts.append("%s:%d:%s" % [bk2, eff, str(b.get("element", ""))])
	return "|".join(sig_parts)


## Stage 3, site growth (Provinces rule 8's bullet, user decisions 2026-11-24; D5a): a site that started at grade minor
## (an authored new site) stands one grade step higher for each level of its province's matching production building
## above level 1 (minor, small, medium, large), never above the grade its land density gives it (grade_by_density); the
## grade follows the building down as well as up, and the reserve keeps its fraction of the new reserve_max.
static func grow_sites(gd: GameData, db: WorldDB, v: Dictionary) -> void:
	var mp: Dictionary = gd.file(MapProduction.DATA_FILE)
	var order: Array = ["minor", "small", "medium", "large"]
	var levels := {}   # place id -> the matching buildings' effective levels, summed
	for b in v.get("buildings", []):
		var kd: Dictionary = kind(gd, str(b.kind))
		if not bool(kd.get("live", false)) or str(kd.get("acts", "")) != "sites":
			continue
		for p in acting_places(gd, db, v, str(b.kind)):
			levels[str(p.id)] = int(levels.get(str(p.id), 0)) + effective(gd, b)
	for pid in v.places:
		var p: Dictionary = db.get_record("places", str(pid))
		if not p.has("site") or str(p.get("site_grade", "")) != "minor" or Array(cfg(gd).get("growth_skip_kinds", [])).has(str(p.site.get("kind", ""))):
			continue   # stone sites keep their grade (user decision 2026-11-24: growth doubled minting)
		var land: float = float(p.get("qi", {}).get("land_density", p.get("density", 1.0)))
		var cap: String = "small"
		for g in mp.grade_by_density:
			if land >= float(g[0]):
				cap = str(g[1])
				break
		var per: int = maxi(1, int(cfg(gd).get("growth_step_levels", {}).get(str(p.site.get("kind", "")), 1)))   # Stage 9
		var want: int = mini(maxi(0, int(levels.get(str(p.id), 0)) - 1) / per, order.find(cap))
		var grade: String = str(order[want])
		if grade == str(p.site.get("grade", "")):
			continue
		var frac: float = float(p.site.reserve) / maxf(float(p.site.reserve_max), 1e-9)
		var base: float = float(mp.site_grade_value[grade]) * float(mp.kind_value_mult[str(p.site.kind)]) / maxf(1.0, float(mp.unit_value.get(str(p.site.resource), 1)))
		p.site["grade"] = grade
		p.site["base_output"] = snappedf(base, 0.01)
		p.site["reserve_max"] = snappedf(float(mp.reserve_seasons) * base, 0.01)
		p.site["reserve"] = snappedf(frac * float(p.site.reserve_max), 0.01)
		invalidate_sites(db)


## Writes [param v]'s live buildings as works (by "province") at the places they act on, replacing what the province
## wrote before, and refreshes those sites' works_prod (Formula H's G_f). A qi channel is keyed by its element.
static func project(gd: GameData, db: WorldDB, v: Dictionary) -> void:
	var touched := {}
	for pid in v.places:
		var p: Dictionary = db.get_record("places", str(pid))
		if p.has("qi") and p.qi.has("layer2"):
			for key in p.qi.layer2.keys():
				if str(p.qi.layer2[key].get("by", "")) == BY:
					p.qi.layer2.erase(key)
					touched[str(p.id)] = p
	for b in v.get("buildings", []):
		var kd: Dictionary = kind(gd, str(b.kind))
		if not bool(kd.get("live", false)) or str(kd.get("work", "")) == "":
			continue
		var lv: int = effective(gd, b)
		if lv <= 0:
			continue
		var key: String = str(kd.work) + ((":" + str(b.element)) if bool(kd.get("element", false)) else "")
		for p in acting_places(gd, db, v, str(b.kind)):
			if not p.qi.has("layer2"):
				p.qi["layer2"] = {}
			var e: Dictionary = p.qi.layer2.get(key, {"level": 0, "unpaid": 0, "element": str(b.element), "by": BY})
			if str(e.get("by", "")) != BY:
				continue   # the place's own work of the same kind (a player's abode) is left as it is
			e["level"] = int(e.level) + lv
			p.qi.layer2[key] = e
			touched[str(p.id)] = p
	for pid in touched:
		var p: Dictionary = touched[pid]
		if p.has("site"):
			p.site["works_prod"] = MapWorks.production_gain(gd, p.qi)
		TalentPlace.invalidate_place_q(db, str(pid))
	on_province_buildings_changed(gd, db, v, false)
	var db_id: int = db.get_instance_id()
	var cache: Variant = _proj_sig.get(db_id)
	if cache == null:
		cache = {}
		_proj_sig[db_id] = cache
	(cache as Dictionary)[str(v.id)] = _live_proj_sig(gd, v)


## Stage 4: each season's hall totals, read by the hooks without a search: sect["halls"] {kind: effective levels at its
## own seat province} and region["halls"] {kind: effective levels over the region's provinces} for every kind with a
## hook (value_per_member). Called once a season after every province's step.
static func tally_halls(gd: GameData, db: WorldDB, skip_if_clean: bool = false) -> void:
	var db_id: int = db.get_instance_id()
	if skip_if_clean and _halls_clean.has(db_id):
		return
	var hall_kinds: Dictionary = _kind_meta(gd).hall_kinds
	var seat_of := {}   # place id -> sect record (the sect seated there)
	for s in db.all("sects"):
		s["halls"] = {}
		if str(s.get("status", "")) == "active":
			var hq: String = str(s.get("hq_place_id", ""))
			if hq != "":
				seat_of[hq] = s
	var reg_halls := {}
	for r in db.all("regions"):
		var rh := {}
		r["halls"] = rh
		reg_halls[str(r.id)] = rh
	if hall_kinds.is_empty():
		_halls_clean[db_id] = true
		return
	var hp_v: Variant = _hall_provs_cache.get(db_id) if skip_if_clean else null
	var hall_provs: Array
	if hp_v is Array:
		hall_provs = hp_v as Array
	else:
		hall_provs = []
		for v in db.all(Provinces.TABLE):
			var bs: Array = v.get("buildings", [])
			for b in bs:
				if hall_kinds.has(str(b.kind)):
					hall_provs.append(v)
					break
		_hall_provs_cache[db_id] = hall_provs
	for v in hall_provs:
		var bs: Array = v.get("buildings", [])
		var here_sect: Variant = null
		for pid in v.places:
			var sc: Variant = seat_of.get(str(pid))
			if sc != null:
				here_sect = sc
		var rh: Variant = reg_halls.get(str(v.get("region_id", "")))
		for b in bs:
			var bk: String = str(b.kind)
			var is_upkept: Variant = hall_kinds.get(bk)
			if is_upkept == null:
				continue
			var st: String = str(b.get("state", "active"))
			if st == "ruined" or st == "cancelled" or (st == "unpaid" and bool(is_upkept)):
				continue
			var lv: int = int(b.get("level", 0))
			if lv <= 0:
				continue
			if here_sect != null:
				var sh: Dictionary = (here_sect as Dictionary).halls
				sh[bk] = int(sh.get(bk, 0)) + lv
			if rh != null:
				(rh as Dictionary)[bk] = int((rh as Dictionary).get(bk, 0)) + lv
	_halls_clean[db_id] = true


## Hall levels of [param kind] at sect [param sect_id]'s seat this season (0 with no sect or none built).
static func sect_hall(db: WorldDB, sect_id: String, k: String) -> int:
	if sect_id == "" or not db.has_record("sects", sect_id):
		return 0
	return int(db.get_record("sects", sect_id).get("halls", {}).get(k, 0))


## A building's upkeep this season: upkeep x level, or upkeep_site_frac x the acting sites' base value x level (with
## upkeep as the floor for a province with no such site). 0 for a building not live, being first built or ruined.
static func upkeep_of(gd: GameData, db: WorldDB, v: Dictionary, b: Dictionary) -> float:
	var kd: Dictionary = kind(gd, str(b.kind))
	if not bool(kd.get("live", false)) or str(kd.get("kind", "")) != "upkept" or str(b.state) in ["ruined", "cancelled"] or int(b.get("level", 0)) <= 0:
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
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			active_sects[str(s.id)] = true
	var reg_holder := {}
	for r in db.all("regions"):
		reg_holder[str(r.id)] = str(r.get("holder", ""))
	var out: Dictionary = {}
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


static func bills_by_payer(gd: GameData, db: WorldDB, out_provs_by_payer: Variant = null) -> Dictionary:
	var entry: Dictionary = cached_world_bills(gd, db)
	if out_provs_by_payer is Dictionary:
		var dest: Dictionary = out_provs_by_payer as Dictionary
		var src_p: Dictionary = entry.provs
		for k in src_p:
			dest[k] = src_p[k]
	return entry.bills as Dictionary


## Returns cached `{sect_id: [due_total: float, any_unpaid: bool]}` aligned with `bills_by_payer`.
static func bills_totals_by_payer(gd: GameData, db: WorldDB) -> Dictionary:
	return cached_world_bills(gd, db).totals as Dictionary


static func _build_bills_for_payer(plist: Array, site_vals: Dictionary, up_meta: Dictionary) -> Array:
	var rows: Array = []
	for v in plist:
		var bs: Array = v.get("buildings", [])
		if bs.is_empty():
			continue
		var sv_e: Array = site_vals.get(str(v.id), [0.0, {}])
		var site_val_all: float = float(sv_e[0])
		var site_val_by_pkind: Dictionary = sv_e[1] as Dictionary
		for b in bs:
			var bk: String = str(b.kind)
			var meta_v: Variant = up_meta.get(bk)
			if meta_v == null:
				continue
			var st: String = str(b.state)
			if st == "ruined" or st == "cancelled":
				continue
			var lv_i: int = int(b.get("level", 0))
			if lv_i <= 0:
				continue
			var meta: Array = meta_v as Array
			var lv: float = float(lv_i)
			var u: float = 0.0
			if bool(meta[1]):
				var val: float = 0.0
				var acts: String = meta[4]
				if acts == "all_sites":
					val = site_val_all
				elif acts == "sites":
					for sk in meta[5]:
						val += float(site_val_by_pkind.get(str(sk), 0.0))
				u = float(meta[2]) * val * lv if val > 0.0 else float(meta[3]) * lv
			else:
				u = float(meta[3]) * lv
			if u > 0.0:
				rows.append([v, b, u, int(meta[0])])
	if rows.size() > 1:
		rows.sort_custom(func(a: Array, b: Array) -> bool:
			var ga: int = int(a[3])
			var gb: int = int(b[3])
			return ga < gb or (ga == gb and str(a[1].id) < str(b[1].id)))
	return rows


static func _build_bills_by_payer(gd: GameData, _db: WorldDB, provs_by_payer_map: Dictionary, site_vals: Dictionary) -> Dictionary:
	var up_meta: Dictionary = _kind_meta(gd).up_meta
	var out: Dictionary = {}
	for pid in provs_by_payer_map:
		var rows: Array = _build_bills_for_payer(provs_by_payer_map[pid] as Array, site_vals, up_meta)
		if not rows.is_empty():
			out[pid] = rows
	return out


## The buildings [param sect] pays for: [[province, building, upkeep]], in D3's order (production first, then
## logistics, society, cultivation; building id within a group).
static func bills(gd: GameData, db: WorldDB, sect: Dictionary) -> Array:
	var out: Array = []
	for v in db.all(Provinces.TABLE):
		if payer(db, v) != str(sect.id):
			continue
		for b in v.get("buildings", []):
			var u: float = upkeep_of(gd, db, v, b)
			if u > 0.0:
				out.append([v, b, u])
	out.sort_custom(func(a, b):
		var ga: int = PRIORITY.find(str(kind(gd, str(a[1].kind)).get("group", "")))
		var gb: int = PRIORITY.find(str(kind(gd, str(b[1].kind)).get("group", "")))
		return ga < gb or (ga == gb and str(a[1].id) < str(b[1].id)))
	return out


## Marks [param sect]'s bills paid in D3's order for [param frac] (0-1, the share of the cash bill it could pay; the
## in-kind share falls short with it) of the total; the rest count an unpaid season.
static func settle(gd: GameData, db: WorldDB, sect: Dictionary, frac: float) -> void:
	settle_rows(bills(gd, db, sect), frac)


## Settles precomputed D3-ordered bill [param rows] for [param frac] (0-1).
static func settle_rows(rows: Array, frac: float, db: WorldDB = null, gd: GameData = null, payer_id: String = "") -> void:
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
			if prev == 0:
				toggled_provs[str(row[0].id)] = row[0]
			left = 0.0
	if db != null:
		var db_id: int = db.get_instance_id()
		if payer_id != "":
			var tm_v: Variant = _bills_totals_cache.get(db_id)
			if tm_v is Dictionary and (tm_v as Dictionary).has(payer_id):
				((tm_v as Dictionary)[payer_id] as Array)[1] = any_unpaid_after
		if not toggled_provs.is_empty():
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
				_bump_vid_bstats(db_id, str(t_vid))
			if payer_id != "":
				_bump_payer_bstats(db_id, payer_id)
			else:
				_payer_bstats_ver.erase(db_id)
