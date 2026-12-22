class_name SectWorks
extends RefCounted

## Sects develop their land (design/gdd/provinces.md rule 9; Sects rule 8 and F2's free_level, user decision 2026-11-24:
## prices, not caps; provinces-runtime Stage 2): a sect orders province buildings in the provinces it pays for, with no
## highest level, each level above its track's free level ⌈T / 2⌉ at track_surcharge more, saving over a few seasons:
## production buildings by the output they add, and gathering arrays and spirit groves at its own seat by its members. The works are paid from the investment the treasury rule sends to Holdings
## (Regional Economy Formula H), so they add no spender of their own: the cash share burns as works and the goods share
## is met in kind. Each season the upkept works cost their upkeep (cash burned, goods in kind; the goods count as
## works_due demand in the markets), and a work unpaid for fade_seasons loses a level. Values are map_works.json's
## (the works and their prices) and its [code]sects[/code] block.
##
## Usage:
## [codeblock]
## var spent := SectWorks.build_best(gd, db, sect, budget)   # from the Holdings investment, before its level rises
## SectWorks.upkeep(gd, db, money)                           # each season, with the sects' upkeep
## [/codeblock]

static var _live_kinds_cache: Dictionary = {}
static var _payer_prod_cache: Dictionary = {}
static var _prod_cands_cache: Dictionary = {}
static var _prov_prod_cache: Dictionary = {}
static var _under_payer_cache: Dictionary = {}


static func _cfg(gd: GameData) -> Dictionary:
	return MapWorks.cfg(gd).get("sects", {})


## Sects F2: the highest layer-2 work level the sect builds at Travel & Map's price (Holdings).
static func work_max(gd: GameData, db: WorldDB, sect: Dictionary) -> int:
	return _free(gd, db, sect, "holdings")


## Sects F2 (user decision 2026-11-24: prices, not caps): the free level of [param id]'s track, ⌈T / 2⌉ (a province
## building kind, or a Travel & Map work id); each level above costs track_surcharge more again.
static func free_level(gd: GameData, db: WorldDB, sect: Dictionary, id: String) -> int:
	if sect.is_empty():
		return -1
	return _free(
		gd, db, sect, str(ProvinceBuildings.kind(gd, id).get("track", MapWorks.work(gd, id).get("track", "holdings")))
	)


static func _free(gd: GameData, db: WorldDB, sect: Dictionary, track: String) -> int:
	var t: float = (
		SectEconomy.effective_level(gd, db, sect, track)
		if str(sect.get("kind", "")) == "great"
		else float(sect.get("levels", {}).get(track, 0))
	)
	return int(ceil(t / 2.0 - 1e-9))


