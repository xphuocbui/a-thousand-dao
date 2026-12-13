class_name Travel
extends RefCounted

## Travel along the world's links and continent tile grid (design/gdd/travel-map.md rules 10-12,
## Formulas D-E; design/gdd/talismans.md #18 Rule 5c & Formula F7; user decision 2026-11-20: go to
## any reachable place by the quickest path, part seasons count).
## Supports opt-in departure utility talismans (`use_suc_dia`, `use_an_than`, default OFF):
## Earth-Shrinking (`suc_dia`, `+100` `travel_speed_pct` up to `S_max = 2.0` seasons piecewise via
## `alpha = clampf(rem / dt_boost, 0.0, 1.0)`, refused on Teleport Arrays) computes compressed tile
## durations and stretches FIRST, then Concealment (`an_than`, `0.50x` hazard for stretches `s <= 3`)
## scales Formula E stretch hazards SECOND, and departure `p_keep` RNG rolls execute in fixed order
## `(1) suc_dia -> (2) an_than` via universal multi-stack deduction order (`ADR-0002`, `ADR-0006`).
##
## Usage:
## [codeblock]
## var r: Dictionary = Travel.quickest(db, here_id, dest_id, Travel.speed_factor(gd, sheet.total("travel_speed_pct")))
## var pv: Dictionary = Travel.preview(gd, db, c, sheet, dest_id, "ground", {"use_suc_dia": true, "use_an_than": true})
## var dep: Dictionary = Travel.depart(gd, db, c, sheet, rng, dest_id, "ground", {"use_suc_dia": true, "use_an_than": true})
## [/codeblock]

const RULES_FILE := "travel_rules"
const TALISMAN_CONFIG_FILE := "crafting_talismans"
## Fallback hazard weight applied to stretch/tile routing cost when `safe_roads == true`
## (Council P2-5, Opus P3-4; overridden by `safe_roads_hazard_weight` in `travel_rules.json`).
const SAFE_ROADS_HAZARD_WEIGHT := 6.0

static var _fallback_gd: GameData = null


## Returns the data-driven `safe_roads_hazard_weight` from `travel_rules.json` (fallback 6.0).
static func safe_roads_hazard_weight(gd: GameData = null, rules_override: Dictionary = {}) -> float:
	if not rules_override.is_empty() and rules_override.has("safe_roads_hazard_weight"):
		return maxf(0.0, float(rules_override["safe_roads_hazard_weight"]))
	if gd != null and gd.registry != null and gd.registry.has_file(RULES_FILE):
		var rcfg: Dictionary = gd.file(RULES_FILE)
		if rcfg.has("safe_roads_hazard_weight"):
			return maxf(0.0, float(rcfg["safe_roads_hazard_weight"]))
	return SAFE_ROADS_HAZARD_WEIGHT


## Formula D's speed factor max(f_min, 1 + tsp / 100).
static func speed_factor(gd: GameData, travel_speed_pct: float) -> float:
	return maxf(float(gd.file(RULES_FILE).get("travel_speed_floor", 0.25)), 1.0 + travel_speed_pct / 100.0)


static func _dijkstra_places(
	db: WorldDB,
	from_id: String,
	stop_id: String = "",
	safe_roads: bool = false,
	gd: GameData = null
) -> Dictionary:
	var rcfg: Dictionary = gd.file(RULES_FILE) if gd != null else {}
	var hz_arr: Array = Array(rcfg.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2]))
	var mf_map: Dictionary = Dictionary(rcfg.get("mode_factor", {}))
	var safe_hz_w: float = safe_roads_hazard_weight(gd, rcfg)
	var dist := {from_id: 0.0}
	var time_dist := {from_id: 0.0}
	var prev := {}
	var done := {}
	var hd := PackedFloat64Array([0.0])
	var hseq := PackedInt32Array([0])
	var hid := PackedStringArray([from_id])
	var hsize: int = 1
	var seq_next: int = 1
	var track_prev: bool = stop_id != ""
	while hsize > 0:
		var cur_d: float = hd[0]
		var id: String = hid[0]
		hsize -= 1
		if hsize > 0:
			var ld: float = hd[hsize]
			var ls: int = hseq[hsize]
			var lid: String = hid[hsize]
			var idx: int = 0
			while true:
				var left: int = (idx << 1) + 1
				if left >= hsize:
					break
				var best: int = left
				var right: int = left + 1
				if right < hsize and (hd[right] < hd[left] or (hd[right] == hd[left] and hseq[right] < hseq[left])):
					best = right
				if hd[best] < ld or (hd[best] == ld and hseq[best] < ls):
					hd[idx] = hd[best]
					hseq[idx] = hseq[best]
					hid[idx] = hid[best]
					idx = best
				else:
					break
			hd[idx] = ld
			hseq[idx] = ls
			hid[idx] = lid
		if done.has(id):
			continue
		done[id] = true
		if track_prev and id == stop_id:
			break
		var cur_time: float = float(time_dist.get(id, 0.0))
		var from_pl: Dictionary = db.get_record("places", id)
		var from_danger: int = maxi(1, int(from_pl.get("danger", 1)))
		for l in from_pl.get("links", []):
			var to: String = str(l.to)
			var l_seasons: float = float(l.seasons)
			var edge_w: float = l_seasons
			if safe_roads:
				var l_mode: String = str(l.get("mode", "road"))
				var to_danger: int = maxi(1, int(db.peek_record("places", to).get("danger", from_danger))) if db.has_record("places", to) else from_danger
				var l_danger: int = int(l.get("danger", maxi(from_danger, to_danger)))
				var l_hz: float = (
					float(l["hazard"])
					if l.has("hazard")
					else float(hz_arr[clampi(l_danger - 1, 0, maxi(0, hz_arr.size() - 1))])
				)
				var l_mf: float = float(mf_map.get(l_mode, 0.4 if l_mode == "road" else 1.0))
				edge_w = l_seasons * (1.0 + safe_hz_w * l_hz * l_mf)
			var d: float = cur_d + edge_w
			if not dist.has(to) or d < float(dist[to]) - 1e-9:
				dist[to] = d
				time_dist[to] = cur_time + l_seasons
				if track_prev:
					prev[to] = id
				var s: int = seq_next
				seq_next += 1
				if hsize >= hd.size():
					var nc: int = maxi(16, hd.size() * 2)
					hd.resize(nc)
					hseq.resize(nc)
					hid.resize(nc)
				var pos: int = hsize
				hsize += 1
				while pos > 0:
					var par: int = (pos - 1) >> 1
					if d < hd[par] or (d == hd[par] and s < hseq[par]):
						hd[pos] = hd[par]
						hseq[pos] = hseq[par]
						hid[pos] = hid[par]
						pos = par
					else:
						break
				hd[pos] = d
				hseq[pos] = s
				hid[pos] = to
	return {"dist": dist, "time_dist": time_dist, "prev": prev}


