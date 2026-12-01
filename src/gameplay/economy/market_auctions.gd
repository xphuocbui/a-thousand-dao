class_name MarketAuctions
extends RefCounted
## Staggered Periodic Great-Seat & Trade-City Auctions (*Đấu Giá Hội*, Phase C2) and Place Claim Box.
##
## Implements:
## - Deterministic quadrennial stagger (`posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0`)
##   across active on-continent `great_seat` and `city` markets (`0` off-continent auctions) with
##   4-season non-blocking `#23` News announcements and `T-4..T-1` Great-Seat `s_spend` pause lookup.
## - Lot pool assembly (`4-8` lots): Showcase/vault carryover, regional NPC surplus (strictly banning
##   `max_uses` permanent pills and `T2 grade <= 1` junk), Pavilion/sect House lots (`0-1` House
##   `max_uses` elixir at Great Seats only), and player consignments (`consign_max_lots = 2`, atomic
##   `qty == 1` split, `T-1` cutoff, `player_reserve ∈ [listing_fee, max(listing_fee, 10 × V_appraised)]`,
##   player-side `reserved_listing_fee` escrow).
## - `T-2` `SeasonBatch` `"m"` mirror wave planning & application + thread-safe pre-compiled
##   `WorkerThreadPool` late `T-2`/`T-1` consignment evaluation matching worker-process `g_eval`
##   bit-identically, plus Stage-2A (`T-2`) and fire-time Stage-2B affordability-filtered `K_bidders = 8`
##   finalist selection.
## - Season-`T` `"open"` window (never auto-resolving player-involved auctions inside `WorldTicker.tick()`),
##   turn-stepped English bidding (`auction_enter` / `auction_bid` / `auction_pass` / `auction_leave`),
##   `O(1)` Lot `i+1` slot-dominance re-gate (`0` live mirror re-runs), end-of-`T` auto-resolve via
##   `MoneyLedger.new(db, player)`, per-lot `reserved_listing_fee` restore, and exact 4-leg Formula H
##   conservation (`gap == 0`, `sect["auction_fee_income"]` accumulation, `sect_support == 0` on
##   `npc.sect_id == consignor_sect_id`).
## - Non-decaying `"claim:<place_id>:<player_id>"` Place Claim Box (`collect_claim_box` works even
##   under Embargo/Closed) and `on_person_death(db, person_id, player)` pre-estate cleanup across
##   `"announced"` & `"open"` auctions and Claim Boxes.
##
## Spec: design/gdd/market.md (Rules 10 Ch. 2C, 11, Formulas F7-F8, AC-MK-13a/c/d/e).
## Data: assets/data/economy.json (`auction`, `appraisal`, `money`).

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")

const TABLE := "auctions"
const AUCTION_OWNER_PREFIX := "auction:"
const CLAIM_OWNER_PREFIX := "claim:"
const PENDING_REFUND_KEY := "_pending_auction_refund"

const _HOUSE_CATS: Array[String] = [
	"artifact",
	"phu_bao",
	"artifact_blueprint",
	"diagram_manual",
	"talisman_pattern",
	"storage",
	"beast_egg",
	"insect_brood",
]


# --- Config & Pure Formula Helpers ------------------------------------------------

## Returns the `auction` configuration block from `assets/data/economy.json`.
static func config(gd: GameData) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file(WorldEconomy.FILE):
		return {}
	var raw: Variant = gd.file(WorldEconomy.FILE).get("auction", null)
	return raw as Dictionary if raw is Dictionary else {}


## Owner id used for items held in escrow by auction [param auction_id].
static func auction_owner(auction_id: String) -> String:
	return AUCTION_OWNER_PREFIX + auction_id


## Owner id used for a player's non-decaying Place Claim Box at [param place_id].
static func claim_owner(place_id: String, person_id: String) -> String:
	return "%s%s:%s" % [CLAIM_OWNER_PREFIX, place_id, person_id]


## Deterministic quadrennial stagger predicate (`posmod(S_abs + RngUtils.stable_hash(place_id), 16) == 0`,
## market.md Rule 10 Ch. 2C, Formula F8, AC-MK-13d).
static func is_scheduled_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> bool:
	var m: int = maxi(1, stagger_mod)
	return posmod(s_abs + int(RngUtils.stable_hash(place_id)), m) == 0


## Next absolute season `>= s_abs` when [param place_id] fires an auction.
static func next_fire_season(place_id: String, s_abs: int, stagger_mod: int = 16) -> int:
	var m: int = maxi(1, stagger_mod)
	var rem: int = posmod(s_abs + int(RngUtils.stable_hash(place_id)), m)
	return s_abs if rem == 0 else s_abs + (m - rem)


## Minimum bid step `step(b) = max(bid_step_min, ceil(bid_step_rate * b))` (default `max(10, ceil(0.05 * b))`).
static func bid_step(gd: GameData, bid: int) -> int:
	var cfg: Dictionary = config(gd)
	var smin: int = maxi(1, int(cfg.get("bid_step_min", 10)))
	var rate: float = float(cfg.get("bid_step_rate", 0.05))
	return maxi(smin, int(ceil(rate * float(maxi(0, bid)) - 1e-9)))


## Player listing fee deposit `max(1, floor(listing_fee_rate * V_appraised))` (`0.02 * V`).
static func listing_fee_of(gd: GameData, v_appraised: int) -> int:
	var rate: float = float(config(gd).get("listing_fee_rate", 0.02))
	return maxi(1, int(floor(rate * float(maxi(1, v_appraised)))))


## House lot reserve `max(1, ceil(house_reserve_mult * V_appraised - 1e-6))` (`1.15 * V`).
static func house_reserve_of(gd: GameData, v_appraised: int) -> int:
	var mult: float = float(config(gd).get("house_reserve_mult", 1.15))
	return maxi(1, int(ceil(mult * float(maxi(1, v_appraised)) - 1e-6)))


## NPC consignment reserve `max(1, ceil(npc_reserve_mult * V_appraised - 1e-6))` (`0.90 * V`).
static func npc_reserve_of(gd: GameData, v_appraised: int) -> int:
	var mult: float = float(config(gd).get("npc_reserve_mult", 0.90))
	return maxi(1, int(ceil(mult * float(maxi(1, v_appraised)) - 1e-6)))


## Maximum allowed player reserve `max(listing_fee, floor(player_reserve_max_mult * V_appraised))` (`10 * V`).
static func player_reserve_max_of(gd: GameData, v_appraised: int) -> int:
	var fee: int = listing_fee_of(gd, v_appraised)
	var mult: float = float(config(gd).get("player_reserve_max_mult", 10.0))
	return maxi(fee, int(floor(mult * float(maxi(1, v_appraised)))))


## Returns a Dictionary `{region_id: true}` for every region whose Great Seat currently has an
## `"announced"` auction (`T-4..T-1`), used by `WorldMoney` to pause Formula J `s_spend` for living
## `realm >= 2` NPCs (market.md Rule 10 Ch. 2C, AC-MK-13d). Pure read-only.
static func s_spend_paused_regions(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null or db.count(TABLE) == 0:
		return out
	for raw_a in db.all(TABLE):
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		if str(auc.get("status", "")) != "announced":
			continue
		var is_gs: bool = bool(auc.get("is_great_seat", false))
		var pid: String = str(auc.get("place_id", ""))
		if not is_gs and pid != "":
			is_gs = str(db.get_record("places", pid).get("kind", "")) == "great_seat"
		if not is_gs:
			continue
		var rid: String = str(auc.get("region_id", ""))
		if rid == "" and pid != "":
			rid = str(db.get_record("places", pid).get("region_id", ""))
		if rid != "":
			out[rid] = true
	return out


## Per-sect seasonal cash cost (`stipends + cash_costs`) used for surplus treasury calculations (Formula F7).
static func sect_cost(db: WorldDB, sect_id: String) -> float:
	if db == null or sect_id == "":
		return 0.0
	var stip_rec: Dictionary = db.get_record(MoneyLedger.TABLE, "m_stipends")
	var by_s: Variant = stip_rec.get("by_sect", null)
	var stip: float = float((by_s as Dictionary).get(sect_id, 0.0)) if by_s is Dictionary else 0.0
	var srec: Dictionary = db.get_record("sects", sect_id)
	return stip + float(srec.get("cash_costs", 0.0))


## Initializes per-sect conserved Elder auction budgets `sect_auction_budget_rem[sid]` at fire time `T`
## (`floor(sect_support_frac * max(0.0, treasury - reserve_mult * sect_cost(sid)))` for active, non-Strained
## sects at Great-Seat Auctions; empty Dictionary at non-Great-Seat Auctions; market.md Formula F7).
static func init_sect_auction_budgets(gd: GameData, db: WorldDB, is_great_seat: bool) -> Dictionary:
	var out: Dictionary = {}
	if not is_great_seat or gd == null or db == null:
		return out
	var frac: float = float(config(gd).get("sect_support_frac", 0.15))
	var reserve_mult: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("reserve_mult", 4)) if gd.registry != null and gd.registry.has_file(WorldEconomy.FILE) else 4.0
	for s in db.all("sects"):
		if str(s.get("status", "")) != "active":
			continue
		var st_state: String = str(s.get("state", "steady"))
		if st_state == "strained" or st_state == "collapsing":
			continue
		var sid: String = str(s.get("id", ""))
		if sid == "":
			continue
		var tr: float = float(s.get("treasury", 0.0))
		var cost: float = sect_cost(db, sid)
		var surplus: float = maxf(0.0, tr - reserve_mult * cost)
		out[sid] = maxi(0, int(floor(frac * surplus)))
	return out


## Un-gated projected Great-Seat Elder sect support (`sect_support_est`), scoped strictly to `T-2`
## Stage-2A affordability pre-filtering or as the live remaining pool read before gating into `sect_support_2b`
## at fire time `T` (market.md Formula F7, AC-MK-13a). Always `0` when `npc.sect_id == consignor_sect_id`.
static func sect_support_est_of(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	sect_budgets_rem: Variant = null
) -> int:
	if not is_great_seat or npc.is_empty():
		return 0
	var rank: String = str(npc.get("sect_rank", ""))
	if rank != "truong_lao" and rank != "tong_chu":
		return 0
	var sid: String = str(npc.get("sect_id", ""))
	if sid == "" or sid == consignor_sect_id:
		return 0
	if sect_budgets_rem is Dictionary:
		return maxi(0, int((sect_budgets_rem as Dictionary).get(sid, 0)))
	if db == null:
		return 0
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty() or str(srec.get("status", "")) != "active":
		return 0
	var st_state: String = str(srec.get("state", "steady"))
	if st_state == "strained" or st_state == "collapsing":
		return 0
	var frac: float = float(config(gd).get("sect_support_frac", 0.15))
	var reserve_mult: float = float(gd.file(WorldEconomy.FILE).get("money", {}).get("reserve_mult", 4)) if gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE) else 4.0
	var tr: float = float(srec.get("treasury", 0.0))
	var surplus: float = maxf(0.0, tr - reserve_mult * sect_cost(db, sid))
	return maxi(0, int(floor(frac * surplus)))


## Exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated Great-Seat Elder sect support (`sect_support` / `sect_support_2b`,
## market.md Formula F7). Enforces `sect_support == 0` whenever `g_eval <= 0.0`, `fit_raw < 0.0`, or
## `npc.sect_id == consignor_sect_id`.
static func sect_support_gated(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	is_great_seat: bool,
	consignor_sect_id: String,
	g_eval: float,
	fit_raw: float,
	v_npc: int,
	cash_max: int,
	sect_budgets_rem: Variant = null
) -> int:
	if g_eval <= 0.0 or fit_raw < 0.0:
		return 0
	var est: int = sect_support_est_of(gd, db, npc, is_great_seat, consignor_sect_id, sect_budgets_rem)
	if est <= 0:
		return 0
	return mini(est, maxi(0, v_npc - cash_max))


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
		return {"fast": true, "tree": (obj as BuildGenerator)._tree}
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
	sect_budgets_rem: Variant = null
) -> Array:
	if gd == null or db == null or auc.is_empty() or lot.is_empty() or item.is_empty():
		return []
	var cfg: Dictionary = config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _consignor_sect_of(db, lot)
	var v_app: int = int(lot.get("v_appraised", _MarketAppraisal.v_appraised(gd, item)))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var afford_floor: int = int(floor(0.90 * float(maxi(reserve, int(floor(0.55 * float(v_app)))))))

	var cands: Array = []
	for npc in _regional_bidder_pool(db, auc, consignor_id):
		var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds)
		if not bool(s1.get("eligible", false)):
			continue
		var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc)
		var s_est: int = sect_support_est_of(gd, db, npc, is_gs, consignor_sect_id, sect_budgets_rem)
		var total_budget: int = cash_max + s_est
		if total_budget < afford_floor:
			continue
		cands.append({
			"npc": npc,
			"npc_id": str(npc.id),
			"fit_raw": float(s1.get("fit_raw", 0.0)),
			"cash_max": cash_max,
			"sect_support_est": s_est,
			"budget": total_budget,
			"target_slot": str(s1.get("target_slot", "")),
			"displaced_id": str(s1.get("displaced_id", "")),
		})
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var fa: float = float(a.fit_raw)
		var fb: float = float(b.fit_raw)
		if absf(fa - fb) > 1e-9:
			return fa > fb
		var ba: int = int(a.budget)
		var bb: int = int(b.budget)
		if ba != bb:
			return ba > bb
		return str(a.npc_id) < str(b.npc_id)
	)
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
	if gd == null or db == null or batch == null or db.count(TABLE) == 0:
		return 0
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	var target_fire: int = int(batch.season) + 2
	var game_seed: int = int(batch.game_seed)
	var added: int = 0

	var aucs: Array = []
	for raw_a in db.all(TABLE):
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("status", "")) == "announced" and int(a.get("fire_season", -1)) == target_fire:
				aucs.append(a)
	if aucs.is_empty():
		return 0
	aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	var baseline_cache: Dictionary = {}   # npc_id -> {baseline, build_a, prof_a} reused across lots & auctions
	for auc in aucs:
		var auc_id: String = str(auc.get("id", ""))
		var eval_cache: Dictionary = auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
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
			var finalists: Array = select_stage2a_finalists(gd, db, auc, lot, item)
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
		var auc: Dictionary = db.get_record(TABLE, str(g.auction_id))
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
	builds: BuildGenerator = null
) -> Array:
	if gd == null or db == null or auc.is_empty() or lot.is_empty():
		return []
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty():
		return []
	var cfg: Dictionary = config(gd)
	var k_max: int = maxi(1, int(cfg.get("K_bidders", 8)))
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var consignor_sect_id: String = _consignor_sect_of(db, lot)
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var kind: String = str(item.get("kind", ""))
	var eval_cache: Dictionary = auc.get("eval_cache", {}) as Dictionary if auc.get("eval_cache", null) is Dictionary else {}
	var use_rankings: bool = _MarketEval.rankings_enabled(gd)

	var entries: Array = []
	var pool: Array = _regional_bidder_pool(db, auc, consignor_id)

	if kind == "artifact":
		# Stage-2A fire-time evaluation with O(1) Stage-1 slot-dominance re-gate (zero live mirror re-runs).
		var cached_npcs: Dictionary = {}
		for npc in pool:
			var nid: String = str(npc.id)
			var ck: String = "%s|%s" % [nid, item_id]
			if eval_cache.has(ck):
				cached_npcs[nid] = npc
		var candidates: Array = []
		if not cached_npcs.is_empty():
			for nid in cached_npcs:
				candidates.append(cached_npcs[nid])
		else:
			# Off-screen / rankings-off fallback: select Stage-2A finalists with proxy g_eval.
			for fin in select_stage2a_finalists(gd, db, auc, lot, item, builds, sect_budgets_rem):
				candidates.append(fin.npc)
		for npc in candidates:
			var nid: String = str(npc.id)
			var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds)
			var fit_raw: float = float(s1.get("fit_raw", 0.0))
			var g_eval: float = 0.0
			var dominated: bool = not bool(s1.get("eligible", false))
			if not dominated:
				var ck: String = "%s|%s" % [nid, item_id]
				if eval_cache.has(ck) and eval_cache[ck] is Dictionary:
					g_eval = float((eval_cache[ck] as Dictionary).get("g_eval", 0.0))
				elif not use_rankings:
					g_eval = clampf(fit_raw * 0.50, 0.0, 0.70)
				else:
					g_eval = clampf(fit_raw * 0.50, 0.0, 0.70)
			else:
				# O(1) Stage-1 slot-dominance re-gate sets g_eval = 0.0 with zero mirror duels (R3-R7).
				g_eval = 0.0
			var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id)
			var v_npc: int = int(wtp.get("v_npc", 0))
			var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc)
			var s_sup: int = sect_support_gated(gd, db, npc, is_gs, consignor_sect_id, g_eval, fit_raw, v_npc, cash_max, sect_budgets_rem)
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
		# Stage-2B O(1) fire-time evaluation over ALL regional candidates, strictly filtering
		# WTP_eff >= lot.reserve with exact g_eval > 0.0 AND fit_raw >= 0.0-gated sect_support_2b
		# BEFORE K_bidders = 8 truncation (R4-B2, R5-B1).
		for npc in pool:
			var nid: String = str(npc.id)
			var s1: Dictionary = _MarketEval.stage1_usability_and_fit(gd, db, npc, item, builds)
			var fit_raw: float = float(s1.get("fit_raw", 0.0))
			var g_eval: float = 0.0
			if bool(s1.get("eligible", false)):
				if s1.has("companion_g_eval"):
					g_eval = float(s1.get("companion_g_eval", 0.0))
				else:
					g_eval = _MarketEval.eval_stage2b(gd, db, npc, item, fit_raw, builds)
			var wtp: Dictionary = _MarketEval.compute_wtp(gd, db, npc, item, "auction", s_abs, g_eval, fit_raw, consignor_id)
			var v_npc: int = int(wtp.get("v_npc", 0))
			var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc)
			var s_sup_2b: int = sect_support_gated(gd, db, npc, is_gs, consignor_sect_id, g_eval, fit_raw, v_npc, cash_max, sect_budgets_rem)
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


# --- World Tick Scheduling & Open-Window Transition -------------------------------

## Seasonal world-tick auction maintenance (called inside `WorldTicker.tick()` S7 strictly AFTER
## `WorldMoney.season()`):
## 1. Cancels auctions whose holding/market sect fell (`Closed`).
## 2. Announces new staggered auctions `auction_announce_seasons = 4` seasons ahead on active
##    on-continent `great_seat` and `city` markets (`0` off-continent auctions).
## 3. Transitions `"announced"` auctions with `fire_season == s_abs` to `"open"` (NEVER auto-resolving
##    player-involved auctions inside `WorldTicker.tick()`; in headless non-player ticks with
##    `player_id == ""`, resolves NPC/House-only auctions cleanly).
static func tick_world_season(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	year: int,
	season: int,
	game_seed: int,
	player_id: String = "",
	builds: BuildGenerator = null
) -> Array:
	var news: Array = []
	if gd == null or db == null or db.count(WorldEconomy.TABLE) == 0:
		return news
	var cfg: Dictionary = config(gd)
	var stagger_mod: int = maxi(1, int(cfg.get("stagger_mod", 16)))
	var announce_lead: int = maxi(1, int(cfg.get("auction_announce_seasons", 4)))
	var s_abs: int = MapChange.abs_season(year, season)

	# 1. Pre-fire sweep: cancel fallen-sect auctions & dead NPC consignor lots.
	for raw_a in db.all(TABLE).duplicate():
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		if _is_venue_closed(db, str(auc.get("place_id", ""))):
			cancel_auction(db, str(auc.id), null, "sect_fallen")
			news.append(_log_auction_news(db, year, season, "auction_cancelled", auc,
				"The scheduled Auction at %s was cancelled after its holding sect fell." % str(auc.get("place_name", auc.get("place_id", "")))))
		else:
			_sweep_dead_npc_lots(db, auc)

	# 2. Announce staggered auctions `announce_lead` (4) seasons ahead.
	var target_fire: int = s_abs + announce_lead
	var venues: Array = []
	for p in db.all("places"):
		if not bool(p.get("market", false)):
			continue
		var pk: String = str(p.get("kind", ""))
		if pk != "great_seat" and pk != "city":
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or _is_venue_closed(db, pid):
			continue
		if is_scheduled_season(pid, target_fire, stagger_mod):
			venues.append(p)
	venues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	for p in venues:
		var pid: String = str(p.id)
		if _find_auction(db, pid, target_fire) != "":
			continue
		var auc_id: String = _create_announced_auction(gd, db, p, s_abs, target_fire, spy, game_seed, builds)
		if auc_id != "":
			var auc: Dictionary = db.get_record(TABLE, auc_id)
			news.append(_log_auction_news(db, year, season, "auction_announced", auc,
				"%s announced a Periodic Auction opening in %d seasons (%d lots)." % [
					str(auc.get("place_name", pid)), announce_lead, Array(auc.get("lots", [])).size()
				]))

	# 3. Transition scheduled `"announced"` auctions with `fire_season == s_abs` to `"open"`.
	var to_open: Array = []
	for raw_a in db.all(TABLE):
		if raw_a is Dictionary:
			var auc: Dictionary = raw_a as Dictionary
			if str(auc.get("status", "")) == "announced" and int(auc.get("fire_season", -1)) == s_abs:
				to_open.append(auc)
	to_open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	for auc in to_open:
		_sweep_dead_npc_lots(db, auc)
		auc["status"] = "open"
		news.append(_log_auction_news(db, year, season, "auction_opened", auc,
			"The Periodic Auction at %s is now open this season." % str(auc.get("place_name", auc.get("place_id", "")))))

		# Headless non-player world ticks (player_id == ""): resolve NPC/House-only auctions immediately.
		# When a live player exists (player_id != ""), NEVER auto-resolve inside WorldTicker.tick()
		# (ADR-0014, R3-B2): GameSession._pass_season() resolves still-"open" auctions at end of T
		# via MoneyLedger.new(db, player).
		if player_id == "" and money != null and not _auction_has_player_lot(auc, player_id):
			resolve_auction_npc_only(gd, db, money, null, auc, s_abs, false, builds)

	return news


