class_name TalentPlace
extends RefCounted

## Living World Tick Formulas H, the talent and place multiplier on an NPC's stage chance (design/gdd/living-world-tick.md;
## q_i amended 2026-11-24 to Travel & Map Formula B's stacked density, so a sect's buildings speed its members):
## raw_i = root_i · max(q_i, 0.1); s_i = clamp((raw_i / mean_raw)^γ, m_lo, m_hi); m_i = s_i / mean(s).
## root_i is the root curve factor (CultivationRules.curve_factor, read from the record); q_i the stacked density of
## the person's place without personal layers, a sect member's being the seat's. mean_raw and mean(s) are recomputed
## each Spring over living non-beast NPCs and kept in the world record w_talent, so a save resumes with the same means.
## Knobs: world_generation.json tick.talent_gamma, talent_min, talent_max.
##
## Usage:
## [codeblock]
## var cache := {}                                            # place id -> q, one season
## if season == 0: TalentPlace.recompute(gd, db, cache)      # Spring, before the people step
## var m: float = TalentPlace.mult(gd, db, p, cache)          # Formulas A: p_stage = min(m / N_stage, 1)
## [/codeblock]

const RECORD := "w_talent"
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _MAX_CACHE_WORLDS: int = 64
## Per-world cache of each person's n_eff (base elements + innate variants, clamped to n_cap; immutable after birth).
static var _n_eff_cache: Dictionary = {}   # db_id -> {pid: int}
## Per-world slot-indexed n_eff cache (PackedInt32Array, -1 = uncached) aligned to WorldDB._person_slot.
static var _n_eff_slots_cache: Dictionary = {}   # db_id -> PackedInt32Array
## Per-GameData flat curve LUT: gd_id -> {"stride": int, "lut": PackedFloat64Array[(n_cap+1) * realm_count * stride]}
static var _curve_lut_cache: Dictionary = {}
## Per-world place stacked-density cache: db_id -> {place_id: float}, invalidated when ProvinceBuildings.project runs.
static var _place_q_world: Dictionary = {}
## Per-world packed place stacked-density cache for Kernel 5/6: db_id -> {gd_id, n_places, place_to_idx, arr, dirty_pids}.
static var _place_q_arr_world: Dictionary = {}


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_n_eff_cache.erase(db_id)
	_n_eff_slots_cache.erase(db_id)
	_place_q_world.erase(db_id)
	_place_q_arr_world.erase(db_id)


static func _prune_dead_worlds(cache: Dictionary) -> void:
	if cache.size() < _MAX_CACHE_WORLDS:
		return
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= _MAX_CACHE_WORLDS:
		cache.clear()


## Persists an updated slot-indexed n_eff [PackedInt32Array] back into the per-world cache (COW-safe).
static func commit_n_eff_slots(db: WorldDB, slots: PackedInt32Array) -> void:
	if db == null:
		return
	_prune_dead_worlds(_n_eff_slots_cache)
	_n_eff_slots_cache[db.get_instance_id()] = slots


## Evicts cached `n_eff` entries for [param person_ids] in [param db_id].
static func evict_people_from_n_eff_cache(db_id: int, person_ids: Array) -> void:
	var sub: Variant = _n_eff_cache.get(db_id)
	if not (sub is Dictionary):
		return
	var cache: Dictionary = sub as Dictionary
	if cache.is_empty():
		return
	for pid_v in person_ids:
		cache.erase(str(pid_v))


## Invalidates cached stacked place density (`q`) entries for [param place_id] (or all places if empty) in [param db].
static func invalidate_place_q(db: WorldDB, place_id: String = "") -> void:
	var db_id: int = db.get_instance_id()
	if place_id == "":
		_place_q_world.erase(db_id)
		_place_q_arr_world.erase(db_id)
	else:
		var sub: Variant = _place_q_world.get(db_id)
		if sub is Dictionary:
			(sub as Dictionary).erase(place_id)
		var arr_entry: Variant = _place_q_arr_world.get(db_id)
		if arr_entry is Dictionary:
			((arr_entry as Dictionary)["dirty_pids"] as Dictionary)[place_id] = true


