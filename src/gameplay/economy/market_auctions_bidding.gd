extends RefCounted
## Stage-2A/2B finalist selection, mirror-duel compilation & WorkerThreadPool precomputation,
## and announced-auction lot assembly for [MarketAuctions].

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _Pool := preload("res://src/gameplay/economy/market_auctions_pool.gd")

# --- Mirror Duel Execution & Batch Integration ------------------------------------

## Runs one deterministic mirror duel between immutable profiles [param prof_a] (current build) and
## [param prof_b] (wearing candidate item) — accepting either [FighterProfile] or [code]NativeProfile[/code] handles —
## swapping sides when [param swap_sides] is true and un-swapping the outcome back into `(A, B)` coordinates.
## Returns `[win_code ("A"/"B"/"D"), a_hp_frac, b_hp_frac]`.
static func run_mirror_duel(
	prof_a: RefCounted,
	prof_b: RefCounted,
	k: CombatConstants,
	fight_seed: int,
	swap_sides: bool
) -> Array:
	if NativeFightPack.is_native_profile(prof_a) and NativeFightPack.is_native_profile(prof_b):
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, k) if (core != null and k != null) else null
		if nk != null:
			var raw: Dictionary = FightBackend.run_native_handles(
				prof_b if swap_sides else prof_a,
				prof_a if swap_sides else prof_b,
				nk,
				fight_seed,
				Fight.Order.COIN,
				{},
				false
			)
			if raw.is_empty() or (raw.has("error") and str(raw["error"]) != ""):
				return ["D", 0.0, 0.0]
			var raw_win: int = int(NativeFightUnpack._to_winner(raw.get("winner", FightResult.Winner.DRAW)))
			var wc: String = "D"
			if swap_sides:
				if raw_win == int(FightResult.Winner.A):
					wc = "B"
				elif raw_win == int(FightResult.Winner.B):
					wc = "A"
			else:
				if raw_win == int(FightResult.Winner.B):
					wc = "B"
				elif raw_win == int(FightResult.Winner.A):
					wc = "A"
			var end_a_v: Variant = raw.get("b_end") if swap_sides else raw.get("a_end")
			var end_b_v: Variant = raw.get("a_end") if swap_sides else raw.get("b_end")
			return [wc, _end_hp_frac(end_a_v), _end_hp_frac(end_b_v)]
	var res: FightResult = FightBackend.run(
		prof_b if swap_sides else prof_a,
		prof_a if swap_sides else prof_b,
		k,
		fight_seed,
		Fight.Order.COIN,
		{},
		false
	)
	if res == null:
		return ["D", 0.0, 0.0]
	var end_a: FighterEnd = res.b_end if swap_sides else res.a_end
	var end_b: FighterEnd = res.a_end if swap_sides else res.b_end
	var win_code: String = "D"
	if swap_sides:
		if res.winner == FightResult.Winner.A:
			win_code = "B"
		elif res.winner == FightResult.Winner.B:
			win_code = "A"
	else:
		if res.winner == FightResult.Winner.B:
			win_code = "B"
		elif res.winner == FightResult.Winner.A:
			win_code = "A"
	var a_hp_frac: float = clampf(end_a.health / maxf(1.0, end_a.health_max), 0.0, 1.0)
	var b_hp_frac: float = clampf(end_b.health / maxf(1.0, end_b.health_max), 0.0, 1.0)
	return [win_code, a_hp_frac, b_hp_frac]

static func _end_hp_frac(raw_end: Variant) -> float:
	if raw_end is PackedFloat64Array:
		var ev: PackedFloat64Array = raw_end as PackedFloat64Array
		if ev.size() >= 3:
			return clampf(ev[0] / maxf(1.0, ev[2]), 0.0, 1.0)
	elif raw_end is Dictionary:
		var d: Dictionary = raw_end as Dictionary
		var hp: float = float(d.get("hp", d.get("health", 0.0)))
		var hp_max: float = float(d.get("hp_max", d.get("health_max", 0.0)))
		return clampf(hp / maxf(1.0, hp_max), 0.0, 1.0)
	return 0.0

