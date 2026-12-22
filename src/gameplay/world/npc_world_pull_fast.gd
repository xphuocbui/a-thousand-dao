class_name NpcWorldPullFast
extends RefCounted
## High-speed version-gated & WeakRef-cached snapshot builder backing [NpcWorldPull].
##
## Splits per-DB static place geometry caching and incremental per-section dynamic snapshot
## caching (`secret_realms`, `sects`, `wars`, `auctions`, `evergreen_cycles`, `unclaimed_relics`,
## `scripted_hubs`, and derived O(1) lookup tables) out of `npc_world_pull.gd` so unchanged
## sub-tables preserve exact `is_same()` object identity with zero redundant allocations,
## sorting, or `EvergreenWorldCycles` deep copies.
##
## Invalidation contract:
## - Static place cache is keyed on `(WeakRef(db), is_same(places_tbl), is_same(markets_tbl),
##   n_places, n_markets, db.places_version(), geo_ver, geo_ver_all)`.
## - Every dynamic sub-table verifies live table/array signatures every call so even in-place
##   record mutations without a version bump invalidate immediately.
## - Returned snapshot shells are shallow-copied (`duplicate(false)`) so callers can never mutate
##   cached top-level state; all cached sub-containers are strictly read-only across `src/`.
## - Zero `db._*` private accesses, zero `bool(String)` casts, zero `Packed*Array` COW hazards.

## Season half-window around `abs_season` for active/imminent `ScriptedWorldEvents` regional hubs.
const SCRIPTED_HUB_WINDOW_SEASONS: int = 8

const _MAX_CACHE_ENTRIES: int = 16
const _MAX_GD_ENTRIES: int = 8
const _INF_POS: int = 4611686018427387904
const _INF_NEG: int = -4611686018427387904

const _LEGENDARY_RARITIES := {
	"legendary": true,
	"mythic": true,
	"celestial": true,
	"tien_pham": true,
	"cuc_pham": true,
}

static var _snap_cache_by_db: Dictionary = {}
static var _swe_index_by_gd: Dictionary = {}


## Evicts cached per-WorldDB dynamic snapshot entries. When [param db_id] is `< 0`, clears all entries.
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_snap_cache_by_db.clear()
		return
	_snap_cache_by_db.erase(db_id)


