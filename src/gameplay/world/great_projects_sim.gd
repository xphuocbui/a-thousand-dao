extends RefCounted
## Simulation core, NPC allocation, player pledges/work orders, access checks, setbacks, shock queues, and seasonal stepping for [GreatProjects].

const _Catalog := preload("res://src/gameplay/world/great_projects_catalog.gd")

static var pending_shocks: Dictionary = {}
static var place_elig_cache: Dictionary = {}
const _MAX_PLACE_ELIG_DBS: int = 32


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	pending_shocks.erase(db_id)
	place_elig_cache.erase(db_id)


## Clears all transient shock queues and place eligibility caches across all worlds.
static func clear_sim_caches() -> void:
	pending_shocks.clear()
	place_elig_cache.clear()


static func _open_funding(rec: Dictionary, mode: String, tc: int) -> void:
	rec["work_phase"] = _Catalog.PHASE_FUNDING
	rec["work_mode"] = mode
	rec["target_cost"] = tc
	rec["pool_lt"] = 0
	rec["player_pledged_stage"] = 0
	rec["seasons_left"] = 0


static func _clear_work_order(rec: Dictionary, clear_kind_if_zero: bool = false) -> void:
	rec["work_phase"] = _Catalog.PHASE_IDLE
	rec["work_mode"] = _Catalog.MODE_NONE
	rec["target_cost"] = 0
	rec["pool_lt"] = 0
	rec["player_pledged_stage"] = 0
	rec["seasons_left"] = 0
	rec.erase("pending_npc_alloc")
	if clear_kind_if_zero and int(rec.get("stage", 0)) == 0:
		rec["kind"] = ""


static func _retarget_work(rec: Dictionary, mode: String, tc: int, seas: int, force_build: bool = false) -> void:
	rec["work_mode"] = mode
	rec["target_cost"] = tc
	rec["pool_lt"] = mini(int(rec.get("pool_lt", 0)), tc)
	if (tc > 0 and int(rec["pool_lt"]) >= tc) or force_build:
		rec["work_phase"] = _Catalog.PHASE_BUILDING
		rec["seasons_left"] = seas
	else:
		rec["work_phase"] = _Catalog.PHASE_FUNDING
		rec["seasons_left"] = 0


## Pure Formula F3 bounded allocation math (`npc_alloc`, `gp_cash`, `gp_kind`, `funded_track`).
static func compute_npc_allocation(
	gd: GameData, t_track: float, burned: float, goods_frac: float, rem_lt: int, era_mult: float = 1.0
) -> Dictionary:
	if rem_lt <= 0 or t_track <= 0.0 or burned <= 0.0:
		return {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "funded_track": 0.0}
	var cash_frac: float = maxf(1.0 - goods_frac, 1e-9)
	var funded_track: float = minf(t_track, burned / cash_frac)
	var share: float = float(_Catalog.constants(gd).get("gp_invest_share", 0.25)) * maxf(0.1, era_mult)
	var npc_alloc_raw: int = mini(
		rem_lt, int(floor(share * funded_track))
	)
	if npc_alloc_raw <= 0:
		return {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "funded_track": funded_track}
	var gp_cash: int = mini(int(floor(burned)), _Catalog.round_half_up(float(npc_alloc_raw) * cash_frac))
	var npc_alloc: int = mini(npc_alloc_raw, int(floor(float(gp_cash) / cash_frac + 1e-9)))
	return {"npc_alloc": npc_alloc, "gp_cash": gp_cash, "gp_kind": npc_alloc - gp_cash, "funded_track": funded_track}


## Pre-indexes all Great Project records once per season for `WorldMoney._treasury_rule()`.
static func build_allocation_ctx(db: WorldDB) -> Dictionary:
	var s_recs: Array = _Catalog.sorted_records(db)
	var by_holder: Dictionary = {}
	var busy_provs: Dictionary = {}
	var occupied_places: Dictionary = {}
	if db == null:
		return {
			"sorted_recs": s_recs, "by_holder": by_holder, "busy_provs": busy_provs, "occupied_places": occupied_places
		}
	for rec_v in s_recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if _Catalog.is_occupied(rec):
			occupied_places[pid] = true
		if str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_IDLE:
			var rvid: String = str(rec.get("province_id", ""))
			if rvid != "":
				var bp_v: Variant = busy_provs.get(rvid)
				if bp_v == null:
					busy_provs[rvid] = {pid: true}
				else:
					(bp_v as Dictionary)[pid] = true
		var place: Dictionary = db.peek_record("places", pid)
		if place.is_empty():
			continue
		var prov: Dictionary = db.peek_record(
			Provinces.TABLE, str(rec.get("province_id", place.get("province_id", "")))
		)
		var hsid: String = _Catalog.gp_holder(db, place, prov, rec)
		if hsid != "":
			var h_v: Variant = by_holder.get(hsid)
			if h_v == null:
				by_holder[hsid] = [[rec, place, prov]]
			else:
				(h_v as Array).append([rec, place, prov])
	return {"sorted_recs": s_recs, "by_holder": by_holder, "busy_provs": busy_provs, "occupied_places": occupied_places}


static func _ctx_province_busy(db: WorldDB, gp_ctx: Variant, vid: String, exclude_pid: String = "") -> bool:
	if vid == "":
		return false
	if gp_ctx is Dictionary:
		var bp_v: Variant = ((gp_ctx as Dictionary).get("busy_provs", {}) as Dictionary).get(vid)
		if not (bp_v is Dictionary):
			return false
		var bp: Dictionary = bp_v as Dictionary
		return not bp.is_empty() if exclude_pid == "" else bp.size() > (1 if bp.has(exclude_pid) else 0)
	return _Catalog.has_active_work_in_province(db, vid, exclude_pid)


static func _ctx_place_occupied(db: WorldDB, gp_ctx: Variant, pid: String) -> bool:
	if pid == "":
		return false
	if gp_ctx is Dictionary:
		return ((gp_ctx as Dictionary).get("occupied_places", {}) as Dictionary).has(pid)
	return _Catalog.is_occupied(_Catalog.place_record(db, pid))


static func _ctx_mark_active(
	gp_ctx: Variant,
	vid: String,
	pid: String,
	sid: String,
	rec: Dictionary,
	place: Dictionary,
	prov: Dictionary,
	add_to_holder: bool
) -> void:
	if not (gp_ctx is Dictionary):
		return
	var ctx_d: Dictionary = gp_ctx as Dictionary
	if pid != "":
		(ctx_d["occupied_places"] as Dictionary)[pid] = true
	if vid != "" and pid != "":
		var busy_provs: Dictionary = ctx_d["busy_provs"] as Dictionary
		var bp_v: Variant = busy_provs.get(vid)
		if bp_v == null:
			busy_provs[vid] = {pid: true}
		else:
			(bp_v as Dictionary)[pid] = true
	if add_to_holder and sid != "":
		var by_holder: Dictionary = ctx_d["by_holder"] as Dictionary
		var h_v: Variant = by_holder.get(sid)
		if h_v == null:
			by_holder[sid] = [[rec, place, prov]]
		else:
			(h_v as Array).append([rec, place, prov])


## Simulation helper `eligible_kinds_cached` for [GreatProjects].
static func eligible_kinds_cached(gd: GameData, db: WorldDB, place: Dictionary, province: Dictionary) -> Array[String]:
	if gd == null or place.is_empty():
		return []
	var pid: String = str(place.get("id", ""))
	var cid: int = int(place.get("continent_id", -1))
	if db == null or pid == "" or cid < 0:
		return _Catalog.eligible_kinds(gd, db, place, province)
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var n_pl: int = db.count("places")
	var bucket_v: Variant = place_elig_cache.get(db_id)
	var bucket: Dictionary
	if (
		bucket_v is Dictionary
		and is_instance_id_valid(db_id)
		and is_same((bucket_v as Dictionary).get("db"), db)
		and is_instance_id_valid(gd_id)
		and is_same((bucket_v as Dictionary).get("gd"), gd)
		and int((bucket_v as Dictionary).get("n_places", -1)) == n_pl
	):
		bucket = bucket_v as Dictionary
	else:
		if place_elig_cache.size() >= _MAX_PLACE_ELIG_DBS:
			var dead_k: Array = []
			for k in place_elig_cache:
				if not is_instance_id_valid(int(k)):
					dead_k.append(k)
			for k in dead_k:
				place_elig_cache.erase(k)
			if place_elig_cache.size() >= _MAX_PLACE_ELIG_DBS:
				place_elig_cache.clear()
		bucket = {"db": db, "gd": gd, "gd_id": gd_id, "n_places": n_pl, "entries": {}}
		place_elig_cache[db_id] = bucket
	var entries: Dictionary = bucket["entries"] as Dictionary
	var pkind: String = str(place.get("kind", ""))
	var mkt_tag: int = 0 if not place.has("market") else (2 if bool(place["market"]) else 1)
	var is_fam: bool = bool(place.get("famous", false))
	var prov_id: String = str(province.get("id", ""))
	var prov_pl_v: Variant = province.get("places", null)
	var n_prov_pl: int = (prov_pl_v as Array).size() if prov_pl_v is Array else 0
	var entry_v: Variant = entries.get(pid)
	var static_kinds: Array[String] = []
	var dyn_specs: Array = []
	var cache_hit: bool = false
	if entry_v is Array:
		var e: Array = entry_v as Array
		if (
			str(e[0]) == pkind
			and int(e[1]) == mkt_tag
			and bool(e[2]) == is_fam
			and str(e[3]) == prov_id
			and int(e[4]) == n_prov_pl
		):
			static_kinds = e[5] as Array[String]
			dyn_specs = e[6] as Array
			cache_hit = true
	if not cache_hit:
		var override_set: Dictionary = {}
		for ok in _Catalog.place_overrides_for(gd, cid):
			override_set[ok] = true
		var is_mkt: bool = (
			mkt_tag == 2
			or (
				mkt_tag == 0
				and gd.registry != null
				and gd.registry.has_file("world_generation")
				and bool(
					Dictionary(gd.file("world_generation").get("continent", {}).get("kinds", {}).get(pkind, {})).get(
						"market", false
					)
				)
			)
		)
		var pgeo_loaded: bool = false
		var pgeo: Dictionary = {}
		var vgeo: Dictionary = {}
		var empty_opts: Dictionary = {}
		for k in _Catalog.kind_order(gd):
			if override_set.has(k):
				static_kinds.append(k)
				continue
			var elig_v: Variant = _Catalog.kind_def(gd, k).get("eligibility", null)
			if not (elig_v is Dictionary):
				continue
			var elig: Dictionary = elig_v as Dictionary
			var always_v: Variant = elig.get("always_place_kinds", null)
			if always_v is Array and _Catalog.str_array_has(always_v as Array, pkind):
				static_kinds.append(k)
				continue
			var allowed_v: Variant = elig.get("place_kinds", null)
			if (
				allowed_v is Array
				and not (allowed_v as Array).is_empty()
				and not _Catalog.str_array_has(allowed_v as Array, pkind)
			):
				continue
			if bool(elig.get("require_market", false)) and not is_mkt:
				continue
			var any_v: Variant = elig.get("any_of", null)
			if not (any_v is Array) or (any_v as Array).is_empty():
				static_kinds.append(k)
				continue
			if not pgeo_loaded:
				pgeo = _Catalog.place_static_geo(gd, place)
				vgeo = _Catalog.province_static_geo(gd, province)
				pgeo_loaded = true
			var passed_static: bool = false
			var k_dyn: Array = []
			for raw_clause in any_v as Array:
				if not (raw_clause is Dictionary):
					continue
				var cl: Dictionary = raw_clause as Dictionary
				if (
					bool(cl.get("province_borders_foreign_great_sect", false))
					or cl.has("holder_specialty_in")
					or cl.has("place_density_min")
				):
					k_dyn.append(cl)
				elif bool(cl.get("phase2_own_ground_blessed_peak", false)):
					continue
				elif _Catalog.eval_clause(gd, db, place, province, pgeo, vgeo, cl, empty_opts):
					passed_static = true
					break
			if passed_static:
				static_kinds.append(k)
			elif not k_dyn.is_empty():
				dyn_specs.append([k, k_dyn])
		entries[pid] = [pkind, mkt_tag, is_fam, prov_id, n_prov_pl, static_kinds, dyn_specs]
	if dyn_specs.is_empty():
		return static_kinds
	var dyn_pass: Dictionary = {}
	for ds_v in dyn_specs:
		var ds: Array = ds_v as Array
		var dk: String = str(ds[0])
		for raw_dc in ds[1] as Array:
			var dc: Dictionary = raw_dc as Dictionary
			if bool(dc.get("province_borders_foreign_great_sect", false)):
				if _Catalog.province_borders_foreign_great_sect(db, province):
					dyn_pass[dk] = true
					break
			elif dc.has("holder_specialty_in"):
				var spec_h: String = _Catalog.holder_specialty(db, place, province)
				if spec_h != "" and _Catalog.str_array_has(dc["holder_specialty_in"] as Array, spec_h):
					dyn_pass[dk] = true
					break
			elif dc.has("place_density_min"):
				var live_d: float = (
					LandQi.effective_base_density(place)
					if place.has("density")
					else float(_Catalog.place_static_geo(gd, place).get("density", 0.0))
				)
				if live_d >= float(dc["place_density_min"]) - 1e-9:
					dyn_pass[dk] = true
					break
	if dyn_pass.is_empty():
		return static_kinds
	var static_set: Dictionary = {}
	for sk in static_kinds:
		static_set[sk] = true
	var merged: Array[String] = []
	for k in _Catalog.kind_order(gd):
		if static_set.has(k) or dyn_pass.has(k):
			merged.append(k)
	return merged


