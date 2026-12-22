class_name MarketAuctions
extends RefCounted
## Staggered Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*, Phase C2) and Place Claim Box.
##
## Spec: design/gdd/market.md (Rules 10 Ch. 2C, 11, Formulas F7-F8, AC-MK-13a/c/d/e).
## Data: assets/data/economy.json (`auction`, `appraisal`, `money`).

const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")
const _Bidding := preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _Clearing := preload("res://src/gameplay/economy/market_auctions_clearing.gd")

const TABLE := "auctions"
const AUCTION_OWNER_PREFIX := "auction:"
const CLAIM_OWNER_PREFIX := "claim:"
const PENDING_REFUND_KEY := "_pending_auction_refund"

## Canonical House-lot category key order for `auction.house_category_weights`
## (and uniform `1/9` fallback when weights are absent/empty).
const _HOUSE_CATS: Array[String] = [
	"artifact",
	"phu_bao",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
	"treasure",
]

static var _place_cache_db_id: int = 0
static var _active_auc_db_id: int = 0

static var _gd_cache: Dictionary = {}
const _GD_CACHE_PRUNE_THRESHOLD := 16
const _HOUSE_POOL_FILES: Array[String] = [
	"items_recipes",
	"items_named",
	"crafting_diagrams",
	"items_treasures",
	"creatures_linh_thu",
	"creatures_linh_trung",
]


static func _prune_gd_cache() -> void:
	if _gd_cache.size() < _GD_CACHE_PRUNE_THRESHOLD:
		return
	var stale: Array = []
	for k in _gd_cache:
		var ev: Variant = _gd_cache[k]
		if not (ev is Dictionary):
			stale.append(k)
			continue
		var wr: Variant = (ev as Dictionary).get("gd_ref")
		if not (wr is WeakRef) or (wr as WeakRef).get_ref() == null:
			stale.append(k)
	for k in stale:
		_gd_cache.erase(k)


static func _populate_gd_econ_entry(
	entry: Dictionary, has_econ: bool, econ: Variant, auc_raw: Variant, ga_raw: Variant, mon_raw: Variant
) -> void:
	entry["has_econ"] = has_econ
	entry["econ_file"] = econ
	entry["auction_raw"] = auc_raw
	entry["auction_cfg"] = auc_raw as Dictionary if auc_raw is Dictionary else {}
	entry["ga_raw"] = ga_raw
	entry["money_raw"] = mon_raw
	entry["reserve_mult"] = float((mon_raw as Dictionary).get("reserve_mult", 4)) if mon_raw is Dictionary else 4.0
	var by_id: Dictionary = {}
	var by_name: Dictionary = {}
	var specs_by_id: Dictionary = {}
	var specs_by_name: Dictionary = {}
	var has_v: bool = false
	if ga_raw is Dictionary:
		var venues_v: Variant = (ga_raw as Dictionary).get("venues")
		if venues_v is Array:
			var venues_arr: Array = venues_v as Array
			for i in venues_arr.size():
				var raw_v: Variant = venues_arr[i]
				if not (raw_v is Dictionary):
					continue
				var v: Dictionary = raw_v as Dictionary
				var vpid: int = int(v.get("place_id", -1))
				var vname_l: String = str(v.get("place_name", "")).strip_edges().to_lower()
				if vpid < 0 and vname_l == "":
					continue
				has_v = true
				var sp: Array[String] = []
				var raw_sp: Variant = v.get("specialty_categories")
				if raw_sp is Array:
					for raw_c in raw_sp as Array:
						var cs: String = str(raw_c).strip_edges()
						if cs != "" and not sp.has(cs):
							sp.append(cs)
				var rec := [v, i]
				if vpid >= 0 and not by_id.has(vpid):
					by_id[vpid] = rec
					specs_by_id[vpid] = sp
				if vname_l != "" and not by_name.has(vname_l):
					by_name[vname_l] = rec
					specs_by_name[vname_l] = sp
	entry["has_venues"] = has_v
	entry["venues_by_id"] = by_id
	entry["venues_by_name"] = by_name
	entry["venues_specs_by_id"] = specs_by_id
	entry["venues_specs_by_name"] = specs_by_name


static func _gd_cache_entry(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var gid: int = gd.get_instance_id()
	var ev: Variant = _gd_cache.get(gid)
	if ev is Dictionary:
		var entry: Dictionary = ev as Dictionary
		var wr: Variant = entry.get("gd_ref")
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), gd):
			if bool(entry["frozen"]):
				return entry
			var has_econ_u: bool = gd.registry != null and gd.registry.has_file(WorldEconomy.FILE)
			var econ_u: Variant = gd.file(WorldEconomy.FILE) if has_econ_u else null
			var auc_u: Variant = (econ_u as Dictionary).get("auction") if has_econ_u else null
			var ga_u: Variant = (econ_u as Dictionary).get("grand_auctions") if has_econ_u else null
			var mon_u: Variant = (econ_u as Dictionary).get("money") if has_econ_u else null
			if (
				has_econ_u == bool(entry["has_econ"])
				and (
					not has_econ_u
					or (
						is_same(econ_u, entry["econ_file"])
						and is_same(auc_u, entry["auction_raw"])
						and is_same(ga_u, entry["ga_raw"])
						and is_same(mon_u, entry["money_raw"])
					)
				)
			):
				return entry
			entry["frozen"] = gd.is_frozen()
			_populate_gd_econ_entry(entry, has_econ_u, econ_u, auc_u, ga_u, mon_u)
			return entry
	_prune_gd_cache()
	var has_econ: bool = gd.registry != null and gd.registry.has_file(WorldEconomy.FILE)
	var econ: Variant = gd.file(WorldEconomy.FILE) if has_econ else null
	var new_entry := {
		"gd_ref": weakref(gd),
		"frozen": gd.is_frozen(),
		"house_ready": false,
		"house_pools": {},
		"house_file_refs": [],
	}
	_populate_gd_econ_entry(
		new_entry,
		has_econ,
		econ,
		(econ as Dictionary).get("auction") if has_econ else null,
		(econ as Dictionary).get("grand_auctions") if has_econ else null,
		(econ as Dictionary).get("money") if has_econ else null
	)
	_gd_cache[gid] = new_entry
	return new_entry