static func _compile_bf(gd: GameData, bf: Dictionary) -> RefCounted:
	if FightBackend.get_core() != null:
		return FightBackend.compile_build_file(gd, bf, [])
	return FighterCompiler.from_build_file(bf, gd)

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
	var g_eval: float = clampf(float(wins_b - wins_a) / float(n) + 0.25 * mean_hp, -1.0, 1.0)
	return {
		"g_eval": g_eval,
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
		return {"fast": true, "tree": null}
	return {"fast": false, "tree": null}

## Builds immutable clone `A` (current build) and clone `B` (wearing [param item_id] in [param target_slot],
## replacing [param displaced_id] if any) build files and compiled `FighterProfile`s on the calling thread,
## attaching `Diagrams.panel_payload()` to `build["diagram"]` on BOTH clones (`R5-R4`).
## Uses incremental delta-compile ([method FighterCompiler.build_swap_baseline] +
## [method FighterCompiler.character_build_file_with_item_swap]) and optionally caches/reuses Clone `A`
## across multiple lots in [param baseline_cache] (`npc_id -> {baseline, build_a, prof_a}`).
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
	if gd == null or db == null or npc.is_empty() or item_id == "" or not db.has_record("items", item_id):
		return {}
	var npc_id: String = str(npc.get("id", ""))
	var mode: Dictionary = _resolve_swap_mode(sheet_fn)
	if bool(mode.fast):
		var baseline: Dictionary
		var build_a: Dictionary
		var prof_a: RefCounted
		if baseline_cache is Dictionary and npc_id != "" and (baseline_cache as Dictionary).has(npc_id):
			var cached: Dictionary = (baseline_cache as Dictionary)[npc_id] as Dictionary
			baseline = cached.baseline as Dictionary
			build_a = cached.build_a as Dictionary
			prof_a = cached.prof_a as RefCounted
		else:
			baseline = FighterCompiler.build_swap_baseline(
				npc, gd, db, mode.tree as DaoDoTree, {"for_ranking": true, "include_diagram": true}
			)
			build_a = baseline.build_a as Dictionary
			prof_a = _compile_bf(gd, build_a)
			if baseline_cache is Dictionary and npc_id != "":
				(baseline_cache as Dictionary)[npc_id] = {
					"baseline": baseline,
					"build_a": build_a,
					"prof_a": prof_a,
				}
		if prof_a == null:
			return {}
		var build_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(
			baseline, item_id, target_slot, displaced_id, {"for_ranking": true, "include_diagram": true}
		)
		var prof_b: RefCounted = _compile_bf(gd, build_b)
		if prof_b == null:
			return {}
		return {
			"build_a": build_a,
			"build_b": build_b,
			"prof_a": prof_a,
			"prof_b": prof_b,
		}

	# Custom sheet_fn fallback: still reuses Clone A when baseline_cache is supplied.
	var build_a_fb: Dictionary
	var prof_a_fb: RefCounted
	if baseline_cache is Dictionary and npc_id != "" and (baseline_cache as Dictionary).has(npc_id):
		var cfb: Dictionary = (baseline_cache as Dictionary)[npc_id] as Dictionary
		build_a_fb = cfb.build_a as Dictionary
		prof_a_fb = cfb.prof_a as RefCounted
	else:
		var clone_a := Character.from_dict(npc)
		var sh_a: StatSheet = sheet_fn.call(clone_a)
		build_a_fb = FighterCompiler.character_build_file(clone_a, gd, db, sh_a, [], {"for_ranking": true})
		var pay_a: Dictionary = Diagrams.panel_payload(gd, clone_a, sh_a)
		if not pay_a.is_empty():
			build_a_fb["diagram"] = pay_a
		prof_a_fb = _compile_bf(gd, build_a_fb)
		if baseline_cache is Dictionary and npc_id != "":
			(baseline_cache as Dictionary)[npc_id] = {"build_a": build_a_fb, "prof_a": prof_a_fb}
	if prof_a_fb == null:
		return {}
	var clone_b := Character.from_dict(npc)
	if displaced_id != "":
		clone_b.equipped.erase(displaced_id)
		clone_b.equip_slots.erase(displaced_id)
	if not clone_b.equipped.has(item_id):
		clone_b.equipped.append(item_id)
	if target_slot != "":
		clone_b.equip_slots[item_id] = target_slot
	var sh_b: StatSheet = sheet_fn.call(clone_b)
	var build_b_fb: Dictionary = FighterCompiler.character_build_file(clone_b, gd, db, sh_b, [], {"for_ranking": true})
	var pay_b: Dictionary = Diagrams.panel_payload(gd, clone_b, sh_b)
	if not pay_b.is_empty():
		build_b_fb["diagram"] = pay_b
	var prof_b_fb: RefCounted = _compile_bf(gd, build_b_fb)
	if prof_b_fb == null:
		return {}
	return {
		"build_a": build_a_fb,
		"build_b": build_b_fb,
		"prof_a": prof_a_fb,
		"prof_b": prof_b_fb,
	}

## Selects `T-2` Stage-2A combat-artifact finalists (`<= K_bidders = 8`) over living regional NPCs:
## pre-filters strictly to `cash_max + sect_support_est >= floor(0.90 * max(lot.reserve, floor(0.55 * V_appraised)))`
## and sorts deterministically by `(fit_raw desc, cash_max + sect_support_est desc, npc_id asc)` BEFORE
## truncating to `K_bidders` (market.md Rule 11, Formula F7, AC-MK-13a).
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
	if gd == null or db == null or auc.is_empty() or lot.is_empty() or item.is_empty():
		return []
	if Market.is_npc_trade_banned(item):
		return []
	var cfg: Dictionary = _Pool.config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _Pool.consignor_sect_of(db, lot)
	var v_app: int = int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, item)))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var afford_floor: int = int(floor(0.90 * float(maxi(reserve, int(floor(0.55 * float(v_app)))))))
	var reserve_arr: Array = reserve_arr_override as Array \
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty()) \
		else _MarketEval.reserve_by_realm(gd)
	var item_tags: Array = item_tags_override as Array \
		if item_tags_override is Array \
		else _MarketEval.extract_item_tags(gd, item)
	var is_artifact: bool = (str(item.get("kind", "")) == "artifact")
	var item_tier: int = int(item.get("tier", 0))
	var eff_sect_budgets: Variant = sect_budgets_rem
	if is_gs and not (sect_budgets_rem is Dictionary):
		eff_sect_budgets = _Pool.init_sect_auction_budgets(gd, db, true)

	var use_bidx: bool = budget_idx is Dictionary and int((budget_idx as Dictionary).get("min_thresh", 999999999)) <= afford_floor
	var pool: Array = []
	if not use_bidx:
		pool = pre_pool as Array if pre_pool is Array else _Pool.regional_bidder_pool(db, auc, consignor_id)
	var sort_cands := func(a: Dictionary, b: Dictionary) -> bool:
		var fa: float = float(a.fit_raw)
		var fb: float = float(b.fit_raw)
		if absf(fa - fb) > 1e-9:
			return fa > fb
		var ba: int = int(a.budget)
		var bb: int = int(b.budget)
		if ba != bb:
			return ba > bb
		return str(a.npc_id) < str(b.npc_id)

	if is_artifact:
		# Exact Top-K lazy slot evaluation: fit_raw, budget, and npc_id are independent of
		# _pick_artifact_slot_target(), so sort all affordable fit_raw >= 0 candidates FIRST and
		# only run slot targeting until k_max finalists pass.
		var item_named_id: String = str(item.get("named", ""))
		var item_set_id: String = _MarketEval._ItemSets.set_of(gd, item_named_id) if item_named_id != "" else ""
		var item_id_s: String = str(item.get("id", ""))
		var pre_cands: Array = []
		if use_bidx:
			var bidx: Dictionary = budget_idx as Dictionary
			var sb_dict: Dictionary = eff_sect_budgets as Dictionary if eff_sect_budgets is Dictionary else {}
			for e in (bidx["cash_entries"] as Array):
				var cash_max: int = int(e["cash_max"])
				if cash_max < afford_floor:
					break
				if item_tier > int(e["realm"]):
					continue
				var nid: String = str(e["nid"])
				if consignor_id != "" and nid == consignor_id:
					continue
				var s_est: int = 0
				if is_gs and bool(e["is_elder"]):
					var sid_e: String = str(e["sect_id"])
					if sid_e != "" and sid_e != consignor_sect_id:
						s_est = maxi(0, int(sb_dict.get(sid_e, 0)))
				var npc: Dictionary = e["npc"] as Dictionary
				var fit_raw: float = _MarketEval.stage1_artifact_fit_raw(
					gd, db, npc, item, item_tags, item_named_id, item_set_id, item_id_s, npc_tags_cache
				)
				if fit_raw < 0.0:
					continue
				pre_cands.append({
					"npc": npc,
					"npc_id": nid,
					"fit_raw": fit_raw,
					"cash_max": cash_max,
					"sect_support_est": s_est,
					"budget": cash_max + s_est,
				})
			if is_gs:
				for e in (bidx["elders"] as Array):
					var cash_max: int = int(e["cash_max"])
					if cash_max >= afford_floor:
						continue
					if item_tier > int(e["realm"]):
						continue
					var nid: String = str(e["nid"])
					if consignor_id != "" and nid == consignor_id:
						continue
					var sid_e: String = str(e["sect_id"])
					if sid_e == "" or sid_e == consignor_sect_id:
						continue
					var s_est: int = maxi(0, int(sb_dict.get(sid_e, 0)))
					var total_budget: int = cash_max + s_est
					if total_budget < afford_floor:
						continue
					var npc: Dictionary = e["npc"] as Dictionary
					var fit_raw: float = _MarketEval.stage1_artifact_fit_raw(
						gd, db, npc, item, item_tags, item_named_id, item_set_id, item_id_s, npc_tags_cache
					)
					if fit_raw < 0.0:
						continue
					pre_cands.append({
						"npc": npc,
						"npc_id": nid,
						"fit_raw": fit_raw,
						"cash_max": cash_max,
						"sect_support_est": s_est,
						"budget": total_budget,
					})
		else:
			for npc in pool:
				var nid: String = str(npc.id)
				if consignor_id != "" and nid == consignor_id:
					continue
				if item_tier > int(npc.get("realm_index", 0)):
					continue
				var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
				var total_budget: int = cash_max + s_est
				if total_budget < afford_floor:
					continue
				var fit_raw: float = _MarketEval.stage1_artifact_fit_raw(
					gd, db, npc, item, item_tags, item_named_id, item_set_id, item_id_s, npc_tags_cache
				)
				if fit_raw < 0.0:
					continue
				pre_cands.append({
					"npc": npc,
					"npc_id": nid,
					"fit_raw": fit_raw,
					"cash_max": cash_max,
					"sect_support_est": s_est,
					"budget": total_budget,
				})
		pre_cands.sort_custom(sort_cands)
		var out_art: Array = []
		for pc in pre_cands:
			var slot_res: Dictionary = _MarketEval.pick_artifact_slot_target(gd, db, pc.npc as Dictionary, item, builds, npc_combat_cache)
			if not bool(slot_res.ok):
				continue
			pc["target_slot"] = str(slot_res.target_slot)
			pc["displaced_id"] = str(slot_res.displaced_id)
			out_art.append(pc)
			if out_art.size() >= k_max:
				break
		return out_art

	var cands: Array = []
	for npc in pool:
		var nid: String = str(npc.id)
		if consignor_id != "" and nid == consignor_id:
			continue
		var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
		var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, eff_sect_budgets)
		var total_budget: int = cash_max + s_est
		if total_budget < afford_floor:
			continue
		var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
		if not bool(s1.get("eligible", false)):
			continue
		cands.append({
			"npc": npc,
			"npc_id": nid,
			"fit_raw": float(s1.get("fit_raw", 0.0)),
			"cash_max": cash_max,
			"sect_support_est": s_est,
			"budget": total_budget,
			"target_slot": str(s1.get("target_slot", "")),
			"displaced_id": str(s1.get("displaced_id", "")),
		})
	cands.sort_custom(sort_cands)
	if cands.size() > k_max:
		return cands.slice(0, k_max)
	return cands