static func _compute_place_q_rec(gd: GameData, place: Dictionary) -> float:
	var d4: float = float(place.get("density", 1.0))
	var qi_v: Variant = place.get("qi", null)
	if qi_v is Dictionary and not (qi_v as Dictionary).is_empty():
		return float(LandQi.stacked_density(gd, null, qi_v as Dictionary, d4, 0.0).total)
	return d4


## Returns a cached [PackedFloat64Array] of place stacked densities aligned to [member WorldDB._s2_ctx_place_to_idx],
## refreshing only entries invalidated via [method invalidate_place_q]. Caller must have called [method WorldDB.ensure_people_soa].
static func place_q_packed(gd: GameData, db: WorldDB, q_cache: Dictionary) -> PackedFloat64Array:
	var places_tbl: Dictionary = db.table_view("places")
	var n_places: int = places_tbl.size()
	if n_places == 0:
		return PackedFloat64Array()
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var hit: Variant = _place_q_arr_world.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_same(hd.get("gd"), gd) and int(hd.n_places) == n_places and is_same(hd.place_to_idx, place_to_idx) and is_same(hd.get("q_cache"), q_cache):
			var arr: PackedFloat64Array = hd.arr as PackedFloat64Array
			var dirty: Dictionary = hd.dirty_pids as Dictionary
			if not dirty.is_empty():
				for raw_pid in dirty:
					var dpid: String = str(raw_pid)
					var pidx: int = int(place_to_idx.get(dpid, -1))
					if pidx >= 0 and pidx < n_places:
						var prec: Variant = places_tbl.get(dpid)
						var qf: float = _compute_place_q_rec(gd, prec as Dictionary) if prec is Dictionary else 1.0
						arr[pidx] = qf
						q_cache[dpid] = qf
				dirty.clear()
				hd["arr"] = arr
			return arr
	var arr_new := PackedFloat64Array()
	arr_new.resize(n_places)
	arr_new.fill(1.0)
	for pk in places_tbl:
		var pk_s: String = pk if pk is String else str(pk)
		var pidx_v: Variant = place_to_idx.get(pk_s)
		if pidx_v == null:
			continue
		var pidx: int = int(pidx_v)
		if pidx < 0 or pidx >= n_places:
			continue
		var q_hit: Variant = q_cache.get(pk_s)
		var qf: float
		if q_hit != null:
			qf = float(q_hit)
		else:
			var prec: Variant = places_tbl[pk]
			qf = _compute_place_q_rec(gd, prec as Dictionary) if prec is Dictionary else 1.0
			q_cache[pk_s] = qf
		arr_new[pidx] = qf
	_prune_dead_worlds(_place_q_arr_world)
	_place_q_arr_world[db_id] = {
		"gd": gd,
		"gd_id": gd_id,
		"q_cache": q_cache,
		"n_places": n_places,
		"place_to_idx": place_to_idx,
		"arr": arr_new,
		"dirty_pids": {},
	}
	return arr_new


## Builds a [PackedFloat64Array] of clamped sect-seat densities aligned to [member WorldDB._s2_ctx_sid_to_idx]
## ([code]-1.0[/code] when a sect has no [code]hq_place_id[/code], signaling fallback to [param place_q_arr]).
static func sect_seat_q_packed(db: WorldDB, place_q_arr: PackedFloat64Array) -> PackedFloat64Array:
	var sects_tbl: Dictionary = db.table_view("sects")
	var n_sects: int = sects_tbl.size()
	var out := PackedFloat64Array()
	if n_sects == 0:
		return out
	out.resize(n_sects)
	out.fill(-1.0)
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var n_pl: int = place_q_arr.size()
	for sk in sects_tbl:
		var s_v: Variant = sects_tbl[sk]
		if not (s_v is Dictionary):
			continue
		var seat_v: Variant = (s_v as Dictionary).get("hq_place_id")
		var seat_pid: String = seat_v if seat_v is String else ("" if seat_v == null else str(seat_v))
		if seat_pid == "":
			continue
		var sk_s: String = sk if sk is String else str(sk)
		var s_idx: int = int(sid_to_idx.get(sk_s, -1))
		if s_idx < 0 or s_idx >= n_sects:
			continue
		var seat_pidx: int = int(place_to_idx.get(seat_pid, -1))
		var qf: float = place_q_arr[seat_pidx] if (seat_pidx >= 0 and seat_pidx < n_pl) else 1.0
		out[s_idx] = qf if qf > 0.1 else 0.1
	return out


