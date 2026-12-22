extends RefCounted
## Pure-GDScript WeakRef-guarded main-thread caches, zero-alloc owner/tie/trait lookups,
## and exact mathematical Branch-and-Bound upper bounds for `S7b_auctions` / `MarketEval`.
##
## Strictly non-persistent and read-only (`ADR-0006`); guarantees zero stale state via
## lightweight reference/scalar validation and automatic `WorldDB.evict_all_caches` cleanup.

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _ItemSets := preload("res://src/gameplay/items/item_sets.gd")

const _MAX_DBS: int = 32
const _EMPTY_DICT: Dictionary = {}
const _EMPTY_ARR: Array = []
const _EMPTY_DICT_HASH: int = (TYPE_DICTIONARY << 32) | (1 << 40)
const _EMPTY_ARR_HASH: int = (TYPE_ARRAY << 32) | (1 << 40)
const _MIX_MASK: int = 0x00FFFFFFFFFFFFFF

static var _evictor_registered: bool = false
static var _mt_tags_by_db: Dictionary = {}
static var _mt_base_by_db: Dictionary = {}
static var _mt_diag_by_db: Dictionary = {}
static var _mt_eval_caches_by_db: Dictionary = {}


static func _ensure_evictor() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"AuctionEvalCache", Callable(load(
			"res://src/gameplay/economy/auction_eval_cache.gd"
		), "evict_db_cache"))


static func is_main_thread() -> bool:
	return OS.get_thread_caller_id() == OS.get_main_thread_id()


static func _prune_weak_dbs(cache: Dictionary) -> void:
	if cache.size() < _MAX_DBS:
		return
	var stale: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if not (ev is Dictionary):
			stale.append(k)
			continue
		var wr: Variant = (ev as Dictionary).get("db_ref", null)
		if not (wr is WeakRef) or (wr as WeakRef).get_ref() == null:
			stale.append(k)
	for k in stale:
		cache.erase(k)
	if cache.size() >= _MAX_DBS:
		cache.clear()


static func _get_db_bucket(cache: Dictionary, db: WorldDB, create: bool) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var hit_v: Variant = cache.get(db_id, null)
	if hit_v is Dictionary:
		var hd: Dictionary = hit_v as Dictionary
		var wr: Variant = hd.get("db_ref", null)
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), db):
			return hd["map"] as Dictionary
	if not create:
		return {}
	_ensure_evictor()
	_prune_weak_dbs(cache)
	var m: Dictionary = {}
	cache[db_id] = {"db_ref": weakref(db), "map": m}
	return m


## Evicts all per-WorldDB caches owned by this module.
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0:
		return
	_mt_tags_by_db.erase(db_id)
	_mt_base_by_db.erase(db_id)
	_mt_diag_by_db.erase(db_id)
	_mt_eval_caches_by_db.erase(db_id)


## Evicts cached entries for specific [param pids] under [param db_id].
static func evict_people(db_id: int, pids: Array) -> void:
	if db_id == 0 or pids.is_empty():
		return
	for cache in [_mt_tags_by_db, _mt_base_by_db, _mt_diag_by_db]:
		var hit_v: Variant = (cache as Dictionary).get(db_id, null)
		if hit_v is Dictionary:
			var m: Dictionary = (hit_v as Dictionary)["map"] as Dictionary
			for raw_pid in pids:
				var pid: String = raw_pid as String if raw_pid is String else str(raw_pid)
				if pid != "":
					m.erase(pid)


## Clears all caches (test isolation).
static func clear_all() -> void:
	_mt_tags_by_db.clear()
	_mt_base_by_db.clear()
	_mt_diag_by_db.clear()
	_mt_eval_caches_by_db.clear()


# --- Zero-Alloc Trait, Owner & Tie Helpers ----------------------------------------


static func _arr_has_str_or_id(arr_v: Variant, target: String) -> bool:
	if not (arr_v is Array):
		return false
	for x in arr_v as Array:
		if x is String:
			if (x as String) == target:
				return true
		elif x is Dictionary:
			var id_v: Variant = (x as Dictionary).get("id", "")
			if (id_v as String if id_v is String else str(id_v)) == target:
				return true
		elif x != null and str(x) == target:
			return true
	return false


static func _str_or_arr_has(v: Variant, target: String) -> bool:
	if v is String:
		return (v as String) == target
	if v is Array:
		for x in v as Array:
			if (x as String if x is String else str(x)) == target:
				return true
	return false