## Builds or incrementally updates the per-season world-pull snapshot for [param db] and
## [param gd] at [param abs_season] using pre-resolved static place cache [param sc] and
## [param places_tbl]. Performs zero mutations and preserves 100% bit-exact parity.
static func build_snapshot_with_sc(
	db: WorldDB, gd: GameData, abs_season: int, sc: Dictionary, places_tbl: Dictionary
) -> Dictionary:
	if db == null:
		return empty_snapshot(abs_season)

	var db_id: int = db.get_instance_id()
	var world_tbl: Dictionary = db.table_view("world")
	var sects_tbl: Dictionary = db.table_view("sects")
	var auctions_tbl: Dictionary = db.table_view(MarketAuctions.TABLE)

	var meta_v: Variant = world_tbl.get("w_meta", null)
	var seed_s: String = _str_field(meta_v as Dictionary, "seed") if meta_v is Dictionary else ""

	var place_region: Dictionary = sc["place_region"] as Dictionary
	var place_by_cid: Dictionary = sc["place_by_cid"] as Dictionary
	var safe_by_region: Dictionary = sc["safe_by_region"] as Dictionary

	var st_v: Variant = _snap_cache_by_db.get(db_id, null)
	var st: Dictionary
	var valid_st: bool = false
	if st_v is Dictionary:
		var cand: Dictionary = st_v as Dictionary
		var wr_v: Variant = cand.get("db_ref", null)
		if wr_v is WeakRef and is_same((wr_v as WeakRef).get_ref(), db):
			st = cand
			valid_st = true
	if not valid_st:
		st = _new_snap_cache_entry(db)
		prune_weak_cache(_snap_cache_by_db, _MAX_CACHE_ENTRIES)
		_snap_cache_by_db[db_id] = st

	var sc_changed: bool = not is_same(st["sc_ref"], sc)

	# 1b) Dynamic open secret-realm sites (interval-cached by exact cycle flip season).
	var sr_changed: bool = _update_sr_base(st, sc, places_tbl, place_region, abs_season, seed_s, sc_changed)

	# 2) Sects HQ index, active sect seats, and synthetic `sect.wars` fallback tracker.
	var sects_changed: bool = _update_sects(st, sc, sects_tbl, places_tbl, sc_changed)

	# 3) Active SectPolitics wars (`world:w_wars` + fallback `sects[].wars`).
	var wars_changed: bool = _update_wars(
		st, sc, world_tbl, places_tbl, place_region, safe_by_region, abs_season, sc_changed or sects_changed
	)

	# 4) Live MarketAuctions venues (`auctions` table `"announced"` / `"open"`).
	var auc_live_changed: bool = _update_live_auctions(st, sc, auctions_tbl, places_tbl, place_region, abs_season, sc_changed)

	# 5) EvergreenWorldCycles active cycles (zero duplicate(true) read directly from `world`).
	var cyc_changed: bool = _update_cycles_and_merges(
		st, sc, world_tbl, places_tbl, place_region, abs_season, sc_changed or sr_changed or auc_live_changed
	)

	# 6) Unclaimed / lost named & unique relics (O(k_unclaimed) via WorldDB index).
	var relics_changed: bool = _update_relics(st, db, sc, places_tbl, place_region, sc_changed)

	# 7) ScriptedWorldEvents active/imminent regional hubs.
	var hubs_changed: bool = _update_scripted_hubs(st, sc, gd, world_tbl, places_tbl, place_region, place_by_cid, abs_season, sc_changed)

	# 8) Rebuild derived O(1) lookup tables only when their direct inputs changed.
	var sr_merged_changed: bool = bool(st["sr_merged_changed"])
	var auc_merged_changed: bool = bool(st["auc_merged_changed"])
	var trn_changed: bool = bool(st["trn_changed"])

	var any_active_changed: bool = sc_changed or sr_merged_changed or auc_merged_changed or trn_changed or relics_changed
	if any_active_changed or not bool(st["has_snap"]):
		if sr_merged_changed or not bool(st["has_snap"]):
			var sr_p2c := {}
			for raw_sr in st["secret_realms"] as Array:
				var sr_d: Dictionary = raw_sr as Dictionary
				var spid: String = sr_d["place_id"] as String
				if not sr_p2c.has(spid):
					sr_p2c[spid] = sr_d["cycle_id"] as String
			st["sr_place_to_cycle"] = sr_p2c

		if auc_merged_changed or not bool(st["has_snap"]):
			var auc_p2i := {}
			for raw_au in st["auction_venues"] as Array:
				var au_d: Dictionary = raw_au as Dictionary
				var apid_m: String = au_d["place_id"] as String
				if not auc_p2i.has(apid_m):
					auc_p2i[apid_m] = au_d["auction_id"] as String
			st["auc_place_to_id"] = auc_p2i

		if relics_changed or not bool(st["has_snap"]):
			var rel_p2i := {}
			var rel_ids := {}
			for raw_rl in st["unclaimed_relics"] as Array:
				var rl_d: Dictionary = raw_rl as Dictionary
				var rpid: String = rl_d["place_id"] as String
				var riid: String = rl_d["item_id"] as String
				if riid != "":
					rel_ids[riid] = true
				if not rel_p2i.has(rpid):
					rel_p2i[rpid] = riid
			st["relic_place_to_item"] = rel_p2i
			st["relic_id_set"] = rel_ids

		var active_cyc := {}
		for raw_sr in st["secret_realms"] as Array:
			var scid: String = (raw_sr as Dictionary)["cycle_id"] as String
			if scid != "":
				active_cyc[scid] = true
		for riid in st["relic_id_set"] as Dictionary:
			active_cyc[riid] = true
		for raw_auc_c in st["auction_venues"] as Array:
			var a_cid: String = (raw_auc_c as Dictionary)["auction_id"] as String
			if a_cid != "":
				active_cyc[a_cid] = true
		for raw_trn_c in st["tournaments"] as Array:
			var t_cid: String = (raw_trn_c as Dictionary)["cycle_id"] as String
			if t_cid != "":
				active_cyc[t_cid] = true
		st["active_cycle_ids"] = active_cyc

	if (
		not bool(st["has_snap"])
		or sc_changed
		or sr_changed
		or sects_changed
		or wars_changed
		or auc_live_changed
		or cyc_changed
		or relics_changed
		or hubs_changed
		or any_active_changed
	):
		var secret_realms: Array = st["secret_realms"] as Array
		var unclaimed_relics: Array = st["unclaimed_relics"] as Array
		var auction_venues: Array = st["auction_venues"] as Array
		var tournaments: Array = st["tournaments"] as Array
		var scripted_hubs: Array = st["scripted_hubs"] as Array
		var top_ids: Array[String] = sc["high_qi_places"] as Array[String]
		var market_places_arr: Array[String] = sc["market_places"] as Array[String]
		var sect_places_arr: Array[String] = st["sect_places"] as Array[String]
		var sr_n: int = secret_realms.size()
		var relic_n: int = unclaimed_relics.size()

		st["snap"] = {
			"abs_season": abs_season,
			"auction_venues": auction_venues,
			"war_fronts": st["war_fronts"],
			"all_war_places": st["all_war_places"],
			"unclaimed_relics": unclaimed_relics,
			"secret_realms": secret_realms,
			"tournaments": tournaments,
			"crises": st["crises"],
			"scripted_hubs": scripted_hubs,
			"high_qi_places": top_ids,
			"market_places": market_places_arr,
			"_static_cache": sc,
			"_place_region": place_region,
			"_place_qi": sc["place_qi"],
			"_place_danger": sc["place_danger"],
			"_safe_places": sc["safe_places"],
			"_safe_places_by_region": safe_by_region,
			"_high_qi_by_region": sc.get("high_qi_by_region", {}),
			"_auction_place_set": st["auc_place_set"],
			"_auction_region_set": st["auc_region_set"],
			"_war_place_set": st["war_place_set"],
			"_war_region_set": st["war_region_set"],
			"_relic_place_set": st["relic_place_set"],
			"_relic_region_set": st["relic_region_set"],
			"_sr_place_set": st["sr_place_set"],
			"_sr_region_set": st["sr_region_set"],
			"_trn_place_set": st["trn_place_set"],
			"_trn_region_set": st["trn_region_set"],
			"_crisis_place_set": st["crisis_place_set"],
			"_crisis_region_set": st["crisis_region_set"],
			"_hub_place_set": st["hub_place_set"],
			"_hub_region_set": st["hub_region_set"],
			"_market_place_set": sc["market_set"],
			"_sect_hq": st["sect_hq"],
			"_sect_places": sect_places_arr,
			"_median_qi": float(sc["median_qi"]),
			"_top_qi": float(sc["top_qi"]),
			"_top_qi_85": float(sc["top_qi_85"]),
			"_has_aucs": not auction_venues.is_empty(),
			"_has_srs": sr_n > 0,
			"_sr_base_pull": (1.00 + minf(0.35, 0.15 * float(sr_n - 1))) if sr_n > 0 else 0.0,
			"_has_relics": relic_n > 0,
			"_relic_base_pull": (0.85 + minf(0.40, 0.08 * float(relic_n))) if relic_n > 0 else 0.0,
			"_has_trns": not tournaments.is_empty(),
			"_has_hubs": not scripted_hubs.is_empty(),
			"_has_hq": not top_ids.is_empty(),
			"_has_mkts": not market_places_arr.is_empty(),
			"_has_sects": not sect_places_arr.is_empty(),
			"_active_cycle_ids": st["active_cycle_ids"],
			"_sr_place_to_cycle": st["sr_place_to_cycle"],
			"_relic_place_to_item": st["relic_place_to_item"],
			"_relic_id_set": st["relic_id_set"],
			"_auc_place_to_id": st["auc_place_to_id"],
		}
		st["sc_ref"] = sc
		st["has_snap"] = true

	var out_snap: Dictionary = (st["snap"] as Dictionary).duplicate(false)
	out_snap["abs_season"] = abs_season
	return out_snap


# --- Section Builders & Validators ----------------------------------------------------------------


static func _new_snap_cache_entry(db: WorldDB) -> Dictionary:
	var empty_str: Array[String] = []
	return {
		"db_ref": weakref(db),
		"sc_ref": null,
		"has_snap": false,
		"snap": {},
		# 1b) sr_base
		"sr_seed": "",
		"sr_valid_from": _INF_POS,
		"sr_valid_until": _INF_NEG,
		"sr_cand_meta": [],
		"sr_base": [],
		"sr_base_seen": {},
		"sr_base_p_set": {},
		"sr_base_r_set": {},
		# 2) sects
		"sects_tbl_ref": null,
		"n_sects": -1,
		"sect_sig": [],
		"sect_hq": {},
		"sect_places": empty_str.duplicate(),
		"sects_with_wars": [],
		# 3) wars
		"war_sig": [],
		"war_sw_sig": [],
		"war_fronts": {},
		"all_war_places": empty_str.duplicate(),
		"war_place_set": {},
		"war_region_set": {},
		# 4) live auctions
		"auc_tbl_ref": null,
		"n_auctions": -1,
		"auc_live_sig": [],
		"auc_live": [],
		"auc_live_seen": {},
		"auc_live_p_set": {},
		"auc_live_r_set": {},
		# 5) evergreen cycles + merged secret_realms / auction_venues / tournaments / crises
		"cyc_sig": [],
		"secret_realms": [],
		"sr_place_set": {},
		"sr_region_set": {},
		"auction_venues": [],
		"auc_place_set": {},
		"auc_region_set": {},
		"tournaments": [],
		"trn_place_set": {},
		"trn_region_set": {},
		"crises": [],
		"crisis_place_set": {},
		"crisis_region_set": {},
		"sr_merged_changed": true,
		"auc_merged_changed": true,
		"trn_changed": true,
		# 6) relics
		"rel_sig": [],
		"unclaimed_relics": [],
		"relic_place_set": {},
		"relic_region_set": {},
		# 7) scripted hubs
		"hub_sig": [],
		"scripted_hubs": [],
		"hub_place_set": {},
		"hub_region_set": {},
		# 8) derived lookup dicts
		"sr_place_to_cycle": {},
		"auc_place_to_id": {},
		"relic_place_to_item": {},
		"relic_id_set": {},
		"active_cycle_ids": {},
	}


