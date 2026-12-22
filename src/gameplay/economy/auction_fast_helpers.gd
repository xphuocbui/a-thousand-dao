extends RefCounted
## Pure-GDScript hot-path helpers for `S7b_auctions`, `S7_economy`, `S6_map_prod`, and `S3_sects`.
##
## Centralizes O(log n) cash-sorted bidder maintenance, Great-Seat branch-and-bound merging,
## per-GameData [ItemFactory] & rank-weight caches, per-tick [GreatProjects] signature caches,
## sparse `thien_xu_heat` decay tracking, zero-alloc herb-split buffers, and O(|fallen|) loyalist
## / lazy hegemony province-count helpers while keeping all monolith files strictly within ratchet.

static var _evictor_registered: bool = false

# Per-GameData caches (validated with is_instance_id_valid + is_same).
static var _if_gd_id: int = 0
static var _if_inst: ItemFactory = null
static var _rank_w_gd_id: int = 0
static var _rank_w_map: Dictionary = {}

# Per-WorldDB GreatProjects signature cache: db_id -> {db_ref, gd_ref, gd_id, sig, empty, reg_trade, reg_mil, hai_de_regs, drain}
static var _gp_cache_by_db: Dictionary = {}

# Per-WorldDB sparse thien_xu_heat tracker: db_id -> {db_ref, last_year, last_player_id, ids}
static var _bm_heat_by_db: Dictionary = {}

const _CACHE_PRUNE_THRESHOLD: int = 16

# Reusable scratch buffers for largest-remainder splits (single-threaded main-loop use).
static var _sp_rem_v := PackedInt64Array()
static var _sp_rem_k := PackedStringArray()


static func _ensure_evictor() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"AuctionFastHelpers", Callable(load(
			"res://src/gameplay/economy/auction_fast_helpers.gd"
		), "evict_db_cache"))


static func _prune_dead_db_entries(cache: Dictionary, check_gd: bool = false) -> void:
	if cache.size() < _CACHE_PRUNE_THRESHOLD:
		return
	var stale: Array = []
	for k in cache:
		var entry_v: Variant = cache[k]
		if not (entry_v is Dictionary):
			stale.append(k)
			continue
		var entry: Dictionary = entry_v as Dictionary
		var dwr: Variant = entry.get("db_ref", null)
		if not (dwr is WeakRef) or (dwr as WeakRef).get_ref() == null:
			stale.append(k)
			continue
		if check_gd:
			var gwr: Variant = entry.get("gd_ref", null)
			if not (gwr is WeakRef) or (gwr as WeakRef).get_ref() == null:
				stale.append(k)
	for k in stale:
		cache.erase(k)


## Evicts all per-WorldDB caches held by this helper module for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	_gp_cache_by_db.erase(db_id)
	_bm_heat_by_db.erase(db_id)


## Clears all global caches (for test isolation if needed).
static func clear_caches() -> void:
	_if_gd_id = 0
	_if_inst = null
	_rank_w_gd_id = 0
	_rank_w_map.clear()
	_gp_cache_by_db.clear()
	_bm_heat_by_db.clear()


# --- ItemFactory Cache (MarketAppraisal) ------------------------------------------


## Returns a cached [ItemFactory] instance for [param gd] (validated against freed-id reuse).
static func item_factory_for(gd: GameData) -> ItemFactory:
	var gid: int = gd.get_instance_id()
	if (
		_if_inst != null
		and _if_gd_id == gid
		and is_instance_id_valid(_if_gd_id)
		and is_same(instance_from_id(_if_gd_id), gd)
	):
		return _if_inst
	_if_inst = ItemFactory.new(gd)
	_if_gd_id = gid
	return _if_inst


# --- O(log n) Sorted Cash-Entry Maintenance (S7b_auctions) ------------------------


## Sorts budget entries in exact `(cash_max DESC, nid ASC)` order.
static func sort_cash_desc(entries: Array) -> void:
	if entries.size() <= 1:
		return
	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ca: int = int(a["cash_max"])
			var cb: int = int(b["cash_max"])
			if ca != cb:
				return ca > cb
			return str(a["nid"]) < str(b["nid"])
	)


static func _lower_bound_cash(entries: Array, cm: int, nid: String) -> int:
	var lo: int = 0
	var hi: int = entries.size()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		var em: Dictionary = entries[mid] as Dictionary
		var cm_m: int = int(em["cash_max"])
		if cm_m > cm or (cm_m == cm and str(em["nid"]) < nid):
			lo = mid + 1
		else:
			hi = mid
	return lo


static func _entry_strictly_before(a: Dictionary, cm_b: int, nid_b: String) -> bool:
	var ca: int = int(a["cash_max"])
	return ca > cm_b or (ca == cm_b and str(a["nid"]) < nid_b)


static func _entry_strictly_after(b: Dictionary, cm_a: int, nid_a: String) -> bool:
	var cb: int = int(b["cash_max"])
	return cm_a > cb or (cm_a == cb and nid_a < str(b["nid"]))


## Inserts [param ent] into [param entries] maintaining exact `(cash_max DESC, nid ASC)` order in O(log n) probes.
static func insert_cash_entry_sorted(entries: Array, ent: Dictionary) -> void:
	var idx: int = _lower_bound_cash(entries, int(ent["cash_max"]), str(ent["nid"]))
	entries.insert(idx, ent)


## Removes the entry matching `(old_cm, nid)` from [param entries] in O(log n) probes; returns true if removed.
static func remove_cash_entry_sorted(entries: Array, old_cm: int, nid: String) -> bool:
	var idx: int = _lower_bound_cash(entries, old_cm, nid)
	if idx < entries.size() and str((entries[idx] as Dictionary)["nid"]) == nid:
		entries.remove_at(idx)
		return true
	return false


## Updates [param ent]'s `cash_max` from [param old_cm] to [param new_cm] and repositions it in [param entries]
## in O(log n) probes while preserving exact `(cash_max DESC, nid ASC)` order.
static func reposition_cash_entry(entries: Array, ent: Dictionary, old_cm: int, new_cm: int) -> void:
	var nid: String = str(ent["nid"])
	var idx: int = _lower_bound_cash(entries, old_cm, nid)
	var n: int = entries.size()
	if idx < n and str((entries[idx] as Dictionary)["nid"]) == nid:
		var ok_left: bool = idx == 0 or _entry_strictly_before(entries[idx - 1] as Dictionary, new_cm, nid)
		var ok_right: bool = idx + 1 == n or _entry_strictly_after(entries[idx + 1] as Dictionary, new_cm, nid)
		ent["cash_max"] = new_cm
		if ok_left and ok_right:
			return
		entries.remove_at(idx)
		var ins: int = _lower_bound_cash(entries, new_cm, nid)
		entries.insert(ins, ent)
		return
	ent["cash_max"] = new_cm
	sort_cash_desc(entries)


