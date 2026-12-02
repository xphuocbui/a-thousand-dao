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


## Formula D's speed factor max(f_min, 1 + tsp / 100).
static func speed_factor(gd: GameData, travel_speed_pct: float) -> float:
	var f_min: float = float(gd.file(RULES_FILE).get("travel_speed_floor", 0.25))
	return maxf(f_min, 1.0 + travel_speed_pct / 100.0)


## The quickest path from [param from_id] to [param to_id] over the places' links (Dijkstra on link seasons), at
## speed factor [param f]: {path: [place ids, from first], seasons: T, hops}; {} when unreachable or the same place.
static func quickest(db: WorldDB, from_id: String, to_id: String, f: float = 1.0) -> Dictionary:
	if from_id == to_id or not db.has_record("places", to_id) or not db.has_record("places", from_id):
		return {}
	var dist := {from_id: 0.0}
	var prev := {}
	var done := {}
	var heap_d := PackedFloat64Array([0.0])
	var heap_seq := PackedInt32Array([0])
	var heap_id := PackedStringArray([from_id])
	var heap_size: int = 1
	var seq_next: int = 1
	while heap_size > 0:
		var cur_d: float = heap_d[0]
		var id: String = heap_id[0]
		heap_size -= 1
		if heap_size > 0:
			var last_d: float = heap_d[heap_size]
			var last_seq: int = heap_seq[heap_size]
			var last_id: String = heap_id[heap_size]
			var idx: int = 0
			while true:
				var left: int = (idx << 1) + 1
				if left >= heap_size:
					break
				var best: int = left
				var right: int = left + 1
				if right < heap_size:
					var rd: float = heap_d[right]
					var ld: float = heap_d[left]
					if rd < ld or (rd == ld and heap_seq[right] < heap_seq[left]):
						best = right
				var bd: float = heap_d[best]
				if bd < last_d or (bd == last_d and heap_seq[best] < last_seq):
					heap_d[idx] = bd
					heap_seq[idx] = heap_seq[best]
					heap_id[idx] = heap_id[best]
					idx = best
				else:
					break
			heap_d[idx] = last_d
			heap_seq[idx] = last_seq
			heap_id[idx] = last_id
		if done.has(id):
			continue
		done[id] = true
		if id == to_id:
			break
		for l in db.get_record("places", id).get("links", []):
			var to: String = str(l.to)
			var d: float = cur_d + float(l.seasons)
			if not dist.has(to) or d < float(dist[to]) - 1e-9:
				dist[to] = d
				prev[to] = id
				var s: int = seq_next
				seq_next += 1
				if heap_size >= heap_d.size():
					var new_cap: int = maxi(16, heap_d.size() * 2)
					heap_d.resize(new_cap)
					heap_seq.resize(new_cap)
					heap_id.resize(new_cap)
				var pos: int = heap_size
				heap_size += 1
				while pos > 0:
					var parent: int = (pos - 1) >> 1
					var pd: float = heap_d[parent]
					if d < pd or (d == pd and s < heap_seq[parent]):
						heap_d[pos] = pd
						heap_seq[pos] = heap_seq[parent]
						heap_id[pos] = heap_id[parent]
						pos = parent
					else:
						break
				heap_d[pos] = d
				heap_seq[pos] = s
				heap_id[pos] = to
	if not dist.has(to_id):
		return {}
	var path: Array = [to_id]
	while path[0] != from_id:
		path.push_front(prev[path[0]])
	return {"path": path, "seasons": float(dist[to_id]) / maxf(f, 0.0001), "hops": path.size() - 1}


