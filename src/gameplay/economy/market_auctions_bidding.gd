extends RefCounted
## Stage-2A/2B finalist selection, mirror-duel compilation & WorkerThreadPool precomputation,
## and announced-auction lot assembly for [MarketAuctions].

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")
const _FastHelpers := preload("res://src/gameplay/economy/auction_fast_helpers.gd")
const _EvalCache := preload("res://src/gameplay/economy/auction_eval_cache.gd")

# --- Mirror Duel Execution & Batch Integration ------------------------------------


static func _win_code_of(winner: int, swap_sides: bool) -> String:
	if winner == int(FightResult.Winner.A):
		return "B" if swap_sides else "A"
	if winner == int(FightResult.Winner.B):
		return "A" if swap_sides else "B"
	return "D"


## Runs one deterministic mirror duel between immutable profiles [param prof_a] and [param prof_b].
static func run_mirror_duel(
	prof_a: RefCounted, prof_b: RefCounted, k: CombatConstants, fight_seed: int, swap_sides: bool
) -> Array:
	var pa: RefCounted = prof_b if swap_sides else prof_a
	var pb: RefCounted = prof_a if swap_sides else prof_b
	if NativeFightPack.is_native_profile(prof_a) and NativeFightPack.is_native_profile(prof_b):
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k) if (core != null and k != null) else null
		if nk != null:
			var raw: Dictionary = FightBackend.run_native_handles(pa, pb, nk, fight_seed, Fight.Order.COIN, {}, false)
			if raw.is_empty() or (raw.has("error") and str(raw["error"]) != ""):
				return ["D", 0.0, 0.0]
			var wc: String = _win_code_of(
				int(NativeFightUnpack._to_winner(raw.get("winner", FightResult.Winner.DRAW))), swap_sides
			)
			return [
				wc,
				_end_hp_frac(raw.get("b_end") if swap_sides else raw.get("a_end")),
				_end_hp_frac(raw.get("a_end") if swap_sides else raw.get("b_end"))
			]
	var res: FightResult = FightBackend.run(pa, pb, k, fight_seed, Fight.Order.COIN, {}, false)
	if res == null:
		return ["D", 0.0, 0.0]
	var end_a: FighterEnd = res.b_end if swap_sides else res.a_end
	var end_b: FighterEnd = res.a_end if swap_sides else res.b_end
	return [
		_win_code_of(int(res.winner), swap_sides),
		clampf(end_a.health / maxf(1.0, end_a.health_max), 0.0, 1.0),
		clampf(end_b.health / maxf(1.0, end_b.health_max), 0.0, 1.0),
	]


static func _end_hp_frac(raw_end: Variant) -> float:
	if raw_end is PackedFloat64Array and (raw_end as PackedFloat64Array).size() >= 3:
		var ev: PackedFloat64Array = raw_end as PackedFloat64Array
		return clampf(ev[0] / maxf(1.0, ev[2]), 0.0, 1.0)
	if raw_end is Dictionary:
		var d: Dictionary = raw_end as Dictionary
		return clampf(
			float(d.get("hp", d.get("health", 0.0))) / maxf(1.0, float(d.get("hp_max", d.get("health_max", 0.0)))),
			0.0,
			1.0
		)
	return 0.0


static func _compile_bf(gd: GameData, bf: Dictionary, nat_h: Dictionary = {}) -> RefCounted:
	if not nat_h.is_empty():
		var np_v: Variant = (nat_h["core"] as Object).call(&"compile_build_file", nat_h["nk"], nat_h["nlib"], bf)
		return (np_v as RefCounted) if (np_v is RefCounted and str((np_v as RefCounted).call(&"get_error")) == "") else null
	return FightBackend.compile_build_file(gd, bf, []) if FightBackend.get_core() != null else FighterCompiler.from_build_file(bf, gd)


static func _evict_baseline_cache(bc_d: Dictionary, db: WorldDB) -> void:
	var liv_d: Dictionary = db.living_table_view() if db != null else {}
	var drop: Array = []
	for k in bc_d:
		if not liv_d.has(k): drop.append(k)
	for k in drop: bc_d.erase(k)
	if bc_d.size() >= 512:
		var evict_n: int = bc_d.size() >> 1; var old_ks: Array = []
		for k in bc_d:
			old_ks.append(k)
			if old_ks.size() >= evict_n: break
		for k in old_ks: bc_d.erase(k)


## Aggregates `[win_code, a_hp_frac, b_hp_frac]` duel results into canonical Formula F7 `g_eval`.
static func aggregate_mirror_results(duel_results: Array) -> Dictionary:
	var n: int = duel_results.size()
	if n <= 0:
		return {"g_eval": 0.0, "wins_b": 0, "wins_a": 0, "draws": 0, "mean_hp_margin": 0.0, "n_mirror": 0}
	var wins_a: int = 0
	var wins_b: int = 0
	var hp_margin_sum: float = 0.0
	for r_v in duel_results:
		if not (r_v is Array) or (r_v as Array).size() < 3:
			continue
		var r: Array = r_v as Array
		var wc: String = str(r[0])
		if wc == "B":
			wins_b += 1
		elif wc == "A":
			wins_a += 1
		hp_margin_sum += float(r[2]) - float(r[1])
	var mean_hp: float = hp_margin_sum / float(n)
	return {
		"g_eval": clampf(float(wins_b - wins_a) / float(n) + 0.25 * mean_hp, -1.0, 1.0),
		"wins_b": wins_b,
		"wins_a": wins_a,
		"draws": maxi(0, n - wins_a - wins_b),
		"mean_hp_margin": mean_hp,
		"n_mirror": n,
	}


static func _resolve_swap_mode(sheet_fn: Callable) -> Dictionary:
	if not sheet_fn.is_valid():
		return {"fast": true, "tree": null}
	var obj: Object = sheet_fn.get_object()
	if obj is BuildGenerator and sheet_fn.get_method() == &"sheet_of":
		return {"fast": true, "tree": (obj as BuildGenerator).dao_do_tree()}
	if obj is RatingService:
		var rs_fn: Callable = (obj as RatingService).sheet_fn
		if rs_fn.is_valid():
			var rs_obj: Object = rs_fn.get_object()
			if rs_obj is BuildGenerator and rs_fn.get_method() == &"sheet_of":
				return {"fast": true, "tree": (rs_obj as BuildGenerator).dao_do_tree()}
		return {"fast": true, "tree": null}
	return {"fast": false, "tree": null}


## Builds immutable clone `A` and clone `B` build files and compiled `FighterProfile`s on the calling thread.
static func compile_mirror_pair(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item_id: String,
	target_slot: String,
	displaced_id: String,
	sheet_fn: Callable = Callable(),
	baseline_cache: Variant = null,
	sig_fn: Callable = Callable(),
	native_handles: Dictionary = {},
	precomputed_sig: Variant = ""
) -> Dictionary:
	if gd == null or db == null or npc.is_empty() or item_id == "" or not db.has_record("items", item_id):
		return {}
	var npc_id: String = str(npc.get("id", ""))
	var mode: Dictionary = _resolve_swap_mode(sheet_fn)
	var has_cache: bool = baseline_cache is Dictionary and npc_id != ""
	if bool(mode.fast):
		var res_b: Dictionary = RatingNatalPatch.resolve_mirror_baseline(
			gd, db, npc, mode.tree as DaoDoTree, baseline_cache, sig_fn, native_handles,
			precomputed_sig, Callable(_compile_bf), Callable(_evict_baseline_cache)
		)
		if res_b.is_empty():
			return {}
		var build_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(
			res_b["baseline"] as Dictionary, item_id, target_slot, displaced_id, {"for_ranking": true, "include_diagram": true}
		)
		var prof_b: RefCounted = _compile_bf(gd, build_b, native_handles)
		return {} if prof_b == null else {"build_a": res_b["build_a"], "build_b": build_b, "prof_a": res_b["prof_a"], "prof_b": prof_b}

	var build_a_fb: Dictionary
	var prof_a_fb: RefCounted
	var fb_hit: bool = false
	if has_cache and (baseline_cache as Dictionary).has(npc_id):
		var cfb: Dictionary = (baseline_cache as Dictionary)[npc_id] as Dictionary
		var fb_ba: Variant = cfb.get("build_a", cfb.get("build", null))
		var fb_pa: Variant = cfb.get("prof_a", cfb.get("profile", null))
		if fb_ba is Dictionary and not (fb_ba as Dictionary).is_empty() and fb_pa is RefCounted:
			build_a_fb = fb_ba as Dictionary; prof_a_fb = fb_pa as RefCounted; fb_hit = true
	if not fb_hit:
		var clone_a := Character.from_dict(npc)
		var sh_a: StatSheet = sheet_fn.call(clone_a)
		build_a_fb = FighterCompiler.character_build_file(clone_a, gd, db, sh_a, [], {"for_ranking": true})
		var pay_a: Dictionary = Diagrams.panel_payload(gd, clone_a, sh_a)
		if not pay_a.is_empty(): build_a_fb["diagram"] = pay_a
		prof_a_fb = _compile_bf(gd, build_a_fb, native_handles)
		if has_cache: (baseline_cache as Dictionary)[npc_id] = {"build_a": build_a_fb, "prof_a": prof_a_fb}
	if prof_a_fb == null:
		return {}
	var clone_b := Character.from_dict(npc)
	if displaced_id != "": clone_b.equipped.erase(displaced_id); clone_b.equip_slots.erase(displaced_id)
	if not clone_b.equipped.has(item_id): clone_b.equipped.append(item_id)
	if target_slot != "": clone_b.equip_slots[item_id] = target_slot
	var sh_b: StatSheet = sheet_fn.call(clone_b)
	var build_b_fb: Dictionary = FighterCompiler.character_build_file(clone_b, gd, db, sh_b, [], {"for_ranking": true})
	var pay_b: Dictionary = Diagrams.panel_payload(gd, clone_b, sh_b)
	if not pay_b.is_empty(): build_b_fb["diagram"] = pay_b
	var prof_b_fb: RefCounted = _compile_bf(gd, build_b_fb, native_handles)
	return (
		{}
		if prof_b_fb == null
		else {"build_a": build_a_fb, "build_b": build_b_fb, "prof_a": prof_a_fb, "prof_b": prof_b_fb}
	)


## Builds or reuses the season-wide Great-Seat visitor pool via [param pool_ctx]
## and returns the deterministically sorted Great-Seat visitor pool for [param auc] (without `exclude_id`).
static func great_seat_visitor_pool_cached(
	db: WorldDB, auc: Dictionary, min_realm: int = 3, pool_ctx: Variant = null
) -> Array:
	if db == null:
		return []
	_Pool.ensure_place_cache(db)
	return _FastHelpers.gs_visitors_shared(db, auc, pool_ctx, _Pool.place_cache_region_map, "", min_realm)


static func _filter_great_seat_visitors(
	db: WorldDB, auc: Dictionary, exclude_id: String, min_realm: int, source_npcs: Array
) -> Array:
	_Pool.ensure_place_cache(db)
	return _FastHelpers.gs_visitors_shared(db, auc, null, _Pool.place_cache_region_map, exclude_id, min_realm)


static func _gs_visitors_shared(db: WorldDB, auc: Dictionary, pool_ctx: Variant) -> Array:
	_Pool.ensure_place_cache(db)
	return _FastHelpers.gs_visitors_shared(db, auc, pool_ctx, _Pool.place_cache_region_map, "", 3)


static func _gs_visitors_cached(db: WorldDB, auc: Dictionary, budget_idx: Variant) -> Array:
	if budget_idx is Dictionary:
		var bidx: Dictionary = budget_idx as Dictionary
		if bidx.has("_gs_visitors"):
			return bidx["_gs_visitors"] as Array
		var vis: Array = _great_seat_visitor_pool(db, auc, "", 3)
		bidx["_gs_visitors"] = vis
		return vis
	return _great_seat_visitor_pool(db, auc, "", 3)


