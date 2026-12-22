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

static var _mine_places_cache: Dictionary = {}
static var _site_places_cache: Dictionary = {}
static var _wf_hall_meta_cache: Dictionary = {}
static var _soa_purses_buf := PackedFloat64Array()
static var _soa_old_purses_buf := PackedFloat64Array()
static var _soa_mult_buf := PackedFloat64Array()
static var _soa_alive_buf := PackedByteArray()
static var _scb_insolv_left_buf := PackedFloat64Array()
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
static var _scb_stip_cash := PackedFloat64Array()
static var _scb_pay_rl := PackedFloat64Array()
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
static var _scb_sect_insolv := PackedByteArray()
static var _vos_sect_ids := PackedStringArray()
static var _vos_mi_sect := PackedStringArray()
static var _vos_mi_sidx := PackedInt32Array()
static var _vos_tot_m := PackedFloat64Array()
static var _vos_flat_ms := PackedFloat64Array()
static var _vos_ridx_to_mi := PackedInt32Array()
static var _tr_pay_rl := PackedFloat64Array()
static var _tr_miss_active := PackedByteArray()
static var _tr_miss_pay_1 := PackedFloat64Array()
static var _tr_miss_left := PackedFloat64Array()
static var _tr_miss_paid := PackedFloat64Array()
static var _tr_mem_counts := PackedInt32Array()


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_mine_places_cache.erase(db_id)
	_site_places_cache.erase(db_id)


static func _mine_places(db: WorldDB) -> Array:
	var db_id: int = db.get_instance_id()
	var n_pl: int = db.count("places")
	var hit: Variant = _mine_places_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pl:
		return (hit as Array)[1] as Array
	var out: Array = []
	for p in db.all("places"):
		if p.has("site") and str(p.site.get("kind", "")) == "linh_thach":
			out.append(p)
	_mine_places_cache[db_id] = [n_pl, out]
	return out