## Plans `T-2` `"m"` mirror wave tasks into [param batch] (`SeasonBatch`) for every `"announced"` auction
## whose `fire_season == batch.season + 2`. Populates BOTH clone `A` (`npc_id`) AND clone `B`
## (`"%s|m|%s" % [npc_id, item_id]` with `Diagrams.panel_payload()` on `build["diagram"]`) in BOTH
## `batch.builds` AND `batch.profiles` unconditionally (surviving `pool == null` thread fallback; AC-MK-13a).
static func plan_batch_mirrors(
	gd: GameData,
	db: WorldDB,
	batch: Variant,
	sheet_fn: Callable = Callable()
) -> int:
	if gd == null or db == null or batch == null or db.count(_Pool.TABLE) == 0:
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var target_fire: int = int(batch.season) + 2
	var game_seed: int = int(batch.game_seed)
	var added: int = 0

	var aucs: Array = []
	for a in _Pool.active_auctions(db):
		if str(a.get("status", "")) == "announced" and int(a.get("fire_season", -1)) == target_fire:
			aucs.append(a)
	if aucs.is_empty():
		return 0
	aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	var baseline_cache: Dictionary = {}   # npc_id -> {baseline, build_a, prof_a} reused across lots & auctions
	var pool_ctx: Dictionary = {}
	var npc_tags_cache: Dictionary = {}
	var reserve_arr: Array = _MarketEval.reserve_by_realm(gd)
	var gs_budgets: Variant = null
	for auc in aucs:
		var auc_id: String = str(auc.get("id", ""))
		var eval_cache: Dictionary = auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
		var auc_pool: Variant = null
		var is_gs_a: bool = bool(auc.get("is_great_seat", false))
		for raw_lot in Array(auc.get("lots", [])):
			if not (raw_lot is Dictionary):
				continue
			var lot: Dictionary = raw_lot as Dictionary
			if str(lot.get("status", "pending")) != "pending":
				continue
			var item_id: String = str(lot.get("item_id", ""))
			var item: Dictionary = db.get_record("items", item_id)
			if item.is_empty() or str(item.get("kind", "")) != "artifact":
				continue
			if auc_pool == null:
				auc_pool = _Pool.regional_bidder_pool_ctx(db, auc, pool_ctx)
			if is_gs_a and gs_budgets == null:
				gs_budgets = _Pool.init_sect_auction_budgets(gd, db, true)
			var finalists: Array = select_stage2a_finalists(
				gd, db, auc, lot, item, null, gs_budgets if is_gs_a else null, auc_pool, reserve_arr, null, npc_tags_cache
			)
			for fin in finalists:
				var npc: Dictionary = fin.npc
				var npc_id: String = str(fin.npc_id)
				var cache_key: String = "%s|%s" % [npc_id, item_id]
				if eval_cache.has(cache_key):
					continue
				var pair: Dictionary = compile_mirror_pair(gd, db, npc, item_id, str(fin.target_slot), str(fin.displaced_id), sheet_fn, baseline_cache)
				if pair.is_empty():
					continue
				var id_a: String = npc_id
				var id_b: String = "%s|m|%s" % [npc_id, item_id]
				if not batch.builds.has(id_a):
					batch.builds[id_a] = pair.build_a
				batch.builds[id_b] = pair.build_b
				if not batch.profiles.has(id_a):
					batch.profiles[id_a] = pair.prof_a
				batch.profiles[id_b] = pair.prof_b
				for duel_idx in range(n_mirror):
					var fseed: int = int(RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx]))
					var swap_sides: bool = (duel_idx % 2 == 1)
					batch.add_mirror(auc_id, npc_id, item_id, duel_idx, fseed, swap_sides)
					added += 1
	return added