## Indexes an auction's `eval_cache` (`"<npc_id>|<item_id>" -> {...}`) by `item_id -> PackedStringArray`
## of deterministically sorted `npc_id`s so fire-time artifact evaluation never rescans all living NPCs.
static func index_eval_cache_by_item(eval_cache: Dictionary) -> Dictionary:
	var tmp: Dictionary = {}
	for raw_k in eval_cache:
		var ks: String = raw_k if raw_k is String else str(raw_k)
		var sep: int = ks.rfind("|")
		if sep <= 0 or sep >= ks.length() - 1:
			continue
		var nid: String = ks.substr(0, sep)
		var iid: String = ks.substr(sep + 1)
		var arr_v: Variant = tmp.get(iid)
		if arr_v == null:
			tmp[iid] = PackedStringArray([nid])
		else:
			var arr: PackedStringArray = arr_v as PackedStringArray
			arr.append(nid)
			tmp[iid] = arr
	for iid in tmp:
		var arr_s: PackedStringArray = tmp[iid] as PackedStringArray
		if arr_s.size() > 1:
			arr_s.sort()
			tmp[iid] = arr_s
	return tmp


static func _cached_eval_npcs_for_item(
	db: WorldDB,
	auc: Dictionary,
	eval_cache: Dictionary,
	item_id: String,
	consignor_id: String,
	budget_idx: Variant,
	eval_by_item_override: Variant = null
) -> Array:
	var nids: PackedStringArray = PackedStringArray()
	if eval_by_item_override is Dictionary:
		var ov_v: Variant = (eval_by_item_override as Dictionary).get(item_id)
		if ov_v is PackedStringArray:
			nids = ov_v as PackedStringArray
		elif ov_v is Array:
			for raw_nid in ov_v as Array:
				nids.append(raw_nid as String if raw_nid is String else str(raw_nid))
	elif budget_idx is Dictionary and (budget_idx as Dictionary).has("_eval_by_item"):
		var ebi: Dictionary = (budget_idx as Dictionary)["_eval_by_item"] as Dictionary
		var nv: Variant = ebi.get(item_id)
		if nv is PackedStringArray:
			nids = nv as PackedStringArray
	else:
		var suffix: String = "|" + item_id
		var slen: int = suffix.length()
		for raw_k in eval_cache:
			var ks: String = raw_k if raw_k is String else str(raw_k)
			if ks.ends_with(suffix) and ks.length() > slen:
				nids.append(ks.substr(0, ks.length() - slen))
		if nids.size() > 1:
			nids.sort()
	if nids.is_empty():
		return []
	_Pool.ensure_place_cache(db)
	var place_id: String
	var allowed_regs: Dictionary
	if budget_idx is Dictionary and (budget_idx as Dictionary).has("_allowed_regs"):
		place_id = str((budget_idx as Dictionary).get("_place_id", ""))
		allowed_regs = (budget_idx as Dictionary)["_allowed_regs"] as Dictionary
	else:
		place_id = str(auc.get("place_id", ""))
		allowed_regs = _Pool._allowed_regs_map(
			db, place_id, str(auc.get("region_id", "")), str(auc.get("market_sect_id", ""))
		)
	var reg_map: Dictionary = _Pool.place_cache_region_map
	var has_regs: bool = not allowed_regs.is_empty()
	var out: Array = []
	for nid_c in nids:
		if consignor_id != "" and nid_c == consignor_id:
			continue
		var npc: Dictionary = db.peek_record("people", nid_c)
		if not _Pool._is_living_npc(npc):
			continue
		if has_regs:
			var loc: String = str(npc.get("location_id", ""))
			if loc != place_id and not allowed_regs.has(str(reg_map.get(loc, ""))):
				continue
		out.append(npc)
	return out


## Great-Seat extended visitor pool: living Core Formation+ (`realm_index >= 2`) cultivators across
## the auction's entire host Great-Sect market (all regions of `mk:<market_sect_id>`) plus continent-wide
## `realm_index >= 4` masters and `realm_index >= min_realm` Sect Elders (`T2-04` revival).
static func _great_seat_visitor_pool(
	db: WorldDB, auc: Dictionary, exclude_id: String, min_realm: int = 3
) -> Array:
	if db == null:
		return []
	return _filter_great_seat_visitors(db, auc, exclude_id, min_realm, db.living_raw())


## Continent-wide living high-realm bidding pool (`realm_index >= 4` cultivators plus `realm_index >= min_realm`
## Sect Elders) for Great-Seat supreme lots (`T4` artifacts, rare `beast_egg`, high-tier `cong_phap`),
## deterministically sorted by `id` (`MP-29` / `SB-10`).
static func _continent_high_tier_pool(db: WorldDB, exclude_id: String, min_realm: int = 3) -> Array:
	var out: Array = []
	if db == null:
		return out
	for p in db.living_raw():
		if not _Pool._is_living_npc(p):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or (exclude_id != "" and pid == exclude_id):
			continue
		var r: int = int(p.get("realm_index", 0))
		if r >= 4 or (r >= min_realm and _Pool._is_elder_rank(p.get("sect_rank", ""))):
			out.append(p)
	_Pool.sort_npcs_by_id(out)
	return out