## Auto-resolves every still-`"open"` auction with `fire_season <= s_abs` at the end of season `T`
## inside `GameSession._pass_season()` strictly BEFORE `season += 1` and `WorldTicker.tick()`, using
## `MoneyLedger.new(db, player)` so live `player.linh_thach` is credited directly (`gap == 0`) and
## unsold/overflow lots route via `db.set_owner()` to `"claim:<place_id>:<player_id>"` (AC-MK-13e).
static func auto_resolve_open_auctions(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	s_abs: int,
	_game_seed: int = 0,
	builds: BuildGenerator = null
) -> Dictionary:
	var out := {"resolved_count": 0, "auction_ids": [], "notices": [], "results": []}
	if gd == null or db == null or money == null or db.count(TABLE) == 0:
		return out
	var open_aucs: Array = []
	for raw_a in db.all(TABLE):
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("status", "")) == "open" and int(a.get("fire_season", 999999)) <= s_abs:
				open_aucs.append(a)
	open_aucs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	for auc in open_aucs:
		if _is_venue_closed(db, str(auc.get("place_id", ""))):
			cancel_auction(db, str(auc.id), player, "sect_fallen")
			continue
		var res: Dictionary = resolve_auction_npc_only(gd, db, money, player, auc, s_abs, false, builds)
		out.resolved_count = int(out.resolved_count) + 1
		(out.auction_ids as Array).append(str(auc.id))
		(out.results as Array).append(res)
		for nl in Array(res.get("notices", [])):
			(out.notices as Array).append(str(nl))
	return out


## Drains any deferred fallen-sect auction refund queued on the player's DB record during `WorldTicker.tick()`
## onto live `player.linh_thach` so `sync_player()` never overwrites it.
static func reconcile_player_refunds(db: WorldDB, player: Character) -> int:
	if db == null or player == null:
		return 0
	var p_rec: Dictionary = db.get_record("people", player.id)
	if p_rec.is_empty() or not p_rec.has(PENDING_REFUND_KEY):
		return 0
	var delta: int = maxi(0, int(p_rec.get(PENDING_REFUND_KEY, 0)))
	p_rec.erase(PENDING_REFUND_KEY)
	if delta > 0:
		player.linh_thach += delta
		p_rec["linh_thach"] = player.linh_thach
	return delta


# --- Player Consignment & Cancellation --------------------------------------------