static func _gd_auction_config(gd: GameData) -> Dictionary:
	var entry: Dictionary = _gd_cache_entry(gd)
	return entry["auction_cfg"] as Dictionary if not entry.is_empty() else {}


static func _gd_reserve_mult(gd: GameData) -> float:
	var entry: Dictionary = _gd_cache_entry(gd)
	return float(entry["reserve_mult"]) if not entry.is_empty() else 4.0


static func _sorted_keys_of(gd: GameData, file_name: String, key: String) -> Array[String]:
	var out: Array[String] = []
	if gd.registry != null and gd.registry.has_file(file_name):
		var m: Variant = gd.file(file_name).get(key, null)
		if m is Dictionary:
			for k in (m as Dictionary).keys():
				out.append(str(k))
	out.sort()
	return out


static func _gd_house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	if gd == null:
		return {}
	var entry: Dictionary = _gd_cache_entry(gd)
	var is_frz: bool = bool(entry["frozen"])
	var has_reg: bool = gd.registry != null
	if bool(entry["house_ready"]):
		if is_frz:
			return entry["house_pools"] as Dictionary
		var old_refs: Array = entry["house_file_refs"] as Array
		var same_all: bool = old_refs.size() == _HOUSE_POOL_FILES.size()
		if same_all:
			for fi in _HOUSE_POOL_FILES.size():
				var fn: String = _HOUSE_POOL_FILES[fi]
				var cur_f: Variant = gd.file(fn) if (has_reg and gd.registry.has_file(fn)) else null
				if not is_same(cur_f, old_refs[fi]):
					same_all = false
					break
		if same_all:
			return entry["house_pools"] as Dictionary
	var refs: Array = []
	if not is_frz:
		refs.resize(_HOUSE_POOL_FILES.size())
		for fi in _HOUSE_POOL_FILES.size():
			var fn: String = _HOUSE_POOL_FILES[fi]
			refs[fi] = gd.file(fn) if (has_reg and gd.registry.has_file(fn)) else null
	var max_uses_pills: Array[String] = []
	for r in gd.recipes():
		if r is Dictionary:
			var eff_v: Variant = r.get("effect", null)
			var rid: String = str(r.get("id", ""))
			if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0 and rid != "":
				max_uses_pills.append(rid)
	max_uses_pills.sort()
	var bp_g2: Array[String] = []
	var bp_g23: Array[String] = []
	if has_reg and gd.registry.has_file("items_named"):
		for nv in Array(gd.file("items_named").get("named", [])):
			if nv is Dictionary:
				var g: int = int((nv as Dictionary).get("grade", -1))
				var nid: String = str((nv as Dictionary).get("id", ""))
				if nid != "" and (g == 2 or g == 3) and items.is_craftable_named(nid):
					if g == 2:
						bp_g2.append(nid)
					bp_g23.append(nid)
	bp_g2.sort()
	bp_g23.sort()
	var dm_g2: Array[String] = []
	var dm_g23: Array[String] = []
	var dm_g4: Array[String] = []
	if has_reg and gd.registry.has_file("crafting_diagrams"):
		for dv in Array(gd.file("crafting_diagrams").get("diagrams", [])):
			if dv is Dictionary:
				var g: int = int((dv as Dictionary).get("grade", -1))
				var did: String = str((dv as Dictionary).get("id", ""))
				if did != "" and did != "truong_xa":
					if g == 2:
						dm_g2.append(did)
						dm_g23.append(did)
					elif g == 3:
						dm_g23.append(did)
					elif g == 4:
						dm_g4.append(did)
	dm_g2.sort()
	dm_g23.sort()
	dm_g4.sort()
	var treasures_city: Array[String] = []
	var treasures_gs: Array[String] = []
	if has_reg and gd.registry.has_file("items_treasures"):
		for tv in Array(gd.file("items_treasures").get("treasures", [])):
			if tv is Dictionary:
				var td: Dictionary = tv as Dictionary
				var tid: String = str(td.get("id", ""))
				var trar: int = int(td.get("rarity", 0))
				if tid == "" or tid == "dao_an" or tid == "dao_slip":
					continue
				if trar <= 5:
					treasures_city.append(tid)
				if trar <= 6:
					treasures_gs.append(tid)
	treasures_city.sort()
	treasures_gs.sort()
	var pools := {
		"max_uses_pills": max_uses_pills,
		"bp_g2": bp_g2,
		"bp_g23": bp_g23,
		"dm_g2": dm_g2,
		"dm_g23": dm_g23,
		"dm_g4": dm_g4,
		"treasures_city": treasures_city,
		"treasures_gs": treasures_gs,
		"beast_fams": _sorted_keys_of(gd, "creatures_linh_thu", "beast_families"),
		"insect_sps": _sorted_keys_of(gd, "creatures_linh_trung", "species"),
	}
	entry["house_pools"] = pools
	entry["house_file_refs"] = refs
	entry["house_ready"] = true
	return pools