## Applies finished `"m"` mirror wave results from [param batch] (`SeasonBatch`) into each auction's
## persisted `eval_cache` (called by `RatingService.apply_batch` on `T-1 -> T`).
static func apply_batch_mirrors(db: WorldDB, batch: Variant) -> int:
	if db == null or batch == null:
		return 0
	var mirrors: Array = batch.mirrors
	if mirrors.is_empty():
		return 0
	# Group completed duel results by (auction_id, npc_id, item_id) ordered by duel_idx.
	var grouped: Dictionary = {}   # "auc|npc|item" -> {auc_id, npc_id, item_id, items: Array}
	for m in mirrors:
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
		if auc.is_empty():
			continue
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		var duels: Array = g.duels
		duels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.idx) < int(b.idx))
		var raw_res: Array = []
		for d in duels:
			raw_res.append(d.res)
		var agg: Dictionary = aggregate_mirror_results(raw_res)
		if not (auc.get("eval_cache", null) is Dictionary):
			auc["eval_cache"] = {}
		var ck: String = "%s|%s" % [str(g.npc_id), str(g.item_id)]
		(auc["eval_cache"] as Dictionary)[ck] = agg
		written += 1
	return written

## Thread-safe `WorkerThreadPool` mirror pre-evaluation for late `T-2` / `T-1` player consignments (AC-MK-13a,
## R4-B1): pre-compiles `(profile_A, profile_B)` strictly BEFORE `WorkerThreadPool.add_group_task()`, executes
## pure immutable fight lambdas (zero `WorldDB` access), and writes `auction.eval_cache` strictly AFTER
## `WorkerThreadPool.wait_for_group_task_completion()`, matching worker-process `g_eval` bit-identically.
static func precompute_late_lot_mirrors(
	gd: GameData,
	db: WorldDB,
	auc: Dictionary,
	lot: Dictionary,
	game_seed: int,
	builds: BuildGenerator = null
) -> int:
	if gd == null or db == null or auc.is_empty() or lot.is_empty():
		return 0
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("kind", "")) != "artifact":
		return 0
	if not _MarketEval.rankings_enabled(gd):
		return 0
	var finalists: Array = select_stage2a_finalists(gd, db, auc, lot, item, builds)
	if finalists.is_empty():
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var sheet_fn: Callable = builds.sheet_of if builds != null else Callable()
	var eval_cache: Dictionary = auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
	var k: CombatConstants = CombatConstants.from_game_data(gd)

	# Step 1 (Calling thread): pre-compile all (prof_a, prof_b) pairs strictly BEFORE add_group_task.
	var baseline_cache: Dictionary = {}
	var jobs: Array = []   # [{npc_id, item_id, duel_idx, seed, swap_sides, prof_a, prof_b}]
	for fin in finalists:
		var npc: Dictionary = fin.npc
		var npc_id: String = str(fin.npc_id)
		var ck: String = "%s|%s" % [npc_id, item_id]
		if eval_cache.has(ck):
			continue
		var pair: Dictionary = compile_mirror_pair(gd, db, npc, item_id, str(fin.target_slot), str(fin.displaced_id), sheet_fn, baseline_cache)
		if pair.is_empty():
			continue
		for duel_idx in range(n_mirror):
			var fseed: int = int(RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx]))
			jobs.append({
				"npc_id": npc_id,
				"item_id": item_id,
				"duel_idx": duel_idx,
				"seed": fseed,
				"swap_sides": (duel_idx % 2 == 1),
				"prof_a": pair.prof_a,
				"prof_b": pair.prof_b,
			})
	if jobs.is_empty():
		return 0

	# Step 2 (Native std::thread mirror batch, with WorkerThreadPool fallback): zero WorldDB access.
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
					if wc_b == 255:
						results[i] = ["D", 0.0, 0.0]
					else:
						var wc: String = "A" if wc_b == 0 else ("B" if wc_b == 1 else "D")
						results[i] = [wc, a_hp[i], b_hp[i]]
	if not batch_ok:
		var run_fn := func(i: int) -> void:
			var j: Dictionary = jobs[i]
			results[i] = run_mirror_duel(j.prof_a, j.prof_b, k, int(j.seed), bool(j.swap_sides))
		var gid: int = WorkerThreadPool.add_group_task(run_fn, n_jobs, -1, false, "auction late mirror eval")
		WorkerThreadPool.wait_for_group_task_completion(gid)

	# Step 3 (Calling thread): aggregate strictly AFTER wait_for_group_task_completion and write eval_cache.
	var by_key: Dictionary = {}
	for i in jobs.size():
		var j: Dictionary = jobs[i]
		var ck: String = "%s|%s" % [str(j.npc_id), str(j.item_id)]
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