## Zero-allocation equivalent of `NpcTraits.held(npc).has(target)` across all 10 trait kinds.
static func has_npc_trait_fast(npc: Dictionary, target: String) -> bool:
	var nt_v: Variant = npc.get("npc_traits", null)
	if not (nt_v is Dictionary):
		return false
	var t: Dictionary = nt_v as Dictionary
	if t.is_empty():
		return false
	if _arr_has_str_or_id(t.get("personality", null), target):
		return true
	var cal_v: Variant = t.get("calling", "")
	if (cal_v as String if cal_v is String else str(cal_v)) == target:
		return true
	if _arr_has_str_or_id(t.get("fate", null), target):
		return true
	if _arr_has_str_or_id(t.get("gained", null), target):
		return true
	var up_v: Variant = t.get("upbringing", "")
	if (up_v as String if up_v is String else str(up_v)) == target:
		return true
	if _arr_has_str_or_id(t.get("talent", null), target):
		return true
	if _str_or_arr_has(t.get("path", null), target):
		return true
	var ls_v: Variant = t.get("lifestyle", "")
	if (ls_v as String if ls_v is String else str(ls_v)) == target:
		return true
	if _str_or_arr_has(t.get("health", null), target):
		return true
	var cop_v: Variant = t.get("coping", null)
	if cop_v is Dictionary:
		var cid_v: Variant = (cop_v as Dictionary).get("id", "")
		if (cid_v as String if cid_v is String else str(cid_v)) == target:
			return true
	elif cop_v is String and (cop_v as String) == target:
		return true
	return false


## Returns true if [param npc] has `collector` (or `refiner` when [param accept_refiner] is true).
static func has_collector_or_refiner_fast(npc: Dictionary, accept_refiner: bool) -> bool:
	var nt_v: Variant = npc.get("npc_traits", null)
	if not (nt_v is Dictionary) or (nt_v as Dictionary).is_empty():
		return false
	if has_npc_trait_fast(npc, "collector"):
		return true
	return accept_refiner and has_npc_trait_fast(npc, "refiner")


## Zero-allocation scan over `db.owner_index_view()[npc_id]` for any other set piece of [param set_id].
## Caches per-season `{set_id: {named_id: iid}}` inside [param cache_entry] when provided.
static func npc_has_other_set_piece_fast(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	set_id: String,
	item_named_id: String,
	item_id: String,
	cache_entry: Dictionary
) -> bool:
	var npc_id: String = str(npc.get("id", ""))
	if db == null or set_id == "" or npc_id == "":
		return false
	if not cache_entry.is_empty() and cache_entry.has("_set_ids"):
		var sids_d: Dictionary = cache_entry["_set_ids"] as Dictionary
		var nd_v: Variant = sids_d.get(set_id, null)
		if nd_v is Dictionary:
			for nid_k in nd_v as Dictionary:
				var ns: String = nid_k as String
				if ns != "" and ns != item_named_id:
					var rec_iids: Variant = (nd_v as Dictionary)[ns]
					if rec_iids is String:
						if (rec_iids as String) != item_id:
							return true
					else:
						return true
		return false
	if not db.is_owner_index_ready():
		db.items_of(npc_id)
	var items_tbl: Dictionary = db.table_view("items")
	var eq_v: Variant = npc.get("equipped", null)
	var has_cache: bool = not cache_entry.is_empty()
	var sids_map: Dictionary = {}
	var checked: Dictionary = {}
	if eq_v is Array:
		for raw_eid in eq_v as Array:
			var eids: String = raw_eid as String if raw_eid is String else str(raw_eid)
			if eids == "" or checked.has(eids):
				continue
			checked[eids] = true
			var eq_v2: Variant = items_tbl.get(eids, null)
			if not (eq_v2 is Dictionary):
				continue
			var eq_nid_v: Variant = (eq_v2 as Dictionary).get("named", "")
			var eq_nid: String = eq_nid_v as String if eq_nid_v is String else str(eq_nid_v)
			if eq_nid == "":
				continue
			var eq_sid: String = _ItemSets.set_of(gd, eq_nid)
			if eq_sid == "":
				continue
			if not has_cache:
				if eq_sid == set_id and eids != item_id and eq_nid != item_named_id:
					return true
			else:
				_record_set_piece(sids_map, eq_sid, eq_nid, eids)
	var omap_v: Variant = db.owner_index_view().get(npc_id, null)
	if omap_v is Dictionary:
		for raw_iid in omap_v as Dictionary:
			var iid: String = raw_iid as String if raw_iid is String else str(raw_iid)
			if iid == "" or checked.has(iid):
				continue
			var it_v: Variant = items_tbl.get(iid, null)
			if not (it_v is Dictionary):
				continue
			var it: Dictionary = it_v as Dictionary
			if it.get("destroyed_year", null) != null:
				continue
			var nid_v: Variant = it.get("named", "")
			var nid_s: String = nid_v as String if nid_v is String else str(nid_v)
			if nid_s == "":
				continue
			var sid_s: String = _ItemSets.set_of(gd, nid_s)
			if sid_s == "":
				continue
			if not has_cache:
				if sid_s == set_id and iid != item_id and nid_s != item_named_id:
					return true
			else:
				_record_set_piece(sids_map, sid_s, nid_s, iid)
	if has_cache:
		cache_entry["_set_ids"] = sids_map
		var nd_v2: Variant = sids_map.get(set_id, null)
		if nd_v2 is Dictionary:
			for nid_k2 in nd_v2 as Dictionary:
				var ns2: String = nid_k2 as String
				if ns2 != "" and ns2 != item_named_id:
					var rec_v: Variant = (nd_v2 as Dictionary)[ns2]
					if rec_v is String:
						if (rec_v as String) != item_id:
							return true
					else:
						return true
	return false