## Keeps cached Great-Seat visitor index (`bidx["_gs_vis_idx"]`) synchronized in O(log n) when an NPC's purse changes.
static func update_gs_vis_idx(bidx: Dictionary, npc_id: String, reserve_arr: Array) -> void:
	if not bidx.has("_gs_vis_idx"):
		return
	var vidx: Dictionary = bidx["_gs_vis_idx"] as Dictionary
	var by_id: Dictionary = vidx["entry_by_id"] as Dictionary
	if not by_id.has(npc_id):
		return
	var ent: Dictionary = by_id[npc_id] as Dictionary
	var npc: Dictionary = ent["npc"] as Dictionary
	var r_idx: int = int(npc.get("realm_index", 0))
	var new_cm: int = maxi(
		0, int(floor(float(npc.get("linh_thach", 0.0)) - float(reserve_arr[clampi(r_idx, 0, reserve_arr.size() - 1)])))
	)
	var old_cm: int = int(ent["cash_max"])
	if new_cm == old_cm:
		return
	vidx.erase("_r3_c")
	vidx.erase("_r3_e")
	vidx.erase("_r4_c")
	vidx.erase("_r4_e")
	vidx.erase("_r4_strict_c")
	vidx.erase("_r4_strict_e")
	var vis_cash: Array = vidx["cash_entries"] as Array
	var is_elder: bool = bool(ent["is_elder"])
	if not is_elder:
		reposition_cash_entry(vis_cash, ent, old_cm, new_cm)
		return
	var vis_elders: Array = vidx["elders"] as Array
	var rm_c: bool = remove_cash_entry_sorted(vis_cash, old_cm, npc_id)
	var rm_e: bool = remove_cash_entry_sorted(vis_elders, old_cm, npc_id)
	ent["cash_max"] = new_cm
	if rm_c:
		insert_cash_entry_sorted(vis_cash, ent)
	else:
		sort_cash_desc(vis_cash)
	if rm_e:
		insert_cash_entry_sorted(vis_elders, ent)
	else:
		sort_cash_desc(vis_elders)


## Builds (once per auction) and caches `bidx["_gs_vis_idx"]` sorted by `(cash_max DESC, nid ASC)`.
static func ensure_gs_vis_idx(bidx: Dictionary, visitors: Array, reserve_arr: Array) -> Dictionary:
	if bidx.has("_gs_vis_idx"):
		return bidx["_gs_vis_idx"] as Dictionary
	var r_max: int = maxi(0, reserve_arr.size() - 1)
	var res_f := PackedFloat64Array()
	res_f.resize(reserve_arr.size())
	for ri in reserve_arr.size():
		res_f[ri] = float(reserve_arr[ri])
	var cash_entries: Array = []
	var elders: Array = []
	var entry_by_id: Dictionary = {}
	for raw_npc in visitors:
		var npc: Dictionary = raw_npc as Dictionary
		var nid: String = str(npc.id)
		if nid == "" or entry_by_id.has(nid):
			continue
		var r_idx: int = int(npc.get("realm_index", 0))
		var cm: int = maxi(0, int(floor(float(npc.get("linh_thach", 0.0)) - res_f[clampi(r_idx, 0, r_max)])))
		var rk: Variant = npc.get("sect_rank", "")
		var is_elder: bool = rk == "truong_lao" or rk == "tong_chu"
		var ent := {
			"npc": npc,
			"nid": nid,
			"cash_max": cm,
			"realm": r_idx,
			"is_elder": is_elder,
			"sect_id": str(npc.get("sect_id", "")) if is_elder else "",
		}
		entry_by_id[nid] = ent
		cash_entries.append(ent)
		if is_elder:
			elders.append(ent)
	sort_cash_desc(cash_entries)
	sort_cash_desc(elders)
	var vidx := {
		"cash_entries": cash_entries,
		"elders": elders,
		"entry_by_id": entry_by_id,
	}
	bidx["_gs_vis_idx"] = vidx
	return vidx


## Returns `[cash_entries, elders]` pre-filtered by `(realm_bucket, is_elder)` for Great-Seat artifact
## lots (`art_tier >= 3` skips lower-realm wealthy NPCs; `art_tier >= 4` allows `realm >= 4` or `realm == 3` elders).
static func gs_vis_slice_for_tier(vidx: Dictionary, art_tier: int, include_t4_gifts: bool) -> Array:
	if art_tier <= 2:
		return [vidx["cash_entries"] as Array, vidx["elders"] as Array]
	if art_tier == 3 or not include_t4_gifts:
		var k_c: String = "_r3_c" if art_tier == 3 else "_r4_strict_c"
		var k_e: String = "_r3_e" if art_tier == 3 else "_r4_strict_e"
		if not vidx.has(k_c):
			var c_out: Array = []
			var e_out: Array = []
			for e_v in vidx["cash_entries"] as Array:
				if int((e_v as Dictionary)["realm"]) >= art_tier:
					c_out.append(e_v)
			for e_v in vidx["elders"] as Array:
				if int((e_v as Dictionary)["realm"]) >= art_tier:
					e_out.append(e_v)
			vidx[k_c] = c_out
			vidx[k_e] = e_out
		return [vidx[k_c] as Array, vidx[k_e] as Array]
	if not vidx.has("_r4_c"):
		var c4: Array = []
		var e4: Array = []
		for e_v in vidx["cash_entries"] as Array:
			var ed: Dictionary = e_v as Dictionary
			var r4: int = int(ed["realm"])
			if r4 >= art_tier or (r4 >= art_tier - 1 and bool(ed["is_elder"])):
				c4.append(e_v)
		for e_v in vidx["elders"] as Array:
			if int((e_v as Dictionary)["realm"]) >= art_tier - 1:
				e4.append(e_v)
		vidx["_r4_c"] = c4
		vidx["_r4_e"] = e4
	return [vidx["_r4_c"] as Array, vidx["_r4_e"] as Array]


## Returns the maximum remaining sect support budget across [param sect_budgets_rem] excluding [param consignor_sect_id].
static func max_sect_cap(sect_budgets_rem: Variant, consignor_sect_id: String) -> int:
	if not (sect_budgets_rem is Dictionary):
		return 0
	var cap: int = 0
	for sid_k in sect_budgets_rem as Dictionary:
		if str(sid_k) != consignor_sect_id:
			var sv: int = int((sect_budgets_rem as Dictionary)[sid_k])
			if sv > cap:
				cap = sv
	return cap


static func _sort_rows_by_nid_asc(rows: Array) -> void:
	var n: int = rows.size()
	if n <= 1:
		return
	var ids := PackedStringArray()
	ids.resize(n)
	var by_id: Dictionary = {}
	for i in n:
		var r: Array = rows[i] as Array
		var nid: String = str(r[1])
		ids[i] = nid
		by_id[nid] = r
	ids.sort()
	for i in n:
		rows[i] = by_id[ids[i]]