static func _update_sr_base(
	st: Dictionary,
	sc: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	abs_season: int,
	seed_s: String,
	sc_changed: bool
) -> bool:
	var sr_candidates: Array[String] = sc["sr_candidates"] as Array[String]
	var prev_meta: Array = st["sr_cand_meta"] as Array
	var n_cand: int = sr_candidates.size()
	var can_reuse: bool = (
		not sc_changed
		and bool(st["has_snap"])
		and (st["sr_seed"] as String) == seed_s
		and prev_meta.size() == n_cand
		and abs_season >= int(st["sr_valid_from"])
		and abs_season < int(st["sr_valid_until"])
	)
	if can_reuse:
		for i in n_cand:
			var pid: String = sr_candidates[i]
			var meta: Array = prev_meta[i] as Array
			var pl_v: Variant = places_tbl.get(pid, null)
			if not (pl_v is Dictionary):
				if bool(meta[0]):
					can_reuse = false
					break
				continue
			var pl: Dictionary = pl_v as Dictionary
			var is_hid: bool = is_truthy(pl.get("hidden", null))
			if is_hid != bool(meta[1]) or not bool(meta[0]):
				can_reuse = false
				break
			if is_hid:
				continue
			var cyc_v: Variant = pl.get("cycle", null)
			var has_cyc: bool = cyc_v is Dictionary and not (cyc_v as Dictionary).is_empty()
			if has_cyc != bool(meta[2]):
				can_reuse = false
				break
			if has_cyc:
				var cy: Dictionary = cyc_v as Dictionary
				var every_v: Variant = cy.get("every_seasons", 120)
				var every: int = maxi(1, int(every_v) if every_v != null else 120)
				var open_v: Variant = cy.get("open_seasons", 4)
				var open_n: int = int(open_v) if open_v != null else 4
				var pl_name: String = _str_field(pl, "name")
				if every != int(meta[3]) or open_n != int(meta[4]) or pl_name != (meta[5] as String):
					can_reuse = false
					break
		if can_reuse:
			return false

	# Reuse previously computed phase_offset when `(sc, seed_s, pid, pl_name, every)` matches.
	var reuse_offsets: bool = not sc_changed and (st["sr_seed"] as String) == seed_s and prev_meta.size() == n_cand
	var new_meta: Array = []
	new_meta.resize(n_cand)
	var sr_base: Array = []
	var sr_seen := {}
	var sr_p_set := {}
	var sr_r_set := {}
	var v_from: int = _INF_NEG
	var v_until: int = _INF_POS

	for i in n_cand:
		var pid: String = sr_candidates[i]
		var pl_v: Variant = places_tbl.get(pid, null)
		if not (pl_v is Dictionary):
			new_meta[i] = [false, false, false, 0, 0, "", 0]
			continue
		var pl: Dictionary = pl_v as Dictionary
		if is_truthy(pl.get("hidden", null)):
			new_meta[i] = [true, true, false, 0, 0, "", 0]
			continue
		var is_open: bool = true
		var cyc_v: Variant = pl.get("cycle", null)
		if cyc_v is Dictionary and not (cyc_v as Dictionary).is_empty():
			var cy: Dictionary = cyc_v as Dictionary
			var every_v: Variant = cy.get("every_seasons", 120)
			var every: int = maxi(1, int(every_v) if every_v != null else 120)
			var open_v: Variant = cy.get("open_seasons", 4)
			var open_n: int = int(open_v) if open_v != null else 4
			var pl_name: String = _str_field(pl, "name")
			var offset: int
			if reuse_offsets:
				var pm: Array = prev_meta[i] as Array
				if bool(pm[2]) and int(pm[3]) == every and (pm[5] as String) == pl_name:
					offset = int(pm[6])
				else:
					offset = RngUtils.keyed_index("%s:cycle:%s" % [seed_s, pl_name], every)
			else:
				offset = RngUtils.keyed_index("%s:cycle:%s" % [seed_s, pl_name], every)
			var phase: int = posmod(abs_season + offset, every)
			is_open = phase < open_n
			if open_n <= 0:
				pass
			elif open_n >= every:
				pass
			elif is_open:
				var lo_s: int = abs_season - phase
				var hi_s: int = abs_season + (open_n - phase)
				if lo_s > v_from:
					v_from = lo_s
				if hi_s < v_until:
					v_until = hi_s
			else:
				var lo_c: int = abs_season - (phase - open_n)
				var hi_c: int = abs_season + (every - phase)
				if lo_c > v_from:
					v_from = lo_c
				if hi_c < v_until:
					v_until = hi_c
			new_meta[i] = [true, false, true, every, open_n, pl_name, offset]
		else:
			new_meta[i] = [true, false, false, 0, 0, "", 0]

		if is_open:
			var site_key: String = "site:" + pid
			if not sr_seen.has(site_key):
				sr_seen[site_key] = true
				var rid_v: Variant = place_region.get(pid, "")
				var rid: String = rid_v as String if rid_v is String else str(rid_v)
				sr_base.append({
					"place_id": pid,
					"cycle_id": "open_site:" + pid,
					"cycle_type": "secret_realm",
					"region_id": rid,
				})
				sr_p_set[pid] = true
				if rid != "":
					sr_r_set[rid] = true

	st["sr_seed"] = seed_s
	st["sr_valid_from"] = v_from
	st["sr_valid_until"] = v_until
	st["sr_cand_meta"] = new_meta

	var prev_base: Array = st["sr_base"] as Array
	if not sc_changed and bool(st["has_snap"]) and prev_base.size() == sr_base.size():
		var same_base: bool = true
		for i in sr_base.size():
			var a: Dictionary = prev_base[i] as Dictionary
			var b: Dictionary = sr_base[i] as Dictionary
			if (a["place_id"] as String) != (b["place_id"] as String) or (a["region_id"] as String) != (b["region_id"] as String):
				same_base = false
				break
		if same_base:
			return false

	st["sr_base"] = sr_base
	st["sr_base_seen"] = sr_seen
	st["sr_base_p_set"] = sr_p_set
	st["sr_base_r_set"] = sr_r_set
	return true