## Evaluates fire-time finalists (`<= K_bidders = 8`, `WTP_eff >= lot.reserve`) sequentially for Lot `i`
## reading live NPC purses, live `sect_auction_budget_rem[sid]`, and applying an `O(1)` Stage-1 slot-dominance
## re-gate on combat artifacts against earlier lots' newly equipped wins (zero live mirror re-runs; AC-MK-13a/d).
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
	if gd == null or db == null or auc.is_empty() or lot.is_empty():
		return []
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty():
		return []
	var cfg: Dictionary = _Pool.config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _Pool.consignor_sect_of(db, lot)
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var kind: String = str(item.get("kind", ""))
	var eval_cache: Dictionary = auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}

	# Hoist item-invariant appraisal, WTP bounds, reserve table, and item tags outside per-NPC loops.
	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var fodder_base: float = float(app_cfg.get("fodder_mult_base", 0.55))
	var collector_bonus: float = float(app_cfg.get("fodder_mult_collector_bonus", 0.25))
	var auction_cap: float = float(app_cfg.get("auction_bid_cap", 1.35))
	var max_uses_cap: float = float(app_cfg.get("max_uses_upgrade_cap", 0.79))
	var eval_half: float = maxf(1e-6, float(app_cfg.get("eval_half", 0.35)))
	var prov_cap: float = float(app_cfg.get("provenance_resale_cap", 0.55))
	var is_max_uses: bool = _MarketAppraisal.is_permanent_max_uses_pill(gd, item)
	var upgrade_cap: float = max_uses_cap if (is_max_uses and consignor_id != "") else auction_cap
	var is_prov_clamped: bool = bool(item.get("shelf_origin", false)) or (kind == "cong_phap" and bool(item.get("market_bought", false)))
	var max_upgrade_mult: float = prov_cap if is_prov_clamped else upgrade_cap
	var max_possible_v_npc: int = 0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * max_upgrade_mult)))
	if max_possible_v_npc < reserve:
		return []
	var max_fodder_mult: float = maxf(fodder_base, fodder_base + collector_bonus)
	var max_non_upgrade_mult: float = prov_cap if is_prov_clamped else minf(upgrade_cap, max_fodder_mult)
	var max_non_upgrade_v_npc: int = 0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * max_non_upgrade_mult)))
	var non_upgrade_can_pass: bool = (max_non_upgrade_v_npc >= reserve)

	var reserve_arr: Array = reserve_arr_override as Array \
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty()) \
		else _MarketEval.reserve_by_realm(gd)
	var item_tags: Array[String] = _MarketEval.extract_item_tags(gd, item)

	var entries: Array = []
	var use_bidx: bool = budget_idx is Dictionary and int((budget_idx as Dictionary).get("min_thresh", 999999999)) <= reserve
	var pool: Array = []
	if not use_bidx or (kind == "artifact" and not eval_cache.is_empty()):
		pool = pre_pool as Array if pre_pool is Array else _Pool.regional_bidder_pool(db, auc, consignor_id)

	if kind == "artifact":
		# Stage-2A fire-time evaluation with O(1) Stage-1 slot-dominance re-gate (zero live mirror re-runs).
		var cached_npcs: Array = []
		if not eval_cache.is_empty():
			for npc in pool:
				var nid_c: String = str(npc.id)
				if consignor_id != "" and nid_c == consignor_id:
					continue
				var ck_c: String = "%s|%s" % [nid_c, item_id]
				if eval_cache.has(ck_c):
					cached_npcs.append(npc)

		if not cached_npcs.is_empty():
			for npc in cached_npcs:
				var nid: String = str(npc.id)
				var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var s_est: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
				if cash_max + s_est < reserve:
					continue
				var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, not non_upgrade_can_pass, npc_tags_cache, npc_combat_cache)
				var fit_raw: float = float(s1.get("fit_raw", 0.0))
				var g_eval: float = 0.0
				var dominated: bool = not bool(s1.get("eligible", false))
				if not dominated:
					var ck: String = "%s|%s" % [nid, item_id]
					if eval_cache.has(ck) and eval_cache[ck] is Dictionary:
						g_eval = float((eval_cache[ck] as Dictionary).get("g_eval", 0.0))
					else:
						g_eval = clampf(fit_raw * 0.50, 0.0, 0.70)
				else:
					# O(1) Stage-1 slot-dominance re-gate sets g_eval = 0.0 with zero mirror duels (R3-R7).
					g_eval = 0.0
				if (g_eval <= 0.0 or fit_raw < 0.0) and (not non_upgrade_can_pass or cash_max < reserve):
					continue
				var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id, false, v_app, item_tags, npc_tags_cache, npc_combat_cache, builds, reserve)
				var v_npc: int = int(wtp.get("v_npc", 0))
				var s_sup: int = 0 if (g_eval <= 0.0 or fit_raw < 0.0 or s_est <= 0) else mini(s_est, maxi(0, v_npc - cash_max))
				var wtp_eff: int = mini(v_npc, cash_max + s_sup)
				if wtp_eff < reserve:
					continue
				entries.append({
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
					"target_slot": str(s1.get("target_slot", "")),
					"displaced_id": str(s1.get("displaced_id", "")),
					"passed": false,
				})
		else:
			# Off-screen / rankings-off fallback: select Stage-2A finalists and reuse their exact Stage-1 output
			# directly (no second stage1_usability_and_fit pass on the same finalists).
			var fins: Array = select_stage2a_finalists(gd, db, auc, lot, item, builds, sect_budgets_rem, pre_pool if pre_pool is Array else pool, reserve_arr, item_tags, npc_tags_cache, npc_combat_cache, budget_idx)
			for fin in fins:
				var npc: Dictionary = fin.npc
				var nid: String = str(fin.npc_id)
				var cash_max: int = int(fin.cash_max)
				var s_est: int = int(fin.sect_support_est)
				if cash_max + s_est < reserve:
					continue
				var fit_raw: float = float(fin.fit_raw)
				var g_eval: float = clampf(fit_raw * 0.50, 0.0, 0.70)
				if (g_eval <= 0.0 or fit_raw < 0.0) and (not non_upgrade_can_pass or cash_max < reserve):
					continue
				var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id, false, v_app, item_tags, npc_tags_cache, npc_combat_cache, builds, reserve)
				var v_npc: int = int(wtp.get("v_npc", 0))
				var s_sup: int = 0 if (g_eval <= 0.0 or fit_raw < 0.0 or s_est <= 0) else mini(s_est, maxi(0, v_npc - cash_max))
				var wtp_eff: int = mini(v_npc, cash_max + s_sup)
				if wtp_eff < reserve:
					continue
				entries.append({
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
					"dominated": false,
					"target_slot": str(fin.target_slot),
					"displaced_id": str(fin.displaced_id),
					"passed": false,
				})
	else:
		# Stage-2B O(1) fire-time evaluation over ALL regional candidates, strictly filtering
		# WTP_eff >= lot.reserve with exact g_eval > 0.0 AND fit_raw >= 0.0-gated sect_support_2b
		# BEFORE K_bidders = 8 truncation (R4-B2, R5-B1).
		# Exact mathematical pre-gate: since s_sup_2b <= s_est always, wtp_eff <= cash_max + s_est;
		# any NPC with cash_max + s_est < reserve can never pass wtp_eff >= reserve.
		if not non_upgrade_can_pass and Market.is_npc_trade_banned(item):
			return []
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
					var ref_cfg: Dictionary = gd.file("crafting_refining") if (gd.registry != null and gd.registry.has_file("crafting_refining")) else {}
					var min_lvs_v: Variant = ref_cfg.get("blueprint_min_level", null)
					var min_lvs: Array = min_lvs_v as Array if min_lvs_v is Array else [0, 1, 3, 5]
					var min_ts_v: Variant = ref_cfg.get("blueprint_min_tier", null)
					var min_ts: Array = min_ts_v as Array if min_ts_v is Array else [0, 0, 1, 2]
					var bp_g: int = int(item.get("grade", 0))
					bp_req_lv = int(min_lvs[clampi(bp_g, 0, maxi(0, min_lvs.size() - 1))]) if not min_lvs.is_empty() else 0
					bp_req_t = int(min_ts[clampi(bp_g, 0, maxi(0, min_ts.size() - 1))]) if not min_ts.is_empty() else 0
				"talisman_pattern":
					var tid_p: String = str(item.get("template_id", item.get("template", "")))
					var is_pb_p: bool = bool(item.get("is_phu_bao_pattern", false))
					var th_p: int = int(item.get("tier_hint", 2))
					tp_pat_key = tid_p if tid_p != "" else ("phu_bao_t%d" % th_p if is_pb_p else "")
					var t_cfg: Dictionary = gd.file("crafting_talismans") if (gd.registry != null and gd.registry.has_file("crafting_talismans")) else {}
					if is_pb_p:
						var ml_v: Variant = t_cfg.get("min_level_by_tier", null)
						var ml_arr: Array = ml_v as Array if ml_v is Array else [0, 2, 4, 6, 8]
						var ml_t: int = int(ml_arr[clampi(th_p, 0, maxi(0, ml_arr.size() - 1))]) if not ml_arr.is_empty() else 4
						var pb_cfg: Dictionary = t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
						tp_min_r = maxi(int(pb_cfg.get("min_realm", 2)), th_p)
						tp_min_l = maxi(int(pb_cfg.get("min_level", 5)), ml_t)
					else:
						var tdef_p: Dictionary = Talismans.def_of(gd, tid_p)
						if tdef_p.is_empty():
							return []
						tp_min_r = 0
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
					var rec_p: Dictionary = gd.recipe(pill_tpl)
					var eff_p: Dictionary = rec_p.get("effect", {}) as Dictionary if rec_p.get("effect", null) is Dictionary else {}
					pill_max_u = int(eff_p.get("max_uses", 0))
					if pill_max_u <= 0:
						return []
				"beast_egg":
					egg_realm = int(item.get("realm_index", 0))
				"insect_brood":
					brood_tier = int(item.get("tier", 0))

		var affordable: Array
		if use_bidx:
			affordable = _Pool.affordable_from_budget_idx(budget_idx as Dictionary, reserve, is_gs, consignor_id, consignor_sect_id, sect_budgets_rem)
		else:
			affordable = []
			for npc in pool:
				var nid_a: String = str(npc.id)
				if consignor_id != "" and nid_a == consignor_id:
					continue
				var cm_a: int = _MarketEval.npc_cash_max(gd, db, npc, reserve_arr)
				var se_a: int = _Pool.sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
				if cm_a + se_a < reserve:
					continue
				affordable.append([npc, nid_a, cm_a, se_a, int(npc.get("realm_index", 0))])

		if kind == "diagram_manual" and not non_upgrade_can_pass:
			# Exact branch-and-bound Top-K screening for diagram_manual: sort eligible candidates by
			# upper_wtp = min(max_possible_v_npc, cash_max + s_est) desc and stop once upper_wtp < kth_wtp.
			var diag_cands: Array = []
			for row in affordable:
				var npc: Dictionary = row[0] as Dictionary
				var nid: String = str(row[1])
				var cash_max: int = int(row[2])
				var s_est: int = int(row[3])
				var npc_r: int = int(row[4])
				if npc_r < d_realm_min or _MarketEval._skill_level(npc, "tran_phap") < d_skill_min or _MarketEval._npc_knows_diagram(npc, d_id):
					continue
				var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, true, npc_tags_cache, npc_combat_cache)
				if not bool(s1.get("eligible", false)):
					continue
				diag_cands.append({
					"npc": npc,
					"nid": nid,
					"cash_max": cash_max,
					"s_est": s_est,
					"fit_raw": float(s1.get("fit_raw", 0.0)),
					"upper_wtp": mini(max_possible_v_npc, cash_max + s_est),
				})
			diag_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.upper_wtp) > int(b.upper_wtp)
			)
			var top_wtps: Array[int] = []
			var kth_wtp: int = -1
			for dc in diag_cands:
				if kth_wtp >= 0 and int(dc.upper_wtp) < kth_wtp:
					break
				var npc: Dictionary = dc.npc as Dictionary
				var nid: String = str(dc.nid)
				var cash_max: int = int(dc.cash_max)
				var s_est: int = int(dc.s_est)
				var fit_raw: float = float(dc.fit_raw)
				var g_eval: float = _MarketEval.eval_stage2b(gd, db, npc, item, fit_raw, builds, npc_combat_cache)
				if g_eval <= 0.0 or fit_raw < 0.0:
					continue
				var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id, false, v_app, item_tags, npc_tags_cache, npc_combat_cache, builds, reserve)
				var v_npc: int = int(wtp.get("v_npc", 0))
				var s_sup_2b: int = 0 if s_est <= 0 else mini(s_est, maxi(0, v_npc - cash_max))
				var wtp_eff: int = mini(v_npc, cash_max + s_sup_2b)
				if wtp_eff < reserve:
					continue
				entries.append({
					"npc_id": nid,
					"name": str(npc.get("name", nid)),
					"sect_id": str(npc.get("sect_id", "")),
					"sect_rank": str(npc.get("sect_rank", "")),
					"wtp_eff": wtp_eff,
					"v_npc": v_npc,
					"cash_max": cash_max,
					"sect_support": s_sup_2b,
					"g_eval": g_eval,
					"fit_raw": fit_raw,
					"dominated": false,
					"target_slot": "",
					"displaced_id": "",
					"passed": false,
				})
				if top_wtps.size() < k_max or wtp_eff > kth_wtp:
					top_wtps.append(wtp_eff)
					top_wtps.sort()
					if top_wtps.size() > k_max:
						top_wtps.remove_at(0)
					if top_wtps.size() == k_max:
						kth_wtp = top_wtps[0]
		else:
			for row in affordable:
				var npc: Dictionary = row[0] as Dictionary
				var nid: String = str(row[1])
				var cash_max: int = int(row[2])
				var s_est: int = int(row[3])
				if not non_upgrade_can_pass:
					var npc_r: int = int(row[4])
					match kind:
						"diagram_manual":
							if npc_r < d_realm_min or _MarketEval._skill_level(npc, "tran_phap") < d_skill_min or _MarketEval._npc_knows_diagram(npc, d_id):
								continue
						"artifact_blueprint":
							if bp_req_t > npc_r + 1 or _MarketEval._skill_level(npc, "luyen_khi") < bp_req_lv:
								continue
							if bp_tpl != "":
								var kbps_v: Variant = npc.get("known_blueprints", null)
								if kbps_v is Array and (kbps_v as Array).has(bp_tpl):
									continue
						"talisman_pattern":
							if npc_r < tp_min_r or _MarketEval._skill_level(npc, "phu_luc") < tp_min_l:
								continue
							if tp_pat_key != "":
								var kpats_v: Variant = npc.get("known_talisman_patterns", null)
								if kpats_v is Array and (kpats_v as Array).has(tp_pat_key):
									continue
						"cong_phap":
							if cp_tier > npc_r + 1:
								continue
							if cp_tech_id != "":
								var techs_v: Variant = npc.get("techniques", null)
								if techs_v is Dictionary and (techs_v as Dictionary).has(cp_tech_id):
									continue
						"talisman":
							if pb_tier < npc_r or pb_tier > npc_r + 2:
								continue
						"pill":
							var pu_v: Variant = npc.get("pill_uses", null)
							if pu_v is Dictionary and int((pu_v as Dictionary).get(pill_tpl, 0)) >= pill_max_u:
								continue
						"beast_egg":
							if egg_realm > npc_r:
								continue
						"insect_brood":
							if brood_tier > npc_r:
								continue
				var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds, item_tags, not non_upgrade_can_pass, npc_tags_cache, npc_combat_cache)
				var is_elig: bool = bool(s1.get("eligible", false))
				if not is_elig and not non_upgrade_can_pass:
					continue
				var fit_raw: float = float(s1.get("fit_raw", 0.0))
				var g_eval: float = 0.0
				if is_elig:
					if s1.has("companion_g_eval"):
						g_eval = float(s1.get("companion_g_eval", 0.0))
					elif kind == "storage" or (kind == "pill" and is_max_uses):
						g_eval = 0.65
					else:
						g_eval = _MarketEval.eval_stage2b(gd, db, npc, item, fit_raw, builds, npc_combat_cache)
				var is_upg_2b: bool = (g_eval > 0.0 and fit_raw >= 0.0)
				if not is_upg_2b and (not non_upgrade_can_pass or cash_max < reserve):
					continue
				if is_upg_2b and not is_prov_clamped:
					var u_hi: float = (1.0 + eval_half) * g_eval / (g_eval + eval_half)
					var hi_mult: float = minf(upgrade_cap, max_fodder_mult + maxf(0.0, upgrade_cap - max_fodder_mult) * u_hi)
					if maxi(1, int(floor(float(v_app) * hi_mult))) < reserve:
						continue
				var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id, false, v_app, item_tags, npc_tags_cache, npc_combat_cache, builds, reserve)
				var v_npc: int = int(wtp.get("v_npc", 0))
				var s_sup_2b: int = 0 if (g_eval <= 0.0 or fit_raw < 0.0 or s_est <= 0) else mini(s_est, maxi(0, v_npc - cash_max))
				var wtp_eff: int = mini(v_npc, cash_max + s_sup_2b)
				if wtp_eff < reserve:
					continue
				entries.append({
					"npc_id": nid,
					"name": str(npc.get("name", nid)),
					"sect_id": str(npc.get("sect_id", "")),
					"sect_rank": str(npc.get("sect_rank", "")),
					"wtp_eff": wtp_eff,
					"v_npc": v_npc,
					"cash_max": cash_max,
					"sect_support": s_sup_2b,
					"g_eval": g_eval,
					"fit_raw": fit_raw,
					"dominated": false,
					"target_slot": "",
					"displaced_id": "",
					"passed": false,
				})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: int = int(a.wtp_eff)
		var wb: int = int(b.wtp_eff)
		if wa != wb:
			return wa > wb
		var va: int = int(a.v_npc)
		var vb: int = int(b.v_npc)
		if va != vb:
			return va > vb
		return str(a.npc_id) < str(b.npc_id)
	)
	if entries.size() > k_max:
		return entries.slice(0, k_max)
	return entries