static func _cfg(gd: GameData) -> Dictionary:
	return gd.world_gen().tick


## The root curve factor of the person record [param p] at its realm and stage (CultivationRules.curve_factor without
## building a Character: n_eff = min(n_cap, base elements + innate variants)).
static func root_factor(gd: GameData, p: Dictionary) -> float:
	var lc: Dictionary = p.get("linh_can", {})
	var n: int = Dictionary(lc.get("elements", {})).size()
	for v in Dictionary(lc.get("variants", {})):
		if str(gd.variant(str(v)).get("origin", "")) == "innate":
			n += 1
	n = mini(int(gd.attributes().linh_can.n_cap), n)
	var groups: Array = gd.realm(int(p.get("realm_index", 0))).stage_curve_groups
	var group: String = str(groups[clampi(int(p.get("stage", 0)), 0, groups.size() - 1)])
	return float(gd.attributes().element_count_curve.get(str(n), {}).get(group, 1.0))


## q_i: the stacked density (Travel & Map Formula B, no personal layers) at [param p]'s place; a sect member reads the
## seat. A place without qi reads its land density, a missing place 1.0 (Edge Cases). [param cache] keeps one value
## per place for the season.
static func place_q(gd: GameData, db: WorldDB, p: Dictionary, cache: Dictionary) -> float:
	var pid: String = str(p.get("location_id", ""))
	var sid: String = str(p.get("sect_id", ""))
	if sid != "" and db.has_record("sects", sid):
		var seat: String = str(db.get_record("sects", sid).get("hq_place_id", ""))
		if seat != "":
			pid = seat
	if cache.has(pid):
		return float(cache[pid])
	var q: float = 1.0
	if pid != "" and db.has_record("places", pid):
		var place: Dictionary = db.get_record("places", pid)
		var d4: float = float(place.get("density", 1.0))
		var qi: Dictionary = place.get("qi", {})
		q = d4 if qi.is_empty() else float(LandQi.stacked_density(gd, null, qi, d4, 0.0).total)
	cache[pid] = q
	return q


## raw_i = root_i · max(q_i, 0.1).
static func raw(gd: GameData, db: WorldDB, p: Dictionary, cache: Dictionary) -> float:
	return root_factor(gd, p) * maxf(place_q(gd, db, p, cache), 0.1)


## s_i for [param raw_i] against [param mean_raw]: clamp((raw / mean_raw)^γ, m_lo, m_hi); 1 when γ is 0.
static func s_of(gd: GameData, raw_i: float, mean_raw: float) -> float:
	var c: Dictionary = _cfg(gd)
	var g: float = float(c.get("talent_gamma", 0.5))
	if g <= 0.0 or mean_raw <= 0.0:
		return 1.0
	return clampf(pow(maxf(raw_i, 1e-9) / mean_raw, g), float(c.get("talent_min", 0.5)), float(c.get("talent_max", 2.0)))