static func _record_set_piece(sids_map: Dictionary, sid: String, nid: String, iid: String) -> void:
	var nd: Dictionary = sids_map.get(sid, {}) as Dictionary
	if not sids_map.has(sid):
		sids_map[sid] = nd
	if not nd.has(nid):
		nd[nid] = iid
	elif nd[nid] is String and (nd[nid] as String) != iid:
		nd[nid] = 2


## Zero-allocation scan over `db.owner_index_view()[npc_id]` for max storage capacity.
static func npc_max_storage_capacity_fast(
	db: WorldDB, npc_id: String, base_cap: int, storage_caps: Array, cache_entry: Dictionary
) -> int:
	if db == null or npc_id == "":
		return base_cap
	if not cache_entry.is_empty() and cache_entry.has("storage_cap"):
		return int(cache_entry["storage_cap"])
	if not db.is_owner_index_ready():
		db.items_of(npc_id)
	var omap_v: Variant = db.owner_index_view().get(npc_id, null)
	if not (omap_v is Dictionary) or (omap_v as Dictionary).is_empty():
		if not cache_entry.is_empty():
			cache_entry["storage_cap"] = base_cap
		return base_cap
	var items_tbl: Dictionary = db.table_view("items")
	var best: int = base_cap
	var caps_sz: int = storage_caps.size()
	for raw_iid in omap_v as Dictionary:
		var it_v: Variant = items_tbl.get(raw_iid, null)
		if not (it_v is Dictionary):
			continue
		var it: Dictionary = it_v as Dictionary
		if str(it.get("kind", "")) == "storage" and it.get("destroyed_year", null) == null:
			var cap_v: int
			if it.has("capacity"):
				cap_v = int(it["capacity"])
			elif caps_sz == 0:
				cap_v = 150
			else:
				cap_v = int(storage_caps[clampi(int(it.get("rarity", 1)), 1, caps_sz) - 1])
			if cap_v > best:
				best = cap_v
	if not cache_entry.is_empty():
		cache_entry["storage_cap"] = best
	return best


## Returns cached list of `#46` disciple person IDs of [param npc_id] (validated on `ties_ver` + bucket size)
## via zero-alloc `tie_index_view()` lookup instead of `db.ties_of_any()`.
static func disciple_ids_of(
	db: WorldDB, npc_id: String, tie_ix: Dictionary, ties_tbl: Dictionary, cache_entry: Dictionary
) -> PackedStringArray:
	var bkt_v: Variant = tie_ix.get(npc_id, null)
	if not (bkt_v is Dictionary) or (bkt_v as Dictionary).is_empty():
		return PackedStringArray()
	var bkt: Dictionary = bkt_v as Dictionary
	var t_ver: int = db.ties_version()
	var b_sz: int = bkt.size()
	if not cache_entry.is_empty() and cache_entry.has("_disc_tver"):
		if int(cache_entry["_disc_tver"]) == t_ver and int(cache_entry["_disc_bsz"]) == b_sz:
			return cache_entry["_disc_ids"] as PackedStringArray
	var out := PackedStringArray()
	for rid in bkt:
		var tv: Variant = ties_tbl.get(rid, null)
		if not (tv is Dictionary):
			continue
		var td: Dictionary = tv as Dictionary
		var pin_v: Variant = td.get("pin", null)
		if pin_v is Dictionary:
			var su_v: Variant = (pin_v as Dictionary).get("su_do", "")
			if (su_v as String if su_v is String else str(su_v)) == npc_id:
				var a_v: Variant = td.get("a", "")
				var a_id: String = a_v as String if a_v is String else str(a_v)
				var b_v: Variant = td.get("b", "")
				var b_id: String = b_v as String if b_v is String else str(b_v)
				var disc_id: String = b_id if a_id == npc_id else a_id
				if disc_id != "" and disc_id != npc_id:
					out.append(disc_id)
	if not cache_entry.is_empty():
		cache_entry["_disc_tver"] = t_ver
		cache_entry["_disc_bsz"] = b_sz
		cache_entry["_disc_ids"] = out
	return out


## True if [param npc_id] has at least one living non-beast `#46` disciple within `[min_r, max_r]`.
static func has_eligible_disciple_fast(
	db: WorldDB,
	npc_id: String,
	tie_ix: Dictionary,
	ties_tbl: Dictionary,
	people_tbl: Dictionary,
	min_r: int,
	max_r: int,
	cache_entry: Dictionary
) -> bool:
	var discs: PackedStringArray = disciple_ids_of(db, npc_id, tie_ix, ties_tbl, cache_entry)
	if discs.is_empty():
		return false
	for did in discs:
		var pv: Variant = people_tbl.get(did, null)
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)):
			continue
		var r: int = int(p.get("realm_index", 0))
		if r >= min_r and r <= max_r:
			return true
	return false


# --- Lock-Free Main-Thread Caches (tags, base_assign, diag_eval) ------------------