static func _merge_two_upper_desc(a: Array, b: Array) -> Array:
	var na: int = a.size()
	var nb: int = b.size()
	if na == 0:
		return b
	if nb == 0:
		return a
	var out: Array = []
	out.resize(na + nb)
	var ia: int = 0
	var ib: int = 0
	var k: int = 0
	while ia < na and ib < nb:
		var ra: Array = a[ia] as Array
		var rb: Array = b[ib] as Array
		var ua: int = int(ra[2]) + int(ra[3])
		var ub: int = int(rb[2]) + int(rb[3])
		if ua > ub or (ua == ub and str(ra[1]) < str(rb[1])):
			out[k] = ra
			ia += 1
		else:
			out[k] = rb
			ib += 1
		k += 1
	while ia < na:
		out[k] = a[ia]
		ia += 1
		k += 1
	while ib < nb:
		out[k] = b[ib]
		ib += 1
		k += 1
	return out


## Builds affordable non-artifact candidates from `bidx` (plus optional Great-Seat `vis_idx`)
## already ordered by exact `(upper_wtp DESC, nid ASC)` when `size > k_max` and `sort_for_bnb` is true,
## enabling prefix-only `nid ASC` tie-break for both regular and Great-Seat auctions without full O(n log n) sort.
static func build_affordable_bidx_sorted(
	bidx: Dictionary,
	vis_idx: Variant,
	reserve: int,
	lot_max_v_npc: int,
	k_max: int,
	is_gs: bool,
	is_prov_clamped: bool,
	consignor_id: String,
	consignor_sect_id: String,
	sect_budgets_rem: Dictionary,
	sort_for_bnb: bool
) -> Array:
	if not is_gs:
		var out_reg: Array = []
		var n_cap: int = 0
		for e_v in bidx["cash_entries"] as Array:
			var e: Dictionary = e_v as Dictionary
			var cm: int = int(e["cash_max"])
			if cm < reserve:
				break
			var nid: String = str(e["nid"])
			if consignor_id != "" and nid == consignor_id:
				continue
			out_reg.append([e["npc"], nid, cm, 0, int(e["realm"])])
			if cm >= lot_max_v_npc:
				n_cap += 1
		if sort_for_bnb and out_reg.size() > k_max and n_cap > 1:
			var cap_ids := PackedStringArray()
			cap_ids.resize(n_cap)
			var cap_map: Dictionary = {}
			for ci in n_cap:
				var crow: Array = out_reg[ci] as Array
				var cnid: String = str(crow[1])
				cap_ids[ci] = cnid
				cap_map[cnid] = crow
			cap_ids.sort()
			for ci in n_cap:
				out_reg[ci] = cap_map[cap_ids[ci]]
		return out_reg

	var at_cap: Array = []
	var loc_plain: Array = []
	var vis_plain: Array = []
	var elder_below: Array = []
	var seen_aff: Dictionary = {}
	var sect_cap: int = max_sect_cap(sect_budgets_rem, consignor_sect_id)

	for e_v in bidx["cash_entries"] as Array:
		var e: Dictionary = e_v as Dictionary
		var cm: int = int(e["cash_max"])
		if cm < reserve:
			break
		var nid: String = str(e["nid"])
		if consignor_id != "" and nid == consignor_id:
			continue
		var s_est: int = 0
		if bool(e["is_elder"]):
			var sid_e: String = str(e["sect_id"])
			if sid_e != "" and sid_e != consignor_sect_id:
				s_est = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
		seen_aff[nid] = true
		var row := [e["npc"], nid, cm, s_est, int(e["realm"])]
		if cm + s_est >= lot_max_v_npc:
			at_cap.append(row)
		elif s_est > 0:
			elder_below.append(row)
		else:
			loc_plain.append(row)

	if sect_cap > 0:
		for e_v in bidx["elders"] as Array:
			var e: Dictionary = e_v as Dictionary
			var cm: int = int(e["cash_max"])
			if cm >= reserve:
				continue
			var nid: String = str(e["nid"])
			var sid_e: String = str(e["sect_id"])
			if (
				(consignor_id != "" and nid == consignor_id)
				or sid_e == ""
				or sid_e == consignor_sect_id
			):
				continue
			var s_est: int = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
			if cm + s_est >= reserve:
				seen_aff[nid] = true
				var row := [e["npc"], nid, cm, s_est, int(e["realm"])]
				if cm + s_est >= lot_max_v_npc:
					at_cap.append(row)
				else:
					elder_below.append(row)

	if not is_prov_clamped and vis_idx is Dictionary:
		var vd: Dictionary = vis_idx as Dictionary
		for e_v in vd["cash_entries"] as Array:
			var e: Dictionary = e_v as Dictionary
			var cm: int = int(e["cash_max"])
			if cm < reserve:
				break
			var nid: String = str(e["nid"])
			if (consignor_id != "" and nid == consignor_id) or seen_aff.has(nid):
				continue
			var s_est: int = 0
			if bool(e["is_elder"]):
				var sid_e: String = str(e["sect_id"])
				if sid_e != "" and sid_e != consignor_sect_id:
					s_est = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
			seen_aff[nid] = true
			var row := [e["npc"], nid, cm, s_est, int(e["realm"])]
			if cm + s_est >= lot_max_v_npc:
				at_cap.append(row)
			elif s_est > 0:
				elder_below.append(row)
			else:
				vis_plain.append(row)
		if sect_cap > 0:
			for e_v in vd["elders"] as Array:
				var e: Dictionary = e_v as Dictionary
				var cm: int = int(e["cash_max"])
				if cm + sect_cap < reserve:
					break
				if cm >= reserve:
					continue
				var nid: String = str(e["nid"])
				var sid_e: String = str(e["sect_id"])
				if (
					(consignor_id != "" and nid == consignor_id)
					or seen_aff.has(nid)
					or sid_e == ""
					or sid_e == consignor_sect_id
				):
					continue
				var s_est: int = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
				if cm + s_est >= reserve:
					seen_aff[nid] = true
					var row := [e["npc"], nid, cm, s_est, int(e["realm"])]
					if cm + s_est >= lot_max_v_npc:
						at_cap.append(row)
					else:
						elder_below.append(row)

	var total_n: int = at_cap.size() + loc_plain.size() + vis_plain.size() + elder_below.size()
	if not sort_for_bnb or total_n <= k_max:
		var flat: Array = at_cap
		if not loc_plain.is_empty():
			flat.append_array(loc_plain)
		if not vis_plain.is_empty():
			flat.append_array(vis_plain)
		if not elder_below.is_empty():
			flat.append_array(elder_below)
		return flat

	_sort_rows_by_nid_asc(at_cap)
	if elder_below.size() > 1:
		elder_below.sort_custom(
			func(a: Array, b: Array) -> bool:
				var ua: int = int(a[2]) + int(a[3])
				var ub: int = int(b[2]) + int(b[3])
				if ua != ub:
					return ua > ub
				return str(a[1]) < str(b[1])
		)
	var below_merged: Array = _merge_two_upper_desc(
		_merge_two_upper_desc(loc_plain, vis_plain), elder_below
	)
	if at_cap.is_empty():
		return below_merged
	if below_merged.is_empty():
		return at_cap
	at_cap.append_array(below_merged)
	return at_cap


