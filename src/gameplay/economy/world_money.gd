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

static var _mine_places_cache: Dictionary = {}   # db_id -> [count_places, [place records]]
static var _site_places_cache: Dictionary = {}   # db_id -> [count_places, {p, ridx, n_regs, reg_ids, sd, hd, uv, n}]
static var _soa_purses_buf := PackedFloat64Array()
static var _soa_mult_buf := PackedFloat64Array()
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
		var rid_s: String = str(r.id)
		rid_to_ridx[rid_s] = reg_ids.size()
		reg_ids.append(rid_s)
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
			var uv: float = float(unit.get(str((s_v as Dictionary).get("resource", "")), 1)) if hs else 0.0
			sp.append(p)
			sridx.append(int(rid_to_ridx.get(str(p.get("region_id", "")), -1)))
			ssd.append(s_v if hs else null)
			shd.append(h_v if hh else null)
			suv.append(uv)
	var d := {"p": sp, "ridx": sridx, "reg_ids": reg_ids, "sd": ssd, "hd": shd, "uv": suv, "n": sp.size()}
	_site_places_cache[db_id] = [n_pl, d, n_reg]
	return d


## One season of the money flows (steps 1-6 above). Returns the season's figures by flow, for the harness.
static func season(gd: GameData, db: WorldDB, money: MoneyLedger, year: int = 0, season_i: int = 0, shared_idx: Variant = null) -> Dictionary:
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
	if bool(idx.get("fused_only", false)):
		var fused: Dictionary = _stipends_commons_baskets(gd, db, money, idx, markets)
		out["stipends"] = float(fused.stipends)
		out["commons_missions"] = float(fused.commons_missions)
		out["baskets"] = float(fused.baskets)
	else:
		out["stipends"] = _stipends(gd, db, money, idx)
		out["commons_missions"] = _commons_missions(gd, db, money, idx, markets)
		out["baskets"] = _baskets(gd, db, money, idx, markets)
	out["workshop_fuel"] = _workshop_fuel(gd, db, money, markets)
	out["talisman_npc_ink"] = _burn_talisman_npc_ink(gd, db, money, markets)
	out["market_income"] = _market_income(gd, db, money, markets, idx)
	out["sects"] = SectEconomy.season(gd, db, money)   # upkeep and tribute (Sects F1, F4) before the treasury rule
	var provs_by_payer: Dictionary = {}
	out["works_upkeep"] = SectWorks.upkeep(gd, db, money, provs_by_payer)   # also fills provs_by_payer in same pass
	var deferred_head_pays: Variant = [] if use_deferred_purse else null
	out["heads_draw"] = _heads_draw(gd, db, money, deferred_head_pays)
	out["invest"] = _treasury_rule(gd, db, money, idx, year, season_i, provs_by_payer)
	if use_deferred_purse and idx.has("soa_purses"):
		var s_recs: Array = idx.soa_recs
		var s_purses: PackedFloat64Array = idx.soa_purses
		var check_dead_f: bool = bool(idx.get("soa_has_deaths", false))
		if idx.has("miss_pay_s5"):
			var mp_s5: PackedFloat64Array = idx.miss_pay_s5
			var s_s5: PackedInt32Array = idx.soa_s5
			if check_dead_f:
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if pv > -1e29:
						(s_recs[i] as Dictionary)["linh_thach"] = pv + mp_s5[s_s5[i]]
			else:
				for i in s_recs.size():
					(s_recs[i] as Dictionary)["linh_thach"] = s_purses[i] + mp_s5[s_s5[i]]
		else:
			if check_dead_f:
				for i in s_recs.size():
					var pv: float = s_purses[i]
					if pv > -1e29:
						(s_recs[i] as Dictionary)["linh_thach"] = pv
			else:
				for i in s_recs.size():
					(s_recs[i] as Dictionary)["linh_thach"] = s_purses[i]
		for hp in deferred_head_pays as Array:
			var h_rec: Dictionary = hp[0]
			h_rec["linh_thach"] = float(h_rec.get("linh_thach", 0.0)) + float(hp[1])
	WorldEconomy.snapshot_pool_starts(db, money, markets)
	return out