## Lock-free main-thread lookup for cached NPC build tags (returns `{}` on miss).
static func get_mt_tags(
	db: WorldDB,
	gid: int,
	nid: String,
	arch: String,
	mk: String,
	sk2: String,
	t_sz: int,
	nt_pos: bool,
	techs_v: Variant,
	mk_ref: Variant,
	sk2_ref: Variant,
	aux_arr: Array,
	eq_arr: Array
) -> Variant:
	if not is_main_thread():
		return null
	var m: Dictionary = _get_db_bucket(_mt_tags_by_db, db, false)
	var ev: Variant = m.get(nid, null)
	if ev is Array:
		var e: Array = ev as Array
		if (
			int(e[0]) == gid
			and (e[1] as String) == arch
			and (e[2] as String) == mk
			and (e[3] as String) == sk2
			and int(e[4]) == t_sz
			and bool(e[5]) == nt_pos
			and is_same(e[6], techs_v)
			and is_same(e[7], mk_ref)
			and is_same(e[8], sk2_ref)
			and _arr_eq(e[9] as Array, aux_arr)
			and _arr_eq(e[10] as Array, eq_arr)
		):
			return e[11]
	return null


static func put_mt_tags(
	db: WorldDB,
	gid: int,
	nid: String,
	arch: String,
	mk: String,
	sk2: String,
	t_sz: int,
	nt_pos: bool,
	techs_v: Variant,
	mk_ref: Variant,
	sk2_ref: Variant,
	aux_arr: Array,
	eq_arr: Array,
	built_tags: Dictionary
) -> void:
	if not is_main_thread():
		return
	var m: Dictionary = _get_db_bucket(_mt_tags_by_db, db, true)
	m[nid] = [gid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr.duplicate(), eq_arr.duplicate(), built_tags]


static func _arr_eq(a: Array, b: Array) -> bool:
	var n: int = a.size()
	if n != b.size():
		return false
	for i in n:
		if a[i] != b[i]:
			return false
	return true


static func _eq_item_refs_match(items_tbl: Dictionary, eq_list: Array, saved_refs: Array) -> bool:
	var n: int = eq_list.size()
	if n != saved_refs.size():
		return false
	for i in n:
		if not is_same(items_tbl.get(eq_list[i], null), saved_refs[i]):
			return false
	return true


## Lock-free main-thread lookup for cached fast base-slot assignment (returns `null` on miss).
static func get_mt_base_assign(
	db: WorldDB, gid: int, nid: String, eq_list: Array, eq_slots: Dictionary
) -> Variant:
	if not is_main_thread():
		return null
	var m: Dictionary = _get_db_bucket(_mt_base_by_db, db, false)
	var ev: Variant = m.get(nid, null)
	if ev is Array:
		var e: Array = ev as Array
		if (
			int(e[0]) == gid
			and _arr_eq(e[1] as Array, eq_list)
			and (e[2] as Dictionary) == eq_slots
			and _eq_item_refs_match(db.table_view("items"), eq_list, e[4] as Array)
		):
			return e[3]
	return null


static func put_mt_base_assign(
	db: WorldDB, gid: int, nid: String, eq_list: Array, eq_slots: Dictionary, res: Dictionary
) -> void:
	if not is_main_thread():
		return
	var items_tbl: Dictionary = db.table_view("items")
	var refs: Array = []
	var eq_dup: Array = eq_list.duplicate()
	refs.resize(eq_dup.size())
	for i in eq_dup.size():
		refs[i] = items_tbl.get(eq_dup[i], null)
	var m: Dictionary = _get_db_bucket(_mt_base_by_db, db, true)
	m[nid] = [gid, eq_dup, eq_slots.duplicate(), res, refs]


static func _as_str(v: Variant) -> String:
	if v is String:
		return v as String
	return "" if v == null else str(v)


static func _content_hash(v: Variant) -> int:
	if v == null:
		return -1
	if v is Dictionary:
		var d: Dictionary = v as Dictionary
		if d.is_empty():
			return _EMPTY_DICT_HASH
		return (TYPE_DICTIONARY << 32) | (d.hash() & 0xFFFFFFFF)
	if v is Array:
		var a: Array = v as Array
		if a.is_empty():
			return _EMPTY_ARR_HASH
		return (TYPE_ARRAY << 32) | (a.hash() & 0xFFFFFFFF)
	return (typeof(v) << 32) | (hash(v) & 0xFFFFFFFF)


