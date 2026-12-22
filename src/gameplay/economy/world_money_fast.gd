class_name WorldMoneyFast
extends RefCounted

## Pure-GDScript S7a money hot-path accelerators and WeakRef-keyed structural caches for [WorldMoney].
## Preserves 100% bit-exact IEEE-754 parity and Formula H conservation with zero external `db._*` accesses.

const _MAX_DB_CACHE := 16
const _MAX_STR_CACHE := 4096
static var _EMPTY_ARR: Array = []
static var _EMPTY_DICT: Dictionary = {}
static var _EMPTY_F64 := PackedFloat64Array()
static var _EMPTY_I32 := PackedInt32Array()
static var _EMPTY_I64 := PackedInt64Array()
static var _EMPTY_U8 := PackedByteArray()

# WeakRef-keyed per-WorldDB / per-GameData caches (never leak freed DBs or stale IDs).
static var _mine_cache: Dictionary = {}
static var _site_cache: Dictionary = {}
static var _wf_hall_meta_cache: Dictionary = {}

# Pure holder-key string caches (bounded).
static var _pool_keys: Dictionary = {}
static var _stash_keys: Dictionary = {}
static var _sect_keys: Dictionary = {}

# Cached WorldSimCore capability flags keyed by WeakRef + instance_id.
static var _caps_ref: WeakRef = null
static var _caps_id: int = 0
static var _caps_money_cached: bool = false
static var _caps_money_world_cache: bool = false
static var _caps_sync_ag: bool = false
static var _caps_gather_old: bool = false
static var _caps_apply_miss: bool = false

# Reusable per-r5 tables and scratch buffers (refcount stays 1 outside native calls).
static var _r5_mi := PackedInt32Array()
static var _r5_fidx := PackedInt32Array()
static var _r5_cost := PackedFloat64Array()
static var _r5_inv_cost := PackedFloat64Array()
static var _r5_comm := PackedFloat64Array()
static var _r5_res := PackedFloat64Array()
static var _r5_res_mc := PackedFloat64Array()
static var _r5_full_bar := PackedFloat64Array()
static var _r5_full_bar_mc := PackedFloat64Array()
static var _r5_cost_mc := PackedFloat64Array()
static var _r5_cost_cap_mc := PackedFloat64Array()
static var _r5_cap := PackedFloat64Array()
static var _r5_inv_spt := PackedFloat64Array()
static var _r5_mult_slope := PackedFloat64Array()
static var _r5_cap_bar_mc := PackedFloat64Array()
static var _r5_cap_mult := PackedFloat64Array()
static var _r5_sspend := PackedFloat64Array()
static var _r5_cap_cnt := PackedInt32Array()
static var _r5_full_cnt := PackedInt32Array()
static var _r5_burned := PackedFloat64Array()

# Reusable bmix / price-index scratch for region basket cost evaluation.
static var _bmix_keys: Array = []
static var _bmix_vals := PackedFloat64Array()
static var _pi_buf := PackedFloat64Array()
static var _empty_cost := PackedFloat64Array()

# Reusable _all_v_own_shares scratch buffers.
static var _vos_sect_ids := PackedStringArray()
static var _vos_mi_sect := PackedStringArray()
static var _vos_mi_sidx := PackedInt32Array()
static var _vos_tot_m := PackedFloat64Array()
static var _vos_flat_ms := PackedFloat64Array()
static var _vos_ridx_to_mi := PackedInt32Array()

# Reusable _market_income region scratch buffers (eliminates per-region [dict, float] pairs).
static var _mi_rvc_dicts: Array = []
static var _mi_rvc_accs := PackedFloat64Array()

# Reusable native call request dictionaries (array slots reset immediately after call).
static var _money_req: Dictionary = {}
static var _money_world_req: Dictionary = {}
static var _flush_req: Dictionary = {}
static var _wc_s5_of_sect := PackedInt32Array()
static var _wc_r5_of_reg := PackedInt32Array()

# Transient single-season handoff values (cleared before WorldMoney.season returns).
static var _season_reg_to_mi: Dictionary = {}
static var _season_stip_by_sect: Variant = null


static func _prune_weak_cache(cache: Dictionary) -> void:
	if cache.size() < _MAX_DB_CACHE:
		return
	var stale: Array = []
	for k in cache:
		var ev: Variant = cache[k]
		if (
			not (ev is Dictionary)
			or not ((ev as Dictionary).get("ref", null) is WeakRef)
			or ((ev as Dictionary)["ref"] as WeakRef).get_ref() == null
		):
			stale.append(k)
	for k in stale:
		cache.erase(k)
	if cache.size() >= _MAX_DB_CACHE:
		cache.clear()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_mine_cache.erase(db_id)
	_site_cache.erase(db_id)


## Stores single-season handoff state (cleared via [method clear_season_scratch]).
static func set_season_reg_to_mi(reg_to_mi: Dictionary) -> void:
	_season_reg_to_mi = reg_to_mi


## Returns the single-season region-id to market-index map if populated.
static func get_season_reg_to_mi() -> Dictionary:
	return _season_reg_to_mi


## Stores single-season stipend totals map to avoid re-reading `m_stipends` in the same tick.
static func set_season_stip_by_sect(stip_by_sect: Dictionary) -> void:
	_season_stip_by_sect = stip_by_sect


## Returns single-season stipend totals map if populated, otherwise `null`.
static func get_season_stip_by_sect() -> Variant:
	return _season_stip_by_sect


## Clears transient per-season handoff references so no WorldDB dictionaries are retained.
static func clear_season_scratch() -> void:
	_season_reg_to_mi = {}
	_season_stip_by_sect = null


## Returns memoized `"pool:" + sid` holder key (bounded cache).
static func pool_key(sid: String) -> String:
	var hit: Variant = _pool_keys.get(sid)
	if hit != null:
		return hit as String
	if _pool_keys.size() >= _MAX_STR_CACHE:
		_pool_keys.clear()
	var k: String = "pool:" + sid
	_pool_keys[sid] = k
	return k


## Returns memoized `"stash:" + sid` holder key (bounded cache).
static func stash_key(sid: String) -> String:
	var hit: Variant = _stash_keys.get(sid)
	if hit != null:
		return hit as String
	if _stash_keys.size() >= _MAX_STR_CACHE:
		_stash_keys.clear()
	var k: String = "stash:" + sid
	_stash_keys[sid] = k
	return k


## Returns memoized `"sect:" + sid` holder key (bounded cache).
static func sect_key(sid: String) -> String:
	var hit: Variant = _sect_keys.get(sid)
	if hit != null:
		return hit as String
	if _sect_keys.size() >= _MAX_STR_CACHE:
		_sect_keys.clear()
	var k: String = "sect:" + sid
	_sect_keys[sid] = k
	return k


## Returns shared empty read-only `Array` sentinel (never mutate).
static func empty_arr() -> Array:
	return _EMPTY_ARR


## Returns shared empty read-only `PackedFloat64Array` sentinel (never mutate).
static func empty_f64() -> PackedFloat64Array:
	return _EMPTY_F64


## Returns shared empty read-only `PackedInt32Array` sentinel (never mutate).
static func empty_i32() -> PackedInt32Array:
	return _EMPTY_I32


## Returns shared empty read-only `PackedByteArray` sentinel (never mutate).
static func empty_u8() -> PackedByteArray:
	return _EMPTY_U8


## Refreshes cached capability flags for [param core] with WeakRef + instance_id validation.
static func sync_native_caps(core: RefCounted) -> void:
	if core == null:
		_caps_ref = null
		_caps_id = 0
		_caps_money_cached = false
		_caps_money_world_cache = false
		_caps_sync_ag = false
		_caps_gather_old = false
		_caps_apply_miss = false
		return
	var cid: int = core.get_instance_id()
	if cid == _caps_id and _caps_ref != null and is_same(_caps_ref.get_ref(), core):
		return
	_caps_ref = weakref(core)
	_caps_id = cid
	_caps_money_cached = core.has_method(&"step_money_npcs_cached")
	_caps_money_world_cache = core.has_method(&"money_world_cache_sync_and_step")
	_caps_sync_ag = core.has_method(&"sync_agency_purses_from_s7")
	_caps_gather_old = core.has_method(&"gather_money_old_purses")
	_caps_apply_miss = core.has_method(&"apply_mission_payouts_and_sum")