# Fused single-pass execution of steps 2 (stipends), 3 (commons missions), and 4 (baskets & stones) over db.living_raw().
# Produces identical purses, desertions, pool flows, market fills, and MoneyLedger conservation as the 3-pass path.
static func _stipends_commons_baskets(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array) -> Dictionary:
	var cfg: Dictionary = _cfg(gd)
	var m_cfg: Dictionary = cfg.money
	var stip: Array = m_cfg.stipend
	var stip_max: int = stip.size() - 1
	var cash_share: float = 1.0 - float(m_cfg.kind_stipend)
	var stip_cash := PackedFloat64Array()
	stip_cash.resize(5)
	for rl in 5:
		stip_cash[rl] = float(stip[mini(rl, stip_max)]) * cash_share

	# Precompute per-sect stipend solvency from idx.sect_realm_counts (only ~61 sects).
	var sect_rc: Dictionary = idx.get("sect_realm_counts", {})
	var active_sect_rec: Dictionary = {}
	var solvent_sects: Dictionary = {}
	var insolvent_left: Dictionary = {}
	var insolvent_due: Dictionary = {}
	var insolvent_paid: Dictionary = {}
	var insolvent_mems: Dictionary = {}
	var stip_by_sect: Dictionary = {}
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
		for rl in 5:
			due += float(int(cnt[rl])) * stip_cash[rl]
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

	# Precompute per-market commons mission pay-per-realm from idx.heads_by_region (minus player if any).
	var band: Array = m_cfg.pool_band
	var mid_band: float = (float(band[0]) + float(band[1])) / 2.0
	var m_base: float = float(m_cfg.mission_base)
	var m_scale: Array = m_cfg.mission_scale
	var m_scale_max: int = m_scale.size() - 1
	var pay_rl := PackedFloat64Array()
	pay_rl.resize(5)
	for rl in 5:
		pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])

	var heads_np: Dictionary = idx.get("nonplayer_heads_by_region", idx.get("heads_by_region", {}))
	var n_markets: int = markets.size()
	var m_comm_pay: Array = []   # [PackedFloat64Array[5]]
	var m_comm_left := PackedFloat64Array()
	var m_comm_paid := PackedFloat64Array()
	var m_pool_slot: Array = []
	var m_turnover := PackedFloat64Array()
	var m_burned := PackedFloat64Array()
	var m_fill_sum := PackedFloat64Array()
	var m_fill_n := PackedInt64Array()
	m_comm_left.resize(n_markets)
	m_comm_paid.resize(n_markets)
	m_turnover.resize(n_markets)
	m_burned.resize(n_markets)
	m_fill_sum.resize(n_markets * 5)
	m_fill_n.resize(n_markets * 5)
	var reg_to_mi: Dictionary = {}
	var m_comm_abundant: bool = true
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var pool_id: String = "pool:%s" % str(m.sect_id)
		var slot: Array = money.slot_of(pool_id)
		m_pool_slot.append(slot)
		var pool_bal: float = float(slot[0].get(slot[1], 0.0)) if not slot.is_empty() else 0.0
		var budget: float = pool_bal / mid_band
		var want: float = 0.0
		var base_f: int = mi * 5
		for rid in m.regions:
			reg_to_mi[rid] = mi
			var hr: Variant = heads_np.get(rid)
			if hr is Array:
				for rl in 5:
					var cnt_rl: int = int((hr as Array)[rl])
					m_fill_n[base_f + rl] += cnt_rl
					want += float(cnt_rl) * pay_rl[rl]
		var f: float = minf(1.0, budget / maxf(want, 1e-9)) if budget > 0.0 and want > 0.0 else 0.0
		if want * f > pool_bal - 1e-4:
			m_comm_abundant = false
		var carr := PackedFloat64Array()
		carr.resize(5)
		var exact_comm_m: float = 0.0
		for rl in 5:
			var cp_r: float = pay_rl[rl] * f
			carr[rl] = cp_r
			exact_comm_m += float(m_fill_n[base_f + rl]) * cp_r
		m_comm_pay.append(carr)
		m_comm_left[mi] = pool_bal
		m_comm_paid[mi] = exact_comm_m
		m_turnover[mi] = 0.0
		m_burned[mi] = 0.0

	# Precompute per-region [market_idx, basket_costs_5, comm_pay_5] (~40 regions) with inlined basket_cost
	var bmix: Dictionary = cfg.classes.bmix
	var basket_arr: Array = cfg.demand.basket
	var basket_max: int = basket_arr.size() - 1
	var basket_f := PackedFloat64Array()
	basket_f.resize(5)
	for rl in 5:
		basket_f[rl] = float(basket_arr[mini(rl, basket_max)])
	var bmix_keys: Array = bmix.keys()
	var bmix_vals := PackedFloat64Array()
	bmix_vals.resize(bmix_keys.size())
	var bmix_sum: float = 0.0
	for bi in bmix_keys.size():
		var bv: float = float(bmix[bmix_keys[bi]])
		bmix_vals[bi] = bv
		bmix_sum += bv
	var reg_pack: Dictionary = {}
	var has_soa: bool = idx.has("soa_recs")
	if not has_soa:
		for r in db.all("regions"):
			var rid: String = str(r.id)
			var mi_v: Variant = reg_to_mi.get(rid)
			if mi_v == null:
				continue
			var mi: int = int(mi_v)
			var pi: Dictionary = r.get("price_index", {})
			var p_sum: float = 0.0
			if pi.is_empty():
				p_sum = bmix_sum
			else:
				for bi in bmix_keys.size():
					p_sum += bmix_vals[bi] * float(pi.get(bmix_keys[bi], 1.0))
			var arr := PackedFloat64Array()
			arr.resize(5)
			for rl in 5:
				arr[rl] = basket_f[rl] * p_sum
			reg_pack[rid] = [mi, arr, m_comm_pay[mi]]

	var res_arr: Array = m_cfg.reserve_by_realm
	var res_max: int = res_arr.size() - 1
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var rate_arr: Array = m_cfg.npc_rate_ref
	var spt_arr: Array = m_cfg.spt
	var spt_max: int = spt_arr.size() - 1
	var absorb_cap: float = float(m_cfg.absorb_cap)
	var res_f := PackedFloat64Array()
	var inv_spt_rate := PackedFloat64Array()
	var cap_lt := PackedFloat64Array()
	res_f.resize(5)
	inv_spt_rate.resize(5)
	cap_lt.resize(5)
	for rl in 5:
		res_f[rl] = float(res_arr[mini(rl, res_max)])
		var r_v: float = float(rate_arr[rl])
		var spt_v: float = float(spt_arr[mini(rl, spt_max)])
		cap_lt[rl] = absorb_cap * r_v * spt_v
		inv_spt_rate[rl] = 0.0 if r_v <= 0.0 else 1.0 / (spt_v * r_v)

	var place_region: Dictionary = idx.place_region
	var by_sect: Dictionary = {}
	var has_insolvent: bool = not insolvent_left.is_empty()
	var paused_regions: Dictionary = _MarketAuctions.s_spend_paused_regions(db)

	if idx.has("soa_recs"):
		# Ultra-fast PackedArray SoA pass using pre-packed 1-based s5 and r5 indices (zero inner multiplies/dict lookups).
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
				var si_t: int = soa_sect[i]
				soa_s5[i] = (si_t * 5 + soa_rl[i] + 1) if si_t >= 0 else 0
			idx["soa_s5"] = soa_s5
		var soa_r5: PackedInt32Array
		if idx.has("soa_r5"):
			soa_r5 = idx.soa_r5
		else:
			soa_r5 = PackedInt32Array()
			soa_r5.resize(n_npc)
			for i in n_npc:
				var ri_t: int = soa_reg[i]
				soa_r5[i] = (ri_t * 5 + soa_rl[i]) if ri_t >= 0 else -1
			idx["soa_r5"] = soa_r5
		var n_sects: int = sect_ids.size()
		var sect_pay_1 := PackedFloat64Array()   # 1-based: slot 0 = 0.0 for loose cultivators
		var sect_insolv := PackedByteArray()
		sect_pay_1.resize(n_sects * 5 + 1)
		sect_pay_1[0] = 0.0
		sect_insolv.resize(n_sects)
		for si in n_sects:
			var sid: String = sect_ids[si]
			var s5_base: int = si * 5 + 1
			if solvent_sects.has(sid):
				sect_insolv[si] = 0
				for rl in 5:
					sect_pay_1[s5_base + rl] = stip_cash[rl]
			elif has_insolvent and insolvent_left.has(sid):
				sect_insolv[si] = 1
				for rl in 5:
					sect_pay_1[s5_base + rl] = -1.0
			else:
				sect_insolv[si] = 0
				for rl in 5:
					sect_pay_1[s5_base + rl] = 0.0
		var n_regs: int = reg_ids.size()
		var n_r5: int = n_regs * 5
		if _r5_mi.size() < n_r5:
			_r5_mi.resize(n_r5); _r5_fidx.resize(n_r5); _r5_cost.resize(n_r5); _r5_inv_cost.resize(n_r5)
			_r5_comm.resize(n_r5); _r5_res.resize(n_r5); _r5_res_mc.resize(n_r5); _r5_full_bar.resize(n_r5)
			_r5_full_bar_mc.resize(n_r5); _r5_cost_mc.resize(n_r5); _r5_cost_cap_mc.resize(n_r5)
			_r5_cap.resize(n_r5); _r5_inv_spt.resize(n_r5); _r5_mult_slope.resize(n_r5)
			_r5_cap_bar_mc.resize(n_r5); _r5_cap_mult.resize(n_r5); _r5_sspend.resize(n_r5)
			_r5_cap_cnt.resize(n_r5); _r5_full_cnt.resize(n_r5); _r5_burned.resize(n_r5)
		_r5_cap_cnt.fill(0)
		_r5_full_cnt.fill(0)
		_r5_burned.fill(0.0)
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
		var r5_cap_cnt: PackedInt32Array = _r5_cap_cnt
		var r5_full_cnt: PackedInt32Array = _r5_full_cnt
		var r5_burned: PackedFloat64Array = _r5_burned
		var one_p_prov_max: float = 1.0 + prov_max
		var any_zero_cost: bool = false
		var all_regs_in_market: bool = true
		var inv_sspend: float = (1.0 / s_spend) if s_spend > 0.0 else 1e300
		for ri in n_regs:
			var rid: String = reg_ids[ri]
			var reg_auc_paused: bool = paused_regions.has(rid)
			var mi_v: Variant = reg_to_mi.get(rid)
			var r5_b: int = ri * 5
			if mi_v == null:
				all_regs_in_market = false
				for rl in 5:
					r5_mi[r5_b + rl] = -1
			else:
				var mi_r: int = int(mi_v)
				var r_rec: Dictionary = db.get_record("regions", rid)
				var pi_r: Dictionary = r_rec.get("price_index", {})
				var p_sum_r: float = 0.0
				if pi_r.is_empty():
					p_sum_r = bmix_sum
				else:
					for bi in bmix_keys.size():
						p_sum_r += bmix_vals[bi] * float(pi_r.get(bmix_keys[bi], 1.0))
				var cp_a: PackedFloat64Array = m_comm_pay[mi_r]
				var mf_b: int = mi_r * 5
				for rl in 5:
					var idx5: int = r5_b + rl
					var c_v: float = basket_f[rl] * p_sum_r
					if c_v <= 0.0:
						any_zero_cost = true
					var cm_v: float = cp_a[rl]
					var rs_v: float = res_f[rl]
					var fb_v: float = rs_v + c_v
					var cap_v: float = cap_lt[rl]
					var ispt_v: float = inv_spt_rate[rl]
					var eff_ss: float = 0.0 if (reg_auc_paused and rl >= 2) else s_spend
					r5_mi[idx5] = mi_r
					r5_fidx[idx5] = mf_b + rl
					r5_cost[idx5] = c_v
					r5_inv_cost[idx5] = (1.0 / c_v) if c_v > 0.0 else 0.0
					r5_comm[idx5] = cm_v
					r5_res[idx5] = rs_v
					r5_res_mc[idx5] = rs_v - cm_v
					r5_full_bar[idx5] = fb_v
					r5_full_bar_mc[idx5] = fb_v - cm_v
					r5_cost_mc[idx5] = c_v - cm_v
					r5_cost_cap_mc[idx5] = c_v + cap_v - cm_v
					r5_cap[idx5] = cap_v
					r5_inv_spt[idx5] = ispt_v
					r5_mult_slope[idx5] = one_p_prov_max * ispt_v
					r5_sspend[idx5] = eff_ss
					r5_cap_bar_mc[idx5] = (fb_v - cm_v + cap_v * inv_sspend) if eff_ss > 0.0 else 1e300
					r5_cap_mult[idx5] = one_p_prov_max * (1.0 + cap_v * ispt_v)
		if _soa_purses_buf.size() != n_npc:
			_soa_purses_buf.resize(n_npc)
		var soa_purses: PackedFloat64Array = _soa_purses_buf
		idx["soa_purses"] = soa_purses
		var use_econ_soa: bool = bool(idx.get("use_econ_soa", false))
		var soa_mult := PackedFloat64Array()
		if use_econ_soa:
			if _soa_mult_buf.size() != n_npc:
				_soa_mult_buf.resize(n_npc)
			soa_mult = _soa_mult_buf
		var safe_fast_math: bool = not any_zero_cost and s_spend <= 1.0 and res_f[0] >= 0.0 and res_f[1] >= 0.0 and res_f[2] >= 0.0 and res_f[3] >= 0.0 and res_f[4] >= 0.0
		var has_lt_key: bool = n_npc > 0 and (soa_recs[0] as Dictionary).has("linh_thach")
		if m_comm_abundant and safe_fast_math:
			if use_econ_soa and not check_dead and not has_insolvent and has_lt_key and all_regs_in_market:
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					var purse: float = float(p["linh_thach"]) + sect_pay_1[soa_s5[i]]
					var r5: int = soa_r5[i]
					if r5 >= 0:
						if purse >= r5_cap_bar_mc[r5]:
							purse -= r5_cost_cap_mc[r5]
							r5_cap_cnt[r5] += 1
							soa_mult[i] = r5_cap_mult[r5]
						elif purse >= r5_full_bar_mc[r5]:
							var burned: float = r5_sspend[r5] * (purse - r5_full_bar_mc[r5])
							r5_burned[r5] += burned
							purse -= r5_cost_mc[r5] + burned
							r5_full_cnt[r5] += 1
							soa_mult[i] = one_p_prov_max + burned * r5_mult_slope[r5]
						elif purse > r5_res_mc[r5]:
							var paid: float = purse - r5_res_mc[r5]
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
			elif use_econ_soa and has_lt_key and all_regs_in_market:
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					if check_dead and not bool(p.alive):
						soa_purses[i] = -1e30
						soa_mult[i] = -1.0
						continue
					var sp_v: float = sect_pay_1[soa_s5[i]]
					var purse: float = float(p["linh_thach"])
					if sp_v >= 0.0:
						purse += sp_v
					else:
						var si_in: int = soa_sect[i]
						var sid_i: String = sect_ids[si_in]
						(insolvent_mems[sid_i] as Array).append(p)
						var left_s: float = float(insolvent_left[sid_i])
						var sa_i: float = minf(stip_cash[soa_rl[i]], left_s)
						if sa_i > 0.0:
							purse += sa_i
							insolvent_left[sid_i] = left_s - sa_i
							insolvent_paid[sid_i] = float(insolvent_paid[sid_i]) + sa_i
					var r5: int = soa_r5[i]
					if r5 >= 0:
						if purse >= r5_cap_bar_mc[r5]:
							purse -= r5_cost_cap_mc[r5]
							r5_cap_cnt[r5] += 1
							soa_mult[i] = r5_cap_mult[r5]
						elif purse >= r5_full_bar_mc[r5]:
							var burned: float = r5_sspend[r5] * (purse - r5_full_bar_mc[r5])
							r5_burned[r5] += burned
							purse -= r5_cost_mc[r5] + burned
							r5_full_cnt[r5] += 1
							soa_mult[i] = one_p_prov_max + burned * r5_mult_slope[r5]
						elif purse > r5_res_mc[r5]:
							var paid: float = purse - r5_res_mc[r5]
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
			elif not check_dead and has_lt_key and all_regs_in_market:
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					var sp_v: float = sect_pay_1[soa_s5[i]]
					var purse: float = float(p["linh_thach"])
					if sp_v >= 0.0:
						purse += sp_v
					else:
						var si_in: int = soa_sect[i]
						var sid_i: String = sect_ids[si_in]
						(insolvent_mems[sid_i] as Array).append(p)
						var left_s: float = float(insolvent_left[sid_i])
						var sa_i: float = minf(stip_cash[soa_rl[i]], left_s)
						if sa_i > 0.0:
							purse += sa_i
							insolvent_left[sid_i] = left_s - sa_i
							insolvent_paid[sid_i] = float(insolvent_paid[sid_i]) + sa_i
					var r5: int = soa_r5[i]
					if r5 >= 0:
						purse += r5_comm[r5]
						var full_bar: float = r5_full_bar[r5]
						if purse >= full_bar:
							var after: float = purse - full_bar
							var burned: float = 0.0
							var new_sb: float = 0.0
							if after > 0.0:
								burned = r5_sspend[r5] * after
								var cap_r: float = r5_cap[r5]
								if burned > cap_r:
									burned = cap_r
								r5_burned[r5] += burned
								new_sb = burned * r5_inv_spt[r5]
							purse = purse - r5_cost[r5] - burned
							r5_full_cnt[r5] += 1
							p["prov"] = prov_max
							p["stone_boost"] = new_sb
						elif purse > r5_res[r5]:
							var paid: float = purse - r5_res[r5]
							var fill: float = paid / r5_cost[r5]
							purse -= paid
							m_turnover[r5_mi[r5]] += paid
							m_fill_sum[r5_fidx[r5]] += fill
							p["prov"] = prov_max * fill
							p["stone_boost"] = 0.0
						else:
							p["prov"] = 0.0
							p["stone_boost"] = 0.0
					soa_purses[i] = purse
			else:
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					if check_dead and not bool(p.alive):
						soa_purses[i] = -1e30
						if use_econ_soa:
							soa_mult[i] = -1.0
						continue
					var sp_v2: float = sect_pay_1[soa_s5[i]]
					var purse: float = float(p.get("linh_thach", 0.0))
					if sp_v2 >= 0.0:
						purse += sp_v2
					else:
						var si_in: int = soa_sect[i]
						var sid_i: String = sect_ids[si_in]
						(insolvent_mems[sid_i] as Array).append(p)
						var left_s: float = float(insolvent_left[sid_i])
						var sa_i: float = minf(stip_cash[soa_rl[i]], left_s)
						if sa_i > 0.0:
							purse += sa_i
							insolvent_left[sid_i] = left_s - sa_i
							insolvent_paid[sid_i] = float(insolvent_paid[sid_i]) + sa_i
					var r5: int = soa_r5[i]
					if r5 >= 0 and r5_mi[r5] >= 0:
						purse += r5_comm[r5]
						var full_bar: float = r5_full_bar[r5]
						var np2: float = 0.0
						var nsb2: float = 0.0
						if purse >= full_bar:
							var after: float = purse - full_bar
							var burned: float = 0.0
							if after > 0.0:
								burned = r5_sspend[r5] * after
								var cap_r: float = r5_cap[r5]
								if burned > cap_r:
									burned = cap_r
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
				var fc: int = r5_full_cnt[idx5]
				var cc: int = r5_cap_cnt[idx5]
				var tot_c: int = fc + cc
				if tot_c > 0:
					var mi_a: int = r5_mi[idx5]
					m_turnover[mi_a] += float(tot_c) * r5_cost[idx5]
					m_fill_sum[r5_fidx[idx5]] += float(tot_c)
					var rb: float = r5_burned[idx5] + float(cc) * r5_cap[idx5]
					if rb > 0.0:
						m_burned[mi_a] += rb
			for mi in n_markets:
				m_comm_left[mi] -= m_comm_paid[mi]
		else:
			if use_econ_soa:
				db._econ_dirty = false
			m_comm_paid.fill(0.0)
			m_fill_n.fill(0)
			for i in n_npc:
				var p: Dictionary = soa_recs[i]
				if check_dead and not bool(p.alive):
					soa_purses[i] = -1e30
					continue
				var rl: int = soa_rl[i]
				var s5: int = soa_s5[i]
				var sp_v3: float = sect_pay_1[s5]
				var purse: float = float(p.get("linh_thach", 0.0))
				if sp_v3 >= 0.0:
					purse += sp_v3
				else:
					var si_in: int = soa_sect[i]
					var sid_i: String = sect_ids[si_in]
					(insolvent_mems[sid_i] as Array).append(p)
					var left_s: float = float(insolvent_left[sid_i])
					var sa_i: float = minf(stip_cash[rl], left_s)
					if sa_i > 0.0:
						purse += sa_i
						insolvent_left[sid_i] = left_s - sa_i
						insolvent_paid[sid_i] = float(insolvent_paid[sid_i]) + sa_i
				var r5: int = soa_r5[i]
				if r5 >= 0:
					var mi: int = r5_mi[r5]
					if mi >= 0:
						var comm_a: float = minf(r5_comm[r5], m_comm_left[mi])
						if comm_a > 0.0:
							purse += comm_a
							m_comm_left[mi] -= comm_a
							m_comm_paid[mi] += comm_a
						var cost: float = r5_cost[r5]
						var excess: float = maxf(0.0, purse - res_f[rl])
						var spend: float = minf(cost, excess)
						var paid: float = minf(spend, purse)
						var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
						var stones_budget: float = r5_sspend[r5] * maxf(0.0, excess - spend)
						var st_spent: float = minf(stones_budget, cap_lt[rl])
						var rem: float = maxf(0.0, purse - paid)
						var burned: float = minf(st_spent, rem)
						if paid > 0.0 or burned > 0.0:
							purse = rem - burned
							m_turnover[mi] += paid
							m_burned[mi] += burned
						p["prov"] = prov_max * fill
						p["stone_boost"] = burned * inv_spt_rate[rl]
						var fidx: int = r5_fidx[r5]
						m_fill_sum[fidx] += fill
						m_fill_n[fidx] += 1
				soa_purses[i] = purse
	else:
		m_comm_paid.fill(0.0)
		m_fill_n.fill(0)
		# Fallback single pass over living NPCs when called without SoA arrays.
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
				continue
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			var purse: float = float(p.get("linh_thach", 0.0))
			var dirty_purse: bool = false
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				var slist: Variant = by_sect.get(sid)
				if slist == null:
					by_sect[sid] = [p]
				else:
					(slist as Array).append(p)
				if solvent_sects.has(sid):
					var sa: float = stip_cash[rl]
					if sa > 0.0:
						purse += sa
						dirty_purse = true
				elif has_insolvent and insolvent_left.has(sid):
					(insolvent_mems[sid] as Array).append(p)
					var left_s: float = float(insolvent_left[sid])
					var sa: float = minf(stip_cash[rl], left_s)
					if sa > 0.0:
						purse += sa
						dirty_purse = true
						insolvent_left[sid] = left_s - sa
						insolvent_paid[sid] = float(insolvent_paid[sid]) + sa
			var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
			var rp_v: Variant = reg_pack.get(rid)
			if rp_v != null:
				var rp: Array = rp_v as Array
				var mi: int = int(rp[0])
				var comm_a: float = minf((rp[2] as PackedFloat64Array)[rl], m_comm_left[mi])
				if comm_a > 0.0:
					purse += comm_a
					dirty_purse = true
					m_comm_left[mi] -= comm_a
					m_comm_paid[mi] += comm_a
				var cost: float = (rp[1] as PackedFloat64Array)[rl]
				var excess: float = maxf(0.0, purse - res_f[rl])
				var spend: float = minf(cost, excess)
				var paid: float = minf(spend, purse)
				var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
				p["prov"] = prov_max * fill
				var eff_ss_fb: float = 0.0 if (rl >= 2 and paused_regions.has(rid)) else s_spend
				var stones_budget: float = eff_ss_fb * maxf(0.0, excess - spend)
				var st_spent: float = minf(stones_budget, cap_lt[rl])
				var rem: float = maxf(0.0, purse - paid)
				var burned: float = minf(st_spent, rem)
				if paid > 0.0 or burned > 0.0:
					purse = rem - burned
					dirty_purse = true
					m_turnover[mi] += paid
					m_burned[mi] += burned
				p["stone_boost"] = burned * inv_spt_rate[rl]
				var fidx: int = mi * 5 + rl
				m_fill_sum[fidx] += fill
				m_fill_n[fidx] += 1
			if dirty_purse:
				p["linh_thach"] = purse

	# Finalize stipends (insolvent sects + ledger)
	var has_deserted: bool = false
	var deserted_sects: Dictionary = {}
	for sid in insolvent_left:
		var srec: Dictionary = active_sect_rec[sid]
		srec["treasury"] = float(insolvent_left[sid])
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

	# Finalize commons missions & baskets (pools + ledger + market fills)
	var comm_total: float = 0.0
	var bask_total: float = 0.0
	for mi in n_markets:
		var m: Dictionary = markets[mi]
		var slot: Array = m_pool_slot[mi]
		var cp: float = m_comm_paid[mi]
		if cp > 0.0 and not slot.is_empty():
			slot[0][slot[1]] = m_comm_left[mi]
			money.book_moved("commons_mission", cp)
			comm_total += cp
		var turn_m: float = m_turnover[mi]
		var burn_m: float = m_burned[mi]
		money.book_npc_baskets_and_stones("pool:%s" % str(m.sect_id), turn_m, burn_m)
		var fills: Array = []
		var base_f: int = mi * 5
		for rl in 5:
			var cnt_r: int = m_fill_n[base_f + rl]
			fills.append(1.0 if cnt_r == 0 else m_fill_sum[base_f + rl] / float(cnt_r))
		m["fill"] = fills
		m["turnover"] = float(m.get("turnover_player", 0.0)) + turn_m
		m["turnover_player"] = 0.0
		bask_total += turn_m

	idx["by_sect"] = by_sect
	return {"stipends": stip_total, "commons_missions": comm_total, "baskets": bask_total}


