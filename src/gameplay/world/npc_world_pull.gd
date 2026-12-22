class_name NpcWorldPull
extends RefCounted
## Pure headless, zero-mutation per-season world-pull indexer for All-Agent NPC Agency
## (`design/gdd/npc-agency-and-arcs.md` #51 Rule 3 & Formula B; `ADR-0017` Decision 5.2).
##
## Builds a compact O(places + wars + auctions + items + cycles) season snapshot ONCE per season
## via [method build_snapshot] so every ambition has live continent-wide targets from Year 1200
## onward (covering `Y1200–Y1249` via `MarketAuctions`, `SectPolitics`, unclaimed named relics,
## `ScriptedWorldEvents` regional hubs, open secret-realm sites, high-Qi sites, and markets, plus
## full `EvergreenWorldCycles` support for forced cycles at `Y1200+` and natural cycles at `Y1250+`).
##
## Per-agent [method score_pull] executes strictly in O(1) against the prebuilt snapshot with zero
## table scans, returning deterministic pull scores clamped to `[0.0, 2.0]` (configurable via `cfg`).

## Default upper clamp for [method score_pull] (`world_pull(p, g)` in `[0.0, 2.0]`).
const DEFAULT_MAX_PULL: float = 2.0
## Maximum top high-Qi places retained in `snap.high_qi_places`.
const HIGH_QI_LIMIT: int = 64
## Season half-window around `abs_season` for active/imminent `ScriptedWorldEvents` regional hubs.
const SCRIPTED_HUB_WINDOW_SEASONS: int = 8

## Canonical 9 prompt ambition IDs plus local fallback.
const GOAL_SEEK_BREAKTHROUGH := "seek_breakthrough"
const GOAL_HUNT_RIVAL := "hunt_rival"
const GOAL_EXPLORE_SECRET_REALM := "explore_secret_realm"
const GOAL_SEEK_TREASURE := "seek_treasure"
const GOAL_SERVE_SECT := "serve_sect"
const GOAL_TRADE_OR_AUCTION := "trade_or_auction"
const GOAL_SEEK_MASTER_OR_DAO_LU := "seek_master_or_dao_lu"
const GOAL_FLEE_DANGER := "flee_danger"
const GOAL_WANDER_FOR_FATE := "wander_for_fate"
const GOAL_CULTIVATE_DILIGENTLY := "cultivate_diligently"

## Canonical GDD `#51` ambition ID aliases supported transparently alongside the 9 IDs above.
const ALIAS_SEEK_BREAKTHROUGH_RESOURCE := "seek_breakthrough_resource"
const ALIAS_PURSUE_VENDETTA := "pursue_vendetta"
const ALIAS_HUNT_LOST_RELIC := "hunt_lost_relic"
const ALIAS_CAMPAIGN_WAR_FRONT := "campaign_war_front"
const ALIAS_ATTEND_GRAND_GATHERING := "attend_grand_gathering"
const ALIAS_COURT_DAO_COMPANION := "court_dao_companion"
const ALIAS_SEEK_SECT_ADMISSION := "seek_sect_admission"
const ALIAS_MIGRATE_FOR_QI := "migrate_for_qi"

const _LEGENDARY_RARITIES := {
	"legendary": true,
	"mythic": true,
	"celestial": true,
	"tien_pham": true,
	"cuc_pham": true,
}

const _SAFE_PLACE_KINDS := {
	"great_seat": true,
	"minor_seat": true,
	"sect_hall": true,
	"city": true,
	"trade_city": true,
	"market": true,
	"town": true,
	"market_town": true,
	"port": true,
	"village": true,
	"settlement": true,
}

const _SENIOR_RANKS := {
	"tong_chu": true,
	"truong_lao": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"khach_khanh": true,
	"chan_truyen": true,
	"chap_su": true,
}

const _MAX_PLACE_CACHE_ENTRIES: int = 16
static var _place_cache_by_db: Dictionary = {}
static var _geo_ver_by_db: Dictionary = {}
static var _geo_ver_all: int = 0
static var _canon_sr_packed := PackedStringArray()
static var _swe_index_by_gd: Dictionary = {}

static func _get_sorted_swe_index(gd: GameData, spy: int) -> Array:
	var gid: int = gd.get_instance_id()
	var hit_v: Variant = _swe_index_by_gd.get(gid, null)
	if hit_v is Dictionary and int((hit_v as Dictionary)["spy"]) == spy and is_same((hit_v as Dictionary)["doc"], gd.world_scripted_events()):
		return (hit_v as Dictionary)["rows"] as Array
	var swe_doc: Dictionary = gd.world_scripted_events()
	var evs_v: Variant = swe_doc.get("events", null)
	var rows: Array = []
	if evs_v is Array:
		for raw_ev in evs_v as Array:
			if not (raw_ev is Dictionary): continue
			var ev: Dictionary = raw_ev as Dictionary
			var branches_v: Variant = ev.get("branches", null)
			if not (branches_v is Array) or (branches_v as Array).is_empty(): continue
			var b0_v: Variant = (branches_v as Array)[0]
			if not (b0_v is Dictionary): continue
			var chron_v: Variant = (b0_v as Dictionary).get("chronicle", null)
			if not (chron_v is Dictionary): continue
			var chron: Dictionary = chron_v as Dictionary
			rows.append([int(ev.get("year", 0)) * spy + int(ev.get("season", 0)), str(ev.get("id", "")), chron.get("place", null), str(chron.get("kind", "scripted_event")), rows.size()])
	if rows.size() > 1:
		rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]) if int(a[0]) != int(b[0]) else int(a[4]) < int(b[4]))
	if _swe_index_by_gd.size() >= 8: _swe_index_by_gd.clear()
	_swe_index_by_gd[gid] = {"spy": spy, "doc": swe_doc, "rows": rows}
	return rows


static func _to_typed_str_arr(src: PackedStringArray) -> Array[String]:
	var out: Array[String] = []
	out.assign(src)
	return out


## Evicts cached per-WorldDB static place tables. When [param db_id] is `< 0`, clears all entries.
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_place_cache_by_db.clear()
		_geo_ver_by_db.clear()
		return
	_place_cache_by_db.erase(db_id)
	_geo_ver_by_db.erase(db_id)


## Invalidates cached static place tables (e.g. after `LandQi` shifts or `MapChange.scar`) for
## [param db], or all worlds when [param db] is `null`.
static func invalidate_db_cache(db: WorldDB = null) -> void:
	if db == null:
		_geo_ver_all += 1; _place_cache_by_db.clear()
		return
	var db_id: int = db.get_instance_id()
	_geo_ver_by_db[db_id] = int(_geo_ver_by_db.get(db_id, 0)) + 1
	_place_cache_by_db.erase(db_id); WorldSimBackend.invalidate_geo_cache(db)
static func geo_ver_all() -> int: return _geo_ver_all


