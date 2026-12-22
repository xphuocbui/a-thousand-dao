class_name WorldMoney
extends RefCounted

## The world's money flows each season (design/gdd/regional-economy-trade.md rule 5 and Formulas H, I, L2; Sects F3's
## income, stipends and treasury rule), every one through [MoneyLedger] so the season's books balance:
## 1. **Mines** mint their output (the only faucet): stash_mine_share of it goes to the market's lost-stash pool (user
##    decision 2026-11-20), then a held site's sect collects collect_mine of the rest (Formula I) and the market's commons
##    pool the remainder; a wild site's goes half to the stash, half to the pool.
## 2. **Stipends**: each sect pays its members' cash stipends by realm (the kind share is goods, not cash).
## 3. **Commons missions**: each pool posts about a third of its balance as missions (it keeps 2-4 seasons of mission
##    cash); the market's cultivators take them, at most one a season at their realm's pay, shared pro rata.
## 4. **Baskets and stones** (Formulas L2, J): every cultivator buys what their purse above reserve allows of their
##    realm's provision basket at their region's local prices, paid to the commons pool, then absorbs s_spend of what
##    is left in linh thach (burned, up to the absorb cap at the realm's reference rate); the market's mean fill by
##    realm is kept for Formula C's demand next season, and each NPC's provisioned bonus (prov) and stone boost
##    (stone_boost, tu vi from stones over the rate) speed its advance (user decision 2026-11-20).
## 4b. **Unified craft workshop fuel** (`W3`, Formula H `burn_craft`, `AC-RE-29`, `AC-RE-60`): strictly after baskets
##    and before market income, iterates markets in sorted `market_id` order and burns per-pool craft workshop fuel in
##    the locked deterministic sequence `alchemy -> artifact -> talisman` via `MoneyLedger.burn("pool:" + m.sect_id, ..., "burn_craft")`,
##    each clamped to the pool's remaining balance (`>= 0.0`).
## 5. **The sects' market income**: tax on the market's turnover (Sects F3), and the goods each sect collected and sold
##    (Formula I's Inc_goods), both paid by the commons pool, limited by what it holds.
## 6. **The treasury rule** (Formula H): invest = max(0, Tr − R) · inv_frac with R = reserve_mult · Cost; inv_miss of it
##    is paid out as missions to the sect's own members, and the rest goes to a track, goods_frac in kind (the goods are
##    kept from next season's sales) and the rest in cash, burned.
## A death's purse is settled by [method settle_death]. Numbers are economy.json's.
##
## Usage:
## [codeblock]
## var money := MoneyLedger.new(db)
## WorldMoney.season(gd, db, money)   # after WorldEconomy.season
## [/codeblock]

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
const _WorldSimBackend := preload("res://src/gameplay/world/world_sim_backend.gd")
const _Fast := preload("res://src/gameplay/economy/world_money_fast.gd")

static var _mine_places_cache: Dictionary = {}
static var _site_places_cache: Dictionary = {}
static var _soa_purses_buf := PackedFloat64Array()
static var _soa_old_purses_buf := PackedFloat64Array()
static var _soa_mult_buf := PackedFloat64Array()
static var _soa_alive_buf := PackedByteArray()
static var _scb_insolv_left_buf := PackedFloat64Array()
static var _scb_stip_cash := PackedFloat64Array()
static var _scb_pay_rl := PackedFloat64Array()
static var _scb_m_comm_pay := PackedFloat64Array()
static var _scb_comm_left := PackedFloat64Array()
static var _scb_comm_paid := PackedFloat64Array()
static var _scb_turnover := PackedFloat64Array()
static var _scb_burned := PackedFloat64Array()
static var _scb_fill_sum := PackedFloat64Array()
static var _scb_fill_n := PackedInt64Array()
static var _scb_basket_f := PackedFloat64Array()
static var _scb_bmix_vals := PackedFloat64Array()
static var _scb_res_f := PackedFloat64Array()
static var _scb_inv_spt := PackedFloat64Array()
static var _scb_cap_lt := PackedFloat64Array()
static var _scb_sect_pay_1 := PackedFloat64Array()
static var _tr_pay_rl := PackedFloat64Array()
static var _tr_miss_active := PackedByteArray()
static var _tr_miss_pay_1 := PackedFloat64Array()
static var _tr_miss_left := PackedFloat64Array()
static var _tr_miss_paid := PackedFloat64Array()
static var _tr_mem_counts := PackedInt32Array()
static var _EMPTY_HEAD_UPD: Dictionary = {}
## Diagnostic mode of the most recent MoneyWorldCache solve (`0` = none/fallback, `1` = Mode 1, `2` = Mode 2).
static var last_money_cache_mode: int = 0
static var last_money_mode2_hits: int = 0
static var last_money_mode1_hits: int = 0


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_mine_places_cache.erase(db_id)
	_site_places_cache.erase(db_id)
	_Fast.evict_db_cache(db_id)
	if not _WorldSimBackend.force_gdscript:
		var core: RefCounted = _WorldSimBackend.get_core()
		if core != null and core.has_method(&"invalidate_money_world_cache"):
			core.call(&"invalidate_money_world_cache", db_id)


static func _mine_places(db: WorldDB) -> Array:
	var data: Dictionary = _Fast.mine_places_soa(db)
	var out: Array = data.places
	_mine_places_cache[db.get_instance_id()] = [db.count("places"), out]
	return out


static func _site_places_soa(gd: GameData, db: WorldDB) -> Dictionary:
	var d: Dictionary = _Fast.site_places_soa(gd, db)
	_site_places_cache[db.get_instance_id()] = [db.count("places"), d, db.count("regions")]
	return d


static func _flush_deferred_purses(
	db: WorldDB, idx: Dictionary, deferred_head_pays: Array, native_core: RefCounted = null
) -> void:
	var s_recs: Array = idx.get("soa_recs", _Fast.empty_arr()) as Array
	var check_dead_f: bool = bool(idx.get("soa_has_deaths", false))
	var final_purses_out := PackedFloat64Array()
	var used_native_flush: bool = false
	var synced_ag_in_flush: bool = false
	var core: RefCounted = native_core if native_core != null else _WorldSimBackend.get_core()
	_Fast.sync_native_caps(core)
	var has_miss: bool = idx.has("miss_pay_s5")
	var mp_s5_n: PackedFloat64Array = idx.miss_pay_s5 if has_miss else _Fast.empty_f64()
	var has_cached_id: bool = idx.has("native_money_cached")
	var cached_db_id: int = int(idx["native_money_cached"]) if has_cached_id else 0
	var used_world_cache: bool = bool(idx.get("native_money_world_cached", false))
	var ag_ready: bool = db.is_agency_native_ready()
	var flush_slot_recs: Array = (
		db.slot_records_view()
		if (used_world_cache and db.are_person_slots_ready())
		else _Fast.empty_arr()
	)
	var s_s5_n: PackedInt32Array = (
		idx.soa_s5
		if (flush_slot_recs.is_empty() and has_miss and not mp_s5_n.is_empty() and idx.has("soa_s5"))
		else _Fast.empty_i32()
	)
	if has_cached_id and (not flush_slot_recs.is_empty() or not s_recs.is_empty()) and core != null and _Fast.has_money_cached():
		var cached_res: Dictionary = _Fast.call_flush_money_cached(
			core, cached_db_id, s_recs, s_s5_n, mp_s5_n, flush_slot_recs, _EMPTY_HEAD_UPD, ag_ready and not flush_slot_recs.is_empty()
		)
		if not cached_res.is_empty():
			used_native_flush = true
			synced_ag_in_flush = ag_ready and not flush_slot_recs.is_empty()
			final_purses_out = cached_res.purses
	var act_sl_f: PackedInt32Array = (
		idx.get("money_active_slots", _Fast.empty_i32()) as PackedInt32Array
		if s_recs.is_empty()
		else _Fast.empty_i32()
	)
	if not used_native_flush:
		var s_purses: PackedFloat64Array = idx.soa_purses if idx.has("soa_purses") else _WorldSimBackend.get_money_cached_purses(cached_db_id)
		var skip_unchanged: bool = bool(idx.get("soa_has_lt_key", false)) and idx.has("soa_old_purses")
		var s_old_purses: PackedFloat64Array = idx.soa_old_purses if skip_unchanged else _Fast.empty_f64()
		if core != null and not s_recs.is_empty() and _Fast.has_apply_miss():
			var s_alive_n: PackedByteArray = idx.get("soa_alive_mask", _Fast.empty_u8()) if check_dead_f else _Fast.empty_u8()
			var miss_res_v: Variant = core.call(&"apply_mission_payouts_and_sum", s_purses, s_old_purses, s_s5_n, mp_s5_n, s_alive_n)
			if miss_res_v is Dictionary and not (miss_res_v as Dictionary).is_empty():
				var miss_res: Dictionary = miss_res_v as Dictionary
				used_native_flush = true
				final_purses_out = miss_res.purses
				for ci in miss_res.changed_indices as PackedInt32Array:
					(s_recs[ci] as Dictionary)["linh_thach"] = final_purses_out[ci]
		if not used_native_flush:
			if has_miss:
				var mp_s5: PackedFloat64Array = idx.miss_pay_s5
				var s_s5: PackedInt32Array = idx.soa_s5
				idx.erase("soa_purses")
				_soa_purses_buf = _Fast.empty_f64()
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if check_dead_f and pv <= -1e29:
						continue
					var np: float = pv + mp_s5[s_s5[i]]
					s_purses[i] = np
					if not skip_unchanged or np != s_old_purses[i]:
						(s_recs[i] as Dictionary)["linh_thach"] = np
				_soa_purses_buf = s_purses
			elif not s_recs.is_empty():
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if check_dead_f and pv <= -1e29:
						continue
					if not skip_unchanged or pv != s_old_purses[i]:
						(s_recs[i] as Dictionary)["linh_thach"] = pv
			elif not act_sl_f.is_empty() and db != null and db.are_person_slots_ready():
				var slot_recs_f: Array = db.slot_records_view()
				for i in mini(act_sl_f.size(), s_purses.size()):
					var pv: float = s_purses[i]
					if check_dead_f and pv <= -1e29:
						continue
					var sl_f: int = act_sl_f[i]
					if sl_f >= 0 and sl_f < slot_recs_f.size() and slot_recs_f[sl_f] is Dictionary:
						(slot_recs_f[sl_f] as Dictionary)["linh_thach"] = pv
			final_purses_out = s_purses
	var head_upd: Dictionary = {} if not deferred_head_pays.is_empty() else _EMPTY_HEAD_UPD
	var has_soa_slot: bool = idx.has("soa_slot")
	var sync_slots: PackedInt32Array = (
		act_sl_f if (s_recs.is_empty() and not act_sl_f.is_empty())
		else ((idx["soa_slot"] as PackedInt32Array) if has_soa_slot else _Fast.empty_i32())
	)
	var has_sync_slots: bool = not sync_slots.is_empty() and (final_purses_out.is_empty() or sync_slots.size() == final_purses_out.size())
	var head_slots_ok: bool = db.are_person_slots_ready() and (has_sync_slots or synced_ag_in_flush)
	var pslot_m: Dictionary = db.person_slots_view() if head_slots_ok and not deferred_head_pays.is_empty() else {}
	for hp_v in deferred_head_pays:
		var hp: Array = hp_v as Array
		var h_rec: Dictionary = hp[0]
		var hid: String
		if hp.size() >= 3:
			hid = hp[2] as String
			if hid != "":
				db.sync_purse(hid)
		else:
			hid = str(h_rec.get("id", ""))
			if hid != "":
				db.sync_purse(hid)
				h_rec = db.get_record("people", hid)
		var new_hb: float = float(h_rec.get("linh_thach", 0.0)) + float(hp[1])
		h_rec["linh_thach"] = new_hb
		if head_slots_ok:
			var hsl_v: Variant = pslot_m.get(hid if hid != "" else h_rec.get("id"))
			if hsl_v != null:
				head_upd[int(hsl_v)] = new_hb
			else:
				head_slots_ok = false
	if not final_purses_out.is_empty() and (head_slots_ok or deferred_head_pays.is_empty()):
		idx["final_purses"] = final_purses_out
		if not head_upd.is_empty():
			idx["head_purse_updates"] = head_upd
		else:
			idx.erase("head_purse_updates")
		if ag_ready:
			if synced_ag_in_flush:
				if not head_upd.is_empty():
					if core != null and _Fast.has_sync_ag():
						core.call(&"sync_agency_purses_from_s7", db.get_instance_id(), _Fast.empty_i32(), _Fast.empty_f64(), head_upd)
					else:
						_WorldSimBackend.sync_agency_purses_from_s7(db.get_instance_id(), _Fast.empty_i32(), _Fast.empty_f64(), head_upd)
			elif has_sync_slots and core != null and _Fast.has_sync_ag():
				core.call(
					&"sync_agency_purses_from_s7",
					db.get_instance_id(),
					sync_slots,
					final_purses_out,
					head_upd
				)
			elif has_sync_slots:
				_WorldSimBackend.sync_agency_purses_from_s7(
					db.get_instance_id(), sync_slots, final_purses_out, head_upd
				)
			else:
				db.mark_all_ag_purses_dirty()
	else:
		idx.erase("final_purses")
		idx.erase("head_purse_updates")
		if ag_ready:
			db.mark_all_ag_purses_dirty()
	idx.erase("soa_purses")
	idx.erase("soa_old_purses")
	idx.erase("soa_alive_mask")
	idx.erase("miss_pay_s5")
	idx.erase("native_money_cached")
	idx.erase("native_money_world_cached")
	idx.erase("money_active_slots")
	idx.erase("defer_native_purses")