## Single-source Dijkstra from [param from_id] over all places' links at speed factor [param f].
## Returns {place_id: seasons} for every reachable place (including [param from_id]: 0.0),
## matching [method quickest]'s exact edge weights and tie-breaking. Returns {} if [param from_id] is unknown.
static func distances_from(db: WorldDB, from_id: String, f: float = 1.0) -> Dictionary:
	if db == null or from_id == "" or not db.has_record("places", from_id):
		return {}
	var dist := {from_id: 0.0}
	var done := {}
	var heap_d := PackedFloat64Array([0.0])
	var heap_seq := PackedInt32Array([0])
	var heap_id := PackedStringArray([from_id])
	var heap_size: int = 1
	var seq_next: int = 1
	while heap_size > 0:
		var cur_d: float = heap_d[0]
		var id: String = heap_id[0]
		heap_size -= 1
		if heap_size > 0:
			var last_d: float = heap_d[heap_size]
			var last_seq: int = heap_seq[heap_size]
			var last_id: String = heap_id[heap_size]
			var idx: int = 0
			while true:
				var left: int = (idx << 1) + 1
				if left >= heap_size:
					break
				var best: int = left
				var right: int = left + 1
				if right < heap_size:
					var rd: float = heap_d[right]
					var ld: float = heap_d[left]
					if rd < ld or (rd == ld and heap_seq[right] < heap_seq[left]):
						best = right
				var bd: float = heap_d[best]
				if bd < last_d or (bd == last_d and heap_seq[best] < last_seq):
					heap_d[idx] = bd
					heap_seq[idx] = heap_seq[best]
					heap_id[idx] = heap_id[best]
					idx = best
				else:
					break
			heap_d[idx] = last_d
			heap_seq[idx] = last_seq
			heap_id[idx] = last_id
		if done.has(id):
			continue
		done[id] = true
		for l in db.get_record("places", id).get("links", []):
			var to: String = str(l.to)
			var d: float = cur_d + float(l.seasons)
			if not dist.has(to) or d < float(dist[to]) - 1e-9:
				dist[to] = d
				var s: int = seq_next
				seq_next += 1
				if heap_size >= heap_d.size():
					var new_cap: int = maxi(16, heap_d.size() * 2)
					heap_d.resize(new_cap)
					heap_seq.resize(new_cap)
					heap_id.resize(new_cap)
				var pos: int = heap_size
				heap_size += 1
				while pos > 0:
					var parent: int = (pos - 1) >> 1
					var pd: float = heap_d[parent]
					if d < pd or (d == pd and s < heap_seq[parent]):
						heap_d[pos] = pd
						heap_seq[pos] = heap_seq[parent]
						heap_id[pos] = heap_id[parent]
						pos = parent
					else:
						break
				heap_d[pos] = d
				heap_seq[pos] = s
				heap_id[pos] = to
	if f != 1.0:
		var denom: float = maxf(f, 0.0001)
		for k in dist.keys():
			dist[k] = float(dist[k]) / denom
	return dist


## Seasons a trip of [param t] seasons spends (at least one), and the share u of the last season spent travelling.
static func split(t: float) -> Dictionary:
	var n: int = maxi(1, int(ceil(t - 1e-9)))
	var u: float = clampf(t - float(n - 1), 0.0, 1.0)
	return {"seasons": n, "last_share": u}


## Relocates every living Spirit Beast owned by [param c] to `c.location_id` via [method WorldDB.put]
## (Spirit Beasts Rule 6, `AC-SB-22`). Dead or unowned beasts are never relocated. Returns relocated beast IDs.
static func relocate_owned_beasts(db: WorldDB, c: Character) -> Array:
	var moved: Array = []
	if db == null or c == null or c.beasts.is_empty():
		return moved
	for raw_id in c.beasts:
		var bid: String = str(raw_id)
		var rec: Dictionary = db.get_record("people", bid)
		if rec.is_empty() or not bool(rec.get("alive", false)) or not bool(rec.get("is_beast", false)):
			continue
		if str(rec.get("owner_id", "")) != c.id:
			continue
		if str(rec.get("location_id", "")) != c.location_id:
			db.sync_purse(bid)
			rec["location_id"] = c.location_id
			db.put("people", rec)
		moved.append(bid)
	return moved


# --- Talismans (#18 F7): Opt-In Departure Utilities (`suc_dia` & `an_than`) -----------------------