static func _update_sects(
	st: Dictionary, sc: Dictionary, sects_tbl: Dictionary, places_tbl: Dictionary, sc_changed: bool
) -> bool:
	var n_sects: int = sects_tbl.size()
	var prev_sig: Array = st["sect_sig"] as Array
	var can_reuse: bool = (
		not sc_changed
		and bool(st["has_snap"])
		and is_same(st["sects_tbl_ref"], sects_tbl)
		and int(st["n_sects"]) == n_sects
		and prev_sig.size() == n_sects
	)
	if can_reuse:
		var idx: int = 0
		for raw_sid in sects_tbl:
			var sig: Array = prev_sig[idx] as Array
			idx += 1
			var sv: Variant = sects_tbl[raw_sid]
			if not (sv is Dictionary):
				if sig[0] != null or raw_sid != sig[1]:
					can_reuse = false
					break
				continue
			var srec: Dictionary = sv as Dictionary
			var sid: String = raw_sid as String if raw_sid is String else _str_field(srec, "id")
			if sid == "" and not (raw_sid is String):
				sid = str(raw_sid)
			var hq: String = _str_field(srec, "hq_place_id")
			var st_s: String = _str_field(srec, "status", "active")
			var sw_v0: Variant = srec.get("wars", null)
			var has_sw: bool = sw_v0 is Array and not (sw_v0 as Array).is_empty()
			if (
				sig[0] == null
				or (sig[0] as String) != sid
				or (sig[1] as String) != hq
				or (sig[2] as String) != st_s
				or bool(sig[3]) != has_sw
				or (has_sw and not is_same(sig[4], sw_v0))
			):
				can_reuse = false
				break
		if can_reuse:
			return false

	var sect_hq := {}
	var sect_places_arr: Array[String] = []
	var sect_places_seen := {}
	var sects_with_wars: Array = []
	var new_sig: Array = []
	new_sig.resize(n_sects)
	var k: int = 0
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if not (sv is Dictionary):
			new_sig[k] = [null, raw_sid, "", false, null]
			k += 1
			continue
		var srec: Dictionary = sv as Dictionary
		var sid: String = raw_sid as String if raw_sid is String else str(srec.get("id", raw_sid))
		var hq: String = _str_field(srec, "hq_place_id")
		var st_s: String = _str_field(srec, "status", "active")
		if sid != "" and hq != "" and places_tbl.has(hq):
			sect_hq[sid] = hq
			if st_s == "active" and not sect_places_seen.has(hq):
				sect_places_seen[hq] = true
				sect_places_arr.append(hq)
		var sw_v0: Variant = srec.get("wars", null)
		var has_sw: bool = sw_v0 is Array and not (sw_v0 as Array).is_empty()
		if has_sw:
			sects_with_wars.append([sid, sw_v0])
		new_sig[k] = [sid, hq, st_s, has_sw, sw_v0 if has_sw else null]
		k += 1
	sect_places_arr.sort()

	st["sects_tbl_ref"] = sects_tbl
	st["n_sects"] = n_sects
	st["sect_sig"] = new_sig
	st["sect_hq"] = sect_hq
	st["sect_places"] = sect_places_arr
	st["sects_with_wars"] = sects_with_wars
	return true


static func _update_wars(
	st: Dictionary,
	sc: Dictionary,
	world_tbl: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	safe_by_region: Dictionary,
	_abs_season: int,
	deps_changed: bool
) -> bool:
	var w_wars_v: Variant = world_tbl.get(SectPolitics.WARS, null)
	var wars_arr: Array = []
	if w_wars_v is Dictionary:
		var raw_wa: Variant = (w_wars_v as Dictionary).get("wars", null)
		if raw_wa is Array:
			wars_arr = raw_wa as Array
	var sects_with_wars: Array = st["sects_with_wars"] as Array

	var war_sig: Array = []
	if not wars_arr.is_empty():
		for raw_w in wars_arr:
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var aid: String = _str_field(w, "a")
			var did: String = _str_field(w, "d")
			if aid == "" or did == "":
				continue
			var gkind: String = ""
			var gid: String = ""
			var goal_v: Variant = w.get("goal", null)
			if goal_v is Dictionary:
				var goal: Dictionary = goal_v as Dictionary
				gkind = _str_field(goal, "kind").strip_edges().to_lower()
				gid = _str_field(goal, "id")
			war_sig.append([aid, did, gkind, gid])

	var sw_sig: Array = []
	if not sects_with_wars.is_empty():
		for sw_pair in sects_with_wars:
			var sp: Array = sw_pair as Array
			var sid: String = sp[0] as String
			var enemies: Array = sp[1] as Array
			var e_strs := PackedStringArray()
			e_strs.resize(enemies.size())
			for ei in enemies.size():
				e_strs[ei] = str(enemies[ei])
			sw_sig.append([sid, e_strs])

	if not deps_changed and bool(st["has_snap"]) and war_sig == (st["war_sig"] as Array) and sw_sig == (st["war_sw_sig"] as Array):
		return false

	var sect_hq: Dictionary = st["sect_hq"] as Dictionary
	var war_fronts_sets := {}
	var war_place_set := {}
	var war_region_set := {}

	for entry_v in war_sig:
		var e: Array = entry_v as Array
		var aid: String = e[0] as String
		var did: String = e[1] as String
		var gkind: String = e[2] as String
		var gid: String = e[3] as String
		var a_hq: String = str(sect_hq.get(aid, ""))
		var d_hq: String = str(sect_hq.get(did, ""))
		if d_hq != "":
			_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, d_hq)
		if a_hq != "":
			_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, a_hq)
		if gkind == "site" and gid != "" and places_tbl.has(gid):
			_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, gid)
			_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, gid)
		elif (gkind == "rebellion" or gkind == "vassal") and gid != "":
			var v_hq: String = str(sect_hq.get(gid, ""))
			if v_hq != "":
				_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, v_hq)
				_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, v_hq)
		elif gkind == "region" and gid != "":
			war_region_set[gid] = true
			var reg_fronts_v: Variant = safe_by_region.get(gid, null)
			if reg_fronts_v is Array and not (reg_fronts_v as Array).is_empty():
				var rf_arr: Array = reg_fronts_v as Array
				var rf_lim: int = mini(rf_arr.size(), 8)
				for rfi in rf_lim:
					var fpid: String = str(rf_arr[rfi])
					if fpid != "":
						_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, fpid)
						_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, fpid)
			else:
				var reg_all: Array[String] = _get_all_region_top8(sc, place_region, gid)
				for rai in reg_all.size():
					_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, reg_all[rai])
					_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, reg_all[rai])

	for sw_e_v in sw_sig:
		var sw_e: Array = sw_e_v as Array
		var sid: String = sw_e[0] as String
		var e_strs: PackedStringArray = sw_e[1] as PackedStringArray
		for enemy_s in e_strs:
			var ehq: String = str(sect_hq.get(enemy_s, ""))
			if sid != "" and ehq != "":
				_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, sid, ehq)

	var war_fronts_out: Dictionary = {}
	for sid in war_fronts_sets:
		var plist: Array = (war_fronts_sets[sid] as Dictionary).keys()
		plist.sort()
		war_fronts_out[sid] = _to_string_array(plist)

	var all_war_arr: Array = war_place_set.keys()
	all_war_arr.sort()

	st["war_sig"] = war_sig
	st["war_sw_sig"] = sw_sig
	st["war_fronts"] = war_fronts_out
	st["all_war_places"] = _to_string_array(all_war_arr)
	st["war_place_set"] = war_place_set
	st["war_region_set"] = war_region_set
	return true