# The season's living cultivators (not the player, not beasts), once: by market, by sect, and place->region.
static func _index(db: WorldDB, markets: Array = []) -> Dictionary:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var region_market := {}
	var region_msect := {}
	for m in markets:
		var mid: String = str(m.id)
		var msid: String = str(m.sect_id)
		for rid in m.regions:
			region_market[rid] = mid
			region_msect[rid] = msid
	var place_region := {}
	for pl in db.all("places"):
		place_region[str(pl.id)] = str(pl.get("region_id", ""))
	var by_market := {}
	var by_sect := {}
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var rid: String = str(place_region.get(str(p.get("location_id", "")), ""))
		var mid: String = str(region_market.get(rid, ""))
		if mid != "":
			var mlist: Variant = by_market.get(mid)
			if mlist == null:
				by_market[mid] = [p]
			else:
				(mlist as Array).append(p)
		var sid: String = str(p.get("sect_id", ""))
		if sid != "":
			var slist: Variant = by_sect.get(sid)
			if slist == null:
				by_sect[sid] = [p]
			else:
				(slist as Array).append(p)
	return {"by_market": by_market, "by_sect": by_sect, "place_region": place_region, "region_msect": region_msect}


static func _cfg(gd: GameData) -> Dictionary:
	return gd.file(WorldEconomy.FILE)