static func _lookup_grand_venue_match(entry: Dictionary, place: Dictionary) -> Array:
	if not bool(entry.get("has_venues", false)) or place.is_empty():
		return []
	var by_id: Dictionary = entry["venues_by_id"] as Dictionary
	var by_name: Dictionary = entry["venues_by_name"] as Dictionary
	var best_idx: int = 2147483647
	var best_key: Variant = null
	var best_by_id: bool = false
	var best_v: Dictionary = {}
	var p_cid_v: Variant = place.get("continent_id")
	var p_cid: int = int(p_cid_v) if p_cid_v != null else -1
	if p_cid >= 0:
		var m_cid: Variant = by_id.get(p_cid)
		if m_cid is Array:
			var ma: Array = m_cid as Array
			best_idx = int(ma[1])
			best_v = ma[0] as Dictionary
			best_key = p_cid
			best_by_id = true
	var pid_v: Variant = place.get("id")
	if pid_v != null:
		var pid_s: String = (pid_v as String if pid_v is String else str(pid_v)).strip_edges()
		if pid_s.is_valid_int():
			var pid_num: int = int(pid_s)
			if pid_num >= 0 and pid_num != p_cid:
				var m_pid: Variant = by_id.get(pid_num)
				if m_pid is Array and int((m_pid as Array)[1]) < best_idx:
					var mp: Array = m_pid as Array
					best_idx = int(mp[1])
					best_v = mp[0] as Dictionary
					best_key = pid_num
					best_by_id = true
	if best_idx > 0 and not by_name.is_empty():
		var pn_v: Variant = place.get("name")
		if pn_v != null:
			var p_name_l: String = (pn_v as String if pn_v is String else str(pn_v)).strip_edges().to_lower()
			if p_name_l != "":
				var m_nm: Variant = by_name.get(p_name_l)
				if m_nm is Array and int((m_nm as Array)[1]) < best_idx:
					var mn: Array = m_nm as Array
					best_idx = int(mn[1])
					best_v = mn[0] as Dictionary
					best_key = p_name_l
					best_by_id = false
	return [] if best_key == null else [best_v, best_key, best_by_id]


static func _market_sect_id_from_tables(
	db: WorldDB, region_id: String, regs_tbl: Dictionary, sects_tbl: Dictionary, mkts_tbl: Dictionary
) -> String:
	if region_id == "":
		return ""
	var reg_v: Variant = regs_tbl.get(region_id)
	if not (reg_v is Dictionary):
		return ""
	var reg: Dictionary = reg_v as Dictionary
	var h_v: Variant = reg.get("holder")
	if h_v == null:
		return ""
	var h_id: String = h_v as String if h_v is String else str(h_v)
	if h_id == "":
		return ""
	var s_v: Variant = sects_tbl.get(h_id)
	if not (s_v is Dictionary):
		return ""
	var s: Dictionary = s_v as Dictionary
	if s.is_empty() or s.get("kind") != "great" or s.get("status") != "active":
		return ""
	var mid: String = WorldEconomy.market_id(h_id)
	var m_v: Variant = mkts_tbl.get(mid)
	if m_v is Dictionary:
		var sid_v: Variant = (m_v as Dictionary).get("sect_id")
		return sid_v as String if sid_v is String else ("" if sid_v == null else str(sid_v))
	var fb_mid: String = WorldEconomy.market_of_region(db, reg)
	if fb_mid == "":
		return ""
	var fb_v: Variant = mkts_tbl.get(fb_mid)
	if not (fb_v is Dictionary):
		return ""
	var fb_sid: Variant = (fb_v as Dictionary).get("sect_id")
	return fb_sid as String if fb_sid is String else ("" if fb_sid == null else str(fb_sid))


static func _allowed_regs_into(
	place_id: String,
	reg_id: String,
	market_sect_id: String,
	region_map: Dictionary,
	mkts_tbl: Dictionary,
	out_regs: Dictionary,
	validate_place: bool
) -> bool:
	var eff_reg: String = reg_id if (reg_id != "" or place_id == "") else str(region_map.get(place_id, ""))
	var mregs: Dictionary = {}
	var has_mregs: bool = false
	if market_sect_id != "":
		var m_v: Variant = mkts_tbl.get(WorldEconomy.market_id(market_sect_id))
		if m_v is Dictionary:
			var mr_v: Variant = (m_v as Dictionary).get("regions")
			if mr_v is Dictionary and not (mr_v as Dictionary).is_empty():
				mregs = mr_v as Dictionary
				has_mregs = true
	if validate_place:
		var place_reg: String = str(region_map.get(place_id, "")) if place_id != "" else ""
		if eff_reg == "" and not has_mregs:
			return false
		if place_id != "":
			if place_reg == "":
				return false
			if place_reg != eff_reg and (not has_mregs or not mregs.has(place_reg)):
				return false
	var wrote: bool = false
	if eff_reg != "":
		out_regs[eff_reg] = true
		wrote = true
	if has_mregs:
		for rk in mregs:
			var rks: String = rk as String if rk is String else str(rk)
			if rks != "":
				out_regs[rks] = true
				wrote = true
	return wrote


static func _is_venue_closed_tables(
	db: WorldDB,
	place_id: String,
	places_tbl: Dictionary,
	regs_tbl: Dictionary,
	sects_tbl: Dictionary,
	mkts_tbl: Dictionary
) -> bool:
	if db == null or place_id == "":
		return true
	var p_v: Variant = places_tbl.get(place_id)
	if not (p_v is Dictionary) or (p_v as Dictionary).is_empty():
		return true
	var place: Dictionary = p_v as Dictionary
	for pk in ["holder", "sect_id"]:
		var sid_v: Variant = place.get(pk)
		var sid: String = sid_v as String if sid_v is String else ("" if sid_v == null else str(sid_v))
		if sid != "":
			var sr_v: Variant = sects_tbl.get(sid)
			return not (sr_v is Dictionary) or (sr_v as Dictionary).is_empty() or str((sr_v as Dictionary).get("status", "active")) != "active"
	var reg_v: Variant = place.get("region_id")
	var reg_id: String = reg_v as String if reg_v is String else ("" if reg_v == null else str(reg_v))
	var msid: String = _market_sect_id_from_tables(db, reg_id, regs_tbl, sects_tbl, mkts_tbl)
	if msid != "":
		var msr_v: Variant = sects_tbl.get(msid)
		return not (msr_v is Dictionary) or (msr_v as Dictionary).is_empty() or str((msr_v as Dictionary).get("status", "active")) != "active"
	return false