static func _can_use_mode2_soa(db: WorldDB, gd: GameData, idx: Dictionary, core: RefCounted) -> bool:
	if (
		_WorldSimBackend.force_gdscript
		or core == null
		or not _Fast.has_money_world_cache()
		or not db.are_person_slots_ready()
		or not db.is_people_soa_ready()
		or not idx.has("soa_sect_ids")
		or not idx.has("soa_reg_ids")
		or db.s2_age_view().size() != db.slot_records_view().size()
	):
		return false
	return (
		db.is_people_soa_current(gd, db.player_id())
		and db.s2_sid_to_idx_view().size() == db.count("sects")
		and db.s2_reg_to_idx_view().size() == db.count("regions")
	)


## One season of the money flows (steps 1-6 above). Returns the season's figures by flow, for the harness.
static func season(
	gd: GameData, db: WorldDB, money: MoneyLedger, year: int = 0, season_i: int = 0, shared_idx: Variant = null
) -> Dictionary:
	var out := {}
	var idx: Dictionary
	var markets: Array
	if shared_idx is Dictionary and not (shared_idx as Dictionary).is_empty():
		idx = shared_idx as Dictionary
		markets = idx.markets
	else:
		markets = WorldEconomy._sorted_markets(db)
		idx = _index(db, markets)
	var native_core: RefCounted = _WorldSimBackend.get_core()
	_Fast.sync_native_caps(native_core)
	_Fast.clear_season_scratch()
	out["mines"] = _mines(gd, db, money, idx)
	var use_deferred_purse: bool = bool(idx.get("fused_only", false)) and (idx.has("soa_recs") or _can_use_mode2_soa(db, gd, idx, native_core))
	if use_deferred_purse:
		idx["defer_native_purses"] = true
	if bool(idx.get("fused_only", false)):
		var fused: Dictionary = _stipends_commons_baskets(gd, db, money, idx, markets, native_core)
		out["stipends"] = float(fused.stipends)
		out["commons_missions"] = float(fused.commons_missions)
		out["baskets"] = float(fused.baskets)
	else:
		out["stipends"] = _stipends(gd, db, money, idx)
		out["commons_missions"] = _commons_missions(gd, db, money, idx, markets)
		out["baskets"] = _baskets(gd, db, money, idx, markets)
	var cfg: Dictionary = _cfg(gd)
	var pool_reserve_floors: Dictionary = _Fast.pool_reserve_floors(cfg, _DEFAULT_POOL_RESERVE_SEASONS, idx, markets)
	idx.erase("commons_mission_by_sect")
	idx.erase("commons_mission_pre_by_sect")
	var wf: Dictionary = _Fast.workshop_fuel(gd, db, money, cfg, markets, pool_reserve_floors)
	out["workshop_fuel"] = wf
	out["talisman_npc_ink"] = float(wf["talisman"])
	out["market_income"] = _Fast.market_income(
		gd, db, money, cfg, markets, idx, pool_reserve_floors, _Fast.get_season_reg_to_mi()
	)
	out["sects"] = SectEconomy.season(gd, db, money)
	var provs_box: Array = []
	out["works_upkeep"] = SectWorks.upkeep(gd, db, money, provs_box)
	var provs_by_payer: Variant = provs_box[0] if not provs_box.is_empty() else null
	var deferred_head_pays: Variant = [] if use_deferred_purse else null
	out["heads_draw"] = _heads_draw(gd, db, money, deferred_head_pays)
	out["compact_dues"] = _Fast.compact_dues(gd, db, money)
	out["invest"] = _treasury_rule(gd, db, money, idx, year, season_i, provs_by_payer)
	if use_deferred_purse and (idx.has("soa_purses") or idx.has("native_money_cached")):
		_flush_deferred_purses(db, idx, deferred_head_pays as Array, native_core)
	WorldEconomy.snapshot_pool_starts(db, money, markets)
	_Fast.clear_season_scratch()
	return out


static func _inc_realm_count(d: Dictionary, key: String, rl: int, r_cnt: int) -> void:
	if key == "":
		return
	var arr: Array
	if d.has(key):
		arr = d[key] as Array
	else:
		arr = []
		arr.resize(r_cnt)
		arr.fill(0)
		d[key] = arr
	arr[rl] = int(arr[rl]) + 1


static func _pay_insolvent_stipend(
	p: Dictionary,
	sid: String,
	stip_amt: float,
	insolvent_mems: Dictionary,
	insolvent_left: Dictionary,
	insolvent_paid: Dictionary
) -> float:
	(insolvent_mems[sid] as Array).append(p)
	var left_s: float = float(insolvent_left[sid])
	var sa: float = minf(stip_amt, left_s)
	if sa > 0.0:
		insolvent_left[sid] = left_s - sa
		insolvent_paid[sid] = float(insolvent_paid[sid]) + sa
	return sa


static func _basket_cost_pi(b_rl: float, pi: Dictionary, pi_empty: bool, bmix_keys: Array) -> float:
	var c_v: float = 0.0
	if pi_empty:
		for bi in bmix_keys.size():
			c_v += b_rl * _scb_bmix_vals[bi]
	else:
		for bi in bmix_keys.size():
			c_v += b_rl * _scb_bmix_vals[bi] * float(pi.get(bmix_keys[bi], 1.0))
	return c_v