static func _update_live_auctions(
	st: Dictionary,
	_sc: Dictionary,
	auctions_tbl: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	abs_season: int,
	sc_changed: bool
) -> bool:
	var live_sig: Array = []
	for raw_aid in auctions_tbl:
		var av: Variant = auctions_tbl[raw_aid]
		if not (av is Dictionary):
			continue
		var auc: Dictionary = av as Dictionary
		var st_v: Variant = auc.get("status", "")
		var st_s: String = st_v as String if st_v is String else str(st_v)
		if st_s != "announced" and st_s != "open":
			continue
		var apid: String = _str_field(auc, "place_id")
		if apid == "" or not places_tbl.has(apid):
			continue
		var aid: String = raw_aid as String if raw_aid is String else str(auc.get("id", raw_aid))
		var fs_v: Variant = auc.get("fire_season", null)
		var fire_s: int = int(fs_v) if fs_v != null else abs_season
		var ar_v: Variant = auc.get("region_id", null)
		var arid: String
		if ar_v != null:
			arid = ar_v as String if ar_v is String else str(ar_v)
		else:
			var pr_v: Variant = place_region.get(apid, "")
			arid = pr_v as String if pr_v is String else str(pr_v)
		live_sig.append([apid, aid, st_s, fire_s, arid])

	if not sc_changed and bool(st["has_snap"]) and live_sig == (st["auc_live_sig"] as Array):
		return false

	var auc_live: Array = []
	var auc_seen := {}
	var auc_p_set := {}
	var auc_r_set := {}
	for entry_v in live_sig:
		var e: Array = entry_v as Array
		var apid: String = e[0] as String
		var aid: String = e[1] as String
		var st_s: String = e[2] as String
		var fire_s: int = int(e[3])
		var arid: String = e[4] as String
		auc_seen[aid] = true
		auc_seen["place:" + apid] = true
		auc_live.append({
			"place_id": apid,
			"auction_id": aid,
			"status": st_s,
			"fire_season": fire_s,
			"region_id": arid,
		})
		auc_p_set[apid] = true
		if arid != "":
			auc_r_set[arid] = true

	st["auc_tbl_ref"] = auctions_tbl
	st["n_auctions"] = auctions_tbl.size()
	st["auc_live_sig"] = live_sig
	st["auc_live"] = auc_live
	st["auc_live_seen"] = auc_seen
	st["auc_live_p_set"] = auc_p_set
	st["auc_live_r_set"] = auc_r_set
	return true