static func _mix_tech_slot(h: int, slot_key: String, ev: Variant) -> int:
	h = ((h * 31) ^ hash(slot_key)) & _MIX_MASK
	if ev == null:
		return ((h * 31) ^ 0x5A) & _MIX_MASK
	if not (ev is Dictionary):
		return ((h * 31) ^ _content_hash(ev)) & _MIX_MASK
	var ed: Dictionary = ev as Dictionary
	h = ((h * 31) ^ ed.size()) & _MIX_MASK
	h = ((h * 31) ^ int(ed.get("layer", 0))) & _MIX_MASK
	h = ((h * 31) ^ _content_hash(ed.get("id", null))) & _MIX_MASK
	h = ((h * 31) ^ int(bool(ed.get("adapted_copy", false)))) & _MIX_MASK
	var def_v: Variant = ed.get("def", null)
	if def_v is Dictionary:
		var dd: Dictionary = def_v as Dictionary
		if dd.is_empty():
			return ((h * 31) ^ _EMPTY_DICT_HASH) & _MIX_MASK
		h = ((h * 31) ^ dd.size()) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("id", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("tech_id", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("tier", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("names", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("bonuses", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("passives", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("abilities", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("effects", null))) & _MIX_MASK
		h = ((h * 31) ^ _content_hash(dd.get("arts", null))) & _MIX_MASK
		return h
	return ((h * 31) ^ _content_hash(def_v)) & _MIX_MASK


## Lightweight non-JSON structural fingerprint for persisting `diag_slot_count` / `diag_arts` /
## `diag_best_known_fit` across seasons on main thread. Short-circuits empty containers before
## `.hash()`, narrows `techniques` hashing to slotted keys (`main_tech`/`second_tech`/`aux_tech`)
## and fields read by `BuildGenerator._build_alloc_profile_from_rec` / `FighterCompiler` /
## `MarketEval`, preserves full mutation sensitivity on `tree_nodes`, `linh_can`, `halls`,
## `tie_rows`, buffs, `perks`, `formations`, and `npc_traits`, and computes `l_sig` in one pass.
static func diag_eval_sig(db: WorldDB, npc: Dictionary) -> Array:
	var eq_v: Variant = npc.get("equipped", null)
	var eq_arr: Array = eq_v as Array if eq_v is Array else _EMPTY_ARR
	var eq_dup: Array = _EMPTY_ARR
	var eq_refs: Array = _EMPTY_ARR
	if not eq_arr.is_empty():
		var eq_n: int = eq_arr.size()
		eq_dup = eq_arr.duplicate()
		eq_refs = []
		eq_refs.resize(eq_n)
		var items_tbl: Dictionary = db.table_view("items") if db != null else _EMPTY_DICT
		for i in eq_n:
			eq_refs[i] = items_tbl.get(eq_arr[i], null)
	var sid: String = _as_str(npc.get("sect_id", ""))
	var halls_v: Variant = null
	if db != null and sid != "":
		var sr_v: Variant = db.table_view("sects").get(sid, null)
		if sr_v is Dictionary:
			halls_v = (sr_v as Dictionary).get("halls", null)
	var diag_v: Variant = npc.get("diagram", null)
	var kd_v: Variant = npc.get("known_diagrams", null)
	var tn_v: Variant = npc.get("tree_nodes", null)
	var tn_sz: int = 0
	var tn_hash: int = -1
	if tn_v is Array:
		var tn_a: Array = tn_v as Array
		tn_sz = tn_a.size()
		tn_hash = _EMPTY_ARR_HASH if tn_sz == 0 else tn_a.hash()
	var cap_v: Variant = npc.get("capabilities", null)
	var tech_v: Variant = npc.get("techniques", null)
	var aux_v: Variant = npc.get("aux_tech", null)
	var eqs_v: Variant = npc.get("equip_slots", null)
	var slt_v: Variant = npc.get("slotted_talismans", null)
	var lc_v: Variant = npc.get("linh_can", null)
	var mk: String = _as_str(npc.get("main_tech", ""))
	var sk2: String = _as_str(npc.get("second_tech", ""))
	var aux_arr: Array = aux_v as Array if aux_v is Array else _EMPTY_ARR
	var techs_sz: int = 0
	var tech_hash: int = -1
	var l_sig: int = 0
	if tech_v is Dictionary:
		var techs_d: Dictionary = tech_v as Dictionary
		techs_sz = techs_d.size()
		if techs_sz == 0:
			tech_hash = _EMPTY_DICT_HASH
		else:
			var mk_v: Variant = techs_d.get(mk, null) if mk != "" else null
			var sk2_v: Variant = techs_d.get(sk2, null) if sk2 != "" else null
			l_sig = (
				(int((mk_v as Dictionary).get("layer", 0)) if mk_v is Dictionary else 0) * 97
				+ (int((sk2_v as Dictionary).get("layer", 0)) if sk2_v is Dictionary else 0)
			)
			var th: int = (techs_sz * 31 + 17) & _MIX_MASK
			if mk != "":
				th = _mix_tech_slot(th, mk, mk_v)
			if sk2 != "":
				th = _mix_tech_slot(th, sk2, sk2_v)
			if not aux_arr.is_empty():
				for ax in aux_arr:
					var ax_s: String = _as_str(ax)
					var ax_v: Variant = techs_d.get(ax_s, null) if ax_s != "" else null
					l_sig = l_sig * 31 + (int((ax_v as Dictionary).get("layer", 0)) if ax_v is Dictionary else 0)
					if ax_s != "":
						th = _mix_tech_slot(th, ax_s, ax_v)
			tech_hash = (TYPE_DICTIONARY << 32) | ((th ^ (th >> 32)) & 0xFFFFFFFF)
	elif tech_v != null:
		tech_hash = _content_hash(tech_v)
	var eqs_dup: Dictionary = _EMPTY_DICT
	if eqs_v is Dictionary:
		var eqs_d: Dictionary = eqs_v as Dictionary
		if not eqs_d.is_empty():
			eqs_dup = eqs_d.duplicate()
	var cap_dup: Array = _EMPTY_ARR
	if cap_v is Array:
		var cap_a: Array = cap_v as Array
		if not cap_a.is_empty():
			cap_dup = cap_a.duplicate()
	var kd_dup: Array = _EMPTY_ARR
	if kd_v is Array:
		var kd_a: Array = kd_v as Array
		if not kd_a.is_empty():
			kd_dup = kd_a.duplicate()
	var slt_sz: int = (slt_v as Array).size() if slt_v is Array else 0
	var diag_id: String = _as_str((diag_v as Dictionary).get("id", "")) if diag_v is Dictionary else ""
	var aux_dup: Array = aux_arr.duplicate() if not aux_arr.is_empty() else _EMPTY_ARR
	return [
		int(npc.get("realm_index", 0)),
		int(npc.get("stage", 0)),
		int(npc.get("level", 1)),
		bool(npc.get("is_beast", false)),
		mk,
		sk2,
		aux_dup,
		tech_hash,
		techs_sz,
		eq_dup,
		eq_refs,
		eqs_dup,
		tn_sz,
		tn_hash,
		cap_dup,
		slt_sz,
		diag_id,
		kd_dup,
		_content_hash(lc_v),
		sid,
		_content_hash(halls_v),
		_as_str(npc.get("natal_item_id", npc.get("nurtured_id", ""))),
		int(npc.get("natal_seasons", 0)),
		bool(npc.get("natal_paused", false)),
		_content_hash(npc.get("tie_rows", null)),
		_content_hash(npc.get("interaction_buffs", null)),
		_content_hash(npc.get("quest_boons", null)),
		_content_hash(npc.get("tribulation_buffs", null)),
		_content_hash(npc.get("perks", null)),
		bool(npc.get("has_edge", false)),
		_content_hash(npc.get("formations", null)),
		_content_hash(npc.get("npc_traits", null)),
		l_sig,
	]


static func _diag_sig_eq(a: Array, b: Array) -> bool:
	var n: int = a.size()
	if n != b.size():
		return false
	for i in n:
		var va: Variant = a[i]
		var vb: Variant = b[i]
		if is_same(va, vb):
			continue
		if i == 10:
			var ra: Array = va as Array
			var rb: Array = vb as Array
			if ra.size() != rb.size():
				return false
			for j in ra.size():
				if not is_same(ra[j], rb[j]):
					return false
		elif va is Array and vb is Array:
			if not _arr_eq(va as Array, vb as Array):
				return false
		elif va != vb:
			return false
	return true


## Looks up persisted `[diag_slot_count, diag_arts, diag_best_known_fit]` for [param nid] on main thread.
## Safe across seasons whenever `npc` structure matches [param sig] from [method diag_eval_sig].
static func get_mt_diag_eval(db: WorldDB, gid: int, tid: int, nid: String, sig: Array) -> Variant:
	if not is_main_thread():
		return null
	var m: Dictionary = _get_db_bucket(_mt_diag_by_db, db, false)
	var ev: Variant = m.get(nid, null)
	if ev is Array:
		var e: Array = ev as Array
		if int(e[0]) == gid and int(e[1]) == tid and _diag_sig_eq(e[2] as Array, sig):
			return e[3]
	return null


static func put_mt_diag_eval(
	db: WorldDB, gid: int, tid: int, nid: String, sig: Array, slot_count: int, arts: Array, best_fit: float
) -> void:
	if not is_main_thread():
		return
	var m: Dictionary = _get_db_bucket(_mt_diag_by_db, db, true)
	m[nid] = [gid, tid, sig, [slot_count, arts, best_fit]]


# --- Tighter Mathematical BnB Upper Bounds (100% Exact) ---------------------------


## Computes the exact mathematical upper bound `v_npc` for a given `g_eval` bound.
static func v_npc_upper(
	v_app: int, fodder_mult: float, upgrade_cap: float, eval_half: float, g_max: float, is_prov_clamped: bool, prov_cap: float
) -> int:
	if v_app <= 0:
		return 0
	if is_prov_clamped:
		return maxi(1, int(floor(float(v_app) * prov_cap)))
	var u_hi: float = (1.0 + eval_half) * g_max / (g_max + eval_half) if g_max > 0.0 else 0.0
	return maxi(1, int(floor(float(v_app) * minf(upgrade_cap, fodder_mult + maxf(0.0, upgrade_cap - fodder_mult) * u_hi))))


## Returns exact `max_g_eval_of_kind`, `lot_max_v_npc`, `v_base_hi`, `v_fodder_base`, `v_fodder_hi`,
## and heir/disciple realm filter `[disc_min_r, disc_max_r]` for any non-artifact (or artifact) auction lot.
## Every bound is a proven mathematical upper bound over `eval_stage2b`, `evaluate_companion_offer`,
## and `sect_treasury_gift_g_eval`.
static func lot_g_eval_bounds(
	gd: GameData,
	item: Dictionary,
	kind: String,
	is_prov_clamped: bool,
	is_max_uses: bool,
	v_app: int,
	fodder_base: float,
	max_fodder_mult: float,
	upgrade_cap: float,
	eval_half: float,
	prov_cap: float,
	max_possible_v_npc: int
) -> Dictionary:
	var max_g: float = 1.0
	var disc_min_r: int = -999
	var disc_max_r: int = 999
	var accept_refiner: bool = kind == "artifact" or kind == "artifact_blueprint"
	var em_hi_pb: float = 1.0
	var ch_ratio_pb: float = 1.0
	var pb_t_item: int = 0
	match kind:
		"storage", "treasure":
			max_g = 0.65
		"pill":
			max_g = 0.65 if is_max_uses else 0.0
		"artifact_blueprint":
			var grade: int = maxi(0, int(item.get("grade", 0)))
			var el_bp: String = str(item.get("element", ""))
			if el_bp == "" and gd != null:
				el_bp = str(gd.named_item(str(item.get("template", ""))).get("element", ""))
			var fit_bp: float = 0.50 if el_bp == "" else 1.0
			max_g = clampf(0.35 + 0.25 * float(grade) + 0.25 * fit_bp, 0.0, 1.0)
			var ref_cfg: Dictionary = (
				gd.file("crafting_refining") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_refining")) else {}
			)
			var mt_arr: Array = ref_cfg.get("blueprint_min_tier", [0, 0, 1, 2]) as Array if ref_cfg.get("blueprint_min_tier", null) is Array else [0, 0, 1, 2]
			disc_min_r = (int(mt_arr[clampi(grade, 0, mt_arr.size() - 1)]) if not mt_arr.is_empty() else 0) - 1
		"talisman_pattern":
			var is_pb_p: bool = bool(item.get("is_phu_bao_pattern", false))
			var rar_tp: int = ItemRarity.of(gd, item) if gd != null else int(item.get("rarity", 2))
			var el_tp: String = str(item.get("element", ""))
			if not is_pb_p and el_tp == "" and gd != null:
				el_tp = str(Talismans.def_of(gd, str(item.get("template_id", item.get("template", "")))).get("element", ""))
			var fit_tp: float = 0.50 if el_tp == "" else 1.0
			max_g = clampf(0.35 + 0.25 * float(maxi(0, rar_tp - 3)) + 0.25 * fit_tp, 0.0, 1.0)
			if is_pb_p:
				var t_cfg: Dictionary = gd.file("crafting_talismans") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_talismans")) else {}
				var pb_cfg: Dictionary = t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
				disc_min_r = maxi(int(pb_cfg.get("min_realm", 2)), int(item.get("tier_hint", 2)))
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				pb_t_item = int(item.get("tier", 0))
				disc_min_r = pb_t_item - 2
				disc_max_r = pb_t_item
				var ch: int = int(item.get("charges", 0))
				if ch >= 1:
					var el_pb: String = str(item.get("sealed_element", item.get("element", "")))
					em_hi_pb = 0.0 if el_pb == "" else 1.0
					ch_ratio_pb = float(ch) / float(maxi(1, int(item.get("max_charges", 3))))
					max_g = clampf(0.35 + 0.35 * float(mini(2, maxi(0, pb_t_item))) + 0.20 * em_hi_pb + 0.10 * ch_ratio_pb, 0.0, 1.0)
				else:
					max_g = 0.0
			else:
				max_g = 0.0
		"cong_phap":
			var cp_t: int = int(item.get("tier", 0))
			disc_min_r = cp_t - 1
			var cp_names: Variant = item.get("names", null)
			var fit_cp: float = 0.50 if (not (cp_names is Array) or (cp_names as Array).is_empty()) else 1.0
			max_g = clampf(0.45 + 0.35 * float(maxi(0, cp_t) + 1) + 0.20 * fit_cp, 0.0, 1.0)
		"beast_egg":
			disc_min_r = int(item.get("realm_index", 0))
			var rar_be: int = int(item.get("rarity", 1))
			var fit_be: float = 0.50 if str(item.get("element", "")) == "" else 1.0
			var rt_be: float = clampf(float(rar_be - 2) / 3.0, 0.0, 1.0)
			var g_comp_be: float = clampf(0.30 + 0.30 * rt_be + 0.30 * fit_be, 0.0, 1.0)
			var g_gift_be: float = (
				clampf(0.45 + 0.15 * fit_be + 0.10 * float(maxi(0, rar_be - 2)), 0.40, 0.85)
				if (rar_be >= 2 and not is_prov_clamped)
				else 0.0
			)
			max_g = maxf(g_comp_be, g_gift_be)
		"insect_brood":
			var bt_ib: int = int(item.get("tier", 0))
			disc_min_r = bt_ib
			var fit_ib: float = 0.50 if str(item.get("element", "")) == "" else 1.0
			max_g = clampf(0.30 + 0.30 * clampf(float(bt_ib) / 4.0, 0.0, 1.0) + 0.30 * fit_ib, 0.0, 1.0)
		"diagram_manual":
			max_g = 1.0
	var lot_max_v: int = mini(
		max_possible_v_npc, v_npc_upper(v_app, max_fodder_mult, upgrade_cap, eval_half, max_g, is_prov_clamped, prov_cap)
	)
	var v_base_hi: int = v_npc_upper(v_app, fodder_base, upgrade_cap, eval_half, max_g, is_prov_clamped, prov_cap)
	var v_fodder_base: int = (
		0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * (prov_cap if is_prov_clamped else minf(upgrade_cap, fodder_base)))))
	)
	var v_fodder_hi: int = (
		0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * (prov_cap if is_prov_clamped else minf(upgrade_cap, max_fodder_mult)))))
	)
	var pb_v_by_realm := PackedInt32Array()
	if kind == "talisman" and max_g > 0.0 and not is_prov_clamped:
		pb_v_by_realm.resize(6)
		for r_i in 6:
			if r_i <= pb_t_item and r_i >= pb_t_item - 2:
				var g_r: float = clampf(0.35 + 0.35 * float(mini(2, pb_t_item - r_i)) + 0.20 * em_hi_pb + 0.10 * ch_ratio_pb, 0.0, 1.0)
				pb_v_by_realm[r_i] = v_npc_upper(v_app, max_fodder_mult, upgrade_cap, eval_half, g_r, false, prov_cap)
			else:
				pb_v_by_realm[r_i] = v_fodder_hi
	return {
		"max_g": max_g,
		"lot_max_v_npc": lot_max_v,
		"v_base_hi": v_base_hi,
		"v_fodder_base": v_fodder_base,
		"v_fodder_hi": v_fodder_hi,
		"disc_min_r": disc_min_r,
		"disc_max_r": disc_max_r,
		"accept_refiner": accept_refiner,
		"pb_v_by_realm": pb_v_by_realm,
	}