# The active sect a holder id names ({} for none).
static func _sect(db: WorldDB, sid: String) -> Dictionary:
	var s: Dictionary = db.get_record("sects", sid)
	return s if not s.is_empty() and str(s.get("status", "")) == "active" else {}


# The great sect whose market a place's region belongs to ("" for none).
static func _market_sect(db: WorldDB, place: Dictionary) -> String:
	var mid: String = WorldEconomy.market_of_region(db, db.get_record("regions", str(place.get("region_id", ""))))
	return "" if mid == "" else str(db.get_record(WorldEconomy.TABLE, mid).get("sect_id", ""))


# 1. The mine faucet (Travel & Map Formula L's linh thach, Formula I's collect_mine, Formula H's wild split).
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
	for s in db.all("sects"):   # each sect's income before costs this season (Sects F4's gross_v)
		var auc_fee: float = float(s.get("auction_fee_income", 0.0))
		s["gross_income"] = auc_fee if auc_fee > 0.0 else 0.0
		if s.has("auction_fee_income"):
			s["auction_fee_income"] = 0.0
		if str(s.get("status", "")) == "active":
			var sid: String = str(s.id)
			active_sects[sid] = s
			var h_lv: int = int(s.get("levels", {}).get("holdings", 0))
			var coll: float = s_max * float(h_lv + 1) / (float(h_lv + 1) + h_half)
			sect_share[sid] = cm0 + one_m_cm0 * coll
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
		if ms != "":   # losses, theft and buried caches: the stash that found money is drawn from (user decision 2026-11-20)
			var lost: float = out * stash_mine_share
			stash_m[ms] = float(stash_m.get(ms, 0.0)) + lost
			total += lost
			out -= lost
		var hid: String = str(p.get("holder", ""))
		var holder_v: Variant = active_sects.get(hid)
		if holder_v != null:
			var holder: Dictionary = holder_v as Dictionary
			var share: float = float(sect_share[hid])
			var h_amt: float = out * share
			holder["gross_income"] = float(holder.gross_income) + h_amt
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