## Selects `T-2` Stage-2A combat-artifact finalists (`<= K_bidders = 8`) over living regional NPCs
## (expanding to continent-wide `realm_index >= 4` cultivators on Great-Seat `T4+` artifacts).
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
	budget_idx: Variant = null,
	pre_gs_visitors: Variant = null
) -> Array:
	if (
		gd == null
		or db == null
		or auc.is_empty()
		or lot.is_empty()
		or item.is_empty()
		or Market.is_npc_trade_banned(item)
	):
		return []
	var k_max: int = maxi(1, int(_Pool.config(gd).get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _Pool.consignor_sect_of(db, lot)
	var v_app: int = int(lot["v_appraised"]) if int(lot.get("v_appraised", 0)) > 0 else _MarketAppraisal.v_appraised(gd, item)
	var afford_floor: int = int(
		floor(0.90 * float(maxi(maxi(1, int(lot.get("reserve", 1))), int(floor(0.55 * float(v_app))))))
	)
	var reserve_arr: Array = (
		reserve_arr_override as Array
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty())
		else _MarketEval.reserve_by_realm(gd)
	)
	var item_tags: Array = (
		item_tags_override as Array if item_tags_override is Array else _MarketEval.extract_item_tags(gd, item)
	)
	var eff_sect_budgets: Variant = (
		_Pool.init_sect_auction_budgets(gd, db, true)
		if (is_gs and not (sect_budgets_rem is Dictionary))
		else sect_budgets_rem
	)
	var use_bidx: bool = (
		budget_idx is Dictionary and int((budget_idx as Dictionary).get("min_thresh", 999999999)) <= afford_floor
	)
	var pool: Array = (
		[]
		if use_bidx
		else (pre_pool as Array if pre_pool is Array else _Pool.regional_bidder_pool(db, auc, consignor_id))
	)
	var sort_cands := func(a: Dictionary, b: Dictionary) -> bool:
		if absf(float(a.fit_raw) - float(b.fit_raw)) > 1e-9:
			return float(a.fit_raw) > float(b.fit_raw)
		if int(a.budget) != int(b.budget):
			return int(a.budget) > int(b.budget)
		return str(a.npc_id) < str(b.npc_id)

	if str(item.get("kind", "")) == "artifact":
		var item_tier: int = int(item.get("tier", 0))
		var art_aff: Array = []
		var seen_art_ids: Dictionary = {}
		if use_bidx:
			var sb_dict: Dictionary = eff_sect_budgets as Dictionary if eff_sect_budgets is Dictionary else {}
			for row in _Pool.affordable_from_budget_idx(
				budget_idx as Dictionary, afford_floor, is_gs, consignor_id, consignor_sect_id, sb_dict
			):
				if item_tier <= int(row[4]):
					seen_art_ids[str(row[1])] = true
					art_aff.append(row)
		else:
			for npc in pool:
				var nid: String = str(npc.id)
				if (consignor_id != "" and nid == consignor_id) or item_tier > int(npc.get("realm_index", 0)):
					continue
				var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
				if cash_max + s_est >= afford_floor:
					seen_art_ids[nid] = true
					art_aff.append([npc, nid, cash_max, s_est, int(npc.get("realm_index", 0))])
		if is_gs and item_tier >= 3:
			var gs_vis_2a: Array = pre_gs_visitors as Array if pre_gs_visitors is Array else _gs_visitors_cached(db, auc, budget_idx)
			var push_vis_aff := func(npc_v: Dictionary, nid_v: String, cm_v: int, se_v: int) -> void:
				art_aff.append([npc_v, nid_v, cm_v, se_v, int(npc_v.get("realm_index", 0))])
			if budget_idx is Dictionary:
				_FastHelpers.collect_gs_stage2a_visitors(
					_FastHelpers.ensure_gs_vis_idx(budget_idx as Dictionary, gs_vis_2a, reserve_arr),
					afford_floor, item_tier, consignor_id, consignor_sect_id, eff_sect_budgets, seen_art_ids, push_vis_aff
				)
			else:
				for npc in gs_vis_2a:
					var nid_c: String = str(npc.id)
					if (consignor_id != "" and nid_c == consignor_id) or seen_art_ids.has(nid_c) or item_tier > int(npc.get("realm_index", 0)):
						continue
					var cash_max_c: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
					var s_est_c: int = _Pool.sect_support_est_of(gd, db, npc, true, consignor_sect_id, eff_sect_budgets)
					if cash_max_c + s_est_c >= afford_floor:
						seen_art_ids[nid_c] = true
						art_aff.append([npc, nid_c, cash_max_c, s_est_c, int(npc.get("realm_index", 0))])
		if art_aff.is_empty(): return []
		var nat_art: Variant = WorldSimBackendExt.auction_filter_artifact_stage1(gd, db, item, item_tags, art_aff, k_max, true, true, true, npc_tags_cache)
		var out_art: Array = []
		if nat_art is Dictionary:
			var na: Dictionary = nat_art as Dictionary
			var n_idx: PackedInt32Array = na["orig_indices"] as PackedInt32Array
			var n_fit: PackedFloat64Array = na["fit_raws"] as PackedFloat64Array
			var n_tslot: PackedStringArray = na["target_slots"] as PackedStringArray
			var n_need_gd: PackedByteArray = na["needs_gd_slot"] as PackedByteArray
			var n_disp: PackedStringArray = na.get("displaced_ids", PackedStringArray()) as PackedStringArray
			for ai in n_idx.size():
				var ar: Array = art_aff[n_idx[ai]] as Array
				var ts_a: String = n_tslot[ai]
				var disp_a: String = n_disp[ai] if ai < n_disp.size() else ""
				if n_need_gd[ai] != 0:
					var sr_a: Dictionary = _MarketEval.pick_artifact_slot_target(gd, db, ar[0] as Dictionary, item, builds, npc_combat_cache)
					if not bool(sr_a.ok): continue
					ts_a = str(sr_a.target_slot); disp_a = str(sr_a.displaced_id)
				out_art.append({"npc": ar[0], "npc_id": str(ar[1]), "fit_raw": n_fit[ai], "cash_max": int(ar[2]), "sect_support_est": int(ar[3]), "budget": int(ar[2]) + int(ar[3]), "target_slot": ts_a, "displaced_id": disp_a})
				if out_art.size() >= k_max: break
			return out_art
		var item_named_id: String = str(item.get("named", ""))
		var item_set_id: String = _MarketEval._ItemSets.set_of(gd, item_named_id) if item_named_id != "" else ""
		var item_id_s: String = str(item.get("id", ""))
		var pre_cands: Array = []
		for ar_fb in art_aff:
			var fit_raw: float = _MarketEval.stage1_artifact_fit_raw(gd, db, ar_fb[0] as Dictionary, item, item_tags, item_named_id, item_set_id, item_id_s, npc_tags_cache)
			if fit_raw >= 0.0:
				pre_cands.append({"npc": ar_fb[0], "npc_id": str(ar_fb[1]), "fit_raw": fit_raw, "cash_max": int(ar_fb[2]), "sect_support_est": int(ar_fb[3]), "budget": int(ar_fb[2]) + int(ar_fb[3])})
		pre_cands.sort_custom(sort_cands)
		for pc in pre_cands:
			var slot_res: Dictionary = _MarketEval.pick_artifact_slot_target(gd, db, pc.npc as Dictionary, item, builds, npc_combat_cache)
			if not bool(slot_res.ok): continue
			pc["target_slot"] = str(slot_res.target_slot); pc["displaced_id"] = str(slot_res.displaced_id)
			out_art.append(pc)
			if out_art.size() >= k_max: break
		return out_art

	var cands: Array = []
	if use_bidx:
		var sb_d2: Dictionary = eff_sect_budgets as Dictionary if eff_sect_budgets is Dictionary else {}
		for row in _Pool.affordable_from_budget_idx(budget_idx as Dictionary, afford_floor, is_gs, consignor_id, consignor_sect_id, sb_d2):
			var s1b: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, row[0] as Dictionary, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
			if bool(s1b.get("eligible", false)):
				cands.append({"npc": row[0], "npc_id": str(row[1]), "fit_raw": float(s1b.get("fit_raw", 0.0)), "cash_max": int(row[2]), "sect_support_est": int(row[3]), "budget": int(row[2]) + int(row[3]), "target_slot": str(s1b.get("target_slot", "")), "displaced_id": str(s1b.get("displaced_id", ""))})
	else:
		for npc in pool:
			var nid: String = str(npc.id)
			if consignor_id != "" and nid == consignor_id:
				continue
			var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
			var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
			if cash_max + s_est < afford_floor:
				continue
			var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
			if not bool(s1.get("eligible", false)):
				continue
			cands.append({"npc": npc, "npc_id": nid, "fit_raw": float(s1.get("fit_raw", 0.0)), "cash_max": cash_max, "sect_support_est": s_est, "budget": cash_max + s_est, "target_slot": str(s1.get("target_slot", "")), "displaced_id": str(s1.get("displaced_id", ""))})
	cands.sort_custom(sort_cands)
	return cands.slice(0, k_max) if cands.size() > k_max else cands


## Plans `T-2` `"m"` mirror wave tasks into [param batch] (`SeasonBatch`) for every `"announced"` auction at `fire_season == batch.season + 2`.
static func plan_batch_mirrors(
	gd: GameData,
	db: WorldDB,
	batch: Variant,
	sheet_fn: Callable = Callable(),
	persistent_baseline_cache: Variant = null,
	sig_fn: Callable = Callable()
) -> int:
	if gd == null or db == null or batch == null or db.count(_Pool.TABLE) == 0:
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var target_fire: int = int(batch.season) + 2
	var game_seed: int = int(batch.game_seed)
	var aucs: Array = []
	for a in _Pool.active_auctions(db):
		if str(a.get("status", "")) == "announced" and int(a.get("fire_season", -1)) == target_fire:
			aucs.append(a)
	if aucs.is_empty():
		return 0
	aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var added: int = 0
	var baseline_cache: Dictionary = (
		persistent_baseline_cache as Dictionary
		if (persistent_baseline_cache is Dictionary and sig_fn.is_valid())
		else {}
	)
	var wanted_regs_m: Dictionary = {}
	_Pool.ensure_place_cache(db)
	for a_w in aucs:
		_Pool.collect_allowed_regions(
			db,
			str(a_w.get("place_id", "")),
			str(a_w.get("region_id", "")),
			str(a_w.get("market_sect_id", "")),
			wanted_regs_m
		)
	var pool_ctx: Dictionary = {"wanted_regs": wanted_regs_m} if not wanted_regs_m.is_empty() else {}
	var npc_tags_cache: Dictionary = {}
	var npc_combat_cache: Dictionary = {}
	var reserve_arr: Array = _MarketEval.reserve_by_realm(gd)
	var gs_budgets: Variant = null
	var items_tbl: Dictionary = db.table_view("items")
	var rs_peek: Variant = null
	if sig_fn.is_valid() and sig_fn.get_object() is RatingService: rs_peek = sig_fn.get_object()
	elif sheet_fn.is_valid() and sheet_fn.get_object() != null and sheet_fn.get_object().has_method("peek_compiled_for_mirror"): rs_peek = sheet_fn.get_object()
	var nat_h: Dictionary = RatingNatalPatch.plan_native_handles(rs_peek as RatingService) if rs_peek is RatingService else {}
	var plan_sig_cache: Dictionary = {}
	var use_sig_fn: bool = sig_fn.is_valid()
	for auc in aucs:
		var auc_id: String = str(auc.get("id", ""))
		var eval_cache: Dictionary = (
			auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
		)
		var auc_pool: Variant = null
		var auc_bidx: Variant = null
		var is_gs_a: bool = bool(auc.get("is_great_seat", false))
		var lots_a: Array = Array(auc.get("lots", []))
		var gs_vis_m: Variant = null
		for lot_i in lots_a.size():
			var raw_lot: Variant = lots_a[lot_i]
			if not (raw_lot is Dictionary):
				continue
			var lot: Dictionary = raw_lot as Dictionary
			if str(lot.get("status", "pending")) != "pending":
				continue
			var item_id: String = str(lot.get("item_id", ""))
			var item_v: Variant = items_tbl.get(item_id, null)
			if not (item_v is Dictionary) or str((item_v as Dictionary).get("kind", "")) != "artifact":
				continue
			var item: Dictionary = item_v as Dictionary
			if auc_pool == null:
				auc_pool = _Pool.regional_bidder_pool_ctx(db, auc, pool_ctx)
				auc_bidx = _Pool.build_auction_budget_idx(gd, db, auc, lots_a, lot_i, auc_pool as Array, reserve_arr)
				if auc_bidx is Dictionary:
					var b_d: Dictionary = auc_bidx as Dictionary
					var cur_mt: int = int(b_d.get("min_thresh", 999999999))
					var min_af: int = cur_mt
					for li2 in range(lot_i, lots_a.size()):
						var l2: Variant = lots_a[li2]
						if l2 is Dictionary and str((l2 as Dictionary).get("status", "pending")) == "pending":
							var it2: Variant = items_tbl.get(str((l2 as Dictionary).get("item_id", "")), null)
							if it2 is Dictionary and str((it2 as Dictionary).get("kind", "")) == "artifact":
								var va2: int = int((l2 as Dictionary).get("v_appraised", _MarketAppraisal.v_appraised(gd, it2 as Dictionary)))
								var af2: int = int(floor(0.90 * float(maxi(maxi(1, int((l2 as Dictionary).get("reserve", 1))), int(floor(0.55 * float(va2)))))))
								if af2 < min_af:
									min_af = af2
					if min_af < cur_mt:
						auc_bidx = null
			if is_gs_a and gs_budgets == null:
				gs_budgets = _Pool.init_sect_auction_budgets(gd, db, true)
			if is_gs_a and gs_vis_m == null:
				gs_vis_m = great_seat_visitor_pool_cached(db, auc, 3, pool_ctx)
			for fin in select_stage2a_finalists(gd, db, auc, lot, item, null, gs_budgets if is_gs_a else null, auc_pool, reserve_arr, null, npc_tags_cache, npc_combat_cache, auc_bidx, gs_vis_m):
				var npc_id: String = str(fin.npc_id)
				if eval_cache.has("%s|%s" % [npc_id, item_id]):
					continue
				var pre_sig: Variant = plan_sig_cache.get(npc_id, "")
				if (pre_sig is String and (pre_sig as String) == ""):
					if rs_peek is RatingService:
						pre_sig = RatingNatalPatch.mirror_sig_parts(rs_peek as RatingService, fin.npc as Dictionary)
					else:
						if rs_peek != null and not baseline_cache.has(npc_id):
							var rp: Dictionary = rs_peek.peek_compiled_for_mirror(npc_id) as Dictionary
							if not rp.is_empty() and rp.get("build", null) is Dictionary and rp.get("profile", null) is RefCounted:
								pre_sig = "%s|%s" % [str(rp.get("sig", "")), str(rp.get("eph", ""))]
								baseline_cache[npc_id] = {"build_a": rp["build"], "prof_a": rp["profile"], "_sig": pre_sig}
						if (pre_sig is String and (pre_sig as String) == "") and use_sig_fn:
							pre_sig = str(sig_fn.call(fin.npc))
					if not (pre_sig is String and (pre_sig as String) == ""):
						plan_sig_cache[npc_id] = pre_sig
				var pair: Dictionary = compile_mirror_pair(
					gd, db, fin.npc, item_id, str(fin.target_slot), str(fin.displaced_id), sheet_fn, baseline_cache, sig_fn, nat_h, pre_sig
				)
				if pair.is_empty():
					continue
				var id_b: String = "%s|m|%s" % [npc_id, item_id]
				if not batch.builds.has(npc_id):
					batch.builds[npc_id] = pair.build_a
				batch.builds[id_b] = pair.build_b
				if not batch.profiles.has(npc_id):
					batch.profiles[npc_id] = pair.prof_a
				batch.profiles[id_b] = pair.prof_b
				for duel_idx in range(n_mirror):
					batch.add_mirror(
						auc_id,
						npc_id,
						item_id,
						duel_idx,
						int(RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])),
						duel_idx % 2 == 1
					)
					added += 1
	return added


## Applies finished `"m"` mirror wave results from [param batch] (`SeasonBatch`) into each auction's persisted `eval_cache`.
static func apply_batch_mirrors(db: WorldDB, batch: Variant) -> int:
	if db == null or batch == null or (batch.mirrors as Array).is_empty():
		return 0
	var grouped: Dictionary = {}
	for m in batch.mirrors:
		if m.result.is_empty():
			continue
		var gk: String = "%s|%s|%s" % [m.auction_id, m.npc_id, m.item_id]
		if not grouped.has(gk):
			grouped[gk] = {"auction_id": m.auction_id, "npc_id": m.npc_id, "item_id": m.item_id, "duels": []}
		(grouped[gk]["duels"] as Array).append({"idx": m.duel_idx, "res": m.result})
	var keys: Array = grouped.keys()
	keys.sort()
	var written: int = 0
	for gk in keys:
		var g: Dictionary = grouped[gk]
		var auc: Dictionary = db.get_record(_Pool.TABLE, str(g.auction_id))
		var st: String = str(auc.get("status", ""))
		if auc.is_empty() or (st != "announced" and st != "open"):
			continue
		var duels: Array = g.duels
		duels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.idx) < int(b.idx))
		var raw_res: Array = []
		for d in duels:
			raw_res.append(d.res)
		if not (auc.get("eval_cache", null) is Dictionary):
			auc["eval_cache"] = {}
		(auc["eval_cache"] as Dictionary)["%s|%s" % [str(g.npc_id), str(g.item_id)]] = aggregate_mirror_results(raw_res)
		written += 1
	return written