static func _get_or_build_static_place_cache(
	db: WorldDB, places_tbl: Dictionary, markets_tbl: Dictionary
) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_places: int = places_tbl.size()
	var n_markets: int = markets_tbl.size()
	var p_ver: int = db.places_version()
	var g_ver: int = int(_geo_ver_by_db.get(db_id, 0)) + WorldSimBackend.geo_invalidation_version(db_id)
	var g_all: int = _geo_ver_all

	var hit_v: Variant = _place_cache_by_db.get(db_id, null)
	if hit_v is Dictionary:
		var hit: Dictionary = hit_v as Dictionary
		var wr_v: Variant = hit.get("db_ref", null)
		if (
			wr_v is WeakRef
			and is_same((wr_v as WeakRef).get_ref(), db)
			and int(hit.get("n_places", -1)) == n_places
			and int(hit.get("n_markets", -1)) == n_markets
			and int(hit.get("p_ver", -1)) == p_ver
			and int(hit.get("g_ver", -1)) == g_ver
			and int(hit.get("g_all", -1)) == g_all
		):
			return hit

	var place_region: Dictionary
	var place_qi: Dictionary
	var place_danger: Dictionary
	var place_by_cid: Dictionary
	var safe_by_region: Dictionary
	var market_set: Dictionary
	var top_ids: Array[String]
	var high_qi_by_region: Dictionary
	var safe_places_arr: Array[String]
	var market_places_arr: Array[String]
	var sr_candidates: Array[String]
	var hidden_places: Dictionary
	var med_qi: float = 1.0
	var top_qi: float = 1.0
	var top_qi_85: float = 0.85

	var used_native: bool = false
	if WorldSimBackend.is_native_available():
		if _canon_sr_packed.is_empty():
			for srn in EvergreenWorldCycles.CANON_SECRET_REALM_NAMES:
				_canon_sr_packed.append(str(srn))
		var nres: Dictionary = WorldSimBackend.build_static_place_cache(places_tbl, markets_tbl, _canon_sr_packed)
		if not nres.is_empty():
			place_region = nres["place_region"] as Dictionary
			place_qi = nres["place_qi"] as Dictionary
			place_danger = nres["place_danger"] as Dictionary
			place_by_cid = nres["place_by_cid"] as Dictionary
			market_set = nres["market_set"] as Dictionary
			hidden_places = nres["hidden_places"] as Dictionary
			safe_places_arr = _to_typed_str_arr(nres["safe_places"] as PackedStringArray)
			market_places_arr = _to_typed_str_arr(nres["market_places"] as PackedStringArray)
			top_ids = _to_typed_str_arr(nres["high_qi_places"] as PackedStringArray)
			sr_candidates = _to_typed_str_arr(nres["sr_candidates"] as PackedStringArray)
			var raw_sbr: Dictionary = nres["safe_by_region"] as Dictionary
			safe_by_region = {}
			for rk in raw_sbr:
				safe_by_region[rk] = _to_typed_str_arr(raw_sbr[rk] as PackedStringArray)
			high_qi_by_region = {}
			if nres.has("high_qi_by_region") and nres["high_qi_by_region"] is Dictionary:
				var raw_hqbr: Dictionary = nres["high_qi_by_region"] as Dictionary
				for rk in raw_hqbr:
					high_qi_by_region[rk] = _to_typed_str_arr(raw_hqbr[rk] as PackedStringArray)
			med_qi = float(nres["median_qi"])
			top_qi = float(nres["top_qi"])
			top_qi_85 = float(nres["top_qi_85"])
			used_native = true

	if not used_native:
		place_region = {}
		place_qi = {}
		place_danger = {}
		place_by_cid = {}
		safe_by_region = {}
		market_set = {}
		top_ids = []
		high_qi_by_region = {}
		var hq_reg_vals := {}
		var top_vals := PackedFloat32Array()
		var min_top_qi: float = -1.0e20
		var qi_values := PackedFloat32Array()
		qi_values.resize(n_places)
		var qi_count: int = 0
		safe_places_arr = []
		market_places_arr = []
		sr_candidates = []
		hidden_places = {}
		var canon_sr := {}
		for srn in EvergreenWorldCycles.CANON_SECRET_REALM_NAMES:
			canon_sr[srn] = true

		for raw_pid in places_tbl:
			var pl_v: Variant = places_tbl[raw_pid]
			if not (pl_v is Dictionary):
				continue
			var pl: Dictionary = pl_v as Dictionary
			var pid: String = raw_pid if raw_pid is String else str(pl.get("id", raw_pid))
			if pid == "":
				continue
			var rid: String = str(pl.get("region_id", ""))
			place_region[pid] = rid
			if pl.has("continent_id"):
				var cid_v: Variant = pl["continent_id"]
				if cid_v != null:
					var cid: int = int(cid_v)
					if not place_by_cid.has(cid):
						place_by_cid[cid] = pid

			var eff_qi: float = LandQi.effective_base_density(pl, false)
			place_qi[pid] = eff_qi

			var danger: int = int(pl["danger"]) if pl.has("danger") else 1
			place_danger[pid] = danger

			if pl.has("hidden") and bool(pl["hidden"]):
				hidden_places[pid] = true
				continue

			qi_values[qi_count] = eff_qi
			qi_count += 1

			# Maintain bounded sorted top-HIGH_QI_LIMIT list by (-eff_qi, pid) with O(1) fast reject.
			var cur_top_n: int = top_ids.size()
			if cur_top_n < HIGH_QI_LIMIT or eff_qi > min_top_qi or (eff_qi == min_top_qi and pid < top_ids[cur_top_n - 1]):
				var ins: int = cur_top_n
				while ins > 0:
					var prev_q: float = top_vals[ins - 1]
					if eff_qi > prev_q or (eff_qi == prev_q and pid < top_ids[ins - 1]):
						ins -= 1
					else:
						break
				if cur_top_n < HIGH_QI_LIMIT:
					top_ids.insert(ins, pid)
					top_vals.insert(ins, eff_qi)
					cur_top_n += 1
				else:
					for mv in range(cur_top_n - 1, ins, -1):
						top_ids[mv] = top_ids[mv - 1]
						top_vals[mv] = top_vals[mv - 1]
					top_ids[ins] = pid
					top_vals[ins] = eff_qi
				if cur_top_n == HIGH_QI_LIMIT:
					min_top_qi = top_vals[HIGH_QI_LIMIT - 1]

			# Maintain bounded sorted top-8 per-region high-Qi list by (-float32(eff_qi), pid) for regional spread (#78 P1-2).
			if rid != "":
				var r_ids: Array[String]
				var r_vals: PackedFloat32Array
				if high_qi_by_region.has(rid):
					r_ids = high_qi_by_region[rid] as Array[String]
					r_vals = hq_reg_vals[rid] as PackedFloat32Array
				else:
					r_ids = []
					r_vals = PackedFloat32Array()
					high_qi_by_region[rid] = r_ids
					hq_reg_vals[rid] = r_vals
				var r_n: int = r_ids.size()
				var r_lim: int = 8
				var eff_qi_f32: float = qi_values[qi_count - 1]
				if r_n < r_lim or eff_qi_f32 > r_vals[r_n - 1] or (eff_qi_f32 == r_vals[r_n - 1] and pid < r_ids[r_n - 1]):
					var r_ins: int = r_n
					while r_ins > 0:
						var prev_rq: float = r_vals[r_ins - 1]
						if eff_qi_f32 > prev_rq or (eff_qi_f32 == prev_rq and pid < r_ids[r_ins - 1]):
							r_ins -= 1
						else:
							break
					if r_n < r_lim:
						r_ids.insert(r_ins, pid)
						r_vals.insert(r_ins, eff_qi_f32)
					else:
						for mv in range(r_n - 1, r_ins, -1):
							r_ids[mv] = r_ids[mv - 1]
							r_vals[mv] = r_vals[mv - 1]
						r_ids[r_ins] = pid
						r_vals[r_ins] = eff_qi_f32
					hq_reg_vals[rid] = r_vals

			var has_market: bool = pl.has("market") and bool(pl["market"])
			if has_market:
				market_set[pid] = true
				market_places_arr.append(pid)

			var pkind: String = str(pl["kind"]) if pl.has("kind") else ""
			if danger <= 2 and (has_market or _SAFE_PLACE_KINDS.has(pkind)):
				safe_places_arr.append(pid)
				if rid != "":
					var rb_v: Variant = safe_by_region.get(rid, null)
					if rb_v == null:
						var new_rb: Array[String] = [pid]
						safe_by_region[rid] = new_rb
					else:
						(rb_v as Array[String]).append(pid)

			if pkind == "secret_realm" or (pl.has("name") and canon_sr.has(pl["name"])):
				sr_candidates.append(pid)

		# Add market hub places from WorldEconomy.TABLE if not already flagged via places.market.
		for raw_mk in markets_tbl.values():
			if not (raw_mk is Dictionary):
				continue
			var mk: Dictionary = raw_mk as Dictionary
			for hub_key in ["primary_place_id", "hub_place_id"]:
				var hpid: String = str(mk.get(hub_key, ""))
				if hpid != "" and places_tbl.has(hpid) and not market_set.has(hpid):
					var hpl: Dictionary = places_tbl[hpid] as Dictionary
					if not bool(hpl.get("hidden", false)):
						market_set[hpid] = true
						market_places_arr.append(hpid)

		market_places_arr.sort()
		safe_places_arr.sort()
		for rid in safe_by_region:
			(safe_by_region[rid] as Array[String]).sort()

		if qi_count > 0:
			qi_values.resize(qi_count)
			qi_values.sort()
			med_qi = qi_values[int(qi_count / 2)]
			top_qi = qi_values[qi_count - 1]
			top_qi_85 = top_qi * 0.85

	var entry := {
		"db_ref": weakref(db),
		"n_places": n_places,
		"n_markets": n_markets,
		"p_ver": p_ver,
		"g_ver": g_ver,
		"g_all": g_all,
		"place_region": place_region,
		"place_qi": place_qi,
		"place_danger": place_danger,
		"place_by_cid": place_by_cid,
		"safe_places": safe_places_arr,
		"safe_by_region": safe_by_region,
		"market_places": market_places_arr,
		"market_set": market_set,
		"high_qi_places": top_ids,
		"high_qi_by_region": high_qi_by_region,
		"median_qi": med_qi,
		"top_qi": top_qi,
		"top_qi_85": top_qi_85,
		"sr_candidates": sr_candidates,
		"hidden_places": hidden_places,
		"has_hidden_places": not hidden_places.is_empty(),
		# Lazily populated packed arrays aligned to db.s2_place_to_idx_view() / TravelMatrix for native S8.3.
		"packed_p2i_ver": -1,
		"packed_n_places": -1,
		"packed_place_qi": PackedFloat64Array(),
		"packed_place_danger": PackedInt32Array(),
		"plan_mat_key": "",
		"plan_n_regs": -1,
		"plan_mkt_pidx": PackedInt32Array(),
		"plan_hq_pidx": PackedInt32Array(),
		"plan_hq_qi": PackedFloat64Array(),
		"plan_hq_reg_offsets": PackedInt32Array(),
		"plan_hq_reg_pidx": PackedInt32Array(),
		"plan_hq_reg_qi": PackedFloat64Array(),
		"plan_safe_pidx": PackedInt32Array(),
		"plan_safe_reg_offsets": PackedInt32Array(),
		"plan_safe_reg_pidx": PackedInt32Array(),
	}
	if _place_cache_by_db.size() >= _MAX_PLACE_CACHE_ENTRIES:
		var dead: Array = []
		for k in _place_cache_by_db:
			var e_v: Variant = _place_cache_by_db[k]
			if not (e_v is Dictionary) or not ((e_v as Dictionary).get("db_ref", null) is WeakRef) or ((e_v as Dictionary)["db_ref"] as WeakRef).get_ref() == null:
				dead.append(k)
		for k in dead:
			_place_cache_by_db.erase(k)
		if _place_cache_by_db.size() >= _MAX_PLACE_CACHE_ENTRIES:
			_place_cache_by_db.clear()
	_place_cache_by_db[db_id] = entry
	return entry