## Computes the exact upper bound on `g_eval` across Great-Seat artifact visitors using `eval_cache`.
static func max_artifact_g_eval(
	eval_cache: Dictionary, item_id: String, is_gs: bool, art_tier: int, eval_by_item: Variant = null
) -> float:
	var max_g: float = 0.80 if (is_gs and art_tier >= 4) else 0.70
	if not eval_cache.is_empty():
		if eval_by_item is Dictionary:
			var nids_v: Variant = (eval_by_item as Dictionary).get(item_id, null)
			if nids_v is PackedStringArray or nids_v is Array:
				for raw_nid in nids_v:
					var ev_i: Variant = eval_cache.get((raw_nid if raw_nid is String else str(raw_nid)) + "|" + item_id, null)
					if ev_i is Dictionary:
						var gv_i: float = float((ev_i as Dictionary).get("g_eval", 0.0))
						if gv_i > max_g:
							max_g = gv_i
		else:
			var suf: String = "|" + item_id
			for raw_k in eval_cache:
				var ks: String = raw_k if raw_k is String else str(raw_k)
				if ks.ends_with(suf):
					var ev: Variant = eval_cache[raw_k]
					if ev is Dictionary:
						var gv: float = float((ev as Dictionary).get("g_eval", 0.0))
						if gv > max_g:
							max_g = gv
	return minf(1.0, max_g)