## Thread-safe `WorkerThreadPool` mirror pre-evaluation for late `T-2` / `T-1` player consignments.
static func precompute_late_lot_mirrors(
	gd: GameData, db: WorldDB, auc: Dictionary, lot: Dictionary, game_seed: int, builds: BuildGenerator = null
) -> int:
	if gd == null or db == null or auc.is_empty() or lot.is_empty() or not _MarketEval.rankings_enabled(gd):
		return 0
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("kind", "")) != "artifact":
		return 0
	var finalists: Array = select_stage2a_finalists(gd, db, auc, lot, item, builds)
	if finalists.is_empty():
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var sheet_fn: Callable = builds.sheet_of if builds != null else Callable()
	var eval_cache: Dictionary = (
		auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
	)
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var baseline_cache: Dictionary = {}
	var jobs: Array = []
	for fin in finalists:
		var npc_id: String = str(fin.npc_id)
		if eval_cache.has("%s|%s" % [npc_id, item_id]):
			continue
		var pair: Dictionary = compile_mirror_pair(
			gd, db, fin.npc, item_id, str(fin.target_slot), str(fin.displaced_id), sheet_fn, baseline_cache
		)
		if pair.is_empty():
			continue
		for duel_idx in range(n_mirror):
			(
				jobs
				. append(
					{
						"npc_id": npc_id,
						"item_id": item_id,
						"duel_idx": duel_idx,
						"seed":
						int(RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])),
						"swap_sides": duel_idx % 2 == 1,
						"prof_a": pair.prof_a,
						"prof_b": pair.prof_b,
					}
				)
			)
	if jobs.is_empty():
		return 0
	var n_jobs: int = jobs.size()
	var results: Array = []
	results.resize(n_jobs)
	var batch_ok: bool = false
	if FightBackend.is_native_available():
		var a_profs: Array = []
		var b_profs: Array = []
		var seeds := PackedInt64Array()
		var swaps := PackedByteArray()
		a_profs.resize(n_jobs)
		b_profs.resize(n_jobs)
		seeds.resize(n_jobs)
		swaps.resize(n_jobs)
		for i in n_jobs:
			var j: Dictionary = jobs[i]
			a_profs[i] = j.prof_a
			b_profs[i] = j.prof_b
			seeds[i] = int(j.seed)
			swaps[i] = 1 if bool(j.swap_sides) else 0
		var batch_res: Dictionary = FightBackend.run_mirrors_batch(a_profs, b_profs, seeds, swaps, k, 0)
		if batch_res.has("win_codes") and batch_res.has("a_hp_frac") and batch_res.has("b_hp_frac"):
			var win_codes: PackedByteArray = batch_res["win_codes"]
			var a_hp: PackedFloat64Array = batch_res["a_hp_frac"]
			var b_hp: PackedFloat64Array = batch_res["b_hp_frac"]
			if win_codes.size() == n_jobs and a_hp.size() == n_jobs and b_hp.size() == n_jobs:
				batch_ok = true
				for i in n_jobs:
					var wc_b: int = win_codes[i]
					results[i] = (
						["D", 0.0, 0.0]
						if wc_b == 255
						else ["A" if wc_b == 0 else ("B" if wc_b == 1 else "D"), a_hp[i], b_hp[i]]
					)
	if not batch_ok:
		var gid: int = WorkerThreadPool.add_group_task(
			func(i: int) -> void:
				var j: Dictionary = jobs[i]
				results[i] = run_mirror_duel(j.prof_a, j.prof_b, k, int(j.seed), bool(j.swap_sides)),
			n_jobs,
			-1,
			false,
			"auction late mirror eval"
		)
		WorkerThreadPool.wait_for_group_task_completion(gid)
	var by_key: Dictionary = {}
	for i in n_jobs:
		var ck: String = "%s|%s" % [str(jobs[i].npc_id), str(jobs[i].item_id)]
		if not by_key.has(ck):
			by_key[ck] = []
		(by_key[ck] as Array).append(results[i])
	if not (auc.get("eval_cache", null) is Dictionary):
		auc["eval_cache"] = {}
	var target_cache: Dictionary = auc["eval_cache"] as Dictionary
	var keys: Array = by_key.keys()
	keys.sort()
	for ck in keys:
		target_cache[ck] = aggregate_mirror_results(by_key[ck] as Array)
	return keys.size()


# --- Fire-Time Sequential Finalist Evaluation (Stage-2A Re-Gate + Stage-2B) -------


## True iff [param npc_id] holds an active personal `feud` tie against [param target_id] in [param db].
static func npc_has_feud_with(db: WorldDB, npc_id: String, target_id: String) -> bool:
	if db == null or npc_id == "" or target_id == "" or npc_id == target_id:
		return false
	var rec: Dictionary = db.tie_between(npc_id, target_id)
	return not rec.is_empty() and Dictionary(rec.get("feud", {})).has(npc_id)


## Computes the hard-capped personal `feud` spite-bid WTP ceiling (`feud_spite_bid_cap * V_appraised`,
## default `1.45x`, strictly bounded by real liquid `cash_max` with zero minting or sect-support draw)
## when [param bidder] holds a blood feud against the leading player [param leader_id].
static func compute_feud_spite_wtp(
	gd: GameData, db: WorldDB, bidder: Dictionary, lot: Dictionary, leader_id: String
) -> int:
	var normal_wtp: int = int(bidder.get("wtp_eff", 0))
	if gd == null or db == null or bidder.is_empty() or lot.is_empty() or leader_id == "":
		return normal_wtp
	var npc_id: String = str(bidder.get("npc_id", ""))
	if npc_id == "" or npc_id == leader_id:
		return normal_wtp
	var leader_rec: Dictionary = db.peek_record("people", leader_id)
	if not bool(leader_rec.get("is_player", false)):
		return normal_wtp
	if not npc_has_feud_with(db, npc_id, leader_id):
		return normal_wtp
	var spite_cap: float = float(_Pool.config(gd).get("feud_spite_bid_cap", 1.45))
	var v_app: int = maxi(1, int(lot.get("v_appraised", 0)))
	var spite_val: int = maxi(1, int(floor(float(v_app) * spite_cap)))
	var cash_max: int = maxi(0, int(bidder.get("cash_max", 0)))
	return maxi(normal_wtp, mini(spite_val, cash_max))


## Tags any existing finalist who holds a personal `feud` against [param player], and appends up to 2
## regional feud rivals with liquid purse `cash_max >= reserve` so they can trigger telegraphed spite-bids
## if [param player] takes the lead on [param lot].
static func append_feud_rivals(
	gd: GameData, db: WorldDB, auc: Dictionary, lot: Dictionary, player: Character, bidders: Array
) -> Array:
	if gd == null or db == null or player == null or auc.is_empty() or lot.is_empty():
		return bidders
	var seen: Dictionary = {}
	for b_v in bidders:
		if b_v is Dictionary:
			var bd: Dictionary = b_v as Dictionary
			var nid: String = str(bd.get("npc_id", ""))
			if nid != "":
				seen[nid] = true
				bd["has_player_feud"] = npc_has_feud_with(db, nid, player.id)
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var spite_cap: float = float(_Pool.config(gd).get("feud_spite_bid_cap", 1.45))
	var v_app: int = maxi(1, int(lot.get("v_appraised", 0)))
	var spite_max: int = maxi(1, int(floor(float(v_app) * spite_cap)))
	if spite_max < reserve:
		return bidders
	var reserve_arr: Array = _MarketEval.reserve_by_realm(gd)
	var added: int = 0
	for npc in _Pool.regional_bidder_pool(db, auc, consignor_id):
		if added >= 2:
			break
		var nid: String = str(npc.get("id", ""))
		if nid == "" or seen.has(nid) or nid == player.id:
			continue
		if not npc_has_feud_with(db, nid, player.id):
			continue
		var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
		if mini(spite_max, cash_max) < reserve:
			continue
		var entry: Dictionary = _make_finalist(npc, nid, 0, 0, cash_max, 0, 0.0, 0.0, false, "", "")
		entry["has_player_feud"] = true
		bidders.append(entry)
		seen[nid] = true
		added += 1
	return bidders