static func _site_places_soa(gd: GameData, db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var n_pl: int = db.count("places")
	var n_reg: int = db.count("regions")
	var hit: Variant = _site_places_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pl and int((hit as Array)[2]) == n_reg:
		return (hit as Array)[1] as Dictionary
	var unit: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var rid_to_ridx := {}
	var reg_ids := PackedStringArray()
	for r in db.all("regions"):
		rid_to_ridx[str(r.id)] = reg_ids.size()
		reg_ids.append(str(r.id))
	var sp: Array = []
	var sridx := PackedInt32Array()
	var ssd: Array = []
	var shd: Array = []
	var suv := PackedFloat64Array()
	for p in db.all("places"):
		var s_v: Variant = p.get("site")
		var h_v: Variant = p.get("herb_site")
		var hs: bool = s_v is Dictionary
		var hh: bool = h_v is Dictionary
		if hs or hh:
			sp.append(p)
			sridx.append(int(rid_to_ridx.get(str(p.get("region_id", "")), -1)))
			ssd.append(s_v if hs else null)
			shd.append(h_v if hh else null)
			suv.append(float(unit.get(str((s_v as Dictionary).get("resource", "")), 1)) if hs else 0.0)
	var d := {"p": sp, "ridx": sridx, "reg_ids": reg_ids, "sd": ssd, "hd": shd, "uv": suv, "n": sp.size()}
	_site_places_cache[db_id] = [n_pl, d, n_reg]
	return d


static func _flush_deferred_purses(db: WorldDB, idx: Dictionary, deferred_head_pays: Array) -> void:
	var s_recs: Array = idx.soa_recs
	var check_dead_f: bool = bool(idx.get("soa_has_deaths", false))
	var final_purses_out := PackedFloat64Array()
	var used_native_flush: bool = false
	var mp_s5_n: PackedFloat64Array = idx.miss_pay_s5 if idx.has("miss_pay_s5") else PackedFloat64Array()
	var s_s5_n: PackedInt32Array = idx.soa_s5 if (not mp_s5_n.is_empty() and idx.has("soa_s5")) else PackedInt32Array()
	if idx.has("native_money_cached") and not s_recs.is_empty():
		var cached_res: Dictionary = _WorldSimBackend.flush_money_purses_cached({
			"db_id": int(idx["native_money_cached"]), "soa_recs": s_recs, "soa_s5": s_s5_n, "miss_pay_s5": mp_s5_n,
		})
		if not cached_res.is_empty():
			used_native_flush = true
			final_purses_out = cached_res.purses
	if not used_native_flush:
		var s_purses: PackedFloat64Array = idx.soa_purses if idx.has("soa_purses") else _WorldSimBackend.get_money_cached_purses(int(idx.get("native_money_cached", 0)))
		var skip_unchanged: bool = bool(idx.get("soa_has_lt_key", false)) and idx.has("soa_old_purses")
		var s_old_purses: PackedFloat64Array = idx.soa_old_purses if skip_unchanged else PackedFloat64Array()
		if _WorldSimBackend.is_native_available() and not s_recs.is_empty():
			var s_alive_n: PackedByteArray = idx.get("soa_alive_mask", PackedByteArray()) if check_dead_f else PackedByteArray()
			var miss_res: Dictionary = _WorldSimBackend.apply_mission_payouts_and_sum(s_purses, s_old_purses, s_s5_n, mp_s5_n, s_alive_n)
			if not miss_res.is_empty():
				used_native_flush = true
				final_purses_out = miss_res.purses
				for ci in miss_res.changed_indices as PackedInt32Array:
					(s_recs[ci] as Dictionary)["linh_thach"] = final_purses_out[ci]
		if not used_native_flush:
			if idx.has("miss_pay_s5"):
				var mp_s5: PackedFloat64Array = idx.miss_pay_s5
				var s_s5: PackedInt32Array = idx.soa_s5
				idx.erase("soa_purses")
				_soa_purses_buf = PackedFloat64Array()
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if check_dead_f and pv <= -1e29:
						continue
					var np: float = pv + mp_s5[s_s5[i]]
					s_purses[i] = np
					if not skip_unchanged or np != s_old_purses[i]:
						(s_recs[i] as Dictionary)["linh_thach"] = np
				_soa_purses_buf = s_purses
			else:
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if check_dead_f and pv <= -1e29:
						continue
					if not skip_unchanged or pv != s_old_purses[i]:
						(s_recs[i] as Dictionary)["linh_thach"] = pv
			final_purses_out = s_purses
	var head_upd: Dictionary = {}
	var pslot_m: Dictionary = db.person_slots_view()
	var head_slots_ok: bool = db.are_person_slots_ready() and idx.has("soa_slot")
	for hp in deferred_head_pays:
		var h_rec: Dictionary = hp[0]
		var hid: String = str(h_rec.get("id", ""))
		if hid != "":
			db.sync_purse(hid)
			h_rec = db.get_record("people", hid)
		var new_hb: float = float(h_rec.get("linh_thach", 0.0)) + float(hp[1])
		h_rec["linh_thach"] = new_hb
		if head_slots_ok:
			var hsl_v: Variant = pslot_m.get(h_rec.get("id"))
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
		if db.is_agency_native_ready() and idx.has("soa_slot"):
			_WorldSimBackend.sync_agency_purses_from_s7(
				db.get_instance_id(), idx["soa_slot"] as PackedInt32Array, final_purses_out, head_upd
			)
		elif db.is_agency_native_ready():
			db.mark_all_ag_purses_dirty()
	else:
		idx.erase("final_purses")
		idx.erase("head_purse_updates")
		if db.is_agency_native_ready():
			db.mark_all_ag_purses_dirty()
	for k in ["soa_purses", "soa_old_purses", "soa_alive_mask", "miss_pay_s5", "native_money_cached", "defer_native_purses"]:
		idx.erase(k)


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
	out["mines"] = _mines(gd, db, money, idx)
	var use_deferred_purse: bool = bool(idx.get("fused_only", false)) and idx.has("soa_recs")
	if use_deferred_purse: idx["defer_native_purses"] = true
	if bool(idx.get("fused_only", false)):
		var fused: Dictionary = _stipends_commons_baskets(gd, db, money, idx, markets)
		out["stipends"] = float(fused.stipends)
		out["commons_missions"] = float(fused.commons_missions)
		out["baskets"] = float(fused.baskets)
	else:
		out["stipends"] = _stipends(gd, db, money, idx)
		out["commons_missions"] = _commons_missions(gd, db, money, idx, markets)
		out["baskets"] = _baskets(gd, db, money, idx, markets)
	var pool_reserve_floors: Dictionary = _pool_reserve_floors(gd, idx, markets)
	idx.erase("commons_mission_by_sect")
	idx.erase("commons_mission_pre_by_sect")
	var wf: Dictionary = _workshop_fuel(gd, db, money, markets, pool_reserve_floors)
	out["workshop_fuel"] = wf
	out["talisman_npc_ink"] = float(wf["talisman"])
	out["market_income"] = _market_income(gd, db, money, markets, idx, pool_reserve_floors)
	out["sects"] = SectEconomy.season(gd, db, money)
	var provs_box: Array = []
	out["works_upkeep"] = SectWorks.upkeep(gd, db, money, provs_box)
	var provs_by_payer: Variant = provs_box[0] if not provs_box.is_empty() else null
	var deferred_head_pays: Variant = [] if use_deferred_purse else null
	out["heads_draw"] = _heads_draw(gd, db, money, deferred_head_pays)
	out["compact_dues"] = compact_dues(gd, db, money)
	out["invest"] = _treasury_rule(gd, db, money, idx, year, season_i, provs_by_payer)
	if use_deferred_purse and (idx.has("soa_purses") or idx.has("native_money_cached")):
		_flush_deferred_purses(db, idx, deferred_head_pays as Array)
	WorldEconomy.snapshot_pool_starts(db, money, markets)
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
	gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array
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

	var sect_rc: Dictionary = idx.get("sect_realm_counts", {})
	var heads_np: Dictionary = idx.get("nonplayer_heads_by_region", idx.get("heads_by_region", {}))
	var need_sect_rc: bool = not idx.has("sect_realm_counts")
	var need_heads_np: bool = not idx.has("nonplayer_heads_by_region") and not idx.has("heads_by_region")
	if need_sect_rc or need_heads_np:
		if need_sect_rc:
			sect_rc = {}
		if need_heads_np:
			heads_np = {}
		var pr_map: Dictionary = idx.get("place_region", {})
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
		if str(s.get("status", "")) != "active":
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
	var m_comm_pay: Array = []
	var m_pool_slot: Array = []
	if _scb_comm_left.size() < n_markets:
		_scb_comm_left.resize(n_markets)
		_scb_comm_paid.resize(n_markets)
		_scb_turnover.resize(n_markets)
		_scb_burned.resize(n_markets)
	if _scb_fill_sum.size() < n_markets * r_cnt:
		_scb_fill_sum.resize(n_markets * r_cnt)
		_scb_fill_n.resize(n_markets * r_cnt)
	_scb_fill_sum.fill(0.0)
	_scb_fill_n.fill(0)
	var reg_to_mi := {}
	var m_comm_abundant: bool = true
	var comm_pre_by_sect := {}
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var msid_p: String = str(m.sect_id)
		var slot: Array = money.slot_of("pool:%s" % msid_p)
		m_pool_slot.append(slot)
		var pool_bal: float = float(slot[0].get(slot[1], 0.0)) if not slot.is_empty() else 0.0
		var budget: float = pool_bal / mid_band
		var want: float = 0.0
		var base_f: int = mi * r_cnt
		for rid in m.regions:
			reg_to_mi[rid] = mi
			var hr: Variant = heads_np.get(rid)
			if hr is Array:
				for rl in mini(r_cnt, (hr as Array).size()):
					var cnt_rl: int = int((hr as Array)[rl])
					_scb_fill_n[base_f + rl] += cnt_rl
					want += float(cnt_rl) * _scb_pay_rl[rl]
		var pool_start_pre: float = maxf(pool_bal, float(m.get("pool_start_of_season", 0.0)))
		var comm_pre_m: float = minf(pool_start_pre / mid_band, want) if want > 0.0 and pool_start_pre > 0.0 else 0.0
		if comm_pre_m > 0.0:
			comm_pre_by_sect[msid_p] = float(comm_pre_by_sect.get(msid_p, 0.0)) + comm_pre_m
		var f: float = minf(1.0, budget / maxf(want, 1e-9)) if budget > 0.0 and want > 0.0 else 0.0
		if want * f > pool_bal - 1e-4:
			m_comm_abundant = false
		var carr := PackedFloat64Array()
		carr.resize(r_cnt)
		var exact_comm_m: float = 0.0
		for rl in r_cnt:
			var cp_r: float = _scb_pay_rl[rl] * f
			carr[rl] = cp_r
			exact_comm_m += float(_scb_fill_n[base_f + rl]) * cp_r
		m_comm_pay.append(carr)
		_scb_comm_left[mi] = pool_bal
		_scb_comm_paid[mi] = exact_comm_m
		_scb_turnover[mi] = 0.0
		_scb_burned[mi] = 0.0

	var bmix: Dictionary = cfg.classes.bmix
	var basket_arr: Array = cfg.demand.basket
	var basket_max: int = basket_arr.size() - 1
	if _scb_basket_f.size() < r_cnt:
		_scb_basket_f.resize(r_cnt)
	for rl in r_cnt:
		_scb_basket_f[rl] = float(basket_arr[mini(rl, basket_max)])
	var bmix_keys: Array = bmix.keys()
	if _scb_bmix_vals.size() < bmix_keys.size():
		_scb_bmix_vals.resize(bmix_keys.size())
	for bi in bmix_keys.size():
		_scb_bmix_vals[bi] = float(bmix[bmix_keys[bi]])
	var reg_pack := {}
	if not idx.has("soa_recs"):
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
			reg_pack[rid] = [mi, arr, m_comm_pay[mi]]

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

	if idx.has("soa_recs"):
		var soa_recs: Array = idx.soa_recs
		var soa_rl: PackedInt32Array = idx.soa_rl
		var soa_sect: PackedInt32Array = idx.soa_sect
		var soa_reg: PackedInt32Array = idx.soa_reg
		var sect_ids: PackedStringArray = idx.soa_sect_ids
		var reg_ids: PackedStringArray = idx.soa_reg_ids
		var check_dead: bool = bool(idx.get("soa_has_deaths", false))
		var n_npc: int = soa_recs.size()
		var soa_s5: PackedInt32Array
		if idx.has("soa_s5"):
			soa_s5 = idx.soa_s5
		else:
			soa_s5 = PackedInt32Array()
			soa_s5.resize(n_npc)
			for i in n_npc:
				soa_s5[i] = (soa_sect[i] * r_cnt + soa_rl[i] + 1) if soa_sect[i] >= 0 else 0
			idx["soa_s5"] = soa_s5
		var soa_r5: PackedInt32Array
		if idx.has("soa_r5"):
			soa_r5 = idx.soa_r5
		else:
			soa_r5 = PackedInt32Array()
			soa_r5.resize(n_npc)
			for i in n_npc:
				soa_r5[i] = (soa_reg[i] * r_cnt + soa_rl[i]) if soa_reg[i] >= 0 else -1
			idx["soa_r5"] = soa_r5
		var n_sects: int = sect_ids.size()
		if _scb_sect_pay_1.size() < n_sects * r_cnt + 1:
			_scb_sect_pay_1.resize(n_sects * r_cnt + 1)
		if _scb_sect_insolv.size() < n_sects:
			_scb_sect_insolv.resize(n_sects)
		_scb_sect_pay_1[0] = 0.0
		for si in n_sects:
			var sid: String = sect_ids[si]
			var s5_base: int = si * r_cnt + 1
			if solvent_sects.has(sid):
				_scb_sect_insolv[si] = 0
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = _scb_stip_cash[rl]
			elif has_insolvent and insolvent_left.has(sid):
				_scb_sect_insolv[si] = 1
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = -1.0
			else:
				_scb_sect_insolv[si] = 0
				for rl in r_cnt:
					_scb_sect_pay_1[s5_base + rl] = 0.0
		var n_regs: int = reg_ids.size()
		var n_r5: int = n_regs * r_cnt
		var will_try_native: bool = _WorldSimBackend.is_native_available() and n_npc > 0
		if _r5_mi.size() < n_r5:
			for a in [_r5_mi, _r5_fidx, _r5_cap_cnt, _r5_full_cnt]:
				a.resize(n_r5)
			for a in [_r5_cost, _r5_inv_cost, _r5_comm, _r5_res, _r5_res_mc, _r5_full_bar, _r5_full_bar_mc, _r5_cost_mc, _r5_cost_cap_mc, _r5_cap, _r5_inv_spt, _r5_mult_slope, _r5_cap_bar_mc, _r5_cap_mult, _r5_sspend, _r5_burned]:
				a.resize(n_r5)
		var one_p_prov_max: float = 1.0 + prov_max
		var any_zero_cost: bool = false
		var all_regs_in_market: bool = true
		var inv_sspend: float = (1.0 / s_spend) if s_spend > 0.0 else 1e300
		var regs_tbl: Dictionary = db.table_view("regions")
		for ri in n_regs:
			var rid: String = reg_ids[ri]
			var reg_auc_paused: bool = paused_regions.has(rid)
			var mi_v: Variant = reg_to_mi.get(rid)
			var r5_b: int = ri * r_cnt
			if mi_v == null:
				all_regs_in_market = false
				for rl in r_cnt:
					_r5_mi[r5_b + rl] = -1
			else:
				var mi_r: int = int(mi_v)
				var reg_v: Variant = regs_tbl.get(rid)
				var pi_r: Dictionary = (reg_v as Dictionary).get("price_index", {}) if reg_v is Dictionary else {}
				var pi_empty: bool = pi_r.is_empty()
				var cp_a: PackedFloat64Array = m_comm_pay[mi_r]
				var mf_b: int = mi_r * r_cnt
				for rl in r_cnt:
					var idx5: int = r5_b + rl
					var c_v: float = _basket_cost_pi(_scb_basket_f[rl], pi_r, pi_empty, bmix_keys)
					if c_v <= 0.0:
						any_zero_cost = true
					var cm_v: float = cp_a[rl]
					var rs_v: float = _scb_res_f[rl]
					var cap_v: float = _scb_cap_lt[rl]
					var ispt_v: float = _scb_inv_spt[rl]
					var eff_ss: float = 0.0 if (reg_auc_paused and rl >= 2) else s_spend
					_r5_mi[idx5] = mi_r
					_r5_fidx[idx5] = mf_b + rl
					_r5_cost[idx5] = c_v
					_r5_comm[idx5] = cm_v
					_r5_res[idx5] = rs_v
					_r5_cap[idx5] = cap_v
					_r5_inv_spt[idx5] = ispt_v
					_r5_sspend[idx5] = eff_ss
		idx.erase("soa_purses")
		idx.erase("soa_old_purses")
		idx.erase("soa_alive_mask")
		idx.erase("native_money_cached")
		if _soa_purses_buf.size() != n_npc:
			_soa_purses_buf.resize(n_npc)
		if _soa_old_purses_buf.size() != n_npc:
			_soa_old_purses_buf.resize(n_npc)
		var use_econ_soa: bool = bool(idx.get("use_econ_soa", false))
		if use_econ_soa:
			db.clear_econ_mult()
			if _soa_mult_buf.size() != n_npc:
				_soa_mult_buf.resize(n_npc)
		var soa_purses: PackedFloat64Array = _soa_purses_buf
		_soa_purses_buf = PackedFloat64Array()
		var soa_old_purses: PackedFloat64Array = _soa_old_purses_buf
		_soa_old_purses_buf = PackedFloat64Array()
		var soa_mult: PackedFloat64Array = _soa_mult_buf
		_soa_mult_buf = PackedFloat64Array()
		var r5_cap_cnt: PackedInt32Array = _r5_cap_cnt
		_r5_cap_cnt = PackedInt32Array()
		var r5_full_cnt: PackedInt32Array = _r5_full_cnt
		_r5_full_cnt = PackedInt32Array()
		var r5_burned: PackedFloat64Array = _r5_burned
		_r5_burned = PackedFloat64Array()
		var m_turnover: PackedFloat64Array = _scb_turnover
		_scb_turnover = PackedFloat64Array()
		var m_fill_sum: PackedFloat64Array = _scb_fill_sum
		_scb_fill_sum = PackedFloat64Array()
		var m_comm_left: PackedFloat64Array = _scb_comm_left
		_scb_comm_left = PackedFloat64Array()
		var m_comm_paid: PackedFloat64Array = _scb_comm_paid
		_scb_comm_paid = PackedFloat64Array()
		var m_burned: PackedFloat64Array = _scb_burned
		_scb_burned = PackedFloat64Array()
		var m_fill_n: PackedInt64Array = _scb_fill_n
		_scb_fill_n = PackedInt64Array()
		var r5_mi: PackedInt32Array = _r5_mi
		var r5_fidx: PackedInt32Array = _r5_fidx
		var r5_cost: PackedFloat64Array = _r5_cost
		var r5_inv_cost: PackedFloat64Array = _r5_inv_cost
		var r5_comm: PackedFloat64Array = _r5_comm
		var r5_res: PackedFloat64Array = _r5_res
		var r5_res_mc: PackedFloat64Array = _r5_res_mc
		var r5_full_bar: PackedFloat64Array = _r5_full_bar
		var r5_full_bar_mc: PackedFloat64Array = _r5_full_bar_mc
		var r5_cost_mc: PackedFloat64Array = _r5_cost_mc
		var r5_cost_cap_mc: PackedFloat64Array = _r5_cost_cap_mc
		var r5_cap: PackedFloat64Array = _r5_cap
		var r5_inv_spt: PackedFloat64Array = _r5_inv_spt
		var r5_mult_slope: PackedFloat64Array = _r5_mult_slope
		var r5_cap_bar_mc: PackedFloat64Array = _r5_cap_bar_mc
		var r5_cap_mult: PackedFloat64Array = _r5_cap_mult
		var r5_sspend: PackedFloat64Array = _r5_sspend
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
		var has_lt_key: bool = n_npc > 0 and (soa_recs[0] as Dictionary).has("linh_thach")
		var tracked_old_purses: bool = false
		var used_native_money: bool = false
		var used_native_cached: bool = false
		if will_try_native:
			var insolv_left_arr := PackedFloat64Array()
			if has_insolvent:
				if _scb_insolv_left_buf.size() != n_sects:
					_scb_insolv_left_buf.resize(n_sects)
				_scb_insolv_left_buf.fill(0.0)
				for si in n_sects:
					if insolvent_left.has(sect_ids[si]):
						_scb_insolv_left_buf[si] = float(insolvent_left[sect_ids[si]])
				insolv_left_arr = _scb_insolv_left_buf
			var use_econ_cache_native: bool = use_econ_soa and safe_fast_math
			var money_req := {
				"n_sects": n_sects, "n_regs": n_regs, "n_markets": n_markets, "n_realms": r_cnt,
				"soa_rl": soa_rl, "soa_sect": soa_sect, "soa_s5": soa_s5, "soa_r5": soa_r5,
				"sect_pay_1": sect_pay_1, "stip_cash": stip_cash_ro, "insolvent_left": insolv_left_arr,
				"r5_mi": r5_mi, "r5_fidx": r5_fidx, "r5_cost": r5_cost, "r5_comm": r5_comm,
				"r5_res": r5_res, "r5_cap": r5_cap, "r5_inv_spt": r5_inv_spt, "r5_sspend": r5_sspend,
				"m_comm_left": m_comm_left, "m_comm_paid": m_comm_paid, "m_fill_n": m_fill_n,
				"prov_max": prov_max, "s_spend": s_spend, "m_comm_abundant": m_comm_abundant,
				"safe_fast_math": safe_fast_math, "compute_prov_sb": not use_econ_cache_native,
			}
			var cpp_res: Dictionary = {}
			var alive_mask := PackedByteArray()
			if bool(idx.get("defer_native_purses", false)) and _WorldSimBackend.has_money_cached_kernels():
				money_req["db_id"] = db.get_instance_id()
				money_req["soa_recs"] = soa_recs
				money_req["check_dead"] = check_dead
				money_req["has_lt_key"] = has_lt_key
				cpp_res = _WorldSimBackend.step_money_npcs_cached(money_req)
				used_native_cached = not cpp_res.is_empty()
			if not used_native_cached:
				if check_dead:
					alive_mask = _soa_alive_buf
					_soa_alive_buf = PackedByteArray()
				var nat_gp: Dictionary = _WorldSimBackend.gather_money_old_purses(
					soa_recs, soa_old_purses, alive_mask, check_dead, has_lt_key
				)
				if not nat_gp.is_empty():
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
				money_req["purses"] = soa_old_purses
				money_req["alive_mask"] = alive_mask
				cpp_res = _WorldSimBackend.step_money_npcs(money_req)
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
					db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", PackedInt32Array()))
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
					for ni in cpp_res.insolvent_npc_indices as PackedInt32Array:
						(insolvent_mems[sect_ids[soa_sect[ni]]] as Array).append(soa_recs[ni])
				if used_native_cached:
					idx["native_money_cached"] = db.get_instance_id()
				else:
					soa_purses = cpp_res.purses
					if check_dead:
						idx["soa_alive_mask"] = alive_mask
						_soa_alive_buf = alive_mask
					else:
						idx.erase("soa_alive_mask")
			elif check_dead and not alive_mask.is_empty():
				_soa_alive_buf = alive_mask
		if not used_native_money:
			r5_cap_cnt.fill(0)
			r5_full_cnt.fill(0)
			r5_burned.fill(0.0)
			for idx5 in n_r5:
				if r5_mi[idx5] < 0:
					continue
				var c_f: float = r5_cost[idx5]
				var cm_f: float = r5_comm[idx5]
				var rs_f: float = r5_res[idx5]
				var fb_f: float = rs_f + c_f
				var cap_f: float = r5_cap[idx5]
				var ispt_f: float = r5_inv_spt[idx5]
				var eff_f: float = r5_sspend[idx5]
				r5_inv_cost[idx5] = (1.0 / c_f) if c_f > 0.0 else 0.0
				r5_res_mc[idx5] = rs_f - cm_f
				r5_full_bar[idx5] = fb_f
				r5_full_bar_mc[idx5] = fb_f - cm_f
				r5_cost_mc[idx5] = c_f - cm_f
				r5_cost_cap_mc[idx5] = c_f + cap_f - cm_f
				r5_mult_slope[idx5] = one_p_prov_max * ispt_f
				r5_cap_bar_mc[idx5] = (fb_f - cm_f + cap_f * inv_sspend) if eff_f > 0.0 else 1e300
				r5_cap_mult[idx5] = one_p_prov_max * (1.0 + cap_f * ispt_f)
		if not used_native_money and m_comm_abundant and safe_fast_math:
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
								p,
								sect_ids[soa_sect[i]],
								stip_cash_ro[soa_rl[i]],
								insolvent_mems,
								insolvent_left,
								insolvent_paid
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
				db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", PackedInt32Array()))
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
								p,
								sect_ids[soa_sect[i]],
								stip_cash_ro[soa_rl[i]],
								insolvent_mems,
								insolvent_left,
								insolvent_paid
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
					db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", PackedInt32Array()))
			for idx5 in n_r5:
				var tot_c: int = r5_full_cnt[idx5] + r5_cap_cnt[idx5]
				if tot_c > 0:
					var mi_a: int = r5_mi[idx5]
					m_turnover[mi_a] += float(tot_c) * r5_cost[idx5]
					m_fill_sum[r5_fidx[idx5]] += float(tot_c)
					var rb: float = r5_burned[idx5] + float(r5_cap_cnt[idx5]) * r5_cap[idx5]
					if rb > 0.0:
						m_burned[mi_a] += rb
			for mi in n_markets:
				m_comm_left[mi] -= m_comm_paid[mi]
		elif not used_native_money:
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
							p, sect_ids[soa_sect[i]], stip_cash_ro[rl], insolvent_mems, insolvent_left, insolvent_paid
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
		_soa_purses_buf = soa_purses
		_soa_old_purses_buf = soa_old_purses
		_soa_mult_buf = soa_mult
		_r5_cap_cnt = r5_cap_cnt
		_r5_full_cnt = r5_full_cnt
		_r5_burned = r5_burned
		_scb_turnover = m_turnover
		_scb_fill_sum = m_fill_sum
		_scb_comm_left = m_comm_left
		_scb_comm_paid = m_comm_paid
		_scb_burned = m_burned
		_scb_fill_n = m_fill_n
		idx["soa_has_lt_key"] = tracked_old_purses
		if not used_native_cached:
			idx["soa_purses"] = _soa_purses_buf
			if tracked_old_purses:
				idx["soa_old_purses"] = _soa_old_purses_buf
	else:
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

	var comm_total: float = 0.0
	var comm_by_sect := {}
	var bask_total: float = 0.0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var slot: Array = m_pool_slot[mi]
		var cp: float = _scb_comm_paid[mi]
		if cp > 0.0 and not slot.is_empty():
			slot[0][slot[1]] = _scb_comm_left[mi]
			money.book_moved("commons_mission", cp)
			comm_total += cp
			comm_by_sect[str(m.sect_id)] = float(comm_by_sect.get(str(m.sect_id), 0.0)) + cp
		var turn_m: float = _scb_turnover[mi]
		money.book_npc_baskets_and_stones("pool:%s" % str(m.sect_id), turn_m, _scb_burned[mi])
		var fills: Array = []
		var base_f: int = mi * r_cnt
		for rl in r_cnt:
			var cnt_r: int = _scb_fill_n[base_f + rl]
			fills.append(1.0 if cnt_r == 0 else _scb_fill_sum[base_f + rl] / float(cnt_r))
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
	var reg_msect: Dictionary = idx.get("region_msect", {})
	var has_reg_map: bool = not reg_msect.is_empty()
	var total: float = 0.0
	var active_sects := {}
	var sect_share := {}
	var cm0: float = float(cfg.money.cm0)
	var one_m_cm0: float = 1.0 - cm0
	var s_max: float = float(cfg.supply.s_max)
	var h_half: float = float(cfg.supply.get("h_half", 6))
	for s in db.all("sects"):
		var auc_fee: float = float(s.get("auction_fee_income", 0.0))
		s["gross_income"] = auc_fee if auc_fee > 0.0 else 0.0
		if s.has("auction_fee_income"):
			s["auction_fee_income"] = 0.0
		if str(s.get("status", "")) == "active":
			var sid: String = str(s.id)
			active_sects[sid] = s
			var h_lv: int = int(s.get("levels", {}).get("holdings", 0))
			sect_share[sid] = cm0 + one_m_cm0 * (s_max * float(h_lv + 1) / (float(h_lv + 1) + h_half))
	var stash_mine_share: float = float(cfg.money.stash_mine_share)
	var stash_share: float = float(cfg.money.stash_share)
	var stash_m := {}
	var pool_m := {}
	var sect_m := {}
	for p in _mine_places(db):
		var out: float = float(p.site.get("last_output", 0.0))
		if out <= 0.0:
			continue
		var ms: String = str(reg_msect.get(str(p.get("region_id", "")), "")) if has_reg_map else _market_sect(db, p)
		if ms != "":
			var lost: float = out * stash_mine_share
			stash_m[ms] = float(stash_m.get(ms, 0.0)) + lost
			total += lost
			out -= lost
		var hid: String = str(p.get("holder", ""))
		var holder_v: Variant = active_sects.get(hid)
		if holder_v != null:
			var h_amt: float = out * float(sect_share[hid])
			(holder_v as Dictionary)["gross_income"] = float((holder_v as Dictionary).gross_income) + h_amt
			if ms != "":
				sect_m[hid] = float(sect_m.get(hid, 0.0)) + h_amt
				pool_m[ms] = float(pool_m.get(ms, 0.0)) + (out - h_amt)
			else:
				sect_m[hid] = float(sect_m.get(hid, 0.0)) + out
		elif ms != "":
			var st_amt: float = out * stash_share
			stash_m[ms] = float(stash_m.get(ms, 0.0)) + st_amt
			pool_m[ms] = float(pool_m.get(ms, 0.0)) + (out - st_amt)
		else:
			continue
		total += out
	for ms in stash_m:
		money.mint("stash:%s" % ms, float(stash_m[ms]), "mine")
	for ms in pool_m:
		money.mint("pool:%s" % ms, float(pool_m[ms]), "mine")
	for hid in sect_m:
		money.mint("sect:%s" % hid, float(sect_m[hid]), "mine")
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
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var leader_id: String = str(s.get("leader_id", ""))
		var head: Dictionary = db.peek_record("people", leader_id)
		if head.is_empty() or not bool(head.get("alive", false)) or bool(head.get("is_player", false)):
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
			db.sync_purse(leader_id)
			if defer:
				(deferred_pays as Array).append([head, paid])
			else:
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
	if gd == null or db == null or money == null or (gd.registry != null and not gd.registry.has_file("sects_members")):
		return 0.0
	var ck_cfg: Dictionary = gd.file("sects_members").get("politics", {}).get("compact_keeper", {})
	var rate: float = float(ck_cfg.get("compact_dues_rate", 0.0))
	if rate <= 0.0:
		return 0.0
	var keepers: Array = []
	var payers: Array = []
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active" or str(s.get("kind", "")) != "great":
			continue
		(keepers if str(s.get("doctrine", "")) == "compact_keeper" else payers).append(s)
	if keepers.is_empty() or payers.is_empty():
		return 0.0
	keepers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	payers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var res_mult: float = maxf(0.0, float(ck_cfg.get("compact_dues_reserve_mult", 1.0)))
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var total: float = 0.0
	for o in payers:
		var gross: float = float(o.get("gross_income", 0.0))
		if str(o.get("state", "steady")) == "collapsing" or gross <= 0.0:
			continue
		var oid: String = str(o.id)
		var o_rel: Dictionary = o.get("relation", {})
		var eligible: Array = []
		for k in keepers:
			var kid: String = str(k.id)
			if (
				not (str(o_rel.get(kid, "peace")) in ["war", "feud"])
				and not (str(k.get("relation", {}).get(oid, "peace")) in ["war", "feud"])
			):
				eligible.append(k)
		if eligible.is_empty():
			continue
		var due_total: float = minf(
			rate * gross, maxf(0.0, float(o.get("treasury", 0.0)) - res_mult * float(stip.get(oid, 0.0)))
		)
		if due_total <= 0.0:
			continue
		var per_keeper: float = due_total / float(eligible.size())
		for k in eligible:
			var moved: float = money.transfer("sect:%s" % oid, "sect:%s" % str(k.id), per_keeper, "compact_dues")
			if moved > 0.0:
				o["cash_costs"] = float(o.get("cash_costs", 0.0)) + moved
				k["gross_income"] = float(k.get("gross_income", 0.0)) + moved
				total += moved
	return total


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
	var mult: float = maxf(
		0.0, float((_cfg(gd).get("money", {}) as Dictionary).get("pool_reserve_seasons", _DEFAULT_POOL_RESERVE_SEASONS))
	)
	var comm_v: Variant = idx.get("commons_mission_by_sect", null)
	var comm_by_sect: Dictionary = comm_v as Dictionary if comm_v is Dictionary else {}
	var pre_v: Variant = idx.get("commons_mission_pre_by_sect", null)
	var comm_pre_by_sect: Dictionary = pre_v as Dictionary if pre_v is Dictionary else {}
	var out: Dictionary = {}
	var seen := {}
	for m_v in markets:
		var m: Dictionary = m_v as Dictionary
		var msid: String = str(m.sect_id)
		var comm_actual: float = maxf(0.0, float(comm_by_sect.get(msid, 0.0)))
		var comm_pre_est: float = maxf(0.0, float(comm_pre_by_sect.get(msid, 0.0)))
		var prev_comm_paid: float = maxf(0.0, float(m.get("last_comm_paid", 0.0)))
		var floor_val: float = mult * maxf(maxf(comm_actual, comm_pre_est), prev_comm_paid)
		m["last_comm_paid"] = comm_actual
		m["pool_reserve_floor"] = floor_val
		seen[msid] = true
		if floor_val > 0.0:
			out[msid] = floor_val
	if mult > 0.0:
		for sid in comm_by_sect:
			var s_str: String = str(sid)
			if seen.has(s_str):
				continue
			var mc: float = maxf(
				maxf(0.0, float(comm_by_sect[sid])),
				maxf(0.0, float(comm_pre_by_sect.get(s_str, 0.0)))
			)
			if mc > 0.0:
				out[s_str] = mult * mc
	return out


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

	var cfg: Dictionary = _cfg(gd)
	var wf_cfg: Dictionary = cfg.get("money", {}).get("workshop_fuel", {})
	var crafted_cfg: Dictionary = cfg.get("crafted", {})
	var ps_base: float = float(crafted_cfg.get("ps", 0.8))
	var has_reg: bool = gd.registry != null
	var alch_base: float = (
		float(
			(gd.file("items_recipes").get("alchemy", {}) as Dictionary).get(
				"fuel_frac", wf_cfg.get("alchemy_fuel_frac_default", 0.0)
			)
		)
		if (
			(not has_reg or gd.registry.has_file("items_recipes"))
			and gd.file("items_recipes").get("alchemy", null) is Dictionary
		)
		else 0.0
	)
	var art_base: float = (
		float(gd.file("crafting_refining").get("base_fuel_rate", wf_cfg.get("artifact_fuel_rate_default", 0.0)))
		if (not has_reg or gd.registry.has_file("crafting_refining"))
		else 0.0
	)
	var tal_base: float = (
		float(gd.file(Talismans.CONFIG_FILE).get("ink_frac", wf_cfg.get("talisman_ink_frac_default", 0.0)))
		if (not has_reg or gd.registry.has_file(Talismans.CONFIG_FILE))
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
	var gd_id: int = gd.get_instance_id()
	if not (_wf_hall_meta_cache.get(gd_id) is Array):
		var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
		var pb_kinds: Dictionary = pb_cfg.get("kinds", {})
		var hks := {"pill": "", "artifact": "", "talisman": ""}
		for k in pb_kinds:
			var mk_k: String = str(pb_kinds[k].get("market_kind", ""))
			if hks.has(mk_k):
				hks[mk_k] = str(k)
		_wf_hall_meta_cache[gd_id] = [
			hks["pill"], hks["artifact"], hks["talisman"], float(pb_cfg.get("market_ps_k", 0.1))
		]
	var hm: Array = _wf_hall_meta_cache[gd_id] as Array
	var hk_pill: String = str(hm[0])
	var hk_art: String = str(hm[1])
	var hk_tal: String = str(hm[2])
	var ps_k: float = float(hm[3])
	var std_cids: Array = (
		CraftEconomy._recipe_meta(gd).cids_sorted
		if (
			not has_reg
			or (
				gd.registry.has_file("items_recipes")
				and gd.registry.has_file("crafting_refining")
				and gd.registry.has_file(Talismans.CONFIG_FILE)
			)
		)
		else []
	)
	var n_std_cids: int = std_cids.size()
	var tots := [0.0, 0.0, 0.0]
	var tot_burned: float = 0.0

	for m_v in ordered_markets:
		var m: Dictionary = m_v as Dictionary
		var crafted_v: Variant = m.get("crafted", null)
		if not (crafted_v is Dictionary) or (crafted_v as Dictionary).is_empty():
			continue
		var crafted: Dictionary = crafted_v as Dictionary
		var has_any_out: bool = false
		var need_halls: bool = false
		for cid_k in crafted:
			if crafted[cid_k] is Dictionary and float((crafted[cid_k] as Dictionary).get("out", 0.0)) > 0.0:
				has_any_out = true
				if not (crafted[cid_k] as Dictionary).has("ps_at"):
					need_halls = true
					break
		if not has_any_out:
			continue

		var ps_pill: float = ps_base
		var ps_art: float = ps_base
		var ps_tal: float = ps_base
		if need_halls and (hk_pill != "" or hk_art != "" or hk_tal != ""):
			var lv_pill: int = 0
			var lv_art: int = 0
			var lv_tal: int = 0
			var m_regs_v: Variant = m.get("regions", null)
			if m_regs_v is Dictionary:
				for rid in m_regs_v as Dictionary:
					var rh_v: Variant = db.get_record("regions", str(rid)).get("halls", null)
					if rh_v is Dictionary and not (rh_v as Dictionary).is_empty():
						if hk_pill != "":
							lv_pill += int((rh_v as Dictionary).get(hk_pill, 0))
						if hk_art != "":
							lv_art += int((rh_v as Dictionary).get(hk_art, 0))
						if hk_tal != "":
							lv_tal += int((rh_v as Dictionary).get(hk_tal, 0))
			if hk_pill != "":
				ps_pill = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_pill))
			if hk_art != "":
				ps_art = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_art))
			if hk_tal != "":
				ps_tal = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_tal))

		var use_std: bool = n_std_cids > 0 and crafted.size() == n_std_cids
		if use_std:
			for cid_s in std_cids:
				if not crafted.has(cid_s):
					use_std = false
					break
		var cids: Array = std_cids if use_std else crafted.keys()
		if not use_std:
			cids.sort()
		var demands := [0.0, 0.0, 0.0]
		for cid_v in cids:
			if not (crafted[cid_v] is Dictionary):
				continue
			var cd: Dictionary = crafted[cid_v] as Dictionary
			var out_v: float = maxf(0.0, float(cd.get("out", 0.0)))
			if out_v <= 0.0:
				continue
			var kind: String = str(cd.get("kind", CraftEconomy.kind_of_class(str(cid_v))))
			if kind == "pill" and alch_rate > 0.0:
				demands[0] = (
					float(demands[0])
					+ alch_rate * (out_v / maxf(alch_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_pill))
				)
			elif kind == "artifact" and art_rate > 0.0:
				demands[1] = (
					float(demands[1])
					+ art_rate * (out_v / maxf(art_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_art))
				)
			elif kind == "talisman" and tal_rate > 0.0:
				demands[2] = (
					float(demands[2])
					+ tal_rate * (out_v / maxf(tal_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_tal))
				)

		if float(demands[0]) <= 0.0 and float(demands[1]) <= 0.0 and float(demands[2]) <= 0.0:
			continue
		var msid: String = str(m.sect_id)
		var pool_slot: Array = money.slot_of("pool:%s" % msid)
		if pool_slot.is_empty():
			continue
		var raw_bal: float = float(pool_slot[0].get(pool_slot[1], 0.0))
		var pool_bal: float = maxf(0.0, raw_bal)
		var reserve_floor: float = maxf(0.0, float(pool_reserve_by_sect.get(msid, 0.0)))
		var spendable: float = maxf(0.0, pool_bal - reserve_floor)
		if spendable <= 0.0:
			continue
		var burned_m: float = 0.0
		for di in 3:
			if float(demands[di]) > 0.0 and spendable > 0.0:
				var cl: float = minf(float(demands[di]), spendable)
				if cl > 0.0:
					raw_bal -= cl
					spendable = maxf(0.0, maxf(0.0, raw_bal) - reserve_floor)
					tots[di] = float(tots[di]) + cl
					tot_burned += cl
					burned_m += cl
		if burned_m > 0.0:
			pool_slot[0][pool_slot[1]] = raw_bal

	if tot_burned > 0.0:
		money.book_burned("burn_craft", tot_burned)
	return {
		"alchemy": float(tots[0]),
		"artifact": float(tots[1]),
		"talisman": float(tots[2]),
		"total": float(tots[0]) + float(tots[1]) + float(tots[2])
	}