## Builds a season-scoped cache dictionary for [method mult_fast] and [method recompute], hoisting
## all static GameData lookups and sect-seat densities once instead of repeating them 5,000+ times.
## When [param q_cache] is a non-null [Dictionary], reads from and populates it directly; otherwise uses the
## persistent per-world cache (`_place_q_world[db_id]`).
static func season_ctx(gd: GameData, db: WorldDB, q_cache: Variant = null) -> Dictionary:
	var c: Dictionary = _cfg(gd)
	var attr: Dictionary = gd.attributes()
	var n_cap: int = int(attr.linh_can.n_cap)
	var gid: int = gd.get_instance_id()
	var lut_v: Variant = _curve_lut_cache.get(gid)
	var curve_lut: PackedFloat64Array
	var r_count: int = maxi(1, gd.realms().size())
	var stage_stride: int = 4
	for ri in r_count:
		stage_stride = maxi(stage_stride, maxi(gd.stage_count(ri), gd.realm(ri).get("stage_curve_groups", []).size()))
	var innate_vars: Dictionary = {}
	for vdef in gd.variant_defs():
		if str(vdef.get("origin", "")) == "innate":
			innate_vars[str(vdef.id)] = true
	if lut_v is Dictionary and int((lut_v as Dictionary).get("stride", 0)) == stage_stride:
		curve_lut = (lut_v as Dictionary)["lut"] as PackedFloat64Array
	else:
		var elem_curve: Dictionary = attr.element_count_curve
		curve_lut = PackedFloat64Array()
		curve_lut.resize((n_cap + 1) * r_count * stage_stride)
		for ni in n_cap + 1:
			var cn: Dictionary = elem_curve.get(str(ni), {})
			for ri in r_count:
				var groups: Array = Array(gd.realm(ri).get("stage_curve_groups", []))
				var gmax: int = groups.size() - 1
				for si in stage_stride:
					var grp: String = str(groups[mini(si, gmax)]) if gmax >= 0 else ""
					curve_lut[(ni * r_count + ri) * stage_stride + si] = float(cn.get(grp, 1.0)) if grp != "" else 1.0
		_curve_lut_cache[gid] = {"stride": stage_stride, "lut": curve_lut}
	var sect_seat: Dictionary = {}
	for s in db.all("sects"):
		var seat: String = str(s.get("hq_place_id", ""))
		if seat != "":
			sect_seat[str(s.id)] = seat
	var db_id: int = db.get_instance_id()
	db.ensure_person_slots()
	var ne_map: Variant = _n_eff_cache.get(db_id)
	if ne_map == null:
		_prune_dead_worlds(_n_eff_cache)
		ne_map = {}
		_n_eff_cache[db_id] = ne_map
	var ne_slots_v: Variant = _n_eff_slots_cache.get(db_id)
	var ne_slots: PackedInt32Array = ne_slots_v as PackedInt32Array if ne_slots_v is PackedInt32Array else PackedInt32Array()
	var need_slots: int = db.slot_records_view().size()
	if ne_slots.size() < need_slots:
		var old_sz: int = ne_slots.size()
		ne_slots.resize(need_slots)
		for si in range(old_sz, need_slots):
			ne_slots[si] = -1
		_prune_dead_worlds(_n_eff_slots_cache)
		_n_eff_slots_cache[db_id] = ne_slots
	var pq_map: Variant
	if q_cache is Dictionary:
		pq_map = q_cache as Dictionary
	else:
		pq_map = _place_q_world.get(db_id)
		if pq_map == null:
			_prune_dead_worlds(_place_q_world)
			pq_map = {}
			_place_q_world[db_id] = pq_map
	var means: Dictionary = db.get_record("world", RECORD)
	var mean_raw: float = float(means.get("mean_raw", 1.0)) if not means.is_empty() else 1.0
	var mean_s: float = float(means.get("mean_s", 1.0)) if not means.is_empty() else 1.0
	var gamma: float = float(c.get("talent_gamma", 0.5))
	return {
		"gd": gd,
		"db": db,
		"q_cache": pq_map,
		"n_cap": n_cap,
		"r_count": r_count,
		"stage_stride": stage_stride,
		"curve_lut": curve_lut,
		"innate_vars": innate_vars,
		"n_eff_map": ne_map,
		"n_eff_slots": ne_slots,
		"pslot_map": db.person_slots_view(),
		"sect_seat": sect_seat,
		"gamma": gamma,
		"is_sqrt": absf(gamma - 0.5) < 1e-9,
		"m_lo": float(c.get("talent_min", 0.5)),
		"m_hi": float(c.get("talent_max", 2.0)),
		"has_means": not means.is_empty(),
		"mean_raw": mean_raw,
		"inv_mean_raw": 1.0 / mean_raw if mean_raw > 0.0 else 1.0,
		"mean_s": mean_s,
		"inv_mean_s": 1.0 / mean_s if mean_s > 0.0 else 1.0,
	}