static func _under_by_payer(db: WorldDB, under_map: Dictionary, vid_to_payer: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _under_payer_cache.get(db_id)
	if hit is Array and is_same((hit as Array)[0], under_map):
		return (hit as Array)[1]
	var by_p := {}
	for u_vid in under_map:
		var psid: String = str(vid_to_payer.get(u_vid, ""))
		if psid == "":
			continue
		var lst: Variant = by_p.get(psid)
		if lst == null:
			by_p[psid] = [under_map[u_vid]]
		else:
			(lst as Array).append(under_map[u_vid])
	_under_payer_cache[db_id] = [under_map, by_p]
	return by_p


## Evicts cached payer and province production caches for [param db].
static func invalidate_cache(db: WorldDB) -> void:
	var db_id: int = db.get_instance_id()
	_payer_prod_cache.erase(db_id)
	_prod_cands_cache.erase(db_id)
	_prov_prod_cache.erase(db_id)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_payer_prod_cache.erase(db_id)
	_prod_cands_cache.erase(db_id)
	_prov_prod_cache.erase(db_id)
	_under_payer_cache.erase(db_id)


## Evicts cached production candidate lists for [param db].
static func invalidate_prod_cands(db: WorldDB) -> void:
	var db_id: int = db.get_instance_id()
	_prod_cands_cache.erase(db_id)
	_prov_prod_cache.erase(db_id)


static func _cand_before(a: Dictionary, b: Dictionary) -> bool:
	var sa: float = float(a.score)
	var sb: float = float(b.score)
	if sa != sb:
		return sa > sb
	var pa: String = str(a.province)
	var pb: String = str(b.province)
	return pa < pb if pa != pb else str(a.kind) < str(b.kind)


static func _group_buildings(v: Dictionary, empty_dict: Dictionary) -> Array:
	var bs_v: Variant = v.get("buildings")
	if not (bs_v is Array) or (bs_v as Array).is_empty():
		return [0, empty_dict]
	var standing: int = 0
	var by_kind := {}
	for b in bs_v as Array:
		var bd: Dictionary = b as Dictionary
		if str(bd.get("state", "")) == "cancelled":
			continue
		standing += 1
		var bk: String = str(bd.kind)
		var blist: Variant = by_kind.get(bk)
		if blist == null:
			by_kind[bk] = [bd]
		else:
			(blist as Array).append(bd)
	return [standing, by_kind]


static func _eval_infra_cands(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	free_by_track: Dictionary,
	v: Dictionary,
	vid: String,
	standing: int,
	v_slots: int,
	v_water: bool,
	by_kind: Dictionary,
	infra_kinds: Array,
	acc_share: float,
	repair_frac: float,
	track_surcharge: float,
	out: Array,
	filter_cost: bool,
	max_cost: float,
	best_box: Array
) -> void:
	var v_pv_sum: float = float(v.get("production_total", -1.0))
	if v_pv_sum < 0.0:
		v_pv_sum = 0.0
		var pv_v: Variant = v.get("production_value")
		if pv_v is Dictionary:
			for g in pv_v as Dictionary:
				v_pv_sum += float((pv_v as Dictionary)[g])
	if v_pv_sum <= 0.0:
		return
	var inv_usage: float = 1.0 / maxf(float(v.get("usage", 0.0)), 1e-9)
	var gap_acc: float = 1.0 - float(v.get("access", 1.0))
	for ie in infra_kinds:
		var val: float = v_pv_sum * minf(gap_acc, float(ie[1]) * inv_usage) * acc_share
		if val > 0.0:
			_eval_candidate(
				gd,
				db,
				sect,
				free_by_track,
				vid,
				standing,
				v_slots,
				v_water,
				by_kind,
				ie[0],
				val,
				ie[2],
				float(ie[3]),
				float(ie[4]),
				bool(ie[5]),
				repair_frac,
				track_surcharge,
				out,
				filter_cost,
				max_cost,
				best_box
			)


static func _build_prov_prod_cands(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	free_by_track: Dictionary,
	entry: Array,
	empty_dict: Dictionary,
	repair_frac: float,
	track_surcharge: float,
	best_box: Array
) -> Array:
	var v: Dictionary = entry[0]
	var grp: Array = _group_buildings(v, empty_dict)
	var standing: int = int(grp[0])
	var by_kind: Dictionary = grp[1]
	var v_slots: int = int(v.get("slots", 0))
	var vc_new: Array = []
	if standing < v_slots or not by_kind.is_empty():
		var v_water: bool = bool(entry[2])
		for pp in entry[3] as Array:
			var pe: Array = pp[0]
			_eval_candidate(
				gd,
				db,
				sect,
				free_by_track,
				entry[1],
				standing,
				v_slots,
				v_water,
				by_kind,
				pe[0],
				float(pp[1]),
				pe[4],
				float(pe[5]),
				float(pe[6]),
				bool(pe[7]),
				repair_frac,
				track_surcharge,
				vc_new,
				false,
				INF,
				best_box
			)
	return vc_new


static func _get_payer_prod_cache(gd: GameData, db: WorldDB, pk: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _payer_prod_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var prod_kinds: Array = pk.prod
	var cached_svs: Dictionary = ProvinceBuildings.cached_site_vals(gd, db)
	var provs_by_payer: Dictionary = ProvinceBuildings.cached_provs_by_payer(db)
	var by_payer := {}
	var vid_to_payer := {}
	for sid_k in provs_by_payer:
		var sid_s: String = str(sid_k)
		var entries: Array = []
		for v in provs_by_payer[sid_k]:
			var vid: String = str(v.id)
			vid_to_payer[vid] = sid_s
			var sv_entry: Variant = cached_svs.get(vid)
			if not (sv_entry is Array) or float((sv_entry as Array)[0]) <= 0.0:
				continue
			var site_val_all: float = float((sv_entry as Array)[0])
			var site_val_by_pkind: Dictionary = (sv_entry as Array)[1]
			var prod_pairs: Array = []
			for pe in prod_kinds:
				var sv_sum: float = site_val_all
				if not bool(pe[1]):
					sv_sum = 0.0
					for sk in pe[2] as Array:
						sv_sum += float(site_val_by_pkind.get(str(sk), 0.0))
				var val: float = sv_sum * float(pe[3])
				if val > 0.0:
					prod_pairs.append([pe, val])
			if not prod_pairs.is_empty():
				entries.append([v, vid, bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) > 0, prod_pairs])
		by_payer[sid_s] = entries
	var out := {"by_payer": by_payer, "vid_to_payer": vid_to_payer}
	_payer_prod_cache[db_id] = out
	return out


static func _parsed_kinds(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var hit: Variant = _live_kinds_cache.get(gid)
	if hit is Dictionary:
		return hit as Dictionary
	var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
	var sw_cfg: Dictionary = _cfg(gd)
	var mw_cfg: Dictionary = MapWorks.cfg(gd)
	var mw_works: Dictionary = mw_cfg.get("works", {})
	var prod: Array = []
	var seat: Array = []
	var infra: Array = []
	var dens_vpm: float = float(sw_cfg.get("density_value_per_member", 2.0))
	for k in pb_cfg.get("kinds", {}):
		var ks: String = str(k)
		var kd: Dictionary = pb_cfg.kinds[k]
		if not bool(kd.get("live", false)) or bool(kd.get("element", false)):
			continue
		var w_id: String = str(kd.get("work", ""))
		var w: Dictionary = mw_works.get(w_id, {}) if w_id != "" else {}
		var w_stat: String = str(w.get("stat", ""))
		var track: String = str(kd.get("track", w.get("track", "holdings")))
		var base_cost: float = float(kd.get("cost_lt", 0))
		var growth: float = float(kd.get("growth", 2.0))
		var needs_water: bool = str(kd.get("needs", "")) == "water"
		if w_stat == "production":
			var acts: String = str(kd.get("acts", "province"))
			if acts == "all_sites" or acts == "sites":
				prod.append(
					[
						ks,
						acts == "all_sites",
						Array(kd.get("sites", [])),
						float(w.per_level),
						track,
						base_cost,
						growth,
						needs_water
					]
				)
		elif w_stat == "density":
			seat.append([ks, true, float(w.per_level) * dens_vpm, track, base_cost, growth, needs_water])
		elif kd.has("infra"):
			infra.append([ks, float(kd.infra), track, base_cost, growth, needs_water])
		elif kd.has("value_per_member"):
			seat.append([ks, false, float(kd.value_per_member), track, base_cost, growth, needs_water])
	var out := {
		"prod": prod,
		"seat": seat,
		"infra": infra,
		"repair_frac": float(pb_cfg.get("repair_frac", 0.5)),
		"track_surcharge": float(mw_cfg.get("track_surcharge", 2.0)),
		"acc_share": float(sw_cfg.get("access_value_share", 0.3)),
	}
	_live_kinds_cache[gid] = out
	return out


## The candidate building levels for [param sect] (Provinces rule 9): in the provinces it pays for, each live kind's next
## level (its lowest standing instance, or a new one in a free slot), at its track's price, with no highest level:
## [{province, building (id or ""), kind, level, cost, value, score}], best value per linh thach first.
static func candidates(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	members_opt: int = -1,
	payer_provs: Variant = null,
	max_cost: float = INF,
	out_best: Variant = null,
	max_pick: int = -1,
	free_by_track_opt: Variant = null
) -> Array:
	var sid: String = str(sect.id)
	var seat: String = str(sect.get("hq_place_id", ""))
	var seat_vid: String = str(db.peek_record("places", seat).get("province_id", "")) if seat != "" else ""
	var members: int = members_opt
	if members < 0:
		members = 0
		for p in db.living_raw():
			if bool(p.get("alive", false)) and str(p.get("sect_id", "")) == sid:
				members += 1
	var pk: Dictionary = _parsed_kinds(gd)
	var prod_kinds: Array = pk.prod
	var seat_kinds: Array = pk.seat
	var infra_kinds: Array = pk.infra
	var repair_frac: float = float(pk.repair_frac)
	var track_surcharge: float = float(pk.track_surcharge)
	var acc_share: float = float(pk.acc_share)
	var free_by_track: Dictionary = (
		free_by_track_opt as Dictionary
		if (free_by_track_opt is Dictionary and not (free_by_track_opt as Dictionary).is_empty())
		else SectEconomy.free_levels_all(gd, db, sect)
	)
	var empty_dict := {}
	var best_box: Array = [-1.0, "", "", null]
	var filter_cost: bool = max_cost < INF
	var under_map_v: Variant = Provinces.under_access_map(db) if payer_provs is Array else null
	if payer_provs is Array and under_map_v is Dictionary:
		var under_map: Dictionary = under_map_v as Dictionary
		var pcache: Dictionary = _get_payer_prod_cache(gd, db, pk)
		var prod_entries: Array = (pcache.by_payer as Dictionary).get(sid, [])
		var vid_to_payer: Dictionary = pcache.vid_to_payer
		var db_id: int = db.get_instance_id()
		var p_bver: int = ProvinceBuildings.payer_bstats_version(db, sid)
		var fsig: int = (
			(
				(
					(int(free_by_track["holdings"]) * 64 + int(free_by_track["institutions"])) * 64
					+ int(free_by_track["military"])
				)
				* 64
			)
			+ int(free_by_track["trade"])
		)
		var pc_map: Dictionary = _prod_cands_cache.get(db_id, {})
		if not _prod_cands_cache.has(db_id):
			_prod_cands_cache[db_id] = pc_map
		var hit_pc: Variant = pc_map.get(sid)
		var prod_cands: Array
		if hit_pc is Array and int((hit_pc as Array)[0]) == p_bver and int((hit_pc as Array)[1]) == fsig:
			prod_cands = (hit_pc as Array)[2]
		else:
			var vid_ver_map: Dictionary = ProvinceBuildings.vid_bstats_version_map(db)
			var vpc: Dictionary = _prov_prod_cache.get(db_id, {})
			if not _prov_prod_cache.has(db_id):
				_prov_prod_cache[db_id] = vpc
			if hit_pc is Array and int((hit_pc as Array)[1]) == fsig:
				var changed_vids := {}
				var added_cands: Array = []
				for entry in prod_entries:
					var vid: String = entry[1]
					var v_ver: int = int(vid_ver_map.get(vid, 0))
					var v_hit: Variant = vpc.get(vid)
					if v_hit is Array and int((v_hit as Array)[0]) == v_ver and int((v_hit as Array)[1]) == fsig:
						continue
					changed_vids[vid] = true
					var vc_new: Array = _build_prov_prod_cands(
						gd, db, sect, free_by_track, entry, empty_dict, repair_frac, track_surcharge, best_box
					)
					vpc[vid] = [v_ver, fsig, vc_new]
					if not vc_new.is_empty():
						added_cands.append_array(vc_new)
				var old_pc: Array = (hit_pc as Array)[2]
				if changed_vids.is_empty():
					prod_cands = old_pc
				else:
					var kept: Array = []
					for oc in old_pc:
						if not changed_vids.has((oc as Dictionary).province):
							kept.append(oc)
					if added_cands.size() > 1:
						added_cands.sort_custom(_cand_before)
					prod_cands = _merge_sorted_cands(kept, added_cands)
			else:
				prod_cands = []
				for entry in prod_entries:
					var vid: String = entry[1]
					var v_ver: int = int(vid_ver_map.get(vid, 0))
					var v_hit: Variant = vpc.get(vid)
					var vc_arr: Array
					if v_hit is Array and int((v_hit as Array)[0]) == v_ver and int((v_hit as Array)[1]) == fsig:
						vc_arr = (v_hit as Array)[2]
					else:
						vc_arr = _build_prov_prod_cands(
							gd, db, sect, free_by_track, entry, empty_dict, repair_frac, track_surcharge, best_box
						)
						vpc[vid] = [v_ver, fsig, vc_arr]
					if not vc_arr.is_empty():
						prod_cands.append_array(vc_arr)
				if prod_cands.size() > 1:
					prod_cands.sort_custom(_cand_before)
			pc_map[sid] = [p_bver, fsig, prod_cands]
		if not prod_cands.is_empty():
			var top_p: Dictionary = prod_cands[0]
			best_box[0] = float(top_p.score)
			best_box[1] = str(top_p.province)
			best_box[2] = str(top_p.kind)
			best_box[3] = top_p
		var extra_cands: Array = []
		var seat_checked_infra: bool = false
		if seat_vid != "" and str(vid_to_payer.get(seat_vid, "")) == sid:
			var sv_r: Dictionary = db.peek_record(Provinces.TABLE, seat_vid)
			if not sv_r.is_empty():
				var need_infra_s: bool = under_map.has(seat_vid)
				seat_checked_infra = need_infra_s
				var grp_s: Array = _group_buildings(sv_r, empty_dict)
				var standing_s: int = int(grp_s[0])
				var by_kind_s: Dictionary = grp_s[1]
				var v_slots_s: int = int(sv_r.get("slots", 0))
				if standing_s < v_slots_s or not by_kind_s.is_empty():
					var v_water_s: bool = bool(sv_r.get("coast", false)) or int(sv_r.get("river_tiles", 0)) > 0
					if members > 0:
						for se in seat_kinds:
							var val: float = float(se[2]) * float(members)
							if val > 0.0:
								_eval_candidate(
									gd,
									db,
									sect,
									free_by_track,
									seat_vid,
									standing_s,
									v_slots_s,
									v_water_s,
									by_kind_s,
									se[0],
									val,
									se[3],
									float(se[4]),
									float(se[5]),
									bool(se[6]),
									repair_frac,
									track_surcharge,
									extra_cands,
									filter_cost,
									max_cost,
									best_box
								)
					if need_infra_s:
						_eval_infra_cands(
							gd,
							db,
							sect,
							free_by_track,
							sv_r,
							seat_vid,
							standing_s,
							v_slots_s,
							v_water_s,
							by_kind_s,
							infra_kinds,
							acc_share,
							repair_frac,
							track_surcharge,
							extra_cands,
							filter_cost,
							max_cost,
							best_box
						)
		for uv_v in _under_by_payer(db, under_map, vid_to_payer).get(sid, []):
			var uv: Dictionary = uv_v as Dictionary
			var u_vid: String = str(uv.id)
			if seat_checked_infra and u_vid == seat_vid:
				continue
			var grp_u: Array = _group_buildings(uv, empty_dict)
			var standing_u: int = int(grp_u[0])
			var by_kind_u: Dictionary = grp_u[1]
			var v_slots_u: int = int(uv.get("slots", 0))
			if standing_u < v_slots_u or not by_kind_u.is_empty():
				var v_water_u: bool = bool(uv.get("coast", false)) or int(uv.get("river_tiles", 0)) > 0
				_eval_infra_cands(
					gd,
					db,
					sect,
					free_by_track,
					uv,
					u_vid,
					standing_u,
					v_slots_u,
					v_water_u,
					by_kind_u,
					infra_kinds,
					acc_share,
					repair_frac,
					track_surcharge,
					extra_cands,
					filter_cost,
					max_cost,
					best_box
				)
		if out_best is Array and best_box[3] != null:
			(out_best as Array).append(best_box[3])
		if extra_cands.size() > 1:
			extra_cands.sort_custom(_cand_before)
		return _merge_sorted_cands(prod_cands, extra_cands, max_cost if filter_cost else INF, max_pick)

	var out: Array = []
	var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var prov_list: Array = payer_provs as Array if payer_provs is Array else db.all(Provinces.TABLE)
	var filter_payer: bool = not (payer_provs is Array)
	var cached_svs: Dictionary = ProvinceBuildings.cached_site_vals(gd, db) if payer_provs is Array else {}
	for v in prov_list:
		if filter_payer and ProvinceBuildings.payer(db, v) != sid:
			continue
		var vid: String = str(v.id)
		var own_seat: bool = (vid == seat_vid) if seat_vid != "" else (seat != "" and Array(v.places).has(seat))
		var need_infra: bool = str(v.kind) == "settlement" and float(v.get("access", 1.0)) < 1.0
		var site_val_by_pkind: Dictionary
		var site_val_all: float
		var sv_entry: Variant = cached_svs.get(vid)
		if sv_entry is Array:
			site_val_all = float((sv_entry as Array)[0])
			site_val_by_pkind = (sv_entry as Array)[1]
		else:
			site_val_by_pkind = {}
			site_val_all = 0.0
			var places_tbl: Dictionary = db.table_view("places")
			for plid in v.places:
				var pl_v: Variant = places_tbl.get(str(plid), null)
				if not (pl_v is Dictionary):
					continue
				var pl: Dictionary = pl_v as Dictionary
				if pl.has("site") and pl.has("qi"):
					var sv: float = (
						float(pl.site.get("base_output", 0.0)) * float(units.get(str(pl.site.get("resource", "")), 1))
					)
					site_val_all += sv
					var plk: String = str(pl.get("kind", ""))
					site_val_by_pkind[plk] = float(site_val_by_pkind.get(plk, 0.0)) + sv
		if site_val_all <= 0.0 and not own_seat and not need_infra:
			continue
		var grp: Array = _group_buildings(v, empty_dict)
		var standing: int = int(grp[0])
		var by_kind: Dictionary = grp[1]
		var v_slots: int = int(v.get("slots", 0))
		if standing >= v_slots and by_kind.is_empty():
			continue
		var v_water: bool = bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) > 0
		if site_val_all > 0.0:
			for pe in prod_kinds:
				var sv_sum: float = site_val_all
				if not bool(pe[1]):
					sv_sum = 0.0
					for sk in pe[2] as Array:
						sv_sum += float(site_val_by_pkind.get(str(sk), 0.0))
				var val: float = sv_sum * float(pe[3])
				if val > 0.0:
					_eval_candidate(
						gd,
						db,
						sect,
						free_by_track,
						vid,
						standing,
						v_slots,
						v_water,
						by_kind,
						pe[0],
						val,
						pe[4],
						float(pe[5]),
						float(pe[6]),
						bool(pe[7]),
						repair_frac,
						track_surcharge,
						out,
						filter_cost,
						max_cost,
						best_box
					)
		if own_seat and members > 0:
			for se in seat_kinds:
				var val: float = float(se[2]) * float(members)
				if val > 0.0:
					_eval_candidate(
						gd,
						db,
						sect,
						free_by_track,
						vid,
						standing,
						v_slots,
						v_water,
						by_kind,
						se[0],
						val,
						se[3],
						float(se[4]),
						float(se[5]),
						bool(se[6]),
						repair_frac,
						track_surcharge,
						out,
						filter_cost,
						max_cost,
						best_box
					)
		if need_infra:
			_eval_infra_cands(
				gd,
				db,
				sect,
				free_by_track,
				v,
				vid,
				standing,
				v_slots,
				v_water,
				by_kind,
				infra_kinds,
				acc_share,
				repair_frac,
				track_surcharge,
				out,
				filter_cost,
				max_cost,
				best_box
			)
	if out_best is Array and best_box[3] != null:
		(out_best as Array).append(best_box[3])
	if out.size() > 1:
		out.sort_custom(_cand_before)
	return out


static func _merge_sorted_cands(a: Array, b: Array, max_cost: float = INF, max_pick: int = -1) -> Array:
	if max_cost >= INF and max_pick <= 0:
		if b.is_empty():
			return a
		if a.is_empty():
			return b
	var res: Array = []
	var ia: int = 0
	var ib: int = 0
	var na: int = a.size()
	var nb: int = b.size()
	var rem_b: float = max_cost
	var filt: bool = max_cost < INF
	var lim: bool = max_pick > 0
	while ia < na and ib < nb:
		var ca: Dictionary = a[ia]
		if filt and float(ca.cost) > rem_b:
			ia += 1
			continue
		var cb: Dictionary = b[ib]
		if filt and float(cb.cost) > rem_b:
			ib += 1
			continue
		var take_a: bool = _cand_before(ca, cb)
		var picked: Dictionary = ca if take_a else cb
		if take_a:
			ia += 1
		else:
			ib += 1
		res.append(picked)
		if filt and lim:
			rem_b -= float(picked.cost)
			if res.size() >= max_pick:
				return res
	for rest in [[a, ia, na], [b, ib, nb]]:
		var arr: Array = rest[0]
		for i in range(int(rest[1]), int(rest[2])):
			var c: Dictionary = arr[i]
			if not filt or float(c.cost) <= rem_b:
				res.append(c)
				if filt and lim:
					rem_b -= float(c.cost)
					if res.size() >= max_pick:
						return res
	return res


static func _better_cand(sc: float, vid: String, k: String, best_box: Array) -> bool:
	var bsc: float = float(best_box[0])
	if bsc < 0.0 or sc != bsc:
		return sc > bsc
	var bvid: String = best_box[1]
	return vid < bvid if vid != bvid else k < str(best_box[2])


static func _record_cand(
	d: Dictionary,
	sc: float,
	vid: String,
	k: String,
	cost: float,
	out: Array,
	filter_cost: bool,
	max_cost: float,
	best_box: Array
) -> void:
	if not filter_cost or cost <= max_cost:
		out.append(d)
		if filter_cost and _better_cand(sc, vid, k, best_box):
			best_box[0] = sc
			best_box[1] = vid
			best_box[2] = k
			best_box[3] = d
	elif _better_cand(sc, vid, k, best_box):
		best_box[0] = sc
		best_box[1] = vid
		best_box[2] = k
		best_box[3] = d


static func _eval_candidate(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	free_by_track: Dictionary,
	vid: String,
	standing: int,
	v_slots: int,
	v_water: bool,
	by_kind: Dictionary,
	k: String,
	val: float,
	track: String,
	base_cost: float,
	growth: float,
	needs_water: bool,
	repair_frac: float,
	track_surcharge: float,
	out: Array,
	filter_cost: bool = false,
	max_cost: float = INF,
	best_box: Array = []
) -> void:
	var mine_v: Variant = by_kind.get(k)
	var ruined_b: Dictionary = {}
	var lowest_b: Dictionary = {}
	var lowest_lv: int = 2147483647
	var lowest_id: String = ""
	if mine_v is Array:
		for b in mine_v as Array:
			var bst: String = str(b.state)
			if bst == "building":
				return
			if bst == "ruined" and ruined_b.is_empty():
				ruined_b = b
			var blv: int = int(b.level)
			var bid_s: String = str(b.id)
			if blv < lowest_lv or (blv == lowest_lv and bid_s < lowest_id):
				lowest_lv = blv
				lowest_id = bid_s
				lowest_b = b
	var flv_v: Variant = free_by_track.get(track)
	var flv: int = int(flv_v) if flv_v != null else _free(gd, db, sect, track)
	if flv_v == null:
		free_by_track[track] = flv
	var is_repair: bool = not ruined_b.is_empty()
	var bid: String = str(ruined_b.id) if is_repair else (lowest_id if not lowest_b.is_empty() else "")
	var lv: int = int(ruined_b.level) if is_repair else (lowest_lv + 1 if not lowest_b.is_empty() else 1)
	if not is_repair and lowest_b.is_empty() and (standing >= v_slots or (needs_water and not v_water)):
		return
	var sur: float = (1.0 if lv <= flv else pow(track_surcharge, float(lv - flv))) if flv >= 0 else 1.0
	var bprice: float = base_cost if lv == 1 else base_cost * pow(growth, float(lv - 1))
	var price: float = float(int(round(bprice * sur))) * (repair_frac if is_repair else 1.0)
	if price <= 0.0:
		return
	var eff_val: float = val * float(lv) if is_repair else val
	var sc: float = eff_val / price
	var d := {"province": vid, "building": bid, "kind": k, "level": lv, "cost": price, "value": eff_val, "score": sc}
	if is_repair:
		d["repair"] = true
	_record_cand(d, sc, vid, k, price, out, filter_cost, max_cost, best_box)


static func _matches_pinned_work(gd: GameData, cand: Dictionary, pinned_key: String) -> bool:
	if pinned_key == "":
		return false
	var ck: String = str(cand.get("kind", ""))
	if ck == pinned_key:
		return true
	var prov: String = str(cand.get("province", ""))
	if prov != "" and ("%s:%s" % [prov, ck] == pinned_key or "%s|%s" % [prov, ck] == pinned_key):
		return true
	var kdef: Dictionary = ProvinceBuildings.kind(gd, ck)
	if not kdef.is_empty() and str(kdef.get("track", "")) == pinned_key:
		return true
	return false


## Spends up to [param budget] of the Holdings investment on the best building levels (whole levels only; the budget not
## spent raises the Holdings level as before). A level is paid now and built over its build seasons. Returns what this
## season's budget paid.
static func build_best(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	budget: float,
	year: int = 0,
	season_i: int = 0,
	members_opt: int = -1,
	payer_provs: Variant = null,
	free_by_track_opt: Variant = null
) -> float:
	if payer_provs is Array and (payer_provs as Array).is_empty():
		return 0.0
	var sw_cfg: Dictionary = _cfg(gd)
	var max_builds: int = int(sw_cfg.get("builds_per_season", 2))
	var saved: float = float(sect.get("works_saving", 0.0))
	if budget + saved <= 0.0:
		return 0.0
	var pinned_key: String = str(sect.get("pinned_work_key", "")).strip_edges()
	var best_arr: Array = []
	var cands: Array = []
	if pinned_key != "":
		var all_cands: Array = candidates(
			gd, db, sect, members_opt, payer_provs, INF, best_arr, -1, free_by_track_opt
		)
		var pinned_cands: Array = []
		var other_cands: Array = []
		for raw_c in all_cands:
			var c_d: Dictionary = raw_c as Dictionary
			if _matches_pinned_work(gd, c_d, pinned_key):
				pinned_cands.append(c_d)
			else:
				other_cands.append(c_d)
		if not pinned_cands.is_empty():
			var top_pin: Dictionary = pinned_cands[0]
			var pin_cost: float = float(top_pin.cost)
			if pin_cost > budget + saved:
				var save_seasons: float = maxf(1.0, float(sw_cfg.get("save_seasons_max", 4)))
				if pin_cost <= budget * save_seasons:
					sect["works_saving"] = saved + budget
					sect["works_spent"] = float(sect.get("works_spent", 0.0)) + budget
					return budget
			for pc in pinned_cands:
				if float(pc.cost) <= budget + saved:
					cands.append(pc)
			for oc in other_cands:
				if float(oc.cost) <= budget + saved:
					cands.append(oc)
		else:
			if not best_arr.is_empty():
				var best_fb: Dictionary = best_arr[0]
				var c0_fb: float = float(best_fb.cost)
				if (
					c0_fb > budget + saved
					and c0_fb <= budget * float(sw_cfg.get("save_seasons_max", 0))
					and c0_fb / maxf(float(best_fb.value), 1e-9) <= float(sw_cfg.get("save_payback_max", 0))
				):
					sect["works_saving"] = saved + budget
					sect["works_spent"] = float(sect.get("works_spent", 0.0)) + budget
					return budget
			for oc in other_cands:
				if float(oc.cost) <= budget + saved:
					cands.append(oc)
	else:
		cands = candidates(
			gd, db, sect, members_opt, payer_provs, budget + saved, best_arr, max_builds, free_by_track_opt
		)
		if not best_arr.is_empty():
			var best: Dictionary = best_arr[0]
			var c0: float = float(best.cost)
			if (
				c0 > budget + saved
				and c0 <= budget * float(sw_cfg.get("save_seasons_max", 0))
				and c0 / maxf(float(best.value), 1e-9) <= float(sw_cfg.get("save_payback_max", 0))
			):
				sect["works_saving"] = saved + budget
				sect["works_spent"] = float(sect.get("works_spent", 0.0)) + budget
				return budget
	budget += saved
	var spent: float = 0.0
	var built: int = 0
	for cand in cands:
		if built >= max_builds:
			break
		if spent + float(cand.cost) > budget:
			continue
		var v: Dictionary = place_order(gd, db, cand)
		spent += float(cand.cost)
		built += 1
		if bool(sw_cfg.get("log_builds", true)):
			var work_label: String = str(ProvinceBuildings.kind(gd, str(cand.kind)).get("name_vi", cand.kind))
			var prov_label: String = str(v.get("name", v.id))
			db.log_event(
				year,
				season_i,
				"sect_works",
				"%s xây %s cấp %d tại %s." % [sect.name, work_label, int(cand.level), prov_label],
				[str(sect.id)],
				[],
				[],
				{
					"work": cand.kind,
					"level": cand.level,
					"province": cand.province,
					"text_key": "history.sect_works",
					"text_params": {
						"sect": str(sect.name),
						"work": work_label,
						"level": int(cand.level),
						"province": prov_label,
					},
				}
			)
	var used_saved: float = minf(saved, spent)
	sect["works_saving"] = saved - used_saved
	sect["works_spent"] = float(sect.get("works_spent", 0.0)) + spent - used_saved
	return spent - used_saved


## Places candidate [param cand] (from [method candidates]) as an order on its province: a new building, or the next
## level (or a repair) of a standing one, building over its seasons; [param funded_by] marks a player-funded order (a new
## holder finishes it, Provinces Edge Cases). Returns the province record.
static func place_order(gd: GameData, db: WorldDB, cand: Dictionary, funded_by: String = "") -> Dictionary:
	var v: Dictionary = db.get_record(Provinces.TABLE, str(cand.province))
	ProvinceBuildings.invalidate_proj(db, str(v.id))
	var seasons: int = ProvinceBuildings.build_seasons(gd, str(cand.kind), int(cand.level))
	if str(cand.building) == "":
		var nb: Dictionary = ProvinceBuildings.make(v, str(cand.kind), int(cand.level), true, seasons)
		if funded_by != "":
			nb["funded_by"] = funded_by
		v.buildings.append(nb)
	else:
		for b in v.buildings:
			if str(b.id) == str(cand.building):
				b["target"] = int(cand.level)
				b["state"] = "building"
				b["left"] = seasons
				b["unpaid"] = 0
				if funded_by != "":
					b["funded_by"] = funded_by
				if bool(cand.get("repair", false)):
					b["level"] = 0
	ProvinceBuildings.on_province_buildings_changed(
		gd, db, v, ProvinceBuildings.kind(gd, str(cand.kind)).has("value_per_member")
	)
	return v


## A sect's upkeep due this season for the live upkept buildings (priorities 0..3) and Upkept Great Projects
## (priority 4, R2 note #3) of the provinces it pays for.
static func upkeep_due(gd: GameData, db: WorldDB, sect: Dictionary) -> float:
	var t: float = 0.0
	for row in ProvinceBuildings.bills(gd, db, sect):
		t += float(row[2])
	if gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
		t += GreatProjects.sect_upkeep_due(gd, db, str(sect.id))
	return t


## Each season: every active sect pays its buildings' upkeep (priorities 0..3: production, logistics, society,
## cultivation) and then its Upkept Great Projects (lowest priority index 4, sorted by ascending `continent_id`,
## all-or-nothing per monument; R2 note #3, ADR-0008 D7). Cash burns split cleanly between `"works_upkeep"` and
## `"burn_great_project"` while preserving `s["works_due"]`, `s["cash_costs"]`, and `s["kind_due"]`.
static func upkeep(gd: GameData, db: WorldDB, money: MoneyLedger, out_provs_by_payer: Variant = null) -> float:
	var gf: float = float(gd.file(WorldEconomy.FILE).demand.goods_frac)
	var cash_frac: float = 1.0 - gf
	var cached: Dictionary = ProvinceBuildings.cached_world_totals(gd, db)
	if out_provs_by_payer is Array:
		(out_provs_by_payer as Array).append(cached.provs)
	elif out_provs_by_payer is Dictionary:
		for k in cached.provs:
			(out_provs_by_payer as Dictionary)[k] = cached.provs[k]
	var totals_by_payer: Dictionary = cached.totals
	var gp_bills_by_sect: Dictionary = (
		GreatProjects.upkeep_bills_by_sect(gd, db, gf)
		if (gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE))
		else {}
	)
	var tot_pb_burned: float = 0.0
	var tot_gp_burned: float = 0.0
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		var tot_v: Variant = totals_by_payer.get(sid)
		var pb_due: float = float((tot_v as Array)[0]) if tot_v != null else 0.0
		var any_unp: bool = bool((tot_v as Array)[1]) if tot_v != null else false
		var gp_rows: Array = gp_bills_by_sect.get(sid, []) if gp_bills_by_sect.get(sid) is Array else []
		var gp_due: int = 0
		var gp_kind_due: int = 0
		for gr in gp_rows:
			gp_due += int((gr as Array)[1])
			gp_kind_due += int((gr as Array)[3])
		var total_due: float = pb_due + float(gp_due)
		s["works_due"] = total_due
		if total_due <= 0.0:
			continue
		var tr: float = float(s.get("treasury", 0.0))
		var pb_cash: float = pb_due * cash_frac
		var pb_paid: float = minf(pb_cash, tr) if pb_due > 0.0 else 0.0
		if pb_paid > 0.0:
			tr = maxf(0.0, tr - pb_paid)
		tot_pb_burned += pb_paid
		var pb_full: bool = pb_due <= 0.0 or pb_paid + 1e-6 >= pb_cash
		if pb_due > 0.0 and (not pb_full or any_unp):
			ProvinceBuildings.settle_rows(
				ProvinceBuildings.payer_bill_rows(gd, db, sid), pb_paid / maxf(pb_cash, 1e-9), db, gd, sid
			)
		var gp_paid: int = 0
		for gr in gp_rows:
			var rec: Dictionary = (gr as Array)[0]
			var gp_cash_i: int = int((gr as Array)[2])
			if pb_full and tr + 1e-9 >= float(gp_cash_i):
				tr = maxf(0.0, tr - float(gp_cash_i))
				gp_paid += gp_cash_i
				rec["pending_upkeep"] = 1
			else:
				rec["pending_upkeep"] = -1
		tot_gp_burned += float(gp_paid)
		s["treasury"] = tr
		s["kind_due"] = float(s.get("kind_due", 0.0)) + pb_due * gf + float(gp_kind_due)
		s["cash_costs"] = float(s.get("cash_costs", 0.0)) + pb_paid + float(gp_paid)
	if tot_pb_burned > 0.0:
		money.book_burned("works_upkeep", tot_pb_burned)
	if tot_gp_burned > 0.0:
		money.book_burned("burn_great_project", tot_gp_burned)
	return tot_pb_burned + tot_gp_burned