## The quickest (or safest when [param safe_roads] is `true`) path from [param from_id] to [param to_id]
## over the places' links, at speed factor [param f]: `{path, seasons, hops, safe_roads}`; `{}` when unreachable or same place.
static func quickest(
	db: WorldDB, from_id: String, to_id: String, f: float = 1.0, safe_roads: bool = false, gd: GameData = null
) -> Dictionary:
	if from_id == to_id or not db.has_record("places", to_id) or not db.has_record("places", from_id):
		return {}
	var res: Dictionary = _dijkstra_places(db, from_id, to_id, safe_roads, gd)
	var dist: Dictionary = res.dist
	if not dist.has(to_id):
		return {}
	var prev: Dictionary = res.prev
	var path: Array = [to_id]
	while path[0] != from_id:
		path.push_front(prev[path[0]])
	var raw_time: float = float((res.time_dist as Dictionary).get(to_id, dist[to_id]))
	return {
		"path": path,
		"seasons": raw_time / maxf(f, 0.0001),
		"hops": path.size() - 1,
		"safe_roads": safe_roads,
	}


## Single-source Dijkstra from [param from_id] over all places' links at speed factor [param f].
## Returns {place_id: seasons} for every reachable place (including [param from_id]: 0.0),
## matching [method quickest]'s exact edge weights and tie-breaking. Returns {} if [param from_id] is unknown.
static func distances_from(db: WorldDB, from_id: String, f: float = 1.0) -> Dictionary:
	if db == null or from_id == "" or not db.has_record("places", from_id):
		return {}
	var dist: Dictionary = _dijkstra_places(db, from_id).dist
	if f != 1.0:
		var denom: float = maxf(f, 0.0001)
		for k in dist.keys():
			dist[k] = float(dist[k]) / denom
	return dist


## Seasons a trip of [param t] seasons spends (at least one), and the share u of the last season spent travelling.
static func split(t: float) -> Dictionary:
	var n: int = maxi(1, int(ceil(t - 1e-9)))
	return {"seasons": n, "last_share": clampf(t - float(n - 1), 0.0, 1.0)}


## Relocates every living Spirit Beast owned by [param c] to `c.location_id` via [method WorldDB.put]
## (Spirit Beasts Rule 6, `AC-SB-22`). Dead or unowned beasts are never relocated. Returns relocated beast IDs.
static func relocate_owned_beasts(db: WorldDB, c: Character) -> Array:
	var moved: Array = []
	if db == null or c == null or c.beasts.is_empty():
		return moved
	for raw_id in c.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.get_record("people", bid)
		if (
			rec.is_empty()
			or not bool(rec.get("alive", false))
			or not bool(rec.get("is_beast", false))
			or str(rec.get("owner_id", "")) != c.id
		):
			continue
		if str(rec.get("location_id", "")) != c.location_id:
			db.sync_purse(bid)
			rec["location_id"] = c.location_id
			db.put("people", rec)
		moved.append(bid)
	return moved


# --- Talismans (#18 F7): Opt-In Departure Utilities (`suc_dia` & `an_than`) -----------------------


static func _talisman_err(code: String, reason: String) -> Dictionary:
	return {"ok": false, "code": code, "reason": reason, "use_suc_dia": false, "use_an_than": false}


## Validates opt-in travel departure talisman options (`{use_suc_dia: bool, use_an_than: bool}`,
## default both `false`). Enforces max `1` `suc_dia` + max `1` `an_than` per departure, refuses
## `use_suc_dia == true` on Teleport Array routes (`code: "teleport_forbidden"`), and verifies
## ownership when [param db] and [param c] are provided (fixed-tier utilities are exempt from the
## combat `tier <= realm_index` gate). Pure (0 WorldDB writes, 0 RNG draws).
static func validate_talisman_opts(
	_gd: GameData, db: WorldDB, c: Character, talisman_opts: Dictionary = {}, is_teleport: bool = false
) -> Dictionary:
	var sd_count: int = int(talisman_opts.get("suc_dia_count", 0))
	var at_count: int = int(talisman_opts.get("an_than_count", 0))
	if talisman_opts.has("talismans") and talisman_opts["talismans"] is Array:
		for raw_t in talisman_opts["talismans"] as Array:
			var tid: String = str(raw_t)
			if tid == "suc_dia":
				sd_count += 1
			elif tid == "an_than":
				at_count += 1
	var use_sd: bool = bool(talisman_opts.get("use_suc_dia", false)) or sd_count > 0
	var use_at: bool = bool(talisman_opts.get("use_an_than", false)) or at_count > 0
	if sd_count > 1 or at_count > 1:
		return _talisman_err(
			"max_one_per_departure",
			"At most 1 Earth-Shrinking (suc_dia) and 1 Concealment (an_than) talisman may be armed per departure."
		)
	if is_teleport and use_sd:
		return _talisman_err(
			"teleport_forbidden", "Earth-Shrinking Talisman (suc_dia) cannot be used on Teleport Array routes."
		)
	if db != null and c != null:
		if use_sd and Talismans.owned_talisman_qty(db, c.id, "suc_dia") <= 0:
			return _talisman_err("none_held", "No Earth-Shrinking Talisman (suc_dia) held.")
		if use_at and Talismans.owned_talisman_qty(db, c.id, "an_than") <= 0:
			return _talisman_err("none_held", "No Concealment Talisman (an_than) held.")
	return {"ok": true, "code": "", "reason": "", "use_suc_dia": use_sd, "use_an_than": use_at}


static func _talisman_travel_knobs(gd: GameData) -> Dictionary:
	var cfg: Dictionary = (
		gd.file(TALISMAN_CONFIG_FILE) if (gd != null and gd.registry.has_file(TALISMAN_CONFIG_FILE)) else {}
	)
	var sd_us: Dictionary = Dictionary(Talismans.def_of(gd, "suc_dia").get("utility_spec", {}))
	var at_us: Dictionary = Dictionary(Talismans.def_of(gd, "an_than").get("utility_spec", {}))
	return {
		"suc_dia_pct": float(sd_us.get("travel_speed_pct", cfg.get("suc_dia_travel_speed_pct", 100.0))),
		"suc_dia_max_seasons": float(sd_us.get("travel_max_seasons", cfg.get("suc_dia_max_seasons", 2.0))),
		"conceal_mult": float(at_us.get("travel_hazard_mult", cfg.get("conceal_hazard_mult", 0.5))),
		"conceal_max_seasons": int(at_us.get("travel_max_seasons", cfg.get("conceal_max_seasons", 3))),
	}


static func _mode_speed_default(gd: GameData, mode: String, fly_speed: float = 0.0) -> float:
	var sp: Dictionary = gd.file(RULES_FILE).get("speed", {}) if gd != null else {}
	match mode:
		"road":
			return float(sp.get("road", 54.0))
		"sea":
			return float(sp.get("sea", 90.0))
		"river_down":
			return float(sp.get("river_down", 80.0))
		"river", "river_up":
			return float(sp.get("river_up", 45.0))
		"flight":
			return fly_speed if fly_speed > 0.0 else float(Dictionary(sp.get("flight", {})).get("truc_co", 135.0))
		_:
			return float(sp.get("wilderness", 18.0))