## True when the last synced native core exposes `step_money_npcs_cached` and `flush_money_purses_cached`.
static func has_money_cached() -> bool:
	return _caps_money_cached


## True when the last synced native core exposes `money_world_cache_sync_and_step`.
static func has_money_world_cache() -> bool:
	return _caps_money_world_cache


## Builds reusable `[s5_of_sect, r5_of_reg]` remap arrays mapping `db`'s S2 indices to caller `sect_ids` / `reg_ids`.
## Returns empty sentinel `_EMPTY_I32` per dimension when exact 0..N-1 identity holds, or `[]` if S2 maps are missing.
static func build_mode2_remaps(
	db: WorldDB, sect_ids: PackedStringArray, reg_ids: PackedStringArray, n_realms: int
) -> Array:
	var n_sects: int = sect_ids.size()
	var n_regs: int = reg_ids.size()
	var s2_sid: Dictionary = db.s2_sid_to_idx_view()
	var s2_reg: Dictionary = db.s2_reg_to_idx_view()
	if (n_sects > 0 and s2_sid.is_empty()) or (n_regs > 0 and s2_reg.is_empty()):
		return _EMPTY_ARR
	var s5_map: PackedInt32Array = _EMPTY_I32
	if not s2_sid.is_empty():
		var max_si: int = -1
		for k in s2_sid:
			var iv: int = int(s2_sid[k])
			if iv > max_si:
				max_si = iv
		var is_id_s: bool = s2_sid.size() == n_sects and max_si == n_sects - 1
		if is_id_s:
			for si in n_sects:
				if int(s2_sid.get(sect_ids[si], -1)) != si:
					is_id_s = false
					break
		if not is_id_s and max_si >= 0:
			_wc_s5_of_sect.resize(max_si + 1)
			_wc_s5_of_sect.fill(0)
			for si in n_sects:
				var s2_v: Variant = s2_sid.get(sect_ids[si])
				if s2_v != null:
					var s2_i: int = int(s2_v)
					if s2_i >= 0 and s2_i <= max_si:
						_wc_s5_of_sect[s2_i] = si * n_realms + 1
			s5_map = _wc_s5_of_sect
	var r5_map: PackedInt32Array = _EMPTY_I32
	if not s2_reg.is_empty():
		var max_ri: int = -1
		for k in s2_reg:
			var rv: int = int(s2_reg[k])
			if rv > max_ri:
				max_ri = rv
		var is_id_r: bool = s2_reg.size() == n_regs and max_ri == n_regs - 1
		if is_id_r:
			for ri in n_regs:
				if int(s2_reg.get(reg_ids[ri], -1)) != ri:
					is_id_r = false
					break
		if not is_id_r and max_ri >= 0:
			_wc_r5_of_reg.resize(max_ri + 1)
			_wc_r5_of_reg.fill(-1)
			for ri in n_regs:
				var r2_v: Variant = s2_reg.get(reg_ids[ri])
				if r2_v != null:
					var r2_i: int = int(r2_v)
					if r2_i >= 0 and r2_i <= max_ri:
						_wc_r5_of_reg[r2_i] = ri * n_realms
			r5_map = _wc_r5_of_reg
	return [s5_map, r5_map]


## True when the last synced native core exposes `sync_agency_purses_from_s7`.
static func has_sync_ag() -> bool:
	return _caps_sync_ag


## True when the last synced native core exposes `gather_money_old_purses`.
static func has_gather_old() -> bool:
	return _caps_gather_old


## True when the last synced native core exposes `apply_mission_payouts_and_sum`.
static func has_apply_miss() -> bool:
	return _caps_apply_miss


## Calls `step_money_npcs_cached` or `step_money_npcs` using a reused request Dictionary (clears array refs after call).
static func call_step_money_native(
	core: RefCounted,
	use_cached: bool,
	n_sects: int,
	n_regs: int,
	n_markets: int,
	n_realms: int,
	soa_rl: PackedInt32Array,
	soa_sect: PackedInt32Array,
	soa_s5: PackedInt32Array,
	soa_r5: PackedInt32Array,
	sect_pay_1: PackedFloat64Array,
	stip_cash: PackedFloat64Array,
	insolvent_left: PackedFloat64Array,
	m_comm_left: PackedFloat64Array,
	m_comm_paid: PackedFloat64Array,
	m_fill_n: PackedInt64Array,
	prov_max: float,
	s_spend: float,
	m_comm_abundant: bool,
	safe_fast_math: bool,
	compute_prov_sb: bool,
	db_id: int,
	soa_recs: Array,
	check_dead: bool,
	has_lt_key: bool,
	purses: PackedFloat64Array = PackedFloat64Array(),
	alive_mask: PackedByteArray = PackedByteArray()
) -> Dictionary:
	var req: Dictionary = _money_req
	req["n_sects"] = n_sects
	req["n_regs"] = n_regs
	req["n_markets"] = n_markets
	req["n_realms"] = n_realms
	req["soa_rl"] = soa_rl
	req["soa_sect"] = soa_sect
	req["soa_s5"] = soa_s5
	req["soa_r5"] = soa_r5
	req["sect_pay_1"] = sect_pay_1
	req["stip_cash"] = stip_cash
	req["insolvent_left"] = insolvent_left
	req["r5_mi"] = _r5_mi
	req["r5_fidx"] = _r5_fidx
	req["r5_cost"] = _r5_cost
	req["r5_comm"] = _r5_comm
	req["r5_res"] = _r5_res
	req["r5_cap"] = _r5_cap
	req["r5_inv_spt"] = _r5_inv_spt
	req["r5_sspend"] = _r5_sspend
	req["m_comm_left"] = m_comm_left
	req["m_comm_paid"] = m_comm_paid
	req["m_fill_n"] = m_fill_n
	req["prov_max"] = prov_max
	req["s_spend"] = s_spend
	req["m_comm_abundant"] = m_comm_abundant
	req["safe_fast_math"] = safe_fast_math
	req["compute_prov_sb"] = compute_prov_sb
	var res_v: Variant
	if use_cached:
		req["db_id"] = db_id
		req["soa_recs"] = soa_recs
		req["check_dead"] = check_dead
		req["has_lt_key"] = has_lt_key
		res_v = core.call(&"step_money_npcs_cached", req)
	else:
		req["purses"] = purses
		req["alive_mask"] = alive_mask
		res_v = core.call(&"step_money_npcs", req)
	# Release every container ref immediately so static scratch keeps refcount 1 and no WorldDB leaks occur.
	req["soa_rl"] = _EMPTY_I32
	req["soa_sect"] = _EMPTY_I32
	req["soa_s5"] = _EMPTY_I32
	req["soa_r5"] = _EMPTY_I32
	req["sect_pay_1"] = _EMPTY_F64
	req["stip_cash"] = _EMPTY_F64
	req["insolvent_left"] = _EMPTY_F64
	req["r5_mi"] = _EMPTY_I32
	req["r5_fidx"] = _EMPTY_I32
	req["r5_cost"] = _EMPTY_F64
	req["r5_comm"] = _EMPTY_F64
	req["r5_res"] = _EMPTY_F64
	req["r5_cap"] = _EMPTY_F64
	req["r5_inv_spt"] = _EMPTY_F64
	req["r5_sspend"] = _EMPTY_F64
	req["m_comm_left"] = _EMPTY_F64
	req["m_comm_paid"] = _EMPTY_F64
	req["m_fill_n"] = _EMPTY_I64
	req["soa_recs"] = _EMPTY_ARR
	req["purses"] = _EMPTY_F64
	req["alive_mask"] = _EMPTY_U8
	return res_v as Dictionary if res_v is Dictionary else _EMPTY_DICT


