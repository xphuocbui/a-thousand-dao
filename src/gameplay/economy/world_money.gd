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

static var _mine_places_cache: Dictionary = {}   # db_id -> [count_places, [place records]]
static var _site_places_cache: Dictionary = {}   # db_id -> [count_places, {p, ridx, n_regs, reg_ids, sd, hd, uv, n}]


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_mine_places_cache.erase(db_id)
	_site_places_cache.erase(db_id)
static var _wf_hall_meta_cache: Dictionary = {}  # gd_id -> [hk_pill, hk_art, hk_tal, ps_k]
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
	var wf: Dictionary = _workshop_fuel(gd, db, money, markets)
	out["workshop_fuel"] = wf
	out["talisman_npc_ink"] = float(wf["talisman"])
	out["market_income"] = _market_income(gd, db, money, markets, idx)
	out["sects"] = SectEconomy.season(gd, db, money)   # upkeep and tribute (Sects F1, F4) before the treasury rule
	var provs_box: Array = []
	out["works_upkeep"] = SectWorks.upkeep(gd, db, money, provs_box)   # zero-copy provs_by_payer reference
	var provs_by_payer: Variant = provs_box[0] if not provs_box.is_empty() else null
	var deferred_head_pays: Variant = [] if use_deferred_purse else null
	out["heads_draw"] = _heads_draw(gd, db, money, deferred_head_pays)
	out["compact_dues"] = compact_dues(gd, db, money)
	out["invest"] = _treasury_rule(gd, db, money, idx, year, season_i, provs_by_payer)
	if use_deferred_purse and idx.has("soa_purses"):
		var s_recs: Array = idx.soa_recs
		var s_purses: PackedFloat64Array = idx.soa_purses
		var check_dead_f: bool = bool(idx.get("soa_has_deaths", false))
		var skip_unchanged: bool = bool(idx.get("soa_has_lt_key", false)) and idx.has("soa_old_purses")
		var s_old_purses: PackedFloat64Array = idx.soa_old_purses if skip_unchanged else PackedFloat64Array()
		var final_purses_out := PackedFloat64Array()
		var used_native_flush: bool = false
		if _WorldSimBackend.is_native_available() and not s_recs.is_empty():
			var mp_s5_n: PackedFloat64Array = idx.miss_pay_s5 if idx.has("miss_pay_s5") else PackedFloat64Array()
			var s_s5_n: PackedInt32Array = idx.soa_s5 if (not mp_s5_n.is_empty() and idx.has("soa_s5")) else PackedInt32Array()
			var s_alive_n: PackedByteArray = idx.get("soa_alive_mask", PackedByteArray()) if check_dead_f else PackedByteArray()
			var miss_res: Dictionary = _WorldSimBackend.apply_mission_payouts_and_sum(s_purses, s_old_purses, s_s5_n, mp_s5_n, s_alive_n)
			if not miss_res.is_empty():
				used_native_flush = true
				var final_purses: PackedFloat64Array = miss_res.purses
				final_purses_out = final_purses
				var changed_idx: PackedInt32Array = miss_res.changed_indices
				for ci in changed_idx:
					(s_recs[ci] as Dictionary)["linh_thach"] = final_purses[ci]
		if not used_native_flush:
			if idx.has("miss_pay_s5"):
				var mp_s5: PackedFloat64Array = idx.miss_pay_s5
				var s_s5: PackedInt32Array = idx.soa_s5
				# Detach _soa_purses_buf & idx["soa_purses"] so in-place update avoids CoW and yields final_purses.
				idx.erase("soa_purses")
				_soa_purses_buf = PackedFloat64Array()
				if check_dead_f:
					if skip_unchanged:
						for i in s_recs.size():
							var pv: float = s_purses[i]
							if pv > -1e29:
								var np: float = pv + mp_s5[s_s5[i]]
								s_purses[i] = np
								if np != s_old_purses[i]:
									(s_recs[i] as Dictionary)["linh_thach"] = np
					else:
						for i in s_recs.size():
							var pv: float = s_purses[i]
							if pv > -1e29:
								var np2: float = pv + mp_s5[s_s5[i]]
								s_purses[i] = np2
								(s_recs[i] as Dictionary)["linh_thach"] = np2
				else:
					if skip_unchanged:
						for i in s_recs.size():
							var np: float = s_purses[i] + mp_s5[s_s5[i]]
							s_purses[i] = np
							if np != s_old_purses[i]:
								(s_recs[i] as Dictionary)["linh_thach"] = np
					else:
						for i in s_recs.size():
							var np2: float = s_purses[i] + mp_s5[s_s5[i]]
							s_purses[i] = np2
							(s_recs[i] as Dictionary)["linh_thach"] = np2
				_soa_purses_buf = s_purses
				final_purses_out = s_purses
			else:
				if check_dead_f:
					if skip_unchanged:
						for i in s_recs.size():
							var pv: float = s_purses[i]
							if pv > -1e29 and pv != s_old_purses[i]:
								(s_recs[i] as Dictionary)["linh_thach"] = pv
					else:
						for i in s_recs.size():
							var pv: float = s_purses[i]
							if pv > -1e29:
								(s_recs[i] as Dictionary)["linh_thach"] = pv
				else:
					if skip_unchanged:
						for i in s_recs.size():
							var pv: float = s_purses[i]
							if pv != s_old_purses[i]:
								(s_recs[i] as Dictionary)["linh_thach"] = pv
					else:
						for i in s_recs.size():
							(s_recs[i] as Dictionary)["linh_thach"] = s_purses[i]
				final_purses_out = s_purses
		var head_upd: Dictionary = {}
		var pslot_m: Dictionary = db.person_slots_view()
		var head_slots_ok: bool = db.are_person_slots_ready() and idx.has("soa_slot")
		for hp in deferred_head_pays as Array:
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
		if not final_purses_out.is_empty() and (head_slots_ok or (deferred_head_pays as Array).is_empty()):
			idx["final_purses"] = final_purses_out
			if not head_upd.is_empty():
				idx["head_purse_updates"] = head_upd
			else:
				idx.erase("head_purse_updates")
		else:
			idx.erase("final_purses")
			idx.erase("head_purse_updates")
		idx.erase("soa_purses")
		idx.erase("soa_old_purses")
		idx.erase("soa_alive_mask")
		idx.erase("miss_pay_s5")
	WorldEconomy.snapshot_pool_starts(db, money, markets)
	return out


