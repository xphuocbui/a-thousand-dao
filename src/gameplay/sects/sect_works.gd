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
	var track: String = str(ProvinceBuildings.kind(gd, id).get("track", MapWorks.work(gd, id).get("track", "holdings")))
	return _free(gd, db, sect, track)


static func _free(gd: GameData, db: WorldDB, sect: Dictionary, track: String) -> int:
	var t: float = SectEconomy.effective_level(gd, db, sect, track) if str(sect.get("kind", "")) == "great" else float(sect.get("levels", {}).get(track, 0))
	return int(ceil(t / 2.0 - 1e-9))


# A building level's season value to the sect: a production kind by the output value it adds on the province's acting
# sites, a density kind at the sect's own seat by the members it serves (density_value_per_member).
static func _value(gd: GameData, db: WorldDB, v: Dictionary, k: String, members: int, own_seat: bool) -> float:
	var w: Dictionary = MapWorks.work(gd, str(ProvinceBuildings.kind(gd, k).get("work", "")))
	if str(w.get("stat", "")) == "production":
		var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
		var val: float = 0.0
		for p in ProvinceBuildings.acting_places(gd, db, v, k):
			val += float(p.site.get("base_output", 0.0)) * float(units.get(str(p.site.get("resource", "")), 1)) * float(w.per_level)
		return val
	if str(w.get("stat", "")) == "density" and own_seat:
		return float(w.per_level) * float(_cfg(gd).get("density_value_per_member", 2.0)) * members
	var kd: Dictionary = ProvinceBuildings.kind(gd, k)
	if kd.has("infra") and str(v.kind) == "settlement" and float(v.get("access", 1.0)) < 1.0:
		# Stage 6: a logistics level lifts access by infra / usage (up to 1), so more of the province's output reaches
		# the market: value = its production value x that rise
		var pv: float = float(v.get("production_total", -1.0))
		if pv < 0.0:
			pv = 0.0
			for g in v.get("production_value", {}):
				pv += float(v.production_value[g])
		var rise: float = minf(1.0 - float(v.access), float(kd.infra) / maxf(float(v.get("usage", 0.0)), 1e-9))
		return pv * rise * float(_cfg(gd).get("access_value_share", 0.3))
	if kd.has("value_per_member") and own_seat:   # Stage 4: a sect hall serves the members of the sect seated here
		return float(kd.value_per_member) * members
	return 0.0


static var _live_kinds_cache: Dictionary = {}   # gd_id -> {prod, seat, infra, repair_frac, track_surcharge, dens_vpm, acc_share}
static var _payer_prod_cache: Dictionary = {}   # db_id -> {by_payer: {sid: [[v, vid, v_water, prod_pairs]]}, vid_to_payer: {vid: sid}}
static var _prod_cands_cache: Dictionary = {}   # db_id -> {sid: [bver: int, fsig: int, cands_sorted: Array]}
static var _prov_prod_cache: Dictionary = {}    # db_id -> {vid: [v_bver: int, fsig: int, cands_of_v: Array]}
static var _under_payer_cache: Dictionary = {}  # db_id -> [under_map_ref, {sid: [v...]}]