static func _update_cycles_and_merges(
	st: Dictionary,
	_sc: Dictionary,
	world_tbl: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	abs_season: int,
	deps_changed: bool
) -> bool:
	var cyc_doc_v: Variant = world_tbl.get(EvergreenWorldCycles.WORLD_STATE_ID, null)
	var raw_active: Array = []
	if cyc_doc_v is Dictionary:
		var raw_ac_v: Variant = (cyc_doc_v as Dictionary).get("active_cycles", null)
		if raw_ac_v is Array:
			raw_active = raw_ac_v as Array

	var cyc_sig: Array = []
	if not raw_active.is_empty():
		for raw_entry in raw_active:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry as Dictionary
			var exp_v: Variant = entry.get("expires_season", -1)
			var exp_s: int = int(exp_v) if exp_v != null else -1
			if abs_season >= 0 and exp_s >= 0 and abs_season >= exp_s:
				continue
			var c_entry_id: String = _str_field(entry, "id", _str_field(entry, "cycle_id"))
			var c_id: String = _str_field(entry, "cycle_id").strip_edges().to_lower()
			var c_kind: String = _str_field(entry, "kind", c_id).strip_edges().to_lower()
			var c_pid: String = _str_field(entry, "place_id", _str_field(entry, "site_id"))
			var cr_v: Variant = entry.get("region_id", null)
			var c_rid: String
			if cr_v != null:
				c_rid = cr_v as String if cr_v is String else str(cr_v)
			else:
				var pr_v: Variant = place_region.get(c_pid, "")
				c_rid = pr_v as String if pr_v is String else str(pr_v)
			var live_aid: String = _str_field(entry, "auction_id", c_entry_id)
			var st_s: String = _str_field(entry, "status", "announced")
			var fs_v: Variant = entry.get("fire_season", null)
			var fire_s: int = int(fs_v) if fs_v != null else abs_season
			var crisis_k: String = _str_field(entry, "crisis_kind", c_kind)
			cyc_sig.append([c_entry_id, c_id, c_kind, c_pid, c_rid, live_aid, st_s, fire_s, crisis_k])

	var cyc_same: bool = bool(st["has_snap"]) and cyc_sig == (st["cyc_sig"] as Array)
	if not deps_changed and cyc_same:
		st["sr_merged_changed"] = false
		st["auc_merged_changed"] = false
		st["trn_changed"] = false
		return false

	var sr_base: Array = st["sr_base"] as Array
	var sr_base_seen: Dictionary = st["sr_base_seen"] as Dictionary
	var sr_seen: Dictionary = sr_base_seen
	var sr_p_set: Dictionary = st["sr_base_p_set"] as Dictionary
	var sr_r_set: Dictionary = st["sr_base_r_set"] as Dictionary
	var secret_realms: Array = sr_base
	var sr_copied: bool = false

	var auc_live: Array = st["auc_live"] as Array
	var auc_seen: Dictionary = st["auc_live_seen"] as Dictionary
	var auc_p_set: Dictionary = st["auc_live_p_set"] as Dictionary
	var auc_r_set: Dictionary = st["auc_live_r_set"] as Dictionary
	var auction_venues: Array = auc_live
	var auc_copied: bool = false

	var tournaments: Array = []
	var trn_p_set := {}
	var trn_r_set := {}
	var crises: Array = []
	var crisis_p_set := {}
	var crisis_r_set := {}

	for entry_v in cyc_sig:
		var e: Array = entry_v as Array
		var c_entry_id: String = e[0] as String
		var c_id: String = e[1] as String
		var c_kind: String = e[2] as String
		var c_pid: String = e[3] as String
		var c_rid: String = e[4] as String

		if c_id == EvergreenWorldCycles.CYCLE_SECRET_REALM or c_kind == "secret_realm":
			if c_pid != "" and places_tbl.has(c_pid):
				if not sr_copied:
					secret_realms = sr_base.duplicate(false)
					sr_seen = sr_base_seen.duplicate()
					sr_p_set = sr_p_set.duplicate()
					sr_r_set = sr_r_set.duplicate()
					sr_copied = true
				var site_key: String = "site:" + c_pid
				if sr_seen.has(site_key):
					for idx in secret_realms.size():
						var sr_orig: Dictionary = secret_realms[idx] as Dictionary
						if (sr_orig["place_id"] as String) == c_pid:
							var sr_d: Dictionary = sr_orig.duplicate(false)
							sr_d["cycle_id"] = c_entry_id if c_entry_id != "" else "secret_realm"
							sr_d["cycle_type"] = "secret_realm"
							if c_rid != "":
								sr_d["region_id"] = c_rid
							secret_realms[idx] = sr_d
							break
				else:
					sr_seen[site_key] = true
					secret_realms.append({
						"place_id": c_pid,
						"cycle_id": c_entry_id if c_entry_id != "" else "secret_realm",
						"cycle_type": "secret_realm",
						"region_id": c_rid,
					})
				sr_p_set[c_pid] = true
				if c_rid != "":
					sr_r_set[c_rid] = true

		elif c_kind == "grand_auction":
			if c_pid != "" and places_tbl.has(c_pid):
				var live_aid: String = e[5] as String
				if not auc_seen.has(live_aid) and not auc_seen.has("place:" + c_pid):
					if not auc_copied:
						auction_venues = auc_live.duplicate(false)
						auc_seen = auc_seen.duplicate()
						auc_p_set = auc_p_set.duplicate()
						auc_r_set = auc_r_set.duplicate()
						auc_copied = true
					auc_seen[live_aid] = true
					auc_seen["place:" + c_pid] = true
					auction_venues.append({
						"place_id": c_pid,
						"auction_id": live_aid,
						"status": e[6] as String,
						"fire_season": int(e[7]),
						"region_id": c_rid,
					})
					auc_p_set[c_pid] = true
					if c_rid != "":
						auc_r_set[c_rid] = true

		elif c_kind == "sect_tournament":
			if c_pid != "" and places_tbl.has(c_pid):
				tournaments.append({
					"place_id": c_pid,
					"cycle_id": c_entry_id if c_entry_id != "" else "sect_tournament",
					"region_id": c_rid,
				})
				trn_p_set[c_pid] = true
				if c_rid != "":
					trn_r_set[c_rid] = true

		elif c_id == EvergreenWorldCycles.CYCLE_BEAST_TIDE or c_kind == "beast_tide" or c_kind == "demonic_incursion":
			var ctype: String = e[8] as String
			if ctype == "":
				ctype = "beast_tide"
			crises.append({
				"place_id": c_pid,
				"cycle_id": c_entry_id if c_entry_id != "" else ctype,
				"cycle_type": ctype,
				"region_id": c_rid,
			})
			if c_pid != "":
				crisis_p_set[c_pid] = true
			if c_rid != "":
				crisis_r_set[c_rid] = true

	if auction_venues.size() > 1:
		if not auc_copied:
			auction_venues = auc_live.duplicate(false)
			auc_copied = true
		auction_venues.sort_custom(_cmp_auction_venue)

	if secret_realms.size() > 1:
		if not sr_copied:
			secret_realms = sr_base.duplicate(false)
			sr_copied = true
		secret_realms.sort_custom(_cmp_place_cycle)

	if tournaments.size() > 1:
		tournaments.sort_custom(_cmp_place_cycle)

	if crises.size() > 1:
		crises.sort_custom(_cmp_place_cycle)

	st["cyc_sig"] = cyc_sig
	st["secret_realms"] = secret_realms
	st["sr_place_set"] = sr_p_set
	st["sr_region_set"] = sr_r_set
	st["auction_venues"] = auction_venues
	st["auc_place_set"] = auc_p_set
	st["auc_region_set"] = auc_r_set
	st["tournaments"] = tournaments
	st["trn_place_set"] = trn_p_set
	st["trn_region_set"] = trn_r_set
	st["crises"] = crises
	st["crisis_place_set"] = crisis_p_set
	st["crisis_region_set"] = crisis_r_set
	st["sr_merged_changed"] = true
	st["auc_merged_changed"] = true
	st["trn_changed"] = true
	return true


static func _update_relics(
	st: Dictionary,
	db: WorldDB,
	_sc: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	sc_changed: bool
) -> bool:
	var raw_relics: Array = db.unclaimed_relic_items()
	var rel_sig: Array = []
	var seen_sig := {}
	for raw_it in raw_relics:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if not _is_relic_item(it):
			continue
		var iid: String = _str_field(it, "id")
		if iid == "" or seen_sig.has(iid):
			continue
		var owner_id: String = _str_field(it, "owner_id")
		var pid: String = _str_field(it, "place_id")
		if owner_id != "":
			if places_tbl.has(owner_id):
				pid = owner_id
			else:
				continue
		if pid == "" or not places_tbl.has(pid):
			continue
		seen_sig[iid] = true
		var grade_v: Variant = it.get("grade", it.get("tier", 0))
		var grade: int = int(grade_v) if grade_v != null else 0
		var iname: String = _str_field(it, "name", iid)
		rel_sig.append([iid, pid, grade, iname])

	if not sc_changed and bool(st["has_snap"]) and rel_sig == (st["rel_sig"] as Array):
		return false

	var unclaimed_relics: Array = []
	var relic_p_set := {}
	var relic_r_set := {}
	for entry_v in rel_sig:
		var e: Array = entry_v as Array
		var iid: String = e[0] as String
		var pid: String = e[1] as String
		var grade: int = int(e[2])
		var iname: String = e[3] as String
		unclaimed_relics.append({
			"item_id": iid,
			"place_id": pid,
			"grade": grade,
			"name": iname,
		})
		relic_p_set[pid] = true
		var rid_v: Variant = place_region.get(pid, "")
		var rid: String = rid_v as String if rid_v is String else str(rid_v)
		if rid != "":
			relic_r_set[rid] = true

	if unclaimed_relics.size() > 1:
		unclaimed_relics.sort_custom(_cmp_relic)

	st["rel_sig"] = rel_sig
	st["unclaimed_relics"] = unclaimed_relics
	st["relic_place_set"] = relic_p_set
	st["relic_region_set"] = relic_r_set
	return true