## Calls `money_world_cache_sync_and_step` (Kernel 1 / OPT-15B) using a reused request Dictionary.
## Mode 1 passes `soa_slot` + `soa_rl`/`soa_sect`/`soa_s5`/`soa_r5` (zero C++ dense rebuild).
## Mode 2 passes `soa_slot` (or `living_slots` + `s2_flags`) + `s2_realm`/`s2_sect_idx`/`s2_reg_idx` (zero GDScript packing).
## Always passes `sync_all_purses` explicitly so external purse mutations are never missed.
static func call_money_world_cache_sync_and_step(
	core: RefCounted,
	db_id: int,
	slot_recs: Array,
	n_sects: int,
	n_regs: int,
	n_markets: int,
	n_realms: int,
	sect_pay_1: PackedFloat64Array,
	stip_cash: PackedFloat64Array,
	insolvent_left: PackedFloat64Array,
	m_comm_left: PackedFloat64Array,
	m_comm_paid: PackedFloat64Array,
	m_fill_n: PackedInt64Array,
	prov_max: float,
	s_spend: float,
	m_comm_abundant: bool,
	safe_fast_math: bool,
	compute_prov_sb: bool,
	check_dead: bool,
	has_lt_key: bool,
	soa_slot: PackedInt32Array,
	soa_rl: PackedInt32Array = PackedInt32Array(),
	soa_sect: PackedInt32Array = PackedInt32Array(),
	soa_s5: PackedInt32Array = PackedInt32Array(),
	soa_r5: PackedInt32Array = PackedInt32Array(),
	living_slots: PackedInt32Array = PackedInt32Array(),
	s2_flags: PackedByteArray = PackedByteArray(),
	s2_realm: PackedInt32Array = PackedInt32Array(),
	s2_sect_idx: PackedInt32Array = PackedInt32Array(),
	s2_reg_idx: PackedInt32Array = PackedInt32Array(),
	sync_all_purses: bool = true,
	return_purses: bool = false,
	force_full: bool = false,
	cache_epoch: int = -1,
	s5_of_sect: PackedInt32Array = PackedInt32Array(),
	r5_of_reg: PackedInt32Array = PackedInt32Array(),
	return_active_slots: bool = false,
	return_dense_s5: bool = false,
	return_sect_pay_active: bool = false
) -> Dictionary:
	var req: Dictionary = _money_world_req
	req.clear()
	req["db_id"] = db_id
	req["slot_recs"] = slot_recs
	req["n_sects"] = n_sects
	req["n_regs"] = n_regs
	req["n_markets"] = n_markets
	req["n_realms"] = n_realms
	req["sect_pay_1"] = sect_pay_1
	req["stip_cash"] = stip_cash
	req["insolvent_left"] = insolvent_left
	req["r5_mi"] = _r5_mi
	req["r5_fidx"] = _r5_fidx
	req["r5_cost"] = _r5_cost
	req["r5_comm"] = _r5_comm
	req["r5_res"] = _r5_res
	req["r5_cap"] = _r5_cap
	req["r5_inv_spt"] = _r5_inv_spt
	req["r5_sspend"] = _r5_sspend
	req["m_comm_left"] = m_comm_left
	req["m_comm_paid"] = m_comm_paid
	req["m_fill_n"] = m_fill_n
	req["prov_max"] = prov_max
	req["s_spend"] = s_spend
	req["m_comm_abundant"] = m_comm_abundant
	req["safe_fast_math"] = safe_fast_math
	req["compute_prov_sb"] = compute_prov_sb
	req["check_dead"] = check_dead
	req["has_lt_key"] = has_lt_key
	req["sync_all_purses"] = sync_all_purses
	req["return_purses"] = return_purses
	req["return_soa_mult"] = not compute_prov_sb
	req["force_full"] = force_full
	req["cache_epoch"] = cache_epoch
	var n_slot_in: int = soa_slot.size()
	if n_slot_in > 0:
		req["soa_slot"] = soa_slot
	if (
		n_slot_in > 0
		and soa_rl.size() >= n_slot_in
		and soa_sect.size() >= n_slot_in
		and soa_s5.size() >= n_slot_in
		and soa_r5.size() >= n_slot_in
	):
		req["soa_rl"] = soa_rl
		req["soa_sect"] = soa_sect
		req["soa_s5"] = soa_s5
		req["soa_r5"] = soa_r5
	elif (
		s2_realm.size() >= slot_recs.size()
		and s2_sect_idx.size() >= slot_recs.size()
		and s2_reg_idx.size() >= slot_recs.size()
	):
		if n_slot_in == 0 and not living_slots.is_empty():
			req["living_slots"] = living_slots
			if s2_flags.size() >= slot_recs.size():
				req["s2_flags"] = s2_flags
		req["s2_realm"] = s2_realm
		req["s2_sect_idx"] = s2_sect_idx
		req["s2_reg_idx"] = s2_reg_idx
		if not s5_of_sect.is_empty():
			req["s5_of_sect"] = s5_of_sect
		if not r5_of_reg.is_empty():
			req["r5_of_reg"] = r5_of_reg
	if return_active_slots:
		req["return_active_slots"] = true
	if return_dense_s5:
		req["return_dense_s5"] = true
	if return_sect_pay_active:
		req["return_sect_pay_active"] = true
	var res_v: Variant = core.call(&"money_world_cache_sync_and_step", req)
	req.clear()
	return res_v as Dictionary if res_v is Dictionary else _EMPTY_DICT


## Calls `flush_money_purses_cached` using a reused request Dictionary (clears container refs after call).
## When [param slot_recs] is non-empty, omits `soa_recs` and `soa_s5` so C++ flushes via resident `active_slots` & `dense_s5`.
static func call_flush_money_cached(
	core: RefCounted,
	db_id: int,
	soa_recs: Array,
	soa_s5: PackedInt32Array,
	miss_pay_s5: PackedFloat64Array,
	slot_recs: Array = [],
	head_upd: Dictionary = {},
	sync_agency_purses: bool = false,
	return_active_slots: bool = false
) -> Dictionary:
	var req: Dictionary = _flush_req
	req.clear()
	req["db_id"] = db_id
	if not slot_recs.is_empty():
		req["slot_recs"] = slot_recs
	else:
		req["soa_recs"] = soa_recs
		req["soa_s5"] = soa_s5
	req["miss_pay_s5"] = miss_pay_s5
	if not head_upd.is_empty():
		req["head_upd"] = head_upd
	if sync_agency_purses:
		req["sync_agency_purses"] = true
	if return_active_slots:
		req["return_active_slots"] = true
	var res_v: Variant = core.call(&"flush_money_purses_cached", req)
	req.clear()
	return res_v as Dictionary if res_v is Dictionary else _EMPTY_DICT


## Ensures all reusable `r5_*` arrays have capacity for at least [param n_r5] entries.
static func ensure_r5_capacity(n_r5: int) -> void:
	if _r5_mi.size() < n_r5:
		_r5_mi.resize(n_r5)
		_r5_fidx.resize(n_r5)
		_r5_cap_cnt.resize(n_r5)
		_r5_full_cnt.resize(n_r5)
		_r5_cost.resize(n_r5)
		_r5_inv_cost.resize(n_r5)
		_r5_comm.resize(n_r5)
		_r5_res.resize(n_r5)
		_r5_res_mc.resize(n_r5)
		_r5_full_bar.resize(n_r5)
		_r5_full_bar_mc.resize(n_r5)
		_r5_cost_mc.resize(n_r5)
		_r5_cost_cap_mc.resize(n_r5)
		_r5_cap.resize(n_r5)
		_r5_inv_spt.resize(n_r5)
		_r5_mult_slope.resize(n_r5)
		_r5_cap_bar_mc.resize(n_r5)
		_r5_cap_mult.resize(n_r5)
		_r5_sspend.resize(n_r5)
		_r5_burned.resize(n_r5)