## Applies Concealment Talisman (`an_than`) F7 hazard multiplier (`0.50x` for stretches `s <= 3`,
## `1.0x` for `s >= 4`) to an array of Formula E stretch dictionaries. Pure (0 mutations, 0 RNG).
static func apply_an_than_to_stretches(gd: GameData, raw_stretches: Array, use_an_than: bool) -> Dictionary:
	var knobs: Dictionary = _talisman_travel_knobs(gd)
	var c_mult: float = float(knobs.conceal_mult)
	var c_max: int = int(knobs.conceal_max_seasons)
	var out: Array = []
	for i in raw_stretches.size():
		var st: Dictionary = (raw_stretches[i] as Dictionary).duplicate(true)
		var stretch_num: int = int(st.get("stretch", int(st.get("season", i)) + 1))
		var base_h: float = float(st.get("hazard_base", st.get("hazard", 0.0)))
		if base_h <= 0.0 and st.has("chance"):
			base_h = -log(1.0 - clampf(float(st.chance), 0.0, 0.999999999))
		var mult_s: float = c_mult if (use_an_than and stretch_num <= c_max) else 1.0
		var eff_h: float = base_h * mult_s
		st["season"] = int(st.get("season", i))
		st["stretch"] = stretch_num
		st["hazard_base"] = base_h
		st["hazard"] = eff_h
		st["conceal_mult"] = mult_s
		st["baseline_chance"] = 1.0 - exp(-base_h)
		st["chance"] = 1.0 - exp(-eff_h)
		out.append(st)
	return {"stretches": out, "an_than_truncated": use_an_than and out.size() > c_max}


static func _push_seg(
	segments: Array,
	by_mode: Dictionary,
	tile_coord: Variant,
	idx: int,
	mode: String,
	dt: float,
	step_len: float,
	danger: int,
	tile_h: float,
	mode_m: float,
	boosted: bool,
	frac: float,
	v_eff: float
) -> float:
	(
		segments
		. append(
			{
				"tile": tile_coord,
				"tile_index": idx,
				"mode": mode,
				"dt": dt,
				"step": step_len,
				"danger": danger,
				"hazard": tile_h,
				"mode_factor": mode_m,
				"boosted": boosted,
				"fraction": frac,
				"v_eff": v_eff,
			}
		)
	)
	by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt
	return dt


## Evaluates Talismans Formula F7 over an ordered array of route tile steps (`tiles`).
## Executes the exact piecewise `suc_dia` tile loop (`alpha = clampf(rem / dt_boost, 0.0, 1.0)`)
## FIRST (Formula D), then computes compressed Formula E stretches and applies `an_than` (`0.50x`
## on stretches `s <= 3`, `1.0x` on `s >= 4`) SECOND. Tracks boosted vs. unboosted flight drain
## before and after the `S_max` cutoff. Pure (0 WorldDB writes, 0 RNG draws).
static func plan_tiles(
	gd: GameData,
	tiles: Array,
	travel_speed_pct: float = 0.0,
	talisman_opts: Dictionary = {},
	extra_opts: Dictionary = {}
) -> Dictionary:
	var is_tp: bool = bool(extra_opts.get("is_teleport", talisman_opts.get("is_teleport", false)))
	var val: Dictionary = validate_talisman_opts(gd, null, null, talisman_opts, is_tp)
	if not bool(val.ok):
		return val
	var use_sd: bool = bool(val.use_suc_dia)
	var use_at: bool = bool(val.use_an_than)
	var knobs: Dictionary = _talisman_travel_knobs(gd)
	var s_max: float = float(knobs.suc_dia_max_seasons)
	var c_mult: float = float(knobs.conceal_mult)
	var c_max: int = int(knobs.conceal_max_seasons)
	var rcfg: Dictionary = gd.file(RULES_FILE) if gd != null else {}
	var hz: Array = rcfg.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var mf: Dictionary = rcfg.get("mode_factor", {})
	var f_drain: float = float(rcfg.get("flight_drain_per_season", 0.6))
	var f_base: float = speed_factor(gd, travel_speed_pct)
	var f_boost: float = speed_factor(gd, travel_speed_pct + float(knobs.suc_dia_pct))
	var src_f: float = maxf(0.0001, float(extra_opts.get("source_speed_factor", f_base)))
	var fly_speed_opt: float = float(extra_opts.get("fly_speed", 0.0))

	# Step 1: Formula D + F7 piecewise suc_dia loop FIRST
	var segments: Array = []
	var by_mode := {}
	var baseline_seasons: float = 0.0
	var total_seasons: float = 0.0
	var cum_boost: float = 0.0
	var capped: bool = false
	var suc_dia_truncated: bool = false
	var split_tile_index: int = -1
	var split_tile_number: int = -1
	var split_alpha: float = 0.0

	for idx in tiles.size():
		var t: Dictionary = tiles[idx] as Dictionary
		var mode: String = str(t.get("mode", "wilderness"))
		var step_len: float = float(t.get("step", 1.0))
		var danger: int = int(t.get("danger", 1))
		var tile_coord: Variant = t.get("tile", Vector2i(idx, 0))
		var tile_h: float = float(t.hazard) if t.has("hazard") else float(hz[clampi(danger - 1, 0, hz.size() - 1)])
		var mode_m: float = float(t.mode_factor) if t.has("mode_factor") else float(mf.get(mode, 1.0))
		var dt_base: float
		var dt_boost: float
		var v_base_mode: float
		if t.has("c") or t.has("v_mode"):
			var c_t: float = float(t.get("c", 1.0))
			v_base_mode = maxf(0.0001, float(t.get("v_mode", _mode_speed_default(gd, mode, fly_speed_opt))))
			dt_base = (step_len * c_t) / (v_base_mode * f_base)
			dt_boost = (step_len * c_t) / (v_base_mode * f_boost)
		else:
			var raw_dt: float = maxf(0.0, float(t.get("dt", t.get("seasons", 0.0))))
			dt_base = raw_dt * (src_f / f_base)
			dt_boost = raw_dt * (src_f / f_boost)
			v_base_mode = _mode_speed_default(gd, mode, fly_speed_opt)
		baseline_seasons += dt_base

		if not use_sd or capped:
			total_seasons += _push_seg(
				segments,
				by_mode,
				tile_coord,
				idx,
				mode,
				dt_base,
				step_len,
				danger,
				tile_h,
				mode_m,
				false,
				1.0,
				v_base_mode * f_base
			)
		elif cum_boost + dt_boost <= s_max + 1e-12:
			cum_boost += dt_boost
			total_seasons += _push_seg(
				segments,
				by_mode,
				tile_coord,
				idx,
				mode,
				dt_boost,
				step_len,
				danger,
				tile_h,
				mode_m,
				true,
				1.0,
				v_base_mode * f_boost
			)
		else:
			capped = true
			suc_dia_truncated = true
			var rem: float = maxf(0.0, s_max - cum_boost)
			var alpha: float = clampf(rem / dt_boost, 0.0, 1.0) if dt_boost > 0.0 else 0.0
			split_tile_index = idx
			split_tile_number = idx + 1
			split_alpha = alpha
			if alpha > 1e-12:
				cum_boost += rem
				total_seasons += _push_seg(
					segments,
					by_mode,
					tile_coord,
					idx,
					mode,
					rem,
					step_len * alpha,
					danger,
					tile_h,
					mode_m,
					true,
					alpha,
					v_base_mode * f_boost
				)
			var rem_frac: float = 1.0 - alpha
			if rem_frac > 1e-12:
				total_seasons += _push_seg(
					segments,
					by_mode,
					tile_coord,
					idx,
					mode,
					rem_frac * dt_base,
					step_len * rem_frac,
					danger,
					tile_h,
					mode_m,
					false,
					rem_frac,
					v_base_mode * f_base
				)

	# Step 2: Formula E stretch hazard loop SECOND over compressed segments (an_than s <= 3 -> 0.50x)
	var stretches: Array = []
	var acc: float = 0.0
	var cur := {"season": 0, "sum": 0.0, "weight": {}, "best": {}}
	for seg in segments:
		var dt_rem: float = float(seg.dt)
		while dt_rem > 1e-12:
			var room: float = float(int(cur.season) + 1) - acc
			if room <= 1e-9:
				if not cur.best.is_empty():
					stretches.append(_close_stretch(cur, use_at, c_mult, c_max))
				cur = {"season": int(cur.season) + 1, "sum": 0.0, "weight": {}, "best": {}}
				continue
			var take: float = minf(dt_rem, room)
			cur.sum += float(seg.hazard) * float(seg.mode_factor) * take
			var key: String = "%s|%d" % [str(seg.mode), int(seg.danger)]
			cur.weight[key] = float(cur.weight.get(key, 0.0)) + take
			if float(cur.weight[key]) >= float(cur.best.get("w", -1.0)):
				cur.best = {"w": cur.weight[key], "tile": seg.tile, "mode": str(seg.mode), "danger": int(seg.danger)}
			acc += take
			dt_rem -= take
			if acc >= float(int(cur.season) + 1) - 1e-9 and dt_rem > 1e-12:
				stretches.append(_close_stretch(cur, use_at, c_mult, c_max))
				cur = {"season": int(cur.season) + 1, "sum": 0.0, "weight": {}, "best": {}}
	if not cur.best.is_empty():
		stretches.append(_close_stretch(cur, use_at, c_mult, c_max))

	# Step 3: Piecewise flight drain (boosted v_fly_eff before cutoff, unboosted after cutoff)
	var sp_info: Dictionary = split(total_seasons)
	var last_start: float = float(maxi(0, int(sp_info.seasons) - 1))
	var t_cursor: float = 0.0
	var last_season_flight_drain: float = 0.0
	var flight_drain_boosted: float = 0.0
	var flight_drain_unboosted: float = 0.0
	var has_flight: bool = false
	for seg in segments:
		var dt_s: float = float(seg.dt)
		var t_next: float = t_cursor + dt_s
		if str(seg.mode) == "flight":
			has_flight = true
			if bool(seg.boosted):
				flight_drain_boosted += f_drain * dt_s
			else:
				flight_drain_unboosted += f_drain * dt_s
			last_season_flight_drain += f_drain * maxf(0.0, minf(t_next, total_seasons) - maxf(t_cursor, last_start))
		t_cursor = t_next

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"seasons": total_seasons,
		"baseline_seasons": baseline_seasons,
		"seasons_saved": maxf(0.0, baseline_seasons - total_seasons),
		"split": sp_info,
		"steps": segments,
		"by_mode": by_mode,
		"stretches": stretches,
		"use_suc_dia": use_sd,
		"use_an_than": use_at,
		"suc_dia_truncated": suc_dia_truncated,
		"an_than_truncated": use_at and stretches.size() > c_max,
		"split_tile_index": split_tile_index,
		"split_tile_number": split_tile_number,
		"split_alpha": split_alpha,
		"has_flight": has_flight,
		"flight_drain_boosted": flight_drain_boosted,
		"flight_drain_unboosted": flight_drain_unboosted,
		"flight_pool_arrive": clampf(1.0 - last_season_flight_drain, 0.0, 1.0) if has_flight else 1.0,
		"f_base": f_base,
		"f_boost": f_boost,
		"is_teleport": false,
	}