static func _stipends_commons_baskets(
	gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array, native_core: RefCounted = null
) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var m_cfg: Dictionary = cfg.money
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_rl: int = r_cnt - 1
	var stip: Array = m_cfg.stipend
	var stip_max: int = stip.size() - 1
	var cash_share: float = 1.0 - float(m_cfg.kind_stipend)
	if _scb_stip_cash.size() < r_cnt:
		_scb_stip_cash.resize(r_cnt)
	for rl in r_cnt:
		_scb_stip_cash[rl] = float(stip[mini(rl, stip_max)]) * cash_share

	var has_sect_rc: bool = idx.has("sect_realm_counts")
	var has_heads_np: bool = idx.has("nonplayer_heads_by_region")
	var has_heads_reg: bool = idx.has("heads_by_region")
	var sect_rc: Dictionary = idx["sect_realm_counts"] as Dictionary if has_sect_rc else {}
	var heads_np: Dictionary = (
		idx["nonplayer_heads_by_region"] as Dictionary
		if has_heads_np
		else (idx["heads_by_region"] as Dictionary if has_heads_reg else {})
	)
	var need_sect_rc: bool = not has_sect_rc
	var need_heads_np: bool = not has_heads_np and not has_heads_reg
	if need_sect_rc or need_heads_np:
		var pr_map: Dictionary = idx["place_region"] as Dictionary if idx.has("place_region") else {}
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
				continue
			var rl_c: int = clampi(int(p.get("realm_index", 0)), 0, max_rl)
			if need_sect_rc:
				_inc_realm_count(sect_rc, str(p.get("sect_id", "")), rl_c, r_cnt)
			if need_heads_np:
				_inc_realm_count(heads_np, str(pr_map.get(str(p.get("location_id", "")), "")), rl_c, r_cnt)

	var active_sect_rec := {}
	var solvent_sects := {}
	var insolvent_left := {}
	var insolvent_due := {}
	var insolvent_paid := {}
	var insolvent_mems := {}
	var stip_by_sect := {}
	var stip_total: float = 0.0
	for s in db.all("sects"):
		if s.get("status", "") != "active":
			continue
		var sid: String = str(s.id)
		active_sect_rec[sid] = s
		var cnt_v: Variant = sect_rc.get(sid)
		if cnt_v == null:
			continue
		var cnt: Array = cnt_v as Array
		var due: float = 0.0
		for rl in mini(r_cnt, cnt.size()):
			due += float(int(cnt[rl])) * _scb_stip_cash[rl]
		var tr: float = float(s.get("treasury", 0.0))
		if tr >= due:
			solvent_sects[sid] = true
			s["treasury"] = tr - due
			stip_by_sect[sid] = due
			stip_total += due
		else:
			insolvent_left[sid] = tr
			insolvent_due[sid] = due
			insolvent_paid[sid] = 0.0
			insolvent_mems[sid] = []

	var band: Array = m_cfg.pool_band
	var mid_band: float = (float(band[0]) + float(band[1])) / 2.0
	var m_base: float = float(m_cfg.mission_base)
	var m_scale: Array = m_cfg.mission_scale
	var m_scale_max: int = m_scale.size() - 1
	if _scb_pay_rl.size() < r_cnt:
		_scb_pay_rl.resize(r_cnt)
	for rl in r_cnt:
		_scb_pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])

	var n_markets: int = markets.size()
	var n_m5: int = n_markets * r_cnt
	var m_pool_slot: Array = []
	m_pool_slot.resize(n_markets)
	if _scb_m_comm_pay.size() < n_m5:
		_scb_m_comm_pay.resize(n_m5)
	if _scb_comm_left.size() < n_markets:
		_scb_comm_left.resize(n_markets)
		_scb_comm_paid.resize(n_markets)
		_scb_turnover.resize(n_markets)
		_scb_burned.resize(n_markets)
	if _scb_fill_sum.size() < n_m5:
		_scb_fill_sum.resize(n_m5)
		_scb_fill_n.resize(n_m5)
	_scb_fill_sum.fill(0.0)
	_scb_fill_n.fill(0)
	var reg_to_mi := {}
	var m_comm_abundant: bool = true
	var comm_pre_by_sect := {}
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var msid_p: String = str(m.sect_id)
		var slot: Array = money.slot_of(_Fast.pool_key(msid_p))
		m_pool_slot[mi] = slot
		var pool_bal: float = float((slot[0] as Dictionary).get(slot[1], 0.0)) if not slot.is_empty() else 0.0
		var budget: float = pool_bal / mid_band
		var want: float = 0.0
		var base_f: int = mi * r_cnt
		for rid in m.regions:
			reg_to_mi[rid] = mi
			var hr: Variant = heads_np.get(rid)
			if hr is Array:
				var hr_a: Array = hr as Array
				for rl in mini(r_cnt, hr_a.size()):
					var cnt_rl: int = int(hr_a[rl])
					_scb_fill_n[base_f + rl] += cnt_rl
					want += float(cnt_rl) * _scb_pay_rl[rl]
		var pool_start_pre: float = maxf(pool_bal, float(m.get("pool_start_of_season", 0.0)))
		var comm_pre_m: float = minf(pool_start_pre / mid_band, want) if want > 0.0 and pool_start_pre > 0.0 else 0.0
		if comm_pre_m > 0.0:
			comm_pre_by_sect[msid_p] = float(comm_pre_by_sect.get(msid_p, 0.0)) + comm_pre_m
		var f: float = minf(1.0, budget / maxf(want, 1e-9)) if budget > 0.0 and want > 0.0 else 0.0
		if want * f > pool_bal - 1e-4:
			m_comm_abundant = false
		var exact_comm_m: float = 0.0
		for rl in r_cnt:
			var cp_r: float = _scb_pay_rl[rl] * f
			_scb_m_comm_pay[base_f + rl] = cp_r
			exact_comm_m += float(_scb_fill_n[base_f + rl]) * cp_r
		_scb_comm_left[mi] = pool_bal
		_scb_comm_paid[mi] = exact_comm_m
		_scb_turnover[mi] = 0.0
		_scb_burned[mi] = 0.0
	_Fast.set_season_reg_to_mi(reg_to_mi)

	var bmix: Dictionary = cfg.classes.bmix
	var basket_arr: Array = cfg.demand.basket
	var basket_max: int = basket_arr.size() - 1
	if _scb_basket_f.size() < r_cnt:
		_scb_basket_f.resize(r_cnt)
	for rl in r_cnt:
		_scb_basket_f[rl] = float(basket_arr[mini(rl, basket_max)])
	var core_scb: RefCounted = native_core if native_core != null else _WorldSimBackend.get_core()
	_Fast.sync_native_caps(core_scb)
	var has_soa_recs: bool = idx.has("soa_recs")
	var can_mode2_scb: bool = bool(idx.get("defer_native_purses", false)) and _can_use_mode2_soa(db, gd, idx, core_scb)
	var use_soa_path: bool = has_soa_recs or can_mode2_scb
	var reg_pack := {}
	if not use_soa_path:
		var bmix_keys: Array = bmix.keys()
		if _scb_bmix_vals.size() < bmix_keys.size():
			_scb_bmix_vals.resize(bmix_keys.size())
		for bi in bmix_keys.size():
			_scb_bmix_vals[bi] = float(bmix[bmix_keys[bi]])
		for r in db.all("regions"):
			var rid: String = str(r.id)
			var mi_v: Variant = reg_to_mi.get(rid)
			if mi_v == null:
				continue
			var mi: int = int(mi_v)
			var pi: Dictionary = r.get("price_index", {})
			var pi_empty: bool = pi.is_empty()
			var arr := PackedFloat64Array()
			arr.resize(r_cnt)
			for rl in r_cnt:
				arr[rl] = _basket_cost_pi(_scb_basket_f[rl], pi, pi_empty, bmix_keys)
			var mf_b0: int = mi * r_cnt
			reg_pack[rid] = [mi, arr, _scb_m_comm_pay.slice(mf_b0, mf_b0 + r_cnt)]

	var res_arr: Array = m_cfg.reserve_by_realm
	var res_max: int = res_arr.size() - 1
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var rate_arr: Array = m_cfg.npc_rate_ref
	var rate_max: int = rate_arr.size() - 1
	var spt_arr: Array = m_cfg.spt
	var spt_max: int = spt_arr.size() - 1
	var absorb_cap: float = float(m_cfg.absorb_cap)
	if _scb_res_f.size() < r_cnt:
		_scb_res_f.resize(r_cnt)
		_scb_inv_spt.resize(r_cnt)
		_scb_cap_lt.resize(r_cnt)
	for rl in r_cnt:
		_scb_res_f[rl] = float(res_arr[mini(rl, res_max)])
		var r_v: float = float(rate_arr[mini(rl, rate_max)])
		var spt_v: float = float(spt_arr[mini(rl, spt_max)])
		_scb_cap_lt[rl] = absorb_cap * r_v * spt_v
		_scb_inv_spt[rl] = 0.0 if r_v <= 0.0 else 1.0 / (spt_v * r_v)

	var place_region: Dictionary = idx.place_region
	var by_sect := {}
	var has_insolvent: bool = not insolvent_left.is_empty()
	var paused_regions: Dictionary = _MarketAuctions.s_spend_paused_regions(db) if db.count("auctions") > 0 else {}

	var used_mode2_failed_no_recs: bool = false
	last_money_cache_mode = 0
	if use_soa_path:
		var soa_recs: Array = idx.get("soa_recs", _Fast.empty_arr()) as Array
		var soa_rl: PackedInt32Array = idx.get("soa_rl", _Fast.empty_i32()) as PackedInt32Array
		var soa_sect: PackedInt32Array = idx.get("soa_sect", _Fast.empty_i32()) as PackedInt32Array
		var soa_reg: PackedInt32Array = idx.get("soa_reg", _Fast.empty_i32()) as PackedInt32Array
		var sect_ids: PackedStringArray = idx.soa_sect_ids
		var reg_ids: PackedStringArray = idx.soa_reg_ids
		var check_dead: bool = bool(idx.get("soa_has_deaths", false))
		var n_npc: int = soa_recs.size() if has_soa_recs else db.living_slots_view().size()
		var soa_slot_wc: PackedInt32Array = idx.get("soa_slot", _Fast.empty_i32()) as PackedInt32Array
		var has_soa_slot_wc: bool = idx.has("soa_slot") and soa_slot_wc.size() > 0 and (not has_soa_recs or soa_slot_wc.size() == n_npc)
		var soa_s5: PackedInt32Array = idx.get("soa_s5", _Fast.empty_i32()) as PackedInt32Array
		var soa_r5: PackedInt32Array = idx.get("soa_r5", _Fast.empty_i32()) as PackedInt32Array
		var has_direct_soa_wc: bool = (
			has_soa_recs
			and has_soa_slot_wc
			and soa_rl.size() >= n_npc
			and soa_sect.size() >= n_npc
			and soa_s5.size() >= n_npc
			and soa_r5.size() >= n_npc
		)
		var try_mode2_fallback: bool = can_mode2_scb and not has_direct_soa_wc
		var n_sects: int = sect_ids.size()
		if _scb_sect_pay_1.size() < n_sects * r_cnt + 1:
			_scb_sect_pay_1.resize(n_sects * r_cnt + 1)
		_scb_sect_pay_1[0] = 0.0
		for si in n_sects:
			var sid: String = sect_ids[si]
			var s5_base: int = si * r_cnt + 1
			if solvent_sects.has(sid):
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = _scb_stip_cash[rl]
			elif has_insolvent and insolvent_left.has(sid):
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = -1.0
			else:
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = 0.0
		var n_regs: int = reg_ids.size()
		var n_r5: int = n_regs * r_cnt
		var core: RefCounted = core_scb
		var will_try_native: bool = core != null and n_npc > 0
		var r5_flags: int = _Fast.fill_r5_tables(
			db, reg_ids, reg_to_mi, paused_regions, r_cnt, _scb_basket_f, bmix,
			_scb_res_f, _scb_cap_lt, _scb_inv_spt, s_spend, _scb_m_comm_pay
		)
		var any_zero_cost: bool = (r5_flags & 1) != 0
		var all_regs_in_market: bool = (r5_flags & 2) != 0
		var one_p_prov_max: float = 1.0 + prov_max
		idx.erase("soa_purses")
		idx.erase("soa_old_purses")
		idx.erase("soa_alive_mask")
		idx.erase("native_money_cached")
		idx.erase("native_money_world_cached")
		idx.erase("money_active_slots")
		var use_econ_soa: bool = bool(idx.get("use_econ_soa", false))
		if use_econ_soa:
			db.clear_econ_mult()
		var m_turnover: PackedFloat64Array = _scb_turnover
		_scb_turnover = _Fast.empty_f64()
		var m_fill_sum: PackedFloat64Array = _scb_fill_sum
		_scb_fill_sum = _Fast.empty_f64()
		var m_comm_left: PackedFloat64Array = _scb_comm_left
		_scb_comm_left = _Fast.empty_f64()
		var m_comm_paid: PackedFloat64Array = _scb_comm_paid
		_scb_comm_paid = _Fast.empty_f64()
		var m_burned: PackedFloat64Array = _scb_burned
		_scb_burned = _Fast.empty_f64()
		var m_fill_n: PackedInt64Array = _scb_fill_n
		_scb_fill_n = PackedInt64Array()
		var sect_pay_1: PackedFloat64Array = _scb_sect_pay_1
		var stip_cash_ro: PackedFloat64Array = _scb_stip_cash
		var res_f_ro: PackedFloat64Array = _scb_res_f
		var cap_lt_ro: PackedFloat64Array = _scb_cap_lt
		var inv_spt_ro: PackedFloat64Array = _scb_inv_spt
		var safe_fast_math: bool = not any_zero_cost and s_spend <= 1.0
		if safe_fast_math:
			for rl in r_cnt:
				if res_f_ro[rl] < 0.0:
					safe_fast_math = false
					break
		var has_lt_key: bool = false
		if has_soa_recs and n_npc > 0:
			has_lt_key = (soa_recs[0] as Dictionary).has("linh_thach")
		elif can_mode2_scb and n_npc > 0:
			var sr_probe: Array = db.slot_records_view()
			var sl_probe: PackedInt32Array = soa_slot_wc if has_soa_slot_wc else db.living_slots_view()
			for pi_k in mini(8, sl_probe.size()):
				var psl_k: int = sl_probe[pi_k]
				if psl_k >= 0 and psl_k < sr_probe.size() and sr_probe[psl_k] is Dictionary:
					var pd_k: Dictionary = sr_probe[psl_k] as Dictionary
					if bool(pd_k.get("alive", false)) and not bool(pd_k.get("is_player", false)) and not bool(pd_k.get("is_beast", false)):
						has_lt_key = pd_k.has("linh_thach")
						break
		var tracked_old_purses: bool = false
		var used_native_money: bool = false
		var used_native_cached: bool = false
		var used_world_cache: bool = false
		var soa_purses: PackedFloat64Array = _Fast.empty_f64()
		var soa_old_purses: PackedFloat64Array = _Fast.empty_f64()
		var soa_mult: PackedFloat64Array = _Fast.empty_f64()
		if will_try_native:
			var insolv_left_arr: PackedFloat64Array = _Fast.empty_f64()
			if has_insolvent:
				if _scb_insolv_left_buf.size() != n_sects:
					_scb_insolv_left_buf.resize(n_sects)
				_scb_insolv_left_buf.fill(0.0)
				for si in n_sects:
					if insolvent_left.has(sect_ids[si]):
						_scb_insolv_left_buf[si] = float(insolvent_left[sect_ids[si]])
				insolv_left_arr = _scb_insolv_left_buf
			var use_econ_cache_native: bool = has_soa_recs and use_econ_soa and safe_fast_math
			var want_cached: bool = bool(idx.get("defer_native_purses", false))
			var cpp_res: Dictionary = {}
			var alive_mask := PackedByteArray()
			if want_cached and not _WorldSimBackend.force_gdscript and _Fast.has_money_world_cache() and db.are_person_slots_ready():
				var slot_recs_wc: Array = db.slot_records_view()
				if not slot_recs_wc.is_empty():
					if has_direct_soa_wc:
						cpp_res = _Fast.call_money_world_cache_sync_and_step(
							core, db.get_instance_id(), slot_recs_wc,
							n_sects, n_regs, n_markets, r_cnt,
							sect_pay_1, stip_cash_ro, insolv_left_arr,
							m_comm_left, m_comm_paid, m_fill_n, prov_max, s_spend,
							m_comm_abundant, safe_fast_math, not use_econ_cache_native,
							check_dead, has_lt_key, soa_slot_wc,
							soa_rl, soa_sect, soa_s5, soa_r5,
							_Fast.empty_i32(), _Fast.empty_u8(), _Fast.empty_i32(), _Fast.empty_i32(), _Fast.empty_i32(),
							true
						)
						used_world_cache = not cpp_res.is_empty()
						used_native_cached = used_world_cache
						if used_world_cache:
							last_money_cache_mode = 1
							last_money_mode1_hits += 1
					elif try_mode2_fallback:
						var mode2_ready: bool = false
						var mode2_remaps: Array = _Fast.empty_arr()
						var cur_pid_wc: String = db.player_id()
						if (
							db.is_people_soa_ready()
							and db.is_people_soa_current(gd, cur_pid_wc)
							and db.s2_sid_to_idx_view().size() == db.count("sects")
							and db.s2_reg_to_idx_view().size() == db.count("regions")
						):
							var s2_clean: bool = true
							if db.needs_people_soa_refresh():
								s2_clean = db.flush_s2_dirty_queue(cur_pid_wc)
								if s2_clean and not has_soa_slot_wc and db.needs_people_soa_refresh():
									s2_clean = false
							if s2_clean:
								mode2_remaps = _Fast.build_mode2_remaps(db, sect_ids, reg_ids, r_cnt)
								mode2_ready = not mode2_remaps.is_empty()
						if mode2_ready:
							var s2_v: Dictionary = db.agency_soa_view()
							var m2_slot_in: PackedInt32Array = soa_slot_wc if has_soa_slot_wc else _Fast.empty_i32()
							var m2_ret_slots: bool = not has_soa_recs
							cpp_res = _Fast.call_money_world_cache_sync_and_step(
								core, db.get_instance_id(), slot_recs_wc,
								n_sects, n_regs, n_markets, r_cnt,
								sect_pay_1, stip_cash_ro, insolv_left_arr,
								m_comm_left, m_comm_paid, m_fill_n, prov_max, s_spend,
								m_comm_abundant, safe_fast_math, not use_econ_cache_native,
								check_dead, has_lt_key, m2_slot_in,
								_Fast.empty_i32(), _Fast.empty_i32(), _Fast.empty_i32(), _Fast.empty_i32(),
								_Fast.empty_i32() if has_soa_slot_wc else db.living_slots_view(),
								_Fast.empty_u8() if has_soa_slot_wc else db.s2_flags_view(),
								db.s2_realm_view(),
								s2_v.get("s2_sect_idx", _Fast.empty_i32()) as PackedInt32Array,
								db.s2_reg_idx_view(),
								true, false, false, -1,
								mode2_remaps[0] as PackedInt32Array,
								mode2_remaps[1] as PackedInt32Array,
								m2_ret_slots
							)
							used_world_cache = not cpp_res.is_empty()
							used_native_cached = used_world_cache
							if used_world_cache:
								last_money_cache_mode = 2
								last_money_mode2_hits += 1
								if m2_ret_slots and cpp_res.has("active_slots"):
									idx["money_active_slots"] = cpp_res.active_slots
			if not used_native_cached and has_soa_recs:
				if soa_s5.size() < n_npc:
					soa_s5 = PackedInt32Array()
					soa_s5.resize(n_npc)
					for i in n_npc:
						soa_s5[i] = (soa_sect[i] * r_cnt + soa_rl[i] + 1) if soa_sect[i] >= 0 else 0
					idx["soa_s5"] = soa_s5
				if soa_r5.size() < n_npc:
					soa_r5 = PackedInt32Array()
					soa_r5.resize(n_npc)
					for i in n_npc:
						soa_r5[i] = (soa_reg[i] * r_cnt + soa_rl[i]) if soa_reg[i] >= 0 else -1
					idx["soa_r5"] = soa_r5
			if want_cached and not used_native_cached and has_soa_recs and _Fast.has_money_cached():
				cpp_res = _Fast.call_step_money_native(
					core, true, n_sects, n_regs, n_markets, r_cnt,
					soa_rl, soa_sect, soa_s5, soa_r5, sect_pay_1, stip_cash_ro, insolv_left_arr,
					m_comm_left, m_comm_paid, m_fill_n, prov_max, s_spend,
					m_comm_abundant, safe_fast_math, not use_econ_cache_native,
					db.get_instance_id(), soa_recs, check_dead, has_lt_key
				)
				used_native_cached = not cpp_res.is_empty()
			if not used_native_cached and has_soa_recs:
				if _soa_old_purses_buf.size() != n_npc:
					_soa_old_purses_buf.resize(n_npc)
				soa_old_purses = _soa_old_purses_buf
				_soa_old_purses_buf = _Fast.empty_f64()
				if check_dead:
					alive_mask = _soa_alive_buf
					_soa_alive_buf = _Fast.empty_u8()
				var nat_gp_v: Variant = (
					core.call(&"gather_money_old_purses", soa_recs, soa_old_purses, alive_mask, check_dead, has_lt_key)
					if _Fast.has_gather_old()
					else {}
				)
				if nat_gp_v is Dictionary and not (nat_gp_v as Dictionary).is_empty():
					var nat_gp: Dictionary = nat_gp_v as Dictionary
					soa_old_purses = nat_gp["old_purses"] as PackedFloat64Array
					alive_mask = nat_gp["alive_mask"] as PackedByteArray
				elif check_dead:
					if alive_mask.size() != n_npc:
						alive_mask.resize(n_npc)
					for i in n_npc:
						var p_al: Dictionary = soa_recs[i]
						if bool(p_al.alive):
							alive_mask[i] = 1
							soa_old_purses[i] = (
								float(p_al["linh_thach"]) if has_lt_key else float(p_al.get("linh_thach", 0.0))
							)
						else:
							alive_mask[i] = 0
							soa_old_purses[i] = -1e30
				else:
					for i in n_npc:
						var p_al: Dictionary = soa_recs[i]
						soa_old_purses[i] = (
							float(p_al["linh_thach"]) if has_lt_key else float(p_al.get("linh_thach", 0.0))
						)
				cpp_res = _Fast.call_step_money_native(
					core, false, n_sects, n_regs, n_markets, r_cnt,
					soa_rl, soa_sect, soa_s5, soa_r5, sect_pay_1, stip_cash_ro, insolv_left_arr,
					m_comm_left, m_comm_paid, m_fill_n, prov_max, s_spend,
					m_comm_abundant, safe_fast_math, not use_econ_cache_native,
					0, soa_recs, check_dead, has_lt_key, soa_old_purses, alive_mask
				)
			if not cpp_res.is_empty():
				used_native_money = true
				tracked_old_purses = has_lt_key
				m_turnover = cpp_res.m_turnover
				m_burned = cpp_res.m_burned
				m_fill_sum = cpp_res.m_fill_sum
				m_fill_n = cpp_res.m_fill_n
				m_comm_left = cpp_res.m_comm_left
				m_comm_paid = cpp_res.m_comm_paid
				if use_econ_cache_native:
					soa_mult = cpp_res.soa_mult
					db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", _Fast.empty_i32()))
				else:
					if use_econ_soa:
						db.clear_econ_dirty()
					if not used_native_cached:
						soa_mult = cpp_res.soa_mult
						var cpp_prov: PackedFloat64Array = cpp_res.soa_prov
						var cpp_sb: PackedFloat64Array = cpp_res.soa_stone_boost
						for i in n_npc:
							if soa_mult[i] >= 0.0:
								(soa_recs[i] as Dictionary)["prov"] = cpp_prov[i]
								(soa_recs[i] as Dictionary)["stone_boost"] = cpp_sb[i]
				if has_insolvent:
					var out_il: PackedFloat64Array = cpp_res.insolvent_left
					var out_ip: PackedFloat64Array = cpp_res.insolvent_paid
					for si in n_sects:
						var sid_o: String = sect_ids[si]
						if insolvent_left.has(sid_o):
							insolvent_left[sid_o] = out_il[si]
							insolvent_paid[sid_o] = out_ip[si]
					if used_world_cache and cpp_res.has("insolvent_slots") and cpp_res.has("insolvent_sects"):
						var ins_slots: PackedInt32Array = cpp_res.insolvent_slots
						var ins_sects: PackedInt32Array = cpp_res.insolvent_sects
						var sr_ins: Array = db.slot_records_view()
						for k in ins_slots.size():
							var sl_k: int = ins_slots[k]
							var si_k: int = ins_sects[k]
							if sl_k >= 0 and sl_k < sr_ins.size() and si_k >= 0 and si_k < n_sects:
								(insolvent_mems[sect_ids[si_k]] as Array).append(sr_ins[sl_k])
					else:
						for ni in cpp_res.insolvent_npc_indices as PackedInt32Array:
							(insolvent_mems[sect_ids[soa_sect[ni]]] as Array).append(soa_recs[ni])
				if used_native_cached:
					idx["native_money_cached"] = db.get_instance_id()
					if used_world_cache:
						idx["native_money_world_cached"] = true
					else:
						idx.erase("native_money_world_cached")
				else:
					soa_purses = cpp_res.purses
					if check_dead:
						idx["soa_alive_mask"] = alive_mask
						_soa_alive_buf = alive_mask
					else:
						idx.erase("soa_alive_mask")
			elif check_dead and not alive_mask.is_empty():
				_soa_alive_buf = alive_mask
		if not used_native_money and not has_soa_recs:
			used_mode2_failed_no_recs = true
		elif not used_native_money:
			if _soa_purses_buf.size() != n_npc:
				_soa_purses_buf.resize(n_npc)
			soa_purses = _soa_purses_buf
			_soa_purses_buf = _Fast.empty_f64()
			if soa_old_purses.size() != n_npc:
				if _soa_old_purses_buf.size() != n_npc:
					_soa_old_purses_buf.resize(n_npc)
				soa_old_purses = _soa_old_purses_buf
				_soa_old_purses_buf = _Fast.empty_f64()
			if use_econ_soa:
				if _soa_mult_buf.size() != n_npc:
					_soa_mult_buf.resize(n_npc)
				soa_mult = _soa_mult_buf
				_soa_mult_buf = _Fast.empty_f64()
			_Fast.prepare_r5_gd_derived(n_r5, prov_max, s_spend)
			var r5_mi: PackedInt32Array = _Fast._r5_mi
			var r5_fidx: PackedInt32Array = _Fast._r5_fidx
			var r5_cost: PackedFloat64Array = _Fast._r5_cost
			var r5_inv_cost: PackedFloat64Array = _Fast._r5_inv_cost
			var r5_comm: PackedFloat64Array = _Fast._r5_comm
			var r5_res: PackedFloat64Array = _Fast._r5_res
			var r5_res_mc: PackedFloat64Array = _Fast._r5_res_mc
			var r5_full_bar: PackedFloat64Array = _Fast._r5_full_bar
			var r5_full_bar_mc: PackedFloat64Array = _Fast._r5_full_bar_mc
			var r5_cost_mc: PackedFloat64Array = _Fast._r5_cost_mc
			var r5_cost_cap_mc: PackedFloat64Array = _Fast._r5_cost_cap_mc
			var r5_cap: PackedFloat64Array = _Fast._r5_cap
			var r5_inv_spt: PackedFloat64Array = _Fast._r5_inv_spt
			var r5_mult_slope: PackedFloat64Array = _Fast._r5_mult_slope
			var r5_cap_bar_mc: PackedFloat64Array = _Fast._r5_cap_bar_mc
			var r5_cap_mult: PackedFloat64Array = _Fast._r5_cap_mult
			var r5_sspend: PackedFloat64Array = _Fast._r5_sspend
			var r5_cap_cnt: PackedInt32Array = _Fast._r5_cap_cnt
			_Fast._r5_cap_cnt = _Fast.empty_i32()
			var r5_full_cnt: PackedInt32Array = _Fast._r5_full_cnt
			_Fast._r5_full_cnt = _Fast.empty_i32()
			var r5_burned: PackedFloat64Array = _Fast._r5_burned
			_Fast._r5_burned = _Fast.empty_f64()
			if m_comm_abundant and safe_fast_math:
				if use_econ_soa and has_lt_key and all_regs_in_market:
					tracked_old_purses = true
					for i in n_npc:
						var p: Dictionary = soa_recs[i]
						if check_dead and not bool(p.alive):
							soa_purses[i] = -1e30
							soa_old_purses[i] = -1e30
							soa_mult[i] = -1.0
							continue
						var sp_v: float = sect_pay_1[soa_s5[i]]
						var old_p: float = float(p["linh_thach"])
						soa_old_purses[i] = old_p
						var purse: float = (
							old_p
							+ (
								sp_v
								if sp_v >= 0.0
								else _pay_insolvent_stipend(
									p, sect_ids[soa_sect[i]], stip_cash_ro[soa_rl[i]],
									insolvent_mems, insolvent_left, insolvent_paid
								)
							)
						)
						var r5: int = soa_r5[i]
						if r5 >= 0:
							var fb_mc: float = r5_full_bar_mc[r5]
							if purse >= fb_mc:
								if purse >= r5_cap_bar_mc[r5]:
									purse -= r5_cost_cap_mc[r5]
									r5_cap_cnt[r5] += 1
									soa_mult[i] = r5_cap_mult[r5]
								else:
									var burned: float = r5_sspend[r5] * (purse - fb_mc)
									r5_burned[r5] += burned
									purse -= r5_cost_mc[r5] + burned
									r5_full_cnt[r5] += 1
									soa_mult[i] = one_p_prov_max + burned * r5_mult_slope[r5]
							else:
								var res_mc: float = r5_res_mc[r5]
								if purse > res_mc:
									var paid: float = purse - res_mc
									var fill: float = paid * r5_inv_cost[r5]
									purse = r5_res[r5]
									m_turnover[r5_mi[r5]] += paid
									m_fill_sum[r5_fidx[r5]] += fill
									soa_mult[i] = 1.0 + prov_max * fill
								else:
									purse += r5_comm[r5]
									soa_mult[i] = 1.0
						else:
							soa_mult[i] = -1.0
						soa_purses[i] = purse
					db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", _Fast.empty_i32()))
				else:
					tracked_old_purses = not check_dead and has_lt_key and all_regs_in_market
					for i in n_npc:
						var p: Dictionary = soa_recs[i]
						if check_dead and not bool(p.alive):
							soa_purses[i] = -1e30
							if use_econ_soa:
								soa_mult[i] = -1.0
							continue
						var sp_v2: float = sect_pay_1[soa_s5[i]]
						var old_p2: float = (
							float(p["linh_thach"]) if tracked_old_purses else float(p.get("linh_thach", 0.0))
						)
						if tracked_old_purses:
							soa_old_purses[i] = old_p2
						var purse: float = (
							old_p2
							+ (
								sp_v2
								if sp_v2 >= 0.0
								else _pay_insolvent_stipend(
									p, sect_ids[soa_sect[i]], stip_cash_ro[soa_rl[i]],
									insolvent_mems, insolvent_left, insolvent_paid
								)
							)
						)
						var r5: int = soa_r5[i]
						if r5 >= 0 and (all_regs_in_market or r5_mi[r5] >= 0):
							purse += r5_comm[r5]
							var full_bar: float = r5_full_bar[r5]
							var np2: float = 0.0
							var nsb2: float = 0.0
							if purse >= full_bar:
								var after: float = purse - full_bar
								var burned: float = 0.0
								if after > 0.0:
									burned = minf(r5_sspend[r5] * after, r5_cap[r5])
									r5_burned[r5] += burned
									nsb2 = burned * r5_inv_spt[r5]
								purse = purse - r5_cost[r5] - burned
								r5_full_cnt[r5] += 1
								np2 = prov_max
							elif purse > r5_res[r5]:
								var paid: float = purse - r5_res[r5]
								var fill: float = paid / r5_cost[r5]
								purse -= paid
								m_turnover[r5_mi[r5]] += paid
								m_fill_sum[r5_fidx[r5]] += fill
								np2 = prov_max * fill
							if use_econ_soa:
								soa_mult[i] = (1.0 + np2) * (1.0 + nsb2)
							else:
								p["prov"] = np2
								p["stone_boost"] = nsb2
						elif use_econ_soa:
							soa_mult[i] = -1.0
						soa_purses[i] = purse
					if use_econ_soa:
						db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", _Fast.empty_i32()))
				_Fast._r5_cap_cnt = r5_cap_cnt
				_Fast._r5_full_cnt = r5_full_cnt
				_Fast._r5_burned = r5_burned
				_Fast.fold_r5_to_markets(n_r5, n_markets, m_turnover, m_fill_sum, m_burned, m_comm_left, m_comm_paid)
			else:
				_Fast._r5_cap_cnt = r5_cap_cnt
				_Fast._r5_full_cnt = r5_full_cnt
				_Fast._r5_burned = r5_burned
				if use_econ_soa:
					db.clear_econ_dirty()
				m_comm_paid.fill(0.0)
				m_fill_n.fill(0)
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					if check_dead and not bool(p.alive):
						soa_purses[i] = -1e30
						continue
					var rl: int = soa_rl[i]
					var sp_v3: float = sect_pay_1[soa_s5[i]]
					var purse: float = (
						float(p.get("linh_thach", 0.0))
						+ (
							sp_v3
							if sp_v3 >= 0.0
							else _pay_insolvent_stipend(
								p, sect_ids[soa_sect[i]], stip_cash_ro[rl],
								insolvent_mems, insolvent_left, insolvent_paid
							)
						)
					)
					var r5: int = soa_r5[i]
					if r5 >= 0 and r5_mi[r5] >= 0:
						var mi: int = r5_mi[r5]
						var comm_a: float = minf(r5_comm[r5], m_comm_left[mi])
						if comm_a > 0.0:
							purse += comm_a
							m_comm_left[mi] -= comm_a
							m_comm_paid[mi] += comm_a
						var cost: float = r5_cost[r5]
						var excess: float = maxf(0.0, purse - res_f_ro[rl])
						var spend: float = minf(cost, excess)
						var paid: float = minf(spend, purse)
						var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
						var rem: float = maxf(0.0, purse - paid)
						var burned: float = minf(minf(r5_sspend[r5] * maxf(0.0, excess - spend), cap_lt_ro[rl]), rem)
						if paid > 0.0 or burned > 0.0:
							purse = rem - burned
							m_turnover[mi] += paid
							m_burned[mi] += burned
						p["prov"] = prov_max * fill
						p["stone_boost"] = burned * inv_spt_ro[rl]
						var fidx: int = r5_fidx[r5]
						m_fill_sum[fidx] += fill
						m_fill_n[fidx] += 1
					soa_purses[i] = purse
		if not soa_purses.is_empty():
			_soa_purses_buf = soa_purses
		if not soa_old_purses.is_empty():
			_soa_old_purses_buf = soa_old_purses
		if not soa_mult.is_empty():
			_soa_mult_buf = soa_mult
		_scb_turnover = m_turnover
		_scb_fill_sum = m_fill_sum
		_scb_comm_left = m_comm_left
		_scb_comm_paid = m_comm_paid
		_scb_burned = m_burned
		_scb_fill_n = m_fill_n
		idx["soa_has_lt_key"] = tracked_old_purses
		if not used_native_cached and not used_mode2_failed_no_recs:
			idx["soa_purses"] = _soa_purses_buf
			if tracked_old_purses:
				idx["soa_old_purses"] = _soa_old_purses_buf
	if not use_soa_path or used_mode2_failed_no_recs:
		if used_mode2_failed_no_recs:
			var bmix_k_fb: Array = bmix.keys()
			if _scb_bmix_vals.size() < bmix_k_fb.size():
				_scb_bmix_vals.resize(bmix_k_fb.size())
			for bi in bmix_k_fb.size():
				_scb_bmix_vals[bi] = float(bmix[bmix_k_fb[bi]])
			for r in db.all("regions"):
				var rid_fb: String = str(r.id)
				var mi_v_fb: Variant = reg_to_mi.get(rid_fb)
				if mi_v_fb == null:
					continue
				var mi_fb: int = int(mi_v_fb)
				var pi_fb: Dictionary = r.get("price_index", {})
				var pi_empty_fb: bool = pi_fb.is_empty()
				var arr_fb := PackedFloat64Array()
				arr_fb.resize(r_cnt)
				for rl in r_cnt:
					arr_fb[rl] = _basket_cost_pi(_scb_basket_f[rl], pi_fb, pi_empty_fb, bmix_k_fb)
				var mf_b0_fb: int = mi_fb * r_cnt
				reg_pack[rid_fb] = [mi_fb, arr_fb, _scb_m_comm_pay.slice(mf_b0_fb, mf_b0_fb + r_cnt)]
		_scb_comm_paid.fill(0.0)
		_scb_fill_n.fill(0)
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
				continue
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, max_rl)
			var purse: float = float(p.get("linh_thach", 0.0))
			var dirty_purse: bool = false
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				if not by_sect.has(sid):
					by_sect[sid] = [p]
				else:
					(by_sect[sid] as Array).append(p)
				var sa: float = (
					_scb_stip_cash[rl]
					if solvent_sects.has(sid)
					else (
						_pay_insolvent_stipend(
							p, sid, _scb_stip_cash[rl], insolvent_mems, insolvent_left, insolvent_paid
						)
						if (has_insolvent and insolvent_left.has(sid))
						else 0.0
					)
				)
				if sa > 0.0:
					purse += sa
					dirty_purse = true
			var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
			var rp_v: Variant = reg_pack.get(rid)
			if rp_v != null:
				var rp: Array = rp_v as Array
				var mi: int = int(rp[0])
				var comm_a: float = minf((rp[2] as PackedFloat64Array)[rl], _scb_comm_left[mi])
				if comm_a > 0.0:
					purse += comm_a
					dirty_purse = true
					_scb_comm_left[mi] -= comm_a
					_scb_comm_paid[mi] += comm_a
				var cost: float = (rp[1] as PackedFloat64Array)[rl]
				var excess: float = maxf(0.0, purse - _scb_res_f[rl])
				var spend: float = minf(cost, excess)
				var paid: float = minf(spend, purse)
				var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
				p["prov"] = prov_max * fill
				var eff_ss_fb: float = 0.0 if (rl >= 2 and paused_regions.has(rid)) else s_spend
				var rem: float = maxf(0.0, purse - paid)
				var burned: float = minf(minf(eff_ss_fb * maxf(0.0, excess - spend), _scb_cap_lt[rl]), rem)
				if paid > 0.0 or burned > 0.0:
					purse = rem - burned
					dirty_purse = true
					_scb_turnover[mi] += paid
					_scb_burned[mi] += burned
				p["stone_boost"] = burned * _scb_inv_spt[rl]
				var fidx: int = mi * r_cnt + rl
				_scb_fill_sum[fidx] += fill
				_scb_fill_n[fidx] += 1
			if dirty_purse:
				p["linh_thach"] = purse

	var has_deserted: bool = false
	var deserted_sects := {}
	for sid in insolvent_left:
		(active_sect_rec[sid] as Dictionary)["treasury"] = float(insolvent_left[sid])
		var paid_s: float = float(insolvent_paid[sid])
		stip_by_sect[sid] = paid_s
		stip_total += paid_s
		if paid_s + 1e-6 < float(insolvent_due[sid]):
			_desert(gd, db, insolvent_mems[sid] as Array)
			has_deserted = true
			deserted_sects[sid] = true
	idx["has_deserted"] = has_deserted
	idx["deserted_sects"] = deserted_sects
	money.book_moved("stipend", stip_total)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": stip_by_sect})
	_Fast.set_season_stip_by_sect(stip_by_sect)

	var comm_total: float = 0.0
	var comm_by_sect := {}
	var bask_total: float = 0.0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var msid: String = str(m.sect_id)
		var slot: Array = m_pool_slot[mi]
		var cp: float = _scb_comm_paid[mi]
		if cp > 0.0 and not slot.is_empty():
			(slot[0] as Dictionary)[slot[1]] = _scb_comm_left[mi]
			money.book_moved("commons_mission", cp)
			comm_total += cp
			comm_by_sect[msid] = float(comm_by_sect.get(msid, 0.0)) + cp
		var turn_m: float = _scb_turnover[mi]
		var burn_m: float = _scb_burned[mi]
		if not slot.is_empty():
			if is_finite(turn_m) and turn_m > 0.0:
				(slot[0] as Dictionary)[slot[1]] = float((slot[0] as Dictionary).get(slot[1], 0.0)) + turn_m
				money.book_moved("basket", turn_m)
			money.book_burned("stones", burn_m)
		else:
			money.book_npc_baskets_and_stones(_Fast.pool_key(msid), turn_m, burn_m)
		var fills: Array = []
		fills.resize(r_cnt)
		var base_f: int = mi * r_cnt
		for rl in r_cnt:
			var cnt_r: int = _scb_fill_n[base_f + rl]
			fills[rl] = 1.0 if cnt_r == 0 else _scb_fill_sum[base_f + rl] / float(cnt_r)
		m["fill"] = fills
		m["turnover"] = float(m.get("turnover_player", 0.0)) + turn_m
		m["turnover_player"] = 0.0
		bask_total += turn_m
	idx["by_sect"] = by_sect
	idx["commons_mission_by_sect"] = comm_by_sect
	idx["commons_mission_pre_by_sect"] = comm_pre_by_sect
	return {"stipends": stip_total, "commons_missions": comm_total, "baskets": bask_total}