static func _update_scripted_hubs(
	st: Dictionary,
	_sc: Dictionary,
	gd: GameData,
	world_tbl: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	place_by_cid: Dictionary,
	abs_season: int,
	sc_changed: bool
) -> bool:
	var swe_state_v: Variant = world_tbl.get(ScriptedWorldEvents.WORLD_STATE_ID, null)
	var swe_state: Dictionary = swe_state_v as Dictionary if swe_state_v is Dictionary else {}
	var swe_fired_v: Variant = swe_state.get("fired", null)
	var swe_fired: Dictionary = swe_fired_v as Dictionary if swe_fired_v is Dictionary else {}

	var hub_sig: Array = []
	var seen_sig := {}

	var explicit_hubs_v: Variant = swe_state.get("active_hubs", null)
	if explicit_hubs_v is Array:
		for raw_h in explicit_hubs_v as Array:
			if not (raw_h is Dictionary):
				continue
			var hd: Dictionary = raw_h as Dictionary
			var hpid: String = _resolve_place_ref(hd.get("place_id", hd.get("place", null)), places_tbl, place_by_cid)
			if hpid == "" or seen_sig.has(hpid):
				continue
			seen_sig[hpid] = true
			var hr_v: Variant = hd.get("region_id", null)
			var hrid: String
			if hr_v != null:
				hrid = hr_v as String if hr_v is String else str(hr_v)
			else:
				var pr_v: Variant = place_region.get(hpid, "")
				hrid = pr_v as String if pr_v is String else str(pr_v)
			var hkind: String = _str_field(hd, "kind", "scripted_hub")
			hub_sig.append([hpid, hkind, hrid])

	if gd != null:
		var swe_rows: Array = _get_sorted_swe_index(gd)
		var n_swe: int = swe_rows.size()
		if n_swe > 0:
			var win_lo: int = abs_season - SCRIPTED_HUB_WINDOW_SEASONS
			var win_hi: int = abs_season + SCRIPTED_HUB_WINDOW_SEASONS
			var lo_i: int = 0
			var hi_i: int = n_swe
			while lo_i < hi_i:
				var mid_i: int = (lo_i + hi_i) >> 1
				if int((swe_rows[mid_i] as Array)[0]) < win_lo:
					lo_i = mid_i + 1
				else:
					hi_i = mid_i
			for si_e in range(lo_i, n_swe):
				var erow: Array = swe_rows[si_e] as Array
				if int(erow[0]) > win_hi:
					break
				var ev_id: String = erow[1] as String
				if ev_id != "" and swe_fired.has(ev_id):
					var out_v: Variant = swe_fired[ev_id]
					var outcome: String = out_v as String if out_v is String else str(out_v)
					if outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD or outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_NO_BRANCH:
						continue
				var hpid: String = _resolve_place_ref(erow[2], places_tbl, place_by_cid)
				if hpid == "" or seen_sig.has(hpid):
					continue
				seen_sig[hpid] = true
				var pr_v: Variant = place_region.get(hpid, "")
				var hrid: String = pr_v as String if pr_v is String else str(pr_v)
				hub_sig.append([hpid, erow[3] as String, hrid])

	if not sc_changed and bool(st["has_snap"]) and hub_sig == (st["hub_sig"] as Array):
		return false

	var scripted_hubs: Array = []
	var hub_p_set := {}
	var hub_r_set := {}
	for entry_v in hub_sig:
		var e: Array = entry_v as Array
		var hpid: String = e[0] as String
		var hkind: String = e[1] as String
		var hrid: String = e[2] as String
		hub_p_set[hpid] = true
		if hrid != "":
			hub_r_set[hrid] = true
		scripted_hubs.append({
			"place_id": hpid,
			"kind": hkind,
			"region_id": hrid,
		})

	if scripted_hubs.size() > 1:
		scripted_hubs.sort_custom(_cmp_scripted_hub)

	st["hub_sig"] = hub_sig
	st["scripted_hubs"] = scripted_hubs
	st["hub_place_set"] = hub_p_set
	st["hub_region_set"] = hub_r_set
	return true


# --- Shared Pure Helpers --------------------------------------------------------------------------


## Returns an empty default snapshot dictionary for a `null` [WorldDB] at [param abs_season].
static func empty_snapshot(abs_season: int) -> Dictionary:
	var empty_str_arr: Array[String] = []
	return {
		"abs_season": abs_season,
		"auction_venues": [],
		"war_fronts": {},
		"all_war_places": empty_str_arr.duplicate(),
		"unclaimed_relics": [],
		"secret_realms": [],
		"tournaments": [],
		"crises": [],
		"scripted_hubs": [],
		"high_qi_places": empty_str_arr.duplicate(),
		"market_places": empty_str_arr.duplicate(),
		"_place_region": {},
		"_place_qi": {},
		"_place_danger": {},
		"_safe_places": empty_str_arr.duplicate(),
		"_safe_places_by_region": {},
		"_auction_place_set": {},
		"_auction_region_set": {},
		"_war_place_set": {},
		"_war_region_set": {},
		"_relic_place_set": {},
		"_relic_region_set": {},
		"_sr_place_set": {},
		"_sr_region_set": {},
		"_trn_place_set": {},
		"_trn_region_set": {},
		"_crisis_place_set": {},
		"_crisis_region_set": {},
		"_hub_place_set": {},
		"_hub_region_set": {},
		"_market_place_set": {},
		"_sect_hq": {},
		"_sect_places": empty_str_arr.duplicate(),
		"_median_qi": 1.0,
		"_top_qi": 1.0,
		"_top_qi_85": 0.85,
		"_has_aucs": false,
		"_has_srs": false,
		"_sr_base_pull": 0.0,
		"_has_relics": false,
		"_relic_base_pull": 0.0,
		"_has_trns": false,
		"_has_hubs": false,
		"_has_hq": false,
		"_has_mkts": false,
		"_has_sects": false,
	}