## Invoked by `WorldMoney._treasury_rule` for one investing sect to select/resume and fund a Great Project.
static func plan_sect_allocation(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	t_track: float,
	burned: float,
	goods_frac: float,
	reserve_v: float,
	tr_before: float,
	year: int = 0,
	season_i: int = 0,
	provs_by_payer: Variant = null,
	gp_ctx: Variant = null
) -> Dictionary:
	var zero := {"npc_alloc": 0, "gp_cash": 0, "gp_kind": 0, "place_id": ""}
	if gd == null or db == null or sect.is_empty() or t_track <= 0.0 or burned <= 0.0:
		return zero
	var sid: String = str(sect.get("id", ""))
	if (
		sid == ""
		or str(sect.get("status", "active")) != "active"
		or str(sect.get("state", "steady")) in ["strained", "collapsing"]
	):
		return zero
	var wars_v: Variant = sect.get("wars", null)
	if wars_v is Array and not (wars_v as Array).is_empty():
		return zero
	var c: Dictionary = _Catalog.constants(gd)
	var budget_cap: int = int(
		floor(float(c.get("gp_invest_share", 0.25)) * minf(t_track, burned / maxf(1.0 - goods_frac, 1e-9)))
	)
	if budget_cap <= 0:
		return zero
	var held_recs: Array = []
	if gp_ctx is Dictionary:
		held_recs = ((gp_ctx as Dictionary).get("by_holder", {}) as Dictionary).get(sid, []) as Array
	else:
		for rec_v in _Catalog.sorted_records(db):
			if not (rec_v is Dictionary):
				continue
			var rec: Dictionary = rec_v as Dictionary
			var place: Dictionary = db.peek_record("places", str(rec.get("place_id", rec.get("id", ""))))
			if place.is_empty():
				continue
			var prov: Dictionary = db.peek_record(
				Provinces.TABLE, str(rec.get("province_id", place.get("province_id", "")))
			)
			if _Catalog.gp_holder(db, place, prov, rec) == sid:
				held_recs.append([rec, place, prov])
	var pinned_id: String = str(sect.get("pinned_wonder_id", "")).strip_edges()
	var funding_rec: Dictionary = {}
	var has_active_work: bool = false
	for row_v in held_recs:
		var rec: Dictionary = (row_v as Array)[0] as Dictionary
		var wp: String = str(rec.get("work_phase", _Catalog.PHASE_IDLE))
		if wp != _Catalog.PHASE_IDLE:
			has_active_work = true
			if (
				wp == _Catalog.PHASE_FUNDING
				and str(rec.get("standing_state", _Catalog.STANDING_UNBUILT)) != _Catalog.STANDING_UNPAID
			):
				var is_pinned_match: bool = (
					pinned_id != ""
					and (str(rec.get("place_id", "")) == pinned_id or str(rec.get("id", "")) == pinned_id)
				)
				if (
					(funding_rec.is_empty() or is_pinned_match)
					and maxi(
						0,
						(
							int(rec.get("target_cost", 0))
							- int(rec.get("pool_lt", 0))
							- int(rec.get("pending_npc_alloc", 0))
						)
					)
					> 0
				):
					funding_rec = rec
	if (
		funding_rec.is_empty()
		and not has_active_work
		and tr_before + 1e-9 >= float(c.get("gp_start_treasury_mult", 1.25)) * reserve_v
	):
		funding_rec = _npc_pick_and_open_project(
			gd, db, sect, held_recs, budget_cap, year, season_i, provs_by_payer, gp_ctx
		)
	if (
		funding_rec.is_empty()
		or str(funding_rec.get("standing_state", _Catalog.STANDING_UNBUILT)) == _Catalog.STANDING_UNPAID
	):
		return zero
	var pending_prev: int = int(funding_rec.get("pending_npc_alloc", 0))
	var rem_lt: int = maxi(
		0, int(funding_rec.get("target_cost", 0)) - int(funding_rec.get("pool_lt", 0)) - pending_prev
	)
	var era_gp_mult: float = DynamicAgesEngine.active_modifier(db, "great_project_mult", gd)
	var calc: Dictionary = compute_npc_allocation(gd, t_track, burned, goods_frac, rem_lt, era_gp_mult)
	var npc_alloc: int = int(calc.npc_alloc)
	if npc_alloc <= 0:
		return zero
	funding_rec["pending_npc_alloc"] = pending_prev + npc_alloc
	return {
		"npc_alloc": npc_alloc,
		"gp_cash": int(calc.gp_cash),
		"gp_kind": int(calc.gp_kind),
		"place_id": str(funding_rec.get("place_id", funding_rec.get("id", "")))
	}


static func _npc_pick_and_open_project(
	gd: GameData,
	db: WorldDB,
	sect: Dictionary,
	held_recs: Array,
	budget_cap: int,
	year: int,
	season_i: int,
	provs_by_payer: Variant,
	gp_ctx: Variant = null
) -> Dictionary:
	var sid: String = str(sect.get("id", ""))
	var free_lvl: int = _Catalog.free_level_from_institutions(_Catalog.institutions_level(gd, db, sect))
	var gp_consts: Dictionary = _Catalog.constants(gd)
	var max_ref_cost: int = int(gp_consts.get("gp_npc_refine_max_seasons", 40)) * budget_cap
	var max_found_cost: int = int(gp_consts.get("gp_npc_found_max_seasons", 24)) * budget_cap
	var max_unbuilt_per_sect: int = maxi(1, int(gp_consts.get("gp_npc_max_unbuilt_per_sect", 1)))

	# Priority (0): optional sect-level `pinned_wonder_id` channels investment straight into the chosen Wonder.
	var pinned_id: String = str(sect.get("pinned_wonder_id", "")).strip_edges()
	if pinned_id != "":
		for row_v in held_recs:
			var row: Array = row_v as Array
			var rec: Dictionary = row[0] as Dictionary
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if pid != pinned_id and str(rec.get("id", "")) != pinned_id:
				continue
			var vid: String = str(rec.get("province_id", ""))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				break
			var k: String = str(rec.get("kind", ""))
			var stg: int = int(rec.get("stage", 0))
			var n_k: int = _Catalog.stage_count(gd, k)
			var ss: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
			if ss == _Catalog.STANDING_DAMAGED and int(rec.get("damaged_stage", 0)) >= 1:
				var rc_p: int = repair_cost(gd, k, int(rec.get("damaged_stage", 0)), free_lvl)
				if rc_p > 0:
					_open_funding(rec, _Catalog.MODE_REPAIR, rc_p)
					_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
					return rec
			elif ss != _Catalog.STANDING_UNPAID and stg < n_k:
				var tc_p: int = _Catalog.stage_cost(gd, k, stg + 1, free_lvl)
				if tc_p > 0:
					_open_funding(rec, _Catalog.MODE_STAGE, tc_p)
					_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
					return rec
			elif ss == _Catalog.STANDING_INTACT and stg >= n_k:
				var r_cost_p: int = _Catalog.stage_cost(gd, k, n_k + int(rec.get("refinement", 0)) + 1, free_lvl)
				if r_cost_p > 0 and r_cost_p <= max_ref_cost:
					_open_funding(rec, _Catalog.MODE_REFINEMENT, r_cost_p)
					_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
					return rec
			break

	# Priority (1): repair a damaged monument.
	for row_v in held_recs:
		var row: Array = row_v as Array
		var rec: Dictionary = row[0] as Dictionary
		if str(rec.get("standing_state", "")) == _Catalog.STANDING_DAMAGED and int(rec.get("damaged_stage", 0)) >= 1:
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var rc: int = repair_cost(gd, str(rec.get("kind", "")), int(rec.get("damaged_stage", 0)), free_lvl)
			if rc > 0:
				_open_funding(rec, _Catalog.MODE_REPAIR, rc)
				_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
				return rec
	# Priority (2): finish partially built intact monuments (highest stage first) OR stalled unbuilt (stage == 0) foundations.
	var any_incomplete_or_damaged: bool = false
	var unbuilt_count: int = 0
	var completed_count: int = 0
	var has_unrefined_completed: bool = false
	var best_p2_row: Array = []
	var best_p2_stage: int = -1
	var best_p2_cost: int = 0
	for row_v in held_recs:
		var row: Array = row_v as Array
		var rec: Dictionary = row[0] as Dictionary
		var k: String = str(rec.get("kind", ""))
		var stg: int = int(rec.get("stage", 0))
		var n_k: int = _Catalog.stage_count(gd, k)
		var ss: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
		if stg == 0:
			unbuilt_count += 1
		if ss == _Catalog.STANDING_DAMAGED or stg < n_k:
			any_incomplete_or_damaged = true
		elif ss == _Catalog.STANDING_INTACT and stg >= n_k:
			completed_count += 1
			if int(rec.get("refinement", 0)) == 0:
				has_unrefined_completed = true
		if (ss == _Catalog.STANDING_INTACT and stg >= 1 and stg < n_k) or (ss == _Catalog.STANDING_UNBUILT and stg == 0):
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var tc: int = _Catalog.stage_cost(gd, k, stg + 1, free_lvl)
			if tc > 0 and (best_p2_row.is_empty() or stg > best_p2_stage):
				best_p2_row = row
				best_p2_stage = stg
				best_p2_cost = tc
	if not best_p2_row.is_empty():
		var rec_p2: Dictionary = best_p2_row[0] as Dictionary
		var vid_p2: String = str(rec_p2.get("province_id", ""))
		var pid_p2: String = str(rec_p2.get("place_id", rec_p2.get("id", "")))
		_open_funding(rec_p2, _Catalog.MODE_STAGE, best_p2_cost)
		_ctx_mark_active(gp_ctx, vid_p2, pid_p2, sid, rec_p2, best_p2_row[1] as Dictionary, best_p2_row[2] as Dictionary, false)
		return rec_p2

	# Helper for Priority (4) Refinement Tier.
	var try_open_refinement := func() -> Dictionary:
		for row_v in held_recs:
			var row: Array = row_v as Array
			var rec: Dictionary = row[0] as Dictionary
			var k: String = str(rec.get("kind", ""))
			var n_k: int = _Catalog.stage_count(gd, k)
			if str(rec.get("standing_state", "")) != _Catalog.STANDING_INTACT or int(rec.get("stage", 0)) < n_k:
				continue
			var vid: String = str(rec.get("province_id", ""))
			var pid: String = str(rec.get("place_id", rec.get("id", "")))
			if vid != "" and _ctx_province_busy(db, gp_ctx, vid, pid):
				continue
			var r_cost: int = _Catalog.stage_cost(gd, k, n_k + int(rec.get("refinement", 0)) + 1, free_lvl)
			if r_cost > 0 and r_cost <= max_ref_cost:
				_open_funding(rec, _Catalog.MODE_REFINEMENT, r_cost)
				_ctx_mark_active(gp_ctx, vid, pid, sid, rec, row[1] as Dictionary, row[2] as Dictionary, false)
				return rec
		return {}

	# When all held monuments are completed and the sect has an unrefined flagship (or >= 2 completed wonders),
	# refine an existing completed Wonder before spawning new Stage-1 foundations across minor settlements.
	if not any_incomplete_or_damaged and (has_unrefined_completed or completed_count >= 2):
		var ref_early: Dictionary = try_open_refinement.call()
		if not ref_early.is_empty():
			return ref_early

	# Priority (3): found Stage 1 of a monument matching the sect's specialty/primary track,
	# strictly gated by <= max_unbuilt_per_sect (1) unbuilt monument AND completion horizon (tc1 <= 24 * budget_cap).
	if unbuilt_count < max_unbuilt_per_sect and max_found_cost > 0:
		var plist: Array = (
			(provs_by_payer as Dictionary).get(sid, [])
			if provs_by_payer is Dictionary
			else ProvinceBuildings.cached_provs_by_payer(db).get(sid, [])
		)
		var sect_spec: String = str(sect.get("specialty", ""))
		var best_score: int = -1
		var best_cid: int = 2147483647
		var best_pid: String = ""
		var best_place: Dictionary = {}
		var best_prov: Dictionary = {}
		var best_kind: String = ""
		for v_v in plist:
			if not (v_v is Dictionary):
				continue
			var v: Dictionary = v_v as Dictionary
			var vid: String = str(v.get("id", ""))
			if vid == "" or _ctx_province_busy(db, gp_ctx, vid):
				continue
			for raw_pid in Array(v.get("places", [])):
				var pid: String = str(raw_pid)
				if _ctx_place_occupied(db, gp_ctx, pid):
					continue
				var place: Dictionary = db.peek_record("places", pid)
				if place.is_empty() or _Catalog.gp_holder(db, place, v) != sid:
					continue
				var elig: Array[String] = eligible_kinds_cached(gd, db, place, v)
				if elig.is_empty():
					continue
				var cid: int = int(place.get("continent_id", -1))
				var cid_key: int = cid if cid >= 0 else 2147483646
				for k in elig:
					var tc_cand: int = _Catalog.stage_cost(gd, k, 1, free_lvl)
					if tc_cand <= 0 or tc_cand > max_found_cost:
						continue
					var sc: int = _npc_kind_affinity_score(sect_spec, str(place.get("kind", "")), k)
					if (
						sc > best_score
						or (sc == best_score and (cid_key < best_cid or (cid_key == best_cid and pid < best_pid)))
					):
						best_score = sc
						best_cid = cid_key
						best_pid = pid
						best_place = place
						best_prov = v
						best_kind = k
		if best_kind != "" and not best_place.is_empty():
			var tc1: int = _Catalog.stage_cost(gd, best_kind, 1, free_lvl)
			if tc1 > 0 and tc1 <= max_found_cost:
				var best_vid: String = str(best_prov.get("id", ""))
				var existing: Dictionary = _Catalog.place_record(db, best_pid)
				var rec: Dictionary
				if existing.is_empty():
					rec = (
						_Catalog
						. make_record(
							best_pid,
							int(best_place.get("continent_id", -1)),
							best_vid,
							best_kind,
							0,
							{
								"standing_state": _Catalog.STANDING_UNBUILT,
								"work_phase": _Catalog.PHASE_FUNDING,
								"work_mode": _Catalog.MODE_STAGE,
								"target_cost": tc1,
								"founder_sect_id": sid,
							}
						)
					)
				else:
					rec = existing
					rec["kind"] = best_kind
					rec["standing_state"] = _Catalog.STANDING_UNBUILT
					_open_funding(rec, _Catalog.MODE_STAGE, tc1)
					if str(rec.get("founder_sect_id", "")) == "":
						rec["founder_sect_id"] = sid
				db.put(_Catalog.TABLE, rec)
				_ctx_mark_active(gp_ctx, best_vid, best_pid, sid, rec, best_place, best_prov, existing.is_empty())
				_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
				return rec
	# Priority (4): Refinement Tier fallback.
	if not any_incomplete_or_damaged:
		return try_open_refinement.call()
	return {}