# 2. Cash stipends by realm (Sects F3; the kind share is paid in goods).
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
		if paid + 1e-6 < due:   # Sects F3: an unpaid sect loses members (Luyện Khí first, to the loose)
			_desert(gd, db, mems)
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": by_sect})
	return total


# Sects F3's stipend-shortfall desertions: desert_share of the sect's Luyện Khí members leave and become loose.
static func _desert(gd: GameData, db: WorldDB, members: Array) -> void:
	var lk: Array = members.filter(func(p): return int(p.get("realm_index", 0)) == 0 and not p.has("cast_key"))
	lk.sort_custom(func(a, b): return str(a.id) < str(b.id))
	var n: int = int(floor(float(gd.file("sects_members").economy.desert_share) * lk.size()))
	for i in n:
		var p: Dictionary = lk[i]
		p["sect_id"] = ""
		p["sect_rank"] = ""
		p["deserted"] = true


# Sects F3 and F13: each sect's head draws draw_mult x the stipend of their realm from the treasury each season (the
# leader's pull: Temperate 1, Indulgent 4; 1 by default), paid last, counted in the sect's cash costs.
static func _heads_draw(gd: GameData, db: WorldDB, money: MoneyLedger, deferred_pays: Variant = null) -> float:
	var stip: Array = _cfg(gd).money.stipend
	var stip_max: int = stip.size() - 1
	var total: float = 0.0
	var defer: bool = deferred_pays is Array
	var def_arr: Array = deferred_pays as Array if defer else []
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var head: Dictionary = db.get_record("people", str(s.get("leader_id", "")))
		if head.is_empty() or not bool(head.get("alive", false)) or bool(head.get("is_player", false)):
			continue
		var mult: float = float(SectPolitics.pulls_of(gd, db, s).get("draw_mult", 1.0))
		var due: float = mult * float(stip[clampi(int(head.get("realm_index", 0)), 0, stip_max)])
		var tr: float = float(s.get("treasury", 0.0))
		var paid: float = minf(maxf(0.0, due), tr)
		if paid > 0.0:
			s["treasury"] = tr - paid
			if defer:
				def_arr.append([head, paid])
			else:
				head["linh_thach"] = float(head.get("linh_thach", 0.0)) + paid
			s["cash_costs"] = float(s.get("cash_costs", 0.0)) + paid
			total += paid
	if total > 0.0:
		money.book_moved("heads_draw", total)
	return total


# Mission pay of realm [param rl] (Sects F12: base · scale[rl]).
static func mission_pay(gd: GameData, rl: int) -> float:
	var mp: Dictionary = _cfg(gd).money
	return float(mp.mission_base) * float(mp.mission_scale[clampi(rl, 0, mp.mission_scale.size() - 1)])


# Pays [param budget] from [param payer] to [param takers] (people records) as missions: each takes at most one at
# their realm's pay, all scaled alike when the budget is short. Returns what was paid.
static func _pay_missions(gd: GameData, money: MoneyLedger, payer: String, takers: Array, budget: float, cause: String) -> float:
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


# 3. Commons missions: a pool keeps pool_band seasons of mission cash, so it posts balance / mid-band a season.
static func _commons_missions(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array = []) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var band: Array = cfg.money.pool_band
	var mid: float = (float(band[0]) + float(band[1])) / 2.0
	var takers_by: Dictionary = idx.by_market
	var total: float = 0.0
	for m in markets:
		var pool: String = "pool:%s" % str(m.sect_id)
		total += _pay_missions(gd, money, pool, takers_by.get(str(m.id), []), money.balance(pool) / mid, "commons_mission")
	return total


# 4. Baskets (Formula L2): bought at local prices from the purse above reserve, paid to the pool; the market's mean
# fill by realm is kept (Formula C reads last season's), and each NPC's provisioned bonus is noted for its advance.
static func _baskets(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array = []) -> float:
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var cfg: Dictionary = _cfg(gd)
	var m_cfg: Dictionary = cfg.money
	var res_arr: Array = m_cfg.reserve_by_realm
	var res_max: int = res_arr.size() - 1
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var rate_arr: Array = m_cfg.npc_rate_ref
	var spt_arr: Array = m_cfg.spt
	var spt_max: int = spt_arr.size() - 1
	var absorb_cap: float = float(m_cfg.absorb_cap)
	var res_f := PackedFloat64Array()
	var rate_f := PackedFloat64Array()
	var spt_f := PackedFloat64Array()
	var cap_lt := PackedFloat64Array()
	res_f.resize(5)
	rate_f.resize(5)
	spt_f.resize(5)
	cap_lt.resize(5)
	for rl in 5:
		res_f[rl] = float(res_arr[mini(rl, res_max)])
		rate_f[rl] = float(rate_arr[rl])
		spt_f[rl] = float(spt_arr[mini(rl, spt_max)])
		cap_lt[rl] = absorb_cap * rate_f[rl] * spt_f[rl]
	var total: float = 0.0
	var takers_by: Dictionary = idx.by_market
	var place_region: Dictionary = idx.get("place_region", {})
	var cost_by_reg: Dictionary = {}
	for r in db.all("regions"):
		var rid: String = str(r.id)
		var pi: Dictionary = r.get("price_index", {})
		var arr := PackedFloat64Array()
		arr.resize(5)
		for rl in 5:
			arr[rl] = EconomyRules.basket_cost(cfg, rl, pi)
		cost_by_reg[rid] = arr
	var fallback_costs := PackedFloat64Array()
	fallback_costs.resize(5)
	for rl in 5:
		fallback_costs[rl] = EconomyRules.basket_cost(cfg, rl, {})
	# Direct place_id -> PackedFloat64Array[5] costs so _baskets does 1 dict lookup per NPC instead of 2
	var paused_regions: Dictionary = _MarketAuctions.s_spend_paused_regions(db)
	var place_costs: Dictionary = {}
	var place_paused: Dictionary = {}
	for pid_k in place_region:
		var rid_k: String = str(place_region[pid_k])
		place_costs[pid_k] = cost_by_reg.get(rid_k, fallback_costs)
		if paused_regions.has(rid_k):
			place_paused[pid_k] = true
	for m in markets:
		var pool: String = "pool:%s" % str(m.sect_id)
		var sum_fill := [0.0, 0.0, 0.0, 0.0, 0.0]
		var n := [0, 0, 0, 0, 0]
		var turnover: float = 0.0
		var stones_burned: float = 0.0
		var recs: Array = takers_by.get(str(m.id), [])
		for p in recs:
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			var loc_p: String = str(p.get("location_id", ""))
			var rcosts: PackedFloat64Array = place_costs.get(loc_p, fallback_costs)
			var cost: float = rcosts[rl]
			var purse: float = float(p.get("linh_thach", 0.0))
			var excess: float = maxf(0.0, purse - res_f[rl])
			var spend: float = minf(cost, excess)
			var paid: float = minf(spend, purse)
			var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
			p["prov"] = prov_max * fill
			# Formula J: s_spend of what is left above reserve goes to stones, up to the absorb cap at the realm's rate
			# (paused for realm >= 2 NPCs in a Great Seat region during T-4..T-1 Auction notice; market.md Rule 10).
			var eff_ss_b: float = 0.0 if (rl >= 2 and place_paused.has(loc_p)) else s_spend
			var stones_budget: float = eff_ss_b * maxf(0.0, excess - spend)
			var st_spent: float = minf(stones_budget, cap_lt[rl])
			var rem: float = maxf(0.0, purse - paid)
			var burned: float = minf(st_spent, rem)
			if paid > 0.0 or burned > 0.0:
				p["linh_thach"] = rem - burned
				turnover += paid
				stones_burned += burned
			var rate: float = rate_f[rl]
			p["stone_boost"] = 0.0 if rate <= 0.0 else burned / spt_f[rl] / rate
			sum_fill[rl] = float(sum_fill[rl]) + fill
			n[rl] = int(n[rl]) + 1
		money.book_npc_baskets_and_stones(pool, turnover, stones_burned)
		var fills: Array = []
		for rl in 5:
			fills.append(1.0 if int(n[rl]) == 0 else float(sum_fill[rl]) / float(n[rl]))
		m["fill"] = fills
		m["turnover"] = float(m.get("turnover_player", 0.0)) + turnover
		m["turnover_player"] = 0.0
		total += turnover
	return total