static func _close_stretch(cur: Dictionary, use_at: bool, c_mult: float, c_max: int) -> Dictionary:
	var s_idx: int = int(cur.season)
	var stretch_num: int = s_idx + 1
	var raw_h: float = float(cur.sum)
	var mult_s: float = c_mult if (use_at and stretch_num <= c_max) else 1.0
	var eff_h: float = raw_h * mult_s
	return {
		"season": s_idx,
		"stretch": stretch_num,
		"hazard_base": raw_h,
		"hazard": eff_h,
		"conceal_mult": mult_s,
		"baseline_chance": 1.0 - exp(-raw_h),
		"chance": 1.0 - exp(-eff_h),
		"tile": cur.best.tile,
		"mode": str(cur.best.mode),
		"danger": int(cur.best.danger),
	}


static func _quickest_legs(db: WorldDB, path: Array, safe_roads: bool = false, gd: GameData = null) -> Array:
	var rcfg: Dictionary = gd.file(RULES_FILE) if gd != null else {}
	var hz_arr: Array = Array(rcfg.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2]))
	var mf_map: Dictionary = Dictionary(rcfg.get("mode_factor", {}))
	var safe_hz_w: float = safe_roads_hazard_weight(gd, rcfg)
	var legs: Array = []
	for i in range(path.size() - 1):
		var a_id: String = str(path[i])
		var b_id: String = str(path[i + 1])
		var a_pl: Dictionary = db.get_record("places", a_id)
		var b_pl: Dictionary = db.get_record("places", b_id)
		var def_danger: int = maxi(1, maxi(int(a_pl.get("danger", 1)), int(b_pl.get("danger", 1))))
		var best_score: float = INF
		var best_t: float = 1.0
		var best_mode: String = "road"
		var best_danger: int = def_danger
		var best_hz: float = -1.0
		var found: bool = false
		for l in a_pl.get("links", []):
			if str(l.to) == b_id:
				var lt: float = float(l.seasons)
				var lm: String = str(l.get("mode", "road"))
				var ld: int = int(l.get("danger", def_danger))
				var lh: float = (
					float(l["hazard"])
					if l.has("hazard")
					else float(hz_arr[clampi(ld - 1, 0, maxi(0, hz_arr.size() - 1))])
				)
				var score: float = (
					lt * (1.0 + safe_hz_w * lh * float(mf_map.get(lm, 0.4 if lm == "road" else 1.0)))
					if safe_roads
					else lt
				)
				if not found or score < best_score:
					best_score = score
					best_t = lt
					best_mode = lm
					best_danger = ld
					best_hz = float(l["hazard"]) if l.has("hazard") else -1.0
					found = true
		var leg_rec := {
			"from": a_id,
			"to": b_id,
			"mode": best_mode,
			"dt": best_t,
			"danger": best_danger,
			"tile": Vector2i(i, 0),
		}
		if best_hz >= 0.0:
			leg_rec["hazard"] = best_hz
		legs.append(leg_rec)
	return legs


static func _grid_trip_safe_roads(tg: TravelGrid, a: Vector2i, b: Vector2i, f: float) -> Dictionary:
	return tg.trip_safe_roads(a, b, f)


## Arrival leftover-season cultivation efficiency at [param dest_id], applying `thien_the`
## Lantern Sky-Bridge Waystation bonus (`1 + A_cap(M=0.20, c_a=0.5) < 1.20`).
static func arrival_cultivation_efficiency(gd: GameData, db: WorldDB, dest_id: String) -> float:
	var eta_base: float = clampf(float(gd.file(RULES_FILE).get("partial_season_efficiency", 1.0)), 0.0, 1.0)
	if db == null or dest_id == "" or db.count(GreatProjects.TABLE) == 0:
		return eta_base
	return eta_base * float(GreatProjects.travel_arrival_eta_mult(gd, db, dest_id).mult)