## Populates per-(region, realm) tables with 1x `price_index.get` per bmix key per region (bit-exact IEEE-754 order).
## Returns bitmask: bit 0 = `any_zero_cost`, bit 1 = `all_regs_in_market`.
static func fill_r5_tables(
	db: WorldDB,
	reg_ids: PackedStringArray,
	reg_to_mi: Dictionary,
	paused_regions: Dictionary,
	r_cnt: int,
	basket_f: PackedFloat64Array,
	bmix: Dictionary,
	res_f: PackedFloat64Array,
	cap_lt: PackedFloat64Array,
	inv_spt: PackedFloat64Array,
	s_spend: float,
	m_comm_pay_flat: PackedFloat64Array
) -> int:
	var n_regs: int = reg_ids.size()
	var n_r5: int = n_regs * r_cnt
	ensure_r5_capacity(n_r5)
	var n_bmix: int = bmix.size()
	var keys_ok: bool = _bmix_keys.size() == n_bmix
	if keys_ok:
		for bi in n_bmix:
			if not bmix.has(_bmix_keys[bi]):
				keys_ok = false
				break
	if not keys_ok:
		_bmix_keys = bmix.keys()
	if _bmix_vals.size() < n_bmix:
		_bmix_vals.resize(n_bmix)
	if _pi_buf.size() < n_bmix:
		_pi_buf.resize(n_bmix)
	for bi in n_bmix:
		_bmix_vals[bi] = float(bmix[_bmix_keys[bi]])
	if _empty_cost.size() < r_cnt:
		_empty_cost.resize(r_cnt)
	for rl in r_cnt:
		var b_rl: float = basket_f[rl]
		var ec: float = 0.0
		for bi in n_bmix:
			ec += b_rl * _bmix_vals[bi]
		_empty_cost[rl] = ec

	var regs_tbl: Dictionary = db.table_view("regions")
	var has_paused: bool = not paused_regions.is_empty()
	var any_zero_cost: bool = false
	var all_regs_in_market: bool = true
	for ri in n_regs:
		var rid: String = reg_ids[ri]
		var mi_v: Variant = reg_to_mi.get(rid)
		var r5_b: int = ri * r_cnt
		if mi_v == null:
			all_regs_in_market = false
			for rl in r_cnt:
				_r5_mi[r5_b + rl] = -1
			continue
		var mi_r: int = int(mi_v)
		var reg_auc_paused: bool = has_paused and paused_regions.has(rid)
		var reg_v: Variant = regs_tbl.get(rid)
		var pi_v: Variant = (reg_v as Dictionary).get("price_index", null) if reg_v is Dictionary else null
		var pi_empty: bool = not (pi_v is Dictionary) or (pi_v as Dictionary).is_empty()
		if not pi_empty:
			var pi_r: Dictionary = pi_v as Dictionary
			for bi in n_bmix:
				_pi_buf[bi] = float(pi_r.get(_bmix_keys[bi], 1.0))
		var mf_b: int = mi_r * r_cnt
		for rl in r_cnt:
			var idx5: int = r5_b + rl
			var c_v: float
			if pi_empty:
				c_v = _empty_cost[rl]
			else:
				var b_rl2: float = basket_f[rl]
				c_v = 0.0
				for bi in n_bmix:
					c_v += b_rl2 * _bmix_vals[bi] * _pi_buf[bi]
			if c_v <= 0.0:
				any_zero_cost = true
			_r5_mi[idx5] = mi_r
			_r5_fidx[idx5] = mf_b + rl
			_r5_cost[idx5] = c_v
			_r5_comm[idx5] = m_comm_pay_flat[mf_b + rl]
			_r5_res[idx5] = res_f[rl]
			_r5_cap[idx5] = cap_lt[rl]
			_r5_inv_spt[idx5] = inv_spt[rl]
			_r5_sspend[idx5] = 0.0 if (reg_auc_paused and rl >= 2) else s_spend
	return (1 if any_zero_cost else 0) | (2 if all_regs_in_market else 0)


## Prepares derived per-r5 constants for the pure-GDScript fallback path (identical to native solver).
static func prepare_r5_gd_derived(n_r5: int, prov_max: float, s_spend: float) -> void:
	_r5_cap_cnt.fill(0)
	_r5_full_cnt.fill(0)
	_r5_burned.fill(0.0)
	var one_p_prov_max: float = 1.0 + prov_max
	var inv_sspend: float = (1.0 / s_spend) if s_spend > 0.0 else 1e300
	for idx5 in n_r5:
		if _r5_mi[idx5] < 0:
			continue
		var c_f: float = _r5_cost[idx5]
		var cm_f: float = _r5_comm[idx5]
		var rs_f: float = _r5_res[idx5]
		var fb_f: float = rs_f + c_f
		var cap_f: float = _r5_cap[idx5]
		var ispt_f: float = _r5_inv_spt[idx5]
		var eff_f: float = _r5_sspend[idx5]
		_r5_inv_cost[idx5] = (1.0 / c_f) if c_f > 0.0 else 0.0
		_r5_res_mc[idx5] = rs_f - cm_f
		_r5_full_bar[idx5] = fb_f
		_r5_full_bar_mc[idx5] = fb_f - cm_f
		_r5_cost_mc[idx5] = c_f - cm_f
		_r5_cost_cap_mc[idx5] = c_f + cap_f - cm_f
		_r5_mult_slope[idx5] = one_p_prov_max * ispt_f
		_r5_cap_bar_mc[idx5] = (fb_f - cm_f + cap_f * inv_sspend) if eff_f > 0.0 else 1e300
		_r5_cap_mult[idx5] = one_p_prov_max * (1.0 + cap_f * ispt_f)


## Folds per-r5 full/cap counts and burned totals into per-market accumulators (pure-GDScript fallback).
static func fold_r5_to_markets(
	n_r5: int,
	n_markets: int,
	m_turnover: PackedFloat64Array,
	m_fill_sum: PackedFloat64Array,
	m_burned: PackedFloat64Array,
	m_comm_left: PackedFloat64Array,
	m_comm_paid: PackedFloat64Array
) -> void:
	for idx5 in n_r5:
		var tot_c: int = _r5_full_cnt[idx5] + _r5_cap_cnt[idx5]
		if tot_c > 0:
			var mi_a: int = _r5_mi[idx5]
			m_turnover[mi_a] += float(tot_c) * _r5_cost[idx5]
			m_fill_sum[_r5_fidx[idx5]] += float(tot_c)
			var rb: float = _r5_burned[idx5] + float(_r5_cap_cnt[idx5]) * _r5_cap[idx5]
			if rb > 0.0:
				m_burned[mi_a] += rb
	for mi in n_markets:
		m_comm_left[mi] -= m_comm_paid[mi]


