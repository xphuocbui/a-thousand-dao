extends RefCounted
## Yearly population/workforce dynamics (`yearly`) and seasonal province event rolls (`events`)
## for [Provinces].

const _Geo := preload("res://src/gameplay/world/provinces_geo.gd")

static var _ev_cfg_gd_id: int = 0
static var _ev_cfg_cache: Dictionary = {}
static var _ev_rng: RandomNumberGenerator = null


## F3, once a year (Stage 5): each settlement province's population moves toward its capacity while fed and safe, falls
## in famine and war, and stays within [pop_floor P0, max(C, P (1 - f_fam))]; its settlements' workforce follows P / P0.
static func yearly(gd: GameData, db: WorldDB) -> void:
	var c: Dictionary = _Geo.cfg(gd).get("population", {})
	var cap0: float = float(c.get("cap0", 0.2))
	var fam: float = float(c.get("famine_cover", 0.6))
	var f_fam: float = float(c.get("f_fam", 0.2))
	var g_rate: float = float(c.get("g", 0.03))
	var f_war: float = float(c.get("f_war", 0.05))
	var pop_floor: float = float(c.get("pop_floor", 0.3))
	var fam_denom: float = maxf(fam, 1e-9)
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
	var bundle: Dictionary = _Geo.prov_meta_bundle(gd, db)
	_Geo.sync_bstats_packed(gd, db, bundle)
	var b_capb: PackedFloat64Array = bundle.b_capb
	var n_regs: int = int(bundle.n_regs)
	var rid_to_ridx: Dictionary = bundle.rid_to_ridx
	var cover_by_ridx := PackedFloat64Array()
	cover_by_ridx.resize(n_regs)
	cover_by_ridx.fill(1.0)
	var war_ridx := PackedByteArray()
	war_ridx.resize(n_regs)
	var reg_pop := PackedFloat64Array()
	reg_pop.resize(n_regs)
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
			var wv_s: Variant = db.get_record("sects", hs).get("wars")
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
		var mods_v: Variant = v.get("modifiers")
		var has_mods: bool = mods_v is Array and not (mods_v as Array).is_empty()
		var cap: float = (
			p0 * (1.0 + cap0 + b_capb[set_pidx[si]]) * (_Geo.mult_of(v, "capacity", "") if has_mods else 1.0)
		)
		var cover: float = cover_by_ridx[ridx] if ridx >= 0 else 1.0
		var has_tide: bool = false
		if has_mods:
			for m in mods_v as Array:
				if str((m as Dictionary).get("event", "")) == "beast_tide":
					has_tide = true
					break
		var safe: bool = (ridx < 0 or war_ridx[ridx] == 0) and not has_tide
		var np: float = p
		if cover < fam:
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
		for pl in set_places[si] as Array:
			var loc_v: Variant = (pl as Dictionary).get("local")
			if loc_v is Dictionary:
				var loc: Dictionary = loc_v as Dictionary
				var pop0_v: Variant = loc.get("pop0")
				var pop0_f: float = float(pop0_v) if pop0_v != null else float(loc.get("pop", 0.0))
				if pop0_v == null:
					loc["pop0"] = pop0_f
				loc["pop"] = snappedf(pop0_f * ratio, 0.001)
	for ri in n_regs:
		var r_rec: Variant = reg_recs_by_ridx[ri]
		if r_rec is Dictionary:
			(r_rec as Dictionary)["pop_units"] = reg_pop[ri]
	bundle["pop_units_ready"] = true
	WorldEconomy.invalidate_wset(db)
	SectWorks.invalidate_prod_cands(db)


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
	var ec: Dictionary = _Geo.cfg(gd).get("events", {})
	var ev_all: Array = []
	var ev_all_names := PackedStringArray()
	var ev_all_chances := PackedFloat64Array()
	var ev_all_bytes: Array = []
	var ev_any_idx := PackedInt32Array()
	var ev_names_utf8 := PackedByteArray()
	var ev_offsets := PackedInt32Array()
	var ev_wild_mask := PackedByteArray()
	var ev_name_to_idx: Dictionary = {}
	for ev in ec.get("kinds", {}):
		var e: Dictionary = ec.kinds[ev]
		var ev_s_k: String = str(ev)
		var ev_bytes: PackedByteArray = ev_s_k.to_utf8_buffer()
		var is_set_ev: bool = str(e.get("where", "any")) == "settlement"
		var idx_e: int = ev_all.size()
		ev_all.append(
			[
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
				str(e.get("news", "%s: %s."))
			]
		)
		ev_all_names.append(ev_s_k)
		ev_all_chances.append(float(e.get("chance", 0.0)))
		ev_all_bytes.append(ev_bytes)
		ev_offsets.append(ev_names_utf8.size())
		ev_names_utf8.append_array(ev_bytes)
		ev_wild_mask.append(0 if is_set_ev else 1)
		ev_name_to_idx[ev_s_k] = idx_e
		if not is_set_ev:
			ev_any_idx.append(idx_e)
	ev_offsets.append(ev_names_utf8.size())
	_ev_cfg_cache = {
		"log_ev": bool(ec.get("log", true)),
		"ev_all": ev_all,
		"ev_all_names": ev_all_names,
		"ev_all_chances": ev_all_chances,
		"ev_all_bytes": ev_all_bytes,
		"ev_any_idx": ev_any_idx,
		"ev_names_utf8": ev_names_utf8,
		"ev_offsets": ev_offsets,
		"ev_wild_mask": ev_wild_mask,
		"ev_name_to_idx": ev_name_to_idx,
		"n_ev_all": ev_all.size(),
		"n_ev_any": ev_any_idx.size(),
	}
	_ev_cfg_gd_id = gid
	return _ev_cfg_cache