## Applies `thien_the` (mountain/karst/highland/gorge `c_t` & province hazard `h[d_t]`) and `hai_de`
## (coastal/river port route time & storm hazard) Great Project modifiers to a tile step array
## before Formula E stretches are computed (`great-projects.md` Rule 3, F4).
static func apply_great_project_steps(
	gd: GameData, db: WorldDB, steps: Array, how: String, from_place: Dictionary = {}, dest_place: Dictionary = {}
) -> Array:
	if gd == null or db == null or steps.is_empty() or db.count(GreatProjects.TABLE) == 0:
		return steps
	var gp_maps: Dictionary = GreatProjects.travel_modifier_maps(gd, db)
	var by_prov: Dictionary = gp_maps.by_prov
	var by_reg: Dictionary = gp_maps.by_reg
	if by_prov.is_empty() and by_reg.is_empty():
		return steps
	var tg: TravelGrid = TravelGrid.of(gd)
	var has_grid: bool = tg != null and tg.errors.is_empty()
	var legend: Dictionary = gd.file(ContinentData.DATA_FILE).get("legend", {}).get("biome_ids", {}) if has_grid else {}
	var cid_to_rid := {}
	if has_grid:
		for r_rec in db.all("regions"):
			var rcid: int = int((r_rec as Dictionary).get("continent_id", -1))
			if rcid >= 0:
				cid_to_rid[rcid] = str((r_rec as Dictionary).get("id", ""))
	var end_provs: Array[String] = []
	for ep in [from_place, dest_place]:
		var epid: String = str(ep.get("province_id", ""))
		if epid != "" and not end_provs.has(epid):
			end_provs.append(epid)
	var hz_arr: Array = gd.file(RULES_FILE).get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var out: Array = []
	out.resize(steps.size())
	for idx in steps.size():
		var st: Dictionary = (steps[idx] as Dictionary).duplicate()
		var mode: String = str(st.get("mode", "wilderness"))
		var is_water: bool = mode == "sea" or mode == "river" or mode == "lane"
		var dt_v: float = float(st.get("dt", 0.0))
		var hz_v: float = float(st.get("hazard", -1.0))
		var t_coord: Variant = st.get("tile", null)
		var mod_entry: Dictionary = {}
		var biome_name: String = str(st.get("biome", ""))
		var step_vid: String = str(st.get("province_id", ""))
		if step_vid != "" and by_prov.has(step_vid):
			mod_entry = by_prov[step_vid]
		elif has_grid and t_coord is Vector2i:
			var tv: Vector2i = t_coord as Vector2i
			if biome_name == "":
				biome_name = str(legend.get(str(tg.biome_at(tv)), "")).to_lower().replace(" ", "_")
			var rid_s: String = str(cid_to_rid.get(tg.region_at(tv), ""))
			if rid_s != "" and by_reg.has(rid_s):
				mod_entry = by_reg[rid_s]
		var port_t: float = float(mod_entry.get("port_time_mult", 1.0))
		var port_h: float = float(mod_entry.get("port_hazard_mult", 1.0))
		if is_water:
			for epv in end_provs:
				if by_prov.has(epv):
					var em: Dictionary = by_prov[epv]
					port_t = minf(port_t, float(em.get("port_time_mult", 1.0)))
					port_h = minf(port_h, float(em.get("port_hazard_mult", 1.0)))
		if how != "flight":
			if (mode == "wilderness" or mode == "road") and GreatProjects.is_mountain_biome(biome_name):
				var tm_m: float = float(mod_entry.get("terrain_mult", 1.0))
				if tm_m < 1.0:
					dt_v *= tm_m
			elif is_water and port_t < 1.0:
				dt_v *= port_t
		var hz_mult: float = (
			minf(float(mod_entry.get("hazard_mult", 1.0)), port_h)
			if is_water
			else float(mod_entry.get("hazard_mult", 1.0))
		)
		if hz_mult < 1.0:
			if hz_v < 0.0:
				hz_v = float(hz_arr[clampi(int(st.get("danger", 1)) - 1, 0, hz_arr.size() - 1)])
			st["hazard"] = hz_v * hz_mult
		st["dt"] = dt_v
		out[idx] = st
	return out


static func _resolve_current_abs_season(gd: GameData, db: WorldDB, opts: Dictionary) -> int:
	if opts.has("current_abs_season"):
		return int(opts["current_abs_season"])
	if opts.has("year"):
		var y: int = int(opts["year"])
		var s: int = int(opts.get("season", 0))
		return MapChange.abs_season(y, s, gd) if gd != null else (y * 4 + s)
	if db != null and db.has_record("world", "w_meta"):
		var meta: Dictionary = db.peek_record("world", "w_meta")
		if meta.has("abs_season"):
			return int(meta["abs_season"])
		if meta.has("year"):
			var my: int = int(meta["year"])
			var ms: int = int(meta.get("season", 0))
			return MapChange.abs_season(my, ms, gd) if gd != null else (my * 4 + ms)
	return -1


## Applies active Beast Tide / Demonic Incursion regional hazard multipliers across ALL traversed
## regions on a grid route's tile steps before Formula E stretches are computed. Requires explicit
## [param cur_abs] `>= 0` so expired tides are strictly filtered out and never stay permanent.
static func apply_beast_tide_steps(
	gd: GameData,
	db: WorldDB,
	steps: Array,
	from_place: Dictionary = {},
	dest_place: Dictionary = {},
	cur_abs: int = -1
) -> Dictionary:
	if gd == null or db == null or steps.is_empty() or cur_abs < 0:
		return {"steps": steps, "max_mult": 1.0, "applied": false}
	var tg: TravelGrid = TravelGrid.of(gd)
	var has_grid: bool = tg != null and tg.errors.is_empty()
	var cid_to_rid := {}
	if has_grid:
		for r_rec in db.all("regions"):
			if not (r_rec is Dictionary):
				continue
			var rcid: int = int((r_rec as Dictionary).get("continent_id", -1))
			if rcid >= 0:
				cid_to_rid[rcid] = str((r_rec as Dictionary).get("id", ""))
	var bm_by_reg := {}
	var any_active: bool = false
	var max_mult: float = 1.0
	var check_reg := func(rid: String) -> void:
		if rid == "" or bm_by_reg.has(rid):
			return
		var bm: Dictionary = EvergreenWorldCycles.beast_tide_modifiers_for_region(db, rid, cur_abs)
		bm_by_reg[rid] = bm
		if bool(bm.get("active", false)):
			any_active = true
			max_mult = maxf(max_mult, float(bm.get("hazard_mult", 1.0)))
	check_reg.call(str(from_place.get("region_id", "")))
	check_reg.call(str(dest_place.get("region_id", "")))
	var step_rids: Array[String] = []
	step_rids.resize(steps.size())
	for idx in steps.size():
		var st: Dictionary = steps[idx] as Dictionary
		var rid_s: String = ""
		var t_coord: Variant = st.get("tile", null)
		if has_grid and t_coord is Vector2i:
			rid_s = str(cid_to_rid.get(tg.region_at(t_coord as Vector2i), ""))
		if rid_s == "":
			rid_s = str(from_place.get("region_id", dest_place.get("region_id", "")))
		step_rids[idx] = rid_s
		check_reg.call(rid_s)
	if not any_active:
		return {"steps": steps, "max_mult": 1.0, "applied": true}
	var hz_arr: Array = gd.file(RULES_FILE).get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var out: Array = []
	out.resize(steps.size())
	for idx in steps.size():
		var st: Dictionary = (steps[idx] as Dictionary).duplicate()
		var bm: Dictionary = Dictionary(bm_by_reg.get(step_rids[idx], {}))
		if bool(bm.get("active", false)):
			var hm: float = float(bm.get("hazard_mult", 1.0))
			var hz_v: float = float(st.get("hazard", -1.0))
			if hz_v < 0.0:
				hz_v = float(hz_arr[clampi(int(st.get("danger", 1)) - 1, 0, maxi(0, hz_arr.size() - 1))])
			st["hazard"] = hz_v * hm
		out[idx] = st
	return {"steps": out, "max_mult": max_mult, "applied": true}