## Returns WeakRef-validated SoA bundle of `linh_thach` mine places (`places`, `sites`, `rids`).
static func mine_places_soa(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pl: int = db.count("places")
	var pl_ver: int = db.places_version()
	var hit: Variant = _mine_cache.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("ref", null)
		if (
			wr is WeakRef
			and is_same((wr as WeakRef).get_ref(), db)
			and int(hd.get("n_pl", -1)) == n_pl
			and int(hd.get("pl_ver", -1)) == pl_ver
		):
			return hd.get("data", _EMPTY_DICT) as Dictionary
	var places: Array = []
	var sites: Array = []
	var rids := PackedStringArray()
	for p in db.all("places"):
		var sv: Variant = p.get("site", null)
		if sv is Dictionary and str((sv as Dictionary).get("kind", "")) == "linh_thach":
			places.append(p)
			sites.append(sv)
			rids.append(str(p.get("region_id", "")))
	var data := {"places": places, "sites": sites, "rids": rids, "n": places.size()}
	_prune_weak_cache(_mine_cache)
	_mine_cache[db_id] = {"ref": weakref(db), "n_pl": n_pl, "pl_ver": pl_ver, "data": data}
	return data


## Returns WeakRef-validated SoA bundle of resource/herb site places for value-ownership share calculation.
static func site_places_soa(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var gd_id: int = gd.get_instance_id()
	var n_pl: int = db.count("places")
	var n_reg: int = db.count("regions")
	var pl_ver: int = db.places_version()
	var hit: Variant = _site_cache.get(db_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("ref", null)
		var gwr: Variant = hd.get("gd_ref", null)
		if (
			wr is WeakRef
			and is_same((wr as WeakRef).get_ref(), db)
			and gwr is WeakRef
			and is_same((gwr as WeakRef).get_ref(), gd)
			and int(hd.get("gd_id", -1)) == gd_id
			and int(hd.get("n_pl", -1)) == n_pl
			and int(hd.get("n_reg", -1)) == n_reg
			and int(hd.get("pl_ver", -1)) == pl_ver
		):
			return hd.get("data", _EMPTY_DICT) as Dictionary
	var unit: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var rid_to_ridx := {}
	var reg_ids := PackedStringArray()
	for r in db.all("regions"):
		var rid_s: String = str(r.id)
		rid_to_ridx[rid_s] = reg_ids.size()
		reg_ids.append(rid_s)
	var sp: Array = []
	var sridx := PackedInt32Array()
	var ssd: Array = []
	var shd: Array = []
	var suv := PackedFloat64Array()
	for p in db.all("places"):
		var s_v: Variant = p.get("site", null)
		var h_v: Variant = p.get("herb_site", null)
		var hs: bool = s_v is Dictionary
		var hh: bool = h_v is Dictionary
		if hs or hh:
			sp.append(p)
			sridx.append(int(rid_to_ridx.get(str(p.get("region_id", "")), -1)))
			ssd.append(s_v if hs else null)
			shd.append(h_v if hh else null)
			suv.append(float(unit.get(str((s_v as Dictionary).get("resource", "")), 1)) if hs else 0.0)
	var data := {"p": sp, "ridx": sridx, "reg_ids": reg_ids, "sd": ssd, "hd": shd, "uv": suv, "n": sp.size()}
	_prune_weak_cache(_site_cache)
	_site_cache[db_id] = {
		"ref": weakref(db),
		"gd_ref": weakref(gd),
		"gd_id": gd_id,
		"n_pl": n_pl,
		"n_reg": n_reg,
		"pl_ver": pl_ver,
		"data": data,
	}
	return data


## Computes per-market commons-pool reserve floors, skipping the extra `comm_by_sect` scan when all keys matched.
static func pool_reserve_floors(
	cfg: Dictionary, default_reserve_seasons: float, idx: Dictionary, markets: Array
) -> Dictionary:
	var m_cfg_v: Variant = cfg.get("money", null)
	var mult: float = maxf(
		0.0,
		float((m_cfg_v as Dictionary).get("pool_reserve_seasons", default_reserve_seasons))
		if m_cfg_v is Dictionary
		else default_reserve_seasons
	)
	var comm_v: Variant = idx.get("commons_mission_by_sect", null)
	var comm_by_sect: Dictionary = comm_v as Dictionary if comm_v is Dictionary else _EMPTY_DICT
	var pre_v: Variant = idx.get("commons_mission_pre_by_sect", null)
	var comm_pre_by_sect: Dictionary = pre_v as Dictionary if pre_v is Dictionary else _EMPTY_DICT
	var has_comm: bool = not comm_by_sect.is_empty()
	var has_pre: bool = not comm_pre_by_sect.is_empty()
	var out: Dictionary = {}
	var seen := {}
	var matched_comm: int = 0
	for m_v in markets:
		var m: Dictionary = m_v as Dictionary
		var msid: String = str(m.sect_id)
		var comm_actual: float = maxf(0.0, float(comm_by_sect.get(msid, 0.0))) if has_comm else 0.0
		var comm_pre_est: float = maxf(0.0, float(comm_pre_by_sect.get(msid, 0.0))) if has_pre else 0.0
		var prev_comm_paid: float = maxf(0.0, float(m.get("last_comm_paid", 0.0)))
		var floor_val: float = mult * maxf(maxf(comm_actual, comm_pre_est), prev_comm_paid)
		m["last_comm_paid"] = comm_actual
		m["pool_reserve_floor"] = floor_val
		if not seen.has(msid):
			seen[msid] = true
			if has_comm and comm_by_sect.has(msid):
				matched_comm += 1
		if floor_val > 0.0:
			out[msid] = floor_val
	if mult > 0.0 and has_comm and matched_comm < comm_by_sect.size():
		for sid in comm_by_sect:
			var s_str: String = str(sid)
			if seen.has(s_str):
				continue
			var mc: float = maxf(
				maxf(0.0, float(comm_by_sect[sid])),
				maxf(0.0, float(comm_pre_by_sect.get(s_str, 0.0))) if has_pre else 0.0
			)
			if mc > 0.0:
				out[s_str] = mult * mc
	return out


static func _wf_hall_meta(gd: GameData) -> Array:
	var gd_id: int = gd.get_instance_id()
	var hit: Variant = _wf_hall_meta_cache.get(gd_id)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var wr: Variant = hd.get("ref", null)
		if wr is WeakRef and is_same((wr as WeakRef).get_ref(), gd):
			return hd["meta"] as Array
	var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
	var pb_kinds: Dictionary = pb_cfg.get("kinds", {})
	var hk_pill: String = ""
	var hk_art: String = ""
	var hk_tal: String = ""
	for k in pb_kinds:
		var kv: Variant = pb_kinds[k]
		if kv is Dictionary:
			var mk_k: Variant = (kv as Dictionary).get("market_kind", "")
			if mk_k == "pill":
				hk_pill = str(k)
			elif mk_k == "artifact":
				hk_art = str(k)
			elif mk_k == "talisman":
				hk_tal = str(k)
	var meta: Array = [hk_pill, hk_art, hk_tal, float(pb_cfg.get("market_ps_k", 0.1))]
	_prune_weak_cache(_wf_hall_meta_cache)
	_wf_hall_meta_cache[gd_id] = {"ref": weakref(gd), "meta": meta}
	return meta


static func _wf_hall_ps(
	regs_tbl: Dictionary,
	m: Dictionary,
	ps_base: float,
	hk_pill: String,
	hk_art: String,
	hk_tal: String,
	ps_k: float
) -> PackedFloat64Array:
	var out := PackedFloat64Array([ps_base, ps_base, ps_base])
	if hk_pill == "" and hk_art == "" and hk_tal == "":
		return out
	var m_regs_v: Variant = m.get("regions", null)
	if not (m_regs_v is Dictionary):
		return out
	var lv_pill: int = 0
	var lv_art: int = 0
	var lv_tal: int = 0
	for rid in m_regs_v as Dictionary:
		var reg_v: Variant = regs_tbl.get(rid)
		if not (reg_v is Dictionary):
			continue
		var rh_v: Variant = (reg_v as Dictionary).get("halls", null)
		if rh_v is Dictionary and not (rh_v as Dictionary).is_empty():
			var rh: Dictionary = rh_v as Dictionary
			if hk_pill != "":
				lv_pill += int(rh.get(hk_pill, 0))
			if hk_art != "":
				lv_art += int(rh.get(hk_art, 0))
			if hk_tal != "":
				lv_tal += int(rh.get(hk_tal, 0))
	if hk_pill != "":
		out[0] = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_pill))
	if hk_art != "":
		out[1] = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_art))
	if hk_tal != "":
		out[2] = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_tal))
	return out