static func _npc_kind_affinity_score(sect_specialty: String, place_kind: String, project_kind: String) -> int:
	var score: int = (
		10
		+ (
			4
			if place_kind == "great_seat"
			else (3 if place_kind == "minor_seat" else (2 if place_kind == "city" else 0))
		)
	)
	if (
		(sect_specialty in ["dan_su", "luyen_khi"] and project_kind == "dan_lo")
		or (sect_specialty == "tran_su" and project_kind in ["tu_linh_dai_tran", "ho_thanh_dai_tran"])
		or (sect_specialty == "linh_thao" and project_kind in ["linh_dien", "linh_mach_cu"])
	):
		score += 10
	return score


## Opens a scripted Great Project funding work order at [param place_id] for [param kind]
## without minting any spirit stones (`pool_lt = 0`), matching the exact canonical schema of
## organic sect commissions so `plan_sect_allocation`, `pledge_player`, and `season_step`
## advance it under strict MoneyLedger Formula H conservation.
static func open_scripted_project(
	gd: GameData,
	db: WorldDB,
	sect_id: String,
	place_id: String,
	kind: String,
	year: int,
	season_i: int
) -> Dictionary:
	if gd == null or db == null:
		return {"ok": false, "reason": "no_game"}
	var k: String = kind.strip_edges()
	var pid: String = place_id.strip_edges()
	var sid: String = sect_id.strip_edges()
	if k == "" or not _Catalog.kinds(gd).has(k):
		return {"ok": false, "reason": "unknown_kind"}
	var n_k: int = _Catalog.stage_count(gd, k)
	if n_k <= 0:
		return {"ok": false, "reason": "unknown_kind"}
	if pid == "":
		return {"ok": false, "reason": "missing_place"}
	var place: Dictionary = db.get_record("places", pid)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place"}
	if sid != "":
		var s_chk: Dictionary = db.peek_record("sects", sid)
		if not s_chk.is_empty() and str(s_chk.get("status", "active")) != "active":
			return {"ok": false, "reason": "sect_inactive"}

	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var vid: String = str(prov.get("id", place.get("province_id", "")))
	if vid != "" and _Catalog.has_active_work_in_province(db, vid, pid):
		return {"ok": false, "reason": "occupied_or_max"}

	var rec: Dictionary = _Catalog.place_record(db, pid)
	var cur_stage: int = 0
	var founding: bool = true
	if not rec.is_empty():
		var cur_kind: String = str(rec.get("kind", ""))
		if cur_kind != "" and cur_kind != k:
			return {"ok": false, "reason": "occupied_or_max"}
		if str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_IDLE:
			return {"ok": false, "reason": "occupied_or_max"}
		var cur_standing: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
		if cur_standing == _Catalog.STANDING_DAMAGED or cur_standing == _Catalog.STANDING_UNPAID:
			return {"ok": false, "reason": "occupied_or_max"}
		cur_stage = int(rec.get("stage", 0))
		if cur_stage >= n_k:
			return {"ok": false, "reason": "occupied_or_max"}
		founding = cur_stage == 0 and cur_standing == _Catalog.STANDING_UNBUILT

	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var free_lvl: int = _Catalog.free_level_for(gd, db, place, prov, rec)
	if sid != "" and holder == "":
		var srec: Dictionary = db.peek_record("sects", sid)
		if not srec.is_empty():
			free_lvl = _Catalog.free_level_from_institutions(_Catalog.institutions_level(gd, db, srec))

	var next_stage: int = cur_stage + 1
	var tc: int = _Catalog.stage_cost(gd, k, next_stage, free_lvl)
	if tc <= 0:
		return {"ok": false, "reason": "invalid_cost"}

	var founder_sid: String = sid if sid != "" else (holder if _Catalog.holder_kind(holder) == "sect" else "")
	if rec.is_empty():
		rec = _Catalog.make_record(
			pid,
			int(place.get("continent_id", -1)),
			vid,
			k,
			0,
			{
				"standing_state": _Catalog.STANDING_UNBUILT,
				"work_phase": _Catalog.PHASE_FUNDING,
				"work_mode": _Catalog.MODE_STAGE,
				"target_cost": tc,
				"pool_lt": 0,
				"founder_sect_id": founder_sid,
			}
		)
	else:
		rec["kind"] = k
		if founding:
			rec["standing_state"] = _Catalog.STANDING_UNBUILT
		if str(rec.get("founder_sect_id", "")) == "" and founder_sid != "":
			rec["founder_sect_id"] = founder_sid
		rec.erase("pending_npc_alloc")
		_open_funding(rec, _Catalog.MODE_STAGE, tc)

	db.put(_Catalog.TABLE, rec)
	clear_sim_caches()
	if founding:
		_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
	return {
		"ok": true,
		"reason": "",
		"place_id": pid,
		"kind": k,
		"target_stage": next_stage,
		"target_cost": tc,
		"founder_sect_id": str(rec.get("founder_sect_id", "")),
	}