static func _root_factor_ctx(ctx: Dictionary, p: Dictionary) -> float:
	var pid: String = str(p.id)
	var ne_map: Dictionary = ctx.n_eff_map
	var nv: Variant = ne_map.get(pid)
	var n: int
	if nv != null:
		n = int(nv)
	else:
		n = 0
		var lc_v: Variant = p.get("linh_can", null)
		if lc_v is Dictionary:
			var lc: Dictionary = lc_v
			var els_v: Variant = lc.get("elements", null)
			if els_v is Dictionary:
				n = (els_v as Dictionary).size()
			var vars_v: Variant = lc.get("variants", null)
			if vars_v is Dictionary and not (vars_v as Dictionary).is_empty():
				var innate: Dictionary = ctx.innate_vars
				for v in (vars_v as Dictionary):
					if innate.has(str(v)):
						n += 1
		var n_cap: int = int(ctx.n_cap)
		if n > n_cap:
			n = n_cap
		ne_map[pid] = n
	var r_idx: int = clampi(int(p.get("realm_index", 0)), 0, maxi(0, int(ctx.r_count) - 1))
	var stride: int = int(ctx.get("stage_stride", 4))
	var st: int = clampi(int(p.get("stage", 0)), 0, stride - 1)
	return (ctx.curve_lut as PackedFloat64Array)[(n * int(ctx.r_count) + r_idx) * stride + st]


static func _place_q_ctx(ctx: Dictionary, p: Dictionary) -> float:
	var sid: String = str(p.get("sect_id", ""))
	var pid: String
	if sid != "":
		var seat: Variant = (ctx.sect_seat as Dictionary).get(sid)
		pid = str(seat) if seat != null else str(p.get("location_id", ""))
	else:
		pid = str(p.get("location_id", ""))
	var cache: Dictionary = ctx.q_cache
	var hit: Variant = cache.get(pid)
	if hit != null:
		return float(hit)
	var q: float = 1.0
	var db: WorldDB = ctx.db
	if pid != "" and db.has_record("places", pid):
		var place: Dictionary = db.get_record("places", pid)
		var d4: float = float(place.get("density", 1.0))
		var qi_v: Variant = place.get("qi", null)
		if qi_v is Dictionary and not (qi_v as Dictionary).is_empty():
			q = float(LandQi.stacked_density(ctx.gd, null, qi_v as Dictionary, d4, 0.0).total)
		else:
			q = d4
	cache[pid] = q
	return q