# 4b. Artifact workshop aggregate fuel (artifact-refining.md Rule 11, AC-AR-15, AC-RE-29):
# burns Σ (float(m.crafted[cid].get("out", 0.0)) / max(0.1, ps_m)) * base_fuel_rate from "pool:<sect_id>"
# under cause "burn_craft", clamped cleanly at each pool's balance (never negative, Formula H |gap| == 0).
static func _workshop_fuel(gd: GameData, db: WorldDB, money: MoneyLedger, markets: Array = []) -> float:
	if gd == null or db == null or money == null:
		return 0.0
	if gd.registry != null and not gd.registry.has_file("crafting_refining"):
		return 0.0
	var base_rate: float = float(gd.file("crafting_refining").get("base_fuel_rate", 0.0))
	if base_rate <= 0.0:
		return 0.0
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var ps: float = float(_cfg(gd).get("crafted", {}).get("ps", 0.7))
	var takes: Array = []
	for m in markets:
		var crafted_v: Variant = m.get("crafted", null)
		if not (crafted_v is Dictionary) or (crafted_v as Dictionary).is_empty():
			continue
		var crafted: Dictionary = crafted_v as Dictionary
		var art_out: float = 0.0
		for cid in crafted:
			var cd_v: Variant = crafted[cid]
			if not (cd_v is Dictionary):
				continue
			var cd: Dictionary = cd_v as Dictionary
			var kind: String = str(cd.get("kind", CraftEconomy.kind_of_class(str(cid))))
			if kind != "artifact":
				continue
			art_out += maxf(0.0, float(cd.get("out", 0.0)))
		if art_out <= 0.0:
			continue
		var ps_m: float = maxf(0.1, CraftEconomy.ps_at(gd, db, m, "artifact", ps))
		var fuel: float = (art_out / ps_m) * base_rate
		if fuel > 0.0:
			takes.append(["pool:%s" % str(m.sect_id), fuel])
	if takes.is_empty():
		return 0.0
	return money.burn_many(takes, "burn_craft")


# 4c. NPC talisman workshop aggregate spirit-stone ink burn (talismans.md Rule 9, AC-TL-16, AC-RE-60):
# iterates markets in WorldEconomy._sorted_markets(db) order and crafted classes in sorted cid order
# (talisman1..4), computing ink_npc_raw[m, c] = ink_frac * (out[m, c] / max(ink_ps_floor, ps_at[m, c])),
# clamping per market to min(money.balance("pool:<m.sect_id>"), sum_raw), and burning strictly from
# pool:<m.sect_id> via money.burn_many(..., "burn_craft") — never touching sect treasuries.
static func _burn_talisman_npc_ink(gd: GameData, db: WorldDB, money: MoneyLedger, markets: Array = []) -> float:
	if gd == null or db == null or money == null:
		return 0.0
	if gd.registry != null and not gd.registry.has_file(Talismans.CONFIG_FILE):
		return 0.0
	var ink_frac: float = float(gd.file(Talismans.CONFIG_FILE).get("ink_frac", 0.0))
	if ink_frac <= 0.0:
		return 0.0
	if markets.is_empty():
		markets = WorldEconomy._sorted_markets(db)
	var crafted_cfg: Dictionary = _cfg(gd).get("crafted", {})
	var ps: float = float(crafted_cfg.get("ps", 0.8))
	var ps_floor: float = maxf(1e-6, float(crafted_cfg.get("ink_ps_floor", 0.05)))
	var tal_cids: Array[String] = ["talisman1", "talisman2", "talisman3", "talisman4"]
	var takes: Array = []
	for m in markets:
		var crafted_v: Variant = m.get("crafted", null)
		if not (crafted_v is Dictionary) or (crafted_v as Dictionary).is_empty():
			continue
		var crafted: Dictionary = crafted_v as Dictionary
		var ps_m: float = CraftEconomy.ps_at(gd, db, m, "talisman", ps)
		var sum_raw: float = 0.0
		for cid in tal_cids:
			var cd_v: Variant = crafted.get(cid, null)
			if not (cd_v is Dictionary):
				continue
			var cd: Dictionary = cd_v as Dictionary
			var out_v: float = maxf(0.0, float(cd.get("out", 0.0)))
			if out_v <= 0.0:
				continue
			var ps_eff: float = maxf(ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_m)
			sum_raw += ink_frac * (out_v / ps_eff)
		if sum_raw <= 0.0:
			continue
		var pool_id: String = "pool:%s" % str(m.sect_id)
		var paid: float = minf(money.balance(pool_id), sum_raw)
		if paid > 0.0:
			takes.append([pool_id, paid])
	if takes.is_empty():
		return 0.0
	return money.burn_many(takes, "burn_craft")