## Commits a player pledge of [param amount] spirit stones into the active `"funding"` pool at [param place_id].
static func pledge_player(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	amount: int,
	s_idx: int,
	year: int = 0,
	season_i: int = 0
) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Unknown place '%s'." % place_id]}
	var rec: Dictionary = _Catalog.place_record(db, place_id)
	if rec.is_empty() or str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_FUNDING:
		return {"ok": false, "reason": "not_funding", "lines": ["No Great Project construction pool is open here."]}
	var target_cost: int = int(rec.get("target_cost", 0))
	var pool_lt: int = int(rec.get("pool_lt", 0))
	var rem_lt: int = maxi(0, target_cost - pool_lt)
	if target_cost <= 0 or rem_lt <= 0:
		return {"ok": false, "reason": "pool_already_full", "lines": ["The construction pool is already funded."]}
	var c: Dictionary = _Catalog.constants(gd)
	var min_p: int = mini(rem_lt, int(c.get("min_pledge", 100)))
	if amount < min_p:
		return {
			"ok": false,
			"reason": "below_min_pledge",
			"min_pledge": min_p,
			"rem_lt": rem_lt,
			"lines": ["Minimum pledge is %d linh thạch." % min_p]
		}
	if amount > rem_lt:
		return {
			"ok": false,
			"reason": "exceeds_remaining",
			"rem_lt": rem_lt,
			"lines": ["Pledge %d exceeds remaining pool requirement %d linh thạch." % [amount, rem_lt]]
		}
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var hkind: String = _Catalog.holder_kind(holder)
	if hkind == "player":
		if holder != "player:" + player.id:
			return {
				"ok": false, "reason": "not_owner", "lines": ["This monument belongs to another cultivator's estate."]
			}
		if player.location_id != place_id:
			return {
				"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to pledge to your own monument."]
			}
	elif hkind == "sect":
		var sect: Dictionary = db.peek_record("sects", holder)
		if (
			player_standing(db, holder, player) <= float(c.get("hostile_threshold", -30))
			or is_player_at_war_with(db, player, sect)
		):
			return {
				"ok": false,
				"reason": "hostile_or_war",
				"lines": ["You cannot pledge while hostile or at war with the holding sect."]
			}
	if player.linh_thach < amount:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"lines": ["You need %d linh thạch; you have %d." % [amount, player.linh_thach]]
		}
	if MoneyLedger.player_pay(db, player, "", amount, "burn_great_project") < amount:
		return {"ok": false, "reason": "insufficient_stones", "lines": ["Could not debit %d linh thạch." % amount]}
	rec["pool_lt"] = mini(target_cost, pool_lt + amount)
	rec["player_pledged_stage"] = int(rec.get("player_pledged_stage", 0)) + amount
	var pledges: Dictionary = rec.get("pledges_total", {})
	var new_total: int = int(pledges.get(player.id, 0)) + amount
	pledges[player.id] = new_total
	rec["pledges_total"] = pledges
	var patrons: Dictionary = rec.get("patron_ids", {})
	var was_patron: bool = bool(patrons.get(player.id, false))
	var stage_thr: int = int(ceil(float(c.get("patron_threshold_frac", 0.25)) * float(target_cost) - 1e-9))
	if new_total >= int(c.get("patron_lt_abs", 10000)) or int(rec["player_pledged_stage"]) >= stage_thr:
		patrons[player.id] = true
	rec["patron_ids"] = patrons
	var is_patron: bool = bool(patrons.get(player.id, false))
	var newly_patron: bool = is_patron and not was_patron
	var cp_gain: int = 0
	var st_gain: float = 0.0
	if hkind == "sect":
		var sm := SectMembers.new(gd, db)
		var mrec: Dictionary = sm.record(holder, player.id)
		if player.sect_id == holder:
			cp_gain = int(floor(float(amount) * float(c.get("gp_cp_per_lt", 0.5))))
			if cp_gain > 0:
				mrec["contribution"] = int(mrec.get("contribution", 0)) + cp_gain
		if player.gp_st_season != s_idx:
			player.gp_st_season = s_idx
			player.gp_st_raw_used = {}
		var st_unit: int = maxi(1, int(c.get("gp_st_lt_unit", 1000)))
		var st_cap: int = maxi(0, int(c.get("gp_st_cap_season", 10)))
		var used_raw: int = int(player.gp_st_raw_used.get(holder, 0))
		var cur_st: float = float(mrec.get("standing", 0.0))
		if int(mrec.get("gp_patron_season", -999999)) != s_idx:
			mrec["gp_patron_season"] = s_idx
			mrec["gp_patron_lt"] = used_raw * st_unit
			mrec["gp_patron_raw_credited"] = used_raw
			mrec["gp_patron_st_credited"] = float(used_raw) * (1.0 - maxf(0.0, cur_st) / 100.0)
			mrec["gp_patron_base_st"] = cur_st
		var prev_lt: int = maxi(int(mrec.get("gp_patron_lt", 0)), used_raw * st_unit)
		var prev_raw: int = maxi(int(mrec.get("gp_patron_raw_credited", 0)), used_raw)
		var prev_st_credited: float = float(mrec.get("gp_patron_st_credited", 0.0))
		var base_st: float = float(mrec.get("gp_patron_base_st", cur_st))
		var cum_lt: int = prev_lt + amount
		var target_raw: int = mini(st_cap, int(cum_lt / st_unit))
		var delta_raw: int = maxi(0, target_raw - prev_raw)
		if delta_raw > 0:
			var target_total_st: float = float(target_raw) * (1.0 - maxf(0.0, base_st) / 100.0)
			var st_delta: float = maxf(0.0, target_total_st - prev_st_credited)
			var next_st: float = clampf(cur_st + st_delta, -100.0, 100.0)
			st_gain = next_st - cur_st
			mrec["standing"] = next_st
			mrec["gp_patron_st_credited"] = prev_st_credited + st_gain
		mrec["gp_patron_lt"] = cum_lt
		mrec["gp_patron_raw_credited"] = prev_raw + delta_raw
		player.gp_st_raw_used[holder] = prev_raw + delta_raw
		db.put(SectMembers.TABLE, mrec)
	var started_building: bool = false
	var seas_left: int = 0
	if int(rec["pool_lt"]) >= target_cost:
		rec["work_phase"] = _Catalog.PHASE_BUILDING
		seas_left = _work_seasons_for(gd, rec)
		rec["seasons_left"] = seas_left
		started_building = true
	db.put(_Catalog.TABLE, rec)
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"amount": amount,
		"pool_lt": int(rec["pool_lt"]),
		"target_cost": target_cost,
		"rem_lt": maxi(0, target_cost - int(rec["pool_lt"])),
		"cp_gain": cp_gain,
		"st_gain": st_gain,
		"is_patron": is_patron,
		"newly_patron": newly_patron,
		"started_building": started_building,
		"seasons_left": seas_left,
		"lines":
		[
			(
				"Pledged %d linh thạch to %s (%d / %d LT)."
				% [
					amount,
					str(_Catalog.kind_def(gd, str(rec.get("kind", ""))).get("name_en", rec.get("kind", ""))),
					int(rec["pool_lt"]),
					target_cost
				]
			)
		],
	}


## Evaluates Phase-2 Player Own Ground commissioning eligibility (`great-projects.md` Rule 12).
static func check_own_ground_eligibility(
	gd: GameData, db: WorldDB, player: Character, place: Dictionary, sheet: StatSheet = null
) -> Dictionary:
	var c: Dictionary = _Catalog.constants(gd)
	var min_grade: int = int(c.get("abode_min_grade", 4))
	var min_density: float = float(c.get("abode_min_density", 1.5))
	if gd == null or db == null or player == null or place.is_empty():
		return {
			"ok": false,
			"reason": "abode_requirements_not_met",
			"is_sect_seat": false,
			"grade": 0,
			"min_grade": min_grade,
			"density": 0.0,
			"min_density": min_density
		}
	var qi_v: Variant = place.get("qi", null)
	var qi: Dictionary = qi_v as Dictionary if qi_v is Dictionary else {}
	var d4_eff: float = (
		LandQi.effective_base_density(place)
		if (place.has("density") or qi.has("land_density"))
		else 0.0
	)
	var pid: String = str(place.get("id", ""))
	if player.sect_id != "" and str(place.get("sect_id", "")) == player.sect_id:
		var sect: Dictionary = db.peek_record("sects", player.sect_id)
		if (
			not sect.is_empty()
			and str(sect.get("status", "active")) == "active"
			and str(sect.get("hq_place_id", "")) == pid
			and (str(sect.get("leader_id", "")) == player.id or player.sect_rank == "tong_chu")
		):
			return {
				"ok": true,
				"reason": "",
				"is_sect_seat": true,
				"grade": 0,
				"min_grade": min_grade,
				"density": d4_eff,
				"min_density": min_density
			}
	var ab_rec: Dictionary = CaveAbode.home_rec(qi, player.id)
	var is_ab: bool = CaveAbode.is_abode(ab_rec)
	var g: int = CaveAbode.grade_of(ab_rec) if is_ab else 0
	var stacked_d: float = float(
		(
			LandQi
			. stacked_density(
				gd,
				player,
				qi,
				d4_eff,
				0.0,
				sheet.total("home_array_density") if sheet != null else 0.0,
				sheet.total("formation_power_pct") if sheet != null else 0.0,
				db,
				pid,
				LandQi.divine_mult(place)
			)
			. total
		)
	)
	var ok: bool = is_ab and g >= min_grade and stacked_d + 1e-9 >= min_density
	return {
		"ok": ok,
		"reason": "" if ok else "abode_requirements_not_met",
		"is_sect_seat": false,
		"grade": g,
		"min_grade": min_grade,
		"density": stacked_d,
		"min_density": min_density
	}


## Opens a `"stage"`, `"refinement"`, or `"repair"` funding order at [param place_id].
static func start_work_order(
	gd: GameData,
	db: WorldDB,
	player: Character,
	place_id: String,
	work_mode: String,
	kind: String = "",
	year: int = 0,
	season_i: int = 0,
	sheet: StatSheet = null
) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	if not (work_mode in [_Catalog.MODE_STAGE, _Catalog.MODE_REFINEMENT, _Catalog.MODE_REPAIR]):
		return {"ok": false, "reason": "invalid_work_mode", "lines": ["Invalid work mode '%s'." % work_mode]}
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Unknown place '%s'." % place_id]}
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var vid: String = str(prov.get("id", place.get("province_id", "")))
	if vid != "" and _Catalog.has_active_work_in_province(db, vid, place_id):
		return {
			"ok": false,
			"reason": "province_project_busy",
			"lines": ["Another Great Project is already underway in this province."]
		}
	var rec: Dictionary = _Catalog.place_record(db, place_id)
	if not rec.is_empty() and str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_IDLE:
		return {
			"ok": false,
			"reason": "project_already_active",
			"lines": ["This monument already has an active work order."]
		}
	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var hkind: String = _Catalog.holder_kind(holder)
	if hkind == "player":
		if holder != "player:" + player.id:
			return {
				"ok": false, "reason": "not_owner", "lines": ["This monument belongs to another cultivator's estate."]
			}
		if player.location_id != place_id:
			return {"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to direct your monument."]}
	elif hkind == "sect":
		var sect: Dictionary = db.peek_record("sects", holder)
		if (
			player_standing(db, holder, player) <= float(_Catalog.constants(gd).get("hostile_threshold", -30))
			or is_player_at_war_with(db, player, sect)
		):
			return {"ok": false, "reason": "hostile_or_war", "lines": ["Hostile or at war with the holding sect."]}
		if not (
			player.sect_id == holder
			and (player.sect_rank in ["truong_lao", "tong_chu"] or str(sect.get("leader_id", "")) == player.id)
		):
			return {
				"ok": false,
				"reason": "not_authorized",
				"lines": ["Only an Elder or Sect Head of the holding sect may open a monument order."]
			}
	var free_lvl: int = _Catalog.free_level_for(gd, db, place, prov, rec)
	var founding: bool = false
	if work_mode == _Catalog.MODE_STAGE:
		if (
			rec.is_empty()
			or (
				int(rec.get("stage", 0)) == 0
				and str(rec.get("standing_state", _Catalog.STANDING_UNBUILT)) == _Catalog.STANDING_UNBUILT
			)
		):
			if hkind == "player":
				var own_chk: Dictionary = check_own_ground_eligibility(gd, db, player, place, sheet)
				if not bool(own_chk.get("ok", false)):
					return own_chk
			var k_use: String = kind if kind != "" else str(rec.get("kind", ""))
			if k_use == "":
				return {
					"ok": false, "reason": "missing_kind", "lines": ["Specify a Great Project kind to found Stage 1."]
				}
			var host_chk: Dictionary = _Catalog.can_host_project(
				gd, db, place, k_use, true, {"phase2_own_ground": true} if hkind == "player" else {}
			)
			if not bool(host_chk.get("ok", false)):
				return {
					"ok": false,
					"reason": str(host_chk.get("reason", "ineligible_kind")),
					"lines": ["Cannot found '%s' at this place (%s)." % [k_use, str(host_chk.get("reason", ""))]]
				}
			var tc1: int = _Catalog.stage_cost(gd, k_use, 1, free_lvl)
			if rec.is_empty():
				rec = (
					_Catalog
					. make_record(
						place_id,
						int(place.get("continent_id", -1)),
						vid,
						k_use,
						0,
						{
							"standing_state": _Catalog.STANDING_UNBUILT,
							"work_phase": _Catalog.PHASE_FUNDING,
							"work_mode": _Catalog.MODE_STAGE,
							"target_cost": tc1,
							"founder_sect_id": holder if hkind == "sect" else "",
							"owner_player_id": player.id if hkind == "player" else "",
						}
					)
				)
			else:
				rec["kind"] = k_use
				rec["standing_state"] = _Catalog.STANDING_UNBUILT
				_open_funding(rec, _Catalog.MODE_STAGE, tc1)
			founding = true
		else:
			var k_cur: String = str(rec.get("kind", ""))
			if kind != "" and kind != k_cur:
				return {"ok": false, "reason": "kind_mismatch", "lines": ["Place already hosts '%s'." % k_cur]}
			if str(rec.get("standing_state", "")) == _Catalog.STANDING_DAMAGED:
				return {
					"ok": false,
					"reason": "needs_repair",
					"lines": ["Repair the damaged monument before advancing stages."]
				}
			var stg: int = int(rec.get("stage", 0))
			if stg >= _Catalog.stage_count(gd, k_cur):
				return {
					"ok": false,
					"reason": "max_stage_reached",
					"lines": ["All named stages are complete; open a refinement order instead."]
				}
			_open_funding(rec, _Catalog.MODE_STAGE, _Catalog.stage_cost(gd, k_cur, stg + 1, free_lvl))
	elif work_mode == _Catalog.MODE_REFINEMENT:
		if rec.is_empty():
			return {"ok": false, "reason": "no_project", "lines": ["No completed monument here to refine."]}
		var k_ref: String = str(rec.get("kind", ""))
		var n_k_ref: int = _Catalog.stage_count(gd, k_ref)
		if kind != "" and kind != k_ref:
			return {"ok": false, "reason": "kind_mismatch", "lines": ["Place hosts '%s', not '%s'." % [k_ref, kind]]}
		if str(rec.get("standing_state", "")) != _Catalog.STANDING_INTACT or int(rec.get("stage", 0)) < n_k_ref:
			return {
				"ok": false,
				"reason": "not_ready_for_refinement",
				"lines": ["Monument must be complete and intact before refining."]
			}
		_open_funding(
			rec,
			_Catalog.MODE_REFINEMENT,
			_Catalog.stage_cost(gd, k_ref, n_k_ref + int(rec.get("refinement", 0)) + 1, free_lvl)
		)
	elif work_mode == _Catalog.MODE_REPAIR:
		if (
			rec.is_empty()
			or str(rec.get("standing_state", "")) != _Catalog.STANDING_DAMAGED
			or int(rec.get("damaged_stage", 0)) < 1
		):
			return {"ok": false, "reason": "not_damaged", "lines": ["This monument does not require repair."]}
		var k_rep: String = str(rec.get("kind", ""))
		if kind != "" and kind != k_rep:
			return {"ok": false, "reason": "kind_mismatch", "lines": ["Place hosts '%s', not '%s'." % [k_rep, kind]]}
		_open_funding(rec, _Catalog.MODE_REPAIR, repair_cost(gd, k_rep, int(rec.get("damaged_stage", 0)), free_lvl))
	db.put(_Catalog.TABLE, rec)
	if founding:
		_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"work_mode": work_mode,
		"kind": str(rec.get("kind", "")),
		"target_cost": int(rec.get("target_cost", 0)),
		"free_level": free_lvl,
		"lines":
		[
			(
				"Opened %s funding pool for %s (%d linh thạch)."
				% [
					work_mode,
					str(_Catalog.kind_def(gd, str(rec.get("kind", ""))).get("name_en", rec.get("kind", ""))),
					int(rec.get("target_cost", 0))
				]
			)
		],
	}