## Validates opt-in travel departure talisman options (`{use_suc_dia: bool, use_an_than: bool}`,
## default both `false`). Enforces max `1` `suc_dia` + max `1` `an_than` per departure, refuses
## `use_suc_dia == true` on Teleport Array routes (`code: "teleport_forbidden"`), and verifies
## ownership when [param db] and [param c] are provided (fixed-tier utilities are exempt from the
## combat `tier <= realm_index` gate). Pure (0 WorldDB writes, 0 RNG draws).
static func validate_talisman_opts(
	gd: GameData,
	db: WorldDB,
	c: Character,
	talisman_opts: Dictionary = {},
	is_teleport: bool = false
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
		return {
			"ok": false,
			"code": "max_one_per_departure",
			"reason": "At most 1 Earth-Shrinking (suc_dia) and 1 Concealment (an_than) talisman may be armed per departure.",
			"use_suc_dia": false,
			"use_an_than": false,
		}
	if is_teleport and use_sd:
		return {
			"ok": false,
			"code": "teleport_forbidden",
			"reason": "Earth-Shrinking Talisman (suc_dia) cannot be used on Teleport Array routes.",
			"use_suc_dia": false,
			"use_an_than": false,
		}
	if db != null and c != null:
		if use_sd and Talismans.owned_talisman_qty(db, c.id, "suc_dia") <= 0:
			return {
				"ok": false,
				"code": "none_held",
				"reason": "No Earth-Shrinking Talisman (suc_dia) held.",
				"use_suc_dia": false,
				"use_an_than": false,
			}
		if use_at and Talismans.owned_talisman_qty(db, c.id, "an_than") <= 0:
			return {
				"ok": false,
				"code": "none_held",
				"reason": "No Concealment Talisman (an_than) held.",
				"use_suc_dia": false,
				"use_an_than": false,
			}
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"use_suc_dia": use_sd,
		"use_an_than": use_at,
	}