# Fused single-pass execution of steps 2 (stipends), 3 (commons missions), and 4 (baskets & stones) over db.living_raw().
# Produces identical purses, desertions, pool flows, market fills, and MoneyLedger conservation as the 3-pass path.
static func _stipends_commons_baskets(gd: GameData, db: WorldDB, money: MoneyLedger, idx: Dictionary, markets: Array) -> Dictionary:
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

	# Precompute per-sect stipend solvency from idx.sect_realm_counts (only ~61 sects).
	# When a direct caller invokes fused_only without pre-populated counts, derive them from db.living_raw()
	# so fused and unfused paths remain bit-identical.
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
				var sid_c: String = str(p.get("sect_id", ""))
				if sid_c != "":
					var sc_v: Variant = sect_rc.get(sid_c)
					if sc_v == null:
						sc_v = []
						(sc_v as Array).resize(r_cnt)
						(sc_v as Array).fill(0)
						sect_rc[sid_c] = sc_v
					(sc_v as Array)[rl_c] = int((sc_v as Array)[rl_c]) + 1
			if need_heads_np:
				var rid_c: String = str(pr_map.get(str(p.get("location_id", "")), ""))
				if rid_c != "":
					var hc_v: Variant = heads_np.get(rid_c)
					if hc_v == null:
						hc_v = []
						(hc_v as Array).resize(r_cnt)
						(hc_v as Array).fill(0)
						heads_np[rid_c] = hc_v
					(hc_v as Array)[rl_c] = int((hc_v as Array)[rl_c]) + 1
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

	# Precompute per-market commons mission pay-per-realm from idx.heads_by_region (minus player if any).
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
	var m_comm_pay: Array = []   # [PackedFloat64Array[r_cnt]]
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
		var base_f: int = mi * r_cnt
		for rid in m.regions:
			reg_to_mi[rid] = mi
			var hr: Variant = heads_np.get(rid)
			if hr is Array:
				var hra: Array = hr as Array
				for rl in mini(r_cnt, hra.size()):
					var cnt_rl: int = int(hra[rl])
					_scb_fill_n[base_f + rl] += cnt_rl
					want += float(cnt_rl) * _scb_pay_rl[rl]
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

	# Precompute per-region [market_idx, basket_costs_r, comm_pay_r] (~40 regions) with inlined basket_cost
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
			var arr := PackedFloat64Array()
			arr.resize(r_cnt)
			if pi.is_empty():
				for rl in r_cnt:
					var c_rl: float = 0.0
					var b_rl: float = _scb_basket_f[rl]
					for bi in bmix_keys.size():
						c_rl += b_rl * _scb_bmix_vals[bi]
					arr[rl] = c_rl
			else:
				for rl in r_cnt:
					var c_rl: float = 0.0
					var b_rl: float = _scb_basket_f[rl]
					for bi in bmix_keys.size():
						c_rl += b_rl * _scb_bmix_vals[bi] * float(pi.get(bmix_keys[bi], 1.0))
					arr[rl] = c_rl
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
	var by_sect: Dictionary = {}
	var has_insolvent: bool = not insolvent_left.is_empty()
	var paused_regions: Dictionary = _MarketAuctions.s_spend_paused_regions(db)

	if idx.has("soa_recs"):
		# Ultra-fast PackedArray SoA pass using pre-packed 1-based s5 and r5 indices (zero inner multiplies/dict lookups/CoW).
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
				soa_s5[i] = (si_t * r_cnt + soa_rl[i] + 1) if si_t >= 0 else 0
			idx["soa_s5"] = soa_s5
		var soa_r5: PackedInt32Array
		if idx.has("soa_r5"):
			soa_r5 = idx.soa_r5
		else:
			soa_r5 = PackedInt32Array()
			soa_r5.resize(n_npc)
			for i in n_npc:
				var ri_t: int = soa_reg[i]
				soa_r5[i] = (ri_t * r_cnt + soa_rl[i]) if ri_t >= 0 else -1
			idx["soa_r5"] = soa_r5
		var n_sects: int = sect_ids.size()
		var need_sp1: int = n_sects * r_cnt + 1
		if _scb_sect_pay_1.size() < need_sp1:
			_scb_sect_pay_1.resize(need_sp1)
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
		var one_p_prov_max: float = 1.0 + prov_max
		var any_zero_cost: bool = false
		var all_regs_in_market: bool = true
		var inv_sspend: float = (1.0 / s_spend) if s_spend > 0.0 else 1e300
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
				var r_rec: Dictionary = db.get_record("regions", rid)
				var pi_r: Dictionary = r_rec.get("price_index", {})
				var pi_empty: bool = pi_r.is_empty()
				var cp_a: PackedFloat64Array = m_comm_pay[mi_r]
				var mf_b: int = mi_r * r_cnt
				for rl in r_cnt:
					var idx5: int = r5_b + rl
					var c_v: float = 0.0
					var b_rl_r: float = _scb_basket_f[rl]
					if pi_empty:
						for bi in bmix_keys.size():
							c_v += b_rl_r * _scb_bmix_vals[bi]
					else:
						for bi in bmix_keys.size():
							c_v += b_rl_r * _scb_bmix_vals[bi] * float(pi_r.get(bmix_keys[bi], 1.0))
					if c_v <= 0.0:
						any_zero_cost = true
					var cm_v: float = cp_a[rl]
					var rs_v: float = _scb_res_f[rl]
					var fb_v: float = rs_v + c_v
					var cap_v: float = _scb_cap_lt[rl]
					var ispt_v: float = _scb_inv_spt[rl]
					var eff_ss: float = 0.0 if (reg_auc_paused and rl >= 2) else s_spend
					_r5_mi[idx5] = mi_r
					_r5_fidx[idx5] = mf_b + rl
					_r5_cost[idx5] = c_v
					_r5_inv_cost[idx5] = (1.0 / c_v) if c_v > 0.0 else 0.0
					_r5_comm[idx5] = cm_v
					_r5_res[idx5] = rs_v
					_r5_res_mc[idx5] = rs_v - cm_v
					_r5_full_bar[idx5] = fb_v
					_r5_full_bar_mc[idx5] = fb_v - cm_v
					_r5_cost_mc[idx5] = c_v - cm_v
					_r5_cost_cap_mc[idx5] = c_v + cap_v - cm_v
					_r5_cap[idx5] = cap_v
					_r5_inv_spt[idx5] = ispt_v
					_r5_mult_slope[idx5] = one_p_prov_max * ispt_v
					_r5_sspend[idx5] = eff_ss
					_r5_cap_bar_mc[idx5] = (fb_v - cm_v + cap_v * inv_sspend) if eff_ss > 0.0 else 1e300
					_r5_cap_mult[idx5] = one_p_prov_max * (1.0 + cap_v * ispt_v)
		idx.erase("soa_purses")
		idx.erase("soa_old_purses")
		idx.erase("soa_alive_mask")
		if _soa_purses_buf.size() != n_npc:
			_soa_purses_buf.resize(n_npc)
		if _soa_old_purses_buf.size() != n_npc:
			_soa_old_purses_buf.resize(n_npc)
		var use_econ_soa: bool = bool(idx.get("use_econ_soa", false))
		if use_econ_soa:
			db.clear_econ_mult()
			if _soa_mult_buf.size() != n_npc:
				_soa_mult_buf.resize(n_npc)
		# Move write-targets into locals (refcount == 1 -> zero CoW AND zero static-var lookups in 5,000-NPC loop).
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
		# Read-only local aliases (zero CoW since never mutated below).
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
		if _WorldSimBackend.is_native_available() and n_npc > 0:
			var alive_mask := PackedByteArray()
			if check_dead:
				alive_mask = _soa_alive_buf
				_soa_alive_buf = PackedByteArray()
				if alive_mask.size() != n_npc:
					alive_mask.resize(n_npc)
				if has_lt_key:
					for i in n_npc:
						var p_al: Dictionary = soa_recs[i]
						if bool(p_al.alive):
							alive_mask[i] = 1
							soa_old_purses[i] = float(p_al["linh_thach"])
						else:
							alive_mask[i] = 0
							soa_old_purses[i] = -1e30
				else:
					for i in n_npc:
						var p_al: Dictionary = soa_recs[i]
						if bool(p_al.alive):
							alive_mask[i] = 1
							soa_old_purses[i] = float(p_al.get("linh_thach", 0.0))
						else:
							alive_mask[i] = 0
							soa_old_purses[i] = -1e30
			else:
				if has_lt_key:
					for i in n_npc:
						soa_old_purses[i] = float((soa_recs[i] as Dictionary)["linh_thach"])
				else:
					for i in n_npc:
						soa_old_purses[i] = float((soa_recs[i] as Dictionary).get("linh_thach", 0.0))
			var insolv_left_arr := PackedFloat64Array()
			if has_insolvent:
				if _scb_insolv_left_buf.size() != n_sects:
					_scb_insolv_left_buf.resize(n_sects)
				_scb_insolv_left_buf.fill(0.0)
				for si in n_sects:
					var sid_in: String = sect_ids[si]
					if insolvent_left.has(sid_in):
						_scb_insolv_left_buf[si] = float(insolvent_left[sid_in])
				insolv_left_arr = _scb_insolv_left_buf
			var use_econ_cache_native: bool = use_econ_soa and m_comm_abundant and safe_fast_math
			var cpp_res: Dictionary = _WorldSimBackend.step_money_npcs({
				"n_sects": n_sects,
				"n_regs": n_regs,
				"n_markets": n_markets,
				"n_realms": r_cnt,
				"purses": soa_old_purses,
				"alive_mask": alive_mask,
				"soa_rl": soa_rl,
				"soa_sect": soa_sect,
				"soa_s5": soa_s5,
				"soa_r5": soa_r5,
				"sect_pay_1": sect_pay_1,
				"stip_cash": stip_cash_ro,
				"insolvent_left": insolv_left_arr,
				"r5_mi": r5_mi,
				"r5_fidx": r5_fidx,
				"r5_cost": r5_cost,
				"r5_comm": r5_comm,
				"r5_res": r5_res,
				"r5_cap": r5_cap,
				"r5_inv_spt": r5_inv_spt,
				"r5_sspend": r5_sspend,
				"m_comm_left": m_comm_left,
				"m_comm_paid": m_comm_paid,
				"m_fill_n": m_fill_n,
				"prov_max": prov_max,
				"s_spend": s_spend,
				"m_comm_abundant": m_comm_abundant,
				"safe_fast_math": safe_fast_math,
				"compute_prov_sb": not use_econ_cache_native,
			})
			if not cpp_res.is_empty():
				used_native_money = true
				tracked_old_purses = has_lt_key
				soa_purses = cpp_res.purses
				soa_mult = cpp_res.soa_mult
				m_turnover = cpp_res.m_turnover
				m_burned = cpp_res.m_burned
				m_fill_sum = cpp_res.m_fill_sum
				m_fill_n = cpp_res.m_fill_n
				m_comm_left = cpp_res.m_comm_left
				m_comm_paid = cpp_res.m_comm_paid
				if use_econ_cache_native:
					db.set_econ_cache(soa_recs, soa_mult, prov_max, idx.get("soa_slot", PackedInt32Array()))
				else:
					if use_econ_soa:
						db.clear_econ_dirty()
					var cpp_prov: PackedFloat64Array = cpp_res.soa_prov
					var cpp_sb: PackedFloat64Array = cpp_res.soa_stone_boost
					for i in n_npc:
						if soa_mult[i] >= 0.0:
							var p_w: Dictionary = soa_recs[i]
							p_w["prov"] = cpp_prov[i]
							p_w["stone_boost"] = cpp_sb[i]
				if has_insolvent:
					var out_il: PackedFloat64Array = cpp_res.insolvent_left
					var out_ip: PackedFloat64Array = cpp_res.insolvent_paid
					for si in n_sects:
						var sid_o: String = sect_ids[si]
						if insolvent_left.has(sid_o):
							insolvent_left[sid_o] = out_il[si]
							insolvent_paid[sid_o] = out_ip[si]
					var in_idxs: PackedInt32Array = cpp_res.insolvent_npc_indices
					for ni in in_idxs:
						var sid_n: String = sect_ids[soa_sect[ni]]
						(insolvent_mems[sid_n] as Array).append(soa_recs[ni])
				if check_dead:
					idx["soa_alive_mask"] = alive_mask
					_soa_alive_buf = alive_mask
				else:
					idx.erase("soa_alive_mask")
			elif check_dead:
				_soa_alive_buf = alive_mask
		if used_native_money:
			pass
		elif m_comm_abundant and safe_fast_math:
			if use_econ_soa and not check_dead and not has_insolvent and has_lt_key and all_regs_in_market:
				tracked_old_purses = true
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					var old_p: float = float(p["linh_thach"])
					soa_old_purses[i] = old_p
					var purse: float = old_p + sect_pay_1[soa_s5[i]]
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
			elif use_econ_soa and has_lt_key and all_regs_in_market:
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
					var purse: float = old_p
					if sp_v >= 0.0:
						purse += sp_v
					else:
						var si_in: int = soa_sect[i]
						var sid_i: String = sect_ids[si_in]
						(insolvent_mems[sid_i] as Array).append(p)
						var left_s: float = float(insolvent_left[sid_i])
						var sa_i: float = minf(stip_cash_ro[soa_rl[i]], left_s)
						if sa_i > 0.0:
							purse += sa_i
							insolvent_left[sid_i] = left_s - sa_i
							insolvent_paid[sid_i] = float(insolvent_paid[sid_i]) + sa_i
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
			elif not check_dead and has_lt_key and all_regs_in_market:
				tracked_old_purses = true
				for i in n_npc:
					var p: Dictionary = soa_recs[i]
					var sp_v: float = sect_pay_1[soa_s5[i]]
					var old_p: float = float(p["linh_thach"])
					soa_old_purses[i] = old_p
					var purse: float = old_p
					if sp_v >= 0.0:
						purse += sp_v
					else:
						var si_in: int = soa_sect[i]
						var sid_i: String = sect_ids[si_in]
						(insolvent_mems[sid_i] as Array).append(p)
						var left_s: float = float(insolvent_left[sid_i])
						var sa_i: float = minf(stip_cash_ro[soa_rl[i]], left_s)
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
						var sa_i: float = minf(stip_cash_ro[soa_rl[i]], left_s)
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
				db.clear_econ_dirty()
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
					var sa_i: float = minf(stip_cash_ro[rl], left_s)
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
						var excess: float = maxf(0.0, purse - res_f_ro[rl])
						var spend: float = minf(cost, excess)
						var paid: float = minf(spend, purse)
						var fill: float = 1.0 if cost <= 0.0 else minf(1.0, paid / cost)
						var stones_budget: float = r5_sspend[r5] * maxf(0.0, excess - spend)
						var st_spent: float = minf(stones_budget, cap_lt_ro[rl])
						var rem: float = maxf(0.0, purse - paid)
						var burned: float = minf(st_spent, rem)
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
		idx["soa_purses"] = _soa_purses_buf
		idx["soa_has_lt_key"] = tracked_old_purses
		if tracked_old_purses:
			idx["soa_old_purses"] = _soa_old_purses_buf
	else:
		_scb_comm_paid.fill(0.0)
		_scb_fill_n.fill(0)
		# Fallback single pass over living NPCs when called without SoA arrays.
		for p in db.living_raw():
			if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
				continue
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, max_rl)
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
					var sa: float = _scb_stip_cash[rl]
					if sa > 0.0:
						purse += sa
						dirty_purse = true
				elif has_insolvent and insolvent_left.has(sid):
					(insolvent_mems[sid] as Array).append(p)
					var left_s: float = float(insolvent_left[sid])
					var sa: float = minf(_scb_stip_cash[rl], left_s)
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
				var stones_budget: float = eff_ss_fb * maxf(0.0, excess - spend)
				var st_spent: float = minf(stones_budget, _scb_cap_lt[rl])
				var rem: float = maxf(0.0, purse - paid)
				var burned: float = minf(st_spent, rem)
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
		var cp: float = _scb_comm_paid[mi]
		if cp > 0.0 and not slot.is_empty():
			slot[0][slot[1]] = _scb_comm_left[mi]
			money.book_moved("commons_mission", cp)
			comm_total += cp
		var turn_m: float = _scb_turnover[mi]
		var burn_m: float = _scb_burned[mi]
		money.book_npc_baskets_and_stones("pool:%s" % str(m.sect_id), turn_m, burn_m)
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
		db.put("people", p)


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
		var leader_id: String = str(s.get("leader_id", ""))
		var head: Dictionary = db.peek_record("people", leader_id)
		if head.is_empty() or not bool(head.get("alive", false)) or bool(head.get("is_player", false)):
			continue
		var mult: float = float(SectPolitics.pulls_of(gd, db, s).get("draw_mult", 1.0))
		var due: float = mult * float(stip[clampi(int(head.get("realm_index", 0)), 0, stip_max)])
		var tr: float = float(s.get("treasury", 0.0))
		var paid: float = minf(maxf(0.0, due), tr)
		if paid > 0.0:
			s["treasury"] = tr - paid
			head = db.get_record("people", leader_id)
			db.sync_purse(leader_id)
			if defer:
				def_arr.append([head, paid])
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
	if gd == null or db == null or money == null:
		return 0.0
	if gd.registry != null and not gd.registry.has_file("sects_members"):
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
		if str(s.get("doctrine", "")) == "compact_keeper":
			keepers.append(s)
		else:
			payers.append(s)
	if keepers.is_empty() or payers.is_empty():
		return 0.0
	keepers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	payers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	var res_mult: float = maxf(0.0, float(ck_cfg.get("compact_dues_reserve_mult", 1.0)))
	var stip: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends").get("by_sect", {})
	var total: float = 0.0
	for o in payers:
		if str(o.get("state", "steady")) == "collapsing":
			continue
		var gross: float = float(o.get("gross_income", 0.0))
		if gross <= 0.0:
			continue
		var oid: String = str(o.id)
		var o_rel: Dictionary = o.get("relation", {})
		var eligible: Array = []
		for k in keepers:
			var kid: String = str(k.id)
			var rel_ok: String = str(o_rel.get(kid, "peace"))
			var rel_ko: String = str(k.get("relation", {}).get(oid, "peace"))
			if rel_ok == "war" or rel_ok == "feud" or rel_ko == "war" or rel_ko == "feud":
				continue
			eligible.append(k)
		if eligible.is_empty():
			continue
		var stip_reserve: float = res_mult * float(stip.get(oid, 0.0))
		var avail: float = maxf(0.0, float(o.get("treasury", 0.0)) - stip_reserve)
		var due_total: float = minf(rate * gross, avail)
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
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_rl: int = r_cnt - 1
	var res_arr: Array = m_cfg.reserve_by_realm
	var res_max: int = res_arr.size() - 1
	var s_spend: float = float(m_cfg.s_spend)
	var prov_max: float = float(cfg.provision.prov_max)
	var rate_arr: Array = m_cfg.npc_rate_ref
	var rate_max: int = rate_arr.size() - 1
	var spt_arr: Array = m_cfg.spt
	var spt_max: int = spt_arr.size() - 1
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
		res_f[rl] = float(res_arr[mini(rl, res_max)])
		rate_f[rl] = float(rate_arr[mini(rl, rate_max)])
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
		arr.resize(r_cnt)
		for rl in r_cnt:
			arr[rl] = EconomyRules.basket_cost(cfg, rl, pi)
		cost_by_reg[rid] = arr
	var fallback_costs := PackedFloat64Array()
	fallback_costs.resize(r_cnt)
	for rl in r_cnt:
		fallback_costs[rl] = EconomyRules.basket_cost(cfg, rl, {})
	# Direct place_id -> PackedFloat64Array[r_cnt] costs so _baskets does 1 dict lookup per NPC instead of 2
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
		var sum_fill: Array = []
		sum_fill.resize(r_cnt)
		sum_fill.fill(0.0)
		var n: Array = []
		n.resize(r_cnt)
		n.fill(0)
		var turnover: float = 0.0
		var stones_burned: float = 0.0
		var recs: Array = takers_by.get(str(m.id), [])
		for p in recs:
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, max_rl)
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
		for rl in r_cnt:
			fills.append(1.0 if int(n[rl]) == 0 else float(sum_fill[rl]) / float(n[rl]))
		m["fill"] = fills
		m["turnover"] = float(m.get("turnover_player", 0.0)) + turnover
		m["turnover_player"] = 0.0
		total += turnover
	return total