# --- Auction Creation & Lot Pool Assembly -----------------------------------------

## Bidding/mirror helper `create_announced_auction` for [MarketAuctions].
static func create_announced_auction(
	gd: GameData,
	db: WorldDB,
	place: Dictionary,
	announce_s: int,
	fire_s: int,
	spy: int,
	game_seed: int,
	builds: BuildGenerator,
	pool_ctx: Variant = null
) -> String:
	var place_id: String = str(place.get("id", ""))
	var pkind: String = str(place.get("kind", ""))
	var is_gs: bool = (pkind == "great_seat")
	var reg_id: String = str(place.get("region_id", ""))
	var market_sect: String = MoneyLedger.market_sect_of(db, place_id)
	var holder_sect: String = _Pool.active_holder_sect_id(db, place_id)

	var auc_id: String = db.add(_Pool.TABLE, {
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"place_kind": pkind,
		"is_great_seat": is_gs,
		"region_id": reg_id,
		"market_sect_id": market_sect,
		"holder_sect_id": holder_sect,
		"status": "announced",
		"announce_season": announce_s,
		"fire_season": fire_s,
		"year": int(fire_s / spy),
		"season": fire_s % spy,
		"lots": [],
		"eval_cache": {},
		"resolved_lots": [],
		"live_state": {},
		"_next_lot_seq": 0,
	})
	_Pool.register_active_auction(db, auc_id, place_id, fire_s)
	var auc: Dictionary = db.get_record(_Pool.TABLE, auc_id)
	var cfg: Dictionary = _Pool.config(gd)
	var min_lots: int = maxi(1, int(cfg.get("min_lots", 4)))
	var max_lots: int = maxi(min_lots, int(cfg.get("max_lots", 8)))

	var arng := RandomNumberGenerator.new()
	arng.seed = RngUtils.stable_hash("mkt_auc_lots:%d:%s:%d" % [game_seed, place_id, fire_s])
	var target_lots: int = arng.randi_range(min_lots, max_lots)
	var lots: Array = []
	var lot_seq: int = 0
	var auc_owner_id: String = _Pool.auction_owner(auc_id)

	# (a) Carryover expired/vault pawned items from this settlement's Pavilion vault (up to 2).
	var vault_items: Array = _MarketPavilion.vault_items_fifo(db, place_id)
	var carryover_cap: int = mini(2, target_lots)
	for vit in vault_items:
		if lots.size() >= carryover_cap:
			break
		if _MarketPavilion.is_t2_low_grade_junk(gd, vit) or str(vit.get("sect_owner_id", "")) != "":
			continue
		if _MarketAppraisal.is_permanent_max_uses_pill(gd, vit) and not is_gs:
			continue
		var v_app: int = _MarketAppraisal.v_appraised(gd, vit)
		db.set_owner(vit, auc_owner_id)
		vit["consigned"] = true
		vit["consignor_id"] = ""
		vit["consigned_auction_id"] = auc_id
		lot_seq += 1
		lots.append({
			"lot_id": "lot_%d" % lot_seq,
			"item_id": str(vit.id),
			"consignor_id": "",
			"consignor_sect_id": "",
			"source": "vault_carryover",
			"v_appraised": v_app,
			"reserve": _Pool.house_reserve_of(gd, v_app),
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"hammer": 0,
			"winner_id": "",
			"status": "pending",
		})

	# (b) Regional NPC surplus consignments (up to 2; strictly banning max_uses pills & T2 g<=1 junk; R3-B8).
	# Fast O(1) scan (zero Character/StatSheet allocations inside WorldTicker S7; ADR-0014).
	var items: ItemFactory
	if pool_ctx is Dictionary and (pool_ctx as Dictionary).get("_item_factory", null) is ItemFactory:
		items = (pool_ctx as Dictionary)["_item_factory"] as ItemFactory
	else:
		items = ItemFactory.new(gd)
	var house_res_mult: float = float(cfg.get("house_reserve_mult", 1.15))
	var npc_res_mult: float = float(cfg.get("npc_reserve_mult", 0.90))
	var npc_cap: int = mini(lots.size() + 2, target_lots - 1)
	if lots.size() < npc_cap:
		var reg_npcs: Array = _Pool.top_k_npcs_for_auction(db, auc, pool_ctx, 48)
		var ix_ready: bool = db.is_owner_index_ready()
		var owner_ix: Dictionary = db.owner_index_view()
		var items_tbl: Dictionary = db.table_view("items") if ix_ready else {}
		var ord_map: Dictionary = db.item_order_view() if ix_ready else {}
		for npc_v in reg_npcs:
			if lots.size() >= npc_cap:
				break
			var npc: Dictionary = npc_v as Dictionary
			var nid: String = str(npc.id)
			var eq_v: Variant = npc.get("equipped", null)
			var eq_arr: Array = eq_v as Array if eq_v is Array else []
			var nat_id: String = str(npc.get("natal_item_id", npc.get("nurtured_id", "")))
			var npc_realm_i: int = int(npc.get("realm_index", 0))
			var chosen_it: Dictionary = {}
			var need_fallback: bool = not ix_ready
			if ix_ready:
				var omap_v: Variant = owner_ix.get(nid, null)
				if not (omap_v is Dictionary) or (omap_v as Dictionary).is_empty():
					continue
				var best_ord: int = 2147483647
				for k_iid in (omap_v as Dictionary):
					if eq_arr.has(k_iid) or k_iid == nat_id:
						continue
					var it_v: Variant = items_tbl.get(k_iid, null)
					if not (it_v is Dictionary):
						need_fallback = true
						break
					var it_d: Dictionary = it_v as Dictionary
					if str(it_d.get("owner_id", "")) != nid:
						need_fallback = true
						break
					var it_kind: String = str(it_d.get("kind", ""))
					if it_kind == "herb" or it_kind == "material":
						continue
					if bool(it_d.get("bound", false)) or bool(it_d.get("reserved", false)) or bool(it_d.get("consigned", false)) or bool(it_d.get("shelf_protected", false)):
						continue
					if str(it_d.get("sect_owner_id", "")) != "":
						continue
					if not _MarketAppraisal.is_non_fungible(gd, it_d):
						continue
					if _MarketPavilion.is_t2_low_grade_junk(gd, it_d):
						continue
					if it_kind == "pill" and _MarketAppraisal.is_permanent_max_uses_pill(gd, it_d):
						continue
					var off_build: bool = _MarketEval.element_match(gd, npc, it_d) < 0.0
					if not off_build and it_kind == "artifact" and int(it_d.get("tier", 0)) > npc_realm_i:
						off_build = true
					if not off_build:
						continue
					var o_val: int = int(ord_map.get(k_iid, 0))
					if chosen_it.is_empty() or o_val < best_ord:
						chosen_it = it_d
						best_ord = o_val
			if need_fallback:
				chosen_it = {}
				for it in db.items_of(nid):
					var iid: String = str(it.get("id", ""))
					if iid == "" or eq_arr.has(iid) or iid == nat_id:
						continue
					if bool(it.get("bound", false)) or bool(it.get("reserved", false)) or bool(it.get("consigned", false)):
						continue
					if bool(it.get("shelf_protected", false)):
						continue
					var it_kind: String = str(it.get("kind", ""))
					if it_kind == "herb" or it_kind == "material":
						continue
					if not _MarketAppraisal.is_non_fungible(gd, it):
						continue
					if _MarketPavilion.is_t2_low_grade_junk(gd, it):
						continue
					if it_kind == "pill" and _MarketAppraisal.is_permanent_max_uses_pill(gd, it):
						continue
					if str(it.get("sect_owner_id", "")) != "":
						continue
					var off_build: bool = _MarketEval.element_match(gd, npc, it) < 0.0
					if not off_build and it_kind == "artifact" and int(it.get("tier", 0)) > npc_realm_i:
						off_build = true
					if not off_build:
						continue
					chosen_it = it
					break
			if not chosen_it.is_empty():
				var single_it: Dictionary = _MarketAppraisal.split_single_unit(db, chosen_it)
				var sid_it: String = str(single_it.id)
				var v_app: int = _Pool.v_appraised_fast(gd, items, single_it)
				db.set_owner(single_it, auc_owner_id)
				single_it["consigned"] = true
				single_it["consignor_id"] = nid
				single_it["consigned_auction_id"] = auc_id
				lot_seq += 1
				lots.append({
					"lot_id": "lot_%d" % lot_seq,
					"item_id": sid_it,
					"consignor_id": nid,
					"consignor_sect_id": str(npc.get("sect_id", "")),
					"source": "npc",
					"v_appraised": v_app,
					"reserve": maxi(1, int(ceil(npc_res_mult * float(maxi(1, v_app)) - 1e-6))),
					"listing_fee": 0,
					"reserved_listing_fee": 0,
					"hammer": 0,
					"winner_id": "",
					"status": "pending",
				})

	# (c) Pavilion/sect House lots (`consignor_id == ""`) filling up to target_lots (4..8).
	var house_pools: Dictionary = _Pool.house_pool_for(gd, items)
	var spawned_max_uses: bool = false
	if is_gs and lots.size() < target_lots and arng.randf() < 0.65:
		var elixir: Dictionary = _Pool.spawn_house_max_uses_pill(gd, items, arng, house_pools)
		if not elixir.is_empty():
			elixir["owner_id"] = auc_owner_id
			elixir["consigned"] = true
			elixir["consignor_id"] = ""
			elixir["consigned_auction_id"] = auc_id
			var eid: String = db.add("items", elixir)
			var erec: Dictionary = db.get_record("items", eid)
			var v_app_e: int = _Pool.v_appraised_fast(gd, items, erec)
			lot_seq += 1
			lots.append({
				"lot_id": "lot_%d" % lot_seq,
				"item_id": eid,
				"consignor_id": "",
				"consignor_sect_id": "",
				"source": "house",
				"v_appraised": v_app_e,
				"reserve": maxi(1, int(ceil(house_res_mult * float(maxi(1, v_app_e)) - 1e-6))),
				"listing_fee": 0,
				"reserved_listing_fee": 0,
				"hammer": 0,
				"winner_id": "",
				"status": "pending",
			})
			spawned_max_uses = true
	var _unused := spawned_max_uses

	var guard: int = 0
	while lots.size() < target_lots and guard < 32:
		guard += 1
		var hit: Dictionary = _Pool.spawn_house_lot_item(gd, items, arng, is_gs, house_pools)
		if hit.is_empty():
			continue
		hit["owner_id"] = auc_owner_id
		hit["consigned"] = true
		hit["consignor_id"] = ""
		hit["consigned_auction_id"] = auc_id
		var hid: String = db.add("items", hit)
		var hrec: Dictionary = db.get_record("items", hid)
		var v_app_h: int = _Pool.v_appraised_fast(gd, items, hrec)
		lot_seq += 1
		lots.append({
			"lot_id": "lot_%d" % lot_seq,
			"item_id": hid,
			"consignor_id": "",
			"consignor_sect_id": "",
			"source": "house",
			"v_appraised": v_app_h,
			"reserve": maxi(1, int(ceil(house_res_mult * float(maxi(1, v_app_h)) - 1e-6))),
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"hammer": 0,
			"winner_id": "",
			"status": "pending",
		})

	auc["lots"] = lots
	auc["_next_lot_seq"] = lot_seq
	return auc_id