static func _under_by_payer(db: WorldDB, under_map: Dictionary, vid_to_payer: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _under_payer_cache.get(db_id)
	if hit is Array and is_same((hit as Array)[0], under_map):
		return (hit as Array)[1] as Dictionary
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


static func _get_payer_prod_cache(gd: GameData, db: WorldDB, pk: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _payer_prod_cache.get(db_id)
	if hit is Dictionary:
		return hit as Dictionary
	var prod_kinds: Array = pk.prod
	var cached_svs: Dictionary = ProvinceBuildings.cached_site_vals(gd, db)
	var provs_by_payer: Dictionary = ProvinceBuildings.cached_provs_by_payer(db)
	var by_payer: Dictionary = {}
	var vid_to_payer: Dictionary = {}
	for sid_k in provs_by_payer:
		var sid_s: String = str(sid_k)
		var plist: Array = provs_by_payer[sid_k]
		var entries: Array = []
		for v in plist:
			var vid: String = str(v.id)
			vid_to_payer[vid] = sid_s
			var sv_entry: Variant = cached_svs.get(vid)
			if not (sv_entry is Array):
				continue
			var site_val_all: float = float((sv_entry as Array)[0])
			if site_val_all <= 0.0:
				continue
			var site_val_by_pkind: Dictionary = (sv_entry as Array)[1] as Dictionary
			var prod_pairs: Array = []
			for pe in prod_kinds:
				var val: float = 0.0
				if bool(pe[1]):
					val = site_val_all * float(pe[3])
				else:
					var sv_sum: float = 0.0
					for sk in pe[2] as Array:
						sv_sum += float(site_val_by_pkind.get(str(sk), 0.0))
					val = sv_sum * float(pe[3])
				if val > 0.0:
					prod_pairs.append([pe, val])
			if not prod_pairs.is_empty():
				var v_water: bool = bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) > 0
				entries.append([v, vid, v_water, prod_pairs])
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
	var kinds: Dictionary = pb_cfg.get("kinds", {})
	var sw_cfg: Dictionary = _cfg(gd)
	var mw_cfg: Dictionary = MapWorks.cfg(gd)
	var mw_works: Dictionary = mw_cfg.get("works", {})
	var prod: Array = []   # [k, is_all_sites: bool, sites: Array, per_level: float, track: String, base_cost: float, growth: float, needs_water: bool]
	var seat: Array = []   # [k, is_density: bool, coeff: float, track: String, base_cost: float, growth: float, needs_water: bool]
	var infra: Array = []  # [k, infra_v: float, track: String, base_cost: float, growth: float, needs_water: bool]
	var dens_vpm: float = float(sw_cfg.get("density_value_per_member", 2.0))
	for k in kinds:
		var ks: String = str(k)
		var kd: Dictionary = kinds[k]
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
				prod.append([ks, acts == "all_sites", Array(kd.get("sites", [])), float(w.per_level), track, base_cost, growth, needs_water])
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
static func candidates(gd: GameData, db: WorldDB, sect: Dictionary, members_opt: int = -1, payer_provs: Variant = null, max_cost: float = INF, out_best: Variant = null, max_pick: int = -1, free_by_track_opt: Variant = null) -> Array:
	var out: Array = []
	var sid: String = str(sect.id)
	var seat: String = str(sect.get("hq_place_id", ""))
	var seat_vid: String = str(db.get_record("places", seat).get("province_id", "")) if seat != "" else ""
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
	var units: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var free_by_track: Dictionary = free_by_track_opt as Dictionary if (free_by_track_opt is Dictionary and not (free_by_track_opt as Dictionary).is_empty()) else SectEconomy.free_levels_all(gd, db, sect)
	var empty_dict: Dictionary = {}
	var best_box: Array = [-1.0, "", "", null]   # [score, vid, kind, cand_dict]
	var filter_cost: bool = max_cost < INF
	var under_map_v: Variant = Provinces.under_access_map(db) if payer_provs is Array else null
	if payer_provs is Array and under_map_v is Dictionary:
		var under_map: Dictionary = under_map_v as Dictionary
		var pcache: Dictionary = _get_payer_prod_cache(gd, db, pk)
		var prod_entries: Array = (pcache.by_payer as Dictionary).get(sid, [])
		var vid_to_payer: Dictionary = pcache.vid_to_payer as Dictionary
		var db_id: int = db.get_instance_id()
		var p_bver: int = ProvinceBuildings.payer_bstats_version(db, sid)
		var f_h: int = int(free_by_track["holdings"])
		var f_i: int = int(free_by_track["institutions"])
		var f_m: int = int(free_by_track["military"])
		var f_t: int = int(free_by_track["trade"])
		var fsig: int = ((f_h * 64 + f_i) * 64 + f_m) * 64 + f_t
		var pc_map: Variant = _prod_cands_cache.get(db_id)
		if pc_map == null:
			pc_map = {}
			_prod_cands_cache[db_id] = pc_map
		var hit_pc: Variant = (pc_map as Dictionary).get(sid)
		var prod_cands: Array
		if hit_pc is Array and int((hit_pc as Array)[0]) == p_bver and int((hit_pc as Array)[1]) == fsig:
			prod_cands = (hit_pc as Array)[2] as Array
		else:
			var vid_ver_map: Dictionary = ProvinceBuildings.vid_bstats_version_map(db)
			var vpc_map: Variant = _prov_prod_cache.get(db_id)
			if vpc_map == null:
				vpc_map = {}
				_prov_prod_cache[db_id] = vpc_map
			var vpc: Dictionary = vpc_map as Dictionary
			var can_patch: bool = hit_pc is Array and int((hit_pc as Array)[1]) == fsig
			if can_patch:
				var changed_vids: Dictionary = {}
				var added_cands: Array = []
				for entry in prod_entries:
					var vid: String = entry[1]
					var v_ver: int = int(vid_ver_map.get(vid, 0))
					var v_hit: Variant = vpc.get(vid)
					if v_hit is Array and int((v_hit as Array)[0]) == v_ver and int((v_hit as Array)[1]) == fsig:
						continue
					changed_vids[vid] = true
					var v: Dictionary = entry[0]
					var bs_v: Variant = v.get("buildings")
					var standing: int = 0
					var by_kind: Dictionary
					if not (bs_v is Array) or (bs_v as Array).is_empty():
						by_kind = empty_dict
					else:
						by_kind = {}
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
					var v_slots: int = int(v.get("slots", 0))
					var vc_new: Array = []
					if standing < v_slots or not by_kind.is_empty():
						var v_water: bool = bool(entry[2])
						for pp in entry[3] as Array:
							var pe: Array = pp[0]
							_eval_candidate(gd, db, sect, free_by_track, vid, standing, v_slots, v_water, by_kind,
								pe[0], float(pp[1]), pe[4], float(pe[5]), float(pe[6]), bool(pe[7]), repair_frac, track_surcharge, vc_new, false, INF, best_box)
					vpc[vid] = [v_ver, fsig, vc_new]
					if not vc_new.is_empty():
						added_cands.append_array(vc_new)
				var old_pc: Array = (hit_pc as Array)[2] as Array
				if changed_vids.is_empty():
					prod_cands = old_pc
				else:
					var kept: Array = []
					for oc in old_pc:
						if not changed_vids.has((oc as Dictionary).province):
							kept.append(oc)
					if added_cands.size() > 1:
						added_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
							var sa: float = float(a.score)
							var sb: float = float(b.score)
							if sa != sb: return sa > sb
							if str(a.province) != str(b.province): return str(a.province) < str(b.province)
							return str(a.kind) < str(b.kind))
					prod_cands = _merge_sorted_cands(kept, added_cands)
				(pc_map as Dictionary)[sid] = [p_bver, fsig, prod_cands]
			else:
				prod_cands = []
				for entry in prod_entries:
					var vid: String = entry[1]
					var v_ver: int = int(vid_ver_map.get(vid, 0))
					var v_hit: Variant = vpc.get(vid)
					if v_hit is Array and int((v_hit as Array)[0]) == v_ver and int((v_hit as Array)[1]) == fsig:
						var vc_arr: Array = (v_hit as Array)[2] as Array
						if not vc_arr.is_empty():
							prod_cands.append_array(vc_arr)
						continue
					var v: Dictionary = entry[0]
					var bs_v: Variant = v.get("buildings")
					var standing: int = 0
					var by_kind: Dictionary
					if not (bs_v is Array) or (bs_v as Array).is_empty():
						by_kind = empty_dict
					else:
						by_kind = {}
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
					var v_slots: int = int(v.get("slots", 0))
					var vc_new: Array = []
					if standing < v_slots or not by_kind.is_empty():
						var v_water: bool = bool(entry[2])
						for pp in entry[3] as Array:
							var pe: Array = pp[0]
							_eval_candidate(gd, db, sect, free_by_track, vid, standing, v_slots, v_water, by_kind,
								pe[0], float(pp[1]), pe[4], float(pe[5]), float(pe[6]), bool(pe[7]), repair_frac, track_surcharge, vc_new, false, INF, best_box)
					vpc[vid] = [v_ver, fsig, vc_new]
					if not vc_new.is_empty():
						prod_cands.append_array(vc_new)
				if prod_cands.size() > 1:
					prod_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
						var sa: float = float(a.score)
						var sb: float = float(b.score)
						if sa != sb:
							return sa > sb
						if str(a.province) != str(b.province):
							return str(a.province) < str(b.province)
						return str(a.kind) < str(b.kind))
				(pc_map as Dictionary)[sid] = [p_bver, fsig, prod_cands]
		# Keep prod_cands sorted and collect only the 0-6 seat/infra candidates into extra_cands, then O(N) merge!
		if not prod_cands.is_empty():
			var top_p: Dictionary = prod_cands[0]
			best_box[0] = float(top_p.score)
			best_box[1] = str(top_p.province)
			best_box[2] = str(top_p.kind)
			best_box[3] = top_p
		var extra_cands: Array = []
		# Evaluate own seat (1 province!) for seat_kinds (and infra if under_map)
		var seat_checked_infra: bool = false
		if seat_vid != "" and str(vid_to_payer.get(seat_vid, "")) == sid:
			var sv_r: Dictionary = db.get_record(Provinces.TABLE, seat_vid)
			if not sv_r.is_empty():
				var need_infra_s: bool = under_map.has(seat_vid)
				if need_infra_s:
					seat_checked_infra = true
				var bs_s: Variant = sv_r.get("buildings")
				var standing_s: int = 0
				var by_kind_s: Dictionary
				if not (bs_s is Array) or (bs_s as Array).is_empty():
					by_kind_s = empty_dict
				else:
					by_kind_s = {}
					for b in bs_s as Array:
						var bd: Dictionary = b as Dictionary
						if str(bd.get("state", "")) == "cancelled":
							continue
						standing_s += 1
						var bk: String = str(bd.kind)
						var blist: Variant = by_kind_s.get(bk)
						if blist == null:
							by_kind_s[bk] = [bd]
						else:
							(blist as Array).append(bd)
				var v_slots_s: int = int(sv_r.get("slots", 0))
				if standing_s < v_slots_s or not by_kind_s.is_empty():
					var v_water_s: bool = bool(sv_r.get("coast", false)) or int(sv_r.get("river_tiles", 0)) > 0
					if members > 0:
						for se in seat_kinds:
							var val: float = float(se[2]) * float(members)
							if val > 0.0:
								_eval_candidate(gd, db, sect, free_by_track, seat_vid, standing_s, v_slots_s, v_water_s, by_kind_s,
									se[0], val, se[3], float(se[4]), float(se[5]), bool(se[6]), repair_frac, track_surcharge, extra_cands, filter_cost, max_cost, best_box)
					if need_infra_s:
						var v_acc_s: float = float(sv_r.get("access", 1.0))
						var v_pv_sum_s: float = float(sv_r.get("production_total", -1.0))
						if v_pv_sum_s < 0.0:
							v_pv_sum_s = 0.0
							var pv_sv: Variant = sv_r.get("production_value")
							if pv_sv is Dictionary:
								for g in pv_sv as Dictionary:
									v_pv_sum_s += float((pv_sv as Dictionary)[g])
						if v_pv_sum_s > 0.0:
							var inv_usage_s: float = 1.0 / maxf(float(sv_r.get("usage", 0.0)), 1e-9)
							var gap_acc_s: float = 1.0 - v_acc_s
							for ie in infra_kinds:
								var rise: float = minf(gap_acc_s, float(ie[1]) * inv_usage_s)
								var val: float = v_pv_sum_s * rise * acc_share
								if val > 0.0:
									_eval_candidate(gd, db, sect, free_by_track, seat_vid, standing_s, v_slots_s, v_water_s, by_kind_s,
										ie[0], val, ie[2], float(ie[3]), float(ie[4]), bool(ie[5]), repair_frac, track_surcharge, extra_cands, filter_cost, max_cost, best_box)
		# Evaluate under-connected provinces paid by this sect (pre-bucketed by payer per season)
		var under_by_p: Dictionary = _under_by_payer(db, under_map, vid_to_payer)
		for uv_v in under_by_p.get(sid, []):
			var uv: Dictionary = uv_v as Dictionary
			var u_vid: String = str(uv.id)
			if seat_checked_infra and u_vid == seat_vid:
				continue
			var bs_u: Variant = uv.get("buildings")
			var standing_u: int = 0
			var by_kind_u: Dictionary
			if not (bs_u is Array) or (bs_u as Array).is_empty():
				by_kind_u = empty_dict
			else:
				by_kind_u = {}
				for b in bs_u as Array:
					var bd: Dictionary = b as Dictionary
					if str(bd.get("state", "")) == "cancelled":
						continue
					standing_u += 1
					var bk: String = str(bd.kind)
					var blist: Variant = by_kind_u.get(bk)
					if blist == null:
						by_kind_u[bk] = [bd]
					else:
						(blist as Array).append(bd)
			var v_slots_u: int = int(uv.get("slots", 0))
			if standing_u >= v_slots_u and by_kind_u.is_empty():
				continue
			var v_water_u: bool = bool(uv.get("coast", false)) or int(uv.get("river_tiles", 0)) > 0
			var v_acc_u: float = float(uv.get("access", 1.0))
			var v_pv_sum_u: float = float(uv.get("production_total", -1.0))
			if v_pv_sum_u < 0.0:
				v_pv_sum_u = 0.0
				var pv_uv: Variant = uv.get("production_value")
				if pv_uv is Dictionary:
					for g in pv_uv as Dictionary:
						v_pv_sum_u += float((pv_uv as Dictionary)[g])
			if v_pv_sum_u > 0.0:
				var inv_usage_u: float = 1.0 / maxf(float(uv.get("usage", 0.0)), 1e-9)
				var gap_acc_u: float = 1.0 - v_acc_u
				for ie in infra_kinds:
					var rise: float = minf(gap_acc_u, float(ie[1]) * inv_usage_u)
					var val: float = v_pv_sum_u * rise * acc_share
					if val > 0.0:
						_eval_candidate(gd, db, sect, free_by_track, str(u_vid), standing_u, v_slots_u, v_water_u, by_kind_u,
							ie[0], val, ie[2], float(ie[3]), float(ie[4]), bool(ie[5]), repair_frac, track_surcharge, extra_cands, filter_cost, max_cost, best_box)
		if out_best is Array and best_box[3] != null:
			(out_best as Array).append(best_box[3])
		if extra_cands.size() > 1:
			extra_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var sa: float = float(a.score)
				var sb: float = float(b.score)
				if sa != sb:
					return sa > sb
				if str(a.province) != str(b.province):
					return str(a.province) < str(b.province)
				return str(a.kind) < str(b.kind))
		if not filter_cost:
			return _merge_sorted_cands(prod_cands, extra_cands)
		# Fast two-pointer merge collecting only affordable candidates (stops early at max_pick for build_best!)
		var merged: Array = []
		var ip: int = 0
		var ie: int = 0
		var np: int = prod_cands.size()
		var ne: int = extra_cands.size()
		var rem_b: float = max_cost
		var do_limit: bool = max_pick > 0
		while ip < np and ie < ne:
			var cp: Dictionary = prod_cands[ip]
			var cpc: float = float(cp.cost)
			if cpc > rem_b:
				ip += 1
				continue
			var ce: Dictionary = extra_cands[ie]
			var cec: float = float(ce.cost)
			if cec > rem_b:
				ie += 1
				continue
			var sp_s: float = float(cp.score)
			var se_s: float = float(ce.score)
			var take_p: bool
			if sp_s != se_s:
				take_p = sp_s > se_s
			else:
				var pp_s: String = str(cp.province)
				var pe_s: String = str(ce.province)
				take_p = (pp_s < pe_s) if pp_s != pe_s else (str(cp.kind) < str(ce.kind))
			if take_p:
				merged.append(cp)
				ip += 1
				if do_limit:
					rem_b -= cpc
					if merged.size() >= max_pick:
						return merged
			else:
				merged.append(ce)
				ie += 1
				if do_limit:
					rem_b -= cec
					if merged.size() >= max_pick:
						return merged
		while ip < np:
			var cp2: Dictionary = prod_cands[ip]
			var cpc2: float = float(cp2.cost)
			ip += 1
			if cpc2 <= rem_b:
				merged.append(cp2)
				if do_limit:
					rem_b -= cpc2
					if merged.size() >= max_pick:
						return merged
		while ie < ne:
			var ce2: Dictionary = extra_cands[ie]
			var cec2: float = float(ce2.cost)
			ie += 1
			if cec2 <= rem_b:
				merged.append(ce2)
				if do_limit:
					rem_b -= cec2
					if merged.size() >= max_pick:
						return merged
		return merged
	var prov_list: Array = payer_provs as Array if payer_provs is Array else db.all(Provinces.TABLE)
	var filter_payer: bool = not (payer_provs is Array)
	var cached_svs: Dictionary = ProvinceBuildings.cached_site_vals(gd, db) if payer_provs is Array else {}
	for v in prov_list:
		if filter_payer and ProvinceBuildings.payer(db, v) != sid:
			continue
		var vid: String = str(v.id)
		var own_seat: bool = (vid == seat_vid) if seat_vid != "" else (seat != "" and Array(v.places).has(seat))
		var v_is_set: bool = str(v.kind) == "settlement"
		var v_acc: float = float(v.get("access", 1.0)) if v_is_set else 1.0
		var need_infra: bool = v_is_set and v_acc < 1.0
		var site_val_by_pkind: Dictionary
		var site_val_all: float
		var sv_entry: Variant = cached_svs.get(vid)
		if sv_entry is Array:
			site_val_all = float((sv_entry as Array)[0])
			site_val_by_pkind = (sv_entry as Array)[1] as Dictionary
		else:
			site_val_by_pkind = {}
			site_val_all = 0.0
			for plid in v.places:
				var pl: Dictionary = db.get_record("places", str(plid))
				if pl.has("site") and pl.has("qi"):
					var sv: float = float(pl.site.get("base_output", 0.0)) * float(units.get(str(pl.site.get("resource", "")), 1))
					site_val_all += sv
					var plk: String = str(pl.get("kind", ""))
					site_val_by_pkind[plk] = float(site_val_by_pkind.get(plk, 0.0)) + sv
		if site_val_all <= 0.0 and not own_seat and not need_infra:
			continue
		var bs: Array = v.get("buildings", [])
		var standing: int = 0
		var by_kind: Dictionary
		if bs.is_empty():
			by_kind = empty_dict
		else:
			by_kind = {}
			for b in bs:
				var bst: String = str(b.get("state", ""))
				if bst == "cancelled":
					continue
				standing += 1
				var bk: String = str(b.kind)
				var blist: Variant = by_kind.get(bk)
				if blist == null:
					by_kind[bk] = [b]
				else:
					(blist as Array).append(b)
		var v_slots: int = int(v.get("slots", 0))
		if standing >= v_slots and by_kind.is_empty():
			continue
		var v_water: bool = bool(v.get("coast", false)) or int(v.get("river_tiles", 0)) > 0
		if site_val_all > 0.0:
			for pe in prod_kinds:
				var val: float = 0.0
				if bool(pe[1]):
					val = site_val_all * float(pe[3])
				else:
					var sv_sum: float = 0.0
					for sk in pe[2] as Array:
						sv_sum += float(site_val_by_pkind.get(str(sk), 0.0))
					val = sv_sum * float(pe[3])
				if val > 0.0:
					_eval_candidate(gd, db, sect, free_by_track, vid, standing, v_slots, v_water, by_kind,
						pe[0], val, pe[4], float(pe[5]), float(pe[6]), bool(pe[7]), repair_frac, track_surcharge, out, filter_cost, max_cost, best_box)
		if own_seat and members > 0:
			for se in seat_kinds:
				var val: float = float(se[2]) * float(members)
				if val > 0.0:
					_eval_candidate(gd, db, sect, free_by_track, vid, standing, v_slots, v_water, by_kind,
						se[0], val, se[3], float(se[4]), float(se[5]), bool(se[6]), repair_frac, track_surcharge, out, filter_cost, max_cost, best_box)
		if need_infra:
			var v_pv_sum: float = float(v.get("production_total", -1.0))
			if v_pv_sum < 0.0:
				v_pv_sum = 0.0
				for g in v.get("production_value", {}):
					v_pv_sum += float(v.production_value[g])
			if v_pv_sum > 0.0:
				var inv_usage: float = 1.0 / maxf(float(v.get("usage", 0.0)), 1e-9)
				var gap_acc: float = 1.0 - v_acc
				for ie in infra_kinds:
					var rise: float = minf(gap_acc, float(ie[1]) * inv_usage)
					var val: float = v_pv_sum * rise * acc_share
					if val > 0.0:
						_eval_candidate(gd, db, sect, free_by_track, vid, standing, v_slots, v_water, by_kind,
							ie[0], val, ie[2], float(ie[3]), float(ie[4]), bool(ie[5]), repair_frac, track_surcharge, out, filter_cost, max_cost, best_box)
	if out_best is Array and best_box[3] != null:
		(out_best as Array).append(best_box[3])
	if out.size() > 1:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: float = float(a.score)
			var sb: float = float(b.score)
			if sa != sb:
				return sa > sb
			if str(a.province) != str(b.province):
				return str(a.province) < str(b.province)
			return str(a.kind) < str(b.kind))
	return out