static func _market_income(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	markets: Array = [],
	idx: Dictionary = {},
	pool_reserve_by_sect: Dictionary = {}
) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var total: float = 0.0
	var shares_by_market: Dictionary = _all_v_own_shares(gd, db, markets)
	var reg_val_by_class: Dictionary
	if idx.has("reg_val_by_class"):
		reg_val_by_class = idx.reg_val_by_class as Dictionary
	else:
		reg_val_by_class = {}
		var good_cls: Dictionary = Provinces._good_meta_map(gd).good_cls
		for r in db.all("regions"):
			var by_c := {}
			for g in r.get("production_value", {}):
				var cv: Variant = good_cls.get(g)
				var cid: String = cv as String if cv != null else WorldEconomy.class_of(gd, str(g))
				by_c[cid] = float(by_c.get(cid, 0.0)) + float(r.production_value[g])
			reg_val_by_class[str(r.id)] = by_c
	var tf0: float = float(cfg.money.tf0)
	var tf_step: float = float(cfg.money.tf_step)
	var sell_bulk: float = float(cfg.money.sell_bulk)
	var tax_moved: float = 0.0
	var goods_moved: float = 0.0
	for m in markets:
		var s: Dictionary = _sect(db, str(m.sect_id))
		if s.is_empty():
			continue
		var lv: Dictionary = s.get("levels", {})
		var sid_m: String = str(s.id)
		var pool_slot: Array = money.slot_of("pool:%s" % sid_m)
		var pool_bal: float = float(pool_slot[0].get(pool_slot[1], 0.0)) if not pool_slot.is_empty() else 0.0
		var reserve_floor: float = maxf(0.0, float(pool_reserve_by_sect.get(sid_m, 0.0)))
		var tax: float = (
			(tf0 + tf_step * int(s.get("dials", {}).get("tax", 2)))
			* EconomyRules.trade_mult(cfg, int(lv.get("trade", 0)))
			* float(m.get("turnover", 0.0))
		)
		var shares: Dictionary = shares_by_market.get(str(m.id), {str(m.sect_id): 1.0})
		for sid in shares:
			var tax_spendable: float = maxf(0.0, pool_bal - reserve_floor)
			var got: float = minf(maxf(0.0, tax * float(shares[sid])), tax_spendable)
			if got > 0.0:
				var rec: Dictionary = db.get_record("sects", str(sid))
				if not rec.is_empty():
					pool_bal -= got
					rec["treasury"] = float(rec.get("treasury", 0.0)) + got
					rec["gross_income"] = float(rec.get("gross_income", 0.0)) + got
					tax_moved += got
					total += got
		var collect: float = WorldEconomy._collect(cfg, int(lv.get("holdings", 0)))
		var kind_left: float = float(s.get("kind_due", 0.0))
		var income: float = 0.0
		var reg_rvc_acc: Array = []
		for rid in m.regions:
			var rvc: Variant = reg_val_by_class.get(rid)
			if rvc is Dictionary:
				reg_rvc_acc.append([rvc as Dictionary, float(m.regions[rid].get("acc", 1.0))])
		for k in m.classes:
			var reached: float = 0.0
			for ra in reg_rvc_acc:
				reached += float((ra[0] as Dictionary).get(k, 0.0)) * float(ra[1])
			var coll: float = collect * reached
			var own: float = minf(coll, kind_left)
			kind_left -= own
			income += maxf(0.0, coll - own) * float(m.classes[k].p) * sell_bulk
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
			pool_slot[0][pool_slot[1]] = pool_bal
	if tax_moved > 0.0:
		money.book_moved("market_tax", tax_moved)
	if goods_moved > 0.0:
		money.book_moved("goods_sold", goods_moved)
	return total