static func _age_prov_mods(
	v: Dictionary,
	ev_name_to_idx: Dictionary
) -> Vector2i:
	var mods_v: Variant = v.get("modifiers")
	var mask: int = 0
	var has_mods_e: bool = false
	if mods_v is Array and not (mods_v as Array).is_empty():
		var keep: Array = []
		for m in mods_v as Array:
			var md: Dictionary = m as Dictionary
			var ms: int = int(md.get("seasons", -1))
			if ms < 0 or ms > 1:
				if ms > 1:
					md["seasons"] = ms - 1
				keep.append(md)
				var eiv: Variant = ev_name_to_idx.get(str(md.get("event", "")))
				if eiv != null:
					mask |= (1 << int(eiv))
		v["modifiers"] = keep
		has_mods_e = not keep.is_empty()
	return Vector2i(mask, 1 if has_mods_e else 0)


## Event/population helper `apply_event_hits` for [Provinces].
static func apply_event_hits(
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
	track_native_masks: bool
) -> void:
	var log_ev: bool = bool(evc.log_ev)
	var ev_all: Array = evc.ev_all
	var ev_all_names: PackedStringArray = evc.ev_all_names
	var all_v: Array = bundle.all_v
	var all_vid: PackedStringArray = bundle.all_vid
	var mod_flags: PackedByteArray = bundle.mod_flags
	bundle["mod_flags"] = PackedByteArray()
	var ev_active_mask: PackedByteArray = bundle.ev_active_mask
	if track_native_masks:
		bundle["ev_active_mask"] = PackedByteArray()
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
		mods.append(
			{
				"stat": row[5],
				"scope": row[6],
				"kind": "inc",
				"value": float(row[4]) * soften,
				"seasons": int(row[7]),
				"event": ev_s,
				"source": row[8]
			}
		)
		v["modifiers"] = mods
		if track_native_masks:
			if mod_flags[hi] == 0:
				mod_active_list.append(hi)
			if ei < 8:
				ev_active_mask[hi] = ev_active_mask[hi] | (1 << ei)
		mod_flags[hi] = 1
		var ruin_ch: float = float(row[9])
		if ruin_ch > 0.0:
			ev_rng.seed = RngUtils.stable_hash("%s|%s|%d|%s|ruin" % [seed_s, vid, abs_s, ev_s])
			if ev_rng.randf() < ruin_ch * soften:
				var live: Array = []
				if bv_e is Array:
					for b in bv_e as Array:
						if str((b as Dictionary).state) == "active" and str((b as Dictionary).kind) != "warding_wall":
							live.append(b)
				if not live.is_empty():
					var ruined_b: Dictionary = live[RngUtils.keyed_index(
						"%s|%s|%d|pick" % [seed_s, vid, abs_s], live.size()
					)]
					ruined_b["state"] = "ruined"
					ProvinceBuildings.invalidate_proj(db, vid)
					ProvinceBuildings.on_province_buildings_changed(
						gd, db, v, ProvinceBuildings.kind(gd, str(ruined_b.kind)).has("value_per_member")
					)
		if log_ev:
			var prov_name: String = str(v.get("name", vid))
			var pe_key: String = "history.province_event"
			if ev_s == "blight":
				pe_key = "history.province_blight"
			elif ev_s == "raid":
				pe_key = "history.province_raid"
			elif ev_s == "beast_tide":
				pe_key = "history.province_beast_tide"
			db.log_event(
				year,
				season_i,
				"province_" + ev_s,
				str(row[10]) % [prov_name, row[8]],
				[],
				[],
				[],
				{
					"newsworthy": true,
					"province_id": vid,
					"event": ev_s,
					"text_key": pe_key,
					"text_params": {"province": prov_name, "source": str(row[8])},
				}
			)
		if ev_s == "beast_tide":
			GreatProjects.enqueue_shock(db, vid, "beast_tide")
		elif ev_s == "raid":
			GreatProjects.enqueue_shock(db, vid, "war_raid")
	bundle["mod_flags"] = mod_flags
	if track_native_masks:
		bundle["ev_active_mask"] = ev_active_mask