## Commissions Stage 1 of [param project_kind] on the player's own ground.
static func commission_own_ground(
	gd: GameData,
	db: WorldDB,
	player: Character,
	project_kind: String,
	year: int = 0,
	season_i: int = 0,
	sheet: StatSheet = null
) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "lines": ["No active world."]}
	if player.home_id == "":
		return {
			"ok": false,
			"reason": "abode_requirements_not_met",
			"lines": ["You have no Cave Abode."]
		}
	if player.location_id != player.home_id:
		return {"ok": false, "reason": "away", "lines": ["Return to your Cave Abode to commission a Great Project."]}
	var home: Dictionary = db.get_record("places", player.home_id)
	if home.is_empty():
		return {"ok": false, "reason": "missing_place", "lines": ["Home place not found."]}
	var elig_own: Dictionary = check_own_ground_eligibility(gd, db, player, home, sheet)
	if not bool(elig_own.get("ok", false)):
		return {
			"ok": false,
			"reason": "abode_requirements_not_met",
			"grade": int(elig_own.get("grade", 0)),
			"min_grade": int(elig_own.get("min_grade", 4)),
			"density": float(elig_own.get("density", 0.0)),
			"min_density": float(elig_own.get("min_density", 1.5)),
			"lines":
			[
				(
					"Requires Cave Abode Grade >= %d and active stacked density >= %.1f."
					% [int(elig_own.get("min_grade", 4)), float(elig_own.get("min_density", 1.5))]
				)
			],
		}
	var host_chk: Dictionary = _Catalog.can_host_project(gd, db, home, project_kind, true, {"phase2_own_ground": true})
	if not bool(host_chk.get("ok", false)):
		return {
			"ok": false,
			"reason": str(host_chk.get("reason", "ineligible_kind")),
			"lines": ["Cannot commission '%s' here (%s)." % [project_kind, str(host_chk.get("reason", ""))]]
		}
	var prov: Dictionary = _Catalog.resolve_province(db, home, null)
	var vid: String = str(prov.get("id", home.get("province_id", "")))
	var is_sect_seat: bool = bool(elig_own.get("is_sect_seat", false))
	var existing: Dictionary = _Catalog.place_record(db, player.home_id)
	var rec: Dictionary
	if existing.is_empty():
		rec = (
			_Catalog
			. make_record(
				player.home_id,
				int(home.get("continent_id", -1)),
				vid,
				project_kind,
				0,
				{
					"standing_state": _Catalog.STANDING_UNBUILT,
					"work_phase": _Catalog.PHASE_FUNDING,
					"work_mode": _Catalog.MODE_STAGE,
					"owner_player_id": "" if is_sect_seat else player.id,
					"founder_sect_id": player.sect_id if is_sect_seat else "",
				}
			)
		)
	else:
		rec = existing
		rec["kind"] = project_kind
		rec["standing_state"] = _Catalog.STANDING_UNBUILT
		_open_funding(rec, _Catalog.MODE_STAGE, 0)
		rec["owner_player_id"] = "" if is_sect_seat else player.id
		if is_sect_seat:
			rec["founder_sect_id"] = player.sect_id
	var free_lvl: int = _Catalog.free_level_for(gd, db, home, prov, rec)
	rec["target_cost"] = _Catalog.stage_cost(gd, project_kind, 1, free_lvl)
	db.put(_Catalog.TABLE, rec)
	_emit_chronicle_event(gd, db, rec, "great_project_founded", year, season_i, true)
	return {
		"ok": true,
		"reason": "",
		"place_id": player.home_id,
		"kind": project_kind,
		"holder_id": _Catalog.gp_holder(db, home, prov, rec),
		"target_cost": int(rec["target_cost"]),
		"free_level": free_lvl,
		"lines":
		[
			(
				"Commissioned %s on your own ground (%d linh thạch, free level %d)."
				% [
					str(_Catalog.kind_def(gd, project_kind).get("name_en", project_kind)),
					int(rec["target_cost"]),
					free_lvl
				]
			)
		],
	}


static func _access_result(
	ok: bool,
	fee: int,
	reason: String,
	tier: String,
	holder: String = "",
	hkind: String = "unheld",
	o_dial: int = 0,
	st: float = 0.0,
	cadence: String = ""
) -> Dictionary:
	return {
		"ok": ok,
		"fee": fee,
		"reason": reason,
		"access_tier": tier,
		"holder_id": holder,
		"holder_kind": hkind,
		"open_dial": o_dial,
		"standing": st,
		"cadence": cadence
	}


## Formula F5: evaluates the 4 ordered access gates (`require_complete = false` for partial-stage levers).
static func access_check(
	gd: GameData, db: WorldDB, player: Character, place_or_id: Variant, require_complete: bool = true
) -> Dictionary:
	var place: Dictionary = _Catalog.resolve_place(db, place_or_id)
	if place.is_empty():
		return _access_result(false, 0, "missing_place", "none")
	var rec: Dictionary = _Catalog.place_record(db, str(place.get("id", "")))
	if rec.is_empty():
		return _access_result(false, 0, "no_project", "none")
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = _Catalog.kind_def(gd, kind)
	var cadence: String = str(kd.get("access_cadence", ""))
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var hkind: String = _Catalog.holder_kind(holder)
	var ss: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
	if ss == _Catalog.STANDING_UNPAID:
		return _access_result(
			false,
			0,
			"monument_unpaid",
			"paused",
			holder if require_complete else "",
			hkind if require_complete else "unheld",
			0,
			0.0,
			cadence
		)
	if require_complete:
		var n_k: int = _Catalog.stage_count(gd, kind)
		if ss == _Catalog.STANDING_DAMAGED or _Catalog.effective_stage(rec) < n_k or n_k <= 0:
			return _access_result(false, 0, "monument_incomplete", "locked", holder, hkind, 0, 0.0, cadence)
	elif _Catalog.effective_stage(rec) <= 0:
		return _access_result(false, 0, "monument_unbuilt", "locked", "", "unheld", 0, 0.0, cadence)
	if holder == "":
		return _access_result(true, 0, "", "unheld", "", "unheld", 4, 0.0, cadence)
	if hkind == "player":
		var is_owner: bool = player != null and holder == "player:" + player.id
		return _access_result(
			is_owner,
			0,
			"" if is_owner else "not_owner",
			"own_ground" if is_owner else "refused",
			holder,
			"player",
			4,
			0.0,
			cadence
		)
	var sect: Dictionary = db.peek_record("sects", holder) if db != null else {}
	var o_dial: int = int(Dictionary(sect.get("dials", {})).get("openness", 2))
	var st: float = player_standing(db, holder, player)
	var c: Dictionary = _Catalog.constants(gd)
	if st <= float(c.get("hostile_threshold", -30)) or is_player_at_war_with(db, player, sect):
		return _access_result(false, 0, "hostile_or_war", "refused", holder, "sect", o_dial, st, cadence)
	if (
		player != null
		and player.sect_id != ""
		and (
			player.sect_id == holder
			or (str(sect.get("lord_id", "")) != "" and player.sect_id == str(sect.get("lord_id", "")))
		)
	):
		return _access_result(true, 0, "", "member", holder, "sect", o_dial, st, cadence)
	if player != null and bool(Dictionary(rec.get("patron_ids", {})).get(player.id, false)):
		return _access_result(true, 0, "", "patron", holder, "sect", o_dial, st, cadence)
	if o_dial <= 0:
		return _access_result(false, 0, "sect_closed", "refused", holder, "sect", o_dial, st, cadence)
	if st >= float(c.get("honored_standing", 75)):
		return _access_result(true, 0, "", "honored", holder, "sect", o_dial, st, cadence)
	var fee_base: int = int(kd.get("fee_base", 0))
	if fee_base <= 0:
		return _access_result(true, 0, "", "passive", holder, "sect", o_dial, st, cadence)
	var r_scales: Array = c.get("realm_fee_scale", [1, 5, 30, 150, 750])
	var r_scale: float = float(r_scales[clampi(player.realm_index if player != null else 0, 0, r_scales.size() - 1)])
	var o_mults: Array = c.get("openness_fee_mult", [0.0, 2.0, 1.5, 1.2, 1.0])
	var o_mult: float = float(o_mults[clampi(o_dial, 1, o_mults.size() - 1)])
	var st_mult: float = (
		float(c.get("standing_discount_friendly", 0.5))
		if st >= float(c.get("friendly_standing", 40))
		else (1.0 - float(c.get("standing_slope", 0.002)) * st)
	)
	var fee: int = maxi(1, _Catalog.round_half_up(float(fee_base) * r_scale * o_mult * st_mult))
	return _access_result(true, fee, "", "outsider", holder, "sect", o_dial, st, cadence)