## Consigns one unit (`qty == 1` atomic split) of [param item_id] to announced auction [param auction_id]
## (0 seasons, Look-only locked by caller). Escrows `reserved_listing_fee` on player side (`0` MoneyLedger
## call yet), enforces `consign_max_lots = 2`, `T-1` cutoff, `player_reserve ∈ [listing_fee, max(listing_fee,
## 10 * V_appraised)]`, and triggers thread-safe `WorkerThreadPool` mirror eval for late `T-2`/`T-1` artifacts.
static func consign_item(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	auction_id: String,
	item_id: String,
	player_reserve: int,
	s_abs: int,
	game_seed: int,
	confirmed_flags: Dictionary = {},
	builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or c == null:
		return {"ok": false, "reason": "invalid_args", "message": "Auction consignment unavailable."}
	if db.count(WorldEconomy.TABLE) == 0:
		return {"ok": false, "reason": "off_continent", "message": "Periodic Auctions operate only on the continent."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction not found."}
	if str(auc.get("place_id", "")) != place_id:
		return {"ok": false, "reason": "wrong_place", "message": "Travel to %s to consign to this Auction." % str(auc.get("place_name", auc.get("place_id", "")))}
	var fire_s: int = int(auc.get("fire_season", -1))
	if str(auc.get("status", "")) != "announced" or s_abs >= fire_s:
		return {"ok": false, "reason": "consign_closed", "message": "Consignment closed before opening season."}

	var cfg: Dictionary = config(gd)
	var max_lots: int = maxi(1, int(cfg.get("consign_max_lots", 2)))
	var cur_player_lots: int = 0
	for raw_l in Array(auc.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("consignor_id", "")) == c.id and str((raw_l as Dictionary).get("status", "pending")) == "pending":
			cur_player_lots += 1
	if cur_player_lots >= max_lots:
		return {"ok": false, "reason": "consign_limit_reached", "message": "You may consign at most %d lots per Auction." % max_lots}

	var mkt := Market.new(gd, db, ItemFactory.new(gd))
	var vchk: Dictionary = mkt.validate_outbound_item(c, place_id, item_id, true)
	if not bool(vchk.ok):
		return {"ok": false, "reason": str(vchk.reason), "message": str(vchk.message)}
	var item: Dictionary = vchk.item
	if not _MarketAppraisal.is_non_fungible(gd, item):
		return {"ok": false, "reason": "not_tier2", "message": "Only Tier-2 non-fungible treasures can be consigned to an Auction."}
	if _MarketPavilion.is_t2_low_grade_junk(gd, item):
		return {"ok": false, "reason": "t2_low_grade_junk", "message": "Low-grade Tier-2 gear is not accepted by the Auction House."}

	# Unbound Natal Treasure confirmation (Rule 7).
	var is_natal: bool = bool(vchk.get("is_natal", false))
	var all_ok: bool = bool(confirmed_flags.get("all", false))
	if is_natal and not all_ok and not bool(confirmed_flags.get("natal_treasure", false)):
		return {
			"ok": false,
			"needs_confirm": true,
			"reason": "confirm_required",
			"warnings": ["natal_treasure"],
			"natal_seasons": int(vchk.get("natal_seasons", 0)),
			"message": "Confirm breaking Natal Treasure bond to consign %s." % str(item.get("name", item_id)),
		}

	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var listing_fee: int = listing_fee_of(gd, v_app)
	var max_res: int = player_reserve_max_of(gd, v_app)
	if player_reserve < listing_fee or player_reserve > max_res:
		return {
			"ok": false,
			"reason": "invalid_reserve",
			"min_reserve": listing_fee,
			"max_reserve": max_res,
			"message": "Reserve must be between %d and %d spirit stones." % [listing_fee, max_res],
		}
	if c.linh_thach < listing_fee:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"listing_fee": listing_fee,
			"message": "You need %d spirit stones for the listing deposit." % listing_fee,
		}

	# Commit: break Natal bond if applicable, split qty == 1 atomically, escrow deposit & custody.
	if is_natal:
		c.natal_item_id = ""
		c.nurtured_id = ""
		c.natal_seasons = 0
		c.natal_paused = false
		var p_nat: Dictionary = db.get_record("people", c.id)
		if not p_nat.is_empty():
			p_nat["natal_item_id"] = ""
			p_nat["nurtured_id"] = ""
			p_nat["natal_seasons"] = 0
			p_nat["natal_paused"] = false

	var lot_item: Dictionary = _MarketAppraisal.split_single_unit(db, item)
	var lot_item_id: String = str(lot_item.id)
	c.linh_thach -= listing_fee
	var prec: Dictionary = db.get_record("people", c.id)
	if not prec.is_empty():
		prec["linh_thach"] = c.linh_thach

	db.set_owner(lot_item, auction_owner(auction_id))
	lot_item["consigned"] = true
	lot_item["consignor_id"] = c.id
	lot_item["consigned_auction_id"] = auction_id

	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var lot_num: int = int(auc.get("_next_lot_seq", lots.size())) + 1
	auc["_next_lot_seq"] = lot_num
	var lot := {
		"lot_id": "lot_%d" % lot_num,
		"item_id": lot_item_id,
		"consignor_id": c.id,
		"consignor_sect_id": c.sect_id,
		"source": "player",
		"v_appraised": v_app,
		"reserve": player_reserve,
		"listing_fee": listing_fee,
		"reserved_listing_fee": listing_fee,
		"hammer": 0,
		"winner_id": "",
		"status": "pending",
	}
	lots.append(lot)
	auc["lots"] = lots

	# Late T-2 / T-1 player consignment: precompute mirror duels via thread-safe WorkerThreadPool.
	var late_evals: int = 0
	if str(lot_item.get("kind", "")) == "artifact" and s_abs >= fire_s - 2:
		late_evals = precompute_late_lot_mirrors(gd, db, auc, lot, game_seed, builds)

	return {
		"ok": true,
		"reason": "",
		"auction_id": auction_id,
		"lot_id": str(lot.lot_id),
		"item_id": lot_item_id,
		"v_appraised": v_app,
		"reserve": player_reserve,
		"listing_fee": listing_fee,
		"reserved_listing_fee": listing_fee,
		"late_mirror_evals": late_evals,
		"message": "Consigned %s (reserve %d, deposit %d)." % [str(lot_item.get("name", lot_item_id)), player_reserve, listing_fee],
	}


## Cancels a pending player consignment before the auction opens (`0` penalty, restores `reserved_listing_fee`
## directly without any `MoneyLedger` call and returns item via `db.set_owner()`).
static func cancel_consignment(db: WorldDB, c: Character, auction_id: String, item_id: String) -> Dictionary:
	if db == null or c == null:
		return {"ok": false, "reason": "invalid_args", "message": "Cancel consignment unavailable."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction not found."}
	if str(auc.get("status", "")) != "announced":
		return {"ok": false, "reason": "auction_already_open", "message": "Cannot cancel once the Auction has opened."}
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var found_idx: int = -1
	for i in lots.size():
		if lots[i] is Dictionary:
			var l: Dictionary = lots[i] as Dictionary
			if str(l.get("item_id", "")) == item_id and str(l.get("consignor_id", "")) == c.id and str(l.get("status", "pending")) == "pending":
				found_idx = i
				break
	if found_idx < 0:
		return {"ok": false, "reason": "lot_not_found", "message": "Consigned lot not found."}
	var lot: Dictionary = lots[found_idx] as Dictionary
	var refund: int = int(lot.get("reserved_listing_fee", 0))
	if refund > 0:
		c.linh_thach += refund
		var prec: Dictionary = db.get_record("people", c.id)
		if not prec.is_empty():
			prec["linh_thach"] = c.linh_thach
		lot["reserved_listing_fee"] = 0
	var item: Dictionary = db.get_record("items", item_id)
	if not item.is_empty():
		item.erase("consigned")
		item.erase("consignor_id")
		item.erase("consigned_auction_id")
		db.set_owner(item, c.id)
	lots.remove_at(found_idx)
	auc["lots"] = lots
	return {
		"ok": true,
		"reason": "",
		"item_id": item_id,
		"refund": refund,
		"message": "Cancelled consignment and refunded %d spirit stones." % refund,
	}


## Cancels an entire `"announced"` or `"open"` auction (e.g., holding sect fell), restoring all pending
## `reserved_listing_fee` deposits (both live [param player] and DB) and returning all consigned items.
static func cancel_auction(db: WorldDB, auction_id: String, player: Character = null, reason: String = "cancelled") -> Dictionary:
	if db == null:
		return {"ok": false, "refunded": 0, "returned_items": []}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "refunded": 0, "returned_items": []}
	var st: String = str(auc.get("status", ""))
	if st == "settled" or st == "cancelled":
		return {"ok": true, "refunded": 0, "returned_items": []}
	var place_id: String = str(auc.get("place_id", ""))
	var total_refund: int = 0
	var returned: Array = []
	for raw_l in Array(auc.get("lots", [])):
		if not (raw_l is Dictionary):
			continue
		var lot: Dictionary = raw_l as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var cid: String = str(lot.get("consignor_id", ""))
		var iid: String = str(lot.get("item_id", ""))
		var rfee: int = int(lot.get("reserved_listing_fee", 0))
		if rfee > 0 and cid != "":
			_refund_person_deposit(db, cid, rfee, player)
			total_refund += rfee
			lot["reserved_listing_fee"] = 0
		var item: Dictionary = db.get_record("items", iid)
		if not item.is_empty():
			item.erase("consigned")
			item.erase("consignor_id")
			item.erase("consigned_auction_id")
			if cid == "":
				if str(item.get("pavilion_source", "")) == "pawned":
					db.set_owner(item, _MarketPavilion.vault_owner(place_id))
				else:
					db.remove("items", iid)
			else:
				var crec: Dictionary = db.get_record("people", cid)
				var is_player_c: bool = (player != null and cid == player.id) or bool(crec.get("is_player", false))
				if is_player_c:
					var at_venue: bool = (player != null and player.location_id == place_id) or str(crec.get("location_id", "")) == place_id
					db.set_owner(item, cid if at_venue else claim_owner(place_id, cid))
				elif not crec.is_empty() and bool(crec.get("alive", false)):
					db.set_owner(item, cid)
				else:
					db.set_owner(item, place_id)
					db.mark_lost(item, true)
				returned.append(iid)
		lot["status"] = "cancelled"
	auc["status"] = "cancelled"
	auc["cancel_reason"] = reason
	auc["live_state"] = {}
	return {"ok": true, "refunded": total_refund, "returned_items": returned}


# --- Player-Attended Turn-Stepped English Bidding ---------------------------------

## Enters an `"open"` auction at the player's current settlement in `0` seasons (AC-MK-13d, AC-MK-13e).
static func auction_enter(
	gd: GameData,
	db: WorldDB,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or player == null:
		return {"ok": false, "reason": "invalid_args", "message": "Cannot enter auction."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction not found."}
	if str(auc.get("status", "")) != "open":
		return {"ok": false, "reason": "auction_not_open", "message": "This Auction is not open right now."}
	var place_id: String = str(auc.get("place_id", ""))
	if player.location_id != place_id:
		return {"ok": false, "reason": "wrong_place", "message": "You must be at %s to attend this Auction." % str(auc.get("place_name", place_id))}
	var mkt := Market.new(gd, db, ItemFactory.new(gd))
	var acc: Dictionary = mkt.market_access_check(place_id, player.sect_id)
	if not bool(acc.ok):
		return {"ok": false, "reason": str(acc.reason), "message": str(acc.message)}

	_sweep_dead_npc_lots(db, auc)
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	if not bool(ls.get("active", false)):
		var is_gs: bool = bool(auc.get("is_great_seat", false))
		ls = {
			"active": true,
			"lot_idx": 0,
			"sect_budgets_rem": init_sect_auction_budgets(gd, db, is_gs),
			"leader_id": "",
			"current_bid": 0,
			"player_passed": false,
			"bidders": [],
			"log": [],
		}
		auc["live_state"] = ls
		_advance_to_next_pending_lot(gd, db, player, auc, s_abs, builds)
	return {
		"ok": true,
		"reason": "",
		"auction_id": auction_id,
		"status": str(auc.get("status", "")),
		"live_state": (auc.get("live_state", {}) as Dictionary).duplicate(true),
		"message": "Entered the Auction at %s." % str(auc.get("place_name", place_id)),
	}


## Submits a player bid during turn-stepped English bidding (0 seasons; market.md Formula F8, AC-MK-13d).
## Enforces: consignor cannot bid; opening bid >= reserve when `leader == ""`; partial raises strictly
## restricted to exact All-In (`current_bid < max_affordable < current_bid + step`); tie-break
## `(existing leader, player, npc_id asc)`. Runs one NPC response step; settles immediately if unchallenged.
static func auction_bid(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	bid_amount: int,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or money == null or player == null:
		return {"ok": false, "reason": "invalid_args", "message": "Cannot place bid."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty() or str(auc.get("status", "")) != "open":
		return {"ok": false, "reason": "auction_not_open", "message": "Auction is not open."}
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	if not bool(ls.get("active", false)):
		return {"ok": false, "reason": "not_attending", "message": "Enter the Auction before bidding."}
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var lot_idx: int = int(ls.get("lot_idx", 0))
	if lot_idx < 0 or lot_idx >= lots.size():
		return {"ok": false, "reason": "no_active_lot", "message": "No active lot."}
	var lot: Dictionary = lots[lot_idx] as Dictionary
	if str(lot.get("status", "pending")) != "pending":
		return {"ok": false, "reason": "lot_already_settled", "message": "This lot has already closed."}
	if str(lot.get("consignor_id", "")) == player.id:
		return {"ok": false, "reason": "consignor_cannot_bid", "message": "You cannot bid on your own consigned lot."}
	if bool(ls.get("player_passed", false)):
		return {"ok": false, "reason": "already_passed", "message": "You already passed on this lot."}

	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	# Spendable cash strictly excludes reserved_listing_fee still locked on later consigned lots!
	var max_affordable: int = maxi(0, player.linh_thach)

	if bid_amount > max_affordable:
		return {"ok": false, "reason": "insufficient_stones", "max_affordable": max_affordable, "message": "You only have %d spendable spirit stones." % max_affordable}

	if leader_id == "":
		if bid_amount < reserve:
			return {"ok": false, "reason": "below_reserve", "reserve": reserve, "message": "Opening bid must be at least %d." % reserve}
	else:
		if leader_id == player.id:
			return {"ok": false, "reason": "already_leader", "message": "You already hold the highest bid."}
		if bid_amount <= current_bid:
			return {"ok": false, "reason": "bid_too_low", "current_bid": current_bid, "message": "Bid must exceed current bid (%d)." % current_bid}
		var min_raise: int = current_bid + bid_step(gd, current_bid)
		var is_all_in: bool = (bid_amount == max_affordable and current_bid < max_affordable and max_affordable < min_raise)
		if bid_amount < min_raise and not is_all_in:
			return {
				"ok": false,
				"reason": "illegal_partial_raise",
				"min_raise": min_raise,
				"max_affordable": max_affordable,
				"message": "Raise must be at least %d (or exact All-In %d)." % [min_raise, max_affordable],
			}

	ls["leader_id"] = player.id
	ls["current_bid"] = bid_amount
	(ls["log"] as Array).append({"bidder_id": player.id, "amount": bid_amount, "all_in": bid_amount == max_affordable and leader_id != "" and bid_amount < current_bid + bid_step(gd, current_bid)})

	# NPC response round.
	var npc_raised: Dictionary = _step_one_npc_response(gd, ls, reserve)
	if not npc_raised.is_empty():
		return {
			"ok": true,
			"reason": "",
			"lot_settled": false,
			"leader_id": str(ls.leader_id),
			"current_bid": int(ls.current_bid),
			"npc_response": npc_raised,
			"live_state": ls.duplicate(true),
			"message": "%s raised to %d." % [str(npc_raised.get("name", npc_raised.get("npc_id", ""))), int(ls.current_bid)],
		}

	# No NPC can raise above player -> player wins Lot i immediately!
	var winner_info := {"npc_id": player.id, "is_player": true, "cash_max": player.linh_thach, "sect_id": "", "g_eval": 0.0, "fit_raw": 0.0}
	var settled: Dictionary = _settle_lot(gd, db, money, player, auc, lot, winner_info, int(ls.current_bid), s_abs, ls.sect_budgets_rem, true)
	ls["lot_idx"] = lot_idx + 1
	_advance_to_next_pending_lot(gd, db, player, auc, s_abs, builds)
	return {
		"ok": true,
		"reason": "",
		"lot_settled": true,
		"settlement": settled,
		"auction_status": str(auc.get("status", "")),
		"live_state": (auc.get("live_state", {}) as Dictionary).duplicate(true),
		"message": "Won lot for %d spirit stones." % int(settled.get("hammer", 0)),
	}


## Player passes on the active lot (or steps a Consignor Spectator lot), resolving NPC bidding to completion,
## settling Lot `i`, and advancing to Lot `i+1` (applying `O(1)` Stage-1 slot-dominance re-gate).
static func auction_pass(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or money == null or player == null:
		return {"ok": false, "reason": "invalid_args", "message": "Cannot pass."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty() or str(auc.get("status", "")) != "open":
		return {"ok": false, "reason": "auction_not_open", "message": "Auction is not open."}
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	if not bool(ls.get("active", false)):
		return {"ok": false, "reason": "not_attending", "message": "Enter the Auction first."}
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var lot_idx: int = int(ls.get("lot_idx", 0))
	if lot_idx < 0 or lot_idx >= lots.size():
		return {"ok": false, "reason": "no_active_lot", "message": "No active lot."}
	var lot: Dictionary = lots[lot_idx] as Dictionary
	if str(lot.get("status", "pending")) != "pending":
		return {"ok": false, "reason": "lot_already_settled", "message": "Lot already settled."}

	ls["player_passed"] = true
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var bidders: Array = Array(ls.get("bidders", []))
	var winner_info: Dictionary = {}
	var hammer: int = 0

	if str(ls.get("leader_id", "")) == "":
		# No bids placed yet: resolve via exact F8 NPC-only clearing.
		var clear_res: Dictionary = _clear_npc_only(gd, bidders, reserve)
		winner_info = clear_res.winner
		hammer = int(clear_res.hammer)
	else:
		# Bidding already active: step remaining NPC responses deterministically until convergence.
		var guard: int = 0
		while guard < 10000:
			guard += 1
			var resp: Dictionary = _step_one_npc_response(gd, ls, reserve)
			if resp.is_empty():
				break
		var win_id: String = str(ls.get("leader_id", ""))
		hammer = int(ls.get("current_bid", 0))
		if win_id == player.id:
			winner_info = {"npc_id": player.id, "is_player": true, "cash_max": player.linh_thach, "sect_id": "", "g_eval": 0.0, "fit_raw": 0.0}
		else:
			for b in bidders:
				if str(b.get("npc_id", "")) == win_id:
					winner_info = b
					break

	var settled: Dictionary = _settle_lot(gd, db, money, player, auc, lot, winner_info, hammer, s_abs, ls.sect_budgets_rem, true)
	ls["lot_idx"] = lot_idx + 1
	_advance_to_next_pending_lot(gd, db, player, auc, s_abs, builds)
	return {
		"ok": true,
		"reason": "",
		"lot_settled": true,
		"settlement": settled,
		"auction_status": str(auc.get("status", "")),
		"live_state": (auc.get("live_state", {}) as Dictionary).duplicate(true),
		"message": "Lot settled (%s)." % str(settled.get("status", "")),
	}


## Player leaves an open auction early (`Back to map`): clears the active lot and all remaining pending lots
## immediately via NPC-only clearing using [param money] (`MoneyLedger.new(db, player)`), marking the
## auction `"settled"` (AC-MK-13e).
static func auction_leave(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auction_id: String,
	s_abs: int,
	builds: BuildGenerator = null
) -> Dictionary:
	if gd == null or db == null or money == null or player == null:
		return {"ok": false, "reason": "invalid_args", "message": "Cannot leave auction."}
	var auc: Dictionary = db.get_record(TABLE, auction_id)
	if auc.is_empty():
		return {"ok": false, "reason": "unknown_auction", "message": "Auction not found."}
	if str(auc.get("status", "")) != "open":
		return {"ok": true, "reason": "", "settled_lots": [], "message": "Auction already closed."}
	var res: Dictionary = resolve_auction_npc_only(gd, db, money, player, auc, s_abs, false, builds)
	res["ok"] = true
	res["message"] = "Left the Auction; remaining lots settled."
	return res


## Resolves all remaining pending lots of [param auc] sequentially via NPC-only clearing (respecting any
## active `live_state.sect_budgets_rem` and active `live_state.leader_id` if player left mid-lot).
static func resolve_auction_npc_only(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auc: Dictionary,
	s_abs: int,
	player_present: bool = false,
	builds: BuildGenerator = null
) -> Dictionary:
	_sweep_dead_npc_lots(db, auc)
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary if auc.get("live_state", null) is Dictionary else {}
	var is_gs: bool = bool(auc.get("is_great_seat", false))
	var sect_budgets_rem: Dictionary
	if bool(ls.get("active", false)) and ls.get("sect_budgets_rem", null) is Dictionary:
		sect_budgets_rem = ls["sect_budgets_rem"] as Dictionary
	else:
		sect_budgets_rem = init_sect_auction_budgets(gd, db, is_gs)

	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var settled_lots: Array = []
	var notices: Array = []
	var active_lot_idx: int = int(ls.get("lot_idx", -1)) if bool(ls.get("active", false)) else -1

	for i in lots.size():
		if not (lots[i] is Dictionary):
			continue
		var lot: Dictionary = lots[i] as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var reserve: int = maxi(1, int(lot.get("reserve", 1)))
		var finalists: Array
		var winner_info: Dictionary = {}
		var hammer: int = 0
		if i == active_lot_idx and str(ls.get("leader_id", "")) != "":
			# Player left mid-lot while someone already held the lead: finish English stepping.
			finalists = Array(ls.get("bidders", []))
			var guard: int = 0
			while guard < 10000:
				guard += 1
				if _step_one_npc_response(gd, ls, reserve).is_empty():
					break
			var win_id: String = str(ls.get("leader_id", ""))
			hammer = int(ls.get("current_bid", 0))
			if player != null and win_id == player.id:
				winner_info = {"npc_id": player.id, "is_player": true, "cash_max": player.linh_thach, "sect_id": "", "g_eval": 0.0, "fit_raw": 0.0}
			else:
				for b in finalists:
					if str(b.get("npc_id", "")) == win_id:
						winner_info = b
						break
		else:
			finalists = select_lot_finalists(gd, db, auc, lot, s_abs, sect_budgets_rem, builds)
			var clr: Dictionary = _clear_npc_only(gd, finalists, reserve)
			winner_info = clr.winner
			hammer = int(clr.hammer)

		var sres: Dictionary = _settle_lot(gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present)
		settled_lots.append(sres)
		if str(sres.get("notice", "")) != "":
			notices.append(str(sres.notice))

	auc["status"] = "settled"
	auc["settled_season"] = s_abs
	auc["live_state"] = {"active": false, "sect_budgets_rem": sect_budgets_rem}
	return {
		"auction_id": str(auc.get("id", "")),
		"place_id": str(auc.get("place_id", "")),
		"settled_lots": settled_lots,
		"notices": notices,
	}


# --- Place Claim Box & Death Cleanup Hooks ----------------------------------------

## Returns non-destroyed items in [param person_id]'s Place Claim Box at [param place_id].
static func claim_box_items(db: WorldDB, place_id: String, person_id: String) -> Array:
	if db == null or place_id == "" or person_id == "":
		return []
	var out: Array = []
	for it in db.items_of(claim_owner(place_id, person_id)):
		if not (it.has("destroyed_year") and it.get("destroyed_year", null) != null):
			out.append(it)
	return out


## Returns `{place_id: Array[item]}` across ALL `"claim:<place_id>:<person_id>"` buckets in [param db].
static func all_claim_boxes_for(db: WorldDB, person_id: String) -> Dictionary:
	var out: Dictionary = {}
	if db == null or person_id == "":
		return out
	# Ensure WorldDB._owner_ix is built before scanning keys.
	if not db._ix_on:
		db.items_of("")
	var suffix: String = ":" + person_id
	for raw_owner in db._owner_ix.keys():
		var owner_s: String = str(raw_owner)
		if not owner_s.begins_with(CLAIM_OWNER_PREFIX) or not owner_s.ends_with(suffix):
			continue
		var mid: String = owner_s.substr(CLAIM_OWNER_PREFIX.length(), owner_s.length() - CLAIM_OWNER_PREFIX.length() - suffix.length())
		if mid == "":
			continue
		var items_here: Array = claim_box_items(db, mid, person_id)
		if not items_here.is_empty():
			out[mid] = items_here
	return out


## Collects items from `"claim:<place_id>:<c.id>"` into the player's inventory (0 seasons).
## Works EVEN when the market is Embargoed (`openness == 0`) or Closed (AC-MK-13e, AC-MK-08c).
## Enforces `AC-TG-45` carry capacity atomically (refusing the batch without mutating if total weight exceeds cap).
static func collect_claim_box(
	gd: GameData,
	db: WorldDB,
	c: Character,
	place_id: String,
	item_ids: Array = []
) -> Dictionary:
	if gd == null or db == null or c == null or place_id == "":
		return {"ok": false, "reason": "invalid_args", "collected_ids": [], "message": "Claim Box unavailable."}
	if c.location_id != place_id:
		return {"ok": false, "reason": "wrong_place", "collected_ids": [], "message": "Travel to %s to collect from its Claim Box." % place_id}
	var avail: Array = claim_box_items(db, place_id, c.id)
	if avail.is_empty():
		return {"ok": false, "reason": "claim_box_empty", "collected_ids": [], "message": "Your Claim Box here is empty."}

	var wanted: Array = []
	if item_ids.is_empty():
		wanted = avail
	else:
		var avail_map: Dictionary = {}
		for it in avail:
			avail_map[str(it.id)] = it
		for raw_id in item_ids:
			var sid: String = str(raw_id)
			if not avail_map.has(sid):
				return {"ok": false, "reason": "item_not_in_claim_box", "collected_ids": [], "message": "Item %s is not in this Claim Box." % sid}
			wanted.append(avail_map[sid])

	var cur_wt: int = Market.cargo_weight(gd, db, c.id)
	var cap: int = Market.cargo_capacity(gd, db, c.id)
	var add_wt: int = 0
	for it in wanted:
		add_wt += Market.item_weight_unit(gd, it) * maxi(1, int(it.get("qty", 1)))
	if cur_wt + add_wt > cap:
		return {
			"ok": false,
			"reason": "cargo_full",
			"collected_ids": [],
			"cargo_weight": cur_wt,
			"add_weight": add_wt,
			"cargo_capacity": cap,
			"message": "Carry capacity exceeded (%d + %d > %d)." % [cur_wt, add_wt, cap],
		}

	var collected: Array = []
	for it in wanted:
		db.set_owner(it, c.id)
		collected.append(str(it.id))
	return {
		"ok": true,
		"reason": "",
		"collected_ids": collected,
		"message": "Collected %d item(s) from the Claim Box." % collected.size(),
	}


## Pre-death auction & Claim Box cleanup (market.md Rule 10 Ch. 2C, AC-MK-13e, R3-B3, R4-N5).
## MUST be called strictly BEFORE `_settle_player_purse()` (`game_session.gd`) and strictly BEFORE
## `estate_at_death` / `WorldMoney.settle_death()` (`world_ticker.gd`):
## 1. Cancels all pending consigned lots owned by [param person_id] across BOTH `"announced"` and `"open"`
##    auctions, refunding `lot.reserved_listing_fee` onto BOTH live [param player] (when non-null) and DB.
## 2. Returns consigned items via `db.set_owner(item, person_id)`.
## 3. Sweeps ALL `"claim:*:<person_id>"` Place Claim Box items via `db.set_owner(item, person_id)` so
##    `db.items_on_death` / Continue estate holding inherits or drops them with `0` orphans.
static func on_person_death(db: WorldDB, person_id: String, player: Character = null) -> Dictionary:
	var out := {"cancelled_lots": 0, "refunded_fee": 0, "returned_consigned": [], "swept_claim_items": []}
	if db == null or person_id == "":
		return out

	# 1 & 2. Cancel pending lots across BOTH "announced" and "open" auctions.
	for raw_a in db.all(TABLE):
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		var lots_v: Variant = auc.get("lots", null)
		if not (lots_v is Array):
			continue
		for raw_l in (lots_v as Array):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("consignor_id", "")) != person_id:
				continue
			if str(lot.get("status", "pending")) != "pending":
				continue
			var rfee: int = int(lot.get("reserved_listing_fee", 0))
			if rfee > 0:
				_refund_person_deposit(db, person_id, rfee, player)
				lot["reserved_listing_fee"] = 0
				out.refunded_fee = int(out.refunded_fee) + rfee
			var iid: String = str(lot.get("item_id", ""))
			var item: Dictionary = db.get_record("items", iid)
			if not item.is_empty():
				item.erase("consigned")
				item.erase("consignor_id")
				item.erase("consigned_auction_id")
				db.set_owner(item, person_id)
				(out.returned_consigned as Array).append(iid)
			lot["status"] = "cancelled"
			out.cancelled_lots = int(out.cancelled_lots) + 1

	# 3. Sweep all "claim:*:<person_id>" buckets back to person_id before db.items_on_death / estate holding.
	var boxes: Dictionary = all_claim_boxes_for(db, person_id)
	var place_keys: Array = boxes.keys()
	place_keys.sort()
	for pid in place_keys:
		for it in Array(boxes[pid]).duplicate():
			if it is Dictionary:
				db.set_owner(it as Dictionary, person_id)
				(out.swept_claim_items as Array).append(str((it as Dictionary).get("id", "")))

	return out


## Returns all active (`"announced"` or `"open"`) consigned lot descriptors for [param person_id] across
## all auctions in [param db] (used by `GameQuery.inventory` to project read-only `Consigned` rows at `0` wt).
static func consigned_lots_of(db: WorldDB, person_id: String) -> Array:
	var out: Array = []
	if db == null or person_id == "" or db.count(TABLE) == 0:
		return out
	for raw_a in db.all(TABLE):
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		for raw_l in Array(auc.get("lots", [])):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("consignor_id", "")) == person_id and str(lot.get("status", "pending")) == "pending":
				var iid: String = str(lot.get("item_id", ""))
				var it: Dictionary = db.get_record("items", iid)
				if not it.is_empty():
					out.append({
						"auction_id": str(auc.get("id", "")),
						"place_id": str(auc.get("place_id", "")),
						"place_name": str(auc.get("place_name", auc.get("place_id", ""))),
						"status": st,
						"fire_season": int(auc.get("fire_season", 0)),
						"lot_id": str(lot.get("lot_id", "")),
						"item_id": iid,
						"reserve": int(lot.get("reserve", 0)),
						"reserved_listing_fee": int(lot.get("reserved_listing_fee", 0)),
						"item": it,
					})
	return out


# --- Direct Single-Lot Resolution Helper (Also Used by Conservation Property Tests) --

## Deterministic NPC-only clearing helper for a pre-built [param finalists] array (each having `npc_id`, `wtp_eff`)
## and [param reserve] (Formula F8):
## - Unsold if no finalist has `wtp_eff >= reserve`
## - 1 bidder meeting reserve -> `hammer = reserve`
## - >= 2 bidders -> `hammer = min(wtp_1, max(reserve, wtp_2 + step(wtp_2)))`
static func clear_npc_only_for_test(gd: GameData, finalists: Array, reserve: int) -> Dictionary:
	return _clear_npc_only(gd, finalists, reserve)


## Settles one lot directly with exact per-lot `reserved_listing_fee` restore and 4-leg Formula H conservation.
## Public for deterministic conservation property tests and worked-example verification.
static func settle_lot_direct(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auc: Dictionary,
	lot: Dictionary,
	winner_info: Dictionary,
	hammer: int,
	s_abs: int,
	sect_budgets_rem: Dictionary,
	player_present: bool = false
) -> Dictionary:
	return _settle_lot(gd, db, money, player, auc, lot, winner_info, hammer, s_abs, sect_budgets_rem, player_present)


# --- Internal Lot Settlement & Bidding Machinery ----------------------------------

static func _clear_npc_only(gd: GameData, finalists: Array, reserve: int) -> Dictionary:
	var elig: Array = []
	for f in finalists:
		if f is Dictionary and int((f as Dictionary).get("wtp_eff", 0)) >= reserve:
			elig.append(f)
	if elig.is_empty():
		return {"winner": {}, "hammer": 0}
	elig.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa: int = int(a.wtp_eff)
		var wb: int = int(b.wtp_eff)
		if wa != wb:
			return wa > wb
		return str(a.npc_id) < str(b.npc_id)
	)
	var first: Dictionary = elig[0]
	if elig.size() == 1:
		return {"winner": first, "hammer": reserve}
	var second: Dictionary = elig[1]
	var wtp1: int = int(first.wtp_eff)
	var wtp2: int = int(second.wtp_eff)
	var hammer: int = mini(wtp1, maxi(reserve, wtp2 + bid_step(gd, wtp2)))
	return {"winner": first, "hammer": hammer}


static func _step_one_npc_response(gd: GameData, ls: Dictionary, reserve: int) -> Dictionary:
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var bidders: Array = Array(ls.get("bidders", []))
	var best_bidder: Dictionary = {}
	var best_bid: int = -1
	var step_v: int = bid_step(gd, current_bid) if leader_id != "" else 0
	var min_raise: int = current_bid + step_v

	for b_v in bidders:
		if not (b_v is Dictionary):
			continue
		var b: Dictionary = b_v as Dictionary
		var nid: String = str(b.get("npc_id", ""))
		if nid == "" or nid == leader_id or bool(b.get("passed", false)):
			continue
		var wtp_eff: int = int(b.get("wtp_eff", 0))
		var proposed: int = -1
		if leader_id == "":
			if wtp_eff >= reserve:
				proposed = reserve
		else:
			if wtp_eff >= min_raise:
				proposed = min_raise
			elif wtp_eff > current_bid:
				# Strictly All-In partial raise when current_bid < wtp_eff < current_bid + step
				proposed = wtp_eff
		if proposed < 0:
			continue
		if proposed > best_bid or (proposed == best_bid and nid < str(best_bidder.get("npc_id", ""))):
			best_bid = proposed
			best_bidder = b

	if best_bidder.is_empty():
		return {}
	ls["leader_id"] = str(best_bidder.npc_id)
	ls["current_bid"] = best_bid
	(ls["log"] as Array).append({
		"bidder_id": str(best_bidder.npc_id),
		"amount": best_bid,
		"all_in": leader_id != "" and best_bid == int(best_bidder.wtp_eff) and best_bid < min_raise,
	})
	return best_bidder


static func _advance_to_next_pending_lot(
	gd: GameData,
	db: WorldDB,
	player: Character,
	auc: Dictionary,
	s_abs: int,
	builds: BuildGenerator
) -> void:
	var ls: Dictionary = auc.get("live_state", {}) as Dictionary
	var lots: Array = auc.get("lots", []) as Array if auc.get("lots", null) is Array else []
	var idx: int = int(ls.get("lot_idx", 0))
	while idx < lots.size():
		if lots[idx] is Dictionary and str((lots[idx] as Dictionary).get("status", "pending")) == "pending":
			break
		idx += 1
	if idx >= lots.size():
		auc["status"] = "settled"
		auc["settled_season"] = s_abs
		ls["active"] = false
		ls["lot_idx"] = lots.size()
		ls["leader_id"] = ""
		ls["current_bid"] = 0
		ls["bidders"] = []
		return
	var lot: Dictionary = lots[idx] as Dictionary
	ls["lot_idx"] = idx
	ls["leader_id"] = ""
	ls["current_bid"] = 0
	ls["player_passed"] = false
	ls["is_consignor_spectator"] = (player != null and str(lot.get("consignor_id", "")) == player.id)
	ls["log"] = []
	var sect_rem: Dictionary = ls.get("sect_budgets_rem", {}) as Dictionary
	ls["bidders"] = select_lot_finalists(gd, db, auc, lot, s_abs, sect_rem, builds)


static func _settle_lot(
	gd: GameData,
	db: WorldDB,
	money: MoneyLedger,
	player: Character,
	auc: Dictionary,
	lot: Dictionary,
	winner_info: Dictionary,
	hammer: int,
	s_abs: int,
	sect_budgets_rem: Dictionary,
	player_present: bool
) -> Dictionary:
	var place_id: String = str(auc.get("place_id", ""))
	var item_id: String = str(lot.get("item_id", ""))
	var item: Dictionary = db.get_record("items", item_id)
	var consignor_id: String = str(lot.get("consignor_id", ""))
	var is_player_consignor: bool = (player != null and consignor_id == player.id)
	var listing_fee: int = int(lot.get("listing_fee", 0))
	var reserved_fee: int = int(lot.get("reserved_listing_fee", 0))

	# 1. Per-lot reserved_listing_fee restore strictly inside Lot i's settlement step (R3-B1).
	if reserved_fee > 0:
		if is_player_consignor:
			player.linh_thach += reserved_fee
			var p_rec: Dictionary = db.get_record("people", player.id)
			if not p_rec.is_empty():
				p_rec["linh_thach"] = player.linh_thach
		elif consignor_id != "":
			_refund_person_deposit(db, consignor_id, reserved_fee, null)
		lot["reserved_listing_fee"] = 0

	var holder_id: String = _active_holder_sect_id(db, place_id)
	var market_sect_id: String = MoneyLedger.market_sect_of(db, place_id)
	var fee_target: String = ("sect:" + holder_id) if holder_id != "" else (("pool:" + market_sect_id) if market_sect_id != "" else "")
	var house_target: String = ("pool:" + market_sect_id) if market_sect_id != "" else (("sect:" + holder_id) if holder_id != "" else "")

	var winner_id: String = str(winner_info.get("npc_id", ""))
	var is_sold: bool = (winner_id != "" and hammer > 0)

	if not is_sold:
		# Unsold lot settlement.
		if is_player_consignor and listing_fee > 0:
			var paid_fee: float = _pay_to(money, MoneyLedger.PLAYER, fee_target, listing_fee, "auction_listing_fee")
			if fee_target.begins_with("sect:") and paid_fee > 0.0:
				var hs: Dictionary = db.get_record("sects", holder_id)
				if not hs.is_empty():
					hs["auction_fee_income"] = float(hs.get("auction_fee_income", 0.0)) + paid_fee
		var delivery: String = "removed"
		if not item.is_empty():
			item.erase("consigned")
			item.erase("consignor_id")
			item.erase("consigned_auction_id")
			if consignor_id == "":
				if str(item.get("pavilion_source", "")) == "pawned":
					db.set_owner(item, _MarketPavilion.vault_owner(place_id))
					delivery = "vault"
				else:
					db.remove("items", item_id)
			elif is_player_consignor:
				var fits_cargo: bool = player_present and (Market.cargo_weight(gd, db, player.id) + Market.item_weight_unit(gd, item) <= Market.cargo_capacity(gd, db, player.id))
				if fits_cargo:
					db.set_owner(item, player.id)
					delivery = "inventory"
				else:
					db.set_owner(item, claim_owner(place_id, player.id))
					delivery = "claim_box"
			else:
				var crec: Dictionary = db.get_record("people", consignor_id)
				if not crec.is_empty() and bool(crec.get("alive", false)):
					db.set_owner(item, consignor_id)
					delivery = "npc_inventory"
				else:
					db.set_owner(item, place_id)
					db.mark_lost(item, true)
					delivery = "lost"
		lot["status"] = "unsold"
		lot["hammer"] = 0
		lot["winner_id"] = ""
		lot["delivery"] = delivery
		var notice_u: String = ""
		if is_player_consignor:
			notice_u = "Auction lot %s went unsold (fee %d; %s)." % [str(item.get("name", item_id)), listing_fee, "sent to Claim Box" if delivery == "claim_box" else "returned"]
		var res_u := {
			"lot_id": str(lot.get("lot_id", "")),
			"item_id": item_id,
			"status": "unsold",
			"hammer": 0,
			"fee_eff": listing_fee if is_player_consignor else 0,
			"seller_net": 0,
			"legs": [0, 0, 0, 0],
			"winner_id": "",
			"delivery": delivery,
			"notice": notice_u,
		}
		_append_resolved(auc, res_u)
		return res_u

	# Sold lot settlement (Exact 4-leg integer conservation, Formula F8).
	var is_player_winner: bool = (player != null and winner_id == player.id)
	var winner_holder: String = MoneyLedger.PLAYER if is_player_winner else ("npc:" + winner_id)
	var winner_sect_id: String = "" if is_player_winner else str(winner_info.get("sect_id", ""))
	var avail_winner_cash: int = maxi(0, int(floor(money.balance(winner_holder))))
	var declared_cash: int = hammer if is_player_winner else mini(hammer, maxi(0, int(winner_info.get("cash_max", avail_winner_cash))))
	var p_part: int = mini(hammer, mini(declared_cash, avail_winner_cash))
	var s_part: int = hammer - p_part
	var winner_sect_holder: String = ("sect:" + winner_sect_id) if (s_part > 0 and winner_sect_id != "") else ""

	# Guard against unexpected sect treasury shortfall (clamp hammer if needed — should never trigger with conserved budgets).
	if s_part > 0:
		var sect_avail: int = maxi(0, int(floor(money.balance(winner_sect_holder)))) if winner_sect_holder != "" else 0
		if sect_avail < s_part:
			s_part = sect_avail
			hammer = p_part + s_part

	var fee_eff: int = 0
	var seller_net: int = 0
	var legs: Array = [0, 0, 0, 0]

	if consignor_id == "":
		# House / Showcase lot -> 100% to house_target (pool:<market_sect> / sect:<holder_id> / burn_craft).
		_pay_to(money, winner_holder, house_target, p_part, "auction_house_buy")
		if s_part > 0 and winner_sect_holder != "":
			_pay_to(money, winner_sect_holder, house_target, s_part, "auction_house_sect_support")
		if is_player_winner and market_sect_id != "":
			var m_rec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(market_sect_id))
			if not m_rec.is_empty():
				m_rec["turnover_player"] = float(m_rec.get("turnover_player", 0.0)) + float(hammer)
		legs = [p_part, s_part, 0, 0]
	else:
		# Consigned lot (player or NPC) -> exact 4-leg integer transfer split.
		var house_fee_rate: float = float(config(gd).get("house_fee", 0.10))
		var eff_listing: int = listing_fee if is_player_consignor else 0
		fee_eff = mini(hammer, maxi(eff_listing, int(floor(float(hammer) * house_fee_rate))))
		seller_net = hammer - fee_eff
		var seller_holder: String = MoneyLedger.PLAYER if is_player_consignor else ("npc:" + consignor_id)

		var leg_1: int = mini(p_part, seller_net)
		var leg_2: int = seller_net - leg_1
		var leg_3: int = p_part - leg_1
		var leg_4: int = s_part - leg_2
		legs = [leg_1, leg_2, leg_3, leg_4]

		_pay_to(money, winner_holder, seller_holder, leg_1, "auction_sale")
		_pay_to(money, winner_sect_holder, seller_holder, leg_2, "auction_sale_sect")
		var moved_3: float = _pay_to(money, winner_holder, fee_target, leg_3, "auction_fee")
		var moved_4: float = _pay_to(money, winner_sect_holder, fee_target, leg_4, "auction_fee_sect")
		# Non-self-transfer fees reaching sect:<holder_id> accumulate in sect["auction_fee_income"] (R3-B7, R4-N1).
		if fee_target.begins_with("sect:"):
			var fee_added: float = moved_3 + moved_4
			if fee_added > 0.0:
				var hs: Dictionary = db.get_record("sects", holder_id)
				if not hs.is_empty():
					hs["auction_fee_income"] = float(hs.get("auction_fee_income", 0.0)) + fee_added

	if s_part > 0 and winner_sect_id != "":
		sect_budgets_rem[winner_sect_id] = maxi(0, int(sect_budgets_rem.get(winner_sect_id, 0)) - s_part)

	# Transfer item custody, stamp provenance, arm F16 leak if applicable, and equip NPC artifact wins.
	var delivery_s: String = "npc_inventory"
	if not item.is_empty():
		item.erase("consigned")
		item.erase("consignor_id")
		item.erase("consigned_auction_id")
		item["auction_bought_s"] = s_abs
		if str(item.get("kind", "")) == "cong_phap":
			item["market_bought"] = true
		if market_sect_id != "":
			item["origin_market"] = WorldEconomy.market_id(market_sect_id)

		# Sects F16 forbidden manual leak discovery on outside-territory auction sale (Rule 10).
		var sect_owner_id: String = str(item.get("sect_owner_id", ""))
		if sect_owner_id != "" and sect_owner_id != holder_id and sect_owner_id != market_sect_id and consignor_id != "":
			var spy_l: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
			_MarketPavilion.arm_manual_leak(gd, db, sect_owner_id, consignor_id, winner_id, place_id, item_id, str(item.get("name", item_id)), int(s_abs / spy_l), s_abs % spy_l, "auction")

		if is_player_winner:
			var fits_c: bool = Market.cargo_weight(gd, db, player.id) + Market.item_weight_unit(gd, item) <= Market.cargo_capacity(gd, db, player.id)
			if fits_c:
				db.set_owner(item, player.id)
				delivery_s = "inventory"
			else:
				db.set_owner(item, claim_owner(place_id, player.id))
				delivery_s = "claim_box"
		else:
			db.set_owner(item, winner_id)
			delivery_s = "npc_inventory"
			# Equip won artifact on NPC iff g_eval > 0.0 AND fit_raw >= 0.0 (Rule 11, R3-R7).
			if str(item.get("kind", "")) == "artifact" and float(winner_info.get("g_eval", 0.0)) > 0.0 and float(winner_info.get("fit_raw", 0.0)) >= 0.0:
				_equip_won_artifact_on_npc(db, winner_id, item_id, str(winner_info.get("target_slot", "")), str(winner_info.get("displaced_id", "")))

	lot["status"] = "sold"
	lot["hammer"] = hammer
	lot["winner_id"] = winner_id
	lot["fee_eff"] = fee_eff
	lot["seller_net"] = seller_net
	lot["p_part"] = p_part
	lot["s_part"] = s_part
	lot["legs"] = legs
	lot["delivery"] = delivery_s

	var notice_s: String = ""
	if is_player_consignor:
		notice_s = "Auction lot %s sold for %d (net +%d after %d fee)." % [str(item.get("name", item_id)), hammer, seller_net, fee_eff]
	elif is_player_winner:
		notice_s = "Won Auction lot %s for %d (%s)." % [str(item.get("name", item_id)), hammer, "sent to Claim Box" if delivery_s == "claim_box" else "added to inventory"]

	var res_s := {
		"lot_id": str(lot.get("lot_id", "")),
		"item_id": item_id,
		"status": "sold",
		"hammer": hammer,
		"fee_eff": fee_eff,
		"seller_net": seller_net,
		"p_part": p_part,
		"s_part": s_part,
		"legs": legs,
		"winner_id": winner_id,
		"delivery": delivery_s,
		"notice": notice_s,
	}
	_append_resolved(auc, res_s)
	return res_s


static func _pay_to(money: MoneyLedger, from_holder: String, to_holder: String, amount: int, cause: String) -> float:
	if amount <= 0 or from_holder == "":
		return 0.0
	if to_holder == "":
		return money.burn(from_holder, float(amount), "burn_craft")
	if from_holder == to_holder:
		return 0.0
	return money.transfer(from_holder, to_holder, float(amount), cause)


static func _equip_won_artifact_on_npc(db: WorldDB, npc_id: String, item_id: String, target_slot: String, displaced_id: String) -> void:
	var npc: Dictionary = db.get_record("people", npc_id)
	if npc.is_empty():
		return
	var eq: Array = Array(npc.get("equipped", [])).duplicate()
	var eslots: Dictionary = (npc.get("equip_slots", {}) as Dictionary).duplicate() if npc.get("equip_slots", null) is Dictionary else {}
	if displaced_id != "":
		eq.erase(displaced_id)
		eslots.erase(displaced_id)
	if not eq.has(item_id):
		eq.append(item_id)
	if target_slot != "":
		eslots[item_id] = target_slot
	npc["equipped"] = eq
	npc["equip_slots"] = eslots


static func _append_resolved(auc: Dictionary, entry: Dictionary) -> void:
	if not (auc.get("resolved_lots", null) is Array):
		auc["resolved_lots"] = []
	(auc["resolved_lots"] as Array).append(entry.duplicate(true))


# --- Auction Creation & Lot Pool Assembly -----------------------------------------

static func _create_announced_auction(
	gd: GameData,
	db: WorldDB,
	place: Dictionary,
	announce_s: int,
	fire_s: int,
	spy: int,
	game_seed: int,
	builds: BuildGenerator
) -> String:
	var place_id: String = str(place.get("id", ""))
	var pkind: String = str(place.get("kind", ""))
	var is_gs: bool = (pkind == "great_seat")
	var reg_id: String = str(place.get("region_id", ""))
	var market_sect: String = MoneyLedger.market_sect_of(db, place_id)
	var holder_sect: String = _active_holder_sect_id(db, place_id)

	var auc_id: String = db.add(TABLE, {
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
	var auc: Dictionary = db.get_record(TABLE, auc_id)
	var cfg: Dictionary = config(gd)
	var min_lots: int = maxi(1, int(cfg.get("min_lots", 4)))
	var max_lots: int = maxi(min_lots, int(cfg.get("max_lots", 8)))

	var arng := RandomNumberGenerator.new()
	arng.seed = RngUtils.stable_hash("mkt_auc_lots:%d:%s:%d" % [game_seed, place_id, fire_s])
	var target_lots: int = arng.randi_range(min_lots, max_lots)
	var lots: Array = []
	var lot_seq: int = 0
	var auc_owner_id: String = auction_owner(auc_id)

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
			"reserve": house_reserve_of(gd, v_app),
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"hammer": 0,
			"winner_id": "",
			"status": "pending",
		})

	# (b) Regional NPC surplus consignments (up to 2; strictly banning max_uses pills & T2 g<=1 junk; R3-B8).
	# Fast O(1) scan (zero Character/StatSheet allocations inside WorldTicker S7; ADR-0014).
	var npc_cap: int = mini(lots.size() + 2, target_lots - 1)
	if lots.size() < npc_cap:
		var reg_npcs: Array = _regional_bidder_pool(db, auc, "")
		var checked_npcs: int = 0
		for npc in reg_npcs:
			if lots.size() >= npc_cap or checked_npcs >= 48:
				break
			checked_npcs += 1
			var nid: String = str(npc.id)
			var eq_arr: Array = Array(npc.get("equipped", []))
			var nat_id: String = str(npc.get("natal_item_id", npc.get("nurtured_id", "")))
			for it in db.items_of(nid).duplicate():
				if lots.size() >= npc_cap:
					break
				var iid: String = str(it.get("id", ""))
				if iid == "" or eq_arr.has(iid) or iid == nat_id:
					continue
				if bool(it.get("bound", false)) or bool(it.get("reserved", false)) or bool(it.get("consigned", false)):
					continue
				if Market.is_npc_trade_banned(it):
					continue
				if not _MarketAppraisal.is_non_fungible(gd, it):
					continue
				if _MarketPavilion.is_t2_low_grade_junk(gd, it):
					continue
				# Strictly ban permanent max_uses pills from NPC consignment (R3-B8).
				if _MarketAppraisal.is_permanent_max_uses_pill(gd, it):
					continue
				if str(it.get("sect_owner_id", "")) != "":
					continue
				# O(1) off-build check (realm mismatch or off-element) without Character/StatSheet allocation.
				var off_build: bool = _MarketEval.element_match(gd, npc, it) < 0.0
				if not off_build and str(it.get("kind", "")) == "artifact" and int(it.get("tier", 0)) > int(npc.get("realm_index", 0)):
					off_build = true
				if not off_build:
					continue
				var single_it: Dictionary = _MarketAppraisal.split_single_unit(db, it)
				var sid_it: String = str(single_it.id)
				var v_app: int = _MarketAppraisal.v_appraised(gd, single_it)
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
					"reserve": npc_reserve_of(gd, v_app),
					"listing_fee": 0,
					"reserved_listing_fee": 0,
					"hammer": 0,
					"winner_id": "",
					"status": "pending",
				})
				break

	# (c) Pavilion/sect House lots (`consignor_id == ""`) filling up to target_lots (4..8).
	var items := ItemFactory.new(gd)
	var spawned_max_uses: bool = false
	if is_gs and lots.size() < target_lots and arng.randf() < 0.65:
		var elixir: Dictionary = _spawn_house_max_uses_pill(gd, items, arng)
		if not elixir.is_empty():
			elixir["owner_id"] = auc_owner_id
			elixir["consigned"] = true
			elixir["consignor_id"] = ""
			elixir["consigned_auction_id"] = auc_id
			var eid: String = db.add("items", elixir)
			var erec: Dictionary = db.get_record("items", eid)
			var v_app_e: int = _MarketAppraisal.v_appraised(gd, erec)
			lot_seq += 1
			lots.append({
				"lot_id": "lot_%d" % lot_seq,
				"item_id": eid,
				"consignor_id": "",
				"consignor_sect_id": "",
				"source": "house",
				"v_appraised": v_app_e,
				"reserve": house_reserve_of(gd, v_app_e),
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
		var hit: Dictionary = _spawn_house_lot_item(gd, items, arng, is_gs)
		if hit.is_empty():
			continue
		hit["owner_id"] = auc_owner_id
		hit["consigned"] = true
		hit["consignor_id"] = ""
		hit["consigned_auction_id"] = auc_id
		var hid: String = db.add("items", hit)
		var hrec: Dictionary = db.get_record("items", hid)
		var v_app_h: int = _MarketAppraisal.v_appraised(gd, hrec)
		lot_seq += 1
		lots.append({
			"lot_id": "lot_%d" % lot_seq,
			"item_id": hid,
			"consignor_id": "",
			"consignor_sect_id": "",
			"source": "house",
			"v_appraised": v_app_h,
			"reserve": house_reserve_of(gd, v_app_h),
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"hammer": 0,
			"winner_id": "",
			"status": "pending",
		})

	auc["lots"] = lots
	auc["_next_lot_seq"] = lot_seq
	return auc_id


static func _spawn_house_max_uses_pill(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator) -> Dictionary:
	var cands: Array[String] = []
	for r in gd.recipes():
		if not (r is Dictionary):
			continue
		var eff_v: Variant = r.get("effect", null)
		if eff_v is Dictionary and int((eff_v as Dictionary).get("max_uses", 0)) > 0:
			var rid: String = str(r.get("id", ""))
			if rid != "":
				cands.append(rid)
	if cands.is_empty():
		return {}
	cands.sort()
	var chosen: String = cands[arng.randi_range(0, cands.size() - 1)]
	return items.pill(chosen, 1, 1)


static func _spawn_house_lot_item(gd: GameData, items: ItemFactory, arng: RandomNumberGenerator, is_great_seat: bool) -> Dictionary:
	var cat: String = _HOUSE_CATS[arng.randi_range(0, _HOUSE_CATS.size() - 1)]
	match cat:
		"artifact":
			var tier: int = arng.randi_range(2, 4) if is_great_seat else arng.randi_range(2, 3)
			var grade: int = arng.randi_range(2, 3) if is_great_seat else 2
			return items.artifact(arng, tier, grade)
		"phu_bao":
			var pb_tier: int = arng.randi_range(2, 3) if is_great_seat else 2
			var elems: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
			var el: String = elems[arng.randi_range(0, elems.size() - 1)]
			var base_v: int = [0, 0, 1800, 9000, 40000][clampi(pb_tier, 0, 4)]
			return {
				"kind": "talisman",
				"template": "phu_bao_t%d" % pb_tier,
				"name": "Phù Bảo T%d (%s)" % [pb_tier, el],
				"is_phu_bao": true,
				"tier": pb_tier,
				"rarity": clampi(pb_tier + 2, 4, 6),
				"charges": 3,
				"max_charges": 3,
				"sealed_element": el,
				"element": el,
				"value": base_v,
				"qty": 1,
			}
		"artifact_blueprint":
			var bps: Array[String] = []
			if gd.registry != null and gd.registry.has_file("items_named"):
				for nv in Array(gd.file("items_named").get("named", [])):
					if nv is Dictionary:
						var nd: Dictionary = nv as Dictionary
						var g: int = int(nd.get("grade", -1))
						var nid: String = str(nd.get("id", ""))
						if nid != "" and (g == 2 or (is_great_seat and g == 3)) and items.is_craftable_named(nid):
							bps.append(nid)
			if bps.is_empty():
				return items.artifact(arng, 2, 2)
			bps.sort()
			return items.artifact_blueprint(bps[arng.randi_range(0, bps.size() - 1)], 1)
		"diagram_manual":
			var dms: Array[String] = []
			if gd.registry != null and gd.registry.has_file("crafting_diagrams"):
				for dv in Array(gd.file("crafting_diagrams").get("diagrams", [])):
					if dv is Dictionary:
						var dd: Dictionary = dv as Dictionary
						var g: int = int(dd.get("grade", -1))
						var did: String = str(dd.get("id", ""))
						if did != "" and did != "truong_xa" and (g == 2 or (is_great_seat and g == 3)):
							dms.append(did)
			if dms.is_empty():
				return items.artifact(arng, 2, 2)
			dms.sort()
			return items.diagram_manual(dms[arng.randi_range(0, dms.size() - 1)])
		"talisman_pattern":
			var pb_tier_p: int = 3 if (is_great_seat and arng.randf() < 0.4) else 2
			return items.talisman_pattern("phu_bao_t%d" % pb_tier_p, pb_tier_p, true)
		"storage":
			var sr: int = arng.randi_range(3, 5) if is_great_seat else arng.randi_range(3, 4)
			return items.storage(sr)
		"beast_egg":
			var fams: Array[String] = []
			if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
				var fm: Variant = gd.file("creatures_linh_thu").get("beast_families", null)
				if fm is Dictionary:
					for k in (fm as Dictionary).keys():
						fams.append(str(k))
			if fams.is_empty():
				return items.storage(3)
			fams.sort()
			var er: int = arng.randi_range(3, 4) if is_great_seat else 3
			return items.beast_egg(fams[arng.randi_range(0, fams.size() - 1)], er)
		"insect_brood":
			var sps: Array[String] = []
			if gd.registry != null and gd.registry.has_file("creatures_linh_trung"):
				var sm: Variant = gd.file("creatures_linh_trung").get("species", null)
				if sm is Dictionary:
					for k in (sm as Dictionary).keys():
						sps.append(str(k))
			if sps.is_empty():
				return items.storage(3)
			sps.sort()
			return items.insect_brood(sps[arng.randi_range(0, sps.size() - 1)], 1)
	return items.artifact(arng, 2, 2)


# --- Internal Helpers -------------------------------------------------------------

static func _find_auction(db: WorldDB, place_id: String, fire_season: int) -> String:
	for raw_a in db.all(TABLE):
		if raw_a is Dictionary:
			var a: Dictionary = raw_a as Dictionary
			if str(a.get("place_id", "")) == place_id and int(a.get("fire_season", -1)) == fire_season:
				return str(a.get("id", ""))
	return ""


static func _active_holder_sect_id(db: WorldDB, place_id: String) -> String:
	if db == null or place_id == "":
		return ""
	var place: Dictionary = db.get_record("places", place_id)
	for pk in ["holder", "sect_id"]:
		var sid: String = str(place.get(pk, ""))
		if sid != "":
			var srec: Dictionary = db.get_record("sects", sid)
			if not srec.is_empty() and str(srec.get("status", "active")) == "active":
				return sid
	return ""


static func _is_venue_closed(db: WorldDB, place_id: String) -> bool:
	if db == null or place_id == "":
		return true
	var place: Dictionary = db.get_record("places", place_id)
	if place.is_empty():
		return true
	# Check holding sect if place names one.
	for pk in ["holder", "sect_id"]:
		var sid: String = str(place.get(pk, ""))
		if sid != "":
			var srec: Dictionary = db.get_record("sects", sid)
			if srec.is_empty() or str(srec.get("status", "active")) != "active":
				return true
			return false
	# Otherwise check regional market sect.
	var msid: String = MoneyLedger.market_sect_of(db, place_id)
	if msid != "":
		var msrec: Dictionary = db.get_record("sects", msid)
		if msrec.is_empty() or str(msrec.get("status", "active")) != "active":
			return true
	return false


static func _consignor_sect_of(db: WorldDB, lot: Dictionary) -> String:
	var cid: String = str(lot.get("consignor_id", ""))
	if cid == "":
		return ""
	var stored: String = str(lot.get("consignor_sect_id", ""))
	if stored != "":
		return stored
	if db != null:
		return str(db.get_record("people", cid).get("sect_id", ""))
	return ""


static func _auction_has_player_lot(auc: Dictionary, player_id: String) -> bool:
	if player_id == "":
		return false
	for raw_l in Array(auc.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("consignor_id", "")) == player_id:
			return true
	return false


static func _regional_bidder_pool(db: WorldDB, auc: Dictionary, exclude_id: String) -> Array:
	var out: Array = []
	if db == null:
		return out
	var place_id: String = str(auc.get("place_id", ""))
	var reg_id: String = str(auc.get("region_id", ""))
	if reg_id == "" and place_id != "":
		reg_id = str(db.get_record("places", place_id).get("region_id", ""))
	var allowed_regs: Dictionary = {}
	if reg_id != "":
		allowed_regs[reg_id] = true
	var msid: String = str(auc.get("market_sect_id", ""))
	if msid != "":
		var mrec: Dictionary = db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(msid))
		var mregs: Variant = mrec.get("regions", null)
		if mregs is Dictionary:
			for rk in (mregs as Dictionary):
				allowed_regs[str(rk)] = true
	var place_reg_cache: Dictionary = {}
	for p in db.living_raw():
		if not bool(p.get("alive", false)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == exclude_id:
			continue
		if not allowed_regs.is_empty():
			var loc: String = str(p.get("location_id", ""))
			if loc != place_id:
				var pr_v: Variant = place_reg_cache.get(loc, null)
				var pr: String
				if pr_v != null:
					pr = str(pr_v)
				else:
					pr = str(db.get_record("places", loc).get("region_id", ""))
					place_reg_cache[loc] = pr
				if not allowed_regs.has(pr):
					continue
		out.append(p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return out


static func _sweep_dead_npc_lots(db: WorldDB, auc: Dictionary) -> void:
	var place_id: String = str(auc.get("place_id", ""))
	for raw_l in Array(auc.get("lots", [])):
		if not (raw_l is Dictionary):
			continue
		var lot: Dictionary = raw_l as Dictionary
		if str(lot.get("status", "pending")) != "pending":
			continue
		var iid: String = str(lot.get("item_id", ""))
		var item: Dictionary = db.get_record("items", iid)
		if item.is_empty() or (item.has("destroyed_year") and item.get("destroyed_year", null) != null):
			lot["status"] = "cancelled"
			continue
		var cid: String = str(lot.get("consignor_id", ""))
		if cid == "":
			continue
		var crec: Dictionary = db.get_record("people", cid)
		if crec.is_empty() or not bool(crec.get("alive", false)):
			lot["status"] = "cancelled"
			lot["reserved_listing_fee"] = 0
			item.erase("consigned")
			item.erase("consignor_id")
			item.erase("consigned_auction_id")
			db.set_owner(item, place_id)
			db.mark_lost(item, true)


static func _refund_person_deposit(db: WorldDB, person_id: String, amount: int, player: Character) -> void:
	if amount <= 0 or person_id == "":
		return
	var p_rec: Dictionary = db.get_record("people", person_id)
	if player != null and player.id == person_id:
		player.linh_thach += amount
		if not p_rec.is_empty():
			p_rec["linh_thach"] = player.linh_thach
		return
	if not p_rec.is_empty():
		db.sync_purse(person_id)
		if bool(p_rec.get("is_player", false)):
			p_rec["linh_thach"] = int(p_rec.get("linh_thach", 0)) + amount
			p_rec[PENDING_REFUND_KEY] = int(p_rec.get(PENDING_REFUND_KEY, 0)) + amount
		else:
			p_rec["linh_thach"] = float(p_rec.get("linh_thach", 0.0)) + float(amount)


static func _log_auction_news(db: WorldDB, year: int, season: int, ev_type: String, auc: Dictionary, text: String) -> String:
	var pid: String = str(auc.get("place_id", ""))
	return db.log_event(year, season, ev_type, text, [], [pid] if pid != "" else [], [], {
		"news": true,
		"auction_id": str(auc.get("id", "")),
		"place_id": pid,
		"fire_season": int(auc.get("fire_season", 0)),
		"text_key": "news." + ev_type,
		"text_params": {
			"place": str(auc.get("place_name", pid)),
			"auction_id": str(auc.get("id", "")),
			"fire_season": int(auc.get("fire_season", 0)),
		},
	})
