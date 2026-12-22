class_name TiesFast
extends RefCounted
## Cached config, zero-alloc view helpers, and hot-path eviction/formatting utilities
## for NPC Relationships (`ties.gd`). Zero circular references to `Ties`, zero `db._*`
## accesses, and zero mutations to `GameData` or `WorldDB` records.

const FILE := "npc_relationships"
const TABLE := "ties"
const NOTABLE_RANKS := {
	"truong_lao": true,
	"tong_chu": true,
	"thai_thuong": true,
	"retired_head": true,
	"khach_khanh": true,
}
const PINNED_SET := {
	"kin": true,
	"su_do": true,
	"ket_nghia": true,
	"dao_lu": true,
	"companion": true,
}
const MAJOR_PARTS := {
	"dao_lu": true,
	"ket_nghia": true,
	"su_do": true,
	"kin": true,
	"feud": true,
}
const KNOWN_END_REASONS := {
	"avenged": true,
	"slain": true,
	"target_died": true,
	"holder_died": true,
	"partner_died": true,
	"died": true,
	"natural_death": true,
	"faded": true,
	"replaced": true,
	"cancelled": true,
	"evicted": true,
	"betrayed": true,
	"repaid": true,
	"called_in": true,
	"parted": true,
	"divine_clear": true,
	"expelled": true,
	"dissolved": true,
}
const BIO_VISIBLE_END_REASONS := {
	"avenged": true,
	"slain": true,
	"target_died": true,
	"holder_died": true,
	"partner_died": true,
	"died": true,
	"natural_death": true,
	"betrayed": true,
	"parted": true,
	"divorced": true,
}

## Slot indices for unpacked config entries returned by [method cfg_entry].
const CE_CFG := 0
const CE_R_FRIEND := 1
const CE_R_RIVAL := 2
const CE_R_ENMITY := 3
const CE_R_DEBT := 4
const CE_CAP_ORD := 5
const CE_CAP_NOT := 6
const CE_RES_ORD := 7
const CE_RES_NOT := 8
const CE_ORD_IS_MIN := 9
const CE_WR := 10
const CE_REG_WR := 11
const CE_RATES := 12

const _MAX_GD_CACHE := 16
const _MAX_DB_CACHE := 16

static var _evictor_reg: bool = false
static var _cfg_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_entry: Array = []
static var _last_wr: WeakRef = null
static var _met_cache: Dictionary = {}


static func _ensure_evictor() -> void:
	if not _evictor_reg:
		_evictor_reg = true
		WorldDB.register_cache_evictor(&"TiesFast", Callable(TiesFast, "evict_db_cache"))


## Evicts per-[WorldDB] cached state for [param db_id] (or all caches when `== 0`).
static func evict_db_cache(db_id: int = 0) -> void:
	if db_id == 0:
		_met_cache.clear()
		_cfg_cache.clear()
		_last_gd_id = 0
		_last_entry = []
		_last_wr = null
		return
	_met_cache.erase(db_id)