static func _merge_sorted_cands(a: Array, b: Array) -> Array:
	if b.is_empty():
		return a
	if a.is_empty():
		return b
	var na: int = a.size()
	var nb: int = b.size()
	var res: Array = []
	res.resize(na + nb)
	var ia: int = 0
	var ib: int = 0
	var ir: int = 0
	while ia < na and ib < nb:
		var ca: Dictionary = a[ia]
		var cb: Dictionary = b[ib]
		var sa: float = float(ca.score)
		var sb: float = float(cb.score)
		var take_a: bool
		if sa != sb:
			take_a = sa > sb
		else:
			var pa: String = str(ca.province)
			var pb: String = str(cb.province)
			take_a = (pa < pb) if pa != pb else (str(ca.kind) < str(cb.kind))
		if take_a:
			res[ir] = ca
			ia += 1
		else:
			res[ir] = cb
			ib += 1
		ir += 1
	while ia < na:
		res[ir] = a[ia]
		ia += 1
		ir += 1
	while ib < nb:
		res[ir] = b[ib]
		ib += 1
		ir += 1
	return res


static func _better_cand(sc: float, vid: String, k: String, best_box: Array) -> bool:
	var bsc: float = float(best_box[0])
	if bsc < 0.0 or sc != bsc:
		return sc > bsc
	var bvid: String = best_box[1]
	if vid != bvid:
		return vid < bvid
	return k < str(best_box[2])