static func _make_finalist(
	npc: Dictionary,
	nid: String,
	wtp_eff: int,
	v_npc: int,
	cash_max: int,
	s_sup: int,
	g_eval: float,
	fit_raw: float,
	dominated: bool = false,
	target_slot: String = "",
	displaced_id: String = ""
) -> Dictionary:
	return {
		"npc_id": nid,
		"name": str(npc.get("name", nid)),
		"sect_id": str(npc.get("sect_id", "")),
		"sect_rank": str(npc.get("sect_rank", "")),
		"wtp_eff": wtp_eff,
		"v_npc": v_npc,
		"cash_max": cash_max,
		"sect_support": s_sup,
		"g_eval": g_eval,
		"fit_raw": fit_raw,
		"dominated": dominated,
		"target_slot": target_slot,
		"displaced_id": displaced_id,
		"passed": false,
	}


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
	budget_idx: Variant = null,
	eval_by_item_override: Variant = null,
	pre_gs_visitors: Variant = null
) -> Array:
	if gd == null or db == null or auc.is_empty() or lot.is_empty():
		return []
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty():
		return []
	var k_max: int = maxi(1, int(_Pool.config(gd).get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _Pool.consignor_sect_of(db, lot)
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var kind: String = str(item.get("kind", ""))
	var eval_cache: Dictionary = (
		auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
	)
	var v_app: int = int(lot["v_appraised"]) if int(lot.get("v_appraised", 0)) > 0 else _MarketAppraisal.v_appraised(gd, item)
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var fodder_base: float = float(app_cfg.get("fodder_mult_base", 0.55))
	var collector_bonus: float = float(app_cfg.get("fodder_mult_collector_bonus", 0.25))
	var auction_cap: float = float(app_cfg.get("auction_bid_cap", 1.35))
	var eval_half: float = maxf(1e-6, float(app_cfg.get("eval_half", 0.35)))
	var prov_cap: float = float(app_cfg.get("provenance_resale_cap", 0.55))
	var is_max_uses: bool = _MarketAppraisal.is_permanent_max_uses_pill(gd, item)
	var upgrade_cap: float = (
		float(app_cfg.get("max_uses_upgrade_cap", 0.79)) if (is_max_uses and consignor_id != "") else auction_cap
	)
	var is_prov_clamped: bool = (
		bool(item.get("shelf_origin", false)) or (kind == "cong_phap" and bool(item.get("market_bought", false)))
	)
	var max_possible_v_npc: int = (
		0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * (prov_cap if is_prov_clamped else upgrade_cap))))
	)
	if max_possible_v_npc < reserve:
		return []
	var max_fodder_mult: float = maxf(fodder_base, fodder_base + collector_bonus)
	var non_upgrade_can_pass: bool = (
		(
			0
			if v_app <= 0
			else maxi(
				1, int(floor(float(v_app) * (prov_cap if is_prov_clamped else minf(upgrade_cap, max_fodder_mult))))
			)
		)
		>= reserve
	)
	var reserve_arr: Array = (
		reserve_arr_override as Array
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty())
		else _MarketEval.reserve_by_realm(gd)
	)
	var item_tags: Array[String] = _MarketEval.extract_item_tags(gd, item)
	var entries: Array = []
	var use_bidx: bool = (
		budget_idx is Dictionary and int((budget_idx as Dictionary).get("min_thresh", 999999999)) <= reserve
	)
	var pool: Array = []
	if not use_bidx:
		pool = pre_pool as Array if pre_pool is Array else _Pool.regional_bidder_pool(db, auc, consignor_id)

	var push_wtp := func(
		npc: Dictionary,
		nid: String,
		cash_max: int,
		s_est: int,
		g_eval: float,
		fit_raw: float,
		dominated: bool,
		slot: String,
		disp: String,
		stored_g_eval: float,
		min_wtp: int = -1
	) -> int:
		var eff_min: int = maxi(reserve, min_wtp)
		var wtp: Dictionary = _MarketEval.compute_wtp(
			gd,
			db,
			npc,
			item,
			"auction",
			s_abs,
			g_eval,
			fit_raw,
			consignor_id,
			false,
			v_app,
			item_tags,
			npc_tags_cache,
			npc_combat_cache,
			builds,
			eff_min
		)
		var v_npc: int = int(wtp.get("v_npc", 0))
		var s_sup: int = 0 if (g_eval <= 0.0 or fit_raw < 0.0 or s_est <= 0) else mini(s_est, maxi(0, v_npc - cash_max))
		var wtp_eff: int = mini(v_npc, cash_max + s_sup)
		if wtp_eff < eff_min:
			return -1
		var fin_g: float = stored_g_eval if stored_g_eval >= 0.0 else g_eval
		entries.append(
			_make_finalist(npc, nid, wtp_eff, v_npc, cash_max, s_sup, fin_g, fit_raw, dominated, slot, disp)
		)
		return wtp_eff

	var has_consignor: bool = consignor_id != ""
	var has_eval_cache: bool = not eval_cache.is_empty()
	if kind == "artifact":
		var art_tier: int = int(item.get("tier", 0))
		var seen_art_fins: Dictionary = {}
		var cached_npcs: Array = (
			_cached_eval_npcs_for_item(db, auc, eval_cache, item_id, consignor_id, budget_idx, eval_by_item_override)
			if has_eval_cache
			else []
		)
		if not cached_npcs.is_empty():
			for npc in cached_npcs:
				var nid: String = str(npc.id)
				seen_art_fins[nid] = true
				var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
				if cash_max + s_est < reserve:
					continue
				if not non_upgrade_can_pass and art_tier > int(npc.get("realm_index", 0)):
					continue
				var s1: Dictionary = _MarketEval.stage1_usability_and_fit(
					gd, db, npc, item, builds, item_tags, not non_upgrade_can_pass, npc_tags_cache, npc_combat_cache
				)
				var fit_raw: float = float(s1.get("fit_raw", 0.0))
				var dominated: bool = not bool(s1.get("eligible", false))
				var g_eval: float = 0.0
				if not dominated:
					var ck_v: Variant = eval_cache.get("%s|%s" % [nid, item_id])
					g_eval = (
						float((ck_v as Dictionary).get("g_eval", 0.0))
						if ck_v is Dictionary
						else clampf(fit_raw * 0.50, 0.0, 0.70)
					)
				if (g_eval <= 0.0 or fit_raw < 0.0) and (not non_upgrade_can_pass or cash_max < reserve):
					continue
				push_wtp.call(
					npc,
					nid,
					cash_max,
					s_est,
					g_eval,
					fit_raw,
					dominated,
					str(s1.get("target_slot", "")),
					str(s1.get("displaced_id", "")),
					-1.0
				)
		else:
			for fin in select_stage2a_finalists(
				gd,
				db,
				auc,
				lot,
				item,
				builds,
				sect_budgets_rem,
				pre_pool,
				reserve_arr,
				item_tags,
				npc_tags_cache,
				npc_combat_cache,
				budget_idx,
				pre_gs_visitors
			):
				var fid_s: String = str(fin.npc_id)
				seen_art_fins[fid_s] = true
				var cash_max: int = int(fin.cash_max)
				var s_est: int = int(fin.sect_support_est)
				if cash_max + s_est < reserve:
					continue
				var fit_raw: float = float(fin.fit_raw)
				var g_eval: float = clampf(fit_raw * 0.50, 0.0, 0.70)
				if (g_eval <= 0.0 or fit_raw < 0.0) and (not non_upgrade_can_pass or cash_max < reserve):
					continue
				push_wtp.call(
					fin.npc,
					fid_s,
					cash_max,
					s_est,
					g_eval,
					fit_raw,
					false,
					str(fin.target_slot),
					str(fin.displaced_id),
					-1.0
				)
		# Great-Seat T2+ artifacts draw visitors from across the host Great Sect's market and continental elites
		# (strictly zero-sum via conserved cash_max + sect_budgets_rem).
		if is_gs and art_tier >= 2 and not is_prov_clamped:
			var item_named_t4: String = str(item.get("named", ""))
			var item_set_t4: String = _MarketEval._ItemSets.set_of(gd, item_named_t4) if item_named_t4 != "" else ""
			var ebi_t4: Variant = eval_by_item_override if (eval_by_item_override is Dictionary) else ((budget_idx as Dictionary).get("_eval_by_item") if (budget_idx is Dictionary) else null)
			var max_art_g: float = _EvalCache.max_artifact_g_eval(eval_cache, item_id, true, art_tier, ebi_t4)
			var max_art_v: int = mini(max_possible_v_npc, _EvalCache.v_npc_upper(v_app, max_fodder_mult, upgrade_cap, eval_half, max_art_g, false, prov_cap))
			var vst: Array = _EvalCache.init_art_vis_state(entries, k_max, max_art_v)
			var top_wtps_a: Array[int] = vst[0] as Array[int]
			var use_vidx: bool = budget_idx is Dictionary
			var gs_vis_src_a: Array = pre_gs_visitors as Array if pre_gs_visitors is Array else _gs_visitors_cached(db, auc, budget_idx)
			var vis_passes: Array = [[gs_vis_src_a, false]]
			if use_vidx:
				var sl_a: Array = _FastHelpers.gs_vis_slice_for_tier(_FastHelpers.ensure_gs_vis_idx(budget_idx as Dictionary, gs_vis_src_a, reserve_arr), art_tier, true)
				vis_passes = [[sl_a[0], false], [sl_a[1], true]]
			var sect_cap_a: int = _FastHelpers.max_sect_cap(sect_budgets_rem, consignor_sect_id) if use_vidx else 0
			var vis_aff: Array = []
			var gift_aff: Array = []
			var allow_gift_t4: bool = art_tier >= 4
			for vp in vis_passes:
				var is_eld_pass: bool = bool(vp[1])
				if is_eld_pass and sect_cap_a <= 0:
					break
				for raw_ve in vp[0] as Array:
					var eff_floor_a: int = maxi(reserve, int(vst[1]))
					var npc_t4: Dictionary
					var nid_t4: String
					var cm_t4: int
					var se_t4: int = 0
					var nr_t4: int
					if use_vidx:
						var ve: Dictionary = raw_ve as Dictionary
						cm_t4 = int(ve["cash_max"])
						if (cm_t4 + sect_cap_a if is_eld_pass else cm_t4) < eff_floor_a:
							break
						nid_t4 = str(ve["nid"])
						if (has_consignor and nid_t4 == consignor_id) or seen_art_fins.has(nid_t4):
							continue
						if bool(vst[3]) and nid_t4 > str(vst[4]):
							seen_art_fins[nid_t4] = true
							continue
						if bool(ve["is_elder"]):
							var ve_sid: String = str(ve["sect_id"])
							if ve_sid != "" and ve_sid != consignor_sect_id:
								se_t4 = maxi(0, int(sect_budgets_rem.get(ve_sid, 0)))
						if is_eld_pass and cm_t4 + se_t4 < eff_floor_a:
							continue
						seen_art_fins[nid_t4] = true; npc_t4 = ve["npc"] as Dictionary; nr_t4 = int(ve["realm"])
					else:
						npc_t4 = raw_ve as Dictionary; nid_t4 = str(npc_t4.id)
						if (has_consignor and nid_t4 == consignor_id) or seen_art_fins.has(nid_t4):
							continue
						seen_art_fins[nid_t4] = true
						cm_t4 = _MarketEval.npc_cash_max(gd, db, npc_t4, reserve_arr)
						se_t4 = _Pool.sect_support_est_of(gd, db, npc_t4, true, consignor_sect_id, sect_budgets_rem)
						if cm_t4 + se_t4 < eff_floor_a or (bool(vst[3]) and nid_t4 > str(vst[4])):
							continue
						nr_t4 = int(npc_t4.get("realm_index", 0))
					if nr_t4 >= art_tier: vis_aff.append([npc_t4, nid_t4, cm_t4, se_t4, nr_t4])
					elif allow_gift_t4: gift_aff.append([npc_t4, nid_t4, cm_t4, se_t4, nr_t4])
			var v_app_a: float = float(v_app)
			var upg_delta_a: float = maxf(0.0, upgrade_cap - max_fodder_mult)
			var push_vis_fin := func(npc_v: Dictionary, nid_v: String, cm_v: int, se_v: int, g_v: float, fit_v: float, sg_v: float, ts_v: String, di_v: String, fl_v: int) -> void:
				var wtp_t4: Dictionary = _MarketEval.compute_wtp(gd, db, npc_v, item, "auction", s_abs, g_v, fit_v, consignor_id, false, v_app, item_tags, npc_tags_cache, npc_combat_cache, builds, fl_v)
				var vn_t4: int = int(wtp_t4.get("v_npc", 0))
				var ss_t4: int = 0 if se_v <= 0 else mini(se_v, maxi(0, vn_t4 - cm_v))
				var we_t4: int = mini(vn_t4, cm_v + ss_t4)
				if we_t4 < fl_v: return
				entries.append(_make_finalist(npc_v, nid_v, we_t4, vn_t4, cm_v, ss_t4, sg_v if sg_v >= 0.0 else g_v, fit_v, false, ts_v, di_v))
				vst[1] = _FastHelpers.track_top_k_wtp(top_wtps_a, we_t4, k_max, int(vst[1]))
				if we_t4 == max_art_v: _EvalCache.push_cap_nid(vst, nid_v, k_max)
			if not vis_aff.is_empty():
				var nat_vis: Variant = WorldSimBackendExt.auction_filter_artifact_stage1(gd, db, item, item_tags, vis_aff, vis_aff.size(), true, true, true, npc_tags_cache)
				if nat_vis is Dictionary:
					var nv: Dictionary = nat_vis as Dictionary
					var nv_idx: PackedInt32Array = nv["orig_indices"] as PackedInt32Array
					var nv_fit: PackedFloat64Array = nv["fit_raws"] as PackedFloat64Array
					var nv_tslot: PackedStringArray = nv["target_slots"] as PackedStringArray
					var nv_need: PackedByteArray = nv["needs_gd_slot"] as PackedByteArray
					var nv_disp: PackedStringArray = nv.get("displaced_ids", PackedStringArray()) as PackedStringArray
					for vi in nv_idx.size():
						var vr: Array = vis_aff[nv_idx[vi]] as Array
						var nid_v: String = str(vr[1]); var cm_v: int = int(vr[2]); var se_v: int = int(vr[3])
						var fl_v: int = maxi(reserve, int(vst[1]))
						if cm_v + se_v < fl_v or (bool(vst[3]) and nid_v > str(vst[4])): continue
						var fit_v: float = nv_fit[vi]
						var ev_v: Variant = eval_cache.get("%s|%s" % [nid_v, item_id]) if has_eval_cache else null
						var g_v: float = float((ev_v as Dictionary).get("g_eval", 0.0)) if ev_v is Dictionary else clampf(fit_v * 0.50, 0.0, 0.70)
						if g_v <= 0.0 or fit_v < 0.0: continue
						var u_hi_v: float = (1.0 + eval_half) * g_v / (g_v + eval_half)
						if maxi(1, int(floor(v_app_a * minf(upgrade_cap, max_fodder_mult + upg_delta_a * u_hi_v)))) < fl_v: continue
						var npc_v: Dictionary = vr[0] as Dictionary; var ts_v: String = nv_tslot[vi]; var di_v: String = nv_disp[vi] if vi < nv_disp.size() else ""
						if nv_need[vi] != 0:
							var sr_v: Dictionary = _MarketEval.pick_artifact_slot_target(gd, db, npc_v, item, builds, npc_combat_cache)
							if not bool(sr_v.ok): continue
							ts_v = str(sr_v.target_slot); di_v = str(sr_v.displaced_id)
						push_vis_fin.call(npc_v, nid_v, cm_v, se_v, g_v, fit_v, -1.0, ts_v, di_v, fl_v)
				else:
					for vr_fb in vis_aff:
						var fr: Array = vr_fb as Array
						var nid_fb: String = str(fr[1]); var cm_fb: int = int(fr[2]); var se_fb: int = int(fr[3])
						var fl_fb: int = maxi(reserve, int(vst[1]))
						if cm_fb + se_fb < fl_fb or (bool(vst[3]) and nid_fb > str(vst[4])): continue
						var npc_fb: Dictionary = fr[0] as Dictionary
						var s1_fb: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc_fb, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
						if not bool(s1_fb.get("eligible", false)): continue
						var fit_fb: float = float(s1_fb.get("fit_raw", 0.0))
						var ev_fb: Variant = eval_cache.get("%s|%s" % [nid_fb, item_id]) if has_eval_cache else null
						var g_fb: float = float((ev_fb as Dictionary).get("g_eval", 0.0)) if ev_fb is Dictionary else clampf(fit_fb * 0.50, 0.0, 0.70)
						if g_fb <= 0.0 or fit_fb < 0.0: continue
						push_vis_fin.call(npc_fb, nid_fb, cm_fb, se_fb, g_fb, fit_fb, -1.0, str(s1_fb.get("target_slot", "")), str(s1_fb.get("displaced_id", "")), fl_fb)
			for gr in gift_aff:
				var ga: Array = gr as Array
				var nid_g: String = str(ga[1]); var cm_g: int = int(ga[2]); var se_g: int = int(ga[3])
				var fl_g: int = maxi(reserve, int(vst[1]))
				if cm_g + se_g < fl_g or (bool(vst[3]) and nid_g > str(vst[4])): continue
				var npc_g: Dictionary = ga[0] as Dictionary
				var fit_g: float = _MarketEval.stage1_artifact_fit_raw(gd, db, npc_g, item, item_tags, item_named_t4, item_set_t4, item_id, npc_tags_cache, npc_combat_cache)
				var g_g: float = _MarketEval.sect_treasury_gift_g_eval(gd, db, npc_g, item, fit_g, true, consignor_sect_id)
				if g_g <= 0.0: continue
				push_vis_fin.call(npc_g, nid_g, cm_g, se_g, g_g, fit_g, 0.0, "", "", fl_g)
	else:
		if not non_upgrade_can_pass and Market.is_npc_trade_banned(item):
			return []
		var bnd: Dictionary = _EvalCache.lot_g_eval_bounds(
			gd, item, kind, is_prov_clamped, is_max_uses, v_app,
			fodder_base, max_fodder_mult, upgrade_cap, eval_half, prov_cap, max_possible_v_npc
		)
		var lot_max_v_npc: int = int(bnd["lot_max_v_npc"])
		if lot_max_v_npc < reserve:
			return []
		var v_base_hi: int = int(bnd["v_base_hi"])
		var disc_min_r: int = int(bnd["disc_min_r"])
		var disc_max_r: int = int(bnd["disc_max_r"])
		var accept_refiner: bool = bool(bnd["accept_refiner"])
		var pb_v_by_realm: PackedInt32Array = bnd["pb_v_by_realm"] as PackedInt32Array
		var d_id: String = ""
		var d_realm_min: int = 0
		var d_skill_min: int = 0
		var bp_tpl: String = ""
		var bp_req_lv: int = 0
		var bp_req_t: int = 0
		var tp_pat_key: String = ""
		var tp_min_r: int = 0
		var tp_min_l: int = 0
		var cp_tier: int = 0
		var cp_tech_id: String = ""
		var pb_tier: int = 0
		var pill_tpl: String = ""
		var pill_max_u: int = 0
		var tr_tpl: String = ""
		var tr_max_u: int = 0
		var egg_realm: int = 0
		var brood_tier: int = 0
		if not non_upgrade_can_pass:
			match kind:
				"diagram_manual":
					d_id = str(item.get("diagram_id", ""))
					var d_rec: Dictionary = _MarketEval._diagram_record_of(gd, d_id)
					if d_rec.is_empty():
						return []
					d_realm_min = int(d_rec.get("realm_min", 0))
					d_skill_min = int(d_rec.get("skill_min", 0))
				"artifact_blueprint":
					bp_tpl = str(item.get("template", ""))
					var ref_cfg: Dictionary = (
						gd.file("crafting_refining")
						if (gd.registry != null and gd.registry.has_file("crafting_refining"))
						else {}
					)
					var min_lvs: Array = (
						ref_cfg.get("blueprint_min_level", [0, 1, 3, 5]) as Array
						if ref_cfg.get("blueprint_min_level", null) is Array
						else [0, 1, 3, 5]
					)
					var min_ts: Array = (
						ref_cfg.get("blueprint_min_tier", [0, 0, 1, 2]) as Array
						if ref_cfg.get("blueprint_min_tier", null) is Array
						else [0, 0, 1, 2]
					)
					var bp_g: int = int(item.get("grade", 0))
					bp_req_lv = (
						int(min_lvs[clampi(bp_g, 0, maxi(0, min_lvs.size() - 1))]) if not min_lvs.is_empty() else 0
					)
					bp_req_t = int(min_ts[clampi(bp_g, 0, maxi(0, min_ts.size() - 1))]) if not min_ts.is_empty() else 0
				"talisman_pattern":
					var tid_p: String = str(item.get("template_id", item.get("template", "")))
					var is_pb_p: bool = bool(item.get("is_phu_bao_pattern", false))
					var th_p: int = int(item.get("tier_hint", 2))
					tp_pat_key = tid_p if tid_p != "" else ("phu_bao_t%d" % th_p if is_pb_p else "")
					var t_cfg: Dictionary = (
						gd.file("crafting_talismans")
						if (gd.registry != null and gd.registry.has_file("crafting_talismans"))
						else {}
					)
					if is_pb_p:
						var ml_arr: Array = (
							t_cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]) as Array
							if t_cfg.get("min_level_by_tier", null) is Array
							else [0, 2, 4, 6, 8]
						)
						var ml_t: int = (
							int(ml_arr[clampi(th_p, 0, maxi(0, ml_arr.size() - 1))]) if not ml_arr.is_empty() else 4
						)
						var pb_cfg: Dictionary = (
							t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
						)
						tp_min_r = maxi(int(pb_cfg.get("min_realm", 2)), th_p)
						tp_min_l = maxi(int(pb_cfg.get("min_level", 5)), ml_t)
					else:
						var tdef_p: Dictionary = Talismans.def_of(gd, tid_p)
						if tdef_p.is_empty():
							return []
						tp_min_l = int(tdef_p.get("min_level", 0))
				"cong_phap":
					cp_tier = int(item.get("tier", 0))
					cp_tech_id = str(item.get("tech_id", ""))
				"talisman":
					if not bool(item.get("is_phu_bao", false)) or int(item.get("charges", 0)) <= 0:
						return []
					pb_tier = int(item.get("tier", 0))
				"pill":
					if not is_max_uses:
						return []
					pill_tpl = str(item.get("template", ""))
					var eff_p: Variant = gd.recipe(pill_tpl).get("effect", null)
					pill_max_u = int((eff_p as Dictionary).get("max_uses", 0)) if eff_p is Dictionary else 0
					if pill_max_u <= 0:
						return []
				"treasure":
					tr_tpl = str(item.get("template", ""))
					var tr_def: Dictionary = gd.treasure(tr_tpl)
					var tr_eff: Variant = tr_def.get("effect", null)
					if tr_eff is Dictionary and (tr_eff as Dictionary).has("max_uses"):
						tr_max_u = int((tr_eff as Dictionary).get("max_uses", 0))
				"beast_egg":
					egg_realm = int(item.get("realm_index", 0))
				"insect_brood":
					brood_tier = int(item.get("tier", 0))

		var is_diag_fast: bool = kind == "diagram_manual" and not non_upgrade_can_pass
		var affordable: Array = []
		if use_bidx:
			var vis_idx_b: Variant = (
				_FastHelpers.ensure_gs_vis_idx(
					budget_idx as Dictionary, _gs_visitors_cached(db, auc, budget_idx), reserve_arr
				)
				if (is_gs and not is_prov_clamped)
				else null
			)
			affordable = _FastHelpers.build_affordable_bidx_sorted(
				budget_idx as Dictionary,
				vis_idx_b,
				reserve,
				lot_max_v_npc,
				k_max,
				is_gs,
				is_prov_clamped,
				consignor_id,
				consignor_sect_id,
				sect_budgets_rem,
				not is_diag_fast
			)
		else:
			for npc in pool:
				var nid_a: String = str(npc.id)
				if consignor_id != "" and nid_a == consignor_id:
					continue
				var cm_a: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var se_a: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
				if cm_a + se_a >= reserve:
					affordable.append([npc, nid_a, cm_a, se_a, int(npc.get("realm_index", 0))])
			if is_gs and not is_prov_clamped:
				var seen_aff: Dictionary = {}
				for row_a in affordable:
					seen_aff[str(row_a[1])] = true
				var gs_vis_na: Array = pre_gs_visitors as Array if pre_gs_visitors is Array else _gs_visitors_cached(db, auc, budget_idx)
				for npc_ht in gs_vis_na:
					var nid_ht: String = str(npc_ht.id)
					if (consignor_id != "" and nid_ht == consignor_id) or seen_aff.has(nid_ht):
						continue
					var cm_ht: int = _MarketEval.npc_cash_max(gd, db, npc_ht, reserve_arr)
					var se_ht: int = _Pool.sect_support_est_of(gd, db, npc_ht, true, consignor_sect_id, sect_budgets_rem)
					if cm_ht + se_ht >= reserve:
						seen_aff[nid_ht] = true
						affordable.append([npc_ht, nid_ht, cm_ht, se_ht, int(npc_ht.get("realm_index", 0))])

		var diag_id_all: String = d_id if d_id != "" else (str(item.get("diagram_id", "")) if kind == "diagram_manual" else "")
		var diag_ge: Dictionary = WorldSimBackendExt.build_diag_geval_map(gd, db, builds, diag_id_all, affordable) if diag_id_all != "" else {}
		if is_diag_fast:
			var nat_diag: Variant = WorldSimBackendExt.auction_filter_non_artifact_bidders(
				gd, db, kind, item, affordable, use_bidx and not is_diag_fast, k_max, reserve, v_app, lot_max_v_npc, v_base_hi,
				fodder_base, collector_bonus, upgrade_cap, eval_half, prov_cap, is_prov_clamped, is_max_uses,
				non_upgrade_can_pass, accept_refiner, consignor_sect_id, disc_min_r, disc_max_r, pb_v_by_realm,
				item_tags, npc_tags_cache, is_gs, true, diag_ge
			)
			var top_wtps: Array[int] = []
			var kth_wtp: int = -1
			if nat_diag is Dictionary:
				var nd: Dictionary = nat_diag as Dictionary
				if not bool(nd.get("partial", false)):
					return nd["entries"] as Array
				var nd_entries: Array = nd["entries"] as Array
				if not nd_entries.is_empty():
					entries.append_array(nd_entries)
					for ne_v in nd_entries: top_wtps.append(int((ne_v as Dictionary).wtp_eff))
					if top_wtps.size() > 1: top_wtps.sort()
					kth_wtp = int(nd.get("kth_wtp", -1))
				var ng_idx: PackedInt32Array = nd["needs_gd_indices"] as PackedInt32Array
				var ng_fit: PackedFloat64Array = nd["needs_gd_fit_raw"] as PackedFloat64Array
				var ng_uwtp: PackedInt64Array = nd["needs_gd_upper_wtp"] as PackedInt64Array
				for ni in ng_idx.size():
					if kth_wtp >= 0 and (int(ng_uwtp[ni]) < kth_wtp or kth_wtp >= lot_max_v_npc): break
					var dr: Array = affordable[ng_idx[ni]] as Array
					var dfit: float = ng_fit[ni]
					var dg: float = _MarketEval.eval_stage2b(gd, db, dr[0] as Dictionary, item, dfit, builds, npc_combat_cache)
					WorldSimBackendExt.record_diag_geval(gd, db, builds, diag_id_all, dr[0] as Dictionary, str(dr[1]), dg)
					if dg <= 0.0 or dfit < 0.0: continue
					var dwe: int = push_wtp.call(dr[0] as Dictionary, str(dr[1]), int(dr[2]), int(dr[3]), dg, dfit, false, "", "", -1.0, kth_wtp)
					if dwe >= reserve: kth_wtp = _FastHelpers.track_top_k_wtp(top_wtps, dwe, k_max, kth_wtp)
			else:
				var diag_cands: Array = []
				for row in affordable:
					var npc: Dictionary = row[0] as Dictionary
					if int(row[4]) < d_realm_min or _MarketEval._skill_level(npc, "tran_phap") < d_skill_min or _MarketEval._npc_knows_diagram(npc, d_id): continue
					var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
					if bool(s1.get("eligible", false)):
						diag_cands.append({"npc": npc, "nid": str(row[1]), "cash_max": int(row[2]), "s_est": int(row[3]), "fit_raw": float(s1.get("fit_raw", 0.0)), "upper_wtp": mini(lot_max_v_npc, int(row[2]) + int(row[3]))})
				diag_cands.sort_custom(
					func(a: Dictionary, b: Dictionary) -> bool:
						var ua: int = int(a.upper_wtp); var ub: int = int(b.upper_wtp)
						return ua > ub if ua != ub else str(a.nid) < str(b.nid)
				)
				for dc in diag_cands:
					if kth_wtp >= 0 and (int(dc.upper_wtp) < kth_wtp or kth_wtp >= lot_max_v_npc): break
					var fit_raw: float = float(dc.fit_raw)
					var g_eval: float = _MarketEval.eval_stage2b(gd, db, dc.npc as Dictionary, item, fit_raw, builds, npc_combat_cache)
					WorldSimBackendExt.record_diag_geval(gd, db, builds, diag_id_all, dc.npc as Dictionary, str(dc.nid), g_eval)
					if g_eval <= 0.0 or fit_raw < 0.0: continue
					var wtp_eff: int = push_wtp.call(dc.npc as Dictionary, str(dc.nid), int(dc.cash_max), int(dc.s_est), g_eval, fit_raw, false, "", "", -1.0, kth_wtp)
					if wtp_eff >= reserve: kth_wtp = _FastHelpers.track_top_k_wtp(top_wtps, wtp_eff, k_max, kth_wtp)
		else:
			var nat_res: Variant = WorldSimBackendExt.auction_filter_non_artifact_bidders(
				gd, db, kind, item, affordable, use_bidx, k_max, reserve, v_app, lot_max_v_npc, v_base_hi,
				fodder_base, collector_bonus, upgrade_cap, eval_half, prov_cap, is_prov_clamped, is_max_uses,
				non_upgrade_can_pass, accept_refiner, consignor_sect_id, disc_min_r, disc_max_r, pb_v_by_realm,
				item_tags, npc_tags_cache, is_gs, true, diag_ge
			)
			var do_bnb: bool = affordable.size() > k_max
			var v_app_f: float = float(v_app)
			var upg_delta: float = maxf(0.0, upgrade_cap - max_fodder_mult)
			var nat_partial: bool = false
			if nat_res is Dictionary:
				var nr: Dictionary = nat_res as Dictionary
				if not bool(nr.get("partial", false)):
					return nr["entries"] as Array
				nat_partial = true
				var nr_entries: Array = nr["entries"] as Array
				entries.append_array(nr_entries)
				var top_wtps_d: Array[int] = []
				var kth_wtp_d: int = int(nr.get("kth_wtp", -1))
				for ne_v in nr_entries: top_wtps_d.append(int((ne_v as Dictionary).wtp_eff))
				if top_wtps_d.size() > 1: top_wtps_d.sort()
				var ng_idx_d: PackedInt32Array = nr["needs_gd_indices"] as PackedInt32Array
				var ng_fit_d: PackedFloat64Array = nr["needs_gd_fit_raw"] as PackedFloat64Array
				var ng_uwtp_d: PackedInt64Array = nr["needs_gd_upper_wtp"] as PackedInt64Array
				for ndi in ng_idx_d.size():
					if do_bnb and kth_wtp_d >= 0 and (int(ng_uwtp_d[ndi]) < kth_wtp_d or kth_wtp_d >= lot_max_v_npc): break
					var dr_d: Array = affordable[ng_idx_d[ndi]] as Array
					var dfit_d: float = ng_fit_d[ndi]
					var dg_d: float = _MarketEval.eval_stage2b(gd, db, dr_d[0] as Dictionary, item, dfit_d, builds, npc_combat_cache)
					if diag_id_all != "": WorldSimBackendExt.record_diag_geval(gd, db, builds, diag_id_all, dr_d[0] as Dictionary, str(dr_d[1]), dg_d)
					var is_upg_d: bool = dg_d > 0.0 and dfit_d >= 0.0
					var eff_min_d: int = maxi(reserve, kth_wtp_d)
					if not is_upg_d and (not non_upgrade_can_pass or int(dr_d[2]) < eff_min_d): continue
					if is_upg_d and not is_prov_clamped:
						var u_hi_d: float = (1.0 + eval_half) * dg_d / (dg_d + eval_half)
						if maxi(1, int(floor(v_app_f * minf(upgrade_cap, max_fodder_mult + upg_delta * u_hi_d)))) < eff_min_d: continue
					var dwe_d: int = push_wtp.call(dr_d[0] as Dictionary, str(dr_d[1]), int(dr_d[2]), int(dr_d[3]), dg_d, dfit_d, false, "", "", -1.0, kth_wtp_d)
					if do_bnb and dwe_d >= eff_min_d: kth_wtp_d = _FastHelpers.track_top_k_wtp(top_wtps_d, dwe_d, k_max, kth_wtp_d)
			if not nat_partial and do_bnb and not use_bidx:
				affordable.sort_custom(
					func(a: Array, b: Array) -> bool:
						var ua: int = mini(lot_max_v_npc, int(a[2]) + int(a[3]))
						var ub: int = mini(lot_max_v_npc, int(b[2]) + int(b[3]))
						if ua != ub:
							return ua > ub
						return str(a[1]) < str(b[1])
				)
			var check_coll_skip: bool = not nat_partial and do_bnb and v_base_hi > 0 and db.is_tie_index_ready()
			var tie_ix: Dictionary = db.tie_index_view() if check_coll_skip else {}
			var ties_tbl_c: Dictionary = db.table_view("ties") if check_coll_skip else {}
			var ppl_tbl_c: Dictionary = db.table_view("people") if check_coll_skip else {}
			var has_pb_bounds: bool = not pb_v_by_realm.is_empty()
			var is_gift_kind: bool = (kind == "beast_egg" or kind == "cong_phap") and not is_prov_clamped
			var is_auto_g_kind: bool = kind == "storage" or (kind == "pill" and is_max_uses)
			var top_wtps_g: Array[int] = []
			var kth_wtp_g: int = -1
			for row in ([] if nat_partial else affordable):
				var cash_max: int = int(row[2])
				var s_est: int = int(row[3])
				var npc_r: int = int(row[4])
				var upper_wtp_g: int = mini(lot_max_v_npc, cash_max + s_est) if do_bnb else 0
				if do_bnb and kth_wtp_g >= 0:
					if upper_wtp_g < kth_wtp_g or kth_wtp_g >= lot_max_v_npc:
						break
					if has_pb_bounds and kth_wtp_g > pb_v_by_realm[clampi(npc_r, 0, 5)]:
						continue
				var npc: Dictionary = row[0] as Dictionary
				var nid: String = row[1] as String if row[1] is String else str(row[1])
				if (
					check_coll_skip
					and kth_wtp_g >= v_base_hi
					and (kth_wtp_g > v_base_hi or upper_wtp_g >= lot_max_v_npc)
					and not _EvalCache.has_collector_or_refiner_fast(npc, accept_refiner)
					and not _EvalCache.has_eligible_disciple_fast(db, nid, tie_ix, ties_tbl_c, ppl_tbl_c, disc_min_r, disc_max_r, _MarketEval._ensure_npc_cache_entry(npc_combat_cache, nid))
				):
					continue
				if not non_upgrade_can_pass:
					match kind:
						"diagram_manual":
							if (
								npc_r < d_realm_min
								or _MarketEval._skill_level(npc, "tran_phap") < d_skill_min
								or _MarketEval._npc_knows_diagram(npc, d_id)
							):
								continue
						"artifact_blueprint":
							if bp_req_t > npc_r + 1 or _MarketEval._skill_level(npc, "luyen_khi") < bp_req_lv:
								continue
							if bp_tpl != "":
								var kbp_v: Variant = npc.get("known_blueprints")
								if kbp_v is Array and (kbp_v as Array).has(bp_tpl):
									continue
						"talisman_pattern":
							if npc_r < tp_min_r or _MarketEval._skill_level(npc, "phu_luc") < tp_min_l:
								continue
							if tp_pat_key != "":
								var ktp_v: Variant = npc.get("known_talisman_patterns")
								if ktp_v is Array and (ktp_v as Array).has(tp_pat_key):
									continue
						"cong_phap":
							if (
								not (not is_prov_clamped and _Pool._is_elder_rank(npc.get("sect_rank", "")))
							):
								if cp_tier > npc_r + 1:
									continue
								if cp_tech_id != "":
									var tech_v: Variant = npc.get("techniques")
									if tech_v is Dictionary and (tech_v as Dictionary).has(cp_tech_id):
										continue
						"talisman":
							if pb_tier < npc_r or pb_tier > npc_r + 2:
								continue
						"pill":
							var pu_v: Variant = npc.get("pill_uses")
							if pu_v is Dictionary and int((pu_v as Dictionary).get(pill_tpl, 0)) >= pill_max_u:
								continue
						"treasure":
							if tr_max_u > 0:
								var tpu_v: Variant = npc.get("pill_uses")
								if tpu_v is Dictionary and int((tpu_v as Dictionary).get(tr_tpl, 0)) >= tr_max_u:
									continue
						"beast_egg":
							if (
								egg_realm > npc_r
								and not (is_gs and not is_prov_clamped and _Pool._is_elder_rank(npc.get("sect_rank", "")))
							):
								continue
						"insect_brood":
							if brood_tier > npc_r:
								continue
				var s1: Dictionary = _MarketEval.stage1_usability_and_fit(
					gd, db, npc, item, builds, item_tags, not non_upgrade_can_pass, npc_tags_cache, npc_combat_cache
				)
				var is_elig: bool = bool(s1.get("eligible", false))
				var fit_raw: float = float(s1.get("fit_raw", 0.0))
				var g_eval: float = 0.0
				if is_elig:
					if s1.has("companion_g_eval"):
						g_eval = float(s1.get("companion_g_eval", 0.0))
					elif is_auto_g_kind:
						g_eval = 0.65
					else:
						g_eval = _MarketEval.eval_stage2b(gd, db, npc, item, fit_raw, builds, npc_combat_cache)
						if diag_id_all != "": WorldSimBackendExt.record_diag_geval(gd, db, builds, diag_id_all, npc, nid, g_eval)
				if is_gift_kind and (not is_elig or g_eval <= 0.0 or fit_raw < 0.0):
					var g_gift_2b: float = _MarketEval.sect_treasury_gift_g_eval(
						gd, db, npc, item, fit_raw, is_gs, consignor_sect_id
					)
					if g_gift_2b > 0.0:
						g_eval = g_gift_2b
						fit_raw = maxf(0.0, fit_raw)
						is_elig = true
				if not is_elig and not non_upgrade_can_pass:
					continue
				var is_upg_2b: bool = g_eval > 0.0 and fit_raw >= 0.0
				var eff_min_2b: int = maxi(reserve, kth_wtp_g)
				if not is_upg_2b and (not non_upgrade_can_pass or cash_max < eff_min_2b):
					continue
				if is_upg_2b and not is_prov_clamped:
					var u_hi: float = (1.0 + eval_half) * g_eval / (g_eval + eval_half)
					if maxi(1, int(floor(v_app_f * minf(upgrade_cap, max_fodder_mult + upg_delta * u_hi)))) < eff_min_2b:
						continue
				var wtp_eff_g: int = push_wtp.call(
					npc, nid, cash_max, s_est, g_eval, fit_raw, false, "", "", -1.0, kth_wtp_g
				)
				if do_bnb and wtp_eff_g >= eff_min_2b:
					kth_wtp_g = _FastHelpers.track_top_k_wtp(top_wtps_g, wtp_eff_g, k_max, kth_wtp_g)

	entries.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.wtp_eff) != int(b.wtp_eff):
				return int(a.wtp_eff) > int(b.wtp_eff)
			if int(a.v_npc) != int(b.v_npc):
				return int(a.v_npc) > int(b.v_npc)
			return str(a.npc_id) < str(b.npc_id)
	)
	return entries.slice(0, k_max) if entries.size() > k_max else entries