static func _index(db: WorldDB, markets: Array = []) -> Dictionary:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var region_market := {}
	var region_msect := {}
	for m in markets:
		for rid in m.regions:
			region_market[rid] = str(m.id)
			region_msect[rid] = str(m.sect_id)
	var place_region := {}
	for pl in db.all("places"):
		place_region[str(pl.id)] = str(pl.get("region_id", ""))
	var by_market := {}
	var by_sect := {}
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var mid: String = str(region_market.get(str(place_region.get(str(p.get("location_id", "")), "")), ""))
		if mid != "":
			if not by_market.has(mid):
				by_market[mid] = [p]
			else:
				(by_market[mid] as Array).append(p)
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			if not by_sect.has(sid):
				by_sect[sid] = [p]
			else:
				(by_sect[sid] as Array).append(p)
	return {"by_market": by_market, "by_sect": by_sect, "place_region": place_region, "region_msect": region_msect}


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(WorldEconomy.FILE)


static func _sect(db: WorldDB, sid: String) -> Dictionary:
	var s: Dictionary = db.get_record("sects", sid)
	return s if not s.is_empty() and str(s.get("status", "")) == "active" else {}


static func _market_sect(db: WorldDB, place: Dictionary) -> String:
	var mid: String = WorldEconomy.market_of_region(db, db.get_record("regions", str(place.get("region_id", ""))))
	return "" if mid == "" else str(db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))