## Event/population helper `events` for [Provinces].
static func events(gd: GameData, db: WorldDB, year: int, season_i: int, trusted_mod_flags: bool = false) -> void:
	var evc: Dictionary = _ev_cfg_bundle(gd)
	var seed_s: String = str(db.get_record("world", "w_meta").get("seed", ""))
	var spy: int = (
		maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
		if (gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"))
		else 4
	)
	var abs_s: int = year * spy + season_i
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
	var n_pv: int = db.count(_Geo.TABLE)
	var bundle: Dictionary = _Geo.prov_meta_bundle(gd, db)
	var all_v: Array = bundle.all_v
	var all_vid: PackedStringArray = bundle.all_vid
	var all_is_set: PackedByteArray = bundle.all_is_set
	var n_all: int = all_v.size()
	var mod_flags: PackedByteArray = bundle.mod_flags
	var skip_clean_mods: bool = (
		trusted_mod_flags
		and bool(bundle.get("mod_flags_seeded", false))
		and int(bundle.get("last_ev_abs", -999999)) + 1 == abs_s
	)

	if n_all > 0 and n_ev_all > 0 and n_ev_all <= 8 and _Geo._WorldSimBackend.is_native_available():
		var geo_bundle: Dictionary = _Geo._WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty() and int(geo_bundle.n_provs) == n_all:
			var ev_active_mask: PackedByteArray = bundle.ev_active_mask
			bundle["ev_active_mask"] = PackedByteArray()
			bundle["mod_flags"] = PackedByteArray()
			var ev_name_to_idx: Dictionary = evc.ev_name_to_idx
			if skip_clean_mods and bool(bundle.get("ev_native_seeded", false)):
				var next_active: Array = []
				for pi_v in bundle.mod_active_list as Array:
					var i: int = int(pi_v)
					var res: Vector2i = _age_prov_mods(all_v[i], ev_name_to_idx)
					ev_active_mask[i] = res.x
					mod_flags[i] = res.y
					if res.y != 0:
						next_active.append(i)
				bundle["mod_active_list"] = next_active
			else:
				ev_active_mask.fill(0)
				var mod_active_list: Array = bundle.mod_active_list
				mod_active_list.clear()
				for i in n_all:
					var res: Vector2i = _age_prov_mods(all_v[i], ev_name_to_idx)
					ev_active_mask[i] = res.x
					mod_flags[i] = res.y
					if res.y != 0:
						mod_active_list.append(i)
			bundle["ev_active_mask"] = ev_active_mask
			bundle["mod_flags"] = mod_flags
			var native_hits: PackedInt32Array = _Geo._WorldSimBackend.roll_province_events(
				geo_bundle.geo,
				abs_s,
				ev_active_mask,
				evc.ev_names_utf8,
				evc.ev_offsets,
				ev_all_chances,
				evc.ev_wild_mask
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
				apply_event_hits(gd, db, year, season_i, abs_s, seed_s, evc, bundle, ev_rng, hi_arr, he_arr, true)
			bundle["mod_flags_valid"] = true
			bundle["mod_flags_seeded"] = true
			bundle["ev_native_seeded"] = true
			bundle["last_ev_abs"] = abs_s
			return

	bundle["ev_native_seeded"] = false
	var ph_entry: Variant = _Geo.prov_hash_cache.get(db_id)
	var prov_h_arr: PackedInt64Array
	if ph_entry is Array and str((ph_entry as Array)[0]) == seed_s and int((ph_entry as Array)[1]) == n_pv:
		prov_h_arr = (ph_entry as Array)[2] as PackedInt64Array
	else:
		var h_seed_pipe: int = RngUtils.stable_hash(seed_s + "|")
		prov_h_arr = PackedInt64Array()
		prov_h_arr.resize(n_all)
		for i in n_all:
			prov_h_arr[i] = RngUtils.stable_hash_continue(h_seed_pipe, all_vid[i] + "|")
		_Geo.prov_hash_cache[db_id] = [seed_s, n_pv, prov_h_arr]
	var s_abs_bytes: PackedByteArray = ("%d|" % abs_s).to_utf8_buffer()
	var hits_i := PackedInt32Array()
	var hits_e := PackedInt32Array()
	bundle["mod_flags"] = PackedByteArray()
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
					if ms < 0 or ms > 1:
						if ms > 1:
							md["seasons"] = ms - 1
						keep.append(md)
				v["modifiers"] = keep
				has_mods_e = not keep.is_empty()
			mod_flags[i] = 1 if has_mods_e else 0
		var h_prov: int = _fnv_bytes_fast(prov_h_arr[i], s_abs_bytes)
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
			ev_rng.seed = _fnv_bytes_fast(h_prov, ev_all_bytes[ei] as PackedByteArray)
			if ev_rng.randf() < ev_all_chances[ei]:
				hits_i.append(i)
				hits_e.append(ei)
	bundle["mod_flags"] = mod_flags
	if not hits_i.is_empty():
		apply_event_hits(gd, db, year, season_i, abs_s, seed_s, evc, bundle, ev_rng, hits_i, hits_e, false)
	bundle["mod_flags_valid"] = true
	bundle["mod_flags_seeded"] = true
	bundle["last_ev_abs"] = abs_s