# --- Auction Creation & Lot Pool Assembly -----------------------------------------


static func _make_lot_rec(
	lot_seq: int,
	item_id: String,
	consignor_id: String,
	consignor_sect_id: String,
	source: String,
	v_app: int,
	reserve: int
) -> Dictionary:
	return {
		"lot_id": "lot_%d" % lot_seq,
		"item_id": item_id,
		"consignor_id": consignor_id,
		"consignor_sect_id": consignor_sect_id,
		"source": source,
		"v_appraised": v_app,
		"reserve": reserve,
		"listing_fee": 0,
		"reserved_listing_fee": 0,
		"hammer": 0,
		"winner_id": "",
		"status": "pending",
	}


static func _is_npc_surplus_lot(gd: GameData, npc: Dictionary, npc_realm_i: int, it_d: Dictionary) -> bool:
	var it_kind: String = str(it_d.get("kind", ""))
	if (
		it_kind == "herb"
		or it_kind == "material"
		or str(it_d.get("sect_owner_id", "")) != ""
		or bool(it_d.get("bound", false))
		or bool(it_d.get("reserved", false))
		or bool(it_d.get("consigned", false))
		or bool(it_d.get("shelf_protected", false))
		or not _MarketAppraisal.is_non_fungible(gd, it_d)
		or (it_kind == "artifact" and _MarketPavilion.is_t2_low_grade_junk(gd, it_d))
		or (it_kind == "pill" and _MarketAppraisal.is_permanent_max_uses_pill(gd, it_d))
	):
		return false
	return (
		_MarketEval.element_match(gd, npc, it_d) < 0.0
		or (it_kind == "artifact" and int(it_d.get("tier", 0)) > npc_realm_i)
	)