static func _mines(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary = {}) -> float:
	var cfg: Dictionary = _cfg(gd)
	var reg_msect: Dictionary = idx["region_msect"] as Dictionary if idx.has("region_msect") else {}
	var has_reg_map: bool = not reg_msect.is_empty()
	var total: float = 0.0
	var active_sects := {}
	var sect_share := {}
	var cm0: float = float(cfg.money.cm0)
	var one_m_cm0: float = 1.0 - cm0
	var s_max: float = float(cfg.supply.s_max)
	var h_half: float = float(cfg.supply.get("h_half", 6))
	for s in db.all("sects"):
		var af_v: Variant = s.get("auction_fee_income", null)
		if af_v != null:
			var auc_fee: float = float(af_v)
			s["gross_income"] = auc_fee if auc_fee > 0.0 else 0.0
			s["auction_fee_income"] = 0.0
		else:
			s["gross_income"] = 0.0
		if s.get("status", "") == "active":
			var sid: String = str(s.id)
			active_sects[sid] = s
			var lv_v: Variant = s.get("levels", null)
			var h_lv: int = int((lv_v as Dictionary).get("holdings", 0)) if lv_v is Dictionary else 0
			sect_share[sid] = cm0 + one_m_cm0 * (s_max * float(h_lv + 1) / (float(h_lv + 1) + h_half))
	var stash_mine_share: float = float(cfg.money.stash_mine_share)
	var stash_share: float = float(cfg.money.stash_share)
	var stash_m := {}
	var pool_m := {}
	var sect_m := {}
	var m_soa: Dictionary = _Fast.mine_places_soa(db)
	var m_places: Array = m_soa.places
	var m_sites: Array = m_soa.sites
	var m_rids: PackedStringArray = m_soa.rids
	for i in int(m_soa.n):
		var out_v: Variant = (m_sites[i] as Dictionary).get("last_output", null)
		if out_v == null:
			continue
		var out: float = float(out_v)
		if out <= 0.0:
			continue
		var p: Dictionary = m_places[i]
		var ms_v: Variant = reg_msect.get(m_rids[i]) if has_reg_map else _market_sect(db, p)
		var ms: String = ms_v as String if ms_v is String else ("" if ms_v == null else str(ms_v))
		if ms != "":
			var lost: float = out * stash_mine_share
			stash_m[ms] = float(stash_m.get(ms, 0.0)) + lost
			total += lost
			out -= lost
		var hid_v: Variant = p.get("holder", null)
		var holder_v: Variant = active_sects.get(hid_v) if hid_v != null else null
		if holder_v != null:
			var h_amt: float = out * float(sect_share[hid_v])
			(holder_v as Dictionary)["gross_income"] = float((holder_v as Dictionary).gross_income) + h_amt
			if ms != "":
				sect_m[hid_v] = float(sect_m.get(hid_v, 0.0)) + h_amt
				pool_m[ms] = float(pool_m.get(ms, 0.0)) + (out - h_amt)
			else:
				sect_m[hid_v] = float(sect_m.get(hid_v, 0.0)) + out
		elif ms != "":
			var st_amt: float = out * stash_share
			stash_m[ms] = float(stash_m.get(ms, 0.0)) + st_amt
			pool_m[ms] = float(pool_m.get(ms, 0.0)) + (out - st_amt)
		else:
			continue
		total += out
	for ms in stash_m:
		money.mint(_Fast.stash_key(str(ms)), float(stash_m[ms]), "mine")
	for ms in pool_m:
		money.mint(_Fast.pool_key(str(ms)), float(pool_m[ms]), "mine")
	for hid in sect_m:
		money.mint(_Fast.sect_key(str(hid)), float(sect_m[hid]), "mine")
	return total