## Executes step 4b unified workshop fuel burn (`alchemy -> artifact -> talisman`) with single-pass `std_cids`.
static func workshop_fuel(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	cfg: Dictionary,
	markets: Array,
	pool_reserve_by_sect: Dictionary
) -> Dictionary:
	var zero_out := {"alchemy": 0.0, "artifact": 0.0, "talisman": 0.0, "total": 0.0}
	if gd == null or db == null or money == null:
		return zero_out
	var ordered_markets: Array = WorldEconomy._sorted_markets(db) if markets.is_empty() else markets
	if not markets.is_empty():
		for mi_c in range(1, markets.size()):
			if str((markets[mi_c] as Dictionary).get("id", "")) < str((markets[mi_c - 1] as Dictionary).get("id", "")):
				ordered_markets = markets.duplicate()
				ordered_markets.sort_custom(
					func(a, b): return str((a as Dictionary).get("id", "")) < str((b as Dictionary).get("id", ""))
				)
				break
	if ordered_markets.is_empty():
		return zero_out

	var money_cfg_v: Variant = cfg.get("money", null)
	var wf_cfg_v: Variant = (money_cfg_v as Dictionary).get("workshop_fuel", null) if money_cfg_v is Dictionary else null
	var wf_cfg: Dictionary = wf_cfg_v as Dictionary if wf_cfg_v is Dictionary else _EMPTY_DICT
	var crafted_cfg_v: Variant = cfg.get("crafted", null)
	var crafted_cfg: Dictionary = crafted_cfg_v as Dictionary if crafted_cfg_v is Dictionary else _EMPTY_DICT
	var ps_base: float = float(crafted_cfg.get("ps", 0.8))
	var has_reg: bool = gd.registry != null
	var has_recipes: bool = not has_reg or gd.registry.has_file("items_recipes")
	var has_refining: bool = not has_reg or gd.registry.has_file("crafting_refining")
	var has_tal: bool = not has_reg or gd.registry.has_file(Talismans.CONFIG_FILE)
	var alch_base: float = 0.0
	if has_recipes:
		var ir_alch: Variant = gd.file("items_recipes").get("alchemy", null)
		if ir_alch is Dictionary:
			alch_base = float((ir_alch as Dictionary).get("fuel_frac", wf_cfg.get("alchemy_fuel_frac_default", 0.0)))
	var art_base: float = (
		float(gd.file("crafting_refining").get("base_fuel_rate", wf_cfg.get("artifact_fuel_rate_default", 0.0)))
		if has_refining
		else 0.0
	)
	var tal_base: float = (
		float(gd.file(Talismans.CONFIG_FILE).get("ink_frac", wf_cfg.get("talisman_ink_frac_default", 0.0)))
		if has_tal
		else 0.0
	)
	var alch_rate: float = maxf(0.0, alch_base) * maxf(0.0, float(wf_cfg.get("alchemy_mult", 1.0)))
	var art_rate: float = maxf(0.0, art_base) * maxf(0.0, float(wf_cfg.get("artifact_mult", 1.0)))
	var tal_rate: float = maxf(0.0, tal_base) * maxf(0.0, float(wf_cfg.get("talisman_mult", 1.0)))
	if alch_rate <= 0.0 and art_rate <= 0.0 and tal_rate <= 0.0:
		return zero_out

	var alch_ps_floor: float = maxf(1e-6, float(wf_cfg.get("alchemy_ps_floor", 0.1)))
	var art_ps_floor: float = maxf(1e-6, float(wf_cfg.get("artifact_ps_floor", 0.1)))
	var tal_ps_floor: float = maxf(1e-6, float(wf_cfg.get("talisman_ps_floor", crafted_cfg.get("ink_ps_floor", 0.05))))
	var hm: Array = _wf_hall_meta(gd)
	var hk_pill: String = hm[0] as String
	var hk_art: String = hm[1] as String
	var hk_tal: String = hm[2] as String
	var ps_k: float = float(hm[3])
	var std_cids: Array = (
		CraftEconomy._recipe_meta(gd).cids_sorted
		if (has_recipes and has_refining and has_tal)
		else _EMPTY_ARR
	)
	var n_std_cids: int = std_cids.size()
	var regs_tbl: Dictionary = db.table_view("regions")
	var has_reserves: bool = not pool_reserve_by_sect.is_empty()
	var tot_a: float = 0.0
	var tot_r: float = 0.0
	var tot_t: float = 0.0
	var tot_burned: float = 0.0

	for m_v in ordered_markets:
		var m: Dictionary = m_v as Dictionary
		var crafted_v: Variant = m.get("crafted", null)
		if not (crafted_v is Dictionary) or (crafted_v as Dictionary).is_empty():
			continue
		var crafted: Dictionary = crafted_v as Dictionary
		var d_a: float = 0.0
		var d_r: float = 0.0
		var d_t: float = 0.0
		var halls_loaded: bool = false
		var ps_pill: float = ps_base
		var ps_art: float = ps_base
		var ps_tal: float = ps_base
		var use_std: bool = n_std_cids > 0 and crafted.size() == n_std_cids
		var cids: Array = std_cids if use_std else _EMPTY_ARR
		if use_std:
			for cid_v in std_cids:
				var cd_v: Variant = crafted.get(cid_v, null)
				if cd_v == null:
					if not crafted.has(cid_v):
						use_std = false
						d_a = 0.0
						d_r = 0.0
						d_t = 0.0
						break
					continue
				if not (cd_v is Dictionary):
					continue
				var cd: Dictionary = cd_v as Dictionary
				var out_raw: Variant = cd.get("out", null)
				if out_raw == null:
					continue
				var out_v: float = maxf(0.0, float(out_raw))
				if out_v <= 0.0:
					continue
				var ps_at_v: Variant = cd.get("ps_at", null)
				if ps_at_v == null and not halls_loaded:
					var hps: PackedFloat64Array = _wf_hall_ps(regs_tbl, m, ps_base, hk_pill, hk_art, hk_tal, ps_k)
					ps_pill = hps[0]
					ps_art = hps[1]
					ps_tal = hps[2]
					halls_loaded = true
				var kind_v: Variant = cd.get("kind", null)
				var kind: String = kind_v as String if kind_v is String else CraftEconomy.kind_of_class(str(cid_v))
				if kind == "pill" and alch_rate > 0.0:
					d_a += alch_rate * (out_v / maxf(alch_ps_floor, float(ps_at_v) if ps_at_v != null else ps_pill))
				elif kind == "artifact" and art_rate > 0.0:
					d_r += art_rate * (out_v / maxf(art_ps_floor, float(ps_at_v) if ps_at_v != null else ps_art))
				elif kind == "talisman" and tal_rate > 0.0:
					d_t += tal_rate * (out_v / maxf(tal_ps_floor, float(ps_at_v) if ps_at_v != null else ps_tal))
		if not use_std:
			cids = crafted.keys()
			cids.sort()
			for cid_v in cids:
				var cd_v2: Variant = crafted.get(cid_v, null)
				if not (cd_v2 is Dictionary):
					continue
				var cd2: Dictionary = cd_v2 as Dictionary
				var out_raw2: Variant = cd2.get("out", null)
				if out_raw2 == null:
					continue
				var out_v2: float = maxf(0.0, float(out_raw2))
				if out_v2 <= 0.0:
					continue
				var ps_at_v2: Variant = cd2.get("ps_at", null)
				if ps_at_v2 == null and not halls_loaded:
					var hps2: PackedFloat64Array = _wf_hall_ps(regs_tbl, m, ps_base, hk_pill, hk_art, hk_tal, ps_k)
					ps_pill = hps2[0]
					ps_art = hps2[1]
					ps_tal = hps2[2]
					halls_loaded = true
				var kind_v2: Variant = cd2.get("kind", null)
				var kind2: String = kind_v2 as String if kind_v2 is String else CraftEconomy.kind_of_class(str(cid_v))
				if kind2 == "pill" and alch_rate > 0.0:
					d_a += alch_rate * (out_v2 / maxf(alch_ps_floor, float(ps_at_v2) if ps_at_v2 != null else ps_pill))
				elif kind2 == "artifact" and art_rate > 0.0:
					d_r += art_rate * (out_v2 / maxf(art_ps_floor, float(ps_at_v2) if ps_at_v2 != null else ps_art))
				elif kind2 == "talisman" and tal_rate > 0.0:
					d_t += tal_rate * (out_v2 / maxf(tal_ps_floor, float(ps_at_v2) if ps_at_v2 != null else ps_tal))

		if d_a <= 0.0 and d_r <= 0.0 and d_t <= 0.0:
			continue
		var msid: String = str(m.sect_id)
		var pool_slot: Array = money.slot_of(pool_key(msid))
		if pool_slot.is_empty():
			continue
		var raw_bal: float = float((pool_slot[0] as Dictionary).get(pool_slot[1], 0.0))
		var reserve_floor: float = maxf(0.0, float(pool_reserve_by_sect.get(msid, 0.0))) if has_reserves else 0.0
		var spendable: float = maxf(0.0, maxf(0.0, raw_bal) - reserve_floor)
		if spendable <= 0.0:
			continue
		var burned_m: float = 0.0
		if d_a > 0.0 and spendable > 0.0:
			var cl_a: float = minf(d_a, spendable)
			if cl_a > 0.0:
				raw_bal -= cl_a
				spendable = maxf(0.0, maxf(0.0, raw_bal) - reserve_floor)
				tot_a += cl_a
				tot_burned += cl_a
				burned_m += cl_a
		if d_r > 0.0 and spendable > 0.0:
			var cl_r: float = minf(d_r, spendable)
			if cl_r > 0.0:
				raw_bal -= cl_r
				spendable = maxf(0.0, maxf(0.0, raw_bal) - reserve_floor)
				tot_r += cl_r
				tot_burned += cl_r
				burned_m += cl_r
		if d_t > 0.0 and spendable > 0.0:
			var cl_t: float = minf(d_t, spendable)
			if cl_t > 0.0:
				raw_bal -= cl_t
				tot_t += cl_t
				tot_burned += cl_t
				burned_m += cl_t
		if burned_m > 0.0:
			(pool_slot[0] as Dictionary)[pool_slot[1]] = raw_bal

	if tot_burned > 0.0:
		money.book_burned("burn_craft", tot_burned)
	return {"alchemy": tot_a, "artifact": tot_r, "talisman": tot_t, "total": tot_a + tot_r + tot_t}