# 5. Market tax (Sects F3: tf · trade_mult · Turn_m, tf = tf0 + tf_step · Tax) and Inc_goods (Formula I: what each
# great sect collected of its market's goods, less what it keeps in kind, sold at P · sell_bulk), paid by the pool.
static func _market_income(gd: GameData, db: WorldDB, money: MoneyLedger, markets: Array = [], idx: Dictionary = {}) -> float:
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
			var pv: Dictionary = r.get("production_value", {})
			var by_c := {}
			for g in pv:
				var cv: Variant = good_cls.get(g)
				var cid: String = cv as String if cv != null else WorldEconomy.class_of(gd, str(g))
				by_c[cid] = float(by_c.get(cid, 0.0)) + float(pv[g])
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
		var pool_slot: Array = money.slot_of("pool:%s" % str(s.id))
		var pool_bal: float = float(pool_slot[0].get(pool_slot[1], 0.0)) if not pool_slot.is_empty() else 0.0
		var tax_dial: int = int(s.get("dials", {}).get("tax", 2))
		var tf: float = tf0 + tf_step * tax_dial
		var tax: float = tf * EconomyRules.trade_mult(cfg, int(lv.get("trade", 0))) * float(m.get("turnover", 0.0))
		var shares: Dictionary = shares_by_market.get(str(m.id), {str(m.sect_id): 1.0})
		for sid in shares:   # Sects F3: each sect of the market taxes its share of the land's value (share_s)
			var want_t: float = maxf(0.0, tax * float(shares[sid]))
			var got: float = minf(want_t, pool_bal)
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
		var m_regs: Dictionary = m.regions
		var reg_rvc_acc: Array = []
		for rid in m_regs:
			var rvc: Variant = reg_val_by_class.get(rid)
			if rvc is Dictionary:
				reg_rvc_acc.append([rvc as Dictionary, float(m_regs[rid].get("acc", 1.0))])
		for k in m.classes:
			var c: Dictionary = m.classes[k]
			var reached: float = 0.0
			for ra in reg_rvc_acc:
				reached += float((ra[0] as Dictionary).get(k, 0.0)) * float(ra[1])
			var coll: float = collect * reached
			var own: float = minf(coll, kind_left)
			kind_left -= own
			var sold_q: float = maxf(0.0, coll - own)
			income += sold_q * float(c.p) * sell_bulk
		s["kind_due"] = maxf(0.0, kind_left)
		var sold: float = minf(maxf(0.0, income), pool_bal)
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
	var sect_ids := PackedStringArray()
	var sid_to_sidx := {}
	for s in db.all("sects"):
		if str(s.get("status", "")) == "active":
			var sid_a: String = str(s.id)
			sid_to_sidx[sid_a] = sect_ids.size()
			sect_ids.append(sid_a)
	var n_s: int = sect_ids.size()
	var n_m: int = markets.size()
	var reg_to_mi: Dictionary = {}
	var mi_sect := PackedStringArray()
	var mi_sidx := PackedInt32Array()
	mi_sect.resize(n_m)
	mi_sidx.resize(n_m)
	var tot_m := PackedFloat64Array()
	tot_m.resize(n_m)
	for mi in n_m:
		var m: Dictionary = markets[mi]
		var msid: String = str(m.sect_id)
		mi_sect[mi] = msid
		mi_sidx[mi] = int(sid_to_sidx.get(msid, -1))
		for rid in m.regions:
			reg_to_mi[str(rid)] = mi
	var flat_ms := PackedFloat64Array()
	flat_ms.resize(n_m * n_s)
	var sp_soa: Dictionary = _site_places_soa(gd, db)
	var sp_reg_ids: PackedStringArray = sp_soa.reg_ids
	var ridx_to_mi := PackedInt32Array()
	ridx_to_mi.resize(sp_reg_ids.size())
	for ri in sp_reg_ids.size():
		ridx_to_mi[ri] = int(reg_to_mi.get(sp_reg_ids[ri], -1))
	var sp_p: Array = sp_soa.p
	var sp_ridx: PackedInt32Array = sp_soa.ridx
	var sp_sd: Array = sp_soa.sd
	var sp_hd: Array = sp_soa.hd
	var sp_uv: PackedFloat64Array = sp_soa.uv
	for i in int(sp_soa.n):
		var ri_p: int = sp_ridx[i]
		if ri_p < 0:
			continue
		var mi: int = ridx_to_mi[ri_p]
		if mi < 0:
			continue
		var v: float = 0.0
		var s_d: Variant = sp_sd[i]
		if s_d != null:
			v += float((s_d as Dictionary).get("last_output", 0.0)) * sp_uv[i]
		var h_d: Variant = sp_hd[i]
		if h_d != null:
			v += float((h_d as Dictionary).get("last_output", 0.0))
		if v <= 0.0:
			continue
		var p: Dictionary = sp_p[i]
		var hid_v: Variant = p.get("holder")
		var sidx: int = int(sid_to_sidx.get(hid_v, -1)) if (hid_v != null and str(hid_v) != "") else -1
		if sidx < 0:
			sidx = mi_sidx[mi]
		if sidx >= 0:
			flat_ms[mi * n_s + sidx] += v
		tot_m[mi] += v
	var out: Dictionary = {}
	for mi in n_m:
		var m: Dictionary = markets[mi]
		var mid: String = str(m.id)
		var tot: float = tot_m[mi]
		if tot <= 0.0:
			out[mid] = {mi_sect[mi]: 1.0}
		else:
			var bm := {}
			var inv_tot: float = 1.0 / tot
			var mb: int = mi * n_s
			for si in n_s:
				var fv: float = flat_ms[mb + si]
				if fv > 0.0:
					bm[sect_ids[si]] = fv * inv_tot
			out[mid] = bm
	return out


# Sects F3's share_s: each sect's share of its market's production value (V_own, Formula I: the sites it holds, mines
# in linh thach and goods at P = 1), the great sect taking what no vassal holds. {sect id: share}.
static func _v_own_shares(gd: GameData, db: WorldDB, m: Dictionary) -> Dictionary:
	var unit: Dictionary = gd.file(MapProduction.DATA_FILE).unit_value
	var by := {}
	var total: float = 0.0
	for p in db.all("places"):
		if not m.regions.has(str(p.get("region_id", ""))):
			continue
		var v: float = 0.0
		if p.has("site"):
			v += float(p.site.get("last_output", 0.0)) * float(unit.get(str(p.site.get("resource", "")), 1))
		if p.has("herb_site"):
			v += float(p.herb_site.get("last_output", 0.0))
		if v <= 0.0:
			continue
		var h: Dictionary = _sect(db, str(p.get("holder", "")))
		var sid: String = str(h.id) if not h.is_empty() else str(m.sect_id)
		by[sid] = float(by.get(sid, 0.0)) + v
		total += v
	if total <= 0.0:
		return {str(m.sect_id): 1.0}
	for sid in by:
		by[sid] = float(by[sid]) / total
	return by


# A region's production value of class [param cid] this season (the contract's production_value).
static func _region_value(gd: GameData, db: WorldDB, rid: String, cid: String) -> float:
	var v: float = 0.0
	var pv: Dictionary = db.get_record("regions", rid).get("production_value", {})
	for g in pv:
		if WorldEconomy.class_of(gd, str(g)) == cid:
			v += float(pv[g])
	return v