## Updates sorted ascending top-K WTP tracker [param top_wtps] and returns the updated `kth_wtp` (`-1` if `< k_max`).
static func track_top_k_wtp(top_wtps: Array[int], wtp_eff: int, k_max: int, cur_kth: int) -> int:
	if top_wtps.size() < k_max or wtp_eff > cur_kth:
		top_wtps.append(wtp_eff)
		top_wtps.sort()
		if top_wtps.size() > k_max:
			top_wtps.remove_at(0)
		if top_wtps.size() == k_max:
			return top_wtps[0]
	return cur_kth


## Cash-sorted branch-and-bound Great-Seat visitor sweep for `kind == "artifact"` in `select_lot_finalists`.
## Breaks early once `cash_max < max(reserve, kth_wtp)` (pass 1) and `cash_max + sect_cap < max(reserve, kth_wtp)`
## (pass 2 over elders), preserving the 100% mathematically equivalent top-K finalist set including ties.
static func iterate_gs_art_visitors(
	vidx: Dictionary,
	reserve: int,
	k_max: int,
	consignor_id: String,
	consignor_sect_id: String,
	sect_budgets_rem: Dictionary,
	seen_art_fins: Dictionary,
	entries: Array,
	eval_fn: Callable
) -> void:
	var top_wtps: Array[int] = []
	for e_v in entries:
		top_wtps.append(int((e_v as Dictionary).wtp_eff))
	if top_wtps.size() > 1:
		top_wtps.sort()
	if top_wtps.size() > k_max:
		top_wtps = top_wtps.slice(top_wtps.size() - k_max)
	var kth_wtp: int = top_wtps[0] if top_wtps.size() == k_max else -1

	for e_v in vidx["cash_entries"] as Array:
		var e: Dictionary = e_v as Dictionary
		var eff_floor: int = maxi(reserve, kth_wtp)
		var cm: int = int(e["cash_max"])
		if cm < eff_floor:
			break
		var nid: String = str(e["nid"])
		if (consignor_id != "" and nid == consignor_id) or seen_art_fins.has(nid):
			continue
		seen_art_fins[nid] = true
		var s_est: int = 0
		if bool(e["is_elder"]):
			var sid_e: String = str(e["sect_id"])
			if sid_e != "" and sid_e != consignor_sect_id:
				s_est = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
		var wtp_eff: int = int(eval_fn.call(e["npc"], nid, cm, s_est, int(e["realm"]), kth_wtp))
		if wtp_eff >= eff_floor:
			kth_wtp = track_top_k_wtp(top_wtps, wtp_eff, k_max, kth_wtp)

	var sect_cap: int = max_sect_cap(sect_budgets_rem, consignor_sect_id)
	if sect_cap <= 0:
		return
	for e_v in vidx["elders"] as Array:
		var e: Dictionary = e_v as Dictionary
		var eff_floor: int = maxi(reserve, kth_wtp)
		var cm: int = int(e["cash_max"])
		if cm + sect_cap < eff_floor:
			break
		var nid: String = str(e["nid"])
		var sid_e: String = str(e["sect_id"])
		if (
			(consignor_id != "" and nid == consignor_id)
			or seen_art_fins.has(nid)
			or sid_e == ""
			or sid_e == consignor_sect_id
		):
			continue
		var s_est: int = maxi(0, int(sect_budgets_rem.get(sid_e, 0)))
		if cm + s_est < eff_floor:
			continue
		seen_art_fins[nid] = true
		var wtp_eff: int = int(eval_fn.call(e["npc"], nid, cm, s_est, int(e["realm"]), kth_wtp))
		if wtp_eff >= eff_floor:
			kth_wtp = track_top_k_wtp(top_wtps, wtp_eff, k_max, kth_wtp)


## Cash-sorted Great-Seat visitor collection for `select_stage2a_finalists` with O(affordable) early break.
static func collect_gs_stage2a_visitors(
	vidx: Dictionary,
	afford_floor: int,
	item_tier: int,
	consignor_id: String,
	consignor_sect_id: String,
	eff_sect_budgets: Variant,
	seen_art_ids: Dictionary,
	push_art: Callable
) -> void:
	var sb_dict: Dictionary = eff_sect_budgets as Dictionary if eff_sect_budgets is Dictionary else {}
	var sl: Array = gs_vis_slice_for_tier(vidx, item_tier, false)
	for e_v in sl[0] as Array:
		var e: Dictionary = e_v as Dictionary
		var cm: int = int(e["cash_max"])
		if cm < afford_floor:
			break
		if item_tier > int(e["realm"]):
			continue
		var nid: String = str(e["nid"])
		if (consignor_id != "" and nid == consignor_id) or seen_art_ids.has(nid):
			continue
		var s_est: int = 0
		if bool(e["is_elder"]):
			var sid_e: String = str(e["sect_id"])
			if sid_e != "" and sid_e != consignor_sect_id:
				s_est = maxi(0, int(sb_dict.get(sid_e, 0)))
		seen_art_ids[nid] = true
		push_art.call(e["npc"], nid, cm, s_est)
	var sect_cap: int = max_sect_cap(sb_dict, consignor_sect_id)
	if sect_cap <= 0:
		return
	for e_v in sl[1] as Array:
		var e: Dictionary = e_v as Dictionary
		var cm: int = int(e["cash_max"])
		if cm + sect_cap < afford_floor:
			break
		if cm >= afford_floor or item_tier > int(e["realm"]):
			continue
		var nid: String = str(e["nid"])
		var sid_e: String = str(e["sect_id"])
		if (
			(consignor_id != "" and nid == consignor_id)
			or seen_art_ids.has(nid)
			or sid_e == ""
			or sid_e == consignor_sect_id
		):
			continue
		var s_est: int = maxi(0, int(sb_dict.get(sid_e, 0)))
		if cm + s_est >= afford_floor:
			seen_art_ids[nid] = true
			push_art.call(e["npc"], nid, cm, s_est)


# --- GreatProjects Per-Tick Signature Cache & Sparse Black-Market Heat (S7) -------