## Bidding/mirror helper `create_announced_auction` for [MarketAuctions].
static func create_announced_auction(
	gd: GameData,
	db: WorldDB,
	place: Dictionary,
	announce_s: int,
	fire_s: int,
	spy: int,
	game_seed: int,
	_builds: BuildGenerator,
	pool_ctx: Variant = null
) -> String:
	var place_id: String = str(place.get("id", ""))
	var pkind: String = str(place.get("kind", ""))
	var is_gs: bool = pkind == "great_seat"
	var gv: Dictionary = MarketAuctions.grand_venue_for_place(gd, place)
	var gv_specs: Array[String] = []
	for raw_c in Array(gv.get("specialty_categories", [])):
		var cs: String = str(raw_c).strip_edges()
		if cs != "" and not gv_specs.has(cs): gv_specs.append(cs)
	var sealed_scr: bool = (
		not gv.is_empty()
		and (bool(gv.get("flagship", false)) or str(gv.get("co_host_sect", "")) == "thien_bao")
	)
	var region_id: String = str(place.get("region_id", ""))
	var m_id: String = WorldEconomy.market_of_region(db, db.peek_record("regions", region_id)) if region_id != "" else ""
	var mkt_sect_id: String = "" if m_id == "" else str(db.peek_record(WorldEconomy.TABLE, m_id).get("sect_id", ""))
	var holder_sid: String = ""
	for pk in ["holder", "sect_id"]:
		var h_cand: String = str(place.get(pk, ""))
		if h_cand != "" and str(db.peek_record("sects", h_cand).get("status", "")) == "active":
			holder_sid = h_cand; break
	var auc: Dictionary = {
		"place_id": place_id, "place_name": str(place.get("name", place_id)), "place_kind": pkind,
		"is_great_seat": is_gs, "region_id": region_id, "market_sect_id": mkt_sect_id, "holder_sect_id": holder_sid,
		"grand_venue_id": int(gv.get("place_id", -1)) if not gv.is_empty() else -1,
		"specialty_categories": gv_specs, "sealed_screen": sealed_scr, "status": "announced",
		"announce_season": announce_s, "fire_season": fire_s, "year": int(fire_s / spy), "season": fire_s % spy,
		"lots": [], "eval_cache": {}, "resolved_lots": [], "live_state": {}, "_next_lot_seq": 0,
	}
	var auc_id: String = db.add(_Pool.TABLE, auc)
	_Pool.register_active_auction(db, auc_id, place_id, fire_s)
	var cfg: Dictionary = _Pool.config(gd)
	var min_lots: int = maxi(1, int(cfg.get("min_lots", 4)))
	var arng := RandomNumberGenerator.new()
	arng.seed = RngUtils.stable_hash("mkt_auc_lots:%d:%s:%d" % [game_seed, place_id, fire_s])
	var target_lots: int = arng.randi_range(min_lots, maxi(min_lots, int(cfg.get("max_lots", 8))))
	var era_auc_mult: float = DynamicAgesEngine.active_modifier(db, "auction_mult", gd)
	if not is_equal_approx(era_auc_mult, 1.0):
		target_lots = maxi(1, roundi(float(target_lots) * era_auc_mult))
	var lots: Array = []
	var lot_seq: int = 0
	var auc_owner_id: String = _Pool.auction_owner(auc_id)
	var house_res_mult: float = float(cfg.get("house_reserve_mult", 0.90))
	var vault_res_mult: float = float(cfg.get("house_reserve_mult", 1.15))
	var npc_res_mult: float = float(cfg.get("npc_reserve_mult", 0.90))
	var ix_ready: bool = db.is_owner_index_ready()
	var owner_ix: Dictionary = db.owner_index_view() if ix_ready else {}
	var items_tbl: Dictionary = db.table_view("items") if ix_ready else {}
	var ord_map: Dictionary = db.item_order_view() if ix_ready else {}

	# (a) Vault carryover (up to 2; returning unsold lots receive a lower retry reserve).
	var vault_has_any: bool = not ix_ready
	if ix_ready:
		var v_bkt: Variant = owner_ix.get(_MarketPavilion.vault_owner(place_id), null)
		vault_has_any = v_bkt is Dictionary and not (v_bkt as Dictionary).is_empty()
	if vault_has_any:
		for vit in _MarketPavilion.vault_items_fifo(db, place_id):
			if lots.size() >= mini(2, target_lots):
				break
			if (
				_MarketPavilion.is_t2_low_grade_junk(gd, vit)
				or str(vit.get("sect_owner_id", "")) != ""
				or (_MarketAppraisal.is_permanent_max_uses_pill(gd, vit) and not is_gs)
			):
				continue
			var v_app: int = _MarketAppraisal.v_appraised(gd, vit)
			var unsold_cnt: int = int(vit.get("auction_unsold_count", 0))
			var v_res: int = (
				MarketAuctions.returning_lot_reserve_of(gd, v_app, unsold_cnt)
				if unsold_cnt >= 1
				else maxi(1, int(ceil(vault_res_mult * float(maxi(1, v_app)) - 1e-6)))
			)
			db.set_owner(vit, auc_owner_id)
			vit["consigned"] = true; vit["consignor_id"] = ""; vit["consigned_auction_id"] = auc_id
			lot_seq += 1
			var v_lot: Dictionary = _make_lot_rec(lot_seq, str(vit.id), "", "", "vault_carryover", v_app, v_res)
			if unsold_cnt >= 1:
				v_lot["returning_unsold"] = true; v_lot["unsold_count"] = unsold_cnt
			lots.append(v_lot)

	# (b) Regional NPC surplus consignments (up to 2).
	var items: ItemFactory = (
		(pool_ctx as Dictionary)["_item_factory"] as ItemFactory
		if (pool_ctx is Dictionary and (pool_ctx as Dictionary).get("_item_factory", null) is ItemFactory)
		else ItemFactory.new(gd)
	)
	var npc_cap: int = mini(lots.size() + 2, target_lots - 1)
	if lots.size() < npc_cap:
		for npc_v in _Pool.top_k_npcs_for_auction(db, auc, pool_ctx, 48):
			if lots.size() >= npc_cap:
				break
			var npc: Dictionary = npc_v as Dictionary
			var nid: String = str(npc.id)
			var eq_v: Variant = npc.get("equipped", null)
			var has_eq: bool = eq_v is Array and not (eq_v as Array).is_empty()
			var eq_arr: Array = eq_v as Array if has_eq else []
			var nat_id: String = str(npc.get("natal_item_id", npc.get("nurtured_id", "")))
			var npc_realm_i: int = int(npc.get("realm_index", 0))
			var chosen_it: Dictionary = {}
			var need_fallback: bool = not ix_ready
			if ix_ready:
				var omap_v: Variant = owner_ix.get(nid, null)
				if not (omap_v is Dictionary) or (omap_v as Dictionary).is_empty():
					continue
				var best_ord: int = 2147483647
				for k_iid in omap_v as Dictionary:
					if (has_eq and eq_arr.has(k_iid)) or k_iid == nat_id:
						continue
					var it_v: Variant = items_tbl.get(k_iid, null)
					if not (it_v is Dictionary) or str((it_v as Dictionary).get("owner_id", "")) != nid:
						need_fallback = true
						break
					if _is_npc_surplus_lot(gd, npc, npc_realm_i, it_v as Dictionary):
						var o_val: int = int(ord_map.get(k_iid, 0))
						if chosen_it.is_empty() or o_val < best_ord:
							chosen_it = it_v as Dictionary
							best_ord = o_val
			if need_fallback:
				chosen_it = {}
				for it in db.items_of(nid):
					var iid: String = str(it.get("id", ""))
					if (
						iid != ""
						and (not has_eq or not eq_arr.has(iid))
						and iid != nat_id
						and _is_npc_surplus_lot(gd, npc, npc_realm_i, it)
					):
						chosen_it = it
						break
			if not chosen_it.is_empty():
				var single_it: Dictionary = _MarketAppraisal.split_single_unit(db, chosen_it)
				var v_app: int = _Pool.v_appraised_fast(gd, items, single_it)
				db.set_owner(single_it, auc_owner_id)
				single_it["consigned"] = true
				single_it["consignor_id"] = nid
				single_it["consigned_auction_id"] = auc_id
				lot_seq += 1
				lots.append(
					_make_lot_rec(
						lot_seq,
						str(single_it.id),
						nid,
						str(npc.get("sect_id", "")),
						"npc",
						v_app,
						maxi(1, int(ceil(npc_res_mult * float(maxi(1, v_app)) - 1e-6)))
					)
				)

	# (c) Pavilion/sect House lots filling up to target_lots.
	var house_pools: Dictionary = _Pool.house_pool_for(gd, items)
	var add_house_lot := func(it: Dictionary) -> void:
		it["owner_id"] = auc_owner_id
		it["consigned"] = true
		it["consignor_id"] = ""
		it["consigned_auction_id"] = auc_id
		var hid: String = db.add("items", it)
		var v_app_h: int = _Pool.v_appraised_fast(gd, items, it)
		lot_seq += 1
		lots.append(
			_make_lot_rec(
				lot_seq,
				hid,
				"",
				"",
				"house",
				v_app_h,
				maxi(1, int(ceil(house_res_mult * float(maxi(1, v_app_h)) - 1e-6)))
			)
		)

	if is_gs and lots.size() < target_lots and arng.randf() < 0.65:
		var elixir: Dictionary = _Pool.spawn_house_max_uses_pill(gd, items, arng, house_pools)
		if not elixir.is_empty():
			add_house_lot.call(elixir)
	var guard: int = 0
	while lots.size() < target_lots and guard < 32:
		guard += 1
		var hit: Dictionary = WorldSimBackendExt.spawn_house_lot_cached(gd, items, arng, is_gs, gv_specs, cfg, house_pools)
		if not hit.is_empty():
			add_house_lot.call(hit)

	auc["lots"] = lots
	auc["_next_lot_seq"] = lot_seq
	return auc_id