static func _eval_candidate(gd: GameData, db: WorldDB, sect: Dictionary, free_by_track: Dictionary,
		vid: String, standing: int, v_slots: int, v_water: bool, by_kind: Dictionary,
		k: String, val: float, track: String, base_cost: float, growth: float, needs_water: bool,
		repair_frac: float, track_surcharge: float, out: Array, filter_cost: bool = false, max_cost: float = INF, best_box: Array = []) -> void:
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
	var flv: int
	var flv_v: Variant = free_by_track.get(track)
	if flv_v != null:
		flv = int(flv_v)
	else:
		flv = _free(gd, db, sect, track)
		free_by_track[track] = flv
	if not ruined_b.is_empty():
		var rlv: int = int(ruined_b.level)
		var rsur: float = (1.0 if rlv <= flv else pow(track_surcharge, float(rlv - flv))) if flv >= 0 else 1.0
		var rbase: float = base_cost if rlv == 1 else base_cost * pow(growth, float(rlv - 1))
		var rcost: float = float(int(round(rbase * rsur)))
		var rp: float = repair_frac * rcost
		if rp > 0.0:
			var rv: float = val * float(rlv)
			var rsc: float = rv / rp
			if not filter_cost or rp <= max_cost:
				var d := {"province": vid, "building": str(ruined_b.id), "kind": k, "level": rlv, "cost": rp, "value": rv, "score": rsc, "repair": true}
				out.append(d)
				if filter_cost and _better_cand(rsc, vid, k, best_box):
					best_box[0] = rsc; best_box[1] = vid; best_box[2] = k; best_box[3] = d
			elif _better_cand(rsc, vid, k, best_box):
				best_box[0] = rsc; best_box[1] = vid; best_box[2] = k
				best_box[3] = {"province": vid, "building": str(ruined_b.id), "kind": k, "level": rlv, "cost": rp, "value": rv, "score": rsc, "repair": true}
		return
	var bid: String = ""
	var lv: int = 1
	if not lowest_b.is_empty():
		bid = lowest_id
		lv = lowest_lv + 1
	elif standing >= v_slots or (needs_water and not v_water):
		return
	var sur: float = (1.0 if lv <= flv else pow(track_surcharge, float(lv - flv))) if flv >= 0 else 1.0
	var bprice: float = base_cost if lv == 1 else base_cost * pow(growth, float(lv - 1))
	var price: float = float(int(round(bprice * sur)))
	if price <= 0.0:
		return
	var sc: float = val / price
	if not filter_cost or price <= max_cost:
		var d := {"province": vid, "building": bid, "kind": k, "level": lv, "cost": price, "value": val, "score": sc}
		out.append(d)
		if filter_cost and _better_cand(sc, vid, k, best_box):
			best_box[0] = sc; best_box[1] = vid; best_box[2] = k; best_box[3] = d
	elif _better_cand(sc, vid, k, best_box):
		best_box[0] = sc; best_box[1] = vid; best_box[2] = k
		best_box[3] = {"province": vid, "building": bid, "kind": k, "level": lv, "cost": price, "value": val, "score": sc}