static func _gp_record_region_id(db: WorldDB, rec: Dictionary) -> String:
	var pid: String = str(rec.get("place_id", ""))
	if pid != "":
		var r_p: String = str(db.peek_record("places", pid).get("region_id", ""))
		if r_p != "":
			return r_p
	var vid: String = str(rec.get("province_id", ""))
	return str(db.peek_record(Provinces.TABLE, vid).get("region_id", "")) if vid != "" else ""


## Returns a per-WorldDB GreatProjects economy cache keyed on `(db_id, gd_id, GreatProjects.state_signature(db))`.
static func gp_cache_from_opt(gd: GameData, db: WorldDB, opt: Variant) -> Dictionary:
	if opt is Dictionary:
		var od: Dictionary = opt as Dictionary
		if od.has("gp_cache"):
			return od["gp_cache"] as Dictionary
		if od.has("reg_trade") and od.has("reg_mil"):
			return od
	return gp_econ_cache(gd, db)


## Returns a per-WorldDB GreatProjects economy cache keyed on `(db_id, gd_id, GreatProjects.state_signature(db))`.
static func gp_econ_cache(gd: GameData, db: WorldDB) -> Dictionary:
	if gd == null or db == null or db.count(GreatProjects.TABLE) == 0:
		if db != null and not _gp_cache_by_db.is_empty():
			_gp_cache_by_db.erase(db.get_instance_id())
		return {"empty": true, "reg_trade": {}, "reg_mil": {}, "hai_de_regs": {}, "drain": null}
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var gid: int = gd.get_instance_id()
	var sig: int = GreatProjects.state_signature(db)
	var hit_v: Variant = _gp_cache_by_db.get(db_id)
	if hit_v is Dictionary:
		var hit: Dictionary = hit_v as Dictionary
		var dwr: Variant = hit.get("db_ref", null)
		var gwr: Variant = hit.get("gd_ref", null)
		if (
			dwr is WeakRef
			and gwr is WeakRef
			and is_same((dwr as WeakRef).get_ref(), db)
			and is_same((gwr as WeakRef).get_ref(), gd)
			and int(hit["gd_id"]) == gid
			and int(hit["sig"]) == sig
		):
			return hit
	var trade_rids: Dictionary = {}
	var mil_rids: Dictionary = {}
	var hai_de_regs: Dictionary = {}
	for rec_v in db.all(GreatProjects.TABLE):
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var kind_s: String = str(rec.get("kind", ""))
		if kind_s == "thuong_hoi_quan":
			var rid_t: String = _gp_record_region_id(db, rec)
			if rid_t != "":
				trade_rids[rid_t] = true
		elif kind_s == "ho_thanh_dai_tran":
			var rid_m: String = _gp_record_region_id(db, rec)
			if rid_m != "":
				mil_rids[rid_m] = true
		elif kind_s == "hai_de":
			var rid_h: String = _gp_record_region_id(db, rec)
			if rid_h != "":
				hai_de_regs[rid_h] = true
	var reg_trade: Dictionary = {}
	for rid_t in trade_rids:
		var tv: float = GreatProjects.region_trade_equiv(gd, db, str(rid_t))
		if tv > 0.0:
			reg_trade[str(rid_t)] = tv
	var reg_mil: Dictionary = {}
	for rid_m in mil_rids:
		var mv: float = GreatProjects.region_military_safe_equiv(gd, db, str(rid_m))
		if mv > 0.0:
			reg_mil[str(rid_m)] = mv
	_prune_dead_db_entries(_gp_cache_by_db, true)
	var entry := {
		"db_ref": weakref(db),
		"gd_ref": weakref(gd),
		"gd_id": gid,
		"sig": sig,
		"empty": false,
		"reg_trade": reg_trade,
		"reg_mil": reg_mil,
		"hai_de_regs": hai_de_regs,
		"drain": null,
	}
	_gp_cache_by_db[db_id] = entry
	return entry


## Cached equivalent of `GreatProjects.market_trade_equiv(gd, db, market_rec)`.
static func gp_market_trade_equiv(gp_cache: Dictionary, market_rec: Dictionary) -> float:
	if bool(gp_cache.get("empty", true)):
		return 0.0
	var reg_trade: Dictionary = gp_cache["reg_trade"] as Dictionary
	if reg_trade.is_empty():
		return 0.0
	var regs_v: Variant = market_rec.get("regions", null)
	if not (regs_v is Dictionary):
		return 0.0
	var best: float = 0.0
	for rid in regs_v as Dictionary:
		var tv: float = float(reg_trade.get(str(rid), 0.0))
		if tv > best:
			best = tv
	return best


## Cached equivalent of `GreatProjects.water_link_tau_mult(gd, db, la_id, lb_id)`.
static func gp_water_link_tau_mult(
	gd: GameData,
	db: WorldDB,
	gp_cache: Dictionary,
	ma: Dictionary,
	mb: Dictionary,
	la_id: String,
	lb_id: String,
	link_cache: Dictionary
) -> float:
	if bool(gp_cache.get("empty", true)):
		return 1.0
	var hdr: Dictionary = gp_cache["hai_de_regs"] as Dictionary
	if hdr.is_empty():
		return 1.0
	var touches: bool = false
	var ma_r: Variant = ma.get("regions", null)
	if ma_r is Dictionary:
		for rid in ma_r as Dictionary:
			if hdr.has(str(rid)):
				touches = true
				break
	if not touches:
		var mb_r: Variant = mb.get("regions", null)
		if mb_r is Dictionary:
			for rid in mb_r as Dictionary:
				if hdr.has(str(rid)):
					touches = true
					break
	if not touches:
		return 1.0
	var lk: String = "%s|%s" % [la_id, lb_id]
	if link_cache.has(lk):
		return float(link_cache[lk])
	var mult: float = GreatProjects.water_link_tau_mult(gd, db, la_id, lb_id)
	link_cache[lk] = mult
	return mult


## Cached equivalent of `GreatProjects.reserve_drain_by_province(gd, db)` keyed on `GreatProjects.state_signature`.
static func gp_reserve_drain_by_province(gd: GameData, db: WorldDB) -> Dictionary:
	var cache: Dictionary = gp_econ_cache(gd, db)
	if bool(cache.get("empty", true)):
		return {}
	if cache.get("drain", null) is Dictionary:
		return cache["drain"] as Dictionary
	var drain: Dictionary = GreatProjects.reserve_drain_by_province(gd, db)
	cache["drain"] = drain
	return drain


## Records [param pid] in the sparse `thien_xu_heat` tracker for [param db] so same-year
## non-player heat mutations are decayed immediately without waiting for year rollover.
static func note_thien_xu_heat(db: WorldDB, pid: String) -> void:
	if db == null or pid == "":
		return
	var st_v: Variant = _bm_heat_by_db.get(db.get_instance_id())
	if not (st_v is Dictionary):
		return
	var st: Dictionary = st_v as Dictionary
	var wr: Variant = st.get("db_ref", null)
	if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
		(st["ids"] as Dictionary)[pid] = true