static func _talisman_travel_knobs(gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(TALISMAN_CONFIG_FILE) if (gd != null and gd.registry.has_file(TALISMAN_CONFIG_FILE)) else {}
	var sd_def: Dictionary = Talismans.def_of(gd, "suc_dia")
	var at_def: Dictionary = Talismans.def_of(gd, "an_than")
	var sd_us: Dictionary = Dictionary(sd_def.get("utility_spec", {}))
	var at_us: Dictionary = Dictionary(at_def.get("utility_spec", {}))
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
			var p0: float = clampf(float(st.chance), 0.0, 0.999999999)
			base_h = -log(1.0 - p0)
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
	return {
		"stretches": out,
		"an_than_truncated": use_an_than and out.size() > c_max,
	}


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
	var sd_pct: float = float(knobs.suc_dia_pct)
	var s_max: float = float(knobs.suc_dia_max_seasons)
	var c_mult: float = float(knobs.conceal_mult)
	var c_max: int = int(knobs.conceal_max_seasons)

	var rcfg: Dictionary = gd.file(RULES_FILE) if gd != null else {}
	var hz: Array = rcfg.get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
	var mf: Dictionary = rcfg.get("mode_factor", {})
	var f_drain: float = float(rcfg.get("flight_drain_per_season", 0.6))
	var f_base: float = speed_factor(gd, travel_speed_pct)
	var f_boost: float = speed_factor(gd, travel_speed_pct + sd_pct)
	var src_f: float = maxf(0.0001, float(extra_opts.get("source_speed_factor", f_base)))
	var fly_speed_opt: float = float(extra_opts.get("fly_speed", 0.0))

	# Step 1: Formula D + F7 piecewise suc_dia loop FIRST
	var segments: Array = []
	var by_mode: Dictionary = {}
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
			var raw_dt: float = maxf(0.0, float(t.get("dt", 0.0)))
			dt_base = raw_dt * (src_f / f_base)
			dt_boost = raw_dt * (src_f / f_boost)
			v_base_mode = _mode_speed_default(gd, mode, fly_speed_opt)
		baseline_seasons += dt_base

		if not use_sd:
			segments.append({
				"tile": tile_coord, "tile_index": idx, "mode": mode, "dt": dt_base,
				"step": step_len, "danger": danger, "hazard": tile_h, "mode_factor": mode_m,
				"boosted": false, "fraction": 1.0, "v_eff": v_base_mode * f_base,
			})
			by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt_base
			total_seasons += dt_base
		elif not capped:
			if cum_boost + dt_boost <= s_max + 1e-12:
				segments.append({
					"tile": tile_coord, "tile_index": idx, "mode": mode, "dt": dt_boost,
					"step": step_len, "danger": danger, "hazard": tile_h, "mode_factor": mode_m,
					"boosted": true, "fraction": 1.0, "v_eff": v_base_mode * f_boost,
				})
				by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt_boost
				cum_boost += dt_boost
				total_seasons += dt_boost
			else:
				capped = true
				suc_dia_truncated = true
				var rem: float = maxf(0.0, s_max - cum_boost)
				var alpha: float = clampf(rem / dt_boost, 0.0, 1.0) if dt_boost > 0.0 else 0.0
				split_tile_index = idx
				split_tile_number = idx + 1
				split_alpha = alpha
				if alpha > 1e-12:
					var dt_b: float = rem
					segments.append({
						"tile": tile_coord, "tile_index": idx, "mode": mode, "dt": dt_b,
						"step": step_len * alpha, "danger": danger, "hazard": tile_h, "mode_factor": mode_m,
						"boosted": true, "fraction": alpha, "v_eff": v_base_mode * f_boost,
					})
					by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt_b
					cum_boost += dt_b
					total_seasons += dt_b
				var rem_frac: float = 1.0 - alpha
				if rem_frac > 1e-12:
					var dt_u: float = rem_frac * dt_base
					segments.append({
						"tile": tile_coord, "tile_index": idx, "mode": mode, "dt": dt_u,
						"step": step_len * rem_frac, "danger": danger, "hazard": tile_h, "mode_factor": mode_m,
						"boosted": false, "fraction": rem_frac, "v_eff": v_base_mode * f_base,
					})
					by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt_u
					total_seasons += dt_u
		else:
			segments.append({
				"tile": tile_coord, "tile_index": idx, "mode": mode, "dt": dt_base,
				"step": step_len, "danger": danger, "hazard": tile_h, "mode_factor": mode_m,
				"boosted": false, "fraction": 1.0, "v_eff": v_base_mode * f_base,
			})
			by_mode[mode] = float(by_mode.get(mode, 0.0)) + dt_base
			total_seasons += dt_base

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

	var an_than_truncated: bool = use_at and stretches.size() > c_max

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
			var seg_drain: float = f_drain * dt_s
			if bool(seg.boosted):
				flight_drain_boosted += seg_drain
			else:
				flight_drain_unboosted += seg_drain
			var overlap: float = maxf(0.0, minf(t_next, total_seasons) - maxf(t_cursor, last_start))
			last_season_flight_drain += f_drain * overlap
		t_cursor = t_next
	var flight_pool_arrive: float = clampf(1.0 - last_season_flight_drain, 0.0, 1.0) if has_flight else 1.0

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
		"an_than_truncated": an_than_truncated,
		"split_tile_index": split_tile_index,
		"split_tile_number": split_tile_number,
		"split_alpha": split_alpha,
		"has_flight": has_flight,
		"flight_drain_boosted": flight_drain_boosted,
		"flight_drain_unboosted": flight_drain_unboosted,
		"flight_pool_arrive": flight_pool_arrive,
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


static func _quickest_legs(db: WorldDB, path: Array) -> Array:
	var legs: Array = []
	for i in range(path.size() - 1):
		var a_id: String = str(path[i])
		var b_id: String = str(path[i + 1])
		var p_rec: Dictionary = db.get_record("places", a_id)
		var best_t: float = 1.0
		var found: bool = false
		for l in p_rec.get("links", []):
			if str(l.to) == b_id:
				var lt: float = float(l.seasons)
				if not found or lt < best_t:
					best_t = lt
					found = true
		legs.append({"from": a_id, "to": b_id, "mode": "road", "dt": best_t, "danger": 1, "tile": Vector2i(i, 0)})
	return legs


## Arrival leftover-season cultivation efficiency at [param dest_id], applying `thien_the`
## Lantern Sky-Bridge Waystation bonus (`1 + A_cap(M=0.20, c_a=0.5) < 1.20`).
static func arrival_cultivation_efficiency(gd: GameData, db: WorldDB, dest_id: String) -> float:
	var eta_base: float = clampf(float(gd.file(RULES_FILE).get("partial_season_efficiency", 1.0)), 0.0, 1.0)
	if db == null or dest_id == "" or db.count(GreatProjects.TABLE) == 0:
		return eta_base
	var gp_eta: Dictionary = GreatProjects.travel_arrival_eta_mult(gd, db, dest_id)
	return eta_base * float(gp_eta.mult)


## Applies `thien_the` (mountain/karst/highland/gorge `c_t` & province hazard `h[d_t]`) and `hai_de`
## (coastal/river port route time & storm hazard) Great Project modifiers to a tile step array
## before Formula E stretches are computed (`great-projects.md` Rule 3, F4).
static func apply_great_project_steps(
	gd: GameData,
	db: WorldDB,
	steps: Array,
	how: String,
	from_place: Dictionary = {},
	dest_place: Dictionary = {}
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
	# Also collect origin & destination province modifiers for coastal/river anchor and synthetic fixtures.
	var end_provs: Array[String] = []
	for ep in [from_place, dest_place]:
		var epid: String = str(ep.get("province_id", ""))
		if epid != "" and not end_provs.has(epid):
			end_provs.append(epid)
	var out: Array = []
	out.resize(steps.size())
	for idx in steps.size():
		var st: Dictionary = (steps[idx] as Dictionary).duplicate()
		var mode: String = str(st.get("mode", "wilderness"))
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
				var bid: int = tg.biome_at(tv)
				biome_name = str(legend.get(str(bid), "")).to_lower().replace(" ", "_")
			var reg_cid: int = tg._grid.region(tv.x, tv.y) if tg._grid != null else -1
			var rid_s: String = str(cid_to_rid.get(reg_cid, ""))
			if rid_s != "" and by_reg.has(rid_s):
				mod_entry = by_reg[rid_s]
		# Anchor port bonus for sea/river routes touching a `hai_de` port endpoint.
		var port_t: float = float(mod_entry.get("port_time_mult", 1.0))
		var port_h: float = float(mod_entry.get("port_hazard_mult", 1.0))
		if mode == "sea" or mode == "river" or mode == "lane":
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
			elif (mode == "sea" or mode == "river" or mode == "lane") and port_t < 1.0:
				dt_v *= port_t
		var hz_mult: float = float(mod_entry.get("hazard_mult", 1.0))
		if (mode == "sea" or mode == "river" or mode == "lane") and port_h < hz_mult:
			hz_mult = port_h
		if hz_mult < 1.0:
			if hz_v < 0.0:
				var hz_arr: Array = gd.file(RULES_FILE).get("hazard_per_season", [0.15, 0.35, 0.7, 1.2])
				var d_i: int = clampi(int(st.get("danger", 1)) - 1, 0, hz_arr.size() - 1)
				hz_v = float(hz_arr[d_i])
			hz_v *= hz_mult
			st["hazard"] = hz_v
		st["dt"] = dt_v
		out[idx] = st
	return out


## Plans a journey from [param c]'s current place to [param dest_id] by [param how]
## (`"ground"`, `"flight"`, or `"teleport"`) with optional departure talisman toggles
## `{use_suc_dia: bool, use_an_than: bool}` (default both `false`).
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
	var here: Dictionary = db.get_record("places", c.location_id)
	var dest: Dictionary = db.get_record("places", dest_id)
	if here.is_empty() or dest.is_empty():
		return {"ok": false, "code": "unknown_place", "reason": "unknown origin or destination"}
	if dest_id == c.location_id:
		return {"ok": false, "code": "same_place", "reason": "You are already at %s." % str(here.get("name", dest_id))}
	var is_tp: bool = (how == "teleport")
	var val: Dictionary = validate_talisman_opts(gd, db, c, talisman_opts, is_tp)
	if not bool(val.ok):
		return val

	if is_tp:
		if not bool(here.get("array", false)) or not bool(dest.get("array", false)):
			return {"ok": false, "code": "no_array", "reason": "A jump needs a teleport array here and at the destination."}
		var tp_cfg: Dictionary = gd.file(RULES_FILE).get("teleport", {})
		var d_tiles: int = maxi(absi(int(here.tile[0]) - int(dest.tile[0])), absi(int(here.tile[1]) - int(dest.tile[1])))
		var frac: float = minf(float(tp_cfg.get("fee_base_frac", 0.05)) + float(tp_cfg.get("fee_per_tile_frac", 0.0005)) * float(d_tiles), float(tp_cfg.get("fee_frac_max", 0.3)))
		var lt_max: float = float(gd.realm_budget(c.realm_index).get("linh_thach_max", 0))
		var jump_s: float = float(tp_cfg.get("jump_seasons", 0.05))
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"dest_id": dest_id,
			"how": "teleport",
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
			"route_path": [c.location_id, dest_id],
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
				return {"ok": false, "code": "cannot_fly", "reason": "You cannot fly yet: flight opens at %s." % str(gd.realm(1).name)}
		var trip: Dictionary = tg.trip(
			Vector2i(int(here.tile[0]), int(here.tile[1])),
			Vector2i(int(dest.tile[0]), int(dest.tile[1])),
			how, f_base, fly_speed
		)
		if not trip.is_empty():
			var gp_steps: Array = apply_great_project_steps(gd, db, trip.steps, how, here, dest)
			var res: Dictionary = plan_tiles(gd, gp_steps, tsp, talisman_opts, {
				"source_speed_factor": f_base,
				"fly_speed": fly_speed,
				"how": how,
			})
			if not bool(res.ok):
				return res
			var legs_str: PackedStringArray = []
			for m in res.by_mode:
				legs_str.append("%s %.2f" % [str(m), float(res.by_mode[m])])
			res["dest_id"] = dest_id
			res["how"] = how
			res["route_kind"] = "grid"
			res["path_tiles"] = Array(trip.tiles).duplicate()
			res["route_path"] = [c.location_id, dest_id]
			res["hops"] = "%d tiles: %s" % [trip.steps.size(), ", ".join(legs_str)]
			res["flown"] = float(trip.steps.size()) if how == "flight" else 0.0
			return res
		if how == "flight":
			return {"ok": false, "code": "no_route", "reason": "There is no flight path to %s." % str(dest.get("name", dest_id))}

	if how == "flight":
		return {"ok": false, "code": "no_route", "reason": "There is no flight path to %s." % str(dest.get("name", dest_id))}
	var route: Dictionary = quickest(db, c.location_id, dest_id, 1.0)
	if route.is_empty():
		return {"ok": false, "code": "no_route", "reason": "%s cannot be reached from %s." % [str(dest.get("name", dest_id)), str(here.get("name", c.location_id))]}
	var leg_tiles: Array = _quickest_legs(db, route.path)
	var lres: Dictionary = plan_tiles(gd, leg_tiles, tsp, talisman_opts, {"source_speed_factor": 1.0, "how": how})
	if not bool(lres.ok):
		return lres
	lres["dest_id"] = dest_id
	lres["how"] = how
	lres["route_kind"] = "links"
	lres["path_tiles"] = []
	lres["route_path"] = Array(route.path).duplicate()
	lres["hops"] = "%d leg(s)" % int(route.hops)
	lres["flown"] = 0.0
	lres["stretches"] = []
	lres["an_than_truncated"] = bool(lres.use_an_than) and int(lres.split.seasons) > int(_talisman_travel_knobs(gd).conceal_max_seasons)
	return lres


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
	var sd_res: Dictionary = {}
	var at_res: Dictionary = {}
	var lines: Array = []
	if use_suc_dia:
		order.append("suc_dia")
		sd_res = Talismans.consume_utility(c, gd, db, sheet, rng, "suc_dia")
		if bool(sd_res.get("used", false)):
			lines.append("Activated %s%s." % [str(sd_res.name), " (preserved)" if bool(sd_res.kept) else ""])
	if use_an_than:
		order.append("an_than")
		at_res = Talismans.consume_utility(c, gd, db, sheet, rng, "an_than")
		if bool(at_res.get("used", false)):
			lines.append("Activated %s%s." % [str(at_res.name), " (preserved)" if bool(at_res.kept) else ""])
	return {
		"order": order,
		"suc_dia": sd_res,
		"an_than": at_res,
		"lines": lines,
	}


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