## Plans a journey from [param c]'s current place to [param dest_id] by [param how]
## (`"ground"`, `"flight"`, or `"teleport"`) with optional departure talisman & route posture toggles
## `{use_suc_dia: bool, use_an_than: bool, safe_roads: bool}` (all default `false`).
## Pure (0 WorldDB writes, 0 RNG draws; `ADR-0002`, `ADR-0006`).
static func plan(
	gd: GameData,
	db: WorldDB,
	c: Character,
	sheet: StatSheet,
	dest_id: String,
	how: String = "ground",
	talisman_opts: Dictionary = {}
) -> Dictionary:
	if gd == null or db == null or c == null:
		return {"ok": false, "code": "no_context", "reason": "missing travel context"}
	return _plan_between(gd, db, c, sheet, c.location_id, dest_id, how, talisman_opts, false, false)


static func _plan_between(
	gd: GameData,
	db: WorldDB,
	c: Character,
	sheet: StatSheet,
	from_id: String,
	dest_id: String,
	how: String = "ground",
	talisman_opts: Dictionary = {},
	skip_ownership_check: bool = false,
	include_link_stretches: bool = false
) -> Dictionary:
	if gd == null or db == null or c == null:
		return {"ok": false, "code": "no_context", "reason": "missing travel context"}
	var here: Dictionary = db.get_record("places", from_id)
	var dest: Dictionary = db.get_record("places", dest_id)
	if here.is_empty() or dest.is_empty():
		return {"ok": false, "code": "unknown_place", "reason": "unknown origin or destination"}
	if dest_id == from_id:
		return {"ok": false, "code": "same_place", "reason": "You are already at %s." % str(here.get("name", dest_id))}
	var is_tp: bool = how == "teleport"
	var safe_roads: bool = bool(talisman_opts.get("safe_roads", false)) and how == "ground"
	var val: Dictionary = validate_talisman_opts(
		gd, null if skip_ownership_check else db, null if skip_ownership_check else c, talisman_opts, is_tp
	)
	if not bool(val.ok):
		return val

	if is_tp:
		if not bool(here.get("array", false)) or not bool(dest.get("array", false)):
			return {
				"ok": false, "code": "no_array", "reason": "A jump needs a teleport array here and at the destination."
			}
		var tp_cfg: Dictionary = gd.file(RULES_FILE).get("teleport", {})
		var d_tiles: int = maxi(
			absi(int(here.tile[0]) - int(dest.tile[0])), absi(int(here.tile[1]) - int(dest.tile[1]))
		)
		var frac: float = minf(
			float(tp_cfg.get("fee_base_frac", 0.05)) + float(tp_cfg.get("fee_per_tile_frac", 0.0005)) * float(d_tiles),
			float(tp_cfg.get("fee_frac_max", 0.3))
		)
		var lt_max: float = float(gd.realm_budget(c.realm_index).get("linh_thach_max", 0))
		var jump_s: float = float(tp_cfg.get("jump_seasons", 0.05))
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"from_id": from_id,
			"dest_id": dest_id,
			"how": "teleport",
			"safe_roads": false,
			"is_teleport": true,
			"fee": int(round(lt_max * frac * float(tp_cfg.get("owner_mult", 1.0)))),
			"tiles": d_tiles,
			"seasons": jump_s,
			"baseline_seasons": jump_s,
			"seasons_saved": 0.0,
			"split": split(jump_s),
			"steps": [],
			"by_mode": {},
			"stretches": [],
			"path_tiles": [],
			"route_path": [from_id, dest_id],
			"hops": "teleport array (%d tiles)" % d_tiles,
			"use_suc_dia": false,
			"use_an_than": bool(val.use_an_than),
			"suc_dia_truncated": false,
			"an_than_truncated": false,
			"split_tile_index": -1,
			"split_tile_number": -1,
			"split_alpha": 0.0,
			"has_flight": false,
			"flight_pool_arrive": 1.0,
		}

	var tsp: float = sheet.total("travel_speed_pct") if sheet != null else 0.0
	var f_base: float = speed_factor(gd, tsp)
	if here.has("tile") and dest.has("tile") and TravelGrid.of(gd).errors.is_empty():
		var tg: TravelGrid = TravelGrid.of(gd)
		var fly_speed: float = 0.0
		if how == "flight":
			fly_speed = tg.flight_speed(str(gd.realm(c.realm_index).id))
			if fly_speed <= 0.0:
				return {
					"ok": false,
					"code": "cannot_fly",
					"reason": "You cannot fly yet: flight opens at %s." % str(gd.realm(1).name)
				}
		var from_v := Vector2i(int(here.tile[0]), int(here.tile[1]))
		var dest_v := Vector2i(int(dest.tile[0]), int(dest.tile[1]))
		var trip: Dictionary = (
			_grid_trip_safe_roads(tg, from_v, dest_v, f_base)
			if safe_roads
			else tg.trip(from_v, dest_v, how, f_base, fly_speed)
		)
		if not trip.is_empty():
			var gp_steps: Array = apply_great_project_steps(gd, db, trip.steps, how, here, dest)
			var cur_abs: int = _resolve_current_abs_season(gd, db, talisman_opts)
			var bt_res: Dictionary = apply_beast_tide_steps(gd, db, gp_steps, here, dest, cur_abs)
			var final_steps: Array = bt_res.steps as Array
			var res: Dictionary = plan_tiles(
				gd, final_steps, tsp, talisman_opts, {"source_speed_factor": f_base, "fly_speed": fly_speed, "how": how}
			)
			if not bool(res.ok):
				return res
			var legs_str: PackedStringArray = []
			for m in res.by_mode:
				legs_str.append("%s %.2f" % [str(m), float(res.by_mode[m])])
			res["from_id"] = from_id
			res["dest_id"] = dest_id
			res["how"] = how
			res["safe_roads"] = safe_roads
			res["route_kind"] = "grid"
			res["path_tiles"] = Array(trip.tiles).duplicate()
			res["route_path"] = [from_id, dest_id]
			res["hops"] = "%d tiles: %s" % [trip.steps.size(), ", ".join(legs_str)]
			res["flown"] = float(trip.steps.size()) if how == "flight" else 0.0
			res["beast_tide_hazard_mult"] = float(bt_res.max_mult)
			res["beast_tide_applied"] = bool(bt_res.applied)
			return res
	if how == "flight":
		return {
			"ok": false, "code": "no_route", "reason": "There is no flight path to %s." % str(dest.get("name", dest_id))
		}
	var route: Dictionary = quickest(db, from_id, dest_id, 1.0, safe_roads, gd)
	if route.is_empty():
		return {
			"ok": false,
			"code": "no_route",
			"reason":
			"%s cannot be reached from %s." % [str(dest.get("name", dest_id)), str(here.get("name", from_id))]
		}
	var lres: Dictionary = plan_tiles(
		gd,
		_quickest_legs(db, route.path, safe_roads, gd),
		tsp,
		talisman_opts,
		{"source_speed_factor": 1.0, "how": how}
	)
	if not bool(lres.ok):
		return lres
	lres["from_id"] = from_id
	lres["dest_id"] = dest_id
	lres["how"] = how
	lres["safe_roads"] = safe_roads
	lres["route_kind"] = "links"
	if not include_link_stretches:
		lres["stretches"] = []
	lres["path_tiles"] = []
	lres["route_path"] = Array(route.path).duplicate()
	lres["hops"] = "%d leg(s)" % int(route.hops)
	lres["flown"] = 0.0
	lres["an_than_truncated"] = (
		bool(lres.use_an_than) and int(lres.split.seasons) > int(_talisman_travel_knobs(gd).conceal_max_seasons)
	)
	return lres