## Sparse `thien_xu_heat` decay replacing the O(5,000) `db.living_raw()` scan every season.
## Rescans `db.living_raw()` on initial entry, `WeakRef` mismatch, or year rollover (`w_year != prev_year`)
## so non-player and detached-player `thien_xu_heat` is never missed, while same-year seasons stay O(|heated|).
static func decay_black_market_heat_sparse(gd: GameData, db: WorldDB) -> void:
	if db == null:
		return
	var w_meta: Dictionary = db.peek_record("world", "w_meta")
	var w_year: int = int(w_meta.get("year", -1))
	if w_year <= 0:
		return
	_ensure_evictor()
	var db_id: int = db.get_instance_id()
	var pl_id: String = db.player_id()
	var st: Dictionary = {}
	var has_valid_st: bool = false
	var st_v: Variant = _bm_heat_by_db.get(db_id)
	if st_v is Dictionary:
		var cand: Dictionary = st_v as Dictionary
		var wr: Variant = cand.get("db_ref", null)
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
			st = cand
			has_valid_st = true
	if not has_valid_st or int(st["last_year"]) != w_year:
		_prune_dead_db_entries(_bm_heat_by_db)
		var ids: Dictionary = {}
		for raw_p in db.living_raw():
			if raw_p is Dictionary and int((raw_p as Dictionary).get("thien_xu_heat", 0)) > 0:
				var p_rec: Dictionary = raw_p as Dictionary
				var rem: int = Market.decay_thien_xu_heat_record(gd, p_rec, w_year)
				if rem > 0:
					var pid_s: String = str(p_rec.get("id", ""))
					if pid_s != "":
						ids[pid_s] = true
		_bm_heat_by_db[db_id] = {
			"db_ref": weakref(db),
			"last_year": w_year,
			"last_player_id": pl_id,
			"ids": ids,
		}
		return
	var ids: Dictionary = st["ids"] as Dictionary
	var prev_pl_id: String = str(st.get("last_player_id", ""))
	if prev_pl_id != pl_id:
		if prev_pl_id != "" and not ids.has(prev_pl_id):
			var prev_rec: Dictionary = db.peek_record("people", prev_pl_id)
			if not prev_rec.is_empty() and bool(prev_rec.get("alive", false)) and int(prev_rec.get("thien_xu_heat", 0)) > 0:
				ids[prev_pl_id] = true
		st["last_player_id"] = pl_id
	if pl_id != "" and not ids.has(pl_id):
		var pl_rec: Dictionary = db.peek_record("people", pl_id)
		if not pl_rec.is_empty() and int(pl_rec.get("thien_xu_heat", 0)) > 0:
			ids[pl_id] = true
	if ids.is_empty():
		return
	var to_drop: Array[String] = []
	for pid_k in ids:
		var pid_s: String = str(pid_k)
		var p_rec: Dictionary = db.peek_record("people", pid_s)
		if p_rec.is_empty() or not bool(p_rec.get("alive", false)) or int(p_rec.get("thien_xu_heat", 0)) <= 0:
			to_drop.append(pid_s)
			continue
		if (
			not p_rec.has("thien_xu_heat_last_decay_year")
			or int(p_rec.get("thien_xu_heat_last_decay_year", w_year)) < w_year
		):
			if Market.decay_thien_xu_heat_record(gd, p_rec, w_year) <= 0:
				to_drop.append(pid_s)
	for drop_id in to_drop:
		ids.erase(drop_id)


# --- Zero-Alloc Herb-Split Helpers (S6_map_prod) ----------------------------------


## Largest-remainder split writing directly into [param dst] (reusing static scratch arrays).
static func split_packed_into(
	keys: PackedStringArray, weights: PackedInt64Array, total: int, value: int, dst: Dictionary
) -> Dictionary:
	if total <= 0 or value <= 0:
		dst.clear()
		return dst
	var n: int = keys.size()
	if n == 1:
		dst[keys[0]] = value
		return dst
	if _sp_rem_v.size() < n:
		_sp_rem_v.resize(n)
		_sp_rem_k.resize(n)
	var given: int = 0
	for i in n:
		var k: String = keys[i]
		var prod: int = value * weights[i]
		var part: int = prod / total
		dst[k] = part
		given += part
		_sp_rem_v[i] = prod % total
		_sp_rem_k[i] = k
	var left: int = value - given
	if left <= 0:
		return dst
	for i in left:
		var best: int = i
		var best_v: int = _sp_rem_v[i]
		var best_k: String = _sp_rem_k[i]
		for j in range(i + 1, n):
			var rv: int = _sp_rem_v[j]
			if rv > best_v or (rv == best_v and _sp_rem_k[j] < best_k):
				best = j
				best_v = rv
				best_k = _sp_rem_k[j]
		if best != i:
			_sp_rem_v[best] = _sp_rem_v[i]
			_sp_rem_k[best] = _sp_rem_k[i]
			_sp_rem_v[i] = best_v
			_sp_rem_k[i] = best_k
		dst[best_k] = int(dst[best_k]) + 1
	return dst


## Pre-bakes per-place packed herb split tables on [param geo_bundle] once per world geo build.
static func build_native_herb_splits(
	geo_bundle: Dictionary, rw_map: Dictionary, rare_kinds: Array
) -> void:
	var loc_dicts: Array = geo_bundle.mp_loc_dicts
	var n_loc: int = loc_dicts.size()
	var loc_splits: Array = []
	loc_splits.resize(n_loc)
	for i in n_loc:
		var grounds: Array = (loc_dicts[i] as Dictionary).get("herbs", []) as Array
		var keys := PackedStringArray()
		var weights := PackedInt64Array()
		var total: int = 0
		for g in grounds:
			var hid: String = str((g as Dictionary).herb)
			var rw_e: Variant = rw_map.get(hid)
			var w: int = int(round(float((g as Dictionary).fit) * (float((rw_e as Array)[0]) if rw_e != null else 1.0) * 1000000.0))
			keys.append(hid)
			weights.append(w)
			total += w
		loc_splits[i] = [keys, weights, total]
	geo_bundle["mp_loc_splits"] = loc_splits

	var hs_places: Array = geo_bundle.hs_places
	var n_hs: int = hs_places.size()
	var hs_splits: Array = []
	hs_splits.resize(n_hs)
	for i in n_hs:
		var p: Dictionary = hs_places[i] as Dictionary
		var rw_idx: int = 1 if (str(p.get("kind", "")) in rare_kinds) else 0
		var grounds: Array = p.get("herb_grounds", []) as Array
		var keys := PackedStringArray()
		var weights := PackedInt64Array()
		var total: int = 0
		for g in grounds:
			var hid: String = str((g as Dictionary).herb)
			var rw_e: Variant = rw_map.get(hid)
			var w: int = int(round(float((g as Dictionary).fit) * (float((rw_e as Array)[rw_idx]) if rw_e != null else 1.0) * 1000000.0))
			keys.append(hid)
			weights.append(w)
			total += w
		hs_splits[i] = [keys, weights, total]
	geo_bundle["mp_hs_splits"] = hs_splits