## Returns packed `(place_qi: PackedFloat64Array, place_danger: PackedInt32Array)` aligned to
## [param place_to_idx] for native C++ `agency_eval_due_batch`, cached on [param snap]'s static cache.
static func get_packed_place_arrays(snap: Dictionary, place_to_idx: Dictionary, n_places: int) -> Dictionary:
	var sc_v: Variant = snap.get("_static_cache", null)
	if sc_v is Dictionary:
		var sc: Dictionary = sc_v as Dictionary
		if int(sc.get("packed_n_places", -1)) == n_places and (sc["packed_place_qi"] as PackedFloat64Array).size() == n_places:
			return {
				"place_qi": sc["packed_place_qi"],
				"place_danger": sc["packed_place_danger"],
			}
		var pq := PackedFloat64Array()
		var pd := PackedInt32Array()
		pq.resize(n_places)
		pd.resize(n_places)
		pq.fill(1.0)
		pd.fill(1)
		var q_map: Dictionary = sc["place_qi"] as Dictionary
		var d_map: Dictionary = sc["place_danger"] as Dictionary
		for pid in place_to_idx:
			var idx: int = int(place_to_idx[pid])
			if idx >= 0 and idx < n_places:
				if q_map.has(pid):
					pq[idx] = float(q_map[pid])
				if d_map.has(pid):
					pd[idx] = int(d_map[pid])
		sc["packed_n_places"] = n_places
		sc["packed_place_qi"] = pq
		sc["packed_place_danger"] = pd
		return {"place_qi": pq, "place_danger": pd}
	var pq_fb := PackedFloat64Array()
	var pd_fb := PackedInt32Array()
	pq_fb.resize(n_places)
	pd_fb.resize(n_places)
	pq_fb.fill(1.0)
	pd_fb.fill(1)
	var q_map_fb: Dictionary = snap.get("_place_qi", {}) as Dictionary
	var d_map_fb: Dictionary = snap.get("_place_danger", {}) as Dictionary
	for pid in place_to_idx:
		var idx: int = int(place_to_idx[pid])
		if idx >= 0 and idx < n_places:
			if q_map_fb.has(pid):
				pq_fb[idx] = float(q_map_fb[pid])
			if d_map_fb.has(pid):
				pd_fb[idx] = int(d_map_fb[pid])
	return {"place_qi": pq_fb, "place_danger": pd_fb}


## Returns cached static packed destination arrays aligned to [param mat_p2i] and [param reg_to_idx]
## for C++ `agency_score_and_plan_batch`.
static func get_packed_static_dest_arrays(
	snap: Dictionary, mat_key: String, mat_p2i: Dictionary, reg_to_idx: Dictionary, n_regs: int
) -> Dictionary:
	var sc_v: Variant = snap.get("_static_cache", null)
	if sc_v is Dictionary:
		var sc: Dictionary = sc_v as Dictionary
		if str(sc.get("plan_mat_key", "")) == mat_key and int(sc.get("plan_n_regs", -1)) == n_regs:
			return {
				"mkt_pidx": sc["plan_mkt_pidx"],
				"hq_pidx": sc["plan_hq_pidx"],
				"hq_qi": sc["plan_hq_qi"],
				"hq_reg_offsets": sc["plan_hq_reg_offsets"],
				"hq_reg_pidx": sc["plan_hq_reg_pidx"],
				"hq_reg_qi": sc["plan_hq_reg_qi"],
				"safe_pidx": sc["plan_safe_pidx"],
				"safe_reg_offsets": sc["plan_safe_reg_offsets"],
				"safe_reg_pidx": sc["plan_safe_reg_pidx"],
			}
		var mkt_arr: Array[String] = sc["market_places"] as Array[String]
		var mkt_pidx := PackedInt32Array()
		mkt_pidx.resize(mkt_arr.size())
		var mk_n: int = 0
		for mp in mkt_arr:
			var mi_v: Variant = mat_p2i.get(mp, null)
			if mi_v != null:
				mkt_pidx[mk_n] = int(mi_v)
				mk_n += 1
		if mk_n != mkt_pidx.size():
			mkt_pidx.resize(mk_n)

		var hq_arr: Array[String] = sc["high_qi_places"] as Array[String]
		var q_map: Dictionary = sc["place_qi"] as Dictionary
		var hq_pidx := PackedInt32Array()
		var hq_qi := PackedFloat64Array()
		hq_pidx.resize(hq_arr.size())
		hq_qi.resize(hq_arr.size())
		var hq_n: int = 0
		for hp in hq_arr:
			var hi_v: Variant = mat_p2i.get(hp, null)
			if hi_v != null:
				hq_pidx[hq_n] = int(hi_v)
				hq_qi[hq_n] = float(q_map.get(hp, 0.0))
				hq_n += 1
		if hq_n != hq_pidx.size():
			hq_pidx.resize(hq_n)
			hq_qi.resize(hq_n)

		var hqbr: Dictionary = sc.get("high_qi_by_region", {}) as Dictionary
		var hq_buckets: Array = []
		hq_buckets.resize(n_regs)
		for ri in n_regs:
			hq_buckets[ri] = null
		var total_hqr: int = 0
		for rk in hqbr:
			var ri_v: Variant = reg_to_idx.get(rk, null)
			if ri_v == null:
				continue
			var ri: int = int(ri_v)
			if ri >= 0 and ri < n_regs:
				var lst_hq: Array[String] = hqbr[rk] as Array[String]
				hq_buckets[ri] = lst_hq
				total_hqr += lst_hq.size()
		var hq_reg_offsets := PackedInt32Array()
		hq_reg_offsets.resize(n_regs + 1)
		var hq_reg_pidx := PackedInt32Array()
		hq_reg_pidx.resize(total_hqr)
		var hq_reg_qi := PackedFloat64Array()
		hq_reg_qi.resize(total_hqr)
		var cur_hqr: int = 0
		for ri in n_regs:
			hq_reg_offsets[ri] = cur_hqr
			var lst_v: Variant = hq_buckets[ri]
			if lst_v is Array:
				for hp in lst_v as Array:
					var hi_v: Variant = mat_p2i.get(hp, null)
					if hi_v != null:
						hq_reg_pidx[cur_hqr] = int(hi_v)
						hq_reg_qi[cur_hqr] = float(q_map.get(hp, 0.0))
						cur_hqr += 1
		hq_reg_offsets[n_regs] = cur_hqr
		if cur_hqr != hq_reg_pidx.size():
			hq_reg_pidx.resize(cur_hqr)
			hq_reg_qi.resize(cur_hqr)

		var safe_arr: Array[String] = sc["safe_places"] as Array[String]
		var safe_pidx := PackedInt32Array()
		safe_pidx.resize(safe_arr.size())
		var sf_n: int = 0
		for sp in safe_arr:
			var si_v: Variant = mat_p2i.get(sp, null)
			if si_v != null:
				safe_pidx[sf_n] = int(si_v)
				sf_n += 1
		if sf_n != safe_pidx.size():
			safe_pidx.resize(sf_n)

		var sbr: Dictionary = sc["safe_by_region"] as Dictionary
		var buckets: Array = []
		buckets.resize(n_regs)
		for ri in n_regs:
			buckets[ri] = null
		var total_sr: int = 0
		for rk in sbr:
			var ri_v: Variant = reg_to_idx.get(rk, null)
			if ri_v == null:
				continue
			var ri: int = int(ri_v)
			if ri >= 0 and ri < n_regs:
				var lst: Array[String] = sbr[rk] as Array[String]
				buckets[ri] = lst
				total_sr += lst.size()
		var safe_reg_offsets := PackedInt32Array()
		safe_reg_offsets.resize(n_regs + 1)
		var safe_reg_pidx := PackedInt32Array()
		safe_reg_pidx.resize(total_sr)
		var cur_sr: int = 0
		for ri in n_regs:
			safe_reg_offsets[ri] = cur_sr
			var lst_v: Variant = buckets[ri]
			if lst_v is Array:
				for sp in lst_v as Array:
					var si_v: Variant = mat_p2i.get(sp, null)
					if si_v != null:
						safe_reg_pidx[cur_sr] = int(si_v)
						cur_sr += 1
		safe_reg_offsets[n_regs] = cur_sr
		if cur_sr != safe_reg_pidx.size():
			safe_reg_pidx.resize(cur_sr)

		sc["plan_mat_key"] = mat_key
		sc["plan_n_regs"] = n_regs
		sc["plan_mkt_pidx"] = mkt_pidx
		sc["plan_hq_pidx"] = hq_pidx
		sc["plan_hq_qi"] = hq_qi
		sc["plan_hq_reg_offsets"] = hq_reg_offsets
		sc["plan_hq_reg_pidx"] = hq_reg_pidx
		sc["plan_hq_reg_qi"] = hq_reg_qi
		sc["plan_safe_pidx"] = safe_pidx
		sc["plan_safe_reg_offsets"] = safe_reg_offsets
		sc["plan_safe_reg_pidx"] = safe_reg_pidx
		return {
			"mkt_pidx": mkt_pidx,
			"hq_pidx": hq_pidx,
			"hq_qi": hq_qi,
			"hq_reg_offsets": hq_reg_offsets,
			"hq_reg_pidx": hq_reg_pidx,
			"hq_reg_qi": hq_reg_qi,
			"safe_pidx": safe_pidx,
			"safe_reg_offsets": safe_reg_offsets,
			"safe_reg_pidx": safe_reg_pidx,
		}
	return {}