static func _resolve_gd(gd: GameData, opts: Dictionary) -> GameData:
	if gd != null:
		return gd
	var opt_gd: Variant = opts.get("gd", null)
	if opt_gd is GameData:
		return opt_gd as GameData
	if _fallback_gd == null:
		_fallback_gd = GameData.load_from()
	return _fallback_gd


## Unified read-only route-based travel risk estimator (Codex GP02, Council P2-5).
## Computes exact compound encounter risk `1.0 - Π(1.0 - p_i)` across the route's real Formula E
## stretches using `travel_rules.json`'s real `hazard_per_season`, respects undiscovered tile
## secrecy when [param knowledge] is supplied, supports `safe_roads: bool` posture, and includes
## `season_time_used` in arrival-season rounding. Pure (0 WorldDB writes, 0 RNG draws).
static func estimate_journey_risk(
	db: WorldDB,
	player: Character,
	from_id: String,
	to_id: String,
	mode: String = "ground",
	talisman_flags: Dictionary = {},
	gd: GameData = null,
	sheet: StatSheet = null,
	knowledge: MapKnowledge = null,
	season_time_used: float = 0.0
) -> Dictionary:
	var eff_gd: GameData = _resolve_gd(gd, talisman_flags)
	if eff_gd == null or db == null or player == null:
		return {"ok": false, "code": "no_context", "reason": "missing travel context"}
	var eff_sheet: StatSheet = sheet
	if eff_sheet == null and talisman_flags.get("sheet", null) is StatSheet:
		eff_sheet = talisman_flags["sheet"] as StatSheet
	var eff_k: MapKnowledge = knowledge
	if eff_k == null and talisman_flags.get("knowledge", null) is MapKnowledge:
		eff_k = talisman_flags["knowledge"] as MapKnowledge
	var eff_used: float = clampf(float(talisman_flags.get("season_time_used", season_time_used)), 0.0, 0.999999)
	var safe_roads: bool = bool(talisman_flags.get("safe_roads", false)) and mode == "ground"

	# Respect hidden destination secrecy when MapKnowledge is provided.
	if eff_k != null and to_id != "" and db.has_record("places", to_id):
		var dest_rec: Dictionary = db.peek_record("places", to_id)
		if bool(dest_rec.get("hidden", false)) and not eff_k.knows_place(to_id):
			return {"ok": false, "code": "unknown_destination", "reason": "Destination has not been discovered."}

	var plan_opts: Dictionary = talisman_flags.duplicate(true)
	plan_opts["safe_roads"] = safe_roads
	var cur_abs: int = _resolve_current_abs_season(eff_gd, db, talisman_flags)
	if cur_abs >= 0:
		plan_opts["current_abs_season"] = cur_abs
	# Allow pure UI/what-if previews ONLY inside estimate_journey_risk(), never in live Travel.plan()/depart().
	var skip_owner_est: bool = bool(
		talisman_flags.get("_skip_talisman_ownership_check", talisman_flags.get("what_if", false))
	)

	var plan_res: Dictionary
	if talisman_flags.get("steps", null) is Array and not (talisman_flags["steps"] as Array).is_empty():
		var tsp_s: float = eff_sheet.total("travel_speed_pct") if eff_sheet != null else 0.0
		plan_res = plan_tiles(
			eff_gd,
			Array(talisman_flags["steps"]),
			tsp_s,
			plan_opts,
			{"source_speed_factor": speed_factor(eff_gd, tsp_s), "how": mode}
		)
		if not bool(plan_res.ok):
			return plan_res
		plan_res["from_id"] = from_id
		plan_res["dest_id"] = to_id
		plan_res["how"] = mode
		plan_res["safe_roads"] = safe_roads
		plan_res["route_kind"] = "steps"
	else:
		plan_res = _plan_between(
			eff_gd, db, player, eff_sheet, from_id, to_id, mode, plan_opts, skip_owner_est, true
		)
		if not bool(plan_res.ok):
			return plan_res

	var rcfg: Dictionary = eff_gd.file(RULES_FILE)
	var hz_arr: Array = Array(rcfg.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2]))
	var raw_steps: Array = Array(plan_res.get("steps", []))
	var route_kind: String = str(plan_res.get("route_kind", ""))
	var is_tp: bool = bool(plan_res.get("is_teleport", false))

	# Check undiscovered tile secrecy for grid routes when MapKnowledge is provided.
	var unknown_tiles: int = 0
	var total_tiles: int = 0
	var masked_steps: Array = []
	var has_unknown: bool = false
	if not is_tp and not raw_steps.is_empty():
		var here_d: int = maxi(1, int(db.peek_record("places", from_id).get("danger", 1))) if db.has_record("places", from_id) else 1
		var dest_d: int = maxi(1, int(db.peek_record("places", to_id).get("danger", 1))) if db.has_record("places", to_id) else 1
		var fog_danger: int = clampi(mini(here_d, dest_d), 1, 2)
		var fog_hazard: float = float(hz_arr[clampi(fog_danger - 1, 0, maxi(0, hz_arr.size() - 1))])
		for raw_s in raw_steps:
			var st: Dictionary = (raw_s as Dictionary).duplicate()
			var t_v: Variant = st.get("tile", null)
			var known_t: bool = true
			if eff_k != null and route_kind == "grid" and t_v is Vector2i:
				total_tiles += 1
				var tv: Vector2i = t_v as Vector2i
				if not eff_k.knows_tile(tv.x, tv.y):
					known_t = false
					unknown_tiles += 1
					has_unknown = true
					st["danger"] = fog_danger
					st["hazard"] = fog_hazard
					st["_unknown_tile"] = true
			masked_steps.append(st)

	var stretches: Array = Array(plan_res.get("stretches", []))
	if has_unknown:
		var tsp_m: float = eff_sheet.total("travel_speed_pct") if eff_sheet != null else 0.0
		var masked_plan: Dictionary = plan_tiles(
			eff_gd,
			masked_steps,
			tsp_m,
			plan_opts,
			{"source_speed_factor": speed_factor(eff_gd, tsp_m), "how": mode}
		)
		if bool(masked_plan.ok):
			stretches = Array(masked_plan.get("stretches", []))

	# Apply active Beast Tide / Demonic Incursion regional hazard multiplier (Council P0-7) when present
	# and not already baked into grid steps by _plan_between() (requires explicit cur_abs >= 0).
	var bt_already_applied: bool = bool(plan_res.get("beast_tide_applied", false))
	var bt_mult: float = float(plan_res.get("beast_tide_hazard_mult", 1.0)) if bt_already_applied else 1.0
	var stretch_bt_mult: float = 1.0
	if not is_tp and not bt_already_applied and cur_abs >= 0:
		var seen_regs := {}
		var route_places: Array = Array(plan_res.get("route_path", [from_id, to_id]))
		if route_places.is_empty():
			route_places = [from_id, to_id]
		for pid_v in route_places:
			var rid_s: String = str(db.peek_record("places", str(pid_v)).get("region_id", ""))
			if rid_s != "" and not seen_regs.has(rid_s):
				seen_regs[rid_s] = true
				var bm: Dictionary = EvergreenWorldCycles.beast_tide_modifiers_for_region(db, rid_s, cur_abs)
				if bool(bm.get("active", false)):
					stretch_bt_mult = maxf(stretch_bt_mult, float(bm.get("hazard_mult", 1.0)))
		bt_mult = stretch_bt_mult

	# Exact compound encounter risk: 1.0 - Π(1.0 - p_i).
	var p_safe_all: float = 1.0
	var max_danger: int = 0
	var stretch_summaries: Array = []
	for raw_st in stretches:
		var st: Dictionary = raw_st as Dictionary
		var h_eff: float = float(st.get("hazard", 0.0)) * stretch_bt_mult
		var p_i: float = clampf(1.0 - exp(-h_eff), 0.0, 1.0) if h_eff > 0.0 else clampf(float(st.get("chance", 0.0)), 0.0, 1.0)
		p_safe_all *= (1.0 - p_i)
		var t_coord: Variant = st.get("tile", null)
		var tile_known: bool = true
		if eff_k != null and route_kind == "grid" and t_coord is Vector2i:
			var tv2: Vector2i = t_coord as Vector2i
			tile_known = eff_k.knows_tile(tv2.x, tv2.y)
		var d_val: int = int(st.get("danger", 1))
		if tile_known:
			max_danger = maxi(max_danger, d_val)
		stretch_summaries.append(
			{
				"stretch": int(st.get("stretch", int(st.get("season", 0)) + 1)),
				"season": int(st.get("season", 0)),
				"chance": p_i,
				"baseline_chance": float(st.get("baseline_chance", p_i)),
				"hazard": h_eff,
				"mode": str(st.get("mode", mode)),
				"danger": d_val if tile_known else -1,
				"danger_known": tile_known,
				"tile_known": tile_known,
			}
		)

	var compound_risk: float = 0.0 if is_tp else clampf(1.0 - p_safe_all, 0.0, 1.0)
	var route_seasons: float = float(plan_res.get("seasons", 0.0))
	var total_from_start: float = eff_used + route_seasons
	var arrival_seasons: int = 0 if route_seasons <= 1e-9 else maxi(1, int(ceil(total_from_start - 1e-9)))
	var arrival_last_share: float = (
		eff_used
		if arrival_seasons == 0
		else clampf(total_from_start - float(arrival_seasons - 1), 0.0, 1.0)
	)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"from_id": from_id,
		"to_id": to_id,
		"mode": mode,
		"safe_roads": safe_roads,
		"is_teleport": is_tp,
		"route_kind": route_kind,
		"seasons": route_seasons,
		"baseline_seasons": float(plan_res.get("baseline_seasons", route_seasons)),
		"seasons_saved": float(plan_res.get("seasons_saved", 0.0)),
		"season_time_used": eff_used,
		"arrival_seasons": arrival_seasons,
		"arrival_last_share": arrival_last_share,
		"encounter_chance": compound_risk,
		"journey_risk": compound_risk,
		"max_known_danger": max_danger,
		"stretches": stretch_summaries,
		"unknown_tile_count": unknown_tiles,
		"total_tile_count": total_tiles,
		"has_unknown_tiles": has_unknown,
		"risk_is_estimate": has_unknown,
		"beast_tide_hazard_mult": bt_mult,
		"use_suc_dia": bool(plan_res.get("use_suc_dia", false)),
		"use_an_than": bool(plan_res.get("use_an_than", false)),
		"fee": int(plan_res.get("fee", 0)),
		"hops": str(plan_res.get("hops", "")),
	}