## Writes pre-baked herb split for [param value] onto `holder_dict[field_key]`, reusing the existing
## dictionary in-place when `lazy_pv` is true to avoid per-place dict allocations.
static func apply_native_herb_split(
	sp: Array, value: int, holder_dict: Dictionary, field_key: String, lazy_pv: bool
) -> void:
	var keys: PackedStringArray = sp[0] as PackedStringArray
	var total: int = int(sp[2])
	if value <= 0 or total <= 0 or keys.is_empty():
		var cur_v: Variant = holder_dict.get(field_key, null)
		if not (cur_v is Dictionary) or not (cur_v as Dictionary).is_empty():
			holder_dict[field_key] = {}
		return
	var weights: PackedInt64Array = sp[1] as PackedInt64Array
	if lazy_pv:
		var cur_d: Variant = holder_dict.get(field_key, null)
		if cur_d is Dictionary and (cur_d as Dictionary).size() == keys.size():
			split_packed_into(keys, weights, total, value, cur_d as Dictionary)
			return
	var out := {}
	split_packed_into(keys, weights, total, value, out)
	holder_dict[field_key] = out


# --- S3_sects Helpers (SectPolitics & SectEconomy) --------------------------------


## Single-pass / lazy-tie-break hegemony rank snapshot: skips scanning `provinces` completely
## when active sects have distinct snapped powers, and scans `db.table_view("provinces")` directly on ties.
static func snapshot_hegemony_ranks(
	gd: GameData,
	db: WorldDB,
	active_sects: Array,
	strength_map: Dictionary,
	abs_season: int,
	strengths_fn: Callable
) -> void:
	if db == null or active_sects.is_empty():
		return
	var missing_strength: bool = false
	for s_v in active_sects:
		if s_v is Dictionary and not strength_map.has(str((s_v as Dictionary).get("id", ""))):
			missing_strength = true
			break
	var eff_strength: Dictionary = strength_map
	if missing_strength and gd != null and strengths_fn.is_valid():
		eff_strength = strengths_fn.call(gd, db, active_sects) as Dictionary
	var rows: Array = []
	for s_v in active_sects:
		if not (s_v is Dictionary):
			continue
		var srec: Dictionary = s_v as Dictionary
		var sid: String = str(srec.get("id", ""))
		if sid == "":
			continue
		var kind_s: String = str(srec.get("kind", "minor"))
		var tier_rank: int = 2 if kind_s == "great" else (1 if kind_s == "minor" else 0)
		rows.append(
			{
				"id": sid,
				"srec": srec,
				"power": snappedf(float(eff_strength.get(sid, 0.0)), 0.1),
				"provinces": 0,
				"tier": tier_rank,
				"treasury": snappedf(float(srec.get("treasury", 0.0)), 0.1),
			}
		)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.power) > float(b.power))
	var has_power_tie: bool = false
	for i in range(rows.size() - 1):
		if is_equal_approx(float((rows[i] as Dictionary).power), float((rows[i + 1] as Dictionary).power)):
			has_power_tie = true
			break
	if has_power_tie:
		var prov_counts: Dictionary = {}
		var ptbl: Dictionary = db.table_view("provinces")
		for pk in ptbl:
			var raw_p: Variant = ptbl[pk]
			if raw_p is Dictionary:
				var h: String = str((raw_p as Dictionary).get("holder", ""))
				if h != "":
					prov_counts[h] = int(prov_counts.get(h, 0)) + 1
		for r_v in rows:
			var r_d: Dictionary = r_v as Dictionary
			r_d["provinces"] = int(prov_counts.get(str(r_d.id), 0))
		rows.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				if not is_equal_approx(float(a.power), float(b.power)):
					return float(a.power) > float(b.power)
				if int(a.provinces) != int(b.provinces):
					return int(a.provinces) > int(b.provinces)
				if int(a.tier) != int(b.tier):
					return int(a.tier) > int(b.tier)
				if not is_equal_approx(float(a.treasury), float(b.treasury)):
					return float(a.treasury) > float(b.treasury)
				return str(a.id) < str(b.id)
		)
	for i in rows.size():
		var row: Dictionary = rows[i] as Dictionary
		var srec: Dictionary = row.srec as Dictionary
		var cur_r: int = i + 1
		var last_s: int = int(srec.get("_hegemony_rank_season", -999999))
		if last_s != abs_season:
			var old_r: int = int(srec.get("hegemony_rank", 0))
			srec["prev_hegemony_rank"] = old_r
			srec["hegemony_rank"] = cur_r
			srec["_hegemony_rank_season"] = abs_season


## Collects living non-player, non-beast, non-cast loyalists for [param eligible_fallen] in O(|fallen| + |loyalists|)
## using [WorldDB]'s persistent `inheritance_by_sect_view` instead of scanning all 5,000 living NPCs.
static func collect_fallen_loyalists(db: WorldDB, eligible_fallen: Dictionary) -> Dictionary:
	var loyalists_by_sect: Dictionary = {}
	if db == null or eligible_fallen.is_empty():
		return loyalists_by_sect
	var by_sect: Dictionary = (
		db.inheritance_by_sect_view()
		if db.is_inheritance_index_ready()
		else (db.inheritance_index()["by_sect"] as Dictionary)
	)
	for fsid_k in eligible_fallen:
		var fsid: String = str(fsid_k)
		var seen: Dictionary = {}
		var bucket_v: Variant = by_sect.get(fsid, null)
		if bucket_v is Array:
			for raw_p in bucket_v as Array:
				if not (raw_p is Dictionary):
					continue
				var p: Dictionary = raw_p as Dictionary
				if (
					not bool(p.get("alive", false))
					or bool(p.get("is_player", false))
					or bool(p.get("is_beast", false))
					or p.has("cast_key")
					or str(p.get("sect_id", "")) != fsid
				):
					continue
				var pid: String = str(p.get("id", ""))
				if pid != "" and not seen.has(pid):
					seen[pid] = true
					if not loyalists_by_sect.has(fsid):
						loyalists_by_sect[fsid] = [p]
					else:
						(loyalists_by_sect[fsid] as Array).append(p)
		var fs: Dictionary = eligible_fallen[fsid_k] as Dictionary
		var mems_v: Variant = fs.get("members", null)
		if mems_v is Array and not (mems_v as Array).is_empty():
			for raw_mid in mems_v as Array:
				var mid: String = str(raw_mid)
				if mid == "" or seen.has(mid):
					continue
				var p2: Dictionary = db.peek_record("people", mid)
				if (
					p2.is_empty()
					or not bool(p2.get("alive", false))
					or bool(p2.get("is_player", false))
					or bool(p2.get("is_beast", false))
					or p2.has("cast_key")
					or str(p2.get("sect_id", "")) != fsid
				):
					continue
				seen[mid] = true
				if not loyalists_by_sect.has(fsid):
					loyalists_by_sect[fsid] = [p2]
				else:
					(loyalists_by_sect[fsid] as Array).append(p2)
	return loyalists_by_sect