static func _active_holder_and_market_sect(db: WorldDB, place_id: String) -> Array[String]:
	if db == null or place_id == "":
		return ["", ""]
	var places_tbl: Dictionary = db.table_view("places")
	var p_v: Variant = places_tbl.get(place_id)
	if not (p_v is Dictionary):
		return ["", ""]
	var place: Dictionary = p_v as Dictionary
	var sects_tbl: Dictionary = db.table_view("sects")
	var holder_id: String = ""
	for pk in ["holder", "sect_id"]:
		var sid_v: Variant = place.get(pk)
		var sid: String = sid_v as String if sid_v is String else ("" if sid_v == null else str(sid_v))
		if sid != "":
			var sr_v: Variant = sects_tbl.get(sid)
			if sr_v is Dictionary and (sr_v as Dictionary).get("status") == "active":
				holder_id = sid
				break
	var reg_v: Variant = place.get("region_id")
	var reg_id: String = reg_v as String if reg_v is String else ("" if reg_v == null else str(reg_v))
	var msid: String = _market_sect_id_from_tables(
		db, reg_id, db.table_view("regions"), sects_tbl, db.table_view(WorldEconomy.TABLE)
	)
	return [holder_id, msid]


static func _sort_cash_desc_fast(entries: Array) -> void:
	var n: int = entries.size()
	if n <= 1:
		return
	if n <= 16:
		for i in range(1, n):
			var cur: Dictionary = entries[i] as Dictionary
			var cm: int = int(cur["cash_max"])
			var nid: String = cur["nid"] as String
			var j: int = i - 1
			while j >= 0:
				var prev: Dictionary = entries[j] as Dictionary
				var pcm: int = int(prev["cash_max"])
				if pcm > cm or (pcm == cm and (prev["nid"] as String) < nid):
					break
				entries[j + 1] = prev
				j -= 1
			entries[j + 1] = cur
		return
	var by_cm: Dictionary = {}
	var uniq_cms := PackedInt64Array()
	for i in n:
		var e: Dictionary = entries[i] as Dictionary
		var cm: int = int(e["cash_max"])
		var cur_v: Variant = by_cm.get(cm)
		if cur_v == null:
			by_cm[cm] = e
			uniq_cms.append(cm)
		elif cur_v is Dictionary:
			by_cm[cm] = [cur_v, e]
		else:
			(cur_v as Array).append(e)
	uniq_cms.sort()
	var w: int = 0
	for ui in range(uniq_cms.size() - 1, -1, -1):
		var bucket: Variant = by_cm[uniq_cms[ui]]
		if bucket is Dictionary:
			entries[w] = bucket
			w += 1
		else:
			var arr: Array = bucket as Array
			var m: int = arr.size()
			var ids := PackedStringArray()
			ids.resize(m)
			var by_id: Dictionary = {}
			var has_dup: bool = false
			for ai in m:
				var ae: Dictionary = arr[ai] as Dictionary
				var aid: String = ae["nid"] as String
				if by_id.has(aid):
					has_dup = true
					break
				ids[ai] = aid
				by_id[aid] = ae
			if has_dup:
				arr.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["nid"] as String) < (b["nid"] as String))
				for ai in m:
					entries[w] = arr[ai]
					w += 1
			else:
				ids.sort()
				for ai in m:
					entries[w] = by_id[ids[ai]]
					w += 1


static func _sync_cache_ids() -> void:
	_place_cache_db_id = _Pool.place_cache_db_id
	_active_auc_db_id = _Pool.active_auc_db_id


## Clears cached per-WorldDB venue and active-auction indices (primarily for test isolation).
static func clear_caches() -> void:
	_Pool.clear_caches()
	_gd_cache.clear()
	_place_cache_db_id = 0
	_active_auc_db_id = 0


## Evicts per-WorldDB venue and active-auction indices for [param db_id] without touching global GameData caches.
static func evict_db_cache(db_id: int) -> void:
	_Pool.evict_db_cache(db_id)
	_sync_cache_ids()


## Returns the `auction` configuration block from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	return _gd_auction_config(gd)


## Picks a House-lot category deterministically in canonical `_HOUSE_CATS` key order
## (plus optional data-enabled categories such as `"treasure"` when weighted `> 0`)
## using `auction.house_category_weights` from `assets/data/economy.json`.
static func pick_house_category(gd: GameData, arng: RandomNumberGenerator) -> String:
	return _Pool.pick_house_category(gd, arng)


## Owner id used for items held in escrow by auction [param auction_id].
static func auction_owner(auction_id: String) -> String:
	return AUCTION_OWNER_PREFIX + auction_id


## Owner id used for a player's non-decaying Place Claim Box at [param place_id].
static func claim_owner(place_id: String, person_id: String) -> String:
	return "%s%s:%s" % [CLAIM_OWNER_PREFIX, place_id, person_id]


## Deterministic quadrennial stagger predicate (`posmod(S_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0`).
static func is_scheduled_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> bool:
	var m: int = maxi(1, stagger_mod)
	return posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m) == 0


## Next absolute season `>= s_abs` when [param place_id] fires an auction.
static func next_fire_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> int:
	var m: int = maxi(1, stagger_mod)
	var rem: int = posmod(s_abs + RngUtils.keyed_index("auc_sched:%s" % place_id, m), m)
	return s_abs if rem == 0 else s_abs + (m - rem)


## Minimum bid step `step(b) = max(bid_step_min, ceil(bid_step_rate * b))` (default `max(10, ceil(0.05 * b))`).
static func bid_step(gd: GameData, bid: int) -> int:
	return _Pool.bid_step(gd, bid)


## Player listing fee deposit `max(1, floor(listing_fee_rate * V_appraised))` (`0.02 * V`).
static func listing_fee_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.listing_fee_of(gd, v_appraised)


## House lot reserve `max(1, ceil(house_reserve_mult * V_appraised - 1e-6))` (`0.90 * V`).
static func house_reserve_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.house_reserve_of(gd, v_appraised)