## Spring: recomputes mean_raw and mean(s) over living non-beast NPCs and stores them in the world record. With no
## such NPC both are 1 (every m_i is 1). Returns {mean_raw, mean_s, n}.
## Optional [param ctx_opt] reuses a prebuilt [method season_ctx] and updates its mean fields in place.
static func recompute(gd: GameData, db: WorldDB, cache: Dictionary, living_list: Variant = null, ctx_opt: Dictionary = {}) -> Dictionary:
	var ctx: Dictionary = ctx_opt if not ctx_opt.is_empty() else season_ctx(gd, db, cache)
	if _WorldSimBackend.is_native_available() and (living_list == null or bool(ctx_opt.get("use_soa_living", false))):
		if db.is_people_soa_current(gd):
			db.ensure_people_soa()
		else:
			db.ensure_people_soa({"gd": gd})
		var place_q_arr: PackedFloat64Array = place_q_packed(gd, db, ctx.q_cache)
		var sect_seat_q_arr: PackedFloat64Array = sect_seat_q_packed(db, place_q_arr)
		var tp_params := {
			"curve_lut": ctx.curve_lut,
			"sect_seat_q": sect_seat_q_arr,
			"place_q": place_q_arr,
			"r_count": int(ctx.r_count),
			"gamma": float(ctx.gamma),
			"m_lo": float(ctx.m_lo),
			"m_hi": float(ctx.m_hi),
		}
		db.fill_talent_place_soa_params(tp_params)
		var tp_res: Dictionary = _WorldSimBackend.recompute_talent_place(tp_params)
		if not tp_res.is_empty():
			var out_n := {
				"id": RECORD,
				"mean_raw": float(tp_res.mean_raw),
				"mean_s": float(tp_res.mean_s),
				"n": int(tp_res.n),
			}
			db.put("world", out_n)
			if not ctx_opt.is_empty():
				ctx["place_q_arr"] = place_q_arr
				ctx["sect_seat_q_arr"] = sect_seat_q_arr
				ctx["has_means"] = true
				ctx["mean_raw"] = float(out_n.mean_raw)
				ctx["inv_mean_raw"] = 1.0 / float(out_n.mean_raw) if float(out_n.mean_raw) > 0.0 else 1.0
				ctx["mean_s"] = float(out_n.mean_s)
				ctx["inv_mean_s"] = 1.0 / float(out_n.mean_s) if float(out_n.mean_s) > 0.0 else 1.0
			return out_n
	var people: Array = living_list if living_list is Array else db.living()
	var n_people: int = people.size()
	var raws := PackedFloat64Array()
	raws.resize(n_people)
	var n: int = 0
	var sum_r: float = 0.0

	var curve_lut: PackedFloat64Array = ctx.curve_lut
	var r_count: int = int(ctx.r_count)
	var stage_stride: int = int(ctx.get("stage_stride", 4))
	var n_cap: int = int(ctx.n_cap)
	var innate: Dictionary = ctx.innate_vars
	var ne_slots: PackedInt32Array = ctx.n_eff_slots
	var ne_slots_sz: int = ne_slots.size()
	var ne_dirty: bool = false
	var pslot_map: Dictionary = ctx.pslot_map
	var q_cache: Dictionary = ctx.q_cache
	var sect_seat: Dictionary = ctx.sect_seat
	var sect_seat_q: Dictionary = {}
	for sid_ss in sect_seat:
		var seat_pid: String = str(sect_seat[sid_ss])
		var qv: Variant = q_cache.get(seat_pid)
		var qf: float
		if qv != null:
			qf = float(qv)
		else:
			qf = 1.0
			if seat_pid != "" and db.has_record("places", seat_pid):
				var spl: Dictionary = db.get_record("places", seat_pid)
				var d4: float = float(spl.get("density", 1.0))
				var qi_v: Variant = spl.get("qi", null)
				qf = float(LandQi.stacked_density(gd, null, qi_v as Dictionary, d4, 0.0).total) if (qi_v is Dictionary and not (qi_v as Dictionary).is_empty()) else d4
			q_cache[seat_pid] = qf
		sect_seat_q[sid_ss] = qf if qf > 0.1 else 0.1

	for p in people:
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var p_slot: int = int(pslot_map.get(p.id, -1))
		var n_eff: int = ne_slots[p_slot] if (p_slot >= 0 and p_slot < ne_slots_sz) else -1
		if n_eff < 0:
			n_eff = 0
			var lc_v: Variant = p.get("linh_can", null)
			if lc_v is Dictionary:
				var els_v: Variant = (lc_v as Dictionary).get("elements", null)
				if els_v is Dictionary:
					n_eff = (els_v as Dictionary).size()
				var vars_v: Variant = (lc_v as Dictionary).get("variants", null)
				if vars_v is Dictionary and not (vars_v as Dictionary).is_empty():
					for vv in (vars_v as Dictionary):
						if innate.has(str(vv)):
							n_eff += 1
			if n_eff > n_cap:
				n_eff = n_cap
			if p_slot >= 0 and p_slot < ne_slots_sz:
				ne_slots[p_slot] = n_eff
				ne_dirty = true
		var r_idx: int = clampi(int(p.get("realm_index", 0)), 0, maxi(0, r_count - 1))
		var st: int = clampi(int(p.get("stage", 0)), 0, stage_stride - 1)
		var root_f: float = curve_lut[(n_eff * r_count + r_idx) * stage_stride + st]
		var sid: String = str(p.get("sect_id", ""))
		var q_clamped: float
		var ssq: Variant = sect_seat_q.get(sid) if sid != "" else null
		if ssq != null:
			q_clamped = float(ssq)
		else:
			var loc_id: String = str(p.get("location_id", ""))
			var q_hit: Variant = q_cache.get(loc_id)
			var qf: float
			if q_hit != null:
				qf = float(q_hit)
			else:
				qf = 1.0
				if loc_id != "" and db.has_record("places", loc_id):
					var place: Dictionary = db.get_record("places", loc_id)
					var d4_r: float = float(place.get("density", 1.0))
					var qi_r: Variant = place.get("qi", null)
					if qi_r is Dictionary and not (qi_r as Dictionary).is_empty():
						qf = float(LandQi.stacked_density(gd, null, qi_r as Dictionary, d4_r, 0.0).total)
					else:
						qf = d4_r
				q_cache[loc_id] = qf
			q_clamped = qf if qf > 0.1 else 0.1
		var rv: float = root_f * q_clamped
		raws[n] = rv
		n += 1
		sum_r += rv

	if ne_dirty:
		_n_eff_slots_cache[db.get_instance_id()] = ne_slots
		ctx["n_eff_slots"] = ne_slots
	ctx["sect_seat_q"] = sect_seat_q

	var out := {"id": RECORD, "mean_raw": 1.0, "mean_s": 1.0, "n": n}
	if n > 0:
		var mean_r: float = sum_r / float(n)
		out.mean_raw = mean_r
		var g: float = float(ctx.gamma)
		var m_lo: float = float(ctx.m_lo)
		var m_hi: float = float(ctx.m_hi)
		var inv_mr: float = 1.0 / mean_r if mean_r > 0.0 else 1.0
		var is_sq: bool = bool(ctx.is_sqrt)
		var sum_s: float = 0.0
		if g <= 0.0 or mean_r <= 0.0:
			sum_s = float(n)
		elif is_sq:
			for i in n:
				sum_s += clampf(sqrt(maxf(raws[i], 1e-9) * inv_mr), m_lo, m_hi)
		else:
			for i in n:
				sum_s += clampf(pow(maxf(raws[i], 1e-9) * inv_mr, g), m_lo, m_hi)
		out.mean_s = maxf(sum_s / float(n), 1e-9)
	db.put("world", out)
	if not ctx_opt.is_empty():
		ctx["has_means"] = true
		ctx["mean_raw"] = float(out.mean_raw)
		ctx["inv_mean_raw"] = 1.0 / float(out.mean_raw) if float(out.mean_raw) > 0.0 else 1.0
		ctx["mean_s"] = float(out.mean_s)
		ctx["inv_mean_s"] = 1.0 / float(out.mean_s) if float(out.mean_s) > 0.0 else 1.0
	return out