# 6. The treasury rule (Formula H): invest above R = reserve_mult · Cost (Cost: this season's cash stipends), inv_miss
# of it as missions to the sect's members, the rest to a track: its cash share burned, its kind share kept from next
# season's goods sales.
static func _treasury_rule(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, year: int = 0, season_i: int = 0, provs_by_payer_opt: Variant = null) -> float:
	var cfg: Dictionary = _cfg(gd)
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var members: Dictionary = idx.get("by_sect", {})
	var provs_by_payer: Variant = provs_by_payer_opt if (provs_by_payer_opt is Dictionary and not (provs_by_payer_opt as Dictionary).is_empty()) else null
	var total: float = 0.0
	var rm_mult: float = float(cfg.money.reserve_mult)
	var def_inv_frac: float = float(cfg.money.inv_frac)
	var inv_miss_f: float = float(cfg.money.inv_miss)
	var goods_frac_f: float = float(cfg.demand.goods_frac)
	var investors: Array = []   # [s, sid, treasury, pl, t]
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var sid: String = str(s.id)
		var tr_bal: float = float(s.get("treasury", 0.0))
		var cost: float = float(stip.get(sid, 0.0)) + float(s.get("cash_costs", 0.0))
		var reserve_v: float = (1.0 + rm_mult) * cost
		if tr_bal <= reserve_v:
			continue
		var pl: Dictionary = SectPolitics.pulls_of(gd, db, s)
		var inv_frac: float = float(pl.get("invest_share", def_inv_frac))
		var inv_v: float = (tr_bal - reserve_v) * inv_frac
		if inv_v <= 0.0:
			continue
		var miss_v: float = inv_v * inv_miss_f
		var track_v: float = inv_v - miss_v
		var track_cash_v: float = track_v * (1.0 - goods_frac_f)
		var t := {
			"invest": inv_v,
			"missions": miss_v,
			"track": track_v,
			"track_kind": track_v - track_cash_v,
			"track_cash": track_cash_v,
		}
		investors.append([s, sid, "sect:%s" % sid, pl, t])
	if investors.is_empty():
		return 0.0
	if members.is_empty() and idx.has("soa_recs") and idx.has("sect_realm_counts"):
		# Ultra-fast flat SoA treasury mission payout (zero member array allocations, zero _pay_missions loops).
		var sect_ids: PackedStringArray = idx.soa_sect_ids
		var sid_to_idx: Dictionary = idx.soa_sid_to_idx
		var sect_rc: Dictionary = idx.sect_realm_counts
		var n_sects: int = sect_ids.size()
		var m_base: float = float(cfg.money.mission_base)
		var m_scale: Array = cfg.money.mission_scale
		var m_scale_max: int = m_scale.size() - 1
		var pay_rl := PackedFloat64Array()
		pay_rl.resize(5)
		for rl in 5:
			pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])
		var miss_active := PackedByteArray()
		var miss_pay_1 := PackedFloat64Array()   # 1-based: slot 0 = 0.0 for loose cultivators
		var miss_left := PackedFloat64Array()
		var miss_paid := PackedFloat64Array()
		var mem_counts := PackedInt32Array()
		miss_active.resize(n_sects)
		miss_pay_1.resize(n_sects * 5 + 1)
		miss_pay_1[0] = 0.0
		miss_left.resize(n_sects)
		miss_paid.resize(n_sects)
		mem_counts.resize(n_sects)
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
				var cnt: Array = cnt_v as Array
				for rl in 5:
					var c_r: int = int(cnt[rl])
					cnt_tot += c_r
					want += float(c_r) * pay_rl[rl]
			mem_counts[si] = cnt_tot
			var budget_m: float = float(t.missions)
			var tr_now: float = float(s.get("treasury", 0.0))
			miss_left[si] = tr_now
			if cnt_tot > 0 and budget_m > 0.0 and tr_now > 0.0 and want > 0.0:
				var f: float = minf(1.0, budget_m / maxf(want, 1e-9))
				var s5_b: int = si * 5 + 1
				var exact_paid: float = 0.0
				var cnt_a: Array = cnt_v as Array
				for rl in 5:
					var mp_r: float = pay_rl[rl] * f
					miss_pay_1[s5_b + rl] = mp_r
					exact_paid += float(int(cnt_a[rl])) * mp_r
				if exact_paid > tr_now - 1e-4:
					miss_abundant = false
				else:
					miss_paid[si] = exact_paid
					miss_left[si] = tr_now - exact_paid
				miss_active[si] = 1
				any_miss = true
		if any_miss:
			var use_purses: bool = idx.has("soa_purses")
			if use_purses and miss_abundant:
				# Merged directly into the single final purse flush loop in WorldMoney.season()!
				idx["miss_pay_s5"] = miss_pay_1
			else:
				var soa_recs: Array = idx.soa_recs
				var soa_sect: PackedInt32Array = idx.soa_sect
				var soa_rl: PackedInt32Array = idx.soa_rl
				var check_dead: bool = bool(idx.get("soa_has_deaths", false))
				var has_des: bool = bool(idx.get("has_deserted", false))
				for inv in investors:
					var s_r: Dictionary = inv[0]
					var si_v2: Variant = sid_to_idx.get(inv[1])
					if si_v2 != null:
						var si2: int = int(si_v2)
						miss_left[si2] = float(s_r.get("treasury", 0.0))
						miss_paid[si2] = 0.0
				var s_purses_fb: PackedFloat64Array = idx.soa_purses if use_purses else PackedFloat64Array()
				for i in soa_recs.size():
					var si: int = soa_sect[i]
					if si >= 0 and miss_active[si] == 1:
						var p: Dictionary = soa_recs[i]
						if check_dead and not bool(p.alive):
							continue
						if has_des and str(p.get("sect_id", "")) == "":
							continue
						var amt: float = minf(miss_pay_1[si * 5 + soa_rl[i] + 1], miss_left[si])
						if amt > 0.0:
							if use_purses:
								s_purses_fb[i] += amt
							else:
								p["linh_thach"] = float(p.get("linh_thach", 0.0)) + amt
							miss_left[si] -= amt
							miss_paid[si] += amt
		var tot_miss_moved: float = 0.0
		var tot_works_burned: float = 0.0
		for inv in investors:
			var s: Dictionary = inv[0]
			var sid: String = inv[1]
			var pl: Dictionary = inv[3]
			var t: Dictionary = inv[4]
			var si_v: Variant = sid_to_idx.get(sid)
			var paid: float = 0.0
			var mem_n: int = 0
			var tr_after: float = float(s.get("treasury", 0.0))
			if si_v != null:
				var si: int = int(si_v)
				paid = miss_paid[si]
				mem_n = mem_counts[si]
				tr_after = miss_left[si]
				tot_miss_moved += paid
			var burn_want: float = maxf(0.0, float(t.track_cash))
			var burned: float = minf(burn_want, tr_after)
			s["treasury"] = tr_after - burned
			tot_works_burned += burned
			s["kind_due"] = float(s.get("kind_due", 0.0)) + float(t.track_kind)
			var works: float = 0.0
			var ft: String = str(pl.get("first_track", ""))
			if SectEconomy.invest_track(gd, s, ft) == "holdings":
				if provs_by_payer == null:
					provs_by_payer = ProvinceBuildings.provinces_by_payer(db)
				works = SectWorks.build_best(gd, db, s, float(t.track), year, season_i, mem_n, (provs_by_payer as Dictionary).get(sid, []))
			SectEconomy.invest(gd, s, float(t.track) - works, ft)
			total += paid + burned
		if tot_miss_moved > 0.0:
			money.book_moved("treasury_mission", tot_miss_moved)
		if tot_works_burned > 0.0:
			money.book_burned("works", tot_works_burned)
		return total
	for inv in investors:
		var s: Dictionary = inv[0]
		var sid: String = inv[1]
		var treasury: String = inv[2]
		var pl: Dictionary = inv[3]
		var t: Dictionary = inv[4]
		var mems: Array = members.get(sid, [])
		var paid: float = _pay_missions(gd, money, treasury, mems, float(t.missions), "treasury_mission")
		var burned: float = money.burn(treasury, float(t.track_cash), "works")
		s["kind_due"] = float(s.get("kind_due", 0.0)) + float(t.track_kind)
		var works: float = 0.0
		var ft: String = str(pl.get("first_track", ""))   # the leader's first track settles F19's ties (F15)
		if SectEconomy.invest_track(gd, s, ft) == "holdings":   # Holdings money first builds works on the sect's land
			if provs_by_payer == null:
				provs_by_payer = ProvinceBuildings.provinces_by_payer(db)
			works = SectWorks.build_best(gd, db, s, float(t.track), year, season_i, mems.size(), (provs_by_payer as Dictionary).get(sid, []))
		SectEconomy.invest(gd, s, float(t.track) - works, ft)   # F19's track takes the rest (F1 raises its level)
		total += paid + burned
	return total


## Settles a dead NPC's purse (Formula H's heirless burn): to the heir (Inheritance.heir_of) if any; else to the sect's
## treasury if a member; else lost_frac burns and the rest goes to the lost-stash pool of the market where they died.
static func settle_death(gd: GameData, db: WorldDB, money: MoneyLedger, dead: Dictionary, heir_id: String) -> void:
	db.sync_purse(str(dead.get("id", "")))
	var purse: float = float(dead.get("linh_thach", 0.0))
	if purse <= 0.0:
		return
	var who: String = "npc:%s" % str(dead.id)   # called before the record is marked dead, while the purse counts in M
	if heir_id != "" and db.has_record("people", heir_id) and bool(db.get_record("people", heir_id).get("alive", false)):
		money.transfer(who, "npc:%s" % heir_id, purse, "inheritance")
		return
	var sid: String = str(dead.get("sect_id", ""))
	if sid != "" and not _sect(db, sid).is_empty():
		money.transfer(who, "sect:%s" % sid, purse, "inheritance")
		return
	money.burn(who, purse * float(_cfg(gd).money.lost_frac), "heirless")
	var ms: String = _market_sect(db, db.get_record("places", str(dead.get("location_id", ""))))
	if ms != "":
		money.transfer(who, "stash:%s" % ms, money.balance(who), "heirless")
	else:
		money.burn(who, money.balance(who), "heirless")