# 4b. Unified craft workshop fuel sink (Scenario Warning W3, regional-economy-trade.md Formula H,
# AC-RE-29, AC-RE-60, alchemy.md Rule 13/F2, artifact-refining.md Rule 11/AC-AR-15, talismans.md Rule 9/AC-TL-16):
# executes strictly after _baskets / _stipends_commons_baskets and strictly before _market_income,
# iterating markets in deterministic sorted market_id order and burning per-pool craft workshop fuel in
# the locked sequence alchemy -> artifact -> talisman via MoneyLedger.burn("pool:" + m.sect_id, clamped, "burn_craft"),
# clamping each draw to remaining pool balance (never negative, Formula H |gap| == 0).
# Returns {"alchemy": float, "artifact": float, "talisman": float, "total": float}.
static func _workshop_fuel(gd: GameData, db: WorldDB, money: MoneyLedger, markets: Array = []) -> Dictionary:
	var zero_out := {"alchemy": 0.0, "artifact": 0.0, "talisman": 0.0, "total": 0.0}
	if gd == null or db == null or money == null:
		return zero_out
	var ordered_markets: Array
	if markets.is_empty():
		ordered_markets = WorldEconomy._sorted_markets(db)
	else:
		var is_sorted: bool = true
		var prev_id: String = ""
		for mi_c in markets.size():
			var cur_id: String = str((markets[mi_c] as Dictionary).get("id", ""))
			if mi_c > 0 and cur_id < prev_id:
				is_sorted = false
				break
			prev_id = cur_id
		if is_sorted:
			ordered_markets = markets
		else:
			ordered_markets = markets.duplicate()
			ordered_markets.sort_custom(func(a, b): return str((a as Dictionary).get("id", "")) < str((b as Dictionary).get("id", "")))
	if ordered_markets.is_empty():
		return zero_out

	var cfg: Dictionary = _cfg(gd)
	var m_cfg: Dictionary = cfg.get("money", {})
	var wf_cfg: Dictionary = m_cfg.get("workshop_fuel", {})
	var crafted_cfg: Dictionary = cfg.get("crafted", {})
	var ps_base: float = float(crafted_cfg.get("ps", 0.8))

	var has_reg: bool = gd.registry != null
	var alch_mult: float = maxf(0.0, float(wf_cfg.get("alchemy_mult", 1.0)))
	var art_mult: float = maxf(0.0, float(wf_cfg.get("artifact_mult", 1.0)))
	var tal_mult: float = maxf(0.0, float(wf_cfg.get("talisman_mult", 1.0)))

	var alch_base_rate: float = 0.0
	if not has_reg or gd.registry.has_file("items_recipes"):
		var rec_file: Dictionary = gd.file("items_recipes")
		var alch_block: Variant = rec_file.get("alchemy", null)
		if alch_block is Dictionary:
			alch_base_rate = float((alch_block as Dictionary).get("fuel_frac", wf_cfg.get("alchemy_fuel_frac_default", 0.0)))
	var art_base_rate: float = 0.0
	if not has_reg or gd.registry.has_file("crafting_refining"):
		art_base_rate = float(gd.file("crafting_refining").get("base_fuel_rate", wf_cfg.get("artifact_fuel_rate_default", 0.0)))
	var tal_base_rate: float = 0.0
	if not has_reg or gd.registry.has_file(Talismans.CONFIG_FILE):
		tal_base_rate = float(gd.file(Talismans.CONFIG_FILE).get("ink_frac", wf_cfg.get("talisman_ink_frac_default", 0.0)))

	var alch_rate: float = maxf(0.0, alch_base_rate) * alch_mult
	var art_rate: float = maxf(0.0, art_base_rate) * art_mult
	var tal_rate: float = maxf(0.0, tal_base_rate) * tal_mult
	if alch_rate <= 0.0 and art_rate <= 0.0 and tal_rate <= 0.0:
		return zero_out

	var alch_ps_floor: float = maxf(1e-6, float(wf_cfg.get("alchemy_ps_floor", 0.1)))
	var art_ps_floor: float = maxf(1e-6, float(wf_cfg.get("artifact_ps_floor", 0.1)))
	var tal_ps_floor: float = maxf(1e-6, float(wf_cfg.get("talisman_ps_floor", crafted_cfg.get("ink_ps_floor", 0.05))))

	var gd_id: int = gd.get_instance_id()
	var hm_v: Variant = _wf_hall_meta_cache.get(gd_id)
	var hk_pill: String = ""
	var hk_art: String = ""
	var hk_tal: String = ""
	var ps_k: float = 0.1
	if hm_v is Array:
		var hm: Array = hm_v as Array
		hk_pill = str(hm[0])
		hk_art = str(hm[1])
		hk_tal = str(hm[2])
		ps_k = float(hm[3])
	else:
		var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
		var pb_kinds: Dictionary = pb_cfg.get("kinds", {})
		ps_k = float(pb_cfg.get("market_ps_k", 0.1))
		for k in pb_kinds:
			var mk_k: String = str(pb_kinds[k].get("market_kind", ""))
			if mk_k == "pill":
				hk_pill = str(k)
			elif mk_k == "artifact":
				hk_art = str(k)
			elif mk_k == "talisman":
				hk_tal = str(k)
		_wf_hall_meta_cache[gd_id] = [hk_pill, hk_art, hk_tal, ps_k]

	var tot_alchemy: float = 0.0
	var tot_artifact: float = 0.0
	var tot_talisman: float = 0.0
	var tot_burned: float = 0.0
	var std_cids: Array = []
	if not has_reg or (gd.registry.has_file("items_recipes") and gd.registry.has_file("crafting_refining") and gd.registry.has_file(Talismans.CONFIG_FILE)):
		std_cids = CraftEconomy._recipe_meta(gd).cids_sorted
	var n_std_cids: int = std_cids.size()

	for m_v in ordered_markets:
		var m: Dictionary = m_v as Dictionary
		var crafted_v: Variant = m.get("crafted", null)
		if not (crafted_v is Dictionary) or (crafted_v as Dictionary).is_empty():
			continue
		var crafted: Dictionary = crafted_v as Dictionary

		# Fast pre-check: short-circuit zero-volume markets with zero region/MoneyLedger touches,
		# and detect whether any active entry needs region hall ps lookup.
		var has_any_out: bool = false
		var need_halls: bool = false
		for cid_k in crafted:
			var cd_chk: Variant = crafted[cid_k]
			if cd_chk is Dictionary:
				var cdd: Dictionary = cd_chk as Dictionary
				if float(cdd.get("out", 0.0)) > 0.0:
					has_any_out = true
					if not cdd.has("ps_at"):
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
						var rh: Dictionary = rh_v as Dictionary
						if hk_pill != "":
							lv_pill += int(rh.get(hk_pill, 0))
						if hk_art != "":
							lv_art += int(rh.get(hk_art, 0))
						if hk_tal != "":
							lv_tal += int(rh.get(hk_tal, 0))
			if hk_pill != "":
				ps_pill = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_pill))
			if hk_art != "":
				ps_art = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_art))
			if hk_tal != "":
				ps_tal = 1.0 - (1.0 - ps_base) / (1.0 + ps_k * float(lv_tal))

		var cids: Array
		if n_std_cids > 0 and crafted.size() == n_std_cids:
			var all_std: bool = true
			for cid_s in std_cids:
				if not crafted.has(cid_s):
					all_std = false
					break
			if all_std:
				cids = std_cids
			else:
				cids = crafted.keys()
				cids.sort()
		else:
			cids = crafted.keys()
			cids.sort()
		var alch_demand: float = 0.0
		var art_demand: float = 0.0
		var tal_demand: float = 0.0
		for cid_v in cids:
			var cid_s: String = str(cid_v)
			var cd_v: Variant = crafted[cid_v]
			if not (cd_v is Dictionary):
				continue
			var cd: Dictionary = cd_v as Dictionary
			var out_v: float = maxf(0.0, float(cd.get("out", 0.0)))
			if out_v <= 0.0:
				continue
			var kind: String = str(cd.get("kind", CraftEconomy.kind_of_class(cid_s)))
			if kind == "pill":
				if alch_rate > 0.0:
					var ps_eff: float = maxf(alch_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_pill)
					alch_demand += alch_rate * (out_v / ps_eff)
			elif kind == "artifact":
				if art_rate > 0.0:
					var ps_eff: float = maxf(art_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_art)
					art_demand += art_rate * (out_v / ps_eff)
			elif kind == "talisman":
				if tal_rate > 0.0:
					var ps_eff: float = maxf(tal_ps_floor, float(cd["ps_at"]) if cd.has("ps_at") else ps_tal)
					tal_demand += tal_rate * (out_v / ps_eff)

		if alch_demand <= 0.0 and art_demand <= 0.0 and tal_demand <= 0.0:
			continue

		var pool_id: String = "pool:%s" % str(m.sect_id)
		var pool_slot: Array = money.slot_of(pool_id)
		if pool_slot.is_empty():
			continue
		var p_rec: Dictionary = pool_slot[0]
		var p_key: Variant = pool_slot[1]
		var raw_bal: float = float(p_rec.get(p_key, 0.0))
		var pool_bal: float = maxf(0.0, raw_bal)
		if pool_bal <= 0.0:
			continue

		# Locked deterministic W3 burn order: alchemy -> artifact -> talisman (AC-RE-29 pool-clamped).
		var burned_m: float = 0.0
		if alch_demand > 0.0:
			var clamped_a: float = minf(alch_demand, pool_bal)
			if clamped_a > 0.0:
				raw_bal -= clamped_a
				pool_bal = maxf(0.0, raw_bal)
				tot_alchemy += clamped_a
				tot_burned += clamped_a
				burned_m += clamped_a
		if art_demand > 0.0 and pool_bal > 0.0:
			var clamped_r: float = minf(art_demand, pool_bal)
			if clamped_r > 0.0:
				raw_bal -= clamped_r
				pool_bal = maxf(0.0, raw_bal)
				tot_artifact += clamped_r
				tot_burned += clamped_r
				burned_m += clamped_r
		if tal_demand > 0.0 and pool_bal > 0.0:
			var clamped_t: float = minf(tal_demand, pool_bal)
			if clamped_t > 0.0:
				raw_bal -= clamped_t
				tot_talisman += clamped_t
				tot_burned += clamped_t
				burned_m += clamped_t
		if burned_m > 0.0:
			p_rec[p_key] = raw_bal

	if tot_burned > 0.0:
		money.book_burned("burn_craft", tot_burned)

	return {
		"alchemy": tot_alchemy,
		"artifact": tot_artifact,
		"talisman": tot_talisman,
		"total": tot_alchemy + tot_artifact + tot_talisman,
	}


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
	var all_sects: Array = db.all("sects")
	if _vos_sect_ids.size() < all_sects.size():
		_vos_sect_ids.resize(all_sects.size())
	var sid_to_sidx := {}
	var n_s: int = 0
	for s: Dictionary in all_sects:
		if str(s.get("status", "")) == "active":
			var sid_a: String = str(s.id)
			sid_to_sidx[sid_a] = n_s
			_vos_sect_ids[n_s] = sid_a
			n_s += 1
	var n_m: int = markets.size()
	var reg_to_mi: Dictionary = {}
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
	var need_flat: int = n_m * n_s
	if _vos_flat_ms.size() < need_flat:
		_vos_flat_ms.resize(need_flat)
	_vos_flat_ms.fill(0.0)
	var sp_soa: Dictionary = _site_places_soa(gd, db)
	var sp_reg_ids: PackedStringArray = sp_soa.reg_ids
	var n_sregs: int = sp_reg_ids.size()
	if _vos_ridx_to_mi.size() < n_sregs:
		_vos_ridx_to_mi.resize(n_sregs)
	for ri in n_sregs:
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
		var sidx: int = int(sid_to_sidx.get(hid_v, -1)) if hid_v != null else -1
		if sidx < 0:
			sidx = _vos_mi_sidx[mi]
		if sidx >= 0:
			_vos_flat_ms[mi * n_s + sidx] += v
		_vos_tot_m[mi] += v
	var out: Dictionary = {}
	for mi in n_m:
		var m: Dictionary = markets[mi]
		var mid: String = str(m.id)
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
	idx.erase("miss_pay_s5")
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
			"reserve": reserve_v,
			"tr_before": tr_bal,
		}
		investors.append([s, sid, "sect:%s" % sid, pl, t])
	if investors.is_empty():
		return 0.0
	if members.is_empty() and idx.has("soa_recs") and idx.has("sect_realm_counts"):
		# Ultra-fast flat SoA treasury mission payout (zero member array allocations, zero _pay_missions loops, zero CoW).
		var sect_ids: PackedStringArray = idx.soa_sect_ids
		var sid_to_idx: Dictionary = idx.soa_sid_to_idx
		var sect_rc: Dictionary = idx.sect_realm_counts
		var n_sects: int = sect_ids.size()
		var r_cnt_tr: int = maxi(1, gd.realms().size())
		var m_base: float = float(cfg.money.mission_base)
		var m_scale: Array = cfg.money.mission_scale
		var m_scale_max: int = m_scale.size() - 1
		if _tr_pay_rl.size() < r_cnt_tr:
			_tr_pay_rl.resize(r_cnt_tr)
		for rl in r_cnt_tr:
			_tr_pay_rl[rl] = m_base * float(m_scale[mini(rl, m_scale_max)])
		var need_mp1: int = n_sects * r_cnt_tr + 1
		if _tr_miss_active.size() < n_sects:
			_tr_miss_active.resize(n_sects)
			_tr_miss_left.resize(n_sects)
			_tr_miss_paid.resize(n_sects)
			_tr_mem_counts.resize(n_sects)
		if _tr_miss_pay_1.size() < need_mp1:
			_tr_miss_pay_1.resize(need_mp1)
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
				var cnt: Array = cnt_v as Array
				for rl in mini(r_cnt_tr, cnt.size()):
					var c_r: int = int(cnt[rl])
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
				var cnt_a: Array = cnt_v as Array
				for rl in mini(r_cnt_tr, cnt_a.size()):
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
			var use_purses: bool = idx.has("soa_purses")
			if use_purses and miss_abundant:
				# Merged directly into the single final purse flush loop in WorldMoney.season()!
				idx["miss_pay_s5"] = _tr_miss_pay_1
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
						_tr_miss_left[si2] = float(s_r.get("treasury", 0.0))
						_tr_miss_paid[si2] = 0.0
				var s_purses_fb: PackedFloat64Array = idx.soa_purses if use_purses else PackedFloat64Array()
				for i in soa_recs.size():
					var si: int = soa_sect[i]
					if si >= 0 and _tr_miss_active[si] == 1:
						var p: Dictionary = soa_recs[i]
						if check_dead and not bool(p.alive):
							continue
						if has_des and str(p.get("sect_id", "")) == "":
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
			var si_v: Variant = sid_to_idx.get(sid)
			var paid: float = 0.0
			var mem_n: int = 0
			var tr_after: float = float(s.get("treasury", 0.0))
			if si_v != null:
				var si: int = int(si_v)
				paid = _tr_miss_paid[si]
				mem_n = _tr_mem_counts[si]
				tr_after = _tr_miss_left[si]
				tot_miss_moved += paid
			var burn_want: float = maxf(0.0, float(t.track_cash))
			var burned: float = minf(burn_want, tr_after)
			s["treasury"] = tr_after - burned
			var gp_alloc: float = 0.0
			var gp_cash: float = 0.0
			if has_gp_cfg and burned > 0.0:
				var gp_res: Dictionary = GreatProjects.plan_sect_allocation(
					gd, db, s, float(t.track), burned, goods_frac_f,
					float(t.reserve), float(t.tr_before), year, season_i, provs_by_payer, gp_ctx)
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
				works = SectWorks.build_best(gd, db, s, track_rem, year, season_i, mem_n, (provs_by_payer as Dictionary).get(sid, []), (free_levels_map as Dictionary).get(sid))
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
	var free_levels_map_fb: Variant = null
	var has_gp_cfg_fb: bool = gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE)
	var gp_ctx_fb: Variant = GreatProjects.build_allocation_ctx(db) if has_gp_cfg_fb else null
	var tot_works_burned_fb: float = 0.0
	var tot_gp_burned_fb: float = 0.0
	for inv in investors:
		var s: Dictionary = inv[0]
		var sid: String = inv[1]
		var treasury: String = inv[2]
		var pl: Dictionary = inv[3]
		var t: Dictionary = inv[4]
		var mems: Array = members.get(sid, [])
		var paid: float = _pay_missions(gd, money, treasury, mems, float(t.missions), "treasury_mission")
		var tr_after_fb: float = float(s.get("treasury", 0.0))
		var burn_want_fb: float = maxf(0.0, float(t.track_cash))
		var burned: float = minf(burn_want_fb, tr_after_fb)
		s["treasury"] = tr_after_fb - burned
		var gp_alloc_fb: float = 0.0
		var gp_cash_fb: float = 0.0
		if has_gp_cfg_fb and burned > 0.0:
			var gp_res_fb: Dictionary = GreatProjects.plan_sect_allocation(
				gd, db, s, float(t.track), burned, goods_frac_f,
				float(t.reserve), float(t.tr_before), year, season_i, provs_by_payer, gp_ctx_fb)
			gp_alloc_fb = float(gp_res_fb.npc_alloc)
			gp_cash_fb = float(gp_res_fb.gp_cash)
		tot_gp_burned_fb += gp_cash_fb
		tot_works_burned_fb += (burned - gp_cash_fb)
		s["kind_due"] = float(s.get("kind_due", 0.0)) + float(t.track_kind)
		var track_rem_fb: float = maxf(0.0, float(t.track) - gp_alloc_fb)
		var works: float = 0.0
		var ft: String = str(pl.get("first_track", ""))   # the leader's first track settles F19's ties (F15)
		if SectEconomy.invest_track(gd, s, ft) == "holdings":   # Holdings money first builds works on the sect's land
			if provs_by_payer == null:
				provs_by_payer = ProvinceBuildings.provinces_by_payer(db)
			if free_levels_map_fb == null:
				free_levels_map_fb = SectEconomy.free_levels_by_sect(gd, db)
			works = SectWorks.build_best(gd, db, s, track_rem_fb, year, season_i, mems.size(), (provs_by_payer as Dictionary).get(sid, []), (free_levels_map_fb as Dictionary).get(sid))
		var rem_inv_fb: float = maxf(0.0, track_rem_fb - works)
		SectEconomy.invest(gd, s, rem_inv_fb, ft)   # F19's track takes the rest (F1 raises its level)
		if rem_inv_fb > 0.0 and free_levels_map_fb != null:
			var lid_fb: String = str(s.get("lord_id", ""))
			if lid_fb != "":
				(free_levels_map_fb as Dictionary).erase(lid_fb)
		total += paid + burned
	if tot_works_burned_fb > 0.0:
		money.book_burned("works", tot_works_burned_fb)
	if tot_gp_burned_fb > 0.0:
		money.book_burned("burn_great_project", tot_gp_burned_fb)
	return total


## Settles a dead NPC's purse (Formula H's heirless burn): to the heir (Inheritance.heir_of) if any; else to the sect's
## treasury if a member; else lost_frac burns and the rest goes to the lost-stash pool of the market where they died.
static func settle_death(gd: GameData, db: WorldDB, money: MoneyLedger, dead: Dictionary, heir_id: String) -> void:
	db.sync_purse(str(dead.get("id", "")))
	var purse: float = float(dead.get("linh_thach", 0.0))
	if purse <= 0.0:
		return
	var who: String = "npc:%s" % str(dead.id)   # called before the record is marked dead, while the purse counts in M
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
	money.burn(who, rem * float(_cfg(gd).money.lost_frac), "heirless")
	var ms: String = _market_sect(db, db.get_record("places", str(dead.get("location_id", ""))))
	if ms != "":
		money.transfer(who, "stash:%s" % ms, money.balance(who), "heirless")
	else:
		money.burn(who, money.balance(who), "heirless")