## Fast-path m_i using a prebuilt [method season_ctx] (exact same formula as [method mult]).
static func mult_fast(ctx: Dictionary, p: Dictionary) -> float:
	if bool(p.get("is_beast", false)):
		return 1.0
	if not bool(ctx.has_means):
		var m_rec: Dictionary = recompute(ctx.gd, ctx.db, ctx.q_cache)
		ctx["has_means"] = true
		ctx["mean_raw"] = float(m_rec.mean_raw)
		ctx["inv_mean_raw"] = 1.0 / float(m_rec.mean_raw) if float(m_rec.mean_raw) > 0.0 else 1.0
		ctx["mean_s"] = float(m_rec.mean_s)
		ctx["inv_mean_s"] = 1.0 / float(m_rec.mean_s) if float(m_rec.mean_s) > 0.0 else 1.0
	var g: float = float(ctx.gamma)
	var mean_r: float = float(ctx.mean_raw)
	if g <= 0.0 or mean_r <= 0.0:
		return float(ctx.inv_mean_s)
	var raw_i: float = _root_factor_ctx(ctx, p) * maxf(_place_q_ctx(ctx, p), 0.1)
	var ratio: float = maxf(raw_i, 1e-9) * float(ctx.inv_mean_raw)
	var s_i: float = clampf(sqrt(ratio) if bool(ctx.is_sqrt) else pow(ratio, g), float(ctx.m_lo), float(ctx.m_hi))
	return s_i * float(ctx.inv_mean_s)


## m_i for the NPC record [param p]: s_i / mean(s) with this year's means (computed now if the world has none yet);
## 1 for a beast.
static func mult(gd: GameData, db: WorldDB, p: Dictionary, cache: Dictionary) -> float:
	if bool(p.get("is_beast", false)):
		return 1.0
	var means: Dictionary = db.get_record("world", RECORD) if db.has_record("world", RECORD) else recompute(gd, db, cache)
	return s_of(gd, raw(gd, db, p, cache), float(means.mean_raw)) / float(means.mean_s)