## Builds a compact, flat per-season world-pull snapshot from live [param db] and [param gd]
## tables at [param abs_season]. Performs zero mutations to [param db] or [param gd] and runs
## in O(places + sects + wars + auctions + lost/named items + cycles + scripted events).
static func build_snapshot(db: WorldDB, gd: GameData, abs_season: int) -> Dictionary:
	var place_region := {}
	var place_qi := {}
	var place_danger := {}
	var safe_by_region := {}
	var auc_place_set := {}
	var auc_region_set := {}
	var war_place_set := {}
	var war_region_set := {}
	var relic_place_set := {}
	var relic_region_set := {}
	var sr_place_set := {}
	var sr_region_set := {}
	var trn_place_set := {}
	var trn_region_set := {}
	var crisis_place_set := {}
	var crisis_region_set := {}
	var hub_place_set := {}
	var hub_region_set := {}
	var market_set := {}
	var sect_hq := {}

	var empty_str_arr: Array[String] = []
	var snap := {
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
		# Internal O(1) lookup indices for zero-scan per-agent scoring & destination selection.
		"_place_region": place_region,
		"_place_qi": place_qi,
		"_place_danger": place_danger,
		"_safe_places": empty_str_arr.duplicate(),
		"_safe_places_by_region": safe_by_region,
		"_auction_place_set": auc_place_set,
		"_auction_region_set": auc_region_set,
		"_war_place_set": war_place_set,
		"_war_region_set": war_region_set,
		"_relic_place_set": relic_place_set,
		"_relic_region_set": relic_region_set,
		"_sr_place_set": sr_place_set,
		"_sr_region_set": sr_region_set,
		"_trn_place_set": trn_place_set,
		"_trn_region_set": trn_region_set,
		"_crisis_place_set": crisis_place_set,
		"_crisis_region_set": crisis_region_set,
		"_hub_place_set": hub_place_set,
		"_hub_region_set": hub_region_set,
		"_market_place_set": market_set,
		"_sect_hq": sect_hq,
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
	if db == null:
		return snap

	var world_tbl: Dictionary = db.table_view("world")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var auctions_tbl: Dictionary = db.table_view(MarketAuctions.TABLE)
	var markets_tbl: Dictionary = db.table_view(WorldEconomy.TABLE)

	var meta_v: Variant = world_tbl.get("w_meta", null)
	var seed_s: String = str((meta_v as Dictionary).get("seed", "")) if meta_v is Dictionary else ""

	# 1) Reuse per-DB static place geometry cache; only evaluate dynamic open secret-realm sites.
	var sc: Dictionary = _get_or_build_static_place_cache(db, places_tbl, markets_tbl)
	place_region = sc["place_region"] as Dictionary
	place_qi = sc["place_qi"] as Dictionary
	place_danger = sc["place_danger"] as Dictionary
	safe_by_region = sc["safe_by_region"] as Dictionary
	market_set = sc["market_set"] as Dictionary
	var place_by_cid: Dictionary = sc["place_by_cid"] as Dictionary
	var top_ids: Array[String] = sc["high_qi_places"] as Array[String]
	var safe_places_arr: Array[String] = sc["safe_places"] as Array[String]
	var market_places_arr: Array[String] = sc["market_places"] as Array[String]
	var sr_candidates: Array[String] = sc["sr_candidates"] as Array[String]

	snap["_static_cache"] = sc
	snap["_place_region"] = place_region
	snap["_place_qi"] = place_qi
	snap["_place_danger"] = place_danger
	snap["_safe_places"] = safe_places_arr
	snap["_safe_places_by_region"] = safe_by_region
	snap["market_places"] = market_places_arr
	snap["_market_place_set"] = market_set
	snap["high_qi_places"] = top_ids
	snap["_high_qi_by_region"] = sc.get("high_qi_by_region", {})
	snap["_median_qi"] = float(sc["median_qi"])
	snap["_top_qi"] = float(sc["top_qi"])
	snap["_top_qi_85"] = float(sc["top_qi_85"])

	var secret_realms: Array = []
	var sr_seen := {}
	for pid in sr_candidates:
		var pl_v: Variant = places_tbl.get(pid, null)
		if not (pl_v is Dictionary):
			continue
		var pl: Dictionary = pl_v as Dictionary
		if pl.has("hidden") and bool(pl["hidden"]):
			continue
		var is_open: bool = true
		if pl.has("cycle"):
			var cyc_v: Variant = pl["cycle"]
			if cyc_v is Dictionary and not (cyc_v as Dictionary).is_empty():
				var rs: Dictionary = MapChange.realm_state(pl, abs_season, seed_s)
				is_open = bool(rs.get("open", false))
		if is_open:
			var site_key: String = "site:" + pid
			if not sr_seen.has(site_key):
				sr_seen[site_key] = true
				var rid: String = str(place_region.get(pid, ""))
				secret_realms.append({
					"place_id": pid,
					"cycle_id": "open_site:" + pid,
					"cycle_type": "secret_realm",
					"region_id": rid,
				})
				sr_place_set[pid] = true
				if rid != "":
					sr_region_set[rid] = true

	# 2) Single pass over sects: HQ index, active sect seats, and synthetic `sect.wars` fallback tracker.
	var sect_places_arr: Array[String] = []
	var sect_places_seen := {}
	var sects_with_wars: Array = []
	for raw_sid in sects_tbl:
		var sv: Variant = sects_tbl[raw_sid]
		if not (sv is Dictionary): continue
		var srec: Dictionary = sv as Dictionary
		var sid: String = raw_sid if raw_sid is String else str(srec.get("id", raw_sid))
		var hq: String = str(srec.get("hq_place_id", ""))
		if sid != "" and hq != "" and places_tbl.has(hq):
			sect_hq[sid] = hq
			if str(srec.get("status", "active")) == "active" and not sect_places_seen.has(hq):
				sect_places_seen[hq] = true; sect_places_arr.append(hq)
		var sw_v0: Variant = srec.get("wars", null)
		if sw_v0 is Array and not (sw_v0 as Array).is_empty(): sects_with_wars.append([sid, sw_v0])
	sect_places_arr.sort()
	snap["_sect_places"] = sect_places_arr

	# 3) Active SectPolitics wars (`world:w_wars` + fallback `sects[].wars`).
	var war_fronts_sets := {}
	var w_wars_v: Variant = world_tbl.get(SectPolitics.WARS, null)
	if w_wars_v is Dictionary:
		var wars_arr_v: Variant = (w_wars_v as Dictionary).get("wars", null)
		if wars_arr_v is Array:
			for raw_w in wars_arr_v as Array:
				if not (raw_w is Dictionary):
					continue
				var w: Dictionary = raw_w as Dictionary
				var aid: String = str(w.get("a", ""))
				var did: String = str(w.get("d", ""))
				if aid == "" or did == "":
					continue
				var a_hq: String = str(sect_hq.get(aid, ""))
				var d_hq: String = str(sect_hq.get(did, ""))
				if d_hq != "":
					_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, d_hq)
				if a_hq != "":
					_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, a_hq)
				var goal_v: Variant = w.get("goal", null)
				if goal_v is Dictionary:
					var goal: Dictionary = goal_v as Dictionary
					var gkind: String = str(goal.get("kind", "")).strip_edges().to_lower()
					var gid: String = str(goal.get("id", ""))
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
							var reg_all: Array[String] = []
							for rpid in place_region:
								if str(place_region[rpid]) == gid:
									reg_all.append(str(rpid))
							reg_all.sort()
							var ra_lim: int = mini(reg_all.size(), 8)
							for rai in ra_lim:
								_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, aid, reg_all[rai])
								_add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, did, reg_all[rai])

	# Defensive fallback for synthetic test DBs that set `sect.wars` without `w_wars`.
	for sw_pair in sects_with_wars:
		var sid: String = str((sw_pair as Array)[0])
		for enemy_v in (sw_pair as Array)[1] as Array:
			var ehq: String = str(sect_hq.get(str(enemy_v), ""))
			if sid != "" and ehq != "": _add_war_front(war_fronts_sets, war_place_set, war_region_set, place_region, sid, ehq)

	var war_fronts_out: Dictionary = {}
	for sid in war_fronts_sets:
		var plist: Array = (war_fronts_sets[sid] as Dictionary).keys()
		plist.sort()
		war_fronts_out[sid] = _to_string_array(plist)
	snap["war_fronts"] = war_fronts_out

	var all_war_arr: Array = war_place_set.keys()
	all_war_arr.sort()
	snap["all_war_places"] = _to_string_array(all_war_arr)

	# 4) Live MarketAuctions venues (`auctions` table `"announced"` / `"open"`).
	var auction_venues: Array = []
	var auc_seen := {}
	for raw_aid in auctions_tbl:
		var av: Variant = auctions_tbl[raw_aid]
		if not (av is Dictionary):
			continue
		var auc: Dictionary = av as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		var apid: String = str(auc.get("place_id", ""))
		if apid == "" or not places_tbl.has(apid):
			continue
		var aid: String = raw_aid if raw_aid is String else str(auc.get("id", raw_aid))
		var fire_s: int = int(auc.get("fire_season", abs_season))
		var arid: String = str(auc.get("region_id", place_region.get(apid, "")))
		auc_seen[aid] = true
		auc_seen["place:" + apid] = true
		auction_venues.append({
			"place_id": apid,
			"auction_id": aid,
			"status": st,
			"fire_season": fire_s,
			"region_id": arid,
		})
		auc_place_set[apid] = true
		if arid != "":
			auc_region_set[arid] = true

	# 5) EvergreenWorldCycles active cycles (`secret_realm`, `grand_auction`, `sect_tournament`,
	#    `beast_tide`, `demonic_incursion`) — supports forced cycles at Y1200+ & natural at Y1250+.
	var tournaments: Array = []
	var crises: Array = []
	var active_cycles: Array = EvergreenWorldCycles.get_active_cycles(db, abs_season)
	for raw_c in active_cycles:
		if not (raw_c is Dictionary):
			continue
		var cyc: Dictionary = raw_c as Dictionary
		var c_entry_id: String = str(cyc.get("id", cyc.get("cycle_id", "")))
		var c_id: String = str(cyc.get("cycle_id", "")).strip_edges().to_lower()
		var c_kind: String = str(cyc.get("kind", c_id)).strip_edges().to_lower()
		var c_pid: String = str(cyc.get("place_id", cyc.get("site_id", "")))
		var c_rid: String = str(cyc.get("region_id", place_region.get(c_pid, "")))

		if c_id == EvergreenWorldCycles.CYCLE_SECRET_REALM or c_kind == "secret_realm":
			if c_pid != "" and places_tbl.has(c_pid):
				var site_key: String = "site:" + c_pid
				if sr_seen.has(site_key):
					for idx in secret_realms.size():
						var sr_d: Dictionary = secret_realms[idx] as Dictionary
						if str(sr_d.get("place_id", "")) == c_pid:
							sr_d["cycle_id"] = c_entry_id if c_entry_id != "" else "secret_realm"
							sr_d["cycle_type"] = "secret_realm"
							if c_rid != "":
								sr_d["region_id"] = c_rid
							break
				else:
					sr_seen[site_key] = true
					secret_realms.append({
						"place_id": c_pid,
						"cycle_id": c_entry_id if c_entry_id != "" else "secret_realm",
						"cycle_type": "secret_realm",
						"region_id": c_rid,
					})
				sr_place_set[c_pid] = true
				if c_rid != "":
					sr_region_set[c_rid] = true

		elif c_kind == "grand_auction":
			if c_pid != "" and places_tbl.has(c_pid):
				var live_aid: String = str(cyc.get("auction_id", c_entry_id))
				if not auc_seen.has(live_aid) and not auc_seen.has("place:" + c_pid):
					auc_seen[live_aid] = true
					auc_seen["place:" + c_pid] = true
					auction_venues.append({
						"place_id": c_pid,
						"auction_id": live_aid,
						"status": str(cyc.get("status", "announced")),
						"fire_season": int(cyc.get("fire_season", abs_season)),
						"region_id": c_rid,
					})
					auc_place_set[c_pid] = true
					if c_rid != "":
						auc_region_set[c_rid] = true

		elif c_kind == "sect_tournament":
			if c_pid != "" and places_tbl.has(c_pid):
				tournaments.append({
					"place_id": c_pid,
					"cycle_id": c_entry_id if c_entry_id != "" else "sect_tournament",
					"region_id": c_rid,
				})
				trn_place_set[c_pid] = true
				if c_rid != "":
					trn_region_set[c_rid] = true

		elif c_id == EvergreenWorldCycles.CYCLE_BEAST_TIDE or c_kind == "beast_tide" or c_kind == "demonic_incursion":
			var ctype: String = str(cyc.get("crisis_kind", c_kind))
			if ctype == "":
				ctype = "beast_tide"
			crises.append({
				"place_id": c_pid,
				"cycle_id": c_entry_id if c_entry_id != "" else ctype,
				"cycle_type": ctype,
				"region_id": c_rid,
			})
			if c_pid != "":
				crisis_place_set[c_pid] = true
			if c_rid != "":
				crisis_region_set[c_rid] = true

	if auction_venues.size() > 1:
		auction_venues.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var fa: int = int(a["fire_season"])
				var fb: int = int(b["fire_season"])
				if fa != fb:
					return fa < fb
				var pa: String = str(a["place_id"])
				var pb: String = str(b["place_id"])
				return pa < pb if pa != pb else str(a["auction_id"]) < str(b["auction_id"])
		)
	snap["auction_venues"] = auction_venues

	if secret_realms.size() > 1:
		secret_realms.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var pa: String = str(a["place_id"])
				var pb: String = str(b["place_id"])
				return pa < pb if pa != pb else str(a["cycle_id"]) < str(b["cycle_id"])
		)
	snap["secret_realms"] = secret_realms

	if tournaments.size() > 1:
		tournaments.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var pa: String = str(a["place_id"])
				var pb: String = str(b["place_id"])
				return pa < pb if pa != pb else str(a["cycle_id"]) < str(b["cycle_id"])
		)
	snap["tournaments"] = tournaments

	if crises.size() > 1:
		crises.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var pa: String = str(a["place_id"])
				var pb: String = str(b["place_id"])
				return pa < pb if pa != pb else str(a["cycle_id"]) < str(b["cycle_id"])
		)
	snap["crises"] = crises

	# 6) Unclaimed / lost named & unique relics (O(k_unclaimed) via WorldDB's incremental `_relic_unclaimed_ix`).
	var unclaimed_relics: Array = []
	var relic_seen := {}
	for raw_it in db.unclaimed_relic_items():
		if raw_it is Dictionary:
			_maybe_add_relic(
				raw_it as Dictionary, places_tbl, place_region, relic_seen, unclaimed_relics, relic_place_set, relic_region_set
			)

	if unclaimed_relics.size() > 1:
		unclaimed_relics.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var ga: int = int(a["grade"])
				var gb: int = int(b["grade"])
				if ga != gb:
					return ga > gb
				return str(a["item_id"]) < str(b["item_id"])
		)
	snap["unclaimed_relics"] = unclaimed_relics

	# 7) ScriptedWorldEvents active/imminent regional hubs (`world:w_scripted_events` + authored timeline).
	var scripted_hubs: Array = []
	var swe_state_v: Variant = world_tbl.get(ScriptedWorldEvents.WORLD_STATE_ID, null)
	var swe_state: Dictionary = swe_state_v as Dictionary if swe_state_v is Dictionary else {}
	var swe_fired_v: Variant = swe_state.get("fired", null)
	var swe_fired: Dictionary = swe_fired_v as Dictionary if swe_fired_v is Dictionary else {}

	var explicit_hubs_v: Variant = swe_state.get("active_hubs", null)
	if explicit_hubs_v is Array:
		for raw_h in explicit_hubs_v as Array:
			if not (raw_h is Dictionary):
				continue
			var hd: Dictionary = raw_h as Dictionary
			var hpid: String = _resolve_place_ref(hd.get("place_id", hd.get("place", null)), places_tbl, place_by_cid)
			if hpid == "" or hub_place_set.has(hpid):
				continue
			var hrid: String = str(hd.get("region_id", place_region.get(hpid, "")))
			hub_place_set[hpid] = true
			if hrid != "":
				hub_region_set[hrid] = true
			scripted_hubs.append({
				"place_id": hpid,
				"kind": str(hd.get("kind", "scripted_hub")),
				"region_id": hrid,
			})

	if gd != null:
		var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
		var swe_rows: Array = _get_sorted_swe_index(gd, spy)
		var n_swe: int = swe_rows.size()
		if n_swe > 0:
			var win_lo: int = abs_season - SCRIPTED_HUB_WINDOW_SEASONS
			var win_hi: int = abs_season + SCRIPTED_HUB_WINDOW_SEASONS
			var lo_i: int = 0; var hi_i: int = n_swe
			while lo_i < hi_i:
				var mid_i: int = (lo_i + hi_i) >> 1
				if int((swe_rows[mid_i] as Array)[0]) < win_lo: lo_i = mid_i + 1
				else: hi_i = mid_i
			for si_e in range(lo_i, n_swe):
				var erow: Array = swe_rows[si_e] as Array
				if int(erow[0]) > win_hi: break
				var ev_id: String = erow[1] as String
				if ev_id != "" and swe_fired.has(ev_id):
					var outcome: String = str(swe_fired[ev_id])
					if outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_DEAD or outcome == ScriptedWorldEvents.OUTCOME_SKIPPED_NO_BRANCH: continue
				var hpid: String = _resolve_place_ref(erow[2], places_tbl, place_by_cid)
				if hpid == "" or hub_place_set.has(hpid): continue
				var hrid: String = str(place_region.get(hpid, ""))
				hub_place_set[hpid] = true
				if hrid != "": hub_region_set[hrid] = true
				scripted_hubs.append({"place_id": hpid, "kind": erow[3] as String, "region_id": hrid})

	if scripted_hubs.size() > 1:
		scripted_hubs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: String = str(a["place_id"]); var pb: String = str(b["place_id"])
			return pa < pb if pa != pb else str(a["kind"]) < str(b["kind"])
		)
	snap["scripted_hubs"] = scripted_hubs

	# Precompute O(1) summary scalars for ultra-fast per-agent `score_pull()`.
	var sr_n: int = secret_realms.size(); var relic_n: int = unclaimed_relics.size()
	snap["_has_aucs"] = not auction_venues.is_empty(); snap["_has_srs"] = sr_n > 0
	snap["_sr_base_pull"] = (1.00 + minf(0.35, 0.15 * float(sr_n - 1))) if sr_n > 0 else 0.0
	snap["_has_relics"] = relic_n > 0; snap["_relic_base_pull"] = (0.85 + minf(0.40, 0.08 * float(relic_n))) if relic_n > 0 else 0.0
	snap["_has_trns"] = not tournaments.is_empty()
	snap["_has_hubs"] = not scripted_hubs.is_empty()
	snap["_has_hq"] = not top_ids.is_empty()
	snap["_has_mkts"] = not market_places_arr.is_empty()
	snap["_has_sects"] = not sect_places_arr.is_empty()

	# Fast O(1) first-match place -> ref lookup tables for _resolve_goal_destination().
	var active_cycle_ids := {}
	var sr_place_to_cycle := {}
	for raw_sr in secret_realms:
		var sr_d: Dictionary = raw_sr as Dictionary
		var spid: String = str(sr_d["place_id"])
		var scid: String = str(sr_d["cycle_id"])
		if scid != "":
			active_cycle_ids[scid] = true
		if not sr_place_to_cycle.has(spid):
			sr_place_to_cycle[spid] = scid
	var relic_place_to_item := {}
	var relic_id_set := {}
	for raw_rl in unclaimed_relics:
		var rl_d: Dictionary = raw_rl as Dictionary
		var rpid: String = str(rl_d["place_id"])
		var riid: String = str(rl_d["item_id"])
		if riid != "":
			active_cycle_ids[riid] = true
			relic_id_set[riid] = true
		if not relic_place_to_item.has(rpid):
			relic_place_to_item[rpid] = riid
	for raw_auc_c in auction_venues:
		var auc_cd: Dictionary = raw_auc_c as Dictionary
		var a_cid: String = str(auc_cd.get("auction_id", ""))
		if a_cid != "":
			active_cycle_ids[a_cid] = true
	for raw_trn_c in tournaments:
		var trn_cd: Dictionary = raw_trn_c as Dictionary
		var t_cid: String = str(trn_cd.get("cycle_id", ""))
		if t_cid != "":
			active_cycle_ids[t_cid] = true
	snap["_active_cycle_ids"] = active_cycle_ids
	var auc_place_to_id := {}
	for raw_au in auction_venues:
		var au_d: Dictionary = raw_au as Dictionary
		var apid_m: String = str(au_d["place_id"])
		if not auc_place_to_id.has(apid_m):
			auc_place_to_id[apid_m] = str(au_d["auction_id"])
	snap["_sr_place_to_cycle"] = sr_place_to_cycle
	snap["_relic_place_to_item"] = relic_place_to_item
	snap["_relic_id_set"] = relic_id_set
	snap["_auc_place_to_id"] = auc_place_to_id

	return snap