static func _stipends(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary) -> float:
	var cfg: Dictionary = _cfg(gd)
	var stip: Array = cfg.money.stipend
	var stip_max: int = stip.size() - 1
	var cash_share: float = 1.0 - float(cfg.money.kind_stipend)
	var stip_cash := PackedFloat64Array()
	stip_cash.resize(stip.size())
	for i in stip.size():
		stip_cash[i] = float(stip[i]) * cash_share
	var total: float = 0.0
	var by_sect := {}
	for sid in idx.by_sect:
		var srec: Dictionary = _sect(db, sid)
		if srec.is_empty():
			continue
		var mems: Array = idx.by_sect[sid]
		var left: float = float(srec.get("treasury", 0.0))
		var due: float = 0.0
		var paid: float = 0.0
		for p in mems:
			var amt: float = stip_cash[clampi(int(p.get("realm_index", 0)), 0, stip_max)]
			due += amt
			var n: float = minf(amt, left)
			if n > 0.0:
				p["linh_thach"] = float(p.get("linh_thach", 0.0)) + n
				left -= n
				paid += n
		srec["treasury"] = left
		money.book_moved("stipend", paid)
		by_sect[sid] = paid
		total += paid
		if paid + 1e-6 < due:
			_desert(gd, db, mems)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": by_sect})
	return total


static func _desert(gd: GameData, db: WorldDB, members: Array) -> void:
	var lk: Array = members.filter(func(p): return int(p.get("realm_index", 0)) == 0 and not p.has("cast_key"))
	lk.sort_custom(func(a, b): return str(a.id) < str(b.id))
	for i in int(floor(float(gd.file("sects_members").economy.desert_share) * lk.size())):
		var p: Dictionary = lk[i]
		p["sect_id"] = ""
		p["sect_rank"] = ""
		p["deserted"] = true
		db.put("people", p)


static func _heads_draw(gd: GameData, db: WorldDB, money: MoneyLedger, deferred_pays: Variant = null) -> float:
	var stip: Array = _cfg(gd).money.stipend
	var stip_max: int = stip.size() - 1
	var total: float = 0.0
	var defer: bool = deferred_pays is Array
	var ppl_tbl: Dictionary = db.table_view("people")
	for s in db.all("sects"):
		if s.get("status", "") != "active":
			continue
		var lid_v: Variant = s.get("leader_id", null)
		if lid_v == null:
			continue
		var leader_id: String = lid_v as String if lid_v is String else str(lid_v)
		if leader_id == "":
			continue
		var head_v: Variant = ppl_tbl.get(leader_id)
		if not (head_v is Dictionary):
			continue
		var head: Dictionary = head_v as Dictionary
		if not bool(head.get("alive", false)) or bool(head.get("is_player", false)):
			continue
		var due: float = (
			float(SectPolitics.pulls_of(gd, db, s).get("draw_mult", 1.0))
			* float(stip[clampi(int(head.get("realm_index", 0)), 0, stip_max)])
		)
		var tr: float = float(s.get("treasury", 0.0))
		var paid: float = minf(maxf(0.0, due), tr)
		if paid > 0.0:
			s["treasury"] = tr - paid
			head = db.get_record("people", leader_id)
			if defer:
				(deferred_pays as Array).append([head, paid, leader_id])
			else:
				db.sync_purse(leader_id)
				head["linh_thach"] = float(head.get("linh_thach", 0.0)) + paid
			s["cash_costs"] = float(s.get("cash_costs", 0.0)) + paid
			total += paid
	if total > 0.0:
		money.book_moved("heads_draw", total)
	return total


## Transfers seasonal Compact Dues from peaceful, non-collapsing Great Sects to active [code]compact_keeper[/code]
## Great Sects (data-driven via [code]sects_members.json:politics.compact_keeper[/code]). Capped by available
## treasury above stipend reserve and routed through [method MoneyLedger.transfer] so Formula H conservation holds.
static func compact_dues(gd: GameData, db: WorldDB, money: MoneyLedger) -> float:
	return _Fast.compact_dues(gd, db, money)


## Mission pay of realm [param rl] (Sects F12: base * scale[rl]).
static func mission_pay(gd: GameData, rl: int) -> float:
	var mp: Dictionary = _cfg(gd).money
	return float(mp.mission_base) * float(mp.mission_scale[clampi(rl, 0, mp.mission_scale.size() - 1)])