## Toggles an opt-in continuous active-perk access pass for [param player] at [param place_id].
static func toggle_player_access(
	gd: GameData, db: WorldDB, player: Character, place_id: String, enabled: bool, s_idx: int
) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "no_game", "enabled": false, "fee": 0, "lines": ["No active world."]}
	if not enabled:
		player.gp_access_toggles.erase(place_id)
		return {
			"ok": true,
			"reason": "",
			"place_id": place_id,
			"enabled": false,
			"fee": 0,
			"access_tier": "",
			"lines": ["Great Project access pass paused."]
		}
	var chk: Dictionary = access_check(gd, db, player, place_id)
	if not bool(chk.get("ok", false)):
		return {
			"ok": false,
			"reason": str(chk.get("reason", "refused")),
			"place_id": place_id,
			"enabled": false,
			"fee": 0,
			"access_tier": str(chk.get("access_tier", "refused")),
			"lines": ["Access refused (%s)." % str(chk.get("reason", ""))]
		}
	var kind: String = str(_Catalog.place_record(db, place_id).get("kind", ""))
	if not player_present_for_access(player, place_id, kind):
		return {
			"ok": false,
			"reason": "away",
			"place_id": place_id,
			"enabled": false,
			"fee": 0,
			"access_tier": str(chk.get("access_tier", "")),
			"lines": ["You must be at this place (or homed here for abode perks) to enable access."]
		}
	var fee: int = int(chk.get("fee", 0))
	var charged: int = 0
	if fee > 0 and not (player.gp_access_toggles.has(place_id) and int(player.gp_access_toggles[place_id]) == s_idx):
		if player.linh_thach < fee:
			return {
				"ok": false,
				"reason": "insufficient_stones",
				"place_id": place_id,
				"enabled": false,
				"fee": fee,
				"access_tier": str(chk.get("access_tier", "")),
				"lines": ["Access requires %d linh thạch; you have %d." % [fee, player.linh_thach]]
			}
		charged = MoneyLedger.player_pay(db, player, "sect:" + str(chk.get("holder_id", "")), fee, "great_project_fee")
		if charged < fee:
			return {
				"ok": false,
				"reason": "insufficient_stones",
				"place_id": place_id,
				"enabled": false,
				"fee": fee,
				"access_tier": str(chk.get("access_tier", "")),
				"lines": ["Access fee payment failed."]
			}
	player.gp_access_toggles[place_id] = s_idx
	return {
		"ok": true,
		"reason": "",
		"place_id": place_id,
		"enabled": true,
		"fee": charged,
		"access_tier": str(chk.get("access_tier", "")),
		"lines": ["Great Project access enabled%s." % (" (%d linh thạch)" % charged if charged > 0 else " (free)")]
	}


## Processes seasonal/yearly renewal & zero-debt auto-pause for continuous access toggles on [param player].
static func bill_player_access_toggles(
	gd: GameData, db: WorldDB, player: Character, s_idx: int, year_rolled: bool
) -> Array:
	var notices: Array = []
	if gd == null or db == null or player == null or player.gp_access_toggles.is_empty():
		return notices
	var pids: Array = player.gp_access_toggles.keys()
	pids.sort()
	for raw_pid in pids:
		var pid: String = str(raw_pid)
		var rec: Dictionary = _Catalog.place_record(db, pid)
		var kind: String = str(rec.get("kind", ""))
		if rec.is_empty() or kind == "":
			player.gp_access_toggles.erase(pid)
			continue
		var pname: String = str(db.peek_record("places", pid).get("name", pid))
		if not player_present_for_access(player, pid, kind):
			player.gp_access_toggles.erase(pid)
			notices.append("  Great Project access at %s paused: you left the site." % pname)
			continue
		var chk: Dictionary = access_check(gd, db, player, pid)
		if not bool(chk.get("ok", false)):
			player.gp_access_toggles.erase(pid)
			notices.append("  Great Project access at %s paused (%s)." % [pname, str(chk.get("reason", ""))])
			continue
		if (
			(str(chk.get("cadence", "")) == "yearly_array" and not year_rolled)
			or int(player.gp_access_toggles.get(pid, -999)) == s_idx
		):
			continue
		var fee: int = int(chk.get("fee", 0))
		if fee > 0:
			if player.linh_thach < fee:
				player.gp_access_toggles.erase(pid)
				notices.append(
					(
						"  Great Project access at %s paused: insufficient linh thạch (%d needed; zero debt)."
						% [pname, fee]
					)
				)
				continue
			MoneyLedger.player_pay(db, player, "sect:" + str(chk.get("holder_id", "")), fee, "great_project_fee")
		player.gp_access_toggles[pid] = s_idx
	return notices


## Bills Phase-2 Player Own Ground Upkept monuments each season.
static func bill_player_own_ground_upkeep(gd: GameData, db: WorldDB, player: Character) -> Array:
	var notices: Array = []
	if gd == null or db == null or player == null or db.count(_Catalog.TABLE) == 0:
		return notices
	var tho: float = player.linh_can.purity("tho") if player.linh_can != null else 0.0
	for rec_v in _Catalog.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var stg: int = int(rec.get("stage", 0))
		var kind: String = str(rec.get("kind", ""))
		if str(rec.get("owner_player_id", "")) != player.id or stg <= 0 or not _Catalog.is_upkept(gd, kind):
			continue
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		var place: Dictionary = db.peek_record("places", pid)
		if (
			place.is_empty()
			or _Catalog.gp_holder(db, place, _Catalog.resolve_province(db, place, null), rec) != "player:" + player.id
		):
			continue
		if player.home_id != pid:
			if not bool(place.get("hidden", false)):
				rec["pending_upkeep"] = -1
			continue
		var up: int = _Catalog.upkeep_player_ground(gd, kind, stg, int(rec.get("refinement", 0)), tho)
		if up <= 0:
			rec["pending_upkeep"] = 1
		elif player.linh_thach >= up:
			MoneyLedger.player_pay(db, player, "", up, "burn_great_project")
			rec["pending_upkeep"] = 1
		else:
			rec["pending_upkeep"] = -1
			notices.append(
				(
					"  Your %s upkeep (%d linh thạch) went unpaid."
					% [str(_Catalog.kind_def(gd, kind).get("name_en", kind)), up]
				)
			)
	return notices


static func _mark_own_ground_unpaid(gd: GameData, db: WorldDB, owner_id: String, place_id: String) -> void:
	if db == null or owner_id == "" or place_id == "":
		return
	var rec: Dictionary = _Catalog.place_record(db, place_id)
	if (
		not rec.is_empty()
		and str(rec.get("owner_player_id", "")) == owner_id
		and int(rec.get("stage", 0)) >= 1
		and _Catalog.is_upkept(gd, str(rec.get("kind", "")))
		and not bool(db.peek_record("places", place_id).get("hidden", false))
	):
		rec["pending_upkeep"] = -1


## Called when the player leaves [param old_home_id].
static func on_player_leave_home(gd: GameData, db: WorldDB, player: Character, old_home_id: String) -> void:
	if db == null or player == null or old_home_id == "":
		return
	player.gp_access_toggles.erase(old_home_id)
	_mark_own_ground_unpaid(gd, db, player.id, old_home_id)


## Called on player death (`_end_life`; Rule 12).
static func on_player_death(gd: GameData, db: WorldDB, player_id: String, home_id: String) -> void:
	_mark_own_ground_unpaid(gd, db, player_id, home_id)