## Computes per-market value-ownership share dictionaries indexed by market index `mi` (or by `mid` if [param by_mid]).
static func all_v_own_shares(
	gd: GameData, db: WorldDB, markets: Array, reg_to_mi_opt: Dictionary = {}, by_mid: bool = false
) -> Variant:
	var all_sects: Array = db.all("sects")
	if _vos_sect_ids.size() < all_sects.size():
		_vos_sect_ids.resize(all_sects.size())
	var sid_to_sidx := {}
	var n_s: int = 0
	for s: Dictionary in all_sects:
		if s.get("status", "") == "active":
			var sid_s: String = str(s.id)
			sid_to_sidx[sid_s] = n_s
			_vos_sect_ids[n_s] = sid_s
			n_s += 1
	var n_m: int = markets.size()
	if _vos_mi_sect.size() < n_m:
		_vos_mi_sect.resize(n_m)
		_vos_mi_sidx.resize(n_m)
		_vos_tot_m.resize(n_m)
	_vos_tot_m.fill(0.0)
	var use_shared_r2m: bool = not reg_to_mi_opt.is_empty()
	var reg_to_mi: Dictionary = reg_to_mi_opt if use_shared_r2m else {}
	for mi in n_m:
		var m: Dictionary = markets[mi]
		var msid: String = str(m.sect_id)
		_vos_mi_sect[mi] = msid
		_vos_mi_sidx[mi] = int(sid_to_sidx.get(msid, -1))
		if not use_shared_r2m:
			for rid in m.regions:
				reg_to_mi[str(rid)] = mi
	if _vos_flat_ms.size() < n_m * n_s:
		_vos_flat_ms.resize(n_m * n_s)
	_vos_flat_ms.fill(0.0)
	var sp_soa: Dictionary = site_places_soa(gd, db)
	var sp_reg_ids: PackedStringArray = sp_soa.reg_ids
	if _vos_ridx_to_mi.size() < sp_reg_ids.size():
		_vos_ridx_to_mi.resize(sp_reg_ids.size())
	for ri in sp_reg_ids.size():
		_vos_ridx_to_mi[ri] = int(reg_to_mi.get(sp_reg_ids[ri], -1))
	var sp_p: Array = sp_soa.p
	var sp_ridx: PackedInt32Array = sp_soa.ridx
	var sp_sd: Array = sp_soa.sd
	var sp_hd: Array = sp_soa.hd
	var sp_uv: PackedFloat64Array = sp_soa.uv
	for i in int(sp_soa.n):
		var ri_p: int = sp_ridx[i]
		if ri_p < 0:
			continue
		var mi: int = _vos_ridx_to_mi[ri_p]
		if mi < 0:
			continue
		var sd_v: Variant = sp_sd[i]
		var hd_v: Variant = sp_hd[i]
		var v: float = 0.0
		if sd_v != null:
			var s_lo: Variant = (sd_v as Dictionary).get("last_output", null)
			if s_lo != null:
				v += float(s_lo) * sp_uv[i]
		if hd_v != null:
			var h_lo: Variant = (hd_v as Dictionary).get("last_output", null)
			if h_lo != null:
				v += float(h_lo)
		if v <= 0.0:
			continue
		var hid_v: Variant = (sp_p[i] as Dictionary).get("holder", null)
		var sidx: int = int(sid_to_sidx.get(hid_v, -1)) if hid_v != null else -1
		if sidx < 0:
			sidx = _vos_mi_sidx[mi]
		if sidx >= 0:
			_vos_flat_ms[mi * n_s + sidx] += v
		_vos_tot_m[mi] += v
	if by_mid:
		var out_d := {}
		for mi in n_m:
			var mid: String = str((markets[mi] as Dictionary).id)
			var tot: float = _vos_tot_m[mi]
			if tot <= 0.0:
				out_d[mid] = {_vos_mi_sect[mi]: 1.0}
			else:
				var bm := {}
				var inv_tot: float = 1.0 / tot
				var mb: int = mi * n_s
				for si in n_s:
					var fv: float = _vos_flat_ms[mb + si]
					if fv > 0.0:
						bm[_vos_sect_ids[si]] = fv * inv_tot
				out_d[mid] = bm
		return out_d
	var out_a: Array = []
	out_a.resize(n_m)
	for mi in n_m:
		var tot_a: float = _vos_tot_m[mi]
		if tot_a <= 0.0:
			out_a[mi] = {_vos_mi_sect[mi]: 1.0}
		else:
			var bm_a := {}
			var inv_tot_a: float = 1.0 / tot_a
			var mb_a: int = mi * n_s
			for si in n_s:
				var fv_a: float = _vos_flat_ms[mb_a + si]
				if fv_a > 0.0:
					bm_a[_vos_sect_ids[si]] = fv_a * inv_tot_a
			out_a[mi] = bm_a
	return out_a