static func _get_sorted_swe_index(gd: GameData) -> Array:
	var gid: int = gd.get_instance_id()
	var swe_doc: Dictionary = gd.world_scripted_events()
	var cult_doc: Dictionary = gd.cultivation_rules()
	var hit_v: Variant = _swe_index_by_gd.get(gid, null)
	if hit_v is Dictionary:
		var hit: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hit.get("gd_ref", null)
		if (
			wr_v is WeakRef
			and is_same((wr_v as WeakRef).get_ref(), gd)
			and is_same(hit["doc"], swe_doc)
			and is_same(hit["cult_doc"], cult_doc)
		):
			return hit["rows"] as Array

	var spy: int = maxi(1, int(cult_doc.get("seasons_per_year", 4)))
	var evs_v: Variant = swe_doc.get("events", null)
	var rows: Array = []
	if evs_v is Array:
		for raw_ev in evs_v as Array:
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var branches_v: Variant = ev.get("branches", null)
			if not (branches_v is Array) or (branches_v as Array).is_empty():
				continue
			var b0_v: Variant = (branches_v as Array)[0]
			if not (b0_v is Dictionary):
				continue
			var chron_v: Variant = (b0_v as Dictionary).get("chronicle", null)
			if not (chron_v is Dictionary):
				continue
			var chron: Dictionary = chron_v as Dictionary
			rows.append([
				int(ev.get("year", 0)) * spy + int(ev.get("season", 0)),
				_str_field(ev, "id"),
				chron.get("place", null),
				_str_field(chron, "kind", "scripted_event"),
				rows.size(),
			])
	if rows.size() > 1:
		rows.sort_custom(_cmp_swe_row)
	if _swe_index_by_gd.size() >= _MAX_GD_ENTRIES:
		_swe_index_by_gd.clear()
	_swe_index_by_gd[gid] = {
		"gd_ref": weakref(gd),
		"spy": spy,
		"doc": swe_doc,
		"cult_doc": cult_doc,
		"rows": rows,
	}
	return rows


static func _get_all_region_top8(sc: Dictionary, place_region: Dictionary, gid: String) -> Array[String]:
	var cache: Dictionary = sc["all_by_region_top8"] as Dictionary
	if cache.has(gid):
		return cache[gid] as Array[String]
	var reg_all: Array[String] = []
	for rpid in place_region:
		var pr_v: Variant = place_region[rpid]
		var pr_s: String = pr_v as String if pr_v is String else str(pr_v)
		if pr_s == gid:
			reg_all.append(rpid as String if rpid is String else str(rpid))
	reg_all.sort()
	if reg_all.size() > 8:
		reg_all.resize(8)
	cache[gid] = reg_all
	return reg_all


static func _add_war_front(
	war_fronts_sets: Dictionary,
	war_place_set: Dictionary,
	war_region_set: Dictionary,
	place_region: Dictionary,
	sect_id: String,
	place_id: String
) -> void:
	if sect_id == "" or place_id == "":
		return
	var s_set_v: Variant = war_fronts_sets.get(sect_id, null)
	if s_set_v == null:
		var new_s := {}
		new_s[place_id] = true
		war_fronts_sets[sect_id] = new_s
	else:
		(s_set_v as Dictionary)[place_id] = true
	war_place_set[place_id] = true
	var rid_v: Variant = place_region.get(place_id, "")
	var rid: String = rid_v as String if rid_v is String else str(rid_v)
	if rid != "":
		war_region_set[rid] = true


static func _is_relic_item(it: Dictionary) -> bool:
	if is_truthy(it.get("destroyed", null)):
		return false
	if is_truthy(it.get("unique", null)) or is_truthy(it.get("legendary", null)):
		return true
	if _str_field(it, "named") != "" or _str_field(it, "named_id") != "":
		return true
	var rv: Variant = it.get("rarity", "")
	var rs: String = rv as String if rv is String else ("" if rv == null else str(rv))
	return _LEGENDARY_RARITIES.has(rs) or _LEGENDARY_RARITIES.has(rs.strip_edges().to_lower())


static func _resolve_place_ref(raw_ref: Variant, places_tbl: Dictionary, place_by_cid: Dictionary) -> String:
	if raw_ref == null:
		return ""
	var t: int = typeof(raw_ref)
	if t == TYPE_INT or t == TYPE_FLOAT:
		var mapped: String = str(place_by_cid.get(int(raw_ref), ""))
		return mapped if mapped != "" and places_tbl.has(mapped) else ""
	var s: String = (raw_ref as String).strip_edges() if t == TYPE_STRING else str(raw_ref).strip_edges()
	if s == "":
		return ""
	if places_tbl.has(s):
		return s
	if s.is_valid_int() and place_by_cid.has(int(s)):
		return str(place_by_cid[int(s)])
	return ""


## Evaluates non-string truthiness safely without invoking `bool(String)`.
static func is_truthy(v: Variant) -> bool:
	var t: int = typeof(v)
	if t == TYPE_NIL:
		return false
	if t == TYPE_BOOL:
		return v as bool
	if t == TYPE_INT:
		return (v as int) != 0
	if t == TYPE_FLOAT:
		return (v as float) != 0.0
	if t == TYPE_STRING:
		return not (v as String).is_empty()
	if t == TYPE_ARRAY:
		return not (v as Array).is_empty()
	if t == TYPE_DICTIONARY:
		return not (v as Dictionary).is_empty()
	return true


static func _str_field(d: Dictionary, key: String, fallback: String = "") -> String:
	var v: Variant = d.get(key, null)
	if v == null:
		return fallback
	return v as String if typeof(v) == TYPE_STRING else str(v)


static func _to_string_array(arr: Array) -> Array[String]:
	var out: Array[String] = []
	out.resize(arr.size())
	for i in arr.size():
		var v: Variant = arr[i]
		out[i] = v as String if typeof(v) == TYPE_STRING else str(v)
	return out


## Prunes dead WeakRef entries from [param cache] before exceeding [param cap].
static func prune_weak_cache(cache: Dictionary, cap: int) -> void:
	if cache.size() < cap:
		return
	var dead: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			dead.append(k)
		else:
			var wr_v: Variant = (ev as Dictionary).get("db_ref", null)
			if not (wr_v is WeakRef) or (wr_v as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= cap:
		cache.clear()


# --- Static Comparators (Zero Closure Allocation) -------------------------------------------------


static func _cmp_swe_row(a: Array, b: Array) -> bool:
	var sa: int = int(a[0])
	var sb: int = int(b[0])
	return sa < sb if sa != sb else int(a[4]) < int(b[4])


static func _cmp_auction_venue(a: Dictionary, b: Dictionary) -> bool:
	var fa: int = int(a["fire_season"])
	var fb: int = int(b["fire_season"])
	if fa != fb:
		return fa < fb
	var pa: String = a["place_id"] as String
	var pb: String = b["place_id"] as String
	return pa < pb if pa != pb else (a["auction_id"] as String) < (b["auction_id"] as String)


static func _cmp_place_cycle(a: Dictionary, b: Dictionary) -> bool:
	var pa: String = a["place_id"] as String
	var pb: String = b["place_id"] as String
	return pa < pb if pa != pb else (a["cycle_id"] as String) < (b["cycle_id"] as String)


static func _cmp_relic(a: Dictionary, b: Dictionary) -> bool:
	var ga: int = int(a["grade"])
	var gb: int = int(b["grade"])
	if ga != gb:
		return ga > gb
	return (a["item_id"] as String) < (b["item_id"] as String)


static func _cmp_scripted_hub(a: Dictionary, b: Dictionary) -> bool:
	var pa: String = a["place_id"] as String
	var pb: String = b["place_id"] as String
	return pa < pb if pa != pb else (a["kind"] as String) < (b["kind"] as String)