## Returning unsold lot reserve `max(1, ceil(returning_lot_reserve_mult * V_appraised - 1e-6))` (`0.80 * V`),
## capped at [method house_reserve_of] so returning unsold lots surface as genuine bargains.
static func returning_lot_reserve_of(gd: GameData, v_appraised: int, unsold_count: int = 1) -> int:
	var h_res: int = house_reserve_of(gd, v_appraised)
	if unsold_count <= 0:
		return h_res
	var mult: float = float(config(gd).get("returning_lot_reserve_mult", 0.80))
	var ret_res: int = maxi(1, int(ceil(mult * float(maxi(1, v_appraised)) - 1e-6)))
	return mini(h_res, ret_res)


## Looks up the matching continental `grand_auctions.venues` metadata entry from `assets/data/economy.json`
## for [param place] (by `continent_id`, numeric `id`, or case-insensitive `name`). Returns `{}` if not a Grand Venue.
static func grand_venue_for_place(gd: GameData, place: Dictionary) -> Dictionary:
	if gd == null or place.is_empty():
		return {}
	var m: Array = _lookup_grand_venue_match(_gd_cache_entry(gd), place)
	return {} if m.is_empty() else m[0] as Dictionary


## Returns the authored `specialty_categories` list for [param place] if it is one of the 10 Grand Auction venues.
static func venue_specialty_categories(gd: GameData, place: Dictionary) -> Array[String]:
	if gd == null or place.is_empty():
		return []
	var entry: Dictionary = _gd_cache_entry(gd)
	var m: Array = _lookup_grand_venue_match(entry, place)
	if m.is_empty():
		return []
	var specs_map: Dictionary = (
		entry["venues_specs_by_id"] if bool(m[2]) else entry["venues_specs_by_name"]
	) as Dictionary
	var sp: Variant = specs_map.get(m[1])
	return (sp as Array[String]).duplicate() if sp is Array else []


static func _map_specialty_to_house_cat(spec_cat: String, arng: RandomNumberGenerator) -> String:
	if _HOUSE_CATS.has(spec_cat):
		return spec_cat
	match spec_cat:
		"pill":
			return "max_uses_pill"
		"herb":
			return "max_uses_pill" if arng.randf() < 0.6 else "storage"
		"ore":
			return "artifact_blueprint" if arng.randf() < 0.5 else "artifact"
		_:
			return ""


## Picks a House-lot category for [param place], biasing `grand_venue_specialty_bias` (`0.60`) of draws
## toward the venue's authored `grand_auctions.venues[].specialty_categories` when applicable.
static func pick_house_category_for_place(gd: GameData, arng: RandomNumberGenerator, place: Dictionary) -> String:
	var specs: Array[String] = venue_specialty_categories(gd, place)
	if not specs.is_empty():
		var cfg: Dictionary = config(gd)
		var bias: float = clampf(float(cfg.get("grand_venue_specialty_bias", 0.60)), 0.0, 1.0)
		if arng.randf() < bias:
			var raw_w: Variant = cfg.get("house_category_weights", null)
			var wmap: Dictionary = raw_w as Dictionary if raw_w is Dictionary else {}
			var cats: Array[String] = []
			var weights: Array[float] = []
			var total: float = 0.0
			for sc in specs:
				var mapped: String = _map_specialty_to_house_cat(sc, arng)
				if mapped == "":
					continue
				var w: float = maxf(8.0, float(wmap.get(mapped, 15.0)))
				cats.append(mapped)
				weights.append(w)
				total += w
			if total > 0.0:
				var u: float = arng.randf() * total
				var acc: float = 0.0
				for i in cats.size():
					acc += weights[i]
					if u < acc:
						return cats[i]
				return cats[cats.size() - 1]
	return pick_house_category(gd, arng)


## Spawns a House lot item biased by [param place]'s Grand Auction `specialty_categories` (if any).
static func spawn_house_lot_item_for_place(
	gd: GameData,
	items: ItemFactory,
	arng: RandomNumberGenerator,
	is_great_seat: bool,
	place: Dictionary,
	house_pools: Dictionary = {}
) -> Dictionary:
	var pools: Dictionary = house_pools if not house_pools.is_empty() else _Pool.house_pool_for(gd, items)
	var cat: String = pick_house_category_for_place(gd, arng, place)
	match cat:
		"max_uses_pill":
			var pil: Dictionary = _Pool.spawn_house_max_uses_pill(gd, items, arng, pools)
			return pil if not pil.is_empty() else items.storage(arng.randi_range(3, 5) if is_great_seat else 3)
		"artifact":
			return items.artifact(
				arng,
				arng.randi_range(2, 4) if is_great_seat else arng.randi_range(2, 3),
				arng.randi_range(2, 3) if is_great_seat else 2
			)
		"phu_bao":
			var pb_tier: int = arng.randi_range(2, 3) if is_great_seat else 2
			var elems: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
			var el: String = elems[arng.randi_range(0, elems.size() - 1)]
			var pb_tpl: String = "phu_bao_t%d" % pb_tier
			return items.phu_bao(
				pb_tier, pb_tpl, el, -1, "", {"template": pb_tpl, "name": "Phù Bảo T%d (%s)" % [pb_tier, el]}
			)
		"artifact_blueprint":
			var bps: Array = (pools.get("bp_g23", []) if is_great_seat else pools.get("bp_g2", [])) as Array
			return (
				items.artifact(arng, 2, 2)
				if bps.is_empty()
				else items.artifact_blueprint(str(bps[arng.randi_range(0, bps.size() - 1)]), 1)
			)
		"diagram_manual":
			var dms: Array = (pools.get("dm_g23", []) if is_great_seat else pools.get("dm_g2", [])) as Array
			if is_great_seat:
				var dm4: Array = pools.get("dm_g4", []) as Array
				if not dm4.is_empty() and arng.randf() < 0.20:
					return items.diagram_manual(str(dm4[arng.randi_range(0, dm4.size() - 1)]))
			return (
				items.artifact(arng, 2, 2)
				if dms.is_empty()
				else items.diagram_manual(str(dms[arng.randi_range(0, dms.size() - 1)]))
			)
		"talisman_pattern":
			var pb_tier_p: int = 3 if (is_great_seat and arng.randf() < 0.4) else 2
			return items.talisman_pattern("phu_bao_t%d" % pb_tier_p, pb_tier_p, true)
		"storage":
			return items.storage(arng.randi_range(3, 5) if is_great_seat else arng.randi_range(3, 4))
		"beast_egg":
			var fams: Array = pools.get("beast_fams", []) as Array
			return (
				items.storage(3)
				if fams.is_empty()
				else items.beast_egg(
					str(fams[arng.randi_range(0, fams.size() - 1)]), arng.randi_range(3, 4) if is_great_seat else 3
				)
			)
		"insect_brood":
			var sps: Array = pools.get("insect_sps", []) as Array
			return (
				items.storage(3)
				if sps.is_empty()
				else items.insect_brood(str(sps[arng.randi_range(0, sps.size() - 1)]), 1)
			)
		"treasure":
			var trs: Array = (pools.get("treasures_gs", []) if is_great_seat else pools.get("treasures_city", [])) as Array
			return (
				items.artifact(arng, 2, 2)
				if trs.is_empty()
				else items.treasure(str(trs[arng.randi_range(0, trs.size() - 1)]))
			)
	return _Pool.spawn_house_lot_item(gd, items, arng, is_great_seat, pools)