## Initializes `(top_wtps, kth, cap_nids, cap_full, worst_cap_nid)` for Great-Seat artifact tie-break skipping.
static func init_art_vis_state(entries: Array, k_max: int, max_art_v: int) -> Array:
	var top_wtps: Array[int] = []
	var cap_nids: Array[String] = []
	for e_va in entries:
		var ea: Dictionary = e_va as Dictionary
		var wa: int = int(ea.wtp_eff)
		top_wtps.append(wa)
		if wa == max_art_v:
			cap_nids.append(str(ea.npc_id))
	if top_wtps.size() > 1:
		top_wtps.sort()
	if top_wtps.size() > k_max:
		top_wtps = top_wtps.slice(top_wtps.size() - k_max)
	var kth: int = top_wtps[0] if top_wtps.size() == k_max else -1
	if cap_nids.size() > 1:
		cap_nids.sort()
	if cap_nids.size() > k_max:
		cap_nids.resize(k_max)
	var cap_full: bool = cap_nids.size() >= k_max
	return [top_wtps, kth, cap_nids, cap_full, cap_nids[k_max - 1] if cap_full else ""]


## Updates `cap_nids` / `cap_full` / `worst_cap_nid` when a visitor enters at `wtp_eff == max_art_v`.
static func push_cap_nid(st: Array, nid: String, k_max: int) -> void:
	var cap_nids: Array[String] = st[2] as Array[String]
	cap_nids.append(nid)
	if cap_nids.size() > 1:
		cap_nids.sort()
	if cap_nids.size() > k_max:
		cap_nids.resize(k_max)
	var cap_full: bool = cap_nids.size() >= k_max
	st[3] = cap_full
	if cap_full:
		st[4] = cap_nids[k_max - 1]