## Spends up to [param budget] of the Holdings investment on the best building levels (whole levels only; the budget not
## spent raises the Holdings level as before). A level is paid now and built over its build seasons. Returns what this
## season's budget paid.
static func build_best(gd: GameData, db: WorldDB, sect: Dictionary, budget: float, year: int = 0, season_i: int = 0, members_opt: int = -1, payer_provs: Variant = null, free_by_track_opt: Variant = null) -> float:
	if payer_provs is Array and (payer_provs as Array).is_empty():
		return 0.0
	var spent: float = 0.0
	var built: int = 0
	var sw_cfg: Dictionary = _cfg(gd)
	var max_builds: int = int(sw_cfg.get("builds_per_season", 2))
	var saved: float = float(sect.get("works_saving", 0.0))
	if budget + saved <= 0.0:
		return 0.0
	var best_arr: Array = []
	var cands: Array = candidates(gd, db, sect, members_opt, payer_provs, budget + saved, best_arr, max_builds, free_by_track_opt)
	# saving (2026-11-24): when the best level costs more than this season's budget but at most save_seasons_max seasons
	# of it, and pays back within save_payback_max seasons (cost / value), the sect sets this season's budget aside for it
	if not best_arr.is_empty():
		var best: Dictionary = best_arr[0]
		var c0: float = float(best.cost)
		if c0 > budget + saved and c0 <= budget * float(sw_cfg.get("save_seasons_max", 0)) and c0 / maxf(float(best.value), 1e-9) <= float(sw_cfg.get("save_payback_max", 0)):
			sect["works_saving"] = saved + budget
			sect["works_spent"] = float(sect.get("works_spent", 0.0)) + budget
			return budget
	budget += saved
	for cand in cands:
		if built >= max_builds:
			break
		if spent + float(cand.cost) > budget:
			continue
		var v: Dictionary = place_order(gd, db, cand)
		spent += float(cand.cost)
		built += 1
		if bool(sw_cfg.get("log_builds", true)):
			db.log_event(year, season_i, "sect_works", "%s xây %s cấp %d tại %s." % [sect.name, str(ProvinceBuildings.kind(gd, str(cand.kind)).get("name_vi", cand.kind)), int(cand.level), str(v.get("name", v.id))],
				[str(sect.id)], [], [], {"work": cand.kind, "level": cand.level, "province": cand.province})
	# the saved part was already taken from earlier seasons' investment: report only this season's share, keep the rest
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
					b["level"] = 0   # a repair builds the level back: it counts nothing until done (Provinces States)
	ProvinceBuildings.on_province_buildings_changed(gd, db, v, ProvinceBuildings.kind(gd, str(cand.kind)).has("value_per_member"))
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
		var dest: Dictionary = out_provs_by_payer as Dictionary
		var src_p: Dictionary = cached.provs
		for k in src_p:
			dest[k] = src_p[k]
	var totals_by_payer: Dictionary = cached.totals
	var gp_bills_by_sect: Dictionary = GreatProjects.upkeep_bills_by_sect(gd, db, gf) if (gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE)) else {}
	var tot_pb_burned: float = 0.0
	var tot_gp_burned: float = 0.0
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		var tot_v: Variant = totals_by_payer.get(sid)
		var pb_due: float = 0.0
		var any_unp: bool = false
		if tot_v != null:
			var tot_a: Array = tot_v as Array
			pb_due = float(tot_a[0])
			any_unp = bool(tot_a[1])
		var gp_rows_v: Variant = gp_bills_by_sect.get(sid, null)
		var gp_rows: Array = gp_rows_v as Array if gp_rows_v is Array else []
		var gp_due: int = 0
		var gp_kind_due: int = 0
		for gr in gp_rows:
			var row_a: Array = gr as Array
			gp_due += int(row_a[1])
			gp_kind_due += int(row_a[3])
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
		var pb_full: bool = (pb_due <= 0.0) or (pb_paid + 1e-6 >= pb_cash)
		if pb_due > 0.0 and (not pb_full or any_unp):
			ProvinceBuildings.settle_rows(ProvinceBuildings.payer_bill_rows(gd, db, sid), pb_paid / maxf(pb_cash, 1e-9), db, gd, sid)

		# Priority index 4 (strictly last): Upkept Great Projects, all-or-nothing in ascending continent_id order.
		var gp_paid: int = 0
		for gr in gp_rows:
			var row_a: Array = gr as Array
			var rec: Dictionary = row_a[0] as Dictionary
			var gp_cash_i: int = int(row_a[2])
			if pb_full and tr + 1e-9 >= float(gp_cash_i):
				tr = maxf(0.0, tr - float(gp_cash_i))
				gp_paid += gp_cash_i
				rec["pending_upkeep"] = 1
			else:
				rec["pending_upkeep"] = -1
		tot_gp_burned += float(gp_paid)

		s["treasury"] = tr
		var paid_total: float = pb_paid + float(gp_paid)
		s["kind_due"] = float(s.get("kind_due", 0.0)) + pb_due * gf + float(gp_kind_due)
		s["cash_costs"] = float(s.get("cash_costs", 0.0)) + paid_total
	if tot_pb_burned > 0.0:
		money.book_burned("works_upkeep", tot_pb_burned)
	if tot_gp_burned > 0.0:
		money.book_burned("burn_great_project", tot_gp_burned)
	return tot_pb_burned + tot_gp_burned