## O(1) deterministic world-pull score in `[0.0, max_pull]` (default `[0.0, 2.0]`, matching `#51`
## Formula B `world_pull(p, g)` bounds) for cultivator record [param p] and ambition [param goal_id]
## against prebuilt [param snap]. Performs ZERO table scans.
static func score_pull(p: Dictionary, goal_id: String, snap: Dictionary, cfg: Dictionary = {}) -> float:
	if p.is_empty() or snap.is_empty() or goal_id == "":
		return 0.0

	var has_cfg: bool = not cfg.is_empty()
	var max_pull: float = float(cfg.get("max_pull", DEFAULT_MAX_PULL)) if has_cfg else DEFAULT_MAX_PULL
	var pull_scale: float = float(cfg.get("pull_scale", 1.0)) if has_cfg else 1.0
	if max_pull <= 0.0 or pull_scale <= 0.0:
		return 0.0

	var raw_pull: float = 0.0

	match goal_id:
		GOAL_SEEK_BREAKTHROUGH, ALIAS_SEEK_BREAKTHROUGH_RESOURCE:
			var is_bottleneck: bool = (
				(p.has("bottleneck") and bool(p["bottleneck"]))
				or (p.has("qi_progress") and float(p["qi_progress"]) >= 0.85)
			)
			if is_bottleneck:
				raw_pull = 0.90
			elif p.has("stage") and int(p["stage"]) >= 2:
				raw_pull = 0.40
			else:
				raw_pull = 0.15
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			if bool(snap.get("_has_hq", false)):
				var cur_qi: float = float((snap["_place_qi"] as Dictionary).get(cur_place, 1.0))
				raw_pull += 0.35 if cur_qi < float(snap.get("_top_qi_85", 0.85)) else 0.15
			if bool(snap.get("_has_aucs", false)):
				raw_pull += 0.30
				var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
				if cur_region != "" and (snap["_auction_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.15
			if bool(snap.get("_has_srs", false)):
				raw_pull += 0.20

		GOAL_HUNT_RIVAL, ALIAS_PURSUE_VENDETTA:
			if (
				(p.has("has_feud") and bool(p["has_feud"]))
				or (p.has("feud_count") and int(p["feud_count"]) > 0)
				or (p.has("rival_id") and str(p["rival_id"]) != "")
			):
				raw_pull = 0.95
			var sect_id: String = p["sect_id"] if p.has("sect_id") else ""
			if sect_id != "" and (snap["war_fronts"] as Dictionary).has(sect_id):
				raw_pull += 0.65
			elif not (snap["_war_region_set"] as Dictionary).is_empty():
				var cur_place: String = p["location_id"] if p.has("location_id") else ""
				var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
				if cur_region != "" and (snap["_war_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.25
			if bool(snap.get("_has_trns", false)):
				raw_pull += 0.30
			if raw_pull > 0.0 and p.has("realm_index") and int(p["realm_index"]) >= 1:
				raw_pull += 0.10

		GOAL_EXPLORE_SECRET_REALM:
			if not bool(snap.get("_has_srs", false)):
				return 0.0
			raw_pull = float(snap["_sr_base_pull"])
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			if cur_place != "":
				var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
				if cur_region != "" and (snap["_sr_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.40
				if (snap["_sr_place_set"] as Dictionary).has(cur_place):
					raw_pull += 0.25
			if p.has("realm_index") and int(p["realm_index"]) >= 1:
				raw_pull += 0.15

		GOAL_SEEK_TREASURE, ALIAS_HUNT_LOST_RELIC:
			if bool(snap.get("_has_relics", false)):
				raw_pull = float(snap["_relic_base_pull"])
				var cur_place: String = p["location_id"] if p.has("location_id") else ""
				if cur_place != "":
					var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and (snap["_relic_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.40
					if (snap["_relic_place_set"] as Dictionary).has(cur_place):
						raw_pull += 0.30
				if p.has("realm_index") and int(p["realm_index"]) >= 1:
					raw_pull += 0.15
			elif bool(snap.get("_has_srs", false)):
				raw_pull = 0.35
			else:
				return 0.0

		GOAL_SERVE_SECT, ALIAS_CAMPAIGN_WAR_FRONT:
			var sect_id: String = p["sect_id"] if p.has("sect_id") else ""
			if sect_id == "":
				return 0.0
			if (snap["war_fronts"] as Dictionary).has(sect_id):
				raw_pull = 1.25
			elif goal_id == ALIAS_CAMPAIGN_WAR_FRONT:
				return 0.0
			if bool(snap.get("_has_trns", false)):
				raw_pull += 0.45
				var cur_place: String = p["location_id"] if p.has("location_id") else ""
				var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
				if cur_region != "" and (snap["_trn_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.20
			if not (snap["_crisis_region_set"] as Dictionary).is_empty():
				var cur_place: String = p["location_id"] if p.has("location_id") else ""
				var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
				if cur_region != "" and (snap["_crisis_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.40
			if goal_id == GOAL_SERVE_SECT:
				raw_pull += 0.20
				if p.has("sect_rank") and _SENIOR_RANKS.has(p["sect_rank"]):
					raw_pull += 0.15
				var cur_place_hq: String = p["location_id"] if p.has("location_id") else ""
				var hq_id_s: String = str((snap["_sect_hq"] as Dictionary).get(sect_id, ""))
				if hq_id_s != "" and cur_place_hq != "" and cur_place_hq != hq_id_s:
					raw_pull += 2.20

		GOAL_TRADE_OR_AUCTION, ALIAS_ATTEND_GRAND_GATHERING:
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			var cur_region: String = ""
			if bool(snap.get("_has_aucs", false)):
				raw_pull = 0.95
				if cur_place != "":
					cur_region = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and (snap["_auction_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.40
					if (snap["_auction_place_set"] as Dictionary).has(cur_place):
						raw_pull += 0.25
			if bool(snap.get("_has_trns", false)):
				raw_pull += 0.55 if goal_id == ALIAS_ATTEND_GRAND_GATHERING else 0.30
				if cur_place != "":
					if cur_region == "":
						cur_region = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and (snap["_trn_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.20
			if bool(snap.get("_has_mkts", false)):
				raw_pull += 0.25
				if p.has("linh_thach") and float(p["linh_thach"]) >= 200.0:
					raw_pull += 0.20

		GOAL_SEEK_MASTER_OR_DAO_LU, ALIAS_COURT_DAO_COMPANION:
			var no_master: bool = not p.has("master_id") or str(p["master_id"]) == ""
			var no_partner: bool = (
				(not p.has("dao_lu_id") or str(p["dao_lu_id"]) == "")
				and (not p.has("marital_status") or str(p["marital_status"]) != "married")
			)
			if no_master or no_partner:
				raw_pull = 0.55
			if (not p.has("sect_id") or str(p["sect_id"]) == "") and bool(snap.get("_has_sects", false)):
				raw_pull += 0.35
			if bool(snap.get("_has_trns", false)):
				raw_pull += 0.35
			if bool(snap.get("_has_hubs", false)):
				raw_pull += 0.30
			if bool(snap.get("_has_aucs", false)):
				raw_pull += 0.20

		GOAL_FLEE_DANGER:
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			var cur_region: String = ""
			var crisis_p: Dictionary = snap["_crisis_place_set"] as Dictionary
			var crisis_r: Dictionary = snap["_crisis_region_set"] as Dictionary
			if not crisis_p.is_empty() or not crisis_r.is_empty():
				if cur_place != "" and crisis_p.has(cur_place):
					raw_pull += 1.20
				else:
					cur_region = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and crisis_r.has(cur_region):
						raw_pull += 0.75
			var war_p: Dictionary = snap["_war_place_set"] as Dictionary
			var war_r: Dictionary = snap["_war_region_set"] as Dictionary
			if not war_p.is_empty() or not war_r.is_empty():
				if cur_place != "" and war_p.has(cur_place):
					raw_pull += 0.95
				else:
					if cur_region == "" and cur_place != "":
						cur_region = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and war_r.has(cur_region):
						raw_pull += 0.40
			var realm_idx: int = int(p["realm_index"]) if p.has("realm_index") else 0
			var pdanger: int = int((snap["_place_danger"] as Dictionary).get(cur_place, 1))
			if pdanger >= realm_idx + 3:
				raw_pull += 0.45
			if (p.has("injured_seasons") and int(p["injured_seasons"]) > 0) or (p.has("injured_this_season") and bool(p["injured_this_season"])):
				raw_pull += 0.50
			if raw_pull <= 0.0:
				return 0.0

		GOAL_WANDER_FOR_FATE:
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			if bool(snap.get("_has_hubs", false)):
				raw_pull = 0.70
				if cur_place != "":
					var cur_region: String = str((snap["_place_region"] as Dictionary).get(cur_place, ""))
					if cur_region != "" and (snap["_hub_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.35
			if bool(snap.get("_has_srs", false)) or bool(snap.get("_has_relics", false)):
				raw_pull += 0.30
			if not p.has("sect_id") or str(p["sect_id"]) == "":
				raw_pull += 0.30
			if bool(snap.get("_has_hq", false)):
				var cur_qi: float = float((snap["_place_qi"] as Dictionary).get(cur_place, 1.0))
				if cur_qi < float(snap.get("_median_qi", 1.0)):
					raw_pull += 0.25

		ALIAS_MIGRATE_FOR_QI:
			if p.has("sect_id") and str(p["sect_id"]) != "":
				return 0.0
			if not bool(snap.get("_has_hq", false)):
				return 0.0
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			var cur_qi: float = float((snap["_place_qi"] as Dictionary).get(cur_place, 1.0))
			var top_qi: float = float(snap.get("_top_qi", 1.0))
			if top_qi > cur_qi:
				raw_pull = ((top_qi / maxf(0.1, cur_qi)) - 1.0) * 0.65

		GOAL_CULTIVATE_DILIGENTLY:
			var cur_place: String = p["location_id"] if p.has("location_id") else ""
			var cur_qi: float = float((snap["_place_qi"] as Dictionary).get(cur_place, 1.0))
			raw_pull = 0.20
			if cur_qi >= float(snap.get("_top_qi_85", 0.85)):
				raw_pull += 0.65
			elif cur_qi >= float(snap.get("_median_qi", 1.0)):
				raw_pull += 0.35
			if cur_place != "" and ((snap["_crisis_place_set"] as Dictionary).has(cur_place) or (snap["_war_place_set"] as Dictionary).has(cur_place)):
				raw_pull -= 0.25
			var sect_id_c: String = p["sect_id"] if p.has("sect_id") else ""
			if sect_id_c != "":
				var hq_id_c: String = str((snap["_sect_hq"] as Dictionary).get(sect_id_c, ""))
				if hq_id_c != "" and cur_place != "":
					if cur_place == hq_id_c:
						raw_pull += 0.50
					else:
						raw_pull = 0.0

		_:
			return 0.0

	return clampf(raw_pull * pull_scale, 0.0, max_pull)


## Deterministically selects a concrete target `place_id` from [param snap] for traveling ambitions
## (`explore_secret_realm`, `trade_or_auction`, `serve_sect`, `seek_treasure`, `seek_breakthrough`,
## `flee_danger`, `wander_for_fate`, `seek_master_or_dao_lu`, `hunt_rival`, and `#51` aliases).
## Returns `""` when the cultivator should stay local or no valid destination exists.
static func pick_destination(
	p: Dictionary, goal_id: String, snap: Dictionary, rng: RandomNumberGenerator, db: WorldDB = null
) -> String:
	if p.is_empty() or snap.is_empty() or goal_id == "" or goal_id == GOAL_CULTIVATE_DILIGENTLY:
		return ""

	var cur_place: String = p["location_id"] if p.has("location_id") else ""
	var place_region: Dictionary = snap["_place_region"] as Dictionary
	var cur_region: String = str(place_region.get(cur_place, ""))
	var sect_id: String = p["sect_id"] if p.has("sect_id") else ""
	var dest: String = ""

	match goal_id:
		GOAL_EXPLORE_SECRET_REALM:
			dest = _pick_entry_place(snap["secret_realms"] as Array, cur_region, cur_place, rng, false)

		GOAL_TRADE_OR_AUCTION, ALIAS_ATTEND_GRAND_GATHERING:
			var aucs: Array = snap["auction_venues"] as Array
			var trns: Array = snap["tournaments"] as Array
			if goal_id == ALIAS_ATTEND_GRAND_GATHERING and not trns.is_empty():
				dest = _pick_entry_place(trns, cur_region, cur_place, rng, false)
			if dest == "" and not aucs.is_empty():
				dest = _pick_entry_place(aucs, cur_region, cur_place, rng, false)
			if dest == "" and not trns.is_empty():
				dest = _pick_entry_place(trns, cur_region, cur_place, rng, false)
			if dest == "":
				dest = _pick_from_str_list(snap["market_places"] as Array, cur_place, rng, false)

		GOAL_SERVE_SECT, ALIAS_CAMPAIGN_WAR_FRONT:
			var wf: Dictionary = snap["war_fronts"] as Dictionary
			if sect_id != "" and wf.has(sect_id):
				dest = _pick_from_str_list(wf[sect_id] as Array, cur_place, rng, false)
			elif goal_id == GOAL_SERVE_SECT:
				var hq_ret: String = str((snap["_sect_hq"] as Dictionary).get(sect_id, "")) if sect_id != "" else ""
				if hq_ret != "" and cur_place != "" and cur_place != hq_ret:
					dest = hq_ret
				else:
					var trns: Array = snap["tournaments"] as Array
					if not trns.is_empty():
						dest = _pick_entry_place(trns, cur_region, cur_place, rng, false)
					elif hq_ret != "" and hq_ret != cur_place:
						dest = hq_ret

		GOAL_SEEK_TREASURE, ALIAS_HUNT_LOST_RELIC:
			var relics: Array = snap["unclaimed_relics"] as Array
			if not relics.is_empty():
				dest = _pick_entry_place(relics, cur_region, cur_place, rng, false, place_region)
			else:
				dest = _pick_entry_place(snap["secret_realms"] as Array, cur_region, cur_place, rng, false)

		GOAL_SEEK_BREAKTHROUGH, ALIAS_SEEK_BREAKTHROUGH_RESOURCE:
			var place_qi: Dictionary = snap["_place_qi"] as Dictionary
			var cur_qi: float = float(place_qi.get(cur_place, 1.0))
			var better: Array[String] = []
			var hq_by_reg: Dictionary = snap.get("_high_qi_by_region", {}) as Dictionary
			if cur_region != "" and hq_by_reg.has(cur_region):
				for raw_pid in hq_by_reg[cur_region] as Array:
					var pid: String = str(raw_pid)
					if pid != cur_place and float(place_qi.get(pid, 0.0)) > cur_qi:
						better.append(pid)
						if better.size() >= 8:
							break
			var realm_i: int = int(p["realm_index"]) if p.has("realm_index") else 0
			if better.is_empty() and (realm_i >= 2 or cur_region == ""):
				var hq: Array = snap["high_qi_places"] as Array
				for raw_pid in hq:
					var pid: String = str(raw_pid)
					if pid != cur_place and float(place_qi.get(pid, 0.0)) > cur_qi:
						better.append(pid)
						if better.size() >= 24:
							break
			if not better.is_empty():
				dest = _pick_from_array(better, rng)
			elif goal_id == ALIAS_SEEK_BREAKTHROUGH_RESOURCE:
				var aucs: Array = snap["auction_venues"] as Array
				if not aucs.is_empty():
					dest = _pick_entry_place(aucs, cur_region, cur_place, rng, true)
				else:
					dest = _pick_from_str_list(snap["market_places"] as Array, cur_place, rng, true)

		GOAL_FLEE_DANGER:
			var war_p: Dictionary = snap["_war_place_set"] as Dictionary
			var crisis_p: Dictionary = snap["_crisis_place_set"] as Dictionary
			var safe_by_reg: Dictionary = snap["_safe_places_by_region"] as Dictionary
			var cands: Array[String] = []
			if cur_region != "" and safe_by_reg.has(cur_region):
				for raw_spid in safe_by_reg[cur_region] as Array:
					var spid: String = str(raw_spid)
					if spid != cur_place and not war_p.has(spid) and not crisis_p.has(spid):
						cands.append(spid)
			if cands.is_empty():
				for raw_spid in snap["_safe_places"] as Array:
					var spid: String = str(raw_spid)
					if spid != cur_place and not war_p.has(spid) and not crisis_p.has(spid):
						cands.append(spid)
						if cands.size() >= 16:
							break
			if not cands.is_empty():
				dest = _pick_from_array(cands, rng)

		GOAL_WANDER_FOR_FATE:
			var hubs: Array = snap["scripted_hubs"] as Array
			if not hubs.is_empty():
				dest = _pick_entry_place(hubs, cur_region, cur_place, rng, true)
			if dest == "":
				dest = _pick_from_str_list(snap["high_qi_places"] as Array, cur_place, rng, true)
			if dest == "":
				dest = _pick_from_str_list(snap["market_places"] as Array, cur_place, rng, true)

		ALIAS_MIGRATE_FOR_QI:
			if sect_id == "":
				var place_qi: Dictionary = snap["_place_qi"] as Dictionary
				var cur_qi: float = float(place_qi.get(cur_place, 1.0))
				var top3: Array[String] = []
				for raw_pid in snap["high_qi_places"] as Array:
					var pid: String = str(raw_pid)
					if pid != cur_place and float(place_qi.get(pid, 0.0)) > cur_qi:
						top3.append(pid)
						if top3.size() >= 3:
							break
				if not top3.is_empty():
					dest = _pick_from_array(top3, rng)

		GOAL_SEEK_MASTER_OR_DAO_LU, ALIAS_COURT_DAO_COMPANION:
			if db != null:
				var direct_tid: String = str(p.get("dao_lu_id", ""))
				if direct_tid == "":
					direct_tid = str(p.get("master_id", ""))
				if direct_tid != "":
					var trec: Dictionary = db.peek_record("people", direct_tid)
					if not trec.is_empty() and bool(trec.get("alive", false)):
						var tloc: String = str(trec.get("location_id", ""))
						if tloc != "" and tloc != cur_place:
							return tloc
			var trns: Array = snap["tournaments"] as Array
			if not trns.is_empty():
				dest = _pick_entry_place(trns, cur_region, cur_place, rng, true)
			if dest == "":
				dest = _pick_entry_place(snap["scripted_hubs"] as Array, cur_region, cur_place, rng, true)
			if dest == "":
				dest = _pick_from_str_list(snap["_sect_places"] as Array, cur_place, rng, true)

		GOAL_HUNT_RIVAL, ALIAS_PURSUE_VENDETTA:
			if db != null:
				var rival_loc: String = _find_rival_location(db, p, cur_place)
				if rival_loc != "":
					return rival_loc
			var wf: Dictionary = snap["war_fronts"] as Dictionary
			if sect_id != "" and wf.has(sect_id):
				dest = _pick_from_str_list(wf[sect_id] as Array, cur_place, rng, true)

		_:
			return ""

	return "" if dest == cur_place else dest


# --- Internal Helpers -----------------------------------------------------------------------------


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
	if not war_fronts_sets.has(sect_id):
		war_fronts_sets[sect_id] = {}
	(war_fronts_sets[sect_id] as Dictionary)[place_id] = true
	war_place_set[place_id] = true
	var rid: String = str(place_region.get(place_id, ""))
	if rid != "":
		war_region_set[rid] = true


static func _is_relic_item(it: Dictionary) -> bool:
	if bool(it.get("destroyed", false)):
		return false
	if bool(it.get("unique", false)) or bool(it.get("legendary", false)):
		return true
	if str(it.get("named", "")) != "" or str(it.get("named_id", "")) != "":
		return true
	return _LEGENDARY_RARITIES.has(str(it.get("rarity", "")).strip_edges().to_lower())


static func _maybe_add_relic(
	it: Dictionary,
	places_tbl: Dictionary,
	place_region: Dictionary,
	relic_seen: Dictionary,
	unclaimed_relics: Array,
	relic_place_set: Dictionary,
	relic_region_set: Dictionary
) -> void:
	if not _is_relic_item(it):
		return
	var iid: String = str(it.get("id", ""))
	if iid == "" or relic_seen.has(iid):
		return
	var owner_id: String = str(it.get("owner_id", ""))
	var pid: String = str(it.get("place_id", ""))
	if owner_id != "":
		if places_tbl.has(owner_id):
			pid = owner_id
		else:
			return
	if pid == "" or not places_tbl.has(pid):
		return
	relic_seen[iid] = true
	var grade: int = int(it.get("grade", it.get("tier", 0)))
	var iname: String = str(it.get("name", iid))
	unclaimed_relics.append({
		"item_id": iid,
		"place_id": pid,
		"grade": grade,
		"name": iname,
	})
	relic_place_set[pid] = true
	var rid: String = str(place_region.get(pid, ""))
	if rid != "":
		relic_region_set[rid] = true


static func _resolve_place_ref(raw_ref: Variant, places_tbl: Dictionary, place_by_cid: Dictionary) -> String:
	if raw_ref == null:
		return ""
	if raw_ref is int or raw_ref is float:
		var mapped: String = str(place_by_cid.get(int(raw_ref), ""))
		return mapped if mapped != "" and places_tbl.has(mapped) else ""
	var s: String = str(raw_ref).strip_edges()
	if s == "":
		return ""
	if places_tbl.has(s):
		return s
	if s.is_valid_int() and place_by_cid.has(int(s)):
		return str(place_by_cid[int(s)])
	return ""


static func _find_rival_location(db: WorldDB, p: Dictionary, cur_place: String) -> String:
	var direct_rid: String = str(p.get("rival_id", ""))
	if direct_rid != "":
		var rrec: Dictionary = db.peek_record("people", direct_rid)
		if not rrec.is_empty() and bool(rrec.get("alive", false)):
			var rloc: String = str(rrec.get("location_id", ""))
			if rloc != "" and rloc != cur_place:
				return rloc
	var pid: String = str(p.get("id", ""))
	if pid == "":
		return ""
	var best_tid: String = ""
	var best_loc: String = ""
	var best_prio: int = -1
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var other_id: String = str(t.get("b", "")) if str(t.get("a", "")) == pid else str(t.get("a", ""))
		if other_id == "" or other_id == pid:
			continue
		var prio: int = 0
		var feud_v: Variant = t.get("feud", null)
		if (feud_v is Dictionary and not (feud_v as Dictionary).is_empty()) or (feud_v is bool and bool(feud_v)):
			prio = 3
		else:
			var soft_v: Variant = t.get("soft", null)
			if soft_v is Dictionary:
				var skind: String = str((soft_v as Dictionary).get("kind", ""))
				if skind == "enmity":
					prio = 2
				elif skind == "rival":
					prio = 1
		if prio <= 0:
			continue
		var orec: Dictionary = db.peek_record("people", other_id)
		if orec.is_empty() or not bool(orec.get("alive", false)):
			continue
		var oloc: String = str(orec.get("location_id", ""))
		if oloc == "" or oloc == cur_place:
			continue
		if prio > best_prio or (prio == best_prio and (best_tid == "" or other_id < best_tid)):
			best_prio = prio
			best_tid = other_id
			best_loc = oloc
	return best_loc


static func _pick_entry_place(
	entries: Array,
	cur_region: String,
	cur_place: String,
	rng: RandomNumberGenerator,
	exclude_current: bool,
	place_region_fallback: Dictionary = {}
) -> String:
	if entries.is_empty():
		return ""
	var reg_cands: Array[String] = []
	var all_cands: Array[String] = []
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		if pid == "":
			continue
		if exclude_current and pid == cur_place:
			continue
		all_cands.append(pid)
		var erid: String = str(ed.get("region_id", place_region_fallback.get(pid, "")))
		if cur_region != "" and erid == cur_region:
			reg_cands.append(pid)
	if not reg_cands.is_empty():
		return _pick_from_array(reg_cands, rng)
	if not all_cands.is_empty():
		return _pick_from_array(all_cands, rng)
	return ""


static func _pick_from_str_list(
	arr: Array, cur_place: String, rng: RandomNumberGenerator, exclude_current: bool
) -> String:
	var n: int = arr.size()
	if n == 0:
		return ""
	if not exclude_current:
		var idx: int = rng.randi_range(0, n - 1) if rng != null else 0
		return str(arr[idx])
	if n == 1:
		var only: String = str(arr[0])
		return "" if only == cur_place else only
	var start: int = rng.randi_range(0, n - 1) if rng != null else 0
	for off in n:
		var cand: String = str(arr[(start + off) % n])
		if cand != cur_place:
			return cand
	return ""


static func _pick_from_array(arr: Array[String], rng: RandomNumberGenerator) -> String:
	if arr.is_empty():
		return ""
	var idx: int = rng.randi_range(0, arr.size() - 1) if rng != null else 0
	return arr[idx]


static func _to_string_array(arr: Array) -> Array[String]:
	var out: Array[String] = []
	out.resize(arr.size())
	for i in arr.size():
		out[i] = str(arr[i])
	return out