## Computes a Jump Bid target amount (`+15%` / `+30%`) strictly >= minimum valid next bid.
static func compute_jump_bid(
	gd: GameData, current_bid: int, reserve: int, leader_id: String, jump_pct: float = 0.15
) -> int:
	var base: int = reserve if leader_id == "" else maxi(1, current_bid)
	var min_next: int = reserve if leader_id == "" else current_bid + bid_step(gd, current_bid)
	var pct: float = maxf(0.0, jump_pct)
	return maxi(min_next, int(ceil(float(base) * (1.0 + pct) - 1e-9)))


## NPC consignment reserve `max(1, ceil(npc_reserve_mult * V_appraised - 1e-6))` (`0.90 * V`).
static func npc_reserve_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.npc_reserve_of(gd, v_appraised)


## Maximum allowed player reserve `max(listing_fee, floor(player_reserve_max_mult * V_appraised))` (`10 * V`).
static func player_reserve_max_of(gd: GameData, v_appraised: int) -> int:
	return _Pool.player_reserve_max_of(gd, v_appraised)


## Returns a Dictionary `{region_id: true}` for every region whose Great Seat currently has an `"announced"` auction.
static func s_spend_paused_regions(db: WorldDB) -> Dictionary:
	var res: Dictionary = _Pool.s_spend_paused_regions(db)
	_sync_cache_ids()
	return res


## Per-sect seasonal cash cost (`stipends + cash_costs`) used for surplus treasury calculations (Formula F7).
static func sect_cost(db: WorldDB, sect_id: String) -> float:
	return _Pool.sect_cost(db, sect_id)


## Initializes per-sect conserved Elder auction budgets `sect_auction_budget_rem[sid]` at fire time `T`.
static func init_sect_auction_budgets(gd: GameData, db: WorldDB, is_great_seat: bool) -> Dictionary:
	return _Pool.init_sect_auction_budgets(gd, db, is_great_seat)


## Un-gated projected Great-Seat Elder sect support (`sect_support_est`, Formula F7).
static func sect_support_est_of(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	sect_budgets_rem: Variant = null
) -> int:
	return _Pool.sect_support_est_of(gd, db, npc, is_great_seat, consignor_sect_id, sect_budgets_rem)


## Exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated Great-Seat Elder sect support (`sect_support` / `sect_support_2b`).
static func sect_support_gated(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	g_eval: float,
	fit_raw: float,
	v_npc: int,
	cash_max: int,
	sect_budgets_rem: Variant = null
) -> int:
	return _Pool.sect_support_gated(
		gd, db, npc, is_great_seat, consignor_sect_id, g_eval, fit_raw, v_npc, cash_max, sect_budgets_rem
	)


## Runs one deterministic mirror duel between immutable profiles [param prof_a] and [param prof_b].
static func run_mirror_duel(
	prof_a: RefCounted, prof_b: RefCounted, k: CombatConstants, fight_seed: int, swap_sides: bool
) -> Array:
	return _Bidding.run_mirror_duel(prof_a, prof_b, k, fight_seed, swap_sides)


## Aggregates `[win_code, a_hp_frac, b_hp_frac]` duel results into canonical Formula F7 `g_eval`.
static func aggregate_mirror_results(duel_results: Array) -> Dictionary:
	return _Bidding.aggregate_mirror_results(duel_results)


## Builds immutable clone `A` and clone `B` build files and compiled `FighterProfile`s on the calling thread.
static func compile_mirror_pair(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item_id: String,
	target_slot: String,
	displaced_id: String,
	sheet_fn: Callable = Callable(),
	baseline_cache: Variant = null
) -> Dictionary:
	return _Bidding.compile_mirror_pair(gd, db, npc, item_id, target_slot, displaced_id, sheet_fn, baseline_cache)


## Selects `T-2` Stage-2A combat-artifact finalists (`<= K_bidders = 8`) over living regional NPCs.
static func select_stage2a_finalists(
	gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	lot: Dictionary,
	item: Dictionary,
	builds: BuildGenerator = null,
	sect_budgets_rem: Variant = null,
	pre_pool: Variant = null,
	reserve_arr_override: Variant = null,
	item_tags_override: Variant = null,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null,
	budget_idx: Variant = null
) -> Array:
	return _Bidding.select_stage2a_finalists(
		gd,
		db,
		auc,
		lot,
		item,
		builds,
		sect_budgets_rem,
		pre_pool,
		reserve_arr_override,
		item_tags_override,
		npc_tags_cache,
		npc_combat_cache,
		budget_idx
	)