static func _pay_missions(
	gd: GameData, money: MoneyLedger, payer: String, takers: Array, budget: float, cause: String
) -> float:
	if takers.is_empty() or budget <= 0.0:
		return 0.0
	var mp: Dictionary = _cfg(gd).money
	var m_base: float = float(mp.mission_base)
	var m_scale: Array = mp.mission_scale
	var n_rl: int = m_scale.size()
	var pay_rl := PackedFloat64Array()
	pay_rl.resize(n_rl)
	for rl in n_rl:
		pay_rl[rl] = m_base * float(m_scale[rl])
	var want: float = 0.0
	var each := PackedFloat64Array()
	each.resize(takers.size())
	var rl_max: int = n_rl - 1
	for i in takers.size():
		var amt: float = pay_rl[clampi(int(takers[i].get("realm_index", 0)), 0, rl_max)]
		each[i] = amt
		want += amt
	var f: float = minf(1.0, budget / maxf(want, 1e-9))
	if f < 1.0:
		for i in takers.size():
			each[i] *= f
	return money.pay_out_npcs(payer, takers, each, cause)


static func _commons_missions(
	gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array = []
) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var mp: Dictionary = _cfg(gd).money
	var band: Array = mp.pool_band
	var mid: float = (float(band[0]) + float(band[1])) / 2.0
	var m_base: float = float(mp.mission_base)
	var m_scale: Array = mp.mission_scale
	var rl_max: int = m_scale.size() - 1
	var total: float = 0.0
	var comm_by_sect := {}
	var comm_pre_by_sect := {}
	for m in markets:
		var msid: String = str(m.sect_id)
		var pool: String = "pool:%s" % msid
		var takers: Array = idx.by_market.get(str(m.id), [])
		var pool_now: float = money.balance(pool)
		var pool_start_pre: float = maxf(pool_now, float(m.get("pool_start_of_season", 0.0)))
		var want_m: float = 0.0
		for t in takers:
			want_m += m_base * float(m_scale[clampi(int((t as Dictionary).get("realm_index", 0)), 0, rl_max)])
		var comm_pre_m: float = minf(pool_start_pre / mid, want_m) if want_m > 0.0 and pool_start_pre > 0.0 else 0.0
		if comm_pre_m > 0.0:
			comm_pre_by_sect[msid] = float(comm_pre_by_sect.get(msid, 0.0)) + comm_pre_m
		var paid_m: float = _pay_missions(
			gd, money, pool, takers, pool_now / mid, "commons_mission"
		)
		total += paid_m
		if paid_m > 0.0:
			comm_by_sect[msid] = float(comm_by_sect.get(msid, 0.0)) + paid_m
	idx["commons_mission_by_sect"] = comm_by_sect
	idx["commons_mission_pre_by_sect"] = comm_pre_by_sect
	return total


## Default soft reserve floor in seasons of commons-mission cash cover kept on `pool:<sect_id>`
## against `_workshop_fuel`, `_market_income`, and out-of-tick player/event debits so loose cultivators are never starved.
const _DEFAULT_POOL_RESERVE_SEASONS := 2.06


static func _pool_reserve_floors(gd: GameData, idx: Dictionary, markets: Array = []) -> Dictionary:
	return _Fast.pool_reserve_floors(_cfg(gd), _DEFAULT_POOL_RESERVE_SEASONS, idx, markets)


static func _baskets(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array = []) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var m_cfg: Dictionary = cfg.money
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_rl: int = r_cnt - 1
	var res_arr: Array = m_cfg.reserve_by_realm
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var rate_arr: Array = m_cfg.npc_rate_ref
	var spt_arr: Array = m_cfg.spt
	var absorb_cap: float = float(m_cfg.absorb_cap)
	var res_f := PackedFloat64Array()
	var rate_f := PackedFloat64Array()
	var spt_f := PackedFloat64Array()
	var cap_lt := PackedFloat64Array()
	res_f.resize(r_cnt)
	rate_f.resize(r_cnt)
	spt_f.resize(r_cnt)
	cap_lt.resize(r_cnt)
	for rl in r_cnt:
		res_f[rl] = float(res_arr[mini(rl, res_arr.size() - 1)])
		rate_f[rl] = float(rate_arr[mini(rl, rate_arr.size() - 1)])
		spt_f[rl] = float(spt_arr[mini(rl, spt_arr.size() - 1)])
		cap_lt[rl] = absorb_cap * rate_f[rl] * spt_f[rl]
	var cost_by_reg := {}
	for r in db.all("regions"):
		var pi: Dictionary = r.get("price_index", {})
		var arr := PackedFloat64Array()
		arr.resize(r_cnt)
		for rl in r_cnt:
			arr[rl] = EconomyRules.basket_cost(cfg, rl, pi)
		cost_by_reg[str(r.id)] = arr
	var fallback_costs := PackedFloat64Array()
	fallback_costs.resize(r_cnt)
	for rl in r_cnt:
		fallback_costs[rl] = EconomyRules.basket_cost(cfg, rl, {})
	var paused_regions: Dictionary = _MarketAuctions.s_spend_paused_regions(db) if db.count("auctions") > 0 else {}
	var place_costs := {}
	var place_paused := {}
	for pid_k in idx.get("place_region", {}):
		var rid_k: String = str(idx.place_region[pid_k])
		place_costs[pid_k] = cost_by_reg.get(rid_k, fallback_costs)
		if paused_regions.has(rid_k):
			place_paused[pid_k] = true
	var total: float = 0.0
	for m in markets:
		var sum_fill: Array = []
		sum_fill.resize(r_cnt)
		sum_fill.fill(0.0)
		var n: Array = []
		n.resize(r_cnt)
		n.fill(0)
		var turnover: float = 0.0
		var stones_burned: float = 0.0
		for p in idx.by_market.get(str(m.id), []):
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, max_rl)
			var loc_p: String = str(p.get("location_id", ""))
			var cost: float = (place_costs.get(loc_p, fallback_costs) as PackedFloat64Array)[rl]
			var purse: float = float(p.get("linh_thach", 0.0))
			var excess: float = maxf(0.0, purse - res_f[rl])
			var spend: float = minf(cost, excess)
			var paid: float = minf(spend, purse)
			var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
			p["prov"] = prov_max * fill
			var eff_ss: float = 0.0 if (rl >= 2 and place_paused.has(loc_p)) else s_spend
			var rem: float = maxf(0.0, purse - paid)
			var burned: float = minf(minf(eff_ss * maxf(0.0, excess - spend), cap_lt[rl]), rem)
			if paid > 0.0 or burned > 0.0:
				p["linh_thach"] = rem - burned
				turnover += paid
				stones_burned += burned
			p["stone_boost"] = 0.0 if rate_f[rl] <= 0.0 else burned / spt_f[rl] / rate_f[rl]
			sum_fill[rl] = float(sum_fill[rl]) + fill
			n[rl] = int(n[rl]) + 1
		money.book_npc_baskets_and_stones("pool:%s" % str(m.sect_id), turnover, stones_burned)
		var fills: Array = []
		for rl in r_cnt:
			fills.append(1.0 if int(n[rl]) == 0 else float(sum_fill[rl]) / float(n[rl]))
		m["fill"] = fills
		m["turnover"] = float(m.get("turnover_player", 0.0)) + turnover
		m["turnover_player"] = 0.0
		total += turnover
	return total


static func _workshop_fuel(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	markets: Array = [],
	pool_reserve_by_sect: Dictionary = {}
) -> Dictionary:
	return _Fast.workshop_fuel(gd, db, money, _cfg(gd) if gd != null else {}, markets, pool_reserve_by_sect)


static func _market_income(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	markets: Array = [],
	idx: Dictionary = {},
	pool_reserve_by_sect: Dictionary = {}
) -> float:
	return _Fast.market_income(gd, db, money, _cfg(gd), markets, idx, pool_reserve_by_sect)


static func _all_v_own_shares(gd: GameData, db: WorldDB, markets: Array) -> Dictionary:
	return _Fast.all_v_own_shares(gd, db, markets, {}, true) as Dictionary