## Returns the strongest (`min`) setback mitigation multiplier from completed `ho_thanh_dai_tran` in [param province_id].
static func ward_factor_in_province(gd: GameData, db: WorldDB, province_id: String) -> float:
	if gd == null or db == null or province_id == "" or db.count(_Catalog.TABLE) == 0:
		return 1.0
	var n_ward: int = _Catalog.stage_count(gd, "ho_thanh_dai_tran")
	if n_ward <= 0:
		return 1.0
	var c_setback: float = float(
		Dictionary(_Catalog.kind_def(gd, "ho_thanh_dai_tran").get("perk", {})).get("setback_c", 0.50)
	)
	var best: float = 1.0
	for rec_v in db.all(_Catalog.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if str(rec.get("province_id", "")) != province_id or str(rec.get("kind", "")) != "ho_thanh_dai_tran":
			continue
		if str(rec.get("standing_state", "")) != _Catalog.STANDING_INTACT or int(rec.get("stage", 0)) < n_ward:
			continue
		best = minf(best, 1.0 / (1.0 + c_setback * float(1 + maxi(0, int(rec.get("refinement", 0))))))
	return best


## Returns the total effective level of ordinary `warding_wall` buildings in [param province].
static func wall_level_in_province(gd: GameData, province: Dictionary) -> int:
	if gd == null or province.is_empty():
		return 0
	var walls: int = 0
	var bv: Variant = province.get("buildings", null)
	if bv is Array:
		for b_v in bv as Array:
			if b_v is Dictionary and str((b_v as Dictionary).get("kind", "")) == "warding_wall":
				walls += ProvinceBuildings.effective(gd, b_v as Dictionary)
	return walls


## Formula F6: war / beast-tide setback probability.
static func setback_prob(gd: GameData, cause: String, wall_lvl: int, gp_ward_factor: float = 1.0) -> float:
	if gd == null:
		return 0.0
	var c: Dictionary = _Catalog.constants(gd)
	var p_base: float = float(Dictionary(c.get("p_base", {})).get(cause, 0.0))
	if p_base <= 0.0:
		return 0.0
	var wall_mult: float = 1.0 / (1.0 + float(c.get("wall_setback_k", 0.20)) * float(maxi(0, wall_lvl)))
	return clampf(p_base * wall_mult * clampf(gp_ward_factor, 0.0, 1.0), 0.0, 1.0)


## Formula F6: repair cost pre-clamped at `cost_int_guard`.
static func repair_cost(gd: GameData, k: String, damaged_stage: int, free_lvl: int) -> int:
	if gd == null or damaged_stage <= 0:
		return 0
	return _Catalog.clamp_cost_int(
		(
			float(_Catalog.constants(gd).get("repair_frac", 0.5))
			* float(_Catalog.stage_cost(gd, k, damaged_stage, free_lvl))
		),
		_Catalog.cost_int_guard(gd)
	)


## Formula F6: repair duration `max(1, ceil(build_seasons(k, damaged_stage) / 2))`.
static func repair_seasons(gd: GameData, k: String, damaged_stage: int) -> int:
	return (
		1
		if (gd == null or damaged_stage <= 0)
		else maxi(1, int(ceil(float(_Catalog.build_seasons(gd, k, damaged_stage)) * 0.5)))
	)


## Deterministic keyed setback roll (`ADR-0002` Rule 4).
static func roll_setback(
	gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int, season_i: int, roll_override: float = -1.0
) -> bool:
	if gd == null or db == null or rec.is_empty():
		return false
	var vid: String = str(rec.get("province_id", ""))
	var prov: Dictionary = db.peek_record(Provinces.TABLE, vid) if vid != "" else {}
	var p: float = setback_prob(gd, cause, wall_level_in_province(gd, prov), ward_factor_in_province(gd, db, vid))
	if p <= 0.0:
		return false
	var hit: bool
	if roll_override >= 0.0:
		hit = roll_override < p
	elif p >= 1.0:
		hit = true
	else:
		var seed_s: String = str(db.peek_record("world", "w_meta").get("seed", ""))
		var rng := RandomNumberGenerator.new()
		rng.seed = RngUtils.stable_hash(
			(
				"gp_setback:%s:%s:%d:%d:%s"
				% [seed_s, vid, int(rec.get("continent_id", -1)), MapChange.abs_season(year, season_i), cause]
			)
		)
		hit = rng.randf() < p
	return apply_setback(gd, db, rec, cause, year, season_i) if hit else false


## Applies Rule 10 Step A & Step B setback transitions on [param rec].
static func apply_setback(
	gd: GameData, db: WorldDB, rec: Dictionary, cause: String, year: int = 0, season_i: int = 0
) -> bool:
	if gd == null or db == null or rec.is_empty():
		return false
	var stage: int = int(rec.get("stage", 0))
	var wp: String = str(rec.get("work_phase", _Catalog.PHASE_IDLE))
	if stage <= 0 and wp == _Catalog.PHASE_IDLE:
		return false
	var kind: String = str(rec.get("kind", ""))
	var upkept: bool = _Catalog.is_upkept(gd, kind)
	var refinement: int = int(rec.get("refinement", 0))
	var ss: String = str(rec.get("standing_state", _Catalog.STANDING_UNBUILT))
	var standing_altered: bool = false
	if stage >= 1:
		standing_altered = true
		if refinement > 0:
			rec["refinement"] = refinement - 1
		elif upkept:
			var next_s_u: int = stage - 1
			rec["stage"] = maxi(0, next_s_u)
			if next_s_u <= 0:
				rec["standing_state"] = _Catalog.STANDING_UNBUILT
				rec["unpaid_seasons"] = 0
				rec["damaged_stage"] = 0
		elif ss == _Catalog.STANDING_DAMAGED:
			var next_s_p: int = stage - 1
			if next_s_p >= 1:
				rec["stage"] = next_s_p
				rec["damaged_stage"] = next_s_p
				rec["standing_state"] = _Catalog.STANDING_DAMAGED
			else:
				rec["stage"] = 0
				rec["damaged_stage"] = 0
				rec["standing_state"] = _Catalog.STANDING_UNBUILT
		else:
			rec["standing_state"] = _Catalog.STANDING_DAMAGED
			rec["damaged_stage"] = stage
	if wp != _Catalog.PHASE_IDLE:
		if int(rec.get("player_pledged_stage", 0)) <= 0:
			_clear_work_order(rec, true)
		else:
			var place: Dictionary = db.peek_record("places", str(rec.get("place_id", rec.get("id", ""))))
			var free_lvl: int = _Catalog.free_level_for(gd, db, place, _Catalog.resolve_province(db, place, null), rec)
			if int(rec["stage"]) == 0:
				if not standing_altered:
					if wp == _Catalog.PHASE_BUILDING:
						rec["seasons_left"] = int(rec.get("seasons_left", 0)) + 1
				else:
					_retarget_work(
						rec,
						_Catalog.MODE_STAGE,
						_Catalog.stage_cost(gd, kind, 1, free_lvl),
						_Catalog.build_seasons(gd, kind, 1)
					)
			elif standing_altered:
				if str(rec["standing_state"]) == _Catalog.STANDING_DAMAGED:
					var d_stg: int = int(rec.get("damaged_stage", int(rec["stage"])))
					_retarget_work(
						rec,
						_Catalog.MODE_REPAIR,
						repair_cost(gd, kind, d_stg, free_lvl),
						repair_seasons(gd, kind, d_stg),
						wp == _Catalog.PHASE_BUILDING
					)
				else:
					var n_k: int = _Catalog.stage_count(gd, kind)
					var cur_s: int = int(rec["stage"])
					var target_e: int = (n_k + int(rec["refinement"]) + 1) if cur_s >= n_k else (cur_s + 1)
					_retarget_work(
						rec,
						_Catalog.MODE_REFINEMENT if cur_s >= n_k else _Catalog.MODE_STAGE,
						_Catalog.stage_cost(gd, kind, target_e, free_lvl),
						_Catalog.build_seasons(gd, kind, target_e)
					)
	db.put(_Catalog.TABLE, rec)
	_notify_province_changed(gd, db, rec)
	_emit_chronicle_event(gd, db, rec, "great_project_setback", year, season_i, true, {"cause": cause})
	return true


## Queues a province shock (`"beast_tide"`, `"conquest"`, `"war_raid"`) for S6 step 5.
static func enqueue_shock(db: WorldDB, province_id: String, cause: String) -> void:
	if db == null or province_id == "" or cause == "" or db.count(_Catalog.TABLE) == 0:
		return
	var db_id: int = db.get_instance_id()
	var list_v: Variant = pending_shocks.get(db_id, null)
	if list_v is Array:
		(list_v as Array).append({"province_id": province_id, "cause": cause})
	else:
		pending_shocks[db_id] = [{"province_id": province_id, "cause": cause}]


## Rule 11 Conquest & Territory Transfer handler (`AC-GP-18`); returns affected `place_id`s.
static func on_holder_changed(
	gd: GameData,
	db: WorldDB,
	target_id: String,
	old_holder: String,
	new_holder: String,
	is_conquest: bool = false,
	year: int = 0,
	season_i: int = 0
) -> Array:
	var affected: Array = []
	if db == null or target_id == "" or db.count(_Catalog.TABLE) == 0:
		return affected
	var tname: String = db.table_of(target_id)
	var place_set: Dictionary = {}
	if tname == "places":
		place_set[target_id] = true
	elif tname == "regions" or tname == Provinces.TABLE:
		for raw_pid in Array(db.peek_record(tname, target_id).get("places", [])):
			place_set[str(raw_pid)] = true
	if place_set.is_empty():
		return affected
	var shocked_provs: Dictionary = {}
	for rec_v in _Catalog.sorted_records(db):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pid: String = str(rec.get("place_id", rec.get("id", "")))
		if not place_set.has(pid):
			continue
		affected.append(pid)
		if (
			str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_IDLE
			and int(rec.get("player_pledged_stage", 0)) == 0
		):
			_clear_work_order(rec, true)
		else:
			rec.erase("pending_npc_alloc")
		var vid: String = str(rec.get("province_id", ""))
		if is_conquest and vid != "" and not shocked_provs.has(vid):
			shocked_provs[vid] = true
			enqueue_shock(db, vid, "conquest")
		if gd != null:
			_notify_province_changed(gd, db, rec)
	if not affected.is_empty():
		ProvinceBuildings.invalidate_bills(db)
	return affected


## Sparse S6 progression step over `db.table("great_projects")`.
static func season_step(gd: GameData, db: WorldDB, year: int, season_i: int) -> Dictionary:
	var stats := {"processed": 0, "completed": 0, "decayed": 0, "setbacks": 0}
	if gd == null or db == null:
		return stats
	var db_id: int = db.get_instance_id()
	var queued_shocks: Array = []
	if pending_shocks.has(db_id):
		queued_shocks = pending_shocks[db_id] as Array
		pending_shocks.erase(db_id)
	if db.count(_Catalog.TABLE) == 0:
		return stats
	var recs: Array = _Catalog.sorted_records(db)
	var ruin_n: int = int(_Catalog.constants(gd).get("ruin_seasons", 4))
	# 1-2: Apply paid/unpaid upkeep flags and decay at ruin_seasons
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		stats["processed"] = int(stats["processed"]) + 1
		var kind: String = str(rec.get("kind", ""))
		var stg: int = int(rec.get("stage", 0))
		var up_flag: int = int(rec.get("pending_upkeep", 0))
		rec.erase("pending_upkeep")
		if stg <= 0 or not _Catalog.is_upkept(gd, kind):
			continue
		if up_flag == 0 and str(rec.get("owner_player_id", "")) != "":
			var pid_ab: String = str(rec.get("place_id", rec.get("id", "")))
			var pl_ab: Dictionary = db.peek_record("places", pid_ab)
			if not pl_ab.is_empty() and str(pl_ab.get("sect_id", "")) == "" and not bool(pl_ab.get("hidden", false)):
				var owner_rec: Dictionary = db.peek_record("people", str(rec["owner_player_id"]))
				if (
					owner_rec.is_empty()
					or not bool(owner_rec.get("alive", false))
					or str(owner_rec.get("home_id", "")) != pid_ab
				):
					up_flag = -1
		if up_flag > 0:
			var was_unp: bool = (
				str(rec.get("standing_state", "")) == _Catalog.STANDING_UNPAID or int(rec.get("unpaid_seasons", 0)) > 0
			)
			rec["standing_state"] = _Catalog.STANDING_INTACT
			rec["unpaid_seasons"] = 0
			if was_unp:
				_notify_province_changed(gd, db, rec)
		elif up_flag < 0:
			var prev_st: String = str(rec.get("standing_state", ""))
			rec["standing_state"] = _Catalog.STANDING_UNPAID
			rec["unpaid_seasons"] = int(rec.get("unpaid_seasons", 0)) + 1
			if prev_st != _Catalog.STANDING_UNPAID:
				_notify_province_changed(gd, db, rec)
			if int(rec["unpaid_seasons"]) >= ruin_n:
				_apply_unpaid_decay(gd, db, rec, year, season_i)
				stats["decayed"] = int(stats["decayed"]) + 1
	# 3: Apply queued NPC allocations
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var alloc: int = int(rec.get("pending_npc_alloc", 0))
		rec.erase("pending_npc_alloc")
		if (
			alloc <= 0
			or str(rec.get("standing_state", "")) == _Catalog.STANDING_UNPAID
			or str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_FUNDING
		):
			continue
		var tc: int = int(rec.get("target_cost", 0))
		if tc <= 0:
			continue
		rec["pool_lt"] = mini(tc, int(rec.get("pool_lt", 0)) + alloc)
		if int(rec["pool_lt"]) >= tc:
			rec["work_phase"] = _Catalog.PHASE_BUILDING
			rec["seasons_left"] = _work_seasons_for(gd, rec, db)
	# 4: Decrement seasons_left on building orders
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		if (
			str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_BUILDING
			or str(rec.get("standing_state", "")) == _Catalog.STANDING_UNPAID
		):
			continue
		var left: int = int(rec.get("seasons_left", 1)) - 1
		rec["seasons_left"] = maxi(0, left)
		if left <= 0:
			_complete_work(gd, db, rec, year, season_i)
			stats["completed"] = int(stats["completed"]) + 1
	# 5: Deterministic keyed War / Beast Tide setbacks
	var shock_map: Dictionary = {}
	for sh_v in queued_shocks:
		if not (sh_v is Dictionary):
			continue
		var svid: String = str((sh_v as Dictionary).get("province_id", ""))
		var scause: String = str((sh_v as Dictionary).get("cause", ""))
		if svid == "" or scause == "":
			continue
		var arr_v: Variant = shock_map.get(svid, null)
		if arr_v == null:
			shock_map[svid] = [scause]
		elif not (arr_v as Array).has(scause):
			(arr_v as Array).append(scause)
	for rec_v in recs:
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var vid: String = str(rec.get("province_id", ""))
		if vid == "":
			continue
		var causes: Array = (shock_map[vid] as Array).duplicate() if shock_map.has(vid) else []
		if not causes.has("conquest") and not causes.has("war_raid") and is_contested_war_province(db, vid):
			causes.append("war_raid")
		for c_v in causes:
			if roll_setback(gd, db, rec, str(c_v), year, season_i):
				stats["setbacks"] = int(stats["setbacks"]) + 1
	return stats


static func _apply_unpaid_decay(gd: GameData, db: WorldDB, rec: Dictionary, year: int, season_i: int) -> void:
	rec["unpaid_seasons"] = 0
	var kind: String = str(rec.get("kind", ""))
	var n_k: int = _Catalog.stage_count(gd, kind)
	var cur_r: int = int(rec.get("refinement", 0))
	var cur_s: int = int(rec.get("stage", 0))
	var wp: String = str(rec.get("work_phase", _Catalog.PHASE_IDLE))
	var p_pledged: int = int(rec.get("player_pledged_stage", 0))
	var place: Dictionary = db.peek_record("places", str(rec.get("place_id", rec.get("id", ""))))
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	if cur_r > 0 or cur_s >= 1:
		var is_ref: bool = cur_r > 0
		var e_next: int
		if is_ref:
			rec["refinement"] = cur_r - 1
			e_next = n_k + (cur_r - 1) + 1
		else:
			var new_s: int = cur_s - 1
			rec["stage"] = maxi(0, new_s)
			if new_s <= 0:
				rec["standing_state"] = _Catalog.STANDING_UNBUILT
			e_next = maxi(0, new_s) + 1
		if wp != _Catalog.PHASE_IDLE:
			if p_pledged <= 0:
				_clear_work_order(rec, not is_ref)
			else:
				var fl: int = _Catalog.free_level_for(gd, db, place, prov, rec)
				_retarget_work(
					rec,
					_Catalog.MODE_REFINEMENT if is_ref else _Catalog.MODE_STAGE,
					_Catalog.stage_cost(gd, kind, e_next, fl),
					_Catalog.build_seasons(gd, kind, e_next)
				)
	_notify_province_changed(gd, db, rec)
	_emit_chronicle_event(
		gd,
		db,
		rec,
		"great_project_decayed",
		year,
		season_i,
		_record_has_living_player_patron(db, rec) or int(rec["stage"]) == 0
	)


static func _complete_work(gd: GameData, db: WorldDB, rec: Dictionary, year: int, season_i: int) -> void:
	var wm: String = str(rec.get("work_mode", _Catalog.MODE_NONE))
	var kind: String = str(rec.get("kind", ""))
	var n_k: int = _Catalog.stage_count(gd, kind)
	var is_news: bool = _record_has_living_player_patron(db, rec)
	var ev_type: String = ""
	if wm == _Catalog.MODE_STAGE:
		var new_s: int = int(rec.get("stage", 0)) + 1
		rec["stage"] = new_s
		rec["standing_state"] = _Catalog.STANDING_INTACT
		if n_k > 0 and new_s >= n_k:
			rec["completed_year"] = year
			ev_type = "great_project_completed"
			is_news = true
		else:
			ev_type = "great_project_stage"
	elif wm == _Catalog.MODE_REFINEMENT:
		rec["refinement"] = int(rec.get("refinement", 0)) + 1
		ev_type = "great_project_refined"
	elif wm == _Catalog.MODE_REPAIR:
		rec["standing_state"] = _Catalog.STANDING_INTACT
		rec["damaged_stage"] = 0
		ev_type = "great_project_repaired"
	_clear_work_order(rec, false)
	_notify_province_changed(gd, db, rec)
	if ev_type != "":
		_emit_chronicle_event(gd, db, rec, ev_type, year, season_i, is_news)


static func _work_seasons_for(gd: GameData, rec: Dictionary, db: WorldDB = null) -> int:
	var wm: String = str(rec.get("work_mode", _Catalog.MODE_NONE))
	var kind: String = str(rec.get("kind", ""))
	var base_s: int
	if wm == _Catalog.MODE_REPAIR:
		base_s = repair_seasons(gd, kind, maxi(1, int(rec.get("damaged_stage", 1))))
	elif wm == _Catalog.MODE_REFINEMENT:
		base_s = _Catalog.build_seasons(gd, kind, _Catalog.stage_count(gd, kind) + int(rec.get("refinement", 0)) + 1)
	else:
		base_s = _Catalog.build_seasons(gd, kind, int(rec.get("stage", 0)) + 1)
	var era_gp_mult: float = DynamicAgesEngine.active_modifier(db, "great_project_mult", gd) if db != null else 1.0
	if is_equal_approx(era_gp_mult, 1.0):
		return base_s
	return maxi(1, roundi(float(base_s) / era_gp_mult))


static func _notify_province_changed(
	gd: GameData, db: WorldDB, rec: Dictionary, invalidate_all_bills: bool = false
) -> void:
	if db == null or rec.is_empty():
		return
	var kind: String = str(rec.get("kind", ""))
	ProvinceBuildings.on_great_project_changed(
		gd, db, str(rec.get("province_id", "")), kind == "dan_lo" or kind == "tang_kinh_cac", invalidate_all_bills
	)


static func _emit_chronicle_event(
	gd: GameData,
	db: WorldDB,
	rec: Dictionary,
	ev_type: String,
	year: int,
	season_i: int,
	is_news: bool,
	extra_params: Dictionary = {}
) -> String:
	if db == null or rec.is_empty():
		return ""
	var pid: String = str(rec.get("place_id", rec.get("id", "")))
	var place: Dictionary = db.peek_record("places", pid)
	var prov: Dictionary = _Catalog.resolve_province(db, place, null)
	var vid: String = str(rec.get("province_id", prov.get("id", "")))
	var cid: int = int(rec.get("continent_id", -1))
	var kind: String = str(rec.get("kind", ""))
	var kd: Dictionary = _Catalog.kind_def(gd, kind) if gd != null else {}
	var sp: Dictionary = _Catalog.starting_project_entry(gd, cid, kind) if (cid >= 0 and kind != "") else {}
	var proj_name_key: String = "gp.kind.%s.name" % kind if kind != "" else ""
	var custom_vi: String = str(rec.get("custom_name_vi", sp.get("custom_name_vi", ""))).strip_edges()
	var custom_en: String = str(rec.get("custom_name_en", sp.get("custom_name_en", ""))).strip_edges()
	var lore_vi: String = str(rec.get("lore_vi", sp.get("lore_vi", ""))).strip_edges()
	var lore_en: String = str(rec.get("lore_en", sp.get("lore_en", ""))).strip_edges()
	var has_custom: bool = custom_en != "" or custom_vi != ""
	var proj_name: String = (
		custom_vi
		if custom_vi != ""
		else (custom_en if custom_en != "" else str(kd.get("name_vi", kd.get("name_en", kind))))
	)
	var place_name: String = str(place.get("name", pid))
	var holder: String = _Catalog.gp_holder(db, place, prov, rec)
	var hkind: String = _Catalog.holder_kind(holder)
	var holder_name: String = ""
	var people: Array = []
	if hkind == "sect":
		holder_name = str(db.peek_record("sects", holder).get("name", holder))
	elif hkind == "player":
		var opid: String = holder.substr(7)
		holder_name = str(db.peek_record("people", opid).get("name", opid))
		if opid != "":
			people.append(opid)
	var is_patron: bool = _record_has_living_player_patron(db, rec)
	var player_id: String = db.player_id()
	if is_patron and player_id != "" and not people.has(player_id):
		people.append(player_id)
	var n_k: int = _Catalog.stage_count(gd, kind) if gd != null else 0
	var stg: int = int(rec.get("stage", 0))
	var text_key: String = "history." + ev_type
	var text_params := {
		"place_id": pid,
		"place_name": place_name,
		"province_id": vid,
		"continent_id": cid,
		"kind": kind,
		"project_name_key": proj_name_key,
		"project_name": proj_name,
		"custom_name_en": custom_en,
		"custom_name_vi": custom_vi,
		"has_custom_name": has_custom,
		"lore_en": lore_en,
		"lore_vi": lore_vi,
		"holder_id": holder,
		"holder_kind": hkind,
		"holder_name": holder_name,
		"stage": stg,
		"max_stages": n_k,
		"refinement": int(rec.get("refinement", 0)),
		"is_patron": is_patron,
	}
	for ek in extra_params.keys():
		text_params[ek] = extra_params[ek]
	var eid: String = (
		db
		. log_event(
			year,
			season_i,
			ev_type,
			"%s (%s) at %s [Stage %d/%d]." % [ev_type, proj_name, place_name, stg, n_k],
			people,
			[pid] if pid != "" else [],
			[],
			{
				"newsworthy": is_news,
				"news": is_news,
				"text_key": text_key,
				"text_params": text_params,
				"place_id": pid,
				"province_id": vid,
				"continent_id": cid,
				"kind": kind,
				"holder_kind": hkind,
			}
		)
	)
	var ev_rec: Dictionary = db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)
	return eid