## Plans `T-2` `"m"` mirror wave tasks into [param batch] (`SeasonBatch`) for every `"announced"` auction at `fire_season == batch.season + 2`.
static func plan_batch_mirrors(
	gd: GameData,
	db: WorldDB,
	batch: Variant,
	sheet_fn: Callable = Callable(),
	persistent_baseline_cache: Variant = null,
	sig_fn: Callable = Callable()
) -> int:
	var res: int = _Bidding.plan_batch_mirrors(gd, db, batch, sheet_fn, persistent_baseline_cache, sig_fn)
	_sync_cache_ids()
	return res


## Applies finished `"m"` mirror wave results from [param batch] (`SeasonBatch`) into each auction's persisted `eval_cache`.
static func apply_batch_mirrors(db: WorldDB, batch: Variant) -> int:
	return _Bidding.apply_batch_mirrors(db, batch)


## Thread-safe `WorkerThreadPool` mirror pre-evaluation for late `T-2` / `T-1` player consignments.
static func precompute_late_lot_mirrors(
	gd: GameData, db: WorldDB, auc: Dictionary, lot: Dictionary, game_seed: int, builds: BuildGenerator = null
) -> int:
	return _Bidding.precompute_late_lot_mirrors(gd, db, auc, lot, game_seed, builds)


## Evaluates fire-time finalists (`<= K_bidders = 8`, `WTP_eff >= lot.reserve`) sequentially for Lot `i`.
static func select_lot_finalists(
	gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	lot: Dictionary,
	s_abs: int,
	sect_budgets_rem: Dictionary,
	builds: BuildGenerator = null,
	pre_pool: Variant = null,
	reserve_arr_override: Variant = null,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null,
	budget_idx: Variant = null
) -> Array:
	return _Bidding.select_lot_finalists(
		gd,
		db,
		auc,
		lot,
		s_abs,
		sect_budgets_rem,
		builds,
		pre_pool,
		reserve_arr_override,
		npc_tags_cache,
		npc_combat_cache,
		budget_idx
	)


## Seasonal world-tick auction maintenance (called inside `WorldTicker.tick()` S7 strictly AFTER `WorldMoney.season()`).
static func tick_world_season(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season: int,
	game_seed: int,
	player_id: String = "",
	builds: BuildGenerator = null,
	shared_econ_idx: Variant = null
) -> Array:
	var res: Array = _Clearing.tick_world_season(
		gd, db, money, year, season, game_seed, player_id, builds, shared_econ_idx
	)
	_sync_cache_ids()
	return res