static func _treasury_rule(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	idx: Dictionary,
	year: int = 0,
	season_i: int = 0,
	provs_by_payer_opt: Variant = null
) -> float:
	idx.erase("miss_pay_s5")
	var cfg: Dictionary = _cfg(gd)
	var stip_v: Variant = _Fast.get_season_stip_by_sect()
	var stip: Dictionary = (
		stip_v as Dictionary
		if stip_v is Dictionary
		else db.peek_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	)
	var members: Dictionary = idx["by_sect"] as Dictionary if idx.has("by_sect") else {}
	var provs_by_payer: Variant = (
		provs_by_payer_opt
		if (provs_by_payer_opt is Dictionary and not (provs_by_payer_opt as Dictionary).is_empty())
		else null
	)
	var rm_mult: float = float(cfg.money.reserve_mult)
	var def_inv_frac: float = float(cfg.money.inv_frac)
	var inv_miss_f: float = float(cfg.money.inv_miss)
	var goods_frac_f: float = float(cfg.demand.goods_frac)
	var inv_s: Array = []
	var inv_sid := PackedStringArray()
	var inv_pl: Array = []
	var inv_miss := PackedFloat64Array()
	var inv_track := PackedFloat64Array()
	var inv_tkind := PackedFloat64Array()
	var inv_tcash := PackedFloat64Array()
	var inv_res := PackedFloat64Array()
	var inv_tr0 := PackedFloat64Array()
	for s in db.all("sects"):
		if s.get("status", "") != "active":
			continue
		var sid: String = str(s.id)
		var tr_bal: float = float(s.get("treasury", 0.0))
		var reserve_v: float = (1.0 + rm_mult) * (float(stip.get(sid, 0.0)) + float(s.get("cash_costs", 0.0)))
		if tr_bal <= reserve_v:
			continue
		var pl: Dictionary = SectPolitics.pulls_of(gd, db, s)
		var inv_v: float = (tr_bal - reserve_v) * float(pl.get("invest_share", def_inv_frac))
		if inv_v <= 0.0:
			continue
		var miss_v: float = inv_v * inv_miss_f
		var track_v: float = inv_v - miss_v
		var track_cash_v: float = track_v * (1.0 - goods_frac_f)
		inv_s.append(s)
		inv_sid.append(sid)
		inv_pl.append(pl)
		inv_miss.append(miss_v)
		inv_track.append(track_v)
		inv_tkind.append(track_v - track_cash_v)
		inv_tcash.append(track_cash_v)
		inv_res.append(reserve_v)
		inv_tr0.append(tr_bal)
	var n_inv: int = inv_s.size()
	if n_inv == 0:
		return 0.0

	var use_soa_tr: bool = (
		members.is_empty()
		and (idx.has("soa_recs") or bool(idx.get("native_money_world_cached", false)))
		and idx.has("sect_realm_counts")
	)
	var sid_to_idx: Dictionary = idx.soa_sid_to_idx if use_soa_tr else {}
	if use_soa_tr:
		var sect_ids: PackedStringArray = idx.soa_sect_ids
		var sect_rc: Dictionary = idx.sect_realm_counts
		var n_sects: int = sect_ids.size()
		var r_cnt_tr: int = maxi(1, gd.realms().size())
		var m_base: float = float(cfg.money.mission_base)
		var m_scale: Array = cfg.money.mission_scale
		if _tr_pay_rl.size() < r_cnt_tr:
			_tr_pay_rl.resize(r_cnt_tr)
		for rl in r_cnt_tr:
			_tr_pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale.size() - 1)])
		if _tr_miss_active.size() < n_sects:
			_tr_miss_active.resize(n_sects)
			_tr_miss_left.resize(n_sects)
			_tr_miss_paid.resize(n_sects)
			_tr_mem_counts.resize(n_sects)
		if _tr_miss_pay_1.size() < n_sects * r_cnt_tr + 1:
			_tr_miss_pay_1.resize(n_sects * r_cnt_tr + 1)
		_tr_miss_active.fill(0)
		_tr_miss_pay_1.fill(0.0)
		_tr_miss_left.fill(0.0)
		_tr_miss_paid.fill(0.0)
		_tr_mem_counts.fill(0)
		var any_miss: bool = false
		var deserted_sects: Dictionary = idx["deserted_sects"] as Dictionary if idx.has("deserted_sects") else {}
		var miss_abundant: bool = true
		for ii in n_inv:
			var s: Dictionary = inv_s[ii]
			var sid: String = inv_sid[ii]
			var si_v: Variant = sid_to_idx.get(sid)
			if si_v == null:
				continue
			var si: int = int(si_v)
			if not deserted_sects.is_empty() and deserted_sects.has(sid):
				miss_abundant = false
			var cnt_v: Variant = sect_rc.get(sid)
			var cnt_tot: int = 0
			var want: float = 0.0
			var cnt_a: Array = cnt_v as Array if cnt_v is Array else []
			var n_cnt_a: int = mini(r_cnt_tr, cnt_a.size())
			for rl in n_cnt_a:
				var c_r: int = int(cnt_a[rl])
				cnt_tot += c_r
				want += float(c_r) * _tr_pay_rl[rl]
			_tr_mem_counts[si] = cnt_tot
			var budget_m: float = inv_miss[ii]
			var tr_now: float = float(s.get("treasury", 0.0))
			_tr_miss_left[si] = tr_now
			if cnt_tot > 0 and budget_m > 0.0 and tr_now > 0.0 and want > 0.0:
				var f: float = minf(1.0, budget_m / maxf(want, 1e-9))
				var s5_b: int = si * r_cnt_tr + 1
				var exact_paid: float = 0.0
				for rl in n_cnt_a:
					var mp_r: float = _tr_pay_rl[rl] * f
					_tr_miss_pay_1[s5_b + rl] = mp_r
					exact_paid += float(int(cnt_a[rl])) * mp_r
				if exact_paid > tr_now - 1e-4:
					miss_abundant = false
				else:
					_tr_miss_paid[si] = exact_paid
					_tr_miss_left[si] = tr_now - exact_paid
				_tr_miss_active[si] = 1
				any_miss = true
		if any_miss:
			var use_purses: bool = idx.has("soa_purses") or idx.has("native_money_cached")
			if use_purses and miss_abundant and (idx.has("soa_s5") or bool(idx.get("native_money_world_cached", false))):
				idx["miss_pay_s5"] = _tr_miss_pay_1
			else:
				if idx.has("native_money_cached"):
					idx["soa_purses"] = _WorldSimBackend.get_money_cached_purses(int(idx["native_money_cached"]))
					idx.erase("native_money_cached")
					idx.erase("native_money_world_cached")
				var check_dead: bool = bool(idx.get("soa_has_deaths", false))
				var has_des: bool = bool(idx.get("has_deserted", false))
				for ii in n_inv:
					var si_v2: Variant = sid_to_idx.get(inv_sid[ii])
					if si_v2 != null:
						_tr_miss_left[int(si_v2)] = float((inv_s[ii] as Dictionary).get("treasury", 0.0))
						_tr_miss_paid[int(si_v2)] = 0.0
				var s_purses_fb: PackedFloat64Array = idx.soa_purses if use_purses else _Fast.empty_f64()
				if idx.has("soa_recs"):
					var soa_recs: Array = idx.soa_recs
					var soa_sect: PackedInt32Array = idx.soa_sect
					var soa_rl: PackedInt32Array = idx.soa_rl
					for i in soa_recs.size():
						var si: int = soa_sect[i]
						if si >= 0 and _tr_miss_active[si] == 1:
							var p: Dictionary = soa_recs[i]
							if (check_dead and not bool(p.alive)) or (has_des and str(p.get("sect_id", "")) == ""):
								continue
							var amt: float = minf(_tr_miss_pay_1[si * r_cnt_tr + soa_rl[i] + 1], _tr_miss_left[si])
							if amt > 0.0:
								if use_purses:
									s_purses_fb[i] += amt
								else:
									p["linh_thach"] = float(p.get("linh_thach", 0.0)) + amt
								_tr_miss_left[si] -= amt
								_tr_miss_paid[si] += amt
				else:
					var act_sl: PackedInt32Array = idx.get("money_active_slots", _Fast.empty_i32()) as PackedInt32Array
					var sr_tr: Array = db.slot_records_view()
					var s2_rl_tr: PackedInt32Array = db.s2_realm_view()
					var s2_si_tr: PackedInt32Array = db.agency_soa_view().get("s2_sect_idx", _Fast.empty_i32()) as PackedInt32Array
					var m2_rem_tr: Array = _Fast.build_mode2_remaps(db, sect_ids, idx.soa_reg_ids as PackedStringArray, r_cnt_tr)
					var s5_map_tr: PackedInt32Array = (m2_rem_tr[0] as PackedInt32Array) if not m2_rem_tr.is_empty() else _Fast.empty_i32()
					for i in act_sl.size():
						var sl_i: int = act_sl[i]
						if sl_i < 0 or sl_i >= sr_tr.size() or not (sr_tr[sl_i] is Dictionary):
							continue
						var si_raw: int = s2_si_tr[sl_i] if sl_i < s2_si_tr.size() else -1
						var si_tr: int = si_raw
						if not s5_map_tr.is_empty():
							var base_tr: int = s5_map_tr[si_raw] if (si_raw >= 0 and si_raw < s5_map_tr.size()) else 0
							si_tr = int((base_tr - 1) / r_cnt_tr) if base_tr >= 1 else -1
						if si_tr >= 0 and si_tr < n_sects and _tr_miss_active[si_tr] == 1:
							var p_tr: Dictionary = sr_tr[sl_i] as Dictionary
							if (check_dead and not bool(p_tr.alive)) or (has_des and str(p_tr.get("sect_id", "")) == ""):
								continue
							var rl_tr: int = clampi(s2_rl_tr[sl_i], 0, r_cnt_tr - 1) if sl_i < s2_rl_tr.size() else 0
							var amt_tr: float = minf(_tr_miss_pay_1[si_tr * r_cnt_tr + rl_tr + 1], _tr_miss_left[si_tr])
							if amt_tr > 0.0:
								if use_purses and i < s_purses_fb.size():
									s_purses_fb[i] += amt_tr
								else:
									p_tr["linh_thach"] = float(p_tr.get("linh_thach", 0.0)) + amt_tr
								_tr_miss_left[si_tr] -= amt_tr
								_tr_miss_paid[si_tr] += amt_tr
				if use_purses:
					idx["soa_purses"] = s_purses_fb

	var total: float = 0.0
	var tot_miss_moved: float = 0.0
	var tot_works_burned: float = 0.0
	var tot_gp_burned: float = 0.0
	var has_gp_cfg: bool = gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE)
	var gp_ctx: Variant = GreatProjects.build_allocation_ctx(db) if has_gp_cfg else null
	var free_levels_map: Variant = null
	for ii in n_inv:
		var s: Dictionary = inv_s[ii]
		var sid: String = inv_sid[ii]
		var pl: Dictionary = inv_pl[ii]
		var paid: float = 0.0
		var mem_n: int = 0
		var tr_after: float
		if use_soa_tr:
			tr_after = float(s.get("treasury", 0.0))
			var si_v: Variant = sid_to_idx.get(sid)
			if si_v != null:
				var si: int = int(si_v)
				paid = _tr_miss_paid[si]
				mem_n = _tr_mem_counts[si]
				tr_after = _tr_miss_left[si]
				tot_miss_moved += paid
		else:
			var mems: Array = members.get(sid, [])
			paid = _pay_missions(gd, money, _Fast.sect_key(sid), mems, inv_miss[ii], "treasury_mission")
			mem_n = mems.size()
			tr_after = float(s.get("treasury", 0.0))
		var burned: float = minf(maxf(0.0, inv_tcash[ii]), tr_after)
		s["treasury"] = tr_after - burned
		var gp_alloc: float = 0.0
		var gp_cash: float = 0.0
		if has_gp_cfg and burned > 0.0:
			var gp_res: Dictionary = GreatProjects.plan_sect_allocation(
				gd, db, s, inv_track[ii], burned, goods_frac_f,
				inv_res[ii], inv_tr0[ii], year, season_i, provs_by_payer, gp_ctx
			)
			gp_alloc = float(gp_res.npc_alloc)
			gp_cash = float(gp_res.gp_cash)
		tot_gp_burned += gp_cash
		tot_works_burned += (burned - gp_cash)
		s["kind_due"] = float(s.get("kind_due", 0.0)) + inv_tkind[ii]
		var track_rem: float = maxf(0.0, inv_track[ii] - gp_alloc)
		var works: float = 0.0
		var ft: String = str(pl.get("first_track", ""))
		if SectEconomy.invest_track(gd, s, ft) == "holdings":
			if provs_by_payer == null:
				provs_by_payer = ProvinceBuildings.provinces_by_payer(db)
			if free_levels_map == null:
				free_levels_map = SectEconomy.free_levels_by_sect(gd, db)
			works = SectWorks.build_best(
				gd, db, s, track_rem, year, season_i, mem_n,
				(provs_by_payer as Dictionary).get(sid, []), (free_levels_map as Dictionary).get(sid)
			)
		var rem_inv: float = maxf(0.0, track_rem - works)
		SectEconomy.invest(gd, s, rem_inv, ft)
		if rem_inv > 0.0 and free_levels_map != null:
			var lid_i: String = str(s.get("lord_id", ""))
			if lid_i != "":
				(free_levels_map as Dictionary).erase(lid_i)
		total += paid + burned
	if tot_miss_moved > 0.0:
		money.book_moved("treasury_mission", tot_miss_moved)
	if tot_works_burned > 0.0:
		money.book_burned("works", tot_works_burned)
	if tot_gp_burned > 0.0:
		money.book_burned("burn_great_project", tot_gp_burned)
	return total


## Settles a dead NPC's purse (Formula H's heirless burn): to the heir (Inheritance.heir_of) if any; else to the sect's
## treasury if a member; else lost_frac burns and the rest goes to the lost-stash pool of the market where they died.
## When [param defer_ht_estate] is true and a non-beast Soul Formation (`realm_index >= 4`) cultivator dies heirless
## and sectless, holds the purse on `npc:<id>` with `_ht_heirless_estate` so S10b `DynamicAgesEngine` can divert it
## strictly via `MoneyLedger.transfer()` into the resulting `ht_fall` ruin stash (zero stones minted).
static func settle_death(
	gd: GameData, db: WorldDB, money: MoneyLedger, dead: Dictionary, heir_id: String, defer_ht_estate: bool = false
) -> void:
	db.sync_purse(str(dead.get("id", "")))
	var purse: float = float(dead.get("linh_thach", 0.0))
	if purse <= 0.0:
		return
	var who: String = "npc:%s" % str(dead.id)
	if heir_id != "" and db.has_record("people", heir_id):
		var heir_rec: Dictionary = db.peek_record("people", heir_id)
		if bool(heir_rec.get("alive", false)):
			if bool(heir_rec.get("is_player", false)):
				if money.player != null:
					money.transfer(who, MoneyLedger.PLAYER, purse, "inheritance")
					if money.balance(who) <= 1e-6:
						return
			else:
				money.transfer(who, "npc:%s" % heir_id, purse, "inheritance")
				return
	var rem: float = money.balance(who)
	if rem <= 0.0:
		return
	var sid: String = str(dead.get("sect_id", ""))
	if sid != "" and not _sect(db, sid).is_empty():
		money.transfer(who, "sect:%s" % sid, rem, "inheritance")
		return
	if defer_ht_estate and not bool(dead.get("is_beast", false)) and int(dead.get("realm_index", 0)) >= 4:
		dead["_ht_heirless_estate"] = rem
		return
	money.burn(who, rem * float(_cfg(gd).money.lost_frac), "heirless")
	var ms: String = _market_sect(db, db.get_record("places", str(dead.get("location_id", ""))))
	if ms != "":
		money.transfer(who, "stash:%s" % ms, money.balance(who), "heirless")
	else:
		money.burn(who, money.balance(who), "heirless")