## Pure-peek preview of a travel plan with optional `{use_suc_dia: bool, use_an_than: bool}` toggles.
## Returns a deep copy with 0 WorldDB writes and 0 RNG draws (`ADR-0002`, `ADR-0006`).
static func preview(
	gd: GameData,
	db: WorldDB,
	c: Character,
	sheet: StatSheet,
	dest_id: String,
	how: String = "ground",
	talisman_opts: Dictionary = {}
) -> Dictionary:
	return plan(gd, db, c, sheet, dest_id, how, talisman_opts).duplicate(true)


## Commits departure utility talisman `p_keep` rolls and universal multi-stack deductions in strict
## fixed order `(1) suc_dia -> (2) an_than` (`ADR-0002`, `AC-TL-11`, `AC-TL-17`).
static func commit_departure_talismans(
	gd: GameData,
	db: WorldDB,
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	use_suc_dia: bool,
	use_an_than: bool
) -> Dictionary:
	var order: Array = []
	var results := {"suc_dia": {}, "an_than": {}}
	var lines: Array = []
	for pair in [["suc_dia", use_suc_dia], ["an_than", use_an_than]]:
		if bool(pair[1]):
			var tid: String = pair[0]
			order.append(tid)
			var r: Dictionary = Talismans.consume_utility(c, gd, db, sheet, rng, tid)
			results[tid] = r
			if bool(r.get("used", false)):
				lines.append("Activated %s%s." % [str(r.name), " (preserved)" if bool(r.kept) else ""])
	return {"order": order, "suc_dia": results.suc_dia, "an_than": results.an_than, "lines": lines}


## Validates, plans, and commits travel departure talisman consumption in fixed order
## `(1) suc_dia -> (2) an_than`. Refuses cleanly with 0 spend and 0 RNG draws if invalid
## (e.g., `use_suc_dia == true` on Teleport Array, >1 per template, or unheld).
static func depart(
	gd: GameData,
	db: WorldDB,
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	dest_id: String,
	how: String = "ground",
	talisman_opts: Dictionary = {}
) -> Dictionary:
	var p: Dictionary = plan(gd, db, c, sheet, dest_id, how, talisman_opts)
	if not bool(p.ok):
		return p
	p["departure_talismans"] = commit_departure_talismans(
		gd, db, c, sheet, rng, bool(p.use_suc_dia), bool(p.use_an_than)
	)
	return p