## Auto-resolves every still-`"open"` auction with `fire_season <= s_abs` at the end of season `T`.
static func auto_resolve_open_auctions(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	s_abs: int,
	_game_seed: int = 0,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auto_resolve_open_auctions(gd, db, money, player, s_abs, _game_seed, builds)
	_sync_cache_ids()
	if player != null:
		for raw_ar in Array(res.get("results", [])):
			if raw_ar is Dictionary:
				_refund_sold_player_lot_trees(player, Array((raw_ar as Dictionary).get("settled_lots", [])))
	return res


## Sets or clears the persistent `"watched"` flag on auction [param auction_id] (Council P0-6, Codex GP15).
static func set_watched(db: WorldDB, auction_id: String, watched: bool = true) -> Dictionary:
	if db == null or auction_id == "":
		return {"ok": false, "reason": "invalid_args", "message": "Invalid auction."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction '%s' not found." % auction_id}
	var st: String = str(auc.get("status", ""))
	if st == "settled" or st == "cancelled":
		return {"ok": false, "reason": "auction_closed", "message": "Auction '%s' is already closed." % auction_id}
	auc["watched"] = watched
	db.put(TABLE, auc)
	var msg: String = (
		"Watching auction at %s." % str(auc.get("place_name", auc.get("place_id", "")))
		if watched
		else "Stopped watching auction at %s." % str(auc.get("place_name", auc.get("place_id", "")))
	)
	return {
		"ok": true,
		"reason": "",
		"auction_id": auction_id,
		"watched": watched,
		"place_id": str(auc.get("place_id", "")),
		"place_name": str(auc.get("place_name", auc.get("place_id", ""))),
		"fire_season": int(auc.get("fire_season", -1)),
		"message": msg,
		"lines": [msg],
	}


static func _refund_sold_player_lot_trees(player: Character, settled_lots: Array) -> void:
	if player == null:
		return
	for raw_st in settled_lots:
		if not (raw_st is Dictionary):
			continue
		var sd: Dictionary = raw_st as Dictionary
		if str(sd.get("status", "")) == "sold" and str(sd.get("winner_id", "")) != player.id:
			var iid: String = str(sd.get("item_id", ""))
			if iid != "":
				SideTree.refund_item_tree(player, iid)


## Drains any deferred fallen-sect auction refund queued on the player's DB record onto live `player.linh_thach`.
static func reconcile_player_refunds(db: WorldDB, player: Character) -> int:
	return _Clearing.reconcile_player_refunds(db, player)


## Consigns one unit (`qty == 1` atomic split) of [param item_id] to announced auction [param auction_id].
static func consign_item(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	auction_id: String,
	item_id: String,
	player_reserve: int,
	s_abs: int,
	game_seed: int,
	confirmed_flags: Dictionary = {},
	builds: BuildGenerator = null
) -> Dictionary:
	return _Clearing.consign_item(
		gd, db, c, place_id, auction_id, item_id, player_reserve, s_abs, game_seed, confirmed_flags, builds
	)


## Cancels a pending player consignment before the auction opens (`0` penalty).
static func cancel_consignment(db: WorldDB, c: Character, auction_id: String, item_id: String) -> Dictionary:
	return _Clearing.cancel_consignment(db, c, auction_id, item_id)


## Cancels an entire `"announced"` or `"open"` auction, restoring pending listing fees and consigned items.
static func cancel_auction(
	db: WorldDB, auction_id: String, player: Character = null, reason: String = "cancelled"
) -> Dictionary:
	var res: Dictionary = _Clearing.cancel_auction(db, auction_id, player, reason)
	_sync_cache_ids()
	return res


## Enters an `"open"` auction at the player's current settlement in `0` seasons.
static func auction_enter(
	gd: GameData, db: WorldDB, player: Character, auction_id: String, s_abs: int, builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_enter(gd, db, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	return res


## Submits a player bid during turn-stepped English bidding (0 seasons; market.md Formula F8).
static func auction_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	bid_amount: int,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_bid(gd, db, money, player, auction_id, bid_amount, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Submits a Jump Bid (`+15%` / `+30%`) during turn-stepped English bidding (0 seasons).
static func auction_jump_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	jump_pct: float,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_jump_bid(gd, db, money, player, auction_id, jump_pct, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Submits a Proxy Max Bid (auto-steps by minimum raise up to [param max_bid], pausing if surpassed).
static func auction_proxy_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	max_bid: int,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_proxy_bid(gd, db, money, player, auction_id, max_bid, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Player passes on the active lot (or steps a Consignor Spectator lot), resolving NPC bidding and advancing to Lot `i+1`.
static func auction_pass(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_pass(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	if player != null and bool(res.get("lot_settled", false)) and res.get("settlement") is Dictionary:
		_refund_sold_player_lot_trees(player, [res["settlement"]])
	return res


## Player leaves an open auction early (`Back to map`), clearing remaining lots immediately via NPC-only clearing.
static func auction_leave(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.auction_leave(gd, db, money, player, auction_id, s_abs, builds)
	_sync_cache_ids()
	if player != null:
		_refund_sold_player_lot_trees(player, Array(res.get("settled_lots", [])))
	return res


## Resolves all remaining pending lots of [param auc] sequentially via NPC-only clearing.
static func resolve_auction_npc_only(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auc: Dictionary,
	s_abs: int,
	player_present: bool = false,
	builds: BuildGenerator = null,
	pool_ctx: Variant = null
) -> Dictionary:
	var res: Dictionary = _Clearing.resolve_auction_npc_only(
		gd, db, money, player, auc, s_abs, player_present, builds, pool_ctx
	)
	_sync_cache_ids()
	if player != null:
		_refund_sold_player_lot_trees(player, Array(res.get("settled_lots", [])))
	return res


## Returns non-destroyed items in [param person_id]'s Place Claim Box at [param place_id].
static func claim_box_items(db: WorldDB, place_id: String, person_id: String) -> Array:
	return _Clearing.claim_box_items(db, place_id, person_id)


## Returns `{place_id: Array[item]}` across ALL `"claim:<place_id>:<person_id>"` buckets in [param db].
static func all_claim_boxes_for(db: WorldDB, person_id: String) -> Dictionary:
	return _Clearing.all_claim_boxes_for(db, person_id)


## Collects items from `"claim:<place_id>:<c.id>"` into the player's inventory (0 seasons; works under Embargo/Closed).
static func collect_claim_box(
	gd: GameData, db: WorldDB, c: Character, place_id: String, item_ids: Array = []
) -> Dictionary:
	return _Clearing.collect_claim_box(gd, db, c, place_id, item_ids)


## Pre-death auction & Claim Box cleanup (market.md Rule 10 Ch. 2C, AC-MK-13e).
static func on_person_death(db: WorldDB, person_id: String, player: Character = null) -> Dictionary:
	var res: Dictionary = _Clearing.on_person_death(db, person_id, player)
	_sync_cache_ids()
	return res


## Pre-detach auction, escrow & Claim Box cleanup (`ADR-0017` Decision 1.4, Story 1.1).
## Reconciles pending refunds, auto-leaves any entered `"open"` auction, cancels & refunds all remaining
## `"announced"`/`"open"` pending consigned lots onto live [param player], and sweeps all Claim Box items.
static func cleanup_for_detach(
	db: WorldDB,
	player: Character,
	gd: GameData = null,
	money: MoneyLedger = null,
	s_abs: int = 0,
	builds: BuildGenerator = null
) -> Dictionary:
	var res: Dictionary = _Clearing.cleanup_for_detach(db, player, gd, money, s_abs, builds)
	_sync_cache_ids()
	if player != null:
		_refund_sold_player_lot_trees(player, Array(res.get("settled_lots", [])))
	return res


## Returns all active (`"announced"` or `"open"`) consigned lot descriptors for [param person_id].
static func consigned_lots_of(db: WorldDB, person_id: String) -> Array:
	var res: Array = _Clearing.consigned_lots_of(db, person_id)
	_sync_cache_ids()
	return res


## Deterministic NPC-only clearing helper for a pre-built [param finalists] array and [param reserve] (Formula F8).
static func clear_npc_only_for_test(gd: GameData, finalists: Array, reserve: int) -> Dictionary:
	return _Clearing.clear_npc_only_for_test(gd, finalists, reserve)


## Settles one lot directly with exact per-lot `reserved_listing_fee` restore and 4-leg Formula H conservation.
static func settle_lot_direct(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auc: Dictionary,
	lot: Dictionary,
	winner_info: Dictionary,
	hammer: int,
	s_abs: int,
	sect_budgets_rem: Dictionary,
	player_present: bool = false
) -> Dictionary:
	var res: Dictionary = _Clearing.settle_lot_direct(
		gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present
	)
	if player != null:
		_refund_sold_player_lot_trees(player, [res])
	return res


static func _ensure_place_cache(db: WorldDB) -> void:
	_Pool.ensure_place_cache(db)
	_sync_cache_ids()


static func _ensure_active_auctions(db: WorldDB) -> void:
	_Pool.ensure_active_auctions(db)
	_sync_cache_ids()


static func _active_auctions(db: WorldDB) -> Array:
	var res: Array = _Pool.active_auctions(db)
	_sync_cache_ids()
	return res


static func _house_pool_for(gd: GameData, items: ItemFactory) -> Dictionary:
	return _Pool.house_pool_for(gd, items)


static func _spawn_house_lot_item(
	gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool, house_pools: Dictionary = {}
) -> Dictionary:
	return _Pool.spawn_house_lot_item(gd, items, arng, is_great_seat, house_pools)