static func _record_has_living_player_patron(db: WorldDB, rec: Dictionary) -> bool:
	if db == null or rec.is_empty():
		return false
	var pid: String = db.player_id()
	return pid != "" and bool(Dictionary(rec.get("patron_ids", {})).get(pid, false))


## Pure read-only wrapper for player standing with [param sect_id].
static func player_standing(db: WorldDB, sect_id: String, player: Character) -> float:
	if db == null or sect_id == "" or player == null or player.id == "":
		return 0.0
	var rec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [sect_id, player.id])
	return 0.0 if rec.is_empty() else float(rec.get("standing", 0.0))


## Simulation helper `player_standing_raw` for [GreatProjects].
static func player_standing_raw(db: WorldDB, sect_id: String, player: Character) -> float:
	return player_standing(db, sect_id, player)


## Pure read-only wrapper checking whether [param player]'s sect is at war with [param sect].
static func is_player_at_war_with(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	if db == null or player == null or player.sect_id == "" or sect.is_empty():
		return false
	var psid: String = player.sect_id
	var hsid: String = str(sect.get("id", ""))
	if psid == hsid:
		return false
	if Array(sect.get("wars", [])).has(psid) or str(Dictionary(sect.get("relation", {})).get(psid, "")) == "war":
		return true
	var psect: Dictionary = db.peek_record("sects", psid)
	return (
		not psect.is_empty()
		and (
			Array(psect.get("wars", [])).has(hsid) or str(Dictionary(psect.get("relation", {})).get(hsid, "")) == "war"
		)
	)


## Simulation helper `is_player_at_war_with_raw` for [GreatProjects].
static func is_player_at_war_with_raw(db: WorldDB, player: Character, sect: Dictionary) -> bool:
	return is_player_at_war_with(db, player, sect)


## Pure read-only wrapper checking presence rules for continuous/active perk access.
static func player_present_for_access(player: Character, place_id: String, kind: String) -> bool:
	if player == null:
		return false
	if kind == "tu_linh_dai_tran" or kind == "linh_dien":
		return player.home_id == place_id or (player.home_id == "" and player.location_id == place_id)
	return player.location_id == place_id


## Simulation helper `player_present_for_access_raw` for [GreatProjects].
static func player_present_for_access_raw(player: Character, place_id: String, kind: String) -> bool:
	return player_present_for_access(player, place_id, kind)


## Simulation helper `is_contested_war_province` for [GreatProjects].
static func is_contested_war_province(db: WorldDB, province_id: String) -> bool:
	if db == null or province_id == "":
		return false
	var prov: Dictionary = db.peek_record(Provinces.TABLE, province_id)
	if prov.is_empty():
		return false
	var my_holder: String = _Catalog.region_holder(db, str(prov.get("region_id", "")))
	if my_holder == "":
		return false
	var wars: Array = Array(db.peek_record("sects", my_holder).get("wars", []))
	if wars.is_empty() or not (prov.get("neighbours", null) is Array):
		return false
	for raw_nb in prov["neighbours"] as Array:
		var nb_vid: String = str((raw_nb as Dictionary).get("province", "")) if raw_nb is Dictionary else str(raw_nb)
		if nb_vid == "":
			continue
		var nb_v: Dictionary = db.peek_record(Provinces.TABLE, nb_vid)
		if nb_v.is_empty():
			continue
		var nb_holder: String = _Catalog.region_holder(db, str(nb_v.get("region_id", "")))
		if nb_holder != "" and wars.has(nb_holder):
			return true
	return false


## Pure read-only Earth purity upkeep discount fraction.
static func tho_upkeep_cut(gd: GameData, tho_purity: float) -> float:
	var tho_per: float = (
		float(MapWorks.cfg(gd).get("tho_upkeep_cut_per_purity", 0.004))
		if (gd != null and gd.registry != null and gd.registry.has_file(MapWorks.DATA_FILE))
		else 0.004
	)
	return clampf(tho_purity * tho_per, 0.0, 0.9)


## Pure read-only estimate of seasonal NPC allocation for a sect-held funding pool.
static func estimate_npc_allocation(gd: GameData, db: WorldDB, rec: Dictionary, holder_id: String) -> int:
	if gd == null or db == null or rec.is_empty() or holder_id == "" or _Catalog.holder_kind(holder_id) != "sect":
		return 0
	if (
		str(rec.get("work_phase", _Catalog.PHASE_IDLE)) != _Catalog.PHASE_FUNDING
		or str(rec.get("standing_state", _Catalog.STANDING_UNBUILT)) == _Catalog.STANDING_UNPAID
	):
		return 0
	var rem_lt: int = maxi(0, int(rec.get("target_cost", 0)) - int(rec.get("pool_lt", 0)))
	if rem_lt <= 0:
		return 0
	var pending: int = int(rec.get("pending_npc_alloc", 0))
	if pending > 0:
		return mini(rem_lt, pending)
	var sect: Dictionary = db.peek_record("sects", holder_id)
	if (
		sect.is_empty()
		or str(sect.get("status", "active")) != "active"
		or is_contested_war_province(db, str(rec.get("province_id", "")))
	):
		return 0
	var treas: float = float(sect.get("treasury", 0.0))
	if treas <= 0.0:
		return 0
	return mini(
		rem_lt,
		maxi(
			0,
			int(
				floor(
					(
						maxf(0.0, float(sect.get("income_last", treas * 0.1)))
						* float(_Catalog.constants(gd).get("gp_invest_share", 0.25))
					)
				)
			)
		)
	)