## Executes step 5 market income (tax + collected goods) using reusable scratch arrays and table views.
static func market_income(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	cfg: Dictionary,
	markets: Array,
	idx: Dictionary,
	pool_reserve_by_sect: Dictionary,
	reg_to_mi_opt: Dictionary = {}
) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var total: float = 0.0
	var shares_by_mi: Array = all_v_own_shares(gd, db, markets, reg_to_mi_opt, false) as Array
	var reg_val_by_class: Dictionary
	if idx.has("reg_val_by_class"):
		reg_val_by_class = idx.reg_val_by_class as Dictionary
	else:
		reg_val_by_class = {}
		var good_cls: Dictionary = Provinces._good_meta_map(gd).good_cls
		for r in db.all("regions"):
			var by_c := {}
			var pv_v: Variant = r.get("production_value", null)
			if pv_v is Dictionary:
				var pv_d: Dictionary = pv_v as Dictionary
				for g in pv_d:
					var cv: Variant = good_cls.get(g)
					var cid: String = cv as String if cv != null else WorldEconomy.class_of(gd, str(g))
					by_c[cid] = float(by_c.get(cid, 0.0)) + float(pv_d[g])
			reg_val_by_class[str(r.id)] = by_c
	var m_cfg: Dictionary = cfg.money
	var tf0: float = float(m_cfg.tf0)
	var tf_step: float = float(m_cfg.tf_step)
	var sell_bulk: float = float(m_cfg.sell_bulk)
	var sects_tbl: Dictionary = db.table_view("sects")
	var has_reserves: bool = not pool_reserve_by_sect.is_empty()
	var tax_moved: float = 0.0
	var goods_moved: float = 0.0
	for mi in markets.size():
		var m: Dictionary = markets[mi]
		var msid: String = str(m.sect_id)
		var s_v: Variant = sects_tbl.get(msid)
		if not (s_v is Dictionary):
			continue
		var s: Dictionary = s_v as Dictionary
		if s.get("status", "") != "active":
			continue
		var lv_v: Variant = s.get("levels", null)
		var lv_trade: int = int((lv_v as Dictionary).get("trade", 0)) if lv_v is Dictionary else 0
		var lv_hold: int = int((lv_v as Dictionary).get("holdings", 0)) if lv_v is Dictionary else 0
		var dials_v: Variant = s.get("dials", null)
		var tax_dial: int = int((dials_v as Dictionary).get("tax", 2)) if dials_v is Dictionary else 2
		var pool_slot: Array = money.slot_of(pool_key(msid))
		var pool_bal: float = (
			float((pool_slot[0] as Dictionary).get(pool_slot[1], 0.0)) if not pool_slot.is_empty() else 0.0
		)
		var reserve_floor: float = maxf(0.0, float(pool_reserve_by_sect.get(msid, 0.0))) if has_reserves else 0.0
		var tax: float = (
			(tf0 + tf_step * tax_dial)
			* EconomyRules.trade_mult(cfg, lv_trade)
			* float(m.get("turnover", 0.0))
		)
		var shares: Dictionary = shares_by_mi[mi] as Dictionary
		for sid in shares:
			var tax_spendable: float = maxf(0.0, pool_bal - reserve_floor)
			var got: float = minf(maxf(0.0, tax * float(shares[sid])), tax_spendable)
			if got > 0.0:
				var rec_v: Variant = sects_tbl.get(sid)
				if rec_v is Dictionary:
					var rec: Dictionary = rec_v as Dictionary
					pool_bal -= got
					rec["treasury"] = float(rec.get("treasury", 0.0)) + got
					rec["gross_income"] = float(rec.get("gross_income", 0.0)) + got
					tax_moved += got
					total += got
		var collect: float = WorldEconomy._collect(cfg, lv_hold)
		var kind_left: float = float(s.get("kind_due", 0.0))
		var income: float = 0.0
		var m_regs: Dictionary = m.regions
		var r_n: int = 0
		var max_r: int = m_regs.size()
		if _mi_rvc_dicts.size() < max_r:
			_mi_rvc_dicts.resize(max_r)
			_mi_rvc_accs.resize(max_r)
		for rid in m_regs:
			var rvc_v: Variant = reg_val_by_class.get(rid)
			if rvc_v is Dictionary:
				_mi_rvc_dicts[r_n] = rvc_v
				var rd_v: Variant = m_regs[rid]
				_mi_rvc_accs[r_n] = float((rd_v as Dictionary).get("acc", 1.0)) if rd_v is Dictionary else 1.0
				r_n += 1
		var m_classes: Dictionary = m.classes
		for k in m_classes:
			var reached: float = 0.0
			for ri_m in r_n:
				var rv_v: Variant = (_mi_rvc_dicts[ri_m] as Dictionary).get(k, null)
				if rv_v != null:
					reached += float(rv_v) * _mi_rvc_accs[ri_m]
			var coll: float = collect * reached
			var own: float = minf(coll, kind_left)
			kind_left -= own
			income += maxf(0.0, coll - own) * float((m_classes[k] as Dictionary).p) * sell_bulk
		s["kind_due"] = maxf(0.0, kind_left)
		var goods_spendable: float = maxf(0.0, pool_bal - reserve_floor)
		var sold: float = minf(maxf(0.0, income), goods_spendable)
		if sold > 0.0:
			pool_bal -= sold
			s["treasury"] = float(s.get("treasury", 0.0)) + sold
			s["gross_income"] = float(s.get("gross_income", 0.0)) + sold
			goods_moved += sold
			total += sold
		if not pool_slot.is_empty():
			(pool_slot[0] as Dictionary)[pool_slot[1]] = pool_bal
	if tax_moved > 0.0:
		money.book_moved("market_tax", tax_moved)
	if goods_moved > 0.0:
		money.book_moved("goods_sold", goods_moved)
	return total


## Transfers seasonal Compact Dues without inner-loop `["war", "feud"]` array allocations.
static func compact_dues(gd: GameData, db: WorldDB, money: MoneyLedger) -> float:
	if gd == null or db == null or money == null or (gd.registry != null and not gd.registry.has_file("sects_members")):
		return 0.0
	var pol_v: Variant = gd.file("sects_members").get("politics", null)
	if not (pol_v is Dictionary):
		return 0.0
	var ck_v: Variant = (pol_v as Dictionary).get("compact_keeper", null)
	if not (ck_v is Dictionary):
		return 0.0
	var ck_cfg: Dictionary = ck_v as Dictionary
	var rate: float = float(ck_cfg.get("compact_dues_rate", 0.0))
	if rate <= 0.0:
		return 0.0
	var keepers: Array = []
	var payers: Array = []
	for s in db.all("sects"):
		if s.get("status", "") != "active" or s.get("kind", "") != "great":
			continue
		(keepers if s.get("doctrine", "") == "compact_keeper" else payers).append(s)
	if keepers.is_empty() or payers.is_empty():
		return 0.0
	keepers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	payers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var n_k: int = keepers.size()
	var k_ids := PackedStringArray()
	k_ids.resize(n_k)
	var k_keys := PackedStringArray()
	k_keys.resize(n_k)
	var k_rels: Array = []
	k_rels.resize(n_k)
	for ki in n_k:
		var k_rec: Dictionary = keepers[ki]
		var kid: String = str(k_rec.id)
		k_ids[ki] = kid
		k_keys[ki] = sect_key(kid)
		var kr_v: Variant = k_rec.get("relation", null)
		k_rels[ki] = kr_v as Dictionary if kr_v is Dictionary else _EMPTY_DICT
	var res_mult: float = maxf(0.0, float(ck_cfg.get("compact_dues_reserve_mult", 1.0)))
	var stip_v: Variant = _season_stip_by_sect
	var stip: Dictionary = (
		stip_v as Dictionary
		if stip_v is Dictionary
		else db.peek_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", _EMPTY_DICT)
	)
	var total: float = 0.0
	for o_v in payers:
		var o: Dictionary = o_v as Dictionary
		var gross: float = float(o.get("gross_income", 0.0))
		if o.get("state", "steady") == "collapsing" or gross <= 0.0:
			continue
		var oid: String = str(o.id)
		var o_rel_v: Variant = o.get("relation", null)
		var o_rel: Dictionary = o_rel_v as Dictionary if o_rel_v is Dictionary else _EMPTY_DICT
		var elig_idx: Array = []
		for ki in n_k:
			var r_ok: Variant = o_rel.get(k_ids[ki], "peace")
			if r_ok == "war" or r_ok == "feud":
				continue
			var r_ko: Variant = (k_rels[ki] as Dictionary).get(oid, "peace")
			if r_ko == "war" or r_ko == "feud":
				continue
			elig_idx.append(ki)
		if elig_idx.is_empty():
			continue
		var due_total: float = minf(
			rate * gross, maxf(0.0, float(o.get("treasury", 0.0)) - res_mult * float(stip.get(oid, 0.0)))
		)
		if due_total <= 0.0:
			continue
		var per_keeper: float = due_total / float(elig_idx.size())
		var o_key: String = sect_key(oid)
		for ki_v in elig_idx:
			var ki: int = int(ki_v)
			var moved: float = money.transfer(o_key, k_keys[ki], per_keeper, "compact_dues")
			if moved > 0.0:
				o["cash_costs"] = float(o.get("cash_costs", 0.0)) + moved
				var k_dst: Dictionary = keepers[ki]
				k_dst["gross_income"] = float(k_dst.get("gross_income", 0.0)) + moved
				total += moved
	return total