static func _prune_cfg_cache() -> void:
	if _cfg_cache.size() < _MAX_GD_CACHE:
		return
	var dead: Array = []
	for k in _cfg_cache:
		var ev: Variant = _cfg_cache[k]
		if not (ev is Array):
			dead.append(k)
		else:
			var wr: Variant = (ev as Array)[CE_WR]
			if not (wr is WeakRef) or (wr as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		if int(k) == _last_gd_id:
			_last_gd_id = 0
			_last_entry = []
			_last_wr = null
		_cfg_cache.erase(k)
	if _cfg_cache.size() >= _MAX_GD_CACHE:
		_cfg_cache.clear()
		_last_gd_id = 0
		_last_entry = []
		_last_wr = null


static func _prune_met_cache() -> void:
	if _met_cache.size() < _MAX_DB_CACHE:
		return
	var dead: Array = []
	for k in _met_cache:
		var ev: Variant = _met_cache[k]
		if not (ev is Array):
			dead.append(k)
		else:
			var wr: Variant = (ev as Array)[0]
			if not (wr is WeakRef) or (wr as WeakRef).get_ref() == null:
				dead.append(k)
	for k in dead:
		_met_cache.erase(k)
	if _met_cache.size() >= _MAX_DB_CACHE:
		_met_cache.clear()


static func _pack_cfg_entry(gd: GameData, raw: Dictionary, cache_frozen: bool) -> Array:
	var rates_v: Variant = raw.get("rate", null)
	var res_v: Variant = raw.get("soft_reserve", null)
	var valid_shape: bool = (
		not raw.is_empty()
		and rates_v is Dictionary
		and res_v is Dictionary
		and raw.has("cap_ordinary")
		and raw.has("cap_notable")
	)
	var rates: Dictionary = rates_v as Dictionary if rates_v is Dictionary else {}
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {}
	var r_fr: int = int(rates.get("friend", 0))
	var r_rv: int = int(rates.get("rival", 0))
	var r_en: int = int(rates.get("enmity", 0))
	var r_db: int = int(rates.get("debt", 0))
	var cap_ord: int = int(raw.get("cap_ordinary", 0))
	var cap_not: int = int(raw.get("cap_notable", 0))
	var res_ord: int = int(res.get("ordinary", 0))
	var res_not: int = int(res.get("notable", 0))
	var ord_is_min: bool = valid_shape and res_ord <= res_not and cap_ord <= cap_not
	var wr: WeakRef = weakref(gd) if cache_frozen and valid_shape else null
	var rw: WeakRef = weakref(gd.registry) if cache_frozen and valid_shape and gd.registry != null else null
	var entry: Array = [
		raw, r_fr, r_rv, r_en, r_db, cap_ord, cap_not, res_ord, res_not, ord_is_min, wr, rw, rates
	]
	if cache_frozen and valid_shape and rw != null:
		var gid: int = gd.get_instance_id()
		_ensure_evictor()
		_prune_cfg_cache()
		_cfg_cache[gid] = entry
		_last_gd_id = gid
		_last_entry = entry
		_last_wr = wr
	return entry


## Returns an unpacked config entry array indexed by `CE_*`. Frozen [GameData] instances hit the
## WeakRef-keyed cache (with 1-slot MRU); unfrozen fixtures always re-read and unpack fresh so
## in-place mutations or file erasures take effect immediately.
static func cfg_entry(gd: GameData) -> Array:
	if gd == null:
		var empty_d: Dictionary = {}
		return [empty_d, 0, 0, 0, 0, 0, 0, 0, 0, false, null, null, empty_d]
	if gd.is_frozen():
		var gid: int = gd.get_instance_id()
		var reg: DataRegistry = gd.registry
		if reg != null and gid == _last_gd_id and _last_wr != null and is_same(_last_wr.get_ref(), gd):
			var lrw: WeakRef = _last_entry[CE_REG_WR] as WeakRef
			if lrw != null and is_same(lrw.get_ref(), reg):
				return _last_entry
		var hit: Variant = _cfg_cache.get(gid, null)
		if reg != null and hit is Array:
			var ea: Array = hit as Array
			var wr: WeakRef = ea[CE_WR] as WeakRef
			var rw: WeakRef = ea[CE_REG_WR] as WeakRef
			if wr != null and is_same(wr.get_ref(), gd) and rw != null and is_same(rw.get_ref(), reg):
				_last_gd_id = gid
				_last_entry = ea
				_last_wr = wr
				return ea
		return _pack_cfg_entry(gd, gd.file(FILE), true)
	return _pack_cfg_entry(gd, gd.file(FILE), false)


## Returns the raw `npc_relationships` data Dictionary, served from the WeakRef-keyed cache when
## [param gd] is frozen and read live from `gd.file(FILE)` when [param gd] is unfrozen.
static func cfg(gd: GameData) -> Dictionary:
	return cfg_entry(gd)[CE_CFG] as Dictionary


## Unpacks an arbitrary `npc_relationships`-shaped Dictionary into a `CE_*` entry without caching.
static func pack_raw_cfg(raw: Dictionary) -> Array:
	var rates_v: Variant = raw.get("rate", null)
	var res_v: Variant = raw.get("soft_reserve", null)
	var valid_shape: bool = (
		not raw.is_empty()
		and rates_v is Dictionary
		and res_v is Dictionary
		and raw.has("cap_ordinary")
		and raw.has("cap_notable")
	)
	var rates: Dictionary = rates_v as Dictionary if rates_v is Dictionary else {}
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {}
	var cap_ord: int = int(raw.get("cap_ordinary", 0))
	var cap_not: int = int(raw.get("cap_notable", 0))
	var res_ord: int = int(res.get("ordinary", 0))
	var res_not: int = int(res.get("notable", 0))
	return [
		raw,
		int(rates.get("friend", 0)),
		int(rates.get("rival", 0)),
		int(rates.get("enmity", 0)),
		int(rates.get("debt", 0)),
		cap_ord,
		cap_not,
		res_ord,
		res_not,
		valid_shape and res_ord <= res_not and cap_ord <= cap_not,
		null,
		null,
		rates,
	]


## True iff [param v] is a non-empty [Dictionary].
static func nonempty_dict(v: Variant) -> bool:
	return v is Dictionary and not (v as Dictionary).is_empty()


## Formula B using an already-unpacked fade [param rate] (zero config dict lookup).
static func s_now_rate(rate: int, part: Dictionary, season: int) -> int:
	if part.is_empty():
		return 0
	var sv: int = int(part.get("s", 0))
	var dt: int = season - int(part.get("set", season))
	return maxi(0, sv) if dt <= 0 else maxi(0, sv - rate * dt)


## Formula B matching `s_now(c, rate_key, part, season)` with fast skip when `season <= set`.
static func s_now(c: Dictionary, rate_key: String, part: Dictionary, season: int) -> int:
	if part.is_empty():
		return 0
	var sv: int = int(part.get("s", 0))
	var dt: int = season - int(part.get("set", season))
	if dt <= 0:
		return maxi(0, sv)
	return maxi(0, sv - int((c["rate"] as Dictionary)[rate_key]) * dt)


## Current strength (hundredths) of the soft kind held by [param holder] using [param c].
static func soft_s(c: Dictionary, rec: Dictionary, holder: String, season: int) -> int:
	var sv: Variant = rec.get("soft", null)
	if not (sv is Dictionary) or (sv as Dictionary).is_empty():
		return 0
	var soft: Dictionary = sv as Dictionary
	var sk_v: Variant = soft["kind"]
	var sk: String = sk_v as String if sk_v is String else str(sk_v)
	if sk != "enmity":
		return s_now(c, sk, soft, season)
	var dv: Variant = soft.get("dir", null)
	if not (dv is Dictionary):
		return 0
	var pv: Variant = (dv as Dictionary).get(holder, null)
	return s_now(c, "enmity", pv as Dictionary, season) if pv is Dictionary else 0


## Record-level soft strength (larger direction, hundredths) using [param c].
static func soft_level(c: Dictionary, rec: Dictionary, season: int) -> int:
	var sv: Variant = rec.get("soft", null)
	if not (sv is Dictionary) or (sv as Dictionary).is_empty():
		return 0
	var soft: Dictionary = sv as Dictionary
	var sk_v: Variant = soft["kind"]
	var sk: String = sk_v as String if sk_v is String else str(sk_v)
	if sk != "enmity":
		return s_now(c, sk, soft, season)
	var dv: Variant = soft.get("dir", null)
	if not (dv is Dictionary) or (dv as Dictionary).is_empty():
		return 0
	var dd: Dictionary = dv as Dictionary
	var av: Variant = rec["a"]
	var bv: Variant = rec["b"]
	var pa: Variant = dd.get(av as String if av is String else str(av), null)
	var pb: Variant = dd.get(bv as String if bv is String else str(bv), null)
	var sa: int = s_now(c, "enmity", pa as Dictionary, season) if pa is Dictionary else 0
	var sb: int = s_now(c, "enmity", pb as Dictionary, season) if pb is Dictionary else 0
	return maxi(sa, sb)


## Record-level soft strength using pre-unpacked fade rates from a `CE_*` entry.
static func soft_level_ce(ce: Array, rec: Dictionary, season: int) -> int:
	var sv: Variant = rec.get("soft", null)
	if not (sv is Dictionary) or (sv as Dictionary).is_empty():
		return 0
	var soft: Dictionary = sv as Dictionary
	var sk_v: Variant = soft["kind"]
	var sk: String = sk_v as String if sk_v is String else str(sk_v)
	if sk != "enmity":
		var rate: int = (
			int(ce[CE_R_FRIEND])
			if sk == "friend"
			else (int(ce[CE_R_RIVAL]) if sk == "rival" else int((ce[CE_RATES] as Dictionary)[sk]))
		)
		return s_now_rate(rate, soft, season)
	var dv: Variant = soft.get("dir", null)
	if not (dv is Dictionary) or (dv as Dictionary).is_empty():
		return 0
	var dd: Dictionary = dv as Dictionary
	var r_en: int = int(ce[CE_R_ENMITY])
	var av: Variant = rec["a"]
	var bv: Variant = rec["b"]
	var pa: Variant = dd.get(av as String if av is String else str(av), null)
	var pb: Variant = dd.get(bv as String if bv is String else str(bv), null)
	var sa: int = s_now_rate(r_en, pa as Dictionary, season) if pa is Dictionary else 0
	var sb: int = s_now_rate(r_en, pb as Dictionary, season) if pb is Dictionary else 0
	return maxi(sa, sb)


## Current debt strength (hundredths), 0 when absent or faded.
static func debt_s(c: Dictionary, rec: Dictionary, season: int) -> int:
	var dv: Variant = rec.get("debt", null)
	return s_now(c, "debt", dv as Dictionary, season) if (dv is Dictionary and not (dv as Dictionary).is_empty()) else 0


## Eviction strength (max of record-level soft strength and debt strength) with unpacked rates.
static func evict_s_ce(ce: Array, rec: Dictionary, season: int) -> int:
	var sl: int = soft_level_ce(ce, rec, season)
	var dv: Variant = rec.get("debt", null)
	if not (dv is Dictionary) or (dv as Dictionary).is_empty():
		return sl
	return maxi(sl, s_now_rate(int(ce[CE_R_DEBT]), dv as Dictionary, season))


## Whether [param rec] counts as pinned for caps and eviction (pin, feud, or non-empty favour).
static func is_pinned(rec: Dictionary) -> bool:
	var pv: Variant = rec.get("pin", null)
	if pv is Dictionary and not (pv as Dictionary).is_empty():
		return true
	var fv: Variant = rec.get("feud", null)
	if fv is Dictionary and not (fv as Dictionary).is_empty():
		return true
	var fav: Variant = rec.get("favour", "")
	return (fav as String != "") if fav is String else (str(fav) != "")


## Latest `set` season across soft and debt parts of [param rec], or `-1` when absent.
static func set_of(rec: Dictionary) -> int:
	var s: int = -1
	var sv: Variant = rec.get("soft", null)
	if sv is Dictionary and not (sv as Dictionary).is_empty():
		var soft: Dictionary = sv as Dictionary
		var sk_v: Variant = soft["kind"]
		var sk: String = sk_v as String if sk_v is String else str(sk_v)
		if sk == "enmity":
			var dv: Variant = soft.get("dir", null)
			if dv is Dictionary:
				var dd: Dictionary = dv as Dictionary
				for h in dd:
					var hv: Variant = dd[h]
					if hv is Dictionary:
						s = maxi(s, int((hv as Dictionary).get("set", -1)))
		else:
			s = int(soft.get("set", -1))
	var debt_v: Variant = rec.get("debt", null)
	if debt_v is Dictionary and not (debt_v as Dictionary).is_empty():
		s = maxi(s, int((debt_v as Dictionary).get("set", -1)))
	return s


## Returns the endpoint id on [param rec] opposite [param pid].
static func other_of(rec: Dictionary, pid: String) -> String:
	var av: Variant = rec["a"]
	var a_s: String = av as String if av is String else str(av)
	if a_s == pid:
		var bv: Variant = rec["b"]
		return bv as String if bv is String else str(bv)
	return a_s


## Eviction candidate comparator: weakest strength, older set season, lower partner id.
static func cmp_evict(x: Array, y: Array) -> bool:
	var x0: int = int(x[0])
	var y0: int = int(y[0])
	if x0 != y0:
		return x0 < y0
	var x1: int = int(x[1])
	var y1: int = int(y[1])
	if x1 != y1:
		return x1 < y1
	return str(x[2]) < str(y[2])


static func _is_outside_cap_for(rec: Dictionary, pid: String) -> bool:
	var v: Variant = rec.get("outside_cap", "")
	return (v as String == pid) if v is String else (str(v) == pid)


static func _met_set_has(db: WorldDB, pl_id: String, ml: Array, n: int, pid: String) -> bool:
	var db_id: int = db.get_instance_id()
	var hit: Variant = _met_cache.get(db_id, null)
	if hit is Array:
		var st: Array = hit as Array
		var wr: WeakRef = st[0] as WeakRef
		if (
			wr != null
			and is_same(wr.get_ref(), db)
			and (st[1] as String) == pl_id
			and is_same(st[2], ml)
			and int(st[3]) == n
			and (st[4] as Array) == ml
		):
			return (st[5] as Dictionary).has(pid)
	var mset: Dictionary = {}
	for item in ml:
		mset[item] = true
	_ensure_evictor()
	_prune_met_cache()
	_met_cache[db_id] = [weakref(db), pl_id, ml, n, ml.duplicate(), mset]
	return mset.has(pid)


## Rule 6 notability check reading directly from [param people_tbl] (zero `sync_age_slot` overhead)
## with a WeakRef-keyed set cache for large player `met_list` arrays (> 16 entries).
static func notable_tbl(db: WorldDB, people_tbl: Dictionary, pid: String) -> bool:
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return false
	var p: Dictionary = pv as Dictionary
	if p.is_empty():
		return false
	if bool(p.get("is_player", false)) or int(p.get("realm_index", 0)) >= 3:
		return true
	var ckv: Variant = p.get("cast_key", "")
	if (ckv as String != "") if ckv is String else (str(ckv) != ""):
		return true
	var srv: Variant = p.get("sect_rank", "")
	if NOTABLE_RANKS.has(srv as String if srv is String else str(srv)):
		return true
	var arv: Variant = p.get("authored_rank", "")
	if NOTABLE_RANKS.has(arv as String if arv is String else str(arv)):
		return true
	var pl_id: String = db.player_id()
	if pl_id == "":
		return false
	var pl_v: Variant = people_tbl.get(pl_id, null)
	if not (pl_v is Dictionary):
		return false
	var ml_v: Variant = (pl_v as Dictionary).get("met_list", null)
	if not (ml_v is Array):
		return false
	var ml: Array = ml_v as Array
	var n: int = ml.size()
	if n == 0:
		return false
	if n <= 16:
		return ml.has(pid)
	return _met_set_has(db, pl_id, ml, n, pid)


## Rule 5 soft-only limit using an unpacked `CE_*` entry.
static func soft_limit_from_ce(ce: Array, is_not: bool, pinned: int) -> int:
	var res_v: int = int(ce[CE_RES_NOT] if is_not else ce[CE_RES_ORD])
	var cap_v: int = int(ce[CE_CAP_NOT] if is_not else ce[CE_CAP_ORD])
	return maxi(res_v, cap_v - pinned)


## Rule 5 soft-only limit reading directly from `table_view` and `tie_index_view`.
static func soft_limit_fast(gd: GameData, db: WorldDB, pid: String) -> int:
	if not db.is_tie_index_ready():
		db.tie_pair_view()
	var pinned: int = 0
	var b_v: Variant = db.tie_index_view().get(pid, null)
	if b_v is Dictionary:
		var ties_tbl: Dictionary = db.table_view(TABLE)
		for rid in b_v as Dictionary:
			var r_v: Variant = ties_tbl.get(rid, null)
			if r_v is Dictionary and is_pinned(r_v as Dictionary):
				pinned += 1
	return soft_limit_from_ce(cfg_entry(gd), notable_tbl(db, db.table_view("people"), pid), pinned)


## Soft-only records counting on [param pid]'s side, read directly from `table_view` and `tie_index_view`.
static func soft_only_fast(db: WorldDB, pid: String) -> Array:
	var out: Array = []
	if not db.is_tie_index_ready():
		db.tie_pair_view()
	var b_v: Variant = db.tie_index_view().get(pid, null)
	if b_v is Dictionary:
		var ties_tbl: Dictionary = db.table_view(TABLE)
		for rid in b_v as Dictionary:
			var r_v: Variant = ties_tbl.get(rid, null)
			if r_v is Dictionary:
				var r: Dictionary = r_v as Dictionary
				if not is_pinned(r) and not _is_outside_cap_for(r, pid):
					out.append(r)
	return out


## Rule 7 eviction query using hoisted views and unpacked config entry; skips `notable_tbl` and
## candidate allocations whenever ordinary bounds already guarantee a free slot, and skips sorting
## for `need == 1` or when fewer than `need` records are strictly weaker than [param entry_s].
static func room_fast(
	ce: Array,
	db: WorldDB,
	ties_tbl: Dictionary,
	people_tbl: Dictionary,
	tie_ix: Dictionary,
	pid: String,
	entry_s: int,
	season: int
) -> Variant:
	var b_v: Variant = tie_ix.get(pid, null)
	if not (b_v is Dictionary):
		return []
	var b: Dictionary = b_v as Dictionary
	var res_ord: int = int(ce[CE_RES_ORD])
	var cap_ord: int = int(ce[CE_CAP_ORD])
	var ord_is_min: bool = bool(ce[CE_ORD_IS_MIN])
	if ord_is_min and b.size() < res_ord:
		return []
	var pinned: int = 0
	var mine_n: int = 0
	for rid in b:
		var rv: Variant = ties_tbl.get(rid, null)
		if not (rv is Dictionary):
			continue
		var r: Dictionary = rv as Dictionary
		if is_pinned(r):
			pinned += 1
		elif not _is_outside_cap_for(r, pid):
			mine_n += 1
	if ord_is_min and (mine_n < res_ord or mine_n + pinned < cap_ord):
		return []
	var is_not: bool = notable_tbl(db, people_tbl, pid)
	var need: int = mine_n - (soft_limit_from_ce(ce, is_not, pinned) - 1)
	if need <= 0:
		return []
	if need == 1:
		var found: bool = false
		var best_es: int = entry_s
		var best_set: int = 0
		var best_other: String = ""
		var best_rec: Dictionary = {}
		for rid in b:
			var rv: Variant = ties_tbl.get(rid, null)
			if not (rv is Dictionary):
				continue
			var r: Dictionary = rv as Dictionary
			if is_pinned(r) or _is_outside_cap_for(r, pid):
				continue
			var es: int = evict_s_ce(ce, r, season)
			if es >= entry_s:
				continue
			if not found or es < best_es:
				found = true
				best_es = es
				best_set = set_of(r)
				best_other = other_of(r, pid)
				best_rec = r
			elif es == best_es:
				var rs: int = set_of(r)
				if rs < best_set:
					best_set = rs
					best_other = other_of(r, pid)
					best_rec = r
				elif rs == best_set:
					var ro: String = other_of(r, pid)
					if ro < best_other:
						best_other = ro
						best_rec = r
		return [best_rec] if found else null
	var below: Array = []
	var rem: int = mine_n
	for rid in b:
		var rv: Variant = ties_tbl.get(rid, null)
		if not (rv is Dictionary):
			continue
		var r: Dictionary = rv as Dictionary
		if is_pinned(r) or _is_outside_cap_for(r, pid):
			continue
		rem -= 1
		var es: int = evict_s_ce(ce, r, season)
		if es < entry_s:
			below.append([es, set_of(r), other_of(r, pid), r])
		elif below.size() + rem < need:
			return null
	if below.size() < need:
		return null
	if below.size() > 1:
		below.sort_custom(cmp_evict)
	var out: Array = []
	out.resize(need)
	for i in need:
		out[i] = (below[i] as Array)[3]
	return out


## Computes the deduplicated eviction list (in `a` then `b` order) for adding a new soft-only
## record of strength [param entry_s] between [param a] and [param b]. Returns `null` if room
## cannot be made, `[]` when free slots exist, or the ordered record dictionaries to evict.
static func collect_evict_pair(
	ce: Array,
	db: WorldDB,
	ties_tbl: Dictionary,
	people_tbl: Dictionary,
	tie_ix: Dictionary,
	a: String,
	b: String,
	entry_s: int,
	season: int,
	outside_cap_b: bool = false
) -> Variant:
	var ra_v: Variant = room_fast(ce, db, ties_tbl, people_tbl, tie_ix, a, entry_s, season)
	if ra_v == null:
		return null
	var ra: Array = ra_v as Array
	if outside_cap_b:
		return ra
	var rb_v: Variant = room_fast(ce, db, ties_tbl, people_tbl, tie_ix, b, entry_s, season)
	if rb_v == null:
		return null
	var rb: Array = rb_v as Array
	if rb.is_empty():
		return ra
	if ra.is_empty():
		return rb
	var out: Array = []
	var seen: Dictionary = {}
	for r_v in ra:
		var r: Dictionary = r_v as Dictionary
		var sid: String = str(r["id"])
		seen[sid] = true
		out.append(r)
	for r_v in rb:
		var r: Dictionary = r_v as Dictionary
		var sid: String = str(r["id"])
		if not seen.has(sid):
			seen[sid] = true
			out.append(r)
	return out


## Fast lowercase base part name extractor (skips `strip_edges`/`to_lower` for canonical names).
static func base_tie_part(part: String) -> String:
	var colon: int = part.find(":")
	var raw: String = part.substr(0, colon) if colon >= 0 else part
	if (
		PINNED_SET.has(raw)
		or raw == "friend"
		or raw == "rival"
		or raw == "enmity"
		or raw == "debt"
		or raw == "feud"
	):
		return raw
	return raw.strip_edges().to_lower()


## Fast canonical end-reason normalizer (skips `strip_edges`/`to_lower` for known reasons).
static func clean_end_reason(reason: String) -> String:
	return reason if KNOWN_END_REASONS.has(reason) else reason.strip_edges().to_lower()


## True iff [param clean_part] is one of the pinned tie kinds.
static func is_pinned_part(clean_part: String) -> bool:
	return PINNED_SET.has(clean_part)


## True iff [param clean_part] counts as a major tie part for biography visibility.
static func is_major_part(clean_part: String) -> bool:
	return MAJOR_PARTS.has(clean_part)


## True iff [param clean_reason] is eligible for biography visibility.
static func is_bio_visible_end_reason(clean_reason: String) -> bool:
	return BIO_VISIBLE_END_REASONS.has(clean_reason)


## Resolves a person's display name directly from [param people_tbl] (zero `sync_age_slot` overhead).
static func person_name_tbl(people_tbl: Dictionary, pid: String) -> String:
	var rv: Variant = people_tbl.get(pid, null)
	if not (rv is Dictionary):
		return pid
	var r: Dictionary = rv as Dictionary
	if r.is_empty():
		return pid
	var nv: Variant = r.get("name", pid)
	return nv as String if nv is String else str(nv)


## Returns the primary tie kind from pre-inspected record parts without wrapper allocations.
static func primary_tie_kind_parts(
	pin_v: Variant,
	has_pin: bool,
	has_feud: bool,
	soft_v: Variant,
	has_soft: bool,
	has_debt: bool
) -> String:
	if has_pin:
		var pin: Dictionary = pin_v as Dictionary
		if pin.has("dao_lu"):
			return "dao_lu"
		if pin.has("ket_nghia"):
			return "ket_nghia"
		if pin.has("su_do"):
			return "su_do"
		if pin.has("kin"):
			return "kin"
		if pin.has("companion"):
			return "companion"
	if has_feud:
		return "feud"
	if has_soft:
		var sk: String = str((soft_v as Dictionary).get("kind", "")).strip_edges().to_lower()
		if sk != "":
			return sk
	if has_debt:
		return "debt"
	return ""


## Returns an owned copy of [param v] suitable for event logs: empty Dictionaries yield `{}`,
## read-only Dictionaries are returned zero-copy, flat Dictionaries use shallow `duplicate(false)`,
## and nested Dictionaries fall back to `duplicate(true)`.
static func dup_owned_cause(v: Variant) -> Variant:
	if v is Dictionary:
		var d: Dictionary = v as Dictionary
		if d.is_empty():
			return {}
		if d.is_read_only():
			return d
		for k in d:
			if typeof(d[k]) >= TYPE_OBJECT:
				return d.duplicate(true)
		return d.duplicate(false)
	return v


## Record-level soft strength for a replacement check when [param cur_kind] and [param soft]/[param s_dir]
## were already unpacked by the caller.
static func soft_replace_level(
	ce: Array, rec: Dictionary, cur_kind: String, soft: Dictionary, s_dir: Dictionary, season: int
) -> int:
	if cur_kind == "enmity":
		if s_dir.is_empty():
			return 0
		var r_en: int = int(ce[CE_R_ENMITY])
		var pa_v: Variant = s_dir.get(str(rec["a"]), null)
		var pb_v: Variant = s_dir.get(str(rec["b"]), null)
		var sa: int = s_now_rate(r_en, pa_v as Dictionary, season) if pa_v is Dictionary else 0
		var sb: int = s_now_rate(r_en, pb_v as Dictionary, season) if pb_v is Dictionary else 0
		return maxi(sa, sb)
	var c_rate: int = (
		int(ce[CE_R_FRIEND])
		if cur_kind == "friend"
		else (int(ce[CE_R_RIVAL]) if cur_kind == "rival" else int((ce[CE_RATES] as Dictionary)[cur_kind]))
	)
	return s_now_rate(c_rate, soft, season)


## Collects and canonically sorts tie records in bucket [param b] that contain at least one faded part.
static func sweep_collect_hits(ce: Array, ties_tbl: Dictionary, b: Dictionary, season: int) -> Array:
	var r_en: int = int(ce[CE_R_ENMITY])
	var r_db: int = int(ce[CE_R_DEBT])
	var r_fr: int = int(ce[CE_R_FRIEND])
	var r_rv: int = int(ce[CE_R_RIVAL])
	var hit_recs: Array = []
	for rid in b:
		var rv: Variant = ties_tbl.get(rid, null)
		if not (rv is Dictionary):
			continue
		var rec: Dictionary = rv as Dictionary
		var has_fade: bool = false
		var sv: Variant = rec.get("soft", null)
		if nonempty_dict(sv):
			var soft: Dictionary = sv as Dictionary
			var sk: String = str(soft["kind"])
			if sk == "enmity":
				var dv: Variant = soft.get("dir", null)
				if dv is Dictionary:
					for h in dv as Dictionary:
						var hv: Variant = (dv as Dictionary)[h]
						if not (hv is Dictionary) or s_now_rate(r_en, hv as Dictionary, season) <= 0:
							has_fade = true
							break
			else:
				var rate: int = (
					r_fr if sk == "friend" else (r_rv if sk == "rival" else int((ce[CE_RATES] as Dictionary)[sk]))
				)
				if s_now_rate(rate, soft, season) <= 0:
					has_fade = true
		if not has_fade:
			var debt_v: Variant = rec.get("debt", null)
			if nonempty_dict(debt_v) and s_now_rate(r_db, debt_v as Dictionary, season) <= 0:
				has_fade = true
		if has_fade:
			hit_recs.append(rec)
	if hit_recs.size() > 1:
		var keyed: Array = []
		keyed.resize(hit_recs.size())
		for i in hit_recs.size():
			var r_k: Dictionary = hit_recs[i] as Dictionary
			var sid: String = str(r_k.get("id", ""))
			var sub: String = sid.substr(1) if sid.length() > 1 else ""
			keyed[i] = [int(sub) if sub.is_valid_int() else 0, sid, r_k]
		keyed.sort_custom(
			func(x: Array, y: Array) -> bool:
				return int(x[0]) < int(y[0]) if int(x[0]) != int(y[0]) else str(x[1]) < str(y[1])
		)
		for i in keyed.size():
			hit_recs[i] = (keyed[i] as Array)[2]
	return hit_recs


## Removes all faded soft/debt parts from [param rec] in place and returns `[[part_key, cause], ...]`.
static func sweep_rec_fade(ce: Array, rec: Dictionary, season: int) -> Array:
	var r_en: int = int(ce[CE_R_ENMITY])
	var r_db: int = int(ce[CE_R_DEBT])
	var sv2: Variant = rec.get("soft", null)
	var faded: Array = []
	if nonempty_dict(sv2):
		var soft: Dictionary = sv2 as Dictionary
		var sk: String = str(soft["kind"])
		if sk == "enmity":
			var dd2: Dictionary = soft.get("dir", {}) as Dictionary
			if dd2.size() == 1:
				var single_h: Variant = ""
				var single_v: Variant = null
				for h0 in dd2:
					single_h = h0
					single_v = dd2[h0]
				if not (single_v is Dictionary) or s_now_rate(r_en, single_v as Dictionary, season) <= 0:
					faded.append([
						"enmity:%s" % single_h,
						(single_v as Dictionary).get("cause", {}) if single_v is Dictionary else {},
					])
					dd2.erase(single_h)
					rec["soft"] = {}
			else:
				for h in dd2.keys():
					var hv2: Variant = dd2[h]
					if not (hv2 is Dictionary) or s_now_rate(r_en, hv2 as Dictionary, season) <= 0:
						faded.append([
							"enmity:%s" % h,
							(hv2 as Dictionary).get("cause", {}) if hv2 is Dictionary else {},
						])
						dd2.erase(h)
				if dd2.is_empty():
					rec["soft"] = {}
		else:
			var rate: int = (
				int(ce[CE_R_FRIEND])
				if sk == "friend"
				else (int(ce[CE_R_RIVAL]) if sk == "rival" else int((ce[CE_RATES] as Dictionary)[sk]))
			)
			if s_now_rate(rate, soft, season) <= 0:
				faded.append([sk, soft.get("cause", {})])
				rec["soft"] = {}
	var dv2: Variant = rec.get("debt", null)
	if nonempty_dict(dv2) and s_now_rate(r_db, dv2 as Dictionary, season) <= 0:
		faded.append(["debt", (dv2 as Dictionary).get("cause", {})])
		rec["debt"] = {}
	return faded


## Extracts `[causes, has_pin, pin_keys, had_dao_lu, has_feud, primary_tie_kind]` from [param rec]
## before `end_record` removes it from the DB.
static func collect_end_record_info(rec: Dictionary) -> Array:
	var causes: Array = []
	var feud_v: Variant = rec.get("feud", null)
	var has_feud_flag: bool = nonempty_dict(feud_v)
	if has_feud_flag:
		var feud_d: Dictionary = feud_v as Dictionary
		for h in feud_d:
			causes.append(dup_owned_cause((feud_d[h] as Dictionary).get("cause", {})))
	var soft_v: Variant = rec.get("soft", null)
	var has_soft: bool = nonempty_dict(soft_v)
	if has_soft:
		var soft: Dictionary = soft_v as Dictionary
		if str(soft["kind"]) == "enmity":
			var dir_v: Variant = soft.get("dir", null)
			if dir_v is Dictionary:
				var dir_d: Dictionary = dir_v as Dictionary
				for h in dir_d:
					causes.append(dup_owned_cause((dir_d[h] as Dictionary).get("cause", {})))
		else:
			causes.append(dup_owned_cause(soft.get("cause", {})))
	var debt_v: Variant = rec.get("debt", null)
	var has_debt: bool = nonempty_dict(debt_v)
	if has_debt:
		causes.append(dup_owned_cause((debt_v as Dictionary).get("cause", {})))
	var pin_v: Variant = rec.get("pin", null)
	var has_pin_flag: bool = nonempty_dict(pin_v)
	var pin_dict: Dictionary = pin_v as Dictionary if has_pin_flag else {}
	var had_dao_lu: bool = has_pin_flag and pin_dict.has("dao_lu")
	var pin_keys: Array = pin_dict.keys() if has_pin_flag else []
	var primary_tk: String = primary_tie_kind_parts(pin_v, has_pin_flag, has_feud_flag, soft_v, has_soft, has_debt)
	return [causes, has_pin_flag, pin_keys, had_dao_lu, has_feud_flag, primary_tk]