static func _rank_w_for(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	if (
		_rank_w_gd_id == gid
		and not _rank_w_map.is_empty()
		and is_instance_id_valid(_rank_w_gd_id)
		and is_same(instance_from_id(_rank_w_gd_id), gd)
	):
		return _rank_w_map
	var ladder: Array = gd.world_gen().sects.rank_ladder
	var rw := {}
	for ri in ladder.size():
		rw[str(ladder[ri])] = 1.0 + float(ri)
	_rank_w_gd_id = gid
	_rank_w_map = rw
	return rw


## Builds `[living_m, held]` for `SectEconomy.pick_master` in exact `sect.members` order
## (preserving bit-exact `RngUtils.weighted_pick` draws) using direct `db.table_view("people")` lookups
## and cached rank weights.
static func build_master_entry(gd: GameData, db: WorldDB, sect: Dictionary) -> Array:
	var rank_w: Dictionary = _rank_w_for(gd)
	var held := {}
	var living_m: Array = []
	var people_tbl: Dictionary = db.table_view("people") if db != null else {}
	for mid in sect.get("members", []):
		var mv: Variant = people_tbl.get(mid, null)
		if mv == null and not (mid is String):
			mv = people_tbl.get(str(mid), null)
		if not (mv is Dictionary):
			continue
		var m: Dictionary = mv as Dictionary
		if m.is_empty() or not bool(m.get("alive", true)):
			continue
		var mm_v: Variant = m.get("master_id", "")
		var mm: String = mm_v as String if mm_v is String else ("" if mm_v == null else str(mm_v))
		if mm != "":
			held[mm] = int(held.get(mm, 0)) + 1
		var mrl: int = int(m.get("realm_index", 0))
		if mrl > 0:
			var rk_v: Variant = m.get("sect_rank", "")
			var rk_s: String = rk_v as String if rk_v is String else str(rk_v)
			living_m.append([str(m.id), mrl, float(rank_w.get(rk_s, 1.0))])
	return [living_m, held]


# --- Shared Per-Season Great-Seat Visitor Pool (S7b_auctions) ---------------------


## Builds or retrieves a season-shared Great-Seat visitor pool via [param pool_ctx].
## Scans `db.living_raw()` at most ONCE per season for `realm_index >= 2` NPCs (cached in
## `pool_ctx["_gs_core_pool"]`), then caches per-`(market_sect_id, region_id, min_realm)`
## filtered arrays sorted by ascending NPC id in `pool_ctx["_gs_visitors_by_key"]`.
static func gs_visitors_shared(
	db: WorldDB,
	auc: Dictionary,
	pool_ctx: Variant,
	place_reg: Dictionary,
	exclude_id: String = "",
	min_realm: int = 3
) -> Array:
	if db == null:
		return []
	var seat_rid: String = str(auc.get("region_id", ""))
	var msid: String = str(auc.get("market_sect_id", ""))
	var cache_key: String = "%s|%s|%d" % [msid, seat_rid, min_realm]
	var can_cache: bool = exclude_id == "" and pool_ctx is Dictionary
	if can_cache:
		var pcd: Dictionary = pool_ctx as Dictionary
		var by_key_v: Variant = pcd.get("_gs_visitors_by_key", null)
		if by_key_v is Dictionary and (by_key_v as Dictionary).has(cache_key):
			return (by_key_v as Dictionary)[cache_key] as Array
	var mkt_regions: Dictionary = {}
	if msid != "":
		var m_rec: Dictionary = db.peek_record(WorldEconomy.TABLE, WorldEconomy.market_id(msid))
		var mr_v: Variant = m_rec.get("regions", null)
		if mr_v is Dictionary:
			for rid_k in mr_v as Dictionary:
				mkt_regions[str(rid_k)] = true
	var use_core_pool: bool = min_realm >= 2
	var core_pool: Array
	if use_core_pool and pool_ctx is Dictionary and (pool_ctx as Dictionary).has("_gs_core_pool"):
		core_pool = (pool_ctx as Dictionary)["_gs_core_pool"] as Array
	else:
		core_pool = []
		var core_ids := PackedStringArray()
		var core_by_id: Dictionary = {}
		for p in db.living_raw():
			if (
				p.is_empty()
				or not bool(p.get("alive", false))
				or bool(p.get("is_player", false))
				or bool(p.get("is_beast", false))
			):
				continue
			var r: int = int(p.get("realm_index", 0))
			if use_core_pool and r < 2:
				continue
			var pid: String = str(p.get("id", ""))
			if pid == "":
				continue
			var rk: Variant = p.get("sect_rank", "")
			var is_elder: bool = rk == "truong_lao" or rk == "tong_chu"
			core_ids.append(pid)
			core_by_id[pid] = [p, pid, r, is_elder, str(p.get("location_id", ""))]
		if core_ids.size() > 1:
			core_ids.sort()
		core_pool.resize(core_ids.size())
		for i in core_ids.size():
			core_pool[i] = core_by_id[core_ids[i]]
		if use_core_pool and pool_ctx is Dictionary:
			(pool_ctx as Dictionary)["_gs_core_pool"] = core_pool
	var out: Array = []
	var has_mkt_regs: bool = not mkt_regions.is_empty()
	for row_v in core_pool:
		var row: Array = row_v as Array
		var pid: String = row[1] as String
		if exclude_id != "" and pid == exclude_id:
			continue
		var r: int = int(row[2])
		if r >= 4 or (r >= min_realm and bool(row[3])):
			out.append(row[0])
			continue
		if r >= 2 and has_mkt_regs:
			var pr: String = str(place_reg.get(row[4] as String, ""))
			if pr != "" and pr != seat_rid and mkt_regions.has(pr):
				out.append(row[0])
	if can_cache:
		var pcd2: Dictionary = pool_ctx as Dictionary
		var by_key: Dictionary = (
			pcd2["_gs_visitors_by_key"] as Dictionary
			if pcd2.has("_gs_visitors_by_key")
			else {}
		)
		if not pcd2.has("_gs_visitors_by_key"):
			pcd2["_gs_visitors_by_key"] = by_key
		by_key[cache_key] = out
	return out