static func _all_v_own_shares(gd: GameData, db: WorldDB, markets: Array) -> Dictionary:
	var all_sects: Array = db.all("sects")
	if _vos_sect_ids.size() < all_sects.size():
		_vos_sect_ids.resize(all_sects.size())
	var sid_to_sidx := {}
	var n_s: int = 0
	for s: Dictionary in all_sects:
		if str(s.get("status", "")) == "active":
			sid_to_sidx[str(s.id)] = n_s
			_vos_sect_ids[n_s] = str(s.id)
			n_s += 1
	var n_m: int = markets.size()
	var reg_to_mi := {}
	if _vos_mi_sect.size() < n_m:
		_vos_mi_sect.resize(n_m)
		_vos_mi_sidx.resize(n_m)
		_vos_tot_m.resize(n_m)
	_vos_tot_m.fill(0.0)
	for mi in n_m:
		var m: Dictionary = markets[mi]
		var msid: String = str(m.sect_id)
		_vos_mi_sect[mi] = msid
		_vos_mi_sidx[mi] = int(sid_to_sidx.get(msid, -1))
		for rid in m.regions:
			reg_to_mi[str(rid)] = mi
	if _vos_flat_ms.size() < n_m * n_s:
		_vos_flat_ms.resize(n_m * n_s)
	_vos_flat_ms.fill(0.0)
	var sp_soa: Dictionary = _site_places_soa(gd, db)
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
		var v: float = (
			(float((sp_sd[i] as Dictionary).get("last_output", 0.0)) * sp_uv[i] if sp_sd[i] != null else 0.0)
			+ (float((sp_hd[i] as Dictionary).get("last_output", 0.0)) if sp_hd[i] != null else 0.0)
		)
		if v <= 0.0:
			continue
		var hid_v: Variant = (sp_p[i] as Dictionary).get("holder")
		var sidx: int = int(sid_to_sidx.get(hid_v, -1)) if hid_v != null else -1
		if sidx < 0:
			sidx = _vos_mi_sidx[mi]
		if sidx >= 0:
			_vos_flat_ms[mi * n_s + sidx] += v
		_vos_tot_m[mi] += v
	var out := {}
	for mi in n_m:
		var mid: String = str((markets[mi] as Dictionary).id)
		var tot: float = _vos_tot_m[mi]
		if tot <= 0.0:
			out[mid] = {_vos_mi_sect[mi]: 1.0}
		else:
			var bm := {}
			var inv_tot: float = 1.0 / tot
			var mb: int = mi * n_s
			for si in n_s:
				var fv: float = _vos_flat_ms[mb + si]
				if fv > 0.0:
					bm[_vos_sect_ids[si]] = fv * inv_tot
			out[mid] = bm
	return out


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
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var members: Dictionary = idx.get("by_sect", {})
	var provs_by_payer: Variant = (
		provs_by_payer_opt
		if (provs_by_payer_opt is Dictionary and not (provs_by_payer_opt as Dictionary).is_empty())
		else null
	)
	var rm_mult: float = float(cfg.money.reserve_mult)
	var def_inv_frac: float = float(cfg.money.inv_frac)
	var inv_miss_f: float = float(cfg.money.inv_miss)
	var goods_frac_f: float = float(cfg.demand.goods_frac)
	var investors: Array = []
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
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
		investors.append(
			[
				s,
				sid,
				"sect:%s" % sid,
				pl,
				{
					"invest": inv_v,
					"missions": miss_v,
					"track": track_v,
					"track_kind": track_v - track_cash_v,
					"track_cash": track_cash_v,
					"reserve": reserve_v,
					"tr_before": tr_bal
				}
			]
		)
	if investors.is_empty():
		return 0.0

	var use_soa_tr: bool = members.is_empty() and idx.has("soa_recs") and idx.has("sect_realm_counts")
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
		var deserted_sects: Dictionary = idx.get("deserted_sects", {})
		var miss_abundant: bool = true
		for inv in investors:
			var s: Dictionary = inv[0]
			var sid: String = inv[1]
			var t: Dictionary = inv[4]
			var si_v: Variant = sid_to_idx.get(sid)
			if si_v == null:
				continue
			var si: int = int(si_v)
			if deserted_sects.has(sid):
				miss_abundant = false
			var cnt_v: Variant = sect_rc.get(sid)
			var cnt_tot: int = 0
			var want: float = 0.0
			if cnt_v is Array:
				for rl in mini(r_cnt_tr, (cnt_v as Array).size()):
					var c_r: int = int((cnt_v as Array)[rl])
					cnt_tot += c_r
					want += float(c_r) * _tr_pay_rl[rl]
			_tr_mem_counts[si] = cnt_tot
			var budget_m: float = float(t.missions)
			var tr_now: float = float(s.get("treasury", 0.0))
			_tr_miss_left[si] = tr_now
			if cnt_tot > 0 and budget_m > 0.0 and tr_now > 0.0 and want > 0.0:
				var f: float = minf(1.0, budget_m / maxf(want, 1e-9))
				var s5_b: int = si * r_cnt_tr + 1
				var exact_paid: float = 0.0
				for rl in mini(r_cnt_tr, (cnt_v as Array).size()):
					var mp_r: float = _tr_pay_rl[rl] * f
					_tr_miss_pay_1[s5_b + rl] = mp_r
					exact_paid += float(int((cnt_v as Array)[rl])) * mp_r
				if exact_paid > tr_now - 1e-4:
					miss_abundant = false
				else:
					_tr_miss_paid[si] = exact_paid
					_tr_miss_left[si] = tr_now - exact_paid
				_tr_miss_active[si] = 1
				any_miss = true
		if any_miss:
			var use_purses: bool = idx.has("soa_purses") or idx.has("native_money_cached")
			if use_purses and miss_abundant:
				idx["miss_pay_s5"] = _tr_miss_pay_1
			else:
				if idx.has("native_money_cached"):
					idx["soa_purses"] = _WorldSimBackend.get_money_cached_purses(int(idx["native_money_cached"]))
					idx.erase("native_money_cached")
				var soa_recs: Array = idx.soa_recs
				var soa_sect: PackedInt32Array = idx.soa_sect
				var soa_rl: PackedInt32Array = idx.soa_rl
				var check_dead: bool = bool(idx.get("soa_has_deaths", false))
				var has_des: bool = bool(idx.get("has_deserted", false))
				for inv in investors:
					var si_v2: Variant = sid_to_idx.get(inv[1])
					if si_v2 != null:
						_tr_miss_left[int(si_v2)] = float((inv[0] as Dictionary).get("treasury", 0.0))
						_tr_miss_paid[int(si_v2)] = 0.0
				var s_purses_fb: PackedFloat64Array = idx.soa_purses if use_purses else PackedFloat64Array()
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
				if use_purses:
					idx["soa_purses"] = s_purses_fb

	var total: float = 0.0
	var tot_miss_moved: float = 0.0
	var tot_works_burned: float = 0.0
	var tot_gp_burned: float = 0.0
	var has_gp_cfg: bool = gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE)
	var gp_ctx: Variant = GreatProjects.build_allocation_ctx(db) if has_gp_cfg else null
	var free_levels_map: Variant = null
	for inv in investors:
		var s: Dictionary = inv[0]
		var sid: String = inv[1]
		var pl: Dictionary = inv[3]
		var t: Dictionary = inv[4]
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
			paid = _pay_missions(gd, money, inv[2], mems, float(t.missions), "treasury_mission")
			mem_n = mems.size()
			tr_after = float(s.get("treasury", 0.0))
		var burned: float = minf(maxf(0.0, float(t.track_cash)), tr_after)
		s["treasury"] = tr_after - burned
		var gp_alloc: float = 0.0
		var gp_cash: float = 0.0
		if has_gp_cfg and burned > 0.0:
			var gp_res: Dictionary = GreatProjects.plan_sect_allocation(
				gd,
				db,
				s,
				float(t.track),
				burned,
				goods_frac_f,
				float(t.reserve),
				float(t.tr_before),
				year,
				season_i,
				provs_by_payer,
				gp_ctx
			)
			gp_alloc = float(gp_res.npc_alloc)
			gp_cash = float(gp_res.gp_cash)
		tot_gp_burned += gp_cash
		tot_works_burned += (burned - gp_cash)
		s["kind_due"] = float(s.get("kind_due", 0.0)) + float(t.track_kind)
		var track_rem: float = maxf(0.0, float(t.track) - gp_alloc)
		var works: float = 0.0
		var ft: String = str(pl.get("first_track", ""))
		if SectEconomy.invest_track(gd, s, ft) == "holdings":
			if provs_by_payer == null:
				provs_by_payer = ProvinceBuildings.provinces_by_payer(db)
			if free_levels_map == null:
				free_levels_map = SectEconomy.free_levels_by_sect(gd, db)
			works = SectWorks.build_best(
				gd,
				db,
				s,
				track_rem,
				year,
				season_i,
				mem_n,
				(provs_by_payer as Dictionary).get(sid, []),
				(free_levels_map as Dictionary).get(sid)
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
